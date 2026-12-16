class_name ScenarioBanner
extends CanvasLayer
## The scenario's goal and time left across the top while it runs, and the win and loss cards when it ends (#583).
## A card pauses the sim; its button resumes. The loss card's "Keep playing freely" queues a KEEP_PLAYING command, as
## input reaches the sim only as commands. View only: it reads the tower's scenario and never writes to it.

const TowerSim := preload("res://scripts/sim/tower.gd")
const ScenarioScript := preload("res://scripts/sim/scenario.gd")
const HudScript := preload("res://scripts/view/hud.gd")

var tower: TowerSim = null
var driver: SimDriver = null
var line: PanelContainer
var line_label: Label
var card: PanelContainer
var card_title: Label
var card_body: Label
var card_button: Button
var _seen_id: int = 0
var _seen_status: int = ScenarioScript.ACTIVE
var _text: String = ""


func _init() -> void:
	layer = 6
	line = PanelContainer.new()
	line.name = "ScenarioLine"
	line.offset_left = 8.0
	line.offset_top = 72.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.visible = false
	add_child(line)
	line_label = Label.new()
	line_label.name = "Goal"
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_child(line_label)
	card = PanelContainer.new()
	card.name = "ScenarioCard"
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.visible = false
	var solid := StyleBoxFlat.new()
	solid.bg_color = Color(0.1, 0.1, 0.14, 0.96)
	solid.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", solid)
	add_child(card)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(420, 0)
	card.add_child(column)
	card_title = Label.new()
	card_title.name = "Title"
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_title.add_theme_font_size_override("font_size", 28)
	column.add_child(card_title)
	card_body = Label.new()
	card_body.name = "Body"
	card_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(card_body)
	card_button = Button.new()
	card_button.name = "Continue"
	card_button.pressed.connect(_dismiss)
	column.add_child(card_button)


func bind(tower_value: TowerSim, driver_value: SimDriver) -> void:
	tower = tower_value
	driver = driver_value
	_seen_id = tower.scenario.id
	_seen_status = tower.scenario.status
	refresh()


func _process(_delta: float) -> void:
	refresh()


## Brings the banner and cards in line with the tower. Public so tests can drive it without frames.
func refresh() -> void:
	if tower == null:
		return
	var s := tower.scenario
	if s.id != _seen_id:  # a new tower or a loaded save: show it as it is, with no card for what already ended
		_seen_id = s.id
		_seen_status = s.status
		card.visible = false
	elif s.status != _seen_status:
		_seen_status = s.status
		if s.status == ScenarioScript.WON or s.status == ScenarioScript.LOST:
			_show_card()
		else:
			card.visible = false
	line.visible = s.is_set()
	if s.is_set():
		var text := _line_text()
		if text != _text:
			_text = text
			line_label.text = text


func _line_text() -> String:
	var s := tower.scenario
	match s.status:
		ScenarioScript.ACTIVE:
			return s.banner_text(tower.clock)
		ScenarioScript.WON:
			return "%s: won (score %d)" % [ScenarioTable.title(s.id), s.score]
		ScenarioScript.LOST:
			return "%s: lost" % ScenarioTable.title(s.id)
	return "%s: lost, playing on freely" % ScenarioTable.title(s.id)


## " (Custom)" for a tower that is not a plain preset (#639): such a result never counts for scenario completion.
func _mode_text() -> String:
	return " (%s, not counted)" % tower.mode_label() if tower.mode_label() != "" else ""


func _show_card() -> void:
	var s := tower.scenario
	var won := s.status == ScenarioScript.WON
	card_title.text = "%s: %s%s" % [ScenarioTable.title(s.id), "goal reached" if won else "failed", _mode_text()]
	var when := ScenarioScript.date_text(s.ended_days)
	if won:
		card_body.text = "%s (day %d of %d)\nScore: %d\nFunds: %s" % [when, s.ended_days, int(ScenarioTable.field(s.id, "quarters")) * ScenarioScript.DAYS_PER_QUARTER, s.score, HudScript.format_money(s.ended_balance)]
		card_button.text = "Keep playing"
	else:
		card_body.text = "%s (day %d)\nThe goal was %s.\nFunds: %s" % [when, s.ended_days, ScenarioTable.goal_text(s.id), HudScript.format_money(s.ended_balance)]
		card_button.text = "Keep playing freely"
	card.visible = true
	if driver != null:
		driver.set_paused(true)


func _dismiss() -> void:
	if tower.scenario.status == ScenarioScript.LOST:
		tower.enqueue(TowerSim.Command.make(tower.tick + 1, TowerSim.Command.KEEP_PLAYING))
	card.visible = false
	if driver != null:
		driver.set_paused(false)


func is_card_showing() -> bool:
	return card.visible
