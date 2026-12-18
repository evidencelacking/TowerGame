class_name Records
extends RefCounted
## The Tower Desk's records (#692): the day each star was reached and the tower's highs. Saved with the tower so the
## Milestones tab keeps them across a load. Observational only: nothing in the sim reads them, so they are not in the state
## hash. Integers only, and a pure function of what the sim already did, so the same tower gives the same records.
##
## Days are game days since the tower began (HotelScript.night_of), counted from 0; the view shows them from 1.
## Best quarter is the operating result of a closed quarter: rent, sales, takings and contracts less running costs, with
## the money spent on building, bulldozing and the opening funds left out.

const ClockScript := preload("res://scripts/sim/clock.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const FinanceScript := preload("res://scripts/sim/finance.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")

const NONE := -1  ## No day recorded yet (and no best quarter yet).
const FIRST_STAR := 2  ## star_days[0] is the day star 2 was reached; star 1 is the start.
const STAR_SLOTS := 4  ## Stars 2 to 5.
const STATE_SIZE := STAR_SLOTS + 4

var star_days: Array[int] = [NONE, NONE, NONE, NONE]
var tallest_floor: int = 0
var most_people: int = 0
var best_quarter: int = 0  ## Operating result of the best closed quarter, in dollars (meaningful once best_quarter_at is set).
var best_quarter_at: int = NONE  ## That quarter's index (Finance.quarter_of), or NONE.


## Notes that a star was reached today. Never overwrites an earlier day (a star is only ever reached once).
func note_star(star: int, clock: ClockScript) -> void:
	var slot := star - FIRST_STAR
	if slot >= 0 and slot < STAR_SLOTS and star_days[slot] == NONE:
		star_days[slot] = HotelScript.night_of(clock)


## The day (from 0) a star was reached, or NONE.
func day_of_star(star: int) -> int:
	var slot := star - FIRST_STAR
	return star_days[slot] if slot >= 0 and slot < STAR_SLOTS else NONE


## Raises the highs. top_floor is the highest floor holding a room, people the permanent population.
func note_highs(top_floor: int, people: int) -> void:
	tallest_floor = maxi(tallest_floor, top_floor)
	most_people = maxi(most_people, people)


## The operating result of a quarter: every ledger kind but the opening funds and the building money.
static func operating_result(ledger: LedgerScript, quarter: int) -> int:
	var total := 0
	var sums: Dictionary = FinanceScript.totals(ledger, quarter)
	for kind: int in sums:
		if kind != LedgerScript.OPENING and kind != LedgerScript.CHARGE and kind != LedgerScript.PAYOUT and kind != LedgerScript.REFUND:
			total += int(sums[kind])
	return total


## Called on the tick a quarter starts: books the quarter that just closed against the best.
func note_quarter(ledger: LedgerScript, at_tick: int) -> void:
	var closed := FinanceScript.quarter_of(at_tick) - 1
	if closed < 0:
		return
	var result := operating_result(ledger, closed)
	if best_quarter_at == NONE or result > best_quarter:
		best_quarter = result
		best_quarter_at = closed


func state_ints() -> Array[int]:
	var ints: Array[int] = []
	ints.append_array(star_days)
	ints.append_array([tallest_floor, most_people, best_quarter, best_quarter_at] as Array[int])
	return ints


static func rest_ints() -> Array[int]:
	return [NONE, NONE, NONE, NONE, 0, 0, 0, NONE] as Array[int]


static func valid_ints(ints: Array) -> bool:
	if ints.size() != STATE_SIZE:
		return false
	for value: Variant in ints:
		if typeof(value) != TYPE_INT:
			return false
	for n in STAR_SLOTS:
		if ints[n] < NONE:
			return false
	return ints[STAR_SLOTS] >= 0 and ints[STAR_SLOTS + 1] >= 0 and ints[STAR_SLOTS + 3] >= NONE


func load_ints(ints: Array) -> void:
	for n in STAR_SLOTS:
		star_days[n] = ints[n]
	tallest_floor = ints[STAR_SLOTS]
	most_people = ints[STAR_SLOTS + 1]
	best_quarter = ints[STAR_SLOTS + 2]
	best_quarter_at = ints[STAR_SLOTS + 3]
