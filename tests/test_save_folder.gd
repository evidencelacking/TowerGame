extends RefCounted
## The Save folder setting (#711): default, a custom folder, and a bad folder that falls back with a message.
## Settings go to the test run's private file and the folders are made under it; the owner's files are never touched.


const TowerSim := preload("res://scripts/sim/tower.gd")
const Bench := preload("res://tools/bench_tower.gd")


static func run(check: Callable) -> void:
	var base: String = ProjectSettings.globalize_path(UserFiles.path("save_folder_test"))
	DirAccess.make_dir_recursive_absolute(base)
	SaveFolder.reset()
	check.call(SaveFolder.active() == "" and not SaveFolder.is_set(), "save folder: default when nothing is set")
	check.call(SaveFiles.slot_path(1, false) == SaveFiles.SLOT_PATH % 1, "save folder: default slot path is the normal one")

	var custom := base.path_join("Saves")
	check.call(SaveFolder.set_folder(custom), "save folder: a new folder is accepted and created")
	check.call(SaveFolder.active() == custom and DirAccess.dir_exists_absolute(custom), "save folder: the custom folder is in use")
	check.call(SaveFiles.slot_path(2, false) == custom.path_join("slot_2.sav"), "save folder: slots go to the folder")
	check.call(SaveFiles.quick_path(false) == custom.path_join("quicksave.sav"), "save folder: the quick save goes to the folder")
	var saved_template := SaveFiles.autosave_template
	check.call(SaveFiles.autosave_path(1).begins_with(custom), "save folder: autosaves go to the folder")
	check.call(SaveFiles.entries(false)[0]["path"] == custom.path_join("slot_1.sav"), "save folder: the save list reads the folder")

	var tower := Bench.build(1, 6, 1)
	check.call(SaveFiles.write(tower, SaveFiles.slot_path(1, false)) and FileAccess.file_exists(custom.path_join("slot_1.sav")), "save folder: a save lands in the folder")
	var other := Bench.build(2, 6, 1)
	check.call(SaveFiles.load_into(other, SaveFiles.slot_path(1, false)) and other.state_hash() == tower.state_hash(), "save folder: the save loads back from the folder")

	# It is remembered: read again from the settings file.
	SaveFolder.reset()
	check.call(SaveFolder.active() == custom, "save folder: the choice is remembered")

	# A bad folder (a file, not a folder) falls back to the default and says why.
	var blocker := base.path_join("blocker")
	var file := FileAccess.open(blocker, FileAccess.WRITE)
	file.store_string("x")
	file.close()
	check.call(not SaveFolder.set_folder(blocker), "save folder: a bad folder is refused")
	check.call(SaveFolder.active() == "" and SaveFolder.message.contains("Using the default"), "save folder: the fallback says so")
	check.call(SaveFiles.slot_path(1, false) == SaveFiles.SLOT_PATH % 1, "save folder: a bad folder falls back to the default paths")

	check.call(not SaveFolder.set_folder("relative/folder") and SaveFolder.active() == "", "save folder: a relative path is refused")
	check.call(SaveFolder.set_folder("") and SaveFolder.active() == "" and SaveFolder.message == "", "save folder: cleared returns to default")

	SaveFiles.autosave_template = saved_template
	SaveFolder.reset()
	for name: String in ["slot_1.sav"]:
		DirAccess.remove_absolute(custom.path_join(name))
	DirAccess.remove_absolute(custom)
	DirAccess.remove_absolute(blocker)
	DirAccess.remove_absolute(base)
