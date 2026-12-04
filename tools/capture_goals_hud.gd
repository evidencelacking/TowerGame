extends SceneTree
## Documentation capture for #543: the HUD bar with named periods and the goals window at 5 stars
## showing the top-rank goal. Needs a window (headless has no renderer).
## Run: <godot exe> --path . --script res://tools/capture_goals_hud.gd -- out=docs/mockups/goals_hud.png
## Quits with an error when the goals window is not open or does not show the top-rank goal.

const HudScene := preload("res://scenes/hud.tscn")
const StarWindowScript := preload("res://scripts/view/star_window.gd")

const SETTLE_FRAMES := 6

var _out: String = "docs/mockups/goals_hud.png"
var _frames: int = 0
var _hud: Node = null
var _window: StarWindow = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	root.size = Vector2i(1100, 420)
	_hud = HudScene.instantiate()
	root.add_child(_hud)
	var tower: Object = _hud.get_node("SimDriver").tower
	tower.stars = 5
	_window = StarWindowScript.new()
	root.add_child(_window)
	_window.bind(tower)
	_window.open()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return false
	var lines := StarWindowScript.lines_for(_window.tower)
	if not _window.is_open() or not lines[0].begins_with("Top star reached"):
		push_error("goals window is not showing the top-rank goal")
		quit(1)
		return true
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var saved := img.save_png(_out)
	print("saved ", _out, " code ", saved)
	if saved != OK:
		quit(1)
	return true
