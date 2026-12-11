extends RefCounted
## Tenant requests (#584): issuing and its gates (stars, open demands or cards, two open, one per tenant, two days resident),
## skipping an ask already met, meeting one before the deadline and in the grace day, missing one, the yearly payment cap, the bounded
## mood drop, the log lines, the save, and identical hashes on two seeded runs.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Bench := preload("res://tools/bench_tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const TR := preload("res://scripts/sim/tenant_requests.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Mood := preload("res://scripts/sim/mood.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Demands := preload("res://scripts/sim/demands.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")
const StarWindow := preload("res://scripts/view/star_window.gd")
const TestHotel := preload("res://tests/test_hotel.gd")

const DAY := Clock.DAY_TICKS


class StubEvents extends RefCounted:
	var open: int = 0

	func open_count() -> int:
		return open


## A small tower at 2 stars: 6 offices, each with a worker who arrived before the two-day mark.
static func _tower(seed_value: int = 7) -> TowerSim:
	var t := Bench.build(seed_value, 6, 1)
	t.stars = 2
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			t.people.add_person(-1, id, t.rng)
	return t


static func _offices(t: TowerSim) -> Array[int]:
	var out: Array[int] = []
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			out.append(id)
	return out


static func _place(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	var before := t.rooms.room_ids().size()
	var code: int = t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)
	assert(code == 0 and t.rooms.room_ids().size() == before + 1, "the %s places, refusal %d" % [kind, code])
	return t.rooms.room_ids()[-1]


## State with the residency mark set so every person counts, and the given open requests ([kind, person, room, raised, deadline]).
static func _state(t: TowerSim, requests: Array = [], paid_year: int = 0, paid: int = 0) -> Array[int]:
	var ints: Array[int] = [1, 12345, 0, t.people.next_id(), TR.NO_DAY, paid_year, paid, requests.size()]
	for r: Array in requests:
		ints.append_array(r)
	return ints


## Rolls on successive weekday days (each far from the last) until one request is raised or `tries` run out. Returns tries used or -1.
static func _raise(t: TowerSim, stars: int, events: Object, tries: int = 600) -> int:
	for n in tries:
		t.tenant_requests._roll(1000 + n * 10, stars, t.rooms, t.grid, t.hotel, t.people, t.demands, events, t.messages, t.tick)
		if t.tenant_requests.open_count() > 0:
			return n
	return -1


static func _count(t: TowerSim, code: int) -> int:
	var n := 0
	for i in t.messages.count():
		if t.messages.entry(i)[1] == code:
			n += 1
	return n


static func run(check: Callable) -> void:
	var events := StubEvents.new()

	# Issuing: at 2 stars with everything open, a food request is raised for an office worker, with a 3-day deadline.
	var t := _tower()
	t.tenant_requests.load_ints(_state(t))
	var tries := _raise(t, 2, events)
	check.call(tries >= 0, "issuing: a request is raised within a few hundred weekday rolls")
	var r: Array[int] = t.tenant_requests.request_at(0)
	check.call(r[0] == TR.FOOD and t.rooms.kind_of(r[2]) == "office" and r[4] - r[3] == TR.DEADLINE_DAYS and _count(t, Messages.TENANT_ASKED) == 1, "issuing: a food ask for an office, a 3-day deadline, one log entry")
	check.call(TR.ROLL_DEN == 8 and TR.MIN_GAP_DAYS == 2 and TR.MAX_OPEN == 2 and TR.GRACE_DAYS == 1 and TR.YEAR_CAP == 50000, "issuing: the tunables are as ruled (1 in 8, a gap of 2 days, 2 open, a grace day, $50,000 a year)")

	# Gates: none of these ever raises, in 600 rolls.
	var one_star := _tower()
	one_star.tenant_requests.load_ints(_state(one_star))
	check.call(_raise(one_star, 1, events) == -1, "gate: no request below 2 stars")
	var warned := _tower()
	warned.tenant_requests.load_ints(_state(warned))
	warned.demands.load_ints([1, 0, -1, 0])  # the security demand is open
	check.call(not warned.demands.all_met() and _raise(warned, 2, events) == -1, "gate: no request while a star demand is open")
	var carded := _tower()
	carded.tenant_requests.load_ints(_state(carded))
	var card_events := StubEvents.new()
	card_events.open = 1
	check.call(_raise(carded, 2, card_events) == -1, "gate: no request while an event card is open")
	var full := _tower()
	var offices := _offices(full)
	full.tenant_requests.load_ints(_state(full, [[TR.FOOD, 0, offices[0], 0, 9999], [TR.FOOD, 1, offices[1], 0, 9999]]))
	var before := full.tenant_requests.open_count()
	_raise(full, 2, events, 100)
	check.call(before == TR.MAX_OPEN and full.tenant_requests.open_count() == TR.MAX_OPEN, "gate: at most 2 open at once")
	var fresh := _tower()
	var state := _state(fresh)
	state[3] = 0  # nobody was here two days ago
	fresh.tenant_requests.load_ints(state)
	check.call(_raise(fresh, 2, events) == -1, "gate: only tenants resident 2 or more days")
	var gap := _tower()
	gap.tenant_requests.load_ints(_state(gap))
	gap.tenant_requests._last_raised = 1000
	gap.tenant_requests._roll(1001, 2, gap.rooms, gap.grid, gap.hotel, gap.people, gap.demands, events, gap.messages, gap.tick)
	check.call(gap.tenant_requests.rolls == 1 and gap.tenant_requests.open_count() == 0, "gate: no roll within the 2-day gap")

	# One request per tenant: with a single office worker open, the same one is never asked twice.
	var solo := _tower()
	var solo_office := _offices(solo)[0]
	solo.tenant_requests.load_ints(_state(solo, [[TR.FOOD, 0, solo_office, 0, 9999]]))
	var solo_pid: int = solo.people.id_at(solo.people.index_of(0))
	_raise(solo, 2, events, 200)
	for i in solo.tenant_requests.open_count():
		check.call(solo.tenant_requests.request_at(i)[1] != solo_pid or i == 0, "one per tenant: a second request is for someone else")

	# Already satisfied when raised: with a cafe near every office, no food ask is ever raised.
	var fed := _tower()
	fed.tenant_requests.load_ints(_state(fed))
	_place(fed, "cafe", 5, 300)
	check.call(TR.satisfied(TR.FOOD, _offices(fed)[0], fed.rooms, fed.grid, fed.hotel), "satisfied: a cafe within 5 floors meets a food ask")
	check.call(_raise(fed, 2, events) == -1, "satisfied: an ask already met when raised is skipped")

	# Meeting before the deadline: build the cafe on day 2 of 3, and the next period start pays $10,000.
	var m := _tower()
	var office := _offices(m)[0]
	m.tenant_requests.load_ints(_state(m, [[TR.FOOD, 0, office, 100, 103]]))
	var funds := m.ledger.balance
	m.tenant_requests._settle(m.rooms, m.grid, m.hotel, m.people, m.ledger, m.messages, m.tick, 1)
	check.call(m.tenant_requests.open_count() == 1 and m.ledger.balance == funds, "meeting: nothing happens while the ask is unmet")
	_place(m, "cafe", 5, 300)
	funds = m.ledger.balance
	m.tenant_requests._settle(m.rooms, m.grid, m.hotel, m.people, m.ledger, m.messages, m.tick, 1)
	check.call(m.tenant_requests.open_count() == 0 and m.ledger.balance == funds + TR.MONEY_REWARD and _count(m, Messages.TENANT_MET) == 1, "meeting: a met ask pays $10,000 and is logged once")

	# Grace: past the deadline day but not past the grace day, a request is not missed yet; one day later it is.
	var g := _tower()
	g.tenant_requests.load_ints(_state(g, [[TR.FOOD, 0, _offices(g)[0], 100, 103]]))
	g.tenant_requests._expire(104, g.rooms, g.grid, g.people, g.messages, g.tick)
	check.call(g.tenant_requests.open_count() == 1, "grace: still open on the day after the deadline")
	_place(g, "cafe", 5, 300)
	g.tenant_requests._settle(g.rooms, g.grid, g.hotel, g.people, g.ledger, g.messages, g.tick, 1)
	check.call(g.tenant_requests.open_count() == 0 and _count(g, Messages.TENANT_MET) == 1, "grace: met in the grace day still counts")

	# Missing: two days past the deadline the ask lapses, the requester's mood drops by half the reward and nothing is paid.
	var x := _tower()
	var xo := _offices(x)[0]
	x.tenant_requests.load_ints(_state(x, [[TR.FOOD, 0, xo, 100, 103]]))
	x.people.set_mood(x.people.index_of(0), 80)
	var xf := x.ledger.balance
	x.tenant_requests._expire(105, x.rooms, x.grid, x.people, x.messages, x.tick)
	check.call(x.tenant_requests.open_count() == 0 and x.people.mood_of(x.people.index_of(0)) == 80 - TR.MISS_MOOD and x.ledger.balance == xf and _count(x, Messages.TENANT_MISSED) == 1, "missing: half the reward as a mood drop, nothing paid, one log entry")
	x.tenant_requests.load_ints(_state(x, [[TR.FOOD, 0, xo, 100, 103]]))
	x.people.set_mood(x.people.index_of(0), Mood.LOW_BELOW + 2)
	x.tenant_requests._expire(105, x.rooms, x.grid, x.people, x.messages, x.tick)
	check.call(x.people.mood_of(x.people.index_of(0)) == Mood.LOW_BELOW, "missing: the drop stops at the leaving line")
	x.tenant_requests.load_ints(_state(x, [[TR.FOOD, 0, xo, 100, 103]]))
	x.people.set_mood(x.people.index_of(0), 10)
	x.tenant_requests._expire(105, x.rooms, x.grid, x.people, x.messages, x.tick)
	check.call(x.people.mood_of(x.people.index_of(0)) == 10 and TR.MISS_MOOD < Mood.LOW_BELOW, "missing: someone already low is not pushed lower, and the drop is small")

	# The cap: $50,000 of payments a year, then nothing more that year, and the cap resets in a new year.
	var c := _tower()
	_place(c, "cafe", 5, 300)
	var co := _offices(c)
	c.tenant_requests.load_ints(_state(c, [[TR.FOOD, 0, co[0], 100, 103]], 1, TR.YEAR_CAP - 4000))
	var cf := c.ledger.balance
	c.tenant_requests._settle(c.rooms, c.grid, c.hotel, c.people, c.ledger, c.messages, c.tick, 1)
	check.call(c.ledger.balance == cf + 4000, "cap: only what is left under $50,000 is paid")
	c.tenant_requests.load_ints(_state(c, [[TR.FOOD, 1, co[1], 100, 103]], 1, TR.YEAR_CAP))
	cf = c.ledger.balance
	c.tenant_requests._settle(c.rooms, c.grid, c.hotel, c.people, c.ledger, c.messages, c.tick, 1)
	check.call(c.ledger.balance == cf and c.tenant_requests.open_count() == 0, "cap: nothing once the year's cap is reached")
	c.tenant_requests.load_ints(_state(c, [[TR.FOOD, 2, co[2], 100, 103]], 1, TR.YEAR_CAP))
	cf = c.ledger.balance
	c.tenant_requests._settle(c.rooms, c.grid, c.hotel, c.people, c.ledger, c.messages, c.tick, 2)
	check.call(c.ledger.balance == cf + TR.MONEY_REWARD, "cap: a new year starts the count again")

	# Residents: a quiet ask is met when no office or noise source sits within 2 floors, and rewards +10 mood on the room's people.
	var q := TowerSim.new(5, 2000000000)
	q.stars = 2
	q.floors.build_lobby(q.ledger, 0, 1, 0, 399, 2)
	for f in range(3, 12):
		q.floors.fill_span(f, 0, 399)
	var condo := _place(q, "condo", 8, 0)
	var noisy := _place(q, "office", 9, 100)
	check.call(noisy > 0, "quiet: the noisy office is placed")
	var p := q.people.add_person(condo, -1, q.rng)
	q.people.set_mood(q.people.index_of(p), 60)
	check.call(not TR.satisfied(TR.QUIET, condo, q.rooms, q.grid, q.hotel), "quiet: an office one floor away is noise")
	var far := _place(q, "office", 11, 100)
	q.rooms.bulldoze(q.grid, q.floors, q.ledger, 0, 9, 100)
	check.call(TR.satisfied(TR.QUIET, condo, q.rooms, q.grid, q.hotel) and far > 0, "quiet: nothing within 2 floors meets it")
	q.tenant_requests.load_ints(_state(q, [[TR.QUIET, p, condo, 100, 103]]))
	q.tenant_requests._settle(q.rooms, q.grid, q.hotel, q.people, q.ledger, q.messages, q.tick, 1)
	check.call(q.people.mood_of(q.people.index_of(p)) == 70 and q.tenant_requests.open_count() == 0, "quiet: +10 mood on the room's people, no money")

	# A gone requester or room drops the request without a reward or a penalty.
	var gone := _tower()
	gone.tenant_requests.load_ints(_state(gone, [[TR.FOOD, 999, _offices(gone)[0], 100, 103]]))
	gone.tenant_requests._settle(gone.rooms, gone.grid, gone.hotel, gone.people, gone.ledger, gone.messages, gone.tick, 1)
	check.call(gone.tenant_requests.open_count() == 0 and _count(gone, Messages.TENANT_MET) == 0 and _count(gone, Messages.TENANT_MISSED) == 0, "gone: a request whose tenant has gone just ends")

	_express_checks(check, events)
	_parking_checks(check, events)
	_quiet_gate_checks(check, events)

	# Words: the log line and the demands panel name the tenant.
	var w := _tower()
	w.tenant_requests.load_ints(_state(w, [[TR.EXPRESS, 0, _offices(w)[0], Clock.DAYS_PER_QUARTER, Clock.DAYS_PER_QUARTER + 6]]))
	var who: String = w.names.name_of(0)
	var line := MessageLog.describe(Messages.TENANT_ASKED, TR.pack(TR.FOOD, 0), 4, w.names.name_seed)
	check.call(line.contains(who) and line.contains("floor 4") and line.contains("cafe"), "words: the log line names the tenant, the floor and the ask")
	check.call(MessageLog.describe(Messages.TENANT_MET, TR.pack(TR.FOOD, 0), 4 * 1000000 + 10000, w.names.name_seed).contains("$10000"), "words: a met line says what was paid")
	var panel := StarWindow.request_lines(w)
	check.call(panel.size() == 2 and panel[1].contains(who) and panel[1].contains("express"), "words: the demands panel lists the open request with the time left (%s)" % str(panel))

	# Save and load: the state round-trips, and a changed layout is refused.
	var s := _tower()
	s.tenant_requests.load_ints(_state(s, [[TR.QUIET, 0, _offices(s)[0], 100, 103]], 3, 20000))
	var saved: Array[int] = s.tenant_requests.state_ints()
	var back := _tower()
	back.tenant_requests.load_ints(saved)
	check.call(back.tenant_requests.state_ints() == saved and TR.valid_ints(saved) and not TR.valid_ints([1, 2]) and not TR.valid_ints(saved.slice(0, saved.size() - 1)), "save: the state round-trips and a short one is refused")
	var whole := _tower()
	whole.tenant_requests.load_ints(saved)
	var other := TowerSim.new(7, 2000000000)
	check.call(other.load_state(whole.save()) and other.tenant_requests.state_ints() == saved, "save: a whole tower keeps its requests through save and load")

	# Two seeded runs: a day-start step every day for a year, identical hashes and the same requests; some were raised.
	var a := _run_days(11)
	var b := _run_days(11)
	check.call(a[0] == b[0] and a[1] == b[1] and a[1] > 0, "determinism: two seeded runs hash alike and raised %d requests in a year" % a[1])


## A year of day starts: each day jumps to one tick before the day and steps once. Returns [state hash, requests asked].
static func _run_days(seed_value: int) -> Array[int]:
	var t := _tower(seed_value)
	for d in range(1, 41):
		t.clock.set_to_tick(d * DAY - 1)
		t.step()
	return [t.state_hash(), _count(t, Messages.TENANT_ASKED)]


## The kinds raised over `rounds` fresh rolls on a tower at `stars` (a dictionary of kind -> true), plus the gap between raise and deadline for EXPRESS.
static func _kinds_raised(t: TowerSim, stars: int, events: Object, rounds: int) -> Dictionary:
	var kinds: Dictionary = {}
	for _i: int in rounds:
		var state := _state(t)
		state[1] = 777 + _i * 7919  # a different stream each round
		t.tenant_requests.load_ints(state)
		if _raise(t, stars, events) >= 0:
			var r: Array[int] = t.tenant_requests.request_at(0)
			kinds[r[0]] = r[4] - r[3]
	return kinds


## The express request (#584): only from 3 stars, 6 days, met any time up to the grace day, missed after.
static func _express_checks(check: Callable, events: Object) -> void:
	var low := _tower()
	check.call(not _kinds_raised(low, 2, events, 10).has(TR.EXPRESS), "express: never raised below 3 stars")
	var high := _tower()
	var kinds := _kinds_raised(high, 3, events, 10)
	check.call(kinds.has(TR.EXPRESS) and kinds[TR.EXPRESS] == TR.EXPRESS_DEADLINE_DAYS and kinds.has(TR.FOOD) and kinds[TR.FOOD] == TR.DEADLINE_DAYS, "express: raised at 3 stars with 6 days, a food ask keeps 3")
	var office := _offices(high)[0]
	check.call(not TR.satisfied(TR.EXPRESS, office, high.rooms, high.grid, high.hotel), "express: unmet with no express shaft")
	var placed: int = high.rooms.place_shaft(high.grid, high.floors, high.ledger, 0, Catalogue.IDS.find("express_shaft"), 1, 12, 380)
	check.call(placed == 0 and TR.satisfied(TR.EXPRESS, office, high.rooms, high.grid, high.hotel), "express: an express stop within 10 floors meets it")
	var skipped := _tower()
	skipped.rooms.place_shaft(skipped.grid, skipped.floors, skipped.ledger, 0, Catalogue.IDS.find("express_shaft"), 1, 12, 380)
	check.call(not _kinds_raised(skipped, 3, events, 10).has(TR.EXPRESS), "express: skipped when a stop is already in reach")
	# Met before the deadline.
	var early := _tower()
	var eo := _offices(early)[0]
	early.tenant_requests.load_ints(_state(early, [[TR.EXPRESS, 0, eo, 100, 106]]))
	early.tenant_requests._expire(104, early.rooms, early.grid, early.people, early.messages, early.tick)
	check.call(early.tenant_requests.open_count() == 1, "express: still open on day 4 of 6")
	early.rooms.place_shaft(early.grid, early.floors, early.ledger, 0, Catalogue.IDS.find("express_shaft"), 1, 12, 380)
	var funds := early.ledger.balance
	early.tenant_requests._settle(early.rooms, early.grid, early.hotel, early.people, early.ledger, early.messages, early.tick, 1)
	check.call(early.tenant_requests.open_count() == 0 and early.ledger.balance == funds + TR.MONEY_REWARD and _count(early, Messages.TENANT_MET) == 1, "express: met before the deadline pays $10,000")
	# Met in the grace day (day 7), still open then, and missed after.
	var late := _tower()
	var lo := _offices(late)[0]
	late.tenant_requests.load_ints(_state(late, [[TR.EXPRESS, 0, lo, 100, 106]]))
	late.tenant_requests._expire(106, late.rooms, late.grid, late.people, late.messages, late.tick)
	late.tenant_requests._expire(107, late.rooms, late.grid, late.people, late.messages, late.tick)
	check.call(late.tenant_requests.open_count() == 1, "express: still open in the grace day (day 7)")
	late.rooms.place_shaft(late.grid, late.floors, late.ledger, 0, Catalogue.IDS.find("express_shaft"), 1, 12, 380)
	late.tenant_requests._settle(late.rooms, late.grid, late.hotel, late.people, late.ledger, late.messages, late.tick, 1)
	check.call(late.tenant_requests.open_count() == 0 and _count(late, Messages.TENANT_MET) == 1, "express: met in the grace day counts")
	var missed := _tower()
	var mo := _offices(missed)[0]
	missed.tenant_requests.load_ints(_state(missed, [[TR.EXPRESS, 0, mo, 100, 106]]))
	missed.people.set_mood(missed.people.index_of(0), 80)
	missed.tenant_requests._expire(107, missed.rooms, missed.grid, missed.people, missed.messages, missed.tick)
	check.call(missed.tenant_requests.open_count() == 1, "express: day 7 does not miss it yet")
	missed.tenant_requests._expire(108, missed.rooms, missed.grid, missed.people, missed.messages, missed.tick)
	check.call(missed.tenant_requests.open_count() == 0 and _count(missed, Messages.TENANT_MISSED) == 1 and missed.people.mood_of(missed.people.index_of(0)) == 80 - TR.MISS_MOOD, "express: missed after day 7 with the mood drop")


## The suite's parking request (#584): from 3 stars, met when a free space appears, skipped when one is free, missed after the deadline.
static func _parking_checks(check: Callable, events: Object) -> void:
	var suite_tower := func(parking: bool) -> TowerSim:
		var t: TowerSim = TestHotel._tower(1, "hotel_suite", true, parking)
		t.stars = 3
		var suite: int = TestHotel._room(t)
		t.people.add_person(suite, -1, t.rng)
		t.tenant_requests.load_ints(_state(t))
		return t
	var none: TowerSim = suite_tower.call(false)
	check.call(none.hotel.parking_free() == 0, "parking: the fixture suite has no free space")
	var low: TowerSim = suite_tower.call(false)
	low.stars = 2
	check.call(_raise(low, 2, events) == -1, "parking: never raised below 3 stars")
	var raised: TowerSim = suite_tower.call(false)
	check.call(_raise(raised, 3, events) >= 0 and raised.tenant_requests.request_at(0)[0] == TR.PARKING and raised.tenant_requests.request_at(0)[4] - raised.tenant_requests.request_at(0)[3] == TR.DEADLINE_DAYS, "parking: a suite asks for parking at 3 stars with 3 days")
	var free: TowerSim = suite_tower.call(true)
	check.call(free.hotel.parking_free() > 0 and _raise(free, 3, events) == -1, "parking: skipped when a space is already free")
	# Met when a space appears.
	var met: TowerSim = suite_tower.call(false)
	var suite: int = TestHotel._room(met)
	met.tenant_requests.load_ints(_state(met, [[TR.PARKING, 0, suite, 100, 103]]))
	met.people.set_mood(met.people.index_of(0), 60)
	met.tenant_requests._settle(met.rooms, met.grid, met.hotel, met.people, met.ledger, met.messages, met.tick, 1)
	check.call(met.tenant_requests.open_count() == 1, "parking: stays open while no space is free")
	met.rooms.place_room(met.grid, met.floors, met.ledger, 0, Catalogue.IDS.find("parking_ramp"), -1, 110)
	met.rooms.place_room(met.grid, met.floors, met.ledger, 0, Catalogue.IDS.find("parking_space"), -1, 114)
	var funds := met.ledger.balance
	met.tenant_requests._settle(met.rooms, met.grid, met.hotel, met.people, met.ledger, met.messages, met.tick, 1)
	check.call(met.tenant_requests.open_count() == 0 and met.people.mood_of(met.people.index_of(0)) == 70 and met.ledger.balance == funds and _count(met, Messages.TENANT_MET) == 1, "parking: a free space meets it with +10 mood and no money")
	# Missed after the deadline.
	var gone: TowerSim = suite_tower.call(false)
	var gs: int = TestHotel._room(gone)
	gone.tenant_requests.load_ints(_state(gone, [[TR.PARKING, 0, gs, 100, 103]]))
	gone.people.set_mood(gone.people.index_of(0), 80)
	gone.tenant_requests._expire(104, gone.rooms, gone.grid, gone.people, gone.messages, gone.tick)
	check.call(gone.tenant_requests.open_count() == 1, "parking: the grace day keeps it open")
	gone.tenant_requests._expire(105, gone.rooms, gone.grid, gone.people, gone.messages, gone.tick)
	check.call(gone.tenant_requests.open_count() == 0 and _count(gone, Messages.TENANT_MISSED) == 1 and gone.people.mood_of(gone.people.index_of(0)) == 80 - TR.MISS_MOOD, "parking: missed after the deadline with the mood drop")


## A tower with one resident of `home_kind` on floor 8 and a noisy office on floor 9, so a QUIET ask is unmet. The resident has been here two days.
static func _quiet_tower(home_kind: String) -> TowerSim:
	var q := TowerSim.new(5, 2000000000)
	q.stars = 3
	q.floors.build_lobby(q.ledger, 0, 1, 0, 399, 2)
	for f in range(3, 12):
		q.floors.fill_span(f, 0, 399)
	var home := _place(q, home_kind, 8, 0)
	_place(q, "office", 9, 100)
	q.people.add_person(home, -1, q.rng)
	q.tenant_requests.load_ints(_state(q))
	return q


## A coming-soon demand notice does not block a request, and assisted living never gets a QUIET request (#584 gameplay review).
static func _quiet_gate_checks(check: Callable, events: Object) -> void:
	var soon := _quiet_tower("condo")
	soon.demands._soon = 1 << (Demands.RECYCLING - 1)  # what update() sets before a staggered demand opens
	check.call(not soon.demands.soon_ids().is_empty() and soon.demands.all_met(), "coming soon: a notice is pending and no demand is open")
	check.call(_raise(soon, 3, events) >= 0 and soon.tenant_requests.request_at(0)[0] == TR.QUIET, "coming soon: a request still issues while a notice is pending")
	var assisted := _quiet_tower("assisted")
	check.call(_raise(assisted, 3, events) == -1 and assisted.tenant_requests.open_count() == 0, "assisted living: never gets a QUIET request, however loud the neighbour")
