extends SceneTree
## Documentation capture for #613: keyboard-only building. Starts the demo game, builds a lobby and floors with
## key events only, then shows the build menu with its number keys and a shaft ghost stretched with Shift+Up.
## Needs a window, placed off screen (see the run line in the pull request). Writes <out>_menu.png and
## <out>_shaft.png. Quits with 1 when a step did not happen.

const GridScript := preload("res://scripts/sim/grid.gd")
const MAX_PRESSES := 200  ## No loop below presses more keys than this.

var _out: String = "docs/shots/keyboard_build"
var _main: Node
var _ghost: PlacementGhost
var _toolbar: Toolbar
var _driver: SimDriver


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	DemoMode.forced = true
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	_run()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: Key, shift: bool = false) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		e.shift_pressed = shift
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _wait(1)


func _fail(what: String) -> void:
	push_error("keyboard capture: " + what)
	quit(1)


## Arrow keys until the cursor is on a floor and column; false if it never gets there.
func _go(floor_number: int, column: int) -> bool:
	var cursor: BuildCursor = _ghost.build_cursor
	for i in MAX_PRESSES:
		if cursor.engaged and cursor.floor_number == floor_number and cursor.column == column:
			return true
		if not cursor.engaged or cursor.column == column:
			var up: bool = GridScript.floor_to_index(floor_number) > GridScript.floor_to_index(cursor.floor_number)
			await _key(KEY_UP if up else KEY_DOWN)
		else:
			await _key(KEY_RIGHT if cursor.column < column else KEY_LEFT, absi(cursor.column - column) >= 10)
	return false


func _run() -> void:
	await _wait(2)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)  # DisplaySettings applied the saved full screen
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_position(Vector2i(-20000, -20000))
	await _wait(10)
	_driver = _main.get_node("Hud/SimDriver")
	_ghost = _main.get_node("PlacementGhost")
	_toolbar = _main.get_node("Toolbar")
	(_main.get_node("TowerCamera") as TowerCamera).set_zoom_index(2)
	await _key(KEY_TAB)
	await _key(KEY_1)  # the lobby tool
	if _ghost.tool != "lobby" or not await _go(1, 200):
		return _fail("could not pick the lobby and reach floor 1, column 200")
	for i in 39:
		await _key(KEY_UP, true)
	await _key(KEY_ENTER)
	await _key(KEY_F)  # floors above it, so a shaft has something to span
	for level in [2, 3]:
		if not await _go(level, 200):
			return _fail("could not reach floor %d" % level)
		for i in 29:
			await _key(KEY_UP, true)
		await _key(KEY_ENTER)
	for i in 30:
		_driver.run_frame(0.1)
	var tower: Tower = _driver.tower
	if not tower.floors.has_floor(3, 229) or tower.floors.lobby_span().is_empty():
		return _fail("the lobby and floors were not built")
	for i in 12:  # Tab on to the Elevators category (the second), which lists its number keys
		await _key(KEY_TAB)
		if _toolbar.open_category() == 1:
			break
	if _toolbar.open_category() != 1:
		return _fail("the Elevators menu did not open")
	await _wait(8)
	_save(_out + "_menu.png")
	await _key(KEY_1)  # the local shaft
	if _ghost.tool != "local_shaft" or not await _go(1, 222):
		return _fail("could not pick the shaft and reach column 222")
	await _key(KEY_UP, true)
	await _key(KEY_UP, true)
	await _wait(8)
	if not _ghost.result.get("valid", false):
		return _fail("the stretched shaft ghost is not valid: %s" % _ghost.result.get("text", ""))
	_save(_out + "_shaft.png")
	quit(0)


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path))
