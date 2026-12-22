class_name TowerDesk
extends CanvasLayer
## The Tower Desk (#692): one panel in the side dock that answers "what next, how close am I, what are my options".
## Three tabs: Next steps (ranked advice with a Show button each), Milestones (the Goals window's rows, the days each star
## was reached, the scenario and the records) and Approaches (short guides marked by whether they suit the tower now). A
## quarterly card sits at the top of the panel at each quarter start; it is not a modal. Opened from the toolbar, from J, or
## by the old Goals entry points (the stars label, G, the Needs line), which open the Milestones tab.
## View only: it reads the sim (Advice, Records, StarWindow's rows) and moves the camera or arms a build tool; it never writes
## to the sim. The slow reads (Advice.facts) run when the Desk opens and once a game day while it is open, never per frame.

const TowerSim := preload("res://scripts/sim/tower.gd")
const AdviceScript := preload("res://scripts/sim/advice.gd")
const RecordsScript := preload("res://scripts/sim/records.gd")
const FinanceScript := preload("res://scripts/sim/finance.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const ComplaintsScript := preload("res://scripts/sim/complaints.gd")
const ScenarioScript := preload("res://scripts/sim/scenario.gd")
const ScenarioTableScript := preload("res://scripts/sim/scenario_table.gd")
const StarRulesScript := preload("res://scripts/sim/star_rules.gd")
const StarWindowScript := preload("res://scripts/view/star_window.gd")
const HudScript := preload("res://scripts/view/hud.gd")
const NewsFeedScript := preload("res://scripts/view/news_feed.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const LifeViewScript := preload("res://scripts/view/life_view.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")

enum Tab { NEXT, MILESTONES, APPROACHES }
const TAB_NAMES: Array[String] = ["Next steps", "Milestones", "Approaches"]
const GOOD := Color(0.45, 0.85, 0.5)
const WARN := Color(0.95, 0.75, 0.3)
const DIM := Color(1, 1, 1, 0.7)
const NOTE_COLOUR := Color(0.55, 0.8, 1.0)
const JUMP_TICKS := 40  ## More ticks than this between two looks (the driver runs 4 a frame at most) means a load or a new tower, not play.
const TEXT_MIN_WIDTH := 120.0  ## Wrapped labels ask for this much, so the dock does not widen to fit a long line.

var tower: TowerSim = null
var camera: Node = null  ## A TowerCamera: Show moves it (jump_to).
var toolbar: Node = null  ## The Toolbar: Show arms a build kind (select).
var panel: PanelContainer
var tab: int = Tab.NEXT
var notice: String = ""  ## The line a pop-up puts at the top ("Star 3 reached: ..."); cleared when the player changes tab or closes.

var _open: bool = false
var _column: VBoxContainer
var _tab_buttons: Array[Button] = []
var _content: VBoxContainer
var _signature: String = ""
var _facts: Dictionary = {}
var _facts_day: int = -1
var _job: Dictionary = {}  ## The sliced read in progress (Advice.begin), or empty.
var _job_day: int = -1
var _job_opens: int = -1
var _facts_open_count: int = -1  ## Bumped by every open(), so reopening reads the tower afresh.
var _opens: int = 0
var _focus_needs: bool = false
var _expanded: Dictionary = {}  ## Approach id -> true while its details are open.
var _card_quarter: int = -1  ## The quarter the card is for, or -1 for none.
var _card_dismissed: int = -1
var _seen_quarter: int = -1
var _seen_stars: int = -1
var _seen_tick: int = -1
var _funds_alarm: bool = false  ## True while the "funds run out" pop-up has fired and the trouble has not cleared.
var _shown_tick: int = -1
var _people_day: int = -1  ## The sim day the People lines were read for: they are read once a day, not every frame.
var _people_cache: Array[String] = []


func _init() -> void:
	layer = 4
	name = "TowerDesk"
	add_to_group("tower_desk")
	panel = PanelContainer.new()
	panel.name = "DeskPanel"
	panel.visible = false
	panel.set_meta("owner_layer", self)  # the panel moves into the dock, so its parent is no longer this layer
	add_child(panel)
	_column = VBoxContainer.new()
	_column.name = "DeskColumn"
	_column.add_theme_constant_override("separation", 6)
	panel.add_child(_column)
	var head := HBoxContainer.new()
	head.name = "Head"
	_column.add_child(head)
	var title := Label.new()
	title.name = "Title"
	title.text = "TOWER DESK"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_desk)
	head.add_child(close)
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	_column.add_child(tabs)
	for n in TAB_NAMES.size():
		var b := Button.new()
		b.name = "Tab" + TAB_NAMES[n].replace(" ", "")
		b.text = TAB_NAMES[n]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var index := n
		b.pressed.connect(func() -> void: set_tab(index))
		tabs.add_child(b)
		_tab_buttons.append(b)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.add_theme_constant_override("separation", 6)
	_column.add_child(_content)


func _ready() -> void:
	Dock.place(get_tree(), panel, Dock.SLOT_DESK)


func bind(tower_value: TowerSim, camera_value: Node = null, toolbar_value: Node = null) -> void:
	tower = tower_value
	camera = camera_value
	toolbar = toolbar_value
	_rebaseline()


# --- opening and tabs ---

func is_open() -> bool:
	return _open


## The window menu's "Stars" entry and the pad: the Goals window's place is the Milestones tab.
func open() -> void:
	open_milestones()


## What the pad calls to close a window.
func close_window() -> void:
	close_desk()


## The pad starts on the open tab's button, not on Close, so a stray A does not shut the Desk (#629).
func pad_first() -> Control:
	return panel.find_child("Tab" + TAB_NAMES[tab].replace(" ", ""), true, false) as Control


## LB and RB on the pad step through the tabs (#629).
func pad_tab(delta: int) -> void:
	if _open:
		set_tab(posmod(tab + delta, TAB_NAMES.size()))


func toggle() -> void:
	if _open:
		close_desk()
	else:
		open_tab(tab)


## Opens the Desk on a tab (or moves to it when already open).
func open_tab(which: int) -> void:
	if tower == null:
		return
	if not _open:
		_opens += 1
	_open = true
	tab = clampi(which, 0, TAB_NAMES.size() - 1)
	panel.visible = true
	_signature = ""
	_refresh()


## The Goals window's entry points (the stars label, G, the Needs line) land here.
func open_milestones(focus_needs: bool = false) -> void:
	_focus_needs = focus_needs
	open_tab(Tab.MILESTONES)


func is_milestones_open() -> bool:
	return _open and tab == Tab.MILESTONES


func toggle_milestones() -> void:
	if is_milestones_open():
		close_desk()
	else:
		open_milestones()


func close_desk() -> void:
	_open = false
	_focus_needs = false
	notice = ""
	panel.visible = false


func set_tab(which: int) -> void:
	tab = clampi(which, 0, TAB_NAMES.size() - 1)
	notice = ""
	_focus_needs = false
	_signature = ""
	_refresh()


# --- the data each tab shows ---

## The facts the advice reads, or an empty dictionary while the very first read is still running (reading()). Every read is
## sliced: opening the Desk or a new game day starts one that _process advances a slice a frame (Advice.step, #700), and the old
## facts stay until it finishes, so no frame carries the whole 20 ms. The first open has no old facts, so it shows a
## "Reading the tower..." row until the read completes.
func facts() -> Dictionary:
	var day: int = HotelScript.night_of(tower.clock)
	if _job.is_empty() and (_facts.is_empty() or day != _facts_day or _facts_open_count != _opens):
		_job = AdviceScript.begin(tower)
		_job_day = day
		_job_opens = _opens
	return _facts


## True while the first read of the tower has not finished, so there are no facts to rank yet.
func reading() -> bool:
	return _facts.is_empty()


## Finishes any read in progress at once. For tests and tools; the game never calls it.
func settle() -> void:
	facts()
	var guard := 0
	while not _job.is_empty() and guard < AdviceScript.MAX_SLICES:
		_pump_facts()
		guard += 1


## One slice of the read facts() started; when it completes the new facts replace the old and the content is rebuilt.
func _pump_facts() -> void:
	if _job.is_empty() or not AdviceScript.step(tower, _job):
		return
	_facts = _job["f"]
	_facts_day = _job_day
	_facts_open_count = _job_opens
	_job = {}
	_signature = ""  # the rows may have changed: rebuild now
	if _open:
		_refresh()


## "Funds $1,240,000 (+$96,000 a quarter)" for the foot of the Next steps tab.
static func money_line(t: Object, f: Dictionary) -> String:
	var net: int = int(f.get("last_net", 0))
	var trend := ""
	if FinanceScript.quarter_of(t.tick) > 0:
		trend = " (%s%s a quarter)" % ["+" if net >= 0 else "-", HudScript.format_money(absi(net))]
	return "Funds %s%s" % [HudScript.format_money(int(t.ledger.balance)), trend]


## "Next star: 612 / 1,000 people", or the top-rank line when the five stars are won.
static func star_line(t: Object, f: Dictionary) -> String:
	if StarRulesScript.REQUIREMENTS.has(t.stars + 1):
		var need: int = StarRulesScript.population_for(t.stars + 1)
		return "Next star: %s / %s people" % [StarWindowScript.group(int(f.get("pop", 0))), StarWindowScript.group(need)]
	return "Top star reached"


## The numbers of a closed quarter for the card: {"quarter", "income", "spend", "prev_income", "prev_spend"}. Income is every
## positive ledger line but the opening funds; spend every negative one (building money included).
static func quarter_numbers(t: Object, quarter: int) -> Dictionary:
	var out := {"quarter": quarter, "income": 0, "spend": 0, "prev_income": 0, "prev_spend": 0}
	for pair: Array in [[quarter, "income", "spend"], [quarter - 1, "prev_income", "prev_spend"]]:
		if int(pair[0]) < 0:
			continue
		var sums: Dictionary = FinanceScript.totals(t.ledger, int(pair[0]))
		for kind: int in sums:
			if kind == LedgerScript.OPENING:
				continue
			var amount: int = int(sums[kind])
			if amount >= 0:
				out[pair[1]] = int(out[pair[1]]) + amount
			else:
				out[pair[2]] = int(out[pair[2]]) - amount
	return out


static func _delta(now: int, before: int) -> String:
	var d := now - before
	return "%s%s" % ["+" if d >= 0 else "-", HudScript.format_money(absi(d))]


## The card's lines for a quarter that just closed: income and spend against the quarter before, the biggest complaint, the
## star progress and the top suggestion.
static func card_lines(t: Object, f: Dictionary, quarter: int) -> Array[String]:
	var n := quarter_numbers(t, quarter)
	var lines: Array[String] = []
	var has_prev := quarter > 0  # the first quarter has nothing to compare with
	lines.append("Income %s%s" % [HudScript.format_money(int(n["income"])), " (%s on the quarter before)" % _delta(int(n["income"]), int(n["prev_income"])) if has_prev else ""])
	lines.append("Spending %s, building included%s" % [HudScript.format_money(int(n["spend"])), " (%s)" % _delta(int(n["spend"]), int(n["prev_spend"])) if has_prev else ""])
	var top := AdviceScript.top_complaint(f)
	if int(top["count"]) > 0:
		lines.append("Biggest complaint: %s (%d rooms)" % [ComplaintsScript.label(int(top["reason"])), int(top["count"])])
	else:
		lines.append("Biggest complaint: none")
	lines.append("Stars %s. %s" % [StarWindowScript.stars_text(t), star_line(t, f)])
	var rows := AdviceScript.rank(f, 1)
	lines.append("Top suggestion: %s" % rows[0]["text"] if not rows.is_empty() else "Top suggestion: nothing urgent")
	return lines


## The star-days line: "Reached: 2 stars day 6, 3 stars day 31", or "" when none is recorded.
static func reached_line(t: Object) -> String:
	var parts: Array[String] = []
	for star in range(RecordsScript.FIRST_STAR, 6):
		var day: int = t.records.day_of_star(star)
		if day != RecordsScript.NONE:
			parts.append("%d stars day %d" % [star, day + 1])
	return "Reached: " + ", ".join(parts) if not parts.is_empty() else ""


## "Between the towers today: 12 by street, 30 by bridge (yesterday 9 and 41)", or "" on a one-tower lot (#712).
static func crossing_line(t: Object) -> String:
	if t.floors.lobby_spans().size() < 2:
		return ""
	var c: Object = t.crossing
	return "Between the towers today: %d by street, %d by bridge (yesterday %d and %d)" % [c.street_today, c.bridge_today, c.street_last, c.bridge_last]


static func records_line(t: Object) -> String:
	var r: RecordsScript = t.records
	var best := "none yet" if r.best_quarter_at == RecordsScript.NONE else ("%s%s" % ["+" if r.best_quarter >= 0 else "-", HudScript.format_money(absi(r.best_quarter))])
	return "Records: tallest floor %d, most people %s, best quarter %s" % [r.tallest_floor, StarWindowScript.group(r.most_people), best]


## The scenario's lines (empty with no scenario): the goal, the progress on it and the time left.
static func scenario_lines(t: Object) -> Array[String]:
	var lines: Array[String] = []
	var sc: ScenarioScript = t.scenario
	if not sc.is_set():
		return lines
	var id := sc.id
	var goal: Array[String] = []
	if ScenarioTableScript.has_field(id, "stars"):
		goal.append("%d / %d stars" % [t.stars, int(ScenarioTableScript.field(id, "stars"))])
	if ScenarioTableScript.has_field(id, "population"):
		goal.append("%s / %s people" % [StarWindowScript.group(t.permanent_population()), StarWindowScript.group(int(ScenarioTableScript.field(id, "population")))])
	if ScenarioTableScript.has_field(id, "floor"):
		goal.append("floor %d / %d" % [t.rooms.highest_room_floor(t.grid), int(ScenarioTableScript.field(id, "floor"))])
	if ScenarioTableScript.has_field(id, "hotel_rooms"):
		goal.append("%d / %d hotel rooms" % [t.hotel_room_count(), int(ScenarioTableScript.field(id, "hotel_rooms"))])
	if ScenarioTableScript.has_field(id, "funds_over"):
		goal.append("funds over %s" % HudScript.format_money(int(ScenarioTableScript.field(id, "funds_over"))))
	var left := ""
	match sc.status:
		ScenarioScript.WON: left = "won"
		ScenarioScript.LOST: left = "lost"
		ScenarioScript.FREE: left = "playing on, not judged"
		_: left = "%d quarter%s left" % [sc.quarters_left(t.clock), "" if sc.quarters_left(t.clock) == 1 else "s"]
	lines.append("Scenario: %s: %s, %s" % [ScenarioTableScript.title(id), ", ".join(goal), left])
	return lines


# --- drawing ---

func _process(_delta: float) -> void:
	if tower == null:
		return
	_watch()
	if _open:
		facts()  # starts a sliced read when the facts are a game day old or the Desk was just opened
		_pump_facts()
	if _open and tower.tick / StarRulesScript.CHECK_EVERY != _shown_tick:
		_shown_tick = tower.tick / StarRulesScript.CHECK_EVERY
		_refresh()


## The quarter card and the unasked pop-ups, which only look at what is cheap.
func _watch() -> void:
	var dt: int = tower.tick - _seen_tick
	if _seen_tick < 0 or dt < 0 or dt > JUMP_TICKS:
		_rebaseline()  # a load, a new game or a test setting the tower up: what changed was not played, so no card and no pop-up
		return
	var since := _seen_tick + 1
	_seen_tick = tower.tick
	var quarter: int = FinanceScript.quarter_of(tower.tick)
	if quarter != _seen_quarter:
		if quarter > _seen_quarter and _seen_quarter >= 0:
			_card_quarter = quarter - 1
			_opens += 1  # a new quarter: read the tower afresh for the card
			if _open:
				_signature = ""
			elif ViewSettings.desk_popups:
				_check_funds_popup()
		_seen_quarter = quarter
	if tower.stars != _seen_stars:
		var gained: bool = tower.stars > _seen_stars and _seen_stars >= 0 and tower.messages.recent(MessagesScript.STAR_PROMOTED, since)  # a promotion the sim logged, not a rating set from outside
		_seen_stars = tower.stars
		if gained and ViewSettings.desk_popups:
			pop("Star %s reached. Here is what to do next." % StarWindowScript.stars_text(tower))


func _rebaseline() -> void:
	_seen_tick = tower.tick
	_seen_quarter = FinanceScript.quarter_of(tower.tick)
	_seen_stars = tower.stars
	_card_quarter = -1


func _check_funds_popup() -> void:
	var urgent: bool = AdviceScript.funds_urgent(AdviceScript.money_facts(tower))
	if urgent and not _funds_alarm:
		_funds_alarm = true
		pop("The funds will not last another quarter at this pace.")
	elif not urgent:
		_funds_alarm = false


## The unasked advice: opens the Desk on Next steps with a line saying why.
func pop(text: String) -> void:
	notice = text
	_opens += 1
	open_tab(Tab.NEXT)
	notice = text


## What the Desk would show now, as a string: the content is only rebuilt when it changes, so a click is never lost to a rebuild.
## The People block (#713): births, coming of age, retirements and moves away, this year and last. Read once a day.
func people_lines() -> Array[String]:
	var day: int = AgeingScript.day_of(tower.clock)
	if day != _people_day:
		_people_day = day
		_people_cache = LifeViewScript.people_lines(tower)
	return _people_cache


func _signature_of() -> String:
	var parts: Array[String] = [str(tab), notice, str(_card_quarter == _card_dismissed), str(_card_quarter), str(_focus_needs), str(reading())]
	match tab:
		Tab.NEXT:
			var f := facts()
			if not f.is_empty():
				for row: Dictionary in AdviceScript.rank(f):
					parts.append("%s|%s|%d" % [row["id"], row["reason"], int(row["weight"])])
				parts.append(money_line(tower, f))
				parts.append(star_line(tower, f))
		Tab.MILESTONES:
			parts.append(str(tower.stars))
			parts.append("\n".join(StarWindowScript.lines_for(tower)))
			for r: Dictionary in StarWindowScript.goal_rows(tower):
				parts.append("%s=%d/%d" % [r["field"], int(r["have"]), int(r["need"])])
			parts.append(reached_line(tower) + records_line(tower) + crossing_line(tower) + "\n".join(scenario_lines(tower)))
			parts.append("\n".join(people_lines()))
		Tab.APPROACHES:
			var f := facts()
			if not f.is_empty():
				for a: Dictionary in AdviceScript.APPROACHES:
					parts.append("%s=%s%s" % [a["id"], AdviceScript.approach_fit(a, f)["verdict"], str(_expanded.has(a["id"]))])
	return "|".join(parts)


func _refresh() -> void:
	if tower == null or not _open:
		return
	var sig := _signature_of()
	if sig == _signature:
		return
	_signature = sig
	for n in _tab_buttons.size():
		_tab_buttons[n].set_pressed_no_signal(n == tab)
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	if notice != "":
		_content.add_child(_note(notice))
	if _card_quarter >= 0 and _card_quarter != _card_dismissed and not reading():
		_content.add_child(_build_card())
	match tab:
		Tab.NEXT: _build_next()
		Tab.MILESTONES: _build_milestones()
		Tab.APPROACHES: _build_approaches()


func _label(text: String, colour: Color = Color.WHITE, small: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(TEXT_MIN_WIDTH, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.modulate = colour
	if small:
		l.add_theme_font_size_override("font_size", 13)
	return l


func _note(text: String) -> Control:
	var box := PanelContainer.new()
	box.name = "Notice"
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0.12, 0.22, 0.32)
	look.border_color = NOTE_COLOUR
	look.set_border_width_all(1)
	look.set_content_margin_all(6)
	box.add_theme_stylebox_override("panel", look)
	box.add_child(_label(text, Color.WHITE))
	return box


func _build_card() -> Control:
	var box := PanelContainer.new()
	box.name = "QuarterCard"
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0.16, 0.16, 0.2)
	look.border_color = Color(0.5, 0.5, 0.6)
	look.set_border_width_all(1)
	look.set_content_margin_all(6)
	box.add_theme_stylebox_override("panel", look)
	var col := VBoxContainer.new()
	box.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := _label("Quarter review: %s" % FinanceScript.quarter_label(_card_quarter), WARN)
	title.name = "CardTitle"
	head.add_child(title)
	var dismiss := Button.new()
	dismiss.name = "CardDismiss"
	dismiss.text = "Dismiss"
	dismiss.focus_mode = Control.FOCUS_NONE
	dismiss.pressed.connect(dismiss_card)
	head.add_child(dismiss)
	for line: String in card_lines(tower, facts(), _card_quarter):
		col.add_child(_label(line, Color.WHITE, true))
	return box


func dismiss_card() -> void:
	_card_dismissed = _card_quarter
	_signature = ""
	_refresh()


## The one row shown while the first read of the tower runs.
func _reading_row() -> Control:
	var l := _label("Reading the tower...", DIM)
	l.name = "Reading"
	return l


func _build_next() -> void:
	var f := facts()
	if f.is_empty():
		_content.add_child(_reading_row())
		return
	var rows := AdviceScript.rank(f)
	if rows.is_empty():
		_content.add_child(_label("Nothing urgent. Keep growing, and check the Approaches tab for ideas.", DIM))
	for n in rows.size():
		_content.add_child(_next_row(n + 1, rows[n]))
	_content.add_child(HSeparator.new())
	_content.add_child(_label(money_line(tower, f), Color.WHITE, true))
	_content.add_child(_label(star_line(tower, f), Color.WHITE, true))


func _next_row(number: int, row: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.name = "Row%d" % number
	line.add_theme_constant_override("separation", 6)
	var num := Label.new()
	num.text = str(number)
	num.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(num)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := _label(str(row["text"]))
	head.name = "Text"
	text.add_child(head)
	var why := _label(str(row["reason"]), DIM, true)
	why.name = "Reason"
	text.add_child(why)
	line.add_child(text)
	var target: Dictionary = row["target"]
	if not target.is_empty():
		var show := Button.new()
		show.name = "Show"
		show.text = "Show"
		show.focus_mode = Control.FOCUS_NONE
		show.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		show.tooltip_text = "Move the camera there." if target.has("room") else "Pick it in the build menu."
		show.pressed.connect(func() -> void: show_target(target))
		line.add_child(show)
	return line


## The Show button: moves the camera to the room, and arms the suggested build kind. False when there was nothing to do.
func show_target(target: Dictionary) -> bool:
	var done := false
	if target.has("room") and camera != null and camera.has_method("jump_to"):
		var at := NewsFeedScript.place_of(tower, {"room": int(target["room"]), "floor": 0})
		if at != Vector2.INF:
			camera.call("jump_to", at)
			done = true
	if target.has("kind") and toolbar != null and toolbar.has_method("select"):
		done = bool(toolbar.call("select", str(target["kind"]))) or done
	return done


func _build_milestones() -> void:
	var t := tower
	_content.add_child(_label("Stars now %s" % StarWindowScript.stars_text(t), WARN))
	var goal := StarWindowScript.build_goal_block(t)
	_content.add_child(goal)
	var reached := reached_line(t)
	if reached != "":
		_content.add_child(_label(reached, GOOD, true))
	for line: String in scenario_lines(t):
		_content.add_child(_label(line, NOTE_COLOUR, true))
	_content.add_child(_label(records_line(t), Color.WHITE, true))
	var crossing := crossing_line(t)
	if crossing != "":
		_content.add_child(_label(crossing, Color.WHITE, true))
	_content.add_child(HSeparator.new())
	_content.add_child(_label("People", WARN))
	var people := _label("\n".join(people_lines()), Color.WHITE, true)
	people.name = "People"
	_content.add_child(people)
	_content.add_child(HSeparator.new())
	var other := _label("\n".join(StarWindowScript.other_lines(t, _focus_needs)), Color.WHITE, true)
	other.name = "Other"
	_content.add_child(other)


func _build_approaches() -> void:
	var f := facts()
	if f.is_empty():
		_content.add_child(_reading_row())
		return
	for a: Dictionary in AdviceScript.APPROACHES:
		var fit := AdviceScript.approach_fit(a, f)
		var box := VBoxContainer.new()
		box.name = "Approach_" + str(a["id"])
		var head := HBoxContainer.new()
		box.add_child(head)
		var name_label := _label(str(a["name"]))
		name_label.name = "Name"
		head.add_child(name_label)
		var verdict := Label.new()
		verdict.name = "Verdict"
		match str(fit["verdict"]):
			"suits":
				verdict.text = "Suits you now"
				verdict.modulate = GOOD
			"later":
				verdict.text = "Later"
				verdict.modulate = WARN
			_:
				verdict.text = "Maybe"
				verdict.modulate = DIM
		head.add_child(verdict)
		box.add_child(_label(str(a["blurb"]), DIM, true))
		if str(fit["note"]) != "":
			box.add_child(_label(str(fit["note"]), verdict.modulate, true))
		var more := Button.new()
		more.name = "More"
		more.text = "Less" if _expanded.has(a["id"]) else "Details"
		more.focus_mode = Control.FOCUS_NONE
		var id := str(a["id"])
		more.pressed.connect(func() -> void: toggle_details(id))
		box.add_child(more)
		if _expanded.has(a["id"]):
			box.add_child(_label("Needs: " + str(a["needs"]), Color.WHITE, true))
			box.add_child(_label("Common mistake: " + str(a["mistake"]), Color.WHITE, true))
		_content.add_child(box)
		_content.add_child(HSeparator.new())


func toggle_details(id: String) -> void:
	if _expanded.has(id):
		_expanded.erase(id)
	else:
		_expanded[id] = true
	_signature = ""
	_refresh()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _open and key.keycode == KEY_ESCAPE:
		close_desk()
		get_viewport().set_input_as_handled()
	elif KeyBindings.is_key(key, "desk") and not key.ctrl_pressed and not key.alt_pressed and not (get_viewport().gui_get_focus_owner() is LineEdit):
		toggle()
		get_viewport().set_input_as_handled()
