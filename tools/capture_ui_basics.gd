extends SceneTree
## Eye-check captures for #684: the HUD trends, the Goals window with progress bars, and dimmed elevator stops in
## Classic and Detailed. Drives the real main scene from a saved mixed tower. Needs a window.
## Run: <godot exe> --path . --script res://tools/capture_ui_basics.gd -- out=docs/shots/684
## The HUD baselines are set by hand so the arrows show: a capture, not a play state.

const BenchMixed := preload("res://tools/bench_mixed.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const ElevatorView := preload("res://scripts/view/elevator_view.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
static var SAVE: String = UserFiles.path("ui684.sav")
const MAX_FRAMES := 3000

var _out: String = "docs/shots/684"
var _main: Node = null
var _tower: Tower = null
var _cam: TowerCamera = null
var _count: int = 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	CaptureWindow.offscreen(root)
	var t := BenchMixed.build(42)
	for n in 150:
		t.step()
	if not SaveFiles.write(t, SAVE, "ui", false):
		push_error("could not write the fixture save")
		quit(1)
		return
	StartMenu.shown = true
	SaveFiles.pending_load = SAVE
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_count += 1
		if _count > MAX_FRAMES:
			push_error("capture ran past the frame cap")
			quit(1)
			return


func _shot(shot_name: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_out, shot_name]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", root.get_texture().get_image().save_png(path))


func _run() -> void:
	await _frames(20)
	CaptureWindow.offscreen(root)
	var driver := _main.get_node("Hud/SimDriver") as SimDriver
	_tower = driver.tower
	_cam = _main.get_node("TowerCamera") as TowerCamera
	driver.set_paused(true)
	(_main.get_node("PromotionBanner") as CanvasLayer).hide()
	root.warp_mouse(Vector2(1900, 700))
	var tip := _main.get_node("HoverTip")
	tip.set_process(false)
	tip.set("visible", false)
	# Dim stop: switch off a middle stop of the first shaft with at least four stops.
	var dimmed_floor := 0
	var focus_x := 0
	for shaft: Dictionary in ElevatorView.shafts(_tower):
		var id: int = shaft["id"]
		var stops: Array[int] = _tower.rooms.stops_of(id)
		if stops.size() >= 4:
			dimmed_floor = stops[stops.size() / 2]
			_tower.rooms.set_shaft_stop(id, dimmed_floor, false)
			focus_x = _tower.rooms.shaft_x(id)
			break
	print("dimmed floor ", dimmed_floor, " at column ", focus_x)
	for detailed in [false, true]:
		ViewSettings.set_detailed_graphics(detailed)
		await _frames(10)
		_cam.set_zoom_index(TowerCamera.ZOOM_STEPS.find(4))
		_cam.jump_to(Vector2(focus_x * VC.CELL_W, VC.floor_to_row(dimmed_floor) * VC.CELL_H))
		await _frames(6)
		await _shot("dim_stop_%s" % ("detailed" if detailed else "classic"))
	ViewSettings.set_detailed_graphics(false)
	# HUD trends: spend some money and set the people and star baselines below now.
	var hud := _main.get_node("Hud")
	_tower.ledger.charge(_tower.tick, 45000, 0)
	hud.set("_pop_before", _tower.people.count() - 14)
	hud.set("_stars_before", _tower.stars - 1)
	hud.set("_pop_count", -1)
	_cam.set_zoom_index(1)
	await _frames(6)
	await _shot("hud_trends")
	# Goals window opened from the Needs line.
	_tower.stars = 3
	var win := _main.get_node("StarWindow") as StarWindow
	win.open_at_needs()
	await _frames(4)
	await _shot("goals_window")
	win.close()
	quit(0)
