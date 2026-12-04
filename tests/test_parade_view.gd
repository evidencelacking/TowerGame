extends RefCounted
## Thanksgiving parade view (#542): the procession's fixed order and spacing, the handler teams, the march from 09:00 to 12:00 by the
## clock's ticks, the gust table, the confetti table, every sprite painted in both styles, the layer's frame computed from the sim
## alone (the same input gives the same frame, the sim is untouched), and that the street and sky halves draw without error.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const Layer := preload("res://scripts/view/parade_layer.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const FLOATS: Array[String] = ["turkey_float", "wagon", "clown_car", "tower_float", "sleigh"]


static func _tower() -> TowerSim:
	var t := TowerSim.new(42, 100000000)
	t.floors.build_lobby(t.ledger, 0, 1, 100, 199, 2)
	t.floors.fill_span(3, 100, 199)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 1, 100)
	t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 2, 104)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("fast_food"), 3, 112)
	t.rooms.place_room(t.grid, t.floors, t.ledger, 0, Catalogue.IDS.find("retail"), 3, 140)
	return t


static func _count(items: Array[Dictionary], kinds: Array[String]) -> int:
	var n := 0
	for it in items:
		if kinds.has(String(it["k"])):
			n += 1
	return n


static func run(check: Callable) -> void:
	_table(check)
	_march(check)
	_sprites(check)
	await _layer(check)


static func _table(check: Callable) -> void:
	var plain := ParadeTable.layout(false)
	var sponsored := ParadeTable.layout(true)
	check.call(String(plain[0]["k"]) == "moto" and String(plain[1]["k"]) == "moto", "parade view: a police motorcycle escort opens it")
	check.call(String(plain[2]["k"]) == "banner", "parade view: the lead banner follows the escort")
	check.call(String(plain[plain.size() - 1]["k"]) == "sleigh" and String(sponsored[sponsored.size() - 1]["k"]) == "sleigh", "parade view: the big sleigh closes it")
	var troupe_at := -1
	for i in plain.size():
		if String(plain[i]["k"]) == "troupe":
			troupe_at = i
	var bands := _count(plain, ["band"] as Array[String])
	var balloons := _count(plain, ["balloon"] as Array[String])
	check.call(bands == 2 and balloons == 4 and troupe_at > 3 and troupe_at < plain.size() - 4, "parade view: two bands, four balloons and the troupe mid-way (%d, %d, at %d)" % [bands, balloons, troupe_at])
	check.call(sponsored.size() == plain.size() + 2 and _count(sponsored, ["balloon"] as Array[String]) == 5 and _count(sponsored, ["tower_float"] as Array[String]) == 1 and _count(plain, ["tower_float"] as Array[String]) == 0, "parade view: sponsoring adds the tower's own float and its own balloon")
	check.call(_count(plain, FLOATS) == 4 and _count(sponsored, FLOATS) == 5, "parade view: four floats, five with the sponsored one")
	var clear := true
	for list: Array[Dictionary] in [plain, sponsored]:
		for i in range(1, list.size()):
			var a: Dictionary = list[i - 1]
			var b: Dictionary = list[i]
			clear = clear and int(b["off"]) - int(b["w"]) / 2 >= int(a["off"]) + int(a["w"]) / 2 + ParadeTable.GAP - 1
	check.call(clear and ParadeTable.length(false) < ParadeTable.length(true), "parade view: the items never overlap and a sponsor makes it longer")
	check.call(ParadeTable.layout(true) == sponsored and ParadeTable.layout(false) == plain, "parade view: the table is a fixed function")
	for v in 5:
		check.call(ParadeTable.TEAM_SIZES[v] >= 8 and ParadeTable.TEAM_SIZES[v] <= 12, "parade view: balloon %d has a team of eight to twelve (%d)" % [v, ParadeTable.TEAM_SIZES[v]])
	check.call(ParadeTable.TEAMS.size() == 5 and ParadeTable.BALLOON_KEYS.size() == 5, "parade view: five balloons, five teams in matching jackets")


static func _march(check: Callable) -> void:
	# The march runs by the clock's ticks: 09:00 and 12:00 are ticks 600 and 1100 of the day.
	var clock := Clock.new()
	clock.set_to_tick(ParadeTable.WALK_FROM)
	var from_minute := clock.minute_of_day()
	clock.set_to_tick(ParadeTable.WALK_TO)
	var to_minute := clock.minute_of_day()
	check.call(from_minute == 540 and to_minute >= 718 and to_minute <= 722, "parade view: ticks 600 and 1100 are 09:00 and 12:00 (%d, %d)" % [from_minute, to_minute])
	check.call(ParadeTable.progress(599.0) == 0.0 and ParadeTable.progress(600.0) == 0.0 and absf(ParadeTable.progress(850.0) - 0.5) < 0.001 and ParadeTable.progress(1100.0) == 1.0 and ParadeTable.progress(2000.0) == 1.0, "parade view: progress runs 0 to 1 over the three hours")
	var len_px := float(ParadeTable.length(false))
	check.call(ParadeTable.head_x(0.0, 800.0, 1300.0, len_px) == 800.0 - ParadeTable.LEAD_IN and ParadeTable.head_x(1.0, 800.0, 1300.0, len_px) - len_px == 1300.0 + ParadeTable.LEAD_OUT, "parade view: the head starts left of the tower and the tail ends right of it")
	var passes := false
	var prev := -1e9
	var monotone := true
	for k in range(0, 101):
		var x := ParadeTable.head_x(float(k) / 100.0, 800.0, 1300.0, len_px)
		monotone = monotone and x > prev
		prev = x
		passes = passes or (x > 1000.0 and x - len_px < 1000.0)
	check.call(monotone and passes, "parade view: it moves left to right and passes the tower's front")
	var travel := ParadeTable.head_x(1.0, 800.0, 1300.0, len_px) - ParadeTable.head_x(0.0, 800.0, 1300.0, len_px)
	check.call(absf(ParadeTable.speed(800.0, 1300.0, len_px) * float(ParadeTable.WALK_TO - ParadeTable.WALK_FROM) - travel) < 0.01, "parade view: its speed matches its travel")
	# Gusts: occasional, smooth, per balloon, a fixed function of the tick.
	var gusts := 0
	var max_gust := 0.0
	var same := true
	for tick in range(600, 1100):
		var g := ParadeTable.gust(float(tick), 2)
		same = same and g == ParadeTable.gust(float(tick), 2)
		if g > 0.0:
			gusts += 1
		max_gust = maxf(max_gust, g)
	check.call(same and gusts > 20 and gusts < 160 and max_gust > 0.95 and max_gust <= 1.0, "parade view: a balloon dips in an occasional gust (%d of 500 ticks)" % gusts)
	var apart := false
	for tick in range(600, 1100):
		apart = apart or ParadeTable.gust(float(tick), 0) != ParadeTable.gust(float(tick), 1)
	check.call(apart, "parade view: the balloons do not all gust together")
	check.call(ParadeTable.confetti_piece(7) == ParadeTable.confetti_piece(7) and ParadeTable.confetti_piece(0) != ParadeTable.confetti_piece(1), "parade view: the confetti is a fixed table of the piece's number")


static func _sprites(check: Callable) -> void:
	for detailed in [false, true]:
		var sprites := ParadeSprites.new(detailed)
		var style: String = "Detailed" if detailed else "Classic"
		var missing: Array[String] = []
		for key in ParadeSprites.warm_names():
			var sprite := sprites.get_sprite(key)
			if sprite.is_empty() or not (sprite["t"] is Texture2D) or float(sprite["w"]) <= 0.0:
				missing.append(key)
		check.call(missing.is_empty(), "parade view: every sprite paints in %s (missing %s)" % [style, str(missing)])
		var turkey := sprites.get_sprite("balloon_turkey")
		var scale := 2 if detailed else 1
		check.call((turkey["t"] as Texture2D).get_width() == 100 * scale and (turkey["t"] as Texture2D).get_height() == 112 * scale, "parade view: the %s balloon has %d pixel(s) to the native one" % [style, scale])
		var anchors: PackedVector2Array = turkey["anchors"]
		check.call(anchors.size() >= 3, "parade view: a balloon has places for its ropes")
		var painted := 0
		var image := (turkey["t"] as Texture2D).get_image()
		for y in range(0, image.get_height(), 5):
			for x in range(0, image.get_width(), 5):
				if image.get_pixel(x, y).a > 0.5:
					painted += 1
		check.call(painted > 200, "parade view: the %s balloon is well filled (%d samples)" % [style, painted])
		var a := sprites.person(Color.RED, Color.BLUE, 1, 2, 1, 1, 4, 1)
		var b := sprites.person(Color.RED, Color.BLUE, 1, 2, 1, 1, 4, 1)
		check.call(a["t"] == b["t"] and sprites.person(Color.RED, Color.BLUE, 1, 2, 1, 2, 4, 1)["t"] != a["t"], "parade view: people are cached by look and differ by step")
		check.call(sprites.get_sprite("no_such").is_empty(), "parade view: an unknown sprite is empty")
		sprites.clear()
	var t := _tower()
	var detail := ParadeSprites.new(true)
	var mini := detail.tower_mini(t)
	check.call(not mini.is_empty() and detail.tower_mini(t) == mini, "parade view: a miniature of the tower for the sponsored float, built once")
	check.call(ParadeSprites.new(false).tower_mini(TowerSim.new(1, 1000)).is_empty(), "parade view: no tower, no miniature")


static func _layer(check: Callable) -> void:
	var t := _tower()
	var before := t.state_hash()
	var layer := Layer.new()
	layer.set("tower", t)
	layer.set_scene(800.0, 1600.0, 3200.0)
	layer.hold(850.0, false)
	var f: Dictionary = layer.frame()
	check.call(bool(f["dress"]) and bool(f["passing"]) and absf(float(f["prog"]) - 0.5) < 0.001 and f["items"].size() == ParadeTable.layout(false).size(), "parade view: held mid-march the layer is passing with the plain procession")
	layer.hold(850.0, false)
	check.call(layer.frame() == f, "parade view: the same input gives the same frame")
	layer.hold(850.0, true)
	check.call(layer.frame()["items"].size() == ParadeTable.layout(true).size() and bool(layer.frame()["sponsored"]), "parade view: sponsored, the frame carries the longer procession")
	layer.hold(300.0, false)
	check.call(bool(layer.frame()["dress"]) and not bool(layer.frame()["passing"]), "parade view: before 09:00 only the dressing is up")
	layer.hold(1100.0, false)
	check.call(not bool(layer.frame()["passing"]), "parade view: at 12:00 the procession has gone by")
	check.call(t.state_hash() == before, "parade view: the layer reads the sim and changes nothing")
	layer.free()
	# The sim decides when the dressing is up.
	var live := _tower()
	var l2 := Layer.new()
	l2.set("tower", live)
	l2.set_scene(800.0, 1600.0, 3200.0)
	l2.call("_compute")
	check.call(not bool(l2.frame()["dress"]), "parade view: with no parade, nothing is dressed")
	live.parade.load_ints([2, 0, 2, 0, 0, 1])
	live.clock.set_to_tick(860)
	live.parade.tick(live.clock, 3, 800, live.floors, live.grid, live.people, live.events, live.messages, 1, false)
	l2.call("_compute")
	var g: Dictionary = l2.frame()
	check.call(bool(g["dress"]) and bool(g["passing"]) and bool(g["sponsored"]), "parade view: a sponsored parade on the street at 10:30")
	l2.free()
	# Both halves draw in both styles, in a real tree (when the engine draws; a headless run may not).
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return
	for detailed in [false, true]:
		ViewSettings.detailed_graphics = detailed
		var street := Layer.new()
		var sky := Layer.new()
		sky.set("front", true)
		sky.set("partner", street)
		street.set("sky", sky)
		var tt := _tower()
		street.set("tower", tt)
		sky.set("tower", tt)
		loop.root.add_child(street)
		loop.root.add_child(sky)
		street.set_scene(800.0, 1600.0, 3200.0)
		sky.set_scene(800.0, 1600.0, 3200.0)
		street.hold(820.0, true, detailed)
		await loop.process_frame
		await loop.process_frame
		var drew: bool = int(street.get("draws")) > 0 and int(sky.get("draws")) > 0
		check.call(drew or DisplayServer.get_name() == "headless", "parade view: the street and sky halves draw in %s" % ("Detailed" if detailed else "Classic"))
		street.queue_free()
		sky.queue_free()
	ViewSettings.detailed_graphics = false
