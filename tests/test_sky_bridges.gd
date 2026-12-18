extends RefCounted
## Sky bridges between the two towers (#624): placement rules, cost and upkeep, walking across (a lobby walk), the one
## transfer a cross-tower trip is allowed, removal, and the save.

const Harness := preload("res://tests/harness.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const Lot := preload("res://scripts/sim/lot.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RunningCosts := preload("res://scripts/sim/running_costs.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const TestRooms := preload("res://tests/test_rooms.gd")

const A_LEFT := 100
const A_RIGHT := 199
const B_LEFT := 224
const B_RIGHT := 323
const GAP := 24


static func _kind(name: String) -> int:
	return CatalogueScript.IDS.find(name)


static func _build(t: TowerSim, floor_number: int) -> int:
	return TestRooms._send(t, Command.BUILD_BRIDGE, [floor_number] as Array[int])


## Two buildings on a Wide lot, floors 2 to `top` filled in both, a sky lobby on each given sky floor in both.
static func _two(skies: Array[int] = [15, 30, 45, 60], top: int = 62, stars: int = 5) -> TowerSim:
	var t := TowerSim.new(1, 2000000000, TowerSim.DifficultyScript.DEFAULT, Lot.WIDE)
	t.stars = stars
	TestRooms._send(t, Command.BUILD_LOBBY, [1, A_LEFT, A_RIGHT, 1] as Array[int])
	TestRooms._send(t, Command.BUILD_LOBBY, [1, B_LEFT, B_RIGHT, 1] as Array[int])
	for f in range(2, top + 1):
		t.floors.fill_span(f, A_LEFT, A_RIGHT)
		t.floors.fill_span(f, B_LEFT, B_RIGHT)
	for sky: int in skies:
		t.floors.build_lobby(t.ledger, 0, sky, A_LEFT, A_LEFT + 40, 1, t.grid)
		t.floors.build_lobby(t.ledger, 0, sky, B_LEFT, B_LEFT + 40, 1, t.grid)
	return t


static func run(check: Callable) -> void:
	_rules(check)
	_money(check)
	_walking(check)
	_rides(check)
	_stairs_reset(check)
	_removal(check)
	_supports(check)
	_saves(check)


static func _rules(check: Callable) -> void:
	var t := _two()
	check.call(CatalogueScript.cost("sky_bridge") == 10000 and CatalogueScript.star("sky_bridge") == 4 and CatalogueScript.row("sky_bridge")["limit"] == 3, "the bridge row: $10,000 a unit, star 4, three a lot")
	check.call(t.floors.check_bridge(1)["reason"] == FloorsScript.BRIDGE_BAD_FLOOR, "refused on floor 1, the street")
	check.call(t.floors.check_bridge(14)["reason"] == FloorsScript.BRIDGE_BAD_FLOOR, "refused on a floor that is not a sky-lobby floor")
	var one_side := _two([15] as Array[int])
	one_side.floors.build_lobby(one_side.ledger, 0, 30, A_LEFT, A_LEFT + 40, 1, one_side.grid)
	check.call(one_side.floors.check_bridge(30)["reason"] == FloorsScript.BRIDGE_NEEDS_SKY_LOBBIES, "refused where only one building has a sky lobby")
	check.call(one_side.floors.check_bridge(45)["reason"] == FloorsScript.BRIDGE_NEEDS_SKY_LOBBIES, "refused where neither has one")
	var low := _two([15, 30, 45, 60], 62, 3)
	check.call(_build(low, 15) == FloorsScript.BRIDGE_NEEDS_STARS and not low.floors.has_bridge_at(15, 210), "refused before star 4, and nothing is built")
	var unbuilt := _two([15] as Array[int])
	for column in range(A_RIGHT - 3, A_RIGHT + 1):
		unbuilt.floors._flags[unbuilt.floors._cell_index(15, column)] = 0
	check.call(unbuilt.floors.check_bridge(15)["reason"] == FloorsScript.BRIDGE_NEEDS_ENDS, "refused without a built floor at both ends")
	var single := TowerSim.new(1, 2000000000, TowerSim.DifficultyScript.DEFAULT, Lot.WIDE)
	single.stars = 5
	TestRooms._send(single, Command.BUILD_LOBBY, [1, A_LEFT, A_RIGHT, 1] as Array[int])
	check.call(single.floors.check_bridge(15)["reason"] == FloorsScript.BRIDGE_NEEDS_TWO_TOWERS, "refused with one building")
	check.call(_build(t, 15) == FloorsScript.OK and _build(t, 30) == FloorsScript.OK and _build(t, 45) == FloorsScript.OK, "three bridges are allowed")
	check.call(_build(t, 60) == FloorsScript.BRIDGE_LIMIT and t.floors.bridge_count() == 3, "the fourth is refused")
	check.call(_build(t, 15) == FloorsScript.BRIDGE_EXISTS, "one bridge a floor")
	check.call(t.floors.bridge_floors() == ([15, 30, 45] as Array[int]), "the bridge floors are read from the cells")
	check.call(t.floors.has_bridge_at(15, 200) and t.floors.has_bridge_at(15, 223) and not t.floors.has_bridge_at(15, 199) and not t.floors.has_bridge_at(15, 224), "a bridge fills the gap exactly")
	check.call(t.floors.check_span(15, 205, 215)["reason"] == FloorsScript.IN_GAP and t.floors.check_span(16, 205, 215)["reason"] == FloorsScript.IN_GAP, "the bridge is the one thing in the gap: no other floor goes there, above it either")
	check.call(not t.floors.has_floor(16, 210) and not t.floors.has_floor(2, 210) and not t.floors.has_floor(1, 210), "the gap stays open on every other floor")
	check.call(t.floors.check_lobby(1, 190, 205, 1)["reason"] == FloorsScript.BRIDGE_ABOVE, "a ground lobby may not grow under a bridge")
	check.call(t.rooms.check_place(t.grid, t.floors, "retail", 15, 205)["reason"] != RoomsScript.OK, "no room stands on the bridge")


static func _money(check: Callable) -> void:
	var t := _two()
	var before := t.ledger.balance
	var upkeep_before := RunningCosts.quarterly_total(t.rooms, t.floors)
	check.call(_build(t, 15) == FloorsScript.OK, "a bridge builds")
	check.call(before - t.ledger.balance == GAP * 10000, "a 24-unit bridge costs $240,000 (%d)" % (before - t.ledger.balance))
	check.call(RunningCosts.quarterly_total(t.rooms, t.floors) - upkeep_before == 10000, "upkeep is a flat $10,000 a quarter")
	_build(t, 30)
	check.call(RunningCosts.quarterly_total(t.rooms, t.floors) - upkeep_before == 20000, "a second bridge adds another $10,000")
	var paid := t.ledger.balance
	var charged := RunningCosts.charge(t.rooms, t.floors, t.ledger, 5)
	check.call(paid - t.ledger.balance == charged and charged == RunningCosts.quarterly_total(t.rooms, t.floors), "the quarter's charge takes both bridges' upkeep")
	var poor := _two()
	poor.ledger.charge(0, poor.ledger.balance - 1000, 0)
	var poor_before := poor.ledger.balance
	check.call(_build(poor, 15) == FloorsScript.SHORT_OF_FUNDS and poor.ledger.balance == poor_before and not poor.floors.has_bridge_at(15, 210), "a bridge short of funds builds nothing")
	var hard := _two()
	hard.floors.build_pct = 150
	check.call(hard.floors.check_bridge(15)["cost"] == GAP * 10000 * 3 / 2, "the difficulty's build price applies")


## The wide route test tower: a shaft each side from floor 2 to floor 17 with stops at 15.
static func _with_shafts(t: TowerSim, bottom: int, top: int) -> void:
	var local := _kind("local_shaft")
	check_ok(TestRooms._send(t, Command.PLACE_SHAFT, [local, bottom, top, A_LEFT + 60] as Array[int]))
	check_ok(TestRooms._send(t, Command.PLACE_SHAFT, [local, bottom, top, B_LEFT + 60] as Array[int]))


static func check_ok(code: int) -> void:
	assert(code == 0, "setup refused: %d" % code)


static func _walking(check: Callable) -> void:
	var t := _two()
	var none := RoutesScript.find(t.floors, t.rooms, t.grid, 15, A_LEFT + 30, 15, B_LEFT + 30)
	check.call(none["reason"] != RoutesScript.OK, "no walk across the gap on floor 15 before a bridge")
	_build(t, 15)
	var walk := RoutesScript.find(t.floors, t.rooms, t.grid, 15, A_LEFT + 30, 15, B_LEFT + 30)
	check.call(walk["reason"] == RoutesScript.OK and walk["legs"].size() == 1 and walk["legs"][0]["kind"] == RoutesScript.WALK, "people walk the bridge like a floor: one walk leg")
	var other := RoutesScript.find(t.floors, t.rooms, t.grid, 16, A_LEFT + 30, 16, B_LEFT + 30)
	check.call(other["reason"] != RoutesScript.OK, "the floor above is still cut in two")
	var counts: Array = t.floors.span_counts(15)
	check.call(counts[1][A_RIGHT + 1 + 1] - counts[1][A_RIGHT + 1] == 1 and counts[1][B_LEFT] - counts[1][A_RIGHT + 1] == GAP, "every bridge cell counts as a lobby cell for the walk")


static func _rides(check: Callable) -> void:
	var t := _two()
	_with_shafts(t, 1, 28)
	_build(t, 15)
	TestRooms._room(t, _kind("office"), 3, A_LEFT + 50)
	TestRooms._room(t, _kind("restaurant"), 3, B_LEFT + 50)
	var office := t.grid.cell_at(3, A_LEFT + 50)
	var restaurant := t.grid.cell_at(3, B_LEFT + 50)
	check.call(office != 0 and restaurant != 0, "an office in the first tower and a restaurant in the second stand")
	var legs: Variant = t.trips._find_between(t.floors, t.rooms, t.grid, [1, A_LEFT] as Array[int], office, restaurant)
	check.call(legs != null, "a trip from the office to the restaurant exists")
	if legs != null:
		var kinds: Array[int] = []
		for leg: Dictionary in legs:
			kinds.append(leg["kind"])
		var rides := kinds.count(RoutesScript.ELEVATOR)
		var crossed := false
		for leg: Dictionary in legs:
			if leg["kind"] == RoutesScript.WALK and leg["floor"] == 15 and leg["from_x"] <= A_RIGHT and leg["to_x"] >= B_LEFT:
				crossed = true
		check.call(rides == 2 and crossed, "ride, walk the bridge, ride: %s" % [kinds])
	# Three rides are refused: the second tower's room needs a change of car off a lobby floor.
	var three := _two()
	var local := _kind("local_shaft")
	check_ok(TestRooms._send(three, Command.PLACE_SHAFT, [local, 15, 25, A_LEFT + 60] as Array[int]))
	check_ok(TestRooms._send(three, Command.PLACE_SHAFT, [local, 8, 15, B_LEFT + 60] as Array[int]))
	check_ok(TestRooms._send(three, Command.PLACE_SHAFT, [local, 1, 8, B_LEFT + 80] as Array[int]))
	_build(three, 15)
	var long := RoutesScript.find(three.floors, three.rooms, three.grid, 20, A_LEFT + 50, 3, B_LEFT + 82)
	check.call(long["reason"] == RoutesScript.TOO_MANY_TRANSFERS, "a trip needing three rides is refused as before (%d)" % long["reason"])
	var two_rides := RoutesScript.find(three.floors, three.rooms, three.grid, 20, A_LEFT + 50, 9, B_LEFT + 62)
	check.call(two_rides["reason"] == RoutesScript.OK, "while ride, bridge, ride is fine (%d)" % two_rides["reason"])


static func _stairs_reset(check: Callable) -> void:
	var t := _two([] as Array[int], 22)  # sky lobbies far from the stairs, so only the bridge can reset the count
	t.floors.build_lobby(t.ledger, 0, 15, A_LEFT, A_LEFT + 40, 1, t.grid)
	t.floors.build_lobby(t.ledger, 0, 15, B_RIGHT - 30, B_RIGHT, 1, t.grid)
	for floor_number in range(11, 15):
		TestRooms._send(t, Command.PLACE_STAIRS, [floor_number, 170] as Array[int])
	for floor_number in range(15, 19):
		TestRooms._send(t, Command.PLACE_STAIRS, [floor_number, 260] as Array[int])
	_build(t, 15)
	var far := RoutesScript.find(t.floors, t.rooms, t.grid, 11, 170, 19, 260)
	check.call(far["reason"] == RoutesScript.OK, "four flights, the bridge, four more: a walk over the bridge resets the stairs count (%d)" % far["reason"])
	# The same floor cells without the bridge flag walk the same but do not reset: eight flights are too many.
	for column in range(A_RIGHT + 1, B_LEFT):
		t.floors._flags[t.floors._cell_index(15, column)] = FloorsScript.BUILT
	t.floors.revision += 1
	var control := RoutesScript.find(t.floors, t.rooms, t.grid, 11, 170, 19, 260)
	check.call(control["reason"] == RoutesScript.TOO_MANY_STAIRS, "without the reset it is eight flights in one leg (%d)" % control["reason"])


static func _removal(check: Callable) -> void:
	var t := _two()
	var local := _kind("local_shaft")
	check_ok(TestRooms._send(t, Command.PLACE_SHAFT, [local, 2, 31, A_LEFT + 60] as Array[int]))
	check_ok(TestRooms._send(t, Command.PLACE_SHAFT, [local, 2, 31, B_LEFT + 60] as Array[int]))
	_build(t, 15)
	_build(t, 30)
	var upkeep := RunningCosts.quarterly_total(t.rooms, t.floors)
	var cash := t.ledger.balance
	var trip := RoutesScript.find(t.floors, t.rooms, t.grid, 5, A_LEFT + 62, 5, B_LEFT + 62)
	check.call(trip["reason"] == RoutesScript.OK, "two bridges: a trip across exists (%d)" % trip["reason"])
	check.call(TestRooms._send(t, Command.BULLDOZE, [15, 210] as Array[int]) == FloorsScript.OK and not t.floors.has_bridge_at(15, 210), "bulldozing a bridge removes it")
	check.call(t.ledger.balance == cash and RunningCosts.quarterly_total(t.rooms, t.floors) == upkeep - 10000, "removal is free with no refund, and its upkeep stops")
	check.call(t.floors.bridge_floors() == ([30] as Array[int]) and not t.floors.has_floor(15, 210), "the gap is open again")
	var rerouted := RoutesScript.find(t.floors, t.rooms, t.grid, 5, A_LEFT + 62, 5, B_LEFT + 62)
	check.call(rerouted["reason"] == RoutesScript.OK, "people reroute over the other bridge (%d)" % rerouted["reason"])
	TestRooms._send(t, Command.BULLDOZE, [30, 205] as Array[int])
	var stranded := RoutesScript.find(t.floors, t.rooms, t.grid, 5, A_LEFT + 62, 5, B_LEFT + 62)
	check.call(stranded["reason"] != RoutesScript.OK, "with the last bridge gone the trip is refused")
	check.call(TestRooms._send(t, Command.BULLDOZE, [15, 210] as Array[int]) != FloorsScript.OK, "nothing left to remove")
	check.call(_build(t, 15) == FloorsScript.OK, "a bridge can be built again")


static func _saves(check: Callable) -> void:
	var t := _two()
	_build(t, 15)
	_build(t, 30)
	Harness.step(t, 200)
	var copy := Harness.clone_via_save(t)
	check.call(copy != null and copy.floors.bridge_floors() == ([15, 30] as Array[int]) and copy.state_hash() == t.state_hash(), "a save with bridges round-trips with a stable hash")
	check.call(TowerSim.SAVE_VERSION >= 77 and Migration.can_migrate(76, 77) and int(Migration.upgrade_step(76, {"version": 76})["version"]) == 77, "save: version 77 or later, with a step from 76")
	var old := _two().save()
	old["version"] = 76
	var loaded := TowerSim.new(1, 2000000000, TowerSim.DifficultyScript.DEFAULT, Lot.WIDE)
	check.call(loaded.load_state(old) and loaded.floors.bridge_count() == 0 and loaded.floors.lobby_spans().size() == 2, "a version 76 save loads unchanged, with no bridges")


## A bridge cannot outlive its supports (#624): nothing in the sim takes a sky lobby or floor unit away. A sky lobby cannot be
## bulldozed, bulldozing or burning a room on the end floor leaves its floor, and so the bridge keeps both ends.
static func _supports(check: Callable) -> void:
	var t := _two([15] as Array[int])
	_build(t, 15)
	var cells: Array[int] = [A_LEFT + 5, A_RIGHT, B_LEFT, B_LEFT + 5]  # a sky lobby cell and the edge cell, in each tower
	for column: int in cells:
		var refused := TestRooms._send(t, Command.BULLDOZE, [15, column] as Array[int])
		check.call(refused != 0 or t.floors.has_floor(15, column), "bulldozing floor 15 at column %d leaves the floor" % column)
	for column: int in [A_LEFT + 5, B_LEFT + 5]:
		check.call(t.floors.has_lobby_at(15, column) and TestRooms._send(t, Command.BULLDOZE, [15, column] as Array[int]) != 0, "a sky lobby cell cannot be bulldozed (tower of column %d)" % column)
	# A room on the end floor next to the gap: bulldozed, then destroyed by a disaster; the floor stays either way.
	for edge: int in [A_RIGHT - 8, B_LEFT]:
		var u := _two([15] as Array[int])
		TestRooms._room(u, _kind("office"), 16, edge)
		_build(u, 15)
		var id := u.grid.cell_at(16, edge)
		u.rooms.destroy(u.grid, u.floors, id)
		check.call(u.floors.has_floor(16, edge) and u.floors.has_floor(15, A_RIGHT) and u.floors.has_floor(15, B_LEFT) and u.floors.bridge_count() == 1, "a room burned beside the bridge's end (column %d) leaves both ends standing" % edge)
	check.call(t.floors.check_bridge(15)["reason"] == FloorsScript.BRIDGE_EXISTS and t.floors.has_floor(15, A_RIGHT) and t.floors.has_floor(15, B_LEFT), "the bridge stands with both supports after every removal tried")
