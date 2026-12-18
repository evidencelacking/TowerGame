class_name TowerCamera
extends Camera2D
## Pans (middle/right drag, WASD/arrows, screen edges) and zooms (wheel, +/-) in integer
## steps, always clamped so the view never leaves the tower's world.

const ViewConsts := preload("res://scripts/view/view_consts.gd")
const GraphicsStyle := preload("res://scripts/view/graphics_style.gd")
## Whole numbers only, so a native pixel (10.2) is always a whole number of screen pixels.
const ZOOM_STEPS: Array[int] = [1, 2, 3, 4, 6]
const START_ZOOM_INDEX := 1  ## Zoom 2: a floor is 48 px, a figure about 14 px, at 1080p.
const KEY_SPEED_PX := 600.0  ## Screen pixels per second.
const EDGE_MARGIN_PX := 8
const EDGE_SPEED_PX := 500.0

var _zoom_index: int = START_ZOOM_INDEX
var _dragging: bool = false
var _focus: Vector2 = Vector2.ZERO  ## Intended view centre (world px); `position` is its clamped result.
var arrows_pan: bool = true  ## False while the arrow keys move the keyboard build cursor instead (#613).
var _following: bool = false
var _follow_target: Vector2 = Vector2.ZERO  ## World point the camera eases toward while following (#289).

signal follow_stopped  ## A pan (or stop_follow) ended a follow.

const REVEAL_MARGIN_PX := 160.0  ## Room kept around the keyboard cursor, so it clears the toolbar and the HUD.
const FOLLOW_EASE := 0.25  ## Fraction of the gap closed per frame while following.
const FOLLOW_SNAP_PX := 0.5


## Clamp a camera centre so a view of view_px at integer zoom stays inside world.
## An axis where the world is smaller than the view is centred.
static func clamp_position(pos: Vector2, view_px: Vector2, zoom: int, world: Rect2) -> Vector2:
	var half: Vector2 = view_px / (2.0 * zoom)
	var out: Vector2 = pos
	if world.size.x <= half.x * 2.0:
		out.x = world.get_center().x
	else:
		out.x = clampf(pos.x, world.position.x + half.x, world.end.x - half.x)
	if world.size.y <= half.y * 2.0:
		out.y = world.get_center().y
	else:
		out.y = clampf(pos.y, world.position.y + half.y, world.end.y - half.y)
	return out


## The focus point that centres the lobby (floor 1), the middle of the tower's width.
static func start_focus() -> Vector2:
	var row: int = ViewConsts.floor_to_row(1)
	return Vector2(ViewConsts.world_rect().size.x / 2.0, (row + 0.5) * ViewConsts.CELL_H)


## Applied camera position for an intended focus: view-clamped, whole pixels. inset_px is the strip at the right edge the
## dock covers (#683): the focus is the centre of the view left of it, so the tower never slides under the dock; the
## camera itself sits half the strip to the right of that, as it centres the whole window.
static func view_position(focus: Vector2, view_px: Vector2, zoom: int, world: Rect2, inset_px: float = 0.0) -> Vector2:
	var clamped: Vector2 = clamp_position(focus, view_px - Vector2(inset_px, 0.0), zoom, world)
	return (clamped + Vector2(inset_px / (2.0 * zoom), 0.0)).round()


## How far the camera sits right of the centre of the view the dock leaves, in world pixels at a zoom.
static func dock_shift(zoom: int) -> Vector2:
	return Vector2(float(Dock.reserved) / (2.0 * zoom), 0.0)


## One easing step of a followed focus toward its target: snaps once within FOLLOW_SNAP_PX.
static func follow_step(focus: Vector2, target: Vector2) -> Vector2:
	if focus.distance_to(target) <= FOLLOW_SNAP_PX:
		return target
	return focus.lerp(target, FOLLOW_EASE)


## The focus that brings a world rectangle inside the view with margin_px of room (screen pixels) around it,
## moving the view as little as possible; the focus itself when it already fits.
static func reveal_focus(focus: Vector2, view_px: Vector2, zoom_value: int, rect: Rect2, margin_px: float) -> Vector2:
	var half: Vector2 = view_px / (2.0 * zoom_value)
	var margin: float = minf(margin_px / zoom_value, minf(half.x, half.y) * 0.5)
	var low: Vector2 = focus - half + Vector2(margin, margin)
	var high: Vector2 = focus + half - Vector2(margin, margin)
	var out: Vector2 = focus
	if rect.position.x < low.x:
		out.x -= low.x - rect.position.x
	elif rect.end.x > high.x:
		out.x += rect.end.x - high.x
	if rect.position.y < low.y:
		out.y -= low.y - rect.position.y
	elif rect.end.y > high.y:
		out.y += rect.end.y - high.y
	return out


## New centre after zooming old_z to new_z so cursor_world stays under the cursor.
static func zoom_about(centre: Vector2, cursor_world: Vector2, old_z: int, new_z: int) -> Vector2:
	return cursor_world - (cursor_world - centre) * float(old_z) / float(new_z)


func _ready() -> void:
	_focus = start_focus()
	_apply()


## Back to the lobby at the middle of the lot: the tower's lot changed shape (#622).
func recentre() -> void:
	_focus = start_focus()
	_apply()


func zoom_in() -> void:
	set_zoom_index(_zoom_index + 1)


func zoom_out() -> void:
	set_zoom_index(_zoom_index - 1)


func set_zoom_index(index: int) -> void:
	var from := _zoom_index
	_zoom_index = clampi(index, 0, ZOOM_STEPS.size() - 1)
	if not allowed(ZOOM_STEPS[_zoom_index]):  # step over it, in the direction of travel
		_zoom_index = clampi(_zoom_index + (-1 if index < from else 1), 0, ZOOM_STEPS.size() - 1)
	_apply()


## Whether a zoom is offered in the style in use. Detailed draws at 2x density, so its canvas shows at
## zoom / 2: a whole number at 2, 4 and 6 but 1.5 at zoom 3, which cannot be sharp or even, so it is skipped (#307).
static func allowed(zoom_value: int) -> bool:
	return zoom_value != 3 or GraphicsStyle.current().density() == 1


## Zoom one step (+1 / -1) keeping the world point under the cursor fixed.
func zoom_at_cursor(step: int) -> void:
	zoom_at_world(step, get_global_mouse_position())


## Zoom one step keeping a world point (the mouse, or a pinch centre, #630) fixed on screen.
func zoom_at_world(step: int, cursor_world: Vector2) -> void:
	var old_z: int = ZOOM_STEPS[_zoom_index]
	var centre: Vector2 = position
	set_zoom_index(_zoom_index + step)
	var new_z: int = ZOOM_STEPS[_zoom_index]
	if new_z == old_z:
		return
	_focus = _clamp_focus(zoom_about(centre, cursor_world, old_z, new_z) - dock_shift(new_z))
	_apply()


## Keeps the view on a world point as it moves; call again each time the point moves. A pan stops it.
func follow(target: Vector2) -> void:
	_following = true
	_follow_target = target


func follow_target() -> Vector2:
	return _follow_target


func is_following() -> bool:
	return _following


func stop_follow() -> void:
	if _following:
		_following = false
		follow_stopped.emit()


## Moves the view to centre on a world point at once (a news story's room or floor). Ends any follow.
func jump_to(target: Vector2) -> void:
	stop_follow()
	_focus = _clamp_focus(target)
	_apply()


## Pans just enough to keep a world rectangle on screen (the keyboard build cursor, #613). Ends any follow.
func reveal(rect: Rect2) -> void:
	stop_follow()
	var z: int = ZOOM_STEPS[_zoom_index]
	_focus = _clamp_focus(reveal_focus(position - dock_shift(z), get_viewport_rect().size - Vector2(Dock.reserved, 0.0), z, rect, REVEAL_MARGIN_PX))
	_apply()


func _clamp_focus(f: Vector2) -> Vector2:
	var w: Rect2 = ViewConsts.world_rect()
	return Vector2(clampf(f.x, w.position.x, w.end.x), clampf(f.y, w.position.y, w.end.y))


func pan_by_screen(delta_px: Vector2) -> void:
	stop_follow()
	_focus = _clamp_focus(_focus + delta_px / float(ZOOM_STEPS[_zoom_index]))
	_apply()


func _apply() -> void:
	if not is_inside_tree():  # not placed yet (tests build one bare)
		return
	var z: int = ZOOM_STEPS[_zoom_index]
	zoom = Vector2(z, z)
	# Whole pixels keep integer zoom sharp; _focus is left alone so zooming back recovers it.
	position = view_position(_focus, get_viewport_rect().size, z, ViewConsts.world_rect(), float(Dock.reserved))


func _process(delta: float) -> void:
	if not allowed(ZOOM_STEPS[_zoom_index]):  # the style changed to Detailed while at zoom 3: go in a step
		set_zoom_index(_zoom_index + 1)
	var dir: Vector2 = Vector2.ZERO
	if arrows_pan:
		dir.x = Input.get_axis(&"ui_left", &"ui_right")
		dir.y = Input.get_axis(&"ui_up", &"ui_down")
	for pair: Array in [["cam_left", Vector2.LEFT], ["cam_right", Vector2.RIGHT], ["cam_up", Vector2.UP], ["cam_down", Vector2.DOWN]]:
		if Input.is_key_pressed(KeyBindings.keycode(pair[0] as String) as Key):
			dir += pair[1] as Vector2
	var speed: float = KEY_SPEED_PX
	if dir == Vector2.ZERO and not _dragging and get_window().has_focus():
		dir = _edge_direction()
		speed = EDGE_SPEED_PX
	if dir != Vector2.ZERO:
		pan_by_screen(dir.limit_length(1.0) * speed * delta)
	elif _following:
		_focus = _clamp_focus(follow_step(_focus, _follow_target))
		_apply()
	elif get_viewport_rect().size != _last_view or Dock.reserved != _last_reserved:
		_apply()
	_last_view = get_viewport_rect().size
	_last_reserved = Dock.reserved


var _last_view: Vector2 = Vector2.ZERO
var _last_reserved: int = 0


func _edge_direction() -> Vector2:
	var vp: Viewport = get_viewport()
	var size: Vector2 = vp.get_visible_rect().size
	var m: Vector2 = vp.get_mouse_position()
	if m.x < 0.0 or m.y < 0.0 or m.x >= size.x or m.y >= size.y:
		return Vector2.ZERO
	var d: Vector2 = Vector2.ZERO
	if m.x < EDGE_MARGIN_PX:
		d.x = -1.0
	elif m.x > size.x - EDGE_MARGIN_PX:
		d.x = 1.0
	if m.y < EDGE_MARGIN_PX:
		d.y = -1.0
	elif m.y > size.y - EDGE_MARGIN_PX:
		d.y = 1.0
	return d


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at_cursor(1)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at_cursor(-1)
	elif event is InputEventMouseMotion and _dragging:
		pan_by_screen(-(event as InputEventMouseMotion).relative)
	elif event is InputEventKey and (event as InputEventKey).pressed:
		match (event as InputEventKey).keycode:
			KEY_EQUAL, KEY_KP_ADD:
				zoom_in()
			KEY_MINUS, KEY_KP_SUBTRACT:
				zoom_out()
