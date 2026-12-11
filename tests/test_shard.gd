extends RefCounted
## CI's parallel jobs (#571): run_tests.gd's shard_of splits the test files with none lost or doubled.

const Runner := preload("res://tests/run_tests.gd")


static func run(check: Callable) -> void:
	var names: Array[String] = []
	for i: int in 10:
		names.append("test_%02d.gd" % i)
	var seen: Array[String] = []
	for index: int in range(1, 4):
		seen.append_array(Runner.shard_of(names, "%d/3" % index))
	seen.sort()
	check.call(seen == names, "three shards cover every file exactly once")
	var second: Array[String] = ["test_01.gd", "test_04.gd", "test_07.gd"]
	check.call(Runner.shard_of(names, "2/3") == second, "shard 2/3 takes every third file from the second")
	for bad: String in ["", "0/3", "4/3", "x/3", "1"]:
		check.call(Runner.shard_of(names, bad) == names, "shard '%s' runs every file" % bad)
