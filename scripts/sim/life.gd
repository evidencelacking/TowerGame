class_name LifeEvents
extends RefCounted
## Life events (12.3): rare seeded daily happenings between people, run at the rest-period
## evaluation after moods (Tower.evaluate_tenants). Each step draws from the tower's seeded RNG
## once per eligible candidate, in id order, so a run is the same everywhere.
##   COUPLE      two uncoupled adults who work in the same office or live in the same condo pair up
##   MOVE_IN     a couple living in two condos moves into one that has room (the bigger home if both do); the other is freed
##               (vacant again, the sale price refunded as when an owner leaves; it can be sold again)
##   CHILD       a couple sharing a condo with a free place gains a child (young, title Child); likelier in a family condo (#321)
##   PROMOTION   an adult office worker gets a senior title and a mood lift
##   RETIREMENT  an office worker aged 65 or more (Ageing.RETIRE_AGE) leaves the office, with a daily chance; the office hires a
##               replacement (a grown child first, else an arrival aged 18 to 64), so it never drains. A retiree who stays on
##               as a resident keeps their id and their life record (#713)
##   GROWING UP  a child comes of age at 18 (4.5 game years after birth at LIFE_YEARS_PER_YEAR 4). They stay in the family
##               home if it has a place, else take a place in another sold condo, else move away; each is logged. If their home
##               is reachable and an office has an open slot they are hired into it too (never over the office's staff)
##   MOVED_AWAY  from 85 (Ageing.MOVE_AWAY_AGE) a resident who does not work has a small daily chance to move away to family.
##               There is no death
##   LEFT_TOWN   someone whose mood has stayed low leaves town
## When the last resident of a sold condo leaves town or retires, the condo is vacated and the sale price
## refunded (the reference's owner-leaves rule), so vacate and resell nets zero.
## Ages come from People (a birth day column, see Ageing), never from a hash, so a person ages, comes of age and retires.
## Saved: couples (pairs of ids), children, promoted ids, and a ring log of the last LOG_MAX
## stories as tick, kind, a, b, room (people ids, -1 for none), and the life records below.
##
## LIFE RECORD (#713, for the view's Life tab): a sparse per-person history of milestones, each three small ints (type REC_*,
## sim day, other person's id or -1), at most RECORD_MAX (8) per person. When a person's list is full the oldest entry after
## the first (their arrival or birth) is dropped, so the origin is always kept. When someone leaves for good their record
## moves to a ring of the last DEPARTED_MAX (500) departures, so the view can still show family who moved away.
## Read it with record_count/record_entry/record_of/has_left, and age_of/stage_of/age_band_of for who they are today. Percentages are per day per
## candidate and are instance fields (set from the RATE constants below, the one place to tune them)
## so tests can force them. All unverified and tunable.

const NamesScript := preload("res://scripts/sim/names.gd")
const SimRngScript := preload("res://scripts/sim/sim_rng.gd")
const ApartmentsScript := preload("res://scripts/sim/apartments.gd")
const APARTMENT_CHILD_EXTRA := 1  ## A couple in an apartment may have this many children beyond its 2 places (#379, owner 2026-12-17; ours).
const PeopleScript := preload("res://scripts/sim/people.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const HousingScript := preload("res://scripts/sim/housing.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const COUPLE := 0
const MOVE_IN := 1
const CHILD := 2
const PROMOTION := 3
const RETIREMENT := 4
const LEFT_TOWN := 5
const GREW_STAY := 6  ## A child came of age and stayed in the family home.
const GREW_MOVE := 7  ## ... and took a place in another sold condo.
const GREW_OUT := 8  ## ... and moved away, no place to be had.
const JOINED_OFFICE := 9  ## A grown child took an open slot in a tower office.
const MOVED_AWAY := 10  ## An old resident moved away to family.
const KIND_COUNT := 11
const KIND_NAMES: Array[String] = ["became a couple", "moved in together", "had a child", "was promoted", "retired", "left town", "grew up and stayed at home", "grew up and took a condo of their own", "grew up and moved away", "took a job in the tower", "moved away to family"]

## Life record entry types (the first of an entry's three ints).
const REC_ARRIVED := 0  ## Came to the tower (a tenant, or a worker taking a seat).
const REC_BORN := 1  ## Born in the tower; other is a parent.
const REC_MOVED_HOME := 2  ## Moved into another home; other is the partner they moved in with, or -1.
const REC_COUPLED := 3  ## Became a couple; other is the partner.
const REC_CHILD_BORN := 4  ## A child was born; other is the child.
const REC_PROMOTED := 5
const REC_CAME_OF_AGE := 6  ## Turned 18.
const REC_JOB := 7  ## Took a job in a tower office.
const REC_RETIRED := 8
const REC_MOVED_AWAY := 9  ## Left the tower for good (left town, grew up and left, old age, or the home went); other is -1.
const REC_COUNT := 10
const REC_INTS := 3  ## Ints per entry: type, day, other.
const RECORD_MAX := 8  ## Entries kept per person.
const DEPARTED_MAX := 500  ## Departed people whose record is kept.

const LOG_MAX := 50
const STORY_INTS := 5
const PROMOTION_MOOD := 10
const LEAVE_LOW_DAYS := 2  ## Days of low mood before someone may leave town.

## Rates: every tunable chance in one place.
const COUPLE_PERCENT := 3  ## Per day, per room with two uncoupled adults.
const MOVE_IN_PERCENT := 20  ## Per day, per couple living apart.
const CHILD_PERCENT := 3  ## Per day, per couple sharing a condo with a free place.
const FAMILY_CHILD_BONUS := 3  ## Family condos (#321, own design): added to CHILD_PERCENT for a couple in a joined home, which has room to grow.
const PROMOTION_PERCENT := 1  ## Per day, per adult office worker.
const RETIRE_PER_100000 := 205  ## Per day, per office worker aged 65 or more (#713). Tuned so the first 20-day year retires as many as the old flat 36 a day on every senior worker did (36/100,000 a day is about 1 in 2,800 a week, not 1 in 400): the first workers turn 65 only after a few days, so each eligible worker needs a higher chance.
const MOVE_AWAY_PER_100000 := 1500  ## Per day, per resident (no work room) aged 85 or more: about 1 in 67 a day (data, owner design 2026-12-18).
const LEAVE_PERCENT := 20  ## Per day, per person who has been low long enough.
const RETIRE_STAY_PERCENT := 50  ## Chance a retiree stays on as a resident when a condo has a place.

var couple_percent: int = COUPLE_PERCENT
var move_in_percent: int = MOVE_IN_PERCENT
var child_percent: int = CHILD_PERCENT
var promotion_percent: int = PROMOTION_PERCENT
var retire_per_100000: int = RETIRE_PER_100000
var leave_percent: int = LEAVE_PERCENT
var retire_stay_percent: int = RETIRE_STAY_PERCENT
var move_away_per_100000: int = MOVE_AWAY_PER_100000

var _couples: Array[int] = []  ## Flat pairs of person ids, lower id first.
var _kids: Array[int] = []
var _promoted: Array[int] = []
var _log: Array[int] = []  ## Flat STORY_INTS per story, oldest first.
var _rec: Dictionary = {}  ## Person id -> flat REC_INTS per entry, oldest first, for people in the tower.
var _departed: Array[int] = []  ## Blocks of [id, entry count, entries...], oldest departure first, at most DEPARTED_MAX of them.
var _departed_count: int = 0


# --- Reading (for the view and tests) ---------------------------------------------------------


func partner_of(id: int) -> int:
	for n in _couples.size() / 2:
		if _couples[2 * n] == id:
			return _couples[2 * n + 1]
		if _couples[2 * n + 1] == id:
			return _couples[2 * n]
	return -1


func couple_count() -> int:
	return _couples.size() / 2


func is_child(id: int) -> bool:
	return _kids.has(id)


## The children's ids in the order they were born (a copy).
func child_ids() -> Array[int]:
	return _kids.duplicate()


func is_promoted(id: int) -> bool:
	return _promoted.has(id)


func story_count() -> int:
	return _log.size() / STORY_INTS


## Story n (0 is the oldest kept) as [tick, kind, a, b, room].
func story(n: int) -> Array[int]:
	var found: Array[int] = []
	for k in STORY_INTS:
		found.append(_log[n * STORY_INTS + k])
	return found


## The person's age in life years today, or -1 if they are not in the tower (see Ageing). For the view (#713).
func age_of(t: Object, id: int) -> int:
	var i: int = t.people.index_of(id)
	return t.people.age_of(i) if i != -1 else -1


## The life stage (Ageing.STAGE_*): child, young adult, adult, senior (55 to 64) or elder (65 and over); -1 if not in the tower.
func stage_of(t: Object, id: int) -> int:
	var age := age_of(t, id)
	return AgeingScript.stage_of(age) if age >= 0 else -1


## A person's age band from their age: children are always young. A person who is not in the tower reads as adult.
func age_band_of(t: Object, id: int) -> int:
	var age := age_of(t, id)
	return AgeingScript.band_of(age) if age >= 0 else NamesScript.BAND_ADULT


## A person's title: "Child" for children, a senior title for the promoted, else the usual one for their age band.
func title_for(t: Object, id: int, kind: String) -> String:
	var seed_value: int = t.names.name_seed
	if is_child(id):
		return "Child"
	if is_promoted(id) and kind == "office":
		return NamesScript.title_for(seed_value, id, kind, NamesScript.BAND_SENIOR)
	return NamesScript.title_for(seed_value, id, kind, age_band_of(t, id))


# --- The life record (#713) ---------------------------------------------------------------------


## How many milestones are kept for this person (in the tower or among the last DEPARTED_MAX departures), 0 if none.
func record_count(id: int) -> int:
	return record_of(id).size() / REC_INTS


## Milestone n (0 is the oldest kept) as [type (REC_*), sim day, other person's id or -1]. Empty if there is none.
func record_entry(id: int, n: int) -> Array[int]:
	var flat := record_of(id)
	var entry: Array[int] = []
	if n < 0 or (n + 1) * REC_INTS > flat.size():
		return entry
	for k in REC_INTS:
		entry.append(flat[n * REC_INTS + k])
	return entry


## The whole record as flat ints, REC_INTS per entry, oldest first (a copy): of someone in the tower, or of a person among the
## last DEPARTED_MAX departures. Empty for anyone else.
func record_of(id: int) -> Array[int]:
	var found: Array[int] = []
	if _rec.has(id):
		found.assign(_rec[id])
		return found
	var at := _departed_at(id)
	if at >= 0:
		var n: int = _departed[at + 1]
		found.assign(_departed.slice(at + 2, at + 2 + n * REC_INTS))
	return found


## True when the person left for good and is still among the last DEPARTED_MAX departures (the view reads "moved away").
func has_left(id: int) -> bool:
	return _departed_at(id) >= 0


func departed_count() -> int:
	return _departed_count


## Index into _departed of the block for id, or -1. Scans from the newest.
func _departed_at(id: int) -> int:
	var at := 0
	var found := -1
	while at < _departed.size():
		if _departed[at] == id:
			found = at
		at += 2 + _departed[at + 1] * REC_INTS
	return found


## Adds a milestone for a person in the tower, dated today. At RECORD_MAX the oldest entry after the first is dropped.
func note_record(id: int, type: int, other: int, day: int) -> void:
	if not _rec.has(id):
		return
	var entries: Array[int] = _rec[id]
	if entries.size() >= RECORD_MAX * REC_INTS:
		for k in REC_INTS:
			entries.remove_at(REC_INTS)  # the entry after the first: the origin stays
	entries.append_array([type, day, other] as Array[int])


## People calls this when it adds someone: their record opens with the arrival.
func on_arrived(id: int, day: int) -> void:
	_rec[id] = [REC_ARRIVED, day, -1] as Array[int]


## People calls this when someone is removed for good: their record gets a moved-away entry and moves to the departures ring.
func on_gone(id: int, day: int) -> void:
	if not _rec.has(id):
		return
	var entries: Array[int] = _rec[id]
	if entries[entries.size() - REC_INTS] != REC_MOVED_AWAY:
		note_record(id, REC_MOVED_AWAY, -1, day)
	_departed.append(id)
	_departed.append(entries.size() / REC_INTS)
	_departed.append_array(entries)
	_departed_count += 1
	_rec.erase(id)
	if _departed_count > DEPARTED_MAX:
		var drop: int = 2 + _departed[1] * REC_INTS
		_departed = _departed.slice(drop)
		_departed_count -= 1


## Story n as a sentence for the view, from the people's names.
func describe(n: int, names: Object) -> String:
	var entry := story(n)
	var who: String = names.name_of(entry[2])
	if entry[3] >= 0 and (entry[1] == COUPLE or entry[1] == MOVE_IN):
		who += " and " + names.name_of(entry[3])
	return "%s %s" % [who, KIND_NAMES[entry[1]]]


# --- The day -----------------------------------------------------------------------------------

## Runs every step once. t is the Tower (rooms, people, grid, ledger, messages, rng, names, tick).
func daily(t: Object) -> void:
	_prune(t.people)
	couple_up(t)
	move_in(t)
	have_children(t)
	promote(t)
	var slots := retire(t, false)  # the offices' open seats: a grown child may take one before an arrival does
	grow_up(t, slots)
	_hire(t, slots)
	move_away(t)
	leave_town(t)


func _record(tick: int, kind: int, a: int, b: int, room: int) -> void:
	_log.append_array([tick, kind, a, b, room] as Array[int])
	while _log.size() > LOG_MAX * STORY_INTS:
		for k in STORY_INTS:
			_log.remove_at(0)


## Forgets couples, children and promotions of people who are gone.
func _prune(people: PeopleScript) -> void:
	var couples: Array[int] = []
	for n in _couples.size() / 2:
		if people.index_of(_couples[2 * n]) != -1 and people.index_of(_couples[2 * n + 1]) != -1:
			couples.append(_couples[2 * n])
			couples.append(_couples[2 * n + 1])
	_couples = couples
	var kids: Array[int] = []
	for id in _kids:
		if people.index_of(id) != -1:
			kids.append(id)
	_kids = kids
	var promoted: Array[int] = []
	for id in _promoted:
		if people.index_of(id) != -1:
			promoted.append(id)
	_promoted = promoted


func _residents(people: PeopleScript, room: int) -> int:
	var n := 0
	for i in people.count():
		if people.home_of(i) == room and people.work_of(i) == PeopleScript.NONE:  # not a worker housed here (#83)
			n += 1
	return n


func _has_place(t: Object, room: int) -> bool:
	return _family_home(t, room) and t.people.homes_in(room) < t.rooms.people_in(room)


## Extra places for children only: an apartment's two places go to adults, so a couple there may still have one child.
func _child_extra(t: Object, room: int) -> int:
	return APARTMENT_CHILD_EXTRA if t.rooms.kind_of(room) == ApartmentsScript.KIND else 0


## True for a home a family can live in: a sold condo of any size, or a rented apartment (#379, owner 2026-12-17).
## Not charred. Assisted living is seniors only and stays out.
func _family_home(t: Object, room: int) -> bool:
	var kind: String = t.rooms.kind_of(room)
	if t.rooms.is_charred(room):
		return false
	return (CatalogueScript.is_condo(kind) and t.rooms.is_sold(room)) or kind == ApartmentsScript.KIND


## Makes two people a couple (lower id first). Public so tests can set one up.
func pair_up(a: int, b: int) -> void:
	_couples.append(mini(a, b))
	_couples.append(maxi(a, b))


## The ids in a list as a set, for a loop that asks about every person (#416).
static func _set_of(ids: Array[int]) -> Dictionary:
	var found := {}
	for id in ids:
		found[id] = true
	return found


func couple_up(t: Object) -> void:
	var by_room := {}  # room -> ids of uncoupled adults, in id order
	var coupled := _set_of(_couples)
	var today: int = t.people.today
	var rows: PackedInt64Array = t.people.eval_rows()  # one packed pass, and the kind test once per room (#452)
	var eligible := {}  # room -> true when its people may couple
	var b := 0
	var n := rows.size()
	while b < n:
		var work := rows[b + 2]
		var room: int = work if work != PeopleScript.NONE else rows[b + 1]
		if not eligible.has(room):
			var kind: String = t.rooms.kind_of(room) if room != PeopleScript.NONE else ""
			eligible[room] = kind == "office" or CatalogueScript.is_condo(kind) or kind == ApartmentsScript.KIND
		var id := rows[b]
		if eligible[room] and not coupled.has(id) and _band_at(rows[b + 7], today) == NamesScript.BAND_ADULT:
			if not by_room.has(room):
				by_room[room] = [] as Array[int]
			by_room[room].append(id)
		b += PeopleScript.EVAL_ROW
	var rooms: Array = by_room.keys()
	rooms.sort()
	for room: int in rooms:
		var ids: Array[int] = by_room[room]
		if ids.size() >= 2 and t.rng.next_below(100) < couple_percent:
			pair_up(ids[0], ids[1])
			_record(t.tick, COUPLE, ids[0], ids[1], room)
			note_record(ids[0], REC_COUPLED, ids[1], today)
			note_record(ids[1], REC_COUPLED, ids[0], today)


func move_in(t: Object) -> void:
	for n in _couples.size() / 2:
		var a: int = _couples[2 * n]
		var b: int = _couples[2 * n + 1]
		var ia: int = t.people.index_of(a)
		var ib: int = t.people.index_of(b)
		if ia == -1 or ib == -1:
			continue
		var ha: int = t.people.home_of(ia)
		var hb: int = t.people.home_of(ib)
		if ha == PeopleScript.NONE or hb == PeopleScript.NONE or ha == hb:
			continue
		if t.rng.next_below(100) >= move_in_percent:
			continue
		if _has_place(t, hb) and _has_place(t, ha) and t.rooms.people_in(hb) > t.rooms.people_in(ha):
			t.people.set_home(ia, hb)  # a couple settles in the bigger home: a family condo over a standard one (#321)
			_freed(t, ha, hb, a, b, a)
		elif _has_place(t, ha):
			t.people.set_home(ib, ha)
			_freed(t, hb, ha, a, b, b)
		elif _has_place(t, hb):
			t.people.set_home(ia, hb)
			_freed(t, ha, hb, a, b, a)


## Logs a move-in and, if the condo they left has nobody now, vacates it and refunds the sale price.
func _freed(t: Object, old: int, target: int, a: int, b: int, mover: int) -> void:
	_record(t.tick, MOVE_IN, a, b, target)
	note_record(mover, REC_MOVED_HOME, b if mover == a else a, t.people.today)
	_vacate_if_empty(t, old)


## A sold condo with no residents left is vacated and its sale price refunded, as when an owner
## leaves (Evaluation), so it can be sold again and vacate-then-resell nets zero.
func _vacate_if_empty(t: Object, room: int) -> void:
	if room == PeopleScript.NONE or not CatalogueScript.is_condo(t.rooms.kind_of(room)) or not t.rooms.is_sold(room) or _residents(t.people, room) > 0:
		return
	var run: Array[int] = t.grid.run_of(room)
	var kind: String = t.rooms.kind_of(room)
	var price: int = CatalogueScript.cost(kind)
	t.rooms.set_sold(room, false)
	t.ledger.payout(t.tick, price, room)
	t.messages.add(t.tick, MessagesScript.TENANT_LEFT, CatalogueScript.IDS.find(kind), run[0] if not run.is_empty() else 0)
	t.messages.add(t.tick, MessagesScript.CONDO_REFUND, price)


func have_children(t: Object) -> void:
	var homes: Dictionary = t.people.home_counts()  # residents per room, kept up as kids are born (#452)
	for n in _couples.size() / 2:
		var a: int = _couples[2 * n]
		var ia: int = t.people.index_of(a)
		var ib: int = t.people.index_of(_couples[2 * n + 1])
		if ia == -1 or ib == -1:
			continue
		var home: int = t.people.home_of(ia)
		if home == PeopleScript.NONE or home != t.people.home_of(ib) or not (_family_home(t, home) and int(homes.get(home, 0)) < t.rooms.people_in(home) + _child_extra(t, home)):
			continue
		var chance := child_percent + (FAMILY_CHILD_BONUS if CatalogueScript.condo_units(t.rooms.kind_of(home)) >= 2 else 0)
		if t.rng.next_below(100) < chance:
			var kid: int = t.people.add_person(home, PeopleScript.NONE, t.rng, 0)
			homes[home] = int(homes.get(home, 0)) + 1
			_kids.append(kid)
			_record(t.tick, CHILD, a, kid, home)
			_rec[kid] = [REC_BORN, t.people.today, a] as Array[int]  # born here, not arrived
			note_record(a, REC_CHILD_BORN, kid, t.people.today)
			note_record(t.people.id_at(ib), REC_CHILD_BORN, kid, t.people.today)


func promote(t: Object) -> void:
	var chosen: Array[int] = []
	var promoted := _set_of(_promoted)
	var today: int = t.people.today
	var rng: SimRngScript = t.rng
	var rows: PackedInt64Array = t.people.eval_rows()
	var offices := {}  # room -> true for an office
	var b := 0
	var n := rows.size()
	while b < n:
		var work := rows[b + 2]
		if work != PeopleScript.NONE:
			if not offices.has(work):
				offices[work] = t.rooms.kind_of(work) == "office"
			var id := rows[b]
			if offices[work] and _band_at(rows[b + 7], today) == NamesScript.BAND_ADULT and not promoted.has(id):
				if rng.next_below(100) < promotion_percent:
					chosen.append(id)
		b += PeopleScript.EVAL_ROW
	for id in chosen:
		var i: int = t.people.index_of(id)
		_promoted.append(id)
		t.people.set_mood(i, t.people.mood_of(i) + PROMOTION_MOOD)
		_record(t.tick, PROMOTION, id, -1, t.people.work_of(i))
		note_record(id, REC_PROMOTED, -1, today)


## Retires every office worker aged 65 or more with the daily chance. Returns the offices that now have an open seat (one entry
## per seat) and, when hire is true, fills them with arrivals aged 18 to 64 at once. daily passes false: a grown child may take
## a seat first (grow_up), and _hire fills the rest.
## A retiree who stays on keeps their id: they leave the office and take a place at home (their own condo, else any condo or
## assisted-living room with a place). One who does not stay, or finds no place, leaves the tower.
func retire(t: Object, hire: bool = true) -> Array[int]:
	var chosen: Array[int] = []
	var today: int = t.people.today
	var rng: SimRngScript = t.rng
	var rows: PackedInt64Array = t.people.eval_rows()
	var offices := {}
	var b := 0
	var n := rows.size()
	while b < n:
		var work := rows[b + 2]
		if work != PeopleScript.NONE:
			if not offices.has(work):
				offices[work] = t.rooms.kind_of(work) == "office"
			var age := AgeingScript.age_on(rows[b + 7], today) if offices[work] else 0
			if age >= AgeingScript.RETIRE_BY_AGE:
				chosen.append(rows[b])  # the age everyone retires by: no chance involved
			elif age >= AgeingScript.RETIRE_AGE and rng.next_below(100000) < retire_per_100000:
				chosen.append(rows[b])
		b += PeopleScript.EVAL_ROW
	var slots: Array[int] = []
	for id in chosen:
		var i: int = t.people.index_of(id)
		var office: int = t.people.work_of(i)
		var home: int = t.people.home_of(i)
		var stays := -1
		if t.rng.next_below(100) < retire_stay_percent:
			stays = _retiree_home(t, i)
		note_record(id, REC_RETIRED, -1, today)
		slots.append(office)
		if stays >= 0:
			t.people.set_work(i, PeopleScript.NONE)
			if stays != home:
				t.people.set_home(i, stays)
				_vacate_if_empty(t, home)
		else:
			t.people.remove_person(i)
			_vacate_if_empty(t, home)
		_record(t.tick, RETIREMENT, id, id if stays >= 0 else -1, office)
	if hire:
		_hire(t, slots)
	return slots


## The room a retiree who stays lives in: their own home if they have one, else the first condo (or assisted-living room) with
## a place, else -1.
func _retiree_home(t: Object, i: int) -> int:
	var home: int = t.people.home_of(i)
	if home != PeopleScript.NONE and t.rooms.has_room(home):
		return home
	var ids: Array[int] = t.rooms.room_ids()
	for room in ids:
		if _has_place(t, room):
			return room
	for room in ids:  # no condo has a place: a retiree may take a room in assisted living (#378)
		if ApartmentsScript.has_place(t, room):
			return room
	return -1


## The office hires an arrival (aged 18 to 64) for each open seat in slots.
func _hire(t: Object, slots: Array[int]) -> void:
	for office in slots:
		t.people.add_person(PeopleScript.NONE, office, t.rng)


## Children who have reached 18 come of age (a seeded day-order pass, no RNG): they stay in the family home when it has a
## place for them, else take a place in another sold condo (the cap on a condo's residents is its places, and a condo is
## only ever sold once, so nothing is sold or refunded here), else move away. All three are logged. A grown child who is
## still in the tower and whose home is reachable (Housing: three stars up and routed) is hired into an office with an open
## seat, never past its staff. slots (open seats retire left) loses the seat taken.
func grow_up(t: Object, slots: Array[int]) -> void:
	var people: PeopleScript = t.people
	var grown: Array[int] = []
	for id in _kids:
		var i: int = people.index_of(id)
		if i != -1 and people.age_of(i) >= AgeingScript.COME_OF_AGE:
			grown.append(id)
	if grown.is_empty():
		return
	var homes: Dictionary = people.home_counts()
	var workers: Dictionary = people.worker_counts()
	for id in grown:
		_kids.erase(id)
		var i: int = people.index_of(id)
		var home: int = people.home_of(i)
		note_record(id, REC_CAME_OF_AGE, -1, people.today)
		var fits: bool = home != PeopleScript.NONE and t.rooms.has_room(home) and int(homes.get(home, 0)) <= t.rooms.people_in(home)
		if fits:
			_record(t.tick, GREW_STAY, id, -1, home)
		else:
			var target := _free_condo(t, homes)
			if target == PeopleScript.NONE:
				homes[home] = int(homes.get(home, 0)) - 1
				people.remove_person(i)  # the departures ring keeps their record
				_record(t.tick, GREW_OUT, id, -1, home)
				continue
			homes[home] = int(homes.get(home, 0)) - 1
			homes[target] = int(homes.get(target, 0)) + 1
			people.set_home(i, target)
			home = target
			note_record(id, REC_MOVED_HOME, -1, people.today)
			_record(t.tick, GREW_MOVE, id, -1, target)
		var office := _open_office(t, home, workers)
		if office != PeopleScript.NONE:
			people.set_work(i, office)
			workers[office] = int(workers.get(office, 0)) + 1
			var at := slots.find(office)
			if at >= 0:
				slots.remove_at(at)
			note_record(id, REC_JOB, -1, people.today)
			_record(t.tick, JOINED_OFFICE, id, -1, office)


## The first sold condo (room id order) with a free place, given each room's residents, or NONE.
func _free_condo(t: Object, homes: Dictionary) -> int:
	for room in t.rooms.room_ids():
		if CatalogueScript.is_condo(t.rooms.kind_of(room)) and t.rooms.is_sold(room) and not t.rooms.is_charred(room) and int(homes.get(room, 0)) < t.rooms.people_in(room):
			return room
	return PeopleScript.NONE


## The first reachable office (room id order) with an open seat, or NONE when the home cannot house a worker.
func _open_office(t: Object, home: int, workers: Dictionary) -> int:
	if not HousingScript.can_house(t, home):
		return PeopleScript.NONE
	var entry_x: int = t.floors.lobby_span()[0]
	for room in t.rooms.room_ids():
		if t.rooms.kind_of(room) == "office" and int(workers.get(room, 0)) < t.rooms.people_in(room) and t.tenancy.routed(t.floors, t.rooms, t.grid, room, entry_x):
			return room
	return PeopleScript.NONE


## Residents with no work room aged 85 or more may move away to family, with a small daily chance. There is no death.
func move_away(t: Object) -> void:
	var chosen: Array[int] = []
	var today: int = t.people.today
	var rng: SimRngScript = t.rng
	var rows: PackedInt64Array = t.people.eval_rows()
	var b := 0
	var n := rows.size()
	while b < n:
		if rows[b + 2] == PeopleScript.NONE and rows[b + 1] != PeopleScript.NONE and AgeingScript.age_on(rows[b + 7], today) >= AgeingScript.MOVE_AWAY_AGE:
			if rng.next_below(100000) < move_away_per_100000:
				chosen.append(rows[b])
		b += PeopleScript.EVAL_ROW
	for id in chosen:
		var i: int = t.people.index_of(id)
		var home: int = t.people.home_of(i)
		t.people.remove_person(i)
		_vacate_if_empty(t, home)
		_record(t.tick, MOVED_AWAY, id, -1, home)
	_prune(t.people)


## The age band of someone born on `birth`, today.
func _band_at(birth: int, today: int) -> int:
	return AgeingScript.band_of(AgeingScript.age_on(birth, today))


func leave_town(t: Object) -> void:
	var chosen: Array[int] = []
	for i in t.people.count():
		if t.people.mood_of(i) < MoodScript.LOW_BELOW and t.people.low_days_of(i) >= LEAVE_LOW_DAYS and t.rng.next_below(100) < leave_percent:
			chosen.append(t.people.id_at(i))
	for id in chosen:
		var i: int = t.people.index_of(id)
		var room := MoodScript.room_of(t.people, i)
		var partner := partner_of(id)
		var home: int = t.people.home_of(i)
		t.people.remove_person(i)
		_vacate_if_empty(t, home)
		_record(t.tick, LEFT_TOWN, id, partner, room)
	_prune(t.people)


# --- Saving ------------------------------------------------------------------------------------

func state_ints() -> Array[int]:
	var ints: Array[int] = [_couples.size() / 2]
	ints.append_array(_couples)
	ints.append(_kids.size())
	ints.append_array(_kids)
	ints.append(_promoted.size())
	ints.append_array(_promoted)
	ints.append(_log.size() / STORY_INTS)
	ints.append_array(_log)
	var ids: Array = _rec.keys()
	ids.sort()
	ints.append(ids.size())
	for id: int in ids:
		var entries: Array[int] = _rec[id]
		ints.append(id)
		ints.append(entries.size() / REC_INTS)
		ints.append_array(entries)
	ints.append(_departed_count)
	ints.append_array(_departed)
	return ints


## True when blocks of [id, n, entries...] hold `count` well-formed records from `at`; returns the index after them, or -1.
static func _records_end(ints: Array, at: int, count: int) -> int:
	for _k in count:
		if at + 2 > ints.size() or ints[at] < 0 or ints[at + 1] < 1 or ints[at + 1] > RECORD_MAX:
			return -1
		var n: int = ints[at + 1]
		if at + 2 + n * REC_INTS > ints.size():
			return -1
		for e in n:
			var type: int = ints[at + 2 + e * REC_INTS]
			if type < 0 or type >= REC_COUNT:
				return -1
		at += 2 + n * REC_INTS
	return at


static func valid_ints(ints: Array) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	var at := 0
	for width in [2, 1, 1]:
		if at >= ints.size() or ints[at] < 0 or ints[at] > 1000000:
			return false
		at += 1 + width * ints[at]
	if at >= ints.size() or ints[at] < 0 or ints[at] > LOG_MAX:
		return false
	var stories: int = ints[at]
	if at + 1 + STORY_INTS * stories > ints.size():
		return false
	for n in stories:
		var kind: int = ints[at + 2 + n * STORY_INTS]
		if kind < 0 or kind >= KIND_COUNT:
			return false
	at += 1 + STORY_INTS * stories
	if at >= ints.size() or ints[at] < 0 or ints[at] > 1000000:
		return false
	var living: int = ints[at]
	at = _records_end(ints, at + 1, living)
	if at < 0 or at >= ints.size() or ints[at] < 0 or ints[at] > DEPARTED_MAX:
		return false
	var left: int = ints[at]
	at = _records_end(ints, at + 1, left)
	return at == ints.size()


func load_ints(ints: Array) -> void:
	var at := 0
	_couples = []
	_kids = []
	_promoted = []
	_log = []
	_rec = {}
	_departed = []
	for n in ints[at] * 2:
		_couples.append(ints[at + 1 + n])
	at += 1 + 2 * ints[at]
	for n in ints[at]:
		_kids.append(ints[at + 1 + n])
	at += 1 + ints[at]
	for n in ints[at]:
		_promoted.append(ints[at + 1 + n])
	at += 1 + ints[at]
	for n in ints[at] * STORY_INTS:
		_log.append(ints[at + 1 + n])
	at += 1 + ints[at] * STORY_INTS
	var living: int = ints[at]
	at += 1
	for _k in living:
		var id: int = ints[at]
		var count: int = ints[at + 1]
		var entries: Array[int] = []
		entries.assign(ints.slice(at + 2, at + 2 + count * REC_INTS))
		_rec[id] = entries
		at += 2 + count * REC_INTS
	_departed_count = ints[at]
	_departed.assign(ints.slice(at + 1))
