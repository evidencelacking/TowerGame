class_name ScenarioStart
extends RefCounted
## Builds the tower a scenario starts from (#583). File reading lives here in the view so the sim stays file-free: the
## sim only sees a finished tower, with its scenario begun at the clock's present moment. View helper; tests use it too.

const TowerSim := preload("res://scripts/sim/tower.gd")


## The starting tower for scenario id: a bare tower with the scenario's funds, or the prebuilt fixture. A scenario starts
## on Normal difficulty whatever the setting says, so its numbers mean what the table says. An unreadable fixture gives
## a bare tower (a test checks the fixture loads).
static func build(id: int, seed_value: int = 0) -> TowerSim:
	var start: String = str(ScenarioTable.field(id, "start", ScenarioTable.START_EMPTY))
	var funds: int = int(ScenarioTable.field(id, "funds", NewGameSettings.DEFAULT_FUNDS))
	var tower := TowerSim.new(seed_value, funds, Difficulty.NORMAL)
	if start == ScenarioTable.START_RESCUE:
		var data: Variant = str_to_var(FileAccess.get_file_as_string(ScenarioTable.RESCUE_FIXTURE))
		var loaded := TowerSim.new(seed_value, funds, Difficulty.NORMAL)
		if data is Dictionary and loaded.load_state(data):
			tower = loaded
	tower.scenario.begin(id, tower.clock)
	return tower
