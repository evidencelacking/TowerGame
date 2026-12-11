class_name FourthOfJuly
extends RefCounted
## The Fourth of July (#552, design in #540): our own event, no original equivalent. Integers only, no random numbers and no
## stream: the day is a function of the clock, the weather and the tower.
##
## When: the first weekday of the year's third quarter (quarter 3, WD1: the year's "July"), every year. At 05:00 the tower is
## checked against the requirements in order: MIN_STARS stars, then a permanent population of MIN_POPULATION. The first one missing
## logs "No Fourth of July this year: the city wants ..." and there is no event. With both the card opens (Events.open, manual kind
## 108, floor 1) and stays open until CALL_AT (17:00), when the evening is called.
##
## The card's choices (0 is the default, taken at the timeout):
##   0 ignore   the city's own show: small fireworks low on the skyline at 21:00; outside visitors to food and shops rise
##              IGNORE_PERCENT from CALL_AT to the settle (23:00).
##   1 host     HOST_COST dollars: the tower launches the show from its roof at 21:00; food and shops rise HOST_PERCENT, the
##              rooftop spaces draw double (the observation deck, the one rooftop space with outside visitors of its own, takes
##              DECK_PERCENT more: +100%), and at 21:00 every condo and hotel resident's mood rises one step (Mood.STEP) once.
##              On the show night outside visitors also go to every public space (CROWD_KINDS and the lobby), from CROWD_AT to the
##              settle, each a crowd scaled to its width (crowd_for; half as big for the city's show), counted as outside visitors the
##              way the observation deck's are (Commerce visitors_inside and visitors_today) and drawn looking up (#561).
##              Offered only when the tower has a roof deck, garden, pool deck or observation deck that stands, is reached and is not
##              built over (DECK_KINDS); the card says why when it has none, and offers only "ignore". Hosting needs HOST_COST in
##              funds: without it the choice is refused and the card stays open (Tower's CHOOSE_EVENT).
## At CALL_AT the card is read. A hosted show on a rainy evening is POSTPONED once a year: it moves to the next day (WD2) with
## no boost tonight and, tomorrow, the same evening in full; the rain is not asked about a second time. The $50,000 is kept.
##
## Boost: Commerce adds the extra visitors apart from the ordinary crowd, with no random draw, after the rain's cut (Weather.cut
## applies to the boosted count, so a rainy night is smaller than a dry one). The extras are not outside visitors in the population
## sense: counted in Commerce.festival_today and here (extras), never in visitors_inside, population or the stars.
##
## Crowd cost: each minute from CALL_AT to STRESS_TO everyone waiting in a hall queue on floor 1 gains QUEUE_STRESS (HOST_QUEUE_STRESS
## when hosted). The next morning a line logs the extra customers. UNVERIFIED tunables throughout.
##
## The view plays the show when `shows()` rises (21:00): level() 2 is the roof show, 1 the city's.
##
## Saved (INTS): the phase, the open card's id, the level, whether the day waits for its card, why a skipped year was skipped, the
## shows held (never reset), the postpone state (0 none, 1 postponed tonight, 2 the moved night), the year's postpone flag, whether
## 21:00 has come, the extra customers today, and whether the card offers hosting.

const EventsScript := preload("res://scripts/sim/events.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const WeatherScript := preload("res://scripts/sim/weather.gd")
const OutdoorsScript := preload("res://scripts/sim/outdoors.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const ParadeScript := preload("res://scripts/sim/parade.gd")

const KIND := 108
const MIN_STARS := 3
const MIN_POPULATION := 1000
const DECK_KINDS: Array[String] = ["roof_deck", "garden", "pool_deck", "observation_deck"]
const HOST_COST := 50000
const IGNORE_PERCENT := 10
const HOST_PERCENT := 30
const DECK_PERCENT := 100  ## The observation deck's outside visitors when hosted: double.
const DECK_KIND := "observation_deck"
const CROWD_KINDS: Array[String] = ["roof_deck", "garden", "pool_deck", "playground", "observation_deck"]  ## Public spaces with a crowd on show night (#561); the lobby too.
const CROWD_AT := 1200  ## 20:00: onlookers gather at every public space, to the settle.
const CROWD_PER_CELL_PERCENT := 75  ## Hosted: a space draws this percent of its width in onlookers (the city show: half of that).
const CROWD_CAP := 48  ## No space draws more than this.
const LOBBY_SPACE := 0  ## The id crowd_spaces gives the lobby.
const CALL_AT := 1020  ## 17:00: the card is read, the rain asked about, the boost begins.
const SHOW_AT := 1260  ## 21:00: the fireworks.
const BOOST_TO := 1380  ## 23:00, the settle.
const STRESS_TO := 1320  ## 22:00.
const QUEUE_STRESS := 1  ## Per minute, for each person queued at floor 1 (unverified).
const HOST_QUEUE_STRESS := 2
const LOBBY_FLOOR := 1
const QUARTER := 3

const IDLE := 0
const NOTICE := 1  ## The card is open or answered, the evening not yet called.
const ACTIVE := 2  ## From CALL_AT to 05:00 the next morning (and the moved night).

const CHOICE_IGNORE := 0
const CHOICE_HOST := 1
const LEVEL_NONE := 0
const LEVEL_CITY := 1
const LEVEL_HOST := 2

const WAIT_NONE := 0
const WAIT_POSTPONED := 1  ## Rained off tonight: the show is tomorrow.
const WAIT_MOVED := 2  ## It is the moved night.

const WHY_NONE := 0
const WHY_STARS := 1
const WHY_POPULATION := 2

const INTS := 11

var _rooms: RoomsScript
var _phase: int = IDLE
var _event: int = 0
var _level: int = LEVEL_NONE
var _crowd_counted := false  ## Commerce counted tonight's onlookers at the 20:00 crossing. Not saved: a loaded game has counted none, so the view draws none.
var _armed: int = 0
var _why: int = WHY_NONE
var _shows: int = 0
var _wait: int = WAIT_NONE
var _postponed: int = 0
var _shown: int = 0
var _extras: int = 0
var _deck: int = 0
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

## True from the evening's call to the next 05:00 (and through a postponed night to the moved night's end).
func is_active() -> bool:
	return _phase == ACTIVE


## True from 05:00 to the call: the card is open or answered.
func is_announced() -> bool:
	return _phase == NOTICE


## 0 none, 1 the city's show, 2 hosted.
func level() -> int:
	return _level if _phase == ACTIVE else LEVEL_NONE


func hosted() -> bool:
	return _phase == ACTIVE and _level == LEVEL_HOST


## Shows held, ever: it rises at 21:00 of the night the fireworks go up (the view's one trigger).
func shows() -> int:
	return _shows


## True on the night the rain called the show off (it is tomorrow).
func is_postponed() -> bool:
	return _phase == ACTIVE and _wait == WAIT_POSTPONED


## True when the year's postponement has been used.
func was_postponed() -> bool:
	return _postponed == 1


## Extra customers the evening has brought so far (reset the next morning).
func extras() -> int:
	return _extras


## The reason the last event was skipped (WHY_*), WHY_NONE otherwise.
func why_skipped() -> int:
	return _why


## True when the open card offers hosting.
func offers_host() -> bool:
	return _deck == 1


## True between the call and the settle on a night with a show.
func in_evening(minute: int) -> bool:
	return _phase == ACTIVE and _wait != WAIT_POSTPONED and minute >= CALL_AT and minute < BOOST_TO


## Percent added to a kind's outside visitors at `minute`: food and shops get the show's percent; hosted, the observation deck
## (the rooftop draw) doubles. 0 off the evening and for other kinds.
func boost_percent(kind: String, minute: int) -> int:
	if not in_evening(minute):
		return 0
	if kind == DECK_KIND:
		return DECK_PERCENT if _level == LEVEL_HOST else 0
	if not ParadeScript.SHOP_KINDS.has(kind):
		return 0
	return HOST_PERCENT if _level == LEVEL_HOST else IGNORE_PERCENT


## Onlookers at a public space `width` cells wide on a show night: a share of its width, capped; the city's own show draws half.
static func crowd_for(width: int, hosted: bool) -> int:
	var hosted_crowd := mini(width * CROWD_PER_CELL_PERCENT / 100, CROWD_CAP)
	return hosted_crowd if hosted else hosted_crowd / 2


## The public spaces with a crowd at `minute`, as [room id, onlookers] in id order, the lobby (LOBBY_SPACE) last. Empty off the
## evening, before CROWD_AT and for a space that is burned, cut off, closed up, shut by the weather or built over (#561).
func crowd_spaces(grid: GridScript, floors: FloorsScript, minute: int) -> Array:
	var out: Array = []
	if not in_evening(minute) or minute < CROWD_AT:
		return out
	for id in _rooms.room_ids():  # a finite list, in id order
		var kind := _rooms.kind_of(id)
		if not CROWD_KINDS.has(kind) or _rooms.is_charred(id) or _rooms.is_cut_off(id) or not grid.has_occupant(id) or _rooms.is_closed_up(grid, id):
			continue
		var count := crowd_for(int(CatalogueScript.field(kind, "width")), _level == LEVEL_HOST)
		if count > 0:
			out.append([id, count])
	var span := floors.lobby_span()
	if not span.is_empty():
		var lobby_crowd := crowd_for(span[1] - span[0] + 1, _level == LEVEL_HOST)
		if lobby_crowd > 0:
			out.append([LOBBY_SPACE, lobby_crowd])
	return out


## Commerce calls this when it counts the evening's onlookers (the 20:00 crossing).
func mark_crowd_counted() -> void:
	_crowd_counted = true


## True when the sim counted tonight's onlookers, so the view may draw them (read-only; see crowd_spaces).
func crowd_counted() -> bool:
	return _crowd_counted


## Adds extra customers to the day's count (Commerce calls it as it seats them).
func add_extras(n: int) -> void:
	_extras += n


# ---- requirements ----

## True when a roof deck, garden, pool deck or observation deck stands, is reached, is not burned and is not built over.
func has_deck(grid: GridScript) -> bool:
	for id in _rooms.room_ids():  # a finite list
		if not DECK_KINDS.has(_rooms.kind_of(id)) or _rooms.is_charred(id) or _rooms.is_cut_off(id) or not grid.has_occupant(id):
			continue
		if _rooms.kind_of(id) == DECK_KIND:
			if not _rooms.is_closed_up(grid, id):
				return true
		elif not OutdoorsScript.covered(grid, grid.run_of(id)):
			return true  # the weather shuts a space for the day: a show is for the night
	return false


## [WHY_NONE, 0] when every requirement holds, else the first one missing and the number it wants.
func missing(stars: int, population: int) -> Array[int]:
	if stars < MIN_STARS:
		return [WHY_STARS, MIN_STARS] as Array[int]
	if population < MIN_POPULATION:
		return [WHY_POPULATION, MIN_POPULATION] as Array[int]
	return [WHY_NONE, 0] as Array[int]


func kind() -> Dictionary:
	return {"id": KIND, "class": EventsScript.ORDINARY, "manual": true, "choices": 2, "timeout": EventsScript.DAY_TICKS, "floor": LOBBY_FLOOR,
		"deadline_minute": CALL_AT, "default": CHOICE_IGNORE, "costs": [0, HOST_COST], "title": "Fourth of July", "dynamic": _live,
		"text": "It is the Fourth of July. Host the fireworks ($50,000) and the show goes up from your roof at 21:00: outside visitors to food and shops rise 30% this evening, the rooftop spaces draw double and every condo and hotel guest cheers up. Ignore it and the city sets off its own show: outside visitors rise 10%. Either way the crowd loads the lobby and the ground elevators, and waiting riders there get more stressed. Rain postpones a hosted show once.",
		"labels": ["Ignore it", "Host the show ($50,000)"],
		"ignored": "The city's own fireworks go up at 21:00: outside visitors to food and shops rise 10% this evening."}


## The card without hosting when the tower has no deck (it says why).
func _live() -> Dictionary:
	if _deck == 1:
		return {}
	return {"choices": 1, "costs": [0], "labels": ["Ignore it"],
		"text": "It is the Fourth of July. Hosting the fireworks needs a roof deck, roof garden, pool deck or observation deck, and the tower has none, so the city sets off its own show: outside visitors to food and shops rise 10% this evening. The crowd loads the lobby and the ground elevators, and waiting riders there get more stressed."}


# ---- the day ----

## Called once a tick after the clock. `slow` is true on the ticks the tower looks for room to open the card.
func tick(clock: ClockScript, stars: int, population: int, grid: GridScript, people: PeopleScript, events: EventsScript, messages: MessagesScript, weather: WeatherScript, at_tick: int, slow: bool, ledger: LedgerScript = null) -> void:
	_minute = clock.minute_of_day()
	if clock.day_started:
		_day_start(clock, stars, population, grid, events, messages, at_tick, ledger)
	elif _armed == 1 and _phase == IDLE and slow and _minute < CALL_AT:
		_open_card(grid, events, messages, clock, at_tick)  # the list was full at 05:00: try again
	if (_phase == NOTICE or _armed == 1) and _minute >= CALL_AT:
		_call(clock, grid, events, messages, weather, at_tick, ledger)
	if _phase == ACTIVE and _wait != WAIT_POSTPONED:
		if _shown == 0 and _minute >= SHOW_AT:
			_show(people)
		_crowd_stress(clock, people)


func _day_start(clock: ClockScript, stars: int, population: int, grid: GridScript, events: EventsScript, messages: MessagesScript, at_tick: int, ledger: LedgerScript) -> void:
	_why = WHY_NONE
	_armed = 0
	if _phase == ACTIVE and _wait == WAIT_POSTPONED:  # rained off yesterday: tonight is the show
		_wait = WAIT_MOVED
		_shown = 0
		_crowd_counted = false
		if _level == LEVEL_HOST and not has_deck(grid):  # the deck is gone since the choice: back to the city's show (#574)
			_level = LEVEL_CITY
			_refund_host(ledger, messages, at_tick)
			messages.add(at_tick, MessagesScript.FOURTH_BEGAN, 0)
			return
		messages.add(at_tick, MessagesScript.FOURTH_BEGAN, 1)
		return
	if _phase == ACTIVE:
		if _extras > 0:
			messages.add(at_tick, MessagesScript.FOURTH_TAKINGS, _extras, 1 if _level == LEVEL_HOST else 0)
		_phase = IDLE
		_level = LEVEL_NONE
		_wait = WAIT_NONE
		_shown = 0
		_extras = 0
		_crowd_counted = false
	elif _phase == NOTICE:
		if not events.event_of(_event).is_empty():
			events.withdraw(_event)
		_event = 0
		_phase = IDLE
	if clock.quarter() != QUARTER or clock.day_of_week() != ClockScript.WD1:
		return
	_postponed = 0  # a new year's July: the rain may postpone once again
	var gap := missing(stars, population)
	if gap[0] != WHY_NONE:
		_why = gap[0]
		messages.add(at_tick, MessagesScript.FOURTH_SKIPPED, gap[0], gap[1])
		return
	_armed = 1
	_open_card(grid, events, messages, clock, at_tick)


func _open_card(grid: GridScript, events: EventsScript, messages: MessagesScript, clock: ClockScript, at_tick: int) -> void:
	_deck = 1 if has_deck(grid) else 0  # the card's choices follow the tower now
	var card := events.open(KIND, LOBBY_FLOOR, at_tick, clock)
	if card == 0:
		return  # the event list is full: try again on a later check
	_event = card
	_phase = NOTICE
	_armed = 0
	messages.add(at_tick, MessagesScript.FOURTH_NOTICE, _deck)


## Gives the host fee back through the ledger and logs it (#574). A null ledger (a bare unit test) only logs.
func _refund_host(ledger: LedgerScript, messages: MessagesScript, at_tick: int) -> void:
	if ledger != null:
		ledger.refund(at_tick, HOST_COST, KIND)
	messages.add(at_tick, MessagesScript.FOURTH_REFUND, HOST_COST)


## CALL_AT: the card is read (an unanswered or never-opened one is "ignore"), the roof checked again, the rain asked about.
func _call(clock: ClockScript, grid: GridScript, events: EventsScript, messages: MessagesScript, weather: WeatherScript, at_tick: int, ledger: LedgerScript) -> void:
	var choice := CHOICE_IGNORE
	for entry in events.resolved():  # a finite log
		if entry[0] == _event and _event != 0:
			choice = entry[2]
	if not events.event_of(_event).is_empty():
		events.withdraw(_event)  # still open at the call (it should have timed out): treated as ignored
	_event = 0
	_armed = 0
	var host: bool = choice == CHOICE_HOST and has_deck(grid)
	if choice == CHOICE_HOST and not host:  # the $50,000 was charged at the choice: give it back (#574)
		_refund_host(ledger, messages, at_tick)
	_level = LEVEL_HOST if host else LEVEL_CITY
	_phase = ACTIVE
	_shown = 0
	_wait = WAIT_NONE
	if host and _postponed == 0 and weather != null and weather.is_raining(clock):
		_postponed = 1
		_wait = WAIT_POSTPONED
		messages.add(at_tick, MessagesScript.FOURTH_POSTPONED)
		return
	messages.add(at_tick, MessagesScript.FOURTH_BEGAN, 1 if host else 0)


## 21:00: the fireworks go up, and a hosted show lifts every condo and hotel resident one step.
func _show(people: PeopleScript) -> void:
	_shown = 1
	_shows += 1
	if _level != LEVEL_HOST:
		return
	for i in people.count():
		var home := people.home_of(i)
		if home == PeopleScript.NONE or not _rooms.has_room(home):
			continue
		var kind := _rooms.kind_of(home)
		if CatalogueScript.is_condo(kind) or HotelScript.is_hotel_kind(kind):
			people.set_mood(i, people.mood_of(i) + MoodScript.STEP)


## Each minute of the evening the crowd stresses those waiting for a car at the lobby.
func _crowd_stress(clock: ClockScript, people: PeopleScript) -> void:
	if _minute < CALL_AT or _minute >= STRESS_TO or clock.minutes_over_last(1) == 0:
		return  # outside the crowd's hours, or no new sim minute this tick (read from the clock, so a load cannot repeat one)
	var amount := HOST_QUEUE_STRESS if _level == LEVEL_HOST else QUEUE_STRESS
	for id in _rooms.queued_on_floor(LOBBY_FLOOR):  # a finite list
		var i := people.index_of(id)
		if i != -1:
			people.add_stress(i, amount)


# ---- save ----

func state_ints() -> Array[int]:
	return [_phase, _event, _level, _armed, _why, _shows, _wait, _postponed, _shown, _extras, _deck] as Array[int]


## What the state hash takes: nothing while no day has been held, announced or skipped.
func hash_ints() -> Array[int]:
	if _phase == IDLE and _armed == 0 and _why == WHY_NONE and _shows == 0 and _postponed == 0 and _deck == 0:
		return [] as Array[int]
	return state_ints()


static func valid_ints(ints: Array) -> bool:
	if ints.size() != INTS:
		return false
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	return ints[0] >= IDLE and ints[0] <= ACTIVE and ints[1] >= 0 and ints[2] >= LEVEL_NONE and ints[2] <= LEVEL_HOST and (ints[3] == 0 or ints[3] == 1) and ints[4] >= WHY_NONE and ints[4] <= WHY_POPULATION and ints[5] >= 0 and ints[6] >= WAIT_NONE and ints[6] <= WAIT_MOVED and (ints[7] == 0 or ints[7] == 1) and (ints[8] == 0 or ints[8] == 1) and ints[9] >= 0 and (ints[10] == 0 or ints[10] == 1)


func load_ints(ints: Array) -> void:
	_crowd_counted = false
	_phase = ints[0]
	_event = ints[1]
	_level = ints[2]
	_armed = ints[3]
	_why = ints[4]
	_shows = ints[5]
	_wait = ints[6]
	_postponed = ints[7]
	_shown = ints[8]
	_extras = ints[9]
	_deck = ints[10]
