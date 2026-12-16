extends RefCounted
## User mods (#627): a fixture mod (a cheaper office and a noodle bar that behaves like fast food) loads from a test
## folder, never the player's user://mods; a tower on it runs a day and saves; the save needs the mod and loads with it
## to the same hash; a broken mod is listed with its errors and not loaded; a modded run is marked.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Loader := preload("res://scripts/mods/mod_loader.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")
const Wedding := preload("res://scripts/sim/wedding.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")

const FIXTURES := "res://tests/fixtures/mods"
const DAY_TICKS := 2550


static func _on(names: Array[String]) -> Dictionary:
	ModSettings.root = FIXTURES
	ModSettings.enabled = names
	return ModSettings.activate()


static func _off() -> void:
	ModSettings.root = ""
	ModSettings.enabled = [] as Array[String]
	ModSettings.restore({})


## A lobby on floors 1-2, an office and one shop of kind at 112 on floor 3, joined by stairs.
static func _tower(kind: String) -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 163)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 100)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 3, 112)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	return t


static func _shop_lines(t: TowerSim) -> int:
	var n := 0
	for line: Array in t.ledger.lines:
		if line[2] == Ledger.SHOP:
			n += 1
	return n


static func _entry(result: Dictionary, mod_name: String) -> Dictionary:
	for entry: Dictionary in result["mods"]:
		if entry["name"] == mod_name:
			return entry
	return {}


static func _has_error(entry: Dictionary, needle: String) -> bool:
	for message: String in entry["errors"]:
		if needle in message:
			return true
	return false


static func run(check: Callable) -> void:
	_off()
	var built_in: Array[String] = Catalogue.IDS.duplicate()
	var vanilla_office := Catalogue.cost("office")
	check.call(not Catalogue.is_modded() and Catalogue.fingerprint() == 0 and Catalogue.mod_names().is_empty(), "mods: the built-in catalogue has no mods and fingerprint 0")
	check.call(not TowerSim.new(1).modded, "mods: a built-in tower is not modded")
	var vanilla := _tower("fast_food")
	var vanilla_save := vanilla.save()
	check.call(vanilla_save["mods"] == [] and vanilla_save["mod_fingerprint"] == 0 and vanilla_save["mod_kinds"] == [], "mods: a built-in save records no mods")
	check.call(TowerSim.SAVE_VERSION >= 75 and vanilla_save["version"] == TowerSim.SAVE_VERSION, "mods: the save version is at least 75")

	# The fixture mod loads: an override and an appended kind.
	var result := _on(["noodle"] as Array[String])
	check.call(Catalogue.mod_names() == (["noodle"] as Array[String]) and Catalogue.fingerprint() != 0, "mods: the noodle mod is active with a fingerprint")
	check.call(Catalogue.cost("office") == 30000, "mods: the mod overrides the office cost")
	check.call(Catalogue.row("office")["rent"] == [3000, 6000, 10000, 15000], "mods: an override keeps the fields it does not name")
	check.call(Catalogue.IDS.slice(0, built_in.size()) == built_in, "mods: built-in kind indices never move")
	check.call(Catalogue.IDS.size() == built_in.size() + 1 and Catalogue.IDS[built_in.size()] == "noodle_bar", "mods: the new kind is appended after the built-ins")
	check.call(Catalogue.base_kind("noodle_bar") == "fast_food" and Catalogue.is_mod_kind("noodle_bar") and not Catalogue.is_mod_kind("fast_food"), "mods: behaves_like names the base kind")
	check.call(Catalogue.cost("noodle_bar") == 60000 and Catalogue.star("noodle_bar") == 2 and Catalogue.field("noodle_bar", "width") == 16, "mods: the new kind has its own numbers and inherits the rest")
	check.call(Catalogue.display_name("noodle_bar") == "Noodle Bar", "mods: the new kind has its own name")
	check.call(RoomRecipes.has("noodle_bar") and RoomRecipes.hue_key("noodle_bar") == "food", "mods: the new kind has its own recipe")
	check.call(_entry(result, "noodle").get("loaded") == true and _entry(result, "broken").get("loaded") == false, "mods: the status lists the mod as loaded")

	# A tower on the mod builds the new kind, runs a day and saves.
	var t := _tower("noodle_bar")
	var shop := -1
	for id in t.rooms.room_ids():
		if t.rooms.own_kind_of(id) == "noodle_bar":
			shop = id
	check.call(shop != -1 and t.rooms.kind_of(shop) == "fast_food", "mods: the noodle bar is placed and follows the fast food rules")
	var office_check := t.rooms.check_place(t.grid, t.floors, "office", 3, 146)
	check.call(office_check["cost"] == 30000, "mods: building an office costs the overridden price")
	check.call(t.rooms.check_place(t.grid, t.floors, "noodle_bar", 3, 130)["cost"] == 60000, "mods: building a noodle bar costs its own price")
	check.call(t.modded, "mods: a tower on mods is marked modded")
	var twin := _tower("noodle_bar")
	var same := true
	for _i in DAY_TICKS:
		t.step()
		twin.step()
		same = same and t.state_hash() == twin.state_hash()
	check.call(same, "mods: the same mods and seed give the same state hash on every tick")
	var plain_shop := _tower("fast_food")
	for _i in DAY_TICKS:
		plain_shop.step()
	check.call(_shop_lines(t) > 0 and _shop_lines(t) == _shop_lines(plain_shop), "mods: the noodle bar trades like a fast food shop (%d and %d shop lines)" % [_shop_lines(t), _shop_lines(plain_shop)])
	check.call(t.state_hash() != plain_shop.state_hash(), "mods: a modded tower hashes differently from a built-in one")
	var saved := t.save()
	check.call(saved["mods"] == ["noodle"] and saved["mod_fingerprint"] == Catalogue.fingerprint() and saved["mod_kinds"] == ["noodle_bar"], "mods: the save records the mod names, fingerprint and appended kinds")
	var fingerprint := Catalogue.fingerprint()
	var hash_before := t.state_hash()
	var copy := TowerSim.new(0)
	check.call(copy.load_state(saved) and copy.state_hash() == hash_before and copy.modded, "mods: the save loads with the mod to the same hash")

	# Without the mod the save is refused with a message naming it.
	_off()
	var bare := TowerSim.new(0)
	check.call(not bare.load_state(saved), "mods: a modded save is refused without its mod")
	var why := Catalogue.save_problem(saved)
	check.call("noodle" in why, "mods: the refusal names the mod it needs (%s)" % why)
	ModSettings.root = FIXTURES
	ModSettings.enabled = [] as Array[String]
	check.call("noodle" in ModSettings.problem_for(saved), "mods: the view's check names the mod too")
	ModSettings.enabled = ["noodle"] as Array[String]
	check.call(ModSettings.problem_for(saved) == "", "mods: the view's check passes with the mod switched on")
	check.call(not Catalogue.is_modded() and Catalogue.cost("office") == vanilla_office, "mods: a check does not change the active catalogue")
	# Back on, from nothing: the same data gives the same fingerprint and the same hash.
	_on(["noodle"] as Array[String])
	check.call(Catalogue.fingerprint() == fingerprint, "mods: loading the same mod again gives the same fingerprint")
	var again := TowerSim.new(0)
	check.call(again.load_state(saved) and again.state_hash() == hash_before, "mods: a reloaded modded save has the same hash")
	var data_changed: Array[Dictionary] = Loader.scan(FIXTURES)
	for entry in data_changed:
		if entry["name"] == "noodle":
			entry["rooms"] = str(entry["rooms"]).replace("cost=30000", "cost=30001")
	var other := Loader.build(data_changed, ["noodle"] as Array[String])
	check.call(other["fingerprint"] != fingerprint, "mods: a change to the mod's data changes the fingerprint")

	# A built-in save does not load on a modded catalogue either.
	check.call(not TowerSim.new(0).load_state(vanilla_save), "mods: a built-in save is refused on a modded catalogue")
	_off()
	var old_style := vanilla_save.duplicate(true)
	old_style["version"] = 74
	for key in ["mods", "mod_fingerprint", "mod_kinds"]:
		old_style.erase(key)
	var from_74 := TowerSim.new(0)
	check.call(from_74.load_state(old_style) and from_74.state_hash() == vanilla.state_hash(), "mods: a version 74 save loads unchanged on the built-in catalogue")
	check.call(not Migration.upgrade_step(74, old_style).is_empty() and Migration.upgrade_step(74, old_style)["mods"] == [], "mods: the 74 to 75 step adds the empty mod keys")

	# A broken mod is listed with its errors and not loaded; a good one beside it still is.
	var both := _on(["broken", "noodle"] as Array[String])
	var broken: Dictionary = {}
	for entry: Dictionary in both["mods"]:
		if entry["name"] == "broken":
			broken = entry
	check.call(not broken.is_empty() and broken["loaded"] == false and broken["enabled"] == true, "mods: a broken mod is listed, on, and not loaded")
	check.call(_has_error(broken, "cost: must be 0 to") and _has_error(broken, "width: must be 1 to") and _has_error(broken, "behaves_like"), "mods: its errors name the bad cost, width and behaves_like: %s" % str(broken.get("errors")))
	check.call(Catalogue.cost("office") == 30000 and Catalogue.mod_names() == (["noodle"] as Array[String]), "mods: the broken mod changed nothing and the good one loaded")
	check.call(not Catalogue.has("ghost_room"), "mods: a kind from a broken mod does not exist")

	# Bounds, locked keys and an existing kind with behaves_like, checked on in-memory mods.
	var probes := {
		"cost: must be 0 to": "[retail]\ncost=100000001\n",
		"width: must be 1 to": "[retail]\nwidth=65\n",
		"width: must be positive": "[retail]\nwidth=0\n",
		"star: must be 1 to 5": "[retail]\nstar=6\n",
		"cannot change it on an existing kind": "[retail]\nplacement=\"shaft\"\n",
		"only a new kind has it": "[retail]\nbehaves_like=\"office\"\n",
		"unknown key": "[retail]\nflavour=1\n",
		"wrong type": "[retail]\ncost=\"cheap\"\n",
		"must name a built-in kind": "[fresh]\nbehaves_like=\"noodle_bar\"\n",
		"lower case letters": "[Fresh Kind]\nbehaves_like=\"office\"\n",
	}
	for needle: String in probes:
		var mod := {"folder": "probe", "name": "probe", "version": "1", "author": "x", "rooms": probes[needle], "recipes": "", "errors": []}
		var found := Loader.build([mod] as Array[Dictionary], ["probe"] as Array[String])
		var entry: Dictionary = (found["mods"] as Array)[0]
		check.call(entry["loaded"] == false and _has_error(entry, needle), "mods: refused with '%s' (%s)" % [needle, str(entry["errors"])])
	var good := {"folder": "probe", "name": "probe", "version": "1", "author": "x", "rooms": "[retail]\ncost=1234\n", "recipes": "", "errors": []}
	var ok := Loader.build([good] as Array[Dictionary], ["probe"] as Array[String])
	check.call((ok["rows"] as Dictionary)["retail"]["cost"] == 1234 and Catalogue.cost("retail") != 1234, "mods: a good probe merges without touching the active catalogue")
	var bad_recipe := {"folder": "probe", "name": "probe", "version": "1", "author": "x", "rooms": "", "recipes": "[retail]\nhue=\"\"\n", "errors": []}
	var refused := Loader.build([bad_recipe] as Array[Dictionary], ["probe"] as Array[String])
	check.call((refused["mods"] as Array)[0]["loaded"] == false, "mods: a bad recipe refuses the mod")

	# A modded run is marked: the top rank says so.
	var w := Wedding.new()
	var log := Messages.new()
	w._arrived = Wedding.GUESTS
	w._finish(log, 0, false, 0, true)
	check.call(log.entry(0)[3] & Wedding.MODDED_BIT != 0 and w.top_rank(), "mods: the top rank of a modded tower is marked modded")
	var plain := Wedding.new()
	var plain_log := Messages.new()
	plain._arrived = Wedding.GUESTS
	plain._finish(plain_log, 0, false, 0, false)
	check.call(plain_log.entry(0)[3] & Wedding.MODDED_BIT == 0, "mods: a built-in tower's top rank is not marked")

	# Nothing is left active for the tests after this one.
	_off()
	check.call(Catalogue.IDS == built_in and Catalogue.cost("office") == vanilla_office and Catalogue.fingerprint() == 0, "mods: the built-in catalogue is back after the tests")
