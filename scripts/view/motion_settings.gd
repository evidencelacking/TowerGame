class_name MotionSettings
extends RefCounted
## The "Reduce flashing and motion" option (#614): off by default, saved in user://settings.cfg (section "accessibility", key
## "reduce_motion"). View only, the sim never reads it. While it is on the effects below calm down: fireworks become soft
## glows, screen-wide flashes and blinking lights go steady, the parade shows a still banner, the fly-past hangs still.
## Notices and the message log are untouched, so they still say what happened. The camera never moves by itself in an event.

static var DEFAULT_PATH: String = UserFiles.path("settings.cfg")
const SECTION := "accessibility"
const KEY := "reduce_motion"
const MAX_CHANGES_PER_SECOND := 3  ## No effect may change brightness more often than this while the option is on.

## Brightness changes of each effect while the option is on: [changes, over this many seconds]. A steady light is 0 changes.
## The effects whose pace is the sim tick are held at the slowest (1x, 15 ticks a second) and are steady when reduced.
## tests/test_reduce_motion.gd checks every entry, and the fireworks schedule from the real show tables.
const TIMING: Dictionary = {
	"firework_burst": [2, 0.7],  ## Soft glow: one rise and one fall, a kept burst opens at most every SOFT_GAP seconds.
	"firework_sky_flash": [0, 1.0],  ## The sky tint of an opening burst: off.
	"firework_windows": [0, 1.0],  ## The wash of the lit windows: off with the sky tint.
	"firework_comet_sparkle": [0, 1.0],
	"new_year_bulbs": [0, 1.0],
	"new_year_banner": [0, 1.0],
	"new_year_glow": [2, 3.9],  ## The slow warm breathing: sin(1.6 t).
	"new_year_confetti": [0, 1.0],
	"parade_light_bar": [0, 1.0],
	"parade_tv_lamp": [0, 1.0],
	"parade_procession": [0, 1.0],
	"flypast_lantern": [0, 1.0],
	"fire_flames": [0, 1.0],
	"threat_marker": [0, 1.0],
	"water_outline": [0, 1.0],
	"stalled_car_frame": [0, 1.0],
}

static var path: String = DEFAULT_PATH  ## Tests point this at a scratch file, never the player's settings.
static var enabled: bool = false
static var _loaded: bool = false


## Reads the saved option once.
static func load_settings() -> void:
	_loaded = true
	var config := ConfigFile.new()
	enabled = config.load(path) == OK and config.get_value(SECTION, KEY, false) == true


static func is_reduced() -> bool:
	if not _loaded:
		load_settings()
	return enabled


## Sets and saves the option.
static func set_reduced(value: bool) -> void:
	_loaded = true
	enabled = value
	var config := ConfigFile.new()
	config.load(path)  # keep other sections; a missing file is fine
	config.set_value(SECTION, KEY, value)
	config.save(path)


## Brightness changes a second of a TIMING entry.
static func rate(effect: String) -> float:
	var row: Array = TIMING[effect]
	return float(row[0]) / float(row[1])
