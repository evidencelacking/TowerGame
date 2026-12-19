class_name Crossing
extends RefCounted
## Cross-tower life (#712, our own design). On a two-building lot a person may go between the towers on foot by the STREET
## (out of one ground lobby, across the gap, into the other: slow, outdoors, stressful) or over a sky bridge (#624).
## This is the one place that prices that, and it counts the crossings.
##
## crossing_cost(from_room, to_room) is a STATIC INTEGER ESTIMATE in whole minutes, door to door: 0 inside one building,
## else the cheaper of the street or the best sky bridge. It never reads a queue, a car or the weather, so it is the same
## number all day and replays exactly. Callers (lunch choice, shop weights, housing, and #713's tenant life) compare it with
## each other, or turn it into a weight with `weight_for`; never add it to a geometric (columns, floors) distance.
##
## The trip itself is real: Trips finds the legs (a STREET leg, or a walk over a bridge) and the live minutes and stress
## come from the walk. The figures here only choose between ways and rank destinations.
## Counters (street, bridge, per bridge) are saved under the tower's "crossing" key; empty until someone crosses, so a
## one-tower lot's state hash is as it was.

const FloorsScript := preload("res://scripts/sim/floors.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const LotScript := preload("res://scripts/sim/lot.gd")

const WALK_COLUMNS_PER_MINUTE := 20  ## The walk speed of Trips.WALK_COLUMNS_PER_MINUTE (not preloaded: Trips preloads this).
const STREET_FIXED_MINUTES := 6  ## Fixed outdoor cost of one street crossing: out the door, the kerb, in again. Set so a bridge at a sensible floor always beats the street for upper floors.
const BRIDGE_FIXED_MINUTES := 1  ## Fixed cost of stepping on and off a bridge.
const LIFT_WAIT_MINUTES := 2  ## Estimated wait and boarding for one lift ride (static: never the live queue).
const FLOORS_PER_MINUTE := 5  ## Estimated floors a lift ride covers in a minute.
const STREET_STRESS := 6  ## Stress added once per street crossing, over the 3 a minute every walking minute adds (Trips).
const WEIGHT_BASE := 14  ## A shop's draw weight is this less the crossing minutes, at least 1: a same-building shop weighs 14.
const MAX_BRIDGE_ROWS := 16  ## Bridge floors a save may hold counters for.
const MODE_STREET := 1
const MODE_BRIDGE := 2

var street_today: int = 0  ## Trips begun today that cross by the street.
var bridge_today: int = 0  ## Trips begun today that cross by a sky bridge.
var street_last: int = 0  ## The same for the last settled day.
var bridge_last: int = 0
var by_bridge: Dictionary = {}  ## Bridge floor -> crossings today.
var last_by_bridge: Dictionary = {}  ## Bridge floor -> crossings the last settled day.
var _last_cross: Dictionary = {}  ## Person id -> [mode, bridge floor, building entered, nth crossing counted]; for the follow diary. Cosmetic, not saved.
var _noted: int = 0  ## Crossings counted since the game began or loaded (unsaved), so two alike are two lines.
var _cost_cache: Dictionary = {}  ## (from level, to level) -> cost, valid while _cache_revision matches the floors. Not saved.
var _cache_revision: int = -1
var _cache_floors: int = 0


## Whole minutes of walking `columns` outdoors on the street: the walk plus the fixed outdoor cost.
static func street_minutes(columns: int) -> int:
	return (absi(columns) + WALK_COLUMNS_PER_MINUTE - 1) / WALK_COLUMNS_PER_MINUTE + STREET_FIXED_MINUTES


## Estimated minutes for a lift ride of `levels` floors: nothing for none, else the wait plus the ride.
static func ride_minutes(levels: int) -> int:
	if levels <= 0:
		return 0
	return LIFT_WAIT_MINUTES + (levels + FLOORS_PER_MINUTE - 1) / FLOORS_PER_MINUTE


## The sky-bridge floor that gives the cheapest crossing between two floors, or 0 with no bridge: the one least far off
## the two floors by lift (ties to the lowest). A bridge on 30 is no use to a shop on 5 and a desk on 30: the cost says so.
func nearest_bridge_floor(floors: FloorsScript, from_floor: int, to_floor: int) -> int:
	var best := 0
	var best_cost := 0
	var from_level := LotScript.level_of(from_floor)
	var to_level := LotScript.level_of(to_floor)
	for bridge: int in floors.bridge_floors():
		var level := LotScript.level_of(bridge)
		var cost := ride_minutes(absi(from_level - level)) + ride_minutes(absi(to_level - level))
		if best == 0 or cost < best_cost:
			best = bridge
			best_cost = cost
	return best


## The street's door-to-door minutes between two floors of different buildings: the ride down, the street, the ride up.
func street_cost(floors: FloorsScript, from_floor: int, to_floor: int) -> int:
	var gap := floors.gap_range()
	if gap.is_empty():
		return 0
	return ride_minutes(LotScript.level_of(from_floor) - LotScript.level_of(1)) + ride_minutes(LotScript.level_of(to_floor) - LotScript.level_of(1)) + street_minutes(gap[1] - gap[0] + 2)


## The best sky bridge's door-to-door minutes, or -1 with none: the ride to its floor, the walk over, the ride off it.
func bridge_cost(floors: FloorsScript, from_floor: int, to_floor: int) -> int:
	var gap := floors.gap_range()
	var bridge := nearest_bridge_floor(floors, from_floor, to_floor)
	if gap.is_empty() or bridge == 0:
		return -1
	var level := LotScript.level_of(bridge)
	return ride_minutes(absi(LotScript.level_of(from_floor) - level)) + ride_minutes(absi(LotScript.level_of(to_floor) - level)) \
			+ (gap[1] - gap[0] + 2 + WALK_COLUMNS_PER_MINUTE - 1) / WALK_COLUMNS_PER_MINUTE + BRIDGE_FIXED_MINUTES


## True when a trip between these two floors, in different buildings, goes by a sky bridge: one stands and it is no dearer
## than the street. The one rule Trips and the cost both use.
func prefers_bridge(floors: FloorsScript, from_floor: int, to_floor: int) -> bool:
	var bridge := bridge_cost(floors, from_floor, to_floor)
	return bridge >= 0 and bridge <= street_cost(floors, from_floor, to_floor)


## Door-to-door estimate in whole minutes between a place on `from_floor` in building `from_building` and one on
## `to_floor` in `to_building`: 0 in the same building, else the cheaper of the street and the best bridge. Cached per
## (floor, floor) while the floors are unchanged (a bridge built or removed starts it over).
func cost_between(floors: FloorsScript, from_floor: int, from_building: int, to_floor: int, to_building: int) -> int:
	if from_building == to_building or floors.gap_range().is_empty():
		return 0
	if _cache_revision != floors.revision or _cache_floors != floors.get_instance_id():
		_cost_cache.clear()
		_cache_revision = floors.revision
		_cache_floors = floors.get_instance_id()
	var key := LotScript.level_of(from_floor) * 4096 + LotScript.level_of(to_floor)
	if _cost_cache.has(key):
		return _cost_cache[key]
	var street := street_cost(floors, from_floor, to_floor)
	var bridge := bridge_cost(floors, from_floor, to_floor)
	var cost := street if bridge < 0 else mini(street, bridge)
	_cost_cache[key] = cost
	return cost


## crossing_cost(from_room, to_room): see the file comment. A room that has no place (none, or not built) costs 0.
func crossing_cost(floors: FloorsScript, grid: GridScript, from_room: int, to_room: int) -> int:
	var from := grid.run_of(from_room) if from_room >= 0 else ([] as Array[int])
	var to := grid.run_of(to_room) if to_room >= 0 else ([] as Array[int])
	if from.is_empty() or to.is_empty():
		return 0
	return cost_between(floors, from[0], floors.building_of(from[1]), to[0], floors.building_of(to[1]))


## A draw weight from a crossing cost: WEIGHT_BASE less the minutes, at least 1. Same building (cost 0) weighs the most.
static func weight_for(cost: int) -> int:
	return maxi(1, WEIGHT_BASE - cost)


## True when a round trip over `cost` one-way minutes fits a lunch window: the round trip may use half of it, the other
## half is for eating.
static func fits_lunch(cost: int, window: int) -> bool:
	return 2 * cost <= window / 2


## Counts a trip begun by street or over the bridge on `bridge_floor`, and remembers it for the person's diary.
func note(person_id: int, mode: int, bridge_floor: int, building_entered: int) -> void:
	if mode == MODE_STREET:
		street_today += 1
	else:
		bridge_today += 1
		by_bridge[bridge_floor] = int(by_bridge.get(bridge_floor, 0)) + 1
	_noted += 1
	_last_cross[person_id] = [mode, bridge_floor, building_entered, _noted]


## The person's latest crossing as [mode, bridge floor (0 by street), building entered, nth counted], or empty.
func last_crossing(person_id: int) -> Array:
	return _last_cross.get(person_id, [])


## The crossings today by one bridge floor; the day's figure resets at settle.
func bridge_walkers(floor_number: int) -> int:
	return int(by_bridge.get(floor_number, 0))


## At the end of the day: today's counts become the last day's and start again.
func settle_day() -> void:
	street_last = street_today
	bridge_last = bridge_today
	last_by_bridge = by_bridge
	street_today = 0
	bridge_today = 0
	by_bridge = {}


## [] while nothing has been counted (so a one-tower tower's state is unchanged), else
## [street today, bridge today, street last, bridge last, rows, (floor, today, last) per row].
func state_ints() -> Array[int]:
	var seen: Array = by_bridge.keys()
	for f: int in last_by_bridge.keys():
		if not seen.has(f):
			seen.append(f)
	seen.sort()
	var ints: Array[int] = []
	if street_today == 0 and bridge_today == 0 and street_last == 0 and bridge_last == 0 and seen.is_empty():
		return ints
	ints.append_array([street_today, bridge_today, street_last, bridge_last, seen.size()] as Array[int])
	for f: int in seen:
		ints.append_array([f, int(by_bridge.get(f, 0)), int(last_by_bridge.get(f, 0))] as Array[int])
	return ints


## True when ints is a state_ints() result: empty, or whole non-negative ints with the row count matching its length.
static func valid_ints(ints: Variant) -> bool:
	if not ints is Array:
		return false
	var a: Array = ints
	if a.is_empty():
		return true
	for value: Variant in a:
		if typeof(value) != TYPE_INT or (value as int) < 0:
			return false
	return a.size() >= 5 and (a[4] as int) <= MAX_BRIDGE_ROWS and a.size() == 5 + 3 * (a[4] as int)


func load_ints(ints: Array) -> void:
	street_today = 0
	bridge_today = 0
	street_last = 0
	bridge_last = 0
	by_bridge = {}
	last_by_bridge = {}
	_last_cross.clear()
	if ints.is_empty():
		return
	street_today = ints[0]
	bridge_today = ints[1]
	street_last = ints[2]
	bridge_last = ints[3]
	for n in (ints[4] as int):
		var at := 5 + n * 3
		if ints[at + 1] > 0:
			by_bridge[ints[at]] = ints[at + 1]
		if ints[at + 2] > 0:
			last_by_bridge[ints[at]] = ints[at + 2]
