extends RefCounted
## The Fourth of July view (#552): the renderer plays the roof show (hosted) or the city's small one when the sim's show count rises at
## 21:00, does not replay a show a loaded save already held, and the sim's count is the only input. The art itself is checked by
## tools/capture_fireworks.gd (contact sheets in docs/shots) and the burst tables by test_fireworks.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Fourth := preload("res://scripts/sim/fourth_of_july.gd")
const Layer := preload("res://scripts/view/celebration_layer.gd")


static func run(check: Callable) -> void:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return
	for hosted in [true, false]:
		var t := TowerSim.new(5, 1000000)
		# A save that already held three shows is what the renderer first looks at.
		t.fourth.load_ints([Fourth.IDLE, 0, Fourth.LEVEL_NONE, 0, 0, 3, 0, 0, 0, 0, 0])
		var renderer := TowerRenderer.new()
		loop.root.add_child(renderer)
		renderer.set_tower(t)
		await loop.process_frame
		await loop.process_frame
		var back: Node2D = renderer.get("_celebration")
		check.call(back != null and not back.call("playing"), "fourth view: a loaded save does not replay old shows")
		# 21:00 comes: the count rises, and the right show plays.
		t.fourth.load_ints([Fourth.ACTIVE, 0, Fourth.LEVEL_HOST if hosted else Fourth.LEVEL_CITY, 0, 0, 4, 0, 0, 1, 0, 1])
		renderer.call("_follow_fourth")
		var want: int = Layer.Show.HOSTED if hosted else Layer.Show.CITY
		check.call(back.call("playing") and back.get("_kind") == want, "fourth view: %s plays when the count rises" % ("the roof show" if hosted else "the city show"))
		check.call(back.get("_look") == Layer.Look.PATRIOTIC, "fourth view: in red, white and blue")
		renderer.queue_free()
