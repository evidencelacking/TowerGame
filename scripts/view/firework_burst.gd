extends RefCounted
## The burst shapes of the fireworks layer (#540): a fixed set of kinds, each a pure function from a spark's index and
## the burst's age to an offset in world pixels. View-only, no random numbers: the scatter of the crackle comes from a
## fixed integer hash of the index. The layer (celebration_layer.gd) places, times and draws them.

enum Kind { PEONY, WILLOW, CROSSETTE, CRACKLE, HEART, STAR }

const SPARKS: Array[int] = [36, 28, 32, 44, 40, 30]  ## Sparks per kind, in Kind order.
const LIFE: Array[float] = [1.9, 3.2, 2.2, 1.6, 2.2, 2.2]  ## Seconds a burst of the kind lasts.
const CROSS_ARMS := 8
const CROSS_SPLIT := 0.38  ## Share of a crossette's life at which its arms split in four.
const STAR_POINTS := 5


static func count(kind: int) -> int:
	return SPARKS[kind]


static func life(kind: int) -> float:
	return LIFE[kind]


## Drawn pixels per spark: the crackle's glitter is finer.
static func spark_size(kind: int) -> int:
	return 2 if kind == Kind.CRACKLE else 3


## True when spark `index` is lit at `age`: the crackle strobes, a crossette's four children share one spot until the split.
static func lit(kind: int, index: int, age: float) -> bool:
	if kind == Kind.CRACKLE:
		return (int(age * 18.0) + index * 7) % 4 < 2
	if kind == Kind.CROSSETTE and age < LIFE[kind] * CROSS_SPLIT:
		return index % 4 == 0
	return true


## Brightness of spark `index` at `age`, 0 to 1: a fade, with the last third of the life flickering.
static func alpha(kind: int, index: int, age: float) -> float:
	var u: float = clampf(age / LIFE[kind], 0.0, 1.0)
	var a: float = 1.0 - pow(u, 1.6) if kind == Kind.WILLOW else 1.0 - u * u
	if u > 0.66 and (int(age * 14.0) + index) % 2 == 0:
		a *= 0.35
	return clampf(a, 0.0, 1.0)


## Spark `index` of a `kind` burst of radius `radius`, `age` seconds after it opened, as an offset from its centre.
static func offset(kind: int, index: int, age: float, radius: float) -> Vector2:
	var u: float = clampf(age / LIFE[kind], 0.0, 1.0)
	var out: float = 1.0 - pow(1.0 - u, 2.0)
	var n: int = SPARKS[kind]
	if kind == Kind.PEONY:
		var angle: float = TAU * float(index) / float(n)
		var reach: float = radius * out * (1.0 if index % 2 == 0 else 0.6)
		return Vector2(cos(angle) * reach, sin(angle) * reach + 16.0 * age * age)
	if kind == Kind.WILLOW:
		var angle: float = TAU * float(index) / float(n)
		var reach: float = radius * 0.72 * (1.0 - pow(1.0 - minf(u * 2.0, 1.0), 3.0))
		return Vector2(cos(angle) * reach, sin(angle) * reach + 9.0 * age * age)
	if kind == Kind.CROSSETTE:
		var arm: int = index / 4
		var child: int = index % 4
		var base: float = TAU * float(arm) / float(CROSS_ARMS) + 0.2
		var first: float = minf(u / CROSS_SPLIT, 1.0)
		var at: Vector2 = Vector2(cos(base), sin(base)) * radius * 0.5 * (1.0 - pow(1.0 - first, 2.0))
		if u > CROSS_SPLIT:
			var k: float = (u - CROSS_SPLIT) / (1.0 - CROSS_SPLIT)
			var spread: float = base + (float(child) - 1.5) * 0.62
			at += Vector2(cos(spread), sin(spread)) * radius * 0.55 * (1.0 - pow(1.0 - k, 2.0))
		return at + Vector2(0.0, 14.0 * age * age)
	if kind == Kind.CRACKLE:
		var angle: float = TAU * float((index * 137) % 360) / 360.0
		var dist: float = radius * 0.62 * sqrt(float((index * 53) % 100) / 100.0 + 0.12) * out
		return Vector2(cos(angle) * dist, sin(angle) * dist + 10.0 * age * age)
	if kind == Kind.HEART:
		var t: float = TAU * float(index) / float(n)
		var hx: float = 16.0 * pow(sin(t), 3.0)
		var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		return Vector2(hx, hy) * (radius / 18.0) * out + Vector2(0.0, 9.0 * age * age)
	var edge: int = index / 3
	var f: float = float(index % 3) / 3.0
	var a: Vector2 = _star_vertex(edge)
	var b: Vector2 = _star_vertex((edge + 1) % (2 * STAR_POINTS))
	return a.lerp(b, f) * radius * out + Vector2(0.0, 9.0 * age * age)


## The star outline: points alternately on the outer and the inner circle.
static func _star_vertex(edge: int) -> Vector2:
	var angle: float = -PI * 0.5 + float(edge) * PI / float(STAR_POINTS)
	var r: float = 1.0 if edge % 2 == 0 else 0.42
	return Vector2(cos(angle), sin(angle)) * r
