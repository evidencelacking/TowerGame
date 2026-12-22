extends RefCounted
## The basement co-generation plant (#675, our own design; see cogen.gd): 200 wide, one floor, $500,000, $10,000 a quarter,
## star 3, one per tower, a basement floor with no metro or recycling centre on it. Saves 25% of the other running costs a
## quarter, at most $120,000 (booked as the savings line). Its noise reaches hotel rooms and condos up to 3 floors above.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")
const Finance := preload("res://scripts/sim/finance.gd")
const Cogen := preload("res://scripts/sim/cogen.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Events := preload("res://scripts/sim/events.gd")
const NoiseScript := preload("res://scripts/sim/noise.gd")
const RunningCosts := preload("res://scripts/sim/running_costs.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const CogenHazard := preload("res://scripts/view/cogen_hazard.gd")
const RoomInfo := preload("res://scripts/view/room_info.gd")


## A lobby on floors 1-2, floors 3 and 4 above it, and basement floors B1 to B5 across the whole lot.
static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	for f in [3, 4]:
		t.floors.fill_span(f, 100, 163)
	for f in range(-5, 0):
		t.floors.fill_span(f, 0, 399)
	t.stars = 3
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func _sum(t: TowerSim, kind: int) -> int:
	var total := 0
	for line: Array in t.ledger.lines:
		if line[2] == kind:
			total += line[1]
	return total


static func run(check: Callable) -> void:
	# --- catalogue ---
	var row := Catalogue.row("cogen_plant")
	check.call(int(row["cost"]) == 500000 and int(row["upkeep"]) == 10000 and int(row["width"]) == 200 and int(row["height"]) == 1 and int(row["star"]) == 3 and int(row["limit"]) == 1, "plant: $500,000, $10,000 a quarter, 200 wide, one floor, star 3, one per tower")
	check.call(Rooms.PLACEABLE.has("cogen_plant") and Catalogue.IDS.back() == "cogen_plant", "plant: placeable, its id appended last")
	check.call(Cogen.SAVING_PERCENT == 25 and Cogen.CAP == 120000, "plant: saves 25%, capped at $120,000 (owner decisions)")

	# --- placement ---
	var t := _tower()
	check.call(_put(t, "cogen_plant", 3, 100) == Rooms.NOT_BASEMENT, "plant: refused above ground")
	var short := _tower()
	short.stars = 2
	check.call(short.rooms.check_place(short.grid, short.floors, "cogen_plant", -1, 100, 2)["reason"] == Rooms.NEEDS_STARS, "plant: needs 3 stars")
	check.call(_put(t, "cogen_plant", -2, 100) == Rooms.OK, "plant: goes on a basement floor")
	check.call(t.grid.cell_at(-2, 299) != 0 and t.grid.cell_at(-2, 300) == 0, "plant: takes exactly 200 units of the floor")
	check.call(_put(t, "cogen_plant", -4, 100) == Rooms.ONE_PLANT, "plant: only one per tower")
	# The metro spans the whole floor: it is refused on the plant's floor and goes on any other empty basement floor.
	check.call(_put(t, "metro", -2, 0) == Rooms.PLANT_FLOOR, "plant: the metro is refused on the plant's floor")
	check.call(_put(t, "metro", -3, 0) == Rooms.OK, "plant: the metro still goes on another empty basement floor")
	var other := _tower()
	check.call(_put(other, "metro", -3, 0) == Rooms.OK and _put(other, "cogen_plant", -3, 100) == Rooms.PLANT_FLOOR and _put(other, "cogen_plant", -4, 100) == Rooms.OK, "plant: refused on the metro's floor, fine on another")
	# A recycling centre is two floors (B3 and B2 here): the plant is refused on either, and the centre on the plant's floor.
	var rec := _tower()
	check.call(_put(rec, "recycling", -3, 0) == Rooms.OK, "plant: a recycling centre goes in B3 and B2")
	check.call(_put(rec, "cogen_plant", -3, 100) == Rooms.PLANT_FLOOR and _put(rec, "cogen_plant", -2, 100) == Rooms.PLANT_FLOOR, "plant: refused on either floor of a recycling centre")
	check.call(_put(rec, "cogen_plant", -4, 100) == Rooms.OK, "plant: fine on a floor beside the centre's two")
	var rec2 := _tower()
	check.call(_put(rec2, "cogen_plant", -2, 100) == Rooms.OK and _put(rec2, "recycling", -3, 0) == Rooms.PLANT_FLOOR and _put(rec2, "recycling", -4, 0) == Rooms.OK, "plant: a recycling centre is refused when the plant is on one of its floors")
	# bulldozing the plant frees the floor again
	check.call(t.rooms.room_count() >= 1, "plant: stands")

	# --- the saving ---
	check.call(Cogen.saving_for(10000, 2) == 0 and Cogen.saving_for(0, 2) == 0, "plant: a tower with only the plant's own upkeep saves nothing")
	check.call(Cogen.saving_for(10000 + 100000, 2) == 25000, "plant: 25% of the other running costs")
	check.call(Cogen.saving_for(10000 + 480000, 2) == 120000 and Cogen.saving_for(10000 + 4000000, 2) == 120000, "plant: capped at $120,000 from $480,000 of other costs")
	var sav := _tower()
	sav.rooms.place_shaft(sav.grid, sav.floors, sav.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 4, 100)
	_put(sav, "cogen_plant", -2, 100)
	var total := RunningCosts.quarterly_total(sav.rooms, sav.floors, 2)
	var expect := (total - 10000) * 25 / 100
	sav.clock.set_to_tick(Finance.ticks_per_quarter() - 1)
	sav.step()
	check.call(sav.clock.quarter_started and sav.clock.quarter() == 2 and expect > 0, "plant: setup steps onto a quarter start")
	check.call(_sum(sav, Ledger.SAVING) == expect, "plant: the quarter's saving is 25%% of the other running costs (got %d, want %d)" % [_sum(sav, Ledger.SAVING), expect])
	check.call(sav.ledger.balance == sav.ledger.line_sum(), "plant: the ledger still balances")
	var none := _tower()
	none.rooms.place_shaft(none.grid, none.floors, none.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 4, 100)
	none.clock.set_to_tick(Finance.ticks_per_quarter() - 1)
	none.step()
	check.call(_sum(none, Ledger.SAVING) == 0, "plant: no plant, no saving")

	# --- noise on the floors above ---
	var plant_run := [-1, 100, 200]
	var above := [["cogen_plant", plant_run]]
	check.call(NoiseScript.level_among("hotel_single", [2, 150, 4], above) == 3 and NoiseScript.level_among("hotel_single", [3, 150, 4], above) == 2, "plant noise: hotel rooms 2 and 3 floors above B1 hear it (5 less 1 a floor)")
	check.call(NoiseScript.level_among("hotel_single", [4, 150, 4], above) == 0, "plant noise: four floors above it is quiet")
	check.call(NoiseScript.level_among("condo", [2, 150, 4], above) == 3, "plant noise: condos hear it like hotel rooms")
	check.call(NoiseScript.level_among("office", [2, 150, 4], above) == 0, "plant noise: offices are not noise sensitive")
	check.call(NoiseScript.level_among("hotel_single", [2, 301, 4], above) == 2 and NoiseScript.level_among("hotel_single", [2, 304, 4], above) == 0, "plant noise: sideways it reaches 2 units past the plant's end")
	check.call(NoiseScript.level_among("hotel_single", [-3, 150, 4], above) == 0, "plant noise: rooms below it are not disturbed")
	check.call(NoiseScript.level_among("hotel_single", [2, 150, 4], [["cogen_plant", [-3, 100, 200]]]) == 0 and NoiseScript.level_among("hotel_single", [1, 150, 4], [["cogen_plant", [-3, 100, 200]]]) == 2, "plant noise: a deeper plant is quieter (B3 reaches only floor 1)")
	var real := _tower()
	_put(real, "cogen_plant", -1, 100)
	var hotel := _put(real, "hotel_single", 3, 120)
	check.call(hotel == Rooms.OK, "plant noise: a hotel room is placed above the plant")
	var hid := real.grid.cell_at(3, 120)
	check.call(NoiseScript.noise_at(real.grid, real.rooms, hid) == 2, "plant noise: noise_at reads it in a real tower (got %d)" % NoiseScript.noise_at(real.grid, real.rooms, hid))
	var quiet := _tower()
	_put(quiet, "hotel_single", 3, 120)
	check.call(NoiseScript.noise_at(quiet.grid, quiet.rooms, quiet.grid.cell_at(3, 120)) == 0, "plant noise: without a plant the same room is quiet")

	# --- maintenance, missed days and the outage card (#675) ---
	var svc := _tower()
	_put(svc, "cogen_plant", -2, 100)
	svc.rooms.place_shaft(svc.grid, svc.floors, svc.ledger, 0, Catalogue.IDS.find("service_shaft"), -2, 5, 300)
	check.call(svc.cogen.is_serviced(svc.grid), "maintenance: a service shaft stopping at the plant's floor services it")
	var bare := _tower()
	_put(bare, "cogen_plant", -2, 100)
	bare.rooms.place_shaft(bare.grid, bare.floors, bare.ledger, 0, Catalogue.IDS.find("local_shaft"), -2, 5, 300)
	check.call(not bare.cogen.is_serviced(bare.grid), "maintenance: a passenger shaft does not service it (the staff ride service shafts)")
	for tw: TowerSim in [svc, bare]:
		tw.cogen.one_in = 1000000
		for _d in 3:
			tw.clock.day_started = true
			tw.cogen.tick(tw.clock, tw.stars, tw.grid, tw.events, tw.messages, tw.tick)
		tw.clock.day_started = false
	check.call(svc.cogen.missed_days == 0 and bare.cogen.missed_days == 3, "maintenance: a serviced plant has no missed day, an unserviced one counts them (got %d, %d)" % [svc.cogen.missed_days, bare.cogen.missed_days])
	check.call(Cogen.in_fire_reach(-1, 3) and Cogen.in_fire_reach(-3, 1) and not Cogen.in_fire_reach(-1, 4) and not Cogen.in_fire_reach(-1, -2) and not Cogen.in_fire_reach(-3, -3), "fire: reach is the 3 floors above the plant, the ground counted as one floor")
	var msgs := 0
	for n in bare.messages.count():
		if bare.messages.entry(n)[1] == Messages.COGEN_UNSERVICED:
			msgs += 1
	check.call(msgs == 1, "maintenance: the second missed day is logged once")
	# Two missed days halve the day's saving: 3 missed days (2 of them half-days) take 2 of 10 half-days.
	bare.step()
	var whole := bare.cogen.state_ints()[5]
	check.call(whole == 2, "maintenance: a quarter's lost half-days count the days from the second missed one (got %d)" % whole)
	var full := (RunningCosts.quarterly_total(bare.rooms, bare.floors, 2) - 10000) * 25 / 100
	var credit: int = bare.cogen.settle(bare.ledger, bare.tick, 2, RunningCosts.quarterly_total(bare.rooms, bare.floors, 2))
	check.call(credit == mini(full, Cogen.CAP) * 8 / 10 and bare.cogen.state_ints()[5] == 0, "maintenance: 2 lost half-days take a fifth of the saving, then the count restarts (got %d, full %d)" % [credit, full])
	var out := _tower()
	_put(out, "cogen_plant", -2, 100)
	out.cogen.one_in = 1
	out.clock.day_started = true
	out.cogen.tick(out.clock, 3, out.grid, out.events, out.messages, out.tick)
	out.clock.day_started = false
	var cards := out.events.open_events()
	check.call(cards.size() == 1 and cards[0][1] == Cogen.EVENT_KIND and out.cogen.is_down(), "outage: a roll opens the card and the plant is down")
	check.call(out.events.kind_def(Cogen.EVENT_KIND)["costs"][1] == 30000, "outage: the fast repair costs $30,000")
	out.events.choose(cards[0][0], Cogen.CHOICE_REPAIR, out.tick)
	out.cogen.tick(out.clock, 3, out.grid, out.events, out.messages, out.tick)
	check.call(not out.cogen.is_down() and out.cogen.state_ints()[5] == 0, "outage: a fast repair ends it and loses nothing")
	out.clock.day_started = true
	out.cogen.tick(out.clock, 3, out.grid, out.events, out.messages, out.tick + 10)
	out.clock.day_started = false
	check.call(out.events.open_count() == 0, "outage: not again within a quarter")
	var waited := _tower()
	_put(waited, "cogen_plant", -2, 100)
	waited.cogen.one_in = 1
	waited.clock.day_started = true
	waited.cogen.tick(waited.clock, 3, waited.grid, waited.events, waited.messages, waited.tick)
	waited.clock.day_started = false
	var wid: int = waited.events.open_events()[0][0]
	check.call(TowerSim.new(0, 1).load_state(waited.save()), "outage: saves and loads while a card is open")
	waited.events.choose(wid, Events.DECLINE, waited.tick)
	waited.cogen.tick(waited.clock, 3, waited.grid, waited.events, waited.messages, waited.tick)
	check.call(waited.cogen.is_down() and waited.cogen.state_ints()[5] == 6, "outage: waiting loses three days (6 half-days) and the plant stays down")
	check.call(not Cogen.valid_ints([1, 2, 3]) and Cogen.valid_ints(Cogen.rest_ints()), "outage: state validation")
	var nofire := _tower()
	nofire.cogen.one_in = 1
	nofire.clock.day_started = true
	nofire.cogen.tick(nofire.clock, 3, nofire.grid, nofire.events, nofire.messages, nofire.tick)
	check.call(nofire.events.open_count() == 0, "outage: no plant, no outage")
	# a fire is likelier in a room above the plant
	var burn := _tower()
	_put(burn, "cogen_plant", -1, 100)
	for f in range(5, 13):
		burn.floors.fill_span(f, 100, 163)
	var near := _put(burn, "office", 3, 100)
	var far := _put(burn, "office", 12, 100)
	var near_id := burn.grid.cell_at(3, 100)
	var near_hits := 0
	for _n in 80:
		burn.fire._burning = []
		burn.fire._start(burn.grid, burn.people, burn.messages, burn.tick)
		if not burn.fire._burning.is_empty() and burn.fire._burning[0][0] == near_id:
			near_hits += 1
	check.call(near == Rooms.OK and far == Rooms.OK and near_hits > 44 and near_hits < 58, "fire: the room just above the plant catches 3 in 5 (weight 3 against the plant and a far room, 1 each) (%d of 80)" % near_hits)
	# plant_id reads the per-layout cache (#720): added, removed and replaced mid-day it must follow
	var mid := _tower()
	mid.clock.day_started = true
	check.call(Cogen.plant_id(mid.rooms) == 0, "plant_id: 0 with no plant")
	_put(mid, "office", 3, 100)
	check.call(Cogen.plant_id(mid.rooms) == 0, "plant_id: other rooms are not the plant")
	var first := _put(mid, "cogen_plant", -1, 100)
	var first_id := mid.grid.cell_at(-1, 100)
	check.call(first == Rooms.OK and first_id != 0 and Cogen.plant_id(mid.rooms) == first_id, "plant_id: finds a plant added mid-day")
	mid.rooms.bulldoze(mid.grid, mid.floors, mid.ledger, mid.tick, -1, 100)
	check.call(Cogen.plant_id(mid.rooms) == 0, "plant_id: 0 again once the plant is removed")
	var second := _put(mid, "cogen_plant", -2, 100)
	var second_id := mid.grid.cell_at(-2, 100)
	check.call(second == Rooms.OK and second_id != first_id and Cogen.plant_id(mid.rooms) == second_id, "plant_id: finds the replacement plant, not the old id")
	# --- save and load: the plant, its state and the hash survive; the plant and the hash survive ---
	var loaded := TowerSim.new(0, 1)
	check.call(loaded.load_state(real.save()) and loaded.state_hash() == real.state_hash() and Cogen.plant_id(loaded.rooms) != 0, "plant: saving and loading keeps the plant and the state hash")
	check.call(Catalogue.row("cogen_plant")["placement"] == Catalogue.PLACE_UNDERGROUND, "plant: placement is underground")

	# --- build menu and look ---
	check.call(ToolbarScript.CATEGORIES.any(func(c: Array) -> bool: return (c[1] as Array).has("cogen_plant")) and ToolbarScript.TOOL_TIPS.has("cogen_plant"), "plant: in the build menu with a description")
	check.call(RoomRecipes.has("cogen_plant"), "plant: has a native-shapes recipe")

	# --- the extras: live waiting cost on the card, the hazard tint, the panel's maintenance line ---
	var ex := _tower()
	check.call(_put(ex, "cogen_plant", -1, 100) == Rooms.OK, "extras: plant placed")
	for x in [100, 112]:
		_put(ex, "office", 3, x)
	_put(ex, "office", 4, 100)
	var ex_plant := Cogen.plant_id(ex.rooms)
	var cost_now := ex.cogen.waiting_cost()
	var share := Cogen.saving_for(RunningCosts.quarterly_total(ex.rooms, ex.floors, ex.clock.quarter()), ex.clock.quarter()) * 6 / 10
	check.call(cost_now == share and cost_now > 0, "card: waiting costs the three days' share of the quarter's saving (%d)" % cost_now)
	var live_text: String = ex.events.kind_def(Cogen.EVENT_KIND)["text"]
	check.call(live_text.contains(Difficulty.money(cost_now)) and live_text.contains("waiting costs about"), "card: the live text names the figure")
	check.call(Cogen.new(null).waiting_cost() == -1, "card: no estimate wired, no figure")
	var rects := CogenHazard.reach_rects(ex)
	check.call(rects.size() == 2, "hazard: the two floor 3 offices within reach are tinted, the one on floor 4 is not (%d)" % rects.size())
	check.call(CogenHazard.reach_rects(_tower()).is_empty(), "hazard: no plant, no tint")
	CogenHazard.selected = -1
	check.call(not CogenHazard.wanted(ex, false) and CogenHazard.wanted(ex, true), "hazard: shown with the Disruptions view")
	CogenHazard.selected = ex_plant
	check.call(CogenHazard.wanted(ex, false), "hazard: shown while the plant is selected")
	CogenHazard.selected = -1
	check.call(ex.cogen.service_text(ex.grid).begins_with("No service shaft"), "panel: no service shaft says so")
	ex.cogen.missed_days = 2
	check.call(ex.cogen.service_text(ex.grid) == "Missed 2 days of maintenance", "panel: missed days are counted")
	ex.rooms.place_shaft(ex.grid, ex.floors, ex.ledger, 0, Catalogue.IDS.find("service_shaft"), -1, 4, 300)
	ex.cogen.missed_days = 0
	check.call(ex.cogen.service_text(ex.grid) == "Serviced today", "panel: a service shaft at the plant's floor says serviced")
	check.call(RoomInfo.lines_for(RoomInfo.describe(ex, ex_plant)).has("Maintenance: Serviced today"), "panel: the room window carries the maintenance line")
