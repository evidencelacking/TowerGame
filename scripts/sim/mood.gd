class_name Mood
extends RefCounted
## Mood (12.2): each person has a mood from 0 to 100 (People, saved) that moves once a day, at the
## rest-period evaluation, toward a target the day's conditions give. The target is BASE plus a
## list of factors, each a (reason, change) pair:
##   TRAVEL  their current travel stress (elevator and stair waits, walking), up to -TRAVEL_MAX
##   NOISE   noise at their room, -NOISE_PER_LEVEL a level up to -NOISE_MAX
##   GRADE   their room's grade: A lifts, C drags (offices, condos and hotel rooms)
##   CROWD   many people on their floor at once, -CROWD_PER_STEP for each CROWD_STEP over CROWD_FREE,
##           capped at CROWD_MAX; lobby and sky-lobby floors are never counted as crowded
##   EVENT   a fire or a threat since the last evaluation, felt only by people who were inside the
##           tower while it happened (the shock and who felt it are saved, then cleared)
## A day moves the mood at most STEP points. A mood below LOW_BELOW is a low day; LEAVE_DAYS in
## a row make the household give notice, but only if the room is already at a failing grade (C):
## mood alone never evicts a tenant the evaluation keeps (Evaluation.evaluate_moods). A room whose occupants average HIGH_FROM or more brings friends from
## further away (Evaluation). All values are unverified and tunable. Integers only.

const PeopleScript := preload("res://scripts/sim/people.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const GradesScript := preload("res://scripts/sim/grades.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const NoiseScript := preload("res://scripts/sim/noise.gd")
const SynergyScript := preload("res://scripts/sim/synergy.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const EvalTablesScript := preload("res://scripts/sim/eval_tables.gd")
const ChildCareScript := preload("res://scripts/sim/child_care.gd")

const REASON_TRAVEL := 0
const REASON_NOISE := 1
const REASON_GRADE := 2
const REASON_CROWD := 3
const REASON_EVENT := 4
const REASON_NEIGHBOURS := 5  ## Gyms, daycares, clinics, nightclubs nearby (synergy.gd).
const REASON_RENTER := 6  ## Renting rather than owning (#379).
const REASON_CARE := 7  ## Assisted living with no clinic or medical center within reach (#378).
const REASON_DISTRICT := 8  ## The room is in a district (#295, districts.gd).
const REASON_PARCELS := 9  ## A parcel room takes the room's parcels (#606, parcels.gd).
const REASON_CHILDCARE := 10  ## A child at home has no school or daycare place (#370, childcare.gd).
const REASON_NAMES: Array[String] = ["travel waits", "noise", "room grade", "crowding", "a fire or threat", "neighbours", "renting", "no clinic nearby", "district", "parcels collected", "a child with no school place"]

const BASE := 100
const TRAVEL_MAX := 50  ## Travel stress at STRESS_MAX costs this much.
const NOISE_PER_LEVEL := 8
const NOISE_MAX := 24
const CARE_BONUS := 10  ## Assisted living with a clinic or medical center in reach (#378, a bonus not a requirement, owner 2026-12-17; tunable).
const RENTER_PENALTY := 5  ## An apartment's mood baseline sits this far under a condo's.
const GRADE_A_BONUS := 5
const GRADE_C_PENALTY := 25
const CROWD_FREE := 40  ## People located on a floor before it feels crowded.
const CROWD_STEP := 10
const CROWD_PER_STEP := 5
const CROWD_MAX := 20
const FIRE_SHOCK := 25
const THREAT_SHOCK := 15
const STEP := 8  ## Most a mood moves in one day.
const LOW_BELOW := 35
const LEAVE_DAYS := 5
var leave_days: int = LEAVE_DAYS  ## Difficulty (#639): tenant patience applied. Set by Tower, not saved.
const HIGH_FROM := 85  ## A room averaging this or more has happy tenants.
const FRIEND_REACH_BONUS := 6  ## Extra cells a happy room's friend may come from.

## The worst event shock since the last evaluation. Saved.
var shock: int = 0
## The tower's districts (#295), set by Tower: a room in one lifts the mood of its people. Not saved here.
var districts: RefCounted = null
## The parcel room (#606), set by Tower: a tenant room it serves gains ParcelsScript.MOOD_BONUS. Not saved here.
var parcels: RefCounted = null
## Homes (room ids) with a child that has no school or daycare place (ChildCare), set by Tower before each update. Not saved.
var unplaced_homes: Dictionary = {}
var step_pct: int = 100  ## Difficulty (#380): percent of STEP. Set by Tower, not saved.
## Ids of the people who were inside the tower while an event was on since the last evaluation. Saved.
var _shocked: Array[int] = []
## The same ids as keys, so membership is one lookup (#448). Derived: rebuilt on load, cleared with the array. It
## holds the first _set_n ids of _shocked (settle() makes the rest).
var _shocked_set: Dictionary = {}
var _set_n: int = 0
## Who was inside at a shock after the first, not yet merged into _shocked. A shock only reads who is inside on its own
## tick; the merge (a lookup per person) is left to settle(), which every reader of _shocked runs first, so the tick of
## a fire's shock does not also pay for it (#459). Derived: always empty when saved, cleared with the array.
var _pending: Array[int] = []
var _pending_at: int = 0  ## How many of _pending are merged already.
const SETTLE_CHUNK := 250  ## Most ids a tick's settle() handles; a reader's settle(true) takes the rest.


## Records an event shock (the larger of today's shocks counts) against everyone inside the tower now.
func note_event(amount: int, people: PeopleScript) -> void:
	shock = maxi(shock, amount)
	settle(true)
	var inside := people.inside_ids()
	if _shocked.is_empty():  # the first shock of a spell: everyone inside is new (ids are unique), so the list is taken whole
		_shocked = inside
	else:
		_pending = inside


## Makes _shocked_set and _shocked what they would be had every shock been merged on its own tick. Tower runs it every
## tick for a limited number of ids (all = false), so a shock's merge is spread over the ticks after it and returns at
## once when there is nothing to do; everything that reads the list or the keys runs it first with all = true, so
## no result changes.
func settle(all: bool = true) -> void:
	var budget := 1 << 30 if all else SETTLE_CHUNK
	var n := _shocked.size()
	while _set_n < n and budget > 0:
		_shocked_set[_shocked[_set_n]] = true
		_set_n += 1
		budget -= 1
	if _set_n < n:
		return
	var m := _pending.size()
	while _pending_at < m and budget > 0:
		var id := _pending[_pending_at]
		_pending_at += 1
		budget -= 1
		if not _shocked_set.has(id):
			_shocked_set[id] = true
			_shocked.append(id)
			_set_n += 1
	if _pending_at >= m and m > 0:
		_pending = []
		_pending_at = 0


## The room whose conditions a person lives in: where they work, else where they live.
static func room_of(people: PeopleScript, i: int) -> int:
	return people.work_of(i) if people.work_of(i) != PeopleScript.NONE else people.home_of(i)


## People currently located on each floor: floor -> count. Lobby and sky-lobby floors are left out
## (they are busy by design, so they never count as crowded).
## rows may be the caller's own people.eval_rows() when it already holds one that nothing has changed since.
static func floor_counts(people: PeopleScript, grid: GridScript, floors: FloorsScript, shared_rows: PackedInt64Array = PackedInt64Array()) -> Dictionary:
	var by_room := {}  # location room -> how many people are in it
	var rows := shared_rows if not shared_rows.is_empty() else people.eval_rows()
	var b := 6
	var n := rows.size()
	while b < n:
		var here := int(rows[b])
		if here != PeopleScript.NONE:
			by_room[here] = int(by_room.get(here, 0)) + 1
		b += PeopleScript.EVAL_ROW
	var counts := {}
	for here: int in by_room:  # one run lookup per room, not per person (#452)
		var run := grid.run_of(here)
		if not run.is_empty() and not floors.is_lobby_floor(run[0]):
			counts[run[0]] = counts.get(run[0], 0) + by_room[here]
	return counts


## The factors of person i that depend only on their room, as [reason, change] pairs in a fixed order:
## noise, grade, neighbours, crowding. tables (EvalTables) supplies the rooms that are synergy sources and
## memoises the answer per room; pass it only while counts and the tower stay as they are.
func _room_terms(rooms: RoomsScript, grid: GridScript, grades: GradesScript, people: PeopleScript, counts: Dictionary, room: int, tables: EvalTablesScript) -> Array[Array]:
	if tables != null and tables.terms.has(room):
		return tables.terms[room]
	var found: Array[Array] = []
	if room != PeopleScript.NONE and rooms.kind_of(room) != "":
		var noise := mini(NoiseScript.noise_at(grid, rooms, room) * NOISE_PER_LEVEL, NOISE_MAX)
		if noise > 0:
			found.append([REASON_NOISE, -noise])
		var grade := grades.grade(rooms, people, room)
		if grade == GradesScript.GRADE_A:
			found.append([REASON_GRADE, GRADE_A_BONUS])
		elif grade == GradesScript.GRADE_C:
			found.append([REASON_GRADE, -GRADE_C_PENALTY])
		var run := grid.run_of(room)
		if rooms.kind_of(room) == "apartment":
			found.append([REASON_RENTER, -RENTER_PENALTY])
		if not run.is_empty():
			var others: Array = tables.others if tables != null else SynergyScript.others_of(grid, rooms)
			var nearby := SynergyScript.mood_delta("condo" if CatalogueScript.is_rental(rooms.kind_of(room)) else rooms.kind_of(room), run, others)  # neighbours treat a rented home as a condo
			if rooms.kind_of(room) == "assisted" and SynergyScript.has_care(run, others):
				found.append([REASON_CARE, CARE_BONUS])
			if unplaced_homes.has(room):
				found.append([REASON_CHILDCARE, -ChildCareScript.MOOD_PENALTY])
			if nearby != 0:
				found.append([REASON_NEIGHBOURS, nearby])
			if parcels != null and parcels.is_served(room):
				found.append([REASON_PARCELS, parcels.MOOD_BONUS])
			if districts != null and districts.has_room(room):
				found.append([REASON_DISTRICT, districts.mood_bonus(room)])
			var over: int = counts.get(run[0], 0) - CROWD_FREE
			if over > 0:
				found.append([REASON_CROWD, -mini(over / CROWD_STEP * CROWD_PER_STEP, CROWD_MAX)])
	if tables != null:
		tables.terms[room] = found
	return found


## What the layout alone gives a room's people, summed (#455): the noise, renting and neighbour terms of _room_terms, and the
## floor its run is on (_NO_FLOOR when it has none). They read only the room's kind and run, the noise levels and the
## rooms that are a source (tables.others), so they are kept per room while the grid, the room list and those sources stay
## as they are, and every evaluation after the first on a layout skips them.
const _NO_FLOOR := -1099511627776
const _NOT_A_ROOM := -2199023255552
var _static_key: Array[int] = []
var _static_others: Array = []
var _static_sums: Dictionary = {}  ## Room id -> that sum.
var _static_floors: Dictionary = {}  ## Room id -> floor of its run, or _NO_FLOOR.


func _keep_static(rooms: RoomsScript, grid: GridScript, others: Array) -> void:
	var key: Array[int] = [grid.get_instance_id(), grid.revision, rooms.get_instance_id(), rooms.layout_revision]
	if key != _static_key or others != _static_others:
		_static_key = key
		_static_others = others
		_static_sums = {}
		_static_floors = {}


## Fills the kept layout terms for every room ahead of the evaluation's mood step (Tower.evaluate_step 0), so the first
## evaluation after the layout changes does not pay for them on top of its own work. Changes no result.
func warm(rooms: RoomsScript, grid: GridScript) -> void:
	var others := SynergyScript.others_of(grid, rooms)
	_keep_static(rooms, grid, others)
	for room in rooms.room_ids():
		_static_entry(rooms, grid, room, others)


func _static_entry(rooms: RoomsScript, grid: GridScript, room: int, others: Array) -> void:
	if _static_sums.has(room):
		return
	var kind := rooms.kind_of(room)
	var kept := 0
	var floor_number := _NO_FLOOR
	if kind != "":
		kept -= mini(NoiseScript.noise_at(grid, rooms, room) * NOISE_PER_LEVEL, NOISE_MAX)
		var run := grid.run_of(room)
		if kind == "apartment":
			kept -= RENTER_PENALTY
		if not run.is_empty():
			floor_number = run[0]
			kept += SynergyScript.mood_delta("condo" if CatalogueScript.is_rental(kind) else kind, run, others)
			if kind == "assisted" and SynergyScript.has_care(run, others):
				kept += CARE_BONUS
	else:
		floor_number = _NOT_A_ROOM  # not a room: no terms at all
	_static_sums[room] = kept
	_static_floors[room] = floor_number


## The sum of _room_terms' changes for a room (the same ints, added in a different order), without building the list.
func _room_sum(rooms: RoomsScript, grid: GridScript, grades: GradesScript, people: PeopleScript, counts: Dictionary, room: int, tables: EvalTablesScript) -> int:
	if room == PeopleScript.NONE:
		return 0
	_static_entry(rooms, grid, room, tables.others)
	var floor_number: int = _static_floors[room]
	if floor_number == _NOT_A_ROOM:
		return 0
	var sum: int = _static_sums[room]
	var grade := grades.grade(rooms, people, room)
	if grade == GradesScript.GRADE_A:
		sum += GRADE_A_BONUS
	elif grade == GradesScript.GRADE_C:
		sum -= GRADE_C_PENALTY
	if floor_number != _NO_FLOOR:
		if parcels != null and parcels.is_served(room):
			sum += parcels.MOOD_BONUS
		if districts != null and districts.has_room(room):
			sum += districts.mood_bonus(room)
		if unplaced_homes.has(room):
			sum -= ChildCareScript.MOOD_PENALTY
		var over: int = counts.get(floor_number, 0) - CROWD_FREE
		if over > 0:
			sum -= mini(over / CROWD_STEP * CROWD_PER_STEP, CROWD_MAX)
	return sum


func _shocked_has(id: int, tables: EvalTablesScript) -> bool:
	if tables != null:
		return tables.shocked.has(id)
	settle()
	return _shocked_set.has(id)


## The factors on person i as [reason, change] pairs (changes are not zero), worst first.
## counts is floor_counts (pass it in so a whole tower shares one pass). tables is optional (see _room_terms).
func factors(rooms: RoomsScript, grid: GridScript, grades: GradesScript, people: PeopleScript, counts: Dictionary, i: int, tables: EvalTablesScript = null) -> Array[Array]:
	var found: Array[Array] = []
	var travel := mini(people.stress_of(i) * TRAVEL_MAX / PeopleScript.STRESS_MAX, TRAVEL_MAX)
	if travel > 0:
		found.append([REASON_TRAVEL, -travel])
	found.append_array(_room_terms(rooms, grid, grades, people, counts, room_of(people, i), tables))
	if shock > 0 and _shocked_has(people.id_at(i), tables):
		found.append([REASON_EVENT, -shock])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
	return found


## The mood the day's conditions pull person i toward, 0 to MOOD_MAX.
func target(rooms: RoomsScript, grid: GridScript, grades: GradesScript, people: PeopleScript, counts: Dictionary, i: int, tables: EvalTablesScript = null) -> int:
	var total := BASE
	if tables == null:
		for factor in factors(rooms, grid, grades, people, counts, i):
			total += factor[1]
		return clampi(total, 0, PeopleScript.MOOD_MAX)
	# The same sum without the sort, which cannot change it.
	total -= mini(people.stress_of(i) * TRAVEL_MAX / PeopleScript.STRESS_MAX, TRAVEL_MAX)
	for factor in _room_terms(rooms, grid, grades, people, counts, room_of(people, i), tables):
		total += factor[1]
	if shock > 0 and _shocked_has(people.id_at(i), tables):
		total -= shock
	return clampi(total, 0, PeopleScript.MOOD_MAX)


## Moves everyone's mood one day toward its target, counts low days, then clears the event shock.
func update(rooms: RoomsScript, grid: GridScript, floors: FloorsScript, grades: GradesScript, people: PeopleScript) -> void:
	var rows := people.eval_rows()  # one copy for the counts, the tables and the loop below: nothing changes a person until the loop
	var counts := floor_counts(people, grid, floors, rows)
	var tables := EvalTablesScript.build(rooms, grid, people, grades, leave_days, rows)
	settle()
	for id in _shocked:
		tables.shocked[id] = true
	grades.batch = tables
	_keep_static(rooms, grid, tables.others)
	var recovery := SynergyScript.recovery_bonus(tables.others)  # clinics: moods rise faster
	# The same sum target() gives, from one packed pass over the people (#452): the room's terms add up once per room.
	var stride := PeopleScript.EVAL_ROW
	var room_sums: Dictionary = {}
	var event := shock > 0
	var step := STEP * step_pct / 100
	var b := 0
	var i := 0
	var n := rows.size()
	while b < n:
		var work := rows[b + 2]
		var room: int = work if work != PeopleScript.NONE else rows[b + 1]
		if not room_sums.has(room):
			room_sums[room] = _room_sum(rooms, grid, grades, people, counts, room, tables)
		var total: int = BASE - mini(int(rows[b + 3]) * TRAVEL_MAX / PeopleScript.STRESS_MAX, TRAVEL_MAX) + int(room_sums[room])
		if event and tables.shocked.has(rows[b]):
			total -= shock
		var mood := int(rows[b + 4])
		mood += clampi(clampi(total, 0, PeopleScript.MOOD_MAX) - mood, -step, step + recovery)
		people.set_mood(i, mood)
		people.set_low_days(i, int(rows[b + 5]) + 1 if clampi(mood, 0, PeopleScript.MOOD_MAX) < LOW_BELOW else 0)
		b += stride
		i += 1
	grades.batch = null
	shock = 0
	_shocked.clear()
	_shocked_set.clear()
	_set_n = 0
	_pending = []
	_pending_at = 0


## Average mood of the people who work or live in a room, or -1 if there are none. tables (EvalTables,
## built after the last mood change) answers without scanning everyone.
static func room_average(people: PeopleScript, room: int, tables: EvalTablesScript = null) -> int:
	if tables != null:
		return tables.room_average(room)
	var total := 0
	var n := 0
	for i in people.count():
		if people.work_of(i) == room or people.home_of(i) == room:
			total += people.mood_of(i)
			n += 1
	return total / n if n > 0 else -1


## True when someone who works or lives in the room has had LEAVE_DAYS low days in a row. tables as in room_average.
static func gave_notice(people: PeopleScript, room: int, tables: EvalTablesScript = null, days: int = LEAVE_DAYS) -> bool:
	if tables != null:
		return tables.notice.has(room)
	for i in people.count():
		if (people.work_of(i) == room or people.home_of(i) == room) and people.low_days_of(i) >= days:
			return true
	return false


func state_ints() -> Array[int]:
	settle()
	var ints: Array[int] = [shock, _shocked.size()]
	ints.append_array(_shocked)
	return ints


static func valid_ints(ints: Array) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	return ints.size() >= 2 and ints[0] >= 0 and ints[1] >= 0 and ints.size() == 2 + ints[1]


func load_ints(ints: Array) -> void:
	shock = ints[0]
	_shocked.clear()
	_shocked_set.clear()
	_pending = []
	_pending_at = 0
	for k in range(2, ints.size()):
		_shocked.append(ints[k])
		_shocked_set[ints[k]] = true
	_set_n = _shocked.size()
