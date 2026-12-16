extends SceneTree
## Documentation capture for #624: two sky bridges (floors 15 and 30) between two towers on one Grand lot (lobbies, sky lobbies, an
## office and condo stack and a shaft in each, built with the sim's own calls). Needs a window, kept off-screen:
## `--windowed --position -20000,-20000 --audio-driver Dummy`. Nothing reaches user://settings.cfg.
## Run: <godot exe> --path . --windowed --position -20000,-20000 --audio-driver Dummy --script res://tools/capture_sky_bridge.gd -- view=whole|close out=docs/shots
## Writes sky_bridge_whole.png (the whole lot, the overview map open) or sky_bridge_close.png (the bridges).
## Fails (exit 1, no picture) when a build call is refused, so a capture always shows what it says: two buildings and two bridges.

const SIZE := Vector2i(1920, 1080)
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const SPANS: Array = [[120, 239], [264, 383]]  ## Two buildings, 24 clear columns apart.
const MIN_ROOMS := 20  ## A capture with fewer rooms than this did not build the towers.

var _out: String = "docs/shots"
var _close: bool = false
var _frames: int = 0
var _stage: int = 0
var _main: Node = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg == "view=close":
			_close = true
	NewGameSettings.persist = false
	NewGameSettings.read(ConfigFile.new())
	NewGameSettings.lot_setting = LotScript.GRAND
	StartMenu.shown = false
	OverviewMap.open = not _close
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
	var tower: Tower = _main.get_node("Hud/SimDriver").tower
	if _stage == 0:
		if tower.lot.id != LotScript.GRAND:
			return _fail("tower built on lot %d, wanted Grand" % tower.lot.id)
		tower.ledger.refund(tower.tick, 500000000, 0)  # money enough for the whole picture
		for span: Array in SPANS:
			var built := tower.floors.build_lobby(tower.ledger, 0, 1, span[0], span[1], 2, tower.grid)
			if built != 0:
				return _fail("lobby %s refused: %d" % [span, built])
			tower.floors.fill_span(2, span[0], span[1])
			for floor_number in range(3, 41):  # full width to floor 32 so the bridges have floor at both ends, then narrowing
				var inset := maxi(0, floor_number - 32) / 2
				tower.floors.fill_span(floor_number, span[0] + inset, span[1] - inset)
			for floor_number in range(3, 40, 3):
				tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("office"), floor_number, span[0] + 30)
				tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("condo"), floor_number, span[0] + 60)
			var shaft := tower.rooms.place_shaft(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 28, span[0] + 10)
			if shaft != 0:
				return _fail("shaft refused: %d" % shaft)
			tower.rooms.place_stairs(tower.grid, tower.floors, tower.ledger, 0, 1, span[0] + 100)
		tower.rooms.place_room(tower.grid, tower.floors, tower.ledger, 0, Catalogue.IDS.find("retail"), 1, 108)
		for sky: int in [15, 30]:
			for span: Array in SPANS:
				var lobby := tower.floors.build_lobby(tower.ledger, 0, sky, span[0], span[0] + 25, 1, tower.grid)
				if lobby != 0:
					return _fail("sky lobby %d refused: %d" % [sky, lobby])
			var bridge := tower.floors.build_bridge(tower.ledger, 0, sky)
			if bridge != 0:
				return _fail("bridge %d refused: %d" % [sky, bridge])
		for floor_number in range(-1, -4, -1):  # a basement runs under both buildings and the gap
			tower.floors.fill_span(floor_number, 120, 383)
		print("lobbies ", tower.floors.lobby_spans(), " gap ", tower.floors.gap_range(), " rooms ", tower.rooms.room_count())
		if tower.floors.lobby_spans().size() != 2 or tower.rooms.room_count() < MIN_ROOMS or tower.floors.bridge_count() != 2:
			return _fail("the towers were not built")
		var camera := _main.find_child("TowerCamera", true, false) as Camera2D
		camera.call("recentre")
		if not _close:
			camera.call("set_zoom_index", 0)
			camera.call("jump_to", Vector2(252.0 * VC.CELL_W, float(VC.ground_y()) - 13.0 * VC.CELL_H))
		else:
			camera.call("set_zoom_index", 0)
			camera.call("jump_to", Vector2(252.0 * VC.CELL_W, float(VC.ground_y()) - 22.0 * VC.CELL_H))
		var menu := _main.find_child("StartMenu", true, false)
		if menu != null:
			menu.queue_free()
		_stage = 1
		_frames = 0
	elif _stage == 1 and _frames > 150:
		_save(_out + "/sky_bridge_%s.png" % ("close" if _close else "whole"))
		quit(0)
		return true
	return false


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path), " ", img.get_size())
