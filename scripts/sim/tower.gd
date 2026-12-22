class_name Tower
extends RefCounted
## The tower simulation state. Integers only; see CLAUDE.md.
##
## 1 tick = 1 frame. step() is the only thing that advances time. Input reaches the state
## only as Commands: queue them with enqueue(), and step() applies those due at the new
## tick, in queue order, at one fixed point (see step). Everything random comes from rng.

const Rng := preload("res://scripts/sim/sim_rng.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Grid := preload("res://scripts/sim/grid.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const SynergyScript := preload("res://scripts/sim/synergy.gd")
const FinanceScript := preload("res://scripts/sim/finance.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const TripsScript := preload("res://scripts/sim/trips.gd")
const CarsScript := preload("res://scripts/sim/cars.gd")
const HousingScript := preload("res://scripts/sim/housing.gd")
const TenancyScript := preload("res://scripts/sim/tenancy.gd")
const ApartmentsScript := preload("res://scripts/sim/apartments.gd")
const RoutesScript := preload("res://scripts/sim/routes.gd")
const GradesScript := preload("res://scripts/sim/grades.gd")
const WordOfMouthScript := preload("res://scripts/sim/word_of_mouth.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const NamesScript := preload("res://scripts/sim/names.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const EvaluationScript := preload("res://scripts/sim/evaluation.gd")
const RentScript := preload("res://scripts/sim/rent.gd")
const LooksScript := preload("res://scripts/sim/looks.gd")
const RushReportScript := preload("res://scripts/sim/rush_report.gd")
const TenantRequestsScript := preload("res://scripts/sim/tenant_requests.gd")
const StoryArcsScript := preload("res://scripts/sim/story_arcs.gd")
const RunningCostsScript := preload("res://scripts/sim/running_costs.gd")
const ComplaintsScript := preload("res://scripts/sim/complaints.gd")
const CommerceScript := preload("res://scripts/sim/commerce.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")
const PestsScript := preload("res://scripts/sim/pests.gd")
const HousekeepingScript := preload("res://scripts/sim/housekeeping.gd")
const RecyclingScript := preload("res://scripts/sim/recycling.gd")
const VipScript := preload("res://scripts/sim/vip.gd")
const DemandsScript := preload("res://scripts/sim/demands.gd")
const StarRulesScript := preload("res://scripts/sim/star_rules.gd")
const EventsScript := preload("res://scripts/sim/events.gd")
const FireScript := preload("res://scripts/sim/fire.gd")
const HelipadScript := preload("res://scripts/sim/helipad.gd")
const OutdoorsScript := preload("res://scripts/sim/outdoors.gd")
const DataCentreScript := preload("res://scripts/sim/data_centre.gd")
const ParkingEvScript := preload("res://scripts/sim/parking_ev.gd")
const HospitalScript := preload("res://scripts/sim/hospital.gd")
const CrossingScript := preload("res://scripts/sim/crossing.gd")
const OutingsScript := preload("res://scripts/sim/outings.gd")
const ChildCareScript := preload("res://scripts/sim/child_care.gd")
const ThreatScript := preload("res://scripts/sim/threat.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const LifeScript := preload("res://scripts/sim/life.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const SolarScript := preload("res://scripts/sim/solar.gd")
const CogenScript := preload("res://scripts/sim/cogen.gd")
const RecordsScript := preload("res://scripts/sim/records.gd")
const WeatherScript := preload("res://scripts/sim/weather.gd")
const PipeScript := preload("res://scripts/sim/pipe.gd")
const StallScript := preload("res://scripts/sim/stall.gd")
const FestivalScript := preload("res://scripts/sim/festival.gd")
const NewYearScript := preload("res://scripts/sim/new_year.gd")
const ParadeScript := preload("res://scripts/sim/parade.gd")
const FourthScript := preload("res://scripts/sim/fourth_of_july.gd")
const WeddingScript := preload("res://scripts/sim/wedding.gd")
const TheatreScript := preload("res://scripts/sim/theatre.gd")
const ParcelsScript := preload("res://scripts/sim/parcels.gd")
const DistrictsScript := preload("res://scripts/sim/districts.gd")
const DifficultyScript := preload("res://scripts/sim/difficulty.gd")
const SaveMigrationScript := preload("res://scripts/sim/save_migration.gd")
const ScenarioScript := preload("res://scripts/sim/scenario.gd")

## The only way input changes the simulation. Queued for a tick and applied at one fixed
## point in that tick (see step). Integers only, so it saves and hashes exactly.
class Command:
	extends RefCounted
	## Command kinds. Add new kinds on their own line; Tower._apply_command handles each.
	const NOTE := 1  ## Foundation placeholder: adds args[0] to Tower.notes.
	const ROLL := 2  ## Foundation placeholder: adds a random draw below args[0] to Tower.notes.
	const PLACE := 3  ## Places an occupant on the grid: args are id, floor, column, length.
	const REMOVE := 4  ## Removes an occupant from the grid: args[0] is its id.
	const PURCHASE := 5  ## Spends money: args are cost, ref (room id). Refused if short.
	const REFUND := 6  ## Returns money: args are amount, ref. Always applies.
	const BUILD_FLOOR := 7  ## Builds a floor span: args are floor, x_start, x_end (inclusive).
	const BUILD_LOBBY := 8  ## Builds the ground lobby: args are floor (must be 1), x_start, x_end, height (1 to 3).
	const BUILD_BRIDGE := 26  ## Builds a sky bridge across the gap between the two buildings: args[0] is the floor (a sky-lobby floor). See Floors.check_bridge (#624).
	const PLACE_ROOM := 9  ## Places a room: args are room_kind (index in RoomCatalogue.IDS), floor, x_left.
	const REPLACE_ROOM := 12  ## Bulldozes the room covering (floor, x_left) and places a room there, atomically: args are room_kind, floor, x_left. See Rooms.replace_room.
	const BULLDOZE := 10  ## Removes the room covering a cell, free: args are floor, x. See Rooms.bulldoze.
	const PLACE_STAIRS := 11  ## Places stairs between two floors: args are lower floor, x_left. See Rooms.place_stairs.
	const PLACE_SHAFT := 13  ## Places an elevator shaft: args are room_kind (index in RoomCatalogue.IDS), bottom floor, top floor, x_left. See Rooms.place_shaft.
	const RESIZE_SHAFT := 14  ## Grows or shrinks a shaft in place: args are shaft id, new bottom, new top. See Rooms.resize_shaft.
	const ADD_CAR := 16  ## Adds an elevator car: args are shaft id, home floor. See Rooms.add_car.
	const REMOVE_CAR := 17  ## Removes a shaft's newest car: args are shaft id. See Rooms.remove_car.
	const SET_RENT := 19  ## Sets a room's rent level: args are room id, level (0 lowest to 3 highest). See Rent.set_rent.
	const SET_RENT_MANY := 22  ## Bulk rent (#28): args are level, then room ids. Applies Rent.set_rent to each id in ascending order, as that many SET_RENT commands would; condos and non-rentable rooms are skipped and counted in last_bulk_rent.
	const SET_LOOK := 23  ## Chooses a room's look (#516): args are room id, look (-1 automatic, else an index below RoomCatalogue.look_count). Free; art only. See Looks.
	const JOIN_CONDOS := 24  ## Family condos (#321): args are the ids of two or three neighbouring condos on one floor. Joins them into one larger home (a fee; sold ones pay back). See Rooms.join.
	const SPLIT_CONDO := 25  ## Family condos (#321): args[0] is the id of a joined home. Splits it back into standard condos, free (a sold one pays back). See Rooms.split.
	const RENAME_PERSON := 40  ## Renames a person: args are person id, then the new name as code points (none restores the generated name). See PersonNames.
	const PLACE_ESCALATOR := 18  ## Places an escalator between two floors: args are lower floor, x_left. See Rooms.place_escalator.
	const DEBUG_UNLOCK_ALL := 90  ## Debug only: args[0] 1 unlocks every room kind, 0 restores star gating. See Tower.unlock_all.
	const DEBUG_SET_STARS := 91  ## Debug only (demo mode, #262): args[0] raises the star rating to 1..5. Never lowers it.
	const SET_CAR_HOME := 20  ## Moves a car's home floor: args are shaft id, the car's place among the shaft's cars (0 oldest), floor. See Rooms.set_car_home.
	const SET_SCHEDULE := 21  ## Sets one shaft schedule slot: args are shaft id, slot (0 to 5: weekday then weekend, 3 periods each), mode (0 normal, 1 express to top, 2 to bottom, 3 follow the crowd), response distance, departure wait in seconds. See Rooms.set_schedule.
	const CHOOSE_EVENT := 50  ## Answers an open event: args are event id, choice (0 declines). See Events.choose.
	const REPAIR_ROOM := 51  ## Repairs the burned-out room covering a cell: args are floor, x. Costs Fire.repair_cost. See Tower.repair_room.
	const KEEP_PLAYING := 53  ## The scenario loss card (#583): play on freely, limits lifted. No args. See Scenario.keep_playing.
	const CHOOSE_FILM := 52  ## Chooses a movie theatre's film: args are room id, film id (1 to 6). Charges the licence once. See Theatre.choose.
	const CHEAT_MONEY := 100  ## Cheat (#39): args[0] dollars (1 to CHEAT_MONEY_MAX) are added to the balance. Sets cheated.
	const CHEAT_UNLOCK_ALL := 101  ## Cheat (#39): args[0] 1 unlocks every room kind, 0 restores star gating. Sets cheated.
	const CHEAT_SET_STARS := 102  ## Cheat (#39): args[0] sets the star rating to 1..5 exactly (up or down). Sets cheated.
	const SET_SHAFT_STOP := 15  ## Turns a shaft's stop on a floor on or off: args are shaft id, floor, on (1 or 0). See Rooms.set_shaft_stop.

	var tick: int = 0  ## The tick this command applies at.
	var kind: int = 0
	var args: Array[int] = []

	static func make(for_tick: int, command_kind: int, command_args: Array[int] = []) -> Command:
		var command := Command.new()
		command.tick = for_tick
		command.kind = command_kind
		command.args = command_args.duplicate()
		return command


const OLD_STATION_PRICE := 1000000  ## What a 32-wide metro station cost before #361, refunded when it cannot be widened.
const SAVE_VERSION := 85  ## Every bump needs a step in save_migration.gd (a test enforces it).
const CHEAT_MONEY_MAX := 1_000_000_000  ## The most one CHEAT_MONEY adds, so a bad command cannot overflow the balance.
const START_STARS := 1  ## A new tower starts at 1 star (docs/gameplay-reference.md). The one source of truth; views read Tower.stars.
const HASH_OFFSET := -3750763034362895579  # FNV-1a 64-bit offset basis, as signed
const HASH_PRIME := 1099511628211

## Slow cadence (#459): state that changes slowly is checked every SLOW_EVERY ticks, not every tick. Each system has its
## own offset so the costs land on different ticks. Anything that moves people or cars still runs every tick.
const SLOW_EVERY := 10
const TENANCY_AT := 1  ## tenancy.tick: leasing and condo sales (once per sim minute inside).
const HOTEL_AT := 2  ## hotel.tick: bookings, check-in, check-out (windows tolerate the gap, see Hotel).
const MOOD_AT := 3  ## mood.note_event while a fire or threat burns (also once when one starts).
const VIP_AT := 4  ## vip.tick.
const PESTS_AT := 5  ## pests.tick: once a day.
const HOUSEKEEPING_AT := 6  ## housekeeping.tick: counts the minutes since its last run.
const RECYCLING_AT := 7  ## recycling.tick and the population it reads: once an hour.
const EVENTS_AT := 8  ## festival.tick's search for a place to open its card (#474).
const PARADE_AT := 0  ## parade.tick's retry for room to open its card (#542).
const FOURTH_AT := 1  ## fourth.tick's retry for room to open its card (#552).
const NEW_YEAR_AT := 9  ## new_year.tick's scan of the hotel for rooms still dirty on New Year's Day (#541).
const WARM_AT := 9  ## warm_layout_caches: one of the evaluation's layout caches a slow tick, after the layout changes (#455).

var tick: int = 0
## The lot (#621, Lot): the tower's width and top floor, fixed when the tower is built and saved with it. Grid, floors and
## rooms share it. The view reads lot.width, lot.top and lot.sky_floors.
var lot := LotScript.new()
var rng := Rng.new()
var clock := Clock.new()
var grid := Grid.new(lot)
var ledger := LedgerScript.new()
var floors := FloorsScript.new(lot)
var rooms := RoomsScript.new()
## Refusals and notable events, for the message log (see Messages).
var messages := MessagesScript.new()
## The people: home, work, day plan, trip and stress (see People).
var people := PeopleScript.new()
## Person names: generated from the seed and id (not saved) plus the player's renames (saved). See PersonNames.
var names := NamesScript.new()
## Office tenancy: moves workers in (see Tenancy). Derived from people, so not saved.
var tenancy := TenancyScript.new()
## Rental apartments: residents arrive and leave over the days (#379). Derived from people and rooms, so not saved.
var apartments := ApartmentsScript.new()
## Trip executor: moves people along routes and charges travel stress (see Trips). Not saved.
var trips := TripsScript.new()
## Quality score and A/B/C grade of tenant rooms (see Grades). Saved: who has made a first trip.
var grades := GradesScript.new()
## Rest-period evaluation: A brings a friend, C leaves (see Evaluation). Saved: red-day counts.
var evaluation := EvaluationScript.new()
var _warm_stage: int = 0  ## Which cache warm_layout_caches fills next. Not saved.
var _warm_keys: Array[Array] = [[], [], []]  ## The key each stage last filled for.
## Complaints from C rooms lower nearby tenants (see WordOfMouth). Derived from grades, so not saved.
var word_of_mouth := WordOfMouthScript.new()
## Rent level per room and quarterly rent collection (see Rent). Saved: the non-default levels.
var rent := RentScript.new(rooms)
var story_arcs := StoryArcsScript.new()  ## Tenant stories (#631): short named stories over game weeks, built on life events and requests; its own seeded stream. Saved.
var records := RecordsScript.new()  ## The Tower Desk's star days and highs (#692). Saved; not hashed.
var solar := SolarScript.new()  ## The solar roofs' rain share of the quarter (#609). Saved.
var tenant_requests := TenantRequestsScript.new()  ## Tenant requests (#584): a long-standing tenant asks for a cafe, quiet, a parking space; its own seeded stream. Saved.
var rush_report := RushReportScript.new(people, messages)  ## The rush-hour report card (#582): per-shaft counters of the rush under way and the last of each kind. Saved.
var looks := LooksScript.new()  ## The look the player chose per room (#516). Saved; the view reads it.
## Hotel guests: check-in, check-out, nightly income, dirty rooms (see Hotel). Saved.
var hotel := HotelScript.new(rooms, rent)
## Pests in long-dirty hotel rooms (see Pests). Saved.
var pests := PestsScript.new(rooms)
## Housekeepers: six per station, they clean dirty hotel rooms (see Housekeeping). Saved.
var housekeeping := HousekeepingScript.new(rooms, hotel)
## Recycling centres: rubbish fills them by day and a truck empties them each morning (see Recycling). Saved.
var recycling := RecyclingScript.new(rooms)
## The VIP visit that gates star 4: one reserved suite, a verdict, a retry after a bad one (see Vip). Saved.
var vip := VipScript.new(rooms, hotel)
var demands := DemandsScript.new()
var events := EventsScript.new()  ## The event scheduler (#214): its own seeded stream, saved with the tower.
## Mood (12.2): the day's event shock, saved; each person's mood lives in People.
var mood := MoodScript.new()
## Life events (12.3): couples, children, promotions and the story log. Saved.
var life := LifeScript.new()
## Treasure, rain and the fly-past (M9 9.5 to 9.7): see Weather. Saved: the rain stream, today's rain, the treasure taken.
var weather := WeatherScript.new()
## Our own events (M9 9.10 to 9.12): a burst pipe, a stalled car and a street festival. Each decides when it happens from its
## own salted stream (never the shared Events one) and opens its card as a manual kind. Saved.
var pipe := PipeScript.new(rooms)
var cogen := CogenScript.new(rooms)  ## The basement plant's maintenance, outage and lost saving (#675). Saved.
var stall := StallScript.new(rooms)
var festival := FestivalScript.new(rooms)
## New Year's Eve (#541): decided from the clock and the tower at 05:00 on the last day of the year, no stream and no card. Saved.
var new_year := NewYearScript.new(rooms)
## The Thanksgiving parade (#542): checked at 05:00 on Q4 WD2, its card open until 09:00. Saved.
var parade := ParadeScript.new(rooms)
## The Fourth of July (#552): checked at 05:00 on Q3 WD1, its card open until 17:00, fireworks at 21:00. Saved.
var fourth := FourthScript.new(rooms)
## The top-rank wedding (M11 11.5, #33): gate checked with the stars, then it sets itself for a weekend. Saved.
var wedding := WeddingScript.new()
## The movie theatre (#500): each theatre's film and its age, the three shows a day and their tickets. Saved.
var theatre := TheatreScript.new()
## The hospital (#377): outside patients are real people walking to the emergency rooms (#703); what they have paid is saved.
var hospital := HospitalScript.new()
## Cross-tower life (#712): the street and bridge crossing costs and the day's counters; the counters are saved.
var crossing := CrossingScript.new()
## Residents' real outings and the children's afternoon return (#713): the plans are saved, the switches and shares are data.
var outings := OutingsScript.new()
## The parcel room (#606): weekday couriers, and the count each parcel room served. Saved.
var parcels := ParcelsScript.new()
## Districts (#295): clusters of rooms that boost each other. The record of the last announce is saved; the rest is derived.
var districts := DistrictsScript.new()
var threat := ThreatScript.new(rooms)  ## Threats (#218): the notice, the search, the blast. Saved.
var fire := FireScript.new(rooms)  ## Fires (#217): burning rooms, the rescue craft. Saved.
## Why a tenant room is unhappy: noise, distance or rent (see Complaints). Derived, so not saved.
var complaints := ComplaintsScript.new()
## Result of the most recent PURCHASE, BUILD_FLOOR, BUILD_LOBBY, PLACE_ROOM, PLACE_STAIRS, BULLDOZE or REPLACE_ROOM command (OK or a refusal reason; see
## Ledger and Floors for the codes).
var last_refusal: int = 0
## The last SET_RENT_MANY (#28): rooms set, rooms skipped, and the tick it applied at. Not saved or hashed; the view reads it.
var last_bulk_rent: Array[int] = [0, 0, -1]
## Placeholder state that commands change, so tests can see them. Replaced as real state lands.
var notes: int = 0
## The tower's star rating, 1 to 5. Only promote_stars raises it and nothing lowers it. The HUD, toolbar and ghost read it.
var stars: int = START_STARS
## Debug switch (#156): treat every star-gated kind as unlocked. Off in a normal game, set only by
## the DEBUG_UNLOCK_ALL command, hashed while on, and never saved (a loaded tower starts it off).
var unlock_all: bool = false
## Cheats (#39): set by any CHEAT_* command and never cleared. Saved and hashed (while on). The save menu and HUD mark it,
## and the top-rank celebration says so.
var cheated: bool = false
## True when the tower runs on user mods (#627): the active RoomCatalogue had mods when it was built or loaded. Marks the top rank like cheated.
var modded: bool = CatalogueScript.is_modded()
## The difficulty preset (#380, Difficulty): fixed when the tower is built, saved with it. Normal changes nothing.
var difficulty: int = DifficultyScript.DEFAULT
## Custom's values (#639, Difficulty.valid_custom): the 13 knobs when the preset is Custom, empty for any other. Saved.
var custom: Array[int] = []
## The sandbox mark (#639): unlimited money. Set when the tower is built, saved, and never cleared. A sandbox tower does
## not count for scenarios, like a Custom one.
var sandbox: bool = false
## The scenario this tower plays (#583, Scenario): none unless started by the new-game screen. Saved with the tower.
var scenario := ScenarioScript.new()

## Shop customers and daily sales (see Commerce). Saved: today's and yesterday's counts.
var commerce := CommerceScript.new()

var _queue: Array[Command] = []
var _parking_working: int = 0  ## Working parking spaces, found at most once a tick (derived, not saved).
var _suite_ids: Array[int] = []  ## The suites standing at layout revision _suite_rev (derived, never saved).
var _suite_rev: int = -1
var _promote_scan: Dictionary = {}  ## promote_stars's room scan while it runs (derived, never saved).
var _reach_valid: bool = false  ## False until refresh_reach has run for the current rooms (derived, not saved).
var _reach_floors: int = -1  ## The floors.revision, route_revision and layout_revision refresh_reach last saw.
var _reach_route: int = -1
var _reach_layout: int = -1
var _parking_key: Array = []  ## The tick and layout revisions _parking_working was found at.


## lot_id is a Lot preset (#621); an unknown one builds Classic.
func _init(seed_value: int = 0, starting_funds: int = LedgerScript.DEFAULT_STARTING_FUNDS, preset: int = DifficultyScript.DEFAULT, lot_id: int = LotScript.CLASSIC, custom_values: Array[int] = [], sandbox_on: bool = false, scenario_id: int = ScenarioTable.NONE) -> void:
	scenario.id = scenario_id if ScenarioTable.is_valid(scenario_id) else ScenarioTable.NONE  # before the difficulty: a Hard scenario reads its own money row (#690)
	if lot_id != LotScript.CLASSIC:
		_set_lot(LotScript.new(lot_id))  # before anything below takes the grid
	else:
		rooms.lot = lot  # the grid and floors were built on it; the rooms' empty link layers are Classic already
	rng.reseed(seed_value)
	names.name_seed = seed_value
	events.reseed(seed_value)
	tenant_requests.reseed(seed_value)
	story_arcs.reseed(seed_value)
	fire.reseed(seed_value)
	vip.reseed(seed_value)
	threat.reseed(seed_value)
	weather.reseed(seed_value)
	pipe.reseed(seed_value)
	cogen.reseed(seed_value)
	cogen.saving_estimate = _cogen_saving.bind(weakref(self))  # the outage card's live figure (#675); a weak reference, so the tower and plant are no cycle
	stall.reseed(seed_value)
	festival.reseed(seed_value)
	rooms.rush_report = rush_report
	trips.rush_report = rush_report
	commerce.weather = weather
	commerce.festival = festival
	commerce.new_year = new_year
	commerce.parade = parade
	commerce.fourth = fourth
	commerce.theatre = theatre
	commerce.hospital = hospital
	commerce.crossing = crossing
	commerce.outings = outings
	outings.names = names
	outings.people = people
	trips.crossing = crossing
	trips.weather = weather
	mood.districts = districts
	mood.parcels = parcels
	parcels.grades = grades
	people.noter = rooms.note_changed
	people.names = names  # arrival ages come from the name seed (#713)
	people.on_arrived = life.on_arrived
	people.on_gone = life.on_gone
	events.kinds = [fire.kind(), threat.kind(), vip.kind(), pipe.kind(), cogen.kind(), stall.kind(), festival.kind(), parade.kind(), fourth.kind()] as Array[Dictionary]  # the VIP, pipe, stall and festival cards are manual: never rolled, so they shift no draw
	sandbox = sandbox_on
	set_difficulty(preset, custom_values)
	scenario.counts = counts_for_scenarios()
	ledger = LedgerScript.new(DifficultyScript.SANDBOX_FUNDS if sandbox else DifficultyScript.scale_value(starting_funds, _knob(DifficultyScript.FUNDS)))
	set_difficulty(preset, custom_values)  # again: the ledger exists now
	rooms.floors = floors
	rooms.scenario = scenario
	word_of_mouth.attach(grades, rooms, grid, people)
	grades.add_modifier(rent.grade_modifier)
	complaints.attach(grades, rooms, grid, people, rent)
	complaints.hotel = hotel
	complaints.clock = clock
	complaints.commerce = commerce
	complaints.new_year = new_year
	grades.modifier_key = complaints.modifier_key
	hotel.pests = pests
	hotel.new_year = new_year
	hotel.reserved_room = vip.reserved_suite
	hotel.working_spaces = _parking_spaces
	theatre.tower_rooms = rooms
	theatre.grades = grades
	hospital.tower_rooms = rooms
	hospital.grades = grades
	people.guest_home = _is_guest_home
	people.guest_goal = _guest_goal
	people.guest_next = _guest_next
	people.lunch_room = commerce.lunch_room_of


## Hands a lot to the grid, floors and rooms (#621), emptying them: only while the tower is built or loaded.
func _set_lot(for_lot: LotScript) -> void:
	lot = for_lot
	grid = Grid.new(lot)
	floors.set_lot(lot)
	rooms.set_lot(lot)


## Applies a difficulty preset (#380): hands each scaled knob its percent and refreshes the event cards, whose prices and
## odds read them. An unknown preset is Normal. Never scales stars, ranks, unlock order, structure or the clock.
func set_difficulty(preset: int, custom_values: Array[int] = []) -> void:
	difficulty = preset if DifficultyScript.is_valid(preset) else DifficultyScript.DEFAULT
	custom = DifficultyScript.clamp_custom(custom_values) if difficulty == DifficultyScript.CUSTOM else ([] as Array[int])
	var income := _knob(DifficultyScript.INCOME)
	if ledger != null:
		ledger.income_pct = income
	var chance := _knob(DifficultyScript.CHANCE)
	var cost := _knob(DifficultyScript.COST)
	fire.chance_pct = chance
	fire.cost_pct = cost
	threat.chance_pct = chance
	threat.cost_pct = cost
	stall.chance_pct = chance
	stall.cost_pct = cost
	pipe.cost_pct = cost
	cogen.cost_pct = cost
	mood.step_pct = _knob(DifficultyScript.MOOD)
	var build := _knob(DifficultyScript.BUILD)
	rooms.build_pct = build
	floors.build_pct = build
	var patience := _knob(DifficultyScript.PATIENCE)
	mood.leave_days = DifficultyScript.days(MoodScript.LEAVE_DAYS, patience)
	evaluation.leave_days = mood.leave_days
	evaluation.red_limit = DifficultyScript.days(EvaluationScript.OFFICE_RED_DAYS, patience)
	trips.queue_pct = _knob(DifficultyScript.ELEVATOR)
	var pace := _knob(DifficultyScript.PACE)
	demands.gap_pct = pace
	vip.gap_pct = pace
	scenario.deadline_pct = _knob(DifficultyScript.DEADLINE)  # a scenario's deadline derives from the difficulty, so it survives a save (#690)
	stall.enabled = _knob(DifficultyScript.STALLS) == 1
	pests.enabled = _knob(DifficultyScript.PESTS) == 1
	fire.enabled = _knob(DifficultyScript.FIRE) == 1
	threat.enabled = _knob(DifficultyScript.BOMBS) == 1
	for def: Dictionary in [fire.kind(), threat.kind(), pipe.kind(), cogen.kind(), stall.kind()]:
		for i in events.kinds.size():
			if events.kinds[i]["id"] == def["id"]:
				events.kinds[i] = def  # only the cards whose prices or odds moved: a test may register its own kinds


## The plant's whole saving this quarter at today's running costs, for the outage card (#675). Static so the callable holds no tower.
static func _cogen_saving(tower_ref: WeakRef) -> int:
	var t: Object = tower_ref.get_ref()
	if t == null:
		return 0
	return CogenScript.saving_for(RunningCostsScript.quarterly_total(t.rooms, t.floors, t.clock.quarter()), t.clock.quarter())


## A difficulty knob at this tower's preset and Custom values (#639).
func _knob(knob: String) -> int:
	return DifficultyScript.value_in(difficulty, custom, knob, scenario.is_set())


## "Custom", "Sandbox", "Custom sandbox" or "" for a plain preset: shown by the HUD, the save list and the scenario results.
func mode_label() -> String:
	return DifficultyScript.mode_label(difficulty, sandbox)


## True for a tower whose scenario results count: not Custom, not sandbox (#639).
func counts_for_scenarios() -> bool:
	return DifficultyScript.counts_for_scenarios(difficulty, sandbox)


## Queues a command for a future tick. Returns false (and queues nothing) if that tick has
## already happened or is the current one: a command must apply at its own tick.
func enqueue(command: Command) -> bool:
	if command.tick <= tick:
		return false
	_queue.append(command)
	return true


## Advances one tick. The order is fixed:
##   1. the tick counter increments
##   2. commands due at this tick apply, in queue order
##   3. systems run (clock #2, grid #3 and later systems hook in here, in a fixed order)
## People in the tower right now (derived from people, not saved).
func population() -> int:
	return people.in_tower_count() + commerce.visitors_inside(clock.minute_of_day())


## Built hotel rooms (single, twin and suite count one each), for the hotel_rooms scenario goal.
func hotel_room_count() -> int:
	var n := 0
	for kind: String in ScenarioTable.HOTEL_KINDS:
		n += rooms.ids_of_kind(kind).size()
	return n


## The highest floor holding a room the lobby's routes reach (a scenario's floor goal, #583): a room cut off from the
## lobby does not count, so a spire nobody can climb is not a skyscraper. 0 for a tower with none.
func reached_top_floor() -> int:
	var top := 0
	for id in rooms.room_ids():
		if grid.has_occupant(id) and not rooms.is_cut_off(id):
			top = maxi(top, grid.run_of(id)[0])
	return top


## The permanent population (#456): everyone registered with the tower (residents, workers and hotel guests, each once),
## with no outside visitors. It changes only when people move in or out, not as they come and go through the day.
## The star rules, the goals panel and the save slots read it; population() (inside this minute) feeds recycling,
## threat and sound.
func permanent_population() -> int:
	return people.count() - theatre.audience_count() - parcels.courier_count() - hospital.patient_count()  # a theatre's audience, the couriers and outside patients are passing through (#557, #606, #703)


## People's guest seam: a hotel room's guests and a theatre's audience stay in their room rather than keep a resident's day.
func _is_guest_home(room: int) -> bool:
	return hotel.is_hotel(room) or theatre.is_theatre(room) or hospital.is_patient_home(room)


## The guest seam's goal and next-change minute: a theatre's audience, else an emergency room's outside patients (#703).
func _guest_goal(home: int, minute: int) -> int:
	var wanted := theatre.audience_goal(home, minute)
	return wanted if wanted >= 0 else hospital.patient_goal(home, minute)


func _guest_next(home: int, minute: int) -> int:
	return mini(theatre.audience_next(home, minute), hospital.patient_next(home, minute))


## Population by group, for the top bar (#383). "now" is people in the tower this minute (its total is
## population(), what the star rules use); "overall" is everyone who uses the building in a day: each
## registered person once (a hotel guest, else a worker, else a resident) plus outside visitors served today.
## Derived from people, rooms and commerce; only the visitors-today counter is saved.
func population_breakdown() -> Dictionary:
	var now := {"residents": 0, "workers": 0, "guests": 0, "visitors": commerce.visitors_inside(clock.minute_of_day())}
	var overall := {"residents": 0, "workers": 0, "guests": 0, "visitors": commerce.visitors_today()}
	var patients_out := hospital.patient_count() > 0  # most of the day there are none: skip the per-person lookup (#703)
	for i in people.count():
		var home := people.home_of(i)
		var group := "residents"
		if theatre.is_audience(people.id_at(i)) or parcels.is_courier(people.id_at(i)) or (patients_out and hospital.is_patient(people.id_at(i))):
			group = "visitors"  # passing through: counted now, never overall
			if people.location_of(i) != PeopleScript.NONE or people.trip_state(i) != PeopleScript.TRIP_IDLE:
				now[group] = int(now[group]) + 1
			continue
		if home != PeopleScript.NONE and rooms.has_room(home) and HotelScript.is_hotel_kind(rooms.kind_of(home)):
			group = "guests"
		elif people.work_of(i) != PeopleScript.NONE:
			group = "workers"
		overall[group] = int(overall[group]) + 1
		if people.location_of(i) != PeopleScript.NONE or people.trip_state(i) != PeopleScript.TRIP_IDLE:
			now[group] = int(now[group]) + 1
	var total_now := 0
	var total_overall := 0
	for group: String in now:
		total_now += int(now[group])
		total_overall += int(overall[group])
	return {"now": now, "overall": overall, "now_total": total_now, "overall_total": total_overall}


## A sold condo (standard or family) lost to fire or a bomb pays its sale price back to the buyer through the
## ledger, even into a negative balance (the reference's rule, #544), and logs it. Anything else is untouched.
func _refund_if_sold(id: int) -> void:
	if not rooms.has_room(id) or not CatalogueScript.is_condo(rooms.kind_of(id)) or not rooms.is_sold(id):
		return
	var kind: String = rooms.kind_of(id)
	var price: int = CatalogueScript.cost(rooms.own_kind_of(id))
	ledger.payout(tick, price, id)
	messages.add(tick, MessagesScript.CONDO_REFUND, price)


## Removes a room by disaster (fire, #217) and lets go of everything that pointed at it, as a bulldoze does.
func destroy_room(id: int) -> void:
	_refund_if_sold(id)
	if rooms.destroy(grid, floors, id):
		people.remove_room(id)
		rent.remove_room(id)
		looks.remove_room(id)
		commerce.remove_room(id)
		hotel.remove_room(id)
		pests.remove_room(id)
		theatre.remove_room(id)
		parcels.remove_room(id)


## Lets go of everything the other systems hold for a room that a join or split removed (#321).
func _forget_room(id: int) -> void:
	people.remove_room(id)
	rent.remove_room(id)
	looks.remove_room(id)
	commerce.remove_room(id)
	theatre.remove_room(id)
	parcels.remove_room(id)
	hotel.remove_room(id)
	pests.remove_room(id)


## Burns a room out (fire, #373): it stays standing but charred, and everything that pointed at it lets go.
## A sold condo is unsold, so repairing it lets it sell again. Rooms.charred (set by Fire) keeps it empty.
func char_room(id: int) -> void:
	_refund_if_sold(id)
	people.remove_room(id)
	rent.remove_room(id)
	commerce.remove_room(id)
	hotel.remove_room(id)
	pests.remove_room(id)
	rooms.set_sold(id, false)
	rooms.note_changed(id)
	rooms.cut_off.erase(id)  # a charred room is never marked cut off (refresh_reach skips it), whichever way it got there


## Repairs the charred room covering a cell, paying Fire.repair_cost. Returns OK or a reason code
## (NOTHING_THERE, NOT_CHARRED, SHORT_OF_FUNDS), changing nothing on a refusal.
func repair_room(floor_number: int, x: int) -> int:
	if not grid.is_floor(floor_number):
		return RoomsScript.BAD_FLOOR
	var id := rooms.room_of(grid.cell_at(floor_number, x))
	if id == 0:
		return RoomsScript.NOTHING_THERE
	if not rooms.is_charred(id):
		return RoomsScript.NOT_CHARRED
	var kind := rooms.kind_of(id)
	var paid := ledger.charge(tick, FireScript.repair_cost(kind, fire.cost_pct), CatalogueScript.IDS.find(kind))
	if paid != LedgerScript.OK:
		return paid
	rooms.charred.erase(id)
	rooms.note_changed(id)
	_reach_valid = false  # a repaired room is checked again
	messages.add(tick, MessagesScript.ROOM_REPAIRED, CatalogueScript.IDS.find(kind), floor_number)
	return RoomsScript.OK


## Tells the rooms which outdoor spaces (#320) the weather shuts this tick: rain, or a cold quarter. Derived, not saved.
func shut_outdoors() -> void:
	rooms.shut_kinds = OutdoorsScript.shut_kinds(weather.is_raining(clock), clock.quarter())


## Marks every room no route from the ground lobby reaches in Rooms.cut_off (#368), reusing Tenancy.reachable. Derived, so
## not saved: it reruns whenever the floors or the room list change (a placement, a bulldoze or a replacement gives a new
## id set), so a new link or a cut link takes effect on the next tick. Charred rooms are left to Rooms.is_charred.
func refresh_reach() -> void:
	if floors.revision == _reach_floors and rooms.route_revision == _reach_route and rooms.layout_revision == _reach_layout and _reach_valid:
		return
	_reach_floors = floors.revision
	_reach_route = rooms.route_revision
	_reach_layout = rooms.layout_revision
	_reach_valid = true
	var was_cut_off := rooms.cut_off
	rooms.cut_off = {}
	if not floors.has_lobby():
		for id: int in was_cut_off:
			rooms.note_changed(id)
		return
	var maps: Array = []  # one search per building's lobby, for every room (#415, #623)
	for span: Array in floors.lobby_spans():
		maps.append(RoutesScript.reach_map(floors, rooms, grid, TenancyScript.GROUND_FLOOR, span[0]))
	for id in rooms.room_ids():
		if RoomsScript.needs_route(rooms.kind_of(id)) and not rooms.is_charred(id):
			var run := grid.run_of(id)
			if run.is_empty() or not RoutesScript.map_reaches(floors, maps[mini(floors.building_of(run[1]), maps.size() - 1)], run[0], run[1]):
				rooms.cut_off[id] = true
	for id: int in was_cut_off:  # a room that was cut off and is not now, or the other way round, looks different (#529)
		if not rooms.cut_off.has(id):
			rooms.note_changed(id)
	for id: int in rooms.cut_off:
		if not was_cut_off.has(id):
			rooms.note_changed(id)


## Working parking spaces now, searched once per tick however many suites ask.
func _parking_spaces() -> int:
	var key := [tick, rooms.layout_revision, floors.revision, grid.revision]
	if _parking_key != key:
		_parking_working = Parking.working_spaces(rooms, grid)
		_parking_key = key
	return _parking_working


func step() -> void:
	tick += 1
	if sandbox and ledger.balance < DifficultyScript.SANDBOX_FUNDS / 2:  # unlimited money (#639): a top-up, never refused
		ledger.refund(tick, DifficultyScript.SANDBOX_FUNDS - ledger.balance, 0)
	_apply_due_commands()
	_run_systems()


func _apply_due_commands() -> void:
	var remaining: Array[Command] = []
	for command in _queue:
		if command.tick == tick:
			_apply_command(command)
		else:
			remaining.append(command)
	_queue = remaining


func _apply_command(command: Command) -> void:
	match command.kind:
		Command.NOTE:
			notes += command.args[0]
		Command.ROLL:
			notes += rng.next_below(command.args[0])
		Command.PLACE:
			if command.args.size() == 4:
				grid.place(command.args[0], command.args[1], command.args[2], command.args[3])
		Command.REMOVE:
			if command.args.size() == 1:
				grid.remove(command.args[0])
		Command.PURCHASE:
			if command.args.size() == 2:
				last_refusal = ledger.charge(tick, command.args[0], command.args[1])
				_note_refusal(MessagesScript.PURCHASE_REFUSED, command.args[1])
		Command.REFUND:
			if command.args.size() == 2:
				ledger.refund(tick, command.args[0], command.args[1])
		Command.BUILD_FLOOR:
			if command.args.size() == 3:
				last_refusal = floors.build_span(ledger, tick, command.args[0], command.args[1], command.args[2])
				if not _note_refusal(MessagesScript.FLOOR_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.FLOOR_BUILT, command.args[0])
		Command.BUILD_LOBBY:
			if command.args.size() == 4:
				last_refusal = floors.build_lobby(ledger, tick, command.args[0], command.args[1], command.args[2], command.args[3], grid)
				if not _note_refusal(MessagesScript.LOBBY_REFUSED, 0):
					messages.add(tick, MessagesScript.LOBBY_BUILT, command.args[3])
		Command.BUILD_BRIDGE:
			if command.args.size() == 1:
				last_refusal = floors.build_bridge(ledger, tick, command.args[0], unlocked_stars())
				if not _note_refusal(MessagesScript.FLOOR_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.FLOOR_BUILT, command.args[0])
		Command.PLACE_ROOM:
			if command.args.size() == 3 or command.args.size() == 4:  # the optional fourth is the look to give the new room (#516)
				last_refusal = rooms.place_room(grid, floors, ledger, tick, command.args[0], command.args[1], command.args[2], unlocked_stars())
				if last_refusal == RoomsScript.OK and command.args.size() == 4:
					looks.set_look(rooms, rooms.last_placed, command.args[3])
				if not _note_refusal(MessagesScript.ROOM_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.ROOM_BUILT, command.args[0], command.args[1])
		Command.BULLDOZE:
			if command.args.size() == 2 and floors.has_bridge_at(command.args[0], command.args[1]):  # a sky bridge is not a room (#624)
				last_refusal = floors.remove_bridge(command.args[0], command.args[1])
			elif command.args.size() == 2:
				var doomed := rooms.check_bulldoze(grid, floors, command.args[0], command.args[1])
				var doomed_kind := CatalogueScript.IDS.find(rooms.kind_of(doomed["room_id"]))
				last_refusal = rooms.bulldoze(grid, floors, ledger, tick, command.args[0], command.args[1])
				if last_refusal == RoomsScript.OK:
					people.remove_room(doomed["room_id"])
					rent.remove_room(doomed["room_id"])
					looks.remove_room(doomed["room_id"])
					commerce.remove_room(doomed["room_id"])
					theatre.remove_room(doomed["room_id"])
					hotel.remove_room(doomed["room_id"])
					pests.remove_room(doomed["room_id"])
				if not _note_refusal(MessagesScript.BULLDOZE_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.ROOM_REMOVED, doomed_kind, command.args[0])
					if doomed["refund"] > 0:
						messages.add(tick, MessagesScript.CONDO_REFUND, doomed["refund"])
		Command.REPLACE_ROOM:
			if command.args.size() == 3:
				var replaced := rooms.check_bulldoze(grid, floors, command.args[1], command.args[2])
				last_refusal = rooms.replace_room(grid, floors, ledger, tick, command.args[0], command.args[1], command.args[2], unlocked_stars())
				if last_refusal == RoomsScript.OK:
					people.remove_room(replaced["room_id"])
					rent.remove_room(replaced["room_id"])
					looks.remove_room(replaced["room_id"])
					commerce.remove_room(replaced["room_id"])
					theatre.remove_room(replaced["room_id"])
					hotel.remove_room(replaced["room_id"])
					pests.remove_room(replaced["room_id"])
				if not _note_refusal(MessagesScript.REPLACE_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.ROOM_REPLACED, command.args[0], command.args[1])
					if replaced["refund"] > 0:
						messages.add(tick, MessagesScript.CONDO_REFUND, replaced["refund"])
		Command.JOIN_CONDOS:
			if command.args.size() >= 2:
				var picked: Array[int] = []
				picked.append_array(command.args)
				var plan := rooms.check_join(grid, ledger.balance, picked)
				last_refusal = rooms.join(grid, floors, ledger, tick, picked)
				if last_refusal == RoomsScript.OK:
					for id: int in picked:
						_forget_room(id)
				if not _note_refusal(MessagesScript.JOIN_REFUSED, 0):
					messages.add(tick, MessagesScript.CONDOS_JOINED, CatalogueScript.IDS.find(plan["kind"]), plan["floor"])
					if plan["refund"] > 0:
						messages.add(tick, MessagesScript.CONDO_REFUND, plan["refund"])
		Command.SPLIT_CONDO:
			if command.args.size() == 1:
				var split_plan := rooms.check_split(grid, ledger.balance, command.args[0])
				last_refusal = rooms.split(grid, floors, ledger, tick, command.args[0])
				if last_refusal == RoomsScript.OK:
					_forget_room(command.args[0])
				if not _note_refusal(MessagesScript.JOIN_REFUSED, 0):
					messages.add(tick, MessagesScript.CONDOS_SPLIT, split_plan["units"], split_plan["floor"])
					if split_plan["refund"] > 0:
						messages.add(tick, MessagesScript.CONDO_REFUND, split_plan["refund"])
		Command.SET_RENT:
			if command.args.size() == 2:
				last_refusal = rent.set_rent(rooms, command.args[0], command.args[1])
				if not _note_refusal(MessagesScript.RENT_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.RENT_SET, command.args[0], command.args[1])
		Command.KEEP_PLAYING:
			scenario.keep_playing()
		Command.CHOOSE_FILM:
			if command.args.size() == 2:
				theatre.choose(rooms, ledger, tick, command.args[0], command.args[1])
		Command.SET_RENT_MANY:
			if command.args.size() >= 2:
				_set_rent_many(command.args)
		Command.PLACE_STAIRS:
			if command.args.size() == 2:
				last_refusal = rooms.place_stairs(grid, floors, ledger, tick, command.args[0], command.args[1])
				if not _note_refusal(MessagesScript.STAIRS_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.STAIRS_BUILT, command.args[0])
		Command.PLACE_ESCALATOR:
			if command.args.size() == 2:
				last_refusal = rooms.place_escalator(grid, floors, ledger, tick, command.args[0], command.args[1])
				if not _note_refusal(MessagesScript.STAIRS_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.ESCALATOR_BUILT, command.args[0])
		Command.PLACE_SHAFT:
			if command.args.size() == 4:
				last_refusal = rooms.place_shaft(grid, floors, ledger, tick, command.args[0], command.args[1], command.args[2], command.args[3])
				if not _note_refusal(MessagesScript.ROOM_REFUSED, command.args[0]):
					messages.add(tick, MessagesScript.ROOM_BUILT, command.args[0], command.args[1])
		Command.RESIZE_SHAFT:
			if command.args.size() == 3:
				last_refusal = rooms.resize_shaft(grid, floors, ledger, tick, command.args[0], command.args[1], command.args[2])
				_note_refusal(MessagesScript.ROOM_REFUSED, command.args[0])
		Command.SET_SHAFT_STOP:
			if command.args.size() == 3:
				last_refusal = rooms.set_shaft_stop(command.args[0], command.args[1], command.args[2] != 0)
				_note_refusal(MessagesScript.ROOM_REFUSED, command.args[0])
		Command.DEBUG_UNLOCK_ALL:
			if command.args.size() == 1:
				unlock_all = command.args[0] != 0
		Command.DEBUG_SET_STARS:
			if command.args.size() == 1:
				stars = maxi(stars, clampi(command.args[0], 1, 5))
		Command.CHEAT_MONEY:
			if command.args.size() == 1 and command.args[0] > 0:
				cheated = true
				ledger.income(tick, mini(command.args[0], CHEAT_MONEY_MAX), 0)
		Command.CHEAT_UNLOCK_ALL:
			if command.args.size() == 1:
				cheated = true
				unlock_all = command.args[0] != 0
		Command.CHEAT_SET_STARS:
			if command.args.size() == 1:
				cheated = true
				stars = clampi(command.args[0], 1, 5)
		Command.ADD_CAR:
			if command.args.size() == 2:
				last_refusal = rooms.add_car(ledger, tick, unlocked_stars(), command.args[0], command.args[1])
				_note_refusal(MessagesScript.ROOM_REFUSED, command.args[0])
		Command.SET_CAR_HOME:
			if command.args.size() == 3:
				last_refusal = rooms.set_car_home(command.args[0], command.args[1], command.args[2])
				_note_refusal(MessagesScript.ROOM_REFUSED, command.args[0])
		Command.SET_SCHEDULE:
			if command.args.size() == 5:
				last_refusal = rooms.set_schedule(command.args[0], command.args[1], command.args[2], command.args[3], command.args[4])
				_note_refusal(MessagesScript.ROOM_REFUSED, command.args[0])
		Command.REMOVE_CAR:
			if command.args.size() == 1:
				last_refusal = rooms.remove_car(command.args[0])
				_note_refusal(MessagesScript.ROOM_REFUSED, command.args[0])
		Command.CHOOSE_EVENT:
			if command.args.size() == 2:
				var cost := events.cost_of(command.args[0], command.args[1])
				if cost > ledger.balance:  # cannot afford it: the event stays open
					last_refusal = LedgerScript.SHORT_OF_FUNDS
					_note_refusal(MessagesScript.PURCHASE_REFUSED, command.args[0])
				elif events.choose(command.args[0], command.args[1], tick) and cost > 0:
					ledger.charge(tick, cost, command.args[0])
		Command.REPAIR_ROOM:
			if command.args.size() == 2:
				last_refusal = repair_room(command.args[0], command.args[1])
				_note_refusal(MessagesScript.ROOM_REFUSED, command.args[0])
		Command.SET_LOOK:
			if command.args.size() == 2:
				last_refusal = looks.set_look(rooms, command.args[0], command.args[1])
		Command.RENAME_PERSON:
			if command.args.size() >= 1 and people.index_of(command.args[0]) != -1:
				names.apply_args(command.args)
		_:
			push_error("Unknown sim command kind %d" % command.kind)
	_dig_treasure()


## The tower's buried treasure spot: x is the column, y the floor (B3 to B8). A pure function of the tower seed.
func treasure_spot() -> Vector2i:
	return WeatherScript.spot_for(names.name_seed)


## Pays the treasure once, when a floor unit stands over its spot (checked after every command, so a floor, a room
## or a shaft that digs there all find it). Never again in this tower (#220).
func _dig_treasure() -> void:
	var spot := treasure_spot()
	if weather.treasure_due(spot, floors):
		weather.treasure_found = true
		ledger.windfall(tick, WeatherScript.TREASURE_PAYS, spot.y)
		messages.add(tick, MessagesScript.TREASURE_FOUND, spot.y, WeatherScript.TREASURE_PAYS)


## SET_RENT_MANY (#28): the same as one SET_RENT per id, ascending, each id once. A room that cannot take
## a rent level (condo, not rentable, gone) is skipped and counted; it logs nothing. The #36 reset stays per room.
func _set_rent_many(args: Array[int]) -> void:
	var ids: Array[int] = args.slice(1)
	ids.sort()
	var done := 0
	var skipped := 0
	var previous := -1
	for id in ids:
		if id == previous:
			continue
		previous = id
		if rent.set_rent(rooms, id, args[0]) == RentScript.OK:
			messages.add(tick, MessagesScript.RENT_SET, id, args[0])
			done += 1
		else:
			skipped += 1
	last_bulk_rent = [done, skipped, tick]


## Logs the refusal in last_refusal, if it is one. Returns true if it was.
func _note_refusal(code: int, detail: int) -> bool:
	if last_refusal == 0:
		return false
	messages.add(tick, code, last_refusal, detail)
	return true


## Per-tick systems, in a fixed order: the clock first, then (later) the grid and the rest.
func _run_systems() -> void:
	clock.advance()
	people.today = AgeingScript.day_of(clock)  # ages and birth days count from it (#713)
	rush_report.tick(clock, tick)
	tenant_requests.extra_open = story_arcs.ask_open_count()
	tenant_requests.tick(clock, stars, rooms, grid, hotel, people, demands, events, ledger, messages, tick)
	story_arcs.tick(self)
	weather.tick(clock)
	shut_outdoors()
	if WeatherScript.flypast_opens(clock):
		messages.add(tick, MessagesScript.FLYPAST)
	pipe.tick(clock, stars, grid, events, messages, tick)
	stall.tick(clock, stars, people, events, messages, tick)
	festival.tick(clock, stars, people, events, messages, tick, _slow_due(EVENTS_AT))
	new_year.tick(clock, stars, floors, grid, hotel, people, messages, tick, _slow_due(NEW_YEAR_AT))
	parade.tick(clock, stars, permanent_population(), floors, grid, people, events, messages, tick, _slow_due(PARADE_AT))
	fourth.tick(clock, stars, permanent_population(), grid, people, events, messages, weather, tick, _slow_due(FOURTH_AT), ledger)
	run_wedding()
	refresh_reach()
	if _slow_due(TENANCY_AT):
		tenancy.tick(clock, floors, rooms, grid, people, rng, ledger, tick)
	outings.tick(people, rooms, clock.day_of_week())  # a new day starts the counters and brings the children home in the afternoon (#713)
	commerce.tick(clock, floors, rooms, grid, people, tenancy, rng, ledger, messages, tick, life)
	theatre.tick(clock, floors, rooms, grid, people, tenancy, ledger, tick)
	hospital.tick(clock, floors, rooms, grid, people)  # outside patients walk to the emergency rooms (#703)
	parcels.tick(clock, floors, rooms, grid, people)
	if _slow_due(VIP_AT):
		vip.tick(clock, stars, people, grades, messages, events, ledger, grid, tick)
	if _slow_due(HOTEL_AT):
		hotel.tick(clock, floors, people, rng, ledger, messages, tick)
	if _slow_due(PESTS_AT):
		pests.tick(hotel, grid, rng, messages, tick)
	if _slow_due(HOUSEKEEPING_AT):
		housekeeping.tick(clock, floors, grid, SLOW_EVERY)
	if _slow_due(RECYCLING_AT):
		recycling.tick(clock, population())
	if _slow_due(WARM_AT):
		warm_layout_caches()
	if clock.day_started:  # rent comes in daily (#261); the quarter's last day pays the remainder
		records.note_highs(rooms.highest_room_floor(grid), permanent_population())  # the Desk's highs (#692)
		districts.rebuild(grid, rooms)  # a district lifts rent, so it is found first, and today's news is posted (#295)
		districts.announce(messages, tick)
		HousingScript.update(self)  # workers live in condos from star 3 (#83)
		rent.collect(rooms, people, ledger, tick, clock.quarter_started, rent_bonus_percent(), districts)
		commerce.collect_rent(rooms, rent, ledger, tick, clock.quarter_started)
		HelipadScript.collect(rooms, ledger, tick)  # landing fees while the pad is reachable (#409)
		ParkingEvScript.collect(rooms, grid, people, hotel, ledger, tick)  # EV bays charge the residents' and suite guests' cars (#608)
		hospital.collect(rooms, grid, people, ledger, tick)  # patients pay while a working emergency room stands (#377)
	if clock.quarter_started:
		records.note_quarter(ledger, tick)  # the quarter that just closed, against the best (#692)
		DataCentreScript.collect(rooms, grid, ledger, tick)  # the data centres' contracts (#607)
		var rent_income := _quarter_rent()
		var running := RunningCostsScript.charge(rooms, floors, ledger, tick, clock.quarter())
		if rent_income > 0 or running > 0:
			messages.add(tick, MessagesScript.QUARTER_SETTLED, rent_income, running)
		solar.settle(rooms, grid, ledger, tick, clock.quarter(), running)  # solar roofs cut the running costs (#609)
		cogen.settle(ledger, tick, clock.quarter(), running)  # the basement plant cuts them too (#675)
	cogen.tick(clock, stars, grid, events, messages, tick)  # after the settle: a quarter's first day counts for the new quarter (#675)
	solar.tick(clock, weather.is_raining(clock))
	trips.tick(clock, floors, rooms, grid, people)
	if trips.blocked_transfers > 0:  # a trip that needs a second transfer has no route: warn once a day
		if not messages.recent(MessagesScript.TRIP_UNREACHABLE, tick - TripsScript.WARN_EVERY_TICKS + 1):
			messages.add(tick, MessagesScript.TRIP_UNREACHABLE, trips.blocked_transfers)
		trips.blocked_transfers = 0
	rooms.schedule_slot = RoomsScript.slot_for(clock.is_weekend(), clock.period())
	CarsScript.tick(rooms)
	trips.collect_arrivals(floors, rooms, grid, people)
	people.tick(clock)
	trips.look_ahead(floors, rooms, grid, people)  # the routes of those about to start, a tick early (#699)
	grades.tick(people)  # every tick, right after the requests are made: it only reads People.trip_requests, so a quiet tick costs nothing
	if clock.ticks_in_period() == 0:  # the only ticks Events rolls (and the threat gate reads it): always fresh, so a load cannot change it
		threat.population = population()
	events.tick(clock, stars, tick)
	fire.tick(clock, events, grid, people, messages, tick)
	threat.tick(events, grid, messages, tick)
	mood.settle(false)  # the merge of the last shock, left to this tick (#459)
	if _slow_due(MOOD_AT) or fire.started or threat.started:  # when an event starts, then refreshed on the cadence (#459)
		if not fire.burning_rooms().is_empty():
			mood.note_event(MoodScript.FIRE_SHOCK, people)
		if threat.is_active():
			mood.note_event(MoodScript.THREAT_SHOCK, people)
	for id in fire.take_burned():
		char_room(id)
	for id in threat.take_destroyed():
		destroy_room(id)
	var eval_step := EvaluationScript.step_due(clock)
	if eval_step >= 0:
		evaluate_step(eval_step)
	if StarRulesScript.is_check_tick(tick):
		promote_stars()
	if clock.day_started and scenario.is_active():  # once a day: the scenario judges its goal (#583)
		scenario.judge(clock, stars, permanent_population(), reached_top_floor(), ledger.balance, hotel_room_count())


## Fills the caches the daily evaluation reads, one stage on each call and only when what they read has changed since, so a
## change to the tower is paid for over a few slow ticks and not all on the evaluation's first tick (#455). Derived data
## only: changes no result, and the evaluation's own step 0 still fills what is missing.
func warm_layout_caches() -> void:
	var key := complaints.modifier_key()
	if _warm_keys[_warm_stage] != key:
		_warm_keys[_warm_stage] = key
		match _warm_stage:
			0:
				complaints.warm()
			1:
				mood.warm(rooms, grid)
			2:
				grades.warm_modifiers(rooms)
	_warm_stage = (_warm_stage + 1) % 3


## True on this tick for a slow system with the given offset (see SLOW_EVERY).
func _slow_due(at: int) -> bool:
	return tick % SLOW_EVERY == at


## Rent credited in the quarter that just closed: the ledger's rent lines of the last quarter's ticks.
func _quarter_rent() -> int:
	var from := tick - FinanceScript.ticks_per_quarter()
	var total := 0
	var n := ledger.lines.size() - 1
	while n >= 0 and ledger.lines[n][0] > from:
		if ledger.lines[n][2] == LedgerScript.INCOME:
			total += ledger.lines[n][1]
		n -= 1
	return total


## Percent added to office rent by a connected tower (a linked metro station, #325). Read-only.
func rent_bonus_percent() -> int:
	return SynergyScript.rent_percent(SynergyScript.others_of(grid, rooms, tenancy.transit_linked(floors, rooms, grid)))


## The star rating the build gates use: the real rating, or the top rating while unlock_all is on.
## Views must gate on this, never on stars directly.
func unlocked_stars() -> int:
	return 5 if unlock_all else stars


## What the star rules ask about the tower now (keys as in StarRules.REQUIREMENTS). Read-only.
## Demands and the VIP verdict are real systems now (Demands, Vip).


## The wedding's per-tick step (#33). cathedral_ready scans the rooms, so it is read only on a day boundary and on the wedding day.
func run_wedding() -> void:
	if wedding.is_scheduled() or wedding.is_day():
		wedding.tick(clock, fire_burning(), (wedding.is_day() or clock.day_started) and cathedral_ready(), rooms.queued_on_floor(WeddingScript.LOBBY_FLOOR).size(), messages, tick, cheated, lot.id, modded)


## True while any room burns (a wedding day is called off by it, #33).
func fire_burning() -> bool:
	return not fire.burning_rooms().is_empty()


## True while the cathedral stands reached by a route and not burned out (the top-rank gate, #33).
func cathedral_ready() -> bool:
	for id in rooms.room_ids():
		if rooms.kind_of(id) == "cathedral":
			return not rooms.is_charred(id) and not rooms.is_cut_off(id)
	return false


## One pass over the rooms that count (not cut off, #368): {"kinds": kind -> count, "suites": n}. Derived per call.
func _room_scan() -> Dictionary:
	var kinds: Dictionary = {}
	var lists := rooms.kind_lists()
	for kind: String in lists:
		var n := 0
		for id: int in lists[kind]:
			if not rooms.is_cut_off(id):  # a room no route reaches counts for no star (#368)
				n += 1
		if n > 0:
			kinds[kind] = n
	if _suite_rev != rooms.layout_revision:
		_suite_ids = []
		for id: int in rooms.room_ids():
			if hotel.is_suite(id):
				_suite_ids.append(id)
		_suite_rev = rooms.layout_revision
	var suites := 0
	for id: int in _suite_ids:
		if not rooms.is_cut_off(id):
			suites += 1
	return {"kinds": kinds, "suites": suites}


func star_facts() -> Dictionary:
	var scan: Dictionary = _promote_scan if not _promote_scan.is_empty() else _room_scan()
	var kinds: Dictionary = scan["kinds"]
	var facts := {
		"population": permanent_population(), "security": int(kinds.get("security", 0)), "suites": int(scan["suites"]), "metro": int(kinds.get("metro", 0)),
		"demands_met": demands.all_met(),  # no open demand (transport demands will join them)
		"vip_good": vip.is_good(),
		"stars": stars, "cathedral": cathedral_ready(),
	}
	return facts


## The facts the demands read beyond the room counts (#541 adds the New Year's two).
func _demand_extras() -> Dictionary:
	return {"day": HotelScript.night_of(clock), "population": permanent_population(), "parking_working": _parking_spaces(), "recycling_short": 1 if recycling.short() else 0, "lunch_coverage": CommerceScript.lunch_coverage(rooms, commerce), "nye_rooms": 1 if new_year.rooms_short() else 0, "nye_food": 1 if new_year.food_wanted() else 0}


## The visible 4.5-star half step (#377, owner 2026-12-17): at 4 stars with the hospital wing serving. Derived from
## existing state, never saved or hashed, and read by no gate (stars stays an int 1 to 5).
func half_star() -> bool:
	return stars == 4 and HospitalScript.wing_serving(rooms, grid)


## Raises stars to what the tower now earns and logs one message per star gained. Never lowers.
## Runs every StarRules.CHECK_EVERY ticks; public so tests can call it at any tick. The cheap
## population test goes first so the room scan only runs when the next star is within reach.
func promote_stars() -> void:
	_promote_scan = _room_scan()  # the rooms do not change in here: one count for the demands and every star_facts below
	demands.update(rooms, stars, messages, tick, Rooms.PLACEABLE, _demand_extras(), _promote_scan["kinds"])
	var people_now := permanent_population()
	while stars < 5 and people_now >= StarRulesScript.population_for(stars + 1):
		if not StarRulesScript.meets(stars + 1, star_facts()):
			break
		stars += 1
		messages.add(tick, MessagesScript.STAR_PROMOTED, stars)
		records.note_star(stars, clock)
		demands.update(rooms, stars, messages, tick, Rooms.PLACEABLE, _demand_extras(), _promote_scan["kinds"])
	if stars == 5 and not wedding.top_rank():
		wedding.check(StarRulesScript.meets_top_rank(star_facts()), clock, messages, tick)
	_promote_scan = {}


## Grades every tenanted office and condo: A brings a friend, C leaves (see Evaluation). Runs once
## a day (Evaluation.EVALUATE_MINUTE); public so tests can call it.
func evaluate_tenants() -> void:
	for k in EvaluationScript.STEPS:
		evaluate_step(k)


## One step of the daily evaluation. _run_systems runs step k on the k-th tick of the evening period (#452), so a
## big tower does not spend one tick on all of them; evaluate_tenants runs them back to back.
func evaluate_step(k: int) -> void:
	match k:
		0:  # fills caches only: the layout-keyed ones the steps after it read
			districts.rebuild(grid, rooms)  # the mood step after it reads the districts as they stand now (#295)
			complaints.warm()
			word_of_mouth.warm()
			mood.warm(rooms, grid)
			grades.warm_modifiers(rooms)
		1:
			parcels.refresh(rooms, grid, people)  # who the parcel rooms serve now, for the mood term (#606)
			mood.unplaced_homes = ChildCareScript.unplaced_homes(life.child_ids(), ChildCareScript.places(rooms), people)  # children with no school place (#370)
			mood.update(rooms, grid, floors, grades, people)
		2: evaluation.evaluate(rooms, people, grades, grid, floors, tenancy, ledger, messages, rng, tick)
		3: evaluation.evaluate_moods(rooms, people, grades, grid, ledger, messages, tick)
		4: life.daily(self)
		5:
			apartments.daily(self)
			ChildCareScript.daily_crime(rooms, life.child_ids(), people, ledger, messages, tick, rng)  # petty crime from unplaced children (#370)
			commerce.evaluate(floors, rooms, grid, tenancy, rent, messages, tick)


## A person's mood factors as [reason, change] pairs, worst first, for the view. Read-only.
func mood_factors(i: int) -> Array[Array]:
	return mood.factors(rooms, grid, grades, people, MoodScript.floor_counts(people, grid, floors), i)


## Quality score 0 to 300 of a graded room (office, condo, hotel), or -1. Read-only, for the view.
func quality(room: int) -> int:
	return grades.quality(rooms, people, room)


## GradesScript.GRADE_A, GRADE_B or GRADE_C for a graded room, or GRADE_NONE. Read-only.
func grade(room: int) -> int:
	return grades.grade(rooms, people, room)


## Main complaint reason of a room (ComplaintsScript.NONE, NOISE, DISTANCE or RENT). Read-only.
func complaint_reason(room: int) -> int:
	return complaints.reason(room)


## Every complaint reason that applies to the room, most important first. Read-only.
func complaint_reasons(room: int) -> Array[int]:
	return complaints.reasons(room)


## Rent level 0 to 3 of a room (see Rent). Read-only, for the view.
func rent_level(room: int) -> int:
	return rent.level_of(room)


## Quarterly rent in dollars at the room's level, or 0 if not rentable. Read-only.
func rent_amount(room: int) -> int:
	return rent.rent_of(rooms, room)


## Deterministic 64-bit hash of the whole simulation state, RNG and queue included.
func state_hash() -> int:
	var h := HASH_OFFSET
	for value in _state_ints():
		h = _mix(h, value)
	return h


func _state_ints() -> Array[int]:
	var ints: Array[int] = [tick, rng.state, notes, stars]
	ints.append_array(clock.state_ints())
	ints.append(grid.occupant_count())
	ints.append_array(grid.state_ints())
	ints.append_array(ledger.state_ints())
	ints.append_array(floors.state_ints())
	ints.append_array(rooms.state_ints())
	ints.append_array(messages.state_ints())
	ints.append_array(people.state_ints())
	ints.append_array(grades.state_ints())
	ints.append_array(evaluation.state_ints())
	ints.append_array(names.state_ints())
	ints.append_array(rent.state_ints())
	ints.append_array(commerce.state_ints())
	ints.append_array(hotel.state_ints())
	ints.append_array(pests.state_ints())
	ints.append_array(housekeeping.state_ints())
	ints.append_array(recycling.state_ints())
	ints.append_array(vip.hash_ints())  # the #219 fields only once a notice has been opened
	ints.append_array(demands.state_ints())
	ints.append_array(events.state_ints())
	ints.append_array(fire.state_ints())
	ints.append_array(threat.state_ints())
	ints.append_array(mood.state_ints())
	ints.append_array(life.state_ints())
	ints.append_array(weather.hash_ints())  # empty on a dry day with the treasure unfound, so a quiet tower hashes as before
	ints.append_array(pipe.hash_ints())  # the three own events add nothing while they have never run, so a quiet tower hashes as before
	ints.append_array(stall.hash_ints())
	ints.append_array(festival.hash_ints())
	ints.append_array(new_year.hash_ints())  # empty until a New Year's Eve has been held or skipped
	ints.append_array(parade.hash_ints())  # empty until a parade has been held or skipped
	ints.append_array(fourth.hash_ints())  # empty until a Fourth of July has been held or skipped
	ints.append_array(wedding.hash_ints())
	ints.append_array(theatre.hash_ints())  # empty until a theatre has a film
	ints.append_array(crossing.state_ints())  # empty until someone has crossed between the towers (#712)
	ints.append_array(outings.state_ints(people))  # empty until the first day is planned (#713)
	ints.append_array(hospital.hash_ints())  # empty until an outside patient has been served (#703)
	ints.append_array(parcels.hash_ints())  # empty until a parcel room has served someone (#606)
	ints.append_array(districts.hash_ints())  # empty until a district has been announced (#295)
	ints.append_array(cogen.hash_ints())  # empty until the plant has missed a day or tripped out (#675)
	ints.append_array(solar.hash_ints(rooms))  # empty while no solar roof stands (#609)
	ints.append_array(tenant_requests.hash_ints())  # empty until the first roll (#584)
	ints.append_array(story_arcs.hash_ints())  # empty until the first story roll (#631)
	ints.append_array(rush_report.hash_ints())  # empty until a rush has had riders or give-ups (#582)
	ints.append_array(looks.hash_ints())  # empty until a look is chosen (#516)
	ints.append(last_refusal)
	if unlock_all:
		ints.append(1)  # Only while on, so a normal game hashes exactly as before.
	if cheated:
		ints.append(2)  # likewise (#39)
	if modded:
		ints.append(10)  # likewise: a vanilla tower hashes as before, a modded one carries its catalogue's fingerprint (#627)
		ints.append(CatalogueScript.fingerprint())
	if difficulty != DifficultyScript.NORMAL:
		ints.append(3 + difficulty)  # likewise (#380)
	if difficulty == DifficultyScript.CUSTOM:
		ints.append_array(custom)  # likewise (#639)
	if sandbox:
		ints.append(9)  # likewise (#639)
	ints.append_array(scenario.hash_ints())  # likewise (#583)
	if lot.id != LotScript.CLASSIC:
		ints.append_array([621, lot.id] as Array[int])  # likewise (#621): Classic hashes as before lots existed
	ints.append(_queue.size())
	for command in _queue:
		ints.append(command.tick)
		ints.append(command.kind)
		ints.append(command.args.size())
		ints.append_array(command.args)
	return ints


func _mix(h: int, value: int) -> int:
	for byte_index in 8:
		h = (h ^ ((value >> (byte_index * 8)) & 0xFF)) * HASH_PRIME
	return h


## Saves from before #361 hold a 32-wide metro station. It now spans the whole floor: a station with the floor to itself
## keeps its room id and is widened for free; one whose floor holds other rooms is removed and its old price ($1,000,000)
## refunded, with the usual "bulldozed" line in the log. A station already full width is left alone.
func _widen_old_station() -> void:
	for id in rooms.room_ids():
		if rooms.kind_of(id) != "metro":
			continue
		var run := grid.run_of(id)
		if run.is_empty() or run[2] >= grid.width:
			continue
		var level := run[0]
		var crowded := false
		for column in grid.width:
			var occupant := grid.cell_at(level, column)
			if occupant != Grid.EMPTY and occupant != id:
				crowded = true
				break
		if crowded:
			var kind_index := CatalogueScript.IDS.find("metro")
			rooms.destroy(grid, floors, id)
			people.remove_room(id)
			ledger.refund(tick, OLD_STATION_PRICE, kind_index)
			messages.add(tick, MessagesScript.ROOM_REMOVED, kind_index, level)
		else:
			grid.remove(id)
			grid.place(id, level, 0, grid.width)
			floors.fill_span(level, 0, grid.width - 1)
			rooms.layout_revision += 1


## Everything needed to resume the run exactly, including the RNG state.
func save() -> Dictionary:
	var queued: Array = []
	for command in _queue:
		queued.append([command.tick, command.kind, command.args.duplicate()])
	return {"version": SAVE_VERSION, "tick": tick, "rng_state": rng.state, "notes": notes, "stars": stars, "clock": clock.state_ints(), "grid": grid.state_ints(), "ledger": ledger.state_ints(), "floors": floors.state_ints(), "rooms": rooms.state_ints(), "messages": messages.state_ints(), "people": people.state_ints(), "grades": grades.state_ints(), "names": names.state_ints(), "rent": rent.state_ints(), "hotel": hotel.state_ints(), "pests": pests.state_ints(), "commerce": commerce.state_ints(), "housekeeping": housekeeping.state_ints(), "recycling": recycling.state_ints(), "vip": vip.state_ints(), "demands": demands.state_ints(), "events": events.state_ints(), "fire": fire.state_ints(), "threat": threat.state_ints(), "mood": mood.state_ints(), "life": life.state_ints(), "weather": weather.state_ints(), "pipe": pipe.state_ints(), "stall": stall.state_ints(), "festival": festival.state_ints(), "new_year": new_year.state_ints(), "parade": parade.state_ints(), "fourth": fourth.state_ints(), "wedding": wedding.state_ints(), "theatre": theatre.state_ints(), "hospital": hospital.state_ints(), "crossing": crossing.state_ints(), "outings": outings.state_ints(people), "parcels": parcels.state_ints(), "districts": districts.state_ints(), "looks": looks.state_ints(), "rush_report": rush_report.state_ints(), "tenant_requests": tenant_requests.state_ints(), "solar": solar.state_ints(), "cogen": cogen.state_ints(), "records": records.state_ints(), "story_arcs": story_arcs.state_ints(), "evaluation": evaluation.state_ints(), "cheated": 1 if cheated else 0, "mods": CatalogueScript.mod_names().duplicate(), "mod_fingerprint": CatalogueScript.fingerprint(), "mod_kinds": CatalogueScript.mod_kinds().duplicate(), "difficulty": difficulty, "lot": lot.id, "custom": custom, "sandbox": 1 if sandbox else 0, "scenario": scenario.state_ints(), "last_refusal": last_refusal, "queue": queued, "routes": trips.routes_ints(people)}


## Replaces this tower's state with a save() result. Returns false, changing nothing, if
## the data is not a supported save: every part is validated before any field is assigned.
func load_state(data: Dictionary) -> bool:
	if data.get("version", 0) != SAVE_VERSION:
		data = SaveMigrationScript.migrate(data, SAVE_VERSION)  # older saves are upgraded step by step (#395)
		if data.is_empty():
			return false
	if CatalogueScript.save_problem(data) != "":  # the catalogue a tower runs on is part of its input (#627)
		return false
	_reach_valid = false  # the loaded rooms are checked afresh
	for key in ["tick", "rng_state", "notes", "last_refusal"]:
		if typeof(data.get(key)) != TYPE_INT:
			return false
	# "stars" is absent in saves from before the sim held it: those load at the start rating.
	var loaded_stars: Variant = data.get("stars", START_STARS)
	if typeof(loaded_stars) != TYPE_INT or loaded_stars < 1 or loaded_stars > 5:
		return false
	var loaded_cheated: Variant = data.get("cheated", 0)
	if typeof(loaded_cheated) != TYPE_INT or (loaded_cheated != 0 and loaded_cheated != 1):
		return false
	var loaded_difficulty: Variant = data.get("difficulty", DifficultyScript.DEFAULT)
	if not DifficultyScript.is_valid(loaded_difficulty):
		return false
	var loaded_custom: Variant = data.get("custom", [])
	if loaded_difficulty == DifficultyScript.CUSTOM:
		if not DifficultyScript.valid_custom(loaded_custom):
			return false
	elif not (loaded_custom is Array and loaded_custom.is_empty()):
		return false
	var loaded_sandbox: Variant = data.get("sandbox", 0)
	if typeof(loaded_sandbox) != TYPE_INT or (loaded_sandbox != 0 and loaded_sandbox != 1):
		return false
	var loaded_lot_id: Variant = data.get("lot", LotScript.CLASSIC)  # the migration adds it; absent means Classic (#621)
	if not LotScript.is_valid(loaded_lot_id):
		return false
	var loaded_lot := lot if loaded_lot_id == lot.id else LotScript.new(loaded_lot_id)
	var clock_ints: Variant = data.get("clock")
	var grid_ints: Variant = data.get("grid")
	var ledger_ints: Variant = data.get("ledger")
	var floors_ints: Variant = data.get("floors")
	var rooms_ints: Variant = data.get("rooms")
	var messages_ints: Variant = data.get("messages")
	var people_ints: Variant = data.get("people")
	var names_ints: Variant = data.get("names")
	var grades_ints: Variant = data.get("grades")
	var rent_ints: Variant = data.get("rent")
	var hotel_ints: Variant = data.get("hotel")
	var pests_ints: Variant = data.get("pests")
	var housekeeping_ints: Variant = data.get("housekeeping")
	var recycling_ints: Variant = data.get("recycling")
	var vip_ints: Variant = data.get("vip")
	var evaluation_ints: Variant = data.get("evaluation")
	var demands_ints: Variant = data.get("demands")
	var commerce_ints: Variant = data.get("commerce")
	var events_ints: Variant = data.get("events")
	var fire_ints: Variant = data.get("fire")
	var threat_ints: Variant = data.get("threat")
	var mood_ints: Variant = data.get("mood")
	var life_ints: Variant = data.get("life")
	var weather_ints: Variant = data.get("weather")
	var pipe_ints: Variant = data.get("pipe")
	var stall_ints: Variant = data.get("stall")
	var festival_ints: Variant = data.get("festival")
	var new_year_ints: Variant = data.get("new_year")
	var parade_ints: Variant = data.get("parade")
	var fourth_ints: Variant = data.get("fourth")
	var wedding_ints: Variant = data.get("wedding")
	var theatre_ints: Variant = data.get("theatre")
	var hospital_ints: Variant = data.get("hospital")
	var parcels_ints: Variant = data.get("parcels")
	var looks_ints: Variant = data.get("looks")
	var rush_report_ints: Variant = data.get("rush_report")
	var tenant_requests_ints: Variant = data.get("tenant_requests")
	var story_arcs_ints: Variant = data.get("story_arcs")
	var solar_ints: Variant = data.get("solar")
	var cogen_ints: Variant = data.get("cogen")
	var records_ints: Variant = data.get("records")
	var crossing_ints: Variant = data.get("crossing", [])  # absent before #712: nobody has crossed yet
	var outings_ints: Variant = data.get("outings", [])  # absent before #713: no outing planned
	var districts_ints: Variant = data.get("districts")
	var scenario_ints: Variant = data.get("scenario")
	if not (solar_ints is Array and SolarScript.valid_ints(solar_ints)):
		return false
	if not (cogen_ints is Array and CogenScript.valid_ints(cogen_ints)):
		return false
	if not (records_ints is Array and RecordsScript.valid_ints(records_ints)):
		return false
	if not CrossingScript.valid_ints(crossing_ints) or not OutingsScript.valid_ints(outings_ints):
		return false
	if not (scenario_ints is Array and ScenarioScript.valid_ints(scenario_ints)):
		return false
	var queue_data: Variant = data.get("queue")
	var routes_data: Variant = data.get("routes", [])  # absent before #636: those trips find their routes again
	if not (clock_ints is Array and grid_ints is Array and ledger_ints is Array and floors_ints is Array and rooms_ints is Array and messages_ints is Array and people_ints is Array and grades_ints is Array and names_ints is Array and rent_ints is Array and hotel_ints is Array and commerce_ints is Array and housekeeping_ints is Array and recycling_ints is Array and vip_ints is Array and pests_ints is Array and evaluation_ints is Array and demands_ints is Array and events_ints is Array and fire_ints is Array and threat_ints is Array and mood_ints is Array and life_ints is Array and weather_ints is Array and pipe_ints is Array and stall_ints is Array and festival_ints is Array and new_year_ints is Array and parade_ints is Array and fourth_ints is Array and wedding_ints is Array and theatre_ints is Array and hospital_ints is Array and parcels_ints is Array and looks_ints is Array and rush_report_ints is Array and tenant_requests_ints is Array and story_arcs_ints is Array and districts_ints is Array and queue_data is Array):
		return false
	var loaded_grid := Grid.new(loaded_lot)
	if not Clock.valid_ints(clock_ints) or not loaded_grid.load_ints(grid_ints) or not LedgerScript.valid_ints(ledger_ints) or not FloorsScript.valid_ints(floors_ints, loaded_lot):
		return false
	if not RoomsScript.valid_ints(rooms_ints, loaded_grid):
		return false
	if not MessagesScript.valid_ints(messages_ints):
		return false
	if not PeopleScript.valid_ints(people_ints):
		return false
	if not GradesScript.valid_ints(grades_ints) or not NamesScript.valid_ints(names_ints) or not EvaluationScript.valid_ints(evaluation_ints):
		return false
	if not RentScript.valid_ints(rent_ints) or not HotelScript.valid_ints(hotel_ints) or not CommerceScript.valid_ints(commerce_ints) or not HousekeepingScript.valid_ints(housekeeping_ints) or not RecyclingScript.valid_ints(recycling_ints) or not VipScript.valid_ints(vip_ints) or not PestsScript.valid_ints(pests_ints) or not DemandsScript.valid_ints(demands_ints) or not EventsScript.valid_ints(events_ints) or not FireScript.valid_ints(fire_ints) or not ThreatScript.valid_ints(threat_ints) or not MoodScript.valid_ints(mood_ints) or not LifeScript.valid_ints(life_ints) or not WeatherScript.valid_ints(weather_ints):
		return false
	if not PipeScript.valid_ints(pipe_ints) or not StallScript.valid_ints(stall_ints) or not FestivalScript.valid_ints(festival_ints) or not NewYearScript.valid_ints(new_year_ints) or not ParadeScript.valid_ints(parade_ints) or not FourthScript.valid_ints(fourth_ints) or not WeddingScript.valid_ints(wedding_ints) or not TheatreScript.valid_ints(theatre_ints) or not HospitalScript.valid_ints(hospital_ints) or not ParcelsScript.valid_ints(parcels_ints) or not LooksScript.valid_ints(looks_ints) or not RushReportScript.valid_ints(rush_report_ints) or not TenantRequestsScript.valid_ints(tenant_requests_ints) or not StoryArcsScript.valid_ints(story_arcs_ints) or not DistrictsScript.valid_ints(districts_ints):
		return false
	if not TripsScript.valid_routes(routes_data):
		return false
	var loaded_queue: Array[Command] = []
	for entry in queue_data:
		if not (entry is Array and entry.size() == 3 and entry[2] is Array):
			return false
		if typeof(entry[0]) != TYPE_INT or typeof(entry[1]) != TYPE_INT:
			return false
		var command_args: Array[int] = []
		for arg in entry[2]:
			if typeof(arg) != TYPE_INT:
				return false
			command_args.append(arg)
		loaded_queue.append(Command.make(entry[0], entry[1], command_args))
	clock.load_ints(clock_ints)
	if loaded_lot != lot:
		_set_lot(loaded_lot)  # the floors and rooms take the saved lot before they load
	grid = loaded_grid
	var loaded_ledger := LedgerScript.new()
	loaded_ledger.load_ints(ledger_ints)
	ledger = loaded_ledger
	floors.load_ints(floors_ints)
	rooms.load_ints(rooms_ints)
	messages.load_ints(messages_ints)
	people.load_ints(people_ints)
	people.today = AgeingScript.day_of(clock)
	grades.load_ints(grades_ints)
	evaluation.load_ints(evaluation_ints)
	names.load_ints(names_ints)
	rent.load_ints(rent_ints)
	commerce.load_ints(commerce_ints)
	hotel.load_ints(hotel_ints)
	pests.load_ints(pests_ints)
	housekeeping.load_ints(housekeeping_ints)
	recycling.load_ints(recycling_ints)
	vip.load_ints(vip_ints)
	demands.load_ints(demands_ints)
	events.load_ints(events_ints)
	fire.load_ints(fire_ints)
	people.remove_rooms(rooms.charred)  # a charred room is empty (#486): saves from before the retiree fix may hold a resident in one
	threat.load_ints(threat_ints)
	mood.load_ints(mood_ints)
	life.load_ints(life_ints)
	weather.load_ints(weather_ints)
	pipe.load_ints(pipe_ints)
	stall.load_ints(stall_ints)
	festival.load_ints(festival_ints)
	new_year.load_ints(new_year_ints)
	parade.load_ints(parade_ints)
	fourth.load_ints(fourth_ints)
	wedding.load_ints(wedding_ints)
	theatre.load_ints(theatre_ints)
	hospital.load_ints(hospital_ints)
	crossing.load_ints(crossing_ints)
	outings.load_ints(outings_ints, people)
	parcels.load_ints(parcels_ints)
	looks.load_ints(looks_ints, rooms)
	rush_report.load_ints(rush_report_ints)
	tenant_requests.load_ints(tenant_requests_ints)
	story_arcs.load_ints(story_arcs_ints)
	solar.load_ints(solar_ints)
	cogen.load_ints(cogen_ints)
	records.load_ints(records_ints)
	districts.load_ints(districts_ints)
	theatre.rebuild_audience(people)
	hospital.rebuild_members(people, clock)
	parcels.rebuild_members(people)
	parcels.refresh(rooms, grid, people)
	last_refusal = data["last_refusal"]
	tick = data["tick"]
	rng.state = data["rng_state"]
	notes = data["notes"]
	stars = loaded_stars
	cheated = loaded_cheated == 1
	modded = CatalogueScript.is_modded()
	var custom_in: Array[int] = []
	custom_in.assign(loaded_custom)
	scenario.load_ints(scenario_ints)  # before the difficulty: a Hard scenario reads its own money row (#690)
	set_difficulty(loaded_difficulty as int, custom_in)
	sandbox = loaded_sandbox == 1
	scenario.counts = counts_for_scenarios()
	_queue = loaded_queue
	trips.resume(clock)
	trips.load_routes(routes_data)
	_widen_old_station()  # a v58 or older 32-wide station spans the floor now (#361)
	refresh_reach()  # derived, so it is found again for the loaded rooms (#368)
	districts.rebuild(grid, rooms)  # likewise (#295)
	return true
