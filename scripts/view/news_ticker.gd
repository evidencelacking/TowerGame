class_name NewsTicker
extends CanvasLayer
## The tower news strip (12.4), along the top edge under the HUD bar: the newest stories as one-line
## buttons, newest first. Click a story about a person to open their window and follow them; a story
## about a room or floor jumps the camera there (and opens the room). The News button hides the strip.
## View only: it reads the sim through NewsFeed and sends no commands.

const TowerSim := preload("res://scripts/sim/tower.gd")
const NewsFeed := preload("res://scripts/view/news_feed.gd")
const StoryFeed := preload("res://scripts/view/story_feed.gd")

const SHOWN := 3  ## Stories on the strip.
const EMPTY_TEXT := "No news yet"
const PANEL_W := 720.0  ## Width of the Stories tab.
const NO_STORIES := "No stories yet: a tower of 2 stars or more begins to have them."

var tower: TowerSim = null
var camera: TowerCamera = null
var person_window: PersonWindow = null
var room_window: RoomWindow = null
var toggle_button: Button
var stories_button: Button  ## Opens the Stories tab (#632): the open tenant stories and the last finished ones.
var stories_panel: PanelContainer
var story_rows: Array[Button] = []  ## The rows of the Stories tab, open stories first.
var story_buttons: Array[Button] = []
var _items: Array[Dictionary] = []
var _root: HBoxContainer
var _strip: HBoxContainer
var _shown_key: String = ""
var _stories_key: String = ""
var _stories_list: VBoxContainer
var _has_stories: bool = false  ## Some story is open or finished, so the Stories button has something to show.
var _row_targets: Array[Array] = []  ## Per row: the cast to jump to and follow.


func _init() -> void:
	layer = 3
	_root = HBoxContainer.new()
	_root.name = "NewsRow"
	_root.anchor_right = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	toggle_button = Button.new()
	toggle_button.name = "NewsToggle"
	toggle_button.text = "News"
	toggle_button.toggle_mode = true
	toggle_button.button_pressed = true
	toggle_button.focus_mode = Control.FOCUS_NONE
	toggle_button.toggled.connect(set_open)
	_root.add_child(toggle_button)
	stories_button = Button.new()
	stories_button.name = "StoriesToggle"
	stories_button.text = "Stories"
	stories_button.toggle_mode = true
	stories_button.focus_mode = Control.FOCUS_NONE
	stories_button.toggled.connect(set_stories_open)
	_root.add_child(stories_button)
	_strip = HBoxContainer.new()
	_strip.name = "NewsStrip"
	_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_strip)
	for n in SHOWN:
		var button := Button.new()
		button.name = "Story%d" % n
		button.clip_text = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(120, 0)
		button.pressed.connect(activate.bind(n))
		_strip.add_child(button)
		story_buttons.append(button)
	_build_stories_panel()


## The Stories tab: a panel under the strip, at the left edge, clear of the buttons at the top right.
func _build_stories_panel() -> void:
	stories_panel = PanelContainer.new()
	stories_panel.name = "StoriesPanel"
	stories_panel.custom_minimum_size = Vector2(PANEL_W, 0)
	stories_panel.visible = false
	_stories_list = VBoxContainer.new()
	_stories_list.name = "StoriesList"
	stories_panel.add_child(_stories_list)
	add_child(stories_panel)


func bind(tower_value: TowerSim, camera_value: TowerCamera, person_value: PersonWindow, room_value: RoomWindow) -> void:
	tower = tower_value
	camera = camera_value
	person_window = person_value
	room_window = room_value
	_refresh(true)


func is_open() -> bool:
	return _strip.visible


func set_open(on: bool) -> void:
	if toggle_button.button_pressed != on:
		toggle_button.set_pressed_no_signal(on)
	_strip.visible = on


## The items on the strip now, newest first.
func items() -> Array[Dictionary]:
	return _items


func _process(_delta: float) -> void:
	_sit_below_hud()
	_refresh(false)


## Keeps the strip just under the HUD bar (a sibling node Hud with a Bar), whatever its height.
func _sit_below_hud() -> void:
	var bar := get_node_or_null("../Hud/Bar") as Control
	_root.offset_top = bar.size.y if bar != null else 0.0
	_root.offset_right = -float(Dock.reserved)  # stops at the dock (#683)
	_root.visible = not _items.is_empty() or _has_stories or stories_panel.visible  # no empty bar while there is nothing to read
	stories_panel.position = Vector2(0.0, _root.offset_top + _root.size.y)
	stories_panel.size = Vector2(PANEL_W, 0.0)


## The logs are capped, so their counts stop changing when full: the key also holds the newest ticks.
func _key() -> String:
	var life_n: int = tower.life.story_count()
	var msg_n: int = tower.messages.count()
	var life_tick: int = tower.life.story(life_n - 1)[0] if life_n > 0 else -1
	var msg_tick: int = tower.messages.entry(msg_n - 1)[0] if msg_n > 0 else -1
	return "%d:%d:%d:%d" % [life_n, msg_n, life_tick, msg_tick]


func is_stories_open() -> bool:
	return stories_panel.visible


func set_stories_open(on: bool) -> void:
	if stories_button.button_pressed != on:
		stories_button.set_pressed_no_signal(on)
	stories_panel.visible = on
	_refresh_stories(true)


## Rebuilds the Stories tab when a story changed: its open stories (title, cast, current beat, the ask and its deadline) then the last
## finished ones (the epilogue line). A click on a row opens the first cast member still in the tower and follows them.
func _refresh_stories(force: bool) -> void:
	if tower == null or not stories_panel.visible:
		return
	var open_items := StoryFeed.open_items(tower)
	var done_items := StoryFeed.finished(tower)
	var key := "%d:%d" % [tower.messages.count(), tower.messages.entry(tower.messages.count() - 1)[0] if tower.messages.count() > 0 else -1]
	for item in open_items:
		key += "|%s,%s,%s,%s" % [item["template"], item["step"], item["phase"], item["due"]]
	if not force and key == _stories_key:
		return
	_stories_key = key
	for child in _stories_list.get_children():
		_stories_list.remove_child(child)
		child.queue_free()
	story_rows.clear()
	_row_targets.clear()
	if open_items.is_empty() and done_items.is_empty():
		_label("Empty", NO_STORIES)
		return
	_label("OpenHeader", "Open stories")
	if open_items.is_empty():
		_label("OpenNone", "  none right now")
	for item in open_items:
		var text := "%s: %s" % [item["title"], item["line"]]
		if item["due"] != "":
			text += "\n    %s" % item["due"]
		_row("Open%d" % story_rows.size(), text, item["cast"])
	if not done_items.is_empty():
		_label("DoneHeader", "Finished")
	var open_rows := story_rows.size()
	for item in done_items:
		_row("Done%d" % (story_rows.size() - open_rows), "%s: %s" % [item["title"], item["line"]], item["cast"])


func _label(node_name: String, text: String) -> void:
	var label := Label.new()
	label.name = node_name
	label.text = text
	_stories_list.add_child(label)


func _row(node_name: String, text: String, cast: Array) -> void:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.tooltip_text = text
	button.clip_text = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(open_story.bind(story_rows.size()))
	button.disabled = StoryFeed.first_present(tower, cast as Array[int]) == -1
	_stories_list.add_child(button)
	story_rows.append(button)
	_row_targets.append(cast)


## Clicks row n of the Stories tab: opens the first of its cast still in the tower and follows them (#581). True when it did.
func open_story(n: int) -> bool:
	if tower == null or n < 0 or n >= _row_targets.size() or person_window == null:
		return false
	var id := StoryFeed.first_present(tower, _row_targets[n] as Array[int])
	if id == -1:
		return false
	person_window.open_person(id)
	person_window.set_following(true)
	return true


func _refresh(force: bool) -> void:
	if tower == null:
		return
	_refresh_stories(force)
	var key := _key()
	if not force and key == _shown_key:
		return
	_shown_key = key
	_items = NewsFeed.latest(tower, SHOWN)
	_has_stories = not StoryFeed.open_items(tower).is_empty() or not StoryFeed.finished(tower).is_empty()
	for n in SHOWN:
		var button := story_buttons[n]
		if n < _items.size():
			button.text = _items[n]["text"]
			button.tooltip_text = _items[n]["text"]
			button.disabled = false
			button.visible = true
		else:
			button.text = EMPTY_TEXT if n == 0 else ""
			button.tooltip_text = ""
			button.disabled = true
			button.visible = n == 0


## Clicks story n: a person's story opens their window and follows them; any other story jumps the
## camera to its room or floor. Returns true when it went somewhere.
func activate(n: int) -> bool:
	if tower == null or n < 0 or n >= _items.size():
		return false
	var item := _items[n]
	for id: int in item["people"]:
		if tower.people.index_of(id) != -1 and person_window != null:
			person_window.open_person(id)
			person_window.set_following(true)
			return true
	var at := NewsFeed.place_of(tower, item)
	if at == Vector2.INF or camera == null:
		return false
	if at.x < 0.0:
		at.x = camera.position.x
	camera.jump_to(at)
	if room_window != null and item["room"] >= 0 and tower.rooms.kind_of(item["room"]) != "":
		room_window.show_room(item["room"], true)
	return true
