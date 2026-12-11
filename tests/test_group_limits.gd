extends RefCounted
## The shared per-tower limits (#21): medical and security share 15, movie theatres and party halls share 16, retail and
## parking spaces share 512. Each group places up to its limit and refuses one more; a replace counts as the new kind.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")

static var last_refusal := 0
const TOP_FLOOR := 40  ## The test tower is built across floors 2 to here; _fill stops (and the count fails) if it runs out.


## A tower with every floor from 2 to TOP_FLOOR built across, so rooms stack anywhere.
static func _tower() -> TowerSim:
	var t := TowerSim.new(7, 2000000000)
	for f in range(2, TOP_FLOOR + 1):
		t.floors.fill_span(f, 0, 399)
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


## Places up to `count` rooms of the kinds in turn, packed left to right, one row every two floors (theatres are two floors tall) from floor 2. Stops at the
## first refusal or the top floor. Returns the count placed; the next free spot is left in `spot` as [floor, x].
static func _fill(t: TowerSim, kinds: Array[String], count: int, spot: Array) -> int:
	var placed := 0
	var floor_number := 2
	var x := 0
	while placed < count and floor_number <= TOP_FLOOR:
		var kind: String = kinds[placed % kinds.size()]
		var width: int = Catalogue.field(kind, "width")
		if x + width > 400:
			floor_number += 2
			x = 0
			continue
		var refused := _put(t, kind, floor_number, x)
		if refused != Rooms.OK:
			last_refusal = refused
			break
		placed += 1
		x += width
	var next_kind: String = kinds[placed % kinds.size()]
	if x + int(Catalogue.field(next_kind, "width")) > 400:
		floor_number += 2
		x = 0
	spot.assign([floor_number, x])
	return placed


static func run(check: Callable) -> void:
	check.call(Ghost.ROOM_TEXT.has(Rooms.GROUP_FULL), "group limits: the ghost explains the refusal")
	var groups := {"medical_security": 15, "theatres_halls": 16, "parking_shops": 512}
	for group: String in groups:
		var limit: int = groups[group]
		var members: Array[String] = []
		for id: String in Catalogue.IDS:
			if Catalogue.field(id, "limit_group") == group and Rooms.PLACEABLE.has(id) and id != "parking_space" and id != "parking_ev":
				members.append(id)
		check.call(not members.is_empty() and int(Catalogue.field(members[0], "limit")) == limit, "%s: catalogue limit is %d" % [group, limit])
		var t := _tower()
		var spot: Array = []
		var fillers: Array[String] = []
		for kind: String in members:
			if not Rooms.TALL_KINDS.has(kind):
				fillers.append(kind)
		var theatres := 1 if group == "theatres_halls" else 0  # a theatre must touch another, so exactly one goes in
		var placed := _fill(t, fillers, limit - theatres, spot)
		if theatres == 1 and _put(t, "movie_theatre", 10, 0) == Rooms.OK:
			placed += 1
		check.call(placed == limit and t.rooms.room_count() == limit, "%s: %d place (got %d, refused %d)" % [group, limit, placed, last_refusal])
		for kind: String in members:
			var again: Dictionary = t.rooms.check_place(t.grid, t.floors, kind, int(spot[0]), int(spot[1]))
			check.call(again["reason"] == Rooms.GROUP_FULL, "%s: one more %s is refused (%d)" % [group, kind, again["reason"]])
		var before := t.ledger.balance
		check.call(_put(t, members[0], int(spot[0]), int(spot[1])) == Rooms.GROUP_FULL and t.ledger.balance == before and t.rooms.room_count() == limit, "%s: the refused placement changes nothing" % group)
	# Rooms outside the group are not held back, and a replace counts as the new kind.
	var t2 := _tower()
	var spot2: Array = []
	var halls: Array[String] = ["party_hall"]
	check.call(_fill(t2, halls, 15, spot2) == 15, "replace: 15 halls place")
	check.call(_put(t2, "office", 30, 0) == Rooms.OK, "replace: an office is no part of the group")
	check.call(_put(t2, "movie_theatre", 31, 0) == Rooms.OK, "replace: the 16th theatre or hall places")
	check.call(_put(t2, "party_hall", 34, 0) == Rooms.GROUP_FULL, "replace: the 17th is refused")
	var office_swap: Dictionary = t2.rooms.check_replace(t2.grid, t2.floors, t2.ledger.balance, "party_hall", 30, 0)
	check.call(office_swap["reason"] == Rooms.GROUP_FULL, "replace: an office cannot become a hall when full (%d)" % office_swap["reason"])
