extends RefCounted
## Lot size (#621): the Classic, Wide, Tall and Grand lots. Each lot's limits, placement at the new edges and top
## floors, sky lobbies and the landmark on the top floor, express reach on Tall, old saves loading as Classic,
## Classic hashing as before lots existed, determinism on Grand, and no sim file reading the fixed Classic limits.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const Lot := preload("res://scripts/sim/lot.gd")
const Grid := preload("res://scripts/sim/grid.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Wedding := preload("res://scripts/sim/wedding.gd")
const Log := preload("res://scripts/view/message_log.gd")
const Bench := preload("res://tools/bench_tower.gd")
const TestRooms := preload("res://tests/test_rooms.gd")

## Fixed Classic limits that sim code must not read (Grid keeps them for the view until #622).
const BANNED: Array[String] = ["WIDTH_UNITS", "FLOOR_MAX", "FLOOR_COUNT", "is_valid_floor", "floor_to_index", "index_to_floor", "SKY_LOBBY_FLOORS"]


static func _tower(lot_id: int) -> TowerSim:
	var t := TowerSim.new(1, 2000000000, TowerSim.DifficultyScript.DEFAULT, lot_id)
	t.stars = 5
	return t


## Floors 1 to top over columns [left, right], with the ground lobby on floor 1 over the same columns.
static func _column(t: TowerSim, left: int, right: int, top: int) -> void:
	t.floors.build_lobby(t.ledger, 0, 1, left, right, 1)
	for f in range(2, top + 1):
		t.floors.fill_span(f, left, right)


static func run(check: Callable) -> void:
	_limits(check)
	_edges(check)
	_top_floor(check)
	_express_on_tall(check)
	_saves(check)
	_grand_determinism(check)
	_no_fixed_limits(check)


static func _limits(check: Callable) -> void:
	var want := {Lot.CLASSIC: [400, 100, [15, 30, 45, 60, 75, 90]], Lot.WIDE: [600, 100, [15, 30, 45, 60, 75, 90]],
		Lot.TALL: [400, 130, [15, 30, 45, 60, 75, 90, 105, 120]], Lot.GRAND: [600, 130, [15, 30, 45, 60, 75, 90, 105, 120]]}
	for lot_id: int in want:
		var spec: Array = want[lot_id]
		var width: int = spec[0]
		var top: int = spec[1]
		var t := _tower(lot_id)
		var name: String = Lot.NAMES[lot_id]
		check.call(t.lot.id == lot_id and t.grid.lot == t.lot and t.floors.lot == t.lot and t.rooms.lot == t.lot, "lot %s: the tower, grid, floors and rooms share it" % name)
		check.call(t.lot.width == width and t.grid.width == width and t.lot.top == top and t.lot.count == top + 10, "lot %s: %d wide, B10 to %d" % [name, width, top])
		check.call(t.lot.sky_floors == (spec[2] as Array[int]), "lot %s: sky lobby floors %s" % [name, str(t.lot.sky_floors)])
		check.call(t.grid.is_floor(top) and not t.grid.is_floor(top + 1) and t.grid.is_floor(-10) and not t.grid.is_floor(-11) and not t.grid.is_floor(0), "lot %s: floors B10 to the top, no floor 0" % name)
		check.call(t.lot.above(top) == 0 and t.lot.above(top - 1) == top and t.lot.below(-10) == 0 and t.lot.above(-1) == 1, "lot %s: nothing above the top or below B10" % name)
		check.call(t.grid.place(5, top, width - 4, 4) and not t.grid.place(6, top, width - 3, 4) and not t.grid.place(7, top + 1, 0, 4), "lot %s: the grid holds the last column of the top floor and nothing past it" % name)
		check.call(t.floors.check_span(top, width - 1, width - 1)["reason"] != FloorsScript.BAD_FLOOR and t.floors.check_span(top + 1, 0, 0)["reason"] == FloorsScript.BAD_FLOOR, "lot %s: a floor slab may go on the top floor, not above it" % name)
		check.call(t.floors.check_span(1, width - 1, width - 1)["reason"] != FloorsScript.BAD_SPAN and t.floors.check_span(1, width - 1, width)["reason"] == FloorsScript.BAD_SPAN, "lot %s: a floor slab may reach the last column, not past it" % name)
	check.call(not Lot.is_valid(4) and not Lot.is_valid(-1) and Lot.new(9).id == Lot.CLASSIC, "an unknown lot is refused, and builds Classic")
	var odd := TowerSim.new(1, 1000, TowerSim.DifficultyScript.DEFAULT, 7)
	check.call(odd.lot.id == Lot.CLASSIC and odd.grid.width == 400, "a tower asked for an unknown lot stands on Classic")


static func _edges(check: Callable) -> void:
	var w: int = CatalogueScript.field("office", "width")
	for lot_id: int in [Lot.CLASSIC, Lot.WIDE, Lot.GRAND]:
		var t := _tower(lot_id)
		var name: String = Lot.NAMES[lot_id]
		_column(t, 0, t.lot.width - 1, 3)
		check.call(t.rooms.check_place(t.grid, t.floors, "office", 2, t.lot.width - w)["reason"] == RoomsScript.OK, "lot %s: an office fits against the right edge" % name)
		check.call(t.rooms.check_place(t.grid, t.floors, "office", 2, t.lot.width - w + 1)["reason"] == RoomsScript.OFF_TOWER, "lot %s: an office past the right edge is off the tower" % name)
		check.call((t.rooms.check_place(t.grid, t.floors, "office", 2, 500)["reason"] == RoomsScript.OK) == (t.lot.width == 600), "lot %s: column 500 is on the lot only when it is 600 wide" % name)
		# The metro station spans the whole floor of the lot (#361).
		for f in range(-1, -3, -1):
			t.floors.fill_span(f, 0, t.lot.width - 1)
		check.call(t.rooms.width_of("metro") == t.lot.width and TestRooms._room(t, CatalogueScript.IDS.find("metro"), -2, 0) == RoomsScript.OK, "lot %s: the metro station places" % name)
		var station := t.grid.run_of(t.grid.cell_at(-2, 0))
		check.call(station == ([-2, 0, t.lot.width] as Array[int]), "lot %s: the metro station spans the whole floor (%s)" % [name, str(station)])


static func _top_floor(check: Callable) -> void:
	for lot_id: int in [Lot.CLASSIC, Lot.TALL]:
		var t := _tower(lot_id)
		var name: String = Lot.NAMES[lot_id]
		var top := t.lot.top
		_column(t, 100, 131, top)
		var low := t.rooms.check_place(t.grid, t.floors, "cathedral", top - 1, 100)
		check.call(low["reason"] == RoomsScript.NOT_TOP_FLOOR, "lot %s: the cathedral is refused below the top floor (%d)" % [name, low["reason"]])
		if top != 100:
			check.call(t.rooms.check_place(t.grid, t.floors, "cathedral", 100, 100)["reason"] == RoomsScript.NOT_TOP_FLOOR, "lot %s: floor 100 is no landmark floor" % name)
		check.call(TestRooms._room(t, CatalogueScript.IDS.find("cathedral"), top, 100) == RoomsScript.OK, "lot %s: the cathedral places on floor %d" % [name, top])
		# A two-floor room cannot put its upper half above the top floor; stairs cannot leave it.
		check.call(t.rooms.check_place(t.grid, t.floors, "movie_theatre", top, 100)["reason"] == RoomsScript.BAD_FLOOR, "lot %s: a two-floor room cannot rise above the top" % name)
		check.call(TestRooms._send(t, Command.PLACE_STAIRS, [top, 110] as Array[int]) == RoomsScript.BAD_FLOOR, "lot %s: stairs cannot leave the top floor" % name)
		# A shaft needs a floor above its top stop for the machine room, so it stops a floor short of the top.
		var local := CatalogueScript.IDS.find("local_shaft")
		check.call(TestRooms._send(t, Command.PLACE_SHAFT, [local, top - 5, top, 120] as Array[int]) == RoomsScript.NO_MACHINE_ROOM, "lot %s: no shaft stop on the top floor" % name)
		check.call(TestRooms._send(t, Command.PLACE_SHAFT, [local, top - 5, top - 1, 120] as Array[int]) == RoomsScript.OK, "lot %s: a shaft may stop a floor below the top" % name)
		check.call(RoomsScript.machine_floors(t.lot, top - 5, top - 1) == ([top - 6, top] as Array[int]), "lot %s: its machine room is on the top floor" % name)
		check.call(TowerSim.ThreatScript.blast_range(t.lot, top) == ([top - 2, top] as Array[int]), "lot %s: a blast stops at the top floor" % name)
	# The top rank is labelled with the lot (#621): Classic as before, a bigger lot by name.
	var messages := Messages.new()
	var wedding := Wedding.new()
	wedding._arrived = Wedding.MIN_GUESTS
	wedding._finish(messages, 5, false, Lot.TALL)
	var done: Array[int] = messages.entry(messages.count() - 1)
	check.call(wedding.top_rank() and done[1] == Messages.WEDDING_DONE and done[3] == 2 * Lot.TALL, "the top rank records the lot")
	check.call(Log.describe(Messages.WEDDING_DONE, 300, done[3]).contains("top rank (Tall)"), "the top rank on Tall says so")
	check.call(not Log.describe(Messages.WEDDING_DONE, 300, 0).contains("("), "the top rank on Classic reads as before")
	check.call(Log.describe(Messages.WEDDING_DONE, 300, 1 + 2 * Lot.GRAND).contains("(Grand) (cheats were used)"), "the lot and the cheats are both named")


static func _express_on_tall(check: Callable) -> void:
	var t := _tower(Lot.TALL)
	_column(t, 100, 131, 130)
	t.floors.build_lobby(t.ledger, 0, 120, 100, 131, 1, t.grid)
	check.call(t.floors.is_lobby_floor(120), "Tall: floor 120 takes a sky lobby")
	var express := CatalogueScript.IDS.find("express_shaft")
	var local := CatalogueScript.IDS.find("local_shaft")
	check.call(TestRooms._send(t, Command.PLACE_SHAFT, [express, 1, 120, 104] as Array[int]) == RoomsScript.OK, "Tall: an express shaft runs from the lobby to the highest sky lobby")
	check.call(TestRooms._send(t, Command.PLACE_SHAFT, [local, 120, 129, 112] as Array[int]) == RoomsScript.OK, "Tall: a local shaft serves 120 to 129")
	check.call(TestRooms._send(t, Command.PLACE_SHAFT, [local, 90, 120, 120] as Array[int]) == RoomsScript.MAX_SHAFT_FLOORS, "Tall: a local shaft still spans at most 30 floors")
	var r := RoutesScript.find(t.floors, t.rooms, t.grid, 1, 104, 125, 112)
	var rides: Array = (r["legs"] as Array).filter(func(l: Dictionary) -> bool: return l["kind"] == RoutesScript.ELEVATOR)
	check.call(r["reason"] == RoutesScript.OK and rides.size() == 2, "Tall: floor 125 is reached from the lobby with one transfer at 120 (reason %d, %d rides)" % [r["reason"], rides.size()])
	var classic := _tower(Lot.CLASSIC)
	_column(classic, 100, 131, 100)
	check.call(TestRooms._send(classic, Command.PLACE_SHAFT, [express, 1, 120, 104] as Array[int]) == RoomsScript.BAD_FLOOR, "Classic: no shaft reaches floor 120")


static func _saves(check: Callable) -> void:
	# Classic hashes as before lots existed: the lot adds nothing to it, and the default tower is Classic.
	var plain := TowerSim.new(3)
	var classic := TowerSim.new(3, TowerSim.LedgerScript.DEFAULT_STARTING_FUNDS, TowerSim.DifficultyScript.DEFAULT, Lot.CLASSIC)
	var wide := TowerSim.new(3, TowerSim.LedgerScript.DEFAULT_STARTING_FUNDS, TowerSim.DifficultyScript.DEFAULT, Lot.WIDE)
	check.call(plain.lot.id == Lot.CLASSIC and plain.state_hash() == classic.state_hash(), "a default tower is Classic and hashes the same")
	check.call(wide.state_hash() != classic.state_hash(), "a Wide tower hashes apart from a Classic one")
	var c := Bench.build(11, 60, 2)
	for _n in 60:
		c.step()
	var classic_hash := c.state_hash()
	var data := c.save()
	check.call(int(data["lot"]) == Lot.CLASSIC, "a Classic save records its lot")
	# A save from before #621 (v70, no lot) loads as Classic, into any tower, to the same hash.
	var old: Dictionary = data.duplicate(true)
	old.erase("lot")
	old["version"] = 70
	var into := TowerSim.new(0, 1000, TowerSim.DifficultyScript.DEFAULT, Lot.GRAND)
	check.call(into.load_state(old), "a v70 save loads")
	check.call(into.lot.id == Lot.CLASSIC and into.grid.width == 400 and into.floors.lot.top == 100 and into.rooms.lot == into.lot, "a v70 save loads as Classic, even into a Grand tower")
	check.call(into.state_hash() == classic_hash, "a v70 save loads to the Classic hash")
	check.call(int(Migration.upgrade_step(70, old)["lot"]) == Lot.CLASSIC, "the v70 step adds the Classic lot")
	var stamped: Dictionary = data.duplicate(true)
	stamped["version"] = 70
	stamped["lot"] = Lot.TALL
	check.call(int(Migration.upgrade_step(70, stamped)["lot"]) == Lot.TALL, "the v70 step keeps a lot already there (idempotent)")
	var bad: Dictionary = data.duplicate(true)
	bad["lot"] = 9
	var refused := TowerSim.new(0)
	var before := refused.state_hash()
	check.call(not refused.load_state(bad) and refused.state_hash() == before, "a save with an unknown lot is refused and changes nothing")
	# Each bigger lot saves and loads round trip with a stable hash, and a load takes the saved lot.
	var w: int = CatalogueScript.field("office", "width")
	for lot_id: int in [Lot.WIDE, Lot.TALL, Lot.GRAND]:
		var t := _tower(lot_id)
		var name: String = Lot.NAMES[lot_id]
		_column(t, 0, t.lot.width - 1, t.lot.top)
		var placed := TestRooms._room(t, CatalogueScript.IDS.find("office"), t.lot.top, t.lot.width - w)
		var saved := t.save()
		var back := TowerSim.new(0)
		check.call(placed == RoomsScript.OK and back.load_state(saved) and back.lot.id == lot_id and back.grid.width == t.lot.width, "lot %s: a save loads onto its own lot" % name)
		check.call(back.state_hash() == t.state_hash() and back.save() == saved, "lot %s: the round trip keeps the hash and the save" % name)
		check.call(back.grid.cell_at(t.lot.top, t.lot.width - 1) != Grid.EMPTY, "lot %s: a room at the top floor's last column comes back" % name)


## Two Grand towers from one seed run alike, and a save taken midway resumes to the same state.
static func _grand_determinism(check: Callable) -> void:
	var a := Bench.build(21, 500, 4, Lot.GRAND)
	var b := Bench.build(21, 500, 4, Lot.GRAND)
	check.call(a.lot.id == Lot.GRAND and a.grid.cell_at(3, 550) != Grid.EMPTY, "Grand: the bench tower fills the wider floors (%d offices)" % Bench.office_count(a))
	for _n in 120:
		a.step()
		b.step()
	check.call(a.state_hash() == b.state_hash(), "Grand: one seed gives one state")
	var resumed := TowerSim.new(0)
	check.call(resumed.load_state(a.save()), "Grand: a midway save loads")
	for _n in 120:
		a.step()
		resumed.step()
	check.call(a.state_hash() == resumed.state_hash() and a.people.count() > 0, "Grand: a loaded tower runs on exactly as the original (%d people)" % a.people.count())


## No sim file but grid.gd and lot.gd names the fixed Classic limits: every limit comes from the lot.
static func _no_fixed_limits(check: Callable) -> void:
	var dir := "res://scripts/sim/"
	var found: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".gd") or file == "grid.gd" or file == "lot.gd":
			continue
		var text := FileAccess.get_file_as_string(dir + file)
		for banned: String in BANNED:
			if text.contains(banned):
				found.append("%s: %s" % [file, banned])
	check.call(found.is_empty(), "no sim file reads a fixed Classic limit: %s" % ", ".join(found))
