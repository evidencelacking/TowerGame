class_name Tenancy
extends RefCounted
## Condo sales (3.4): a condo sells once it is reachable from the lobby, never from SALE_STOP to
## SALE_RESUME, on any day. A sale marks it sold, credits its price and moves in its 3 residents.
## Office tenancy (3.2): each office takes its 6 workers when it is reachable from the ground
## lobby. Leasing happens on weekdays before LEASE_END only. Tenancy is derived from People (the
## workers whose work room is the office), so it adds nothing to the save. The check runs on the
## slow cadence (every Tower.SLOW_EVERY ticks); an unreachable office stays empty and fills at the next eligible check.

const Clock := preload("res://scripts/sim/clock.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const SynergyScript := preload("res://scripts/sim/synergy.gd")

const LEASE_END := 780  ## 13:00: no leasing from here on (docs/gameplay-reference.md).
const SALE_STOP := 1260  ## 21:00: no condo sales from here until SALE_RESUME (docs/gameplay-reference.md).
const SALE_RESUME := 420  ## 7:00.
const GROUND_FLOOR := 1



## Called every Tower.SLOW_EVERY ticks (#459). Fills reachable offices and sells reachable condos.
func tick(clock: Clock, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript, rng: Object, ledger: LedgerScript, at_tick: int) -> void:
	var minute := clock.minute_of_day()
	if not floors.has_lobby():
		return
	var entry_x := floors.lobby_span()[0]  # left-edge entry
	var leasing := clock.is_weekday() and minute < LEASE_END
	var selling := minute >= SALE_RESUME and minute < SALE_STOP
	if not leasing and not selling:
		return  # nothing to do: no pass over the people or the rooms
	var workers := people.worker_counts() if leasing else {}  # one pass; only the room being filled changes below
	for id in rooms.room_ids():
		var kind := rooms.kind_of(id)
		if kind == "office" and leasing:
			var need := rooms.people_in(id) - int(workers.get(id, 0))
			if need > 0 and routed(floors, rooms, grid, id, entry_x):
				for n in need:
					people.add_person(PeopleScript.NONE, id, rng)
		elif CatalogueScript.is_condo(kind) and selling and not rooms.is_sold(id) and routed(floors, rooms, grid, id, entry_x):
			rooms.set_sold(id, true)
			var price := CatalogueScript.cost(rooms.own_kind_of(id))
			price += price * SynergyScript.demand_percent(grid.run_of(id), SynergyScript.others_of(grid, rooms, transit_linked(floors, rooms, grid))) / 100  # daycares and a metro lift demand
			ledger.sale(at_tick, price, id)
			for n in rooms.people_in(id):
				people.add_person(id, PeopleScript.NONE, rng)


## True when the tower has a metro station that people can reach from the ground lobby (#325).
func transit_linked(floors: FloorsScript, rooms: RoomsScript, grid: GridScript) -> bool:
	if not floors.has_lobby():
		return false
	var entry_x := floors.lobby_span()[0]
	for id in rooms.room_ids():
		if rooms.kind_of(id) == SynergyScript.LINKED_KIND and _reachable(floors, rooms, grid, id, entry_x):
			return true
	return false


## True if the lobby's route reaches the room (used by Evaluation for friends).
func reachable(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, id: int, entry_x: int) -> bool:
	return _reachable(floors, rooms, grid, id, entry_x)


## Same answer as reachable(), read from Rooms.cut_off (which Tower.refresh_reach fills at the start of every tick) for
## the kinds it covers, so a cut-off room costs no route search (#414). Use it only inside a tick; kinds that need no
## route keep the search.
func routed(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, id: int, entry_x: int) -> bool:
	if not RoomsScript.needs_route(rooms.kind_of(id)):
		return _reachable(floors, rooms, grid, id, entry_x)
	return not rooms.is_charred(id) and not rooms.is_cut_off(id) and not grid.run_of(id).is_empty()


func _reachable(floors: FloorsScript, rooms: RoomsScript, grid: GridScript, id: int, entry_x: int) -> bool:
	if rooms.is_charred(id):  # a burned-out room takes no tenants or visitors until repaired (#373)
		return false
	var run := grid.run_of(id)
	if run.is_empty():
		return false
	var route := RoutesScript.find(floors, rooms, grid, GROUND_FLOOR, floors.entry_x_for(run[1]), run[0], run[1])  # its own building's lobby (#623); entry_x is the first's
	return route["reason"] == RoutesScript.OK
