extends RefCounted
## The parcel room (#606, our own design; every number a tunable, see parcels.gd). Couriers come on weekdays at midday, one per
## 20 office and condo people above 100. With no parcel room each rides to the tenant's room and back as a real trip; a parcel
## room takes the parcels of up to 300 people with no ride, and above that the rest still ride. Served tenants get +2 mood.
## The room's catalogue row and placement, the save step and round trip, and a deterministic replay.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const Floors := preload("res://scripts/sim/floors.gd")
const Rooms := preload("res://scripts/sim/rooms.gd")
const People := preload("res://scripts/sim/people.gd")
const Parcels := preload("res://scripts/sim/parcels.gd")
const Mood := preload("res://scripts/sim/mood.gd")
const Rush := preload("res://scripts/sim/rush.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const ToolbarScript := preload("res://scripts/view/toolbar.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const DetailScenes := preload("res://scripts/view/detail_scenes.gd")
const DetailRooms := preload("res://scripts/view/detail_rooms.gd")
const Palette := preload("res://scripts/view/palette.gd")
const Helper := preload("res://tests/test_theatre.gd")

const DAY_TICKS := 2550
const WD1 := 0
const WE := 4
const NOON := 720


## A tower with a local elevator to floor 6, `offices` offices on floors 3 and 4 with `each` workers apiece (added directly, so
## the count is exact), and `rooms_n` parcel rooms beside the lobby on floor 1.
static func _tower(offices: int, each: int, rooms_n: int = 0) -> TowerSim:
	var t: TowerSim = Helper._tower(6)
	for k in offices:
		assert(Helper._put(t, "office", 3 + k / 10, 110 + 9 * (k % 10)) == Rooms.OK, "the office places")
	for room: int in t.rooms.room_ids():
		if t.rooms.kind_of(room) == "office":
			for n in each:
				t.people.add_person(People.NONE, room, t.rng)
	for k in rooms_n:
		assert(Helper._put(t, "parcel_room", 1, 200 + 8 * k) == Rooms.OK, "the parcel room places")
	return t


## Sets the clock to the start of day `day` and steps to the given minute of the day.
static func _to(t: TowerSim, day: int, minute: int) -> void:
	t.clock.set_to_tick(day * DAY_TICKS)
	_until(t, minute)


static func _until(t: TowerSim, minute: int) -> void:
	var guard := 0
	while t.clock.minute_of_day() != minute and guard < 2 * DAY_TICKS:
		t.step()
		guard += 1


static func _couriers(t: TowerSim) -> int:
	var n := 0
	for i in t.people.count():
		if t.people.is_courier(i):
			n += 1
	return n


static func _tenants(t: TowerSim) -> int:
	return int(Parcels.plan(Parcels.tenant_counts(t.rooms, t.people), 0, 0)["tenants"])


static func run(check: Callable) -> void:
	_catalogue(check)
	_rules(check)
	_weekdays(check)
	_riders(check)
	_with_room(check)
	_capacity(check)
	_mood(check)
	_save(check)


static func _catalogue(check: Callable) -> void:
	var row: Dictionary = Catalogue.row("parcel_room")
	check.call(Catalogue.star("parcel_room") == 2 and int(row["width"]) == 8 and Catalogue.cost("parcel_room") == 40000 and int(row["staff"]) == 1 and int(row["upkeep"]) == 2000, "parcel: star 2, 8 wide, $40,000, 1 staff, $2,000 upkeep")
	check.call(int(row["placement"]) == Catalogue.PLACE_LOBBY_FLOORS and Rooms.PLACEABLE.has("parcel_room") and Catalogue.display_name("parcel_room") == "Parcel Room", "parcel: lobby floors only, placeable, named")
	var in_menu := 0
	for category: Array in ToolbarScript.CATEGORIES:
		if (category[1] as Array).has("parcel_room"):
			in_menu += 1
	check.call(in_menu == 1 and ToolbarScript.TOOL_TIPS.has("parcel_room") and String(ToolbarScript.TOOL_TIPS["parcel_room"]).contains("$40,000"), "parcel: in the build menu once, with a tip")
	check.call(ToolbarScript.item_state("parcel_room", 1)["locked"] and not ToolbarScript.item_state("parcel_room", 2)["locked"], "parcel: locked below 2 stars")
	check.call(DetailScenes.PALETTES.has("parcel_room") and DetailRooms._palette("parcel_room", Palette.hue(RoomRecipes.hue_key("parcel_room"))).size() >= 5, "parcel: Detailed has a shell palette for it (without one the Detailed draw errors on every frame)")
	check.call(RoomRecipes.has("parcel_room") and not RoomRecipes.is_placeholder("parcel_room"), "parcel: drawn with its own native shapes")
	var t: TowerSim = Helper._tower(4)
	check.call(t.rooms.check_place(t.grid, t.floors, "parcel_room", 1, 200)["reason"] == Rooms.OK, "parcel: goes beside the lobby on floor 1")
	check.call(t.rooms.check_place(t.grid, t.floors, "parcel_room", 3, 110)["reason"] == Rooms.NOT_LOBBY_FLOOR and Ghost.ROOM_TEXT.has(Rooms.NOT_LOBBY_FLOOR), "parcel: refused on an ordinary floor, with words for it")
	check.call(t.rooms.check_place(t.grid, t.floors, "parcel_room", -2, 110)["reason"] != Rooms.OK, "parcel: never below ground")
	check.call(t.rooms.check_place(t.grid, t.floors, "parcel_room", 1, 250)["reason"] == Rooms.NOT_ON_LOBBY, "parcel: on floor 1 it must touch the lobby")
	check.call(t.rooms.check_place(t.grid, t.floors, "parcel_room", 1, 200, 1)["reason"] == Rooms.NEEDS_STARS, "parcel: refused at 1 star")
	# A sky lobby floor (15) takes it once the lobby is built there; floor 14 and the bare floor 15 still refuse.
	var tall: TowerSim = Helper._tower(16)
	check.call(tall.rooms.check_place(tall.grid, tall.floors, "parcel_room", 15, 130)["reason"] == Rooms.NOT_LOBBY_FLOOR, "parcel: refused on floor 15 before it has a sky lobby (the room stands beside the lobby cells, not on them)")
	check.call(tall.floors.build_lobby(tall.ledger, 0, 15, 100, 119, 1, tall.grid) == Floors.OK, "parcel: the floor-15 sky lobby builds")
	check.call(tall.floors.is_lobby_floor(15), "parcel: floor 15 is a lobby floor once built")
	check.call(tall.rooms.check_place(tall.grid, tall.floors, "parcel_room", 15, 130)["reason"] == Rooms.OK, "parcel: goes on a sky lobby floor (15)")
	check.call(Helper._put(tall, "parcel_room", 15, 130) == Rooms.OK and Helper._room(tall, "parcel_room") >= 0, "parcel: is built on the sky lobby floor")
	check.call(tall.rooms.check_place(tall.grid, tall.floors, "parcel_room", 14, 130)["reason"] == Rooms.NOT_LOBBY_FLOOR, "parcel: refused on floor 14, off the lobby floors")


static func _rules(check: Callable) -> void:
	check.call(Parcels.couriers_for(100) == 0 and Parcels.couriers_for(101) == 5 and Parcels.couriers_for(120) == 6 and Parcels.couriers_for(400) == 20 and Parcels.couriers_for(0) == 0, "rules: no courier at 100 people or fewer, then one per 20 (101 -> 5, 120 -> 6, 400 -> 20)")
	var counts := {1000: 20, 1001: 20, 1002: 20, 1003: 20, 1004: 20, 1005: 20}
	var none: Dictionary = Parcels.plan(counts, 0, 0)
	check.call(none["couriers"] == 6 and none["riding"] == 6 and none["stops"].size() == 6 and none["served"] == 0, "rules: with no room all 6 couriers ride")
	var one: Dictionary = Parcels.plan(counts, 1, 0)
	check.call(one["couriers"] == 6 and one["riding"] == 0 and one["served"] == 6 and one["served_people"] == 120, "rules: one room takes all 120 people, nobody rides")
	var big := {}
	for k in 20:
		big[2000 + k] = 20
	var over: Dictionary = Parcels.plan(big, 1, 0)
	check.call(over["couriers"] == 20 and over["served"] == 15 and over["riding"] == 5 and over["served_people"] == 300, "rules: 400 people, one room: 300 served, the other 5 couriers ride")
	check.call(Parcels.plan(big, 2, 0)["riding"] == 0, "rules: a second room takes the rest")
	var small := {1000: 50, 1001: 50}
	check.call(Parcels.plan(small, 1, 0)["couriers"] == 0 and Parcels.plan(small, 1, 0)["served_rooms"].is_empty(), "rules: 100 people get no courier and no service")
	check.call(Parcels.plan(big, 0, 0)["stops"] != Parcels.plan(big, 0, 1)["stops"], "rules: the stops move a room along each day")
	check.call(Parcels.plan(big, 0, 2) == Parcels.plan(big, 0, 2), "rules: the same input gives the same delivery")
	check.call(Parcels.SPAWN_MINUTE >= 660 and Parcels.SPAWN_MINUTE < 840 and Rush.LUNCH == 3, "rules: couriers set out inside the lunch period (11:00 to 14:00)")


static func _weekdays(check: Callable) -> void:
	for day in 5:
		var t := _tower(20, 6)  # 120 office workers
		check.call(_tenants(t) == 120, "weekdays: the tower has 120 tenants")
		_to(t, day, NOON + 2)
		var expect := 6 if day != WE else 0
		check.call(_couriers(t) == expect and t.parcels.courier_count() == expect, "weekdays: day %d sends %d couriers (one per 20 of 120)" % [day, expect])
	var quiet := _tower(16, 6)  # 96 workers
	_to(quiet, WD1, NOON + 2)
	check.call(_tenants(quiet) == 96 and _couriers(quiet) == 0, "weekdays: 96 people is under the threshold, so no courier")
	var edge := _tower(17, 6)  # 102 workers
	_to(edge, WD1, NOON + 2)
	check.call(_tenants(edge) == 102 and _couriers(edge) == 5, "weekdays: 102 people get 5 couriers")


static func _riders(check: Callable) -> void:
	var t := _tower(20, 6)
	var base := t.people.count()
	_to(t, WD1, NOON - 1)
	check.call(_couriers(t) == 0 and t.clock.period() == Rush.LUNCH, "riders: nobody before noon, which is inside the lunch rush")
	_until(t, NOON + 1)
	check.call(_couriers(t) == 6 and t.people.count() == base + 6, "riders: six real people join the tower")
	check.call(t.permanent_population() == base, "riders: couriers are never in the permanent population")
	var homeless := true
	for i in t.people.count():
		if t.people.is_courier(i):
			homeless = homeless and t.people.home_of(i) == People.NONE and t.people.work_of(i) == People.NONE and t.people.goal_of(i) == People.DEST_PARCEL and t.rooms.kind_of(t.people.goal_room(i)) == "office"
	check.call(homeless, "riders: each courier is bound for a tenant's office and has no home or work")
	var rode := 0
	var arrived := 0
	var minute_now := t.clock.minute_of_day()
	while minute_now < Parcels.CLEAR_MINUTE + 3 and (minute_now >= NOON or minute_now < 100):
		t.step()
		rode = maxi(rode, t.people.riding_count())
		for i in t.people.count():
			if t.people.is_courier(i) and t.people.location_of(i) == t.people.courier_target(i):
				arrived += 1
		minute_now = t.clock.minute_of_day()
	check.call(arrived > 0, "riders: couriers reach the tenant's room")
	check.call(_couriers(t) == 0 and t.parcels.courier_count() == 0 and t.people.count() == base, "riders: every courier is back outside and gone by 14:00")
	check.call(rode > 0, "riders: couriers load the elevators as real trips (a car carried riders)")


static func _with_room(check: Callable) -> void:
	var t := _tower(20, 6, 1)
	var room: int = Helper._room(t, "parcel_room")
	check.call(room >= 0 and Parcels.is_open(t.rooms, t.grid, room), "room: a parcel room stands and works beside the lobby")
	var base := t.people.count()
	_to(t, WD1, NOON + 2)
	check.call(_couriers(t) == 0 and t.people.count() == base, "room: with a room in the tower no courier rides")
	check.call(t.parcels.served_by(room) == 120 and t.parcels.couriers_today == 6 and t.parcels.rode_today == 0, "room: its count is the 120 people it served, and nobody rode")
	var ride := 0
	for n in 400:
		t.step()
		ride = maxi(ride, t.people.riding_count())
	var plain := _tower(20, 6)
	_to(plain, WD1, NOON + 2)
	var plain_ride := 0
	for n in 400:
		plain.step()
		plain_ride = maxi(plain_ride, plain.people.riding_count())
	check.call(ride <= plain_ride, "room: the room's tower never carries more riders than the same tower without one (%d, %d)" % [ride, plain_ride])


static func _capacity(check: Callable) -> void:
	var one := _tower(20, 20, 1)  # 400 office workers
	var room: int = Helper._room(one, "parcel_room")
	_to(one, WD1, NOON + 2)
	check.call(_tenants(one) == 400 and one.parcels.couriers_today == 20, "capacity: 400 people send 20 couriers")
	check.call(_couriers(one) == 5 and one.parcels.rode_today == 5 and one.parcels.served_by(room) == 300, "capacity: one room serves 300 and the other 5 couriers ride")
	var two := _tower(20, 20, 2)
	_to(two, WD1, NOON + 2)
	check.call(_couriers(two) == 0 and two.parcels.rode_today == 0, "capacity: a second room takes the rest, nobody rides")
	var total := 0
	for id: int in two.rooms.room_ids():
		total += two.parcels.served_by(id)
	check.call(total == 400, "capacity: the two rooms' counts add up to the 400 people served")
	var none := _tower(20, 20)
	_to(none, WD1, NOON + 2)
	check.call(_couriers(none) == 20, "capacity: with no room all 20 ride")


static func _mood(check: Callable) -> void:
	var t := _tower(20, 6, 1)
	t.parcels.refresh(t.rooms, t.grid, t.people)
	var found := false
	var office: int = Helper._room(t, "office")
	var person := -1
	for i in t.people.count():
		if t.people.work_of(i) == office:
			person = i
			break
	for factor: Array in t.mood_factors(person):
		if factor[0] == Mood.REASON_PARCELS and factor[1] == 2:
			found = true
	check.call(found, "mood: a served tenant gets +2 mood")
	var bare := _tower(20, 6)
	bare.parcels.refresh(bare.rooms, bare.grid, bare.people)
	var bare_has := false
	for factor: Array in bare.mood_factors(person):
		if factor[0] == Mood.REASON_PARCELS:
			bare_has = true
	check.call(not bare_has, "mood: no room, no bonus and no penalty")
	var few := _tower(10, 6, 1)  # 60 people: no couriers, so nobody is served
	few.parcels.refresh(few.rooms, few.grid, few.people)
	var few_has := false
	for factor: Array in few.mood_factors(person):
		if factor[0] == Mood.REASON_PARCELS:
			few_has = true
	check.call(not few_has, "mood: a tower under the threshold is not served")


static func _save(check: Callable) -> void:
	check.call(TowerSim.SAVE_VERSION >= 70 and Migration.can_migrate(69, 70), "save: version 70 or later with a step from 69")
	var stepped: Dictionary = Migration.upgrade_step(69, {"version": 69})
	check.call(int(stepped.get("version", 0)) == 70 and stepped.get("parcels") == [-1, 0], "save: the step from 69 adds the parcels at rest")
	var again: Dictionary = Migration.upgrade_step(69, {"version": 69, "parcels": [5, 1, 1000, 40]})
	check.call(again.get("parcels") == [5, 1, 1000, 40], "save: the step is idempotent and keeps parcels already there")
	check.call(Parcels.valid_ints([-1, 0]) and Parcels.valid_ints([5, 1, 1000, 40]) and not Parcels.valid_ints([5, 1, 1000, 400]) and not Parcels.valid_ints([5, 1, 1000]) and not Parcels.valid_ints([5000, 0]), "save: the saved ints are checked")
	var a := _tower(20, 6, 1)
	var b := _tower(20, 6, 1)
	_to(a, WD1, NOON + 2)
	_to(b, WD1, NOON + 2)
	check.call(a.state_hash() == b.state_hash(), "save: two runs of the same tower agree")
	var quiet := _tower(20, 6)
	var quiet_hash := quiet.state_hash()
	check.call(quiet.parcels.hash_ints().is_empty(), "save: a tower with no parcel room hashes nothing for them")
	check.call(not a.parcels.hash_ints().is_empty() and a.state_hash() != quiet_hash, "save: the room's count is in the hash")
	var riding := _tower(20, 20, 1)  # 400 people: five couriers ride while a room serves 300
	_to(riding, WD1, NOON + 5)
	check.call(riding.parcels.courier_count() == 5, "save: a tower with couriers mid-trip to save")
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(riding.save()) and copy.state_hash() == riding.state_hash(), "save: a tower with a parcel room and couriers survives save and load")
	check.call(copy.parcels.courier_count() == 5 and copy.parcels.state_ints() == riding.parcels.state_ints() and copy.permanent_population() == riding.permanent_population(), "save: the couriers and the room's count are found again")
	for n in 600:
		riding.step()
		copy.step()
	check.call(copy.state_hash() == riding.state_hash(), "save: the loaded tower and the original keep agreeing through the delivery")
