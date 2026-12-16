extends RefCounted
## Follow the crowd (#635): the fourth schedule mode sends an idle, empty car at once to the stop of its
## shaft with the most people queued.

const TowerSim := preload("res://scripts/sim/tower.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const CarsScript := preload("res://scripts/sim/cars.gd")
const TestDispatch := preload("res://tests/test_dispatch.gd")
const TestBoarding := preload("res://tests/test_boarding.gd")
const TestSchedule := preload("res://tests/test_schedule.gd")


## Queues count people at a floor for a destination without placing a hall call (join_queue would call a car).
static func _crowd_at(t: TowerSim, first_id: int, count: int, floor_number: int, dest: int) -> void:
	for pid in range(first_id, first_id + count):
		t.rooms._queue[pid] = [pid, TestDispatch._id(t), floor_number, dest]
	t.rooms._reindex_queue()


## A car sent to the top (away from its home at floor 1), stepped until it idles there, then the mode set.
static func _idle_at_top(mode: int) -> TowerSim:
	var t := TestBoarding._setup([1] as Array[int], 40)
	t.rooms.send_car(0, 30)
	for _n in 40:
		t.step()
		if t.rooms._cars[0][CarsScript.FLOOR] == 30 and t.rooms._cars[0][CarsScript.STATE] == CarsScript.IDLE:
			break
	TestSchedule._put(t, 0, mode, 0, 0)
	return t


static func run(check: Callable) -> void:
	# Mode 3 is accepted and saved; the old modes load unchanged.
	var t := TestBoarding._setup([1] as Array[int], 0)
	var id := TestDispatch._id(t)
	check.call(TestSchedule._put(t, 2, RoomsScript.MODE_CROWD, 0, 0) == RoomsScript.OK and t.rooms.schedule_field(id, 2, 0) == 3, "follow the crowd is a schedule mode")
	TestSchedule._put(t, 4, RoomsScript.MODE_BOTTOM, 3, 0)
	var u := TowerSim.new(0)
	check.call(u.load_state(t.save()) and u.state_hash() == t.state_hash() and u.rooms.schedule_field(id, 2, 0) == 3 and u.rooms.schedule_field(id, 4, 0) == 2, "mode 3 and an older mode survive a save")

	# An empty car idle at the top leaves at once for 20 people queued at the bottom; in normal mode it dwells first.
	var crowd := _idle_at_top(RoomsScript.MODE_CROWD)
	check.call(crowd.rooms._cars[0][CarsScript.FLOOR] == 30 and crowd.rooms._cars[0][CarsScript.STATE] == CarsScript.IDLE, "fixture: the car idles at the top")
	_crowd_at(crowd, 0, 20, 1, 10)
	crowd.step()
	check.call(crowd.rooms._cars[0][CarsScript.STATE] == CarsScript.MOVING and crowd.rooms._cars[0][CarsScript.DIR] == -1, "follow the crowd sends the idle car toward the queue on the next tick")
	var normal := _idle_at_top(RoomsScript.MODE_NORMAL)
	_crowd_at(normal, 0, 20, 1, 10)
	normal.step()
	check.call(normal.rooms._cars[0][CarsScript.STATE] == CarsScript.IDLE, "in normal mode the same car waits out the dwell")
	var ticks := 1
	while normal.rooms._cars[0][CarsScript.STATE] == CarsScript.IDLE and ticks < 20:
		normal.step()
		ticks += 1
	check.call(ticks >= 3 and ticks <= CarsScript.IDLE_DWELL / CarsScript.TICK_UNITS + 2, "in normal mode it leaves after IDLE_DWELL")
	# With nobody queued, follow-crowd keeps the dwell then goes home.
	var none := _idle_at_top(RoomsScript.MODE_CROWD)
	none.step()
	check.call(none.rooms._cars[0][CarsScript.STATE] == CarsScript.IDLE and not none.rooms.crowd_stop.has(id), "with nobody queued the crowd car keeps its dwell")

	# The crowd stop: most queued, both directions counted, ties to the lowest floor, none when empty.
	var tie := TestBoarding._setup([1] as Array[int], 40)
	TestSchedule._put(tie, 0, RoomsScript.MODE_CROWD, 0, 0)
	tie.rooms.refresh_crowd_stops()
	check.call(not tie.rooms.crowd_stop.has(id), "no crowd stop when nobody is queued")
	_crowd_at(tie, 0, 3, 20, 25)
	_crowd_at(tie, 3, 3, 12, 1)
	_crowd_at(tie, 6, 3, 25, 1)
	tie.rooms.refresh_crowd_stops()
	check.call(tie.rooms.crowd_stop.get(id, -1) == 12, "a tie goes to the lowest floor")
	_crowd_at(tie, 9, 1, 20, 1)  # floor 20 now has 3 up and 1 down: 4 in all
	tie.rooms.refresh_crowd_stops()
	check.call(tie.rooms.crowd_stop.get(id, -1) == 20, "both directions at a floor count together")
	var a := _idle_at_top(RoomsScript.MODE_CROWD)
	var b := _idle_at_top(RoomsScript.MODE_CROWD)
	_crowd_at(a, 0, 5, 1, 10)
	_crowd_at(b, 0, 5, 1, 10)
	for _n in 30:
		a.step()
		b.step()
	check.call(a.state_hash() == b.state_hash(), "two runs of follow the crowd give the same state hash")

	# The panel offers the mode, with text saying what it does.
	var panel: GDScript = load("res://scripts/view/elevator_window.gd")
	check.call(panel.MODE_TEXT.size() == RoomsScript.MODE_CROWD + 1 and panel.MODE_TEXT[RoomsScript.MODE_CROWD].begins_with("Follow the crowd"), "the panel describes all four modes")
