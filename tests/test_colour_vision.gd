extends RefCounted
## Colour vision (#612): the palette table per mode, the overlays and the ghost tint following it, the letters on
## every cell in every mode, and the saved setting.

const CV := preload("res://scripts/view/colour_vision.gd")
const Look := preload("res://scripts/view/heat_look.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const TestPests := preload("res://tests/test_pests.gd")


static func _redish(c: Color) -> bool:
	return c.r > c.g + 0.55 and c.r > c.b + 0.55


static func _greenish(c: Color) -> bool:
	return c.g > c.r + 0.2 and c.g > c.b + 0.2


static func run(check: Callable) -> void:
	var saved_mode := CV.mode
	check.call(CV.NAMES.size() == 3 and CV.PALETTES.size() == 3, "colour vision: three modes, a palette each")
	for m: int in CV.PALETTES.size():
		var p: Dictionary = CV.PALETTES[m]
		check.call((p["grade"] as Array).size() == 3 and (p["rent"] as Array).size() == 4 and (p["hotel"] as Array).size() == 4,
			"colour vision: mode %d has 3 grades, 4 rent levels and 4 hotel states" % m)
	check.call(CV.PALETTES[CV.STANDARD]["good"].is_equal_approx(Look.GOOD) and CV.PALETTES[CV.STANDARD]["bad"].is_equal_approx(Look.BAD), "colour vision: Standard keeps the original colours")

	# The safe palettes never pair a red-ish colour with a green-ish one.
	for m: int in [CV.RED_GREEN_SAFE, CV.MONOCHROME]:
		var p: Dictionary = CV.PALETTES[m]
		var all: Array[Color] = [p["good"], p["bad"], p["mid"], p["valid"], p["invalid"]]
		for key: String in ["grade", "rent", "hotel"]:
			all.append_array(_colours(p[key]))
		var bad_hue := false
		for c: Color in all:
			if _redish(c) or _greenish(c):
				bad_hue = true
		check.call(not bad_hue, "colour vision: mode %d has no red or green" % m)
	for m: int in 3:  # every category of every mode is told apart
		for key: String in ["grade", "rent", "hotel"]:
			var set_colours: Array = CV.PALETTES[m][key]
			var distinct := true
			for i: int in set_colours.size():
				for j: int in range(i + 1, set_colours.size()):
					var a: Color = set_colours[i]
					var b: Color = set_colours[j]
					distinct = distinct and (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) > 0.5
			check.call(distinct, "colour vision: the %s colours of mode %d are told apart" % [key, m])
	var mono: Dictionary = CV.PALETTES[CV.MONOCHROME]
	var grey := true
	for key: String in ["good", "bad", "neutral", "mid"]:
		var c: Color = mono[key]
		grey = grey and is_equal_approx(c.r, c.g) and is_equal_approx(c.g, c.b)
	check.call(grey, "colour vision: Monochrome is grey")
	var safe: Dictionary = CV.PALETTES[CV.RED_GREEN_SAFE]
	check.call((safe["good"] as Color).b > (safe["good"] as Color).r and (safe["bad"] as Color).r > (safe["bad"] as Color).b, "colour vision: the safe ramp runs blue to orange")

	# The overlays and the ghost follow the mode.
	for m: int in 3:
		CV.mode = m
		var p: Dictionary = CV.PALETTES[m]
		check.call(Look.grade_colour(0).is_equal_approx(Color((p["grade"][0] as Color), Look.GRADE_ALPHA)), "colour vision: grade A follows mode %d" % m)
		check.call(Look.rent_colour(3).is_equal_approx(Color((p["rent"][3] as Color), Look.ALPHA)), "colour vision: the top rent follows mode %d" % m)
		check.call(Look.hotel_colour(2).is_equal_approx(Color((p["hotel"][2] as Color), Look.ALPHA)), "colour vision: a dirty hotel room follows mode %d" % m)
		check.call(Look.income_colour(Look.INCOME_FULL).is_equal_approx(Color((p["good"] as Color), Look.ALPHA)), "colour vision: full profit follows mode %d" % m)
		check.call(Look.traffic_colour(Look.TRAFFIC_FULL).is_equal_approx(Color((p["bad"] as Color), Look.ALPHA)), "colour vision: a full queue follows mode %d" % m)
		check.call(Ghost._tint(true) == p["valid"] and Ghost._tint(false) == p["invalid"], "colour vision: the ghost tints follow mode %d" % m)
		check.call(Ghost._tint(true) != Ghost._tint(false), "colour vision: valid and invalid differ in mode %d" % m)
	CV.mode = CV.MONOCHROME
	check.call(CV.pattern("grade", 0) == CV.P_NONE and CV.pattern("grade", 1) != CV.pattern("grade", 2), "colour vision: Monochrome hatches the grades differently")
	CV.mode = CV.STANDARD
	check.call(CV.pattern("grade", 2) == CV.P_NONE, "colour vision: no hatch outside Monochrome")

	# Letters and symbols show in every mode.
	var t := TestPests._tower()
	for n: int in 4:
		TestPests._room(t, "hotel_single", 3, 100 + 4 * n)
	for m: int in 3:
		CV.mode = m
		var plain := true
		var rooms := 0
		for which: int in [Look.INCOME, Look.HOTEL, Look.RENT]:
			for room: Dictionary in Look.painted_rooms(t, which):
				rooms += 1
				plain = plain and room.has("glyph") and (room["glyph"] as String) != ""
		check.call(plain and rooms >= 4, "colour vision: every painted cell carries a letter or symbol in mode %d" % m)
	check.call(Look.scale_glyph(1.0) == "+" and Look.scale_glyph(-1.0) == "-" and Look.scale_glyph(0.0) == "=", "colour vision: the scale symbols")
	CV.mode = CV.STANDARD
	for s: Dictionary in Look.legend_swatches(Look.GRADE):
		check.call(["A", "B", "C"].has(s["label"]), "colour vision: the grade legend names the letters")

	# Saving: the setting round-trips through a config file and clamps a bad value.
	var path := UserFiles.path("test_colour_vision.cfg")
	var config := ConfigFile.new()
	config.set_value(CV.SECTION, CV.KEY, CV.MONOCHROME)
	config.save(path)
	var back := ConfigFile.new()
	back.load(path)
	check.call(CV.clamp_mode(int(back.get_value(CV.SECTION, CV.KEY, 0))) == CV.MONOCHROME, "colour vision: the saved mode reads back")
	check.call(CV.clamp_mode(9) == CV.MONOCHROME and CV.clamp_mode(-3) == CV.STANDARD, "colour vision: a bad saved value is clamped")
	DirAccess.remove_absolute(path)
	CV.mode = saved_mode


static func _colours(list: Array) -> Array[Color]:
	var out: Array[Color] = []
	for c: Color in list:
		out.append(c)
	return out
