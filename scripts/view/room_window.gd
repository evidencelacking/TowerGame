class_name RoomWindow
extends CanvasLayer
## Hover a room to see its info window; click it to pin the window so the rent buttons can be
## used. It shows occupants, the grade bar, rent and every complaint reason, worst first. Esc or
## a click on empty space closes a pinned window. It stays shut while a build tool is active and
## ignores clicks that land on a person (the person window takes those). Rent changes go to the
## sim as SET_RENT commands. View only: it reads the sim and never writes to it.

const TowerSim := preload("res://scripts/sim/tower.gd")
const RoomInfo := preload("res://scripts/view/room_info.gd")
const PeopleView := preload("res://scripts/view/people_view.gd")
const PersonInfo := preload("res://scripts/view/person_info.gd")
const ElevatorTools := preload("res://scripts/view/elevator_tools.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const RentScript := preload("res://scripts/sim/rent.gd")
const RoomLooks := preload("res://scripts/view/room_looks.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const FireScript := preload("res://scripts/sim/fire.gd")
const TheatreScript := preload("res://scripts/sim/theatre.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const StoryFeed := preload("res://scripts/view/story_feed.gd")

var tower: TowerSim = null
var ghost: Ghost = null  ## Read for the active build tool.
var room_id: int = -1  ## The room shown, or -1 when closed.
var pinned: bool = false  ## True after a click: hover no longer changes the room.
var panel: InfoPanel
var bar: ProgressBar
var rent_row: HBoxContainer
var film_row: VBoxContainer  ## Movie theatres only (#500): one button per film, each with its licence.
var look_row: HBoxContainer  ## Kinds with more than one look (#516): previous, the look shown, next, automatic.
var look_label: Label
var repair_button: Button  ## Burned-out rooms only (#373): pays Fire.repair_cost.
var join_row: HBoxContainer  ## Condos only (#321): join with the neighbour on either side, or split a family condo.
var _follow := Vector2i.ZERO  ## (floor, column) of a join or split asked for: the window moves to the room that stands there next.
var _view := PeopleView.new()
var _shown_tick: int = -1


func _init() -> void:
	layer = 5
	panel = InfoPanel.new()
	panel.name = "RoomPanel"
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = 16.0
	panel.offset_right = 16.0
	add_child(panel)
	bar = ProgressBar.new()
	bar.name = "GradeBar"
	bar.max_value = RoomInfo.QUALITY_MAX
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	panel.add_control(bar)
	rent_row = HBoxContainer.new()
	rent_row.name = "RentRow"
	panel.add_control(rent_row)
	for level in RentScript.LEVELS:
		var button := Button.new()
		button.name = "Rent%d" % level
		button.text = RoomInfo.LEVEL_NAMES[level]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(set_rent.bind(level))
		rent_row.add_child(button)
	var bulk := Button.new()  # after the four levels: the code below indexes those by level
	bulk.name = "BulkRentButton"
	bulk.text = "Bulk..."
	bulk.tooltip_text = "Set the rent of many rooms at once: a dragged selection, this floor, this room type or the whole tower."
	bulk.focus_mode = Control.FOCUS_NONE
	bulk.pressed.connect(open_bulk)
	rent_row.add_child(bulk)
	film_row = VBoxContainer.new()
	film_row.name = "FilmRow"
	film_row.visible = false
	panel.add_control(film_row)
	for row in TheatreScript.FILMS:
		var film_button := Button.new()
		film_button.name = "Film%d" % row["id"]
		film_button.text = "%s: $%d" % [row["name"], row["licence"]]
		film_button.tooltip_text = "%s. Draws %d%% of the seats and runs %d days before it fades; the licence is paid once." % [row["genre"], row["draw"], row["run"]]
		film_button.focus_mode = Control.FOCUS_NONE
		film_button.pressed.connect(choose_film.bind(row["id"]))
		film_row.add_child(film_button)
	look_row = HBoxContainer.new()
	look_row.name = "LookRow"
	look_row.visible = false
	panel.add_control(look_row)
	look_row.add_child(_look_button("LookPrev", "<", "Previous look", step_look.bind(-1)))
	look_label = Label.new()
	look_label.name = "LookName"
	look_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look_row.add_child(look_label)
	look_row.add_child(_look_button("LookNext", ">", "Next look", step_look.bind(1)))
	look_row.add_child(_look_button("LookAuto", "Auto", "Let the game pick this room's look again.", set_look.bind(-1)))
	join_row = HBoxContainer.new()
	join_row.name = "JoinRow"
	join_row.visible = false
	panel.add_control(join_row)
	for direction in [-1, 1]:
		var join_button := _look_button("Join%s" % ("Left" if direction < 0 else "Right"), join_text(direction, {}), "", join_with.bind(direction))
		join_row.add_child(join_button)
	join_row.add_child(_look_button("SplitButton", "Split", "Split this family condo back into standard condos.", split_home))
	repair_button = Button.new()
	repair_button.name = "RepairButton"
	repair_button.focus_mode = Control.FOCUS_NONE
	repair_button.visible = false
	repair_button.pressed.connect(repair)
	panel.add_control(repair_button)


func _ready() -> void:
	Dock.place(get_tree(), panel, Dock.SLOT_PANEL)


func bind(tower_value: TowerSim, ghost_value: Ghost) -> void:
	tower = tower_value
	ghost = ghost_value


func is_open() -> bool:
	return room_id != -1


func _tool_active() -> bool:
	return ghost != null and ghost.tool != ""


## Shows a room's window, pinned or not. Does nothing for an id that is not a room.
func show_room(id: int, pin: bool) -> void:
	if tower == null or id == -1 or tower.rooms.kind_of(id) == "":
		return
	room_id = id
	pinned = pin
	_refresh()


## Hover over a world point: shows the room there unless the window is pinned, closes when the
## pointer is over nothing. Returns true if a room is shown afterwards.
func hover_at(world: Vector2) -> bool:
	if tower == null or pinned:
		return is_open()
	if _tool_active():
		close()
		return false
	var id := RoomInfo.room_at(tower, world)
	if id == -1:
		close()
	else:
		show_room(id, false)
	return is_open()


## A click on a world point (person_radius is the person pick radius in world pixels): pins the
## room there, or closes the window on empty space. A click on a person is left to the person window.
func click_at(world: Vector2, person_radius: float) -> void:
	if tower == null or _tool_active():
		return
	if PersonInfo.pick(_view.figures(tower), world, person_radius) != -1:
		return
	var floor_number := RoomInfo.floor_at_y(world.y)
	if floor_number != 0 and not ElevatorTools.shaft_at(tower, floor_number, floori(world.x / VC.CELL_W)).is_empty():
		close()  # the elevator panel takes clicks on a shaft
		return
	var id := RoomInfo.room_at(tower, world)
	if id == -1:
		close()
	else:
		show_room(id, true)


func close() -> void:
	CogenHazard.selected = -1
	room_id = -1
	pinned = false
	panel.visible = false


## Asks the sim to set the shown room's rent level (applies on the next tick). Returns true if queued.
func set_rent(level: int) -> bool:
	if tower == null or not is_open():
		return false
	var args: Array[int] = [room_id, level]
	return tower.enqueue(TowerSim.Command.make(tower.tick + 1, TowerSim.Command.SET_RENT, args))


func _look_button(node_name: String, text: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


## The look the shown room is drawn with now: the chosen one, else the automatic one.
func shown_look() -> int:
	var chosen := tower.looks.look_of(room_id)
	return chosen if chosen != -1 else RoomRecipes.variant_for(tower.rooms.kind_of(room_id), room_id)


## Asks the sim to give the shown room a look (-1 automatic; applies on the next tick). Returns true if queued.
func set_look(look: int) -> bool:
	if tower == null or not is_open() or RoomLooks.count(tower.rooms.kind_of(room_id)) <= 1:
		return false
	if ghost != null and tower.rooms.kind_of(room_id) == "retail":
		ghost.set_look_for("retail", look)  # the next shop built takes the look last picked (#516)
	var args: Array[int] = [room_id, look]
	return tower.enqueue(TowerSim.Command.make(tower.tick + 1, TowerSim.Command.SET_LOOK, args))


## Moves the shown room to the next (1) or previous (-1) look, wrapping round. Returns true if queued.
func step_look(direction: int) -> bool:
	if tower == null or not is_open():
		return false
	var count := RoomLooks.count(tower.rooms.kind_of(room_id))
	return set_look(posmod(shown_look() + direction, count))


## Asks the sim to show a film in the shown theatre (applies on the next tick; the licence is charged once).
## Returns true if queued.
func choose_film(film_id: int) -> bool:
	if tower == null or not is_open() or tower.rooms.kind_of(room_id) != TheatreScript.KIND:
		return false
	var args: Array[int] = [room_id, film_id]
	return tower.enqueue(TowerSim.Command.make(tower.tick + 1, TowerSim.Command.CHOOSE_FILM, args))


## Opens the bulk rent panel (#28) on the shown room.
func open_bulk() -> void:
	if is_open():
		get_tree().call_group("bulk_rent", "open", room_id)


## The condo next to the shown one on a side (-1 left, 1 right) on the same floor that it could join, or -1 (#321).
func join_neighbour(direction: int) -> int:
	if tower == null or not is_open():
		return -1
	var run := tower.rooms.run_of(tower.grid, room_id)
	if run.is_empty() or CatalogueScript.condo_units(tower.rooms.kind_of(room_id)) < 1:
		return -1
	var column: int = run[1] - 1 if direction < 0 else run[1] + run[2]
	var next := tower.grid.cell_at(run[0], column)
	if next == GridScript.EMPTY or not tower.rooms.has_room(next) or CatalogueScript.condo_units(tower.rooms.kind_of(next)) < 1:
		return -1
	return next


## What joining the shown condo with its neighbour on a side would do (Rooms.check_join), {} when there is none.
func join_plan(direction: int) -> Dictionary:
	var next := join_neighbour(direction)
	if next == -1:
		return {}
	var picked: Array[int] = [room_id, next]
	return tower.rooms.check_join(tower.grid, tower.ledger.balance, picked)


## Asks the sim to join the shown condo with its neighbour on a side (-1 left, 1 right; applies on the next tick), and
## follows the new home with the window. Returns true if queued.
func join_with(direction: int) -> bool:
	var next := join_neighbour(direction)
	if next == -1 or not pinned:
		return false
	var run := tower.rooms.run_of(tower.grid, room_id)
	var at := Vector2i(run[0], run[1])
	var other := tower.rooms.run_of(tower.grid, next)
	if other[1] < run[1]:
		at = Vector2i(other[0], other[1])
	var args: Array[int] = [room_id, next]
	if not tower.enqueue(TowerSim.Command.make(tower.tick + 1, TowerSim.Command.JOIN_CONDOS, args)):
		return false
	_follow = at
	return true


## Asks the sim to split the shown family condo back into standard condos (applies on the next tick). Returns true if queued.
func split_home() -> bool:
	if tower == null or not is_open() or not pinned or CatalogueScript.condo_units(tower.rooms.kind_of(room_id)) < 2:
		return false
	var run := tower.rooms.run_of(tower.grid, room_id)
	var args: Array[int] = [room_id]
	if run.is_empty() or not tower.enqueue(TowerSim.Command.make(tower.tick + 1, TowerSim.Command.SPLIT_CONDO, args)):
		return false
	_follow = Vector2i(run[0], run[1])
	return true


## The words on a join button: its side, and the money it takes (the fee, plus the sale prices a sold condo pays back).
static func join_text(direction: int, plan: Dictionary) -> String:
	var side := "left" if direction < 0 else "right"
	if plan.is_empty():
		return "Join %s" % side
	return "Join %s ($%d)" % [side, plan["net"]]


## The hover words on a join button: what it makes, or why it cannot.
static func join_tip(plan: Dictionary) -> String:
	if plan.is_empty():
		return "No condo on this side to join with."
	var reason: int = plan["reason"]
	if reason == RoomsScript.SHORT_OF_FUNDS:
		return "Not enough money: needs $%d." % plan["net"]
	if reason != RoomsScript.OK:
		return String(Ghost.ROOM_TEXT.get(reason, "Cannot join these."))
	var text := "Joins the two into one %s: %d residents, sells for $%d." % [CatalogueScript.display_name(plan["kind"]), CatalogueScript.row(plan["kind"])["people"], CatalogueScript.cost(plan["kind"])]
	if plan["refund"] > 0:
		text += " Sold condos pay $%d back and their residents leave." % plan["refund"]
	return text


## Asks the sim to repair the shown burned-out room (applies on the next tick). Returns true if queued.
func repair() -> bool:
	if tower == null or not is_open() or not tower.rooms.is_charred(room_id):
		return false
	var run := tower.rooms.run_of(tower.grid, room_id)
	if run.is_empty():
		return false
	var args: Array[int] = [run[0], run[1]]
	return tower.enqueue(TowerSim.Command.make(tower.tick + 1, TowerSim.Command.REPAIR_ROOM, args))


func _process(_delta: float) -> void:
	if is_open() and tower != null and tower.tick != _shown_tick:
		_refresh()


func _refresh() -> void:
	if tower != null and _follow != Vector2i.ZERO:  # a join or split was asked for: if it replaced the room, show what stands there now
		var now := tower.grid.cell_at(_follow.x, _follow.y)
		var replaced := tower.rooms.kind_of(room_id) == ""
		_follow = Vector2i.ZERO
		if replaced and now != GridScript.EMPTY and tower.rooms.has_room(now):
			room_id = now
	if tower == null or tower.rooms.kind_of(room_id) == "":  # bulldozed
		close()
		return
	_shown_tick = tower.tick
	var info := RoomInfo.describe(tower, room_id)
	var lines := RoomInfo.lines_for(info)
	lines.append_array(StoryFeed.room_lines(tower, room_id))
	var charred: bool = tower.rooms.is_charred(room_id)
	if charred:
		lines.append("Burned out: empty and earning nothing until repaired (or bulldozed)")
	panel.show_info(info["label"], lines)
	CogenHazard.selected = room_id if tower.rooms.kind_of(room_id) == "cogen_plant" else -1
	repair_button.visible = charred
	if charred:
		var cost := FireScript.repair_cost(tower.rooms.kind_of(room_id))
		repair_button.text = "Repair ($%d)" % cost
		repair_button.disabled = not pinned or tower.ledger.balance < cost
	var kind: String = tower.rooms.kind_of(room_id)
	look_row.visible = RoomLooks.count(kind) > 1 and not charred
	if look_row.visible:
		var picked := tower.looks.look_of(room_id)
		look_label.text = RoomLooks.name_of(kind, picked) if picked != -1 else "%s (auto)" % RoomLooks.name_of(kind, shown_look())
		for look_button: String in ["LookPrev", "LookNext"]:
			(look_row.get_node(look_button) as Button).disabled = not pinned
		(look_row.get_node("LookAuto") as Button).disabled = not pinned or picked == -1
	var value := RoomInfo.bar_value(info)
	bar.visible = value >= 0
	if value >= 0:
		bar.value = value
		var fill := StyleBoxFlat.new()
		fill.bg_color = RoomInfo.bar_color(info)
		bar.add_theme_stylebox_override("fill", fill)
	var is_theatre: bool = tower.rooms.kind_of(room_id) == TheatreScript.KIND and not charred
	film_row.visible = is_theatre
	if is_theatre:
		for row in TheatreScript.FILMS:
			var film_button := film_row.get_node("Film%d" % row["id"]) as Button
			film_button.disabled = not pinned or tower.theatre.film_of(room_id) == row["id"] or tower.ledger.balance < row["licence"]
	var units := CatalogueScript.condo_units(kind)
	join_row.visible = units >= 1 and not charred
	if join_row.visible:
		for direction in [-1, 1]:
			var plan := join_plan(direction)
			var join_button := join_row.get_node("Join%s" % ("Left" if direction < 0 else "Right")) as Button
			join_button.text = join_text(direction, plan)
			join_button.tooltip_text = join_tip(plan)
			join_button.disabled = not pinned or plan.is_empty() or plan["reason"] != RoomsScript.OK
		var split_button := join_row.get_node("SplitButton") as Button
		split_button.visible = units >= 2
		split_button.disabled = not pinned
	# Condos cannot change rent (the reference); only rentable kinds get the buttons.
	rent_row.visible = info["rentable"] and not charred
	for level in RentScript.LEVELS:
		var button := rent_row.get_child(level) as Button
		button.disabled = not pinned or level == info["rent_level"]
	(rent_row.get_node("BulkRentButton") as Button).disabled = not pinned


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE and is_open():
		close()
		get_viewport().set_input_as_handled()
		return
	var motion := event as InputEventMouseMotion
	if motion != null and not (is_open() and panel.contains_point(motion.position)):
		hover_at(get_viewport().get_canvas_transform().affine_inverse() * motion.position)


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var xform := get_viewport().get_canvas_transform()
	click_at(xform.affine_inverse() * click.position, PersonInfo.PICK_RADIUS_PX / maxf(xform.get_scale().x, 0.01))
