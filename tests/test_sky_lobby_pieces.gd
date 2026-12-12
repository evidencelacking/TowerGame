extends RefCounted
## A sky lobby's renderer piece carries runs of the form [floor, rect], not [room id, owner, rect] (found in a live window with
## the parcel room, which stands on a sky lobby). The piece index and the signature must leave it out, or every rebuild logged
## "Attempted to set a variable of type 'Rect2i' into a TypedArray of type 'int'" and treated floor 15 as room 15.

const TowerSim := preload("res://scripts/sim/tower.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const DetailRooms := preload("res://scripts/view/detail_rooms.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const Helper := preload("res://tests/test_theatre.gd")


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func run(check: Callable) -> void:
	var t: TowerSim = Helper._tower(16)
	check.call(t.floors.build_lobby(t.ledger, 0, 15, 100, 119, 1, t.grid) == 0, "sky lobby pieces: the floor-15 sky lobby builds")
	Helper._put(t, "parcel_room", 15, 130)
	var was_detailed: bool = ViewSettings.detailed_graphics
	ViewSettings.detailed_graphics = true  # sky lobbies are drawn in Detailed only
	var renderer := TowerRenderer.new()
	var camera := Camera2D.new()
	_tree().root.add_child(renderer)
	_tree().root.add_child(camera)
	await _tree().process_frame
	ViewSettings.detailed_graphics = true  # after the renderer has loaded the saved settings
	renderer.set_tower(t)
	camera.position = Vector2(112 * VC.CELL_W, VC.floor_to_row(15) * VC.CELL_H)
	camera.make_current()
	for i in 20:
		await _tree().process_frame
	renderer._rebuild_piece_index()
	var sky := 0
	var clean := true
	for key: Variant in renderer._room_pieces:
		var piece: TowerRenderer.Piece = renderer._room_pieces[key]
		if piece.suite_kind == DetailRooms.SKY_LOBBY:
			sky += 1
			clean = clean and not renderer._sweep_list.has(piece) and renderer._signature(piece).is_empty()
			for pieces: Array in renderer._pieces_by_room.values():
				clean = clean and not pieces.has(piece)
	check.call(sky >= 1, "sky lobby pieces: the renderer has drawn a sky lobby piece")
	check.call(clean, "sky lobby pieces: the piece index, sweep list and signature leave sky lobbies out")
	var ints := true
	for room: Variant in renderer._pieces_by_room:
		ints = ints and typeof(room) == TYPE_INT
	check.call(ints, "sky lobby pieces: every key of the piece index is a room id")
	ViewSettings.detailed_graphics = was_detailed
	renderer.queue_free()
	camera.queue_free()
