class_name ParkingEv
extends RefCounted
## EV charging bays (#608, our own design, every number a tunable). A bay is a parking space (parking.gd): it must
## touch the ramp or a working space to be placed, counts toward parking demand, and stops working when its chain is
## cut. Stateless and integer only: nothing is saved, and it draws no random numbers.
##
## Each new day, every working bay can charge one car. The cars are the tower's residents (people whose home is a
## condo or an apartment) plus the guests in a suite (a suite stay holds a space), so the cars charging are
## min(working bays, residents + suite stays). Each pays FEE dollars, booked as one CHARGING ledger line against the
## first working bay. The fee is a flat $10 a car a day and is not scaled to the 5 day quarter (the issue fixes it).
## The bays' condo price lift (+2% per 10 bays, at most +4%) is in synergy.gd.

const RoomsScript := preload("res://scripts/sim/rooms.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const HotelScript := preload("res://scripts/sim/hotel.gd")
const LedgerScript := preload("res://scripts/sim/ledger.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const FEE := 10  ## Dollars per car per day.


## Residents with a car: people homed in a sold condo or a rented apartment.
static func residents(rooms: RoomsScript, people: PeopleScript) -> int:
	var total := 0
	var homes := people.home_counts()
	for id: int in homes:
		if rooms.has_room(id):
			var kind := rooms.kind_of(id)
			if CatalogueScript.is_condo(kind) or kind == "apartment":
				total += int(homes[id])
	return total


## Suite stays now (checked in or arriving): each guest party brings one car.
static func suite_guests(hotel: HotelScript) -> int:
	var n := 0
	for id in hotel.suites():
		if hotel.state_of(id) != HotelScript.VACANT:
			n += 1
	return n


## Cars charged today for `bays` working bays and `cars` wanting a charge. Pure.
static func cars_charged(bays: int, cars: int) -> int:
	return mini(bays, cars)


## Credits one day's charging. Returns the dollars credited (0 with no working bay).
static func collect(rooms: RoomsScript, grid: GridScript, people: PeopleScript, hotel: HotelScript, ledger: LedgerScript, at_tick: int) -> int:
	var first := 0
	var bays := 0
	var working := Parking.working_ids(rooms, grid)
	for id in rooms.room_ids():
		if rooms.kind_of(id) == Parking.EV_KIND and working.has(id) and not rooms.is_charred(id):
			bays += 1
			if first == 0:
				first = id
	if bays == 0:
		return 0
	var amount := cars_charged(bays, residents(rooms, people) + suite_guests(hotel)) * FEE
	if amount > 0:
		ledger.charging(at_tick, amount, first)
	return amount
