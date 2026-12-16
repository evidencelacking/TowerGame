extends RefCounted
## The room catalogue as data (#625): data/rooms.cfg loads equal to the golden snapshot, key by key and type by type,
## and a broken copy is refused with a message naming the section and key.

const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Data := preload("res://scripts/sim/catalogue_data.gd")
const GOLDEN := "res://tests/fixtures/catalogue_golden.cfg"


static func _good_text() -> String:
	return FileAccess.get_file_as_string(Data.PATH)


static func _refused(text: String, needle: String) -> bool:
	var errors: Array = Data.load_text(text)["errors"]
	for message: String in errors:
		if needle in message:
			return true
	return false


static func _first(text: String, from: String, to: String) -> String:
	var at := text.find(from)
	return text.substr(0, at) + to + text.substr(at + from.length())


static func run(check: Callable) -> void:
	var golden := ConfigFile.new()
	check.call(golden.load(GOLDEN) == OK, "catalogue data: the golden snapshot loads")
	var sections := golden.get_sections()
	check.call(Array(sections) == Array(Catalogue.IDS), "catalogue data: the kinds and their order equal the golden snapshot")
	for id: String in sections:
		var row := Catalogue.row(id)
		var keys := golden.get_section_keys(id)
		check.call(row.size() == keys.size(), "catalogue data: %s has the golden keys (%d, want %d)" % [id, row.size(), keys.size()])
		for key: String in keys:
			var want: Variant = golden.get_value(id, key)
			var got: Variant = row.get(key)
			check.call(typeof(got) == typeof(want) and got == want, "catalogue data: %s.%s equals the golden value (%s, want %s)" % [id, key, got, want])
	# The name tables agree with the constants the code uses.
	check.call(Data.PLACEMENTS.size() == Catalogue.PLACE_FLOOR_100 + 1 and Data.PLACEMENTS[Catalogue.PLACE_ABOVE_GROUND] == "above_ground" and Data.PLACEMENTS[Catalogue.PLACE_STACKED] == "stacked" and Data.PLACEMENTS[Catalogue.PLACE_FLOOR_100] == "floor_100", "catalogue data: placement names match the PLACE_ constants")
	check.call(Data.NEEDS_SCOPES[Catalogue.NEEDS_SAME_FLOOR] == "same_floor" and Data.NEEDS_SCOPES[Catalogue.NEEDS_NEAR] == "near" and Data.NEEDS_SCOPES[Catalogue.NEEDS_TOWER] == "tower", "catalogue data: needs scope names match the NEEDS_ constants")
	check.call(Data.load_file(Data.PATH)["errors"].is_empty(), "catalogue data: the shipped file validates")
	# Broken copies.
	var good := _good_text()
	check.call(_refused(good.replace("cost=5000\n", "cost=5000.0\n"), "[lobby] cost"), "catalogue data: a float is refused")
	check.call(_refused(good.replace("star=1\n", "star=1\nbogus=3\n"), "bogus: unknown key"), "catalogue data: an unknown key is refused")
	check.call(_refused(good.replace('placement="lobby_floors"', 'placement="sideways"'), "[lobby] placement"), "catalogue data: a bad placement is refused")
	check.call(_refused(_first(good, "width=1\n", ""), "[lobby] width: missing"), "catalogue data: a missing width is refused")
	check.call(_refused(_first(good, "width=1\n", "width=0\n"), "[lobby] width: must be positive"), "catalogue data: a zero width is refused")
	check.call(_refused(_first(good, "star=1\n", "star=6\n"), "[lobby] star: must be 1 to 5"), "catalogue data: star 6 is refused")
	check.call(_refused(good.replace('["emergency_room", "near", 6]', '["no_such_room", "near", 6]'), "unknown kind"), "catalogue data: a needs entry naming an unknown kind is refused")
	check.call(_refused(good.replace('["emergency_room", "near", 6]', '["emergency_room", "nearby", 6]'), "unknown scope"), "catalogue data: an unknown needs scope is refused")
	check.call(_refused(good + "\n[lobby]\nwidth=1\n", "duplicate section"), "catalogue data: a duplicate section is refused")
