class_name ScenarioStart
extends RefCounted
## Builds the tower a scenario starts from (#583). File reading lives here in the view so the sim stays file-free: the
## sim only sees a finished tower, with its scenario begun at the clock's present moment. View helper; tests use it too.

const TowerSim := preload("res://scripts/sim/tower.gd")
const LotScript := preload("res://scripts/sim/lot.gd")


## The starting tower for scenario id: a bare tower with the scenario's funds, or the prebuilt fixture. It plays on the
## difficulty the player chose (#690): the funds and the deadline scale with it, and the fixture's own debt does not (a
## loaded tower keeps its saved balance; only the difficulty knobs are re-applied). An unreadable fixture gives a bare
## tower (a test checks the fixture loads).
static func build(id: int, seed_value: int = 0, preset: int = Difficulty.NORMAL, custom_values: Array[int] = []) -> TowerSim:
	var start: String = str(ScenarioTable.field(id, "start", ScenarioTable.START_EMPTY))
	var funds: int = int(ScenarioTable.field(id, "funds", NewGameSettings.DEFAULT_FUNDS))
	var tower := TowerSim.new(seed_value, funds, preset, LotScript.CLASSIC, custom_values, false, id)  # the scenario is known up front: Hard reads its own money row (#690)
	if start == ScenarioTable.START_RESCUE:
		var data: Variant = str_to_var(FileAccess.get_file_as_string(ScenarioTable.RESCUE_FIXTURE))
		var loaded := TowerSim.new(seed_value, funds, preset, LotScript.CLASSIC, custom_values, false, id)
		if data is Dictionary and loaded.load_state(data):
			loaded.scenario.begin(id, loaded.clock)  # load_state took the fixture's "no scenario": set it before the difficulty so Hard reads its own money row (#690)
			loaded.set_difficulty(preset, custom_values)  # load_state took the fixture's Normal; the debt stays as saved
			loaded.scenario.counts = loaded.counts_for_scenarios()
			tower = loaded
	tower.scenario.begin(id, tower.clock)
	return tower
