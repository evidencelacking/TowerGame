class_name StoryArcs
extends RefCounted
## Tenant stories (#631): a few named tenants carry a short story over game weeks. Our own design on the owner's gameplay review;
## every number below is a tunable constant, integers only, one seeded stream of its own so no other stream shifts.
##
## A story is a template (const data, our own text) of 2 to 4 beats with a cast of 1 or 2 people; the epilogue is the last step, so a
## story has 3 to 5 steps. A beat is a [type, param, limit, fact] array. A WAIT is for a sim fact that already exists: a life event in
## LifeEvents' log, a room held at grade A for some days, a fact held for some days (HELD: quiet, or no fire or threat), or the two
## cast living on one floor. An ASK reuses the tenant request kinds (FOOD, QUIET) plus story-only kinds (EXPAND: an office wants a
## second office on its floor; HOUSEKEEPING: a housekeeping room near home; EXPRESS_NEW: an express stop near the office that was not
## there when asked). The limit is an ask's deadline in days (ASK_DEADLINE_DAYS if absent) or a wait's give-up age in days (a wait
## without one never times out); a wait past its give-up age ends the story gently, with no mood change. A cast member who is gone
## ends the story cleanly. A template's "where" says whether a beat reads the cast's work room (the default) or their home.
##
## Starting: rolled at a weekday start; needs MIN_STARS (and the template's own "stars"), no star demand, event card, fire, threat or
## VIP live; at most MAX_ARCS open; at least ARC_GAP_DAYS since the last start; a cast drawn from people resident for three day
## starts. A template whose cast cannot exist, or that started less than NO_REUSE_DAYS ago, is skipped (the draws are made first, so
## the stream never depends on who is eligible), and only one story per template is open.
##
## Asks: at most one story ask is open at a time, and story asks count towards TenantRequests.MAX_OPEN (it reads extra_open). A missed
## ask (past its deadline and the grace day) stalls the story for STALL_DAYS and is asked again; a second miss ends it with a sad
## epilogue and a mood drop on the cast, never below Mood.LOW_BELOW. A finished story gives the cast a mood lift, and for a template
## with a bonus a windfall under TenantRequests' YEAR_CAP (only the first three templates pay). Stories never touch stars or the
## evaluation.
##
## Saved ints: rolls, rng state, next person id at the last three day starts (newest first), day of the last start, story count, the
## day each template last started (MAX_TEMPLATES ints), then per story: template, cast a, cast b (-1 for none), beat, phase, day,
## misses, since tick, held days, aux (an ask's baseline count).

const Rng := preload("res://scripts/sim/sim_rng.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const NamesScript := preload("res://scripts/sim/names.gd")
const LifeScript := preload("res://scripts/sim/life.gd")
const GradesScript := preload("res://scripts/sim/grades.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const TR := preload("res://scripts/sim/tenant_requests.gd")

const SEED_SALT := 0x53544F52  ## "STOR".
const MIN_STARS := 2
const NO_REUSE_DAYS := 20  ## A template does not start again within a year.
const MAX_TEMPLATES := 12
const DAY_TICKS := ClockScript.DAY_TICKS
const HOUSEKEEPING_FLOORS := 5
const EXPRESS_NEW_FLOORS := 5
const MAX_ARCS := 2
const ARC_GAP_DAYS := 5
const ROLL_DEN := 3  ## A story is rolled with a 1 in this chance at each weekday start.
const STALL_DAYS := 10
const ASK_DEADLINE_DAYS := 6
const GRACE_DAYS := 1
const MOOD_REWARD := 10
const MISS_MOOD := 5
const NO_DAY := -1000
const MAX_ASKS_OPEN := 1

## Beat types.
const WAIT_EVENT := 0  ## param: a LifeEvents kind that involves the cast.
const WAIT_GRADE := 1  ## param: days the cast's room is held at grade A.
const ASK := 2  ## param: a TenantRequests kind, or a story-only kind below.
const WAIT_HELD := 3  ## param: days the fact (the beat's 4th entry: TR.QUIET or CALM) holds in a row; a break resets the count.
const WAIT_SAME_FLOOR := 4  ## The two cast live in different homes on one floor.
const EXPAND := 5  ## An ask only stories make: a second office on the same floor with a worker in it.
const HOUSEKEEPING := 6  ## Story-only ask: a housekeeping room within HOUSEKEEPING_FLOORS floors of their home.
const EXPRESS_NEW := 7  ## Story-only ask: an express stop within EXPRESS_NEW_FLOORS floors of their office that was not there when asked.
const CALM := 8  ## A held fact (not an ask): no fire burning and no threat.

## How a story can end early: the cast is gone, a second missed ask, or a wait past its give-up age.
const END_GONE := 0
const END_SAD := 1
const END_GENTLE := 2

## Where a template's beats look: the cast's work room, or their home.
const WHERE_WORK := 0
const WHERE_HOME := 1

## Phases of the current beat.
const WAITING := 0
const PENDING := 1  ## An ask not yet raised (another ask is open, or the request budget is full).
const OPEN := 2  ## An ask raised: day is its deadline.
const STALLED := 3  ## An ask missed once: day is when it is asked again.

const TEMPLATE_RISING := 1
const TEMPLATE_NEWLYWEDS := 2
const TEMPLATE_LAST_SEASON := 3
const TEMPLATE_NIGHT_OWL := 4
const TEMPLATE_SUPERINTENDENT := 5
const TEMPLATE_COMMUTER := 6
const TEMPLATE_OLD_FRIENDS := 7

## Cast pools.
const POOL_OFFICE_WORKER := 0
const POOL_CONDO_PAIR := 1
const POOL_SENIOR_WORKER := 2
const POOL_NIGHT_OWL := 3  ## An office worker who lives in a condo.
const POOL_RESIDENT := 4  ## A condo resident.
const POOL_SENIOR_PAIR := 5  ## Two seniors in different condos on different floors.

## Text: {a} and {b} are the cast's names. lines[k] is shown on reaching step k (0 is the start, the last is the epilogue).
const TEMPLATES: Array = [
	{
		"id": TEMPLATE_RISING, "title": "Rising firm", "pool": POOL_OFFICE_WORKER, "bonus": 20000,
		"beats": [[WAIT_GRADE, 5], [ASK, EXPAND]],
		"lines": [
			"{a} works hard in a small office and dreams of a bigger firm.",
			"The office is running like clockwork, and {a} would like room to grow.",
			"{a}'s firm now fills two offices and sends you a bonus with its thanks.",
		],
		"sad": "{a}'s firm gave up waiting for room to grow and the plans were shelved.",
	},
	{
		"id": TEMPLATE_NEWLYWEDS, "title": "Newlyweds", "pool": POOL_CONDO_PAIR, "bonus": 0,
		"beats": [[WAIT_EVENT, LifeScript.COUPLE], [WAIT_EVENT, LifeScript.MOVE_IN], [ASK, TR.QUIET], [WAIT_EVENT, LifeScript.CHILD]],
		"lines": [
			"{a} and {b} share a hallway and a lot of glances.",
			"{a} and {b} are a couple now.",
			"{a} and {b} have moved in together.",
			"{a} and {b} have finally got the quiet they asked for.",
			"{a} and {b} have a child, and the home has never been busier.",
		],
		"sad": "{a} and {b} never found the quiet they wanted, and the glow has faded.",
	},
	{
		"id": TEMPLATE_LAST_SEASON, "title": "Last season", "pool": POOL_SENIOR_WORKER, "bonus": 0,
		"beats": [[ASK, TR.FOOD], [WAIT_EVENT, LifeScript.RETIREMENT]],
		"lines": [
			"{a} has worked here for many years and has one last wish.",
			"{a} enjoyed the new lunch spot and is counting the days to retirement.",
			"{a} has retired. The whole floor signed a card.",
		],
		"sad": "{a} left the office without the last wish and without a party.",
	},
	{
		"id": TEMPLATE_NIGHT_OWL, "title": "Night owl", "pool": POOL_NIGHT_OWL, "bonus": 0, "stars": 2, "where": WHERE_HOME,
		"beats": [[ASK, TR.QUIET, 8], [WAIT_HELD, 3, 10, TR.QUIET]],
		"lines": [
			"{a} keeps late hours at the office and then cannot sleep through the daytime racket at home.",
			"The condo has gone quiet. {a} is counting the calm days.",
			"{a} has slept soundly for three days and is back at work with a clear head.",
		],
		"sad": "{a} never found a quiet corner and went on yawning through every meeting.",
		"gentle": "{a} stopped counting the quiet days and learned to sleep through the noise.",
	},
	{
		"id": TEMPLATE_SUPERINTENDENT, "title": "Superintendent", "pool": POOL_RESIDENT, "bonus": 0, "stars": 3, "where": WHERE_HOME,
		"beats": [[ASK, HOUSEKEEPING, 10], [WAIT_HELD, ClockScript.DAYS_PER_QUARTER, 10, CALM]],
		"lines": [
			"{a} has an eye for loose bolts and dripping taps, and wishes the building had a proper housekeeping crew nearby.",
			"The housekeeping room is open. {a} will relax after a calm quarter with no fire or alarm.",
			"{a} walked a whole quiet quarter of corridors and signed off the building as sound.",
		],
		"sad": "{a} kept patching the building alone, with no crew to call on.",
		"gentle": "{a} stopped waiting for a calm stretch and went on with the rounds.",
	},
	{
		"id": TEMPLATE_COMMUTER, "title": "Commuter's complaint", "pool": POOL_OFFICE_WORKER, "bonus": 0, "stars": 3,
		"beats": [[ASK, EXPRESS_NEW, 10], [WAIT_GRADE, 3, 10]],
		"lines": [
			"{a} spends half the morning in lift queues and wants an express stop close to the office.",
			"A new express stop is open near {a}'s office. The morning grumbling should ease off.",
			"{a} has arrived fresh three days running and tells everyone about the new commute.",
		],
		"sad": "{a} gave up on the lift queues and began looking at offices elsewhere.",
		"gentle": "{a} got used to the long commute and stopped complaining about it.",
	},
	{
		"id": TEMPLATE_OLD_FRIENDS, "title": "Old friends", "pool": POOL_SENIOR_PAIR, "bonus": 0, "stars": 2, "where": WHERE_HOME,
		"beats": [[WAIT_SAME_FLOOR, 0, 10], [ASK, TR.FOOD, 8]],
		"lines": [
			"{a} and {b} knew each other long ago and live in different corners of the tower.",
			"{a} and {b} now live on the same floor and meet at the lift every morning.",
			"{a} and {b} have a cafe nearby for their daily cup and a long chat.",
		],
		"sad": "{a} and {b} never found a place nearby to sit together.",
		"gentle": "{a} and {b} stayed on different floors and kept in touch by notes under the door.",
	},
]

## What each ask wants, in words.
const ASK_WANTS: Dictionary = {
	TR.FOOD: "a cafe or food place within %d floors" % TR.FOOD_FLOORS,
	TR.QUIET: "no office or noisy business within %d floors" % TR.QUIET_FLOORS,
	EXPAND: "a second office beside their own on this floor",
	HOUSEKEEPING: "a housekeeping room within %d floors" % HOUSEKEEPING_FLOORS,
	EXPRESS_NEW: "a new express stop within %d floors of the office" % EXPRESS_NEW_FLOORS,
}
const GONE_LINE := "{a}'s story ends: they have left the tower."
const STALL_LINE := "{a} is disappointed, and will ask again in a while."

const FIELDS := 10
const HEADER := 7 + MAX_TEMPLATES

var rolls: int = 0  ## Rolls made so far, so the hash can stay empty until the first.
var _rng := Rng.new()
var _ids: Array[int] = [0, 0, 0]  ## Next person id at the last three day starts, newest first.
var _last_start: int = NO_DAY
var _last_by: Array[int] = []  ## Day each template (by id minus one) last started.
var _open: Array[int] = []  ## Flat: FIELDS ints per story, oldest first.


func _init() -> void:
	_last_by.resize(MAX_TEMPLATES)
	_last_by.fill(NO_DAY)


func reseed(tower_seed: int) -> void:
	_rng.reseed(tower_seed ^ SEED_SALT)


# --- What the view needs (#632) ---

func open_count() -> int:
	return _open.size() / FIELDS


## Open story i (oldest first) as [template, cast a, cast b, beat, phase, day, misses, since tick, held days, aux].
func arc_at(i: int) -> Array[int]:
	var out: Array[int] = []
	for k in FIELDS:
		out.append(_open[i * FIELDS + k])
	return out


## Story i for display: template id, title, the cast's person ids, step (0 is the start; steps is the epilogue's number), the phase,
## the ask kind when the beat is an ask (else 0), the day it is due or resumes (when open or stalled), and the misses so far.
func story_view(i: int) -> Dictionary:
	var arc := arc_at(i)
	var tmpl := template_of(arc[0])
	var beats: Array = tmpl["beats"]
	var beat: Array = beats[arc[3]]
	return {"template": arc[0], "title": tmpl["title"], "cast": cast_of(arc), "step": arc[3], "steps": beats.size(), "phase": arc[4],
		"ask_kind": int(beat[1]) if beat[0] == ASK else 0, "day": arc[5], "misses": arc[6]}


## Indices of the open stories that person is cast in.
func stories_of(person: int) -> Array[int]:
	var found: Array[int] = []
	for i in open_count():
		if cast_of(arc_at(i)).has(person):
			found.append(i)
	return found


func is_cast(person: int) -> bool:
	return not stories_of(person).is_empty()


## Stories with an ask raised and not yet answered.
func ask_open_count() -> int:
	var n := 0
	for i in open_count():
		if _open[i * FIELDS + 4] == OPEN:
			n += 1
	return n


static func template_of(id: int) -> Dictionary:
	return TEMPLATES[id - 1]


static func cast_of(arc: Array[int]) -> Array[int]:
	var cast: Array[int] = [arc[1]]
	if arc[2] >= 0:
		cast.append(arc[2])
	return cast


# --- Running ---

## Called every tick after the clock advanced and the tenant requests ran. Works only at a period start; starts only at a weekday start.
func tick(t: Object) -> void:
	var clock: ClockScript = t.clock
	if clock.ticks_in_period() != 0:
		return
	var day := TR.day_of(clock)
	var new_day: bool = clock.day_started
	var i := 0
	while i < open_count():
		if _step(t, i, day, new_day):
			i += 1
	if new_day:
		if clock.is_weekday():
			_roll(t, day)
		_ids = [t.people.next_id(), _ids[0], _ids[1]] as Array[int]


## The room a template's beats look at for person index p: their work room, or their home for a "where" home template.
static func _room_for(t: Object, tmpl: Dictionary, p: int) -> int:
	if int(tmpl.get("where", WHERE_WORK)) == WHERE_HOME:
		return t.people.home_of(p)
	return MoodScript.room_of(t.people, p)


## Looks at story i once. False when the story ended and was removed.
func _step(t: Object, i: int, day: int, new_day: bool) -> bool:
	var arc := arc_at(i)
	var tmpl := template_of(arc[0])
	var beat: Array = (tmpl["beats"] as Array)[arc[3]]
	var cast := cast_of(arc)
	if beat[0] == WAIT_EVENT and _event_seen(t, int(beat[1]), cast, arc[7]):
		return _advance(t, i)  # first, so a retirement that removed the cast still counts
	var room := PeopleScript.NONE
	for id in cast:
		var p: int = t.people.index_of(id)
		if p < 0:
			_end(t, i, END_GONE)  # a cast member left, retired off-site or was removed: a clean ending
			return false
		if id == cast[0]:
			room = _room_for(t, tmpl, p)
	if room == PeopleScript.NONE or not t.rooms.has_room(room):
		_end(t, i, END_GONE)
		return false
	if beat[0] != ASK:
		if _wait_done(t, i, beat, room, cast, new_day):
			return _advance(t, i)
		if new_day and beat.size() > 2 and (t.tick - arc[7]) / DAY_TICKS >= int(beat[2]):
			_end(t, i, END_GENTLE)  # a wait that has gone on too long lets go of its slot
			return false
		return true
	var kind := int(beat[1])
	match arc[4]:
		PENDING:
			if ask_open_count() < MAX_ASKS_OPEN and t.tenant_requests.open_count() + ask_open_count() < TR.MAX_OPEN:
				var base := baseline(kind, room, t)
				if satisfied(kind, room, t, base):
					return _advance(t, i)  # already met when it came to be asked
				_open[i * FIELDS + 4] = OPEN
				_open[i * FIELDS + 5] = day + (int(beat[2]) if beat.size() > 2 else ASK_DEADLINE_DAYS)
				_open[i * FIELDS + 9] = base
				t.messages.add(t.tick, MessagesScript.STORY_ASKED, pack(arc[0], arc[3], kind), pack_cast(cast))
		OPEN:
			if satisfied(kind, room, t, arc[9]):
				return _advance(t, i)
			if new_day and day > arc[5] + GRACE_DAYS:
				_open[i * FIELDS + 6] = arc[6] + 1
				if arc[6] + 1 >= 2:
					_end(t, i, END_SAD)
					return false
				_open[i * FIELDS + 4] = STALLED
				_open[i * FIELDS + 5] = day + STALL_DAYS
				t.messages.add(t.tick, MessagesScript.STORY_STALLED, pack(arc[0], arc[3], kind), pack_cast(cast))
		STALLED:
			if day >= arc[5]:
				_open[i * FIELDS + 4] = PENDING
	return true


## True when a wait beat's fact holds now. Counts held days at a day start; a break in a held fact resets the count at once.
func _wait_done(t: Object, i: int, beat: Array, room: int, cast: Array[int], new_day: bool) -> bool:
	var arc := arc_at(i)
	var b := i * FIELDS
	match int(beat[0]):
		WAIT_GRADE:
			if new_day:
				var held := 0
				if t.grades.grade(t.rooms, t.people, room) == GradesScript.GRADE_A:
					held = arc[8] + 1
				_open[b + 8] = held
				return held >= int(beat[1])
		WAIT_HELD:
			if not _fact_holds(int(beat[3]), room, t):
				_open[b + 8] = 0
			elif new_day:
				_open[b + 8] = arc[8] + 1
				return arc[8] + 1 >= int(beat[1])
		WAIT_SAME_FLOOR:
			return _same_floor(t, cast)
	return false


## A held fact: QUIET (nothing noisy near the room) or CALM (no fire, no threat). Pure.
func _fact_holds(fact: int, room: int, t: Object) -> bool:
	if fact == CALM:
		return t.fire.burning_rooms().is_empty() and not t.threat.is_active()
	return TR.satisfied(fact, room, t.rooms, t.grid, t.hotel)


## True when both cast live in different homes on one floor.
static func _same_floor(t: Object, cast: Array[int]) -> bool:
	if cast.size() < 2:
		return false
	var pa: int = t.people.index_of(cast[0])
	var pb: int = t.people.index_of(cast[1])
	if pa < 0 or pb < 0:
		return false
	var ha: int = t.people.home_of(pa)
	var hb: int = t.people.home_of(pb)
	if ha == PeopleScript.NONE or hb == PeopleScript.NONE or ha == hb:
		return false
	var ra: Array = t.grid.run_of(ha)
	var rb: Array = t.grid.run_of(hb)
	return not ra.is_empty() and not rb.is_empty() and ra[0] == rb[0]


## Express stops within EXPRESS_NEW_FLOORS floors of the room.
static func _express_stops_near(room: int, t: Object) -> int:
	var run: Array = t.grid.run_of(room)
	if run.is_empty():
		return 0
	var n := 0
	for id: int in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "express_shaft":
			for stop: int in t.rooms.stops_of(id):
				if TR.floors_apart(run[0], stop) <= EXPRESS_NEW_FLOORS:
					n += 1
	return n


## What an ask counts when it is raised, so "new" can be told from "already there" (EXPRESS_NEW); zero for every other kind.
static func baseline(kind: int, room: int, t: Object) -> int:
	return _express_stops_near(room, t) if kind == EXPRESS_NEW else 0


## True when the ask is met now. Pure: reads the rooms, never changes them. aux is the baseline taken when the ask was raised.
static func satisfied(kind: int, room: int, t: Object, aux: int = 0) -> bool:
	if kind == EXPRESS_NEW:
		return _express_stops_near(room, t) > aux
	if kind == HOUSEKEEPING:
		var run: Array = t.grid.run_of(room)
		if run.is_empty():
			return false
		for id: int in t.rooms.room_ids():
			if t.rooms.kind_of(id) == "housekeeping" and not t.rooms.is_cut_off(id):
				var other: Array = t.grid.run_of(id)
				if not other.is_empty() and TR.floors_apart(run[0], other[0]) <= HOUSEKEEPING_FLOORS:
					return true
		return false
	if kind != EXPAND:
		return TR.satisfied(kind, room, t.rooms, t.grid, t.hotel)
	var run: Array = t.grid.run_of(room)
	if run.is_empty() or t.rooms.kind_of(room) != "office":
		return false
	for id: int in t.rooms.room_ids():
		if id != room and t.rooms.kind_of(id) == "office" and t.people.workers_in(id) > 0:
			var other: Array = t.grid.run_of(id)
			if not other.is_empty() and other[0] == run[0]:
				return true
	return false


## True when LifeEvents logged a story of this kind since the beat began that involves the cast.
static func _event_seen(t: Object, kind: int, cast: Array[int], since: int) -> bool:
	var life: LifeScript = t.life
	var n := life.story_count() - 1
	while n >= 0:
		var s := life.story(n)
		if s[0] < since:
			return false
		if s[1] == kind and (cast.has(s[2]) or (kind != LifeScript.RETIREMENT and kind != LifeScript.CHILD and cast.has(s[3]))):
			return true
		n -= 1
	return false


## The current beat is done: on to the next, or the epilogue and the rewards. False when the story finished and was removed.
func _advance(t: Object, i: int) -> bool:
	var arc := arc_at(i)
	var tmpl := template_of(arc[0])
	var beats: Array = tmpl["beats"]
	var cast := cast_of(arc)
	var step: int = arc[3] + 1
	t.messages.add(t.tick, MessagesScript.STORY_STEP, pack(arc[0], step, 0), pack_cast(cast))
	if step >= beats.size():
		_finish(t, tmpl, cast)
		_remove(i)
		return false
	var b := i * FIELDS
	_open[b + 3] = step
	_open[b + 4] = PENDING if (beats[step] as Array)[0] == ASK else WAITING
	_open[b + 5] = 0
	_open[b + 7] = t.tick
	_open[b + 8] = 0
	_open[b + 9] = 0
	return true


func _finish(t: Object, tmpl: Dictionary, cast: Array[int]) -> void:
	var first_room := PeopleScript.NONE
	for id in cast:
		var p: int = t.people.index_of(id)
		if p >= 0:
			t.people.set_mood(p, mini(t.people.mood_of(p) + MOOD_REWARD, PeopleScript.MOOD_MAX))
			if first_room == PeopleScript.NONE:
				first_room = MoodScript.room_of(t.people, p)
	var bonus := int(tmpl["bonus"])
	if bonus > 0 and first_room != PeopleScript.NONE:
		t.tenant_requests.pay_windfall(bonus, t.clock.year(), t.ledger, t.tick, first_room)


## A story ends early: END_SAD (the second miss, with a mood drop on the cast), END_GENTLE (a wait gave up, no mood change) or
## END_GONE (the cast is gone and it just stops).
func _end(t: Object, i: int, how: int) -> void:
	var arc := arc_at(i)
	var cast := cast_of(arc)
	if how == END_SAD:
		for id in cast:
			var p: int = t.people.index_of(id)
			if p >= 0 and t.people.mood_of(p) > MoodScript.LOW_BELOW:
				t.people.set_mood(p, maxi(MoodScript.LOW_BELOW, t.people.mood_of(p) - MISS_MOOD))
	t.messages.add(t.tick, MessagesScript.STORY_ENDED, pack(arc[0], arc[3], how), pack_cast(cast))
	_remove(i)


func _remove(i: int) -> void:
	var b := i * FIELDS
	for _k in FIELDS:
		_open.remove_at(b)


func _roll(t: Object, day: int) -> void:
	if t.stars < MIN_STARS or not t.demands.all_met() or t.events.open_count() > 0 or open_count() >= MAX_ARCS or day - _last_start < ARC_GAP_DAYS:
		return
	if not t.fire.burning_rooms().is_empty() or t.threat.is_active() or t.vip.is_visiting():
		return
	rolls += 1
	if _rng.next_below(ROLL_DEN) != 0:
		return
	var pick_template := _rng.next_below(TEMPLATES.size())  # both always drawn after a hit, so the stream never depends on who is eligible
	var pick_cast := _rng.next_below(1000000)
	var tmpl: Dictionary = TEMPLATES[pick_template]
	if t.stars < int(tmpl.get("stars", MIN_STARS)) or day - _last_by[int(tmpl["id"]) - 1] < NO_REUSE_DAYS:
		return
	for i in open_count():
		if _open[i * FIELDS] == int(tmpl["id"]):
			return
	var cast := _pick_cast(t, int(tmpl["pool"]), pick_cast)  # draws nothing, so a cast that cannot exist costs no rng
	if cast.is_empty():
		return
	_last_start = day
	_last_by[int(tmpl["id"]) - 1] = day
	var first_beat: Array = (tmpl["beats"] as Array)[0]
	var arc: Array[int] = [int(tmpl["id"]), cast[0], cast[1] if cast.size() > 1 else -1, 0, PENDING if first_beat[0] == ASK else WAITING, 0, 0, t.tick, 0, 0]
	_open.append_array(arc)
	t.messages.add(t.tick, MessagesScript.STORY_STEP, pack(int(tmpl["id"]), 0, 0), pack_cast(cast))


## True when the person's home is a placed condo.
static func _condo_home(t: Object, home: int) -> bool:
	return home != PeopleScript.NONE and t.rooms.has_room(home) and CatalogueScript.is_condo(t.rooms.kind_of(home))


## The cast for a pool, drawn by pick from the eligible, or empty. Eligible people arrived three day starts ago and are in no open story.
## Draws nothing from any stream.
func _pick_cast(t: Object, pool: int, pick: int) -> Array[int]:
	var people: PeopleScript = t.people
	var life: LifeScript = t.life
	var taken: Array[int] = []
	for i in open_count():
		taken.append_array(cast_of(arc_at(i)))
	var choices: Array = []  # each a cast, in person order
	var by_home := {}  # condo room -> ids of free single adults, in id order
	var seniors: Array[int] = []  # free senior condo residents, in id order
	for p in people.count():
		var id: int = people.id_at(p)
		if id >= _ids[2] or taken.has(id):
			continue
		var work: int = people.work_of(p)
		var home: int = people.home_of(p)
		var band: int = life.age_band_of(t, id)
		match pool:
			POOL_OFFICE_WORKER, POOL_SENIOR_WORKER:
				var wanted: bool = band == NamesScript.BAND_SENIOR if pool == POOL_SENIOR_WORKER else band != NamesScript.BAND_YOUNG
				if wanted and work != PeopleScript.NONE and t.rooms.has_room(work) and t.rooms.kind_of(work) == "office":
					choices.append([id] as Array[int])
			POOL_NIGHT_OWL:
				if band != NamesScript.BAND_YOUNG and work != PeopleScript.NONE and t.rooms.has_room(work) and t.rooms.kind_of(work) == "office" and _condo_home(t, home):
					choices.append([id] as Array[int])
			POOL_RESIDENT:
				if band != NamesScript.BAND_YOUNG and _condo_home(t, home):
					choices.append([id] as Array[int])
			POOL_SENIOR_PAIR:
				if band == NamesScript.BAND_SENIOR and _condo_home(t, home) and not t.grid.run_of(home).is_empty():
					seniors.append(id)
			_:
				if band == NamesScript.BAND_ADULT and life.partner_of(id) < 0 and _condo_home(t, home):
					if not by_home.has(home):
						by_home[home] = [] as Array[int]
					by_home[home].append(id)
	if pool == POOL_CONDO_PAIR:
		var homes: Array = by_home.keys()
		homes.sort()
		for home: int in homes:
			var ids: Array[int] = by_home[home]
			if ids.size() >= 2:
				choices.append([ids[0], ids[1]] as Array[int])
	elif pool == POOL_SENIOR_PAIR:
		for k in seniors.size():
			var ha: int = people.home_of(people.index_of(seniors[k]))
			for m in range(k + 1, seniors.size()):  # each senior with the next one in a different condo on a different floor
				var hb: int = people.home_of(people.index_of(seniors[m]))
				if hb != ha and t.grid.run_of(hb)[0] != t.grid.run_of(ha)[0]:
					choices.append([seniors[k], seniors[m]] as Array[int])
					break
	if choices.is_empty():
		return [] as Array[int]
	return choices[pick % choices.size()]


## The message arg: the template and the step in the high bits, the ask kind (or 1 for a sad ending) in the low three.
static func pack(template: int, step: int, kind: int) -> int:
	return (template * 8 + step) * 8 + kind


static func template_of_pack(a: int) -> int:
	return a / 64


static func step_of_pack(a: int) -> int:
	return (a / 8) % 8


static func kind_of_pack(a: int) -> int:
	return a % 8


## The cast in one int: the first id above 21 bits, the second id plus one (zero for none) below.
static func pack_cast(cast: Array[int]) -> int:
	return cast[0] * 2097152 + (cast[1] + 1 if cast.size() > 1 else 0)


static func cast_of_pack(b: int) -> Array[int]:
	var cast: Array[int] = [b / 2097152]
	if b % 2097152 > 0:
		cast.append(b % 2097152 - 1)
	return cast


## The log line for a story message code (our own words), the names from the generated names.
static func text(code: int, a: int, b: int, name_seed: int) -> String:
	var tmpl := template_of(template_of_pack(a))
	var cast := cast_of_pack(b)
	var who: String = NamesScript.generated(name_seed, cast[0])
	var other: String = NamesScript.generated(name_seed, cast[1]) if cast.size() > 1 else ""
	var line := ""
	match code:
		MessagesScript.STORY_STEP:
			line = (tmpl["lines"] as Array)[step_of_pack(a)]
		MessagesScript.STORY_ASKED:
			var beats: Array = tmpl["beats"]
			var asked: int = kind_of_pack(a)
			if step_of_pack(a) < beats.size() and (beats[step_of_pack(a)] as Array)[0] == ASK:
				asked = int((beats[step_of_pack(a)] as Array)[1])  # the beat knows the kind: the message packs only 3 bits
			line = "{a} asks for %s." % ASK_WANTS.get(asked, "something")
		MessagesScript.STORY_STALLED:
			line = STALL_LINE
		_:
			match kind_of_pack(a):
				END_SAD:
					line = tmpl["sad"]
				END_GENTLE:
					line = tmpl.get("gentle", GONE_LINE)
				_:
					line = GONE_LINE
	return "%s: %s" % [tmpl["title"], line.replace("{a}", who).replace("{b}", other)]


# --- Save ---

func state_ints() -> Array[int]:
	var ints: Array[int] = [rolls, _rng.state, _ids[0], _ids[1], _ids[2], _last_start, open_count()]
	ints.append_array(_last_by)
	ints.append_array(_open)
	return ints


## The same for the state hash: empty until the first roll, so a tower that never reached 2 stars hashes as before.
func hash_ints() -> Array[int]:
	return state_ints() if rolls > 0 else ([] as Array[int])


## A tower with no stories.
static func rest_ints() -> Array[int]:
	var ints: Array[int] = [0, 0, 0, 0, 0, NO_DAY, 0]
	for _k in MAX_TEMPLATES:
		ints.append(NO_DAY)
	return ints


static func valid_ints(ints: Variant) -> bool:
	if not ints is Array:
		return false
	var a: Array = ints
	for v: Variant in a:
		if typeof(v) != TYPE_INT:
			return false
	if a.size() < HEADER or a[0] < 0 or a[2] < 0 or a[3] < 0 or a[4] < 0 or a[6] < 0 or a[6] > MAX_ARCS:
		return false
	if a.size() != HEADER + FIELDS * a[6]:
		return false
	for k in MAX_TEMPLATES:
		if a[7 + k] < NO_DAY:
			return false
	for i in a[6]:
		var b: int = HEADER + i * FIELDS
		if a[b] < 1 or a[b] > TEMPLATES.size() or a[b + 1] < 0 or a[b + 2] < -1:
			return false
		var beats: Array = template_of(a[b])["beats"]
		if a[b + 3] < 0 or a[b + 3] >= beats.size() or a[b + 4] < WAITING or a[b + 4] > STALLED or a[b + 6] < 0 or a[b + 9] < 0:
			return false
	return true


func load_ints(ints: Array) -> void:
	rolls = ints[0]
	_rng.state = ints[1]
	_ids = [ints[2], ints[3], ints[4]] as Array[int]
	_last_start = ints[5]
	for k in MAX_TEMPLATES:
		_last_by[k] = ints[7 + k]
	_open.clear()
	for k in range(HEADER, ints.size()):
		_open.append(ints[k])
