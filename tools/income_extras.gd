extends SceneTree
## Yearly income of a small showcase tower with a helipad, a hospital chain and a movie theatre (#586): the per-day
## sources that Ledger.DAILY_INCOME_PERCENT scales. Prints the year's ledger totals by kind and room kind. Run:
##   --script res://tools/income_extras.gd
## Compare against a run with Ledger.DAILY_INCOME_PERCENT set to 100 to see the unscaled figures.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")
const Clock := preload("res://scripts/sim/clock.gd")

const DAY_TICKS := 2550


func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


func _init() -> void:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	for f in range(3, 12):
		t.floors.fill_span(f, 100, 199)
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 11, 100)
	t.rooms.add_car(t.ledger, 0, 3, t.rooms._shaft_base(t.rooms.link_at(1, 100)), 1)
	t.stars = 3
	var placed: Array[int] = [
		_put(t, "emergency_room", 3, 110), _put(t, "operating_room", 5, 110), _put(t, "imaging", 4, 110),
		_put(t, "patient_ward", 6, 110), _put(t, "movie_theatre", 3, 150), _put(t, "office", 7, 110),
		_put(t, "helipad", 11, 130),
	]
	print("PLACED|%s" % str(placed))
	t.step()
	var theatre := 0
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "movie_theatre":
			theatre = id
	var args: Array[int] = [theatre, 2]
	t.enqueue(TowerSim.Command.make(t.tick + 1, TowerSim.Command.CHOOSE_FILM, args))
	var start := t.ledger.balance
	var first := t.ledger.lines.size()
	for _i in Clock.DAYS_PER_YEAR * DAY_TICKS:
		t.step()
	var by_kind: Dictionary = {}
	for n in range(first, t.ledger.lines.size()):
		var line: Array = t.ledger.lines[n]
		var room := "-"
		if t.rooms.has_room(line[3]):
			room = t.rooms.kind_of(line[3])
		var key := "%d:%s" % [line[2], room]
		by_kind[key] = int(by_kind.get(key, 0)) + int(line[1])
	print("NET|%d" % (t.ledger.balance - start))
	print("KINDS|%s" % str(by_kind))
	quit(0)
