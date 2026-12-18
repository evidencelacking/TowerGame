class_name Advice
extends RefCounted
## The Tower Desk's advice (#692): a fixed table of rules, each with a weight, scored from facts read off the sim. Nothing here
## is random and nothing is saved: the same tower always gives the same ranked rows. Integers only, and read-only: it never
## changes the tower.
##
## Two steps. facts(t) reads the tower once into a Dictionary of ints (the slow part: it walks the rooms and the people, so
## the Desk asks for it when it opens and once a game day, never every frame). rank(facts) scores RULES against those facts and
## returns the best rows; it is cheap and pure, so a test can hand it a facts Dictionary and check one rule at a time.
##
## A rule is plain data:
##   id      short name, unique (tests and the Desk's pop-up checks use it)
##   fact    the facts key whose value drives it; the rule fires when min <= value <= max (max defaults to no limit)
##   weight  the base score; per adds that much for each unit of the value, up to cap extra (so more trouble ranks higher)
##   text    the action, in our own words; reason says why. {n} is the fact's value and {star} the next star.
##   kind    optional build-menu kind to suggest (the Show button arms it)
##   room    optional facts key naming a room id to look at (the Show button moves the camera there); -1 means none
## A row is {"id", "text", "reason", "weight", "target": {"kind": String, "room": int}} (a key is left out when it has none).

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const StarRulesScript := preload("res://scripts/sim/star_rules.gd")
const DemandsScript := preload("res://scripts/sim/demands.gd")
const ComplaintsScript := preload("res://scripts/sim/complaints.gd")
const GradesScript := preload("res://scripts/sim/grades.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const FinanceScript := preload("res://scripts/sim/finance.gd")
const RecordsScript := preload("res://scripts/sim/records.gd")
const VipScript := preload("res://scripts/sim/vip.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")

const DEFAULT_LIMIT := 5  ## Rows the Next steps tab shows at most (the design says 3 to 5).
const NO_ROOM := -1
const NO_LIMIT := 1 << 30
const CAP_QUARTERS := 99  ## quarters_left when the tower is not losing money.
const VACANT_FROM := 3  ## Vacant offices before the advice mentions them (new ones are always empty for a while).
const FULL_CONDOS_FROM := 4  ## Condos a tower needs before "all full" means something.
const OFFICES_FOR_FOOD := 10  ## Same as Complaints.FOOD_NEEDED_FROM.
const COMPLAINT_REASONS: Array[Array] = [
	[ComplaintsScript.NOISE, "c_noise", "w_noise"], [ComplaintsScript.RENT, "c_rent", "w_rent"], [ComplaintsScript.NO_FOOD, "c_food", "w_food"],
	[ComplaintsScript.UNREACHED, "c_unreached", "w_unreached"],
]

## The stages of reading the tower (step) and the work a slice does, sized so one slice is about a millisecond on a tower of
## 5,000 people and 1,700 rooms (measured with tools/perf.py big, #700).
const ST_BASE := 0
const ST_CUT := 1
const ST_WORKERS := 2
const ST_HOMES := 3
const ST_OFFICES := 4
const ST_CONDOS := 5
const ST_ROWS := 6
const ST_STRESS := 7
const ST_COMPLAINTS := 8
const ST_GROCERY := 9
const ROOM_SLICE := 400  ## Rooms checked for vacancy in one slice.
const PEOPLE_SLICE := 700  ## People added into the stress sums in one slice.
const COMPLAINT_SLICE := 120  ## Rooms checked against every complaint reason in one slice.
const MAX_SLICES := 100000  ## The synchronous facts() gives up after this many slices (never reached: a tower has a few dozen).

const RULES: Array[Dictionary] = [
	{"id": "no_office", "fact": "no_office", "min": 1, "weight": 100, "text": "Build an office", "reason": "Offices bring workers and the first rent.", "kind": "office"},
	{"id": "security", "fact": "security_short", "min": 1, "weight": 98, "text": "Build a security office", "reason": "Needed for {goal}.", "kind": "security"},
	{"id": "suites", "fact": "suites_short", "min": 1, "weight": 90, "per": 4, "cap": 8, "text": "Build {n} more hotel suite(s)", "reason": "Needed for {goal}; keep them clean and stocked.", "kind": "hotel_suite"},
	{"id": "metro", "fact": "metro_short", "min": 1, "weight": 90, "text": "Build a metro station", "reason": "Needed for {goal}.", "kind": "metro"},
	{"id": "cut_off", "fact": "cut_off", "min": 1, "weight": 88, "per": 2, "cap": 10, "text": "Reconnect the cut-off rooms", "reason": "Rooms with no way in from the lobby: {n}.", "room": "cut_off_room"},
	{"id": "funds_out", "fact": "quarters_left", "min": 0, "max": 0, "weight": 99, "text": "Raise money or cut costs", "reason": "At last quarter's pace the funds run out within a quarter."},
	{"id": "funds_watch", "fact": "quarters_left", "min": 1, "max": 2, "weight": 55, "text": "Watch the money", "reason": "Funds last about {n} more quarter(s) at last quarter's pace."},
	{"id": "medical", "fact": "demand_medical", "min": 1, "weight": 82, "text": "Build a medical centre", "reason": "Open demand: the offices need one.", "kind": "medical"},
	{"id": "recycling", "fact": "demand_recycling", "min": 1, "weight": 80, "text": "Build or add recycling", "reason": "Open demand: rubbish is piling up.", "kind": "recycling"},
	{"id": "parking", "fact": "demand_parking", "min": 1, "weight": 78, "text": "Add parking spaces", "reason": "Open demand: not enough working spaces.", "kind": "parking_space"},
	{"id": "vip", "fact": "vip_due", "min": 1, "weight": 62, "text": "Keep a suite ready for the VIP", "reason": "A visit can start any evening; it needs a clean, empty suite.", "kind": "hotel_suite"},
	{"id": "no_food", "fact": "c_food", "min": 1, "weight": 70, "per": 1, "cap": 12, "text": "Open a restaurant or fast food", "reason": "Offices with nowhere to eat lunch: {n}.", "kind": "fast_food", "room": "w_food"},
	{"id": "distance", "fact": "c_distance", "min": 1, "weight": 66, "per": 1, "cap": 14, "text": "Add a lift or stairs nearer the worst spot", "reason": "Rooms too far from the lobby or lifts: {n}.", "kind": "local_shaft", "room": "w_distance"},
	{"id": "unreached", "fact": "c_unreached", "min": 1, "weight": 64, "per": 2, "cap": 10, "text": "Make the hotel rooms reachable", "reason": "Hotel rooms guests could not reach: {n}.", "room": "w_unreached"},
	{"id": "noise", "fact": "c_noise", "min": 1, "weight": 58, "per": 1, "cap": 12, "text": "Move noisy rooms away from homes", "reason": "Rooms that are too noisy: {n}.", "room": "w_noise"},
	{"id": "rent", "fact": "c_rent", "min": 1, "weight": 52, "per": 1, "cap": 10, "text": "Lower the rent where tenants complain", "reason": "Rooms where the rent is too high: {n}.", "room": "w_rent"},
	{"id": "grocery", "fact": "c_grocery", "min": 1, "weight": 50, "text": "Build a grocery store", "reason": "Condos with no grocery store in the tower: {n}.", "kind": "grocery"},
	{"id": "grow_condo", "fact": "grow_condo", "min": 1, "weight": 60, "per": 1, "cap": 10, "text": "Add condos", "reason": "{n} more people for {goal}; homes are the short side.", "kind": "condo"},
	{"id": "grow_office", "fact": "grow_office", "min": 1, "weight": 60, "per": 1, "cap": 10, "text": "Add offices", "reason": "{n} more people for {goal}.", "kind": "office"},
	{"id": "vacant", "fact": "vacant_offices", "min": 3, "weight": 44, "per": 1, "cap": 10, "text": "Fill the empty offices", "reason": "Offices with no tenants: {n}. Check the lifts and a lunch spot.", "room": "w_vacant"},
	{"id": "condos_full", "fact": "condos_full", "min": 1, "weight": 40, "text": "Build more homes", "reason": "Every condo is taken: room to grow.", "kind": "condo"},
	{"id": "cathedral", "fact": "cathedral_short", "min": 1, "weight": 56, "text": "Build a cathedral", "reason": "The top rank needs one, with 15,000 people.", "kind": "cathedral"},
	{"id": "requests", "fact": "requests_open", "min": 1, "weight": 36, "text": "Answer the tenant requests", "reason": "{n} waiting; the Milestones tab lists them."},
]

## Reasons the unasked pop-ups may fire for (the Desk checks these ids in a ranked list).
const URGENT_IDS: Array[String] = ["funds_out"]

## The approaches (Tab 3): our own short guides. "fits" is checked in order against the facts; the first that holds gives the
## verdict ("suits", "maybe" or "later") and the note, and the last row of each list always holds.
const APPROACHES: Array[Dictionary] = [
	{
		"id": "office_first", "name": "Office-first",
		"blurb": "Steady rent and the first workers. Build offices on a few floors with a lift and a lunch spot, then add homes.",
		"needs": "A lobby, a lift and stairs. A fast food or restaurant once there are 10 offices.",
		"mistake": "Too many offices with nowhere to eat or no lift capacity: workers get cross and leave.",
		"fits": [
			{"fact": "offices", "max": 7, "verdict": "suits", "note": "Fewer than 8 offices: rent starts here."},
			{"fact": "offices", "min": 8, "verdict": "maybe", "note": "You have a core of offices; balance it with homes."},
		],
	},
	{
		"id": "condo_first", "name": "Condo-first",
		"blurb": "A condo sells at once, so cash comes back fast. Little steady income, so mix in offices soon.",
		"needs": "Lifts near the homes. A grocery store once there are 10 condos.",
		"mistake": "Selling everything and then having no rent coming in.",
		"fits": [
			{"fact": "balance", "max": 399999, "verdict": "suits", "note": "Low on funds: sales bring cash back quickly."},
			{"fact": "balance", "min": 400000, "verdict": "maybe", "note": "Fine, but offices give steadier income."},
		],
	},
	{
		"id": "hotel", "name": "Hotel",
		"blurb": "Nightly rates with housekeeping behind the scenes, best with a service lift. Slow payback, big later; suites feed the VIP star.",
		"needs": "Housekeeping, ideally a service lift, and clean rooms reachable from the lobby.",
		"mistake": "Rooms with no housekeeping: they go dirty and guests stop coming.",
		"fits": [
			{"fact": "stars", "max": 1, "verdict": "later", "note": "Rooms from 2 stars; suites from 3."},
			{"fact": "balance", "max": 599999, "verdict": "later", "note": "Needs funds to start: build up first."},
			{"fact": "stars", "min": 2, "verdict": "suits", "note": "You have the stars and the funds."},
		],
	},
	{
		"id": "mixed_use", "name": "Mixed-use",
		"blurb": "Shops and food keep people fed and add takings. Put them where people already walk.",
		"needs": "A few hundred people to spend money, and lifts that reach the shop floors.",
		"mistake": "Shops far from the lobby or the lifts: nobody finds them.",
		"fits": [
			{"fact": "pop", "max": 299, "verdict": "later", "note": "Needs 300+ people to pay off."},
			{"fact": "pop", "min": 300, "verdict": "suits", "note": "You have the crowd for it."},
		],
	},
]


## Reads the tower into the facts the rules score, all at once. Costs about 20 ms on a 5,000-person tower, so the Desk uses
## begin() and step() instead, one slice a frame (#700); this wrapper is for tests, tools and one-off asks.
static func facts(t: Object) -> Dictionary:
	var job := begin(t)
	var guard := 0
	while not step(t, job) and guard < MAX_SLICES:
		guard += 1
	return job["f"]


## An unfinished read of the tower (see step). The facts it builds are in job["f"]; job["done"] says it is complete.
static func begin(t: Object) -> Dictionary:
	return {"f": {}, "stage": ST_BASE, "at": 0, "done": false, "slices": 0}


## Does one slice of work (at most about 1 ms on the 5,430-person tower) and returns true when the facts are complete. A slice
## reads what the tower holds now, so a tower that changes between slices gives facts a few frames old in places: fine for advice.
## The same tower, left alone, gives the same facts however the slices fall. Integers only; reads, never writes.
static func step(t: Object, job: Dictionary) -> bool:
	if bool(job["done"]):
		return true
	job["slices"] = int(job["slices"]) + 1
	var f: Dictionary = job["f"]
	match int(job["stage"]):
		ST_BASE:
			_base_facts(t, job)
			_next(job)
		ST_CUT:
			_cut_off_facts(t, f)
			_next(job)
		ST_WORKERS:
			job["workers"] = t.people.worker_counts()
			_next(job)
		ST_HOMES:
			job["homes"] = t.people.home_counts()
			_next(job)
		ST_OFFICES:
			var ids: Array[int] = t.rooms.ids_of_kind("office")
			var workers: Dictionary = job["workers"]
			var vacant := int(f.get("vacant_offices", 0))
			var at := int(job["at"])
			var end := mini(at + ROOM_SLICE, ids.size())
			while at < end:
				var id := ids[at]
				if not workers.has(id) and not t.rooms.is_cut_off(id):
					vacant += 1
					if int(f.get("w_vacant", NO_ROOM)) == NO_ROOM:
						f["w_vacant"] = id
				at += 1
			f["vacant_offices"] = vacant
			job["at"] = at
			if at >= ids.size():
				_next(job)
		ST_CONDOS:
			var condo_ids: Array[int] = job["condo_ids"]
			var homes: Dictionary = job["homes"]
			var vacant_condos := int(f.get("vacant_condos", 0))
			var at := int(job["at"])
			var end := mini(at + ROOM_SLICE, condo_ids.size())
			while at < end:
				if not homes.has(condo_ids[at]):
					vacant_condos += 1
				at += 1
			f["vacant_condos"] = vacant_condos
			job["at"] = at
			if at >= condo_ids.size():
				# Homes full is good news, but not a reason to build more homes while the star wants offices (the two rows would disagree).
				f["condos_full"] = 1 if int(f["condos"]) >= FULL_CONDOS_FROM and vacant_condos == 0 and int(f["grow_office"]) == 0 else 0
				_next(job)
		ST_ROWS:
			job["rows"] = t.people.eval_rows()
			job["by_home"] = {}
			job["by_work"] = {}
			_next(job)
		ST_STRESS:
			var rows: PackedInt64Array = job["rows"]
			var by_home: Dictionary = job["by_home"]
			var by_work: Dictionary = job["by_work"]
			var at := int(job["at"])
			var end := mini(at + PEOPLE_SLICE * PeopleScript.EVAL_ROW, rows.size())
			while at < end:
				_add_stress(by_home, int(rows[at + 1]), int(rows[at + 3]))
				_add_stress(by_work, int(rows[at + 2]), int(rows[at + 3]))
				at += PeopleScript.EVAL_ROW
			job["at"] = at
			if at >= rows.size():
				job["rows"] = PackedInt64Array()
				_next(job)
		ST_COMPLAINTS:
			var ids: Array[int] = job["room_ids"]
			var at := int(job["at"])
			var end := mini(at + COMPLAINT_SLICE, ids.size())
			_complaint_slice(t, f, job, ids, at, end)
			job["at"] = end
			if end >= ids.size():
				_next(job)
		ST_GROCERY:
			f["c_grocery"] = int(f["condos"]) if t.complaints.lacks_grocery() else 0
			_next(job)
		_:
			_finish_facts(t, f)
			job["done"] = true
	return bool(job["done"])


## Moves the job to its next stage with the cursor back at the start.
static func _next(job: Dictionary) -> void:
	job["stage"] = int(job["stage"]) + 1
	job["at"] = 0


## The cheap facts: stars, population, the next star's requirements and the open demands.
static func _base_facts(t: Object, job: Dictionary) -> void:
	var f: Dictionary = job["f"]
	var stars: int = t.stars
	var next_star := stars + 1
	var tower_facts: Dictionary = t.star_facts()
	var rooms: RoomsScript = t.rooms
	var lists: Dictionary = rooms.kind_lists()
	f["stars"] = stars
	f["star"] = next_star
	f["pop"] = int(tower_facts.get("population", 0))
	f["balance"] = int(t.ledger.balance)
	var offices: int = _count(lists, ["office"])
	var condo_ids: Array[int] = []
	for kind: String in lists:
		if CatalogueScript.is_condo(kind):
			condo_ids.append_array(lists[kind] as Array[int])
	var condos := condo_ids.size()
	job["condo_ids"] = condo_ids
	job["room_ids"] = rooms.room_ids().duplicate()
	f["offices"] = offices
	f["condos"] = condos
	f["suites"] = int(tower_facts.get("suites", 0))
	f["no_office"] = 1 if offices == 0 else 0
	# The next star's requirements that are not met yet.
	var row: Dictionary = {}
	if StarRulesScript.REQUIREMENTS.has(next_star):
		row = StarRulesScript.REQUIREMENTS[next_star]
	elif stars >= int(StarRulesScript.TOP_RANK["stars"]):
		row = {"population": StarRulesScript.TOP_RANK["population"]}  # the top rank is the goal after star 5
	f["cathedral_short"] = 1 if stars >= int(StarRulesScript.TOP_RANK["stars"]) and rooms.ids_of_kind("cathedral").is_empty() else 0
	var pop_need: int = int(row.get("population", 0))
	var pop_short: int = maxi(pop_need - int(f["pop"]), 0)
	f["pop_short"] = pop_short
	f["pop_pct"] = (int(f["pop"]) * 100 / pop_need) if pop_need > 0 else 100
	f["security_short"] = 1 if (int(row.get("security", 0)) > int(tower_facts.get("security", 0)) or t.demands.is_open(DemandsScript.SECURITY)) and int(tower_facts.get("security", 0)) == 0 else 0
	var suites_need: int = int(row.get("suites", 0))
	if t.demands.is_open(DemandsScript.SUITE):
		suites_need = maxi(suites_need, DemandsScript.SUITES_FOR_STAR_4)
	f["suites_short"] = maxi(suites_need - int(f["suites"]), 0)
	f["metro_short"] = maxi(int(row.get("metro", 0)) - int(tower_facts.get("metro", 0)), 0)
	f["demand_medical"] = 1 if t.demands.is_open(DemandsScript.MEDICAL) else 0
	f["demand_recycling"] = 1 if t.demands.is_open(DemandsScript.RECYCLING) else 0
	f["demand_parking"] = 1 if t.demands.is_open(DemandsScript.PARKING) else 0
	var grow := 1 if pop_short > 0 else 0
	var homes_short := 1 if condos * 2 < offices else 0
	f["grow_condo"] = pop_short if grow == 1 and homes_short == 1 else 0
	f["grow_office"] = pop_short if grow == 1 and homes_short == 0 else 0
	for r: Array in COMPLAINT_REASONS:
		f[r[1]] = 0
		f[r[2]] = NO_ROOM
	f["c_distance"] = 0
	f["w_distance"] = NO_ROOM
	f["vacant_offices"] = 0
	f["w_vacant"] = NO_ROOM
	f["vacant_condos"] = 0


## Rooms with no way in.
static func _cut_off_facts(t: Object, f: Dictionary) -> void:
	var rooms: RoomsScript = t.rooms
	var cut := 0
	var first_cut := NO_ROOM
	for id: int in rooms.cut_off:
		if rooms.has_room(id):
			cut += 1
			if first_cut == NO_ROOM or id < first_cut:
				first_cut = id
	f["cut_off"] = cut
	f["cut_off_room"] = first_cut


## The facts that need the money and the clock, once the rest is read.
static func _finish_facts(t: Object, f: Dictionary) -> void:
	f.merge(money_facts(t))
	# The VIP: a visit may start (3 stars, none in play, none good yet, the day is reached).
	var vip: VipScript = t.vip
	var night: int = HotelScript.night_of(t.clock)
	f["vip_due"] = 1 if int(f["stars"]) >= VipScript.VISIT_STARS and not vip.is_visiting() and not vip.is_good() and night >= vip.next_day() and int(f["suites"]) > 0 else 0
	f["requests_open"] = t.tenant_requests.open_count()


## What the last closed quarter earned or lost (operating result) and how many more such quarters the funds last: {"last_net",
## "quarters_left"}. Cheap (one pass over the ledger), so the Desk checks it even while closed.
static func money_facts(t: Object) -> Dictionary:
	var closed: int = FinanceScript.quarter_of(t.tick) - 1
	var last_net := 0
	var left := CAP_QUARTERS
	if closed >= 0:
		last_net = RecordsScript.operating_result(t.ledger, closed)
		if last_net < 0:
			left = maxi(int(t.ledger.balance), 0) / -last_net
	return {"last_net": last_net, "quarters_left": mini(left, CAP_QUARTERS)}


## The complaint reason with the most rooms: {"reason": Complaints reason id, "count": n}, or count 0 when there are none.
static func top_complaint(f: Dictionary) -> Dictionary:
	var best := {"reason": ComplaintsScript.NONE, "count": 0}
	for pair: Array in [[ComplaintsScript.NO_FOOD, "c_food"], [ComplaintsScript.DISTANCE, "c_distance"], [ComplaintsScript.NOISE, "c_noise"], [ComplaintsScript.RENT, "c_rent"], [ComplaintsScript.UNREACHED, "c_unreached"], [ComplaintsScript.NO_GROCERY, "c_grocery"]]:
		var n: int = int(f.get(pair[1], 0))
		if n > int(best["count"]):
			best = {"reason": pair[0], "count": n}
	return best


static func _count(lists: Dictionary, kinds: Array) -> int:
	var n := 0
	for kind: String in kinds:
		if lists.has(kind):
			n += (lists[kind] as Array).size()
	return n


## One slice of the complaint count: the rooms ids[at] to ids[end - 1], by reason, with the first room (lowest id) of each. The
## "too far" count is the rooms whose people's average stress is at the complaint line (the sums come from the ST_STRESS stage,
## one pass over the people: Complaints would walk them once per room).
static func _complaint_slice(t: Object, f: Dictionary, job: Dictionary, ids: Array[int], at: int, end: int) -> void:
	var rooms: RoomsScript = t.rooms
	var by_home: Dictionary = job["by_home"]
	var by_work: Dictionary = job["by_work"]
	while at < end:
		var id := ids[at]
		at += 1
		if not rooms.has_room(id):
			continue
		var kind: String = rooms.kind_of(id)
		if not GradesScript.is_graded(kind):
			continue
		for r: Array in COMPLAINT_REASONS:
			if t.complaints.has_reason(id, r[0]):
				f[r[1]] = int(f[r[1]]) + 1
				if int(f[r[2]]) == NO_ROOM:
					f[r[2]] = id
		var sums: Dictionary = by_work if GradesScript.WORK_KINDS.has(kind) else by_home
		if sums.has(id):
			var pair: Array = sums[id]
			if pair[0] / pair[1] >= ComplaintsScript.DISTANCE_FROM:
				f["c_distance"] = int(f["c_distance"]) + 1
				if int(f["w_distance"]) == NO_ROOM:
					f["w_distance"] = id


static func _add_stress(sums: Dictionary, room: int, stress: int) -> void:
	if room <= 0:
		return
	if sums.has(room):
		var pair: Array = sums[room]
		pair[0] += stress
		pair[1] += 1
	else:
		sums[room] = [stress, 1]


## True when a rule fires for these facts, and the weight it scores.
static func score(rule: Dictionary, f: Dictionary) -> int:
	if not f.has(str(rule["fact"])):
		return 0  # a fact the caller did not give never fires its rule
	var value: int = int(f.get(str(rule["fact"]), 0))
	if value < int(rule.get("min", 1)) or value > int(rule.get("max", NO_LIMIT)):
		return 0
	return int(rule["weight"]) + mini(value * int(rule.get("per", 0)), int(rule.get("cap", 0)))


static func _fill(text: String, f: Dictionary, rule: Dictionary) -> String:
	var star := int(f.get("star", 0))
	var goal := "star %d" % star if StarRulesScript.REQUIREMENTS.has(star) else "the top rank"
	return text.replace("{n}", str(int(f.get(str(rule["fact"]), 0)))).replace("{star}", str(star)).replace("{goal}", goal)


## The ranked rows for these facts, best first, at most limit of them. Ties keep the order of RULES.
static func rank(f: Dictionary, limit: int = DEFAULT_LIMIT) -> Array[Dictionary]:
	var scored: Array[Dictionary] = []
	for n in RULES.size():
		var rule: Dictionary = RULES[n]
		var weight := score(rule, f)
		if weight <= 0:
			continue
		var target: Dictionary = {}
		if rule.has("kind"):
			target["kind"] = rule["kind"]
		if rule.has("room") and int(f.get(str(rule["room"]), NO_ROOM)) != NO_ROOM:
			target["room"] = int(f[str(rule["room"])])
		scored.append({"id": rule["id"], "text": _fill(str(rule["text"]), f, rule), "reason": _fill(str(rule["reason"]), f, rule), "weight": weight, "target": target, "_order": n})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["weight"]) > int(b["weight"]) or (int(a["weight"]) == int(b["weight"]) and int(a["_order"]) < int(b["_order"])))
	var out: Array[Dictionary] = []
	for row: Dictionary in scored:
		if out.size() >= limit:
			break
		row.erase("_order")
		out.append(row)
	return out


## Facts then rank in one call.
static func advise(t: Object, limit: int = DEFAULT_LIMIT) -> Array[Dictionary]:
	return rank(facts(t), limit)


## Whether an approach suits these facts: {"verdict": "suits" | "maybe" | "later", "note": String}.
static func approach_fit(approach: Dictionary, f: Dictionary) -> Dictionary:
	for fit: Dictionary in approach["fits"]:
		var value: int = int(f.get(str(fit["fact"]), 0))
		if value >= int(fit.get("min", -NO_LIMIT)) and value <= int(fit.get("max", NO_LIMIT)):
			return {"verdict": fit["verdict"], "note": fit["note"]}
	return {"verdict": "maybe", "note": ""}


## True when funds will run out within a quarter, for the unasked pop-up.
static func funds_urgent(f: Dictionary) -> bool:
	return int(f.get("quarters_left", CAP_QUARTERS)) <= 0
