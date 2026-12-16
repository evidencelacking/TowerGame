class_name PadGlyph
extends Control
## A small button glyph for the pad hints (#629), drawn by code in our own style: a coloured disc with the
## letter for A, B, X and Y, a rounded tag for bumpers, triggers and the rest. No image files and no
## platform-vendor logos. View only.

const SIZE := 22.0
const FACE: Dictionary = {
	JOY_BUTTON_A: Color(0.35, 0.7, 0.4),
	JOY_BUTTON_B: Color(0.8, 0.35, 0.3),
	JOY_BUTTON_X: Color(0.3, 0.5, 0.85),
	JOY_BUTTON_Y: Color(0.85, 0.7, 0.25),
}

var code: int = JOY_BUTTON_A


## A glyph for a pad code (a KeyBindings pad code).
static func make(pad_code: int) -> PadGlyph:
	var glyph := PadGlyph.new()
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.set_code(pad_code)
	return glyph


func set_code(pad_code: int) -> void:
	code = pad_code
	var text := label_text()
	var width := SIZE if FACE.has(code) else maxf(SIZE, 10.0 * text.length() + 8.0)
	custom_minimum_size = Vector2(width, SIZE)
	size = custom_minimum_size
	queue_redraw()


func label_text() -> String:
	return KeyBindings.pad_code_name(code)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var text := label_text()
	var font_size := 14
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := Vector2((size.x - text_width) / 2.0, size.y / 2.0 + font_size * 0.35)
	if FACE.has(code):
		draw_circle(size / 2.0, SIZE / 2.0, FACE[code] as Color)
		draw_arc(size / 2.0, SIZE / 2.0 - 0.5, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 1.5)
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1))
	else:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.2, 0.22, 0.28)
		box.set_corner_radius_all(6)
		box.set_border_width_all(1)
		box.border_color = Color(0.75, 0.78, 0.85)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.95, 0.95, 0.95))
