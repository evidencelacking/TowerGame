class_name Cogen
extends RefCounted
## The basement co-generation plant (#675, our own design; every number an UNVERIFIED tunable, the saving, cap and price by
## the owner 2026-12-18). Integer only; its own seeded stream for the outage roll.
##
## One plant per tower, in a basement (rooms.gd refuses a second, and refuses a floor that holds the metro or a
## recycling centre). At each quarter start, after the running costs are charged, a plant that stands and is not burned
## out saves SAVING_PERCENT of the tower's other running costs, but at most CAP dollars. The plant's own upkeep (and its
## summer extra, if it ever has one) is not counted as something it can save on. The saving is booked as a Ledger.SAVING
## line (ref: the plant's room id), shown in the finance report as "Running-cost savings".
## Its noise on the floors above is in noise.gd (REACH_ABOVE); the extra fire chance above it is in fire.gd (FIRE_WEIGHT).
##
## Maintenance: at each day start the plant is visited when a working service shaft stops at its floor (the staff ride
## service shafts only), which clears the missed days; otherwise a day is missed. From MISSED_LIMIT missed days in a row
## each day counts half. Outage: a day start rolls 1 in OUTAGE_ONE_IN (a stream drawn every day whatever else is true)
## for a power outage once the tower has MIN_STARS stars, a plant stands, no outage runs and a quarter has passed since
## the last. The card (Events kind 109, manual, paced): wait (the default; the plant is down for OUTAGE_DAYS days, each a full lost day) or pay REPAIR_COST for a fast repair (nothing is lost). Each lost day (2 half-days), and each half-day
## from missed maintenance, takes its share from that quarter's saving (the quarter is DAYS_PER_QUARTER days).
##
## Saved: the stream, the missed days, the open card's id, the tick + 1 the outage ends (0 for none), the tick + 1 of the
## last outage (0 for none) and the quarter's lost half-days.

const EventsScript := preload("res://scripts/sim/events.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const Rng := preload("res://scripts/sim/sim_rng.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const RunningCostsScript := preload("res://scripts/sim/running_costs.gd")

const KIND := "cogen_plant"
const SAVING_PERCENT := 25  ## Share of the other running costs saved a quarter (owner 2026-12-17).
const CAP := 120000  ## Most the plant saves in a quarter (owner 2026-12-17: stays as a first value).
const SEED_SALT := 0x434F4745  ## "COGE".
const EVENT_KIND := 109  ## The outage card's kind id (fire 101 up to the Fourth of July 108).
const MIN_STARS := 3
const OUTAGE_ONE_IN := 20  ## A day rolls 1 in this for an outage: about once a quarter of 5 days at most, held back by the cooldown.
const COOLDOWN_TICKS := ClockScript.DAYS_PER_QUARTER * EventsScript.DAY_TICKS  ## At least a quarter between outages.
const NOTICE_TICKS := 200  ## About 80 game minutes to answer; then the default (wait) applies.
const REPAIR_COST := 30000  ## Between a typical and the largest loss of waiting (gameplay-expert: the draft's $50,000 beat the most a one-day wait could lose, so it was never worth paying).
const OUTAGE_DAYS := 3  ## Days the plant is down when the owner waits (the draft said one; see REPAIR_COST).
const MISSED_LIMIT := 2  ## Missed maintenance days in a row after which the plant saves half.
const CHOICE_WAIT := 0
const CHOICE_REPAIR := 1
const SERVICE_KIND := "service_shaft"
const FIRE_REACH := 3  ## Floors above the plant where a fire is likelier (the noise reach).
const DEFAULT_STREAM := 0x2545F4914F6CDD1D  ## Where a migrated old save starts its stream (save_migration.gd, v81 to v82).

var one_in: int = OUTAGE_ONE_IN  ## A day's odds of an outage (a test sets 1 to force one).
var cost_pct: int = 100  ## Difficulty (#380): percent of the repair price. Set by Tower, not saved.
var missed_days: int = 0  ## Days in a row with no maintenance visit.
var saving_estimate: Callable = Callable()  ## Set by Tower, not saved: what this quarter's whole saving would be now (the card's live figure).
var _rooms: RoomsScript
var _rng := Rng.new()
var _event: int = 0
var _down_until: int = 0  ## Tick + 1 the outage ends, 0 for none.
var _last_outage: int = 0  ## Tick + 1 of the last outage, 0 for none.
var _lost_half: int = 0  ## Half-days of this quarter's saving lost (an outage day is 2, a day of missed maintenance 1).


func _init(rooms: RoomsScript = null) -> void:
	_rooms = rooms


func reseed(tower_seed: int) -> void:
	_rng.reseed(tower_seed ^ SEED_SALT)


## The save's ints for a tower with no outage and no missed day, the stream at DEFAULT_STREAM (the migration step).
static func rest_ints() -> Array[int]:
	return [DEFAULT_STREAM, 0, 0, 0, 0, 0] as Array[int]


## True while an outage has the plant down.
func is_down() -> bool:
	return _down_until != 0


## The fast repair's price now (difficulty, #380).
func repair_cost() -> int:
	return REPAIR_COST * cost_pct / 100


## True when the plant gets its daily visit: a working service shaft stops at its floor.
func is_serviced(grid: GridScript) -> bool:
	var id := plant_id(_rooms)
	if id == 0:
		return false
	var floor_number: int = _rooms.floors_of(grid, id)[0]
	for shaft: int in _rooms.shaft_ids():
		if _rooms.kind_of(shaft) == SERVICE_KIND and not _rooms.is_charred(shaft) and _rooms.stops_of(shaft).has(floor_number):
			return true
	return false


## True when a room on this floor is within a fire's extra reach above a plant on plant_floor.
static func in_fire_reach(plant_floor: int, floor_number: int) -> bool:
	if floor_number <= plant_floor:
		return false
	var apart := floor_number - plant_floor
	if (floor_number > 0) != (plant_floor > 0):
		apart -= 1  # no floor 0: across the ground the floors are one apart
	return apart <= FIRE_REACH


## What waiting out an outage costs, about, in dollars: the days' share of this quarter's saving. -1 when not known.
func waiting_cost() -> int:
	if not saving_estimate.is_valid():
		return -1
	return int(saving_estimate.call()) * (2 * OUTAGE_DAYS) / (2 * ClockScript.DAYS_PER_QUARTER)


## The card's live text (a "dynamic" kind key): the same words with what waiting costs now.
func _live() -> Dictionary:
	var cost := waiting_cost()
	if cost < 0:
		return {}
	return {"text": "The co-generation plant has tripped out. Left alone it is down for three days; waiting costs about %s of this quarter's saving. A fast repair (%s) brings it back at once and loses nothing." % [Difficulty.money(cost), Difficulty.money(repair_cost())]}


## The outage card's kind. Manual: Events never rolls it.
func kind() -> Dictionary:
	return {"id": EVENT_KIND, "class": EventsScript.ORDINARY, "manual": true, "paced": true, "choices": 2, "timeout": NOTICE_TICKS, "floor": 0,
		"default": CHOICE_WAIT, "costs": [0, repair_cost()], "dynamic": Callable(self, "_live"), "title": "Power plant outage",
		"text": "The co-generation plant has tripped out. Left alone it is down for three days and their share (3 fifths) of the quarter's saving is lost. A fast repair (%s) brings it back at once and loses nothing." % Difficulty.money(repair_cost()),
		"labels": ["Wait three days", "Fast repair (%s)" % Difficulty.money(repair_cost())],
		"ignored": "The plant is down for three days and loses their saving."}


## Days in a row (up to the limit) the plant has gone without its visit, and whether today's visit happened, for the room panel.
func service_text(grid: GridScript) -> String:
	if plant_id(_rooms) == 0:
		return ""
	if is_serviced(grid):
		return "Serviced today"
	if missed_days > 0:
		return "Missed %d day%s of maintenance" % [missed_days, "" if missed_days == 1 else "s"]
	return "No service shaft stops here: maintenance will be missed"


## Called once a tick after the clock, and after the quarter's settle (so a quarter's first day counts for the new quarter).
func tick(clock: ClockScript, stars: int, grid: GridScript, events: EventsScript, messages: MessagesScript, at_tick: int) -> void:
	var id := plant_id(_rooms)
	if _down_until != 0 and (at_tick + 1 >= _down_until or id == 0):
		_down_until = 0
	if _event != 0 and events.event_of(_event).is_empty():
		_read_answer(events, at_tick)
	if _event != 0 and id == 0:
		events.withdraw(_event)
		_event = 0
	if not clock.day_started:
		return
	var rolled := _rng.next_below(maxi(1, one_in))  # drawn every day, whatever else is true
	if id == 0 or _rooms.is_charred(id):
		missed_days = 0
		return
	if is_serviced(grid):
		missed_days = 0
	else:
		missed_days += 1
		if missed_days == MISSED_LIMIT:
			messages.add(at_tick, MessagesScript.COGEN_UNSERVICED, _rooms.floors_of(grid, id)[0])
	if missed_days >= MISSED_LIMIT:
		_lost_half += 1
	if rolled == 0 and stars >= MIN_STARS and _down_until == 0 and _event == 0 and (_last_outage == 0 or at_tick - (_last_outage - 1) >= COOLDOWN_TICKS):
		var card := events.open(EVENT_KIND, _rooms.floors_of(grid, id)[0], at_tick)
		if card != 0:
			_event = card
			_down_until = at_tick + 1 + OUTAGE_DAYS * EventsScript.DAY_TICKS
			_last_outage = at_tick + 1
			messages.add(at_tick, MessagesScript.COGEN_OUTAGE, _rooms.floors_of(grid, id)[0])


## The player's answer (or the timeout's default) once the card has left the open list: a fast repair ends the outage now,
## anything else loses the day.
func _read_answer(events: EventsScript, at_tick: int) -> void:
	var choice := CHOICE_WAIT
	for entry in events.resolved():  # a finite log
		if entry[0] == _event:
			choice = entry[2]
	_event = 0
	if choice == CHOICE_REPAIR:
		_down_until = 0
	else:
		_lost_half += 2 * OUTAGE_DAYS


func state_ints() -> Array[int]:
	return [_rng.state, missed_days, _event, _down_until, _last_outage, _lost_half] as Array[int]


## What the state hash takes: nothing while the plant has never had a missed day, an outage or a lost half-day.
func hash_ints() -> Array[int]:
	if missed_days == 0 and _event == 0 and _down_until == 0 and _last_outage == 0 and _lost_half == 0:
		return [] as Array[int]
	return state_ints().slice(1)


static func valid_ints(ints: Array) -> bool:
	if ints.size() != 6:
		return false
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	return ints[1] >= 0 and ints[2] >= 0 and ints[3] >= 0 and ints[4] >= 0 and ints[5] >= 0


func load_ints(ints: Array) -> void:
	_rng.state = ints[0]
	missed_days = ints[1]
	_event = ints[2]
	_down_until = ints[3]
	_last_outage = ints[4]
	_lost_half = ints[5]


## The id of the tower's plant, or 0 when there is none.
static func plant_id(rooms: RoomsScript) -> int:
	var ids := rooms.ids_of_kind(KIND)  # cached per layout revision (#720); ascending, so the first is the lowest
	return ids[0] if not ids.is_empty() else 0


## What a quarter's saving is, given the quarter's total running costs (the plant's own upkeep included): a quarter of
## the rest, capped. Zero for a total at or below the plant's own upkeep.
static func saving_for(running_total: int, quarter: int) -> int:
	var others: int = running_total - RunningCostsScript.upkeep_of(KIND, quarter)
	return mini(maxi(others, 0) * SAVING_PERCENT / 100, CAP)


## Credits the quarter's saving, less the share lost to outages and missed maintenance, then starts a new count.
## running_total is what RunningCosts.charge just returned. Returns the dollars credited.
func settle(ledger: LedgerScript, at_tick: int, quarter: int, running_total: int) -> int:
	var lost := mini(_lost_half, 2 * ClockScript.DAYS_PER_QUARTER)
	_lost_half = 0
	var id := plant_id(_rooms)
	if id == 0 or _rooms.is_charred(id):
		return 0
	var amount := saving_for(running_total, quarter) * (2 * ClockScript.DAYS_PER_QUARTER - lost) / (2 * ClockScript.DAYS_PER_QUARTER)
	if amount > 0:
		ledger.saving(at_tick, amount, id)
	return amount
