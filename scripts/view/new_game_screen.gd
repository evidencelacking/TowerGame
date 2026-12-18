class_name NewGameScreen
extends RefCounted
## The New Game setup screen (#639): opened by the start menu's New game, before the tower is built. A preset (Easy,
## Normal, Hard or Custom) with a plain-language line saying exactly what it changes, the starting funds, Custom's
## knobs (50 to 200 percent and four toggles, each with a tooltip) and a separate Sandbox switch. Every choice goes
## straight to NewGameSettings, which main.gd hands to Tower.new(). View only: the sim never reads the settings.

const LotScript := preload("res://scripts/sim/lot.gd")
const HudScript := preload("res://scripts/view/hud.gd")
const DIM_ALPHA := 1.0  ## opaque: the start menu behind must not show through the rows
const STEP := 5
## One line each of what a lot means (#622), by Lot preset.
const LOT_LINES: Array[String] = [
	"The original game's lot: a classic climb.",
	"Wider floors: room to sprawl, the same height to climb.",
	"30 more floors: more sky lobbies and a higher landmark.",
	"Wide and tall: the biggest lot, for a tower that fills the skyline.",
]


## Builds the panel. on_start runs for Start, on_back for Back. Node names: Preset, StartingFunds, Summary, CustomBox,
## Knob_<knob> (a slider or a check box), LotSlot (Lot, LotLine), Sandbox, Start, Back.
static func build(on_start: Callable, on_back: Callable) -> Control:
	var root := Control.new()
	root.name = "NewGameScreen"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, DIM_ALPHA)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(560, 0)
	center.add_child(column)
	var heading := Label.new()
	heading.text = "New game"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)

	var summary := Label.new()
	summary.name = "Summary"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var preset := OptionButton.new()
	preset.name = "Preset"
	for i in Difficulty.NAMES.size():
		preset.add_item(Difficulty.NAMES[i], i)
	preset.selected = NewGameSettings.difficulty()
	preset.tooltip_text = "Easy and Hard change the money, the events and the building prices. Custom lets you set each one."
	_row(column, "Difficulty").add_child(preset)
	var funds := OptionButton.new()
	funds.name = "StartingFunds"
	for i in NewGameSettings.PRESETS.size():
		var option: Array = NewGameSettings.PRESETS[i]
		funds.add_item("%s: %s" % [option[0], HudScript.format_money(option[1] as int)], i)
	funds.selected = NewGameSettings.preset_index()
	funds.tooltip_text = "The money you start with. Easy, Hard and Custom scale it."
	_row(column, "Starting funds").add_child(funds)
	var lot_slot := VBoxContainer.new()  # The lot picker (#622): Classic, Wide, Tall or Grand, with one line on each.
	lot_slot.name = "LotSlot"
	column.add_child(lot_slot)
	var lot := OptionButton.new()
	lot.name = "Lot"
	for i in LotScript.NAMES.size():
		lot.add_item("%s: %d wide, %d floors" % [LotScript.NAMES[i], LotScript.WIDTHS[i], LotScript.BASEMENTS + LotScript.TOPS[i]], i)
	lot.selected = NewGameSettings.lot()
	lot.tooltip_text = "How wide the tower may grow and how high it may climb. Floors run from B10 to the top of the lot."
	_row(lot_slot, "Lot").add_child(lot)
	var lot_line := Label.new()
	lot_line.name = "LotLine"
	lot_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lot_slot.add_child(lot_line)
	column.add_child(summary)

	var custom_box := VBoxContainer.new()
	custom_box.name = "CustomBox"
	column.add_child(custom_box)
	var refresh := func() -> void:
		summary.text = NewGameSettings.summary()
		lot_line.text = LOT_LINES[NewGameSettings.lot()]
		custom_box.visible = NewGameSettings.difficulty() == Difficulty.CUSTOM
	for knob in Difficulty.PERCENT_KNOBS:
		var slider := HSlider.new()
		slider.name = "Knob_" + knob
		slider.min_value = Difficulty.MIN_PERCENT
		slider.max_value = Difficulty.MAX_PERCENT
		slider.step = STEP
		slider.custom_minimum_size = Vector2(220, 0)
		slider.value = NewGameSettings.custom()[Difficulty.custom_index(knob)]
		slider.tooltip_text = Difficulty.HELP[knob]
		var shown := Label.new()
		shown.text = "%d%%" % int(slider.value)
		slider.value_changed.connect(func(v: float) -> void:
			shown.text = "%d%%" % int(v)
			NewGameSettings.set_custom_value(knob, int(v))
			refresh.call())
		var row := _row(custom_box, _title(knob))
		row.add_child(slider)
		row.add_child(shown)
	for knob in Difficulty.TOGGLE_KNOBS:
		var toggle := CheckBox.new()
		toggle.name = "Knob_" + knob
		toggle.text = _title(knob)
		toggle.button_pressed = NewGameSettings.custom()[Difficulty.custom_index(knob)] == 1
		toggle.tooltip_text = Difficulty.HELP[knob]
		toggle.toggled.connect(func(on: bool) -> void:
			NewGameSettings.set_custom_value(knob, 1 if on else 0)
			refresh.call())
		custom_box.add_child(toggle)

	var sandbox := CheckBox.new()
	sandbox.name = "Sandbox"
	sandbox.text = "Sandbox: unlimited money (marked on the save, never counts for scenarios)"
	sandbox.button_pressed = NewGameSettings.sandbox()
	sandbox.tooltip_text = "Star thresholds stay real. A sandbox tower can never be unmarked."
	sandbox.toggled.connect(func(on: bool) -> void:
		NewGameSettings.set_sandbox(on)
		refresh.call())
	column.add_child(sandbox)

	preset.item_selected.connect(func(index: int) -> void:
		NewGameSettings.set_difficulty(index)
		refresh.call())
	lot.item_selected.connect(func(index: int) -> void:
		NewGameSettings.set_lot(index)
		refresh.call())
	funds.item_selected.connect(func(index: int) -> void:
		NewGameSettings.set_preset(index)
		refresh.call())
	refresh.call()

	var start := Button.new()
	start.name = "Start"
	start.text = "Start"
	start.pressed.connect(on_start)
	column.add_child(start)
	var back := Button.new()
	back.name = "Back"
	back.text = "Back"
	back.pressed.connect(on_back)
	column.add_child(back)
	return root


static func _title(knob: String) -> String:
	return {
		Difficulty.FUNDS: "Starting funds %", Difficulty.INCOME: "Rent and hotel takings", Difficulty.CHANCE: "Event chance",
		Difficulty.COST: "Event costs", Difficulty.MOOD: "Mood speed", Difficulty.BUILD: "Construction cost",
		Difficulty.PATIENCE: "Tenant patience", Difficulty.ELEVATOR: "Elevator patience", Difficulty.PACE: "Demand pace", Difficulty.DEADLINE: "Scenario deadline",
		Difficulty.STALLS: "Stuck elevators", Difficulty.PESTS: "Pests", Difficulty.FIRE: "Fire", Difficulty.BOMBS: "Bomb threats",
	}[knob]


static func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(200, 0)
	row.add_child(label)
	parent.add_child(row)
	return row
