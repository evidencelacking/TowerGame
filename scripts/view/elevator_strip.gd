class_name ElevatorStrip
extends Control
## A picture of one elevator shaft for the elevator panel (#559): the shaft floor by floor with floor
## numbers, a mark at every stop (ordinary, lobby, sky lobby, switched off), each car in its own lane
## with its load, and what the changes still queued for the next tick would add or remove. View only:
## it reads the sim and never writes to it, and draws from sim state with fixed tables, no random numbers.
## Drawn in both styles: Classic is flat blocks, Detailed adds the shaft wall, door frames, lit cabins and
## load meters.

const ViewConsts := preload("res://scripts/view/view_consts.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const CarsScript := preload("res://scripts/sim/cars.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const ElevatorView := preload("res://scripts/view/elevator_view.gd")
const ElevatorTools := preload("res://scripts/view/elevator_tools.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")

## What a floor's mark is.
const STOP := 0  ## An ordinary stop.
const OFF := 1  ## In the span but switched off (or never stopped at, on an express shaft).
const LOBBY := 2  ## The ground lobby's floors.
const SKY := 3  ## A sky lobby.

const STRIP_WIDTH := 340
const STRIP_HEIGHT := 264
const SHAFT_X := 40
const LANE_W := 17
const MIN_ROW := 6
const MAX_ROW := 22
const LEGEND_X := 226

const WALL := Color(0.16, 0.17, 0.2)
const WALL_LIGHT := Color(0.24, 0.26, 0.31)
const LINE := Color(0.3, 0.32, 0.38)
const TEXT := Color(0.85, 0.87, 0.9)
const STOP_COL := Color(0.78, 0.82, 0.9)
const OFF_COL := Color(0.32, 0.33, 0.38)
const LOBBY_COL := Color(0.95, 0.72, 0.25)
const SKY_COL := Color(0.45, 0.78, 1.0)
const CAR_COL := Color(0.55, 0.6, 0.7)
const LOAD_COL := Color(0.3, 0.8, 0.45)
const FULL_COL := Color(0.95, 0.45, 0.3)
const ADD_COL := Color(0.35, 1.0, 0.45)
const DROP_COL := Color(1.0, 0.35, 0.3)
const HOME_COL := Color(1.0, 0.85, 0.3)

var info: Dictionary = {}  ## The model() result being drawn.


func _init() -> void:
	name = "ShaftStrip"
	custom_minimum_size = Vector2(STRIP_WIDTH, STRIP_HEIGHT)


## The changes queued for the next tick that touch a shaft, folded in order and compared with what the
## sim shows now: {"stops": {floor: bool}} (only floors whose state would change), "new_cars": [home
## floors, in order], "drop_cars": how many existing cars (newest first) would go, "homes": {car place:
## floor}. A queued ADD_CAR followed by a REMOVE_CAR cancel out.
static func pending(t: Object, id: int) -> Dictionary:
	var want_stops: Dictionary = {}
	var new_cars: Array[int] = []
	var drops := 0
	var homes: Dictionary = {}
	for command: Object in t._queue:  # a finite list: each command is looked at once
		var a: Array[int] = command.args
		if a.is_empty() or a[0] != id:
			continue
		match command.kind:
			TowerSim.Command.SET_SHAFT_STOP:
				if a.size() == 3:
					want_stops[a[1]] = a[2] != 0
			TowerSim.Command.ADD_CAR:
				if a.size() == 2:
					new_cars.append(a[1])
			TowerSim.Command.REMOVE_CAR:
				if new_cars.is_empty():
					drops += 1
				else:
					new_cars.pop_back()
			TowerSim.Command.SET_CAR_HOME:
				if a.size() == 3:
					homes[a[1]] = a[2]
	var stops: Dictionary = {}
	for floor_number: int in want_stops:
		if bool(want_stops[floor_number]) != t.rooms.is_stop(id, floor_number):
			stops[floor_number] = want_stops[floor_number]
	var cars_now: Array = t.rooms.cars_of(id)
	drops = mini(drops, cars_now.size())
	var kept: Dictionary = {}
	for place: int in homes:
		if place < cars_now.size() - drops and homes[place] != cars_now[place][CarsScript.HOME]:
			kept[place] = homes[place]
	return {"stops": stops, "new_cars": new_cars, "drop_cars": drops, "homes": kept}


## What to draw for a shaft, or {} for an unknown one: {"id", "express", "capacity",
## "rows": [{"floor", "label", "kind" (STOP, OFF, LOBBY, SKY), "stop" (the sim's is_stop), "change" (0, +1 a queued
## stop, -1 a queued removal)}] top floor first, "cars": [{"lane", "floor", "home", "riders", "capacity",
## "dropping", "new_home"}] oldest first, "new_cars": [home floors], "lanes"}.
static func model(t: Object, id: int) -> Dictionary:
	for shaft: Dictionary in ElevatorView.shafts(t):
		if shaft["id"] != id:
			continue
		var queued := pending(t, id)
		var rows: Array[Dictionary] = []
		var first: int = ViewConsts.floor_to_index(shaft["bottom"])
		var last: int = ViewConsts.floor_to_index(shaft["top"])
		for index in range(last, first - 1, -1):  # last >= first, so this ends
			var floor_number: int = ViewConsts.index_to_floor(index)
			var is_stop: bool = t.rooms.is_stop(id, floor_number)
			var kind := STOP if is_stop else OFF
			if is_stop and t.rooms.floors != null and t.rooms.floors.is_lobby_floor(floor_number):
				kind = SKY if t.rooms.floors.is_sky_floor(floor_number) else LOBBY
			var change := 0
			if queued["stops"].has(floor_number):
				change = 1 if queued["stops"][floor_number] else -1
			rows.append({"floor": floor_number, "label": ElevatorTools.floor_label(floor_number), "kind": kind, "stop": is_stop, "change": change})
		var cars: Array[Dictionary] = []
		var indexes: Array[int] = t.rooms.car_indexes_of(id)
		var all: Array = t.rooms.cars_of(id)
		for n in all.size():
			var car: Array = all[n]
			cars.append({"lane": n, "floor": car[CarsScript.FLOOR], "home": car[CarsScript.HOME], "riders": t.rooms.riders_of(indexes[n]).size(),
				"capacity": t.rooms.car_capacity(id), "dropping": n >= all.size() - queued["drop_cars"], "new_home": queued["homes"].get(n, 0)})
		return {"id": id, "express": t.rooms.kind_of(id) == "express_shaft", "capacity": t.rooms.car_capacity(id), "rows": rows, "cars": cars,
			"new_cars": queued["new_cars"], "lanes": maxi(all.size() + queued["new_cars"].size(), 1)}
	return {}


## Pixel height of one floor row for a shaft spanning this many floors.
static func row_height(floors_shown: int) -> int:
	return clampi(STRIP_HEIGHT / maxi(floors_shown, 1), MIN_ROW, MAX_ROW)


func show_model(model_value: Dictionary) -> void:
	info = model_value
	var rows := 0 if info.is_empty() else (info["rows"] as Array).size()
	custom_minimum_size = Vector2(STRIP_WIDTH, maxi(STRIP_HEIGHT, rows * row_height(rows)))
	queue_redraw()


func _row_y(floor_number: int) -> int:
	var rows: Array = info["rows"]
	var top_floor: int = rows[0]["floor"]
	return (ViewConsts.floor_to_index(top_floor) - ViewConsts.floor_to_index(floor_number)) * row_height(rows.size())


func _draw() -> void:
	if info.is_empty() or info["rows"].is_empty():
		return
	var detailed: bool = ViewSettings.detailed_graphics
	var rows: Array = info["rows"]
	var rh := row_height(rows.size())
	var lanes: int = info["lanes"]
	var body_w := lanes * LANE_W + 4
	var body_h := rows.size() * rh
	var font := ThemeDB.fallback_font
	var mark_x := SHAFT_X + body_w + 6
	draw_rect(Rect2(SHAFT_X, 0, body_w, body_h), WALL)
	if detailed:
		draw_rect(Rect2(SHAFT_X, 0, 2, body_h), WALL_LIGHT)
		draw_rect(Rect2(SHAFT_X + body_w - 2, 0, 2, body_h), Color(0.1, 0.11, 0.13))
		for lane in range(1, lanes):  # guide rails between the lanes
			draw_rect(Rect2(SHAFT_X + 2 + lane * LANE_W - 1, 0, 1, body_h), Color(0.22, 0.24, 0.28))
	for n in rows.size():
		var row: Dictionary = rows[n]
		var y := n * rh
		var kind: int = row["kind"]
		var base := y + mini(rh, 12) - 1
		draw_line(Vector2(SHAFT_X, y), Vector2(SHAFT_X + body_w, y), LINE)
		if rh >= 8 or row["floor"] % 5 == 0 or kind == LOBBY or kind == SKY or n == 0 or n == rows.size() - 1 or row["change"] != 0:
			draw_string(font, Vector2(2, base), row["label"], HORIZONTAL_ALIGNMENT_LEFT, SHAFT_X - 6, 11, TEXT)
		var col := OFF_COL
		match kind:
			STOP:
				col = STOP_COL
			LOBBY:
				col = LOBBY_COL
			SKY:
				col = SKY_COL
		if kind == OFF:
			draw_rect(Rect2(mark_x, y + rh / 2, 9, 1), col)
		else:
			draw_rect(Rect2(mark_x, y + 1, 13 if kind != STOP else 9, maxi(rh - 2, 2)), col)
			if detailed:  # door frame: a dark gap and a bright jamb
				draw_rect(Rect2(mark_x + 2, y + 2, 3, maxi(rh - 4, 1)), col.darkened(0.45))
				draw_rect(Rect2(mark_x, y + 1, 1, maxi(rh - 2, 2)), col.lightened(0.4))
			if kind == SKY:
				draw_string(font, Vector2(mark_x + 20, base), "sky lobby", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, SKY_COL)
			elif kind == LOBBY:
				draw_string(font, Vector2(mark_x + 20, base), "lobby", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, LOBBY_COL)
		# A queued stop change: a green ring for a stop that would be added, a red cross for one that would go.
		var ring := Rect2(mark_x - 3, y, 18, rh)
		if row["change"] > 0:
			draw_rect(ring, ADD_COL, false, 1.5)
			draw_string(font, Vector2(mark_x + 20, base), "+stop", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ADD_COL)
		elif row["change"] < 0:
			draw_rect(ring, DROP_COL, false, 1.5)
			draw_line(ring.position, ring.end, DROP_COL, 1.5)
			draw_line(Vector2(ring.position.x, ring.end.y), Vector2(ring.end.x, ring.position.y), DROP_COL, 1.5)
			draw_string(font, Vector2(mark_x + 20, base), "-stop", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DROP_COL)
	draw_line(Vector2(SHAFT_X, body_h), Vector2(SHAFT_X + body_w, body_h), LINE)
	var legend_y := 2
	for car: Dictionary in info["cars"]:
		var lane_x: int = SHAFT_X + 2 + int(car["lane"]) * LANE_W
		draw_rect(Rect2(lane_x + 1, _row_y(car["home"]) + rh / 2 - 1, 3, 2), HOME_COL)  # home floor tick
		var box := Rect2(lane_x + 1, _row_y(car["floor"]) + 1, LANE_W - 2, maxi(rh - 2, 3))
		draw_rect(box, CAR_COL)
		var fill := float(car["riders"]) / maxf(car["capacity"], 1)
		var fill_col := FULL_COL if fill >= 0.8 else LOAD_COL
		if detailed:
			var inner := box.grow(-1)
			draw_rect(inner, CAR_COL.darkened(0.35))
			draw_rect(Rect2(inner.position.x, inner.end.y - inner.size.y * fill, inner.size.x, inner.size.y * fill), fill_col)
			draw_rect(Rect2(box.position.x, box.position.y, box.size.x, 1), CAR_COL.lightened(0.35))
		else:
			draw_rect(Rect2(box.position.x, box.end.y - box.size.y * fill, box.size.x, box.size.y * fill), fill_col)
		if car["new_home"] != 0:  # a queued home move: an arrow on the new home floor
			var ny := _row_y(car["new_home"]) + rh / 2
			draw_colored_polygon(PackedVector2Array([Vector2(lane_x, ny - 3), Vector2(lane_x + 5, ny), Vector2(lane_x, ny + 3)]), ADD_COL)
		if car["dropping"]:
			draw_rect(box.grow(1), DROP_COL, false, 1.5)
			draw_line(box.position, box.end, DROP_COL, 1.5)
		var text := "%d  %s  %s" % [int(car["lane"]) + 1, ElevatorTools.floor_label(car["floor"]), ElevatorView.load_label(car["riders"], car["capacity"])]
		draw_rect(Rect2(LEGEND_X, legend_y + 2, 7, 10), fill_col if car["riders"] > 0 else CAR_COL)
		draw_string(font, Vector2(LEGEND_X + 11, legend_y + 11), text + ("  (remove)" if car["dropping"] else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DROP_COL if car["dropping"] else TEXT)
		legend_y += 14
	var lane: int = info["cars"].size()
	for home: int in info["new_cars"]:  # cars a queued ADD_CAR would add: a green box at the home floor in the next lane
		var box := Rect2(SHAFT_X + 2 + lane * LANE_W + 1, _row_y(home) + 1, LANE_W - 2, maxi(rh - 2, 3))
		draw_rect(box, ADD_COL.darkened(0.6))
		draw_rect(box, ADD_COL, false, 1.5)
		draw_rect(Rect2(LEGEND_X, legend_y + 2, 7, 10), ADD_COL)
		draw_string(font, Vector2(LEGEND_X + 11, legend_y + 11), "+ new car at %s" % ElevatorTools.floor_label(home), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ADD_COL)
		legend_y += 14
		lane += 1
