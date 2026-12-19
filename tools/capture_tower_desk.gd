extends SceneTree
## Shots of the Tower Desk (#692): each tab and the quarter card, in the real game scene with a working tower. Needs a window.
## Run it under timeout with the capture flags (--windowed --position -20000,-20000 --audio-driver Dummy), script args after --:
## out=docs/shots/692/1920x1080 size=1920x1080
## Exit code 1 when a tab lacks its marker node (the rows, the goal bars, the four approaches, the card) or its panel
## leaves the dock, so a shot of an empty or broken Desk fails instead of passing.

const VC := preload("res://scripts/view/view_consts.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Finance := preload("res://scripts/sim/finance.gd")
static var TMP_SAVE: String = UserFiles.path("desk_capture.sav")
const SHOTS: Array = [
	["next", TowerDesk.Tab.NEXT, false, "Row1"],
	["milestones", TowerDesk.Tab.MILESTONES, false, "GoalBlock"],
	["approaches", TowerDesk.Tab.APPROACHES, false, "Approach_mixed_use"],
	["quarter_card", TowerDesk.Tab.NEXT, true, "QuarterCard"],
]

var _out: String = "docs/shots/692"
var _main: Node = null


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	root.size = Vector2i(1920, 1080)
	DemoMode.forced = true
	_run()  # a coroutine: it awaits frames, and every value it reads is made earlier in it


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	KeyBindings._ensure()  # load once, then drop to the default keys in memory only (never saved): the shots show the shipped labels, not the owner's
	KeyBindings.reset_all()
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
	var desk := _main.get_node("TowerDesk") as TowerDesk
	await _build(driver)
	var failed := false
	for shot: Array in SHOTS:
		desk.close_desk()
		desk._card_quarter = Finance.quarter_of(driver.tower.tick) - 1 if shot[2] else -1
		desk._card_dismissed = -1
		desk.open_tab(shot[1] as int)
		if shot[0] == "approaches":
			desk.toggle_details("hotel")
		await _frames(8)
		var backing := _main.get_node("Dock/Backing") as Control
		var panel_rect := desk.panel.get_global_rect()
		var inside := backing.get_global_rect().grow(1.0).encloses(panel_rect)
		var marked := desk.panel.find_child(str(shot[3]), true, false) != null and desk.panel.is_visible_in_tree()
		print("%s: panel %s, dock %s, marker %s: %s" % [shot[0], panel_rect, backing.get_global_rect(), shot[3], "ok" if inside and marked else "PROBLEM"])
		if not inside or not marked:
			failed = true
		DirAccess.make_dir_recursive_absolute(_out)
		root.get_texture().get_image().save_png("%s/%s.png" % [_out, shot[0]])
	quit(1 if failed else 0)


## A mid-sized 2-star tower with homes and offices, no food and no security, run past a quarter so the card has numbers.
func _build(driver: SimDriver) -> void:
	var t := TowerSim.new(42, DemoMode.FUNDS)
	t.stars = 2
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	for f: int in range(3, 15):
		t.floors.fill_span(f, 100, 199)
	var rooms := t.rooms
	for f: int in range(3, 15):
		rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), f, 110)
		rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), f, 126)
		rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("condo"), f, 160)
	rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 14, 150)
	t.refresh_reach()
	t.records.note_star(2, t.clock)
	for i: int in Finance.ticks_per_quarter() + 600:  # fixed count: past one quarter start
		t.step()
	if not SaveFiles.write(t, TMP_SAVE, "desk", true) or not SaveFiles.load_into(driver.tower, TMP_SAVE):
		push_error("could not load the capture tower")
		quit(1)
		return
	var camera := _main.get_node("TowerCamera") as TowerCamera
	camera.set_zoom_index(1)
	camera.jump_to(Vector2(140 * VC.CELL_W, VC.floor_to_row(8) * VC.CELL_H))
	await _frames(3)
