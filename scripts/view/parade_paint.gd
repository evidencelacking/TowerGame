class_name ParadePaint
extends RefCounted
## A tiny pixel pen for the Thanksgiving parade's sprites (#542): fills rectangles, ellipses, polygons and lines into an Image
## whose resolution is `scale` times the native one (1 for Classic, 2 for Detailed), so one drawing routine written in native
## coordinates serves both styles; Detailed adds its shading in half-pixel steps. Colours are opaque (no blending), so a sprite
## is built once, cached as a texture and drawn with one call. Nothing here is random and nothing is saved.

## A 3 x 5 pixel font: each glyph is five rows of three bits, top row first.
const GLYPHS: Dictionary = {
	"A": [2, 5, 7, 5, 5], "B": [6, 5, 6, 5, 6], "C": [3, 4, 4, 4, 3], "D": [6, 5, 5, 5, 6], "E": [7, 4, 6, 4, 7],
	"F": [7, 4, 6, 4, 4], "G": [3, 4, 5, 5, 3], "H": [5, 5, 7, 5, 5], "I": [7, 2, 2, 2, 7], "J": [1, 1, 1, 5, 2],
	"K": [5, 5, 6, 5, 5], "L": [4, 4, 4, 4, 7], "M": [5, 7, 7, 5, 5], "N": [6, 5, 5, 5, 5], "O": [2, 5, 5, 5, 2],
	"P": [6, 5, 6, 4, 4], "Q": [2, 5, 5, 6, 3], "R": [6, 5, 6, 5, 5], "S": [3, 4, 2, 1, 6], "T": [7, 2, 2, 2, 2],
	"U": [5, 5, 5, 5, 7], "V": [5, 5, 5, 5, 2], "W": [5, 5, 7, 7, 5], "X": [5, 5, 2, 5, 5], "Y": [5, 5, 2, 2, 2],
	"Z": [7, 1, 2, 4, 7], "!": [2, 2, 2, 0, 2], " ": [0, 0, 0, 0, 0],
}

var image: Image
var scale: int = 1
var width: float = 0.0  ## Native size.
var height: float = 0.0


func _init(native_w: int, native_h: int, pixel_scale: int) -> void:
	scale = maxi(pixel_scale, 1)
	width = float(native_w)
	height = float(native_h)
	image = Image.create(native_w * scale, native_h * scale, false, Image.FORMAT_RGBA8)


## The finished sprite as a texture.
func texture() -> ImageTexture:
	return ImageTexture.create_from_image(image)


## The width in native pixels of `s` at `size` native pixels to a font pixel.
static func text_width(s: String, size: float) -> float:
	return maxf(float(s.length()) * 4.0 * size - size, 0.0)


## A filled rectangle in native units (halves allowed at scale 2).
func r(x: float, y: float, w: float, h: float, c: Color) -> void:
	var x0 := clampi(roundi(x * scale), 0, image.get_width())
	var y0 := clampi(roundi(y * scale), 0, image.get_height())
	var x1 := clampi(roundi((x + w) * scale), 0, image.get_width())
	var y1 := clampi(roundi((y + h) * scale), 0, image.get_height())
	if x1 <= x0 or y1 <= y0:
		return
	image.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), c)


## A filled ellipse centred at (cx, cy).
func ell(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	if rx <= 0.0 or ry <= 0.0:
		return
	var row0 := floori((cy - ry) * scale)
	var row1 := ceili((cy + ry) * scale)
	for row in range(maxi(row0, 0), mini(row1, image.get_height())):  # a finite range
		var yy: float = (float(row) + 0.5) / float(scale)
		var dy: float = (yy - cy) / ry
		if absf(dy) >= 1.0:
			continue
		var half: float = rx * sqrt(1.0 - dy * dy)
		var x0 := clampi(roundi((cx - half) * scale), 0, image.get_width())
		var x1 := clampi(roundi((cx + half) * scale), 0, image.get_width())
		if x1 > x0:
			image.fill_rect(Rect2i(x0, row, x1 - x0, 1), c)


## A balloon-like ellipse: a dark rim at Detailed, the body, a rounded highlight and a lower shade. Classic is the flat body.
func ball(cx: float, cy: float, rx: float, ry: float, body: Color, detailed: bool) -> void:
	if detailed:
		ell(cx, cy, rx + 0.5, ry + 0.5, body.darkened(0.55))
		ell(cx, cy, rx, ry, body.darkened(0.18))
		ell(cx - rx * 0.07, cy - ry * 0.08, rx * 0.9, ry * 0.9, body)
		ell(cx - rx * 0.32, cy - ry * 0.4, rx * 0.3, ry * 0.2, body.lightened(0.38))
		ell(cx - rx * 0.4, cy - ry * 0.5, rx * 0.1, ry * 0.07, body.lightened(0.7))
	else:
		ell(cx, cy, rx, ry, body)


## A polygon by scanlines (even-odd), points in native units.
func poly(points: PackedVector2Array, c: Color) -> void:
	if points.size() < 3:
		return
	var lo := INF
	var hi := -INF
	for p in points:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	for row in range(maxi(floori(lo * scale), 0), mini(ceili(hi * scale), image.get_height())):  # a finite range
		var yy: float = (float(row) + 0.5) / float(scale)
		var xs: Array[float] = []
		for i in points.size():
			var a: Vector2 = points[i]
			var b: Vector2 = points[(i + 1) % points.size()]
			if (a.y <= yy and b.y > yy) or (b.y <= yy and a.y > yy):
				xs.append(a.x + (yy - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			var x0 := clampi(roundi(xs[k] * scale), 0, image.get_width())
			var x1 := clampi(roundi(xs[k + 1] * scale), 0, image.get_width())
			if x1 > x0:
				image.fill_rect(Rect2i(x0, row, x1 - x0, 1), c)


## A line of `thick` native pixels from a to b.
func line(x0: float, y0: float, x1: float, y1: float, c: Color, thick: float = 1.0) -> void:
	var steps := maxi(ceili(maxf(absf(x1 - x0), absf(y1 - y0)) * scale), 1)
	for i in steps + 1:  # a finite count
		var u: float = float(i) / float(steps)
		r(lerpf(x0, x1, u) - thick * 0.5, lerpf(y0, y1, u) - thick * 0.5, thick, thick, c)


## Pixel text in the 3 x 5 font, `size` native pixels to a font pixel, from the top-left (x, y).
func text(s: String, x: float, y: float, size: float, c: Color) -> void:
	var cx := x
	for ch in s:
		var rows: Array = GLYPHS.get(ch, GLYPHS[" "])
		for row in 5:
			for col in 3:
				if (int(rows[row]) >> (2 - col)) & 1 == 1:
					r(cx + col * size, y + row * size, size, size, c)
		cx += 4.0 * size
