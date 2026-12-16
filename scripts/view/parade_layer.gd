extends Node2D
## The Thanksgiving parade (#542): a view-only layer, in two halves. The street half (front = false) sits just before the people and
## cars (transit_look.gd) are drawn, so the procession marches behind them: dressing (street arch with its banner, bunting on the
## lobby, the TV grandstand), the kerb crowd and the spectators in the windows of floors 1 to 3, then the procession itself: the
## motorcycle escort, the lead banner, two marching bands with drum majors and a colour guard, the dancing troupe, the floats, and
## the handlers who hold the balloons on their ropes. The sky half (front = true) sits over the facade and under the HUD: the giant
## balloons with their shadows (which darken the lit windows behind them) and the confetti bursts.
##
## Everything comes from the sim's clock, parade state and the fixed tables of ParadeTable: positions from the tick of the day (with
## the renderer's fraction of a tick so it glides), step and sway cycles from the same tick, no random numbers; it saves nothing and
## the sim never sees it. Sprites are painted once into textures (ParadeSprites) in the style being drawn: Classic flat, Detailed
## shaded. Only what is in the camera's view is drawn.

const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const MotionSettings := preload("res://scripts/view/motion_settings.gd")

const DRESS_TO := 840  ## 14:00: the dressing comes down.
const CROWD_FROM := 510  ## 08:30: the crowd gathers.
const CROWD_TO := 780  ## 13:00: and goes home.
const CROWD_REACH := 420  ## Pixels of kerb crowd beyond each end of the tower.
const BURST_TICKS := 46.0
const BURST_PIECES := 56
const IDLE_REDRAW_HZ := 8.0
const CONFETTI: Array[Color] = [Color("e8801e"), Color("c4412a"), Color("f2b232"), Color("5c9a3a"), Color("f4f0e4"), Color("3a6ad8")]
const BAND_SHIRTS: Array[Color] = [Color("b8302a"), Color("2a4a9a")]
const BAND_TRIM: Array[Color] = [Color("e8c860"), Color("d8dce8")]
const TROUPE: Array[Color] = [Color("e8a030"), Color("c4412a"), Color("d86a8a"), Color("8a4a8a")]
const BURST_KINDS: Array[String] = ["balloon", "turkey_float", "wagon", "clown_car", "tower_float", "sleigh"]
const BAND_ITEMS: Array[int] = [1, 1, 2, 1, 0, 1, 2, 1, 1, 0]

var tower: Object = null  ## The Tower, for its clock, parade, weather and layout.
var front: bool = false  ## False: the street half; true: the sky half, which reads its partner's frame.
var partner: Node2D = null  ## The street half, set on the sky half.
var sky: Node2D = null  ## The sky half, set on the street half so one redraw serves both.
var blend: float = 0.0  ## The fraction of the way to the next tick (0 to 1), set by the renderer each frame.
var _sprites: ParadeSprites = null
var _detailed: bool = false
var _left: float = 0.0
var _right: float = 0.0
var _ground: float = float(VC.GridScript.FLOOR_MAX * VC.CELL_H)
var _lobby := Rect2()
var _windows: Array[Vector3] = []  ## Spectators in the windows of floors 1 to 3: x, feet, a look number.
var _rooms_revision: int = -1
const _IDLE_FRAME: Dictionary = {"dress": false, "passing": false}
var _frame: Dictionary = {}
var draws: int = 0  ## Pictures drawn, for tests and the capture tool's cost reading.
var _warm: Array[String] = []
var _warm_at: int = 0
var _redraw_step: int = -1
var _force: bool = false  ## A capture or test holds the picture whatever the sim says.
var _force_t: float = 0.0
var _force_sponsored: bool = false
var _force_rain: bool = false
var _force_minute: int = 600
var _force_anim: float = -1.0  ## A capture may hold the animation at another tick than the march (to catch a honk).


## Where the tower is, in world pixels (the renderer calls this when the layout changes).
func set_scene(tower_left: float, tower_right: float, ground_y: float) -> void:
	_left = tower_left
	_right = tower_right
	_ground = ground_y
	queue_redraw()


## Holds the picture at tick `t` of the day (a float), as sponsored or not and in the rain or not, for captures and tests.
func hold(t: float, sponsored: bool, rain: bool = false, anim_t: float = -1.0) -> void:
	_force = true
	_force_anim = anim_t
	_force_t = t
	_force_sponsored = sponsored
	_force_rain = rain
	_force_minute = 540 + int((t - float(ParadeTable.WALK_FROM)) * 0.36)
	visible = true
	if sky != null:
		sky.visible = true
		sky.queue_redraw()
	_compute()
	queue_redraw()


## The frame the last compute made, for tests: {"dress", "passing", "t", "prog", "head", "items", "sponsored", "rain", "minute"}.
func frame() -> Dictionary:
	return _frame


func _ensure_sprites() -> void:
	var now: bool = ViewSettings.detailed_graphics
	if _sprites == null or now != _detailed:
		_detailed = now
		_sprites = ParadeSprites.new(now)
		_warm = ParadeSprites.warm_names()
		_warm_at = 0


func _process(_delta: float) -> void:
	if front or tower == null:
		return
	if not _force:
		_compute()
	var on: bool = bool(_frame.get("dress", false))
	if visible != on:
		visible = on
	if sky != null and sky.visible != on:
		sky.visible = on
	if _force:
		return
	if tower.parade.is_announced() or on:
		_ensure_sprites()
		if _warm_at < _warm.size():  # paint a sprite a frame while the card waits, so the march starts without a hitch
			_sprites.get_sprite(_warm[_warm_at])
			_warm_at += 1
	if on:
		var passing: bool = bool(_frame.get("passing", false))
		var step: int = int(float(Time.get_ticks_msec()) / 1000.0 * IDLE_REDRAW_HZ)
		if passing or step != _redraw_step:
			_redraw_step = step
			queue_redraw()
			if sky != null:
				sky.queue_redraw()


## Works out what is on the street now from the sim: the dressing's window, the procession's place, the weather.
func _compute() -> void:
	_frame = _IDLE_FRAME  # shared and never written: most of the year nothing is dressed, and a new Dictionary a frame is waste
	if tower == null:
		return
	var parade: Object = tower.parade
	var minute: int = _force_minute if _force else int(tower.clock.minute_of_day())
	var dress: bool = _force or parade.is_announced() or (parade.is_active() and minute >= 540 and minute < DRESS_TO)
	if not dress:
		return
	var sponsored: bool = _force_sponsored if _force else bool(parade.sponsored())
	var t: float = _force_t if _force else float(tower.clock.tick_of_day()) + clampf(blend, 0.0, 1.0)
	var prog: float = ParadeTable.progress(t)
	var passing: bool = (_force or bool(parade.is_passing())) and prog > 0.0 and prog < 1.0
	var items: Array[Dictionary] = ParadeTable.layout(sponsored)
	var length_px: float = float(ParadeTable.length(sponsored))
	_frame = {
		"dress": true, "passing": passing, "t": _force_anim if _force and _force_anim >= 0.0 else t, "prog": prog, "head": ParadeTable.head_x(prog, _left, _right, length_px), "items": items,
		"sponsored": sponsored, "rain": _force_rain if _force else bool(tower.weather.is_raining(tower.clock)),
		"minute": minute, "speed": ParadeTable.speed(_left, _right, length_px),
	}
	_refresh_rooms()


func _refresh_rooms() -> void:
	var revision: int = int(tower.rooms.layout_revision)
	if revision == _rooms_revision:
		return
	_rooms_revision = revision
	_windows.clear()
	var span: Array = tower.floors.lobby_span()
	_lobby = Rect2()
	if not span.is_empty():
		_lobby = Rect2(span[0] * VC.CELL_W, _ground - VC.CELL_H * span[2], (span[1] - span[0] + 1) * VC.CELL_W, VC.CELL_H * span[2])
	var skip: Array[String] = ["shaft", "car", "stairs", "escalator", "metro", "parking", "recycling", "lobby"]
	var ids: Array = tower.rooms.room_ids()
	for id: int in ids:
		var run: Array[int] = tower.grid.run_of(id)
		if run.size() != 3 or run[0] < 1 or run[0] > 3:
			continue
		var kind: String = tower.rooms.kind_of(id)
		var plain := true
		for word in skip:
			if kind.contains(word):
				plain = false
		if not plain or _windows.size() >= 40:
			continue
		var count: int = 1 if run[2] < 10 else (2 if run[2] < 20 else 3)
		for k in count:
			var x: float = float(run[1] * VC.CELL_W) + float(run[2] * VC.CELL_W) * float(k + 1) / float(count + 1)
			var feet: float = float(VC.floor_to_row(run[0]) * VC.CELL_H + VC.CELL_H - VC.SLAB_H)
			_windows.append(Vector3(x, feet, float(id * 3 + k)))


## The world x range the camera shows, with a margin.
func _view_range() -> Vector2:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return Vector2(-100000.0, 100000.0)
	var half: float = get_viewport_rect().size.x / camera.zoom.x * 0.5
	var centre: float = camera.get_screen_center_position().x
	return Vector2(centre - half - 120.0, centre + half + 120.0)


# ---- drawing helpers ----

func _blit(d: Dictionary, x: float, y: float) -> void:
	if d.is_empty():
		return
	draw_texture_rect(d["t"], Rect2(roundf(x), roundf(y), d["w"], d["h"]), false)


## Draws `d` rotated by `angle` and scaled about `pivot` (world), its top-left at `offset` from the pivot.
func _blit_xf(d: Dictionary, pivot: Vector2, offset: Vector2, angle: float, scl: Vector2) -> void:
	if d.is_empty():
		return
	draw_set_transform(pivot, angle, scl)
	draw_texture_rect(d["t"], Rect2(offset, Vector2(d["w"], d["h"])), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _who(x: float, feet: float, shirt: Color, pants: Color, skin: int, hair: int, hat: int, legs: int, arms: int, item: int) -> void:
	_blit(_sprites.person(shirt, pants, skin, hair, hat, legs, arms, item), x - 5.0, feet - 18.0)


func _frame_of() -> Dictionary:
	return partner.frame() if front and partner != null else _frame


func _draw() -> void:
	if tower == null or not bool(_frame_of().get("dress", false)):
		return
	_ensure_sprites()
	draws += 1
	if front:
		_draw_sky()
	else:
		_draw_street()


# ---- the street half ----

func _draw_street() -> void:
	var f: Dictionary = _frame
	var range_x := _view_range()
	var t: float = f["t"]
	var calm: bool = MotionSettings.is_reduced()
	if calm:  # "Reduce flashing and motion" (#614): the lamps, lights and crowd hold still, and the march is a still banner
		f = f.duplicate()
		f["t"] = 0.0
		t = 0.0
	_draw_dressing(f, range_x)
	if int(f["minute"]) >= CROWD_FROM and int(f["minute"]) < CROWD_TO:
		_draw_crowd(f, range_x)
	if not bool(f["passing"]):
		return
	if calm:  # only the lead banner, parked at the grandstand: the notices say the parade is passing
		var centre: float = _lobby_centre()
		_draw_banner_team(centre if centre >= 0.0 else (_left + _right) * 0.5, _ground + 4.0, 0.0)
		return
	var feet: float = _ground + 4.0  # a little nearer the road than the kerb crowd, so the procession stands out from it
	var items: Array = f["items"]
	var head: float = f["head"]
	for i in range(items.size() - 1, -1, -1):  # the tail first, so the head is drawn over it
		var it: Dictionary = items[i]
		var x: float = head - float(it["off"])
		var half: float = float(it["w"]) * 0.5 + 30.0
		if x + half < range_x.x or x - half > range_x.y:
			continue
		match String(it["k"]):
			"moto": _draw_moto(x, feet, t, int(it["v"]), head)
			"banner": _draw_banner_team(x, feet, t)
			"band": _draw_band(x, feet, t, int(it["v"]))
			"balloon": _draw_handlers(x, feet, t, int(it["v"]), i)
			"turkey_float": _draw_turkey_float(x, feet, t, head)
			"troupe": _draw_troupe(x, feet, t)
			"wagon": _draw_wagon(x, feet, t, head)
			"clown_car": _draw_clown_car(x, feet, t, head)
			"tower_float": _draw_tower_float(x, feet, t)
			"sleigh": _draw_sleigh(x, feet, t)


## The street arch, bunting, grandstand and the spectators in the windows: up from the card to 14:00.
func _draw_dressing(f: Dictionary, range_x: Vector2) -> void:
	var t: float = f["t"]
	if _lobby.size.x > 0.0:
		var width := int(_lobby.size.x)
		_blit(_sprites.bunting(width), _lobby.position.x, _lobby.position.y + 1.0)
		var post_top: float = _ground - 108.0
		for px: float in [_lobby.position.x - 9.0, _lobby.end.x + 3.0]:  # the arch's posts and the flags on them
			draw_rect(Rect2(px, post_top, 6, 108), Color("6a4a2a"))
			draw_rect(Rect2(px + 4, post_top, 2, 108), Color("4a3220"))
			if _detailed:
				draw_rect(Rect2(px, post_top, 1, 108), Color("9a7a4a"))
			draw_rect(Rect2(px - 1, post_top - 3, 8, 3), Color("e8c860"))
			var wave: float = sin(t / 5.0 + px * 0.05)
			draw_colored_polygon(PackedVector2Array([Vector2(px + 3, post_top - 22), Vector2(px + 17, post_top - 19 + wave * 2.0), Vector2(px + 3, post_top - 13)]), Color("c4412a"))
			draw_rect(Rect2(px + 3, post_top - 24, 1, 22), Color("8a8a9a"))
		_blit(_sprites.arch_banner(width + 16), _lobby.position.x - 8.0, post_top + 4.0)
		var gx: float = _lobby.position.x + _lobby.size.x * 0.5 - 75.0
		if gx + 150.0 >= range_x.x and gx <= range_x.y:
			_draw_grandstand(gx, t)
	var minute: int = f["minute"]
	if minute >= CROWD_FROM and minute < CROWD_TO:
		for i in _windows.size():  # the windows: a spectator waving from each, in step with the tick
			var w: Vector3 = _windows[i]
			if w.x < range_x.x or w.x > range_x.y:
				continue
			var look := int(w.z)
			var arms: int = 2 + ((int(t / 6.0) + look) % 2)
			_who(w.x, w.y, ParadeSprites.SHIRTS[look % ParadeSprites.SHIRTS.size()], ParadeSprites.PANTS[look % ParadeSprites.PANTS.size()], look % 4, look % 5, 4 if look % 4 == 0 else 0, 0, arms, 0)


func _draw_grandstand(gx: float, t: float) -> void:
	var gy: float = _ground - 62.0
	_blit(_sprites.get_sprite("grandstand"), gx, gy)
	var rain: bool = bool(_frame["rain"])
	var frame := (int(t / 7.0)) % 2
	var strip: Dictionary = _sprites.get_sprite("crowd_%d_%d_%d" % [0, frame, 1 if rain else 0])
	if not strip.is_empty():
		var s: float = float(_sprites.scale)
		for tier in 3:  # three tiers of the crowd, seated: the top of the people only
			var y: float = gy + 44.0 - float(tier) * 14.0
			var x: float = gx + 6.0 + float(tier) * 6.0
			var rest: float = 36.0 - float(tier) * 12.0
			var w: float = 96.0
			draw_texture_rect_region(strip["t"], Rect2(x, y - 9.0, w, 12.0), Rect2(0.0, 8.0 * s, w * s, 12.0 * s))
			draw_texture_rect_region(strip["t"], Rect2(x + w, y - 9.0, rest, 12.0), Rect2(0.0, 8.0 * s, rest * s, 12.0 * s))
	var cam_x: float = gx + 128.0  # the TV camera on its tripod, its lamp blinking
	draw_rect(Rect2(cam_x, gy + 38.0, 2, 20), Color("3a3a42"))
	draw_rect(Rect2(cam_x - 6.0, gy + 30.0, 14, 9), Color("2a2a32"))
	draw_rect(Rect2(cam_x - 9.0, gy + 32.0, 4, 5), Color("5a5a62"))
	draw_rect(Rect2(cam_x + 5.0, gy + 31.0, 2, 2), Color("ff3030") if int(t / 9.0) % 2 == 0 else Color("6a1a1a"))
	draw_rect(Rect2(gx + 100.0, gy + 12.0, 12, 6), Color("ff3030") if int(t / 15.0) % 3 != 0 else Color("5a1a1a"))
	draw_rect(Rect2(gx + 101.0, gy + 13.0, 10, 1), Color("ffb0b0"))


func _draw_crowd(f: Dictionary, range_x: Vector2) -> void:
	var rain: int = 1 if bool(f["rain"]) else 0
	var t: float = f["t"]
	var lo: float = maxf(range_x.x, _left - float(CROWD_REACH))
	var hi: float = minf(range_x.y, _right + float(CROWD_REACH))
	var first: int = floori(lo / float(ParadeSprites.STRIP_W))
	var last: int = floori(hi / float(ParadeSprites.STRIP_W))
	for i in range(first, last + 1):  # a finite range
		var x: float = float(i * ParadeSprites.STRIP_W)
		if _lobby.size.x > 0.0 and x + 96.0 > _lobby.position.x and x < _lobby.end.x:
			continue  # the lobby's frontage is the grandstand's
		var variant: int = posmod(i * 5 + i / 3, 4)
		var frame: int = posmod(int(t / 7.0) + i, 2)
		_blit(_sprites.get_sprite("crowd_%d_%d_%d" % [variant, frame, rain]), x, _ground - 26.0)


# ---- the procession ----

func _draw_moto(x: float, feet: float, t: float, idx: int, head: float) -> void:
	var body: Dictionary = _sprites.get_sprite("moto")
	var wheel: Dictionary = _sprites.get_sprite("wheel")
	var spin: float = head / 7.0
	_blit(body, x - 17.0, feet - 28.0)
	for wx: float in [-12.0, 11.0]:
		_blit_xf(wheel, Vector2(x + wx, feet - 7.0), Vector2(-7.0, -7.0), spin, Vector2.ONE)
	_who(x - 2.0, feet - 12.0, Color("2a3a6a"), Color("1a1a2a"), idx % 4, 3, 3, 0, 4, 0)
	var flash: bool = int(t / 3.0 + float(idx)) % 2 == 0  # the light bar alternates red and blue
	var c: Color = Color("ff2a2a") if flash else Color("2a5aff")
	draw_rect(Rect2(x - 5.0, feet - 28.0, 4, 2), c)
	draw_rect(Rect2(x - 1.0, feet - 28.0, 4, 2), Color("2a5aff") if flash else Color("ff2a2a"))
	draw_rect(Rect2(x - 10.0, feet - 33.0, 20, 8), Color(c.r, c.g, c.b, 0.16))
	draw_rect(Rect2(x + 14.0, feet - 20.0, 7, 4), Color(1.0, 0.95, 0.7, 0.3))  # headlamp glow


## The lead banner between two bearers on poles, its cloth rippling in slices.
func _draw_banner_team(x: float, feet: float, t: float) -> void:
	var cloth: Dictionary = _sprites.get_sprite("banner")
	if cloth.is_empty():
		return
	var s: float = float(_sprites.scale)
	var slice := 14.0
	for k in 12:
		var sy: float = feet - 44.0 + 1.6 * sin(t / 5.0 + float(k) * 0.7)
		draw_texture_rect_region(cloth["t"], Rect2(x - 84.0 + float(k) * slice, sy, slice, 18.0), Rect2(float(k) * slice * s, 0.0, slice * s, 18.0 * s))
	for side: float in [-1.0, 1.0]:
		var step: int = 1 + (int(t / 3.0) + (0 if side < 0.0 else 1)) % 2
		_who(x + side * 90.0, feet, Color("2a5a9a"), Color("2a2a3a"), 1 if side < 0.0 else 2, 0, 0, step, 1, 3)


func _draw_band(x: float, feet: float, t: float, idx: int) -> void:
	var shirt: Color = BAND_SHIRTS[idx % 2]
	var trim: Color = BAND_TRIM[idx % 2]
	var beat: int = int(t / 3.0)
	for row in 2:  # two ranks of five, the back rank a step behind and higher on the street
		for col in 5:
			var m: int = row * 5 + col
			var mx: float = x - 62.0 + float(col) * 19.0 + float(row) * 9.0
			var my: float = feet + 2.0 - float(row) * 3.0 - float((beat + col) % 2)  # the bounce of the step
			var item: int = BAND_ITEMS[m]
			_who(mx, my, shirt, Color("f4f4f8") if idx == 0 else Color("d8dce8"), (m + idx) % 4, m % 5, 1, 1 + (beat + col) % 2, 4 if item != 2 else 0, item)
			if item == 1 and (int(t * 0.55) + m * 3) % 9 == 0:  # a glint off the brass
				draw_rect(Rect2(mx + 5.0, my - 13.0, 2, 2), Color.WHITE)
				draw_rect(Rect2(mx + 4.0, my - 12.5, 4, 1), Color(1.0, 1.0, 0.8, 0.9))
				if _detailed:
					draw_rect(Rect2(mx + 6.0, my - 15.0, 1, 5), Color(1.0, 1.0, 0.8, 0.8))
	for g in 3:  # the colour guard: three flags
		var gx: float = x + 52.0 + float(g) * 17.0
		var step: int = 1 + (beat + g) % 2
		_who(gx, feet + 1.0, trim, shirt.darkened(0.2), g % 4, 2, 4 if g == 1 else 0, step, 1, 3)
		var px: float = gx + 4.0
		var py: float = feet - 17.0
		var sw1: float = 2.4 * sin(t / 4.0 + float(g) * 1.3)
		var sw2: float = 3.6 * sin(t / 4.0 + float(g) * 1.3 + 1.1)
		draw_colored_polygon(PackedVector2Array([Vector2(px, py), Vector2(px + 8, py + sw1), Vector2(px + 16, py + sw2), Vector2(px + 16, py + 5 + sw2), Vector2(px + 8, py + 5 + sw1), Vector2(px, py + 5)]), shirt)
		draw_colored_polygon(PackedVector2Array([Vector2(px, py + 5), Vector2(px + 8, py + 5 + sw1), Vector2(px + 16, py + 5 + sw2), Vector2(px + 16, py + 10 + sw2), Vector2(px + 8, py + 10 + sw1), Vector2(px, py + 10)]), trim)
	var mx2: float = x + 112.0  # the drum major, leading, with the baton in the air
	var toss: float = fposmod(t, 50.0) / 50.0
	_who(mx2, feet + 2.0 - float(beat % 2), Color("f4f4f8"), Color("f4f4f8"), 1, 3, 2, 1 + (beat % 2), 2 + (int(t / 25.0) % 2), 0)
	var lift: float = 40.0 * 4.0 * toss * (1.0 - toss) if toss < 0.85 else 0.0
	var ang: float = toss * TAU * 4.0
	var bc := Vector2(mx2 + 8.0, feet - 20.0 - lift)
	var half := Vector2(cos(ang), sin(ang)) * 6.0
	draw_line(bc - half, bc + half, Color("f4f4f8"), 1.5)
	draw_rect(Rect2(bc.x - half.x - 1.0, bc.y - half.y - 1.0, 2, 2), Color("e8c860"))
	draw_rect(Rect2(bc.x + half.x - 1.0, bc.y + half.y - 1.0, 2, 2), Color("e8c860"))


func _draw_troupe(x: float, feet: float, t: float) -> void:
	for i in 8:  # eight dancers in two lines, kicking and waving pom-poms in a rolling wave
		var phase: int = (int(t / 5.0) + i) % 4
		var dx: float = x - 62.0 + float(i % 4) * 33.0 + float(i / 4) * 16.0
		var dy: float = feet + 2.0 - float(i / 4) * 3.0 - (2.0 if phase == 1 else 0.0)
		var legs: int = 3 if phase == 1 else (1 + phase % 2)
		var arms: int = 1 if phase % 2 == 0 else (2 + (i % 2))
		_who(dx, dy, TROUPE[i % 4], Color("2a2a3a") if i % 2 == 0 else Color("f4f0e4"), i % 4, (i + 1) % 5, 0, legs, arms, 4)
		if phase == 0:  # a flurry of pom-pom sparkles
			draw_rect(Rect2(dx - 7.0, dy - 22.0, 1, 1), Color.WHITE)
			draw_rect(Rect2(dx + 6.0, dy - 21.0, 1, 1), Color("ffe08a"))


func _draw_turkey_float(x: float, feet: float, t: float, head: float) -> void:
	var bx: float = x - 80.0
	var by: float = feet - 58.0
	var jolt: float = sin(head / 9.0) * 0.5  # the float rocks along the road
	var fan: float = 1.0 + 0.14 * sin(t / 6.0)  # the tail fans open and shut
	_blit_xf(_sprites.get_sprite("turkey_tail"), Vector2(bx + 56.0, by + 6.0), Vector2(-54.0, -52.0), -0.08 * sin(t / 6.0), Vector2(fan, fan))
	_blit(_sprites.get_sprite("turkey_body"), bx + 40.0, by - 22.0 + jolt)
	_blit(_sprites.get_sprite("turkey_base"), bx, by + jolt)
	_blit_xf(_sprites.get_sprite("turkey_head"), Vector2(bx + 100.0, by - 8.0 + jolt), Vector2(-12.0, -32.0), 0.12 * sin(t / 4.0), Vector2.ONE)  # the head bobs
	for k in 3:  # leaves drifting off the float
		var age: float = fposmod(t * 0.45 + float(k) * 9.0, 28.0)
		draw_rect(Rect2(bx + 20.0 + float(k) * 54.0 - age * 0.6, by - 6.0 + age * 1.5, 3, 2), CONFETTI[k % 3])


func _draw_wagon(x: float, feet: float, t: float, head: float) -> void:
	var big: Dictionary = _sprites.get_sprite("wheel_big")
	var small: Dictionary = _sprites.get_sprite("wheel")
	var wx: float = x - 40.0
	var tx: float = x + 72.0
	var jolt: float = absf(sin(head / 7.0)) * 0.8
	for ox: float in [-30.0, 28.0]:  # the wagon's wheels turn as the road passes
		_blit_xf(big, Vector2(wx + ox, feet - 12.0), Vector2(-12.0, -12.0), head / 12.0, Vector2.ONE)
	_blit(_sprites.get_sprite("wagon"), wx - 52.0, feet - 50.0 - jolt)
	draw_line(Vector2(wx + 52.0, feet - 20.0), Vector2(tx - 28.0, feet - 20.0), Color("3a3a42"), 2.0)  # the hitch
	_blit_xf(big, Vector2(tx - 14.0, feet - 12.0), Vector2(-12.0, -12.0), head / 12.0, Vector2.ONE)
	_blit_xf(small, Vector2(tx + 24.0, feet - 7.0), Vector2(-7.0, -7.0), head / 7.0, Vector2.ONE)
	_blit(_sprites.get_sprite("tractor"), tx - 35.0, feet - 46.0 - jolt)
	for k in 4:  # puffs from the exhaust
		var age: float = fposmod(t * 0.5 + float(k) * 7.0, 28.0)
		draw_circle(Vector2(tx + 17.0 - age * 0.5, feet - 42.0 - age * 1.0), 1.4 + age * 0.14, Color(0.7, 0.7, 0.72, 0.7 * (1.0 - age / 28.0)))


func _draw_clown_car(x: float, feet: float, t: float, head: float) -> void:
	var cycle: float = fposmod(t, 64.0)
	var honk: bool = cycle < 14.0
	var pop: float = clampf(sin(cycle / 14.0 * PI) * 1.4, 0.0, 1.0) if honk else 0.0  # clowns and doors burst out with each honk
	var shake: float = ((1.0 if int(t) % 2 == 0 else -1.0) * 0.6) if honk else 0.0
	var wheel: Dictionary = _sprites.get_sprite("wheel")
	var cx: float = x - 30.0 + shake
	var cy: float = feet - 34.0
	for k in 3:  # clowns piling out of the roof, behind the body
		_blit(_sprites.get_sprite("clown"), cx + 8.0 + float(k) * 11.0, cy + 10.0 - pop * (12.0 + float(k) * 3.0))
	_blit(_sprites.get_sprite("clown_car"), cx, cy)
	for wx: float in [14.0, 46.0]:
		_blit_xf(wheel, Vector2(cx + wx, feet - 7.0), Vector2(-7.0, -7.0), head / 7.0, Vector2.ONE)
	_blit_xf(_sprites.get_sprite("clown_door"), Vector2(cx + 36.0, cy + 15.0), Vector2(0.0, -4.0), -1.25 * pop, Vector2(1.0 - 0.3 * pop, 1.0))  # the door swings open
	if honk:
		_blit(_sprites.get_sprite("honk"), cx + 36.0, cy - 8.0 - cycle * 0.4)
		draw_rect(Rect2(cx + 44.0, cy + 6.0, 6, 1), Color(0.95, 0.9, 0.3, 0.8))
		draw_rect(Rect2(cx + 46.0, cy + 9.0, 8, 1), Color(0.95, 0.9, 0.3, 0.8))


func _draw_tower_float(x: float, feet: float, t: float) -> void:
	var bx: float = x - 88.0
	var by: float = feet - 62.0
	_blit(_sprites.get_sprite("tower_base"), bx, by)
	var mini: Dictionary = _sprites.tower_mini(tower)  # a miniature of the player's own tower, windows lit
	if not mini.is_empty():
		_blit(mini, x - float(mini["w"]) * 0.5, by + 20.0 - float(mini["h"]))
		for k in 5:  # sparkles round it
			if (int(t / 4.0) + k * 2) % 5 < 2:
				var sx: float = x - 26.0 + float((k * 37) % 53)
				var sy: float = by + 18.0 - float(mini["h"]) * (0.2 + 0.16 * float(k))
				draw_rect(Rect2(sx, sy - 1.0, 1, 3), Color("fff0b0"))
				draw_rect(Rect2(sx - 1.0, sy, 3, 1), Color("fff0b0"))
	for side: float in [-1.0, 1.0]:  # pennants at the corners
		var px: float = x + side * 80.0
		draw_rect(Rect2(px, by - 20.0, 1, 24), Color("c8c8d8"))
		var w: float = sin(t / 5.0 + side)
		draw_colored_polygon(PackedVector2Array([Vector2(px + 1, by - 20), Vector2(px + 13, by - 17 + w * 2.0), Vector2(px + 1, by - 12)]), Color("e8c860") if side < 0.0 else Color("c4412a"))


func _draw_sleigh(x: float, feet: float, t: float) -> void:
	var big := 1.3  # the closing float is the biggest: drawn a third larger about its own middle
	draw_set_transform(Vector2(x, feet), 0.0, Vector2(big, big))
	var sx: float = -154.0
	var sy: float = -84.0
	var rock: float = sin(t / 11.0) * 0.6
	_blit(_sprites.get_sprite("sleigh"), sx, sy + rock)
	var arm: float = sin(t / 4.0)  # the driver waves
	draw_rect(Rect2(sx + 138.0 + arm * 1.5, sy + 24.0 + rock, 3, 7), Color("c4412a"))
	draw_rect(Rect2(sx + 138.0 + arm * 1.5, sy + 22.0 + rock, 3, 3), Color("f0c8a0"))
	for k in 4:  # lanterns hanging from the rim, swinging and glowing: the fly-past's craft, early
		var lx: float = sx + 44.0 + float(k) * 30.0
		var sw: float = sin(t / 7.0 + float(k)) * 2.0
		draw_line(Vector2(lx, sy + 44.0 + rock), Vector2(lx + sw, sy + 52.0 + rock), Color("5a4a3a"), 1.0)
		draw_rect(Rect2(lx + sw - 2.0, sy + 52.0 + rock, 5, 6), Color("ffcc5a"))
		draw_rect(Rect2(lx + sw - 4.0, sy + 50.0 + rock, 9, 10), Color(1.0, 0.8, 0.35, 0.18))
	var frame: int = int(t / 4.0) % 2
	var trot: float = absf(sin(t / 4.0)) * 1.5
	var reins_from := Vector2(sx + 176.0, sy + 31.0 + rock)
	for k in 2:  # two reindeer, their noses glowing, trotting
		var rx: float = 72.0 + float(k) * 48.0
		_blit(_sprites.get_sprite("reindeer_a" if (frame + k) % 2 == 0 else "reindeer_b"), rx - 22.0, -40.0 - trot)
		draw_rect(Rect2(rx + 15.0, -33.0 - trot, 6, 6), Color(1.0, 0.2, 0.2, 0.25))
		draw_line(reins_from, Vector2(rx - 8.0, -28.0 - trot), Color("e8c860"), 1.0)
		reins_from = Vector2(rx + 10.0, -28.0 - trot)
	for k in 10:  # snow sparkling about the drifts
		var age: float = fposmod(t * 0.6 + float(k) * 5.0, 40.0)
		draw_rect(Rect2(sx + 10.0 + float((k * 53) % 190) - age * 0.2, sy - 10.0 + age * 1.1, 1, 1), Color(1, 1, 1, 0.9))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---- balloons: the handlers and ropes belong to the street, the balloon to the sky ----

## One balloon's pose at tick t: where it hangs, how it sways, dips and leans in a gust, and where the ropes tie on.
func _balloon_pose(x: float, t: float, v: int, serial: int) -> Dictionary:
	var gust: float = ParadeTable.gust(t, serial)
	var bob: float = 3.0 * sin(t / 9.0 + float(serial) * 1.7)
	var sway: float = 0.04 * sin(t / 13.0 + float(serial) * 2.3) - 0.11 * gust
	var pivot := Vector2(x, _ground - 62.0 + bob + 9.0 * gust)  # the balloon swings about a point just above its ropes
	var sprite: Dictionary = _sprites.get_sprite(ParadeTable.BALLOON_KEYS[v])
	var anchors: Array[Vector2] = []
	if not sprite.is_empty():
		for a: Vector2 in sprite["anchors"]:
			anchors.append(pivot + Vector2(a.x - 50.0, a.y - 100.0).rotated(sway))
	return {"gust": gust, "pivot": pivot, "angle": sway, "anchors": anchors}


func _draw_handlers(x: float, feet: float, t: float, v: int, serial: int) -> void:
	var pose := _balloon_pose(x, t, v, serial)
	var anchors: Array = pose["anchors"]
	if anchors.is_empty():
		return
	var n: int = ParadeTable.TEAM_SIZES[v]
	var jacket: Color = ParadeTable.TEAMS[v]
	var lean: float = -0.32 * float(pose["gust"]) + 0.06  # leaning back in a gust, a little forward otherwise
	var beat: int = int(t / 3.0)
	for k in n:  # the team, spread along the street under the balloon, in matching jackets
		var hx: float = x + (float(k) - float(n - 1) * 0.5) * 14.5
		var hy: float = feet + float(k % 2) * 2.0
		var hand := Vector2(hx + 2.0 * cos(lean) + 16.0 * sin(lean), hy + 2.0 * sin(lean) - 16.0 * cos(lean))
		var anchor: Vector2 = anchors[clampi(k * anchors.size() / n, 0, anchors.size() - 1)]
		draw_line(hand, anchor, Color("b0a078"), 1.0)  # a taut rope
		if _detailed:
			draw_line(hand + Vector2(1, 0), anchor + Vector2(1, 0), Color(0.95, 0.9, 0.75, 0.55), 1.0)
		var who: Dictionary = _sprites.person(jacket, Color("2a2a3a"), k % 4, (k * 2) % 5, 4 if k % 2 == 0 else 3, 1 + (beat + k) % 2, 1, 0)
		draw_set_transform(Vector2(hx, hy), lean, Vector2.ONE)
		draw_texture_rect(who["t"], Rect2(-5.0, -18.0, 10.0, 18.0), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---- the sky half ----

func _draw_sky() -> void:
	var f: Dictionary = _frame_of()
	if not bool(f["passing"]) or MotionSettings.is_reduced():
		return
	var t: float = f["t"]
	var head: float = f["head"]
	var range_x := _view_range()
	var items: Array = f["items"]
	var shadow: Dictionary = _sprites.get_sprite("shadow")
	for i in items.size():
		var it: Dictionary = items[i]
		var x: float = head - float(it["off"])
		if String(it["k"]) == "balloon" and x + 80.0 >= range_x.x and x - 80.0 <= range_x.y:
			var v: int = int(it["v"])
			var pose := _balloon_pose(x, t, v, i)
			var sprite: Dictionary = _sprites.get_sprite(ParadeTable.BALLOON_KEYS[v])
			if sprite.is_empty():
				continue
			var pivot: Vector2 = pose["pivot"]
			if not shadow.is_empty():  # the shadow falls on the facade only: it darkens the lit windows behind the balloon
				var sx: float = pivot.x - 50.0 + 9.0
				var sy: float = pivot.y - 100.0 + 10.0
				var from: float = maxf(sx, _left)
				var to: float = minf(sx + 100.0, _right)
				if to > from:
					draw_texture_rect_region(shadow["t"], Rect2(from, sy, to - from, 112.0), Rect2(from - sx, 0.0, to - from, 112.0))
			_blit_xf(sprite, pivot, Vector2(-50.0, -100.0), float(pose["angle"]), Vector2.ONE)
		if BURST_KINDS.has(String(it["k"])) and _lobby_centre() >= 0.0:
			_draw_burst(x, _lobby_centre(), float(f["speed"]), i)


func _lobby_centre() -> float:
	var span: Array = tower.floors.lobby_span()
	if span.is_empty():
		return -1.0
	return float((span[0] + span[1] + 1) * VC.CELL_W) * 0.5


## Confetti from the grandstand's cannons as an item's centre passes the lobby: fixed pieces from integer hashes, falling by a fixed arc.
func _draw_burst(item_x: float, cannon_x: float, speed: float, serial: int) -> void:
	if speed <= 0.0:
		return
	var age: float = (item_x - cannon_x) / speed
	if age < 0.0 or age > BURST_TICKS:
		return
	for cannon in 2:  # two cannons, one each side of the grandstand's sign
		var origin := Vector2(cannon_x + (-38.0 if cannon == 0 else 38.0), _ground - 66.0)
		for i in BURST_PIECES / 2:
			var piece: Array = ParadeTable.confetti_piece(i + serial * 3 + cannon * 31)
			var px: float = origin.x + float(piece[0]) * age * 0.85
			var py: float = origin.y + float(piece[1]) * age * 0.85 + 0.05 * age * age
			var c: Color = CONFETTI[int(piece[2])]
			if age > BURST_TICKS - 10.0:
				c.a = (BURST_TICKS - age) / 10.0
			var ribbon: bool = i % 4 == 0  # every fourth piece is a streamer, the rest flutter between two shapes
			var r: Rect2
			if ribbon:
				r = Rect2(roundf(px), roundf(py), 2, 7)
			elif (i + int(age / 3.0)) % 2 == 0:
				r = Rect2(roundf(px), roundf(py), 3, 3)
			else:
				r = Rect2(roundf(px), roundf(py), 4, 2)
			draw_rect(r, c)
