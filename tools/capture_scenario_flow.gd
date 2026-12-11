extends SceneTree
## Real-window check for #583: start menu > Scenarios > Start, then a real loss and a real win through the running sim.
## Needs a window (headless has no renderer). Presses the actual buttons; nothing is set on the scenario state itself,
## only the clock is moved near the deadline and the tower given a goal-meeting star count.
## Run: <godot exe> --path . --script res://tools/capture_scenario_flow.gd -- out=docs/shots
## Writes scenario_menu.png, scenario_loss.png, scenario_win.png. Quits with an error when a step does not show,
## and every wait is bounded by a frame count.

const QUARTER_TICKS := 12750

var _out: String = "docs/shots"
var _frames: int = 0
var _stage: int = 0
var _main: Node = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	root.size = Vector2i(1280, 720)
	StartMenu.shown = false
	_spawn()


func _spawn() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	_frames = 0


func _fail(msg: String) -> bool:
	push_error(msg)
	quit(1)
	return true


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 12:
		return false
	match _stage:
		0:  # open the list by pressing the real button
			var menu := _main.find_child("Scenarios", true, false) as Button
			if menu == null:
				return _fail("no Scenarios button on the start menu")
			menu.pressed.emit()
			_stage = 1
			_frames = 0
		1:
			var panel := _main.find_child("ScenarioMenu", true, false)
			if panel == null or not panel.visible:
				return _fail("the scenario list did not open")
			var text := _all_text(panel)
			print("MENU TEXT: ", text.replace("\n", " | "))
			for title in ["Rescue", "Hotel boom", "Skyline"]:
				if not text.contains(title):
					return _fail("scenario list is missing " + title)
			_save(_out + "/scenario_menu.png")
			var start := _main.find_child("Start%d" % ScenarioTable.HOTEL_BOOM, true, false) as Button
			if start == null:
				return _fail("no Start button for Hotel boom")
			start.pressed.emit()
			_stage = 2
			_frames = 0
		2:  # the scene was reloaded with the picked scenario
			_main = current_scene
			var banner := _main.get_node_or_null("ScenarioBanner") as ScenarioBanner
			if banner == null or not banner.line.visible:
				return _fail("no goal banner after Start")
			print("BANNER: ", banner.line_label.text)
			_save(_out + "/scenario_started.png")
			# Move the real clock to just before the deadline and let the running sim cross it.
			banner.tower.clock.set_to_tick(16 * QUARTER_TICKS - 40)
			banner.driver.set_paused(false)
			banner.driver.set_speed(3)
			_stage = 3
			_frames = 0
		3:
			var banner := _main.get_node("ScenarioBanner") as ScenarioBanner
			if banner.is_card_showing():
				print("LOSS CARD: ", banner.card_title.text, " / ", banner.card_body.text.replace("\n", " | "))
				if not banner.card_title.text.contains("failed"):
					return _fail("card is not the loss card")
				_save(_out + "/scenario_loss.png")
				NewGameSettings.pending_scenario = ScenarioTable.RESCUE
				StartMenu.shown = true
				_main.queue_free()
				_stage = 4
				_frames = 0
			elif _frames > 600:
				return _fail("no loss card after crossing the deadline")
		4:
			_spawn()
			_stage = 5
		5:
			var banner := _main.get_node("ScenarioBanner") as ScenarioBanner
			print("BANNER: ", banner.line_label.text)
			banner.tower.stars = 3  # the goal is met; the real daily judging wins it
			banner.driver.set_paused(false)
			banner.driver.set_speed(3)
			_stage = 6
			_frames = 0
		6:
			var banner := _main.get_node("ScenarioBanner") as ScenarioBanner
			if banner.is_card_showing():
				print("WIN CARD: ", banner.card_title.text, " / ", banner.card_body.text.replace("\n", " | "))
				if not banner.card_title.text.contains("goal reached"):
					return _fail("card is not the win card")
				_save(_out + "/scenario_win.png")
				quit(0)
				return true
			elif _frames > 6000:
				return _fail("no win card within 6000 frames")
	return false


func _all_text(node: Node) -> String:
	var s := ""
	if node is Label:
		s += (node as Label).text + "\n"
	elif node is Button:
		s += (node as Button).text + "\n"
	for c in node.get_children():
		s += _all_text(c)
	return s


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("saved ", path, " code ", img.save_png(path))
