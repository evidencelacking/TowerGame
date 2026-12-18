class_name ScenarioTable
extends RefCounted
## The scenarios (#583) as data: one row each. A row is only numbers, ids and text, so a new scenario is a new row and
## nothing else. Deadlines are stored as quarter counts (a year is 4 quarters of 5 days). All numbers are our own first
## guesses, set by the gameplay review and tunable once tools/scenario_bot.gd has tried each one.
##
## Row fields (every one optional but name and start):
##   name, blurb     text for the menu and the banner
##   start           START_EMPTY (a bare ground, the usual start) or START_RESCUE (the prebuilt tower in RESCUE_FIXTURE)
##   funds           starting funds for an empty start (a fixture carries its own)
##   quarters        the deadline: quarters from the start; the goal is judged at that boundary at the latest
##   stars, floor, population   goal: at least this many stars, the top room on this floor or higher, this many people
##   funds_over      goal: the balance strictly above this (judged at quarter boundaries and the deadline only)
##   hotel_rooms     goal: at least this many built hotel rooms (hotel_single, hotel_twin, hotel_suite, one each); boundaries and the deadline only
##   banned          room kinds that cannot be built (an express lift is the kind "express_shaft")
##   max_count       {kind: most of that kind the tower may hold}, e.g. {"office": 5}
##   floor_cap       no room or shaft above this floor
##   fail_funds_below   the scenario is lost when a quarter ends with the balance below this

const DifficultyScript := preload("res://scripts/sim/difficulty.gd")

const HOTEL_KINDS: Array[String] = ["hotel_single", "hotel_twin", "hotel_suite"]  ## The kinds the hotel_rooms goal counts, one room each.

const NONE := 0
const HOTEL_BOOM := 1
const RESCUE := 2
const SKYLINE := 3

const START_EMPTY := "empty"
const START_RESCUE := "rescue"
const RESCUE_FIXTURE := "res://data/scenarios/rescue.txt"  ## Our own prebuilt tower (tools/make_rescue_fixture.gd), a Tower.save() as text.

const TABLE: Dictionary = {
	HOTEL_BOOM: {
		"name": "Hotel boom",
		"blurb": "Hotel boom. Reach 2 stars and build 60 hotel rooms within {time}. You may build at most 8 offices. Start with {funds}.",
		"start": START_EMPTY, "funds": 2000000, "quarters": 17, "stars": 2, "hotel_rooms": 60, "max_count": {"office": 8},
	},
	RESCUE: {
		"name": "Rescue",
		"blurb": "A struggling 2-star tower: overloaded lifts, offices leaving, the books in the red. Reach 3 stars, and do not sink below -$1,000,000.",
		"start": START_RESCUE, "quarters": 7, "stars": 3, "fail_funds_below": -1000000,
	},
	SKYLINE: {
		"name": "Skyline",
		"blurb": "Build a room on floor 60 with at least 500 people, and be in the black when time runs out.",
		"start": START_EMPTY, "funds": 2000000, "quarters": 16, "floor": 60, "population": 500, "funds_over": 0,
	},
}


static func is_valid(id: Variant) -> bool:
	return typeof(id) == TYPE_INT and (id == NONE or TABLE.has(id))


## The scenario ids a menu lists, in order.
static func ids() -> Array[int]:
	var out: Array[int] = []
	for id: int in TABLE:
		out.append(id)
	out.sort()
	return out


static func row(id: int) -> Dictionary:
	return TABLE.get(id, {})


static func field(id: int, key: String, fallback: Variant = 0) -> Variant:
	return row(id).get(key, fallback)


static func has_field(id: int, key: String) -> bool:
	return row(id).has(key)


static func title(id: int) -> String:
	return str(field(id, "name", ""))


## "3 stars, a room on floor 60" style goal line for the banner and the menu.
static func goal_text(id: int) -> String:
	var parts: Array[String] = []
	if has_field(id, "stars"):
		parts.append("%d stars" % int(field(id, "stars")))
	if has_field(id, "floor"):
		parts.append("a room on floor %d" % int(field(id, "floor")))
	if has_field(id, "population"):
		parts.append("%d people" % int(field(id, "population")))
	if has_field(id, "funds_over"):
		parts.append("funds above %s" % DifficultyScript.money(int(field(id, "funds_over"))))
	if has_field(id, "hotel_rooms"):
		parts.append("%d hotel rooms" % int(field(id, "hotel_rooms")))
	return ", ".join(parts)


## The row's deadline in quarters at a deadline percent (#690): scaled, rounded, at least 1.
static func quarters(id: int, pct: int = 100) -> int:
	return DifficultyScript.deadline_quarters(int(field(id, "quarters")), pct)


## The blurb with its {time} filled in by the scaled deadline and its {funds} by the scaled starting funds.
static func blurb(id: int, pct: int = 100, funds_pct: int = 100) -> String:
	var funds := DifficultyScript.scale_value(int(field(id, "funds", 0)), funds_pct)
	return str(field(id, "blurb", "")).replace("{time}", deadline_text(id, pct)).replace("{funds}", DifficultyScript.money(funds))


## The deadline in years where it is whole ("3 years"), else in quarters.
static func deadline_text(id: int, pct: int = 100) -> String:
	var count := quarters(id, pct)
	if count % 4 == 0:
		var years := count / 4
		return "%d year%s" % [years, "" if years == 1 else "s"]
	return "%d quarters" % count
