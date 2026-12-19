class_name Toolbar
extends CanvasLayer
## The build toolbar: a bar of categories along the bottom, each opening a sub-menu of items.
## Items read the room catalogue (star, cost); nothing is hidden. A locked item is greyed with
## the star that unlocks it, and an item the sim cannot build yet is greyed with a tooltip saying
## so. Picking an item sets the PlacementGhost's tool, the same as its hotkey. View only.

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const SynergyLook := preload("res://scripts/view/synergy_look.gd")
const HeatLook := preload("res://scripts/view/heat_look.gd")
const DisruptionLook := preload("res://scripts/view/disruption_look.gd")
const HudScript := preload("res://scripts/view/hud.gd")
const TransportLook := preload("res://scripts/view/transport_look.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")

## Category -> item ids, in display order. Catalogue ids here cover CatalogueScript.IDS exactly
## once (a test checks); bulldoze and replace are player tools, not catalogue rows.
const CATEGORIES: Array = [
	["Structure", ["lobby", "floor", "stairs", "escalator", "sky_bridge"]],
	["Elevators", ["local_shaft", "local_car", "service_shaft", "service_car", "express_shaft", "express_car"]],
	["Rooms", ["office", "coworking", "studio", "condo", "penthouse", "apartment", "assisted", "hotel_single", "hotel_twin", "hotel_suite"]],
	["Dining", ["fast_food", "restaurant", "cafe", "pizza", "sushi", "deli", "fine_dining", "bar"]],
	["Shops", ["retail", "grocery"]],
	["Entertainment", ["movie_theatre", "party_hall", "bowling", "arcade", "ballroom", "conference_center", "nightclub", "casino"]],
	["Services", ["data_centre", "housekeeping", "security", "medical", "recycling", "cogen_plant", "parcel_room", "clinic", "emergency_room", "operating_room", "imaging", "patient_ward"]],
	["Community", ["gym", "daycare", "school", "pool"]],
	["Parking", ["parking_ramp", "parking_space", "parking_ev"]],
	["Outdoors", ["roof_deck", "garden", "pool_deck", "playground", "solar_roof"]],
	["Landmarks", ["metro", "cathedral", "observation_deck", "helipad"]],
	["Tools", [Ghost.BULLDOZE, Ghost.REPLACE]],
]
const NEW_DOT := "\u2022"  ## Shown after a category's name while something in it is newly unlocked and not yet seen (#683).
const TOOL_STAR: int = 1  ## Bulldoze and replace are always available.
const TOOL_NAMES: Dictionary = {Ghost.BULLDOZE: "Bulldoze", Ghost.REPLACE: "Replace"}
const SHAFT_TIP := "Drag up or down over built floors to place a shaft. Drag a shaft's top or bottom end to resize it. Click a floor of a shaft to switch its stop on or off."
const CAR_TIP := "Click a shaft to add a car, homed at the nearest stop."
const TOOL_TIPS: Dictionary = {
	"lobby": "Drag sideways to build the ground lobby. Before it exists, PageUp or PageDown picks 1 to 3 floors tall.",
	"sky_bridge": "Sky Bridge: click a sky-lobby floor (15, 30, ...) where both buildings have a sky lobby. Spans the whole gap, $10,000 a unit, $10,000 a quarter to run, from 4 stars, three a lot. People walk across as on a lobby floor; a trip may still change cars only once, so ride to the sky lobby, cross, ride on.",
	Ghost.BULLDOZE: "Remove a room (B). Stairs, escalators and shafts go first; click again for the room behind. Permanent rooms cannot be removed.",
	Ghost.REPLACE: "Replace the room under the cursor with the last room tool you chose (R).",
	"local_shaft": SHAFT_TIP + " Hotkey E.",
	"service_shaft": SHAFT_TIP,
	"express_shaft": SHAFT_TIP + " Express shafts stop only at lobbies and basements, any height.",
	"local_car": CAR_TIP + " Hotkey A.",
	"medical": "Medical Center: a required service. The tower needs one per 20 offices, and it is needed for 4 stars. Cannot be removed.",
	"ballroom": "Ballroom: booked automatically on weekend evenings for 60 guests, half from your hotels and half from outside. Needs a restaurant or fine dining room. Outside guests do not add to the population.",
	"movie_theatre": "Movie Theatre: two floors, permanent. Pick a film on its window (each has a one-time licence): three shows a day, 128 seats, more at the weekend, and films fade after their run. About 60% of the audience comes from outside (not population). Shops within 5 floors get +20% customers in the hour after a show.",
	"party_hall": "Party Hall: one afternoon party every day, 14:00 to 18:00, with up to 20 hotel guests and 10 from outside. Needs a hotel room. Outside guests do not add to the population.",
	"bowling": "Bowling Alley: 24 wide, from 3 stars. Opens after the offices close (18:30 to 22:00) with a few visitors on a weekday and many at the weekend. Each bowler pays $180 at the door; the three staff cost $3,000 a day. A little loud for neighbours.",
	"arcade": "Arcade: 12 wide, from 2 stars. Open in the afternoon and evening, busier at the weekend. Each player pays $60 at the door; the one attendant costs $1,000 a day. A little loud for neighbours.",
	"conference_center": "Conference Center: booked automatically on weekdays 09:00 to 17:00 for 40 delegates from outside. Needs a hotel room. Lifts office rents tower-wide.",
	"assisted": "Assisted Living: a rented home for four seniors, steady low rent. Needs a clinic or medical center within 5 floors, or residents lose 15 mood. Noise bothers them twice as much.",
	"emergency_room": "Emergency Room: the start of the hospital, an optional chain that earns from patients (tower people who are very unhappy, and outsiders through the lobby and helipad). Counts as a medical center and as care for assisted living. Never needed for a star.",
	"operating_room": "Operating Room: surgery for a quarter of the patients. Needs an Emergency Room within 6 floors, or it serves nobody.",
	"imaging": "Imaging Suite: scans for half the patients. Needs an Emergency Room within 6 floors, or it serves nobody.",
	"patient_ward": "Patient Ward: beds for patients after surgery. Needs an Operating Room within 6 floors, or it serves nobody.",
	"clinic": "Wellness Clinic: lifts the mood of unhappy people. An optional amenity, not the required Medical Center.",
	"roof_deck": "Roof Deck: 16 wide, from 2 stars, $120,000. Needs open sky: the top roof or a setback with nothing built over it. Lifts office mood (+3) and restaurant takings (+6%) within 4 floors, and condo mood (+2). Closed in rain and in winter (Q4); a room built over it closes it for good.",
	"garden": "Terrace Garden: 16 wide, from 3 stars, $150,000. Needs open sky. Lifts office mood (+2) and condo mood (+3) and sale price (+8%) within 5 floors, and every restaurant's takings tower-wide (+8%). Closed in rain and in winter (Q4).",
	"pool_deck": "Pool Deck: 20 wide, from 3 stars, $300,000. Needs open sky. Lifts hotel guest mood (+4) within 8 floors and restaurant takings (+4%). Closed in rain and in the cold quarters (Q1 and Q4).",
	"parcel_room": "Parcel Room: 8 wide, from 2 stars, $40,000, on the lobby floor or a sky lobby. Once the tower has over 100 office and condo people, a courier comes at midday on weekdays for every 20 of them. Without a parcel room each courier rides the elevators up to a tenant and back, loading the cars at lunch. One room takes the parcels of 300 people with no extra rides and lifts their mood (+2); beyond that the rest still ride.",
	"solar_roof": "Solar Roof: 16 wide, from 2 stars, $32,000 ($2,000 a unit of width). Needs open sky, so it shares roof space with the roof deck, garden and pool deck. Saves $120 a unit each quarter on running costs: half in winter (Q4), less the share of the quarter that was rainy, and never more than half your total running costs. A room built over it ends the saving.",
	"cogen_plant": "Co-generation Plant: one, on a basement floor with no metro or recycling, 200 wide, from 3 stars, $1,500,000, $40,000 a quarter. Saves 25% of your other running costs each quarter, up to $120,000. Rumbles: hotels and condos up to 3 floors above are disturbed, less so from a deeper floor.",
	"playground": "Playground: 12 wide, from 2 stars, $90,000. Needs open sky. Lifts condo mood (+4) and sale price (+10%) within 6 floors, a draw for families. Closed in rain and in winter (Q4).",
	"data_centre": "Data Centre: 24 wide, from 3 stars, $400,000, two staff, no residents. Can go underground. Pays a $70,000 contract each quarter, but only half without a service elevator within 3 floors. Costs $20,000 a quarter to run, $8,000 more in summer for cooling. Hums loudly for hotel rooms and condos on the next floor, and lifts office rent and co-working sales by 1% tower-wide each, up to 3%.",
	"parking_ev": "EV Charging Bay: a parking space with a charger, from 3 stars, $30,000, costs $1,000 a quarter. Must touch the ramp or a working space. Earns $10 a day for each resident or suite guest car it charges, and every 10 bays lift condo sale prices by 2%, up to 4%.",
	"helipad": "Helicopter Pad: one, on the roof or a setback roof with open sky. A reachable pad cuts the fire rescue to $300,000 and half the wait, lets a VIP fly in without a parking space, and earns $5,000 a day (costs $2,000 a day). It is loud for hotels and condos up to 3 floors below and beside it.",
	"service_car": CAR_TIP,
	"express_car": CAR_TIP + " Holds 36.",
}
## Item id -> the KeyBindings action that selects it; the label shows the key now bound (#248).
const HOTKEYS: Dictionary = {"lobby": "tool_lobby", "floor": "tool_floor", "stairs": "tool_stairs", "escalator": "tool_escalator",
	"office": "tool_office", "condo": "tool_condo", "local_shaft": "tool_shaft", "local_car": "tool_car",
	Ghost.BULLDOZE: "tool_bulldoze", Ghost.REPLACE: "tool_replace"}

var _categories: Array = CATEGORIES.duplicate()  ## CATEGORIES, plus the Mods category once mods add kinds (#627).
var _row_box: Control = null
var ghost: PlacementGhost = null
var _bar: PanelContainer
var _submenu: PanelContainer
var _category_buttons: Array[Button] = []
var _category_lists: Array[VBoxContainer] = []  ## One item list per category; only the open one shows.
var _item_buttons: Dictionary = {}  ## item id -> Button
var _open_category: int = -1
var pad_slot: int = -1  ## The open menu's item the gamepad has highlighted (#628); -1 for none.
var _view_button: Button  ## "View" (#683): opens the small menu of the overlay, disruptions, map and bulk rent.
var _view_menu: PanelContainer
var _bulk: Button
var _disruptions: CheckButton  ## "Disruptions (I)" (#487): who suffers and why, a view option never saved.
var _heat: Button  ## "Overlay: Off (H)" (#376): cycles the income and mood heat maps, a view option never saved.
var _map: CheckButton  ## "Map (P)" (#489): the overview map, a view option never saved.
var _heat_legend: Control  ## The legend of the heat map, shown while one is on.
var _look_strip: PanelContainer  ## "Auto" and each look's name for the picked room tool (#525); shown while that tool has looks.
var _look_row: HBoxContainer
var _look_buttons: Array[Button] = []  ## Index 0 is Auto, then one per look of the tool's kind.
var _strip_kind: String = ""  ## The kind the strip's buttons were built for.
var _shown_look: int = -2
var _shown_stars: int = -1
var _shown_tool: String = "?"
var _new_items: Array[String] = []  ## Items a promotion just opened; marked until picked (#167).
var _unseen: Array[String] = []  ## Items a promotion just opened whose menu has not been opened since: they show the category's dot (#683).


## Called by the Settings window when it closes: show the keys now bound.
func refresh_key_labels() -> void:
	_disruptions.text = "Disruptions (%s)" % KeyBindings.key_name("disruptions")
	_sync_heat()
	_map.text = "Map (%s)" % KeyBindings.key_name("overview_map")
	_bulk.text = "Bulk rent (%s)" % KeyBindings.key_name("bulk_rent")
	_shown_tool = "?"  # forces _refresh() on the next frame, which rewrites the item labels



## Builds the button and item list of category c (an index into _categories).
func _add_category(c: int) -> void:
	var button := Button.new()
	button.text = _categories[c][0]
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_category_pressed.bind(c))
	_row_box.add_child(button)
	_category_buttons.append(button)
	var list := VBoxContainer.new()
	list.visible = false
	_submenu.add_child(list)
	_category_lists.append(list)
	for id: String in _categories[c][1]:
		var item := Button.new()
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.focus_mode = Control.FOCUS_NONE
		item.pressed.connect(select.bind(id))
		list.add_child(item)
		_item_buttons[id] = item


## Adds a Mods category holding the kinds user mods added (#627). main.gd calls it after the mods are active, which is
## after this node's _ready; it does nothing when no mod added a kind or the category exists.
func add_mod_category() -> void:
	var kinds: Array[String] = CatalogueScript.mod_kinds()
	if kinds.is_empty() or _row_box == null or _categories.size() > CATEGORIES.size():
		return
	_categories.append(["Mods", kinds.duplicate()])
	_add_category(_categories.size() - 1)
	_shown_tool = "?"  # forces _refresh() on the next frame, which labels the new items


func _ready() -> void:
	layer = 6  # above the room and elevator windows (5): a taller, wrapped bar lifts its menus into their way (#653)
	add_to_group("key_labels")
	_bar = PanelContainer.new()
	_bar.name = "Bar"
	_bar.anchor_left = 0.0
	_bar.anchor_right = 1.0
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bar)
	_bar.resized.connect(_on_bar_resized)  # a wrapped second row moves the bar's top edge (#653)
	var row := HFlowContainer.new()  # wraps to a second row when the buttons outgrow the width (#653)
	row.name = "Row"
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 2)
	_bar.add_child(row)
	_submenu = PanelContainer.new()
	_submenu.name = "SubMenu"
	_submenu.visible = false
	add_child(_submenu)
	_look_strip = PanelContainer.new()
	_look_strip.name = "LookStrip"
	_look_strip.visible = false
	add_child(_look_strip)
	_look_row = HBoxContainer.new()
	_look_row.add_theme_constant_override("separation", 4)
	_look_strip.add_child(_look_row)
	_row_box = row
	for c in _categories.size():
		_add_category(c)
	TransportLook.load_setting()
	ViewSettings.load_settings()
	ColourVision.load_setting()
	# The view menu (#683): the overlay, the disruptions view, the map and bulk rent. Everything else that used to sit on this
	# bar (sound, graphics, auto-fill, see-through, synergies, the rush popup) is in the Settings window.
	_view_button = Button.new()
	_view_button.name = "ViewButton"
	_view_button.text = "View"
	_view_button.toggle_mode = true
	_view_button.tooltip_text = "Overlay (heat maps), disruptions, the overview map and bulk rent."
	_view_button.focus_mode = Control.FOCUS_NONE
	_view_button.toggled.connect(set_view_menu_open)
	row.add_child(_view_button)
	_view_menu = PanelContainer.new()
	_view_menu.name = "ViewMenu"
	_view_menu.visible = false
	add_child(_view_menu)
	var view_list := VBoxContainer.new()
	_view_menu.add_child(view_list)
	_heat = Button.new()
	_heat.name = "HeatOverlay"
	_heat.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_heat.tooltip_text = "Cycle the heat maps: daily income, mood, lift traffic, rent level, grade, then hotel rooms. A legend shows the colours. View only."
	_heat.focus_mode = Control.FOCUS_NONE
	_heat.pressed.connect(cycle_heat)
	view_list.add_child(_heat)
	_heat_legend = HeatLook.make_legend()
	var dock: Dock = get_tree().get_first_node_in_group("dock") as Dock if is_inside_tree() else null
	if dock != null:
		dock.adopt(_heat_legend, Dock.SLOT_LEGEND)  # shown in the dock while an overlay is on
	else:
		row.add_child(_heat_legend)
	_disruptions = CheckButton.new()
	_disruptions.name = "Disruptions"
	_disruptions.text = "Disruptions (%s)" % KeyBindings.key_name("disruptions")
	_disruptions.tooltip_text = "Tint each room red by how much it suffers from noise, harmful neighbours, distance and rent; rooms causing harm are outlined, hover a room to see why. View only."
	_disruptions.focus_mode = Control.FOCUS_NONE
	_disruptions.button_pressed = DisruptionLook.on
	_disruptions.toggled.connect(func(value: bool) -> void: DisruptionLook.on = value)
	view_list.add_child(_disruptions)
	_map = CheckButton.new()
	_map.name = "OverviewMap"
	_map.text = "Map (%s)" % KeyBindings.key_name("overview_map")
	_map.tooltip_text = "The whole tower small in the dock: filters, alert pins and the camera view. Click or drag on it to move the camera. View only."
	_map.focus_mode = Control.FOCUS_NONE
	_map.button_pressed = OverviewMap.open
	_map.toggled.connect(func(value: bool) -> void: OverviewMap.open = value)
	view_list.add_child(_map)
	_sync_heat()
	_bulk = Button.new()
	_bulk.name = "BulkRent"
	_bulk.text = "Bulk rent (%s)" % KeyBindings.key_name("bulk_rent")
	_bulk.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bulk.tooltip_text = "Set the rent of many rooms at once: drag over rooms, or pick a floor, a room type or the whole tower."
	_bulk.focus_mode = Control.FOCUS_NONE
	_bulk.pressed.connect(func() -> void: get_tree().call_group("bulk_rent", "toggle"))
	view_list.add_child(_bulk)
	var desk := Button.new()
	desk.name = "DeskButton"
	desk.text = "Desk (%s)" % KeyBindings.key_name("desk")
	desk.tooltip_text = "The Tower Desk: what to do next, your milestones and ways to grow."
	desk.focus_mode = Control.FOCUS_NONE
	desk.pressed.connect(func() -> void: get_tree().call_group("tower_desk", "toggle"))
	row.add_child(desk)
	var settings := Button.new()
	settings.name = "SettingsButton"
	settings.text = "Settings (F10)"
	settings.tooltip_text = "Sound, graphics, display, keys and other options."
	settings.focus_mode = Control.FOCUS_NONE
	settings.pressed.connect(func() -> void: get_tree().call_group("settings_window", "toggle"))
	row.add_child(settings)
	_refresh()


## Steps the heat map Off, Income, Mood, Traffic, Rent, Grade, Hotel, Off (button and H key).
func cycle_heat() -> void:
	HeatLook.cycle()
	_sync_heat()


func _sync_heat() -> void:
	_heat.text = "Overlay: %s (%s)" % [HeatLook.NAMES[HeatLook.mode], KeyBindings.key_name("heat")]
	HeatLook.refresh_legend(_heat_legend, HeatLook.mode)


## Opens or closes the View menu above its button (#683).
func set_view_menu_open(on: bool) -> void:
	if _view_button.button_pressed != on:
		_view_button.set_pressed_no_signal(on)
	if on:
		_open_category = -1
		pad_slot = -1
		_refresh()
	_view_menu.visible = on
	_place_view_menu.call_deferred()


func is_view_menu_open() -> bool:
	return _view_menu.visible


## The gamepad navigates the View menu as a window while it is open (#629); B closes it.
func pad_panel() -> Control:
	return _view_menu if _view_menu != null and _view_menu.visible else null


func pad_back() -> bool:
	set_view_menu_open(false)
	return true


## Sits the View menu just above its button.
func _place_view_menu() -> void:
	if not _view_menu.visible:
		return
	_view_menu.reset_size()
	_view_menu.position = Vector2(_view_button.global_position.x, _bar.global_position.y - _view_menu.size.y)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and KeyBindings.is_key(key, "see_through") and not key.ctrl_pressed and not key.alt_pressed:
		TransportLook.set_see_through(not TransportLook.see_through)  # the Settings window's switch follows when it opens
		get_viewport().set_input_as_handled()
	elif key != null and key.pressed and not key.echo and KeyBindings.is_key(key, "synergies") and not key.ctrl_pressed and not key.alt_pressed:
		SynergyLook.on = not SynergyLook.on
		get_viewport().set_input_as_handled()
	elif key != null and key.pressed and not key.echo and KeyBindings.is_key(key, "disruptions") and not key.ctrl_pressed and not key.alt_pressed:
		_disruptions.button_pressed = not _disruptions.button_pressed
		get_viewport().set_input_as_handled()
	elif key != null and key.pressed and not key.echo and KeyBindings.is_key(key, "overview_map") and not key.ctrl_pressed and not key.alt_pressed:
		_map.button_pressed = not _map.button_pressed
		get_viewport().set_input_as_handled()
	elif key != null and key.pressed and not key.echo and KeyBindings.is_key(key, "heat") and not key.ctrl_pressed and not key.alt_pressed:
		cycle_heat()
		get_viewport().set_input_as_handled()


func bind(value: PlacementGhost) -> void:
	ghost = value
	_refresh()


func _process(_delta: float) -> void:
	if ghost != null and (ghost.stars != _shown_stars or ghost.tool != _shown_tool):
		_refresh()
	elif ghost != null and _strip_kind != "" and ghost.look_for(_strip_kind) != _shown_look:
		_refresh_look_strip()  # a look picked in a room window changes the strip too


## Star that unlocks an item. Player tools are always open.
static func star_of(id: String) -> int:
	return CatalogueScript.star(id) if CatalogueScript.has(id) else TOOL_STAR


static func display_name(id: String) -> String:
	return TOOL_NAMES.get(id, CatalogueScript.display_name(id))


## What the toolbar shows for an item at a star rating: {enabled, locked, text, tooltip}.
## Locked (star too low) wins over not-yet-buildable, so the player sees what unlocks it.
static func item_state(id: String, star_rating: int) -> Dictionary:
	var star := star_of(id)
	var text := display_name(id)
	if CatalogueScript.has(id):
		text += "  " + HudScript.format_money(CatalogueScript.cost(id))
	if HOTKEYS.has(id):
		text += "  [%s]" % KeyBindings.key_name(HOTKEYS[id] as String)
	var out := {"enabled": false, "locked": star > star_rating, "text": text, "tooltip": ""}
	if out["locked"]:
		out["text"] = "%s  (Star %d)" % [display_name(id), star]
		out["tooltip"] = "Unlocks at star %d" % star
	elif not Ghost.is_buildable(id):
		out["tooltip"] = "Not buildable yet: the simulation does not support it."
	else:
		out["enabled"] = true
		out["tooltip"] = TOOL_TIPS.get(id, "")
	return out


## Marks items as new after a promotion (#167). A mark goes when the item is picked.
func mark_new(ids: Array) -> void:
	for id: String in ids:
		if not _new_items.has(id):
			_new_items.append(id)
		if not _unseen.has(id):
			_unseen.append(id)
	_refresh()


func is_new(id: String) -> bool:
	return _new_items.has(id)


## Picks an item (the same as pressing its hotkey). Returns false, changing nothing, when it
## is locked or not buildable. Picking the active item again turns the tool off.
func select(id: String) -> bool:
	if ghost == null or not item_state(id, ghost.stars)["enabled"]:
		_refresh()
		return false
	_new_items.erase(id)
	ghost.set_tool("" if ghost.tool == id else id)
	_refresh()
	return true


## Opens a category's sub-menu (or closes it if it is already open).
func toggle_category(index: int) -> void:
	_on_category_pressed(index)


## The open category's index, or -1 with the menu closed.
func open_category() -> int:
	return _open_category


## Keyboard (#613): opens the menu on the next (step 1) or previous (step -1) category, wrapping. From
## closed it starts at the active tool's category, or the first (last going back).
func cycle_category(step: int) -> void:
	var count := _categories.size()
	if _open_category < 0:
		var current := -1
		for c in count:
			if ghost != null and (_categories[c][1] as Array).has(ghost.tool):
				current = c
		_open_category = current if current >= 0 else (0 if step > 0 else count - 1)
	else:
		_open_category = (_open_category + step + count) % count
	_refresh()


func close_menu() -> void:
	_open_category = -1
	pad_slot = -1
	_refresh()


## Items in the open category, 0 with the menu closed.
func open_item_count() -> int:
	return 0 if _open_category < 0 else (CATEGORIES[_open_category][1] as Array).size()


## Gamepad (#628): marks the item the pad would pick (-1 for none) and redraws the labels.
func set_pad_slot(slot: int) -> void:
	pad_slot = slot
	_refresh()


## Keyboard (#613): picks the nth item (from 0) of the open category and closes the menu. Picking the tool
## already in hand keeps it. False, with the menu left open, when there is no such item or it cannot be picked.
func pick_in_open(index: int) -> bool:
	if ghost == null or _open_category < 0:
		return false
	var items: Array = _categories[_open_category][1]
	if index < 0 or index >= items.size():
		return false
	var id: String = items[index]
	if ghost.tool != id and not select(id):
		return false
	close_menu()
	return true


func _on_category_pressed(index: int) -> void:
	if _view_menu != null and _view_menu.visible:
		set_view_menu_open(false)
	_open_category = -1 if _open_category == index else index
	_refresh()


func _refresh() -> void:
	if _bar == null:
		return
	var star_rating: int = ghost.stars if ghost != null else TowerSim.START_STARS
	_shown_stars = star_rating
	if _open_category >= 0 and _view_menu != null and _view_menu.visible:  # one menu open at a time
		_view_menu.visible = false
		_view_button.set_pressed_no_signal(false)
	_shown_tool = ghost.tool if ghost != null else ""
	for c in _categories.size():
		_category_buttons[c].set_pressed_no_signal(c == _open_category)
		var has_new := false
		for id: String in _categories[c][1]:
			if c == _open_category:
				_unseen.erase(id)  # opening a menu is seeing it: its dot goes
			has_new = has_new or _unseen.has(id)
		_category_buttons[c].text = _categories[c][0] + (" " + NEW_DOT if has_new else "")
		_category_buttons[c].tooltip_text = "Something here is newly unlocked." if has_new else ""
		_category_lists[c].visible = c == _open_category
		for id: String in _categories[c][1]:
			var item: Button = _item_buttons[id]
			var state := item_state(id, star_rating)
			var slot: int = (_categories[c][1] as Array).find(id)
			var number := ("%s  " % KeyBindings.key_name("build_pick_%d" % (slot + 1)) if c == _open_category and slot < KeyBindings.PICK_COUNT else "")
			item.text = ("> " if c == _open_category and slot == pad_slot else "") + number + state["text"] + ("  NEW" if _new_items.has(id) else "")
			item.disabled = not state["enabled"]
			item.tooltip_text = state["tooltip"]
			item.toggle_mode = true
			item.set_pressed_no_signal(id == _shown_tool)
	_submenu.visible = _open_category >= 0
	_refresh_look_strip()
	_place_submenu.call_deferred()


## True when picking a tool offers a choice of looks (office, restaurant, fast food, shops).
static func has_looks(tool_id: String) -> bool:
	return CatalogueScript.has(tool_id) and RoomLooks.count(tool_id) > 1


## The strip's labels for a kind: Auto, then each look's name.
static func look_labels(kind: String) -> Array[String]:
	var out: Array[String] = ["Auto"]
	for look in RoomLooks.count(kind):
		out.append(RoomLooks.name_of(kind, look))
	return out


## Picks the look the next room of the active tool takes: -1 for Auto, else a look index. Returns false when the
## active tool has no looks or the index is out of range.
func pick_look(look: int) -> bool:
	if ghost == null or not has_looks(ghost.tool) or look < -1 or look >= RoomLooks.count(ghost.tool):
		return false
	ghost.set_look_for(ghost.tool, look)
	_refresh_look_strip()
	return true


## Builds (when the kind changed), shows and marks the look strip for the active tool; hides it for any other.
func _refresh_look_strip() -> void:
	if _look_strip == null:
		return
	var kind: String = ghost.tool if ghost != null and has_looks(ghost.tool) else ""
	if kind != _strip_kind:
		for button in _look_buttons:
			_look_row.remove_child(button)
			button.queue_free()
		_look_buttons.clear()
		_strip_kind = kind
		if kind != "":
			var labels := look_labels(kind)
			for i in labels.size():
				var button := Button.new()
				button.name = "Look_Auto" if i == 0 else "Look_%d" % (i - 1)
				button.text = labels[i]
				button.toggle_mode = true
				button.focus_mode = Control.FOCUS_NONE
				button.tooltip_text = "The next %s you place picks its look itself." % display_name(kind) if i == 0 else "The next %s you place takes the %s look." % [display_name(kind), labels[i]]
				button.pressed.connect(pick_look.bind(i - 1))
				_look_row.add_child(button)
				_look_buttons.append(button)
	_look_strip.visible = kind != ""
	_shown_look = ghost.look_for(kind) if kind != "" else -2
	for i in _look_buttons.size():
		_look_buttons[i].set_pressed_no_signal(i - 1 == _shown_look)
	_place_look_strip.call_deferred()


## The bar grew or shrank (a row wrapped): the menus that sit on its top edge follow.
func _on_bar_resized() -> void:
	_place_submenu.call_deferred()
	_place_look_strip.call_deferred()
	_place_view_menu.call_deferred()


## Sits the strip just above the bar, and above the sub-menu when the two would overlap.
func _place_look_strip() -> void:
	if not _look_strip.visible:
		return
	_look_strip.reset_size()
	var y := _bar.global_position.y - _look_strip.size.y
	if _submenu.visible and _submenu.position.x < _look_strip.size.x + 8.0:
		y = _submenu.position.y - _look_strip.size.y
	_look_strip.position = Vector2(8.0, y)


## Sits the sub-menu just above its category button (after the layout has settled).
func _place_submenu() -> void:
	if _open_category < 0:
		return
	_submenu.reset_size()
	var button := _category_buttons[_open_category]
	_submenu.position = Vector2(button.global_position.x, _bar.global_position.y - _submenu.size.y)
