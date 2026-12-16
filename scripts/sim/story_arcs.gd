class_name StoryArcs
extends RefCounted
## Tenant stories (#631): a few named tenants carry a short story over game weeks. Our own design on the owner's gameplay review;
## every number below is a tunable constant, integers only, one seeded stream of its own so no other stream shifts.
##
## A story is a template (const data, our own text) of 2 to 4 beats with a cast of 1 or 2 people; the epilogue is the last step, so a
## story has 3 to 5 steps. A beat is either a WAIT for a sim fact that already exists (a life event in LifeEvents' log, or a room held
## at grade A for some days) or an ASK that reuses the tenant request kinds (FOOD, QUIET) plus EXPAND (an office wants a second office
## on its floor). A wait never times out; it ends only if the cast leaves.
##
## Starting: rolled at a weekday start; needs MIN_STARS, no star demand, event card, fire, threat or VIP live; at most MAX_ARCS open;
## at least ARC_GAP_DAYS since the last start; a cast drawn from people resident for three day starts. A template whose cast
## cannot exist is skipped, and only one story per template is open.
##
## Asks: at most one story ask is open at a time, and story asks count towards TenantRequests.MAX_OPEN (it reads extra_open). A missed
## ask (past its deadline and the grace day) stalls the story for STALL_DAYS and is asked again; a second miss ends it with a sad
## epilogue and a mood drop on the cast, never below Mood.LOW_BELOW. A finished story gives the cast a mood lift, and for a template
## with a bonus a windfall under TenantRequests' YEAR_CAP. Stories never touch stars or the evaluation. A cast member who is gone ends
## the story cleanly.
##
## Saved ints: rolls, rng state, next person id at the last three day starts (newest first), day of the last start, story count, then
## per story: template, cast a, cast b (-1 for none), beat, phase, day, misses, since tick, held days.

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
const WAIT_GRADE := 1  ## param: days the cast's office is held at grade A.
const ASK := 2  ## param: a TenantRequests kind, or EXPAND.
const EXPAND := 5  ## An ask only stories make: a second office on the same floor with a worker in it.

## Phases of the current beat.
const WAITING := 0
const PENDING := 1  ## An ask not yet raised (another ask is open, or the request budget is full).
const OPEN := 2  ## An ask raised: day is its deadline.
const STALLED := 3  ## An ask missed once: day is when it is asked again.

const TEMPLATE_RISING := 1
const TEMPLATE_NEWLYWEDS := 2
const TEMPLATE_LAST_SEASON := 3

## Cast pools.
const POOL_OFFICE_WORKER := 0
const POOL_CONDO_PAIR := 1
const POOL_SENIOR_WORKER := 2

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
]

## What each ask wants, in words.
const ASK_WANTS: Dictionary = {
	TR.FOOD: "a cafe or food place within %d floors" % TR.FOOD_FLOORS,
	TR.QUIET: "no office or noisy business within %d floors" % TR.QUIET_FLOORS,
	EXPAND: "a second office beside their own on this floor",
}
const GONE_LINE := "{a}'s story ends: they have left the tower."
const STALL_LINE := "{a} is disappointed, and will ask again in a while."

const FIELDS := 9
const HEADER := 7

var rolls: int = 0  ## Rolls made so far, so the hash can stay empty until the first.
var _rng := Rng.new()
var _ids: Array[int] = [0, 0, 0]  ## Next person id at the last three day starts, newest first.
var _last_start: int = NO_DAY
var _open: Array[int] = []  ## Flat: FIELDS ints per story, oldest first.


func reseed(tower_seed: int) -> void:
	_rng.reseed(tower_seed ^ SEED_SALT)


# --- What the view needs (#632) ---

func open_count() -> int:
	return _open.size() / FIELDS


## Open story i (oldest first) as [template, cast a, cast b, beat, phase, day, misses, since tick, held days].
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
			_end(t, i, false)  # a cast member left, retired off-site or was removed: a clean ending
			return false
		if id == cast[0]:
			room = MoodScript.room_of(t.people, p)
	if room == PeopleScript.NONE or not t.rooms.has_room(room):
		_end(t, i, false)
		return false
	if beat[0] == WAIT_GRADE:
		if new_day:
			var held := 0
			if t.grades.grade(t.rooms, t.people, room) == GradesScript.GRADE_A:
				held = arc[8] + 1
			_open[i * FIELDS + 8] = held
			if held >= int(beat[1]):
				return _advance(t, i)
		return true
	if beat[0] != ASK:
		return true
	var kind := int(beat[1])
	match arc[4]:
		PENDING:
			if ask_open_count() < MAX_ASKS_OPEN and t.tenant_requests.open_count() + ask_open_count() < TR.MAX_OPEN:
				if satisfied(kind, room, t):
					return _advance(t, i)  # already met when it came to be asked
				_open[i * FIELDS + 4] = OPEN
				_open[i * FIELDS + 5] = day + ASK_DEADLINE_DAYS
				t.messages.add(t.tick, MessagesScript.STORY_ASKED, pack(arc[0], arc[3], kind), pack_cast(cast))
		OPEN:
			if satisfied(kind, room, t):
				return _advance(t, i)
			if new_day and day > arc[5] + GRACE_DAYS:
				_open[i * FIELDS + 6] = arc[6] + 1
				if arc[6] + 1 >= 2:
					_end(t, i, true)
					return false
				_open[i * FIELDS + 4] = STALLED
				_open[i * FIELDS + 5] = day + STALL_DAYS
				t.messages.add(t.tick, MessagesScript.STORY_STALLED, pack(arc[0], arc[3], kind), pack_cast(cast))
		STALLED:
			if day >= arc[5]:
				_open[i * FIELDS + 4] = PENDING
	return true


## True when the ask is met now. Pure: reads the rooms, never changes them.
static func satisfied(kind: int, room: int, t: Object) -> bool:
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


## A story ends early. sad: the second miss, with a mood drop on the cast; else the cast is gone and it just stops.
func _end(t: Object, i: int, sad: bool) -> void:
	var arc := arc_at(i)
	var cast := cast_of(arc)
	if sad:
		for id in cast:
			var p: int = t.people.index_of(id)
			if p >= 0 and t.people.mood_of(p) > MoodScript.LOW_BELOW:
				t.people.set_mood(p, maxi(MoodScript.LOW_BELOW, t.people.mood_of(p) - MISS_MOOD))
	t.messages.add(t.tick, MessagesScript.STORY_ENDED, pack(arc[0], arc[3], 1 if sad else 0), pack_cast(cast))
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
	for i in open_count():
		if _open[i * FIELDS] == int(tmpl["id"]):
			return
	var cast := _pick_cast(t, int(tmpl["pool"]), pick_cast)
	if cast.is_empty():
		return
	_last_start = day
	var first_beat: Array = (tmpl["beats"] as Array)[0]
	var arc: Array[int] = [int(tmpl["id"]), cast[0], cast[1] if cast.size() > 1 else -1, 0, PENDING if first_beat[0] == ASK else WAITING, 0, 0, t.tick, 0]
	_open.append_array(arc)
	t.messages.add(t.tick, MessagesScript.STORY_STEP, pack(int(tmpl["id"]), 0, 0), pack_cast(cast))


## The cast for a pool, drawn by pick from the eligible, or empty. Eligible people arrived three day starts ago and are in no open story.
func _pick_cast(t: Object, pool: int, pick: int) -> Array[int]:
	var people: PeopleScript = t.people
	var life: LifeScript = t.life
	var taken: Array[int] = []
	for i in open_count():
		taken.append_array(cast_of(arc_at(i)))
	var choices: Array = []  # each a cast, in person order
	var by_home := {}  # condo room -> ids of free single adults, in id order
	for p in people.count():
		var id: int = people.id_at(p)
		if id >= _ids[2] or taken.has(id):
			continue
		var work: int = people.work_of(p)
		var home: int = people.home_of(p)
		var band: int = life.age_band_of(t, id)
		if pool == POOL_OFFICE_WORKER or pool == POOL_SENIOR_WORKER:
			var wanted: bool = band == NamesScript.BAND_SENIOR if pool == POOL_SENIOR_WORKER else band != NamesScript.BAND_YOUNG
			if wanted and work != PeopleScript.NONE and t.rooms.has_room(work) and t.rooms.kind_of(work) == "office":
				choices.append([id] as Array[int])
		elif band == NamesScript.BAND_ADULT and life.partner_of(id) < 0 and home != PeopleScript.NONE and t.rooms.has_room(home) and CatalogueScript.is_condo(t.rooms.kind_of(home)):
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
			line = "{a} asks for %s." % ASK_WANTS.get(kind_of_pack(a), "something")
		MessagesScript.STORY_STALLED:
			line = STALL_LINE
		_:
			line = tmpl["sad"] if kind_of_pack(a) == 1 else GONE_LINE
	return "%s: %s" % [tmpl["title"], line.replace("{a}", who).replace("{b}", other)]


# --- Save ---

func state_ints() -> Array[int]:
	var ints: Array[int] = [rolls, _rng.state, _ids[0], _ids[1], _ids[2], _last_start, open_count()]
	ints.append_array(_open)
	return ints


## The same for the state hash: empty until the first roll, so a tower that never reached 2 stars hashes as before.
func hash_ints() -> Array[int]:
	return state_ints() if rolls > 0 else ([] as Array[int])


## A tower with no stories.
static func rest_ints() -> Array[int]:
	return [0, 0, 0, 0, 0, NO_DAY, 0] as Array[int]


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
	for i in a[6]:
		var b: int = HEADER + i * FIELDS
		if a[b] < 1 or a[b] > TEMPLATES.size() or a[b + 1] < 0 or a[b + 2] < -1:
			return false
		var beats: Array = template_of(a[b])["beats"]
		if a[b + 3] < 0 or a[b + 3] >= beats.size() or a[b + 4] < WAITING or a[b + 4] > STALLED or a[b + 6] < 0:
			return false
	return true


func load_ints(ints: Array) -> void:
	rolls = ints[0]
	_rng.state = ints[1]
	_ids = [ints[2], ints[3], ints[4]] as Array[int]
	_last_start = ints[5]
	_open.clear()
	for k in range(HEADER, ints.size()):
		_open.append(ints[k])
