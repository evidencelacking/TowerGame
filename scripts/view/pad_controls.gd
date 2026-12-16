class_name PadControls
extends Node
## Gamepad building (#628): the pad's input layer for the keyboard build cursor (#613). It drives the same
## BuildCursor, toolbar, camera and driver the keyboard does, and the ghost sends the same commands, so the
## sim cannot tell a pad from a key or the mouse. View only: stick axes are floats and stay in this file.
##
## D-pad and left stick move the cursor (repeating; a stick tilted past half moves 10), or pan the camera
## with no tool in hand. A builds (with no tool it opens the build menu; with the menu open it picks the
## highlighted item, and the D-pad moves the highlight). B cancels. X is the bulldoze tool, Y shows info on
## the cell under the cursor, LB and RB cycle build categories, LT and RT zoom, the right stick pans, Start
## pauses, Back cycles the speed, and holding R3 makes up and down stretch a shaft or lobby. Every button is
## in the KeyBindings pad table. Hot-plug needs nothing: events come from whichever pad sends them.

const PersonInfo := preload("res://scripts/view/person_info.gd")
const PAN_SPEED_PX := 600.0  ## Screen pixels per second at full right-stick tilt.
const INITIAL_DELAY := 0.4  ## Seconds a held direction waits before it repeats.
const REPEAT_DELAY := 0.1
const BIG_TILT := 0.5  ## A stick tilted past this moves 10 cells, as Shift does.

var _build_keys: BuildKeys
var _ghost: PlacementGhost
var _toolbar: Toolbar
var _camera: TowerCamera
var _driver: SimDriver
var _tip: HoverTip
var _down: Dictionary = {}  ## pad code -> true while held (buttons and pulled triggers).
var _left: Vector2 = Vector2.ZERO  ## Left stick, y down as the pad reports it.
var _right: Vector2 = Vector2.ZERO
var _held_dir: Vector2i = Vector2i.ZERO  ## The cursor direction last acted on, y up.
var _repeat_in: float = 0.0
var _menu_slot: int = 0
var _hint: Label
var _nav: PadNav  ## Windows and menus (#629): it takes the pad's events while one is open.


func bind(build_keys: BuildKeys, ghost: PlacementGhost, toolbar: Toolbar, camera: TowerCamera, driver: SimDriver, tip: HoverTip) -> void:
	_build_keys = build_keys
	_ghost = ghost
	_toolbar = toolbar
	_camera = camera
	_driver = driver
	_tip = tip
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_hint = Label.new()
	_hint.name = "PadHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top -= 60.0  # above the toolbar
	_hint.offset_bottom -= 60.0
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.visible = false
	layer.add_child(_hint)
	_nav = PadNav.new()
	_nav.name = "PadNav"
	add_child(_nav)
	_nav.bind(get_parent(), ghost)


func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if (motion != null and motion.relative != Vector2.ZERO) or event is InputEventMouseButton or event is InputEventKey:
		KeyBindings.pad_active = false  # the last device used decides which hints show
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if KeyBindings.pad_capturing:  # the Settings window is rebinding: this press is not a command
			return
		if handle(event):
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	step(delta)
	if _hint != null:
		_hint.visible = KeyBindings.pad_active and not _nav.modal()
		if _hint.visible:
			_hint.text = hint_text()


## What the pad does, in its bound buttons, for the hint line.
static func hint_text() -> String:
	return "%s build   %s cancel   %s bulldoze   %s info   %s / %s menu   %s / %s zoom   %s pause   %s windows" % [
		KeyBindings.pad_name("pad_place"), KeyBindings.pad_name("pad_cancel"), KeyBindings.pad_name("pad_bulldoze"),
		KeyBindings.pad_name("pad_info"), KeyBindings.pad_name("pad_menu_prev"), KeyBindings.pad_name("pad_menu_next"),
		KeyBindings.pad_name("pad_zoom_out"), KeyBindings.pad_name("pad_zoom_in"), KeyBindings.pad_name("pad_pause"), KeyBindings.pad_name("pad_windows")]


## Takes one pad event: tracks held buttons, triggers and sticks, and runs the press actions. True if used.
func handle(event: InputEvent) -> bool:
	var button := event as InputEventJoypadButton
	if button != null:
		KeyBindings.pad_active = true
		if not button.pressed:
			_down.erase(button.button_index)
			return false
		_down[button.button_index] = true
		if _nav != null and _nav.handle(event):
			return true
		return _press(button.button_index)
	var motion := event as InputEventJoypadMotion
	if motion == null:
		return false
	if absf(motion.axis_value) > KeyBindings.dead_zone():
		KeyBindings.pad_active = true
	if _nav != null:
		if _nav.handle(event):
			return true
	match motion.axis:
		JOY_AXIS_LEFT_X:
			_left.x = motion.axis_value
		JOY_AXIS_LEFT_Y:
			_left.y = motion.axis_value
		JOY_AXIS_RIGHT_X:
			_right.x = motion.axis_value
		JOY_AXIS_RIGHT_Y:
			_right.y = motion.axis_value
		JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT:
			var code: int = KeyBindings.AXIS_BASE + motion.axis
			if motion.axis_value > 0.5 and not _down.has(code):
				_down[code] = true
				if _nav != null and _nav.handle(event):
					return true
				return _press(code)
			if motion.axis_value < 0.3:
				_down.erase(code)
	return false


func _is(code: int, id: String) -> bool:
	return code == KeyBindings.pad_code(id)


func _held(id: String) -> bool:
	return _down.has(KeyBindings.pad_code(id))


## One button went down. Direction buttons only act here while the build menu is open; otherwise step() moves.
func _press(code: int) -> bool:
	if _ghost == null or _toolbar == null:
		return false
	if _toolbar.open_category() < 0:
		return _press_general(code)
	if _is(code, "pad_up") or _is(code, "pad_left"):
		_menu_slot = maxi(_menu_slot - 1, 0)
	elif _is(code, "pad_down") or _is(code, "pad_right"):
		_menu_slot = clampi(_menu_slot + 1, 0, maxi(_toolbar.open_item_count() - 1, 0))
	elif _is(code, "pad_place"):
		if _toolbar.pick_in_open(_menu_slot):
			_toolbar.set_pad_slot(-1)
			_build_keys.engage()  # a tool picked from the pad is placed from the pad
		return true
	elif _is(code, "pad_cancel"):
		_toolbar.close_menu()
		return true
	else:
		return _press_general(code)
	_toolbar.set_pad_slot(_menu_slot)
	return true


func _press_general(code: int) -> bool:
	if _is(code, "pad_place"):
		if _ghost.tool == "":
			_menu_slot = 0
			_toolbar.cycle_category(1)
			_toolbar.set_pad_slot(0)
		elif _ghost.build_cursor.engaged:
			_ghost.place_at_cursor()
		else:
			_build_keys.engage()
		return true
	if _is(code, "pad_cancel"):
		if _ghost.tool == "":
			return false
		_ghost.set_tool("")
		return true
	if _is(code, "pad_bulldoze"):
		_ghost.set_tool("" if _ghost.tool == PlacementGhost.BULLDOZE else PlacementGhost.BULLDOZE)
		if _ghost.tool != "":
			_build_keys.engage()
		return true
	if _is(code, "pad_info"):
		_show_info()
		return true
	if _is(code, "pad_menu_prev") or _is(code, "pad_menu_next"):
		_toolbar.cycle_category(-1 if _is(code, "pad_menu_prev") else 1)
		_menu_slot = 0
		_toolbar.set_pad_slot(0)
		return true
	if _is(code, "pad_zoom_in"):
		_camera.zoom_in()
		return true
	if _is(code, "pad_zoom_out"):
		_camera.zoom_out()
		return true
	if _is(code, "pad_pause") and _driver != null:
		_driver.set_paused(not _driver.paused)
		return true
	if _is(code, "pad_speed") and _driver != null:
		_driver.set_speed((_driver.speed_index + 1) % SimDriver.SPEEDS.size())
		return true
	return false


## Info on the cell under the cursor, as the mouse's rest tooltip would show it.
func _show_info() -> void:
	if _tip == null:
		return
	_build_keys.engage()
	var cursor := _ghost.build_cursor
	var world := cursor.world_rect(false).get_center()
	var xform := get_viewport().get_canvas_transform()
	_tip.show_at(world, xform * world, PersonInfo.PICK_RADIUS_PX / maxf(xform.get_scale().x, 0.01),
			"Floor %d, column %d" % [cursor.floor_number, cursor.column])


## The cursor direction the D-pad and left stick ask for: x and y each -1, 0 or 1, y up. "big" when the stick is tilted far.
func direction() -> Dictionary:
	var x := (1 if _held("pad_right") else 0) - (1 if _held("pad_left") else 0)
	var y := (1 if _held("pad_up") else 0) - (1 if _held("pad_down") else 0)
	var big := false
	if x == 0 and y == 0:
		var zone := KeyBindings.dead_zone()
		x = (1 if _left.x > zone else 0) - (1 if _left.x < -zone else 0)
		y = (1 if _left.y < -zone else 0) - (1 if _left.y > zone else 0)
		big = _left.length() > BIG_TILT
	return {"dir": Vector2i(x, y), "big": big}


## Moves things for a frame of delta seconds: the right stick pans; the cursor steps on a new direction and
## then repeats while held, or with no tool in hand the direction pans the camera. Tests call it directly.
func step(delta: float) -> void:
	if _ghost == null or _toolbar == null or _camera == null:
		return
	if _nav != null and _nav.modal():
		_held_dir = Vector2i.ZERO  # a window is open: the cursor and camera stand still
		return
	if _right.length() > KeyBindings.dead_zone():
		_camera.pan_by_screen(_right * PAN_SPEED_PX * delta)
	var want := direction()
	var dir: Vector2i = want["dir"]
	if dir == Vector2i.ZERO or _toolbar.open_category() >= 0:
		_held_dir = Vector2i.ZERO
		return
	if _ghost.tool == "":
		_camera.pan_by_screen(Vector2(dir.x, -dir.y) * PAN_SPEED_PX * delta)
		return
	if dir != _held_dir:
		_held_dir = dir
		_repeat_in = INITIAL_DELAY
	else:
		_repeat_in -= delta
		if _repeat_in > 0.0:
			return
		_repeat_in = REPEAT_DELAY
	_move_cursor(dir, want["big"] as bool)


func _move_cursor(dir: Vector2i, big: bool) -> void:
	_build_keys.engage()
	var cursor := _ghost.build_cursor
	if dir.y != 0 and _held("pad_stretch") and _ghost.cursor_can_stretch():
		cursor.stretch(dir.y, _ghost.cursor_is_vertical())
	else:
		cursor.move(dir.y, dir.x, big)
	_camera.reveal(cursor.world_rect(_ghost.cursor_is_vertical()))
