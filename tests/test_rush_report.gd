extends RefCounted
## The rush-hour report card (#582): per-shaft counters over a scripted rush, the minimum-riders floor, comparison with the
## last rush of the same day type, no report for an empty or weekend rush, the red card once per rush, and save/load.

const TowerSim := preload("res://scripts/sim/tower.gd")
const RushReportScript := preload("res://scripts/sim/rush_report.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const SaveMigration := preload("res://scripts/sim/save_migration.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const TestDispatch := preload("res://tests/test_dispatch.gd")
const RushCard := preload("res://scripts/view/rush_card.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")

const DAY := ClockScript.DAY_TICKS


## A tower with one shaft and one car, and `people` people, at the start of a day.
static func _tower(people: int) -> TowerSim:
	var t := TestDispatch._setup([1] as Array[int])
	for _i in people:
		t.people.add_person(-1, -1, t.rng)
	return t


## Puts the clock `ticks` into day `day` (0 is the first), and steps once so the report sees it.
static func _at(t: TowerSim, day: int, ticks: int) -> void:
	t.clock.set_to_tick(day * DAY + ticks)
	t.step()


## Queues `count` people (from first id) at floor 1 for floor 30 at the stress given, and steps until nobody waits.
static func _ride(t: TowerSim, first: int, count: int, stress: int) -> void:
	for pid in range(first, first + count):
		t.people.set_stress(t.people.index_of(pid), stress)
		t.rooms.join_queue(pid, TestDispatch._id(t), 1, 30)
	for _i in 400:
		if t.rooms.queued_ids().is_empty():
			break
		t.step()


## Runs the clock past the end of the morning rush so the report closes.
static func _end(t: TowerSim, day: int) -> void:
	t.clock.set_to_tick(day * DAY + ClockScript.PERIOD_1_TICKS - 1)
	t.step()
	t.step()


static func _logged(t: TowerSim) -> int:
	var n := 0
	for i in t.messages.count():
		if t.messages.entry(i)[1] == MessagesScript.RUSH_REPORT:
			n += 1
	return n


static func run(check: Callable) -> void:
	# Counters over a scripted rush: 8 riders on one shaft, 17-seat car, no stress.
	var t := _tower(40)
	_at(t, 0, 10)
	check.call(t.rush_report.is_active(), "the morning rush starts counting at its first tick")
	_ride(t, 0, 8, 0)
	_end(t, 0)
	var shaft := TestDispatch._id(t)
	var last: Dictionary = t.rush_report.last
	check.call(t.rush_report.serial == 1 and not t.rush_report.is_active() and _logged(t) == 1, "a rush with riders ends in one report and one log entry")
	var line: Dictionary = last["lines"][0]
	check.call(last["riders"] == 8 and line["shaft"] == shaft and line["riders"] == 8, "the shaft's riders are counted at boarding")
	check.call(line["worst_wait"] >= line["avg_wait"] / 10 and line["avg_wait"] >= 0 and line["gave_up"] == 0 and not last["red"], "a calm rush has waits, nobody gave up and no red card")
	check.call(not last["compared"] and line["previous"] == RushReportScript.NO_PREVIOUS, "the first rush of its day type has no comparison")
	var pack := RushReportScript.unpack(RushReportScript.pack_a(5, 7), RushReportScript.pack_b(12, 3))
	check.call(pack == ([5, 7, 12, 3] as Array[int]), "a log entry carries the period, worst shaft, wait and gave-up count")

	# The floor: a shaft with fewer than 5 riders is hidden, but the log still says the rush happened.
	var few := _tower(10)
	_at(few, 0, 10)
	_ride(few, 0, RushReportScript.MIN_RIDERS - 1, 0)
	_end(few, 0)
	check.call((few.rush_report.last["lines"] as Array).is_empty() and few.rush_report.last["riders"] == 4 and _logged(few) == 1, "a shaft under the minimum riders is left off the card")

	# Empty tower and weekend: no report, no log.
	var empty := _tower(0)
	_at(empty, 0, 10)
	_end(empty, 0)
	check.call(empty.rush_report.serial == 0 and _logged(empty) == 0, "an empty tower reports nothing")
	var weekend := _tower(10)
	_at(weekend, 4, 10)
	check.call(not weekend.rush_report.is_active() and weekend.clock.is_weekend(), "no rush is counted at the weekend")
	check.call(RushReportScript.key_of(1, true) != RushReportScript.key_of(1, false) and not RushReportScript.REPORT_AT_WEEKENDS, "weekday and weekend rushes compare separately")

	# Comparison: the next weekday's morning compares with the last weekday's, across the weekend.
	var cmp := _tower(40)
	_at(cmp, 3, 10)
	_ride(cmp, 0, 8, 0)
	_end(cmp, 3)
	var first_avg: int = cmp.rush_report.last["lines"][0]["avg_wait"]
	_at(cmp, 5, 10)  # day 5 is the next WD1: day 4 was the weekend
	check.call(cmp.clock.is_weekday() and cmp.rush_report.is_active(), "the next weekday's rush starts counting")
	_ride(cmp, 8, 8, 0)
	_end(cmp, 5)
	var second: Dictionary = cmp.rush_report.last
	check.call(cmp.rush_report.serial == 2 and second["compared"] and second["lines"][0]["previous"] == first_avg, "a weekday rush is compared with the previous weekday's, skipping the weekend")

	# A previous rush with fewer than the minimum riders on the shaft gives no comparison.
	var thin := _tower(40)
	_at(thin, 3, 10)
	_ride(thin, 0, RushReportScript.MIN_RIDERS - 1, 0)
	_end(thin, 3)
	_at(thin, 5, 10)
	_ride(thin, 8, 8, 0)
	_end(thin, 5)
	check.call(thin.rush_report.last["compared"] and thin.rush_report.last["lines"][0]["previous"] == RushReportScript.NO_PREVIOUS, "a thin previous rush on the shaft gives no comparison line")

	# Determinism: two identical runs through a rush hash the same at every stage, and the report is in the hash.
	var twin_a := _tower(40)
	var twin_b := _tower(40)
	var same := true
	for twin: TowerSim in [twin_a, twin_b]:
		_at(twin, 0, 10)
		_ride(twin, 0, 8, 0)
	same = twin_a.state_hash() == twin_b.state_hash()
	var mid_hash := twin_a.state_hash()
	_end(twin_a, 0)
	_end(twin_b, 0)
	check.call(same and twin_a.state_hash() == twin_b.state_hash() and twin_a.state_hash() != mid_hash, "two identical runs through a rush hash the same")
	var plain := twin_a.state_hash()
	twin_a.rush_report.serial += 1
	check.call(twin_a.state_hash() != plain, "the report is part of the state hash")

	# Gave up: stress at the limit counts once, a dropped queue counts once, the worst-first ranking and the red card.
	var angry := _tower(40)
	_at(angry, 0, 10)
	for pid in 6:
		angry.rooms.join_queue(pid, TestDispatch._id(angry), 5, 30)
	angry.rush_report.on_stress(0, RushReportScript.GIVE_UP_STRESS)
	angry.rush_report.on_stress(0, RushReportScript.GIVE_UP_STRESS + 5)
	angry.rush_report.on_stress(1, RushReportScript.GIVE_UP_STRESS - 1)
	angry.rooms.set_shaft_stop(TestDispatch._id(angry), 5, false)  # the queue at floor 5 is dropped
	_end(angry, 0)
	check.call(angry.rush_report.last["gave_up"] == 6 and angry.rush_report.last["riders"] == 0, "gave up: stress at the limit counts once and a dropped queue counts the rest")

	# The card: pops once for a red rush, never for a calm one, and the setting turns it off.
	var red := _tower(40)
	_at(red, 0, 10)
	_ride(red, 0, 8, 150)
	_end(red, 0)
	check.call(red.rush_report.last["red"], "stressed riders make the rush red")
	var card := RushCard.new()
	card.bind(_tower(0), null)
	card.tower = red
	card._seen = 0
	ViewSettings.rush_card = true
	card.refresh()
	check.call(card.panel.visible and card._box.get_child_count() >= 4, "a red rush pops the card up")
	card.dismiss()
	card.refresh()
	check.call(not card.panel.visible, "the card pops up once per rush")
	var calm_card := RushCard.new()
	calm_card.bind(t, null)
	calm_card._seen = 0
	calm_card.refresh()
	check.call(not calm_card.panel.visible, "a calm rush gets no card")
	var off_card := RushCard.new()
	off_card.bind(red, null)
	off_card._seen = 0
	ViewSettings.rush_card = false
	off_card.refresh()
	ViewSettings.rush_card = true
	check.call(not off_card.panel.visible, "the setting turns the popup off")
	var target := RushCard.jump_target(red, TestDispatch._id(red))
	check.call(target.y > 0.0 and target.x > 0.0, "the Go button's target is the shaft's middle")
	check.call(RushCard.line_text(red, red.rush_report.last["lines"][0], false).contains("riders") and not RushCard.shaft_name(red, TestDispatch._id(red)).contains(str(TestDispatch._id(red))), "a line reads in words, without the internal id")

	for node: Node in [card, calm_card, off_card]:
		node.free()  # orphan view nodes would leak their text-server resources

	# Save and load: a rush under way and the memory of the last one survive, and the hash matches.
	var mid := _tower(40)
	_at(mid, 0, 10)
	_ride(mid, 0, 8, 0)
	for pid in range(8, 12):
		mid.rooms.join_queue(pid, TestDispatch._id(mid), 1, 30)
	var data := mid.save()
	var copy := TowerSim.new(0)
	check.call(copy.load_state(data) and copy.rush_report.state_ints() == mid.rush_report.state_ints() and copy.state_hash() == mid.state_hash() and mid.rush_report.is_active(), "a rush in progress survives save and load")
	check.call(RushReportScript.valid_ints(mid.rush_report.state_ints()) and RushReportScript.valid_ints(RushReportScript.rest_ints()) and not RushReportScript.valid_ints([1, 2]), "saved ints are checked for shape")
	var old := data.duplicate(true)
	old.erase("rush_report")
	old["version"] = 65
	var upgraded := SaveMigration.migrate(old, TowerSim.SAVE_VERSION)
	check.call(upgraded.get("rush_report", []) == RushReportScript.rest_ints(), "a v65 save gains an at-rest rush report")
