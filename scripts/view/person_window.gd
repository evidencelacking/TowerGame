class_name PersonWindow
extends CanvasLayer
## Click a person to open their info window: name, where they came from and are going to, stress
## and its band, and a rename field. Esc or a click outside closes it. It stays shut while a build
## tool is active, so clicks on people never fight the placement ghost. Renames go to the sim as
## RENAME_PERSON commands. View only: it reads the sim and never writes to it.

const TowerSim := preload("res://scripts/sim/tower.gd")
const PeopleView := preload("res://scripts/view/people_view.gd")
const PersonInfo := preload("res://scripts/view/person_info.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const NamesScript := preload("res://scripts/sim/names.gd")
const NewsFeed := preload("res://scripts/view/news_feed.gd")
const FollowDiary := preload("res://scripts/view/follow_diary.gd")
const FollowPanel := preload("res://scripts/view/follow_panel.gd")
const StoryFeed := preload("res://scripts/view/story_feed.gd")
const LifeView := preload("res://scripts/view/life_view.gd")

const RECENT_STORIES := 3  ## Stories about this person shown in the window.

var tower: TowerSim = null
var ghost: Ghost = null  ## Read for the active build tool.
var person_id: int = -1  ## The person shown, or -1 when closed.
var panel: InfoPanel
var camera: TowerCamera = null  ## Followed when the Follow button is on (#289).
var follow_button: Button
var life_button: Button  ## Toggles the Life tab (#713): age, timeline and family links in place of the usual lines.
var family_box: VBoxContainer  ## One link button per family member.
var _view := PeopleView.new()
var _shown_tick: int = -1
var _diary: FollowDiary = null  ## The followed person's diary (#581), or null when nobody is followed: then none of it costs anything.
var _diary_panel: FollowPanel = null


func _init() -> void:
	layer = 6
	panel = InfoPanel.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -16.0
	panel.offset_right = -16.0
	panel.rename_submitted.connect(rename)
	add_child(panel)
	follow_button = Button.new()
	follow_button.name = "FollowButton"
	follow_button.text = "Follow"
	follow_button.toggle_mode = true
	follow_button.focus_mode = Control.FOCUS_NONE
	follow_button.toggled.connect(set_following)
	panel.add_control(follow_button)
	life_button = Button.new()
	life_button.name = "LifeButton"
	life_button.text = "Life"
	life_button.toggle_mode = true
	life_button.focus_mode = Control.FOCUS_NONE
	life_button.toggled.connect(func(_on: bool) -> void: _refresh(false))
	panel.add_control(life_button)
	family_box = VBoxContainer.new()
	family_box.name = "FamilyLinks"
	panel.add_control(family_box)


func _ready() -> void:
	Dock.place(get_tree(), panel, Dock.SLOT_PANEL)


func bind(tower_value: TowerSim, ghost_value: Ghost, camera_value: TowerCamera = null) -> void:
	tower = tower_value
	ghost = ghost_value
	camera = camera_value
	if camera != null:
		camera.follow_stopped.connect(_on_follow_stopped)


func is_open() -> bool:
	return person_id != -1


## Opens the window on the figure nearest to a world point, within radius world pixels. Returns
## false, changing nothing, if a build tool is active or no figure is close enough.
func open_at(world: Vector2, radius: float) -> bool:
	if tower == null or (ghost != null and ghost.tool != ""):
		return false
	var id := PersonInfo.pick(_view.figures(tower), world, radius)
	if id == -1:
		return false
	open_person(id)
	return true


func open_person(id: int) -> void:
	if tower == null or tower.people.index_of(id) == -1:
		return
	person_id = id
	if _diary != null:  # following someone else: start their diary
		_diary.begin(tower, id)
	_refresh(true)


## Turns following on or off: while on, the camera keeps the shown person centred as they move.
func set_following(on: bool) -> void:
	if follow_button.button_pressed != on:
		follow_button.set_pressed_no_signal(on)
	if on and is_open():
		_start_diary()
	else:
		_end_diary()
	if camera == null:
		return
	if on and is_open():
		_push_follow_target()
	else:
		camera.stop_follow()


func is_following() -> bool:
	return camera != null and camera.is_following()


## The diary lines of the followed person (#581), oldest first; empty when nobody is followed.
func diary_lines() -> Array[String]:
	return [] if _diary == null else _diary.events()


func _start_diary() -> void:
	if _diary == null:
		_diary = FollowDiary.new()
	if _diary_panel == null:
		_diary_panel = FollowPanel.new()
		add_child(_diary_panel)
	_diary.begin(tower, person_id)
	_diary_panel.show_diary(_diary.person_name(), _diary.events())


func _end_diary() -> void:
	if _diary != null:
		_diary.end()
		_diary = null
	if _diary_panel != null:
		_diary_panel.visible = false


## Points the camera at the shown person now: their drawn spot, or the car they ride; if neither is known
## it keeps its last target.
func _push_follow_target() -> void:
	var at := PersonInfo.center_of(_view.figures(tower), person_id)
	if at == Vector2.INF:  # inside a car: follow the car
		at = PersonInfo.car_center(tower, person_id)
	if at == Vector2.INF and not camera.is_following():  # waiting or out of sight: hold the view, keep following
		at = camera.position
	if at != Vector2.INF:
		camera.follow(at)


## The camera's pan ended the follow: the button follows suit.
func _on_follow_stopped() -> void:
	follow_button.set_pressed_no_signal(false)
	_end_diary()


func close() -> void:
	_end_diary()
	if camera != null:
		camera.stop_follow()
	follow_button.set_pressed_no_signal(false)
	person_id = -1
	life_button.set_pressed_no_signal(false)
	panel.visible = false


## Asks the sim to rename the shown person (applies on the next tick). Returns true if queued.
func rename(text: String) -> bool:
	if tower == null or not is_open():
		return false
	var command := TowerSim.Command.make(tower.tick + 1, TowerSim.Command.RENAME_PERSON, NamesScript.args_for(person_id, text))
	return tower.enqueue(command)


func _process(_delta: float) -> void:
	if is_open() and tower != null and tower.tick != _shown_tick:
		_refresh(false)


func _refresh(reset_field: bool) -> void:
	var i := tower.people.index_of(person_id) if tower != null else -1
	if i == -1:  # the person is gone (their room was bulldozed)
		close()
		return
	_shown_tick = tower.tick
	var info := PersonInfo.describe(tower, i)
	var lines: Array[String] = []
	if life_button.button_pressed:
		lines = LifeView.life_lines(tower, person_id)
	else:
		lines = PersonInfo.lines_for(info)
		lines.append_array(PersonInfo.plan_lines(tower, i))
		lines.append_array(StoryFeed.person_lines(tower, person_id))
		lines.append_array(recent_lines(person_id))
	_show_family()
	panel.show_info(info["name"], lines, info["name"], reset_field)
	if is_following():
		_push_follow_target()
	if _diary != null:
		_diary.observe(tower)
		_diary_panel.show_diary(_diary.person_name(), _diary.events())


## Rebuilds the family links (only while the Life tab is on). Someone who moved away is plain text with no link.
func _show_family() -> void:
	var members: Array[Dictionary] = []
	if life_button.button_pressed:
		members = LifeView.family(tower, person_id)
	var signature := "|".join(members.map(func(m: Dictionary) -> String: return "%d%s" % [m["id"], m["away"]]))
	if signature == str(family_box.get_meta("signature", "")) and family_box.get_child_count() == members.size():
		return
	family_box.set_meta("signature", signature)
	for child: Node in family_box.get_children():
		family_box.remove_child(child)
		child.queue_free()
	for member in members:
		if member["away"]:
			var gone := Label.new()
			gone.name = "Away%d" % member["id"]
			gone.text = LifeView.family_text(member)
			family_box.add_child(gone)
			continue
		var link := Button.new()
		link.name = "Link%d" % member["id"]
		link.text = LifeView.family_text(member)
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.flat = true
		link.focus_mode = Control.FOCUS_NONE
		var target: int = member["id"]
		link.pressed.connect(func() -> void: follow_link(target))
		family_box.add_child(link)


## A family link was used: shows that person and has the camera jump to them and follow. No one who left, or is not here.
func follow_link(id: int) -> bool:
	if tower == null or tower.people.index_of(id) == -1:
		return false
	open_person(id)
	if camera != null:
		set_following(true)
	return true


## The family link buttons now shown, as their texts.
func link_texts() -> Array[String]:
	var out: Array[String] = []
	for child: Node in family_box.get_children():
		if child is Button:
			out.append((child as Button).text)
	return out


## "Recent:" then this person's newest stories, one per line; nothing when they have none.
func recent_lines(id: int) -> Array[String]:
	var out: Array[String] = []
	var stories := NewsFeed.stories_for(tower, id, RECENT_STORIES)
	if stories.is_empty():
		return out
	out.append("Recent:")
	for story in stories:
		out.append("  " + story)
	return out


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and not panel.contains_point(click.position) and not (_diary_panel != null and _diary_panel.contains_point(click.position)):
		close()  # a click on another person reopens in _unhandled_input


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var to_world := get_viewport().get_canvas_transform().affine_inverse()
	var zoom := get_viewport().get_canvas_transform().get_scale().x
	open_at(to_world * click.position, PersonInfo.PICK_RADIUS_PX / maxf(zoom, 0.01))
