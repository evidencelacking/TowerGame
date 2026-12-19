extends SceneTree
## Documentation capture for #713 part 2: residents out on real outings. view=gym shows residents who walked to the gym for the
## early morning draw (7:00); view=deck shows residents on the roof deck after work (17:00). A small classic tower built with the
## sim's own calls (a condo block, a gym, grocery, shop and a roof deck, one lift, residents of every life stage) and stepped by hand
## until enough people stand in the place. Silent and off-screen (CaptureWindow); nothing reaches user://settings.cfg.
## Run it like tools/capture_cross_tower.gd (windowed at -20000,-20000, Dummy audio) with: view=gym|deck out=docs/shots
## Fails (exit 1, no picture) when a build call is refused or too few people stand in the place, so a capture shows what it says.

const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const PeopleView := preload("res://scripts/view/people_view.gd")
const SPAN: Array = [120, 239]
const AGES: Array[int] = [10, 25, 40, 58, 70]
const RESIDENTS_EACH := 24  ## Of every life stage, shared among the condos.
const MIN_PEOPLE := 3  ## People standing in the place a capture needs.
const MAX_STEPS := 900  ## Ticks stepped by hand at most.
const SETTLE_FRAMES := 60  ## Frames drawn before the picture is taken.
const GYM_COLUMN := 140
const DECK_COLUMN := 140

var _out: String = "docs/shots"
var _view: String = "gym"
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


## People standing in the room (their figure is on its floor, inside its columns), from the figures the view draws.
func _standing_in(tower: Tower, room: int) -> int:
	var run := tower.grid.run_of(room)
	var n := 0
	for figure: Dictionary in _people_view.figures(tower):
		var x: float = figure["fx"]
		if int(figure["floor"]) == run[0] and x >= run[1] and x <= run[1] + 16:
			n += 1
	return n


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
		return _build_and_run(tower)
	if _stage == 1 and _frames > SETTLE_FRAMES:
		_save(_out + "/outings_%s.png" % _view)
		quit(0)
		return true
	return false


func _build_and_run(tower: Tower) -> bool:
	tower.ledger.refund(tower.tick, 500000000, 0)
	if _refused("lobby", tower.floors.build_lobby(tower.ledger, 0, 1, SPAN[0], SPAN[1], 2, tower.grid)):
		return true
	for floor_number in range(3, 6):
		tower.floors.fill_span(floor_number, SPAN[0], SPAN[1])
	if _refused("shaft", tower.rooms.place_shaft(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 5, SPAN[0] + 10)):
		return true
	for id in tower.rooms.shaft_ids():
		for _car in 3:
			tower.rooms.add_car(tower.ledger, 0, 5, id, tower.rooms.stops_of(id)[0])
	var placed: Array = [["condo", 3, 140], ["condo", 3, 160], ["condo", 3, 180], ["gym", 4, GYM_COLUMN], ["grocery", 4, 160], ["retail", 4, 184], ["roof_deck", 5, DECK_COLUMN]]
	for spec: Array in placed:
		if _refused(spec[0], tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find(spec[0]), spec[1], spec[2])):
			return true
	var condos: Array[int] = []
	var target := -1
	for id in tower.rooms.room_ids():
		var kind := tower.rooms.kind_of(id)
		if kind == "condo":
			condos.append(id)
		elif (kind == "gym" and _view == "gym") or (kind == "roof_deck" and _view == "deck"):
			target = id
	for home in condos:
		for age in AGES:
			for _n in RESIDENTS_EACH / condos.size():
				tower.people.add_person(home, PeopleScript.NONE, tower.rng, age)
	var menu := _main.find_child("StartMenu", true, false)
	if menu != null:
		menu.queue_free()
	tower.outings.slot_share_percent = 100  # a small tower: let the slot take its share so the picture has a crowd
	tower.clock.set_to_tick(735 if _view == "gym" else 1790)  # just before 7:00, or 17:00, on a weekday
	var best := 0
	var now := 0
	for step in MAX_STEPS:
		tower.step()
		now = _standing_in(tower, target)
		best = maxi(best, now)
		if now >= MIN_PEOPLE and step > 120:  # a few minutes after the doors open, so they are not all at the lift
			break
	print("best seen: ", best, "; standing in the place now: ", now, "; outing plans: ", tower.people.outing_plans.size(), "; walkers today: ", tower.outings._count.size())
	if now < MIN_PEOPLE:
		return _fail("only %d people were in the %s" % [now, _view])
	var camera := _main.find_child("TowerCamera", true, false) as Camera2D
	camera.call("set_zoom_index", 2)
	var row := 4.0 if _view == "gym" else 5.0
	camera.call("jump_to", Vector2(158.0 * VC.CELL_W, float(VC.ground_y()) - (row + 1.0) * VC.CELL_H))
	_stage = 1
	_frames = 0
	return false


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path), " ", img.get_size())
