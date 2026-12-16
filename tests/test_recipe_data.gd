extends RefCounted
## data/recipes.cfg (#626): it matches the golden hashes made from the old scripts, it passes the validator for every
## catalogue kind, and a broken recipe (bad role, zero "every", a spot outside the room) is refused with a clear message.

const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const RoomLook := preload("res://scripts/view/room_look.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const Palette := preload("res://scripts/view/palette.gd")

## One line per kind: name and the first 16 hex digits of the sha256 of var_to_str(recipe), made from the scripts the
## data replaced. A deliberate retune of a recipe changes its line: regenerate it with the one-liner in the message.
const GOLDEN := "res://tests/golden/recipes.txt"
## hotel_single is the one deliberate difference: its dead spot [27, 30] (outside its 32 px room, always dropped) was removed,
## which the validator now refuses; its resolved layout is unchanged.


static func run(check: Callable) -> void:
	var table := RoomRecipes.load_file(RoomRecipes.DATA_PATH)
	check.call(table.size() > 0, "recipes.cfg loads")
	_golden(check, table)
	var widths: Dictionary = {}
	for kind: String in CatalogueScript.IDS:
		var width_px: int = int(CatalogueScript.field(kind, "width")) * VC.CELL_W
		if CatalogueScript.row(kind).get("per_unit", false):
			width_px = 40 * VC.CELL_W
		widths[kind] = width_px
	var problems := RoomRecipes.validate(table, widths)
	check.call(problems.is_empty(), "recipes.cfg is valid: %s" % str(problems.slice(0, 5)))
	for kind: String in table:
		var hue: String = (table[kind] as Dictionary)["hue"]
		check.call(Palette.hue_keys().has(hue), "%s: hue '%s' is a palette hue" % [kind, hue])
	_roles(check)
	_broken(check)


static func _golden(check: Callable, table: Dictionary) -> void:
	var file := FileAccess.open(GOLDEN, FileAccess.READ)
	check.call(file != null, "the golden recipe hashes exist")
	if file == null:
		return
	var seen := 0
	for line: String in file.get_as_text().split("\n", false):
		var kind := line.get_slice(" ", 0)
		var expected := line.get_slice(" ", 1)
		seen += 1
		if not table.has(kind):
			check.call(false, "%s is missing from recipes.cfg" % kind)
			continue
		var got := var_to_str(table[kind]).sha256_text().substr(0, 16)
		check.call(got == expected, "%s matches its golden hash (a deliberate retune: update tests/golden/recipes.txt)" % kind)
	check.call(seen >= 66, "the golden file lists every original kind")


## The validator's role list is the renderer's role list.
static func _roles(check: Callable) -> void:
	var p: Dictionary = Palette.get_palette()
	var keys: Array = RoomLook._role_colors(p, Color.WHITE, true, 0).keys()
	var mine: Array = RoomRecipes.ROLES.duplicate()
	keys.sort()
	mine.sort()
	check.call(keys == mine, "RoomRecipes.ROLES names the same roles as RoomLook._role_colors")


static func _broken(check: Callable) -> void:
	var good := {"hue": "office", "fixed": [[0, 20, 10, 2, "furn"]], "spots": [[4, 30]]}
	check.call(RoomRecipes.validate({"x": good}).is_empty(), "a plain recipe is valid")
	_refused(check, good, "fixed", [[0, 20, 10, 2, "chartreuse"]], "role", "a bad role")
	_refused(check, good, "fixed", [[0, 20, 10, 2, "furn", "up"]], "anchor", "a bad anchor")
	_refused(check, good, "fixed", [[0, 20, 10, 2, "furn", "l", "night"]], "gate", "a bad gate")
	_refused(check, good, "repeats", [{"pad": 0, "every": 0, "lo": 0, "hi": 4, "shapes": [[0, 20, 4, 2, "furn"]]}], "every must be above 0", "every of zero")
	_refused(check, good, "spots", [[500, 30]], "outside a room", "a spot outside the room")
	_refused(check, good, "spots", [[4, 90]], "feet outside", "a spot standing below the floor")
	_refused(check, good, "wibble", 1, "unknown key", "an unknown key")
	_refused(check, good, "fixed", [[0, 20, 10, "2", "furn"]], "whole numbers", "a text size")
	_refused(check, good, "variants", [{"fixed": [[0, 20, 10, 2, "nope"]]}], "variant 1", "a bad role in a variant")
	var no_spots := {"hue": "office", "fixed": [[0, 20, 10, 2, "furn"]]}
	check.call(not RoomRecipes.validate({"x": no_spots}).is_empty(), "a recipe with no spots is refused unless listed")
	check.call(not RoomRecipes.validate({}, {"x": 100}).is_empty(), "a catalogue kind with no recipe is refused")


static func _refused(check: Callable, base: Dictionary, key: String, value: Variant, expect: String, what: String) -> void:
	var broken := base.duplicate(true)
	broken[key] = value
	var problems := RoomRecipes.validate({"x": broken}, {"x": 100})
	var found := false
	for problem: String in problems:
		if problem.contains(expect):
			found = true
	check.call(found, "%s is refused with a message naming '%s': %s" % [what, expect, str(problems)])
