class_name Hospital
extends RefCounted
## The hospital's daily income (#377, our own design, every number an unverified tunable). An optional chain of four
## rooms (emergency room, operating room, imaging, patient ward; room_catalogue.gd) for prestige and money: it never
## gates a star. Stateless and integer only: nothing is saved, and it draws no random numbers.
##
## Each new day, if a working emergency room stands (not burned out, not cut off), patients are admitted in the fixed
## order tower people first, then outsiders, up to ER_PLACES per emergency room:
##   tower patients    people whose mood is below PATIENT_MOOD_BELOW (a fire, a threat or a bad room lowers it).
##   outside patients  OUTSIDE_PER_ER arrive through the lobby for each emergency room, plus HELIPAD_EXTRA while a
##                     reachable helicopter pad stands. They are abstract: not people, so not in the population.
## Each admitted patient pays ER_FEE. SURGERY_PERCENT of them need surgery, up to OPERATING_PLACES per working
## operating room, each paying SURGERY_FEE; SCAN_PERCENT need a scan, up to IMAGING_PLACES per working imaging room,
## each paying SCAN_FEE; each surgery patient takes a bed, up to WARD_BEDS per working ward, paying STAY_FEE. A room whose
## needs fail (Rooms.service_degraded) serves nobody. The income is one ledger line against the first emergency room.
## An emergency room also counts as a medical center toward the medical demand (demands.gd).
##
## Outside patients are real people (#703, owner 2026-12-17). Three times a day (ARRIVALS) a wave of them sets out from
## outside, as visitors do: they enter by the lobby (or whatever entry the tower has), walk, ride and queue like anyone to
## an emergency room, are treated for STAY_MINUTES, then leave and are removed once outside. A patient is served once
## they are inside a working emergency room; only served patients count towards the day's admissions, so a hospital the
## lifts cannot reach earns less. Tower patients stay abstract. Patients are never part of the permanent population or the
## shops' customers. The arrivals use Hospital.outside_arrivals (the old abstract count).
##
## The chain (#703 follow-up): once served at the emergency room a patient is sent on, by their id, to imaging (the half
## whose id is even), then to an operating room and a ward bed (the quarter whose id is a multiple of four). Each stage
## goes to a working room of that kind (service_degraded and cut-off rooms are skipped, so the dependency rules hold) with
## a place left today; a stage no room can take is skipped, and with no operating room there is no ward stay. Service is
## counted per room (room_served), and each served visit pays its fee at the day's collect. A new wave no longer removes
## patients still on their way: only those already finished and outside go. Saved: patients served today, each counted
## patient's next stage, and each room's count; the rest is derived, like the theatre's audience.

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")

const ER := "emergency_room"
const OPERATING := "operating_room"
const IMAGING := "imaging"
const WARD := "patient_ward"

const PATIENT_MOOD_BELOW := 40  ## A person this unhappy turns up at the emergency room.
const ER_PLACES := 8  ## Patients one emergency room admits a day.
const TOWER_PER_ER := 3  ## Tower patients one emergency room admits a day (gameplay review 2026-12-12): unhappy people are not a farm.
const OUTSIDE_PER_ER := 3  ## Outside patients a day through the lobby, per emergency room.
const HELIPAD_EXTRA := 3  ## More a day while a reachable helicopter pad stands.
const SURGERY_PERCENT := 25
const SCAN_PERCENT := 50
const OPERATING_PLACES := 2  ## Operations a day per operating room.
const IMAGING_PLACES := 6  ## Scans a day per imaging room.
const WARD_BEDS := 4  ## Stays a day per ward.
const ER_FEE := 2500  ## Raised from $1,500 (gameplay review 2026-12-12): a full chain barely broke even.
const SURGERY_FEE := 8000
const SCAN_FEE := 800
const STAY_FEE := 3000
const ARRIVALS: Array[int] = [540, 780, 1020]  ## Minutes a wave of outside patients sets out: 9:00, 13:00, 17:00. Tunable.
const STAY_MINUTES := 90  ## How long a wave is wanted at the emergency room before it leaves. Tunable.
const CHAIN_MINUTES := 240  ## How long after its wave sets out a patient is wanted at the later rooms of the chain. Tunable.
const SCAN_ID_MOD := 2  ## Outside patients whose id divides by this are scanned (half).
const SURGERY_ID_MOD := 4  ## Outside patients whose id divides by this have surgery and a stay (a quarter).

var tower_rooms: RoomsScript = null  ## Set by Tower: the guest seam reads room kinds.
var grades: RefCounted = null  ## Set by Tower: told when patients are removed so its saved trip list does not grow.
var served_today: int = 0  ## Outside patients that reached a working emergency room since the last payment. Saved.
var _counted: Dictionary = {}  ## Person id -> index of the patient's next stage (1 once the emergency room counted them). Saved (sorted).
var _room_served: Dictionary = {}  ## Room id -> patients that room served today (outside patients). Saved (sorted).
var _members: Dictionary = {}  ## Person id -> true for each outside patient alive now. Derived (rebuilt on load).
var _last_minute: int = -1  ## The minute last processed. Derived: a load sets it to the clock's minute.


## Ids of the working rooms of a hospital kind: placed, not burned out, not cut off, needs met. Ascending.
static func working(rooms: RoomsScript, grid: GridScript, kind: String) -> Array[int]:
	var found: Array[int] = []
	for id in rooms.room_ids():
		if rooms.kind_of(id) == kind and not rooms.is_charred(id) and not rooms.is_cut_off(id) and not rooms.service_degraded(grid, id):
			found.append(id)
	return found


## The stages an outside patient goes through, by id: the emergency room, then imaging for half, then an operating room and a
## ward for a quarter. Pure.
static func plan_of(person_id: int) -> Array[String]:
	var seq: Array[String] = [ER]
	if person_id % SCAN_ID_MOD == 0:
		seq.append(IMAGING)
	if person_id % SURGERY_ID_MOD == 0:
		seq.append(OPERATING)
		seq.append(WARD)
	return seq


static func places_of(kind: String) -> int:
	match kind:
		ER:
			return ER_PLACES
		OPERATING:
			return OPERATING_PLACES
		IMAGING:
			return IMAGING_PLACES
		WARD:
			return WARD_BEDS
	return 0


static func fee_of(kind: String) -> int:
	match kind:
		OPERATING:
			return SURGERY_FEE
		IMAGING:
			return SCAN_FEE
		WARD:
			return STAY_FEE
	return 0


static func is_hospital_kind(kind: String) -> bool:
	return kind == ER or kind == OPERATING or kind == IMAGING or kind == WARD


## Patients this room has served today (outside patients walking through the chain).
func room_served(room: int) -> int:
	return _room_served.get(room, 0)


## Patients served across the whole hospital today: every room's count.
func served_total() -> int:
	var n := 0
	for room: int in _room_served:
		n += _room_served[room]
	return n


## True while the whole wing works (#377 half star): each of the four kinds has a working room, and no hospital room
## stands burned out, cut off or with a failed need (a missing dependency blocks service, so it blocks this too).
## Derived and stateless: it reads the rooms and changes nothing.
static func wing_serving(rooms: RoomsScript, grid: GridScript) -> bool:
	var seen := 0
	for kind: String in [ER, OPERATING, IMAGING, WARD]:
		if working(rooms, grid, kind).is_empty():
			return false
		seen += 1
	for id in rooms.room_ids():
		var kind := rooms.kind_of(id)
		if (kind == ER or kind == OPERATING or kind == IMAGING or kind == WARD) and (rooms.is_charred(id) or rooms.is_cut_off(id) or rooms.service_degraded(grid, id)):
			return false
	return seen == 4


## People who would turn up at the emergency room today: those whose mood is below PATIENT_MOOD_BELOW.
func tower_patients(people: PeopleScript) -> int:
	var n := 0
	for i in people.count():
		if people.mood_of(i) < PATIENT_MOOD_BELOW and not _members.has(people.id_at(i)):
			n += 1
	return n


## Patients admitted today as [from the tower, from outside], for `ers` working emergency rooms.
static func admissions(ers: int, tower: int, helipad: bool) -> Array[int]:
	var places := ers * ER_PLACES
	var inside := mini(tower, mini(ers * TOWER_PER_ER, places))
	var outside := mini(ers * OUTSIDE_PER_ER + (HELIPAD_EXTRA if helipad else 0), places - inside)
	return [inside, outside]


## Dollars one day earns for `admitted` patients with the given counts of working rooms. Pure.
static func day_income(admitted: int, operating: int, imaging: int, wards: int) -> int:
	var surgeries := mini(admitted * SURGERY_PERCENT / 100, operating * OPERATING_PLACES)
	var scans := mini(admitted * SCAN_PERCENT / 100, imaging * IMAGING_PLACES)
	var stays := mini(surgeries, wards * WARD_BEDS)
	return admitted * ER_FEE + surgeries * SURGERY_FEE + scans * SCAN_FEE + stays * STAY_FEE


## Outside patients that arrive in a day through the lobby: OUTSIDE_PER_ER an emergency room, plus HELIPAD_EXTRA with a pad.
static func outside_arrivals(ers: int, helipad: bool) -> int:
	return ers * OUTSIDE_PER_ER + (HELIPAD_EXTRA if helipad else 0)


## Patients admitted as [from the tower, from outside] when `outside_served` outside patients reached the rooms.
static func admissions_served(ers: int, tower: int, outside_served: int) -> Array[int]:
	var places := ers * ER_PLACES
	var inside := mini(tower, mini(ers * TOWER_PER_ER, places))
	return [inside, mini(outside_served, places - inside)]


## True for an emergency room: where an outside patient first goes.
func is_er(room: int) -> bool:
	return tower_rooms != null and tower_rooms.kind_of(room) == ER


## True for any of the four hospital rooms: a place an outside patient has as their home while being treated.
func is_patient_home(room: int) -> bool:
	return tower_rooms != null and tower_rooms.has_room(room) and is_hospital_kind(tower_rooms.kind_of(room))


func _window(room: int) -> int:
	return STAY_MINUTES if is_er(room) else CHAIN_MINUTES


## People's guest seam: where an outside patient of an emergency room wants to be at a minute of the day. HOME (in the room)
## from a wave's arrival until STAY_MINUTES later (CHAIN_MINUTES for the later rooms), else AWAY. -1 for any other room.
func patient_goal(home: int, minute: int) -> int:
	if not is_patient_home(home):
		return -1
	var window := _window(home)
	for start in ARRIVALS:
		if minute >= start and minute < start + window:
			return PeopleScript.DEST_HOME
	return PeopleScript.DEST_AWAY


## The first minute after this one at which patient_goal can change, or the end of the day.
func patient_next(home: int, minute: int) -> int:
	var next := ClockScript.MINUTES_PER_DAY
	if not is_patient_home(home):
		return next
	var window := _window(home)
	for start in ARRIVALS:
		for t in [start, start + window]:
			if t > minute and t < next:
				next = t
	return next


func patient_count() -> int:
	return _members.size()


func is_patient(person_id: int) -> bool:
	return _members.has(person_id)


## Finds the patients again among the people (after a load): everyone with a hospital room for a home and no work.
func rebuild_members(people: PeopleScript, clock: ClockScript) -> void:
	_members.clear()
	_last_minute = clock.minute_of_day()
	if tower_rooms == null:
		return
	for i in people.count():
		var home := people.home_of(i)
		if home != PeopleScript.NONE and people.work_of(i) == PeopleScript.NONE and is_patient_home(home):
			_members[people.id_at(i)] = true


## Per-tick step: sets a wave out as the clock passes an arrival, notes who has reached a working emergency room, and removes
## patients who are back outside. Nothing but a clock check on a minute with no patients and no arrival.
func tick(clock: ClockScript, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	var minute := clock.minute_of_day()
	if minute == _last_minute:
		return
	var prev := minute if _last_minute < 0 else (_last_minute if minute > _last_minute else -1)
	_last_minute = minute
	if not _members.is_empty():
		_sweep(rooms, grid, people)
	for k in ARRIVALS.size():
		if prev < ARRIVALS[k] and ARRIVALS[k] <= minute and floors.has_lobby():
			_walk_in(k, rooms, grid, people)


func _walk_in(wave: int, rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	_dismiss(people, false)  # patients still on their way finish; only those done and outside go
	var ers := working(rooms, grid, ER)
	if ers.is_empty():
		return
	var total := outside_arrivals(ers.size(), rooms.helipad_reachable())
	var share := total / ARRIVALS.size() + (1 if wave < total % ARRIVALS.size() else 0)
	for n in share:
		_members[people.add_audience(ers[n % ers.size()])] = true


## Counts patients now inside a working room of the chain (once per stage), sends them on to the next stage, and removes
## those back outside with nowhere left to go.
func _sweep(rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	for id: int in _members.keys():
		var i := people.index_of(id)
		if i < 0:
			continue
		var room := people.home_of(i)
		if people.location_of(i) != room or not rooms.has_room(room) or rooms.is_charred(room) or rooms.is_cut_off(room) or rooms.service_degraded(grid, room):
			continue
		var stage: int = _counted.get(id, 0)
		var seq := plan_of(id)
		if stage >= seq.size() or seq[stage] != rooms.kind_of(room):
			continue  # already counted here, or a stale home
		var kind := seq[stage]
		stage += 1
		if _room_served.get(room, 0) < places_of(kind):
			_room_served[room] = _room_served.get(room, 0) + 1
			if kind == ER:
				served_today += 1
		# next stage: the first later kind with a working room and a place left; no operating room, no ward stay
		var target := 0
		while stage < seq.size() and target == 0:
			target = _open_room(rooms, grid, seq[stage])
			if target == 0:
				stage += 2 if seq[stage] == OPERATING else 1
		_counted[id] = maxi(stage, seq.size()) if target == 0 else stage
		if target != 0:
			people.set_home(i, target)
	_dismiss(people, false)


## The first working room of a kind that still has a place today, or 0.
func _open_room(rooms: RoomsScript, grid: GridScript, kind: String) -> int:
	for room in working(rooms, grid, kind):
		if _room_served.get(room, 0) < places_of(kind):
			return room
	return 0


func _dismiss(people: PeopleScript, everyone: bool) -> void:
	if _members.is_empty():
		return
	var gone: Dictionary = {}
	for id: int in _members.keys():
		var i := people.index_of(id)
		if i < 0:
			_members.erase(id)
		elif everyone or (people.goal_of(i) == PeopleScript.DEST_AWAY and people.location_of(i) == PeopleScript.NONE and people.trip_state(i) == PeopleScript.TRIP_IDLE):
			gone[id] = true
	if gone.is_empty():
		return
	people.remove_persons(gone)
	if grades != null:
		grades.forget(gone)
	for id: int in gone:
		_members.erase(id)


## Credits one day's income, then starts the next day clean. Returns the dollars credited (0 with no working emergency room).
## Tower patients are abstract and use day_income; outside patients pay the emergency room fee and each served visit's fee.
func collect(rooms: RoomsScript, grid: GridScript, people: PeopleScript, ledger: LedgerScript, at_tick: int) -> int:
	var ers := working(rooms, grid, ER)
	var amount := 0
	if not ers.is_empty():
		var got := admissions_served(ers.size(), tower_patients(people), served_today)
		amount = day_income(got[0], working(rooms, grid, OPERATING).size(), working(rooms, grid, IMAGING).size(), working(rooms, grid, WARD).size())
		amount += got[1] * ER_FEE
		for room: int in _room_served:
			if rooms.has_room(room) and not rooms.is_charred(room) and not rooms.is_cut_off(room) and not rooms.service_degraded(grid, room):
				var kind := rooms.kind_of(room)
				amount += mini(_room_served[room], places_of(kind)) * fee_of(kind)
		amount = LedgerScript.daily(amount)  # 5 days a quarter now, not 3 (#586)
		ledger.income(at_tick, amount, ers[0])
	served_today = 0
	_counted.clear()
	_room_served.clear()
	_dismiss(people, true)
	return amount


## The save's ints: patients served today; the counted patients (a count, then id and next stage, ids ascending); the
## rooms that served (a count, then room id and patients served, ids ascending).
func state_ints() -> Array[int]:
	var ids: Array = _counted.keys()
	ids.sort()
	var ints: Array[int] = [served_today, ids.size()]
	for id: int in ids:
		ints.append(id)
		ints.append(_counted[id])
	var rooms: Array = _room_served.keys()
	rooms.sort()
	ints.append(rooms.size())
	for room: int in rooms:
		ints.append(room)
		ints.append(_room_served[room])
	return ints


static func rest_ints() -> Array[int]:
	return [0, 0, 0] as Array[int]


## What the state hash takes: nothing until a patient has been served, so a tower without a hospital hashes as before.
func hash_ints() -> Array[int]:
	if served_today == 0 and _counted.is_empty() and _room_served.is_empty():
		return [] as Array[int]
	return state_ints()


static func valid_ints(ints: Array) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT or value < 0:
			return false
	if ints.size() < 3:
		return false
	var counted: int = ints[1]
	if ints.size() < 3 + 2 * counted:
		return false
	return ints.size() == 3 + 2 * counted + 2 * int(ints[2 + 2 * counted])


func load_ints(ints: Array) -> void:
	served_today = ints[0]
	_counted.clear()
	_room_served.clear()
	var n: int = ints[1]
	for k in n:
		_counted[ints[2 + 2 * k]] = ints[3 + 2 * k]
	var at := 2 + 2 * n
	for k in int(ints[at]):
		_room_served[ints[at + 1 + 2 * k]] = ints[at + 2 + 2 * k]
