extends RefCounted
## Food shops close like retail (#406): a restaurant, fast food or M16 food shop that has a grade C day goes vacant at the next
## evaluation (retail's trigger and timing), earns nothing and gives no lunch places, is re-opened after RELET_DAYS evenings,
## and a message warns a day ahead. Vacancy rides in the commerce save as retail's does, so the save format is unchanged.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Commerce := preload("res://scripts/sim/commerce.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const RoomLook := preload("res://scripts/view/room_look.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")


## A tower with an office and one shop of the kind, joined to the lobby by stairs.
static func _tower(kind: String) -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 163)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 100)
	var placed := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 3, 112)
	assert(placed == 0, "the %s places, refusal %d" % [kind, placed])
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	return t


static func _shop(t: TowerSim, kind: String) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == kind:
			return id
	return -1


## Gives the shop a settled last day with this many customers (the save format is the test seam).
static func _set_last_day(t: TowerSim, room: int, customers: int) -> void:
	t.commerce.load_ints([-1, 0, 0, 1, room, 0, customers, 0, 0])


static func _count(t: TowerSim, code: int) -> int:
	var n := 0
	for i in t.messages.count():
		if t.messages.entry(i)[1] == code:
			n += 1
	return n


static func run(check: Callable) -> void:
	for kind: String in Commerce.FOOD_KINDS:
		check.call(Commerce.is_shop(kind) and Commerce.has_sales(kind) and Commerce.can_vacate(kind), "%s is a food shop that can close" % kind)
	check.call(Commerce.can_vacate("retail") and not Commerce.is_food("retail") and not Commerce.can_vacate("pool") and not Commerce.can_vacate("office"), "only retail and food vacate")

	for kind: String in Commerce.FOOD_KINDS:
		var grade_b := int(Commerce.PROFILES[kind]["grade_b"])
		var low := _tower(kind)
		var id := _shop(low, kind)
		_set_last_day(low, id, grade_b - 1)
		low.evaluate_tenants()
		check.call(low.commerce.is_vacant(id), "%s: a shop at grade C goes vacant at the evaluation" % kind)
		check.call(_count(low, Messages.FOOD_CLOSED) == 1, "%s: the closing is logged" % kind)
		var mid := _tower(kind)
		_set_last_day(mid, _shop(mid, kind), grade_b)
		mid.evaluate_tenants()
		check.call(not mid.commerce.is_vacant(_shop(mid, kind)), "%s: a shop at grade B stays open" % kind)
		var top := _tower(kind)
		_set_last_day(top, _shop(top, kind), int(Commerce.PROFILES[kind]["grade_a"]))
		top.evaluate_tenants()
		check.call(not top.commerce.is_vacant(_shop(top, kind)), "%s: a shop at grade A stays open" % kind)
		var fresh := _tower(kind)
		fresh.evaluate_tenants()
		check.call(not fresh.commerce.is_vacant(_shop(fresh, kind)), "%s: a new shop (B) stays open" % kind)

	# Retail still leaves exactly as before and logs its own message.
	var retail := _tower("retail")
	_set_last_day(retail, _shop(retail, "retail"), 14)
	retail.evaluate_tenants()
	check.call(retail.commerce.is_vacant(_shop(retail, "retail")) and _count(retail, Messages.TENANT_LEFT) == 1 and _count(retail, Messages.FOOD_CLOSED) == 0, "retail is unchanged")

	# A vacant food shop takes no customers and books nothing at the settlement; it re-opens after 3 evaluations as a fresh B.
	var t := _tower("fast_food")
	var shop := _shop(t, "fast_food")
	_set_last_day(t, shop, 5)
	t.evaluate_tenants()
	check.call(t.commerce.is_vacant(shop) and not t.commerce.has_settled(shop), "closing clears the shop's last day")
	check.call(not t.commerce._open_shops(t.floors, t.rooms, t.grid, t.tenancy).has(shop), "a vacant food shop is not open for customers")
	var lines_before := t.ledger.lines.size()
	t.commerce._settle(t.floors, t.rooms, t.grid, t.tenancy, t.ledger, t.messages, t.tick)
	var food_lines := 0
	for k in range(lines_before, t.ledger.lines.size()):
		if t.ledger.lines[k][3] == shop:
			food_lines += 1
	check.call(food_lines == 0, "a vacant food shop books no takings and no loss")
	t.evaluate_tenants()
	t.evaluate_tenants()
	check.call(t.commerce.is_vacant(shop), "still vacant after two more evaluations")
	t.evaluate_tenants()
	check.call(not t.commerce.is_vacant(shop) and not t.commerce.has_settled(shop), "it re-opens after 3 evaluations, as a fresh B")
	t.evaluate_tenants()
	check.call(not t.commerce.is_vacant(shop), "and stays open on its fresh B")

	# No lunch capacity while closed, so the lunch coverage drops and the workers take the no-food path.
	var lunch := _tower("fast_food")
	var lid := _shop(lunch, "fast_food")
	check.call(Commerce.lunch_capacity(lunch.rooms, lunch.commerce) == 48 and Commerce.lunch_capacity(lunch.rooms) == 48, "an open fast food seats 48 at lunch")
	var revision := lunch.commerce.vacancy_revision
	_set_last_day(lunch, lid, 5)
	lunch.evaluate_tenants()
	check.call(lunch.commerce.is_vacant(lid) and lunch.commerce.vacancy_revision > revision, "closing bumps the vacancy revision")
	check.call(Commerce.lunch_capacity(lunch.rooms, lunch.commerce) == 0 and Commerce.lunch_coverage(lunch.rooms, lunch.commerce) == 0, "a closed fast food gives no lunch places")
	for k in 3:
		lunch.evaluate_tenants()
	check.call(not lunch.commerce.is_vacant(lid) and Commerce.lunch_capacity(lunch.rooms, lunch.commerce) == 48, "re-opened, the lunch places come back")

	# The warning: a grade C settlement logs it a day before the closing.
	var warn := _tower("restaurant")
	var wid := _shop(warn, "restaurant")
	warn.commerce._settle(warn.floors, warn.rooms, warn.grid, warn.tenancy, warn.ledger, warn.messages, warn.tick)
	check.call(_count(warn, Messages.FOOD_WARNING) == 1 and not warn.commerce.is_vacant(wid), "an empty restaurant day warns, and does not yet close it")
	warn.evaluate_tenants()
	check.call(warn.commerce.is_vacant(wid), "the evaluation after the warning closes it")
	var busy := _tower("restaurant")
	busy.commerce._today[_shop(busy, "restaurant")] = 30
	busy.commerce._settle(busy.floors, busy.rooms, busy.grid, busy.tenancy, busy.ledger, busy.messages, busy.tick)
	check.call(_count(busy, Messages.FOOD_WARNING) == 0, "a busy restaurant gets no warning")
	check.call(MessageLog.describe(Messages.FOOD_WARNING, Catalogue.IDS.find("restaurant"), 3).contains("close") and MessageLog.describe(Messages.FOOD_CLOSED, Catalogue.IDS.find("restaurant"), 3).contains("closed"), "both messages have words in the log")

	# Save and load: a closed shop stays closed, and the same run gives the same state (save format unchanged).
	var a := _tower("pizza")
	_set_last_day(a, _shop(a, "pizza"), 3)
	a.evaluate_tenants()
	var data := a.save()
	var b := _tower("pizza")
	check.call(b.load_state(data) and b.commerce.is_vacant(_shop(b, "pizza")) and b.commerce.state_ints() == a.commerce.state_ints(), "a closed food shop survives a save and load")
	for k in 3:
		a.evaluate_tenants()
		b.evaluate_tenants()
	check.call(a.commerce.state_ints() == b.commerce.state_ints() and not a.commerce.is_vacant(_shop(a, "pizza")), "the loaded tower re-opens on the same day as the original")

	# The view draws the Closed look for a closed food shop and not for an open one.
	var v := _tower("sushi")
	var vid := _shop(v, "sushi")
	check.call(not bool(RoomLook.describe(v, vid)["empty"]), "an open food shop is not drawn empty")
	_set_last_day(v, vid, 1)
	v.evaluate_tenants()
	var look := RoomLook.describe(v, vid)
	check.call(bool(look["empty"]) and look["state"] == RoomLook.VACANT, "a closed food shop is drawn with the vacant look")
