class_name Floors
extends RefCounted
## Built floor units. Integers only; see CLAUDE.md.
##
## A floor unit is one cell of floor slab on one floor. Rooms (2.4) sit on top of floor units
## and buy missing ones. Floors are never removed. Spans are inclusive: x_start to x_end.
## Support rule: floor 1 sits on the ground. A floor above ground needs a floor unit directly
## below each new unit (floor 2 needs floor 1, and so on). UNVERIFIED: the reference is silent
## on basements, so each basement unit mirrors the rule and needs a unit directly above it
## (B1 needs floor 1, B2 needs B1, and so on).
## Shafts do not exist yet: mark_shaft() is the hook #10 will call. A shaft cell takes no floor.
## Ground lobby (2.2): build_lobby() builds floors 1 to its height as floor units flagged LOBBY.
## Those cells are taken, so a floor or room cannot be built on them (OCCUPIED_BY_LOBBY). The
## lobby's width caps everything above it through the no-wider-than-below rule. Floors built
## before the lobby are not capped (UNVERIFIED: the reference does not say).

const GridScript := preload("res://scripts/sim/grid.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")

## Result codes. OK and SHORT_OF_FUNDS match Ledger's, so Tower.last_refusal reads the same.
const OK := 0
const SHORT_OF_FUNDS := 1
const BAD_FLOOR := 10  ## Not a real floor number.
const BAD_SPAN := 11  ## Ends before it starts, or runs off the tower's width.
const NOTHING_BELOW := 12  ## No new unit of the span has a floor to rest on.
const WIDER_THAN_BELOW := 13  ## Some units rest on a floor, others hang past it.
const OVER_SHAFT := 14  ## The span crosses a shaft cell.
const ALREADY_BUILT := 15  ## Every unit in the span is already a floor.
const OCCUPIED_BY_LOBBY := 16  ## The span crosses a cell the ground lobby occupies.
const LOBBY_BAD_FLOOR := 17  ## The ground lobby goes on floor 1 only.
const LOBBY_BAD_HEIGHT := 18  ## The ground lobby is 1, 2 or 3 floors tall.
const LOBBY_EXISTS := 19  ## (Unused since #181: the lobby can be widened.)
const LOBBY_GAPPED := 20  ## The drag does not touch the existing ground lobby.
const SKY_NEEDS_LOBBY := 21  ## A sky lobby needs the ground lobby first.
const SKY_WIDER_THAN_LOBBY := 22  ## A sky lobby is no wider than the ground lobby.
const SKY_OCCUPIED := 23  ## A room already stands on the sky lobby floor there.
const LOBBY_OVER_ROOM := 24  ## The ground lobby drag crosses a room (a shop beside the lobby, #549).
const TOO_MANY_BUILDINGS := 25  ## A lot holds at most MAX_BUILDINGS ground lobbies (#623).
const GAP_TOO_NARROW := 26  ## The lobby would leave less than TOWER_GAP clear ground between two buildings (#623).
const BUILDING_TOO_NARROW := 27  ## A building would be narrower than MIN_BUILDING_WIDTH at its lobby (#623).
const GAP_NOT_OPEN := 28  ## Something stands on floor 1 between where the two lobbies would be (#623).
const IN_GAP := 29  ## The span is in the open ground between two buildings: nothing goes there on floor 1 or above (#623).
const BRIDGE_NEEDS_STARS := 30  ## A sky bridge unlocks at the star rating in its catalogue row (#624).
const BRIDGE_NEEDS_TWO_TOWERS := 31  ## A sky bridge joins two buildings, so it needs two ground lobbies (#624).
const BRIDGE_BAD_FLOOR := 32  ## A sky bridge goes on a sky-lobby floor (15, 30, ...), never floor 1 (#624).
const BRIDGE_NEEDS_SKY_LOBBIES := 33  ## Both buildings need a sky lobby on that floor (#624).
const BRIDGE_NEEDS_ENDS := 34  ## Both buildings need a built floor right at the gap's edge on that floor (#624).
const BRIDGE_LIMIT := 35  ## A lot holds MAX_BRIDGES sky bridges at most (#624).
const BRIDGE_EXISTS := 36  ## There is a bridge on that floor already (#624).
const BRIDGE_ABOVE := 37  ## A ground lobby may not grow into the gap while a sky bridge stands over it (#624).
const NO_BRIDGE := 38  ## No sky bridge there to remove (#624).

## Two towers on one lot (#623, our own design; the original had one). All tunables.
const TOWER_GAP := 24  ## Clear columns between two buildings' lobbies, at least.
const MIN_BUILDING_WIDTH := 100  ## Columns a building's lobby is at least wide, for a second building to be allowed.
const MAX_BUILDINGS := 2  ## Ground lobbies on one lot.
## Sky bridges (#624, our own design). Price, upkeep, star and the cap are the "sky_bridge" catalogue row; MAX_BRIDGES is its limit.
const BRIDGE_KIND := "sky_bridge"

const BUILT := 1  # cell flag bits
const SHAFT := 2
const LOBBY := 4  # the ground lobby occupies the cell (it is also BUILT)
const BRIDGE := 8  # a sky bridge occupies the cell of the open gap (it is also BUILT) (#624)
const LOBBY_MAX_HEIGHT := 3
## The floors a sky lobby may go on (8.1) are the lot's sky_floors: every 15 from 15 (Lot). Floor 1 is the ground lobby.

## Bumps on every change, so the view knows when to redraw. Not saved or hashed.
## Percent of every build price (difficulty, #639). Not saved: Tower sets it.
var build_pct: int = 100
var revision: int = 0
## The tower's lot (#621): width and top floor. Set before anything is built (set_lot); never changed in place.
var lot: LotScript
var _width: int = 0  # lot.width, read on every cell lookup
var _top: int = 0  # lot.top, likewise
var _flags := PackedByteArray()  # lot.count * lot.width flag bytes
var _counts: Dictionary = {}  # floor -> span_counts, valid while _counts_revision == revision
var _counts_revision: int = -1
var _lobby_floors: Dictionary = {}  # floor -> true, valid while _lobby_revision == revision
var _lobby_revision: int = -1
var _spans: Array = []  # lobby_spans(), valid while _spans_revision == revision
var _spans_revision: int = -1


## Floors for a lot; none gives Classic.
func _init(for_lot: LotScript = null) -> void:
	set_lot(for_lot if for_lot != null else LotScript.new())


## Sets the lot and clears every floor unit: for a tower being built or loaded, never mid-game.
func set_lot(for_lot: LotScript) -> void:
	lot = for_lot
	_width = lot.width
	_top = lot.top
	_flags = PackedByteArray()
	_flags.resize(lot.count * _width)
	revision += 1


## True for a floor of the lot.
func is_floor(floor_number: int) -> bool:
	return floor_number >= LotScript.BOTTOM and floor_number <= _top and floor_number != 0


func has_floor(floor_number: int, column: int) -> bool:
	return _has(floor_number, column, BUILT)


func has_shaft(floor_number: int, column: int) -> bool:
	return _has(floor_number, column, SHAFT)


## Hook for shafts (#10): marks a cell as shaft (or clears it). False for an invalid cell.
func mark_shaft(floor_number: int, column: int, on: bool = true) -> bool:
	var index := _cell_index(floor_number, column)
	if index < 0:
		return false
	if on:
		_flags[index] = _flags[index] | SHAFT
		revision += 1
	else:
		_flags[index] = _flags[index] & ~SHAFT
		revision += 1
	return true


## Floor units built across the whole tower.
func unit_count() -> int:
	var total := 0
	for value in _flags:
		total += value & BUILT
	return total


## Checks a span without changing anything. Returns {"reason": code, "new_units": n, "cost": $}.
## reason is OK when the span can be built (funds are checked by build_span). The ghost (#13)
## and rooms (#12) use this to preview.
func check_span(floor_number: int, x_start: int, x_end: int) -> Dictionary:
	var result := {"reason": OK, "new_units": 0, "cost": 0}
	if not is_floor(floor_number):
		result["reason"] = BAD_FLOOR
		return result
	if x_end < x_start or x_start < 0 or x_end >= _width:
		result["reason"] = BAD_SPAN
		return result
	if floor_number > 0 and gap_overlaps(x_start, x_end):
		result["reason"] = IN_GAP
		return result
	var new_units := 0
	var supported := 0
	for column in range(x_start, x_end + 1):
		if _has(floor_number, column, LOBBY):
			result["reason"] = OCCUPIED_BY_LOBBY
			return result
		if has_floor(floor_number, column):
			continue
		new_units += 1
		if _is_supported(floor_number, column):
			supported += 1
	if new_units == 0:
		result["reason"] = ALREADY_BUILT
	elif supported == 0:
		result["reason"] = NOTHING_BELOW
	elif supported < new_units:
		result["reason"] = WIDER_THAN_BELOW
	result["new_units"] = new_units
	result["cost"] = new_units * CatalogueScript.FLOOR_COST_PER_UNIT * build_pct / 100
	return result


## Builds a span, charging the ledger only for new units. Returns OK or a reason code, and
## changes nothing on a refusal. The ledger line's ref is the floor number.
func build_span(ledger: LedgerScript, at_tick: int, floor_number: int, x_start: int, x_end: int) -> int:
	var checked := check_span(floor_number, x_start, x_end)
	if checked["reason"] != OK:
		return checked["reason"]
	if ledger.charge(at_tick, checked["cost"], floor_number) != LedgerScript.OK:
		return SHORT_OF_FUNDS
	for column in range(x_start, x_end + 1):
		var index := _cell_index(floor_number, column)
		_flags[index] = _flags[index] | BUILT
	revision += 1
	return OK


## Builds the units of a span that are not yet floor, free of charge. The caller (a room, #12)
## has already checked support and charged. Cells with a shaft or lobby are left alone.
func fill_span(floor_number: int, x_start: int, x_end: int) -> void:
	for column in range(x_start, x_end + 1):
		var index := _cell_index(floor_number, column)
		if index >= 0 and (_flags[index] & (SHAFT | LOBBY)) == 0:
			_flags[index] = _flags[index] | BUILT
	revision += 1


## True when the ground lobby occupies this cell.
func has_lobby_at(floor_number: int, column: int) -> bool:
	return _has(floor_number, column, LOBBY)


## Running counts along a floor: [unbuilt, lobby (a ground or sky lobby cell, or a sky bridge cell: walking over any resets the stairs count, #624)], each lot.width + 1 long, entry c counting the
## cells before column c. "Is every cell from a to b built" and "is any a lobby" are then two
## subtractions (route finding asks this for many pairs). Cached until the floors next change.
func span_counts(floor_number: int) -> Array:
	if _counts_revision != revision:
		_counts.clear()
		_counts_revision = revision
	if not _counts.has(floor_number):
		var unbuilt := PackedInt32Array()
		var lobbies := PackedInt32Array()
		unbuilt.resize(_width + 1)
		lobbies.resize(_width + 1)
		for column in _width:
			unbuilt[column + 1] = unbuilt[column] + (0 if has_floor(floor_number, column) else 1)
			lobbies[column + 1] = lobbies[column] + (1 if _has(floor_number, column, LOBBY | BRIDGE) else 0)
		_counts[floor_number] = [unbuilt, lobbies]
	return _counts[floor_number]


## True when floor_number is a lobby floor, where trips may change elevators and where the stair and
## escalator counts reset: the ground lobby's floors, or a sky lobby floor with a lobby cell on it.
## Cached until the floors next change.
func is_lobby_floor(floor_number: int) -> bool:
	if _lobby_revision != revision:
		_lobby_floors.clear()
		_lobby_revision = revision
		for span: Array in lobby_spans():
			for level in range(1, span[2] + 1):
				_lobby_floors[level] = true
		for sky in lot.sky_floors:
			for column in _width:
				if has_lobby_at(sky, column):
					_lobby_floors[sky] = true
					break
	return _lobby_floors.has(floor_number)


## True when floor_number is one a sky lobby may go on (the lot's sky_floors).
func is_sky_floor(floor_number: int) -> bool:
	return lot.is_sky_floor(floor_number)


## True once a ground lobby is built.
func has_lobby() -> bool:
	return not lobby_spans().is_empty()


## The first (leftmost) ground lobby as [x_start, x_end, height], or empty when there is none. On a one-tower lot it is
## the lobby; code that must serve both towers reads lobby_spans(), entry_x_for() or building_of() instead.
func lobby_span() -> Array[int]:
	var spans := lobby_spans()
	if spans.is_empty():
		var none: Array[int] = []
		return none
	return spans[0]


## Every ground lobby, left to right, each [x_start, x_end, height] (#623): one run of lobby cells on floor 1 each.
## All share the first one's height. Cached until the floors next change; callers must not change what it returns.
func lobby_spans() -> Array:
	if _spans_revision == revision:
		return _spans
	_spans_revision = revision
	_spans = []
	var base := lot.row(1) * _width
	var start := -1
	for column in _width + 1:
		var on := column < _width and (_flags[base + column] & LOBBY) != 0
		if on and start < 0:
			start = column
		elif not on and start >= 0:
			var span: Array[int] = [start, column - 1, 1]
			for floor_number in range(2, LOBBY_MAX_HEIGHT + 1):
				if _has(floor_number, start, LOBBY):
					span[2] = floor_number
			_spans.append(span)
			start = -1
	return _spans


## The open ground between the two buildings as [first, last] columns, or empty with fewer than two lobbies (#623).
## Floor 1 and above are kept clear there; basements may span it.
func gap_range() -> Array[int]:
	var spans := lobby_spans()
	var gap: Array[int] = []
	if spans.size() >= 2:
		gap = [spans[0][1] + 1, spans[1][0] - 1] as Array[int]
	return gap


## True when any column of x_start to x_end is open ground between the buildings.
func gap_overlaps(x_start: int, x_end: int) -> bool:
	var gap := gap_range()
	return not gap.is_empty() and x_start <= gap[1] and x_end >= gap[0]


## The floors that carry a sky bridge, lowest first (#624). Read from the cells: a bridge is the gap's columns on one floor
## flagged BRIDGE, so nothing about it is saved apart from the floors themselves.
func bridge_floors() -> Array[int]:
	var out: Array[int] = []
	var gap := gap_range()
	if gap.is_empty():
		return out
	for sky: int in lot.sky_floors:
		if _has(sky, gap[0], BRIDGE):
			out.append(sky)
	return out


func bridge_count() -> int:
	return bridge_floors().size()


## True when a sky bridge occupies this cell.
func has_bridge_at(floor_number: int, column: int) -> bool:
	return _has(floor_number, column, BRIDGE)


## Checks a sky bridge on floor_number without changing anything: it fills the whole gap on that floor, from one building to the
## other (#624). Returns {"reason", "cost", "x_start", "x_end"}. stars is the rating that gates it. Needs two buildings, a sky
## floor, a sky lobby in each building on it, a built floor at both edges of the gap, no bridge there yet and fewer than the
## catalogue limit on the lot. Needs no support below. Not a room: no population, no rent.
func check_bridge(floor_number: int, stars: int = 5) -> Dictionary:
	var result := {"reason": OK, "cost": 0, "x_start": 0, "x_end": 0}
	var gap := gap_range()
	if not gap.is_empty():
		result["x_start"] = gap[0]
		result["x_end"] = gap[1]
	if stars < CatalogueScript.star(BRIDGE_KIND):
		result["reason"] = BRIDGE_NEEDS_STARS
	elif gap.is_empty():
		result["reason"] = BRIDGE_NEEDS_TWO_TOWERS
	elif not is_sky_floor(floor_number):
		result["reason"] = BRIDGE_BAD_FLOOR
	elif _has(floor_number, gap[0], BRIDGE):
		result["reason"] = BRIDGE_EXISTS
	elif bridge_count() >= int(CatalogueScript.row(BRIDGE_KIND)["limit"]):
		result["reason"] = BRIDGE_LIMIT
	elif not (_building_has_sky_lobby(floor_number, 0) and _building_has_sky_lobby(floor_number, 1)):
		result["reason"] = BRIDGE_NEEDS_SKY_LOBBIES
	elif not (has_floor(floor_number, gap[0] - 1) and has_floor(floor_number, gap[1] + 1)):
		result["reason"] = BRIDGE_NEEDS_ENDS
	if result["reason"] == OK:
		result["cost"] = (gap[1] - gap[0] + 1) * CatalogueScript.cost(BRIDGE_KIND) * build_pct / 100
	return result


## True when the building (0 first, 1 second) has a sky lobby cell on the floor.
func _building_has_sky_lobby(floor_number: int, building: int) -> bool:
	var spans := lobby_spans()
	if building >= spans.size():
		return false
	for column in range(spans[building][0], spans[building][1] + 1):
		if has_lobby_at(floor_number, column):
			return true
	return false


## Builds a sky bridge across the gap on floor_number, charging its price. Returns OK or a reason code, changing nothing on a refusal.
func build_bridge(ledger: LedgerScript, at_tick: int, floor_number: int, stars: int = 5) -> int:
	var checked := check_bridge(floor_number, stars)
	if checked["reason"] != OK:
		return checked["reason"]
	if ledger.charge(at_tick, checked["cost"], CatalogueScript.IDS.find(BRIDGE_KIND)) != LedgerScript.OK:
		return SHORT_OF_FUNDS
	for column in range(checked["x_start"], checked["x_end"] + 1):
		var index := _cell_index(floor_number, column)
		_flags[index] = _flags[index] | BUILT | BRIDGE
	revision += 1
	return OK


## Takes the sky bridge on this cell's floor away, free and with no refund; the cells go back to open ground. People already
## walking over it finish their stored walk; every new trip is found again without it (#624).
func remove_bridge(floor_number: int, column: int) -> int:
	if not has_bridge_at(floor_number, column):
		return NO_BRIDGE
	var gap := gap_range()
	for each in range(gap[0], gap[1] + 1):
		var index := _cell_index(floor_number, each)
		_flags[index] = _flags[index] & ~(BUILT | BRIDGE)
	revision += 1
	return OK


## Which building a column belongs to: 0 for the first, 1 for the second. The gap splits at its middle; with one
## lobby (or none) every column is building 0.
func building_of(column: int) -> int:
	var gap := gap_range()
	if gap.is_empty():
		return 0
	return 0 if column <= (gap[0] + gap[1]) / 2 else 1


## The column people enter by for a place at `column`: the left edge of its own building's ground lobby (the old single
## entry on a one-tower lot), or 0 with no lobby. Chosen by position alone, never by chance, so a run replays.
func entry_x_for(column: int) -> int:
	var spans := lobby_spans()
	if spans.is_empty():
		return 0
	return spans[mini(building_of(column), spans.size() - 1)][0]


## Checks a ground lobby without changing anything. Returns {"reason", "new_units", "cost",
## "x_start", "x_end", "height"}; the last three are the span actually built (clamped, and the
## existing height when extending). Cost is the lobby price per new column for every floor it
## occupies, plus the floor price for each new unit not already built.
## Using the tool again on floor 1 EXTENDS the existing lobby (drag-to-any-width): a drag past the
## grid edge clamps to the edge (an improvement on refusing), a drag that overlaps the lobby
## charges only the new columns, one drag may add units on both sides, and the extension takes the
## existing height (the height argument is ignored). Floors above never block widening. A drag that
## leaves a gap to the lobby is refused (LOBBY_GAPPED). Shrinking is out of scope.
## UNVERIFIED: tall lobby priced per floor (gameplay review left it open).
## A sky lobby (8.1) goes on the lot's sky floors (15, 30 ... 90 on Classic), is one floor tall, stays within the ground lobby's
## columns, needs a floor below each new unit and no room on the cells (pass grid to check that), and
## may cross a shaft (that is how a shaft reaches it). It is not rentable: no room can take its cells.
func check_lobby(floor_number: int, x_start: int, x_end: int, height: int, grid: GridScript = null) -> Dictionary:
	var result := {"reason": OK, "new_units": 0, "cost": 0, "x_start": x_start, "x_end": x_end, "height": height}
	if is_sky_floor(floor_number):
		return _check_sky_lobby(floor_number, x_start, x_end, grid, result)
	if floor_number != 1:
		result["reason"] = LOBBY_BAD_FLOOR
		return result
	var existing := lobby_span()
	if existing.is_empty() and (height < 1 or height > LOBBY_MAX_HEIGHT):
		result["reason"] = LOBBY_BAD_HEIGHT
		return result
	if x_end < x_start:
		result["reason"] = BAD_SPAN
		return result
	x_start = maxi(x_start, 0)
	x_end = mini(x_end, _width - 1)
	if x_end < x_start:  # entirely off the grid
		result["reason"] = BAD_SPAN
		return result
	if not existing.is_empty():
		height = existing[2]
		if bridge_count() > 0 and gap_overlaps(x_start, x_end):
			result["reason"] = BRIDGE_ABOVE
			return result
		var refused := _lobby_placement_reason(x_start, x_end, grid)
		if refused != OK:
			result["reason"] = refused
			return result
	result["x_start"] = x_start
	result["x_end"] = x_end
	result["height"] = height
	var new_units := 0
	var new_columns := 0
	for column in range(x_start, x_end + 1):
		if has_lobby_at(1, column):
			continue
		new_columns += 1
		for level in range(1, height + 1):
			if grid != null and grid.cell_at(level, column) != GridScript.EMPTY:
				result["reason"] = LOBBY_OVER_ROOM
				return result
			if not has_floor(level, column):
				new_units += 1
	if new_columns == 0:
		result["reason"] = ALREADY_BUILT
		return result
	result["new_units"] = new_units
	result["cost"] = (CatalogueScript.cost("lobby") * new_columns * height + new_units * CatalogueScript.FLOOR_COST_PER_UNIT) * build_pct / 100
	return result


## Why a drag on floor 1 may not go on beside the lobbies that stand, or OK (#623). A drag touching one lobby extends it,
## and may not come within TOWER_GAP of the other. A drag touching none is a second building: only on a wide lot (Lot.has_two_towers),
## at most MAX_BUILDINGS, TOWER_GAP clear of the first, MIN_BUILDING_WIDTH wide (as is the first), with open ground between.
func _lobby_placement_reason(x_start: int, x_end: int, grid: GridScript) -> int:
	var spans := lobby_spans()
	var touching: Array[int] = []
	for i in spans.size():
		if x_end >= spans[i][0] - 1 and x_start <= spans[i][1] + 1:
			touching.append(i)
	if touching.size() > 1:
		return GAP_TOO_NARROW  # bridging the gap would leave none
	if touching.size() == 1:
		if spans.size() > 1:
			var mine: Array = spans[touching[0]]
			var other: Array = spans[1 - touching[0]]
			var grown_left := mini(x_start, mine[0])
			var grown_right := maxi(x_end, mine[1])
			var clear: int = other[0] - grown_right - 1 if touching[0] == 0 else grown_left - other[1] - 1
			if clear < TOWER_GAP:
				return GAP_TOO_NARROW
		return OK
	if not lot.has_two_towers():
		return LOBBY_GAPPED
	if spans.size() >= MAX_BUILDINGS:
		return TOO_MANY_BUILDINGS
	var first: Array = spans[0]
	var clear_between: int = x_start - first[1] - 1 if x_start > first[1] else first[0] - x_end - 1
	if clear_between < TOWER_GAP:
		return GAP_TOO_NARROW
	if x_end - x_start + 1 < MIN_BUILDING_WIDTH or first[1] - first[0] + 1 < MIN_BUILDING_WIDTH:
		return BUILDING_TOO_NARROW
	var from: int = first[1] + 1 if x_start > first[1] else x_end + 1
	var to: int = x_start - 1 if x_start > first[1] else first[0] - 1
	for column in range(from, to + 1):  # floor 1 holds everything above it, so it is the only floor to look at
		if (_flags[lot.row(1) * _width + column] & (BUILT | SHAFT)) != 0 or (grid != null and grid.cell_at(1, column) != GridScript.EMPTY):
			return GAP_NOT_OPEN
	return OK


## Builds the ground lobby over floors 1 to height in one charge, or extends it (see check_lobby).
## Returns OK or a reason code, and changes nothing on a refusal.
func build_lobby(ledger: LedgerScript, at_tick: int, floor_number: int, x_start: int, x_end: int, height: int, grid: GridScript = null) -> int:
	var checked := check_lobby(floor_number, x_start, x_end, height, grid)
	if checked["reason"] != OK:
		return checked["reason"]
	if ledger.charge(at_tick, checked["cost"], CatalogueScript.IDS.find("lobby")) != LedgerScript.OK:
		return SHORT_OF_FUNDS
	for level in range(floor_number, floor_number + checked["height"]):
		for column in range(checked["x_start"], checked["x_end"] + 1):
			var index := _cell_index(level, column)
			_flags[index] = _flags[index] | BUILT | LOBBY
	revision += 1
	return OK


func _check_sky_lobby(floor_number: int, x_start: int, x_end: int, grid: GridScript, result: Dictionary) -> Dictionary:
	result["height"] = 1
	var grounds := lobby_spans()
	if grounds.is_empty():
		result["reason"] = SKY_NEEDS_LOBBY
		return result
	if x_end < x_start or x_end < 0 or x_start >= _width:
		result["reason"] = BAD_SPAN
		return result
	x_start = maxi(x_start, 0)
	x_end = mini(x_end, _width - 1)
	result["x_start"] = x_start
	result["x_end"] = x_end
	var within := false  # on its own building's lobby width (#623): never across the gap
	for ground: Array in grounds:
		within = within or (x_start >= ground[0] and x_end <= ground[1])
	if not within:
		result["reason"] = SKY_WIDER_THAN_LOBBY
		return result
	var new_columns := 0
	var new_units := 0
	var supported := 0
	for column in range(x_start, x_end + 1):
		if has_lobby_at(floor_number, column):
			continue
		if grid != null and grid.cell_at(floor_number, column) != GridScript.EMPTY:
			result["reason"] = SKY_OCCUPIED
			return result
		new_columns += 1
		if not has_floor(floor_number, column):
			new_units += 1
			if _is_supported(floor_number, column):
				supported += 1
	if new_columns == 0:
		result["reason"] = ALREADY_BUILT
	elif supported < new_units:
		result["reason"] = NOTHING_BELOW if supported == 0 else WIDER_THAN_BELOW
	result["new_units"] = new_units
	if result["reason"] == OK:
		result["cost"] = (CatalogueScript.cost("lobby") * new_columns + new_units * CatalogueScript.FLOOR_COST_PER_UNIT) * build_pct / 100
	return result


func _is_supported(floor_number: int, column: int) -> bool:
	if floor_number == 1:
		return true
	if floor_number == -1 and gap_overlaps(column, column):
		return true  # B1 under the open ground between two buildings rests on the ground itself (#623)
	var below := floor_number - 1
	if floor_number < 0:
		below = floor_number + 1
		if below == 0:
			below = 1  # B1 rests on floor 1 (there is no floor 0)
	return has_floor(below, column)


func _cell_index(floor_number: int, column: int) -> int:
	if floor_number < LotScript.BOTTOM or floor_number > _top or floor_number == 0 or column < 0 or column >= _width:
		return -1
	var row := floor_number + LotScript.BASEMENTS if floor_number < 0 else floor_number + LotScript.BASEMENTS - 1
	return row * _width + column


## A copy of one floor's flag bytes (built, shaft, lobby), one per column; empty for an invalid floor.
## Read-only: lets a view compare a floor with an earlier copy to find what changed.
func row_flags(floor_number: int) -> PackedByteArray:
	var index := _cell_index(floor_number, 0)
	if index < 0:
		return PackedByteArray()
	return _flags.slice(index, index + _width)


func _has(floor_number: int, column: int, flag: int) -> bool:
	var index := _cell_index(floor_number, column)
	return index >= 0 and (_flags[index] & flag) != 0


## Flat ints for hashing and saving: run count then runs (floor, flag, start, length) in
## floor, then column order, one flag value per run (bits: 1 built, 2 shaft, 4 lobby, 8 sky bridge).
func state_ints() -> Array[int]:
	var runs: Array[int] = []
	for row in lot.count:
		var column := 0
		while column < _width:
			var flag := _flags[row * _width + column]
			var start := column
			column += 1
			if flag == 0:
				continue
			while column < _width and _flags[row * _width + column] == flag:
				column += 1
			runs.append_array([lot.floor_of_row(row), flag, start, column - start] as Array[int])
	var ints: Array[int] = [runs.size() / 4]
	ints.append_array(runs)
	return ints


## Restores state_ints(). Returns false, changing nothing, for data that is not valid.
func load_ints(ints: Array) -> bool:
	if not _valid_shape(ints, lot):
		return false
	var loaded := PackedByteArray()
	loaded.resize(_flags.size())
	for i in range(ints[0]):
		var base := 1 + 4 * i
		var row := lot.row(ints[base])
		for column in range(ints[base + 2], ints[base + 2] + ints[base + 3]):
			loaded[row * _width + column] = ints[base + 1]
	_flags = loaded
	revision += 1
	return true


## True when ints is a valid state_ints() result for floors on for_lot.
static func valid_ints(ints: Array, for_lot: LotScript) -> bool:
	return _valid_shape(ints, for_lot)


static func _valid_shape(ints: Array, for_lot: LotScript) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	if ints.is_empty() or ints[0] < 0 or ints.size() != 1 + 4 * ints[0]:
		return false
	for i in range(ints[0]):
		var base := 1 + 4 * i
		var flag: int = ints[base + 1]
		var start: int = ints[base + 2]
		var length: int = ints[base + 3]
		if for_lot.row(ints[base]) < 0 or flag < 1 or flag > 15:
			return false
		if start < 0 or length < 1 or start + length > for_lot.width:
			return false
	return true
