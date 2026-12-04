extends SceneTree
## Documentation capture for #559: the elevator panel with its shaft picture, in both graphics styles, once
## with nothing queued and once with changes queued for the next tick. Needs a window (headless has no renderer).
## Run: <godot exe> --path . --script res://tools/capture_elevator_strip.gd -- out=docs/shots/elevator_strip
## Writes PREFIX_classic.png, PREFIX_classic_pending.png, PREFIX_detailed.png and PREFIX_detailed_pending.png.
## cost=1 prints the milliseconds the strip's model takes to build per frame, in each style, instead of capturing.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Command := TowerSim.Command
const ElevatorWindowScript := preload("res://scripts/view/elevator_window.gd")
const ElevatorStrip := preload("res://scripts/view/elevator_strip.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const TestSkyLobby := preload("res://tests/test_sky_lobby.gd")
const TestCars := preload("res://tests/test_cars.gd")

const SETTLE_FRAMES := 8
const COST_FRAMES := 300
const SIM_TICKS := 3
const PLAN: Array = [[false, false], [false, true], [true, false], [true, true]]  ## [detailed, pending] per picture.

var _out: String = "docs/shots/elevator_strip"
var _cost: bool = false
var _frames: int = 0
var _stage: int = 0
var _tower: TowerSim = null
var _window: ElevatorWindow = null
var _id: int = 0
var _spent_usec: int = 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
		elif arg == "cost=1":
			_cost = true
	root.size = Vector2i(560, 760)
	_tower = TestSkyLobby._tall(24)
	_tower.stars = 5
	TestSkyLobby._lobby(_tower, 15, 100, 109)
	_id = TestSkyLobby._shaft(_tower, 1, 24, 100)
	TestCars._add(_tower, _id, 1)
	TestCars._add(_tower, _id, 15)
	TestCars._add(_tower, _id, 9)
	_tower.rooms.set_shaft_stop(_id, 6, false)
	_tower.rooms.set_shaft_stop(_id, 11, false)
	for _n in 40:
		_tower.people.add_person(-1, -1, _tower.rng)
	for pid in 14:
		_tower.rooms.join_queue(pid, _id, 1, 15 + pid % 3)
	for pid in range(14, 30):
		_tower.rooms.join_queue(pid, _id, 15, 22)
	for pid in range(30, 40):
		_tower.rooms.join_queue(pid, _id, 24, 3)
	for _n in SIM_TICKS:  # a few ticks: the cars have left home with riders, some people still wait
		_tower.step()
	print("riders ", _tower.rooms.riders_of(0).size(), ",", _tower.rooms.riders_of(1).size(), ",", _tower.rooms.riders_of(2).size(), " waiting ", _tower.rooms.queued_ids().size())
	_window = ElevatorWindowScript.new()
	root.add_child(_window)
	_window.bind(_tower, null)
	_window.show_shaft(_id)


func _queue_changes() -> void:
	_tower._queue.clear()  # the sim is never stepped here, so what is queued stays queued
	for command: Command in [
		Command.make(_tower.tick + 1, Command.SET_SHAFT_STOP, [_id, 6, 1] as Array[int]),
		Command.make(_tower.tick + 1, Command.SET_SHAFT_STOP, [_id, 19, 0] as Array[int]),
		Command.make(_tower.tick + 1, Command.SET_SHAFT_STOP, [_id, 22, 0] as Array[int]),
		Command.make(_tower.tick + 1, Command.ADD_CAR, [_id, 12] as Array[int]),
		Command.make(_tower.tick + 1, Command.SET_CAR_HOME, [_id, 1, 20] as Array[int]),
	]:
		_tower.enqueue(command)


func _process(_delta: float) -> bool:
	_frames += 1
	if _cost:
		return _measure()
	if _frames < SETTLE_FRAMES:
		return false
	if _stage > 0:
		_save(PLAN[_stage - 1])
	if _stage >= PLAN.size():
		return true
	var step: Array = PLAN[_stage]
	ViewSettings.detailed_graphics = step[0]
	_tower._queue.clear()
	if step[1]:
		_queue_changes()
	_stage += 1
	_frames = 0
	return false


func _save(step: Array) -> void:
	var img := root.get_texture().get_image()
	var path := "%s_%s%s.png" % [_out, "detailed" if step[0] else "classic", "_pending" if step[1] else ""]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	print("saved ", path, " code ", err)
	if err != OK:
		quit(1)


## Milliseconds the strip's model takes to build, averaged over frames, in each style.
func _measure() -> bool:
	if _frames == 1:
		_queue_changes()
		_spent_usec = 0
	var started := Time.get_ticks_usec()
	_window.strip.show_model(ElevatorStrip.model(_tower, _id))
	_spent_usec += Time.get_ticks_usec() - started
	if _frames < COST_FRAMES:
		return false
	print("model build + redraw request (once per tick, not per frame): %.3f ms per frame (style %s)" % [float(_spent_usec) / 1000.0 / COST_FRAMES, "detailed" if ViewSettings.detailed_graphics else "classic"])
	if not ViewSettings.detailed_graphics:
		ViewSettings.detailed_graphics = true
		_frames = 0
		return false
	return true
