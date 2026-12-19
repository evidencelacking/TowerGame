class_name ColourVision
extends RefCounted
## The Colour vision setting (#612): Standard, Red-green safe (a blue-to-orange ramp) or Monochrome plus patterns.
## One palette table per mode feeds the heat overlays (heat_look.gd) and the placement ghost's tints, so no
## overlay leans on red against green. Saved in user://settings.cfg (section "view", key "colour_vision").
## View only: the sim never reads it. Letters and symbols on overlay cells do not depend on the mode (heat_look.gd).

static var SETTINGS_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "view"
const KEY := "colour_vision"

const STANDARD := 0
const RED_GREEN_SAFE := 1
const MONOCHROME := 2
const NAMES: Array[String] = ["Standard", "Red-green safe", "Monochrome plus patterns"]

## Hatch patterns for Monochrome: 0 none, then diagonal, crossed, vertical.
const P_NONE := 0
const P_DIAGONAL := 1
const P_CROSS := 2
const P_VERTICAL := 3

## Per mode: "good" and "bad" are the ends of the continuous scales, "neutral" the middle, "mid" the amber of the
## traffic scale; "grade" is A, B, C; "rent" lowest to highest; "hotel" is occupied, vacant, dirty, pests;
## "valid" and "invalid" tint the placement ghost; "pattern_*" give the Monochrome hatch of each category.
const PALETTES: Array[Dictionary] = [
	{  # Standard: the original colours
		"good": Color(0.25, 0.85, 0.35), "bad": Color(0.9, 0.25, 0.2), "neutral": Color(0.85, 0.85, 0.85),
		"mid": Color(0.95, 0.75, 0.2),
		"grade": [Color(0.3, 0.85, 0.4), Color(0.95, 0.85, 0.2), Color(0.9, 0.25, 0.2)],
		"rent": [Color(0.3, 0.55, 1.0), Color(0.3, 0.85, 0.4), Color(0.95, 0.85, 0.2), Color(0.9, 0.25, 0.2)],
		"hotel": [Color(0.3, 0.55, 1.0), Color(0.3, 0.85, 0.4), Color(0.95, 0.6, 0.15), Color(0.85, 0.25, 0.8)],
		"valid": Color(0.2, 0.9, 0.3, 0.45), "invalid": Color(0.95, 0.2, 0.2, 0.45),
	},
	{  # Red-green safe: blue for good, orange for bad, no red against green
		"good": Color(0.15, 0.4, 0.95), "bad": Color(0.95, 0.5, 0.05), "neutral": Color(0.85, 0.85, 0.85),
		"mid": Color(0.9, 0.9, 0.55),
		"grade": [Color(0.15, 0.4, 0.95), Color(0.75, 0.8, 0.95), Color(0.95, 0.5, 0.05)],
		"rent": [Color(0.15, 0.4, 0.95), Color(0.6, 0.78, 0.95), Color(0.98, 0.78, 0.4), Color(0.9, 0.42, 0.05)],
		"hotel": [Color(0.15, 0.4, 0.95), Color(0.8, 0.88, 0.95), Color(0.95, 0.55, 0.1), Color(0.5, 0.15, 0.6)],
		"valid": Color(0.15, 0.45, 0.95, 0.45), "invalid": Color(0.95, 0.5, 0.05, 0.45),
	},
	{  # Monochrome: lightness only, with hatching
		"good": Color(0.97, 0.97, 0.97), "bad": Color(0.12, 0.12, 0.12), "neutral": Color(0.6, 0.6, 0.6),
		"mid": Color(0.55, 0.55, 0.55),
		"grade": [Color(0.97, 0.97, 0.97), Color(0.6, 0.6, 0.6), Color(0.12, 0.12, 0.12)],
		"rent": [Color(0.97, 0.97, 0.97), Color(0.7, 0.7, 0.7), Color(0.45, 0.45, 0.45), Color(0.12, 0.12, 0.12)],
		"hotel": [Color(0.97, 0.97, 0.97), Color(0.7, 0.7, 0.7), Color(0.45, 0.45, 0.45), Color(0.12, 0.12, 0.12)],
		"valid": Color(0.97, 0.97, 0.97, 0.45), "invalid": Color(0.1, 0.1, 0.1, 0.55),
	},
]
## The Monochrome hatch of each categorical entry, in palette order.
const PATTERNS: Dictionary = {
	"grade": [0, 1, 2], "rent": [0, 1, 2, 3], "hotel": [0, 1, 2, 3],
}

## The view option, saved. Standard until a saved choice is read.
static var mode: int = STANDARD


static func clamp_mode(value: int) -> int:
	return clampi(value, STANDARD, MONOCHROME)


static func palette(which: int = -1) -> Dictionary:
	return PALETTES[clamp_mode(mode if which < 0 else which)]


## One colour of the current (or given) mode's palette; `index` picks within a list entry such as "grade".
static func colour(key: String, index: int = 0, which: int = -1) -> Color:
	var entry: Variant = palette(which)[key]
	if entry is Array:
		var list: Array = entry
		return list[clampi(index, 0, list.size() - 1)]
	return entry


static func count(key: String) -> int:
	return (PALETTES[STANDARD][key] as Array).size()


## The hatch for a categorical entry: Monochrome only, none in the other modes.
static func pattern(key: String, index: int) -> int:
	if mode != MONOCHROME:
		return P_NONE
	var list: Array = PATTERNS[key]
	return list[clampi(index, 0, list.size() - 1)]


## Hatch for a continuous scale: Monochrome marks the bad side. `t` runs -1 (bad) to +1 (good).
static func scale_pattern(t: float) -> int:
	if mode != MONOCHROME:
		return P_NONE
	return P_CROSS if t < -0.75 else (P_DIAGONAL if t < -0.25 else P_NONE)


## Draws a hatch over `rect` in world pixels.
static func draw_pattern(canvas: Object, rect: Rect2, which: int, ink: Color) -> void:
	if which == P_NONE:
		return
	var step := 4.0
	if which == P_VERTICAL:
		var x := rect.position.x + step * 0.5
		while x < rect.end.x:
			canvas.draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), ink, 1.0)
			x += step
		return
	var h := rect.size.y
	var start := -h
	var offset := start
	while offset < rect.size.x:
		_diagonal(canvas, rect, offset, true, ink)
		if which == P_CROSS:
			_diagonal(canvas, rect, offset, false, ink)
		offset += step * 2.0


static func _diagonal(canvas: Object, rect: Rect2, offset: float, rising: bool, ink: Color) -> void:
	var h := rect.size.y
	var a := Vector2(offset, h) if rising else Vector2(offset, 0.0)
	var b := Vector2(offset + h, 0.0) if rising else Vector2(offset + h, h)
	var lo := 0.0
	var hi := rect.size.x
	# Clip the segment to the rect's width, keeping its slope.
	if a.x < lo:
		var d := lo - a.x
		a += Vector2(d, -d if rising else d)
	if b.x > hi:
		var d := b.x - hi
		b -= Vector2(d, -d if rising else d)
	if a.x >= b.x:
		return
	canvas.draw_line(rect.position + a, rect.position + b, ink, 1.0)


## Reads the saved choice once; the toolbar calls it with the other view settings.
static func load_setting() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		mode = clamp_mode(int(config.get_value(SECTION, KEY, STANDARD)))
	else:
		mode = STANDARD


static func set_mode(value: int) -> void:
	mode = clamp_mode(value)
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)  # keep other sections; a missing file is fine
	config.set_value(SECTION, KEY, mode)
	config.save(SETTINGS_PATH)
