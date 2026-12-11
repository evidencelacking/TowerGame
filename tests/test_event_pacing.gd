extends RefCounted
## Event pacing (#586): a paced random card (burst pipe, stuck elevator, VIP) does not open within a day of another
## random card opening; a blocked roll is skipped, never queued; fire and threat bypass the gap and then set it;
## fixed-date cards are exempt; fire keeps its yearly rate however busy the paced cards are.

const EventsScript := preload("res://scripts/sim/events.gd")

const PACED := 10
const PACED_B := 11
const FIXED := 12
const FIRE_ID := 101
const THREAT_ID := 102
const PERIOD_GAP := EventsScript.DAY_TICKS / 6  ## Ticks between rolls in the stub clock below: six a day.


## A clock that is always at a period's first tick, so every events.tick() rolls.
class StubClock:
	extends RefCounted
	func ticks_in_period() -> int:
		return 0

	func period() -> int:
		return 1

	func ticks_until_minute(_m: int) -> int:
		return 1000


static func _manual(id: int, paced: bool) -> Dictionary:
	return {"id": id, "class": EventsScript.ORDINARY, "manual": true, "paced": paced, "choices": 2, "timeout": 100000, "floor": 0}


static func _rolled(id: int, cls: int, chance: int, den: int, timeout: int) -> Dictionary:
	return {"id": id, "class": cls, "chance": chance, "chance_den": den, "min_stars": 1, "choices": 2, "timeout": timeout, "floor": 0}


## [fires, paced cards opened, paced cards opened within a day of another random card] over `periods` rolls.
static func _fire_rate(with_paced: bool, periods: int) -> Array[int]:
	var events := EventsScript.new()
	events.reseed(77)
	events.kinds = [_rolled(FIRE_ID, EventsScript.FIRE, 402, 100000, 1), _manual(PACED, true)] as Array[Dictionary]
	var clock := StubClock.new()
	var fires := 0
	var paced_opens := 0
	var last_random := -1000000
	var too_close := 0
	for n in periods:
		var at := n * PERIOD_GAP
		if with_paced:
			var before_gap := at - last_random < EventsScript.GAP_TICKS
			var id := events.open(PACED, 0, at)  # a pipe, a stall or a VIP asking every period: the heaviest pressure
			if id != 0:
				paced_opens += 1
				if before_gap:
					too_close += 1
				last_random = at
				events.withdraw(id)
		events.tick(clock, 5, at)
		var burning := false
		for ev in events.open_events():
			burning = burning or ev[1] == FIRE_ID
		if burning:
			fires += 1
			last_random = at
	return [fires, paced_opens, too_close]


static func run(check: Callable) -> void:
	# A paced card blocks the next paced card for a day, and opens again once the day has passed.
	var e := EventsScript.new()
	e.reseed(1)
	e.kinds = [_manual(PACED, true), _manual(PACED_B, true), _manual(FIXED, false)] as Array[Dictionary]
	var first := e.open(PACED, 0, 1000)
	check.call(first != 0, "pacing: the first paced card opens")
	check.call(e.gap_blocks(PACED_B, 1001) and e.open(PACED_B, 0, 1001) == 0, "pacing: a second paced card straight after is blocked")
	check.call(e.open_count() == 1, "pacing: a blocked card is skipped, not queued or half-opened")
	var near := 1000 + EventsScript.GAP_TICKS - 1
	check.call(e.open(PACED_B, 0, near) == 0, "pacing: still blocked one tick short of a day")
	check.call(e.open_count() == 1, "pacing: nothing opened by itself while blocked")
	var fixed := e.open(FIXED, 0, 1001)
	check.call(fixed != 0, "pacing: a fixed-date card ignores the gap")
	e.withdraw(first)
	e.withdraw(fixed)
	check.call(not e.gap_blocks(PACED_B, 1000 + EventsScript.GAP_TICKS) and e.open(PACED_B, 0, 1000 + EventsScript.GAP_TICKS) != 0, "pacing: a day after the first card the next paced one opens")

	# A fixed-date card does not set the gap.
	var f := EventsScript.new()
	f.reseed(1)
	f.kinds = [_manual(PACED, true), _manual(FIXED, false)] as Array[Dictionary]
	f.open(FIXED, 0, 500)
	check.call(not f.gap_blocks(PACED, 501) and f.open(PACED, 0, 501) != 0, "pacing: opening a fixed-date card leaves paced cards free")

	# Fire and threat bypass the gap, then set it for paced cards.
	for cls: int in [EventsScript.FIRE, EventsScript.THREAT]:
		var id: int = FIRE_ID if cls == EventsScript.FIRE else THREAT_ID
		var g := EventsScript.new()
		g.reseed(1)
		g.kinds = [_manual(PACED, true), _rolled(id, cls, 1000, 1000, 100000)] as Array[Dictionary]
		g.open(PACED, 0, 100)  # a paced card has just opened: the gap is set
		g.tick(StubClock.new(), 5, 200)  # the fire or threat rolls on a certain draw
		var kinds_open: Array[int] = []
		for ev in g.open_events():
			kinds_open.append(ev[1])
		check.call(kinds_open.has(id), "pacing: a fire or threat opens inside the gap (class %d)" % cls)
		for ev in g.open_events():
			g.withdraw(ev[0])
		check.call(g.gap_blocks(PACED, 300) and g.open(PACED, 0, 300) == 0, "pacing: and the fire or threat sets the gap again for paced cards (class %d)" % cls)
		check.call(g.open(PACED, 0, 200 + EventsScript.GAP_TICKS) != 0, "pacing: which ends a day after it (class %d)" % cls)

	# The gap is saved: a loaded copy blocks the same way.
	var h := EventsScript.new()
	h.reseed(1)
	h.kinds = [_manual(PACED, true)] as Array[Dictionary]
	h.open(PACED, 0, 4000)
	var copy := EventsScript.new()
	copy.kinds = h.kinds
	check.call(EventsScript.valid_ints(h.state_ints()), "pacing: the saved ints are valid")
	copy.load_ints(h.state_ints())
	check.call(copy.state_ints() == h.state_ints() and copy.gap_blocks(PACED, 4100), "pacing: the gap survives a save and load")

	# Fire rate over a long seeded run: unchanged by paced cards, and near its expected count.
	var periods := 36000  # 6,000 days
	var quiet := _fire_rate(false, periods)
	var busy := _fire_rate(true, periods)
	var expect := periods * 402 / 100000  # about 144
	check.call(quiet[0] == busy[0], "pacing: fire strikes exactly as often with paced cards asking every period (%d vs %d)" % [quiet[0], busy[0]])
	check.call(absi(quiet[0] - expect) * 100 <= expect * 30, "pacing: fire's count over 6,000 days is within 30%% of expected (%d, expected about %d)" % [quiet[0], expect])
	check.call(busy[1] > 0 and busy[2] == 0, "pacing: paced cards open, never within a day of another random card (%d opened, %d too close)" % [busy[1], busy[2]])
