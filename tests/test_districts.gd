extends RefCounted
## Districts (#295, our own design, every number a tunable): forming, breaking, the mood and rent bonus, the news,
## the room window and overlay reading, the save, and determinism.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Districts := preload("res://scripts/sim/districts.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const RoomInfo := preload("res://scripts/view/room_info.gd")
const SynergyLook := preload("res://scripts/view/synergy_look.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")

const DAY_TICKS := 2600  ## A little over one day of 2550 ticks.


## Lobby on floors 1-2 (columns 100-163) and floors 3 to 9 above it, nothing else.
static func _tower(seed_value: int = 42) -> TowerSim:
	var t := TowerSim.new(seed_value, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	for floor_number in range(3, 10):
		t.floors.fill_span(floor_number, 100, 163)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)  # the lobby reaches floor 3, so nothing is cut off when it ticks
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	return t


## Places a room and returns its id (0 if the placement was refused).
static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	var code := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)
	return t.grid.cell_at(floor_number, x) if code == 0 else 0


## A daycare and three condos on floor 3: the smallest district (4 rooms, 2 kinds). Returns the ids, daycare first.
static func _hood(t: TowerSim) -> Array[int]:
	var ids: Array[int] = [_put(t, "daycare", 3, 100)]
	for x in [112, 128, 144]:
		ids.append(_put(t, "condo", 3, x))
	return ids


static func _count(t: TowerSim, code: int) -> int:
	var n := 0
	for i in t.messages.count():
		if t.messages.entry(i)[1] == code:
			n += 1
	return n


static func _days(t: TowerSim, days: int) -> void:
	for _i in DAY_TICKS * days:
		t.step()


static func run(check: Callable) -> void:
	_forming(check)
	_breaking(check)
	_bonus(check)
	_news(check)
	_views(check)
	_save(check)
	_determinism(check)


static func _forming(check: Callable) -> void:
	var t := _tower()
	var ids := _hood(t)
	check.call(not ids.has(0), "districts: the fixture places a daycare and three condos")
	t.districts.rebuild(t.grid, t.rooms)
	check.call(t.districts.count() == 1, "districts: a daycare with three condos in reach forms one district")
	var district: Dictionary = t.districts.all()[0]
	check.call(district["anchor"] == ids.min() and district["rooms"] == ids and district["kinds"] == 2, "districts: its rooms are the four, anchored on the lowest id")
	check.call(t.districts.has_room(ids[2]) and t.districts.index_of(ids[2]) == 0 and t.districts.name_of_room(ids[1]) == Districts.name_of(ids.min()), "districts: every member knows its district and its name")

	var small := _tower()
	_put(small, "daycare", 3, 100)
	_put(small, "condo", 3, 112)
	_put(small, "condo", 3, 128)
	small.districts.rebuild(small.grid, small.rooms)
	check.call(small.districts.count() == 0, "districts: three linked rooms are too few (needs %d)" % Districts.MIN_ROOMS)

	var plain := _tower()
	for x in [100, 116, 132, 148]:
		_put(plain, "condo", 3, x)
	plain.districts.rebuild(plain.grid, plain.rooms)
	check.call(plain.districts.count() == 0, "districts: four condos with no source link nothing")

	var near := _tower()
	_put(near, "daycare", 3, 100)
	for x in [100, 116, 132]:
		_put(near, "condo", 5, x)
	_put(near, "condo", 3, 116)
	near.districts.rebuild(near.grid, near.rooms)
	check.call(near.districts.count() == 1 and (near.districts.all()[0]["rooms"] as Array).size() == 5, "districts: the daycare's reach (5 floors) takes in condos two floors up")

	var wide := _tower()
	_put(wide, "daycare", 3, 100)
	for x in [100, 116, 132]:
		_put(wide, "condo", 9, x)
	_put(wide, "condo", 3, 116)
	wide.districts.rebuild(wide.grid, wide.rooms)
	check.call(wide.districts.count() == 0, "districts: condos six floors up are out of the daycare's reach and do not join")

	# Tower-wide rules (the metro's rent, the deck's pride) never link: a district is a neighbourhood.
	var metro := _tower()
	_put(metro, "metro", 3, 100)
	for x in [116, 132, 148]:
		_put(metro, "condo", 3, x)
	metro.districts.rebuild(metro.grid, metro.rooms)
	check.call(metro.districts.count() == 0, "districts: a metro station's tower-wide rules form no district")

	var two := _tower()
	_hood(two)
	_put(two, "gym", 4, 100)
	for x in [120, 130, 140]:
		_put(two, "office", 4, x)
	two.districts.rebuild(two.grid, two.rooms)
	check.call(two.districts.count() == 2 and two.districts.all()[0]["anchor"] < two.districts.all()[1]["anchor"], "districts: separate clusters are separate districts, in anchor order")

	check.call(Districts.name_of(7) == Districts.name_of(7) and Districts.name_of(7).contains(" "), "districts: a name is two words from the tables, the same every time")
	var names := {}
	for anchor in range(1, 200):
		names[Districts.name_of(anchor)] = true
	check.call(names.size() > 40, "districts: the word tables give many different names (%d in 199)" % names.size())


static func _breaking(check: Callable) -> void:
	var t := _tower()
	var ids := _hood(t)
	t.districts.rebuild(t.grid, t.rooms)
	check.call(t.districts.count() == 1, "breaking: the district stands")
	t.rooms.cut_off[ids[1]] = true  # a condo no route reaches gives and takes nothing
	t.districts.rebuild(t.grid, t.rooms)
	check.call(t.districts.count() == 0 and not t.districts.has_room(ids[2]), "breaking: a cut-off member drops the district below its minimum")
	t.rooms.cut_off.erase(ids[1])
	t.districts.rebuild(t.grid, t.rooms)
	check.call(t.districts.count() == 1, "breaking: it forms again when the room is reached")
	t.rooms.cut_off[ids[0]] = true  # the daycare, its only source
	t.districts.rebuild(t.grid, t.rooms)
	check.call(t.districts.count() == 0 and t.districts.index_of(ids[1]) == -1, "breaking: losing the only source ends the district")
	t.rooms.cut_off.erase(ids[0])
	check.call(t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, 3, 128) == 0, "breaking: a condo is demolished")
	t.districts.rebuild(t.grid, t.rooms)
	check.call(t.districts.count() == 0, "breaking: demolishing a member leaves three rooms, too few")


static func _bonus(check: Callable) -> void:
	var t := _tower()
	var ids := _hood(t)
	t.people.add_person(ids[1], -1, t.rng)
	var sum_without := 0
	for factor in t.mood_factors(0):
		sum_without += factor[1]
	t.districts.rebuild(t.grid, t.rooms)
	var found := 0
	var sum_with := 0
	for factor in t.mood_factors(0):
		sum_with += factor[1]
		if factor[0] == MoodScript.REASON_DISTRICT:
			found = factor[1]
	check.call(found == Districts.MOOD_BONUS, "bonus: a district room's people gain %d mood as its own reason" % Districts.MOOD_BONUS)
	check.call(sum_with - sum_without == Districts.MOOD_BONUS, "bonus: the mood target is exactly the bonus higher")

	# Rent: offices around a gym; one worker in a member, and an office four floors up that stays outside.
	var r := _tower()
	_put(r, "gym", 3, 100)
	var members: Array[int] = []
	for x in [120, 130, 140]:
		members.append(_put(r, "office", 3, x))
	var lone := _put(r, "office", 9, 150)
	r.districts.rebuild(r.grid, r.rooms)
	check.call(r.districts.count() == 1 and r.districts.has_room(members[0]) and not r.districts.has_room(lone), "bonus: a gym and three offices form a district; an office far above stays out")
	r.people.add_person(-1, members[0], r.rng)
	var base := r.rent.collect(r.rooms, r.people, r.ledger, r.tick, true, 0, null)
	var lifted := r.rent.collect(r.rooms, r.people, r.ledger, r.tick, true, 0, r.districts)
	check.call(base > 0 and lifted == base + base * Districts.RENT_PERCENT / 100, "bonus: a district office pays %d%% more rent (%d, was %d)" % [Districts.RENT_PERCENT, lifted, base])
	check.call(r.rent.collect(r.rooms, r.people, r.ledger, r.tick, true, 0, Districts.new()) == base, "bonus: with no district the rent is unchanged")
	check.call(r.districts.rent_percent(lone) == 0 and r.districts.mood_bonus(lone) == 0, "bonus: a room outside gets no bonus")


static func _news(check: Callable) -> void:
	var t := _tower()
	var ids := _hood(t)
	_days(t, 1)
	check.call(_count(t, Messages.DISTRICT_FORMED) == 1, "news: forming a district makes one story on the next day")
	var found: Array = []
	for i in t.messages.count():
		if t.messages.entry(i)[1] == Messages.DISTRICT_FORMED:
			found = Array(t.messages.entry(i))
	check.call(found.size() == 4 and found[2] == ids.min() and found[3] == 4, "news: it names the anchor and counts four rooms")
	var text := MessageLog.describe(Messages.DISTRICT_FORMED, ids.min(), 4)
	check.call(text.contains(Districts.name_of(ids.min())) and text.contains("4"), "news: the line carries the generated name (%s)" % text)
	_days(t, 1)
	check.call(_count(t, Messages.DISTRICT_FORMED) == 1 and _count(t, Messages.DISTRICT_BROKEN) == 0, "news: a standing district is not announced again")
	t.rooms.bulldoze(t.grid, t.floors, t.ledger, t.tick, 3, 100)  # the daycare
	_days(t, 1)
	check.call(_count(t, Messages.DISTRICT_BROKEN) == 1 and t.districts.count() == 0, "news: breaking one makes a story and the district is gone")
	check.call(MessageLog.describe(Messages.DISTRICT_BROKEN, ids.min(), 4).contains(Districts.name_of(ids.min())), "news: the break story names it too")
	_days(t, 1)
	check.call(_count(t, Messages.DISTRICT_BROKEN) == 1, "news: a broken district is not announced again")


static func _views(check: Callable) -> void:
	var t := _tower()
	var ids := _hood(t)
	t.districts.rebuild(t.grid, t.rooms)
	var info := RoomInfo.describe(t, ids[1])
	var joined := "\n".join(PackedStringArray(RoomInfo.lines_for(info)))
	check.call(info["district"] == Districts.name_of(ids.min()) and joined.contains("District: " + Districts.name_of(ids.min())), "views: the room window names the district")
	var outside := _tower()
	var lone := _put(outside, "condo", 3, 100)
	var plain := "\n".join(PackedStringArray(RoomInfo.lines_for(RoomInfo.describe(outside, lone))))
	check.call(RoomInfo.describe(outside, lone)["district"] == "" and not plain.contains("District"), "views: a room outside has no district line")
	var shapes := SynergyLook.district_shapes(t)
	check.call(shapes.size() == 1 and (shapes[0]["rects"] as Array).size() == 4 and shapes[0]["name"] == Districts.name_of(ids.min()), "views: the overlay shapes one district of four rooms with its name")
	check.call(SynergyLook.district_shapes(outside).is_empty(), "views: no shapes where there is no district")


static func _save(check: Callable) -> void:
	var step: Dictionary = Migration.upgrade_step(56, {"version": 56})
	check.call(step["version"] == 57 and step["districts"].size() == 1 and step["districts"][0] == 0, "save: v56 to v57 adds an empty districts record")
	check.call(Districts.valid_ints([0]) and not Districts.valid_ints([]) and not Districts.valid_ints([1, 2, 5]) and not Districts.valid_ints([1, 2, 5, 3]) and not Districts.valid_ints([1, 1, 5, 9]) and Districts.valid_ints([1, 2, 3, 5]), "save: the record is checked (counts, sizes and ascending ids)")
	var t := _tower()
	_hood(t)
	_days(t, 1)
	check.call(t.districts.state_ints().size() == 6 and t.districts.state_ints()[0] == 1, "save: an announced district is recorded")
	var data := t.save()
	var loaded := TowerSim.new(0)
	check.call(loaded.load_state(data), "save: the save loads")
	check.call(loaded.districts.count() == 1 and loaded.districts.state_ints() == t.districts.state_ints() and loaded.state_hash() == t.state_hash(), "save: districts and the state hash come back as saved")
	var formed := _count(loaded, Messages.DISTRICT_FORMED)
	_days(loaded, 1)
	_days(t, 1)
	check.call(_count(loaded, Messages.DISTRICT_FORMED) == formed and loaded.state_hash() == t.state_hash(), "save: a loaded tower does not announce its district again and runs on identically")
	var bad := data.duplicate(true)
	bad["districts"] = [1, 3, 9, 8, 7]
	check.call(not TowerSim.new(0).load_state(bad), "save: a damaged districts record is refused")
	check.call(_tower().districts.hash_ints().is_empty(), "save: a tower with no district hashes as before")


static func _determinism(check: Callable) -> void:
	var a := _tower(7)
	var b := _tower(7)
	_hood(a)
	_hood(b)
	_days(a, 2)
	_days(b, 2)
	check.call(a.districts.count() == 1 and a.districts.all() == b.districts.all() and a.state_hash() == b.state_hash(), "determinism: the same tower finds the same districts and the same hash")
	var c := _tower(7)
	_hood(c)
	c.districts.rebuild(c.grid, c.rooms)
	var first := c.districts.all().duplicate(true)
	c.districts.rebuild(c.grid, c.rooms)
	check.call(c.districts.all() == first, "determinism: rebuilding twice gives the same answer")
