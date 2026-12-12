extends SceneTree
## Owner eye-check captures (2026-12-12): the real main scene with a holiday event card open, loaded from a saved mixed tower
## whose clock sits just before 05:00 on the holiday: the Fourth of July card (#552) or the Thanksgiving parade card (#542).
## Needs a window. Run: <godot exe> --path . --script res://tools/capture_eye_cards.gd -- card=fourth|parade out=docs/shots/review/NAME.png
## Quits with an error when the card did not open, or a bounded frame wait ran out.

const BenchMixed := preload("res://tools/bench_mixed.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const SAVE := "user://eye_cards.sav"
const DAY_TICKS := 2550
const QUARTER_TICKS := 5 * DAY_TICKS
const MAX_FRAMES := 600

var _card: String = "fourth"
var _out: String = "docs/shots/review/card.png"
var _main: Node = null
var _frames: int = 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("card="):
			_card = arg.get_slice("=", 1)
		elif arg.begins_with("out="):
			_out = arg.get_slice("=", 1)
	_offscreen()
	var t := BenchMixed.build(42)
	var day := 2 * QUARTER_TICKS if _card == "fourth" else 3 * QUARTER_TICKS + DAY_TICKS
	if _card == "fourth":  # a roof deck on the top floor, past the built columns, so the host choice is offered
		t.rooms.place_stairs(t.grid, t.floors, t.ledger, 0, 23, 204)  # joins the top floor to the lift stop below
		var code: int = t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("roof_deck"), 24, 210)
		if code != 0:
			push_error("the roof deck could not be placed: code %d" % code)
			quit(1)
			return
	else:  # six shops on floor 3, past the built columns
		var x := 210
		var placed := 0
		for n in 8:
			if t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("retail"), 3, x) == 0:
				x += int(CatalogueScript.field("retail", "width"))
				placed += 1
	for n in 400:  # let the tenants move in: the holidays want a population
		t.step()
	print("people ", t.people.count() if t.people.has_method("count") else "?", " stars ", t.stars)
	if _card == "parade":
		pass
	t.tick = day - 5
	t.clock.set_to_tick(day - 5)
	for n in 8:
		t.step()
	if t.events.open_count() != 1:
		for i in t.messages.count():
			print("msg ", t.messages.entry(i))
		push_error("no holiday card opened in the fixture (open events: %d)" % t.events.open_count())
		quit(1)
		return
	if not SaveFiles.write(t, SAVE, "cards", false):
		push_error("could not write the fixture save")
		quit(1)
		return
	StartMenu.shown = true
	SaveFiles.pending_load = SAVE
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main


## Keeps the capture window off the owner's screen: the saved display mode is applied at start, so this is
## repeated after the scene has loaded. Launch with --windowed --position -20000,-20000 as well.
func _offscreen() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.position = Vector2i(-20000, -20000)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 20:
		_offscreen()
		(_main.get_node("Hud/SimDriver") as SimDriver).set_paused(true)
		(_main.get_node("PromotionBanner") as CanvasLayer).hide()
		var tip := _main.get_node("HoverTip")
		tip.set_process(false)
		tip.set("visible", false)
	if _frames < 30:
		return false
	var window := _main.get_node("EventWindow") as EventWindow
	if not window.panel.visible:
		if _frames > MAX_FRAMES:
			push_error("the event card never showed")
			quit(1)
			return true
		return false
	if _frames < 40:
		return false
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var code := img.save_png(_out)
	print("saved ", _out, " code ", code, " card text: ", window.panel.get_child(0).get_class())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	quit(0 if code == OK else 1)
	return true
