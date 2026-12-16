extends SceneTree
## Documentation capture for gamepad window navigation (#629): the real main scene in a window, driven only by
## synthetic joypad events fed to PadControls. Writes pad_window_menu.png (the L3 window menu, focus ring and button
## hints) and pad_settings.png (the Settings window on its Sound tab, with the focus ring and glyph hints). Needs a window.
## Run: <godot exe> --windowed --position -20000,-20000 --audio-driver Dummy --path . --script res://tools/capture_pad_windows.gd -- out=docs/shots
## A frame cap ends a hung run.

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


func _tap(pad: PadControls, code: int) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = pressed
		pad.handle(event)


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
	var nav := pad.get_node("PadNav") as PadNav
	(_main.get_node("Hud/SimDriver") as SimDriver).set_paused(true)
	_tap(pad, JOY_BUTTON_LEFT_STICK)  # the window menu
	_tap(pad, JOY_BUTTON_DPAD_DOWN)
	_tap(pad, JOY_BUTTON_DPAD_DOWN)
	await _shot("pad_window_menu")
	_tap(pad, JOY_BUTTON_B)
	_tap(pad, JOY_BUTTON_LEFT_STICK)
	for _i in 5:
		_tap(pad, JOY_BUTTON_DPAD_DOWN)
	_tap(pad, JOY_BUTTON_A)  # Settings
	await _frames(2)
	_tap(pad, JOY_BUTTON_RIGHT_SHOULDER)  # the Sound tab is the one after Display
	await _frames(2)
	for _i in 3:
		if nav.focused() != null and String(nav.focused().name).ends_with("Volume"):
			break
		_tap(pad, JOY_BUTTON_DPAD_DOWN)
	await _shot("pad_settings")
	quit(0)
