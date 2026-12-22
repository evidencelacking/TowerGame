extends SceneTree
## Writes a small tower save for the release smoke test (#711). Run it as a Godot script with the output path
## after "--" (docs/deploy.md). The unzipped release exe then loads the save with --self-check-save.

const Bench := preload("res://tools/bench_tower.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "self_check.sav"
	var tower := Bench.build(7, 24, 3)
	for _i in 1500:
		tower.step()
	var ok := SaveFiles.write(tower, out)
	print("wrote %s: %s, tick %d, people %d" % [out, ok, tower.tick, tower.people.count()])
	quit(0 if ok else 1)
