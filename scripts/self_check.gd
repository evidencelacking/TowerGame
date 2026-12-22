class_name SelfCheck
extends RefCounted
## Release smoke test (#625, #496): `SkyTower.exe --self-check=<out.txt> [--self-check-save=<save.sav>] [--self-check-days=N]` writes what the built
## game loaded to the file and quits. The release exe has no console, so the answer goes to a file. Used by hand on the
## unzipped release build; nothing in the game reads it otherwise.

const Clock := preload("res://scripts/sim/clock.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const CatalogueDataScript := preload("res://scripts/sim/catalogue_data.gd")


## The value of `--<name>=<value>` among the user args, or "" if absent.
static func arg(name: String) -> String:
	var prefix := "--%s=" % name
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


## The report lines: where the catalogue came from, how many kinds it holds, and (if asked) a save loaded and hashed.
static func report(save_path: String, days: int = 0) -> PackedStringArray:
	var lines := PackedStringArray()
	var parsed := CatalogueDataScript.load_file(CatalogueDataScript.PATH)
	lines.append("%s exists in the build: %s" % [CatalogueDataScript.PATH, FileAccess.file_exists(CatalogueDataScript.PATH)])
	lines.append("rooms.cfg parse: %d kinds, %d errors %s" % [parsed["ids"].size(), parsed["errors"].size(), parsed["errors"]])
	lines.append("RoomCatalogue: %d kinds, first %s, last %s" % [CatalogueScript.IDS.size(), CatalogueScript.IDS[0], CatalogueScript.IDS[-1]])
	lines.append("RoomCatalogue matches the file: %s" % (CatalogueScript.IDS == parsed["ids"]))
	if not save_path.is_empty():
		var data := SaveFiles.read(save_path)
		var tower := Tower.new()
		var ok := not data.is_empty() and tower.load_state(data)
		lines.append("save %s: loaded %s, tick %d, rooms %d, people %d, hash %d" % [save_path.get_file(), ok, tower.tick, tower.rooms.room_ids().size(), tower.people.count(), tower.state_hash()])
		if ok and days > 0:
			for _i in days * Clock.DAY_TICKS:
				tower.step()
			lines.append("after %d day(s): tick %d, day %d, people %d, hash %d" % [days, tower.tick, SaveFiles.day_number(tower), tower.people.count(), tower.state_hash()])
	return lines


## Runs when `--self-check=<out>` is given: writes the report to <out> and returns true (the caller quits).
static func run() -> bool:
	var out := arg("self-check")
	if out.is_empty():
		return false
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(report(arg("self-check-save"), int(arg("self-check-days")))) + "\n")
		file.close()
	return true
