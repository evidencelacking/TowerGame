extends RefCounted
## Office workers walking out to lunch (#83): 3 in 5 (id % 5 < 3) walk to the nearest reachable lunch place and pay into
## its sales, the statistical lunch drops by one customer per walker, unreachable means leaving the tower, and the
## walks save and load.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Commerce := preload("res://scripts/sim/commerce.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const People := preload("res://scripts/sim/people.gd")
const Clock := preload("res://scripts/sim/clock.gd")

const LUNCH_TICK := 900  ## 11:00 on a weekday; noon is about 80 ticks later.
const MID_LUNCH := 750  ## 12:30, minute of day.
const LUNCH_OVER := 800  ## 13:20.


## Lobby on floors 1-2, floor 3 above with an office at 100 and fast food shops at the given columns. Linked: stairs.
static func _tower(linked: bool, shop_columns: Array[int], workers: int, seed_value: int = 42) -> TowerSim:
	var t := TowerSim.new(seed_value, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 163)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 100)
	for column in shop_columns:
		assert(t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("fast_food"), 3, column) == 0, "the shop places")
	if linked:
		t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
		t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	var office := _office(t)
	for n in workers:
		t.people.add_person(People.NONE, office, t.rng)
	return t


static func _office(t: TowerSim) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			return id
	return -1


static func _shops(t: TowerSim) -> Array[int]:
	var found: Array[int] = []
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "fast_food":
			found.append(id)
	return found


## Starts at a tick and steps until the clock reaches the minute of day (at most a day's ticks, so it ends).
static func _run_to(t: TowerSim, from_tick: int, minute: int) -> void:
	t.clock.set_to_tick(from_tick)
	var n := 0
	while t.clock.minute_of_day() < minute and n < 2550:
		t.step()
		n += 1


static func _on(t: TowerSim, minute: int) -> void:
	var n := 0
	while t.clock.minute_of_day() < minute and n < 2550:
		t.step()
		n += 1


static func _walkers(t: TowerSim) -> int:
	var n := 0
	for i in t.people.count():
		if t.people.id_at(i) % 5 < Commerce.WALKER_OF_FIVE:
			n += 1
	return n


static func run(check: Callable) -> void:
	# Who walks: ids 0, 1, 2 and 5 of six workers, nobody else, and a rule with no draw.
	var t := _tower(true, [112, 132], 6)
	var shops := _shops(t)
	var office := _office(t)
	check.call(_walkers(t) == 4, "six workers with ids 0 to 5: four have id %% 5 < 3 (%d)" % _walkers(t))
	check.call(t.commerce.lunch_room_of(0) == Commerce.WALK_DESK, "before lunch nobody has a lunch place")
	_run_to(t, LUNCH_TICK, MID_LUNCH)
	var right := true
	var walking := 0
	for i in t.people.count():
		var id := t.people.id_at(i)
		if id % 5 < Commerce.WALKER_OF_FIVE:
			walking += 1
			right = right and t.people.goal_room(i) == shops[0] and t.commerce.lunch_room_of(id) == shops[0]
		else:
			right = right and t.people.goal_room(i) == office and t.commerce.lunch_room_of(id) == Commerce.WALK_DESK
	check.call(walking == 4 and right, "walkers' goal is the nearest lunch place (the lower id on the near side); the rest stay at their desks")
	var away := 0
	for i in t.people.count():
		if t.people.id_at(i) % 5 < Commerce.WALKER_OF_FIVE and t.people.location_of(i) != office:
			away += 1
	check.call(away == 4, "the walkers have left the office for lunch (%d of 4)" % away)
	check.call(t.commerce.customers_today(shops[0]) >= 4, "the walkers pay into the near shop's sales (%d customers)" % t.commerce.customers_today(shops[0]))
	check.call(t.commerce.customers_today(shops[1]) == 0 or t.commerce.customers_today(shops[1]) < t.commerce.customers_today(shops[0]), "the far shop gets only the statistical lunch")

	# Back at the desk once lunch ends.
	_on(t, LUNCH_OVER)
	var back := true
	for i in t.people.count():
		back = back and t.people.goal_room(i) == office
	check.call(back, "after lunch everyone's goal is the office again")

	# No double counting: with plenty of workers the lunch total equals the old statistical total (the same draws).
	var matched := 0
	var tried := 0
	for seed_value in [1, 2, 3, 4, 5, 6]:
		var old := _tower(true, [112], 40, seed_value)
		old.commerce.walk_to_lunch = false
		var walk := _tower(true, [112], 40, seed_value)
		_run_to(old, LUNCH_TICK, MID_LUNCH)
		_run_to(walk, LUNCH_TICK, MID_LUNCH)
		var old_total := old.commerce.customers_today(_shops(old)[0])
		var new_total := walk.commerce.customers_today(_shops(walk)[0])
		var walkers := _walkers(walk)
		# The statistical pool before the drop is old_total less the visitors; the drop needs it to cover the walkers.
		var visitors := Commerce.visitors_for("fast_food", 3, 0) + Commerce.city_visitors_for("fast_food", 3, 0)
		if old_total - visitors >= walkers:
			tried += 1
			if absi(new_total - old_total) <= 1:
				matched += 1
	check.call(tried >= 1 and matched == tried, "with every worker able to reach food, lunch sales match the old statistical total (%d of %d seeds)" % [matched, tried])

	# Unreachable: the lunch place is not routed from the lobby, so the walkers leave the tower.
	var cut := _tower(false, [112], 6)
	_run_to(cut, LUNCH_TICK, MID_LUNCH)
	var left := true
	var any := false
	for i in cut.people.count():
		if cut.people.id_at(i) % 5 < Commerce.WALKER_OF_FIVE:
			any = true
			left = left and cut.people.goal_room(i) == People.NONE
	check.call(any and left, "with no lunch place reachable the walkers leave the tower")

	# Weekends: nobody walks.
	var weekend := _tower(true, [112], 6)
	var day_ticks := 2550
	_run_to(weekend, Clock.WE * day_ticks + LUNCH_TICK, MID_LUNCH)
	check.call(weekend.clock.day_of_week() == Clock.WE and weekend.commerce.lunch_room_of(0) == Commerce.WALK_DESK, "no one walks to lunch at the weekend")

	# A shop that is bulldozed mid-lunch sends its walkers back to their desks.
	var gone := _tower(true, [112], 6)
	_run_to(gone, LUNCH_TICK, MID_LUNCH)
	gone.commerce.remove_room(_shops(gone)[0])
	check.call(gone.commerce.lunch_room_of(0) == Commerce.WALK_DESK, "a removed lunch place drops its walkers")

	# Save and load keep the walks.
	var back_t := TowerSim.new(0)
	var fresh := _tower(true, [112, 132], 6)
	_run_to(fresh, LUNCH_TICK, MID_LUNCH)
	var data := fresh.save()
	check.call(back_t.load_state(data), "a save taken mid-lunch loads")
	check.call(back_t.commerce.lunch_room_of(0) == fresh.commerce.lunch_room_of(0) and back_t.commerce.lunch_room_of(0) != Commerce.WALK_DESK, "the walks survive save and load")
	check.call(back_t.state_hash() == fresh.state_hash(), "state hash matches after load")

