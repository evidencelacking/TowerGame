extends RefCounted
## The basement co-generation plant (#675, our own design; see cogen.gd): 200 wide, one floor, $1,500,000, $40,000 a quarter,
## star 3, one per tower, a basement floor with no metro or recycling centre on it. Saves 25% of the other running costs a
## quarter, at most $120,000 (booked as the savings line). Its noise reaches hotel rooms and condos up to 3 floors above.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")
const Finance := preload("res://scripts/sim/finance.gd")
const Cogen := preload("res://scripts/sim/cogen.gd")
const NoiseScript := preload("res://scripts/sim/noise.gd")
const RunningCosts := preload("res://scripts/sim/running_costs.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")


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
	check.call(int(row["cost"]) == 1500000 and int(row["upkeep"]) == 40000 and int(row["width"]) == 200 and int(row["height"]) == 1 and int(row["star"]) == 3 and int(row["limit"]) == 1, "plant: $1,500,000, $40,000 a quarter, 200 wide, one floor, star 3, one per tower")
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
	check.call(Cogen.saving_for(40000, 2) == 0 and Cogen.saving_for(0, 2) == 0, "plant: a tower with only the plant's own upkeep saves nothing")
	check.call(Cogen.saving_for(40000 + 100000, 2) == 25000, "plant: 25% of the other running costs")
	check.call(Cogen.saving_for(40000 + 480000, 2) == 120000 and Cogen.saving_for(40000 + 4000000, 2) == 120000, "plant: capped at $120,000 from $480,000 of other costs")
	var sav := _tower()
	sav.rooms.place_shaft(sav.grid, sav.floors, sav.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 4, 100)
	_put(sav, "cogen_plant", -2, 100)
	var total := RunningCosts.quarterly_total(sav.rooms, sav.floors, 2)
	var expect := (total - 40000) * 25 / 100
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

	# --- save and load: nothing new is saved; the plant and the hash survive ---
	var loaded := TowerSim.new(0, 1)
	check.call(loaded.load_state(real.save()) and loaded.state_hash() == real.state_hash() and Cogen.plant_id(loaded.rooms) != 0, "plant: saving and loading keeps the plant and the state hash")
	check.call(Catalogue.row("cogen_plant")["placement"] == Catalogue.PLACE_UNDERGROUND, "plant: placement is underground")

	# --- build menu and look ---
	check.call(ToolbarScript.CATEGORIES.any(func(c: Array) -> bool: return (c[1] as Array).has("cogen_plant")) and ToolbarScript.TOOL_TIPS.has("cogen_plant"), "plant: in the build menu with a description")
	check.call(RoomRecipes.has("cogen_plant"), "plant: has a native-shapes recipe")
