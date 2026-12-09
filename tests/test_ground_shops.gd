extends RefCounted
## Food and shop kinds may stand on floor 1 beside the lobby (#549, owner ruling 2026-12-04); everything else stays refused
## there, the lobby cannot be placed over them, and they are reached from the lobby on foot.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Floors := preload("res://scripts/sim/floors.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")

const ALLOWED: Array[String] = ["fast_food", "restaurant", "retail", "cafe", "pizza", "sushi", "fine_dining", "bar", "grocery", "deli"]
const REFUSED: Array[String] = ["office", "condo", "hotel_single", "hotel_twin", "hotel_suite", "movie_theatre", "party_hall", "medical", "gym", "daycare", "nightclub", "pool", "bowling", "arcade", "security", "housekeeping", "coworking"]
const SHOP_X := 164  ## The first column right of the lobby (100-163).
const DAY_STEPS := 3000  ## A fixed number of ticks, so the determinism run ends.


static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	assert(t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2) == Floors.OK, "the lobby builds")
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x, 5)


static func run(check: Callable) -> void:
	for kind in ALLOWED:
		var t := _tower()
		var before := t.ledger.balance
		var code := _put(t, kind, 1, SHOP_X)
		var width: int = Catalogue.field(kind, "width")
		check.call(code == Rooms.OK and t.rooms.room_count() == 1, "%s places on floor 1 beside the lobby (code %d)" % [kind, code])
		check.call(before - t.ledger.balance == Catalogue.cost(kind) + width * Catalogue.FLOOR_COST_PER_UNIT, "%s on floor 1 pays the room and its floor units" % kind)
		check.call(_put(_tower(), kind, 1, 120) == Rooms.OVERLAPS_LOBBY, "%s on floor 1 over the lobby is refused" % kind)
	for kind in REFUSED:
		var t := _tower()
		check.call(_put(t, kind, 1, SHOP_X) == Rooms.LOBBY_FLOOR and t.rooms.room_count() == 0, "%s stays refused on floor 1" % kind)
	check.call(_put(_tower(), "casino", 1, SHOP_X) == Rooms.LOBBY_FLOOR, "a two-floor room stays refused on floor 1")

	# A lobby drag over a shop is refused and changes nothing; a drag touching it only at the edge is fine.
	var t2 := _tower()
	check.call(_put(t2, "deli", 1, SHOP_X) == Rooms.OK, "a deli beside the lobby")
	var before_units: int = t2.floors.unit_count()
	var drag: Dictionary = t2.floors.check_lobby(1, SHOP_X, SHOP_X + 5, 2, t2.grid)
	check.call(drag["reason"] == Floors.LOBBY_OVER_ROOM, "widening the lobby over the deli is refused (%d)" % int(drag["reason"]))
	check.call(t2.floors.build_lobby(t2.ledger, 0, 1, SHOP_X, SHOP_X + 5, 2, t2.grid) == Floors.LOBBY_OVER_ROOM and t2.floors.unit_count() == before_units, "the refused lobby drag builds nothing")
	var clear: Dictionary = t2.floors.check_lobby(1, 96, 99, 2, t2.grid)
	check.call(clear["reason"] == Floors.OK, "a drag on the far side widens the lobby (%d)" % int(clear["reason"]))

	# #561: a floor-1 shop must touch the lobby, directly or through a chain of floor-1 shops.
	var t3 := _tower()
	check.call(_put(t3, "deli", 1, SHOP_X + 2) == Rooms.NOT_ON_LOBBY, "a free-standing floor-1 shop is refused")
	var ghost: Dictionary = t3.rooms.check_place(t3.grid, t3.floors, "deli", 1, SHOP_X + 2)
	check.call(Ghost.reason_text("rooms", ghost["reason"]) == "Ground-floor shops must open onto the lobby", "the ghost says why")
	check.call(_put(t3, "deli", 1, 300) == Rooms.NOT_ON_LOBBY and t3.rooms.room_count() == 0, "a shop far from the lobby is refused and nothing is built")
	check.call(_put(t3, "fast_food", 1, SHOP_X) == Rooms.OK and _put(t3, "retail", 1, SHOP_X + 16) == Rooms.OK and _put(t3, "deli", 1, SHOP_X + 28) == Rooms.OK, "a chain of shops touching the lobby builds")
	check.call(_put(t3, "cafe", 1, 100 - 12) == Rooms.OK, "a shop touching the lobby's left edge is allowed")
	check.call(_put(t3, "bar", 1, SHOP_X + 28 + 12) == Rooms.NOT_ON_LOBBY, "a gap past the end of the chain is refused")
	# Bulldozing the lobby, or a shop that would strand others, is refused with a reason.
	check.call(t3.rooms.bulldoze(t3.grid, t3.floors, t3.ledger, 0, 1, 120) == Rooms.PERMANENT, "the lobby cannot be bulldozed")
	var middle: Dictionary = t3.rooms.check_bulldoze(t3.grid, t3.floors, 1, SHOP_X + 16)
	check.call(middle["reason"] == Rooms.STRANDS_SHOPS and Ghost.reason_text("bulldoze", middle["reason"]) != "Cannot build here", "bulldozing the middle shop would strand the deli: refused with a reason")
	var count: int = t3.rooms.room_count()
	check.call(t3.rooms.bulldoze(t3.grid, t3.floors, t3.ledger, 0, 1, SHOP_X + 16) == Rooms.STRANDS_SHOPS and t3.rooms.room_count() == count, "the refused bulldoze removes nothing")
	check.call(t3.rooms.bulldoze(t3.grid, t3.floors, t3.ledger, 0, 1, SHOP_X + 28) == Rooms.OK, "the end of the chain can go")
	check.call(t3.rooms.bulldoze(t3.grid, t3.floors, t3.ledger, 0, 1, SHOP_X + 16) == Rooms.OK, "then the middle shop can go")

	# Replace runs the same strand guard against the post-replace layout (#561).
	var t4 := _tower()
	check.call(_put(t4, "fast_food", 1, SHOP_X) == Rooms.OK and _put(t4, "retail", 1, SHOP_X + 16) == Rooms.OK and _put(t4, "deli", 1, SHOP_X + 28) == Rooms.OK, "a chain for the replace checks")
	var narrow_mid: Dictionary = t4.rooms.check_replace(t4.grid, t4.floors, t4.ledger.balance, "deli", 1, SHOP_X + 16)
	check.call(narrow_mid["reason"] == Rooms.STRANDS_SHOPS, "replacing the middle shop with a narrower one strands the deli (%d)" % int(narrow_mid["reason"]))
	var narrow_first: Dictionary = t4.rooms.check_replace(t4.grid, t4.floors, t4.ledger.balance, "deli", 1, SHOP_X)
	check.call(narrow_first["reason"] == Rooms.STRANDS_SHOPS, "replacing the lobby-adjacent shop with a narrower one strands the rest (%d)" % int(narrow_first["reason"]))
	var same_width: Dictionary = t4.rooms.check_replace(t4.grid, t4.floors, t4.ledger.balance, "cafe", 1, SHOP_X + 16)
	check.call(same_width["reason"] == Rooms.OK, "a same-width swap in the middle is still allowed (%d)" % int(same_width["reason"]))
	var end_narrow: Dictionary = t4.rooms.check_replace(t4.grid, t4.floors, t4.ledger.balance, "pizza", 1, SHOP_X + 28)
	check.call(end_narrow["reason"] != Rooms.STRANDS_SHOPS, "swapping the end of the chain strands nothing")

	# Reached on foot: shops flush against the lobby, with no lift or stairs, are never marked cut off.
	var t := _tower()
	check.call(_put(t, "fast_food", 1, SHOP_X) == Rooms.OK and _put(t, "retail", 1, SHOP_X + 16) == Rooms.OK, "a fast food and a shop beside the lobby")
	check.call(t.rooms.room_count() == 2, "both shops are placed")
	t.step()
	check.call(t.rooms.cut_off.is_empty(), "ground-floor shops are reached from the lobby with no lift or stairs")
	# The control: the same shop on floor 3 with no stairs is cut off, so an empty set above means something.
	var up := _tower()
	up.floors.fill_span(3, 100, 163)
	check.call(_put(up, "fast_food", 3, 100) == Rooms.OK, "a fast food on floor 3")
	up.step()
	check.call(up.rooms.cut_off.size() == 1, "the control shop on floor 3 with no stairs is cut off")

	# Determinism: the same tower built twice hashes the same after the same ticks.
	var a := _day()
	var b := _day()
	check.call(a == b and a != 0, "a tower with ground-floor shops runs the same twice (%d)" % a)


static func _day() -> int:
	var t := _tower()
	_put(t, "fast_food", 1, SHOP_X)
	_put(t, "retail", 1, SHOP_X + 16)
	for i in DAY_STEPS:
		t.step()
	return t.state_hash()
