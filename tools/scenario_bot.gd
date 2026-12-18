extends "res://tools/balance_play.gd"
## Scripted winnability runs for the scenarios (#583). It reuses the balance builder (tools/balance_play.gd: a greedy
## builder that places rooms through the sim's own calls between ticks) on a scenario tower, and plays until the scenario
## is won or lost. It only measures: no sim number or scenario target is changed here. Where a scenario bans a kind, the
## builder swaps it for a condo. Run by tools/scenario_run.gd.
##
## For a floor goal past one shaft's reach (30) it builds one spire once it has 3 stars (the express lift) and the funds:
## a new wing, an express lift from the ground lobby to the goal floor, a sky lobby there, a floor spine beside it, a local
## lift up from the sky lobby and a hotel room just above it. Every loop is bounded by the scenario's deadline.

const SPIRE_FUNDS := 1500000  ## Spare funds before the spire is started (it costs about $1,300,000 for floor 60).
const SPIRE_LIFT := 15  ## Floors the local lift above the sky lobby climbs.
const BOOM := "boom"  ## The hotel-count strategy (#583): see _boom_day. Not a balance_play strategy, so it is tried only on a hotel_rooms goal.
const BOOM_SHAFT_X := 32  ## Column of the boom tower's only lift shaft: condo rows run 32 columns out each side of it.
const BOOM_WINGS := 3  ## The boom builder places rooms up to this many 36-column wings wide (108 columns, of which BOOM_LOBBY hold a floor).
const BOOM_LOBBY := 68  ## Columns of ground lobby and of every floor: two condos, the shaft at 32, three condos (a row of exactly five).
const BOOM_PEOPLE := 300  ## People (offices and condos built) the boom builder lines up before it turns to hotel rooms: the 2-star mark.
const BOOM_CARS := 1  ## Most cars on the boom shaft.
const CARD_EVERY := 50  ## Ticks between looks at the open event cards (the shortest card, a fire, gives 600).
const CRITICAL_KINDS: Array[int] = [101, 102, 105]  ## Fire, threat, stalled lift: paid for whenever the balance covers them.
const SKY_FLOORS: Array[int] = [15, 30, 45, 60, 75, 90]

var _scenario_id: int = 0
var _spire_done: bool = false
var _spire_wing: int = -1
var _answered: Array[int] = []  ## Event card ids the bot has already answered (see _answer_cards).
var _wing_floor: int = 300000  ## The builder's wing rule, eased: money from one-off condo sales never piles up the way rent does.


## Plays scenario `id` with builder `strategy` from `seed_value`. Returns {"status", "days", "date", "stars", "people",
## "funds", "top", "score", "rows": [[quarter, funds, people, stars, top floor]], "built": {kind: count}, "notes"}. status
## is "won", "lost" or "open" (the deadline passed without the scenario ending, which the sim does not allow).
static func attempt(id: int, strategy: String, seed_value: int = SEED, preset: int = Difficulty.NORMAL) -> Dictionary:
	var run: RefCounted = (load("res://tools/scenario_bot.gd") as GDScript).new()
	return run.call("_attempt", id, strategy, seed_value, preset)


func _attempt(id: int, strategy: String, seed_value: int, preset: int = Difficulty.NORMAL) -> Dictionary:
	_scenario_id = id
	_strategy = strategy
	_wing_funds = _wing_floor
	_t = ScenarioStart.build(id, seed_value, preset)
	if str(ScenarioTable.field(id, "start")) == ScenarioTable.START_RESCUE:
		_adopt()
	else:
		if strategy == BOOM:
			_t.floors.build_lobby(_t.ledger, 0, 1, 0, BOOM_LOBBY - 1, LOBBY_HEIGHT)  # a floor needs the one below it whole, so the lobby is as wide as every floor above
			_add_shaft(BOOM_SHAFT_X)
			_t.floors.build_span(_t.ledger, _t.tick, 2, 0, BOOM_LOBBY - 1)  # floor 3 rests on floor 2 whole, whatever the offices below leave bare
			_top = MAX_TOP
			_wings = BOOM_WINGS
		else:
			_t.floors.build_lobby(_t.ledger, 0, 1, 0, WING - 1, LOBBY_HEIGHT)
			_add_shaft(WING / 2)
	var rows: Array = []
	var deadline_days: int = _t.scenario.quarters() * ClockScript.DAYS_PER_QUARTER + 2
	var day := 0
	while day < deadline_days and _t.scenario.is_active():
		_spire()
		if _strategy == BOOM:
			_boom_day()
		elif not _saving_for_spire():
			_build_day()
		for i in DAY_TICKS:
			if i % CARD_EVERY == 0:
				_answer_cards()
			_t.step()
		day += 1
		if day % ClockScript.DAYS_PER_QUARTER == 0:
			_trace_quarter(day / ClockScript.DAYS_PER_QUARTER, 0)
			rows.append([day / ClockScript.DAYS_PER_QUARTER, _t.ledger.balance, _t.permanent_population(), _t.stars, _t.rooms.highest_room_floor(_t.grid)])
	var status := "open"
	if _t.scenario.status == Scenario.WON:
		status = "won"
	elif _t.scenario.status != Scenario.ACTIVE:
		status = "lost"
	return {"status": status, "days": _t.scenario.ended_days, "date": Scenario.date_text(_t.scenario.ended_days), "stars": _t.stars,
		"people": _t.permanent_population(), "funds": _t.ledger.balance, "top": _t.rooms.highest_room_floor(_t.grid),
		"score": _t.scenario.score, "rows": rows, "built": _counts, "notes": _notes, "trace": _trace}


## The hotel-count strategy (#583): one narrow lobby and one lift, every room built off that lift's floors. Money goes to
## what pays back first: the offices (rent), then condos (a sale returns the price, so only their floor is spent) until
## the offices and condos hold 300 people, then single hotel rooms (the only kind 2 stars unlock) as funds allow. No
## security, housekeeping or service lift: the goal counts built rooms, not guests.
func _boom_day() -> void:
	_boom_cars()
	var placed := 0
	while placed < PER_DAY:
		var kind := _boom_next()
		if kind == "":
			break
		var next_floor := _t.rooms.highest_room_floor(_t.grid) + 1  # the floor above the highest room, built whole so the row above it is whole too
		if next_floor > FIRST_FLOOR and next_floor <= MAX_TOP:
			_t.floors.build_span(_t.ledger, _t.tick, next_floor, 0, BOOM_LOBBY - 1)
		var result := _place(kind)
		if result != Rooms.OK:
			if result != Rooms.SHORT_OF_FUNDS and _notes.size() < 5:
				_notes.append("boom: %s refused (%d)" % [kind, result])
			break
		_counts[kind] = int(_counts.get(kind, 0)) + 1
		placed += 1


## The next kind for the boom tower, or "" when it should wait.
func _boom_next() -> String:
	var offices := int(_counts.get("office", 0))
	if offices < int(ScenarioTable.field(_scenario_id, "max_count", {}).get("office", 0)):
		return "office"
	var people := offices * 6 + int(_counts.get("condo", 0)) * 3
	if people < BOOM_PEOPLE:
		return "condo"
	if _t.unlocked_stars() >= 2 and int(_counts.get("hotel_single", 0)) < int(ScenarioTable.field(_scenario_id, "hotel_rooms", 0)):
		return "hotel_single"
	return ""


## Cars on the boom shaft: one, then one more per 100 people, up to BOOM_CARS, while funds allow.
func _boom_cars() -> void:
	var want := mini(BOOM_CARS, 1 + _t.permanent_population() / 100)
	for id in _shafts:
		if _t.rooms.car_count(id) < want and _spare() > 80000:
			var stops: Array[int] = _t.rooms.stops_of(id)
			if not stops.is_empty():
				_t.rooms.add_car(_t.ledger, _t.tick, _t.unlocked_stars(), id, stops[0])


## Takes over a ready-made tower (Rescue): finds its wings, shafts and what it already holds, as if the builder had made it.
func _adopt() -> void:
	_top = MAX_TOP
	var reach := 0
	for x in GridScript.WIDTH_UNITS:
		if _t.floors.has_lobby_at(1, x):
			reach = x + 1
	_wings = maxi(1, (reach + WING - 1) / WING)
	for id in _t.rooms.shaft_ids():
		var kind := _t.rooms.kind_of(id)
		if kind == "local_shaft":
			_shafts.append(id)
		elif kind == "service_shaft":
			_service.append(id)
	_service_wings = _wings if not _service.is_empty() else 0
	for id in _t.rooms.room_ids():
		var kind := _t.rooms.kind_of(id)
		_counts[kind] = int(_counts.get(kind, 0)) + 1


## The strategy's cycle with any kind the scenario bans, or has already reached its count limit, swapped for a condo.
func _cycle(stars: int) -> Array[String]:
	var banned: Array = ScenarioTable.field(_scenario_id, "banned", [])
	var out: Array[String] = []
	for kind in super._cycle(stars):
		out.append("condo" if banned.has(kind) or _at_limit(kind) else kind)
	return out


## True when the scenario caps this kind and the tower already holds that many.
func _at_limit(kind: String) -> bool:
	var caps: Dictionary = ScenarioTable.field(_scenario_id, "max_count", {})
	if not caps.has(kind):
		return false
	var held := 0
	for id in _t.rooms.room_ids():
		if _t.rooms.kind_of(id) == kind:
			held += 1
	return held >= int(caps[kind])


## The spire for a floor goal above one shaft's reach. Waits for 3 stars and the funds, then builds in order and stops at the
## first refusal (a note says which), so a failed build never loops.
func _spire() -> void:
	var goal := int(ScenarioTable.field(_scenario_id, "floor", 0))
	if _spire_done or goal <= MAX_TOP or _t.unlocked_stars() < 3 or not SKY_FLOORS.has(goal):
		return
	if _spire_wing < 0:
		if _spare() < _spire_funds():
			return
		if not _grow():
			_spire_done = true
			_notes.append("spire: no room for another wing")
			return
		_spire_wing = _wings - 1
	var x0 := WING * _spire_wing
	_spire_done = true
	var express := CatalogueScript.IDS.find("express_shaft")
	var local := CatalogueScript.IDS.find("local_shaft")
	var hotel := CatalogueScript.IDS.find("hotel_single")
	var result := _t.rooms.place_shaft(_t.grid, _t.floors, _t.ledger, _t.tick, express, 1, goal, x0 + 10)
	if result != Rooms.OK:
		_notes.append("spire: express lift refused (%d)" % result)
		return
	for level in range(2, goal):
		result = _t.floors.build_span(_t.ledger, _t.tick, level, x0 + 16, x0 + 21)
		if result != Floors.OK and result != Floors.ALREADY_BUILT:
			_notes.append("spire: floor %d refused (%d)" % [level, result])
			return
	result = _t.floors.build_lobby(_t.ledger, _t.tick, goal, x0 + 10, x0 + 21, 1, _t.grid)
	if result != Floors.OK:
		_notes.append("spire: sky lobby refused (%d)" % result)
		return
	result = _t.rooms.place_shaft(_t.grid, _t.floors, _t.ledger, _t.tick, local, goal, goal + SPIRE_LIFT, x0 + 16)
	if result != Rooms.OK:
		_notes.append("spire: upper lift refused (%d)" % result)
		return
	result = _t.rooms.place_room(_t.grid, _t.floors, _t.ledger, _t.tick, hotel, goal + 1, x0 + 12, _t.unlocked_stars())
	_notes.append("spire built on day %d: hotel room above floor %d (%d)" % [_t.scenario.elapsed_days(_t.clock), goal, result])


## The spare funds the spire needs: its $1,500,000 is priced at 100% building cost, so it scales with the tower's build percent. Unscaled,
## Hard's 120% left the upper lift short of funds after the express lift and floors were paid for, and the spire (built once) was lost (#690).
func _spire_funds() -> int:
	return SPIRE_FUNDS * _t.rooms.build_pct / 100


## True while the builder holds back to save for the spire: 3 stars reached, the goal needs one, and the funds are not there yet.
func _saving_for_spire() -> bool:
	var goal := int(ScenarioTable.field(_scenario_id, "floor", 0))
	return goal > MAX_TOP and not _spire_done and _t.unlocked_stars() >= 3 and _spare() < _spire_funds()


## Answers the open event cards like a sensible player (#690), deterministically. Fire, bomb threat and stuck lift: pay the
## rescue when the balance covers it, else decline. Burst pipe: free maintenance when a housekeeping room stands, else the
## plumber when spare funds allow. VIP: the standard rate. Festival, parade, Fourth of July: sponsor or host when the cost is
## under a third of the spare funds. Anything else: decline. A card is answered once; the sim refuses a choice the balance cannot
## cover, so the bot never asks for one. One NOTE line per answered card.
func _answer_cards() -> void:
	for event in _t.events.open_events():
		var id: int = event[0]
		if _answered.has(id):
			continue
		var kind: int = event[1]
		var choice := _card_choice(id, kind)
		_answered.append(id)
		var title := str(_t.events.kind_def(kind).get("title", "kind %d" % kind))
		var cost := _t.events.cost_of(id, choice)
		_notes.append("card: day %d %s -> choice %d%s" % [_t.scenario.elapsed_days(_t.clock), title, choice, " ($%d)" % cost if cost > 0 else ""])
		_t.enqueue(TowerSim.Command.make(_t.tick + 1, TowerSim.Command.CHOOSE_EVENT, [id, choice] as Array[int]))


## The choice for one open card.
func _card_choice(id: int, kind: int) -> int:
	var choices: int = (_t.events.event_of(id))[6]
	var pick := 0
	if kind == 104:  # burst pipe: 1 plumber, 2 own maintenance (free, needs housekeeping)
		pick = 2 if int(_counts.get("housekeeping", 0)) > 0 else 1
	elif kind == 103:  # VIP: the standard rate
		pick = 1
	elif choices > 1:
		pick = 1
	if pick >= choices:
		pick = 0
	var cost := _t.events.cost_of(id, pick)
	if cost == 0:
		return pick
	if CRITICAL_KINDS.has(kind):
		return pick if cost <= _t.ledger.balance else 0
	if kind == 104:
		return pick if cost <= _spare() else 0
	return pick if cost * 3 <= _spare() else 0
