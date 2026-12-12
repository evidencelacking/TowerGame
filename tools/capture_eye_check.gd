extends SceneTree
## Owner eye-check captures (2026-12-12): drives the REAL main scene in a window, loaded from a saved mixed tower, and takes
## screenshots of view features that only a person can judge: shaft floor numbers (#431), the Disruptions view (#487), the heat
## map modes (#488), the overview map (#489), the room look picker (#516) and the toolbar look strip (#525). Needs a window.
## Run: <godot exe> --path . --script res://tools/capture_eye_check.gd -- out=docs/shots/review
## Writes N_<name>.png at 1280x720. Quits with an error when a step cannot be shown, and a frame cap ends a hung run.

const BenchMixed := preload("res://tools/bench_mixed.gd")
const PhotoPlan := preload("res://scripts/view/photo_plan.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const DL := preload("res://scripts/view/disruption_look.gd")
const DisruptionLook := DL
const HeatLook := preload("res://scripts/view/heat_look.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const SAVE := "user://eye_check.sav"
const MAX_FRAMES := 6000  ## A run needing more than this is hung: quit with an error.
const WARM_TICKS := 150  ## About 9:00 on the first weekday: the morning rush is queueing at the lifts.

var _out: String = "docs/shots/review"
var _main: Node = null
var _tower: Tower = null
var _cam: TowerCamera = null
var _count: int = 0
var _failed: bool = false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	_offscreen()
	var t := BenchMixed.build(42)
	for n in WARM_TICKS:
		t.step()
	if not SaveFiles.write(t, SAVE, "eye", false):
		push_error("could not write the fixture save")
		quit(1)
		return
	StartMenu.shown = true
	SaveFiles.pending_load = SAVE
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	_run.call_deferred()


## Keeps the capture window off the owner's screen: the saved display mode is applied at start, so this is
## repeated after the scene has loaded. Launch with --windowed --position -20000,-20000 as well.
func _offscreen() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.position = Vector2i(-20000, -20000)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_count += 1
		if _count > MAX_FRAMES:
			push_error("capture ran past the frame cap")
			quit(1)
			return


func _fail(msg: String) -> void:
	push_error(msg)
	_failed = true
	quit(1)


func _shot(shot_name: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "%s/%s.png" % [_out, shot_name]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var code := img.save_png(path)
	print("saved ", path, " code ", code)
	if code != OK:
		_fail("could not save " + path)


## Centre the camera on a floor and a column at a zoom step (1, 2, 3, 4, 6).
func _look(floor_number: int, column: int, zoom: int) -> void:
	_cam.set_zoom_index(TowerCamera.ZOOM_STEPS.find(zoom))
	_cam.jump_to(Vector2(column * VC.CELL_W, VC.floor_to_row(floor_number) * VC.CELL_H))
	await _frames(4)


func _run() -> void:
	await _frames(20)
	_offscreen()
	var driver := _main.get_node("Hud/SimDriver") as SimDriver
	_tower = driver.tower
	_cam = _main.get_node("TowerCamera") as TowerCamera
	driver.set_paused(true)
	(_main.get_node("PromotionBanner") as CanvasLayer).hide()  # the "5-star tower" card the loaded save raises covers the view
	root.warp_mouse(Vector2(1900, 700))  # over bare ground: no hover window or tooltip in the frames
	var tip := _main.get_node("HoverTip")  # the pointer sits over the tower in a capture: keep its tooltip out of the frame
	tip.set_process(false)
	tip.set("visible", false)
	print("tower tick ", _tower.tick, " rooms ", _tower.rooms.room_ids().size())
	if _tower.rooms.room_ids().size() < 50:
		_fail("the fixture save did not load into the main scene")
		return
	var ghost := _main.get_node("PlacementGhost") as PlacementGhost

	# 431: shaft floor numbers, both styles, a close zoom and a far one
	for detailed in [false, true]:
		ViewSettings.set_detailed_graphics(detailed)
		var style := "detailed" if detailed else "classic"
		await _frames(10)
		await _look(5, 22, 4)
		await _shot("431_shaft_numbers_%s_close" % style)
		await _look(12, 40, 1)
		await _shot("431_shaft_numbers_%s_far" % style)

	# 487: disruptions, hover the worst-off room
	ViewSettings.set_detailed_graphics(false)
	await _frames(10)
	DisruptionLook.on = true
	var best: Dictionary = {}
	for s in DL.suffering_rooms(_tower):
		if best.is_empty() or int(s["points"]) > int(best["points"]):
			best = s
	if best.is_empty():
		_fail("no suffering rooms in the fixture")
		return
	var rect: Rect2i = best["rect"]
	print("hover room ", best["id"], " ", _tower.rooms.kind_of(int(best["id"])), " reasons ", best["reasons"])
	var overlay: DisruptionOverlay = null
	for c in _main.get_node("TowerRenderer").get_children():
		if c is DisruptionOverlay:
			overlay = c
	if overlay == null:
		_fail("no disruption overlay under the renderer")
		return
	overlay.hover_override = int(best["id"])
	_cam.set_zoom_index(1)
	_cam.jump_to(Vector2(rect.get_center()))
	await _frames(6)
	await _shot("487_disruptions_classic")
	ViewSettings.set_detailed_graphics(true)
	await _frames(10)
	await _shot("487_disruptions_detailed")
	DisruptionLook.on = false
	overlay.hover_override = DisruptionOverlay.FOLLOW_MOUSE
	ViewSettings.set_detailed_graphics(false)
	await _frames(6)

	# 488: heat modes over the whole tower, Classic
	var region := PhotoPlan.region_of(_tower)
	_cam.set_zoom_index(0)
	_cam.jump_to(Vector2(region.get_center()))
	await _frames(4)
	var heat_button := _main.find_child("HeatOverlay", true, false) as Button
	if heat_button == null:
		_fail("no heat overlay button on the toolbar")
		return
	print("viewport ", root.get_visible_rect().size, " heat button at ", heat_button.global_position, " size ", heat_button.size, " bar ", (_main.find_child("Bar", true, false) as Control).size)
	for mode: int in [HeatLook.TRAFFIC, HeatLook.RENT, HeatLook.GRADE, HeatLook.HOTEL]:
		for press in HeatLook.MODES:  # the real button cycles Off, Income, Mood, Traffic, Rent, Grade, Hotel
			if HeatLook.mode == mode:
				break
			heat_button.pressed.emit()
			await _frames(1)
		if HeatLook.mode != mode:
			_fail("the heat button never reached " + HeatLook.NAMES[mode])
			return
		await _frames(10)
		await _shot("488_heat_%s" % HeatLook.NAMES[mode].to_lower())
	while HeatLook.mode != HeatLook.OFF:
		heat_button.pressed.emit()
		await _frames(1)

	# 489: the overview map with the Mood and the Hotel filters
	var map := _main.get_node("OverviewMap") as OverviewMap
	OverviewMap.open = true
	await _look(10, 40, 2)
	map.set_filter(HeatLook.MOOD)
	await _frames(10)
	if not map.panel.visible:
		_fail("the overview map did not open")
		return
	await _shot("489_overview_map_mood")
	map.set_filter(HeatLook.HOTEL)
	await _frames(10)
	await _shot("489_overview_map_hotel")
	OverviewMap.open = false
	await _frames(4)

	# 516: the look picker in a room window (an office)
	var office := -1
	for id: int in _tower.rooms.room_ids():
		if _tower.rooms.kind_of(id) == "office" and _tower.grid.has_occupant(id):
			office = id
			break
	var rw := _main.get_node("RoomWindow") as RoomWindow
	await _look(5, 30, 2)
	root.warp_mouse(Vector2(1900, 700))
	rw.show_room(office, true)
	await _frames(6)
	if not rw.is_open():
		_fail("the room window did not open")
		return
	await _shot("516_room_look_picker")
	rw.step_look(1)
	await _frames(6)
	await _shot("516_room_look_picker_next")
	rw.close()

	# 525: the toolbar look strip with the shop tool
	ghost.set_tool("retail")
	await _look(5, 215, 2)  # past the built columns: floor with no room, so the ghost is valid
	root.warp_mouse(Vector2(960, 540))  # the placement ghost follows the pointer
	await _frames(10)
	if not Toolbar.has_looks("retail"):
		_fail("the shop tool offers no looks")
		return
	await _shot("525_toolbar_look_strip")
	ghost.set_look_for("retail", 5)
	await _frames(6)
	await _shot("525_toolbar_look_strip_pick")
	ghost.set_tool("")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("done")
	quit(0)
