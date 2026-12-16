extends RefCounted
## The lot (#621): how wide the tower may grow and its top floor. Integers only; see CLAUDE.md.
##
## Chosen when the tower is built (Tower._init) and saved with it; a save from before the lot
## existed loads as Classic. Basements run to B10 on every lot. Grid, Floors and Rooms each hold
## the tower's Lot and read their limits from it, so no sim code reads a fixed width or top floor.
## Our own design (#621, gameplay-reviewed): the presets are tunables, not from the reference.

const CLASSIC := 0  ## 400 wide, B10 to 100: the original game's lot, and the default.
const WIDE := 1  ## 600 wide, B10 to 100.
const TALL := 2  ## 400 wide, B10 to 130.
const GRAND := 3  ## 600 wide, B10 to 130.
const NAMES: Array[String] = ["Classic", "Wide", "Tall", "Grand"]
const WIDTHS: Array[int] = [400, 600, 400, 600]  ## Cells per floor, by preset.
const TOPS: Array[int] = [100, 100, 130, 130]  ## The top floor, by preset.
const BOTTOM := -10  ## B10, the lowest floor on every lot.
const BASEMENTS := 10  ## Floors B1 to B10: floor 1's storage row.
const MAX_WIDTH := 600  ## The widest preset: a key of row * (MAX_WIDTH + 1) + column is unique on every lot.
const SKY_LOBBY_EVERY := 15  ## A sky lobby may go on every 15th floor from 15 (8.1)...
const SKY_LOBBY_ROOM := 10  ## ...up to the highest one at least this many floors below the top.

var id: int = CLASSIC  ## One of the presets above.
var width: int = 0  ## Cells per floor.
var top: int = 0  ## The top floor (the landmark's floor).
var count: int = 0  ## Floors in all, basements included: storage rows 0 to count - 1.
var sky_floors: Array[int] = []  ## Floors a sky lobby may go on, lowest first (Classic 15 to 90, Tall 15 to 120). Read-only.


## An unknown preset builds Classic. The loop ends: level grows by SKY_LOBBY_EVERY each pass and top is fixed.
func _init(lot_id: int = CLASSIC) -> void:
	id = lot_id if is_valid(lot_id) else CLASSIC
	width = WIDTHS[id]
	top = TOPS[id]
	count = BASEMENTS + top
	var level := SKY_LOBBY_EVERY
	while level <= top - SKY_LOBBY_ROOM:
		sky_floors.append(level)
		level += SKY_LOBBY_EVERY


## True on a lot wide enough for a second building (#623): Wide and Grand.
func has_two_towers() -> bool:
	return id == WIDE or id == GRAND


static func is_valid(lot_id: Variant) -> bool:
	return typeof(lot_id) == TYPE_INT and lot_id >= CLASSIC and lot_id <= GRAND


## True for a floor of this lot: B10 to the top, with no floor 0.
func is_floor(floor_number: int) -> bool:
	return floor_number >= BOTTOM and floor_number <= top and floor_number != 0


## Storage row of a floor (B10 is 0, floor 1 is 10), or -1 for floor 0 and floors off this lot.
func row(floor_number: int) -> int:
	if not is_floor(floor_number):
		return -1
	return floor_number + BASEMENTS if floor_number < 0 else floor_number + BASEMENTS - 1


## Floor number of a storage row, or 0 (not a floor) for a row off this lot.
func floor_of_row(index: int) -> int:
	if index < 0 or index >= count:
		return 0
	return index - BASEMENTS if index < BASEMENTS else index - BASEMENTS + 1


## A floor's height above B10 with no gap at floor 0 (B10 is 0, B1 is 9, floor 1 is 10), the same on every lot.
## For distances between floors that exist: it does not check the floor is on the lot.
static func level_of(floor_number: int) -> int:
	return floor_number + BASEMENTS if floor_number < 0 else floor_number + BASEMENTS - 1


## The floor above, or 0 when there is none (the top floor or above; there is no floor 0).
func above(floor_number: int) -> int:
	if floor_number == -1:
		return 1
	if floor_number >= top:
		return 0
	return floor_number + 1


## The floor below, or 0 when there is none (B10 or below). B1 is under floor 1; basements run down.
func below(floor_number: int) -> int:
	if floor_number == 1:
		return -1
	if floor_number <= BOTTOM:
		return 0
	return floor_number - 1


## True when floor_number is one a sky lobby may go on.
func is_sky_floor(floor_number: int) -> bool:
	return sky_floors.has(floor_number)


func label() -> String:
	return NAMES[id]
