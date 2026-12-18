class_name StarWindow
extends CanvasLayer
## The goals panel (#374, was the star progress window #375): click the star rating in the top bar or
## press G to open it. Three sections: what the next star needs (current / needed, ticked when met),
## the open demands with what is short, and the active events (time left, "If ignored:") with the VIP
## state. Esc, G or a second click closes it. View only: it reads the sim and never writes to it.

const TowerSim := preload("res://scripts/sim/tower.gd")
const StarRulesScript := preload("res://scripts/sim/star_rules.gd")
const DemandsScript := preload("res://scripts/sim/demands.gd")
const HudScript := preload("res://scripts/view/hud.gd")
const EventWindowScript := preload("res://scripts/view/event_window.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")
const VipScript := preload("res://scripts/sim/vip.gd")
const TenantRequestsScript := preload("res://scripts/sim/tenant_requests.gd")
const MessageLogScript := preload("res://scripts/view/message_log.gd")

const MARK_OK := "[OK]"
const MARK_NO := "[X]"

var tower: TowerSim = null
var panel: InfoPanel
var _open: bool = false
var _shown_tick: int = -1
var _focus_needs: bool = false  ## Opened from the Needs line: the demands section is marked.
var _goal_block: Control = null
var desk: Object = null  ## The Tower Desk (#692): when set, every way in opens its Milestones tab and this window stays shut.


## 1840 as "1,840".
static func group(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	for k in digits.length():
		if k > 0 and (digits.length() - k) % 3 == 0:
			out += ","
		out += digits[k]
	return ("-" if n < 0 else "") + out


## "4.5" while the half step stands (#377), else the whole number. The HUD and the Goals window both use it.
static func stars_text(t: Object) -> String:
	return "4.5" if t.half_star() else str(t.stars)


## The panel lines for a tower: the next star's requirements, the open demands, then the active
## events. Pure: reads the sim, changes nothing.
static func lines_for(t: Object) -> Array[String]:
	var lines: Array[String] = []
	lines.append_array(star_lines(t))
	lines.append("")
	lines.append_array(demand_lines(t))
	lines.append("")
	lines.append_array(request_lines(t))
	lines.append("")
	lines.append_array(event_lines(t))
	return lines


## One short how-to per requirement, in our own words; keyed by the StarRules field.
const HOWTO: Dictionary = {
	"population": "Add homes and offices, and keep people happy so they stay.",
	"security": "Build a security office reachable from the lobby.",
	"suites": "Build hotel suites and keep them clean and stocked.",
	"metro": "Build a metro station in the basement.",
	"demands_met": "Answer each open demand listed below, one by one.",
	"vip_good": "Keep a clean suite ready so the next VIP visit goes well.",
	"stars": "Earn the fifth star first.",
	"cathedral": "Build a cathedral on a high floor and keep it free of fire damage.",
}

const BAR_WIDTH := 220.0
const BAR_HEIGHT := 10.0


## One row per requirement of a goal table: {"field", "text", "have", "need", "ok", "howto"}. have and need drive
## the progress bar (a yes-or-no requirement is 0 or 1 of 1). Pure: reads the sim, changes nothing.
static func requirement_rows(t: Object, row: Dictionary) -> Array[Dictionary]:
	var facts: Dictionary = t.star_facts()
	var rows: Array[Dictionary] = []
	for field: String in row:
		var need: Variant = row[field]
		var is_flag := typeof(need) == TYPE_BOOL
		var ok := bool(facts.get(field, false)) if is_flag else int(facts.get(field, 0)) >= int(need)
		var have := (1 if ok else 0) if is_flag else int(facts.get(field, 0))
		var target := 1 if is_flag else int(need)
		var text := ""
		match field:
			"population": text = "Population %s / %s" % [group(have), group(target)]
			"security": text = "Security offices %d / %d" % [have, target]
			"suites": text = "Suites %d / %d" % [have, target]
			"metro": text = "Metro stations %d / %d" % [have, target]
			"stars": text = "Stars %d / %d" % [have, target]
			"cathedral": text = "Cathedral reached and not charred"
			"demands_met":
				var open_names := open_demand_names(t.demands)
				text = "No open demands" if open_names.is_empty() else "Open demands: " + ", ".join(open_names)
			"vip_good":
				var verdict: String = "good" if ok else ("bad, awaiting another visit" if t.vip.verdict() == VipScript.BAD else "pending")
				text = "VIP verdict: " + verdict
			_: text = "%s: need %s" % [field, str(need)]
		rows.append({"field": field, "text": text, "have": have, "need": target, "ok": ok, "howto": HOWTO.get(field, "")})
	return rows


## The rows for the next star, or for the top rank once the top star is reached. Empty once the top rank is won.
static func goal_rows(t: Object) -> Array[Dictionary]:
	var star: int = t.stars + 1
	if StarRulesScript.REQUIREMENTS.has(star):
		return requirement_rows(t, StarRulesScript.REQUIREMENTS[star])
	if t.wedding.top_rank():
		return []
	return requirement_rows(t, StarRulesScript.TOP_RANK)


## The heading above the goal rows.
static func goal_heading(t: Object) -> String:
	var star: int = t.stars + 1
	if StarRulesScript.REQUIREMENTS.has(star):
		return "Needed for star %d:" % star
	if t.wedding.top_rank():
		return "Top rank reached: the wedding was a success."
	return "Top star reached. Goal: the top rank"


## The line under the top-rank rows about the wedding, or "" when it does not apply.
static func goal_note(t: Object) -> String:
	if StarRulesScript.REQUIREMENTS.has(t.stars + 1) or t.wedding.top_rank():
		return ""
	if t.wedding.is_scheduled() or t.wedding.is_day():
		return "The wedding is set: it takes place on the weekend."
	return "When all three hold, a wedding sets itself for the next weekend."


## A heading then one "[OK] text" or "[X] text" per requirement of the next star, with progress.
## The window draws bars instead (goal_rows); these lines stay as the plain-text form.
static func star_lines(t: Object) -> Array[String]:
	if not StarRulesScript.REQUIREMENTS.has(t.stars + 1):
		return top_rank_lines(t)
	var lines: Array[String] = [goal_heading(t)]
	for r: Dictionary in goal_rows(t):
		lines.append("%s %s" % [MARK_OK if r["ok"] else MARK_NO, r["text"]])
	return lines


## The top-rank goal (StarRules.TOP_RANK) with progress per part, then the wedding state.
static func top_rank_lines(t: Object) -> Array[String]:
	var lines: Array[String] = [goal_heading(t)]
	if t.wedding.top_rank():
		return lines
	for r: Dictionary in goal_rows(t):
		lines.append("%s %s" % [MARK_OK if r["ok"] else MARK_NO, r["text"]])
	lines.append(goal_note(t))
	return lines


## The window's text below the goal bars: demands, tenant requests and events. focus_needs marks the demands heading.
static func other_lines(t: Object, focus_needs: bool = false) -> Array[String]:
	var lines: Array[String] = []
	var demands := demand_lines(t)
	if focus_needs:
		demands[0] = ">> " + demands[0]
	lines.append_array(demands)
	lines.append("")
	lines.append_array(request_lines(t))
	lines.append("")
	lines.append_array(event_lines(t))
	return lines


## The goal block as controls: a heading, then per requirement a label, a progress bar and (until met) a how-to line.
static func build_goal_block(t: Object) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "GoalBlock"
	var heading := Label.new()
	heading.name = "GoalHeading"
	heading.text = goal_heading(t)
	box.add_child(heading)
	for r: Dictionary in goal_rows(t):
		var label := Label.new()
		label.name = "Goal_" + str(r["field"])
		label.text = ("Done: " if r["ok"] else "") + str(r["text"])
		box.add_child(label)
		var bar := ProgressBar.new()
		bar.name = "Bar_" + str(r["field"])
		bar.min_value = 0.0
		bar.max_value = float(r["need"])
		bar.value = float(mini(int(r["have"]), int(r["need"])))
		bar.show_percentage = false
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.1, 0.1, 0.12, 0.95)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.35, 0.8, 0.45) if r["ok"] else Color(0.95, 0.75, 0.25)
		bar.add_theme_stylebox_override("background", back)
		bar.add_theme_stylebox_override("fill", fill)
		bar.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
		box.add_child(bar)
		if not r["ok"] and str(r["howto"]) != "":
			var how := Label.new()
			how.name = "HowTo_" + str(r["field"])
			how.text = str(r["howto"])
			how.modulate = Color(1, 1, 1, 0.7)
			how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			how.custom_minimum_size = Vector2(BAR_WIDTH, 0)
			box.add_child(how)
	var note := goal_note(t)
	if note != "":
		var n := Label.new()
		n.name = "GoalNote"
		n.text = note
		box.add_child(n)
	return box


## One line per open demand saying what is short, or a line saying there are none.
static func demand_lines(t: Object) -> Array[String]:
	var lines: Array[String] = ["Open demands:"]
	var counts: Dictionary = {}
	for room: int in t.rooms.room_ids():
		var kind: String = t.rooms.kind_of(room)
		counts[kind] = int(counts.get(kind, 0)) + 1
	var offices: int = counts.get("office", 0)
	var suites: int = counts.get("hotel_suite", 0)
	var any := false
	for id: int in DemandsScript.IDS:
		if not t.demands.is_open(id):
			continue
		any = true
		match id:
			DemandsScript.SECURITY:
				lines.append("Security: build a security office (0 / 1)")
			DemandsScript.SUITE:
				lines.append("Suites: %d / %d hotel suites" % [suites, DemandsScript.SUITES_FOR_STAR_4])
			DemandsScript.MEDICAL:
				var need_med := (offices + DemandsScript.OFFICES_PER_MEDICAL - 1) / DemandsScript.OFFICES_PER_MEDICAL
				lines.append("Medical: %d / %d medical centres for %d offices" % [int(counts.get("medical", 0)) + int(counts.get("emergency_room", 0)), need_med, offices])
			DemandsScript.RECYCLING:
				lines.append("Recycling: " + ("build a recycling centre" if int(counts.get("recycling", 0)) == 0 else "rubbish is overflowing, add recycling capacity"))
			DemandsScript.PARKING:
				lines.append("Parking: %d of %d spaces needed" % [Parking.working_spaces(t.rooms, t.grid), Parking.needed(offices, suites)])
	if not any:
		lines.append("None")
	for id: int in t.demands.soon_ids():
		lines.append("Coming soon: %s" % HudScript.DEMAND_NAMES[id])
	return lines


## One line per open tenant request (#584) with the days left, or a line saying there are none.
static func request_lines(t: Object) -> Array[String]:
	var lines: Array[String] = ["Tenant requests:"]
	var day: int = TenantRequestsScript.day_of(t.clock)
	for i in t.tenant_requests.open_count():
		var r: Array[int] = t.tenant_requests.request_at(i)
		var left: int = t.tenant_requests.days_left(i, day)
		var time := "%d day%s left" % [left, "" if left == 1 else "s"] if left > 0 else "overdue, last chance"
		var who: String = t.names.name_of(r[1])
		lines.append("%s asks for %s (%s)" % [who, MessageLogScript.TENANT_WANTS.get(r[0], "something"), time])
	if t.tenant_requests.open_count() == 0:
		lines.append("None")
	return lines


## One block per open event (title, time left, "If ignored:"), then the VIP state.
static func event_lines(t: Object) -> Array[String]:
	var lines: Array[String] = ["Active events:"]
	for entry: Dictionary in EventWindowScript.describe(t):
		lines.append("%s: %s" % [entry["title"], entry["time"]])
		if str(entry["ignored"]) != "":
			lines.append("  If ignored: " + str(entry["ignored"]))
	lines.append(vip_line(t))
	return lines


## The VIP state: a visit in progress, the days until the next one may come, or why none can.
static func vip_line(t: Object) -> String:
	var vip: VipScript = t.vip
	if vip.is_visiting():
		return "VIP visit in progress: the verdict comes at 10:00 am"
	if vip.is_good():
		return "VIP: the last visit went well"
	if t.stars < VipScript.VISIT_STARS:
		return "VIP: none comes before %d stars" % VipScript.VISIT_STARS
	var days: int = vip.next_day() - HotelScript.night_of(t.clock)
	if days > 0:
		return "VIP: the next visit may come in %d day%s" % [days, "" if days == 1 else "s"]
	return "VIP: a visit may start any evening from 6:00 pm if a suite is ready"


## The names of the open demands, by id order.
static func open_demand_names(demands: DemandsScript) -> Array[String]:
	var names: Array[String] = []
	for id: int in DemandsScript.IDS:
		if demands.is_open(id):
			names.append(HudScript.DEMAND_NAMES[id])
	return names


func _init() -> void:
	layer = 6
	panel = InfoPanel.new()
	panel.name = "StarPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = 48.0
	add_child(panel)


func bind(tower_value: TowerSim) -> void:
	tower = tower_value


func is_open() -> bool:
	if desk != null:
		return bool(desk.call("is_milestones_open"))
	return _open


func toggle() -> void:
	if desk != null:
		desk.call("toggle_milestones")
		return
	if _open:
		close()
	else:
		open()


func open() -> void:
	if tower == null:
		return
	if desk != null:
		desk.call("open_milestones", _focus_needs)
		_focus_needs = false
		return
	_open = true
	_refresh()


## Opens (or refreshes) the window with the open-demands section marked: the Needs line in the top bar leads here.
func open_at_needs() -> void:
	_focus_needs = true
	open()


func close() -> void:
	if desk != null:
		if bool(desk.call("is_milestones_open")):
			desk.call("close_desk")
		return
	_open = false
	_focus_needs = false
	panel.visible = false


func _process(_delta: float) -> void:
	if _open and tower != null and tower.tick != _shown_tick:
		_refresh()


func _refresh() -> void:
	_shown_tick = tower.tick
	panel.show_info("Goals (stars now %s)" % stars_text(tower), other_lines(tower, _focus_needs))
	if _goal_block != null:
		_goal_block.get_parent().remove_child(_goal_block)
		_goal_block.queue_free()
	_goal_block = build_goal_block(tower)
	panel.add_control(_goal_block)
	_goal_block.get_parent().move_child(_goal_block, 1)  # between the title and the demand text


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _open and desk == null and key.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif KeyBindings.is_key(key, "stars") and not key.ctrl_pressed and not key.alt_pressed and not (get_viewport().gui_get_focus_owner() is LineEdit):
		toggle()
		get_viewport().set_input_as_handled()
