extends RefCounted
## Rush-hour tuning (#191): the lobby bias on shop trips (70 / 50 / 70 percent by morning, lunch and evening rush) and
## the extra waiting stress in a crowded hall (min(1, queue / 2) per minute, rush periods only, two or more passenger
## shafts only).

const TowerSim := preload("res://scripts/sim/tower.gd")
const Rush := preload("res://scripts/sim/rush.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const People := preload("res://scripts/sim/people.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Harness := preload("res://tests/harness.gd")
const TestShafts := preload("res://tests/test_shafts.gd")
const TestCars := preload("res://tests/test_cars.gd")

const RUSH_TICK := 10  ## Period 1 (morning rush).
const QUIET_TICK := 700  ## Period 2 (morning, no rush).
const MORNING_MINUTE := 400  ## 6:40, period 1.
const QUIET_MINUTE := 600  ## 10:00, period 2.
const LUNCH_MINUTE := 720  ## 12:00, period 3.
const EVENING_MINUTE := 1080  ## 18:00, period 5.
const WORKERS := 200


## Lobby on floors 1-2, an office on 3, a far shop on floor 4 (lower id) and a near shop on floor 3, joined by stairs.
static func _shops_tower() -> TowerSim:
	var t := TowerSim.new(7, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 163)
	t.floors.fill_span(4, 100, 163)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 100)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("fast_food"), 4, 112)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("fast_food"), 3, 112)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 3, 140)
	var office := -1
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			office = id
	for n in WORKERS:
		t.people.add_person(People.NONE, office, t.rng)
	return t


## The share of customers (out of the two shops' total) that went to the shop nearest the lobby, in percent, for a meal
## served at a minute of day.
static func _near_share(minute: int) -> int:
	var t := _shops_tower()
	var shops: Array[int] = []
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "fast_food":
			shops.append(id)
	t.commerce._serve("fast_food", 120, 50, t.floors, t.rooms, t.grid, t.people, t.tenancy, t.rng, Clock.WD1, minute)
	var far: int = t.commerce.customers_today(shops[0])
	var near: int = t.commerce.customers_today(shops[1])
	return near * 100 / maxi(1, near + far)


## Two passenger shafts (or one), no cars: whoever queues stays queued. Person 0 queues alone at floor 1; persons 1 to 5
## queue together at floor 5. Returns the tower after `ticks` steps from the given tick.
static func _hall(second_shaft: bool, from_tick: int, ticks: int) -> TowerSim:
	var t := TestShafts._tall()
	TestShafts._shaft(t, 1, 30, 100)
	if second_shaft:
		TestShafts._shaft(t, 1, 30, 110)
	var shaft := TestCars._shaft_id(t, 1, 100)
	t.clock.set_to_tick(from_tick)
	for _n in 6:
		var pid := t.people.add_person(-1, -1, t.rng)
		t.people.set_riding(t.people.index_of(pid), 0)  # waiting for a car, as Trips leaves a person who joined a hall queue
	t.rooms.join_queue(0, shaft, 1, 20)
	for pid in range(1, 6):
		t.rooms.join_queue(pid, shaft, 5, 20)
	Harness.step(t, ticks)
	return t


static func _stress(t: TowerSim, id: int) -> int:
	return t.people.stress_of(t.people.index_of(id))


static func run(check: Callable) -> void:
	# The tables.
	check.call(Rush.lobby_percent(1) == 70 and Rush.lobby_percent(3) == 50 and Rush.lobby_percent(5) == 70, "lobby bias is 70, 50, 70 percent in the three rushes")
	check.call(Rush.lobby_percent(2) == 0 and Rush.lobby_percent(4) == 0 and Rush.lobby_percent(6) == 0, "no bias outside the rushes")
	check.call(Rush.waiting_extra(1, 2, 0) == 0 and Rush.waiting_extra(1, 2, 1) == 0, "a queue of 0 or 1 adds nothing")
	check.call(Rush.waiting_extra(1, 2, 2) == 1 and Rush.waiting_extra(3, 5, 40) == 1, "a queue of 2 or more adds 1, capped at 1")
	check.call(Rush.waiting_extra(1, 1, 40) == 0, "a single passenger shaft is unaffected")
	check.call(Rush.waiting_extra(2, 2, 40) == 0 and Rush.waiting_extra(6, 2, 40) == 0, "nothing outside rush periods")

	# The bias shifts trips toward the shop nearest the lobby in the morning and evening rushes, less so at lunch.
	var quiet := _near_share(QUIET_MINUTE)
	var morning := _near_share(MORNING_MINUTE)
	var lunch := _near_share(LUNCH_MINUTE)
	var evening := _near_share(EVENING_MINUTE)
	check.call(quiet > 35 and quiet < 65, "without the bias the two shops split about evenly (%d%%)" % quiet)
	check.call(morning >= quiet + 20, "morning rush: more trips go to the lobby side (%d%% against %d%%)" % [morning, quiet])
	check.call(evening >= quiet + 20, "evening rush: more trips go to the lobby side (%d%% against %d%%)" % [evening, quiet])
	check.call(lunch > quiet and lunch < morning, "lunch bias is weaker than the morning's (%d%%)" % lunch)
	check.call(_near_share(MORNING_MINUTE) == morning, "the bias is deterministic: same seed, same split")

	# A long queue gains stress faster than a short one, by one per minute, in a rush with two passenger shafts.
	var rush := _hall(true, RUSH_TICK, 60)
	var gap := _stress(rush, 1) - _stress(rush, 0)
	check.call(_stress(rush, 0) > 0, "the lone waiter still gains the baseline stress (%d)" % _stress(rush, 0))
	check.call(gap > 0, "a long queue raises stress faster than a short one (gap %d)" % gap)
	var minutes: int = rush.clock.minute_of_day() - Clock.PERIOD_1_START + 1  # minutes Trips acted on, the first included
	check.call(gap <= minutes, "the extra is capped at 1 per minute (gap %d over %d minutes)" % [gap, minutes])
	# Not in the quiet period, and not with a single passenger shaft.
	var quiet_hall := _hall(true, QUIET_TICK, 60)
	check.call(_stress(quiet_hall, 1) == _stress(quiet_hall, 0), "no extra outside the rush periods")
	var single := _hall(false, RUSH_TICK, 60)
	check.call(_stress(single, 1) == _stress(single, 0), "a single-shaft tower is unaffected")
	check.call(_stress(single, 0) == _stress(quiet_hall, 0), "baseline waiting stress is unchanged by the rush rules")

	# Determinism.
	check.call(_hall(true, RUSH_TICK, 60).state_hash() == rush.state_hash(), "the same rush hall hashes the same twice")
