extends Node2D
## New Year's Eve dressing (#541): string lights and a party glow in the lobby and on the hotel floors, a countdown banner on
## the tower face from 23:50, confetti down the facade and party hats in the hotel windows at midnight, taxis and limos
## arriving at the kerb, and streamers left on the lobby floor until housekeeping clears them. Our own design, drawn by code in
## whole-pixel rects. View-only and deterministic: everything comes from the sim's clock and New Year state and from fixed tables
## (no random numbers); the only free-running value is the wall-clock seconds that twinkle the bulbs and drive the confetti,
## which the sim never sees. It saves nothing. The renderer adds one instance in front of the rooms.

const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const MotionSettings := preload("res://scripts/view/motion_settings.gd")
const Hotel := preload("res://scripts/sim/hotel.gd")

const LIGHTS_FROM := 1020  ## 17:00: the lights come on.
const LIGHTS_TO := 420  ## 07:00 on New Year's Day: and go off.
const COUNTDOWN_FROM := 1430  ## 23:50: the banner counts the minutes.
const COUNTDOWN_TO := 1440
const GREETING_TO := 45  ## The banner greets until 00:45.
const HATS_TO := 180  ## Party hats in the windows from midnight to 03:00.
const CONFETTI_SECONDS := 30.0  ## Wall seconds of falling confetti after the volley starts.
const REDRAW_HZ := 12.0
const CONFETTI_DETAILED := 300
const CONFETTI_CLASSIC := 140

const BULBS: Array[Color] = [Color("ffcf6a"), Color("ff6f91"), Color("8ad0ff"), Color("b6f08a"), Color("e8a0ff"), Color("fff0b8")]
const CONFETTI: Array[Color] = [Color("ffcf6a"), Color("e6edf8"), Color("ff6f91"), Color("fff0b8"), Color("8ad0ff"), Color("ffb62e")]
const STREAMER: Array[Color] = [Color("ff6f91"), Color("ffcf6a"), Color("8ad0ff"), Color("e8a0ff"), Color("b6f08a")]
const HATS: Array[Color] = [Color("ff6f91"), Color("ffcf6a"), Color("8ad0ff"), Color("e8a0ff")]

## Arrivals: [minute the car pulls up, 0 taxi or 1 limo, 0 left kerb or 1 right kerb, guests]. Fixed; how many are shown scales
## with the night's guests (see arrivals_shown).
const ARRIVALS: Array = [
	[1080, 0, 0, 2], [1095, 1, 1, 3], [1112, 0, 1, 2], [1130, 0, 0, 1], [1146, 1, 0, 3], [1163, 0, 1, 2],
	[1180, 0, 0, 2], [1197, 1, 1, 3], [1214, 0, 0, 1], [1231, 0, 1, 2], [1248, 1, 0, 3], [1265, 0, 1, 2],
	[1282, 0, 0, 2], [1299, 1, 1, 3], [1316, 0, 0, 1], [1333, 0, 1, 2], [1350, 1, 0, 2], [1366, 0, 1, 1],
]
const ARRIVE_MIN := 6  ## Minutes to roll in, then the guests step out, then the car leaves.
const DWELL_MIN := 8
const LEAVE_MIN := 6

## A 3 x 5 pixel font: each glyph is five rows of three bits, top row first.
const GLYPHS: Dictionary = {
	"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [7, 1, 7, 4, 7], "3": [7, 1, 7, 1, 7], "4": [5, 5, 7, 1, 1],
	"5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 1, 1], "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7],
	"H": [5, 5, 7, 5, 5], "A": [2, 5, 7, 5, 5], "P": [7, 5, 7, 4, 4], "Y": [5, 5, 2, 2, 2], "N": [5, 7, 7, 7, 5],
	"E": [7, 4, 7, 4, 7], "W": [5, 5, 7, 7, 5], "R": [6, 5, 6, 5, 5], " ": [0, 0, 0, 0, 0],
}

var tower: Object = null  ## The Tower, for its clock, hotel and New Year state.
var _roof_y: float = 0.0
var _left: float = 0.0
var _right: float = 0.0
var _ground_y: float = 0.0
var _rects: Array[Rect2] = []  ## Hotel room rects, with _ids their room ids.
var _ids: Array[int] = []
var _lobby := Rect2()
var _rects_revision: int = -1
var _t: float = 0.0  ## Wall seconds, for the twinkle.
var _confetti_t: float = -1.0  ## Wall seconds since midnight's volley began, or -1.
var _redraw_step: int = -1  ## The last twelfth of a second drawn.
var _seen_volleys: int = -1
var _minute_override: int = -1  ## A capture holds the clock's minute here.
var _force: bool = false  ## A capture draws the decorations whatever the sim says.
var _force_streamers: bool = false
var _view := Rect2(-1.0e7, -1.0e7, 2.0e7, 2.0e7)  ## The camera's world rect, padded: what _draw bothers to draw (unbounded until the renderer follows).
var _view_drawn := Vector2.ZERO  ## The view's centre at the last draw: a big pan redraws before the twinkle's next step.
const VIEW_PAD := 160.0


## Where the tower is, in world pixels: the top of its highest floor, its edges and the ground.
func set_scene(roof_y: float, tower_left: float, tower_right: float, ground_y: float) -> void:
	_roof_y = roof_y
	_left = tower_left
	_right = tower_right
	_ground_y = ground_y
	queue_redraw()


## The renderer hands over the camera's centre and view size each frame; only decorations inside it (plus a pad) are drawn.
func follow(camera_pos: Vector2, view_size: Vector2) -> void:
	_view = Rect2(camera_pos - view_size * 0.5, view_size).grow(VIEW_PAD)
	if visible and camera_pos.distance_to(_view_drawn) > VIEW_PAD * 0.5:
		queue_redraw()


## Holds the picture at a minute of the day with the decorations on (for captures).
func hold(minute: int, streamers: bool = false, confetti_seconds: float = -1.0) -> void:
	_force = true
	_minute_override = minute
	_force_streamers = streamers
	_confetti_t = confetti_seconds
	visible = true
	queue_redraw()


func _minute() -> int:
	if _minute_override >= 0:
		return _minute_override
	return int(tower.clock.minute_of_day()) if tower != null else 720


## True when the decorations are up: from 17:00 on New Year's Eve to 07:00 on New Year's Day.
func _lights_on(minute: int) -> bool:
	if _force:
		return true
	if tower == null:
		return false
	var ny: Object = tower.new_year
	if ny.is_active():
		return minute >= LIGHTS_FROM or minute < 300
	return ny.is_after() and minute < LIGHTS_TO


## How many of the ARRIVALS show on a night of `guests` asking for rooms: at least 6, at most all.
static func arrivals_shown(guests: int) -> int:
	return clampi(guests / 2, 6, ARRIVALS.size())


## Where in its visit the arrival is at `minute`, 0 to 1 over its whole run, or -1 when it is not here.
static func arrival_progress(arrival: Array, minute: int) -> float:
	var age: int = minute - int(arrival[0])
	var total: int = ARRIVE_MIN + DWELL_MIN + LEAVE_MIN
	if age < 0 or age > total:
		return -1.0
	return float(age) / float(total)


## The text of the banner at `minute`: the minutes left, then the greeting, "" when it is down.
static func banner_text(minute: int) -> String:
	if minute >= COUNTDOWN_FROM and minute < COUNTDOWN_TO:
		return str(COUNTDOWN_TO - minute)
	if minute >= 0 and minute < GREETING_TO:
		return "HAPPY NEW YEAR"
	return ""


static func text_width(text: String, scale: int) -> int:
	return maxi(text.length() * 4 * scale - scale, 0)


## Pixel text: `text` in the 3 x 5 font, `scale` drawn pixels to a font pixel, from the top-left `at`.
func _text(text: String, at: Vector2, scale: int, color: Color) -> void:
	var x: float = at.x
	for ch in text:
		var rows: Array = GLYPHS.get(ch, GLYPHS[" "])
		for row in 5:
			for col in 3:
				if (int(rows[row]) >> (2 - col)) & 1 == 1:
					draw_rect(Rect2(x + col * scale, at.y + row * scale, scale, scale), color)
		x += 4 * scale


func _process(delta: float) -> void:
	if tower == null:
		return
	_t += delta
	var ny: Object = tower.new_year
	var volleys: int = int(ny.volleys())
	if _seen_volleys < 0:
		_seen_volleys = volleys  # a loaded game does not replay the confetti
	elif volleys != _seen_volleys:
		_seen_volleys = volleys
		_confetti_t = 0.0
	if _confetti_t >= 0.0 and _minute_override < 0:
		_confetti_t += delta
		if _confetti_t > CONFETTI_SECONDS:
			_confetti_t = -1.0
	var dressed: bool = _lights_on(_minute()) or bool(ny.streamers()) or _confetti_t >= 0.0
	if visible != dressed:
		visible = dressed
	if dressed:
		var step: int = int(_anim() * REDRAW_HZ)  # the twinkle needs a dozen pictures a second, not one per frame
		if step != _redraw_step:
			_redraw_step = step
			queue_redraw()


## The clock the bulbs, banner and party hats animate by: frozen with "Reduce flashing and motion" (#614), so they stay steady.
func _anim() -> float:
	return 0.0 if MotionSettings.is_reduced() else _t


## The confetti's flutter clock: still with the option on, and the pieces fall at half speed (#614).
func _flip_clock() -> float:
	return 0.0 if MotionSettings.is_reduced() else _confetti_t


func _fall() -> float:
	return 0.5 if MotionSettings.is_reduced() else 1.0


func _refresh_rects() -> void:
	var revision: int = int(tower.rooms.layout_revision) if tower != null else 0
	if revision == _rects_revision and not _rects.is_empty():
		return
	_rects_revision = revision
	_rects.clear()
	_ids.clear()
	if tower == null:
		return
	for id: int in tower.rooms.room_ids():
		if Hotel.is_hotel_kind(tower.rooms.kind_of(id)):
			var run: Array[int] = tower.grid.run_of(id)
			if run.size() == 3:
				_ids.append(id)
				_rects.append(Rect2(run[1] * VC.CELL_W, VC.floor_to_row(run[0]) * VC.CELL_H, run[2] * VC.CELL_W, VC.CELL_H))
	var span: Array = tower.floors.lobby_span()
	_lobby = Rect2()
	if not span.is_empty():
		_lobby = Rect2(span[0] * VC.CELL_W, VC.floor_to_row(span[2]) * VC.CELL_H, (span[1] - span[0] + 1) * VC.CELL_W, span[2] * VC.CELL_H)


func _draw() -> void:
	if tower == null:
		return
	var minute: int = _minute()
	var detailed: bool = ViewSettings.detailed_graphics
	_refresh_rects()
	_view_drawn = _view.get_center() if _view.size.x < 1.0e6 else Vector2.ZERO
	var streamers: bool = _force_streamers or bool(tower.new_year.streamers())
	if _lights_on(minute):
		_draw_glow(minute, detailed)
		_draw_lights(detailed)
		_draw_arrivals(minute, detailed)
		_draw_banner(minute, detailed)
		_draw_hats(minute, detailed)
	if streamers:
		_draw_streamers(detailed)
	if _confetti_t >= 0.0:
		_draw_confetti(detailed)


## A warm party tint over the lobby and each hotel floor, breathing slowly.
func _draw_glow(minute: int, detailed: bool) -> void:
	var late: float = 1.0 if (minute >= 1260 or minute < 300) else 0.7
	var pulse: float = 0.5 + 0.5 * sin(_t * 1.6)
	var alpha: float = (0.06 + 0.03 * pulse) * late
	var warm := Color(1.0, 0.78, 0.4, alpha)
	var rose := Color(1.0, 0.45, 0.65, alpha * 0.8)
	if _lobby.size.x > 0.0:
		draw_rect(_lobby, warm)
		if detailed:
			draw_rect(Rect2(_lobby.position.x, _lobby.position.y, _lobby.size.x, _lobby.size.y * 0.5), Color(rose, alpha * 0.7))
	for i in _rects.size():
		if _view.intersects(_rects[i]):
			draw_rect(_rects[i], warm if i % 2 == 0 else rose)


## Swags of bulbs along the lobby ceiling and under each hotel floor's roof line.
func _draw_lights(detailed: bool) -> void:
	if _lobby.size.x > 0.0:
		var rows: int = 2 if _lobby.size.y > VC.CELL_H * 1.5 else 1
		for k in rows:
			_swag(_lobby.position.x + 2.0, _lobby.end.x - 2.0, _lobby.position.y + 4.0 + k * 9.0, 22.0, 5.0, k * 3, detailed)
	for i in _rects.size():
		var r: Rect2 = _rects[i]
		if not _view.intersects(r):
			continue
		_swag(r.position.x + 1.0, r.end.x - 1.0, r.position.y + 3.0, 14.0, 3.0, i, detailed)


## One string: a drooping line of bulbs from x0 to x1 hung at y, sagging `sag` pixels every `span` pixels.
func _swag(x0: float, x1: float, y: float, span: float, sag: float, phase: int, detailed: bool) -> void:
	var x: float = x0
	var n: int = 0
	var wire := Color(0.12, 0.10, 0.14, 0.9)
	var step: float = 4.0 if detailed else 6.0
	var from_x: float = _view.position.x
	var to_x: float = _view.end.x
	if y > _view.end.y or y + sag + 4.0 < _view.position.y:
		return
	while x < x1:
		var w: float = minf(span, x1 - x)
		if x + w < from_x or x > to_x:
			x += span
			n += 1
			continue
		var px: float = x
		var run_x: float = 0.0  # the wire is one pixel a column: merge each level stretch into one rect
		var run_y: float = 0.0
		var run_w: int = 0
		while px < x + w:
			var u: float = (px - x) / maxf(span, 1.0)
			var wy: float = roundf(y + sag * 4.0 * u * (1.0 - u))
			var wx: float = roundf(px)
			if run_w > 0 and wy == run_y and wx == run_x + run_w:
				run_w += 1
			else:
				if run_w > 0:
					draw_rect(Rect2(run_x, run_y, run_w, 1), wire)
				run_x = wx
				run_y = wy
				run_w = 1
			px += 1.0
		if run_w > 0:
			draw_rect(Rect2(run_x, run_y, run_w, 1), wire)
		var bx: float = x
		var k: int = 0
		while bx < x + w:
			var u2: float = (bx - x) / maxf(span, 1.0)
			var by: float = y + sag * 4.0 * u2 * (1.0 - u2) + 1.0
			var lit: bool = (int(_anim() * 3.0) + n * 2 + k + phase) % 4 != 0
			var color: Color = BULBS[(n + k + phase) % BULBS.size()]
			color.a = 1.0 if lit else 0.35
			draw_rect(Rect2(roundf(bx), roundf(by), 2, 2), color)
			if detailed and lit:
				draw_rect(Rect2(roundf(bx) - 2.0, roundf(by) - 2.0, 6, 6), Color(color, 0.12))
			bx += step
			k += 1
		x += span
		n += 1


## The banner across the tower's face just under the roof: the minutes to midnight from 23:50, the greeting after.
func _draw_banner(minute: int, detailed: bool) -> void:
	var text: String = banner_text(minute)
	if text == "" or _right <= _left:
		return
	var greeting: bool = text.length() > 3
	var scale: int = 2 if greeting else 4
	var w: int = text_width(text, scale) + 16
	var h: int = 5 * scale + 12 + (0 if greeting else 8)
	var cx: float = (_left + _right) * 0.5
	var x0: float = roundf(cx - w * 0.5)
	var y0: float = _roof_y + 8.0
	draw_rect(Rect2(x0 - 2, y0 - 2, w + 4, h + 4), Color("ffcf6a"))
	draw_rect(Rect2(x0, y0, w, h), Color("1a1426"))
	draw_rect(Rect2(x0 + 2, y0 + 2, w - 4, 1), Color(1.0, 0.82, 0.4, 0.5))
	var tone: Color = Color("fff0b8") if greeting or int(_anim() * 4.0) % 2 == 0 else Color("ffcf6a")
	if greeting:
		_text(text, Vector2(x0 + 8, y0 + 6), scale, tone)
	else:
		_text("NEW YEAR", Vector2(roundf(cx - text_width("NEW YEAR", 1) * 0.5), y0 + 3), 1, Color("e6edf8"))
		_text(text, Vector2(roundf(cx - text_width(text, scale) * 0.5), y0 + 10), scale, tone)
	var bulbs: int = int(w / 6)  # chasing bulbs round the frame
	for i in bulbs:
		var lit: bool = (i + int(_anim() * 6.0)) % 3 != 0
		var c: Color = BULBS[i % BULBS.size()]
		c.a = 1.0 if lit else 0.3
		draw_rect(Rect2(x0 - 2 + i * 6, y0 - 4, 2, 2), c)
		draw_rect(Rect2(x0 - 2 + i * 6, y0 + h + 2, 2, 2), c)
		if detailed and lit:
			draw_rect(Rect2(x0 - 3 + i * 6, y0 - 5, 6, 6), Color(c, 0.14))
	draw_rect(Rect2(x0 + 4, y0 - 8, 1, 6), Color("3a2e44"))  # the cords it hangs from
	draw_rect(Rect2(x0 + w - 5, y0 - 8, 1, 6), Color("3a2e44"))


## Party guests in the windows of occupied hotel rooms after midnight: a head, a cone hat with a bobble, a raised arm.
func _draw_hats(minute: int, detailed: bool) -> void:
	if not _force and (minute >= HATS_TO):
		return
	if not _force and minute >= 300:
		return
	for i in _rects.size():
		var r: Rect2 = _rects[i]
		if not _view.intersects(r):
			continue
		if not _force and int(tower.hotel.state_of(_ids[i])) != Hotel.STAYING:
			continue
		var guests: int = 2 if r.size.x >= 40.0 else 1
		for g in guests:
			var cx: float = r.position.x + r.size.x * (0.3 + 0.4 * g) if guests == 2 else r.position.x + r.size.x * 0.5
			var bob: int = 1 if (int(_anim() * 3.0) + i + g) % 2 == 0 else 0
			var base: float = r.end.y - VC.SLAB_H - 1.0 - bob
			var hat: Color = HATS[(i + g) % HATS.size()]
			draw_rect(Rect2(cx - 2, base - 9, 4, 4), Color("e9bfa0"))  # head
			draw_rect(Rect2(cx - 2, base - 5, 4, 5), Color(0.2, 0.2, 0.32))  # body
			draw_rect(Rect2(cx - 1, base - 13, 2, 1), Color.WHITE)  # bobble
			draw_rect(Rect2(cx - 1, base - 12, 2, 1), hat)
			draw_rect(Rect2(cx - 2, base - 11, 4, 2), hat)  # the cone widens
			var up: bool = (int(_anim() * 4.0) + i * 3 + g) % 3 != 0
			draw_rect(Rect2(cx + 2, base - (9 if up else 5), 1, 4), Color("e9bfa0"))  # the arm
			if detailed:
				draw_rect(Rect2(cx + 3, base - 11 - bob * 2, 1, 1), Color("fff0b8"))  # a glass raised


## Streamers along the lobby floor, and a few balloons tied by the doors.
func _draw_streamers(detailed: bool) -> void:
	if _lobby.size.x <= 0.0:
		return
	var y: float = _lobby.end.y - VC.SLAB_H - 1.0
	var pieces: int = int(_lobby.size.x / 11.0)
	var rise: Array[int] = [0, -1, -2, -1, 0, 1, 0]
	for i in pieces:
		var x: float = _lobby.position.x + 6.0 + float(i) * 11.0 + float((i * 7) % 5)
		var c: Color = STREAMER[(i * 3) % STREAMER.size()]
		for k in 7:
			draw_rect(Rect2(x + k, y + rise[k] + (i % 2), 2, 1), c)
		if i % 3 == 0:
			draw_rect(Rect2(x + 3.0, y - 4.0, 1, 3), Color(c, 0.8))  # a curl standing up
		if detailed and i % 4 == 1:
			draw_rect(Rect2(x - 5, y + 1, 2, 1), Color("e6edf8"))
	for side in 2:
		var bx: float = _lobby.position.x + 12.0 if side == 0 else _lobby.end.x - 24.0
		for b in 3:
			var sway: int = int(sin(_t * 1.3 + b + side) * 2.0)
			var col: Color = HATS[(b + side) % HATS.size()]
			var top: float = y - 30.0 - b * 5.0
			draw_rect(Rect2(bx + b * 4 + sway, top, 5, 6), col)
			draw_rect(Rect2(bx + b * 4 + sway + 1, top + 1, 1, 2), Color(1, 1, 1, 0.6))
			draw_rect(Rect2(bx + b * 4 + sway + 2, top + 6, 1, 20 + b * 5), Color(0.8, 0.8, 0.85, 0.6))


## Taxis and limos at the two kerbs, guests stepping out in party hats and walking in at the lobby's edge.
func _draw_arrivals(minute: int, detailed: bool) -> void:
	if minute < 1080 or minute > 1420 or _lobby.size.x <= 0.0:
		return
	var shown: int = arrivals_shown(int(tower.new_year.guests_asking()))
	if _force and int(tower.new_year.guests_asking()) == 0:
		shown = ARRIVALS.size()
	for n in shown:
		var arrival: Array = ARRIVALS[n]
		var u: float = arrival_progress(arrival, minute)
		if u >= 0.0:
			_draw_car(arrival, u, n, detailed)


func _draw_car(arrival: Array, u: float, n: int, detailed: bool) -> void:
	var limo: bool = int(arrival[1]) == 1
	var right: bool = int(arrival[2]) == 1
	var total: float = float(ARRIVE_MIN + DWELL_MIN + LEAVE_MIN)
	var roll_in: float = float(ARRIVE_MIN) / total
	var leave_at: float = float(ARRIVE_MIN + DWELL_MIN) / total
	var car_len: float = 40.0 if limo else 24.0
	var kerb: float = (_lobby.end.x + 8.0) if right else (_lobby.position.x - 8.0 - car_len)
	var origin: float = kerb + (96.0 if right else -96.0)
	var x: float = kerb
	if u < roll_in:
		x = lerpf(origin, kerb, 1.0 - pow(1.0 - u / roll_in, 2.0))
	elif u > leave_at:
		x = lerpf(kerb, origin, pow((u - leave_at) / (1.0 - leave_at), 2.0))
	var y: float = _ground_y
	var nose: float = x if right else x + car_len - 3.0  # the headlamp end faces the tower
	var glass: Color = Color("8ad0ff") if detailed else Color("6aa0d0")
	if limo:
		draw_rect(Rect2(x, y - 9, car_len, 6), Color("15151c"))
		draw_rect(Rect2(x + 6, y - 12, car_len - 16, 3), Color("1c1c26"))
		for w in 4:
			draw_rect(Rect2(x + 8 + w * 7, y - 11, 5, 2), glass)
		draw_rect(Rect2(x, y - 4, car_len, 1), Color("d8dce8"))  # chrome
		draw_rect(Rect2(x + 1, y - 3, 6, 3), Color("0a0a0e"))
		draw_rect(Rect2(x + car_len - 8, y - 3, 6, 3), Color("0a0a0e"))
	else:
		draw_rect(Rect2(x, y - 8, car_len, 5), Color("f2b61f"))
		draw_rect(Rect2(x + 5, y - 12, car_len - 10, 4), Color("f6c53a"))
		draw_rect(Rect2(x + 7, y - 11, 4, 2), glass)
		draw_rect(Rect2(x + car_len - 11, y - 11, 4, 2), glass)
		draw_rect(Rect2(x + car_len * 0.5 - 3, y - 14, 6, 2), Color("fff7d0"))  # the roof sign
		draw_rect(Rect2(x + 1, y - 3, 5, 3), Color("0a0a0e"))
		draw_rect(Rect2(x + car_len - 6, y - 3, 5, 3), Color("0a0a0e"))
		draw_rect(Rect2(x, y - 5, car_len, 1), Color("1a1a1a"))  # the checker band
	draw_rect(Rect2(nose, y - 7, 3, 2), Color("fff0b8"))  # a headlamp
	if detailed:
		draw_rect(Rect2(nose - 6.0, y - 12.0, 14, 12), Color(1.0, 0.95, 0.7, 0.10))
	if u > roll_in and u < leave_at + 0.02:  # guests step out and walk to the lobby's near edge
		var walk: float = clampf((u - roll_in) / (leave_at - roll_in), 0.0, 1.0)
		var door: float = _lobby.end.x if right else _lobby.position.x
		for g in int(arrival[3]):
			var start: float = x + car_len * 0.5 + (g - 1) * 5
			var gx: float = lerpf(start, door, clampf(walk * 1.4 - g * 0.1, 0.0, 1.0))
			if absf(gx - door) < 2.0:
				continue
			var step: int = (int(_anim() * 6.0) + g) % 2
			draw_rect(Rect2(gx - 2, y - 14, 4, 4), Color("e9bfa0"))
			draw_rect(Rect2(gx - 1, y - 18, 2, 4), HATS[(n + g) % HATS.size()])
			draw_rect(Rect2(gx - 2, y - 10, 4, 6), Color(0.18, 0.18, 0.3) if g % 2 == 0 else Color(0.5, 0.15, 0.3))
			draw_rect(Rect2(gx - 2 + step, y - 4, 1, 4), Color("101018"))
			draw_rect(Rect2(gx + 1 - step, y - 4, 1, 4), Color("101018"))
			if g == 0:
				draw_rect(Rect2(gx + 3, y - 6, 4, 5), Color("6b4a2c"))  # a suitcase


## Confetti falling down the facade: positions are a pure function of the index and the seconds since midnight.
func _draw_confetti(detailed: bool) -> void:
	if _right <= _left:
		return
	var count: int = CONFETTI_DETAILED if detailed else CONFETTI_CLASSIC
	var height: float = _ground_y - _roof_y + 60.0
	var width: float = _right - _left + 40.0
	var fade: float = clampf((CONFETTI_SECONDS - _confetti_t) / 4.0, 0.0, 1.0)
	for i in count:
		var h1: float = float((i * 37 + 11) % 97) / 97.0
		var h2: float = float((i * 53 + 5) % 89) / 89.0
		var h3: float = float((i * 29 + 3) % 83) / 83.0
		var y: float = _roof_y - 50.0 + fmod(h3 * height + _confetti_t * (26.0 + 30.0 * h2) * _fall(), height)
		var x: float = _left - 20.0 + h1 * width + sin(_confetti_t * (1.5 + h2) + h3 * 6.28) * 6.0
		var c: Color = CONFETTI[i % CONFETTI.size()]
		c.a = fade
		var flat: bool = (int(_flip_clock() * 6.0) + i) % 2 == 0
		draw_rect(Rect2(roundf(x), roundf(y), 4 if flat else 2, 2 if flat else 4), c)
		if detailed and i % 5 == 0:
			draw_rect(Rect2(roundf(x) + 1.0, roundf(y) + 1.0, 1, 1), Color(1, 1, 1, 0.7 * fade))
