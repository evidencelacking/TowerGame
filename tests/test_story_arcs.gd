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
const PeopleScript := preload("res://scripts/sim/people.gd")
const Names := preload("res://scripts/sim/names.gd")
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
	for _k in SA.MAX_TEMPLATES:
		ints.append(SA.NO_DAY)  # no template started lately
	for a: Array in arcs:
		ints.append_array(a)
		for _k in SA.FIELDS - a.size():
			ints.append(0)  # the aux int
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


## A new person of the wanted age band: ids are predictable, so skip ids until the next one is of that band.
static func _person(t: TowerSim, band: int, home: int, work: int) -> int:
	for _n in 200:
		if Names.age_band(t.names.name_seed, t.people.next_id()) == band:
			break
		t.people.skip_id()
	var id: int = t.people.next_id()
	t.people.add_person(home, work, t.rng)
	return id


## A story ready to be stepped: [template, cast a, cast b, beat, phase, day, misses, since, held, aux].
static func _arc(template: int, a: int, b: int, beat: int, phase: int, since: int, held: int = 0, aux: int = 0, day: int = 0) -> Array:
	return [template, a, b, beat, phase, day, 0, since, held, aux]


static func run(check: Callable) -> void:
	# Templates: 3 to 5 steps, a cast of at most 3, a line for every step, asks of known kinds.
	check.call(SA.TEMPLATES.size() == 7 and SA.NO_REUSE_DAYS == 20 and SA.MAX_ARCS == 2 and SA.MAX_ASKS_OPEN == 1 and SA.STALL_DAYS == 10 and SA.MIN_STARS == 2 and SA.ARC_GAP_DAYS == 5, "templates: 7 templates and the ruled tunables")
	for tmpl: Dictionary in SA.TEMPLATES:
		var beats: Array = tmpl["beats"]
		var steps := beats.size() + 1
		check.call(steps >= 3 and steps <= 5 and (tmpl["lines"] as Array).size() == steps, "templates: %s has 3 to 5 steps and a line for each" % tmpl["title"])
		for beat: Array in beats:
			check.call(beat[0] != SA.ASK or SA.ASK_WANTS.has(beat[1]), "templates: %s asks for a known thing" % tmpl["title"])
			check.call(beat[0] == SA.ASK or tmpl["id"] <= SA.TEMPLATE_LAST_SEASON or (beat.size() > 2 and int(beat[2]) == 10), "templates: %s's wait has a give-up age of 10 days" % tmpl["title"])
		check.call(tmpl["id"] <= SA.TEMPLATE_LAST_SEASON or int(tmpl["bonus"]) == 0, "templates: %s pays mood only" % tmpl["title"])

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
	check.call(Migration.upgrade_step(71, old).get("story_arcs") == [0, 0, 0, 0, 0, SA.NO_DAY, 0], "migration: v71 -> v72 adds the stories at rest")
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

	_run_new_templates(check)


static func _run_new_templates(check: Callable) -> void:
	# Night owl: a worker who lives in a condo; the quiet is asked for the condo, then held for 3 days in a row.
	var owl := _tower(7, 6)
	var condo := _place(owl, "condo", 8, 300)
	var worker := _person(owl, Names.BAND_ADULT, condo, owl.people.work_of(0))
	owl.story_arcs.load_ints(_state(owl, [_arc(SA.TEMPLATE_NIGHT_OWL, worker, -1, 0, SA.PENDING, owl.tick)]))
	owl.story_arcs._step(owl, 0, 50, true)
	check.call(owl.story_arcs.arc_at(0)[3] == 1 and owl.story_arcs.arc_at(0)[4] == SA.WAITING, "night owl: a quiet condo already meets the ask, so the story goes on to hold it")
	owl.story_arcs._step(owl, 0, 51, true)
	owl.story_arcs._step(owl, 0, 52, true)
	check.call(owl.story_arcs.arc_at(0)[8] == 2, "night owl: two quiet days are counted")
	var noisy := _place(owl, "office", 8, 100)
	owl.story_arcs._step(owl, 0, 52, false)
	check.call(owl.story_arcs.arc_at(0)[8] == 0, "night owl: a noisy neighbour breaks the quiet and resets the count at once")
	check.call(noisy != 0, "night owl: the noisy fixture is placed")
	var owl2 := _tower(7, 6)
	var condo2 := _place(owl2, "condo", 8, 300)
	var worker2 := _person(owl2, Names.BAND_ADULT, condo2, owl2.people.work_of(0))
	var owl2_funds: int = owl2.ledger.balance
	owl2.story_arcs.load_ints(_state(owl2, [_arc(SA.TEMPLATE_NIGHT_OWL, worker2, -1, 1, SA.WAITING, owl2.tick)]))
	for d in 3:
		owl2.story_arcs._step(owl2, 0, 60 + d, true)
	check.call(owl2.story_arcs.open_count() == 0 and _count(owl2, Messages.STORY_STEP) == 1 and _count(owl2, Messages.STORY_ENDED) == 0, "night owl: three quiet days in a row reach the epilogue")
	check.call(owl2.people.mood_of(owl2.people.index_of(worker2)) > Mood.LOW_BELOW and owl2.ledger.balance == owl2_funds, "night owl: the reward is mood, no money")
	var owl_ask := _tower(7, 6)
	var home3 := _place(owl_ask, "condo", 4, 300)  # within 2 floors of the offices on floor 3
	var worker3 := _person(owl_ask, Names.BAND_ADULT, home3, owl_ask.people.work_of(0))
	owl_ask.story_arcs.load_ints(_state(owl_ask, [_arc(SA.TEMPLATE_NIGHT_OWL, worker3, -1, 0, SA.PENDING, owl_ask.tick)]))
	owl_ask.story_arcs._step(owl_ask, 0, 50, true)
	check.call(owl_ask.story_arcs.arc_at(0)[4] == SA.OPEN and owl_ask.story_arcs.arc_at(0)[5] == 50 + 8, "night owl: a noisy condo is asked about, with the template's own 8-day deadline")

	# A wait past its give-up age ends the story gently: its own line, no mood drop, and the slot is free.
	var late := _tower(7, 6)
	var home4 := _place(late, "condo", 8, 300)
	var worker4 := _person(late, Names.BAND_ADULT, home4, late.people.work_of(0))
	_place(late, "office", 8, 100)  # never quiet
	late.people.set_mood(late.people.index_of(worker4), 70)
	late.story_arcs.load_ints(_state(late, [_arc(SA.TEMPLATE_NIGHT_OWL, worker4, -1, 1, SA.WAITING, late.tick - 9 * DAY)]))
	late.story_arcs._step(late, 0, 80, true)
	check.call(late.story_arcs.open_count() == 1, "give-up: nine days is not yet the give-up age")
	late.story_arcs.load_ints(_state(late, [_arc(SA.TEMPLATE_NIGHT_OWL, worker4, -1, 1, SA.WAITING, late.tick - 10 * DAY)]))
	late.story_arcs._step(late, 0, 81, false)
	check.call(late.story_arcs.open_count() == 1, "give-up: a day start is needed")
	late.story_arcs._step(late, 0, 81, true)
	var last_msg: Array[int] = late.messages.entry(late.messages.count() - 1)
	check.call(late.story_arcs.open_count() == 0 and last_msg[1] == Messages.STORY_ENDED and SA.kind_of_pack(last_msg[2]) == SA.END_GENTLE and late.people.mood_of(late.people.index_of(worker4)) == 70, "give-up: ten days ends the story gently with no mood change")
	var gentle := SA.text(Messages.STORY_ENDED, last_msg[2], last_msg[3], 7)
	check.call(gentle.contains("learned to sleep through the noise") and not gentle.contains("{"), "give-up: the epilogue is the template's gentle line")
	late.names.name_seed = 7
	var shown: Dictionary = preload("res://scripts/view/story_feed.gd").ending_item(late, last_msg)
	check.call(not shown["sad"] and (shown["line"] as String).contains("learned to sleep"), "give-up: the Stories tab shows the gentle line, not as a sad ending")

	# Superintendent: a condo resident asks for a housekeeping room within 5 floors, then a quarter with no fire or threat.
	var sup := _tower(7, 6)
	var flat := _place(sup, "condo", 9, 300)
	var resident := _person(sup, Names.BAND_ADULT, flat, PeopleScript.NONE)
	sup.story_arcs.load_ints(_state(sup, [_arc(SA.TEMPLATE_SUPERINTENDENT, resident, -1, 0, SA.PENDING, sup.tick)]))
	sup.story_arcs._step(sup, 0, 50, true)
	check.call(sup.story_arcs.arc_at(0)[4] == SA.OPEN and sup.story_arcs.arc_at(0)[5] == 60, "superintendent: asks for a housekeeping room, with a 10-day deadline")
	_place(sup, "housekeeping", 3, 200)  # six floors below: too far
	check.call(not SA.satisfied(SA.HOUSEKEEPING, flat, sup), "superintendent: housekeeping 6 floors away does not meet the ask")
	_place(sup, "housekeeping", 5, 200)
	check.call(SA.satisfied(SA.HOUSEKEEPING, flat, sup), "superintendent: housekeeping within 5 floors meets the ask")
	sup.story_arcs._step(sup, 0, 51, false)
	check.call(sup.story_arcs.arc_at(0)[3] == 1 and sup.story_arcs.arc_at(0)[4] == SA.WAITING, "superintendent: then the story waits out a quarter")
	for d in 4:
		sup.story_arcs._step(sup, 0, 52 + d, true)
	check.call(sup.story_arcs.arc_at(0)[8] == 4, "superintendent: four calm days counted")
	sup.fire._ignite(sup.rooms.room_ids()[0], sup.grid, sup.messages, sup.tick)
	sup.story_arcs._step(sup, 0, 56, false)
	check.call(sup.story_arcs.open_count() == 1 and sup.story_arcs.arc_at(0)[8] == 0, "superintendent: a fire resets the count rather than ending the story")
	var sup_t := _tower(7, 6)
	var flat_t := _place(sup_t, "condo", 9, 300)
	var resident_t := _person(sup_t, Names.BAND_ADULT, flat_t, PeopleScript.NONE)
	sup_t.story_arcs.load_ints(_state(sup_t, [_arc(SA.TEMPLATE_SUPERINTENDENT, resident_t, -1, 1, SA.WAITING, sup_t.tick, 3)]))
	sup_t.threat.load_ints([0, 0, 0, 1, 0, 0, 0] as Array[int])
	check.call(sup_t.threat.is_active(), "superintendent: the threat fixture is active")
	sup_t.story_arcs._step(sup_t, 0, 70, true)
	check.call(sup_t.story_arcs.arc_at(0)[8] == 0, "superintendent: a threat resets the count too")
	sup_t.threat.load_ints([0, 0, 0, 0, 0, 0, 0] as Array[int])
	for d in 5:
		sup_t.story_arcs._step(sup_t, 0, 71 + d, true)
	check.call(sup_t.story_arcs.open_count() == 0 and _count(sup_t, Messages.STORY_STEP) == 1, "superintendent: five calm days (a quarter) reach the epilogue")

	# Commuter's complaint: an express stop within 5 floors that was not there when asked.
	var com := _tower(7, 6)
	var commuter: int = com.people.id_at(0)
	var desk: int = com.people.work_of(0)
	var kind_id: int = Catalogue.IDS.find("express_shaft")
	check.call(com.rooms.place_shaft(com.grid, com.floors, com.ledger, 0, kind_id, 1, 12, 150) == 0, "commuter: fixture express shaft one is placed")
	var near_before := SA._express_stops_near(desk, com)
	check.call(near_before >= 1, "commuter: an express stop already stands near the office")
	com.story_arcs.load_ints(_state(com, [_arc(SA.TEMPLATE_COMMUTER, commuter, -1, 0, SA.PENDING, com.tick)]))
	com.story_arcs._step(com, 0, 50, true)
	check.call(com.story_arcs.arc_at(0)[4] == SA.OPEN and com.story_arcs.arc_at(0)[9] == near_before and com.story_arcs.arc_at(0)[5] == 60, "commuter: the ask is raised even though a stop stands, with that stop as its baseline")
	check.call(not SA.satisfied(SA.EXPRESS_NEW, desk, com, near_before), "commuter: the stop that was there does not meet the ask")
	check.call(com.rooms.place_shaft(com.grid, com.floors, com.ledger, 0, kind_id, 1, 12, 200) == 0, "commuter: fixture express shaft two is placed")
	check.call(SA.satisfied(SA.EXPRESS_NEW, desk, com, near_before), "commuter: a new stop meets the ask")
	com.story_arcs._step(com, 0, 51, false)
	check.call(com.story_arcs.arc_at(0)[3] == 1 and com.story_arcs.arc_at(0)[9] == 0, "commuter: then it waits for grade A, the baseline cleared")
	var far := _tower(7, 6)
	var far_desk: int = far.people.work_of(0)
	check.call(SA.EXPRESS_NEW_FLOORS == 5 and far.rooms.place_shaft(far.grid, far.floors, far.ledger, 0, kind_id, 1, 12, 150) == 0 and SA.baseline(SA.EXPRESS_NEW, far_desk, far) == SA._express_stops_near(far_desk, far), "commuter: the ask's reach is 5 floors, tighter than the plain express request")

	# Old friends: two seniors in different condos; the wait is for one floor, then a cafe near them.
	var old := _tower(7, 6)
	var home_a := _place(old, "condo", 8, 300)
	var home_b := _place(old, "condo", 9, 300)
	var home_c := _place(old, "condo", 8, 340)
	var friend_a := _person(old, Names.BAND_SENIOR, home_a, PeopleScript.NONE)
	var friend_b := _person(old, Names.BAND_SENIOR, home_b, PeopleScript.NONE)
	old.story_arcs.load_ints(_state(old, [_arc(SA.TEMPLATE_OLD_FRIENDS, friend_a, friend_b, 0, SA.WAITING, old.tick)]))
	check.call(not SA._same_floor(old, [friend_a, friend_b] as Array[int]), "old friends: condos on different floors are not the same floor")
	old.story_arcs._step(old, 0, 50, true)
	check.call(old.story_arcs.arc_at(0)[3] == 0, "old friends: they keep waiting while on different floors")
	old.people.set_home(old.people.index_of(friend_b), home_c)
	check.call(SA._same_floor(old, [friend_a, friend_b] as Array[int]), "old friends: two homes on one floor are the same floor")
	old.story_arcs._step(old, 0, 51, false)
	check.call(old.story_arcs.arc_at(0)[3] == 1 and old.story_arcs.arc_at(0)[4] == SA.PENDING, "old friends: living on one floor moves the story to the cafe ask")
	old.story_arcs._step(old, 0, 52, true)
	_place(old, "cafe", 7, 100)
	old.story_arcs._step(old, 0, 53, false)
	check.call(old.story_arcs.open_count() == 0 and _count(old, Messages.STORY_STEP) == 2, "old friends: a cafe within 5 floors reaches the epilogue")
	var friends_late := _tower(7, 6)
	var fa := _place(friends_late, "condo", 8, 300)
	var fb := _place(friends_late, "condo", 9, 300)
	var fid_a := _person(friends_late, Names.BAND_SENIOR, fa, PeopleScript.NONE)
	var fid_b := _person(friends_late, Names.BAND_SENIOR, fb, PeopleScript.NONE)
	friends_late.story_arcs.load_ints(_state(friends_late, [_arc(SA.TEMPLATE_OLD_FRIENDS, fid_a, fid_b, 0, SA.WAITING, friends_late.tick - 10 * DAY)]))
	friends_late.story_arcs._step(friends_late, 0, 90, true)
	check.call(friends_late.story_arcs.open_count() == 0 and SA.kind_of_pack(friends_late.messages.entry(friends_late.messages.count() - 1)[2]) == SA.END_GENTLE, "old friends: no shared floor after 10 days is a gentle ending")

	# The cast cannot exist: the template is skipped and no rng draw is consumed, whoever is eligible.
	var nobody := _tower(7, 6)
	nobody.story_arcs.load_ints(_state(nobody))  # residents arrived "before" the 3 day-starts window: the cast pool is empty
	var empty_state := nobody.story_arcs.state_ints()
	empty_state[4] = 0
	nobody.story_arcs.load_ints(empty_state)
	var before_rng: int = nobody.story_arcs._rng.state
	for pool in [SA.POOL_OFFICE_WORKER, SA.POOL_CONDO_PAIR, SA.POOL_SENIOR_WORKER, SA.POOL_NIGHT_OWL, SA.POOL_RESIDENT, SA.POOL_SENIOR_PAIR]:
		check.call(nobody.story_arcs._pick_cast(nobody, pool, 12345).is_empty(), "cast: pool %d has no cast when nobody has been here long enough" % pool)
	check.call(nobody.story_arcs._rng.state == before_rng, "cast: picking a cast draws nothing")
	var blocked := _tower(7, 6)  # everyone eligible, every template used too recently
	var starved := _tower(7, 6)  # nobody eligible
	var s_ints := _state(starved)
	s_ints[4] = 0
	starved.story_arcs.load_ints(s_ints)
	var b_ints := _state(blocked)
	for k in SA.MAX_TEMPLATES:
		b_ints[7 + k] = 995
	blocked.story_arcs.load_ints(b_ints)
	blocked.stars = 5
	starved.stars = 5
	for n in 60:
		blocked.story_arcs._roll(blocked, 1000 + n * 0)
		starved.story_arcs._roll(starved, 1000 + n * 0)
	check.call(blocked.story_arcs.rolls == 61 and blocked.story_arcs._rng.state == starved.story_arcs._rng.state and blocked.story_arcs.open_count() == 0 and starved.story_arcs.open_count() == 0, "cast: skipped templates (no cast, or too recent) draw the same stream")

	# Star gating: a 2-star tower never starts the 3-star templates; a 3-star tower does.
	var started_low := {}
	var started_high := {}
	for stars in [2, 3]:
		var g := _tower(7, 6)
		var gcondo := _place(g, "condo", 8, 300)
		_person(g, Names.BAND_SENIOR, gcondo, PeopleScript.NONE)
		_person(g, Names.BAND_ADULT, gcondo, g.people.work_of(0))
		var gcondo2 := _place(g, "condo", 9, 300)
		_person(g, Names.BAND_SENIOR, gcondo2, PeopleScript.NONE)
		g.stars = stars
		for n in 600:
			g.story_arcs._open.clear()  # a fresh start each try, the stream running on
			g.story_arcs._last_start = SA.NO_DAY
			g.story_arcs._last_by.fill(SA.NO_DAY)
			g.story_arcs._ids = [0, 0, g.people.next_id()] as Array[int]
			g.story_arcs._roll(g, 1000 + n * 10)
			if g.story_arcs.open_count() > 0:
				(started_low if stars == 2 else started_high)[g.story_arcs.arc_at(0)[0]] = true
	check.call(started_low.size() > 0 and not started_low.has(SA.TEMPLATE_SUPERINTENDENT) and not started_low.has(SA.TEMPLATE_COMMUTER), "stars: a 2-star tower never starts a 3-star template (%s)" % str(started_low.keys()))
	check.call(started_high.has(SA.TEMPLATE_SUPERINTENDENT) and started_high.has(SA.TEMPLATE_COMMUTER), "stars: a 3-star tower starts them (%s)" % str(started_high.keys()))
	check.call(started_high.has(SA.TEMPLATE_NIGHT_OWL) or started_low.has(SA.TEMPLATE_NIGHT_OWL), "stars: the 2-star Night owl starts from a 2-star tower")

	# No template restarts within 20 days.
	var reuse := _tower(7, 6)
	reuse.stars = 5
	var r_ints := _state(reuse)
	for k in SA.MAX_TEMPLATES:
		r_ints[7 + k] = 1000
	reuse.story_arcs.load_ints(r_ints)
	for n in 300:
		reuse.story_arcs._roll(reuse, 1019)
	check.call(reuse.story_arcs.open_count() == 0, "no reuse: no template starts 19 days after its last start")
	var any := false
	for n in 300:
		reuse.story_arcs._roll(reuse, 1020 + n * 10)
		any = any or reuse.story_arcs.open_count() > 0
		if any:
			break
	var started_at: Array[int] = reuse.story_arcs.state_ints().slice(7, 7 + SA.MAX_TEMPLATES)
	check.call(any and started_at.max() >= 1020, "no reuse: 20 days later a template may start again")

	# Save and load: every template, mid-story with an ask baseline, round-trips the state and the hash.
	for tmpl: Dictionary in SA.TEMPLATES:
		var rt := _tower(7, 6)
		var pair: Array[int] = [rt.people.id_at(0), rt.people.id_at(1)]
		var arc := _arc(tmpl["id"], pair[0], pair[1] if int(tmpl["pool"]) == SA.POOL_SENIOR_PAIR else -1, 0, SA.OPEN, rt.tick, 0, 3, 100)
		rt.story_arcs.load_ints(_state(rt, [arc]))
		var copy := TowerSim.new(0)
		check.call(copy.load_state(rt.save()) and copy.story_arcs.state_ints() == rt.story_arcs.state_ints() and copy.state_hash() == rt.state_hash(), "save: a %s story round-trips" % tmpl["title"])
	var round_all := _tower(7, 6)
	var all_ints := _state(round_all, [_arc(SA.TEMPLATE_COMMUTER, round_all.people.id_at(0), -1, 1, SA.WAITING, round_all.tick, 2, 4)])
	for k in SA.MAX_TEMPLATES:
		all_ints[7 + k] = 100 + k  # the whole used-day table
	round_all.story_arcs.load_ints(all_ints)
	var restored := TowerSim.new(0)
	check.call(restored.load_state(round_all.save()) and restored.story_arcs.state_ints() == all_ints, "save: the per-template start days and the aux int round-trip")

	# Migration v75 -> v76: an old story record gains the start days and the aux int, once.
	var v75: Dictionary = {"version": 75, "story_arcs": [3, 99, 1, 2, 3, 40, 1, 1, 5, -1, 0, 2, 41, 0, 7, 2]}
	var v76: Dictionary = Migration.upgrade_step(75, v75)
	var up: Array = v76["story_arcs"]
	check.call(v76["version"] == 76 and up.size() == SA.HEADER + SA.FIELDS and up.slice(0, 7) == [3, 99, 1, 2, 3, 40, 1] and up[7] == 40 and up[SA.HEADER + 9] == 0 and up[SA.HEADER] == 1 and SA.valid_ints(up), "migration: v75 -> v76 widens the story record (%s)" % str(up))
	check.call(Migration.upgrade_step(75, v76.duplicate(true))["story_arcs"] == up, "migration: v75 -> v76 is idempotent")

	# A year of play: the year cap on money rewards holds, and story plus plain asks never pass MAX_OPEN.
	var long := _tower(11, 6)
	long.stars = 5
	var worst := 0
	var worst_paid := 0
	for _n in 3 * 20 * DAY:
		long.demands.load_ints([0, 4, -1, 15])
		long.step()
		worst = maxi(worst, long.tenant_requests.open_count() + long.story_arcs.ask_open_count())
		worst_paid = maxi(worst_paid, long.tenant_requests.state_ints()[6])
	check.call(long.story_arcs.rolls > 0 and worst <= TR.MAX_OPEN and worst_paid <= TR.YEAR_CAP, "run: story and plain asks stay within MAX_OPEN (%d) and the year cap holds (%d paid)" % [worst, worst_paid])

