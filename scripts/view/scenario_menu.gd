class_name ScenarioMenu
extends RefCounted
## The scenario list on the new-game screen (#583): a panel with one entry per ScenarioTable row (name, goal, time limit,
## blurb) and a Start button, plus Back. View only.

const DIM_ALPHA := 0.96


## Builds the panel. on_pick receives the scenario id; on_back runs for Back.
static func build(on_pick: Callable, on_back: Callable) -> Control:
	var root := Control.new()
	root.name = "ScenarioMenu"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, DIM_ALPHA)  # near opaque: the start menu's buttons behind must not show through the cards
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(520, 0)
	center.add_child(column)
	var heading := Label.new()
	heading.text = "Scenarios"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var pct := Difficulty.value(NewGameSettings.difficulty(), NewGameSettings.custom(), Difficulty.DEADLINE)  # the chosen difficulty scales every deadline (#690)
	for id in ScenarioTable.ids():
		var card := PanelContainer.new()
		column.add_child(card)
		var inner := VBoxContainer.new()
		card.add_child(inner)
		var title := Label.new()
		title.text = "%s: %s within %s" % [ScenarioTable.title(id), ScenarioTable.goal_text(id), ScenarioTable.deadline_text(id, pct)]
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(title)
		var blurb := Label.new()
		blurb.text = ScenarioTable.blurb(id, pct, Difficulty.value_in(NewGameSettings.difficulty(), NewGameSettings.custom(), Difficulty.FUNDS, true))  # a Hard scenario reads its own funds (#690)
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(blurb)
		var start := Button.new()
		start.name = "Start%d" % id
		start.text = "Start " + ScenarioTable.title(id)
		start.pressed.connect(on_pick.bind(id))
		inner.add_child(start)
	var back := Button.new()
	back.name = "Back"
	back.text = "Back"
	back.pressed.connect(on_back)
	column.add_child(back)
	return root
