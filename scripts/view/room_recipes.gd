extends RefCounted
## Room recipes (10.2, 10.3, 10.4): for every catalogue kind, a hue, furniture shapes, and the spots
## where people can stand or sit (used by 10.6). Pure data plus a resolver; reads nothing from the sim.
## Real recipes are drawn for the full floor in the approved 32 px look (mockups/art_d32.tscn); the
## kinds still in PLACEHOLDERS (none now) were drawn for a 22 px interior and shift down.
##
## Coordinates are native pixels inside one floor of the room: x from the room's left edge, y from
## its top, over WIDTH x INTERIOR_H (the bottom SLAB_H rows belong to the floor slab); y = INTERIOR_H is the floor.
## A shape is [x, y, w, h, role] with optional sixth and seventh items: the anchor, "l" (default) measures
## x from the left edge, "r" from the right edge (x is usually negative), "c" from the centre; and a gate,
## "use" (drawn only while the room is in use) or "idle" (only while empty). w == 0 stretches the shape to
## span the room, leaving x pixels on each side.
## Roles name palette colours (see RoomLook._role_colors): furn (drawn as a hollow frame when larger than
## 2 px), accent, lamp (lit in use, dark when empty), window, ink, white, red, gold, green, wood, car.
## "repeats" tile shapes along the room: origin = pad + n * every while the tile (from origin + lo to
## origin + hi) fits, at most "max" tiles (0 = no limit); every is always above 0, so the loop ends.
## A repeat may set "reserve" (px kept free at the right edge) and "avoid" (half-width of a zone around the
## centre that no tile may touch). Shapes that would fall outside a narrow room are dropped.
## Spots are [x, feet_y] and the optional anchor; a figure stands feet_y rows down with its 4x9 body above.
## "variants" lists further looks for a kind; variant 0 is the recipe itself.
## "upper" replaces the layout of the upper half of a tall room that is drawn in halves.
## Kinds with "drawn_by" are drawn by another layer (slab, links, shafts, cars); their recipe is
## only the hue. "suite" is the look of a joined suite (#276). Shape helpers (a window, a bed) are gone:
## the file spells each shape out.

const VC := preload("res://scripts/view/view_consts.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const DATA_PATH: String = "res://data/recipes.cfg"  ## One section per kind; the keys are the ones described above (#626).

const INTERIOR_H: int = VC.CELL_H - VC.SLAB_H  ## Usable rows above the floor slab.
const DESIGN_H: int = 22  ## The interior height the placeholder recipes were drawn for; they shift down by the extra.
const FLOOR_DY: int = INTERIOR_H - DESIGN_H
const SUITE: int = -1  ## The variant number of a joined suite's recipe (#276): kinds with one list it under "suite".
const FIGURE_W: int = VC.FIGURE_W  ## A standing figure's size, used to keep spots inside the room.
const FIGURE_H: int = VC.FIGURE_H

const PLACEHOLDERS: Dictionary = {}  ## Every kind has a real recipe now; the table stays for kinds added before their art.

## Real recipes with no spot: nobody stands in them (cars, ramps and the like).
const RECIPES_WITHOUT_SPOTS: Array[String] = ["parking_ramp", "parking_space", "helipad", "parking_ev", "roof_deck", "garden", "pool_deck", "playground", "data_centre", "solar_roof", "sky_bridge", "cogen_plant"]

static var _real: Dictionary = {}
static var _cache: Dictionary = {}
static var _mod: Dictionary = {}  ## Recipes from user mods (#627), by kind: they replace a shipped recipe or add a new kind's.


## Sets the active mods' recipes (an empty table for none). Called with the catalogue, before a tower is built or loaded.
static func set_mod_recipes(table: Dictionary) -> void:
	_mod = table
	_real = {}
	_cache = {}


## Whether a kind has a recipe.
static func has(kind: String) -> bool:
	return _table().has(_own(kind)) or PLACEHOLDERS.has(kind)


## Whether a kind still has only its placeholder recipe.
static func is_placeholder(kind: String) -> bool:
	return PLACEHOLDERS.has(kind) and not _table().has(kind)


## The hue key of a kind ("office", ...), "" if it has no recipe.
static func hue_key(kind: String) -> String:
	var recipe: Dictionary = _recipe(kind)
	return recipe.get("hue", "")


static func _recipe(kind: String, variant: int = 0) -> Dictionary:
	var real: Dictionary = _table()
	kind = _own(kind)
	if real.has(kind):
		var recipe: Dictionary = real[kind]
		if variant == SUITE and recipe.has("suite"):
			var suite: Dictionary = (recipe["suite"] as Dictionary).duplicate()
			suite["hue"] = recipe["hue"]
			return suite
		var extra: Array = recipe.get("variants", [])
		if variant > 0 and variant <= extra.size():
			var chosen: Dictionary = (extra[variant - 1] as Dictionary).duplicate()
			chosen["hue"] = recipe["hue"]
			return chosen
		return recipe
	return PLACEHOLDERS.get(kind, {})


## How many looks a kind has: its base recipe plus the variants (#275). Most kinds have one.
static func variant_count(kind: String) -> int:
	var recipe: Dictionary = _recipe(kind)
	return 1 + (recipe.get("variants", []) as Array).size()


## Whether a kind has a joined-suite recipe (#276).
static func has_suite(kind: String) -> bool:
	return _recipe(kind).has("suite")


## The looks the player has chosen, room id to look (#516): the tower's Looks.chosen, handed over by the renderer so both
## graphics styles read the same answer. Empty means every room is automatic.
static var chosen: Dictionary = {}


## The look a room uses: the one the player chose (#516), else a fixed function of its id, so a room without a choice
## never changes look. The automatic look is a multiplicative hash, so neighbouring ids often land on different looks.
## A chosen look the recipes do not hold yet (a shop look still being drawn) falls back to look 0.
static func variant_for(kind: String, room_id: int) -> int:
	var count := variant_count(kind)
	if count <= 1:
		return 0
	if chosen.has(room_id):
		var picked: int = chosen[room_id]
		return picked if picked < count else 0
	return (((room_id + 1) * 2654435761) >> 11) % count


## The shapes ([x, y, w, h, role, gate] in room pixels) and spots (Vector2i: x and feet_y) of a kind drawn
## width_px wide. upper picks the upper-half layout where a recipe has one. Cached: one table per
## kind and width, so drawing a tower of repeated rooms resolves each recipe once.
static func layout(kind: String, width_px: int, upper: bool = false, variant: int = 0) -> Dictionary:
	var key := "%s:%d:%d:%d" % [kind, width_px, 1 if upper else 0, variant]
	if _cache.has(key):
		var cached: Dictionary = _cache[key]
		return cached
	var recipe: Dictionary = _recipe(kind, variant)
	var dy: int = FLOOR_DY if is_placeholder(kind) else 0
	if upper and recipe.has("upper"):
		recipe = recipe["upper"]
	var shapes: Array = []
	var spots: Array[Vector2i] = []
	for shape: Array in recipe.get("fixed", []):
		_add_shape(shapes, _place(shape, width_px, 0, dy), width_px)
	for spot: Array in recipe.get("spots", []):
		_add_spot(spots, _spot(spot, 0, width_px, dy), width_px)
	for repeat: Dictionary in recipe.get("repeats", []):
		var origin: int = repeat["pad"]
		var count := 0
		var limit: int = repeat.get("max", 0)
		var every: int = maxi(repeat["every"] as int, 1)
		var lo: int = repeat["lo"]
		var hi: int = repeat["hi"]
		var right_edge: int = width_px - (repeat.get("reserve", 0) as int)
		var avoid: int = repeat.get("avoid", 0)
		while origin + hi <= right_edge and origin + lo >= 0 and (limit == 0 or count < limit):
			var clear := avoid == 0 or origin + hi < width_px / 2 - avoid or origin + lo > width_px / 2 + avoid
			if clear:
				for shape: Array in repeat["shapes"]:
					_add_shape(shapes, _place(shape, width_px, origin, dy), width_px)
				for spot: Array in repeat.get("spots", []):
					_add_spot(spots, _spot(spot, origin, width_px, dy), width_px)
			origin += every
			count += 1
	var out := {"shapes": shapes, "spots": spots}
	_cache[key] = out
	return out


## The spots of a kind in a room width_px wide (room pixels: x and feet row).
static func spots(kind: String, width_px: int, variant: int = 0) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	found.assign(layout(kind, width_px, false, variant)["spots"])
	return found


## Keeps a placed shape only when it lies inside the room (a narrow room drops what does not fit).
static func _add_shape(shapes: Array, shape: Array, width_px: int) -> void:
	var x: int = shape[0]
	var y: int = shape[1]
	if x >= 0 and x + (shape[2] as int) <= width_px and y >= 0 and y + (shape[3] as int) <= INTERIOR_H:
		shapes.append(shape)


static func _add_spot(found: Array[Vector2i], spot: Vector2i, width_px: int) -> void:
	if spot_inside(spot, width_px):
		found.append(spot)


## A shape resolved against the room width and a tile origin: [x, y, w, h, role, gate] from the left edge.
static func _place(shape: Array, width_px: int, origin: int, dy: int) -> Array:
	var anchor: String = shape[5] if shape.size() > 5 else "l"
	var gate: String = shape[6] if shape.size() > 6 else ""
	var x: int = shape[0]
	var w: int = shape[2]
	if w == 0:
		w = width_px - 2 * x
	if anchor == "r":
		x += width_px
	elif anchor == "c":
		x += width_px / 2
	else:
		x += origin
	return [x, (shape[1] as int) + dy, w, shape[3], shape[4], gate]


static func _spot(spot: Array, origin: int, width_px: int, dy: int) -> Vector2i:
	var anchor: String = spot[2] if spot.size() > 2 else "l"
	var x: int = spot[0]
	if anchor == "r":
		x += width_px
	elif anchor == "c":
		x += width_px / 2
	else:
		x += origin
	return Vector2i(x, (spot[1] as int) + dy)


## Whether a figure standing at a spot lies inside a room width_px wide (one floor).
static func spot_inside(spot: Vector2i, width_px: int) -> bool:
	return spot.x >= 0 and spot.x + FIGURE_W <= width_px and spot.y - FIGURE_H >= 0 and spot.y <= INTERIOR_H


# ---- loading and validation (#626) ----

## The role names a shape may use: the keys of RoomLook._role_colors (a test keeps the two in step).
const ROLES: Array[String] = ["furn", "accent", "lamp", "window", "ink", "white", "red", "gold", "green", "wood", "car"]
const ANCHORS: Array[String] = ["l", "r", "c"]
const GATES: Array[String] = ["use", "idle"]
const LAYOUT_KEYS: Array[String] = ["fixed", "repeats", "spots", "upper", "look"]
const KIND_KEYS: Array[String] = ["hue", "drawn_by", "variants", "suite"]
const REPEAT_KEYS: Array[String] = ["pad", "every", "lo", "hi", "shapes", "spots", "max", "reserve", "avoid"]


## The kind whose recipe draws this one: itself, or for a mod kind with no recipe of its own its behaves_like kind (#627).
static func _own(kind: String) -> String:
	if _mod.has(kind) or not CatalogueScript.is_mod_kind(kind):
		return kind
	return CatalogueScript.base_kind(kind)


static func _table() -> Dictionary:
	if _real.is_empty():
		_real = load_file(DATA_PATH)
		for problem: String in validate(_real):
			push_error("recipes.cfg: " + problem)
		for kind: String in _mod:
			_real[kind] = _mod[kind]  # a mod's recipe was validated when it loaded
	return _real


## The recipes of a data file as a dictionary, kind to recipe, in file order. A file that cannot be read gives an
## empty table and an error message.
static func load_file(path: String) -> Dictionary:
	var cfg := ConfigFile.new()
	var code := cfg.load(path)
	if code != OK:
		push_error("recipes: cannot read %s (error %d)" % [path, code])
		return {}
	var out: Dictionary = {}
	for kind: String in cfg.get_sections():
		var recipe: Dictionary = {}
		for key: String in cfg.get_section_keys(kind):
			recipe[key] = cfg.get_value(kind, key)
		out[kind] = recipe
	return out


## Every problem in a recipe table, as readable messages; empty when it is sound. widths maps a catalogue kind to its
## room width in pixels: each of those kinds must have a recipe, and a fixed spot must lie inside its room. Kinds with
## no spot at all must be in RECIPES_WITHOUT_SPOTS or drawn by another layer.
static func validate(table: Dictionary, widths: Dictionary = {}) -> Array[String]:
	var errors: Array[String] = []
	for kind: String in widths:
		if not table.has(kind):
			errors.append("%s: no recipe" % kind)
	for kind: String in table:
		var recipe: Variant = table[kind]
		if not recipe is Dictionary:
			errors.append("%s: not a recipe" % kind)
			continue
		var width: int = widths.get(kind, -1)
		_check_recipe(errors, kind, recipe as Dictionary, width)
	return errors


static func _check_recipe(errors: Array[String], kind: String, recipe: Dictionary, width: int) -> void:
	if not recipe.get("hue", "") is String or (recipe.get("hue", "") as String).is_empty():
		errors.append("%s: hue must be a name" % kind)
	var drawn := recipe.has("drawn_by")
	_check_layout(errors, kind, recipe, width, true)
	if not drawn and not _has_spot(recipe) and not RECIPES_WITHOUT_SPOTS.has(kind):
		errors.append("%s: no spots (list it in RECIPES_WITHOUT_SPOTS or give it drawn_by)" % kind)
	var variants: Variant = recipe.get("variants", [])
	if not variants is Array:
		errors.append("%s: variants must be a list" % kind)
	else:
		for n: int in (variants as Array).size():
			var look: Variant = (variants as Array)[n]
			if look is Dictionary:
				_check_layout(errors, "%s variant %d" % [kind, n + 1], look as Dictionary, width)
			else:
				errors.append("%s variant %d: not a recipe" % [kind, n + 1])
	if recipe.has("suite"):
		if recipe["suite"] is Dictionary:
			_check_layout(errors, kind + " suite", recipe["suite"] as Dictionary, -1)
		else:
			errors.append("%s suite: not a recipe" % kind)


static func _has_spot(recipe: Dictionary) -> bool:
	if not (recipe.get("spots", []) as Array).is_empty():
		return true
	for repeat: Variant in recipe.get("repeats", []):
		if repeat is Dictionary and not ((repeat as Dictionary).get("spots", []) as Array).is_empty():
			return true
	return false


## One layout: shapes, repeats, spots and an upper layout. width below 0 skips the width checks.
static func _check_layout(errors: Array[String], where: String, layout_data: Dictionary, width: int, top: bool = false) -> void:
	for key: String in layout_data:
		if not (LAYOUT_KEYS.has(key) or key == "hue" or (top and KIND_KEYS.has(key))):
			errors.append("%s: unknown key '%s'" % [where, key])
	for shape: Variant in layout_data.get("fixed", []):
		_check_shape(errors, where, shape)
	for spot: Variant in layout_data.get("spots", []):
		_check_spot(errors, where, spot, width, true)
	var repeats: Variant = layout_data.get("repeats", [])
	if not repeats is Array:
		errors.append("%s: repeats must be a list" % where)
	else:
		for repeat: Variant in repeats as Array:
			_check_repeat(errors, where, repeat)
	if layout_data.has("upper"):
		if layout_data["upper"] is Dictionary:
			_check_layout(errors, where + " upper", layout_data["upper"] as Dictionary, width)
		else:
			errors.append("%s upper: not a recipe" % where)


static func _check_repeat(errors: Array[String], where: String, repeat: Variant) -> void:
	if not repeat is Dictionary:
		errors.append("%s: a repeat must be a table" % where)
		return
	var r: Dictionary = repeat
	for key: String in r:
		if not REPEAT_KEYS.has(key):
			errors.append("%s repeat: unknown key '%s'" % [where, key])
	for key: String in ["pad", "every", "lo", "hi"]:
		if not r.get(key) is int:
			errors.append("%s repeat: '%s' must be a whole number" % [where, key])
	for key: String in ["max", "reserve", "avoid"]:
		if r.has(key) and not r[key] is int:
			errors.append("%s repeat: '%s' must be a whole number" % [where, key])
	if r.get("every") is int and (r["every"] as int) <= 0:
		errors.append("%s repeat: every must be above 0 (it is %d)" % [where, r["every"]])
	if r.get("lo") is int and r.get("hi") is int and (r["lo"] as int) > (r["hi"] as int):
		errors.append("%s repeat: lo %d is above hi %d" % [where, r["lo"], r["hi"]])
	if not r.get("shapes") is Array or (r.get("shapes", []) as Array).is_empty():
		errors.append("%s repeat: needs shapes" % where)
	else:
		for shape: Variant in r["shapes"] as Array:
			_check_shape(errors, where, shape)
	for spot: Variant in r.get("spots", []):
		_check_spot(errors, where, spot, -1, false)


static func _check_shape(errors: Array[String], where: String, shape: Variant) -> void:
	if not shape is Array or (shape as Array).size() < 5 or (shape as Array).size() > 7:
		errors.append("%s: a shape is [x, y, w, h, role, anchor, gate]: %s" % [where, str(shape)])
		return
	var s: Array = shape
	for n: int in 4:
		if not s[n] is int:
			errors.append("%s: shape %s needs whole numbers for x, y, w and h" % [where, str(s)])
			return
	if (s[2] as int) < 0 or (s[3] as int) <= 0:
		errors.append("%s: shape %s has no size" % [where, str(s)])
	if not ROLES.has(s[4]):
		errors.append("%s: shape %s has an unknown role '%s'" % [where, str(s), str(s[4])])
	if s.size() > 5 and not ANCHORS.has(s[5]):
		errors.append("%s: shape %s has an unknown anchor '%s' (l, r or c)" % [where, str(s), str(s[5])])
	if s.size() > 6 and s[6] != "" and not GATES.has(s[6]):
		errors.append("%s: shape %s has an unknown gate '%s' (use or idle)" % [where, str(s), str(s[6])])


## A spot is [x, feet_y] with an optional anchor. A repeat's spots depend on the tile origin, so only the feet row is
## checked there; a fixed spot must also lie inside the room when its width is known.
static func _check_spot(errors: Array[String], where: String, spot: Variant, width: int, fixed: bool) -> void:
	if not spot is Array or (spot as Array).size() < 2 or (spot as Array).size() > 3 or not (spot as Array)[0] is int or not (spot as Array)[1] is int:
		errors.append("%s: a spot is [x, feet_y, anchor]: %s" % [where, str(spot)])
		return
	var s: Array = spot
	if s.size() > 2 and not ANCHORS.has(s[2]):
		errors.append("%s: spot %s has an unknown anchor '%s'" % [where, str(s), str(s[2])])
		return
	if (s[1] as int) - FIGURE_H < 0 or (s[1] as int) > INTERIOR_H:
		errors.append("%s: spot %s has its feet outside the room (rows %d to %d)" % [where, str(s), FIGURE_H, INTERIOR_H])
	if fixed and width >= 0 and not spot_inside(_spot(s, 0, width, 0), width):
		errors.append("%s: spot %s lies outside a room %d px wide" % [where, str(s), width])
