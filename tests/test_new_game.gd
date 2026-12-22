extends RefCounted
## The New Game setup (#639): the construction cost knob, Custom's knobs and toggles, the sandbox mark, labels, saving,
## the v73 migration and the screen's summary text. Normal (and Custom at its defaults) must play exactly as before.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Migration := preload("res://scripts/sim/save_migration.gd")
const Catalogue := preload("res://scripts/sim/room_catalogue.gd")
const StarRules := preload("res://scripts/sim/star_rules.gd")
const Mood := preload("res://scripts/sim/mood.gd")
const Evaluation := preload("res://scripts/sim/evaluation.gd")


static func _custom(changes: Dictionary) -> Array[int]:
	var values := Difficulty.custom_default()
	for knob: String in changes:
		values[Difficulty.custom_index(knob)] = int(changes[knob])
	return values


static func _tower(preset: int, values: Array[int] = [], sandbox: bool = false) -> TowerSim:
	var t := TowerSim.new(5, 2000000, preset, 0, values, sandbox)
	t.floors.build_lobby(t.ledger, 0, 1, 0, 39, 2)
	t.floors.fill_span(3, 0, 39)
	return t


static func _office_cost(t: TowerSim) -> int:
	return int(t.rooms.check_place(t.grid, t.floors, "office", 3, 4)["cost"])


static func run(check: Callable) -> void:
	var was_persist := NewGameSettings.persist
	NewGameSettings.persist = false  # nothing here reaches the player's settings file
	NewGameSettings.read(ConfigFile.new())

	# Normal, and Custom left at its defaults, change nothing.
	var normal := _tower(Difficulty.NORMAL)
	var plain := _tower(Difficulty.CUSTOM, Difficulty.custom_default())
	check.call(Difficulty.valid_custom(Difficulty.custom_default()) and Difficulty.custom_default().size() == Difficulty.CUSTOM_SIZE, "new game: Custom's defaults are 100 percent and every toggle on")
	check.call(_office_cost(normal) > 0, "new game: an office has a price on Normal")
	for knob: String in Difficulty.PERCENT_KNOBS:
		check.call(Difficulty.value(Difficulty.NORMAL, [], knob) == 100 and plain.difficulty == Difficulty.CUSTOM and Difficulty.value(Difficulty.CUSTOM, plain.custom, knob) == 100, "new game: %s reads 100 on Normal and on default Custom" % knob)
	check.call(_office_cost(plain) == _office_cost(normal) and plain.ledger.balance == normal.ledger.balance, "new game: default Custom prices and funds match Normal")

	# Construction cost: Easy 80, Normal 100, Hard 120, Custom its own.
	var easy := _tower(Difficulty.EASY)
	var hard := _tower(Difficulty.HARD)
	var base := _office_cost(normal)
	check.call(_office_cost(easy) == base * 80 / 100 and _office_cost(hard) == base * 120 / 100 and base > 0, "new game: build cost is 80, 100 and 120 percent")
	check.call(_office_cost(_tower(Difficulty.CUSTOM, _custom({Difficulty.BUILD: 50}))) == base / 2 and _office_cost(_tower(Difficulty.CUSTOM, _custom({Difficulty.BUILD: 200}))) == base * 2, "new game: Custom construction cost is 50 to 200 percent")
	var before_floors := normal.floors.check_span(4, 0, 9)["cost"] as int
	check.call(easy.floors.check_span(4, 0, 9)["cost"] == before_floors * 80 / 100 and hard.floors.check_span(4, 0, 9)["cost"] == before_floors * 120 / 100, "new game: floor spans scale too")
	var paid := easy.ledger.balance
	var easy_price := _office_cost(easy)
	easy.rooms.place_room(easy.grid, easy.floors, easy.ledger, 1, Catalogue.IDS.find("office"), 3, 4)
	check.call(paid - easy.ledger.balance == easy_price and paid - easy.ledger.balance == base * 80 / 100, "new game: the ledger charges the scaled price")
	check.call(easy.rooms.build_pct == 80 and easy.floors.build_pct == 80 and normal.rooms.build_pct == 100, "new game: the build percent is handed to rooms and floors")

	# Funds: a percent of the chosen funds.
	check.call(TowerSim.new(5, 2000000, Difficulty.CUSTOM, 0, _custom({Difficulty.FUNDS: 50})).ledger.balance == 1000000 and TowerSim.new(5, 2000000, Difficulty.CUSTOM, 0, _custom({Difficulty.FUNDS: 200})).ledger.balance == 4000000, "new game: Custom funds are 50 to 200 percent of the choice")

	# Event knobs, income, mood: Custom reads its own numbers.
	var wild := _tower(Difficulty.CUSTOM, _custom({Difficulty.INCOME: 150, Difficulty.CHANCE: 200, Difficulty.COST: 50, Difficulty.MOOD: 50}))
	check.call(wild.ledger.income_pct == 150 and wild.fire.chance_pct == 200 and wild.threat.chance_pct == 200 and wild.stall.chance_pct == 200, "new game: Custom income and event chance")
	check.call(wild.fire.cost_pct == 50 and wild.pipe.cost_pct == 50 and wild.mood.step_pct == 50, "new game: Custom event cost and mood speed")

	# Tenant patience: leave days and office red days, rounded, at least 1.
	check.call(normal.mood.leave_days == Mood.LEAVE_DAYS and normal.evaluation.red_limit == Evaluation.OFFICE_RED_DAYS and normal.evaluation.leave_days == 5, "new game: Normal keeps 5 leave days and 2 red days")
	var impatient := _tower(Difficulty.CUSTOM, _custom({Difficulty.PATIENCE: 50}))
	var patient := _tower(Difficulty.CUSTOM, _custom({Difficulty.PATIENCE: 200}))
	check.call(impatient.mood.leave_days == 3 and impatient.evaluation.red_limit == 1 and patient.mood.leave_days == 10 and patient.evaluation.red_limit == 4, "new game: patience moves leave and red days the right way")
	check.call(Difficulty.days(1, 50) == 1 and Difficulty.days(5, 100) == 5 and impatient.evaluation.leave_days == 3, "new game: patience never goes under one day")

	# Elevator patience: the stress a queued minute adds.
	check.call(Difficulty.queue_stress(3, 100) == 3 and Difficulty.queue_stress(7, 100) == 7 and Difficulty.queue_stress(3, 200) < 3 and Difficulty.queue_stress(3, 50) > 3 and Difficulty.queue_stress(1, 200) == 1, "new game: elevator patience scales the queue stress")
	check.call(normal.trips.queue_pct == 100 and _tower(Difficulty.CUSTOM, _custom({Difficulty.ELEVATOR: 200})).trips.queue_pct == 200, "new game: the queue percent reaches Trips")

	# Demand pace: a gap, never a skipped demand.
	check.call(Difficulty.days(3, 100) == 3 and Difficulty.days(3, 200) == 6 and Difficulty.days(3, 50) == 2 and Difficulty.days(1, 200) == 2, "new game: the gaps scale and round")
	var slow := _tower(Difficulty.CUSTOM, _custom({Difficulty.PACE: 200}))
	check.call(slow.demands.gap_pct == 200 and slow.vip.gap_pct == 200 and normal.demands.gap_pct == 100 and normal.vip.gap_pct == 100, "new game: the pace reaches demands and VIP visits")
	check.call(_released_by_day(_tower(Difficulty.NORMAL), 3) == 3 and _released_by_day(slow, 3) == 2 and _released_by_day(_tower(Difficulty.CUSTOM, _custom({Difficulty.PACE: 200})), 7) == 4, "new game: a slower pace delays the demands but releases every one")

	# Toggles: off means off, and nothing else changes.
	var off := _tower(Difficulty.CUSTOM, _custom({Difficulty.STALLS: 0, Difficulty.PESTS: 0, Difficulty.FIRE: 0, Difficulty.BOMBS: 0}))
	check.call(normal.fire.enabled and normal.threat.enabled and normal.stall.enabled and normal.pests.enabled, "new game: every event is on by default")
	check.call(not off.fire.enabled and not off.threat.enabled and not off.stall.enabled and not off.pests.enabled, "new game: the toggles switch the four events off")
	check.call(off.fire._gate() == 0 and off.threat._gate() == 0, "new game: fire and bombs never pass the gate when off")
	var armed := _tower(Difficulty.CUSTOM, _custom({Difficulty.STALLS: 0}))
	armed.stall.arm_one_in = 1  # every roll would arm
	for _i in 600:
		armed.step()
	check.call(armed.stall._armed_until == 0 and armed.stall._phase == armed.stall.IDLE, "new game: stuck elevators never arm when off")
	# Every star stays reachable with everything off, and star 3 still needs a security office.
	var facts := {"population": 20000, "security": 1, "suites": 2, "demands_met": true, "vip_good": true, "metro": 1}
	var reach := true
	for star in [2, 3, 4, 5]:
		reach = reach and StarRules.meets(star, facts)
	var no_office := facts.duplicate()
	no_office["security"] = 0
	check.call(reach and not StarRules.meets(3, no_office) and StarRules.REQUIREMENTS[3]["security"] == 1, "new game: with every toggle off the stars are the same and star 3 needs security")
	check.call(not StarRules.REQUIREMENTS[4].has("threat") and not StarRules.REQUIREMENTS[3].has("threat") and not StarRules.REQUIREMENTS[5].has("threat"), "new game: no star counts a survived threat")

	# Sandbox: unlimited money, marked for good.
	var box := TowerSim.new(5, 2000000, Difficulty.NORMAL, 0, [], true)
	check.call(box.sandbox and box.ledger.balance == Difficulty.SANDBOX_FUNDS and box.mode_label() == "Sandbox", "new game: a sandbox tower starts with the unlimited balance and is marked")
	box.ledger.charge(0, 700000000, 0)
	box.step()
	check.call(box.ledger.balance >= Difficulty.SANDBOX_FUNDS, "new game: a sandbox balance is topped up")
	check.call(not box.counts_for_scenarios() and not _tower(Difficulty.CUSTOM, Difficulty.custom_default()).counts_for_scenarios() and normal.counts_for_scenarios() and easy.counts_for_scenarios() and hard.counts_for_scenarios(), "new game: only the three presets count for scenarios")
	check.call(normal.mode_label() == "" and plain.mode_label() == "Custom" and _tower(Difficulty.CUSTOM, Difficulty.custom_default(), true).mode_label() == "Custom sandbox", "new game: Custom and sandbox towers are labelled")
	var judged := _tower(Difficulty.CUSTOM, Difficulty.custom_default())
	judged.scenario.begin(ScenarioTable.RESCUE, judged.clock)
	judged.clock.day_started = true
	judged.stars = 5
	judged._run_systems()
	check.call(judged.scenario.status == Scenario.ACTIVE, "new game: a Custom tower's scenario is never judged")

	# Save and load, exactly.
	var saved := wild.save()
	check.call(saved["version"] == TowerSim.SAVE_VERSION and saved["custom"] == wild.custom and saved["sandbox"] == 0 and saved["difficulty"] == Difficulty.CUSTOM, "new game: the save holds the Custom values and the sandbox mark at the current version")
	var loaded := TowerSim.new()
	check.call(loaded.load_state(saved) and loaded.custom == wild.custom and loaded.difficulty == Difficulty.CUSTOM and not loaded.sandbox and loaded.state_hash() == wild.state_hash(), "new game: Custom reloads exactly and hashes the same")
	check.call(loaded.ledger.income_pct == 150 and loaded.rooms.build_pct == 100 and loaded.fire.chance_pct == 200, "new game: a loaded Custom tower applies its knobs")
	var boxed := TowerSim.new()
	check.call(boxed.load_state(box.save()) and boxed.sandbox and boxed.state_hash() == box.state_hash() and boxed.mode_label() == "Sandbox", "new game: the sandbox mark reloads and never clears")
	check.call(normal.state_hash() != plain.state_hash() and normal.state_hash() != box.state_hash(), "new game: Custom and sandbox are part of the hash, Normal's is untouched")
	var bad := wild.save()
	bad["custom"] = [1, 2, 3]
	check.call(not TowerSim.new().load_state(bad), "new game: a wrong Custom array is refused")
	var stray := normal.save()
	stray["custom"] = Difficulty.custom_default()
	check.call(not TowerSim.new().load_state(stray), "new game: Custom values on a preset tower are refused")

	# The v73 migration is idempotent and gives a preset game.
	var old := normal.save()
	old.erase("custom")
	old.erase("sandbox")
	old["version"] = 71
	var step: Dictionary = Migration.upgrade_step(72, old)
	check.call(step["version"] == 73 and step["custom"] == [] and step["sandbox"] == 0, "new game: 72 to 73 adds no Custom values and no sandbox mark")
	var again: Dictionary = Migration.upgrade_step(72, step)
	again["version"] = 73
	check.call(again == step, "new game: the 72 to 73 step is idempotent")
	var from_old := TowerSim.new()
	check.call(from_old.load_state(old) and from_old.difficulty == Difficulty.NORMAL and not from_old.sandbox and from_old.state_hash() == normal.state_hash(), "new game: a version 72 save loads as the same Normal tower")

	# The screen: its summary text matches the chosen values.
	for scenario: Array in [[Difficulty.EASY, [], false], [Difficulty.NORMAL, [], false], [Difficulty.HARD, [], false], [Difficulty.CUSTOM, _custom({Difficulty.BUILD: 150, Difficulty.FIRE: 0, Difficulty.PACE: 50}), false], [Difficulty.NORMAL, [], true]]:
		NewGameSettings.difficulty_setting = scenario[0]
		NewGameSettings.custom_setting = Difficulty.clamp_custom(scenario[1]) if scenario[0] == Difficulty.CUSTOM else Difficulty.custom_default()
		NewGameSettings.sandbox_setting = scenario[2]
		var screen := NewGameScreen.build(func() -> void: pass, func() -> void: pass)
		var label := screen.find_child("Summary", true, false) as Label
		check.call(label.text == Difficulty.summary(scenario[0], NewGameSettings.custom(), scenario[2], NewGameSettings.funds()) and label.text != "", "new game: the summary label matches preset %d" % scenario[0])
		check.call((screen.find_child("CustomBox", true, false) as Control).visible == (scenario[0] == Difficulty.CUSTOM), "new game: the Custom knobs show only for Custom (preset %d)" % scenario[0])
		screen.free()
	NewGameSettings.difficulty_setting = Difficulty.EASY
	NewGameSettings.custom_setting = Difficulty.custom_default()
	NewGameSettings.sandbox_setting = false
	NewGameSettings.funds_setting = 2000000
	check.call(NewGameSettings.summary() == "Start with $3,000,000 \u00b7 rent and hotel takings +20% \u00b7 fires, threats and stuck elevators half as often \u00b7 rescues, ransoms, repairs and the plumber cost 50% \u00b7 moods move 125% as fast \u00b7 building costs 80% \u00b7 scenario deadlines 150% \u00b7 in a scenario, you start with $2,000,000 and rent and building costs are Normal's", "new game: Easy's summary says exactly what it changes")
	check.call(Difficulty.summary(Difficulty.NORMAL, [], false, 2000000) == "Start with $2,000,000", "new game: Normal's summary changes nothing")
	# The screen drives the settings.
	var live := NewGameScreen.build(func() -> void: pass, func() -> void: pass)
	var preset := live.find_child("Preset", true, false) as OptionButton
	preset.select(Difficulty.CUSTOM)
	preset.item_selected.emit(Difficulty.CUSTOM)
	var slider := live.find_child("Knob_" + Difficulty.BUILD, true, false) as HSlider
	slider.value = 75
	slider.value_changed.emit(75.0)  # a Range only signals from inside the tree
	var fire_box := live.find_child("Knob_" + Difficulty.FIRE, true, false) as CheckBox
	fire_box.button_pressed = false
	(live.find_child("Sandbox", true, false) as CheckBox).button_pressed = true
	check.call(NewGameSettings.difficulty() == Difficulty.CUSTOM and NewGameSettings.custom()[Difficulty.custom_index(Difficulty.BUILD)] == 75 and NewGameSettings.custom()[Difficulty.custom_index(Difficulty.FIRE)] == 0 and NewGameSettings.sandbox(), "new game: the screen's controls set the settings")
	check.call((live.find_child("Summary", true, false) as Label).text == NewGameSettings.summary() and "building costs 75%" in NewGameSettings.summary() and "no fires" in NewGameSettings.summary(), "new game: the summary follows the controls")
	check.call((live.find_child("Knob_" + Difficulty.FIRE, true, false) as Control).tooltip_text != "" and (slider as Control).tooltip_text != "", "new game: every knob has a tooltip")
	live.free()
	# The settings round-trip through a config.
	var config := ConfigFile.new()
	NewGameSettings.write(config)
	NewGameSettings.custom_setting = Difficulty.custom_default()
	NewGameSettings.sandbox_setting = false
	NewGameSettings.read(config)
	check.call(NewGameSettings.custom()[Difficulty.custom_index(Difficulty.BUILD)] == 75 and NewGameSettings.sandbox() and NewGameSettings.difficulty() == Difficulty.CUSTOM, "new game: the choices survive a settings reload")
	var wrong := ConfigFile.new()
	wrong.set_value("game", "custom", [1, 2])
	wrong.set_value("game", "sandbox", "yes")
	NewGameSettings.read(wrong)
	check.call(NewGameSettings.custom() == Difficulty.custom_default() and not NewGameSettings.sandbox(), "new game: an edited settings file falls back to the defaults")
	NewGameSettings.read(ConfigFile.new())
	NewGameSettings.persist = was_persist


## How many staggered demands a tower has released after the given days, one update a day with nothing to ask for.
static func _released_by_day(t: TowerSim, days: int) -> int:
	for day in days:
		t.demands.update(t.rooms, 3, t.messages, t.tick, Rooms.PLACEABLE, {"day": day, "population": 5000}, {"office": 100})
	return t.demands.state_ints()[1]
