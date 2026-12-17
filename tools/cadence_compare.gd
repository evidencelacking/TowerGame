extends SceneTree
## The slow cadence against the per-tick reference (#459): the daily totals of the mixed tower over three days, the
## throttled run now (tools/cadence_metrics.gd) beside the per-tick figures recorded before the cadence (REFERENCE in
## tests/test_slow_cadence.gd), each with its stated tolerance and a verdict. Exit 1 when any total is out of tolerance.
##   godot --headless --path . --script res://tools/cadence_compare.gd
## The same tolerances gate tests/test_slow_cadence.gd; this prints the whole table so the comparison can be read.

const Metrics := preload("res://tools/cadence_metrics.gd")
const Spec := preload("res://tests/test_slow_cadence.gd")


func _initialize() -> void:
	var rows := Metrics.measure(Spec.DAYS)
	var failures := 0
	print("Daily totals on bench_mixed (seed 42), %d days: throttled now vs the per-tick reference" % Spec.DAYS)
	print("%-6s %-11s %12s %12s %9s  %-18s %s" % ["day", "column", "throttled", "per-tick", "diff %", "tolerance", "verdict"])
	var hotel := 0
	var hotel_ref := 0
	for day in rows.size():
		for c in Metrics.COLUMNS.size():
			var now: int = rows[day][c]
			var ref: int = Spec.REFERENCE[day][c]
			var name: String = Metrics.COLUMNS[c]
			if name == "hotel":
				hotel += now
				hotel_ref += ref
				continue  # judged over the days together, below
			var tolerance := ""
			var ok := true
			if name == "rent":
				tolerance = "%d%%" % Spec.RENT_TOLERANCE_PERCENT
				ok = Spec._within_percent(now, ref, Spec.RENT_TOLERANCE_PERCENT)
			elif name == "sale" or name == "shop":
				tolerance = "exact"
				ok = now == ref
			elif name == "complaints":
				tolerance = "%d%%" % Spec.COMPLAINT_TOLERANCE_PERCENT
				ok = Spec._within_percent(now, ref, Spec.COMPLAINT_TOLERANCE_PERCENT)
			elif name.begins_with("grade"):
				tolerance = "%d rooms" % Spec.GRADE_TOLERANCE
				ok = absi(now - ref) <= Spec.GRADE_TOLERANCE
			else:
				tolerance = "%d%%" % Spec.QUALITY_TOLERANCE_PERCENT
				ok = Spec._within_percent(now, ref, Spec.QUALITY_TOLERANCE_PERCENT)
			if not ok:
				failures += 1
			print("%-6d %-11s %12d %12d %9s  %-18s %s" % [day + 1, name, now, ref, _diff(now, ref), tolerance, "ok" if ok else "OUT"])
	var hotel_ok := Spec._within_percent(hotel, hotel_ref, Spec.HOTEL_TOLERANCE_PERCENT)
	if not hotel_ok:
		failures += 1
	print("%-6s %-11s %12d %12d %9s  %-18s %s" % ["all", "hotel", hotel, hotel_ref, _diff(hotel, hotel_ref), "%d%% over the days" % Spec.HOTEL_TOLERANCE_PERCENT, "ok" if hotel_ok else "OUT"])
	print("RESULT: %s (%d out of tolerance)" % ["WITHIN TOLERANCE" if failures == 0 else "OUT OF TOLERANCE", failures])
	quit(0 if failures == 0 else 1)


func _diff(now: int, ref: int) -> String:
	if ref == 0:
		return "0.0" if now == 0 else "n/a"
	return "%+.1f" % (100.0 * (now - ref) / ref)
