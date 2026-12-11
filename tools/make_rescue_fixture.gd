extends SceneTree
## Builds the Rescue scenario's starting tower (#583): our own layout, made by the scripted builder of tools/balance_play.gd
## (the "mixed" strategy) until it is a 2-star tower of about TARGET_POP people, then run down on purpose: every shaft
## keeps one car (so the lifts run red), offices are let at the top rent (so they leave), and the books are set to
## FUNDS. The result is a Tower.save() written as text to ScenarioTable.RESCUE_FIXTURE, with a one-line ledger.
##   godot --headless --path . --script res://tools/make_rescue_fixture.gd
## Deterministic (fixed seed), so running it again writes the same file. Every loop is bounded by its count.

const Play := preload("res://tools/balance_play.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Table := preload("res://scripts/sim/scenario_table.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")

const SEED := 7
const TARGET_POP := 545  ## Before the offices leave: the finished tower holds about 450.
const LEAVING := 15  ## Offices whose workers have just left.
const MAX_DAYS := 80
const FUNDS := -300000
const SETTLE_DAYS := 20  ## Days run after the sabotage, so people react before the tower is frozen.


func _init() -> void:
	var run: RefCounted = Play.new()
	run.call("_setup", "mixed", SEED, 20000000)
	var t: TowerSim = run.get("_t")
	var day := 0
	while day < MAX_DAYS and not (t.permanent_population() >= TARGET_POP and t.stars >= 2):
		run.call("_build_day")
		for _i in Play.DAY_TICKS:
			t.step()
		day += 1
	print("built: day %d pop %d stars %d rooms %d funds %d" % [day, t.permanent_population(), t.stars, t.rooms.room_count(), t.ledger.balance])
	for id in t.rooms.shaft_ids():
		while t.rooms.car_count(id) > 1:
			t.rooms.remove_car(id)
	var offices := 0
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			t.rent.set_rent(t.rooms, id, 3)
			offices += 1
	for _d in SETTLE_DAYS:
		for _i in Play.DAY_TICKS:
			t.step()
	var gone := 0
	for id in t.rooms.room_ids():
		if gone < LEAVING and t.rooms.kind_of(id) == "office" and id % 3 == 0:
			t.people.remove_room(id)
			gone += 1
	var workers := t.people.worker_counts()
	var empty := 0
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office" and int(workers.get(id, 0)) == 0:
			empty += 1
	print("run down: pop %d stars %d offices %d empty %d shafts %d" % [t.permanent_population(), t.stars, offices, empty, t.rooms.shaft_ids().size()])
	var data := t.save()
	data["ledger"] = [1, 0, FUNDS, LedgerScript.OPENING, 0] as Array[int]  # one opening line holding the balance
	var path := ProjectSettings.globalize_path(Table.RESCUE_FIXTURE)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(var_to_str(data))
	file.close()
	var again := TowerSim.new(0)
	var ok := again.load_state(str_to_var(FileAccess.get_file_as_string(Table.RESCUE_FIXTURE)))
	print("saved %s (%d bytes): loads %s, pop %d stars %d funds %d" % [path, FileAccess.get_file_as_string(Table.RESCUE_FIXTURE).length(), str(ok), again.permanent_population(), again.stars, again.ledger.balance])
	quit(0 if ok else 1)
