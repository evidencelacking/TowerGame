extends RefCounted
## The solar roof (#609, our own design; see solar.gd): $2,000 a unit of width, star 2, only where nothing is built above,
## saving $120 a unit each quarter on running costs: half in winter, none for the rain share, at most half of the total
## running costs. Booked as its own finance line. Competes for roof space with the roof deck, garden and pool deck.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")
const Finance := preload("res://scripts/sim/finance.gd")
const Solar := preload("res://scripts/sim/solar.gd")
const RunningCosts := preload("res://scripts/sim/running_costs.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")

const ROOF := 1920  ## 16 wide at $120 a unit.


## Lobby on floors 1-2, floors 3 to 11 built (floor 11 is the roof), a local shaft and a car.
static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	for f in range(3, 12):
		t.floors.fill_span(f, 100, 163)
	t.stars = 3
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 11, 100)
	t.rooms.add_car(t.ledger, 0, 3, t.rooms._shaft_base(t.rooms.link_at(1, 100)), 1)
	t.step()
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func _sum(t: TowerSim, kind: int) -> int:
	var total := 0
	for line: Array in t.ledger.lines:
		if line[2] == kind:
			total += line[1]
	return total


## Steps onto the start of quarter `quarter` (2 to 4), with the rain counters set first, and returns the solar line.
static func _settle(t: TowerSim, quarter: int, rainy: int, periods: int) -> int:
	t.solar.rainy_periods = rainy
	t.solar.periods = periods
	t.clock.set_to_tick((quarter - 1) * Finance.ticks_per_quarter() - 1)
	t.step()
	assert(t.clock.quarter_started and t.clock.quarter() == quarter, "stepped onto the quarter")
	return _sum(t, Ledger.SAVING)


static func run(check: Callable) -> void:
	# --- catalogue: price, star, roof only ---
	var row := Catalogue.row("solar_roof")
	check.call(int(row["cost"]) == 2000 * int(row["width"]) and int(row["star"]) == 2 and int(row["width"]) == 16 and not row.has("upkeep"), "solar roof: $2,000 a unit of width, star 2, no upkeep")
	check.call(Rooms.PLACEABLE.has("solar_roof") and Catalogue.IDS.back() == "sky_bridge" and Catalogue.IDS.find("solar_roof") == Catalogue.IDS.size() - 2, "solar roof: placeable, its id appended last")
	var roof := _tower()
	check.call(_put(roof, "solar_roof", 11, 104) == Rooms.OK, "solar roof: places on the top roof")
	var buried := _tower()
	buried.floors.fill_span(12, 100, 163)
	check.call(_put(buried, "solar_roof", 11, 104) == Rooms.NOT_OPEN_SKY, "solar roof: refused where a floor stands above")
	var setback := _tower()
	setback.floors.fill_span(12, 140, 163)
	check.call(_put(setback, "solar_roof", 11, 104) == Rooms.OK and _put(setback, "solar_roof", 11, 142) == Rooms.NOT_OPEN_SKY, "solar roof: a setback is open sky, the part under the upper floor is not")

	# --- competes for roof space ---
	var shared := _tower()
	check.call(_put(shared, "roof_deck", 11, 104) == Rooms.OK and _put(shared, "solar_roof", 11, 108) != Rooms.OK, "solar roof: a roof deck on the same roof leaves no room for a panel on top of it")
	check.call(_put(shared, "solar_roof", 11, 130) == Rooms.OK, "solar roof: and a free stretch of the roof takes it")

	# --- the saving: full, winter half, the rain share, the cap ---
	var base := _tower()
	_put(base, "solar_roof", 11, 104)
	_put(base, "garden", 11, 124)
	_put(base, "pool_deck", 11, 140)  # running costs well above twice the saving
	var running := RunningCosts.quarterly_total(base.rooms, base.floors, 2)
	check.call(running >= 2 * ROOF, "solar roof: setup keeps the cap out of the way (running costs %d)" % running)
	check.call(_settle(base, 2, 0, 30) == ROOF, "solar roof: a dry spring quarter saves $120 x 16 = $1,920")
	var winter := _tower()
	_put(winter, "solar_roof", 11, 104)
	_put(winter, "garden", 11, 124)
	_put(winter, "pool_deck", 11, 140)
	check.call(_settle(winter, 4, 0, 30) == ROOF / 2, "solar roof: winter (Q4) saves half")
	var rainy := _tower()
	_put(rainy, "solar_roof", 11, 104)
	_put(rainy, "garden", 11, 124)
	_put(rainy, "pool_deck", 11, 140)
	check.call(_settle(rainy, 2, 10, 30) == ROOF * 20 / 30, "solar roof: a third of the quarter rainy takes a third off")
	var drowned := _tower()
	_put(drowned, "solar_roof", 11, 104)
	_put(drowned, "garden", 11, 124)
	_put(drowned, "pool_deck", 11, 140)
	check.call(_settle(drowned, 2, 30, 30) == 0, "solar roof: a quarter that was all rain saves nothing")
	var wet_winter := _tower()
	_put(wet_winter, "solar_roof", 11, 104)
	_put(wet_winter, "garden", 11, 124)
	_put(wet_winter, "pool_deck", 11, 140)
	check.call(_settle(wet_winter, 4, 15, 30) == ROOF / 2 / 2, "solar roof: winter and half the quarter rainy compound to a quarter")

	# --- the cap: a roof tower with almost no other running costs ---
	var capped := _tower()
	capped.floors.fill_span(11, 40, 163)  # a wider roof: six panels
	for x in [40, 56, 72, 88, 104, 120]:
		_put(capped, "solar_roof", 11, x)
	var capped_running := RunningCosts.quarterly_total(capped.rooms, capped.floors, 2)
	var raw := 6 * ROOF
	check.call(capped_running / 2 < raw, "solar roof: setup makes the cap bind (cap %d, raw %d)" % [capped_running / 2, raw])
	var got := _settle(capped, 2, 0, 30)
	check.call(got == capped_running / 2, "solar roof: the saving is capped at half the running costs (got %d, cap %d)" % [got, capped_running / 2])
	check.call(capped.ledger.balance == capped.ledger.line_sum(), "solar roof: the ledger still balances")

	# --- a covered, charred or cut-off roof saves nothing ---
	var covered := _tower()
	_put(covered, "solar_roof", 11, 104)
	_put(covered, "garden", 11, 130)
	_put(covered, "pool_deck", 11, 146)
	covered.floors.fill_span(12, 104, 120)
	_put(covered, "office", 12, 104)  # a room built over the roof
	check.call(_settle(covered, 2, 0, 30) == 0, "solar roof: a room built over it ends the saving")

	# --- finance report line ---
	check.call(Finance.KINDS.has(Ledger.SAVING) and Finance.LABELS[Ledger.SAVING] == "Solar savings" and Finance.totals(base.ledger, Finance.quarter_of(base.tick)).get(Ledger.SAVING, 0) == ROOF, "solar roof: the finance report totals the saving under its own label")

	# --- save and load: the rain count survives, the hash agrees ---
	var saver := _tower()
	_put(saver, "solar_roof", 11, 104)
	saver.solar.rainy_periods = 7
	saver.solar.periods = 19
	var loaded := TowerSim.new(0, 1)
	check.call(loaded.load_state(saver.save()) and loaded.solar.rainy_periods == 7 and loaded.solar.periods == 19 and loaded.state_hash() == saver.state_hash(), "solar roof: saving and loading keeps the rain count and the state hash")
	check.call(int(saver.save()["version"]) == TowerSim.SAVE_VERSION and saver.save().has("solar"), "solar roof: the save carries it")
	check.call(not TowerSim.new(0, 1).load_state(_without(saver.save(), "solar")), "solar roof: a current save missing it is refused")
	var bad := saver.save()
	bad["solar"] = [9, 3]
	check.call(not TowerSim.new(0, 1).load_state(bad), "solar roof: a rain count above the period count is refused")
	check.call(Migration.can_migrate(73, TowerSim.SAVE_VERSION) and TowerSim.SAVE_VERSION >= 74, "solar roof: a step from version 73 exists")
	check.call(Migration.upgrade_step(73, {"version": 73}).get("solar") == [0, 0] and Migration.upgrade_step(73, {"version": 73, "solar": [3, 8]}).get("solar") == [3, 8], "solar roof: the step adds it at rest and is idempotent")
	var plain := _tower()
	check.call(plain.solar.hash_ints(plain.rooms).is_empty(), "solar roof: a tower without one hashes as before")
	var counting := _tower()
	for n in 3000:  # until the next period starts
		counting.step()
		if counting.solar.periods > 0:
			break
	check.call(counting.solar.periods >= 1 and counting.solar.rainy_periods <= counting.solar.periods, "solar roof: periods are counted as the clock runs")

	# --- build menu and look ---
	check.call(ToolbarScript.CATEGORIES.any(func(c: Array) -> bool: return (c[1] as Array).has("solar_roof")) and ToolbarScript.TOOL_TIPS.has("solar_roof"), "solar roof: in the build menu with a description")
	check.call(RoomRecipes.has("solar_roof"), "solar roof: has a native-shapes recipe")


static func _without(data: Dictionary, key: String) -> Dictionary:
	var copy := data.duplicate(true)
	copy.erase(key)
	return copy
