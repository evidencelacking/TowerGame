extends RefCounted
## The Fourth of July (#552): the day trigger (Q3 WD1, every year), the two requirement gates and the line naming the first missing,
## the card (kind, cost, default, deadline, no-deck variant), both choices' cost and boost, the hosted rooftop double, rain and the
## boost multiplying, the once-a-year rain postponement, the queue stress window, the mood relief, determinism, and save and load.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const Fourth := preload("res://scripts/sim/fourth_of_july.gd")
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
const JULY_DAY := 2 * QUARTER_TICKS  ## Year 1, quarter 3, WD1, 05:00.
const FUNDS := 100000000
const SPAN := 12  ## Minutes: wider than the longest tick, so a target minute is never skipped.


## A lobby with floors 3 and 4 over columns 100 to 239, `kinds` placed on floor 3 from column 112 and `high` on floor 4 (the top
## floor, so a roof deck or observation deck there has open sky), stairs to floor 4, and `people` registered people (1,000 is the gate).
static func _tower(kinds: Array[String], stars: int = 3, people: int = 1000, high: Array[String] = []) -> TowerSim:
	var t := TowerSim.new(42, FUNDS)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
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


## Makes it rain all day (every period), after the day's own draw.
static func _rain(t: TowerSim) -> void:
	t.weather.load_ints([t.weather.state_ints()[0], 0, 6, 0])


static func run(check: Callable) -> void:
	_numbers(check)
	_gates(check)
	_card_and_choices(check)
	_crowd(check)
	_spaces(check)
	_rain_postpone(check)
	_refund(check)
	_stress_and_mood(check)
	_saving(check)


static func _numbers(check: Callable) -> void:
	check.call(Fourth.MIN_STARS == 3 and Fourth.MIN_POPULATION == 1000 and Fourth.HOST_COST == 50000 and Fourth.KIND == 108, "fourth: the owner's gates and cost")
	check.call(Fourth.IGNORE_PERCENT == 10 and Fourth.HOST_PERCENT == 30 and Fourth.DECK_PERCENT == 100 and Fourth.QUARTER == 3, "fourth: +10%, +30%, the rooftop double, Q3")
	check.call(Fourth.CALL_AT == 1020 and Fourth.SHOW_AT == 1260, "fourth: called at 17:00, the show at 21:00")
	var t := TowerSim.new(1, FUNDS)
	var found := false
	for def in t.events.kinds:
		found = found or def["id"] == Fourth.KIND
	check.call(found and t.commerce.fourth == t.fourth, "fourth: its card is registered and commerce reads it")


static func _gates(check: Callable) -> void:
	# Both hold: the card opens at 05:00 on Q3 WD1, nothing logged as skipped.
	var ok := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(ok, JULY_DAY - 5, 8)
	check.call(ok.events.open_count() == 1 and ok.fourth.is_announced() and _count(ok, Messages.FOURTH_SKIPPED) == 0 and _count(ok, Messages.FOURTH_NOTICE) == 1, "fourth: with both gates met the card opens at 05:00")
	check.call(MessageLog.describe(Messages.FOURTH_NOTICE, 1, 0).contains("17:00") and MessageLog.describe(Messages.FOURTH_BEGAN, 1, 0) == "Your tower hosts the fireworks at 21:00" and MessageLog.describe(Messages.FOURTH_BEGAN, 0, 0).contains("city's fireworks are tonight"), "fourth: the morning lines have words")

	# Each gate alone, with the line naming it; stars first when both fail.
	var cases: Array = [
		[_tower([] as Array[String], 2), Fourth.WHY_STARS, 3, "a tower of 3 stars"],
		[_tower([] as Array[String], 3, 999), Fourth.WHY_POPULATION, 1000, "a population of 1000"],
		[_tower([] as Array[String], 2, 10), Fourth.WHY_STARS, 3, "a tower of 3 stars"],
	]
	for entry: Array in cases:
		var t: TowerSim = entry[0]
		_run_at(t, JULY_DAY - 5, 8)
		var line := _first(t, Messages.FOURTH_SKIPPED)
		check.call(t.events.open_count() == 0 and not t.fourth.is_announced() and _count(t, Messages.FOURTH_SKIPPED) == 1 and line[2] == entry[1] and line[3] == entry[2] and t.fourth.why_skipped() == entry[1], "fourth: missing %s, no event and the log names it" % entry[3])
		check.call(MessageLog.describe(Messages.FOURTH_SKIPPED, entry[1], entry[2]) == "No Fourth of July this year: the city wants %s" % entry[3], "fourth: the line reads 'wants %s'" % entry[3])
	# The edge: 3 stars and exactly 1,000 people pass.
	var edge := _tower([] as Array[String], 3, 1000)
	_run_at(edge, JULY_DAY - 5, 8)
	check.call(edge.fourth.is_announced(), "fourth: exactly 1,000 people and 3 stars is enough")

	# Only the first weekday of the third quarter.
	for offset: Array in [[JULY_DAY + DAY_TICKS, "WD2"], [JULY_DAY + 2 * DAY_TICKS, "WD3"], [JULY_DAY + 4 * DAY_TICKS, "WE"], [QUARTER_TICKS, "Q2 WD1"], [3 * QUARTER_TICKS, "Q4 WD1"], [0, "Q1 WD1"]]:
		var other := _tower([] as Array[String])
		_run_at(other, int(offset[0]) - 5, 8)
		check.call(other.events.open_count() == 0 and _count(other, Messages.FOURTH_NOTICE) == 0 and _count(other, Messages.FOURTH_SKIPPED) == 0, "fourth: no event on %s" % str(offset[1]))
	# Every year.
	var next_year := _tower([] as Array[String])
	_run_at(next_year, JULY_DAY + 4 * QUARTER_TICKS - 5, 8)
	check.call(next_year.fourth.is_announced() and next_year.clock.year() == 2, "fourth: it comes again in year 2")


static func _card_and_choices(check: Callable) -> void:
	var t := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(t, JULY_DAY - 5, 8)
	var cards := t.events.open_events()
	var def := t.events.kind_def(Fourth.KIND)
	check.call(cards.size() == 1 and cards[0][1] == Fourth.KIND and cards[0][2] == 1 and cards[0][6] == 2, "fourth: one card, two choices, on the lobby floor")
	check.call(def.get("manual", false) and def["default"] == Fourth.CHOICE_IGNORE and def["costs"] == [0, Fourth.HOST_COST] and def["deadline_minute"] == 1020, "fourth: the kind is manual, defaults to ignore, prices the show and ends at 17:00")
	var alerts := Alerts.list(t)
	check.call(alerts.size() == 1 and alerts[0] == [Alerts.EVENT, 1, Alerts.OPEN, Fourth.KIND] and Alerts.label_of(alerts[0], t) == "Fourth of July", "fourth: the card is an alert on the lobby floor")
	check.call(t.fourth.offers_host() and not t.fourth.is_active() and t.fourth.boost_percent("restaurant", 1100) == 0 and t.fourth.level() == 0, "fourth: nothing is boosted before the call")

	# Unanswered: the card times out to ignore; at 17:00 the city's show and +10%.
	var ignored := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(ignored, JULY_DAY - 5, 8)
	var funds := ignored.ledger.balance
	_to_minute(ignored, 1000)
	check.call(not ignored.fourth.is_active() and ignored.events.open_count() == 1, "fourth: still waiting at 16:40")
	_to_minute(ignored, 1025)
	check.call(ignored.fourth.is_active() and ignored.fourth.level() == Fourth.LEVEL_CITY and ignored.events.open_count() == 0 and not ignored.fourth.hosted(), "fourth: unanswered, the card times out to the city's show")
	var f: Object = ignored.fourth
	check.call(f.boost_percent("restaurant", 1100) == 10 and f.boost_percent("retail", 1100) == 10 and f.boost_percent("fast_food", 1100) == 10 and f.boost_percent("office", 1100) == 0 and f.boost_percent("hotel_single", 1100) == 0 and f.boost_percent("observation_deck", 1100) == 0, "fourth: ignoring is +10% for food and shops only, no rooftop double")
	check.call(f.boost_percent("restaurant", 1000) == 0 and f.boost_percent("restaurant", 1380) == 0 and f.boost_percent("restaurant", 1379) == 10, "fourth: the boost runs 17:00 to the 23:00 settle")
	check.call(ignored.ledger.balance >= funds and _count(ignored, Messages.FOURTH_BEGAN) == 1 and _first(ignored, Messages.FOURTH_BEGAN)[2] == 0, "fourth: ignoring costs nothing and logs the city's show")

	# Host by command: $50,000, +30%, the observation deck doubles.
	var h := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(h, JULY_DAY - 5, 8)
	funds = h.ledger.balance
	_answer(h, Fourth.CHOICE_HOST)
	check.call(funds - h.ledger.balance == Fourth.HOST_COST and h.events.open_count() == 0, "fourth: hosting costs $50,000")
	_to_minute(h, 1025)
	check.call(h.fourth.hosted() and h.fourth.level() == Fourth.LEVEL_HOST and h.fourth.boost_percent("retail", 1100) == 30 and h.fourth.boost_percent("observation_deck", 1100) == 100 and h.fourth.boost_percent("roof_deck", 1100) == 0 and _first(h, Messages.FOURTH_BEGAN)[2] == 1, "fourth: hosted, food and shops +30% and the observation deck +100%")
	# An explicit ignore.
	var w := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(w, JULY_DAY - 5, 8)
	funds = w.ledger.balance
	_answer(w, Fourth.CHOICE_IGNORE)
	_to_minute(w, 1025)
	check.call(w.ledger.balance >= funds and w.fourth.level() == Fourth.LEVEL_CITY, "fourth: an answered ignore is free and +10%")
	# Too poor: the card stays open, and the city's show goes up at 17:00.
	var poor := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(poor, JULY_DAY - 5, 8)
	poor.ledger.balance = 1000
	var id: int = poor.events.open_events()[0][0]
	poor.enqueue(Command.make(poor.tick + 1, Command.CHOOSE_EVENT, [id, Fourth.CHOICE_HOST] as Array[int]))
	poor.step()
	check.call(poor.events.open_count() == 1 and poor.ledger.balance >= 1000, "fourth: a show you cannot afford leaves the card open")
	_to_minute(poor, 1025)
	check.call(poor.fourth.level() == Fourth.LEVEL_CITY, "fourth: and the city's show goes up at 17:00")

	# Without a deck: the card offers only ignore, says why, and refuses host.
	var bare := _tower([] as Array[String], 3, 1000)
	_run_at(bare, JULY_DAY - 5, 8)
	var bare_def := bare.events.kind_def(Fourth.KIND)
	check.call(bare.events.open_events()[0][6] == 1 and bare_def["choices"] == 1 and bare_def["labels"] == ["Ignore it"] and String(bare_def["text"]).contains("roof deck") and not bare.fourth.offers_host(), "fourth: with no deck the card offers only ignore and says why")
	check.call(MessageLog.describe(Messages.FOURTH_NOTICE, 0, 0).contains("no deck"), "fourth: the morning line says there is no deck")
	funds = bare.ledger.balance
	var bare_id: int = bare.events.open_events()[0][0]
	bare.enqueue(Command.make(bare.tick + 1, Command.CHOOSE_EVENT, [bare_id, Fourth.CHOICE_HOST] as Array[int]))
	bare.step()
	check.call(bare.events.open_count() == 1 and bare.ledger.balance >= funds, "fourth: hosting without a deck is refused and costs nothing")
	_to_minute(bare, 1025)
	check.call(bare.fourth.level() == Fourth.LEVEL_CITY, "fourth: it is the city's show")
	# Every deck kind counts; a roof deck built over does not.
	for kind: String in ["roof_deck", "garden", "pool_deck", "observation_deck"]:
		var d := _tower([] as Array[String], 3, 1000, [kind] as Array[String])
		_run_at(d, JULY_DAY - 5, 8)
		check.call(d.fourth.offers_host(), "fourth: a %s lets the tower host" % kind)
	var covered := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	covered.floors.fill_span(5, 100, 239)
	covered.rooms.place_room(covered.grid, covered.floors, covered.ledger, 0, Catalogue.IDS.find("office"), 5, 112)
	_run_at(covered, JULY_DAY - 5, 8)
	check.call(not covered.fourth.offers_host(), "fourth: a roof deck with a room built over it is not a deck")


## The outside visitors a wave of `kind` starting at `minute` draws on a WD1 before any boost or rain: the kind's own and the city's.
static func _arriving(kind: String, minute: int) -> int:
	var period := Commerce.period_of_minute(minute)
	return Commerce.visitors_for(kind, period, Clock.WD1) + Commerce.city_visitors_for(kind, period, Clock.WD1)


## The customers a shop of `kind` serves on the day (a WD1), summed over its meals: meals from 17:00 to 23:00 are boosted (when
## `percent` is above 0) and then cut by the rain, and each meal is limited to the room's seats.
static func _expected(kind: String, percent: int, cut: int) -> int:
	var total := 0
	for meal: Array in Commerce.MEALS:
		if meal[3] != kind:
			continue
		var raw := _arriving(kind, meal[0])
		var boosted: bool = percent > 0 and meal[0] >= Fourth.CALL_AT and meal[0] < Fourth.BOOST_TO
		var count := Weather.cut(NewYear.boost(raw, percent) if boosted else raw, cut)
		total += mini(count, Commerce.seats_per_meal(kind, meal[1]))
	return total


static var _day_cache: Dictionary = {}  ## Days already played by their arguments: the same day is never simulated twice (#571).


## One July day (05:00 to just before the next) in a tower with a single shop of `kind` on floor 3 and `high` on floor 4:
## the customers the shop served (or the first room of `kind` on floor 4 when there is none below), the extra visitors counted
## apart, and what the tower counted as visitors, population and stars. `choice` is -1 for no event (too few stars), else the
## card's choice, answered as soon as the card opens.
static func _day(kind: String, choice: int, rain: bool, high: Array[String]) -> Dictionary:
	var key := [kind, choice, rain, high]
	if not _day_cache.has(key):
		_day_cache[key] = _play_day(kind, choice, rain, high)
	return _day_cache[key]


static func _play_day(kind: String, choice: int, rain: bool, high: Array[String]) -> Dictionary:
	var low: Array[String] = []
	if not high.has(kind):
		low.append(kind)
	var t := _tower(low, 3 if choice >= 0 else 2, 1000, high)
	t.tick = JULY_DAY - 5
	t.clock.set_to_tick(JULY_DAY - 5)
	for _i in 8:  # past the day's start (which rolls the day's rain), before the card is read
		t.step()
	if rain:
		_rain(t)
	var shop := -1
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == kind:
			shop = id
	var answered := false
	var peak := 0
	var visitors := 0
	var population := 0
	var permanent := 0
	var extra := 0
	var counted := 0
	for _i in DAY_TICKS - 100:  # peaks are read while they stand: the settle at 23:00 clears the day's counts
		t.step()
		if choice >= 0 and not answered and t.events.open_count() == 1:
			answered = true
			t.enqueue(Command.make(t.tick + 1, Command.CHOOSE_EVENT, [t.events.open_events()[0][0], choice] as Array[int]))
		peak = maxi(peak, t.commerce.customers_today(shop))
		visitors = maxi(visitors, t.commerce.visitors_today())
		population = maxi(population, t.population())
		permanent = maxi(permanent, t.permanent_population())
		extra = maxi(extra, t.commerce.festival_today)
		counted = maxi(counted, t.fourth.extras())
	return {"customers": peak, "visitors": visitors, "population": population, "permanent": permanent, "extra": extra, "counted": counted, "stars": t.stars, "answered": answered}


static func _crowd(check: Callable) -> void:
	var deck: Array[String] = ["roof_deck"]
	var capped_somewhere := false
	for kind: String in ["restaurant", "retail"]:
		var none := _day(kind, -1, false, deck)
		var city := _day(kind, Fourth.CHOICE_IGNORE, false, deck)
		var host := _day(kind, Fourth.CHOICE_HOST, false, deck)
		check.call(host["answered"] and none["customers"] == _expected(kind, 0, 0) and none["customers"] > 0, "fourth: %s with no event serves the ordinary crowd (%d)" % [kind, none["customers"]])
		check.call(city["customers"] == _expected(kind, Fourth.IGNORE_PERCENT, 0), "fourth: %s ignored serves +10%% from 17:00 up to its seats (%d, expected %d)" % [kind, city["customers"], _expected(kind, Fourth.IGNORE_PERCENT, 0)])
		check.call(host["customers"] == _expected(kind, Fourth.HOST_PERCENT, 0), "fourth: %s hosted serves +30%% from 17:00 up to its seats (%d, expected %d)" % [kind, host["customers"], _expected(kind, Fourth.HOST_PERCENT, 0)])
		check.call(host["customers"] >= city["customers"] and city["customers"] >= none["customers"], "fourth: %s host %d, ignore %d, none %d" % [kind, host["customers"], city["customers"], none["customers"]])
		var uncapped := 0
		var seated := 0
		for meal: Array in Commerce.MEALS:
			if meal[3] == kind and meal[0] >= Fourth.CALL_AT and meal[0] < Fourth.BOOST_TO:
				var raw := _arriving(kind, meal[0])
				uncapped += NewYear.boost(raw, Fourth.HOST_PERCENT)
				seated += mini(NewYear.boost(raw, Fourth.HOST_PERCENT), Commerce.seats_per_meal(kind, meal[1]))
		capped_somewhere = capped_somewhere or uncapped > seated
		# The crowd is never counted as visitors or the stars, and the registered people are the same either way.
		var onlookers: int = Fourth.crowd_for(16, true) + Fourth.crowd_for(100, true)  # the roof deck and the 100-wide lobby
		check.call(host["visitors"] == none["visitors"] + onlookers and city["visitors"] == none["visitors"] + Fourth.crowd_for(16, false) + Fourth.crowd_for(100, false) and host["permanent"] == none["permanent"] and host["stars"] == 3, "fourth: %s crowd adds the onlookers to the visitors (%d, %d) and leaves the permanent population and stars" % [kind, host["visitors"], none["visitors"]])
		check.call(none["extra"] == 0 and host["extra"] >= host["customers"] - none["customers"] and host["extra"] > 0 and host["counted"] == host["extra"] + onlookers, "fourth: %s extras are counted apart, and by the event (%d, %d)" % [kind, host["extra"], host["counted"]])
	check.call(not capped_somewhere, "fourth: the real crowd fits the seats")

	# Rain and the show multiply: boost first, then the cut.
	var rain_only := _day("restaurant", -1, true, deck)
	var rain_show := _day("restaurant", Fourth.CHOICE_IGNORE, true, deck)
	var dry_show := _day("restaurant", Fourth.CHOICE_IGNORE, false, deck)
	var cut: int = Weather.FOOD_CUT_PERCENT
	check.call(rain_only["customers"] == _expected("restaurant", 0, cut) and rain_show["customers"] == _expected("restaurant", Fourth.IGNORE_PERCENT, cut), "fourth: rain and the city's show multiply (%d, expected %d)" % [rain_show["customers"], _expected("restaurant", Fourth.IGNORE_PERCENT, cut)])
	check.call(rain_only["customers"] < rain_show["customers"] and rain_show["customers"] < dry_show["customers"], "fourth: a rainy night beats rain alone and loses to a dry night")

	# The rooftop double: a hosted observation deck serves its outside visitors twice over from 17:00; an ignored one does not.
	var obs: Array[String] = ["observation_deck"]
	var obs_none := _day("observation_deck", -1, false, obs)
	var obs_city := _day("observation_deck", Fourth.CHOICE_IGNORE, false, obs)
	var obs_host := _day("observation_deck", Fourth.CHOICE_HOST, false, obs)
	check.call(obs_none["customers"] == _expected("observation_deck", 0, 0) and obs_city["customers"] == obs_none["customers"], "fourth: an ignored show leaves the observation deck's crowd alone (%d)" % obs_none["customers"])
	check.call(obs_host["customers"] == _expected("observation_deck", Fourth.DECK_PERCENT, 0) and obs_host["customers"] > obs_none["customers"], "fourth: hosted, the observation deck's evening crowd doubles (%d against %d)" % [obs_host["customers"], obs_none["customers"]])


## Onlookers at every public space (#561): from 20:00 on a show night each space draws a crowd scaled to its width (half for the
## city's show), in the visitor accounting, and none before 20:00, with no event or after rain closes the space.
static func _spaces(check: Callable) -> void:
	var high: Array[String] = ["roof_deck", "garden", "pool_deck", "playground", "observation_deck"]
	check.call(Fourth.crowd_for(16, true) == 12 and Fourth.crowd_for(32, true) == 24 and Fourth.crowd_for(16, false) == 6 and Fourth.crowd_for(100, true) == Fourth.CROWD_CAP, "fourth: a crowd is three quarters of the width, capped, and half for the city's show")
	var baseline := _tower([] as Array[String], 2, 1000, high)  # too few stars: no event
	_run_at(baseline, JULY_DAY - 5, 8)
	_to_minute(baseline, 1230)
	check.call(MessageLog.describe(Messages.FOURTH_TAKINGS, 40, 1).contains("onlookers"), "fourth: the takings line mentions the onlookers")
	for choice: int in [Fourth.CHOICE_HOST, Fourth.CHOICE_IGNORE]:
		var hosted: bool = choice == Fourth.CHOICE_HOST
		var t := _tower([] as Array[String], 3, 1000, high)
		_run_at(t, JULY_DAY - 5, 8)
		_answer(t, choice)
		_to_minute(t, 1150)
		check.call(t.fourth.is_active() and t.fourth.crowd_spaces(t.grid, t.floors, t.clock.minute_of_day()).is_empty(), "fourth: no onlookers before 20:00")
		_to_minute(t, 1230)
		var spaces: Array = t.fourth.crowd_spaces(t.grid, t.floors, t.clock.minute_of_day())
		var total := 0
		var kinds := {}
		for space: Array in spaces:
			total += int(space[1])
			kinds[Fourth.LOBBY_SPACE if int(space[0]) == Fourth.LOBBY_SPACE else t.rooms.kind_of(int(space[0]))] = int(space[1])
			if int(space[0]) != Fourth.LOBBY_SPACE:
				check.call(int(space[1]) == Fourth.crowd_for(int(Catalogue.field(t.rooms.kind_of(int(space[0])), "width")), hosted), "fourth: %s crowd scales to its width" % t.rooms.kind_of(int(space[0])))
		check.call(spaces.size() == 6 and kinds.has(Fourth.LOBBY_SPACE) and kinds.has("roof_deck") and kinds.has("garden") and kinds.has("pool_deck") and kinds.has("playground") and kinds.has("observation_deck"), "fourth: every public space and the lobby has a crowd (%d spaces)" % spaces.size())
		check.call(int(kinds["garden"]) > 0 and int(kinds["observation_deck"]) > int(kinds["playground"]), "fourth: the bigger deck draws the bigger crowd")
		check.call(t.commerce.visitors_today() - baseline.commerce.visitors_today() == total and t.commerce.visitors_inside(t.clock.minute_of_day()) >= total, "fourth: the onlookers are in the visitor accounting (%d of %d)" % [t.commerce.visitors_today() - baseline.commerce.visitors_today(), total])
		check.call(t.fourth.extras() >= total and t.permanent_population() == baseline.permanent_population(), "fourth: the event counts them, the permanent population is unchanged")
		check.call(t.fourth.crowd_counted(), "fourth: the view may draw the crowd once the sim has counted it")
		var loaded := TowerSim.new(1, 1000)
		check.call(loaded.load_state(t.save()) and not loaded.fourth.crowd_counted(), "fourth: a loaded save after 20:00 has counted no crowd, so the view draws none")
		if not hosted:
			continue
		# Rain shuts the outdoor spaces: only the observation deck (glazed) and the lobby keep a crowd.
		var wet := _tower([] as Array[String], 3, 1000, high)
		_run_at(wet, JULY_DAY - 5, 8)
		_answer(wet, Fourth.CHOICE_IGNORE)
		_rain(wet)
		_to_minute(wet, 1230)
		var open: Array = wet.fourth.crowd_spaces(wet.grid, wet.floors, wet.clock.minute_of_day())
		check.call(open.size() < spaces.size() and not open.is_empty(), "fourth: a rainy night closes the outdoor spaces' crowds (%d of %d)" % [open.size(), spaces.size()])


static func _rain_postpone(check: Callable) -> void:
	var deck: Array[String] = ["roof_deck"]
	# Hosted on a rainy day: called off at 17:00, once.
	var t := _tower([] as Array[String], 3, 1000, deck)
	_run_at(t, JULY_DAY - 5, 8)
	_rain(t)
	_answer(t, Fourth.CHOICE_HOST)
	var funds := t.ledger.balance
	_to_minute(t, 1025)
	check.call(t.fourth.is_postponed() and t.fourth.was_postponed() and _count(t, Messages.FOURTH_POSTPONED) == 1 and _count(t, Messages.FOURTH_BEGAN) == 0, "fourth: a rainy hosted evening is postponed and the log says so")
	check.call(MessageLog.describe(Messages.FOURTH_POSTPONED, 0, 0).contains("tomorrow"), "fourth: the postponement line has words")
	check.call(t.fourth.boost_percent("restaurant", 1100) == 0 and t.fourth.boost_percent("observation_deck", 1100) == 0, "fourth: no boost on the postponed night")
	_to_minute(t, 1265)
	check.call(t.fourth.shows() == 0, "fourth: no fireworks at 21:00 on the rained-off night")
	# The next day (WD2) it is the show, even though it rains again (asked once).
	_run_at(t, JULY_DAY + DAY_TICKS - 5, 8)
	_rain(t)
	check.call(t.fourth.is_active() and not t.fourth.is_postponed() and t.fourth.hosted() and _count(t, Messages.FOURTH_BEGAN) == 1 and _first(t, Messages.FOURTH_BEGAN)[2] == 1, "fourth: the next morning the show is on for tonight")
	_to_minute(t, 1030)
	check.call(t.fourth.boost_percent("restaurant", 1100) == 30 and t.fourth.is_active(), "fourth: tonight carries the full +30%")
	_to_minute(t, 1265)
	check.call(t.fourth.shows() == 1 and t.fourth.hosted(), "fourth: the fireworks go up at 21:00 the next night")
	check.call(_count(t, Messages.FOURTH_POSTPONED) == 1 and t.ledger.balance <= funds, "fourth: postponed once only and the $50,000 stays spent")
	_run_at(t, JULY_DAY + 2 * DAY_TICKS - 5, 8)
	check.call(not t.fourth.is_active() and t.fourth.shows() == 1, "fourth: the morning after the moved night it is over")

	# Ignoring in rain: the city's show is not moved.
	var c := _tower([] as Array[String], 3, 1000, deck)
	_run_at(c, JULY_DAY - 5, 8)
	_rain(c)
	_to_minute(c, 1025)
	check.call(not c.fourth.is_postponed() and c.fourth.level() == Fourth.LEVEL_CITY and _count(c, Messages.FOURTH_POSTPONED) == 0, "fourth: the city's show goes ahead in the rain")
	_to_minute(c, 1265)
	check.call(c.fourth.shows() == 1, "fourth: the city's fireworks go up at 21:00 in the rain")

	# A dry hosted night is not postponed, and the next year's rain may postpone again.
	var dry := _tower([] as Array[String], 3, 1000, deck)
	_run_at(dry, JULY_DAY - 5, 8)
	_answer(dry, Fourth.CHOICE_HOST)
	_to_minute(dry, 1265)
	check.call(not dry.fourth.was_postponed() and dry.fourth.shows() == 1, "fourth: a dry hosted night goes ahead")
	var year2 := _tower([] as Array[String], 3, 1000, deck)
	_run_at(year2, JULY_DAY - 5, 8)
	_rain(year2)
	_answer(year2, Fourth.CHOICE_HOST)
	_to_minute(year2, 1025)
	var used := year2.fourth.was_postponed()
	_run_at(year2, JULY_DAY + DAY_TICKS - 5, 8)  # the moved night, then the day after it
	_run_at(year2, JULY_DAY + 2 * DAY_TICKS - 5, 8)
	_run_at(year2, JULY_DAY + 4 * QUARTER_TICKS - 5, 8)
	check.call(used and not year2.fourth.was_postponed() and year2.fourth.is_announced(), "fourth: a new year's July clears the flag")
	_rain(year2)
	_answer(year2, Fourth.CHOICE_HOST)
	_to_minute(year2, 1025)
	check.call(year2.fourth.is_postponed(), "fourth: and the rain may postpone it again")


## #574: the $50,000 host fee comes back when the deck is gone at 17:00 or on the moved night.
static func _refund(check: Callable) -> void:
	var deck: Array[String] = ["roof_deck"]
	var t := _tower([] as Array[String], 3, 1000, deck)
	_run_at(t, JULY_DAY - 5, 8)
	_answer(t, Fourth.CHOICE_HOST)
	var paid := t.ledger.balance
	t.destroy_room(t.rooms.room_ids().filter(func(i: int) -> bool: return t.rooms.kind_of(i) == "roof_deck")[0])
	_to_minute(t, 1025)
	check.call(t.fourth.level() == Fourth.LEVEL_CITY and t.ledger.balance >= paid + Fourth.HOST_COST and _count(t, Messages.FOURTH_REFUND) == 1 and _first(t, Messages.FOURTH_REFUND)[2] == Fourth.HOST_COST, "fourth: a host choice with no deck at 17:00 is refunded and logged (#574)")
	check.call(MessageLog.describe(Messages.FOURTH_REFUND, Fourth.HOST_COST, 0).contains("50000"), "fourth: the refund line has words")
	# Moved night.
	var m := _tower([] as Array[String], 3, 1000, deck)
	_run_at(m, JULY_DAY - 5, 8)
	_rain(m)
	_answer(m, Fourth.CHOICE_HOST)
	_to_minute(m, 1025)
	check.call(m.fourth.is_postponed() and _count(m, Messages.FOURTH_REFUND) == 0, "fourth: hosted and rained off, no refund yet")
	m.destroy_room(m.rooms.room_ids().filter(func(i: int) -> bool: return m.rooms.kind_of(i) == "roof_deck")[0])
	_run_at(m, JULY_DAY + DAY_TICKS - 5, 8)
	check.call(m.fourth.level() == Fourth.LEVEL_CITY and not m.fourth.hosted() and _count(m, Messages.FOURTH_REFUND) == 1, "fourth: the moved night re-checks the deck, refunds and drops to the city show (#574)")


## The condo and hotel residents' mood rises one step once at 21:00 when hosted; the city's show leaves it.
static func _stress_and_mood(check: Callable) -> void:
	var stresses := {}
	for level in [0, 1, 2]:
		stresses[level] = _queued_stress(level, 1030, 1070)
	check.call(stresses[0] < stresses[1] and stresses[1] < stresses[2], "fourth: queued riders at the lobby are more stressed in the evening, more when hosted (%s)" % str(stresses))
	check.call(_queued_stress(2, 960, 1010) == _queued_stress(0, 960, 1010), "fourth: no queue stress before 17:00")
	check.call(_queued_stress(2, 1330, 1370) == _queued_stress(0, 1330, 1370), "fourth: none after 22:00")

	var host := _mood_tower()
	var city := _mood_tower()
	_answer(host, Fourth.CHOICE_HOST)
	_to_minute(host, 1250)
	_to_minute(city, 1250)
	check.call(host.fourth.shows() == 0 and _mood_sum(city) == _mood_sum(host), "fourth: nothing changes before 21:00")
	_to_minute(host, 1265)
	_to_minute(city, 1265)
	var gain := _mood_sum(host) - _mood_sum(city)
	var residents := 4
	check.call(host.fourth.shows() == 1 and city.fourth.shows() == 1 and gain == residents * Mood.STEP, "fourth: hosting lifts every condo and hotel resident one step, once (%d for %d)" % [gain, residents])
	_to_minute(host, 1300)
	_to_minute(city, 1300)
	check.call(_mood_sum(host) - _mood_sum(city) == residents * Mood.STEP, "fourth: the relief is given once")
	check.call(_outsider_mood(host) == _outsider_mood(city), "fourth: people with no condo or hotel home are left alone")


static func _mood_tower() -> TowerSim:
	var t := _tower(["condo", "hotel_single"] as Array[String], 3, 996, ["roof_deck"] as Array[String])
	var condo := -1
	var hotel := -1
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "condo":
			condo = id
		elif t.rooms.kind_of(id) == "hotel_single":
			hotel = id
	for _i in 2:
		t.people.add_person(condo, -1, t.rng)
	for _i in 2:
		t.people.add_person(hotel, -1, t.rng)
	_run_at(t, JULY_DAY - 5, 8)
	for i in t.people.count():
		t.people.set_mood(i, 50)
	return t


## The mood of the four condo and hotel residents _mood_tower makes (people 996 to 999; the tower's own sales and bookings add
## more, who arrive on their own schedule).
static func _mood_sum(t: TowerSim) -> int:
	var sum := 0
	for i in range(996, 1000):
		sum += t.people.mood_of(i)
	return sum


static func _outsider_mood(t: TowerSim) -> int:
	var sum := 0
	for i in 996:
		sum += t.people.mood_of(i)
	return sum


## Sets the tick and clock to the first tick of the day starting at `day_start` that reads `minute` or later (stepping 25 at a time).
static func _jump_to(t: TowerSim, day_start: int, minute: int) -> void:
	var at := day_start + 100
	t.clock.set_to_tick(at)
	while t.clock.minute_of_day() < minute and at < day_start + DAY_TICKS:
		at += 25
		t.clock.set_to_tick(at)
	t.tick = at


## The stress of a person who joins the lobby queue of a shaft with no car at minute `from` of the July day and is read at `to`,
## with the event at `level` (0 none, 1 city, 2 hosted: put in place at 06:20, long before).
static func _queued_stress(level: int, from: int, to: int) -> int:
	var t := _tower([] as Array[String], 3, 0)
	t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("local_shaft"), 1, 3, 190)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("office"), 3, 176)
	var office := t.grid.cell_at(3, 176)
	t.people.add_person(-1, office, t.rng)
	var shaft: int = t.rooms.shaft_ids()[0]
	_jump_to(t, JULY_DAY, from - SPAN)  # nothing happens in this tower before `from`, so the clock goes there directly (#571)
	if level > 0:
		t.fourth.load_ints([Fourth.ACTIVE, 0, level, 0, 0, 0, 0, 0, 1, 0, 1])
	_to_minute(t, from)
	t.rooms.join_queue(t.people.id_at(0), shaft, 1, 3)
	_to_minute(t, to)
	return t.people.stress_of(0)


static func _saving(check: Callable) -> void:
	# Saved while announced and while on: the same tower, the same future.
	var t := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(t, JULY_DAY - 5, 8)
	var loaded := TowerSim.new(0, FUNDS)
	check.call(loaded.load_state(t.save()) and loaded.state_hash() == t.state_hash() and loaded.fourth.is_announced() and loaded.fourth.offers_host(), "fourth: a save while announced loads as the same tower")
	_answer(t, Fourth.CHOICE_HOST)
	_answer(loaded, Fourth.CHOICE_HOST)
	_to_minute(t, 1265)
	_to_minute(loaded, 1265)
	check.call(t.fourth.is_active() and t.fourth.shows() == 1 and loaded.state_hash() == t.state_hash(), "fourth: the loaded tower and the original reach 21:00 alike")
	var again := TowerSim.new(0, FUNDS)
	check.call(again.load_state(t.save()) and again.state_hash() == t.state_hash() and again.fourth.level() == Fourth.LEVEL_HOST and again.fourth.shows() == 1, "fourth: a save on the night keeps the show")
	# A save while postponed.
	var rained := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(rained, JULY_DAY - 5, 8)
	_rain(rained)
	_answer(rained, Fourth.CHOICE_HOST)
	_to_minute(rained, 1025)
	var back := TowerSim.new(0, FUNDS)
	check.call(back.load_state(rained.save()) and back.fourth.is_postponed() and back.state_hash() == rained.state_hash(), "fourth: a save on the rained-off night keeps the postponement")
	# Determinism: two identical towers give one hash all day.
	var a := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	var b := _tower([] as Array[String], 3, 1000, ["roof_deck"] as Array[String])
	_run_at(a, JULY_DAY - 5, 2400)
	_run_at(b, JULY_DAY - 5, 2400)
	check.call(a.state_hash() == b.state_hash() and a.fourth.is_active(), "fourth: two identical towers stay identical through the day")
	var bad := t.save()
	bad["fourth"] = [1, 2, 3]
	check.call(not TowerSim.new(0, 1).load_state(bad), "fourth: a damaged block is refused")
	var gone := t.save()
	gone.erase("fourth")
	check.call(not TowerSim.new(0, 1).load_state(gone), "fourth: a save without the block is refused")
	check.call(Fourth.valid_ints(Fourth.rest_ints()) and Fourth.rest_ints().size() == Fourth.INTS, "fourth: the rest ints are valid")
	check.call(TowerSim.new(5, 1000000).fourth.hash_ints().is_empty(), "fourth: a tower that never had one hashes as before")

	# Migration from version 62.
	var old := TowerSim.new(5, 1000000).save()
	old.erase("fourth")
	old["version"] = 62
	var moved := Migration.upgrade_step(62, old)
	check.call(int(moved["version"]) == 63 and moved["fourth"] == Fourth.rest_ints(), "fourth: the 62 to 63 step adds the block at rest")
	var migrated := TowerSim.new(0, 1)
	check.call(migrated.load_state(old) and migrated.fourth.state_ints() == Fourth.rest_ints() and migrated.fourth.hash_ints().is_empty(), "fourth: a version 62 save loads with no Fourth of July held")
