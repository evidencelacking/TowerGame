extends Node2D
## The fireworks layer: the wedding volley (#33) and the Fourth of July shows (#540), reusable for any other volley
## (#541 plays its midnight one through VOLLEY). Our own design, drawn by code in whole-pixel rects. It is cosmetic and
## view-only: every burst comes from fixed tables (no random numbers), it reads nothing from the sim but being started and
## the tower's outline, and it saves nothing.
##
## Shows (play(show)):
##  WEDDING  14 plain rings over the upper sky (the original volley, unchanged).
##  HOSTED   the tower's own roof show: 52 bursts of six kinds (peony, willow, crossette, crackle, heart, star) rising as
##           comets from the roof and opening over the tower's columns, red, white and blue first, then a 22-burst finale
##           barrage that overlaps itself and fills the sky.
##  CITY     a small distant show behind the tower near the horizon.
##  VOLLEY   a short roof volley of 12 bursts with a three-burst finale, for midnight.
## HOSTED and VOLLEY also tint the sky, smoke the sky, light the facing windows and cheer a crowd on the roof. The renderer
## runs two instances: the back one (behind the rooms) draws sky, comets, bursts and smoke; the front one (`lead` set to the
## back one, in front of the rooms) draws the lit windows and the crowd. Both read one clock.

const Burst := preload("res://scripts/view/firework_burst.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const VC := preload("res://scripts/view/view_consts.gd")
const MotionSettings := preload("res://scripts/view/motion_settings.gd")

enum Show { WEDDING, HOSTED, CITY, VOLLEY }
enum Look { PATRIOTIC, GOLD }  ## The colours and burst mix of a holiday show: red, white and blue (July), or gold and silver (New Year, #541).

# The wedding volley (kept as it was).
const BURSTS := 14  ## How many bursts in the volley.
const GAP := 0.55  ## Seconds between one burst starting and the next.
const LIFE := 1.8  ## Seconds a burst lasts.
const SPARKS := 18
const RADIUS := 70.0  ## World pixels a spark flies at most.
const SIZE := 3  ## Drawn pixels per spark.
const COLORS: Array[Color] = [Color("ffd27a"), Color("ff7a8a"), Color("8ad0ff"), Color("b6f08a"), Color("e8a0ff")]
## Where each burst opens, as shares of the view (x, y): spread over the upper sky.
const SPOTS: Array[Vector2] = [
	Vector2(0.50, 0.22), Vector2(0.28, 0.30), Vector2(0.72, 0.28), Vector2(0.40, 0.14), Vector2(0.62, 0.16), Vector2(0.18, 0.18), Vector2(0.84, 0.20),
]

# The holiday shows. Colours: red, white, blue, gold (the willows' own).
const RWB: Array[Color] = [Color("ff3b45"), Color("f6f7ff"), Color("4a84ff"), Color("ffcf6a")]
const GOLD := 3
## New Year's gold and silver: gold, silver, champagne, and the willows' deep gold (index 3, GOLD, as for the other look).
const GOLD_SILVER: Array[Color] = [Color("ffcf6a"), Color("e6edf8"), Color("fff0b8"), Color("ffb62e")]
const GOLD_KIND_TAB: Array[int] = [1, 3, 0, 1, 3, 2, 1, 0, 3, 1]  ## Willow, crackle (glitter), peony, crossette by n: mostly willows and glitter.
const COMET := Color("ffe2a8")
const SHOWS: Dictionary = {
	Show.HOSTED: {"bursts": 52, "main": 30, "gap": 0.55, "pause": 1.0, "fgap": 0.1, "rise": 0.9, "radius": 104.0},
	Show.VOLLEY: {"bursts": 12, "main": 9, "gap": 0.5, "pause": 0.6, "fgap": 0.16, "rise": 0.8, "radius": 90.0},
	Show.CITY: {"bursts": 18, "main": 18, "gap": 0.8, "pause": 0.0, "fgap": 0.8, "rise": 0.55, "radius": 44.0},
}
const KIND_TAB: Array[int] = [0, 0, 1, 2, 0, 3, 0, 1, 2, 0]  ## Burst kind by n: mostly peonies, some willows and crossettes.
const COLOR_TAB: Array[int] = [0, 1, 2, 2, 0, 1, 0, 2, 1, 2]  ## Red, white, blue, in a scrambled run.
const X_TAB: Array[float] = [0.50, 0.22, 0.78, 0.36, 0.64, 0.12, 0.88, 0.44, 0.28, 0.70, 0.56]  ## Share across the span.
const UP_TAB: Array[float] = [190.0, 270.0, 160.0, 330.0, 230.0, 130.0, 300.0]  ## Pixels above the roof the burst opens.
const CITY_UP_TAB: Array[float] = [90.0, 150.0, 120.0, 190.0, 110.0, 170.0, 140.0]  ## Pixels above the horizon.
const FINALE_UP_TAB: Array[float] = [200.0, 270.0, 330.0, 160.0, 240.0]  ## The finale fills the sky from low to high.
const DRIFT_TAB: Array[float] = [-14.0, 8.0, -6.0, 16.0, 0.0]  ## Sideways offset of a comet's launch from its burst.
const SMOKE_LOBES: Array[Vector3] = [Vector3(-0.5, 0.0, 1.0), Vector3(0.5, 0.2, 0.85), Vector3(0.0, -0.45, 0.75)]
const SMOKE_LIFE := 5.5
const TAIL := 3.0  ## Seconds after the last burst ends that the smoke is still drawn.
const CORE := 0.45  ## Seconds the bright core flash of an opening burst lasts.
const FLASH := 1.1  ## Seconds a burst lights the sky and windows.
## "Reduce flashing and motion" (#614): a burst is a soft glow that swells for SOFT_RISE seconds and then fades, and only bursts
## at least SOFT_GAP seconds after the last kept one open. A kept burst changes brightness twice (the swell, the fade), so at
## most 2 / SOFT_GAP = 2.9 times a second, under MotionSettings.MAX_CHANGES_PER_SECOND.
const SOFT_RISE := 0.3
const SOFT_GAP := 0.7
const TOWER_MARGIN := 16.0
const MIN_SPAN := 240.0  ## A narrow tower still gets a show at least this wide.
const CROWD_IN := 0.5
const CROWD_OUT := 1.5

static var _spec_cache: Dictionary = {}

var lead: Node2D = null  ## Set on the front instance: the back one whose clock it follows.

var _kind: int = Show.WEDDING
var _look: int = Look.PATRIOTIC  ## Which colours the show plays in (the back instance's; the front one reads it from `lead`).
var _elapsed: float = -1.0  ## Seconds since the show began, or -1 when it is not playing.
var _left: float = 0.0
var _top: float = 0.0
var _size := Vector2.ONE
var _has_scene: bool = false
var _roof_y: float = 0.0  ## World y of the top of the highest floor.
var _tower_left: float = 0.0  ## World x of the tower's left and right edges.
var _tower_right: float = 0.0
var _ground_y: float = 0.0
var _spans := PackedInt32Array()  ## Columns (first, last) of the top floors, top first; first > last for an empty floor.
var _glow: float = 0.0  ## 0 to 1: how brightly the bursts light the sky right now.
var _tint: Color = Color.WHITE  ## The colour the sky and windows take, weighted by burst brightness.
var _glow_x: float = 0.0  ## World x of the brightest burst.


## True while the show plays.
func playing() -> bool:
	return _time() >= 0.0


## Total seconds of the wedding volley.
static func duration(show: int = Show.WEDDING) -> float:
	if show == Show.WEDDING:
		return (BURSTS - 1) * GAP + LIFE
	var last: int = burst_count(show) - 1
	return burst_time(show, last) + float(SHOWS[show]["rise"]) + Burst.life(Burst.Kind.WILLOW) + TAIL


## How many bursts a show has.
static func burst_count(show: int) -> int:
	return BURSTS if show == Show.WEDDING else int(SHOWS[show]["bursts"])


## The bursts a show keeps while "Reduce flashing and motion" is on: the first, then each one launched at least SOFT_GAP
## seconds after the last kept one (the wedding volley and the finale barrage thin out; the rest are untouched).
static func soft_bursts(show: int) -> Array[int]:
	var kept: Array[int] = []
	var last: float = -1.0e9
	for n in burst_count(show):
		var t: float = burst_time(show, n)
		if t - last >= SOFT_GAP - 0.0001:
			kept.append(n)
			last = t
	return kept


## How bright a soft burst is, 0 to 1, `age` seconds after it opened and `life` seconds long: it swells, then fades.
static func soft_level(age: float, life: float) -> float:
	if age < 0.0 or age >= life:
		return 0.0
	if age < SOFT_RISE:
		return age / SOFT_RISE
	return 1.0 - (age - SOFT_RISE) / maxf(life - SOFT_RISE, 0.01)


## Seconds into the show that burst `n` is launched.
static func burst_time(show: int, n: int) -> float:
	if show == Show.WEDDING:
		return n * GAP
	var def: Dictionary = SHOWS[show]
	var main: int = def["main"]
	if n < main:
		return n * float(def["gap"])
	return main * float(def["gap"]) + float(def["pause"]) + (n - main) * float(def["fgap"])


## Seconds into the show at which the finale begins.
static func finale_time(show: int) -> float:
	return burst_time(show, int(SHOWS[show]["main"]))


## Everything the layer needs to place and colour burst `n` of a holiday show, from the fixed tables: the launch time, the
## kind (Burst.Kind), the colour index, where it opens (x as a share across the show's span, height in pixels above the
## roof or horizon), its radius and the comet's sideways launch drift.
static func burst(show: int, n: int, look: int = Look.PATRIOTIC) -> Dictionary:
	var def: Dictionary = SHOWS[show]
	var total: int = def["bursts"]
	var main: int = def["main"]
	var base: float = def["radius"]
	var spec: Dictionary = {"t0": burst_time(show, n), "dx": DRIFT_TAB[n % DRIFT_TAB.size()], "finale": n >= main}
	if show == Show.CITY:
		spec["kind"] = [Burst.Kind.PEONY, Burst.Kind.CRACKLE, Burst.Kind.WILLOW, Burst.Kind.PEONY, Burst.Kind.CROSSETTE][n % 5]
		spec["x"] = X_TAB[(n * 5) % X_TAB.size()]
		spec["up"] = CITY_UP_TAB[n % CITY_UP_TAB.size()]
		spec["radius"] = base + float(n % 3) * 6.0
	elif n < main:
		spec["kind"] = KIND_TAB[n % KIND_TAB.size()]
		spec["x"] = X_TAB[(n * 5) % X_TAB.size()]
		spec["up"] = UP_TAB[n % UP_TAB.size()]
		spec["radius"] = base + float(n % 4) * 8.0
	else:
		var f: int = n - main
		var count: int = total - main
		spec["kind"] = [Burst.Kind.PEONY, Burst.Kind.WILLOW, Burst.Kind.CRACKLE, Burst.Kind.CROSSETTE][f % 4]
		spec["x"] = 0.06 + 0.88 * float((f * 7) % count) / float(maxi(count - 1, 1))
		spec["up"] = FINALE_UP_TAB[f % FINALE_UP_TAB.size()]
		spec["radius"] = base + 24.0 + float(f % 3) * 8.0
		if n == total - 2:  # the heart and the star close the show, side by side
			spec["kind"] = Burst.Kind.HEART
			spec["x"] = 0.38
			spec["up"] = 320.0
			spec["radius"] = base + 36.0
		elif n == total - 1:
			spec["kind"] = Burst.Kind.STAR
			spec["x"] = 0.62
			spec["up"] = 320.0
			spec["radius"] = base + 36.0
	if look == Look.GOLD and show != Show.CITY:  # glitter and willows, the finale ending on two stars
		if n >= total - 2:
			spec["kind"] = Burst.Kind.STAR
		elif n >= main:
			spec["kind"] = [Burst.Kind.WILLOW, Burst.Kind.CRACKLE, Burst.Kind.WILLOW][(n - main) % 3]
		else:
			spec["kind"] = GOLD_KIND_TAB[n % GOLD_KIND_TAB.size()]
	var kind: int = spec["kind"]
	var color: int = COLOR_TAB[n % COLOR_TAB.size()]
	if look == Look.GOLD and kind == Burst.Kind.STAR:
		color = n % 2  # a gold star and a silver one
	elif kind == Burst.Kind.WILLOW:
		color = GOLD
	elif kind == Burst.Kind.CRACKLE:
		color = 1
	elif kind == Burst.Kind.HEART:
		color = 0
	elif kind == Burst.Kind.STAR:
		color = 1
	spec["color"] = color
	return spec


## Burst `n` of a show and look from a cache of the table's answers (built on first use): the layer asks for every burst many times a
## frame, and the answer never changes.
static func spec_of(show: int, n: int, look: int) -> Dictionary:
	var key: int = show * 4 + look
	if not _spec_cache.has(key):
		var all: Array[Dictionary] = []
		for k in burst_count(show):
			all.append(burst(show, k, look))
		_spec_cache[key] = all
	return (_spec_cache[key] as Array[Dictionary])[n]


func start() -> void:
	play(Show.WEDDING)


## Begins a show from its first moment.
func play(show: int, look: int = Look.PATRIOTIC) -> void:
	_kind = show
	_look = look
	_elapsed = 0.0
	visible = true
	queue_redraw()


## Jumps the show to `seconds` in (for captures and tests); the next frame draws it.
func seek(seconds: float) -> void:
	_elapsed = maxf(seconds, 0.0)
	visible = true
	queue_redraw()


## Keeps the show over the view the camera sees.
func follow(camera_pos: Vector2, view_size: Vector2) -> void:
	_left = camera_pos.x - view_size.x * 0.5
	_top = camera_pos.y - view_size.y * 0.5
	_size = view_size


## Where the tower is, in world pixels: the top of its highest floor, its left and right edges, the ground, and the column
## span (first, last) of each of the floors below the roof, top first. Without it a show falls back to shares of the view.
func set_scene(roof_y: float, tower_left: float, tower_right: float, ground_y: float, spans: PackedInt32Array) -> void:
	_has_scene = true
	_roof_y = roof_y
	_tower_left = tower_left
	_tower_right = tower_right
	_ground_y = ground_y
	_spans = spans


## The colours of the show now playing.
func _palette() -> Array[Color]:
	return GOLD_SILVER if _look == Look.GOLD else RWB


func _time() -> float:
	return lead._elapsed if lead != null else _elapsed


func _process(delta: float) -> void:
	if lead != null:
		var on: bool = lead.playing() and lead._kind != Show.WEDDING
		if on or visible:
			visible = on
			queue_redraw()
		return
	if _elapsed < 0.0:
		return
	_elapsed += delta
	if _elapsed > duration(_kind):
		_elapsed = -1.0
		visible = false
	queue_redraw()


## One spark's offset in world pixels, `age` seconds into its burst: out along its ray, slowing, then drooping.
static func spark_offset(index: int, age: float) -> Vector2:
	var angle: float = TAU * float(index) / float(SPARKS)
	var reach: float = RADIUS * (1.0 - pow(1.0 - clampf(age / LIFE, 0.0, 1.0), 2.0))
	return Vector2(cos(angle) * reach, sin(angle) * reach + 18.0 * age * age)


func _draw() -> void:
	var t: float = _time()
	if t < 0.0:
		return
	if lead != null:
		_kind = lead._kind
		_look = lead._look
	if _kind == Show.WEDDING:
		if lead == null:
			_draw_wedding(t)
		return
	_light(t)
	if lead != null:
		_draw_front(t)
	else:
		_draw_back(t)


func _draw_wedding(t: float) -> void:
	var soft: bool = MotionSettings.is_reduced()
	var kept: Array[int] = []
	if soft:
		kept = soft_bursts(Show.WEDDING)
	for n in BURSTS:
		if soft and not kept.has(n):
			continue
		var age: float = t - n * GAP
		if age < 0.0 or age > LIFE:
			continue
		var spot: Vector2 = SPOTS[n % SPOTS.size()]
		var centre := Vector2(_left + _size.x * spot.x, _top + _size.y * spot.y)
		var color: Color = COLORS[n % COLORS.size()]
		if soft:
			_draw_soft(centre, RADIUS, color, soft_level(age, LIFE))
			continue
		color.a = 1.0 - age / LIFE
		for i in SPARKS:
			var at: Vector2 = centre + spark_offset(i, age)
			draw_rect(Rect2i(int(roundf(at.x)), int(roundf(at.y)), SIZE, SIZE), color)


# ---- geometry ----

func _ground() -> float:
	return _ground_y if _has_scene else _top + _size.y * 0.92


func _roof() -> float:
	return _roof_y if _has_scene else _top + _size.y * 0.72


## The span the burst x shares map onto: the tower's width (at least MIN_SPAN) for roof shows, the view for the city show.
func _span() -> Vector2:
	if _kind == Show.CITY or not _has_scene:
		return Vector2(_left + _size.x * 0.06, _left + _size.x * 0.94)
	var mid: float = (_tower_left + _tower_right) * 0.5
	var half: float = maxf((_tower_right - _tower_left) * 0.5 + TOWER_MARGIN, MIN_SPAN * 0.5)
	return Vector2(mid - half, mid + half)


## Where burst `spec` opens, and where its comet is launched from.
func _centre(spec: Dictionary) -> Vector2:
	var span: Vector2 = _span()
	var x: float = lerpf(span.x, span.y, float(spec["x"]))
	var base: float = _ground() - 6.0 if _kind == Show.CITY else _roof()
	if _kind == Show.CITY and _has_scene and x > _tower_left - 24.0 and x < _tower_right + 24.0:
		# Behind the tower the show would be hidden: the burst opens just clear of the nearer edge instead.
		var gap: float = 30.0 + float(int(spec["radius"]) % 3) * 18.0
		x = _tower_left - gap if x - _tower_left < _tower_right - x else _tower_right + gap
	return Vector2(roundf(x), roundf(base - float(spec["up"])))


# ---- shared light ----

## Works out how brightly, and in what colour, the bursts light the sky at time `t`.
func _light(t: float) -> void:
	if MotionSettings.is_reduced():  # no screen-wide flash, no flaring windows (#614)
		_glow = 0.0
		return
	var total: float = 0.0
	var best: float = 0.0
	var sum := Vector3.ZERO
	var rise: float = float(SHOWS[_kind]["rise"])
	for n in burst_count(_kind):
		var spec: Dictionary = spec_of(_kind, n, _look)
		var age: float = t - float(spec["t0"]) - rise
		if age < 0.0 or age > FLASH:
			continue
		var flash: float = pow(1.0 - age / FLASH, 2.0)
		var color: Color = _palette()[int(spec["color"])]
		total += flash
		sum += Vector3(color.r, color.g, color.b) * flash
		if flash > best:
			best = flash
			_glow_x = _centre(spec).x
	_glow = minf(total, 1.0)
	if total > 0.001:
		sum /= total
		_tint = Color(sum.x, sum.y, sum.z)


# ---- back: sky, comets, bursts, smoke ----

func _draw_back(t: float) -> void:
	var detailed: bool = ViewSettings.detailed_graphics
	var rise: float = float(SHOWS[_kind]["rise"])
	var ground: float = _ground()
	var city: bool = _kind == Show.CITY
	# The sky takes the colour of the latest bursts; the city show also lights the horizon.
	if _glow > 0.01:
		var tint := Color(_tint, (0.10 if city else 0.30) * _glow)
		draw_rect(Rect2(_left, _top, _size.x, ground - _top), tint)
		if city:
			for k in 6:
				draw_rect(Rect2(_left, ground - (k + 1) * 9, _size.x, 9), Color(_tint, 0.16 * _glow * (1.0 - float(k) / 6.0)))
	var soft: bool = MotionSettings.is_reduced()
	var kept: Array[int] = []
	if soft:
		kept = soft_bursts(_kind)
	var count: int = burst_count(_kind)
	var live: int = _live_bursts(t)
	var stride: int = 1 if live <= 5 else (2 if live <= 11 else 3)
	# Smoke first, so everything bright is over it.
	for n in count:
		var spec: Dictionary = spec_of(_kind, n, _look)
		var age: float = t - float(spec["t0"]) - rise
		if age > 0.0 and age < SMOKE_LIFE:
			_draw_smoke(spec, age, detailed, 3 if stride == 1 else (2 if stride == 2 else 1))
	for n in count:
		var spec: Dictionary = spec_of(_kind, n, _look)
		var launched: float = t - float(spec["t0"])
		if launched < 0.0:
			continue
		if launched < rise:
			if not soft or kept.has(n):
				_draw_comet(spec, launched / rise, t, detailed)
		else:
			var age: float = launched - rise
			if age <= Burst.life(int(spec["kind"])) and (not soft or kept.has(n)):
				if soft:
					_draw_soft(_centre(spec), float(spec["radius"]), _palette()[int(spec["color"])], soft_level(age, Burst.life(int(spec["kind"]))))
				else:
					_draw_burst(spec, age, detailed, stride)


func _draw_smoke(spec: Dictionary, age: float, detailed: bool, lobes: int) -> void:
	var scale: float = float(spec["radius"]) / 104.0
	var r: float = (10.0 + 4.0 * age) * scale
	var centre: Vector2 = _centre(spec) + Vector2(7.0 * age, -4.0 * age)
	var lit: float = _glow
	var fade: float = 1.0 - age / SMOKE_LIFE
	var color: Color = Color(0.36, 0.38, 0.46).lerp(_tint, lit * 0.65)
	color.a = clampf(0.07 * fade * (1.0 + lit * 1.6), 0.0, 0.3)
	for l in lobes:
		var lobe: Vector3 = SMOKE_LOBES[l]
		var at: Vector2 = centre + Vector2(lobe.x, lobe.y) * r
		var rr: float = r * lobe.z
		if detailed:
			draw_circle(at, rr, color)
		else:
			draw_rect(Rect2i(int(at.x - rr), int(at.y - rr), int(rr * 2.0), int(rr * 1.6)), color)


## A soft glow in place of a burst (#614): three round layers of the burst's colour, no sparks, no core flash.
func _draw_soft(centre: Vector2, radius: float, color: Color, level: float) -> void:
	if level <= 0.0:
		return
	draw_circle(centre, radius * 0.9, Color(color, 0.06 * level))
	draw_circle(centre, radius * 0.6, Color(color, 0.08 * level))
	draw_circle(centre, radius * 0.3, Color(color, 0.12 * level))


## The rising comet: a bright head slowing as it climbs, a tail of fading points and a few flickering sparkles.
func _draw_comet(spec: Dictionary, s: float, t: float, detailed: bool) -> void:
	var peak: Vector2 = _centre(spec)
	var launch := Vector2(peak.x + float(spec["dx"]), (_ground() - 6.0) if _kind == Show.CITY else _roof())
	var points: int = 9 if detailed else 5
	for k in range(points, -1, -1):
		var sk: float = maxf(s - float(k) * 0.035, 0.0)
		var at: Vector2 = launch.lerp(peak, 1.0 - pow(1.0 - sk, 2.0))
		if k == 0:
			if detailed:
				draw_circle(at, 5.0, Color(COMET, 0.18))
			draw_rect(Rect2i(int(at.x) - 1, int(at.y) - 1, 3, 3), Color.WHITE)
			continue
		var a: float = (1.0 - float(k) / float(points + 1)) * 0.8
		draw_rect(Rect2i(int(at.x), int(at.y), 2, 2), Color(COMET, a))
		if detailed and not MotionSettings.is_reduced() and k % 2 == 0 and (int(t * 20.0) + k) % 3 != 0:
			draw_rect(Rect2i(int(at.x) + (k * 5) % 7 - 3, int(at.y) + (k * 3) % 5 - 2, 1, 1), Color(1.0, 1.0, 1.0, a))


## Bursts alive at `t` (opened and not yet burnt out): the layer draws fewer sparks of each when many overlap, so the finale's
## cost stays flat.
func _live_bursts(t: float) -> int:
	var rise: float = float(SHOWS[_kind]["rise"])
	var live: int = 0
	for n in burst_count(_kind):
		var age: float = t - burst_time(_kind, n) - rise
		if age >= 0.0 and age <= Burst.life(int(spec_of(_kind, n, _look)["kind"])):
			live += 1
	return live


## One burst: a bright core flash as it opens, then every spark with a streak behind it (a thin dim tail and a bright, thicker
## head), the willow's long gold trail drooping as the sparks fall. The sparks come from the kind's table, a lookup each; `stride`
## draws every nth spark (and thickens them) when many bursts overlap.
func _draw_burst(spec: Dictionary, age: float, detailed: bool, stride: int) -> void:
	var kind: int = spec["kind"]
	var radius: float = spec["radius"]
	var color: Color = _palette()[int(spec["color"])]
	var centre: Vector2 = _centre(spec)
	var city: bool = _kind == Show.CITY
	var strength: float = 0.9 if city else 1.0
	if age < FLASH:  # the glow of the opening, and the core: a white flash that shrinks to the burst's colour
		var flash: float = pow(1.0 - age / FLASH, 2.0)
		if detailed:
			if stride < 3:
				draw_circle(centre, radius * 0.85, Color(color, 0.05 * flash * strength))
				draw_circle(centre, radius * 0.55, Color(color, 0.08 * flash * strength))
			draw_circle(centre, radius * 0.3, Color(color.lerp(Color.WHITE, 0.5), 0.14 * flash * strength))
			if age < CORE:
				var core: float = 1.0 - age / CORE
				draw_circle(centre, 8.0 + radius * 0.2 * core, Color(color.lerp(Color.WHITE, 0.6), 0.55 * core * strength))
				draw_circle(centre, 4.0 + radius * 0.1 * core, Color(1.0, 1.0, 1.0, 0.95 * core * strength))
		elif age < CORE:
			var side: int = 7 + int(10.0 * (1.0 - age / CORE))
			draw_rect(Rect2i(int(centre.x) - side / 2, int(centre.y) - side / 2, side, side), Color(color.lerp(Color.WHITE, 0.6), 0.8 * strength))
			draw_rect(Rect2i(int(centre.x) - 2, int(centre.y) - 2, 5, 5), Color(1.0, 1.0, 1.0, strength))
	var n: int = Burst.count(kind)
	var table: PackedVector2Array = Burst.table(kind)
	var last: int = Burst.steps(kind) - 1
	var step: int = mini(int(age * float(Burst.FPS)), last)
	var reach: int = Burst.TAIL_STEPS[kind] if detailed else maxi(Burst.TAIL_STEPS[kind] / 2, 2)
	var step_tail: int = maxi(step - reach, 0)
	var step_old: int = maxi(step - 2 * reach, 0)
	var g: float = Burst.GRAVITY[kind]
	var age_tail: float = float(step_tail) / float(Burst.FPS)
	var age_old: float = float(step_old) / float(Burst.FPS)
	var drop: Vector2 = Vector2(0.0, g * age * age)
	var drop_tail: Vector2 = Vector2(0.0, g * age_tail * age_tail)
	var drop_old: Vector2 = Vector2(0.0, g * age_old * age_old)
	var willow: bool = kind == Burst.Kind.WILLOW
	var heads := PackedVector2Array()
	var head_cols := PackedColorArray()
	var tails := PackedVector2Array()
	var tail_cols := PackedColorArray()
	var olds := PackedVector2Array()
	var old_cols := PackedColorArray()
	var lit_kind: bool = kind == Burst.Kind.CRACKLE or kind == Burst.Kind.CROSSETTE
	var phase: int = int(float(spec["t0"]) * 10.0) % stride
	var i: int = phase
	while i < n:
		var index: int = i
		i += stride
		if lit_kind and not Burst.lit(kind, index, age):
			continue
		var a: float = Burst.alpha(kind, index, age) * strength
		var head_at: Vector2 = centre + table[step * n + index] * radius + drop
		var tail_at: Vector2 = centre + table[step_tail * n + index] * radius + drop_tail
		head_at = Vector2(roundf(head_at.x), roundf(head_at.y))
		tail_at = Vector2(roundf(tail_at.x), roundf(tail_at.y))
		var mid: Vector2 = tail_at.lerp(head_at, 0.55)
		var head: Color = Color(color, a)
		if kind == Burst.Kind.PEONY and index % 2 == 1:
			head = Color(Color.WHITE.lerp(color, 0.3), a)  # the inner ring burns whiter
		heads.append(mid)
		heads.append(head_at)
		head_cols.append(head)
		tails.append(tail_at)
		tails.append(mid)
		tail_cols.append(Color(head, a * 0.5))
		if willow and detailed:  # the long drooping trail: where the spark was twice as long ago
			olds.append(centre + table[step_old * n + index] * radius + drop_old)
			olds.append(tail_at)
			old_cols.append(Color(color, a * 0.4))
	var size: float = float(Burst.spark_size(kind) + (1 if radius >= 80.0 or stride > 1 else 0))
	if not olds.is_empty():
		draw_multiline_colors(olds, old_cols, 1.0)
	if not tails.is_empty():
		draw_multiline_colors(tails, tail_cols, 2.0 if detailed else 1.0)
		draw_multiline_colors(heads, head_cols, size)


# ---- front: lit windows and the crowd ----

func _draw_front(t: float) -> void:
	if not _has_scene or _kind == Show.CITY:
		return
	var detailed: bool = ViewSettings.detailed_graphics
	var roof: float = _roof()
	var total: float = duration(_kind)
	var fade: float = minf(minf(t / CROWD_IN, 1.0), clampf((total - t) / CROWD_OUT, 0.0, 1.0))
	_draw_windows(roof, detailed, fade)
	if fade > 0.0:
		_draw_crowd(t, roof, fade, detailed)


## The windows of the top floors: they stay lit all night (a warm light for most of them, a few dark, by a fixed pattern), and the
## bursts wash them in their colour on the side facing them, the glass flaring as a burst opens.
func _draw_windows(roof: float, detailed: bool, fade: float) -> void:
	var step: int = 24 if detailed else 32
	var rows: int = _spans.size() / 2
	for k in rows:
		var first: int = _spans[k * 2]
		var last: int = _spans[k * 2 + 1]
		if first > last:
			continue
		var x0: float = float(first * VC.CELL_W)
		var x1: float = float((last + 1) * VC.CELL_W)
		var y: float = roof + float(k * VC.CELL_H)
		var fall: float = 1.0 - float(k) / float(maxi(rows, 1)) * 0.6
		if _glow > 0.03:
			draw_rect(Rect2(x0, y, x1 - x0, VC.CELL_H), Color(_tint, 0.18 * _glow * fall))
		var x: float = x0 + 10.0
		var w: int = 0
		while x < x1 - 10.0:
			var near: float = clampf(1.0 - absf(x - _glow_x) / maxf((x1 - x0) * 0.9, 1.0), 0.2, 1.0)
			var dark: bool = (w * 7 + k * 3) % 5 == 2  # a few rooms are unlit
			var warm: Color = Color("ffd98a") if not dark else Color("5a4a40")
			var wash: float = clampf(_glow * near * fall, 0.0, 1.0)
			var lit: Color = warm.lerp(_tint.lerp(Color.WHITE, 0.3), wash * (0.75 if not dark else 0.5))
			lit.a = (0.62 if not dark else 0.4) * fade + 0.4 * wash
			draw_rect(Rect2i(int(x), int(y) + 9, 6, 11), lit)
			if detailed and wash > 0.2:  # the glass flares
				draw_rect(Rect2i(int(x) - 1, int(y) + 8, 8, 13), Color(_tint, 0.18 * wash))
			x += float(step)
			w += 1


const CROWD_POSES: Array[int] = [0, 1, 0, 2, 0]


## A line of silhouettes on the roof: arms down, one arm up or both, cheering all at once in the finale.
func _draw_crowd(t: float, roof: float, fade: float, detailed: bool) -> void:
	var x0: float = _tower_left
	var x1: float = _tower_right
	if _spans.size() >= 2 and _spans[0] <= _spans[1]:
		x0 = float(_spans[0] * VC.CELL_W)
		x1 = float((_spans[1] + 1) * VC.CELL_W)
	var spacing: float = 10.0 if detailed else 14.0
	var n: int = clampi(int((x1 - x0) * 0.64 / spacing), 4, 24)
	var finale: bool = t >= finale_time(_kind)
	var body: Color = Color(0.06, 0.07, 0.12).lerp(_tint, _glow * 0.3)
	body.a = fade
	for i in n:
		var x: float = roundf(x0 + (x1 - x0) * (0.18 + 0.64 * float(i) / float(maxi(n - 1, 1))) + float((i * 5) % 3) - 1.0)
		var pose: int = CROWD_POSES[(int(t * 2.5) + i * 3) % 5]
		if _glow > 0.35:
			pose = maxi(pose, 1)
		if finale:
			pose = 2 if (int(t * 5.0) + i) % 3 != 0 else 1
		var jump: int = 1 if finale and (int(t * 5.0) + i) % 2 == 0 else 0
		var y: int = int(roof) - jump
		draw_rect(Rect2i(int(x) - 2, y - 14, 4, 4), body)  # head
		draw_rect(Rect2i(int(x) - 2, y - 10, 4, 7), body)  # body
		draw_rect(Rect2i(int(x) - 2, y - 3, 1, 3), body)  # legs
		draw_rect(Rect2i(int(x) + 1, y - 3, 1, 3), body)
		if pose == 0:
			draw_rect(Rect2i(int(x) - 3, y - 9, 1, 5), body)
			draw_rect(Rect2i(int(x) + 2, y - 9, 1, 5), body)
		elif pose == 1:
			draw_rect(Rect2i(int(x) - 3, y - 9, 1, 5), body)
			draw_rect(Rect2i(int(x) + 2, y - 16, 1, 7), body)
		else:
			draw_rect(Rect2i(int(x) - 3, y - 16, 1, 7), body)
			draw_rect(Rect2i(int(x) + 2, y - 16, 1, 7), body)
		if detailed and _glow > 0.1:  # a rim of light on the head and shoulders
			draw_rect(Rect2i(int(x) - 2, y - 14, 4, 1), Color(_tint, 0.55 * _glow * fade))
