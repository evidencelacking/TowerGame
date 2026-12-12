extends RefCounted
## Toolbar tests (2.10): items come from the catalogue, star-locked items are greyed with their
## unlock star, unbuildable ones are greyed with a tooltip, and every M2 item picks its ghost tool.

const Toolbar := preload("res://scripts/view/toolbar.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const TestGhost := preload("res://tests/test_ghost.gd")
const TestRooms := preload("res://tests/test_rooms.gd")
const Command := TowerSim.Command

const M2_ITEMS: Array[String] = ["lobby", "floor", "stairs", "office", "condo", Ghost.BULLDOZE, Ghost.REPLACE]


static func _ids() -> Array[String]:
	var ids: Array[String] = []
	for entry: Array in Toolbar.CATEGORIES:
		for id: String in entry[1]:
			ids.append(id)
	return ids


static func run(check: Callable) -> void:
	# Every catalogue row is in exactly one category, so nothing is hidden.
	var ids := _ids()
	var buildable := 0
	for id: String in CatalogueScript.IDS:
		if CatalogueScript.JOINED_KINDS.has(id) and id != "condo":  # the family condos are made by joining (#321), not picked from the bar
			check.call(ids.count(id) == 0, "%s is not on the toolbar" % id)
			continue
		buildable += 1
		check.call(ids.count(id) == 1, "%s sits in exactly one toolbar category" % id)
	check.call(ids.size() == buildable + 2, "the toolbar holds the catalogue plus bulldoze and replace")

	# At 1 star only star-1 items are enabled; every locked item names its unlock star.
	var ghost := Ghost.new()
	var bar := Toolbar.new()
	bar.bind(ghost)
	check.call(ghost.stars == 1, "fixture: the ghost starts at 1 star")
	for id in ids:
		var state := Toolbar.item_state(id, 1)
		if state["enabled"]:
			check.call(Toolbar.star_of(id) == 1, "%s is enabled at 1 star only if it is a star 1 item" % id)
		if CatalogueScript.has(id) and CatalogueScript.star(id) > 1:
			check.call(not state["enabled"] and state["locked"], "%s is locked at 1 star" % id)
			check.call(("Star %d" % CatalogueScript.star(id)) in state["text"], "%s shows its unlock star" % id)
			check.call(str(CatalogueScript.star(id)) in state["tooltip"], "%s tooltip names its unlock star" % id)
	check.call(not Toolbar.item_state("service_shaft", 1)["enabled"], "a star 2 item is greyed at 1 star")
	check.call(not Toolbar.item_state("hotel_single", 1)["enabled"], "a star 2 room is greyed at 1 star")
	# Fast food (#150) is built now: star 1, enabled, selectable.
	var shop := Toolbar.item_state("fast_food", 1)
	check.call(shop["enabled"] and not shop["locked"], "fast_food is enabled at 1 star")
	check.call(bar.select("fast_food") and ghost.tool == "fast_food", "fast_food can be selected")
	check.call(bar.select("fast_food") and ghost.tool == "", "picking fast_food again turns the tool off")
	check.call(not bar.select("service_shaft") and ghost.tool == "", "a locked item cannot be selected")
	check.call(Toolbar.item_state("movie_theatre", 5)["tooltip"] != "", "an unlocked but unbuilt item still explains itself")

	# Every M2 item can be picked and activates the matching ghost tool.
	for id in M2_ITEMS:
		check.call(Toolbar.item_state(id, 1)["enabled"], "%s is enabled at 1 star" % id)
		check.call(bar.select(id) and ghost.tool == id, "%s selects the matching ghost tool" % id)
		check.call(bar.select(id) and ghost.tool == "", "picking %s again turns the tool off" % id)
	bar.select("condo")
	check.call(ghost.last_room == "condo", "choosing a room tool sets the room replace builds")
	ghost.tower = TowerSim.new(0)
	ghost.tower.stars = 2
	check.call(ghost.stars == 2, "the ghost reads the sim's star rating")
	check.call(Toolbar.item_state("service_shaft", 2)["locked"] == false, "a star 2 item unlocks at 2 stars")

	# The ghost's click sends the matching command for each M2 tool.
	var t := TestGhost._wide()
	TestRooms._room(t, CatalogueScript.IDS.find("office"), 2, 100)
	var cases := [
		["office", 3, 100, Command.PLACE_ROOM], ["floor", 2, 120, Command.BUILD_FLOOR],
		[Ghost.BULLDOZE, 2, 104, Command.BULLDOZE], [Ghost.REPLACE, 2, 104, Command.REPLACE_ROOM],
	]
	for entry: Array in cases:
		var verdict := Ghost.evaluate(t, entry[0], entry[1], entry[2], 1, "condo")
		var command := Ghost.command_for(entry[0], verdict, t.tick, "condo")
		check.call(command != null and command.kind == entry[3] and command.tick == t.tick + 1, "%s click queues its command" % entry[0])
	TestRooms._send(t, Command.BUILD_FLOOR, [2, 110, 119] as Array[int])
	var stairs := Ghost.evaluate(t, "stairs", 1, 112, 1)
	check.call(stairs["valid"] and stairs["height"] == 2, "stairs preview comes from check_place_stairs and spans two floors")
	check.call(Ghost.command_for("stairs", stairs, t.tick).kind == Command.PLACE_STAIRS, "stairs click queues PLACE_STAIRS")
	var replace := Ghost.evaluate(t, Ghost.REPLACE, 2, 104, 1, "condo")
	check.call(replace["valid"] and replace["x"] == 100, "replace previews from the room's left edge")
	check.call(replace["cost"] > 0 and str(replace["text"]).contains("net $"), "the replace ghost shows the net cost")
	var same := Ghost.evaluate(t, Ghost.REPLACE, 2, 104, 1, "office")
	check.call(not same["valid"] and same["text"] == "Already that room", "replace over the same kind is refused with a reason")
	check.call(Ghost.command_for("office", Ghost.evaluate(t, "office", 2, 100, 1), t.tick) == null, "an invalid verdict queues nothing")
	ghost.free()
	bar.free()

	# Look strip (#525): kinds with looks offer Auto plus each name, a pick reaches the ghost, others do not.
	var looks_ghost := Ghost.new()
	var looks_bar := Toolbar.new()
	looks_bar.bind(looks_ghost)
	for kind: String in ["office", "restaurant", "fast_food", "retail"]:
		check.call(Toolbar.has_looks(kind), "%s offers a look strip" % kind)
		check.call(Toolbar.look_labels(kind).size() == RoomLooks.count(kind) + 1 and Toolbar.look_labels(kind)[0] == "Auto", "%s strip is Auto plus each look" % kind)
	check.call(not Toolbar.has_looks("condo") and not Toolbar.has_looks("lobby") and not Toolbar.has_looks(Ghost.BULLDOZE), "a kind with one look, or a tool, has no strip")
	check.call(not looks_bar.pick_look(1), "no look can be picked while no room tool is active")
	looks_ghost.tool = "office"
	check.call(looks_bar.pick_look(2) and looks_ghost.look_for("office") == 2, "picking a look on the strip sets the next office's look")
	check.call(looks_ghost.look_for("retail") == -1 and looks_ghost.look_for("condo") == -1, "the pick is for that kind only")
	check.call(looks_bar.pick_look(-1) and looks_ghost.look_for("office") == -1, "Auto clears the pick")
	check.call(not looks_bar.pick_look(RoomLooks.count("office")), "a look beyond the kind's count is refused")
	looks_ghost.tool = "retail"
	check.call(looks_bar.pick_look(11) and looks_ghost.shop_look == 11 and looks_ghost.look_for("retail") == 11, "a shop pick is the ghost's shop look")
	looks_ghost.free()
	looks_bar.free()

	# The row wraps (found by the 2026-12-12 eye check): at 1920 px a single line ran off the screen, hiding the Overlay,
	# Map, Bulk rent, Graphics and Settings buttons.
	var wrap_ghost := Ghost.new()
	var wrap_bar := Toolbar.new()
	wrap_bar.bind(wrap_ghost)
	wrap_bar._ready()
	var wrap_row: Node = wrap_bar.get_node("Bar").get_child(0)
	check.call(wrap_row is HFlowContainer, "the toolbar row wraps instead of running off a 1920 px screen")
	check.call(wrap_row.find_child("HeatOverlay", true, false) != null and wrap_row.find_child("SettingsButton", true, false) != null, "the wrapped row still holds the overlay and settings buttons")
	wrap_ghost.free()
	wrap_bar.free()

