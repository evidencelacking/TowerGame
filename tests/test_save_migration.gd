extends RefCounted
## Save migration (#395): every SAVE_VERSION has a step, each step upgrades a hand-reversed older
## save exactly, and an upgraded save loads as the same tower.

const Clock := preload("res://scripts/sim/clock.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const Pipe := preload("res://scripts/sim/pipe.gd")
const Stall := preload("res://scripts/sim/stall.gd")
const Cogen := preload("res://scripts/sim/cogen.gd")
const Festival := preload("res://scripts/sim/festival.gd")
const RushReport := preload("res://scripts/sim/rush_report.gd")
const Parcels := preload("res://scripts/sim/parcels.gd")
const TenantRequests := preload("res://scripts/sim/tenant_requests.gd")
const StoryArcs := preload("res://scripts/sim/story_arcs.gd")
const Bench := preload("res://tools/bench_tower.gd")


static func _current() -> Dictionary:
	var t := Bench.build(42, 24, 3)
	var condo := CatalogueScript.IDS.find("condo")
	for column in [200, 220, 240]:
		t.rooms.place_room(t.grid, t.floors, t.ledger, 0, condo, 6, column)
	for _n in 400:
		t.step()
	# The v46 VIP stream is seeded per tower, which an upgrade cannot know: pin it to what the step appends.
	var vip_ints := t.vip.state_ints().slice(0, 6)
	vip_ints.append_array([0, -1, 0, 0, 0, 0])
	t.vip.load_ints(vip_ints)
	for id: int in t.life._rec.keys():
		t.life._rec[id][1] = -1  # the v82 life records (#713): an upgrade cannot know the day anyone arrived, so it writes -1
	t.weather.load_ints([0, 0, 0, 0])  # likewise the v47 rain stream (Weather.DEFAULT_STREAM): seeded per tower, so pinned to what the step appends
	t.pipe.load_ints(Pipe.rest_ints())  # the v49 streams (DEFAULT_STREAM): seeded per tower, so pinned to what the step appends
	t.stall.load_ints(Stall.rest_ints())
	t.cogen.load_ints(Cogen.rest_ints())  # the v82 stream (#675): seeded per tower, so pinned to what the step appends
	t.demands.load_ints([t.demands.state_ints()[0], 4, -1, 15])  # the v64 stagger state: an upgrade releases every demand (#558)
	t.festival.load_ints(Festival.rest_ints())
	t.tenant_requests.load_ints(TenantRequests.rest_ints())  # the v67 requests (#584): an upgrade starts them at rest
	t.story_arcs.load_ints(StoryArcs.rest_ints())  # the v72 stories (#631): an upgrade starts them at rest
	t.parcels.load_ints(Parcels.rest_ints())  # the v70 parcels (#606): an upgrade starts them at rest
	t.rush_report.load_ints(RushReport.rest_ints())  # the v66 report (#582): an upgrade starts it at rest, and the test tower is mid-rush
	# The v55 looks (#516) are frozen from the rooms by the step: pin them to what the step appends.
	t.looks.load_ints(Migration.upgrade_step(54, {"version": 54, "rooms": t.rooms.state_ints()})["looks"])
	return t.save()


## The save as the previous version wrote it: undoes the step from version v - 1 to v. Only valid
## while the new state is at its defaults (no charred rooms, no life events, everyone at the
## starting mood), as in the tower above.
static func _reverse(data: Dictionary, v: int) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	match v:
		41:
			var rooms: Array = out["rooms"]
			rooms.resize(rooms.size() - 1)
		42:
			out.erase("mood")
			var people: Array = out["people"]
			var old: Array = people.slice(0, Migration.PEOPLE_HEADER)
			for n in people[2]:
				var at: int = Migration.PEOPLE_HEADER + n * (Migration.PEOPLE_OLD_FIELDS + 2)
				old.append_array(people.slice(at, at + Migration.PEOPLE_OLD_FIELDS))
			out["people"] = old
		43:
			out.erase("life")
			var mood: Array = out["mood"]
			mood.resize(1)  # v42 had the shock alone
		44:
			var commerce: Array = out["commerce"]
			commerce.resize(commerce.size() - 1)
		45:
			var fire: Array = out["fire"]
			fire.resize(fire.size() - 1)
		46:
			var vip: Array = out["vip"]
			vip.resize(vip.size() - 3)
		47:
			out.erase("weather")
		48:
			var vip48: Array = out["vip"]
			vip48.resize(vip48.size() - 3)
		49:
			out.erase("pipe")
			out.erase("stall")
			out.erase("festival")
		50:
			out.erase("wedding")
		51:
			out.erase("cheated")
		52:
			out.erase("theatre")
		53:
			out.erase("difficulty")
		54:
			pass  # no layout change: the bowling alley and arcade append catalogue ids (#324)
		55:
			out.erase("looks")
		56:
			pass  # no layout change: the outdoor spaces append catalogue ids (#320)
		57:
			out.erase("districts")
		58:
			pass  # no array changes: the metro station spans the floor, widened by load_state (#361)
		59:
			pass  # no array changes: the metro station spans the floor (#361)
		60:
			var commerce: Array = out["commerce"]
			commerce.remove_at(commerce.size() - 2)  # the lunch walkers (#83): none in the test tower
		61:
			out.erase("new_year")  # #541
		62:
			out.erase("parade")  # #542
		69:
			pass  # no layout change (#83)
		84:
			out["hospital"] = [0, 0]  # #703: the v83 layout, no patient counted
		82:
			out.erase("cogen")  # #675
		85:
			out.erase("outings")  # #713
		83:
			var wide: Array = out["people"]  # the v82 birth day (#713): the 14-int people, and the life state without its records
			var narrow: Array = wide.slice(0, Migration.PEOPLE_HEADER)
			for n in wide[2]:
				var at82: int = Migration.PEOPLE_HEADER + n * 15
				narrow.append_array(wide.slice(at82, at82 + 14))
			out["people"] = narrow
			var life82: Array = out["life"]
			var cut := 1 + 2 * int(life82[0])
			cut += 1 + int(life82[cut])
			cut += 1 + int(life82[cut])
			cut += 1 + 5 * int(life82[cut])
			out["life"] = life82.slice(0, cut)
		81:
			out.erase("crossing")  # #712
		80:
			out.erase("hospital")  # #703
		79:
			out.erase("records")  # #692
		78:
			pass  # the test tower is a preset game: no Custom array to widen (#690)
		77:
			pass  # no layout change: a sky bridge is a floor flag (#624)
		76:
			out["story_arcs"] = [0, 0, 0, 0, 0, StoryArcs.NO_DAY, 0]  # the v72 layout (#633)
		73:
			out.erase("custom")  # #639
			out.erase("sandbox")
		72:
			out.erase("story_arcs")  # #631
		70:
			out.erase("parcels")  # #606
		71:
			out.erase("lot")  # #621
		68:
			out.erase("scenario")  # #583
		67:
			out.erase("tenant_requests")  # #584
		66:
			out.erase("rush_report")  # #582
		65:
			var clock: Array = out["clock"]
			clock[2] = 0 if clock[2] == 0 else (1 if clock[2] == Clock.LAST_WEEKDAY else 2)  # the test tower sits on WD1, WD4 or WE only
			(out["events"] as Array).remove_at(5)  # the last random card tick (#586)
			for key: String in ["vip", "new_year", "demands"]:
				var at_list: Array = {"vip": [2, 3, 7], "new_year": [1], "demands": [2]}[key]
				for at: int in at_list:
					var n: int = (out[key] as Array)[at]
					(out[key] as Array)[at] = n if n < 0 else (n / Clock.DAYS_PER_QUARTER) * 3 + (0 if n % Clock.DAYS_PER_QUARTER == 0 else (1 if n % Clock.DAYS_PER_QUARTER == Clock.LAST_WEEKDAY else 2))
		64:
			var dem: Array = out["demands"]
			out["demands"] = [dem[0]]  # the stagger ints (#558)
		63:
			out.erase("fourth")  # #552
	out["version"] = v - 1
	return out


## The current save taken back to version down_to.
static func _older(data: Dictionary, down_to: int) -> Dictionary:
	var out := data
	for v in range(TowerSim.SAVE_VERSION, down_to, -1):
		out = _reverse(out, v)
	return out


static func run(check: Callable) -> void:
	# The rule: a bump without a step fails here. Every version from MIN_VERSION has a step up.
	check.call(Migration.can_migrate(Migration.MIN_VERSION, TowerSim.SAVE_VERSION), "migration: every version from %d up to SAVE_VERSION %d has a step (add one to save_migration.gd when bumping)" % [Migration.MIN_VERSION, TowerSim.SAVE_VERSION])
	check.call(Migration.upgrade_step(TowerSim.SAVE_VERSION, {"version": TowerSim.SAVE_VERSION}).is_empty(), "migration: there is no step from the current version")
	check.call(not Migration.can_migrate(Migration.MIN_VERSION - 1, TowerSim.SAVE_VERSION), "migration: a version below the oldest supported is refused")
	check.call(not Migration.can_migrate(TowerSim.SAVE_VERSION + 1, TowerSim.SAVE_VERSION), "migration: a newer save is refused")

	var current := _current()
	var original := TowerSim.new(0)
	check.call(original.load_state(current), "migration: the current save loads")
	var hash_now := original.state_hash()
	check.call(original.people.count() > 0, "migration: the test tower has people")

	# One test per step: the old save, taken one step forward, is the next version's save exactly.
	for v in range(Migration.MIN_VERSION, TowerSim.SAVE_VERSION):
		var old := _older(current, v)
		var want := _older(current, v + 1)
		var got := Migration.upgrade_step(v, old)
		check.call(old["version"] == v, "migration: the test save for v%d has that version" % v)
		check.call(got == want, "migration: step v%d -> v%d gives the v%d save" % [v, v + 1, v + 1])

	# Each old version migrates all the way, loads, and matches the tower it came from.
	for v in range(Migration.MIN_VERSION, TowerSim.SAVE_VERSION):
		var old := _older(current, v)
		var loaded := TowerSim.new(0)
		check.call(loaded.load_state(old), "migration: a v%d save loads" % v)
		check.call(old["version"] == v, "migration: loading a v%d save leaves it as it was" % v)
		check.call(loaded.tick == original.tick and loaded.ledger.balance == original.ledger.balance and loaded.rooms.room_ids().size() == original.rooms.room_ids().size() and loaded.people.count() == original.people.count(), "migration: a v%d save keeps tick, money, rooms and people" % v)
		check.call(loaded.state_hash() == hash_now, "migration: a v%d save loads to the same state hash" % v)

	# The 20-day calendar (#586): an old save's day keeps its day type, the events block gains its field, a current save is left alone.
	for pair: Array in [[0, Clock.WD1], [1, Clock.LAST_WEEKDAY], [2, Clock.WE]]:
		var v64 := _older(current, 64)
		(v64["clock"] as Array)[2] = pair[0]
		var up: Dictionary = Migration.upgrade_step(64, v64)
		check.call(not up.is_empty() and int((up["clock"] as Array)[2]) == int(pair[1]) and (up["events"] as Array).size() == (v64["events"] as Array).size() + 1, "migration: a v64 save on old day %d is on day %d in the 20-day week, with the events field added" % [pair[0], pair[1]])
	var stamped := current.duplicate(true)
	stamped["version"] = 64
	(stamped["clock"] as Array)[2] = Clock.WD3
	var same: Dictionary = Migration.upgrade_step(64, stamped)
	check.call(same["clock"] == stamped["clock"] and same["events"] == stamped["events"], "migration: a save already in the 20-day layout comes through the v64 step unchanged")

	# A refused version changes nothing.
	var untouched := TowerSim.new(5)
	var before := untouched.state_hash()
	var too_old := _older(current, Migration.MIN_VERSION)
	too_old["version"] = Migration.MIN_VERSION - 1
	check.call(not untouched.load_state(too_old) and untouched.state_hash() == before, "migration: a save below the oldest step is refused and changes nothing")
	var damaged := _older(current, 41)
	var people: Array = damaged["people"]
	people.append(0)
	check.call(not TowerSim.new(0).load_state(damaged), "migration: a save with a damaged people list is refused")
