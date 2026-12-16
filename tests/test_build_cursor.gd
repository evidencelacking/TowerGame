extends RefCounted
## The keyboard build cursor (#613), headless: stepping over the missing floor 0, the tower's edges, the
## stretch of a drag tool, the camera reveal, and the new keys being in the rebindable table.

const VC := preload("res://scripts/view/view_consts.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const Cam := preload("res://scripts/view/tower_camera.gd")


static func run(check: Callable) -> void:
	var c := BuildCursor.new()
	c.set_cell(1, 50)
	c.move(-1, 0)
	check.call(c.floor_number == -1, "down from floor 1 is B1: there is no floor 0")
	c.move(1, 0)
	check.call(c.floor_number == 1, "and up again is floor 1")
	c.move(1, 1, true)
	check.call(c.floor_number == 11 and c.column == 60, "Shift moves 10 floors and 10 columns")
	c.set_cell(100, 399)
	c.move(1, 1)
	check.call(c.floor_number == 100 and c.column == 399, "the cursor stops at the tower's top and right edge")
	c.set_cell(-10, 0)
	c.move(-1, -1, true)
	check.call(c.floor_number == -10 and c.column == 0, "and at B10 and column 0")

	c.set_cell(1, 222)
	c.stretch(2, true)
	check.call(c.end_cell(true) == Vector2i(3, 222), "stretching a shaft two floors ends on floor 3")
	c.stretch(-5, true)
	check.call(c.end_cell(true) == Vector2i(-3, 222), "shrinking past the start runs on below it, over floor 0")
	c.set_cell(1, 200)
	c.stretch(39, false)
	check.call(c.end_cell(false) == Vector2i(1, 239), "stretching a lobby sideways ends 39 columns on")
	c.stretch(1000, false)
	check.call(c.end_cell(false).y == 399, "a stretch stops at the tower's edge")
	c.set_cell(1, 5)
	check.call(c.extent == 0, "a new cell clears the stretch")
	c.set_cell(1, 10)
	c.stretch(3, true)
	var rect := c.world_rect(true)
	check.call(rect.position == Vector2(80, VC.floor_to_row(4) * VC.CELL_H) and rect.size == Vector2(VC.CELL_W, 4 * VC.CELL_H), "the world rectangle spans the stretch")
	check.call(BuildCursor.cell_at_world(Vector2(81, (VC.floor_to_row(7) + 0.5) * VC.CELL_H)) == Vector2i(7, 10), "a world point maps to its cell")

	var view := Vector2(1920, 1080)
	var focus := Vector2(1600, 3000)
	var inside := Rect2(1600, 3000, 8, 32)
	check.call(Cam.reveal_focus(focus, view, 2, inside, 160.0) == focus, "a cursor in view does not move the camera")
	var right := Rect2(1600 + 600, 3000, 8, 32)
	var moved: Vector2 = Cam.reveal_focus(focus, view, 2, right, 160.0)
	check.call(moved.y == focus.y and moved.x > focus.x and right.end.x <= moved.x + 960.0 / 2.0 - 80.0 + 0.01, "a cursor off the right edge pulls the view over, with a margin")
	var below := Rect2(1600, 3000 + 500, 8, 32)
	check.call(Cam.reveal_focus(focus, view, 2, below, 160.0).y > focus.y, "a cursor below the view pulls it down")

	for id: String in ["build_left", "build_right", "build_up", "build_down", "build_place", "build_place_alt", "build_menu", "build_pick_1", "build_pick_10"]:
		check.call(KeyBindings.default_key(id) != KEY_NONE, "%s is in the key table" % id)
	check.call(KeyBindings.default_key("build_pick_%d" % KeyBindings.PICK_COUNT) == KEY_0, "the tenth menu item is the 0 key")
