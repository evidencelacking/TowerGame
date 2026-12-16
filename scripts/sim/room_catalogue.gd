extends RefCounted
## The room catalogue: one data row per buildable type. Integers only; see CLAUDE.md.
##
## Look a row up by room id, then read fields by name:
##   RoomCatalogue.cost("office")            -> 40000
##   RoomCatalogue.row("office")["width"]    -> 9
## Values come from docs/gameplay-reference.md (Construction and placement, Limits).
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
##   limit_scope    "tower", or "shaft" for elevator cars (limit is cars per shaft).

const FLOOR_COST_PER_UNIT := 500  ## Dollars per unit for the floor under any room.
const RESCUE_COST := 500000  ## Fire rescue, dollars (decided 2026-11-10).

## Kinds whose upkeep is a guess: only the $10,000 per elevator (local shaft) is in the reference.
const UPKEEP_UNVERIFIED: Array[String] = [
	"lobby", "service_shaft", "express_shaft", "housekeeping", "security", "escalator", "recycling", "parking_ramp", "metro", "observation_deck", "casino", "pool", "helipad", "emergency_room", "operating_room", "imaging", "patient_ward", "roof_deck", "garden", "pool_deck", "playground", "parcel_room", "data_centre", "parking_ev",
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

## Room id order, for stable iteration.
const IDS: Array[String] = [
	"lobby", "floor", "stairs", "local_shaft", "local_car", "office", "condo", "fast_food",
	"service_shaft", "service_car", "hotel_single", "housekeeping", "security", "escalator",
	"express_shaft", "express_car", "hotel_twin", "hotel_suite", "restaurant", "retail",
	"movie_theatre", "party_hall", "medical", "recycling", "parking_ramp", "parking_space",
	"metro", "cathedral", "gym", "daycare", "clinic", "nightclub", "coworking", "observation_deck", "casino",
	"cafe", "pizza", "sushi", "fine_dining", "bar",
	"grocery", "deli", "pool", "helipad", "school",
	"ballroom", "conference_center", "apartment",
	"studio", "penthouse", "assisted",
	"emergency_room", "operating_room", "imaging", "patient_ward",
	"bowling", "arcade",
	"roof_deck", "garden", "pool_deck", "playground",
	"condo_double", "condo_triple",
	"parcel_room",
	"data_centre", "parking_ev", "solar_roof",
]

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

const _ROWS: Dictionary = {
	"lobby": {"upkeep": 2000, "width": 1, "height": 1, "cost": 5000, "per_unit": true, "star": 1,
		"removable": false, "placement": PLACE_LOBBY_FLOORS, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"floor": {"width": 1, "height": 1, "cost": 500, "per_unit": true, "star": 1,
		"removable": false, "placement": PLACE_STACKED, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"stairs": {"width": 4, "height": 2, "cost": 5000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_BETWEEN_FLOORS, "limit": 64,
		"limit_group": "stairs_escalators", "limit_scope": "tower"},
	"local_shaft": {"upkeep": 10000, "width": 4, "height": 1, "cost": 200000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_SHAFT, "limit": 24,  # unverified: reference doesn't scope 24 shafts
		"limit_group": "shafts", "limit_scope": "tower"},
	"local_car": {"capacity": 17, "width": 4, "height": 1, "cost": 80000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_CAR, "limit": 8,
		"limit_group": "", "limit_scope": "shaft"},
	"office": {"rent": [3000, 6000, 10000, 15000], "people": 6, "width": 9, "height": 1, "cost": 40000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"condo": {"people": 3, "width": 16, "height": 1, "cost": 80000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"fast_food": {"width": 16, "height": 1, "cost": 100000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"service_shaft": {"upkeep": 10000, "width": 4, "height": 1, "cost": 100000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_SHAFT, "limit": 24,  # unverified: reference doesn't scope 24 shafts
		"limit_group": "shafts", "limit_scope": "tower"},
	"service_car": {"capacity": 17, "width": 4, "height": 1, "cost": 50000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_CAR, "limit": 8,
		"limit_group": "", "limit_scope": "shaft"},
	"hotel_single": {"people": 1, "rent": [600, 1200, 2000, 3000], "width": 4, "height": 1, "cost": 20000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"housekeeping": {"upkeep": 5000, "width": 16, "height": 1, "cost": 50000, "per_unit": false, "star": 2,
		"removable": false, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Medical and security share 15 (owner decision 2026-12-09, #561).
	"security": {"upkeep": 5000, "width": 16, "height": 1, "cost": 100000, "per_unit": false, "star": 2,
		"removable": false, "placement": PLACE_ANYWHERE, "limit": 15,
		"limit_group": "medical_security", "limit_scope": "tower"},
	"escalator": {"upkeep": 2000, "width": 8, "height": 2, "cost": 20000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ESCALATOR, "limit": 64,
		"limit_group": "stairs_escalators", "limit_scope": "tower"},
	"express_shaft": {"upkeep": 10000, "width": 6, "height": 1, "cost": 400000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_SHAFT, "limit": 24,  # unverified: reference doesn't scope 24 shafts
		"limit_group": "shafts", "limit_scope": "tower"},
	"express_car": {"capacity": 36, "width": 6, "height": 1, "cost": 150000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_CAR, "limit": 8,
		"limit_group": "", "limit_scope": "shaft"},
	"hotel_twin": {"people": 2, "rent": [1200, 2400, 4000, 6000], "width": 6, "height": 1, "cost": 50000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"hotel_suite": {"people": 2, "rent": [2400, 4800, 8000, 12000], "suite": true, "needs_parking": true, "width": 10, "height": 1, "cost": 100000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"restaurant": {"width": 24, "height": 1, "cost": 200000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"retail": {"rent": [1500, 3000, 5000, 7500], "width": 12, "height": 1, "cost": 100000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 512,
		"limit_group": "parking_shops", "limit_scope": "tower"},
	"movie_theatre": {"width": 32, "height": 2, "cost": 500000, "per_unit": false, "star": 3,
		"removable": false, "placement": PLACE_ABOVE_GROUND, "limit": 16,
		"limit_group": "theatres_halls", "limit_scope": "tower"},
	"party_hall": {"width": 24, "height": 1, "cost": 100000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 16,
		"limit_group": "theatres_halls", "limit_scope": "tower"},
	"medical": {"width": 16, "height": 1, "cost": 500000, "per_unit": false, "star": 3,
		"removable": false, "placement": PLACE_ABOVE_GROUND, "limit": 15,
		"limit_group": "medical_security", "limit_scope": "tower"},
	"recycling": {"upkeep": 10000, "width": 16, "height": 2, "cost": 500000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_UNDERGROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"parking_ramp": {"upkeep": 1000, "width": 4, "height": 1, "cost": 50000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_RAMP, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"parking_space": {"width": 4, "height": 1, "cost": 3000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_CHAIN, "limit": 512,
		"limit_group": "parking_shops", "limit_scope": "tower"},
	# The metro station (#325, #361). The reference has a 3 floor station at B8-B10 from star 4; ours is a single
	# basement floor spanning the whole tower (width 400 is the Classic lot's; Rooms.width_of gives the lot's width, #621), on any
	# basement floor with no rooms on it, from star 3 (the owner wants transit earlier). One per tower and permanent.
	# A flat $3,000,000 for the whole floor (our own tunable; the reference price scaled by width would be $12.5M),
	# and it carries its own floor, so there is no floor-slab charge. The upkeep is our own tunable.
	"metro": {"upkeep": 8000, "width": 400, "height": 1, "cost": 3000000, "per_unit": false, "star": 3,
		"removable": false, "placement": PLACE_UNDERGROUND, "limit": 1,
		"limit_group": "", "limit_scope": "tower"},
	"cathedral": {"width": 32, "height": 1, "cost": 3000000, "per_unit": false, "star": 5,
		"removable": false, "placement": PLACE_TOP_FLOOR, "limit": 1,
		"limit_group": "", "limit_scope": "tower"},
	# Our own kinds (M13, #291; not in the reference, every number a tunable). Sized and priced between
	# fast food (100k, 16 wide, star 1) and the restaurant (200k, 24 wide, star 3).
	"gym": {"staff": 4, "width": 16, "height": 1, "cost": 120000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"daycare": {"staff": 3, "width": 12, "height": 1, "cost": 80000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# School (#370): the daycare's older sibling, children of school age, weekdays. 24 places, star 3, $150,000.
	"school": {"staff": 4, "width": 16, "height": 1, "cost": 150000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Rental apartment (#379, our own kind): a home that is rented, not sold. Two residents move in over days (apartments.gd),
	# pay rent on the quarterly cycle at four levels (default the third, $4,000), and some move out over time. Every number a tunable.
	"apartment": {"people": 2, "rent": [2000, 3000, 4000, 6000], "width": 12, "height": 1, "cost": 50000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Condo sizes (#369, own design, every number a tunable): sold homes like the condo. The studio is small and cheap,
	# the penthouse big and dear and only above floor 20 (Rooms.TOO_LOW). Appended last so saved catalogue ids stay valid.
	"studio": {"people": 1, "width": 10, "height": 1, "cost": 50000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"penthouse": {"people": 5, "width": 24, "height": 1, "cost": 140000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Family condos (#321, own design, every number a tunable): two or three standard condos joined into one home, made by
	# joining and never built directly (not PLACEABLE). Bigger households (5 and 6 residents against 3), a sale price a
	# little above the parts: $190,000 against $160,000, and $300,000 against $240,000. Appended last so saved ids stay valid.
	"condo_double": {"people": 5, "width": 32, "height": 1, "cost": 190000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"condo_triple": {"people": 6, "width": 48, "height": 1, "cost": 300000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Assisted living (#378, own design, every number a tunable): a rented home for seniors only. Four residents,
	# steady low rent (default the third level, $2,500, lowered from $3,000 in the 2026-12-12 gameplay review), low turnover (apartments.gd). Without a clinic or medical room
	# within 5 floors their mood drops (synergy.gd CARE_KINDS, mood.gd); noise counts double (noise.gd). Appended last.
	"assisted": {"people": 4, "rent": [1500, 2000, 2500, 3500], "width": 14, "height": 1, "cost": 70000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# The hospital (#377, own design, every number a tunable): an optional chain that earns from patients (hospital.gd) and
	# never gates a star. The emergency room stands alone; the operating room and imaging need an emergency room within
	# 6 floors and the ward an operating room. A room whose need fails still stands but earns nothing. Appended last.
	"emergency_room": {"staff": 6, "upkeep": 12000, "width": 20, "height": 1, "cost": 700000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"operating_room": {"staff": 5, "upkeep": 10000, "width": 16, "height": 1, "cost": 900000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower", "needs": [["emergency_room", NEEDS_NEAR, HOSPITAL_REACH]]},
	"imaging": {"staff": 3, "upkeep": 6000, "width": 14, "height": 1, "cost": 600000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower", "needs": [["emergency_room", NEEDS_NEAR, HOSPITAL_REACH]]},
	"patient_ward": {"staff": 4, "upkeep": 6000, "width": 20, "height": 1, "cost": 500000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower", "needs": [["operating_room", NEEDS_NEAR, HOSPITAL_REACH]]},
	# Ballroom and conference center (#359, own design): bookable event rooms (bookings.gd). Star 4 $600,000 and star 3 $400,000.
	"ballroom": {"staff": 6, "width": 32, "height": 1, "cost": 600000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower", "needs": [[["restaurant", "fine_dining"], NEEDS_NEAR, BALLROOM_KITCHEN_REACH]]},
	"conference_center": {"staff": 4, "width": 24, "height": 1, "cost": 400000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"clinic": {"staff": 3, "width": 12, "height": 1, "cost": 200000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Batch 2 (#292). The nightclub is the party hall's bigger, louder cousin (100k, 24 wide, star 3): dearer, with
	# a bar crew, and a star higher. Co-working is an office (40k, 9 wide) rented by the desk: dearer and wider.
	"nightclub": {"staff": 5, "width": 24, "height": 1, "cost": 250000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"coworking": {"staff": 2, "width": 16, "height": 1, "cost": 150000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Observation deck (#318, our own kind): a landmark like the cathedral, one per tower, on the top floor only
	# (rooms.gd), 32 wide, star 4. Dearer than the nightclub, cheaper than the cathedral; every number a tunable.
	# Casino (#319, our own kind): one per tower, 40 wide, star 4, open evening to early morning. The issue asked for
	# two floors; tall rooms now work above ground (#328, rooms.gd TALL_KINDS), so making it two is a later step; it is one wide floor for now.
	"casino": {"upkeep": 10000, "staff": 6, "width": 40, "height": 1, "cost": 1200000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"observation_deck": {"upkeep": 6000, "staff": 2, "width": 32, "height": 1, "cost": 800000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Helicopter pad (#409, our own kind): one per tower, on the roof (the observation deck's top-floor rule), star 3.
	# Upkeep is $6,000 a quarter (RunningCosts charges per quarter, and a quarter stayed $6,000 when it grew from 3 to 5 days, #586).
	# Its hooks (fire rescue, VIP air arrival, daily income, noise) are in fire.gd, vip.gd, helipad.gd and noise.gd.
	"helipad": {"upkeep": 6000, "width": 16, "height": 1, "cost": 400000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Everyday shops (#322, our own design). A grocery serves the tower's households; a deli is the small early-and-late shop.
	"grocery": {"staff": 3, "width": 20, "height": 1, "cost": 180000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"deli": {"staff": 1, "width": 8, "height": 1, "cost": 60000, "per_unit": false, "star": 1,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# The restaurant family (#323, our own design): five kinds beside fast food and the restaurant, each with its own hours, audience and price.
	"cafe": {"staff": 2, "width": 12, "height": 1, "cost": 90000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"pizza": {"staff": 3, "width": 16, "height": 1, "cost": 120000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"sushi": {"staff": 3, "width": 16, "height": 1, "cost": 180000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"fine_dining": {"staff": 5, "width": 20, "height": 1, "cost": 300000, "per_unit": false, "star": 4,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Modern rooms (#607, #608, our own design; every number a tunable). The data centre: a late-game contract earner,
	# underground or above, that needs a service elevator near it (degraded it pays half) and hums loudly (noise.gd).
	# The EV charging bay is a parking space (it chains, and counts for demand) that charges per car (parking_ev.gd).
	"data_centre": {"upkeep": 20000, "upkeep_summer": 8000, "staff": 2, "width": 24, "height": 1, "cost": 400000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower", "needs": [["service_shaft", NEEDS_NEAR, 3]]},
	# The solar roof (#609, our own design, solar.gd): $2,000 a unit of width (16 wide), star 2, on an open roof, so it
	# competes with the roof deck, garden and pool deck for the same space. It has no upkeep: it saves running costs.
	"solar_roof": {"width": 16, "height": 1, "cost": 32000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"parking_ev": {"upkeep": 1000, "width": 4, "height": 1, "cost": 30000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_CHAIN, "limit": 512,
		"limit_group": "parking_shops", "limit_scope": "tower"},
	"bar": {"staff": 3, "width": 14, "height": 1, "cost": 140000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ANYWHERE, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# The swimming pool (#328, our own design): two floors tall above ground (rooms.gd TALL_KINDS), a diving board below
	# and a viewing gallery above. Between the daycare (80k) and the observation deck (800k): the height is the cost.
	# Four staff, one of them the lifeguard (names.gd). Every number a tunable.
	# Bowling alley and arcade (#324, our own design): the smaller entertainment kinds beside the theatre and party hall.
	# The alley is 24 wide (between a shop's 16 and the theatre's 32), $160,000, star 3; the arcade is shop-sized, 12 wide,
	# $70,000, star 2. Both above ground; every number a tunable (docs/tuning.md).
	"bowling": {"staff": 3, "width": 24, "height": 1, "cost": 160000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"arcade": {"staff": 1, "width": 12, "height": 1, "cost": 70000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	# Outdoor spaces (#320, our own design, outdoors.gd): each on a roof open to the sky (the top of the tower or a setback).
	# Stars 2 to 3 so a modest tower can have one; costs sit between a shop and the observation deck. Every number a tunable.
	"roof_deck": {"upkeep": 3000, "width": 16, "height": 1, "cost": 120000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"garden": {"upkeep": 4000, "width": 16, "height": 1, "cost": 150000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"pool_deck": {"upkeep": 6000, "width": 20, "height": 1, "cost": 300000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"playground": {"upkeep": 2000, "width": 12, "height": 1, "cost": 90000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"parcel_room": {"upkeep": 2000, "staff": 1, "width": 8, "height": 1, "cost": 40000, "per_unit": false, "star": 2,
		"removable": true, "placement": PLACE_LOBBY_FLOORS, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
	"pool": {"upkeep": 6000, "staff": 4, "width": 24, "height": 2, "cost": 700000, "per_unit": false, "star": 3,
		"removable": true, "placement": PLACE_ABOVE_GROUND, "limit": 0,
		"limit_group": "", "limit_scope": "tower"},
}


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
}


## How many looks (alternate art) a kind has, for the kinds that offer a choice (#516). Art only: every look of a
## kind has the same rent, cost, size and customers. The recipes may hold fewer looks than this while the art is
## being drawn; the view then shows look 0 for a look it lacks. Never reorder: a saved look is an index.
const LOOKS: Dictionary = {"office": 5, "restaurant": 4, "fast_food": 4, "retail": 12}


## How many looks a kind can be given; 1 for a kind with no choice.
static func look_count(room_id: String) -> int:
	return LOOKS.get(room_id, 1)


## The player-facing name of a room or tool id, e.g. "Local elevator" for "local_shaft".
static func display_name(room_id: String) -> String:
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
