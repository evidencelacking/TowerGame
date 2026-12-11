class_name Parcels
extends RefCounted
## The parcel room (#606, our own design; every number is an UNVERIFIED tunable). Integers only, and no random draw: who a
## courier visits is a pure function of the tenants, the day and the courier's number, so two runs agree.
##
## On weekdays at SPAWN_MINUTE couriers bring parcels for the tower's office workers and condo residents, one courier per
## PEOPLE_PER_COURIER of them, and only once the tower holds more than MIN_PEOPLE of them, so an early tower sees no spike.
## A tenant is an office worker (the office they work in) or a condo resident (their condo, when they have no work room).
##
## With no parcel room each courier is a real person (People.add_courier) who rides the elevators to a tenant's room and back
## to the street: real trips that load the cars at the lunch rush. A parcel room on a lobby floor takes the parcels of up to
## ROOM_CAPACITY people with no ride: its couriers stop at the room and tenants collect on their normal trip home. Above the
## rooms' capacity the remaining couriers ride, so a second room is a real choice. Tenants whose parcels a room took get
## MOOD_BONUS mood (Mood reads is_served). Having no room costs nothing beyond the traffic.
##
## A parcel room serves the whole tower (there is no range); it counts only while it stands, is not burned out, cut off from the
## lobby or flooded. Tenant rooms are served whole, in room id order, while their people fit in the rooms' capacity.
##
## Saved: the last minute swept, then per parcel room that served people at the last delivery: room id, people served. The
## couriers are ordinary people in the people table (People.is_courier), found again when a save loads, so the room counts are
## all the new state. Derived and not saved: the set of tenant rooms served (see refresh).

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const KIND := "parcel_room"
const SPAWN_MINUTE := 720  ## 12:00, inside the lunch rush (the clock's third period starts at 11:00).
const STAY_MINUTES := 10  ## A courier who has arrived leaves this long after the couriers set out.
const STOP_MINUTE := 780  ## 13:00: a courier who has not got through by now gives up and goes back out.
const CLEAR_MINUTE := 840  ## 14:00: any courier still about is gone.
const PEOPLE_PER_COURIER := 20
const MIN_PEOPLE := 100  ## Couriers come only above this many office and condo people.
const ROOM_CAPACITY := 300  ## People whose parcels one parcel room takes.
const MOOD_BONUS := 2

var _last_minute: int = -1
var _served: Dictionary = {}  ## Parcel room id -> people whose parcels it took at the last delivery. Saved.
var _members: Dictionary = {}  ## Person id -> true for each courier alive now. Derived (rebuilt on load), not saved.
var _served_rooms: Dictionary = {}  ## Tenant room id -> true for each room the parcel rooms serve. Derived: see refresh.
var grades: RefCounted = null  ## Set by Tower: told when couriers are removed so its saved trip list does not grow.
## Counters for the view and tests: derived, not saved. Couriers due at the last delivery, and how many of them had to ride.
var couriers_today: int = 0
var rode_today: int = 0


## True when a parcel room works: placed, not burned out, not cut off from the lobby and not flooded.
static func is_open(rooms: RoomsScript, grid: GridScript, room: int) -> bool:
	return rooms.kind_of(room) == KIND and grid.has_occupant(room) and not rooms.is_charred(room) and not rooms.is_cut_off(room) and not rooms.wet.has(room)


## The ids of the working parcel rooms, in room id order.
static func open_rooms(rooms: RoomsScript, grid: GridScript) -> Array[int]:
	var out: Array[int] = []
	for id in rooms.room_ids():
		if is_open(rooms, grid, id):
			out.append(id)
	return out


## The tenant room a person's parcels go to, or NONE: the office they work in, or the condo they live in when they have no
## work room. A courier has neither, so is nobody's tenant.
static func tenant_room(rooms: RoomsScript, people: PeopleScript, i: int) -> int:
	var work := people.work_of(i)
	if work != PeopleScript.NONE:
		return work if rooms.kind_of(work) == "office" else PeopleScript.NONE
	var home := people.home_of(i)
	if home != PeopleScript.NONE and CatalogueScript.is_condo(rooms.kind_of(home)):
		return home
	return PeopleScript.NONE


## Tenants per tenant room: room id -> office workers or condo residents.
static func tenant_counts(rooms: RoomsScript, people: PeopleScript) -> Dictionary:
	var counts: Dictionary = {}
	for i in people.count():
		var room := tenant_room(rooms, people, i)
		if room != PeopleScript.NONE:
			counts[room] = int(counts.get(room, 0)) + 1
	return counts


## Couriers a tower of this many tenants gets: one per PEOPLE_PER_COURIER above MIN_PEOPLE, else none.
static func couriers_for(tenants: int) -> int:
	return tenants / PEOPLE_PER_COURIER if tenants > MIN_PEOPLE else 0


## The delivery for tenants counted per room, with rooms_open working parcel rooms, on a day of the week. A dictionary:
## "tenants", "couriers", "served" (couriers a parcel room takes), "riding" (the rest), "stops" (the tenant room each riding
## courier visits), "served_rooms" ({room: true}) and "served_people". Pure.
static func plan(counts: Dictionary, rooms_open: int, day: int) -> Dictionary:
	var ids: Array = counts.keys()
	ids.sort()
	var tenants := 0
	for id: int in ids:
		tenants += int(counts[id])
	var couriers := couriers_for(tenants)
	var capacity := rooms_open * ROOM_CAPACITY
	var served_rooms: Dictionary = {}
	var unserved: Array[int] = []
	var served_people := 0
	for id: int in ids:
		var n: int = counts[id]
		if couriers > 0 and served_people + n <= capacity:
			served_rooms[id] = true
			served_people += n
		else:
			unserved.append(id)
	var served := served_people / PEOPLE_PER_COURIER
	var riding := couriers - served
	var stops: Array[int] = []
	for k in riding:  # spread evenly over the rooms nobody collects for, a room along each day so the same ones are not always first
		stops.append(unserved[(k * unserved.size() / riding + day) % unserved.size()])
	return {"tenants": tenants, "couriers": couriers, "served": served, "riding": riding, "stops": stops, "served_rooms": served_rooms, "served_people": served_people}


## Finds which tenant rooms the parcel rooms serve now (derived, so a load and the daily mood pass call it): none while there
## are too few tenants for couriers, or no working parcel room.
func refresh(rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	_served_rooms.clear()
	var open := open_rooms(rooms, grid)
	if not open.is_empty():
		_served_rooms = plan(tenant_counts(rooms, people), open.size(), 0)["served_rooms"]


## True when the parcel rooms take this tenant room's parcels, so its people get MOOD_BONUS.
func is_served(room: int) -> bool:
	return _served_rooms.has(room)


## People a parcel room served at the last delivery (0 for none).
func served_by(room: int) -> int:
	return int(_served.get(room, 0))


func is_courier(person_id: int) -> bool:
	return _members.has(person_id)


func courier_count() -> int:
	return _members.size()


## Finds the couriers again among the people (after a load): everyone People.is_courier names.
func rebuild_members(people: PeopleScript) -> void:
	_members.clear()
	for i in people.count():
		if people.is_courier(i):
			_members[people.id_at(i)] = true


## Forgets a room that was bulldozed or replaced.
func remove_room(room: int) -> void:
	_served.erase(room)


## Per-tick step: once a minute sweeps the couriers (turns them round, removes the ones that are done) and, as the clock
## passes SPAWN_MINUTE on a weekday, sends the day's couriers.
func tick(clock: ClockScript, floors: FloorsScript, rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	var minute := clock.minute_of_day()
	if minute == _last_minute:
		return
	var prev := minute if _last_minute < 0 else (_last_minute if minute > _last_minute else -1)
	_last_minute = minute
	if not _members.is_empty():
		_sweep(minute, rooms, people)
	if prev < SPAWN_MINUTE and SPAWN_MINUTE <= minute and minute < STOP_MINUTE and clock.is_weekday() and floors.has_lobby():
		_send(clock.day_of_week(), rooms, grid, people)


## The couriers' minute: anyone idle at their tenant's room turns for the street once their stay is up; anyone idle outside
## with the day's work done is removed; a courier stuck outside with no route retries until STOP_MINUTE; at CLEAR_MINUTE (and
## in the morning, for any left from yesterday) they all go. A courier mid-trip is left alone: the trip ends where it was bound.
func _sweep(minute: int, rooms: RoomsScript, people: PeopleScript) -> void:
	var gone: Dictionary = {}
	for id: int in _members.keys():
		var i := people.index_of(id)
		if i < 0:
			_members.erase(id)
			continue
		var target := people.courier_target(i)
		if minute < SPAWN_MINUTE or minute >= CLEAR_MINUTE or not rooms.has_room(target):
			gone[id] = true
			continue
		if people.trip_state(i) != PeopleScript.TRIP_IDLE:
			continue
		var here := people.location_of(i)
		if people.goal_of(i) == PeopleScript.DEST_AWAY:
			if here == PeopleScript.NONE:
				gone[id] = true
			elif people.trip_left(i) == 0:
				people.courier_go(i, PeopleScript.DEST_AWAY)
		elif here == target:
			if minute >= SPAWN_MINUTE + STAY_MINUTES:
				people.courier_go(i, PeopleScript.DEST_AWAY)
		elif minute >= STOP_MINUTE:  # no route to the tenant: the courier gives up
			if here == PeopleScript.NONE:
				gone[id] = true
			else:
				people.courier_go(i, PeopleScript.DEST_AWAY)
		elif people.trip_left(i) == 0:
			people.courier_go(i, PeopleScript.DEST_PARCEL)
	_remove(gone, people)


func _remove(gone: Dictionary, people: PeopleScript) -> void:
	if gone.is_empty():
		return
	people.remove_persons(gone)
	if grades != null:
		grades.forget(gone)
	for id: int in gone:
		_members.erase(id)


## The day's couriers: a parcel room takes what it can, the rest ride to the tenant rooms nobody collects for.
func _send(day: int, rooms: RoomsScript, grid: GridScript, people: PeopleScript) -> void:
	_remove(_members.duplicate(), people)  # anyone left over from the last delivery goes first
	var open := open_rooms(rooms, grid)
	var delivery := plan(tenant_counts(rooms, people), open.size(), day)
	_served_rooms = delivery["served_rooms"] if not open.is_empty() else {}
	_served.clear()
	var left: int = delivery["served_people"] if not open.is_empty() else 0
	for room in open:
		var took := mini(ROOM_CAPACITY, left)
		if took > 0:
			_served[room] = took
		left -= took
	couriers_today = delivery["couriers"]
	rode_today = delivery["riding"]
	for stop: int in delivery["stops"]:
		_members[people.add_courier(stop)] = true


func state_ints() -> Array[int]:
	var served_rooms: Array = _served.keys()
	served_rooms.sort()
	var ints: Array[int] = [_last_minute, served_rooms.size()]
	for room: int in served_rooms:
		ints.append_array([room, int(_served[room])] as Array[int])
	return ints


static func rest_ints() -> Array[int]:
	return [-1, 0] as Array[int]


## What the state hash takes: nothing while no parcel room has served anyone, so a tower without one hashes as before.
func hash_ints() -> Array[int]:
	if _served.is_empty():
		return [] as Array[int]
	return state_ints()


static func valid_ints(ints: Array) -> bool:
	if ints.size() < 2:
		return false
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	if ints[0] < -1 or ints[0] >= ClockScript.MINUTES_PER_DAY or ints[1] < 0 or ints.size() != 2 + 2 * ints[1]:
		return false
	for k in range(2, ints.size(), 2):
		if ints[k] < 0 or ints[k + 1] < 1 or ints[k + 1] > ROOM_CAPACITY:
			return false
	return true


func load_ints(ints: Array) -> void:
	_last_minute = ints[0]
	_served.clear()
	for k in range(2, ints.size(), 2):
		_served[ints[k]] = ints[k + 1]
