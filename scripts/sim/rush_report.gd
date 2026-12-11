class_name RushReport
extends RefCounted
## The rush-hour report card (#582): for each rush that happened (morning, lunch, evening; none at weekends), the riders,
## average wait, worst wait and "gave up" count per elevator shaft, ranked worst first, set against the same rush on the
## previous day of the same type. Integers only, no randomness.
##
## "Gave up" is a real sim event, counted once per wait: a rider in a hall queue whose stress reaches GIVE_UP_STRESS
## (the wait has beaten their patience), or whose queue is dropped without boarding (the shaft was bulldozed or the
## floor stopped being a stop). It changes nothing for the rider; the report only counts it.
##
## Cheap by design: counters move at the events (a rider joins a queue, boards, leaves) and at the rush's end, never by a
## scan of the tower. Nothing is tracked outside a rush. Rooms, Cars and Trips call in; saved and hashed with the tower.
##
## Saved ints: serial, active period, active day serial, minute now, then the counters per shaft (count, then shaft id,
## riders, wait sum, worst wait, stress sum, gave up), the riders in a hall queue now (count, then person, shaft, joined
## at, gave up), and the previous rushes (count, then key, shaft count, then per shaft: shaft, riders, wait sum).

const RushScript := preload("res://scripts/sim/rush.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")

const MIN_RIDERS := 5  ## A shaft with fewer riders than this in a rush is left off the card.
const WORST_SHOWN := 3  ## The card ranks this many shafts, worst average wait first.
const RED_STRESS := PeopleScript.ANGRY_OVER  ## The card pops up when the worst shaft's average stress is over this.
const GIVE_UP_STRESS := 200  ## A queued rider at or above this stress has given up on the lift (the angry band starts at 120).
const REPORT_AT_WEEKENDS := false  ## No office rush at weekends: only weekdays are reported.
const TENTHS := 10  ## Averages are kept in tenths of a minute.
const MINUTES_PER_DAY := ClockScript.MINUTES_PER_DAY
const DAYS_PER_QUARTER := ClockScript.DAYS_PER_QUARTER
const QUARTERS_PER_YEAR := ClockScript.QUARTERS_PER_YEAR
const WEEKEND_DAY := ClockScript.WE
const NO_PREVIOUS := -1  ## A line with nothing to compare to.
const WAIT_CAP := 1023  ## Largest average wait a log entry can carry, in minutes.

# Counter layout, per shaft.
const RIDERS := 0
const WAIT_SUM := 1
const WAIT_MAX := 2
const STRESS_SUM := 3
const GAVE_UP := 4

var serial: int = 0  ## Reports finished so far; the view pops a card when this moves.
var last: Dictionary = {}  ## The latest report (derived, not saved): see _finish.

var _people: RefCounted = null
var _messages: RefCounted = null
var _active: int = 0  ## The clock period of the rush being counted, 0 when none.
var _active_day: int = 0  ## Day serial of the rush being counted.
var _now: int = 0  ## Absolute minute of the latest tick of the rush.
var _counters: Dictionary = {}  ## shaft id -> [riders, wait sum, worst wait, stress sum, gave up]
var _queued: Dictionary = {}  ## person id -> [shaft id, minute joined, gave up flag] while a rush is on
var _previous: Dictionary = {}  ## key -> {shaft id -> [riders, wait sum]}: the last rush of that kind that had riders


func _init(people: RefCounted = null, messages: RefCounted = null) -> void:
	_people = people
	_messages = messages


## True while a rush is being counted.
func is_active() -> bool:
	return _active != 0


## The rush of a clock period as 0 (morning), 1 (lunch) or 2 (evening), or -1 for none.
static func rush_index(period: int) -> int:
	match period:
		RushScript.MORNING:
			return 0
		RushScript.LUNCH:
			return 1
		RushScript.EVENING:
			return 2
	return -1


## The comparison key of a rush: its kind, split by weekday and weekend.
static func key_of(period: int, weekend: bool) -> int:
	return (3 if weekend else 0) + rush_index(period)


## Called once per tick after the clock has advanced: starts a rush (counters reset), and finishes the one that ended.
func tick(clock: Object, at_tick: int) -> void:
	var period: int = clock.period()
	var day: int = ((clock.year() - 1) * QUARTERS_PER_YEAR + clock.quarter() - 1) * DAYS_PER_QUARTER + clock.day_of_week()
	if _active != 0 and (period != _active or day != _active_day):
		_finish(_active_day % DAYS_PER_QUARTER == WEEKEND_DAY, at_tick)
	if _active == 0 and RushScript.is_rush(period) and (REPORT_AT_WEEKENDS or clock.is_weekday()):
		_active = period
		_active_day = day
		_counters = {}
		_queued = {}
	if _active != 0:
		_now = day * MINUTES_PER_DAY + clock.minute_of_day()


## A person joined a hall queue.
func on_join(person_id: int, shaft_id: int) -> void:
	if _active != 0:
		_queued[person_id] = [shaft_id, _now, 0]


## A person boarded a car from a hall queue: counts the ride, the wait and their stress.
func on_board(person_id: int) -> void:
	if _active == 0 or not _queued.has(person_id):
		return
	var entry: Array = _queued[person_id]
	_queued.erase(person_id)
	var counter := _counter(entry[0])
	var wait := maxi(0, _now - int(entry[1]))
	counter[RIDERS] += 1
	counter[WAIT_SUM] += wait
	counter[WAIT_MAX] = maxi(counter[WAIT_MAX], wait)
	if _people != null:
		var i: int = _people.index_of(person_id)
		if i != -1:
			counter[STRESS_SUM] += _people.stress_of(i)


## A person left a hall queue without boarding: they gave up, unless they already had.
func on_leave(person_id: int) -> void:
	if _active == 0 or not _queued.has(person_id):
		return
	var entry: Array = _queued[person_id]
	_queued.erase(person_id)
	if entry[2] == 0:
		_counter(entry[0])[GAVE_UP] += 1


## A queued person's stress after this minute: at GIVE_UP_STRESS they have given up on the lift.
func on_stress(person_id: int, stress: int) -> void:
	if stress < GIVE_UP_STRESS or not _queued.has(person_id):
		return
	var entry: Array = _queued[person_id]
	if entry[2] == 0:
		entry[2] = 1
		_counter(entry[0])[GAVE_UP] += 1


func _counter(shaft_id: int) -> Array:
	if not _counters.has(shaft_id):
		_counters[shaft_id] = [0, 0, 0, 0, 0]
	return _counters[shaft_id]


## Closes the rush: ranks the shafts, compares with the last rush of the same kind, logs it and bumps the serial.
## A rush nobody rode in or gave up on leaves no report and does not replace the comparison.
func _finish(weekend: bool, at_tick: int) -> void:
	var period := _active
	_active = 0
	_queued = {}
	var riders := 0
	var gave_up := 0
	var rows: Array = []
	var summary: Dictionary = {}
	var key := key_of(period, weekend)
	var before: Dictionary = _previous.get(key, {})
	for shaft_id: int in _counters:
		var c: Array = _counters[shaft_id]
		riders += c[RIDERS]
		gave_up += c[GAVE_UP]
		if c[RIDERS] > 0:
			summary[shaft_id] = [c[RIDERS], c[WAIT_SUM]]
		if c[RIDERS] < MIN_RIDERS:
			continue
		var prior: Array = before.get(shaft_id, [])
		rows.append({
			"shaft": shaft_id, "riders": c[RIDERS], "avg_wait": c[WAIT_SUM] * TENTHS / c[RIDERS], "worst_wait": c[WAIT_MAX],
			"gave_up": c[GAVE_UP], "avg_stress": c[STRESS_SUM] / c[RIDERS],
			"previous": prior[1] * TENTHS / prior[0] if not prior.is_empty() and prior[0] >= MIN_RIDERS else NO_PREVIOUS,
		})
	_counters = {}
	if riders == 0 and gave_up == 0:
		return
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["avg_wait"] > b["avg_wait"] or (a["avg_wait"] == b["avg_wait"] and a["shaft"] < b["shaft"]))
	if rows.size() > WORST_SHOWN:
		rows.resize(WORST_SHOWN)
	var red: bool = not rows.is_empty() and rows[0]["avg_stress"] > RED_STRESS
	_previous[key] = summary
	serial += 1
	last = {"serial": serial, "period": period, "weekend": weekend, "riders": riders, "gave_up": gave_up, "red": red, "compared": not before.is_empty(), "lines": rows}
	if _messages != null:
		var worst_shaft: int = rows[0]["shaft"] if not rows.is_empty() else 0
		var worst_wait: int = rows[0]["avg_wait"] / TENTHS if not rows.is_empty() else 0
		_messages.add(at_tick, MessagesScript.RUSH_REPORT, pack_a(period, worst_shaft), pack_b(worst_wait, gave_up))


## A log entry's two ints: a holds the rush period and the worst shaft, b the worst shaft's average wait in minutes and
## the riders who gave up in all.
static func pack_a(period: int, worst_shaft: int) -> int:
	return period + 8 * worst_shaft


static func pack_b(avg_wait_minutes: int, gave_up: int) -> int:
	return mini(avg_wait_minutes, WAIT_CAP) + (WAIT_CAP + 1) * gave_up


## [period, worst shaft id (0 for none), average wait in minutes, riders who gave up].
static func unpack(a: int, b: int) -> Array[int]:
	return [a % 8, a / 8, b % (WAIT_CAP + 1), b / (WAIT_CAP + 1)] as Array[int]


## The state as ints, see the header.
func state_ints() -> Array[int]:
	var out: Array[int] = [serial, _active, _active_day, _now]
	var ids: Array = _counters.keys()
	ids.sort()
	out.append(ids.size())
	for id: int in ids:
		var c: Array = _counters[id]
		out.append_array([id, c[RIDERS], c[WAIT_SUM], c[WAIT_MAX], c[STRESS_SUM], c[GAVE_UP]] as Array[int])
	var waiting: Array = _queued.keys()
	waiting.sort()
	out.append(waiting.size())
	for id: int in waiting:
		var q: Array = _queued[id]
		out.append_array([id, q[0], q[1], q[2]] as Array[int])
	var keys: Array = _previous.keys()
	keys.sort()
	out.append(keys.size())
	for key: int in keys:
		var shafts: Array = _previous[key].keys()
		shafts.sort()
		out.append_array([key, shafts.size()] as Array[int])
		for id: int in shafts:
			out.append_array([id, _previous[key][id][0], _previous[key][id][1]] as Array[int])
	return out


## The same for the state hash: empty while nothing has been counted, so a tower with no lift riders hashes as before.
func hash_ints() -> Array[int]:
	if serial == 0 and _counters.is_empty() and _queued.is_empty() and _previous.is_empty():
		return [] as Array[int]
	return state_ints()


## A tower that has seen no rush: serial 0, none active, nothing counted, queued or remembered.
static func rest_ints() -> Array[int]:
	return [0, 0, 0, 0, 0, 0, 0] as Array[int]


## True when ints have the saved shape: all integers, with every count matching the length.
static func valid_ints(ints: Variant) -> bool:
	if not ints is Array:
		return false
	var a: Array = ints
	for value: Variant in a:
		if typeof(value) != TYPE_INT:
			return false
	if a.size() < 7 or a[0] < 0 or a[1] < 0 or a[1] > 6 or a[2] < 0 or a[3] < 0:
		return false
	var at := 4
	for width: int in [6, 4]:
		var n: int = a[at]
		if n < 0 or at + 1 + n * width >= a.size():
			return false
		at += 1 + n * width
	var kinds: int = a[at]
	at += 1
	if kinds < 0:
		return false
	for _k in kinds:
		if at + 2 > a.size() or a[at + 1] < 0 or at + 2 + a[at + 1] * 3 > a.size():
			return false
		at += 2 + a[at + 1] * 3
	return at == a.size()


## Loads ints that passed valid_ints.
func load_ints(ints: Array) -> void:
	serial = ints[0]
	_active = ints[1]
	_active_day = ints[2]
	_now = ints[3]
	_counters = {}
	_queued = {}
	_previous = {}
	last = {}
	var at := 4
	var n: int = ints[at]
	at += 1
	for _i in n:
		_counters[ints[at]] = [ints[at + 1], ints[at + 2], ints[at + 3], ints[at + 4], ints[at + 5]]
		at += 6
	n = ints[at]
	at += 1
	for _i in n:
		_queued[ints[at]] = [ints[at + 1], ints[at + 2], ints[at + 3]]
		at += 4
	n = ints[at]
	at += 1
	for _i in n:
		var shafts: Dictionary = {}
		var key: int = ints[at]
		var count: int = ints[at + 1]
		at += 2
		for _j in count:
			shafts[ints[at]] = [ints[at + 1], ints[at + 2]]
			at += 3
		_previous[key] = shafts
