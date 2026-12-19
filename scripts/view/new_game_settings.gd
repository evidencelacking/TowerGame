class_name NewGameSettings
extends RefCounted
## New-game options (#248): the starting funds, and (#639) the difficulty, Custom's values and the sandbox switch. Chosen on the New Game screen, saved in user://settings.cfg
## (section "game") and read once when a new tower is built, which hands the number to Tower.new(). The sim
## never reads this file. The default is the sim's own starting funds; the other presets are our own.

static var SETTINGS_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "game"
const KEY_FUNDS := "starting_funds"
const KEY_DIFFICULTY := "difficulty"
const KEY_CUSTOM := "custom"  ## Custom's 13 values (#639, Difficulty.valid_custom).
const LotScript := preload("res://scripts/sim/lot.gd")
const KEY_SANDBOX := "sandbox"
const KEY_LOT := "lot"  ## The lot preset (#622, Lot): Classic, Wide, Tall or Grand.
const DEFAULT_FUNDS: int = 2000000  ## Ledger.DEFAULT_STARTING_FUNDS (a test checks they match).

## [label, dollars]. Only the first is the sim's own default; the others are labelled as ours.
const PRESETS: Array = [
	["Default", 2000000],
	["Generous (our own option)", 5000000],
	["Sandbox (our own option)", 100000000],
]

static var funds_setting: int = DEFAULT_FUNDS
## The funds the tower now running was built with; the start menu rebuilds when the setting moved.
static var applied: int = DEFAULT_FUNDS
## The difficulty preset (#380, Difficulty) the next new game is built with, and the one the tower now running was.
static var difficulty_setting: int = Difficulty.DEFAULT
static var applied_difficulty: int = Difficulty.DEFAULT
## The scenario (#583, ScenarioTable id) the next scene start builds, set by the start menu and spent by main; and the one
## the tower now running was built with. Never saved to settings: a scenario is picked each time.
## Custom's values and the sandbox switch (#639) for the next new game, and the ones the tower now running was built with.
static var custom_setting: Array[int] = Difficulty.custom_default()
static var sandbox_setting: bool = false
static var lot_setting: int = LotScript.CLASSIC  ## The lot (#622) the next new game is built on, and the one the tower now running was.
static var applied_lot: int = LotScript.CLASSIC
static var applied_custom: Array[int] = []
static var applied_sandbox: bool = false
static var pending_scenario: int = 0
static var applied_scenario: int = 0
static var _loaded: bool = false
## False in tests and captures, so nothing they set reaches the player's user://settings.cfg.
static var persist: bool = true


static func _ensure() -> void:
	if not _loaded:
		_loaded = true
		var config := ConfigFile.new()
		if config.load(SETTINGS_PATH) == OK:
			read(config)


static func funds() -> int:
	_ensure()
	return funds_setting


static func difficulty() -> int:
	_ensure()
	return difficulty_setting


static func set_difficulty(preset: int) -> void:
	_ensure()
	difficulty_setting = preset if Difficulty.is_valid(preset) else Difficulty.DEFAULT
	save()


static func custom() -> Array[int]:
	_ensure()
	return custom_setting


static func lot() -> int:
	_ensure()
	return lot_setting


## An unknown preset is Classic.
static func set_lot(preset: int) -> void:
	_ensure()
	lot_setting = preset if LotScript.is_valid(preset) else LotScript.CLASSIC
	save()


static func sandbox() -> bool:
	_ensure()
	return sandbox_setting


## One Custom value, clamped to its range (a toggle to 0 or 1). An unknown knob changes nothing.
static func set_custom_value(knob: String, value: int) -> void:
	_ensure()
	var at := Difficulty.custom_index(knob)
	if at == -1:
		return
	custom_setting[at] = clampi(value, Difficulty.MIN_PERCENT, Difficulty.MAX_PERCENT) if at < Difficulty.PERCENT_KNOBS.size() else clampi(value, 0, 1)
	save()


static func set_sandbox(on: bool) -> void:
	_ensure()
	sandbox_setting = on
	save()


## The values the next Tower is built with: Custom's array only while the preset is Custom, else none.
static func custom_for_build() -> Array[int]:
	return custom() if difficulty() == Difficulty.CUSTOM else ([] as Array[int])


## The plain-language line for the choices now set (the New Game screen shows it).
static func summary() -> String:
	return Difficulty.summary(difficulty(), custom(), sandbox(), funds())


static func preset_index() -> int:
	for i in PRESETS.size():
		if (PRESETS[i] as Array)[1] == funds():
			return i
	return 0


static func set_preset(index: int) -> void:
	_ensure()
	funds_setting = (PRESETS[clampi(index, 0, PRESETS.size() - 1)] as Array)[1] as int
	save()


## Only a preset value is accepted; anything else (wrong type, edited file) is the default.
static func read(config: ConfigFile) -> void:
	_loaded = true
	funds_setting = DEFAULT_FUNDS
	difficulty_setting = Difficulty.DEFAULT
	custom_setting = Difficulty.custom_default()
	lot_setting = LotScript.CLASSIC
	var stored_lot: Variant = config.get_value(SECTION, KEY_LOT, LotScript.CLASSIC)
	if LotScript.is_valid(stored_lot):
		lot_setting = stored_lot as int
	var stored_sandbox: Variant = config.get_value(SECTION, KEY_SANDBOX, false)
	sandbox_setting = stored_sandbox is bool and stored_sandbox
	var stored: Variant = config.get_value(SECTION, KEY_CUSTOM, [])
	if stored is Array and stored.size() == 13:
		stored.insert(9, 100)  # a pre-#690 file: the scenario deadline percent joins after pace, at 100
	if stored is Array:
		custom_setting = Difficulty.clamp_custom(stored)
	var chosen: Variant = config.get_value(SECTION, KEY_DIFFICULTY, Difficulty.DEFAULT)
	if Difficulty.is_valid(chosen):
		difficulty_setting = chosen as int
	var value: Variant = config.get_value(SECTION, KEY_FUNDS, "")
	if value is int:
		for preset: Array in PRESETS:
			if preset[1] == value:
				funds_setting = value as int


static func write(config: ConfigFile) -> void:
	config.set_value(SECTION, KEY_FUNDS, funds_setting)
	config.set_value(SECTION, KEY_DIFFICULTY, difficulty_setting)
	config.set_value(SECTION, KEY_CUSTOM, custom_setting)
	config.set_value(SECTION, KEY_SANDBOX, sandbox_setting)
	config.set_value(SECTION, KEY_LOT, lot_setting)


static func save() -> void:
	if not persist:
		return
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	write(config)
	config.save(SETTINGS_PATH)
