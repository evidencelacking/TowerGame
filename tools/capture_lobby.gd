extends SceneTree
## Documentation capture for the lobby art (#560): a tower built by hand and drawn by the real TowerRenderer, the ground lobby
## with the floor-1 shops beside it. state=small is a bare tower (lobby and a few offices), state=full a mixed tower (hotel,
## condos, offices, shops, food, security, medical, a theatre), saved as one PNG in one graphics style. Needs a window.
## Run: <godot exe> --path . --script res://tools/capture_lobby.gd -- out=docs/shots/lobby_full_detailed state=full
## Options: out=PREFIX (writes PREFIX.png), state=small|full, classic=1 draws Classic, zoom=N (default 4 small, 2 full), tick=N clock tick (default 700), floors=N floors shown from the ground (default all).

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const DetailRooms := preload("res://scripts/view/detail_rooms.gd")
const LobbyContent := preload("res://scripts/view/lobby_content.gd")

const LEFT := 120
const SETTLE_FRAMES := 12

var _zoom: int = 0
var _out: String = "docs/shots/lobby"
var _classic: bool = false
var _full: bool = false
var _tick: int = 700
var _floors: int = 0
var _failed: bool = false
var _sky: bool = false
var _frames: int = 0
var _style_set: bool = false
var _tower: TowerSim = null
var _renderer: LitRenderer = null
var _camera: Camera2D = null
var _view := Rect2()


## The renderer with every room lit, so the windows show.
class LitRenderer:
	extends TowerRenderer

	func _rooms_in_use() -> Dictionary:
		var used: Dictionary = {}
		for id: int in tower.rooms.room_ids():
			used[id] = true
		return used


## A sky lobby hall 480 world px wide on one floor.
class SkyHall:
	extends Node2D

	func _draw() -> void:
		DetailRooms.draw(self, DetailRooms.SKY_LOBBY, Rect2i(8, 8, 960, 32), Color("e8b458"), true, false, 15)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg == "classic=1":
			_classic = true
		elif arg == "sky=1":
			_sky = true
		elif arg == "state=full":
			_full = true
		elif arg.begins_with("floors="):
			_floors = int(arg.get_slice("=", 1))
		elif arg.begins_with("tick="):
			_tick = int(arg.get_slice("=", 1))
		elif arg.begins_with("zoom="):
			_zoom = maxi(int(arg.get_slice("=", 1)), 1)
	if _zoom == 0:
		_zoom = 2 if _full else 4
	if _sky:  # a sky lobby hall drawn straight from the recipe, with every part of the tower present
		LobbyContent.bits = 511
		root.size = Vector2i(1920, 540)
		var hall := SkyHall.new()
		hall.scale = Vector2(float(_zoom), float(_zoom))
		root.add_child(hall)
		return
	_tower = TowerSim.new(7, 2000000000)
	_build(_tower)
	_renderer = LitRenderer.new()
	root.add_child(_renderer)
	_tower.clock.set_to_tick(_tick)
	_tower.stars = 3
	_renderer.set_tower(_tower)
	_camera = Camera2D.new()
	root.add_child(_camera)
	_camera.zoom = Vector2(_zoom, _zoom)
	var ground := float(VC.GridScript.FLOOR_MAX * VC.CELL_H)
	var lobby_mid: float = float(LEFT + (30 if _full else 14) + (22 if _full else 12)) * VC.CELL_W
	root.size = Vector2i(1920, 1080)
	var seen := Vector2(1920.0, 1080.0) / float(_zoom)
	_view = Rect2(lobby_mid - seen.x * 0.5, ground - seen.y + 36.0, seen.x, seen.y)
	_camera.position = _view.get_center()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _build(t: TowerSim) -> void:
	var cols: int = 104 if _full else 52
	var top: int = 5 if _full else 4
	var lobby_from: int = LEFT + (30 if _full else 14)
	var lobby_cols: int = 44 if _full else 24
	for floor_number in range(1, top + 1):
		t.floors.fill_span(floor_number, LEFT, LEFT + cols - 1)
	t.floors.build_lobby(t.ledger, 0, 1, lobby_from, lobby_from + lobby_cols - 1, 2)
	if _full:
		_row(1, ["fast_food"], lobby_from - 16)  # flush against the lobby (#561): shops touch it
		_row(1, ["retail"], lobby_from + lobby_cols)
		_row(3, ["hotel_single", "hotel_single", "hotel_twin", "hotel_suite"], LEFT + 1)
		_row(4, ["office", "office", "office", "office", "office"], LEFT + 1)
		_row(4, ["security", "medical"], LEFT + 55)
		_row(5, ["condo", "condo", "condo", "condo"], LEFT + 1)
		_row(5, ["office", "office", "office"], LEFT + 72)
	else:
		_row(1, ["retail"], lobby_from + lobby_cols)
		_row(3, ["office", "office", "office"], LEFT + 1)


func _row(floor_number: int, kinds: Array, from: int) -> void:
	var column := from
	for kind: String in kinds:
		var code := _tower.rooms.place_room(_tower.grid, _tower.floors, _tower.ledger, 0, CatalogueScript.IDS.find(kind), floor_number, column)
		if code != RoomsScript.OK:
			printerr("could not place %s at floor %d column %d: code %d" % [kind, floor_number, column, code])
			_failed = true
		column += int(CatalogueScript.field(kind, "width")) + 1


func _process(_delta: float) -> bool:
	if _sky:
		_frames += 1
		if _frames < 4:
			return false
		var shot := root.get_texture().get_image()
		shot = shot.get_region(Rect2i(0, 0, shot.get_width(), 40 * _zoom))
		print("saved ", _out, ".png code ", shot.save_png("%s.png" % _out))
		return true
	if _frames == 0 and not _style_set:
		_style_set = true
		ViewSettings.detailed_graphics = not _classic
	_camera.position = _view.get_center()
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return false
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var img := root.get_texture().get_image()
	var ground := float(VC.GridScript.FLOOR_MAX * VC.CELL_H)
	var floors_shown: int = _floors if _floors > 0 else (6 if _full else 5)
	var y0: int = maxi(int((ground - float(floors_shown * VC.CELL_H) - _view.position.y) * float(_zoom)), 0)
	var y1: int = mini(int((ground + 22.0 - _view.position.y) * float(_zoom)), img.get_height())
	img = img.get_region(Rect2i(0, y0, img.get_width(), y1 - y0))
	var saved: int = img.save_png("%s.png" % _out)
	print("saved ", _out, ".png code ", saved, " size ", img.get_size())
	if saved != OK or _failed:
		quit(1)
	return true
