extends RefCounted
## Districts (#295, our own design; every number a tunable): forming (4 rooms, 2 kinds, linked by positive local synergy
## rules), breaking, the mood and rent bonus, the names, the news story, the save and a deterministic replay.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Districts := preload("res://scripts/sim/districts.gd")
const Synergy := preload("res://scripts/sim/synergy.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const Msg := preload("res://scripts/sim/messages.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")
const RoomInfo := preload("res://scripts/view/room_info.gd")
const NewsFeed := preload("res://scripts/view/news_feed.gd")
const TestEvaluation := preload("res://tests/test_evaluation.gd")

const DAY_TICKS := 2550


## Floor 3 with two offices (108 and 117, the first populated, stairs reaching them) and a gym at 130 beside them: three
## rooms, two kinds. _four() adds a third office at 147 for the fourth room.
static func _tower() -> TowerSim:
	var t := TestEvaluation._pair("office")
	t.stars = 5
	assert(_place(t, "gym", 3, 130) == 0, "the gym places")
	t.refresh_reach()
	return t


static func _four() -> TowerSim:
	var t := _tower()
	assert(_place(t, "office", 3, 147) == 0, "the third office places")
	t.refresh_reach()
	return t


static func _place(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func _gym(t: TowerSim) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "gym":
			return id
	return -1


static func _count(t: TowerSim, code: int) -> int:
	var n := 0
	for i in t.messages.count():
		if t.messages.entry(i)[1] == code:
			n += 1
	return n


static func _factor(t: TowerSim, reason: int) -> int:
	var counts := MoodScript.floor_counts(t.people, t.grid, t.floors)
	for factor in t.mood.factors(t.rooms, t.grid, t.grades, t.people, counts, 0):
		if factor[0] == reason:
			return factor[1]
	return 0


static func _day(t: TowerSim) -> void:
	for k in DAY_TICKS:
		t.step()


static func run(check: Callable) -> void:
	_forming(check)
	_breaking(check)
	_bonus(check)
	_names(check)
	_news(check)
	_save(check)


static func _forming(check: Callable) -> void:
	check.call(Districts.MIN_ROOMS == 4 and Districts.MIN_KINDS == 2, "districts: a district needs 4 rooms of 2 kinds")
	var t := _tower()
	check.call(Districts.find(t.grid, t.rooms).is_empty(), "forming: a gym and two offices (3 rooms) are no district")
	check.call(_place(t, "office", 3, 147) == 0, "forming: the third office places")
	t.refresh_reach()
	var found := Districts.find(t.grid, t.rooms)
	check.call(found.size() == 1 and found[0]["members"].size() == 4 and found[0]["kinds"] == 2, "forming: a gym and three offices are one district of 4 rooms, 2 kinds")
	var ids: Array[int] = []
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office" or t.rooms.kind_of(id) == "gym":
			ids.append(id)
	check.call(found[0]["anchor"] == ids.min() and found[0]["members"] == ids, "forming: the anchor is the lowest room id, members ascending")
	check.call(Districts.members(t.grid, t.rooms).size() == 4 and Districts.district_of(t.grid, t.rooms, ids[0])["name"] == found[0]["name"], "forming: every member is mapped to its district")
	# Links are local: the gym reaches offices 3 floors up and no more.
	var far := TowerSim.new(1, 100000000)
	far.stars = 5
	far.floors.build_lobby(far.ledger, 0, 1, 100, 163, 2)
	for f in range(3, 9):
		far.floors.fill_span(f, 100, 160)
	far.rooms.place_shaft(far.grid, far.floors, far.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 8, 156)
	_place(far, "gym", 3, 100)
	for f in [4, 5]:
		_place(far, "office", f, 100)
	far.refresh_reach()
	check.call(Districts.find(far.grid, far.rooms).is_empty(), "forming: a gym and two offices above it are only 3 rooms")
	_place(far, "office", 6, 100)
	_place(far, "office", 7, 100)
	far.refresh_reach()
	var near := Districts.find(far.grid, far.rooms)
	check.call(near.size() == 1 and near[0]["members"].size() == 4, "forming: the office 4 floors above the gym stays out of the district")
	# Tower-wide rules make no links.
	var wide := 0
	for rule: Array in Synergy.RULES:
		if rule[4] == Synergy.ANY:
			wide += 1
	check.call(wide > 0, "forming: the table has tower-wide rules, which the district links skip")
	var lone := TestEvaluation._pair("office")
	check.call(Districts.find(lone.grid, lone.rooms).is_empty(), "forming: offices with no neighbour are no district")


static func _breaking(check: Callable) -> void:
	var t := _four()
	check.call(Districts.find(t.grid, t.rooms).size() == 1, "breaking: the district stands")
	var gym := _gym(t)
	check.call(t.rooms.bulldoze(t.grid, t.floors, t.ledger, 0, 3, 135) == 0 and t.rooms.kind_of(gym) == "", "breaking: the gym is bulldozed")
	t.refresh_reach()
	check.call(Districts.find(t.grid, t.rooms).is_empty(), "breaking: without the gym the offices link to nothing")
	# A burned-out room takes no part.
	var u := _four()
	var burnt := _gym(u)
	u.rooms.charred[burnt] = true
	check.call(Districts.find(u.grid, u.rooms).is_empty(), "breaking: a burned-out gym is no link")
	u.rooms.charred.erase(burnt)
	check.call(Districts.find(u.grid, u.rooms).size() == 1, "breaking: repaired, the district is back")


static func _bonus(check: Callable) -> void:
	var t := _tower()
	TestEvaluation._stress(t, TestEvaluation.A_STRESS)
	check.call(_factor(t, MoodScript.REASON_DISTRICT) == 0, "bonus: no district, no district factor")
	_place(t, "office", 3, 147)
	t.refresh_reach()
	check.call(_factor(t, MoodScript.REASON_DISTRICT) == Districts.MOOD_BONUS and Districts.MOOD_BONUS == 2, "bonus: a worker in a district gains 2 mood")
	check.call(MoodScript.REASON_NAMES.size() > MoodScript.REASON_DISTRICT and MoodScript.REASON_NAMES[MoodScript.REASON_DISTRICT] == "district", "bonus: the reason has a name")
	# Rent: 5 percent more for a room in a district, as each room's share is worked out.
	var members := Districts.members(t.grid, t.rooms)
	var base := t.rent.collect(t.rooms, t.people, t.ledger, t.tick, true, 0)
	var with := t.rent.collect(t.rooms, t.people, t.ledger, t.tick, true, 0, members)
	var extra := 0
	var workers := t.people.worker_counts()
	for id in t.rooms.room_ids():
		if members.has(id) and int(workers.get(id, 0)) > 0:
			extra += t.rent.day_share(t.rent.rent_of(t.rooms, id), true) * Districts.RENT_PERCENT / 100
	check.call(base > 0 and extra > 0 and with == base + extra and Districts.RENT_PERCENT == 5, "bonus: a room in a district pays 5%% more rent (%d against %d, extra %d)" % [with, base, extra])
	check.call(t.rent.collect(t.rooms, t.people, t.ledger, t.tick, true, 0, {}) == base, "bonus: no district rooms, no extra rent")


static func _names(check: Callable) -> void:
	var seen: Dictionary = {}
	var in_tables := true
	for anchor in range(1, 200):
		var words := Districts.name_for(anchor).split(" ")
		seen[Districts.name_for(anchor)] = true
		in_tables = in_tables and words.size() == 2 and Districts.FIRST.has(words[0]) and Districts.SECOND.has(words[1])
	check.call(in_tables, "names: every name is a first word and a second word from our tables")
	check.call(seen.size() > 40, "names: 199 anchors give a good spread of names (%d)" % seen.size())
	check.call(Districts.name_for(7) == Districts.name_for(7), "names: a name depends on the anchor alone")


static func _news(check: Callable) -> void:
	var t := _four()
	var anchor: int = Districts.find(t.grid, t.rooms)[0]["anchor"]
	_day(t)
	check.call(_count(t, Msg.DISTRICT_FORMED) == 1, "news: forming a district makes one story")
	var story := -1
	for i in t.messages.count():
		if t.messages.entry(i)[1] == Msg.DISTRICT_FORMED:
			story = i
	var entry := t.messages.entry(story)
	check.call(entry[2] == anchor and entry[3] == 4, "news: the story holds the anchor room and 4 rooms")
	check.call(MessageLog.describe(entry[1], entry[2], entry[3]).contains(Districts.name_for(anchor)), "news: the story words the district's name")
	check.call(NewsFeed.TOWER_STORIES.has(Msg.DISTRICT_FORMED) and NewsFeed.TOWER_STORIES.has(Msg.DISTRICT_BROKEN), "news: both stories are in the feed")
	check.call(t.districts.known == ([anchor] as Array[int]), "news: the announced anchor is remembered")
	_day(t)
	check.call(_count(t, Msg.DISTRICT_FORMED) == 1, "news: a district that stands is not announced again")
	t.rooms.bulldoze(t.grid, t.floors, t.ledger, t.tick, 3, 135)
	_day(t)
	check.call(_count(t, Msg.DISTRICT_BROKEN) == 1 and t.districts.known.is_empty(), "news: breaking it up makes a story and forgets it")
	check.call(MessageLog.describe(Msg.DISTRICT_BROKEN, anchor, 0).contains(Districts.name_for(anchor)), "news: the break-up names the district")
	# The room window says so.
	var w := _four()
	var lines := "\n".join(RoomInfo.lines_for(RoomInfo.describe(w, anchor)))
	check.call(lines.contains("In %s: +2 mood, +5%% rent" % Districts.name_for(anchor)), "news: the room window names the district and its bonus")


static func _save(check: Callable) -> void:
	check.call(TowerSim.SAVE_VERSION == 57 and Migration.can_migrate(56, 57), "save: version 57 with a step from 56")
	var stepped := Migration.upgrade_step(56, {"version": 56})
	check.call(int(stepped.get("version", 0)) == 57 and stepped.get("districts") == Districts.rest_ints(), "save: the step from 56 adds the empty district list")
	check.call(Districts.valid_ints([0]) and Districts.valid_ints([2, 3, 9]) and not Districts.valid_ints([2, 9, 3]) and not Districts.valid_ints([]) and not Districts.valid_ints([1]) and not Districts.valid_ints([1, 0]), "save: the list is validated (count, ascending, positive)")
	var a := _four()
	_day(a)
	var saved := a.save()
	check.call(saved["districts"] == [1, a.districts.known[0]], "save: the announced anchor is saved")
	var b := TowerSim.new(0)
	check.call(b.load_state(saved) and b.state_hash() == a.state_hash(), "save: the loaded tower matches")
	var before := _count(b, Msg.DISTRICT_FORMED)
	_day(a)
	_day(b)
	check.call(before == 1 and _count(b, Msg.DISTRICT_FORMED) == 1 and a.state_hash() == b.state_hash(), "save: a loaded tower does not announce its district again, and goes on like the original")
	var bad := a.save()
	bad["districts"] = [1]
	check.call(not TowerSim.new(0).load_state(bad), "save: a damaged district list is refused")
	var c := _four()
	var d := _four()
	_day(c)
	_day(d)
	check.call(c.state_hash() == d.state_hash() and Districts.find(c.grid, c.rooms) == Districts.find(d.grid, d.rooms), "determinism: two runs give the same districts and state")
