extends RefCounted
## The Tower Desk panel (#692): its three tabs, the Show buttons, the quarter card, the unasked pop-ups and the Goals entry
## points that now open its Milestones tab. View only.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Finance := preload("res://scripts/sim/finance.gd")
const Advice := preload("res://scripts/sim/advice.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Desk := preload("res://scripts/view/tower_desk.gd")
const StarWindowScript := preload("res://scripts/view/star_window.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")


class FakeCamera extends Node:
	var jumped: Vector2 = Vector2.INF

	func jump_to(at: Vector2) -> void:
		jumped = at


class FakeToolbar extends Node:
	var picked: String = ""

	func select(id: String) -> bool:
		picked = id
		return true


static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	for f in range(3, 12):
		t.floors.fill_span(f, 100, 163)
	t.stars = 2
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 11, 100)
	t.rooms.add_car(t.ledger, 0, 3, t.rooms._shaft_base(t.rooms.link_at(1, 100)), 1)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 104)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 112)
	for n in 30:
		t.step()
	return t


static func _make(t: TowerSim) -> Desk:
	var d := Desk.new()
	d.bind(t, FakeCamera.new(), FakeToolbar.new())
	return d


static func run(check: Callable) -> void:
	ViewSettings.desk_popups = true
	var t := _tower()
	var d := _make(t)
	check.call(not d.is_open() and not d.panel.visible, "desk: starts closed")
	d.open_tab(Desk.Tab.NEXT)
	check.call(d.reading() and d.panel.find_child("Reading", true, false) != null and d.panel.find_child("Row1", true, false) == null, "desk: the first open shows 'Reading the tower...' and no rows yet (#700)")
	var frames := 0
	while d.reading() and frames < 200:
		d._process(0.0)
		frames += 1
	check.call(not d.reading() and frames > 1 and d.panel.find_child("Reading", true, false) == null, "desk: the first read is sliced over several frames, then the row goes (%d frames)" % frames)
	check.call(d.is_open() and d.panel.visible and d.panel.find_child("Row1", true, false) != null, "desk: Next steps lists ranked rows")
	var row1: Control = d.panel.find_child("Row1", true, false)
	check.call((row1.find_child("Text", true, false) as Label).text == "Build a security office" and row1.find_child("Show", true, false) != null, "desk: the top row for a 2-star tower is security, with a Show button")
	check.call(d.panel.find_child("Row6", true, false) == null, "desk: at most five rows")
	var toolbar := d.toolbar as FakeToolbar
	(row1.find_child("Show", true, false) as Button).pressed.emit()
	check.call(toolbar.picked == "security", "desk: Show on a build suggestion arms that kind in the toolbar")
	var camera := d.camera as FakeCamera
	var room: int = t.rooms.ids_of_kind("office")[0]
	check.call(d.show_target({"room": room}) and camera.jumped != Vector2.INF, "desk: Show on a room moves the camera to it")
	check.call(not d.show_target({}), "desk: a row with no target does nothing")
	check.call(d.panel.find_child("TabNextsteps", true, false) != null and (d.panel.find_child("TabNextsteps", true, false) as Button).button_pressed, "desk: the active tab is pressed")

	# Milestones: the Goals rows moved here.
	d.set_tab(Desk.Tab.MILESTONES)
	check.call(d.panel.find_child("GoalBlock", true, false) != null and d.panel.find_child("Bar_population", true, false) is ProgressBar, "desk: Milestones holds the goal bars")
	check.call(d.panel.find_child("Other", true, false) != null and "Open demands" in (d.panel.find_child("Other", true, false) as Label).text, "desk: and the demands and events text from the Goals window")
	check.call(Desk.records_line(t).begins_with("Records: tallest floor"), "desk: the records line")
	check.call(Desk.reached_line(t) == "", "desk: no star day is shown before one is recorded")
	t.records.note_star(2, t.clock)
	check.call(Desk.reached_line(t).begins_with("Reached: 2 stars day "), "desk: a recorded star shows its day")
	check.call(Desk.scenario_lines(t).is_empty(), "desk: no scenario line in a free game")
	t.scenario.begin(1, t.clock)  # Hotel boom
	check.call("Hotel boom" in Desk.scenario_lines(t)[0] and "hotel rooms" in Desk.scenario_lines(t)[0] and "quarters left" in Desk.scenario_lines(t)[0], "desk: a running scenario shows its goal and the time left")

	# Approaches.
	d.set_tab(Desk.Tab.APPROACHES)
	check.call(d.panel.find_child("Approach_office_first", true, false) != null and d.panel.find_child("Approach_hotel", true, false) != null and d.panel.find_child("Approach_mixed_use", true, false) != null and d.panel.find_child("Approach_condo_first", true, false) != null, "desk: four approaches")
	check.call((d.panel.find_child("Approach_hotel", true, false).find_child("Verdict", true, false) as Label).text != "", "desk: each approach is marked")
	d.toggle_details("hotel")
	check.call(d.panel.find_child("Approach_hotel", true, false).get_child_count() > d.panel.find_child("Approach_office_first", true, false).get_child_count(), "desk: Details opens an approach's needs and common mistake")

	# The old Goals entry points open the Milestones tab.
	d.close_desk()
	var goals := StarWindowScript.new()
	goals.bind(t)
	goals.desk = d
	goals.open_at_needs()
	check.call(d.is_milestones_open() and goals.is_open(), "desk: the Needs line opens Milestones")
	goals.toggle()
	check.call(not d.is_open(), "desk: the stars key closes it again")
	goals.toggle()
	check.call(d.tab == Desk.Tab.MILESTONES and d.is_open(), "desk: and opens it again on Milestones")
	goals.free()

	# The quarter card, then the unasked pop-ups.
	d.close_desk()
	var tpq := Finance.ticks_per_quarter()
	t.tick = tpq * 2 - 1
	d._process(0.0)  # a jump (a load): looked at afresh, no card
	check.call(d._card_quarter == -1, "desk: a jump in ticks, as a load makes, shows no card and no pop-up")
	t.tick = tpq * 2 + 3
	d._process(0.0)
	check.call(d._card_quarter == 1, "desk: a new quarter makes a card for the quarter that closed")
	d.open_tab(Desk.Tab.NEXT)
	var card: Control = d.panel.find_child("QuarterCard", true, false)
	check.call(card != null and card.find_child("CardTitle", true, false) != null, "desk: the card sits inside the Desk")
	var lines := Desk.card_lines(t, d.facts(), 1)
	check.call(lines.size() == 5 and lines[0].begins_with("Income") and lines[1].begins_with("Spending") and lines[2].begins_with("Biggest complaint") and lines[3].begins_with("Stars") and lines[4].begins_with("Top suggestion"), "desk: the card has income, spending, the biggest complaint, stars and the top suggestion")
	var first := Desk.card_lines(t, d.facts(), 0)
	check.call("quarter before" not in first[0] and "building included" in first[1], "desk: the first quarter has nothing to compare with")
	check.call("quarter before" in Desk.card_lines(t, d.facts(), 2)[0], "desk: later quarters show the change on the quarter before")
	(card.find_child("CardDismiss", true, false) as Button).pressed.emit()
	check.call(d.panel.find_child("QuarterCard", true, false) == null, "desk: Dismiss removes the card")
	var numbers := Desk.quarter_numbers(t, 0)
	check.call(int(numbers["income"]) == 0 and int(numbers["spend"]) > 0 and int(numbers["prev_income"]) == 0, "desk: quarter numbers leave out the opening funds")

	d.close_desk()
	t.stars = 3
	t.tick += 1
	d._process(0.0)
	check.call(not d.is_open(), "desk: a rating set from outside, with no promotion logged, does not pop up")
	t.stars = 2
	d._process(0.0)
	t.stars = 3
	t.tick += 1
	t.messages.add(t.tick, Messages.STAR_PROMOTED, 3)
	d._process(0.0)
	check.call(d.is_open() and d.tab == Desk.Tab.NEXT and d.notice.begins_with("Star 3 reached"), "desk: reaching a star opens the Desk with a line saying so")
	d.close_desk()
	ViewSettings.desk_popups = false
	t.stars = 4
	t.tick += 1
	t.messages.add(t.tick, Messages.STAR_PROMOTED, 4)
	d._process(0.0)
	check.call(not d.is_open(), "desk: with the setting off nothing pops up")
	ViewSettings.desk_popups = true
	t.stars = 4
	t.ledger.balance = 1000
	t.ledger.running_cost(tpq * 2 + 1, 800000, 1)
	t.tick = tpq * 3 - 1
	d._process(0.0)
	t.tick = tpq * 3 + 2
	d._process(0.0)
	check.call(d.is_open() and d.notice.begins_with("The funds will not last"), "desk: funds that will not last a quarter open the Desk")
	d.close_desk()
	d.free()
	ViewSettings.desk_popups = true
