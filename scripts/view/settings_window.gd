class_name SettingsWindow
extends CanvasLayer
## The Settings window (#248): Display, Sound, Keys and New game tabs. Opened from the toolbar or the start
## menu through the "settings_window" group (toggle), or with F10; Esc closes it. Every control saves at once
## into user://settings.cfg through the settings classes. Starting funds only apply to the next new game.
## View only.

const SoundSettingsScript := preload("res://scripts/view/sound/sound_settings.gd")
const MotionSettings := preload("res://scripts/view/motion_settings.gd")
const TouchSettings := preload("res://scripts/view/touch_settings.gd")
const HudScript := preload("res://scripts/view/hud.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const SynergyLook := preload("res://scripts/view/synergy_look.gd")
const TransportLook := preload("res://scripts/view/transport_look.gd")
const NATIVE_ID: int = 0  ## Item 0 of the resolution list is the monitor's native size.

var panel: PanelContainer
var _tabs: TabContainer
var _keys_list: VBoxContainer
var _key_buttons: Dictionary = {}  ## action id -> Button
var _key_status: Label
var _pad_buttons: Dictionary = {}  ## pad action id -> Button
var _dead_zone: HSlider
var _pad_capturing: String = ""  ## Pad action waiting for a button; empty when not rebinding.
var _capturing: String = ""  ## Action waiting for a key press; empty when not rebinding.
var _running_note: Label
var tower: Tower = null  ## The running tower, set by main; only read, to show its difficulty (#380).
var _display: Node = null
var _mods_box: VBoxContainer = null
var _see_through: CheckButton  ## "Elevators see-through" (#272), moved here from the toolbar (#683).
var _synergies: CheckButton  ## "Synergies" (#294).
var _mute: CheckButton  ## "Sound on": the N key changes the mute too, so open() brings the switch in step.


func _init() -> void:
	layer = 30
	name = "SettingsWindow"


func _ready() -> void:
	add_to_group("settings_window")
	add_to_group("key_labels")
	_display = get_tree().root.get_node_or_null("DisplaySettings")
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.visible = false
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(620, 460)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_tabs = TabContainer.new()
	_tabs.name = "Tabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)
	_build_display()
	_build_view()
	_build_sound()
	_build_keys()
	_build_pad()
	_build_game()
	_build_mods()
	var close := Button.new()
	close.name = "Close"
	close.text = "Close (Esc)"
	close.pressed.connect(close_window)
	column.add_child(close)
	var quit := Button.new()
	quit.name = "Quit"
	quit.text = "Quit game"
	quit.pressed.connect(func() -> void: get_tree().call_group("quit_confirm", "open"))
	column.add_child(quit)


func is_open() -> bool:
	return panel != null and panel.visible


func toggle() -> void:
	if is_open():
		close_window()
	else:
		open()


func open() -> void:
	panel.visible = true
	_sync_view()
	_running_note.text = _running_text()
	_refresh_mods()


func close_window() -> void:
	_stop_capture()
	_stop_pad_capture()
	panel.visible = false
	get_tree().call_group("key_labels", "refresh_key_labels")


## The keys bound to the view options changed: show them.
func refresh_key_labels() -> void:
	if _see_through != null:
		_see_through.text = "Elevators see-through (%s)" % KeyBindings.key_name("see_through")
		_synergies.text = "Synergies (%s)" % KeyBindings.key_name("synergies")
		_mute.text = "Sound on (%s)" % KeyBindings.key_name("mute")


## A key (V, Y, N) may have changed an option while this window was shut: bring the switches in step.
func _sync_view() -> void:
	if _see_through == null:
		return
	_see_through.set_pressed_no_signal(TransportLook.see_through)
	_synergies.set_pressed_no_signal(SynergyLook.on)
	_mute.set_pressed_no_signal(not SoundSettingsScript.muted)


## F10 opens or closes; Esc closes (and cancels a key capture first).
func _input(event: InputEvent) -> void:
	if _pad_capturing != "" and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		var code := KeyBindings.pad_code_of(event)
		if code != KeyBindings.PAD_NONE:
			_finish_pad_capture(code)
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _pad_capturing != "":
		if key.keycode == KEY_ESCAPE:
			_stop_pad_capture()
			get_viewport().set_input_as_handled()
	elif _capturing != "":
		_finish_capture(key)
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_F10:
		toggle()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE and is_open():
		close_window()
		get_viewport().set_input_as_handled()


func _tab(tab_name: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = tab_name
	_tabs.add_child(box)
	return box


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(170, 0)
	row.add_child(label)
	parent.add_child(row)
	return row


# --- Display ---

func _build_display() -> void:
	var box := _tab("Display")
	if _display == null:  # a tool run without the autoload
		var note := Label.new()
		note.text = "Display settings need the running game."
		box.add_child(note)
		return
	var mode := OptionButton.new()
	mode.name = "WindowMode"
	for i in _display.MODE_NAMES.size():
		mode.add_item(_display.MODE_NAMES[i], i)
	mode.selected = _display.window_mode
	mode.item_selected.connect(func(index: int) -> void: _display.set_window_mode(index))
	_row(box, "Window mode").add_child(mode)
	var res := OptionButton.new()
	res.name = "Resolution"
	res.tooltip_text = "Window size in Windowed mode. Full screen and Borderless use the whole monitor."
	var native: Vector2i = DisplayServer.screen_get_size(get_window().current_screen)
	res.add_item("Native (%d x %d)" % [native.x, native.y], NATIVE_ID)
	res.set_item_metadata(0, native)
	for i in _display.RESOLUTIONS.size():
		var size: Vector2i = _display.RESOLUTIONS[i]
		res.add_item("%d x %d" % [size.x, size.y], i + 1)
		res.set_item_metadata(i + 1, size)
	res.selected = _resolution_index(res)
	res.item_selected.connect(func(index: int) -> void: _display.set_resolution(res.get_item_metadata(index) as Vector2i))
	_row(box, "Resolution (windowed)").add_child(res)
	var ui := OptionButton.new()
	ui.name = "UiScale"
	ui.tooltip_text = "Makes the whole interface and the view bigger or smaller, on top of the automatic pixel scale."
	for i in _display.UI_SCALES.size():
		ui.add_item("%d%%" % _display.UI_SCALES[i], i)
	ui.selected = _display.UI_SCALES.find(_display.ui_scale)
	ui.item_selected.connect(func(index: int) -> void: _display.set_ui_scale(_display.UI_SCALES[index] as int))
	_row(box, "UI scale").add_child(ui)
	var colour := OptionButton.new()
	colour.name = "ColourVision"
	colour.tooltip_text = "Recolours the heat overlays and the placement tint. Letters and symbols show in every mode."
	for i in ColourVision.NAMES.size():
		colour.add_item(ColourVision.NAMES[i], i)
	ColourVision.load_setting()
	colour.selected = ColourVision.mode
	colour.item_selected.connect(func(index: int) -> void: ColourVision.set_mode(index))
	_row(box, "Colour vision").add_child(colour)


func _resolution_index(res: OptionButton) -> int:
	for i in res.item_count:
		if (res.get_item_metadata(i) as Vector2i) == _display.resolution:
			return i
	return 0


# --- View ---

## The options that used to crowd the toolbar (#683): graphics style, elevators see-through, synergies, auto-fill floor and
## the rush report popup. Each saves at once as before.
func _build_view() -> void:
	var box := _tab("View")
	ViewSettings.load_settings()
	TransportLook.load_setting()
	var graphics := OptionButton.new()
	graphics.name = "Graphics"
	graphics.tooltip_text = "Graphics style: Classic or Detailed. View only."
	graphics.add_item("Classic", 0)
	graphics.add_item("Detailed", 1)
	graphics.selected = 1 if ViewSettings.detailed_graphics else 0
	graphics.item_selected.connect(func(index: int) -> void: ViewSettings.set_detailed_graphics(index == 1))
	_row(box, "Graphics style").add_child(graphics)
	_see_through = _check(box, "SeeThrough", "Elevators see-through (%s)" % KeyBindings.key_name("see_through"),
		"Draw elevator shafts as an outline so the rooms behind them show. View only.", TransportLook.see_through,
		func(on: bool) -> void: TransportLook.set_see_through(on))
	_synergies = _check(box, "Synergies", "Synergies (%s)" % KeyBindings.key_name("synergies"),
		"Tint each room by what its neighbours do to it, green boost to red harm; hover a room to see what acts on it. View only.", SynergyLook.on,
		func(on: bool) -> void: SynergyLook.on = on)
	_check(box, "AutoFill", "Auto-fill floor",
		"Building on a level fills the empty floor between the new item and the floor beside it, and adds the cost. View option.", ViewSettings.auto_fill,
		ViewSettings.set_auto_fill)
	_check(box, "RushReportPopup", "Rush report popup",
		"Pop up the rush-hour report card when a rush leaves its worst lift shaft's riders angry. The report is always logged. View option.", ViewSettings.rush_card,
		ViewSettings.set_rush_card)


func _check(box: Control, node_name: String, text: String, tip: String, value: bool, on_toggled: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.name = node_name
	check.text = text
	check.tooltip_text = tip
	check.button_pressed = value
	check.toggled.connect(on_toggled)
	box.add_child(check)
	return check


# --- Sound ---

func _build_sound() -> void:
	var box := _tab("Sound")
	SoundSettingsScript.load_settings()
	var mute := CheckButton.new()
	mute.name = "SoundOn"
	mute.text = "Sound on (%s)" % KeyBindings.key_name("mute")
	_mute = mute
	mute.button_pressed = not SoundSettingsScript.muted
	mute.toggled.connect(func(on: bool) -> void: SoundSettingsScript.set_muted(not on))
	box.add_child(mute)
	_slider(box, "MasterVolume", "Master volume", SoundSettingsScript.master,
		func(v: int) -> void: SoundSettingsScript.set_master(v))
	var names: Dictionary = {&"Events": "Effects volume", &"Ambience": "Ambience volume", &"UI": "Interface volume"}
	for bus: StringName in [&"Events", &"Ambience", &"UI"]:
		_slider(box, String(bus) + "Volume", names[bus] as String, SoundSettingsScript.volumes[bus] as int,
			func(v: int) -> void: SoundSettingsScript.set_volume(bus, v))


func _slider(box: Control, node_name: String, text: String, value: int, on_change: Callable) -> void:
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.value = float(value)
	slider.custom_minimum_size = Vector2(220, 0)
	slider.value_changed.connect(func(v: float) -> void: on_change.call(int(v)))
	_row(box, text).add_child(slider)


# --- Keys ---

func _build_keys() -> void:
	var box := _tab("Keys")
	var hint := Label.new()
	hint.text = "Click a key, then press the new one. Esc cancels; Esc, F10, F11 and Enter are reserved."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 280)
	box.add_child(scroll)
	_keys_list = VBoxContainer.new()
	_keys_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_keys_list)
	_key_status = Label.new()
	_key_status.name = "KeyStatus"
	for row: Array in KeyBindings.ACTIONS:
		var id: String = row[0] as String
		var line := _row(_keys_list, row[1] as String)
		var button := Button.new()
		button.name = "Key_" + id
		button.custom_minimum_size = Vector2(150, 0)
		button.pressed.connect(_begin_capture.bind(id))
		line.add_child(button)
		_key_buttons[id] = button
	box.add_child(_key_status)
	var reset := Button.new()
	reset.name = "ResetKeys"
	reset.text = "Reset keys to defaults"
	reset.pressed.connect(reset_keys)
	box.add_child(reset)
	_refresh_keys()


func _refresh_keys() -> void:
	for id: String in _key_buttons:
		var button: Button = _key_buttons[id]
		button.text = "Press a key..." if id == _capturing else KeyBindings.key_name(id)


func _begin_capture(id: String) -> void:
	_capturing = id
	_key_status.text = "Press the new key for: %s" % KeyBindings.label_of(id)
	_refresh_keys()


func _stop_capture() -> void:
	_capturing = ""
	if _key_status != null:
		_key_status.text = ""
		_refresh_keys()


## Applies the key the player pressed to the action being rebound. Esc cancels.
func _finish_capture(key: InputEventKey) -> void:
	var id: String = _capturing
	if key.keycode == KEY_ESCAPE:
		_stop_capture()
		return
	if not KeyBindings.set_binding(id, key.keycode):
		_key_status.text = "%s cannot be used. Press another key, or Esc to cancel." % OS.get_keycode_string(key.keycode)
		return
	_capturing = ""
	var shared: Array[String] = KeyBindings.shared_with(id)
	_key_status.text = "" if shared.is_empty() else "Also used by: %s" % ", ".join(shared)
	_refresh_keys()


func reset_keys() -> void:
	KeyBindings.reset_and_save()
	_stop_capture()


# --- Pad (#628) ---

func _build_pad() -> void:
	var box := _tab("Pad")
	var hint := Label.new()
	hint.text = "Click a button, then press the new one on the pad (a button or a trigger). Esc cancels. The sticks are fixed: left moves the cursor, right pans."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var zone := HSlider.new()
	zone.name = "DeadZone"
	zone.min_value = 0
	zone.max_value = 90
	zone.step = 5
	zone.value = float(KeyBindings.pad_dead_zone)
	zone.custom_minimum_size = Vector2(220, 0)
	zone.value_changed.connect(func(v: float) -> void: KeyBindings.set_dead_zone(int(v)))
	_dead_zone = zone
	_row(box, "Stick dead zone (%)").add_child(zone)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 240)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for row: Array in KeyBindings.PAD_ACTIONS:
		var id: String = row[0] as String
		var button := Button.new()
		button.name = "Pad_" + id
		button.custom_minimum_size = Vector2(150, 0)
		button.pressed.connect(_begin_pad_capture.bind(id))
		_row(list, row[1] as String).add_child(button)
		_pad_buttons[id] = button
	var reset := Button.new()
	reset.name = "ResetPad"
	reset.text = "Reset pad to defaults"
	reset.pressed.connect(reset_pad)
	box.add_child(reset)
	_refresh_pad()


func _refresh_pad() -> void:
	for id: String in _pad_buttons:
		var button: Button = _pad_buttons[id]
		button.text = "Press a button..." if id == _pad_capturing else KeyBindings.pad_name(id)


func _begin_pad_capture(id: String) -> void:
	_pad_capturing = id
	KeyBindings.pad_capturing = true
	_refresh_pad()


func _stop_pad_capture() -> void:
	_pad_capturing = ""
	KeyBindings.pad_capturing = false
	_refresh_pad()


## Binds the pressed pad code to the action being rebound.
func _finish_pad_capture(code: int) -> void:
	KeyBindings.set_pad_binding(_pad_capturing, code)
	_stop_pad_capture()


func reset_pad() -> void:
	KeyBindings.reset_pad_and_save()
	_stop_pad_capture()
	_dead_zone.set_value_no_signal(float(KeyBindings.pad_dead_zone))


# --- New game ---

## The Save folder row (#711): a text box, a Browse button and a Default button, with a line saying where saves go.
func _build_save_folder(box: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "Save folder (saves and autosaves; leave empty for the default. Do not play the same save on two PCs at once)"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	var row := HBoxContainer.new()
	box.add_child(row)
	var edit := LineEdit.new()
	edit.name = "SaveFolder"
	edit.placeholder_text = "Default"
	edit.text = SaveFolder.folder if SaveFolder.is_set() else ""
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	var status := Label.new()
	status.name = "SaveFolderStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = SaveFolder.status()
	var apply := func(path: String) -> void:
		SaveFolder.set_folder(path)
		edit.text = SaveFolder.folder
		status.text = SaveFolder.status()
	edit.text_submitted.connect(apply)
	var browse := Button.new()
	browse.name = "SaveFolderBrowse"
	browse.text = "Browse"
	row.add_child(browse)
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	dialog.dir_selected.connect(apply)
	add_child(dialog)
	browse.pressed.connect(func() -> void: dialog.popup_centered_ratio(0.6))
	var reset := Button.new()
	reset.name = "SaveFolderDefault"
	reset.text = "Default"
	reset.pressed.connect(func() -> void: apply.call(""))
	row.add_child(reset)
	box.add_child(status)


func _build_game() -> void:
	var box := _tab("Game")
	var info := Label.new()
	info.text = "Starting funds and difficulty are chosen on the New game screen; they never change a tower already running."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)
	_running_note = Label.new()
	_running_note.name = "RunningDifficulty"
	_running_note.text = _running_text()
	_running_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_running_note)
	_build_save_folder(box)

	var cheats := CheckBox.new()
	cheats.name = "Cheats"
	cheats.text = "Cheats (our own; marks the tower and its saves)"
	cheats.button_pressed = CheatSettings.is_enabled()
	cheats.toggled.connect(CheatSettings.set_enabled)
	box.add_child(cheats)

	var calm := CheckBox.new()
	calm.name = "ReduceMotion"
	calm.text = "Reduce flashing and motion (fireworks, parades, fly-pasts, blinking lights)"
	calm.button_pressed = MotionSettings.is_reduced()
	calm.toggled.connect(MotionSettings.set_reduced)
	box.add_child(calm)

	var large := CheckBox.new()
	large.name = "LargeTouchTargets"
	large.text = "Large touch targets (taller buttons for a touch screen)"
	large.button_pressed = TouchSettings.is_large()
	large.toggled.connect(func(on: bool) -> void:
		TouchSettings.set_large(on)
		TouchSettings.apply_tree(get_tree().root))
	box.add_child(large)

	var markers := CheckBox.new()
	markers.name = "StoryMarkers"
	markers.text = "Story markers over tenants in a story (when zoomed in)"
	ViewSettings.load_settings()
	markers.button_pressed = ViewSettings.story_markers
	markers.toggled.connect(ViewSettings.set_story_markers)
	box.add_child(markers)

	var desk := CheckBox.new()
	desk.name = "DeskPopups"
	desk.text = "Tower Desk advice pop-ups (when a star is reached or the funds will not last a quarter)"
	desk.button_pressed = ViewSettings.desk_popups
	desk.toggled.connect(ViewSettings.set_desk_popups)
	box.add_child(desk)


## Read-only: the difficulty of the tower now running. It is fixed when a tower is built and cannot change mid-game.
func _running_text() -> String:
	var preset: int = tower.difficulty if tower != null else NewGameSettings.applied_difficulty
	return "This tower: %s difficulty (fixed for the life of the tower). Choose the next one on the New game screen." % Difficulty.label(preset)


## The Mods page (#627): every mod found in user://mods with an on/off box and its validation errors. A mod with any
## error is not loaded. Changes apply to the next new game or load.
func _build_mods() -> void:
	_mods_box = _tab("Mods")
	_refresh_mods()


func _refresh_mods() -> void:
	for child: Node in _mods_box.get_children():
		_mods_box.remove_child(child)
		child.queue_free()
	var info := Label.new()
	info.name = "ModsInfo"
	info.text = "Mods live in the mods folder of the game's user data. Changes apply to the next new game or load; a mod with errors is not loaded. Mod data must not contain the original game's art, text or data."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mods_box.add_child(info)
	var found := ModSettings.status()
	if found.is_empty():
		var none := Label.new()
		none.name = "NoMods"
		none.text = "No mods found."
		_mods_box.add_child(none)
	for entry: Dictionary in found:
		var box := CheckBox.new()
		box.name = "Mod_" + str(entry["folder"])
		box.text = "%s %s by %s" % [entry["name"], entry["version"], entry["author"]]
		box.button_pressed = entry["enabled"]
		box.disabled = not (entry["errors"] as Array).is_empty() and not entry["enabled"]
		box.toggled.connect(_on_mod_toggled.bind(str(entry["name"])))
		_mods_box.add_child(box)
		for problem: String in entry["errors"]:
			var label := Label.new()
			label.text = "  " + problem
			label.modulate = Color(1.0, 0.55, 0.5)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_mods_box.add_child(label)


func _on_mod_toggled(on: bool, mod_name: String) -> void:
	ModSettings.set_enabled(mod_name, on)
