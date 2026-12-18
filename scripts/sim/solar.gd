class_name Solar
extends RefCounted
## The solar roof (#609, our own design; every number an UNVERIFIED tunable). Integers only, no random draw.
##
## A solar roof stands on an open roof (Outdoors: nothing built over any unit of it) and competes for that space with the
## roof deck, garden and pool deck. At each quarter start, after the running costs are charged, every roof that stands, is
## not burned out or cut off, and is still uncovered saves SAVING_PER_UNIT dollars a unit of width:
##   - in the winter quarter (Q4, as the upkeep's summer extra reads the quarter that begins) it saves half;
##   - the rain share of the quarter just ended gives none: the saving is scaled by the dry periods over all periods;
##   - all the roofs together save at most CAP_PERCENT of that quarter's total running costs.
## The saving is booked as its own ledger kind (Ledger.SAVING, "Running-cost savings" in the finance report, shared with the basement plant, cogen.gd).
##
## Saved: the periods counted this quarter and how many of them were rainy (so the rain share survives a load).

const ClockScript := preload("res://scripts/sim/clock.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const OutdoorsScript := preload("res://scripts/sim/outdoors.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const KIND := "solar_roof"
const SAVING_PER_UNIT := 120  ## Dollars a unit of width, each quarter, in a dry non-winter quarter.
const WINTER_QUARTER := 4  ## Clock.quarter() of the winter quarter.
const WINTER_PERCENT := 50  ## Share of the saving left in winter.
const CAP_PERCENT := 50  ## All the roofs together save at most this share of the quarter's running costs.

var rainy_periods: int = 0  ## Periods of this quarter so far that were rainy.
var periods: int = 0  ## Periods of this quarter so far.


## Run once per tick after the weather: counts each period as it starts (the tick a quarter starts is counted by the
## new quarter, so settle() must run first).
func tick(clock: ClockScript, raining: bool) -> void:
	if clock.ticks_in_period() != 0:
		return
	periods += 1
	if raining:
		rainy_periods += 1


## What one roof would save this quarter, before the cap: 0 when burned out, cut off or covered.
static func saving_of(rooms: RoomsScript, grid: GridScript, id: int, quarter: int, dry_periods: int, all_periods: int) -> int:
	if rooms.is_charred(id) or rooms.is_cut_off(id) or not grid.has_occupant(id) or OutdoorsScript.covered(grid, grid.run_of(id)):
		return 0
	var amount: int = int(CatalogueScript.field(KIND, "width")) * SAVING_PER_UNIT
	if quarter == WINTER_QUARTER:
		amount = amount * WINTER_PERCENT / 100
	if all_periods > 0:
		amount = amount * dry_periods / all_periods
	return amount


## Credits the quarter's savings, one line per roof (ref: room id), then starts a new rain count. running_total is the
## quarter's total running costs: the roofs together are cut back to CAP_PERCENT of it. Returns the dollars credited.
func settle(rooms: RoomsScript, grid: GridScript, ledger: LedgerScript, at_tick: int, quarter: int, running_total: int) -> int:
	var cap: int = running_total * CAP_PERCENT / 100
	var left: int = cap
	var total := 0
	for id in rooms.room_ids():
		if rooms.kind_of(id) != KIND:
			continue
		var amount: int = mini(saving_of(rooms, grid, id, quarter, periods - rainy_periods, periods), left)
		if amount > 0:
			ledger.saving(at_tick, amount, id)
			total += amount
			left -= amount
	rainy_periods = 0
	periods = 0
	return total


func has_roof(rooms: RoomsScript) -> bool:
	for id in rooms.room_ids():
		if rooms.kind_of(id) == KIND:
			return true
	return false


static func rest_ints() -> Array[int]:
	return [0, 0] as Array[int]


func state_ints() -> Array[int]:
	return [rainy_periods, periods] as Array[int]


## What the state hash takes: nothing while no solar roof stands, so a tower without one hashes as before.
func hash_ints(rooms: RoomsScript) -> Array[int]:
	return state_ints() if has_roof(rooms) else ([] as Array[int])


static func valid_ints(ints: Array) -> bool:
	if ints.size() != 2 or typeof(ints[0]) != TYPE_INT or typeof(ints[1]) != TYPE_INT:
		return false
	return ints[0] >= 0 and ints[0] <= ints[1] and ints[1] <= ClockScript.PERIODS * ClockScript.DAYS_PER_QUARTER


func load_ints(ints: Array) -> void:
	rainy_periods = ints[0]
	periods = ints[1]
