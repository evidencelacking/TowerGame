class_name ChildCare
extends RefCounted
## Children without a place (#370, owner 2026-12-17: they lower mood and bring more petty crime). One child pool
## serves the school and the daycare, and a school serves the whole building (no radius). Stateless and integer only:
## the places are counted from the working rooms, the children left over are the newest ones (the end of Life's child
## list), and nothing here is saved. Every number is our own tunable.
##
## Mood: a person whose room is the home of an unplaced child feels MOOD_PENALTY (Mood.REASON_CHILDCARE).
## Crime: each day, with unplaced children, a petty-crime incident happens with CRIME_PER_CHILD percent a child
## (at most CRIME_MAX), halved while a working security office stands (the casino incident's rule, commerce.gd).
## An incident costs CRIME_COST and logs a message. Without unplaced children nothing is drawn or changed.

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const MessagesScript := preload("res://scripts/sim/messages.gd")
const SecurityScript := preload("res://scripts/sim/security.gd")
const CommerceScript := preload("res://scripts/sim/commerce.gd")

const SCHOOL := "school"
const DAYCARE := "daycare"
const MOOD_PENALTY := 3  ## "Small" (owner): a person living with an unplaced child.
const CRIME_PER_CHILD := 2  ## Percent a day, per unplaced child.
const CRIME_MAX := 30
const CRIME_COST := 1500  ## Dollars an incident costs.


## Places the working schools and daycares give: their seats (placed, not burned out, not cut off). The whole tower
## counts: there is no reach.
static func places(rooms: RoomsScript) -> int:
	var n := 0
	for id in rooms.room_ids():
		var kind := rooms.kind_of(id)
		if (kind == SCHOOL or kind == DAYCARE) and not rooms.is_charred(id) and not rooms.is_cut_off(id):
			n += int(CommerceScript.PROFILES[kind]["seats"])
	return n


## Ids of the children with no place: the newest ones past `places`, in list order.
static func unplaced_ids(kids: Array[int], place_count: int) -> Array[int]:
	var found: Array[int] = []
	for k in range(place_count, kids.size()):
		found.append(kids[k])
	return found


## Room id -> true for the homes of the unplaced children.
static func unplaced_homes(kids: Array[int], place_count: int, people: PeopleScript) -> Dictionary:
	var homes := {}
	for id in unplaced_ids(kids, place_count):
		var i := people.index_of(id)
		if i != -1 and people.home_of(i) != PeopleScript.NONE:
			homes[people.home_of(i)] = true
	return homes


## Percent chance a day of a petty-crime incident for this many unplaced children.
static func crime_percent(unplaced: int, guarded: bool) -> int:
	var percent := mini(unplaced * CRIME_PER_CHILD, CRIME_MAX)
	return percent / 2 if guarded else percent


## One day's roll. Returns true when an incident happened (and was paid and logged). Draws nothing without unplaced children.
static func daily_crime(rooms: RoomsScript, kids: Array[int], people: PeopleScript, ledger: LedgerScript, messages: MessagesScript, at_tick: int, rng: Object) -> bool:
	var unplaced := unplaced_ids(kids, places(rooms))
	if unplaced.is_empty() or rng == null:
		return false
	if rng.next_below(100) >= crime_percent(unplaced.size(), SecurityScript.staff_count(rooms) > 0):
		return false
	var home := PeopleScript.NONE
	var i := people.index_of(unplaced[0])
	if i != -1:
		home = people.home_of(i)
	ledger.payout(at_tick, CRIME_COST, maxi(home, 0))
	messages.add(at_tick, MessagesScript.PETTY_CRIME, maxi(home, 0))
	return true
