extends SceneTree
## Headless game tests. Prints only failures, then a final summary line that
## tools/check.py requires. Exit code is the number of failures.

## Every tests/test_*.gd is run, in name order, through its static run(check): adding a test is adding a
## file, with nothing to register here. A test that another test calls itself (test_detailed_batch1) simply
## runs twice; tests share no state, so the order does not matter.
## CI splits the files across parallel jobs (#571): TEST_SHARD="i/n" runs every n-th file in name
## order, starting with the i-th (1-based). Unset runs them all.
## TEST_DIR (environment) points the runner at another folder, for the tool test of a broken file.
var TEST_DIR: String = "res://tests/"
const TOP_SLOWEST := 10

var failures := 0
## Wall time per test file in ms, to find the slow ones.
var _timings: Array = []


func _initialize() -> void:
	if OS.get_environment("TEST_DIR") != "":
		TEST_DIR = OS.get_environment("TEST_DIR")
	var names: Array[String] = []
	for file in DirAccess.get_files_at(TEST_DIR):
		if file.begins_with("test_") and file.ends_with(".gd"):
			names.append(file)
	names.sort()
	names = shard_of(names, OS.get_environment("TEST_SHARD"))
	# Load every file first: one that does not compile cannot run, and a test that reaches it (or
	# waits on its frames) may then hang until the timeout (#719). Stop at once, naming the file.
	var scripts: Array[GDScript] = []
	for file in names:
		var script: GDScript = load(TEST_DIR + file)
		if script == null or not script.can_instantiate():
			print("FAIL: %s%s does not compile (see the parse error above)" % [TEST_DIR, file])
			print("TESTS FINISHED failures=%d" % (failures + 1))
			quit(failures + 1)
			return
		scripts.append(script)
	for i: int in names.size():
		var file: String = names[i]
		var script: GDScript = scripts[i]
		var started: int = Time.get_ticks_msec()
		await script.call("run", check)  # a test may wait for frames (the renderer tests do)
		_timings.append([Time.get_ticks_msec() - started, file])
	var total: int = 0
	for t: Array in _timings:
		total += t[0]
	_timings.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var slowest: Array[String] = []
	for i: int in mini(TOP_SLOWEST, _timings.size()):
		slowest.append("%s %d ms" % [_timings[i][1], _timings[i][0]])
	print("SLOWEST: " + ", ".join(slowest))
	print("TOTAL: %d ms over %d files" % [total, _timings.size()])
	print("TESTS FINISHED failures=%d" % failures)
	quit(failures)


## The files one shard runs. "i/n" keeps every n-th name from the i-th (1-based); anything else
## (unset or malformed) keeps every name, so a bad value never silently skips tests.
static func shard_of(names: Array[String], spec: String) -> Array[String]:
	var parts := spec.split("/")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return names
	var index := parts[0].to_int()
	var count := parts[1].to_int()
	if count < 1 or index < 1 or index > count:
		return names
	var kept: Array[String] = []
	for i: int in names.size():
		if i % count == index - 1:
			kept.append(names[i])
	return kept


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: " + message)
