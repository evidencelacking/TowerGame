extends SceneTree
## Documentation capture for the touch ghost (#630): the real main scene in a window, driven only by synthetic
## touch events fed to TouchControls: a tap with the lobby tool puts the ghost down with Place and Cancel beside it. Needs a window.
## Run: <godot exe> --windowed --position -20000,-20000 --audio-driver Dummy --path . --script res://tools/capture_touch.gd -- out=docs/shots
## Writes touch_ghost.png. A frame cap ends a hung run.

const MAX_FRAMES := 600

var _out: String = "docs/shots"
var _main: Node = null
var _count: int = 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	StartMenu.shown = true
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
	var code := root.get_texture().get_image().save_png(path)
	print("saved ", path, " code ", code)
	if code != OK:
		quit(1)


func _run() -> void:
	await _frames(20)
	CaptureWindow.offscreen(root)
	await _frames(4)
	root.warp_mouse(Vector2(1900, 1000))
	var touch := _main.get_node("TouchControls") as TouchControls
	var ghost := _main.get_node("PlacementGhost") as PlacementGhost
	(_main.get_node("Hud/SimDriver") as SimDriver).set_paused(true)
	ghost.set_tool("lobby")
	var cursor := BuildCursor.new()
	cursor.set_cell(1, 150)
	var spot: Vector2 = root.get_canvas_transform() * cursor.world_rect(false).get_center()
	var down := InputEventScreenTouch.new()
	down.position = spot
	down.pressed = true
	touch.handle(down)
	var up := InputEventScreenTouch.new()
	up.position = spot
	touch.handle(up)
	await _shot("touch_ghost")
	quit(0)
