extends RefCounted
## Touch (#630), headless, with synthetic screen touch, drag and emulated mouse events: a one-finger pan, a pinch zoom,
## a tap that shows the ghost without building, Place and Cancel, a long press for info, a drag tool stretched by
## touch, and the mouse that Godot emulates from touch not building a second time. No touch screen was used; how real
## hardware reports touch is unverified. The settings go to a scratch file, never the player's.

const TowerSim := preload("res://scripts/sim/tower.gd")
const Self := preload("res://tests/test_touch_controls.gd")
static var TEST_PATH: String = UserFiles.path("test_touch_630.cfg")

var _touch: TouchControls
var _ghost: PlacementGhost
var _camera: TowerCamera
var _tip: HoverTip


static func _down(index: int, pos: Vector2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = true
	return event


static func _up(index: int, pos: Vector2) -> InputEventScreenTouch:
	var event := _down(index, pos)
	event.pressed = false
	return event


static func _move(index: int, pos: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	event.relative = relative
	return event


## The screen position of the middle of a cell, through the camera as the player sees it.
func _screen_of(floor_number: int, column: int) -> Vector2:
	var rect := BuildCursor.new()
	rect.set_cell(floor_number, column)
	return _touch.get_viewport().get_canvas_transform() * rect.world_rect(false).get_center()


func _tap(pos: Vector2) -> void:
	_touch.handle(_down(0, pos))
	_touch.handle(_up(0, pos))


static func run(check: Callable) -> void:
	await Self.new()._run(check)


func _run(check: Callable) -> void:
	KeyBindings.read(ConfigFile.new())
	TouchSettings.path = TEST_PATH
	DirAccess.remove_absolute(TEST_PATH)
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var holder := Node.new()
	root.add_child(holder)
	await (Engine.get_main_loop() as SceneTree).process_frame
	_ghost = PlacementGhost.new()
	var t := TowerSim.new(1, 5000000)
	_ghost.set_tower(t)
	_camera = TowerCamera.new()
	_tip = HoverTip.new()
	_tip.bind(t, _ghost)
	_touch = TouchControls.new()
	for node: Node in [_ghost, _camera, _tip, _touch]:
		holder.add_child(node)
	_touch.bind(_ghost, _camera, _tip)
	await (Engine.get_main_loop() as SceneTree).process_frame

	# One finger pans: the view moves against the drag.
	var before := _camera.position
	var start := Vector2(300, 300)
	_touch.handle(_down(0, start))
	_touch.handle(_move(0, start + Vector2(-40, 0), Vector2(-40, 0)))
	_touch.handle(_up(0, start + Vector2(-40, 0)))
	check.call(_camera.position.x > before.x, "dragging a finger left pans the view right")
	check.call(_ghost.tool == "" and t.rooms.room_ids().is_empty(), "a pan builds nothing")

	# Pinch: spreading two fingers zooms in a step, squeezing zooms out.
	var zoom_before := _camera.zoom.x
	_touch.handle(_down(0, Vector2(200, 300)))
	_touch.handle(_down(1, Vector2(300, 300)))
	_touch.handle(_move(1, Vector2(400, 300), Vector2(100, 0)))
	check.call(_camera.zoom.x > zoom_before, "spreading two fingers zooms in")
	var zoom_in := _camera.zoom.x
	_touch.handle(_move(1, Vector2(300, 300), Vector2(-100, 0)))
	check.call(_camera.zoom.x < zoom_in, "squeezing two fingers zooms out")
	_touch.handle(_up(1, Vector2(300, 300)))
	_touch.handle(_up(0, Vector2(200, 300)))
	check.call(_touch.pending == false and t.rooms.room_ids().is_empty(), "a pinch builds nothing")
	var magnify := InputEventMagnifyGesture.new()
	magnify.position = Vector2(300, 300)
	magnify.factor = 1.5
	var zoom_mid := _camera.zoom.x
	_touch.handle(magnify)
	check.call(_camera.zoom.x > zoom_mid, "a magnify gesture zooms in")
	_camera.set_zoom_index(1)

	# Tap with a tool: the ghost appears, nothing is built until Place.
	_touch.step(0.0)
	_ghost.set_tool("lobby")
	var spot := _screen_of(1, 100)
	_tap(spot)
	t.step()
	check.call(_touch.pending and _ghost.build_cursor.engaged, "a tap with a tool shows the ghost")
	check.call(_ghost.build_cursor.floor_number == 1 and _ghost.build_cursor.column == 100, "the ghost is on the tapped cell")
	check.call(not t.floors.has_lobby(), "a tap does not build")
	_ghost.hover(1, 100)
	check.call(_ghost.result.has("valid"), "the ghost judges the cell as with the mouse")
	_touch.step(0.0)

	# Drag the ghost sideways: a lobby stretches. Then Place builds it.
	var end := _screen_of(1, 140)
	_touch.handle(_down(0, spot))
	_touch.handle(_move(0, end, end - spot))
	_touch.handle(_up(0, end))
	check.call(_ghost.build_cursor.extent == 40, "dragging a lobby ghost stretches it")
	check.call(_touch.pending, "the ghost still waits after a drag")
	_ghost.apply_cursor()
	_touch.confirm()
	t.step()
	check.call(t.floors.has_lobby(), "Place builds the lobby")
	check.call(not _touch.pending, "Place clears the ghost")

	# A floor above the lobby, then an office on it: tap, drag the ghost to move it, Place.
	_ghost.set_tool("floor")
	var floor_from := _screen_of(2, 100)
	_tap(floor_from)
	_touch.handle(_down(0, floor_from))
	_touch.handle(_move(0, _screen_of(2, 140), Vector2(100, 0)))
	_touch.handle(_up(0, _screen_of(2, 140)))
	_ghost.apply_cursor()
	_touch.confirm()
	t.step()
	check.call(t.floors.is_floor(2), "a floor is built by touch")
	_ghost.set_tool("office")
	_tap(_screen_of(2, 110))
	var from := _screen_of(2, 110)
	var to := _screen_of(2, 120)
	_touch.handle(_down(0, from))
	_touch.handle(_move(0, to, to - from))
	_touch.handle(_up(0, to))
	check.call(_ghost.build_cursor.column == 120 and _ghost.build_cursor.extent == 0, "dragging a room ghost moves it")
	_ghost.apply_cursor()
	var rooms_before := t.rooms.room_ids().size()
	_touch.confirm()
	t.step()
	check.call(t.rooms.room_ids().size() == rooms_before + 1, "Place builds the office")

	# Cancel: the ghost lifts, nothing is built, the tool stays.
	_tap(_screen_of(1, 130))
	check.call(_touch.pending, "another tap shows the ghost")
	var rooms_now := t.rooms.room_ids().size()
	_touch.cancel()
	t.step()
	check.call(not _touch.pending and not _ghost.build_cursor.engaged and _ghost.tool == "office", "Cancel lifts the ghost and keeps the tool")
	check.call(t.rooms.room_ids().size() == rooms_now, "Cancel builds nothing")

	# Long press shows the info tip without building or selecting.
	var seen := {"held": 0, "selected": 0}  # a lambda copies plain locals
	_touch.long_pressed.connect(func(_p: Vector2) -> void: seen["held"] += 1)
	_touch.selected.connect(func(_p: Vector2) -> void: seen["selected"] += 1)
	var press := _screen_of(1, 140)
	_touch.handle(_down(0, press))
	_touch.step(0.3)
	check.call(seen["held"] == 0 and not _tip.is_showing(), "a short hold shows no info yet")
	_touch.step(0.3)
	check.call(seen["held"] == 1 and _tip.is_showing(), "a held finger shows the info tip")
	_touch.handle(_up(0, press))
	check.call(not _touch.pending and t.rooms.room_ids().size() == rooms_now, "lifting after a long press does not place")
	_ghost.set_tool("")
	_tap(press)
	check.call(seen["selected"] == 1, "a tap with no tool selects")

	# A drag tool stretches vertically by touch.
	_ghost.set_tool("local_shaft")
	_tap(_screen_of(1, 102))
	_touch.handle(_down(0, _screen_of(1, 102)))
	_touch.handle(_move(0, _screen_of(3, 102), Vector2(0, -48)))
	_touch.handle(_up(0, _screen_of(3, 102)))
	check.call(_ghost.build_cursor.extent == 2, "dragging a shaft ghost up stretches it two floors")
	_touch.cancel()
	_ghost.set_tool("")

	# The mouse Godot emulates from touch never reaches the ghost; the real mouse does.
	_ghost.set_tool("office")
	var builds := t.rooms.room_ids().size()
	var vp := holder.get_viewport()
	_ghost.hover(1, 140)
	for pressed: bool in [true, false]:
		var emulated := InputEventMouseButton.new()
		emulated.device = InputEvent.DEVICE_ID_EMULATION
		emulated.button_index = MOUSE_BUTTON_LEFT
		emulated.pressed = pressed
		emulated.position = Vector2(500, 200)
		vp.push_input(emulated)
	t.step()
	check.call(t.rooms.room_ids().size() == builds, "an emulated mouse click builds nothing")
	var emulated_motion := InputEventMouseMotion.new()
	emulated_motion.device = InputEvent.DEVICE_ID_EMULATION
	emulated_motion.position = Vector2(500, 200)
	emulated_motion.relative = Vector2(5, 0)
	_ghost.build_cursor.engaged = true
	vp.push_input(emulated_motion)
	check.call(vp.is_input_handled(), "an emulated move over the world is swallowed")
	_ghost.release_cursor()
	_ghost.set_tool("")

	# Large touch targets: off by default, taller buttons while on, and back again.
	var button := Button.new()
	holder.add_child(button)
	TouchSettings.apply(button)
	check.call(button.custom_minimum_size.y < TouchSettings.LARGE_HEIGHT, "buttons are normal size by default")
	TouchSettings.set_large(true)
	TouchSettings.apply_tree(holder)
	check.call(button.custom_minimum_size.y >= TouchSettings.LARGE_HEIGHT, "Large touch targets makes buttons taller")
	TouchSettings.set_large(false)
	TouchSettings.apply_tree(holder)
	check.call(button.custom_minimum_size.y < TouchSettings.LARGE_HEIGHT, "turning it off restores the size")
	TouchSettings.load_settings()
	check.call(not TouchSettings.is_large(), "the saved setting reads back")
	DirAccess.remove_absolute(TEST_PATH)
	TouchSettings.path = TouchSettings.DEFAULT_PATH
	TouchSettings.enabled = false
	TouchSettings._loaded = false
	holder.queue_free()
