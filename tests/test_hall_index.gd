extends RefCounted
## The hall index (#638): Rooms keeps each shaft's hall queues per floor and direction so a car stop touches only its
## own riders, and counts pending calls by hall so placing one needs no scan. It is derived state and must never change a result: boarding order at a busy stop stays first come,
## first served per direction, and after random joins, boardings, stop changes, a resize, a save and a bulldoze the
## index still matches a full scan of the queue.

const TowerSim := preload("res://scripts/sim/tower.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const CarsScript := preload("res://scripts/sim/cars.gd")
const TestDispatch := preload("res://tests/test_dispatch.gd")
const TestBoarding := preload("res://tests/test_boarding.gd")
const TestRooms := preload("res://tests/test_rooms.gd")
const Command := TowerSim.Command

const BUSY_FLOOR := 15
const CROWD := 60  ## Every third person goes down, the rest up: 20 down, 40 up.


## True when the hall index matches a full scan of the queue: the same halls, the same people in arrival order (the
## very entries in the queue), a rising serial per queued person, first_queued_dir naming the first arrival's way, and
## the pending-call count by hall matching a scan of the calls.
static func index_matches(rooms: RoomsScript) -> bool:
	var expected: Dictionary = {}  # hall key -> person ids in arrival order
	var first_dir: Dictionary = {}  # shaft * 1000 + floor + 500 -> [shaft, floor, direction of the first arrival there]
	for entry: Array in rooms._queue.values():
		var dir := CarsScript.dir_to(entry[2], entry[3])
		var key := RoomsScript._hall_key(entry[1], entry[2], dir)
		if not expected.has(key):
			expected[key] = []
		expected[key].append(entry[0])
		var spot: int = int(entry[1]) * 1000 + int(entry[2]) + 500
		if not first_dir.has(spot):
			first_dir[spot] = [entry[1], entry[2], dir]
	if expected.size() != rooms._halls.size():
		return false
	for key: int in expected:
		if not rooms._halls.has(key):
			return false
		var ids: Array = []
		for entry: Array in rooms._halls[key]:
			if not rooms._queue.has(entry[0]) or not is_same(rooms._queue[entry[0]], entry):
				return false
			ids.append(entry[0])
		if ids != expected[key]:
			return false
	for spot: int in first_dir:
		var at: Array = first_dir[spot]
		if rooms.first_queued_dir(at[0], at[1]) != at[2]:
			return false
	if rooms._queue_serial.size() != rooms._queue.size():
		return false
	var calls: Dictionary = {}  # the pending-call count by hall key, from a scan of the calls
	for call: Array in rooms._calls:
		var key := RoomsScript._hall_key(call[CarsScript.CALL_SHAFT], call[CarsScript.CALL_FLOOR], call[CarsScript.CALL_DIR])
		calls[key] = int(calls.get(key, 0)) + 1
	if calls != rooms._call_count:
		return false
	var last := -1
	for id: int in rooms._queue.keys():
		if not rooms._queue_serial.has(id) or int(rooms._queue_serial[id]) <= last:
			return false
		last = rooms._queue_serial[id]
	return true


## Appends to order (boarding order) the ids now riding any car that are not yet in seen.
static func _note_boarders(t: TowerSim, seen: Dictionary, order: Array[int]) -> void:
	for n in t.rooms.total_cars():
		for id: int in t.rooms.riders_of(n):
			if not seen.has(id):
				seen[id] = true
				order.append(id)


static func run(check: Callable) -> void:
	_busy_stop(check)
	_random_ops(check)


## Sixty people in mixed directions at one floor, one car of 17: each way boards in arrival order, a full car leaves
## the rest queued in order, and the calls stay for both ways.
static func _busy_stop(check: Callable) -> void:
	var t := TestBoarding._setup([1] as Array[int], CROWD)
	var id := TestDispatch._id(t)
	var downs: Array[int] = []
	var ups: Array[int] = []
	for pid in CROWD:
		if pid % 3 == 0:
			t.rooms.join_queue(pid, id, BUSY_FLOOR, 5)
			downs.append(pid)
		else:
			t.rooms.join_queue(pid, id, BUSY_FLOOR, 25)
			ups.append(pid)
	check.call(t.rooms.queue_at(id, BUSY_FLOOR).size() == CROWD and index_matches(t.rooms), "sixty people queue at one floor, indexed")
	var seen: Dictionary = {}
	var order: Array[int] = []
	for _i in 60:
		t.step()
		_note_boarders(t, seen, order)
		if not order.is_empty():
			break
	var cap := t.rooms.car_capacity(id)
	check.call(t.rooms.riders_of(0) == downs.slice(0, cap), "the first arrival goes down, so the first 17 going down board, in arrival order")
	check.call(t.rooms._cars[0][CarsScript.LOAD] == cap, "the car leaves full")
	var left: Array[int] = []
	for pid in CROWD:
		if not seen.has(pid):
			left.append(pid)
	check.call(t.rooms.queue_at(id, BUSY_FLOOR) == left and index_matches(t.rooms), "everyone left behind still waits, in arrival order")
	var pending_up := false
	var pending_down := false
	for call: Array in t.rooms.calls():
		if call[CarsScript.CALL_FLOOR] == BUSY_FLOOR:
			pending_up = pending_up or call[CarsScript.CALL_DIR] == CarsScript.UP
			pending_down = pending_down or call[CarsScript.CALL_DIR] == CarsScript.DOWN
	check.call(pending_up and pending_down, "calls stay pending both ways for those left behind")
	for _i in 1500:
		if seen.size() == CROWD:
			break
		t.step()
		_note_boarders(t, seen, order)
	var down_order: Array[int] = []
	var up_order: Array[int] = []
	for pid: int in order:
		if pid % 3 == 0:
			down_order.append(pid)
		else:
			up_order.append(pid)
	check.call(seen.size() == CROWD and down_order == downs and up_order == ups, "everyone boards, and each way boards first come, first served (%d of %d)" % [seen.size(), CROWD])
	check.call(t.rooms._queue.is_empty() and t.rooms._halls.is_empty(), "the queue and its index empty out")


## A small deterministic generator, so the test needs no engine randomness.
static func _next(state: Array[int], below: int) -> int:
	state[0] = (state[0] * 1103515245 + 12345) % 2147483648
	return (state[0] / 65536) % below


## Random joins, ticks (boardings), stop changes, a shrink, a save and a bulldoze, checking the index each time.
static func _random_ops(check: Callable) -> void:
	var t := TestBoarding._setup([1, 20] as Array[int], 200)
	var id := TestDispatch._id(t)
	var state: Array[int] = [638]
	var ok := true
	var most := 0
	var seen: Dictionary = {}
	var order: Array[int] = []
	var off: Array[int] = []
	for i in 600:
		var roll := _next(state, 20)
		if roll < 12:  # a few people at once, so queues build
			for _j in 4:
				var pid := _next(state, 200)
				var from := 1 + _next(state, 30)
				var to := 1 + _next(state, 30)
				if not t.rooms.in_elevator(pid):
					t.rooms.join_queue(pid, id, from, to)
		elif roll < 18:
			t.step()
			_note_boarders(t, seen, order)
		else:
			var f := 2 + _next(state, 28)
			if f != 20:
				t.rooms.set_shaft_stop(id, f, off.has(f))
				if off.has(f):
					off.erase(f)
				else:
					off.append(f)
		if i == 300:
			var again := TowerSim.new()
			ok = ok and again.load_state(t.save()) and index_matches(again.rooms) and again.state_hash() == t.state_hash()
			ok = ok and again.rooms.queued_ids() == t.rooms.queued_ids()
		if i == 400:
			ok = ok and TestRooms._send(t, Command.RESIZE_SHAFT, [id, 1, 25] as Array[int]) == RoomsScript.OK
		most = maxi(most, t.rooms._queue.size())
		ok = ok and index_matches(t.rooms)
	check.call(ok, "the index matches a full scan after every random join, tick, stop change, the shrink and a reload")
	check.call(most >= 30 and seen.size() >= 50, "the random run was busy (queue up to %d, %d boarded)" % [most, seen.size()])
	TestRooms._send(t, Command.BULLDOZE, [5, 100] as Array[int])
	check.call(t.rooms._queue.is_empty() and t.rooms._halls.is_empty() and index_matches(t.rooms), "bulldozing the shaft empties the queue and the index")
