extends RefCounted
## The release smoke test (#625, #496): the report shows the catalogue read from data/rooms.cfg and agrees with it.

const Bench := preload("res://tools/bench_tower.gd")
const Clock := preload("res://scripts/sim/clock.gd")


static func run(check: Callable) -> void:
	var lines := SelfCheck.report("")
	var text := "\n".join(lines)
	check.call(text.contains("exists in the build: true"), "self-check: data/rooms.cfg is there")
	check.call(text.contains("0 errors"), "self-check: rooms.cfg parses clean")
	check.call(text.contains("matches the file: true"), "self-check: the catalogue is the file's")
	check.call(SelfCheck.report("res://does_not_exist.sav")[-1].contains("loaded false"), "self-check: a missing save reports not loaded")

	# With a save and a day count, the report loads the save and advances it (#711); the same save gives the same result.
	var path := UserFiles.path("test_self_check_711.sav")
	var tower := Bench.build(7, 6, 1)
	check.call(SaveFiles.write(tower, path), "self-check: a test save was written")
	var first := SelfCheck.report(path, 1)
	check.call(first[-1].contains("after 1 day(s): tick %d" % (tower.tick + Clock.DAY_TICKS)), "self-check: a loaded save advances a day")
	check.call(SelfCheck.report(path, 1)[-1] == first[-1], "self-check: the same save gives the same result")
	DirAccess.remove_absolute(path)
