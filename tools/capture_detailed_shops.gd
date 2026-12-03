extends SceneTree
## Documentation capture for the twelve retail looks in the Detailed style (#518): each look is drawn straight
## from detail_shops.gd (so it works before the recipe picker lands) with variants 0 to 11, the ones the picker
## will choose among. Three columns by four rows, in use by day above in use by night (the room darker; the
## soft night glows are a separate light layer the renderer adds, so they do not show here).
## Needs a window (headless has no renderer). check=1 needs none: it draws every look at 1 to 4 room widths
## into a recorder and fails when a look draws nothing or paints outside its room.
## Run: <godot exe> --path . --script res://tools/capture_detailed_shops.gd -- out=docs/mockups/detailed_shops.png
## Options: out=PATH, zoom=N (whole number), check=1.

const DetailShops := preload("res://scripts/view/detail_shops.gd")
const DetailRooms := preload("res://scripts/view/detail_rooms.gd")
const Prims := preload("res://scripts/view/detail_prims.gd")
const Scenes := preload("res://scripts/view/detail_scenes.gd")
const VC := preload("res://scripts/view/view_consts.gd")

const LOOKS := 12
const COLUMNS := 3
const ROOM_COLS := 12  ## Columns the retail room is wide.
const GAP := 8  ## World pixels between pictures.
const SETTLE_FRAMES := 6
const ROOM_H := 32  ## World pixels of one floor.

var _zoom: int = 3
var _out: String = "docs/mockups/detailed_shops.png"
var _check: bool = false
var _frames: int = 0
var _sheet: Sheet = null


## Collects the rectangles drawn (check mode).
class Recorder:
	extends RefCounted
	var rects: Array[Rect2] = []

	func draw_rect(r: Variant, _c: Color, _filled: bool = true, _width: float = -1.0) -> void:
		rects.append(Rect2(r))

	func draw_line(_a: Vector2, _b: Vector2, _c: Color, _width: float = -1.0) -> void:
		pass


## One node that paints every look when it draws.
class Sheet:
	extends Node2D
	var painter: Callable

	func _draw() -> void:
		painter.call(self)


static func _paint(canvas: Object, origin: Vector2, look: int, width_cols: int, night: bool) -> void:
	var w := width_cols * VC.CELL_W * 2
	var pen := Prims.new(canvas, origin, 0.55 if night else 0.0, night)
	pen.lit = true
	pen.limit = Rect2i(0, 0, w, 2 * ROOM_H - Scenes.SLAB_H)
	var seats := DetailRooms.seat_centres("retail", width_cols * VC.CELL_W, false, 0)
	DetailShops.draw(pen, "retail", w, 0, seats, true, night, 3, look, false, Scenes.PALETTES["retail"])


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg.begins_with("zoom="):
			_zoom = maxi(int(arg.get_slice("=", 1)), 1)
		elif arg == "check=1":
			_check = true
	if _check:
		quit(_run_check())
		return
	var room_w := ROOM_COLS * VC.CELL_W
	var rows := LOOKS / COLUMNS
	var size := Vector2i(COLUMNS * (room_w + GAP) + GAP, rows * 2 * (ROOM_H + GAP) + GAP)
	root.size = size * _zoom
	_sheet = Sheet.new()
	_sheet.scale = Vector2(_zoom, _zoom)
	_sheet.painter = _draw_sheet
	root.add_child(_sheet)


func _draw_sheet(canvas: Object) -> void:
	var room_w := ROOM_COLS * VC.CELL_W
	canvas.draw_rect(Rect2(0, 0, 100000, 100000), Color("101014"))
	for look: int in LOOKS:
		var col := look % COLUMNS
		var row := look / COLUMNS
		for night_pass: int in 2:
			var origin := Vector2(GAP + col * (room_w + GAP), GAP + (row * 2 + night_pass) * (ROOM_H + GAP))
			_paint(canvas, origin, look, ROOM_COLS, night_pass == 1)


func _run_check() -> int:
	var failures := 0
	for look: int in LOOKS:
		for cols: int in [ROOM_COLS, ROOM_COLS * 2, ROOM_COLS * 3, ROOM_COLS * 4]:
			for night: bool in [false, true]:
				var rec := Recorder.new()
				_paint(rec, Vector2(40, 96), look, cols, night)
				var bounds := Rect2(40, 96, cols * VC.CELL_W, ROOM_H)
				var inside := true
				for r: Rect2 in rec.rects:
					inside = inside and bounds.encloses(r)
				if rec.rects.is_empty() or not inside:
					printerr("look %d at %d columns: %d rects, inside=%s" % [look, cols, rec.rects.size(), inside])
					failures += 1
	print("checked ", LOOKS, " looks at four widths, failures ", failures)
	return 1 if failures > 0 else 0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return false
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var saved := img.save_png(_out)
	print("saved ", _out, " code ", saved, " size ", img.get_size())
	quit(0 if saved == OK else 1)
	return true
