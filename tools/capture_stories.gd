extends SceneTree
## Documentation capture for #632: the Stories tab (two open stories, one asking, and two finished) and a cast marker over a
## tenant of an open story, drawn by the real TowerRenderer and StoryMarkers. Needs a window (headless has no renderer).
## Run: <godot exe> --windowed --position -20000,-20000 --audio-driver Dummy --path . --script res://tools/capture_stories.gd
## Saves docs/shots/632_stories_tab.png and docs/shots/632_cast_marker.png; quits with an error when the tab has no rows or no marker was drawn.

const TestStoryArcs := preload("res://tests/test_story_arcs.gd")
const TestOfficeDay := preload("res://tests/test_office_day.gd")
const SA := preload("res://scripts/sim/story_arcs.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")

const SETTLE_FRAMES := 8
const ZOOM := 4
const OUT_TAB := "docs/shots/632_stories_tab.png"
const OUT_MARKER := "docs/shots/632_cast_marker.png"

var _frames: int = 0
var _stage: int = 0
var _tower: Object = null
var _markers: StoryMarkers = null
var _renderer: TowerRenderer = null
var _camera: Camera2D = null
var _ticker: NewsTicker = null
var _who: int = -1
var _start_pos: Vector2 = Vector2.ZERO


func _initialize() -> void:
	root.size = Vector2i(1280, 540)
	_tower = TestStoryArcs._tower(7, 6)
	var a: int = _tower.people.id_at(0)
	var b: int = _tower.people.id_at(1)
	_tower.story_arcs.load_ints(TestStoryArcs._state(_tower, [
		[SA.TEMPLATE_LAST_SEASON, a, -1, 0, SA.PENDING, 0, 0, _tower.tick, 0],
		[SA.TEMPLATE_RISING, b, -1, 0, SA.WAITING, 0, 0, _tower.tick, 0]]))
	_tower.story_arcs._step(_tower, 0, SA.TR.day_of(_tower.clock), true)  # the food ask is raised
	_tower.messages.add(100, Messages.STORY_STEP, SA.pack(SA.TEMPLATE_NEWLYWEDS, 4, 0), SA.pack_cast([_tower.people.id_at(2), _tower.people.id_at(3)] as Array[int]))
	_tower.messages.add(200, Messages.STORY_ENDED, SA.pack(SA.TEMPLATE_NEWLYWEDS, 2, 1), SA.pack_cast([_tower.people.id_at(4)] as Array[int]))
	var window := PersonWindow.new()
	root.add_child(window)
	window.bind(_tower, null, null)
	_ticker = NewsTicker.new()
	root.add_child(_ticker)
	_ticker.bind(_tower, null, window, null)
	_ticker.set_stories_open(true)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < SETTLE_FRAMES:
		return false
	if _stage == 0:
		if _ticker.story_rows.size() < 4:
			push_error("the Stories tab has too few rows")
			quit(1)
			return true
		_save(OUT_TAB)
		_ticker.queue_free()
		_start_marker()
		_stage = 1
		_frames = 0
		return false
	if _who == -1:
		for f: Dictionary in _renderer.figures():
			if f.get("id", -1) >= 0 and not f.get("staff", false) and _tower.people.index_of(f["id"]) != -1:
				_who = f["id"]
				break
		if _who == -1:
			if _frames > 60:
				push_error("no figure was drawn")
				quit(1)
				return true
			return false
		_tower.story_arcs.load_ints(TestStoryArcs._state(_tower, [[SA.TEMPLATE_RISING, _who, -1, 0, SA.WAITING, 0, 0, _tower.tick, 0]]))
	var figure := _cast_figure()
	if figure.is_empty():
		return false
	if _camera.position == _start_pos:
		var head: Vector2i = ThoughtIcons.head_of(figure)
		_camera.position = Vector2(head)
		_frames = 0
		_markers.update(_renderer.figures())
		return false
	if _markers.picks().is_empty():
		push_error("no marker was drawn")
		quit(1)
		return true
	_save(OUT_MARKER)
	return true


const ThoughtIcons := preload("res://scripts/view/thought_icons.gd")


func _start_marker() -> void:
	_tower = TestOfficeDay._filled()
	ViewSettings.story_markers = true
	root.size = Vector2i(640, 480)
	_renderer = TowerRenderer.new()
	root.add_child(_renderer)
	_renderer.set_tower(_tower)
	_camera = Camera2D.new()
	root.add_child(_camera)
	_camera.zoom = Vector2(ZOOM, ZOOM)
	_camera.position = Vector2(116 * VC.CELL_W, (VC.floor_to_row(2) + 0.5) * VC.CELL_H)  # the tower's middle: the renderer draws only what the camera sees
	_start_pos = _camera.position
	_markers = StoryMarkers.new()
	root.add_child(_markers)
	_markers.bind(_tower, _renderer, _camera)


func _cast_figure() -> Dictionary:
	for figure: Dictionary in _renderer.figures():
		if figure.get("id", -1) == _who:
			return figure
	return {}


func _save(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var saved := root.get_texture().get_image().save_png(path)
	print("saved ", path, " code ", saved)
	if saved != OK:
		quit(1)
