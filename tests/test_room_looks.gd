extends RefCounted
## The look the player picks for a room (#516): SET_LOOK is checked against the catalogue's look count, survives
## save and load, is dropped with its room, a v54 save keeps the look every room had, the view reads the choice
## through RoomRecipes.variant_for, and none of it changes the simulation.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Looks := preload("res://scripts/sim/looks.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const RoomLooks := preload("res://scripts/view/room_looks.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")

const KINDS: Array[String] = ["office", "restaurant", "fast_food", "retail"]
const OLD_COUNTS: Dictionary = {"office": 5, "restaurant": 4, "fast_food": 4, "retail": 4}  ## The looks per kind before v55.


static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	for floor_number in range(3, 10):
		t.floors.fill_span(floor_number, 100, 199)
	return t


## Places the look-bearing kinds, then a condo (one look), side by side on a floor. Returns kind to room id (-1 if refused).
static func _fill(t: TowerSim, floor_number: int) -> Dictionary:
	var kinds: Array[String] = KINDS.duplicate()
	kinds.append("condo")
	var ids: Dictionary = {}
	var x := 100
	for kind: String in kinds:
		var result := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)
		ids[kind] = t.rooms.last_placed if result == 0 else -1
		x += int(Catalogue.field(kind, "width")) + 1
	return ids


static func _send(t: TowerSim, kind: int, args: Array[int]) -> void:
	t.enqueue(Command.make(t.tick + 1, kind, args))
	t.step()


static func _shop(t: TowerSim, not_this: int) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "retail" and id != not_this:
			return id
	return -1


static func run(check: Callable) -> void:
	# The catalogue, the names and the recipes agree on how many looks each kind has.
	var counts_ok := true
	for kind: String in KINDS:
		counts_ok = counts_ok and RoomLooks.NAMES[kind].size() == Catalogue.look_count(kind) and RoomRecipes.variant_count(kind) <= Catalogue.look_count(kind)
	check.call(counts_ok, "looks: every kind's names match the catalogue count, and the recipes hold no more than it")
	check.call(Catalogue.look_count("retail") == 12 and Catalogue.look_count("condo") == 1 and RoomLooks.name_of("retail", 5) == "Monster Trainer Academy", "looks: the shop has 12 looks in the agreed order; a plain kind has one")

	var t := _tower()
	var ids := _fill(t, 3)
	var retail: int = ids["retail"]
	var office: int = ids["office"]
	var condo: int = ids["condo"]
	check.call(retail > 0 and office > 0 and condo > 0 and t.looks.look_of(retail) == -1, "looks: every room placed, and a placed room starts automatic")

	# SET_LOOK: accepted, refused when out of range, for a kind with one look, or for no room.
	_send(t, Command.SET_LOOK, [retail, 7] as Array[int])
	check.call(t.looks.look_of(retail) == 7 and t.last_refusal == 0, "looks: SET_LOOK gives a shop look 7")
	_send(t, Command.SET_LOOK, [retail, 12] as Array[int])
	check.call(t.looks.look_of(retail) == 7 and t.last_refusal == Looks.BAD_LOOK, "looks: a look past the count is refused")
	_send(t, Command.SET_LOOK, [retail, -2] as Array[int])
	check.call(t.looks.look_of(retail) == 7 and t.last_refusal == Looks.BAD_LOOK, "looks: a look below automatic is refused")
	_send(t, Command.SET_LOOK, [office, 5] as Array[int])
	check.call(t.looks.look_of(office) == -1 and t.last_refusal == Looks.BAD_LOOK, "looks: an office has 5 looks, so look 5 is refused")
	_send(t, Command.SET_LOOK, [condo, 0] as Array[int])
	check.call(t.looks.look_of(condo) == -1 and t.last_refusal == Looks.BAD_LOOK, "looks: a kind with one look takes no choice")
	_send(t, Command.SET_LOOK, [999999, 1] as Array[int])
	check.call(t.last_refusal == Looks.BAD_LOOK and t.looks.chosen.size() == 1, "looks: no such room is refused")
	_send(t, Command.SET_LOOK, [retail] as Array[int])
	check.call(t.looks.look_of(retail) == 7, "looks: SET_LOOK with the wrong argument count does nothing")

	# Save and load round trip, and the loaded tower carries on exactly alike.
	_send(t, Command.SET_LOOK, [office, 3] as Array[int])
	var saved := t.save()
	check.call(int(saved["version"]) == TowerSim.SAVE_VERSION and saved["looks"] == [2, office, 3, retail, 7], "looks: the save is the current version and holds the chosen looks")
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(saved) and copy.looks.look_of(retail) == 7 and copy.looks.look_of(office) == 3 and copy.state_hash() == t.state_hash(), "looks: SET_LOOK round-trips through save and load")
	for _n in 50:
		t.step()
		copy.step()
	check.call(copy.state_hash() == t.state_hash(), "looks: the loaded tower goes on exactly like the original")
	var bad := t.save()
	bad["looks"] = [1, office, -4]
	check.call(not TowerSim.new(1, 1).load_state(bad), "looks: a save holding a negative look is refused")
	var stale := t.save()
	stale["looks"] = [2, retail, 7, 999999, 3]
	var stale_copy := TowerSim.new(1, 1)
	check.call(stale_copy.load_state(stale) and stale_copy.looks.chosen.size() == 1 and stale_copy.looks.look_of(retail) == 7, "looks: a look saved for a room that no longer stands is dropped on load")

	# A look is art only: money and people run the same with and without a choice.
	var plain := _tower()
	_fill(plain, 3)
	var picked := _tower()
	var picked_ids := _fill(picked, 3)
	for _n in 300:
		plain.step()
		picked.step()
	_send(picked, Command.SET_LOOK, [picked_ids["retail"], 9] as Array[int])
	plain.step()
	for _n in 600:
		plain.step()
		picked.step()
	check.call(plain.ledger.balance == picked.ledger.balance and plain.people.count() == picked.people.count(), "looks: a chosen look changes no money and no people")

	# The view reads the choice; the sim hash is the same with and without the view touching it.
	RoomRecipes.chosen = {}
	var hash_without := t.state_hash()
	RoomRecipes.chosen = t.looks.chosen
	var shown := RoomRecipes.variant_for("retail", retail)
	var shown_office := RoomRecipes.variant_for("office", office)
	check.call(t.state_hash() == hash_without, "looks: the tower hashes the same with and without the view")
	check.call(shown == (7 if 7 < RoomRecipes.variant_count("retail") else 0), "looks: variant_for returns the chosen shop look, or look 0 while it is undrawn")
	check.call(shown_office == 3, "looks: variant_for returns the chosen office look")
	RoomRecipes.chosen = {}
	var automatic := RoomRecipes.variant_for("office", office)
	check.call(automatic >= 0 and automatic < RoomRecipes.variant_count("office"), "looks: without a choice variant_for is the id hash")

	# A look goes with its room.
	_send(t, Command.BULLDOZE, [3, 100] as Array[int])
	check.call(not t.rooms.has_room(office) and t.looks.look_of(office) == -1, "looks: bulldozing a room drops its look")

	# PLACE_ROOM carries a look for a new shop, and a bad look leaves the shop automatic.
	var s := _tower()
	_send(s, Command.DEBUG_UNLOCK_ALL, [1] as Array[int])  # commands place only what the star rating unlocks
	_send(s, Command.PLACE_ROOM, [Catalogue.IDS.find("retail"), 3, 100, 4] as Array[int])
	var shop := _shop(s, -1)
	check.call(shop != -1 and s.looks.look_of(shop) == 4, "looks: PLACE_ROOM with a fourth arg gives the new shop that look")
	_send(s, Command.PLACE_ROOM, [Catalogue.IDS.find("retail"), 3, 120, 40] as Array[int])
	var second := _shop(s, shop)
	check.call(second != -1 and s.looks.look_of(second) == -1, "looks: a placed shop given an impossible look stays automatic")

	# The build tool: a shop carries the look last picked; other kinds, and no pick, send the plain command.
	var verdict := {"valid": true, "floor": 3, "x": 100}
	var with_look := Ghost.command_for("retail", verdict, 0, "", 6)
	var without := Ghost.command_for("retail", verdict, 0, "", -1)
	var office_cmd := Ghost.command_for("office", verdict, 0, "", 3)
	var lobby_cmd := Ghost.command_for("condo", verdict, 0, "", 3)
	check.call(with_look.args.size() == 4 and with_look.args[3] == 6 and without.args.size() == 3, "looks: the build tool adds the picked look to a shop")
	check.call(office_cmd.args.size() == 4 and office_cmd.args[3] == 3 and lobby_cmd.args.size() == 3, "looks: the build tool adds it to any kind with looks (#525), and to none without")

	# Migration: a v54 save keeps the look every existing room has now (the old hash over the old counts).
	var old_tower := _tower()
	var old_ids := _fill(old_tower, 3)
	for floor_number in range(4, 10):
		_fill(old_tower, floor_number)
	var v54 := old_tower.save()
	v54.erase("looks")
	v54["version"] = 54
	var migrated := Migration.migrate(v54, TowerSim.SAVE_VERSION)
	var loaded := TowerSim.new(1, 1)
	check.call(not migrated.is_empty() and loaded.load_state(v54) and int(v54["version"]) == 54, "looks: a v54 save migrates and loads, and is left as it was")
	var kept := true
	var wanted := 0
	for id in loaded.rooms.room_ids():
		var kind := loaded.rooms.kind_of(id)
		if OLD_COUNTS.has(kind):
			wanted += 1
			var old_look: int = (((id + 1) * 2654435761) >> 11) % int(OLD_COUNTS[kind])
			RoomRecipes.chosen = loaded.looks.chosen
			kept = kept and loaded.looks.look_of(id) == old_look and RoomRecipes.variant_for(kind, id) == old_look
		else:
			kept = kept and loaded.looks.look_of(id) == -1
	RoomRecipes.chosen = {}
	check.call(kept and wanted == 28 and loaded.looks.chosen.size() == wanted, "looks: every existing room keeps the look it had before the shop gained looks (%d rooms)" % wanted)
	check.call(old_ids["retail"] > 0 and loaded.looks.look_of(old_ids["retail"]) in [0, 1, 2, 3], "looks: an old shop keeps one of its four old looks")
