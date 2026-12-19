extends RefCounted
## Gamepad navigation of the windows the first pass left out (#629), headless, with synthetic joypad events only, on
## the real main scene: an event card, the rush card, bulk rent, the cheats panel, the overview map, photo mode, the
## View menu and the Tower Desk (its tabs by LB and RB, its Show buttons). Each opens (from the L3 menu, or on its
## own for the cards), takes focus, is fully reachable with the D-pad, activates with A and backs out with B.

const Self := preload("res://tests/test_pad_windows.gd")
const TestEvents := preload("res://tests/test_events.gd")
const PhotoTime := preload("res://scripts/view/photo_time.gd")
const DisruptionLook := preload("res://scripts/view/disruption_look.gd")
const HeatLook := preload("res://scripts/view/heat_look.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const PeopleView := preload("res://scripts/view/people_view.gd")
const PersonInfo := preload("res://scripts/view/person_info.gd")
const TestRent := preload("res://tests/test_rent.gd")
const TestPersonWindow := preload("res://tests/test_person_window.gd")

var _pad: PadControls
var _nav: PadNav
var _main: Node


static func _button(code: int, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = code
	event.pressed = pressed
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


func _go_to(control_name: String) -> bool:
	for _i in 40:
		if _focus_name() == control_name:
			return true
		_tap(JOY_BUTTON_DPAD_DOWN)
	return _focus_name() == control_name


## Taps the shortest D-pad path from the focus to the control with this name. True if it got there.
func _seek(control_name: String) -> bool:
	var start := _nav.focused()
	if start == null:
		return false
	var came: Dictionary = {start: [] as Array[Vector2i]}
	var queue: Array[Control] = [start]
	while not queue.is_empty():
		var at: Control = queue.pop_front()
		var path: Array[Vector2i] = came[at]
		if String(at.name) == control_name:
			for dir: Vector2i in path:
				_tap({Vector2i.UP: JOY_BUTTON_DPAD_UP, Vector2i.DOWN: JOY_BUTTON_DPAD_DOWN, Vector2i.LEFT: JOY_BUTTON_DPAD_LEFT, Vector2i.RIGHT: JOY_BUTTON_DPAD_RIGHT}[dir])
			return _focus_name() == control_name
		for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := _nav.neighbor_of(at, dir)
			if next != null and not came.has(next):
				var longer: Array[Vector2i] = path.duplicate()
				longer.append(dir)
				came[next] = longer
				queue.append(next)
	return false


func _open_from_menu(entry: String) -> void:
	if not _nav.menu_open():
		_tap(JOY_BUTTON_LEFT_STICK)
		await _frames(2)  # the menu is laid out a frame after it shows
	_go_to(entry)
	_tap(JOY_BUTTON_A)
	await _frames(2)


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


## Checks a window the menu opened: it is the navigated one, focus is on a control, the D-pad reaches them all.
func _check_open(check: Callable, label: String, expected: Control) -> void:
	var controls := _nav.reachable_controls()
	check.call(_nav.window_panel() == expected and expected != null, "%s opens and is the window the pad navigates" % label)
	check.call(not controls.is_empty() and _nav.focused() != null, "%s takes focus on open" % label)
	check.call(_reach(controls) == controls.size(), "%s: the D-pad reaches all %d controls (reached %d)" % [label, controls.size(), _reach(controls)])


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
	var tower: Tower = driver.tower

	# An event card takes focus when it opens, A answers it, and B sets it aside.
	var event_window := _main.find_children("*", "EventWindow", false, false)[0] as EventWindow
	var kind := TestEvents._kind(1, 1000, 0, 1000)
	kind["title"] = "Test notice"
	kind["labels"] = ["Ignore", "Act"]
	kind["costs"] = [0, 0]
	var event_tower := TestEvents._tower(11, [kind] as Array[Dictionary])
	TestEvents._run(event_tower, 650)
	event_window.bind(event_tower)
	await _frames(2)
	check.call(_nav.window_panel() == event_window.panel and _focus_name().begins_with("Choice"), "an event card takes the focus on its first choice when it opens")
	var event_controls := _nav.reachable_controls()
	check.call(event_controls.size() == 3 and _reach(event_controls) == 3, "the D-pad reaches all three choices of the event card")
	_tap(JOY_BUTTON_DPAD_DOWN)  # the first press only shows the ring
	_tap(JOY_BUTTON_DPAD_RIGHT)
	check.call(_focus_name().ends_with("_1") or _focus_name().ends_with("_0"), "the D-pad moves between the choices")
	_tap(JOY_BUTTON_B)
	check.call(_nav.window_panel() != event_window.panel, "B sets the event card aside so building goes on")
	await _open_from_menu("Events")
	check.call(_nav.window_panel() == event_window.panel, "Answer events in the window menu brings the card back")
	_go_to("Choice%d_1" % int(EventWindow.describe(event_tower)[0]["id"]))
	_tap(JOY_BUTTON_A)
	event_window.bind(null)
	event_window.panel.visible = false
	await _frames(2)
	_tap(JOY_BUTTON_B)

	# The rush card.
	var rush := _main.find_children("*", "RushCard", false, false)[0] as RushCard
	rush.show_report({"period": 0, "riders": 40, "gave_up": 9, "compared": false, "red": true, "lines": [{"shaft": 1, "riders": 20, "avg_wait": 30, "worst_wait": 90, "gave_up": 4, "avg_stress": 5, "previous": -1}]})
	await _frames(2)
	check.call(_nav.window_panel() == rush.panel and _nav.focused() != null, "the rush card takes the focus when it opens")
	var rush_controls := _nav.reachable_controls()
	check.call(rush_controls.size() == 2 and _reach(rush_controls) == 2, "the D-pad reaches the rush card's Go and Dismiss")
	_go_to("Dismiss")
	_tap(JOY_BUTTON_A)
	await _frames(2)
	check.call(not rush.panel.visible and not _nav.modal(), "A on Dismiss closes the rush card")
	rush.show_report({"period": 0, "riders": 40, "gave_up": 9, "compared": false, "red": true, "lines": []})
	await _frames(2)
	_tap(JOY_BUTTON_B)
	check.call(_nav.window_panel() != rush.panel, "B sets the rush card aside")
	rush.dismiss()
	await _frames(2)

	# Bulk rent: opens from the menu, every control reachable, A picks a scope, B closes.
	var bulk := _main.find_children("*", "BulkRent", false, false)[0] as BulkRent
	await _open_from_menu("BulkRent")
	_check_open(check, "Bulk rent", bulk.panel)
	check.call(bulk.is_open(), "Bulk rent is open")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not bulk.is_open() and not _nav.modal(), "B closes bulk rent")

	# Bulk rent picking (#629): A on Pick rooms hands the D-pad to a cell cursor, A sets a corner and A the other, B stops.
	var ghost := _main.get_node("PlacementGhost") as PlacementGhost
	var office_tower := TestRent._two_offices()
	bulk.bind(office_tower, ghost)
	var offices: Array[int] = office_tower.rooms.ids_of_kind("office")
	offices.sort()
	var first_run: Array = office_tower.grid.run_of(offices[0])
	var last_run: Array = office_tower.grid.run_of(offices[offices.size() - 1])
	var start_col: int = mini(first_run[1] as int, last_run[1] as int)
	var end_col: int = maxi(first_run[1] as int + (first_run[2] as int), last_run[1] as int + (last_run[2] as int)) - 1
	await _open_from_menu("BulkRent")
	check.call(_seek("PickRooms"), "the D-pad reaches the Pick rooms button in bulk rent")
	_tap(JOY_BUTTON_A)
	check.call(bulk.pad_picking and bulk.pad_capture(), "A on Pick rooms starts picking")
	ghost.build_cursor.set_cell(first_run[0] as int, start_col)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	check.call(ghost.build_cursor.column == start_col + 1, "while picking, the D-pad moves the cell cursor, not the focus")
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_A)
	check.call(bulk.selection.size() == 1 and bulk.selection[0] == offices[0], "A on a room sets the first corner and selects that room")
	for _i in end_col - start_col + 1:
		_tap(JOY_BUTTON_DPAD_RIGHT)
	check.call(bulk.selection.size() == offices.size(), "moving the cursor stretches the selection over the next room (%d rooms)" % bulk.selection.size())
	_tap(JOY_BUTTON_A)
	check.call(not bulk.pad_picking and bulk.target_ids().size() == offices.size(), "A again sets the other corner, ends picking and keeps the selection")
	_seek("Level1")
	_tap(JOY_BUTTON_A)
	await _frames(2)
	check.call(bulk.status.text != "" and not bulk.pad_picking, "a level button works from the pad after picking")
	check.call(_seek("PickRooms"), "Pick rooms is reachable again")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A)  # a corner
	_tap(JOY_BUTTON_B)
	check.call(bulk.pad_picking and bulk.is_open(), "B with a corner set clears it and keeps picking")
	_tap(JOY_BUTTON_B)
	check.call(not bulk.pad_picking and bulk.is_open(), "B again stops picking and leaves bulk rent open")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not bulk.is_open(), "B once more closes bulk rent")
	bulk.bind(tower, ghost)

	# Cheats (only while the setting is on; nothing is saved).
	var was_enabled := CheatSettings.enabled
	CheatSettings.enabled = true
	var cheats := _main.find_children("*", "CheatsPanel", false, false)[0] as CheatsPanel
	await _open_from_menu("Cheats")
	_check_open(check, "Cheats", cheats.panel)
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not cheats.is_open() and not _nav.modal(), "B closes the cheats panel")
	CheatSettings.enabled = was_enabled

	# The overview map: opened by the menu, navigated while the pad has it, B hands it back and leaves it open.
	var map := _main.find_children("*", "OverviewMap", false, false)[0] as OverviewMap
	OverviewMap.open = false
	await _open_from_menu("Map")
	_check_open(check, "The overview map", map.panel)
	for _i in 10:
		if _focus_name() != "Mood":
			_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	check.call(map.filter == HeatLook.MOOD, "A on a filter button sets the map filter")
	# The pad moves the camera over the picture (#629): the D-pad steps a spot on the map, A jumps to it, up from the top edge
	# leaves the picture for the filter buttons.
	var camera := _main.get_node("TowerCamera") as TowerCamera
	check.call(_seek("Map"), "the D-pad reaches the map picture")
	var camera_before := camera.position
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_DPAD_UP)
	check.call(map.pad_point != Vector2.INF and camera.position != camera_before, "a D-pad press over the picture moves the camera (%s to %s)" % [camera_before, camera.position])
	check.call(camera.position.distance_to(OverviewMap.map_to_world(map.pad_point)) < 400.0, "the camera goes to the spot the pad is on")
	var spot := map.pad_point
	camera.jump_to(Vector2.ZERO)
	_tap(JOY_BUTTON_A)
	check.call(camera.position != Vector2.ZERO and map.pad_point == spot, "A on the picture jumps the camera to the pad's spot")
	for _i in 200:
		if _focus_name() != "Map":
			break
		_tap(JOY_BUTTON_DPAD_UP)
	check.call(_focus_name() != "Map" and map.pad_point.y <= 0.5, "up from the top edge of the picture reaches the filter buttons (focus %s)" % _focus_name())
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(map.pad_point == Vector2.INF, "handing the map back forgets the pad's spot")
	check.call(OverviewMap.open and not _nav.modal(), "B hands the map back to the build cursor and leaves it open")
	OverviewMap.open = false
	map.set_filter(HeatLook.OFF)

	# The View menu.
	var toolbar := _main.find_children("*", "Toolbar", false, false)[0] as Toolbar
	await _open_from_menu("View")
	_check_open(check, "The View menu", toolbar.pad_panel())
	check.call(toolbar.is_view_menu_open(), "the View menu is open")
	_go_to("Disruptions")
	var disruptions_before := DisruptionLook.on
	_tap(JOY_BUTTON_A)
	check.call(DisruptionLook.on != disruptions_before, "A flips the Disruptions toggle")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not toolbar.is_view_menu_open() and not _nav.modal(), "B closes the View menu")

	# The Tower Desk: tabs by LB and RB, a Show button, and B.
	var desk := _main.find_children("*", "TowerDesk", false, false)[0] as TowerDesk
	await _open_from_menu("Desk")
	_check_open(check, "The Tower Desk", desk.panel)
	var tab_before := desk.tab
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	check.call(desk.tab == (tab_before + 1) % TowerDesk.TAB_NAMES.size(), "RB moves the Desk to the next tab")
	check.call(_nav.focused() != null and _nav.focused().is_visible_in_tree(), "the Desk's focus is on a live control after a tab change")
	check.call(_focus_name() == "Tab" + TowerDesk.TAB_NAMES[desk.tab].replace(" ", ""), "after a tab change the focus is on that tab's button, not on Close")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	await _frames(2)
	check.call(desk.tab == tab_before, "LB moves the Desk back")
	var tab_controls := _nav.reachable_controls()
	check.call(_reach(tab_controls) == tab_controls.size(), "the D-pad reaches every control on the Desk's tab (%d)" % tab_controls.size())
	var tab_button := desk.panel.find_child("TabMilestones", true, false) as Button
	check.call(tab_button != null and tab_controls.has(tab_button), "the tab buttons are reachable too")
	var shows := desk.panel.find_children("Show*", "Button", true, false)
	if not shows.is_empty():
		check.call(tab_controls.has(shows[0]), "a Show button is reachable on the Next steps tab")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not desk.is_open() and not _nav.modal(), "B closes the Desk")

	# Inspect reaches a person (#629): the person window opens for a figure at the cursor, the pad navigates it and B closes it.
	var person_window := _main.get_node("PersonWindow") as PersonWindow
	var person_tower := TestPersonWindow._fixture()
	person_window.bind(person_tower, ghost, null)
	var figures := PeopleView.new().figures(person_tower)
	var best := -1
	var best_gap := INF
	for figure: Dictionary in figures:
		var centre := PersonInfo.figure_center(figure)
		var cell := BuildCursor.cell_at_world(centre)
		var cell_centre := Rect2(cell.y * VC.CELL_W, VC.floor_to_row(cell.x) * VC.CELL_H, VC.CELL_W, VC.CELL_H).get_center()
		if centre.distance_to(cell_centre) < best_gap:
			best_gap = centre.distance_to(cell_centre)
			best = int(figure["id"])
	check.call(best != -1 and best_gap < PersonInfo.PICK_RADIUS_PX, "fixture: a person stands close to a cell centre (%.1f px)" % best_gap)
	for figure: Dictionary in figures:
		if int(figure["id"]) == best:
			var at := BuildCursor.cell_at_world(PersonInfo.figure_center(figure))
			ghost.build_cursor.set_cell(at.x, at.y)
	await _open_from_menu("Inspect")
	check.call(person_window.is_open() and person_window.person_id == best, "Inspect at the cursor opens the person window on the person there")
	check.call(_nav.window_panel() == person_window.panel and _nav.focused() != null, "the pad navigates the person window")
	check.call(_go_to("FollowButton"), "the D-pad reaches the Follow button")
	_tap(JOY_BUTTON_A)
	check.call(person_window.follow_button.button_pressed, "A on Follow turns following on")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not person_window.is_open() and not _nav.modal(), "B closes the person window")

	# Photo mode: the controls strip is navigated, A on a time preset changes the time, B leaves.
	var photo := _main.find_children("*", "PhotoMode", false, false)[0] as PhotoMode
	await _open_from_menu("Photo")
	check.call(photo.active, "Photo mode starts from the window menu")
	_check_open(check, "Photo mode", photo.pad_panel())
	_go_to("Time1")
	_tap(JOY_BUTTON_A)
	check.call(PhotoTime.override_minute == PhotoTime.PRESETS[0], "A on a time preset sets the photo time")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	check.call(not photo.active and not _nav.modal(), "B leaves photo mode")
	check.call(tower != null, "the tower survived all this")

	root.remove_child(_main)
	_main.free()
	StartMenu.shown = true
	KeyBindings.read(ConfigFile.new())
