extends RefCounted
## Rent level tests (5.3): four levels, per-unit, SET_RENT, rent in the catalogue, higher rent
## lowers quality for the same stress, quarterly income by level, condo lock, saves.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Rent := preload("res://scripts/sim/rent.gd")
const Evaluation := preload("res://scripts/sim/evaluation.gd")
const Grades := preload("res://scripts/sim/grades.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const TestTenancy := preload("res://tests/test_tenancy.gd")
const TestOfficeDay := preload("res://tests/test_office_day.gd")
const TestCondos := preload("res://tests/test_condos.gd")
const TestApartments := preload("res://tests/test_apartments.gd")
const TestAssisted := preload("res://tests/test_assisted_living.gd")
const TestHotel := preload("res://tests/test_hotel.gd")
const People := preload("res://scripts/sim/people.gd")
const TestEvaluation := preload("res://tests/test_evaluation.gd")

const QUARTER_TICKS := 12750  ## 5 days of 2,550 ticks (#586).


## A linked tower with two offices on floor 3, both leased, their workers having made trips.
static func _two_offices() -> TowerSim:
	var t := TestTenancy._tower()
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 120)
	TestTenancy._link(t)
	TestTenancy._run_at(t, TestTenancy.MORNING_TICK)
	TestOfficeDay._at(t, 12 * 60 + 30)
	for k in 600:
		t.step()
	return t


static func _set_all(t: TowerSim, stress: int) -> void:
	for i in t.people.count():
		t.people.set_stress(i, stress)


## Applies SET_RENT through the command queue.
static func _command(t: TowerSim, room: int, level: int) -> void:
	t.enqueue(TowerSim.Command.make(t.tick + 1, TowerSim.Command.SET_RENT, [room, level] as Array[int]))
	t.step()


## Steps through the quarter's five day starts (the clock is set to one tick before each), so the
## rent a quarter pays is all credited. Leaves the clock on the new quarter's first tick.
static func settle_quarter(t: TowerSim) -> void:
	for day in 5:
		t.clock.set_to_tick((day + 1) * (QUARTER_TICKS / 5) - 1)
		t.step()


## Income credited at the given tick.
static func _income_at(t: TowerSim, at_tick: int) -> int:
	var total := 0
	for line: Array in t.ledger.lines:
		if line[2] == t.ledger.INCOME and line[0] == at_tick:
			total += line[1]
	return total


static func run(check: Callable) -> void:
	# Rent is catalogue data: four levels, the default is $10,000.
	var rents: Array = Catalogue.row("office")["rent"]
	check.call(rents.size() == Rent.LEVELS and Rent.LEVELS == 4, "an office has four rent levels in the catalogue")
	check.call(rents[Rent.DEFAULT_LEVEL] == 10000, "the default office rent is $10,000")
	check.call(rents[0] < rents[1] and rents[1] < rents[2] and rents[2] < rents[3], "rent rises with the level")
	check.call(Rent.is_rentable("office") and Rent.is_rentable("hotel_suite") and not Rent.is_rentable("condo") and not Rent.is_rentable("stairs"), "only offices and hotel rooms have rent levels")

	var t := _two_offices()
	var ids := t.rooms.room_ids()
	var a: int = ids[0]
	var b: int = ids[1]
	check.call(t.rooms.kind_of(a) == "office" and t.rooms.kind_of(b) == "office", "the test tower has two offices")
	check.call(t.rent_level(a) == Rent.DEFAULT_LEVEL and t.rent_amount(a) == 10000, "a new office starts at the default level and rent")

	# Per unit: setting one office leaves the other alone.
	var hash_before := t.state_hash()
	_command(t, a, Rent.LEVEL_HIGH)
	check.call(t.rent_level(a) == Rent.LEVEL_HIGH and t.rent_level(b) == Rent.DEFAULT_LEVEL, "SET_RENT changes only the chosen office")
	check.call(t.rent_amount(a) == rents[3] and t.rent_amount(b) == rents[2], "rent amounts are per unit")
	check.call(t.last_refusal == 0, "SET_RENT succeeds with no refusal")
	check.call(t.messages.entry(t.messages.count() - 1)[1] == Messages.RENT_SET, "a rent change is logged")
	check.call(t.state_hash() != hash_before, "the rent level is part of the state hash")

	# Same stress, higher rent: worse quality and grade. Lower rent: better.
	_set_all(t, 90)
	t.rent.set_rent(t.rooms, a, Rent.DEFAULT_LEVEL)
	check.call(t.quality(a) == 210 and t.grade(a) == Grades.GRADE_A, "stress 90 at the default rent is quality 210 and A")
	t.rent.set_rent(t.rooms, a, Rent.LEVEL_HIGH)
	check.call(t.quality(a) < 210 and t.grade(a) == Grades.GRADE_B, "the highest rent lowers the grade for the same stress")
	check.call(t.quality(b) == 210, "the other office's quality is unchanged")
	_set_all(t, 120)
	t.rent.set_rent(t.rooms, a, Rent.DEFAULT_LEVEL)
	var base_quality := t.quality(a)
	check.call(t.grade(a) == Grades.GRADE_B, "stress 120 at the default rent is B")
	t.rent.set_rent(t.rooms, a, Rent.LEVEL_GREEN)
	check.call(t.quality(a) > base_quality, "a lower rent raises quality")
	t.rent.set_rent(t.rooms, a, Rent.LEVEL_LOW)
	check.call(t.quality(a) > base_quality and t.grade(a) == Grades.GRADE_A, "the lowest rent raises the grade for the same stress")

	# Toggling rent does not clear "conditions are terrible" (owner ruling 2026-12-04, #36): the room's
	# stress is untouched, so it stays grade C at every level, and restoring the rent restores the state.
	var rough := _two_offices()
	var ra: int = rough.rooms.room_ids()[0]
	_set_all(rough, 200)
	var terrible_hash := rough.state_hash()
	check.call(rough.grade(ra) == Grades.GRADE_C, "stress 200 at the default rent is grade C")
	rough.rent.set_rent(rough.rooms, ra, Rent.LEVEL_LOW)
	check.call(rough.grade(ra) == Grades.GRADE_C, "the lowest rent does not lift a terrible room out of C")
	rough.rent.set_rent(rough.rooms, ra, Rent.DEFAULT_LEVEL)
	check.call(rough.grade(ra) == Grades.GRADE_C and rough.state_hash() == terrible_hash, "toggling rent leaves the terrible state as it was")

	# The same guard for every other graded kind with rent levels (the shops are not graded, condos are locked).
	for kind in ["apartment", "assisted", "hotel_single", "hotel_twin", "hotel_suite"]:
		var k: TowerSim = TestApartments._tower() if kind == "apartment" else (TestAssisted._tower() if kind == "assisted" else TestHotel._tower(1, kind, true))
		var kid: int = k.rooms.room_ids()[0]
		for n in k.rooms.people_in(kid):
			k.people.add_person(kid, People.NONE, k.rng)
		for i in k.people.count():
			k.people.set_stress(i, People.STRESS_MAX)
			k.grades._tripped[k.people.id_at(i)] = true
		var k_hash := k.state_hash()
		check.call(k.people.count() > 0 and k.grade(kid) == Grades.GRADE_C, "%s: maximum stress at the default rent is grade C" % kind)
		k.rent.set_rent(k.rooms, kid, Rent.LEVEL_LOW)
		check.call(k.grade(kid) == Grades.GRADE_C, "%s: the lowest rent does not lift a terrible room out of C" % kind)
		k.rent.set_rent(k.rooms, kid, Rent.DEFAULT_LEVEL)
		check.call(k.grade(kid) == Grades.GRADE_C and k.state_hash() == k_hash, "%s: toggling rent leaves the terrible state as it was" % kind)

	# The lowest rent is no immunity: a terrible office still leaves after OFFICE_RED_DAYS red evaluations.
	var lo := TestEvaluation._pair("office")
	var lo_office: int = lo.rooms.room_ids()[0]
	lo.rent.set_rent(lo.rooms, lo_office, Rent.LEVEL_LOW)
	TestEvaluation._stress(lo, TestEvaluation.C_STRESS)
	for day in Evaluation.OFFICE_RED_DAYS - 1:
		lo.evaluate_tenants()
		check.call(lo.people.workers_in(lo_office) == 6, "an office at the lowest rent stays through red day %d" % (day + 1))
	lo.evaluate_tenants()
	check.call(lo.people.workers_in(lo_office) == 0 and lo.rent_level(lo_office) == Rent.LEVEL_LOW, "an office at the lowest rent leaves after OFFICE_RED_DAYS red days")

	# Refusals: condos are locked, bad levels, unknown rooms.
	check.call(t.rent.set_rent(t.rooms, a, 4) == Rent.BAD_LEVEL and t.rent.set_rent(t.rooms, a, -1) == Rent.BAD_LEVEL, "levels outside 0 to 3 are refused")
	check.call(t.rent.set_rent(t.rooms, 99999, 1) == Rent.NO_SUCH_ROOM, "an unknown room is refused")
	var c := TestCondos._tower()
	var condo := TestCondos._condo(c)
	check.call(c.rent.set_rent(c.rooms, condo, 3) == Rent.CONDO_LOCKED and c.rent_level(condo) == Rent.DEFAULT_LEVEL, "condo rent cannot be changed")
	_command(c, condo, 3)
	check.call(c.last_refusal == Rent.CONDO_LOCKED and c.messages.entry(c.messages.count() - 1)[1] == Messages.RENT_REFUSED, "a SET_RENT on a condo is refused and logged")
	check.call(c.rent.stress_offset(c.rooms, condo) == 0 and c.rent_amount(condo) == 0, "a condo has no rent offset or rent")

	# Income scales with level: one quarter's rent is credited at the quarter start.
	var low := _two_offices()
	var mid := _two_offices()
	var high := _two_offices()
	for room: int in low.rooms.room_ids():
		_command(low, room, Rent.LEVEL_LOW)
	for room: int in high.rooms.room_ids():
		_command(high, room, Rent.LEVEL_HIGH)
	var gained: Array[int] = []
	for tower: TowerSim in [low, mid, high]:
		var from := tower.ledger.lines.size()
		settle_quarter(tower)
		var sum := 0
		for line: Array in tower.ledger.lines.slice(from):
			if line[2] == tower.ledger.INCOME:
				sum += line[1]
		gained.append(sum)
	check.call(gained[1] == 2 * 10000, "two default offices pay $20,000 over a quarter's five days (got %d)" % gained[1])
	check.call(gained[0] == 2 * rents[0] and gained[2] == 2 * rents[3], "rent income follows each office's level")
	check.call(gained[0] < gained[1] and gained[1] < gained[2], "income rises with the rent level")
	mid.step()
	check.call(_income_at(mid, mid.tick) == 0, "rent is credited once a day, not every tick")

	# An empty office pays no rent.
	var empty := TestTenancy._tower()
	settle_quarter(empty)
	check.call(empty.clock.quarter_started and _income_at(empty, empty.tick) == 0, "an unleased office pays no rent")

	# Daily rent (#261): a fifth a day, the remainder on the quarter's last day; a leaver stops paying.
	var daily := _two_offices()
	var d_from := daily.ledger.lines.size()
	daily.clock.set_to_tick(QUARTER_TICKS / 5 - 1)
	daily.step()
	check.call(daily.clock.day_started and not daily.clock.quarter_started and _income_at(daily, daily.tick) == 2 * 2000, "day 1 pays a fifth of the quarterly rent")
	for day in [2, 3, 4]:  # the quarter's other day starts
		daily.clock.set_to_tick(day * (QUARTER_TICKS / 5) - 1)
		daily.step()
	daily.clock.set_to_tick(QUARTER_TICKS - 1)
	daily.step()
	check.call(_income_at(daily, daily.tick) == 2 * 2000, "the last day pays the remainder")
	var d_total := 0
	for line: Array in daily.ledger.lines.slice(d_from):
		if line[2] == daily.ledger.INCOME:
			d_total += line[1]
	check.call(d_total == 2 * 10000, "five days pay exactly one quarter's rent")
	check.call(Rent.day_share(10003, false) == 2000 and Rent.day_share(10003, true) == 10003 - 4 * 2000, "day_share: a fifth, then the remainder")
	var leaver := _two_offices()
	var l_from := leaver.ledger.lines.size()
	leaver.clock.set_to_tick(QUARTER_TICKS / 5 - 1)
	leaver.step()
	for x in [110, 120]:
		leaver.rooms.bulldoze(leaver.grid, leaver.floors, leaver.ledger, leaver.tick, 3, x)
	for day in [2, 3, 4]:  # the quarter's other day starts
		leaver.clock.set_to_tick(day * (QUARTER_TICKS / 5) - 1)
		leaver.step()
	leaver.clock.set_to_tick(QUARTER_TICKS - 1)
	leaver.step()
	var l_total := 0
	for line: Array in leaver.ledger.lines.slice(l_from):
		if line[2] == leaver.ledger.INCOME:
			l_total += line[1]
	check.call(l_total == 2 * 2000, "a tenant who leaves after day 1 pays one day")

	# Saves: levels survive, a bad list is refused, bulldozing forgets the level.
	var other := TowerSim.new(7, 100000000)
	check.call(other.load_state(t.save()), "a save with rent levels loads")
	check.call(other.state_hash() == t.state_hash() and other.rent_level(a) == Rent.LEVEL_LOW, "rent levels survive a save round trip")
	var bad := t.save()
	bad["rent"] = [1, a, 9]
	check.call(not TowerSim.new(7, 100000000).load_state(bad), "a rent level outside 0 to 3 is refused on load")
	bad["rent"] = [3]
	check.call(not TowerSim.new(7, 100000000).load_state(bad), "a malformed rent list is refused on load")
	var no_rent := t.save()
	no_rent.erase("rent")
	check.call(not TowerSim.new(7, 100000000).load_state(no_rent), "a save without rent is refused")
	t.enqueue(TowerSim.Command.make(t.tick + 1, TowerSim.Command.BULLDOZE, [3, 110] as Array[int]))
	t.step()
	check.call(not t.rooms.has_room(a) and t.rent.state_ints().size() == 1, "bulldozing an office forgets its rent level")
