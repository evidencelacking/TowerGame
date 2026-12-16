extends RefCounted
## Shared view constants and world-space helpers. World space is the tower's native pixel space
## (10.2): x grows right from column 0, y grows down from the top of floor 100. A grid cell is
## CELL_W wide and CELL_H tall; the renderer draws at this resolution and the camera zooms by whole
## numbers, so one native pixel is always a whole number of screen pixels.

const CELL_W := 8  ## Native pixels per floor-unit column.
const CELL_H := 32  ## Native pixels per floor.
const FIGURE_W := 6  ## A standing figure, native pixels: about half a floor tall. Every pose derives from this pair.
const FIGURE_H := 16
const SLAB_H := 2  ## The floor slab along the bottom of each floor, inside its CELL_H.
const GridScript := preload("res://scripts/sim/grid.gd")
const LotScript := preload("res://scripts/sim/lot.gd")

## The lot of the tower now on screen (#622): the renderer, camera, map and cursor all read it from here, so none of them
## holds a fixed width or top floor. TowerRenderer.set_tower and main hand it over; Classic until then.
static var lot: LotScript = LotScript.new()


## Makes this the lot every view helper reads. A null lot is Classic.
static func use_lot(for_lot: LotScript) -> void:
	lot = for_lot if for_lot != null else LotScript.new()


## Columns per floor on the running tower's lot.
static func columns() -> int:
	return lot.width


## Floors drawn, basements included.
static func floor_count() -> int:
	return lot.count


## World y of the ground line: the bottom of floor 1, the top of B1.
static func ground_y() -> int:
	return lot.top * CELL_H


## Row index counted from the top: the lot's top floor is row 0, B10 is the last row (no floor 0).
static func floor_to_row(floor_number: int) -> int:
	if floor_number > 0:
		return lot.top - floor_number
	return lot.top - floor_number - 1


## The floor a row shows: the inverse of floor_to_row, or 0 for a row off the lot.
static func row_to_floor(row: int) -> int:
	if row < 0 or row >= lot.count:
		return 0
	return lot.floor_of_row(lot.count - 1 - row)


## Storage index of a floor (B10 is 0), or -1 for floor 0 and floors off the lot. Replaces Grid.floor_to_index.
static func floor_to_index(floor_number: int) -> int:
	return lot.row(floor_number)


## Floor of a storage index, or 0. Replaces Grid.index_to_floor.
static func index_to_floor(index: int) -> int:
	return lot.floor_of_row(index)


## The whole tower in pixels at zoom 1.
static func world_rect() -> Rect2:
	return Rect2(0, 0, lot.width * CELL_W, lot.count * CELL_H)
