extends RefCounted
## Workers living in the tower (#83, part 2): from star 3, one office worker in ten (id % 10 == 0) takes a free slot in a
## reachable sold condo and commutes inside the building; not counted as a condo resident; reverts when the home goes.

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const People := preload("res://scripts/sim/people.gd")
const Housing := preload("res://scripts/sim/housing.gd")
const TestTenancy := preload("res://tests/test_tenancy.gd")
const TestOfficeDay := preload("res://tests/test_office_day.gd")


static func _at(t: TowerSim, minute: int) -> void:
	t.clock.set_to_tick(TestOfficeDay._tick_at(minute, 0))
	for i in 10:
		t.step()


## Floor 3 with an office, then a condo, linked by stairs; filled at 10:00 on a weekday. Two condos' worth of free slots:
## one resident is sent away so the condo has a free slot.
static func _tower() -> TowerSim:
	var t := TowerSim.new(7, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 131, 2)
	t.floors.fill_span(3, 100, 170)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("office"), 3, 110)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("condo"), 3, 130)
	TestTenancy._link(t)
	_at(t, 10 * 60)
	return t


static func _condo(t: TowerSim) -> int:
	for id in t.rooms.room_ids():
		if CatalogueScript.is_condo(t.rooms.kind_of(id)):
			return id
	return -1


static func _free_slot(t: TowerSim, condo: int) -> void:
	for i in t.people.count():
		if t.people.home_of(i) == condo:
			t.people.remove_person(i)
			return


static func _housed(t: TowerSim) -> Array[int]:
	var ids: Array[int] = []
	for i in t.people.count():
		if t.people.home_of(i) != People.NONE and t.people.work_of(i) != People.NONE:
			ids.append(t.people.id_at(i))
	return ids


static func run(check: Callable) -> void:
	var t := _tower()
	var condo := _condo(t)
	check.call(condo >= 0 and t.rooms.is_sold(condo) and t.people.count() == 9, "housing: the test tower has 6 workers and 3 residents")
	_free_slot(t, condo)
	var before_residents: int = t.population_breakdown()["overall"]["residents"]
	var total := t.permanent_population()

	t.stars = 2
	Housing.update(t)
	check.call(_housed(t).is_empty(), "housing: below star 3 nobody is housed")

	t.stars = 3
	Housing.update(t)
	var housed := _housed(t)
	var wanted: Array[int] = []
	for i in t.people.count():
		if t.people.work_of(i) != People.NONE and t.people.id_at(i) % 10 == 0:
			wanted.append(t.people.id_at(i))
	check.call(not wanted.is_empty() and housed == wanted, "housing: every worker with id % 10 == 0 is housed, nobody else")
	var i := t.people.index_of(housed[0])
	check.call(t.people.home_of(i) == condo, "housing: the housed worker's home is the condo")
	check.call(t.population_breakdown()["overall"]["residents"] == before_residents and t.permanent_population() == total, "housing: the resident count and the population are unchanged")
	Housing.update(t)
	check.call(_housed(t) == housed, "housing: the pass is idempotent")

	# Saved and loaded: the same state, still housed.
	var copy := TowerSim.new(0)
	check.call(copy.load_state(t.save()) and copy.state_hash() == t.state_hash() and copy.people.home_of(copy.people.index_of(housed[0])) == condo, "housing: a save round-trips with the worker housed")
	check.call(int(t.save()["version"]) == TowerSim.SAVE_VERSION, "housing: the save carries the current version")

	# The commute stays inside: overnight they are in the condo, and walk to the office without leaving the building.
	_at(t, 5 * 60)
	check.call(t.people.location_of(t.people.index_of(housed[0])) == condo, "housing: overnight they are at home in the condo")
	var outside := false
	for minute in range(5 * 60, 10 * 60):  # the morning commute: never outside the tower, so never entering from the lobby edge
		_at(t, minute)
		var k := t.people.index_of(housed[0])
		outside = outside or (t.people.location_of(k) == People.NONE and t.people.trip_state(k) == People.TRIP_IDLE)
	check.call(not outside and t.people.location_of(t.people.index_of(housed[0])) == t.people.work_of(t.people.index_of(housed[0])), "housing: the housed worker commutes inside and is at the office by 10:00, never outside")

	# Fewer stars: they go back to commuting from outside.
	t.stars = 2
	Housing.update(t)
	check.call(_housed(t).is_empty() and t.people.work_of(t.people.index_of(housed[0])) != People.NONE, "housing: dropping below star 3 sends them back outside, still employed")

	# The condo goes: sold back, then bulldozed.
	t.stars = 3
	Housing.update(t)
	check.call(_housed(t) == housed, "housing: housed again at star 3")
	t.rooms.set_sold(condo, false)
	Housing.update(t)
	check.call(_housed(t).is_empty(), "housing: an unsold condo sends them back")
	t.rooms.set_sold(condo, true)
	Housing.update(t)
	t.people.remove_room(condo)
	check.call(_housed(t).is_empty() and t.people.homes_in(condo) == 0, "housing: bulldozing the condo removes its residents but leaves no worker housed")
	var workers := 0
	for k in t.people.count():
		if t.people.work_of(k) != People.NONE:
			workers += 1
	check.call(workers == 6, "housing: all 6 workers remain after the condo goes")
