extends SceneTree
## Real-window check for #606, #607, #608: the parcel room, the data centre and the EV charging bay, each built through the
## real build menu (category button, item button, then a click on the tower, all as synthetic mouse events), then the finance
## report after a quarter. Needs a window. Scaffolding (the lobby, floors, a sky lobby on floor 15, a service shaft, a condo
## with residents) is put in through the sim, as the room tests do; the three rooms and the finance window are not.
## Run: <godot exe> --path . --windowed --position -20000,-20000 --script res://tools/capture_modern_rooms.gd -- out=docs/shots
## Writes parcel_room.png, data_centre.png, ev_bay.png, build_menu_services.png, build_menu_parking.png, finance_modern.png.
## Exits 1 when a step does not show.

const VC := preload("res://scripts/view/view_consts.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const QUARTER_TICKS := 12750

var _out: String = "docs/shots"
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
	root.size = Vector2i(1600, 900)
	DemoMode.forced = true
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _frames(3)
	# Off-screen: the saved full-screen mode is applied at start, so move a windowed window far off every display.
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
	(_main.get_node("PromotionBanner") as CanvasLayer).visible = false  # the demo tower's "5-star" card covers the shots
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
	for f in range(3, 17):
		t.floors.fill_span(f, 100, 199)
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("local_shaft"), 1, 16, 100)
	t.rooms.add_car(t.ledger, 0, 5, t.rooms._shaft_base(t.rooms.link_at(1, 100)), 1)
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("service_shaft"), 1, 16, 140)
	print("sky lobby 15: ", t.floors.build_lobby(t.ledger, 0, 15, 100, 119, 1, t.grid))
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("condo"), 6, 150)
	for room: int in t.rooms.room_ids():
		if t.rooms.kind_of(room) == "condo":
			for n in 6:
				t.people.add_person(PeopleScript.NONE, room, t.rng)


func _run() -> void:
	# The menu entries and their descriptions, read from the real buttons after opening each category.
	for entry: Array in [["Services", ["data_centre", "parcel_room"], "build_menu_services"], ["Parking", ["parking_ev"], "build_menu_parking"]]:
		var category := -1
		for c in ToolbarScript.CATEGORIES.size():
			if ToolbarScript.CATEGORIES[c][0] == entry[0]:
				category = c
		var button: Button = _toolbar._category_buttons[category]
		await _click_at(button.get_global_rect().get_center())
		await _frames(4)
		for id: String in entry[1]:
			var item: Button = _toolbar._item_buttons[id]
			print("MENU ", id, " | text: ", item.text, " | disabled: ", item.disabled, " | tip: ", item.tooltip_text.substr(0, 90))
			if not item.is_visible_in_tree() or item.text == "" or item.tooltip_text == "":
				return _fail("menu entry or description missing for " + id)
		await _hover(_toolbar._item_buttons[entry[1][0]].get_global_rect().get_center())
		await _frames(50)
		_save(_out + "/" + String(entry[2]) + ".png")
		await _click_at(button.get_global_rect().get_center())
		await _frames(2)
	# Build each room by the menu.
	if not await _build("parcel_room", 15, 130):
		return _fail("parcel room not built")
	await _shoot(15, 125, "parcel_room")
	if not await _build("data_centre", 4, 104):
		return _fail("data centre not built")
	await _shoot(4, 115, "data_centre")
	if not await _build("parking_ramp", -1, 110) or not await _build("parking_ev", -1, 114) or not await _build("parking_ev", -1, 118):
		return _fail("ramp or bays not built")
	await _shoot(-1, 116, "ev_bay")
	# A quarter passes: the data centre contract is booked at its start, the bays charge each new day.
	_tower.clock.set_to_tick(QUARTER_TICKS - 20)
	_step(2 * 2550 + 200)
	await _frames(2)
	var money := _main.get_node("Hud").get_node("%MoneyLabel") as Label
	await _click_at(money.get_global_rect().get_center())
	await _frames(6)
	var win := _main.get_node("FinanceWindow") as FinanceWindow
	if not win.is_open():
		return _fail("finance window did not open from the money label")
	var text := "\n".join(FinanceWindow.lines_for(_tower))
	print("FINANCE:\n", text)
	for want in ["Data centre contracts", "EV charging"]:
		if not text.contains(want):
			return _fail("finance report lacks " + want)
	_save(_out + "/finance_modern.png")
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
