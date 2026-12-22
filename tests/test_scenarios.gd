extends RefCounted
## Scenarios (#583): each loads from its data row, limits refuse placements with the right reason, the goal wins at or
## before the deadline and never after, fail conditions lose, funds are judged only at quarter starts, the state
## saves and loads, and the banner, cards and menu show it.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const ScenarioScript := preload("res://scripts/sim/scenario.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")

const ALL_IDS: Array[int] = [1, 2, 3]
const QUARTER_TICKS := ClockScript.DAY_TICKS * ClockScript.DAYS_PER_QUARTER


## A scenario tower whose scenario row is `row` (id 1), floors 2 to 12 built across so rooms can stack.
static func _tower(row: Dictionary, funds: int = 2000000) -> TowerSim:
	var t := TowerSim.new(3, funds)
	for f in range(2, 13):
		t.floors.fill_span(f, 0, 399)
	t.scenario.rows = {1: row}
	t.scenario.begin(1, t.clock)
	return t


static func _step_to_quarter_start(t: TowerSim) -> void:
	for _i in QUARTER_TICKS + 5:
		t.step()
		if t.clock.quarter_started:
			return


static func run(check: Callable) -> void:
	_data(check)
	_limits(check)
	_goal_timing(check)
	_funds_timing(check)
	_hotel_rooms(check)
	_save_load(check)
	_rescue(check)
	_views(check)
	_difficulty(check)


static func _data(check: Callable) -> void:
	check.call(ScenarioTable.ids() == ALL_IDS, "scenarios: three scenarios in the table")
	check.call(ScenarioTable.field(ScenarioTable.HOTEL_BOOM, "quarters") == 17 and ScenarioTable.field(ScenarioTable.RESCUE, "quarters") == 7 and ScenarioTable.field(ScenarioTable.SKYLINE, "quarters") == 16, "scenarios: Normal deadlines are 17, 7 and 16 quarters (#690)")
	check.call(ScenarioTable.field(ScenarioTable.HOTEL_BOOM, "stars") == 2 and ScenarioTable.field(ScenarioTable.HOTEL_BOOM, "hotel_rooms") == 60 and ScenarioTable.field(ScenarioTable.HOTEL_BOOM, "max_count") == {"office": 8} and ScenarioTable.field(ScenarioTable.HOTEL_BOOM, "funds") == 2000000, "scenarios: Hotel boom is 2 stars and 60 hotel rooms, at most 8 offices, $2,000,000")
	check.call(ScenarioTable.field(ScenarioTable.RESCUE, "stars") == 3 and ScenarioTable.field(ScenarioTable.RESCUE, "fail_funds_below") == -1000000, "scenarios: Rescue is 3 stars, lost below -$1,000,000")
	check.call(ScenarioTable.field(ScenarioTable.SKYLINE, "floor") == 60 and ScenarioTable.field(ScenarioTable.SKYLINE, "population") == 500 and ScenarioTable.field(ScenarioTable.SKYLINE, "funds_over") == 0, "scenarios: Skyline is floor 60, 500 people, funds above zero")
	for id in ScenarioTable.ids():
		var t := ScenarioStart.build(id)
		check.call(t.scenario.id == id and t.scenario.is_active(), "scenarios: %s starts active from its data" % ScenarioTable.title(id))
		check.call(t.difficulty == Difficulty.NORMAL, "scenarios: %s runs on Normal" % ScenarioTable.title(id))
	var boom := ScenarioStart.build(ScenarioTable.HOTEL_BOOM)
	check.call(boom.ledger.balance == 2000000 and boom.rooms.room_count() == 0, "scenarios: Hotel boom starts empty with $2,000,000")
	var plain := TowerSim.new(1)
	check.call(plain.scenario.id == 0 and not plain.scenario.is_active(), "scenarios: an ordinary tower has none")


static func _limits(check: Callable) -> void:
	var t := _tower({"quarters": 4, "banned": ["office"], "floor_cap": 8})
	var office := t.rooms.check_place(t.grid, t.floors, "office", 3, 20, 5)
	check.call(office["reason"] == Rooms.BANNED_KIND, "scenarios: a banned kind is refused with its reason (%d)" % office["reason"])
	check.call(t.rooms.check_place(t.grid, t.floors, "condo", 3, 20, 5)["reason"] == Rooms.OK, "scenarios: another kind still builds")
	var refused := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 20, 5)
	check.call(refused == Rooms.BANNED_KIND and t.rooms.room_count() == 0 and t.ledger.balance == 2000000, "scenarios: a refused placement changes nothing")
	check.call(t.rooms.check_place(t.grid, t.floors, "condo", 9, 20, 5)["reason"] == Rooms.FLOOR_CAP, "scenarios: a room above the floor cap is refused")
	check.call(t.rooms.check_place(t.grid, t.floors, "condo", 8, 20, 5)["reason"] == Rooms.OK, "scenarios: the cap floor itself is fine")
	check.call(t.rooms.check_place_shaft(t.grid, t.floors, "local_shaft", 1, 9, 100)["reason"] == Rooms.FLOOR_CAP, "scenarios: a shaft above the cap is refused")
	check.call(Ghost.ROOM_TEXT.has(Rooms.BANNED_KIND) and Ghost.ROOM_TEXT.has(Rooms.FLOOR_CAP) and Rooms.BANNED_KIND != Rooms.FLOOR_CAP, "scenarios: the ghost words both refusals")
	check.call(Ghost.evaluate(t, "office", 3, 20, 5)["text"] == Ghost.ROOM_TEXT[Rooms.BANNED_KIND], "scenarios: the ghost shows the banned reason")
	var no_express := _tower({"quarters": 4, "banned": ["express_shaft"]})
	check.call(no_express.rooms.check_place_shaft(no_express.grid, no_express.floors, "express_shaft", 1, 10, 100)["reason"] == Rooms.BANNED_KIND, "scenarios: no express elevators when banned")
	# Limits bind only while the scenario is active.
	t.scenario.status = ScenarioScript.WON
	check.call(t.rooms.check_place(t.grid, t.floors, "office", 3, 20, 5)["reason"] == Rooms.OK, "scenarios: a won scenario lifts the limits")
	t.scenario.status = ScenarioScript.LOST
	check.call(t.rooms.check_place(t.grid, t.floors, "office", 3, 20, 5)["reason"] == Rooms.OK, "scenarios: a lost one lifts them too")
	var free := TowerSim.new(1)
	free.floors.fill_span(2, 0, 399)
	check.call(free.rooms.check_place(free.grid, free.floors, "office", 2, 20, 5)["reason"] == Rooms.OK, "scenarios: no scenario, no limits")
	# A count limit: the third office is refused, the ghost says how many are allowed, a replace by another kind frees a place.
	var capped := _tower({"quarters": 4, "max_count": {"office": 2}})
	var office_index := Catalogue.IDS.find("office")
	var first := capped.rooms.place_room(capped.grid, capped.floors, capped.ledger, 0, office_index, 3, 20, 5)
	var second := capped.rooms.place_room(capped.grid, capped.floors, capped.ledger, 0, office_index, 3, 40, 5)
	var third := capped.rooms.check_place(capped.grid, capped.floors, "office", 3, 60, 5)
	check.call(first == Rooms.OK and second == Rooms.OK and third["reason"] == Rooms.COUNT_LIMIT, "scenarios: a count limit refuses the room past it (%d)" % third["reason"])
	check.call(capped.rooms.check_place(capped.grid, capped.floors, "condo", 3, 60, 5)["reason"] == Rooms.OK, "scenarios: other kinds are not counted")
	check.call(Ghost.evaluate(capped, "office", 3, 60, 5)["text"] == "This scenario allows at most 2 offices", "scenarios: the ghost says how many offices are allowed (%s)" % Ghost.evaluate(capped, "office", 3, 60, 5)["text"])
	check.call(capped.rooms.check_replace(capped.grid, capped.floors, capped.ledger.balance, "condo", 3, 20, 5)["reason"] == Rooms.OK, "scenarios: replacing an office with a condo is fine")
	capped.rooms.place_room(capped.grid, capped.floors, capped.ledger, 0, Catalogue.IDS.find("condo"), 3, 100, 5)
	check.call(capped.rooms.check_replace(capped.grid, capped.floors, capped.ledger.balance, "office", 3, 100, 5)["reason"] == Rooms.COUNT_LIMIT, "scenarios: replacing a condo with a third office is refused")
	capped.scenario.status = ScenarioScript.WON
	check.call(capped.rooms.check_place(capped.grid, capped.floors, "office", 3, 60, 5)["reason"] == Rooms.OK, "scenarios: a finished scenario lifts the count limit")
	# The hotel boom's own row allows eight offices and no more.
	var boom := ScenarioStart.build(ScenarioTable.HOTEL_BOOM)
	boom.floors.fill_span(2, 0, 399)
	var placed := 0
	for n in 8:
		if boom.rooms.place_room(boom.grid, boom.floors, boom.ledger, 0, office_index, 2, 20 + 10 * n, 8) == Rooms.OK:
			placed += 1
	check.call(placed == 8 and boom.rooms.check_place(boom.grid, boom.floors, "office", 2, 100, 5)["reason"] == Rooms.COUNT_LIMIT and boom.rooms.check_place(boom.grid, boom.floors, "condo", 2, 100, 5)["reason"] == Rooms.OK, "scenarios: Hotel boom allows eight offices, the 9th is refused, then only condos and the rest (%d placed)" % placed)


## The goal wins at or before the deadline and never after; a missed deadline loses.
static func _goal_timing(check: Callable) -> void:
	var early := _tower({"quarters": 2, "stars": 3})
	for _i in 20:
		early.step()
	early.stars = 3
	for _i in ClockScript.DAY_TICKS + 5:
		early.step()
	check.call(early.scenario.status == ScenarioScript.WON and early.scenario.ended_days == 1, "scenarios: a goal met mid-term wins at the next day start (day %d)" % early.scenario.ended_days)
	check.call(early.scenario.score >= 3 * ScenarioScript.SCORE_STAR, "scenarios: a win has a score (%d)" % early.scenario.score)
	var on_time := _tower({"quarters": 1, "stars": 3})
	for _i in QUARTER_TICKS - 1:
		on_time.step()
	check.call(on_time.scenario.is_active(), "scenarios: still active the tick before the deadline")
	on_time.stars = 3
	on_time.step()
	check.call(on_time.clock.quarter_started and on_time.scenario.status == ScenarioScript.WON and on_time.scenario.ended_days == 5, "scenarios: a goal met on the last day wins on the deadline tick, not lost")
	var late := _tower({"quarters": 1, "stars": 3})
	for _i in QUARTER_TICKS:
		late.step()
	check.call(late.scenario.status == ScenarioScript.LOST and late.scenario.ended_days == 5, "scenarios: a goal missed at the deadline loses")
	late.stars = 3
	for _i in ClockScript.DAY_TICKS + 5:
		late.step()
	check.call(late.scenario.status == ScenarioScript.LOST, "scenarios: a goal met after the deadline does not win")
	late.enqueue(TowerSim.Command.make(late.tick + 1, TowerSim.Command.KEEP_PLAYING))
	late.step()
	check.call(late.scenario.status == ScenarioScript.FREE and not late.scenario.is_active(), "scenarios: keep playing frees a lost scenario")
	var floor_goal := TowerSim.new(3)
	floor_goal.scenario.rows = {1: {"quarters": 2, "floor": 4, "population": 0}}
	floor_goal.scenario.begin(1, floor_goal.clock)
	for f in range(2, 5):
		floor_goal.floors.fill_span(f, 0, 60)
	floor_goal.floors.fill_span(4, 300, 340)  # an island of floor, joined to nothing
	for _i in ClockScript.DAY_TICKS + 5:
		floor_goal.step()
	check.call(floor_goal.scenario.is_active(), "scenarios: the floor goal is not met with no rooms")
	floor_goal.floors.build_lobby(floor_goal.ledger, floor_goal.tick, 1, 0, 35, 1, floor_goal.grid)
	floor_goal.rooms.place_shaft(floor_goal.grid, floor_goal.floors, floor_goal.ledger, floor_goal.tick, Catalogue.IDS.find("local_shaft"), 1, 10, 16)
	floor_goal.rooms.place_room(floor_goal.grid, floor_goal.floors, floor_goal.ledger, 0, Catalogue.IDS.find("condo"), 4, 300, 5)
	for _i in ClockScript.DAY_TICKS + 5:
		floor_goal.step()
	check.call(floor_goal.scenario.is_active() and floor_goal.reached_top_floor() == 0, "scenarios: a room the lobby cannot reach does not count as the goal floor")
	floor_goal.rooms.place_room(floor_goal.grid, floor_goal.floors, floor_goal.ledger, floor_goal.tick, Catalogue.IDS.find("condo"), 4, 20, 5)
	for _i in ClockScript.DAY_TICKS + 5:
		floor_goal.step()
	check.call(floor_goal.reached_top_floor() == 4 and floor_goal.scenario.status == ScenarioScript.WON, "scenarios: a room on the goal floor that the lobby reaches wins (top %d)" % floor_goal.reached_top_floor())


## Funds are judged only at quarter starts, never in between.
static func _funds_timing(check: Callable) -> void:
	var broke := _tower({"quarters": 3, "fail_funds_below": -1000000})
	broke.ledger.payout(0, 5000000, 0)  # far below the floor from the start
	for _i in QUARTER_TICKS - 1:
		broke.step()
	check.call(broke.scenario.is_active(), "scenarios: below the fail floor mid-quarter is not a loss")
	broke.step()
	check.call(broke.clock.quarter_started and broke.scenario.status == ScenarioScript.LOST, "scenarios: below the fail floor at a quarter start loses")
	var dip := _tower({"quarters": 3, "fail_funds_below": -1000000})
	dip.ledger.payout(0, 5000000, 0)
	for _i in 2 * ClockScript.DAY_TICKS:
		dip.step()
	dip.ledger.refund(dip.tick, 5000000, 0)  # back in the black before the quarter ends
	_step_to_quarter_start(dip)
	check.call(dip.scenario.is_active(), "scenarios: a dip that recovers before the quarter start never counts")
	var rich := _tower({"quarters": 2, "funds_over": 0})
	for _i in QUARTER_TICKS - 1:
		rich.step()
	check.call(rich.scenario.is_active(), "scenarios: a funds goal is not judged mid-quarter even when the balance is above it")
	rich.step()
	check.call(rich.scenario.status == ScenarioScript.WON, "scenarios: a funds goal wins at the quarter start")
	var in_red := _tower({"quarters": 1, "stars": 0, "funds_over": 0}, 0)
	in_red.ledger.payout(0, 1, 0)
	for _i in QUARTER_TICKS:
		in_red.step()
	check.call(in_red.scenario.status == ScenarioScript.LOST, "scenarios: funds not above zero at the deadline loses")
	# A goal held at the quarter start wins before the fail floor is read.
	var tie := _tower({"quarters": 1, "funds_over": -9000000, "fail_funds_below": -1000000})
	tie.ledger.payout(0, 5000000, 0)
	for _i in QUARTER_TICKS:
		tie.step()
	check.call(tie.scenario.status == ScenarioScript.WON, "scenarios: a goal held at the quarter start wins before the fail floor is read")


## The hotel_rooms goal (#583): both goals must hold, only at a quarter start, and only built rooms count.
static func _hotel_rooms(check: Callable) -> void:
	var row := {"quarters": 4, "stars": 2, "hotel_rooms": 3}
	var kinds: Array[String] = ["hotel_single", "hotel_twin", "hotel_suite"]
	var t := _tower(row, 20000000)
	for n in 3:
		t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kinds[n]), 3, 20 + 20 * n, 5)
	check.call(t.hotel_room_count() == 3, "scenarios: single, twin and suite each count one hotel room (%d)" % t.hotel_room_count())
	check.call(ScenarioTable.goal_text(ScenarioTable.HOTEL_BOOM).contains("60 hotel rooms"), "scenarios: the goal text names the hotel rooms")
	var rooms_only := _tower({"quarters": 4, "stars": 9, "hotel_rooms": 1}, 20000000)
	rooms_only.rooms.place_room(rooms_only.grid, rooms_only.floors, rooms_only.ledger, 0, Catalogue.IDS.find("hotel_single"), 3, 20, 5)
	_step_to_quarter_start(rooms_only)
	check.call(rooms_only.scenario.is_active(), "scenarios: the rooms alone do not win when the stars are short")
	var stars_only := _tower(row, 20000000)
	stars_only.stars = 2
	_step_to_quarter_start(stars_only)
	check.call(stars_only.scenario.is_active(), "scenarios: the stars alone do not win when the rooms are short")
	var both := _tower(row, 20000000)
	for n in 3:
		both.rooms.place_room(both.grid, both.floors, both.ledger, 0, Catalogue.IDS.find(kinds[n]), 3, 20 + 20 * n, 5)
	both.stars = 2
	for _i in ClockScript.DAY_TICKS + 5:
		both.step()
		both.stars = 2
	check.call(both.scenario.is_active(), "scenarios: hotel rooms are judged at a quarter start, not on an ordinary day")
	_step_to_quarter_start(both)
	check.call(both.scenario.status == ScenarioScript.WON, "scenarios: 2 stars and the rooms win at a quarter start")
	var removed := _tower(row, 20000000)
	for n in 3:
		removed.rooms.place_room(removed.grid, removed.floors, removed.ledger, 0, Catalogue.IDS.find(kinds[n]), 3, 20 + 20 * n, 5)
	removed.rooms.bulldoze(removed.grid, removed.floors, removed.ledger, removed.tick, 3, 20)
	removed.stars = 2
	_step_to_quarter_start(removed)
	check.call(removed.hotel_room_count() == 2 and removed.scenario.is_active(), "scenarios: a removed hotel room no longer counts (%d)" % removed.hotel_room_count())


static func _save_load(check: Callable) -> void:
	var twin_a := _tower({"quarters": 1, "stars": 3})
	var twin_b := _tower({"quarters": 1, "stars": 3})
	for _i in QUARTER_TICKS:
		twin_a.step()
		twin_b.step()
	check.call(twin_a.scenario.status == ScenarioScript.LOST and twin_a.state_hash() == twin_b.state_hash(), "scenarios: two runs of one scenario that ends hash the same")
	var t := ScenarioStart.build(ScenarioTable.HOTEL_BOOM)
	for _i in 3000:
		t.step()
	var data := t.save()
	check.call(data["scenario"] == t.scenario.state_ints() and data["version"] == TowerSim.SAVE_VERSION, "scenarios: the scenario is in the save")
	var back := TowerSim.new(9)
	check.call(back.load_state(data) and back.scenario.id == ScenarioTable.HOTEL_BOOM and back.scenario.is_active() and back.scenario.start_index == t.scenario.start_index, "scenarios: a loaded save keeps its scenario")
	check.call(back.state_hash() == t.state_hash(), "scenarios: the loaded tower hashes the same")
	back.floors.fill_span(2, 0, 399)
	for n in 8:
		back.rooms.place_room(back.grid, back.floors, back.ledger, 0, Catalogue.IDS.find("office"), 2, 20 + 10 * n, 8)
	check.call(back.rooms.check_place(back.grid, back.floors, "office", 2, 100, 5)["reason"] == Rooms.COUNT_LIMIT, "scenarios: a loaded save keeps its limits")
	var won := ScenarioStart.build(ScenarioTable.SKYLINE)
	won.scenario.status = ScenarioScript.WON
	won.scenario.score = 12345
	won.scenario.ended_days = 33
	var again := TowerSim.new(9)
	check.call(again.load_state(won.save()) and again.scenario.status == ScenarioScript.WON and again.scenario.score == 12345 and again.scenario.ended_days == 33, "scenarios: a won state round-trips")
	var bad := t.save()
	bad["scenario"] = [99, 0, 0, 0, 0, 0]
	check.call(not TowerSim.new(9).load_state(bad), "scenarios: an unknown scenario id is refused")
	# An old save (no scenario) migrates to no scenario, and a tower with none hashes as it did.
	var plain := TowerSim.new(5)
	for _i in 200:
		plain.step()
	var old := plain.save()
	old.erase("scenario")
	old["version"] = 67
	var from_old := TowerSim.new(5)
	check.call(Migration.can_migrate(67, TowerSim.SAVE_VERSION) and from_old.load_state(old) and from_old.scenario.id == 0 and from_old.state_hash() == plain.state_hash(), "scenarios: a v67 save loads as no scenario, same hash")


static func _rescue(check: Callable) -> void:
	var t := ScenarioStart.build(ScenarioTable.RESCUE)
	check.call(t.stars == 2 and t.permanent_population() >= 400 and t.permanent_population() <= 520, "scenarios: Rescue starts as a 2-star tower of about 450 people (%d)" % t.permanent_population())
	check.call(t.ledger.balance == -300000, "scenarios: Rescue starts $300,000 in the red")
	check.call(t.rooms.room_count() > 50 and t.rooms.shaft_ids().size() > 1, "scenarios: Rescue starts with a built tower")
	var workers := t.people.worker_counts()
	var empty := 0
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office" and int(workers.get(id, 0)) == 0:
			empty += 1
	check.call(empty > 0, "scenarios: Rescue starts with empty offices (%d)" % empty)
	check.call(t.scenario.elapsed_quarters(t.clock) == 0 and t.scenario.quarters_left(t.clock) == 7, "scenarios: Rescue's clock starts at its own beginning, 7 quarters")
	for _i in 100:
		t.step()
	check.call(t.scenario.is_active(), "scenarios: the fixture runs on without ending")
	var judged := ScenarioStart.build(ScenarioTable.RESCUE)
	judged.clock.quarter_started = true
	judged.scenario.judge(judged.clock, 2, 450, 20, -1000001)
	check.call(judged.scenario.status == ScenarioScript.LOST, "scenarios: Rescue is lost below -$1,000,000 at a quarter start")
	var edge := ScenarioStart.build(ScenarioTable.RESCUE)
	edge.clock.quarter_started = true
	edge.scenario.judge(edge.clock, 2, 450, 20, -1000000)
	check.call(edge.scenario.is_active(), "scenarios: exactly -$1,000,000 is not below the floor")


static func _views(check: Callable) -> void:
	var t := ScenarioStart.build(ScenarioTable.HOTEL_BOOM)
	var banner := ScenarioBanner.new()
	banner.bind(t, null)
	check.call(banner.line.visible and banner.line_label.text.contains("Hotel boom") and banner.line_label.text.contains("2 stars") and banner.line_label.text.contains("Time left"), "scenarios: the banner shows the goal and the time left (%s)" % banner.line_label.text)
	check.call(banner.line_label.text.contains("4 years 1 quarter") and banner.line_label.text.contains("85 days"), "scenarios: the banner counts the time in years, quarters and days (%s)" % banner.line_label.text)
	check.call(not banner.is_card_showing(), "scenarios: no card while it runs")
	t.stars = 3
	t.clock.quarter_started = true  # the hotel goal is judged at a quarter start
	t.scenario.judge(t.clock, 3, 100, 5, 1000000, 60)
	t.clock.quarter_started = false
	banner.refresh()
	check.call(banner.is_card_showing() and banner.card_title.text.contains("goal reached") and banner.card_body.text.contains("Year") and banner.card_body.text.contains("Score: %d" % t.scenario.score), "scenarios: the win card shows the date and the score")
	var lost := ScenarioStart.build(ScenarioTable.SKYLINE)
	var lost_banner := ScenarioBanner.new()
	lost_banner.bind(lost, null)
	lost.scenario.status = ScenarioScript.LOST
	lost_banner.refresh()
	check.call(lost_banner.is_card_showing() and lost_banner.card_button.text == "Keep playing freely", "scenarios: the loss card offers to keep playing freely")
	lost_banner.card_button.pressed.emit()
	lost.step()
	check.call(not lost_banner.is_card_showing() and lost.scenario.status == ScenarioScript.FREE, "scenarios: the button lets the player play on")
	var picked: Array[int] = []
	var menu := ScenarioMenu.build(func(id: int) -> void: picked.append(id), func() -> void: pass)
	for id in ScenarioTable.ids():
		var button := menu.find_child("Start%d" % id, true, false) as Button
		check.call(button != null, "scenarios: the menu lists %s" % ScenarioTable.title(id))
		if button != null:
			button.pressed.emit()
	check.call(picked == ALL_IDS, "scenarios: the menu's buttons pick their scenarios")
	check.call((menu.get_node("Dim") as ColorRect).color.a >= 0.95, "scenarios: the list covers the start menu behind it")
	banner.free()
	lost_banner.free()
	menu.free()


## Scenarios play on the chosen difficulty, deadlines scaled by it (#690).
static func _difficulty(check: Callable) -> void:
	check.call(Difficulty.percent(Difficulty.EASY, Difficulty.DEADLINE) == 150 and Difficulty.percent(Difficulty.NORMAL, Difficulty.DEADLINE) == 100 and Difficulty.percent(Difficulty.HARD, Difficulty.DEADLINE) == 100, "scenario difficulty: deadline percent is 150, 100 and 100")
	check.call(Difficulty.deadline_quarters(7, 150) == 11 and Difficulty.deadline_quarters(17, 150) == 26 and Difficulty.deadline_quarters(16, 150) == 24, "scenario difficulty: Easy's quarters round to the nearest (10.5 up, 25.5 up)")
	check.call(Difficulty.deadline_quarters(7, 50) == 4 and Difficulty.deadline_quarters(1, 50) == 1 and Difficulty.deadline_quarters(1, 100) == 1 and Difficulty.deadline_quarters(16, 200) == 32, "scenario difficulty: rounds half up, never under 1, Custom up to double")
	var easy := ScenarioStart.build(ScenarioTable.RESCUE, 0, Difficulty.EASY)
	var hard := ScenarioStart.build(ScenarioTable.RESCUE, 0, Difficulty.HARD)
	check.call(easy.difficulty == Difficulty.EASY and easy.scenario.quarters() == 11 and easy.scenario.quarters_left(easy.clock) == 11 and hard.scenario.quarters() == 7, "scenario difficulty: Rescue is 11 quarters on Easy, 7 on Hard")
	check.call(easy.ledger.balance == -300000 and hard.ledger.balance == -300000 and hard.scenario.counts, "scenario difficulty: Rescue's debt is not scaled by the funds knob, and still counts")
	check.call(ScenarioStart.build(ScenarioTable.HOTEL_BOOM, 0, Difficulty.EASY).ledger.balance == 2000000 and ScenarioStart.build(ScenarioTable.HOTEL_BOOM, 0, Difficulty.HARD).ledger.balance == 2000000, "scenario difficulty: Easy and Hard both keep Normal funds in a scenario (#690, #701)")
	check.call(TowerSim.new(0, 2000000, Difficulty.EASY).ledger.balance == 3000000 and Difficulty.value_in(Difficulty.EASY, [], Difficulty.FUNDS, true) == 100 and Difficulty.value_in(Difficulty.EASY, [], Difficulty.FUNDS, false) == 150 and Difficulty.value_in(Difficulty.EASY, [], Difficulty.BUILD, false) == 80, "scenario difficulty: free play on Easy keeps 150% funds (#701)")
	# A Hard scenario reads the SCENARIO_HARD money row (funds Normal, rent 95%, building Normal); its events and mood stay Hard; free play on Hard stays poor.
	var hard_boom := ScenarioStart.build(ScenarioTable.HOTEL_BOOM, 0, Difficulty.HARD)
	var free_hard := TowerSim.new(0, 2000000, Difficulty.HARD)
	check.call(hard_boom.ledger.income_pct == 95 and hard_boom.rooms.build_pct == 100 and hard_boom.floors.build_pct == 100 and hard_boom.fire.chance_pct == 150 and hard_boom.fire.cost_pct == 125 and hard_boom.mood.step_pct == 75, "scenario difficulty: a Hard scenario has rent at 95% and Normal building cost, Hard events and mood")
	check.call(free_hard.ledger.balance == 1500000 and free_hard.ledger.income_pct == 90 and free_hard.rooms.build_pct == 120, "scenario difficulty: free play on Hard keeps Hard's money")
	var easy_boom := ScenarioStart.build(ScenarioTable.HOTEL_BOOM, 0, Difficulty.EASY)
	check.call(easy_boom.ledger.income_pct == 100 and easy_boom.rooms.build_pct == 100 and easy_boom.floors.build_pct == 100 and easy_boom.ledger.balance == 2000000 and easy_boom.fire.chance_pct == 50, "scenario difficulty: Easy has Normal funds, rent and building cost in a scenario, gentler events (#701)")
	check.call(Difficulty.summary(Difficulty.EASY, [], false, 2000000).contains("in a scenario, you start with $2,000,000"), "scenario difficulty: the Easy summary names its scenario funds (#701)")
	check.call(hard.ledger.income_pct == 95 and hard.rooms.build_pct == 100 and hard.floors.build_pct == 100, "scenario difficulty: the prebuilt Rescue tower on Hard keeps rent at 95% and Normal building cost")
	var hard_back := TowerSim.new(9)
	check.call(hard_back.load_state(hard_boom.save()) and hard_back.ledger.income_pct == 95 and hard_back.rooms.build_pct == 100 and hard_back.fire.chance_pct == 150, "scenario difficulty: a loaded Hard scenario keeps its scenario money")
	var free_back := TowerSim.new(9)
	check.call(free_back.load_state(free_hard.save()) and free_back.ledger.income_pct == 90 and free_back.rooms.build_pct == 120, "scenario difficulty: a loaded free-play Hard tower keeps Hard's money")
	check.call(ScenarioTable.blurb(ScenarioTable.HOTEL_BOOM, 100, Difficulty.value_in(Difficulty.HARD, [], Difficulty.FUNDS, true)).contains("$2,000,000"), "scenario difficulty: the scenario card shows Normal funds on Hard")
	check.call(Difficulty.summary(Difficulty.HARD, [], false, 2000000).contains("in a scenario, rent and hotel takings 95%") and Difficulty.value_in(Difficulty.HARD, [], Difficulty.BUILD, true) == 100 and Difficulty.value_in(Difficulty.HARD, [], Difficulty.INCOME, false) == 90, "scenario difficulty: the Hard summary names its scenario rent, and only a scenario reads it")
	var custom := Difficulty.custom_default()
	custom[Difficulty.custom_index(Difficulty.DEADLINE)] = 50
	var short := ScenarioStart.build(ScenarioTable.HOTEL_BOOM, 0, Difficulty.CUSTOM, custom)
	check.call(short.scenario.quarters() == 9 and short.scenario.deadline_pct == 50 and not short.scenario.counts, "scenario difficulty: Custom's deadline percent is read (17 at 50 is 9)")
	check.call(ScenarioTable.deadline_text(ScenarioTable.HOTEL_BOOM, 100) == "17 quarters" and ScenarioTable.deadline_text(ScenarioTable.SKYLINE, 150) == "6 years" and ScenarioTable.deadline_text(ScenarioTable.SKYLINE, 100) == "4 years", "scenario difficulty: the list text uses the scaled deadline")
	check.call(ScenarioTable.blurb(ScenarioTable.HOTEL_BOOM, 150, 150).contains("within 26 quarters") and ScenarioTable.blurb(ScenarioTable.HOTEL_BOOM).contains("within 17 quarters") and ScenarioTable.blurb(ScenarioTable.HOTEL_BOOM, 100, 150).contains("$3,000,000"), "scenario difficulty: the card blurb shows the scaled deadline and funds")
	var banner := ScenarioBanner.new()
	banner.bind(easy, null)
	check.call(banner.line_label.text.contains("2 years 3 quarters"), "scenario difficulty: the banner shows Rescue's Easy deadline (%s)" % banner.line_label.text)
	banner.free()
	# Saved and loaded: the deadline derives from the saved difficulty.
	var back := TowerSim.new(9)
	check.call(back.load_state(easy.save()) and back.scenario.quarters() == 11 and back.scenario.deadline_pct == 150, "scenario difficulty: a loaded Easy scenario keeps its scaled deadline")
	var back_custom := TowerSim.new(9)
	check.call(back_custom.load_state(short.save()) and back_custom.scenario.quarters() == 9 and back_custom.custom == custom, "scenario difficulty: a loaded Custom scenario keeps its deadline percent")
	# Judged by the scaled deadline: a 2-quarter row is lost at quarter 2 on Hard, still running on Easy (3 quarters).
	var judged: Array[TowerSim] = []
	for preset: int in [Difficulty.EASY, Difficulty.HARD]:
		var t := TowerSim.new(3, 2000000, preset)
		t.scenario.rows = {1: {"quarters": 2, "stars": 3}}
		t.scenario.begin(1, t.clock)
		for _i in QUARTER_TICKS * 2 + 5:
			t.step()
		judged.append(t)
	check.call(judged[0].scenario.is_active() and judged[0].scenario.quarters() == 3 and judged[1].scenario.status == ScenarioScript.LOST, "scenario difficulty: the deadline judged is the scaled one")
	# An older save: Custom's 13-int array gains the deadline percent at 100.
	var old_custom := Difficulty.custom_default()
	old_custom.remove_at(Difficulty.custom_index(Difficulty.DEADLINE))
	old_custom[Difficulty.custom_index(Difficulty.FUNDS)] = 120
	var plain := TowerSim.new(5, 2000000, Difficulty.CUSTOM, 0, Difficulty.clamp_custom(old_custom))
	var data := plain.save()
	data["version"] = 77
	data["custom"] = old_custom
	var loaded := TowerSim.new(9)
	check.call(old_custom.size() == 13 and loaded.load_state(data) and loaded.custom[Difficulty.custom_index(Difficulty.FUNDS)] == 120 and loaded.custom[Difficulty.custom_index(Difficulty.DEADLINE)] == 100 and loaded.custom.size() == Difficulty.CUSTOM_SIZE, "scenario difficulty: a v77 save's 13-int Custom array loads with deadline 100")
	check.call(Difficulty.summary(Difficulty.EASY, [], false, 2000000).contains("scenario deadlines 150%") and not Difficulty.summary(Difficulty.NORMAL, [], false, 2000000).contains("deadline"), "scenario difficulty: the New Game line names a changed deadline only")
