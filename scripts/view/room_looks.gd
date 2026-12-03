class_name RoomLooks
extends RefCounted
## The names of each look a kind can be given (#516), in look order: index 0 is the kind's base recipe, then its
## variants. One name per line, so a later look adds a line. NEVER REORDER: a saved look is an index, and the
## Classic and Detailed recipes follow this order. How many looks a kind has is RoomCatalogue.look_count; a
## test keeps the two in step. Names are generic: no real brand or franchise.

const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const NAMES: Dictionary = {
	"office": [
		"Open plan",
		"Cubicles",
		"Meeting room",
		"Executive suite",
		"Bench desks",
	],
	"restaurant": [
		"Dining room",
		"Diner",
		"Cafe",
		"Bar",
	],
	"fast_food": [
		"Counter",
		"Booths",
		"Kiosk",
		"Hatch",
	],
	"retail": [
		"Corner shop",
		"Clothing store",
		"Electronics",
		"Florist",
		"Trading card store",
		"Monster Trainer Academy",
		"Record store",
		"Fishing and tackle",
		"Bookshop",
		"Toy store",
		"Bike shop",
		"Pet store",
	],
}


## How many looks a kind offers the player (1 means no choice).
static func count(kind: String) -> int:
	return CatalogueScript.look_count(kind)


## The name of a look; "Look N" for an index with no name.
static func name_of(kind: String, look: int) -> String:
	var names: Array = NAMES.get(kind, [])
	if look >= 0 and look < names.size():
		return names[look]
	return "Look %d" % (look + 1)
