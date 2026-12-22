class_name PadNav
extends Node
## Gamepad navigation of every window and menu (#629), on the same action layer as the build cursor (#628):
## PadControls hands it each pad event first, and while a window is open it takes them. The D-pad and left
## stick move a focus ring between the window's buttons, sliders and drop-downs (by position, unless a
## control names its own focus_neighbor_*), A activates, B backs out (Esc, then the window's own close),
## and LB and RB switch tabs. The L3 button opens a window menu so every window can be reached without a
## keyboard. Windows that interrupt play (events, a fire, a rush report) take focus when they open, and B
## sets them aside until the window menu's "Answer events". Hints show glyphs for the buttons while the pad
## was the last device used. A window may define pad_panel() (what to navigate), pad_first() (the control
## to focus first) and pad_back() (true if it handled B). A window may also capture the pad: while its pad_capture()
## is true the D-pad and left stick call pad_cursor(dir) and A calls pad_pick() instead of moving the focus (bulk
## rent picks rooms this way). A control may carry the meta "pad_step" (a Callable taking a direction and returning
## true when it used the press) and "pad_press" (a Callable run by A): the overview map's picture moves the
## camera this way. View only: it never touches the sim.

const PersonInfo := preload("res://scripts/view/person_info.gd")

const STICK_TILT := 0.6
const RING_COLOUR := Color(1.0, 0.85, 0.3)
const MENU_LAYER := 25
const ENTRIES: Array = [
	["Inspect", "Inspect at the cursor"], ["Finance", "Finance"], ["Stars", "Stars and goals"], ["Save", "Save game"],
	["Load", "Load game"], ["Settings", "Settings"], ["Desk", "Tower Desk"], ["View", "View menu"], ["Map", "Overview map"],
	["BulkRent", "Bulk rent"], ["Photo", "Photo mode"], ["Cheats", "Cheats"], ["Events", "Answer events"], ["Quit", "Quit"],
]

var _main: Node
var _ghost: PlacementGhost
var _window: Control = null  ## The panel being navigated, or null.
var _window_layer: CanvasLayer = null
var _focus: Control = null
var _dismissed: Dictionary = {}  ## Instance id of an alert layer whose panel B set aside.
var _stick: Vector2i = Vector2i.ZERO
var _map_nav: bool = false  ## The overview map is a window only after the menu asks for it; B hands it back to the HUD.
var _armed: bool = false  ## True once the pad has shown the focus on this window; the first press otherwise only shows it.
var _menu_layer: CanvasLayer
var _menu: PanelContainer
var _ring: Panel
var _ring_glyph: PadGlyph
var _hint_panel: PanelContainer
var _hint_row: HBoxContainer
var _hint_key: String = ""


func bind(main: Node, ghost: PlacementGhost) -> void:
	_main = main
	_ghost = ghost
	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = MENU_LAYER
	add_child(_menu_layer)
	_menu = PanelContainer.new()
	_menu.name = "PadWindowMenu"
	_menu.visible = false
	_menu.set_anchors_preset(Control.PRESET_CENTER)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu_layer.add_child(_menu)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(240, 0)
	_menu.add_child(column)
	var title := Label.new()
	title.text = "Windows"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	for entry: Array in ENTRIES:
		var button := Button.new()
		button.name = entry[0] as String
		button.text = entry[1] as String
		button.pressed.connect(_choose.bind(entry[0] as String))
		column.add_child(button)
	var top := CanvasLayer.new()
	top.layer = 90
	add_child(top)
	_ring = Panel.new()
	_ring.name = "FocusRing"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.visible = false
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.set_border_width_all(3)
	box.border_color = RING_COLOUR
	box.set_corner_radius_all(4)
	_ring.add_theme_stylebox_override("panel", box)
	top.add_child(_ring)
	_ring_glyph = PadGlyph.make(KeyBindings.pad_code("pad_place"))
	_ring_glyph.visible = false
	top.add_child(_ring_glyph)
	_hint_panel = PanelContainer.new()
	_hint_panel.name = "PadWindowHint"
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.visible = false
	_hint_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint_panel.offset_top += 40.0  # under the status bar; the toolbar menus open upward from the bottom, so nothing hides it
	_hint_panel.offset_bottom += 40.0
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.grow_vertical = Control.GROW_DIRECTION_END
	top.add_child(_hint_panel)
	_hint_row = HBoxContainer.new()
	_hint_row.add_theme_constant_override("separation", 10)
	_hint_panel.add_child(_hint_row)


## True while a window or menu is open: the build cursor and camera stand still.
func modal() -> bool:
	_refresh()
	return _window != null


## The control the ring is on, or null.
func focused() -> Control:
	return _focus


## Every control the pad can land on in the open window, in tree order.
func reachable_controls() -> Array[Control]:
	_refresh()
	return _candidates()


## Where a press in a direction would move the focus from a control, or null.
func neighbor_of(from: Control, dir: Vector2i) -> Control:
	return _nearest(from, dir)


func window_panel() -> Control:
	_refresh()
	return _window


func menu_open() -> bool:
	return _menu.visible


func open_menu() -> void:
	_menu.visible = true
	_dismissed.clear()
	_refresh()


func _process(_delta: float) -> void:
	_refresh()
	var shown := KeyBindings.pad_active and _window != null
	_ring.visible = shown and _focus != null
	_ring_glyph.visible = _ring.visible
	_hint_panel.visible = shown
	if _ring.visible:
		var rect := _focus.get_global_rect().grow(3.0)
		_ring.position = rect.position
		_ring.size = rect.size
		_ring_glyph.set_code(KeyBindings.pad_code("pad_place"))
		_ring_glyph.position = Vector2(rect.end.x - _ring_glyph.size.x * 0.6, rect.position.y - _ring_glyph.size.y * 0.6)
	if shown:
		_update_hint()


## Finds the top window, and moves the focus onto it when it is new or the focused control went away.
func _refresh() -> void:
	if _main == null:
		return
	var layer: CanvasLayer = null
	var panel: Control = null
	var top := -1
	for node: Node in _main.get_children():
		var candidate := _panel_of(node)
		if candidate != null and (node as CanvasLayer).layer >= top:
			top = (node as CanvasLayer).layer
			layer = node as CanvasLayer
			panel = candidate
	if _menu.visible and MENU_LAYER >= top:
		layer = _menu_layer
		panel = _menu
	for id: int in _dismissed.keys():
		var gone := not is_instance_id_valid(id) or _panel_of(instance_from_id(id) as Node, true) == null
		if gone:
			_dismissed.erase(id)
	if not OverviewMap.open:
		_map_nav = false
	var changed := panel != _window
	_window = panel
	_window_layer = layer
	if panel == null or not KeyBindings.pad_active:
		_armed = false
	if panel == null:
		_focus = null
		return
	if changed:
		_focus = null
		_armed = KeyBindings.pad_active
	if _focus == null or not is_instance_valid(_focus) or not _usable(_focus):
		if KeyBindings.pad_active or changed:
			_focus = _first_focus()


## The panel a CanvasLayer shows as a window, or null when it is closed, not a window, or set aside.
func _panel_of(node: Node, count_dismissed: bool = false) -> Control:
	var layer := node as CanvasLayer
	if layer == null or not layer.visible or node is TutorialPanel or (node is OverviewMap and not _map_nav):
		return null
	var panel: Control = null
	if node.has_method("pad_panel"):
		panel = node.call("pad_panel") as Control
	else:
		panel = node.get("panel") as Control
	if panel == null or not panel.is_visible_in_tree():
		return null
	if node.get("pinned") == false:  # a room window that only follows the mouse is not a window yet
		return null
	if not count_dismissed and _dismissed.has(node.get_instance_id()):
		return null
	return panel


func _is_alert(layer: CanvasLayer) -> bool:
	return layer is EventWindow or layer is FireDialog or layer is RushCard


## Takes one pad event. True if it was used, so the build cursor does not also act on it.
func handle(event: InputEvent) -> bool:
	var motion := event as InputEventJoypadMotion
	if motion != null:
		_stick_motion(motion)
		return false
	var code := KeyBindings.pad_code_of(event)
	if code == KeyBindings.PAD_NONE:
		return false
	_refresh()
	if code == KeyBindings.pad_code("pad_windows"):
		if _window == null or _window == _menu:
			_menu.visible = not _menu.visible
			_dismissed.clear()
			_refresh()
			_armed = _menu.visible
		return true
	if _window == null:
		return false
	if code == KeyBindings.pad_code("pad_pause") or code == KeyBindings.pad_code("pad_speed"):
		return false  # pause and speed work with a window open
	if not _armed and code != KeyBindings.pad_code("pad_cancel"):
		_armed = true  # the first press only shows where the focus is
		if _focus == null or not _usable(_focus):
			_focus = _first_focus()
		return true
	if code == KeyBindings.pad_code("pad_cancel"):
		_back()
	elif code == KeyBindings.pad_code("pad_place"):
		_activate()
	elif code == KeyBindings.pad_code("pad_up"):
		_move(Vector2i.UP)
	elif code == KeyBindings.pad_code("pad_down"):
		_move(Vector2i.DOWN)
	elif code == KeyBindings.pad_code("pad_left"):
		_move(Vector2i.LEFT)
	elif code == KeyBindings.pad_code("pad_right"):
		_move(Vector2i.RIGHT)
	elif code == KeyBindings.pad_code("pad_menu_prev"):
		_tab(-1)
	elif code == KeyBindings.pad_code("pad_menu_next"):
		_tab(1)
	return true


## The left stick moves the focus once per push past STICK_TILT, like a D-pad tap.
func _stick_motion(motion: InputEventJoypadMotion) -> void:
	if motion.axis != JOY_AXIS_LEFT_X and motion.axis != JOY_AXIS_LEFT_Y:
		return
	var value := 0
	if motion.axis_value > STICK_TILT:
		value = 1
	elif motion.axis_value < -STICK_TILT:
		value = -1
	var was := _stick
	if motion.axis == JOY_AXIS_LEFT_X:
		_stick.x = value
	else:
		_stick.y = value
	if value == 0 or _stick == was:
		return
	KeyBindings.pad_active = true
	_refresh()
	if _window == null:
		return
	if not _armed or _focus == null:
		_armed = true
		_focus = _first_focus()
	else:
		_move(Vector2i(_stick.x if motion.axis == JOY_AXIS_LEFT_X else 0, _stick.y if motion.axis == JOY_AXIS_LEFT_Y else 0))


# --- focus ---

## Controls the pad can land on: enabled buttons and drop-downs, sliders, spin boxes and text fields.
func _usable(control: Control) -> bool:
	if control == null or not control.is_visible_in_tree():
		return false
	if control is BaseButton:
		return not (control as BaseButton).disabled
	if control is LineEdit:
		return not (control.get_parent() is SpinBox)
	return control is Range or control.has_meta("pad_step")


func _candidates() -> Array[Control]:
	var found: Array[Control] = []
	if _window == null:
		return found
	if _usable(_window):
		found.append(_window)
	for node: Node in _window.find_children("*", "Control", true, false):
		if _usable(node as Control):
			found.append(node as Control)
	return found


func _first_focus() -> Control:
	var wanted: Control = null
	if _window_layer != null and _window_layer.has_method("pad_first"):
		wanted = _window_layer.call("pad_first") as Control
	if wanted != null and _usable(wanted):
		return wanted
	var all := _candidates()
	return all[0] if not all.is_empty() else null


## True while the open window has taken over the D-pad and A (see the header).
func _capturing() -> bool:
	return _window_layer != null and _window_layer != _menu_layer and _window_layer.has_method("pad_capture") and _window_layer.call("pad_capture") as bool


func _move(dir: Vector2i) -> void:
	if _capturing():
		_window_layer.call("pad_cursor", dir)
		return
	var current := _focus
	if current == null or not is_instance_valid(current):
		_focus = _first_focus()
		return
	if current.has_meta("pad_step") and (current.get_meta("pad_step") as Callable).call(dir) as bool:
		return
	if dir.x != 0 and _adjust(current, dir.x):
		return
	var side: Side = SIDE_LEFT
	if dir.y < 0:
		side = SIDE_TOP
	elif dir.y > 0:
		side = SIDE_BOTTOM
	elif dir.x > 0:
		side = SIDE_RIGHT
	var named := current.get_node_or_null(current.get_focus_neighbor(side)) as Control
	var next: Control = named if named != null and _usable(named) else _nearest(current, dir)
	if next != null:
		_focus = next
		_reveal(next)


## Left or right on a slider, spin box or drop-down changes its value instead of moving. True if it did.
func _adjust(control: Control, sign_value: int) -> bool:
	if control is OptionButton:
		_cycle(control as OptionButton, sign_value)
		return true
	if control is Range:
		var slider := control as Range
		var step := slider.step if slider.step > 0.0 else (slider.max_value - slider.min_value) / 20.0
		slider.value = clampf(slider.value + step * sign_value, slider.min_value, slider.max_value)
		return true
	return false


func _cycle(option: OptionButton, delta: int) -> void:
	var count := option.item_count
	if count < 2:
		return
	var index := option.selected
	for _i in count:
		index = posmod(index + delta, count)
		if not option.is_item_disabled(index):
			break
	option.select(index)
	option.item_selected.emit(index)


## The nearest usable control in a direction: along the direction first, and across it counting double.
func _nearest(from: Control, dir: Vector2i) -> Control:
	var origin := from.get_global_rect().get_center()
	var best: Control = null
	var best_score := INF
	for candidate in _candidates():
		if candidate == from:
			continue
		var delta := candidate.get_global_rect().get_center() - origin
		var along := delta.x * dir.x + delta.y * dir.y
		var across := absf(delta.x * dir.y) + absf(delta.y * dir.x)
		if along <= 1.0:
			continue
		var score := along + across * 2.0
		if score < best_score:
			best_score = score
			best = candidate
	return best


func _reveal(control: Control) -> void:
	var node: Node = control.get_parent()
	while node != null and node != _window:
		if node is ScrollContainer:
			(node as ScrollContainer).ensure_control_visible(control)
		node = node.get_parent()


# --- actions ---

func _activate() -> void:
	if _capturing():
		_window_layer.call("pad_pick")
		return
	var control := _focus
	if control == null or not _usable(control):
		return
	if control.has_meta("pad_press"):
		(control.get_meta("pad_press") as Callable).call()
		return
	if control is OptionButton:
		_cycle(control as OptionButton, 1)
	elif control is BaseButton:
		var button := control as BaseButton
		if button.toggle_mode:
			button.button_pressed = not button.button_pressed
		button.pressed.emit()
	elif control is LineEdit:
		control.grab_focus()  # typing a name needs the keyboard


func _tab(delta: int) -> void:
	if _window_layer != null and _window_layer.has_method("pad_tab"):  # the Desk's tabs are buttons, not a TabContainer
		_window_layer.call("pad_tab", delta)
		_focus = _first_focus()
		return
	for node: Node in _window.find_children("*", "TabContainer", true, false):
		var tabs := node as TabContainer
		if tabs.is_visible_in_tree() and tabs.get_tab_count() > 1:
			tabs.current_tab = posmod(tabs.current_tab + delta, tabs.get_tab_count())
			_focus = null
			var page := tabs.get_current_tab_control()
			for node_in_page: Node in page.find_children("*", "Control", true, false):
				if _usable(node_in_page as Control):
					_focus = node_in_page as Control
					break
			if _focus == null:
				_focus = _first_focus()
			return


func _back() -> void:
	var layer := _window_layer
	if layer == _menu_layer:
		_menu.visible = false
		return
	if layer.has_method("pad_back") and layer.call("pad_back") as bool:
		return
	if layer is OverviewMap:
		_map_nav = false  # the map stays open in the dock; the pad hands it back to the build cursor
		(layer as OverviewMap).pad_leave()
		_refresh()
		return
	if _is_alert(layer):
		_dismissed[layer.get_instance_id()] = true
		return
	var was_pad := KeyBindings.pad_active
	for pressed in [true, false]:
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.physical_keycode = KEY_ESCAPE
		esc.pressed = pressed
		get_viewport().push_input(esc)
	KeyBindings.pad_active = was_pad  # a key pressed on the pad's behalf is not the keyboard
	_refresh()
	if _window == null or _window != _panel_of(layer):
		return
	for method: String in ["close_panel", "close_window", "close", "dismiss"]:
		if layer.has_method(method):
			layer.call(method)
			return


## A window menu entry was activated.
func _choose(entry: String) -> void:
	_menu.visible = false
	match entry:
		"Inspect": inspect()
		"Events": _dismissed.clear()
		_:
			var layer := _find_layer(entry)
			if layer == null:
				return
			match entry:
				"Finance", "Stars": layer.call("open")
				"Desk": layer.call("open_tab", 0)
				"View": layer.call("set_view_menu_open", true)
				"Map":
					OverviewMap.open = true
					_map_nav = true
				"BulkRent": layer.call("open")
				"Photo": layer.call("enter")
				"Cheats": layer.call("open")
				"Save": layer.call("open_save")
				"Load": layer.call("open_load")
				"Settings": layer.call("open")
				"Quit": layer.call("open")
	_refresh()


func _find_layer(entry: String) -> Node:
	for node: Node in _main.get_children():
		match entry:
			"Finance":
				if node is FinanceWindow: return node
			"Stars":
				if node is TowerDesk: return node  # the Goals window lives in the Desk's Milestones tab (#692)
			"Save", "Load":
				if node is SaveMenu: return node
			"Settings":
				if node is SettingsWindow: return node
			"Quit":
				if node is QuitConfirm: return node
			"Desk":
				if node is TowerDesk: return node
			"View":
				if node is Toolbar: return node
			"Map":
				if node is OverviewMap: return node
			"BulkRent":
				if node is BulkRent: return node
			"Photo":
				if node is PhotoMode: return node
			"Cheats":
				if node is CheatsPanel: return node
	return null


## Opens the room or elevator window for the cell under the build cursor, as a click on it would.
func inspect() -> void:
	if _ghost == null:
		return
	var world := _ghost.build_cursor.world_rect(false).get_center()
	_ghost.set_tool("")  # a click inspects only with no tool in hand
	var radius := PersonInfo.PICK_RADIUS_PX / maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)
	for node: Node in _main.get_children():
		if node is PersonWindow and (node as PersonWindow).open_at(world, radius):
			for other: Node in _main.get_children():  # a person near the cursor wins over the room behind them, as a click does
				if other is RoomWindow:
					(other as RoomWindow).close()
			return
	for node: Node in _main.get_children():
		if node is RoomWindow:
			(node as RoomWindow).click_at(world, radius)
	for node: Node in _main.get_children():
		if node is ElevatorWindow:
			(node as ElevatorWindow).click_at(world)


# --- hints ---

func _update_hint() -> void:
	var tabs := false
	for node: Node in _window.find_children("*", "TabContainer", true, false):
		tabs = tabs or ((node as TabContainer).is_visible_in_tree() and (node as TabContainer).get_tab_count() > 1)
	tabs = tabs or (_window_layer != null and _window_layer.has_method("pad_tab"))
	var back := "Close"
	if _window_layer != null and _is_alert(_window_layer):
		back = "Later"
	var select := "Select"
	if _capturing():
		select = "Pick room"
		back = "Stop picking"
	var key := "%s|%s|%s|%s|%s|%s|%s" % [KeyBindings.pad_code("pad_place"), KeyBindings.pad_code("pad_cancel"), KeyBindings.pad_code("pad_menu_prev"), KeyBindings.pad_code("pad_menu_next"), tabs, back, select]
	if key == _hint_key:
		return
	_hint_key = key
	for child in _hint_row.get_children():
		_hint_row.remove_child(child)
		child.queue_free()
	_hint_pair("pad_place", select)
	_hint_pair("pad_cancel", back)
	if tabs:
		_hint_pair("pad_menu_prev", "")
		_hint_pair("pad_menu_next", "Tab")
	var move := Label.new()
	move.text = "D-pad move"
	_hint_row.add_child(move)


func _hint_pair(id: String, text: String) -> void:
	_hint_row.add_child(PadGlyph.make(KeyBindings.pad_code(id)))
	if text != "":
		var label := Label.new()
		label.text = text
		_hint_row.add_child(label)
