class_name TenantRequests
extends RefCounted
## Tenant requests (#584): now and then a long-standing tenant asks the owner for one thing, and a kept promise pays.
## Our own design on the owner's gameplay review; every number below is a tunable constant. Integers only, one seeded stream.
##
## Gates (all must hold when a request is rolled): the tower has MIN_STARS, no star demand is open (Demands.all_met), no event card is
## open, fewer than MAX_OPEN requests are open, at least MIN_GAP_DAYS since the last raised, and it is a weekday start.
## The roll is 1 in ROLL_DEN per weekday start (16 weekdays in the 20-day year, so about 2 requests a year). The requester is drawn
## from the people who arrived before the start of the day RESIDENT_DAYS ago (one open request per tenant and per room).
##
## Kinds: FOOD (an office wants a cafe or other food room within FOOD_FLOORS floors), EXPRESS (an office wants an express stop within
## EXPRESS_FLOORS floors; longer deadline), QUIET (a condo or hotel room wants no office or noise source within QUIET_FLOORS floors),
## PARKING (a hotel suite wants a free parking space; from SUITE_STARS). A request already satisfied when raised is skipped.
##
## A request is met whenever it is found satisfied (checked at each period start) up to its deadline plus GRACE_DAYS, and missed after.
## Reward per kind (REWARDS): dollars (a windfall, capped at YEAR_CAP of payments a year) and/or mood on the room's people. A miss drops
## the requester's mood by half the mood reward, never below Mood.LOW_BELOW, so a miss alone cannot make them leave. Mood drifts back to
## its target daily, so the mood reward is a nudge, not a lasting change.
##
## Saved ints: rolls, rng state, next person id at the last two day starts (newest first), day of the last raise, paid year, paid
## dollars in that year, request count, then per request: kind, person id, room, raised day, deadline day.

const Rng := preload("res://scripts/sim/sim_rng.gd")
const ClockScript := preload("res://scripts/sim/clock.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const NoiseScript := preload("res://scripts/sim/noise.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")

const SEED_SALT := 0x54524551  ## "TREQ".
const FOOD := 1
const EXPRESS := 2
const QUIET := 3
const PARKING := 4

const MIN_STARS := 2
const SUITE_STARS := 3
const MAX_OPEN := 2
const ROLL_DEN := 8  ## A request is rolled with a 1 in this chance at each weekday start.
const MIN_GAP_DAYS := 2  ## At least this many days between two raised requests.
const DEADLINE_DAYS := 3
const EXPRESS_DEADLINE_DAYS := 6
const GRACE_DAYS := 1  ## A request met within this many days after its deadline still counts.
const FOOD_FLOORS := 5
const EXPRESS_FLOORS := 10
const QUIET_FLOORS := 2
const FOOD_KINDS: Array[String] = ["cafe", "fast_food", "restaurant", "deli", "pizza", "sushi", "fine_dining"]
const MONEY_REWARD := 10000
const MOOD_REWARD := 10
const YEAR_CAP := 50000  ## Dollars of money rewards paid in one year.
const MISS_MOOD := MOOD_REWARD / 2  ## Half the reward, as a mood drop on the requester.
const NO_DAY := -1000
## Reward per kind: [dollars, mood]. The owner's balance call (#584): offices pay money, residents get mood.
const REWARDS: Dictionary = {FOOD: [MONEY_REWARD, 0], EXPRESS: [MONEY_REWARD, 0], QUIET: [0, MOOD_REWARD], PARKING: [0, MOOD_REWARD]}
const FIELDS := 5
const HEADER := 8

var rolls: int = 0  ## Rolls made so far, so the hash can stay empty until the first.
var _rng := Rng.new()
var _newest_ids: int = 0  ## Next person id at the last day start.
var _older_ids: int = 0  ## Next person id at the day start before that: people below it have been here two days.
var _last_raised: int = NO_DAY
var _paid_year: int = 0
var _paid: int = 0
var _open: Array[int] = []  ## Flat: kind, person id, room, raised day, deadline day per request.
var extra_open: int = 0  ## Asks open elsewhere (tenant stories, #631) that share MAX_OPEN. Set by the tower each tick; not saved.


func reseed(tower_seed: int) -> void:
	_rng.reseed(tower_seed ^ SEED_SALT)


func open_count() -> int:
	return _open.size() / FIELDS


## Open request i (oldest first) as [kind, person id, room, raised day, deadline day].
func request_at(i: int) -> Array[int]:
	var b := i * FIELDS
	return [_open[b], _open[b + 1], _open[b + 2], _open[b + 3], _open[b + 4]] as Array[int]


## Days left to the deadline of request i (zero or less: past it, in the grace day).
func days_left(i: int, day: int) -> int:
	return _open[i * FIELDS + 4] - day


## A monotone count of game days (the same count Hotel.night_of gives).
static func day_of(clock: ClockScript) -> int:
	return ((clock.year() - 1) * ClockScript.QUARTERS_PER_YEAR + clock.quarter() - 1) * ClockScript.DAYS_PER_QUARTER + clock.day_of_week()


## Floors between two floor numbers: there is no floor 0, so a pair across the ground is one closer.
static func floors_apart(a: int, b: int) -> int:
	var apart := absi(a - b)
	if (a > 0) != (b > 0):
		apart -= 1
	return apart


## True when the request's ask is met now. Pure: reads the rooms, never changes them.
static func satisfied(kind: int, room: int, rooms: RefCounted, grid: RefCounted, hotel: RefCounted) -> bool:
	var run: Array = grid.run_of(room)
	if run.is_empty():
		return false
	var here: int = run[0]
	if kind == PARKING:
		return hotel.parking_free() > 0
	if kind == EXPRESS:
		for id: int in rooms.room_ids():
			if rooms.kind_of(id) == "express_shaft":
				for stop: int in rooms.stops_of(id):
					if floors_apart(here, stop) <= EXPRESS_FLOORS:
						return true
		return false
	for id: int in rooms.room_ids():
		var other_kind: String = rooms.kind_of(id)
		if kind == FOOD and FOOD_KINDS.has(other_kind) and not rooms.is_cut_off(id):
			var other: Array = grid.run_of(id)
			if not other.is_empty() and floors_apart(here, other[0]) <= FOOD_FLOORS:
				return true
		elif kind == QUIET and id != room and NoiseScript.is_source(other_kind):
			var other: Array = grid.run_of(id)
			if not other.is_empty() and floors_apart(here, other[0]) <= QUIET_FLOORS:
				return false
	return kind == QUIET


## Called every tick after the clock advanced. Cheap: it works only at a period start, and rolls only at a day start.
func tick(clock: ClockScript, stars: int, rooms: RefCounted, grid: RefCounted, hotel: RefCounted, people: RefCounted, demands: RefCounted, events: RefCounted, ledger: RefCounted, messages: RefCounted, at_tick: int) -> void:
	if clock.ticks_in_period() != 0:
		return
	var day := day_of(clock)
	if clock.day_started:
		_expire(day, rooms, grid, people, messages, at_tick)
	_settle(rooms, grid, hotel, people, ledger, messages, at_tick, clock.year())
	if clock.day_started:
		if clock.is_weekday():
			_roll(day, stars, rooms, grid, hotel, people, demands, events, messages, at_tick)
		_older_ids = _newest_ids
		_newest_ids = people.next_id()


## Meets the satisfied requests and drops those whose requester or room is gone.
func _settle(rooms: RefCounted, grid: RefCounted, hotel: RefCounted, people: RefCounted, ledger: RefCounted, messages: RefCounted, at_tick: int, year: int) -> void:
	var i := 0
	while i < open_count():
		var r := request_at(i)
		if not rooms.has_room(r[2]) or people.index_of(r[1]) < 0:
			_remove(i)  # the room was bulldozed or the tenant left: nothing to keep
		elif satisfied(r[0], r[2], rooms, grid, hotel):
			_remove(i)
			_reward(r, grid, people, ledger, messages, at_tick, year)
		else:
			i += 1


## Misses the requests past deadline plus grace.
func _expire(day: int, rooms: RefCounted, grid: RefCounted, people: RefCounted, messages: RefCounted, at_tick: int) -> void:
	var i := 0
	while i < open_count():
		var r := request_at(i)
		if day <= r[4] + GRACE_DAYS:
			i += 1
			continue
		_remove(i)
		var p: int = people.index_of(r[1])
		if p >= 0 and rooms.has_room(r[2]):
			_drop_mood(people, p)
			messages.add(at_tick, MessagesScript.TENANT_MISSED, pack(r[0], r[1]), _floor_of(grid, r[2]))


func _drop_mood(people: RefCounted, p: int) -> void:
	var mood: int = people.mood_of(p)
	if mood <= MoodScript.LOW_BELOW:
		return  # never enough to push them under the leaving line on its own
	people.set_mood(p, maxi(MoodScript.LOW_BELOW, mood - MISS_MOOD))


func _reward(r: Array[int], grid: RefCounted, people: RefCounted, ledger: RefCounted, messages: RefCounted, at_tick: int, year: int) -> void:
	var reward: Array = REWARDS[r[0]]
	var paid_now := 0
	if int(reward[0]) > 0:
		paid_now = pay_windfall(int(reward[0]), year, ledger, at_tick, r[2])
	if int(reward[1]) > 0:
		for i in people.count():
			if people.work_of(i) == r[2] or people.home_of(i) == r[2]:
				people.set_mood(i, mini(people.mood_of(i) + int(reward[1]), PeopleScript.MOOD_MAX))
	messages.add(at_tick, MessagesScript.TENANT_MET, pack(r[0], r[1]), _floor_of(grid, r[2]) * 1000000 + paid_now)


## Pays a windfall of up to want dollars under the yearly cap (shared with the tenant stories, #631). Returns what was paid.
func pay_windfall(want: int, year: int, ledger: RefCounted, at_tick: int, room: int) -> int:
	if year != _paid_year:
		_paid_year = year
		_paid = 0
	var paid_now := mini(want, maxi(YEAR_CAP - _paid, 0))
	if paid_now > 0:
		_paid += paid_now
		ledger.windfall(at_tick, paid_now, room)
	return paid_now


func _roll(day: int, stars: int, rooms: RefCounted, grid: RefCounted, hotel: RefCounted, people: RefCounted, demands: RefCounted, events: RefCounted, messages: RefCounted, at_tick: int) -> void:
	if stars < MIN_STARS or not demands.all_met() or events.open_count() > 0 or open_count() + extra_open >= MAX_OPEN or day - _last_raised < MIN_GAP_DAYS:
		return
	rolls += 1
	if _rng.next_below(ROLL_DEN) != 0:
		return
	# Person ids rise with arrival, so index order is arrival order: those with an id below _older_ids have been here two days.
	var lo := 0
	var hi: int = people.count()
	while lo < hi:  # the first index whose id is not below the threshold
		var mid := (lo + hi) / 2
		if people.id_at(mid) < _older_ids:
			lo = mid + 1
		else:
			hi = mid
	var pick_kind := _rng.next_below(2)  # always drawn after the roll hits, so the stream does not depend on who is eligible
	if lo == 0:
		return
	var p := _rng.next_below(lo)
	var room: int = MoodScript.room_of(people, p)
	if room == PeopleScript.NONE or not rooms.has_room(room):
		return
	var person: int = people.id_at(p)
	for i in open_count():
		var o := request_at(i)
		if o[1] == person or o[2] == room:
			return
	var room_kind: String = rooms.kind_of(room)
	var kind := 0
	if room_kind == "office":
		kind = EXPRESS if pick_kind == 1 and stars >= SUITE_STARS else FOOD
	elif room_kind == "hotel_suite":
		kind = PARKING if stars >= SUITE_STARS else 0
	elif NoiseScript.is_sensitive(room_kind) and room_kind != "assisted":
		kind = QUIET
	if kind == 0 or satisfied(kind, room, rooms, grid, hotel):
		return
	_last_raised = day
	_open.append_array([kind, person, room, day, day + (EXPRESS_DEADLINE_DAYS if kind == EXPRESS else DEADLINE_DAYS)] as Array[int])
	messages.add(at_tick, MessagesScript.TENANT_ASKED, pack(kind, person), _floor_of(grid, room))


static func _floor_of(grid: RefCounted, room: int) -> int:
	var run: Array = grid.run_of(room)
	return 0 if run.is_empty() else int(run[0])


func _remove(i: int) -> void:
	var b := i * FIELDS
	for _k in FIELDS:
		_open.remove_at(b)


## The message arg: the request kind in the low three bits, the person id above.
static func pack(kind: int, person: int) -> int:
	return person * 8 + kind


static func kind_of_pack(a: int) -> int:
	return a % 8


static func person_of_pack(a: int) -> int:
	return a / 8


func state_ints() -> Array[int]:
	var ints: Array[int] = [rolls, _rng.state, _newest_ids, _older_ids, _last_raised, _paid_year, _paid, open_count()]
	ints.append_array(_open)
	return ints


## The same for the state hash: empty until the first roll, so a tower that never reached 2 stars hashes as before.
func hash_ints() -> Array[int]:
	return state_ints() if rolls > 0 else ([] as Array[int])


## A tower that has never rolled.
static func rest_ints() -> Array[int]:
	return [0, 0, 0, 0, NO_DAY, 0, 0, 0] as Array[int]


static func valid_ints(ints: Variant) -> bool:
	if not ints is Array:
		return false
	var a: Array = ints
	for v: Variant in a:
		if typeof(v) != TYPE_INT:
			return false
	if a.size() < HEADER or a[0] < 0 or a[2] < 0 or a[3] < 0 or a[5] < 0 or a[6] < 0 or a[7] < 0 or a[7] > MAX_OPEN:
		return false
	if a.size() != HEADER + FIELDS * a[7]:
		return false
	for i in a[7]:
		var kind: int = a[HEADER + i * FIELDS]
		if kind < FOOD or kind > PARKING:
			return false
	return true


func load_ints(ints: Array) -> void:
	rolls = ints[0]
	_rng.state = ints[1]
	_newest_ids = ints[2]
	_older_ids = ints[3]
	_last_raised = ints[4]
	_paid_year = ints[5]
	_paid = ints[6]
	_open.clear()
	for k in range(HEADER, ints.size()):
		_open.append(ints[k])
