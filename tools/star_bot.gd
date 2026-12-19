extends "res://tools/scenario_bot.gd"
## The star-climbing bot (#718): plays the "stars" strategy of tools/balance_play.gd (offices for people, then the suites,
## parking, security, medical, recycling and metro that stars 4 and 5 ask for) and answers the event cards like a player
## (tools/scenario_bot.gd), so the VIP visit can happen. It only measures: no sim number is changed.
## Run by tools/star_run.gd. Every loop is bounded by the years asked for.

var _star_day: Dictionary = {}  ## Star reached -> game day it was first seen.


## Plays `years` game years of the stars strategy. Returns {"rows": [[year, funds, people, stars, status, top floor]], "days": {star: day},
## "notes", "built", "facts"}.
static func climb(years: int, seed_value: int = SEED) -> Dictionary:
	var run: RefCounted = (load("res://tools/star_bot.gd") as GDScript).new()
	return run.call("_climb", years, seed_value)


func _climb(years: int, seed_value: int) -> Dictionary:
	_setup(STARS, seed_value, -1)
	var rows: Array = []
	var day := 0
	var status := "ok"
	for year in range(1, years + 1):
		for _d in DAYS_PER_YEAR:
			_build_day()
			for i in DAY_TICKS:
				if i % CARD_EVERY == 0:
					_answer_cards()
				_t.step()
			day += 1
			if not _star_day.has(_t.stars):
				_star_day[_t.stars] = day
			if _t.ledger.balance < 0:
				status = "bankrupt"
				break
		rows.append([year, _t.ledger.balance, _t.permanent_population(), _t.stars, status, _t.rooms.highest_room_floor(_t.grid)])
		print("YEAR|%d|%d|%d|%d|%s|%d" % [year, _t.ledger.balance, _t.permanent_population(), _t.stars, status, _t.rooms.highest_room_floor(_t.grid)])
		if status != "ok":
			break
	return {"rows": rows, "days": _star_day, "notes": _notes, "built": _counts, "facts": _t.star_facts()}
