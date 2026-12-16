extends SceneTree
## Rush-tick cost of a two-building lot (#623). Builds the same office stack twice on a Grand lot, through the sim's own
## placement calls with a fixed seed: once as two 100-wide buildings with the 24-column gap (a lobby, three shafts and
## offices to floor 28 in each), once as one 200-wide building with six shafts and about the same offices.
## Steps the morning rush of each and prints ms per tick. Exits 1 if a tower came up short, so a fast result cannot
## come from an empty tower. Wall-clock timing is fine here: this is a tool, not the sim.
## Run: timeout 300 <godot console exe> --headless --path . --script res://tools/bench_two_towers.gd -- ticks=500 > bench.txt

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
	var two := _build([[100, 199], [224, 323]], [8, 40, 72])
	var one := _build([[100, 299]], [8, 40, 72, 104, 136, 168])
	print("two buildings: %d offices, %d shafts, lobbies %s" % [_offices(two), two.rooms.shaft_count(), two.floors.lobby_spans()])
	print("one building:  %d offices, %d shafts, lobbies %s" % [_offices(one), one.rooms.shaft_count(), one.floors.lobby_spans()])
	if two.floors.lobby_spans().size() != 2 or one.floors.lobby_spans().size() != 1 or _offices(two) < MIN_OFFICES or _offices(one) < MIN_OFFICES:
		push_error("the towers did not come up")
		quit(1)
		return
	var names: Array[String] = ["two buildings", "one building"]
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


## A Grand tower with a lobby over each [left, right], a local shaft at each given offset from a building's left edge
## (relative to the first building's left edge in the one-building tower), and offices on floors 3 to TOP - 1.
func _build(spans: Array, offsets: Array[int]) -> TowerSim:
	var t := TowerSim.new(42, 2000000000, TowerSim.DifficultyScript.DEFAULT, LotScript.GRAND)
	t.stars = 5
	var local := CatalogueScript.IDS.find("local_shaft")
	var office := CatalogueScript.IDS.find("office")
	for span: Array in spans:
		var left: int = span[0]
		var right: int = span[1]
		if t.floors.build_lobby(t.ledger, 0, 1, left, right, 2, t.grid) != 0:
			push_error("lobby %s refused" % [span])
			continue
		for f in range(2, TOP + 1):
			t.floors.fill_span(f, left, right)
		for offset in offsets:
			if left + offset > right:
				continue
			var made := t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, local, 1, TOP - 1, left + offset)
			if made != 0:
				push_error("shaft at %d refused: %d" % [left + offset, made])
		for f in range(3, TOP):
			var x := left
			while x + OFFICE_WIDTH <= right + 1:
				x += OFFICE_WIDTH if t.rooms.place_room(t.grid, t.floors, t.ledger, 0, office, f, x) == 0 else 1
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
