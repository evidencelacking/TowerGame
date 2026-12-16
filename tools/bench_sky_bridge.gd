extends SceneTree
## Rush-tick cost of sky bridges (#624). Builds the same two-building office stack twice on a Grand lot (the #623 bench's
## tower, plus a sky lobby on floor 15 in each building), through the sim's own placement calls with a fixed seed: once with no
## bridge, once with a bridge on floor 15. Steps the morning rush of each and prints ms per tick. Exits 1 if a tower came up short, so a fast result cannot
## come from an empty tower. Wall-clock timing is fine here: this is a tool, not the sim.
## Run: timeout 300 <godot console exe> --headless --path . --script res://tools/bench_sky_bridge.gd -- ticks=500 > bench.txt

const TowerSim := preload("res://scripts/sim/tower.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const TOP := 29  ## A local shaft spans at most 30 floors: stops 1 to TOP - 1, machine room above.
const START_TICK := 580  ## About 8:48 on a weekday, just before the morning arrivals.
const CARS := 4  ## Cars per shaft.
const OFFICE_WIDTH := 9
const MIN_OFFICES := 100


func _initialize() -> void:
	var ticks := 500
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("ticks="):
			ticks = int(arg.get_slice("=", 1))
	var two := _build(false)
	var one := _build(true)
	print("no bridge:   %d offices, %d shafts, bridges %s" % [_offices(two), two.rooms.shaft_count(), two.floors.bridge_floors()])
	print("with bridge: %d offices, %d shafts, bridges %s" % [_offices(one), one.rooms.shaft_count(), one.floors.bridge_floors()])
	if two.floors.lobby_spans().size() != 2 or one.floors.bridge_count() != 1 or two.floors.bridge_count() != 0 or _offices(two) < MIN_OFFICES or _offices(one) < MIN_OFFICES:
		push_error("the towers did not come up")
		quit(1)
		return
	var names: Array[String] = ["no bridge", "with bridge"]
	var towers: Array[TowerSim] = [two, one]
	for n in names.size():
		var t: TowerSim = towers[n]
		t.step()  # the move-in tick
		var costs: Array[int] = []
		for _i in ticks:
			var t0 := Time.get_ticks_usec()
			t.step()
			costs.append(Time.get_ticks_usec() - t0)
		var total := 0
		for c in costs:
			total += c
		costs.sort()
		print("%s: %d people, %.3f ms/tick avg, %.3f p95, %.3f p99, %.3f worst, hash %d" % [names[n], t.people.count(), total / 1000.0 / ticks, costs[ticks * 95 / 100] / 1000.0, costs[ticks * 99 / 100] / 1000.0, costs[ticks - 1] / 1000.0, t.state_hash()])
	quit(0)


## A Grand tower with two buildings (a lobby over [100, 199] and [224, 323], three local shafts each, offices on floors 3 to
## TOP - 1) and a sky lobby on floor 15 in each; with_bridge adds the bridge on floor 15.
func _build(with_bridge: bool) -> TowerSim:
	var t := TowerSim.new(42, 2000000000, TowerSim.DifficultyScript.DEFAULT, LotScript.GRAND)
	t.stars = 5
	var local := CatalogueScript.IDS.find("local_shaft")
	var office := CatalogueScript.IDS.find("office")
	for span: Array in [[100, 199], [224, 323]]:
		var left: int = span[0]
		var right: int = span[1]
		if t.floors.build_lobby(t.ledger, 0, 1, left, right, 2, t.grid) != 0:
			push_error("lobby %s refused" % [span])
			continue
		for f in range(2, TOP + 1):
			t.floors.fill_span(f, left, right)
		for offset in [8, 40, 72]:
			var made := t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, local, 1, TOP - 1, left + offset)
			if made != 0:
				push_error("shaft at %d refused: %d" % [left + offset, made])
		var sky := t.floors.build_lobby(t.ledger, 0, 15, left, left + 30, 1, t.grid)
		if sky != 0:
			push_error("sky lobby refused: %d" % sky)
		for f in range(3, TOP):
			var x := left
			while x + OFFICE_WIDTH <= right + 1:
				x += OFFICE_WIDTH if t.rooms.place_room(t.grid, t.floors, t.ledger, 0, office, f, x) == 0 else 1
	if with_bridge and t.floors.build_bridge(t.ledger, 0, 15) != 0:
		push_error("bridge refused")
	for id in t.rooms.shaft_ids():
		var stops: Array[int] = t.rooms.stops_of(id)
		if stops.is_empty():
			continue
		for _car in CARS:
			t.rooms.add_car(t.ledger, 0, 5, id, stops[0])
	t.clock.set_to_tick(START_TICK)
	return t


func _offices(t: TowerSim) -> int:
	var n := 0
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			n += 1
	return n
