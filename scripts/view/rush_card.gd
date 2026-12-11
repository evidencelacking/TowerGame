class_name RushCard
extends CanvasLayer
## The rush-hour report card (#582): a dismissable card that pops up when a rush ends with its worst shaft's average
## stress over the red line (RushReport.RED_STRESS), listing the three worst shafts with a Go button that centres the
## camera on each. The sim logs every rush either way; the "Rush report popup" setting (ViewSettings.rush_card) turns
## the popup off. View only: it reads Tower.rush_report and moves the camera, and never writes to the sim.

const RushReportScript := preload("res://scripts/sim/rush_report.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const ViewConsts := preload("res://scripts/view/view_consts.gd")
const ElevatorWindow := preload("res://scripts/view/elevator_window.gd")
const AlertMarkers := preload("res://scripts/view/alert_markers.gd")
const RUSH_NAMES := {1: "Morning", 3: "Lunch", 5: "Evening"}
const SHAFT_COLUMNS := 2  ## Columns a shaft is drawn wide, to find its middle.

var tower: Object = null
var camera: Camera2D = null
var panel: PanelContainer
var _seen: int = 0
var _box: VBoxContainer


func _init() -> void:
	layer = 6
	panel = PanelContainer.new()
	panel.name = "Card"
	panel.visible = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = 90.0
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	_box = VBoxContainer.new()
	margin.add_child(_box)
	add_child(panel)


func bind(tower_value: Object, camera_value: Camera2D) -> void:
	tower = tower_value
	camera = camera_value
	_seen = tower.rush_report.serial  # a report already shown (or logged before a load) does not pop up again


func _process(_delta: float) -> void:
	refresh()


## Pops the card for a new report, once per rush, when it is red and the setting is on.
func refresh() -> void:
	if tower == null:
		return
	var report: RefCounted = tower.rush_report
	if report.serial == _seen:
		return
	_seen = report.serial
	if ViewSettings.rush_card and report.last.get("red", false):
		show_report(report.last)


## "Morning rush report", and "(weekend)" never appears since weekends have no rush.
static func title_of(last: Dictionary) -> String:
	return "%s rush report" % RUSH_NAMES.get(last.get("period", 0), "Rush")


## A shaft in words, as the elevator panel names it, with its column: "local elevator, 1 to 30, column 100".
static func shaft_name(t: Object, shaft_id: int) -> String:
	var info: Dictionary = ElevatorWindow.describe(t, shaft_id)
	if info.is_empty():
		return "elevator"
	var label: String = info["label"]
	return "%s%s, column %d" % [label.substr(0, 1).to_upper(), label.substr(1), t.rooms.shaft_x(shaft_id)]


## One ranked line: riders, average and worst wait, who gave up, average stress, and the change from last time.
static func line_text(t: Object, line: Dictionary, compared: bool) -> String:
	var text := "%s: %d riders, wait avg %s min, worst %d, %d gave up, stress %d" % [shaft_name(t, line["shaft"]), line["riders"], tenths(line["avg_wait"]), line["worst_wait"], line["gave_up"], line["avg_stress"]]
	if compared and line["previous"] != RushReportScript.NO_PREVIOUS:
		var diff: int = line["avg_wait"] - line["previous"]
		text += " (%s before, %s)" % [tenths(line["previous"]), "same" if diff == 0 else ("worse" if diff > 0 else "better")]
	return text


static func tenths(value: int) -> String:
	return "%d.%d" % [value / RushReportScript.TENTHS, value % RushReportScript.TENTHS]


## Where the camera goes to centre on a shaft: the middle of its stops, in world pixels.
static func jump_target(t: Object, shaft_id: int) -> Vector2:
	var stops: Array[int] = t.rooms.stops_of(shaft_id)
	var middle := 1 if stops.is_empty() else (stops[0] + stops[stops.size() - 1]) / 2
	return Vector2((t.rooms.shaft_x(shaft_id) + SHAFT_COLUMNS * 0.5) * ViewConsts.CELL_W, AlertMarkers.world_y_of(middle))


func show_report(last: Dictionary) -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var title := Label.new()
	title.name = "Title"
	title.text = title_of(last)
	_box.add_child(title)
	var head := Label.new()
	head.name = "Summary"
	head.text = "%d riders, %d gave up. The worst shaft's riders were angry." % [last["riders"], last["gave_up"]]
	_box.add_child(head)
	if not last["compared"]:
		var first := Label.new()
		first.text = "First rush of this kind: nothing to compare with yet."
		_box.add_child(first)
	var lines: Array = last["lines"]
	for n in lines.size():
		var row := HBoxContainer.new()
		row.name = "Line%d" % n
		var label := Label.new()
		label.text = line_text(tower, lines[n], last["compared"])
		row.add_child(label)
		var go := Button.new()
		go.name = "Go%d" % n
		go.text = "Go"
		go.focus_mode = Control.FOCUS_NONE
		var shaft: int = lines[n]["shaft"]
		go.pressed.connect(func() -> void: jump_to_shaft(shaft))
		row.add_child(go)
		_box.add_child(row)
	var close := Button.new()
	close.name = "Dismiss"
	close.text = "Dismiss"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(dismiss)
	_box.add_child(close)
	panel.visible = true


func dismiss() -> void:
	panel.visible = false


func jump_to_shaft(shaft_id: int) -> void:
	if camera != null and camera.has_method("jump_to"):
		camera.call("jump_to", jump_target(tower, shaft_id))
