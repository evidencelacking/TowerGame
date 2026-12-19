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
	if not (t.rooms.has_room(room) and CatalogueScript.is_condo(t.rooms.kind_of(room)) and t.rooms.is_sold(room)):
		return false
	if t.floors.lobby_spans().size() >= 2:  # two towers (#712): the condo is checked from its own building's lobby, not the first
		var run: Array[int] = t.grid.run_of(room)
		if not run.is_empty():
			entry_x = t.floors.entry_x_for(run[1])
	return t.tenancy.routed(t.floors, t.rooms, t.grid, room, entry_x)


## True when a worker whose home is `room` would stay housed: three stars up, the lobby routes to the sold condo. Life asks it
## before it hires a grown child, so Housing.update does not send them straight back out (#713).
static func can_house(t: Object, room: int) -> bool:
	if room == PeopleScript.NONE or not t.floors.has_lobby() or int(t.stars) < MIN_STARS:
		return false
	return _fit(t, room, t.floors.lobby_span()[0])


## The building a room stands in (0 on a one-tower lot), or -1 for none.
static func _building(t: Object, room: int) -> int:
	var run: Array[int] = t.grid.run_of(room) if room != PeopleScript.NONE and t.rooms.has_room(room) else ([] as Array[int])
	return t.floors.building_of(run[1]) if not run.is_empty() else -1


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
	if t.floors.lobby_spans().size() >= 2:
		_house_two_towers(t, open, used)
		return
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


## Two towers (#712): each worker is housed in a condo of their office's building first. The other building is allowed only
## with a sky bridge, never across the street, so with no condo free in their own and no bridge they stay unhoused. No RNG.
static func _house_two_towers(t: Object, open: Array[int], used: Dictionary) -> void:
	var people: PeopleScript = t.people
	var bridge: bool = t.floors.bridge_count() > 0
	for i in people.count():
		if people.home_of(i) != PeopleScript.NONE or people.work_of(i) == PeopleScript.NONE or people.id_at(i) % EVERY != 0:
			continue
		if t.rooms.kind_of(people.work_of(i)) != "office":
			continue
		var own := _building(t, people.work_of(i))
		var chosen := PeopleScript.NONE
		for pass_other in 2:  # the own building's condos, then (with a bridge) the other's
			if pass_other == 1 and not bridge:
				break
			for room: int in open:
				if int(used.get(room, 0)) >= t.rooms.people_in(room):
					continue
				if (_building(t, room) == own) == (pass_other == 0):
					chosen = room
					break
			if chosen != PeopleScript.NONE:
				break
		if chosen == PeopleScript.NONE:
			continue
		people.house_worker(i, chosen)
		used[chosen] = int(used.get(chosen, 0)) + 1
