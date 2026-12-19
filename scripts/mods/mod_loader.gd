extends RefCounted
## User mods (#627): reads mods from a folder (user://mods in the game), validates them and makes their catalogue the
## active one. Format and rules: docs/modding.md.
##
## A mod is a folder holding mod.cfg (name, version, author) and optionally rooms.cfg and recipes.cfg in the shipped
## format. A mod may override fields of built-in kinds, or add a kind with behaves_like="<built-in kind>": it takes that
## kind's sim behaviour (every rule keyed on a kind name reads Rooms.kind_of, which answers the base kind) and its own
## numbers, name and recipe. New kinds are appended after the built-ins in mod-name order, so built-in indices never move.
##
## A mod with any error is not loaded; the errors are listed per mod. Everything here runs before a tower is built or
## loaded, never during a run, so the same mods and seed give the same state hash. activate returns an integer
## fingerprint (a hash of the canonical loaded rows and recipes) that the save records and that a load must match
## (RoomCatalogue.save_problem).

const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Data := preload("res://scripts/sim/catalogue_data.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const VC := preload("res://scripts/view/view_consts.gd")

static var ROOT: String = UserFiles.path("mods")
const COST_MAX := 100000000
const WIDTH_MAX := 64
const NAME_MAX := 32
const DISPLAY_NAME_MAX := 40
const MAX_FILE_CHARS := 2000000  ## A mod file longer than this is refused rather than parsed.
## Keys a mod may not change on an existing kind: they decide how the sim places and counts the room, which the kind's
## code relies on. A new kind inherits them from its behaves_like kind.
const LOCKED_KEYS: Array[String] = ["placement", "limit_scope"]


## The mods found in root, sorted by folder name: {"folder", "name", "version", "author", "rooms", "recipes", "errors"}.
## rooms and recipes are the file texts ("" when absent). errors lists every problem reading the mod's own files.
static func scan(root: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var dir := DirAccess.open(root)
	if dir == null:
		return found
	var folders: Array[String] = []
	for folder: String in dir.get_directories():
		folders.append(folder)
	folders.sort()
	for folder: String in folders:
		found.append(_read_mod(root.path_join(folder), folder))
	return found


static func _read_mod(path: String, folder: String) -> Dictionary:
	var errors: Array = []
	var mod := {"folder": folder, "name": folder, "version": "", "author": "", "rooms": "", "recipes": "", "errors": errors}
	var cfg_path := path.path_join("mod.cfg")
	if not FileAccess.file_exists(cfg_path):
		errors.append("%s: mod.cfg is missing" % folder)
		return mod
	var cfg := ConfigFile.new()
	if cfg.parse(FileAccess.get_file_as_string(cfg_path)) != OK:
		errors.append("%s/mod.cfg: cannot parse" % folder)
		return mod
	for key: String in ["name", "version", "author"]:
		var value: Variant = cfg.get_value("mod", key, "")
		if typeof(value) != TYPE_STRING or (value as String).strip_edges() == "":
			errors.append("%s/mod.cfg [mod] %s: must be a non-empty string" % [folder, key])
		else:
			mod[key] = (value as String).strip_edges()
	if errors.is_empty():
		var mod_name: String = mod["name"]
		if mod_name.length() > NAME_MAX or not _is_name(mod_name):
			errors.append("%s/mod.cfg [mod] name: use 1 to %d letters, digits, '_' or '-'" % [folder, NAME_MAX])
	for file_name: String in ["rooms", "recipes"]:
		var file_path := path.path_join(file_name + ".cfg")
		if FileAccess.file_exists(file_path):
			var text := FileAccess.get_file_as_string(file_path)
			if text.length() > MAX_FILE_CHARS:
				errors.append("%s/%s.cfg: file is too large" % [folder, file_name])
			else:
				mod[file_name] = text
	return mod


static func _is_name(text: String) -> bool:
	for i in text.length():
		var c := text.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45):
			return false
	return text.length() > 0


static func _is_kind_id(id: String) -> bool:
	if id.length() == 0 or id.length() > NAME_MAX:
		return false
	for i in id.length():
		var c := id.unicode_at(i)
		if not ((c >= 97 and c <= 122) or c == 95 or (i > 0 and c >= 48 and c <= 57)):
			return false
	return true


## Validates and merges the mods named in enabled over the built-in catalogue, in mod-name order (ties by folder).
## Returns {"mods": Array (each scan entry plus "enabled" and "loaded" bools; errors lists every problem),
## "names": Array[String] (the loaded mods), "rows": Dictionary (mapped, every kind), "new_kinds": Array[String],
## "behaves": Dictionary, "display": Dictionary, "recipes": Dictionary (mod recipes by kind), "fingerprint": int (0 when
## no mod loaded)}. Does not touch the active catalogue; see activate. A disabled mod is checked too, against what is
## loaded before it, so Settings can show its errors.
static func build(found: Array[Dictionary], enabled: Array[String]) -> Dictionary:
	var ordered: Array[Dictionary] = []
	ordered.assign(found)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [str(a["name"]), str(a["folder"])] < [str(b["name"]), str(b["folder"])])
	var state := _builtin_state()
	var listed: Array = []
	var names: Array[String] = []
	var seen_names: Array[String] = []
	for mod: Dictionary in ordered:
		var entry: Dictionary = mod.duplicate(true)
		var errors: Array = entry["errors"]
		var on: bool = enabled.has(str(entry["name"]))
		entry["enabled"] = on
		entry["loaded"] = false
		if seen_names.has(str(entry["name"])):
			errors.append("%s: another mod already has the name '%s'" % [entry["folder"], entry["name"]])
		seen_names.append(str(entry["name"]))
		if errors.is_empty():
			var merged := _merge(state, entry, errors)
			if errors.is_empty() and on:
				state = merged
				names.append(str(entry["name"]))
				entry["loaded"] = true
		listed.append(entry)
	var result := {"mods": listed, "names": names, "rows": Data.rows(), "new_kinds": [] as Array[String], "behaves": {}, "display": {}, "recipes": {}, "fingerprint": 0}
	if names.is_empty():
		return result
	var ids: Array[String] = []
	ids.assign(state["ids"])
	var checked := Data.check_raw(ids, state["rows"], "mods")
	var new_kinds: Array[String] = []
	new_kinds.assign(state["new_kinds"])
	result["rows"] = checked["rows"]
	result["new_kinds"] = new_kinds
	result["behaves"] = state["behaves"]
	result["display"] = state["display"]
	result["recipes"] = state["recipes"]
	result["fingerprint"] = fingerprint_of(names, ids, checked["rows"], state["recipes"])
	return result


static func _builtin_state() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(Data.PATH)
	var found := Data.raw(cfg)
	return {"ids": found["ids"], "rows": found["rows"], "builtin": (found["ids"] as Array).duplicate(), "new_kinds": [], "behaves": {}, "display": {}, "recipes": {}}


## Merges one mod over state and returns the new state; problems are appended to errors, and then the state is not to be used.
static func _merge(state: Dictionary, mod: Dictionary, errors: Array) -> Dictionary:
	var out: Dictionary = state.duplicate(true)
	var who: String = str(mod["name"])
	if str(mod["rooms"]) != "":
		_merge_rooms(out, who, str(mod["rooms"]), errors)
	if errors.is_empty() and str(mod["recipes"]) != "":
		_merge_recipes(out, who, str(mod["recipes"]), errors)
	return out


static func _merge_rooms(out: Dictionary, who: String, text: String, errors: Array) -> void:
	var cfg := ConfigFile.new()
	if cfg.parse(text) != OK:
		errors.append("%s rooms.cfg: cannot parse" % who)
		return
	var seen: Array[String] = []
	for line: String in text.split("\n"):
		var trimmed := line.strip_edges()
		if trimmed.begins_with("[") and trimmed.ends_with("]"):
			if seen.has(trimmed):
				errors.append("%s rooms.cfg %s: duplicate section" % [who, trimmed])
			seen.append(trimmed)
	var ids: Array = out["ids"]
	var rows: Dictionary = out["rows"]
	var builtin: Array = out["builtin"]
	var touched: Array[String] = []
	for id: String in cfg.get_sections():
		var where := "%s rooms.cfg [%s]" % [who, id]
		var given: Dictionary = {}
		for key: String in cfg.get_section_keys(id):
			given[key] = cfg.get_value(id, key)
		var behaves: Variant = given.get("behaves_like", null)
		var display: Variant = given.get("display_name", null)
		given.erase("behaves_like")
		given.erase("display_name")
		if display != null and (typeof(display) != TYPE_STRING or (display as String).strip_edges() == "" or (display as String).length() > DISPLAY_NAME_MAX):
			errors.append("%s display_name: must be a name of 1 to %d characters" % [where, DISPLAY_NAME_MAX])
			continue
		var row: Dictionary
		if rows.has(id):
			if behaves != null:
				errors.append("%s behaves_like: only a new kind has it; this kind already exists" % where)
				continue
			for key: String in LOCKED_KEYS:
				if given.has(key):
					errors.append("%s %s: a mod cannot change it on an existing kind" % [where, key])
			row = (rows[id] as Dictionary).duplicate(true)
		else:
			if not _is_kind_id(id):
				errors.append("%s: a kind id is lower case letters, digits and '_', starting with a letter" % where)
				continue
			if typeof(behaves) != TYPE_STRING or not builtin.has(behaves):
				errors.append("%s behaves_like: a new kind must name a built-in kind (got '%s')" % [where, behaves])
				continue
			row = (rows[behaves] as Dictionary).duplicate(true)
			ids.append(id)
			(out["new_kinds"] as Array).append(id)
			(out["behaves"] as Dictionary)[id] = behaves
			(out["display"] as Dictionary)[id] = id.replace("_", " ").capitalize()
		if display != null:
			(out["display"] as Dictionary)[id] = (display as String).strip_edges()
		for key: String in given:
			row[key] = given[key]
		rows[id] = row
		touched.append(id)
	# The whole catalogue is checked again with the shipped validator, then the bounds a mod must keep. A section already
	# refused above is skipped, so one mistake does not hide the others.
	var typed_ids: Array[String] = []
	typed_ids.assign(ids)
	var checked := Data.check_raw(typed_ids, rows, who + " rooms.cfg")
	for message: String in checked["errors"]:
		errors.append(message)
	for id: String in touched:
		var row: Dictionary = rows[id]
		var where := "%s rooms.cfg [%s]" % [who, id]
		if typeof(row.get("cost")) == TYPE_INT and (int(row["cost"]) < 0 or int(row["cost"]) > COST_MAX):
			errors.append("%s cost: must be 0 to %d" % [where, COST_MAX])
		if typeof(row.get("width")) == TYPE_INT and int(row["width"]) > WIDTH_MAX:
			errors.append("%s width: must be 1 to %d" % [where, WIDTH_MAX])


static func _merge_recipes(out: Dictionary, who: String, text: String, errors: Array) -> void:
	var cfg := ConfigFile.new()
	if cfg.parse(text) != OK:
		errors.append("%s recipes.cfg: cannot parse" % who)
		return
	var rows: Dictionary = out["rows"]
	var table: Dictionary = {}
	var widths: Dictionary = {}
	for kind: String in cfg.get_sections():
		if not rows.has(kind):
			errors.append("%s recipes.cfg [%s]: no such kind" % [who, kind])
			continue
		var recipe: Dictionary = {}
		for key: String in cfg.get_section_keys(kind):
			recipe[key] = cfg.get_value(kind, key)
		table[kind] = recipe
		var row: Dictionary = rows[kind]
		widths[kind] = (40 if bool(row.get("per_unit", false)) else int(row.get("width", 1))) * VC.CELL_W
	if not errors.is_empty():
		return
	for problem: String in RoomRecipes.validate(table, widths):
		errors.append("%s recipes.cfg: %s" % [who, problem])
	if errors.is_empty():
		for kind: String in table:
			(out["recipes"] as Dictionary)[kind] = table[kind]


## The fingerprint (an integer hash) of the loaded mods' names, the whole mapped catalogue in id order and the mod
## recipes by kind. FNV-1a over the canonical text, 32 bits, never 0 (0 means "no mods").
static func fingerprint_of(names: Array[String], ids: Array[String], rows: Dictionary, recipes: Dictionary) -> int:
	var text := "mods" + canonical(names)
	for id: String in ids:
		text += "|" + id + "=" + canonical(rows[id])
	var kinds: Array = recipes.keys()
	kinds.sort()
	for kind: String in kinds:
		text += "|r:" + str(kind) + "=" + canonical(recipes[kind])
	return hash_text(text)


static func hash_text(text: String) -> int:
	var h := 2166136261
	for b: int in text.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h if h != 0 else 1


## A canonical text of a value: dictionary keys sorted, so the same data always gives the same text on every machine.
## A value that is not an int, bool, String, Array or Dictionary has no canonical form and is refused earlier.
static func canonical(value: Variant) -> String:
	match typeof(value):
		TYPE_DICTIONARY:
			var keys: Array = (value as Dictionary).keys()
			keys.sort()
			var parts: Array[String] = []
			for key: Variant in keys:
				parts.append("%s:%s" % [str(key), canonical(value[key])])
			return "{" + ",".join(parts) + "}"
		TYPE_ARRAY:
			var items: Array[String] = []
			for item: Variant in value:
				items.append(canonical(item))
			return "[" + ",".join(items) + "]"
		TYPE_STRING:
			return "s%d\"%s\"" % [(value as String).length(), value]
		TYPE_BOOL:
			return "t" if value else "f"
		TYPE_INT:
			return "i%d" % value
	return "?%d" % typeof(value)


## Scans root, builds the catalogue of the mods named in enabled and makes it the active one (RoomCatalogue and the
## room recipes). Returns build's result. A mod with errors is listed and skipped, never fatal. Call it before a tower
## is built or loaded, never while one runs.
static func activate(root: String, enabled: Array[String]) -> Dictionary:
	var result := build(scan(root), enabled)
	apply(result)
	return result


## Makes a build result the active catalogue.
static func apply(result: Dictionary) -> void:
	var names: Array[String] = []
	names.assign(result["names"])
	if names.is_empty():
		deactivate()
		return
	var new_kinds: Array[String] = []
	new_kinds.assign(result["new_kinds"])
	Catalogue.apply_mods(names, result["rows"], new_kinds, result["behaves"], result["display"], int(result["fingerprint"]))
	RoomRecipes.set_mod_recipes(result["recipes"])


## Back to the built-in catalogue and recipes.
static func deactivate() -> void:
	Catalogue.reset()
	RoomRecipes.set_mod_recipes({})
