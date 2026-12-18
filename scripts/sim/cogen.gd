class_name Cogen
extends RefCounted
## The basement co-generation plant (#675, our own design; every number an UNVERIFIED tunable, the saving and cap by
## the owner 2026-12-18). Stateless and integer only: nothing is saved and no random number is drawn.
##
## One plant per tower, in a basement (rooms.gd refuses a second, and refuses a floor that holds the metro or a
## recycling centre). At each quarter start, after the running costs are charged, a plant that stands and is not burned
## out saves SAVING_PERCENT of the tower's other running costs, but at most CAP dollars. The plant's own upkeep (and its
## summer extra, if it ever has one) is not counted as something it can save on. The saving is booked as a Ledger.SAVING
## line (ref: the plant's room id), shown in the finance report as "Running-cost savings".
## Its noise on the floors above is in noise.gd (REACH_ABOVE).
## Not built yet (the issue stays open): the fire chance above it, the daily maintenance visit, the outage card.

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const RunningCostsScript := preload("res://scripts/sim/running_costs.gd")

const KIND := "cogen_plant"
const SAVING_PERCENT := 25  ## Share of the other running costs saved a quarter (owner 2026-12-17).
const CAP := 120000  ## Most the plant saves in a quarter (owner 2026-12-17: stays as a first value).


## The id of the tower's plant, or 0 when there is none.
static func plant_id(rooms: RoomsScript) -> int:
	for id in rooms.room_ids():
		if rooms.kind_of(id) == KIND:
			return id
	return 0


## What a quarter's saving is, given the quarter's total running costs (the plant's own upkeep included): a quarter of
## the rest, capped. Zero for a total at or below the plant's own upkeep.
static func saving_for(running_total: int, quarter: int) -> int:
	var others: int = running_total - RunningCostsScript.upkeep_of(KIND, quarter)
	return mini(maxi(others, 0) * SAVING_PERCENT / 100, CAP)


## Credits the quarter's saving. running_total is what RunningCosts.charge just returned. Returns the dollars credited.
static func settle(rooms: RoomsScript, ledger: LedgerScript, at_tick: int, quarter: int, running_total: int) -> int:
	var id := plant_id(rooms)
	if id == 0 or rooms.is_charred(id):
		return 0
	var amount := saving_for(running_total, quarter)
	if amount > 0:
		ledger.saving(at_tick, amount, id)
	return amount
