extends RefCounted
## Photo mode's time-of-day override (#585). Render only: the view asks minute() instead of reading the sim's clock, so a
## photo can show the tower at dusk without the sim clock, speed or any state moving. -1 means "no override".

const PRESETS: Array[int] = [6 * 60, 12 * 60, 18 * 60, 22 * 60]  ## 6:00, 12:00, 18:00, 22:00.

static var override_minute: int = -1


## The minute of day the view draws: the override while one is set, else the sim clock's.
static func minute(tower: Object) -> int:
	if override_minute >= 0:
		return override_minute
	return tower.clock.minute_of_day() if tower != null else 12 * 60


static func label(minute_of_day: int) -> String:
	return "%d:%02d" % [minute_of_day / 60, minute_of_day % 60]
