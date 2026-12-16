class_name StoryMarkers
extends Node2D
## Cast markers (#632): a small gold star drawn over each person in an open tenant story, in the thought icons' style (a bordered
## 9 px bubble with a 7x7 picture), only when the camera is zoomed in to MIN_ZOOM (the start view) or closer and the "Story markers" setting is on.
## It reads the figures the renderer drew and repaints once per sim tick. With no open story nothing is looked up and nothing is
## drawn: the tick handler returns after one count. View only.

const ThoughtIcons := preload("res://scripts/view/thought_icons.gd")
const StoryFeed := preload("res://scripts/view/story_feed.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")

const MIN_ZOOM := 2  ## Whole-number camera zoom at which markers show: the start view, not the whole-tower zoom 1.
const PICTURE: Array[String] = ["...#...", "...#...", ".#####.", "..###..", ".##.##.", ".#...#.", "......."]
const MAIN := Color("e0a800")
const BORDER := Color("20202a")
const FILL := Color("fffff4")

var tower: Tower = null
var renderer: TowerRenderer = null
var camera: Camera2D = null
var enabled: bool = true  ## Captures and tests set it directly; the player's switch is ViewSettings.story_markers.
var respect_zoom: bool = true  ## Off only for captures at a whole-tower zoom.
var work_done: int = 0  ## Counts the updates that picked or cleared markers, for the cost test.
var _picks: Array[Vector2i] = []
var _seen_tick: int = -1
var _seen_version: int = -1


func bind(tower_value: Tower, renderer_value: TowerRenderer, camera_value: Camera2D) -> void:
	tower = tower_value
	renderer = renderer_value
	camera = camera_value


## The marker tips now (world points of the head tops).
func picks() -> Array[Vector2i]:
	return _picks


## True when the markers would show at this camera and setting.
func is_shown() -> bool:
	if not enabled or not ViewSettings.story_markers:
		return false
	return not respect_zoom or camera == null or camera.zoom.x >= float(MIN_ZOOM)


func _process(_delta: float) -> void:
	if tower == null or renderer == null:
		return
	if tower.story_arcs.open_count() == 0 and _picks.is_empty():
		return  # no story, nothing drawn: the whole cost
	if tower.tick == _seen_tick and renderer.figures_version == _seen_version:
		return
	_seen_tick = tower.tick
	_seen_version = renderer.figures_version
	update(renderer.figures())


## Picks the markers from these figures and repaints when they changed.
func update(figures: Array[Dictionary]) -> void:
	var before := _picks.size()
	_picks = pick(tower, figures) if is_shown() and tower.story_arcs.open_count() > 0 else ([] as Array[Vector2i])
	if not _picks.is_empty() or before > 0:
		work_done += 1
		queue_redraw()


## The marker tips for the figures of the open stories' cast, in figure order.
func pick(tower_value: Object, figures: Array[Dictionary]) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var ids := StoryFeed.cast_ids(tower_value)
	for figure: Dictionary in figures:
		if ids.has(figure.get("id", -1)):
			found.append(ThoughtIcons.head_of(figure))
	return found


func _draw() -> void:
	for tip in _picks:
		_draw_marker(tip)


func _draw_marker(tip: Vector2i) -> void:
	var top := tip.y - ThoughtIcons.HEAD_GAP - ThoughtIcons.TAIL - ThoughtIcons.BUBBLE
	var left := tip.x - ThoughtIcons.BUBBLE / 2
	var size := ThoughtIcons.BUBBLE
	draw_rect(Rect2i(left + 1, top, size - 2, size), BORDER)
	draw_rect(Rect2i(left, top + 1, size, size - 2), BORDER)
	draw_rect(Rect2i(tip.x, top + size, 1, ThoughtIcons.TAIL), BORDER)
	draw_rect(Rect2i(left + 1, top + 1, size - 2, size - 2), FILL)
	for y in PICTURE.size():
		var row: String = PICTURE[y]
		for x in row.length():
			if row[x] == "#":
				draw_rect(Rect2i(left + 1 + x, top + 1 + y, 1, 1), MAIN)
