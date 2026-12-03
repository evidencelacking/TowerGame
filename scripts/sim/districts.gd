class_name Districts
extends RefCounted
## Districts (#295, our own design; every number is an UNVERIFIED tunable). Rooms that boost each other form a
## cluster, and a big enough cluster of mixed kinds is a district with a name and a bonus.
##
## A LINK joins two placed rooms when a Synergy rule with a positive amount, a local floor reach (not tower-wide: a
## metro or a garden's takings reach everything, which would make the whole tower one district), and a person-or-
## shop effect (mood, condo demand, sales, rent; not noise or recovery) has one as its source and the other as its
## target and they are in reach. Links are undirected. A room that is cut off, closed up, burned out or unplaced
## takes no part. A DISTRICT is a connected cluster of at least MIN_ROOMS rooms of at least MIN_KINDS kinds (every
## condo size counts as the one kind "condo", as in the synergy table).
##
## Its BONUS, for every room in it: MOOD_BONUS mood for the people who live or work there (mood.gd, reason
## "district") and RENT_PERCENT percent more rent (rent.gd). The bonus is a pure function of the grid and rooms.
##
## Its NAME is a pure function of its ANCHOR, the lowest room id in the cluster: one word from each of two tables
## below. The name stays while the anchor stays; if the anchor room goes, the cluster counts as a new district.
## Saved: only the anchors of the districts already announced, so the news story is made once when one forms and
## once when one breaks up. No random draw is made.

const SynergyScript := preload("res://scripts/sim/synergy.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")

const MIN_ROOMS := 4
const MIN_KINDS := 2
const MOOD_BONUS := 2  ## Mood points, a step like the smallest synergy.
const RENT_PERCENT := 5  ## Percent of a room's daily rent.

const FIRST: Array[String] = ["Amber", "Brook", "Cedar", "Dover", "Elm", "Fennel", "Garnet", "Harbour", "Ivory", "Juniper", "Kestrel", "Linden", "Maple", "Nectar", "Orchard", "Pebble"]
const SECOND: Array[String] = ["Row", "Quarter", "Court", "Yard", "Gate", "Commons", "Terrace", "Walk"]

## The rules that make links, built on first use from the synergy table (which never changes at run time).
static var _links: Array = []
static var _kinds: Dictionary = {}

## Anchors of the districts already announced, ascending (the saved state).
var known: Array[int] = []


static func _build_links() -> void:
	if not _links.is_empty():
		return
	for rule: Array in SynergyScript.RULES:
		if int(rule[3]) <= 0 or rule[4] == SynergyScript.ANY or rule[1] == SynergyScript.EVERYONE:
			continue
		if rule[2] == SynergyScript.NOISE or rule[2] == SynergyScript.RECOVERY:
			continue
		_links.append(rule)
		_kinds[rule[0]] = true
		_kinds[rule[1]] = true


## The kind a room counts as for links and for counting kinds.
static func _norm(kind: String) -> String:
	return "condo" if CatalogueScript.is_condo(kind) else kind


## Union-find root. Every parent chain ends at a self-parented root (_join only ever points a root at a lower id).
static func _root(parent: Dictionary, id: int) -> int:
	var at := id
	while int(parent[at]) != at:
		at = int(parent[at])
	var walk := id
	while int(parent[walk]) != at:  # path compression: stops when walk is the root or a child of it
		var next := int(parent[walk])
		parent[walk] = at
		walk = next
	return at


static func _join(parent: Dictionary, a: int, b: int) -> void:
	if not parent.has(a):
		parent[a] = a
	if not parent.has(b):
		parent[b] = b
	var ra := _root(parent, a)
	var rb := _root(parent, b)
	if ra != rb:
		parent[maxi(ra, rb)] = mini(ra, rb)  # the lowest id stays the root, which is the anchor


## Every district, ascending by anchor: {"anchor", "members" (room ids ascending), "kinds" (distinct kinds), "name"}.
static func find(grid: GridScript, rooms: RoomsScript) -> Array[Dictionary]:
	_build_links()
	var by_kind: Dictionary = {}  # normalised kind -> [[id, run], ...] in id order
	for id: int in rooms.room_ids():
		var kind := _norm(rooms.kind_of(id))
		if not _kinds.has(kind) or not grid.has_occupant(id):
			continue
		if rooms.is_cut_off(id) or rooms.is_closed_up(grid, id) or rooms.is_charred(id):
			continue
		if not by_kind.has(kind):
			by_kind[kind] = []
		by_kind[kind].append([id, grid.run_of(id)])
	var parent: Dictionary = {}
	for rule: Array in _links:
		if not by_kind.has(rule[0]) or not by_kind.has(rule[1]):
			continue
		for source: Array in by_kind[rule[0]]:
			for target: Array in by_kind[rule[1]]:
				if source[0] != target[0] and SynergyScript.in_reach(target[1], source[1], rule[4], rule[5]):
					_join(parent, source[0], target[0])
	var groups: Dictionary = {}  # anchor -> member ids
	var ids: Array = parent.keys()
	ids.sort()
	for id: int in ids:
		var root := _root(parent, id)
		if not groups.has(root):
			groups[root] = [] as Array[int]
		groups[root].append(id)
	var found: Array[Dictionary] = []
	var anchors: Array = groups.keys()
	anchors.sort()
	for anchor: int in anchors:
		var cluster: Array[int] = groups[anchor]
		var seen: Dictionary = {}
		for id: int in cluster:
			seen[_norm(rooms.kind_of(id))] = true
		if cluster.size() >= MIN_ROOMS and seen.size() >= MIN_KINDS:
			found.append({"anchor": anchor, "members": cluster, "kinds": seen.size(), "name": name_for(anchor)})
	return found


## Room id -> its district's anchor, for every room in a district.
static func members(grid: GridScript, rooms: RoomsScript) -> Dictionary:
	var of: Dictionary = {}
	for district: Dictionary in find(grid, rooms):
		for id: int in district["members"]:
			of[id] = district["anchor"]
	return of


## The district a room belongs to (see find), or an empty dictionary.
static func district_of(grid: GridScript, rooms: RoomsScript, room: int) -> Dictionary:
	for district: Dictionary in find(grid, rooms):
		if (district["members"] as Array).has(room):
			return district
	return {}


## The name a district with this anchor room has: a word from each table, picked by a fixed integer hash.
static func name_for(anchor: int) -> String:
	var h := ((anchor + 1) * 2654435761) & 0x7FFFFFFF
	return "%s %s" % [FIRST[(h >> 3) % FIRST.size()], SECOND[(h >> 11) % SECOND.size()]]


## Announces districts that formed and broke up since the last call, and remembers the current ones.
func refresh(grid: GridScript, rooms: RoomsScript, messages: MessagesScript, at_tick: int) -> void:
	var now: Array[int] = []
	var sizes: Dictionary = {}
	for district: Dictionary in find(grid, rooms):
		now.append(district["anchor"])
		sizes[district["anchor"]] = (district["members"] as Array).size()
	for anchor: int in now:
		if not known.has(anchor):
			messages.add(at_tick, MessagesScript.DISTRICT_FORMED, anchor, sizes[anchor])
	for anchor: int in known:
		if not now.has(anchor):
			messages.add(at_tick, MessagesScript.DISTRICT_BROKEN, anchor)
	known = now


static func rest_ints() -> Array[int]:
	return [0] as Array[int]


func state_ints() -> Array[int]:
	var ints: Array[int] = [known.size()]
	ints.append_array(known)
	return ints


## What the state hash takes: nothing while no district has been announced.
func hash_ints() -> Array[int]:
	return [] as Array[int] if known.is_empty() else state_ints()


static func valid_ints(ints: Array) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	if ints.is_empty() or ints[0] < 0 or ints.size() != 1 + ints[0]:
		return false
	for i in range(2, ints.size()):
		if ints[i] <= ints[i - 1]:
			return false
	return ints.size() < 2 or ints[1] > 0


func load_ints(ints: Array) -> void:
	known = []
	for i in range(1, ints.size()):
		known.append(ints[i])
