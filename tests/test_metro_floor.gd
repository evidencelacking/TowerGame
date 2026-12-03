extends RefCounted
## The metro as a whole basement floor (#361): one flat price, the full tower width, placed only on a basement floor
## with no rooms on it, refusing rooms afterwards and a second station; stairs and lifts still stop there. Saves
## from before it hold a 32 wide station, which load_state widens for free or, when the floor holds other rooms,
## removes and refunds. The twelve trains a day come on fixed ticks that no seed changes.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Grid := preload("res://scripts/sim/grid.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")

const OLD_PRICE := 1000000


static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	return t


static func _place(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func _full_floor() -> Array[int]:
	return [-1, 0, Grid.WIDTH_UNITS]


static func _metro_id(t: TowerSim) -> int:
	for id: int in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "metro":
			return id
	return 0


## A tower as a pre-#361 save held it: the station 32 wide at columns 100 to 131 of B1.
static func _old_station_tower(with_shop: bool) -> TowerSim:
	var t := _tower()
	_place(t, "metro", -1, 0)
	var id := _metro_id(t)
	t.grid.remove(id)
	t.grid.place(id, -1, 100, 32)
	if with_shop:
		var shop := _place(t, "fast_food", -1, 140)
		assert(shop == Rooms.OK, "the shop shares the old station's floor, refusal %d" % shop)
	return t


static func run(check: Callable) -> void:
	# The catalogue entry.
	check.call(Catalogue.field("metro", "width") == Grid.WIDTH_UNITS and Catalogue.field("metro", "height") == 1, "metro floor: one floor, as wide as the tower")
	check.call(Catalogue.cost("metro") == 3000000 and Catalogue.star("metro") == 3 and Catalogue.field("metro", "limit") == 1 and not Catalogue.field("metro", "removable"), "metro floor: a flat $3,000,000, star 3, one per tower, permanent")

	# Placement: the whole floor for the flat price, with no floor-slab charge even where nothing is built above.
	var t := _tower()
	var before := t.ledger.balance
	check.call(_place(t, "metro", -1, 0) == Rooms.OK, "metro floor: places on an empty B1")
	check.call(before - t.ledger.balance == 3000000, "metro floor: it costs exactly $3,000,000 (%d)" % (before - t.ledger.balance))
	var station_run := t.grid.run_of(_metro_id(t))
	check.call(station_run == _full_floor(), "metro floor: it spans columns 0 to %d of B1 (%s)" % [Grid.WIDTH_UNITS - 1, str(station_run)])
	var floored := true
	for column: int in Grid.WIDTH_UNITS:
		floored = floored and t.floors.has_floor(-1, column)
	check.call(floored, "metro floor: the whole floor is built")

	# Refusals: a second station, rooms on the metro floor, and a station that does not start at the left edge.
	check.call(t.rooms.check_place(t.grid, t.floors, "metro", -2, 0)["reason"] == Rooms.ONE_STATION, "metro floor: a second station is refused, even on another floor")
	check.call(t.rooms.check_place(t.grid, t.floors, "fast_food", -1, 140)["reason"] == Rooms.OVERLAPS_ROOM, "metro floor: a room on the metro floor is refused")
	check.call(t.rooms.check_place(t.grid, t.floors, "fast_food", -2, 140)["reason"] != Rooms.OVERLAPS_ROOM, "metro floor: the floor below takes rooms as before")
	var shifted := _tower()
	check.call(shifted.rooms.check_place(shifted.grid, shifted.floors, "metro", -1, 20)["reason"] == Rooms.OFF_TOWER, "metro floor: a station that does not start at column 0 is refused")
	check.call(shifted.rooms.check_place(shifted.grid, shifted.floors, "metro", 3, 0)["reason"] == Rooms.NOT_BASEMENT, "metro floor: still refused above ground")

	# A basement floor that already holds a room cannot take the station.
	var busy := _tower()
	check.call(_place(busy, "fast_food", -1, 140) == Rooms.OK, "metro floor: a shop goes on B1 first")
	check.call(busy.rooms.check_place(busy.grid, busy.floors, "metro", -1, 0)["reason"] == Rooms.OVERLAPS_ROOM, "metro floor: a floor with a room on it is refused")
	check.call(busy.rooms.check_place(busy.grid, busy.floors, "metro", -2, 0)["reason"] == Rooms.OK, "metro floor: an empty floor below is not")

	# Stairs still stop on the metro floor.
	check.call(t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, -1, 100) == Rooms.OK, "metro floor: stairs from the lobby reach it")
	check.call(t.tenancy.transit_linked(t.floors, t.rooms, t.grid), "metro floor: the stairs link it")
	var lift := t.rooms.check_place_shaft(t.grid, t.floors, "local_shaft", -1, 3, 200)
	check.call(lift["reason"] != Rooms.OVERLAPS_LINK and lift["reason"] != Rooms.OVERLAPS_ROOM, "metro floor: a lift may stop on it (refusal %d)" % lift["reason"])

	# Saves from before: a station with its floor to itself is widened for free, keeping its room id.
	var old := _old_station_tower(false)
	var old_id := _metro_id(old)
	var old_balance := old.ledger.balance
	var widened := TowerSim.new(1, 1)
	check.call(widened.load_state(old.save()), "metro floor: an old save with a 32 wide station loads")
	check.call(_metro_id(widened) == old_id and widened.grid.run_of(old_id) == _full_floor(), "metro floor: the old station is widened to the whole floor and keeps its id (%s)" % str(widened.grid.run_of(old_id)))
	check.call(widened.ledger.balance == old_balance, "metro floor: widening costs and refunds nothing")
	var again := TowerSim.new(2, 1)
	check.call(again.load_state(widened.save()) and again.state_hash() == widened.state_hash(), "metro floor: the widened tower saves and loads unchanged")
	check.call(widened.rooms.check_place(widened.grid, widened.floors, "fast_food", -1, 140)["reason"] == Rooms.OVERLAPS_ROOM, "metro floor: the widened floor refuses rooms")

	# A station whose floor holds other rooms is removed and its old $1,000,000 refunded, and the log says so.
	var crowded := _old_station_tower(true)
	var crowded_balance := crowded.ledger.balance
	var shop_id := 0
	for id: int in crowded.rooms.room_ids():
		if crowded.rooms.kind_of(id) == "fast_food":
			shop_id = id
	var cleared := TowerSim.new(1, 1)
	check.call(cleared.load_state(crowded.save()), "metro floor: an old save whose metro floor holds a shop loads")
	check.call(_metro_id(cleared) == 0 and cleared.rooms.kind_of(shop_id) == "fast_food", "metro floor: the old station is removed and the shop stays")
	check.call(cleared.ledger.balance == crowded_balance + OLD_PRICE, "metro floor: it is refunded $1,000,000 (%d, was %d)" % [cleared.ledger.balance, crowded_balance])
	var logged := false
	for i: int in cleared.messages.count():
		var line := cleared.messages.entry(i)
		logged = logged or (line[1] == Messages.ROOM_REMOVED and line[2] == Catalogue.IDS.find("metro") and line[3] == -1)
	check.call(logged, "metro floor: the removal is logged")
	check.call(cleared.star_facts()["metro"] == 0 and cleared.rooms.check_place(cleared.grid, cleared.floors, "metro", -2, 0)["reason"] == Rooms.OK, "metro floor: the owner may build a new station on an empty floor")
	var refund_again := TowerSim.new(3, 1)
	check.call(refund_again.load_state(cleared.save()) and refund_again.ledger.balance == cleared.ledger.balance, "metro floor: loading the corrected save refunds nothing more")

	# The save version and its step.
	check.call(TowerSim.SAVE_VERSION == 59 and Migration.can_migrate(58, 59) and Migration.upgrade_step(58, {"version": 58}).size() == 1, "metro floor: save version 59, with a step from 58 that changes only the version")

	# The trains: twelve a day, evenly spaced, from the first tick of the day, the same for every seed.
	check.call(Clock.DAY_TICKS == Clock.period_ticks(0) + Clock.period_ticks(1) + Clock.period_ticks(2) + Clock.period_ticks(3) + Clock.period_ticks(4) + Clock.period_ticks(5), "metro trains: the day length is the six periods")
	var starts: Array[int] = []
	for tod: int in Clock.DAY_TICKS:
		if Clock.train_arriving(tod) >= 0:
			starts.append(tod)
	check.call(starts.size() == Clock.TRAINS_PER_DAY and starts[0] == 0, "metro trains: twelve a day, the first at the start of the day (%d)" % starts.size())
	var even := starts.size() == Clock.TRAINS_PER_DAY
	var spacing := Clock.DAY_TICKS / Clock.TRAINS_PER_DAY
	for n: int in starts.size():
		var after := starts[n + 1] if n + 1 < starts.size() else Clock.DAY_TICKS
		even = even and Clock.train_arriving(starts[n]) == n and Clock.train_tick(n) == starts[n] and after - starts[n] >= spacing and after - starts[n] <= spacing + 1
	check.call(even, "metro trains: each is %d or %d ticks after the last (%s)" % [spacing, spacing + 1, str(starts)])
	check.call(Clock.train_arriving(-1) == -1 and Clock.train_arriving(Clock.DAY_TICKS) == -1, "metro trains: none outside the day")
	var runs: Array = []
	for seed_value: int in [1, 99]:
		var sim := TowerSim.new(seed_value, 1000000)
		var arrivals: Array[int] = []
		for i: int in Clock.DAY_TICKS * 3:
			if Clock.train_arriving(sim.clock.tick_of_day()) >= 0:
				arrivals.append(i)
			sim.step()
		runs.append(arrivals)
	check.call(runs[0] == runs[1] and runs[0].size() == 3 * Clock.TRAINS_PER_DAY, "metro trains: the same ticks on every seed, 12 a day for 3 days (%d)" % runs[0].size())
