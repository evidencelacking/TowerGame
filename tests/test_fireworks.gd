extends RefCounted
## The fireworks layer (#540): the wedding volley is as it was, the hosted roof show has 52 bursts of six kinds with a
## finale and red, white and blue first, the city show is small and low, the burst tables are deterministic, every burst
## shape stays inside its radius and draws something, and a layer plays, seeks and ends.

const Layer := preload("res://scripts/view/celebration_layer.gd")
const Burst := preload("res://scripts/view/firework_burst.gd")


static func run(check: Callable) -> void:
	_wedding(check)
	_hosted(check)
	_city_and_volley(check)
	_density(check)
	_shapes(check)
	_playback(check)


static func _wedding(check: Callable) -> void:
	check.call(Layer.BURSTS == 14 and is_equal_approx(Layer.duration(), 13 * 0.55 + 1.8), "fireworks: the wedding volley keeps its 14 bursts and its length")
	check.call(Layer.spark_offset(0, 0.0) == Vector2.ZERO and Layer.spark_offset(0, Layer.LIFE).x > 60.0, "fireworks: a wedding spark flies out along its ray")


static func _hosted(check: Callable) -> void:
	var show: int = Layer.Show.HOSTED
	check.call(Layer.burst_count(show) == 52, "fireworks: the hosted show has 52 bursts")
	var kinds: Dictionary = {}
	var rwb: int = 0
	var finale: int = 0
	var ordered: bool = true
	var last_t: float = -1.0
	var inside: bool = true
	for n in 52:
		var spec: Dictionary = Layer.burst(show, n)
		kinds[spec["kind"]] = true
		if int(spec["color"]) != Layer.GOLD:
			rwb += 1
		if spec["finale"]:
			finale += 1
		if float(spec["t0"]) <= last_t:
			ordered = false
		last_t = spec["t0"]
		if float(spec["x"]) < 0.0 or float(spec["x"]) > 1.0 or float(spec["up"]) <= 0.0:
			inside = false
	check.call(kinds.size() == 6, "fireworks: the hosted show uses all six burst kinds")
	check.call(rwb * 100 >= 52 * 70, "fireworks: red, white and blue dominate the hosted show (%d of 52)" % rwb)
	check.call(finale == 22, "fireworks: the last 22 hosted bursts are the finale barrage")
	check.call(ordered and inside, "fireworks: hosted bursts launch in order and open over the tower's span")
	check.call(Layer.burst(show, 50)["kind"] == Burst.Kind.HEART and Layer.burst(show, 51)["kind"] == Burst.Kind.STAR, "fireworks: the heart and the star close the show")
	var gap: float = Layer.burst_time(show, 31) - Layer.burst_time(show, 30)
	check.call(gap < 0.3 and Layer.finale_time(show) > Layer.burst_time(show, 29) + 0.55, "fireworks: the finale is a faster barrage after a pause")
	check.call(Layer.duration(show) > Layer.burst_time(show, 51) + 3.0, "fireworks: the show outlasts its last burst so the smoke can drift")
	check.call(var_to_str(Layer.burst(show, 17)) == var_to_str(Layer.burst(show, 17)), "fireworks: a burst's spec is a pure function of the table")
	for path: String in ["res://scripts/view/celebration_layer.gd", "res://scripts/view/firework_burst.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		check.call(text.length() > 100 and not text.contains("randf") and not text.contains("randi") and not text.contains("RandomNumberGenerator"), "fireworks: %s uses no random numbers" % path.get_file())


static func _city_and_volley(check: Callable) -> void:
	var city: int = Layer.Show.CITY
	var hosted_max: float = 0.0
	var city_max: float = 0.0
	var low: bool = true
	for n in 18:
		city_max = maxf(city_max, float(Layer.burst(city, n)["radius"]))
		if float(Layer.burst(city, n)["up"]) > 200.0:
			low = false
	for n in 52:
		hosted_max = maxf(hosted_max, float(Layer.burst(Layer.Show.HOSTED, n)["radius"]))
	check.call(Layer.burst_count(city) == 18 and city_max < 60.0 and city_max * 2.0 < hosted_max, "fireworks: the city show is smaller than the hosted one (radius %d against %d)" % [int(city_max), int(hosted_max)])
	check.call(low, "fireworks: the city bursts open near the horizon")
	var volley: int = Layer.Show.VOLLEY
	check.call(Layer.burst_count(volley) == 12 and Layer.burst(volley, 11)["finale"] and not Layer.burst(volley, 8)["finale"], "fireworks: the midnight volley is 12 bursts with a three-burst finale")
	check.call(Layer.duration(volley) < Layer.duration(Layer.Show.HOSTED), "fireworks: the volley is shorter than the hosted show")


static func _density(check: Callable) -> void:
	# The polish (#552): about 2.5x the sparks of the first cut (36, 28, 32, 44, 40, 30), a streak table that matches the shapes.
	var before: Array[int] = [36, 28, 32, 44, 40, 30]
	var dense: bool = true
	var table_ok: bool = true
	for kind in 6:
		var ratio: float = float(Burst.count(kind)) / float(before[kind])
		if ratio < 2.0 or ratio > 3.0:
			dense = false
		var table: PackedVector2Array = Burst.table(kind)
		if table.size() != Burst.steps(kind) * Burst.count(kind):
			table_ok = false
		for step in [0, 7, Burst.steps(kind) - 1]:
			for i in [0, 3, Burst.count(kind) - 1]:
				var want: Vector2 = Burst.unit(kind, i, float(step) / float(Burst.FPS))
				if table[step * Burst.count(kind) + i].distance_to(want) > 0.0001:
					table_ok = false
	check.call(dense, "fireworks: every burst kind has 2 to 3 times the sparks of the first cut")
	check.call(table_ok, "fireworks: the lookup tables hold the shapes")
	check.call(Burst.offset(Burst.Kind.WILLOW, 5, 2.5, 80.0).y > Burst.unit(Burst.Kind.WILLOW, 5, 2.5).y * 80.0 + 20.0, "fireworks: the willow's gold trail droops under gravity")
	var live_peak: int = 0
	var layer: Node2D = Layer.new()
	layer.call("play", Layer.Show.HOSTED)
	for tenth in range(0, int(Layer.duration(Layer.Show.HOSTED) * 10.0)):
		live_peak = maxi(live_peak, int(layer.call("_live_bursts", float(tenth) / 10.0)))
	layer.free()
	check.call(live_peak >= 12, "fireworks: the finale overlaps many bursts at once (%d)" % live_peak)


static func _shapes(check: Callable) -> void:
	var ok: bool = true
	var strobes: bool = false
	for kind in 6:
		var radius: float = 80.0
		var drawn: int = 0
		for i in Burst.count(kind):
			for step in range(0, 23):
				var age: float = float(step) * Burst.life(kind) / 22.0
				if Burst.offset(kind, i, age, radius).length() > radius * 1.3 + 60.0:
					ok = false
				if Burst.lit(kind, i, age):
					drawn += 1
				elif kind == Burst.Kind.CRACKLE:
					strobes = true
				var a: float = Burst.alpha(kind, i, age)
				if a < 0.0 or a > 1.0:
					ok = false
		if drawn == 0:
			ok = false
	check.call(ok, "fireworks: every burst shape stays inside its radius, draws sparks and keeps alpha in range")
	check.call(strobes, "fireworks: the crackle strobes")
	# The crossette splits: before it, the four children of an arm share one spot; after, they spread apart.
	var early: Vector2 = Burst.offset(Burst.Kind.CROSSETTE, 1, 0.3, 80.0)
	var early_head: Vector2 = Burst.offset(Burst.Kind.CROSSETTE, 0, 0.3, 80.0)  # the eight children of an arm
	var late_a: Vector2 = Burst.offset(Burst.Kind.CROSSETTE, 0, 1.8, 80.0)
	var late_b: Vector2 = Burst.offset(Burst.Kind.CROSSETTE, 7, 1.8, 80.0)
	check.call(early == early_head and late_a.distance_to(late_b) > 10.0, "fireworks: a crossette arm splits in eight")
	check.call(Burst.offset(Burst.Kind.WILLOW, 5, 2.5, 80.0).y > Burst.offset(Burst.Kind.WILLOW, 5, 0.5, 80.0).y + 20.0, "fireworks: willow sparks droop")
	var left: Vector2 = Burst.offset(Burst.Kind.HEART, 15, 1.0, 80.0)
	var right: Vector2 = Burst.offset(Burst.Kind.HEART, Burst.count(Burst.Kind.HEART) - 15, 1.0, 80.0)
	check.call(absf(left.x + right.x) < 0.01 and absf(left.y - right.y) < 0.01 and absf(left.x) > 5.0, "fireworks: the heart is symmetric")
	var tips: int = 0
	var age: float = 0.5 * Burst.life(Burst.Kind.STAR)
	for i in Burst.count(Burst.Kind.STAR):
		var length: float = (Burst.offset(Burst.Kind.STAR, i, age, 80.0) - Vector2(0.0, 9.0 * age * age)).length()
		if absf(length - 80.0 * 0.75) < 0.5:
			tips += 1
	check.call(tips == 5, "fireworks: the star has five points (%d)" % tips)


static func _playback(check: Callable) -> void:
	var layer: Node2D = Layer.new()
	check.call(not layer.call("playing"), "fireworks: a new layer is idle")
	layer.call("play", Layer.Show.HOSTED)
	check.call(layer.call("playing") and layer.visible, "fireworks: play starts a show")
	layer.call("seek", Layer.duration(Layer.Show.HOSTED) - 0.2)
	layer.call("_process", 0.5)
	check.call(not layer.call("playing") and not layer.visible, "fireworks: the show ends and hides itself")
	layer.call("start")
	layer.call("_process", 0.1)
	check.call(layer.call("playing") and layer.get("_kind") == Layer.Show.WEDDING, "fireworks: start() still plays the wedding volley")
	var front: Node2D = Layer.new()
	front.set("lead", layer)
	layer.call("play", Layer.Show.HOSTED)
	front.call("_process", 0.1)
	check.call(front.visible and front.call("playing"), "fireworks: the front half follows the back half")
	layer.call("seek", 5.0)
	layer.call("set_scene", 1000.0, 200.0, 800.0, 3200.0, PackedInt32Array([30, 90, 28, 92]))
	layer.call("_light", 5.0)
	var glow: float = layer.get("_glow")
	check.call(glow > 0.0 and glow <= 1.0, "fireworks: a burst lights the sky (%.2f)" % glow)
	layer.call("_light", 0.1)
	check.call(float(layer.get("_glow")) == 0.0, "fireworks: before the first burst opens the sky is dark")
	layer.free()
	front.free()
