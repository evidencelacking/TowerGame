extends PanelContainer
## The follow panel (#581): a small window at the left edge that lists a followed person's diary,
## oldest line at the top. Shown only while following. View only.

var _title: Label
var _body: Label


func _init() -> void:
	name = "FollowPanel"
	anchor_top = 0.5
	anchor_bottom = 0.5
	grow_vertical = Control.GROW_DIRECTION_BOTH
	offset_left = 16.0
	custom_minimum_size = Vector2(380, 0)
	var column := VBoxContainer.new()
	add_child(column)
	_title = Label.new()
	_title.name = "Title"
	column.add_child(_title)
	_body = Label.new()
	_body.name = "Body"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(360, 0)
	_body.add_theme_font_size_override("font_size", 12)
	column.add_child(_body)
	visible = false


func show_diary(person_name: String, lines: Array[String]) -> void:
	_title.text = "Following %s" % person_name
	_body.text = "\n".join(lines)
	visible = true


func body_text() -> String:
	return _body.text


func contains_point(point: Vector2) -> bool:
	return visible and get_global_rect().has_point(point)
