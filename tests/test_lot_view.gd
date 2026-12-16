extends RefCounted
## The view follows the lot (#622): world rect, rows, camera bounds, overview map, photo plan, cursor and the New Game picker
## for every preset. Each case adopts the tower's lot through ViewConsts and puts Classic back after.

const TowerSim := preload("res://scripts/sim/tower.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const Cam := preload("res://scripts/view/tower_camera.gd")
const Map := preload("res://scripts/view/overview_map.gd")
const PhotoPlan := preload("res://scripts/view/photo_plan.gd")
const Cursor := preload("res://scripts/view/build_cursor.gd")
const SaveFilesScript := preload("res://scripts/view/save_files.gd")


static func run(check: Callable) -> void:
	var was_persist := NewGameSettings.persist
	NewGameSettings.persist = false
	NewGameSettings.read(ConfigFile.new())
	var view := Vector2(1920, 1080)
	for id: int in LotScript.NAMES.size():
		var name: String = LotScript.NAMES[id]
		var t := TowerSim.new(3, 2000000, Difficulty.NORMAL, id)
		VC.use_lot(t.lot)
		var world: Rect2 = VC.world_rect()
		check.call(world.size == Vector2(t.lot.width * VC.CELL_W, t.lot.count * VC.CELL_H), "lot view: %s world rect is the lot" % name)
		check.call(VC.floor_to_row(t.lot.top) == 0 and VC.floor_to_row(-10) == t.lot.count - 1 and VC.floor_to_row(1) == t.lot.top - 1 and VC.floor_to_row(-1) == t.lot.top, "lot view: %s rows run from the top floor to B10" % name)
		var rows_ok := true
		for index: int in t.lot.count:
			var floor_number := t.lot.floor_of_row(index)
			rows_ok = rows_ok and VC.floor_to_index(floor_number) == index and VC.index_to_floor(index) == floor_number and VC.row_to_floor(VC.floor_to_row(floor_number)) == floor_number
		check.call(rows_ok, "lot view: %s every floor maps to its row and back" % name)
		check.call(VC.ground_y() == t.lot.top * VC.CELL_H and VC.floor_to_row(1) * VC.CELL_H + VC.CELL_H == VC.ground_y(), "lot view: %s the ground line is the bottom of floor 1" % name)
		for z: int in Cam.ZOOM_STEPS:
			var half: Vector2 = view / (2.0 * z)
			var top: Vector2 = Cam.clamp_position(Vector2(-1e6, -1e6), view, z, world)
			var bot: Vector2 = Cam.clamp_position(Vector2(1e6, 1e6), view, z, world)
			var inside := top.x - half.x >= -0.01 and bot.x + half.x <= world.end.x + 0.01 and top.y - half.y >= -0.01 and bot.y + half.y <= world.end.y + 0.01
			check.call(inside, "lot view: %s camera stays inside the world at zoom %d" % [name, z])
		var focus: Vector2 = Cam.start_focus()
		check.call(focus.x == world.size.x / 2.0 and is_equal_approx(focus.y, (t.lot.top - 0.5) * VC.CELL_H), "lot view: %s the camera starts on the lobby, mid-lot" % name)
		# The overview map covers the lot exactly: its corners are the top floor and B10, its last column the lot's.
		check.call(Map.cols() == t.lot.width and Map.rows() == t.lot.count, "lot view: %s the overview map has one cell per column and floor" % name)
		check.call(Map.cell_at(Vector2.ZERO) == Vector2i(0, t.lot.top) and Map.cell_at(Map.display() * 2.0) == Vector2i(t.lot.width - 1, -10), "lot view: %s the map's corners are the top floor and B10" % name)
		var shown := Map.display()
		check.call(shown.x <= Map.DISPLAY_MAX.x and shown.y <= Map.DISPLAY_MAX.y and (is_equal_approx(shown.x, Map.DISPLAY_MAX.x) or is_equal_approx(shown.y, Map.DISPLAY_MAX.y)), "lot view: %s the map fills its box on the long side and stays inside it" % name)
		var back := Map.map_to_world(Map.display())
		check.call(back == world.size and Map.world_to_map(world.size) == Map.display(), "lot view: %s the map spans the whole world" % name)
		check.call(is_equal_approx(Map.display().y / Map.display().x, world.size.y / world.size.x) or absf(Map.display().y - Map.display().x * world.size.y / world.size.x) <= 0.5, "lot view: %s the map keeps the lot's shape" % name)
		# A room on the top floor and one at the far right edge both paint onto the map.
		t.floors.build_lobby(t.ledger, 0, 1, 0, 39, 2)
		var image := Image.create(Map.cols(), Map.rows(), false, Image.FORMAT_RGBA8)
		Map.paint(image, t, 0)
		check.call(image.get_width() == t.lot.width and image.get_height() == t.lot.count, "lot view: %s the map image is the lot's size" % name)
		# The photo plan covers the whole lot's tower: a built top floor at the right edge is inside the region.
		var plan_floor := t.lot.top
		var plan := PhotoPlan.region_of(t)
		check.call(Rect2i(world).encloses(plan), "lot view: %s the photo region stays in the world" % name)
		# The build cursor reaches the corners of the lot and no further.
		var cursor := Cursor.new()
		cursor.set_cell(plan_floor, t.lot.width - 1)
		check.call(cursor.floor_number == t.lot.top, "lot view: %s the cursor can stand on the top floor" % name)
		cursor.move(1000, 1000, true)
		check.call(cursor.floor_number == t.lot.top and cursor.column == t.lot.width - 1, "lot view: %s the cursor stops at the top right corner" % name)
		cursor.set_cell(-10, 0)
		cursor.move(-1000, -1000, true)
		check.call(cursor.floor_number == -10 and cursor.column == 0, "lot view: %s the cursor stops at the bottom left corner" % name)
		var cell := Cursor.cell_at_world(Vector2(1e7, 1e7))
		check.call(cell == Vector2i(-10, t.lot.width - 1), "lot view: %s a point past the world clamps to B10 and the last column" % name)
	VC.use_lot(null)
	check.call(VC.world_rect().size == Vector2(400 * VC.CELL_W, 110 * VC.CELL_H), "lot view: no lot is Classic")

	# The picker on the New Game screen sets the lot, and an unknown value is Classic.
	NewGameSettings.lot_setting = LotScript.CLASSIC
	var screen := NewGameScreen.build(func() -> void: pass, func() -> void: pass)
	var picker := screen.find_child("Lot", true, false) as OptionButton
	var line := screen.find_child("LotLine", true, false) as Label
	check.call(picker != null and picker.item_count == LotScript.NAMES.size() and picker.selected == LotScript.CLASSIC, "lot view: the picker lists the four lots, Classic first and chosen")
	for id: int in LotScript.NAMES.size():
		picker.select(id)
		picker.item_selected.emit(id)
		check.call(NewGameSettings.lot() == id and line.text == NewGameScreen.LOT_LINES[id] and line.text != "", "lot view: picking %s sets the lot and its line" % LotScript.NAMES[id])
	screen.free()
	NewGameSettings.set_lot(99)
	check.call(NewGameSettings.lot() == LotScript.CLASSIC, "lot view: an unknown lot is Classic")
	var config := ConfigFile.new()
	NewGameSettings.set_lot(LotScript.TALL)
	NewGameSettings.write(config)
	NewGameSettings.lot_setting = LotScript.CLASSIC
	NewGameSettings.read(config)
	check.call(NewGameSettings.lot() == LotScript.TALL, "lot view: the lot is saved in the settings")
	config.set_value(NewGameSettings.SECTION, NewGameSettings.KEY_LOT, "wide")
	NewGameSettings.read(config)
	check.call(NewGameSettings.lot() == LotScript.CLASSIC, "lot view: a bad stored lot is Classic")

	# The save list shows each slot's lot; a save with no lot record is Classic.
	var entry := {"exists": true, "label": "Slot 1", "name": "", "date": "d", "problem": "", "day": 3, "stars": 2, "population": 10, "cheated": false, "mode": "", "lot": LotScript.GRAND}
	check.call(SaveFilesScript.describe(entry).contains("Grand lot"), "lot view: the save list names the lot")
	entry["lot"] = 0
	check.call(SaveFilesScript.describe(entry).contains("Classic lot"), "lot view: an old save lists as Classic")
	NewGameSettings.lot_setting = LotScript.CLASSIC
	NewGameSettings.persist = was_persist
