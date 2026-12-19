extends RefCounted
## The life cycle (#713, part 1): people have a birth day and age, children come of age and take a place or a tower job, workers
## retire at 65 and keep their id, old residents move away, and every milestone lands in a capped life record.

const TowerSim := preload("res://scripts/sim/tower.gd")
const LifeScript := preload("res://scripts/sim/life.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const NamesScript := preload("res://scripts/sim/names.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const TestEvaluation := preload("res://tests/test_evaluation.gd")
const TestLife := preload("res://tests/test_life.gd")
const Mixed := preload("res://tools/bench_mixed.gd")

## Expected retirements in the first 20-day year on the mixed benchmark tower (seed 42) under the old rule: the 300 senior
## office workers by the old hash, each 36 in 100,000 a day, 20 days = 2.16, recorded before #713 (tools/life_year.gd and the
## baseline script in the PR). Times 100.
const BASELINE_RETIRE_X100 := 216


## A condo family and an office: people 0 and 1 are an adult couple in the condo (person 2, the third resident, is gone), the
## office has five of its six workers (ids from 3, all 40), three stars so a worker may be housed, and nothing happens by chance.
static func _family() -> TowerSim:
	var t := TestEvaluation._pair("condo")
	t.stars = 3
	var width: int = CatalogueScript.row("condo")["width"]
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("office"), 3, 108 + 2 * width)
	var office: int = TestLife._last_room(t)
	t.people.remove_person(t.people.index_of(2))
	for k in 5:
		t.people.add_person(PeopleScript.NONE, office, t.rng)
	var ages: Array[int] = [TestLife.ADULT, TestLife.ADULT]
	TestLife._ages(t, ages)
	for id in range(3, t.people.next_id()):
		t.people.set_birth(t.people.index_of(id), t.people.today - AgeingScript.days_for(40))
	TestLife._only(t.life, "none")
	t.life.pair_up(0, 1)
	return t


static func _types(t: TowerSim, id: int) -> Array[int]:
	var types: Array[int] = []
	for n in t.life.record_count(id):
		types.append(t.life.record_entry(id, n)[0])
	return types


static func run(check: Callable) -> void:
	# Age by formula: LIFE_YEARS_PER_YEAR life years pass in a 20-day game year, so a life year is 5 days.
	var days_in_year := 20
	check.call(AgeingScript.LIFE_YEARS_PER_YEAR == 4 and AgeingScript.age_on(0, days_in_year) == 4 and AgeingScript.age_on(0, 4) == 0 and AgeingScript.age_on(0, 5) == 1 and AgeingScript.age_on(-90, 0) == 18, "age: a life year is 5 days at 4 life years a game year")
	var exact := true
	for age in range(0, 90):
		for roll in [0, 1, 2, 3, 4, 17]:
			exact = exact and AgeingScript.age_on(AgeingScript.birth_for(age, 1000, roll), 1000) == age
	check.call(exact, "age: birth_for gives exactly the asked age on the day, whatever the birthday roll")
	check.call(AgeingScript.stage_of(17) == AgeingScript.STAGE_CHILD and AgeingScript.stage_of(18) == AgeingScript.STAGE_YOUNG_ADULT and AgeingScript.stage_of(30) == AgeingScript.STAGE_ADULT and AgeingScript.stage_of(55) == AgeingScript.STAGE_SENIOR and AgeingScript.stage_of(65) == AgeingScript.STAGE_ELDER, "age: the stages start at 18, 30, 55 and 65")

	# Arrival ages: the 25/55/20 split holds, workers arrive 18-64, only non-workers arrive past 64, nobody is a child.
	var young := 0
	var adult := 0
	var senior := 0
	var worker_ok := true
	var other_ok := true
	for id in 4000:
		var w := NamesScript.arrival_age(11, id, true)
		var o := NamesScript.arrival_age(11, id, false)
		worker_ok = worker_ok and w >= 18 and w <= AgeingScript.WORKER_MAX_ARRIVAL
		other_ok = other_ok and o >= 18 and o <= 80 and NamesScript.age_band(11, id) == AgeingScript.band_of(o)
		match AgeingScript.band_of(w):
			NamesScript.BAND_YOUNG:
				young += 1
			NamesScript.BAND_ADULT:
				adult += 1
			_:
				senior += 1
	check.call(worker_ok and other_ok, "arrival: workers are 18 to 64, others 18 to 80 and in the band the old hash rolled")
	check.call(abs(young * 100 / 4000 - 25) <= 3 and abs(adult * 100 / 4000 - 55) <= 3 and abs(senior * 100 / 4000 - 20) <= 3, "arrival: the 25/55/20 split holds with workers' seniors folded into 55-64 (%d/%d/%d)" % [young, adult, senior])

	# The mixed benchmark tower: no worker arrives past 64, so nobody retires on day one; retirements match the old year.
	var m := Mixed.build(42)
	m.step()
	var workers := 0
	var past := 0
	var days_over_64 := 0
	var pool := {}  # office workers' birth days
	for i in m.people.count():
		if m.people.work_of(i) != PeopleScript.NONE:
			workers += 1
			past += 1 if m.people.age_of(i) > AgeingScript.WORKER_MAX_ARRIVAL else 0
			if m.rooms.kind_of(m.people.work_of(i)) == "office":
				pool[m.people.id_at(i)] = m.people.birth_of(i)
	check.call(workers > 1000 and past == 0, "day one: %d workers arrived and none is past 64" % workers)
	TestLife._only(m.life, "retire_per_100000")
	var day_one := m.life.retire(m)
	check.call(day_one.is_empty() and TestLife._kind_count(m.life, LifeScript.RETIREMENT) == 0, "day one: no retirement on the first evening, even when it is certain")
	for d in 20:
		for id: int in pool:
			if AgeingScript.age_on(pool[id], m.people.today + d) >= AgeingScript.RETIRE_AGE:
				days_over_64 += 1
	var x100: int = days_over_64 * LifeScript.RETIRE_PER_100000 / 1000
	check.call(x100 * 100 >= BASELINE_RETIRE_X100 * 85 and x100 * 100 <= BASELINE_RETIRE_X100 * 115, "yearly total: expected retirements in a seeded year are %d/100, the old rule's %d/100, within 15%%" % [x100, BASELINE_RETIRE_X100])
	check.call(LifeScript.CHILD_PERCENT == 3 and LifeScript.FAMILY_CHILD_BONUS == 3 and LifeScript.LEAVE_PERCENT == 20 and LifeScript.RETIRE_STAY_PERCENT == 50, "yearly total: births, leaving and staying on keep the rates they had")

	# Birth to coming of age to a tower job to retirement, one id throughout; staffing 6, condo cap 3, star population steady.
	var t := _family()
	var office: int = TestLife._last_room(t)
	var condo: int = t.rooms.room_ids()[0]
	check.call(t.rooms.kind_of(office) == "office" and t.rooms.people_in(office) == 6 and t.people.workers_in(office) == 5 and t.rooms.people_in(condo) == 3, "cycle: an office of six with one seat open and a condo of three")
	t.life.child_percent = 100
	var pop := t.permanent_population()
	t.life.daily(t)
	var kid: int = t.life.story(0)[3]
	check.call(t.life.is_child(kid) and t.life.age_of(t, kid) == 0 and t.life.stage_of(t, kid) == AgeingScript.STAGE_CHILD and t.permanent_population() == pop + 1, "cycle: a child is born, age 0, one more person")
	var born := t.life.record_entry(kid, 0)
	check.call(t.life.record_count(kid) == 1 and born[0] == LifeScript.REC_BORN and born[2] == 0 and _types(t, 0).has(LifeScript.REC_CHILD_BORN) and t.life.record_entry(0, t.life.record_count(0) - 1)[2] == kid, "cycle: the birth is in the child's record and both parents'")
	t.life.child_percent = 0
	t.people.today += AgeingScript.days_for(AgeingScript.COME_OF_AGE) - 1
	t.life.daily(t)
	check.call(t.life.is_child(kid) and t.life.age_of(t, kid) == 17, "cycle: a day short of 18 the child is still a child")
	t.people.today += 1
	pop = t.permanent_population()
	t.life.daily(t)
	var ki: int = t.people.index_of(kid)
	check.call(not t.life.is_child(kid) and t.life.age_of(t, kid) == 18 and t.life.stage_of(t, kid) == AgeingScript.STAGE_YOUNG_ADULT, "cycle: at 18 the child comes of age")
	check.call(t.people.home_of(ki) == condo and t.people.homes_in(condo) <= 3, "cycle: they stay in the family condo, which holds at most 3")
	check.call(t.people.work_of(ki) == office and t.people.workers_in(office) == 6, "cycle: and take the open seat in the tower office, which now has its six")
	check.call(t.permanent_population() == pop, "cycle: coming of age and the job do not change the population the star gate reads")
	t.people.today += 1
	t.life.daily(t)
	check.call(t.people.workers_in(office) <= 6 and t.life.record_count(kid) == 3, "cycle: the office is never over its six")
	# Retirement keeps the id.
	t.people.set_birth(ki, t.people.today - AgeingScript.days_for(AgeingScript.RETIRE_AGE))
	t.life.retire_per_100000 = 100000
	t.life.retire_stay_percent = 100
	pop = t.permanent_population()
	t.life.daily(t)
	ki = t.people.index_of(kid)
	check.call(ki != -1 and t.people.work_of(ki) == PeopleScript.NONE and t.people.home_of(ki) == condo and t.life.age_of(t, kid) == 65, "cycle: at 65 they retire, stay on in the condo, and are the same person")
	check.call(t.people.workers_in(office) == 6 and t.permanent_population() == pop + 1, "cycle: the office hires an arrival for the seat, one more person and no jump")
	var ending := t.life.story(t.life.story_count() - 1)
	check.call(ending[1] == LifeScript.RETIREMENT and ending[2] == kid and ending[3] == kid, "cycle: the retirement story names the same id twice")
	check.call(_types(t, kid) == [LifeScript.REC_BORN, LifeScript.REC_CAME_OF_AGE, LifeScript.REC_JOB, LifeScript.REC_RETIRED], "cycle: one id, one record: born, came of age, job, retired")
	var hired := t.people.id_at(t.people.count() - 1)
	check.call(t.people.work_of(t.people.count() - 1) == office and t.people.age_of(t.people.count() - 1) <= AgeingScript.WORKER_MAX_ARRIVAL and hired != kid, "cycle: the replacement is a new arrival of 18 to 64")

	# Nobody works on for ever: at 70 a worker retires whatever the chance.
	var late := _family()
	late.life.retire_stay_percent = 100
	late.people.set_birth(late.people.index_of(3), late.people.today - AgeingScript.days_for(AgeingScript.RETIRE_BY_AGE))
	late.life.daily(late)
	check.call(late.people.work_of(late.people.index_of(3)) == PeopleScript.NONE and TestLife._kind_count(late.life, LifeScript.RETIREMENT) == 1, "retire: a worker of 70 retires with the chance at 0")

	# Growing up with no job: below three stars, or with the office full, a grown child still has a home.
	var low := _family()
	low.stars = 2
	low.life.child_percent = 100
	low.life.daily(low)
	var low_kid: int = low.life.story(0)[3]
	low.life.child_percent = 0
	low.people.today += AgeingScript.days_for(AgeingScript.COME_OF_AGE)
	low.life.daily(low)
	check.call(low.people.home_of(low.people.index_of(low_kid)) == low.rooms.room_ids()[0] and low.people.work_of(low.people.index_of(low_kid)) == PeopleScript.NONE and TestLife._kind_count(low.life, LifeScript.GREW_STAY) == 1, "growing up: below three stars the grown child stays home with no job")
	var full := _family()
	full.people.add_person(PeopleScript.NONE, TestLife._last_room(full), full.rng)  # the sixth worker
	full.life.child_percent = 100
	full.life.daily(full)
	var full_kid: int = full.life.story(0)[3]
	full.life.child_percent = 0
	full.people.today += AgeingScript.days_for(AgeingScript.COME_OF_AGE)
	full.life.daily(full)
	check.call(full.people.work_of(full.people.index_of(full_kid)) == PeopleScript.NONE and full.people.workers_in(TestLife._last_room(full)) == 6, "growing up: a full office is never hired into")

	# A grown child with no place at home takes a place in another sold condo, else moves away; both are logged.
	var mv := TestEvaluation._pair("condo")
	TestLife._only(mv.life, "none")
	var home: int = mv.rooms.room_ids()[0]
	var other: int = TestLife._last_room(mv)
	mv.rooms.set_sold(other, true)
	var grown := mv.people.add_person(home, PeopleScript.NONE, mv.rng, AgeingScript.COME_OF_AGE)  # a fourth resident of a condo of three
	mv.life._kids.append(grown)
	check.call(mv.people.homes_in(home) == 4, "move: the condo is over its three with the grown child")
	mv.life.daily(mv)
	check.call(mv.people.home_of(mv.people.index_of(grown)) == other and mv.people.homes_in(home) == 3 and TestLife._kind_count(mv.life, LifeScript.GREW_MOVE) == 1, "move: the grown child takes a place in the other sold condo")
	check.call(_types(mv, grown).has(LifeScript.REC_CAME_OF_AGE) and _types(mv, grown).has(LifeScript.REC_MOVED_HOME), "move: it is in their record")
	var away := TestEvaluation._pair("condo")
	TestLife._only(away.life, "none")
	var away_home: int = away.rooms.room_ids()[0]
	var gone := away.people.add_person(away_home, PeopleScript.NONE, away.rng, AgeingScript.COME_OF_AGE)
	away.life._kids.append(gone)
	away.life.daily(away)
	check.call(away.people.index_of(gone) == -1 and TestLife._kind_count(away.life, LifeScript.GREW_OUT) == 1 and away.life.has_left(gone), "move: with no condo free the grown child moves away, and is remembered as having left")
	var last := away.life.record_of(gone)
	check.call(last[last.size() - 3] == LifeScript.REC_MOVED_AWAY and away.life.record_count(gone) >= 3, "move: their record keeps the milestones and ends moved away")

	# Old age: from 85 a resident may move away to family. There is no death.
	var old := TestEvaluation._pair("condo")
	TestLife._only(old.life, "move_away_per_100000")
	old.life.move_away_per_100000 = 100000
	var elder := old.people.id_at(0)
	old.people.set_birth(0, old.people.today - AgeingScript.days_for(84))
	old.life.daily(old)
	check.call(old.people.index_of(elder) != -1, "old age: nobody moves away at 84")
	old.people.today += AgeingScript.days_for(1)
	var count := old.people.count()
	old.life.daily(old)
	check.call(old.people.index_of(elder) == -1 and old.life.has_left(elder) and old.people.count() == count - 1 and TestLife._kind_count(old.life, LifeScript.MOVED_AWAY) == 1, "old age: at 85 a resident moves away to family and is remembered")

	# The record: 8 entries at most, the origin kept, the newest kept; a ring of the last 500 departures.
	var cap := LifeScript.new()
	cap.on_arrived(7, 3)
	for k in 12:
		cap.note_record(7, LifeScript.REC_PROMOTED, k, 10 + k)
	check.call(cap.record_count(7) == LifeScript.RECORD_MAX and cap.record_entry(7, 0)[0] == LifeScript.REC_ARRIVED and cap.record_entry(7, LifeScript.RECORD_MAX - 1)[2] == 11, "record: eight entries at most, the arrival kept and the newest last")
	for id in range(100, 100 + LifeScript.DEPARTED_MAX + 5):
		cap.on_arrived(id, 1)
		cap.on_gone(id, 2)
	check.call(cap.departed_count() == LifeScript.DEPARTED_MAX and not cap.has_left(100) and not cap.has_left(104) and cap.has_left(105) and cap.has_left(100 + LifeScript.DEPARTED_MAX + 4), "record: the ring keeps the last 500 departures")
	check.call(cap.record_count(105) == 2 and cap.record_entry(105, 1)[0] == LifeScript.REC_MOVED_AWAY and cap.record_count(7) == LifeScript.RECORD_MAX and cap.record_entry(99, 0).is_empty(), "record: a departed person keeps their record, an unknown id has none")
	var blank := LifeScript.new()
	check.call(blank.record_of(1).is_empty() and blank.age_of(TowerSim.new(1), 1) == -1 and blank.stage_of(TowerSim.new(1), 1) == -1, "record: a stranger has no record, age or stage")

	# Save and load: birth days, records and the departures ring come back, and the ints are validated.
	var saved := _family()
	saved.life.child_percent = 100
	saved.life.daily(saved)
	saved.people.remove_person(saved.people.index_of(3))
	var copy := TowerSim.new(7)
	check.call(copy.load_state(saved.save()) and copy.state_hash() == saved.state_hash(), "save: a tower with records and a departure loads to the same state hash")
	check.call(copy.life.record_of(0) == saved.life.record_of(0) and copy.life.has_left(3) and copy.people.birth_of(0) == saved.people.birth_of(0) and copy.people.today == saved.people.today, "save: records, the ring and birth days survive")
	check.call(LifeScript.valid_ints(saved.life.state_ints()) and LifeScript.valid_ints([0, 0, 0, 0, 0, 0]) and not LifeScript.valid_ints([0, 0, 0, 0, 1, 99, 1, 55, 0, 0, 0]) and not LifeScript.valid_ints([0, 0, 0, 0, 0]), "save: life ints are validated, a bad record type or a short list is refused")

	# Determinism: two identical towers living the same days agree.
	var one := _family()
	var two := _family()
	for tower: TowerSim in [one, two]:
		tower.life.child_percent = 50
		tower.life.retire_per_100000 = 5000
		for day in 30:
			tower.people.today += 5
			tower.life.daily(tower)
	check.call(one.state_hash() == two.state_hash() and one.life.state_ints() == two.life.state_ints(), "determinism: the same family lives the same 30 days")

	# Migration: an old save gets birth days from the old hash bands, workers 18-64, children 0-17; the star population is unchanged.
	var src := _family()
	src.life.child_percent = 100
	src.life.daily(src)
	var kid_old: int = src.life.story(0)[3]
	var v82 := src.save()
	var v81: Dictionary = v82.duplicate(true)
	v81["version"] = 81
	var wide: Array = v81["people"]
	var narrow: Array = wide.slice(0, Migration.PEOPLE_HEADER)
	for n in wide[2]:
		var at: int = Migration.PEOPLE_HEADER + n * PeopleScript.FIELDS
		narrow.append_array(wide.slice(at, at + PeopleScript.FIELDS - 1))
	v81["people"] = narrow
	var life_ints: Array = v81["life"]
	var cut := 1 + 2 * int(life_ints[0])
	cut += 1 + int(life_ints[cut])
	cut += 1 + int(life_ints[cut])
	cut += 1 + 5 * int(life_ints[cut])
	v81["life"] = life_ints.slice(0, cut)
	var up := TowerSim.new(1)
	check.call(up.load_state(v81) and up.people.count() == src.people.count() and up.permanent_population() == src.permanent_population(), "migration: a v81 save loads with the same people")
	var ages_ok := true
	for i in up.people.count():
		var id: int = up.people.id_at(i)
		var age: int = up.people.age_of(i)
		if id == kid_old:
			ages_ok = ages_ok and age >= 0 and age <= 17 and up.life.is_child(id)
		elif up.people.work_of(i) != PeopleScript.NONE:
			ages_ok = ages_ok and age >= 18 and age <= AgeingScript.WORKER_MAX_ARRIVAL
		else:
			ages_ok = ages_ok and age >= 18 and age <= 80
	check.call(ages_ok, "migration: children are 0-17, workers 18-64, everyone else 18-80")
	check.call(up.life.record_count(0) == 1 and up.life.record_entry(0, 0)[0] == LifeScript.REC_ARRIVED and up.life.record_entry(0, 0)[1] == -1 and up.life.record_entry(kid_old, 0)[0] == LifeScript.REC_BORN, "migration: each person has one record, arrived or born, with the day unknown (-1)")
	up.people.today += AgeingScript.days_for(AgeingScript.COME_OF_AGE)
	check.call(up.life.age_of(up, kid_old) >= AgeingScript.COME_OF_AGE, "migration: a migrated child keeps growing up")
