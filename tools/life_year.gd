extends SceneTree
## Life totals per seeded year (#713): runs a fixture for whole 20-day years and prints, for each year, how many retirements,
## births and departures (left town) the life story log recorded, plus the people count. Used to quote a baseline before a
## change to the life rules and the same numbers after it.
## Run: timeout 3000 <godot console exe> --headless --audio-driver Dummy --path . --script res://tools/life_year.gd -- fixture=mixed years=3 seed=42 > life.txt
## Wall-clock time is not read here: the totals depend on the seed alone.

const LifeScript := preload("res://scripts/sim/life.gd")
const Mixed := preload("res://tools/bench_mixed.gd")
const Big := preload("res://tools/bench_big.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Clock := preload("res://scripts/sim/clock.gd")

const DAY_TICKS := 2550
const POLL := 250  ## Ticks between looks at the story log (it keeps the last 50, far more than a poll can add).


func _initialize() -> void:
	var fixture := "mixed"
	var years := 1
	var seed_value := 42
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("fixture="):
			fixture = arg.get_slice("=", 1)
		elif arg.begins_with("years="):
			years = int(arg.get_slice("=", 1))
		elif arg.begins_with("seed="):
			seed_value = int(arg.get_slice("=", 1))
	var t: TowerSim = Mixed.build(seed_value) if fixture == "mixed" else Big.build(seed_value)
	var seen := {}
	var totals := {}
	var ticks := years * Clock.DAYS_PER_YEAR * DAY_TICKS
	var per_year := Clock.DAYS_PER_YEAR * DAY_TICKS
	var start := t.tick
	var year := 0
	for n in ticks:
		t.step()
		if (n + 1) % POLL == 0 or (n + 1) % per_year == 0:
			for k in t.life.story_count():
				var s: Array[int] = t.life.story(k)
				var key := "%d/%d/%d/%d" % [s[0], s[1], s[2], s[3]]
				if not seen.has(key):
					seen[key] = true
					totals[s[1]] = int(totals.get(s[1], 0)) + 1
		if (n + 1) % per_year == 0:
			year += 1
			print("%s seed %d year %d: retired %d, born %d, left town %d, couples %d, promotions %d, people %d, kids %d" % [fixture, seed_value, year, _year_count(totals, LifeScript.RETIREMENT), _year_count(totals, LifeScript.CHILD), _year_count(totals, LifeScript.LEFT_TOWN), _year_count(totals, LifeScript.COUPLE), _year_count(totals, LifeScript.PROMOTION), t.people.count(), t.life.child_ids().size()])
			totals.clear()
	print("done at tick %d (from %d), hash %d" % [t.tick, start, t.state_hash()])
	quit(0)


func _year_count(totals: Dictionary, kind: int) -> int:
	return int(totals.get(kind, 0))
