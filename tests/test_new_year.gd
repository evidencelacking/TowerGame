extends RefCounted
## New Year's Eve (#541): the trigger and its three requirements (and the line naming the first one missing), the full house and
## the +50% premium, the guests asking and the ones turned away, the demand messages, the 07:00 rush on housekeeping, the food
## window, the grade penalty threshold and its reason, the midnight volley count, determinism, and save and load.

const TowerSim := preload("res://scripts/sim/tower.gd")
const NewYear := preload("res://scripts/sim/new_year.gd")
const Hotel := preload("res://scripts/sim/hotel.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Demands := preload("res://scripts/sim/demands.gd")
const Complaints := preload("res://scripts/sim/complaints.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")

const DAY_TICKS := 2550
const QUARTER_TICKS := 3 * DAY_TICKS
const NYE_START := 3 * QUARTER_TICKS + 2 * DAY_TICKS  ## Year 1, quarter 4, WE, 05:00.
const FUNDS := 100000000
const SPAN := 12  ## Minutes: wider than the longest tick (a night tick is about 3), so a target minute is never skipped.


## A lobby and floor 3 over columns 100 to 199 with `rooms` singles from column 112 and `extra` kinds after them, stairs up.
static func _tower(rooms: int, extra: Array[String], stars: int = 3) -> TowerSim:
	var t := TowerSim.new(42, FUNDS)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	t.floors.fill_span(3, 100, 199)
	t.stars = stars
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	var x := 112
	for _i in rooms:
		t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("hotel_single"), 3, x)
		x += 4
	for kind in extra:
		t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(kind), 3, x)
		x += int(Catalogue.field(kind, "width"))
	return t


static func _full() -> TowerSim:
	return _tower(10, ["restaurant"] as Array[String])


static func _hotel_ids(t: TowerSim) -> Array[int]:
	var found: Array[int] = []
	for id in t.rooms.room_ids():
		if t.hotel.is_hotel(id):
			found.append(id)
	return found


## Puts the clock at tick `at` and steps `steps` ticks.
static func _run_at(t: TowerSim, at: int, steps: int) -> void:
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


## _to_minute, returning the most extra (festival-kind) customers seen on the way: the settle at 23:00 clears the day's count.
static func _to_minute_peak(t: TowerSim, minute: int) -> int:
	var guard := 0
	var peak := 0
	t.step()
	while (t.clock.minute_of_day() - minute + 1440) % 1440 >= SPAN and guard < DAY_TICKS + 200:
		t.step()
		peak = maxi(peak, t.commerce.festival_today)
		guard += 1
	return peak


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


## Steps from 05:00 on New Year's Eve until the clock reads `minute` (minutes below 300 are after midnight).
static func _eve_to(t: TowerSim, minute: int) -> void:
	_run_at(t, NYE_START - 5, 8)
	_to_minute(t, minute)


## Marks a hotel room dirty before the night, as if its last guests had left and nobody had cleaned it.
static func _dirty(t: TowerSim, room: int) -> void:
	var ints := t.hotel.state_ints()
	for n in ints[0]:
		var at: int = 1 + n * (Hotel.RECORD + 1)
		if ints[at] == room:
			ints[at + 1 + 6] = 1  # the dirty-since field
	t.hotel.load_ints(ints)


static func run(check: Callable) -> void:
	# The numbers.
	check.call(NewYear.party_guests(10, false) == 5 and NewYear.party_guests(11, false) == 6 and NewYear.party_guests(1, false) == 1, "new year: party guests are half the hotel rooms, rounded up")
	check.call(NewYear.party_guests(10, true) == 5 and NewYear.party_guests(30, true) == 16 and NewYear.party_guests(30, false) == 15, "new year: a deck adds 10% to the party, rounded down")
	check.call(NewYear.asking_for(10, false) == 12 and NewYear.asking_for(11, false) == 13, "new year: guests asking are the regulars (70%, down) plus the party")
	check.call(NewYear.PREMIUM_PERCENT == 50 and NewYear.FOOD_PERCENT == 40 and NewYear.MIN_ROOMS == 10 and NewYear.MIN_STARS == 3, "new year: the owner's numbers")
	check.call(NewYear.PENALTY_STRESS == Grades.A_OVER - Grades.B_FROM, "new year: the penalty is one grade band")
	check.call(not (2 * 100 > 8 * NewYear.PENALTY_PERCENT) and 3 * 100 > 10 * NewYear.PENALTY_PERCENT, "new year: the penalty needs more than a quarter of the rooms")

	# The trigger, the food window and the morning line.
	var fresh := _full()
	_eve_to(fresh, 305)
	check.call(fresh.new_year.is_active(), "new year: the last day of the year is active")
	var window_ok: bool = true
	for minute in [1260, 1300, 1439, 0, 30, 59]:
		window_ok = window_ok and fresh.new_year.boost_percent("restaurant", minute) == 40 and fresh.new_year.boost_percent("bar", minute) == 40
	check.call(window_ok, "new year: food and bar rooms get +40% from 21:00 to 01:00")
	check.call(fresh.new_year.boost_percent("restaurant", 1259) == 0 and fresh.new_year.boost_percent("restaurant", 60) == 0 and fresh.new_year.boost_percent("restaurant", 700) == 0, "new year: no boost outside the window")
	check.call(fresh.new_year.boost_percent("retail", 1300) == 0 and fresh.new_year.boost_percent("office", 1300) == 0, "new year: only food and bar rooms")
	check.call(fresh.new_year.book_percent(Hotel.night_of(fresh.clock)) == 100 and fresh.new_year.book_percent(Hotel.night_of(fresh.clock) - 1) == Hotel.BOOK_PERCENT, "new year: tonight books every room, other nights the usual 70")
	check.call(fresh.commerce.new_year == fresh.new_year and fresh.hotel.new_year == fresh.new_year, "new year: commerce and the hotel read it")
	var open_line := _first(fresh, Messages.NYE_BOOKED)
	check.call(_count(fresh, Messages.NYE_BOOKED) == 1 and open_line[2] == 10 and open_line[3] == 0 and _count(fresh, Messages.NYE_SKIPPED) == 0, "new year: the morning line says the hotel is full tonight")
	check.call(MessageLog.describe(Messages.NYE_BOOKED, 10, 0).contains("bookings are full tonight"), "new year: the morning line has words")
	var other_day := _full()
	_run_at(other_day, 3 * QUARTER_TICKS + DAY_TICKS - 5, 30)
	check.call(not other_day.new_year.is_active() and _count(other_day, Messages.NYE_SKIPPED) == 0 and _count(other_day, Messages.NYE_BOOKED) == 0, "new year: quarter 4 WD2 is an ordinary day")
	var third := _full()
	_run_at(third, 2 * QUARTER_TICKS + 2 * DAY_TICKS - 5, 30)
	check.call(not third.new_year.is_active() and _count(third, Messages.NYE_SKIPPED) == 0, "new year: the weekend of quarter 3 is not it")

	# The three requirements, the first missing one named.
	var poor := _tower(10, ["restaurant"] as Array[String], 2)
	_eve_to(poor, 305)
	var line := _first(poor, Messages.NYE_SKIPPED)
	check.call(not poor.new_year.is_active() and _count(poor, Messages.NYE_SKIPPED) == 1 and line[2] == NewYear.WHY_STARS and line[3] == 3, "new year: 2 stars, no crowd, and the log names the stars")
	check.call(MessageLog.describe(Messages.NYE_SKIPPED, NewYear.WHY_STARS, 3) == "No New Year's crowd: the city wants 3 stars", "new year: the stars line reads as the owner asked")
	var small := _tower(9, ["restaurant"] as Array[String])
	_eve_to(small, 305)
	line = _first(small, Messages.NYE_SKIPPED)
	check.call(not small.new_year.is_active() and line[2] == NewYear.WHY_ROOMS and line[3] == 10 and MessageLog.describe(line[1], line[2], line[3]) == "No New Year's crowd: the city wants 10 hotel rooms", "new year: 9 hotel rooms, no crowd: 'the city wants 10 hotel rooms'")
	var hungry := _tower(10, [] as Array[String])
	_eve_to(hungry, 305)
	line = _first(hungry, Messages.NYE_SKIPPED)
	check.call(not hungry.new_year.is_active() and line[2] == NewYear.WHY_FOOD and MessageLog.describe(line[1], line[2], line[3]).contains("restaurant or bar"), "new year: no restaurant or bar, no crowd, and the log says so")
	var both := _tower(9, [] as Array[String], 2)
	_eve_to(both, 305)
	check.call(_first(both, Messages.NYE_SKIPPED)[2] == NewYear.WHY_STARS and _count(both, Messages.NYE_SKIPPED) == 1, "new year: with several missing the first in order is named, once")
	var bar := _tower(10, ["bar"] as Array[String])
	_eve_to(bar, 305)
	check.call(bar.new_year.is_active(), "new year: a bar meets the food requirement")
	var mixed := _tower(4, ["hotel_twin", "hotel_twin", "hotel_suite", "hotel_suite", "hotel_twin", "hotel_twin", "restaurant"] as Array[String])
	check.call(mixed.new_year.hotel_rooms() == 10, "new year: any mix of single, twin and suite counts")
	var cut := _full()
	cut.rooms.cut_off[_hotel_ids(cut)[0]] = true
	check.call(cut.new_year.hotel_rooms() == 9, "new year: a cut-off room does not count")
	var cut_food := _full()
	for id in cut_food.rooms.room_ids():
		if cut_food.rooms.kind_of(id) == "restaurant":
			cut_food.rooms.cut_off[id] = true
	check.call(not cut_food.new_year.has_food(), "new year: a restaurant no route reaches does not count")
	hungry.promote_stars()
	check.call(hungry.demands.is_open(Demands.NYE_FOOD) and not hungry.demands.is_open(Demands.NYE_ROOMS), "new year: only food missing opens the food demand")

	# The night: full booking, premium, turned away, demands.
	var night := _full()
	var ids := _hotel_ids(night)
	_eve_to(night, 1085)
	night.promote_stars()
	check.call(night.new_year.turned_away() == 2 and night.new_year.guests_asking() == 12, "new year: 12 ask, 10 rooms, so 2 are turned away at 18:00")
	var turned_line := _first(night, Messages.NYE_TURNED)
	check.call(_count(night, Messages.NYE_TURNED) == 1 and turned_line[2] == 2 and MessageLog.describe(turned_line[1], 2, 0) == "New Year's crowd: 2 guests turned away, build more hotel rooms", "new year: the turned-away line, once")
	check.call(night.demands.is_open(Demands.NYE_ROOMS) and not night.demands.is_open(Demands.NYE_FOOD), "new year: the rooms demand opens")
	var advice := Demands.new()
	advice.load_ints([(1 << (Demands.NYE_ROOMS - 1)) | (1 << (Demands.NYE_FOOD - 1)), 4, -1, 15])
	check.call(advice.open_count() == 2 and advice.all_met(), "new year: neither New Year demand ever blocks a star")
	check.call(Demands.compute(1, {"nye_rooms": 1}, ["hotel_single"] as Array[String]) == 1 << (Demands.NYE_ROOMS - 1) and Demands.compute(1, {"nye_rooms": 1}, [] as Array[String]) == 0, "new year: the rooms demand needs hotel rooms to be buildable")
	check.call(MessageLog.describe(Messages.DEMAND_RAISED, Demands.NYE_ROOMS, 0).contains("hotel rooms") and MessageLog.describe(Messages.DEMAND_RAISED, Demands.NYE_FOOD, 0).contains("restaurant"), "new year: both demands have words")
	var party_extra := _to_minute_peak(night, 1435)
	var booked := 0
	for id in ids:
		if night.hotel.state_of(id) != Hotel.VACANT:
			booked += 1
	check.call(booked == 10 and night.new_year.hosted() == 10, "new year: every clean vacant room is booked (%d booked, %d hosted of 10)" % [booked, night.new_year.hosted()])
	check.call(party_extra > 0, "new year: the party brought extra customers to the restaurant (%d)" % party_extra)
	var ordinary := _full()
	ordinary.commerce.new_year = null
	_eve_to(ordinary, 1085)
	check.call(_to_minute_peak(ordinary, 1435) == 0, "new year: without the boost there are none")
	check.call(night.new_year.volleys() == 0 and not night.new_year.streamers(), "new year: no volley and no streamers before midnight")
	_to_minute(night, 5)
	check.call(night.new_year.volleys() == 1 and _count(night, Messages.NYE_MIDNIGHT) == 1, "new year: one volley at midnight")
	check.call(night.new_year.streamers(), "new year: streamers are down after midnight")
	_to_minute(night, 200)
	check.call(night.new_year.volleys() == 1 and _count(night, Messages.NYE_MIDNIGHT) == 1, "new year: the volley is not repeated")
	_to_minute(night, 380)
	check.call(night.new_year.is_after() and night.new_year.hosted() == 10 and night.new_year.streamers(), "new year: New Year's Day follows, with the streamers still down")
	_to_minute(night, 435)
	var dirty_ticks: Dictionary = {}
	var dirty := 0
	for id in ids:
		if night.hotel.is_dirty(id):
			dirty += 1
			dirty_ticks[night.hotel.dirty_since(id)] = true
	check.call(dirty == 10 and dirty_ticks.size() == 1, "new year: all 10 rooms are dirty at once after 07:00, for housekeeping's rush (%d, %d moments)" % [dirty, dirty_ticks.size()])
	var price := night.hotel.price(ids[0])
	check.call(night.new_year.takings() == 10 * (price / 2) and night.new_year.takings() > 0, "new year: the +50%% premium on 10 stays is kept as takings (%d)" % night.new_year.takings())
	check.call(night.new_year.priced(Hotel.night_of(night.clock) - 5, 1000) == 1000 and night.new_year.priced(Hotel.night_of(night.clock) - 1, 1000) == 1500, "new year: other nights pay the plain price")
	_to_minute(night, 650)
	var summary := _first(night, Messages.NYE_SUMMARY)
	check.call(_count(night, Messages.NYE_SUMMARY) == 1 and summary[2] == 10 and summary[3] == 2 and _count(night, Messages.NYE_TAKINGS) == 1 and _first(night, Messages.NYE_TAKINGS)[2] == night.new_year.takings(), "new year: one summary of hosted, turned away and takings on New Year's Day (%s, %d, %d)" % [str(summary), _count(night, Messages.NYE_SUMMARY), _count(night, Messages.NYE_TAKINGS)])
	check.call(MessageLog.describe(Messages.NYE_SUMMARY, 10, 2).contains("10 stays") and MessageLog.describe(Messages.NYE_TAKINGS, 3000, 0).contains("$3000"), "new year: the summary has words")
	check.call(night.new_year.streamers(), "new year: streamers stay while rooms are dirty and nobody cleans")
	check.call(not night.new_year.penalty_active() and night.complaints.new_year_stress(ids[0]) == 0 and not night.complaints.reasons(ids[0]).has(Complaints.TURNED_AWAY), "new year: a fifth turned away costs no grade")
	_to_minute(night, 310)
	check.call(night.new_year.phase() == NewYear.IDLE and night.new_year.volleys() == 1, "new year: the day after, it is over")

	# Many rooms lost to dirt: the grade penalty.
	var bad := _full()
	var bad_ids := _hotel_ids(bad)
	_eve_to(bad, 310)
	for k in 3:
		_dirty(bad, bad_ids[k])  # a dirty room takes no booking
	_to_minute(bad, 1085)
	check.call(bad.new_year.turned_away() == 5, "new year: 3 dirty rooms, 7 bookable, 12 asking: 5 turned away (%d)" % bad.new_year.turned_away())
	_to_minute(bad, 380)
	check.call(bad.new_year.is_after() and bad.new_year.penalty_active(), "new year: over a quarter turned away: the penalty is on for New Year's Day")
	check.call(bad.complaints.new_year_stress(bad_ids[5]) == NewYear.PENALTY_STRESS and bad.complaints.reasons(bad_ids[5]).has(Complaints.TURNED_AWAY) and Complaints.label(Complaints.TURNED_AWAY) != "", "new year: every hotel room gets a one-band stress and a reason line")
	var untouched := true
	for id in bad.rooms.room_ids():
		if not bad.hotel.is_hotel(id) and bad.complaints.new_year_stress(id) != 0:
			untouched = false
	check.call(untouched, "new year: other rooms are untouched")
	_to_minute(bad, 1000)
	check.call(bad.new_year.penalty_active(), "new year: the penalty holds all of New Year's Day")
	_to_minute(bad, 310)
	check.call(not bad.new_year.penalty_active() and bad.complaints.new_year_stress(bad_ids[5]) == 0, "new year: the penalty ends with New Year's Day")

	# Determinism.
	var one := _full()
	var two := _full()
	_eve_to(one, 400)
	_eve_to(two, 400)
	check.call(one.state_hash() == two.state_hash() and one.new_year.state_ints() == two.new_year.state_ints(), "new year: two towers agree after the night")
	check.call(_full().new_year.hash_ints().is_empty() and not one.new_year.hash_ints().is_empty(), "new year: a tower that never saw one hashes as before")

	# Save and load, mid party.
	var live := _full()
	_eve_to(live, 1400)
	var copy := TowerSim.new(0, 1)
	check.call(copy.load_state(live.save()) and copy.state_hash() == live.state_hash() and copy.new_year.is_active(), "new year: a save on the night loads as the same tower")
	for _i in 600:
		live.step()
		copy.step()
	check.call(live.state_hash() == copy.state_hash() and live.new_year.volleys() == 1 and copy.new_year.volleys() == 1, "new year: the loaded tower and the original reach the small hours alike, one volley each")
	var data := live.save()
	check.call(data.has("new_year") and int(data["version"]) == TowerSim.SAVE_VERSION, "new year: the save carries the block")
	var broken := live.save()
	broken["new_year"] = [1, 2]
	check.call(not TowerSim.new(0, 1).load_state(broken), "new year: a damaged block is refused")
	var gone := live.save()
	gone.erase("new_year")
	check.call(not TowerSim.new(0, 1).load_state(gone), "new year: a save without the block is refused")
	check.call(NewYear.valid_ints(NewYear.rest_ints()) and NewYear.rest_ints().size() == NewYear.INTS, "new year: the rest ints are valid")

	# Migration from version 60.
	var old := TowerSim.new(5, 1000000).save()
	old.erase("new_year")
	old["version"] = 60
	var moved := Migration.upgrade_step(60, old)
	check.call(int(moved["version"]) == 61 and moved["new_year"] == NewYear.rest_ints(), "new year: the 60 to 61 step adds the block at rest")
	var loaded := TowerSim.new(0, 1)
	check.call(loaded.load_state(old) and loaded.new_year.state_ints() == NewYear.rest_ints() and loaded.new_year.hash_ints().is_empty(), "new year: a version 60 save loads with no New Year's Eve held")

	# The roof bonus.
	var plain := _full()
	check.call(not plain.new_year.has_deck(plain.grid), "new year: no deck, no roof bonus")
	var decked := _full()
	var code: int = decked.rooms.place_room(decked.grid, decked.floors, decked.ledger, 0, Catalogue.IDS.find("roof_deck"), 3, 180)
	check.call(code == 0 and decked.new_year.has_deck(decked.grid), "new year: a roof deck on the top floor is the bonus (placed: code %d)" % code)
	_eve_to(decked, 305)
	check.call(decked.new_year.roof() and decked.new_year.guests_asking() == NewYear.asking_for(10, true) and _first(decked, Messages.NYE_BOOKED)[3] == 1, "new year: with a deck the volley is from the roof")
