extends SceneTree
## Documentation capture for the gamepad build cursor (#628): the real main scene in a window, driven only by synthetic
## joypad events fed to PadControls: the menu highlight, then a lobby being stretched with the cursor. Needs a window.
## Run: <godot exe> --windowed --position -20000,-20000 --audio-driver Dummy --path . --script res://tools/capture_pad.gd -- out=docs/shots
## Writes pad_menu.png and pad_cursor.png. A frame cap ends a hung run.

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


func _button(code: int, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = code
	event.pressed = pressed
	return event


func _tap(pad: PadControls, code: int) -> void:
	pad.handle(_button(code, true))
	pad.handle(_button(code, false))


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
	var pad := _main.get_node("PadControls") as PadControls
	var ghost := _main.get_node("PlacementGhost") as PlacementGhost
	(_main.get_node("Hud/SimDriver") as SimDriver).set_paused(true)
	_tap(pad, JOY_BUTTON_A)  # opens the build menu
	_tap(pad, JOY_BUTTON_DPAD_DOWN)
	await _shot("pad_menu")
	_tap(pad, JOY_BUTTON_A)  # picks the floor tool? slot 1 of Structure
	_tap(pad, JOY_BUTTON_B)
	_tap(pad, JOY_BUTTON_A)
	_tap(pad, JOY_BUTTON_A)  # lobby tool, cursor handed to the pad
	ghost.build_cursor.set_cell(1, 160)
	pad.handle(_button(JOY_BUTTON_RIGHT_STICK, true))
	for i in 12:
		pad.handle(_button(JOY_BUTTON_DPAD_UP, true))
		pad.step(0.0)
		pad.handle(_button(JOY_BUTTON_DPAD_UP, false))
		pad.step(0.0)
	pad.handle(_button(JOY_BUTTON_RIGHT_STICK, false))
	await _shot("pad_cursor")
	quit(0)
