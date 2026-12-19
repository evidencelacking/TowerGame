extends SceneTree
## Takings and outing numbers over seeded 20-day years, with outings on or off (#713). Builds a 24-floor tower like the mixed
## fixture but with a gym, grocery, shops and restaurants among its condos, steps whole years, and prints per kind the
## customers and the day's takings summed over every day, the most people out on an outing at once and the walkers a day.
## Run: timeout 3000 <godot console exe> --headless --audio-driver Dummy --path . --script res://tools/outings_year.gd -- outings=on|off [years=1] [seed=42] [share=25] > out.txt
## Wall-clock time is not read for any result: the figures depend on the seed alone.

const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const CommerceScript := preload("res://scripts/sim/commerce.gd")
const OutingsScript := preload("res://scripts/sim/outings.gd")

const TOP := 24
const SKY := 15
const FILL_X := 200
const CARS_PER_SHAFT := 8
const START_TICK := 580
const DAY_TICKS := 2550
const PLAN: Array[String] = ["office", "gym", "condo", "grocery", "condo", "office", "retail", "condo", "restaurant", "condo", "condo", "pizza", "office", "condo", "hotel_single", "retail"]
const KINDS: Array[String] = ["gym", "grocery", "retail", "restaurant", "fast_food", "pizza"]


static func build(seed_value: int) -> TowerSim:
	var t := TowerSim.new(seed_value, 2000000000)
	t.stars = 5
	t.floors.build_lobby(t.ledger, 0, 1, 0, 399, 2)
	for f in range(3, TOP + 1):
		t.floors.fill_span(f, 0, 399)
	assert(t.floors.build_lobby(t.ledger, 0, SKY, 0, 399, 1) == Floors.OK, "the sky lobby must build")
	var local := CatalogueScript.IDS.find("local_shaft")
	var express := CatalogueScript.IDS.find("express_shaft")
	var zones: Array[Vector2i] = [Vector2i(1, SKY), Vector2i(SKY, TOP)]
	for z in zones.size():
		for i in 2:
			t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, local, zones[z].x, zones[z].y, 20 + 100 * i + 4 * z)
	for i in 2:
		t.rooms.place_shaft(t.grid, t.floors, t.ledger, 0, express, 1, SKY, 60 + 100 * i)
	for id in t.rooms.shaft_ids():
		var stops: Array[int] = t.rooms.stops_of(id)
		if stops.is_empty():
			continue
		for _car in CARS_PER_SHAFT:
			t.rooms.add_car(t.ledger, 0, 5, id, stops[0])
	for f in range(3, TOP + 1):
		if f == SKY:
			_fill(t, f, "fast_food")
		else:
			_fill(t, f, PLAN[f % PLAN.size()])
	t.clock.set_to_tick(START_TICK)
	return t


static func _fill(t: TowerSim, f: int, kind: String) -> void:
	var index := CatalogueScript.IDS.find(kind)
	var width: int = CatalogueScript.field(kind, "width")
	var x := 0
	while x + width <= FILL_X:
		if t.rooms.place_room(t.grid, t.floors, t.ledger, 0, index, f, x) == 0:
			x += width
		else:
			x += 1


func _initialize() -> void:
	var on := true
	var years := 1
	var seed_value := 42
	var share := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("outings="):
			on = arg.get_slice("=", 1) == "on"
		elif arg.begins_with("years="):
			years = int(arg.get_slice("=", 1))
		elif arg.begins_with("seed="):
			seed_value = int(arg.get_slice("=", 1))
		elif arg.begins_with("share="):
			share = int(arg.get_slice("=", 1))
	var t := build(seed_value)
	t.outings.enabled = on
	if share >= 0:
		t.outings.share_percent = share
	var customers := {}
	var takings := {}
	var peak_out := 0
	var walkers_total := 0
	var days_seen := 0
	var last_day := -1
	var ticks := years * Clock.DAYS_PER_YEAR * DAY_TICKS
	for n in ticks:
		t.step()
		var minute := t.clock.minute_of_day()
		if minute == 1400 and t.people.today != last_day:
			last_day = t.people.today
			for id in t.rooms.room_ids():
				var kind := t.rooms.kind_of(id)
				if KINDS.has(kind):
					var c := t.commerce.customers_last_day(id)
					customers[kind] = int(customers.get(kind, 0)) + c
					takings[kind] = int(takings.get(kind, 0)) + CommerceScript.income_for(kind, c)
			walkers_total += t.outings._count.size()
			days_seen += 1
		if n % 5 == 0:
			var out := 0
			for id: int in t.people.outing_plans.keys():
				var plan: PackedInt32Array = t.people.outing_plans[id]
				if plan[0] <= minute and minute < plan[1] and plan[3] != OutingsScript.KIND_HOME:
					out += 1
			peak_out = maxi(peak_out, out)
	print("outings=%s years=%d seed=%d share=%d people=%d" % ["on" if on else "off", years, seed_value, t.outings.share_percent, t.people.count()])
	for kind in KINDS:
		print("%s customers=%d takings=%d" % [kind, int(customers.get(kind, 0)), int(takings.get(kind, 0))])
	print("most on an outing at once=%d, mean walkers a day=%d" % [peak_out, walkers_total / maxi(1, days_seen)])
	quit(0)
