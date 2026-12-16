extends RefCounted
## What the lobby shows of the tower (#560): which parts of the building exist (a hotel, condos, offices, shops,
## food, security, medical, entertainment), read view-only from the sim and kept as a bitmask. The lobby and the
## sky lobbies draw a piece of furniture for each part present, so the hall grows with the tower. The scan is
## cached on Rooms.layout_revision. `ground_left` is the world x where the ground lobby starts and `ground_top`
## the world y of the top of floor 1, so a floor-1 storefront can run the lobby's floor straight in.

const VC := preload("res://scripts/view/view_consts.gd")

const HOTEL := 1
const CONDO := 2
const OFFICE := 4
const SHOP := 8
const FOOD := 16
const SECURITY := 32
const MEDICAL := 64
const FUN := 128
const PARKING := 256

const KIND_BITS: Dictionary = {
	"hotel_single": HOTEL, "hotel_twin": HOTEL, "hotel_suite": HOTEL,
	"condo": CONDO, "studio": CONDO, "penthouse": CONDO, "apartment": CONDO, "assisted": CONDO,
	"office": OFFICE, "coworking": OFFICE, "conference_center": OFFICE,
	"retail": SHOP, "grocery": SHOP,
	"fast_food": FOOD, "restaurant": FOOD, "cafe": FOOD, "pizza": FOOD, "sushi": FOOD, "fine_dining": FOOD, "bar": FOOD, "deli": FOOD,
	"security": SECURITY,
	"medical": MEDICAL, "clinic": MEDICAL, "emergency_room": MEDICAL,
	"movie_theatre": FUN, "nightclub": FUN, "casino": FUN, "arcade": FUN, "bowling": FUN, "ballroom": FUN, "party_hall": FUN,
	"parking_ramp": PARKING, "parking_space": PARKING, "parking_ev": PARKING,
}
const STORE_KINDS: Array[String] = ["retail", "grocery", "fast_food", "restaurant", "cafe", "pizza", "sushi", "fine_dining", "bar", "deli"]  ## The kinds a floor-1 room draws as a lobby storefront.

static var bits: int = 0  ## The parts of the tower that exist, as the flags above.
static var ground_left: int = 0  ## World x of the ground lobby's left edge.
static var lefts: Array[int] = []  ## World x of every ground lobby's left edge, left to right (#623).
static var ground_top: int = -1  ## World y of the top of floor 1, or -1 with no lobby.
static var _held: Array = []


## Rescans the tower when its rooms or lobby changed; returns the flags. Each pass ends: it walks the room ids once.
static func scan(tower: Tower) -> int:
	var span := tower.floors.lobby_span()
	var key: Array = [tower.rooms.layout_revision, tower.rooms.room_count(), tower.floors.lobby_spans().duplicate(true)]
	if key == _held:
		return bits
	_held = key
	bits = 0
	for id: int in tower.rooms.room_ids():
		bits |= int(KIND_BITS.get(tower.rooms.kind_of(id), 0))
	if span.is_empty():
		ground_top = -1
	else:
		ground_left = span[0] * VC.CELL_W
		lefts.clear()
		for each: Array in tower.floors.lobby_spans():
			lefts.append(each[0] * VC.CELL_W)
		ground_top = VC.floor_to_row(1) * VC.CELL_H
	return bits


## World x of the left edge of the lobby a storefront at world x belongs to: the last lobby starting at or before it.
static func left_for(world_x: int) -> int:
	var left := ground_left
	for each: int in lefts:
		if each <= world_x:
			left = each
	return left


static func has(flag: int) -> bool:
	return (bits & flag) != 0


## True for a floor-1 room of a shop or food kind (a storefront in the lobby).
static func is_storefront(kind: String, world_y: int) -> bool:
	return ground_top >= 0 and STORE_KINDS.has(kind) and world_y == ground_top
