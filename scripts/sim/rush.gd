class_name Rush
extends RefCounted
## Rush-hour tuning (#191): tenants head to or from the lobby at rush hours, and a crowd at the elevator hall
## wears on people. Our own numbers, unverified, tune by play. Integers only; pure functions, no state.

const MORNING := 1  ## Clock period: morning rush.
const LUNCH := 3  ## Clock period: lunch rush.
const EVENING := 5  ## Clock period: evening rush.
const LOBBY_PERCENT_MORNING := 70  ## Share of trips to or from the lobby in the morning rush.
const LOBBY_PERCENT_LUNCH := 50  ## ... at lunch.
const LOBBY_PERCENT_EVENING := 70  ## ... in the evening rush.
const MIN_PASSENGER_SHAFTS := 2  ## The waiting-stress extra only applies with at least this many passenger shafts.
const QUEUE_PER_EXTRA := 2  ## Queue length that earns the full extra.
const MAX_EXTRA := 1  ## Cap on the extra stress per tick.


static func is_rush(period: int) -> bool:
	return period == MORNING or period == LUNCH or period == EVENING


## Percent of trips that go to or from the lobby in a clock period (1 to 6); 0 outside the rush periods (no bias).
static func lobby_percent(period: int) -> int:
	match period:
		MORNING:
			return LOBBY_PERCENT_MORNING
		LUNCH:
			return LOBBY_PERCENT_LUNCH
		EVENING:
			return LOBBY_PERCENT_EVENING
	return 0


## Extra waiting stress per tick for someone in a queue of queue_len: min(1, queue_len / 2), so a queue of 0 or 1 adds
## nothing. Zero outside rush periods and in a tower with fewer than two passenger shafts.
static func waiting_extra(period: int, passenger_shafts: int, queue_len: int) -> int:
	if not is_rush(period) or passenger_shafts < MIN_PASSENGER_SHAFTS:
		return 0
	return mini(MAX_EXTRA, queue_len / QUEUE_PER_EXTRA)
