extends RefCounted
## Demand messages (7.3, #168): none before the trigger, raised once, cleared once, re-raised
## when lost, only for rooms that can be built, block star 4, and survive save/load.

const Fixtures := preload("res://tests/fixtures.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Msg := preload("res://scripts/sim/messages.gd")
const DemandsScript := preload("res://scripts/sim/demands.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Log := preload("res://scripts/view/message_log.gd")

const ALL: Array[String] = ["office", "hotel_suite", "security", "medical", "recycling", "parking_space"]


static func _tower() -> TowerSim:
	var t := TowerSim.new(5, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 163)
	Fixtures.connect_floors(t, 3)
	return t


static func _add(t: TowerSim, kind: String, x: int) -> int:
	if Rooms.PLACEABLE.has(kind) and kind != "parking_space" and kind != "recycling":  # parking and recycling go underground, not on floor 3
		return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 3, x)
	# A kind the player cannot place yet: put it in directly, as a later issue's build will.
	var id := 900 + x
	t.floors.fill_span(3, x, x + int(Catalogue.field(kind, "width")) - 1)
	t.grid.place(id, 3, x, int(Catalogue.field(kind, "width")))
	t.rooms._kind_of[id] = Catalogue.IDS.find(kind)
	return 0


static func _count(t: TowerSim, code: int, id: int) -> int:
	var n := 0
	for i in t.messages.count():
		var e := t.messages.entry(i)
		if e[1] == code and e[2] == id:
			n += 1
	return n


static func run(check: Callable) -> void:
	var D := DemandsScript
	# Pure rules.
	var office := {"office": 1}
	check.call(D.compute(2, office, ALL) == 1 << (D.SECURITY - 1), "2 stars: only security is asked for")
	check.call(D.compute(1, office, ALL) == 0, "no demand before 2 stars")
	var three := D.compute(3, office, ALL)
	check.call(three == 31, "3 stars with an office: all five demands open")
	check.call(D.compute(3, {}, ALL) == (1 << (D.SECURITY - 1)) | (1 << (D.SUITE - 1)), "without offices the office-driven demands stay quiet")
	check.call(D.compute(3, {"office": 1, "security": 1, "hotel_suite": 2, "medical": 1, "recycling": 1, "parking_space": 2}, ALL) == 0, "each remedy clears its demand (parking: a space per suite, the peak)")
	check.call(D.compute(3, office, ["office", "hotel_suite"] as Array[String]) == 1 << (D.SUITE - 1), "only demands whose remedy is buildable open")

	# On a tower: raised once, cleared once, re-raised after loss.
	var t := _tower()
	t.stars = 3
	t.demands.load_ints([0, 4, -1, 15])  # all released: the stagger has its own tests below
	_add(t, "office", 100)
	var avail: Array[String] = ALL
	t.demands.update(t.rooms, t.stars, t.messages, 10, avail)
	t.demands.update(t.rooms, t.stars, t.messages, 11, avail)
	check.call(_count(t, Msg.DEMAND_RAISED, D.SECURITY) == 1 and _count(t, Msg.DEMAND_RAISED, D.MEDICAL) == 1, "each demand is logged once, not every check")
	check.call(not t.demands.all_met() and not t.star_facts()["demands_met"], "open demands: demands_met is false")
	var sec := _add(t, "security", 120)
	t.demands.update(t.rooms, t.stars, t.messages, 12, avail)
	check.call(not t.demands.is_open(D.SECURITY) and _count(t, Msg.DEMAND_CLEARED, D.SECURITY) == 1, "building security clears its demand, logged once")
	check.call(sec == 0, "fixture: security placed")
	var rec := _add(t, "recycling", 140)
	t.demands.update(t.rooms, t.stars, t.messages, 13, avail)
	check.call(not t.demands.is_open(D.RECYCLING), "recycling built: its demand is closed")
	t.tick = 20
	t.enqueue(TowerSim.Command.make(21, TowerSim.Command.BULLDOZE, [3, 140] as Array[int]))
	t.step()
	t.step()
	t.demands.update(t.rooms, t.stars, t.messages, 22, avail)
	check.call(t.demands.is_open(D.RECYCLING) and _count(t, Msg.DEMAND_RAISED, D.RECYCLING) == 2 and rec == 0, "losing recycling re-raises its demand")
	check.call(Log.describe(Msg.DEMAND_RAISED, D.SECURITY, 0) == "Your tower needs security", "raised message is worded")
	check.call(Log.describe(Msg.DEMAND_CLEARED, D.PARKING, 0) == "Your tower no longer needs parking", "cleared message is worded")

	# Star 4 blocked by any open demand, allowed with none.
	var facts := {"population": 5000, "suites": 2, "demands_met": false, "vip_good": true}
	check.call(not StarRules.meets(4, facts), "an open demand blocks star 4")
	facts["demands_met"] = true
	check.call(StarRules.meets(4, facts), "no open demand lets star 4 through")

	# Save and load keep the open set.
	var live := _tower()
	live.stars = 3
	live.demands.load_ints([0, 4, -1, 15])
	_add(live, "office", 100)
	live.promote_stars()
	check.call(live.demands.is_open(D.SUITE), "a live tower at 3 stars asks for suites (the buildable demand)")
	var copy := TowerSim.new(5)
	check.call(copy.load_state(live.save()) and copy.demands.state_ints() == live.demands.state_ints(), "the open demands save and load")
	check.call(not DemandsScript.valid_ints([1 << DemandsScript.IDS.size(), 4, -1, 15]) and DemandsScript.valid_ints([3, 4, -1, 15]) and not DemandsScript.valid_ints([3]) and not DemandsScript.valid_ints([3, 5, -1, 15]), "bad demand saves are refused")


	_stagger_tests(check)


## The staggered 3-star demands and their early warning (#558).
static func _stagger_tests(check: Callable) -> void:
	var D := DemandsScript
	var extra := func(day: int, pop: int) -> Dictionary: return {"day": day, "population": pop}
	check.call(D.STAGGER_ORDER == ([D.RECYCLING, D.MEDICAL, D.SUITE, D.PARKING] as Array[int]) and D.EARLY_PERCENT == 75, "stagger: the order is recycling, medical, suite, parking; the warning at 75 percent")
	var ALL_OPEN := 31
	# One per day, the first at once, in order; star 3 reached on day 5.
	var t := _tower()
	_add(t, "office", 100)
	t.stars = 3
	var avail: Array[String] = ALL
	var seen: Array = []
	for day in [5, 5, 6, 6, 7, 8, 9]:
		t.demands.update(t.rooms, 3, t.messages, 10 + day, avail, extra.call(day, 1000))
		var open: Array = []
		for id: int in D.STAGGER_ORDER:
			if t.demands.is_open(id):
				open.append(id)
		seen.append(open.size())
	check.call(seen == [1, 1, 2, 2, 3, 4, 4], "stagger: one demand per game day, the first at once (%s)" % str(seen))
	check.call(_count(t, Msg.DEMAND_RAISED, D.RECYCLING) == 1 and t.demands.is_open(D.SECURITY) and t.demands.is_open(D.PARKING), "stagger: each raised once, security is not staggered")
	# Order check on the log.
	var order: Array = []
	for i in t.messages.count():
		var e := t.messages.entry(i)
		if e[1] == Msg.DEMAND_RAISED and D.STAGGER_ORDER.has(e[2]):
			order.append(e[2])
	check.call(order == [D.RECYCLING, D.MEDICAL, D.SUITE, D.PARKING], "stagger: raised in the owner's order (%s)" % str(order))
	# A demand with its remedy in place uses no day.
	var skip := _tower()
	_add(skip, "office", 100)
	_add(skip, "recycling", 140)
	skip.demands.update(skip.rooms, 3, skip.messages, 10, avail, extra.call(5, 1000))
	check.call(skip.demands.is_open(D.MEDICAL) and not skip.demands.is_open(D.RECYCLING) and not skip.demands.is_open(D.SUITE), "stagger: recycling is built, so medical opens at once and suite waits a day")
	# Early warning: nothing under 2 stars or under 75 percent; once each, at 75 percent.
	var w := _tower()
	_add(w, "office", 100)
	w.demands.update(w.rooms, 1, w.messages, 10, avail, extra.call(1, 900))
	w.demands.update(w.rooms, 2, w.messages, 11, avail, extra.call(1, 749))
	check.call(w.demands.soon_ids().is_empty() and _count(w, Msg.DEMAND_COMING, D.MEDICAL) == 0, "stagger: no warning under 75 percent of 1000 or below 2 stars")
	w.demands.update(w.rooms, 2, w.messages, 12, avail, extra.call(1, 750))
	w.demands.update(w.rooms, 2, w.messages, 13, avail, extra.call(1, 800))
	var all_once := true
	for id: int in D.STAGGER_ORDER:
		all_once = all_once and _count(w, Msg.DEMAND_COMING, id) == 1
	check.call(all_once and w.demands.soon_ids() == D.STAGGER_ORDER and not w.demands.is_open(D.MEDICAL), "stagger: at 750 each coming demand is logged once and listed, none open")
	check.call(Log.describe(Msg.DEMAND_COMING, D.MEDICAL, 0) == "Coming soon: your tower will need medical care", "stagger: the warning is worded")
	# At 3 stars the unreleased ones stay listed; released ones leave the list.
	w.demands.update(w.rooms, 3, w.messages, 14, avail, extra.call(2, 1000))
	check.call(w.demands.soon_ids() == ([D.MEDICAL, D.SUITE, D.PARKING] as Array[int]) and _count(w, Msg.DEMAND_COMING, D.RECYCLING) == 1, "stagger: a released demand leaves the coming-soon list")
	# Star rules unchanged: 3-star gates and 4-star facts read the open set only.
	check.call(not w.demands.all_met(), "stagger: an open demand still blocks star 4")
	# Determinism and saving: two towers fed the same days agree, and the state round trips.
	var a := _tower()
	var b := _tower()
	_add(a, "office", 100)
	_add(b, "office", 100)
	for day in [3, 3, 4, 5, 6]:
		a.demands.update(a.rooms, 3, a.messages, day, avail, extra.call(day, 1200))
		b.demands.update(b.rooms, 3, b.messages, day, avail, extra.call(day, 1200))
	var copy := DemandsScript.new()
	copy.load_ints(a.demands.state_ints())
	check.call(a.demands.state_ints() == b.demands.state_ints() and copy.state_ints() == a.demands.state_ints() and ALL_OPEN == 31, "stagger: same inputs, same state; the state round trips")
	# An old one-int save loads as all released.
	var mig := Migration.upgrade_step(63, {"version": 63, "demands": [5]})
	check.call(mig["demands"] == [5, 4, -1, 15] and int(mig["version"]) == 64, "stagger: a v63 save is migrated with every demand released")
