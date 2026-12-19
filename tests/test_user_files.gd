extends RefCounted
## Test runs never touch the owner's user files (#708): UserFiles sends every settings, save and mods path of a
## scripted run into a private folder, and a save through the settings classes leaves the owner's settings.cfg as it was.

const REAL_SETTINGS := "user://settings.cfg"
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const TransportLook := preload("res://scripts/view/transport_look.gd")
const TransportGlass := preload("res://scripts/view/transport_glass.gd")
const DisplaySettings := preload("res://scripts/view/display_settings.gd")


static func run(check: Callable) -> void:
	check.call(UserFiles.isolated(), "user files: a scripted run is isolated")
	var paths: Array[String] = [
		ViewSettings.SETTINGS_PATH, KeyBindings.SETTINGS_PATH, NewGameSettings.SETTINGS_PATH,
		DisplaySettings.SETTINGS_PATH, TransportLook.SETTINGS_PATH, TransportGlass.SETTINGS_PATH,
		SaveFiles.MANUAL_PATH, SaveFiles.AUTOSAVE_PATH, SaveFiles.SLOT_PATH, SaveFiles.QUICK_PATH,
	]
	for path: String in paths:
		check.call(path.begins_with(UserFiles.TEST_ROOT + "/"), "user files: %s is in the private folder" % path)

	# A save through a settings class goes to the private file and leaves the owner's file byte for byte as it was.
	var real_existed := FileAccess.file_exists(REAL_SETTINGS)
	var real_before := FileAccess.get_sha256(REAL_SETTINGS)  # "" when the owner has no file
	var was := ViewSettings.auto_fill
	ViewSettings.set_auto_fill(not was)
	var saved := ConfigFile.new()
	var loaded := saved.load(ViewSettings.SETTINGS_PATH)
	ViewSettings.set_auto_fill(was)
	check.call(loaded == OK and saved.get_value(ViewSettings.SECTION, ViewSettings.KEY_AUTO_FILL, was) == (not was), "user files: the save landed in the private file")
	check.call(FileAccess.file_exists(REAL_SETTINGS) == real_existed, "user files: the owner's settings file was not created or removed")
	check.call(FileAccess.get_sha256(REAL_SETTINGS) == real_before, "user files: the owner's settings file is unchanged")

	# Without the isolation the same names are the normal paths (nothing is written through them here).
	UserFiles.force(false)
	check.call(UserFiles.path("settings.cfg") == REAL_SETTINGS, "user files: a normal launch uses user://")
	UserFiles.force(null)
	check.call(UserFiles.isolated(), "user files: the isolation comes back")
