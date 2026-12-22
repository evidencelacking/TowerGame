class_name Outings
extends RefCounted
## Days in the tower (#713, our own design, every number an unverified tunable): residents and housed workers make 0 to 2 real
## walking outings a day to the tower's own rooms, and children leave on weekday mornings and come home in the afternoon.
##
## An outing REPLACES a statistical draw: Commerce asks `pick` at the minute a meal's draw is made, takes that many walkers, pays
## each one into the shop as the draw it displaces would have (customers today, seats permitting) and lowers the draw by as many,
## floored at 0, the way the lunch walkers do (#83). So the shop, gym and grocery takings are what they were; only now some of
## the customers are real people who walk there, and are seen at the gym or on the roof deck. The garden and roof deck are free
## places with no takings: nothing is drawn for them.
##
## WHO goes is a pure function of the tower's name seed, the person's id, the day and the slot (an integer hash), weighted by the
## person's life stage (Ageing.STAGE_*): seniors in the morning, young adults in the evening, families at the weekend. A slot
## goes to at most a share of the draw it displaces (slot_share_percent), and in a day no more than share_percent of the tower's
## residents (weekend_share_percent at the weekend: lower, so the weekend never loads the lifts as a weekday does) go out at
## all. `enabled` and the shares are the data switches: off, or low, brings back the statistical tower.
##
## The plan itself lives in People.outing_plans (one outing at a time: start, end, room, kind) so People.tick can act on it
## without a call per person. Saved under the tower's "outings" key; empty until the first day is planned.
## The diary hook for the view: `People.outing_of(id)` gives [start, end, room, kind code] from the planning until the outing
## ends, and `kind_name` turns the code into a room kind. Outings are never written into the life record.

const Clock := preload("res://scripts/sim/clock.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const ENABLED := true  ## The switch: false means no outings and no early returns for children, the statistical tower.
const SHARE_PERCENT := 25  ## Most percent of the tower's residents who go on an outing in a weekday (owner design 2026-12-18).
const WEEKEND_SHARE_PERCENT := 15  ## The same at the weekend: below the weekday figure, so it never loads the lifts more.
const SLOT_SHARE_PERCENT := 60  ## Most percent of a meal's expected draw that real walkers may take.
const MAX_PER_DAY := 2  ## Outings a person makes in a day.
const TRAVEL_MINUTES := 30  ## Added to a kind's stay: the walk there and back counts inside the outing.
const FREE_MINUTES: Array[int] = [600, 840, 1020]  ## The minutes of day at which a free place (no takings) has a slot (a test checks the table).
const FREE_PERCENT := 8  ## Percent of the people (inside or not: most residents are out then) who may set out for a free place at one of those minutes, before the caps.
const FREE_STAY := 45  ## Minutes at a roof deck or garden.
const LATEST_END := 1430  ## No outing runs past this minute of day: it is over before the day changes.
const CHILD_BACK_FROM := 930  ## 15:30: the earliest a child is home on a weekday.
const CHILD_BACK_SPREAD := 90  ## ... and the latest, 17:00.
const DAYS_WEEKDAY := 0
const DAYS_WEEKEND := 1

## Kind codes, for the diary: an outing's kind is an index into this list. HOME is a child's way home in the afternoon.
const KIND_NAMES: Array[String] = ["gym", "grocery", "deli", "retail", "restaurant", "pizza", "sushi", "observation_deck", "roof_deck", "garden", "home"]
const KIND_HOME := 10
const FREE_KINDS: Array[String] = ["roof_deck", "garden"]  ## Places with no takings: no draw is displaced.

## The slots: [minute (the meal's draw, or for a free place the minute walkers set out), kind, days, stage weights]. A weight is the
## percent of the eligible people of a stage (child, young adult, adult, senior, elder) who take the slot, before the caps. The
## minutes of the shop kinds are those of Commerce.MEALS: a test checks every slot has its meal.
const SLOTS: Array = [
	[420, "gym", DAYS_WEEKDAY, [0, 40, 20, 0, 0]],
	[480, "grocery", DAYS_WEEKDAY, [0, 0, 0, 60, 60]],
	[630, "deli", DAYS_WEEKDAY, [0, 0, 0, 50, 50]],
	[750, "retail", DAYS_WEEKDAY, [0, 0, 0, 40, 40]],
	[1050, "grocery", DAYS_WEEKDAY, [0, 10, 40, 30, 30]],
	[1050, "retail", DAYS_WEEKDAY, [0, 30, 30, 20, 20]],
	[1080, "gym", DAYS_WEEKDAY, [0, 50, 25, 10, 0]],
	[1080, "pizza", DAYS_WEEKDAY, [0, 40, 30, 0, 0]],
	[1110, "observation_deck", DAYS_WEEKDAY, [0, 30, 20, 10, 10]],
	[1140, "restaurant", DAYS_WEEKDAY, [0, 50, 30, 10, 10]],
	[1140, "sushi", DAYS_WEEKDAY, [0, 40, 20, 0, 0]],
	[600, "garden", DAYS_WEEKDAY, [0, 0, 0, 50, 50]],
	[1020, "roof_deck", DAYS_WEEKDAY, [0, 20, 30, 30, 30]],
	[720, "gym", DAYS_WEEKEND, [0, 30, 20, 10, 0]],
	[720, "pizza", DAYS_WEEKEND, [50, 30, 50, 20, 20]],
	[750, "retail", DAYS_WEEKEND, [40, 40, 50, 40, 40]],
	[930, "observation_deck", DAYS_WEEKEND, [40, 30, 40, 30, 30]],
	[1050, "grocery", DAYS_WEEKEND, [0, 10, 40, 30, 30]],
	[1140, "restaurant", DAYS_WEEKEND, [40, 40, 40, 30, 30]],
	[840, "roof_deck", DAYS_WEEKEND, [50, 30, 40, 40, 40]],
	[840, "garden", DAYS_WEEKEND, [50, 30, 40, 40, 40]],
]

var enabled: bool = ENABLED
var share_percent: int = SHARE_PERCENT
var weekend_share_percent: int = WEEKEND_SHARE_PERCENT
var slot_share_percent: int = SLOT_SHARE_PERCENT
var names: Object = null  ## Set by Tower: the name seed is the hash's seed.
var people: PeopleScript = null  ## Set by Tower: where the plans live (Commerce.remove_room needs it).
var _day: int = -1  ## The sim day the counters are for.
var _walkers: int = 0  ## People who have begun at least one outing today (the tower-wide cap counts them).
var _cap: int = -1  ## Most walkers today: share_percent of the residents. Derived on the day's first look (-1 until then), not saved.
var _count: Dictionary = {}  ## Person id -> outings begun today.


## splitmix64 finaliser (as Names._mix): spreads a number over all 64 bits.
static func _mix(x: int) -> int:
	x += -7046029254386353131
	x = (x ^ ((x >> 30) & 0x3FFFFFFFF)) * -4658895280553007687
	x = (x ^ ((x >> 27) & 0x1FFFFFFFFF)) * -7723592293110705685
	return x ^ ((x >> 31) & 0x1FFFFFFFF)


## A non-negative hash of (seed, id, day, salt): who goes where, the same on every machine.
func roll(id: int, day: int, salt: int) -> int:
	var seed_value: int = int(names.name_seed) if names != null else 0
	return _mix(seed_value ^ _mix(id) ^ _mix(day * 256 + salt)) & 0x7FFFFFFF


static func kind_name(code: int) -> String:
	return KIND_NAMES[code] if code >= 0 and code < KIND_NAMES.size() else ""


static func kind_code(kind: String) -> int:
	return KIND_NAMES.find(kind)


## The most walkers a residents count and a share make: at least one when there are residents.
static func cap_for(residents: int, percent: int) -> int:
	return (residents * percent + 99) / 100


func is_resident_home(rooms: RoomsScript, home: int) -> bool:
	if home == PeopleScript.NONE or not rooms.has_room(home):
		return false
	var kind := rooms.kind_of(home)
	return CatalogueScript.is_condo(kind) or CatalogueScript.is_rental(kind)


## The day's walker cap, counted from the people on the day's first need (a load clears it).
func _cap_today(people: PeopleScript, rooms: RoomsScript, weekend: bool) -> int:
	if _cap < 0:
		var residents := 0
		for i in people.count():
			if is_resident_home(rooms, people.home_of(i)):
				residents += 1
		_cap = cap_for(residents, weekend_share_percent if weekend else share_percent)
	return _cap


## Once per tick, before Commerce: on a new day starts the counters, drops the old plans and sends the children home in the
## afternoon (weekdays).
func tick(people: PeopleScript, rooms: RoomsScript, day_of_week: int) -> void:
	if people.today == _day:
		return
	_day = people.today
	_count.clear()
	_walkers = 0
	_cap = -1
	_cap_today(people, rooms, day_of_week == Clock.WE)  # fixed for the day now, and saved, so a load mid-day cannot change it
	people.outing_plans.clear()
	if not enabled or day_of_week == Clock.WE:
		return
	for i in people.count():
		if people.work_of(i) == PeopleScript.NONE and people.age_of(i) < AgeingScript.COME_OF_AGE and is_resident_home(rooms, people.home_of(i)):
			var start := CHILD_BACK_FROM + roll(people.id_at(i), _day, 200) % CHILD_BACK_SPREAD
			people.plan_outing(i, start, PeopleScript.RESIDENT_BACK, people.home_of(i), KIND_HOME)


## Indexes of the people who walk out at this meal: eligible residents the hash picks, weighted by stage, at most slot_cap of them
## and never past the day's walker cap. Nothing is planned or counted: Commerce chooses their room, then calls begin.
func pick(kind: String, minute: int, day_of_week: int, slot_cap: int, people: PeopleScript, rooms: RoomsScript) -> Array[int]:
	var out: Array[int] = []
	if not enabled or slot_cap <= 0 or people.today != _day:
		return out
	var weekend := day_of_week == Clock.WE
	var s := slot_of(kind, minute, weekend)
	var n := people.count()
	if s < 0 or n == 0:
		return out
	var weights: Array = (SLOTS[s] as Array)[3]
	var seed_value: int = int(names.name_seed) if names != null else 0
	var salted := seed_value ^ _mix(_day * 256 + s)  # roll(id, day, s) with the parts that do not change from person to person worked out once
	var room_for_new := _cap_today(people, rooms, weekend) - _walkers
	var at := roll(s, _day, 255) % n
	for step in n:
		var i := (at + step) % n
		var weight: int = weights[AgeingScript.stage_of(people.age_of(i))]
		if weight == 0:
			continue
		var id := people.id_at(i)
		if (_mix(salted ^ _mix(id)) & 0x7FFFFFFF) % 100 >= weight:
			continue
		if not is_resident_home(rooms, people.home_of(i)) or people.has_outing_plan(i) or people.is_courier(i):
			continue
		var goal := people.goal_of(i)
		if goal != PeopleScript.DEST_HOME and goal != PeopleScript.DEST_AWAY:
			continue  # at work or on an errand
		var made: int = _count.get(id, 0)
		if made >= MAX_PER_DAY:
			continue
		if made == 0:
			if room_for_new <= 0:
				continue
			room_for_new -= 1
		out.append(i)
		if out.size() >= slot_cap:
			break
	return out


## The slot row for a kind at a minute on a weekday or weekend day, or -1.
static func slot_of(kind: String, minute: int, weekend: bool) -> int:
	var days := DAYS_WEEKEND if weekend else DAYS_WEEKDAY
	for s in SLOTS.size():
		var row: Array = SLOTS[s]
		if row[0] == minute and row[1] == kind and row[2] == days:
			return s
	return -1


## True when a kind has a slot at this minute on some day: a quick gate for Commerce.
static func has_slot(kind: String, minute: int) -> bool:
	for row: Array in SLOTS:
		if row[0] == minute and row[1] == kind:
			return true
	return false


## Plans the walk of the person at index i: out from start for stay minutes (at most to LATEST_END), to a room.
func begin(people: PeopleScript, i: int, start: int, stay: int, room: int, kind: String) -> void:
	var id := people.id_at(i)
	var made: int = _count.get(id, 0)
	if made == 0:
		_walkers += 1
	_count[id] = made + 1
	people.plan_outing(i, start, mini(start + stay, LATEST_END), room, kind_code(kind))


## A removed room: plans that go there are dropped, so no one walks to a room that is gone.
func remove_room(people: PeopleScript, room: int) -> void:
	for id: int in people.outing_plans.keys():
		if (people.outing_plans[id] as PackedInt32Array)[PeopleScript.OUT_ROOM] == room:
			people.outing_plans.erase(id)


## [] until someone is planned an outing or a child's way home, else [day, walkers, cap, count rows, (id, outings) each, plan rows, (id, start, end, room, kind) each].
func state_ints(people: PeopleScript) -> Array[int]:
	var ints: Array[int] = []
	if _day < 0 or (_count.is_empty() and people.outing_plans.is_empty()):
		return ints  # nothing planned or counted: a tower with no one to send out hashes as before
	var counted: Array = _count.keys()
	counted.sort()
	ints.append_array([_day, _walkers, _cap, counted.size()] as Array[int])
	for id: int in counted:
		ints.append_array([id, int(_count[id])] as Array[int])
	var planned: Array = people.outing_plans.keys()
	planned.sort()
	ints.append(planned.size())
	for id: int in planned:
		var plan: PackedInt32Array = people.outing_plans[id]
		ints.append_array([id, plan[0], plan[1], plan[2], plan[3]] as Array[int])
	return ints


static func rest_ints() -> Array[int]:
	return [] as Array[int]


static func valid_ints(ints: Variant) -> bool:
	if not ints is Array:
		return false
	var a: Array = ints
	if a.is_empty():
		return true
	for value: Variant in a:
		if typeof(value) != TYPE_INT:
			return false
	if a.size() < 5 or a[0] < 0 or a[1] < 0 or a[2] < -1 or a[3] < 0:
		return false
	var plans_at: int = 4 + 2 * (a[3] as int)
	if a.size() <= plans_at or a[plans_at] < 0 or a.size() != plans_at + 1 + 5 * (a[plans_at] as int):
		return false
	for k in range(4, plans_at, 2):
		if a[k] < 0 or a[k + 1] < 0:
			return false
	for k in range(plans_at + 1, a.size(), 5):
		if a[k] < 0 or a[k + 1] < 0 or a[k + 2] < a[k + 1] or a[k + 2] > Clock.MINUTES_PER_DAY or a[k + 4] < 0 or a[k + 4] >= KIND_NAMES.size():
			return false
	return true


func load_ints(ints: Array, people: PeopleScript) -> void:
	_day = -1
	_walkers = 0
	_cap = -1
	_count.clear()
	people.outing_plans.clear()
	if ints.is_empty():
		return
	_day = ints[0]
	_walkers = ints[1]
	_cap = ints[2]
	var plans_at: int = 4 + 2 * (ints[3] as int)
	for k in range(4, plans_at, 2):
		_count[ints[k]] = ints[k + 1]
	for k in range(plans_at + 1, ints.size(), 5):
		people.outing_plans[ints[k]] = PackedInt32Array([ints[k + 1], ints[k + 2], ints[k + 3], ints[k + 4]])
