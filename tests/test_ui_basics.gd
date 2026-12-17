extends RefCounted
## UI readability basics (#684): HUD trends, the clickable Needs line, goal bars with how-tos, plain report text,
## the room panel's floor line. View-only helpers; none of them touches the sim.

const Hud := preload("res://scripts/view/hud.gd")
const StarWindowScript := preload("res://scripts/view/star_window.gd")
const StarRulesScript := preload("res://scripts/sim/star_rules.gd")
const MessageLog := preload("res://scripts/view/message_log.gd")
const RushReportScript := preload("res://scripts/sim/rush_report.gd")
const RoomInfo := preload("res://scripts/view/room_info.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const FinanceScript := preload("res://scripts/sim/finance.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const GradesScript := preload("res://scripts/sim/grades.gd")


static func run(check: Callable) -> void:
	# HUD trends.
	check.call(Hud.trend_text(100, 100) == "", "trend: no change shows nothing")
	check.call(Hud.trend_text(120, 100).contains("\u25B2") and Hud.trend_text(120, 100).ends_with("+20"), "trend: a rise shows an up arrow and the delta")
	check.call(Hud.trend_text(80, 100, true).contains("\u25BC") and Hud.trend_text(80, 100, true).ends_with("-$20"), "trend: a fall in money shows a down arrow and a dollar delta")
	var ledger := LedgerScript.new(1000)
	var tpq := FinanceScript.ticks_per_quarter()
	ledger.income(tpq - 5, 300, 0)
	ledger.income(tpq + 5, 700, 0)
	check.call(Hud.balance_last_quarter(ledger, tpq + 10) == 1300, "trend: money against the end of last quarter counts only lines booked before it")
	check.call(Hud.balance_last_quarter(ledger, 10) == 1000, "trend: in the first quarter the baseline is the opening funds")
	# Goals window: rows with progress and a how-to per requirement.
	var t := TowerSim.new(5, 1000)
	var rows := StarWindowScript.goal_rows(t)
	check.call(rows.size() == StarRulesScript.REQUIREMENTS[t.stars + 1].size() and rows[0]["field"] == "population", "goals: one row per requirement of the next star")
	check.call(int(rows[0]["need"]) == 300 and int(rows[0]["have"]) == t.permanent_population() and not rows[0]["ok"], "goals: a row carries value and target")
	for field: String in ["population", "security", "suites", "metro", "demands_met", "vip_good", "stars", "cathedral"]:
		check.call(StarWindowScript.HOWTO.has(field) and str(StarWindowScript.HOWTO[field]) != "", "goals: a how-to exists for %s" % field)
	t.stars = 3
	var flags := StarWindowScript.goal_rows(t)
	var vip_row: Dictionary = {}
	for r: Dictionary in flags:
		if r["field"] == "vip_good":
			vip_row = r
	check.call(int(vip_row["need"]) == 1 and int(vip_row["have"]) == 0, "goals: a yes-or-no requirement is 0 of 1 until met")
	var block := StarWindowScript.build_goal_block(t)
	check.call(block.find_child("Bar_population", true, false) is ProgressBar and block.find_child("HowTo_population", true, false) != null, "goals: the block has a bar and a how-to per unmet row")
	check.call(not "\n".join(StarWindowScript.other_lines(t)).contains("[X]") and StarWindowScript.other_lines(t, true)[0].begins_with(">> "), "goals: the text below the bars has no [X] marks, and the Needs click marks the demands")
	block.free()
	# Text bugs.
	var info := {"kind": "school", "floor_label": "10", "width": 8, "occupants": [] as Array[String], "capacity": 0, "vacant": false, "customers_grade": false, "grade": GradesScript.GRADE_NONE, "rentable": false, "upkeep": 0, "reasons": [] as Array[int]}
	check.call(RoomInfo.lines_for(info)[0] == "Floor 10, width 8", "room panel: one 'Floor' only")
	var quiet := MessageLog.rush_report_text(RushReportScript.pack_a(1, 1000), RushReportScript.pack_b(0, 0), "Local elevator, column 4")
	check.call(quiet == "Morning rush: no waits", "rush line: nobody waited reads plainly")
	var busy := MessageLog.rush_report_text(RushReportScript.pack_a(3, 1000), RushReportScript.pack_b(7, 2), "Local elevator, column 4")
	check.call(busy == "Lunch rush: worst wait 7 min at Local elevator, column 4, 2 gave up", "rush line: worst wait, shaft name and gave-up count")
	check.call(not MessageLog.rush_report_text(RushReportScript.pack_a(5, 1000), RushReportScript.pack_b(3, 0), "X").contains("gave up"), "rush line: no gave-up clause when none did")
