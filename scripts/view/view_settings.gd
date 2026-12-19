extends RefCounted
## View settings kept in user://settings.cfg with the display settings, never in the tower or a save.

static var SETTINGS_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "view"
const KEY_AUTO_FILL := "auto_fill_floor"
const KEY_DETAILED := "graphics_detailed"
const KEY_RUSH_CARD := "rush_report_popup"
const KEY_STORY_MARKERS := "story_markers"
const KEY_DESK_POPUPS := "desk_popups"

## Auto-fill floor (#273): building on a level fills the floor gap between the new item and the
## nearest floor beside it. On by default.
static var auto_fill: bool = true

## Rush report popup (#582): the red rush-hour card pops up. The log entry is always written. On by default.
static var rush_card: bool = true

## Story markers (#632): a small glyph over the people in an open tenant story when zoomed in. On by default.
static var story_markers: bool = true

## Tower Desk pop-ups (#692): the Desk opens by itself when a star is reached or the funds will not last a quarter. On by default.
static var desk_popups: bool = true

## Graphics (#301): false = Classic, true = Detailed. Read through GraphicsStyle.current().
static var detailed_graphics: bool = false
static var _loaded: bool = false  ## Whether load_settings has run in this process.


## Reads the saved options; the toolbar calls it once when it starts.
static func load_settings() -> void:
	_loaded = true
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		auto_fill = bool(config.get_value(SECTION, KEY_AUTO_FILL, true))
		detailed_graphics = bool(config.get_value(SECTION, KEY_DETAILED, false))
		rush_card = bool(config.get_value(SECTION, KEY_RUSH_CARD, true))
		story_markers = bool(config.get_value(SECTION, KEY_STORY_MARKERS, true))
		desk_popups = bool(config.get_value(SECTION, KEY_DESK_POPUPS, true))



## Reads the saved options unless this process already has. A renderer calls this, not load_settings: another
## Godot process (a test run, the game) may rewrite the file at any time, and re-reading it for each new view
## would flip Classic/Detailed under views already drawn.
static func ensure_loaded() -> void:
	if not _loaded:
		load_settings()


static func set_auto_fill(value: bool) -> void:
	auto_fill = value
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # keep other sections; a missing file is fine
	config.set_value(SECTION, KEY_AUTO_FILL, value)
	config.save(SETTINGS_PATH)


static func set_detailed_graphics(value: bool) -> void:
	detailed_graphics = value
	UiSkin.apply(value)  # the toolbar and windows take the G Lit skin with the Detailed art (#307)
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(SECTION, KEY_DETAILED, value)
	config.save(SETTINGS_PATH)


static func set_rush_card(value: bool) -> void:
	rush_card = value
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(SECTION, KEY_RUSH_CARD, value)
	config.save(SETTINGS_PATH)


static func set_story_markers(value: bool) -> void:
	story_markers = value
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(SECTION, KEY_STORY_MARKERS, value)
	config.save(SETTINGS_PATH)


static func set_desk_popups(value: bool) -> void:
	desk_popups = value
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value(SECTION, KEY_DESK_POPUPS, value)
	config.save(SETTINGS_PATH)
