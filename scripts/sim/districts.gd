class_name Districts
extends RefCounted
## Districts (#295, our own design: every number is an unverified tunable). Rooms that boost each other in a
## connected cluster form a district: a name from our own word tables, a mood lift and a rent lift for every room in it.
##
## The graph: two rooms are linked when a synergy rule (synergy.gd RULES) gives a positive effect from an active
## source to the other room within its reach. Rules with a tower-wide floor reach (the metro's rent, the deck's pride)
## do not link, so a district is always a neighbourhood. A cluster is a district at MIN_ROOMS rooms of MIN_KINDS kinds.
## Condo sizes count as the kinds they are, so a cluster of three condo sizes and a daycare has two kinds in all.
##
## Rebuilt from the grid and the rooms (rebuild): a pure function of them. Room ids are ascending and the walk is
## in id order, so the same tower always gives the same districts. The anchor of a district is its lowest room id; the
## name comes from the anchor alone.
##
## Saved: the districts the last daily announce saw (their rooms), so a loaded tower neither re-announces them nor
## forgets one that has since broken. The cache of which room is in which district is derived and never saved.
## Formed and broken districts make news (messages.gd DISTRICT_FORMED, DISTRICT_BROKEN). A split cluster is neither.

const SynergyScript := preload("res://scripts/sim/synergy.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const MIN_ROOMS := 4  ## Fewer linked rooms than this is no district.
const MIN_KINDS := 2  ## A row of one kind is no district either.
const MOOD_BONUS := 2  ## Added to the mood target of everyone in a district room: a step (2 points is the smallest synergy).
const RENT_PERCENT := 5  ## Added to the rent of a rentable district room: a step.

const PREFIXES: Array[String] = ["Gilded", "Harbour", "Lantern", "Cedar", "Copper", "Willow", "Marble", "Saffron", "Juniper", "Amber", "Linden", "Garnet", "Thistle", "Meridian", "Sparrow", "Quartz"]
const SUFFIXES: Array[String] = ["Row", "Quarter", "Court", "Yard", "Walk", "Exchange", "Terrace", "Mews"]

## Derived: room id -> index into _list, and the districts as {"anchor", "rooms" (ids ascending), "kinds"}.
var _by_room: Dictionary = {}
var _list: Array[Dictionary] = []
## Saved: the rooms of each district at the last announce, each ascending.
var _known: Array[Array] = []


## The generated name of a district whose anchor is room `anchor`: two words from the tables above.
static func name_of(anchor: int) -> String:
	var h: int = ((anchor + 7) * 2654435761) & 0x7fffffff
	h = (h ^ (h >> 13)) & 0x7fffffff
	return "%s %s" % [PREFIXES[h % PREFIXES.size()], SUFFIXES[(h / PREFIXES.size()) % SUFFIXES.size()]]


## The rules that link rooms: positive, on a room kind, with a floor reach.
static func _link_rules() -> Array:
	var found: Array = []
	for rule: Array in SynergyScript.RULES:
		if int(rule[3]) > 0 and rule[1] != SynergyScript.EVERYONE and int(rule[2]) != SynergyScript.NOISE and int(rule[4]) != SynergyScript.ANY:
			found.append(rule)
	return found


static func _push(table: Dictionary, key: Variant, id: int) -> void:
	if table.has(key):
		(table[key] as Array).append(id)
	else:
		table[key] = [id]


## Works the districts out from the tower as it is now. The saved announce record is left alone.
func rebuild(grid: GridScript, rooms: RoomsScript) -> void:
	_by_room = {}
	_list = []
	var link_rules := _link_rules()
	var source_kinds: Dictionary = {}
	for rule: Array in link_rules:
		source_kinds[rule[0]] = true
	var sources: Dictionary = {}  # source kind -> active ids ascending
	for id in rooms.room_ids():
		var kind := rooms.kind_of(id)
		if source_kinds.has(kind) and SynergyScript.is_active(grid, rooms, id, kind):
			_push(sources, kind, id)
	if sources.is_empty():
		return
	var by_kind: Dictionary = {}  # target kind (condo sizes as "condo") -> ids ascending
	var runs: Dictionary = {}  # room id -> its run
	for id in rooms.room_ids():
		if grid.has_occupant(id) and not rooms.is_cut_off(id):
			var kind := rooms.kind_of(id)
			_push(by_kind, "condo" if CatalogueScript.is_condo(kind) else kind, id)
			runs[id] = grid.run_of(id)
	var parent: Dictionary = {}
	for rule: Array in link_rules:
		if not sources.has(rule[0]) or not by_kind.has(rule[1]):
			continue
		for s: int in sources[rule[0]]:
			for t: int in by_kind[rule[1]]:
				if t != s and SynergyScript.in_reach(runs[s], runs[t], rule[4], rule[5]):
					_union(parent, s, t)
	var members: Dictionary = {}  # root -> ids ascending
	var ids: Array = parent.keys()
	ids.sort()
	for id: int in ids:
		_push(members, _root(parent, id), id)
	var roots: Array = members.keys()
	roots.sort()  # a root is its group's lowest id, so this is anchor order
	for root: int in roots:
		var group: Array = members[root]
		if group.size() < MIN_ROOMS:
			continue
		var kinds: Dictionary = {}
		for id: int in group:
			kinds[rooms.kind_of(id)] = true
		if kinds.size() < MIN_KINDS:
			continue
		_list.append({"anchor": group[0], "rooms": group, "kinds": kinds.size()})
		for id: int in group:
			_by_room[id] = _list.size() - 1


static func _root(parent: Dictionary, id: int) -> int:
	var at := id
	while int(parent.get(at, at)) != at:
		at = parent[at]
	return at


## Joins the groups of a and b; the lower root stays the root, so a group's root is its lowest id.
static func _union(parent: Dictionary, a: int, b: int) -> void:
	if not parent.has(a):
		parent[a] = a
	if not parent.has(b):
		parent[b] = b
	var ra := _root(parent, a)
	var rb := _root(parent, b)
	if ra < rb:
		parent[rb] = ra
	elif rb < ra:
		parent[ra] = rb


## Compares the districts now (from the last rebuild) with the ones at the last announce, posts the news for each
## that formed or broke, and keeps today's as the record. A cluster counts as the same district while it shares a
## room with the old one, so growing it, or losing its lowest room, is no news.
func announce(messages: MessagesScript, at_tick: int) -> void:
	var old_rooms: Dictionary = {}
	for group: Array in _known:
		for id: int in group:
			old_rooms[id] = true
	for district: Dictionary in _list:
		var fresh := true
		for id: int in district["rooms"]:
			if old_rooms.has(id):
				fresh = false
				break
		if fresh:
			messages.add(at_tick, MessagesScript.DISTRICT_FORMED, district["anchor"], (district["rooms"] as Array).size())
	for group: Array in _known:
		var alive := false
		for id: int in group:
			if _by_room.has(id):
				alive = true
				break
		if not alive:
			messages.add(at_tick, MessagesScript.DISTRICT_BROKEN, group[0], group.size())
	_known = []
	for district: Dictionary in _list:
		_known.append((district["rooms"] as Array).duplicate())


## How many districts there are.
func count() -> int:
	return _list.size()


## The districts, in anchor order: {"anchor", "rooms", "kinds"}.
func all() -> Array[Dictionary]:
	return _list


## The index of the district room `id` is in, or -1.
func index_of(id: int) -> int:
	return int(_by_room.get(id, -1))


func has_room(id: int) -> bool:
	return _by_room.has(id)


## The name of the district room `id` is in, or "".
func name_of_room(id: int) -> String:
	var index := index_of(id)
	return name_of(_list[index]["anchor"]) if index >= 0 else ""


## Mood added to the target of the people of room `id`.
func mood_bonus(id: int) -> int:
	return MOOD_BONUS if _by_room.has(id) else 0


## Percent added to the rent of room `id`.
func rent_percent(id: int) -> int:
	return RENT_PERCENT if _by_room.has(id) else 0


## The save: the count, then for each district its size and rooms.
func state_ints() -> Array[int]:
	var ints: Array[int] = [_known.size()]
	for group: Array in _known:
		ints.append(group.size())
		for id: int in group:
			ints.append(id)
	return ints


## The state hash takes nothing until a district has been announced, so a tower without one hashes as before.
func hash_ints() -> Array[int]:
	return [] as Array[int] if _known.is_empty() else state_ints()


static func rest_ints() -> Array[int]:
	return [0] as Array[int]


static func valid_ints(ints: Array) -> bool:
	if ints.is_empty() or typeof(ints[0]) != TYPE_INT or ints[0] < 0:
		return false
	var at := 1
	for _n in ints[0]:
		if at >= ints.size() or typeof(ints[at]) != TYPE_INT or ints[at] < 1:
			return false
		var size: int = ints[at]
		at += 1
		if at + size > ints.size():
			return false
		var last := 0
		for k in size:
			if typeof(ints[at + k]) != TYPE_INT or ints[at + k] <= last:
				return false  # ids are positive and ascend
			last = ints[at + k]
		at += size
	return at == ints.size()


func load_ints(ints: Array) -> void:
	_known = []
	var at := 1
	for _n in ints[0]:
		var size: int = ints[at]
		_known.append(ints.slice(at + 1, at + 1 + size))
		at += 1 + size
