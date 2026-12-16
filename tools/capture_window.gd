class_name CaptureWindow
extends RefCounted
## Shared by the capture scripts (#640): keeps the capture window off the owner's screen. The saved display mode is
## applied at start, so call this after the first frame, and launch with --windowed --position -20000,-20000 too.

const SIZE := Vector2i(1920, 1080)
const POSITION := Vector2i(-20000, -20000)


static func offscreen(root: Window) -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = SIZE
	root.position = POSITION
