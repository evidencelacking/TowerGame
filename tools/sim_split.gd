extends RefCounted
## A copy of Tower.step() and Tower._run_systems() with a hook after each system, so tools/perf_save.gd can
## time them one by one. It must stay line for line in step with tower.gd: tests/test_perf_split.gd steps this
## and Tower.step() on the mixed fixture and compares state_hash, so a drift fails the suite. Whenever
## _run_systems, refresh_reach's call site or evaluate_tenants changes, change this too.
## mark is called with "" before the first system (start the clock) and with a label after each.

const CarsScript := preload("res://scripts/sim/cars.gd")
const HousingScript := preload("res://scripts/sim/housing.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const EvaluationScript := preload("res://scripts/sim/evaluation.gd")
const StarRulesScript := preload("res://scripts/sim/star_rules.gd")
const HelipadScript := preload("res://scripts/sim/helipad.gd")
const RunningCostsScript := preload("res://scripts/sim/running_costs.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const TripsScript := preload("res://scripts/sim/trips.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const WeatherScript := preload("res://scripts/sim/weather.gd")
const DataCentreScript := preload("res://scripts/sim/data_centre.gd")
const CogenScript := preload("res://scripts/sim/cogen.gd")
const ParkingEvScript := preload("res://scripts/sim/parking_ev.gd")
const HospitalScript := preload("res://scripts/sim/hospital.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")


static func step(t: Tower, mark: Callable) -> void:
	t.tick += 1
	mark.call("")  # starts the clock
	t._apply_due_commands()
	mark.call("commands")
	t.clock.advance()
	t.people.today = AgeingScript.day_of(t.clock)
	t.rush_report.tick(t.clock, t.tick)
	mark.call("clock")
	t.tenant_requests.extra_open = t.story_arcs.ask_open_count()
	t.tenant_requests.tick(t.clock, t.stars, t.rooms, t.grid, t.hotel, t.people, t.demands, t.events, t.ledger, t.messages, t.tick)
	mark.call("tenant_requests")
	t.story_arcs.tick(t)
	mark.call("story_arcs")
	t.weather.tick(t.clock)
	t.shut_outdoors()
	if WeatherScript.flypast_opens(t.clock):
		t.messages.add(t.tick, MessagesScript.FLYPAST)
	t.pipe.tick(t.clock, t.stars, t.grid, t.events, t.messages, t.tick)
	t.stall.tick(t.clock, t.stars, t.people, t.events, t.messages, t.tick)
	t.festival.tick(t.clock, t.stars, t.people, t.events, t.messages, t.tick, t._slow_due(Tower.EVENTS_AT))
	t.run_wedding()
	t.parade.tick(t.clock, t.stars, t.permanent_population(), t.floors, t.grid, t.people, t.events, t.messages, t.tick, t._slow_due(Tower.PARADE_AT))
	t.fourth.tick(t.clock, t.stars, t.permanent_population(), t.grid, t.people, t.events, t.messages, t.weather, t.tick, t._slow_due(Tower.FOURTH_AT), t.ledger)
	t.new_year.tick(t.clock, t.stars, t.floors, t.grid, t.hotel, t.people, t.messages, t.tick, t._slow_due(Tower.NEW_YEAR_AT))
	mark.call("weather/pipe/stall/festival/parade/fourth/new_year")
	t.refresh_reach()
	mark.call("refresh_reach")
	if t._slow_due(Tower.TENANCY_AT):
		t.tenancy.tick(t.clock, t.floors, t.rooms, t.grid, t.people, t.rng, t.ledger, t.tick)
	mark.call("tenancy")
	t.outings.tick(t.people, t.rooms, t.clock.day_of_week())
	t.commerce.tick(t.clock, t.floors, t.rooms, t.grid, t.people, t.tenancy, t.rng, t.ledger, t.messages, t.tick, t.life)
	mark.call("commerce")
	t.theatre.tick(t.clock, t.floors, t.rooms, t.grid, t.people, t.tenancy, t.ledger, t.tick)
	t.hospital.tick(t.clock, t.floors, t.rooms, t.grid, t.people)
	mark.call("theatre")
	t.parcels.tick(t.clock, t.floors, t.rooms, t.grid, t.people)
	mark.call("parcels")
	if t._slow_due(Tower.VIP_AT):
		t.vip.tick(t.clock, t.stars, t.people, t.grades, t.messages, t.events, t.ledger, t.grid, t.tick)
	mark.call("vip")
	if t._slow_due(Tower.HOTEL_AT):
		t.hotel.tick(t.clock, t.floors, t.people, t.rng, t.ledger, t.messages, t.tick)
	mark.call("hotel")
	if t._slow_due(Tower.PESTS_AT):
		t.pests.tick(t.hotel, t.grid, t.rng, t.messages, t.tick)
	mark.call("pests")
	if t._slow_due(Tower.HOUSEKEEPING_AT):
		t.housekeeping.tick(t.clock, t.floors, t.grid, Tower.SLOW_EVERY)
	mark.call("housekeeping")
	if t._slow_due(Tower.RECYCLING_AT):
		t.recycling.tick(t.clock, t.population())
	mark.call("recycling")
	if t._slow_due(Tower.WARM_AT):
		t.warm_layout_caches()
	mark.call("warm layout caches")
	if t.clock.day_started:
		t.records.note_highs(t.rooms.highest_room_floor(t.grid), t.permanent_population())
		t.districts.rebuild(t.grid, t.rooms)
		t.districts.announce(t.messages, t.tick)
		HousingScript.update(t)
		t.rent.collect(t.rooms, t.people, t.ledger, t.tick, t.clock.quarter_started, t.rent_bonus_percent(), t.districts)
		t.commerce.collect_rent(t.rooms, t.rent, t.ledger, t.tick, t.clock.quarter_started)
		HelipadScript.collect(t.rooms, t.ledger, t.tick)
		ParkingEvScript.collect(t.rooms, t.grid, t.people, t.hotel, t.ledger, t.tick)
		t.hospital.collect(t.rooms, t.grid, t.people, t.ledger, t.tick)
		mark.call("daily rent")
	if t.clock.quarter_started:
		t.records.note_quarter(t.ledger, t.tick)
		DataCentreScript.collect(t.rooms, t.grid, t.ledger, t.tick)
		var rent_income := t._quarter_rent()
		var running := RunningCostsScript.charge(t.rooms, t.floors, t.ledger, t.tick, t.clock.quarter())
		if rent_income > 0 or running > 0:
			t.messages.add(t.tick, MessagesScript.QUARTER_SETTLED, rent_income, running)
		t.solar.settle(t.rooms, t.grid, t.ledger, t.tick, t.clock.quarter(), running)
		t.cogen.settle(t.ledger, t.tick, t.clock.quarter(), running)
		mark.call("quarter")
	t.cogen.tick(t.clock, t.stars, t.grid, t.events, t.messages, t.tick)
	t.solar.tick(t.clock, t.weather.is_raining(t.clock))
	t.trips.tick(t.clock, t.floors, t.rooms, t.grid, t.people)
	mark.call("trips")
	if t.trips.blocked_transfers > 0:
		if not t.messages.recent(MessagesScript.TRIP_UNREACHABLE, t.tick - TripsScript.WARN_EVERY_TICKS + 1):
			t.messages.add(t.tick, MessagesScript.TRIP_UNREACHABLE, t.trips.blocked_transfers)
		t.trips.blocked_transfers = 0
	mark.call("grades")
	t.rooms.schedule_slot = RoomsScript.slot_for(t.clock.is_weekend(), t.clock.period())
	CarsScript.tick(t.rooms)
	mark.call("cars")
	t.trips.collect_arrivals(t.floors, t.rooms, t.grid, t.people)
	mark.call("arrivals")
	t.people.tick(t.clock)
	mark.call("people")
	t.trips.look_ahead(t.floors, t.rooms, t.grid, t.people)
	mark.call("trips look-ahead")
	t.grades.tick(t.people)
	if t.clock.ticks_in_period() == 0:
		t.threat.population = t.population()
	mark.call("population")
	t.events.tick(t.clock, t.stars, t.tick)
	t.fire.tick(t.clock, t.events, t.grid, t.people, t.messages, t.tick)
	t.threat.tick(t.events, t.grid, t.messages, t.tick)
	mark.call("events/fire/threat")
	t.mood.settle(false)
	if t._slow_due(Tower.MOOD_AT) or t.fire.started or t.threat.started:
		if not t.fire.burning_rooms().is_empty():
			t.mood.note_event(MoodScript.FIRE_SHOCK, t.people)
		if t.threat.is_active():
			t.mood.note_event(MoodScript.THREAT_SHOCK, t.people)
	mark.call("fire: mood shock")
	for id in t.fire.take_burned():
		t.char_room(id)
	for id in t.threat.take_destroyed():
		t.destroy_room(id)
	mark.call("fire: char and destroy rooms")
	var eval_step := EvaluationScript.step_due(t.clock)  # Tower.evaluate_step, split to time each step
	if eval_step == 0:
		t.districts.rebuild(t.grid, t.rooms)
		t.complaints.warm()
		t.word_of_mouth.warm()
		t.mood.warm(t.rooms, t.grid)
		t.grades.warm_modifiers(t.rooms)
		mark.call("eval 0: warm caches")
	elif eval_step == 1:
		t.parcels.refresh(t.rooms, t.grid, t.people)
		t.mood.update(t.rooms, t.grid, t.floors, t.grades, t.people)
		mark.call("eval 1: mood.update")
	elif eval_step == 2:
		t.evaluation.evaluate(t.rooms, t.people, t.grades, t.grid, t.floors, t.tenancy, t.ledger, t.messages, t.rng, t.tick)
		mark.call("eval 2: evaluate")
	elif eval_step == 3:
		t.evaluation.evaluate_moods(t.rooms, t.people, t.grades, t.grid, t.ledger, t.messages, t.tick)
		mark.call("eval 3: evaluate_moods")
	elif eval_step == 4:
		t.life.daily(t)
		mark.call("eval 4: life.daily")
	elif eval_step == 5:
		t.apartments.daily(t)
		mark.call("eval 5: apartments.daily")
		t.commerce.evaluate(t.floors, t.rooms, t.grid, t.tenancy, t.rent, t.messages, t.tick)
		mark.call("eval 5: commerce.evaluate")
	if StarRulesScript.is_check_tick(t.tick):
		t.promote_stars()
		mark.call("promote_stars")
	if t.clock.day_started and t.scenario.is_active():
		t.scenario.judge(t.clock, t.stars, t.permanent_population(), t.reached_top_floor(), t.ledger.balance, t.hotel_room_count())
		mark.call("scenario.judge")
