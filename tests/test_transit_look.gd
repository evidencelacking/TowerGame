extends RefCounted
## People and cars arriving by transit (#382): the view's walkers off the metro and its cars at the parking ramp
## are a pure function of the sim's day tick and layout. Checked here: nothing without a station or ramp, a
## station the lobby cannot reach has no trains, walkers appear on the platform floor between the stairs and the
## platform, cars drive down the ramp column and their drivers walk to the stairs, two looks agree tick for
## tick, drawing changes nothing in the sim (the state hash), and both graphics styles draw a car.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const TransitLook := preload("res://scripts/view/transit_look.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const Style := preload("res://scripts/view/graphics_style.gd")
const Detailed := preload("res://scripts/view/graphics_detailed.gd")

const DAY_TICKS := 2550
const NO_SHAFTS: Array[Dictionary] = []


## Counts what a style draws.
class Tally:
	extends RefCounted
	var rects: int = 0
	var colours: Dictionary = {}

	func draw_rect(_rect: Variant, colour: Color, _filled: bool = true, _width: float = -1.0) -> void:
		rects += 1
		colours[colour] = true


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


## A lobby and a metro station on B1 at columns 100 to 131, with stairs down to it from the lobby when linked.
static func _metro_tower(linked: bool) -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	_put(t, "metro", -1, 100)
	if linked:
		t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, -1, 100)
	t.refresh_reach()
	return t


## A lobby, a ramp on B1 at columns 140 to 143, a space beside it at 144 and stairs down to B1 at column 156.
static func _parking_tower() -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	_put(t, "parking_ramp", -1, 140)
	_put(t, "parking_space", -1, 144)
	t.floors.fill_span(-1, 148, 163)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, -1, 156)
	t.refresh_reach()
	return t


## Everything drawn over a whole day, one list per tick.
static func _day(t: TowerSim) -> Array:
	var look := TransitLook.new()
	var days: Array = []
	for i: int in DAY_TICKS:
		t.step()
		days.append(look.scene(t, NO_SHAFTS, Rect2()))
	return days


static func run(check: Callable) -> void:
	var empty := TowerSim.new(42, 1000000000)
	empty.floors.build_lobby(empty.ledger, 0, 1, 100, 163, 2)
	check.call(TransitLook.new().scene(empty, NO_SHAFTS, Rect2()).is_empty(), "transit look: a tower with no station or ramp shows nothing")

	# A station nobody can reach has no trains.
	var cut_total := 0
	for items: Array in _day(_metro_tower(false)):
		cut_total += items.size()
	check.call(cut_total == 0, "transit look: a station the lobby cannot reach shows nobody (%d)" % cut_total)

	# A linked station: walkers on B1 between the stairs and the platform.
	var metro := _metro_tower(true)
	var metro_day := _day(metro)
	var feet := (VC.floor_to_row(-1) + 1) * VC.CELL_H - 3
	var walkers := 0
	var others := 0
	var off_floor := 0
	var out_of_range := 0
	var busiest := 0
	for items: Array in metro_day:
		var here := 0
		for item: Dictionary in items:
			if item["k"] != "w":
				others += 1
				continue
			here += 1
			if item["feet"] != feet:
				off_floor += 1
			if (item["x"] as int) < 100 * VC.CELL_W or (item["x"] as int) > 132 * VC.CELL_W:
				out_of_range += 1
		walkers += here
		busiest = maxi(busiest, here)
	check.call(walkers > 0, "transit look: walkers cross the platform in a day (%d tick-figures)" % walkers)
	check.call(off_floor == 0 and out_of_range == 0, "transit look: they stay on the station floor between the stairs and the platform (%d off, %d out)" % [off_floor, out_of_range])
	check.call(others == 0 and busiest <= 20, "transit look: no cars without parking, and a few walkers at a time (%d, busiest %d)" % [others, busiest])

	# Parking: down the ramp column, along B1 to the space, a driver on foot to the stairs.
	var parking := _parking_tower()
	var parking_day := _day(parking)
	var cars := 0
	var drivers := 0
	var deepest := 0
	var street_feet := 100 * VC.CELL_H - 1
	var ramp_x := (140 * 2 + int(Catalogue.field("parking_ramp", "width"))) * VC.CELL_W / 2
	var in_column := false
	var driver_bounds := true
	for items: Array in parking_day:
		for item: Dictionary in items:
			if item["k"] == "c":
				cars += 1
				deepest = maxi(deepest, item["feet"])
				if (item["feet"] as int) > street_feet and (item["feet"] as int) < feet and item["x"] == ramp_x:
					in_column = true
			else:
				drivers += 1
				if item["feet"] != feet or (item["x"] as int) < 140 * VC.CELL_W or (item["x"] as int) > 158 * VC.CELL_W:
					driver_bounds = false
	check.call(cars > 0 and deepest == feet, "transit look: cars drive in and down to the parking floor (%d, deepest %d vs %d)" % [cars, deepest, feet])
	check.call(in_column, "transit look: a car goes down the ramp column")
	check.call(drivers > 0 and driver_bounds, "transit look: a driver walks between the space and the stairs (%d)" % drivers)

	# Deterministic: a second tower of the same seed draws the same day, and drawing leaves the sim alone.
	check.call(str(_day(_parking_tower())) == str(parking_day), "transit look: the same sim draws the same day")
	var quiet := _parking_tower()
	for i: int in DAY_TICKS:
		quiet.step()
	check.call(quiet.state_hash() == parking.state_hash(), "transit look: drawing the scene leaves the sim's state hash unchanged")

	# Culling keeps only what is inside the area.
	var look := TransitLook.new()
	var kept := 0
	var all := 0
	for i: int in 1200:
		parking.step()
		kept += look.scene(parking, NO_SHAFTS, Rect2(0, 0, 8, 8)).size()
		all += look.scene(parking, NO_SHAFTS, Rect2()).size()
	check.call(kept == 0 and all > 0, "transit look: nothing outside the area is built (%d kept of %d)" % [kept, all])

	# Both graphics styles draw a car: more than a few rects, and not the same picture.
	var classic := Tally.new()
	var detailed := Tally.new()
	Style.new().road_car(classic, 100, 200, Color(0.8, 0.2, 0.2), 1, 3)
	Detailed.new().road_car(detailed, 100, 200, Color(0.8, 0.2, 0.2), 1, 3)
	check.call(classic.rects >= 6 and detailed.rects >= 6 and classic.rects != detailed.rects, "transit look: Classic and Detailed each draw a car of their own (%d, %d rects)" % [classic.rects, detailed.rects])
