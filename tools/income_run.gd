extends SceneTree
## Yearly net income of a fixed tower under this code's calendar (#586). Two steps, so one tower is measured under
## two calendars (build it with the old code, measure with each):
##   --script res://tools/income_run.gd -- save=FILE [build_days=24] strategy
##   --script res://tools/income_run.gd -- load=FILE
## `save` builds the strategy with money no object and writes the tower's save to FILE. `load` loads it (migrating an
## older save) and plays one year. Prints `NET|start funds|net over one year|people|stars` and `KINDS|{Ledger kind: dollars}`.

const Play := preload("res://tools/balance_play.gd")


func _init() -> void:
	var days := 24
	var save_to := ""
	var load_from := ""
	var strategy := "mixed"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("build_days="):
			days = clampi(int(a.substr(11)), 1, 200)
		elif a.begins_with("save="):
			save_to = a.substr(5)
		elif a.begins_with("load="):
			load_from = a.substr(5)
		elif Play.STRATEGIES.has(a):
			strategy = a
	if save_to != "":
		var built: Dictionary = Play.build_save(strategy, days)
		var file := FileAccess.open(save_to, FileAccess.WRITE)
		file.store_string(var_to_str(built["save"]))
		file.close()
		print("BUILT|%s|%s" % [strategy, str(built["built"])])
	if load_from != "":
		var data: Dictionary = str_to_var(FileAccess.get_file_as_string(load_from))
		var r: Dictionary = Play.net_over_year(data)
		if r.is_empty():
			print("FAILED|the save did not load")
		else:
			print("NET|%d|%d|%d|stars %d" % [r["start"], r["net"], r["people"], r["stars"]])
			print("KINDS|%s" % str(r["by_kind"]))
	print("DONE")
	quit(0)
