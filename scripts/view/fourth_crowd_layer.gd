extends Node2D
## The Fourth of July onlookers (#561): on a show night, from 20:00 to the settle, a crowd stands at every public space (the roof
## deck, garden, pool deck, playground, observation deck and the lobby) with their faces turned up to the sky. Each crowd's size
## is the sim's (FourthOfJuly.crowd_spaces); this node only draws it, in whole-pixel rects, with no random numbers. The renderer adds
## one instance in front of the rooms, hands it the tower and calls follow() every frame; it hides itself off the evening.

const VC := preload("res://scripts/view/view_consts.gd")
const FourthScript := preload("res://scripts/sim/fourth_of_july.gd")

const SKIN := Color("e8c8a0")
const BODIES: Array[Color] = [Color("2a3350"), Color("5a2a30"), Color("2a4a3a"), Color("4a3a5a"), Color("3a3a3a")]
const MIN_SPACING := 5

var tower: Object = null  ## The Tower, for its clock, grid, floors and Fourth of July state. Set by the renderer before follow().
var _crowds: Array = []  ## [x0, x1, feet_y, count] per space.
var _key: Array = []  ## [tick, floors.revision, layout_revision] _crowds was gathered for.
var _view := Rect2(-1.0e7, -1.0e7, 2.0e7, 2.0e7)  ## The camera's world rect, padded: only crowds inside it are drawn.
const VIEW_PAD := 64.0


## The renderer hands over the camera's centre and view size each frame.
func set_view(camera_pos: Vector2, view_size: Vector2) -> void:
	var view := Rect2(camera_pos - view_size * 0.5, view_size).grow(VIEW_PAD)
	if view != _view:
		_view = view
		if visible:
			queue_redraw()


## Gathers the crowds the sim says stand now; redraws only when they changed, and hides the layer when there are none.
func follow() -> void:
	if tower == null:
		return
	var key: Array = [tower.tick, tower.floors.revision, tower.rooms.layout_revision]
	if key == _key:
		return  # the sim has not moved since the crowds were last gathered
	_key = key
	var gathered: Array = []
	var spaces: Array = []
	if tower.fourth.crowd_counted():  # only a crowd the sim counted at 20:00 (none after loading a save)
		spaces = tower.fourth.crowd_spaces(tower.grid, tower.floors, tower.clock.minute_of_day())
	for space: Array in spaces:  # a finite list, empty off the evening
		var id: int = space[0]
		var count: int = space[1]
		if id == FourthScript.LOBBY_SPACE:
			var span: Array[int] = tower.floors.lobby_span()
			if not span.is_empty():
				gathered.append([float(span[0] * VC.CELL_W), float((span[1] + 1) * VC.CELL_W), _feet(1), count])
		else:
			var run: Array = tower.grid.run_of(id)
			if not run.is_empty():
				gathered.append([float(int(run[1]) * VC.CELL_W), float((int(run[1]) + int(run[2])) * VC.CELL_W), _feet(int(run[0])), count])
	visible = not gathered.is_empty()
	if gathered != _crowds:
		_crowds = gathered
		queue_redraw()


## The y of the floor a space stands on: the top of its slab.
static func _feet(floor_number: int) -> float:
	return float((VC.floor_to_row(floor_number) + 1) * VC.CELL_H - VC.SLAB_H)


## The x of onlooker i of n across [x0, x1): even, never closer than MIN_SPACING, wrapping inside the span.
static func spot(x0: float, x1: float, i: int, n: int) -> float:
	var span: float = maxf(x1 - x0 - 8.0, 1.0)
	var step: float = maxf(span / float(maxi(n, 1)), float(MIN_SPACING))
	return x0 + 4.0 + fposmod(step * float(i) + float((i * 7) % 3), span)


func _draw() -> void:
	for crowd: Array in _crowds:
		if crowd[1] < _view.position.x or crowd[0] > _view.end.x or crowd[2] < _view.position.y or float(crowd[2]) - 16.0 > _view.end.y:
			continue
		var n: int = crowd[3]
		for i in n:  # n is a count
			_draw_onlooker(int(spot(crowd[0], crowd[1], i, n)), int(crowd[2]), i)


## One figure with its head tipped back and its face to the sky, one in three with an arm up, pointing.
func _draw_onlooker(x: int, feet: int, i: int) -> void:
	var body: Color = BODIES[i % BODIES.size()]
	var lean: int = 1 if i % 2 == 0 else -1  # leaning back a little, left or right
	draw_rect(Rect2i(x - 1, feet - 3, 1, 3), body)  # legs
	draw_rect(Rect2i(x + 1, feet - 3, 1, 3), body)
	draw_rect(Rect2i(x - 2, feet - 9, 5, 6), body)  # torso
	draw_rect(Rect2i(x - 2 + lean, feet - 13, 4, 4), SKIN)  # head, tipped back
	draw_rect(Rect2i(x - 2 + lean, feet - 14, 4, 1), body)  # hair at the back, the face up and open
	draw_rect(Rect2i(x - 2 + lean, feet - 13, 4, 1), SKIN.lightened(0.15))  # the lit brow and chin facing the sky
	if i % 3 == 0:
		draw_rect(Rect2i(x + 3, feet - 15, 1, 7), body)  # an arm up
		draw_rect(Rect2i(x + 3, feet - 16, 1, 1), SKIN)
	else:
		draw_rect(Rect2i(x - 3, feet - 8, 1, 4), body)
		draw_rect(Rect2i(x + 3, feet - 8, 1, 4), body)
