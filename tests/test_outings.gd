extends RefCounted
## Days in the tower (#713 part 2): residents' real outings by life stage and time, the 25% cap, quieter weekends, children
## away by day and home in the afternoon, the takings that stay within 5% with outings on and off, the hash, and save and load.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Commerce := preload("res://scripts/sim/commerce.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const People := preload("res://scripts/sim/people.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Outings := preload("res://scripts/sim/outings.gd")
const Ageing := preload("res://scripts/sim/ageing.gd")

const DAY_TICKS := 2550
const AGES: Array[int] = [10, 25, 40, 58, 70]  ## One age in each life stage: child, young adult, adult, senior, elder.
const YEAR_DAYS := 20  ## A seeded 20-day year: the days the takings are compared over.


## Lobby on floors 1-2; floor 3 holds the condo, a gym, a grocery and a shop, floor 4 three offices, floor 5 a roof deck. Stairs
## link the floors. `each` residents of every stage live in the condo; `workers` people work in the offices.
static func _tower(seed_value: int, each: int, workers: int = 0) -> TowerSim:
	var t := TowerSim.new(seed_value, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 163, 2)
	t.floors.fill_span(3, 100, 163)
	t.floors.fill_span(4, 100, 163)
	t.floors.fill_span(5, 100, 163)
	for spec: Array in [["condo", 3, 100], ["gym", 3, 116], ["grocery", 3, 132], ["retail", 3, 152], ["office", 4, 100], ["office", 4, 109], ["office", 4, 118], ["roof_deck", 5, 100]]:
		var placed: int = t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find(spec[0]), spec[1], spec[2])
		assert(placed == 0, "%s places" % spec[0])
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 3, 108)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 4, 112)
	var condo := _room(t, "condo")
	var offices: Array[int] = []
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == "office":
			offices.append(id)
	for n in workers:
		t.people.add_person(People.NONE, offices[n % offices.size()], t.rng)
	for age in AGES:
		for n in each:
			t.people.add_person(condo, People.NONE, t.rng, age)
	return t


static func _room(t: TowerSim, kind: String) -> int:
	for id in t.rooms.room_ids():
		if t.rooms.kind_of(id) == kind:
			return id
	return -1


## Steps until the clock is at a minute of a day (0 to 3 weekdays, 4 the weekend), from where it stands or from that day's start.
static func _to(t: TowerSim, day: int, minute: int) -> void:
	if t.clock.minute_of_day() > minute or t.clock.day_of_week() != day:
		t.clock.set_to_tick(day * DAY_TICKS)
	var n := 0
	while t.clock.minute_of_day() < minute and n < DAY_TICKS:
		t.step()
		n += 1


static func _stage(t: TowerSim, i: int) -> int:
	return Ageing.stage_of(t.people.age_of(i))


## The indexes of the people with a plan of this kind now.
static func _planned(t: TowerSim, kind: String) -> Array[int]:
	var out: Array[int] = []
	var code := Outings.kind_code(kind)
	for i in t.people.count():
		var plan := t.people.outing_of(t.people.id_at(i))
		if not plan.is_empty() and plan[People.OUT_KIND] == code:
			out.append(i)
	return out


static func run(check: Callable) -> void:
	_data(check)
	_stage_and_time(check)
	_caps(check)
	_children(check)
	_real_walks(check)
	_takings(check)
	_determinism_and_saves(check)


static func _data(check: Callable) -> void:
	var ok := true
	for row: Array in Outings.SLOTS:
		var free := Outings.FREE_KINDS.has(row[1])
		var found := false
		for meal: Array in Commerce.MEALS:
			found = found or (meal[0] == row[0] and meal[3] == row[1])
		ok = ok and (found != free) and (row[3] as Array).size() == 5 and Outings.KIND_NAMES.has(row[1])
		if free:
			ok = ok and Outings.FREE_MINUTES.has(row[0])
	check.call(ok, "every shop slot is a meal of Commerce.MEALS at its minute, every free slot is in FREE_MINUTES, five stage weights each")
	check.call(Outings.WEEKEND_SHARE_PERCENT < Outings.SHARE_PERCENT and Outings.SHARE_PERCENT == 25 and Outings.MAX_PER_DAY == 2, "the weekday share is 25%, the weekend's lower, a person goes out at most twice")


static func _stage_and_time(check: Callable) -> void:
	var t := _tower(42, 8)
	_to(t, 0, 400)
	t.outings.slot_share_percent = 100
	var seniors := t.outings.pick("grocery", 480, Clock.WD1, 1000, t.people, t.rooms)
	var all_old := not seniors.is_empty()
	for i in seniors:
		all_old = all_old and _stage(t, i) >= Ageing.STAGE_SENIOR
	check.call(all_old, "the morning grocery slot takes only seniors and elders (%d people)" % seniors.size())
	var evening := t.outings.pick("gym", 1080, Clock.WD1, 1000, t.people, t.rooms)
	var young := 0
	var old := 0
	var children := 0
	for i in evening:
		young += 1 if _stage(t, i) == Ageing.STAGE_YOUNG_ADULT else 0
		old += 1 if _stage(t, i) == Ageing.STAGE_ELDER else 0
		children += 1 if _stage(t, i) == Ageing.STAGE_CHILD else 0
	check.call(young > 0 and young > old and children == 0, "the evening gym slot goes to young adults first and never to children (young %d, elders %d)" % [young, old])
	check.call(t.outings.pick("gym", 1081, Clock.WD1, 1000, t.people, t.rooms).is_empty(), "a minute that is no meal's has no slot")
	check.call(Outings.slot_of("gym", 1080, true) < 0 and Outings.slot_of("gym", 720, false) < 0, "the weekday evening gym slot is not a weekend slot, nor the weekend's noon gym a weekday's")
	var weekend := _tower(42, 8)
	_to(weekend, 4, 700)
	weekend.outings.slot_share_percent = 100
	var families := weekend.outings.pick("pizza", 720, Clock.WE, 1000, weekend.people, weekend.rooms)
	families.append_array(weekend.outings.pick("retail", 750, Clock.WE, 1000, weekend.people, weekend.rooms))
	var kids := 0
	var grown := 0
	for i in families:
		if _stage(weekend, i) == Ageing.STAGE_CHILD:
			kids += 1
		else:
			grown += 1
	check.call(kids > 0 and grown > 0, "at the weekend families go out together: children and adults (%d and %d)" % [kids, grown])
	# Seniors really go in the morning on a weekday: a plan to the grocery starts inside the meal's window.
	var run := _tower(42, 8)
	run.outings.slot_share_percent = 100
	_to(run, 0, 560)
	var planned := _planned(run, "grocery")
	var starts_ok := true
	for i in planned:
		var plan := run.people.outing_of(run.people.id_at(i))
		starts_ok = starts_ok and plan[People.OUT_START] >= 480 and plan[People.OUT_START] < 480 + 45 and _stage(run, i) >= Ageing.STAGE_SENIOR and plan[People.OUT_ROOM] == _room(run, "grocery")
	check.call(starts_ok, "a morning grocery outing starts inside the meal's window, for a senior, to the grocery (%d planned)" % planned.size())


static func _caps(check: Callable) -> void:
	var t := _tower(42, 20)  # 100 residents
	_to(t, 0, 400)
	t.outings.slot_share_percent = 100
	var gym := _room(t, "gym")
	for row: Array in Outings.SLOTS:
		if row[2] != Outings.DAYS_WEEKDAY or Outings.FREE_KINDS.has(row[1]):
			continue
		for i in t.outings.pick(row[1], row[0], Clock.WD1, 1000, t.people, t.rooms):
			t.outings.begin(t.people, i, row[0], 30, gym, "gym")
	var walkers := t.outings._count.size()
	var most := 0
	for id: int in t.outings._count:
		most = maxi(most, int(t.outings._count[id]))
	check.call(walkers > 0 and walkers <= Outings.cap_for(t.people.count(), 25), "at most 25%% of the residents go out in a weekday (%d of %d)" % [walkers, t.people.count()])
	check.call(most <= Outings.MAX_PER_DAY, "nobody goes out more than twice (%d)" % most)
	var low := _tower(42, 20)
	low.outings.share_percent = 10
	_to(low, 0, 400)
	low.outings.slot_share_percent = 100
	for row: Array in Outings.SLOTS:
		if row[2] == Outings.DAYS_WEEKDAY and not Outings.FREE_KINDS.has(row[1]):
			for i in low.outings.pick(row[1], row[0], Clock.WD1, 1000, low.people, low.rooms):
				low.outings.begin(low.people, i, row[0], 30, gym, "gym")
	check.call(low.outings._count.size() > 0 and low.outings._count.size() <= Outings.cap_for(low.people.count(), 10), "the share is a data switch: at 10%% no more than 10 of 100 go out (%d)" % low.outings._count.size())
	var weekend := _tower(42, 20)
	_to(weekend, 4, 700)
	weekend.outings.slot_share_percent = 100
	for row: Array in Outings.SLOTS:
		if row[2] == Outings.DAYS_WEEKEND and not Outings.FREE_KINDS.has(row[1]):
			for i in weekend.outings.pick(row[1], row[0], Clock.WE, 1000, weekend.people, weekend.rooms):
				weekend.outings.begin(weekend.people, i, row[0], 30, gym, "gym")
	var weekend_walkers := weekend.outings._count.size()
	check.call(weekend_walkers > 0 and weekend_walkers <= Outings.cap_for(weekend.people.count(), 15) and weekend_walkers < walkers, "the weekend is capped below the weekday: at most 15 of 100 (%d, weekday %d)" % [weekend_walkers, walkers])
	var off := _tower(42, 20)
	off.outings.enabled = false
	_to(off, 0, 400)
	check.call(off.outings.pick("gym", 1080, Clock.WD1, 1000, off.people, off.rooms).is_empty() and off.people.outing_plans.is_empty(), "with outings switched off nothing is picked and no plan is made")


static func _children(check: Callable) -> void:
	var t := _tower(42, 6)
	var home := _room(t, "condo")
	_to(t, 0, 600)
	var away := true
	var kids := 0
	for i in t.people.count():
		if _stage(t, i) == Ageing.STAGE_CHILD:
			kids += 1
			away = away and t.people.location_of(i) == People.NONE and t.people.trip_state(i) == People.TRIP_IDLE
	check.call(kids == 6 and away, "children have left the tower on a weekday morning (%d children, all outside: %s)" % [kids, away])
	_to(t, 0, 1030)  # 17:10: each child's way home started by 17:00 and the stairs take a few minutes
	var back := 0
	var grown_home := 0
	for i in t.people.count():
		if _stage(t, i) == Ageing.STAGE_CHILD and t.people.location_of(i) == home:
			back += 1
		if _stage(t, i) == Ageing.STAGE_ADULT and t.people.location_of(i) == home:
			grown_home += 1
	check.call(back == 6, "children are home by the late afternoon (%d of 6 at home at 17:10)" % back)
	check.call(grown_home == 0, "the adults are still out at 17:10 (%d at home)" % grown_home)
	var off := _tower(42, 6)
	off.outings.enabled = false
	_to(off, 0, 1030)
	var still_out := 0
	for i in off.people.count():
		if _stage(off, i) == Ageing.STAGE_CHILD and off.people.location_of(i) == People.NONE:
			still_out += 1
	check.call(still_out == 6, "with outings off the children stay out until the evening, as before (%d of 6 outside)" % still_out)
	var weekend := _tower(42, 6)
	_to(weekend, 4, 400)
	var planned := 0
	for i in weekend.people.count():
		planned += 1 if weekend.people.has_outing_plan(i) else 0
	check.call(planned == 0, "no child has a way-home plan at the weekend (%d)" % planned)


static func _real_walks(check: Callable) -> void:
	var t := _tower(42, 30)
	t.outings.slot_share_percent = 100
	var gym := _room(t, "gym")
	var deck := _room(t, "roof_deck")
	var at_gym := 0
	_to(t, 0, 415)  # the early gym draw is at 7:00
	var customers_before := t.commerce.customers_today(gym)
	for n in 400:
		t.step()
		for i in t.people.count():
			if t.people.goal_of(i) == People.DEST_OUTING and t.people.location_of(i) == gym:
				at_gym += 1
	check.call(at_gym > 0, "people really walk to the gym in the early morning and stand in it (%d person-ticks)" % at_gym)
	check.call(t.commerce.customers_today(gym) > customers_before, "each walker is paid into the gym's customers today (%d to %d)" % [customers_before, t.commerce.customers_today(gym)])
	var late := _tower(42, 12)
	late.outings.slot_share_percent = 100
	var at_deck := 0
	_to(late, 0, 1015)
	for n in 400:
		late.step()
		for i in late.people.count():
			if late.people.goal_of(i) == People.DEST_OUTING and late.people.location_of(i) == deck:
				at_deck += 1
	check.call(at_deck > 0, "after work some walk up to the roof deck (%d person-ticks)" % at_deck)
	# The diary hook: a planned outing answers its room and kind, and the life record stays clear of it.
	var hook_ok := false
	var probe := _tower(42, 30)
	probe.outings.slot_share_percent = 100
	_to(probe, 0, 430)
	for i in probe.people.count():
		var plan := probe.people.outing_of(probe.people.id_at(i))
		if not plan.is_empty() and Outings.kind_name(plan[People.OUT_KIND]) == "gym" and plan[People.OUT_ROOM] == _room(probe, "gym"):
			hook_ok = true
	check.call(hook_ok, "People.outing_of gives a person's outing room and kind for the diary")
	var record_clean := true
	for i in probe.people.count():
		record_clean = record_clean and probe.life.record_count(probe.people.id_at(i)) <= 1
	check.call(record_clean, "outings are not written into the life record")


## Each day's customers of the three shops over a number of days, with outings on or off: kind -> [customers per day], and
## -1 for a day the shop stood vacant (a shop that closes for a poor grade is the grade rule's doing, not the outings').
static func _year(seed_value: int, outings_on: bool, days: int) -> Dictionary:
	var t := _tower(seed_value, 100, 300)  # 500 residents and 300 office workers
	t.outings.enabled = outings_on
	var totals := {"gym": [], "grocery": [], "retail": []}
	var last := -1
	for n in days * DAY_TICKS:
		t.step()
		if t.clock.minute_of_day() >= 1370 and t.clock.minute_of_day() < 1380 and t.people.today != last:
			last = t.people.today
			for kind: String in totals:
				var room := _room(t, kind)
				(totals[kind] as Array).append(-1 if t.commerce.is_vacant(room) else t.commerce.customers_today(room))
	return totals


## The sums of two day-by-day lists over the days neither has -1: [first, second].
static func _open_days(a: Array, b: Array) -> Array[int]:
	var sums: Array[int] = [0, 0]
	for d in a.size():
		if a[d] >= 0 and b[d] >= 0:
			sums[0] += a[d]
			sums[1] += b[d]
	return sums


static func _takings(check: Callable) -> void:
	var on := _year(42, true, YEAR_DAYS)
	var off := _year(42, false, YEAR_DAYS)
	for kind: String in ["gym", "grocery", "retail"]:
		var sums := _open_days(on[kind], off[kind])
		check.call(sums[1] > 100 and absi(sums[0] - sums[1]) * 100 <= sums[1] * 5, "%s takings stay within 5%% of the statistical tower over a 20-day year (outings on %d, off %d)" % [kind, sums[0], sums[1]])


static func _determinism_and_saves(check: Callable) -> void:
	var a := _tower(42, 10)
	var b := _tower(42, 10)
	_to(a, 0, 1100)
	_to(b, 0, 1100)
	check.call(a.state_hash() == b.state_hash() and a.outings.state_ints(a.people) == b.outings.state_ints(b.people), "the same seed gives the same outings")
	check.call(not a.outings.state_ints(a.people).is_empty(), "a day with outings has state to save")
	var c := _tower(43, 10)
	_to(c, 0, 1100)
	check.call(a.outings.state_ints(a.people) != c.outings.state_ints(c.people), "another seed gives other outings")
	# Save mid-outing, load into a fresh tower, and both carry on alike.
	var data: Dictionary = a.save()
	var loaded := _tower(42, 10)
	check.call(loaded.load_state(data), "a tower with outings under way loads")
	check.call(loaded.outings.state_ints(loaded.people) == a.outings.state_ints(a.people) and loaded.state_hash() == a.state_hash(), "the plans and the day's counts survive a save and load")
	for n in 300:
		a.step()
		loaded.step()
	check.call(a.state_hash() == loaded.state_hash(), "a loaded tower carries on exactly as the one saved")
	# A mid-day load keeps the day's walker cap even when the residents changed in between.
	var cap_a := _tower(42, 10)
	_to(cap_a, 0, 1100)
	cap_a.outings.slot_share_percent = 100
	var cap_b := _tower(42, 10)
	check.call(cap_b.load_state(cap_a.save()), "the capped tower loads")
	cap_b.people.add_person(_room(cap_b, "condo"), People.NONE, cap_b.rng, 30)
	check.call(cap_b.outings._cap == cap_a.outings._cap and cap_a.outings._cap > 0, "the day's walker cap is saved, not worked out again after a load")
	var empty := TowerSim.new(1, 100000000)
	check.call(empty.outings.state_ints(empty.people).is_empty() and Outings.valid_ints([]) and not Outings.valid_ints([1, 2]) and not Outings.valid_ints([-1, 0, 0, 0, 0]), "an unplanned tower saves nothing, and a malformed outings array is refused")
