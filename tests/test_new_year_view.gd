extends RefCounted
## New Year's Eve view (#541): the countdown text, how many taxis show, the arrival timeline, the gold and silver volley's
## fixed table (deterministic, no random numbers), and that the dressing layer draws headless without a sim-side effect.

const Layer := preload("res://scripts/view/new_year_layer.gd")
const Celebration := preload("res://scripts/view/celebration_layer.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")


static func run(check: Callable) -> void:
	check.call(Layer.banner_text(1429) == "" and Layer.banner_text(1430) == "10" and Layer.banner_text(1439) == "1", "new year view: the countdown starts at 23:50 with ten minutes")
	check.call(Layer.banner_text(0) == "HAPPY NEW YEAR" and Layer.banner_text(44) == "HAPPY NEW YEAR" and Layer.banner_text(45) == "", "new year view: the greeting runs from midnight to 00:45")
	check.call(Layer.arrivals_shown(0) == 6 and Layer.arrivals_shown(20) == 10 and Layer.arrivals_shown(500) == Layer.ARRIVALS.size(), "new year view: six cars at least, all of them for a big crowd")
	var arrival: Array = Layer.ARRIVALS[0]
	var minute: int = int(arrival[0])
	check.call(Layer.arrival_progress(arrival, minute - 1) < 0.0 and Layer.arrival_progress(arrival, minute) == 0.0 and Layer.arrival_progress(arrival, minute + 100) < 0.0, "new year view: a car is only here during its visit")
	var same := true
	var gold_kinds := {}
	for n in Celebration.burst_count(Celebration.Show.HOSTED):
		var a: Dictionary = Celebration.burst(Celebration.Show.HOSTED, n, Celebration.Look.GOLD)
		var b: Dictionary = Celebration.burst(Celebration.Show.HOSTED, n, Celebration.Look.GOLD)
		same = same and a == b
		gold_kinds[a["kind"]] = true
	check.call(same, "new year view: the gold volley's table is a fixed function of the burst number")
	check.call(gold_kinds.size() >= 3, "new year view: the gold show mixes willows, glitter and stars")
	var differs := false
	for n in Celebration.burst_count(Celebration.Show.VOLLEY):
		differs = differs or Celebration.burst(Celebration.Show.VOLLEY, n, Celebration.Look.GOLD) != Celebration.burst(Celebration.Show.VOLLEY, n)
	check.call(differs, "new year view: the gold look changes the show")
	var tower := TowerSim.new(3, 1000)
	var layer := Layer.new()
	layer.set("tower", tower)
	layer.hold(5, true, 3.0)
	layer.call("_refresh_rects")
	var before: int = tower.state_hash()
	layer.set_scene(0.0, 0.0, 100.0, 200.0)
	layer.call("_process", 0.5)
	check.call(tower.state_hash() == before, "new year view: the layer reads the sim and changes nothing")
	layer.free()

	# The fireworks scene (#579): the byte-search scan matches the old cell-by-cell scan on a ragged tower with a shaft and a lobby.
	var ragged := TowerSim.new(3, 1000)
	ragged.floors.fill_span(1, 10, 60)
	ragged.floors.fill_span(2, 12, 40)
	ragged.floors.fill_span(3, 20, 25)
	ragged.floors.fill_span(9, 5, 5)
	ragged.floors.fill_span(30, 100, 130)
	ragged.floors.mark_shaft(30, 131)  # a shaft bit on an unbuilt cell is not a floor
	ragged.floors.mark_shaft(2, 15)
	check.call(_scene_matches(ragged.floors), "new year view: the fireworks scene scan matches the cell-by-cell scan")
	check.call(_scene_matches(TowerSim.new(3, 1000).floors), "new year view: an empty tower has no fireworks scene")


static func _scene_matches(floors: Object) -> bool:
	var top: int = 0
	var left: int = 400
	var right: int = -1
	var spans := PackedInt32Array()
	for floor_number: int in range(100, 0, -1):
		var first: int = -1
		var last: int = -2
		for column: int in 400:
			if floors.has_floor(floor_number, column):
				if first < 0:
					first = column
				last = column
		if first < 0:
			continue
		if top == 0:
			top = floor_number
		left = mini(left, first)
		right = maxi(right, last)
		if spans.size() < 16 and floor_number > top - 8:
			spans.append(first)
			spans.append(last)
	var got: Dictionary = TowerRenderer.scene_extents(floors)
	return got["top"] == top and got["left"] == left and got["right"] == right and got["spans"] == spans
