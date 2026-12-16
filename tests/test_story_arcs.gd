extends RefCounted
## Tenant stories (#631): the templates' shape, issuing and its gates, progress through waits and asks, the pause on a missed ask and
## the sad end on a second miss, the caps (2 stories, 1 story ask, the shared request budget), a cast member leaving, no effect on
## stars or the evaluation, the log text, the save and the migration step, and identical runs on one seed.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Bench := preload("res://tools/bench_tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const SA := preload("res://scripts/sim/story_arcs.gd")
const TR := preload("res://scripts/sim/tenant_requests.gd")
const Life := preload("res://scripts/sim/life.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Mood := preload("res://scripts/sim/mood.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")

const DAY := Clock.DAY_TICKS


## A small tower at 2 stars: offices with a worker each, every worker old enough for a story.
static func _tower(seed_value: int = 7, offices: int = 6) -> TowerSim:
	var t := Bench.build(seed_value, offices, 1)
	t.stars = 2
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			t.people.add_person(-1, id, t.rng)
	return t


## Story state with every person old enough, and the given stories ([template, a, b, beat, phase, day, misses, since, held]).
static func _state(t: TowerSim, arcs: Array = []) -> Array[int]:
	var ints: Array[int] = [1, 12345, 0, 0, t.people.next_id(), SA.NO_DAY, arcs.size()]
	for a: Array in arcs:
		ints.append_array(a)
	return ints


static func _count(t: TowerSim, code: int) -> int:
	var n := 0
	for i in t.messages.count():
		if t.messages.entry(i)[1] == code:
			n += 1
	return n


static func _place(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	var code: int = t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)
	assert(code == 0, "the %s places, refusal %d" % [kind, code])
	return t.rooms.room_ids()[-1]


## Rolls on successive weekday days (each past the start gap) until a story opens or the tries run out. Returns tries used or -1.
static func _roll_until(t: TowerSim, tries: int = 400) -> int:
	for n in tries:
		t.story_arcs._roll(t, 1000 + n * 10)
		if t.story_arcs.open_count() > 0:
			return n
	return -1


static func run(check: Callable) -> void:
	# Templates: 3 to 5 steps, a cast of at most 3, a line for every step, asks of known kinds.
	check.call(SA.TEMPLATES.size() == 3 and SA.MAX_ARCS == 2 and SA.MAX_ASKS_OPEN == 1 and SA.STALL_DAYS == 10 and SA.MIN_STARS == 2 and SA.ARC_GAP_DAYS == 5, "templates: 3 starters and the ruled tunables")
	for tmpl: Dictionary in SA.TEMPLATES:
		var beats: Array = tmpl["beats"]
		var steps := beats.size() + 1
		check.call(steps >= 3 and steps <= 5 and (tmpl["lines"] as Array).size() == steps, "templates: %s has 3 to 5 steps and a line for each" % tmpl["title"])
		for beat: Array in beats:
			check.call(beat[0] != SA.ASK or SA.ASK_WANTS.has(beat[1]), "templates: %s asks for a known thing" % tmpl["title"])

	# Issuing: at 2 stars with everything open, a story starts, with a start message and its cast resident long enough.
	var t := _tower()
	t.story_arcs.load_ints(_state(t))
	check.call(_roll_until(t) >= 0, "issuing: a story starts within a few hundred weekday rolls")
	var view: Dictionary = t.story_arcs.story_view(0)
	check.call(view["step"] == 0 and (view["cast"] as Array).size() >= 1 and t.story_arcs.is_cast(view["cast"][0]) and _count(t, Messages.STORY_STEP) == 1, "issuing: step 0, a cast, one log line")
	check.call(t.story_arcs.stories_of(view["cast"][0]).size() == 1, "issuing: the cast's story is found by person")

	# Gates.
	var one_star := _tower()
	one_star.stars = 1
	one_star.story_arcs.load_ints(_state(one_star))
	check.call(_roll_until(one_star, 200) == -1, "gate: no story below 2 stars")
	var warned := _tower()
	warned.story_arcs.load_ints(_state(warned))
	warned.demands.load_ints([1, 0, -1, 0])
	check.call(not warned.demands.all_met() and _roll_until(warned, 200) == -1, "gate: no story while a star demand is open")
	var young := _tower()
	var state := _state(young)
	state[4] = 0  # nobody was here three day starts ago
	young.story_arcs.load_ints(state)
	check.call(_roll_until(young, 200) == -1, "gate: only tenants resident 3 or more days")
	var gap := _tower()
	gap.story_arcs.load_ints(_state(gap))
	gap.story_arcs._last_start = 1000
	gap.story_arcs._roll(gap, 1003)
	check.call(gap.story_arcs.rolls == 1 and gap.story_arcs.open_count() == 0, "gate: no roll within the 5-day gap")

	# The cap of 2 stories.
	var full := _tower()
	var ids: Array[int] = [full.people.id_at(0), full.people.id_at(1)]
	full.story_arcs.load_ints(_state(full, [[SA.TEMPLATE_LAST_SEASON, ids[0], -1, 1, SA.WAITING, 0, 0, 0, 0], [SA.TEMPLATE_RISING, ids[1], -1, 0, SA.WAITING, 0, 0, 0, 0]]))
	_roll_until(full, 100)
	check.call(full.story_arcs.open_count() == SA.MAX_ARCS, "caps: at most 2 stories open at once")

	# Progress, Last season: an ask for food is raised, met by a cafe, then a wait for retirement ends in the epilogue.
	var last := _tower()
	var senior: int = last.people.id_at(0)
	var office: int = last.people.work_of(0)
	last.story_arcs.load_ints(_state(last, [[SA.TEMPLATE_LAST_SEASON, senior, -1, 0, SA.PENDING, 0, 0, last.tick, 0]]))
	last.story_arcs._step(last, 0, 50, true)
	check.call(last.story_arcs.arc_at(0)[4] == SA.OPEN and last.story_arcs.arc_at(0)[5] == 50 + SA.ASK_DEADLINE_DAYS and _count(last, Messages.STORY_ASKED) == 1, "progress: the food ask is raised with its deadline")
	_place(last, "cafe", 5, 300)
	last.story_arcs._step(last, 0, 51, false)
	check.call(last.story_arcs.arc_at(0)[3] == 1 and last.story_arcs.arc_at(0)[4] == SA.WAITING and last.story_arcs.ask_open_count() == 0, "progress: a cafe meets the ask and the story waits for retirement")
	last.life._record(last.tick, Life.RETIREMENT, senior, -1, office)
	last.people.remove_person(last.people.index_of(senior))
	last.story_arcs._step(last, 0, 52, false)
	check.call(last.story_arcs.open_count() == 0 and _count(last, Messages.STORY_STEP) == 2 and _count(last, Messages.STORY_ENDED) == 0, "progress: a retirement ends the story at its epilogue, not as a loss of the cast")

	# Progress, Rising firm: 5 days at grade A, then the expand ask, met by a second office with a worker; the bonus pays under the cap.
	var rise := _tower(7, 1)
	var boss: int = rise.people.id_at(0)
	var firm: int = rise.people.work_of(0)
	rise.story_arcs.load_ints(_state(rise, [[SA.TEMPLATE_RISING, boss, -1, 0, SA.WAITING, 0, 0, rise.tick, 0]]))
	rise.grades._tripped[boss] = true  # a traveller with no stress: the office grades A
	check.call(rise.grades.grade(rise.rooms, rise.people, firm) == rise.grades.GRADE_A, "progress: the fixture office is grade A")
	for d in 4:
		rise.story_arcs._step(rise, 0, 60 + d, true)
	check.call(rise.story_arcs.arc_at(0)[3] == 0 and rise.story_arcs.arc_at(0)[8] == 4, "progress: four days at grade A is not enough")
	rise.story_arcs._step(rise, 0, 64, false)
	check.call(rise.story_arcs.arc_at(0)[8] == 4, "progress: held days count only at a day start")
	rise.story_arcs._step(rise, 0, 64, true)
	check.call(rise.story_arcs.arc_at(0)[3] == 1 and rise.story_arcs.arc_at(0)[4] == SA.PENDING, "progress: five days at grade A moves on to the ask")
	check.call(not SA.satisfied(SA.EXPAND, firm, rise), "progress: a lone office has no neighbour yet")
	rise.story_arcs._step(rise, 0, 65, true)
	check.call(rise.story_arcs.arc_at(0)[4] == SA.OPEN, "progress: the expand ask is raised")
	var neighbour := _place(rise, "office", 3, 300)
	rise.people.add_person(-1, neighbour, rise.rng)
	check.call(SA.satisfied(SA.EXPAND, firm, rise), "progress: a rented office on the same floor meets the expand ask")
	var funds_before: int = rise.ledger.balance
	var mood_before: int = rise.people.mood_of(0)
	rise.story_arcs._step(rise, 0, 66, false)
	check.call(rise.story_arcs.open_count() == 0 and rise.ledger.balance - funds_before == 20000 and rise.people.mood_of(0) >= mood_before, "progress: the epilogue pays the $20,000 bonus and does not lower mood")

	# Newlyweds: waits follow the life log, in order, and only events that involve the cast.
	var wed := _tower()
	var pa: int = wed.people.id_at(0)
	var pb: int = wed.people.id_at(1)
	var pc: int = wed.people.id_at(2)
	wed.story_arcs.load_ints(_state(wed, [[SA.TEMPLATE_NEWLYWEDS, pa, pb, 0, SA.WAITING, 0, 0, wed.tick, 0]]))
	wed.life._record(wed.tick, Life.COUPLE, pc, pc + 1, -1)
	wed.story_arcs._step(wed, 0, 70, true)
	check.call(wed.story_arcs.arc_at(0)[3] == 0, "progress: a couple of strangers does not move the story")
	wed.life._record(wed.tick, Life.COUPLE, pa, pb, -1)
	wed.story_arcs._step(wed, 0, 70, true)
	check.call(wed.story_arcs.arc_at(0)[3] == 1, "progress: the cast becoming a couple moves it on")
	wed.life._record(wed.tick, Life.MOVE_IN, pa, pb, -1)
	wed.story_arcs._step(wed, 0, 71, true)
	check.call(wed.story_arcs.arc_at(0)[3] == 2 and wed.story_arcs.arc_at(0)[4] == SA.PENDING, "progress: the move-in moves it on to the quiet ask")

	# A miss pauses the story; a second ends it with a sad line and a bounded mood drop.
	var miss := _tower()
	var who: int = miss.people.id_at(0)
	miss.people.set_mood(0, 80)
	miss.story_arcs.load_ints(_state(miss, [[SA.TEMPLATE_LAST_SEASON, who, -1, 0, SA.OPEN, 100, 0, miss.tick, 0]]))
	miss.story_arcs._step(miss, 0, 101, true)
	check.call(miss.story_arcs.arc_at(0)[4] == SA.OPEN, "miss: the grace day still counts")
	miss.story_arcs._step(miss, 0, 102, true)
	var after: Array[int] = miss.story_arcs.arc_at(0)
	check.call(miss.story_arcs.open_count() == 1 and after[4] == SA.STALLED and after[5] == 102 + SA.STALL_DAYS and after[6] == 1 and _count(miss, Messages.STORY_STALLED) == 1, "miss: the first miss stalls the story for 10 days")
	miss.story_arcs._step(miss, 0, 105, true)
	check.call(miss.story_arcs.arc_at(0)[4] == SA.STALLED, "miss: it stays stalled until the pause is over")
	miss.story_arcs._step(miss, 0, 112, true)
	check.call(miss.story_arcs.arc_at(0)[4] == SA.PENDING, "miss: after the pause it is asked again")
	miss.story_arcs._step(miss, 0, 112, true)
	check.call(miss.story_arcs.arc_at(0)[4] == SA.OPEN and miss.story_arcs.arc_at(0)[5] == 112 + SA.ASK_DEADLINE_DAYS, "miss: the ask comes back with a new deadline")
	check.call(miss.people.mood_of(0) == 80, "miss: a stall alone leaves mood alone")
	miss.story_arcs._step(miss, 0, 120, true)
	check.call(miss.story_arcs.open_count() == 0 and _count(miss, Messages.STORY_ENDED) == 1 and miss.people.mood_of(0) == 80 - SA.MISS_MOOD, "miss: a second miss ends the story and drops mood by 5")
	var low := _tower()
	low.people.set_mood(0, Mood.LOW_BELOW)
	low.story_arcs.load_ints(_state(low, [[SA.TEMPLATE_LAST_SEASON, low.people.id_at(0), -1, 0, SA.OPEN, 100, 1, low.tick, 0]]))
	low.story_arcs._step(low, 0, 120, true)
	check.call(low.people.mood_of(0) == Mood.LOW_BELOW, "miss: the mood drop never goes below the leaving line")

	# The ask cap: two stories both ready to ask, only one ask opens; and story asks take room from tenant requests.
	var asks := _tower()
	asks.story_arcs.load_ints(_state(asks, [[SA.TEMPLATE_LAST_SEASON, asks.people.id_at(0), -1, 0, SA.PENDING, 0, 0, 0, 0], [SA.TEMPLATE_RISING, asks.people.id_at(1), -1, 1, SA.PENDING, 0, 0, 0, 0]]))
	asks.story_arcs._step(asks, 0, 50, true)
	asks.story_arcs._step(asks, 1, 50, true)
	check.call(asks.story_arcs.ask_open_count() == 1 and asks.story_arcs.arc_at(1)[4] == SA.PENDING, "caps: at most 1 story ask is open at a time")
	var shared := _tower()
	shared.tenant_requests.load_ints([1, 12345, 0, shared.people.next_id(), TR.NO_DAY, 0, 0, 0] as Array[int])
	shared.tenant_requests.extra_open = TR.MAX_OPEN
	for n in 300:
		shared.tenant_requests._roll(1000 + n * 10, 2, shared.rooms, shared.grid, shared.hotel, shared.people, shared.demands, shared.events, shared.messages, shared.tick)
	check.call(shared.tenant_requests.open_count() == 0, "caps: story asks count towards the tenant request limit")
	var tight := _tower()
	tight.tenant_requests.load_ints([1, 12345, 0, 0, TR.NO_DAY, 0, 0, 2, TR.FOOD, 0, tight.rooms.room_ids()[0], 0, 9999, TR.FOOD, 1, tight.rooms.room_ids()[1], 0, 9999] as Array[int])
	tight.story_arcs.load_ints(_state(tight, [[SA.TEMPLATE_LAST_SEASON, tight.people.id_at(0), -1, 0, SA.PENDING, 0, 0, 0, 0]]))
	tight.story_arcs._step(tight, 0, 50, true)
	check.call(tight.story_arcs.arc_at(0)[4] == SA.PENDING, "caps: a story ask waits while tenant requests fill the limit")

	# A cast member who is gone ends the story cleanly.
	var gone := _tower()
	var gid: int = gone.people.id_at(0)
	gone.story_arcs.load_ints(_state(gone, [[SA.TEMPLATE_LAST_SEASON, gid, -1, 0, SA.OPEN, 100, 0, 0, 0]]))
	gone.people.remove_person(0)
	gone.story_arcs._step(gone, 0, 101, true)
	check.call(gone.story_arcs.open_count() == 0 and _count(gone, Messages.STORY_ENDED) == 1 and gone.messages.entry(gone.messages.count() - 1)[2] % 8 == 0, "gone: the cast leaving ends the story with the plain epilogue")

	# No effect on stars or the evaluation.
	var calm := _tower()
	calm.story_arcs.load_ints(_state(calm, [[SA.TEMPLATE_LAST_SEASON, calm.people.id_at(0), -1, 0, SA.PENDING, 0, 0, 0, 0]]))
	var stars_before := calm.stars
	var eval_before: Array[int] = calm.evaluation.state_ints()
	calm.story_arcs._step(calm, 0, 50, true)
	_place(calm, "cafe", 5, 300)
	calm.story_arcs._step(calm, 0, 51, true)
	calm.story_arcs._step(calm, 0, 150, true)
	check.call(calm.stars == stars_before and calm.evaluation.state_ints() == eval_before, "no effect: stories leave stars and the evaluation untouched")

	# Log text: our own words, names filled in, nothing left in braces.
	var texts_ok := true
	for tmpl: Dictionary in SA.TEMPLATES:
		for step in (tmpl["lines"] as Array).size():
			for code in [Messages.STORY_STEP, Messages.STORY_ASKED, Messages.STORY_STALLED, Messages.STORY_ENDED]:
				var line := SA.text(code, SA.pack(tmpl["id"], step, 2 if code == Messages.STORY_ASKED else 0), SA.pack_cast([5, 9] as Array[int]), 7)
				texts_ok = texts_ok and line != "" and not line.contains("{") and line.begins_with(tmpl["title"])
	check.call(texts_ok, "text: every story line is worded with the names filled in")
	check.call(SA.cast_of_pack(SA.pack_cast([5, 9] as Array[int])).size() == 2 and SA.cast_of_pack(SA.pack_cast([5, 9] as Array[int]))[1] == 9 and SA.cast_of_pack(SA.pack_cast([5] as Array[int])).size() == 1, "text: the cast packs and unpacks")

	# Save and load: a save mid-story loads and goes on to the same hash, and the state round-trips.
	var a := _tower()
	a.story_arcs.load_ints(_state(a, [[SA.TEMPLATE_LAST_SEASON, a.people.id_at(0), -1, 0, SA.OPEN, 100, 1, a.tick, 0]]))
	for _n in DAY:
		a.step()
	var saved := a.save()
	var b := TowerSim.new(0)
	check.call(b.load_state(saved) and b.story_arcs.state_ints() == a.story_arcs.state_ints() and b.state_hash() == a.state_hash(), "save: a mid-story save loads to the same state and hash")
	for _n in DAY:
		a.step()
		b.step()
	check.call(a.state_hash() == b.state_hash() and a.story_arcs.state_ints() == b.story_arcs.state_ints(), "save: both go on to the same hash a day later")
	var bad: Dictionary = saved.duplicate(true)
	bad["story_arcs"] = [0, 0, 0, 0, 0, 0, 1]
	check.call(not TowerSim.new(0).load_state(bad), "save: a malformed story record is refused")
	check.call(SA.valid_ints(SA.rest_ints()) and not SA.valid_ints([1, 2]), "save: the rest state is valid")

	# Migration: the step adds the record at rest and keeps one that is already there.
	var old: Dictionary = {"version": 71}
	check.call(Migration.upgrade_step(71, old).get("story_arcs") == SA.rest_ints(), "migration: v71 -> v72 adds the stories at rest")
	var kept: Dictionary = {"version": 71, "story_arcs": [3, 4, 5, 6, 7, 8, 0]}
	check.call(Migration.upgrade_step(71, kept).get("story_arcs") == [3, 4, 5, 6, 7, 8, 0], "migration: v71 -> v72 is idempotent")

	# Determinism: two runs on one seed roll the same stories and hash the same; a different seed differs in its stream.
	var h1 := _tower(11)
	var h2 := _tower(11)
	for _n in 5 * DAY:
		h1.demands.load_ints([0, 4, -1, 15])  # no star demand open when the story rolls, so the gate is open
		h2.demands.load_ints([0, 4, -1, 15])
		h1.step()
		h2.step()
	check.call(h1.state_hash() == h2.state_hash() and h1.story_arcs.state_ints() == h2.story_arcs.state_ints(), "determinism: the same seed gives the same hash and stories")
	check.call(h1.story_arcs.rolls > 0, "determinism: the story stream was rolled in the run (stars %d, met %s, cards %d, clock day %d)" % [h1.stars, str(h1.demands.all_met()), h1.events.open_count(), TR.day_of(h1.clock)])
	var s1 := TowerSim.new(1)
	var s2 := TowerSim.new(2)
	check.call(s1.story_arcs._rng.state != s2.story_arcs._rng.state and s1.story_arcs._rng.state != s1.tenant_requests._rng.state, "determinism: the stream is seeded from the tower and salted apart from the requests")
