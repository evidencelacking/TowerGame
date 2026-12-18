extends Node
## Entry scene. For now it only shows a sky-colour background.

const ViewSettingsScript := preload("res://scripts/view/view_settings.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const SKY := Color(0.53, 0.78, 0.95)
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

## The tower the HUD's SimDriver steps: the view must draw this one, not a copy.
@onready var _tower: Tower = $Hud/SimDriver.tower


func _ready() -> void:
	if SelfCheck.run():  # release smoke test (#625, #496)
		get_tree().quit()
		return
	RenderingServer.set_default_clear_color(SKY)
	UiSkin.apply(ViewSettingsScript.detailed_graphics)  # the toolbar's _ready has loaded the saved setting
	var demo := DemoMode.active()
	var tutorial := false
	# User mods (#627) become the active catalogue before any tower is built; the demo and the tutorial stay built-in.
	ModSettings.live = NewGameSettings.persist  # false in tests and captures, which never read the player's mods
	if demo or Tutorial.pending:
		ModSettings.restore({})
	else:
		ModSettings.activate()
	if demo:
		# Demo mode (#262): a fresh tower with a huge balance, the top rating, everything unlocked.
		# The driver and HUD read the driver's tower, so swap it in before anything binds to it.
		$Hud/SimDriver.tower = Tower.new(0, DemoMode.FUNDS)
		_tower = $Hud/SimDriver.tower
		_tower.enqueue(Tower.Command.make(_tower.tick + 1, Tower.Command.DEBUG_UNLOCK_ALL, [1] as Array[int]))
		_tower.enqueue(Tower.Command.make(_tower.tick + 1, Tower.Command.DEBUG_SET_STARS, [DemoMode.STARS] as Array[int]))
	else:
		# The starting-funds setting (#248) reaches the sim as the Tower's constructor argument, never by the sim
		# reading settings. The default keeps the driver's own tower.
		# The tutorial (#503) always starts empty with the fixed seed, the normal funds and the Normal preset.
		tutorial = Tutorial.pending
		Tutorial.pending = false
		NewGameSettings.applied = NewGameSettings.DEFAULT_FUNDS if tutorial else NewGameSettings.funds()
		NewGameSettings.applied_difficulty = Difficulty.DEFAULT if tutorial else NewGameSettings.difficulty()
		NewGameSettings.applied_custom = [] if tutorial else NewGameSettings.custom_for_build()
		NewGameSettings.applied_sandbox = false if tutorial else NewGameSettings.sandbox()
		NewGameSettings.applied_lot = LotScript.CLASSIC if tutorial or NewGameSettings.pending_scenario != 0 else NewGameSettings.lot()  # tutorials and scenarios are Classic (#622)
		NewGameSettings.applied_scenario = 0 if tutorial else NewGameSettings.pending_scenario  # a scenario (#583) is picked on the start menu
		NewGameSettings.pending_scenario = 0
		var scenario_id := NewGameSettings.applied_scenario
		if scenario_id != 0:
			$Hud/SimDriver.tower = ScenarioStart.build(scenario_id, 0, NewGameSettings.applied_difficulty, NewGameSettings.applied_custom)
			_tower = $Hud/SimDriver.tower
		elif tutorial or CatalogueScript.is_modded() or NewGameSettings.applied != NewGameSettings.DEFAULT_FUNDS or NewGameSettings.applied_difficulty != Difficulty.DEFAULT or NewGameSettings.applied_sandbox or NewGameSettings.applied_lot != LotScript.CLASSIC:
			$Hud/SimDriver.tower = Tower.new(Tutorial.SEED if tutorial else 0, NewGameSettings.applied, NewGameSettings.applied_difficulty, NewGameSettings.applied_lot, NewGameSettings.applied_custom, NewGameSettings.applied_sandbox)
			_tower = $Hud/SimDriver.tower
		# Demo content until building commands exist (refs #6).
		for i in range(0 if tutorial or scenario_id != 0 else 20):
			_tower.grid.place(i + 1, 1 + i % 8, 10 + (i * 7) % 60, 4 + i % 5)
		if not tutorial and scenario_id == 0:
			_tower.grid.place(100, -2, 20, 12)
	# Debug switch (#156): `python tools/play.py -- --unlock-all`. Off unless asked for.
	if "--unlock-all" in OS.get_cmdline_user_args():
		_tower.enqueue(Tower.Command.make(_tower.tick + 1, Tower.Command.DEBUG_UNLOCK_ALL, [1] as Array[int]))
	var settings_window := SettingsWindow.new()
	settings_window.tower = _tower  # read-only: shows the running tower's difficulty (#380)
	add_child(settings_window)
	var renderer: TowerRenderer = $TowerRenderer
	renderer.set_tower(_tower)
	var thoughts := ThoughtLayer.new()
	thoughts.name = "ThoughtLayer"
	add_child(thoughts)
	thoughts.bind(_tower, renderer)
	var story_markers := StoryMarkers.new()  # a glyph over the cast of an open tenant story, zoomed in (#632)
	story_markers.name = "StoryMarkers"
	add_child(story_markers)
	story_markers.bind(_tower, renderer, $TowerCamera as Camera2D)
	($PlacementGhost as PlacementGhost).set_tower(_tower)
	($MessageLog as MessageLog).set_tower(_tower)
	($Toolbar as Toolbar).bind($PlacementGhost as PlacementGhost)
	($Toolbar as Toolbar).add_mod_category()  # kinds user mods added (#627)
	var banner := CanvasLayer.new()
	banner.set_script(preload("res://scripts/view/promotion_banner.gd"))
	banner.name = "PromotionBanner"
	add_child(banner)
	banner.bind(_tower)
	banner.unlocked.connect(($Toolbar as Toolbar).mark_new)
	var scenario_banner := ScenarioBanner.new()  # the goal and the time left, and the win and loss cards (#583)
	scenario_banner.name = "ScenarioBanner"
	add_child(scenario_banner)
	scenario_banner.bind(_tower, $Hud/SimDriver as SimDriver)
	var person_window := PersonWindow.new()
	person_window.name = "PersonWindow"
	add_child(person_window)
	person_window.bind(_tower, $PlacementGhost as PlacementGhost, $TowerCamera as TowerCamera)
	var room_window := RoomWindow.new()
	room_window.name = "RoomWindow"
	add_child(room_window)
	room_window.bind(_tower, $PlacementGhost as PlacementGhost)
	var bulk_rent := BulkRent.new()  # after the room window: its drag is seen first (#28)
	bulk_rent.name = "BulkRent"
	add_child(bulk_rent)
	bulk_rent.bind(_tower, $PlacementGhost as PlacementGhost)
	var news := NewsTicker.new()
	news.name = "NewsTicker"
	add_child(news)
	news.bind(_tower, $TowerCamera as TowerCamera, person_window, room_window)
	var elevator_window := ElevatorWindow.new()
	elevator_window.name = "ElevatorWindow"
	add_child(elevator_window)
	elevator_window.bind(_tower, $PlacementGhost as PlacementGhost)
	var event_window := EventWindow.new()
	event_window.name = "EventWindow"
	add_child(event_window)
	event_window.bind(_tower)
	var fire_dialog := FireDialog.new()
	fire_dialog.name = "FireDialog"
	add_child(fire_dialog)
	fire_dialog.bind(_tower)
	var alert_markers := AlertMarkers.new()  # edge markers for off-screen alerts; a click jumps the camera (#223)
	alert_markers.name = "AlertMarkers"
	add_child(alert_markers)
	alert_markers.bind(_tower, $TowerCamera as TowerCamera)
	var rush_card := RushCard.new()  # the red rush-hour report card (#582)
	rush_card.name = "RushCard"
	add_child(rush_card)
	rush_card.bind(_tower, $TowerCamera as TowerCamera)
	var overview_map := OverviewMap.new()  # the whole tower small in a corner, toggled by its key or the toolbar (#489)
	overview_map.name = "OverviewMap"
	add_child(overview_map)
	overview_map.bind(_tower, $TowerCamera as TowerCamera)
	var finance_window := FinanceWindow.new()
	finance_window.name = "FinanceWindow"
	add_child(finance_window)
	finance_window.bind(_tower)
	var photo_mode := PhotoMode.new()  # F8: pauses, hides the interface and saves a picture of the tower (#585)
	photo_mode.name = "PhotoMode"
	add_child(photo_mode)
	photo_mode.bind(_tower, $Hud/SimDriver, $TowerCamera as Camera2D, renderer)
	# Demo towers save to their own files, marked demo, never the normal slots.
	SaveFiles.demo = demo
	SaveFiles.autosave_template = SaveFiles.DEMO_AUTOSAVE_PATH if demo else SaveFiles.AUTOSAVE_PATH
	$Hud/SimDriver.autosave_enabled = true
	var save_menu := SaveMenu.new()
	save_menu.name = "SaveMenu"
	add_child(save_menu)
	save_menu.bind($Hud/SimDriver)
	var quit_confirm := QuitConfirm.new()  # after the settings window, so its Esc is seen first
	add_child(quit_confirm)
	quit_confirm.save_callable = save_menu.quick_save
	if SaveFiles.pending_load != "":  # Switching mode to load a save from the other mode.
		var path := SaveFiles.pending_load
		SaveFiles.pending_load = ""
		StartMenu.shown = true
		save_menu._load(path, demo)
	elif not StartMenu.shown and not demo:
		var start_menu := StartMenu.new()
		start_menu.name = "StartMenu"
		add_child(start_menu)
		start_menu.bind($Hud/SimDriver, save_menu)
	if tutorial:
		var tutorial_panel := TutorialPanel.new()
		tutorial_panel.name = "TutorialPanel"
		add_child(tutorial_panel)
		tutorial_panel.bind($Hud/SimDriver)
	var sound := SoundSystem.new()  # view only: reads the tower and camera, plays whatever sound files it finds (#247)
	sound.name = "SoundSystem"
	add_child(sound)
	sound.bind($Hud/SimDriver as SimDriver, $TowerCamera as Camera2D)
	var tower_desk := TowerDesk.new()  # advice, milestones and approaches in the side dock (#692); the Goals entry points open its Milestones tab
	tower_desk.name = "TowerDesk"
	add_child(tower_desk)
	tower_desk.bind(_tower, $TowerCamera as TowerCamera, $Toolbar)
	var star_window := StarWindow.new()
	star_window.name = "StarWindow"
	add_child(star_window)
	star_window.bind(_tower)
	star_window.desk = tower_desk
	if tutorial:
		tower_desk.open_tab(TowerDesk.Tab.NEXT)  # the first game opens the Desk while the tutorial runs (#692)
	var cheats_panel := CheatsPanel.new()  # F9, only while the Cheats setting is on (#39)
	add_child(cheats_panel)
	cheats_panel.bind(_tower)
	var hover_tip := HoverTip.new()
	hover_tip.name = "HoverTip"
	add_child(hover_tip)
	hover_tip.bind(_tower, $PlacementGhost as PlacementGhost)
	var build_keys := BuildKeys.new()  # keyboard-only building (#613); last, so its keys are seen first
	build_keys.name = "BuildKeys"
	add_child(build_keys)
	build_keys.bind($PlacementGhost as PlacementGhost, $Toolbar as Toolbar, $TowerCamera as TowerCamera)
	var pad_controls := PadControls.new()  # the same cursor from a gamepad (#628)
	pad_controls.name = "PadControls"
	add_child(pad_controls)
	pad_controls.bind(build_keys, $PlacementGhost as PlacementGhost, $Toolbar as Toolbar, $TowerCamera as TowerCamera, $Hud/SimDriver as SimDriver, hover_tip)
	var touch_controls := TouchControls.new()  # touch: pan, pinch, tap-ghost-confirm, long press (#630)
	touch_controls.name = "TouchControls"
	add_child(touch_controls)
	touch_controls.bind($PlacementGhost as PlacementGhost, $TowerCamera as TowerCamera, hover_tip)
	var stars: Label = $Hud.get_node("%StarsLabel")
	stars.mouse_filter = Control.MOUSE_FILTER_STOP
	stars.tooltip_text = "Click (or press G) for goals: next star, demands and events."
	stars.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			star_window.toggle())
	$Hud.needs_pressed.connect(star_window.open_at_needs)
	var money: Label = $Hud.get_node("%MoneyLabel")
	money.mouse_filter = Control.MOUSE_FILTER_STOP
	money.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			finance_window.toggle())
