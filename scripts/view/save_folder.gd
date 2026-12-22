class_name SaveFolder
extends RefCounted
## The "Save folder" setting (#711): where saves and autosaves go. Empty means the default (user://), as before. Set it to
## a synced folder (e.g. <OneDrive>\SkyTower\Saves) and a tower started on one PC continues on another. The setting itself
## is kept per PC in user://settings.cfg (section "game", key "save_folder"). A folder that is missing and cannot be made,
## or cannot be written, falls back to the default and says so in `message`. View only: the sim never reads it.
## Do not play the same save on two PCs at once: the sync keeps whichever copy was written last.

static var SETTINGS_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "game"
const KEY := "save_folder"

static var folder: String = ""  ## What the player chose ("" for the default).
static var message: String = ""  ## Why the chosen folder is not in use, or "".
static var _loaded: bool = false
static var _active: String = ""  ## The folder in use after the checks ("" for the default).


## Reads the saved choice once.
static func load_settings() -> void:
	_loaded = true
	var config := ConfigFile.new()
	var chosen := ""
	if config.load(SETTINGS_PATH) == OK:
		chosen = str(config.get_value(SECTION, KEY, ""))
	_apply(chosen)


## Sets and saves the choice ("" returns to the default). Returns true when the folder is in use.
static func set_folder(path: String) -> bool:
	_loaded = true
	_apply(path.strip_edges())
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # keep other sections; a missing file is fine
	config.set_value(SECTION, KEY, folder)
	config.save(SETTINGS_PATH)
	return folder == "" or _active != ""


## The folder saves go to: "" for the default, else the checked folder.
static func active() -> String:
	if not _loaded:
		load_settings()
	return _active


## Maps a default save path (user://name.sav) to the file in use: the same path by default, else the file in the folder.
static func map(path: String) -> String:
	var dir := active()
	return path if dir == "" else dir.path_join(path.get_file())


static func is_set() -> bool:
	if not _loaded:
		load_settings()
	return folder != ""


## A short line for the settings window.
static func status() -> String:
	if not _loaded:
		load_settings()
	if message != "":
		return message
	if _active != "":
		return "Saving to %s" % _active
	return "Saving to the default folder (%s)" % ProjectSettings.globalize_path("user://")


static func _apply(chosen: String) -> void:
	folder = chosen
	_active = ""
	message = ""
	if chosen == "":
		return
	var problem := _problem(chosen)
	if problem == "":
		_active = chosen
	else:
		message = "%s Using the default folder instead." % problem


## "" when the folder exists (or can be made) and a file can be written in it.
static func _problem(path: String) -> String:
	if not path.is_absolute_path():
		return "The save folder %s is not a full path." % path
	if FileAccess.file_exists(path):
		return "The save folder %s is a file, not a folder." % path
	if not DirAccess.dir_exists_absolute(path):
		if DirAccess.make_dir_recursive_absolute(path) != OK:
			return "The save folder %s is missing and could not be created." % path
	var probe := path.path_join(".write_test_%d" % OS.get_process_id())
	var file := FileAccess.open(probe, FileAccess.WRITE)
	if file == null:
		return "The save folder %s cannot be written to." % path
	file.close()
	DirAccess.remove_absolute(probe)
	return ""


## Test hook: forget what was read, so the next call reads the settings file again.
static func reset() -> void:
	_loaded = false
	folder = ""
	message = ""
	_active = ""
