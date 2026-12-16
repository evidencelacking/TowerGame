class_name TouchControls
extends Node
## Touch (#630): the input layer for a touch screen, beside BuildKeys (#613) and PadControls (#628). View only.
##
## One finger drags the camera; two fingers pinch it a zoom step at a time around their centre (a trackpad or
## touch magnify gesture does the same); a tap with no tool selects, as a click does. With a build tool in hand a
## tap puts the placement ghost on that cell and does not build: drag the ghost to move it (a lobby, floor or
## shaft stretches instead), tap elsewhere to put it somewhere else, then Place builds and Cancel drops it. The
## ghost judges the cell and sends the same command a click would, so the sim cannot tell touch from the mouse.
## A finger held still for LONG_PRESS_SEC shows the info tip, the stand-in for right-click and hover.
##
## Godot also emulates a mouse from touch. Those events carry the emulation device id; this node swallows them
## everywhere except over a control, so the camera and ghost never see a second, mouse-shaped copy of a touch,
## while the toolbar and windows still work by touch.

const PersonInfo := preload("res://scripts/view/person_info.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const TouchSettings := preload("res://scripts/view/touch_settings.gd")

const TAP_SLOP_PX := 12.0  ## A finger that moves less than this is still a tap or a press.
const LONG_PRESS_SEC := 0.5
const GRAB_CELLS := 2.0  ## A drag starting within this many cells of the ghost grabs it.
const PINCH_STEP := 1.3  ## Spread or squeeze ratio that moves one zoom step.

signal selected(screen: Vector2)  ## A tap with no tool, replayed as a left click.
signal long_pressed(screen: Vector2)

var pending: bool = false  ## A ghost is down and waiting for Place or Cancel.
var _ghost: PlacementGhost
var _camera: TowerCamera
var _tip: HoverTip
var _touches: Dictionary = {}  ## finger index -> {start, pos, held, moved, mode ("pan", "ghost", "pinch" or "long")}
var _gui_touches: Dictionary = {}  ## finger index -> true for fingers that began on a control; left to the GUI
var _pinch_base: float = 1.0
var _grab_offset: Vector2i = Vector2i.ZERO  ## Grab cell minus cursor cell, as (floor index, column).
var _magnify: float = 1.0
var _box: HBoxContainer
var _place: Button
var _cancel: Button


func bind(ghost: PlacementGhost, camera: TowerCamera, tip: HoverTip) -> void:
	_ghost = ghost
	_camera = camera
	_tip = tip
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_box = HBoxContainer.new()
	_box.name = "TouchConfirm"
	_box.visible = false
	layer.add_child(_box)
	_place = Button.new()
	_place.name = "PlaceButton"
	_place.text = "Place"
	_place.custom_minimum_size = Vector2(96, 48)
	_place.pressed.connect(confirm)
	_box.add_child(_place)
	_cancel = Button.new()
	_cancel.name = "CancelButton"
	_cancel.text = "Cancel"
	_cancel.custom_minimum_size = Vector2(96, 48)
	_cancel.pressed.connect(cancel)
	_box.add_child(_cancel)
	if not get_tree().node_added.is_connected(TouchSettings.apply):  # a second main scene in one process must not connect twice
		get_tree().node_added.connect(TouchSettings.apply)
	TouchSettings.apply_tree(get_tree().root)


func _input(event: InputEvent) -> void:
	var mouse := event as InputEventMouse
	if mouse != null:
		if mouse.device == InputEvent.DEVICE_ID_EMULATION and not _over_gui(mouse.position):
			get_viewport().set_input_as_handled()
		return
	handle(event)


func _process(delta: float) -> void:
	step(delta)


## Takes one touch event. True if it was ours (not a finger on a control). Tests call it directly.
func handle(event: InputEvent) -> bool:
	if _ghost == null or _camera == null:
		return false
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if _over_gui(touch.position):
				_gui_touches[touch.index] = true
				return false
			_begin(touch.index, touch.position)
			return true
		if _gui_touches.erase(touch.index) or not _touches.has(touch.index):
			return false
		_end(touch.index)
		return true
	var drag := event as InputEventScreenDrag
	if drag != null:
		if _gui_touches.has(drag.index) or not _touches.has(drag.index):
			return false
		_drag(drag.index, drag.position, drag.relative)
		return true
	var magnify := event as InputEventMagnifyGesture
	if magnify != null:
		_magnify *= magnify.factor
		while _magnify >= PINCH_STEP:
			_magnify /= PINCH_STEP
			_camera.zoom_at_world(1, _world(magnify.position))
		while _magnify <= 1.0 / PINCH_STEP:
			_magnify *= PINCH_STEP
			_camera.zoom_at_world(-1, _world(magnify.position))
		return true
	return false


## Per frame: times long presses, drops a ghost that was cancelled elsewhere, keeps Place and Cancel beside the ghost.
func step(delta: float) -> void:
	if _ghost == null or _camera == null:
		return
	if _touches.size() == 1:
		for index: int in _touches:
			var touch: Dictionary = _touches[index]
			if touch["moved"] or touch["mode"] == "long":
				continue
			touch["held"] = (touch["held"] as float) + delta
			if (touch["held"] as float) >= LONG_PRESS_SEC:
				touch["mode"] = "long"
				_show_info(touch["start"] as Vector2)
	if pending and (_ghost.tool == "" or not _ghost.build_cursor.engaged):
		pending = false  # the tool was dropped, or the mouse took the ghost back
	_box.visible = pending
	if pending:
		_place.disabled = not (_ghost.result.get("valid", false) as bool)
		var rect: Rect2 = get_viewport().get_canvas_transform() * _ghost.build_cursor.world_rect(_ghost.cursor_is_vertical())
		var room: Vector2 = get_viewport().get_visible_rect().size - _box.get_combined_minimum_size()
		_box.position = (rect.position - Vector2(0, _box.get_combined_minimum_size().y + 8.0)).clamp(Vector2.ZERO, room.max(Vector2.ZERO))


## Place was pressed: builds at the ghost, as a click would.
func confirm() -> void:
	if not pending:
		return
	pending = false
	_box.visible = false
	_ghost.place_at_cursor()


## Cancel was pressed: lifts the ghost, keeping the tool.
func cancel() -> void:
	pending = false
	_box.visible = false
	_ghost.release_cursor()


func _world(screen: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen


func _begin(index: int, pos: Vector2) -> void:
	_touches[index] = {"start": pos, "pos": pos, "held": 0.0, "moved": false, "mode": "pan"}
	if _touches.size() == 2:
		var fingers: Array = _touches.values()
		for touch: Dictionary in fingers:
			touch["mode"] = "pinch"
			touch["moved"] = true
		_pinch_base = maxf(((fingers[0] as Dictionary)["pos"] as Vector2).distance_to((fingers[1] as Dictionary)["pos"] as Vector2), 1.0)
	elif _touches.size() == 1 and pending and _ghost.tool != "" and _near_ghost(pos):
		var touch: Dictionary = _touches[index]
		touch["mode"] = "ghost"
		var cell := BuildCursor.cell_at_world(_world(pos))
		var cursor := _ghost.build_cursor
		_grab_offset = Vector2i(GridScript.floor_to_index(cell.x) - GridScript.floor_to_index(cursor.floor_number), cell.y - cursor.column)


func _near_ghost(pos: Vector2) -> bool:
	var rect := _ghost.build_cursor.world_rect(_ghost.cursor_is_vertical()).grow_individual(GRAB_CELLS * VC.CELL_W, GRAB_CELLS * VC.CELL_H, GRAB_CELLS * VC.CELL_W, GRAB_CELLS * VC.CELL_H)
	return rect.has_point(_world(pos))


func _drag(index: int, pos: Vector2, relative: Vector2) -> void:
	var touch: Dictionary = _touches[index]
	touch["pos"] = pos
	if touch["mode"] == "pinch":
		_pinch()
		return
	if not (touch["moved"] as bool):
		if pos.distance_to(touch["start"] as Vector2) <= TAP_SLOP_PX:
			return
		touch["moved"] = true
	if touch["mode"] == "long":
		return
	if touch["mode"] == "ghost":
		_drag_ghost(pos)
	else:
		_camera.pan_by_screen(-relative)


## Spreading or squeezing two fingers by PINCH_STEP zooms a step around their centre and starts measuring again.
func _pinch() -> void:
	var fingers: Array = _touches.values()
	if fingers.size() != 2:
		return
	var a: Vector2 = (fingers[0] as Dictionary)["pos"]
	var b: Vector2 = (fingers[1] as Dictionary)["pos"]
	var gap := maxf(a.distance_to(b), 1.0)
	var centre := _world((a + b) / 2.0)
	if gap >= _pinch_base * PINCH_STEP:
		_camera.zoom_at_world(1, centre)
		_pinch_base = gap
	elif gap <= _pinch_base / PINCH_STEP:
		_camera.zoom_at_world(-1, centre)
		_pinch_base = gap


## A grabbed ghost follows the finger; a drag tool's ghost stretches to the finger instead.
func _drag_ghost(pos: Vector2) -> void:
	var cell := BuildCursor.cell_at_world(_world(pos))
	var cursor := _ghost.build_cursor
	if _ghost.cursor_can_stretch():
		if _ghost.cursor_is_vertical():
			cursor.extent = GridScript.floor_to_index(cell.x) - GridScript.floor_to_index(cursor.floor_number)
		else:
			cursor.extent = cell.y - cursor.column
		return
	var index := clampi(GridScript.floor_to_index(cell.x) - _grab_offset.x, 0, GridScript.FLOOR_COUNT - 1)
	cursor.set_cell(GridScript.index_to_floor(index), cell.y - _grab_offset.y)


func _end(index: int) -> void:
	var touch: Dictionary = _touches[index]
	_touches.erase(index)
	if touch["mode"] == "pinch":
		for other: Dictionary in _touches.values():
			other["mode"] = "pan"  # the finger left down keeps panning
			other["start"] = other["pos"]
		return
	if (touch["moved"] as bool) or touch["mode"] == "long":
		return
	_tap(touch["pos"] as Vector2)


func _tap(pos: Vector2) -> void:
	if _ghost.tool == "":
		selected.emit(pos)
		_click(pos)
		return
	var cell := BuildCursor.cell_at_world(_world(pos))
	var cursor := _ghost.build_cursor
	cursor.engaged = true
	cursor.set_cell(cell.x, cell.y)
	pending = true


## Replays a tap as a left click from the mouse, for the room and person windows to answer.
func _click(pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.device = 0
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = pos
		click.global_position = pos
		get_viewport().push_input(click)


func _show_info(pos: Vector2) -> void:
	long_pressed.emit(pos)
	if _tip == null:
		return
	var world := _world(pos)
	var cell := BuildCursor.cell_at_world(world)
	var scale_x := maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)
	_tip.show_at(world, pos, PersonInfo.PICK_RADIUS_PX / scale_x, "Floor %d, column %d" % [cell.x, cell.y])


## True when a control that takes the mouse is under a screen point.
func _over_gui(pos: Vector2) -> bool:
	return _hits(get_tree().root, pos)


static func _hits(node: Node, pos: Vector2) -> bool:
	for child: Node in node.get_children():
		if (child is CanvasItem and not (child as CanvasItem).visible) or (child is CanvasLayer and not (child as CanvasLayer).visible):
			continue  # a hidden branch (the photo-mode shield, a closed window) takes nothing
		var control := child as Control
		if control != null:
			if control.mouse_filter == Control.MOUSE_FILTER_STOP and Rect2(Vector2.ZERO, control.size).has_point(control.get_global_transform_with_canvas().affine_inverse() * pos):
				return true
		if _hits(child, pos):
			return true
	return false
