extends RefCounted
## The follow diary (#581): lines come only from real sim state on a scripted office morning (the
## plan, the walk to the lift, the wait and the shaft ridden, stress at each trip), the newest 24 are
## kept, the diary ends when the person is removed, and following never changes the state hash.

const TowerSim := preload("res://scripts/sim/tower.gd")
const TestTenancy := preload("res://tests/test_tenancy.gd")
const TestOfficeDay := preload("res://tests/test_office_day.gd")
const TestElevatorRoutes := preload("res://tests/test_elevator_routes.gd")
const TestPersonWindow := preload("res://tests/test_person_window.gd")
const FollowDiary := preload("res://scripts/view/follow_diary.gd")

const MORNING_TICKS := 450  ## From 8:30 through the arrivals and the 10:30 break.


## An office on floor 11 reachable only by a local lift (the tower of the elevator route tests), with its
## workers hired, sent home, and outside at 8:30 on the next day.
static func _lift_tower() -> TowerSim:
	var t := TestElevatorRoutes._office_tower(7)
	TestTenancy._run_at(t, TestTenancy.MORNING_TICK)  # the workers are hired
	t.clock.set_to_tick(TestOfficeDay._tick_at(17 * 60 + 5, 0))
	for n in 90:  # and walk out at the end of the day
		t.step()
	t.clock.set_to_tick(TestOfficeDay._tick_at(8 * 60 + 30, 1))
	return t


## Steps minutes ticks; the diary observes after each one, as the window does every frame.
static func _run(t: TowerSim, diary: FollowDiary, minutes: int) -> void:
	for n in minutes:
		t.step()
		if diary != null:
			diary.observe(t)


static func _has(lines: Array[String], needle: String) -> bool:
	for line in lines:
		if needle in line:
			return true
	return false


static func run(check: Callable) -> void:
	var t := _lift_tower()
	for n in 5:
		t.step()
	check.call(t.people.count() > 0, "diary: the lift tower fills with workers")
	var id: int = t.people.id_at(0)
	var diary := FollowDiary.new()
	check.call(diary.begin(t, id) and diary.is_active(), "diary: following starts on a person")
	check.call(diary.events().size() == 1 and "works in Office, floor 11" in diary.events()[0], "diary: the first line names their work room")
	check.call(not FollowDiary.new().begin(t, 999999), "diary: following nobody refuses")

	_run(t, diary, MORNING_TICKS)
	var lines := diary.events()
	check.call(_has(lines, "Sets off from outside for Office, floor 11"), "diary: the morning trip says where from and to")
	check.call(_has(lines, "/300 ("), "diary: stress reads out of 300 with its band")
	check.call(_has(lines, "Boards the local elevator (column 100)"), "diary: boarding names the shaft ridden")
	check.call(_has(lines, "bound for floor 11") and _has(lines, "Gets off the local elevator (column 100) at floor 11"), "diary: the ride ends at the floor it was bound for")
	check.call(_has(lines, "Arrives at Office, floor 11 after"), "diary: arriving at work gives the trip length")
	check.call(_has(lines, "Break time"), "diary: the mid-morning break is noted")
	var stamped := true
	for line in lines:
		stamped = stamped and line.length() > 6 and line[0].is_valid_int()
	check.call(stamped and lines.size() <= FollowDiary.MAX_EVENTS, "diary: lines are time-stamped and at most %d are kept" % FollowDiary.MAX_EVENTS)

	# The ring keeps the newest 24 of a long day.
	_run(t, diary, 900)
	check.call(diary.events().size() <= FollowDiary.MAX_EVENTS and diary.events().size() > 0, "diary: a long day keeps no more than the newest %d lines" % FollowDiary.MAX_EVENTS)

	# The same seed, followed and not followed: the sim state hash is identical every few ticks.
	var followed := _lift_tower()
	var plain := _lift_tower()
	var d2 := FollowDiary.new()
	for n in 5:
		followed.step()
		plain.step()
	d2.begin(followed, followed.people.id_at(0))
	var same := followed.state_hash() == plain.state_hash()
	for n in 400:
		followed.step()
		plain.step()
		d2.observe(followed)
		if n % 20 == 0:
			same = same and followed.state_hash() == plain.state_hash()
	check.call(same and followed.state_hash() == plain.state_hash() and d2.events().size() > 1, "diary: the state hash is identical with and without following")

	# Removing the person's room ends the diary, and the window closes with it.
	var r := _lift_tower()
	for n in 5:
		r.step()
	var window := TestPersonWindow._window(r)
	var rid: int = r.people.id_at(0)
	window.open_person(rid)
	window.set_following(true)
	check.call(window.diary_lines().size() == 1, "diary: the window starts a diary when Follow is switched on")
	for n in 250:
		r.step()
		window._process(0.0)
	check.call(window.diary_lines().size() > 1, "diary: the window keeps adding lines while following")
	r.enqueue(TowerSim.Command.make(r.tick + 1, TowerSim.Command.BULLDOZE, [11, 110] as Array[int]))  # the office goes, and its workers
	r.step()
	r.step()
	window._process(0.0)
	check.call(r.people.index_of(rid) == -1 and not window.is_open() and window.diary_lines().is_empty(), "diary: removing the person ends the diary and closes the window")
	var gone := FollowDiary.new()
	gone.begin(r, rid)
	check.call(not gone.is_active() and gone.events().is_empty(), "diary: nothing is kept for a person who is gone")
	d2.end()
	check.call(d2.events().is_empty() and not d2.is_active(), "diary: ending clears the lines")

	# Not following costs nothing: a window that only shows a person holds no diary.
	var idle := TestPersonWindow._window(_lift_tower())
	check.call(idle.diary_lines().is_empty(), "diary: a window that is not following holds no diary")
	idle.free()
	window.free()
