class_name ParadeFloats
extends RefCounted
## The floats of the Thanksgiving parade (#542), painted once into textures by ParadePaint: a turkey float (its head and tail
## are separate pieces so the layer can bob the one and fan the other), a harvest wagon and tractor, a clown car and its clowns,
## the sponsored tower float with a miniature of the player's tower, and the closing sleigh with its two reindeer. Our own designs.
## Every builder takes the pen and the style flag and returns nothing; sizes are in the table SIZES. Nothing here is random.

## Native sizes of the sprites, [width, height]: feet are at the bottom edge.
const SIZES: Dictionary = {
	"turkey_base": [160, 58], "turkey_body": [64, 48], "turkey_head": [28, 34], "turkey_tail": [64, 60],
	"wagon": [104, 50], "tractor": [70, 46], "wheel_big": [24, 24], "wheel": [14, 14],
	"clown_car": [60, 34], "clown_door": [12, 14], "clown": [12, 22], "honk": [26, 12],
	"tower_base": [176, 62], "sleigh": [208, 84], "reindeer_a": [44, 40], "reindeer_b": [44, 40],
	"moto": [34, 22], "grandstand": [150, 62], "banner": [168, 18],
}

const SKIRT: Array[Color] = [Color("c4412a"), Color("e8801e"), Color("f2b232"), Color("8a5a2a")]
const ORANGE := Color("e8801e")
const GREEN := Color("5c8a3a")
const WOOD := Color("9a6a3a")
const CREAM := Color("f4e6c4")


static func build(sprite: String, p: ParadePaint, d: bool) -> void:
	match sprite:
		"turkey_base": _turkey_base(p, d)
		"turkey_body": _turkey_body(p, d)
		"turkey_head": _turkey_head(p, d)
		"turkey_tail": _turkey_tail(p, d)
		"wagon": _wagon(p, d)
		"tractor": _tractor(p, d)
		"wheel_big": _wheel(p, d, 12.0, Color("c4412a"))
		"wheel": _wheel(p, d, 7.0, Color("2a2a32"))
		"clown_car": _clown_car(p, d)
		"clown_door": _clown_door(p, d)
		"clown": _clown(p, d)
		"honk": _honk(p, d)
		"tower_base": _tower_base(p, d)
		"sleigh": _sleigh(p, d)
		"reindeer_a": _reindeer(p, d, 0)
		"reindeer_b": _reindeer(p, d, 1)
		"moto": _moto(p, d)
		"grandstand": _grandstand(p, d)
		"banner": _banner(p, d)


## A skirted float deck: striped skirt with a fringe, a cream deck edge and a garland of leaves along it.
static func _skirt(p: ParadePaint, x0: float, x1: float, top: float, bottom: float, palette: Array[Color], d: bool) -> void:
	var n := int((x1 - x0) / 6.0)
	for i in n:  # a finite count
		var c: Color = palette[i % palette.size()]
		p.r(x0 + float(i) * 6.0, top, 6, bottom - top, c)
		if d:
			p.r(x0 + float(i) * 6.0, top, 0.5, bottom - top, c.darkened(0.25))
			p.r(x0 + float(i) * 6.0 + 5.0, top, 1, bottom - top, c.lightened(0.15))
		p.r(x0 + float(i) * 6.0 + 1.0, bottom, 4, 2.5, c.darkened(0.12))  # the fringe
		p.r(x0 + float(i) * 6.0 + 2.0, bottom + 2.0, 2, 1.5, c.darkened(0.2))
	p.r(x0 - 2, top - 4, x1 - x0 + 4, 4, CREAM)
	if d:
		p.r(x0 - 2, top - 4, x1 - x0 + 4, 0.5, Color.WHITE)
		p.r(x0 - 2, top - 0.5, x1 - x0 + 4, 0.5, CREAM.darkened(0.3))
	var leaf: Array[Color] = [Color("c4412a"), Color("e8801e"), Color("f2b232"), Color("8a6a2a")]
	var k := 0
	var x := x0 - 2.0
	while x < x1 + 2.0:  # a garland of leaves along the deck edge (x grows by 6 each pass)
		p.ell(x + 3.0, top - 5.0, 3.5, 2.2, leaf[k % leaf.size()])
		k += 1
		x += 6.0


static func _turkey_base(p: ParadePaint, d: bool) -> void:
	p.r(10, 51, 140, 3, Color("2a2a32"))
	_skirt(p, 8, 152, 30, 49, SKIRT, d)
	for wx: float in [30.0, 128.0]:  # wheels showing under the fringe
		p.ell(wx, 53, 6, 5, Color("2a2a32"))
		p.ell(wx, 53, 2.5, 2.2, Color("8a8a9a"))
	p.r(62, 36, 36, 9, Color("2a1a14"))  # a name plaque
	p.r(63, 37, 34, 7, Color("e8c860"))
	p.text("GOBBLE", 65, 38.5, 1, Color("5a2a14"))
	for hx: float in [14.0, 128.0]:  # hay bales at the ends of the deck
		p.r(hx, 14, 18, 12, Color("d8b04a"))
		p.r(hx, 18, 18, 1, Color("8a6a2a"))
		p.r(hx, 22, 18, 1, Color("8a6a2a"))
		p.r(hx + 5, 14, 1, 12, Color("8a6a2a"))
		p.r(hx + 12, 14, 1, 12, Color("8a6a2a"))
	for k in 5:  # a heap of pumpkins
		var px: float = 28.0 + float(k) * 8.0 if k < 3 else 100.0 + float(k - 3) * 9.0
		var lift: float = float(k % 2) * 3.0
		p.ball(px, 20.0 - lift, 6.5, 5.5, ORANGE, d)
		p.r(px - 0.5, 13.0 - lift, 1.5, 2.5, GREEN)
		if d:
			p.line(px, 15.5 - lift, px, 24.0 - lift, ORANGE.darkened(0.3), 0.5)


static func _turkey_body(p: ParadePaint, d: bool) -> void:
	p.ball(32, 26, 28, 20, Color("8a5a3a"), d)
	p.ball(38, 30, 16, 13, Color("e6c9a0"), d)
	p.r(24, 42, 3, 6, Color("f2a020"))
	p.r(40, 42, 3, 6, Color("f2a020"))
	p.r(20, 47, 9, 1.5, Color("f2a020"))
	p.r(36, 47, 9, 1.5, Color("f2a020"))
	if d:
		for k in 3:
			p.line(10.0 + float(k) * 6.0, 18, 14.0 + float(k) * 7.0, 36, Color("6a4228"), 0.5)


static func _turkey_head(p: ParadePaint, d: bool) -> void:
	p.r(8, 18, 8, 14, Color("a06c44"))  # the neck
	p.ball(12, 12, 9, 10, Color("a06c44"), d)
	p.ell(10, 9, 3, 3.4, Color.WHITE)
	p.ell(11, 9.4, 1.5, 1.8, Color("1a1a22"))
	p.poly(PackedVector2Array([Vector2(18, 8), Vector2(28, 12), Vector2(18, 16)]), Color("f2a020"))
	p.ell(17, 19, 2.6, 4.5, Color("d03030"))
	p.r(5, 2, 14, 3, Color("20202a"))
	p.r(8, 0, 8, 3, Color("2a2a36"))
	p.r(8, 2.2, 8, 1, Color("f2b232"))


static func _turkey_tail(p: ParadePaint, d: bool) -> void:
	var feather: Array[Color] = [Color("c4412a"), Color("e8801e"), Color("f2b232"), Color("5c9a3a"), Color("f2b232"), Color("e8801e"), Color("c4412a")]
	for i in feather.size():
		var a: float = deg_to_rad(188.0 + float(i) * 24.0)
		var tip := Vector2(54.0 + cos(a) * 46.0, 52.0 + sin(a) * 46.0)
		if d:
			p.line(54, 52, tip.x, tip.y, feather[i].darkened(0.5), 11.0)
		p.line(54, 52, tip.x, tip.y, feather[i], 9.5 if d else 9.0)
		p.ell(tip.x, tip.y, 5.6, 5.6, feather[i])
		p.ell(tip.x, tip.y, 2.8, 2.8, feather[i].lightened(0.4))
		p.ell(tip.x, tip.y, 1.1, 1.1, Color("3a2a22"))


static func _wheel(p: ParadePaint, d: bool, radius: float, hub: Color) -> void:
	var c := radius
	p.ell(c, c, radius, radius, Color("1a1a22"))
	p.ell(c, c, radius - 2.0, radius - 2.0, Color("c8b898") if radius > 8 else Color("4a4a58"))
	p.ell(c, c, radius - 3.5, radius - 3.5, Color("2a2a32") if radius <= 8 else Color("1a1a22"))
	for i in 6:  # spokes
		var a: float = float(i) * PI / 3.0
		p.line(c, c, c + cos(a) * (radius - 2.5), c + sin(a) * (radius - 2.5), Color("c8b898") if radius > 8 else Color("8a8a9a"), 1.0 if radius <= 8 else 1.5)
	p.ell(c, c, maxf(radius * 0.28, 1.5), maxf(radius * 0.28, 1.5), hub)
	if d:
		p.ell(c - 0.3, c - 0.3, maxf(radius * 0.12, 0.6), maxf(radius * 0.12, 0.6), Color.WHITE)


static func _wagon(p: ParadePaint, d: bool) -> void:
	p.r(4, 22, 96, 14, WOOD)  # the bed
	for i in 8:
		p.r(5.0 + float(i) * 12.0, 22, 0.8, 14, WOOD.darkened(0.3))
	p.r(2, 20, 100, 3, WOOD.lightened(0.12))
	p.r(2, 36, 100, 2, WOOD.darkened(0.35))
	p.r(1, 12, 3, 24, WOOD.darkened(0.1))  # rails at both ends
	p.r(100, 12, 3, 24, WOOD.darkened(0.1))
	for hx: float in [6.0, 70.0]:  # hay bales
		p.r(hx, 8, 20, 13, Color("d8b04a"))
		p.r(hx, 12, 20, 1, Color("8a6a2a"))
		p.r(hx, 17, 20, 1, Color("8a6a2a"))
		p.r(hx + 6, 8, 1, 13, Color("8a6a2a"))
		p.r(hx + 14, 8, 1, 13, Color("8a6a2a"))
	for k in 9:  # the pumpkin pile
		var px: float = 28.0 + float(k % 5) * 9.0 + (4.5 if k >= 5 else 0.0)
		var py: float = 16.0 - (7.0 if k >= 5 else 0.0)
		p.ball(px, py, 6.0, 5.0, ORANGE if k % 3 != 1 else Color("f09a2a"), d)
		p.r(px - 0.5, py - 7.0, 1.5, 2.5, GREEN)
	for i in 3:  # corn stalks
		p.r(88.0 + float(i) * 3.0, 0, 1.5, 22, Color("d8c060"))
		p.poly(PackedVector2Array([Vector2(89.0 + float(i) * 3.0, 6), Vector2(94.0 + float(i) * 3.0, 3), Vector2(90.0 + float(i) * 3.0, 10)]), GREEN)
		p.r(87.0 + float(i) * 3.0, 3, 3.5, 5, Color("e8c040"))
	p.r(46, 2, 6, 14, Color("6a4a2a"))  # a scarecrow among the pumpkins
	p.r(40, 6, 18, 2, Color("6a4a2a"))
	p.ell(49, 1.5, 3.5, 3.5, Color("e8c8a0"))
	p.r(44, 0, 10, 2, Color("d8b04a"))
	p.r(46.5, 0, 5, 1, Color("d8b04a"))
	p.r(0, 36, 6, 3, Color("4a3a2a"))  # the axle brackets
	p.r(98, 36, 6, 3, Color("4a3a2a"))


static func _tractor(p: ParadePaint, d: bool) -> void:
	p.r(14, 16, 44, 14, Color("c4412a"))  # the hood
	p.ball(45, 20, 14, 8, Color("d4503a"), d)
	p.r(8, 6, 24, 24, Color("c4412a"))  # the cab
	p.r(10, 8, 20, 11, Color("a8d4ec"))
	p.r(10, 8, 20, 2, Color("e0f0f8"))
	p.r(22, 8, 1, 11, Color("8a8a9a"))
	p.r(6, 4, 28, 3, Color("a83828"))
	p.r(52, 6, 3, 12, Color("3a3a42"))  # the exhaust
	p.r(51, 5, 5, 2, Color("5a5a62"))
	p.r(58, 22, 8, 3, Color("8a8a9a"))  # the hitch bar
	p.ell(26, 13, 2.2, 2.2, Color("e8c8a0"))  # the farmer
	p.r(22, 9, 9, 1.5, Color("d8b04a"))
	p.r(24, 7, 5, 2.5, Color("d8b04a"))
	p.r(62, 18, 4, 3, Color("f2d23a"))  # a lamp
	if d:
		p.r(14, 16, 44, 1, Color("f08070"))
		p.r(8, 29, 50, 1, Color("6a1a10"))


static func _clown_car(p: ParadePaint, d: bool) -> void:
	p.ball(30, 21, 28, 9, Color("f2d23a"), d)
	p.ball(26, 12, 14, 8, Color("f2d23a"), d)
	p.r(18, 8, 16, 7, Color("a8d4ec"))
	p.r(25.5, 8, 1, 7, Color("f2d23a"))
	var dots: Array[Vector2] = [Vector2(10, 20), Vector2(20, 24), Vector2(34, 22), Vector2(46, 19), Vector2(40, 25), Vector2(14, 26)]
	var dot_colors: Array[Color] = [Color("d03030"), Color("3a6ad8"), Color("d03030"), Color("3a6ad8"), Color("d03030"), Color("3a6ad8")]
	for i in dots.size():
		p.ell(dots[i].x, dots[i].y, 2.6, 2.6, dot_colors[i])
	p.ell(56, 22, 3.6, 3.6, Color("e83030"))  # the big red nose on the bumper
	p.ell(55, 21, 1.1, 1.1, Color("ff9a9a"))
	p.ell(52, 17, 3, 3, Color.WHITE)  # a big headlamp
	p.ell(52.5, 17, 1.4, 1.4, Color("f2d23a"))
	p.r(6, 12, 3, 8, Color("3a6ad8"))  # a tail horn
	p.ell(5, 13, 2.2, 2.2, Color("d03030"))
	p.r(24, 2, 2, 6, Color("5a5a62"))  # a little propeller hat on the roof
	p.r(20, 1, 10, 1.5, Color("d03030"))
	p.r(20, 2.5, 10, 1.5, Color("3a6ad8"))


static func _clown_door(p: ParadePaint, d: bool) -> void:
	p.r(0, 0, 12, 14, Color("f2d23a"))
	p.ell(5, 5, 2, 2, Color("d03030"))
	p.ell(8, 10, 2, 2, Color("3a6ad8"))
	p.r(1, 6, 3, 1, Color("5a5a62"))
	if d:
		p.r(0, 0, 12, 0.5, Color.WHITE)
		p.r(0, 13.5, 12, 0.5, Color("a88a10"))


static func _clown(p: ParadePaint, _d: bool) -> void:
	var wig: Array[Color] = [Color("e83a3a"), Color("f2b232"), Color("3ac85a"), Color("3a6ad8")]
	for k in 4:  # a rainbow wig
		p.ell(2.5 + float(k) * 2.4, 4.0, 2.4, 3.4, wig[k])
	p.ell(6, 7, 3.6, 3.8, Color("f4e8e0"))
	p.ell(6, 7.6, 1.2, 1.2, Color("e83030"))  # the red nose
	p.r(4.2, 5.8, 1, 1, Color("1a1a22"))
	p.r(7, 5.8, 1, 1, Color("1a1a22"))
	p.r(2, 11, 8, 8, Color("e8602a"))  # a baggy suit
	p.r(2, 13, 8, 2, Color("f2d23a"))
	p.r(0, 11, 2, 5, Color("e8602a"))
	p.r(10, 11, 2, 5, Color("e8602a"))
	p.r(3, 19, 3, 3, Color("3a3a98"))
	p.r(6, 19, 3, 3, Color("3a3a98"))


static func _honk(p: ParadePaint, d: bool) -> void:
	p.r(1, 0, 24, 10, Color.WHITE)
	p.r(0, 1, 26, 8, Color.WHITE)
	p.poly(PackedVector2Array([Vector2(4, 9), Vector2(10, 9), Vector2(5, 12)]), Color.WHITE)
	p.text("HONK", 3, 2.5, 1.4, Color("d03030") if d else Color("c02020"))


static func _tower_base(p: ParadePaint, d: bool) -> void:
	var blue: Array[Color] = [Color("2a5a9a"), Color("e8c860"), Color("2a5a9a"), Color("f4f0e4")]
	p.r(10, 55, 156, 3, Color("2a2a32"))
	_skirt(p, 8, 168, 32, 52, blue, d)
	for wx: float in [32.0, 144.0]:
		p.ell(wx, 56, 6, 5, Color("2a2a32"))
		p.ell(wx, 56, 2.5, 2.2, Color("8a8a9a"))
	p.r(66, 38, 44, 9, Color("1a2a4a"))
	p.r(67, 39, 42, 7, Color("e8c860"))
	p.text("OUR TOWER", 69, 40.5, 1, Color("1a2a4a"))
	p.r(48, 20, 80, 8, Color("3a4a6a"))  # a stage for the miniature
	p.r(48, 20, 80, 1, Color("8a9ac8"))
	for k in 12:  # a ring of lamps along the stage
		p.ell(52.0 + float(k) * 7.0, 25, 1.6, 1.6, Color("ffe08a") if k % 2 == 0 else Color("ff9a6a"))


static func _sleigh(p: ParadePaint, d: bool) -> void:
	var snow := Color("f4f8ff")
	p.r(8, 70, 150, 6, Color("2a2a32"))
	p.ball(84, 70, 84, 12, snow, d)  # drifts under the sleigh
	p.poly(PackedVector2Array([Vector2(24, 42), Vector2(150, 42), Vector2(140, 66), Vector2(36, 66)]), Color("c4412a"))  # the body
	p.poly(PackedVector2Array([Vector2(24, 42), Vector2(150, 42), Vector2(148, 48), Vector2(26, 48)]), Color("e8c860"))
	p.poly(PackedVector2Array([Vector2(150, 42), Vector2(176, 28), Vector2(176, 36), Vector2(150, 52)]), Color("c4412a"))  # the curled front
	p.ell(176, 31, 3.5, 3.5, Color("e8c860"))
	p.poly(PackedVector2Array([Vector2(24, 42), Vector2(10, 24), Vector2(18, 24), Vector2(34, 46)]), Color("c4412a"))  # the high back
	p.ell(13, 24, 3.5, 3.5, Color("e8c860"))
	p.r(30, 62, 120, 3, Color("e8c860"))  # the runner
	p.line(34, 66, 30, 72, Color("e8c860"), 2.0)
	p.line(150, 66, 168, 56, Color("e8c860"), 2.0)
	p.r(34, 54, 106, 2, Color("e8c860"))
	var box: Array[Color] = [Color("3a8a4a"), Color("3a6ad8"), Color("e8c860"), Color("d03030"), Color("8a4ac8")]
	for k in 6:  # a stack of gifts
		var gx: float = 36.0 + float(k % 3) * 20.0
		var gy: float = 24.0 - float(k / 3) * 14.0
		p.r(gx, gy + 14.0, 18, 14, box[k % box.size()])
		p.r(gx + 8, gy + 14.0, 2, 14, Color("f4f0e4"))
		p.r(gx, gy + 20.0, 18, 2, Color("f4f0e4"))
		p.ell(gx + 9, gy + 12.5, 3, 2, Color("f4f0e4"))
	p.ball(108, 38, 13, 11, Color("8a5a2a"), d)  # a sack of presents
	p.r(105, 24, 6, 5, Color("8a5a2a"))
	p.r(100, 22, 16, 2, Color("e8c860"))
	p.r(124, 26, 12, 16, Color("c4412a"))  # the driver, a jolly figure in a red coat
	p.r(124, 36, 12, 2, Color("f4f0e4"))
	p.ell(130, 22, 4.2, 4.5, Color("f0c8a0"))
	p.ell(130, 26, 4.5, 3.6, Color("f4f8ff"))
	p.poly(PackedVector2Array([Vector2(125, 19), Vector2(138, 14), Vector2(135, 11), Vector2(128, 12)]), Color("c4412a"))
	p.ell(138, 12, 2, 2, Color("f4f8ff"))
	p.r(126, 18, 8, 2, Color("f4f8ff"))
	var lights: Array[Color] = [Color("ffe08a"), Color("ff6a6a"), Color("8ad0ff")]
	for k in 9:  # fairy lights along the rim
		p.ell(34.0 + float(k) * 12.5, 43, 1.8, 1.8, lights[k % 3])


static func _reindeer(p: ParadePaint, d: bool, frame: int) -> void:
	var fur := Color("8a5a3a")
	p.ball(22, 18, 14, 8, fur, d)  # the body
	p.ball(36, 8, 5.5, 5, fur, d)  # the head
	p.ell(40, 9.5, 2.4, 2, Color("e8c8a0"))
	p.ell(41.5, 8.5, 1.2, 1.2, Color("e83030"))  # a glowing red nose
	p.ell(37, 6.5, 0.9, 0.9, Color("1a1a22"))
	p.line(35, 3, 32, 0, Color("e8d8a8"), 1.2)  # antlers
	p.line(35, 3, 38, 0, Color("e8d8a8"), 1.2)
	p.line(33, 1.5, 30, 1, Color("e8d8a8"), 1.0)
	p.line(37, 1.5, 40, 1, Color("e8d8a8"), 1.0)
	var legs: Array = [[10.0, 17.0, 29.0, 16.0], [14.0, 12.0, 32.0, 20.0]]  # two trot frames
	var f: Array = legs[frame]
	p.r(f[0], 22, 3, 12 + (frame * 2), fur.darkened(0.2))
	p.r(f[1], 22, 3, 14 - (frame * 2), fur)
	p.r(f[2], 22, 3, 14 - (frame * 2), fur.darkened(0.2))
	p.r(f[3], 22, 3, 12 + (frame * 2), fur)
	p.r(10, 4, 4, 5, fur)  # the tail
	p.r(26, 12, 10, 3, Color("c4412a"))  # a harness
	p.ell(30, 13.5, 1.6, 1.6, Color("e8c860"))


static func _moto(p: ParadePaint, d: bool) -> void:
	p.r(6, 8, 22, 6, Color("2a3a6a"))
	p.ball(22, 8, 8, 4, Color("f4f4f8"), d)  # the tank and fairing
	p.r(2, 6, 6, 5, Color("2a3a6a"))
	p.r(26, 3, 3, 6, Color("5a5a62"))  # the handlebars
	p.r(10, 4, 8, 4, Color("1a1a22"))  # the seat
	p.r(4, 14, 24, 2, Color("8a8a9a"))
	p.r(30, 7, 3, 2, Color("ffe08a"))  # the headlamp
	p.r(12, 1, 8, 3, Color("20202a"))  # the light bar housing


static func _grandstand(p: ParadePaint, d: bool) -> void:
	p.r(0, 56, 150, 6, Color("5a5a62"))
	for tier in 3:  # three tiers of benches on a scaffold
		var y: float = 44.0 - float(tier) * 14.0
		p.r(4.0 + float(tier) * 6.0, y, 142.0 - float(tier) * 12.0, 3, Color("a8a8b8"))
		p.r(4.0 + float(tier) * 6.0, y + 3.0, 142.0 - float(tier) * 12.0, 11, Color("4a4a58"))
		for k in range(0, 142 - tier * 12, 10):
			p.r(6.0 + float(tier) * 6.0 + float(k), y + 3.0, 1.5, 11, Color("6a6a7a"))
	p.r(6, 4, 4, 52, Color("5a5a62"))  # posts
	p.r(140, 4, 4, 52, Color("5a5a62"))
	p.r(0, 0, 150, 8, Color("c4412a"))  # a striped awning
	for k in range(0, 150, 10):
		p.r(float(k), 0, 5, 8, Color("f4f0e4"))
		p.r(float(k), 8, 5, 2, Color("f4f0e4"))
		p.r(float(k) + 5.0, 8, 5, 2, Color("c4412a"))
	p.r(54, 10, 42, 10, Color("1a1a26"))  # a sign: TV
	p.r(55, 11, 40, 8, Color("2a2a3a"))
	p.text("PARADE TV", 57, 12.5, 1, Color("f2d23a"))
	if d:
		p.r(0, 0, 150, 0.5, Color.WHITE)


static func _banner(p: ParadePaint, _d: bool) -> void:
	p.r(0, 0, 168, 18, Color("c4412a"))
	p.r(1, 1, 166, 16, Color("f4f0e4"))
	p.r(2, 2, 164, 14, Color("2a5a9a"))
	p.text("GRAND HOLIDAY PARADE", 7, 6, 1.8, Color("f2d23a"))
	for k in range(0, 168, 6):  # a fringe
		p.r(float(k), 17, 3, 1, Color("f2d23a"))
