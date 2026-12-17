extends CanvasLayer
## Top bar: date, period, money, population, stars, plus pause and 3 speeds.
## Reads the sim read-only; pause and speed go to the SimDriver, never into the sim.

const Clock := preload("res://scripts/sim/clock.gd")
const FinanceScript := preload("res://scripts/sim/finance.gd")
const Driver := preload("res://scripts/view/sim_driver.gd")
const DemandsScript := preload("res://scripts/sim/demands.gd")
const DEMAND_NAMES: Dictionary = {1: "security", 2: "suite", 3: "medical", 4: "recycling", 5: "parking", 6: "food", 7: "hotel rooms", 8: "restaurant or bar"}
const DAY_NAMES: Array[String] = ["WD1", "WD2", "WD3", "WD4", "WE"]

@onready var _driver: Driver = $SimDriver
@onready var _date: Label = %DateLabel
@onready var _period: Label = %PeriodLabel
@onready var _money: Label = %MoneyLabel
@onready var _population: Label = %PopulationLabel
@onready var _stars: Label = %StarsLabel
@onready var _demands: Label = %DemandsLabel
@onready var _slow: Label = %SlowLabel
@onready var _pause: Button = %PauseButton
signal needs_pressed  ## The Needs line was clicked: the owner opens the Goals window at the open demands.

@onready var _speed_buttons: Array[Button] = [%Speed1Button, %Speed2Button, %Speed3Button]


func _ready() -> void:
	_pause.pressed.connect(_toggle_pause)
	for i in _speed_buttons.size():
		_speed_buttons[i].pressed.connect(_driver.set_speed.bind(i))
	_demands.mouse_filter = Control.MOUSE_FILTER_STOP
	_demands.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_demands.tooltip_text = "Click for what each need takes."
	_demands.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			needs_pressed.emit())
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if KeyBindings.is_key(key, "pause"):
		_toggle_pause()
	elif KeyBindings.is_key(key, "speed_1"):
		_driver.set_speed(0)
	elif KeyBindings.is_key(key, "speed_2"):
		_driver.set_speed(1)
	elif KeyBindings.is_key(key, "speed_3"):
		_driver.set_speed(2)


func _toggle_pause() -> void:
	_driver.set_paused(not _driver.paused)


## Whole dollars with thousands separators: 2000000 -> "$2,000,000", -500 -> "-$500".
static func format_money(dollars: int) -> String:
	var digits := str(absi(dollars))
	var grouped := ""
	while digits.length() > 3:
		grouped = "," + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if dollars < 0 else "") + "$" + digits + grouped


## The open demands for the top bar: "" when none, else "Needs: security, parking".
static func format_demands(demands: DemandsScript) -> String:
	if demands.open_count() == 0:
		return ""
	var names: Array[String] = []
	for id: int in DemandsScript.IDS:
		if demands.is_open(id):
			names.append(DEMAND_NAMES[id])
	return "Needs: " + ", ".join(names)


## A change since last quarter as the bar shows it: "" when nothing moved, else " \u25B2 +$500" or " \u25BC -$500".
static func trend_text(now: int, before: int, as_money: bool = false) -> String:
	var delta := now - before
	if delta == 0:
		return ""
	var mag := format_money(absi(delta)) if as_money else str(absi(delta))
	return "  \u25B2 +%s" % mag if delta > 0 else "  \u25BC -%s" % mag


## The ledger balance at the end of the previous quarter: the opening funds and every line booked before that quarter began (so the first quarter compares with the start).
## Uses only what the ledger already keeps.
static func balance_last_quarter(ledger: Object, at_tick: int) -> int:
	var boundary: int = FinanceScript.quarter_of(at_tick) * FinanceScript.ticks_per_quarter()
	var total := 0
	for line: Array in ledger.lines:
		if int(line[0]) < boundary or int(line[0]) == 0:  # the opening funds always count
			total += int(line[1])
	return total


## The permanent population: registered people, who change only on move-in and move-out (#456). The
## "per day" figure is gone: it counted outside visitors, who are not part of it.
static func format_population(count: int) -> String:
	return "Pop %d" % count


## Tooltip text: the permanent population split by group (Tower.population_breakdown "overall", no visitors).
static func population_tooltip(breakdown: Dictionary) -> String:
	var overall: Dictionary = breakdown["overall"]
	var total := int(overall["residents"]) + int(overall["workers"]) + int(overall["guests"])
	return "Permanent population: %d
  Residents %d, workers %d, hotel guests %d" % [total, overall["residents"], overall["workers"], overall["guests"]]


## The six periods of the day by name (index 0 is period 1).
const PERIOD_NAMES: Array[String] = ["Morning rush", "Morning", "Lunch rush", "Afternoon", "Evening rush", "Night"]
const RUSH_TINT := Color(1.0, 0.75, 0.3)


## True for a rush-hour period (1 to 6): one that runs longer than the average period, so the clock slows.
static func is_rush(period: int) -> bool:
	return Clock.period_ticks(period - 1) * Clock.PERIODS > Clock.DAY_TICKS


## "Period 3: Lunch rush", with a clock-slowing mark on a rush hour.
static func period_text(period: int) -> String:
	var name := PERIOD_NAMES[clampi(period - 1, 0, Clock.PERIODS - 1)]
	return "Period %d: %s%s" % [period, name, " >>" if is_rush(period) else ""]


## The group split loops over every person, so it is rebuilt only when the tower or the head count changes.
var _pop_tower: Object = null
var _pop_count: int = -1
## Population and stars at the end of last quarter: the sim keeps no history of them, so the bar notes them when the
## quarter changes (view state only, not saved). The first quarter compares with the start.
var _trend_tower: Object = null
var _trend_quarter: int = -1
var _trend_tick: int = 0
const LOAD_JUMP_TICKS := 600  ## A tick change this big in one frame is a load (it fills the same tower object).
var _pop_before: int = 0
var _pop_latest: int = 0
var _stars_before: int = 1
var _stars_latest: int = 1


## Rolls the population and stars baselines on a new quarter, or when the tower is swapped (a load).
func _update_trend_baseline() -> void:
	var tower: Object = _driver.tower
	var quarter: int = FinanceScript.quarter_of(tower.tick)
	var count: int = tower.people.count()
	var jumped := absi(tower.tick - _trend_tick) > LOAD_JUMP_TICKS
	_trend_tick = tower.tick
	if tower != _trend_tower or jumped:
		_trend_tower = tower
		_trend_quarter = quarter
		_pop_before = count
		_pop_latest = count
		_stars_before = tower.stars
		_stars_latest = tower.stars
		_pop_count = -1
	elif quarter != _trend_quarter:
		_trend_quarter = quarter
		_pop_before = _pop_latest
		_stars_before = _stars_latest
		_pop_count = -1
	_pop_latest = count
	_stars_latest = tower.stars


func _refresh() -> void:
	var clock := _driver.tower.clock
	_date.text = "Y%d Q%d %s  %02d:%02d" % [
		clock.year(), clock.quarter(), DAY_NAMES[clock.day_of_week()], clock.hour(), clock.minute()]
	_period.text = period_text(clock.period())
	_period.tooltip_text = "Rush hours run slower on the clock (more ticks per period)." if is_rush(clock.period()) else ""
	_period.modulate = RUSH_TINT if is_rush(clock.period()) else Color.WHITE
	_period.mouse_filter = Control.MOUSE_FILTER_STOP
	_update_trend_baseline()
	var money_before := balance_last_quarter(_driver.tower.ledger, _driver.tower.tick)
	_money.text = format_money(_driver.tower.ledger.balance) + trend_text(_driver.tower.ledger.balance, money_before, true)
	_money.tooltip_text = "Against the end of last quarter (%s)." % format_money(money_before)
	_stars.text = "Stars %s" % StarWindow.stars_text(_driver.tower) + trend_text(_driver.tower.stars, _stars_before) + ("  \u2605 Top rank" if _driver.tower.wedding.top_rank() else "") + ("   DEMO" if DemoMode.active() else "") + ("   Cheats used" if _driver.tower.cheated else "") + ("   Modded" if _driver.tower.modded else "") + ("   " + _driver.tower.mode_label().to_upper() if _driver.tower.mode_label() != "" else "")
	var count: int = _driver.tower.people.count()
	if _driver.tower != _pop_tower or count != _pop_count:
		_pop_tower = _driver.tower
		_pop_count = count
		_population.text = format_population(count) + trend_text(count, _pop_before)
		_population.tooltip_text = population_tooltip(_driver.tower.population_breakdown())
	var needs := format_demands(_driver.tower.demands)
	_demands.text = needs
	_demands.visible = needs != ""
	# The label always takes its space (toggling visible would reflow the speed buttons); only its alpha changes.
	var slow := _driver.running_slow()
	_slow.modulate.a = 1.0 if slow else 0.0
	_slow.mouse_filter = Control.MOUSE_FILTER_STOP if slow else Control.MOUSE_FILTER_IGNORE
	_pause.text = "Resume" if _driver.paused else "Pause"
	for i in _speed_buttons.size():
		_speed_buttons[i].disabled = i == _driver.speed_index
