extends RefCounted
## Gamepad navigation of windows and menus (#629), headless, with synthetic joypad events and no mouse or key
## input, on the real main scene: the L3 window menu opens each window, every control in it can be reached with
## the D-pad, A activates, B closes, LB and RB switch tabs, an alert takes focus when it opens, and the hints
## follow the last device. Settings are changed on the real controls with their saving handlers swapped out,
## so nothing is written to user://settings.cfg.

const Self := preload("res://tests/test_pad_nav.gd")
const TestRent := preload("res://tests/test_rent.gd")

var _pad: PadControls
var _nav: PadNav
var _main: Node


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


func _frames(n: int) -> void:
	for _i in n:
		await (Engine.get_main_loop() as SceneTree).process_frame


static func run(check: Callable) -> void:
	await Self.new()._run(check)


func _focus_name() -> String:
	var focus := _nav.focused()
	return String(focus.name) if focus != null else ""


## Presses down until the named control has the focus (or gives up after 30 presses).
func _go_to(control_name: String) -> bool:
	for _i in 30:
		if _focus_name() == control_name:
			return true
		_tap(JOY_BUTTON_DPAD_DOWN)
	return _focus_name() == control_name


## Opens a window through the L3 menu using only pad events.
func _open_from_menu(entry: String) -> void:
	if not _nav.menu_open():
		_tap(JOY_BUTTON_LEFT_STICK)
	_go_to(entry)
	_tap(JOY_BUTTON_A)
	await _frames(2)


## How many controls the D-pad reaches from the first focus, against how many there are.
func _reach(window_controls: Array[Control]) -> int:
	if window_controls.is_empty():
		return 0
	var seen: Dictionary = {window_controls[0]: true}
	var queue: Array[Control] = [window_controls[0]]
	while not queue.is_empty():
		var at: Control = queue.pop_back()
		for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := _nav.neighbor_of(at, dir)
			if next != null and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen.size()


func _run(check: Callable) -> void:
	KeyBindings.read(ConfigFile.new())
	StartMenu.shown = true
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _frames(3)
	_pad = _main.get_node("PadControls") as PadControls
	_nav = _pad.get_node("PadNav") as PadNav
	var driver := _main.get_node("Hud/SimDriver") as SimDriver
	driver.set_paused(true)
	var ghost := _main.get_node("PlacementGhost") as PlacementGhost

	check.call(not _nav.modal(), "no window is open at the start, so the pad builds")
	_tap(JOY_BUTTON_LEFT_STICK)
	await _frames(2)
	check.call(_nav.menu_open() and _nav.modal() and _focus_name() == "Inspect", "L3 opens the window menu with the first entry focused")
	check.call(KeyBindings.pad_active, "the hints are the pad's while it drives")
	_tap(JOY_BUTTON_B)
	check.call(not _nav.menu_open() and not _nav.modal(), "B closes the window menu")

	# Every window opens from the menu, is fully reachable, and closes on B.
	var windows: Array = [["Finance", FinanceWindow], ["Stars", TowerDesk], ["Settings", SettingsWindow], ["Save", SaveMenu], ["Load", SaveMenu], ["Quit", QuitConfirm]]
	for pair: Array in windows:
		var entry: String = pair[0]
		await _open_from_menu(entry)
		var panel := _nav.window_panel()
		var layer: Node = panel.get_parent() if panel != null else null
		if panel != null and panel.has_meta("owner_layer"):
			layer = panel.get_meta("owner_layer") as Node  # the Desk's panel sits in the dock
		check.call(panel != null and is_instance_of(layer, pair[1]), "%s opens from the window menu through the pad" % entry)
		var controls := _nav.reachable_controls()
		check.call(controls.is_empty() or _nav.focused() != null, "%s takes focus when it opens (if it has controls)" % entry)
		check.call(_reach(controls) == controls.size(), "%s: the D-pad reaches all %d controls (reached %d)" % [entry, controls.size(), _reach(controls)])
		_tap(JOY_BUTTON_B)
		await _frames(2)
		check.call(not _nav.modal(), "B closes %s" % entry)

	# Quit confirm starts on Cancel, and A on it closes the dialog without quitting.
	await _open_from_menu("Quit")
	check.call(_focus_name() == "Cancel", "the quit confirm starts on Cancel")
	_tap(JOY_BUTTON_A)
	await _frames(2)
	check.call(not _nav.modal(), "A on Cancel closes the quit confirm")

	# Settings: tabs by bumper, a slider and a toggle by pad, saving handlers swapped out.
	await _open_from_menu("Settings")
	var window := _nav.window_panel()
	var tabs := window.find_child("Tabs", true, false) as TabContainer
	var first_tab := tabs.current_tab
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check.call(tabs.current_tab == (first_tab + 1) % tabs.get_tab_count(), "RB switches to the next settings tab")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	check.call(tabs.current_tab == first_tab, "LB switches back")
	tabs.current_tab = tabs.get_tab_idx_from_control(window.find_child("SoundOn", true, false).get_parent())
	await _frames(1)
	var volume := window.find_child("MasterVolume", true, false) as HSlider
	var mute := window.find_child("SoundOn", true, false) as CheckButton
	var changes: Array[float] = []
	for control: Control in [volume, mute]:
		for signal_name: String in ["value_changed", "toggled"]:
			if control.has_signal(signal_name):
				for connection: Dictionary in control.get_signal_connection_list(signal_name):
					control.disconnect(signal_name, connection["callable"] as Callable)
	volume.value_changed.connect(func(v: float) -> void: changes.append(v))
	var toggled: Array[bool] = []
	mute.toggled.connect(func(on: bool) -> void: toggled.append(on))
	_tap(JOY_BUTTON_DPAD_UP)  # a fresh tab: make sure the focus is on the first control, then walk to the slider
	check.call(_go_to("MasterVolume"), "the D-pad walks down to the master volume slider")
	var before := volume.value
	_tap(JOY_BUTTON_DPAD_LEFT)
	check.call(volume.value == before - volume.step and changes.size() == 1, "D-pad left lowers a focused slider by a step")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	check.call(volume.value == before, "D-pad right raises it again")
	_pad.handle(_axis(JOY_AXIS_LEFT_X, -0.9))
	_pad.handle(_axis(JOY_AXIS_LEFT_X, 0.0))
	check.call(volume.value == before - volume.step, "the left stick moves a slider too")
	volume.value = before
	_tap(JOY_BUTTON_DPAD_UP)
	check.call(_focus_name() == "SoundOn", "D-pad up goes back to the toggle")
	_tap(JOY_BUTTON_A)
	check.call(toggled.size() == 1 and mute.button_pressed == toggled[0], "A flips a toggle")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not _nav.modal(), "B closes the settings window")

	# The build cursor and camera stand still while a window is open.
	ghost.set_tool("office")
	ghost.build_cursor.set_cell(5, 50)
	ghost.build_cursor.engaged = true
	_tap(JOY_BUTTON_LEFT_STICK)
	await _frames(2)
	_pad.handle(_button(JOY_BUTTON_DPAD_RIGHT, true))
	_pad.step(0.5)
	_pad.handle(_button(JOY_BUTTON_DPAD_RIGHT, false))
	check.call(ghost.build_cursor.column == 50 and ghost.tool == "office", "the cursor does not move, and the tool stays, behind an open window")
	_tap(JOY_BUTTON_B)
	ghost.set_tool("")

	# An alert takes focus when it opens; B sets it aside; the menu brings it back.
	var tower: Tower = driver.tower
	var fire := _main.find_children("*", "FireDialog", false, false)[0] as FireDialog
	fire.set_process(false)  # it hides itself with no fire in the sim; this test only needs it open
	fire.panel.visible = true
	await _frames(1)
	var fire_panel := _nav.window_panel()
	check.call(fire_panel == fire.panel and _nav.focused() == fire.pay_button, "an open fire dialog takes the focus, on its first button")
	_tap(JOY_BUTTON_B)
	check.call(_nav.window_panel() != fire.panel, "B sets the dialog aside so building can go on")
	fire.panel.visible = false
	await _frames(2)
	check.call(tower != null and not _nav.modal(), "nothing is modal once the dialog is gone")

	# Inspect: the room window opens for the cell under the cursor.
	var office_tower := TestRent._two_offices()
	var room_window := _main.get_node("RoomWindow") as RoomWindow
	room_window.bind(office_tower, ghost)
	var wanted: int = office_tower.rooms.room_ids()[0]
	var run: Array = office_tower.grid.run_of(wanted)
	ghost.build_cursor.set_cell(run[0] as int, run[1] as int)
	await _open_from_menu("Inspect")
	var inspected := room_window.room_id == wanted
	check.call(inspected and _nav.modal(), "Inspect at the cursor opens the room window, and the pad can navigate it")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not room_window.is_open(), "B closes the room window")

	# Hints follow the last device used.
	_pad._input(InputEventKey.new())
	check.call(not KeyBindings.pad_active, "a key press brings the keyboard hints back")
	check.call("windows" in PadControls.hint_text(), "the build hint line names the window menu button")

	root.remove_child(_main)
	_main.free()

	# The start menu: the first entry is focused, A opens the New game screen, whose every control is reachable,
	# and B returns to the main column.
	StartMenu.shown = false
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _frames(3)
	_pad = _main.get_node("PadControls") as PadControls
	_nav = _pad.get_node("PadNav") as PadNav
	check.call(_nav.modal() and _nav.window_panel() != null, "the start menu counts as a window the pad navigates")
	_tap(JOY_BUTTON_DPAD_DOWN)  # the first press shows the focus
	check.call(_focus_name() == "NewGame", "the start menu starts on New game")
	var main_column := _nav.window_panel()
	_tap(JOY_BUTTON_A)
	await _frames(2)
	var setup := _nav.window_panel()
	var setup_controls := _nav.reachable_controls()
	check.call(setup != main_column and setup_controls.size() > 2 and _reach(setup_controls) == setup_controls.size(), "A opens the New game screen and the D-pad reaches all %d of its controls" % setup_controls.size())
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(_nav.window_panel() == main_column, "B backs out of the New game screen to the start menu")
	_tap(JOY_BUTTON_DPAD_DOWN)
	check.call(_focus_name() == "Scenarios", "D-pad down moves down the start menu")
	root.remove_child(_main)
	_main.free()
	StartMenu.shown = true
	KeyBindings.read(ConfigFile.new())
