class_name Difficulty
extends RefCounted
## Difficulty presets (#380): a small table of integer percent multipliers, one row per preset, applied where each knob
## is read as value * percent / 100. Normal is all 100, so it changes nothing. Chosen when a tower is built and saved
## with it; it never changes mid-game.
##
## Never scaled, under any preset: star population thresholds, the top rank, unlock order, structural rules, the clock.
## All numbers here are our own guesses (docs/tuning.md, Presets).

const EASY := 0
const NORMAL := 1
const HARD := 2
const CUSTOM := 3  ## The New Game screen's own values (#639): every knob below set by the player, 50 to 200 percent.
const DEFAULT := NORMAL
const NAMES: Array[String] = ["Easy", "Normal", "Hard", "Custom"]

const FUNDS := "funds"  ## Starting funds.
const INCOME := "income"  ## Rent and hotel takings.
const CHANCE := "chance"  ## How often fire, threats and stuck elevators strike.
const COST := "cost"  ## What rescue, ransom, repair and the plumber cost.
const MOOD := "mood"  ## How far a mood moves in a day (Mood.STEP).
const BUILD := "build"  ## What building costs: every room, shaft, floor and car (#639).
## The knobs only Custom sets (#639); a preset leaves them at 100 (and the toggles on).
const PATIENCE := "patience"  ## Tenant patience: Mood.LEAVE_DAYS and Evaluation.OFFICE_RED_DAYS, rounded, at least 1 day.
const ELEVATOR := "elevator"  ## Elevator patience: the queue time before riders give up (the stress a waiting minute adds).
const PACE := "pace"  ## The gap between star demands and between VIP visits. Never skips a demand.
const STALLS := "stalls"  ## Toggles, 1 on and 0 off: stuck elevators, pests, fire, bomb threats.
const PESTS := "pests"
const FIRE := "fire"
const BOMBS := "bombs"
const DEADLINE := "deadline"  ## A scenario's deadline (#690): base quarters * percent / 100, rounded, at least 1. Easy 150, Normal and Hard 100.

const TABLE: Array[Dictionary] = [
	{FUNDS: 150, INCOME: 120, CHANCE: 50, COST: 50, MOOD: 125, BUILD: 80, DEADLINE: 150},
	{FUNDS: 100, INCOME: 100, CHANCE: 100, COST: 100, MOOD: 100, BUILD: 100, DEADLINE: 100},
	{FUNDS: 75, INCOME: 90, CHANCE: 150, COST: 125, MOOD: 75, BUILD: 120, DEADLINE: 100},
	{FUNDS: 100, INCOME: 100, CHANCE: 100, COST: 100, MOOD: 100, BUILD: 100, DEADLINE: 100},  ## Custom reads its own values instead.
]

const MIN_PERCENT := 50
const MAX_PERCENT := 200
## Custom's values, in this order, saved as one int array. The first ten are percents, the last four are 0 or 1.
const PERCENT_KNOBS: Array[String] = [FUNDS, INCOME, CHANCE, COST, MOOD, BUILD, PATIENCE, ELEVATOR, PACE, DEADLINE]
const TOGGLE_KNOBS: Array[String] = [STALLS, PESTS, FIRE, BOMBS]
const CUSTOM_SIZE := 14
## What a tower with no Custom values is built with, and the unlimited balance of a sandbox tower (our own number).
const SANDBOX_FUNDS := 1000000000

## One line per Custom knob for the New Game screen's tooltips.
const HELP: Dictionary = {
	FUNDS: "Starting funds, as a percent of the funds you pick.",
	INCOME: "Rent and hotel takings, as a percent.",
	CHANCE: "How often fire, bomb threats and stuck elevators strike.",
	COST: "What rescue, ransom, repair and the plumber cost.",
	MOOD: "How far a mood moves in a day: higher recovers faster.",
	BUILD: "What building costs, for every room, shaft, floor and car.",
	PATIENCE: "How many low days tenants put up with before they leave.",
	ELEVATOR: "How long riders queue for a lift before they give up.",
	PACE: "The gap between star demands and between VIP visits. A demand is never skipped.",
	DEADLINE: "How long a scenario gives you, as a percent of its quarters (rounded to a whole quarter, at least 1).",
	STALLS: "Elevators can stall with riders aboard.",
	PESTS: "Dirty hotel rooms can grow pests.",
	FIRE: "Fires can start.",
	BOMBS: "Bomb threats can arrive. Star 3 still needs a security office.",
}


static func is_valid(preset: Variant) -> bool:
	return typeof(preset) == TYPE_INT and preset >= EASY and preset <= CUSTOM


## The percent for a knob; an unknown preset reads as Normal.
static func percent(preset: int, knob: String) -> int:
	if not is_valid(preset):
		return 100
	return int(TABLE[preset][knob])


## Custom's default values: every percent 100 and every toggle on, which plays exactly as Normal.
static func custom_default() -> Array[int]:
	var out: Array[int] = []
	for _knob in PERCENT_KNOBS:
		out.append(100)
	for _knob in TOGGLE_KNOBS:
		out.append(1)
	return out


## True for a whole Custom array: the right size, percents from 50 to 200, toggles 0 or 1.
static func valid_custom(ints: Variant) -> bool:
	if not ints is Array or ints.size() != CUSTOM_SIZE:
		return false
	for i in CUSTOM_SIZE:
		if typeof(ints[i]) != TYPE_INT:
			return false
		if i < PERCENT_KNOBS.size():
			if ints[i] < MIN_PERCENT or ints[i] > MAX_PERCENT:
				return false
		elif ints[i] != 0 and ints[i] != 1:
			return false
	return true


## An edited array brought into range: percents clamped to 50 to 200, toggles to 0 or 1, a wrong size reset to the default.
static func clamp_custom(ints: Array) -> Array[int]:
	var out := custom_default()
	if ints.size() != CUSTOM_SIZE:
		return out
	for i in CUSTOM_SIZE:
		if typeof(ints[i]) != TYPE_INT:
			continue
		out[i] = clampi(ints[i], MIN_PERCENT, MAX_PERCENT) if i < PERCENT_KNOBS.size() else clampi(ints[i], 0, 1)
	return out


## The index of a Custom knob in the saved array, -1 for an unknown name.
static func custom_index(knob: String) -> int:
	var at := PERCENT_KNOBS.find(knob)
	if at != -1:
		return at
	var toggle := TOGGLE_KNOBS.find(knob)
	return -1 if toggle == -1 else PERCENT_KNOBS.size() + toggle


## What a knob reads under a preset and Custom's values: a percent (100 is today's number) or, for a toggle, 1 or 0.
## Only Custom moves the knobs a preset does not name.
static func value(preset: int, custom: Array, knob: String) -> int:
	if preset == CUSTOM and valid_custom(custom):
		return int(custom[custom_index(knob)])
	if TOGGLE_KNOBS.has(knob):
		return 1
	if is_valid(preset) and TABLE[preset].has(knob):
		return int(TABLE[preset][knob])
	return 100


## The money knobs a scenario on Hard reads instead of Hard's free-play row (#690): a mild penalty (funds and building cost
## Normal, rent 95%) so a Hard scenario is harder to win but never starts poor. Hard's event, cost and mood knobs still apply.
## Measured with the scenario bot (docs/scenarios.md): building at 102% or more loses Hotel boom, which wins with 0 days to spare at rent 95%.
const SCENARIO_HARD: Dictionary = {FUNDS: 100, INCOME: 95, BUILD: 100}

## The money knobs a scenario on Easy reads (#701): funds, rent and building cost are all Normal's, because Easy's 150% funds and
## 80% building cost won Hotel boom on day 15. Easy keeps its events, mood and 150% deadline.
const SCENARIO_EASY: Dictionary = {FUNDS: 100, INCOME: 100, BUILD: 100}


## What a knob reads when the tower may be playing a scenario: a Hard preset's money knobs read the SCENARIO_HARD row inside one.
## An Easy preset's money knobs read the SCENARIO_EASY row; Custom (never judged) keeps its own numbers.
static func value_in(preset: int, custom: Array, knob: String, in_scenario: bool) -> int:
	if in_scenario and preset == HARD and SCENARIO_HARD.has(knob):
		return int(SCENARIO_HARD[knob])
	if in_scenario and preset == EASY and SCENARIO_EASY.has(knob):
		return int(SCENARIO_EASY[knob])
	return value(preset, custom, knob)


## base days scaled by a patience percent, rounded, never under 1: 5 days at 100 is 5, at 50 is 3, at 200 is 10.
static func days(base: int, pct: int) -> int:
	return maxi(1, (base * pct + 50) / 100)


## A waiting minute's stress at an elevator patience percent: more patience, less stress, never under 1. Exact at 100.
static func queue_stress(base: int, pct: int) -> int:
	return maxi(1, (base * 100 + pct / 2) / maxi(1, pct)) if base > 0 else 0


## "Normal", "Custom", "Sandbox" or "Custom sandbox": what the HUD, the save list and the scenario results call a tower
## that is not a plain preset. Empty for Easy, Normal and Hard without the sandbox.
static func mode_label(preset: int, sandbox: bool) -> String:
	if preset == CUSTOM:
		return "Custom sandbox" if sandbox else "Custom"
	return "Sandbox" if sandbox else ""


## True when a tower of this kind counts for scenario completion: the three presets, never Custom or the sandbox.
static func counts_for_scenarios(preset: int, sandbox: bool) -> bool:
	return preset != CUSTOM and not sandbox


static func _signed(pct: int) -> String:
	return "%+d%%" % (pct - 100)


static func _often(pct: int) -> String:
	if pct == 50:
		return "half as often"
	if pct == 200:
		return "twice as often"
	return "%d%% as often" % pct


## The plain-language line the New Game screen shows beside the choice: exactly what it changes from Normal, in a fixed
## order. starting_funds is the funds the player picked, scaled here by the funds percent.
static func summary(preset: int, custom: Array, sandbox: bool, starting_funds: int) -> String:
	var parts: Array[String] = []
	var funds := scale_value(starting_funds, value(preset, custom, FUNDS))
	if sandbox:
		parts.append("Unlimited money, marked on the save, and it never counts for scenarios")
	else:
		parts.append("Start with %s" % money(funds))
	var income := value(preset, custom, INCOME)
	if income != 100:
		parts.append("rent and hotel takings %s" % _signed(income))
	var chance := value(preset, custom, CHANCE)
	if chance != 100:
		parts.append("fires, threats and stuck elevators %s" % _often(chance))
	var cost := value(preset, custom, COST)
	if cost != 100:
		parts.append("rescues, ransoms, repairs and the plumber cost %d%%" % cost)
	var mood := value(preset, custom, MOOD)
	if mood != 100:
		parts.append("moods move %d%% as fast" % mood)
	var build := value(preset, custom, BUILD)
	if build != 100:
		parts.append("building costs %d%%" % build)
	var patience := value(preset, custom, PATIENCE)
	if patience != 100:
		parts.append("tenant patience %d%%" % patience)
	var elevator := value(preset, custom, ELEVATOR)
	if elevator != 100:
		parts.append("elevator patience %d%%" % elevator)
	var pace := value(preset, custom, PACE)
	if pace != 100:
		parts.append("the gap between demands and between VIP visits %d%%" % pace)
	var deadline := value(preset, custom, DEADLINE)
	if deadline != 100:
		parts.append("scenario deadlines %d%%" % deadline)
	if preset == HARD and not sandbox:
		parts.append("in a scenario, rent and hotel takings %d%%" % SCENARIO_HARD[INCOME])
	if preset == EASY and not sandbox and funds != starting_funds:
		parts.append("in a scenario, you start with %s and rent and building costs are Normal's" % money(scale_value(starting_funds, SCENARIO_EASY[FUNDS])))
	var off: Array[String] = []
	for knob in TOGGLE_KNOBS:
		if value(preset, custom, knob) == 0:
			off.append(["stuck elevators", "pests", "fires", "bomb threats"][TOGGLE_KNOBS.find(knob)])
	if not off.is_empty():
		parts.append("no " + ", ".join(off))
	if preset == CUSTOM:
		parts.append("marked Custom, and it never counts for scenarios")
	return " \u00b7 ".join(parts)


## A scenario's base quarters at a deadline percent: rounded to the nearest whole quarter, never under 1.
static func deadline_quarters(base: int, pct: int) -> int:
	return maxi(1, (base * pct + 50) / 100)


## value * percent / 100 in whole numbers, for a percent already read.
static func scale_value(amount: int, pct: int) -> int:
	return amount * pct / 100


## value * percent / 100 in whole numbers.
static func scale(value: int, preset: int, knob: String) -> int:
	return value * percent(preset, knob) / 100


## Whole dollars with thousands commas, for card texts that quote a scaled price: 25000 reads "$25,000".
static func money(amount: int) -> String:
	var digits := str(amount)
	var out := ""
	for n in digits.length():
		if n > 0 and (digits.length() - n) % 3 == 0:
			out += ","
		out += digits[n]
	return "$" + out


static func label(preset: int) -> String:
	return NAMES[preset] if is_valid(preset) else NAMES[DEFAULT]
