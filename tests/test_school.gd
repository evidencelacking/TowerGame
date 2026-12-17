extends RefCounted
## Schools (#370): the catalogue row (24 seats, 3 stars, $150,000, 16 wide), children only, weekdays only,
## the 08:15 drop-off and 15:15 pick-up rows, the odd-id school age split with the daycare, the synergy
## on condos, and a fixed-seed day in which children attend. Our own kind: every number is a tunable.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Commerce := preload("res://scripts/sim/commerce.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const People := preload("res://scripts/sim/people.gd")
const Synergy := preload("res://scripts/sim/synergy.gd")
const Names := preload("res://scripts/sim/names.gd")
const RoomInfo := preload("res://scripts/view/room_info.gd")
const Grades := preload("res://scripts/sim/grades.gd")
const ChildCare := preload("res://scripts/sim/child_care.gd")
const Mood := preload("res://scripts/sim/mood.gd")

const DAY_TICKS := 2550


static func _tower(with_daycare: bool = false) -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 163)
	var kinds: Array[String] = ["school"]
	if with_daycare:
		kinds.append("daycare")
	var x := 100
	for kind: String in kinds:
		var refusal := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 3, x)
		assert(refusal == 0, "%s places, refusal %d" % [kind, refusal])
		x += int(Catalogue.field(kind, "width"))
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	return t


static func _room(t: TowerSim, kind: String) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == kind:
			return id
	return -1


## n children counted as inside the tower (on a long trip), each registered as a child. Returns their ids.
static func _children(t: TowerSim, n: int, minutes: int = 600) -> Array[int]:
	var ids: Array[int] = []
	for k in n:
		var id := t.people.add_person(People.NONE, People.NONE, t.rng)
		t.people.start_trip(t.people.index_of(id), minutes)
		t.life._kids.append(id)
		ids.append(id)
	return ids


static func _serve(t: TowerSim, kind: String, day: int, minute: int) -> void:
	t.commerce._serve(kind, Commerce.SCHOOL_WINDOW, 100, t.floors, t.rooms, t.grid, t.people, t.tenancy, t.rng, day, minute, t.life)


static func _odd(ids: Array[int]) -> int:
	var n := 0
	for id: int in ids:
		if id % 2 == 1:
			n += 1
	return n


static func run(check: Callable) -> void:
	# The row: 24 seats, star 3, $150,000, 16 wide.
	var row: Dictionary = Catalogue.row("school")
	check.call(int(row["cost"]) == 150000 and int(row["width"]) == 16 and Catalogue.star("school") == 3, "school: $150,000, 16 wide, unlocks at 3 stars")
	check.call(int(Commerce.PROFILES["school"]["seats"]) == 24 and Commerce.seats_per_meal("school", Commerce.SCHOOL_WINDOW) == 24, "school: 24 seats a visit row")
	check.call(Rooms.PLACEABLE.has("school") and Commerce.is_shop("school") and Names.TITLES.has("school"), "school: placeable, trades like a shop, has titles")
	check.call(Catalogue.cost("daycare") < Catalogue.cost("school") and Catalogue.star("school") > Catalogue.star("daycare"), "school: dearer and a star above the daycare")
	var rows := 0
	for meal: Array in Commerce.MEALS:
		if meal[3] == "school":
			rows += 1
			check.call(meal[1] == 45 and meal[2] == 70 and (meal[0] == 495 or meal[0] == 915), "school: drop-off 08:15 and pick-up 15:15, 45 minute window, 70 percent")
	check.call(rows == 2, "school: two visit rows")
	check.call(Commerce.income_for("school", 0) == -2000 and Commerce.income_for("school", 24) == 4000, "school: an empty day loses $2,000 (softened from $4,000)")
	var sinfo := {"kind": "school", "floor_label": "3", "width": 16, "occupants": [] as Array[String], "capacity": 0, "vacant": false, "customers_grade": false, "grade": Grades.GRADE_NONE, "rentable": false, "upkeep": 0, "reasons": [] as Array[int]}
	check.call("\n".join(RoomInfo.lines_for(sinfo)).contains("weekdays only"), "school: the room panel says it earns on weekdays only")
	check.call(int(Commerce.PROFILES["school"]["linger_minutes"]) == 360 and bool(Commerce.PROFILES["school"]["weekdays"]), "school: six hour stay, weekdays only")
	check.call(Catalogue.IDS.find("school") == Catalogue.IDS.find("helipad") + 1, "school: appended to the ids, so existing saves keep their numbering")

	# Who: children only; weekdays only; school-age (odd id) children only; 24 seats a row.
	var t := _tower()
	var school := _room(t, "school")
	check.call(school >= 0, "school: placed")
	for k in 6:
		t.people.start_trip(t.people.index_of(t.people.add_person(People.NONE, People.NONE, t.rng)), 600)
	_serve(t, "school", Clock.WD1, Commerce.SCHOOL_DROP_OFF)
	check.call(t.commerce.customers_today(school) == 0, "school: adults are not taken in")
	var kids := _children(t, 60)
	_serve(t, "school", Clock.WE, Commerce.SCHOOL_DROP_OFF)
	check.call(t.commerce.customers_today(school) == 0, "school: closed at the weekend")
	_serve(t, "school", Clock.WD2, Commerce.SCHOOL_DROP_OFF)
	check.call(_odd(kids) >= 24 and t.commerce.customers_today(school) == 24, "school: 60 children (%d of school age) fill its 24 seats (%d)" % [_odd(kids), t.commerce.customers_today(school)])
	_serve(t, "school", Clock.WD2, Commerce.SCHOOL_PICK_UP)
	check.call(t.commerce.customers_today(school) == 48, "school: the pick-up row seats 24 more visits (%d)" % t.commerce.customers_today(school))

	# A few children: only the odd ids come.
	var few := _tower()
	var few_ids := _children(few, 10)
	_serve(few, "school", Clock.WD1, Commerce.SCHOOL_DROP_OFF)
	check.call(few.commerce.customers_today(_room(few, "school")) == _odd(few_ids), "school: only the school-age children of 10 come (%d)" % few.commerce.customers_today(_room(few, "school")))

	# The daycare keeps the even ids while a school stands, and every child without one.
	var d := _tower(true)
	var daycare := _room(d, "daycare")
	var d_kids := _children(d, 20)
	d.commerce._serve("daycare", 60, 100, d.floors, d.rooms, d.grid, d.people, d.tenancy, d.rng, Clock.WD1, 480, d.life)
	check.call(d.commerce.customers_today(daycare) == d_kids.size() - _odd(d_kids), "daycare: with a school it takes only the even ids (%d)" % d.commerce.customers_today(daycare))
	check.call(not Commerce.school_age_split("daycare", 3, false), "daycare: without a school it takes every child")

	# Synergy: +14 condo demand within 10 floors, never past the condo cap of 30; school 14 plus daycare 10 is 24.
	var run_condo := [8, 100, 8]
	var near_school := [["school", [12, 100, 16]]]
	check.call(Synergy.demand_percent(run_condo, near_school) == 14, "synergy: a school adds 14 to condo demand")
	check.call(Synergy.demand_percent(run_condo, [["school", [20, 100, 16]]]) == 14 and Synergy.demand_percent([60, 100, 8], near_school) == 14, "synergy: a school serves the whole building, so 12 or 50 floors away still adds 14 (owner 2026-12-17)")
	check.call(Synergy.demand_percent(run_condo, near_school + [["daycare", [9, 100, 12]]]) == 24, "synergy: school and daycare add up to 24, under the cap of 30")

	# Whole building (owner 2026-12-17): the places count wherever the school stands. Changed: the condo demand had a 10 floor reach.
	check.call(ChildCare.places(t.rooms) == 24 and ChildCare.places(d.rooms) == 36, "places: a school gives 24 and a daycare 12, whatever the floor")

	# Children without a place lower mood and bring petty crime (#370, owner 2026-12-17). New.
	var c := _tower()
	var condo_refusal := c.rooms.place_room(c.grid, c.floors, c.ledger, 0, Catalogue.IDS.find("condo"), 3, 140)
	check.call(condo_refusal == 0, "childcare: a condo places for the test")
	var home := _room(c, "condo")
	var born: Array[int] = []
	for k in 26:
		var kid := c.people.add_person(home, People.NONE, c.rng)
		c.life._kids.append(kid)
		born.append(kid)
	check.call(ChildCare.unplaced_ids(c.life.child_ids(), ChildCare.places(c.rooms)) == [born[24], born[25]], "childcare: 26 children and 24 places leave the two newest without one")
	var counts := Mood.floor_counts(c.people, c.grid, c.floors)
	var before_term := 0
	for f: Array in c.mood.factors(c.rooms, c.grid, c.grades, c.people, counts, c.people.index_of(born[0])):
		if f[0] == Mood.REASON_CHILDCARE:
			before_term += 1
	c.evaluate_step(1)
	counts = Mood.floor_counts(c.people, c.grid, c.floors)
	var penalty := 0
	for f: Array in c.mood.factors(c.rooms, c.grid, c.grades, c.people, counts, c.people.index_of(born[0])):
		if f[0] == Mood.REASON_CHILDCARE:
			penalty = f[1]
	check.call(before_term == 0 and penalty == -ChildCare.MOOD_PENALTY and Mood.REASON_NAMES.size() > Mood.REASON_CHILDCARE, "childcare: a home with a child that has no place feels a small mood penalty (%d)" % penalty)
	var calm := _tower()
	var calm_home_ok := calm.rooms.place_room(calm.grid, calm.floors, calm.ledger, 0, Catalogue.IDS.find("condo"), 3, 140) == 0
	var calm_home := _room(calm, "condo")
	for k in 24:
		calm.life._kids.append(calm.people.add_person(calm_home, People.NONE, calm.rng))
	calm.evaluate_step(1)
	check.call(calm_home_ok and calm.mood.unplaced_homes.is_empty(), "childcare: 24 children in 24 places feel nothing")
	var homeless := _tower()
	homeless.rooms.place_room(homeless.grid, homeless.floors, homeless.ledger, 0, Catalogue.IDS.find("condo"), 3, 140)
	homeless.rooms.bulldoze(homeless.grid, homeless.floors, homeless.ledger, 0, 3, 100)  # the school goes: every child is without a place
	for k in 3:
		homeless.life._kids.append(homeless.people.add_person(_room(homeless, "condo"), People.NONE, homeless.rng))
	check.call(ChildCare.places(homeless.rooms) == 0 and ChildCare.unplaced_ids(homeless.life.child_ids(), 0).size() == 3, "childcare: with no school or daycare every child is without a place")
	check.call(ChildCare.crime_percent(0, false) == 0 and ChildCare.crime_percent(5, false) == 10 and ChildCare.crime_percent(100, false) == ChildCare.CRIME_MAX and ChildCare.crime_percent(5, true) == 5, "crime: 2 percent a child, at most 30, halved with a security office")
	var quiet_balance := calm.ledger.balance
	var quiet_hits := 0
	for day in 40:
		if ChildCare.daily_crime(calm.rooms, calm.life.child_ids(), calm.people, calm.ledger, calm.messages, 0, calm.rng):
			quiet_hits += 1
	check.call(quiet_hits == 0 and calm.ledger.balance == quiet_balance, "crime: no unplaced children, no incidents and no money lost")
	var hits := 0
	var crime_before := c.ledger.balance
	for day in 40:
		if ChildCare.daily_crime(c.rooms, c.life.child_ids(), c.people, c.ledger, c.messages, 0, c.rng):
			hits += 1
	check.call(hits > 0 and crime_before - c.ledger.balance == hits * ChildCare.CRIME_COST, "crime: two unplaced children bring petty crime that costs money (%d incidents in 40 days)" % hits)

	# No visible school run (owner 2026-12-17): school visits are counted seats, so no child changes where it is. Matched already.
	var run_kids := _children(few, 10)
	var spots: Array[int] = []
	for id: int in run_kids:
		spots.append(few.people.location_of(few.people.index_of(id)) * 10 + few.people.trip_state(few.people.index_of(id)))
	_serve(few, "school", Clock.WD1, Commerce.SCHOOL_DROP_OFF)
	_serve(few, "school", Clock.WD1, Commerce.SCHOOL_PICK_UP)
	var after_spots: Array[int] = []
	for id: int in run_kids:
		after_spots.append(few.people.location_of(few.people.index_of(id)) * 10 + few.people.trip_state(few.people.index_of(id)))
	check.call(spots == after_spots, "school run: the drop-off and pick-up rows move nobody, so there is no traffic spike")

	# A fixed-seed day: children inside attend, the day settles, and a second run agrees.
	var a := _tower()
	var b := _tower()
	for tower: TowerSim in [a, b]:
		_children(tower, 40, 1300)
		tower.clock.set_to_tick(0)
		for n in DAY_TICKS:
			tower.step()
	var sch := _room(a, "school")
	check.call(a.commerce.customers_last_day(sch) > 0, "school: a seeded day sees children attend (%d visits)" % a.commerce.customers_last_day(sch))
	check.call(a.state_hash() == b.state_hash(), "school: two runs of the seeded day agree")

	# Saves still load, with the school's day kept.
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(a.save()) and copy.state_hash() == a.state_hash(), "school: a tower with a school survives save and load")
