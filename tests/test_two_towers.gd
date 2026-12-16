extends RefCounted
## A second tower on one lot (#623): two ground lobbies, an open gap, limits per lot, one account, entries by building,
## no crossing the gap without a bridge, and a stable save.

const Harness := preload("res://tests/harness.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const Lot := preload("res://scripts/sim/lot.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const TripsScript := preload("res://scripts/sim/trips.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const TestRooms := preload("res://tests/test_rooms.gd")

const A_LEFT := 100  ## The first building's lobby: columns 100 to 199.
const A_RIGHT := 199
const B_LEFT := 224  ## The second's, exactly TOWER_GAP clear of the first: 224 to 323.
const B_RIGHT := 323


static func _tower(lot_id: int = Lot.WIDE) -> TowerSim:
	var t := TowerSim.new(1, 2000000000, TowerSim.DifficultyScript.DEFAULT, lot_id)
	t.stars = 5
	return t


static func _lobby(t: TowerSim, left: int, right: int) -> int:
	return TestRooms._send(t, Command.BUILD_LOBBY, [1, left, right, 1] as Array[int])


## Two buildings with a lobby each, on a Wide lot.
static func _two() -> TowerSim:
	var t := _tower()
	_lobby(t, A_LEFT, A_RIGHT)
	_lobby(t, B_LEFT, B_RIGHT)
	return t


static func _kind(name: String) -> int:
	return CatalogueScript.IDS.find(name)


## An office on floor 2 at x with stairs from floor 1 beside it, so the lobby reaches it.
static func _office_with_stairs(t: TowerSim, x: int) -> int:
	t.floors.fill_span(2, x, x + 20)
	TestRooms._send(t, Command.PLACE_STAIRS, [1, x] as Array[int])
	TestRooms._room(t, _kind("office"), 2, x + 4)
	return t.grid.cell_at(2, x + 4)


static func run(check: Callable) -> void:
	_placement(check)
	_gap(check)
	_limits(check)
	_entries(check)
	_no_crossing(check)
	_cut_off(check)
	_saves(check)


static func _placement(check: Callable) -> void:
	var t := _tower()
	check.call(_lobby(t, A_LEFT, A_RIGHT) == FloorsScript.OK, "the first lobby builds")
	check.call(_lobby(t, 223, 322) == FloorsScript.GAP_TOO_NARROW, "a second lobby 23 units away is refused")
	check.call(t.floors.lobby_spans().size() == 1, "a refusal builds nothing")
	check.call(_lobby(t, 224, 322) == FloorsScript.BUILDING_TOO_NARROW, "a 99-wide second building is refused")
	check.call(_lobby(t, 224, 323) == FloorsScript.OK, "24 clear columns and 100 wide is accepted")
	check.call(t.floors.lobby_spans().size() == 2 and t.floors.lobby_spans()[1] == ([224, 323, 1] as Array[int]), "two lobbies stand")
	check.call(t.floors.gap_range() == ([200, 223] as Array[int]), "the gap is the 24 columns between")
	check.call(_lobby(t, 400, 520) == FloorsScript.TOO_MANY_BUILDINGS, "a third lobby is refused")
	check.call(_lobby(t, 190, 215) == FloorsScript.GAP_TOO_NARROW, "extending a lobby into the minimum gap is refused")
	check.call(_lobby(t, 190, 199) == FloorsScript.ALREADY_BUILT, "a drag inside a lobby adds nothing")
	check.call(_lobby(t, 324, 340) == FloorsScript.OK, "a lobby extends on its far side")
	check.call(_lobby(t, 90, 199) == FloorsScript.OK, "the first lobby extends away from the gap")
	# A narrow first building also blocks a second one.
	var narrow := _tower()
	_lobby(narrow, 100, 150)
	check.call(_lobby(narrow, 300, 420) == FloorsScript.BUILDING_TOO_NARROW, "a second building needs the first at least 100 wide too")
	# Classic and Tall hold one building only.
	for lot_id: int in [Lot.CLASSIC, Lot.TALL]:
		var one := _tower(lot_id)
		_lobby(one, 20, 130)
		check.call(_lobby(one, 160, 280) == FloorsScript.LOBBY_GAPPED, "lot %d: a separate lobby is still refused" % lot_id)
	# A shop or floor standing where the gap would be stops the second lobby.
	var shop := _tower()
	_lobby(shop, A_LEFT, A_RIGHT)
	TestRooms._room(shop, _kind("retail"), 1, A_RIGHT + 1)
	check.call(_lobby(shop, B_LEFT, B_RIGHT) == FloorsScript.GAP_NOT_OPEN, "a shop in the would-be gap blocks the second lobby")
	var grand := _tower(Lot.GRAND)
	check.call(_lobby(grand, 10, 130) == FloorsScript.OK and _lobby(grand, 155, 275) == FloorsScript.OK, "a Grand lot takes two buildings too")
	# A second lobby takes the first's height.
	var tall := _tower()
	TestRooms._send(tall, Command.BUILD_LOBBY, [1, A_LEFT, A_RIGHT, 3] as Array[int])
	TestRooms._send(tall, Command.BUILD_LOBBY, [1, B_LEFT, B_RIGHT, 1] as Array[int])
	check.call(tall.floors.lobby_spans()[1][2] == 3, "the second lobby is as tall as the first")


static func _gap(check: Callable) -> void:
	var t := _two()
	var floors := t.floors
	for floor_number: int in [1, 2, 3]:
		check.call(floors.check_span(floor_number, 205, 215)["reason"] != FloorsScript.OK, "floor %d: no floor in the gap" % floor_number)
	check.call(floors.check_span(1, 205, 215)["reason"] == FloorsScript.IN_GAP, "a floor span in the gap is refused as the gap")
	check.call(floors.check_span(1, 190, 205)["reason"] == FloorsScript.IN_GAP, "a floor span reaching into the gap is refused")
	check.call(floors.check_span(1, 90, 99)["reason"] == FloorsScript.OK, "floor 1 outside the lobbies is still free")
	check.call(floors.check_span(1, 324, 330)["reason"] == FloorsScript.OK, "floor 1 beyond the second lobby is free")
	check.call(t.rooms.check_place(t.grid, floors, "retail", 1, 200)["reason"] == RoomsScript.IN_GAP, "a shop beside the lobby cannot go into the gap")
	check.call(t.rooms.check_place(t.grid, floors, "retail", 1, 88)["reason"] == RoomsScript.OK, "a shop on the far side still can")
	check.call(t.rooms.check_place(t.grid, floors, "retail", 1, 212)["reason"] == RoomsScript.IN_GAP, "a shop beside the second lobby cannot go into the gap")
	TestRooms._send(t, Command.PLACE_STAIRS, [1, 150] as Array[int])
	check.call(t.rooms.check_place_stairs(t.grid, floors, 1, 205)["reason"] == RoomsScript.IN_GAP, "no stairs in the gap")
	check.call(t.rooms.check_place_escalator(t.grid, floors, 1, 205)["reason"] == RoomsScript.IN_GAP, "no escalator in the gap")
	check.call(t.rooms.check_place_escalator(t.grid, floors, 3, 205)["reason"] == RoomsScript.IN_GAP, "no escalator in the gap up high")
	var local := _kind("local_shaft")
	check.call(t.rooms.check_place_shaft(t.grid, floors, "local_shaft", 1, 5, 205)["reason"] == RoomsScript.IN_GAP, "no shaft in the gap")
	check.call(t.rooms.check_place_shaft(t.grid, floors, "local_shaft", 1, 5, 120)["reason"] != RoomsScript.IN_GAP, "a shaft in a building is not the gap")
	check.call(local >= 0, "the shaft kind exists")
	# Basements may span the gap, and so does the metro station.
	check.call(floors.check_span(-1, 150, 260)["reason"] == FloorsScript.OK, "B1 may span the gap")
	check.call(TestRooms._send(t, Command.BUILD_FLOOR, [-1, 150, 260] as Array[int]) == FloorsScript.OK, "B1 builds across the gap")
	check.call(floors.has_floor(-1, 210) and floors.check_span(-2, 205, 215)["reason"] == FloorsScript.OK, "B2 follows under it")
	var metro := _two()
	check.call(TestRooms._room(metro, _kind("metro"), -2, 0) == RoomsScript.OK, "the metro station places on a two-building lot")
	var run: Array[int] = metro.grid.run_of(metro.grid.cell_at(-2, 210))
	check.call(not run.is_empty() and metro.rooms.width_of("metro") == metro.lot.width, "the metro spans the full lot width, under the gap")
	# One building without a second lobby has no gap at all.
	var one := _tower()
	_lobby(one, A_LEFT, A_RIGHT)
	check.call(one.floors.gap_range().is_empty() and one.floors.check_span(1, 205, 215)["reason"] == FloorsScript.OK, "one tower has no gap")
	check.call(one.floors.check_span(-1, 205, 215)["reason"] == FloorsScript.NOTHING_BELOW, "one tower's basements still rest on floor 1")
	# A sky lobby stays within its own building.
	var sky := _two()
	check.call(sky.floors.check_lobby(15, 150, 250, 1)["reason"] == FloorsScript.SKY_WIDER_THAN_LOBBY, "a sky lobby cannot reach across the gap")


static func _limits(check: Callable) -> void:
	var t := _two()
	for x: int in [A_LEFT, B_LEFT]:
		for f in range(2, 4):
			t.floors.fill_span(f, x, x + 40)
	var top := t.lot.top
	t.floors.fill_span(top, A_LEFT, A_LEFT + 59)
	check.call(t.rooms.check_place(t.grid, t.floors, "cathedral", top, A_LEFT)["reason"] == RoomsScript.OK, "the cathedral places on the top floor")
	TestRooms._room(t, _kind("cathedral"), top, A_LEFT)
	t.floors.fill_span(top, B_LEFT, B_LEFT + 59)
	check.call(t.rooms.check_place(t.grid, t.floors, "cathedral", top, B_LEFT)["reason"] == RoomsScript.ONE_CATHEDRAL, "one cathedral per lot, not per building")
	check.call(TestRooms._room(t, _kind("metro"), -2, 0) == RoomsScript.OK, "the metro places once")
	check.call(t.rooms.check_place(t.grid, t.floors, "metro", -3, 0)["reason"] != RoomsScript.OK, "no second metro station")
	TestRooms._room(t, _kind("helipad"), top, B_LEFT)
	check.call(t.rooms.check_place(t.grid, t.floors, "helipad", top, A_LEFT + 20)["reason"] != RoomsScript.OK, "one helipad per lot")
	# One account.
	var before := t.ledger.balance
	TestRooms._send(t, Command.PLACE_STAIRS, [1, A_LEFT + 2] as Array[int])
	var after_a := t.ledger.balance
	TestRooms._send(t, Command.PLACE_STAIRS, [1, B_LEFT + 2] as Array[int])
	check.call(after_a < before and t.ledger.balance < after_a, "both buildings pay from the one balance")
	check.call("stars" in t and not ("stars_b" in t) and t.population() >= 0, "stars and population are the lot's, one each")


static func _entries(check: Callable) -> void:
	var t := _two()
	var office_a := _office_with_stairs(t, A_LEFT)
	var office_b := _office_with_stairs(t, B_LEFT)
	check.call(office_a != 0 and office_b != 0 and office_a != office_b, "an office stands in each building")
	check.call(t.floors.building_of(A_LEFT + 4) == 0 and t.floors.building_of(B_LEFT + 4) == 1, "each office belongs to its own building")
	check.call(t.floors.entry_x_for(A_LEFT + 4) == A_LEFT and t.floors.entry_x_for(B_LEFT + 4) == B_LEFT, "arrivals enter by their own building's lobby")
	check.call(t.floors.entry_x_for(10) == A_LEFT and t.floors.entry_x_for(500) == B_LEFT, "places outside the lobbies go to the nearer building")
	var first: Array[int] = [TripsScript.GROUND_FLOOR, A_LEFT]
	var to_b: Array[int] = TripsScript.entry_near(t.floors, t.grid, first, PeopleScript.NONE, office_b)
	var to_a: Array[int] = TripsScript.entry_near(t.floors, t.grid, first, PeopleScript.NONE, office_a)
	check.call(to_b[1] == B_LEFT and to_a[1] == A_LEFT, "a worker for a room in the second building starts at the second lobby")
	var out_b: Array[int] = TripsScript.entry_near(t.floors, t.grid, first, office_b, PeopleScript.NONE)
	check.call(out_b[1] == B_LEFT, "someone leaving the second building walks out of its lobby")
	var legs: Variant = t.trips._find_between(t.floors, t.rooms, t.grid, first, PeopleScript.NONE, office_b)
	check.call(legs != null and (legs as Array)[0]["from_x"] == B_LEFT, "the route to a room in the second building starts at its lobby")
	var legs_a: Variant = t.trips._find_between(t.floors, t.rooms, t.grid, first, PeopleScript.NONE, office_a)
	check.call(legs_a != null and (legs_a as Array)[0]["from_x"] == A_LEFT, "the route to a room in the first starts at the first lobby")
	check.call(t.tenancy.reachable(t.floors, t.rooms, t.grid, office_b, A_LEFT), "a room in the second building counts as reached through its own lobby")
	# Same answer with one building: the entry is the old left edge.
	var one := _tower()
	_lobby(one, A_LEFT, A_RIGHT)
	check.call(one.floors.entry_x_for(0) == A_LEFT and one.floors.entry_x_for(599) == A_LEFT and one.floors.lobby_span() == ([A_LEFT, A_RIGHT, 1] as Array[int]), "one building keeps its single entry")


static func _no_crossing(check: Callable) -> void:
	var t := _two()
	var local := _kind("local_shaft")
	check.call(TestRooms._send(t, Command.PLACE_SHAFT, [local, 1, 6, A_LEFT + 20] as Array[int]) == RoomsScript.OK, "a shaft in the first building")
	check.call(TestRooms._send(t, Command.PLACE_SHAFT, [local, 1, 6, B_LEFT + 20] as Array[int]) == RoomsScript.OK, "a shaft in the second")
	for f in range(2, 6):
		t.floors.fill_span(f, A_LEFT, A_RIGHT)
		t.floors.fill_span(f, B_LEFT, B_RIGHT)
	var walk := RoutesScript.find(t.floors, t.rooms, t.grid, 1, A_LEFT, 1, B_LEFT)
	check.call(walk["reason"] != RoutesScript.OK, "nobody walks across the gap on floor 1")
	for f in range(2, 6):
		var up := RoutesScript.find(t.floors, t.rooms, t.grid, 1, A_LEFT, f, B_LEFT + 5)
		check.call(up["reason"] != RoutesScript.OK, "no route from the first lobby to floor %d of the second building" % f)
		var back := RoutesScript.find(t.floors, t.rooms, t.grid, 1, B_LEFT, f, A_LEFT + 5)
		check.call(back["reason"] != RoutesScript.OK, "no route from the second lobby to floor %d of the first" % f)
		var across := RoutesScript.find(t.floors, t.rooms, t.grid, f, A_LEFT + 5, f, B_LEFT + 5)
		check.call(across["reason"] != RoutesScript.OK, "no crossing on floor %d with a shaft on each side" % f)
		var own := RoutesScript.find(t.floors, t.rooms, t.grid, 1, B_LEFT, f, B_LEFT + 5)
		check.call(own["reason"] == RoutesScript.OK, "the second building's own shaft serves floor %d" % f)
	# Each shaft's halls are its own: a hall key names the shaft.
	var shafts := t.rooms.shaft_ids()
	check.call(shafts.size() == 2 and t.rooms.shaft_x(shafts[0]) != t.rooms.shaft_x(shafts[1]), "two shafts, one in each building")
	check.call(not t.floors.gap_overlaps(t.rooms.shaft_x(shafts[0]), t.rooms.shaft_x(shafts[0])) and not t.floors.gap_overlaps(t.rooms.shaft_x(shafts[1]), t.rooms.shaft_x(shafts[1])), "no shaft stands in the gap")
	for id: int in shafts:
		for floor_number: int in t.rooms.stops_of(id):
			check.call(floor_number < 1 or not t.floors.gap_overlaps(t.rooms.shaft_x(id), t.rooms.shaft_x(id) + 1), "no stop of shaft %d opens onto the gap" % id)


static func _cut_off(check: Callable) -> void:
	var t := _two()
	var office_a := _office_with_stairs(t, A_LEFT)
	var office_b := _office_with_stairs(t, B_LEFT)
	t.refresh_reach()
	check.call(not t.rooms.is_cut_off(office_a) and not t.rooms.is_cut_off(office_b), "both buildings' rooms are reached")
	# Take the second lobby away: its cells stay floor, but are no lobby.
	for floor_number: int in [1]:
		for column in range(B_LEFT, B_RIGHT + 1):
			t.floors._flags[t.floors._cell_index(floor_number, column)] &= ~FloorsScript.LOBBY
	t.floors.revision += 1
	t.refresh_reach()
	check.call(t.rooms.is_cut_off(office_b), "removing the second lobby cuts its rooms off")
	check.call(not t.rooms.is_cut_off(office_a), "the first building's rooms keep working")
	check.call(t.floors.lobby_spans().size() == 1, "one lobby is left")


static func _saves(check: Callable) -> void:
	var t := _two()
	_office_with_stairs(t, A_LEFT)
	_office_with_stairs(t, B_LEFT)
	Harness.step(t, 400)
	var copy := Harness.clone_via_save(t)
	check.call(copy != null, "a two-building save loads")
	if copy == null:
		return
	check.call(copy.floors.lobby_spans() == t.floors.lobby_spans() and copy.state_hash() == t.state_hash(), "a two-building save round-trips with a stable hash")
	Harness.step(t, 200)
	Harness.step(copy, 200)
	check.call(copy.state_hash() == t.state_hash(), "the loaded two-tower game plays on the same")
	var again := Harness.clone_via_save(copy)
	check.call(again != null and again.save() == copy.save(), "saving twice gives the same save")
	var one := _tower()
	_lobby(one, A_LEFT, A_RIGHT)
	var one_copy := Harness.clone_via_save(one)
	check.call(one_copy != null and one_copy.floors.lobby_spans().size() == 1 and one_copy.state_hash() == one.state_hash(), "a one-tower save loads as one tower")
