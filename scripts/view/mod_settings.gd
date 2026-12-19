class_name ModSettings
extends RefCounted
## Which user mods are on (#627), saved in user://settings.cfg (section "mods", key "enabled") like the other settings,
## and the glue that makes them the active catalogue before a tower is built or loaded. View only: the sim never reads it.
## Changes apply to the next new game or load, never to a tower already running.
##
## Nothing here reads user://mods or user://settings.cfg until main.gd sets live, so tests and captures never touch the
## player's mods; a test sets root to its own folder and enabled to the names it wants.

const Loader := preload("res://scripts/mods/mod_loader.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")

static var SETTINGS_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "mods"
const KEY := "enabled"

static var live: bool = false  ## True in the running game (main.gd), false in tests and captures.
static var root: String = ""  ## Test override of the mods folder; "" means user://mods while live, else no mods at all.
static var enabled: Array[String] = []
static var _loaded: bool = false
static var active: Dictionary = {}  ## The last build result made active, for restore.


static func mods_root() -> String:
	if root != "":
		return root
	return Loader.ROOT if live else ""


## The names switched on, read once from the settings file.
static func enabled_names() -> Array[String]:
	if live and not _loaded:
		_loaded = true
		var config := ConfigFile.new()
		if config.load(SETTINGS_PATH) == OK:
			var saved: Variant = config.get_value(SECTION, KEY, [])
			enabled.clear()
			if saved is Array:
				for entry: Variant in saved:
					if typeof(entry) == TYPE_STRING:
						enabled.append(entry)
	return enabled


## Switches a mod on or off and saves the choice.
static func set_enabled(mod_name: String, on: bool) -> void:
	var names := enabled_names()
	if on and not names.has(mod_name):
		names.append(mod_name)
	elif not on:
		names.erase(mod_name)
	if live:
		var config := ConfigFile.new()
		config.load(SETTINGS_PATH)  # keep other sections; a missing file is fine
		config.set_value(SECTION, KEY, names)
		config.save(SETTINGS_PATH)


## The mods found, each with its enabled flag, whether it would load and its errors; applies nothing. Empty when there is
## no folder to read.
static func status() -> Array:
	return _build()["mods"]


static func _build() -> Dictionary:
	var folder := mods_root()
	if folder == "":
		return Loader.build([] as Array[Dictionary], enabled_names())
	return Loader.build(Loader.scan(folder), enabled_names())


## Makes the enabled mods the active catalogue. Call before a tower is built or loaded.
static func activate() -> Dictionary:
	active = _build()
	Loader.apply(active)
	return active


## Puts a result of activate back (an empty one means no mods), after a load that failed.
static func restore(result: Dictionary) -> void:
	active = result
	if result.is_empty():
		Loader.deactivate()
	else:
		Loader.apply(result)


## Why a save cannot be loaded on the mods now switched on, naming the mods it needs; "" when it fits. Builds the
## catalogue without activating it.
static func problem_for(data: Dictionary) -> String:
	var found := _build()
	var names: Array[String] = []
	names.assign(found["names"])
	return Catalogue.problem_against(data, names, int(found["fingerprint"]))
