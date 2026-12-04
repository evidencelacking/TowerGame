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
## Saved state: one int, the bitmask of open demands (bit = 1 << (id - 1)).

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

const OFFICES_PER_MEDICAL := 20  ## Offices one medical centre serves, no distance (owner ruling, #170; tunable).
const SUITES_FOR_STAR_4 := 2  ## Mirrors StarRules.REQUIREMENTS[4]["suites"].
const _REMEDY: Dictionary = {SECURITY: "security", MEDICAL: "medical", RECYCLING: "recycling", PARKING: "parking_space", FOOD: "fast_food"}
const _MIN_STARS: Dictionary = {SECURITY: 2, SUITE: 3, MEDICAL: 3, RECYCLING: 3, PARKING: 3, FOOD: 1, NYE_ROOMS: 1, NYE_FOOD: 1}

var _open: int = 0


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


## Recomputes the open set and logs one message for each demand raised or cleared.
func update(rooms: Rooms, stars: int, messages: Messages, at_tick: int, buildable: Array[String] = Rooms.PLACEABLE, extra: Dictionary = {}) -> void:
	var counts: Dictionary = extra.duplicate()
	for room in rooms.room_ids():
		if rooms.is_cut_off(room):
			continue  # a room no route reaches does not meet a demand (#368)
		var kind := rooms.kind_of(room)
		counts[kind] = int(counts.get(kind, 0)) + 1
	var now := compute(stars, counts, buildable)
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
	return [_open] as Array[int]


static func valid_ints(ints: Array) -> bool:
	return ints.size() == 1 and typeof(ints[0]) == TYPE_INT and ints[0] >= 0 and ints[0] < (1 << IDS.size())


func load_ints(ints: Array) -> void:
	_open = ints[0]
