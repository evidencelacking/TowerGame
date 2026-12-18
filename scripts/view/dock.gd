class_name Dock
extends CanvasLayer
## The side dock (#683): a fixed column down the right edge, between the HUD bar and the toolbar. The Save / Load row, the
## heat-map legend, the overview map and the room, person and elevator windows sit in it in that order, so nothing
## floats over the tower. The camera keeps the tower out from under it (TowerCamera reads `reserved`). A window that
## finds no dock (a test that builds it alone) keeps its own place. View only.

const WIDTH: int = 340  ## Interface pixels, the whole dock including its margin, with only the Save row and the map in it.
const MAX_WIDTH: int = 520  ## It widens to fit the window open in it (the elevator window is the widest), up to this.
const CHROME: int = 28  ## Margins, border and scroll bar around the column.
const SLOT_SAVE: int = 0
const SLOT_LEGEND: int = 1
const SLOT_MAP: int = 2
const SLOT_DESK: int = 3  ## The Tower Desk (#692).
const SLOT_PANEL: int = 4  ## The room, person and elevator windows (one is usually open).

## Pixels at the right edge the tower view must keep clear: the dock's width while it exists, else 0.
static var reserved: int = 0

var backing: PanelContainer
var column: VBoxContainer
var _scroll: ScrollContainer


func _init() -> void:
	layer = 4  # under the windows and the toolbar's menus (5, 6)
	name = "Dock"
	add_to_group("dock")
	backing = PanelContainer.new()
	backing.name = "Backing"
	backing.anchor_left = 1.0
	backing.anchor_right = 1.0
	backing.anchor_top = 0.0
	backing.anchor_bottom = 1.0
	backing.offset_left = -float(WIDTH)
	backing.mouse_filter = Control.MOUSE_FILTER_STOP
	var look := StyleBoxFlat.new()  # opaque, so what sits in the dock never competes with the tower behind it
	look.bg_color = Color(0.12, 0.12, 0.15)
	look.border_color = Color(0.35, 0.35, 0.42)
	look.border_width_left = 2
	look.content_margin_left = 8.0
	look.content_margin_right = 8.0
	look.content_margin_top = 6.0
	look.content_margin_bottom = 6.0
	backing.add_theme_stylebox_override("panel", look)
	add_child(backing)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	backing.add_child(_scroll)
	column = VBoxContainer.new()
	column.name = "Column"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	_scroll.add_child(column)
	reserved = WIDTH


func _exit_tree() -> void:
	reserved = 0


## Moves a control into the dock at a slot (lower slots first). A control already there only changes slot.
func adopt(control: Control, slot: int) -> void:
	var parent := control.get_parent()
	if parent != column:
		if parent != null:
			parent.remove_child(control)
		column.add_child(control)
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.offset_left = 0.0
	control.offset_right = 0.0
	control.offset_top = 0.0
	control.offset_bottom = 0.0
	control.size_flags_horizontal = Control.SIZE_FILL
	control.set_meta("dock_slot", slot)
	var index := 0
	for other: Node in column.get_children():
		if other != control and int(other.get_meta("dock_slot", SLOT_PANEL)) <= slot:
			index = other.get_index() + 1
	column.move_child(control, index)


## Puts a window's panel in the dock when there is one. Call from the window's _ready.
static func place(tree: SceneTree, control: Control, slot: int) -> void:
	var dock := tree.get_first_node_in_group("dock") as Dock if tree != null else null
	if dock != null:
		dock.adopt(control, slot)


## Keeps the dock between the HUD bar and the toolbar, whatever their heights.
func _process(_delta: float) -> void:
	var hud := get_node_or_null("../Hud/Bar") as Control
	var bar := get_node_or_null("../Toolbar/Bar") as Control
	var width := clampi(int(ceil(column.get_combined_minimum_size().x)) + CHROME, WIDTH, MAX_WIDTH)
	if width != reserved:
		reserved = width
		backing.offset_left = -float(width)
	backing.offset_top = hud.size.y if hud != null else 0.0
	backing.offset_bottom = -(bar.size.y if bar != null and bar.visible else 0.0)
