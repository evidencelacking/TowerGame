extends SceneTree
## Documentation capture for New Year's Eve (#541): a small lit hotel tower drawn by the real TowerRenderer at six moments of the
## party (arrivals and string lights, the 23:50 countdown, the midnight volley with confetti and party hats, the greeting, and the
## streamers left on New Year's Day), saved as one contact sheet in one graphics style. Needs a window (headless has no renderer).
## Run: <godot exe> --path . --script res://tools/capture_new_year.gd -- out=docs/shots/new_year_detailed
## Options: out=PREFIX (writes PREFIX.png), classic=1 draws Classic, zoom=N (default 1), roof=1 hosts the volley from the roof,
## cost=1 prints the extra milliseconds per frame the dressing costs at its busiest instead of capturing.

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const Layer := preload("res://scripts/view/celebration_layer.gd")

const LEFT := 100
const COLUMNS := 64
const SIDE := 130
const SETTLE_FRAMES := 12
const TOP_FLOOR := 9
const SKY_ABOVE := 400
const NIGHT_MINUTE := 21 * 60
## [label, minute of the day, streamers, confetti seconds (-1 none), fireworks seconds (-1 none)].
const PLAN: Array = [
	["arrivals", 1160, false, -1.0, -1.0],
	["countdown", 1435, false, -1.0, -1.0],
	["volley", 5, false, 4.0, 4.0],
	["finale", 12, false, 9.0, 9.0],
	["greeting", 40, false, 16.0, 15.0],
	["streamers", 480, true, -1.0, -1.0],
]
const COST_FRAMES := 150

var _zoom: int = 1
var _out: String = "docs/shots/new_year_detailed"
var _classic: bool = false
var _roof: bool = false
var _cost: bool = false
var _failed: bool = false
var _frames: int = 0
var _style_set: bool = false
var _step: int = 0
var _tower: TowerSim = null
var _renderer: LitRenderer = null
var _camera: Camera2D = null
var _shots: Array[Image] = []
var _cost_stage: int = 0
var _cost_started: int = 0
var _cost_ms: Array[float] = []


## The renderer with every room lit, so the night picture glows.
class LitRenderer:
	extends TowerRenderer

	func _rooms_in_use() -> Dictionary:
		var used: Dictionary = {}
		for id: int in tower.rooms.room_ids():
			used[id] = true
		return used


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg == "classic=1":
			_classic = true
		elif arg == "roof=1":
			_roof = true
		elif arg == "cost=1":
			_cost = true
		elif arg.begins_with("zoom="):
			_zoom = maxi(int(arg.get_slice("=", 1)), 1)
	_tower = TowerSim.new(7, 2000000000)
	_build(_tower)
	_renderer = LitRenderer.new()
	root.add_child(_renderer)
	_tower.clock.set_to_tick(0)
	_tower.clock.set_to_tick(_tower.clock.ticks_until_minute(NIGHT_MINUTE))
	_tower.stars = 3
	_renderer.set_tower(_tower)
	_camera = Camera2D.new()
	root.add_child(_camera)
	_camera.zoom = Vector2(_zoom, _zoom)
	var size := _view_rect().size * _zoom
	root.size = Vector2i(maxi(int(size.x), 1280), maxi(int(size.y), 720))
	_camera.position = _view_rect().get_center()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _build(t: TowerSim) -> void:
	t.floors.build_lobby(t.ledger, 0, 1, LEFT, LEFT + COLUMNS - 1, 2)
	for floor_number in range(3, TOP_FLOOR + 1):
		t.floors.fill_span(floor_number, LEFT, LEFT + COLUMNS - 1)
	for floor_number in range(3, TOP_FLOOR):
		var column := LEFT + 2
		for kind in ["hotel_single", "hotel_twin", "hotel_suite", "hotel_single", "hotel_twin", "hotel_single", "hotel_single", "hotel_twin"]:
			_place(floor_number, kind, column)
			column += int(CatalogueScript.field(kind, "width")) + 1
	_place(TOP_FLOOR, "restaurant", LEFT + 4)
	if _roof:
		_place(TOP_FLOOR, "observation_deck", LEFT + 30)


func _view_rect() -> Rect2:
	var top := VC.floor_to_row(TOP_FLOOR) * VC.CELL_H - SKY_ABOVE
	var bottom := VC.floor_to_row(1) * VC.CELL_H + VC.CELL_H + 44
	return Rect2(LEFT * VC.CELL_W - SIDE, top, COLUMNS * VC.CELL_W + 2 * SIDE, bottom - top)


func _place(floor_number: int, kind: String, column: int) -> void:
	var code := _tower.rooms.place_room(_tower.grid, _tower.floors, _tower.ledger, 0, CatalogueScript.IDS.find(kind), floor_number, column)
	if code != RoomsScript.OK:
		printerr("could not place %s at floor %d column %d: code %d" % [kind, floor_number, column, code])
		_failed = true


func _process(_delta: float) -> bool:
	if _frames == 0 and not _style_set:
		_style_set = true
		ViewSettings.detailed_graphics = not _classic
	var layer: Node2D = _renderer.get("_new_year_layer")
	var back: Node2D = _renderer.get("_celebration")
	if _cost:
		return _measure_step(layer, back)
	if _step >= PLAN.size():
		return _finish()
	var plan: Array = PLAN[_step]
	if _frames == 0:
		layer.set("tower", _tower)
		if float(plan[4]) >= 0.0:
			_renderer.play_fireworks(Layer.Show.HOSTED if _roof else Layer.Show.VOLLEY, Layer.Look.GOLD)
		else:
			back.set("visible", false)
			(_renderer.get("_celebration_front") as Node2D).set("visible", false)
	layer.call("hold", int(plan[1]), bool(plan[2]), float(plan[3]))
	if float(plan[4]) >= 0.0:
		back.call("seek", float(plan[4]))
	_frames += 1
	if _frames < (SETTLE_FRAMES * 4 if _step == 0 else SETTLE_FRAMES):  # the skylines redraw over several frames at the start
		return false
	var full := root.get_texture().get_image()
	var size := Vector2i(_view_rect().size * _zoom)
	_shots.append(full.get_region(Rect2i((full.get_size() - size) / 2, size)))
	_frames = 0
	_step += 1
	return false


## Mean frame time with nothing, with the dressing alone (midnight: banner, hats, confetti, lights), with the volley alone, and with both.
func _measure_step(layer: Node2D, back: Node2D) -> bool:
	var dressing: bool = _cost_stage == 1 or _cost_stage == 3
	var volley: bool = _cost_stage >= 2
	if _frames == 0:
		layer.set("tower", _tower)
		if volley:
			_renderer.play_fireworks(Layer.Show.HOSTED if _roof else Layer.Show.VOLLEY, Layer.Look.GOLD)
		else:
			back.set("visible", false)
			(_renderer.get("_celebration_front") as Node2D).set("visible", false)
	if dressing:
		layer.call("hold", 5, true, 4.0)
	else:
		layer.set("_force", false)
		layer.set("_confetti_t", -1.0)
		layer.set("visible", false)
	if volley:
		back.call("seek", 5.0)
	_frames += 1
	if _frames == 30:
		_cost_started = Time.get_ticks_usec()
	if _frames < 30 + COST_FRAMES:
		return false
	_cost_ms.append(float(Time.get_ticks_usec() - _cost_started) / 1000.0 / COST_FRAMES)
	_frames = 0
	_cost_stage += 1
	if _cost_stage < 4:
		return false
	var style: String = "Classic" if _classic else "Detailed"
	print("new year cost (%s): frame %.2f ms with nothing; dressing alone +%.2f ms; volley alone +%.2f ms; both +%.2f ms" % [style, _cost_ms[0], _cost_ms[1] - _cost_ms[0], _cost_ms[2] - _cost_ms[0], _cost_ms[3] - _cost_ms[0]])
	return true


func _finish() -> bool:
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var w: int = _shots[0].get_width()
	var h: int = _shots[0].get_height()
	var cols := 3
	var rows: int = (_shots.size() + cols - 1) / cols
	var sheet := Image.create(cols * w + (cols - 1) * 4, rows * h + (rows - 1) * 4, false, _shots[0].get_format())
	sheet.fill(Color("101014"))
	for i in _shots.size():
		sheet.blit_rect(_shots[i], Rect2i(Vector2i.ZERO, Vector2i(w, h)), Vector2i((i % cols) * (w + 4), (i / cols) * (h + 4)))
	var path: String = "%s.png" % _out
	var saved: int = sheet.save_png(path)
	print("saved ", path, " code ", saved, " size ", sheet.get_size())
	if saved != OK or _failed:
		quit(1)
	return true
