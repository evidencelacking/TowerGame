extends RefCounted
## The release smoke test (#625, #496): the report shows the catalogue read from data/rooms.cfg and agrees with it.


static func run(check: Callable) -> void:
	var lines := SelfCheck.report("")
	var text := "\n".join(lines)
	check.call(text.contains("exists in the build: true"), "self-check: data/rooms.cfg is there")
	check.call(text.contains("0 errors"), "self-check: rooms.cfg parses clean")
	check.call(text.contains("matches the file: true"), "self-check: the catalogue is the file's")
	check.call(SelfCheck.report("res://does_not_exist.sav")[-1].contains("loaded false"), "self-check: a missing save reports not loaded")
