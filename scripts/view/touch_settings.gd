class_name TouchSettings
extends RefCounted
## The "Large touch targets" option (#630): off by default, saved in user://settings.cfg (section "accessibility", key
## "large_touch"). View only. While it is on, every button gets a taller minimum size so a finger can hit it; turning
## it off puts each button back as it was.

static var DEFAULT_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "accessibility"
const KEY := "large_touch"
const LARGE_HEIGHT := 48.0  ## Minimum button height in pixels while the option is on.
const META := &"touch_base_height"

static var path: String = DEFAULT_PATH  ## Tests point this at a scratch file, never the player's settings.
static var enabled: bool = false
static var _loaded: bool = false


static func load_settings() -> void:
	_loaded = true
	var config := ConfigFile.new()
	enabled = config.load(path) == OK and config.get_value(SECTION, KEY, false) == true


static func is_large() -> bool:
	if not _loaded:
		load_settings()
	return enabled


## Sets and saves the option.
static func set_large(value: bool) -> void:
	_loaded = true
	enabled = value
	var config := ConfigFile.new()
	config.load(path)  # keep other sections; a missing file is fine
	config.set_value(SECTION, KEY, value)
	config.save(path)


## Sizes one node's button for the option as it now stands. Other nodes are left alone.
static func apply(node: Node) -> void:
	var button := node as BaseButton
	if button == null:
		return
	if not button.has_meta(META):
		button.set_meta(META, button.custom_minimum_size.y)
	var base: float = button.get_meta(META)
	button.custom_minimum_size.y = maxf(base, LARGE_HEIGHT) if is_large() else base


## Sizes every button under a node.
static func apply_tree(node: Node) -> void:
	apply(node)
	for child: Node in node.get_children():
		apply_tree(child)
