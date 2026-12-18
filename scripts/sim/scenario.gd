class_name Scenario
extends RefCounted
## The running scenario's state and rules (#583). The data is in ScenarioTable; this holds which scenario runs, how it
## stands, and judges the goal. Integers only. It reads the clock and a few facts handed in by Tower, so it never reaches
## into the tower (and the sim stays one deterministic tick loop).
##
## When it looks: the goal's non-money parts (stars, a room on a floor the lobby reaches, people) are judged once a day, on the tick a day starts;
## anything about funds or built hotel rooms (a goal's funds_over or hotel_rooms, a fail floor) is judged only on the tick a quarter starts and at the
## deadline, which is a quarter start. Never every tick, never mid-quarter, so one bad week cannot lose a game.
## The goal wins the moment it holds; at a quarter start a held goal wins before a fail floor or the deadline can lose.
##
## Limits (banned room kinds, a floor cap) refuse placements while the scenario is ACTIVE. Winning or losing lifts them.

const ScenarioTableScript := preload("res://scripts/sim/scenario_table.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const DifficultyScript := preload("res://scripts/sim/difficulty.gd")

const ACTIVE := 0
const WON := 1
const LOST := 2  ## Lost and still showing the card; the player may keep playing (FREE).
const FREE := 3  ## Lost, and playing on with the limits lifted and nothing judged.

const BANNED_KIND := 110  ## Placement refused: the scenario bans this room kind (Rooms uses these codes; the ghost words them).
const FLOOR_CAP := 111  ## Placement refused: above the scenario's height limit.
const COUNT_LIMIT := 112  ## Placement refused: the tower already holds the most of this kind the scenario allows.

const QUARTERS_PER_YEAR := 4
const DAYS_PER_QUARTER := 5
const SCORE_STAR := 1000  ## Score: per star,
const SCORE_QUARTER_LEFT := 250  ## per quarter left on the clock when it was won,
const SCORE_FUNDS_DIVISOR := 1000  ## and a point per thousand dollars of the balance; plus one per person.
const STATE_SIZE := 6

var id: int = ScenarioTableScript.NONE
var status: int = ACTIVE
var start_index: int = 0  ## Quarters since the clock began, when the scenario began (the fixture tower is not at year 1).
var ended_days: int = 0  ## Whole days since the scenario began, when it was won or lost.
var score: int = 0  ## Set when it is won.
var ended_balance: int = 0  ## The balance when it ended, for the card.
var counts: bool = true  ## False on a Custom or sandbox tower (#639): never judged. Set by Tower, not saved.
var deadline_pct: int = 100  ## The tower's deadline percent (#690, Difficulty.DEADLINE). Set by Tower from its saved difficulty, so not saved here.
var rows: Dictionary = ScenarioTableScript.TABLE  ## The scenario rows read; tests swap in rows of their own. Not saved.


func _field(key: String, fallback: Variant = 0) -> Variant:
	return (rows.get(id, {}) as Dictionary).get(key, fallback)


func _has(key: String) -> bool:
	return (rows.get(id, {}) as Dictionary).has(key)


## Starts scenario new_id at the clock's present moment. An unknown id clears it.
func begin(new_id: int, clock: ClockScript) -> void:
	id = new_id if ScenarioTableScript.is_valid(new_id) else ScenarioTableScript.NONE
	status = ACTIVE
	start_index = quarter_index(clock)
	ended_days = 0
	score = 0
	ended_balance = 0


func is_set() -> bool:
	return id != ScenarioTableScript.NONE


## True while the scenario is judging and its limits bind.
func is_active() -> bool:
	return id != ScenarioTableScript.NONE and status == ACTIVE


static func quarter_index(clock: ClockScript) -> int:
	return (clock.year() - 1) * QUARTERS_PER_YEAR + clock.quarter() - 1


## Quarters elapsed since the scenario began.
func elapsed_quarters(clock: ClockScript) -> int:
	return quarter_index(clock) - start_index


## Whole days since the scenario began.
func elapsed_days(clock: ClockScript) -> int:
	return elapsed_quarters(clock) * DAYS_PER_QUARTER + clock.day_of_week()


## The deadline in quarters at this tower's difficulty: the row's quarters scaled by the deadline percent, rounded, at least 1.
func quarters() -> int:
	return DifficultyScript.deadline_quarters(int(_field("quarters")), deadline_pct)


## Whole quarters left before the deadline (0 on the deadline itself).
func quarters_left(clock: ClockScript) -> int:
	return maxi(quarters() - elapsed_quarters(clock), 0)


## Days left before the deadline.
func days_left(clock: ClockScript) -> int:
	return maxi(quarters() * DAYS_PER_QUARTER - elapsed_days(clock), 0)


## Judges the goal. Call on a tick a day starts (clock.day_started); `balance` is read for the funds parts only at a
## quarter start. Does nothing unless active. Returns the new status.
func judge(clock: ClockScript, stars: int, population: int, top_floor: int, balance: int, hotel_rooms: int = 0) -> int:
	if not is_active() or not counts:
		return status
	var at_boundary := clock.quarter_started
	if _goal_met(stars, population, top_floor, balance, at_boundary, hotel_rooms):
		_end(WON, clock, stars, population, balance)
	elif at_boundary:
		if _has("fail_funds_below") and balance < int(_field("fail_funds_below")):
			_end(LOST, clock, stars, population, balance)
		elif elapsed_quarters(clock) >= quarters():
			_end(LOST, clock, stars, population, balance)
	return status


func _goal_met(stars: int, population: int, top_floor: int, balance: int, at_boundary: bool, hotel_rooms: int = 0) -> bool:
	if not (_has("stars") or _has("floor") or _has("population") or _has("funds_over") or _has("hotel_rooms")):
		return false  # a row with no goal can only be lost
	if _has("stars") and stars < int(_field("stars")):
		return false
	if _has("floor") and top_floor < int(_field("floor")):
		return false
	if _has("population") and population < int(_field("population")):
		return false
	if _has("funds_over"):
		if not at_boundary or balance <= int(_field("funds_over")):
			return false
	if _has("hotel_rooms"):
		if not at_boundary or hotel_rooms < int(_field("hotel_rooms")):
			return false
	return true


func _end(new_status: int, clock: ClockScript, stars: int, population: int, balance: int) -> void:
	status = new_status
	ended_days = elapsed_days(clock)
	ended_balance = balance
	if new_status == WON:
		score = stars * SCORE_STAR + quarters_left(clock) * SCORE_QUARTER_LEFT + maxi(balance, 0) / SCORE_FUNDS_DIVISOR + population


## The loss card's "keep playing": limits lifted, nothing judged. A no-op unless lost.
func keep_playing() -> void:
	if status == LOST:
		status = FREE


## The refusal code for placing kind with its top at floor_number, or 0 (Rooms.OK). Only while active.
func refusal(kind: String, floor_number: int) -> int:
	if not is_active():
		return 0
	var banned: Array = _field("banned", [])
	if banned.has(kind):
		return BANNED_KIND
	if _has("floor_cap") and floor_number > int(_field("floor_cap")):
		return FLOOR_CAP
	return 0


## The most rooms of kind the scenario allows while it is active, or -1 for no limit.
func max_of(kind: String) -> int:
	if not is_active():
		return -1
	var caps: Dictionary = _field("max_count", {})
	return int(caps[kind]) if caps.has(kind) else -1


## "This scenario allows at most 5 offices": the ghost's words for COUNT_LIMIT.
func limit_text(kind: String) -> String:
	var cap := max_of(kind)
	var noun := kind.replace("_", " ")
	return "This scenario allows at most %d %s%s" % [cap, noun, "" if cap == 1 else "s"]


## The calendar position of whole days elapsed, for the win and loss cards: "Year 2, quarter 3, day 4" is the last day done.
static func date_text(days: int) -> String:
	if days <= 0:
		return "Year 1, quarter 1, day 1"
	var last := days - 1
	var per_year := QUARTERS_PER_YEAR * DAYS_PER_QUARTER
	return "Year %d, quarter %d, day %d" % [last / per_year + 1, (last % per_year) / DAYS_PER_QUARTER + 1, last % DAYS_PER_QUARTER + 1]


## The banner line while the scenario is active: the goal and the time left.
func banner_text(clock: ClockScript) -> String:
	var left := quarters_left(clock)
	var years := left / QUARTERS_PER_YEAR
	var rest := left % QUARTERS_PER_YEAR
	var time := "%d quarter%s" % [left, "" if left == 1 else "s"]
	if years > 0 and rest == 0:
		time = "%d year%s" % [years, "" if years == 1 else "s"]
	elif years > 0:
		time = "%d year%s %d quarter%s" % [years, "" if years == 1 else "s", rest, "" if rest == 1 else "s"]
	return "%s: %s. Time left: %s (%d days)" % [ScenarioTableScript.title(id), ScenarioTableScript.goal_text(id), time, days_left(clock)]


func state_ints() -> Array[int]:
	return [id, status, start_index, ended_days, score, ended_balance] as Array[int]


## What a hash adds: nothing without a scenario, so every ordinary tower hashes as before.
func hash_ints() -> Array[int]:
	if id == ScenarioTableScript.NONE:
		return [] as Array[int]
	return state_ints()


static func rest_ints() -> Array[int]:
	return [0, ACTIVE, 0, 0, 0, 0] as Array[int]


static func valid_ints(ints: Array) -> bool:
	if ints.size() != STATE_SIZE:
		return false
	for n: Variant in ints:
		if typeof(n) != TYPE_INT:
			return false
	return ScenarioTableScript.is_valid(ints[0]) and ints[1] >= ACTIVE and ints[1] <= FREE and ints[2] >= 0 and ints[3] >= 0


func load_ints(ints: Array) -> void:
	id = ints[0]
	status = ints[1]
	start_index = ints[2]
	ended_days = ints[3]
	score = ints[4]
	ended_balance = ints[5]
