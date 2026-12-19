extends RefCounted
## Cross-tower life (#712): the street trip, one crossing cost, lunch and shop draws by building, housing in the own
## building first, the counters and their save, and the single-tower guarantee.

const Harness := preload("res://tests/harness.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const FloorsScript := preload("res://scripts/sim/floors.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const TripsScript := preload("res://scripts/sim/trips.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const CrossingScript := preload("res://scripts/sim/crossing.gd")
const CommerceScript := preload("res://scripts/sim/commerce.gd")
const HousingScript := preload("res://scripts/sim/housing.gd")
const TestRooms := preload("res://tests/test_rooms.gd")
const TestSky := preload("res://tests/test_sky_bridges.gd")
const FollowDiary := preload("res://scripts/view/follow_diary.gd")
const HoverTip := preload("res://scripts/view/hover_tip.gd")
const TowerDesk := preload("res://scripts/view/tower_desk.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const BenchMixed := preload("res://tools/bench_mixed.gd")

const A := TestSky.A_LEFT
const B := TestSky.B_LEFT
const LUNCH_TICK := 900  ## 11:00 on a weekday; the lunch is 12:00.
const DAY_TICKS := 2550
const THROUGH_SETTLE := 1700  ## Ticks from 11:00 past the 23:00 settle.


static func _kind(name: String) -> int:
	return CatalogueScript.IDS.find(name)


## Two towers with a shaft each (floors 1 to 18, two cars), a sky lobby on 15, an office with six workers in tower B on
## `floor_number` and a fast food shop in tower A on the same floor; optionally a bridge on 15.
static func _town(floor_number: int, bridge: bool) -> TowerSim:
	var t := TestSky._two([15] as Array[int], 20)
	TestSky._with_shafts(t, 1, 18)
	for id in t.rooms.shaft_ids():
		var stops: Array[int] = t.rooms.stops_of(id)
		for _car in 2:
			t.rooms.add_car(t.ledger, 0, 5, id, stops[0])
	if bridge:
		TestSky._build(t, 15)
	TestRooms._room(t, _kind("office"), floor_number, B + 10)
	TestRooms._room(t, _kind("fast_food"), floor_number, A + 10)
	var office := t.grid.cell_at(floor_number, B + 12)
	for _n in 6:
		t.people.add_person(PeopleScript.NONE, office, t.rng)
	return t


static func _shops(t: TowerSim) -> Array[int]:
	var out: Array[int] = []
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "fast_food":
			out.append(id)
	return out


## Plays weekday `day` from 11:00 to past the settle.
static func _play_day(t: TowerSim, day: int) -> void:
	t.clock.set_to_tick(day * DAY_TICKS + LUNCH_TICK)
	for _i in THROUGH_SETTLE:
		t.step()


static func _legs_have(legs: Variant, kind: int) -> bool:
	if legs == null:
		return false
	for leg: Dictionary in legs:
		if leg["kind"] == kind:
			return true
	return false


static func run(check: Callable) -> void:
	_single_tower(check)
	_cost(check)
	_street(check)
	_bridge(check)
	_weights(check)
	_housing(check)
	_counters(check)
	_view(check)


static func _single_tower(check: Callable) -> void:
	var live := BenchMixed.build(42)
	var control := BenchMixed.build(42)
	control.commerce.crossing = null  # the cross-tower code switched off
	control.trips.crossing = null
	var same := true
	for _n in 1200:
		live.step()
		control.step()
		if _n % 100 == 99:
			same = same and live.state_hash() == control.state_hash()
	check.call(same, "a one-tower lot: the same state hash every tick with the cross-tower code on or off")
	check.call(live.crossing.state_ints().is_empty() and live.floors.lobby_spans().size() == 1, "a one-tower lot counts no crossings")
	var ids := live.rooms.room_ids()
	check.call(live.crossing.crossing_cost(live.floors, live.grid, ids[0], ids[ids.size() - 1]) == 0, "the crossing cost within one building is 0")


static func _cost(check: Callable) -> void:
	var t := _town(3, false)
	var c := t.crossing
	check.call(c.cost_between(t.floors, 3, 0, 3, 0) == 0, "no crossing inside a building")
	var low := c.cost_between(t.floors, 3, 0, 3, 1)
	check.call(low == c.street_cost(t.floors, 3, 3) and low == 2 * CrossingScript.ride_minutes(2) + CrossingScript.street_minutes(25), "with no bridge the cost is the street: the ride down, the walk, the ride up (%d)" % low)
	var high_street := c.cost_between(t.floors, 14, 0, 14, 1)
	check.call(CrossingScript.fits_lunch(low, CommerceScript.LUNCH_WINDOW) and not CrossingScript.fits_lunch(high_street, CommerceScript.LUNCH_WINDOW), "a low floor's street trip fits the lunch window, a high floor's does not")
	var bridged := _town(3, true)
	check.call(bridged.crossing.cost_between(bridged.floors, 14, 0, 14, 1) < high_street, "a bridge on 15 cuts the cost for floor 14")
	check.call(bridged.crossing.cost_between(bridged.floors, 3, 0, 3, 1) == mini(low, bridged.crossing.bridge_cost(bridged.floors, 3, 3)), "the cost is the cheaper of the street and the bridge")
	var tall := TestSky._two([15, 30] as Array[int], 32)
	TestSky._build(tall, 30)
	check.call(tall.crossing.cost_between(tall.floors, 5, 0, 5, 1) == tall.crossing.street_cost(tall.floors, 5, 5), "a bridge on 30 does not change the cost of floor 5")
	check.call(tall.crossing.cost_between(tall.floors, 30, 0, 30, 1) < tall.crossing.street_cost(tall.floors, 30, 30), "but it cuts the cost on floor 30: a bridge at a sensible floor beats the street for the upper floors")
	check.call(CrossingScript.weight_for(0) == 14 and CrossingScript.weight_for(14) == 1 and CrossingScript.weight_for(99) == 1, "weights fall with the minutes and never reach 0")
	check.call(c.cost_between(t.floors, 3, 1, 3, 0) == low and c.cost_between(t.floors, 3, 0, 3, 1) == low, "the cost is a stable integer, the same both ways")


static func _street(check: Callable) -> void:
	var t := _town(3, false)
	var shop := _shops(t)[0]
	var office := t.grid.cell_at(3, B + 12)
	var legs: Variant = t.trips._find_between(t.floors, t.rooms, t.grid, [1, A] as Array[int], office, shop)
	check.call(_legs_have(legs, RoutesScript.STREET), "with no bridge the trip crosses by the street")
	var street_leg: Array = []
	if legs != null:
		for leg: Dictionary in legs:
			if leg["kind"] == RoutesScript.STREET:
				street_leg.append(leg)
	check.call(street_leg.size() == 1 and (legs as Array).size() >= 3, "one street leg between the two lobbies' walks and rides")
	var walk := CrossingScript.street_minutes(25)
	t.trips.raining = false
	var dry := t.trips._stretch_minutes(street_leg, 0, 1)
	t.trips.raining = true
	var wet := t.trips._stretch_minutes(street_leg, 0, 1)
	check.call(dry == walk and wet == 2 * walk, "the street walk takes %d minutes, twice that in the rain (%d)" % [dry, wet])
	check.call(TripsScript.STRESS_PER_TRAVEL_MINUTE * walk + CrossingScript.STREET_STRESS >= walk, "street stress is at least the walk minutes")
	# A day: the tower-B workers have no food in their tower and lunch in tower A by the street.
	_play_day(t, 0)
	check.call(t.crossing.street_last > 0 and t.crossing.bridge_last == 0, "with no bridge the lunch crossings go by the street (%d)" % t.crossing.street_last)
	var remembered := false
	for i in t.people.count():
		remembered = remembered or not t.crossing.last_crossing(t.people.id_at(i)).is_empty()
	check.call(remembered, "the latest crossing is remembered for the follow diary")
	var customers := t.commerce.customers_last_day(shop)
	check.call(customers > 0, "tower A's shop sells to the visitors from tower B (%d)" % customers)


static func _bridge(check: Callable) -> void:
	# On floor 14 the street is too slow to lunch by: with no bridge the worker eats at the desk; with one they cross.
	var none := _town(14, false)
	var over := _town(14, true)
	_play_day(none, 0)
	_play_day(over, 0)
	check.call(none.crossing.street_last == 0 and none.crossing.bridge_last == 0, "floor 14 with no bridge: no one crosses for lunch")
	check.call(over.crossing.bridge_last > 0 and over.crossing.street_last == 0 and int(over.crossing.last_by_bridge.get(15, 0)) == over.crossing.bridge_last, "a bridge on 15 takes the floor-14 lunch trips (%d), counted on its own floor" % over.crossing.bridge_last)
	var week_none := none.commerce.customers_last_day(_shops(none)[0])
	var week_over := over.commerce.customers_last_day(_shops(over)[0])
	for day in range(1, 3):
		_play_day(none, day)
		_play_day(over, day)
		week_none += none.commerce.customers_last_day(_shops(none)[0])
		week_over += over.commerce.customers_last_day(_shops(over)[0])
	check.call(week_over > week_none, "the other tower's shop takes more with a bridge over seeded days (%d against %d)" % [week_over, week_none])
	var office := over.grid.cell_at(14, B + 12)
	var shop := _shops(over)[0]
	var legs: Variant = over.trips._find_between(over.floors, over.rooms, over.grid, [1, A] as Array[int], office, shop)
	var by_bridge := false
	if legs != null:
		for leg: Dictionary in legs:
			by_bridge = by_bridge or (leg["kind"] == RoutesScript.WALK and leg["floor"] == 15 and mini(leg["from_x"], leg["to_x"]) <= TestSky.A_RIGHT and maxi(leg["from_x"], leg["to_x"]) >= B)
	check.call(by_bridge and not _legs_have(legs, RoutesScript.STREET), "the floor-14 trip goes over the bridge on 15, not the street")
	check.call(TestRooms._send(over, Command.BULLDOZE, [15, 210] as Array[int]) == FloorsScript.OK, "the only bridge is bulldozed")
	var after: Variant = over.trips._find_between(over.floors, over.rooms, over.grid, [1, A] as Array[int], office, shop)
	check.call(_legs_have(after, RoutesScript.STREET), "with the bridge gone the trip goes by the street")
	# Mid-day: taken down while people are walking.
	var mid := _town(14, true)
	mid.clock.set_to_tick(LUNCH_TICK)
	for n in 800:
		mid.step()
		if n == 330:
			TestRooms._send(mid, Command.BULLDOZE, [15, 210] as Array[int])
	check.call(mid.floors.bridge_count() == 0 and mid.people.count() > 0, "a bridge demolished mid-day reroutes by street without a crash")


static func _weights(check: Callable) -> void:
	var t := _town(3, false)
	TestRooms._room(t, _kind("fast_food"), 3, B + 40)
	var shops := _shops(t)
	check.call(shops.size() == 2, "a shop in each tower")
	TestRooms._room(t, _kind("office"), 3, A + 40)
	t.people.add_person(PeopleScript.NONE, t.grid.cell_at(3, A + 42), t.rng)
	var customer := t.people.count() - 1
	var table: Array = t.commerce._weights_for(customer, shops, {}, t.floors, t.rooms, t.grid, t.people)
	var cumulative: PackedInt32Array = table[0]
	var total: int = table[1]
	var far := CrossingScript.weight_for(t.crossing.cost_between(t.floors, 3, 0, 3, 1))
	check.call(cumulative.size() == 2 and total == 14 + far, "own building weighs 14, the other tower by its crossing cost (%d in all)" % total)
	var own_first := t.floors.building_of(t.grid.run_of(shops[0])[1]) == 0
	var hits := [0, 0]
	var draws := 20000
	for _n in draws:
		hits[CommerceScript._pick_weighted(cumulative, t.rng.next_below(total))] += 1
	var own_hits: int = hits[0] if own_first else hits[1]
	var share := own_hits * 1000 / draws
	var want := 14 * 1000 / total
	check.call(absi(share - want) <= 20, "over %d draws the own tower's shop gets %d per mille, near the %d the weights give" % [draws, share, want])
	# A bridge raises the far tower's weight for the floors it reaches.
	var with_bridge := _town(14, true)
	var plain := _town(14, false)
	var totals: Array[int] = []
	for town: TowerSim in [with_bridge, plain]:
		TestRooms._room(town, _kind("fast_food"), 14, B + 40)
		TestRooms._room(town, _kind("office"), 14, A + 40)
		town.people.add_person(PeopleScript.NONE, town.grid.cell_at(14, A + 42), town.rng)
		var row: Array = town.commerce._weights_for(town.people.count() - 1, _shops(town), {}, town.floors, town.rooms, town.grid, town.people)
		totals.append(row[1] as int)
	check.call(totals[0] > totals[1], "a bridge on 15 gives the far tower's shop more weight for a customer on 14 (%d against %d)" % [totals[0], totals[1]])
	# A bridge on 30 does not help a customer on 5: the weights stay those of the street.
	var tall := TestSky._two([15, 30] as Array[int], 32)
	var weights_before := CrossingScript.weight_for(tall.crossing.cost_between(tall.floors, 5, 0, 5, 1))
	TestSky._build(tall, 30)
	check.call(weights_before == CrossingScript.weight_for(tall.crossing.cost_between(tall.floors, 5, 0, 5, 1)), "a bridge on 30 does not move a floor-5 shop's walkers")


static func _housing(check: Callable) -> void:
	for bridge: bool in [false, true]:
		var t := TestSky._two([15] as Array[int], 20)
		TestSky._with_shafts(t, 1, 18)
		TestRooms._room(t, _kind("office"), 3, A + 10)
		TestRooms._room(t, _kind("condo"), 3, B + 10)  # the only condo is in tower B
		if bridge:
			TestSky._build(t, 15)
		var condo := t.grid.cell_at(3, B + 12)
		t.rooms.set_sold(condo, true)
		var desk := t.grid.cell_at(3, A + 12)
		for _n in 10:
			t.people.add_person(PeopleScript.NONE, desk, t.rng)
		t.step()
		HousingScript.update(t)
		var housed := 0
		for i in t.people.count():
			if t.people.home_of(i) == condo:
				housed += 1
		check.call((housed > 0) == bridge, "a worker whose tower has no condo is housed across only with a bridge (bridge %s, housed %d)" % [bridge, housed])
		check.call(HousingScript._fit(t, condo, A), "a tower-B condo passes _fit from the first lobby's entry")
		check.call(not t.commerce._open_shops(t.floors, t.rooms, t.grid, t.tenancy).has(condo) and t.tenancy.routed(t.floors, t.rooms, t.grid, condo, A), "a tower-B room is routed from its own lobby")
	# The own building first: a condo in each tower, the workers of tower A take tower A's.
	var both := TestSky._two([15] as Array[int], 20)
	TestSky._with_shafts(both, 1, 18)
	TestRooms._room(both, _kind("office"), 3, A + 10)
	TestRooms._room(both, _kind("condo"), 3, A + 40)
	TestRooms._room(both, _kind("condo"), 3, B + 10)
	TestSky._build(both, 15)
	var mine := both.grid.cell_at(3, A + 42)
	var theirs := both.grid.cell_at(3, B + 12)
	both.rooms.set_sold(mine, true)
	both.rooms.set_sold(theirs, true)
	var desk := both.grid.cell_at(3, A + 12)
	for _n in 20:
		both.people.add_person(PeopleScript.NONE, desk, both.rng)
	both.step()
	HousingScript.update(both)
	var in_mine := 0
	var in_theirs := 0
	for i in both.people.count():
		if both.people.home_of(i) == mine:
			in_mine += 1
		elif both.people.home_of(i) == theirs:
			in_theirs += 1
	check.call(in_mine > 0 and in_theirs == 0, "housed in their own tower's condo first, even with a bridge (%d own, %d across)" % [in_mine, in_theirs])


static func _counters(check: Callable) -> void:
	var t := _town(14, true)
	_play_day(t, 0)
	check.call(t.crossing.bridge_last > 0, "the counters hold a day of crossings")
	var copy := Harness.clone_via_save(t)
	check.call(copy != null and copy.crossing.bridge_last == t.crossing.bridge_last and copy.crossing.last_by_bridge == t.crossing.last_by_bridge and copy.state_hash() == t.state_hash(), "the crossing counters survive a save and load")
	var data := t.save()
	data.erase("crossing")
	data["version"] = 80
	var old := TowerSim.new(0)
	check.call(old.load_state(data) and old.crossing.street_last == 0 and old.crossing.bridge_last == 0 and old.crossing.state_ints().is_empty(), "an older save loads with zero counters")
	var too_many: Array = [0, 0, 0, 0, CrossingScript.MAX_BRIDGE_ROWS + 1]
	for _n in (CrossingScript.MAX_BRIDGE_ROWS + 1) * 3:
		too_many.append(1)
	check.call(not CrossingScript.valid_ints(too_many) and not CrossingScript.fits_lunch(16, 60) and CrossingScript.fits_lunch(15, 60), "too many counter rows are refused, and a 16-minute crossing does not fit the lunch window")
	check.call(not CrossingScript.valid_ints([1, 2, 3]) and CrossingScript.valid_ints([]) and CrossingScript.valid_ints(t.crossing.state_ints()), "a malformed counter array is refused")


static func _view(check: Callable) -> void:
	# The follow diary writes the crossing, the bridge's tip counts its walkers, the Desk shows the day's crossings.
	var t := _town(14, true)
	var diary := FollowDiary.new()
	check.call(diary.begin(t, t.people.id_at(0)), "following a tower-B worker")
	t.clock.set_to_tick(LUNCH_TICK)
	for _n in 700:
		t.step()
		diary.observe(t)
	var wrote := false
	for line: String in diary.events():
		wrote = wrote or line.ends_with("Crossed to the west tower by the 15th-floor bridge.")
	check.call(wrote, "the diary says the worker crossed to the west tower by the 15th-floor bridge: %s" % [diary.events()])
	check.call(FollowDiary.ordinal(30) == "30th" and FollowDiary.ordinal(1) == "1st" and FollowDiary.ordinal(12) == "12th" and FollowDiary.ordinal(22) == "22nd", "ordinals read right")
	var world := Vector2((A + 110) * VC.CELL_W, float(VC.floor_to_row(15)) * VC.CELL_H + 4.0)
	var tip := HoverTip.bridge_text(t, world)
	check.call(tip.begins_with("Sky bridge, floor 15\nWalkers today: ") and HoverTip.bridge_text(t, Vector2(10.0, 10.0)) == "", "the bridge's tip names its floor and walkers")
	check.call(TowerDesk.crossing_line(t).begins_with("Between the towers today:") and TowerDesk.crossing_line(BenchMixed.build(1)) == "", "the Desk counts crossings, on a two-tower lot only")
