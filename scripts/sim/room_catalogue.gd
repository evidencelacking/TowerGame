extends RefCounted
## The room catalogue: one data row per buildable type. Integers only; see CLAUDE.md.
##
## Look a row up by room id, then read fields by name:
##   RoomCatalogue.cost("office")            -> 40000
##   RoomCatalogue.row("office")["width"]    -> 9
## The rows live in data/rooms.cfg (#625), loaded and validated by catalogue_data.gd. Values come from
## docs/gameplay-reference.md (Construction and placement, Limits).
##
## Fields:
##   width, height  size in grid units (a cell is one unit wide, one floor tall).
##                  Widths are UNVERIFIED tunables (the reference gives none; see #12).
##                  height is the minimum for rooms that can grow (lobby, shafts).
##   cost           dollars; per unit of width when per_unit is true (lobby, floor).
##                  Every room also pays FLOOR_COST_PER_UNIT for a missing floor under it.
##   per_unit       cost is charged per unit of width.
##   star           star rating that unlocks it (1 to 5).
##   removable      false for rooms the player cannot bulldoze.
##   placement      a PLACE_* rule, a hint for the building issues to enforce.
##   limit          most allowed per tower, or 0 for no limit.
##   limit_group    rooms sharing one limit share this group name; "" counts alone.
##   people         workers (office), residents (condo, apartment, assisted) or guests (hotel: single 1, twin 2, suite 2) the room holds; absent elsewhere for now.
##                  Population is People.in_tower_count().
##   rent           quarterly rent in dollars at each of 4 levels, lowest to highest (office only;
##                  UNVERIFIED tunables; the third is the $10,000 default, see rent.gd).
##                  Hotel rows: the rent is dollars per NIGHT at each level (default the third: $2,000 single,
##                  $4,000 twin, $8,000 suite; UNVERIFIED tunables, owner ruling #146), paid at check-out (hotel.gd).
##   suite          true for the suite only: the VIP task finds suites through Hotel.suites().
##   needs_parking  true when a guest needs a free parking space to rent the room (suite only).
##   upkeep         quarterly running cost in dollars (see running_costs.gd); absent means free (stairs).
##                  Charged per shaft for elevators, per room otherwise, once for the ground lobby.
##                  All tunable (owner ruling); the kinds in UPKEEP_UNVERIFIED are guesses.
##   upkeep_summer  extra quarterly running cost in the summer quarter (Q3, Clock.quarter 3) only (data centre cooling, #607).
##   staff          workers a room employs (our own kinds: gym, daycare, clinic, ...). Their wages are folded into
##                  the shop's empty-day loss in commerce.gd; names.gd gives them job titles. All tunable.
##   capacity       passengers per car (car rows only; 0 elsewhere).
##   needs          optional list of [kind, scope, floors]: rooms this one needs to give full service (#377). scope is
##                  NEEDS_SAME_FLOOR, NEEDS_NEAR (within `floors` floors) or NEEDS_TOWER; a room whose need fails still
##                  stands but its service is degraded (Rooms.service_degraded). Absent means no needs.
##   limit_scope    "tower", or "shaft" for elevator cars (limit is cars per shaft). "tower" means the whole lot: on a
##                  two-tower lot (#623) the cathedral, metro, helipad, recycling and the group caps are per lot, not per building.
##                  The metro station spans the full lot width at B10 (Rooms.width_of), so it serves both buildings.

const Data := preload("res://scripts/sim/catalogue_data.gd")

const FLOOR_COST_PER_UNIT := 500  ## Dollars per unit for the floor under any room.
const RESCUE_COST := 500000  ## Fire rescue, dollars (decided 2026-11-10).

## Kinds whose upkeep is a guess: only the $10,000 per elevator (local shaft) is in the reference.
const UPKEEP_UNVERIFIED: Array[String] = [
	"lobby", "service_shaft", "express_shaft", "housekeeping", "security", "escalator", "recycling", "parking_ramp", "metro", "observation_deck", "casino", "pool", "helipad", "emergency_room", "operating_room", "imaging", "patient_ward", "roof_deck", "garden", "pool_deck", "playground", "parcel_room", "data_centre", "parking_ev", "sky_bridge", "cogen_plant",
]

const PLACE_ANYWHERE := 0  ## Above or below ground.
const PLACE_ABOVE_GROUND := 1
const PLACE_LOBBY_FLOORS := 2  ## Floor 1, then every 15 floors (15 to 90).
const PLACE_STACKED := 3  ## Needs a floor on the level below no narrower than itself.
const PLACE_BETWEEN_FLOORS := 4  ## Stairs; not over elevators.
const PLACE_SHAFT := 5  ## Elevator shaft: a vertical run of floors (local up to 30).
const PLACE_CAR := 6  ## Elevator car: inside a shaft of its own kind.
const PLACE_ESCALATOR := 7  ## Commercial, lobby or empty floor only.
const PLACE_UNDERGROUND := 8
const PLACE_RAMP := 9  ## One vertical column under the ground lobby.
const PLACE_CHAIN := 10  ## Must chain to a ramp; broken chains stop working.
const PLACE_BOTTOM_B10 := 11  ## Metro: bottom at B10, nothing below.
const PLACE_TOP_FLOOR := 12  ## Cathedral: the lot's top floor only (floor 100 on Classic, #621).

## Scopes of a "needs" entry (#377).
const NEEDS_SAME_FLOOR := 0
const NEEDS_NEAR := 1
const NEEDS_TOWER := 2
const BALLROOM_KITCHEN_REACH := 10  ## Floors: a ballroom needs a restaurant or fine dining room within this many (#359, gameplay review 2026-12-12).
## The hospital chain (#377): an optional prestige and income chain, never a star requirement (hospital.gd).
const HOSPITAL_KINDS: Array[String] = ["emergency_room", "operating_room", "imaging", "patient_ward"]
const HOSPITAL_REACH := 6  ## Floors within which a hospital room finds the room it needs.

## Room id order, for stable iteration: the section order of data/rooms.cfg. Saves store indices into it, so new kinds
## are appended last. Loaded once, on first use.
## User mods (#627) append their kinds after the built-ins, in mod-name order, so no built-in index ever moves.
static var IDS: Array[String] = Data.ids().duplicate()
## base_kind of every id in IDS, by index, so Rooms.kind_of is one array read (#455). Rebuilt with IDS.
static var BASES: Array[String] = IDS.duplicate()
static var _builtin_count: int = IDS.size()

## The sold homes (#369): the standard condo and the two sizes added after it. Anything that treats a condo
## specially (sale, refund, mood, grocery, synergy, families) asks is_condo, so every size gets the same rules.
const CONDO_KINDS: Array[String] = ["condo", "studio", "penthouse", "condo_double", "condo_triple"]
## Family condos (#321, own design): two or three neighbouring standard condos joined into one home (Rooms.check_join).
## They are never built directly; the player joins and splits them. Index = standard condos in the home.
const JOINED_KINDS: Array[String] = ["", "condo", "condo_double", "condo_triple"]
const JOIN_MAX_UNITS := 3  ## Most standard condos in one home.
const JOIN_FEE_PERCENT := 50  ## Share of the price a joined home gains over its parts that the join costs: half, so joining pays.
## The rented homes (#379, #378): residents come and go over the days and pay rent each quarter (apartments.gd).
const RENTAL_KINDS: Array[String] = ["apartment", "assisted"]
## A penthouse stands only above this floor (#369, own design).
const PENTHOUSE_MIN_FLOOR := 21

## The rows, by id, from data/rooms.cfg (catalogue_data.gd loads and validates them). placement and the scopes of a
## needs entry are the PLACE_* and NEEDS_* integers above; the file spells them as names.
static var _ROWS: Dictionary = Data.rows()

## The active user mods (#627): set by apply_mods before a tower is built or loaded, never during a run. The catalogue a
## tower runs on is part of its input, so the sim only reads these; the files are read by the mod loader.
static var _mod_names: Array[String] = []  ## Enabled mod names, in load order. Empty: the built-in catalogue.
static var _mod_kinds: Array[String] = []  ## The kind ids the mods appended, in index order.
static var _behaves: Dictionary = {}  ## Mod kind -> the built-in kind whose sim behaviour it takes.
static var _mod_display: Dictionary = {}  ## Mod kind -> its player-facing name.
static var _fingerprint: int = 0  ## Integer hash of the canonical loaded rows and recipes; 0 for the built-in catalogue.


## Makes the mods' catalogue the active one. rows are already validated and mapped (ModLoader). Any earlier mods are
## dropped first, so the result depends only on the arguments.
static func apply_mods(mod_names: Array[String], rows: Dictionary, new_kinds: Array[String], behaves: Dictionary, display: Dictionary, fingerprint: int) -> void:
	reset()
	_ROWS = rows
	IDS.append_array(new_kinds)
	_mod_kinds.assign(new_kinds)
	_mod_names.assign(mod_names)
	_behaves = behaves.duplicate()
	_mod_display = display.duplicate()
	_fingerprint = fingerprint
	_rebuild_bases()


## Back to the built-in catalogue.
static func reset() -> void:
	IDS.resize(_builtin_count)
	_ROWS = Data.rows()
	_mod_names.clear()
	_mod_kinds.clear()
	_behaves = {}
	_mod_display = {}
	_fingerprint = 0
	_rebuild_bases()


static func _rebuild_bases() -> void:
	BASES.clear()
	for id in IDS:
		BASES.append(base_kind(id))


## Names of the mods the active catalogue was built from; empty for the built-in one.
static func mod_names() -> Array[String]:
	return _mod_names


## The kinds the mods appended, in index order.
static func mod_kinds() -> Array[String]:
	return _mod_kinds


static func fingerprint() -> int:
	return _fingerprint


static func is_modded() -> bool:
	return _fingerprint != 0


static func is_mod_kind(room_id: String) -> bool:
	return _behaves.has(room_id)


## The built-in kind whose sim behaviour a kind takes: a mod kind's behaves_like, else the kind itself. The sim keys its
## rules on kind names, so Rooms.kind_of answers this; the kind's own numbers come from row(own_kind).
static func base_kind(room_id: String) -> String:
	return _behaves.get(room_id, room_id)


## Why a save cannot be loaded on the active catalogue, naming the mods it needs; "" when it fits. A save from before
## #627 has no mod keys and counts as built-in.
static func save_problem(data: Dictionary) -> String:
	return problem_against(data, _mod_names, _fingerprint)


## save_problem for a catalogue that is not active yet: the mod names and fingerprint it would have (the view checks a
## save against the mods Settings has on before switching to them).
static func problem_against(data: Dictionary, have: Array[String], fingerprint_now: int) -> String:
	var saved_fp: Variant = data.get("mod_fingerprint", 0)
	var saved_mods: Variant = data.get("mods", [])
	if typeof(saved_fp) != TYPE_INT or not (saved_mods is Array):
		return "Save has bad mod data"
	var saved_kinds: Variant = data.get("mod_kinds", [])
	if not (saved_kinds is Array) or (saved_fp == fingerprint_now and (saved_kinds as Array) != _mod_kinds and fingerprint_now == _fingerprint):
		return "Save has bad mod data"
	if saved_fp == fingerprint_now and (saved_mods as Array) == have:
		return ""
	if (saved_mods as Array).is_empty():
		return "This save was made without mods. Turn the mods off in Settings, Mods, then load it again."
	var names: Array[String] = []
	for entry: Variant in saved_mods:
		names.append(str(entry))
	return "This save needs the mods %s with the same data. Enable exactly those in Settings, Mods, then load it again." % ", ".join(names)


## Words for ids that read badly when capitalised; the shafts and cars are elevators to the player.
const DISPLAY_NAMES: Dictionary = {
	"local_shaft": "Local elevator", "service_shaft": "Service elevator", "express_shaft": "Express elevator",
	"local_car": "Local car", "service_car": "Service car", "express_car": "Express car",
	"medical": "Medical Center", "clinic": "Wellness Clinic",  # #384
	"assisted": "Assisted Living",  # #378
	"condo_double": "Family Condo", "condo_triple": "Grand Family Condo",  # #321
	"bowling": "Bowling Alley",  # #324
	"roof_deck": "Roof Deck", "garden": "Terrace Garden", "pool_deck": "Pool Deck",  # #320
	"parcel_room": "Parcel Room",  # #606
	"emergency_room": "Emergency Room", "operating_room": "Operating Room", "imaging": "Imaging Suite", "patient_ward": "Patient Ward",  # #377
	"data_centre": "Data Centre", "parking_ev": "EV Charging Bay", "solar_roof": "Solar Roof",  # #607, #608, #609
	"cogen_plant": "Co-generation Plant",  # #675
}


## How many looks (alternate art) a kind has, for the kinds that offer a choice (#516). Art only: every look of a
## kind has the same rent, cost, size and customers. The recipes may hold fewer looks than this while the art is
## being drawn; the view then shows look 0 for a look it lacks. Never reorder: a saved look is an index.
const LOOKS: Dictionary = {"office": 5, "restaurant": 4, "fast_food": 4, "retail": 12}


## How many looks a kind can be given; 1 for a kind with no choice.
static func look_count(room_id: String) -> int:
	return LOOKS.get(base_kind(room_id), 1)


## The player-facing name of a room or tool id, e.g. "Local elevator" for "local_shaft".
static func display_name(room_id: String) -> String:
	if _mod_display.has(room_id):
		return _mod_display[room_id]
	return DISPLAY_NAMES.get(room_id, room_id.replace("_", " ").capitalize())


## True for a room of the hospital chain (#377).
static func is_hospital(room_id: String) -> bool:
	return HOSPITAL_KINDS.has(room_id)


## True for a rented home: the apartment and assisted living.
static func is_rental(room_id: String) -> bool:
	return RENTAL_KINDS.has(room_id)


## Standard condos a home is worth: 1 for a condo, 2 for a double, 3 for a triple, 0 for any other kind (#321).
static func condo_units(room_id: String) -> int:
	return maxi(0, JOINED_KINDS.find(room_id)) if room_id != "" else 0


## The kind a home of this many standard condos is (2 or 3), or "".
static func joined_kind(units: int) -> String:
	return JOINED_KINDS[units] if units >= 2 and units <= JOIN_MAX_UNITS else ""


## What joining condos worth parts_cost (the sum of their sale prices) into one home of this kind costs: JOIN_FEE_PERCENT of
## the price the home gains over them (#321). The same whichever order a triple is joined in.
static func join_fee(room_id: String, parts_cost: int = -1) -> int:
	var units := condo_units(room_id)
	if units < 2:
		return 0
	if parts_cost < 0:
		parts_cost = units * int(row("condo").get("cost", 0))
	return maxi(0, int(row(room_id).get("cost", 0)) - parts_cost) * JOIN_FEE_PERCENT / 100


## True for a sold home of any size: the condo, the studio and the penthouse (#369).
static func is_condo(room_id: String) -> bool:
	return CONDO_KINDS.has(room_id)


static func has(room_id: String) -> bool:
	return _ROWS.has(room_id)


## The whole row for a room id, or an empty dictionary if the id is unknown.
static func row(room_id: String) -> Dictionary:
	if not _ROWS.has(room_id):
		return {}
	var found: Dictionary = _ROWS[room_id]
	return found


## One field of a row, e.g. field("office", "cost"). Returns 0 for an unknown id or field.
static func field(room_id: String, field_name: String) -> Variant:
	return row(room_id).get(field_name, 0)


static func cost(room_id: String) -> int:
	return int(field(room_id, "cost"))


static func star(room_id: String) -> int:
	return int(field(room_id, "star"))


static func is_removable(room_id: String) -> bool:
	return bool(field(room_id, "removable"))
