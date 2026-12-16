extends RefCounted
## The tower grid. Integers only; see CLAUDE.md.
##
## Floors run B10 to B1 and 1 to the lot's top floor (Lot, #621: 100 on Classic). There is no floor 0:
## floor 1 is the ground and lobby floor (a taller lobby occupies floors 1-2 or 1-3), and B1 is the
## floor just below it. Floors are stored by row (B10 is 0, B1 is 9, floor 1 is 10; see Lot.row). Each
## floor is lot.width cells wide. An occupant (a positive id) holds a contiguous run of cells on one
## floor. Floor-width rules and costs are not here; they belong to the room-building issues (2.x).

const LotScript := preload("res://scripts/sim/lot.gd")
## The Classic lot's limits, for the view until it reads the tower's lot (#622). Sim code reads lot,
## width and the instance methods instead: tests/test_lot.gd fails on these names in scripts/sim.
const FLOOR_MIN := -10  ## B10, the lowest floor on every lot.
const FLOOR_MAX := 100
const FLOOR_COUNT := 110
const WIDTH_UNITS := 400
const EMPTY := 0  ## What cell_at() returns for a free cell.

var lot: LotScript  ## The tower's lot: its width and top floor. Shared with Floors and Rooms, never changed in place.
var width: int = 0  ## Cells per floor (lot.width), kept here because cell_at reads it on every call.
var _top: int = 0  # lot.top, likewise
var _cells := PackedInt32Array()  # lot.count * width occupant ids, EMPTY when free
var _runs: Dictionary = {}  # occupant id -> [floor, start, length]
## Bumps on every place, remove and load, so a cache of what the grid holds can tell it went stale. Derived: not saved or hashed.
var revision: int = 0


## A grid for a lot; none gives Classic.
func _init(for_lot: LotScript = null) -> void:
	lot = for_lot if for_lot != null else LotScript.new()
	width = lot.width
	_top = lot.top
	_cells.resize(lot.count * width)


## True for a floor of this grid's lot.
func is_floor(floor_number: int) -> bool:
	return floor_number >= LotScript.BOTTOM and floor_number <= _top and floor_number != 0


## Classic-lot helpers for the view (#622 moves it to the lot). Sim code uses lot.is_floor and lot.row.
static func is_valid_floor(floor_number: int) -> bool:
	return floor_number >= FLOOR_MIN and floor_number <= FLOOR_MAX and floor_number != 0


## Storage index of a floor number on the Classic lot, or -1 for floor 0 and floors out of range. View only.
static func floor_to_index(floor_number: int) -> int:
	if not is_valid_floor(floor_number):
		return -1
	return floor_number + 10 if floor_number < 0 else floor_number + 9


## Floor number of a Classic storage index, or 0 (not a floor) if the index is out of range. View only.
static func index_to_floor(index: int) -> int:
	if index < 0 or index >= FLOOR_COUNT:
		return 0
	return index - 10 if index < 10 else index - 9


## The occupant id at a cell, or EMPTY. Also EMPTY for an invalid floor or column.
func cell_at(floor_number: int, column: int) -> int:
	if floor_number < LotScript.BOTTOM or floor_number > _top or floor_number == 0 or column < 0 or column >= width:
		return EMPTY
	var index := floor_number + LotScript.BASEMENTS if floor_number < 0 else floor_number + LotScript.BASEMENTS - 1
	return _cells[index * width + column]


## A copy of one floor's occupant ids, width of them (empty for an invalid floor). Read-only: lets a
## view compare a floor with an earlier copy to find what changed.
func row_cells(floor_number: int) -> PackedInt32Array:
	var index := lot.row(floor_number)
	if index < 0:
		return PackedInt32Array()
	return _cells.slice(index * width, (index + 1) * width)


## Places occupant id over length cells starting at column on a floor. Returns false, and
## changes nothing, for an id that is not positive or is already placed, an invalid floor,
## a run outside the width, or any overlap.
func place(id: int, floor_number: int, column: int, length: int) -> bool:
	var index := lot.row(floor_number)
	if id <= EMPTY or _runs.has(id) or index < 0 or length < 1:
		return false
	if column < 0 or column + length > width:
		return false
	var base := index * width + column
	for i in length:
		if _cells[base + i] != EMPTY:
			return false
	for i in length:
		_cells[base + i] = id
	_runs[id] = [floor_number, column, length]
	revision += 1
	return true


## Removes occupant id. Returns false if it is not placed.
func remove(id: int) -> bool:
	if not _runs.has(id):
		return false
	var run: Array = _runs[id]
	var base: int = lot.row(run[0]) * width + run[1]
	for i: int in run[2]:
		_cells[base + i] = EMPTY
	_runs.erase(id)
	revision += 1
	return true


func has_occupant(id: int) -> bool:
	return _runs.has(id)


## [floor, column, length] of a placed occupant, or an empty array.
func run_of(id: int) -> Array[int]:
	var result: Array[int] = []
	if _runs.has(id):
		result.assign(_runs[id])
	return result


func occupant_count() -> int:
	return _runs.size()


## State for hashing and saving: groups of 4 ints (id, floor, column, length), ordered by id
## so the result does not depend on placement history.
func state_ints() -> Array[int]:
	var ids: Array = _runs.keys()
	ids.sort()
	var ints: Array[int] = []
	for id: int in ids:
		var run: Array = _runs[id]
		ints.append_array([id, run[0], run[1], run[2]] as Array[int])
	return ints


## Restores state_ints(). Returns false, changing nothing, if the data is not valid
## (wrong shape, non-integers, or runs that are out of range or overlap).
func load_ints(ints: Array) -> bool:
	if ints.size() % 4 != 0:
		return false
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	var loaded: Variant = get_script().new(lot)
	for i in range(0, ints.size(), 4):
		if not loaded.place(ints[i], ints[i + 1], ints[i + 2], ints[i + 3]):
			return false
	_cells = loaded._cells
	_runs = loaded._runs
	revision += 1
	return true
