extends RefCounted
## Reduce flashing and motion (#614): the option persists, and with it on no effect changes brightness more than
## MotionSettings.MAX_CHANGES_PER_SECOND times a second. Each effect's timing table is checked, and the fireworks schedule is
## worked out from the real show tables. Uses a scratch settings file, never the player's.

const MotionSettings := preload("res://scripts/view/motion_settings.gd")
const Layer := preload("res://scripts/view/celebration_layer.gd")
const Flypast := preload("res://scripts/view/flypast_layer.gd")
const EventLook := preload("res://scripts/view/event_look.gd")
static var SCRATCH: String = UserFiles.path("test_reduce_motion.cfg")
const EVENT_LAYERS: Array[String] = [
	"res://scripts/view/celebration_layer.gd", "res://scripts/view/new_year_layer.gd", "res://scripts/view/parade_layer.gd",
	"res://scripts/view/flypast_layer.gd", "res://scripts/view/event_look.gd", "res://scripts/view/firework_burst.gd",
]


static func run(check: Callable) -> void:
	var old_path: String = MotionSettings.path
	MotionSettings.path = SCRATCH
	_persistence(check)
	_timing_table(check)
	_fireworks(check)
	_layers(check)
	_no_camera(check)
	MotionSettings.enabled = false
	MotionSettings._loaded = true
	MotionSettings.path = old_path


static func _persistence(check: Callable) -> void:
	DirAccess.remove_absolute(SCRATCH)
	MotionSettings._loaded = false
	check.call(not MotionSettings.is_reduced(), "reduce motion: off by default")
	MotionSettings.set_reduced(true)
	MotionSettings.enabled = false
	MotionSettings._loaded = false
	check.call(MotionSettings.is_reduced(), "reduce motion: the setting persists across a reload")
	var config := ConfigFile.new()
	check.call(config.load(SCRATCH) == OK and config.get_value("accessibility", "reduce_motion", false) == true, "reduce motion: saved in settings.cfg, section accessibility")
	MotionSettings.set_reduced(false)
	MotionSettings._loaded = false
	MotionSettings.enabled = true
	check.call(not MotionSettings.is_reduced(), "reduce motion: turning it off persists too")
	DirAccess.remove_absolute(SCRATCH)
	check.call(FileAccess.get_file_as_string("res://scripts/view/settings_window.gd").contains("ReduceMotion"), "reduce motion: the Settings window offers the option")


static func _timing_table(check: Callable) -> void:
	for effect: String in MotionSettings.TIMING:
		var rate: float = MotionSettings.rate(effect)
		check.call(rate <= float(MotionSettings.MAX_CHANGES_PER_SECOND), "reduce motion: %s changes brightness %.2f times a second (max 3)" % [effect, rate])
	for effect: String in ["firework_burst", "firework_sky_flash", "new_year_bulbs", "parade_light_bar", "parade_procession", "flypast_lantern", "fire_flames", "threat_marker", "water_outline", "stalled_car_frame"]:
		check.call(MotionSettings.TIMING.has(effect), "reduce motion: the timing table covers %s" % effect)


## Every kept burst changes brightness twice (the swell starts, the fade starts). No second may hold more than 3 of those.
static func _fireworks(check: Callable) -> void:
	for show: int in [Layer.Show.WEDDING, Layer.Show.HOSTED, Layer.Show.CITY, Layer.Show.VOLLEY]:
		var kept: Array[int] = Layer.soft_bursts(show)
		var events: Array[float] = []
		var spaced: bool = true
		var last: float = -1.0e9
		for n: int in kept:
			var t: float = Layer.burst_time(show, n)
			if t - last < Layer.SOFT_GAP - 0.001:
				spaced = false
			last = t
			events.append(t)
			events.append(t + Layer.SOFT_RISE)
		events.sort()
		var worst: int = 0
		for start: float in events:
			var count: int = 0
			for e: float in events:
				if e >= start and e < start + 1.0:
					count += 1
			worst = maxi(worst, count)
		check.call(not kept.is_empty() and kept[0] == 0 and spaced, "reduce motion: show %d keeps its first burst and spaces the rest" % show)
		check.call(worst <= MotionSettings.MAX_CHANGES_PER_SECOND, "reduce motion: show %d has at most %d brightness changes in any second (worst %d)" % [show, MotionSettings.MAX_CHANGES_PER_SECOND, worst])
	var level_ok: bool = Layer.soft_level(0.0, 2.0) == 0.0 and is_equal_approx(Layer.soft_level(Layer.SOFT_RISE, 2.0), 1.0) and Layer.soft_level(2.0, 2.0) == 0.0
	var monotone: bool = true
	var prev: float = 1.0
	for k in range(30, 200):
		var level: float = Layer.soft_level(float(k) / 100.0, 2.0)
		if level > prev + 0.0001:
			monotone = false
		prev = level
	check.call(level_ok and monotone, "reduce motion: a soft burst swells once and then fades smoothly")


static func _layers(check: Callable) -> void:
	MotionSettings.enabled = true
	MotionSettings._loaded = true
	var layer := Layer.new()
	layer._kind = Layer.Show.HOSTED
	var t: float = Layer.burst_time(Layer.Show.HOSTED, 0) + 0.9 + 0.1
	layer._light(t)
	check.call(layer._glow == 0.0, "reduce motion: no screen-wide flash of the sky while a burst opens")
	check.call(Flypast.x_in_view(0, 1000.0) == Flypast.x_in_view(900, 1000.0) and Flypast.bob_at(40) == 0, "reduce motion: the fly-past lantern hangs still")
	check.call(EventLook._pace(1234) == 0, "reduce motion: blinking and flickering lights are steady at every game speed")
	MotionSettings.enabled = false
	layer._light(t)
	check.call(layer._glow > 0.0, "reduce motion: the sky still flashes with the option off")
	check.call(Flypast.x_in_view(0, 1000.0) != Flypast.x_in_view(900, 1000.0) and EventLook._pace(1234) == 1234, "reduce motion: the fly-past and lights are unchanged with the option off")
	layer.free()


## The camera never moves by itself during an event: no event layer touches it.
static func _no_camera(check: Callable) -> void:
	for path: String in EVENT_LAYERS:
		var text: String = FileAccess.get_file_as_string(path)
		check.call(text.length() > 100 and not text.contains("jump_to(") and not text.contains("camera.follow(") and not text.contains("camera.position ="), "reduce motion: %s never moves the camera" % path.get_file())
