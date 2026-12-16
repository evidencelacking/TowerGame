extends RefCounted
## Furniture for the Detailed batch 2 rooms (#303): dining, shops, services and parking, composed in the same
## G Lit style as detail_scenes.gd (the mock-up's restaurant is the model for the dining pieces). Same frame:
## mock-up pixels, x from the room's left wall, feet at fy, every piece a static function on a DetailPrims `p`.
## Pieces that people stand or sit at are centred on the activity spot they serve (see detail_shops.gd).
## Every loop here runs over a fixed count or a width divided by a positive step.

const Scenes := preload("res://scripts/view/detail_scenes.gd")

const WARM: Color = Color("ffcf8a")
const BOTTLES: Array[String] = ["3f8a52", "c8453c", "e8b458", "5a7fb4"]
const GARMENTS: Array[String] = ["c8453c", "f4f0e6", "e0a83a", "5a7fb4", "3f8a52", "8a6ab0"]
const BLOOMS: Array[String] = ["c8453c", "e8b458", "e87aa8", "f4f0e6", "8a6ab0"]


## A pendant lamp on a wire from the ceiling at y; lit it glows and (at night) pools light below.
static func pendant(p: Object, lx: float, y: float, on: bool, radius: float = 70.0, shade: Color = Color("2a3a54")) -> void:
	p.R(lx, y + 4, 1, 12, Color("2a2230"))
	p.item(lx - 7, y + 16, 14, 6, shade, 3.0)
	if on:
		p.GR(lx - 5, y + 21, 10, 2, Color("fff0c0"))
		p.glow(lx, y + 24 + radius * 0.35, radius * 0.9, radius * 0.7, WARM, 0.55)
	else:
		p.R(lx - 5, y + 21, 10, 2, Color("b8b090"))


## A striped awning (two colours) over a window or shopfront.
static func awning(p: Object, x: float, y: float, w: float, a: Color = Color("b8353a"), b: Color = Color("f4ecdc")) -> void:
	for i: int in int(ceil(w / 7.0)):
		var c := b if i % 2 == 0 else a
		var sw := minf(7.0, w - i * 7.0)
		p.R(x + i * 7, y, sw, 4, c)
		p.R(x + i * 7, y + 4, sw, 1, c.darkened(0.3))


## A cafe chair with its back at bx, facing right (dir 1) or left (-1).
static func chair(p: Object, bx: float, fy: float, dir: int, c: Color = Color("7a4a32")) -> void:
	p.item(bx, fy - 16, 4, 16, c, 1.5, false)
	if dir > 0:
		p.item(bx - 2, fy - 9, 8, 3, c.lightened(0.2), 1.0, false)
	else:
		p.item(bx - 3, fy - 9, 8, 3, c.lightened(0.2), 1.0, false)


## A dining table centred on cx with a chair either side, the seats at cx - 20 and cx + 20 (the mock-up's table).
static func dining_table(p: Object, cx: float, fy: float, on: bool, cloth: Color = Color("f6ecd6"), chairs: Color = Color("7a4a32")) -> void:
	var tx := cx - 14.0
	p.shadow(cx, fy, 22, 0.5)
	p.item(tx + 12, fy - 16, 4, 16, Color("5a3a28"), 0.0, false)
	p.R(tx + 6, fy - 2, 16, 2, Color("3a2a22"))
	p.item(tx - 2, fy - 20, 32, 4, cloth, 1.5)
	for i: int in 8:
		p.R(tx - 1 + i * 4, fy - 16, 2, 5, cloth.darkened(0.08))
	p.item(tx + 12, fy - 26, 4, 6, Color("a8d4e0"), 1.5, false)
	p.item(tx + 2, fy - 22, 7, 2, Color("fffaf0"), 1.0, false)
	p.item(tx + 20, fy - 22, 7, 2, Color("fffaf0"), 1.0, false)
	p.R(tx + 13, fy - 30, 2, 4, Color("fff0c0"))
	if on:
		p.GR(tx + 13, fy - 32, 2, 2, Color("ffd070"))
	chair(p, tx - 10, fy, 1, chairs)
	chair(p, tx + 32, fy, -1, chairs)


## A small round table between two seats at c0 and c1, a cafe chair at each; for a cafe or a fast food floor.
static func small_table(p: Object, c0: float, c1: float, fy: float, top: Color, chairs: Color) -> void:
	var cx := (c0 + c1) * 0.5
	p.shadow(cx, fy, 18, 0.5)
	p.R(cx - 1, fy - 14, 3, 14, Color("4a4a56"))
	p.R(cx - 6, fy - 2, 13, 2, Color("3a3a46"))
	p.item(cx - 12, fy - 18, 24, 4, top, 2.0)
	p.item(cx - 3, fy - 25, 5, 7, Color("e8b458"), 1.5, false)
	chair(p, c0 - 4, fy, 1, chairs)
	chair(p, c1 - 1, fy, -1, chairs)


## A bar stool or high stool centred on cx.
static func stool(p: Object, cx: float, fy: float, top: Color = Color("c8453c")) -> void:
	p.shadow(cx, fy, 8, 0.45)
	p.item(cx - 6, fy - 18, 12, 4, top, 2.0, false)
	p.R(cx - 1, fy - 14, 2, 12, Color("3a3a46"))
	p.R(cx - 5, fy - 2, 10, 2, Color("3a3a46"))
	p.R(cx - 4, fy - 8, 8, 1, Color("5a5a66"))


## A booth: a high-backed bench either side of a table, the seats at cx - 22 and cx + 22.
static func booth(p: Object, cx: float, fy: float, seat: Color, top: Color) -> void:
	p.shadow(cx, fy, 34, 0.5)
	p.item(cx - 34, fy - 28, 7, 28, seat.darkened(0.1), 1.5)
	p.item(cx - 34, fy - 10, 24, 10, seat, 2.0)
	p.item(cx + 27, fy - 28, 7, 28, seat.darkened(0.1), 1.5)
	p.item(cx + 10, fy - 10, 24, 10, seat, 2.0)
	p.item(cx - 12, fy - 19, 24, 3, top, 1.0)
	p.R(cx - 1, fy - 16, 2, 16, Color("4a4a56"))
	p.item(cx - 8, fy - 25, 5, 6, Color("c8453c"), 1.5, false)
	p.item(cx + 3, fy - 24, 5, 5, Color("e8b458"), 1.5, false)


## A queue post with a rope stub either side, centred on cx.
static func queue_post(p: Object, cx: float, fy: float, rope: Color = Color("c8453c")) -> void:
	p.shadow(cx, fy, 6, 0.4)
	p.R(cx - 3, fy - 2, 7, 2, Color("5a5a66"))
	p.item(cx - 1, fy - 20, 3, 18, Color("8a94a4"), 0.0, false)
	p.ell(cx, fy - 21, 3, 2, Color("c9a85c"))
	p.R(cx + 2, fy - 17, 8, 2, rope)
	p.R(cx - 9, fy - 17, 8, 2, rope)


## A food counter with a till, a red band and a menu board over it. x is its left edge, y the room's top.
static func food_counter(p: Object, x: float, y: float, fy: float, w: float, on: bool, accent: Color = Color("c8453c")) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.55)
	p.item(x, fy - 24, w, 24, Color("e4dccb"), 2.0)
	p.R(x + 1, fy - 8, w - 2, 3, accent)
	p.R(x + 1, fy - 5, w - 2, 1, Color("c9a85c"))
	p.item(x - 2, fy - 28, w + 4, 5, Color("5a5a66"), 1.5)
	p.item(x + 6, fy - 38, 12, 9, Color("2a2f3c"), 1.0)
	if on:
		p.GR(x + 7, fy - 37, 10, 5, Color("8ad0a0"))
	p.item(x + w - 16, fy - 34, 6, 6, Color("f4ecdc"), 2.0, false)
	menu_board(p, x + 2, y + 6, w - 4, 22, on)


## A menu board: dark panel with lines of text and a red and gold item.
static func menu_board(p: Object, x: float, y: float, w: float, h: float, on: bool) -> void:
	p.item(x, y, w, h, Color("2a2f3c"), 1.5)
	if on:
		p.GW(x, y, w, h, Color("ffd070"))
	for i: int in int((h - 4.0) / 5.0):
		p.R(x + 3, y + 3 + i * 5, 6.0 + floorf(p.hn(i, int(x)) * maxf(w - 22.0, 1.0)), 1, Color("f0e8d0"))
		p.R(x + w - 10, y + 3 + i * 5, 6, 1, Color("e8b458"))
	p.ell(x + w - 7, y + h - 5, 3, 2.5, Color("c8453c"))


## A bar counter with a bottle shelf behind it: front panels, a brass rail and a wood top. x is its left edge.
static func bar(p: Object, x: float, y: float, fy: float, w: float, on: bool) -> void:
	p.item(x + 4, y + 22, w - 8, 4, Color("7a4e32"), 1.0)
	for i: int in int((w - 12.0) / 10.0):
		var c := Color(BOTTLES[i % BOTTLES.size()])
		p.item(x + 8 + i * 10, y + 11, 4, 11, c, 1.5, false)
		p.R(x + 9 + i * 10, y + 8, 2, 3, c.darkened(0.2))
	if on:
		p.GW(x + 4, y + 6, w - 8, 20, Color("ffd070"))
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.55)
	p.item(x, fy - 24, w, 24, Color("5a3524"), 2.0)
	p.item(x - 3, fy - 28, w + 6, 5, Color("c89a62"), 2.0)
	p.R(x + 4, fy - 21, w - 8, 1, Color("c9a85c"))
	for i: int in int((w - 8.0) / 10.0):
		p.R(x + 8 + i * 10, fy - 18, 4, 14, Color("7a4a32"))


## A cafe blackboard menu on the wall.
static func chalkboard(p: Object, cx: float, y: float, w: float, h: float) -> void:
	p.item(cx - w * 0.5, y, w, h, Color("2e3a34"), 1.5)
	p.R(cx - w * 0.5 + 2, y + 2, w - 4, 1, Color("6a5a40"))
	for i: int in int((h - 8.0) / 4.0):
		p.R(cx - w * 0.5 + 4, y + 6 + i * 4, 5.0 + floorf(p.hn(i, int(cx)) * maxf(w - 16.0, 1.0)), 1, Color("e8e2d0"))


# ---------------------------------------------------------------- shops

## A shelving unit of w by h with goods on every shelf (colours from the seed). x is its left edge.
static func shelf_unit(p: Object, x: float, fy: float, w: float, h: float, seed_v: int) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.5)
	p.item(x, fy - h, w, h, Color("8a5f3a"), 1.5)
	p.R(x + 1, fy - h + 1, w - 2, h - 2, Color("5a3a28"))
	var rows := maxi(int(h / 14.0), 1)
	var step := (h - 4.0) / rows
	for r: int in rows:
		var sy := fy - h + 2 + r * step
		var gx := x + 3.0
		var k := 0
		while gx + 5.0 < x + w - 2.0:
			var bw := minf(4.0 + floorf(p.hn(k + seed_v * 5, r) * 3.0), x + w - 3.0 - gx)
			var bh := 6.0 + floorf(p.hn(k, r + seed_v) * 5.0)
			var c := Color(GARMENTS[(k + r + seed_v) % GARMENTS.size()])
			p.item(gx, sy + step - 2 - bh, bw, bh, c, 1.0, false)
			gx += bw + 1.0
			k += 1
		p.R(x + 1, sy + step - 2, w - 2, 2, Color("a87a4c"))


## A clothes rack on a stand centred on cx, garments hanging.
static func clothes_rack(p: Object, cx: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.5, 0.45)
	p.R(cx - w * 0.5, fy - 40, w, 2, Color("8a94a4"))
	p.R(cx - w * 0.5, fy - 40, 2, 40, Color("8a94a4"))
	p.R(cx + w * 0.5 - 2, fy - 40, 2, 40, Color("8a94a4"))
	p.R(cx - w * 0.5 - 3, fy - 2, 8, 2, Color("5a5a66"))
	p.R(cx + w * 0.5 - 5, fy - 2, 8, 2, Color("5a5a66"))
	for i: int in int((w - 6.0) / 5.0):
		var c := Color(GARMENTS[(i + seed_v) % GARMENTS.size()])
		var drop := 20.0 + floorf(p.hn(i, seed_v) * 8.0)
		p.item(cx - w * 0.5 + 4 + i * 5, fy - 38, 4, drop, c, 0.0, false)
		p.R(cx - w * 0.5 + 4 + i * 5, fy - 38, 4, 2, c.lightened(0.25))


## A display table centred on cx, goods stacked on it.
static func display_table(p: Object, cx: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - 18, w, 4, Color("c89a62"), 1.0)
	p.item(cx - w * 0.5 + 2, fy - 14, 3, 14, Color("8a5f3a"), 0.0, false)
	p.item(cx + w * 0.5 - 5, fy - 14, 3, 14, Color("8a5f3a"), 0.0, false)
	for i: int in int((w - 4.0) / 8.0):
		var c := Color(GARMENTS[(i + seed_v) % GARMENTS.size()])
		p.item(cx - w * 0.5 + 3 + i * 8, fy - 26 + (i % 2) * 2, 6, 8 - (i % 2) * 2, c, 1.0, false)


## A shop till counter with a register, a card reader and bags, left edge x.
static func till(p: Object, x: float, fy: float, w: float, on: bool) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.55)
	p.item(x, fy - 22, w, 22, Color("a87a4c"), 1.5)
	p.R(x + 2, fy - 12, w - 4, 1, Color("7a5238"))
	p.item(x - 2, fy - 25, w + 4, 4, Color("e8dcc4"), 1.0)
	p.item(x + 4, fy - 36, 12, 10, Color("3a4052"), 1.5)
	if on:
		p.GR(x + 5, fy - 35, 10, 5, Color("8ad0a0"))
	p.item(x + 18, fy - 30, 5, 5, Color("2a2f3c"), 1.0, false)
	p.item(x + w - 14, fy - 35, 8, 10, Color("c8453c"), 1.5, false)
	p.item(x + w - 8, fy - 33, 6, 8, Color("e0a83a"), 1.5, false)


## A wall of TV screens (electronics), x..x+w at y, lit when on.
static func tv_wall(p: Object, x: float, y: float, w: float, h: float, on: bool, seed_v: int) -> void:
	var n := maxi(1, int(w / 28.0))
	var sw := (w - 2.0) / n
	for i: int in n:
		p.item(x + 1 + i * sw, y, sw - 3, h, Color("1a2030"), 1.5)
		if on:
			p.gradv(x + 3 + i * sw, y + 2, sw - 7, h - 4, Color("5aa4d0"), Color("c8e8f8"), true)
			p.GR(x + 3 + i * sw, y + h * 0.5, (sw - 7) * (0.3 + 0.5 * p.hn(i, seed_v)), 2, Color("ffffff"))
		else:
			p.R(x + 3 + i * sw, y + 2, sw - 7, h - 4, Color("10141c"))


## A flower stand centred on cx: tiered buckets with blooms.
static func flower_stand(p: Object, cx: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - 12, w, 12, Color("8a5f3a"), 1.5)
	p.item(cx - w * 0.5 + 2, fy - 26, w - 4, 12, Color("a87a4c"), 1.5)
	for i: int in int((w - 4.0) / 7.0):
		var bx := cx - w * 0.5 + 5 + i * 7
		var c := Color(BLOOMS[(i + seed_v) % BLOOMS.size()])
		p.R(bx, fy - 40 + (i % 2) * 4, 1, 16 - (i % 2) * 4, Color("3f8a52"))
		p.ell(bx, fy - 41 + (i % 2) * 4, 3, 3, c)
		p.R(bx - 2, fy - 12, 5, 3, c.darkened(0.2))


## A shop window: frame, a sky-and-skyline pane and a glint; left edge x, top y.
static func shop_window(p: Object, x: float, y: float, w: float, h: float, night: bool, seed_v: int) -> void:
	p.item(x - 2, y - 2, w + 4, h + 4, Color("e8e2d4"), 1.5)
	Scenes.pane(p, x, y, w, h, seed_v, night)
	p.R(x + w * 0.5, y, 1, h, Color("c8c2b4"))
	p.GW(x + 2, y + 1, 4, h - 2, Color(0.25, 0.25, 0.28))


# ---------------------------------------------------------------- services

## A reception desk: counter with a monitor, a chair at its right; left edge x.
static func service_desk(p: Object, x: float, fy: float, w: float, on: bool) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.5, 0.5)
	p.item(x, fy - 22, w, 22, Color("5a6a86"), 1.5)
	p.item(x - 2, fy - 25, w + 4, 4, Color("d8d4cc"), 1.0)
	p.item(x + 8, fy - 37, 14, 10, Color("2a3140"), 1.5)
	if on:
		p.GR(x + 9, fy - 36, 12, 6, Color("8ad0f0"))
	p.R(x + 13, fy - 28, 4, 3, Color("2a2f3c"))
	p.item(x + w - 20, fy - 31, 10, 6, Color("f4f0e6"), 1.0, false)
	p.item(x + w + 4, fy - 20, 4, 20, Color("3a4a62"), 2.0)
	p.item(x + w - 2, fy - 11, 14, 3, Color("4a5a76"), 1.5)


## A bank of CCTV monitors on the wall: cols by rows, each screen with a live feed when on.
static func monitor_wall(p: Object, x: float, y: float, cols: int, rows: int, on: bool, seed_v: int) -> void:
	for r: int in rows:
		for c: int in cols:
			var mx := x + c * 18
			var my := y + r * 14
			p.item(mx, my, 16, 11, Color("1a2030"), 1.5)
			if on:
				p.GR(mx + 1, my + 1, 14, 9, Color("2a4a3a") if p.hn(c + r * 7, seed_v) > 0.4 else Color("2a3a5a"))
				p.GR(mx + 2 + int(p.hn(c, r) * 8.0), my + 3 + int(p.hn(r, c) * 4.0), 3, 3, Color("9ae8b0"))
			else:
				p.R(mx + 1, my + 1, 14, 9, Color("0e1218"))


## A security gate: two posts with a striped barrier arm between them.
static func gate(p: Object, x0: float, x1: float, fy: float, on: bool) -> void:
	for gx: float in [x0, x1]:
		p.shadow(gx + 2, fy, 7, 0.45)
		p.item(gx - 2, fy - 34, 6, 34, Color("5a6a86"), 1.5)
		p.item(gx - 3, fy - 36, 8, 3, Color("3a4258"), 1.0)
		if on:
			p.GR(gx - 1, fy - 28, 4, 3, Color("ff5030"))
		else:
			p.R(gx - 1, fy - 28, 4, 3, Color("6a2a20"))
	var ax := minf(x0, x1) + 4.0
	var aw := absf(x1 - x0) - 6.0
	for i: int in int(aw / 4.0):
		p.R(ax + i * 4, fy - 26, 4, 3, Color("f4f0e6") if i % 2 == 0 else Color("c8453c"))


## A shield badge on the wall, centred on cx.
static func badge(p: Object, cx: float, y: float) -> void:
	p.item(cx - 9, y, 18, 18, Color("c9a85c"), 4.0)
	p.R(cx - 6, y + 3, 12, 10, Color("2e3a58"))
	p.R(cx - 1, y + 5, 2, 6, Color("f4ecdc"))
	p.R(cx - 3, y + 7, 6, 2, Color("f4ecdc"))


## A red cross on the wall, centred on cx; lit it glows.
static func red_cross(p: Object, cx: float, y: float, s: float, on: bool) -> void:
	p.item(cx - s * 0.5 - 3, y - 3, s + 6, s + 6, Color("f4f0e6"), 2.0)
	var c := Color("e04040") if on else Color("b03030")
	if on:
		p.GR(cx - s * 0.17, y, s * 0.34, s, c)
		p.GR(cx - s * 0.5, y + s * 0.33, s, s * 0.34, c)
	else:
		p.R(cx - s * 0.17, y, s * 0.34, s, c)
		p.R(cx - s * 0.5, y + s * 0.33, s, s * 0.34, c)


## A hospital bed: frame, mattress, pillow; head at the left edge x, 44 long.
static func hospital_bed(p: Object, x: float, fy: float, on: bool) -> void:
	p.shadow(x + 22, fy, 28, 0.5)
	p.item(x, fy - 26, 4, 26, Color("c8ccd8"), 1.0, false)
	p.item(x + 40, fy - 18, 4, 18, Color("c8ccd8"), 1.0, false)
	p.R(x + 3, fy - 4, 3, 4, Color("2a2f3c"))
	p.R(x + 37, fy - 4, 3, 4, Color("2a2f3c"))
	p.item(x + 2, fy - 14, 40, 4, Color("8a94a4"), 1.0)
	p.item(x + 4, fy - 20, 36, 7, Color("f4f6f8"), 3.0)
	p.item(x + 5, fy - 24, 12, 6, Color("ffffff"), 3.0, false)
	p.item(x + 18, fy - 22, 22, 8, Color("9ac8c8"), 2.0, false)
	p.R(x + 4, fy - 13, 36, 1, Color("c8d4d4"))
	if on:
		p.GW(x + 4, fy - 24, 36, 12, Color("c8f0f0"))


## An IV drip stand with a bag, centred on cx.
static func iv_stand(p: Object, cx: float, fy: float) -> void:
	p.shadow(cx, fy, 8, 0.4)
	p.R(cx - 1, fy - 46, 2, 46, Color("a4acb8"))
	p.R(cx - 6, fy - 2, 12, 2, Color("5a5a66"))
	p.R(cx - 5, fy - 46, 10, 2, Color("a4acb8"))
	p.item(cx - 2, fy - 44, 5, 9, Color("a8d4e0"), 2.0, false)
	p.R(cx, fy - 34, 1, 14, Color("d8e8f0"))


## A wall vital-signs monitor.
static func vitals(p: Object, x: float, y: float, on: bool) -> void:
	p.item(x, y, 20, 12, Color("1a2030"), 1.5)
	if on:
		p.GR(x + 1, y + 1, 18, 10, Color("123a2a"))
		for i: int in 8:
			var dy := -3 if i == 3 else (3 if i == 4 else 0)
			p.GR(x + 2 + i * 2, y + 6 + dy, 2, 1, Color("5aff9a"))
	else:
		p.R(x + 1, y + 1, 18, 10, Color("0e1218"))


## A cabinet with a cross: medicine storage; left edge x.
static func med_cabinet(p: Object, x: float, fy: float) -> void:
	p.shadow(x + 12, fy, 16, 0.5)
	p.item(x, fy - 40, 24, 40, Color("e8ecf0"), 2.0)
	p.R(x + 11, fy - 39, 1, 38, Color("b8c0c8"))
	p.R(x + 4, fy - 20, 1, 4, Color("8a94a4"))
	p.R(x + 19, fy - 20, 1, 4, Color("8a94a4"))
	p.R(x + 10, fy - 33, 4, 8, Color("c8453c"))
	p.R(x + 8, fy - 31, 8, 4, Color("c8453c"))


## A waiting chair centred on cx.
static func waiting_chair(p: Object, cx: float, fy: float, c: Color) -> void:
	p.shadow(cx, fy, 10, 0.45)
	p.item(cx - 7, fy - 22, 14, 14, c, 3.0)
	p.item(cx - 8, fy - 10, 16, 4, c.lightened(0.1), 2.0)
	p.R(cx - 6, fy - 6, 2, 6, Color("3a3a46"))
	p.R(cx + 4, fy - 6, 2, 6, Color("3a3a46"))


## A recycling bin with a lid and the arrows mark, left edge x, w wide.
static func recycle_bin(p: Object, x: float, fy: float, w: float, c: Color) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.6, 0.5)
	p.item(x, fy - 26, w, 26, c, 1.5)
	p.item(x - 2, fy - 30, w + 4, 5, c.darkened(0.2), 1.5)
	p.R(x + 2, fy - 3, 3, 3, Color("2a2f3c"))
	p.R(x + w - 5, fy - 3, 3, 3, Color("2a2f3c"))
	var cx := x + w * 0.5
	p.R(cx - 3, fy - 18, 6, 1, Color("f4f0e6"))
	p.R(cx - 3, fy - 18, 1, 6, Color("f4f0e6"))
	p.R(cx + 2, fy - 14, 1, 5, Color("f4f0e6"))
	p.R(cx - 3, fy - 9, 6, 1, Color("f4f0e6"))


## A baler: a steel hopper over a block press with warning stripes; left edge x, w wide.
static func baler(p: Object, x: float, fy: float, w: float, on: bool) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.55)
	p.item(x, fy - 44, w, 44, Color("5a6a58"), 2.0)
	p.item(x + 4, fy - 50, w - 8, 8, Color("3a4a38"), 1.5)
	p.item(x + 6, fy - 36, w * 0.45, 20, Color("2a2f3c"), 1.5)
	if on:
		p.GR(x + 8, fy - 34, w * 0.45 - 4, 16, Color("e8a030"))
		p.GW(x, fy - 44, w, 44, Color("ffd070"))
	for i: int in int((w - 10.0) / 6.0):
		p.R(x + 5 + i * 6, fy - 8, 3, 4, Color("e8c030"))
	p.item(x + w - 16, fy - 40, 10, 8, Color("1a2030"), 1.0)
	if on:
		p.GR(x + w - 14, fy - 38, 6, 4, Color("5aff9a"))


## A skip (an open crate of cans and bottles), left edge x.
static func skip(p: Object, x: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.5)
	p.item(x, fy - 18, w, 18, Color("4a6a58"), 1.5)
	p.R(x, fy - 18, w, 3, Color("6a8a78"))
	for i: int in int((w - 4.0) / 6.0):
		p.item(x + 3 + i * 6, fy - 24 + (i + seed_v) % 3 * 2, 4, 7, Color(BOTTLES[(i + seed_v) % 4]), 1.5, false)


## A conveyor belt with crates on it, left edge x.
static func conveyor(p: Object, x: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.5, 0.5)
	p.item(x, fy - 14, w, 6, Color("4a505e"), 1.5)
	for i: int in int(w / 8.0):
		p.R(x + 2 + i * 8, fy - 13, 4, 1, Color("8a92a6"))
	for i: int in 2:
		p.R(x + 4 + i * (w - 8.0) * 0.5, fy - 8, 2, 8, Color("3a4052"))
	var k := 0
	var cx := x + 6.0
	while cx + 12.0 < x + w:
		p.item(cx, fy - 25, 12, 10, Color("a87a4c") if (k + seed_v) % 2 == 0 else Color("8a94a4"), 1.5)
		p.R(cx + 2, fy - 21, 8, 1, Color("5a3a28"))
		cx += 22.0
		k += 1


# ---------------------------------------------------------------- parking

## A car side-on, nose to the right when dir is 1, left edge x, 52 long.
static func car(p: Object, x: float, fy: float, body: Color, dir: int, on: bool) -> void:
	var glass := Color("8ac0d8") if on else Color("5a7a90")
	p.shadow(x + 26, fy, 30, 0.6)
	p.item(x, fy - 15, 52, 9, body, 3.0)
	p.item(x + 12 if dir > 0 else x + 14, fy - 24, 26, 10, body.lightened(0.05), 3.0)
	p.R(x + 14 if dir > 0 else x + 16, fy - 22, 10, 7, glass)
	p.R(x + 26 if dir > 0 else x + 28, fy - 22, 10, 7, glass)
	if dir > 0:
		p.R(x + 49, fy - 13, 3, 3, Color("ffe6a8"))
		p.R(x, fy - 13, 2, 3, Color("c83a30"))
	else:
		p.R(x, fy - 13, 3, 3, Color("ffe6a8"))
		p.R(x + 50, fy - 13, 2, 3, Color("c83a30"))
	for wx: float in [x + 8.0, x + 36.0]:
		p.item(wx, fy - 9, 9, 9, Color("2a2f3c"), 4.0, false)
		p.R(wx + 3, fy - 6, 3, 3, Color("a4acb8"))
	p.R(x + 2, fy - 11, 48, 1, body.lightened(0.25))


## A big P sign on the wall, centred on cx.
static func parking_sign(p: Object, cx: float, y: float, on: bool) -> void:
	p.item(cx - 12, y, 24, 24, Color("2a4a9a"), 3.0)
	if on:
		p.GW(cx - 12, y, 24, 24, Color("a0c0ff"))
	p.R(cx - 5, y + 5, 3, 14, Color("f4f0e6"))
	p.R(cx - 5, y + 5, 10, 3, Color("f4f0e6"))
	p.R(cx + 3, y + 5, 3, 9, Color("f4f0e6"))
	p.R(cx - 5, y + 12, 10, 3, Color("f4f0e6"))


# ---------------------------------------------------------------- new retail looks (#518)
# Generic shapes and colours only: no brands, franchises or recognisable characters.

const CARD_BACKS: Array[String] = ["3a6aa8", "c8453c", "e0a83a", "3f8a52", "8a6ab0", "2a2f3c"]
const SPINES: Array[String] = ["c8606a", "e8b458", "5a7fb4", "f4f0e6", "5a9a7a", "8a6ab0"]
const TOYS: Array[String] = ["c8453c", "e0a83a", "3f8a52", "3a6aa8", "e87aa8", "8a6ab0"]


## A glass display counter centred on cx with rows of trading cards (small coloured rectangles) under the glass.
static func card_counter(p: Object, cx: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - 20, w, 20, Color("3a4052"), 1.5)
	p.R(cx - w * 0.5 + 2, fy - 18, w - 4, 8, Color("1a2030"))
	for i: int in maxi(int((w - 6.0) / 5.0), 1):
		var c := Color(CARD_BACKS[(i + seed_v) % CARD_BACKS.size()])
		p.R(cx - w * 0.5 + 3 + i * 5, fy - 17, 4, 6, c)
		p.R(cx - w * 0.5 + 3 + i * 5, fy - 17, 4, 1, c.lightened(0.4))
	p.GW(cx - w * 0.5 + 2, fy - 18, w - 4, 8, Color(0.6, 0.8, 1.0))
	p.item(cx - w * 0.5 - 1, fy - 24, w + 2, 4, Color("c8d4e0"), 1.0)
	for i: int in maxi(int((w - 6.0) / 7.0), 1):  # a few cards standing up on the top
		var c := Color(CARD_BACKS[(i * 2 + seed_v) % CARD_BACKS.size()])
		p.R(cx - w * 0.5 + 3 + i * 7, fy - 31, 4, 7, c)
		p.R(cx - w * 0.5 + 4 + i * 7, fy - 30, 2, 3, c.lightened(0.45))


## A wall of binders: x..x+w, y..y+h, rows of spines in card colours with a pale label on each.
static func binder_wall(p: Object, x: float, y: float, w: float, h: float, seed_v: int) -> void:
	p.item(x, y, w, h, Color("5a3a28"), 1.0)
	var rows := maxi(int(h / 10.0), 1)
	for r: int in rows:
		var ry := y + 2.0 + r * (h - 4.0) / rows
		for i: int in maxi(int((w - 4.0) / 5.0), 1):
			var c := Color(CARD_BACKS[(i + r * 2 + seed_v) % CARD_BACKS.size()])
			p.R(x + 2 + i * 5, ry, 4, (h - 4.0) / rows - 1.0, c)
			p.R(x + 3 + i * 5, ry + 2, 2, 2, Color("f4f0e6"))
		p.R(x + 1, ry + (h - 4.0) / rows - 1.0, w - 2, 1, Color("8a5f3a"))


## A round play table centred on cx with two stools and a couple of cards laid out.
static func play_table(p: Object, cx: float, fy: float, w: float) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - 20, w, 6, Color("2a6a4a"), 1.5)  # a wide green playmat top with a pale rim
	p.R(cx - w * 0.5 + 2, fy - 19, w - 4, 1, Color("4a9a6a"))
	for lx: float in [cx - w * 0.5 + 3.0, cx + w * 0.5 - 6.0]:
		p.R(lx, fy - 14, 3, 14, Color("5a3a28"))
		p.R(lx - 2, fy - 2, 7, 2, Color("3a2a1c"))
	for i: int in 3:  # two hands of cards and a draw pile
		var hx := cx - w * 0.5 + 5.0 + i * (w - 18.0) * 0.5
		p.R(hx, fy - 25, 5, 5, Color(CARD_BACKS[i % CARD_BACKS.size()]))
		p.R(hx + 1, fy - 24, 3, 1, Color("f4f0e6"))
	p.R(cx - 2, fy - 22, 4, 2, Color("e0a83a"))  # dice
	p.R(cx + 3, fy - 22, 2, 2, Color("f4f0e6"))
	for sx: float in [cx - w * 0.5 + 1.0, cx + w * 0.5 - 7.0]:  # a stool tucked in at each end
		p.item(sx, fy - 12, 6, 3, Color("c8453c"), 0.0, false)
		p.R(sx + 2, fy - 9, 2, 9, Color("5a3a28"))


## A padded training mat centred on cx, w wide. Mats alternate red and blue by `tone`, with a white border and a
## centre circle so each reads as a sparring mat, not a bare strip (#525).
static func training_mat(p: Object, cx: float, fy: float, w: float, tone: int = 0) -> void:
	var base := Color("3a6aa8") if tone % 2 == 0 else Color("a8403a")
	var light := base.lightened(0.25)
	p.item(cx - w * 0.5, fy - 6, w, 6, base, 1.0)
	p.R(cx - w * 0.5 + 1, fy - 5, w - 2, 1, light)
	p.R(cx - w * 0.5 + 2, fy - 2, w - 4, 1, Color("f4f0e6"))  # a pale border line along the front edge
	p.ell(cx, fy - 3, 5, 2, Color("f4f0e6"))
	p.ell(cx, fy - 3, 3, 1, base)
	p.R(cx - 1, fy - 6, 2, 6, Color("f4f0e6"))


## A sparring ring: corner posts at x0 and x1 and three ropes between, drawn behind the mats and dummies.
static func sparring_ring(p: Object, x0: float, x1: float, fy: float) -> void:
	var colours: Array[Color] = [Color("c8453c"), Color("f4f0e6"), Color("3a6aa8")]
	for i: int in 3:
		var ry := fy - 14.0 - i * 9.0
		p.R(x0, ry, x1 - x0, 2, colours[i])
		p.R(x0, ry + 2, x1 - x0, 1, Color("1a2030"))
	for px: float in [x0 - 2.0, x1 - 1.0]:
		p.item(px, fy - 38, 4, 38, Color("5a5a66"), 1.0)
		p.R(px, fy - 40, 4, 3, Color("e8b830"))


## A string of wall pennants over x..x+w from y: little triangles in turn red, gold, blue and white.
static func pennants(p: Object, x: float, y: float, w: float) -> void:
	var colours: Array[Color] = [Color("c8453c"), Color("e8b830"), Color("3a6aa8"), Color("f4f0e6")]
	p.R(x, y, w, 1, Color("5a3a28"))
	for i: int in maxi(int(w / 10.0), 1):
		var px := x + 2.0 + i * 10.0
		var c := colours[i % colours.size()]
		p.R(px, y + 1, 8, 2, c)
		p.R(px + 1, y + 3, 6, 2, c)
		p.R(px + 2, y + 5, 4, 2, c)
		p.R(px + 3, y + 7, 2, 2, c)


## A training dummy centred on cx: a post, a round torso and head.
static func training_dummy(p: Object, cx: float, fy: float) -> void:
	p.shadow(cx, fy, 8, 0.45)
	p.R(cx - 1, fy - 20, 2, 20, Color("5a3a28"))
	p.R(cx - 6, fy - 3, 12, 3, Color("3a2a1c"))
	p.item(cx - 6, fy - 36, 12, 16, Color("c89a62"), 4.0)
	p.R(cx - 4, fy - 30, 8, 2, Color("8a5f3a"))
	p.item(cx - 4, fy - 46, 8, 8, Color("d8b078"), 3.0)
	p.R(cx - 9, fy - 34, 3, 3, Color("a87a4c"))
	p.R(cx + 6, fy - 34, 3, 3, Color("a87a4c"))


## A trophy shelf: a plank with cups, medals and a ribbon, x..x+w with the plank at y.
static func trophy_shelf(p: Object, x: float, y: float, w: float) -> void:
	p.item(x, y, w, 3, Color("8a5f3a"), 0.0)
	for i: int in maxi(int((w - 4.0) / 12.0), 1):
		var tx := x + 4.0 + i * 12.0
		if i % 3 == 2:
			p.item(tx, y - 8, 6, 8, Color("c8453c"), 1.0, false)
			p.R(tx + 2, y - 10, 2, 3, Color("f4f0e6"))
		else:
			p.R(tx + 2, y - 3, 4, 3, Color("a07820"))
			p.item(tx, y - 11, 8, 8, Color("e8b830"), 2.0, false)
			p.R(tx + 2, y - 9, 1, 4, Color("fff0a0"))


## Our own emblem: a blue heraldic shield with a gold rim and a gold star, centred on cx at y. Glows when lit.
static func academy_emblem(p: Object, cx: float, y: float, r: float, on: bool) -> void:
	var h: int = int(r * 2.0)
	var top: int = int(r * 1.2)
	for i: int in h + 2:
		var hw: float = r + 1.0 if i < top else maxf((r + 1.0) * float(h + 2 - i) / float(h + 2 - top), 1.0)
		p.R(cx - hw, y + i - 1, hw * 2.0, 1, Color("1a2030"))
	for i: int in h:
		var hw: float = r if i < top else maxf(r * float(h - i) / float(h - top), 1.0)
		p.R(cx - hw, y + i, hw * 2.0, 1, Color("e8b830") if i == 0 else Color("2f5fa8"))
	var sy: float = y + r * 0.8
	var gold := Color("f6d860")
	p.R(cx - 0.5, sy - 4, 1, 8, gold)
	p.R(cx - 4, sy - 0.5, 8, 1, gold)
	p.R(cx - 2, sy - 2, 4, 4, gold)
	if on:
		p.glow(cx, y + r, r * 3.0, r * 2.5, Color("8ab4ff"), 0.5)


## A record crate centred on cx: a wooden box with sleeves standing up in it.
static func record_crate(p: Object, cx: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - 14, w, 14, Color("8a5f3a"), 1.0)
	for i: int in maxi(int((w - 4.0) / 4.0), 1):
		var c := Color(SPINES[(i + seed_v) % SPINES.size()])
		p.R(cx - w * 0.5 + 2 + i * 4, fy - 24 + (i % 3), 3, 11 - (i % 3), c)
	p.R(cx - w * 0.5 + 1, fy - 13, w - 2, 1, Color("5a3a28"))
	p.R(cx - w * 0.5 + 2, fy - 3, 2, 3, Color("3a2a1c"))
	p.R(cx + w * 0.5 - 4, fy - 3, 2, 3, Color("3a2a1c"))


## A listening booth: a boxed corner with a window, headphones on a hook and a small turntable; left edge x.
static func listening_booth(p: Object, x: float, fy: float, w: float, on: bool) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.5)
	p.item(x, fy - 46, w, 46, Color("3a3050"), 1.5)
	p.item(x + 4, fy - 40, w - 8, 22, Color("1a2030"), 1.0)
	if on:
		p.GR(x + 5, fy - 39, w - 10, 20, Color("6a5aa8"))
		p.GW(x + 4, fy - 40, w - 8, 22, Color("c0b0ff"))
	p.item(x + 6, fy - 16, w - 12, 5, Color("c8d4e0"), 1.0)
	p.ell(x + w * 0.5, fy - 18, 6, 2, Color("1a1a22"))
	p.R(x + w * 0.5 - 1, fy - 19, 2, 1, Color("c8453c"))
	p.R(x + w - 7, fy - 36, 2, 6, Color("5a5a66"))
	p.ell(x + w - 6, fy - 28, 4, 3, Color("c8453c"))


## A neon bar on the wall, centred on cx at y: a slim tube shape with end caps (no text needed). Glows when on.
static func neon_bar(p: Object, cx: float, y: float, w: float, on: bool) -> void:
	p.item(cx - w * 0.5 - 2, y - 2, w + 4, 9, Color("1a2030"), 1.5)
	if on:
		p.GR(cx - w * 0.5, y, w, 5, Color("ff5aa8"))
		p.R(cx - w * 0.5 + 2, y + 1, w - 4, 1, Color("ffd0e8"))
		p.glow(cx, y + 3, w * 0.7, 14.0, Color("ff5aa8"), 0.55)
	else:
		p.R(cx - w * 0.5, y, w, 5, Color("8a4a68"))
	p.ell(cx - w * 0.5 + 4, y + 2.5, 2, 2, Color("f4f0e6") if on else Color("a89a98"))


## A rod rack: a pegged board with fishing rods leaning in it, left edge x.
static func rod_rack(p: Object, x: float, fy: float, w: float) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.45)
	p.item(x, fy - 8, w, 8, Color("8a5f3a"), 1.0)
	for i: int in maxi(int((w - 4.0) / 5.0), 1):
		var rx := x + 3.0 + i * 5.0
		var top := 46.0 - (i % 3) * 5.0
		p.R(rx, fy - top, 1, top - 6.0, Color("5a3a28") if i % 2 == 0 else Color("2a2f3c"))
		p.R(rx - 1, fy - 20, 3, 4, Color("c8d4e0"))
		p.R(rx, fy - top, 3, 1, Color("c8d4e0"))


## A lure pegboard: x..x+w, y..y+h, small coloured lures hung on hooks.
static func lure_board(p: Object, x: float, y: float, w: float, h: float, seed_v: int) -> void:
	p.item(x, y, w, h, Color("c89a62"), 1.0)
	for r: int in maxi(int((h - 4.0) / 8.0), 1):
		for i: int in maxi(int((w - 4.0) / 8.0), 1):
			var c := Color(TOYS[(i + r * 2 + seed_v) % TOYS.size()])
			var lx := x + 4.0 + i * 8.0
			var ly := y + 3.0 + r * 8.0
			p.R(lx + 1, ly, 1, 2, Color("8a94a4"))
			p.ell(lx + 1.5, ly + 4.0, 2, 2.5, c)
			p.R(lx + 1, ly + 3, 1, 1, Color("f4f0e6"))


## An aquarium on a stand: x is the left edge. Lit, it glows (and at night lights the floor).
static func aquarium(p: Object, x: float, fy: float, w: float, on: bool) -> void:
	p.shadow(x + w * 0.5, fy, w * 0.55, 0.5)
	p.item(x, fy - 12, w, 12, Color("3a4052"), 1.0)
	p.item(x - 1, fy - 40, w + 2, 28, Color("c8d4e0"), 1.5)
	p.R(x + 2, fy - 38, w - 4, 24, Color("2a6a8a"))
	if on:
		p.GR(x + 2, fy - 38, w - 4, 24, Color("5ac0d8"))
		p.glow(x + w * 0.5, fy - 26, w * 1.0, 26.0, Color("5ac0d8"), 0.5)
	p.R(x + 2, fy - 16, w - 4, 2, Color("d8c890"))
	p.R(x + 5, fy - 22, 2, 6, Color("3f8a52"))
	p.R(x + w - 8, fy - 24, 2, 8, Color("3f8a52"))
	p.ell(x + w * 0.35, fy - 30, 3, 2, Color("e87a3a"))
	p.ell(x + w * 0.65, fy - 25, 3, 2, Color("f0d030"))


## A reading lamp: a floor lamp with a warm shade centred on cx. Lit it glows.
static func reading_lamp(p: Object, cx: float, fy: float, on: bool) -> void:
	p.shadow(cx, fy, 6, 0.4)
	p.R(cx - 4, fy - 2, 8, 2, Color("3a2a1c"))
	p.R(cx, fy - 34, 1, 32, Color("5a3a28"))
	p.item(cx - 5, fy - 42, 10, 8, Color("e8c070") if on else Color("b8985a"), 2.0)
	if on:
		p.GR(cx - 4, fy - 36, 8, 2, Color("fff0c0"))
		p.glow(cx, fy - 30, 28.0, 26.0, WARM, 0.55)


## A colourful toy shelf centred on cx: shelves with bright boxes and balls.
static func toy_shelf(p: Object, cx: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - 44, w, 44, Color("e0a83a"), 1.0)
	p.R(cx - w * 0.5 + 2, fy - 42, w - 4, 40, Color("f4ecdc"))
	for r: int in 3:
		var sy := fy - 42.0 + r * 14.0
		p.R(cx - w * 0.5 + 2, sy + 12, w - 4, 2, Color("3a6aa8") if r % 2 == 0 else Color("c8453c"))
		for i: int in maxi(int((w - 6.0) / 7.0), 1):
			var c := Color(TOYS[(i + r + seed_v) % TOYS.size()])
			if (i + r) % 2 == 0:
				p.item(cx - w * 0.5 + 3 + i * 7, sy + 4, 6, 8, c, 0.0, false)
			else:
				p.ell(cx - w * 0.5 + 6 + i * 7, sy + 8, 3, 3.5, c)


## A tower of building blocks centred on cx.
static func block_tower(p: Object, cx: float, fy: float, seed_v: int) -> void:
	p.shadow(cx, fy, 12, 0.45)
	var widths: Array[float] = [20.0, 16.0, 18.0, 12.0, 14.0, 8.0]
	var y := fy
	for i: int in widths.size():
		var bw := widths[i]
		p.item(cx - bw * 0.5 + (i % 2) * 2 - 1, y - 8, bw, 8, Color(TOYS[(i + seed_v) % TOYS.size()]), 0.0)
		y -= 8.0


## A rocking horse centred on cx: rockers, a body, a head and a mane.
static func rocking_horse(p: Object, cx: float, fy: float) -> void:
	p.shadow(cx, fy, 14, 0.45)
	p.R(cx - 14, fy - 2, 28, 2, Color("8a5f3a"))
	p.R(cx - 15, fy - 3, 3, 1, Color("8a5f3a"))
	p.R(cx + 12, fy - 3, 3, 1, Color("8a5f3a"))
	p.R(cx - 8, fy - 12, 2, 10, Color("5a3a28"))
	p.R(cx + 6, fy - 12, 2, 10, Color("5a3a28"))
	p.item(cx - 10, fy - 22, 20, 11, Color("d8b078"), 3.0)
	p.item(cx + 7, fy - 32, 8, 12, Color("d8b078"), 2.0)
	p.R(cx + 8, fy - 30, 2, 2, Color("1a2030"))
	p.R(cx + 5, fy - 33, 3, 12, Color("c8453c"))
	p.R(cx - 13, fy - 20, 3, 8, Color("c8453c"))
	p.item(cx - 4, fy - 25, 8, 3, Color("3a6aa8"), 0.0, false)


## A bike wheel centred on (cx, cy): a dark tyre, a pale rim, four spokes and a hub (#525).
static func bike_wheel(p: Object, cx: float, cy: float, r: float) -> void:
	p.ell(cx, cy, r, r, Color("1a1a22"))
	p.ell(cx, cy, r - 2, r - 2, Color("c8ccd4"))
	p.ell(cx, cy, r - 3, r - 3, Color("e8e2d0"))
	var spoke := Color("6a6a76")
	var reach := r - 3.0
	p.ln(Vector2(cx - reach, cy), Vector2(cx + reach, cy), spoke)
	p.ln(Vector2(cx, cy - reach), Vector2(cx, cy + reach), spoke)
	p.ln(Vector2(cx - reach * 0.7, cy - reach * 0.7), Vector2(cx + reach * 0.7, cy + reach * 0.7), spoke)
	p.ln(Vector2(cx - reach * 0.7, cy + reach * 0.7), Vector2(cx + reach * 0.7, cy - reach * 0.7), spoke)
	p.ell(cx, cy, 2, 2, Color("3a3a46"))
	p.R(cx - 1, cy - 1, 2, 2, Color("e8b830"))


## A wall-hung bike: two spoked wheels and a frame, left edge x, top y.
static func hung_bike(p: Object, x: float, y: float, c: Color) -> void:
	for wx: float in [x + 6.0, x + 26.0]:
		bike_wheel(p, wx, y + 12.0, 7.0)
	p.R(x + 6, y + 11, 10, 2, c)
	p.R(x + 15, y + 5, 2, 7, c)
	p.R(x + 15, y + 5, 11, 2, c)
	p.R(x + 25, y + 5, 2, 8, c)
	p.R(x + 13, y + 3, 6, 2, Color("2a2f3c"))
	p.R(x + 24, y + 2, 5, 2, Color("2a2f3c"))


## A row of wall-hung bikes over x..x+w from y, each its own colour.
static func bike_wall(p: Object, x: float, y: float, w: float, seed_v: int) -> void:
	p.R(x, y - 2, w, 2, Color("5a5a66"))
	for i: int in maxi(int(w / 36.0), 1):
		hung_bike(p, x + 2.0 + i * 36.0, y, Color(TOYS[(i + seed_v) % TOYS.size()]))


## A bike repair stand centred on cx: a post and clamp with a bike held up and a tool tray.
static func repair_stand(p: Object, cx: float, fy: float, seed_v: int) -> void:
	p.shadow(cx, fy, 16, 0.5)
	p.R(cx - 8, fy - 2, 16, 2, Color("3a4052"))
	p.R(cx - 1, fy - 34, 2, 32, Color("8a94a4"))
	p.R(cx - 4, fy - 36, 8, 3, Color("c8453c"))
	var c := Color(TOYS[seed_v % TOYS.size()])
	p.R(cx - 12, fy - 34, 24, 2, c)
	p.R(cx - 12, fy - 34, 2, 10, c)
	p.R(cx + 10, fy - 34, 2, 10, c)
	bike_wheel(p, cx - 11, fy - 20, 6.0)
	bike_wheel(p, cx + 11, fy - 20, 6.0)
	p.item(cx + 14, fy - 14, 10, 3, Color("a87a4c"), 0.0, false)


## A stack of n tyres centred on cx: each a rounded dark ring with a pale hub hole and a tread highlight (#525).
static func tyre_stack(p: Object, cx: float, fy: float, n: int) -> void:
	p.shadow(cx, fy, 13, 0.45)
	for i: int in n:
		var cy := fy - 5.0 - i * 7.0
		p.ell(cx, cy, 11, 5, Color("1a1a22"))
		p.ell(cx, cy - 1, 10, 4, Color("3a3a46"))
		p.ell(cx, cy - 1, 5, 2, Color("c8ccd4"))  # the open middle, seen from a little above
		p.ell(cx, cy - 1, 3, 1, Color("1a1a22"))
		p.R(cx - 8, cy + 1, 3, 1, Color("6a6a76"))  # a glint on the tread
## A stack of pet cages centred on cx, two tiers, each with a little animal behind the bars.
static func cage_stack(p: Object, cx: float, fy: float, w: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - 10, w, 10, Color("5a5a66"), 1.0)
	for t: int in 2:
		var ty := fy - 12.0 - t * 18.0
		p.item(cx - w * 0.5, ty - 16, w, 16, Color("a4acb8"), 1.0)
		p.R(cx - w * 0.5 + 2, ty - 14, w - 4, 12, Color("d8d0b0"))
		var pet := Color(["c89a62", "f4f0e6", "8a6a4a"][(t + seed_v) % 3])
		p.ell(cx - w * 0.5 + 8 + ((t + seed_v) % 2) * 6, ty - 6, 4, 3, pet)
		p.R(cx - w * 0.5 + 6 + ((t + seed_v) % 2) * 6, ty - 10, 2, 3, pet)
		for i: int in maxi(int((w - 4.0) / 4.0), 1):
			p.R(cx - w * 0.5 + 3 + i * 4, ty - 14, 1, 12, Color("5a5a66"))


## A wall of fish tanks: x..x+w, y..y+h, a row of lit tanks each with its own fish.
static func fish_tank_wall(p: Object, x: float, y: float, w: float, h: float, on: bool, seed_v: int) -> void:
	p.item(x, y, w, h, Color("2a3a54"), 1.0)
	var n := maxi(int(w / 20.0), 1)
	var tw := (w - 2.0) / n
	for i: int in n:
		var tx := x + 1.0 + i * tw
		p.R(tx + 1, y + 2, tw - 2, h - 4, Color("2a6a8a"))
		if on:
			p.GR(tx + 1, y + 2, tw - 2, h - 4, Color("4ab0c8"))
		p.R(tx + 1, y + h - 6, tw - 2, 3, Color("d8c890"))
		var fish := Color(TOYS[(i + seed_v) % TOYS.size()])
		p.ell(tx + tw * 0.4, y + h * 0.4 + (i % 2) * 4, 3, 2, fish)
		p.R(tx + tw * 0.4 + 3, y + h * 0.4 + (i % 2) * 4 - 1, 2, 3, fish)
		p.R(tx + 1, y + 2, tw - 2, 1, Color(1, 1, 1, 0.5))
	if on:
		p.glow(x + w * 0.5, y + h * 0.5, w * 0.6, h * 0.8, Color("5ac0d8"), 0.4)


## A food shelf centred on cx: stacked bags and tins in pet-food colours.
static func pet_food_shelf(p: Object, cx: float, fy: float, w: float, h: float, seed_v: int) -> void:
	p.shadow(cx, fy, w * 0.55, 0.5)
	p.item(cx - w * 0.5, fy - h, w, h, Color("8a5f3a"), 1.0)
	p.R(cx - w * 0.5 + 1, fy - h + 1, w - 2, h - 2, Color("5a3a28"))
	var rows := maxi(int(h / 14.0), 1)
	var step := (h - 4.0) / rows
	for r: int in rows:
		var sy := fy - h + 2.0 + r * step
		var gx := cx - w * 0.5 + 3.0
		var k := 0
		while gx + 6.0 < cx + w * 0.5 - 2.0:
			var c := Color(TOYS[(k + r + seed_v) % TOYS.size()])
			if (k + r) % 2 == 0:
				p.item(gx, sy + step - 12, 8, 10, c, 1.0, false)
				p.R(gx + 2, sy + step - 9, 4, 3, Color("f4f0e6"))
				gx += 9.0
			else:
				p.item(gx, sy + step - 8, 6, 6, c, 1.0, false)
				gx += 7.0
			k += 1
		p.R(cx - w * 0.5 + 1, sy + step - 2, w - 2, 2, Color("a87a4c"))
