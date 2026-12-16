extends SceneTree
## Writes the room catalogue out as ConfigFile text through RoomCatalogue's public API (#625). Run it
## with `godot --headless --path . --script res://tools/export_catalogue.gd -- <out path> [raw]`.
## Without "raw" placement and needs scopes are written as names (the data/rooms.cfg format); with "raw" they stay
## integers (the format of tests/fixtures/catalogue_golden.cfg, the snapshot the catalogue test compares against).
## One-off: it made the first files from the old in-code table, and regenerates a snapshot of what the game
## currently loads.

const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Data := preload("res://scripts/sim/catalogue_data.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var raw := args.has("raw")
	var cfg := ConfigFile.new()
	for id: String in Catalogue.IDS:
		var row: Dictionary = Catalogue.row(id).duplicate(true)
		if not raw:
			row["placement"] = Data.PLACEMENTS[int(row["placement"])]
			if row.has("needs"):
				for entry: Array in row["needs"]:
					entry[1] = Data.NEEDS_SCOPES[int(entry[1])]
		for key: String in row:
			cfg.set_value(id, key, row[key])
	var err := cfg.save(args[0])
	print("exported %d kinds to %s (error %d)" % [Catalogue.IDS.size(), args[0], err])
	quit(err)
