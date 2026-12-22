extends SceneTree
## Documentation capture for #712: lunchtime walkers between two towers on one Grand lot. view=street shows tower-B workers
## crossing the street on the ground floor to a fast food shop in tower A (no bridge); view=bridge shows a busy sky bridge on
## floor 15 (offices and a shop on floor 14 of each tower). Built with the sim's own calls and stepped by hand to just after
## 12:00. Silent and off-screen (CaptureWindow); nothing reaches user://settings.cfg.
## Run: <godot exe> --path . --windowed --position -20000,-20000 --audio-driver Dummy --script res://tools/capture_cross_tower.gd -- view=street|bridge out=docs/shots
## Fails (exit 1, no picture) when a build call is refused or too few people are crossing, so a capture shows what it says.

const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const PeopleView := preload("res://scripts/view/people_view.gd")
const SPANS: Array = [[120, 239], [264, 383]]  ## Two buildings, 24 clear columns apart.
const LUNCH_TICK := 900  ## 11:00 on a weekday.
const MIN_PEOPLE := 6  ## People in the gap, on the street (or the bridge), a capture needs,
const MIN_SPOTS := 2  ## standing at this many separate spots.
const MAX_STEPS := 900  ## Ticks stepped by hand at most.
const SETTLE_FRAMES := 60  ## Frames drawn before the picture is taken.

var _out: String = "docs/shots"
var _view: String = "street"
var _frames: int = 0
var _stage: int = 0
var _main: Node = null
var _people_view := PeopleView.new()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg.begins_with("view="):
			_view = arg.get_slice("=", 1)
	NewGameSettings.persist = false
	NewGameSettings.read(ConfigFile.new())
	NewGameSettings.lot_setting = LotScript.GRAND
	StartMenu.shown = false
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main


func _fail(msg: String) -> bool:
	push_error(msg)
	quit(1)
	return true


func _refused(what: String, code: int) -> bool:
	if code == 0:
		return false
	return _fail("%s refused: %d" % [what, code])


## [people, separate spots] in the gap now, on the street (floor 1) or on the bridge (floor 15), from the figures the view draws.
## People who set off together stand on one spot (to a quarter column), so a crowd shows as few figures: the capture wants both.
func _crossing_now(tower: Tower, bridge: bool) -> Array[int]:
	var spots: Dictionary = {}
	var people := 0
	var gap := tower.floors.gap_range()
	for figure: Dictionary in _people_view.figures(tower):
		var floor_number: int = figure["floor"]
		var x: float = figure["fx"]
		if floor_number == (15 if bridge else 1) and x >= gap[0] and x <= gap[1] + 1:
			spots[roundi(x * 4.0)] = true
			people += 1
	return [people, spots.size()] as Array[int]


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		CaptureWindow.offscreen(root)
	if _frames < 14:
		return false
	var driver: Node = _main.get_node("Hud/SimDriver")
	var tower: Tower = driver.tower
	if _stage == 0:
		driver.set_paused(true)
		if tower.lot.id != LotScript.GRAND:
			return _fail("tower built on lot %d, wanted Grand" % tower.lot.id)
		return _build_and_run(tower)
	if _stage == 1 and _frames > SETTLE_FRAMES:
		_save(_out + "/cross_tower_%s.png" % _view)
		quit(0)
		return true
	return false


func _build_and_run(tower: Tower) -> bool:
	tower.ledger.refund(tower.tick, 500000000, 0)
	var bridge := _view == "bridge"
	for span: Array in SPANS:
		if _refused("lobby", tower.floors.build_lobby(tower.ledger, 0, 1, span[0], span[1], 2, tower.grid)):
			return true
		for floor_number in range(2, 22):
			tower.floors.fill_span(floor_number, span[0], span[1])
		if _refused("shaft", tower.rooms.place_shaft(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 20, span[0] + 10)):
			return true
		if bridge and _refused("sky lobby", tower.floors.build_lobby(tower.ledger, 0, 15, span[0], span[0] + 25, 1, tower.grid)):
			return true
	var floor_number := 14 if bridge else 5
	for id in tower.rooms.shaft_ids():
		var stops: Array[int] = tower.rooms.stops_of(id)
		if stops.is_empty():
			return _fail("a shaft has no stops")
		for _car in 3:
			tower.rooms.add_car(tower.ledger, 0, 5, id, stops[0])
	for n in 3:
		if _refused("shop", tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("fast_food"), floor_number, SPANS[0][0] + 40 + n * 24)):
			return true
	for n in 8:
		if _refused("office", tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("office"), floor_number - n % 3, SPANS[1][0] + 30 + n * 10)):
			return true
	if bridge and _refused("bridge", tower.floors.build_bridge(tower.ledger, 0, 15)):
		return true
	for id in tower.rooms.room_ids():
		if tower.rooms.kind_of(id) == "office":
			for _n in 6:
				tower.people.add_person(PeopleScript.NONE, id, tower.rng)
	var menu := _main.find_child("StartMenu", true, false)
	if menu != null:
		menu.queue_free()
	tower.clock.set_to_tick(LUNCH_TICK)
	var now: Array[int] = [0, 0]
	var best: Array[int] = [0, 0]
	for _step in MAX_STEPS:
		tower.step()
		now = _crossing_now(tower, bridge)
		best = [maxi(best[0], now[0]), maxi(best[1], now[1])] as Array[int]
		if now[0] >= MIN_PEOPLE and now[1] >= MIN_SPOTS:
			break
	print("best seen: ", best)
	print("in the gap: ", now[0], " people at ", now[1], " spots; street today ", tower.crossing.street_today, " bridge today ", tower.crossing.bridge_today)
	if now[0] < MIN_PEOPLE or now[1] < MIN_SPOTS:
		return _fail("only %d people at %d spots were crossing" % [now[0], now[1]])
	var camera := _main.find_child("TowerCamera", true, false) as Camera2D
	camera.call("set_zoom_index", 2)
	var row := 15.0 if bridge else 1.0
	camera.call("jump_to", Vector2(252.0 * VC.CELL_W, float(VC.ground_y()) - (row + 2.0) * VC.CELL_H))
	_stage = 1
	_frames = 0
	return false


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path), " ", img.get_size())
