class_name Parade
extends RefCounted
## Thanksgiving Day parade (#542): our own event, no original equivalent. Integers only, no random numbers and no stream: the
## day is a function of the clock and the tower.
##
## When: the second weekday of the year's last quarter (quarter 4, WD2: the year's "November"), every year. At 05:00 the tower is
## checked against the requirements in order: MIN_STARS stars, a ground lobby MIN_LOBBY columns wide, MIN_SHOPS food or shop
## rooms on floors 1 to 3 (standing and not cut off), and a permanent population of MIN_POPULATION. The first one missing logs
## "No parade this year: the city wants ..." and there is no parade. With all four the card opens (Events.open, manual kind 107,
## floor 1) and stays open until 09:00, when the parade steps off. The fly-past is a Q4 weekend night, so the two never share a day.
##
## The card's choices (0 is the default, taken at the timeout):
##   0 watch    the parade passes: outside visitors to food and shops on floors 1 to 3 rise WATCH_PERCENT.
##   1 sponsor  SPONSOR_COST dollars: the tower gets its own float and balloon, outside visitors rise SPONSOR_PERCENT, and every
##              resident's mood rises one step (Mood.STEP) once, when the parade steps off.
## The parade passes from PARADE_FROM (09:00) to PARADE_TO (12:00); the boost lasts from 09:00 to the end of the day (05:00), so
## the lunch and dinner crowds have it. Commerce adds the extra visitors apart from the ordinary crowd and with no random draw (an
## extra pass over the shops on floors 1 to 3, like the theatre's), after the rain's cut: Weather.cut applies to the boosted count, so a
## rainy parade is smaller than a dry one. The extras are not outside visitors in the population sense: counted in
## Commerce.festival_today, never in visitors_inside, population or the stars (as the festival's).
##
## Crowd cost: each minute from 09:00 to 12:00 everyone waiting in a hall queue on floor 1 gains QUEUE_STRESS (SPONSOR_QUEUE_STRESS
## when sponsored: a bigger crowd). UNVERIFIED tunables throughout.
##
## Saved (INTS): the phase, the open card's id, the level, whether the parade is waiting for its card, why a skipped year was
## skipped, and the parades held (never reset).

const EventsScript := preload("res://scripts/sim/events.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")

const KIND := 107
const MIN_STARS := 3
const MIN_LOBBY := 64
const MIN_SHOPS := 6
const MIN_POPULATION := 800
const SHOP_KINDS: Array[String] = ["fast_food", "restaurant", "cafe", "pizza", "sushi", "fine_dining", "bar", "grocery", "deli", "retail"]  ## Food and shops.
const FIRST_FLOOR := 1  ## The parade is seen from the street: floors 1 to 3.
const LAST_FLOOR := 3
const SPONSOR_COST := 40000
const WATCH_PERCENT := 20
const SPONSOR_PERCENT := 45
const QUEUE_STRESS := 1  ## Per minute of the parade, for each person queued at floor 1 (unverified).
const SPONSOR_QUEUE_STRESS := 2
const PARADE_FROM := 540  ## 09:00.
const PARADE_TO := 720  ## 12:00.
const LOBBY_FLOOR := 1

const IDLE := 0
const NOTICE := 1  ## The card is open or answered, the parade not yet stepped off.
const ACTIVE := 2  ## From 09:00 to 05:00 the next morning.

const CHOICE_WATCH := 0
const CHOICE_SPONSOR := 1
const LEVEL_NONE := 0
const LEVEL_WATCH := 1
const LEVEL_SPONSOR := 2

const WHY_NONE := 0
const WHY_STARS := 1
const WHY_LOBBY := 2
const WHY_SHOPS := 3
const WHY_POPULATION := 4

const INTS := 6

var _rooms: RoomsScript
var _phase: int = IDLE
var _event: int = 0
var _level: int = LEVEL_NONE
var _armed: int = 0
var _why: int = WHY_NONE
var _held: int = 0
var _minute: int = 0  ## Derived: the clock's minute at the last tick.


func _init(rooms: RoomsScript) -> void:
	_rooms = rooms


## The save's ints at rest (the migration step).
static func rest_ints() -> Array[int]:
	var ints: Array[int] = []
	ints.resize(INTS)
	ints.fill(0)
	return ints


# ---- reads ----

## True from 09:00 on the parade day to the next 05:00.
func is_active() -> bool:
	return _phase == ACTIVE


## True from the card to 09:00.
func is_announced() -> bool:
	return _phase == NOTICE


## True while the procession is on the street: 09:00 to 12:00 of the parade day.
func is_passing() -> bool:
	return _phase == ACTIVE and _minute >= PARADE_FROM and _minute < PARADE_TO


## 0 none, 1 watched, 2 sponsored.
func level() -> int:
	return _level if _phase == ACTIVE else LEVEL_NONE


func sponsored() -> bool:
	return _phase == ACTIVE and _level == LEVEL_SPONSOR


## Parades held, ever.
func held() -> int:
	return _held


## The reason the last parade was skipped (WHY_*), WHY_NONE otherwise.
func why_skipped() -> int:
	return _why


## Percent added to a shop kind's outside visitors on floors 1 to 3: 0 off the parade day and for other kinds.
func boost_percent(kind: String) -> int:
	if _phase != ACTIVE or not SHOP_KINDS.has(kind):
		return 0
	return SPONSOR_PERCENT if _level == LEVEL_SPONSOR else WATCH_PERCENT


## True for a floor the parade is seen from (1 to 3).
static func on_street_floor(floor_number: int) -> bool:
	return floor_number >= FIRST_FLOOR and floor_number <= LAST_FLOOR


## The parade's progress along the street, 0 to 1000 from 09:00 to 12:00 (the view's one input); -1 when it is not passing.
func progress() -> int:
	if not is_passing():
		return -1
	return (_minute - PARADE_FROM) * 1000 / (PARADE_TO - PARADE_FROM)


# ---- requirements ----

## Food and shop rooms on floors 1 to 3 that stand and are reached.
func shop_rooms(grid: GridScript) -> int:
	var n := 0
	for id in _rooms.room_ids():  # a finite list
		if not SHOP_KINDS.has(_rooms.kind_of(id)) or _rooms.is_charred(id) or _rooms.is_cut_off(id):
			continue
		var run := grid.run_of(id)
		if not run.is_empty() and on_street_floor(run[0]):
			n += 1
	return n


## The ground lobby's width in columns, 0 when there is none.
static func lobby_width(floors: FloorsScript) -> int:
	var span := floors.lobby_span()
	return 0 if span.is_empty() else span[1] - span[0] + 1


## [WHY_NONE, 0] when every requirement holds, else the first one missing and the number it wants.
func missing(stars: int, population: int, floors: FloorsScript, grid: GridScript) -> Array[int]:
	if stars < MIN_STARS:
		return [WHY_STARS, MIN_STARS] as Array[int]
	if lobby_width(floors) < MIN_LOBBY:
		return [WHY_LOBBY, MIN_LOBBY] as Array[int]
	if shop_rooms(grid) < MIN_SHOPS:
		return [WHY_SHOPS, MIN_SHOPS] as Array[int]
	if population < MIN_POPULATION:
		return [WHY_POPULATION, MIN_POPULATION] as Array[int]
	return [WHY_NONE, 0] as Array[int]


func kind() -> Dictionary:
	return {"id": KIND, "class": EventsScript.ORDINARY, "manual": true, "choices": 2, "timeout": EventsScript.DAY_TICKS, "floor": LOBBY_FLOOR,
		"deadline_minute": PARADE_FROM, "default": CHOICE_WATCH, "costs": [0, SPONSOR_COST], "title": "Thanksgiving parade",
		"text": "The Thanksgiving parade marches down the street at 09:00. Sponsor a float ($40,000) and your tower gets its own float and balloon: outside visitors to food and shops on floors 1 to 3 rise 45% and every resident cheers up. Just watch and they rise 20%. Either way the crowd loads the lobby and the ground elevators, and waiting riders there get more stressed.",
		"labels": ["Watch it pass", "Sponsor a float ($40,000)"],
		"ignored": "The parade passes: outside visitors to food and shops on floors 1 to 3 rise 20%."}


# ---- the day ----

## Called once a tick after the clock. `slow` is true on the ticks the tower looks for room to open the card.
func tick(clock: ClockScript, stars: int, population: int, floors: FloorsScript, grid: GridScript, people: PeopleScript, events: EventsScript, messages: MessagesScript, at_tick: int, slow: bool) -> void:
	_minute = clock.minute_of_day()
	if clock.day_started:
		_day_start(clock, stars, population, floors, grid, events, messages, at_tick)
	elif _armed == 1 and _phase == IDLE and slow and _minute < PARADE_FROM:
		_open_card(clock, events, messages, at_tick)  # the list was full at 05:00: try again
	if (_phase == NOTICE or _armed == 1) and _minute >= PARADE_FROM:
		_step_off(events, people, messages, at_tick)
	if is_passing():
		_crowd_stress(clock, people)


func _day_start(clock: ClockScript, stars: int, population: int, floors: FloorsScript, grid: GridScript, events: EventsScript, messages: MessagesScript, at_tick: int) -> void:
	_why = WHY_NONE
	_armed = 0
	if _phase == ACTIVE:
		_phase = IDLE
		_level = LEVEL_NONE
	elif _phase == NOTICE:
		if not events.event_of(_event).is_empty():
			events.withdraw(_event)
		_event = 0
		_phase = IDLE
	if clock.quarter() != ClockScript.QUARTERS_PER_YEAR or clock.day_of_week() != ClockScript.WD2:
		return
	var gap := missing(stars, population, floors, grid)
	if gap[0] != WHY_NONE:
		_why = gap[0]
		messages.add(at_tick, MessagesScript.PARADE_SKIPPED, gap[0], gap[1])
		return
	_armed = 1
	_open_card(clock, events, messages, at_tick)


func _open_card(clock: ClockScript, events: EventsScript, messages: MessagesScript, at_tick: int) -> void:
	var card := events.open(KIND, LOBBY_FLOOR, at_tick, clock)
	if card == 0:
		return  # the event list is full: try again on a later check
	_event = card
	_phase = NOTICE
	_armed = 0
	messages.add(at_tick, MessagesScript.PARADE_NOTICE)


## 09:00: the card is read (an unanswered or never-opened one is "watch") and the parade steps off.
func _step_off(events: EventsScript, people: PeopleScript, messages: MessagesScript, at_tick: int) -> void:
	var choice := CHOICE_WATCH
	for entry in events.resolved():  # a finite log
		if entry[0] == _event and _event != 0:
			choice = entry[2]
	if not events.event_of(_event).is_empty():
		events.withdraw(_event)  # still open at 09:00 (it should have timed out): treated as watched
	_event = 0
	_armed = 0
	_level = LEVEL_SPONSOR if choice == CHOICE_SPONSOR else LEVEL_WATCH
	_phase = ACTIVE
	_held += 1
	if _level == LEVEL_SPONSOR:
		for i in people.count():  # every resident cheers up one step
			people.set_mood(i, people.mood_of(i) + MoodScript.STEP)
	messages.add(at_tick, MessagesScript.PARADE_BEGAN, 1 if _level == LEVEL_SPONSOR else 0)


## Each minute of the parade the crowd stresses those waiting for a car at the lobby.
func _crowd_stress(clock: ClockScript, people: PeopleScript) -> void:
	if clock.minutes_over_last(1) == 0:
		return  # no new sim minute this tick (read from the clock, so a load cannot repeat one)
	var amount := SPONSOR_QUEUE_STRESS if _level == LEVEL_SPONSOR else QUEUE_STRESS
	for id in _rooms.queued_on_floor(LOBBY_FLOOR):  # a finite list
		var i := people.index_of(id)
		if i != -1:
			people.add_stress(i, amount)


# ---- save ----

func state_ints() -> Array[int]:
	return [_phase, _event, _level, _armed, _why, _held] as Array[int]


## What the state hash takes: nothing while no parade has been held, announced or skipped.
func hash_ints() -> Array[int]:
	if _phase == IDLE and _armed == 0 and _why == WHY_NONE and _held == 0:
		return [] as Array[int]
	return state_ints()


static func valid_ints(ints: Array) -> bool:
	if ints.size() != INTS:
		return false
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	return ints[0] >= IDLE and ints[0] <= ACTIVE and ints[1] >= 0 and ints[2] >= LEVEL_NONE and ints[2] <= LEVEL_SPONSOR and (ints[3] == 0 or ints[3] == 1) and ints[4] >= WHY_NONE and ints[4] <= WHY_POPULATION and ints[5] >= 0


func load_ints(ints: Array) -> void:
	_phase = ints[0]
	_event = ints[1]
	_level = ints[2]
	_armed = ints[3]
	_why = ints[4]
	_held = ints[5]
