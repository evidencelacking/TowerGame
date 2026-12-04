class_name ParadeTable
extends RefCounted
## The order and spacing of the Thanksgiving parade (#542): a fixed table, no random numbers. The procession opens with a police
## motorcycle escort and the lead banner, then the first marching band; giant character balloons (the stars) come between floats,
## a second band, and a dancing troupe mid-way; a tower that sponsors a float adds its own float and its own balloon; the big sleigh
## closes it, which tees up the Q4 fly-past. The view reads the sim's clock and nothing else.

const GAP := 34  ## Pixels between one item's edge and the next.
const WALK_FROM := 600  ## The tick of the day the procession steps off (09:00: the second period starts at tick 600).
const WALK_TO := 1100  ## The tick of the day it has gone by (12:00).
const LEAD_IN := 1200  ## Pixels before the tower's left edge where the head starts.
const LEAD_OUT := 1200  ## Pixels beyond the tower's right edge where the tail ends.
const GUST_EVERY := 170.0  ## Ticks between one balloon's gusts.
const GUST_TICKS := 18.0  ## Ticks a gust lasts.

## [kind, width, sponsored only, variant]. A balloon is 250 wide with its handlers, a float as wide as it is.
const ITEMS: Array = [
	["moto", 44, false, 0], ["moto", 44, false, 1],
	["banner", 200, false, 0],
	["band", 260, false, 0],
	["balloon", 250, false, 0],  # the turkey
	["turkey_float", 190, false, 0],
	["balloon", 250, false, 1],  # the puppy in a scarf
	["troupe", 150, false, 0],
	["wagon", 230, false, 0],
	["band", 260, false, 1],
	["balloon", 250, false, 2],  # the space cat
	["clown_car", 100, false, 0],
	["balloon", 250, false, 3],  # the sun
	["tower_float", 210, true, 0],
	["balloon", 250, true, 4],  # the tower's own balloon
	["sleigh", 440, false, 0],
]

const BALLOON_KEYS: Array[String] = ["balloon_turkey", "balloon_puppy", "balloon_cat", "balloon_sun", "balloon_mascot"]
const TEAMS: Array[Color] = [Color("e8801e"), Color("c4412a"), Color("3a6ad8"), Color("e8c42a"), Color("2a9a8a")]  ## Handlers' jackets, one team a balloon.
const TEAM_SIZES: Array[int] = [10, 8, 10, 8, 12]  ## Handlers a balloon: eight to twelve.


## The items in order from the head, each {"k", "w", "v", "off"} where off is the pixels from the head to the item's centre.
static func layout(sponsored: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := 0
	for entry: Array in ITEMS:
		if bool(entry[2]) and not sponsored:
			continue
		var w: int = entry[1]
		out.append({"k": entry[0], "w": w, "v": entry[3], "off": at + w / 2})
		at += w + GAP
	return out


## The length of the whole procession in pixels.
static func length(sponsored: bool) -> int:
	var items := layout(sponsored)
	if items.is_empty():
		return 0
	var last: Dictionary = items[items.size() - 1]
	return int(last["off"]) + int(last["w"]) / 2


## How far through its march the procession is at tick `t` of the day (a float: the view's interpolation): 0 at 09:00, 1 at 12:00.
static func progress(t: float) -> float:
	return clampf((t - float(WALK_FROM)) / float(WALK_TO - WALK_FROM), 0.0, 1.0)


## Where the head is, in world pixels, at progress `p`, for a tower spanning [left, right] and a procession of `length_px` pixels.
static func head_x(p: float, left: float, right: float, length_px: float) -> float:
	return lerpf(left - float(LEAD_IN), right + float(LEAD_OUT) + length_px, p)


## Pixels the procession moves a tick, for the same tower.
static func speed(left: float, right: float, length_px: float) -> float:
	return (right - left + float(LEAD_IN + LEAD_OUT) + length_px) / float(WALK_TO - WALK_FROM)


## How hard the gust is on a balloon at tick `t`: 0 most of the time, a smooth 0 to 1 and back over GUST_TICKS every GUST_EVERY.
static func gust(t: float, balloon: int) -> float:
	var phase: float = fposmod(t + float(balloon) * 53.0, GUST_EVERY)
	if phase >= GUST_TICKS:
		return 0.0
	return sin(phase / GUST_TICKS * PI)


## The fixed pieces of confetti of one burst: [vx, vy, colour index] for each, from integer hashes of the piece's number.
static func confetti_piece(i: int) -> Array:
	var vx: float = float(((i * 37) % 13) - 6) * 0.55
	var vy: float = -3.2 - float((i * 17) % 5) * 0.7
	return [vx, vy, (i * 5) % 6]
