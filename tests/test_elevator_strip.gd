extends RefCounted
## The elevator panel's picture of the shaft (#559): the stop marks match the sim, sky lobbies and the ground
## lobby are told apart, car positions and loads match the sim, and a queued change shows what it would add
## or remove (and goes away once it applies).

const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const ElevatorStrip := preload("res://scripts/view/elevator_strip.gd")
const TestSkyLobby := preload("res://tests/test_sky_lobby.gd")
const TestCars := preload("res://tests/test_cars.gd")
const TestBoarding := preload("res://tests/test_boarding.gd")
const TestDispatch := preload("res://tests/test_dispatch.gd")
const CarsScript := preload("res://scripts/sim/cars.gd")


static func _row(m: Dictionary, floor_number: int) -> Dictionary:
	for row: Dictionary in m["rows"]:
		if row["floor"] == floor_number:
			return row
	return {}


static func run(check: Callable) -> void:
	var t := TestSkyLobby._tall(20)
	t.stars = 5
	TestSkyLobby._lobby(t, 15, 100, 109)
	var id := TestSkyLobby._shaft(t, 1, 20, 100)
	TestCars._add(t, id, 1)
	TestCars._add(t, id, 15)
	t.rooms.set_shaft_stop(id, 7, false)

	# Stop marks match the sim, floor by floor, top floor first.
	var m := ElevatorStrip.model(t, id)
	check.call(m["rows"].size() == 20 and m["rows"][0]["floor"] == 20 and m["rows"][19]["floor"] == 1, "the strip lists every floor of the shaft, top first")
	var all_match := true
	for row: Dictionary in m["rows"]:
		all_match = all_match and row["stop"] == t.rooms.is_stop(id, row["floor"]) and (row["kind"] != ElevatorStrip.OFF) == row["stop"]
	check.call(all_match, "every stop mark matches the sim's is_stop")
	check.call(_row(m, 7)["kind"] == ElevatorStrip.OFF and _row(m, 8)["kind"] == ElevatorStrip.STOP, "a switched-off floor is marked off, an ordinary one a stop")
	check.call(_row(m, 1)["kind"] == ElevatorStrip.LOBBY and _row(m, 15)["kind"] == ElevatorStrip.SKY, "the ground lobby and the sky lobby are marked")
	check.call(_row(m, 15)["label"] == "15" and ElevatorStrip.model(t, 9999).is_empty(), "rows carry floor labels and an unknown shaft is empty")

	# Cars: lane, floor, home and load come from the sim.
	check.call(m["cars"].size() == 2 and m["cars"][0]["home"] == 1 and m["cars"][1]["home"] == 15 and m["lanes"] == 2, "each car has a lane and its home")
	var b := TestBoarding._setup([1] as Array[int], 3)
	var bid := TestDispatch._id(b)
	TestBoarding._queue(b, 0, 3, 1, 10)
	TestBoarding._until_boarded(b)
	var riding := ElevatorStrip.model(b, bid)
	check.call(riding["cars"][0]["riders"] == b.rooms.riders_of(0).size() and riding["cars"][0]["riders"] > 0, "a car's load matches its riders")
	check.call(riding["cars"][0]["floor"] == b.rooms.cars_of(bid)[0][CarsScript.FLOOR] and riding["capacity"] == b.rooms.car_capacity(bid), "a car's floor and capacity match the sim")

	# Nothing queued: no change marks.
	var none := true
	for row: Dictionary in m["rows"]:
		none = none and row["change"] == 0
	check.call(none and m["new_cars"].is_empty() and not m["cars"][0]["dropping"] and not m["cars"][1]["dropping"], "with nothing queued the strip shows no change")

	# Queued changes show what they would do, without changing the sim.
	t.enqueue(Command.make(t.tick + 1, Command.SET_SHAFT_STOP, [id, 7, 1] as Array[int]))
	t.enqueue(Command.make(t.tick + 1, Command.SET_SHAFT_STOP, [id, 9, 0] as Array[int]))
	t.enqueue(Command.make(t.tick + 1, Command.SET_SHAFT_STOP, [id, 8, 1] as Array[int]))  # already a stop: no change
	t.enqueue(Command.make(t.tick + 1, Command.ADD_CAR, [id, 4] as Array[int]))
	t.enqueue(Command.make(t.tick + 1, Command.SET_CAR_HOME, [id, 0, 6] as Array[int]))
	t.enqueue(Command.make(t.tick + 1, Command.SET_SHAFT_STOP, [id + 1, 5, 0] as Array[int]))  # another shaft
	var q := ElevatorStrip.model(t, id)
	check.call(_row(q, 7)["change"] == 1 and _row(q, 9)["change"] == -1 and _row(q, 8)["change"] == 0 and _row(q, 5)["change"] == 0, "a queued stop shows as an add, a queued removal as a remove, a no-op as nothing")
	check.call(q["new_cars"].size() == 1 and q["new_cars"][0] == 4 and q["lanes"] == 3, "a queued car shows in a new lane at its home")
	check.call(q["cars"][0]["new_home"] == 6 and q["cars"][1]["new_home"] == 0, "a queued home move shows its new floor")
	check.call(not t.rooms.is_stop(id, 7) and t.rooms.is_stop(id, 9) and t.rooms.car_count(id) == 2, "drawing the queue leaves the sim alone")
	t.step()
	var after := ElevatorStrip.model(t, id)
	check.call(_row(after, 7)["kind"] == ElevatorStrip.STOP and _row(after, 9)["kind"] == ElevatorStrip.OFF and after["cars"].size() == 3 and after["new_cars"].is_empty(), "once the tick applies them the marks are real and the pending ones are gone")

	# A queued removal marks the newest car, and a removal cancels a queued add first.
	t.enqueue(Command.make(t.tick + 1, Command.REMOVE_CAR, [id] as Array[int]))
	var drop := ElevatorStrip.model(t, id)
	check.call(drop["cars"][2]["dropping"] and not drop["cars"][1]["dropping"], "a queued car removal marks the newest car")
	t.enqueue(Command.make(t.tick + 1, Command.ADD_CAR, [id, 2] as Array[int]))
	t.enqueue(Command.make(t.tick + 1, Command.REMOVE_CAR, [id] as Array[int]))
	var cancel := ElevatorStrip.pending(t, id)
	check.call(cancel["new_cars"].is_empty() and cancel["drop_cars"] == 1, "a queued removal cancels a queued add before an existing car")
	check.call(ElevatorStrip.row_height(30) >= ElevatorStrip.MIN_ROW and ElevatorStrip.row_height(2) == ElevatorStrip.MAX_ROW, "row heights stay within bounds")
