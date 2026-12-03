class_name GraphicsStyle
extends RefCounted
## The style backend (#301): how rooms, links, shafts, cars, people and the sky are drawn. This base class
## is Classic, today's drawing code unchanged: each method hands straight to the existing *Look script.
## GraphicsDetailed overrides what it draws differently. The renderer only talks to this interface.
##
## Layout stays semantic. A recipe's furniture and activity spots are data in native pixels at density 1
## (8 px column, 32 px floor); a style drawing at density 2 (16 px column, 64 px floor) multiplies them by
## `density` through scale_spot / spots, so both styles share spots and people stand in the same place.

const RoomLook := preload("res://scripts/view/room_look.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const TransportLook := preload("res://scripts/view/transport_look.gd")
const ActivityLook := preload("res://scripts/view/activity_look.gd")
const SkyLook := preload("res://scripts/view/sky_look.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")

static var _classic: GraphicsStyle = null
static var _detailed: GraphicsStyle = null


## The style the setting picks (ViewSettings.detailed_graphics).
static func current() -> GraphicsStyle:
	return for_detailed(ViewSettings.detailed_graphics)


## Both styles are made on first use (the detailed one is loaded by path: it extends this class).
static func for_detailed(detailed: bool) -> GraphicsStyle:
	if _classic == null:
		_classic = GraphicsStyle.new()
		_detailed = (load("res://scripts/view/graphics_detailed.gd") as GDScript).new()
	return _detailed if detailed else _classic


## Native pixels per Classic pixel: 1 here, 2 for a style drawn at double density.
func density() -> int:
	return 1


## A spot (or any point) given at density `from`, expressed at density `to`.
static func scale_spot(spot: Vector2i, from: int, to: int) -> Vector2i:
	return Vector2i(spot.x * to / from, spot.y * to / from)


## The spots of a room kind in this style's pixels: the shared recipe spots scaled by density.
func spots(kind: String, width_px: int, variant: int = 0) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for spot: Vector2i in RoomRecipes.spots(kind, width_px, variant):
		out.append(scale_spot(spot, 1, density()))
	return out


## A placed room with its state (broken, in use, everyone asleep).
func room(canvas: Object, tower: Tower, id: int, rect: Rect2i, broken: Variant, lit: bool, dark: bool) -> void:
	RoomLook.draw(canvas, tower, id, rect, broken, lit, dark)


## A joined suite over the union rect of its rooms; id is the first room's.
func suite(canvas: Object, kind: String, rect: Rect2i, id: int) -> void:
	RoomLook.draw_suite(canvas, kind, rect, id)


## A recipe by kind with no room behind it (the lobby).
func recipe(canvas: Object, kind: String, rect: Rect2i, hue: Color, lit: bool, upper: bool = false) -> void:
	RoomLook.draw_recipe(canvas, kind, rect, hue, lit, upper)


## Stairs or escalator in its two-floor rect.
func link(canvas: Object, kind: String, span: Rect2i) -> void:
	TransportLook.draw_link(canvas, kind, span)


## An escalator's moving steps and handrail dashes at a sim tick.
func belt(canvas: Object, span: Rect2i, tick: int, hue: Color) -> void:
	TransportLook.draw_belt(canvas, span, tick, hue)


## One shaft: body, machine-room caps (rects), and doors at each stop's floor surface row.
func shaft(canvas: Object, rect: Rect2i, color: Color, caps: Array[Rect2i], door_rows: Array[int], see_through: bool) -> void:
	TransportLook.draw_shaft_body(canvas, rect, color)
	for cap: Rect2i in caps:
		if see_through:
			canvas.draw_rect(cap, color.lightened(0.4), false, 1.0)
		else:
			canvas.draw_rect(cap, color.lightened(0.15))
	for row: int in door_rows:
		TransportLook.draw_doors(canvas, rect, row, color)


## One car: the arrival indicator over its shaft_rect (one floor tall), the car and its riders in
## car_rect, and the door gap lit with `lamp`.
func car(canvas: Object, shaft_rect: Rect2i, car_rect: Rect2i, level: float, step: int, load: int, color: Color, people: Array, lamp: Color, floor_bottom_of: Callable) -> void:
	TransportLook.draw_arrival(canvas, shaft_rect, level, floor_bottom_of)
	TransportLook.draw_car(canvas, car_rect, color, load, people)
	var x := car_rect.position.x
	var y := car_rect.position.y
	TransportLook.draw_door_gap(canvas, Rect2i(x - 3, y - 3, car_rect.size.x + 6, VC.CELL_H), y - 3 + VC.CELL_H - VC.SLAB_H, TransportLook.door_open(level, step), lamp)


## A person walking or riding.
## `who` and `pose`/`walk` (#304) describe the person for styles that give everyone a look of their own; Classic ignores them.
func person(canvas: Object, x: int, feet: int, shirt: Color, skin: Color, apart: bool, lift_l: int, lift_r: int, _who: Dictionary = {}, _pose: int = 0, _walk: int = 0) -> void:
	ActivityLook.draw_person(canvas, x, feet, shirt, skin, apart, lift_l, lift_r)


## A car on the street, the ramp or a parking floor (#382): x is its left edge, feet the surface it stands on,
## dir the way it faces (1 right), seed picks the finish. 26 wide (TransitLook.CAR_W), about 11 tall.
func road_car(canvas: Object, x: int, feet: int, body: Color, dir: int, _seed: int = 0) -> void:
	var glass := Color(0.55, 0.75, 0.85)
	canvas.draw_rect(Rect2i(x, feet - 7, 26, 5), body)
	canvas.draw_rect(Rect2i(x + (6 if dir > 0 else 7), feet - 11, 13, 4), body.lightened(0.1))
	canvas.draw_rect(Rect2i(x + (8 if dir > 0 else 9), feet - 10, 4, 3), glass)
	canvas.draw_rect(Rect2i(x + (14 if dir > 0 else 15), feet - 10, 4, 3), glass)
	canvas.draw_rect(Rect2i(x + 3, feet - 3, 5, 3), Color(0.12, 0.13, 0.17))
	canvas.draw_rect(Rect2i(x + 18, feet - 3, 5, 3), Color(0.12, 0.13, 0.17))
	canvas.draw_rect(Rect2i(x + (24 if dir > 0 else 0), feet - 6, 2, 2), Color(1.0, 0.9, 0.6))


## A metro train at the station platform (#361): x is its left edge, feet the platform it stands on, dir the way it
## faces (1 right), open how far its doors stand open (0 to TransitLook.DOOR_MAX pixels each side), seed picks the
## livery. TransitLook.TRAIN_W (160) wide, 26 tall.
func metro_train(canvas: Object, x: int, feet: int, dir: int, open: int, seed_v: int = 0) -> void:
	var w := 160
	var body := Color(0.86, 0.89, 0.92)
	var stripe := Color(0.23, 0.42, 0.66) if seed_v % 2 == 0 else Color(0.7, 0.3, 0.25)
	var dark := Color(0.12, 0.13, 0.17)
	canvas.draw_rect(Rect2i(x, feet - 26, w, 21), body)
	canvas.draw_rect(Rect2i(x, feet - 12, w, 3), stripe)
	canvas.draw_rect(Rect2i(x, feet - 9, w, 1), Color(0.91, 0.75, 0.25))
	canvas.draw_rect(Rect2i(x + (w - 4 if dir > 0 else 0), feet - 24, 4, 14), Color(0.16, 0.2, 0.3))
	canvas.draw_rect(Rect2i(x + (w - 2 if dir > 0 else 0), feet - 8, 2, 2), Color(1.0, 0.9, 0.6))
	for i: int in 4:  # four cars, each with a door in the middle and a window either side
		var cx := x + 4 + i * 39
		canvas.draw_rect(Rect2i(cx, feet - 22, 12, 8), dark)
		canvas.draw_rect(Rect2i(cx + 26, feet - 22, 12, 8), dark)
		canvas.draw_rect(Rect2i(cx + 14, feet - 24, 10, 19), Color(0.54, 0.58, 0.64))
		if open > 0:  # the doors slide apart onto the lit inside
			canvas.draw_rect(Rect2i(cx + 19 - open, feet - 23, open * 2, 18), Color(0.95, 0.85, 0.55))
		canvas.draw_rect(Rect2i(cx + 3, feet - 5, 9, 5), dark)  # bogies
		canvas.draw_rect(Rect2i(cx + 26, feet - 5, 9, 5), dark)


## A person resting on a recipe spot, doing an activity.
func activity(canvas: Object, x: int, feet: int, act: int, frame: int, shirt: Color, skin: Color, prop: Color, white: Color, _who: Dictionary = {}) -> void:
	ActivityLook.draw(canvas, x, feet, act, frame, shirt, skin, prop, white)


## The sky band above the ground.
func sky(canvas: Object, p: Dictionary, minute: int, left: int, top: int, width: int, ground_y: int, world_w: int) -> void:
	SkyLook.draw(canvas, p, minute, SkyLook.daylight, SkyLook.rain, left, top, width, ground_y, world_w, VC.CELL_H)


## The outside of the tower (#306): facade edges and roofs over the built floor runs, the street along the
## ground, and a layer of city skyline behind. Classic draws none of it.
func exterior(_canvas: Object, _rects: Array[Rect2i], _daylight: int) -> void:
	pass


func street(_canvas: Object, _daylight: int, _world_w: int, _ground_y: int, _built: Dictionary) -> void:
	pass


func skyline(_canvas: Object, _p: Dictionary, _daylight: int, _raining: bool, _stars: int, _depth: int, _world_w: int, _ground_y: int) -> void:
	pass
