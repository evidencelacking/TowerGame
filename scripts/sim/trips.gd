class_name Trips
extends RefCounted
## Trip executor (3.5/3.6): moves people whose trip is requested along a route and charges
## stress for the time spent waiting and travelling. Once per sim minute. Runs before
## People.tick, so a trip requested at one minute waits that minute (waiting stress, and the
## seam for elevator queues) and starts at the next. Derived from People, so nothing is saved.
## Every value below is a guess, tunable.

const DifficultyScript := preload("res://scripts/sim/difficulty.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const CrossingScript := preload("res://scripts/sim/crossing.gd")
const RushScript := preload("res://scripts/sim/rush.gd")

const WALK_COLUMNS_PER_MINUTE := 20  ## Guess: columns walked in a sim minute.
const STAIRS_MINUTES := 2  ## Guess: minutes per stairs segment.
const STRESS_PER_TRAVEL_MINUTE := 3  ## Guess: stress for each minute in transit.
const ESCALATOR_MINUTES := 1  ## Guess: minutes per escalator segment (it never waits).
const STRESS_PER_QUEUE_MINUTE := STRESS_PER_TRAVEL_MINUTE  ## Waiting for a car builds stress at the stairs rate (owner, #96); tune in playtest.
const STRESS_PER_WAIT_MINUTE := 3  ## Guess: stress for each minute spent requested before moving.
const STRESS_RECOVERY_PER_MINUTE := 1  ## Guess: stress lost each idle minute.
const STRESS_NO_ROUTE := 30  ## Guess: stress when a trip has no route and is given up.
const NO_ROUTE_RETRY_MINUTES := 30  ## Guess: minutes before a given-up trip is requested again.
const GROUND_FLOOR := 1
const WARM_PAIRS := 6  ## Routes warmed per person: between home, work and outside (the daily commute, both ways).
const WARM_LOOKS_PER_MINUTE := 400  ## Pairs the warm-up looks at in a minute (a cached one costs a lookup).
const WARM_SEARCHES_PER_MINUTE := 10  ## Route searches a minute may hold, trips included, before the warm-up stops (#455).
const SPECULATE_SEARCHES_PER_TICK := 64  ## Route searches a tick between minutes may make ahead of the starts (a spike a minute becomes a few smaller ones).
const CACHE_LIMIT := 100000  ## Routes kept between steps before the cache starts over: a few megabytes at most.
const CACHE_VARIANTS := 32  ## Routes kept per pair of ends, each for a different set of waiting cars.
const WARN_EVERY_TICKS := 2550  ## One day of ticks (the clock's six periods): the unreachable-trip warning repeats no sooner.

var _last_minute: int = -1  ## Not saved: resume() sets it after a load.
var _cache: Dictionary = {}  ## (from floor, from x, to floor, to x) -> [[waiting reads, route or null, reason], ...]; see _find_legs. Not saved.
var _cache_key: Array[int] = []  ## Floors and room layout the cache is for (Routes' own cache key); a change empties it.
var _epoch: Dictionary = {}  ## key -> the _cache entry in use, for as long as the waiting cars and the layout are as they were: no re-check of its reads.
var _layout_known: bool = false  ## _cache_key is current for this step.
var _memo_waiting: Array[int] = []  ## rooms.waiting_keys() as last read.
var _memo_waiting_set: Dictionary = {}  ## The same keys as {key: true}, for Routes.find.
var _waiting_known: bool = false  ## _memo_waiting is current: no car can have moved or been called since it was read (#427).
var _first_minutes: int = -1  ## Set by _find_between: minutes of the route's first walking stretch, or -1 when it starts with a ride or there is none. Not saved.
var _warm_at: int = 0  ## Next (person, pair) the idle-minute route warm-up looks at (#455). Not saved.
var _warm_fresh: bool = true  ## The cache has started over: the warm-up goes round again. Not saved.
var _warm_to: int = 0  ## Where the warm-up stops: the pairs there were when the cache last started over; 0 until then. Not saved.
var _searches: int = 0  ## Route searches made so far (cache misses), so the warm-up can keep to its budget per minute. Not saved.
var weather: Object = null  ## Set by Tower (#712).
var crossing: CrossingScript = null  ## Set by Tower (#712): prices the street and counts the crossings. Without it a trip between the towers goes by a bridge or not at all.
var raining: bool = false  ## Set each tick from the weather (#712): a street walk takes twice as long in the rain. Not saved.
var _ahead: PackedInt32Array = PackedInt32Array()  ## The people whose trip was requested at this minute: they start at the next one. Not saved.
var _ahead_known: bool = false  ## _ahead has been read this minute.
var blocked_transfers: int = 0  ## People this step whose trip needed a second transfer; Tower logs it and clears it. Not saved.
var _routes: Dictionary = {}  ## person id -> legs of the trip under way; a cache, rebuilt from trip_from and the goal.


## After a load: the minute's work was already done before the save.
func resume(clock: Object) -> void:
	_last_minute = clock.minute_of_day()
	_routes.clear()
	_cache.clear()
	_epoch.clear()
	_cache_key = []
	_warm_fresh = true


const LEG_INTS := 6  ## A saved leg: kind, floor, from_x, to_x, to_floor, shaft (-1 off an elevator).


## The routes of the trips under way, for the save (#636): id, leg count, then LEG_INTS per leg, ascending by id. A route
## depends on which cars were waiting when the trip started, which a load cannot know, so it is kept rather than found again.
func routes_ints(people: PeopleScript) -> Array[int]:
	var ids: Array = _routes.keys()
	ids.sort()
	var out: Array[int] = []
	for id: int in ids:
		var i := people.index_of(id)
		if i == -1 or (people.trip_state(i) != PeopleScript.TRIP_MOVING and people.trip_state(i) != PeopleScript.TRIP_RIDING):
			continue  # a finished or given-up trip's entry is never read again
		var legs: Array = _routes[id]
		out.append(id)
		out.append(legs.size())
		for leg: Dictionary in legs:
			out.append_array([leg["kind"], leg["floor"], leg["from_x"], leg["to_x"], leg["to_floor"], int(leg.get("shaft", -1))])
	return out


## The legs of the person's trip under way, or empty when none is known; for the view, which must not change them.
func route_of(person_id: int) -> Array:
	return _routes.get(person_id, [])


## True when ints is a routes_ints() result: every value an int, every leg count whole and in range.
static func valid_routes(ints: Variant) -> bool:
	if not ints is Array:
		return false
	var a: Array = ints
	for value: Variant in a:
		if typeof(value) != TYPE_INT:
			return false
	var n := 0
	while n < a.size():  # n grows by at least 2 each pass
		if n + 2 > a.size() or (a[n + 1] as int) < 0:
			return false
		n += 2 + (a[n + 1] as int) * LEG_INTS
	return n == a.size()


## After resume(): the saved routes of the trips under way (a valid_routes() array; empty in a save from before #636,
## whose trips find their routes again as they used to).
func load_routes(ints: Array) -> void:
	_routes.clear()
	var n := 0
	while n < ints.size():  # n grows by at least 2 each pass; valid_routes checked the counts
		var id: int = ints[n]
		var count: int = ints[n + 1]
		n += 2
		var legs: Array = []
		for _k in count:
			var leg := {"kind": ints[n], "floor": ints[n + 1], "from_x": ints[n + 2], "to_x": ints[n + 3], "to_floor": ints[n + 4]}
			if ints[n] == RoutesScript.ELEVATOR:
				leg["shaft"] = ints[n + 5]
			legs.append(leg)
			n += LEG_INTS
		_routes[id] = legs


## Whole minutes a route takes: walked columns (rounded up) plus stairs segments, at least 1.
static func route_minutes(legs: Array) -> int:
	var columns := 0
	var minutes := 0
	for leg: Dictionary in legs:
		if leg["kind"] == RoutesScript.WALK:
			columns += absi((leg["to_x"] as int) - (leg["from_x"] as int))
		elif leg["kind"] == RoutesScript.STAIRS:
			minutes += STAIRS_MINUTES
		elif leg["kind"] == RoutesScript.ESCALATOR:
			minutes += ESCALATOR_MINUTES
		elif leg["kind"] == RoutesScript.STREET:
			minutes += CrossingScript.street_minutes((leg["to_x"] as int) - (leg["from_x"] as int))  # the walk across the gap and the fixed outdoor cost (#712)
	minutes += (columns + WALK_COLUMNS_PER_MINUTE - 1) / WALK_COLUMNS_PER_MINUTE
	return maxi(1, minutes)


## The legs from first up to (not including) the next elevator leg: one walking stretch.
static func segment(legs: Array, first: int) -> Array:
	var out: Array = []
	for n in range(first, legs.size()):
		if legs[n]["kind"] == RoutesScript.ELEVATOR:
			break
		out.append(legs[n])
	return out


## Where the walking stretch that starts at `first` ends: the index of the next elevator leg, or legs.size() (segment's end).
static func _stretch_end(legs: Array, first: int) -> int:
	var n := first
	var size := legs.size()
	while n < size and legs[n]["kind"] != RoutesScript.ELEVATOR:
		n += 1
	return n


## route_minutes of the legs from `first` up to `end`, without making the array of them.
## A street walk (#712) counts its minutes, twice over in the rain.
func _stretch_minutes(legs: Array, first: int, end: int) -> int:
	var columns := 0
	var minutes := 0
	for n in range(first, end):
		var leg: Dictionary = legs[n]
		var kind: int = leg["kind"]
		if kind == RoutesScript.WALK:
			columns += absi((leg["to_x"] as int) - (leg["from_x"] as int))
		elif kind == RoutesScript.STAIRS:
			minutes += STAIRS_MINUTES
		elif kind == RoutesScript.ESCALATOR:
			minutes += ESCALATOR_MINUTES
		elif kind == RoutesScript.STREET:
			minutes += CrossingScript.street_minutes((leg["to_x"] as int) - (leg["from_x"] as int)) * (2 if raining else 1)
	minutes += (columns + WALK_COLUMNS_PER_MINUTE - 1) / WALK_COLUMNS_PER_MINUTE
	return maxi(1, minutes)


var queue_pct: int = 100  ## Elevator patience (#639): percent of the queue time before riders give up. Set by Tower, not saved.
var rush_report: RefCounted = null  ## The rush report card (#582), set by Tower: told when a queued rider's stress rises.


## Called once per tick. Acts once per sim minute.
func tick(clock: Object, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	_layout_known = false
	_waiting_known = false
	var minute: int = clock.minute_of_day()
	if minute == _last_minute:
		return
	_last_minute = minute
	_ahead = []
	_ahead_known = false
	var period: int = clock.period()
	raining = weather != null and weather.is_raining(clock)
	var passenger_shafts: int = rooms.passenger_shaft_count() if RushScript.is_rush(period) else 0
	var crowd: Dictionary = rooms.queue_lengths() if passenger_shafts >= RushScript.MIN_PASSENGER_SHAFTS else {}  # person id -> hall queue length (#191)
	var counting: bool = rush_report != null and rush_report.is_active()  # the rush report card (#582) counts who gives up
	for id: int in rooms.queued_ids():  # waiting in an elevator hall queue (#94)
		var queued: int = people.index_of(id)
		if queued != -1:
			people.add_stress(queued, DifficultyScript.queue_stress(STRESS_PER_QUEUE_MINUTE + RushScript.waiting_extra(period, passenger_shafts, int(crowd.get(id, 0))), queue_pct))
			if counting:
				rush_report.on_stress(id, people.stress_of(queued))
	if not floors.has_lobby():
		return
	var entry: Array[int] = [GROUND_FLOOR, floors.lobby_span()[0]]  # left-edge entry, outside the tower
	var searches_before := _searches
	for i in people.idle_minute(STRESS_RECOVERY_PER_MINUTE):  # idle people ease inside it; everyone else is idle with nothing to ease, for whom this minute changes nothing (#454)
		match people.trip_state(i):
			PeopleScript.TRIP_REQUESTED:
				people.add_stress(i, STRESS_PER_WAIT_MINUTE)
				_start(i, floors, rooms, grid, people, entry)
			PeopleScript.TRIP_MOVING:
				people.add_stress(i, STRESS_PER_TRAVEL_MINUTE)
				if people.spend_trip_minute(i) == 0:
					_segment_done(i, floors, rooms, grid, people, entry)  # ride the next elevator, or arrive (#636)
			PeopleScript.TRIP_RIDING:
				pass  # queued for a car (stress above, at STRESS_PER_QUEUE_MINUTE) or riding one
			_:
				pass  # idle: eased inside idle_minute
	_warm_routes(searches_before, floors, rooms, grid, people, entry)


## Called at the end of every tick, after the cars have moved and the people have asked for their trips (#455, #699):
## searches ahead the routes of those who will start at the next minute, so that the first tick of that minute does not
## make every search a rush needs in one go. What is found is a cache entry for the waiting cars as they stand at the end
## of this tick, which is how the next tick finds them; it is used then only if the stops its search looked at are still
## as they were (_find_between), so a trip gets the route it would have got with no look ahead, and a miss costs a search
## then, as before. Searches only: it changes no person. At most SPECULATE_SEARCHES_PER_TICK searches a tick.
func look_ahead(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	if not floors.has_lobby():
		return
	if not _ahead_known or not people.trip_requests.is_empty():  # a minute's requests are made in its first tick
		_ahead_known = true
		_ahead = people.requested_indices()
	if _ahead.is_empty():
		return
	_layout_known = false
	_waiting_known = false
	var entry: Array[int] = [GROUND_FLOOR, floors.lobby_span()[0]]
	var blocked := blocked_transfers  # a look ahead is not a trip
	var before := _searches
	var count := people.count()
	for i: int in _ahead:
		if _searches - before >= SPECULATE_SEARCHES_PER_TICK:
			break
		if i < count and people.trip_state(i) == PeopleScript.TRIP_REQUESTED:
			_find_between(floors, rooms, grid, entry, people.location_of(i), people.goal_room(i))
	blocked_transfers = blocked


## Fills the route cache ahead of the rush (#455): the commute routes cost a search each the first time, and the whole
## tower asking at 8:00 made one tick of dozens of them. Between minutes with little else to search, look at a few of the
## people's home, work and outside pairs; the cache is a cache, so what a trip gets is the same either way.
func _warm_routes(searches_before: int, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript, entry: Array[int]) -> void:
	var total := people.count() * WARM_PAIRS
	if _warm_fresh:
		_warm_fresh = false
		_warm_at = 0
		_warm_to = total
	if _warm_at >= _warm_to:
		return
	var blocked := blocked_transfers  # warming is not a trip
	for _look in WARM_LOOKS_PER_MINUTE:
		if _searches - searches_before >= WARM_SEARCHES_PER_MINUTE:
			break
		if _warm_at >= mini(_warm_to, total):
			break
		var i := _warm_at / WARM_PAIRS
		var pair := _warm_at % WARM_PAIRS
		_warm_at += 1
		var home := people.home_of(i)
		var work := people.work_of(i)
		var from := PeopleScript.NONE
		var to := PeopleScript.NONE
		match pair:
			0:
				from = home
				to = work
			1:
				from = work
				to = home
			2:
				to = home
			3:
				to = work
			4:
				from = home
			_:
				from = work
		if from == to:
			continue
		_find_between(floors, rooms, grid, entry, from, to)
	blocked_transfers = blocked


const THEATRE_KIND := "movie_theatre"  ## Theatre.KIND (not preloaded here: Theatre reads People and Tenancy, which read Trips).


## The ground lobby a trip between these rooms uses where one end is outside (#623): the entry of the building the room at
## the other end stands in (the start room's, else the goal's), so nobody enters at the first lobby for a room in the
## second. On a one-lobby tower it is `entry` itself. By position alone: no chance in it.
static func entry_near(floors: FloorsScript, grid: GridScript, entry: Array[int], from_room: int, goal_room: int) -> Array[int]:
	if floors.lobby_spans().size() < 2:
		return entry
	var run: Array[int] = grid.run_of(from_room) if from_room != PeopleScript.NONE else ([] as Array[int])
	if run.is_empty() and goal_room != PeopleScript.NONE:
		run = grid.run_of(goal_room)
	if run.is_empty():
		return entry
	return [GROUND_FLOOR, floors.entry_x_for(run[1])] as Array[int]


func _spot(room: int, grid: GridScript, entry: Array[int]) -> Array[int]:
	if room == PeopleScript.NONE:
		return entry
	var run := grid.run_of(room)
	return entry if run.is_empty() else run


func _start(i: int, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript, entry: Array[int]) -> void:
	var legs: Variant = _find_between(floors, rooms, grid, entry, people.location_of(i), people.goal_room(i))
	if legs == null:
		_give_up(i, people)
		return
	people.start_trip(i, 1)  # sets the start room; the first stretch is set below
	_routes[people.id_at(i)] = legs
	if crossing != null and floors.lobby_spans().size() >= 2:
		_note_crossing(i, legs, floors, people)
	if _first_minutes >= 0:  # a walking first stretch: its minutes were worked out with the route
		people.set_segment(i, 0, _stretch_minutes(legs, 0, _stretch_end(legs, 0)) if raining else _first_minutes)
	else:
		_enter_leg(i, 0, legs, rooms, people)


## The route for person i from the room `from_room` to their goal, or null when there is none.
func _find_legs(i: int, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript, entry: Array[int], from_room: int) -> Variant:
	return _find_between(floors, rooms, grid, entry, from_room, people.goal_room(i))


## The route from `from_room` to `goal_room` (either may be NONE: outside), or null when there is none.
func _find_between(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, entry: Array[int], from_room: int, goal_room: int) -> Variant:
	_know_layout(floors, rooms, grid)
	var pair := -1 - (from_room + 2) * 4194304 - (goal_room + 2)  # below zero: no route key is, so it shares _epoch with them
	if _epoch.has(pair):  # the same two rooms again while nothing changed: the route as it was, without finding the ends
		var same: Array = _epoch[pair]
		if same[2] == RoutesScript.TOO_MANY_TRANSFERS:
			blocked_transfers += 1
		_first_minutes = same[3]
		return same[1]
	var near := entry_near(floors, grid, entry, from_room, goal_room)
	var from := _spot(from_room, grid, near)
	var to: Array[int] = near
	if goal_room != PeopleScript.NONE:
		to = grid.run_of(goal_room)
		if not to.is_empty() and rooms.kind_of(goal_room) == THEATRE_KIND:
			to[0] = grid.lot.above(to[0])  # the audience enters at the theatre's top floor (#557)
	if to.is_empty():
		return null
	if crossing != null and from_room != PeopleScript.NONE and goal_room != PeopleScript.NONE and floors.lobby_spans().size() >= 2 and floors.building_of(from[1]) != floors.building_of(to[1]):
		return _find_across(floors, rooms, grid, from, to)  # between the two towers (#712): never keyed by room pair
	return _cached_find(floors, rooms, grid, from, to, pair)


## The route cache is for this tower and these waiting cars (see _cached_find): once a step, not once a route.
func _know_layout(floors: FloorsScript, rooms: RoomsScript, grid: GridScript) -> void:
	if not _layout_known:  # the tower changes only between steps: once a step, not once a route
		var layout: Array[int] = [floors.get_instance_id(), floors.revision, rooms.layout_revision, grid.get_instance_id(), rooms.get_instance_id()]
		if layout != _cache_key:
			_cache.clear()
			_epoch.clear()
			_cache_key = layout
			_warm_fresh = true
		_layout_known = true
	if not _waiting_known:  # reading it sorts every car's state: once per change, not once per route
		var waiting := rooms.waiting_keys()
		if waiting != _memo_waiting:
			_memo_waiting = waiting
			_epoch.clear()
			_memo_waiting_set = {}
			for key: int in waiting:
				_memo_waiting_set[key] = true
		_waiting_known = true


## A trip between the two towers (#712): over a sky bridge when one stands and is no dearer than the street (Crossing),
## else out by the ground lobby, across the gap on foot (a STREET leg) and in by the other. The bridge route is the router's
## own; where it finds none (the bridge was taken down, or nothing links the floors) the trip goes by the street.
func _find_across(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, from: Array[int], to: Array[int]) -> Variant:
	if crossing.prefers_bridge(floors, from[0], to[0]):
		var over: Variant = _cached_find(floors, rooms, grid, from, to)
		if over != null:
			return over
	var spans := floors.lobby_spans()
	var from_building := floors.building_of(from[1])
	var door_out: int = (spans[0][1] if from_building == 0 else spans[1][0]) as int  # each building's lobby edge that faces the gap
	var door_in: int = (spans[1][0] if from_building == 0 else spans[0][1]) as int
	var out: Variant = _cached_find(floors, rooms, grid, from, [GROUND_FLOOR, door_out] as Array[int])
	var back: Variant = _cached_find(floors, rooms, grid, [GROUND_FLOOR, door_in] as Array[int], to)
	if out == null or back == null:
		return null
	var legs: Array = (out as Array).duplicate()
	legs.append({"kind": RoutesScript.STREET, "floor": GROUND_FLOOR, "from_x": door_out, "to_x": door_in, "to_floor": GROUND_FLOOR})
	legs.append_array(back as Array)
	_first_minutes = -1 if legs[0]["kind"] == RoutesScript.ELEVATOR else route_minutes(segment(legs, 0))
	return legs


## Counts a trip that crosses between the towers, by the street or over a bridge, and charges the street's fixed stress (#712).
func _note_crossing(i: int, legs: Array, floors: FloorsScript, people: PeopleScript) -> void:
	var gap := floors.gap_range()
	var entered := 0
	for leg: Dictionary in legs:
		if leg["kind"] == RoutesScript.STREET:
			entered = floors.building_of(leg["to_x"] as int)
			crossing.note(people.id_at(i), CrossingScript.MODE_STREET, 0, entered)
			people.add_stress(i, CrossingScript.STREET_STRESS + (CrossingScript.STREET_STRESS if raining else 0))
			return
		if leg["kind"] == RoutesScript.WALK and floors.has_bridge_at(leg["floor"] as int, gap[0]) and mini(leg["from_x"] as int, leg["to_x"] as int) <= gap[0] and maxi(leg["from_x"] as int, leg["to_x"] as int) >= gap[1]:
			crossing.note(people.id_at(i), CrossingScript.MODE_BRIDGE, leg["floor"] as int, floors.building_of(leg["to_x"] as int))
			return


## The router's answer for two spots, cached (see below); sets _first_minutes.
func _cached_find(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, from: Array[int], to: Array[int], pair: int = 0) -> Variant:
	_know_layout(floors, rooms, grid)
	# A route depends on the two ends, the tower (floors and layout: the cache's key) and which cars are waiting, and on
	# the cars only through the stops the search looked at (Routes.find's reads_out). So a route found once is the route
	# again for any later query between the same ends while the tower is unchanged and those stops are as they were:
	# people leaving one room for the same goal, and the same trip on another day, share one search. Callers only read
	# the legs, so the cached array is handed out as it is.
	var key := (((from[0] + 16) * 1024 + from[1]) * 256 + to[0] + 16) * 1024 + to[1]  # unique on every lot (#621): floors B10 to 130, columns below 1024
	if _epoch.has(key):
		var again: Array = _epoch[key]
		if pair != 0:
			_epoch[pair] = again
		if again[2] == RoutesScript.TOO_MANY_TRANSFERS:
			blocked_transfers += 1
		_first_minutes = again[3]
		return again[1]
	var variants: Array = []
	if _cache.has(key):
		variants = _cache[key]
		for held: Array in variants:
			if _reads_hold(held[0] as PackedInt32Array) or _reads_hold_lenient(held):
				_epoch[key] = held
				if pair != 0:
					_epoch[pair] = held
				if held[2] == RoutesScript.TOO_MANY_TRANSFERS:
					blocked_transfers += 1
				_first_minutes = held[3]
				return held[1]
	_searches += 1
	var reads := PackedInt32Array()
	var bounds := PackedInt32Array()
	var route: Dictionary = RoutesScript.find(floors, rooms, grid, from[0], from[1], to[0], to[1], false, _memo_waiting_set, reads, bounds)
	var found: Variant = null if route["reason"] != RoutesScript.OK else route["legs"]
	if route["reason"] == RoutesScript.TOO_MANY_TRANSFERS:
		blocked_transfers += 1
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
		_epoch.clear()
		_warm_fresh = true
		variants = []
	var seen: Dictionary = {}
	var unique := PackedInt32Array()
	var unique_bounds := PackedInt32Array()  # per unique read: the least of its entries' bounds
	for at in reads.size():
		var read := reads[at]
		if seen.has(read):
			var place: int = seen[read]
			unique_bounds[place] = mini(unique_bounds[place], bounds[at])
		else:
			seen[read] = unique.size()
			unique.append(read)
			unique_bounds.append(bounds[at])
	if variants.size() >= CACHE_VARIANTS:
		variants.pop_front()
	var first := -1
	if found != null:
		var found_legs: Array = found
		if found_legs.is_empty() or found_legs[0]["kind"] != RoutesScript.ELEVATOR:
			first = route_minutes(segment(found_legs, 0))
	var rides := PackedInt32Array()  # the waiting-car keys of the stops the route boards at
	if found != null:
		for leg: Dictionary in found:
			if leg["kind"] == RoutesScript.ELEVATOR:
				rides.append((leg["shaft"] as int) * 1000 + (leg["floor"] as int) + 100)
	var made: Array = [unique, found, route["reason"], first, rides, unique_bounds, route.get("cost", 0)]
	variants.append(made)
	_epoch[key] = made
	if pair != 0:
		_epoch[pair] = made
	_cache[key] = variants
	_first_minutes = first
	return found


## True when the waiting cars are as a search saw them at every stop it looked at (see Routes.find's reads_out).
func _reads_hold(reads: PackedInt32Array) -> bool:
	for read: int in reads:
		if _memo_waiting_set.has(read >> 1) != ((read & 1) == 1):
			return false
	return true


## True when a held route is still the route though the cars at some stops it looked at are not as it saw them. A stop
## whose car was waiting and no longer is only makes boarding there dearer, so a route that never boards there stays the
## cheapest, with the same tie-breaks. A stop that was not waiting and now is can make a route boarding there up to
## BOARDING_DISCOUNT cheaper (at most two boardings a route, so at most twice that): the held route stays when every such
## stop's bound (Routes.find's bounds_out: no route boarding there cost less than it) less that is still above the held
## route's cost, so none of them can match it, let alone win a tie. A refusal depends on the layout alone (reachability,
## not cost). held is a _cache variant: [reads, route, reason, first minutes, boarding keys, bounds, cost].
func _reads_hold_lenient(held: Array) -> bool:
	if held[1] == null:
		return true
	var boards: PackedInt32Array = held[4]
	var reads: PackedInt32Array = held[0]
	var gained := 0  # stops that were not waiting and are now
	for read: int in reads:
		var now := _memo_waiting_set.has(read >> 1)
		if now == ((read & 1) == 1):
			continue
		if boards.has(read >> 1):
			return false
		if now:
			gained += 1
	if gained == 0:
		return true
	var discount := mini(gained, RoutesScript.MAX_ELEVATORS) * RoutesScript.BOARDING_DISCOUNT
	var bounds: PackedInt32Array = held[5]
	var cost: int = held[6]
	for at in reads.size():
		var read := reads[at]
		if (read & 1) == 0 and _memo_waiting_set.has(read >> 1) and bounds[at] - discount <= cost:
			return false
	return true


## The person's route: cached, or rebuilt from where the trip started (null if it can't be).
func _legs_of(i: int, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript, entry: Array[int]) -> Variant:
	var id := people.id_at(i)
	if not _routes.has(id):
		var legs: Variant = _find_legs(i, floors, rooms, grid, people, entry, people.trip_from(i))
		if legs == null:
			return null
		_routes[id] = legs
	return _routes[id]


func _give_up(i: int, people: PeopleScript) -> void:
	_routes.erase(people.id_at(i))
	people.give_up_trip(i, NO_ROUTE_RETRY_MINUTES)
	people.add_stress(i, STRESS_NO_ROUTE)


## The person is at the start of leg `leg`: walk the stretch up to the next elevator, or ride.
func _enter_leg(i: int, leg: int, legs: Array, rooms: RoomsScript, people: PeopleScript) -> void:
	if leg < legs.size() and legs[leg]["kind"] == RoutesScript.ELEVATOR:
		var l: Dictionary = legs[leg]
		var result := rooms.join_queue(people.id_at(i), l["shaft"], l["floor"], l["to_floor"])
		# A hall call only joins the list of calls no car has taken yet (Rooms.place_call), so which cars are waiting is unchanged.
		if result != RoomsScript.OK:
			_give_up(i, people)
			return
		people.set_riding(i, leg)
		return
	people.set_segment(i, leg, _stretch_minutes(legs, leg, _stretch_end(legs, leg)))


## A walking stretch ended: ride the next elevator, or arrive.
func _segment_done(i: int, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript, entry: Array[int]) -> void:
	var legs: Variant = _legs_of(i, floors, rooms, grid, people, entry)
	if legs == null:
		_give_up(i, people)
		return
	var next := _stretch_end(legs, people.trip_leg(i))
	if next >= legs.size():
		_routes.erase(people.id_at(i))
		people.finish_trip(i)
	else:
		_enter_leg(i, next, legs, rooms, people)


## After the cars have moved: people who alighted at their ride's destination carry on.
## Only reads the log while somebody is riding, so other users of it are left alone.
func collect_arrivals(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	if people.riding_count() == 0 or not floors.has_lobby():
		return
	var entry: Array[int] = [GROUND_FLOOR, floors.lobby_span()[0]]
	_layout_known = false
	_waiting_known = false  # the cars have moved since the last read
	for event: Array in rooms.take_alighted():
		var i := people.index_of(event[0])
		if i == -1 or people.trip_state(i) != PeopleScript.TRIP_RIDING:
			continue
		var legs: Variant = _legs_of(i, floors, rooms, grid, people, entry)
		if legs == null:
			_give_up(i, people)
			continue
		var leg: int = people.trip_leg(i)
		if leg >= legs.size() or legs[leg]["to_floor"] != event[1]:
			continue
		if leg + 1 >= legs.size():
			_routes.erase(people.id_at(i))
			people.finish_trip(i)
		else:
			_enter_leg(i, leg + 1, legs, rooms, people)

	# A rider whose shaft was bulldozed is neither queued nor in a car: the trip is given up.
	var aboard := rooms.elevator_people()  # one pass, not one per rider: thousands ride at a rush (#636)
	for i in people.rider_indices():
		if people.trip_state(i) == PeopleScript.TRIP_RIDING and not aboard.has(people.id_at(i)):
			_give_up(i, people)
