extends SceneTree
## Captures for #142: the Grade overlay (food and shops by customers, the rest by stress) in Classic and Detailed over the
## whole tower and a close-up, from a saved mixed tower in the real main scene. Needs a window; launch it windowed and off screen.
## Writes 142_grade_<style>_<view>.png. The mode is set in memory only, so the saved colour vision choice is never changed.

const BenchMixed := preload("res://tools/bench_mixed.gd")
const PhotoPlan := preload("res://scripts/view/photo_plan.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const HeatLook := preload("res://scripts/view/heat_look.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const CV := preload("res://scripts/view/colour_vision.gd")
static var SAVE: String = UserFiles.path("colour_vision.sav")
const MAX_FRAMES := 6000  ## A run needing more than this is hung: quit with an error.
const WARM_TICKS := 150  ## About 9:00 on the first weekday: the morning rush is queueing at the lifts.

var _out: String = "docs/shots"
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
	var cat := preload("res://scripts/sim/room_catalogue.gd")
	var x := 210
	for kind: String in ["restaurant", "retail", "fast_food", "restaurant", "retail", "fast_food"]:
		var w: int = cat.field(kind, "width")
		var placed: int = t.rooms.place_room(t.grid, t.floors, t.ledger, 0, cat.IDS.find(kind), 3, x)
		print("place ", kind, " at ", x, " -> ", placed)
		if placed == 0:
			var id: int = t.grid.cell_at(3, x)
			var prof: Dictionary = t.commerce.PROFILES[kind]
			var pick: int = ((x - 210) / 8) % 3  ## 0 A, 1 B, 2 C: all three letters show.
			t.commerce._last_day[id] = [int(prof["grade_a"]), int(prof["grade_b"]), 0][pick]
		x += w + 1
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
	(_main.get_node("RoomWindow") as RoomWindow).close()  # the window of the room under the pointer would cover the shot
	var region := PhotoPlan.region_of(_tower)
	_cam.set_zoom_index(0)
	_cam.jump_to(Vector2(region.get_center()))
	await _frames(4)
	HeatLook.mode = HeatLook.OFF
	var bar := _main.get_node("Toolbar")
	while HeatLook.mode != HeatLook.GRADE:
		bar.cycle_heat()  ## through the toolbar so the legend shows
	var saved_style := ViewSettings.detailed_graphics
	for detailed: bool in [false, true]:
		ViewSettings.detailed_graphics = detailed
		var style := "detailed" if detailed else "classic"
		_cam.set_zoom_index(0)
		_cam.jump_to(Vector2(region.get_center()))
		await _frames(10)
		await _shot("142_grade_%s_tower" % style)
		_cam.set_zoom_index(TowerCamera.ZOOM_STEPS.find(2))
		_cam.jump_to(Vector2(260 * VC.CELL_W, VC.floor_to_row(3) * VC.CELL_H))
		await _frames(10)
		await _shot("142_grade_%s_close" % style)
	ViewSettings.detailed_graphics = saved_style
	HeatLook.mode = HeatLook.OFF
	if not _failed:
		quit(0)
