class_name BuildKeys
extends Node
## Keyboard-only building (#613): the input layer for the build cursor. Arrow keys move the placement
## ghost one unit or floor (Shift: 10), Shift plus up or down stretches a shaft, lobby or floor, Enter or
## Space builds, Tab and the number keys pick from the build menu, Esc closes the menu or cancels the tool.
## It only drives the BuildCursor, the toolbar and the camera; the ghost judges the cell and sends the same
## command a click would, so the sim cannot tell the keyboard from the mouse. View only. Every key is in the
## KeyBindings table. Added after the other nodes so its keys are seen first.

var _ghost: PlacementGhost
var _toolbar: Toolbar
var _camera: TowerCamera


func bind(ghost: PlacementGhost, toolbar: Toolbar, camera: TowerCamera) -> void:
	_ghost = ghost
	_toolbar = toolbar
	_camera = camera


func _process(_delta: float) -> void:
	if _camera != null and _ghost != null:  # the arrows move the cursor, not the view, while a tool is in hand
		_camera.arrows_pan = _ghost.tool == ""


func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and motion.device != InputEvent.DEVICE_ID_EMULATION and _ghost != null and _ghost.build_cursor.engaged and motion.relative != Vector2.ZERO:
		_ghost.release_cursor()  # the mouse took over again


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or _ghost == null or _toolbar == null or key.ctrl_pressed or key.alt_pressed:
		return
	var consumed := false
	if not key.echo:
		consumed = _menu_key(key)
	if not consumed and _ghost.tool != "":
		consumed = _cursor_key(key)
	if consumed:
		get_viewport().set_input_as_handled()


## Tab, the number keys and Esc while the build menu is open. True when the key was used.
func _menu_key(key: InputEventKey) -> bool:
	if KeyBindings.is_key(key, "build_menu"):
		_toolbar.cycle_category(-1 if key.shift_pressed else 1)
		return true
	if _toolbar.open_category() < 0:
		return false
	if key.keycode == KEY_ESCAPE:
		_toolbar.close_menu()
		return true
	for slot in KeyBindings.PICK_COUNT:
		if KeyBindings.is_key(key, "build_pick_%d" % (slot + 1)):
			if _toolbar.pick_in_open(slot):
				engage()  # a tool picked from the keyboard is placed from the keyboard
			return true
	return false


## The arrows and the place keys while a tool is in hand. True when the key was used.
func _cursor_key(key: InputEventKey) -> bool:
	var cursor := _ghost.build_cursor
	var rows := 0
	var columns := 0
	if KeyBindings.is_key(key, "build_left"):
		columns = -1
	elif KeyBindings.is_key(key, "build_right"):
		columns = 1
	elif KeyBindings.is_key(key, "build_up"):
		rows = 1
	elif KeyBindings.is_key(key, "build_down"):
		rows = -1
	if rows != 0 or columns != 0:
		engage()
		if rows != 0 and key.shift_pressed and _ghost.cursor_can_stretch():
			cursor.stretch(rows, _ghost.cursor_is_vertical())
		else:
			cursor.move(rows, columns, key.shift_pressed)
		_camera.reveal(cursor.world_rect(_ghost.cursor_is_vertical()))
		return true
	if cursor.engaged and not key.echo and (KeyBindings.is_key(key, "build_place") or KeyBindings.is_key(key, "build_place_alt")
			or key.keycode == KEY_KP_ENTER):
		_ghost.place_at_cursor()
		return true
	return false


## Hands the ghost to the keyboard. The cursor starts at the middle of the view, unless it is already on screen.
func engage() -> void:
	var cursor := _ghost.build_cursor
	if cursor.engaged:
		return
	cursor.engaged = true
	var centre := BuildCursor.cell_at_world(_camera.position)
	var view := Rect2(_camera.position - get_viewport().get_visible_rect().size / (2.0 * _camera.zoom.x),
		get_viewport().get_visible_rect().size / _camera.zoom.x)
	if not view.encloses(cursor.world_rect(false)):
		cursor.set_cell(centre.x, centre.y)
	_camera.reveal(cursor.world_rect(_ghost.cursor_is_vertical()))
