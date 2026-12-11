extends SceneTree
## Documentation capture for #581: the person window with Follow on, and the follow panel listing the
## diary of an office worker's morning commute by lift. Needs a window (headless has no renderer).
## Run: <godot exe> --path . --script res://tools/capture_follow_diary.gd -- out=docs/shots/follow_diary.png
## Quits with an error when the panel shows no diary lines.

const TestFollowDiary := preload("res://tests/test_follow_diary.gd")
const SETTLE_FRAMES := 6
const MORNING_TICKS := 450

var _out: String = "docs/shots/follow_diary.png"
var _frames: int = 0
var _window: PersonWindow = null
var _tower: Object = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	root.size = Vector2i(900, 420)
	_tower = TestFollowDiary._lift_tower()
	for n in 5:
		_tower.step()
	_window = PersonWindow.new()
	root.add_child(_window)
	_window.bind(_tower, null)
	_window.open_person(_tower.people.id_at(0))
	_window.set_following(true)
	for n in MORNING_TICKS:
		_tower.step()
		_window._process(0.0)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return false
	if _window.diary_lines().size() < 4:
		push_error("the follow panel shows no diary")
		quit(1)
		return true
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var saved := img.save_png(_out)
	print("saved ", _out, " code ", saved)
	if saved != OK:
		quit(1)
	return true
