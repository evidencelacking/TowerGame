extends RefCounted
## A light with a negative radius (a pool drawn narrower than its scene, as the style test does, at night) used to reach
## DetailLight._draw, where Rect2.intersection logged "Rect2 size is negative" on every frame: the flaky engine error a
## full single-process test run printed, found with a Logger that reports script backtraces. Prims.glow drops it now.

const Prims := preload("res://scripts/view/detail_prims.gd")
const DetailLight := preload("res://scripts/view/detail_light.gd")


class Canvas:
	extends RefCounted

	func draw_rect(_r: Variant, _c: Color, _filled: bool = true, _width: float = -1.0) -> void:
		pass


static func run(check: Callable) -> void:
	DetailLight.lights.clear()
	var pen := Prims.new(Canvas.new(), Vector2.ZERO, 0.0, true)
	pen.glow(20.0, 20.0, -6.0, 10.0, Color.WHITE, 0.5)
	pen.glow(20.0, 20.0, 6.0, -10.0, Color.WHITE, 0.5)
	pen.glow(20.0, 20.0, 0.0, 10.0, Color.WHITE, 0.5)
	check.call(DetailLight.lights.is_empty(), "glow: a light with a zero or negative radius is not recorded")
	pen.glow(20.0, 20.0, 6.0, 10.0, Color.WHITE, 0.5)
	check.call(DetailLight.lights.size() == 1, "glow: a light with a positive radius is recorded")
	var clean := true
	for light: Array in DetailLight.lights:
		clean = clean and (light[2] as Vector2).x > 0.0 and (light[2] as Vector2).y > 0.0
	check.call(clean, "glow: every recorded light has positive radii")
	DetailLight.lights.clear()
