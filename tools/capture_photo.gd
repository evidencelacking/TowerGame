extends SceneTree
## Documentation capture for photo mode (#585): a hand-built mixed tower drawn by the real TowerRenderer, then the real
## PhotoMode pauses, poses it at two times of day and saves the stitched pictures. Checks that the state hash and the sim
## clock are the same after. Needs a window.
## Run: <godot exe> --path . --script res://tools/capture_photo.gd -- out=docs/shots/photo_mode floors=14 zoom=2
## Writes OUT_1200.png and OUT_2200.png. Options: out=PREFIX, floors=N, zoom=N (1, 2, 4 or 6).

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const PhotoTime := preload("res://scripts/view/photo_time.gd")

const LEFT := 120
const COLS := 104
const SETTLE_FRAMES := 12

var _out: String = "docs/shots/photo_mode"
var _floors: int = 14
var _zoom: int = 2
var _failed: bool = false
var _tower: TowerSim = null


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
		elif arg.begins_with("floors="):
			_floors = int(arg.get_slice("=", 1))
		elif arg.begins_with("zoom="):
			_zoom = int(arg.get_slice("=", 1))
	ViewSettings.detailed_graphics = true
	root.size = Vector2i(1920, 1080)
	_tower = TowerSim.new(7, 2000000000)
	_build()
	_tower.clock.set_to_tick(700)
	_tower.stars = 3
	var renderer := LitRenderer.new()
	root.add_child(renderer)
	renderer.set_tower(_tower)
	var camera := Camera2D.new()
	root.add_child(camera)
	var driver := SimDriver.new()
	driver.tower = _tower
	root.add_child(driver)
	var mode := PhotoMode.new()
	root.add_child(mode)
	mode.bind(_tower, driver, camera, renderer)
	mode.wanted_zoom = _zoom
	_shoot(mode, driver)


## Runs after the first frames, so the renderer has drawn; each take() awaits its own tiles, and quit comes last.
func _shoot(mode: PhotoMode, driver: SimDriver) -> void:
	for i: int in SETTLE_FRAMES:
		await process_frame
	var hash_start := _tower.state_hash()
	var tick := _tower.tick
	mode.enter()
	for minute: int in [12 * 60, 22 * 60]:
		mode.set_time(minute)
		var path := "%s_%s.png" % [_out, PhotoTime.label(minute).replace(":", "")]
		var saved: String = await mode.take(path)
		print("saved ", saved, " paused ", driver.paused)
		if saved == "":
			_failed = true
	mode.exit()
	var same: bool = _tower.state_hash() == hash_start and _tower.tick == tick and not driver.paused
	print("state hash same: ", same, " override cleared: ", PhotoTime.override_minute == -1)
	quit(1 if _failed or not same else 0)


func _build() -> void:
	var lobby_from: int = LEFT + 30
	for floor_number in range(1, _floors + 1):
		_tower.floors.fill_span(floor_number, LEFT, LEFT + COLS - 1)
	_tower.floors.build_lobby(_tower.ledger, 0, 1, lobby_from, lobby_from + 43, 2)
	_row(1, ["fast_food"], lobby_from - 16)
	_row(1, ["retail"], lobby_from + 44)
	var kinds: Array = [["hotel_single", "hotel_single", "hotel_twin", "hotel_suite"], ["office", "office", "office", "office", "office"], ["condo", "condo", "condo", "condo"]]
	for floor_number in range(3, _floors + 1):
		var set_index: int = (floor_number - 3) % kinds.size()
		_row(floor_number, kinds[set_index], LEFT + 1)
		if set_index == 1:
			_row(floor_number, ["office", "office", "office"], LEFT + 60)


func _row(floor_number: int, kinds: Array, from: int) -> void:
	var column := from
	for kind: String in kinds:
		var code := _tower.rooms.place_room(_tower.grid, _tower.floors, _tower.ledger, 0, CatalogueScript.IDS.find(kind), floor_number, column)
		if code != RoomsScript.OK:
			printerr("could not place %s at floor %d column %d: code %d" % [kind, floor_number, column, code])
			_failed = true
		column += int(CatalogueScript.field(kind, "width")) + 1
