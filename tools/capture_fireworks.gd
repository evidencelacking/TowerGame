extends SceneTree
## Documentation capture for the fireworks (#540): the hosted roof show and the city show over a small lit tower at night,
## drawn by the real TowerRenderer and saved as contact sheets of frames across each show, in one graphics style.
## Needs a window (headless has no renderer).
## Run: <godot exe> --path . --script res://tools/capture_fireworks.gd -- out=docs/shots/fireworks_detailed
## Options: out=PREFIX (writes PREFIX_hosted.png and PREFIX_city.png), classic=1 draws Classic, zoom=N (default 1),
## cost=1 prints the extra milliseconds per frame the show costs at its busiest moments instead of capturing.

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const Layer := preload("res://scripts/view/celebration_layer.gd")
const MotionSettings := preload("res://scripts/view/motion_settings.gd")

const LEFT := 100  ## First column of the capture tower.
const COLUMNS := 64
const SIDE := 150  ## World pixels of sky beside the tower.
const SETTLE_FRAMES := 12  ## Frames to let the renderer draw before a screenshot.
const TOP_FLOOR := 12
const SKY_ABOVE := 440  ## World pixels of sky above the roof.
const NIGHT_MINUTE := 21 * 60 + 30
const HOSTED_TIMES: Array[float] = [1.2, 5.0, 9.3, 14.0, 18.9, 19.9, 20.8, 23.0, 25.0]  ## Comets rising, volleys, the finale filling the sky, the heart and star, the smoke.
const CITY_TIMES: Array[float] = [2.0, 5.5, 9.0, 12.5]
const COST_FRAMES := 150
const COST_MOMENTS: Array[float] = [0.0, 9.3, 19.9]  ## Seconds into the hosted show: none (the baseline), a busy middle, the finale.

var _zoom: int = 1
var _out: String = "docs/shots/fireworks_detailed"
var _classic: bool = false
var _cost: bool = false
var _offscreen: bool = false
var _failed: bool = false
var _frames: int = 0
var _style_set: bool = false
var _plan: Array = []  ## [show, seconds] in order.
var _step: int = 0
var _tower: TowerSim = null
var _renderer: LitRenderer = null
var _camera: Camera2D = null
var _shots: Dictionary = {}  ## show -> Array[Image]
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
		elif arg == "reduced=1":  # "Reduce flashing and motion" (#614), for this run only: nothing is saved
			MotionSettings.enabled = true
			MotionSettings._loaded = true
		elif arg == "offscreen=1":  # parked far off screen, windowed, so a capture never covers the owner's desktop
			_offscreen = true
		elif arg == "cost=1":
			_cost = true
		elif arg.begins_with("zoom="):
			_zoom = maxi(int(arg.get_slice("=", 1)), 1)
	for t in HOSTED_TIMES:
		_plan.append([Layer.Show.HOSTED, t])
	for t in CITY_TIMES:
		_plan.append([Layer.Show.CITY, t])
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


func _view_rect() -> Rect2:
	var top := VC.floor_to_row(TOP_FLOOR) * VC.CELL_H - SKY_ABOVE
	var bottom := VC.floor_to_row(1) * VC.CELL_H + VC.CELL_H + 44
	return Rect2(LEFT * VC.CELL_W - SIDE, top, COLUMNS * VC.CELL_W + 2 * SIDE, bottom - top)


func _place(floor_number: int, kind: String, column: int) -> void:
	var code := _tower.rooms.place_room(_tower.grid, _tower.floors, _tower.ledger, 0, CatalogueScript.IDS.find(kind), floor_number, column)
	if code != RoomsScript.OK:
		printerr("could not place %s at floor %d column %d: code %d" % [kind, floor_number, column, code])
		_failed = true


## A lobby and floors that step in as they rise.
func _build(t: TowerSim) -> void:
	t.floors.build_lobby(t.ledger, 0, 1, LEFT, LEFT + COLUMNS - 1, 2)
	for floor_number in range(3, 7):
		t.floors.fill_span(floor_number, LEFT, LEFT + COLUMNS - 1)
	for floor_number in range(7, 10):
		t.floors.fill_span(floor_number, LEFT + 8, LEFT + COLUMNS - 9)
	for floor_number in range(10, TOP_FLOOR + 1):
		t.floors.fill_span(floor_number, LEFT + 14, LEFT + COLUMNS - 15)
	for column in [LEFT, LEFT + 9, LEFT + 18, LEFT + 27]:
		_place(3, "office", column)
	for column in [LEFT + 8, LEFT + 17, LEFT + 26]:
		_place(7, "office", column)
	for column in [LEFT + 14, LEFT + 23]:
		_place(10, "office", column)


func _process(_delta: float) -> bool:
	if _frames == 0 and not _style_set:  # the renderer reads the saved settings in its _ready, so set the style after it
		_style_set = true
		ViewSettings.detailed_graphics = not _classic
		if _offscreen:  # the saved full-screen mode is applied at start: override it
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(1920, 1080))
			DisplayServer.window_set_position(Vector2i(-20000, -20000))
	if _cost:
		return _measure_step()
	if _step >= _plan.size():
		return _finish()
	var show: int = _plan[_step][0]
	var seconds: float = _plan[_step][1]
	var back: Node2D = _renderer.get("_celebration")
	if _frames == 0:
		_renderer.play_fireworks(show)
	back.call("seek", seconds)  # the clock runs on between frames; hold it at the picture's moment
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return false
	var full := root.get_texture().get_image()
	var size := Vector2i(_view_rect().size * _zoom)
	if not _shots.has(show):
		_shots[show] = []
	(_shots[show] as Array).append(full.get_region(Rect2i((full.get_size() - size) / 2, size)))
	_frames = 0
	_step += 1
	return false


## Mean frame time with no show, then with the hosted show held at a busy moment and at the finale; the differences are the show's cost.
func _measure_step() -> bool:
	var back: Node2D = _renderer.get("_celebration")
	var moment: float = COST_MOMENTS[_cost_stage]
	if _frames == 0:
		if moment > 0.0:
			_renderer.play_fireworks(Layer.Show.HOSTED)
	if moment > 0.0:
		back.call("seek", moment)
	_frames += 1
	if _frames == 30:  # warm up, then time
		_cost_started = Time.get_ticks_usec()
	if _frames < 30 + COST_FRAMES:
		return false
	_cost_ms.append(float(Time.get_ticks_usec() - _cost_started) / 1000.0 / COST_FRAMES)
	_frames = 0
	_cost_stage += 1
	if _cost_stage < COST_MOMENTS.size():
		return false
	var style: String = "Classic" if _classic else "Detailed"
	print("fireworks cost (%s): frame %.2f ms with no show; busy middle +%.2f ms; finale +%.2f ms" % [style, _cost_ms[0], _cost_ms[1] - _cost_ms[0], _cost_ms[2] - _cost_ms[0]])
	return true


func _finish() -> bool:
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	for show: int in _shots.keys():
		var images: Array = _shots[show]
		var w: int = (images[0] as Image).get_width()
		var h: int = (images[0] as Image).get_height()
		var cols: int = 3 if images.size() > 3 else images.size()
		var rows: int = (images.size() + cols - 1) / cols
		var sheet := Image.create(cols * w + (cols - 1) * 4, rows * h + (rows - 1) * 4, false, (images[0] as Image).get_format())
		sheet.fill(Color("101014"))
		for i in images.size():
			sheet.blit_rect(images[i], Rect2i(Vector2i.ZERO, Vector2i(w, h)), Vector2i((i % cols) * (w + 4), (i / cols) * (h + 4)))
		var path: String = "%s_%s.png" % [_out, "hosted" if show == Layer.Show.HOSTED else "city"]
		var saved: int = sheet.save_png(path)
		print("saved ", path, " code ", saved, " size ", sheet.get_size())
		if saved != OK:
			_failed = true
	if _failed:
		quit(1)
	return true
