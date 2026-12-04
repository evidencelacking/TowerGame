extends RefCounted
## The lobby as the heart of the building (#560), Detailed: furniture and wall fittings for every part of the tower
## that exists (LobbyContent): a hotel key rack, bell and luggage cart, condo mailboxes and a doorman, an office
## turnstile gate with a guard desk, a lift bank with its directory, a tenant directory board and hanging shop
## signs, a first-aid cabinet, a what's-on poster, framed art, a runner rug and a chandelier. Everything is placed
## by layout(), a pure function of the lobby width and the content flags, so painting one slice of a wide lobby
## paints its share of the one picture. Mock-up pixels in the room's frame, as in detail_scenes.gd.

const Content := preload("res://scripts/view/lobby_content.gd")

const WARM := Color("ffcf8a")
const BRASS := Color("c9a85c")
const WALNUT := Color("6a4430")
const NAVY := Color("2a3550")
const STEEL := Color("a9b3c0")
const ROW_COLOURS: Array = [
	[Content.HOTEL, "b05a9a"], [Content.CONDO, "5ab07a"], [Content.OFFICE, "5a8ad0"], [Content.SHOP, "e0a050"],
	[Content.FOOD, "d8584a"], [Content.MEDICAL, "4cc8b0"], [Content.FUN, "a080e0"], [Content.PARKING, "9a9aa8"],
]
const DESK_HALF := 40.0  ## The reception desk stands from the centre this far each way.
const SOFA_CLEAR := 8.0
const GAP := 8.0  ## Wall between two fittings.
const MAX_FITTINGS := 64  ## A bound on the fittings of one hall: a very wide lobby stops here.


## What stands where: [kind, x, width, 1 when it stands on the floor]. Left of the desk (mailboxes, art, posters),
## right of it (lift bank, turnstiles, luggage, cabinet), and the tenant directory at the left wall. The sequences
## repeat to fill a long lobby, so a wide hall is dressed all along, not just at its middle.
static func layout(w: float, bits: int) -> Array:
	var out: Array = []
	if w < 200.0:
		return out
	var cx: float = floorf(w * 0.5)
	out.append(["board", 14.0, 46.0, 0])
	var right_end: float = w - 60.0 if w >= 300.0 else w - 14.0
	var rounds: int = 1 if w < 900.0 else 3
	var left: Array = []
	if bits & Content.CONDO:
		left.append("mail")
	left.append("art")
	if bits & Content.FUN:
		left.append("poster")
	if bits & (Content.SHOP | Content.FOOD):
		left.append("blades")
	var right: Array = ["lifts"]
	if bits & Content.OFFICE:
		right.append("gates")
	right.append("art")
	if bits & Content.HOTEL:
		right.append("cart")
	if bits & Content.MEDICAL:
		right.append("cabinet")
	if bits & (Content.SHOP | Content.FOOD):
		right.append("blades")
	_fill(out, left, cx - DESK_HALF - GAP, 70.0 + GAP, -1, rounds)
	_fill(out, right, cx + DESK_HALF + GAP, right_end, 1, rounds)
	return out


## Places the kinds in order outward from `from` towards `to` (dir -1 leftwards, 1 rightwards), repeating the
## sequence, each in the widest size that fits. Ends when two full rounds in a row place nothing, or at the cap.
static func _fill(out: Array, kinds: Array, from: float, to: float, dir: int, rounds: int) -> void:
	var x: float = from
	var i: int = 0
	var misses: int = 0
	var placed: int = 0
	while misses < kinds.size() and placed < MAX_FITTINGS and i < kinds.size() * rounds:
		var kind: String = kinds[i % kinds.size()]
		i += 1
		var chosen: float = 0.0
		for s: float in _sizes(kind):
			var end: float = x + s * float(dir)
			if (dir > 0 and end <= to) or (dir < 0 and end >= to):
				chosen = s
				break
		if chosen == 0.0:
			misses += 1  # does not fit here: a narrower kind later in the sequence may
			continue
		misses = 0
		placed += 1
		var floored: int = 1 if kind in ["gates", "cart", "mail"] else 0
		out.append([kind, x if dir > 0 else x - chosen, chosen, floored])
		x += (chosen + GAP) * float(dir)


## Wide and narrow widths of a fitting, widest first.
static func _sizes(kind: String) -> Array:
	match kind:
		"mail": return [130.0, 84.0]
		"art": return [30.0]
		"poster": return [22.0]
		"blades": return [60.0, 30.0]
		"lifts": return [60.0, 46.0]
		"gates": return [88.0, 46.0]
		"cart": return [40.0]
		"cabinet": return [18.0]
	return [30.0]


## The x ranges the floor fittings take, so no sofa is put on them.
static func floor_taken(items: Array) -> Array:
	var out: Array = []
	for it: Array in items:
		if int(it[3]) == 1:
			out.append(Vector2(float(it[1]) - SOFA_CLEAR, float(it[1]) + float(it[2]) + SOFA_CLEAR))
	return out


## Paints the wall fittings of the lobby: before the columns, so a column stands in front of them.
static func wall(p: Object, w: float, y: float, bits: int, items: Array) -> void:
	var fy: float = y + 58.0
	for it: Array in items:
		var x: float = it[1]
		var wd: float = it[2]
		if x + wd + 6.0 < p.x_from() or x - 6.0 > p.x_to():
			continue
		match String(it[0]):
			"board":
				board(p, x, y, bits, 46.0)
			"mail":
				mailboxes(p, x, y, wd - 22.0)
			"art":
				art(p, x, y, int(x / 7.0))
			"poster":
				poster(p, x, y)
			"blades":
				blades(p, x, y, bits, wd)
			"lifts":
				lifts(p, x, y, fy, wd)
			"cabinet":
				cabinet(p, x, y)
	var cx: float = floorf(w * 0.5)
	if cx + 60.0 >= p.x_from() and cx - 60.0 <= p.x_to():
		_reception_wall(p, cx, y, bits)


## Paints the floor fittings and the dressing over the lobby floor: the rug, the gate, the doorman, the cart.
static func floor_items(p: Object, w: float, y: float, bits: int, items: Array) -> void:
	var fy: float = y + 58.0
	var cx: float = floorf(w * 0.5)
	if w >= 200.0 and cx + 70.0 >= p.x_from() and cx - 70.0 <= p.x_to():
		_rug(p, cx, y)
	for it: Array in items:
		var x: float = it[1]
		var wd: float = it[2]
		if x + wd + 6.0 < p.x_from() or x - 6.0 > p.x_to():
			continue
		match String(it[0]):
			"mail":
				doorman(p, x + wd - 20.0, fy)
			"gates":
				gates(p, x, y, fy, wd, bits)
			"cart":
				cart(p, x, fy)


## The reception's back wall: a chandelier, a clock and, with a hotel, the key rack behind the desk.
static func _reception_wall(p: Object, cx: float, y: float, bits: int) -> void:
	p.R(cx, y + 4, 1, 6, Color("8a7a60"))  # chandelier: chain, ring, arms and bulbs
	p.item(cx - 12, y + 10, 24, 3, BRASS, 1.0)
	for i: int in 5:
		var bx: float = cx - 10.0 + float(i) * 5.0
		p.R(bx, y + 13, 1, 3, BRASS.darkened(0.2))
		p.GR(bx - 1, y + 16, 3, 3, Color("fff2c8"))
	p.glow(cx, y + 17, 70.0, 46.0, WARM, 0.6)
	if bits & Content.HOTEL:
		var kx: float = cx - 52.0
		p.item(kx, y + 24, 104, 22, WALNUT, 1.0)
		for r: int in 2:
			for c: int in 12:
				var hx: float = kx + 3.0 + float(c) * 8.5
				var hy: float = y + 26.0 + float(r) * 10.0
				p.R(hx, hy, 7, 8, WALNUT.darkened(0.45))
				if (c * 5 + r * 3) % 7 != 0:  # a key on its hook in most pigeonholes, a red fob on some
					p.R(hx + 3, hy + 1, 1, 4, BRASS)
					p.R(hx + 2, hy + 5, 3, 2, Color("c0392b") if (c + r) % 3 == 0 else BRASS.lightened(0.15))
		p.item(kx + 30, y + 21, 44, 3, BRASS, 1.0)  # brass plate over the rack
	else:
		p.ell(cx, y + 28, 10, 10, BRASS.darkened(0.2))  # a round clock instead
		p.ell(cx, y + 28, 8, 8, Color("f4efe2"))
		p.R(cx, y + 22, 1, 6, Color("2a2f3c"))
		p.R(cx, y + 28, 4, 1, Color("2a2f3c"))
		p.R(cx - 1, y + 27, 3, 3, BRASS)


## The runner rug from the doors to the desk, red with a gold border.
static func _rug(p: Object, cx: float, y: float) -> void:
	var fy: float = y + 58.0
	p.R(cx - 60, fy - 1, 120, 3, Color("8a2f3a"))
	p.R(cx - 60, fy - 1, 120, 1, BRASS)
	p.R(cx - 60, fy + 1, 120, 1, BRASS.darkened(0.2))
	for i: int in 7:
		p.R(cx - 54.0 + float(i) * 18.0, fy, 8, 1, BRASS.darkened(0.1))


## A tenant directory board: navy with a brass frame and one coloured row for each part of the tower and a
## 'you are here' dot.
static func board(p: Object, x: float, y: float, bits: int, wd: float) -> void:
	var rows: Array = []
	for pair: Array in ROW_COLOURS:
		if bits & int(pair[0]):
			rows.append(Color(pair[1] as String))
	if rows.is_empty():
		rows.append(BRASS)
	var count: int = mini(rows.size(), 6)
	var h: float = 18.0 + float(count) * 5.0
	p.item(x - 2, y + 7, wd + 4, h + 4, BRASS, 2.0)
	p.item(x, y + 9, wd, h, NAVY, 1.0, false)
	p.R(x + 3, y + 12, wd - 6, 3, BRASS)
	p.R(x + 6, y + 13, wd - 12, 1, BRASS.darkened(0.4))
	for i: int in count:
		var ry: float = y + 18.0 + float(i) * 5.0
		var c: Color = rows[i]
		p.GR(x + 4, ry, 3, 3, c)
		p.R(x + 10, ry + 1, 8.0 + floorf(p.hn(i, 31) * (wd - 26.0)), 1, Color("e8d8a0"))
		p.R(x + wd - 10, ry + 1, 6, 1, Color("8a94a8"))
	p.ell(x + wd - 6, y + 9.0 + h - 4.0, 2, 2, Color("ff6a4a"))
	p.glow(x + wd * 0.5, y + 9.0 + h * 0.5, wd * 1.2, h, Color("ffe0a0"), 0.3)


## A wall of brass mailboxes of width wd in a walnut frame, three rows; some have post in the slot.
static func mailboxes(p: Object, x: float, y: float, wd: float) -> void:
	var cols: int = maxi(int((wd - 6.0) / 8.0), 1)
	p.item(x, y + 10, wd, 30, WALNUT, 1.5)
	for r: int in 3:
		for c: int in cols:
			var bx: float = x + 3.0 + float(c) * 8.0
			var by: float = y + 13.0 + float(r) * 9.0
			var shade: Color = BRASS if (c + r) % 2 == 0 else BRASS.darkened(0.08)
			p.R(bx, by, 7, 8, shade.darkened(0.35))
			p.R(bx, by, 6, 7, shade)
			p.R(bx + 1, by + 1, 4, 1, shade.lightened(0.3))
			p.R(bx + 1, by + 3, 4, 1, WALNUT.darkened(0.3))
			p.R(bx + 2, by + 5, 2, 1, Color("2a2f3c"))
			if p.hn(c + 5, r + int(x)) > 0.72:
				p.R(bx + 1, by + 2, 4, 2, Color("f4f0e6"))
	p.item(x + wd * 0.5 - 14.0, y + 6, 28, 3, BRASS, 1.0)


## The doorman: navy coat with gold buttons and a peaked cap behind a walnut lectern.
static func doorman(p: Object, x: float, fy: float) -> void:
	p.shadow(x + 8, fy, 12, 0.5)
	p.item(x + 3, fy - 33, 10, 20, Color("26304a"), 2.0)  # coat
	p.R(x + 7, fy - 31, 2, 14, Color("1a2236"))
	for i: int in 3:
		p.R(x + 6, fy - 30.0 + float(i) * 4.0, 1, 1, BRASS)
		p.R(x + 9, fy - 30.0 + float(i) * 4.0, 1, 1, BRASS)
	p.R(x + 3, fy - 32, 10, 1, BRASS)  # epaulettes
	p.ell(x + 8, fy - 38, 4, 4, Color("e0b896"))
	p.R(x + 4, fy - 42, 8, 3, Color("26304a"))  # cap
	p.R(x + 3, fy - 40, 10, 1, BRASS)
	p.R(x + 6, fy - 38, 1, 1, Color("2a2f3c"))
	p.R(x + 9, fy - 38, 1, 1, Color("2a2f3c"))
	p.item(x - 1, fy - 16, 18, 16, WALNUT, 1.5)  # lectern
	p.item(x - 3, fy - 18, 22, 3, WALNUT.lightened(0.15), 1.0)
	p.R(x + 2, fy - 12, 12, 1, BRASS)
	p.item(x + 11, fy - 21, 4, 3, Color("c0392b"), 1.0, false)  # the parcel bell's red button


## A turnstile gate for the office tenants: steel pedestals with a green go light and a glass flap, the guard
## desk at one end and a navy plate on the wall above.
static func gates(p: Object, x: float, y: float, fy: float, wd: float, bits: int) -> void:
	var n: int = 3 if wd >= 80.0 else 1
	p.item(x, y + 12, wd, 8, NAVY, 1.5)
	p.R(x + 4, y + 14, wd - 8, 1, BRASS)
	p.R(x + 4, y + 17, wd - 8, 1, BRASS.darkened(0.3))
	p.ell(x + wd * 0.5, y + 16, 3, 3, BRASS)
	for i: int in n:
		var gx: float = x + 4.0 + float(i) * 18.0
		p.shadow(gx + 4, fy, 8, 0.45)
		p.item(gx, fy - 18, 8, 18, STEEL, 1.5)
		p.GR(gx + 2, fy - 16, 4, 2, Color("78e08a"))
		p.R(gx + 2, fy - 11, 4, 1, Color("5a6478"))
		p.GR(gx + 8, fy - 14, 8, 1, Color("bfe0f0"))  # the flap, glass
		p.GR(gx + 8, fy - 13, 8, 5, Color(0.75, 0.9, 1.0, 0.35))
		p.glow(gx + 4, fy - 15, 14.0, 10.0, Color("78e08a"), 0.35)
	if wd >= 80.0:
		var dx: float = x + 4.0 + float(n) * 18.0
		p.item(dx, fy - 14, 24, 14, Color("5a6478"), 1.5)  # the guard desk
		p.item(dx + 12, fy - 28, 10, 8, Color("2a3140"), 1.0)
		p.GR(dx + 13, fy - 27, 8, 5, Color("8ad0f0"))
		p.R(dx + 4, fy - 12, 6, 1, Color("e8d098"))
		if bits & Content.SECURITY:  # a tower with a security office has its camera wall too
			p.item(x + wd - 26, y + 24, 24, 14, Color("1a2030"), 1.0)
			for k: int in 4:
				p.GR(x + wd - 24.0 + float(k % 2) * 11.0, y + 26.0 + float(k / 2) * 6.0, 9, 4, Color("5ab87a") if k != 2 else Color("e0a050"))


## A lift bank in the lobby: brass frame, steel doors, indicator lights, call plate and a floor strip over the
## doors. wd 46 is a single door pair.
static func lifts(p: Object, x: float, y: float, fy: float, wd: float) -> void:
	var door: float = (wd - 16.0) * 0.5
	p.item(x - 3, y + 6, wd + 6, fy - y - 6.0, BRASS.darkened(0.15), 2.0)
	p.item(x + 8, y + 16, door, 42, STEEL, 0.0, false)
	p.item(x + 8 + door, y + 16, door, 42, STEEL.darkened(0.06), 0.0, false)
	p.R(x + 7 + door, y + 16, 2, 42, Color("4a5260"))
	p.R(x + 11, y + 20, 1, 34, STEEL.lightened(0.3))
	p.R(x + 11 + door, y + 20, 1, 34, STEEL.lightened(0.3))
	p.R(x + 8 + door * 0.5, y + 10, door + 4.0, 4, Color("20242e"))
	p.GR(x + 10 + door * 0.5, y + 11, 3, 2, Color("ffb050"))
	p.GR(x + 15 + door * 0.5, y + 11, 3, 2, Color("78d890"))
	p.item(x + wd - 6, y + 32, 4, 8, BRASS, 1.0, false)
	p.GR(x + wd - 5, y + 34, 2, 2, Color("ff9a5a"))
	var n: int = mini(int(wd / 6.0), 10)
	p.item(x - 1, y + 7, wd + 2, 2, NAVY, 0.0, false)  # floor strip over the doors
	for i: int in n:
		p.GR(x + 2.0 + float(i) * 6.0, y + 7.5, 4, 1, Color("ffd98a"))
	p.glow(x + wd * 0.5, y + 12, wd * 0.8, 26.0, Color("ffd8a0"), 0.3)


## A framed picture with a picture light: a landscape, a sunset over water or abstract blocks, by `seed_v`.
static func art(p: Object, x: float, y: float, seed_v: int) -> void:
	var v: int = absi(seed_v) % 3
	p.item(x, y + 12, 30, 22, BRASS, 1.5)
	p.R(x + 2, y + 14, 26, 18, Color("f4efe2"))
	match v:
		0:
			p.gradv(x + 3, y + 15, 24, 16, Color("8ec8e8"), Color("e8e4c8"), true)
			p.ell(x + 20, y + 20, 3, 3, Color("ffe08a"))
			p.ell(x + 10, y + 31, 12, 6, Color("5a8a5a"))
			p.ell(x + 22, y + 31, 10, 4, Color("3f6f4a"))
		1:
			p.R(x + 3, y + 15, 24, 16, Color("f0a860"))
			p.R(x + 3, y + 23, 24, 8, Color("3a6a9a"))
			p.ell(x + 15, y + 23, 5, 5, Color("ffe08a"))
			p.R(x + 3, y + 26, 24, 1, Color("5a8ac0"))
			p.R(x + 3, y + 29, 24, 1, Color("2a5a8a"))
		_:
			p.R(x + 3, y + 15, 12, 16, Color("c0392b"))
			p.R(x + 15, y + 15, 12, 8, Color("2a3550"))
			p.R(x + 15, y + 23, 12, 8, Color("e8b458"))
			p.ell(x + 9, y + 23, 3, 3, Color("f4efe2"))
	p.R(x + 8, y + 8, 14, 2, BRASS)  # picture light
	p.GR(x + 10, y + 10, 10, 1, Color("fff2c8"))
	p.glow(x + 15, y + 22, 24.0, 18.0, Color("ffe0a0"), 0.28)


## A what's-on poster for the entertainment rooms: a violet board with a star and a title bar.
static func poster(p: Object, x: float, y: float) -> void:
	p.item(x - 1, y + 9, 24, 34, BRASS.darkened(0.2), 1.0)
	p.R(x + 1, y + 11, 20, 30, Color("3a2a66"))
	p.ell(x + 11, y + 22, 6, 6, Color("ffd24a"))
	p.R(x + 4, y + 22, 14, 1, Color("ffe89a"))
	p.R(x + 10, y + 14, 2, 16, Color("ffe89a"))
	p.GR(x + 3, y + 33, 16, 3, Color("e8586a"))
	p.R(x + 5, y + 38, 12, 1, Color("c8b8f0"))
	p.glow(x + 11, y + 26, 22.0, 24.0, Color("b090ff"), 0.22)


## Hanging blade signs for the shops and eateries: a cup for food, a bag for shops, on chains from the ceiling.
static func blades(p: Object, x: float, y: float, bits: int, wd: float) -> void:
	var kinds: Array = []
	if bits & Content.FOOD:
		kinds.append("cup")
	if bits & Content.SHOP:
		kinds.append("bag")
	var count: int = mini(kinds.size(), 2 if wd >= 60.0 else 1)
	for i: int in count:
		var bx: float = x + 3.0 + float(i) * 30.0
		p.R(bx + 4, y + 4, 1, 7, Color("8a7a60"))
		p.R(bx + 19, y + 4, 1, 7, Color("8a7a60"))
		var food: bool = kinds[i] == "cup"
		p.item(bx, y + 11, 24, 18, Color("d8584a") if food else Color("e0a050"), 2.0)
		p.R(bx + 1, y + 12, 22, 1, Color("ffffff"))
		if food:
			p.R(bx + 8, y + 16, 8, 7, Color("f4efe2"))  # cup and steam
			p.R(bx + 16, y + 17, 2, 4, Color("f4efe2"))
			p.R(bx + 10, y + 13, 1, 2, Color("f4efe2"))
			p.R(bx + 13, y + 13, 1, 2, Color("f4efe2"))
		else:
			p.R(bx + 7, y + 17, 10, 9, Color("f4efe2"))  # shopping bag with handles
			p.R(bx + 9, y + 15, 1, 3, Color("f4efe2"))
			p.R(bx + 14, y + 15, 1, 3, Color("f4efe2"))
		p.glow(bx + 12, y + 20, 20.0, 14.0, Color("ffd8a0"), 0.3)


## A first-aid cabinet on the wall: white with a green cross.
static func cabinet(p: Object, x: float, y: float) -> void:
	p.item(x, y + 20, 14, 16, Color("f4f0e6"), 1.5)
	p.R(x + 6, y + 23, 2, 10, Color("3aa86a"))
	p.R(x + 3, y + 26, 8, 2, Color("3aa86a"))


## The luggage cart for hotel guests: a brass frame on wheels with a stack of cases and a garment bag.
static func cart(p: Object, x: float, fy: float) -> void:
	p.shadow(x + 18, fy, 20, 0.5)
	p.R(x + 1, fy - 34, 1, 32, BRASS)
	p.R(x + 33, fy - 34, 1, 32, BRASS)
	p.R(x, fy - 36, 36, 2, BRASS)
	p.item(x + 2, fy - 8, 32, 3, BRASS, 1.0)
	p.item(x + 4, fy - 20, 16, 12, Color("a8483a"), 2.0)
	p.R(x + 10, fy - 23, 4, 3, Color("6a2a20"))
	p.item(x + 20, fy - 17, 12, 9, Color("3a7a8c"), 2.0)
	p.item(x + 6, fy - 29, 12, 9, Color("c89a62"), 2.0)
	p.R(x + 22, fy - 33, 3, 16, Color("5a6478"))  # the garment bag
	p.ell(x + 7, fy - 2, 3, 3, Color("2a2f3c"))
	p.ell(x + 29, fy - 2, 3, 3, Color("2a2f3c"))


## True when the wall from x0 to x1 of a sky hall is taken by a lift bank (66 wide every 360 from 40) or the floor
## plaque (about 60 wide, centred every 480 from 240).
static func _sky_blocked(x0: float, x1: float) -> bool:
	var bank: float = 40.0 + floorf((x0 - 40.0) / 360.0) * 360.0
	if x0 < bank + 76.0 and x1 > bank - 6.0:
		return true
	var next_bank: float = bank + 360.0
	if x1 > next_bank - 6.0:
		return true
	var plaque: float = 240.0 + roundf((x0 - 240.0) / 480.0) * 480.0
	return x0 < plaque + 34.0 and x1 > plaque - 34.0


## The sky lobby's share: along the wall, wherever the lift banks and the floor plaque leave room, a directory
## board and then one small fitting for each part of the tower that exists, repeating, so the transfer hall shows
## what the building holds. Placed by a left-to-right scan, so a slice paints only what falls in its range.
static func sky(p: Object, w: float, y: float, bits: int) -> void:
	var fittings: Array = ["board"]
	if bits & Content.CONDO:
		fittings.append("mail")
	if bits & Content.HOTEL:
		fittings.append("keys")
	fittings.append("art")
	if bits & (Content.SHOP | Content.FOOD):
		fittings.append("blades")
	if bits & Content.MEDICAL:
		fittings.append("cabinet")
	var x: float = 122.0
	var i: int = 0
	var steps: int = 0
	while x < w - 50.0 and steps < 600:
		steps += 1
		var kind: String = fittings[i % fittings.size()]
		var wd: float = 38.0 if kind in ["board", "mail", "keys"] else 30.0
		if _sky_blocked(x, x + wd):
			x += 8.0
			continue
		i += 1
		var here: float = x
		x += wd + 20.0
		if here + wd < p.x_from() or here > p.x_to():
			continue
		match kind:
			"board":
				board(p, here, y, bits, 36.0)
			"mail":
				mailboxes(p, here, y, 40.0)
			"keys":
				p.item(here, y + 14, 38, 22, WALNUT, 1.0)
				for r: int in 2:
					for c: int in 4:
						p.R(here + 3.0 + float(c) * 9.0, y + 17.0 + float(r) * 9.0, 7, 7, WALNUT.darkened(0.45))
						p.R(here + 6.0 + float(c) * 9.0, y + 18.0 + float(r) * 9.0, 1, 4, BRASS)
				p.item(here + 10, y + 10, 18, 3, BRASS, 1.0)
			"blades":
				blades(p, here, y, bits, 30.0)
			"cabinet":
				cabinet(p, here + 8.0, y)
			_:
				art(p, here, y, i)


## A floor-1 shop or eatery drawn as a storefront of the lobby (#560): over the shop's own interior it lays the
## lobby's floor tiles straight in (phase-matched to the lobby's, `origin` being the lobby's left edge in this
## room's frame), lobby columns for piers, a lintel with a lit sign in the shop's colour, a glass front with a
## door opening, and warm light spilling onto the floor. Never a standalone box.
static func storefront(p: Object, kind: String, w: float, y: float, origin: float, hue: Color, id: int) -> void:
	var fy: float = y + 58.0
	var floor_c := Color("e8e2d8")
	var floor_alt := Color("b0aaa8")
	var phase: float = fposmod(origin, 48.0) - 48.0
	p.R(0, y + 56, w, 4, floor_c)
	var run: Vector2i = p.repeats(phase, 12.0, int(ceil((w - phase) / 12.0)), 12.0)
	for k: int in range(run.x, run.y):
		p.R(phase + float(k) * 12.0 + 5.0, y + 56, 6, 4, floor_alt)
	p.R(0, y + 56, w, 1, floor_c.lightened(0.25))
	run = p.repeats(phase, 16.0, int(ceil((w - phase) / 16.0)), 16.0)
	for j: int in range(run.x, run.y):
		if j % 2 == 0:
			p.R(phase + float(j) * 16.0, y + 58, 8, 2, Color("9a948f"))
	var door_w: float = 22.0 if w >= 90.0 else 16.0
	var door_x: float = floorf((w - door_w) * 0.5)
	# glass front: a faint blue sheen with a few bright streaks, a mullion each side of the door
	p.GR(6, y + 14, w - 12, 42, Color(0.82, 0.93, 1.0, 0.08))
	var streaks: Vector2i = p.repeats(10.0, 38.0, int(w / 38.0), 14.0)
	for s: int in range(streaks.x, streaks.y):
		var sx: float = 10.0 + float(s) * 38.0
		if sx > door_x - 12.0 and sx < door_x + door_w:
			continue
		p.GR(sx, y + 18, 3, 30, Color(1, 1, 1, 0.10))
		p.GR(sx + 5, y + 18, 1, 30, Color(1, 1, 1, 0.14))
	p.R(6, y + 53, w - 12, 3, Color("c9a85c").darkened(0.1))  # brass kick rail along the glass
	p.R(6, y + 53, w - 12, 1, Color("c9a85c").lightened(0.2))
	p.R(door_x - 2, y + 13, 2, 43, Color("c9a85c"))  # the door opening: posts, a transom and the lobby floor running in
	p.R(door_x + door_w, y + 13, 2, 43, Color("c9a85c"))
	p.R(door_x - 2, y + 13, door_w + 4, 3, Color("c9a85c"))
	p.GR(door_x, y + 16, door_w, 4, Color(0.82, 0.93, 1.0, 0.22))
	p.R(door_x, y + 53, door_w, 3, floor_c)  # the opening has no rail
	p.R(door_x, y + 55, door_w, 1, Color("c9a85c"))  # a brass threshold
	# lintel and sign: the lobby's cornice over the shopfront with a lit sign board in the shop's colour
	var sign_c: Color = hue.darkened(0.25)
	p.R(0, y + 3, w, 12, Color("eadfc8"))
	p.R(0, y + 3, w, 1, Color("c9a85c"))
	p.R(0, y + 14, w, 1, Color("c9a85c").darkened(0.3))
	var sw: float = minf(w - 24.0, 110.0)
	var sx0: float = floorf((w - sw) * 0.5)
	p.item(sx0, y + 5, sw, 8, sign_c, 1.5)
	p.GR(sx0 + 1, y + 6, sw - 2, 1, sign_c.lightened(0.5))
	var cream := Color("fff0c8")
	var kind_icon: int = 0 if kind in ["retail", "grocery"] else (1 if kind in ["restaurant", "fine_dining", "sushi", "bar"] else 2)
	var ix: float = sx0 + 4.0
	match kind_icon:
		0:  # a shopping bag
			p.GR(ix, y + 8, 5, 4, cream)
			p.GR(ix + 1, y + 7, 1, 1, cream)
			p.GR(ix + 3, y + 7, 1, 1, cream)
		1:  # a knife and fork
			p.GR(ix, y + 7, 1, 5, cream)
			p.GR(ix + 2, y + 7, 1, 5, cream)
			p.GR(ix + 4, y + 7, 1, 5, cream)
		_:  # a cup
			p.GR(ix, y + 8, 4, 4, cream)
			p.GR(ix + 4, y + 9, 1, 2, cream)
			p.GR(ix + 1, y + 7, 1, 1, cream)
	var bars: float = 8.0
	var bi: int = 0
	while bars < sw - 10.0 and bi < 4:  # the name, as lit letter blocks
		var bw: float = 3.0 + floorf(p.hn(id + bi, 17) * 8.0)
		p.GR(sx0 + bars + 4.0, y + 8, minf(bw, sw - bars - 8.0), 4, cream)
		bars += bw + 3.0
		bi += 1
	p.glow(sx0 + sw * 0.5, y + 9, sw * 0.8, 18.0, hue.lightened(0.3), 0.5)
	# piers: the lobby's columns at each end of the frontage
	for px: float in [0.0, w - 6.0]:
		p.item(px, y + 4, 6, 52, Color("d8c8a4"), 1.0, false)
		p.R(px - 1, y + 4, 8, 3, Color("c9a85c"))
		p.R(px - 1, y + 53, 8, 3, Color("c9a85c"))
		p.R(px + 4, y + 8, 1, 44, Color("f0e4c4"))
	p.glow(door_x + door_w * 0.5, fy - 2, door_w * 2.0 + 20.0, 16.0, WARM, 0.5)  # light spilling out of the door
