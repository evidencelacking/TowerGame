extends RefCounted
## People and cars arriving by transit (#382). View only: it reads the sim and changes nothing. Everything
## shown is a pure function of the sim's day tick, day of week and layout, so a given tick looks the same
## on every run; the only state kept between frames is a cache of where things stand.
##
## Metro: the sim's twelve trains a day (Clock.train_tick, #361) reach the platform, which spans the whole floor. A
## train comes out of the tunnel mouth at one edge (alternating sides), brakes in to stop beside the middle stairs or
## elevator, stands with its doors open, then pulls away through the mouth at the other edge. How many step off follows
## the sim's own metro visitor figures for the period (Commerce.metro_visitors_for), and they walk to the nearest
## elevator or stairs on the platform's floor; half as many walk the other way to catch the train. Only a station
## the lobby reaches (not cut off, not burnt out) has trains.
##
## Parking: a car may be due every CAR_SLOT ticks, more often as working spaces are added and by the hour
## (in at the start of the day, out in the evening). It drives along the street to the ramp column, down
## the column to a working space's floor, along that floor to its space, and parks; its driver then walks
## to the nearest elevator or stairs. A leaving driver walks from the core to the space, and the car goes
## back out. The parked cars drawn in the spaces are room art: a moving car ends and starts on top of one.

const VC := preload("res://scripts/view/view_consts.gd")
const ParkingScript := preload("res://scripts/sim/parking.gd")
const CommerceScript := preload("res://scripts/sim/commerce.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")

const DAY_TICKS := ClockScript.DAY_TICKS  ## The ticks in a day: the sum of the clock's six periods.
const TRAIN_W := 160  ## Pixels long a train is drawn.
const MOUTH_W := 48  ## Pixels of platform each end that belong to the tunnel mouth: no train stops there.
const BRAKE_TICKS := 24  ## Ticks a train takes to brake from the tunnel mouth to its stop.
const DWELL_TICKS := 60  ## Ticks it stands at the platform, doors open for most of them.
const AWAY_TICKS := 24  ## Ticks it takes to pull away to the far mouth.
const DOOR_TICKS := 6  ## Ticks the doors take to open or shut.
const DOOR_MAX := 4  ## The widest the doors stand open (pixels each side).
const WALK_PX := 6  ## Pixels a walker moves per tick.
const STAGGER := 3  ## Ticks between walkers stepping off one train.
const MAX_WALKERS := 8
const METRO_KINDS: Array[String] = ["fast_food", "restaurant", "retail"]
const CAR_SLOT := 24  ## A car may be due every this many ticks.
const CAR_BACK := 10  ## Slots looked back for a car still on its way (a trip lasts under CAR_BACK * CAR_SLOT ticks).
const DRIVE_PX := 8  ## Pixels a car drives per tick.
const RAMP_PX := 6  ## Pixels a car descends the ramp column per tick.
const STREET_RUN := 72  ## Pixels of street a car drives before the ramp.
const CAR_W := 26  ## Pixels wide a car is drawn (the style paints it from its left edge).
## Per period (1 to 6): the percent of slots with a car (at six or more spaces) and the percent of those arriving.
const CAR_CHANCE: Array[int] = [90, 60, 55, 55, 85, 30]
const CAR_ARRIVING: Array[int] = [100, 80, 50, 50, 8, 25]

var _key: Array = []
var _starts: Array[int] = []
var _metros: Array[Dictionary] = []  ## {"id", "floor", "x0", "x1"} per metro station.
var _spaces: Array[Dictionary] = []  ## {"id", "floor", "cx"} per working space on a floor with a ramp.
var _ramp_cx: int = 0
var _cores: Array[Array] = []  ## [lowest floor, highest floor, centre px]: a stop for a shaft, a link's two floors for stairs.
var _targets: Dictionary = {}  ## Floor -> PackedInt32Array of core centres on it.
var _wanted: bool = false  ## The tower has a metro or a working parking space.


func _init() -> void:
	var at := 0
	for i: int in ClockScript.PERIODS:
		_starts.append(at)
		at += ClockScript.period_ticks(i)


## Walkers and cars to draw this tick, as dictionaries. A walker is {"k": "w", "x", "feet", "dir", "id",
## "walk"} (x is the centre), a car {"k": "c", "x", "feet", "dir", "id"} (x is the centre). area culls (an
## empty rect keeps all).
func scene(tower: Object, shafts: Array[Dictionary], area: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_refresh(tower, shafts)
	if not _wanted:
		return out
	var dt: int = _starts[tower.clock.period() - 1] + tower.clock.ticks_in_period()
	var day: int = tower.clock.day_of_week()
	var day_tick: int = tower.clock.tick_of_day()
	for m: Dictionary in _metros:
		if tower.rooms.is_cut_off(m["id"]) or tower.rooms.is_charred(m["id"]):
			continue
		_metro_scene(out, m, day_tick, day, area)
	if not _spaces.is_empty():
		_car_scene(out, dt, day, area)
	return out


func _refresh(tower: Object, shafts: Array[Dictionary]) -> void:
	var key: Array = [tower.grid.revision, tower.rooms.links.revision, tower.rooms.route_revision, tower.rooms.shaft_ids(), shafts.size()]
	if key == _key:
		return
	_key = key
	_metros.clear()
	_spaces.clear()
	_cores.clear()
	_targets.clear()
	var ramps: Dictionary = {}  ## Floor -> true, for the floors the ramp column reaches.
	_ramp_cx = 0
	var space_ids: Array[int] = []
	for id: int in tower.rooms.room_ids():
		var kind: String = tower.rooms.kind_of(id)
		if kind == "metro":
			var run: Array[int] = tower.grid.run_of(id)
			if not run.is_empty():
				_metros.append({"id": id, "floor": run[0], "x0": run[1] * VC.CELL_W, "x1": (run[1] + run[2]) * VC.CELL_W})
		elif kind == ParkingScript.RAMP_KIND:
			var run: Array[int] = tower.grid.run_of(id)
			if not run.is_empty():
				ramps[run[0]] = true
				_ramp_cx = (run[1] * 2 + run[2]) * VC.CELL_W / 2
		elif kind == ParkingScript.SPACE_KIND:
			space_ids.append(id)
		elif kind == "stairs" or kind == "escalator":
			var link: Array[int] = tower.rooms.run_of(tower.grid, id)
			if not link.is_empty():
				_cores.append([link[0], RoomsScript.floor_above(link[0]), (link[1] * 2 + link[2]) * VC.CELL_W / 2])
	for shaft: Dictionary in shafts:
		for floor_number: int in shaft["stops"]:
			_cores.append([floor_number, floor_number, ((shaft["x"] as int) * 2 + (shaft["width"] as int)) * VC.CELL_W / 2])
	if not ramps.is_empty():
		var working := ParkingScript.working_ids(tower.rooms, tower.grid)
		for id: int in space_ids:
			var run: Array[int] = tower.grid.run_of(id)
			if working.has(id) and not run.is_empty() and ramps.has(run[0]):
				_spaces.append({"id": id, "floor": run[0], "cx": (run[1] * 2 + run[2]) * VC.CELL_W / 2})
	_wanted = not _metros.is_empty() or not _spaces.is_empty()


## The centres of the elevators and stairs that serve a floor.
func _cores_on(floor_number: int) -> PackedInt32Array:
	if _targets.has(floor_number):
		return _targets[floor_number]
	var found := PackedInt32Array()
	for core: Array in _cores:
		if floor_number >= (core[0] as int) and floor_number <= (core[1] as int):
			found.append(core[2])
	_targets[floor_number] = found
	return found


## The core nearest x, or with pick 1 the second nearest when it is not much farther; -1 when there is none.
static func _nearest(cores: PackedInt32Array, x: int, pick: int) -> int:
	if cores.is_empty():
		return -1
	var best := -1
	var second := -1
	for c: int in cores:
		if best < 0 or absi(c - x) < absi(best - x):
			second = best
			best = c
		elif second < 0 or absi(c - x) < absi(second - x):
			second = c
	if pick == 1 and second >= 0 and absi(second - x) < absi(best - x) + 120:
		return second
	return best


static func _hash(a: int, b: int, c: int, d: int) -> int:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (d * 2654435761)
	h = ((h ^ (h >> 15)) * 2246822519) & 0x7fffffff
	return (h ^ (h >> 13)) & 0x7fffffff


func _period_of(day_tick: int) -> int:
	var period := 1
	for i: int in ClockScript.PERIODS:
		if day_tick >= _starts[i]:
			period = i + 1
	return period


static func _feet(floor_number: int) -> int:
	return (VC.floor_to_row(floor_number) + 1) * VC.CELL_H - 3


static func _near(area: Rect2, x: int, feet: int) -> bool:
	return area.size == Vector2.ZERO or area.has_point(Vector2(x, feet - 8))


func _walker(out: Array[Dictionary], area: Rect2, x: int, feet: int, dir: int, id: int, el: int) -> void:
	if _near(area, x, feet):
		out.append({"k": "w", "x": x, "feet": feet, "dir": dir, "id": id, "walk": el & 3})


# ---------------------------------------------------------------- metro

func _wave_size(period: int, day: int) -> int:
	var visitors := 0
	for kind: String in METRO_KINDS:
		visitors += CommerceScript.metro_visitors_for(kind, period, day)
	return clampi(visitors / 3, 0, MAX_WALKERS)


## Where the train that stops for platform m halts (its left edge): centred on the middle of the stairs and elevators
## on the floor, else on the platform, and kept clear of the tunnel mouths.
static func stop_left(m: Dictionary, cores: PackedInt32Array) -> int:
	var x0: int = m["x0"]
	var x1: int = m["x1"]
	var centre := (x0 + x1) / 2
	if not cores.is_empty():
		var sorted := Array(cores)
		sorted.sort()
		centre = sorted[sorted.size() / 2]
	return clampi(centre - TRAIN_W / 2, x0 + MOUTH_W, maxi(x1 - MOUTH_W - TRAIN_W, x0 + MOUTH_W))


## A train el ticks after it stopped (negative while it brakes in), or an empty dictionary when it is not on the
## platform. dir is 1 for one that came in from the left mouth, -1 from the right. {"x" left edge, "open" how far
## the doors stand open (0 to DOOR_MAX)}. A pure function of its arguments.
static func train_pose(el: int, stop: int, dir: int, x0: int, x1: int) -> Dictionary:
	if el < -BRAKE_TICKS or el >= DWELL_TICKS + AWAY_TICKS:
		return {}
	var from_x := x0 - TRAIN_W if dir > 0 else x1
	var to_x := x1 if dir > 0 else x0 - TRAIN_W
	if el < 0:  # braking: fast at first, slowing to a stop
		var left := -el
		var span := stop - from_x
		return {"x": stop - span * (left * left) / (BRAKE_TICKS * BRAKE_TICKS), "open": 0}
	if el < DWELL_TICKS:
		var wide := mini(mini(el, DWELL_TICKS - 1 - el), DOOR_TICKS)
		return {"x": stop, "open": DOOR_MAX * wide / DOOR_TICKS}
	var gone := el - DWELL_TICKS + 1  # pulling away: slow at first, then faster
	return {"x": stop + (to_x - stop) * (gone * gone) / (AWAY_TICKS * AWAY_TICKS), "open": 0}


func _metro_scene(out: Array[Dictionary], m: Dictionary, day_tick: int, day: int, area: Rect2) -> void:
	var floor_number: int = m["floor"]
	var cores := _cores_on(floor_number)
	var feet := _feet(floor_number)
	var stop := stop_left(m, cores)
	for n: int in ClockScript.TRAINS_PER_DAY:
		for lap: int in (2 if n == 0 else 1):  # the first train of the next day brakes in before this one ends
			var start := ClockScript.train_tick(n) + lap * DAY_TICKS
			var el := day_tick - start
			if el < -BRAKE_TICKS - 200 or el >= DWELL_TICKS + AWAY_TICKS + 200:
				continue
			var dir := 1 if n % 2 == 0 else -1
			var pose := train_pose(el, stop, dir, m["x0"], m["x1"])
			if not pose.is_empty() and (area.size == Vector2.ZERO or area.intersects(Rect2(pose["x"], feet - 30, TRAIN_W, 30))):
				out.append({"k": "t", "x": pose["x"], "feet": feet, "dir": dir, "id": n, "open": pose["open"]})
			if not cores.is_empty():
				_platform_walkers(out, m, cores, el, n, stop, feet, day, area)


## The walkers one train brings and takes: el_now is the ticks since it stopped.
func _platform_walkers(out: Array[Dictionary], m: Dictionary, cores: PackedInt32Array, el_now: int, n: int, stop: int, feet: int, day: int, area: Rect2) -> void:
	var count := _wave_size(_period_of(ClockScript.train_tick(n)), day)
	var reach := TRAIN_W - 24
	for j: int in count:  # step off the train
		var el := el_now - j * STAGGER
		if el < 0:
			continue
		var h := _hash(n, j, m["id"], day)
		var from_x := stop + 12 + (h >> 3) % reach
		var to_x := _nearest(cores, from_x, h & 1)
		var steps := absi(to_x - from_x) / WALK_PX
		if el < steps:
			var dir := 1 if to_x >= from_x else -1
			_walker(out, area, from_x + dir * el * WALK_PX, feet, dir, h, el)
	for j: int in count / 2:  # walk to the platform to catch it
		var h := _hash(n, j + 50, m["id"], day)
		var to_x := stop + 12 + (h >> 3) % reach
		var from_x := _nearest(cores, to_x, h & 1)
		var steps := absi(to_x - from_x) / WALK_PX
		var el := el_now + STAGGER * j + steps  # arrives as the train does
		if el >= 0 and el < steps:
			var dir := 1 if to_x >= from_x else -1
			_walker(out, area, from_x + dir * el * WALK_PX, feet, dir, h, el)


# ---------------------------------------------------------------- parking

func _car_scene(out: Array[Dictionary], dt: int, day: int, area: Rect2) -> void:
	var now := dt / CAR_SLOT
	var street_feet := GridScript.FLOOR_MAX * VC.CELL_H - 1
	for slot: int in range(now - CAR_BACK + 1, now + 1):
		if slot < 0:
			continue
		var start := slot * CAR_SLOT
		var h := _hash(slot, 7, 0, day)
		var period := _period_of(start)
		if h % 100 >= CAR_CHANCE[period - 1] * mini(_spaces.size(), 6) / 6:
			continue
		var space: Dictionary = _spaces[(h >> 8) % _spaces.size()]
		var arriving := (h >> 16) % 100 < CAR_ARRIVING[period - 1]
		_trip(out, area, dt - start, h, space, arriving, street_feet)


## One car trip at el ticks in: a car arriving (drives in, parks, the driver walks away) or leaving (the
## driver walks to it, it drives out).
func _trip(out: Array[Dictionary], area: Rect2, el: int, h: int, space: Dictionary, arriving: bool, street_feet: int) -> void:
	var space_cx: int = space["cx"]
	var floor_feet := _feet(space["floor"])
	var dy := maxi(floor_feet - street_feet, 0)
	var sdir := 1 if (h >> 4) & 1 == 0 else -1  ## The way the car drives along the street to the ramp.
	var fdist := absi(space_cx - _ramp_cx)
	var fdir := 1 if space_cx >= _ramp_cx else -1
	var t1 := STREET_RUN / DRIVE_PX
	var t2 := (dy + RAMP_PX - 1) / RAMP_PX
	var t3 := (fdist + DRIVE_PX - 1) / DRIVE_PX
	var core := _nearest(_cores_on(space["floor"]), space_cx, 0)
	var t4 := (absi(core - space_cx) + WALK_PX - 1) / WALK_PX if core >= 0 else 0
	var drive := t1 + t2 + t3
	var c := -1  ## Where on the car's path (0 to drive) the car is, or -1 when it is parked or gone.
	var w := -1  ## Ticks into the driver's walk from the car to the core, or -1.
	if arriving:
		if el < drive:
			c = el
		elif el < drive + t4:
			w = el - drive
	elif el < t4:
		w = t4 - 1 - el  # the walk the other way: counts down
	elif el < t4 + drive:
		c = drive - 1 - (el - t4)
	if c >= 0:
		var x := _ramp_cx
		var feet := street_feet
		var dir := sdir
		if c < t1:
			x = _ramp_cx - sdir * STREET_RUN + sdir * c * DRIVE_PX
		elif c < t1 + t2:
			feet = street_feet + mini((c - t1) * RAMP_PX, dy)
		else:
			x = _ramp_cx + fdir * mini((c - t1 - t2) * DRIVE_PX, fdist)
			feet = floor_feet
			dir = fdir
		if not arriving:
			dir = -dir
		if _near(area, x, feet):
			out.append({"k": "c", "x": x, "feet": feet, "dir": dir, "id": h})
	elif w >= 0 and core >= 0:
		var wdir := 1 if core >= space_cx else -1
		var x := space_cx + wdir * mini(w * WALK_PX, absi(core - space_cx))
		_walker(out, area, x, floor_feet, wdir if arriving else -wdir, h >> 3, w)
