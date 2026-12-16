class_name BuildCursor
extends RefCounted
## The keyboard build cursor (#613): a cell (floor number, column) and, for the drag tools, how far the
## gesture is stretched from it. Pure view state with no keys and no nodes, so the keyboard layer
## (build_keys.gd) drives it today and a gamepad can drive the same object later (#628).
## The placement ghost reads it in place of the mouse cell while `engaged`.

const GridScript := preload("res://scripts/sim/grid.gd")
const VC := preload("res://scripts/view/view_consts.gd")

const BIG_STEP := 10  ## Cells moved by a Shift move.

var floor_number: int = 1
var column: int = 0
var extent: int = 0  ## Floors (vertical drag tools) or columns (lobby and floor tools) the gesture is stretched from the cell; may be negative.
var engaged: bool = false  ## True while the keyboard, not the mouse, places the ghost.


func set_cell(floor_value: int, column_value: int) -> void:
	floor_number = floor_value if GridScript.is_valid_floor(floor_value) else 1
	column = clampi(column_value, 0, GridScript.WIDTH_UNITS - 1)
	extent = 0


## Moves by whole floors and columns (floors skip the missing floor 0), clamped to the tower.
## big moves BIG_STEP at a time. The stretch stays as it is, clamped at read.
func move(floors: int, columns: int, big: bool = false) -> void:
	var step := BIG_STEP if big else 1
	var index := clampi(GridScript.floor_to_index(floor_number) + floors * step, 0, GridScript.FLOOR_COUNT - 1)
	floor_number = GridScript.index_to_floor(index)
	column = clampi(column + columns * step, 0, GridScript.WIDTH_UNITS - 1)


## Stretches the gesture by delta units along the tool's axis (vertical for shafts, else sideways).
func stretch(delta: int, vertical: bool) -> void:
	if vertical:
		var index := GridScript.floor_to_index(floor_number)
		var end := clampi(index + extent + delta, 0, GridScript.FLOOR_COUNT - 1)
		extent = end - index
	else:
		extent = clampi(column + extent + delta, 0, GridScript.WIDTH_UNITS - 1) - column


## The cell where the gesture ends: the cell itself with no stretch.
func end_cell(vertical: bool) -> Vector2i:
	if vertical:
		var index := clampi(GridScript.floor_to_index(floor_number) + extent, 0, GridScript.FLOOR_COUNT - 1)
		return Vector2i(GridScript.index_to_floor(index), column)
	return Vector2i(floor_number, clampi(column + extent, 0, GridScript.WIDTH_UNITS - 1))


## World-space pixels of the cell and the stretch, for the camera and the label.
func world_rect(vertical: bool) -> Rect2:
	var a := Rect2(column * VC.CELL_W, VC.floor_to_row(floor_number) * VC.CELL_H, VC.CELL_W, VC.CELL_H)
	var end := end_cell(vertical)
	var b := Rect2(end.y * VC.CELL_W, VC.floor_to_row(end.x) * VC.CELL_H, VC.CELL_W, VC.CELL_H)
	return a.merge(b)


## The cell under a world point, as (floor number, column), clamped to the tower.
static func cell_at_world(world: Vector2) -> Vector2i:
	var row := clampi(floori(world.y / VC.CELL_H), 0, GridScript.FLOOR_COUNT - 1)
	return Vector2i(GridScript.index_to_floor(GridScript.FLOOR_COUNT - 1 - row),
		clampi(floori(world.x / VC.CELL_W), 0, GridScript.WIDTH_UNITS - 1))
