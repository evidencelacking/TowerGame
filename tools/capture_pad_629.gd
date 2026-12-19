extends SceneTree
## Documentation capture for the second gamepad window pass (#629): the Tower Desk, the View menu, bulk rent, the
## overview map and an event card, each with the focus ring and button hints, driven only by synthetic joypad events.
## Each shot first checks that the pad really is navigating the window it shows, and the run fails if not.
## Needs a window. Run: <godot exe> --windowed --position -20000,-20000 --audio-driver Dummy --path . --script res://tools/capture_pad_629.gd -- out=docs/shots/629
## A frame cap ends a hung run.

const MAX_FRAMES := 900
const TestEvents := preload("res://tests/test_events.gd")
const TestPersonWindow := preload("res://tests/test_person_window.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const PeopleView := preload("res://scripts/view/people_view.gd")
const PersonInfo := preload("res://scripts/view/person_info.gd")
const VC := preload("res://scripts/view/view_consts.gd")

var _out: String = "docs/shots/629"
var _main: Node = null
var _count: int = 0
var _pad: PadControls
var _nav: PadNav


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	StartMenu.shown = true
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_count += 1
		if _count > MAX_FRAMES:
			push_error("capture ran past the frame cap")
			quit(1)
			return


func _tap(code: int) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = pressed
		_pad.handle(event)


## Saves a shot of the window the pad is navigating; quits with an error when that is not `expected`.
func _shot(shot_name: String, expected: Control) -> void:
	await _frames(8)
	if expected == null or _nav.window_panel() != expected or _nav.focused() == null:
		push_error("%s: the pad is not navigating the window the shot is meant to show" % shot_name)
		quit(1)
		return
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_out, shot_name]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var code := root.get_texture().get_image().save_png(path)
	print("saved ", path, " code ", code)
	if code != OK:
		quit(1)


## Opens a window from the L3 menu: down to the entry (at most 30 presses), then A.
func _open(entry: String) -> void:
	if not _nav.menu_open():
		_tap(JOY_BUTTON_LEFT_STICK)
		await _frames(2)
	for _i in 30:
		if _nav.focused() != null and String(_nav.focused().name) == entry:
			break
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	await _frames(3)


func _run() -> void:
	await _frames(20)
	CaptureWindow.offscreen(root)
	await _frames(4)
	root.warp_mouse(Vector2(1900, 1000))
	_pad = _main.get_node("PadControls") as PadControls
	_nav = _pad.get_node("PadNav") as PadNav
	(_main.get_node("Hud/SimDriver") as SimDriver).set_paused(true)

	await _open("Desk")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	await _shot("pad_desk", (_main.find_children("*", "TowerDesk", false, false)[0] as TowerDesk).panel)
	_tap(JOY_BUTTON_B)

	await _open("View")
	await _shot("pad_view_menu", (_main.find_children("*", "Toolbar", false, false)[0] as Toolbar).pad_panel())
	_tap(JOY_BUTTON_B)

	await _open("BulkRent")
	await _shot("pad_bulk_rent", (_main.find_children("*", "BulkRent", false, false)[0] as BulkRent).panel)
	_tap(JOY_BUTTON_B)

	await _open("Map")
	await _shot("pad_overview_map", (_main.find_children("*", "OverviewMap", false, false)[0] as OverviewMap).panel)
	_tap(JOY_BUTTON_B)

	# Rooms to look at: offices on floor 3 of the running tower, so the picking frame has something under it.
	var tower := (_main.get_node("Hud/SimDriver") as SimDriver).tower
	var camera := _main.get_node("TowerCamera") as TowerCamera
	var ghost := _main.get_node("PlacementGhost") as PlacementGhost
	if tower.floors.is_floor(1):
		tower.floors.fill_span(3, 100, 131)
	else:
		tower.floors.build_lobby(tower.ledger, 0, 1, 100, 131, 2)
		tower.floors.fill_span(3, 100, 131)
	for col: int in [104, 112, 120]:
		tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("office"), 3, col)
	camera.jump_to(Vector2(112.0 * VC.CELL_W, VC.floor_to_row(3) * VC.CELL_H))
	await _frames(3)

	# The map, steered by the pad: the spot is the cross, the white frame is where the camera now looks.
	await _open("Map")
	var map := _main.find_children("*", "OverviewMap", false, false)[0] as OverviewMap
	for _i in 60:
		if _nav.focused() != null and String(_nav.focused().name) == "Map":
			break
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	await _shot("pad_overview_map_steer", map.panel)
	_tap(JOY_BUTTON_B)
	camera.jump_to(Vector2(112.0 * VC.CELL_W, VC.floor_to_row(3) * VC.CELL_H))
	await _frames(3)

	# Bulk rent: the pad picks a rectangle of rooms.
	var bulk := _main.find_children("*", "BulkRent", false, false)[0] as BulkRent
	await _open("BulkRent")
	for _i in 8:
		if _nav.focused() != null and String(_nav.focused().name) == "PickRooms":
			break
		_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	ghost.build_cursor.set_cell(3, 104)
	_tap(JOY_BUTTON_A)
	for _i in 20:
		_tap(JOY_BUTTON_DPAD_RIGHT)
	await _shot("pad_bulk_rent_pick", bulk.panel)
	_tap(JOY_BUTTON_B)
	_tap(JOY_BUTTON_B)
	_tap(JOY_BUTTON_B)

	# Inspect at the cursor on a person: the person window, navigated by the pad.
	var person_window := _main.get_node("PersonWindow") as PersonWindow
	var person_tower := TestPersonWindow._fixture()
	person_window.bind(person_tower, ghost, null)
	var found := -1
	var best_gap := INF
	var spot := Vector2i.ZERO
	for figure: Dictionary in PeopleView.new().figures(person_tower):
		var centre := PersonInfo.figure_center(figure)
		var cell := BuildCursor.cell_at_world(centre)
		var gap := centre.distance_to(Rect2(cell.y * VC.CELL_W, VC.floor_to_row(cell.x) * VC.CELL_H, VC.CELL_W, VC.CELL_H).get_center())
		if gap < best_gap:
			best_gap = gap
			found = int(figure["id"])
			spot = cell
	ghost.build_cursor.set_cell(spot.x, spot.y)
	await _open("Inspect")
	if not person_window.is_open() or person_window.person_id != found:
		push_error("Inspect did not open the person window")
		quit(1)
		return
	await _shot("pad_person_window", person_window.panel)
	_tap(JOY_BUTTON_B)

	var events := _main.find_children("*", "EventWindow", false, false)[0] as EventWindow
	var kind := TestEvents._kind(1, 1000, 0, 1000)
	kind["title"] = "Test notice"
	kind["text"] = "Something happened in the tower."
	kind["labels"] = ["Ignore", "Act"]
	kind["costs"] = [0, 0]
	var event_tower := TestEvents._tower(11, [kind] as Array[Dictionary])
	TestEvents._run(event_tower, 650)
	events.bind(event_tower)
	await _frames(2)
	await _shot("pad_event_card", events.panel)
	quit(0)
