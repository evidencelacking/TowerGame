extends RefCounted
## Thanksgiving Day parade (#542): the four requirement gates and the line naming the first one missing, the card (kind, cost,
## default, deadline), both choices' cost and boost, the floors 1 to 3 limit, rain and the boost multiplying, the queue stress window,
## the mood relief, the fly-past keeping its own day, determinism, and save and load.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const Parade := preload("res://scripts/sim/parade.gd")
const NewYear := preload("res://scripts/sim/new_year.gd")
const Commerce := preload("res://scripts/sim/commerce.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Alerts := preload("res://scripts/sim/alerts.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Mood := preload("res://scripts/sim/mood.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")

const DAY_TICKS := 2550
const QUARTER_TICKS := 5 * DAY_TICKS  ## A quarter is 5 days (#586)
const PARADE_DAY := 3 * QUARTER_TICKS + DAY_TICKS  ## Year 1, quarter 4, WD2, 05:00.
const FUNDS := 100000000
const SPAN := 12  ## Minutes: wider than the longest tick, so a target minute is never skipped.


## A lobby (100 to `lobby_to`) with floors 3 and 4 over columns 100 to 239, `kinds` placed on floor 3 from column 112 and `high`
## on floor 4, stairs up to floor 4, and `people` registered people (800 is the population gate; they live outside the tower).
static func _tower(kinds: Array[String], stars: int = 3, lobby_to: int = 199, people: int = 800, high: Array[String] = []) -> TowerSim:
	var t := TowerSim.new(42, FUNDS)
	t.floors.build_lobby(t.ledger, 0, 1, 100, lobby_to, 2)
	t.floors.fill_span(3, 100, 239)
	t.floors.fill_span(4, 100, 239)
	t.stars = stars
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 3, 108)
	var x := 112
	for kind in kinds:
		t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 3, x)
		x += int(Catalogue.field(kind, "width"))
	x = 112
	for kind in high:
		t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 4, x)
		x += int(Catalogue.field(kind, "width"))
	for _i in people:
		t.people.add_person(-1, -1, t.rng)
	return t


## `n` food and shop rooms, alternating fast food and retail.
static func _shops(n: int = 6) -> Array[String]:
	var kinds: Array[String] = []
	for i in n:
		kinds.append("fast_food" if i % 2 == 0 else "retail")
	return kinds


## Puts the clock at tick `at` and steps `steps` ticks.
static func _run_at(t: TowerSim, at: int, steps: int = 30) -> void:
	t.tick = at
	t.clock.set_to_tick(at)
	for _i in steps:
		t.step()


## Steps (at least once) until the clock reads `minute` or up to SPAN minutes past it, at most a day and a bit of ticks.
static func _to_minute(t: TowerSim, minute: int) -> void:
	var guard := 0
	t.step()
	while (t.clock.minute_of_day() - minute + 1440) % 1440 >= SPAN and guard < DAY_TICKS + 200:
		t.step()
		guard += 1


static func _count(t: TowerSim, code: int) -> int:
	var n := 0
	for i in t.messages.count():
		if t.messages.entry(i)[1] == code:
			n += 1
	return n


static func _first(t: TowerSim, code: int) -> Array:
	for i in t.messages.count():
		if t.messages.entry(i)[1] == code:
			return t.messages.entry(i)
	return []


static func _answer(t: TowerSim, choice: int) -> void:
	var id: int = t.events.open_events()[0][0]
	t.enqueue(Command.make(t.tick + 1, Command.CHOOSE_EVENT, [id, choice] as Array[int]))
	t.step()
	t.step()


static func run(check: Callable) -> void:
	_numbers(check)
	_gates(check)
	_card_and_choices(check)
	_crowd(check)
	_stress_and_mood(check)
	_saving(check)


static func _numbers(check: Callable) -> void:
	check.call(Parade.MIN_STARS == 3 and Parade.MIN_LOBBY == 64 and Parade.MIN_SHOPS == 6 and Parade.MIN_POPULATION == 800, "parade: the owner's four requirements")
	check.call(Parade.SPONSOR_COST == 40000 and Parade.WATCH_PERCENT == 20 and Parade.SPONSOR_PERCENT == 45 and Parade.KIND == 107, "parade: the owner's cost and boosts")
	check.call(Parade.PARADE_FROM == 540 and Parade.PARADE_TO == 720 and Parade.FIRST_FLOOR == 1 and Parade.LAST_FLOOR == 3, "parade: 09:00 to 12:00, floors 1 to 3")
	check.call(not Parade.on_street_floor(0) and Parade.on_street_floor(1) and Parade.on_street_floor(3) and not Parade.on_street_floor(4), "parade: only floors 1 to 3 see it")
	var t := TowerSim.new(1, FUNDS)
	var found := false
	for def in t.events.kinds:
		found = found or def["id"] == Parade.KIND
	check.call(found and t.commerce.parade == t.parade, "parade: its card is registered and commerce reads it")


static func _gates(check: Callable) -> void:
	# All four hold: the card opens at 05:00, nothing logged as skipped.
	var ok := _tower(_shops())
	_run_at(ok, PARADE_DAY - 5, 8)
	check.call(ok.events.open_count() == 1 and ok.parade.is_announced() and _count(ok, Messages.PARADE_SKIPPED) == 0 and _count(ok, Messages.PARADE_NOTICE) == 1, "parade: with every requirement met the card opens at 05:00")
	check.call(MessageLog.describe(Messages.PARADE_NOTICE, 0, 0).contains("09:00"), "parade: the notice has words")

	# Each requirement alone, with the line naming it.
	var cases: Array = [
		[_tower(_shops(), 2), Parade.WHY_STARS, 3, "a tower of 3 stars"],
		[_tower(_shops(), 3, 162), Parade.WHY_LOBBY, 64, "a ground lobby 64 wide"],
		[_tower(_shops(5)), Parade.WHY_SHOPS, 6, "6 food or shop rooms on floors 1 to 3"],
		[_tower(_shops(), 3, 199, 799), Parade.WHY_POPULATION, 800, "a population of 800"],
	]
	for entry: Array in cases:
		var t: TowerSim = entry[0]
		_run_at(t, PARADE_DAY - 5, 8)
		var line := _first(t, Messages.PARADE_SKIPPED)
		check.call(t.events.open_count() == 0 and not t.parade.is_announced() and _count(t, Messages.PARADE_SKIPPED) == 1 and line[2] == entry[1] and line[3] == entry[2] and t.parade.why_skipped() == entry[1], "parade: missing %s, no parade and the log names it" % entry[3])
		check.call(MessageLog.describe(Messages.PARADE_SKIPPED, entry[1], entry[2]) == "No parade this year: the city wants %s" % entry[3], "parade: the line reads 'wants %s'" % entry[3])
	# Boundaries: a lobby exactly 64 wide passes, 63 does not (800 people is exactly enough, above).
	var edge := _tower(_shops(), 3, 163)
	_run_at(edge, PARADE_DAY - 5, 8)
	check.call(edge.events.open_count() == 1 and Parade.lobby_width(edge.floors) == 64, "parade: a lobby exactly 64 wide is enough")
	check.call(Parade.lobby_width(_tower(_shops(), 3, 162).floors) == 63, "parade: a lobby 63 wide is not")

	# Floors 1 to 3 only: a shop on floor 4 does not count toward the six.
	var high := _tower(_shops(5), 3, 199, 800, ["fast_food"] as Array[String])
	_run_at(high, PARADE_DAY - 5, 8)
	check.call(high.parade.shop_rooms(high.grid) == 5 and high.events.open_count() == 0 and _first(high, Messages.PARADE_SKIPPED)[2] == Parade.WHY_SHOPS, "parade: a shop on floor 4 does not count toward the six")
	check.call(ok.parade.shop_rooms(ok.grid) == 6, "parade: six shops on floor 3 count")

	# First missing wins: everything missing names the stars; then the lobby; then the shops.
	var none := _tower(_shops(2), 1, 150, 10)
	_run_at(none, PARADE_DAY - 5, 8)
	check.call(_first(none, Messages.PARADE_SKIPPED)[2] == Parade.WHY_STARS, "parade: with everything missing the line names the first requirement, the stars")
	var two := _tower(_shops(2), 3, 150, 10)
	_run_at(two, PARADE_DAY - 5, 8)
	check.call(_first(two, Messages.PARADE_SKIPPED)[2] == Parade.WHY_LOBBY, "parade: then the lobby")
	var three := _tower(_shops(2), 3, 199, 10)
	_run_at(three, PARADE_DAY - 5, 8)
	check.call(_first(three, Messages.PARADE_SKIPPED)[2] == Parade.WHY_SHOPS, "parade: then the shops")

	# Only the second weekday of the fourth quarter.
	for at: int in [3 * QUARTER_TICKS, 3 * QUARTER_TICKS + 2 * DAY_TICKS, 3 * QUARTER_TICKS + 4 * DAY_TICKS, 2 * QUARTER_TICKS + DAY_TICKS, QUARTER_TICKS + DAY_TICKS]:
		var other := _tower(_shops())
		_run_at(other, at - 5, 8)
		check.call(other.events.open_count() == 0 and _count(other, Messages.PARADE_SKIPPED) == 0 and not other.parade.is_announced(), "parade: tick %d is not Q4 WD2, nothing happens" % at)
	# Every year.
	var next_year := _tower(_shops())
	_run_at(next_year, 4 * QUARTER_TICKS + PARADE_DAY - 5, 8)
	check.call(next_year.clock.year() == 2 and next_year.events.open_count() == 1, "parade: the next year has one too")

	# The fly-past keeps its own day: a Q4 weekend night. The parade day (WD2) is never a fly-past night.
	var fly := _tower(_shops())
	var parade_day_flypast := false
	var weekend_flypast := false
	for minute_tick in range(0, DAY_TICKS, 25):
		fly.clock.set_to_tick(PARADE_DAY + minute_tick)
		parade_day_flypast = parade_day_flypast or Weather.flypast_now(fly.clock)
		fly.clock.set_to_tick(PARADE_DAY + (Clock.WE - Clock.WD2) * DAY_TICKS + minute_tick)
		weekend_flypast = weekend_flypast or Weather.flypast_now(fly.clock)
	check.call(not parade_day_flypast and weekend_flypast, "parade: the fly-past keeps its Q4 weekend night, the parade has the WD2")


static func _card_and_choices(check: Callable) -> void:
	var t := _tower(_shops())
	_run_at(t, PARADE_DAY - 5, 8)
	var cards := t.events.open_events()
	var def := t.events.kind_def(Parade.KIND)
	check.call(cards.size() == 1 and cards[0][1] == Parade.KIND and cards[0][2] == 1, "parade: one card, on the lobby floor")
	check.call(def.get("manual", false) and def["default"] == Parade.CHOICE_WATCH and def["costs"] == [0, Parade.SPONSOR_COST] and def["choices"] == 2 and def["deadline_minute"] == 540, "parade: the kind is manual, defaults to watch, prices the float and ends at 09:00")
	var alerts := Alerts.list(t)
	check.call(alerts.size() == 1 and alerts[0] == [Alerts.EVENT, 1, Alerts.OPEN, Parade.KIND] and Alerts.label_of(alerts[0], t) == "Thanksgiving parade", "parade: the card is an alert on the lobby floor")
	check.call(not t.parade.is_active() and t.parade.boost_percent("fast_food") == 0 and t.parade.level() == 0, "parade: nothing is boosted before 09:00")

	# Unanswered: the card times out to watch, the parade steps off at 09:00 with +20%.
	var watched := _tower(_shops())
	_run_at(watched, PARADE_DAY - 5, 8)
	var funds := watched.ledger.balance
	_to_minute(watched, 530)
	check.call(not watched.parade.is_active() and watched.events.open_count() == 1, "parade: still waiting at 08:50")
	_to_minute(watched, 545)
	check.call(watched.parade.is_active() and watched.parade.level() == Parade.LEVEL_WATCH and watched.events.open_count() == 0, "parade: unanswered, the card times out and the parade steps off")
	check.call(watched.parade.boost_percent("fast_food") == 20 and watched.parade.boost_percent("retail") == 20 and watched.parade.boost_percent("restaurant") == 20 and watched.parade.boost_percent("office") == 0 and watched.parade.boost_percent("hotel_single") == 0, "parade: watching is +20% for food and shops only")
	check.call(watched.ledger.balance >= funds and _count(watched, Messages.PARADE_BEGAN) == 1 and _first(watched, Messages.PARADE_BEGAN)[2] == 0 and not watched.parade.sponsored(), "parade: watching costs nothing")
	check.call(watched.parade.is_passing() and watched.parade.progress() >= 0 and watched.parade.progress() < 100, "parade: it is on the street at 09:00")
	_to_minute(watched, 725)
	check.call(watched.parade.is_active() and not watched.parade.is_passing() and watched.parade.progress() == -1 and watched.parade.boost_percent("fast_food") == 20, "parade: the procession is gone by 12:00, the boost lasts the day")
	_run_at(watched, PARADE_DAY + DAY_TICKS - 5, 30)
	check.call(not watched.parade.is_active() and watched.parade.boost_percent("fast_food") == 0 and watched.parade.held() == 1, "parade: the next morning it is over")

	# Sponsor by command: $40,000, +45%, its own float.
	var s := _tower(_shops())
	_run_at(s, PARADE_DAY - 5, 8)
	funds = s.ledger.balance
	_answer(s, Parade.CHOICE_SPONSOR)
	check.call(funds - s.ledger.balance == Parade.SPONSOR_COST and s.events.open_count() == 0, "parade: sponsoring costs $40,000")
	_to_minute(s, 545)
	check.call(s.parade.sponsored() and s.parade.level() == Parade.LEVEL_SPONSOR and s.parade.boost_percent("retail") == 45 and s.parade.boost_percent("fast_food") == 45 and _first(s, Messages.PARADE_BEGAN)[2] == 1, "parade: sponsored, food and shops get +45%")
	# An explicit watch.
	var w := _tower(_shops())
	_run_at(w, PARADE_DAY - 5, 8)
	funds = w.ledger.balance
	_answer(w, Parade.CHOICE_WATCH)
	_to_minute(w, 545)
	check.call(w.ledger.balance >= funds and w.parade.level() == Parade.LEVEL_WATCH, "parade: an answered watch is free and +20%")
	# Too poor: the card stays open, and the parade still passes as a watch.
	var poor := _tower(_shops())
	_run_at(poor, PARADE_DAY - 5, 8)
	poor.ledger.balance = 1000
	var id: int = poor.events.open_events()[0][0]
	poor.enqueue(Command.make(poor.tick + 1, Command.CHOOSE_EVENT, [id, Parade.CHOICE_SPONSOR] as Array[int]))
	poor.step()
	check.call(poor.events.open_count() == 1, "parade: a float you cannot afford leaves the card open")
	_to_minute(poor, 545)
	check.call(poor.parade.level() == Parade.LEVEL_WATCH, "parade: and it passes as a watch at 09:00")


## The customers a shop of `kind` serves on a parade day (a weekday), summed over its meals: meals from 09:00 are boosted (when
## `percent` is above 0) and then cut by the rain, and each meal is limited to the room's seats.
static func _expected(kind: String, percent: int, cut: int) -> int:
	var total := 0
	for meal: Array in Commerce.MEALS:
		if meal[3] != kind:
			continue
		var raw := Commerce.visitors_for(kind, Commerce.period_of_minute(meal[0]), Clock.WD2)
		var boosted: bool = percent > 0 and meal[0] >= Parade.PARADE_FROM
		var count := Weather.cut(NewYear.boost(raw, percent) if boosted else raw, cut)
		total += mini(count, Commerce.seats_per_meal(kind, meal[1]))
	return total


static var _day_cache: Dictionary = {}  ## Days already played by their arguments: the same day is never simulated twice (#571).


## One parade day (05:00 to the settle) in a tower with a single shop of `kind` on floor 3 (and `high` on floor 4): the customers
## the shop served, the extra visitors counted apart, and what the tower counted as visitors, population and stars. `choice` is -1
## for no parade (the tower has too few people), else the card's choice, answered as soon as the card opens.
static func _day(kind: String, choice: int, rain: bool, high: Array[String] = []) -> Dictionary:
	var key := [kind, choice, rain, high]
	if not _day_cache.has(key):
		_day_cache[key] = _play_day(kind, choice, rain, high)
	return _day_cache[key]


static func _play_day(kind: String, choice: int, rain: bool, high: Array[String]) -> Dictionary:
	var kinds: Array[String] = [kind]
	for _i in 5:
		kinds.append("retail" if kind != "retail" else "fast_food")  # the six the parade wants; another kind, so the counts for `kind` stay its own
	var t := _tower(kinds, 3 if choice >= 0 else 2, 199, 800, high)
	t.tick = PARADE_DAY - 5
	t.clock.set_to_tick(PARADE_DAY - 5)
	for _i in 8:  # past the day's start (which rolls the day's rain), before the card is read
		t.step()
	if rain:
		t.weather.load_ints([t.weather.state_ints()[0], 0, 6, 0])
	var shop := -1
	var upper := -1
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == kind:
			if t.grid.run_of(id)[0] == 3 and shop == -1:  # the first of the kind on floor 3
				shop = id
			elif t.grid.run_of(id)[0] == 4:
				upper = id
	var answered := false
	var peak := 0
	var peak_upper := 0
	var visitors := 0
	var population := 0
	var permanent := 0
	var extra := 0
	for _i in DAY_TICKS - 100:  # peaks are read while they stand: the settle at 23:00 clears the day's counts
		t.step()
		if choice >= 0 and not answered and t.events.open_count() == 1:
			answered = true
			t.enqueue(Command.make(t.tick + 1, Command.CHOOSE_EVENT, [t.events.open_events()[0][0], choice] as Array[int]))
		peak = maxi(peak, t.commerce.customers_today(shop))
		if upper != -1:
			peak_upper = maxi(peak_upper, t.commerce.customers_today(upper))
		visitors = maxi(visitors, t.commerce.visitors_today())
		population = maxi(population, t.population())
		permanent = maxi(permanent, t.permanent_population())
		extra = maxi(extra, t.commerce.festival_today)
	return {"customers": peak, "upper": peak_upper, "visitors": visitors, "population": population, "permanent": permanent, "extra": extra, "stars": t.stars, "answered": answered}


static func _crowd(check: Callable) -> void:
	var capped_somewhere := false
	for kind: String in ["fast_food", "restaurant", "retail"]:
		var none := _day(kind, -1, false)
		var watch := _day(kind, Parade.CHOICE_WATCH, false)
		var sponsor := _day(kind, Parade.CHOICE_SPONSOR, false)
		check.call(sponsor["answered"] and none["customers"] == _expected(kind, 0, 0) and none["customers"] > 0, "parade: %s with no parade serves the ordinary crowd (%d)" % [kind, none["customers"]])
		check.call(watch["customers"] == _expected(kind, Parade.WATCH_PERCENT, 0), "parade: %s watched serves +20%% from 09:00 up to its seats (%d, expected %d)" % [kind, watch["customers"], _expected(kind, Parade.WATCH_PERCENT, 0)])
		check.call(sponsor["customers"] == _expected(kind, Parade.SPONSOR_PERCENT, 0), "parade: %s sponsored serves +45%% from 09:00 up to its seats (%d, expected %d)" % [kind, sponsor["customers"], _expected(kind, Parade.SPONSOR_PERCENT, 0)])
		check.call(sponsor["customers"] >= watch["customers"] and watch["customers"] >= none["customers"], "parade: %s sponsor %d, watch %d, none %d" % [kind, sponsor["customers"], watch["customers"], none["customers"]])
		var uncapped := 0
		var seated := 0
		for meal: Array in Commerce.MEALS:
			if meal[3] == kind and meal[0] >= Parade.PARADE_FROM:
				var raw := Commerce.visitors_for(kind, Commerce.period_of_minute(meal[0]), Clock.WD2)
				uncapped += NewYear.boost(raw, Parade.SPONSOR_PERCENT)
				seated += mini(NewYear.boost(raw, Parade.SPONSOR_PERCENT), Commerce.seats_per_meal(kind, meal[1]))
		capped_somewhere = capped_somewhere or uncapped > seated
		# The crowd is never counted as visitors or the stars, and the registered people are the same either way.
		check.call(sponsor["visitors"] == none["visitors"] and sponsor["population"] == none["population"] and sponsor["permanent"] == none["permanent"] and sponsor["stars"] == 3, "parade: %s crowd leaves visitors, population and stars as they were" % kind)
		check.call(none["extra"] == 0 and sponsor["extra"] >= sponsor["customers"] - none["customers"] and sponsor["extra"] > 0, "parade: %s extras are counted apart (%d)" % [kind, sponsor["extra"]])
	check.call(not capped_somewhere, "parade: the real crowd fits the seats")
	var fast_none := _day("fast_food", -1, false)
	var fast_sponsor := _day("fast_food", Parade.CHOICE_SPONSOR, false)
	check.call(fast_sponsor["customers"] > fast_none["customers"], "parade: sponsoring brings more customers than none (%d against %d)" % [fast_sponsor["customers"], fast_none["customers"]])

	# Rain and the parade multiply: boost first, then the cut.
	var rain_only := _day("fast_food", -1, true)
	var rain_parade := _day("fast_food", Parade.CHOICE_SPONSOR, true)
	var dry_parade := _day("fast_food", Parade.CHOICE_SPONSOR, false)
	var cut: int = Weather.FOOD_CUT_PERCENT
	check.call(rain_only["customers"] == _expected("fast_food", 0, cut) and rain_parade["customers"] == _expected("fast_food", Parade.SPONSOR_PERCENT, cut), "parade: rain and a parade multiply (%d, expected %d)" % [rain_parade["customers"], _expected("fast_food", Parade.SPONSOR_PERCENT, cut)])
	check.call(rain_only["customers"] < rain_parade["customers"] and rain_parade["customers"] < dry_parade["customers"], "parade: a rainy parade beats rain alone and loses to a dry parade")

	# Floors 1 to 3 only: a shop of the same kind on floor 4 serves the ordinary crowd.
	var plain := _day("fast_food", -1, false, ["fast_food"] as Array[String])
	var both := _day("fast_food", Parade.CHOICE_SPONSOR, false, ["fast_food"] as Array[String])
	check.call(both["upper"] == plain["upper"] and both["upper"] > 0 and both["customers"] > plain["customers"], "parade: the floor 4 shop gets no boost (%d as ever, floor 3 has %d against %d)" % [both["upper"], both["customers"], plain["customers"]])


static func _stress_and_mood(check: Callable) -> void:
	# The crowd loads the ground-floor queue from 09:00 to 12:00 only, more when sponsored.
	var stresses := {}
	for level in [0, 1, 2]:
		stresses[level] = _queued_stress(level, 535, 575)
	check.call(stresses[0] < stresses[1] and stresses[1] < stresses[2], "parade: queued riders at the lobby are more stressed in the parade, more when sponsored (%s)" % str(stresses))
	check.call(_queued_stress(2, 470, 520) == _queued_stress(0, 470, 520), "parade: no queue stress before 09:00")
	check.call(_queued_stress(2, 725, 765) == _queued_stress(0, 725, 765), "parade: none after 12:00")

	# Sponsoring: every resident's mood rises one step, once; watching leaves it.
	var s := _tower(_shops())
	var w := _tower(_shops())
	for t: TowerSim in [s, w]:
		_run_at(t, PARADE_DAY - 5, 8)
		for i in t.people.count():
			t.people.set_mood(i, 50)
	_answer(s, Parade.CHOICE_SPONSOR)
	var sum_s := 0
	var sum_w := 0
	_to_minute(s, 545)
	_to_minute(w, 545)
	for i in s.people.count():
		sum_s += s.people.mood_of(i)
		sum_w += w.people.mood_of(i)
	check.call(sum_s - sum_w == s.people.count() * Mood.STEP and s.people.count() == 800, "parade: sponsoring lifts every resident's mood one step (%d against %d)" % [sum_s, sum_w])


## Sets the tick and clock to the first tick of the day starting at `day_start` that reads `minute` or later (stepping 25 at a time).
static func _jump_to(t: TowerSim, day_start: int, minute: int) -> void:
	var at := day_start + 100
	t.clock.set_to_tick(at)
	while t.clock.minute_of_day() < minute and at < day_start + DAY_TICKS:
		at += 25
		t.clock.set_to_tick(at)
	t.tick = at


## The stress of a person who joins the lobby queue of a shaft with no car at minute `from` of the parade day and is read at `to`,
## with the parade at `level` (0 none, 1 watch, 2 sponsor: put in place at 06:20, long before).
static func _queued_stress(level: int, from: int, to: int) -> int:
	var t := _tower([] as Array[String], 3, 199, 0)
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 3, 190)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 176)
	var office := t.grid.cell_at(3, 176)
	t.people.add_person(-1, office, t.rng)
	var shaft: int = t.rooms.shaft_ids()[0]
	_jump_to(t, PARADE_DAY, from - SPAN)  # nothing happens in this tower before `from`, so the clock goes there directly (#571)
	if level > 0:
		t.parade.load_ints([Parade.ACTIVE, 0, level, 0, 0, 1])
	_to_minute(t, from)
	t.rooms.join_queue(t.people.id_at(0), shaft, 1, 3)
	_to_minute(t, to)
	return t.people.stress_of(0)


static func _saving(check: Callable) -> void:
	# Saved while announced and while on: the same tower, the same future.
	var t := _tower(_shops())
	_run_at(t, PARADE_DAY - 5, 8)
	var loaded := TowerSim.new(0, FUNDS)
	check.call(loaded.load_state(t.save()) and loaded.state_hash() == t.state_hash() and loaded.parade.is_announced(), "parade: a save while announced loads as the same tower")
	_answer(t, Parade.CHOICE_SPONSOR)
	_answer(loaded, Parade.CHOICE_SPONSOR)
	_to_minute(t, 545)
	_to_minute(loaded, 545)
	check.call(t.parade.is_active() and loaded.state_hash() == t.state_hash(), "parade: the loaded tower and the original reach 09:00 alike")
	var again := TowerSim.new(0, FUNDS)
	check.call(again.load_state(t.save()) and again.state_hash() == t.state_hash() and again.parade.level() == Parade.LEVEL_SPONSOR, "parade: a save on the parade day keeps the float")
	# Determinism: two identical towers give one hash all day.
	var a := _tower(_shops())
	var b := _tower(_shops())
	_run_at(a, PARADE_DAY - 5, 900)
	_run_at(b, PARADE_DAY - 5, 900)
	check.call(a.state_hash() == b.state_hash() and a.parade.is_active(), "parade: two identical towers stay identical through the parade")
	var bad := t.save()
	bad["parade"] = [1, 2, 3]
	check.call(not TowerSim.new(0, 1).load_state(bad), "parade: a damaged parade block is refused")
	var gone := t.save()
	gone.erase("parade")
	check.call(not TowerSim.new(0, 1).load_state(gone), "parade: a save without the block is refused")
	check.call(Parade.valid_ints(Parade.rest_ints()) and Parade.rest_ints().size() == Parade.INTS, "parade: the rest ints are valid")
	check.call(TowerSim.new(5, 1000000).parade.hash_ints().is_empty(), "parade: a tower that never had one hashes as before")

	# Migration from version 61.
	var old := TowerSim.new(5, 1000000).save()
	old.erase("parade")
	old["version"] = 61
	var moved := Migration.upgrade_step(61, old)
	check.call(int(moved["version"]) == 62 and moved["parade"] == Parade.rest_ints(), "parade: the 61 to 62 step adds the block at rest")
	var migrated := TowerSim.new(0, 1)
	check.call(migrated.load_state(old) and migrated.parade.state_ints() == Parade.rest_ints() and migrated.parade.hash_ints().is_empty(), "parade: a version 61 save loads with no parade held")
