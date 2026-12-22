extends SceneTree
## Documentation capture for #713 part 3: the person window's Life tab for a family (partner, child, a relative who moved away),
## and the Tower Desk's People summary. Needs a window (headless has no renderer); launch off-screen and silent:
## <godot exe> --path . --windowed --position -20000,-20000 --audio-driver Dummy --script res://tools/capture_life_view.gd -- out=docs/shots/life_tab.png desk=docs/shots/people_summary.png
## Quits with an error unless the Life tab shows a timeline and two family entries, and the desk shows the People block.

const TowerSim := preload("res://scripts/sim/tower.gd")
const LifeScript := preload("res://scripts/sim/life.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const TestLifeCycle := preload("res://tests/test_life_cycle.gd")
const SETTLE_FRAMES := 8  ## Frames for the layout to settle before the first shot; the desk shot follows 3 frames after the window closes.
const ABSENT_CHILD := 99  ## An id that is not in the tower: the child who moved away.

var _out: String = "docs/shots/life_tab.png"
var _desk_out: String = "docs/shots/people_summary.png"
var _frames: int = 0
var _tower: TowerSim = null
var _window: PersonWindow = null
var _desk: TowerDesk = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg.begins_with("desk="):
			_desk_out = arg.get_slice("=", 1)
	_tower = TestLifeCycle._family()
	_tower.clock._year = 3
	_tower.people.today = 40
	var kid: int = _tower.people.add_person(PeopleScript.NONE, PeopleScript.NONE, _tower.rng, 7)
	_tower.life.note_record(0, LifeScript.REC_COUPLED, 1, 12)
	_tower.life.note_record(0, LifeScript.REC_CHILD_BORN, kid, 26)
	_tower.life.note_record(0, LifeScript.REC_CHILD_BORN, ABSENT_CHILD, 33)
	for entry: Array in [[LifeScript.REC_BORN, 45], [LifeScript.REC_BORN, 52], [LifeScript.REC_BORN, 30], [LifeScript.REC_CAME_OF_AGE, 48], [LifeScript.REC_RETIRED, 55], [LifeScript.REC_RETIRED, 33], [LifeScript.REC_MOVED_AWAY, 41]]:
		_tower.life.note_record(kid, entry[0], -1, entry[1])  # the kid's record only feeds the People counts
	_window = PersonWindow.new()
	root.add_child(_window)
	_window.bind(_tower, null)
	_window.open_person(0)
	_window.life_button.button_pressed = true
	_desk = TowerDesk.new()
	root.add_child(_desk)
	_desk.bind(_tower)
	_desk.open_milestones()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		CaptureWindow.offscreen(root)
	if _frames == SETTLE_FRAMES:
		if not _window.panel.body_text().contains("Welcomed a child") or _window.link_texts().size() != 2 or _window.family_box.get_node_or_null("Away%d" % ABSENT_CHILD) == null:
			push_error("the Life tab does not show the family")
			quit(1)
			return true
		_save(_out)
		_window.close()
	if _frames == SETTLE_FRAMES + 3:
		if "\n".join(_desk.people_lines()).find("Babies born") == -1:
			push_error("the desk shows no People summary")
			quit(1)
			return true
		_save(_desk_out)
		return true
	return false


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if img.save_png(path) != OK:
		push_error("could not save " + path)
		quit(1)
