extends RefCounted
## The arithmetic of a photo (#585): which part of the world, at what zoom, cut into screen-sized tiles, stitched back
## together and capped at 8192 px on the long side. Pure functions, so tests need no window.

const VC := preload("res://scripts/view/view_consts.gd")
const SynergyLook := preload("res://scripts/view/synergy_look.gd")
const RendererScript := preload("res://scripts/view/tower_renderer.gd")

const CAP := 8192  ## Longest side of a saved picture, pixels.
const ZOOMS: Array[int] = [1, 2, 4, 6]  ## No 3: Detailed draws it at a blurry 1.5 (TowerCamera.allowed).
const MARGIN_SIDE := 6 * VC.CELL_W
const MARGIN_TOP := 3 * VC.CELL_H
const MARGIN_GROUND := 20


## The world rectangle (native px) a photo of the tower shows: every room, a margin of sky and the ground line.
static func region_of(tower: Object) -> Rect2i:
	var world := Rect2i(VC.world_rect())
	var ground_y: int = VC.GridScript.FLOOR_MAX * VC.CELL_H
	var found := false
	var box := Rect2i()
	for id: int in tower.rooms.room_ids():
		if not tower.grid.has_occupant(id):
			continue
		var rect := SynergyLook.rect_of(tower.grid.run_of(id))
		box = rect if not found else box.merge(rect)
		found = true
	var built: Dictionary = RendererScript.scene_extents(tower.floors)  # every built floor, shaft and the lobby, rooms or not
	if int(built["top"]) > 0:
		var floors_box := Rect2i(int(built["left"]) * VC.CELL_W, VC.floor_to_row(int(built["top"])) * VC.CELL_H, (int(built["right"]) - int(built["left"]) + 1) * VC.CELL_W, VC.CELL_H)
		box = floors_box if not found else box.merge(floors_box)
		found = true
	if not found:  # an empty tower: the lobby's neighbourhood
		var mid := world.size.x / 2
		box = Rect2i(mid - 50 * VC.CELL_W, ground_y - 6 * VC.CELL_H, 100 * VC.CELL_W, 6 * VC.CELL_H)
	var bottom: int = maxi(box.end.y, ground_y + MARGIN_GROUND)
	box = Rect2i(box.position.x - MARGIN_SIDE, box.position.y - MARGIN_TOP, box.size.x + 2 * MARGIN_SIDE, bottom - box.position.y + MARGIN_TOP)
	return box.intersection(world)


## The largest zoom in ZOOMS not above `wanted` whose picture keeps its long side within the cap (at least 1).
static func fit_zoom(region_size: Vector2i, wanted: int) -> int:
	var best := 1
	for z: int in ZOOMS:
		if z <= wanted and maxi(region_size.x, region_size.y) * z <= CAP:
			best = z
	return best


## `size` scaled down, keeping its shape, until the long side is at most `cap`. Never scaled up.
static func capped(size: Vector2i, cap: int = CAP) -> Vector2i:
	var long_side := maxi(size.x, size.y)
	if long_side <= cap:
		return size
	return Vector2i(maxi(size.x * cap / long_side, 1), maxi(size.y * cap / long_side, 1))


## The picture's pixel rectangles, each at most `tile` big, row by row, covering `out` exactly with no overlap.
## Every step moves by a whole tile of at least one pixel, so both loops end; an empty tile or picture gives none.
static func tiles(out: Vector2i, tile: Vector2i) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	if tile.x < 1 or tile.y < 1:
		return found
	var y := 0
	while y < out.y:
		var x := 0
		while x < out.x:
			found.append(Rect2i(x, y, mini(tile.x, out.x - x), mini(tile.y, out.y - y)))
			x += tile.x
		y += tile.y
	return found


## The world point the camera must centre on so the screen's top-left shows tile `rect` of a picture at `zoom`.
static func camera_for(region: Rect2i, rect: Rect2i, view_px: Vector2i, zoom: int) -> Vector2:
	return Vector2(region.position) + (Vector2(rect.position) + Vector2(view_px) * 0.5) / float(zoom)


## Joins the cut pieces, [{"rect": Rect2i, "image": Image}], into one image of `out`, then scales it down to the cap.
static func stitch(out: Vector2i, parts: Array) -> Image:
	var image := Image.create(out.x, out.y, false, Image.FORMAT_RGBA8)
	for part: Dictionary in parts:
		var piece: Image = part["image"]
		var rect: Rect2i = part["rect"]
		image.blit_rect(piece, Rect2i(Vector2i.ZERO, rect.size), rect.position)
	var size := capped(out)
	if size != out:
		image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	return image
