extends SceneTree
## Documentation capture for the rush-hour report card (#582): a tower with a calm morning rush on day 1 and a red one on
## day 2, the card drawn by the real RushCard on a plain backdrop. Needs a window (headless has no renderer).
## Run: <godot exe> --path . --script res://tools/capture_rush_card.gd -- out=docs/shots/rush_card.png

const RushCard := preload("res://scripts/view/rush_card.gd")
const TestRush := preload("res://tests/test_rush_report.gd")

const SETTLE_FRAMES := 8


func _initialize() -> void:
	var out := "docs/shots/rush_card.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	var back := ColorRect.new()
	back.color = Color(0.16, 0.2, 0.28)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var t := TestRush._tower(60)
	TestRush._at(t, 0, 10)
	TestRush._ride(t, 0, 10, 20)
	TestRush._end(t, 0)
	TestRush._at(t, 1, 10)
	TestRush._ride(t, 10, 16, 150)
	TestRush._end(t, 1)
	var card := RushCard.new()
	root.add_child(card)
	card.bind(t, null)
	card._seen = 0
	card.refresh()
	for _i in SETTLE_FRAMES:
		await process_frame
	var image := root.get_texture().get_image()
	var saved := image.save_png(out)
	print("saved ", out, " visible=", card.panel.visible, " result=", saved)
	quit(0 if card.panel.visible and saved == OK else 1)
