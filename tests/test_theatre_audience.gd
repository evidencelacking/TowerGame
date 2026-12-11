extends RefCounted
## The theatre audience walks (#557): real people from outside who enter at the theatre's top floor, ride and queue like
## anyone, leave from its bottom floor when the show ends and are removed outside. Tickets and the shop boost are unchanged
## (test_theatre.gd). The audience is never part of the permanent population, runs are deterministic, and a save mid-show
## finds the audience again.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Theatre := preload("res://scripts/sim/theatre.gd")
const People := preload("res://scripts/sim/people.gd")
const Helper := preload("res://tests/test_theatre.gd")

const THEATRE_FLOOR := 3
const THEATRE_X := 150


## A tower with a theatre (floors 3-4) showing film 2, stairs reaching the top floor.
static func _theatre_tower(top: int = 4) -> TowerSim:
	var t: TowerSim = Helper._tower(top)
	Helper._put(t, "movie_theatre", THEATRE_FLOOR, THEATRE_X)
	Helper._choose(t, Helper._room(t, "movie_theatre"), 2)
	return t


## Steps until the clock reaches a minute of the day (at most two days of ticks).
static func _until(t: TowerSim, minute: int) -> void:
	var guard := 0
	while t.clock.minute_of_day() != minute and guard < 2 * Helper.DAY_TICKS:
		t.step()
		guard += 1


static func run(check: Callable) -> void:
	var seats := Theatre.audience(2, 0, 0)  # film 2 on a weekday at age 0 (day 0 is WD1)

	# Arrival floor and exit floor: a route to the theatre ends on its top floor, a route from it starts on its bottom floor.
	var r := _theatre_tower()
	var room := Helper._room(r, "movie_theatre")
	var entry: Array[int] = [1, r.floors.lobby_span()[0]]
	var inbound: Variant = r.trips._find_between(r.floors, r.rooms, r.grid, entry, People.NONE, room)
	var outbound: Variant = r.trips._find_between(r.floors, r.rooms, r.grid, entry, room, People.NONE)
	check.call(inbound != null and not (inbound as Array).is_empty() and int((inbound as Array)[-1]["to_floor"]) == THEATRE_FLOOR + 1, "audience: a route to the theatre ends on its top floor")
	check.call(outbound != null and not (outbound as Array).is_empty() and int((outbound as Array)[0]["floor"]) == THEATRE_FLOOR, "audience: a route out of the theatre starts on its bottom floor")

	# The walk: nobody before the lead, a full audience of real people from outside once it sets out, all inside for the show.
	var t := _theatre_tower()
	var tid := Helper._room(t, "movie_theatre")
	var base := t.people.count()
	_until(t, Theatre.SHOW_STARTS[0] - Theatre.LEAD_MINUTES - 1)
	check.call(t.theatre.audience_count() == 0 and t.people.count() == base, "audience: nobody is on the way before the lead")
	_until(t, Theatre.SHOW_STARTS[0] - Theatre.LEAD_MINUTES + 1)
	check.call(t.theatre.audience_count() == seats and t.people.count() == base + seats, "audience: one real person per seat sets out (%d of %d)" % [t.theatre.audience_count(), seats])
	var outside := 0
	for i in t.people.count():
		if t.theatre.is_audience(t.people.id_at(i)) and t.people.home_of(i) == tid and t.people.work_of(i) == People.NONE:
			outside += 1
	check.call(outside == seats, "audience: each is bound to the theatre and has no work")
	check.call(t.permanent_population() == base, "audience: never part of the permanent population")
	_until(t, Theatre.SHOW_STARTS[0] + 5)
	var seated := 0
	var tripped := 0
	for i in t.people.count():
		if t.theatre.is_audience(t.people.id_at(i)):
			if t.people.location_of(i) == tid:
				seated += 1
			if t.grades.tripped(t.people.id_at(i)):
				tripped += 1
	check.call(seated == seats, "audience: all of them reach the theatre by the show (%d of %d)" % [seated, seats])
	check.call(tripped == seats, "audience: they made real trips")
	check.call(t.theatre.outside_today == Theatre.outside_part(seats) and Helper._takings(t, tid) == Ledger.daily((Theatre.outside_part(seats) + t.theatre.tower_today) * Theatre.TICKET), "audience: tickets are sold as before")

	# The exit: when the show ends they set out for the street, then are removed once outside.
	_until(t, Theatre.SHOW_STARTS[0] + Theatre.SHOW_MINUTES + 2)
	var leaving := 0
	for i in t.people.count():
		if t.theatre.is_audience(t.people.id_at(i)) and t.people.goal_of(i) == People.DEST_AWAY:
			leaving += 1
	check.call(leaving > 0 or t.theatre.audience_count() == 0, "audience: they head out when the show ends")
	_until(t, Theatre.SHOW_STARTS[0] + Theatre.SHOW_MINUTES + 20)
	check.call(t.theatre.audience_count() == 0 and t.people.count() == base, "audience: all gone after the show (%d left)" % t.theatre.audience_count())
	check.call(t.grades.state_ints().size() == 1 + t.grades._order.size() and t.grades._order.size() <= base, "audience: the saved trip list does not keep them")

	# Real queues: with a lift, the audience of a theatre high up waits for cars like anyone.
	var high: TowerSim = Helper._tower(12)
	Helper._put(high, "movie_theatre", 10, THEATRE_X)
	Helper._choose(high, Helper._room(high, "movie_theatre"), 2)
	_until(high, Theatre.SHOW_STARTS[0] - Theatre.LEAD_MINUTES + 1)
	var rode := false
	var queued := false
	for k in 120:
		high.step()
		if high.rooms.queued_ids().size() > 0:
			queued = true
		for i in high.people.rider_indices():
			if high.theatre.is_audience(high.people.id_at(i)):
				rode = true
	check.call(rode, "audience: some ride the lift to a high theatre")
	check.call(queued, "audience: some wait in the lift queue")

	# Deterministic: two seeded runs agree mid-walk and a save taken mid-show carries on identically.
	var a := _theatre_tower()
	var b := _theatre_tower()
	_until(a, Theatre.SHOW_STARTS[0] + 20)
	_until(b, Theatre.SHOW_STARTS[0] + 20)
	check.call(a.state_hash() == b.state_hash() and a.theatre.audience_count() == b.theatre.audience_count(), "audience: two seeded runs agree mid-show")
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(a.save()) and copy.theatre.audience_count() == a.theatre.audience_count() and copy.permanent_population() == a.permanent_population(), "audience: a save mid-show finds the audience again")
	Helper._steps(a, 400)
	Helper._steps(copy, 400)
	check.call(copy.state_hash() == a.state_hash() and copy.theatre.audience_count() == a.theatre.audience_count(), "audience: the loaded tower goes on exactly like the original")

	# A theatre whose top floor no route reaches: the audience never gets in, gives up outside and is cleared after the show.
	var c: TowerSim = Helper._tower()
	Helper._put(c, "movie_theatre", THEATRE_FLOOR, THEATRE_X)
	Helper._choose(c, Helper._room(c, "movie_theatre"), 2)
	_until(c, Theatre.SHOW_STARTS[0] + 5)
	var inside := 0
	for i in c.people.count():
		if c.people.location_of(i) != People.NONE:
			inside += 1
	check.call(c.theatre.audience_count() > 0 and inside == 0, "audience: with no route to the top floor nobody gets in")
	_until(c, Theatre.SHOW_STARTS[0] + Theatre.SHOW_MINUTES + 20)
	check.call(c.theatre.audience_count() == 0 and c.people.count() == 0, "audience: the ones who never got in are cleared after the show")
