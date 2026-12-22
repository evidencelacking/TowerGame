extends SceneTree
## Elevator dispatch metrics on the big fixture (#635): waits in the hall queues over one weekday.
## Run under timeout, output to a file, with args after `--`: mode=normal|crowd [seed=42]
## Builds the big tower (tools/bench_big.gd, clock at 8:48 of day 1), steps to 5:00 of day 2 (a weekday), then
## measures that day. mode=crowd sets follow-the-crowd (Rooms.MODE_CROWD) on every shaft in the three weekday slots.
## Per window (rush 1 5:00-9:00, arrivals 9:00-11:00, lunch 11:00-14:00, evening 17:00-21:00, by the minute the
## wait began) it prints: waits counted, mean / p95 / max wait in sim minutes (2.5 ticks each), the share who gave up
## (stress reached RushReport.GIVE_UP_STRESS), the share of car-ticks not idle for local and for express shafts, and
## the peak hall queue. Wait figures count only people who boarded within the day.
## outings=off switches the residents' outings off (#713) to set the waits against; day=weekend measures the weekend day (the
## fifth day) instead of the weekday: both outings=on|off runs of each give the lift waits with and without outings.

const BenchBig := preload("res://tools/bench_big.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const CarsScript := preload("res://scripts/sim/cars.gd")
const RushReportScript := preload("res://scripts/sim/rush_report.gd")

const DAY_TICKS := 2550
const WEEKDAY_SLOTS := 3
## Windows: name, first minute of day, end minute of day.
const WINDOWS: Array = [["rush 1 (5:00-9:00)", 300, 540], ["arrivals (9:00-11:00)", 540, 660], ["lunch (11:00-14:00)", 660, 840], ["evening (17:00-21:00)", 1020, 1260]]


## Stands between the rooms and the rush report: notes when each rider joined a queue and how long they waited,
## and passes every call on to the real report. It always reports active, so queue stress reaches it in every
## window and not only in the clock's rush periods.
class Tap extends RefCounted:
	var real: RefCounted = null
	var tick: int = 0  ## Set by the tool each tick.
	var minute: int = 0  ## Minute of day, set by the tool each tick.
	var joined: Dictionary = {}  ## person id -> [tick, minute]
	var waits: Array = []  ## [minute joined, wait in ticks]
	var gave_up: Array = []  ## minute joined, one per rider whose stress reached the give-up level
	var _gave: Dictionary = {}

	func is_active() -> bool:
		return true

	func on_join(person_id: int, shaft_id: int) -> void:
		joined[person_id] = [tick, minute]
		real.on_join(person_id, shaft_id)

	func on_board(person_id: int) -> void:
		if joined.has(person_id):
			var at: Array = joined[person_id]
			waits.append([at[1], tick - at[0]])
			joined.erase(person_id)
			_gave.erase(person_id)
		real.on_board(person_id)

	func on_leave(person_id: int) -> void:
		joined.erase(person_id)
		_gave.erase(person_id)
		real.on_leave(person_id)

	func on_stress(person_id: int, stress: int) -> void:
		if stress >= RushReportScript.GIVE_UP_STRESS and joined.has(person_id) and not _gave.has(person_id):
			_gave[person_id] = true
			gave_up.append(joined[person_id][1])
		real.on_stress(person_id, stress)


func _initialize() -> void:
	var mode := "normal"
	var seed_value := 42
	var outings_on := true
	var weekend := false
	for arg in OS.get_cmdline_user_args():
		if arg == "outings=off":
			outings_on = false
		elif arg == "day=weekend":
			weekend = true
		elif arg.begins_with("mode="):
			mode = arg.get_slice("=", 1)
		elif arg.begins_with("seed="):
			seed_value = int(arg.get_slice("=", 1))
	if mode != "normal" and mode != "crowd":
		print("FAIL: mode= is normal or crowd")
		quit(2)
		return
	var t := BenchBig.build(seed_value)
	t.outings.enabled = outings_on
	if mode == "crowd":
		for id: int in t.rooms.shaft_ids():
			for slot in WEEKDAY_SLOTS:
				t.rooms.set_schedule(id, slot, RoomsScript.MODE_CROWD, 0, 0)
	var tap := Tap.new()
	tap.real = t.rush_report
	t.rooms.rush_report = tap
	t.trips.rush_report = tap
	var started := Time.get_ticks_msec()
	var lead := DAY_TICKS * (4 if weekend else 1) + 0  # day 5 is the weekend
	for _i in lead - BenchBig.START_TICK:  # to 5:00 of day 2 (or of the weekend day)
		tap.tick = t.tick
		tap.minute = t.clock.minute_of_day()
		t.step()
	print("outings=%s day=%s mode=%s seed=%d: warmed through day 1 (%d people, %d shafts, %d cars), clock day %d minute %d" % ["on" if outings_on else "off", "weekend" if weekend else "weekday", mode, seed_value, t.people.count(), t.rooms.shaft_count(), t.rooms.total_cars(), t.clock.state_ints()[2], t.clock.minute_of_day()])
	tap.waits.clear()
	tap.gave_up.clear()
	var busy: Array = []  # per window: [local busy, local total, express busy, express total] in car-ticks
	var peak: Array[int] = []
	for _w in WINDOWS.size():
		busy.append([0, 0, 0, 0])
		peak.append(0)
	for _i in DAY_TICKS:
		var minute: int = t.clock.minute_of_day()
		tap.tick = t.tick
		tap.minute = minute
		t.step()
		var w := _window_of(minute)
		if w == -1:
			continue
		peak[w] = maxi(peak[w], t.rooms._queue.size())
		for car: Array in t.rooms._cars:
			var express: int = 2 if t.rooms.kind_of(car[CarsScript.SHAFT]) == "express_shaft" else 0
			busy[w][express + 1] += 1
			if car[CarsScript.STATE] != CarsScript.IDLE:
				busy[w][express] += 1
	print("measured in %.0f s" % [(Time.get_ticks_msec() - started) / 1000.0])
	print("| Window | Waits | Mean | p95 | Max | Gave up | Busy local / express | Peak queue |")
	print("|---|---|---|---|---|---|---|---|")
	for w in WINDOWS.size():
		var samples: Array[int] = []
		for entry: Array in tap.waits:
			if _window_of(entry[0]) == w:
				samples.append(entry[1])
		samples.sort()
		var gave := 0
		for minute: int in tap.gave_up:
			if _window_of(minute) == w:
				gave += 1
		var n := samples.size()
		var sum := 0
		for s in samples:
			sum += s
		var b: Array = busy[w]
		print("| %s | %d | %s | %s | %s | %s | %s / %s | %d |" % [WINDOWS[w][0], n, _minutes(sum, n), _minutes(samples[n * 95 / 100] if n > 0 else 0, 1), _minutes(samples[n - 1] if n > 0 else 0, 1), _percent(gave, n + gave), _percent(b[0], b[1]), _percent(b[2], b[3]), peak[w]])
	quit(0)


func _window_of(minute: int) -> int:
	for w in WINDOWS.size():
		if minute >= WINDOWS[w][1] and minute < WINDOWS[w][2]:
			return w
	return -1


## Ticks as sim minutes (2.5 ticks each) with one decimal: the mean of count waits totalling ticks.
func _minutes(ticks: int, count: int) -> String:
	if count == 0:
		return "-"
	var tenths := ticks * 4 / count  # ticks * 0.4 minutes, in tenths
	return "%d.%d" % [tenths / 10, tenths % 10]


func _percent(part: int, whole: int) -> String:
	if whole == 0:
		return "0%"
	var tenths := part * 1000 / whole
	return "%d.%d%%" % [tenths / 10, tenths % 10]
