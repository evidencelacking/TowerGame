extends RefCounted
## The derived caches of the simulation (#578) are never stale: Rooms.room_ids and layout_revision, Tower.refresh_reach,
## Tower._parking_spaces and the hotel's id list and free-parking count. Each is warmed first, then the layout changes,
## and the cached answer is compared with one computed afresh from the underlying data.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Hotel := preload("res://scripts/sim/hotel.gd")
const Parking := preload("res://scripts/sim/parking.gd")
const Fixtures := preload("res://tests/fixtures.gd")
const TestHotel := preload("res://tests/test_hotel.gd")


## Lobby on floors 1-2 (columns 100-163), floor 3 filled above it. Nothing else.
static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 299)
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func _fresh_ids(t: TowerSim) -> Array[int]:
	var ids: Array[int] = []
	ids.assign(t.rooms._kind_of.keys())
	ids.sort()
	return ids


static func _ids_match(t: TowerSim) -> bool:
	return t.rooms.room_ids() == _fresh_ids(t) and t.rooms.room_count() == _fresh_ids(t).size()


static func _fresh_hotels(t: TowerSim) -> Array[int]:
	var ids: Array[int] = []
	for id: int in _fresh_ids(t):
		if Hotel.is_hotel_kind(t.rooms.kind_of(id)):
			ids.append(id)
	return ids


static func _hotels_match(t: TowerSim) -> bool:
	return t.hotel._hotel_ids() == _fresh_hotels(t)


static func _cut(t: TowerSim, id: int) -> bool:
	return t.rooms.cut_off.has(id)


static func run(check: Callable) -> void:
	_room_ids(check)
	_reach(check)
	_parking(check)
	_hotel_list(check)
	_parking_free(check)


static func _room_ids(check: Callable) -> void:
	var t := _tower()
	check.call(_ids_match(t), "room_ids: an empty tower has no ids")
	var rev := t.rooms.layout_revision
	var a := _put(t, "office", 3, 100)
	check.call(a == Rooms.OK and _ids_match(t) and t.rooms.layout_revision > rev, "room_ids: a placed room is listed and bumps the layout revision")
	_put(t, "office", 3, 110)
	_put(t, "condo", 3, 130)
	check.call(_ids_match(t) and t.rooms.room_count() == 3, "room_ids: three placed rooms are listed ascending")
	# Bulldoze.
	var before := t.rooms.room_ids().duplicate()
	rev = t.rooms.layout_revision
	check.call(t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, 3, 110) == Rooms.OK, "room_ids: a bulldoze goes through")
	check.call(_ids_match(t) and t.rooms.room_ids().size() == before.size() - 1 and t.rooms.layout_revision > rev, "room_ids: a bulldozed room drops out")
	# Replace.
	t.rooms.room_ids()
	rev = t.rooms.layout_revision
	check.call(t.rooms.replace_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("condo"), 3, 100) == Rooms.OK, "room_ids: a replace goes through")
	check.call(_ids_match(t) and t.rooms.layout_revision > rev, "room_ids: a replaced room's new id is listed and the old one is gone")
	# Fire destroys.
	var victim := t.grid.cell_at(3, 130)
	t.rooms.room_ids()
	rev = t.rooms.layout_revision
	t.destroy_room(victim)
	check.call(_ids_match(t) and not t.rooms.room_ids().has(victim) and t.rooms.layout_revision > rev, "room_ids: a destroyed room drops out")
	# Join and split.
	var j := _tower()
	_put(j, "condo", 3, 100)
	var first := j.rooms.last_placed
	_put(j, "condo", 3, 116)
	var second := j.rooms.last_placed
	j.rooms.room_ids()
	rev = j.rooms.layout_revision
	check.call(j.rooms.join(j.grid, j.floors, j.ledger, 0, [first, second] as Array[int]) == Rooms.OK, "room_ids: two condos join")
	check.call(_ids_match(j) and j.rooms.room_count() == 1 and not j.rooms.room_ids().has(first) and j.rooms.layout_revision > rev, "room_ids: a join lists the one home and none of its parts")
	var home := j.rooms.room_ids()[0]
	rev = j.rooms.layout_revision
	check.call(j.rooms.split(j.grid, j.floors, j.ledger, 0, home) == Rooms.OK, "room_ids: the home splits")
	check.call(_ids_match(j) and j.rooms.room_count() == 2 and not j.rooms.room_ids().has(home) and j.rooms.layout_revision > rev, "room_ids: a split lists the standard condos and not the home")
	# Stairs are rooms too.
	j.rooms.room_ids()
	check.call(j.rooms.place_stairs(j.grid, j.floors, j.ledger, 0, 1, 100) == Rooms.OK and _ids_match(j), "room_ids: a flight of stairs is listed")
	# Save and load: a loaded tower lists the loaded ids, whatever its cache held.
	var saved := t.save()
	var loaded := _tower()
	_put(loaded, "office", 3, 200)
	_put(loaded, "office", 3, 220)
	loaded.rooms.room_ids()
	check.call(loaded.load_state(saved), "room_ids: the save loads")
	check.call(_ids_match(loaded) and loaded.rooms.room_ids() == t.rooms.room_ids(), "room_ids: after a load the ids are the saved ones, not the stale cache")
	check.call(loaded.rooms.room_ids() == _fresh_ids(t), "room_ids: and they match a fresh sort of the source tower")
	# Loading an empty tower over a full one.
	var empty_save := TowerSim.new(1).save()
	check.call(loaded.load_state(empty_save) and _ids_match(loaded) and loaded.rooms.room_count() == 0, "room_ids: loading an empty tower empties the list")


static func _reach(check: Callable) -> void:
	var t := _tower()
	_put(t, "office", 3, 100)
	var office := t.grid.cell_at(3, 100)
	t.step()
	check.call(_cut(t, office), "reach: with no link the office is cut off")
	check.call(t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100) == Rooms.OK and t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104) == Rooms.OK, "reach: two flights place")
	t.step()
	check.call(not _cut(t, office), "reach: the very next tick after the link is added the office is reachable")
	check.call(t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, 2, 104) == Rooms.OK, "reach: the upper flight is bulldozed")
	t.step()
	check.call(_cut(t, office), "reach: the very next tick after the link is cut the office is cut off")
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	t.step()
	check.call(not _cut(t, office), "reach: a rebuilt link reaches it again the next tick")
	# A new room built beside a working link is judged on the next tick.
	_put(t, "office", 3, 120)
	var second := t.grid.cell_at(3, 120)
	t.step()
	check.call(not _cut(t, second), "reach: a room placed beside a working link is reachable on the next tick")
	# A shaft stop switched off changes routes only (route_revision), not the floors.
	var s := _tower()
	_put(s, "office", 3, 140)
	var shop := s.grid.cell_at(3, 140)
	Fixtures.connect_floors(s, 3)
	s.step()
	check.call(not _cut(s, shop), "reach: a lift to floor 3 reaches the office")
	var shaft: int = s.rooms.shaft_ids()[0]
	var route := s.rooms.route_revision
	check.call(s.rooms.set_shaft_stop(shaft, 3, false) == Rooms.OK and s.rooms.route_revision > route, "reach: the lift's floor 3 stop is switched off")
	s.step()
	check.call(_cut(s, shop), "reach: the next tick after a stop is switched off the office is cut off")
	check.call(s.rooms.set_shaft_stop(shaft, 3, true) == Rooms.OK, "reach: the stop is switched on again")
	s.step()
	check.call(not _cut(s, shop), "reach: the next tick after it is back on the office is reachable")
	# A save loaded over a tower with another verdict recomputes it.
	var linked := _tower()
	_put(linked, "office", 3, 100)
	linked.rooms.place_stairs(linked.grid, linked.floors, linked.ledger, 0, 1, 100)
	linked.rooms.place_stairs(linked.grid, linked.floors, linked.ledger, 0, 2, 104)
	linked.step()
	var other := _tower()
	_put(other, "office", 3, 100)
	other.step()
	check.call(_cut(other, other.grid.cell_at(3, 100)), "reach: the unlinked copy has its office cut off")
	check.call(other.load_state(linked.save()) and not _cut(other, other.grid.cell_at(3, 100)), "reach: after loading a linked save the office is reachable")


static func _parking(check: Callable) -> void:
	var t := _tower()
	_put(t, "parking_ramp", -1, 110)
	t.step()
	check.call(t._parking_spaces() == 0, "parking: a ramp alone has no spaces")
	check.call(_put(t, "parking_space", -1, 114) == Rooms.OK, "parking: a space is built")
	check.call(t._parking_spaces() == 1 and Parking.working_spaces(t.rooms, t.grid) == 1, "parking: the same tick it is built it counts")
	_put(t, "parking_space", -1, 118)
	check.call(t._parking_spaces() == 2, "parking: a second space counts the same tick")
	check.call(t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, -1, 114) == Rooms.OK, "parking: the first space is bulldozed")
	check.call(t._parking_spaces() == Parking.working_spaces(t.rooms, t.grid) and t._parking_spaces() == 0, "parking: the same tick it goes the far space is cut off too")
	_put(t, "parking_space", -1, 114)
	check.call(t._parking_spaces() == 2, "parking: rebuilding it revives both the same tick")
	var ramp := t.grid.cell_at(-1, 110)
	t.destroy_room(ramp)
	check.call(t._parking_spaces() == Parking.working_spaces(t.rooms, t.grid) and t._parking_spaces() == 0, "parking: a destroyed ramp ends the spaces the same tick")
	t.step()
	check.call(t._parking_spaces() == 0, "parking: the next tick agrees")
	# A save loaded at the same tick number but with another layout.
	var a := _tower()
	_put(a, "parking_ramp", -1, 110)
	_put(a, "parking_space", -1, 114)
	a.step()
	var b := _tower()
	_put(b, "parking_ramp", -1, 110)
	b.step()
	check.call(b._parking_spaces() == 0 and b.tick == a.tick, "parking: the second tower has no space at the same tick")
	check.call(b.load_state(a.save()) and b._parking_spaces() == 1, "parking: after a load the saved space counts")


static func _hotel_list(check: Callable) -> void:
	var t := _tower()
	check.call(_hotels_match(t) and t.hotel._hotel_ids().is_empty(), "hotel ids: none in an empty tower")
	var rev := t.rooms.layout_revision
	check.call(_put(t, "hotel_single", 3, 100) == Rooms.OK, "hotel ids: a hotel room is built")
	check.call(_hotels_match(t) and t.hotel._hotel_ids().size() == 1 and t.rooms.layout_revision > rev, "hotel ids: it is listed the same tick")
	_put(t, "office", 3, 110)
	_put(t, "hotel_twin", 3, 120)
	check.call(_hotels_match(t) and t.hotel._hotel_ids().size() == 2, "hotel ids: only hotel rooms are listed")
	check.call(t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, 3, 100) == Rooms.OK, "hotel ids: a bulldoze goes through")
	check.call(_hotels_match(t) and t.hotel._hotel_ids().size() == 1, "hotel ids: a bulldozed hotel room drops out the same tick")
	var twin := t.grid.cell_at(3, 120)
	t.destroy_room(twin)
	check.call(_hotels_match(t) and t.hotel._hotel_ids().is_empty(), "hotel ids: a destroyed hotel room drops out the same tick")
	_put(t, "hotel_single", 3, 100)
	check.call(t.hotel._hotel_ids().size() == 1, "hotel ids: and a rebuilt one is back")
	check.call(t.rooms.replace_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("hotel_twin"), 3, 100) == Rooms.OK, "hotel ids: a hotel room is replaced")
	check.call(_hotels_match(t) and t.hotel._hotel_ids().size() == 1 and t.hotel._hotel_ids()[0] == t.grid.cell_at(3, 100), "hotel ids: the replacement is listed, not the old id")
	var loaded := _tower()
	_put(loaded, "hotel_single", 3, 200)
	_put(loaded, "hotel_single", 3, 210)
	loaded.hotel._hotel_ids()
	check.call(loaded.load_state(t.save()), "hotel ids: the save loads")
	check.call(_hotels_match(loaded) and loaded.hotel._hotel_ids() == _fresh_hotels(t), "hotel ids: after a load they are the saved hotel rooms")


static func _parking_free(check: Callable) -> void:
	var meta: Array = []
	var t := TestHotel._booked("hotel_suite", true, true, meta)
	check.call(t != null, "parking_free: a suite is booked on some seed")
	if t == null:
		return
	check.call(t.hotel.parking_free() == 0, "parking_free: the space is held once the suite has checked in")
	check.call(t.hotel._parking_free_run() == 0, "parking_free: the per-run count agrees with it, not a stale one")
	TestHotel._step_to(t, 11 * 60, 1)
	check.call(t.hotel.parking_free() == 1 and t.hotel._parking_free_run() == 1, "parking_free: after check-out the space is free again in both")
	var suite := TestHotel._room(t)
	check.call(t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, 3, 110) == Rooms.OK and not t.rooms.has_room(suite), "parking_free: the suite is bulldozed")
	check.call(t.hotel.parking_free() == 1, "parking_free: the space stays free with no suite")
