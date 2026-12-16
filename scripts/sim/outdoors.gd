class_name Outdoors
extends RefCounted
## Outdoor spaces (#320, our own design, every number an unverified tunable): the roof deck, the terrace garden, the pool deck
## and the playground. Each stands on a roof that is open to the sky: the top of the tower or a setback, a floor whose
## floor above is missing over every unit of the space. Their neighbour boosts are plain Synergy rules; this file
## holds what is special to the open air:
##   - placement needs open sky over the whole span (sky_over, checked by Rooms.check_place);
##   - a space is covered, and so closed, as soon as a room is built over any unit of it (covered);
##   - rain closes all four, and a cold quarter closes the kinds listed in COLD_QUARTERS (shut_kinds).
## A closed space is no synergy source (Synergy.others_of skips Rooms.is_closed_up) and takes no part in anything else.
## Nothing here is saved: the weather and the clock give the same answer after a reload. Integers only.

const GridScript := preload("res://scripts/sim/grid.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")

const KINDS: Array[String] = ["roof_deck", "garden", "pool_deck", "playground", "solar_roof"]  ## The solar roof (#609) shares the roof space; solar.gd holds its saving.

## The quarters (1 to 4, Clock.quarter) in which a kind is too cold to open. Q4 is winter (the fly-past quarter); a
## pool also stays shut in the cold early spring of Q1.
const COLD_QUARTERS: Dictionary = {
	"roof_deck": [4],
	"garden": [4],
	"pool_deck": [1, 4],
	"playground": [4],
	"solar_roof": [],
}


static func is_outdoor(kind: String) -> bool:
	return KINDS.has(kind)


## True when no floor unit stands above any unit of the span [x_left, x_left + width) on `floor_number`.
static func sky_over(floors: FloorsScript, floor_number: int, x_left: int, width: int) -> bool:
	for column in range(x_left, x_left + width):
		if floors.has_floor(floor_number + 1, column):
			return false
	return true


## True when a room stands over some unit of the run [floor, column, length].
static func covered(grid: GridScript, run: Array) -> bool:
	for column in range(int(run[1]), int(run[1]) + int(run[2])):
		if grid.cell_at(int(run[0]) + 1, column) != GridScript.EMPTY:
			return true
	return false


## True when `kind` is shut by the weather: any rain, or a quarter listed for it.
static func is_shut(kind: String, raining: bool, quarter: int) -> bool:
	if not is_outdoor(kind) or kind == "solar_roof":  # the solar roof is never shut: rain and winter cut its saving (solar.gd)
		return false
	if raining:
		return true
	var cold: Array = COLD_QUARTERS[kind]
	return cold.has(quarter)


## The outdoor kinds shut under this weather in this quarter (1 to 4).
static func shut_kinds(raining: bool, quarter: int) -> Array[String]:
	var kinds: Array[String] = []
	for kind in KINDS:
		if is_shut(kind, raining, quarter):
			kinds.append(kind)
	return kinds
