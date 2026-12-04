extends RefCounted
## HUD formatting tests (the static helper only; no scene needed).

const Hud := preload("res://scripts/view/hud.gd")
const DemandsScript := preload("res://scripts/sim/demands.gd")
const TowerSimHud := preload("res://scripts/sim/tower.gd")
const StarWindowHud := preload("res://scripts/view/star_window.gd")


static func run(check: Callable) -> void:
	check.call(Hud.format_money(0) == "$0", "zero dollars shows as $0")
	check.call(Hud.format_money(2000000) == "$2,000,000", "the starting funds show with separators")
	check.call(Hud.format_money(-500) == "-$500", "a negative balance shows a leading minus")
	check.call(Hud.format_money(1000) == "$1,000", "exactly four digits get one separator")
	var demands := DemandsScript.new()
	check.call(Hud.format_demands(demands) == "", "no open demand shows nothing in the bar")
	demands.load_ints([(1 << 0) | (1 << 4), 4, -1, 15])
	check.call(Hud.format_demands(demands) == "Needs: security, parking", "open demands are listed by name in the bar")
	# The six periods are named and the rush hours (the long, slow-clock periods) are marked (#543).
	check.call(Hud.PERIOD_NAMES.size() == 6 and Hud.period_text(3) == "Period 3: Lunch rush >>" and Hud.period_text(6) == "Period 6: Night", "hud: periods are named, rush hours get a mark")
	var rushes: Array[int] = []
	for p in range(1, 7):
		if Hud.is_rush(p):
			rushes.append(p)
	check.call(rushes == [1, 3, 5], "hud: periods 1, 3 and 5 are the rush hours (the long ones)")
	# The star window at 5 stars lists the top-rank goal with progress per part (#543).
	var t := TowerSimHud.new(5, 1000)
	t.stars = 5
	var lines := StarWindowHud.lines_for(t)
	check.call(lines[0] == "Top star reached. Goal: the top rank" and lines.size() > 4, "star window at 5 stars: heading is the top-rank goal")
	check.call(lines[1] == "[OK] Stars 5 / 5" and lines[2] == "[X] Population 0 / 15,000" and lines[3] == "[X] Cathedral reached and not charred", "star window at 5 stars: one line per TOP_RANK part with progress")
