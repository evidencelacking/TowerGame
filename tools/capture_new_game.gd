extends SceneTree
## Documentation capture for #639: the New Game setup screen, opened by pressing the real New game button, on Easy and on
## Custom with a few knobs moved. Needs a window (headless has no renderer), kept off-screen: launch with
## `--windowed --position -20000,-20000`; the script then forces WINDOWED, 1920x1080 at that position after the first frame,
## because DisplaySettings applies the saved full-screen mode at start. Nothing reaches user://settings.cfg.
## Add --audio-driver Dummy to any windowed run (owner rule: no sound).
## Run: <godot exe> --path . --windowed --position -20000,-20000 --script res://tools/capture_new_game.gd -- out=docs/shots
## Writes new_game_easy.png and new_game_custom.png. Quits with an error when the screen does not show.

const OFFSCREEN := Vector2i(-20000, -20000)
const SIZE := Vector2i(1920, 1080)

var _out: String = "docs/shots"
var _frames: int = 0
var _stage: int = 0
var _main: Node = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	NewGameSettings.persist = false
	NewGameSettings.read(ConfigFile.new())
	StartMenu.shown = false
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main


func _fail(msg: String) -> bool:
	push_error(msg)
	quit(1)
	return true


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_off_screen()
	if _frames < 14:
		return false
	match _stage:
		0:
			var button := _main.find_child("NewGame", true, false) as Button
			if button == null:
				return _fail("no New game button on the start menu")
			button.pressed.emit()
			_stage = 1
			_frames = 0
		1:
			var screen := _main.find_child("NewGameScreen", true, false) as Control
			if screen == null or not screen.visible:
				return _fail("the New Game screen did not open")
			_pick(screen, Difficulty.EASY)
			_stage = 2
			_frames = 0
		2:
			var screen := _main.find_child("NewGameScreen", true, false) as Control
			_save(_out + "/new_game_easy.png")
			_pick(screen, Difficulty.CUSTOM)
			(screen.find_child("Knob_" + Difficulty.BUILD, true, false) as HSlider).value = 150
			(screen.find_child("Knob_" + Difficulty.PATIENCE, true, false) as HSlider).value = 75
			(screen.find_child("Knob_" + Difficulty.FIRE, true, false) as CheckBox).button_pressed = false
			_stage = 3
			_frames = 0
		3:
			var screen := _main.find_child("NewGameScreen", true, false) as Control
			print("SUMMARY: ", (screen.find_child("Summary", true, false) as Label).text)
			_save(_out + "/new_game_custom.png")
			quit(0)
			return true
	return false


func _pick(screen: Control, preset: int) -> void:
	var option := screen.find_child("Preset", true, false) as OptionButton
	option.select(preset)
	option.item_selected.emit(preset)


func _off_screen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(SIZE)
	DisplayServer.window_set_position(OFFSCREEN)


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path))
