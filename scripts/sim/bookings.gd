class_name Bookings
extends RefCounted
## Bookable event rooms (#359, our own design, every number an unverified tunable): the ballroom and the
## conference center. Pure and stateless. Bookings are automatic: every window a room's needs are met, it is
## booked (Commerce._serve_booking does the serving; the guests and the fee are in Commerce.PROFILES).
## Needs: the ballroom needs a kitchen (a restaurant or fine dining room) within 10 floors, a catalogue "needs" entry
## checked per room by Rooms.service_degraded; the conference center and party hall need a hotel room in the tower; without one it takes no bookings. A room no route reaches does not count.

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")

const BALLROOM := "ballroom"
const CONFERENCE := "conference_center"
const PARTY_HALL := "party_hall"
const KINDS: Array[String] = [BALLROOM, CONFERENCE, PARTY_HALL]
## Ours, owner 2026-12-17, #359 (tunable first values): the ballroom and the conference center take a booking only while at
## least MIN_OCCUPANCY_PERCENT of the tower's reachable hotel rooms hold guests. 3 or more reachable hotel rooms within
## DISTRICT_FLOORS floors of the room add DISTRICT_PERCENT to its takings (the hotel district).
const EVENT_KINDS: Array[String] = [BALLROOM, CONFERENCE]
const MIN_OCCUPANCY_PERCENT := 25
const DISTRICT_ROOMS := 3
const DISTRICT_FLOORS := 10
const DISTRICT_PERCENT := 5


static func is_bookable(kind: String) -> bool:
	return KINDS.has(kind)


## The kinds, any one of which meets the room's need.
static func needed_kinds(kind: String) -> Array[String]:
	if kind == CONFERENCE or kind == PARTY_HALL:
		return HotelScript.KINDS
	return []


## A short phrase for the need, shown in the room panel.
static func need_text(kind: String) -> String:
	if kind == CONFERENCE or kind == PARTY_HALL:
		return "a hotel room"
	return ""


static func needs_met(kind: String, rooms: RoomsScript) -> bool:
	var needed := needed_kinds(kind)
	if needed.is_empty():
		return true
	for id in rooms.room_ids():
		if needed.has(rooms.kind_of(id)) and not rooms.is_cut_off(id):
			return true
	return false


## Percent (0 to 100, rounded down) of the tower's reachable hotel rooms that hold guests: a hotel room with a guest homed in it.
## 0 when there is no reachable hotel room.
static func hotel_occupancy_percent(rooms: RoomsScript, people: PeopleScript) -> int:
	var total := 0
	var held: Dictionary = {}
	for i in people.count():
		var home := people.home_of(i)
		if home != PeopleScript.NONE and rooms.has_room(home) and HotelScript.is_hotel_kind(rooms.kind_of(home)):
			held[home] = true
	var occupied := 0
	for id in rooms.room_ids():
		if HotelScript.is_hotel_kind(rooms.kind_of(id)) and not rooms.is_cut_off(id):
			total += 1
			if held.has(id):
				occupied += 1
	return occupied * 100 / total if total > 0 else 0


## True when the booking's hotel occupancy rule holds (the ballroom and conference center only; the party hall has none).
static func occupancy_met(kind: String, rooms: RoomsScript, people: PeopleScript) -> bool:
	return not EVENT_KINDS.has(kind) or hotel_occupancy_percent(rooms, people) >= MIN_OCCUPANCY_PERCENT


## The hotel-district bonus, in percent, on one event room's takings: DISTRICT_PERCENT when DISTRICT_ROOMS or more reachable
## hotel rooms stand within DISTRICT_FLOORS floors of it, else 0.
static func district_percent(rooms: RoomsScript, grid: GridScript, id: int) -> int:
	if not EVENT_KINDS.has(rooms.kind_of(id)):
		return 0
	var here: int = grid.run_of(id)[0]
	var near := 0
	for other in rooms.room_ids():
		if HotelScript.is_hotel_kind(rooms.kind_of(other)) and not rooms.is_cut_off(other) and grid.has_occupant(other):
			if absi(int(grid.run_of(other)[0]) - here) <= DISTRICT_FLOORS:
				near += 1
	return DISTRICT_PERCENT if near >= DISTRICT_ROOMS else 0
