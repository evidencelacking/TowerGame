extends RefCounted
## The modern rooms (#607 data centre, #608 EV charging bay), our own design: placement and numbers, the data
## centre's half pay without a service elevator, its summer upkeep and its synergy cap, the EV bay's adjacency
## rule, its $10 a car a day, the condo price cap, and that both survive a save and load with nothing new in the
## saved state (both are derived from the placed rooms and the ledger).

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")
const Finance := preload("res://scripts/sim/finance.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const People := preload("res://scripts/sim/people.gd")
const Hotel := preload("res://scripts/sim/hotel.gd")
const DataCentreScript := preload("res://scripts/sim/data_centre.gd")
const ParkingEvScript := preload("res://scripts/sim/parking_ev.gd")
const RunningCosts := preload("res://scripts/sim/running_costs.gd")
const Synergy := preload("res://scripts/sim/synergy.gd")
const NoiseSim := preload("res://scripts/sim/noise.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")


## Lobby on floors 1-2, floors 3 to 11 built, a local shaft from the lobby to floor 11 and a car. rooms are [kind, floor, x].
static func _tower(rooms: Array = []) -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	for f in range(3, 12):
		t.floors.fill_span(f, 100, 163)
	t.stars = 3
	for r: Array in rooms:
		assert(_put(t, r[0], r[1], r[2]) == Rooms.OK, "%s places" % r[0])
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 11, 100)
	t.rooms.add_car(t.ledger, 0, 3, t.rooms._shaft_base(t.rooms.link_at(1, 100)), 1)
	t.step()
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func _first(t: TowerSim, kind: String) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == kind:
			return id
	return -1


static func _sum(t: TowerSim, kind: int, ref: int = -1) -> int:
	var total := 0
	for line: Array in t.ledger.lines:
		if line[2] == kind and (ref < 0 or line[3] == ref):
			total += line[1]
	return total


## A tower with the parking column (a ramp on B1 under the lobby) ready for bays.
static func _parking_tower() -> TowerSim:
	var t := TowerSim.new(7, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.stars = 3
	assert(_put(t, "parking_ramp", -1, 110) == Rooms.OK, "ramp places")
	return t


static func _bays(t: TowerSim, floor_number: int, from_x: int, count: int) -> void:
	for n in count:
		assert(_put(t, "parking_ev", floor_number, from_x + 4 * n) == Rooms.OK, "bay %d places" % n)


static func _others(t: TowerSim) -> Array:
	return Synergy.others_of(t.grid, t.rooms)


static func run(check: Callable) -> void:
	# --- #607 data centre: the numbers ---
	var row := Catalogue.row("data_centre")
	check.call(int(row["cost"]) == 400000 and int(row["width"]) == 24 and int(row["star"]) == 3 and int(row["staff"]) == 2 and not row.has("people"), "data centre: $400,000, 24 wide, star 3, 2 staff, no residents")
	check.call(int(row["placement"]) == Catalogue.PLACE_ANYWHERE and Rooms.PLACEABLE.has("data_centre") and Catalogue.IDS.find("data_centre") + 1 == Catalogue.IDS.find("parking_ev") and Catalogue.IDS.find("solar_roof") == Catalogue.IDS.find("sky_bridge") - 1, "data centre: placeable above or below ground, new kinds last in the ids")
	check.call(DataCentreScript.CONTRACT == 70000 and RunningCosts.upkeep_of("data_centre") == 20000 and RunningCosts.upkeep_of("data_centre", 3) == 28000, "data centre: $70,000 contract, $20,000 upkeep, $28,000 in the summer quarter")
	check.call(RunningCosts.upkeep_of("data_centre", 1) == 20000 and RunningCosts.upkeep_of("data_centre", 2) == 20000 and RunningCosts.upkeep_of("data_centre", 4) == 20000, "data centre: no cooling extra outside summer")
	check.call(RunningCosts.upkeep_of("office", 3) == 0 and RunningCosts.upkeep_of("local_shaft", 3) == 10000, "data centre: other rooms pay no summer extra")
	check.call(Catalogue.row("data_centre")["needs"] == [["service_shaft", Catalogue.NEEDS_NEAR, 3]], "data centre: needs a service elevator within 3 floors (NEEDS_NEAR)")

	# Underground placement.
	var under := _tower()
	check.call(_put(under, "data_centre", -1, 110) == Rooms.OK, "data centre: can go underground")

	# --- half pay without a service elevator ---
	var t := _tower()
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("service_shaft"), 1, 11, 140)
	check.call(_put(t, "data_centre", 4, 104) == Rooms.OK, "data centre: places beside the shafts on floor 4")
	var centre := _first(t, "data_centre")
	check.call(not t.rooms.service_degraded(t.grid, centre) and DataCentreScript.contract_of(t.rooms, t.grid, centre) == 70000, "data centre: a service elevator within 3 floors gives the full $70,000")
	var before := t.ledger.balance
	DataCentreScript.collect(t.rooms, t.grid, t.ledger, 1)
	check.call(t.ledger.balance == before + 70000 and _sum(t, Ledger.CONTRACT, centre) == 70000, "data centre: the contract books $70,000 on its own ledger kind")
	t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, 5, 140)  # the service shaft goes
	check.call(t.rooms.service_degraded(t.grid, centre) and DataCentreScript.contract_of(t.rooms, t.grid, centre) == 35000, "data centre: with the service elevator gone it is degraded and pays half")
	before = t.ledger.balance
	DataCentreScript.collect(t.rooms, t.grid, t.ledger, 2)
	check.call(t.ledger.balance == before + 35000, "data centre: the degraded contract books $35,000")
	# A service elevator further than 3 floors away does not count.
	var far := _tower()
	far.rooms.place_shaft(far.grid, far.floors, far.ledger, 0, Catalogue.IDS.find("service_shaft"), 1, 3, 140)
	_put(far, "data_centre", 9, 104)
	check.call(far.rooms.service_degraded(far.grid, _first(far, "data_centre")), "data centre: a service shaft 6 floors away leaves it degraded")

	# --- through the tower's own quarter: contract and upkeep, summer and not ---
	var q := Finance.ticks_per_quarter()
	var spring := _tower()
	spring.rooms.place_shaft(spring.grid, spring.floors, spring.ledger, 0, Catalogue.IDS.find("service_shaft"), 1, 11, 140)
	_put(spring, "data_centre", 4, 104)
	var summer: TowerSim = TowerSim.new(0, 1)
	check.call(summer.load_state(spring.save()), "data centre: a tower with one loads")
	spring.clock.set_to_tick(q - 1)  # the next step starts Q2
	spring.step()
	var spring_centre := _first(spring, "data_centre")
	check.call(spring.clock.quarter_started and spring.clock.quarter() == 2, "data centre: stepped onto the start of Q2")
	check.call(_sum(spring, Ledger.COST, spring_centre) == -20000 and _sum(spring, Ledger.CONTRACT, spring_centre) == 70000, "data centre: a spring quarter pays the $70,000 contract and $20,000 upkeep")
	summer.clock.set_to_tick(2 * q - 1)  # the next step starts Q3
	summer.step()
	var summer_centre := _first(summer, "data_centre")
	check.call(summer.clock.quarter() == 3 and _sum(summer, Ledger.COST, summer_centre) == -28000 and _sum(summer, Ledger.CONTRACT, summer_centre) == 70000, "data centre: the summer quarter costs $28,000 to run (cooling) and still pays $70,000")
	check.call(Finance.KINDS.has(Ledger.CONTRACT) and Finance.LABELS[Ledger.CONTRACT] == "Data centre contracts" and Finance.totals(summer.ledger, Finance.quarter_of(summer.tick)).get(Ledger.CONTRACT, 0) == 70000, "data centre: the finance report totals the contract under its own label")
	check.call(summer.ledger.balance == summer.ledger.line_sum(), "data centre: the ledger still balances")

	# --- noise: condo and hotel rooms within 1 floor ---
	check.call(NoiseSim.is_source("data_centre"), "data centre: is a noise source")
	var loud := NoiseSim.level_among("condo", [4, 104, 16], [["data_centre", [5, 104, 24]]])
	var quiet := NoiseSim.level_among("hotel_single", [7, 104, 4], [["data_centre", [5, 104, 24]]])
	check.call(loud > 0 and NoiseSim.level_among("hotel_suite", [4, 104, 10], [["data_centre", [5, 104, 24]]]) > 0 and quiet == 0, "data centre: it disturbs condos and hotel rooms one floor away, not two")
	check.call(NoiseSim.level_among("office", [4, 104, 9], [["data_centre", [5, 104, 24]]]) == 0, "data centre: offices are not disturbed")

	# --- synergy: +1% office rent and co-working sales per centre, capped at +3% ---
	var centres: Array = []
	var rents: Array[int] = []
	var sales: Array[int] = []
	for n in 5:
		centres.append(["data_centre", [4, 100 + 30 * n, 24]])
		rents.append(Synergy.total(Synergy.RENT, "office", [1, 0, 0], centres))
		sales.append(Synergy.total(Synergy.SALES, "coworking", [6, 100, 16], centres))
	check.call(rents == [1, 2, 3, 3, 3] and sales == [1, 2, 3, 3, 3], "data centre synergy: +1%% each, capped at +3%% (rent %s, sales %s)" % [str(rents), str(sales)])
	var with_metro := Synergy.total(Synergy.RENT, "office", [1, 0, 0], [["metro", [-1, 0, 400]], ["data_centre", [4, 100, 24]]])
	check.call(with_metro == 16, "data centre synergy: adds to the metro's +15%% (got %d)" % with_metro)
	check.call(Synergy.total(Synergy.SALES, "restaurant", [6, 100, 16], centres) == 0 and Synergy.total(Synergy.RENT, "condo", [6, 100, 16], centres) == 0, "data centre synergy: touches only offices' rent and co-working sales")
	var built := _tower()
	_put(built, "data_centre", 4, 104)
	_put(built, "data_centre", 6, 104)
	check.call(Synergy.rent_percent(_others(built)) == 2, "data centre synergy: two placed centres give offices +2% through the grid")

	# --- save and load ---
	var saved := TowerSim.new(0, 1)
	check.call(saved.load_state(t.save()) and saved.state_hash() == t.state_hash() and _first(saved, "data_centre") == centre, "data centre: saving and loading round-trips (same state hash)")
	check.call(saved.ledger.balance == t.ledger.balance and _sum(saved, Ledger.CONTRACT) == 105000, "data centre: the contract lines survive a save and load")
	check.call(Rooms.PLACEABLE.has("parking_ev") and ToolbarScript.CATEGORIES.any(func(c: Array) -> bool: return (c[1] as Array).has("data_centre")) and ToolbarScript.CATEGORIES.any(func(c: Array) -> bool: return (c[1] as Array).has("parking_ev")), "both kinds are in the build menu")
	check.call(ToolbarScript.TOOL_TIPS.has("data_centre") and ToolbarScript.TOOL_TIPS.has("parking_ev"), "both kinds have a build-menu description")

	# --- #608 EV charging bay ---
	check.call(Catalogue.cost("parking_ev") == 30000 and Catalogue.star("parking_ev") == 3 and int(Catalogue.row("parking_ev")["upkeep"]) == 1000, "EV bay: $30,000, star 3, $1,000 a quarter")
	check.call(ParkingEvScript.FEE == 10, "EV bay: $10 a car a day")
	var p := _parking_tower()
	check.call(_put(p, "parking_ev", -1, 130) == Rooms.NOT_CHAINED, "EV bay: a bay touching no parking is refused")
	check.call(_put(p, "parking_ev", 3, 114) == Rooms.NOT_BASEMENT, "EV bay: above ground is refused")
	check.call(_put(p, "parking_ev", -1, 114) == Rooms.OK, "EV bay: a bay beside the ramp is accepted")
	check.call(_put(p, "parking_ev", -1, 118) == Rooms.OK, "EV bay: a bay beside a bay is accepted")
	check.call(_put(p, "parking_space", -1, 122) == Rooms.OK and _put(p, "parking_ev", -1, 126) == Rooms.OK, "EV bay: a bay beside an ordinary space is accepted")
	check.call(Parking.working_spaces(p.rooms, p.grid) == 4 and Parking.working_bays(p.rooms, p.grid) == 3, "EV bay: bays count as working parking spaces (4 spaces, 3 of them bays)")
	var cut := _parking_tower()
	_bays(cut, -1, 114, 3)
	cut.rooms.bulldoze(cut.grid, cut.floors, cut.ledger, 0, -1, 114)
	check.call(Parking.working_bays(cut.rooms, cut.grid) == 0 and Parking.broken_ids(cut.rooms, cut.grid).size() == 2, "EV bay: cutting the chain leaves the bays beyond it broken")

	# $10 a car a day: min(working bays, residents + suite guests).
	var e := _parking_tower()
	_bays(e, -1, 114, 3)
	_put(e, "condo", 3, 110)
	e.floors.fill_span(3, 100, 163)
	var condo := _first(e, "condo")
	check.call(condo > 0, "EV bay: the test tower has a condo")
	check.call(ParkingEvScript.collect(e.rooms, e.grid, e.people, e.hotel, e.ledger, 1) == 0 and _sum(e, Ledger.CHARGING) == 0, "EV bay: no residents or guests, no income")
	for n in 2:
		e.people.add_person(condo, People.NONE, e.rng)
	var got := ParkingEvScript.collect(e.rooms, e.grid, e.people, e.hotel, e.ledger, 2)
	check.call(got == 20 and _sum(e, Ledger.CHARGING) == 20, "EV bay: two resident cars on three bays earn $20 a day")
	for n in 5:
		e.people.add_person(condo, People.NONE, e.rng)
	got = ParkingEvScript.collect(e.rooms, e.grid, e.people, e.hotel, e.ledger, 3)
	check.call(got == 30, "EV bay: seven cars on three bays earn $30, one car a bay")
	check.call(Finance.LABELS[Ledger.CHARGING] == "EV charging" and Finance.KINDS.has(Ledger.CHARGING), "EV bay: the finance report has an EV charging line")
	# Save and load with bays and a ledger line.
	ParkingEvScript.collect(e.rooms, e.grid, e.people, e.hotel, e.ledger, 4)
	var reloaded := TowerSim.new(0, 1)
	check.call(reloaded.load_state(e.save()) and reloaded.state_hash() == e.state_hash(), "EV bay: saving and loading round-trips (same state hash)")
	check.call(Parking.working_bays(reloaded.rooms, reloaded.grid) == 3 and _sum(reloaded, Ledger.CHARGING) == _sum(e, Ledger.CHARGING), "EV bay: bays and charging income survive a save and load")
	# A suite stay brings a car too.
	_put(e, "hotel_suite", 4, 110)
	e.floors.fill_span(4, 100, 163)
	var suite := _first(e, "hotel_suite")
	var stay: Array[int] = [Hotel.STAYING, -1, -1, -1, -1, -1, -1, -1]
	e.hotel._records[suite] = stay
	check.call(ParkingEvScript.suite_guests(e.hotel) == 1, "EV bay: a suite stay counts as a car")
	var lone := _parking_tower()
	_bays(lone, -1, 114, 2)
	_put(lone, "hotel_suite", 3, 110)
	lone.floors.fill_span(3, 100, 163)
	lone.hotel._records[_first(lone, "hotel_suite")] = stay.duplicate()
	check.call(ParkingEvScript.collect(lone.rooms, lone.grid, lone.people, lone.hotel, lone.ledger, 1) == 10, "EV bay: one suite guest on two bays earns $10")
	check.call(ParkingEvScript.cars_charged(3, 7) == 3 and ParkingEvScript.cars_charged(3, 2) == 2 and ParkingEvScript.cars_charged(0, 9) == 0, "EV bay: cars charged are the smaller of bays and cars")

	# Condo sale prices: +2% per 10 bays, capped at +4%.
	var d := _parking_tower()
	var condo_run: Array = [3, 110, 16]
	var steps: Array[int] = []
	_bays(d, -1, 114, 9)
	steps.append(Synergy.demand_percent(condo_run, _others(d)))
	_bays(d, -1, 150, 1)
	steps.append(Synergy.demand_percent(condo_run, _others(d)))
	_bays(d, -2, 114, 10)
	steps.append(Synergy.demand_percent(condo_run, _others(d)))
	_bays(d, -3, 114, 10)
	steps.append(Synergy.demand_percent(condo_run, _others(d)))
	check.call(steps == [0, 2, 4, 4], "EV bay: condo sale price +0%% at 9 bays, +2%% at 10, +4%% at 20 and still +4%% at 30 (got %s)" % str(steps))
	check.call(Synergy.total(Synergy.CONDO_DEMAND, "studio", condo_run, _others(d)) == 4, "EV bay: every condo size takes the lift")
	d.rooms.bulldoze(d.grid, d.floors, d.ledger, 0, -1, 110)  # the ramp goes: no bay works
	check.call(Synergy.demand_percent(condo_run, _others(d)) == 0, "EV bay: bays cut off from the ramp lift nothing")
	var upkeep := _parking_tower()
	_bays(upkeep, -1, 114, 3)
	check.call(RunningCosts.quarterly_total(upkeep.rooms, upkeep.floors) == 2000 + 1000 + 3 * 1000, "EV bay: each bay adds $1,000 a quarter to the running costs")

	check.call(int(e.save()["version"]) == TowerSim.SAVE_VERSION, "the saved version is the current one")
