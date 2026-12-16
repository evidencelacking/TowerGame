class_name CaptureWindow
extends RefCounted
## Shared by the capture scripts (#640): keeps the capture window off the owner's screen. The saved display mode is
## applied at start, so call this after the first frame, and launch with --windowed --position -20000,-20000 too.

const SIZE := Vector2i(1920, 1080)
const POSITION := Vector2i(-20000, -20000)


static func offscreen(root: Window) -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = SIZE
	for arg: String in OS.get_cmdline_user_args():  # size=2560x1440 shoots at another resolution (#653)
		if arg.begins_with("size="):
			root.size = Vector2i(int(arg.get_slice("=", 1).get_slice("x", 0)), int(arg.get_slice("=", 1).get_slice("x", 1)))
	root.position = POSITION
