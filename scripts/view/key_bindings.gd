class_name KeyBindings
extends RefCounted
## Rebindable keys (#248). One table of the game's main actions with their default keys; the Settings
## window edits it and it is saved in user://settings.cfg, section "keys". Handlers ask is_key(event, id)
## instead of comparing a fixed keycode. Keys the game reserves (Esc, F10, F11, Enter) cannot be bound.
## View only: the sim never sees a key.

static var SETTINGS_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "keys"
const RESERVED: Array[int] = [KEY_ESCAPE, KEY_F10, KEY_F11, KEY_ENTER, KEY_KP_ENTER, KEY_NONE]

## [id, label, default keycode], in the order the window lists them.
const ACTIONS: Array = [
	["pause", "Pause / resume", KEY_SPACE],
	["speed_1", "Speed 1", KEY_1],
	["speed_2", "Speed 2", KEY_2],
	["speed_3", "Speed 3", KEY_3],
	["tool_lobby", "Tool: lobby", KEY_L],
	["tool_floor", "Tool: floor", KEY_F],
	["tool_stairs", "Tool: stairs", KEY_S],
	["tool_escalator", "Tool: escalator", KEY_X],
	["tool_office", "Tool: office", KEY_O],
	["tool_condo", "Tool: condo", KEY_C],
	["tool_shaft", "Tool: local elevator shaft", KEY_E],
	["tool_car", "Tool: local elevator car", KEY_A],
	["tool_bulldoze", "Tool: bulldoze", KEY_B],
	["tool_replace", "Tool: replace", KEY_R],
	["cam_left", "Camera left", KEY_A],
	["cam_right", "Camera right", KEY_D],
	["cam_up", "Camera up", KEY_W],
	["cam_down", "Camera down", KEY_S],
	["see_through", "Elevators see-through", KEY_V],
	["transport_glass", "Transport see-through (Detailed)", KEY_U],
	["synergies", "Synergy overlay", KEY_Y],
	["disruptions", "Disruptions view", KEY_I],
	["heat", "Heat map overlay", KEY_H],
	["overview_map", "Overview map", KEY_P],
	["bulk_rent", "Bulk rent", KEY_K],
	["messages", "Message log", KEY_M],
	["finance", "Finance window", KEY_T],
	["stars", "Star window", KEY_G],
	["desk", "Tower Desk (advice, milestones, approaches)", KEY_J],
	["mute", "Sound on / off", KEY_N],
	["build_left", "Build cursor left (Shift: 10)", KEY_LEFT],
	["build_right", "Build cursor right (Shift: 10)", KEY_RIGHT],
	["build_up", "Build cursor up (Shift: stretch a shaft or lobby)", KEY_UP],
	["build_down", "Build cursor down (Shift: shrink a shaft or lobby)", KEY_DOWN],
	["build_place", "Build at the cursor", KEY_ENTER],
	["build_place_alt", "Build at the cursor (second key)", KEY_SPACE],
	["build_menu", "Build menu: next category (Shift: previous)", KEY_TAB],
	["build_pick_1", "Build menu item 1", KEY_1],
	["build_pick_2", "Build menu item 2", KEY_2],
	["build_pick_3", "Build menu item 3", KEY_3],
	["build_pick_4", "Build menu item 4", KEY_4],
	["build_pick_5", "Build menu item 5", KEY_5],
	["build_pick_6", "Build menu item 6", KEY_6],
	["build_pick_7", "Build menu item 7", KEY_7],
	["build_pick_8", "Build menu item 8", KEY_8],
	["build_pick_9", "Build menu item 9", KEY_9],
	["build_pick_10", "Build menu item 10", KEY_0],
	["photo_mode", "Photo mode", KEY_F8],
	["cheats", "Cheats panel (needs the Cheats setting)", KEY_F9],
]

## Gamepad (#628): [id, label, default]. A value below AXIS_BASE is a JOY_BUTTON_*; AXIS_BASE plus an axis
## is a trigger pulled past half. Sticks are not in the table: left moves the cursor and right pans, both
## past the dead zone. Saved in the "pad" section of the same settings file.
const PAD_SECTION := "pad"
const AXIS_BASE := 100
const PAD_NONE := -1
const PAD_ACTIONS: Array = [
	["pad_left", "Cursor left", JOY_BUTTON_DPAD_LEFT],
	["pad_right", "Cursor right", JOY_BUTTON_DPAD_RIGHT],
	["pad_up", "Cursor up", JOY_BUTTON_DPAD_UP],
	["pad_down", "Cursor down", JOY_BUTTON_DPAD_DOWN],
	["pad_place", "Build / open the build menu / pick", JOY_BUTTON_A],
	["pad_cancel", "Cancel the tool / close the menu", JOY_BUTTON_B],
	["pad_bulldoze", "Tool: bulldoze", JOY_BUTTON_X],
	["pad_info", "Info on the cell under the cursor", JOY_BUTTON_Y],
	["pad_menu_prev", "Build menu: previous category", JOY_BUTTON_LEFT_SHOULDER],
	["pad_menu_next", "Build menu: next category", JOY_BUTTON_RIGHT_SHOULDER],
	["pad_zoom_out", "Zoom out", AXIS_BASE + JOY_AXIS_TRIGGER_LEFT],
	["pad_zoom_in", "Zoom in", AXIS_BASE + JOY_AXIS_TRIGGER_RIGHT],
	["pad_stretch", "Hold: up and down stretch a shaft or lobby", JOY_BUTTON_RIGHT_STICK],
	["pad_pause", "Pause / resume", JOY_BUTTON_START],
	["pad_speed", "Cycle speed", JOY_BUTTON_BACK],
	["pad_windows", "Open the window menu (finance, stars, save, settings...)", JOY_BUTTON_LEFT_STICK],
]
const DEFAULT_DEAD_ZONE := 25  ## Percent of the stick's travel that is ignored.

const PICK_COUNT := 10  ## Menu items the number keys reach (#613): build_pick_1 to build_pick_10.

## action id -> keycode, every action always present.
static var bindings: Dictionary = {}
static var _loaded: bool = false
## Pad action id -> code (button, or AXIS_BASE plus a trigger axis), every action always present.
static var pad_bindings: Dictionary = {}
static var pad_dead_zone: int = DEFAULT_DEAD_ZONE
## True while the pad was the last device used, so hints name its buttons; keys and the mouse clear it.
static var pad_active: bool = false
## True while the Settings window waits for a pad button to rebind, so the press is not also a command.
static var pad_capturing: bool = false


static func default_key(id: String) -> int:
	for row: Array in ACTIONS:
		if row[0] == id:
			return row[2] as int
	return KEY_NONE


static func label_of(id: String) -> String:
	for row: Array in ACTIONS:
		if row[0] == id:
			return row[1] as String
	return id


static func _ensure() -> void:
	if not _loaded:
		_loaded = true
		reset_all()
		var config := ConfigFile.new()
		if config.load(SETTINGS_PATH) == OK:
			read(config)


static func keycode(id: String) -> int:
	_ensure()
	return bindings.get(id, default_key(id)) as int


static func key_name(id: String) -> String:
	return OS.get_keycode_string(keycode(id) as Key)


## True when the event's key is the one bound to the action (modifiers are the caller's concern).
static func is_key(key: InputEventKey, id: String) -> bool:
	return key.keycode == keycode(id)


## Binds an action to a key and saves. Returns false for a reserved or unknown key and changes nothing.
static func set_binding(id: String, code: int) -> bool:
	_ensure()
	if default_key(id) == KEY_NONE or code in RESERVED:
		return false
	bindings[id] = code
	save()
	return true


static func reset_all() -> void:
	_reset_keys()
	reset_pad()


static func _reset_keys() -> void:
	bindings = {}
	for row: Array in ACTIONS:
		bindings[row[0]] = row[2]


static func reset_pad() -> void:
	pad_bindings = {}
	for row: Array in PAD_ACTIONS:
		pad_bindings[row[0]] = row[2]
	pad_dead_zone = DEFAULT_DEAD_ZONE


## Back to the default keys, saved.
static func reset_and_save() -> void:
	_loaded = true
	_reset_keys()
	save()


## Back to the default pad buttons and dead zone, saved.
static func reset_pad_and_save() -> void:
	_loaded = true
	reset_pad()
	save()


## Other actions on the same key, as labels: shown as a note, never blocked (A and S are shared between
## a tool and the camera by default).
static func shared_with(id: String) -> Array[String]:
	var out: Array[String] = []
	var mine: int = keycode(id)
	for row: Array in ACTIONS:
		if row[0] != id and keycode(row[0] as String) == mine:
			out.append(row[1] as String)
	return out


## Fills the bindings from a ConfigFile; a missing, wrongly typed, reserved or unknown entry keeps the default.
static func read(config: ConfigFile) -> void:
	_loaded = true
	reset_all()
	for row: Array in PAD_ACTIONS:
		var code: Variant = config.get_value(PAD_SECTION, row[0] as String, -1)
		if code is int and is_pad_code(code as int):
			pad_bindings[row[0]] = code as int
	var zone: Variant = config.get_value(PAD_SECTION, "dead_zone", DEFAULT_DEAD_ZONE)
	if zone is int:
		pad_dead_zone = clampi(zone as int, 0, 90)
	for row: Array in ACTIONS:
		var id: String = row[0] as String
		var value: Variant = config.get_value(SECTION, id, "")
		if value is int and (value as int) > 0 and not ((value as int) in RESERVED):
			bindings[id] = value as int


static func write(config: ConfigFile) -> void:
	for row: Array in ACTIONS:
		config.set_value(SECTION, row[0] as String, bindings.get(row[0], row[2]))
	for row: Array in PAD_ACTIONS:
		config.set_value(PAD_SECTION, row[0] as String, pad_bindings.get(row[0], row[2]))
	config.set_value(PAD_SECTION, "dead_zone", pad_dead_zone)


static func save() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	write(config)
	config.save(SETTINGS_PATH)


# --- Gamepad (#628). View only: stick axes are floats and stay here, never in a command. ---

## A button index, or a trigger axis, is a usable code.
static func is_pad_code(code: int) -> bool:
	return (code >= 0 and code < JOY_BUTTON_SDL_MAX) or code == AXIS_BASE + JOY_AXIS_TRIGGER_LEFT or code == AXIS_BASE + JOY_AXIS_TRIGGER_RIGHT


static func pad_label_of(id: String) -> String:
	for row: Array in PAD_ACTIONS:
		if row[0] == id:
			return row[1] as String
	return id


static func default_pad(id: String) -> int:
	for row: Array in PAD_ACTIONS:
		if row[0] == id:
			return row[2] as int
	return PAD_NONE


static func pad_code(id: String) -> int:
	_ensure()
	return pad_bindings.get(id, default_pad(id)) as int


## The name a hint or the Settings window shows for a pad code (Xbox layout names).
static func pad_code_name(code: int) -> String:
	match code:
		JOY_BUTTON_A: return "A"
		JOY_BUTTON_B: return "B"
		JOY_BUTTON_X: return "X"
		JOY_BUTTON_Y: return "Y"
		JOY_BUTTON_BACK: return "Back"
		JOY_BUTTON_START: return "Start"
		JOY_BUTTON_LEFT_STICK: return "L3"
		JOY_BUTTON_RIGHT_STICK: return "R3"
		JOY_BUTTON_LEFT_SHOULDER: return "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB"
		JOY_BUTTON_DPAD_UP: return "D-pad up"
		JOY_BUTTON_DPAD_DOWN: return "D-pad down"
		JOY_BUTTON_DPAD_LEFT: return "D-pad left"
		JOY_BUTTON_DPAD_RIGHT: return "D-pad right"
		AXIS_BASE + JOY_AXIS_TRIGGER_LEFT: return "LT"
		AXIS_BASE + JOY_AXIS_TRIGGER_RIGHT: return "RT"
	return "Button %d" % code


static func pad_name(id: String) -> String:
	return pad_code_name(pad_code(id))


## The code a pad event stands for, or PAD_NONE: a button press, or a trigger pulled past half.
static func pad_code_of(event: InputEvent) -> int:
	var button := event as InputEventJoypadButton
	if button != null:
		return button.button_index if button.pressed and is_pad_code(button.button_index) else PAD_NONE
	var motion := event as InputEventJoypadMotion
	if motion != null and (motion.axis == JOY_AXIS_TRIGGER_LEFT or motion.axis == JOY_AXIS_TRIGGER_RIGHT) and motion.axis_value > 0.5:
		return AXIS_BASE + motion.axis
	return PAD_NONE


static func is_pad(event: InputEvent, id: String) -> bool:
	var code := pad_code_of(event)
	return code != PAD_NONE and code == pad_code(id)


## Binds a pad action to a code and saves. False, changing nothing, for an unknown action or code.
static func set_pad_binding(id: String, code: int) -> bool:
	_ensure()
	if default_pad(id) == PAD_NONE or not is_pad_code(code):
		return false
	pad_bindings[id] = code
	save()
	return true


static func set_dead_zone(percent: int) -> void:
	_ensure()
	pad_dead_zone = clampi(percent, 0, 90)
	save()


## The dead zone as a fraction of stick travel (a view-only float).
static func dead_zone() -> float:
	_ensure()
	return pad_dead_zone / 100.0
