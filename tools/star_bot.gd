extends "res://tools/scenario_bot.gd"
## The star-climbing bot (#718): plays the "stars" strategy of tools/balance_play.gd (offices for people, then the suites,
## parking, security, medical, recycling and metro that stars 4 and 5 ask for) and answers the event cards like a player
## (tools/scenario_bot.gd), so the VIP visit can happen. It only measures: no sim number is changed.
## Run by tools/star_run.gd. Every loop is bounded by the years asked for.

const STAR_WING := 80  ## Lobby columns per wing: five wings fill the lot, and a tower holds only 24 shafts (a wing needs a local lift, a service lift and its upper tier's).
const WING_FUNDS_STAR := 1500000  ## Spare funds before a wing is built (it is wider, and its lobby, lifts and cars cost more).
const TIER_TOP := 59  ## The upper tier's local lift runs from the sky lobby on floor 30 to here (30 floors, the local limit).
const TIER_FUNDS := 3000000  ## Spare funds before a wing gets its upper tier.
const METRO_SHAFT_X := 60  ## Column of the lift that reaches the metro floor, in the first wing.
const METRO_FLOOR := -9  ## The metro floor: the deepest a lift can still serve (its machine room goes on B10).

var _star_day: Dictionary = {}  ## Star reached -> game day it was first seen.
var _tier_wings: int = 0  ## Wings, from the left, whose upper tier (sky lobby, upper local lift, express lift) stands.
var _tier_failed: bool = false
var _metro_lift: bool = false


## Plays `years` game years of the stars strategy. Returns {"rows": [[year, funds, people, stars, status, top floor]], "days": {star: day},
## "notes", "built", "facts"}.
static func climb(years: int, seed_value: int = SEED) -> Dictionary:
	var run: RefCounted = (load("res://tools/star_bot.gd") as GDScript).new()
	return run.call("_climb", years, seed_value)


func _climb(years: int, seed_value: int) -> Dictionary:
	_wing = STAR_WING
	_max_wings = GridScript.WIDTH_UNITS / STAR_WING
	_wing_funds = WING_FUNDS_STAR
	_setup(STARS, seed_value, -1)
	var rows: Array = []
	var day := 0
	var status := "ok"
	for year in range(1, years + 1):
		for _d in DAYS_PER_YEAR:
			_build_day()
			for i in DAY_TICKS:
				if i % CARD_EVERY == 0:
					_answer_cards()
				_t.step()
			day += 1
			if not _star_day.has(_t.stars):
				_star_day[_t.stars] = day
			if _t.ledger.balance < 0:
				status = "bankrupt"
				break
		rows.append([year, _t.ledger.balance, _t.permanent_population(), _t.stars, status, _t.rooms.highest_room_floor(_t.grid)])
		print("YEAR|%d|%d|%d|%d|%s|%d|%s" % [year, _t.ledger.balance, _t.permanent_population(), _t.stars, status, _t.rooms.highest_room_floor(_t.grid), _diag()])
		if status != "ok":
			break
	return {"rows": rows, "days": _star_day, "notes": _notes, "built": _counts, "facts": _t.star_facts()}


## Open demands, working parking and how the build went, for the YEAR line (the open ids are Demands ids).
func _diag() -> String:
	var open: Array[int] = []
	for id in Demands.IDS:
		if _t.demands.is_open(id):
			open.append(id)
	return "open=%s working=%d wings=%d top=%d cut=%d vacant=%d stops=%s short=%s built=%s" % [str(open), Parking.working_spaces(_t.rooms, _t.grid), _wings, _top, _cut_off(), _vacant(), str(_stops), str(_short_kind), str(_counts)]


## Hotel rooms stay on the lower tier (their housekeepers ride the service lifts, which stop at floor 29); the upper tier takes condos.
## Above floor 29 only the wings whose upper tier stands.
func _floor_ok(f: int, x: int, width: int, kind: String) -> bool:
	if f <= MAX_TOP:
		return true
	return not kind.begins_with("hotel_") and x + width <= _tier_wings * _wing


## No room left on the floors that stand: more wings first, then the next wing's upper tier.
func _grow() -> bool:
	return super._grow() or _tier_up()


## Gives the next wing an upper tier: its floors 2 to 29 whole (a sky lobby needs them under it), the sky lobby on floor 30, a local lift up
## from it to TIER_TOP and an express lift (at the wing's left edge: it is no stop on the floors between, so it would cut the floor in two) from the ground lobby to it, as the scenario bot's spire does. Stops at the first refusal and
## says so in the notes, once.
func _tier_up() -> bool:
	if _tier_failed or _tier_wings >= _wings or _t.unlocked_stars() < 3 or int(_counts.get("office", 0)) < STAR_OFFICES or _spare() < TIER_FUNDS:
		return false
	var x0 := _tier_wings * _wing
	for level in range(2, MAX_TOP + 1):
		var built := _t.floors.build_span(_t.ledger, _t.tick, level, x0, x0 + _wing - 1)
		if built != Floors.OK and built != Floors.ALREADY_BUILT:
			return _tier_refused("floor %d" % level, built)
	var result := _t.floors.build_lobby(_t.ledger, _t.tick, MAX_TOP + 1, x0, x0 + _wing - 1, 1, _t.grid)
	if result != Floors.OK and result != Floors.ALREADY_BUILT:
		return _tier_refused("sky lobby", result)
	var before := _t.rooms.shaft_ids()
	result = _t.rooms.place_shaft(_t.grid, _t.floors, _t.ledger, _t.tick, CatalogueScript.IDS.find("local_shaft"), MAX_TOP + 1, TIER_TOP, x0 + _wing / 2 + 8)
	if result != Rooms.OK:
		return _tier_refused("upper local lift", result)
	result = _t.rooms.place_shaft(_t.grid, _t.floors, _t.ledger, _t.tick, CatalogueScript.IDS.find("express_shaft"), 1, MAX_TOP + 1, x0)
	if result != Rooms.OK:
		return _tier_refused("express lift", result)
	for id in _t.rooms.shaft_ids():
		if not before.has(id):
			_shafts.append(id)
	_tier_wings += 1
	_top = TIER_TOP
	_notes.append("tier: wing %d got its upper tier on day %d" % [_tier_wings, _t.tick / DAY_TICKS])
	return true


func _tier_refused(what: String, result: int) -> bool:
	_tier_failed = true
	_notes.append("tier: %s refused (%d) at wing %d" % [what, result, _tier_wings])
	return false


## The metro floor has no stairs that reach it (four stairs are the most in a leg), so a local lift runs from there up to the ground lobby.
func _place(kind: String) -> int:
	var result := super._place(kind)
	if kind == "metro" and result == Rooms.OK and not _metro_lift:
		_metro_lift = true
		var before := _t.rooms.shaft_ids()
		var lifted := _t.rooms.place_shaft(_t.grid, _t.floors, _t.ledger, _t.tick, CatalogueScript.IDS.find("local_shaft"), METRO_FLOOR, 1, METRO_SHAFT_X)
		_notes.append("metro lift: %d" % lifted)
		for id in _t.rooms.shaft_ids():
			if not before.has(id):
				_shafts.append(id)
	return result


## Builds every floor from 2 to the building limit whole across the wings that stand, a floor at a time from the bottom (a floor needs the one
## below it whole). Rooms of different widths otherwise leave floor with gaps that nothing above fits on, and the tower stalls well short
## of full. A floor the funds do not cover waits for the next day.
func _fill_floors() -> void:
	var reach := _wing * _wings - 1
	var levels: Array[int] = []
	if _t.unlocked_stars() >= 3:  # the parking chain's floors B1 to B6: a space rests on the floor above it, which a recycler on B1 and B2 would otherwise hide from the chain
		levels.append_array([-1, -2, -3, -4, -5, -6] as Array[int])
	for level in range(FIRST_FLOOR, mini(_top, MAX_TOP) + 1):
		levels.append(level)
	for level in levels:
		var checked := _t.floors.check_span(level, 0, reach)
		if checked["reason"] == Floors.OK:
			if int(checked["cost"]) * 2 > _spare():
				return
			_t.floors.build_span(_t.ledger, _t.tick, level, 0, reach)


func _build_day() -> void:
	_fill_floors()
	super._build_day()
