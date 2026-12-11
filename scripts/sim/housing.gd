## Workers living in the tower (#83, part 2). From star 3 up, one office worker in ten (worker id % 10 == 0, no RNG) takes a
## free resident slot in a reachable sold condo of the same tower. Their home becomes that condo, so they commute inside the
## building and never enter from the lobby edge. They are still workers: the population breakdown, and so the star gate
## (#68), counts them as workers, never as condo residents. If the condo is sold back, burned out or cut off, or the rating
## falls below star 3, they go back to commuting from outside.
## Derived from people's home and work fields (a person with both is housed), so nothing extra is saved.

const PeopleScript := preload("res://scripts/sim/people.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const MIN_STARS := 3  ## The rating from which workers are housed.
const EVERY := 10  ## One worker in this many is housed (worker id % EVERY == 0).


## True when a worker can live in this room now: a sold, uncharred condo the lobby routes to.
static func _fit(t: Object, room: int, entry_x: int) -> bool:
	return t.rooms.has_room(room) and CatalogueScript.is_condo(t.rooms.kind_of(room)) and t.rooms.is_sold(room) \
			and t.tenancy.routed(t.floors, t.rooms, t.grid, room, entry_x)


## Run once a day: sends the housed back out where their home no longer fits, then houses the next workers in id order.
static func update(t: Object) -> void:
	var people: PeopleScript = t.people
	var entry_x: int = 0
	var lobby: bool = t.floors.has_lobby()
	if lobby:
		entry_x = t.floors.lobby_span()[0]
	var on: bool = lobby and int(t.stars) >= MIN_STARS
	var fit: Dictionary = {}  # room -> bool, one answer per condo per pass
	var used: Dictionary = people.home_counts()
	for i in people.count():
		var home := people.home_of(i)
		if home == PeopleScript.NONE or people.work_of(i) == PeopleScript.NONE:
			continue
		if not fit.has(home):
			fit[home] = on and _fit(t, home, entry_x)
		if not fit[home]:
			people.unhouse_worker(i)
			used[home] = int(used.get(home, 0)) - 1
	if not on:
		return
	var open: Array[int] = []  # condos with a free slot, in room id order
	for room in t.rooms.room_ids():
		if int(used.get(room, 0)) < t.rooms.people_in(room) and _fit(t, room, entry_x):
			open.append(room)
	var at := 0
	for i in people.count():
		if at >= open.size():
			return
		if people.home_of(i) != PeopleScript.NONE or people.work_of(i) == PeopleScript.NONE or people.id_at(i) % EVERY != 0:
			continue
		if t.rooms.kind_of(people.work_of(i)) != "office":
			continue
		var room := open[at]
		people.house_worker(i, room)
		used[room] = int(used.get(room, 0)) + 1
		if int(used[room]) >= t.rooms.people_in(room):
			at += 1
