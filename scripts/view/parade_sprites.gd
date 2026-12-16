class_name ParadeSprites
extends RefCounted
## The sprite cache of the Thanksgiving parade (#542): every picture is painted once, on first use or while the card waits to be
## answered, into a texture by ParadePaint, in the style being drawn (Classic scale 1 flat, Detailed scale 2 shaded). A sprite is
## {"t": texture, "w": native width, "h": native height, "anchors": ropes' tie points, for a balloon}. People are 10 x 18 native
## pixels (the body 6 x 16 inside a margin for raised arms and instruments), keyed by their look; the kerb crowd is painted in
## strips of twelve with two waving frames, with and without umbrellas. All of it is fixed tables: no random numbers.

const ViewConsts := preload("res://scripts/view/view_consts.gd")
const PERSON_W := 10
const PERSON_H := 18
const STRIP_W := 96
const STRIP_H := 26
const MINI_ROWS := 26  ## Rows of the sponsored float's miniature tower.
const MINI_MAX_W := 52

const SKINS: Array[Color] = [Color("f0c8a0"), Color("d8a070"), Color("a8704a"), Color("7a4a30")]
const HAIRS: Array[Color] = [Color("3a2a1e"), Color("6a4a2a"), Color("c8a04a"), Color("1a1a22"), Color("a84a2a")]
const SHIRTS: Array[Color] = [Color("c4412a"), Color("2a5a9a"), Color("e8a030"), Color("4a8a4a"), Color("8a4a8a"), Color("e8e0d0"), Color("d86a8a"), Color("3a8a9a")]
const PANTS: Array[Color] = [Color("2a2a3a"), Color("4a3a2a"), Color("3a4a6a"), Color("5a5a62")]

var detailed: bool = false
var scale: int = 1
var _cache: Dictionary = {}


func _init(is_detailed: bool) -> void:
	detailed = is_detailed
	scale = 2 if is_detailed else 1


func clear() -> void:
	_cache.clear()


## The names a warm-up builds one at a time while the card waits (see ParadeLayer).
static func warm_names() -> Array[String]:
	var names: Array[String] = ["balloon_turkey", "balloon_puppy", "balloon_cat", "balloon_sun", "balloon_mascot", "shadow"]
	for k: String in ParadeFloats.SIZES:
		names.append(k)
	for v in 4:
		for f in 2:
			names.append("crowd_%d_%d_0" % [v, f])
			names.append("crowd_%d_%d_1" % [v, f])
	return names


## The sprite called `key`, built on first use. Unknown names give an empty dictionary.
func get_sprite(key: String) -> Dictionary:
	if _cache.has(key):
		return _cache[key]
	var built := _build(key)
	_cache[key] = built
	return built


func _build(key: String) -> Dictionary:
	if key.begins_with("balloon_"):
		var made := ParadeBalloons.build(key.substr(8), detailed, scale)
		var balloon_pen: ParadePaint = made["p"]
		return {"t": balloon_pen.texture(), "w": float(ParadeBalloons.W), "h": float(ParadeBalloons.H), "anchors": made["anchors"]}
	if key == "shadow":
		var shadow_pen := ParadePaint.new(ParadeBalloons.W, ParadeBalloons.H, 1)
		shadow_pen.ell(50, 56, 38, 50, Color(0.05, 0.04, 0.1, 0.34))
		shadow_pen.ell(50, 56, 30, 42, Color(0.05, 0.04, 0.1, 0.12))
		return {"t": shadow_pen.texture(), "w": float(ParadeBalloons.W), "h": float(ParadeBalloons.H)}
	if key.begins_with("crowd_"):
		var parts := key.split("_")
		return _crowd(int(parts[1]), int(parts[2]), int(parts[3]) == 1)
	if ParadeFloats.SIZES.has(key):
		var size: Array = ParadeFloats.SIZES[key]
		var float_pen := ParadePaint.new(int(size[0]), int(size[1]), scale)
		ParadeFloats.build(key, float_pen, detailed)
		return {"t": float_pen.texture(), "w": float(size[0]), "h": float(size[1])}
	return {}


## A person sprite: shirt and pants colours, skin and hair indices, hat (0 none, 1 shako, 2 drum major, 3 helmet, 4 knit cap,
## 5 straw hat), legs (0 stand, 1 and 2 the two steps, 3 kick), arms (0 down, 1 both up, 2 right up, 3 left up, 4 forward) and an
## item (0 none, 1 horn, 2 drum, 3 pole, 4 pom-poms, 5 sign).
func person(shirt: Color, pants: Color, skin: int, hair: int, hat: int, legs: int, arms: int, item: int) -> Dictionary:
	var key := "p%s%s%d%d%d%d%d%d" % [shirt.to_html(false), pants.to_html(false), skin, hair, hat, legs, arms, item]
	if _cache.has(key):
		return _cache[key]
	var pen := ParadePaint.new(PERSON_W, PERSON_H, scale)
	paint_person(pen, 0.0, 0.0, shirt, pants, skin, hair, hat, legs, arms, item, detailed)
	var built := {"t": pen.texture(), "w": float(PERSON_W), "h": float(PERSON_H)}
	_cache[key] = built
	return built


## Paints one person into `p` with the top-left of its 10 x 18 box at (ox, oy).
static func paint_person(p: ParadePaint, ox: float, oy: float, shirt: Color, pants: Color, skin_i: int, hair_i: int, hat: int, legs: int, arms: int, item: int, d: bool) -> void:
	var skin: Color = SKINS[skin_i % SKINS.size()]
	var hair: Color = HAIRS[hair_i % HAIRS.size()]
	var bx := ox + 2.0  # the body's left edge inside the margin
	var by := oy + 2.0
	var shoe := Color("1a1a22")
	match legs:  # the legs
		0:
			p.r(bx + 1, by + 12, 2, 4, pants)
			p.r(bx + 3, by + 12, 2, 4, pants)
			p.r(bx + 1, by + 15, 2, 1, shoe)
			p.r(bx + 3, by + 15, 2, 1, shoe)
		1:  # the right knee up
			p.r(bx + 1, by + 12, 2, 4, pants)
			p.r(bx + 3, by + 12, 3, 2, pants)
			p.r(bx + 5, by + 13, 2, 1, shoe)
			p.r(bx + 1, by + 15, 2, 1, shoe)
		2:  # the left knee up
			p.r(bx + 3, by + 12, 2, 4, pants)
			p.r(bx, by + 12, 3, 2, pants)
			p.r(bx + 1, by + 13, 2, 1, shoe)
			p.r(bx + 3, by + 15, 2, 1, shoe)
		_:  # a kick: one leg out in front
			p.r(bx + 1, by + 12, 2, 4, pants)
			p.r(bx + 1, by + 15, 2, 1, shoe)
			p.r(bx + 3, by + 12, 4, 2, pants)
			p.r(bx + 7, by + 11, 1, 2, shoe)
	p.r(bx + 1, by + 6, 4, 6, shirt)  # the torso
	if d:
		p.r(bx + 1, by + 6, 4, 0.5, shirt.lightened(0.3))
		p.r(bx + 4.5, by + 6, 0.5, 6, shirt.darkened(0.25))
		p.r(bx + 1, by + 11, 4, 0.5, shirt.darkened(0.4))
	match arms:  # the arms
		0:
			p.r(bx, by + 6, 1, 5, shirt)
			p.r(bx + 5, by + 6, 1, 5, shirt)
			p.r(bx, by + 10, 1, 1, skin)
			p.r(bx + 5, by + 10, 1, 1, skin)
		1:
			p.r(bx - 1, by + 1, 1, 6, shirt)
			p.r(bx + 6, by + 1, 1, 6, shirt)
			p.r(bx - 1, by, 1, 1, skin)
			p.r(bx + 6, by, 1, 1, skin)
		2:
			p.r(bx, by + 6, 1, 5, shirt)
			p.r(bx + 6, by + 1, 1, 6, shirt)
			p.r(bx + 6, by, 1, 1, skin)
		3:
			p.r(bx - 1, by + 1, 1, 6, shirt)
			p.r(bx + 5, by + 6, 1, 5, shirt)
			p.r(bx - 1, by, 1, 1, skin)
		_:
			p.r(bx, by + 6, 1, 4, shirt)
			p.r(bx + 5, by + 7, 3, 1, shirt)
			p.r(bx + 8, by + 7, 1, 1, skin)
	p.r(bx + 1, by + 1, 4, 5, skin)  # the head
	p.r(bx + 1, by + 1, 4, 2, hair)
	if hair_i % 2 == 0:
		p.r(bx + 1, by + 1, 1, 4, hair)
	p.r(bx + 2, by + 3, 1, 1, Color("1a1a22"))
	p.r(bx + 4, by + 3, 1, 1, Color("1a1a22"))
	if d:
		p.r(bx + 2, by + 4.5, 2, 0.5, skin.darkened(0.3))
	match hat:  # the hat
		1:
			p.r(bx + 1, by - 1, 4, 3, shirt.darkened(0.4))
			p.r(bx + 1, by + 1, 4, 1, Color("e8c860"))
			p.r(bx + 2.5, by - 3, 1, 2, Color.WHITE)
		2:
			p.r(bx + 1, by - 2, 4, 4, Color("f4f4f8"))
			p.r(bx + 1, by + 1, 4, 1, Color("e8c860"))
			p.r(bx + 2, by - 4, 2, 2, Color("e83030"))
		3:
			p.r(bx + 1, by, 4, 3, Color("f4f4f8"))
			p.r(bx + 1, by + 2, 5, 1, Color("2a2a3a"))
		4:
			p.r(bx + 1, by, 4, 2, Color("c4412a"))
			p.r(bx + 2, by - 1, 2, 1, Color("f4f0e4"))
		5:
			p.r(bx, by + 1, 6, 1, Color("d8b04a"))
			p.r(bx + 1, by - 1, 4, 2, Color("d8b04a"))
	match item:  # what they hold
		1:
			p.r(bx + 5, by + 6, 3, 2, Color("e8c040"))
			p.r(bx + 8, by + 5, 1, 4, Color("f8d860"))
		2:
			p.r(bx, by + 7, 6, 5, Color("f4f4f8"))
			p.r(bx, by + 9, 6, 1, shirt)
			p.r(bx, by + 7, 6, 0.5, Color("c8c8d8"))
		3:
			p.r(bx + 7, oy, 1, 17, Color("8a6a3a"))
		4:
			p.ell(bx - 1.5, by - 0.5, 2.4, 2.4, shirt.lightened(0.4))
			p.ell(bx + 7.5, by - 0.5, 2.4, 2.4, shirt.lightened(0.4))
		5:
			p.r(bx + 6, by - 3, 4, 3, Color("f4f0e4"))
			p.r(bx + 7, by, 1, 4, Color("8a6a3a"))
			p.r(bx + 7, by - 2, 2, 1, Color("c4412a"))


## One strip of the kerb crowd: twelve spectators in a front row and a back row (the back row a little higher, some with a child
## on their shoulders), waving in two frames, every one with a look from the fixed tables. `rain` gives them umbrellas.
func _crowd(variant: int, frame: int, rain: bool) -> Dictionary:
	var pen := ParadePaint.new(STRIP_W, STRIP_H, scale)
	var umbrellas: Array[Color] = [Color("c4412a"), Color("2a5a9a"), Color("e8a030"), Color("4a8a4a"), Color("8a4a8a")]
	for row in 2:
		for i in 11:
			var seed_v: int = variant * 31 + row * 17 + i * 7
			var x: float = float(i) * 8.0 + float(row) * 4.0 - 1.0
			var y: float = 8.0 if row == 1 else 4.0 - (1.0 if i % 5 == 0 else 0.0)  # row 0 is the back row, standing higher
			var shirt: Color = SHIRTS[seed_v % SHIRTS.size()]
			if row == 0:
				shirt = shirt.darkened(0.18)
			var wave: bool = (i + frame + row) % 2 == 0
			var arms := 0
			if (seed_v % 5) == 0:
				arms = 1 if wave else 0
			elif wave and (seed_v % 3) != 0:
				arms = 2 if (seed_v % 2) == 0 else 3
			var item := 0
			if seed_v % 11 == 3:
				item = 5
			paint_person(pen, x, y, shirt, PANTS[seed_v % PANTS.size()], seed_v % SKINS.size(), seed_v % HAIRS.size(), 4 if seed_v % 7 == 0 else 0, 0, arms, item, detailed)
			if row == 0 and (seed_v % 6) == 1:  # a child on the shoulders
				var kx: float = x + 3.0
				var kid: Color = umbrellas[seed_v % umbrellas.size()]
				pen.r(kx + 1, y - 3, 3, 5, kid)
				pen.r(kx + 1, y - 6, 3, 3, SKINS[(seed_v + 1) % SKINS.size()])
				pen.r(kx + 1, y - 6, 3, 1, HAIRS[(seed_v + 2) % HAIRS.size()])
				if wave:
					pen.r(kx - 1, y - 7, 1, 4, kid)
					pen.r(kx + 5, y - 5, 1, 3, kid)
			if rain and (seed_v % 3) != 2:  # umbrellas over most of them
				var uc: Color = umbrellas[(seed_v + row) % umbrellas.size()]
				var ux: float = x + 5.0
				pen.poly(PackedVector2Array([Vector2(ux - 6, y + 2), Vector2(ux - 4, y - 1), Vector2(ux, y - 2), Vector2(ux + 4, y - 1), Vector2(ux + 6, y + 2)]), uc)
				pen.r(ux, y + 2, 0.8, 5, Color("3a3a42"))
				if detailed:
					pen.r(ux - 5, y + 1.5, 10, 0.5, uc.darkened(0.4))
	return {"t": pen.texture(), "w": float(STRIP_W), "h": float(STRIP_H)}


## The cloth for the street arch: a banner `width` wide with a border, the holiday's name in letters and studs.
func arch_banner(width: int) -> Dictionary:
	var key := "arch%d" % width
	if _cache.has(key):
		return _cache[key]
	var pen := ParadePaint.new(width, 20, scale)
	pen.r(0, 0, width, 20, Color("c4412a"))
	pen.r(1, 1, width - 2, 18, Color("f2b232"))
	pen.r(2, 2, width - 4, 16, Color("7a2a1a"))
	var words := "HAPPY THANKSGIVING"
	var size := 2.0
	var tw := ParadePaint.text_width(words, size)
	pen.text(words, (float(width) - tw) * 0.5, 5, size, Color("f8e8b0"))
	for k in range(4, width - 4, 8):
		pen.ell(float(k), 3, 1.5, 1.5, Color("ffe08a"))
		pen.ell(float(k), 17, 1.5, 1.5, Color("ffe08a"))
	var built := {"t": pen.texture(), "w": float(width), "h": 20.0}
	_cache[key] = built
	return built


## Bunting for the lobby: a string of pennants in the autumn colours sagging in scallops across `width` pixels.
func bunting(width: int) -> Dictionary:
	var key := "bunting%d" % width
	if _cache.has(key):
		return _cache[key]
	var pen := ParadePaint.new(width, 14, scale)
	var colors: Array[Color] = [Color("c4412a"), Color("e8801e"), Color("f2b232"), Color("5c8a3a"), Color("f4e6c4")]
	var span := 48.0
	var x := 0.0
	var n := 0
	while x < float(width):  # scallops of 48 px, each hung with pennants (x grows by 48 each pass)
		var w: float = minf(span, float(width) - x)
		var px := x
		while px < x + w:  # a pennant every 6 px
			var u: float = (px - x) / span
			var y: float = 1.0 + 5.0 * 4.0 * u * (1.0 - u)
			pen.r(px, y, 1, 1, Color("2a2a32"))
			pen.poly(PackedVector2Array([Vector2(px, y + 1), Vector2(px + 5, y + 1), Vector2(px + 2.5, y + 6)]), colors[n % colors.size()])
			if detailed:
				pen.r(px, y + 1, 5, 0.5, colors[n % colors.size()].lightened(0.35))
			n += 1
			px += 6.0
		x += span
	var built := {"t": pen.texture(), "w": float(width), "h": 14.0}
	_cache[key] = built
	return built


## A miniature of the tower for the sponsored float: its floors sampled to at most MINI_ROWS rows, each as wide as that floor's
## built run, with lit windows. Built from the sim's layout once per floors revision; a tower with no floor gives {}.
func tower_mini(tower: Object) -> Dictionary:
	var key := "mini%d" % int(tower.floors.revision)
	if _cache.has(key):
		return _cache[key]
	var top := 0
	var left := 100000
	var right := -1
	var spans: Dictionary = {}
	for floor_number: int in range(ViewConsts.lot.top, 0, -1):  # the highest built floor down to the first
		var first := -1
		var last := -2
		for column: int in range(0, ViewConsts.columns()):
			if tower.floors.has_floor(floor_number, column):
				if first < 0:
					first = column
				last = column
		if first >= 0:
			if top == 0:
				top = floor_number
			spans[floor_number] = [first, last]
			left = mini(left, first)
			right = maxi(right, last)
	if top == 0 or right <= left:
		_cache[key] = {}
		return {}
	var rows := mini(top, MINI_ROWS)
	var row_h: int = clampi(72 / rows, 3, 7)  # a short tower is drawn with taller floors so the miniature reads
	var mini_w: float = minf(float(MINI_MAX_W), float(right - left + 1) * 0.5 + 6.0)
	var pen := ParadePaint.new(MINI_MAX_W + 8, rows * row_h + 12, scale)
	var cx: float = float(MINI_MAX_W + 8) * 0.5
	for i in rows:
		var floor_number: int = maxi(1, int(round(float(top) * float(rows - i) / float(rows))))
		var span: Array = spans.get(floor_number, [left, right])
		var w: float = clampf(float(int(span[1]) - int(span[0]) + 1) * 0.5 * mini_w / maxf(float(right - left + 1) * 0.5, 1.0) + 4.0, 8.0, mini_w)
		var y: float = 10.0 + float(i * row_h)
		pen.r(cx - w * 0.5, y, w, row_h, Color("3a4a6a"))
		pen.r(cx - w * 0.5, y + row_h - 0.5, w, 0.5, Color("1a2236"))
		var k := 0
		var wx: float = cx - w * 0.5 + 1.0
		while wx < cx + w * 0.5 - 2.0:  # lit windows along the floor (wx grows by 3 each pass)
			if (k + i) % 4 != 3:
				pen.r(wx, y + 0.5, 1.5, 1.5, Color("ffe08a"))
			k += 1
			wx += 3.0
	pen.r(cx - 0.5, 1, 1, 9, Color("c8c8d8"))  # the antenna and its light
	pen.ell(cx, 1, 1.5, 1.5, Color("e83a3a"))
	var built := {"t": pen.texture(), "w": float(MINI_MAX_W + 8), "h": float(rows * row_h + 12)}
	_cache[key] = built
	return built
