extends SceneTree
## Tower Desk advice on scripted-bot towers (#700): plays a balance strategy (tools/balance_play.gd) and prints the ranked advice
## the first day each star count is held and again a few days later. Nothing is changed or saved.
##   godot --headless --path . --script res://tools/advice_survey.gd -- [strategy] [years=10]
## Lines: `ADV|strategy|day|stars|pop|id|text|reason`, `FACT|strategy|day|key=value ...`, `DONE`. Not part of the test suite.
## Every loop is bounded by its count (years times days a year, ticks a day).

const Play := preload("res://tools/balance_play.gd")
const Advice := preload("res://scripts/sim/advice.gd")
const BenchMixed := preload("res://tools/bench_mixed.gd")
const BenchBig := preload("res://tools/bench_big.gd")
const AFTER_DAYS := 5  ## A second look this many days after a star is first held.


func _init() -> void:
	var years := 10
	var names: Array[String] = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("years="):
			years = clampi(int(a.substr(6)), 1, Play.YEARS)
		elif Play.STRATEGIES.has(a):
			names.append(a)
	if names.is_empty():
		names = Play.STRATEGIES.duplicate()
	for strategy in names:
		_survey(strategy, years)
	if OS.get_cmdline_user_args().has("bench"):
		_bench("mixed", BenchMixed.build(42))
		_bench("big", BenchBig.build(42))
	print("DONE")
	quit(0)


func _survey(strategy: String, years: int) -> void:
	var run: RefCounted = (load("res://tools/balance_play.gd") as GDScript).new()
	run.call("_setup", strategy, Play.SEED, -1)  # builds the tower in run._t before the first day
	var seen: Dictionary = {}
	var later: Dictionary = {}
	for day in years * Play.DAYS_PER_YEAR:
		run.call("_build_day")
		var t: Object = run.get("_t")
		for _i in Play.DAY_TICKS:
			t.step()
		var stars: int = t.stars
		if not seen.has(stars):
			seen[stars] = day
			_report(strategy, day, t)
		elif day == int(seen[stars]) + AFTER_DAYS and not later.has(stars):
			later[stars] = day
			_report(strategy, day, t)
		if t.ledger.balance < 0:
			print("NOTE|%s|bankrupt on day %d" % [strategy, day])
			return
	# The bots stall at 3 stars (docs/balance.md), so the top two stars are read off their last tower with the rating set by hand.
	var last: Object = run.get("_t")
	for forced in [4, 5]:
		last.stars = forced
		_report("%s(stars set to %d)" % [strategy, forced], years * Play.DAYS_PER_YEAR, last)


func _report(strategy: String, day: int, t: Object) -> void:
	var f: Dictionary = Advice.facts(t)
	var keys: Array = f.keys()
	keys.sort()
	var parts: Array[String] = []
	for k: String in keys:
		if int(f[k]) != 0 and int(f[k]) != -1:
			parts.append("%s=%d" % [k, int(f[k])])
	print("FACT|%s|%d|%s" % [strategy, day, " ".join(parts)])
	for row: Dictionary in Advice.rank(f):
		print("ADV|%s|%d|%d|%d|%s|%s|%s" % [strategy, day, t.stars, int(f["pop"]), row["id"], row["text"], row["reason"]])


## A fixture tower from the benches, a day on, as it stands.
func _bench(label: String, t: Object) -> void:
	for _i in Play.DAY_TICKS:
		t.step()
	_report("bench_" + label, 0, t)
