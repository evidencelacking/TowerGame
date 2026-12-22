class_name People
extends RefCounted
## The person model (3.1): each person has a home room, a work room (either may be NONE), a
## weekday/weekend day plan, a trip state and stress 0 to 300. Integers only, flat state, so it
## saves and hashes exactly. Person ids are stable: they are never reused or reordered.
##
## Seams for later work: tenancy (#66) calls add_person; routing (#69) moves people whose
## trip_state is TRIP_REQUESTED and calls start_trip and finish_trip; stress rules (#70) call
## add_stress.

const Clock := preload("res://scripts/sim/clock.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const NamesScript := preload("res://scripts/sim/names.gd")

const NONE := -1  ## No room.

## Office hours, minutes since midnight. Tunable (owner ruling, #67).
const ARRIVE := 540  ## 9:00
const BREAK := 630  ## 10:30
const LUNCH := 720  ## 12:00
const LEAVE := 1020  ## 17:00
## Resident hours (condos, 3.4): out to work from RESIDENT_OUT, back at RESIDENT_BACK, on weekdays.
## On the weekend (#274) they stay home except a short outing from WEEKEND_OUT to WEEKEND_BACK.
## Guesses, tunable.
const RESIDENT_OUT := 480  ## 8:00
const RESIDENT_BACK := 1080  ## 18:00
const WEEKEND_OUT := 660  ## 11:00
const WEEKEND_BACK := 900  ## 15:00
const BREAK_LENGTH := 15  ## Minutes, then back to work.
const LUNCH_LENGTH := 60  ## Minutes, then back to work.
const ARRIVAL_SPREAD := 15  ## Each person arrives 0 to this many minutes late, drawn once from the seeded RNG.
const COURIER_BASE := ARRIVAL_SPREAD + 1  ## A courier's offset field holds COURIER_BASE plus the room they bring a parcel to (#606).

## Where a plan entry sends a person. Break and lunch are at the work room until food rooms exist.
const DEST_HOME := 0
const DEST_WORK := 1
const DEST_BREAK := 2
const DEST_LUNCH := 3
const LUNCH_AT_DESK := -2  ## What lunch_room answers for someone who eats at their desk (Commerce.WALK_DESK).
const DEST_AWAY := 4  ## Outside the tower (residents at work elsewhere).
const DEST_PARCEL := 5  ## A courier's goal (#606): the tenant room the parcel is for. See add_courier.
const DEST_OUTING := 6  ## A real walk to a tower room (#713): the room of the person's outing plan, from its start to its end minute.
const OUT_START := 0  ## Fields of an outing plan (outing_plans): the minute it starts, the minute it ends, the room, the kind code (Outings.KIND_NAMES).
const OUT_END := 1
const OUT_ROOM := 2
const OUT_KIND := 3

const TRIP_IDLE := 0  ## At the goal.
const TRIP_REQUESTED := 1  ## The goal changed; waiting for the router to start moving.
const TRIP_MOVING := 2  ## Routing has the person in transit.
const TRIP_RIDING := 3  ## Waiting for or riding an elevator; trips.gd ends it when they alight (#95).

const STRESS_MAX := 300
const MOOD_MAX := 100
const MOOD_START := 75  ## A new person arrives fairly content.
## Stress bands (3.6, docs/gameplay-reference.md): under 80 calm, 80 to 120 uneasy, over 120 angry.
const BAND_CALM := 0
const BAND_UNEASY := 1
const BAND_ANGRY := 2
const UNEASY_FROM := 80  ## Stress at or above this is uneasy.
const ANGRY_OVER := 120  ## Stress above this is angry.

const DRAWN_ROW := 7  ## Ints per person in drawn_rows().
const FIELDS := 15  ## Per person: id, home, work, offset, goal, trip_state, location, stress, trip_left, trip_total, trip_from, trip_leg, mood, low_days, birth_day.
const _ID := 0
const _HOME := 1
const _WORK := 2
const _OFFSET := 3
const _GOAL := 4
const _TRIP := 5
const _LOCATION := 6
const _STRESS := 7
const _TRIP_LEFT := 8  ## Minutes of travel left while moving; while idle, minutes before a given-up trip is retried.
const _TRIP_TOTAL := 9  ## Minutes the current trip takes in all (for drawing).
const _TRIP_FROM := 10  ## Room the current trip started in, or NONE for outside (for drawing).
const _MOOD := 12  ## 0 to MOOD_MAX; moves once a day (mood.gd).
const _LOW_DAYS := 13  ## Consecutive days the mood has been low (mood.gd).
const _BIRTH := 14  ## The sim day the person was born (a day count; negative before the tower began). Age is derived from it (Ageing, #713).
const _TRIP_LEG := 11  ## Route leg the person is on: the first leg of the walking stretch, or the elevator leg.

var _next_id: int = 0
## The sim day count (Ageing.day_of the clock): Tower sets it every tick and on load, so a person added today is born from it.
## Derived, never saved.
var today: int = 0
## Set by Tower to its Names: arrival ages are drawn from the name seed, so people added after a seed change read the new one.
var names: Object = null
## Set by Tower to Life: Callable(id, today) when add_person adds someone, and Callable(id, today) when someone is removed for good
## (a retiree who stays is not removed). Both feed the life record (#713); null in a bare People.
var on_arrived: Callable = Callable()
var on_gone: Callable = Callable()
## Today's outings (#713): person id -> PackedInt32Array [start, end, room, kind], one at a time. Owned and saved by Outings, which
## writes it through plan_outing; tick() puts the person's goal at the plan's room from its start minute to its end minute and
## clears the plan then. A plan whose person has gone is never read.
var outing_plans: Dictionary = {}
## Set by Tower to Rooms.note_changed: whoever's home or work room gains or loses a person is noted for the view (#529).
var noter: Callable = Callable()
var _last_minute: int = -1  ## The last minute of day the plan was checked at.
## Ids of people whose trip was requested since Grades last took them (derived, not saved): Grades marks a first trip from
## this list instead of scanning everyone every tick (#459). Grades drains it every tick and load clears it, so a
## request is never carried across a save.
var trip_requests: Array[int] = []
var _data: PackedInt64Array = PackedInt64Array()  ## Flat: FIELDS ints per person, in id order.
var _by_room: Dictionary = {}  ## Room id -> ids of the people whose home or work it is (twice for both), so a room's removal reads only them (#459). Derived.
var _index_stale: bool = false  ## Set by remove_rooms instead of rebuilding _index: index_of then binary-searches the ascending ids (#459).
var _ids_ascend: bool = true  ## Every id is above the one before it, as of the last full rebuild (adds keep it so).
var _index: Dictionary = {}  ## Person id -> index into _data / FIELDS. Derived (rebuilt on load and removal), not saved.
## Derived, never saved or hashed (#454). Both are conservative: a stale 1 or 0 only costs a visit, never a result.
var _wake: PackedInt32Array = PackedInt32Array()  ## Per person: tick() may skip them while the minute of day is below this (0: look now). Only ever set for a person tick() has found settled.
var _wake_day: int = -1  ## The day of the week the _wake minutes were worked out for.
## Per person, 1 unless they are idle with no stress and no retry cooldown, when Trips has nothing to do for them (#454).
var _active: PackedByteArray = PackedByteArray()
var _riding: int = 0  ## How many people are TRIP_RIDING, so Trips can skip its scans on a quiet tick.
## Change log for the view (#529), derived: never saved or hashed, never read by the sim. Every writer of a field the view draws
## (location, trip state, goal, stress band) appends the person's index. A reader keeps a cursor (touch_end) and asks
## touched_since for the indexes after it; entries may repeat. Structure changes (removal, load) bump touch_rev instead, and a
## reader that falls behind the trimmed log is told so: both mean "look at everyone".
var touch_rev: int = 0
var _touch_log: PackedInt32Array = PackedInt32Array()
var _touch_base: int = 0  ## Entries trimmed from the front so far: cursors count from the start of time.
const BREAK_END := BREAK + BREAK_LENGTH  ## The minute the break ends.
const LUNCH_END := LUNCH + LUNCH_LENGTH  ## The minute lunch ends.
const _NO_MORE_TODAY := Clock.MINUTES_PER_DAY  ## A wake minute no minute of the day reaches.


func count() -> int:
	return _data.size() / FIELDS


## Notes that person i changed something the view draws (#529).
func _touch(i: int) -> void:
	_touch_log.append(i)
	if _touch_log.size() > 2 * count() + 64:  # no reader keeping up: drop the older half
		var half := _touch_log.size() / 2
		_touch_log = _touch_log.slice(half)
		_touch_base += half


## Where a reader's cursor stands: pass it back to touched_since next time.
func touch_end() -> int:
	return _touch_base + _touch_log.size()


## Fills out with the indexes touched since cursor (a value touch_end gave, with touch_rev unchanged since). False when the log
## no longer reaches back that far.
func touched_since(cursor: int, out: PackedInt32Array) -> bool:
	if cursor < _touch_base or cursor > _touch_base + _touch_log.size():
		return false
	out.clear()
	out.append_array(_touch_log.slice(cursor - _touch_base))
	return true


## Adds a person living in home and working in work (room ids or NONE), starting at home (or at
## work if homeless). Draws their arrival offset from rng. Returns the person's id.
## age is in life years, or -1 for the arrival age the name seed gives this id (workers 18 to 64, others up to 80, #713): no RNG.
func add_person(home: int, work: int, rng: Object, age: int = -1) -> int:
	var id := _next_id
	_next_id += 1
	var start := home if home != NONE else work
	var goal := DEST_HOME if home != NONE else DEST_WORK
	var offset: int = rng.next_below(ARRIVAL_SPREAD + 1)
	_index[id] = count()
	_link(home, id)
	_link(work, id)
	_data.append_array(PackedInt64Array([id, home, work, offset, goal, TRIP_IDLE, start, 0, 0, 0, NONE, 0, MOOD_START, 0, _birth_for(id, work != NONE, age)]))
	_wake.append(0)
	_active.append(0)
	_note(home)
	_note(work)
	if on_arrived.is_valid():
		on_arrived.call(id, today)
	return id


## The seed the arrival ages come from.
func _age_seed() -> int:
	return names.name_seed if names != null else 0


## The birth day for a new person: age given, or the arrival age for the seed and id.
func _birth_for(id: int, worker: bool, age: int) -> int:
	var seed_value := _age_seed()
	if age < 0:
		age = NamesScript.arrival_age(seed_value, id, worker)
	return AgeingScript.birth_for(age, today, NamesScript.birthday_roll(seed_value, id))


## The id the next added person will get, and a way to pass one by (assisted living picks a senior, #378).
func next_id() -> int:
	return _next_id


func skip_id() -> void:
	_next_id += 1


## Hotel seam: set by Tower to a Callable(room: int) -> bool that is true for hotel rooms. A guest
## stays put in their room, so the resident day plan (out 8:00, back 18:00) does not apply to them.
var guest_home: Callable = Callable()
## Set by Tower to Callable(home: int, minute: int) -> int: the destination a guest of that room wants at that minute (DEST_HOME
## or DEST_AWAY), or -1 for no opinion. A theatre audience (#557) is guest-like: it goes to its theatre and leaves when the show
## ends. guest_next is Callable(home, minute) -> the first minute after this one at which the answer can change (or NO_MORE_TODAY).
var guest_goal: Callable = Callable()
var guest_next: Callable = Callable()
## Set by Tower to Commerce.lunch_room_of (#83): person id -> the room they walk to for lunch, NONE (leave the tower), or
## Commerce.WALK_DESK (eat at the desk).
var lunch_room: Callable = Callable()


## Visitors (guests, an audience, couriers) are 35 and have no life record.
func _outsider_birth() -> int:
	return AgeingScript.birth_for(35, today, 0)


## Adds a hotel guest of room, arriving from outside the tower: they start outside with their trip
## to the room already requested. Draws an arrival offset like add_person (to keep one draw per person).
func add_guest(room: int, rng: Object) -> int:
	var id := _next_id
	_next_id += 1
	var offset: int = rng.next_below(ARRIVAL_SPREAD + 1)
	_index[id] = count()
	_link(room, id)
	_data.append_array(PackedInt64Array([id, room, NONE, offset, DEST_HOME, TRIP_REQUESTED, NONE, 0, 0, 0, NONE, 0, MOOD_START, 0, _outsider_birth()]))
	_wake.append(0)
	_active.append(1)
	trip_requests.append(id)
	_note(room)
	return id


## Adds one member of a theatre audience (#557): like a hotel guest, a person from outside whose home is the theatre and who is
## bound for it at once, but with no arrival offset to draw, so it takes nothing from the seeded RNG. Returns the person's id.
func add_audience(room: int) -> int:
	var id := _next_id
	_next_id += 1
	_index[id] = count()
	_link(room, id)
	_data.append_array(PackedInt64Array([id, room, NONE, 0, DEST_HOME, TRIP_REQUESTED, NONE, 0, 0, 0, NONE, 0, MOOD_START, 0, _outsider_birth()]))
	_wake.append(0)
	_active.append(1)
	trip_requests.append(id)
	_note(room)
	return id


## Adds a courier (#606): a person from outside with no home and no work, bound for the tenant room `room` with a parcel. The
## room is kept in the arrival-offset field (a courier never arrives on the day plan, so it has no offset to draw) as
## COURIER_BASE + room: no one else has an offset above ARRIVAL_SPREAD, which is how is_courier tells them apart. Takes nothing
## from the seeded RNG.
func add_courier(room: int) -> int:
	var id := _next_id
	_next_id += 1
	_index[id] = count()
	_data.append_array(PackedInt64Array([id, NONE, NONE, COURIER_BASE + room, DEST_PARCEL, TRIP_REQUESTED, NONE, 0, 0, 0, NONE, 0, MOOD_START, 0, _outsider_birth()]))
	_wake.append(0)
	_active.append(1)
	trip_requests.append(id)
	return id


## True for a courier (add_courier): no home, no work and an offset past the arrival spread.
func is_courier(i: int) -> bool:
	return _data[i * FIELDS + _OFFSET] > ARRIVAL_SPREAD and _data[i * FIELDS + _HOME] == NONE and _data[i * FIELDS + _WORK] == NONE


## The tenant room a courier brings a parcel to.
func courier_target(i: int) -> int:
	return _data[i * FIELDS + _OFFSET] - COURIER_BASE


## Sends a courier to a new goal (DEST_PARCEL or DEST_AWAY) and, if they are idle somewhere else, requests the trip. A courier
## mid-trip only changes goal once they are idle, so the caller waits for TRIP_IDLE.
func courier_go(i: int, goal: int) -> void:
	var b := i * FIELDS
	_data[b + _GOAL] = goal
	_touch(i)
	if _data[b + _TRIP] == TRIP_IDLE and goal_room(i) != _data[b + _LOCATION]:
		_set_trip(i, TRIP_REQUESTED)
		trip_requests.append(_data[b + _ID])


## Removes everyone whose home or work is room (it was bulldozed or replaced), wherever they are,
## mid-trip included. Returns how many went. Keeps _data compact and in id order; ids are not
## reused. They vanish at once: no walk-out animation (a possible later improvement).
func remove_room(room: int) -> int:
	return remove_rooms({room: true})


## remove_room for every room id in rooms (a Dictionary used as a set), in one pass and one index rebuild: the same people go
## and the survivors keep their order. Hotel check-outs on a rush tick use it instead of one pass per room (#467).
func remove_rooms(rooms: Dictionary) -> int:
	# Only the people the rooms touch, found through _by_room and put back in index order, so the notes, the RNG-free result and
	# the survivors' order are what a pass over everyone gave (#459).
	var at: Dictionary = {}  # index -> true
	for room: int in rooms:
		for id: int in _by_room.get(room, []):
			var i := index_of(id)
			if i >= 0:
				at[i] = true
	for room: int in rooms:
		_by_room.erase(room)
	if at.is_empty():
		return 0
	var order: Array = at.keys()
	order.sort()
	var kept := PackedInt64Array()
	var kept_active := PackedByteArray()
	var removed := 0
	var riders_gone := 0
	var run_start := 0  ## Start of the run of survivors not yet copied.
	var d := _data
	for i: int in order:
		var b: int = i * FIELDS
		var work := d[b + _WORK]
		var home := d[b + _HOME]
		var gone := rooms.has(work) or (rooms.has(home) and work == NONE)
		if not gone and rooms.has(home):  # a worker housed in a condo (#83): their home goes, they stay and commute from outside
			_note(home)
			if d[b + _LOCATION] == home:
				d[b + _LOCATION] = NONE
				_touch(i)
			d[b + _HOME] = NONE
			_wake[i] = 0
			_unlink(home, d[b + _ID])
		if gone:
			removed += 1
			_note_gone(d[b + _ID])
			if d[b + _TRIP] == TRIP_RIDING:
				riders_gone += 1
			_note(home)
			_note(work)
			if not rooms.has(home):
				_unlink(home, d[b + _ID])
			if not rooms.has(work):
				_unlink(work, d[b + _ID])
			if b > run_start:
				kept.append_array(d.slice(run_start, b))
				kept_active.append_array(_active.slice(run_start / FIELDS, i))
			run_start = b + FIELDS
	if removed == 0:
		return 0
	var end := d.size()
	if run_start < end:
		kept.append_array(d.slice(run_start, end))
		kept_active.append_array(_active.slice(run_start / FIELDS, end / FIELDS))
	_data = kept
	touch_rev += 1
	# What _rebuild_index would derive, without its pass: the survivors keep their activity flags, everyone looks again, the
	# riders go, and the id index is left to index_of (ids only ever ascend, so a binary search finds a person).
	_active = kept_active
	_wake = PackedInt32Array()
	_wake.resize(kept.size() / FIELDS)
	_wake_day = -1
	_riding -= riders_gone
	_index_stale = true
	return removed


## Removes the people whose ids are keys of ids (a Dictionary used as a set), in one pass and one index rebuild; the survivors
## keep their order. The theatre's audience leaves this way once it is back outside (#557). Returns how many went.
func remove_persons(ids: Dictionary) -> int:
	var kept := PackedInt64Array()
	var kept_active := PackedByteArray()
	var kept_wake := PackedInt32Array()
	var removed := 0
	var riders_gone := 0
	var run_start := 0
	var end := _data.size()
	var b := 0
	while b < end:
		var id := _data[b + _ID]
		if ids.has(id):
			removed += 1
			_note_gone(_data[b + _ID])
			_note(_data[b + _HOME])
			_note(_data[b + _WORK])
			_unlink(_data[b + _HOME], id)
			_unlink(_data[b + _WORK], id)
			if _data[b + _TRIP] == TRIP_RIDING:
				riders_gone += 1
			if b > run_start:
				kept.append_array(_data.slice(run_start, b))
				kept_active.append_array(_active.slice(run_start / FIELDS, b / FIELDS))
				kept_wake.append_array(_wake.slice(run_start / FIELDS, b / FIELDS))
			run_start = b + FIELDS
		b += FIELDS
	if removed == 0:
		return 0
	if run_start < end:
		kept.append_array(_data.slice(run_start, end))
		kept_active.append_array(_active.slice(run_start / FIELDS, end / FIELDS))
		kept_wake.append_array(_wake.slice(run_start / FIELDS, end / FIELDS))
	_data = kept
	touch_rev += 1
	# What _rebuild_index would derive, without its pass over everyone (#699): the survivors keep their activity flags and
	# their wake minutes (a courier's leaving changes nobody else's plan), the riders go, and the id index is left to
	# index_of (ids only ever ascend, so a binary search finds a person).
	_active = kept_active
	_wake = kept_wake
	_riding -= riders_gone
	_index_stale = true
	return removed


## Removes one person by index (they leave town, retire from the tower, ...). Ids are not reused.
func remove_person(i: int) -> void:
	var b := i * FIELDS
	_note_gone(_data[b + _ID])
	_note(_data[b + _HOME])
	_note(_data[b + _WORK])
	var kept := PackedInt64Array()
	kept.append_array(_data.slice(0, b))
	kept.append_array(_data.slice(b + FIELDS))
	_data = kept
	_rebuild_index()


func _note_gone(id: int) -> void:
	if on_gone.is_valid():
		on_gone.call(id, today)


## Moves a person's work to another room or NONE (a retiree leaves the office, a grown child takes a job), keeping their id (#713).
func set_work(i: int, room: int) -> void:
	_note(_data[i * FIELDS + _WORK])
	_note(room)
	var id := _data[i * FIELDS + _ID]
	_unlink(_data[i * FIELDS + _WORK], id)
	_link(room, id)
	_data[i * FIELDS + _WORK] = room
	_wake[i] = 0


## The sim day a person was born (#713), and their age in life years today (see Ageing).
func birth_of(i: int) -> int:
	return _data[i * FIELDS + _BIRTH]


func age_of(i: int) -> int:
	return AgeingScript.age_on(_data[i * FIELDS + _BIRTH], today)


## Sets the birth day (a test seam, and how a child's age is kept honest after a rule moves them).
func set_birth(i: int, day: int) -> void:
	_data[i * FIELDS + _BIRTH] = day


## Moves a person's home to another room (a couple moving in together).
func set_home(i: int, room: int) -> void:
	_note(_data[i * FIELDS + _HOME])
	_note(room)
	var id := _data[i * FIELDS + _ID]
	_unlink(_data[i * FIELDS + _HOME], id)
	_link(room, id)
	_data[i * FIELDS + _HOME] = room
	_wake[i] = 0


## Housing (#83): a worker (a person with a work room) takes a condo as their home, and starts the day there rather than outside,
## so they never enter from the lobby edge. Someone already inside the tower or on a trip is left where they are.
func house_worker(i: int, room: int) -> void:
	set_home(i, room)
	var b := i * FIELDS
	if _data[b + _LOCATION] == NONE and _data[b + _TRIP] == TRIP_IDLE:
		_data[b + _LOCATION] = room
		_touch(i)


## Housing (#83): the worker goes back to commuting from outside. Standing in the old home, they are outside at once.
func unhouse_worker(i: int) -> void:
	var b := i * FIELDS
	var old := _data[b + _HOME]
	set_home(i, NONE)
	if _data[b + _LOCATION] == old and _data[b + _TRIP] == TRIP_IDLE:
		_data[b + _LOCATION] = NONE
		_touch(i)


func _link(room: int, id: int) -> void:
	if room == NONE:
		return
	var ids: Array = _by_room.get(room, [])
	ids.append(id)
	_by_room[room] = ids


func _unlink(room: int, id: int) -> void:
	if room == NONE:
		return
	var ids: Array = _by_room.get(room, [])
	ids.erase(id)  # the first occurrence: a person who has the room twice is linked twice
	if ids.is_empty():
		_by_room.erase(room)


func _note(room: int) -> void:
	if room != NONE and noter.is_valid():
		noter.call(room)


## How many people work in this room.
func workers_in(room: int) -> int:
	var n := 0
	for i in count():
		if _data[i * FIELDS + _WORK] == room:
			n += 1
	return n


## Residents (people whose home is the room) in one room.
func homes_in(room: int) -> int:
	var n := 0
	for i in count():
		if _data[i * FIELDS + _HOME] == room:
			n += 1
	return n


## Workers per room, room id -> count, for callers that ask about many rooms at once.
func worker_counts() -> Dictionary:
	var counts: Dictionary = {}
	var n := _data.size()
	var b := _WORK
	while b < n:
		var room := _data[b]
		counts[room] = int(counts.get(room, 0)) + 1
		b += FIELDS
	return counts


const EVAL_ROW := 8  ## Ints per person in eval_rows().


## One row per person in index order, as EVAL_ROW ints: id, home, work, stress, mood, low days, location, birth day. A read-only
## copy built in one pass, so the daily evaluation reads a packed array instead of an accessor per field (#452).
func eval_rows() -> PackedInt64Array:
	var n := _data.size() / FIELDS
	var out := PackedInt64Array()
	out.resize(n * EVAL_ROW)
	var b := 0
	var o := 0
	while o < n * EVAL_ROW:
		out[o] = _data[b + _ID]
		out[o + 1] = _data[b + _HOME]
		out[o + 2] = _data[b + _WORK]
		out[o + 3] = _data[b + _STRESS]
		out[o + 4] = _data[b + _MOOD]
		out[o + 5] = _data[b + _LOW_DAYS]
		out[o + 6] = _data[b + _LOCATION]
		out[o + 7] = _data[b + _BIRTH]
		b += FIELDS
		o += EVAL_ROW
	return out


## Residents per room, room id -> count, for callers that ask about many rooms at once (#452).
func home_counts() -> Dictionary:
	var counts: Dictionary = {}
	var n := _data.size()
	var b := _HOME
	while b < n:
		var room := _data[b]
		counts[room] = int(counts.get(room, 0)) + 1
		b += FIELDS
	return counts


## Index of the person with this id, or -1.
func index_of(id: int) -> int:
	if not _index_stale:
		return _index.get(id, -1)
	if not _ids_ascend:
		_rebuild_index()
		return _index.get(id, -1)
	var lo := 0
	var hi := _data.size() / FIELDS - 1
	while lo <= hi:
		var mid := (lo + hi) >> 1
		var at := _data[mid * FIELDS + _ID]
		if at == id:
			return mid
		if at < id:
			lo = mid + 1
		else:
			hi = mid - 1
	return -1


func _rebuild_index() -> void:
	touch_rev += 1
	_index = {}
	_index_stale = false
	_ids_ascend = true
	_by_room = {}
	var n := count()
	_wake = PackedInt32Array()
	_wake.resize(n)
	_wake_day = -1
	_active = PackedByteArray()
	_active.resize(n)
	_riding = 0
	for i in n:
		var b := i * FIELDS
		var id := _data[b + _ID]
		if not _index.has(id):  # a repeated id keeps its first person, as the scan did
			_index[id] = i
		_link(_data[b + _HOME], id)
		_link(_data[b + _WORK], id)
		if i > 0 and id <= _data[b - FIELDS + _ID]:
			_ids_ascend = false
		var trip := _data[b + _TRIP]
		if trip == TRIP_RIDING:
			_riding += 1
		_active[i] = 0 if trip == TRIP_IDLE and _data[b + _STRESS] == 0 and _data[b + _TRIP_LEFT] == 0 else 1


func id_at(i: int) -> int:
	return _data[i * FIELDS + _ID]


func home_of(i: int) -> int:
	return _data[i * FIELDS + _HOME]


func work_of(i: int) -> int:
	return _data[i * FIELDS + _WORK]


func goal_of(i: int) -> int:
	return _data[i * FIELDS + _GOAL]


## Hotel guests per home room in one pass (#467): [home room -> people inside it, home room -> true while one of them is on a
## trip that is moving or riding]. Everyone with a home counts, as Hotel._count_guests did with an accessor per field.
func home_presence() -> Array[Dictionary]:
	var inside := {}
	var moving := {}
	var end := _data.size()
	var b := 0
	while b < end:
		var home := _data[b + _HOME]
		if home != NONE:
			if _data[b + _LOCATION] == home:
				inside[home] = int(inside.get(home, 0)) + 1
			else:
				var trip := _data[b + _TRIP]
				if trip == TRIP_MOVING or trip == TRIP_RIDING:
					moving[home] = true
		b += FIELDS
	return [inside, moving]


func trip_state(i: int) -> int:
	return _data[i * FIELDS + _TRIP]


## The room the person is in (NONE while travelling between rooms).
func location_of(i: int) -> int:
	return _data[i * FIELDS + _LOCATION]


## People inside the tower now: everyone unless their location is NONE and they are not moving.
## Mid-trip counts (an arrival's trip starts outside but they are already inside).
func in_tower_count() -> int:
	var n := 0
	for b in range(0, _data.size(), FIELDS):
		if _data[b + _LOCATION] != NONE or _data[b + _TRIP] != TRIP_IDLE:
			n += 1
	return n


## Ids of the people in the tower now (in a room or on a trip), in index order: the people in_tower_count counts. One
## pass over the flat data, for Mood.note_event.
func inside_ids() -> Array[int]:
	var ids: Array[int] = []
	for b in range(0, _data.size(), FIELDS):
		if _data[b + _LOCATION] != NONE or _data[b + _TRIP] != TRIP_IDLE:
			ids.append(_data[b + _ID])
	return ids


## The people the view may draw (in a room or on a trip, not idle outside), one row each in index order,
## as DRAWN_ROW ints: index, id, trip state, location, work room, goal, stress. A read-only copy of the
## current state, built in one pass so the view reads a packed array instead of calling an accessor per
## field per person (#434).
func drawn_rows() -> PackedInt32Array:
	var d := _data  # a local: each read of the member is a lookup, and this loop reads it a dozen times a person (#529)
	var n := d.size()
	var out := PackedInt32Array()
	out.resize(n / FIELDS * DRAWN_ROW)  # room for everyone, trimmed after: indexed stores beat seven appends a person
	var at := 0
	var b := 0
	var person := 0
	while b < n:
		var location := d[b + _LOCATION]
		var trip := d[b + _TRIP]
		if location != NONE or trip != TRIP_IDLE:
			out[at] = person
			out[at + 1] = d[b + _ID]
			out[at + 2] = trip
			out[at + 3] = location
			out[at + 4] = d[b + _WORK]
			out[at + 5] = d[b + _GOAL]
			out[at + 6] = d[b + _STRESS]
			at += DRAWN_ROW
		b += FIELDS
		person += 1
	out.resize(at)
	return out


func stress_of(i: int) -> int:
	return _data[i * FIELDS + _STRESS]


## Sets stress, clamped to 0 to STRESS_MAX.
func set_stress(i: int, value: int) -> void:
	var at := i * FIELDS + _STRESS
	var was := _data[at]
	var stress := clampi(value, 0, STRESS_MAX)
	if (stress > ANGRY_OVER) != (was > ANGRY_OVER) or (stress >= UNEASY_FROM) != (was >= UNEASY_FROM):  # band_of differs
		_touch(i)
	_data[at] = stress
	if stress > 0:
		_active[i] = 1


## The stress band for a stress value: BAND_CALM, BAND_UNEASY or BAND_ANGRY.
static func band_of(stress: int) -> int:
	if stress > ANGRY_OVER:
		return BAND_ANGRY
	if stress >= UNEASY_FROM:
		return BAND_UNEASY
	return BAND_CALM


func stress_band(i: int) -> int:
	return band_of(stress_of(i))


func mood_of(i: int) -> int:
	return _data[i * FIELDS + _MOOD]


## Sets mood, clamped to 0 to MOOD_MAX.
func set_mood(i: int, value: int) -> void:
	_data[i * FIELDS + _MOOD] = clampi(value, 0, MOOD_MAX)


## Consecutive days this person's mood has been low.
func low_days_of(i: int) -> int:
	return _data[i * FIELDS + _LOW_DAYS]


func set_low_days(i: int, days: int) -> void:
	_data[i * FIELDS + _LOW_DAYS] = maxi(0, days)


func trip_left(i: int) -> int:
	return _data[i * FIELDS + _TRIP_LEFT]


func trip_from(i: int) -> int:
	return _data[i * FIELDS + _TRIP_FROM]


func trip_total(i: int) -> int:
	return _data[i * FIELDS + _TRIP_TOTAL]


func add_stress(i: int, amount: int) -> void:
	var at := i * FIELDS + _STRESS
	var was := _data[at]
	var stress := clampi(was + amount, 0, STRESS_MAX)
	if (stress > ANGRY_OVER) != (was > ANGRY_OVER) or (stress >= UNEASY_FROM) != (was >= UNEASY_FROM):  # band_of differs
		_touch(i)
	_data[at] = stress
	if stress > 0:
		_active[i] = 1


## The room a goal means for this person, or NONE.
func goal_room(i: int) -> int:
	match goal_of(i):
		DEST_HOME:
			return home_of(i)
		DEST_AWAY:
			return NONE
		DEST_PARCEL:
			return _data[i * FIELDS + _OFFSET] - COURIER_BASE
		DEST_OUTING:
			var plan: Variant = outing_plans.get(id_at(i))
			return int((plan as PackedInt32Array)[OUT_ROOM]) if plan != null else home_of(i)
		DEST_LUNCH:
			if lunch_room.is_valid():
				var room: int = lunch_room.call(id_at(i))
				if room != LUNCH_AT_DESK:
					return room
	return work_of(i)


## The person's day plan for a clock day (a weekday WD1 to WD4, or WE) as [minute, destination] pairs in
## time order. A worker's weekend plan is empty; a resident's is a short outing. Derived, not stored.
func day_plan(i: int, day: int) -> Array[Array]:
	var plan: Array[Array] = []
	if work_of(i) == NONE:
		if home_of(i) != NONE and not (guest_home.is_valid() and guest_home.call(home_of(i))):  # a resident
			if day == Clock.WE:
				plan.append([WEEKEND_OUT, DEST_AWAY] as Array[int])
				plan.append([WEEKEND_BACK, DEST_HOME] as Array[int])
			else:
				plan.append([RESIDENT_OUT, DEST_AWAY] as Array[int])
				plan.append([RESIDENT_BACK, DEST_HOME] as Array[int])
		return plan
	if day == Clock.WE:
		return plan
	var arrive := ARRIVE + _data[i * FIELDS + _OFFSET]
	plan.append([arrive, DEST_WORK] as Array[int])
	plan.append([BREAK, DEST_BREAK] as Array[int])
	plan.append([BREAK + BREAK_LENGTH, DEST_WORK] as Array[int])
	plan.append([LUNCH, DEST_LUNCH] as Array[int])
	plan.append([LUNCH + LUNCH_LENGTH, DEST_WORK] as Array[int])
	plan.append([LEAVE, DEST_HOME] as Array[int])
	return plan


## The destination the day plan puts this person at, at a minute of a clock day. Before the first
## entry (and all weekend) a worker is away: DEST_HOME, which is outside the tower (NONE) for
## office workers. Break and lunch are the single seam for food rooms (#74): the break resolves to the work
## room in goal_room; lunch sends a walker to their lunch place (#83), anyone else stays at the desk.
func scheduled_goal(i: int, day: int, minute: int) -> int:
	return _goal_at(_data[i * FIELDS + _WORK], _data[i * FIELDS + _HOME], _data[i * FIELDS + _OFFSET], day, minute)


## scheduled_goal for a person's fields, without building a plan: this runs for every person who is due a look each minute (#427).
func _goal_at(work: int, home: int, offset: int, day: int, minute: int) -> int:
	# The same answer as the last entry of day_plan(i, day) at or before the minute, entry by entry in list order.
	var goal := DEST_HOME
	if work == NONE:
		if home != NONE and not (guest_home.is_valid() and guest_home.call(home)):  # a resident
			if day == Clock.WE:
				if WEEKEND_OUT <= minute:
					goal = DEST_AWAY
				if WEEKEND_BACK <= minute:
					goal = DEST_HOME
			else:
				if RESIDENT_OUT <= minute:
					goal = DEST_AWAY
				if RESIDENT_BACK <= minute:
					goal = DEST_HOME
		elif home != NONE and guest_goal.is_valid():
			var wanted: int = guest_goal.call(home, minute)
			if wanted >= 0:
				goal = wanted
		return goal
	if day == Clock.WE:
		return goal
	if ARRIVE + offset <= minute:
		goal = DEST_WORK
	if BREAK <= minute:
		goal = DEST_BREAK
	if BREAK + BREAK_LENGTH <= minute:
		goal = DEST_WORK
	if LUNCH <= minute:
		goal = DEST_LUNCH
	if LUNCH + LUNCH_LENGTH <= minute:
		goal = DEST_WORK
	if LEAVE <= minute:
		goal = DEST_HOME
	return goal


## The first minute after this one at which _goal_at can give a different answer, or _NO_MORE_TODAY: the times of the
## day plan's entries (the same ones _goal_at compares against). tests/test_people.gd checks the two agree.
func _next_change(work: int, home: int, offset: int, day: int, minute: int) -> int:
	var next := _NO_MORE_TODAY
	if work == NONE:
		if home != NONE and not (guest_home.is_valid() and guest_home.call(home)):
			next = _first_after(minute, next, WEEKEND_OUT if day == Clock.WE else RESIDENT_OUT)
			next = _first_after(minute, next, WEEKEND_BACK if day == Clock.WE else RESIDENT_BACK)
		elif home != NONE and guest_next.is_valid():
			next = mini(next, int(guest_next.call(home, minute)))
	elif day != Clock.WE:
		next = _first_after(minute, next, ARRIVE + offset)
		next = _first_after(minute, next, BREAK)
		next = _first_after(minute, next, BREAK + BREAK_LENGTH)
		next = _first_after(minute, next, LUNCH)
		next = _first_after(minute, next, LUNCH + LUNCH_LENGTH)
		next = _first_after(minute, next, LEAVE)
	return next


## best, or t when t is after minute and earlier than best.
static func _first_after(minute: int, best: int, t: int) -> int:
	return t if t > minute and t < best else best


## Called once per tick after the clock. When the minute of day changes, every worker's goal is
## set from the schedule (so a worker who moves in mid-day, or on a weekend, is placed correctly),
## and if the goal room differs from where they are a trip is requested. People without a work
## room keep their goal.
func tick(clock: Clock) -> void:
	var minute := clock.minute_of_day()
	if minute == _last_minute:
		return
	var day := clock.day_of_week()
	if minute < _last_minute or day != _wake_day:  # a new day, or the clock was set elsewhere: nobody's wake minute holds
		_wake.fill(0)
		_wake_day = day
	_last_minute = minute
	# Only people due a look are visited (#454), in index order as the full scan was. Someone settled (at the room their goal
	# means, or on a trip) is skipped until their plan next changes; anything that could unsettle them resets _wake to 0.
	var d := _data
	var wake := _wake
	var n := wake.size()
	for i in n:
		if wake[i] > minute:
			continue
		var b := i * FIELDS
		var work := d[b + _WORK]
		var home := d[b + _HOME]
		if work == NONE and home == NONE:
			wake[i] = _NO_MORE_TODAY
			continue
		var offset := d[b + _OFFSET]
		var goal: int
		var weekday_worker := work != NONE and day != Clock.WE
		if weekday_worker:  # _goal_at's chain for a weekday worker, inline: the exodus visits thousands of people in one minute
			goal = DEST_HOME
			var arrive := ARRIVE + offset
			if arrive <= minute:
				goal = DEST_WORK
			if BREAK <= minute:
				goal = DEST_BREAK
			if BREAK_END <= minute:
				goal = DEST_WORK
			if LUNCH <= minute:
				goal = DEST_LUNCH
			if LUNCH_END <= minute:
				goal = DEST_WORK
			if LEAVE <= minute:
				goal = DEST_HOME
		else:
			goal = _goal_at(work, home, offset, day, minute)
		var plan: Variant = null
		if not outing_plans.is_empty():  # an outing plan (#713) takes the goal from its start to its end minute
			plan = outing_plans.get(d[b + _ID])
			if plan != null:
				var span: PackedInt32Array = plan
				if minute >= span[OUT_END]:
					outing_plans.erase(d[b + _ID])
					plan = null
				elif minute >= span[OUT_START]:
					goal = DEST_OUTING
		if goal != d[b + _GOAL]:
			d[b + _GOAL] = goal
			_touch(i)
		var room := home if goal == DEST_HOME else (NONE if goal == DEST_AWAY else (goal_room(i) if goal == DEST_LUNCH or goal == DEST_OUTING else work))
		var settled := room == d[b + _LOCATION]
		if not settled:
			if d[b + _TRIP] != TRIP_IDLE:
				settled = true
			elif d[b + _TRIP_LEFT] == 0:
				d[b + _TRIP] = TRIP_REQUESTED
				_touch(i)
				_active[i] = 1
				trip_requests.append(d[b + _ID])
				settled = true
		if not settled:
			wake[i] = 0
		elif weekday_worker:  # _next_change's weekday worker branch, inline
			var next := _NO_MORE_TODAY
			var t := ARRIVE + offset
			if t > minute and t < next:
				next = t
			if BREAK > minute and BREAK < next:
				next = BREAK
			if BREAK_END > minute and BREAK_END < next:
				next = BREAK_END
			if LUNCH > minute and LUNCH < next:
				next = LUNCH
			if LUNCH_END > minute and LUNCH_END < next:
				next = LUNCH_END
			if LEAVE > minute and LEAVE < next:
				next = LEAVE
			wake[i] = next
		else:
			wake[i] = _next_change(work, home, offset, day, minute)
		if plan != null and wake[i] > minute:  # look again when the outing starts, or ends
			var span: PackedInt32Array = plan
			var edge: int = span[OUT_START] if span[OUT_START] > minute else span[OUT_END]
			if edge < wake[i]:
				wake[i] = edge


## Sets a person's outing plan (#713) and has tick() look at them again. Called by Outings.
func plan_outing(i: int, start: int, end: int, room: int, kind: int) -> void:
	outing_plans[_data[i * FIELDS + _ID]] = PackedInt32Array([start, end, room, kind])
	_wake[i] = 0


## True when the person has an outing plan (pending or under way).
func has_outing_plan(i: int) -> bool:
	return outing_plans.has(_data[i * FIELDS + _ID])


## The plan [start, end, room, kind] of the person with this id, or empty: the diary's hook (#713).
func outing_of(person_id: int) -> PackedInt32Array:
	return outing_plans.get(person_id, PackedInt32Array())


## Sets a person's trip state, keeping the riding count and the derived skip marks current (#454). Anything that changes
## where a person is or whether they are travelling goes through here, so tick() looks at them again.
func _set_trip(i: int, state: int) -> void:
	var at := i * FIELDS + _TRIP
	if _data[at] == TRIP_RIDING:
		_riding -= 1
	if state == TRIP_RIDING:
		_riding += 1
	_data[at] = state
	_touch(i)
	_wake[i] = 0
	_active[i] = 1


## Routing seam: marks a requested trip as under way (the person is between rooms).
func start_trip(i: int, minutes: int = 1) -> void:
	_data[i * FIELDS + _TRIP_FROM] = location_of(i)
	_set_trip(i, TRIP_MOVING)
	_data[i * FIELDS + _TRIP_LEFT] = minutes
	_data[i * FIELDS + _TRIP_TOTAL] = minutes
	_data[i * FIELDS + _TRIP_LEG] = 0
	_data[i * FIELDS + _LOCATION] = NONE  # _set_trip above touched them


func trip_leg(i: int) -> int:
	return _data[i * FIELDS + _TRIP_LEG]


## Trips seam: the person walks the stretch of the route starting at leg for minutes.
func set_segment(i: int, leg: int, minutes: int) -> void:
	_set_trip(i, TRIP_MOVING)
	_data[i * FIELDS + _TRIP_LEG] = leg
	_data[i * FIELDS + _TRIP_LEFT] = minutes
	_data[i * FIELDS + _TRIP_TOTAL] = minutes


## Trips seam: the person waits for or rides the elevator leg.
func set_riding(i: int, leg: int) -> void:
	_set_trip(i, TRIP_RIDING)
	_data[i * FIELDS + _TRIP_LEG] = leg
	_data[i * FIELDS + _TRIP_LEFT] = 0


## Routing seam: the person arrives at their goal room.
func finish_trip(i: int) -> void:
	_set_trip(i, TRIP_IDLE)
	_data[i * FIELDS + _TRIP_LEFT] = 0
	_data[i * FIELDS + _TRIP_TOTAL] = 0
	_data[i * FIELDS + _TRIP_LEG] = 0
	_data[i * FIELDS + _LOCATION] = goal_room(i)


## Trips seam: the person spends one minute of the trip. Returns the minutes left.
func spend_trip_minute(i: int) -> int:
	var at := i * FIELDS + _TRIP_LEFT
	var left := maxi(0, _data[at] - 1)
	_data[at] = left
	return left


## Trips seam: the person gives up the requested trip and stays where they are; the retry
## waits cooldown minutes.
func give_up_trip(i: int, cooldown: int) -> void:
	if trip_state(i) != TRIP_REQUESTED:  # mid-trip (elevator lost): back to the room they left
		_data[i * FIELDS + _LOCATION] = trip_from(i)
	_set_trip(i, TRIP_IDLE)
	_active[i] = 1
	_data[i * FIELDS + _TRIP_LEFT] = cooldown
	_data[i * FIELDS + _TRIP_TOTAL] = 0
	_data[i * FIELDS + _TRIP_LEG] = 0


## How many people are waiting for or riding an elevator.
func riding_count() -> int:
	return _riding


## Indices of the people waiting for or riding an elevator, ascending.
func rider_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	if _riding == 0:
		return out
	var d := _data
	var b := _TRIP
	var n := d.size()
	while b < n:
		if d[b] == TRIP_RIDING:
			out.append((b - _TRIP) / FIELDS)
		b += FIELDS
	return out


## Indices, ascending, of the people whose trip is requested and not yet started: those Trips starts at the next minute.
func requested_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	var d := _data
	var b := _TRIP
	var n := d.size()
	while b < n:
		if d[b] == TRIP_REQUESTED:
			out.append((b - _TRIP) / FIELDS)
		b += FIELDS
	return out


## Indices, ascending, of everyone Trips has something to do for this minute: anyone on a trip, anyone with stress to shed
## or a retry cooldown to count down. The rest are idle at no stress, for whom a minute changes nothing (#454).
func active_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	var flags := _active
	for i in flags.size():
		if flags[i] != 0:
			out.append(i)
	return out


## Trips seam: an idle person's minute: the retry cooldown counts down and stress eases by recovery. The same as cool_down and
## add_stress(-recovery), and it drops the person from active_indices once there is nothing left to ease.
func recover_idle(i: int, recovery: int) -> void:
	var b := i * FIELDS
	var left := maxi(0, _data[b + _TRIP_LEFT] - 1)
	var was := _data[b + _STRESS]
	var stress := clampi(was - recovery, 0, STRESS_MAX)
	if (was >= UNEASY_FROM) != (stress >= UNEASY_FROM) or (was > ANGRY_OVER) != (stress > ANGRY_OVER):
		_touch(i)  # the view draws the band
	_data[b + _TRIP_LEFT] = left
	_data[b + _STRESS] = stress
	if left == 0 and stress == 0:
		_active[i] = 0


## Trips seam: one pass over the active people for a minute. Each idle person takes recover_idle(recovery) here, in the
## loop, and the others (requested, moving, riding) come back as indices in ascending order, for Trips to move (#638).
func idle_minute(recovery: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in _active.size():
		if _active[i] == 0:
			continue
		var b := i * FIELDS
		if _data[b + _TRIP] != TRIP_IDLE:
			out.append(i)
			continue
		var left := maxi(0, _data[b + _TRIP_LEFT] - 1)
		var was := _data[b + _STRESS]
		var stress := clampi(was - recovery, 0, STRESS_MAX)
		if (was >= UNEASY_FROM) != (stress >= UNEASY_FROM) or (was > ANGRY_OVER) != (stress > ANGRY_OVER):
			_touch(i)  # the view draws the band
		_data[b + _TRIP_LEFT] = left
		_data[b + _STRESS] = stress
		if left == 0 and stress == 0:
			_active[i] = 0
	return out


## Trips seam: counts an idle retry cooldown down.
func cool_down(i: int) -> void:
	_data[i * FIELDS + _TRIP_LEFT] = maxi(0, trip_left(i) - 1)


## Flat ints for hashing and saving: next id, last minute, count, then the people.
func state_ints() -> Array[int]:
	var ints: Array[int] = [_next_id, _last_minute, count()]
	ints.append_array(Array(_data))
	return ints


static func valid_ints(ints: Array) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	if ints.size() < 3 or ints[0] < 0 or ints[1] < -1 or ints[1] >= Clock.MINUTES_PER_DAY or ints[2] < 0:
		return false
	if ints.size() != 3 + FIELDS * ints[2] or ints[0] < ints[2]:
		return false
	var previous_id := -1
	for p in ints[2]:
		var b: int = 3 + p * FIELDS
		if ints[b + _ID] <= previous_id or ints[b + _ID] >= ints[0]:
			return false
		previous_id = ints[b + _ID]
		if ints[b + _GOAL] < DEST_HOME or ints[b + _GOAL] > DEST_OUTING or ints[b + _TRIP] < TRIP_IDLE or ints[b + _TRIP] > TRIP_RIDING:
			return false
		if ints[b + _OFFSET] < 0 or (ints[b + _OFFSET] > ARRIVAL_SPREAD and (ints[b + _HOME] != NONE or ints[b + _WORK] != NONE)) or ints[b + _STRESS] < 0 or ints[b + _STRESS] > STRESS_MAX:
			return false
		if ints[b + _MOOD] < 0 or ints[b + _MOOD] > MOOD_MAX or ints[b + _LOW_DAYS] < 0:
			return false
		if ints[b + _TRIP_LEFT] < 0 or ints[b + _TRIP_TOTAL] < 0 or ints[b + _TRIP_LEG] < 0:
			return false
		for field in [_HOME, _WORK, _LOCATION, _TRIP_FROM]:
			if ints[b + field] < NONE:
				return false
	return true


func load_ints(ints: Array) -> void:
	_next_id = ints[0]
	_last_minute = ints[1]
	_data = PackedInt64Array()
	trip_requests.clear()
	for i in range(3, ints.size()):
		_data.append(ints[i])
	_rebuild_index()
