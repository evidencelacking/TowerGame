extends SceneTree
## Real-window check for #675: the basement co-generation plant, built through the real build menu (category button,
## item button, then a click on the tower), shown in the Classic and the Detailed style at 1920x1080, with its build-menu
## tip, and a hotel room above it with the plant's noise. Scaffolding (lobby, floors, a shaft, the basement floors and a
## hotel room) is put in through the sim, as the room tests do; the plant is not.
## Run it like capture_modern_rooms.gd, with out=docs/shots/675.
## Writes build_menu_cogen.png, cogen_classic.png, cogen_detailed.png, cogen_noise.png, cogen_outage.png (the outage card). Exits 1 when a step does not show.

const VC := preload("res://scripts/view/view_consts.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")
const NoiseScript := preload("res://scripts/sim/noise.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const Cogen := preload("res://scripts/sim/cogen.gd")
const RoomInfo := preload("res://scripts/view/room_info.gd")

var _out: String = "docs/shots/675"
var _main: Node
var _driver: SimDriver
var _tower: Tower
var _ghost: PlacementGhost
var _toolbar: Toolbar
var _camera: Camera2D
var _mouse: Vector2 = Vector2.ZERO


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	root.size = Vector2i(1920, 1080)
	DemoMode.forced = true
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _frames(3)
	var win := get_root()
	win.mode = Window.MODE_WINDOWED
	win.size = Vector2i(1920, 1080)
	win.position = Vector2i(-20000, -20000)
	await _frames(5)
	_driver = _main.get_node("Hud/SimDriver")
	_tower = _driver.tower
	_ghost = _main.get_node("PlacementGhost")
	_toolbar = _main.get_node("Toolbar")
	_camera = _main.get_node("TowerCamera")
	_camera.set_zoom_index(2)
	(_main.get_node("PromotionBanner") as CanvasLayer).visible = false
	_scaffold()
	_step(6)
	await _frames(40)
	await _run()


func _fail(msg: String) -> void:
	push_error(msg)
	quit(1)


func _scaffold() -> void:
	var t := _tower
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	for f in range(3, 9):
		t.floors.fill_span(f, 100, 199)
	for f in range(-4, 0):
		t.floors.fill_span(f, 60, 319)
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("local_shaft"), 1, 8, 100)
	t.rooms.add_car(t.ledger, 0, 5, t.rooms._shaft_base(t.rooms.link_at(1, 100)), 1)
	for x in [120, 128, 136]:
		t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("hotel_single"), 3, x)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("recycling"), -4, 60)


func _run() -> void:
	var category := -1
	for c in ToolbarScript.CATEGORIES.size():
		if (ToolbarScript.CATEGORIES[c][1] as Array).has("cogen_plant"):
			category = c
	var button: Button = _toolbar._category_buttons[category]
	await _click_at(button.get_global_rect().get_center())
	await _frames(4)
	var item: Button = _toolbar._item_buttons["cogen_plant"]
	print("MENU cogen_plant | text: ", item.text, " | disabled: ", item.disabled, " | tip: ", item.tooltip_text)
	if not item.is_visible_in_tree() or item.text == "" or item.tooltip_text == "":
		return _fail("menu entry or description missing")
	await _hover(item.get_global_rect().get_center())
	await _frames(50)
	_save(_out + "/build_menu_cogen.png")
	await _click_at(button.get_global_rect().get_center())
	await _frames(2)
	if not await _build("cogen_plant", -1, 100):
		return _fail("plant not built")
	print("SECOND plant refused: ", _tower.rooms.check_place(_tower.grid, _tower.floors, "cogen_plant", -2, 100, 5)["reason"])
	var hotel: int = _tower.grid.cell_at(3, 120)
	print("NOISE on the hotel room above: ", NoiseScript.noise_at(_tower.grid, _tower.rooms, hotel))
	for detailed in [false, true]:
		ViewSettings.set_detailed_graphics(detailed)
		var style := "detailed" if detailed else "classic"
		await _shoot(-1, 150, "cogen_" + style)
	ViewSettings.set_detailed_graphics(true)
	await _shoot(1, 150, "cogen_noise")
	# The extras: the fire-risk tint and the maintenance line while the plant's window is open.
	var plant := Cogen.plant_id(_tower.rooms)
	var rw: RoomWindow = _main.get_node("RoomWindow")
	_tower.cogen.missed_days = 2
	rw.show_room(plant, true)
	await _shoot(1, 150, "cogen_hazard_missed")
	print("HAZARD rects: ", CogenHazard.reach_rects(_tower).size(), " | panel: ", RoomInfo.lines_for(RoomInfo.describe(_tower, plant)))
	_tower.rooms.place_shaft(_tower.grid, _tower.floors, _tower.ledger, 0, CatalogueScript.IDS.find("service_shaft"), -1, 8, 300)
	_tower.cogen.missed_days = 0
	rw.show_room(plant, true)
	await _shoot(1, 150, "cogen_hazard_serviced")
	print("PANEL serviced: ", RoomInfo.lines_for(RoomInfo.describe(_tower, plant)))
	rw.close()
	# The outage card: force the daily roll to hit, step to the next day start and wait for the card to show.
	_tower.stars = maxi(_tower.stars, 3)
	_tower.cogen.one_in = 1
	var days := 0  # steps of 20 ticks
	while _tower.events.open_count() == 0 and days < 400:
		_step(20)  # the card times out after 200 ticks: look often
		days += 1
	await _frames(30)
	print("OUTAGE card open: ", _tower.events.open_count(), " after ", days * 20, " ticks | text: ", _tower.events.kind_def(Cogen.EVENT_KIND)["text"])
	if _tower.events.open_count() == 0:
		return _fail("no outage card opened")
	_save(_out + "/cogen_outage.png")
	ViewSettings.set_detailed_graphics(false)
	quit(0)


func _build(id: String, floor_number: int, x_left: int) -> bool:
	if _ghost.tool != id:
		if not await _pick(id):
			return false
	return await _place(id, floor_number, x_left)


## Presses the real category button and item button of the build menu.
func _pick(id: String) -> bool:
	var category := -1
	for c in ToolbarScript.CATEGORIES.size():
		if (ToolbarScript.CATEGORIES[c][1] as Array).has(id):
			category = c
	var button: Button = _toolbar._category_buttons[category]
	if _toolbar._open_category != category:
		await _click_at(button.get_global_rect().get_center())
		await _frames(4)
	var item: Button = _toolbar._item_buttons[id]
	if item.disabled:
		return false
	await _click_at(item.get_global_rect().get_center())
	await _frames(2)
	if _toolbar._open_category == category:
		await _click_at(button.get_global_rect().get_center())
		await _frames(2)
	return _ghost.tool == id


func _place(id: String, floor_number: int, x_left: int) -> bool:
	var width: int = CatalogueScript.field(id, "width")
	await _focus(floor_number, x_left + width / 2)
	await _frames(20)
	var aimed := false
	var pos := Vector2.ZERO
	for attempt in 8:  # the real pointer can be nudged by the desktop: aim until the ghost is on the cell
		pos = await _focus(floor_number, x_left + width / 2)
		await _move(pos)
		await _frames(2)
		if int(_ghost.result.get("floor", 999)) == floor_number and int(_ghost.result.get("x", -1)) == x_left:
			aimed = true
			break
	print("GHOST ", id, " aimed ", aimed, ": ", _ghost.result)
	var by_pointer := aimed
	if not aimed:  # the desktop pointer would not hold still: use the ghost's own cell entry points (what a click calls)
		print("pointer would not aim; placing through PlacementGhost.hover/press")
		_ghost.hover(floor_number, x_left + width / 2)
		print("GHOST via hover ", id, ": ", _ghost.result)
	if by_pointer:
		_press(pos, true)  # no frame between aim and click, so a stray pointer cannot slip in
		_press(pos, false)
	else:
		_ghost.press(floor_number, x_left + width / 2)
	await _frames(1)
	_step(6)
	await _frames(2)
	var cell: int = _tower.grid.cell_at(floor_number, x_left)
	print("BUILT? ", id, " cell ", cell, " kind ", _tower.rooms.kind_of(cell) if _tower.rooms.has_room(cell) else "-", " balance ", _tower.ledger.balance)
	return cell != 0 and _tower.rooms.has_room(cell) and _tower.rooms.kind_of(cell) == id


func _shoot(floor_number: int, column: int, shot: String) -> void:
	_ghost.set_tool("")
	await _move(Vector2(5, 5))
	await _focus(floor_number, column)
	await _frames(20)
	_save(_out + "/" + shot + ".png")


func _hover(pos: Vector2) -> void:
	await _move(pos)


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = pos - _mouse
	_mouse = pos
	Input.warp_mouse(pos)  # a real window keeps its own pointer; the ghost reads the viewport's
	_send(e)
	await _frames(1)


func _press(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	_send(e)


func _button(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	_send(e)
	await _frames(1)


func _click_at(pos: Vector2) -> void:
	await _move(pos)
	await _button(pos, true)
	await _button(pos, false)


func _cell_screen(floor_number: int, column: int) -> Vector2:
	var world := Vector2((column + 0.5) * VC.CELL_W, (VC.floor_to_row(floor_number) + 0.5) * VC.CELL_H)
	return root.get_canvas_transform() * world


func _focus(floor_number: int, column: int) -> Vector2:
	var centre := root.get_visible_rect().size / 2.0
	_camera.pan_by_screen(_cell_screen(floor_number, column) - centre)
	_camera.force_update_scroll()
	await _frames(1)
	return _cell_screen(floor_number, column)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _step(ticks: int) -> void:
	for i in ticks:
		_driver.run_frame(1.0 / SimDriver.BASE_TICKS_PER_SECOND / SimDriver.SPEEDS[_driver.speed_index] + 0.0001)


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path))
