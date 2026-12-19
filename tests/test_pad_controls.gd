extends RefCounted
## The gamepad build cursor (#628), headless, with synthetic joypad events and no mouse or key input: a lobby,
## floors, a shaft, a car and an office are built through the pad alone, the repeat, dead zone and stick
## rules, rebinding a pad button saved and reloaded, and which device the hints follow.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Self := preload("res://tests/test_pad_controls.gd")
static var TEST_PATH: String = UserFiles.path("test_pad_628.cfg")

var _pad: PadControls
var _ghost: PlacementGhost
var _toolbar: Toolbar
var _camera: TowerCamera
var _keys: BuildKeys
var _driver: SimDriver


static func _button(code: int, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = code
	event.pressed = pressed
	return event


static func _axis(axis: int, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func _tap(code: int) -> void:
	_pad.handle(_button(code, true))
	_pad.handle(_button(code, false))


## Holds a pad button for `steps` frames of 0.1 s, so a direction moves once, waits, then repeats.
func _hold_for(code: int, seconds: float) -> void:
	_pad.handle(_button(code, true))
	_pad.step(0.0)
	var frames := int(seconds / 0.1)
	for _i in frames:
		_pad.step(0.1)
	_pad.handle(_button(code, false))
	_pad.step(0.0)


## Stretches the cursor `count` cells with R3 held and up pressed (one move per tap of the direction).
func _stretch(count: int) -> void:
	_pad.handle(_button(JOY_BUTTON_RIGHT_STICK, true))
	for _i in count:
		_pad.handle(_button(JOY_BUTTON_DPAD_UP, true))
		_pad.step(0.0)
		_pad.handle(_button(JOY_BUTTON_DPAD_UP, false))
		_pad.step(0.0)
	_pad.handle(_button(JOY_BUTTON_RIGHT_STICK, false))


## Opens the build menu on the active tool's category, moves down `down` items and picks one.
func _pick(cycles: int, down: int) -> void:
	for _i in cycles:
		_tap(JOY_BUTTON_RIGHT_SHOULDER)
	for _i in down:
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)


func _place_at(floor_number: int, column: int) -> void:
	_ghost.build_cursor.set_cell(floor_number, column)
	_tap(JOY_BUTTON_A)
	_ghost.tower.step()


static func run(check: Callable) -> void:
	await Self.new()._run(check)


func _run(check: Callable) -> void:
	KeyBindings.read(ConfigFile.new())
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var holder := Node.new()
	root.add_child(holder)
	await (Engine.get_main_loop() as SceneTree).process_frame  # the root is still starting up
	_ghost = PlacementGhost.new()
	var t := TowerSim.new(1, 5000000)
	_ghost.set_tower(t)
	_toolbar = Toolbar.new()
	_toolbar.bind(_ghost)
	_camera = TowerCamera.new()
	_driver = SimDriver.new()
	_driver.tower = t
	_keys = BuildKeys.new()
	_pad = PadControls.new()
	for node: Node in [_ghost, _camera, _driver, _keys, _pad]:
		holder.add_child(node)
	_keys.bind(_ghost, _toolbar, _camera)
	_pad.bind(_keys, _ghost, _toolbar, _camera, _driver, null)
	await (Engine.get_main_loop() as SceneTree).process_frame
	_driver.set_paused(true)

	# Build with the pad alone: lobby, two floors, a shaft, a car, an office.
	_tap(JOY_BUTTON_A)
	check.call(_toolbar.open_category() == 0, "A with no tool opens the build menu")
	_tap(JOY_BUTTON_A)
	check.call(_ghost.tool == "lobby" and _ghost.build_cursor.engaged and _toolbar.open_category() == -1, "A in the menu picks the highlighted item and hands the cursor to the pad")
	_ghost.build_cursor.set_cell(1, 100)
	_stretch(19)
	check.call(_ghost.build_cursor.extent == 19, "R3 held with up stretches a lobby sideways")
	_tap(JOY_BUTTON_A)
	t.step()
	check.call(t.floors.has_lobby(), "A places the lobby")
	_pick(1, 1)  # RB reopens the Structure menu on the tool's category; one down is the floor tool
	check.call(_ghost.tool == "floor", "the D-pad moves the menu highlight and A picks the floor tool")
	for floor_number in [2, 3]:
		_ghost.build_cursor.set_cell(floor_number, 100)
		_stretch(19)
		_tap(JOY_BUTTON_A)
		t.step()
	check.call(t.floors.is_floor(2) and t.floors.is_floor(3), "floors 2 and 3 are built")
	_pick(2, 0)  # Structure is open; RB again goes on to Elevators; the first item is the local shaft
	check.call(_ghost.tool == "local_shaft", "RB cycles to the next build category")
	_ghost.build_cursor.set_cell(1, 102)
	_stretch(2)
	_tap(JOY_BUTTON_A)
	t.step()
	check.call(t.rooms.shaft_count() == 1, "a shaft is stretched and placed")
	_pick(1, 1)
	check.call(_ghost.tool == "local_car", "the car tool is picked from the pad")
	_place_at(1, 102)
	check.call(t.rooms.car_count(t.rooms.shaft_ids()[0]) == 1, "a car is placed in the shaft")
	_pick(2, 0)
	check.call(_ghost.tool == "office", "RB reaches the Rooms category; the office is first")
	_place_at(3, 110)
	check.call(t.rooms.kind_of(t.rooms.room_ids()[-1]) == "office", "an office is placed on floor 3")

	# Cancel, bulldoze, pause, speed, zoom.
	_tap(JOY_BUTTON_B)
	check.call(_ghost.tool == "", "B cancels the tool")
	_tap(JOY_BUTTON_X)
	check.call(_ghost.tool == PlacementGhost.BULLDOZE and _ghost.build_cursor.engaged, "X picks the bulldoze tool")
	_tap(JOY_BUTTON_X)
	check.call(_ghost.tool == "", "X again puts it away")
	_tap(JOY_BUTTON_START)
	check.call(not _driver.paused, "Start resumes")
	_tap(JOY_BUTTON_START)
	check.call(_driver.paused, "and pauses")
	_tap(JOY_BUTTON_BACK)
	check.call(_driver.speed_index == 1, "Back cycles the speed")
	_tap(JOY_BUTTON_BACK)
	_tap(JOY_BUTTON_BACK)
	check.call(_driver.speed_index == 0, "and wraps round")
	var zoom_before := _camera.zoom.x
	_pad.handle(_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0))
	_pad.handle(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	check.call(_camera.zoom.x > zoom_before, "RT zooms in")
	_pad.handle(_axis(JOY_AXIS_TRIGGER_LEFT, 1.0))
	_pad.handle(_axis(JOY_AXIS_TRIGGER_LEFT, 0.0))
	check.call(_camera.zoom.x == zoom_before, "LT zooms out")

	# Cursor movement: a first step at once, a pause, then repeats; a far-tilted stick moves 10.
	_ghost.set_tool("office")
	_ghost.build_cursor.set_cell(5, 50)
	_ghost.build_cursor.engaged = true
	_hold_for(JOY_BUTTON_DPAD_RIGHT, 0.3)
	check.call(_ghost.build_cursor.column == 51, "a held direction moves once and waits out the initial delay")
	_hold_for(JOY_BUTTON_DPAD_RIGHT, 0.7)
	check.call(_ghost.build_cursor.column > 53, "then repeats while held")
	_ghost.build_cursor.set_cell(5, 50)
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.2))
	_pad.step(0.0)
	check.call(_ghost.build_cursor.column == 50, "a stick inside the dead zone does nothing")
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.4))
	_pad.step(0.0)
	check.call(_ghost.build_cursor.column == 51, "a light tilt past the dead zone moves one")
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.0))
	_pad.step(0.0)
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.9))
	_pad.step(0.0)
	check.call(_ghost.build_cursor.column == 61, "a tilt past half moves 10")
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.0))
	_pad.step(0.0)
	KeyBindings.pad_dead_zone = 50
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.4))
	_pad.step(0.0)
	check.call(_ghost.build_cursor.column == 61, "a larger dead zone setting ignores the same tilt")
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.0))
	KeyBindings.reset_pad()
	var before := _camera.position
	_ghost.set_tool("")
	_pad.handle(_axis(JOY_AXIS_RIGHT_X, 1.0))
	_pad.step(0.1)
	check.call(_camera._focus.x > before.x - 0.01 and _camera._focus != Vector2.ZERO, "the right stick pans the camera")
	_pad.handle(_axis(JOY_AXIS_RIGHT_X, 0.0))

	# Hints follow the last device used.
	check.call(KeyBindings.pad_active, "pad events make the hints the pad's")
	_pad._input(InputEventKey.new())
	check.call(not KeyBindings.pad_active, "a key press brings the keyboard hints back")
	check.call("A build" in PadControls.hint_text(), "the hint line names the bound buttons")

	# Rebinding is saved and reloaded; bad values fall back.
	check.call(KeyBindings.is_pad(_button(JOY_BUTTON_A, true), "pad_place"), "A is bound to build by default")
	KeyBindings.pad_bindings["pad_place"] = JOY_BUTTON_Y  # set_pad_binding would save to the real settings file
	check.call(not KeyBindings.set_pad_binding("pad_place", 999) and not KeyBindings.set_pad_binding("nope", JOY_BUTTON_A), "an unknown button or action is refused")
	KeyBindings.pad_dead_zone = 40
	var config := ConfigFile.new()
	KeyBindings.write(config)
	config.save(TEST_PATH)
	KeyBindings.reset_pad()
	var back := ConfigFile.new()
	back.load(TEST_PATH)
	KeyBindings.read(back)
	check.call(KeyBindings.pad_code("pad_place") == JOY_BUTTON_Y and KeyBindings.is_pad(_button(JOY_BUTTON_Y, true), "pad_place"), "a rebound pad button survives a reload")
	check.call(KeyBindings.pad_code("pad_cancel") == JOY_BUTTON_B and KeyBindings.pad_dead_zone == 40, "other pad buttons keep their default and the dead zone is saved")
	var bad := ConfigFile.new()
	bad.set_value("pad", "pad_place", "nope")
	bad.set_value("pad", "pad_cancel", 9999)
	bad.set_value("pad", "dead_zone", "wide")
	KeyBindings.read(bad)
	check.call(KeyBindings.pad_code("pad_place") == JOY_BUTTON_A and KeyBindings.pad_code("pad_cancel") == JOY_BUTTON_B and KeyBindings.pad_dead_zone == 25, "wrong pad entries fall back to the defaults")
	KeyBindings.read(ConfigFile.new())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))

	_toolbar.free()
	holder.free()
