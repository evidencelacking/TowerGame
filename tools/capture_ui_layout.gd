extends SceneTree
## Layout capture and overlap check (#683): the real game scene in demo mode, with the dock panels, a build menu and the
## minimap open, saved as a PNG and checked for overlapping interface boxes. Needs a window.
## Run: <godot exe> --path . --windowed --position -20000,-20000 --audio-driver Dummy --script res://tools/capture_ui_layout.gd -- out=docs/shots/683/1920x1080 size=1920x1080
## Exit code 1 when two interface boxes overlap.

const VC := preload("res://scripts/view/view_consts.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
static var TMP_SAVE: String = UserFiles.path("layout_capture.sav")

var _out: String = "docs/shots/683"
var _main: Node = null


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	root.size = Vector2i(1920, 1080)
	DemoMode.forced = true
	_run()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _frames(2)
	CaptureWindow.offscreen(root)
	await _frames(3)
	var driver: SimDriver = _main.get_node("Hud/SimDriver")
	driver.autosave_enabled = false
	driver.set_paused(true)
	var banner := _main.get_node_or_null("PromotionBanner") as CanvasLayer
	if banner != null:
		banner.visible = false
	var toolbar: Toolbar = _main.get_node("Toolbar")
	var failed := false
	await _build(driver)
	var states: Array = ["plain", "room", "person", "elevator", "menu", "view", "map", "settings"]
	for state: String in states:
		await _enter(state, driver, toolbar)
		await _frames(8)
		var problems := _overlaps()
		DirAccess.make_dir_recursive_absolute(_out)
		var img := root.get_texture().get_image()
		print("%s: %s" % [state, "ok" if problems.is_empty() else "OVERLAP"])
		for p: String in problems:
			print("  ", p)
			failed = true
		img.save_png("%s/%s.png" % [_out, state])
	quit(1 if failed else 0)


## A small working tower, loaded into the running game the way a player's load does.
func _build(driver: SimDriver) -> void:
	var t := TowerSim.new(42, DemoMode.FUNDS)
	t.stars = 5
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	for f: int in range(3, 9):
		t.floors.fill_span(f, 100, 199)
	var rooms := t.rooms
	for f: int in range(3, 9):
		rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), f, 110)
		rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), f, 130)
	rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 8, 150)
	t.refresh_reach()
	for i: int in 4000:
		t.step()
	if not SaveFiles.write(t, TMP_SAVE, "layout", true) or not SaveFiles.load_into(driver.tower, TMP_SAVE):
		push_error("could not load the capture tower")
	var camera := _main.get_node("TowerCamera") as TowerCamera
	camera.set_zoom_index(1)
	camera.jump_to(Vector2(130 * VC.CELL_W, VC.floor_to_row(5) * VC.CELL_H))
	await _frames(3)


func _enter(state: String, driver: SimDriver, toolbar: Toolbar) -> void:
	var room_window := _main.get_node("RoomWindow") as RoomWindow
	var map := _main.get_node("OverviewMap") as OverviewMap
	var settings := _main.get_tree().get_first_node_in_group("settings_window")
	match state:
		"room":
			var ids: Array = driver.tower.rooms.room_ids()
			room_window.show_room(ids[0] as int, true)
		"person":
			room_window.close()
			var people := driver.tower.people
			if people.count() > 0:
				(_main.get_node("PersonWindow") as PersonWindow).open_person(people.id_at(0))
		"elevator":
			(_main.get_node("PersonWindow") as PersonWindow).close()
			var shafts: Array[int] = driver.tower.rooms.ids_of_kind("local_shaft")
			(_main.get_node("ElevatorWindow") as ElevatorWindow).show_shaft(shafts[0])
		"menu":
			(_main.get_node("ElevatorWindow") as ElevatorWindow).close()
			toolbar.toggle_category(1)
		"view":
			toolbar.close_menu()
			toolbar.set_view_menu_open(true)
			toolbar.cycle_heat()
			toolbar.cycle_heat()
			toolbar.cycle_heat()
			toolbar.cycle_heat()
		"map":
			toolbar.set_view_menu_open(false)
			OverviewMap.open = true
		"settings":
			room_window.close()
			OverviewMap.open = false
			settings.call("open")


## Visible boxes of every interface part that must not cross another: [name, rect].
func _boxes() -> Array:
	var out: Array = []
	var parts: Array = [["hud", _main.get_node("Hud/Bar")], ["toolbar", _main.get_node("Toolbar/Bar")], ["submenu", _main.get_node("Toolbar/SubMenu")],
		["viewmenu", _main.get_node("Toolbar/ViewMenu")], ["lookstrip", _main.get_node("Toolbar/LookStrip")], ["news", _main.get_node("NewsTicker/NewsRow")],
		["saverow", _main.get_node("SaveMenu").get("_top")], ["map", _main.get_node("OverviewMap").get("panel")], ["room", _main.get_node("RoomWindow").get("panel")],
		["person", _main.get_node("PersonWindow").get("panel")], ["elevator", _main.get_node("ElevatorWindow").get("panel")], ["dock", _main.get_node("Dock/Backing")],
		["legend", _main.find_child("HeatLegend", true, false)], ["messagelog", _main.get_node("MessageLog").get("_panel")]]
	for pair: Array in parts:
		var node := pair[1] as Control
		if node != null and node.is_visible_in_tree():
			out.append([pair[0], node.get_global_rect()])
	return out


func _overlaps() -> Array[String]:
	var boxes := _boxes()
	var out: Array[String] = []
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for i: int in boxes.size():
		var a: Rect2 = boxes[i][1]
		if not view.encloses(a.grow(-1.0)):
			out.append("%s leaves the window: %s" % [boxes[i][0], str(a)])
		for j: int in range(i + 1, boxes.size()):
			var b: Rect2 = boxes[j][1]
			# The dock holds the panels: containment is the point there, and the menus never reach it.
			if boxes[i][0] == "dock" or boxes[j][0] == "dock":
				continue
			if a.grow(-1.0).intersects(b.grow(-1.0)):
				out.append("%s %s overlaps %s %s" % [boxes[i][0], str(a), boxes[j][0], str(b)])
	return out
