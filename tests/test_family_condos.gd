extends RefCounted
## Family condos (#321, our own design): two or three neighbouring standard condos join into one larger home (a double of
## 5 residents, a triple of 6), sold at a price scaled to the size, preferred by couples and families, and split back into
## standard condos. Every number is a tunable recorded on the issue.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const Life := preload("res://scripts/sim/life.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")
const TestCondos := preload("res://tests/test_condos.gd")
const TestSizes := preload("res://tests/test_condo_sizes.gd")

const DAY_TICKS := 2550
const JOIN_CODES: Array[int] = [Rooms.JOIN_NEEDS_TWO, Rooms.JOIN_NOT_CONDOS, Rooms.JOIN_NOT_TOUCHING, Rooms.JOIN_TOO_BIG, Rooms.NOT_JOINED, Rooms.JOIN_BURNED]


## A tower with a lobby, floors 3 and 4 and a shaft up to them, and the given kinds side by side on floor 3 from column 110.
static func _tower(kinds: Array[String], funds: int = 100000000) -> TowerSim:
	var t := TowerSim.new(7, funds)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 190, 2)
	for f in range(3, 5):
		t.floors.fill_span(f, 100, 190)
	var x := 110
	for kind: String in kinds:
		var units := maxi(Catalogue.condo_units(kind), 1)
		var parts: Array[int] = []
		for n in units:  # a family condo is made the way the player makes one: standard condos, joined
			var base := "condo" if Catalogue.condo_units(kind) > 0 else kind
			assert(t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(base), 3, x) == 0, "%s places" % base)
			parts.append(t.rooms.last_placed)
			x += int(Catalogue.row(base)["width"])
		if units > 1:
			assert(t.rooms.join(t.grid, t.floors, t.ledger, 0, parts) == 0, "%s joins" % kind)
	TestSizes._link(t, 4)
	return t


## The ids of every home in the tower, ascending.
static func _homes(t: TowerSim) -> Array[int]:
	var out: Array[int] = []
	for id: int in t.rooms.room_ids():
		if Catalogue.is_condo(t.rooms.kind_of(id)):
			out.append(id)
	out.sort()
	return out


static func _of_kind(t: TowerSim, kind: String) -> Array[int]:
	var out: Array[int] = []
	for id: int in _homes(t):
		if t.rooms.kind_of(id) == kind:
			out.append(id)
	return out


## Sends a command through the queue and runs the tick it applies at.
static func _send(t: TowerSim, kind: int, args: Array[int]) -> void:
	assert(t.enqueue(TowerSim.Command.make(t.tick + 1, kind, args)), "the command queues")
	t.step()


static func _logged(t: TowerSim, code: int, a: int, b: int) -> bool:
	for i in t.messages.count():
		var e := t.messages.entry(i)
		if e[1] == code and e[2] == a and e[3] == b:
			return true
	return false


## Marks a home sold and moves in n adults, returning their person ids.
static func _move_in(t: TowerSim, home: int, n: int) -> Array[int]:
	t.rooms.set_sold(home, true)
	var ids: Array[int] = []
	for i in n:
		ids.append(t.people.add_person(home, -1, t.rng))
	return ids


static func run(check: Callable) -> void:
	_catalogue(check)
	_join(check)
	_refusals(check)
	_sold(check)
	_split(check)
	_families(check)
	_save(check)
	_window(check)


static func _catalogue(check: Callable) -> void:
	var n := Catalogue.IDS.size()
	check.call(Catalogue.IDS[n - 3] == "condo_double" and Catalogue.IDS[n - 2] == "condo_triple" and Catalogue.IDS.find("condo") == 6, "ids: the family condos are appended last and the condo keeps its id")
	check.call(int(Catalogue.row("condo_double")["people"]) == 5 and int(Catalogue.row("condo_triple")["people"]) == 6, "catalogue: a double holds 5 and a triple 6 residents, against 3")
	check.call(Catalogue.field("condo_double", "width") == 32 and Catalogue.field("condo_triple", "width") == 48, "catalogue: a double is two condos wide and a triple three")
	check.call(Catalogue.cost("condo_double") == 190000 and Catalogue.cost("condo_triple") == 300000, "catalogue: sale prices $190,000 and $300,000")
	check.call(Catalogue.cost("condo_double") > 2 * Catalogue.cost("condo") and Catalogue.cost("condo_triple") > 3 * Catalogue.cost("condo"), "catalogue: the price rises above the parts")
	check.call(Catalogue.join_fee("condo_double") == 15000 and Catalogue.join_fee("condo_triple") == 30000 and Catalogue.join_fee("condo") == 0 and Catalogue.join_fee("condo_triple", 270000) == 15000, "catalogue: the fee is half the price gained over the condos replaced")
	check.call(Catalogue.condo_units("condo") == 1 and Catalogue.condo_units("condo_double") == 2 and Catalogue.condo_units("condo_triple") == 3 and Catalogue.condo_units("studio") == 0 and Catalogue.condo_units("") == 0, "catalogue: condo_units counts the standard condos in a home")
	check.call(Catalogue.is_condo("condo_double") and Catalogue.is_condo("condo_triple"), "catalogue: family condos take every condo rule")
	check.call(not Rooms.PLACEABLE.has("condo_double") and not Rooms.PLACEABLE.has("condo_triple"), "catalogue: they are made by joining, never placed")
	check.call(Catalogue.display_name("condo_double") == "Family Condo" and Catalogue.display_name("condo_triple") == "Grand Family Condo", "catalogue: the homes have their own names")


static func _join(check: Callable) -> void:
	# Two vacant condos join into a double: the fee is charged, the new home spans both, the old rooms are gone.
	var t := _tower(["condo", "condo", "condo"])
	var ids := _homes(t)
	var funds := t.ledger.balance
	var floor_units := t.floors.state_ints()
	_send(t, TowerSim.Command.JOIN_CONDOS, [ids[0], ids[1]] as Array[int])
	var doubles := _of_kind(t, "condo_double")
	check.call(t.last_refusal == Rooms.OK and doubles.size() == 1 and _of_kind(t, "condo").size() == 1, "join: two condos become one double and the third stays")
	check.call(t.ledger.balance == funds - 15000, "join: the fee is $15,000 (%d)" % (funds - t.ledger.balance))
	check.call(t.grid.run_of(doubles[0]) == ([3, 110, 32] as Array[int]), "join: the double fills both condos' columns on the same floor")
	check.call(not t.rooms.has_room(ids[0]) and not t.rooms.has_room(ids[1]) and t.floors.state_ints() == floor_units, "join: the old rooms are gone and no floor unit changed")
	check.call(not t.rooms.is_sold(doubles[0]), "join: the new home is unsold until it sells")
	# A double and the remaining condo join into a triple, whatever order the ids are sent in.
	var rest := _of_kind(t, "condo")
	_send(t, TowerSim.Command.JOIN_CONDOS, [rest[0], doubles[0]] as Array[int])
	var triples := _of_kind(t, "condo_triple")
	check.call(t.last_refusal == Rooms.OK and triples.size() == 1 and t.grid.run_of(triples[0]) == ([3, 110, 48] as Array[int]), "join: a double and a condo make a triple")
	check.call(t.ledger.balance == funds - 30000, "join: the two joins cost $30,000 in all, as joining three at once (%d)" % (funds - t.ledger.balance))
	# Three at once.
	var u := _tower(["condo", "condo", "condo"])
	var fund_u := u.ledger.balance
	_send(u, TowerSim.Command.JOIN_CONDOS, _homes(u))
	check.call(u.last_refusal == Rooms.OK and _of_kind(u, "condo_triple").size() == 1 and u.ledger.balance == fund_u - 30000, "join: three condos at once make a triple for $30,000")
	check.call(_logged(u, Messages.CONDOS_JOINED, Catalogue.IDS.find("condo_triple"), 3), "join: the message log records the new home and floor")
	# Selling: the price scales with size and the residents fill the bigger home.
	var s := _tower(["condo", "condo"])
	_send(s, TowerSim.Command.JOIN_CONDOS, _homes(s))
	var home := _homes(s)[0]
	var before := s.ledger.balance
	TestCondos._at(s, 10 * 60, 0)
	check.call(s.rooms.is_sold(home) and s.people.count() == 5, "sale: a double sells with 5 residents (%d)" % s.people.count())
	check.call(s.ledger.balance == before + 190000, "sale: the double sells for $190,000 (%d)" % (s.ledger.balance - before))
	# Two runs of the same joins agree to the last bit.
	var hashes: Array[int] = []
	for k in 2:
		var x := _tower(["condo", "condo", "condo"])
		_send(x, TowerSim.Command.JOIN_CONDOS, [_homes(x)[0], _homes(x)[1]] as Array[int])
		x.clock.set_to_tick(0)
		for n in 2 * DAY_TICKS:
			x.step()
		hashes.append(x.state_hash())
	check.call(hashes[0] == hashes[1], "join: two runs of the same joins agree")


static func _refusals(check: Callable) -> void:
	var funds := 100000000
	var t := _tower(["condo", "studio", "condo", "condo"])
	var ids := _homes(t)  # condo, studio, condo, condo, left to right
	check.call(t.rooms.check_join(t.grid, funds, [ids[0], ids[2]] as Array[int])["reason"] == Rooms.JOIN_NOT_TOUCHING, "refuse: condos with a room between them do not join")
	check.call(t.rooms.check_join(t.grid, funds, [ids[0], ids[1]] as Array[int])["reason"] == Rooms.JOIN_NOT_CONDOS, "refuse: a studio does not join")
	check.call(t.rooms.check_join(t.grid, funds, [ids[2]] as Array[int])["reason"] == Rooms.JOIN_NEEDS_TWO, "refuse: one condo alone")
	check.call(t.rooms.check_join(t.grid, funds, [ids[2], ids[2]] as Array[int])["reason"] == Rooms.JOIN_NOT_CONDOS, "refuse: the same condo twice")
	check.call(t.rooms.check_join(t.grid, funds, [ids[2], 999999] as Array[int])["reason"] == Rooms.JOIN_NOT_CONDOS, "refuse: a room that is not there")
	# Too big: four condos, and two doubles.
	var four := _tower(["condo", "condo", "condo", "condo"])
	var fids := _homes(four)
	check.call(four.rooms.check_join(four.grid, funds, fids)["reason"] == Rooms.JOIN_TOO_BIG, "refuse: four condos are more than a triple")
	_send(four, TowerSim.Command.JOIN_CONDOS, [fids[0], fids[1]] as Array[int])
	_send(four, TowerSim.Command.JOIN_CONDOS, [fids[2], fids[3]] as Array[int])
	var doubles := _of_kind(four, "condo_double")
	check.call(doubles.size() == 2 and four.rooms.check_join(four.grid, funds, doubles)["reason"] == Rooms.JOIN_TOO_BIG, "refuse: two doubles are four condos' worth")
	# Different floors.
	var up := _tower(["condo"])
	up.rooms.place_room(up.grid, up.floors, up.ledger, 0, Catalogue.IDS.find("condo"), 4, 110)
	check.call(up.rooms.check_join(up.grid, funds, _homes(up))["reason"] == Rooms.JOIN_NOT_TOUCHING, "refuse: condos on different floors do not join")
	# Burned out.
	var burnt := _tower(["condo", "condo"])
	burnt.rooms.charred[_homes(burnt)[0]] = true
	check.call(burnt.rooms.check_join(burnt.grid, funds, _homes(burnt))["reason"] == Rooms.JOIN_BURNED, "refuse: a burned-out condo has to be repaired first")
	# Short of funds: nothing changes, and the refusal is logged.
	var poor := _tower(["condo", "condo"])
	poor.ledger.charge(0, poor.ledger.balance - 14999, 0)
	var rooms_before := poor.rooms.state_ints()
	_send(poor, TowerSim.Command.JOIN_CONDOS, _homes(poor))
	check.call(poor.last_refusal == Rooms.SHORT_OF_FUNDS and poor.rooms.state_ints() == rooms_before and poor.ledger.balance == 14999, "refuse: $14,999 cannot pay the $15,000 fee, and nothing changes")
	check.call(_logged(poor, Messages.JOIN_REFUSED, Rooms.SHORT_OF_FUNDS, 0), "refuse: the refusal reaches the log")
	# Words, and codes that are their own.
	var seen := {}
	for code: int in JOIN_CODES:
		seen[code] = true
		check.call(Ghost.ROOM_TEXT.has(code) and MessageLog.describe(Messages.JOIN_REFUSED, code, 0).begins_with("Refused: "), "words: refusal %d has ghost and log words" % code)
	check.call(seen.size() == JOIN_CODES.size() and not seen.has(Rooms.ONE_DECK) and not seen.has(Rooms.NOT_OPEN_SKY) and not seen.has(Rooms.TOO_LOW), "words: the six join codes are their own")


static func _sold(check: Callable) -> void:
	# Joining sold condos: the sale prices are paid back, the residents leave, and the new home resells at its own price.
	var t := _tower(["condo", "condo"])
	TestCondos._at(t, 10 * 60, 0)
	check.call(t.people.count() == 6 and _homes(t).size() == 2, "sold: two sold condos hold 6 residents")
	TestCondos._at(t, 22 * 60, 0)  # after the sale hours (21:00), so the new home is not resold in the same tick
	var funds := t.ledger.balance
	_send(t, TowerSim.Command.JOIN_CONDOS, _homes(t))
	check.call(t.last_refusal == Rooms.OK, "sold: joining sold condos is allowed")
	check.call(t.ledger.balance == funds - 160000 - 15000, "sold: both sale prices are paid back and the fee charged (%d)" % (funds - t.ledger.balance))
	check.call(t.people.count() == 0 and _of_kind(t, "condo_double").size() == 1 and not t.rooms.is_sold(_homes(t)[0]), "sold: the residents left and the new home is for sale")
	check.call(_logged(t, Messages.CONDO_REFUND, 160000, 0), "sold: the refund is logged")
	var after := t.ledger.balance
	TestCondos._at(t, 10 * 60, 1)
	check.call(t.people.count() == 5 and t.ledger.balance == after + 190000, "sold: the double then sells for $190,000 with 5 residents")
	# Too little money for refunds plus the fee: refused, nothing changes.
	var short := _tower(["condo", "condo"])
	TestCondos._at(short, 10 * 60, 0)
	short.ledger.charge(0, short.ledger.balance - 170000, 0)
	var plan := short.rooms.check_join(short.grid, short.ledger.balance, _homes(short))
	check.call(plan["net"] == 175000 and plan["reason"] == Rooms.SHORT_OF_FUNDS, "sold: the money needed is refunds plus the fee ($175,000)")
	_send(short, TowerSim.Command.JOIN_CONDOS, _homes(short))
	check.call(_of_kind(short, "condo").size() == 2 and short.people.count() == 6, "sold: a refused join leaves the homes and residents alone")


static func _split(check: Callable) -> void:
	var t := _tower(["condo_triple"])
	var funds := t.ledger.balance
	_send(t, TowerSim.Command.SPLIT_CONDO, _homes(t))
	var condos := _of_kind(t, "condo")
	check.call(t.last_refusal == Rooms.OK and condos.size() == 3 and _of_kind(t, "condo_triple").is_empty(), "split: a triple becomes three standard condos")
	check.call(t.ledger.balance == funds, "split: a vacant home splits free")
	var xs: Array[int] = []
	for id: int in condos:
		xs.append(t.grid.run_of(id)[1])
	xs.sort()
	check.call(xs == ([110, 126, 142] as Array[int]), "split: the condos stand where the thirds were %s" % str(xs))
	check.call(_logged(t, Messages.CONDOS_SPLIT, 3, 3), "split: the log records the count and the floor")
	# Join two, split the double: back to standard condos.
	_send(t, TowerSim.Command.JOIN_CONDOS, [condos[0], condos[1]] as Array[int])
	_send(t, TowerSim.Command.SPLIT_CONDO, _of_kind(t, "condo_double"))
	check.call(_of_kind(t, "condo").size() == 3 and _of_kind(t, "condo_double").is_empty(), "split: a double splits into two")
	# A standard condo does not split, and a room that is not there either.
	var rooms_before := t.rooms.state_ints()
	_send(t, TowerSim.Command.SPLIT_CONDO, [_of_kind(t, "condo")[0]] as Array[int])
	check.call(t.last_refusal == Rooms.NOT_JOINED and t.rooms.state_ints() == rooms_before, "split: a standard condo is refused and unchanged")
	_send(t, TowerSim.Command.SPLIT_CONDO, [123456] as Array[int])
	check.call(t.last_refusal == Rooms.NOT_JOINED, "split: a room that is not there is refused")
	# Sold: the price is paid back and the residents leave; the condos then sell as standard condos.
	var s := _tower(["condo_double"])
	TestCondos._at(s, 10 * 60, 0)
	check.call(s.people.count() == 5, "split: a sold double holds 5 residents")
	TestCondos._at(s, 22 * 60, 0)  # after the sale hours, so the home is not resold in the same tick
	var cash := s.ledger.balance
	_send(s, TowerSim.Command.SPLIT_CONDO, _homes(s))
	check.call(s.ledger.balance == cash - 190000 and s.people.count() == 0 and _of_kind(s, "condo").size() == 2, "split: a sold home pays its $190,000 back and its residents leave")
	var cash2 := s.ledger.balance
	TestCondos._at(s, 10 * 60, 1)
	check.call(s.people.count() == 6 and s.ledger.balance == cash2 + 160000, "split: the two condos sell at the standard price with 3 residents each")
	# Burned out: refused.
	var burnt := _tower(["condo_double"])
	burnt.rooms.charred[_homes(burnt)[0]] = true
	_send(burnt, TowerSim.Command.SPLIT_CONDO, _homes(burnt))
	check.call(burnt.last_refusal == Rooms.JOIN_BURNED, "split: a burned-out home has to be repaired first")
	# Join then split a vacant pair costs only the join fee.
	var j := _tower(["condo", "condo"])
	var f := j.ledger.balance
	_send(j, TowerSim.Command.JOIN_CONDOS, _homes(j))
	_send(j, TowerSim.Command.SPLIT_CONDO, _homes(j))
	check.call(j.ledger.balance == f - 15000 and _of_kind(j, "condo").size() == 2, "split: join then split costs only the join fee")


static func _families(check: Callable) -> void:
	# With the base chance off, only a family condo's bonus draws children, until its 5 places are full.
	var residents := {}
	for kind: String in ["condo", "condo_double"]:
		var t := _tower([kind])
		var adults := _move_in(t, _homes(t)[0], 2)
		t.life.pair_up(adults[0], adults[1])
		t.life.child_percent = 0
		for n in 400:
			t.life.have_children(t)
		residents[kind] = t.people.count()
	check.call(residents["condo"] == 2, "families: with the base chance off a standard condo has no child (%d residents)" % residents["condo"])
	check.call(residents["condo_double"] == 5, "families: a family condo's bonus fills its 5 places with children (%d residents)" % residents["condo_double"])
	check.call(Life.FAMILY_CHILD_BONUS > 0 and Life.FAMILY_CHILD_BONUS < 10, "families: the bonus is a small tunable (%d)" % Life.FAMILY_CHILD_BONUS)
	# A couple living apart, both homes with a free place, moves into the bigger home.
	var m := _tower(["condo", "condo_double"])
	var ids := _homes(m)
	var a := _move_in(m, ids[0], 1)[0]
	var b := _move_in(m, ids[1], 1)[0]
	m.life.pair_up(a, b)
	m.life.move_in_percent = 100
	m.life.move_in(m)
	check.call(m.people.home_of(m.people.index_of(a)) == ids[1] and m.people.home_of(m.people.index_of(b)) == ids[1], "families: a couple in a condo and a family condo settles in the family condo")
	check.call(not m.rooms.is_sold(ids[0]), "families: the standard condo they left is vacated and for sale again")
	# Two standard condos keep the old rule: the first partner's home takes the other.
	var e := _tower(["condo", "condo"])
	var eids := _homes(e)
	var c := _move_in(e, eids[0], 1)[0]
	var d := _move_in(e, eids[1], 1)[0]
	e.life.pair_up(c, d)
	e.life.move_in_percent = 100
	e.life.move_in(e)
	check.call(e.people.home_of(e.people.index_of(d)) == eids[0], "families: equal homes keep the old rule")


static func _save(check: Callable) -> void:
	var step: Dictionary = Migration.upgrade_step(57, {"version": 57})
	check.call(int(step["version"]) == 58 and step.size() == 1 and Migration.can_migrate(57, 58) and TowerSim.SAVE_VERSION >= 58, "save: version 58 or later, with a step from 57 that changes nothing else")
	var t := _tower(["condo", "condo", "condo", "condo"])
	_send(t, TowerSim.Command.JOIN_CONDOS, [_homes(t)[0], _homes(t)[1]] as Array[int])
	_send(t, TowerSim.Command.JOIN_CONDOS, [_homes(t)[0], _homes(t)[1]] as Array[int])
	t.clock.set_to_tick(0)
	for n in 2 * DAY_TICKS:
		t.step()
	check.call(_of_kind(t, "condo_double").size() == 2 and t.people.count() == 10, "save: two doubles filled with 10 residents (%d)" % t.people.count())
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(t.save()) and copy.state_hash() == t.state_hash(), "save: a tower with family condos survives save and load")
	var home := _of_kind(t, "condo_double")[0]
	check.call(copy.rooms.kind_of(home) == "condo_double" and copy.rooms.is_sold(home) and copy.grid.run_of(home) == t.grid.run_of(home), "save: the double, its sale and its width come back")
	for n in DAY_TICKS:
		t.step()
		copy.step()
	check.call(copy.state_hash() == t.state_hash(), "save: a loaded tower plays on exactly as the original")


## The room window's join and split buttons (#321).
static func _window(check: Callable) -> void:
	var t := _tower(["condo", "condo", "condo"])
	var ids := _homes(t)
	var window := RoomWindow.new()
	var ghost := Ghost.new()
	window.bind(t, ghost)
	var run := t.grid.run_of(ids[1])
	var spot := Vector2((run[1] + 0.5) * VC.CELL_W, (VC.floor_to_row(run[0]) + 0.5) * VC.CELL_H)
	window.show_room(ids[1], false)
	check.call(window.join_row.visible and not (window.join_row.get_node("SplitButton") as Button).visible, "window: a standard condo shows the join buttons and no split")
	check.call(window.join_neighbour(-1) == ids[0] and window.join_neighbour(1) == ids[2], "window: the neighbours are the condos on either side")
	check.call((window.join_row.get_node("JoinLeft") as Button).disabled, "window: the buttons are greyed until the window is pinned")
	check.call(not window.join_with(1) and not window.split_home(), "window: an unpinned window queues nothing")
	window.click_at(spot, 0.0)
	var left := window.join_row.get_node("JoinLeft") as Button
	check.call(window.pinned and not left.disabled and left.text == "Join left ($15000)", "window: pinned, the join button names its price (%s)" % left.text)
	check.call(left.tooltip_text.contains("Family Condo") and left.tooltip_text.contains("5 residents") and left.tooltip_text.contains("190000"), "window: the tip says what the join makes (%s)" % left.tooltip_text)
	var rooms_before := t.rooms.state_ints()
	check.call(window.join_with(1), "window: Join right queues the command")
	check.call(t.rooms.state_ints() == rooms_before, "window: queueing changes no room until the tick")
	t.step()
	check.call(_of_kind(t, "condo_double").size() == 1 and _of_kind(t, "condo").size() == 1, "window: the tick joins the two")
	window._refresh()
	check.call(window.is_open() and t.rooms.kind_of(window.room_id) == "condo_double", "window: it follows the new family condo")
	check.call((window.join_row.get_node("SplitButton") as Button).visible, "window: a family condo shows Split")
	var right := window.join_row.get_node("JoinRight") as Button
	check.call(right.disabled and window.join_neighbour(1) == -1, "window: no neighbour on the right, so that button is greyed")
	check.call(not (window.join_row.get_node("JoinLeft") as Button).disabled, "window: the lone condo to the left can still be joined (triple)")
	check.call(window.join_with(-1), "window: joining the double with the condo beside it queues")
	t.step()
	window._refresh()
	check.call(t.rooms.kind_of(window.room_id) == "condo_triple" and (window.join_row.get_node("JoinLeft") as Button).disabled and (window.join_row.get_node("JoinRight") as Button).disabled, "window: a triple cannot grow, both join buttons are greyed")
	check.call(window.split_home(), "window: Split queues the command")
	t.step()
	window._refresh()
	check.call(_of_kind(t, "condo").size() == 3 and window.is_open() and t.rooms.kind_of(window.room_id) == "condo" and window.pinned, "window: the triple is three condos again and the window shows the first")
	# A refusal words itself on the button: a studio beside a condo.
	var u := _tower(["condo", "studio"])
	var other := RoomWindow.new()
	var other_ghost := Ghost.new()
	other.bind(u, other_ghost)
	other.show_room(_of_kind(u, "condo")[0], true)
	check.call(other.join_neighbour(1) == -1 and other.join_plan(1).is_empty(), "window: a studio is not offered as a neighbour")
	check.call(RoomWindow.join_tip({}).begins_with("No condo"), "window: no neighbour reads as such")
	# Other kinds show no join row.
	var o := _tower(["studio"])
	var plain := RoomWindow.new()
	var plain_ghost := Ghost.new()
	plain.bind(o, plain_ghost)
	plain.show_room(_homes(o)[0], true)
	check.call(not plain.join_row.visible, "window: a studio shows no join buttons")
	window.free()
	other.free()
	plain.free()
	ghost.free()
	other_ghost.free()
	plain_ghost.free()
