extends RefCounted
## The Tower Desk's advice and records (#692): each rule fires on its own facts, the ranking is deterministic, the facts read a
## real tower, and the records survive a save and a load.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Advice := preload("res://scripts/sim/advice.gd")
const Records := preload("res://scripts/sim/records.gd")
const Finance := preload("res://scripts/sim/finance.gd")
const Complaints := preload("res://scripts/sim/complaints.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")


static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 1000000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	for f in range(3, 12):
		t.floors.fill_span(f, 100, 163)
	t.stars = 2
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 11, 100)
	t.rooms.add_car(t.ledger, 0, 3, t.rooms._shaft_base(t.rooms.link_at(1, 100)), 1)
	t.step()
	return t


static func _put(t: TowerSim, kind: String, floor_number: int, x: int) -> int:
	return t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), floor_number, x)


static func _ids(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		out.append(str(row["id"]))
	return out


## The rule ids that fire for one fact set.
static func _fires(f: Dictionary) -> Array[String]:
	return _ids(Advice.rank(f, Advice.NO_LIMIT))


static func run(check: Callable) -> void:
	# --- the table itself ---
	var seen: Dictionary = {}
	var table_ok := true
	for rule: Dictionary in Advice.RULES:
		table_ok = table_ok and not seen.has(rule["id"]) and rule.has("fact") and rule.has("weight") and rule.has("text") and rule.has("reason")
		seen[rule["id"]] = true
		table_ok = table_ok and (not rule.has("kind") or Catalogue.has(str(rule["kind"])))
	check.call(table_ok, "advice: every rule has an id, fact, weight, text and reason, and every suggested kind exists")

	# --- each rule fires on its facts and not on a quiet tower ---
	check.call(Advice.rank({}).is_empty(), "advice: a tower with nothing to say gives no rows")
	var cases: Array = [
		["no_office", {"no_office": 1}], ["security", {"security_short": 1, "star": 3}], ["suites", {"suites_short": 2, "star": 4}],
		["metro", {"metro_short": 1, "star": 5}], ["cut_off", {"cut_off": 3, "cut_off_room": 7}], ["funds_out", {"quarters_left": 0}],
		["funds_watch", {"quarters_left": 2}], ["medical", {"demand_medical": 1}], ["recycling", {"demand_recycling": 1}],
		["parking", {"demand_parking": 1}], ["vip", {"vip_due": 1}], ["no_food", {"c_food": 12}], ["distance", {"c_distance": 5}],
		["unreached", {"c_unreached": 2}], ["noise", {"c_noise": 4}], ["rent", {"c_rent": 3}], ["grocery", {"c_grocery": 11}],
		["grow_condo", {"grow_condo": 120, "star": 3}], ["grow_office", {"grow_office": 80, "star": 3}], ["vacant", {"vacant_offices": 5}],
		["condos_full", {"condos_full": 1}], ["requests", {"requests_open": 2}], ["cathedral", {"cathedral_short": 1}],
	]
	var covered: Dictionary = {}
	for c: Array in cases:
		var rows := Advice.rank(c[1], Advice.NO_LIMIT)
		check.call(",".join(_ids(rows)) == c[0], "advice rule %s: fires alone on its facts" % c[0])
		covered[c[0]] = true
	var all_covered := true
	for rule: Dictionary in Advice.RULES:
		all_covered = all_covered and covered.has(rule["id"])
	check.call(all_covered, "advice: every rule in the table has a case here")
	check.call(not _fires({"quarters_left": 3}).has("funds_watch") and not _fires({"quarters_left": 99}).has("funds_out"), "advice: the money rules stay quiet while funds last 3 or more quarters")
	check.call(_fires({"vacant_offices": 2}).size() == 0, "advice: two empty offices are not worth a row")

	# --- ranking: weight first, trouble adds weight, ties keep table order, the limit cuts ---
	var mixed := {"security_short": 1, "star": 3, "c_food": 4, "c_noise": 2, "requests_open": 1}
	check.call(",".join(_fires(mixed)) == "security,no_food,noise,requests", "advice: rows come heaviest first")
	check.call(Advice.score(Advice.RULES[11], {"c_food": 1}) < Advice.score(Advice.RULES[11], {"c_food": 9}), "advice: more complaints weigh more")
	check.call(Advice.score(Advice.RULES[11], {"c_food": 500}) == Advice.score(Advice.RULES[11], {"c_food": 5000}), "advice: the extra weight is capped")
	check.call(Advice.rank(mixed, 2).size() == 2 and ",".join(_ids(Advice.rank(mixed, 2))) == "security,no_food", "advice: the limit keeps the best rows")
	check.call(Advice.rank({"quarters_left": 0, "security_short": 1, "star": 3})[0]["id"] == "funds_out", "advice: running out of money outranks a star requirement")

	# --- rows: text filled in, targets ---
	var row: Dictionary = Advice.rank({"security_short": 1, "star": 3})[0]
	check.call(row["reason"] == "Needed for star 3." and row["target"] == {"kind": "security"}, "advice: the reason names the star and the target is a build kind")
	row = Advice.rank({"c_food": 14, "w_food": 22})[0]
	check.call("lunch: 14" in str(row["reason"]) and row["target"] == {"kind": "fast_food", "room": 22}, "advice: a complaint row names the count and the worst room")
	row = Advice.rank({"c_noise": 3, "w_noise": -1})[0]
	check.call(row["target"] == {}, "advice: no room found means no room target")

	# --- approaches ---
	var fits: Dictionary = {}
	for a: Dictionary in Advice.APPROACHES:
		fits[a["id"]] = Advice.approach_fit(a, {"stars": 1, "offices": 2, "balance": 100000, "pop": 20})
	check.call(fits["office_first"]["verdict"] == "suits" and fits["condo_first"]["verdict"] == "suits" and fits["hotel"]["verdict"] == "later" and fits["mixed_use"]["verdict"] == "later", "approaches: a new, poor tower is told office-first and condo-first suit it, hotel and mixed-use later")
	var rich := {"stars": 3, "offices": 20, "balance": 2000000, "pop": 900}
	check.call(Advice.approach_fit(Advice.APPROACHES[2], rich)["verdict"] == "suits" and Advice.approach_fit(Advice.APPROACHES[3], rich)["verdict"] == "suits" and Advice.approach_fit(Advice.APPROACHES[0], rich)["verdict"] == "maybe", "approaches: a grown, funded tower suits hotel and mixed-use")

	# --- facts on a real tower ---
	var empty := _tower()
	var f0 := Advice.facts(empty)
	check.call(int(f0["no_office"]) == 1 and int(f0["offices"]) == 0 and Advice.rank(f0)[0]["id"] == "no_office", "advice facts: an empty tower is told to build an office first")
	var t := _tower()
	_put(t, "office", 3, 104)
	_put(t, "office", 3, 112)
	_put(t, "office", 4, 104)
	_put(t, "condo", 5, 104)
	for n in 40:
		t.step()
	var f1 := Advice.facts(t)
	check.call(int(f1["offices"]) >= 2 and int(f1["condos"]) == 1 and int(f1["no_office"]) == 0 and int(f1["star"]) == 3, "advice facts: counts offices, condos and the next star")
	check.call(int(f1["security_short"]) == 1 and int(f1["pop_short"]) > 0, "advice facts: a 2-star tower is short of a security office and of people for star 3")
	check.call(_ids(Advice.advise(t, 3)).has("security"), "advice: the real 2-star tower is told to build security")
	check.call(Advice.advise(t) == Advice.advise(t) and Advice.facts(t) == f1, "advice: asking twice about the same tower gives the same answer and changes nothing")
	var before := t.state_hash()
	Advice.advise(t)
	check.call(t.state_hash() == before, "advice: reading the tower never changes it")
	_put(t, "security", 6, 104)
	check.call(int(Advice.facts(t)["security_short"]) == 0, "advice facts: a security office clears the requirement")
	var far := _tower()
	_put(far, "office", 3, 104)
	_put(far, "office", 11, 150)  # far from the shaft at 100
	var cut_id: int = far.rooms.ids_of_kind("office").back()
	far.rooms.cut_off[cut_id] = true
	var f2 := Advice.facts(far)
	check.call(int(f2["cut_off"]) == 1 and int(f2["cut_off_room"]) == cut_id, "advice facts: a cut-off room is counted and named")

	# --- money: the quarter's result and the runway ---
	var poor := _tower()
	poor.clock.set_to_tick(Finance.ticks_per_quarter() - 1)
	poor.tick = Finance.ticks_per_quarter() + 5
	poor.ledger.running_cost(Finance.ticks_per_quarter() - 10, 500000, 1)
	poor.ledger.balance = 300000
	var f3 := Advice.facts(poor)
	check.call(int(f3["last_net"]) == -500000 and int(f3["quarters_left"]) == 0 and Advice.funds_urgent(f3), "advice facts: a loss bigger than the funds is urgent")
	poor.ledger.balance = 1200000
	check.call(int(Advice.facts(poor)["quarters_left"]) == 2 and not Advice.funds_urgent(Advice.facts(poor)), "advice facts: funds for two more losing quarters")
	check.call(Records.operating_result(poor.ledger, 0) == -500000, "records: the operating result leaves out the building money and the opening funds")

	var money := Advice.money_facts(poor)
	check.call(int(money["last_net"]) == -500000 and int(money["quarters_left"]) == 2, "advice: money_facts is what facts() merges, and cheap enough to ask while the Desk is closed")
	var top := Advice.top_complaint({"c_noise": 3, "c_food": 9, "c_rent": 9})
	check.call(int(top["count"]) == 9 and int(top["reason"]) == Complaints.NO_FOOD and int(Advice.top_complaint({})["count"]) == 0, "advice: the biggest complaint is the one with most rooms, the earlier reason on a tie")

	# --- records ---
	var r := Records.new()
	check.call(r.state_ints() == Records.rest_ints() and r.day_of_star(3) == Records.NONE, "records: a new tower has no history")
	var clock := t.clock
	r.note_star(3, clock)
	var day3 := r.day_of_star(3)
	r.note_star(3, clock)
	check.call(day3 >= 0 and r.day_of_star(3) == day3 and r.day_of_star(2) == Records.NONE, "records: a star day is set once")
	r.note_highs(12, 300)
	r.note_highs(8, 450)
	check.call(r.tallest_floor == 12 and r.most_people == 450, "records: highs only rise")
	var q := Records.new()
	q.load_ints(r.state_ints())
	check.call(q.state_ints() == r.state_ints() and Records.valid_ints(r.state_ints()) and not Records.valid_ints([1, 2]) and not Records.valid_ints([0, 0, 0, 0, -5, 0, 0, -1]), "records: ints round-trip, and a bad array is refused")

	# --- the records follow a real tower, through a save and a load ---
	var rt := _tower()
	_put(rt, "office", 3, 104)
	_put(rt, "office", 9, 120)
	rt.clock.set_to_tick(Finance.ticks_per_quarter() * 2 - 2)
	rt.tick = Finance.ticks_per_quarter() * 2 - 2
	for n in 4:
		rt.step()
	check.call(rt.records.tallest_floor >= 9, "records: the tallest floor is noted when a day starts (%d)" % rt.records.tallest_floor)
	check.call(rt.records.best_quarter_at >= 0, "records: a closed quarter is booked against the best (%d)" % rt.records.best_quarter_at)
	rt.stars = 2
	rt.records.note_star(3, rt.clock)
	var saved := rt.save()
	check.call(saved["records"] == rt.records.state_ints() and int(saved["version"]) == TowerSim.SAVE_VERSION, "records: save() carries them")
	var loaded := TowerSim.new(1, 1000)
	check.call(loaded.load_state(saved) and loaded.records.state_ints() == rt.records.state_ints(), "records: a loaded tower has them back")
	var bad := rt.save()
	bad["records"] = [1, 2, 3]
	check.call(not TowerSim.new(1, 1000).load_state(bad), "records: a save with a malformed records array is refused")
	var gone := rt.save()
	gone.erase("records")
	check.call(not TowerSim.new(1, 1000).load_state(gone), "records: a current-version save without them is refused")
