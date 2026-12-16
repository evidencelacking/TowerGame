class_name Ledger
extends RefCounted
## The money ledger. Whole dollars, integers only. Every change to the balance is one line,
## so the balance always equals the sum of the lines.

const DEFAULT_STARTING_FUNDS := 2000000  ## Dollars; a setting, overridable per new game.

## Line kinds.
const OPENING := 1  ## The starting funds, tick 0.
const CHARGE := 2  ## A purchase: amount is negative.
const REFUND := 3  ## Any adjustment that always applies (positive money back, or negative).
const PAYOUT := 4  ## Money paid out that is never refused (a bulldozed sold condo); amount is negative.
const INCOME := 5  ## Money earned (quarterly rent); amount is positive.
const COST := 6  ## A quarterly running cost; amount is negative. Never refused (see RunningCosts).
const SALE := 7  ## A condo sold to its buyer; amount is positive. Kept apart from INCOME (rent) for the finance window.
const HOTEL := 8  ## A hotel room's nightly price, paid once at check-out; amount is positive; ref is the room id.

const SHOP := 9  ## A shop's daily takings (fast food, #150); negative when the day loses money. Own kind for the finance window.
const WINDFALL := 10  ## Found money that is never refused (the buried treasure, #220); amount is positive; ref is the floor.
const CONTRACT := 11  ## A data centre's quarterly contract (#607); amount is positive; ref is the room id. Own kind for the finance window.
const SAVING := 13  ## A solar roof's quarterly saving on the running costs (#609); amount is positive; ref is the room id. Own kind for the finance window.
const CHARGING := 12  ## An EV charging bay's daily takings (#608); amount is positive; ref is the first bay. Own kind for the finance window.

## Results returned by charge().
const OK := 0
const SHORT_OF_FUNDS := 1
const BAD_AMOUNT := 2  ## A charge must be zero or more.

var balance: int = 0
## One entry per line: [tick, amount, kind, ref]. ref is a room id or other int reference.
var lines: Array = []
## Percent of rent and hotel takings that reach the balance (difficulty, #380). Not saved: Tower sets it.
var income_pct: int = 100

## Percent of a per-day income that is booked (#586): the 20-day year has 5 days a quarter, not 3, so daily helipad,
## hospital and theatre takings are cut to 3/5. Shop and food takings use Commerce.DAILY_TAKINGS_PERCENT (67) and hotel
## nights Hotel.NIGHT_PERCENT (60) instead; rent, running costs and one-off events are not scaled. Unverified.
const DAILY_INCOME_PERCENT := 60


## A per-day income as it is booked: DAILY_INCOME_PERCENT of it (#586).
static func daily(amount: int) -> int:
	return amount * DAILY_INCOME_PERCENT / 100


func _init(starting_funds: int = DEFAULT_STARTING_FUNDS) -> void:
	_add(0, starting_funds, OPENING, 0)


## Spends cost dollars. Refused (nothing recorded) when cost exceeds the balance; an exact
## balance succeeds. Returns OK or a refusal reason.
func charge(at_tick: int, cost: int, ref: int) -> int:
	if cost < 0:
		return BAD_AMOUNT
	if cost > balance:
		return SHORT_OF_FUNDS
	_add(at_tick, -cost, CHARGE, ref)
	return OK


## Applies amount dollars. Never refused: a refund is positive, but a negative amount (a
## clawback) is also accepted, so the balance may go negative.
func refund(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount, REFUND, ref)


## Pays out amount dollars (zero or more). Never refused: the balance may go negative.
func payout(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, -amount, PAYOUT, ref)


## Earns amount dollars (zero or more), such as a condo sale.
func income(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount * income_pct / 100, INCOME, ref)


## Earns amount dollars (zero or more) from a condo sale; ref is the room id.
func sale(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount, SALE, ref)


## Credits a shop's daily result: positive income or a negative loss; ref is the room id.
func shop_sales(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount, SHOP, ref)
## Earns a hotel room's nightly price (zero or more) at check-out; ref is the room id.
func hotel(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount * income_pct / 100, HOTEL, ref)


## Books a data centre's contract pay (#607): scaled by the difficulty income percent like rent; ref is the room id.
func contract(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount * income_pct / 100, CONTRACT, ref)


## Books a solar roof's saving (#609): a cut in the running costs, so it is not scaled by the income percent; ref is the room id.
func saving(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount, SAVING, ref)


## Books EV charging takings (#608); ref is the first bay.
func charging(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount * income_pct / 100, CHARGING, ref)


## Books found money (the buried treasure): positive, never refused; ref is the floor it was found on.
func windfall(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, amount, WINDFALL, ref)


## Pays a running cost of amount dollars (zero or more). Never refused: the balance may go negative.
func running_cost(at_tick: int, amount: int, ref: int) -> void:
	_add(at_tick, -amount, COST, ref)


func line_sum() -> int:
	var total := 0
	for line: Array in lines:
		total += line[1]
	return total


func _add(at_tick: int, amount: int, kind: int, ref: int) -> void:
	lines.append([at_tick, amount, kind, ref])
	balance += amount


## Flat ints for hashing and saving: line count, then each line.
func state_ints() -> Array[int]:
	var ints: Array[int] = [lines.size()]
	for line: Array in lines:
		ints.append_array([line[0], line[1], line[2], line[3]])
	return ints


## Validates ints from state_ints(); the first line must be the opening line.
static func valid_ints(ints: Array) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	if ints.size() < 5 or ints[0] < 1 or ints.size() != 1 + 4 * ints[0]:
		return false
	return ints[3] == OPENING


func load_ints(ints: Array) -> void:
	lines = []
	balance = 0
	for i in range(ints[0]):
		var base := 1 + 4 * i
		_add(ints[base], ints[base + 1], ints[base + 2], ints[base + 3])
