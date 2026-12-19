extends RefCounted
## Trips keeps the routes it finds between steps (#455): the cache must never change a result. The mixed fixture stepped
## from the morning arrivals through the first rush ends on the state_hash recorded on main before the cache, and the
## cache and the hall-queue index (Rooms._halls, #638) agree with what they stand for at the end.

const Mixed := preload("res://tools/bench_mixed.gd")
const TestHallIndex := preload("res://tests/test_hall_index.gd")

const SAMPLE := 3000  ## Cache entries the held-route check looks at.
const TICKS := 1000  ## From 8:48: the morning arrivals, the day and the first lunch.
const PINNED := -7125586487906065110  ## Re-pinned for #636 (walks into a shaft now ride the car). Re-pinned for #606 (couriers at lunch). Earlier: re-pinned for #83 (lunch walkers). state_hash after TICKS on bench_mixed seed 42, recorded on main at c3d16cc. Re-pinned for #586 (the 20-day calendar and event pacing change the clock and events state). Re-pinned for #713 (a birth day per person, ages and life records in the state; life draws change).


static func run(check: Callable) -> void:
	var t := Mixed.build(42)
	for _i in TICKS:
		t.step()
	check.call(t.people.count() > 0, "the mixed fixture has people")
	check.call(t.trips._cache.size() > 0, "trips cached the routes it found")
	var got := t.state_hash()
	check.call(got == PINNED, "state_hash after the morning rush matches the pinned value (got %d)" % got)
	_held_routes_are_current(t, check)
	_held_routes_survive_other_cars(t, check)
	var queued: Array[int] = t.rooms.queued_ids()
	check.call(TestHallIndex.index_matches(t.rooms), "the hall-queue index holds exactly the queued people (%d)" % queued.size())
	var again := Tower.new()
	var loaded := again.load_state(t.save())
	check.call(loaded and TestHallIndex.index_matches(again.rooms) and again.rooms.queued_ids() == queued, "a loaded tower rebuilds the hall-queue index")


## Every cached route that Trips would still hand out for the cars waiting now (the exact check or the lenient one)
## is the route a fresh search gives. Bounded: at most SAMPLE entries, each with at most CACHE_VARIANTS variants.
static func _held_routes_are_current(t: Tower, check: Callable) -> void:
	var trips: Trips = t.trips
	trips._memo_waiting_set = {}
	for key: int in t.rooms.waiting_keys():
		trips._memo_waiting_set[key] = true
	var checked := 0
	var lenient_only := 0
	var wrong := 0
	var keys: Array = trips._cache.keys()
	for n in mini(keys.size(), SAMPLE):
		var key: int = keys[n]
		var to_x := key % 1024
		var rest := key / 1024
		var to_floor := rest % 256 - 16
		rest /= 256
		var from_x := rest % 1024
		var from_floor := rest / 1024 - 16
		for held: Array in trips._cache[key]:
			var exact: bool = trips._reads_hold(held[0] as PackedInt32Array)
			if not exact and not trips._reads_hold_lenient(held):
				continue
			var fresh: Dictionary = Routes.find(t.floors, t.rooms, t.grid, from_floor, from_x, to_floor, to_x, false, trips._memo_waiting_set)
			checked += 1
			lenient_only += 0 if exact else 1
			if fresh["reason"] != held[2] or (held[1] != null and str(fresh["legs"]) != str(held[1])):
				wrong += 1
	check.call(checked > 0 and wrong == 0, "held routes equal a fresh search (%d checked, %d only by the lenient rule, %d wrong)" % [checked, lenient_only, wrong])



## The lenient rule's bound (#699): with the waiting cars changed at some of the stops a held route's search looked at, a
## held route Trips would still hand out is the route a fresh search gives for the changed cars. Bounded like the above.
static func _held_routes_survive_other_cars(t: Tower, check: Callable) -> void:
	var trips: Trips = t.trips
	var now: Dictionary = {}
	for key: int in t.rooms.waiting_keys():
		now[key] = true
	var checked := 0
	var by_bound := 0
	var wrong := 0
	var keys: Array = trips._cache.keys()
	for n in mini(keys.size(), SAMPLE):
		var key: int = keys[n]
		var to_x := key % 1024
		var rest := key / 1024
		var to_floor := rest % 256 - 16
		rest /= 256
		var from_x := rest % 1024
		var from_floor := rest / 1024 - 16
		for held: Array in trips._cache[key]:
			var reads: PackedInt32Array = held[0]
			var changed: Dictionary = now.duplicate()
			for at in reads.size():
				if (at * 7 + n * 3) % 5 < 2:  # some of the stops it looked at, in a way that varies from route to route
					var stop := reads[at] >> 1
					if changed.has(stop):
						changed.erase(stop)
					else:
						changed[stop] = true
			trips._memo_waiting_set = changed
			var exact: bool = trips._reads_hold(reads)
			if not exact and not trips._reads_hold_lenient(held):
				continue
			var fresh: Dictionary = Routes.find(t.floors, t.rooms, t.grid, from_floor, from_x, to_floor, to_x, false, changed)
			checked += 1
			by_bound += 0 if exact else 1
			if fresh["reason"] != held[2] or (held[1] != null and str(fresh["legs"]) != str(held[1])):
				wrong += 1
	check.call(checked > 0 and wrong == 0, "held routes equal a fresh search with other cars waiting (%d checked, %d only by the lenient rule, %d wrong)" % [checked, by_bound, wrong])
