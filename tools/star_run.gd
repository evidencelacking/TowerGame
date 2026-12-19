extends SceneTree
## Plays the star-climbing bot headless (#718), with `years=N` after the script arguments separator (default 10).
## Prints one YEAR line a game year, then STAR lines (the game day each star was reached), NOTE lines (answered cards) and DONE.

const Bot := preload("res://tools/star_bot.gd")


func _init() -> void:
	var years: int = 10
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("years="):
			years = clampi(int(a.substr(6)), 1, 30)
	var result: Dictionary = Bot.climb(years)
	var days: Dictionary = result["days"]
	for star: int in days:
		print("STAR|%d|day %d|year %.1f" % [star, int(days[star]), float(days[star]) / Bot.DAYS_PER_YEAR])
	print("FACTS|%s" % str(result["facts"]))
	print("BUILT|%s" % str(result["built"]))
	for note: String in result["notes"]:
		print("NOTE|%s" % note)
	print("DONE")
	quit(0)
