class_name CogenHazard
extends Node2D
## The co-generation plant's fire hazard (#675): a warm tint on the rooms within FIRE_REACH floors above the plant, where a
## fire is likelier (fire.gd COGEN_WEIGHT). Shown while the plant's room window is open (RoomWindow sets `selected`) and
## while the Disruptions view is on. A child of the renderer; it reads the tower and never writes to it.

const CogenScript := preload("res://scripts/sim/cogen.gd")
const SynergyLook := preload("res://scripts/view/synergy_look.gd")
const DisruptionLook := preload("res://scripts/view/disruption_look.gd")

const TINT := Color(1.0, 0.45, 0.1, 0.30)
const EDGE := Color(1.0, 0.6, 0.15, 0.9)
const REFRESH_TICKS := 120

## The plant whose room window is open, or -1. Session state: never saved.
static var selected: int = -1

var _shown: bool = false
var _shown_tick: int = -1000000
var _shown_plant: int = -1


func _ready() -> void:
	z_index = 4
	z_as_relative = false


func _tower() -> Object:
	var parent := get_parent()
	return parent.get("tower") if parent != null else null


## True when the tint should show now.
static func wanted(tower: Object, disruptions_on: bool) -> bool:
	if tower == null:
		return false
	return selected != -1 or disruptions_on


## The rects of the rooms in a fire's extra reach above the tower's plant, as pixel rects. Empty with no plant.
static func reach_rects(tower: Object) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	var plant: int = CogenScript.plant_id(tower.rooms)
	if plant == 0 or tower.rooms.is_charred(plant):
		return found
	var plant_floor: int = tower.rooms.floors_of(tower.grid, plant)[0]
	for id: int in tower.rooms.room_ids():
		if id == plant or not tower.grid.has_occupant(id):
			continue
		if CogenScript.in_fire_reach(plant_floor, tower.rooms.floors_of(tower.grid, id)[0]):
			found.append(SynergyLook.rect_of(tower.grid.run_of(id)))
	return found


func _process(_delta: float) -> void:
	var tower := _tower()
	var on := wanted(tower, DisruptionLook.on)
	if not on and not _shown:
		return
	var tick: int = tower.tick if tower != null else 0
	if on != _shown or selected != _shown_plant or absi(tick - _shown_tick) >= REFRESH_TICKS:
		_shown = on
		_shown_plant = selected
		_shown_tick = tick
		queue_redraw()


func _draw() -> void:
	var tower := _tower()
	if tower == null or not wanted(tower, DisruptionLook.on):
		return
	for rect: Rect2i in reach_rects(tower):
		draw_rect(Rect2(rect), TINT)
		draw_rect(Rect2(rect).grow(-1.0), EDGE, false, 1.0)
