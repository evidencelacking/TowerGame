extends SceneTree
## Documentation capture for #583: the Rescue scenario's banner while it runs, then its win card. Needs a window
## (headless has no renderer). Starts the real main scene with the scenario picked, as the start menu would.
## Run: <godot exe> --path . --script res://tools/capture_scenario.gd -- out=docs/shots/scenario
## Writes <out>_banner.png and <out>_win.png. Quits with an error when the banner or the card is not showing.

const SETTLE_FRAMES := 12

var _out: String = "docs/shots/scenario"
var _frames: int = 0
var _main: Node = null
var _stage: int = 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	root.size = Vector2i(1280, 720)
	StartMenu.shown = true  # no start menu over the picture
	NewGameSettings.pending_scenario = ScenarioTable.RESCUE
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return false
	var banner := _main.get_node("ScenarioBanner") as ScenarioBanner
	var tower: Tower = banner.tower
	if _stage == 0:
		if not banner.line.visible or banner.is_card_showing():
			push_error("the scenario banner is not showing")
			quit(1)
			return true
		_save(_out + "_banner.png")
		tower.stars = 3  # the goal is met: the next judging wins it
		tower.clock.quarter_started = false
		tower.scenario.judge(tower.clock, tower.stars, tower.permanent_population(), 20, tower.ledger.balance)
		_stage = 1
		_frames = 0
		return false
	if not banner.is_card_showing():
		push_error("the win card is not showing")
		quit(1)
		return true
	_save(_out + "_win.png")
	quit(0)
	return true


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path))
