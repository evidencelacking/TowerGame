extends SceneTree
## Documentation capture for the second gamepad window pass (#629): the Tower Desk, the View menu, bulk rent, the
## overview map and an event card, each with the focus ring and button hints, driven only by synthetic joypad events.
## Each shot first checks that the pad really is navigating the window it shows, and the run fails if not.
## Needs a window. Run: <godot exe> --windowed --position -20000,-20000 --audio-driver Dummy --path . --script res://tools/capture_pad_629.gd -- out=docs/shots/629
## A frame cap ends a hung run.

const MAX_FRAMES := 900
const TestEvents := preload("res://tests/test_events.gd")

var _out: String = "docs/shots/629"
var _main: Node = null
var _count: int = 0
var _pad: PadControls
var _nav: PadNav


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


func _tap(code: int) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = pressed
		_pad.handle(event)


## Saves a shot of the window the pad is navigating; quits with an error when that is not `expected`.
func _shot(shot_name: String, expected: Control) -> void:
	await _frames(8)
	if expected == null or _nav.window_panel() != expected or _nav.focused() == null:
		push_error("%s: the pad is not navigating the window the shot is meant to show" % shot_name)
		quit(1)
		return
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_out, shot_name]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var code := root.get_texture().get_image().save_png(path)
	print("saved ", path, " code ", code)
	if code != OK:
		quit(1)


## Opens a window from the L3 menu: down to the entry (at most 30 presses), then A.
func _open(entry: String) -> void:
	if not _nav.menu_open():
		_tap(JOY_BUTTON_LEFT_STICK)
		await _frames(2)
	for _i in 30:
		if _nav.focused() != null and String(_nav.focused().name) == entry:
			break
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	await _frames(3)


func _run() -> void:
	await _frames(20)
	CaptureWindow.offscreen(root)
	await _frames(4)
	root.warp_mouse(Vector2(1900, 1000))
	_pad = _main.get_node("PadControls") as PadControls
	_nav = _pad.get_node("PadNav") as PadNav
	(_main.get_node("Hud/SimDriver") as SimDriver).set_paused(true)

	await _open("Desk")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	await _shot("pad_desk", (_main.find_children("*", "TowerDesk", false, false)[0] as TowerDesk).panel)
	_tap(JOY_BUTTON_B)

	await _open("View")
	await _shot("pad_view_menu", (_main.find_children("*", "Toolbar", false, false)[0] as Toolbar).pad_panel())
	_tap(JOY_BUTTON_B)

	await _open("BulkRent")
	await _shot("pad_bulk_rent", (_main.find_children("*", "BulkRent", false, false)[0] as BulkRent).panel)
	_tap(JOY_BUTTON_B)

	await _open("Map")
	await _shot("pad_overview_map", (_main.find_children("*", "OverviewMap", false, false)[0] as OverviewMap).panel)
	_tap(JOY_BUTTON_B)

	var events := _main.find_children("*", "EventWindow", false, false)[0] as EventWindow
	var kind := TestEvents._kind(1, 1000, 0, 1000)
	kind["title"] = "Test notice"
	kind["text"] = "Something happened in the tower."
	kind["labels"] = ["Ignore", "Act"]
	kind["costs"] = [0, 0]
	var event_tower := TestEvents._tower(11, [kind] as Array[Dictionary])
	TestEvents._run(event_tower, 650)
	events.bind(event_tower)
	await _frames(2)
	await _shot("pad_event_card", events.panel)
	quit(0)
