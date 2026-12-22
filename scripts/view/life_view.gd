class_name LifeView
extends RefCounted
## The Life tab and the Tower Desk's People summary (#713, part 3), built from the life record's codes in our own wording.
## Reads the sim through Life's accessors only; nothing here changes it.

const LifeScript := preload("res://scripts/sim/life.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")

const STAGE_NAMES: Array[String] = ["child", "young adult", "adult", "senior", "elder"]
const UNKNOWN_DAY := "before records began"
const MOVED_AWAY := "moved away"
const REGARDING: Array[String] = ["Partner", "Child", "Parent"]  ## Family roles shown, in this order.


## "Y2 Q3" for a sim day count (Ageing.day_of), or "before records began" for -1.
static func date_text(day: int) -> String:
	if day < 0:
		return UNKNOWN_DAY
	var quarter_index := day / ClockScript.DAYS_PER_QUARTER
	return "Y%d Q%d" % [quarter_index / ClockScript.QUARTERS_PER_YEAR + 1, quarter_index % ClockScript.QUARTERS_PER_YEAR + 1]


## The game year (1-based) a sim day falls in, or 0 for an unknown day.
static func year_of_day(day: int) -> int:
	return 0 if day < 0 else day / ClockScript.DAYS_PER_YEAR + 1


## The words for one record entry [type, day, other]; `names` is the tower's Names.
static func entry_text(entry: Array[int], names: Object) -> String:
	var other: String = names.name_of(entry[2]) if entry[2] != -1 else ""
	match entry[0]:
		LifeScript.REC_ARRIVED: return "Came to the tower"
		LifeScript.REC_BORN: return "Born in the tower"
		LifeScript.REC_MOVED_HOME: return "Moved in with %s" % other if other != "" else "Moved to a new home"
		LifeScript.REC_COUPLED: return "Became a couple with %s" % other if other != "" else "Became a couple"
		LifeScript.REC_CHILD_BORN: return "Welcomed a child, %s" % other if other != "" else "Welcomed a child"
		LifeScript.REC_PROMOTED: return "Was promoted"
		LifeScript.REC_CAME_OF_AGE: return "Came of age"
		LifeScript.REC_JOB: return "Took a job in the tower"
		LifeScript.REC_RETIRED: return "Retired"
		LifeScript.REC_MOVED_AWAY: return "Moved away for good"
	return "Something happened"


## "Age 34, adult", or "Moved away" when they are gone.
static func age_line(tower: Object, id: int) -> String:
	var age: int = tower.life.age_of(tower, id)
	if age < 0:
		return "Age unknown"
	return "Age %d, %s" % [age, STAGE_NAMES[tower.life.stage_of(tower, id)]]


## The timeline, oldest first, one line each: "Y2 Q3  Retired", or "before records began  Came to the tower".
static func timeline(tower: Object, id: int) -> Array[String]:
	var lines: Array[String] = []
	for n in tower.life.record_count(id):
		var entry: Array[int] = tower.life.record_entry(id, n)
		lines.append("%s  %s" % [date_text(entry[1]), entry_text(entry, tower.names)])
	return lines


## Family worth a link: [{"role", "id", "name", "away"}], partner then children then parents, no one twice. Children and
## parents come from the record (the sim keeps no other parent link), so a record that has dropped an entry shows fewer.
static func family(tower: Object, id: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var seen: Dictionary = {id: true}
	var partner: int = tower.life.partner_of(id)
	var children: Array[int] = []
	var parents: Array[int] = []
	for n in tower.life.record_count(id):
		var entry: Array[int] = tower.life.record_entry(id, n)
		if entry[2] == -1:
			continue
		if entry[0] == LifeScript.REC_CHILD_BORN:
			children.append(entry[2])
		elif entry[0] == LifeScript.REC_BORN:
			parents.append(entry[2])
		elif entry[0] == LifeScript.REC_COUPLED and partner == -1:
			partner = entry[2]  # a partner who has since left
	var ordered: Array = [[REGARDING[0], [partner] if partner != -1 else []], [REGARDING[1], children], [REGARDING[2], parents]]
	for group: Array in ordered:
		for other: int in group[1]:
			if seen.has(other):
				continue
			seen[other] = true
			found.append({"role": group[0], "id": other, "name": tower.names.name_of(other), "away": not is_here(tower, other)})
	return found


## True when the person is in the tower now (so a link can jump to them).
static func is_here(tower: Object, id: int) -> bool:
	return tower.people.index_of(id) != -1


## The text on a family link or its dead stand-in.
static func family_text(member: Dictionary) -> String:
	return "%s: %s (%s)" % [member["role"], member["name"], MOVED_AWAY] if member["away"] else "%s: %s" % [member["role"], member["name"]]


## The Life tab body: age and stage, then the timeline.
static func life_lines(tower: Object, id: int) -> Array[String]:
	var lines: Array[String] = [age_line(tower, id)]
	var line_list := timeline(tower, id)
	if line_list.is_empty():
		lines.append("No milestones yet")
	lines.append_array(line_list)
	return lines


## Counts of life events by game year: {"born", "of_age", "retired", "left"} each as [this year, last year], read from every
## record in the tower and from the last departures the sim kept. A person's record keeps at most 8 entries, so a very busy life
## may not be counted in full; the numbers are a summary, not a ledger.
static func people_counts(tower: Object) -> Dictionary:
	var year: int = tower.clock.year()
	var counts := {"born": [0, 0], "of_age": [0, 0], "retired": [0, 0], "left": [0, 0]}
	var keys := {LifeScript.REC_BORN: "born", LifeScript.REC_CAME_OF_AGE: "of_age", LifeScript.REC_RETIRED: "retired", LifeScript.REC_MOVED_AWAY: "left"}
	var flats: Array = []
	for i in tower.people.count():
		flats.append(tower.life.record_of(tower.people.id_at(i)))
	var departed: Array[int] = tower.life._departed  # no accessor lists the departed: read the ring as it is stored
	var at := 0
	while at < departed.size():
		var n: int = departed[at + 1]
		var flat: Array[int] = []
		flat.assign(departed.slice(at + 2, at + 2 + n * LifeScript.REC_INTS))
		flats.append(flat)
		at += 2 + n * LifeScript.REC_INTS
	for flat: Array in flats:
		for n in flat.size() / LifeScript.REC_INTS:
			var key: String = keys.get(flat[n * LifeScript.REC_INTS], "")
			if key == "":
				continue
			var ago := year - year_of_day(flat[n * LifeScript.REC_INTS + 1])
			if flat[n * LifeScript.REC_INTS + 1] >= 0 and (ago == 0 or ago == 1):
				counts[key][ago] += 1
	return counts


## The People block for the Tower Desk: one line per event, "this year / last year".
static func people_lines(tower: Object) -> Array[String]:
	var c := people_counts(tower)
	var labels := {"born": "Babies born", "of_age": "Came of age", "retired": "Retired", "left": "Moved away"}
	var lines: Array[String] = []
	for key: String in ["born", "of_age", "retired", "left"]:
		lines.append("%s: %d this year, %d last year" % [labels[key], c[key][0], c[key][1]])
	return lines
