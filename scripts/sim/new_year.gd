class_name NewYear
extends RefCounted
## New Year's Eve (#541): our own event, no original equivalent. Integers only, no random numbers and no stream: the whole
## event is a function of the clock and the tower, so it needs no card and no draw.
##
## When: the last day of the year (quarter 4, WE; the day runs 05:00 to 05:00, so midnight is inside it). At 05:00 the tower
## is checked against the requirements in order: MIN_STARS stars, MIN_ROOMS hotel rooms (any mix, standing and not cut off), and
## a restaurant, fine dining room or bar that a route reaches. The first one missing logs "No New Year's crowd: the city wants
## ..." and there is no event; with all three the day is ACTIVE and the log says the hotel is full tonight. An observation deck
## or roof deck that is open and reached is the bonus: the midnight volley is hosted from the roof (the bigger one) and the
## party crowd is DECK_PERCENT bigger.
##
## The influx: tonight every clean vacant hotel room is booked (Hotel asks book_percent: 100, not the usual 70) and every stay
## pays PREMIUM_PERCENT more at check-out (Hotel asks priced; the extra is kept in takings). Guests asking for rooms are the
## usual night's regulars (REGULAR_PERCENT of the hotel rooms, rounded down: the same 70 as Hotel.BOOK_PERCENT) plus the party
## guests from outside, rooms x PARTY_PERCENT / 100 rounded up (a deck adds DECK_PERCENT of those, rounded down). At 18:00 the
## bookable rooms are counted: guests beyond them are TURNED AWAY (kept, and logged with the demand), and at the day's end the
## count is asking minus the stays that checked in. A "guest" here is one booking, one room. A healthy tower turns away about a
## fifth of its rooms; losing more than that to dirty, wet, cut-off or infested rooms costs the grade.
##
## Next morning (WD1, quarter 1) the night's stays all check out at 07:00 (Hotel asks checkout_minute), so every room used is
## dirty at once and housekeeping has a rush; a room not cleaned by evening stays unbookable (the existing rule). More than
## PENALTY_PERCENT of the rooms turned away is a one-step grade penalty (PENALTY_STRESS, one grade band) on every hotel room for
## that day, with its own complaint reason. A summary is logged once the check-outs are done. UNVERIFIED tunables throughout.
##
## Food and bars: from 21:00 to 01:00 outside visitors to food and bar rooms are FOOD_PERCENT higher (Commerce reads boost_percent,
## before the rain's cut, multiplicatively like the festival's). The party loads the lobby: each minute of the party everyone
## waiting in a hall queue on floor 1 gains QUEUE_STRESS. At midnight the volley count rises by one: the view plays the fireworks
## when it sees the count change.
##
## Saved (INTS): phase, the night index, guests asking, stays hosted, guests turned away, extra takings, the penalty flag,
## whether midnight has come, the volleys held (never reset), the roof flag, whether the summary was logged, whether the
## rooms were counted at 18:00, the hotel rooms standing at 05:00 and why a skipped night was skipped.

const ClockScript := preload("res://scripts/sim/clock.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")
const OutdoorsScript := preload("res://scripts/sim/outdoors.gd")

const MIN_STARS := 3
const MIN_ROOMS := 10
const FOOD_ROOMS: Array[String] = ["restaurant", "fine_dining", "bar"]  ## One of these, reached by a route, is the third requirement.
const DECK_ROOMS: Array[String] = ["observation_deck", "roof_deck"]  ## The optional bonus.
const BOOST_KINDS: Array[String] = ["fast_food", "restaurant", "cafe", "pizza", "sushi", "fine_dining", "bar"]  ## Food and bar rooms.
const REGULAR_PERCENT := 70  ## Of the hotel rooms, rounded down: the regulars of an ordinary night.
const PARTY_PERCENT := 50  ## Party guests from outside, of the hotel rooms, rounded up.
const DECK_PERCENT := 10  ## More party guests when the roof hosts the volley, rounded down.
const PREMIUM_PERCENT := 50  ## Added to the nightly price.
const FOOD_PERCENT := 40  ## Outside visitors to food and bar rooms, 21:00 to 01:00.
const SUPPER := 1290  ## 21:30: a late supper wave on the party's night, for the food kinds whose own waves end by 21:00 (Commerce runs it).
const SUPPER_WINDOW := 120
const SUPPER_KINDS: Array[String] = ["fast_food", "restaurant", "cafe", "pizza", "sushi", "fine_dining"]  ## Bars have their own 21:00 wave.
const CROWD_FLOOR := 4  ## Outside visitors per wave at least, for a kind with none after dark: the party's crowd (unverified).
const FOOD_FROM := 1260  ## 21:00.
const FOOD_TO := 60  ## 01:00, the next morning's clock.
const MIDNIGHT_BEFORE := 300  ## Minutes of the day under this are after midnight on the party's day (the day starts at 05:00).
const CHECKOUT_MINUTE := 420  ## 07:00: every stay of the night leaves at once.
const PENALTY_PERCENT := 25  ## Turned away above this share of the hotel rooms costs the grade a step.
const PENALTY_STRESS := 50  ## One grade band (Grades.A_OVER - B_FROM).
const QUEUE_STRESS := 1  ## Per minute of the party, for each person queued at floor 1 (unverified).
const LOBBY_FLOOR := 1
const SUMMARY_MINUTE := 600  ## 10:00: the last check-out is done.

const IDLE := 0
const ACTIVE := 1  ## From 05:00 on New Year's Eve to 05:00 on New Year's Day.
const AFTER := 2  ## New Year's Day: check-outs, cleaning, the penalty.

const WHY_NONE := 0  ## The night was held, or it is not a New Year's Eve.
const WHY_STARS := 1
const WHY_ROOMS := 2
const WHY_FOOD := 3

const INTS := 14
const FLAG_AT: Array[int] = [6, 7, 9, 10, 11]  ## Positions in the saved ints that are 0 or 1.

var _rooms: RoomsScript
var _phase: int = IDLE
var _night: int = -1
var _asking: int = 0
var _hosted: int = 0
var _turned: int = 0
var _takings: int = 0
var _penalty: int = 0
var _fired: int = 0
var _volleys: int = 0
var _roof: int = 0
var _summarised: int = 0
var _counted: int = 0
var _hotel_rooms: int = 0
var _why: int = WHY_NONE
var _dirty_left: int = 0  ## Derived, not saved: hotel rooms still dirty on New Year's Day.
var _minute: int = 0  ## Derived: the clock's minute at the last tick.


func _init(rooms: RoomsScript) -> void:
	_rooms = rooms


## The save's ints at rest (the migration step).
static func rest_ints() -> Array[int]:
	var ints: Array[int] = []
	ints.resize(INTS)
	ints.fill(0)
	ints[1] = -1
	return ints


# ---- reads ----

func is_active() -> bool:
	return _phase == ACTIVE


func is_after() -> bool:
	return _phase == AFTER


func phase() -> int:
	return _phase


## True when `night` (Hotel.night_of) is the party's night, held or just over.
func is_party_night(night: int) -> bool:
	return _phase != IDLE and night == _night


## Percent chance a clean vacant room is booked tonight: 100 on the party's night, else the usual.
func book_percent(night: int) -> int:
	return 100 if _phase == ACTIVE and night == _night else HotelScript.BOOK_PERCENT


## The minute of day a stay of the party's night leaves, or the drawn one.
func checkout_minute(checkin_night: int, drawn: int) -> int:
	return CHECKOUT_MINUTE if checkin_night == _night and _phase != IDLE else drawn


## The nightly price of a stay that began on `checkin_night`, with the party's premium on it.
func priced(checkin_night: int, price: int) -> int:
	if checkin_night != _night or _phase == IDLE:
		return price
	return price + price * PREMIUM_PERCENT / 100


## A paid stay of the party's night: the premium is kept as takings.
func add_takings(extra: int) -> void:
	_takings += extra


## A booked room's guests checked in on the party's night.
func on_check_in() -> void:
	if _phase == ACTIVE:
		_hosted += 1


## Percent added to a food or bar room's outside visitors at `minute`: 0 outside the party.
func boost_percent(kind: String, minute: int) -> int:
	if _phase != ACTIVE or not BOOST_KINDS.has(kind):
		return 0
	return FOOD_PERCENT if in_party(minute) else 0


## The outside visitors a party wave starts from: the evening's, or CROWD_FLOOR when that is smaller (the night itself brings none).
func party_visitors(evening: int) -> int:
	return maxi(evening, CROWD_FLOOR)


## Count after the boost, in integers, rounded half up.
static func boost(count: int, percent: int) -> int:
	return (count * (100 + percent) + 50) / 100


## True from 21:00 to 01:00.
static func in_party(minute: int) -> bool:
	return minute >= FOOD_FROM or minute < FOOD_TO


func guests_asking() -> int:
	return _asking


func hosted() -> int:
	return _hosted


func turned_away() -> int:
	return _turned


func takings() -> int:
	return _takings


func volleys() -> int:
	return _volleys


## True when a deck hosts the volley from the roof (the bigger one).
func roof() -> bool:
	return _roof == 1


## True while the party's turned-away guests cost the hotel rooms a grade step (New Year's Day).
func penalty_active() -> bool:
	return _phase == AFTER and _penalty == 1


## The reason the last New Year's Eve was skipped (WHY_*), WHY_NONE otherwise.
func why_skipped() -> int:
	return _why


## True while guests asked for more rooms than were bookable, on the party's day (the NYE_ROOMS demand).
func rooms_short() -> bool:
	return _phase == ACTIVE and _turned > 0


## True on a skipped New Year's Eve whose only missing piece was food (the NYE_FOOD demand), and while a held one has lost it.
func food_wanted() -> bool:
	if _phase == ACTIVE:
		return not has_food()
	return _why == WHY_FOOD


## Streamers on the lobby floor: from midnight until housekeeping has cleared the hotel on New Year's Day.
func streamers() -> bool:
	if _fired == 0:
		return false
	if _phase == ACTIVE:
		return true
	return _phase == AFTER and (_minute < SUMMARY_MINUTE or _dirty_left > 0)


## Party guests from outside for `rooms` hotel rooms, rounded up, plus the deck's share.
static func party_guests(rooms: int, deck: bool) -> int:
	var party := (rooms * PARTY_PERCENT + 99) / 100
	return party + party * DECK_PERCENT / 100 if deck else party


## Guests asking for rooms: the regulars (rounded down) and the party.
static func asking_for(rooms: int, deck: bool) -> int:
	return rooms * REGULAR_PERCENT / 100 + party_guests(rooms, deck)


# ---- requirements ----

## Hotel rooms that stand: not burned out and not cut off from the lobby.
func hotel_rooms() -> int:
	var n := 0
	for id in _rooms.room_ids():  # a finite list
		if HotelScript.is_hotel_kind(_rooms.kind_of(id)) and not _rooms.is_charred(id) and not _rooms.is_cut_off(id):
			n += 1
	return n


## True when a restaurant, fine dining room or bar stands and a route reaches it.
func has_food() -> bool:
	for id in _rooms.room_ids():  # a finite list
		if FOOD_ROOMS.has(_rooms.kind_of(id)) and not _rooms.is_charred(id) and not _rooms.is_cut_off(id):
			return true
	return false


## True when an observation deck or roof deck stands, is reached, is not burned and is open to the sky (not built over).
func has_deck(grid: GridScript) -> bool:
	for id in _rooms.room_ids():  # a finite list
		if not DECK_ROOMS.has(_rooms.kind_of(id)) or _rooms.is_charred(id) or _rooms.is_cut_off(id):
			continue
		if _rooms.kind_of(id) == "observation_deck":
			if not _rooms.is_closed_up(grid, id):
				return true
		elif not grid.has_occupant(id) or not OutdoorsScript.covered(grid, grid.run_of(id)):
			return true  # a roof deck counts unless a room is built over it: the winter shut (Q4) is for the day, a volley is for a night
	return false


## [WHY_NONE, 0] when every requirement holds, else the first one missing and the number it wants.
func missing(stars: int) -> Array[int]:
	if stars < MIN_STARS:
		return [WHY_STARS, MIN_STARS] as Array[int]
	if hotel_rooms() < MIN_ROOMS:
		return [WHY_ROOMS, MIN_ROOMS] as Array[int]
	if not has_food():
		return [WHY_FOOD, 0] as Array[int]
	return [WHY_NONE, 0] as Array[int]


# ---- the day ----

## Called once a tick after the clock. `slow` is true on the ticks the tower looks at its rooms.
func tick(clock: ClockScript, stars: int, floors: FloorsScript, grid: GridScript, hotel: HotelScript, people: PeopleScript, messages: MessagesScript, at_tick: int, slow: bool) -> void:
	_minute = clock.minute_of_day()
	if clock.day_started:
		_day_start(clock, stars, grid, messages, at_tick)
	if _phase == ACTIVE:
		_active(clock, floors, hotel, people, messages, at_tick)
	elif _phase == AFTER:
		if slow:
			_dirty_left = _dirty_hotel_rooms(hotel)
		if _summarised == 0 and _minute >= SUMMARY_MINUTE:
			_summarised = 1
			messages.add(at_tick, MessagesScript.NYE_SUMMARY, _hosted, _turned)
			messages.add(at_tick, MessagesScript.NYE_TAKINGS, _takings)


func _day_start(clock: ClockScript, stars: int, grid: GridScript, messages: MessagesScript, at_tick: int) -> void:
	_why = WHY_NONE
	if _phase == ACTIVE:
		_phase = AFTER
		_turned = maxi(_turned, maxi(_asking - _hosted, 0))
		_penalty = 1 if _turned * 100 > _hotel_rooms * PENALTY_PERCENT else 0
		_summarised = 0
		_dirty_left = 0
	elif _phase == AFTER:
		_phase = IDLE
		_penalty = 0
		_dirty_left = 0
	if clock.quarter() != ClockScript.QUARTERS_PER_YEAR or clock.day_of_week() != ClockScript.WE or _phase != IDLE:
		return
	var gap := missing(stars)
	if gap[0] != WHY_NONE:
		_why = gap[0]
		messages.add(at_tick, MessagesScript.NYE_SKIPPED, gap[0], gap[1])
		return
	_phase = ACTIVE
	_night = HotelScript.night_of(clock)
	_hotel_rooms = hotel_rooms()
	_roof = 1 if has_deck(grid) else 0
	_asking = asking_for(_hotel_rooms, _roof == 1)
	_hosted = 0
	_turned = 0
	_takings = 0
	_penalty = 0
	_fired = 0
	_counted = 0
	_summarised = 0
	messages.add(at_tick, MessagesScript.NYE_BOOKED, _hotel_rooms, _roof)


func _active(clock: ClockScript, floors: FloorsScript, hotel: HotelScript, people: PeopleScript, messages: MessagesScript, at_tick: int) -> void:
	if _counted == 0 and _minute >= HotelScript.CHECK_IN_FROM and _minute < HotelScript.CHECK_IN_TO:
		_counted = 1
		_turned = maxi(_asking - hotel.bookable_count(floors), 0)
		if _turned > 0:
			messages.add(at_tick, MessagesScript.NYE_TURNED, _turned)
	if in_party(_minute):
		_crowd_stress(clock, people)
	if _fired == 0 and _minute < MIDNIGHT_BEFORE:
		_fired = 1
		_volleys += 1
		messages.add(at_tick, MessagesScript.NYE_MIDNIGHT, _roof)


## Each minute of the party the crowd stresses those waiting for a car at the lobby.
func _crowd_stress(clock: ClockScript, people: PeopleScript) -> void:
	if clock.minutes_over_last(1) == 0:
		return  # no new sim minute this tick (read from the clock, so a load cannot repeat one)
	for id in _rooms.queued_on_floor(LOBBY_FLOOR):  # a finite list
		var i := people.index_of(id)
		if i != -1:
			people.add_stress(i, QUEUE_STRESS)


func _dirty_hotel_rooms(hotel: HotelScript) -> int:
	var n := 0
	for id in _rooms.room_ids():  # a finite list
		if hotel.is_hotel(id) and hotel.is_dirty(id):
			n += 1
	return n


# ---- save ----

func state_ints() -> Array[int]:
	return [_phase, _night, _asking, _hosted, _turned, _takings, _penalty, _fired, _volleys, _roof, _summarised, _counted, _hotel_rooms, _why] as Array[int]


## What the state hash takes: nothing while no New Year's Eve has been held or skipped.
func hash_ints() -> Array[int]:
	if _phase == IDLE and _volleys == 0 and _why == WHY_NONE and _night < 0:
		return [] as Array[int]
	return state_ints()


static func valid_ints(ints: Array) -> bool:
	if ints.size() != INTS:
		return false
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	for at in FLAG_AT:
		if ints[at] != 0 and ints[at] != 1:
			return false
	return ints[0] >= IDLE and ints[0] <= AFTER and ints[1] >= -1 and ints[2] >= 0 and ints[3] >= 0 and ints[4] >= 0 and ints[5] >= 0 and ints[8] >= 0 and ints[12] >= 0 and ints[13] >= WHY_NONE and ints[13] <= WHY_FOOD


func load_ints(ints: Array) -> void:
	_phase = ints[0]
	_night = ints[1]
	_asking = ints[2]
	_hosted = ints[3]
	_turned = ints[4]
	_takings = ints[5]
	_penalty = ints[6]
	_fired = ints[7]
	_volleys = ints[8]
	_roof = ints[9]
	_summarised = ints[10]
	_counted = ints[11]
	_hotel_rooms = ints[12]
	_why = ints[13]
	_dirty_left = 0
