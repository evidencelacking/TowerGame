class_name Demands
extends RefCounted
## Demand messages (7.3): what the tower currently needs, as an open set of demand ids.
## Our own wording and our own rules (owner rulings on #168): security and suite are star
## requirements in the original, and showing them as "needs" messages is our addition.
##
## A demand is open while its trigger holds and its remedy is missing:
##   SECURITY   from 2 stars (star 3 asks for a security office), no security office.
##   SUITE      from 3 stars (star 4 asks for 2 suites), fewer than SUITES_FOR_STAR_4 suites.
##   MEDICAL    from 3 stars, fewer medical centres than one per OFFICES_PER_MEDICAL offices (rounded up).
##   RECYCLING  from 3 stars, at least one office, and no recycling centre, or rubbish overflowing
##              (kind_counts "recycling_short", set from Recycling.short()).
##   FOOD       at least one office and lunch places (kind_counts "lunch_coverage", Commerce.lunch_coverage) cover
##              under 100 percent of the workers (#439, our own design).
##   PARKING    from 3 stars, at least one office, fewer working parking spaces than the larger of the
##              offices and the suites (kind_counts "parking_working"; Parking.needed, owner ruling #172).
## A demand only opens once its remedy can be built (its room kind is in Rooms.PLACEABLE), so
## the demands for rooms that do not exist yet stay quiet instead of blocking star 4 for ever
## (decision on #168). Any open demand except FOOD blocks star 4 (StarRules "demands_met"). Integers only.
##
## Staggered 3-star demands (#558): RECYCLING, MEDICAL, SUITE and PARKING used to open together at 3 stars, a wall for new
## players. They now open one per game day in STAGGER_ORDER, the first at once. A demand whose remedy is already in place
## (it would not be open) is released without using a day. From 2 stars, once the population reaches EARLY_PERCENT of the
## 3-star requirement, each demand still to come is listed as "coming soon" (soon_ids) and logged once (COMING_SOON). Star rules
## and gates are unchanged; only when the demand shows. Callers pass "day" and "population" in update's extra dictionary.
##
## Saved state: four ints: the bitmask of open demands (bit = 1 << (id - 1)), how many staggered demands are released (0 to 4),
## the game day of the last release (-1 none), and the bitmask of demands already warned about.

const SECURITY := 1
const SUITE := 2
const MEDICAL := 3
const RECYCLING := 4
const PARKING := 5
const FOOD := 6
const NYE_ROOMS := 7  ## New Year's Eve (#541): the crowd was turned away. Advice only, like FOOD.
const NYE_FOOD := 8  ## New Year's Eve: no restaurant or bar to feed the crowd. Advice only.
const IDS: Array[int] = [SECURITY, SUITE, MEDICAL, RECYCLING, PARKING, FOOD, NYE_ROOMS, NYE_FOOD]
const ADVICE_MASK := (1 << (FOOD - 1)) | (1 << (NYE_ROOMS - 1)) | (1 << (NYE_FOOD - 1))  ## Demands that never block a star.

const STAGGER_ORDER: Array[int] = [RECYCLING, MEDICAL, SUITE, PARKING]  ## The order the 3-star demands open, one per game day.
const EARLY_PERCENT := 75  ## Early warning once the population reaches this percent of the 3-star requirement.
const OFFICES_PER_MEDICAL := 100  ## Offices one medical centre serves, no distance (owner ruling, #170; tunable).
const SUITES_FOR_STAR_4 := 2  ## Mirrors StarRules.REQUIREMENTS[4]["suites"].
const _REMEDY: Dictionary = {SECURITY: "security", MEDICAL: "medical", RECYCLING: "recycling", PARKING: "parking_space", FOOD: "fast_food"}
const _MIN_STARS: Dictionary = {SECURITY: 2, SUITE: 3, MEDICAL: 3, RECYCLING: 3, PARKING: 3, FOOD: 1, NYE_ROOMS: 1, NYE_FOOD: 1}

var gap_pct: int = 100  ## Pace (#639): percent of the days between demand releases. Set by Tower, not saved.
var _open: int = 0
var _released: int = 0  ## Staggered demands released so far (index into STAGGER_ORDER).
var _release_day: int = -1  ## The game day of the last release that used a day.
var _warned: int = 0  ## Demands already logged as coming soon.
var _soon: int = 0  ## Derived each update: the demands to come, for the goals window (not saved).


## True while the demand is open.
func is_open(id: int) -> bool:
	return _open & (1 << (id - 1)) != 0


func open_count() -> int:
	var n := 0
	for id in IDS:
		if is_open(id):
			n += 1
	return n


## True when no star demand is open (the star rules' "demands_met"). FOOD is advice only: it is our own
## design (#439), so it never blocks a star (nor do the New Year's two); its cost is the office stress instead.
func all_met() -> bool:
	return _open & ~ADVICE_MASK == 0


## The demands that hold for a tower: stars, and a count of rooms per kind. Pure.
## buildable lists the room kinds the player can place now.
static func compute(stars: int, kind_counts: Dictionary, buildable: Array[String]) -> int:
	var mask := 0
	var offices: int = kind_counts.get("office", 0)
	for id in IDS:
		if stars < int(_MIN_STARS[id]):
			continue
		var wanted := false
		if id == MEDICAL:
			wanted = buildable.has("medical") and (int(kind_counts.get("medical", 0)) + int(kind_counts.get("emergency_room", 0))) * OFFICES_PER_MEDICAL < offices  # an emergency room counts as a medical center (#377)
		elif id == FOOD:
			# Our own design (#439): lunch places cover under 100 percent of the office workers (kind_counts "lunch_coverage"; absent means unknown, so no demand).
			wanted = buildable.has(_REMEDY[FOOD]) and offices > 0 and int(kind_counts.get("lunch_coverage", 100)) < 100
		elif id == NYE_ROOMS:
			wanted = buildable.has("hotel_single") and int(kind_counts.get("nye_rooms", 0)) > 0  # kind_counts "nye_rooms", NewYear.rooms_short
		elif id == NYE_FOOD:
			wanted = buildable.has("restaurant") and int(kind_counts.get("nye_food", 0)) > 0  # kind_counts "nye_food", NewYear.food_wanted
		elif id == SUITE:
			wanted = buildable.has("hotel_suite") and int(kind_counts.get("hotel_suite", 0)) < SUITES_FOR_STAR_4
		else:
			var remedy: String = _REMEDY[id]
			wanted = buildable.has(remedy) and int(kind_counts.get(remedy, 0)) == 0
			if id == RECYCLING:
				wanted = buildable.has(remedy) and (int(kind_counts.get(remedy, 0)) == 0 or int(kind_counts.get("recycling_short", 0)) > 0)
			if id == PARKING:
				var working: int = int(kind_counts.get("parking_working", kind_counts.get(remedy, 0)))
				wanted = buildable.has(remedy) and working < maxi(offices, int(kind_counts.get("hotel_suite", 0)))
			if id != SECURITY:
				wanted = wanted and offices > 0
		if wanted:
			mask |= 1 << (id - 1)
	return mask


## The demands to come, in STAGGER_ORDER: shown as "coming soon" in the goals window.
func soon_ids() -> Array[int]:
	var ids: Array[int] = []
	for id in STAGGER_ORDER:
		if _soon & (1 << (id - 1)) != 0:
			ids.append(id)
	return ids


static func _stagger_mask() -> int:
	var m := 0
	for id in STAGGER_ORDER:
		m |= 1 << (id - 1)
	return m


## Recomputes the open set and logs one message for each demand raised or cleared, and each early warning.
## extra may carry "day" (the game day, for the stagger) and "population" (for the early warning); the rest are room facts.
func update(rooms: Rooms, stars: int, messages: Messages, at_tick: int, buildable: Array[String] = Rooms.PLACEABLE, extra: Dictionary = {}, kind_counts: Dictionary = {}) -> void:
	var counts: Dictionary = extra.duplicate()
	if kind_counts.is_empty():  # the caller may hand over the per-kind count of the rooms that are not cut off (#368)
		for room in rooms.room_ids():
			if rooms.is_cut_off(room):
				continue  # a room no route reaches does not meet a demand (#368)
			var kind := rooms.kind_of(room)
			counts[kind] = int(counts.get(kind, 0)) + 1
	else:
		for kind: String in kind_counts:
			counts[kind] = int(counts.get(kind, 0)) + int(kind_counts[kind])
	var now := compute(stars, counts, buildable)
	var day: int = int(extra.get("day", 0))
	if stars >= 3:
		while _released < STAGGER_ORDER.size():
			var bit := 1 << (STAGGER_ORDER[_released] - 1)
			if now & bit == 0:
				_released += 1  # nothing to ask for: no day spent
			elif _release_day < 0 or day - _release_day >= Difficulty.days(1, gap_pct):
				_released += 1
				_release_day = day
				break
			else:
				break
	var future := compute(maxi(stars, 3), counts, buildable)
	var hidden := 0
	for i in range(_released, STAGGER_ORDER.size()):
		hidden |= 1 << (STAGGER_ORDER[i] - 1)
	now &= ~hidden
	var warn_ok := stars >= 3 or (stars >= 2 and int(extra.get("population", 0)) * 100 >= StarRules.population_for(3) * EARLY_PERCENT)
	_soon = (future & hidden) if warn_ok else 0
	for id in STAGGER_ORDER:
		var bit := 1 << (id - 1)
		if _soon & bit != 0 and _warned & bit == 0:
			_warned |= bit
			messages.add(at_tick, Messages.DEMAND_COMING, id)
	if now == _open:
		return
	for id in IDS:
		var bit := 1 << (id - 1)
		if now & bit != 0 and _open & bit == 0:
			messages.add(at_tick, Messages.DEMAND_RAISED, id)
		elif now & bit == 0 and _open & bit != 0:
			messages.add(at_tick, Messages.DEMAND_CLEARED, id)
	_open = now


func state_ints() -> Array[int]:
	return [_open, _released, _release_day, _warned] as Array[int]


static func valid_ints(ints: Array) -> bool:
	if ints.size() != 4:
		return false
	for v: Variant in ints:
		if typeof(v) != TYPE_INT:
			return false
	return ints[0] >= 0 and ints[0] < (1 << IDS.size()) and ints[1] >= 0 and ints[1] <= STAGGER_ORDER.size() and ints[3] >= 0 and ints[3] < (1 << IDS.size())


func load_ints(ints: Array) -> void:
	_open = ints[0]
	_released = ints[1]
	_release_day = ints[2]
	_warned = ints[3]
	_soon = 0
