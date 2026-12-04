class_name ParadeBalloons
extends RefCounted
## The giant character balloons of the Thanksgiving parade (#542): our own five characters, painted once into textures by
## ParadePaint (Classic flat, Detailed shaded in half pixels). Each builder returns {"p": the pen, "anchors": where the ropes tie
## on, in native pixels of the sprite}. Nothing here is random.

const W := 100
const H := 112


static func build(kind: String, detailed: bool, s: int) -> Dictionary:
	var p := ParadePaint.new(W, H, s)
	var anchors := PackedVector2Array()
	match kind:
		"turkey":
			anchors = _turkey(p, detailed)
		"puppy":
			anchors = _puppy(p, detailed)
		"cat":
			anchors = _cat(p, detailed)
		"sun":
			anchors = _sun(p, detailed)
		_:
			anchors = _mascot(p, detailed)
	return {"p": p, "anchors": anchors}


## A gore seam: a darker line down a balloon, curving with the body, for Detailed.
static func _seam(p: ParadePaint, cx: float, top: float, bottom: float, bulge: float, c: Color) -> void:
	var steps := 14
	var prev := Vector2(cx, top)
	for i in range(1, steps + 1):  # a finite count
		var u: float = float(i) / float(steps)
		var q := Vector2(cx + bulge * sin(u * PI), lerpf(top, bottom, u))
		p.line(prev.x, prev.y, q.x, q.y, c, 0.5)
		prev = q


static func _turkey(p: ParadePaint, d: bool) -> PackedVector2Array:
	var feather: Array[Color] = [Color("c4412a"), Color("e8801e"), Color("f2b232"), Color("5c9a3a"), Color("e8801e"), Color("c4412a"), Color("f2b232")]
	for i in feather.size():  # the tail fan behind the body: seven thick feathers on an arc
		var a: float = deg_to_rad(188.0 + float(i) * 22.0)
		var tip := Vector2(40.0 + cos(a) * 36.0, 54.0 + sin(a) * 36.0)
		if d:
			p.line(40, 54, tip.x, tip.y, feather[i].darkened(0.5), 12.0)
		p.line(40, 54, tip.x, tip.y, feather[i], 10.0 if d else 9.0)
		p.ell(tip.x, tip.y, 6, 6, feather[i])
		if d:
			p.ell(tip.x, tip.y, 3.5, 3.5, feather[i].lightened(0.35))
			p.ell(tip.x, tip.y, 1.5, 1.5, Color("3a2a22"))
	p.ball(48, 66, 29, 27, Color("8a5a3a"), d)
	p.ball(50, 72, 18, 17, Color("e6c9a0"), d)  # the belly
	if d:
		for k in 3:
			_seam(p, 30.0 + float(k) * 18.0, 42, 92, 3.0, Color("5a3a24"))
	p.ball(76, 38, 14, 15, Color("a06c44"), d)  # the head
	p.ell(72, 33, 4.5, 5, Color.WHITE)
	p.ell(73.5, 33.5, 2.2, 2.6, Color("1a1a22"))
	p.ell(72.8, 32.6, 0.9, 0.9, Color.WHITE)
	p.poly(PackedVector2Array([Vector2(86, 36), Vector2(98, 41), Vector2(86, 46)]), Color("f2a020"))  # the beak
	if d:
		p.poly(PackedVector2Array([Vector2(86, 40.5), Vector2(97, 41), Vector2(86, 46)]), Color("c47a10"))
	p.ell(84, 50, 3.5, 6, Color("d03030"))  # the wattle
	p.r(66, 20, 22, 5, Color("20202a"))  # a pilgrim hat
	p.r(70, 7, 14, 14, Color("2a2a36"))
	p.r(70, 17, 14, 2.5, Color("f2b232"))
	p.r(75, 16.5, 4, 3.5, Color("e8c860"))
	p.ell(40, 96, 9, 4.5, Color("f2a020"))  # the feet
	p.ell(60, 96, 9, 4.5, Color("f2a020"))
	if d:
		p.r(33, 98, 14, 0.5, Color("c47a10"))
		p.r(53, 98, 14, 0.5, Color("c47a10"))
	return PackedVector2Array([Vector2(34, 94), Vector2(44, 98), Vector2(58, 98), Vector2(68, 94)])


static func _puppy(p: ParadePaint, d: bool) -> PackedVector2Array:
	var fur := Color("d8a468")
	p.ball(24, 78, 7, 5, fur.darkened(0.1), d)  # the wagging tail
	p.ball(50, 78, 22, 24, fur, d)  # the body
	p.ball(26, 38, 10, 19, Color("7a4a2a"), d)  # floppy ears
	p.ball(78, 40, 10, 19, Color("7a4a2a"), d)
	p.ball(52, 38, 28, 25, fur, d)  # the head
	p.ell(36, 28, 6, 4, fur.lightened(0.15))  # a patch over one eye
	p.ball(64, 49, 14, 10, Color("f4e0c0"), d)  # the snout
	p.ell(74, 44, 5.5, 4, Color("20202a"))
	p.ell(72.5, 42.8, 1.4, 1.0, Color("8a8a9a"))
	for ex: float in [46.0, 62.0]:
		p.ell(ex, 31, 6, 6.5, Color.WHITE)
		p.ell(ex + 1.5, 31.5, 3.3, 3.8, Color("2a1a14"))
		p.ell(ex + 0.8, 30, 1.2, 1.2, Color.WHITE)
	p.poly(PackedVector2Array([Vector2(62, 54), Vector2(74, 54), Vector2(70, 66), Vector2(65, 66)]), Color("e8607a"))  # the tongue
	p.line(60, 54, 76, 54, Color("5a2a20"), 1.2)
	p.r(32, 60, 36, 9, Color("c4412a"))  # the scarf: red and white stripes, and the tails
	for k in range(0, 36, 8):
		p.r(32.0 + float(k), 60, 4, 9, Color("f4f0e4"))
	p.r(34, 68, 9, 17, Color("c4412a"))
	p.r(34, 72, 9, 4, Color("f4f0e4"))
	p.r(34, 80, 9, 4, Color("f4f0e4"))
	p.r(34, 85, 9, 2, Color("e8c860"))
	if d:
		p.r(32, 60, 36, 1, Color("e8826a"))
		p.r(32, 68, 36, 1, Color("8a2a1a"))
		_seam(p, 50, 56, 100, 4.0, fur.darkened(0.3))
	p.ball(40, 100, 8, 5, Color("f4e0c0"), d)  # the paws
	p.ball(60, 100, 8, 5, Color("f4e0c0"), d)
	return PackedVector2Array([Vector2(36, 98), Vector2(46, 102), Vector2(60, 102), Vector2(68, 96)])


static func _cat(p: ParadePaint, d: bool) -> PackedVector2Array:
	var suit := Color("e8ecf4")
	p.r(18, 62, 14, 26, Color("8a90a8"))  # the backpack
	if d:
		p.r(18, 62, 14, 1, Color("b8bed4"))
		p.r(20, 70, 10, 2, Color("e8602a"))
	p.ball(50, 84, 23, 22, suit, d)  # the suit
	p.ball(24, 82, 7, 9, suit, d)  # the arms
	p.ball(76, 82, 7, 9, suit, d)
	p.ell(24, 90, 5, 4, Color("c4c8d8"))
	p.ell(76, 90, 5, 4, Color("c4c8d8"))
	p.r(40, 78, 20, 10, Color("4a5a8a"))  # the chest panel
	var lamps: Array[Color] = [Color("e8602a"), Color("5ac86a"), Color("f2d23a")]
	for k in 3:
		p.r(42.0 + float(k) * 6.0, 80, 3, 3, lamps[k])
	p.r(60, 70, 7, 4, Color("d03030"))  # a flag patch
	p.ball(38, 102, 9, 6, Color("3a4a7a"), d)  # the boots
	p.ball(62, 102, 9, 6, Color("3a4a7a"), d)
	p.ball(50, 40, 31, 30, Color("f4f6fa"), d)  # the helmet
	p.ell(50, 41, 25.5, 24.5, Color("a8d4ec"))  # the glass
	p.poly(PackedVector2Array([Vector2(33, 30), Vector2(35, 12), Vector2(46, 26)]), Color("8a8a9a"))  # the cat's ears
	p.poly(PackedVector2Array([Vector2(67, 30), Vector2(65, 12), Vector2(54, 26)]), Color("8a8a9a"))
	p.poly(PackedVector2Array([Vector2(36, 27), Vector2(37, 19), Vector2(43, 26)]), Color("e8a0b0"))
	p.poly(PackedVector2Array([Vector2(64, 27), Vector2(63, 19), Vector2(57, 26)]), Color("e8a0b0"))
	p.ell(50, 42, 21, 18, Color("9a9aaa"))  # the cat's face
	p.ell(50, 46, 12, 9, Color("d4d4e0"))
	for ex: float in [41.0, 59.0]:
		p.ell(ex, 38, 5, 5.5, Color("7ad45a"))
		p.r(ex - 0.6, 33, 1.4, 10, Color("14141c"))
		p.ell(ex - 1.5, 36, 1.2, 1.2, Color.WHITE)
	p.poly(PackedVector2Array([Vector2(47.5, 45), Vector2(52.5, 45), Vector2(50, 48)]), Color("e8607a"))
	p.line(50, 48, 50, 51, Color("3a3a4a"), 0.8)
	p.line(50, 51, 46, 53, Color("3a3a4a"), 0.8)
	p.line(50, 51, 54, 53, Color("3a3a4a"), 0.8)
	for side: float in [-1.0, 1.0]:  # whiskers
		for k in 2:
			p.line(50.0 + side * 6.0, 47.0 + float(k) * 2.0, 50.0 + side * 18.0, 44.0 + float(k) * 5.0, Color("f0f0f8"), 0.7)
	p.ell(36, 28, 7, 3.5, Color.WHITE)  # a glare on the glass
	if d:
		p.ell(32, 33, 2.5, 1.5, Color.WHITE)
	return PackedVector2Array([Vector2(36, 104), Vector2(44, 108), Vector2(58, 108), Vector2(66, 104)])


static func _sun(p: ParadePaint, d: bool) -> PackedVector2Array:
	for i in 12:  # twelve rays, alternating orange and gold
		var a: float = deg_to_rad(float(i) * 30.0)
		var b: float = deg_to_rad(float(i) * 30.0 + 11.0)
		var c: float = deg_to_rad(float(i) * 30.0 - 11.0)
		var tip := Vector2(50.0 + cos(a) * 50.0, 52.0 + sin(a) * 50.0)
		var l := Vector2(50.0 + cos(b) * 30.0, 52.0 + sin(b) * 30.0)
		var r := Vector2(50.0 + cos(c) * 30.0, 52.0 + sin(c) * 30.0)
		var col: Color = Color("f08a1e") if i % 2 == 0 else Color("ffc42a")
		p.poly(PackedVector2Array([l, tip, r]), col)
		if d:
			p.poly(PackedVector2Array([l.lerp(tip, 0.25), tip.lerp(l, 0.2), r.lerp(tip, 0.25)]), col.lightened(0.25))
	p.ball(50, 52, 32, 32, Color("ffd23a"), d)
	for ex: float in [39.0, 61.0]:
		p.ell(ex, 46, 4.5, 6, Color("2a1a14"))
		p.ell(ex - 1.2, 44, 1.5, 1.8, Color.WHITE)
	p.ell(32, 58, 6, 4, Color("ff9a6a"))  # cheeks
	p.ell(68, 58, 6, 4, Color("ff9a6a"))
	for i in 15:  # the smile, a curve of short strokes
		var u: float = float(i) / 14.0
		var x: float = lerpf(36.0, 64.0, u)
		var y: float = 60.0 + 9.0 * sin(u * PI)
		p.r(x - 1.2, y - 1.2, 2.6, 2.6, Color("7a2a1a"))
	p.r(40, 62, 2.5, 3, Color("7a2a1a"))
	p.r(58, 62, 2.5, 3, Color("7a2a1a"))
	if d:
		_seam(p, 50, 22, 82, 8.0, Color("c8981a"))
		_seam(p, 50, 22, 82, -8.0, Color("c8981a"))
	return PackedVector2Array([Vector2(34, 82), Vector2(46, 86), Vector2(56, 86), Vector2(68, 82)])


## Towie, the mascot of a tower that sponsors a float: a smiling skyscraper with lit windows, a waving arm and an antenna.
static func _mascot(p: ParadePaint, d: bool) -> PackedVector2Array:
	var body := Color("4a9ac8")
	p.r(49, 4, 2, 14, Color("5a6078"))  # the antenna
	p.ell(50, 4, 3.5, 3.5, Color("e83a3a"))
	p.ball(24, 70, 6, 10, body, d)  # the arms
	p.ball(76, 54, 6, 12, body, d)
	p.ell(76, 44, 5, 4, Color("f4f0e4"))
	p.ball(50, 56, 25, 44, body, d)  # the tower, rounded
	p.r(26, 24, 48, 66, body)
	p.ball(50, 24, 24, 10, body.lightened(0.1), d)
	for row in 5:  # the windows, lit
		for col in 3:
			var lit: bool = (row * 3 + col) % 4 != 1
			p.r(31.0 + float(col) * 14.0, 54.0 + float(row) * 9.0, 9, 6, Color("ffe08a") if lit else Color("7ab0d0"))
	for ex: float in [41.0, 59.0]:  # the face in the top floors
		p.ell(ex, 34, 5.5, 6.5, Color.WHITE)
		p.ell(ex + 1.2, 35, 3, 3.6, Color("1a1a24"))
		p.ell(ex, 33, 1.1, 1.3, Color.WHITE)
	for i in 11:
		var u: float = float(i) / 10.0
		p.r(lerpf(40.0, 60.0, u) - 1.2, 44.0 + 5.0 * sin(u * PI) - 1.2, 2.6, 2.6, Color("1a2a4a"))
	p.ball(40, 106, 9, 5, Color("2a4a8a"), d)
	p.ball(60, 106, 9, 5, Color("2a4a8a"), d)
	if d:
		_seam(p, 50, 18, 100, 5.0, body.darkened(0.3))
	return PackedVector2Array([Vector2(36, 100), Vector2(44, 106), Vector2(58, 106), Vector2(66, 100)])
