extends RefCounted
## Event-driven room repaint marking (#529). The sim notes each room whose look-relevant state changes (Rooms.note_changed),
## and the renderer compares only those pieces, so a change shows within two frames without comparing every room. Part one
## checks the notes at the sim's change points; part two runs a real renderer with its safety sweep switched off, so only a
## note can mark a piece, and times the marking in frames. Every loop counts up to a fixed bound, so each ends.

const TowerSim := preload("res://scripts/sim/tower.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const TestPests := preload("res://tests/test_pests.gd")

const FRAMES_ALLOWED := 2  ## A noted change marks its piece within this many frames.
const WAIT_FRAMES := 6  ## The most a wait for a mark runs, so a miss fails instead of hanging.


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _noted(t: TowerSim, room: int) -> bool:
	return t.rooms.take_changed().has(room)


static func _piece_of(renderer: TowerRenderer, room: int) -> TowerRenderer.Piece:
	for key: Variant in renderer._room_pieces:
		var candidate: TowerRenderer.Piece = renderer._room_pieces[key]
		for run: Array in candidate.runs:
			if int(run[0]) == room:
				return candidate
	return null


## Frames until the piece is marked stale or has repainted since `before`, or WAIT_FRAMES when it never was.
static func _frames_to_mark(piece: TowerRenderer.Piece, before: int) -> int:
	var frames := 0
	while frames < WAIT_FRAMES and piece.painted_frame == before and not piece.stale:
		await _tree().process_frame
		frames += 1
	return frames


static func _settle(renderer: TowerRenderer) -> void:
	for i in 30:
		await _tree().process_frame
		if i > 1 and renderer.pending_work() == 0:
			return


static func run(check: Callable) -> void:
	_sim_notes(check)
	await _renderer_marks(check)


static func _sim_notes(check: Callable) -> void:
	var t := TestPests._tower()
	var office := TestPests._room(t, "office", 3, 100)
	var condo := TestPests._room(t, "condo", 3, 110)
	var hotel := TestPests._room(t, "hotel_single", 4, 100)
	check.call(office > 0 and condo > 0 and hotel > 0, "room notes: the fixture places an office, a condo and a hotel room")
	t.rooms.take_changed()
	check.call(t.rooms.take_changed().is_empty(), "room notes: draining leaves nothing behind")

	t.people.add_person(-1, office, t.rng)
	check.call(_noted(t, office), "room notes: a worker joining marks the office")
	t.people.remove_person(0)
	check.call(_noted(t, office), "room notes: a worker leaving marks the office")
	var home := t.people.add_person(condo, -1, t.rng)
	t.rooms.take_changed()
	t.people.set_home(t.people.index_of(home), office)
	var moved := t.rooms.take_changed()
	check.call(moved.has(condo) and moved.has(office), "room notes: a person moving home marks the old room and the new one")
	t.rooms.take_changed()
	t.people.remove_rooms({office: true})
	check.call(_noted(t, office), "room notes: removing a room's people marks it")

	check.call(t.rooms.set_sold(condo, true) and _noted(t, condo), "room notes: selling a condo marks it")
	check.call(t.rooms.set_sold(condo, true) and not _noted(t, condo), "room notes: selling it again changes nothing, so notes nothing")
	t.rooms.set_sold(condo, false)
	t.rooms.take_changed()

	t.rooms.charred[office] = true
	t.char_room(office)
	check.call(_noted(t, office), "room notes: burning a room out marks it")
	t.ledger.balance = 100000000
	check.call(t.repair_room(3, 100) == 0 and _noted(t, office), "room notes: repairing a room marks it")

	TestPests._dirty(t, hotel, 0)
	t.rooms.take_changed()
	t.hotel.mark_clean(hotel)
	check.call(_noted(t, hotel), "room notes: cleaning a hotel room marks it")
	t.pests._add(hotel)
	check.call(_noted(t, hotel), "room notes: pests in a hotel room mark it")

	check.call(t.looks.set_look(t.rooms, office, 2) == 0 and _noted(t, office), "room notes: choosing a look marks the room")

	t.rooms.take_changed()
	t._reach_valid = false
	t.rooms.cut_off[office] = true
	t.refresh_reach()
	check.call(not t.rooms.cut_off.has(office) and _noted(t, office), "room notes: a room that was cut off and is reached again is marked")


static func _renderer_marks(check: Callable) -> void:
	var t := TestPests._tower()
	var office := TestPests._room(t, "office", 3, 100)
	var other := TestPests._room(t, "office", 3, 109)
	var hotel := TestPests._room(t, "hotel_single", 4, 100)
	var renderer := TowerRenderer.new()
	var camera := Camera2D.new()
	_tree().root.add_child(renderer)
	_tree().root.add_child(camera)
	await _tree().process_frame
	renderer.set_tower(t)
	camera.position = Vector2(112 * VC.CELL_W, VC.floor_to_row(3) * VC.CELL_H)
	camera.make_current()
	await _settle(renderer)
	var burnt := _piece_of(renderer, office)
	var tenanted := _piece_of(renderer, other)
	var inn := _piece_of(renderer, hotel)
	check.call(burnt != null and tenanted != null and inn != null and not burnt.stale, "room notes: the renderer has painted the rooms")
	if burnt == null or tenanted == null or inn == null:
		renderer.queue_free()
		camera.queue_free()
		return
	renderer._sweep_list = []  # the safety sweep off: only a note can mark a piece now

	var before := burnt.painted_frame
	t.rooms.charred[office] = true
	t.char_room(office)
	var frames: int = await _frames_to_mark(burnt, before)
	check.call(frames >= 1 and frames <= FRAMES_ALLOWED, "room notes: a burned-out office is marked within %d frames by its note alone (took %d)" % [FRAMES_ALLOWED, frames])
	check.call(burnt.urgent or burnt.painted_frame > before, "room notes: a burn-out is urgent, as before")
	await _settle(renderer)

	before = tenanted.painted_frame
	check.call(not tenanted.stale, "room notes: a room nothing happened to is not marked")
	t.people.add_person(-1, other, t.rng)  # a tenant: the office stops looking vacant
	frames = await _frames_to_mark(tenanted, before)
	check.call(frames >= 1 and frames <= FRAMES_ALLOWED, "room notes: a tenant arriving marks the office within %d frames (took %d)" % [FRAMES_ALLOWED, frames])
	await _settle(renderer)

	before = inn.painted_frame
	TestPests._dirty(t, hotel, 0)
	t.rooms.note_changed(hotel)  # the sim notes the check-out that makes a room dirty
	frames = await _frames_to_mark(inn, before)
	check.call(frames >= 1 and frames <= FRAMES_ALLOWED, "room notes: a hotel room going dirty is marked within %d frames (took %d)" % [FRAMES_ALLOWED, frames])

	renderer.queue_free()
	camera.queue_free()
	await _tree().process_frame
