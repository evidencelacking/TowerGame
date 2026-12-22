extends SceneTree
## Documentation capture for the hospital's outside patients (#703): a lit tower with a wide lobby and a hospital wing, the real
## TowerRenderer drawing the patients as they set out, walk to the lift, ride to the emergency room and leave. One contact sheet.
## Fails (exit 1) when no patient appears, none is served, or the picture cannot be saved. Needs a window (headless has no renderer).
## Run: <godot exe> --path . --windowed --position -20000,-20000 --audio-driver Dummy --script res://tools/capture_patients.gd -- out=docs/shots/703/patients

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const Hospital := preload("res://scripts/sim/hospital.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const CaptureWindow := preload("res://tools/capture_window.gd")

const LEFT := 120
const COLUMNS := 60
const TOP_FLOOR := 7
const VIEW_W := 960
const ABOVE := 150
const BELOW := 36
const DAY_TICKS := 2550  ## More ticks than a game day takes: no search for a minute runs longer.
## Minutes after the first wave's arrival at which a frame is taken.
const PLAN: Array[int] = [1, 12, 30, 60, 100, 180]

var _out := "docs/shots/703/patients"
var _tower: TowerSim = null
var _camera: Camera2D = null
var _shots: Array[Image] = []
var _step := 0
var _frames := 0
var _started := false
var _seen_patients := 0
var _seen_served := 0


class LitRenderer:
	extends TowerRenderer

	func _rooms_in_use() -> Dictionary:
		var used: Dictionary = {}
		for id: int in tower.rooms.room_ids():
			used[id] = true
		return used


## Steps the sim until the clock reads `minute`; false if it never does within a day of ticks.
func _run_to(minute: int) -> bool:
	var guard := 0
	while _tower.clock.minute_of_day() != minute and guard < DAY_TICKS:
		_tower.step()
		guard += 1
	return _tower.clock.minute_of_day() == minute


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	_tower = TowerSim.new(7, 2000000000)
	var t := _tower
	t.floors.build_lobby(t.ledger, 0, 1, LEFT, LEFT + COLUMNS - 1, 2)
	for f in range(3, TOP_FLOOR + 1):
		t.floors.fill_span(f, LEFT, LEFT + COLUMNS - 1)
	for r: Array in [["emergency_room", 3, LEFT + 6], ["imaging", 4, LEFT + 6], ["operating_room", 5, LEFT + 6], ["patient_ward", 6, LEFT + 6]]:
		var code := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find(r[0]), r[1], r[2])
		if code != RoomsScript.OK:
			printerr("could not place %s: %d" % [r[0], code])
			quit(1)
			return
	var shaft := t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("local_shaft"), 1, TOP_FLOOR, LEFT + 1)
	if shaft != RoomsScript.OK or t.rooms.add_car(t.ledger, 0, 3, t.rooms._shaft_base(t.rooms.link_at(1, LEFT + 1)), 1) != RoomsScript.OK:
		printerr("could not build the lift: ", shaft)
		quit(1)
		return
	t.step()
	t.stars = 4
	var renderer := LitRenderer.new()
	root.add_child(renderer)
	renderer.set_tower(t)
	_camera = Camera2D.new()
	root.add_child(_camera)
	_camera.position = _view_rect().get_center()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _view_rect() -> Rect2:
	var ground := float(VC.GridScript.FLOOR_MAX * VC.CELL_H)
	var centre := float(LEFT + 20) * VC.CELL_W
	return Rect2(centre - float(VIEW_W) * 0.5, ground - float(ABOVE), VIEW_W, ABOVE + BELOW + 32)


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		ViewSettings.detailed_graphics = true
		CaptureWindow.offscreen(root)
		if not _run_to(Hospital.ARRIVALS[0]):
			printerr("the clock never reached the first wave")
			quit(1)
			return true
	if _step >= PLAN.size():
		return _finish()
	if _frames == 0 and not _run_to(Hospital.ARRIVALS[0] + PLAN[_step]):
		printerr("the clock never reached plan step ", _step)
		quit(1)
		return true
	_seen_patients = maxi(_seen_patients, _tower.hospital.patient_count())
	_seen_served = maxi(_seen_served, _tower.hospital.served_today)
	_frames += 1
	if _frames < 8:  # let the renderer draw the new tick
		return false
	var size := Vector2i(_view_rect().size)
	var full := root.get_texture().get_image()
	_shots.append(full.get_region(Rect2i((full.get_size() - size) / 2, size)))
	print("frame ", _step, " at +", PLAN[_step], " min: patients ", _tower.hospital.patient_count(), " served ", _tower.hospital.served_today, " | per room: ", _per_room())
	_frames = 0
	_step += 1
	return false


## "kind=count" for each hospital room: the chain's service so far today (the room panels' line).
func _per_room() -> String:
	var parts: Array[String] = []
	for id: int in _tower.rooms.room_ids():
		parts.append("%s=%d" % [_tower.rooms.kind_of(id), _tower.hospital.room_served(id)])
	return ", ".join(parts)


func _finish() -> bool:
	if _seen_patients == 0 or _seen_served == 0:
		printerr("no patient appeared or none was served: ", _seen_patients, " ", _seen_served)
		quit(1)
		return true
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var w := _shots[0].get_width()
	var h := _shots[0].get_height()
	var cols := 2
	var rows := (_shots.size() + cols - 1) / cols
	var sheet := Image.create(cols * w + 4, rows * h + (rows - 1) * 4, false, _shots[0].get_format())
	sheet.fill(Color("101014"))
	for i in _shots.size():
		sheet.blit_rect(_shots[i], Rect2i(Vector2i.ZERO, Vector2i(w, h)), Vector2i((i % cols) * (w + 4), (i / cols) * (h + 4)))
	var path := "%s.png" % _out
	var saved := sheet.save_png(path)
	print("saved ", path, " code ", saved, " size ", sheet.get_size())
	if saved != OK:
		quit(1)
	return true
