extends RefCounted
## Hotel amenities (#359): the ballroom and the conference center. The catalogue rows (star, cost, width), the
## booking windows (weekend evenings, weekdays 09:00 to 17:00), the guest counts and income, the needs (a kitchen,
## a hotel), the synergy, outside guests not counting as population, a fixed-seed three day run and save and load.
## Our own kinds: every number is a tunable.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Commerce := preload("res://scripts/sim/commerce.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const People := preload("res://scripts/sim/people.gd")
const Synergy := preload("res://scripts/sim/synergy.gd")
const Names := preload("res://scripts/sim/names.gd")
const Bookings := preload("res://scripts/sim/bookings.gd")
const StarRules := preload("res://scripts/sim/star_rules.gd")

const DAY_TICKS := 2550


## A tower with the kinds placed side by side on floor 3, in order, from column 108.
static func _tower(kinds: Array[String]) -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	t.floors.fill_span(3, 100, 199)
	var x := 108
	for kind: String in kinds:
		var refusal := t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 3, x)
		assert(refusal == 0, "%s places, refusal %d" % [kind, refusal])
		x += int(Catalogue.field(kind, "width"))
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	return t


static func _room(t: TowerSim, kind: String) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == kind:
			return id
	return -1


## n hotel guests of the tower's hotel room, counted as inside (on a long trip).
static func _guests(t: TowerSim, n: int) -> void:
	var hotel := _room(t, "hotel_single")
	for k in n:
		var id := t.people.add_person(hotel, People.NONE, t.rng)
		t.people.start_trip(t.people.index_of(id), 600)


## One guest homed in each hotel room, idle and outside: the room counts as occupied, and no guest is drawn for a booking (#359).
static func _occupy(t: TowerSim) -> void:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id).begins_with("hotel_"):
			t.people.add_person(id, People.NONE, t.rng)


static func _book(t: TowerSim, kind: String, day: int) -> void:
	var meal: Array = []
	for row: Array in Commerce.MEALS:
		if row[3] == kind:
			meal = row
	t.commerce._serve(kind, meal[1], meal[2], t.floors, t.rooms, t.grid, t.people, t.tenancy, t.rng, day, meal[0], t.life)


static func run(check: Callable) -> void:
	# The rows: star, cost, width, placeable, titles, appended ids.
	var ball: Dictionary = Catalogue.row("ballroom")
	var conf: Dictionary = Catalogue.row("conference_center")
	check.call(int(ball["cost"]) == 600000 and int(ball["width"]) == 32 and Catalogue.star("ballroom") == 4, "ballroom: $600,000, 32 wide, unlocks at 4 stars")
	check.call(int(conf["cost"]) == 400000 and int(conf["width"]) == 24 and Catalogue.star("conference_center") == 3, "conference center: $400,000, 24 wide, unlocks at 3 stars")
	for kind: String in Bookings.KINDS:
		check.call(Rooms.PLACEABLE.has(kind) and Commerce.is_shop(kind) and Names.TITLES.has(kind), "%s: placeable, trades like a shop, has titles" % kind)
	var n := Catalogue.IDS.size()
	check.call(Catalogue.IDS.find("conference_center") == Catalogue.IDS.find("ballroom") + 1 and Catalogue.IDS.find("ballroom") == Catalogue.IDS.find("school") + 1, "ballroom and conference center are appended to the ids, so existing saves keep their numbering")
	var rows := {}
	for meal: Array in Commerce.MEALS:
		if Bookings.is_bookable(meal[3]):
			rows[meal[3]] = meal
	check.call(rows["ballroom"][0] == 1080 and rows["ballroom"][0] + rows["ballroom"][1] == 1380, "ballroom: the window is 18:00 to 23:00")
	check.call(rows["conference_center"][0] == 540 and rows["conference_center"][0] + rows["conference_center"][1] == 1020, "conference center: the window is 09:00 to 17:00")
	check.call(Commerce.seats_per_meal("ballroom", Commerce.BALLROOM_WINDOW) == 60 and Commerce.seats_per_meal("conference_center", Commerce.CONFERENCE_WINDOW) == 40, "one booking at a time: 60 guests and 40 delegates")

	# Booking days: the ballroom on the weekend only, the conference center on weekdays only.
	var t := _tower(["ballroom", "restaurant", "conference_center", "hotel_single"])
	var b := _room(t, "ballroom")
	var c := _room(t, "conference_center")
	_occupy(t)
	_book(t, "ballroom", Clock.WD1)
	_book(t, "ballroom", Clock.WD2)
	check.call(t.commerce.customers_today(b) == 0, "ballroom: no booking on a weekday")
	_book(t, "ballroom", Clock.WE)
	check.call(t.commerce.customers_today(b) >= 30 and t.commerce.customers_today(b) <= 31, "ballroom: a weekend booking brings the 30 outside guests, plus the one hotel guest if drawn (%d)" % t.commerce.customers_today(b))
	_book(t, "conference_center", Clock.WE)
	check.call(t.commerce.customers_today(c) == 0, "conference center: no booking at the weekend")
	_book(t, "conference_center", Clock.WD1)
	check.call(t.commerce.customers_today(c) == 40, "conference center: a weekday booking brings 40 delegates (%d)" % t.commerce.customers_today(c))

	# Outside guests count towards population (owner 2026-12-17, #359): 30 at the ballroom and 40 delegates.
	check.call(t.commerce.visitors_today() == 70 and t.commerce.visitors_inside(Commerce.BALLROOM_EVENING + 10) == 70, "outside guests count towards the population (%d today)" % t.commerce.visitors_today())
	check.call(t.commerce.visitors_inside(Commerce.BALLROOM_EVENING + Commerce.BALLROOM_WINDOW) == 0, "outside guests: gone when the window ends")

	# Guests and income: hotel guests of the tower fill the other half, up to 30; the fee follows the guest count.
	var g := _tower(["ballroom", "restaurant", "hotel_single"])
	_guests(g, 80)
	_book(g, "ballroom", Clock.WE)
	var gb := _room(g, "ballroom")
	var full := g.commerce.customers_today(gb)
	check.call(full > 30 and full <= 60, "ballroom: hotel guests join the outside crowd, never past 60 (%d)" % full)
	check.call(Commerce.income_for("ballroom", 30) == 10000 and Commerce.income_for("ballroom", 60) == 30000 and Commerce.income_for("ballroom", 0) == 0, "ballroom: paid per booking by guests, $10,000 at 30 and $30,000 at 60")
	check.call(Commerce.income_for("conference_center", 40) == 12000 and Commerce.income_for("conference_center", 0) == 0, "conference center: $12,000 for 40 delegates, nothing when not booked")
	var before := g.ledger.balance
	g.commerce._settle(g.floors, g.rooms, g.grid, g.tenancy, g.ledger, g.messages, 0, g.rng)
	var restaurant_loss := Commerce.booked_daily(Commerce.income_for("restaurant", 0))
	check.call(g.ledger.balance - before == Commerce.booked_daily(Commerce.income_for("ballroom", full)) + restaurant_loss, "ballroom: settlement pays the booking fee (%d)" % (g.ledger.balance - before))
	before = g.ledger.balance
	g.commerce._settle(g.floors, g.rooms, g.grid, g.tenancy, g.ledger, g.messages, 0, g.rng)
	check.call(g.ledger.balance - before == restaurant_loss, "ballroom: a day with no booking earns and costs nothing")

	# Needs: the ballroom a kitchen, the conference center a hotel.
	var bare := _tower(["ballroom", "conference_center"])
	_book(bare, "ballroom", Clock.WE)
	_book(bare, "conference_center", Clock.WD1)
	check.call(bare.commerce.customers_today(_room(bare, "ballroom")) == 0 and bare.commerce.customers_today(_room(bare, "conference_center")) == 0, "needs: with no kitchen and no hotel, neither room is booked")
	check.call(bare.rooms.service_degraded(bare.grid, _room(bare, "ballroom")) and not Bookings.needs_met("conference_center", bare.rooms), "needs: reported unmet")
	var fine := _tower(["ballroom", "fine_dining"])
	check.call(not fine.rooms.service_degraded(fine.grid, _room(fine, "ballroom")), "needs: a fine dining room is a kitchen too")
	var kneeds: Array = Catalogue.row("ballroom")["needs"]
	check.call(kneeds.size() == 1 and kneeds[0][1] == Catalogue.NEEDS_NEAR and kneeds[0][2] == 10 and kneeds[0][0].has("restaurant") and kneeds[0][0].has("fine_dining"), "needs: the ballroom needs a restaurant or fine dining room NEAR, within 10 floors")
	# Kitchen distance: 10 floors away serves, 11 floors does not.
	for gap: int in [10, 11]:
		var far := TowerSim.new(42, 100000000)
		far.floors.build_lobby(far.ledger, 0, 1, 100, 199, 2)
		for f in range(3, 15):
			far.floors.fill_span(f, 100, 199)
		assert(far.rooms.place_room(far.grid, far.floors, far.ledger, 0, Catalogue.IDS.find("ballroom"), 3, 108) == 0)
		assert(far.rooms.place_room(far.grid, far.floors, far.ledger, 0, Catalogue.IDS.find("restaurant"), 3 + gap, 108) == 0)
		check.call(far.rooms.service_degraded(far.grid, _room(far, "ballroom")) == (gap > 10), "needs: a kitchen %d floors away %s the ballroom" % [gap, "does not serve" if gap > 10 else "serves"])
	var kitchen := _tower(["ballroom", "restaurant", "hotel_single"])
	_occupy(kitchen)
	_book(kitchen, "ballroom", Clock.WE)
	check.call(kitchen.commerce.customers_today(_room(kitchen, "ballroom")) >= 30, "needs: a restaurant lets the ballroom take bookings")
	var hotel := _tower(["conference_center", "hotel_single"])
	_occupy(hotel)
	_book(hotel, "conference_center", Clock.WD2)
	check.call(hotel.commerce.customers_today(_room(hotel, "conference_center")) == 40, "needs: a hotel room lets the conference center take bookings")
	check.call(not Bookings.needs_met("conference_center", _tower(["conference_center", "restaurant"]).rooms), "needs: a restaurant is not a hotel")

	# Synergy.
	var hotel_run := [5, 100, 4]
	var restaurant_run := [5, 100, 24]
	var ballroom_src := [["ballroom", [3, 100, 32]]]
	var conf_src := [["conference_center", [3, 100, 24]]]
	check.call(Synergy.rent_percent(conf_src) == 6, "synergy: a conference center adds 6 percent to office rents")
	check.call(Synergy.rent_percent(ballroom_src) == 0, "synergy: a ballroom does not touch rents")
	check.call(Synergy.sales_percent("restaurant", restaurant_run, ballroom_src) == 6, "synergy: a ballroom adds 6 percent to a restaurant's sales within 10 floors")
	check.call(Synergy.sales_percent("restaurant", [20, 100, 24], ballroom_src) == 0, "synergy: a ballroom 17 floors away adds nothing")
	check.call(Synergy.mood_delta("hotel_single", hotel_run, ballroom_src) == 2 and Synergy.mood_delta("hotel_single", hotel_run, conf_src) == 3, "synergy: hotel mood +2 from a ballroom and +3 from a conference center")
	check.call(Synergy.mood_delta("hotel_single", hotel_run, ballroom_src + conf_src) == 5, "synergy: the two add up")
	check.call(Synergy.rent_percent(conf_src + [["metro", [1, 100, 8]]]) == 21, "synergy: the rent lift adds to the metro's, under the cap of 30")
	check.call(Synergy.demand_percent([8, 100, 8], conf_src) == 0, "synergy: a conference center does not touch condo prices")

	# Minimum hotel occupancy (owner 2026-12-17, #359, ours: 25 percent of the reachable hotel rooms hold guests).
	var occ := _tower(["ballroom", "restaurant", "hotel_single", "hotel_twin", "hotel_suite", "hotel_single"])
	_book(occ, "ballroom", Clock.WE)
	check.call(Bookings.hotel_occupancy_percent(occ.rooms, occ.people) == 0 and occ.commerce.customers_today(_room(occ, "ballroom")) == 0, "occupancy: an empty hotel takes no ballroom booking")
	var hotels: Array[int] = []
	for id in occ.rooms.room_ids():
		if occ.rooms.kind_of(id).begins_with("hotel_"):
			hotels.append(id)
	occ.people.add_person(hotels[0], People.NONE, occ.rng)
	check.call(Bookings.hotel_occupancy_percent(occ.rooms, occ.people) == 25, "occupancy: 1 of 4 rooms is 25 percent")
	_book(occ, "ballroom", Clock.WE)
	check.call(occ.commerce.customers_today(_room(occ, "ballroom")) >= 30, "occupancy: at the 25 percent minimum the ballroom is booked")
	var thin := _tower(["conference_center", "hotel_single", "hotel_single", "hotel_single", "hotel_single", "hotel_single"])
	for id in thin.rooms.room_ids():
		if thin.rooms.kind_of(id) == "hotel_single":
			thin.people.add_person(id, People.NONE, thin.rng)
			break
	_book(thin, "conference_center", Clock.WD1)
	check.call(Bookings.hotel_occupancy_percent(thin.rooms, thin.people) == 20 and thin.commerce.customers_today(_room(thin, "conference_center")) == 0, "occupancy: 1 of 5 (20 percent) is under the minimum, no conference booking")

	# The hotel district: 3 or more hotel rooms within 10 floors add 5 percent to the event room's takings.
	var near := _tower(["ballroom", "restaurant", "hotel_single", "hotel_single", "hotel_single"])
	var few := _tower(["ballroom", "restaurant", "hotel_single", "hotel_single"])
	for tw: TowerSim in [near, few]:
		_occupy(tw)
		_book(tw, "ballroom", Clock.WE)
	check.call(Bookings.district_percent(near.rooms, near.grid, _room(near, "ballroom")) == 5 and Bookings.district_percent(few.rooms, few.grid, _room(few, "ballroom")) == 0, "district: 3 hotel rooms near the ballroom give 5 percent, 2 give none")
	check.call(Bookings.district_percent(near.rooms, near.grid, _room(near, "restaurant")) == 0, "district: only event rooms earn it")
	var near_before := near.ledger.balance
	var few_before := few.ledger.balance
	near.commerce._settle(near.floors, near.rooms, near.grid, near.tenancy, near.ledger, near.messages, 0, near.rng)
	few.commerce._settle(few.floors, few.rooms, few.grid, few.tenancy, few.ledger, few.messages, 0, few.rng)
	var base_fee := Commerce.booked_daily(Commerce.income_for("ballroom", 30))
	var restaurant_loss2 := Commerce.booked_daily(Commerce.income_for("restaurant", 0))
	check.call(few.ledger.balance - few_before == base_fee + restaurant_loss2 and near.ledger.balance - near_before == Commerce.booked_daily(Commerce.income_for("ballroom", 30) * 105 / 100) + restaurant_loss2, "district: the settled takings carry the 5 percent (%d against %d)" % [near.ledger.balance - near_before, few.ledger.balance - few_before])

	# A ballroom wedding adds nothing to the cathedral requirement: the top-rank gate reads only stars, population and the cathedral.
	var gate := {"stars": 5, "population": 15000, "cathedral": false}
	check.call(not StarRules.meets_top_rank(gate) and not StarRules.TOP_RANK.has("ballroom") and StarRules.TOP_RANK.size() == 3, "wedding: no ballroom needed or counted in the top-rank gate")
	var venue := _tower(["ballroom", "restaurant", "hotel_single"])
	_occupy(venue)
	_book(venue, "ballroom", Clock.WE)
	check.call(venue.wedding.state_ints() == _tower(["ballroom"]).wedding.state_ints() and not venue.wedding.is_scheduled(), "wedding: a booked ballroom leaves the cathedral wedding at rest")

	# A fixed-seed five day run (WD1 to WD4, WE): each room trades on its own days, and a second run agrees.
	var a := _tower(["ballroom", "restaurant", "conference_center", "hotel_single"])
	var d := _tower(["ballroom", "restaurant", "conference_center", "hotel_single"])
	var conf_days: Array[int] = []
	var ball_days: Array[int] = []
	a.clock.set_to_tick(0)
	d.clock.set_to_tick(0)
	for day in Clock.DAYS_PER_QUARTER:
		var before_min := -1
		for k in DAY_TICKS:
			a.step()
			d.step()
			var minute := a.clock.minute_of_day()
			for stop: int in [Commerce.CONFERENCE_MORNING - 30, Commerce.BALLROOM_EVENING - 30]:  # the stand-in guests are swept out now and then, so the hotel is filled again before each booking
				if before_min < stop and minute >= stop:
					_guests(a, 40)
					_guests(d, 40)
			before_min = minute
		conf_days.append(a.commerce.customers_last_day(_room(a, "conference_center")))
		ball_days.append(a.commerce.customers_last_day(_room(a, "ballroom")))
	check.call(conf_days[0] > 0 and conf_days[1] > 0 and conf_days[2] > 0 and conf_days[3] > 0 and conf_days[Clock.WE] == 0, "run: the conference center trades on the weekdays only (%s)" % str(conf_days))
	check.call(ball_days[0] == 0 and ball_days[1] == 0 and ball_days[2] == 0 and ball_days[3] == 0 and ball_days[Clock.WE] >= 30, "run: the ballroom trades at the weekend only (%s)" % str(ball_days))
	check.call(a.state_hash() == d.state_hash(), "run: two runs of the seeded days agree")

	# Saves still load, with the booking days kept.
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(a.save()) and copy.state_hash() == a.state_hash(), "a tower with both rooms survives save and load")
	check.call(copy.commerce.customers_last_day(_room(copy, "ballroom")) == ball_days[Clock.WE], "save: the ballroom's last day is kept")
