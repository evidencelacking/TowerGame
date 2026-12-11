class_name DataCentre
extends RefCounted
## The data centre's quarterly contract (#607, our own design, every number a tunable). Stateless and integer only:
## nothing is saved, and it draws no random numbers.
##
## At each quarter start, every data centre that is standing, not burned out and not cut off from the lobby earns
## CONTRACT dollars through the ledger (its own CONTRACT line kind, shown in the finance report as "Data centre
## contracts"). A centre whose needs fail (no service elevator within 3 floors, Rooms.service_degraded) is degraded
## and pays DEGRADED_PERCENT of the contract. Its upkeep, and the summer cooling on top of it, is catalogue data
## (RunningCosts). Its tower-wide synergy (+1% office rent and co-working sales per centre, at most +3%) is in
## synergy.gd and its noise in noise.gd.

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")

const KIND := "data_centre"
const CONTRACT := 70000  ## Dollars a quarter for a centre with its service elevator.
const DEGRADED_PERCENT := 50  ## Share of the contract paid while the service elevator is out of reach.


## What one centre would pay this quarter: 0 when burned out or cut off, half when degraded, else the full contract.
static func contract_of(rooms: RoomsScript, grid: GridScript, id: int) -> int:
	if rooms.is_charred(id) or rooms.is_cut_off(id):
		return 0
	if rooms.service_degraded(grid, id):
		return CONTRACT * DEGRADED_PERCENT / 100
	return CONTRACT


## Credits the quarter's contracts, one line per centre (ref: room id). Returns the dollars credited before the
## difficulty income percent.
static func collect(rooms: RoomsScript, grid: GridScript, ledger: LedgerScript, at_tick: int) -> int:
	var total := 0
	for id in rooms.room_ids():
		if rooms.kind_of(id) != KIND:
			continue
		var amount := contract_of(rooms, grid, id)
		if amount > 0:
			ledger.contract(at_tick, amount, id)
			total += amount
	return total
