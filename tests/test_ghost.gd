extends RefCounted
## Placement ghost tests (2.5): each refusal reason has its own wording, costs include the floor
## bought under a room, and every non-removable catalogue row shows the permanent warning.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const Harness := preload("res://tests/harness.gd")
const TestRooms := preload("res://tests/test_rooms.gd")
const FALLBACK := "Cannot build here"


## A tower with a ground lobby at columns 100 to 131.
static func _wide() -> TowerSim:
	var tower := TowerSim.new(1, 2000000)
	TestRooms._send(tower, Command.BUILD_LOBBY, [1, 100, 131, 1] as Array[int])
	return tower


static func _ints(values: Array) -> Array[int]:
	var out: Array[int] = []
	out.assign(values)
	return out


static func _kind(id: String) -> int:
	return CatalogueScript.IDS.find(id)


static func _text(t: TowerSim, tool_id: String, floor_number: int, x: int, stars: int = 5) -> String:
	return Ghost.evaluate(t, tool_id, floor_number, x, stars)["text"]


## A 3-floor lobby is previewed, costed, noted and built through the ghost's own command path.
static func _run_lobby_height(check: Callable) -> void:
	var t := TowerSim.new(1, 2000000)
	var one := Ghost.evaluate(t, "lobby", 1, 131, 1, "", {"start_column": 100})
	var tall := Ghost.evaluate(t, "lobby", 1, 131, 1, "", {"start_column": 100, "lobby_height": 3})
	check.call(tall["valid"] and tall["height"] == 3, "a 3-floor lobby ghost is valid and previews its height")
	check.call(tall["cost"] > one["cost"] and tall["note"] == "Lobby, 3 floors", "the tall lobby costs more and the note shows the height")
	Harness.queue_all(t, Ghost.commands_for("lobby", tall, t.tick))
	t.step()
	var want: Array[int] = [100, 131, 3]
	check.call(t.floors.lobby_span() == want,"the ghost command builds a 3-floor lobby")
	var widen := Ghost.evaluate(t, "lobby", 1, 140, 1, "", {"start_column": 132, "lobby_height": 1})
	check.call(widen["height"] == 3, "widening keeps the lobby's own height")


## Sticky placement (#381): an office (9 wide) hovered near one at 100 to 108 on floor 2.
static func _run_sticky(check: Callable) -> void:
	var t := _wide()
	TestRooms._room(t, _kind("office"), 2, 100)
	var ghost := Ghost.new()
	ghost.tower = t
	ghost.tool = "office"
	ghost.stars = 5
	var one := ghost.hover(2, 114)  ## x_left 110: one empty unit (109) beside the room.
	check.call(one["x"] == 109 and one["valid"], "a 1-unit gap snaps flush to the left neighbour")
	var two := ghost.hover(2, 115)
	check.call(two["x"] == 109, "a 2-unit gap snaps flush")
	var three := ghost.hover(2, 116)
	check.call(three["x"] == 112, "a 3-unit gap does not snap")
	ghost.free_place = true
	check.call(ghost.hover(2, 114)["x"] == 110, "holding the free-place modifier disables snapping")
	ghost.free_place = false
	check.call(ghost.hover(2, 114)["x"] == 109, "releasing the modifier snaps again")
	# Right edge: a neighbour at 120 to 128 with the cursor to its left.
	var solo := _wide()
	TestRooms._room(solo, _kind("office"), 2, 120)
	check.call(Ghost.snap_x(solo, "office", 2, 110, 5) == 111, "a 1-unit gap snaps to the right neighbour")
	check.call(Ghost.snap_x(solo, "office", 2, 108, 5) == 108, "a 3-unit gap on the right does not snap")
	# Nearer edge wins: gap 2 on the left, gap 1 on the right.
	var both := _wide()
	TestRooms._room(both, _kind("office"), 2, 100)
	TestRooms._room(both, _kind("office"), 2, 121)
	check.call(Ghost.snap_x(both, "office", 2, 111, 5) == 112, "the nearer neighbour edge wins")
	# An invalid snap falls back to the cursor position.
	var gapped := _wide()
	TestRooms._room(gapped, _kind("office"), 2, 100)
	TestRooms._room(gapped, _kind("office"), 2, 110)
	TestRooms._room(gapped, _kind("office"), 3, 100)
	check.call(Ghost.evaluate(gapped, "office", 3, 110, 5)["valid"], "fixture: the cursor spot rests on the room below")
	check.call(not Ghost.evaluate(gapped, "office", 3, 109, 5)["valid"], "fixture: the snapped spot hangs over the empty unit below")
	check.call(Ghost.snap_x(gapped, "office", 3, 110, 5) == 110, "an invalid snap falls back to the cursor position")
	# Other tools are untouched.
	check.call(Ghost.snap_x(t, "stairs", 2, 110, 5) == 110, "stairs do not snap")
	check.call(Ghost.snap_x(t, "lobby", 2, 110, 5) == 110, "the lobby does not snap")
	ghost.free()


static func run(check: Callable) -> void:
	_run_lobby_height(check)
	_run_spans(check)
	_run_sticky(check)
	var t := _wide()
	check.call(t.floors.has_lobby(), "fixture: the lobby is built")
	# Valid: cost includes the floor bought under the room (9 units at 500 on top of 40000).
	var ok := Ghost.evaluate(t, "office", 2, 100, 1)
	check.call(ok["valid"] and ok["text"] == "", "an office on the lobby is a valid ghost")
	check.call(ok["cost"] == 40000 + 9 * 500, "the ghost cost includes the floor under the room")
	check.call(Ghost.lines_for("office", ok)[0] == "Office: $44500", "the label shows the total cost")
	check.call(ok["width"] == 9 and ok["x"] == 100, "the ghost footprint is the catalogue width at the snapped column")

	# One refusal reason each, worded by us.
	check.call(_text(t, "office", 2, 125) == "Too wide for the floor below", "an overhanging room reads as too wide")
	check.call(not Ghost.evaluate(t, "office", 2, 125, 1)["valid"], "an overhanging office is invalid")
	check.call(Ghost.evaluate(t, "floor", 2, 140, 5, "", {"start_column": 125})["text"] == "Too wide for the floor below", "a wide floor span reads as too wide")
	check.call(_text(t, "office", -1, 100) == "Above ground only", "below ground reads as above ground only")
	check.call(_text(t, "service_shaft", 2, 100, 1) == "Needs 2 stars", "a locked room reads as star locked")
	check.call(not Ghost.evaluate(t, "service_shaft", 2, 100, 1)["valid"], "a star-locked ghost is invalid")
	check.call(Ghost.reason_text("rooms", RoomsScript.OFF_TOWER) == "Runs off the tower's edge", "off the tower reads as off the edge")
	check.call(_text(t, "office", 1, 100) == "Floor 1 takes only food and shops beside the lobby", "an office on floor 1 reads as the lobby floor")
	check.call(_text(t, "office", 2, 20) == "Nothing below to rest on", "no floor below reads as nothing below")
	check.call(_text(t, "lobby", 1, 100) == "Already built", "a lobby tap inside the lobby reads as already built")
	check.call(_text(t, "lobby", 1, 300) == "Must touch the existing lobby", "a separate second lobby reads as gapped")

	# Overlap, shaft, money.
	TestRooms._room(t, _kind("office"), 2, 100)
	check.call(_text(t, "office", 2, 100) == "Overlaps another room", "a room over a room reads as overlap")
	check.call(_text(t, "office", 2, 104) == "Overlaps another room", "a partial overlap reads as overlap")
	check.call(t.floors.mark_shaft(3, 105), "fixture: a shaft cell is marked on floor 3")
	var poor := _wide()
	TestRooms._send(poor, Command.PURCHASE, [poor.ledger.balance - 1000, 1] as Array[int])
	var broke := Ghost.evaluate(poor, "office", 2, 100, 1)
	check.call(not broke["valid"] and broke["text"] == "Not enough money", "an unaffordable build reads as not enough money")

	# Every table entry has its own wording, never the generic fallback.
	for code: int in Ghost.ROOM_TEXT:
		check.call(Ghost.reason_text("rooms", code) != FALLBACK, "room code %d has its own wording" % code)
	for code: int in Ghost.FLOOR_TEXT:
		check.call(Ghost.reason_text("floors", code) != FALLBACK, "floor code %d has its own wording" % code)
	for code: int in Ghost.BULLDOZE_TEXT:
		check.call(Ghost.reason_text("bulldoze", code) != FALLBACK, "bulldoze code %d has its own wording" % code)
	check.call(Ghost.reason_text("rooms", 9999) == FALLBACK, "an unknown code falls back to the generic wording")

	# Bulldoze: names what goes, or why it cannot.
	var dozer := Ghost.evaluate(t, Ghost.BULLDOZE, 2, 104, 1)
	check.call(dozer["valid"] and dozer["x"] == 100 and dozer["width"] == 9, "bulldoze highlights the whole room")
	check.call("office" in dozer["text"], "bulldoze names the room it would remove")
	var lobby_hit := Ghost.evaluate(t, Ghost.BULLDOZE, 1, 104, 1)
	check.call(not lobby_hit["valid"] and lobby_hit["text"] == Ghost.reason_text("bulldoze", RoomsScript.PERMANENT), "bulldoze refuses the lobby with a reason")
	check.call(Ghost.evaluate(t, Ghost.BULLDOZE, 5, 5, 1)["text"] == "Nothing to remove here", "bulldoze on empty ground says nothing there")

	# The permanent warning shows for exactly the catalogue rows that are not removable.
	var permanent_rows := 0
	for id: String in CatalogueScript.IDS:
		var lines := Ghost.lines_for(id, Ghost.evaluate(t, id, 2, 100, 5))
		var removable: bool = CatalogueScript.field(id, "removable")
		check.call((Ghost.PERMANENT_TEXT in lines) == (not removable), "%s: permanent warning matches removable" % id)
		if not removable:
			permanent_rows += 1
	check.call(permanent_rows >= 6, "the catalogue has at least the six permanent rows (the loop covers any more)")


## Lobby and floor are dragged to any width (#127): N units cost N times the catalogue price.
static func _run_spans(check: Callable) -> void:
	var lobby_unit: int = CatalogueScript.cost("lobby") + CatalogueScript.FLOOR_COST_PER_UNIT
	var ghost := Ghost.new()
	ghost.set_tower(TowerSim.new(1, 2000000))
	var t := ghost.tower
	ghost.set_tool("lobby")
	check.call(ghost.press(1, 50) and ghost._drag.active, "pressing with the lobby tool starts a drag")
	var live := ghost.hover(1, 76)
	check.call(live["valid"] and live["x"] == 50 and live["width"] == 27 and live["cost"] == 27 * lobby_unit, "the lobby ghost spans the drag at the catalogue cost per unit")
	check.call("27 units" in Ghost.lines_for("lobby", live) and "Lobby: $%d" % (27 * lobby_unit) in Ghost.lines_for("lobby", live), "the label shows the span and the total")
	check.call(ghost.hover(3, 76)["floor"] == 1, "a sideways drag stays on its floor")
	check.call(ghost.release(1, 76), "releasing queues the lobby")
	check.call(t._queue.size() == 1 and t._queue[0].kind == Command.BUILD_LOBBY and t._queue[0].args == _ints([1, 50, 76, 1]), "one command carries x_start and x_end")
	var before := t.ledger.balance
	t.step()
	check.call(before - t.ledger.balance == 27 * lobby_unit and t.floors.has_floor(1, 50) and t.floors.has_floor(1, 76) and not t.floors.has_floor(1, 77), "a 27-unit drag builds exactly 27 units")
	# Backwards drag, one-unit drag, and a plain click.
	var back := TowerSim.new(1, 2000000)
	ghost.set_tower(back)
	ghost.set_tool("lobby")
	ghost.press(1, 90)
	check.call(ghost.release(1, 80) and back._queue[0].args == _ints([1, 80, 90, 1]), "dragging left builds the same span")
	var tiny := TowerSim.new(1, 2000000)
	ghost.set_tower(tiny)
	ghost.set_tool("lobby")
	ghost.press(1, 10)
	check.call(ghost.release(1, 10) and tiny._queue[0].args == _ints([1, 10, 10, 1]), "a 1-unit drag works")
	tiny.step()
	check.call(tiny.ledger.balance == 2000000 - lobby_unit and tiny.floors.has_floor(1, 10), "a 1-unit lobby costs one unit")
	# Past the tower edge clamps to the edge (#181) and shows the clamped span.
	ghost.set_tower(TowerSim.new(1, 2000000))
	ghost.set_tool("lobby")
	ghost.press(1, 390)
	var edge := ghost.hover(1, 400)
	check.call(edge["valid"] and edge["x"] == 390 and edge["width"] == 10, "a drag past the tower edge clamps to the edge")
	check.call(ghost.release(1, 400) and ghost.tower._queue[0].args == _ints([1, 390, 399, 1]), "the clamped drag queues the clamped span")
	# Floors: N units at the floor price; a gap or overhang below refuses.
	var tower := _wide()
	ghost.set_tower(tower)
	ghost.set_tool("floor")
	ghost.press(2, 105)
	var floor_drag := ghost.hover(2, 114)
	check.call(floor_drag["valid"] and floor_drag["width"] == 10 and floor_drag["cost"] == 10 * CatalogueScript.FLOOR_COST_PER_UNIT, "the floor ghost costs the floor price per unit")
	check.call(ghost.release(2, 114), "releasing queues the floor")
	tower.step()
	check.call(tower.floors.has_floor(2, 105) and tower.floors.has_floor(2, 114) and not tower.floors.has_floor(2, 115) and not tower.floors.has_floor(2, 104), "a 10-unit floor drag builds exactly 10 units")
	ghost.press(2, 125)
	var over_gap := ghost.hover(2, 140)
	check.call(not over_gap["valid"] and over_gap["text"] == "Too wide for the floor below", "a floor drag hanging past the floor below is refused with a reason")
	ghost.set_tool("")
	ghost.free()
