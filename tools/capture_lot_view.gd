extends SceneTree
## Documentation capture for #622: the New Game screen's lot picker, and a tower on a chosen lot (floors built with the
## sim's own calls, camera zoomed out to the whole lot, the overview map open). Needs a window, kept off-screen:
## `--windowed --position -20000,-20000 --audio-driver Dummy`. Nothing reaches user://settings.cfg.
## Run: <godot exe> --path . --windowed --position -20000,-20000 --audio-driver Dummy --script res://tools/capture_lot_view.gd -- mode=picker|tower lot=0..3 out=docs/shots
## Writes lot_picker.png, or lot_<name>.png for the tower.

const SIZE := Vector2i(1920, 1080)
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const LotScript := preload("res://scripts/sim/lot.gd")

var _out: String = "docs/shots"
var _mode: String = "picker"
var _lot: int = 0
var _top: bool = false
var _frames: int = 0
var _stage: int = 0
var _main: Node = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg.begins_with("mode="):
			_mode = arg.get_slice("=", 1)
		elif arg == "view=top":
			_top = true
		elif arg.begins_with("lot="):
			_lot = int(arg.get_slice("=", 1))
	NewGameSettings.persist = false
	NewGameSettings.read(ConfigFile.new())
	NewGameSettings.lot_setting = _lot
	StartMenu.shown = false
	OverviewMap.open = _mode == "tower"
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main


func _fail(msg: String) -> bool:
	push_error(msg)
	quit(1)
	return true


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(SIZE)
		DisplayServer.window_set_position(Vector2i(-20000, -20000))
	if _frames < 14:
		return false
	if _mode == "picker":
		if _stage == 0:
			var button := _main.find_child("NewGame", true, false) as Button
			if button == null:
				return _fail("no New game button")
			button.pressed.emit()
			_stage = 1
			_frames = 0
		elif _stage == 1:
			if _main.find_child("Lot", true, false) == null:
				return _fail("no lot picker")
			_save(_out + "/lot_picker.png")
			quit(0)
			return true
		return false
	var tower: Tower = _main.get_node("Hud/SimDriver").tower
	if _stage == 0:
		var lot := tower.lot
		if lot.id != _lot:
			return _fail("tower built on lot %d, wanted %d" % [lot.id, _lot])
		var mid := lot.width / 2
		tower.floors.build_lobby(tower.ledger, 0, 1, mid - 30, mid + 29, 2)
		for floor_number in range(2, lot.top + 1):  # a narrowing spire up to the lot's top floor
			var half := maxi(30 - floor_number * 25 / lot.top, 6)
			tower.floors.fill_span(floor_number, mid - half, mid + half - 1)
		for floor_number in range(3, lot.top - 4, 4):  # a few offices, so the overview map has something to show
			tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("office"), floor_number, mid - 4)
		for floor_number in range(-1, -11, -1):
			tower.floors.fill_span(floor_number, mid - 30, mid + 29)
		var camera := _main.find_child("TowerCamera", true, false) as Camera2D
		camera.call("recentre")
		if _top:
			camera.set("_focus", Vector2(lot.width * 4.0, 0.0))
			camera.call("_apply")
		var menu := _main.find_child("StartMenu", true, false)
		if menu != null:
			menu.queue_free()
		_stage = 1
		_frames = 0
	elif _stage == 1 and _frames > 30:
		_save(_out + "/lot_%s%s.png" % [LotScript.NAMES[_lot].to_lower(), "_top" if _top else ""])
		quit(0)
		return true
	return false


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path), " ", img.get_size())
