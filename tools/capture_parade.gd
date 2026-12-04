extends SceneTree
## Documentation capture for the Thanksgiving parade (#542): a lit tower with a wide lobby drawn by the real TowerRenderer, with the
## parade held at several moments of the march (the escort and banner, the first band, the turkey balloon and float, the puppy and the
## troupe, the harvest wagon and second band, the space cat and clown car, the sun, the sponsored tower float and its balloon, the
## sleigh, and a rainy frame), saved as one contact sheet in one graphics style. Needs a window (headless has no renderer).
## Run: <godot exe> --path . --script res://tools/capture_parade.gd -- out=docs/shots/parade_detailed
## Options: out=PREFIX (writes PREFIX.png), classic=1 draws Classic, zoom=N (default 1), cols=N sheet columns (default 2),
## only=N captures just plan entry N, cost=1 prints the extra milliseconds per frame the parade costs at its busiest instead of capturing.

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")

const LEFT := 120
const COLUMNS := 80
const TOP_FLOOR := 9
const SETTLE_FRAMES := 10
const VIEW_W := 1500
const ABOVE := 190
const BELOW := 36
## [label, tick of the day (or "kind:pixels from the lobby centre[:honk]" or "kind:burst" to put an item there), sponsored, rain,
## view centre offset from the lobby centre in thirds of a pixel].
const PLAN: Array = [
	["escort and banner", 700, false, false, -200],
	["first band", 732, false, false, -120],
	["turkey balloon and float", 790, false, false, 40],
	["puppy balloon and troupe", 850, false, false, 120],
	["harvest wagon and second band", 920, false, false, 200],
	["space cat and clown car", 975, false, false, 280],
	["sun balloon", 1020, false, false, 360],
	["the sleigh closes it", 1090, false, false, 360],
	["sponsored: tower float and balloon", 1050, true, false, 280],
	["a gust, and rain", 790, true, true, 40],
	["the clown car honks", "clown_car:-90:honk", false, false, -30],
	["confetti as the turkey float passes the grandstand", "turkey_float:burst", false, false, 40],
	["the tower's own float and balloon up close", "tower_float:-60", true, false, 120],
]
const COST_FRAMES := 150

var _zoom: int = 1
var _out: String = "docs/shots/parade_detailed"
var _classic: bool = false
var _cost: bool = false
var _cols: int = 2
var _only: int = -1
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


## The renderer with every room lit, so the windows show.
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
		elif arg == "cost=1":
			_cost = true
		elif arg.begins_with("zoom="):
			_zoom = maxi(int(arg.get_slice("=", 1)), 1)
		elif arg.begins_with("cols="):
			_cols = maxi(int(arg.get_slice("=", 1)), 1)
		elif arg.begins_with("only="):
			_only = int(arg.get_slice("=", 1))
	_tower = TowerSim.new(7, 2000000000)
	_build(_tower)
	_renderer = LitRenderer.new()
	root.add_child(_renderer)
	_tower.clock.set_to_tick(700)
	_tower.stars = 3
	_renderer.set_tower(_tower)
	_camera = Camera2D.new()
	root.add_child(_camera)
	_camera.zoom = Vector2(_zoom, _zoom)
	var view := _view_rect(0).size * _zoom
	root.size = Vector2i(maxi(int(view.x), 1280), maxi(int(view.y), 720))
	_camera.position = _view_rect(0).get_center()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _build(t: TowerSim) -> void:
	t.floors.build_lobby(t.ledger, 0, 1, LEFT, LEFT + COLUMNS - 1, 2)
	for floor_number in range(3, TOP_FLOOR + 1):
		t.floors.fill_span(floor_number, LEFT, LEFT + COLUMNS - 1)
	var kinds: Array = ["fast_food", "retail", "restaurant", "retail"]
	var column := LEFT + 2
	for kind: String in kinds:
		_place(3, kind, column)
		column += int(CatalogueScript.field(kind, "width")) + 1
	for floor_number in range(4, TOP_FLOOR):
		column = LEFT + 2
		for kind in ["office", "office", "office", "office", "office", "office"]:
			_place(floor_number, kind, column)
			column += int(CatalogueScript.field(kind, "width")) + 1
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, LEFT + 1)


func _view_rect(offset: int) -> Rect2:
	var ground := float(VC.GridScript.FLOOR_MAX * VC.CELL_H)
	var centre := float(LEFT + COLUMNS / 2) * VC.CELL_W + float(offset) * 3.0
	return Rect2(centre - float(VIEW_W) * 0.5, ground - float(ABOVE), VIEW_W, ABOVE + BELOW + 32)


func _place(floor_number: int, kind: String, column: int) -> void:
	var code := _tower.rooms.place_room(_tower.grid, _tower.floors, _tower.ledger, 0, CatalogueScript.IDS.find(kind), floor_number, column)
	if code != RoomsScript.OK:
		printerr("could not place %s at floor %d column %d: code %d" % [kind, floor_number, column, code])
		_failed = true


func _process(_delta: float) -> bool:
	if _frames == 0 and not _style_set:
		_style_set = true
		ViewSettings.detailed_graphics = not _classic
	var street: Node2D = _renderer.get("_parade_street")
	var sky: Node2D = _renderer.get("_parade_sky")
	if _cost:
		return _measure_step(street)
	if _step >= PLAN.size():
		return _finish()
	if _only >= 0 and _step != _only:
		_step += 1
		return false
	var plan: Array = PLAN[_step]
	street.set("tower", _tower)
	sky.set("tower", _tower)
	_camera.position = _view_rect(int(plan[4])).get_center()
	var at: Variant = plan[1]
	var tick: float = float(at) if not (at is String) else _tick_for(String(at), bool(plan[2]))
	var anim: float = -1.0
	if at is String and String(at).ends_with("honk"):
		anim = floorf(tick / 64.0) * 64.0 + 6.0  # the honk's phase, whatever the march says
	street.call("hold", tick, bool(plan[2]), bool(plan[3]), anim)
	_frames += 1
	if _frames < (SETTLE_FRAMES * 3 if _step == 0 else SETTLE_FRAMES):  # the skylines and the sprites settle over several frames
		return false
	var full := root.get_texture().get_image()
	var size := Vector2i(_view_rect(0).size * _zoom)
	_shots.append(full.get_region(Rect2i((full.get_size() - size) / 2, size)))
	_frames = 0
	_step += 1
	return false


## The tick at which the first item of a kind is `px` pixels right of the lobby's centre ("burst": 16 ticks after it passed the
## cannon); a "honk" spec also holds the animation at a honk.
func _tick_for(spec: String, sponsored: bool) -> float:
	var parts := spec.split(":")
	var items := ParadeTable.layout(sponsored)
	var left := float(LEFT * VC.CELL_W)
	var right := float((LEFT + COLUMNS) * VC.CELL_W)
	var centre := (left + right) * 0.5
	var len_px := float(ParadeTable.length(sponsored))
	var speed := ParadeTable.speed(left, right, len_px)
	var off := 0
	for it in items:
		if String(it["k"]) == parts[0]:
			off = int(it["off"])
			break
	var want := centre + (16.0 * speed if parts[1] == "burst" else float(parts[1]))
	var head := want + float(off)
	var p := (head - (left - float(ParadeTable.LEAD_IN))) / (right + float(ParadeTable.LEAD_OUT) + len_px - (left - float(ParadeTable.LEAD_IN)))
	var tick := float(ParadeTable.WALK_FROM) + p * float(ParadeTable.WALK_TO - ParadeTable.WALK_FROM)
	return tick


## Mean frame time with the parade hidden, and with it held at its busiest (a balloon, a band and a float in view).
func _measure_step(street: Node2D) -> bool:
	var sky: Node2D = _renderer.get("_parade_sky")
	street.set("tower", _tower)
	sky.set("tower", _tower)
	_camera.position = _view_rect(40).get_center()
	if _cost_stage % 2 == 0:
		street.set("_force", false)
		street.set("visible", false)
		sky.set("visible", false)
	else:
		street.call("hold", 790.0 + float(_frames % 40) * 0.5, true, false)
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
	print("parade cost (%s): frame %.2f ms with no parade; parade busiest +%.2f ms (second pass: %.2f without, +%.2f with)" % [style, _cost_ms[0], _cost_ms[1] - _cost_ms[0], _cost_ms[2], _cost_ms[3] - _cost_ms[2]])
	return true


func _finish() -> bool:
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var w: int = _shots[0].get_width()
	var h: int = _shots[0].get_height()
	var cols := mini(_cols, _shots.size())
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
