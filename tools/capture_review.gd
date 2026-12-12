extends SceneTree
## Review captures: drives the real game scene (main.tscn in demo mode, so the HUD, toolbar and every window are the
## real ones) in a window to the state an issue's "Done when" asks the owner to look at, and saves scaled PNGs.
## Needs a window (headless has no renderer). The tower is built through the sim's own placement calls, written to a
## temporary save and loaded into the running game, so nothing in the sim is faked.
## Run: <godot exe> --path . --windowed --position -20000,-20000 --script res://tools/capture_review.gd -- shot=outdoors out=docs/shots/review
## One scenario per run (shot=NAME runs _shot_NAME), so a failure stays local. Exit code 1 when a step failed.
## Options: width=N output width (default 1280), classic=1 uses the Classic graphics style.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const ViewSettingsScript := preload("res://scripts/view/view_settings.gd")
const TransitLook := preload("res://scripts/view/transit_look.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const TMP_SAVE := "user://review_capture.sav"
const DAY_TICKS := 2550

var _shot: String = ""
var _out: String = "docs/shots/review"
var _width: int = 1280
var _classic: bool = false
var _main: Node = null
var _driver: SimDriver = null
var _tower: TowerSim = null
var _camera: TowerCamera = null
var _failed: bool = false
var _built: TowerSim = null  ## The tower last adopted, to rewind to.


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("shot="):
			_shot = arg.get_slice("=", 1)
		elif arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg.begins_with("width="):
			_width = int(arg.get_slice("=", 1))
		elif arg == "classic=1":
			_classic = true
	root.size = Vector2i(1920, 1080)
	DemoMode.forced = true
	ViewSettingsScript.detailed_graphics = not _classic
	_run()


func _run() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	ViewSettingsScript.detailed_graphics = not _classic  # the toolbar has loaded the saved setting by now; set it without saving
	UiSkin.apply(ViewSettingsScript.detailed_graphics)
	await _frames(2)
	# Keep the window off the owner's screen: DisplaySettings has applied the saved full-screen mode by now.
	get_root().mode = Window.MODE_WINDOWED
	get_root().size = Vector2i(1920, 1080)
	get_root().position = Vector2i(-20000, -20000)
	await _frames(3)
	_driver = _main.get_node("Hud/SimDriver")
	_camera = _main.get_node("TowerCamera")
	_driver.autosave_enabled = false
	_driver.set_paused(true)
	var banner := _main.get_node_or_null("PromotionBanner") as CanvasLayer
	if banner != null:
		banner.visible = false  # the "now a 5-star tower" card of the demo tower
	if not has_method("_shot_" + _shot):
		push_error("no shot named " + _shot)
		quit(2)
		return
	await call("_shot_" + _shot)
	quit(1 if _failed else 0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


## Replaces the running game's tower with `built` (through a save, as a player's load does).
func _adopt(built: TowerSim) -> void:
	_built = built
	_tower = _driver.tower
	if not SaveFiles.write(built, TMP_SAVE, "review", true) or not SaveFiles.load_into(_tower, TMP_SAVE):
		push_error("could not load the capture tower")
		_failed = true
	await _frames(3)


## Steps the sim until the clock stands at a tick of the day (at most two days).
func _step_to_day_tick(day_tick: int) -> void:
	for i: int in 2 * DAY_TICKS:
		if _tower.clock.tick_of_day() == day_tick:
			return
		_tower.step()
	push_error("never reached day tick %d" % day_tick)
	_failed = true


## Steps the sim until the clock shows a minute of the day.
func _step_to_minute(minute: int) -> void:
	for i: int in 2 * DAY_TICKS:
		if _tower.clock.minute_of_day() == minute:
			return
		_tower.step()
	push_error("never reached minute %d" % minute)
	_failed = true


func _look(floor_number: int, column: int, zoom: int) -> void:
	_camera.set_zoom_index(TowerCamera.ZOOM_STEPS.find(zoom))
	_camera.jump_to(Vector2(column * VC.CELL_W, VC.floor_to_row(floor_number) * VC.CELL_H))
	await _frames(1)


func _snap(file_name: String) -> void:
	await _frames(8)
	var img := root.get_texture().get_image()
	if _width > 0 and img.get_width() > _width:
		img.resize(_width, img.get_height() * _width / img.get_width(), Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(_out)
	var path := "%s/%s.png" % [_out, file_name]
	var code := img.save_png(path)
	print("saved ", path, " ", img.get_width(), "x", img.get_height(), " code ", code)
	if code != OK:
		_failed = true


func _stairs(t: TowerSim, flights: Array) -> void:
	for flight: Array in flights:
		var code := t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, flight[0], flight[1])
		if code != RoomsScript.OK:
			push_error("could not place stairs at %d,%d: %d" % [flight[0], flight[1], code])
			_failed = true


func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	var code := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)
	if code != RoomsScript.OK:
		push_error("could not place %s at %d,%d: %d" % [kind, floor_number, x, code])
		_failed = true
	return code


func _base(columns_to: int = 163) -> TowerSim:
	var t := TowerSim.new(42, DemoMode.FUNDS)
	t.stars = 5
	t.floors.build_lobby(t.ledger, 0, 1, 100, columns_to, 2)
	return t


# ---------------------------------------------------------------- #320 outdoor spaces

func _shot_outdoors() -> void:
	var t := _base(179)
	for f: int in [3, 4, 5]:
		t.floors.fill_span(f, 100, 179)
	t.floors.fill_span(6, 130, 179)
	_stairs(t, [[1, 100], [2, 104], [3, 160], [4, 164], [5, 168]])
	_put(t, "office", 3, 110)
	_put(t, "office", 3, 130)
	_put(t, "condo", 4, 110)
	_put(t, "condo", 4, 130)
	_put(t, "roof_deck", 6, 130)
	_put(t, "pool_deck", 6, 148)
	_put(t, "garden", 5, 100)
	_put(t, "playground", 5, 118)
	await _adopt(t)
	_step_to_minute(12 * 60)
	await _look(5, 140, 2)
	await _snap("320_outdoors_roof_and_setback")
	await _look(5, 135, 1)
	await _snap("320_outdoors_zoom1")


# ---------------------------------------------------------------- #361 and #382 transit

func _metro_tower() -> TowerSim:
	var t := _base(163)
	t.floors.fill_span(3, 100, 163)
	_put(t, "metro", -1, 0)
	_stairs(t, [[-1, 100], [1, 104], [2, 108]])
	_put(t, "fast_food", 3, 104)
	_put(t, "retail", 3, 120)
	_put(t, "restaurant", 3, 140)
	t.refresh_reach()
	return t


func _parking_tower() -> TowerSim:
	var t := _base(163)
	t.floors.fill_span(3, 100, 163)
	_put(t, "parking_ramp", -1, 120)
	for x: int in [124, 128, 132, 136, 140, 144]:
		_put(t, "parking_space", -1, x)
	t.floors.fill_span(-1, 148, 163)
	_stairs(t, [[-1, 156], [1, 104], [2, 108]])
	_put(t, "office", 3, 110)
	t.refresh_reach()
	return t


## Steps the sim through a day and returns the day tick with the most transit items of kind `want`
## ("w" walkers, "t" trains, "c" cars), leaving the clock at the end of the day.
func _busiest_tick(want: String) -> int:
	var look := TransitLook.new()
	var best := -1
	var best_at := 0
	var none: Array[Dictionary] = []
	for i: int in DAY_TICKS:
		_tower.step()
		var n := 0
		for item: Dictionary in look.scene(_tower, none, Rect2()):
			if item["k"] == want:
				n += 1
		if n > best:
			best = n
			best_at = _tower.clock.tick_of_day()
	print("busiest ", want, ": ", best, " at day tick ", best_at)
	return best_at


## Finds the busiest tick of the first day, then reloads the built tower and steps to it (the look depends on the day).
func _go_busiest(want: String) -> void:
	var at := _busiest_tick(want)
	await _adopt(_built)
	_step_to_day_tick(at)


func _shot_metro() -> void:
	await _adopt(_metro_tower())
	await _go_busiest("w")
	await _look(-1, 130, 1)
	await _snap("361_metro_train_in_station")
	await _look(-1, 130, 4)
	await _snap("361_metro_closeup")


func _shot_transit() -> void:
	await _adopt(_parking_tower())
	await _go_busiest("c")
	var none: Array[Dictionary] = []
	for item: Dictionary in TransitLook.new().scene(_tower, none, Rect2()):
		print("item ", item)
	await _look(-1, 125, 4)
	await _snap("382_parking_cars")
	await _go_busiest("w")
	await _look(-1, 135, 4)
	await _snap("382_parking_drivers_walking")
	await _adopt(_metro_tower())
	await _go_busiest("w")
	await _look(-1, 110, 4)
	await _snap("382_metro_walkers")


# ---------------------------------------------------------------- helpers for rows of rooms

## Places kinds one after another on a floor from column x; returns the room ids.
func _row(t: TowerSim, floor_number: int, x: int, kinds: Array, gap: int = 0) -> Array[int]:
	var ids: Array[int] = []
	for kind: String in kinds:
		if _put(t, kind, floor_number, x) == RoomsScript.OK:
			ids.append(t.rooms.last_placed)
		x += int(Catalogue.field(kind, "width")) + gap
	return ids


func _open_window(node_name: String) -> void:
	var window: Node = _main.get_node(node_name)
	window.call("open")


# ---------------------------------------------------------------- #155 native-shape look of each new room kind

func _shot_kinds() -> void:
	var t := _base(199)
	for f: int in range(3, 8):
		t.floors.fill_span(f, 100, 199)
	_stairs(t, [[1, 100], [2, 104], [3, 108], [4, 112], [5, 116], [6, 120]])
	_row(t, 3, 124, ["hotel_single", "hotel_single", "hotel_single", "hotel_twin", "hotel_twin", "hotel_suite", "hotel_suite"])
	_row(t, 4, 124, ["hotel_single", "hotel_single", "hotel_single", "hotel_twin", "hotel_twin", "hotel_suite", "hotel_suite"])
	_row(t, 5, 124, ["fast_food", "restaurant", "retail", "retail"], 1)
	_row(t, 6, 124, ["security", "medical"], 1)
	var shaft := t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("service_shaft"), 1, 6, 192)
	if shaft != RoomsScript.OK:
		push_error("service shaft refused: %d" % shaft)
		_failed = true
	for id: int in t.rooms.shaft_ids():
		var stops: Array = t.rooms.stops_of(id)
		if not stops.is_empty():
			t.rooms.add_car(t.ledger, 0, Catalogue.IDS.find("service_car"), id, stops[0])
	t.refresh_reach()
	await _adopt(t)
	_step_to_minute(18 * 60)  # evening of day 1: guests check in
	for i: int in 2 * DAY_TICKS:  # then on to the morning after check-out: the rooms stand dirty
		_tower.step()
		if _tower.clock.minute_of_day() == 11 * 60 and _tower.tick > DAY_TICKS:
			break
	var dirty := 0
	var singles: Array[int] = []
	for id: int in _tower.rooms.room_ids():
		if _tower.rooms.kind_of(id) == "hotel_single":
			singles.append(id)
		if _tower.hotel.is_dirty(id):
			dirty += 1
	var states: Array[int] = []
	for id: int in singles:
		states.append(_tower.hotel.state_of(id))
	print("dirty hotel rooms: ", dirty, " single states ", states, " hour ", _tower.clock.hour(), " tick ", _tower.tick)
	if singles.size() >= 2:
		_tower.pests._add(singles[singles.size() - 1])  # one room with pests
	var zooms: Array = [1, 2, 3, 4] if _classic else [1, 2, 4]
	for z: int in zooms:
		await _look(5, 148, z)
		await _snap("155_kinds_%s_zoom%d" % ["classic" if _classic else "detailed", z])


# ---------------------------------------------------------------- #215 event dialogs (a real street-festival card)

func _shot_event() -> void:
	var t := _base(199)
	t.floors.fill_span(3, 100, 199)
	_stairs(t, [[1, 100], [2, 104]])
	_row(t, 3, 110, ["fast_food", "restaurant", "retail", "retail"], 1)
	t.refresh_reach()
	await _adopt(t)
	_tower.festival.one_in = 1  # the card is drawn on the last weekday, so make it certain
	var opened := false
	for i: int in 8 * DAY_TICKS:
		_tower.step()
		if not _tower.events.open_events().is_empty():
			opened = true
			break
	if not opened:
		push_error("no event card opened")
		_failed = true
	await _frames(4)
	await _look(3, 130, 1)
	await _snap("215_event_card_zoom1")
	await _look(3, 130, 2)
	await _snap("215_event_card_zoom2")
	# Pressing a choice queues the command: the card goes after the next tick.
	var button := _main.get_node("EventWindow").find_child("Choice*_1", true, false) as Button
	if button != null:
		button.pressed.emit()
		_tower.step()
		await _frames(4)
		await _snap("215_event_card_answered")
	else:
		print("no choice button found")


# ---------------------------------------------------------------- #223 alert markers (a fire off screen)

func _shot_alerts() -> void:
	var t := _base(163)
	for f: int in range(3, 32):
		t.floors.fill_span(f, 100, 163)
	_put(t, "security", 3, 110)
	_put(t, "office", 30, 110)
	t.refresh_reach()
	await _adopt(t)
	var tower := _tower
	tower.events.kinds[0]["chance_of"] = func() -> int: return 100000 if tower.fire.state_ints()[1] == 0 else 0
	var burning := false
	for i: int in 3000:
		_tower.step()
		if not _tower.fire.burning_rooms().is_empty():
			burning = true
			break
	if not burning:
		push_error("no fire broke out")
		_failed = true
	await _look(2, 130, 1)
	await _frames(6)
	await _snap("223_alert_marker_offscreen")
	var button := _main.get_node("AlertMarkers").find_child("Alert*", true, false) as Button
	if button != null:
		button.pressed.emit()
		(_main.get_node("FireDialog") as CanvasItem).hide()  # the card stands over the room; the shot is of where the camera went
		await _frames(6)
		await _snap("223_alert_marker_after_click")
	else:
		push_error("no alert marker shown")
		_failed = true


# ---------------------------------------------------------------- #222 the Q4 weekend night fly-past, #221 rain

func _night_tower() -> TowerSim:
	var t := _base(199)
	for f: int in range(3, 7):
		t.floors.fill_span(f, 100, 199)
	_stairs(t, [[1, 100], [2, 104], [3, 108], [4, 112], [5, 116]])
	_row(t, 3, 124, ["office", "office", "condo", "condo"], 1)
	_row(t, 4, 124, ["hotel_single", "hotel_single", "hotel_twin"])
	t.refresh_reach()
	return t


func _shot_flypast() -> void:
	await _adopt(_night_tower())
	var reached := false
	for i: int in 40 * DAY_TICKS:
		_tower.step()
		var c := _tower.clock
		if c.quarter() == 4 and c.is_weekend() and c.minute_of_day() >= 21 * 60 + 40:
			reached = true
			break
	if not reached or not Weather.flypast_now(_tower.clock):
		push_error("never reached the Q4 weekend window")
		_failed = true
	print("fly-past progress ", Weather.flypast_progress(_tower.clock), " at ", _tower.clock.hour(), ":", _tower.clock.minute())
	await _look(8, 140, 1)
	await _snap("222_flypast_a")
	for i: int in 10:  # about half an hour of sim time on (a night tick spans about 3 minutes)
		_tower.step()
	print("fly-past progress ", Weather.flypast_progress(_tower.clock))
	await _snap("222_flypast_b")


func _shot_rain() -> void:
	await _adopt(_night_tower())
	var wet := false
	for i: int in 60 * DAY_TICKS:
		_tower.step()
		if _tower.weather.is_raining(_tower.clock) and _tower.clock.hour() >= 9 and _tower.clock.hour() < 16:
			wet = true
			break
	if not wet:
		push_error("no rain within 60 days")
		_failed = true
	print("rain periods today ", _tower.weather.rain_periods(), " clock ", _tower.clock.hour(), ":", _tower.clock.minute())
	await _frames(20)
	await _look(4, 140, 1)
	await _snap("221_rain_zoom1")
	await _look(4, 140, 2)
	await _snap("221_rain_zoom2")
	# Dry for comparison: step on until it stops raining.
	for i: int in 4 * DAY_TICKS:
		_tower.step()
		if not _tower.weather.is_raining(_tower.clock) and _tower.clock.hour() >= 9 and _tower.clock.hour() < 16:
			break
	await _frames(10)
	await _snap("221_dry_zoom2")


# ---------------------------------------------------------------- #33 the weekend wedding finale

func _shot_wedding() -> void:
	var t := _base(163)
	for f: int in range(3, 101):
		t.floors.fill_span(f, 100, 163)
	for sky: int in [15, 30, 45, 60, 75, 90]:
		t.floors.build_lobby(t.ledger, 0, sky, 100, 163, 1)
	var local := Catalogue.IDS.find("local_shaft")
	var express := Catalogue.IDS.find("express_shaft")
	var zones: Array = [[1, 14], [15, 29], [30, 44], [45, 59], [60, 74], [75, 89], [90, 99]]
	for z: int in zones.size():
		var code := t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, local, zones[z][0], zones[z][1], 130 + 10 * (z % 2))
		if code != RoomsScript.OK:
			push_error("local shaft %s refused: %d" % [str(zones[z]), code])
			_failed = true
	var code := t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, express, 1, 90, 120)
	if code != RoomsScript.OK:
		push_error("express shaft refused: %d" % code)
		_failed = true
	for id: int in t.rooms.shaft_ids():
		var stops: Array = t.rooms.stops_of(id)
		if not stops.is_empty():
			t.rooms.add_car(t.ledger, 0, Catalogue.IDS.find("express_car") if id == t.rooms.shaft_ids()[-1] else Catalogue.IDS.find("local_car"), id, stops[0])
	_stairs(t, [[99, 150]])
	_put(t, "cathedral", 100, 110)
	t.refresh_reach()
	t.wedding.load_ints([1, 0, 0, 0])  # the wedding is set (the gate itself, 15,000 people, is covered by the sim tests)
	await _adopt(t)
	print("cathedral ready: ", _tower.cathedral_ready(), " scheduled: ", _tower.wedding.is_scheduled())
	_open_window("StarWindow")
	await _look(97, 130, 1)
	await _snap("33_wedding_set_goals_window")
	(_main.get_node("StarWindow") as Node).call("close")
	# On to the weekend: guests arrive from 11:00 and the ceremony ends at 13:00.
	for i: int in 12 * DAY_TICKS:
		_tower.step()
		if _tower.wedding.is_day() and _tower.clock.minute_of_day() >= 11 * 60 + 30:
			break
	print("wedding day: ", _tower.wedding.is_day(), " guests arrived ", _tower.wedding.arrived(), " at ", _tower.clock.hour(), ":", _tower.clock.minute())
	await _look(97, 130, 1)
	await _snap("33_wedding_day_guests_arriving")
	for i: int in 400:
		_tower.step()
		if _tower.wedding.top_rank():
			break
	print("top rank: ", _tower.wedding.top_rank())
	await _frames(40)
	await _snap("33_wedding_celebration")
	await _frames(50)
	await _snap("33_wedding_celebration_later")


# ---------------------------------------------------------------- #275 variants, #276 joined suites, #302 detailed batch 1

func _shot_suites() -> void:
	var t := _base(199)
	for f: int in range(3, 8):
		t.floors.fill_span(f, 100, 199)
	_stairs(t, [[1, 100], [2, 104], [3, 108], [4, 112], [5, 116], [6, 120]])
	_row(t, 3, 124, ["office", "office", "office", "office", "office"])  # touching: one suite
	_row(t, 4, 124, ["office", "office", "office", "office", "office"], 1)  # a gap between each: single rooms, their own looks
	_row(t, 5, 124, ["restaurant", "restaurant", "restaurant"], 1)
	_row(t, 6, 124, ["retail", "retail", "retail", "retail", "retail"], 1)
	t.refresh_reach()
	await _adopt(t)
	for i: int in 2 * DAY_TICKS:  # a day and a bit: tenants move in, and it is mid-morning on day 2
		_tower.step()
		if _tower.tick > DAY_TICKS and _tower.clock.minute_of_day() == 10 * 60 + 15:
			break
	var zooms: Array = [2, 4]
	for z: int in zooms:
		await _look(5, 160, z)
		await _snap("275_276_variants_and_suites_%s_zoom%d" % ["classic" if _classic else "detailed", z])


# ---------------------------------------------------------------- #228 elevator shafts: click to place, drag the ends, machine rooms

var _mouse: Vector2 = Vector2.ZERO


func _cell_screen(floor_number: int, column: int) -> Vector2:
	var world := Vector2((column + 0.5) * VC.CELL_W, (VC.floor_to_row(floor_number) + 0.5) * VC.CELL_H)
	return root.get_canvas_transform() * world


func _mouse_move(pos: Vector2) -> void:
	# The viewport follows the OS pointer, which a synthetic motion event does not move, so warp it (and send the event too).
	Input.warp_mouse(pos)
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = pos - _mouse
	_mouse = pos
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(3)


func _mouse_button(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(2)


func _shot_shafts() -> void:
	var t := _base(199)
	for f: int in range(3, 12):
		t.floors.fill_span(f, 100, 199)
	_stairs(t, [[1, 100]])
	var local := Catalogue.IDS.find("local_shaft")
	var code := t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, local, 1, 4, 140)
	if code != RoomsScript.OK:
		push_error("shaft refused: %d" % code)
		_failed = true
	t.refresh_reach()
	await _adopt(t)
	var ghost: PlacementGhost = _main.get_node("PlacementGhost")
	ghost.set_tool("local_shaft")
	await _look(6, 140, 2)
	await _mouse_move(_cell_screen(10, 175))
	await _snap("228_shaft_machine_rooms")
	# 2. Hovering empty ground with the shaft tool shows the one-floor ghost a click would place; the click places it.
	await _mouse_move(_cell_screen(7, 160))
	await _snap("228_shaft_click_ghost")
	await _mouse_button(_cell_screen(7, 160), true)
	await _mouse_button(_cell_screen(7, 160), false)
	_tower.step()
	_tower.step()
	await _frames(4)
	await _snap("228_shaft_click_placed")
	# 3. Press on the machine room above the first shaft and drag it up: the ghost shows the new span, caps and cost.
	var from := _cell_screen(5, 140)
	await _mouse_move(from)
	await _mouse_button(from, true)
	for i: int in range(1, 9):
		await _mouse_move(from.lerp(_cell_screen(9, 140), float(i) / 8.0))
	await _snap("228_shaft_drag_end_ghost")
	await _mouse_button(_cell_screen(9, 140), false)
	_tower.step()
	_tower.step()
	await _frames(4)
	await _snap("228_shaft_dragged_taller")
