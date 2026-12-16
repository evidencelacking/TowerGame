extends RefCounted
## Loads and validates the room catalogue from data/rooms.cfg (#625). Integers only: ConfigFile keeps 40000 as an int,
## where JSON would turn it into a float. One [kind] section per room; the section order is RoomCatalogue.IDS, and saves
## store indices into it, so order is part of the format. Loaded once into a static cache, lazily on first use, and never
## re-read during a run. A bad shipped file fails the tests (see validate), never a player.
##
## In the file, placement and the scope of a needs entry are names ("above_ground", "near"); load maps them to the
## RoomCatalogue PLACE_* and NEEDS_* integers. The two name tables below list them in value order, and a test checks
## the constants still agree.

const PATH := "res://data/rooms.cfg"

## Placement names, in PLACE_* value order (RoomCatalogue.PLACE_ANYWHERE is 0).
const PLACEMENTS: Array[String] = [
	"anywhere", "above_ground", "lobby_floors", "stacked", "between_floors", "shaft", "car", "escalator",
	"underground", "ramp", "chain", "bottom_b10", "top_floor",
]
## Needs scope names, in NEEDS_* value order.
const NEEDS_SCOPES: Array[String] = ["same_floor", "near", "tower"]

const REQUIRED: Array[String] = [
	"width", "height", "cost", "star", "removable", "placement", "limit", "limit_group", "limit_scope",
]
## Every key a row may have. The value is the type it must be: TYPE_INT, TYPE_BOOL, TYPE_STRING or TYPE_ARRAY.
const KEYS: Dictionary = {
	"width": TYPE_INT, "height": TYPE_INT, "cost": TYPE_INT, "per_unit": TYPE_BOOL, "star": TYPE_INT,
	"removable": TYPE_BOOL, "placement": TYPE_STRING, "limit": TYPE_INT, "limit_group": TYPE_STRING,
	"limit_scope": TYPE_STRING, "people": TYPE_INT, "rent": TYPE_ARRAY, "upkeep": TYPE_INT, "upkeep_summer": TYPE_INT,
	"staff": TYPE_INT, "capacity": TYPE_INT, "needs": TYPE_ARRAY, "suite": TYPE_BOOL, "needs_parking": TYPE_BOOL,
}
const LIMIT_SCOPES: Array[String] = ["tower", "shaft"]

static var _loaded: bool = false
static var _ids: Array[String] = []
static var _rows: Dictionary = {}


## The kind ids in file order.
static func ids() -> Array[String]:
	_ensure()
	return _ids


## All rows, by id, with placement and needs scopes already mapped to integers.
static func rows() -> Dictionary:
	_ensure()
	return _rows


static func _ensure() -> void:
	if _loaded:
		return
	var parsed := load_file(PATH)
	assert(parsed["errors"].is_empty(), "rooms.cfg: " + "; ".join(parsed["errors"]))
	_ids = parsed["ids"]
	_rows = parsed["rows"]
	_loaded = true


## Parse and validate a catalogue file. Returns {"ids": Array[String], "rows": Dictionary, "errors": Array[String]};
## an empty errors list means the data is good. Every message names the file, section and key.
static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ids": [], "rows": {}, "errors": ["%s: cannot load, no such file" % path]}
	return load_text(FileAccess.get_file_as_string(path), path)


## Parse the text of a catalogue file (for tests of broken copies).
static func load_text(text: String, label: String = "text") -> Dictionary:
	var cfg := ConfigFile.new()
	var err := cfg.parse(text)
	if err != OK:
		return {"ids": [], "rows": {}, "errors": ["%s: cannot parse (error %d)" % [label, err]]}
	var result := parse(cfg, label)
	# ConfigFile merges a repeated [section] silently, so look for repeats in the text itself.
	var seen: Array[String] = []
	for line: String in text.split("\n"):
		var trimmed := line.strip_edges()
		if trimmed.begins_with("[") and trimmed.ends_with("]"):
			if seen.has(trimmed):
				result["errors"].append("%s %s: duplicate section" % [label, trimmed])
			seen.append(trimmed)
	return result


## The sections of a parsed file as {"ids": Array[String], "rows": Dictionary}, rows still in file form (names, not the
## mapped integers). Mods (#627) merge into these before the whole catalogue is checked.
static func raw(cfg: ConfigFile) -> Dictionary:
	var ids: Array[String] = []
	var rows: Dictionary = {}
	for section: String in cfg.get_sections():
		ids.append(section)
		var row: Dictionary = {}
		for key: String in cfg.get_section_keys(section):
			row[key] = cfg.get_value(section, key)
		rows[section] = row
	return {"ids": ids, "rows": rows}


## Checks and maps raw rows (see raw): returns the same shape as parse. Also the entry point for a modded catalogue.
static func check_raw(ids: Array[String], rows: Dictionary, path: String) -> Dictionary:
	var errors: Array[String] = []
	for id: String in ids:
		_check_row(path, id, rows[id], ids, errors)
	var mapped: Dictionary = {}
	if errors.is_empty():
		for id: String in ids:
			mapped[id] = _mapped(rows[id])
	return {"ids": ids, "rows": mapped if errors.is_empty() else rows, "errors": errors}


static func parse(cfg: ConfigFile, path: String) -> Dictionary:
	var errors: Array[String] = []
	var found := raw(cfg)
	var ids: Array[String] = found["ids"]
	var rows: Dictionary = found["rows"]
	for id: String in ids:
		_check_row(path, id, rows[id], ids, errors)
	if errors.is_empty():
		for id: String in ids:
			rows[id] = _mapped(rows[id])
	return {"ids": ids, "rows": rows, "errors": errors}


static func _plain(value: Variant) -> bool:
	if value is Array:
		for item: Variant in value:
			if not _plain(item):
				return false
		return true
	return typeof(value) in [TYPE_INT, TYPE_BOOL, TYPE_STRING]


static func _check_row(path: String, id: String, row: Dictionary, ids: Array[String], errors: Array[String]) -> void:
	var where := "%s [%s]" % [path, id]
	for key: String in row:
		var value: Variant = row[key]
		if not _plain(value):
			errors.append("%s %s: must be an int, bool, String or an Array of those (got type %d)" % [where, key, typeof(value)])
			continue
		if not KEYS.has(key):
			errors.append("%s %s: unknown key" % [where, key])
		elif typeof(value) != int(KEYS[key]):
			errors.append("%s %s: wrong type (type %d, want %d)" % [where, key, typeof(value), int(KEYS[key])])
	for key: String in REQUIRED:
		if not row.has(key):
			errors.append("%s %s: missing required key" % [where, key])
	if not errors.is_empty() and _has_error_for(errors, where):
		return
	if int(row["width"]) <= 0:
		errors.append("%s width: must be positive" % where)
	if int(row["height"]) <= 0:
		errors.append("%s height: must be positive" % where)
	if int(row["star"]) < 1 or int(row["star"]) > 5:
		errors.append("%s star: must be 1 to 5" % where)
	if not PLACEMENTS.has(str(row["placement"])):
		errors.append("%s placement: unknown placement '%s'" % [where, row["placement"]])
	if not LIMIT_SCOPES.has(str(row["limit_scope"])):
		errors.append("%s limit_scope: unknown scope '%s'" % [where, row["limit_scope"]])
	if int(row["limit"]) < 0:
		errors.append("%s limit: must not be negative" % where)
	if row.has("needs"):
		for entry: Variant in row["needs"]:
			_check_need(where, entry, ids, errors)


static func _has_error_for(errors: Array[String], where: String) -> bool:
	for message: String in errors:
		if message.begins_with(where + " "):
			return true
	return false


static func _check_need(where: String, entry: Variant, ids: Array[String], errors: Array[String]) -> void:
	if not (entry is Array) or entry.size() != 3:
		errors.append("%s needs: each entry is [kind, scope, floors]" % where)
		return
	var kinds: Array = entry[0] if entry[0] is Array else [entry[0]]
	for kind: Variant in kinds:
		if typeof(kind) != TYPE_STRING or not ids.has(kind):
			errors.append("%s needs: unknown kind '%s'" % [where, kind])
	if typeof(entry[1]) != TYPE_STRING or not NEEDS_SCOPES.has(entry[1]):
		errors.append("%s needs: unknown scope '%s'" % [where, entry[1]])
	if typeof(entry[2]) != TYPE_INT or int(entry[2]) < 0:
		errors.append("%s needs: floors must be a whole number, 0 or more" % where)


## A row with its names mapped to the PLACE_* and NEEDS_* integers the code uses.
static func _mapped(row: Dictionary) -> Dictionary:
	var out: Dictionary = row.duplicate(true)
	out["placement"] = PLACEMENTS.find(str(row["placement"]))
	if row.has("needs"):
		var needs: Array = []
		for entry: Array in row["needs"]:
			needs.append([entry[0], NEEDS_SCOPES.find(str(entry[1])), entry[2]])
		out["needs"] = needs
	return out
