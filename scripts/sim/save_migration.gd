class_name SaveMigration
extends RefCounted
## Save migration (#395): upgrades an older save dictionary, one version at a time, so a
## SAVE_VERSION bump does not strand the saves players already have.
##
## EVERY SAVE_VERSION BUMP IN Tower MUST ADD A STEP HERE. A step upgrades version N to N + 1: add
## a case for N in upgrade_step (a pure function: it returns a changed deep copy and never touches
## the argument or any tower), and describe it in the list below. tests/test_save_migration.gd fails
## if the current SAVE_VERSION has no step reaching it, and each step has its own test there.
## A bump whose change cannot be upgraded faithfully (state that cannot be derived from the old
## save) may instead raise MIN_VERSION above it, so older saves are refused with a clear message.
##
## Tower.load_state calls migrate before it validates anything, so a migrated save is held to the
## same checks as a fresh one. Integers and arrays only, so the simulation stays deterministic.
##
## Steps (each fills the new state with the defaults of a tower where it is unused):
##   40 -> 41  rooms: appends the empty stacked-flight layer (count 0)            (#259)
##   41 -> 42  adds "mood" (no shock); people records grow from 12 to 14 ints,
##             every person gaining mood 75 and 0 low days                        (#286)
##   42 -> 43  adds "life" (no couples, children, promotions or stories); a one-int mood
##             array (shock only) gains the empty shocked list                    (#287)
##   43 -> 44  commerce: appends visitors_today 0                                 (#383)
##   44 -> 45  fire: appends the charred-room list, empty                         (#373)
##   48 -> 49  adds "pipe", "stall" and "festival" at rest: no burst, stall or festival, each stream at 0  (#472 to #474)
##   49 -> 50  adds "wedding" at rest: none set, no top rank                      (#33)
##   50 -> 51  adds "cheated" 0: no cheats used                                  (#39)
##   51 -> 52  adds "theatre" at rest: no theatre has a film                      (#500)
##   52 -> 53  adds "difficulty" 1: Normal, which changes nothing                (#380)
##   53 -> 54  no layout change: the bowling alley and arcade append two kinds to the catalogue ids (#324)
##   54 -> 55  adds "looks": every existing office, restaurant, fast food and shop is given the look the old
##             view formula chose for it, so nothing changes on load once the shop has 12 looks  (#516)
##   55 -> 56  no layout change: the four outdoor spaces append four kinds to the catalogue ids (#320)
##   56 -> 57  adds "districts" at rest: none announced yet                       (#295)
##   57 -> 58  no layout change: the family condo and the grand family condo append two kinds to the catalogue ids (#321)
##   58 -> 59  no array changes: the metro station spans the whole floor now. load_state widens an old 32-wide
##             station that has its floor to itself, and removes and refunds ($1,000,000) one that does not  (#361)
##   59 -> 60  commerce: inserts the lunch walkers (count 0) before its last number, visitors today  (#83)
##   60 -> 61  adds "new_year" at rest: no New Year's Eve held or skipped yet                          (#541)
##   61 -> 62  adds "parade" at rest: no Thanksgiving parade held or skipped yet                       (#542)
##   62 -> 63  adds "fourth" at rest: no Fourth of July held or skipped yet                             (#552)
##   45 -> 46  vip: appends the air-arrival stream (state 0), no draw yet (day -1), not by air  (#409)
##   63 -> 64  demands: one int becomes four: open mask, all 4 staggered demands released, no release day (-1), all warned  (#558)
##   64 -> 65  the 20-day year (#586): clock day WD2 becomes the last weekday and WE moves to day 4, saved day counts
##             (vip, new_year, demands) are re-counted, and events gains its last random card tick (none)
##   65 -> 66  adds "rush_report" at rest: no rush counted, none remembered  (#582)
##   66 -> 67  adds "tenant_requests" at rest: nothing rolled or open, nothing paid  (#584)
##   67 -> 68  adds "scenario" at rest: no scenario, a free game                  (#583)
##   68 -> 69  no layout change: a worker housed in a condo is an ordinary home and work pair; Housing.update re-derives who is housed each day (#83)
##   69 -> 70  adds "parcels" at rest: no parcel room has served anyone, no courier yet (#606)
##   70 -> 71  adds "lot" 0: Classic, the 400-wide lot from B10 to 100 every older tower was built on (#621)
##   71 -> 72  adds "story_arcs" at rest: no tenant story rolled or open  (#631)
##   72 -> 73  adds "custom" (none: empty) and "sandbox" 0: a preset game with no Custom values or sandbox mark (#639)
##   73 -> 74  adds "solar" at rest: no periods counted this quarter, none rainy (#609)
##   76 -> 77  no layout change: floor cells may carry flag 8 (a sky bridge) and the catalogue appends sky_bridge (#624)
##   83 -> 84  hospital: each counted patient gains its next stage (1: the emergency room is done), then a count of rooms that served (0)  (#703)
##   81 -> 82  adds "cogen" at rest: no missed maintenance day, no outage, nothing lost  (#675)
##   82 -> 83  people: records grow from 14 to 15 ints, each person gaining a birth day; life gains the life records and an empty
##             departures ring. Birth days come from the age the old hash gave: the same bands, now as ages (young 18-29, adult
##             30-54, senior 65-80 for someone with no work room and 55-64 for a worker, so nobody is past retiring on load), and
##             children 0-17, so they keep growing up. Everyone but a courier gets a one-entry life record (arrived, or born for a child)
##             dated -1: the day is not known. Pure functions of the save's name seed, ids and clock (#713)
##   84 -> 85  adds "outings" at rest: no day planned, no outing under way  (#713)
##   80 -> 81  adds "crossing" at rest: nobody has crossed between the towers, no counters (#712)
##   79 -> 80  adds "hospital" at rest: no outside patient served, none counted  (#703)
##   78 -> 79  adds "records" at rest: no star day recorded, highs 0, no best quarter  (#692)
##   77 -> 78  Custom's values gain the scenario deadline percent after the pace percent, 100 (#690)
##   75 -> 76  story_arcs: the day each template last started (12 ints, after the 7 header ints) and an aux int on each open story  (#633)
##   74 -> 75  adds "mods" (none), "mod_fingerprint" 0 and "mod_kinds" (none): the built-in catalogue every older tower ran on (#627)
## Versions below MIN_VERSION are refused: the layout before #259 is not recorded here.

const ClockScript := preload("res://scripts/sim/clock.gd")
const PipeScript := preload("res://scripts/sim/pipe.gd")
const StallScript := preload("res://scripts/sim/stall.gd")
const FestivalScript := preload("res://scripts/sim/festival.gd")
const NewYearScript := preload("res://scripts/sim/new_year.gd")
const ParadeScript := preload("res://scripts/sim/parade.gd")
const FourthScript := preload("res://scripts/sim/fourth_of_july.gd")
const WeddingScript := preload("res://scripts/sim/wedding.gd")
const TheatreScript := preload("res://scripts/sim/theatre.gd")
const SolarScript := preload("res://scripts/sim/solar.gd")
const CogenScript := preload("res://scripts/sim/cogen.gd")
const RecordsScript := preload("res://scripts/sim/records.gd")
const HospitalScript := preload("res://scripts/sim/hospital.gd")
const ParcelsScript := preload("res://scripts/sim/parcels.gd")
const RushReportScript := preload("res://scripts/sim/rush_report.gd")
const TenantRequestsScript := preload("res://scripts/sim/tenant_requests.gd")
const StoryArcsScript := preload("res://scripts/sim/story_arcs.gd")
const DistrictsScript := preload("res://scripts/sim/districts.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const NamesScript := preload("res://scripts/sim/names.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const ScenarioScript := preload("res://scripts/sim/scenario.gd")
const MIN_VERSION := 40
## The looks each kind had before v55 (#516), frozen: the old automatic look was a hash of the room id modulo this.
const OLD_LOOK_COUNTS: Dictionary = {"office": 5, "restaurant": 4, "fast_food": 4, "retail": 4}
const PEOPLE_HEADER := 3  ## Ints before the person records in "people".
const PEOPLE_OLD_FIELDS := 12  ## Per person before mood (v41).
const PEOPLE_ARRIVAL_SPREAD := 15  ## People.ARRIVAL_SPREAD: a courier's offset field holds more.
const MOOD_START := 75  ## People.MOOD_START: a person arriving fairly content.


## True when a save of this version can be upgraded up to target by the steps below.
static func can_migrate(version: Variant, target: int) -> bool:
	if typeof(version) != TYPE_INT or version < MIN_VERSION or version > target:
		return false
	for v in range(version, target):
		if upgrade_step(v, {"version": v}).is_empty():
			return false
	return true


## Upgrades data to version target, or returns an empty dictionary if it cannot be done.
## A save already at target comes back as it was.
static func migrate(data: Dictionary, target: int) -> Dictionary:
	var version: Variant = data.get("version", 0)
	if not can_migrate(version, target):
		return {}
	var current := data
	for v in range(version, target):
		current = upgrade_step(v, current)
		if current.is_empty():
			return {}
	return current


## One step, version -> version + 1, as a changed deep copy. Returns an empty dictionary when
## there is no step for version or the data does not have the shape that version had.
static func upgrade_step(version: int, data: Dictionary) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	match version:
		40:
			_append(out, "rooms", [0])
		41:
			out["mood"] = [0]  # the v42 layout: the shock alone
			if not _widen_people(out):
				return {}
		42:
			out["life"] = [0, 0, 0, 0]
			var mood: Variant = out.get("mood")
			if mood is Array and mood.size() == 1:
				mood.append(0)
		43:
			_append(out, "commerce", [0])
		44:
			_append(out, "fire", [0])
		45:
			_append(out, "vip", [0, -1, 0])  # Vip.DEFAULT_STREAM, no draw made, not by air
		46:
			out["weather"] = [0, 0, 0, 0]  # Weather.DEFAULT_STREAM, no rain, treasure not found: its spot comes from the seed
		47:
			_append(out, "vip", [0, 0, 0])  # no open notice, no rate chosen, no reasons
		48:
			out["pipe"] = PipeScript.rest_ints()  # no burst, the stream at its default (#472)
			out["stall"] = StallScript.rest_ints()  # no stall, nothing armed (#473)
			out["festival"] = FestivalScript.rest_ints()  # no festival armed, announced or held (#474)
		49:
			out["wedding"] = WeddingScript.rest_ints()  # no wedding set, no top rank (#33)
		50:
			out["cheated"] = 0  # no cheats used (#39)
		51:
			out["theatre"] = TheatreScript.rest_ints()  # no theatre has a film (#500)
		52:
			out["difficulty"] = 1  # Normal (Difficulty.NORMAL): changes nothing (#380)
		53:
			pass  # the bowling alley and arcade only append catalogue ids: a v53 save loads as it is (#324)
		54:
			if not _freeze_looks(out):
				return {}
		55:
			pass  # the four outdoor spaces only append catalogue ids: a v55 save loads as it is (#320)
		56:
			out["districts"] = DistrictsScript.rest_ints()  # none announced: the first day found one will say so (#295)
		57:
			pass  # the two family condos only append catalogue ids: a v57 save loads as it is (#321)
		58:
			pass  # no array changes: Tower.load_state widens or refunds an old 32-wide metro station (#361)
		59:
			_add_lunch_walkers(out)
		60:
			out["new_year"] = NewYearScript.rest_ints()  # no New Year's Eve held or skipped (#541)
		61:
			out["parade"] = ParadeScript.rest_ints()  # no parade held or skipped (#542)
		62:
			out["fourth"] = FourthScript.rest_ints()  # no Fourth of July held or skipped (#552)
		63:
			out["demands"] = _stagger_demands(out.get("demands"))  # every staggered demand already released (#558)
		64:
			if not _widen_calendar(out):
				return {}
		65:
			out["rush_report"] = RushReportScript.rest_ints()  # no rush counted or remembered (#582)
		66:
			out["tenant_requests"] = TenantRequestsScript.rest_ints()  # nothing rolled, open or paid (#584)
		67:
			out["scenario"] = ScenarioScript.rest_ints()  # no scenario: a free game (#583)
		68:
			pass  # nobody was housed in a condo before; the daily pass starts it (#83)
		69:
			if not out.has("parcels"):  # idempotent: a save that already has it keeps it
				out["parcels"] = ParcelsScript.rest_ints()  # no parcel room has served, no courier sent (#606)
		70:
			if not out.has("lot"):  # idempotent: a save that already has it keeps it
				out["lot"] = 0  # Lot.CLASSIC: every tower before #621 stood on the Classic lot
		71:
			if not out.has("story_arcs"):  # idempotent: a save that already has it keeps it
				out["story_arcs"] = [0, 0, 0, 0, 0, -1000, 0]  # no story rolled or open (#631); the v72 layout, upgraded by the v75 step
		72:
			if not out.has("custom"):  # idempotent: a save that already has them keeps them
				out["custom"] = []  # no Custom values: a preset game (#639)
			if not out.has("sandbox"):
				out["sandbox"] = 0  # not a sandbox tower (#639)
		73:
			if not out.has("solar"):  # idempotent: a save that already has it keeps it
				out["solar"] = SolarScript.rest_ints()  # no periods counted yet (#609)
		74:
			if not out.has("mods"):  # idempotent: a save that already has them keeps them
				out["mods"] = []  # no mods: the built-in catalogue (#627)
			if not out.has("mod_fingerprint"):
				out["mod_fingerprint"] = 0
			if not out.has("mod_kinds"):
				out["mod_kinds"] = []
		75:
			var arcs: Variant = out.get("story_arcs")
			if arcs is Array and (arcs as Array).size() == 7 + 9 * int((arcs as Array)[6]):  # the v72 layout; idempotent: a new one keeps itself
				var old: Array = arcs
				var upgraded: Array = old.slice(0, 7)
				for _k in 12:
					upgraded.append(old[5])  # no template is known to have started later than the last start: no reuse gap is lost
				for n in int(old[6]):
					upgraded.append_array(old.slice(7 + n * 9, 16 + n * 9))
					upgraded.append(0)  # the aux int: no ask baseline yet (#633)
				out["story_arcs"] = upgraded
		76:
			pass  # sky bridges (#624): a floor flag and a catalogue row at the end; an older save has none and loads unchanged
		77:
			var values: Variant = out.get("custom")
			if values is Array and (values as Array).size() == 13:  # the v77 Custom layout; idempotent: a 14-int array keeps itself
				(values as Array).insert(9, 100)  # the scenario deadline percent (#690) sits after pace: 100, today's deadlines
		78:
			if not out.has("records"):  # idempotent: a save that already has it keeps it
				out["records"] = RecordsScript.rest_ints()  # no history before the Desk (#692)
		79:
			if not out.has("hospital"):  # idempotent: a save that already has it keeps it
				out["hospital"] = [0, 0]  # outside patients were abstract counts before (#703); the v80 layout, widened by the v82 step
		80:
			if not out.has("crossing"):  # idempotent: a save that already has it keeps it
				out["crossing"] = []  # the towers' street and bridge crossings are counted from here (#712)
		81:
			if not out.has("cogen"):  # idempotent: a save that already has it keeps it
				out["cogen"] = CogenScript.rest_ints()  # the plant had no upkeep visit or outage before (#675)
		82:
			if not _add_birth_days(out):
				return {}
		83:
			var old: Variant = out.get("hospital")
			if old is Array and (old as Array).size() >= 2 and typeof((old as Array)[1]) == TYPE_INT and (old as Array).size() == 2 + int((old as Array)[1]):  # idempotent: only the v83 layout
				var fresh: Array = [(old as Array)[0], (old as Array)[1]]
				for k in range(2, (old as Array).size()):
					fresh.append((old as Array)[k])
					fresh.append(1)  # already counted at the emergency room
				fresh[1] = (old as Array)[1]
				fresh.append(0)
				out["hospital"] = fresh
		84:
			if not out.has("outings"):  # idempotent: a save that already has it keeps it
				out["outings"] = []  # nobody has been planned an outing yet (#713)
		_:
			return {}
	out["version"] = version + 1
	return out


## The v65 calendar (#586): a day of the 3-day quarter becomes the same day type in the 5-day week, the day counts the
## sim saved (Hotel.night_of values) are re-counted the same way, and the events block gains its last-random-card tick.
static func _widen_calendar(out: Dictionary) -> bool:
	if not out.has("clock") and not out.has("events"):
		return true  # a bare version marker (can_migrate probes with one): nothing to change
	var clock: Variant = out.get("clock")
	var events: Variant = out.get("events")
	if not (clock is Array and clock.size() == 6 and events is Array and events.size() >= 7):
		return false
	if not _events_in_v64_layout(events):
		return true  # already the v65 layout (a test stamps an old version on a current save): nothing to change
	clock[2] = ClockScript.day_from_v64(int(clock[2]))
	events.insert(5, 0)  # no random card has opened yet (the gap is clear)
	var vip: Variant = out.get("vip")
	if vip is Array and vip.size() >= 8:
		for at in [2, 3, 7]:  # visit day, next visit day, last draw day
			vip[at] = ClockScript.day_count_from_v64(int(vip[at]))
	var new_year: Variant = out.get("new_year")
	if new_year is Array and new_year.size() >= 2:
		new_year[1] = ClockScript.day_count_from_v64(int(new_year[1]))
	var demands: Variant = out.get("demands")
	if demands is Array and demands.size() == 4:
		demands[2] = ClockScript.day_count_from_v64(int(demands[2]))
	return true


## True when the events ints have the v64 layout: no last-random-card field, so the open count is the sixth int and the
## ints end exactly after the resolved log. (The v65 layout reads as something else, so this also tells the two apart.)
static func _events_in_v64_layout(events: Array) -> bool:
	if typeof(events[5]) != TYPE_INT or events[5] < 0 or events[5] > 3:  # EventsScript.MAX_OPEN
		return false
	var at: int = 6 + int(events[5]) * 7
	if events.size() <= at or typeof(events[at]) != TYPE_INT or events[at] < 0:
		return false
	return events.size() == at + 1 + int(events[at]) * 4


## The demands ints of v64: the old open mask, then everything released and warned, so an old save changes nothing.
static func _stagger_demands(old: Variant) -> Array:
	if old is Array and old.size() == 4:
		return old  # already in the v64 layout
	var open: int = int(old[0]) if old is Array and old.size() == 1 and typeof(old[0]) == TYPE_INT else 0
	return [open, 4, -1, 15]


## The look RoomRecipes.variant_for chose before v55: a multiplicative hash of the room id, modulo the look count.
static func old_look(room_id: int, count: int) -> int:
	return (((room_id + 1) * 2654435761) >> 11) % count


## Adds "looks" holding each existing room's current automatic look. False if "rooms" is not a whole table.
static func _freeze_looks(out: Dictionary) -> bool:
	var rooms: Variant = out.get("rooms")
	if rooms == null:  # can_migrate probes a step with a bare version: no rooms, no looks
		out["looks"] = [0]
		return true
	if not (rooms is Array) or rooms.size() < 2 or typeof(rooms[1]) != TYPE_INT or rooms[1] < 0 or rooms.size() < 2 + 3 * rooms[1]:
		return false
	var pairs: Array[int] = []
	var count := 0
	for i in range(rooms[1]):  # rooms are listed by ascending id, so the pairs are too
		var kind_index: int = rooms[3 + 3 * i]
		if kind_index < 0 or kind_index >= CatalogueScript.IDS.size():
			continue
		var kind: String = CatalogueScript.IDS[kind_index]
		if OLD_LOOK_COUNTS.has(kind):
			pairs.append_array([rooms[2 + 3 * i], old_look(rooms[2 + 3 * i], OLD_LOOK_COUNTS[kind])] as Array[int])
			count += 1
	var looks: Array[int] = [count]
	looks.append_array(pairs)
	out["looks"] = looks
	return true


## Inserts the empty lunch walkers list (#83) before commerce's last number, unless the array is already laid out with one
## (a test or a hand-edited save may carry the newer layout under an old version number).
static func _add_lunch_walkers(out: Dictionary) -> void:
	var commerce: Variant = out.get("commerce")
	if not commerce is Array or commerce.size() < 5 or typeof(commerce[3]) != TYPE_INT or commerce[3] < 0:
		return
	var at: int = 4 + 3 * commerce[3]
	if commerce.size() <= at or typeof(commerce[at]) != TYPE_INT or commerce[at] < 0:
		return
	if commerce.size() == at + 2 + 2 * commerce[at]:
		commerce.insert(commerce.size() - 1, 0)


static func _append(out: Dictionary, key: String, extra: Array) -> void:
	var ints: Variant = out.get(key)
	if ints is Array:
		ints.append_array(extra)


## Adds mood and low days to each person record. False if the array is not a whole number of records.
static func _widen_people(out: Dictionary) -> bool:
	var ints: Variant = out.get("people")
	if not ints is Array:
		return true  # absent or not an array: load_state refuses it
	if ints.size() < PEOPLE_HEADER or typeof(ints[2]) != TYPE_INT or ints.size() != PEOPLE_HEADER + PEOPLE_OLD_FIELDS * ints[2]:
		return false
	var wide: Array = ints.slice(0, PEOPLE_HEADER)
	for n in ints[2]:
		var at: int = PEOPLE_HEADER + n * PEOPLE_OLD_FIELDS
		wide.append_array(ints.slice(at, at + PEOPLE_OLD_FIELDS))
		wide.append_array([MOOD_START, 0])
	out["people"] = wide
	return true


## v82 (#713): gives each person a birth day and the life state its empty records. The birth day is today minus the age the old
## band hash implies (NamesScript.arrival_age: workers capped at 64, children 0 to 17). False if the arrays are not the shape v81 had.
static func _add_birth_days(out: Dictionary) -> bool:
	var people: Variant = out.get("people")
	var clock: Variant = out.get("clock")
	var names: Variant = out.get("names")
	var life: Variant = out.get("life")
	if not (people is Array and clock is Array and names is Array and life is Array):
		return not out.has("people") and not out.has("life")  # a bare version marker (can_migrate probes with one): nothing to change
	if life.is_empty():
		return false
	if life.size() > _old_life_size(life):
		return true  # idempotent: a save already in the v82 layout keeps its birth days and records
	if clock.size() != 6 or names.is_empty() or people.size() < PEOPLE_HEADER or typeof(people[2]) != TYPE_INT or people.size() != PEOPLE_HEADER + 14 * people[2]:
		return false
	var kids := {}
	var at := 1 + 2 * int(life[0])
	for n in int(life[at]):
		kids[life[at + 1 + n]] = true
	var seed_value: int = names[0]
	var today: int = ((int(clock[4]) - 1) * ClockScript.QUARTERS_PER_YEAR + int(clock[3])) * ClockScript.DAYS_PER_QUARTER + int(clock[2])
	var wide: Array = people.slice(0, PEOPLE_HEADER)
	var records: Array = []
	var arrived := 0
	for n in people[2]:
		var b: int = PEOPLE_HEADER + n * 14
		var id: int = people[b]
		var age: int
		if kids.has(id):
			age = NamesScript.child_age(seed_value, id)
		else:
			age = NamesScript.arrival_age(seed_value, id, people[b + 2] != -1)
		wide.append_array(people.slice(b, b + 14))
		wide.append(AgeingScript.birth_for(age, today, NamesScript.birthday_roll(seed_value, id)))
		if people[b + 3] > PEOPLE_ARRIVAL_SPREAD and people[b + 1] == -1 and people[b + 2] == -1:
			continue  # a courier (People.is_courier): a visitor, with no record
		arrived += 1
		records.append_array([id, 1, 1 if kids.has(id) else 0, -1, -1])  # born (REC_BORN) or arrived (REC_ARRIVED), the day unknown
	out["people"] = wide
	life.append(arrived)  # a life record for everyone here, as one tenant who has just arrived; no departures yet
	life.append_array(records)
	life.append(0)
	return true


## The size of the v81 life ints (couples, children, promoted, then the story log), read from their counts.
static func _old_life_size(life: Array) -> int:
	var at := 1 + 2 * int(life[0])
	at += 1 + int(life[at])
	at += 1 + int(life[at])
	return at + 1 + 5 * int(life[at])
