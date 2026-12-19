extends RefCounted
## Performance work (4.10) must not change the sim. Pins the state hash of a small benchmark
## tower (tools/bench_tower.gd), whose value was taken before the optimisations and must stay the
## same, and checks the shortcuts the route search and tenancy now use against the plain answers.

const TowerSim := preload("res://scripts/sim/tower.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const Bench := preload("res://tools/bench_tower.gd")

const SMALL_TICKS := 400
const SMALL_HASH := -4548088978855443250  ## Re-pinned for #636 (a walk into a shaft now joins the hall queue and rides, so people reach upper floors by car). Re-pinned for #83 (the commerce ints gain the lunch walker list; the 24 offices have no lunch place, so their walkers leave at noon). Re-pinned for #439 (the food demand opens in the bench tower: 24 offices, no lunch places). Re-pinned for #409 (the VIP ints gain the air-arrival stream, its draw day and result). Re-pinned for #373 (the fire ints gain the charred-room count, 0 in the bench tower). Re-pinned for #383 (the commerce ints gain the visitors-today count). Re-pinned for #287 (life events saved state). Hash of the small tower after SMALL_TICKS ticks, from main without the #108 speed-ups (after #114; re-pinned for #146: the hotel adds one count to the hashed state). Re-pinned for #150: the commerce ints (verified: without them the hash is the previous pin). Re-pinned for #148: the housekeeping ints (one count, no stations in the bench tower).  Re-pinned for #149: the pests ints (no hotel rooms in the bench tower). Re-pinned for #153: the commerce ints gain a vacancy count (0 in the bench tower). Re-pinned for #154: the commerce ints gain the visitors inside and when they leave. Re-pinned for #168: the demands int (0 in the bench tower). Re-pinned after merging main (#167) and for #169 (security is placeable, so the 2-star security demand is logged). Re-pinned for #170 (medical is placeable, so its demand can log). Re-pinned for #171 (the recycling ints: last hour, two flags, a count; the bench tower has no centres). Re-pinned for #172 (parking is placeable, so its demand can log). Re-pinned for #173 (the VIP ints, saved and hashed). Re-pinned for #228 (the bench shafts now build the floor of their machine rooms). Re-pinned for #188 (the schedule block, a count of 0 in the bench tower). Re-pinned for #214 (the event scheduler ints: its stream state and counters, no kinds in the bench tower). Re-pinned for #217 (the fire ints; the fire kind is registered, rolls count). Re-pinned for #218 (the threat ints and kind). Re-pinned for #259 (the rooms ints gain the stacked-link layer: a count of 0 in the bench tower). Re-pinned for #286 (each person gains mood and low-day ints, and the mood shock and who was inside for it are saved). Re-pinned for #586 (the 20-day calendar and event pacing change the clock and events state). Re-pinned for #713 (a birth day per person, ages and life records in the state; life draws change).


## What a scan of the whole grid for stairs and escalators finds, in scan order: [floor, column, escalator].
static func _scanned_links(t: TowerSim) -> Array:
	var found: Array = []
	var seen: Dictionary = {}
	for floor_number in range(GridScript.FLOOR_MIN, GridScript.FLOOR_MAX + 1):
		if not GridScript.is_valid_floor(floor_number) or t.lot.above(floor_number) == 0:
			continue
		for column in GridScript.WIDTH_UNITS:
			var id := t.rooms.link_at(floor_number, column)
			if id == GridScript.EMPTY or seen.has(id) or not RoomsScript.is_stair_kind(t.rooms.kind_of(id)):
				continue
			seen[id] = true
			found.append([floor_number, column, t.rooms.kind_of(id) == "escalator"])
	return found


static func run(check: Callable) -> void:
	var small := Bench.build(42, 24, 3)
	check.call(Bench.office_count(small) == 24 and small.rooms.total_cars() == 24, "the small benchmark tower has 24 offices and 24 cars")
	for _i in SMALL_TICKS:
		small.step()
	check.call(small.people.count() == 144, "the small benchmark tower houses 144 workers")
	check.call(small.state_hash() == SMALL_HASH, "the small benchmark tower reaches the same state hash as before the speed-ups (%d)" % small.state_hash())

	# Stairs and escalators come out of the route search in the order a grid scan finds them.
	var t := Bench.build(42, 6, 2)
	t.floors.fill_span(-1, 0, 399)
	t.floors.fill_span(-2, 0, 399)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 5, 60)
	t.rooms.place_escalator(t.grid, t.floors, t.ledger, 0, 3, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 3, 30)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, -2, 10)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, -1, 14)
	var scanned := _scanned_links(t)
	check.call(scanned.size() == 5, "five stairs and escalators are placed")
	check.call(RoutesScript._stair_spots(t.rooms, t.grid) == scanned, "route search lists stairs in grid scan order")

	# Worker counts per room match the one-room count.
	var counts := small.people.worker_counts()
	var same := true
	for id in small.rooms.room_ids():
		if int(counts.get(id, 0)) != small.people.workers_in(id):
			same = false
	check.call(same, "worker_counts agrees with workers_in for every room")

	# The waiting keys say what car_waiting_at says, for every stop of every shaft, mid-morning.
	var agree := true
	for _i in 200:
		small.step()
		var keys := small.rooms.waiting_keys()
		for shaft in small.rooms.shaft_ids():
			for stop in small.rooms.stops_of(shaft):
				if small.rooms.car_waiting_at(shaft, stop) != keys.has(shaft * 1000 + stop + 100):
					agree = false
	check.call(agree, "waiting_keys agrees with car_waiting_at")
