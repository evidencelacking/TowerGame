extends SceneTree
## Plays the scripted builder on each scenario headless and prints the result (#583):
##   godot --headless --path . --script res://tools/scenario_run.gd -- [scenario=1|2|3] [strategy ...] [seed=42] [difficulty=easy|normal|hard] [trace]
## Lines: `RESULT|scenario|difficulty|strategy|status|days|date|stars|people|funds|top floor|score`, `TRACE|...` per quarter with
## "trace", `DONE`. With no scenario or strategy it tries every scenario with every builder strategy. It measures; it
## changes no target. Every loop is bounded by its count.

const Bot := preload("res://tools/scenario_bot.gd")


func _init() -> void:
	var only: Array[int] = []
	var strategies: Array[String] = []
	var seed_value: int = Bot.SEED
	var trace := false
	var preset: int = Difficulty.NORMAL
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("scenario="):
			only.append(a.substr(9).to_int())
		elif a.begins_with("seed="):
			seed_value = a.substr(5).to_int()
		elif a.begins_with("difficulty="):
			preset = Difficulty.NAMES.find(a.substr(11).capitalize())
			if preset < 0 or preset == Difficulty.CUSTOM:
				push_error("difficulty must be easy, normal or hard")
				quit(1)
				return
		elif a == "trace":
			trace = true
		elif Bot.STRATEGIES.has(a) or a == Bot.BOOM:
			strategies.append(a)
	if only.is_empty():
		only = ScenarioTable.ids()
	var only_default := strategies.is_empty()
	if strategies.is_empty():
		strategies = Bot.STRATEGIES.duplicate()
	for id in only:
		var list := strategies.duplicate()
		if only_default and ScenarioTable.field(id, "hotel_rooms", 0) > 0:
			list.append(Bot.BOOM)  # the hotel-count strategy joins the default list on a hotel_rooms goal
		for strategy in list:
			var r: Dictionary = Bot.attempt(id, strategy, seed_value, preset)
			print("RESULT|%s|%s|%s|%s|%d|%s|%d|%d|%d|%d|%d" % [ScenarioTable.title(id), Difficulty.label(preset), strategy, r["status"], r["days"], r["date"], r["stars"], r["people"], r["funds"], r["top"], r["score"]])
			for note: String in r["notes"]:
				print("NOTE|%s|%s|%s" % [ScenarioTable.title(id), strategy, note])
			if trace:
				for line: String in r["trace"]:
					print("DETAIL|%s|%s|%s" % [ScenarioTable.title(id), strategy, line])
				for row: Array in r["rows"]:
					print("TRACE|%s|%s|q%d funds %d people %d stars %d top %d" % [ScenarioTable.title(id), strategy, row[0], row[1], row[2], row[3], row[4]])
	print("DONE")
	quit(0)
