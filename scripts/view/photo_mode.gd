class_name PhotoMode
extends CanvasLayer
## Photo mode (#585): F8 (rebindable) pauses the sim and hides the interface, the player picks a time of day (6:00, 12:00,
## 18:00, 22:00, or the live time) and a zoom, and Enter saves a picture of the whole tower. The time of day is a render-only
## override (photo_time.gd): the sim clock, speed and state are never touched, and on exit the pause and speed are put back
## exactly as they were. A tower taller than the screen is photographed tile by tile with the real camera and stitched
## (photo_plan.gd); the picture is capped at 8192 px on its long side. Pictures go to the OS Pictures folder (else
## user://photos), never the repo, and the saved path is shown. View only.

const PhotoPlan := preload("res://scripts/view/photo_plan.gd")
const PhotoTime := preload("res://scripts/view/photo_time.gd")

const SETTLE_FRAMES := 6  ## Frames drawn after the camera moves, before a tile is read back.
const TIME_SETTLE_FRAMES := 40  ## The first tile also waits for the sky and windows to repaint at the new time.
const FOLDER := "Tower Game"

var tower: Object = null
var driver: Object = null  ## A SimDriver (anything with paused, speed_index, set_paused and set_speed).
var camera: Camera2D = null
var renderer: Node = null  ## Stays visible: the picture is of it.
var active: bool = false
var wanted_zoom: int = 2
var last_path: String = ""
var hash_before: int = 0
var hash_after: int = 0

var _was_paused: bool = false
var _was_speed: int = 0
var _cam_position: Vector2 = Vector2.ZERO
var _cam_zoom: Vector2 = Vector2.ONE
var _cam_mode: int = Node.PROCESS_MODE_INHERIT
var _hidden: Array[Node] = []
var _busy: bool = false
var _shield: Control
var _panel: PanelContainer
var _status: Label
var _time_label: Label
var _zoom_button: Button


func _init() -> void:
	layer = 45
	name = "PhotoMode"
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_shield = Control.new()  # takes every click so nothing under the picture is pressed
	_shield.name = "Shield"
	_shield.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shield)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	var column := VBoxContainer.new()
	_panel.add_child(column)
	var title := Label.new()
	title.text = "Photo mode: the game is paused. Esc or %s leaves." % KeyBindings.key_name("photo_mode")
	column.add_child(title)
	var row := HBoxContainer.new()
	column.add_child(row)
	_time_label = Label.new()
	_time_label.name = "TimeLabel"
	row.add_child(_time_label)
	for i: int in PhotoTime.PRESETS.size():
		var minute: int = PhotoTime.PRESETS[i]
		_button(row, "Time%d" % (i + 1), "%d: %s" % [i + 1, PhotoTime.label(minute)], set_time.bind(minute))
	_button(row, "TimeLive", "0: Live", set_time.bind(-1))
	_zoom_button = _button(row, "Zoom", "", cycle_zoom)
	_button(row, "Shoot", "Take photo (Enter)", func() -> void: take())
	_button(row, "Exit", "Exit (Esc)", exit)
	_status = Label.new()
	_status.name = "Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(640, 0)
	column.add_child(_status)
	_refresh()


func bind(tower_value: Object, driver_value: Object, camera_value: Camera2D, renderer_value: Node) -> void:
	tower = tower_value
	driver = driver_value
	camera = camera_value
	renderer = renderer_value


## The gamepad navigates the controls strip while posing (#629); B leaves photo mode.
func pad_panel() -> Control:
	return _panel if active and _panel.visible else null


func pad_back() -> bool:
	exit()
	return true


func _button(parent: Control, node_name: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## Where pictures go: the OS Pictures folder, else user://photos. Never inside the project.
static func photo_dir() -> String:
	var pictures := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pictures != "":
		return pictures.path_join(FOLDER)
	return ProjectSettings.globalize_path("user://photos")


## Starts photo mode: remembers the pause, speed and camera, pauses, hides the interface.
func enter() -> bool:
	if active or driver == null or camera == null:
		return false
	if driver.get("tower") != null:  # a loaded save swaps the driver's tower
		tower = driver.get("tower")
	if tower == null:
		return false
	active = true
	_was_paused = driver.paused
	_was_speed = driver.speed_index
	hash_before = tower.state_hash()
	driver.set_paused(true)
	_cam_position = camera.position
	_cam_zoom = camera.zoom
	_cam_mode = camera.process_mode
	camera.process_mode = Node.PROCESS_MODE_DISABLED  # no panning or edge scroll while posing
	camera.zoom = Vector2.ONE
	camera.position = Vector2(PhotoPlan.region_of(tower).get_center())
	_hide_interface()
	visible = true
	_status.text = "Pictures are saved to %s" % photo_dir()
	_refresh()
	return true


## Leaves photo mode: the time override goes, and the pause, speed and camera come back exactly.
func exit() -> void:
	if not active or _busy:
		return
	active = false
	visible = false
	PhotoTime.override_minute = -1
	for node: Node in _hidden:
		if is_instance_valid(node):
			node.set("visible", true)
	_hidden.clear()
	camera.position = _cam_position
	camera.zoom = _cam_zoom
	camera.process_mode = _cam_mode as Node.ProcessMode
	driver.set_paused(_was_paused)
	driver.set_speed(_was_speed)
	hash_after = tower.state_hash()


## Hides everything else under the scene root that draws, so the picture is the tower alone.
func _hide_interface() -> void:
	_hidden.clear()
	var parent := get_parent()
	if parent == null:
		return
	for node: Node in parent.get_children():
		if node == self or node == renderer or node is Camera2D:
			continue
		if (node is CanvasItem or node is CanvasLayer) and node.get("visible") == true:
			node.set("visible", false)
			_hidden.append(node)


## A render-only time of day (minutes since midnight); -1 is the live time.
func set_time(minute: int) -> void:
	PhotoTime.override_minute = minute
	_refresh()


func cycle_zoom() -> void:
	var at := PhotoPlan.ZOOMS.find(wanted_zoom)
	wanted_zoom = PhotoPlan.ZOOMS[(at + 1) % PhotoPlan.ZOOMS.size()]
	_refresh()


func _refresh() -> void:
	if _time_label == null:
		return
	var minute := PhotoTime.override_minute
	_time_label.text = "Time: %s  " % (PhotoTime.label(minute) if minute >= 0 else "live")
	if tower != null:
		var region := PhotoPlan.region_of(tower)
		var zoom := PhotoPlan.fit_zoom(region.size, wanted_zoom)
		var size := PhotoPlan.capped(region.size * zoom)
		_zoom_button.text = "Z: zoom %d (%d x %d px)" % [zoom, size.x, size.y]
	else:
		_zoom_button.text = "Z: zoom %d" % wanted_zoom


## Takes the photo: the whole tower, tile by tile with the real camera, stitched, saved as PNG. Returns the saved path
## (or "" on failure). `path` overrides the default folder and name (the capture tool uses it).
func take(path: String = "") -> String:
	if not active or _busy:
		return ""
	_busy = true
	_panel.visible = false
	_shield.visible = false
	var view := Vector2i(get_viewport().get_visible_rect().size)
	var region := PhotoPlan.region_of(tower)
	var zoom := PhotoPlan.fit_zoom(region.size, wanted_zoom)
	var out := region.size * zoom
	var step := Vector2i(maxi(view.x - view.x % zoom, 1), maxi(view.y - view.y % zoom, 1))
	camera.zoom = Vector2(zoom, zoom)
	var parts: Array = []
	var first := true
	for rect: Rect2i in PhotoPlan.tiles(out, step):
		camera.position = PhotoPlan.camera_for(region, rect, view, zoom)
		for i: int in (TIME_SETTLE_FRAMES if first else SETTLE_FRAMES):
			await get_tree().process_frame
		first = false
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		parts.append({"rect": rect, "image": shot.get_region(Rect2i(0, 0, rect.size.x, rect.size.y))})
	var picture := PhotoPlan.stitch(out, parts)
	var target := path
	if target == "":
		var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
		target = photo_dir().path_join("tower_%s_%s.png" % [stamp, PhotoTime.label(PhotoTime.minute(tower)).replace(":", "")])
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var saved := picture.save_png(target)
	camera.position = Vector2(region.get_center())
	camera.zoom = Vector2.ONE
	_panel.visible = true
	_shield.visible = true
	_busy = false
	last_path = target if saved == OK else ""
	_status.text = ("Saved %d x %d px to %s" % [picture.get_width(), picture.get_height(), target]) if saved == OK else "Could not save to %s" % target
	return last_path


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not active:
		if key != null and key.pressed and not key.echo and KeyBindings.is_key(key, "photo_mode") and not key.ctrl_pressed and not key.alt_pressed \
				and not (get_viewport().gui_get_focus_owner() is LineEdit) and enter():
			get_viewport().set_input_as_handled()
		return
	if key == null:
		return
	get_viewport().set_input_as_handled()  # no pause, speed, tool or camera key reaches the game while posing
	if not key.pressed or key.echo or _busy:
		return
	if key.keycode == KEY_ESCAPE or KeyBindings.is_key(key, "photo_mode"):
		exit()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		take()
	elif key.keycode >= KEY_1 and key.keycode <= KEY_4:
		set_time(PhotoTime.PRESETS[key.keycode - KEY_1])
	elif key.keycode == KEY_0:
		set_time(-1)
	elif key.keycode == KEY_Z:
		cycle_zoom()
