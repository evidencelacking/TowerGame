extends RefCounted
## Outdoor spaces (#320, our own design, every number a tunable): the roof deck, terrace garden, pool deck and
## playground. Catalogue rows, placement only under open sky (the top roof or a setback), the neighbour boosts
## through the synergy table, closing in rain, in cold quarters and when a room is built over them, the wiring of the
## weather into the tower tick, the look, the save bump and a deterministic replay.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Synergy := preload("res://scripts/sim/synergy.gd")
const Outdoors := preload("res://scripts/sim/outdoors.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const DetailVenues := preload("res://scripts/view/detail_venues.gd")
const TestNewKinds := preload("res://tests/test_new_kinds.gd")

const QUARTER_TICKS := 12750  ## 5 days of 2550 ticks (#586).
const SPACES: Array[String] = ["roof_deck", "garden", "pool_deck", "playground"]


## Lobby on floors 1-2 (columns 100-163), floors 3 to 5 above it, and a setback: floor 6 over columns 130-163 only.
static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	for floor_number in [3, 4, 5]:
		t.floors.fill_span(floor_number, 100, 163)
	t.floors.fill_span(6, 130, 163)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func run(check: Callable) -> void:
	_catalogue(check)
	_placement(check)
	_closing(check)
	_boosts(check)
	_wiring(check)
	_look(check)
	_save(check)


static func _catalogue(check: Callable) -> void:
	var expected := {"roof_deck": [16, 120000, 2], "garden": [16, 150000, 3], "pool_deck": [20, 300000, 3], "playground": [12, 90000, 2]}
	for kind: String in SPACES:
		var row: Dictionary = Catalogue.row(kind)
		var want: Array = expected[kind]
		check.call(int(row["width"]) == want[0] and int(row["height"]) == 1 and int(row["cost"]) == want[1] and Catalogue.star(kind) == want[2] and bool(row["removable"]), "outdoors: %s is %d wide, $%d, star %d, removable" % [kind, want[0], want[1], want[2]])
		check.call(Rooms.PLACEABLE.has(kind) and Catalogue.IDS.has(kind) and Outdoors.is_outdoor(kind) and int(row["upkeep"]) > 0, "outdoors: %s is placeable, an outdoor kind and costs upkeep" % kind)
		check.call(ToolbarScript.item_state(kind, int(want[2]) - 1)["locked"] and not ToolbarScript.item_state(kind, want[2])["locked"] and ToolbarScript.TOOL_TIPS.has(kind), "outdoors: %s is locked below its star and has a tip" % kind)
	var in_menu := 0
	for category: Array in ToolbarScript.CATEGORIES:
		if category[0] == "Outdoors":
			in_menu = (category[1] as Array).size()
	check.call(in_menu == 5, "outdoors: the four spaces and the solar roof are in the Outdoors menu")
	check.call(Catalogue.display_name("garden") == "Terrace Garden" and Catalogue.display_name("roof_deck") == "Roof Deck", "outdoors: the garden is named the Terrace Garden")
	check.call(Ghost.ROOM_TEXT.has(Rooms.NOT_OPEN_SKY) and Rooms.NOT_OPEN_SKY != Rooms.NOT_TOP and Rooms.NOT_OPEN_SKY != Rooms.NEEDS_STARS, "outdoors: the ghost words the open-sky refusal, its code is its own")


static func _placement(check: Callable) -> void:
	var t := _tower()
	for kind: String in SPACES:
		check.call(t.rooms.check_place(t.grid, t.floors, kind, 6, 130)["reason"] == Rooms.OK, "placement: %s goes on the top roof (floor 6)" % kind)
		check.call(t.rooms.check_place(t.grid, t.floors, kind, 5, 100)["reason"] == Rooms.OK, "placement: %s goes on the setback, where floor 6 does not reach" % kind)
		check.call(t.rooms.check_place(t.grid, t.floors, kind, 5, 120)["reason"] == Rooms.NOT_OPEN_SKY, "placement: %s is refused where floor 6 covers part of its span" % kind)
		check.call(t.rooms.check_place(t.grid, t.floors, kind, 4, 100)["reason"] == Rooms.NOT_OPEN_SKY, "placement: %s is refused under a whole floor" % kind)
		check.call(t.rooms.check_place(t.grid, t.floors, kind, -3, 100)["reason"] != Rooms.OK, "placement: %s is never below ground" % kind)
	var edge: int = 130 - int(Catalogue.field("roof_deck", "width"))
	check.call(t.rooms.check_place(t.grid, t.floors, "roof_deck", 5, edge)["reason"] == Rooms.OK and t.rooms.check_place(t.grid, t.floors, "roof_deck", 5, edge + 1)["reason"] == Rooms.NOT_OPEN_SKY, "placement: the setback edge is exact, one unit under the upper floor is refused")
	check.call(_put(t, "roof_deck", 6, 130) == Rooms.OK and _put(t, "garden", 6, 146) == Rooms.OK, "placement: several spaces share one roof")
	check.call(_put(t, "playground", 6, 140) == Rooms.OVERLAPS_ROOM, "placement: the usual overlap rule still holds")


static func _closing(check: Callable) -> void:
	for kind: String in SPACES:
		check.call(not Outdoors.is_shut(kind, false, 2) and not Outdoors.is_shut(kind, false, 3), "closing: %s is open in dry spring and summer" % kind)
		check.call(Outdoors.is_shut(kind, true, 2) and Outdoors.is_shut(kind, true, 3), "closing: %s is shut by rain in any quarter" % kind)
		check.call(Outdoors.is_shut(kind, false, 4), "closing: %s is shut in winter (Q4)" % kind)
	check.call(Outdoors.is_shut("pool_deck", false, 1) and not Outdoors.is_shut("playground", false, 1) and not Outdoors.is_shut("roof_deck", false, 1), "closing: only the pool deck also shuts in the cold Q1")
	check.call(not Outdoors.is_shut("office", true, 4) and Outdoors.shut_kinds(false, 2).is_empty(), "closing: a room that is not outdoors is never shut, and nothing is shut in dry Q2")
	check.call(Outdoors.shut_kinds(true, 2).size() == 4 and Outdoors.shut_kinds(false, 4).size() == 4 and Outdoors.shut_kinds(false, 1).size() == 1 and Outdoors.shut_kinds(false, 1)[0] == "pool_deck", "closing: the shut lists for rain, winter and Q1")
	var t := _tower()
	_put(t, "roof_deck", 6, 130)
	_put(t, "pool_deck", 5, 100)
	var deck := TestNewKinds._room(t, "roof_deck")
	var pool := TestNewKinds._room(t, "pool_deck")
	check.call(not t.rooms.is_closed_up(t.grid, deck) and not t.rooms.is_closed_up(t.grid, pool), "closing: open under a dry sky")
	t.rooms.shut_kinds = Outdoors.shut_kinds(true, 2)
	check.call(t.rooms.is_closed_up(t.grid, deck) and t.rooms.is_closed_up(t.grid, pool), "closing: rain closes both")
	t.rooms.shut_kinds = Outdoors.shut_kinds(false, 1)
	check.call(not t.rooms.is_closed_up(t.grid, deck) and t.rooms.is_closed_up(t.grid, pool), "closing: the cold Q1 closes the pool deck and leaves the roof deck open")
	t.rooms.shut_kinds = Outdoors.shut_kinds(false, 2)
	check.call(not t.rooms.is_closed_up(t.grid, pool) and Synergy.others_of(t.grid, t.rooms).size() == 2, "closing: reopens when the weather clears, two open spaces are two synergy sources")
	t.rooms.shut_kinds = Outdoors.shut_kinds(true, 2)
	check.call(Synergy.others_of(t.grid, t.rooms).is_empty(), "closing: a closed space is no synergy source")
	t.rooms.shut_kinds = Outdoors.shut_kinds(false, 2)
	# A neighbour beside the pool deck leaves it open; a room built over it covers it for good.
	check.call(_put(t, "fast_food", 5, 120) == Rooms.OK and not t.rooms.is_closed_up(t.grid, pool), "closing: a neighbour beside the space does not cover it")
	check.call(_put(t, "retail", 6, 100) == Rooms.OK and t.rooms.is_closed_up(t.grid, pool), "closing: a room built over the space covers it")
	check.call(Synergy.others_of(t.grid, t.rooms).size() == 1 and not t.rooms.is_closed_up(t.grid, deck), "closing: a covered space is no source, the roof deck still is")


static func _boosts(check: Callable) -> void:
	var rules := {
		"roof_deck": [["office", Synergy.MOOD, 3], ["restaurant", Synergy.SALES, 6], ["condo", Synergy.MOOD, 2]],
		"garden": [["office", Synergy.MOOD, 2], ["condo", Synergy.MOOD, 3], ["condo", Synergy.CONDO_DEMAND, 8], ["restaurant", Synergy.SALES, 8]],
		"pool_deck": [["hotel_single", Synergy.MOOD, 4], ["hotel_twin", Synergy.MOOD, 4], ["hotel_suite", Synergy.MOOD, 4], ["restaurant", Synergy.SALES, 4]],
		"playground": [["condo", Synergy.MOOD, 4], ["condo", Synergy.CONDO_DEMAND, 10]],
	}
	for kind: String in SPACES:
		var others := [[kind, [20, 100, 16]]]
		for want: Array in rules[kind]:
			check.call(Synergy.total(want[1], want[0], [19, 100, 9], others) == want[2], "boost: %s gives %s %+d %s" % [kind, want[0], want[2], Synergy.EFFECT_NAMES[want[1]]])
		check.call(Synergy.total(Synergy.MOOD, "lobby", [19, 100, 9], others) == 0, "boost: %s does nothing for a lobby" % kind)
	var sibling := [["roof_deck", [20, 100, 16]], ["garden", [20, 120, 16]]]
	check.call(Synergy.mood_delta("office", [18, 100, 9], sibling) == 5, "boost: a deck and a garden add up for an office")
	var yard := [["playground", [20, 100, 12]]]
	check.call(Synergy.mood_delta("condo", [14, 100, 16], yard) == 4 and Synergy.mood_delta("condo", [13, 100, 16], yard) == 0, "boost: the playground reaches 6 floors, no more")
	var pool := [["pool_deck", [20, 100, 20]]]
	check.call(Synergy.mood_delta("hotel_twin", [12, 100, 6], pool) == 4 and Synergy.mood_delta("hotel_twin", [11, 100, 6], pool) == 0, "boost: the pool deck reaches hotels 8 floors down")
	var found := Synergy.preview("playground", [6, 130, 12], [["condo", [5, 100, 16]]])
	check.call(found.size() == 2 and Synergy.text_of(found[0]).begins_with("+4 mood on 1 Condo"), "boost: the ghost shows the playground's lift for a condo")


static func _wiring(check: Callable) -> void:
	# The tower sets the shut list from the weather and the clock every tick.
	var t := _tower()
	_put(t, "pool_deck", 6, 130)
	var pool := TestNewKinds._room(t, "pool_deck")
	t.clock.set_to_tick(300)
	t.step()
	check.call(t.clock.quarter() == 1 and t.rooms.shut_kinds.has("pool_deck") and t.rooms.is_closed_up(t.grid, pool), "wiring: the pool deck is shut on a Q1 tick")
	t.clock.set_to_tick(3 * QUARTER_TICKS + 10)
	t.step()
	check.call(t.clock.quarter() == 4 and t.rooms.shut_kinds.size() == 4 and t.rooms.is_closed_up(t.grid, pool), "wiring: all four are shut in Q4")
	t.clock.set_to_tick(QUARTER_TICKS + 600)
	t.weather.load_ints([0, 0, 0, 0])  # a dry day
	t.step()
	check.call(t.clock.quarter() == 2 and not t.weather.is_raining(t.clock) and t.rooms.shut_kinds.is_empty() and not t.rooms.is_closed_up(t.grid, pool), "wiring: open on a dry Q2 tick")
	t.weather.load_ints([0, 0, 6, 0])  # rain all day
	t.step()
	check.call(t.weather.is_raining(t.clock) and t.rooms.shut_kinds.size() == 4 and t.rooms.is_closed_up(t.grid, pool), "wiring: a rainy tick shuts them")
	# The lift a condo gets is there while the playground is open and gone while it is shut.
	var m := _tower()
	_put(m, "playground", 6, 130)
	_put(m, "condo", 5, 100)
	var condo := TestNewKinds._room(m, "condo")
	var open_delta := Synergy.mood_delta("condo", m.grid.run_of(condo), Synergy.others_of(m.grid, m.rooms))
	m.rooms.shut_kinds = Outdoors.shut_kinds(true, 2)
	var shut_delta := Synergy.mood_delta("condo", m.grid.run_of(condo), Synergy.others_of(m.grid, m.rooms))
	check.call(open_delta == 4 and shut_delta == 0, "wiring: a condo below gets +4 mood while the playground is open, 0 while it is shut (%d, %d)" % [open_delta, shut_delta])


static func _look(check: Callable) -> void:
	for kind: String in SPACES:
		check.call(RoomRecipes.has(kind) and not RoomRecipes.is_placeholder(kind), "look: %s has a classic recipe" % kind)
		check.call(DetailVenues.handles(kind), "look: %s is drawn in the detailed look" % kind)
		var sky_panes := 0
		for shape: Array in RoomRecipes.layout(kind, 128, false, 0)["shapes"]:
			if shape[4] == "window" and int(shape[3]) >= 12:
				sky_panes += 1
		check.call(sky_panes >= 1, "look: the classic %s has open sky (a tall sky pane)" % kind)


static func _save(check: Callable) -> void:
	check.call(TowerSim.SAVE_VERSION >= 56 and Migration.can_migrate(55, 56), "save: version 56 or later with a step from 55")
	check.call(int(Migration.upgrade_step(55, {"version": 55}).get("version", 0)) == 56, "save: the step from 55 reaches 56")
	var a := _tower()
	var b := _tower()
	for tower: TowerSim in [a, b]:
		assert(_put(tower, "roof_deck", 6, 130) == Rooms.OK and _put(tower, "playground", 5, 100) == Rooms.OK, "the outdoor tower builds")
		tower.clock.set_to_tick(0)
		for n in 2600:
			tower.step()
	check.call(a.state_hash() == b.state_hash(), "save: two runs of a day with outdoor spaces agree")
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(a.save()) and copy.state_hash() == a.state_hash(), "save: a tower with outdoor spaces survives save and load")
