class_name MessageLog
extends CanvasLayer
## The message line (latest message) and the scrollable message log, bottom left. Click the line
## or press M to open the log; mouse wheel, PageUp/PageDown or the scroll bar move through it.
## View only: it reads Tower.messages, words each code in our own text and stamps each entry with
## the game clock as the HUD shows it. Wording for refusals is shared with the placement ghost.

const RushReportScript := preload("res://scripts/sim/rush_report.gd")
const LotScript := preload("res://scripts/sim/lot.gd")
const TenantRequestsScript := preload("res://scripts/sim/tenant_requests.gd")
const StoryArcsScript := preload("res://scripts/sim/story_arcs.gd")
const NamesScript := preload("res://scripts/sim/names.gd")
const Ghost := preload("res://scripts/view/placement_ghost.gd")
const HudScript := preload("res://scripts/view/hud.gd")
const Clock := preload("res://scripts/sim/clock.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const Msg := preload("res://scripts/sim/messages.gd")
const VipScript := preload("res://scripts/sim/vip.gd")
const DistrictsScript := preload("res://scripts/sim/districts.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")

const ROWS: int = 12  ## Entries shown at once when the log is open.
const EMPTY_TEXT := "No messages yet"

var tower: TowerSim = null
var first_row: int = 0  ## Index of the first entry shown when open.
var _follow: bool = true  ## Stay on the newest entries until the player scrolls up.
var _line: Button
var _panel: PanelContainer
var _text: Label
var _bar: VScrollBar
var _root: VBoxContainer
var _shown_count: int = -1
var _shown_tick: int = -1


func _ready() -> void:
	layer = 4
	var root := VBoxContainer.new()
	root.anchor_top = 1.0
	root.anchor_bottom = 1.0
	root.anchor_right = 0.5
	root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root = root
	add_child(root)
	_panel = PanelContainer.new()
	var row := HBoxContainer.new()
	_text = Label.new()
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar = VScrollBar.new()
	_bar.value_changed.connect(_on_bar_changed)
	row.add_child(_text)
	row.add_child(_bar)
	_panel.add_child(row)
	_panel.visible = false
	root.add_child(_panel)
	_line = Button.new()
	_line.name = "MessageLine"
	_line.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_line.focus_mode = Control.FOCUS_NONE
	_line.pressed.connect(toggle)
	root.add_child(_line)
	_refresh(true)


func set_tower(value: TowerSim) -> void:
	tower = value
	_follow = true
	_refresh(true)


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_refresh(true)


func _process(_delta: float) -> void:
	_sit_above_toolbar()
	_refresh()


## Keeps the line and log just above the toolbar bar (a sibling node named Toolbar), whatever its height.
func _sit_above_toolbar() -> void:
	var bar := get_node_or_null("../Toolbar/Bar") as Control
	_root.offset_bottom = -bar.size.y if bar != null else 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if KeyBindings.is_key(key, "messages"):
		toggle()
		return
	match key.keycode:
		KEY_PAGEUP: if is_open(): scroll_by(-ROWS)
		KEY_PAGEDOWN: if is_open(): scroll_by(ROWS)


func _input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or not is_open():
		return
	if not _panel.get_global_rect().has_point(button.position):
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		scroll_by(-3)
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		scroll_by(3)


## Moves the window by delta entries, clamped. Reaching the end resumes following new messages.
func scroll_by(delta: int) -> void:
	var last := _max_offset()
	first_row = clampi(first_row + delta, 0, last)
	_follow = first_row >= last
	_refresh(true)


func _max_offset() -> int:
	return maxi(_count() - ROWS, 0)


func _count() -> int:
	return 0 if tower == null else tower.messages.count()


## "Y1 Q1 WD1  05:00": the game clock when the entry was logged, in the HUD's format. Commands
## apply after the tick counter increments and before the clock advances, so it is one tick back.
static func stamp(at_tick: int) -> String:
	var clock := Clock.new()
	clock.set_to_tick(at_tick - 1)
	return "Y%d Q%d %s  %02d:%02d" % [
		clock.year(), clock.quarter(), HudScript.DAY_NAMES[clock.day_of_week()], clock.hour(), clock.minute()]


## The log line for a rush report (#582): decoded with RushReport.unpack.
## shaft_label names the worst shaft in words (the view looks it up); empty falls back to a generic phrase.
static func rush_report_text(a: int, b: int, shaft_label: String = "") -> String:
	var u := RushReportScript.unpack(a, b)
	var name: String = {1: "Morning", 3: "Lunch", 5: "Evening"}.get(u[0], "Rush")
	if u[1] == 0:
		return "%s rush: no shaft carried %d riders" % [name, RushReportScript.MIN_RIDERS]
	if u[2] == 0 and u[3] == 0:
		return "%s rush: no waits" % name
	var where := shaft_label if shaft_label != "" else "the busiest shaft"
	var gave := ", %d gave up" % u[3] if u[3] > 0 else ""
	return "%s rush: worst wait %d min at %s%s" % [name, u[2], where, gave]


## What each tenant request asks for, in words (#584).
const TENANT_WANTS: Dictionary = {
	1: "a cafe or food place within %d floors" % TenantRequestsScript.FOOD_FLOORS,
	2: "an express elevator stop within %d floors" % TenantRequestsScript.EXPRESS_FLOORS,
	3: "no office or noisy business within %d floors" % TenantRequestsScript.QUIET_FLOORS,
	4: "a free parking space",
}


## The log line for a tenant request (#584): the person's generated name, the floor and what they asked for.
static func tenant_text(code: int, a: int, b: int, name_seed: int) -> String:
	var who := NamesScript.generated(name_seed, TenantRequestsScript.person_of_pack(a))
	var wants: String = TENANT_WANTS.get(TenantRequestsScript.kind_of_pack(a), "something")
	match code:
		Msg.TENANT_ASKED:
			return "%s on floor %s asks for %s" % [who, _floor_name(b), wants]
		Msg.TENANT_MET:
			var paid: int = b % 1000000
			return "%s on floor %s got %s%s" % [who, _floor_name(b / 1000000), wants, ": thanks, $%d" % paid if paid > 0 else ": thanks"]
	return "%s on floor %s did not get %s and is unhappy" % [who, _floor_name(b), wants]


static func _kind_name(kind_index: int) -> String:
	if kind_index < 0 or kind_index >= CatalogueScript.IDS.size():
		return "room"
	return CatalogueScript.IDS[kind_index]


## The verdict's reasons in plain words, from a Vip.WHY_* mask.
static func vip_reasons(mask: int) -> String:
	var parts: Array[String] = []
	if mask & VipScript.WHY_SUITE_TRAVEL:
		parts.append("the suite's guest was stressed by slow elevators and long waits")
	if mask & VipScript.WHY_SUITE_OTHER:
		parts.append("the suite rated poorly for its rent, noise or complaints")
	if mask & VipScript.WHY_TOWER_TRAVEL:
		parts.append("tower quality was low from slow elevators and long waits")
	if mask & VipScript.WHY_TOWER_OTHER:
		parts.append("tower quality was low from rents, noise or complaints")
	return "; ".join(parts) if not parts.is_empty() else "no reason recorded"


## The penthouse line of a verdict, from the message's FLAG_PENTHOUSE_* bits; empty when none (#369).
static func vip_penthouse_line(mask: int) -> String:
	if mask & VipScript.FLAG_PENTHOUSE_BONUS:
		return ". Penthouse owner hosts: +%d quality" % VipScript.PENTHOUSE_BONUS
	if mask & VipScript.FLAG_PENTHOUSE_PENALTY:
		return ". Penthouse owner unhappy (noise or no route): -%d quality" % VipScript.PENTHOUSE_PENALTY
	return ""


static func _floor_name(floor_number: int) -> String:
	return "B%d" % -floor_number if floor_number < 0 else str(floor_number)


## Our own wording for a message code and its integer args.
static func describe(code: int, a: int, b: int, name_seed: int = 0) -> String:
	match code:
		Msg.TENANT_ASKED, Msg.TENANT_MET, Msg.TENANT_MISSED: return tenant_text(code, a, b, name_seed)
		Msg.STORY_STEP, Msg.STORY_ASKED, Msg.STORY_STALLED, Msg.STORY_ENDED: return StoryArcsScript.text(code, a, b, name_seed)
		Msg.PURCHASE_REFUSED, Msg.FLOOR_REFUSED, Msg.LOBBY_REFUSED:
			return "Refused: " + Ghost.reason_text("floors", a)
		Msg.ROOM_REFUSED, Msg.REPLACE_REFUSED, Msg.STAIRS_REFUSED:
			return "Refused: " + _rooms_reason(a)
		Msg.BULLDOZE_REFUSED:
			return "Refused: " + Ghost.reason_text("bulldoze", a)
		Msg.FLOOR_BUILT: return "Floor built on %s" % _floor_name(a)
		Msg.LOBBY_BUILT: return "Lobby built, %d floor%s tall" % [a, "" if a == 1 else "s"]
		Msg.ROOM_BUILT: return "Built %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.STAIRS_BUILT: return "Stairs built from floor %s" % _floor_name(a)
		Msg.ESCALATOR_BUILT: return "Escalator built from floor %s" % _floor_name(a)
		Msg.ROOM_REMOVED: return "Bulldozed %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.ROOM_REPLACED: return "Replaced with %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.JOIN_REFUSED: return "Refused: " + _rooms_reason(a)
		Msg.CONDOS_JOINED: return "Joined condos into a %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.CONDOS_SPLIT: return "Split a family condo into %d condos on floor %s" % [a, _floor_name(b)]
		Msg.CONDO_REFUND: return "Condo sale paid back $%d" % a
		Msg.FRIEND_ARRIVED: return "A friend moved into a %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.FOOD_WARNING: return "A %s on floor %s had a poor day and will close tomorrow unless trade picks up" % [_kind_name(a), _floor_name(b)]
		Msg.FOOD_CLOSED: return "A %s on floor %s closed for want of customers" % [_kind_name(a), _floor_name(b)]
		Msg.TENANT_LEFT: return "Tenants left a %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.DAILY_SALES: return "Shops settled: %s$%d across %d shop(s)" % ["-" if a < 0 else "", absi(a), b]
		Msg.QUARTER_SETTLED: return "Quarter closed: rent $%d, running costs $%d" % [a, b]
		Msg.TRIP_UNREACHABLE: return "%d people cannot reach their goal: a trip may change elevators only once, at a lobby" % a
		Msg.CASINO_INCIDENT: return "Trouble at the casino, and no security office to stop it"
		Msg.GUEST_UNREACHED: return "Hotel guests could not reach their room and left"
		Msg.VIP_ARRIVED: return "A VIP has arrived: choose the rate on the notice"
		Msg.VIP_DECLINED: return "The VIP was turned away: another visit in a few days"
		Msg.VIP_GOOD: return ("The VIP left delighted" if b & VipScript.WHY_ALL == 0 else "The VIP left satisfied, overlooking the travel (%s)" % vip_reasons(b)) + vip_penthouse_line(b)
		Msg.VIP_BAD: return "The VIP left disappointed (%s): another will visit in a few days" % vip_reasons(b) + vip_penthouse_line(b)
		Msg.FIRE_STARTED: return "Fire in a %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.FIRE_OUT: return "Guards put out the fire in a %s on floor %s" % [_kind_name(a), _floor_name(b)]
		Msg.ROOM_BURNED: return "A %s on floor %s burned out and stands charred until repaired" % [_kind_name(a), _floor_name(b)]
		Msg.ROOM_REPAIRED: return "A %s on floor %s was repaired" % [_kind_name(a), _floor_name(b)]
		Msg.RESCUE_ARRIVED: return "The rescue craft arrived: %d fire(s) put out, %d room(s) lost" % [a, b]
		Msg.THREAT_NOTICE: return "An anonymous notice: a device is hidden in the tower"
		Msg.THREAT_PAID: return "The payment was made and the threat ended"
		Msg.THREAT_FOUND: return "Guards found the device on floor %s in time" % _floor_name(a)
		Msg.THREAT_EXPLODED: return "The device went off: floors %s to %s are destroyed" % [_floor_name(a), _floor_name(b)]
		Msg.TREASURE_FOUND: return "Diggers on floor %s struck buried treasure: $%d paid to the tower" % [_floor_name(a), b]
		Msg.FLYPAST: return "A lantern craft drifts across the night sky"
		Msg.PIPE_BURST: return "A pipe burst in a %s on floor %s: the water will spread down" % [_kind_name(a), _floor_name(b)]
		Msg.PIPE_STOPPED: return "The water stopped, down to floor %s (%s)" % [_floor_name(a), "plumber or maintenance" if b == 0 else ("no rooms below" if b == 1 else "it reached the lobby")]
		Msg.CAR_STALLED: return "An elevator car stalled on floor %s with riders aboard" % _floor_name(b)
		Msg.COGEN_OUTAGE: return "The co-generation plant on floor %s tripped out: a fast repair is offered" % _floor_name(a)
		Msg.COGEN_UNSERVICED: return "The co-generation plant on floor %s has missed its maintenance visits: it saves half until a service elevator reaches it" % _floor_name(a)
		Msg.CAR_RESUMED: return "A stalled elevator car is back in service"
		Msg.FESTIVAL_NOTICE: return "A street festival is announced for the weekend"
		Msg.FESTIVAL_BEGAN: return "The street festival has begun%s" % (" (you sponsored it)" if a == 1 else "")
		Msg.WEDDING_SET: return "The cathedral is ready: a wedding is set for quarter %d of year %d, at midday on the weekend" % [a, b]
		Msg.WEDDING_CALLED_OFF: return "The wedding was called off (%s). It will be tried again next weekend" % ("a fire in the tower" if a == 0 else "the cathedral is cut off or burned")
		Msg.WEDDING_FAILED: return "Only %d of the %d guests needed made it to the wedding. Clear the lobby and the lifts to the top; it will be tried again next weekend" % [a, b]
		Msg.WEDDING_DONE: return "The cathedral bells ring: %d guests saw the wedding. Your tower has reached the top rank%s%s" % [a, _lot_label((b >> 1) & 511), (" (cheats were used)" if b & 1 == 1 else "") + (" (modded)" if b & 1024 != 0 else "")]
		Msg.DISTRICT_FORMED: return "A district has formed: %s, %d rooms that lift each other" % [DistrictsScript.name_of(a), b]
		Msg.DISTRICT_BROKEN: return "%s has broken up: its rooms no longer hold together" % DistrictsScript.name_of(a)
		Msg.NYE_SKIPPED: return "No New Year's crowd: the city wants %s" % _nye_wants(a, b)
		Msg.NYE_BOOKED: return "New Year's Eve: hotel bookings are full tonight (%d rooms)%s" % [a, ", and the roof hosts the midnight fireworks" if b == 1 else ""]
		Msg.NYE_TURNED: return "New Year's crowd: %d guests turned away, build more hotel rooms" % a
		Msg.NYE_MIDNIGHT: return "Midnight: the New Year's fireworks%s" % (" from the roof" if a == 1 else "")
		Msg.NYE_SUMMARY: return "New Year's Day: %d stays hosted, %d guests turned away" % [a, b]
		Msg.NYE_TAKINGS: return "New Year's Day: the party premium added $%d" % a
		Msg.PARADE_SKIPPED: return "No parade this year: the city wants %s" % _parade_wants(a, b)
		Msg.PARADE_NOTICE: return "The Thanksgiving parade steps off at 09:00: choose to watch or sponsor a float"
		Msg.PARADE_BEGAN: return "The Thanksgiving parade is marching past the tower%s" % (" (your float leads the way)" if a == 1 else "")
		Msg.FOURTH_SKIPPED: return "No Fourth of July this year: the city wants %s" % _fourth_wants(a, b)
		Msg.FOURTH_NOTICE: return "Fourth of July: choose the fireworks, host from your roof or leave it to the city until 17:00" if a == 1 else "Fourth of July: the city's fireworks are tonight (your tower has no deck to host from)"
		Msg.FOURTH_BEGAN: return "Your tower hosts the fireworks at 21:00" if a == 1 else "Fourth of July: the city's fireworks are tonight"
		Msg.FOURTH_POSTPONED: return "Rain: the Fourth of July fireworks are moved to tomorrow night"
		Msg.RUSH_REPORT: return rush_report_text(a, b)
		Msg.FOURTH_REFUND: return "Fourth of July: the roof deck is gone, so the $%d hosting fee is paid back and the city sets off its own show" % a
		Msg.FOURTH_TAKINGS: return "Fourth of July: the fireworks brought %d extra customers and onlookers to your shops, roofs, decks and lobby%s" % [a, " (your roof show)" if b == 1 else ""]
		Msg.PETTY_CRIME: return "Petty crime in the tower: children with no school place are running wild"
		Msg.ROOM_DIRTY: return "A hotel room needs cleaning"
		Msg.PESTS_WARNING: return "A dirty hotel room will get pests soon"
		Msg.PESTS_FOUND: return "Pests in a hotel room: demolish it to clear them"
		Msg.DEMAND_RAISED: return "Your tower needs %s" % _demand_name(a)
		Msg.DEMAND_COMING: return "Coming soon: your tower will need %s" % _demand_name(a)
		Msg.DEMAND_CLEARED: return "Your tower no longer needs %s" % _demand_name(a)
		Msg.STAR_PROMOTED: return "Your tower has grown to %d stars. New buildings are open to you." % a
	return "Something happened"


static func _demand_name(id: int) -> String:
	match id:
		1: return "security"
		2: return "a suite"
		3: return "medical care"
		4: return "recycling"
		5: return "parking"
		6: return "lunch places"
		7: return "more hotel rooms for the New Year's crowd"
		8: return "a restaurant or bar for the New Year's crowd"
	return "something"


## What a skipped New Year's Eve wanted (NewYear.WHY_*), in words: stars, a number of hotel rooms, or somewhere to eat.
static func _nye_wants(why: int, number: int) -> String:
	match why:
		1: return "%d stars" % number
		2: return "%d hotel rooms" % number
	return "a restaurant or bar"


## What a skipped Fourth of July wanted (FourthOfJuly.WHY_*), in words.
static func _fourth_wants(why: int, number: int) -> String:
	if why == 1:
		return "a tower of %d stars" % number
	return "a population of %d" % number


## What a skipped parade wanted (Parade.WHY_*), in words.
static func _parade_wants(why: int, number: int) -> String:
	match why:
		1: return "a tower of %d stars" % number
		2: return "a ground lobby %d wide" % number
		3: return "%d food or shop rooms on floors 1 to 3" % number
	return "a population of %d" % number


## Room placement and replace can also pass on bulldoze refusals; use the table that knows the code.
static func _rooms_reason(code: int) -> String:
	if Ghost.ROOM_TEXT.has(code) or not Ghost.BULLDOZE_TEXT.has(code):
		return Ghost.reason_text("rooms", code)
	return Ghost.reason_text("bulldoze", code)


## Entry i (0 is the oldest) as one line, e.g. "Y1 Q1 WD1  05:00  Built office on floor 2".
func line_for(i: int) -> String:
	var e := tower.messages.entry(i)
	if e[1] == Msg.RUSH_REPORT:
		var worst: int = RushReportScript.unpack(e[2], e[3])[1]
		return "%s  %s" % [stamp(e[0]), rush_report_text(e[2], e[3], RushCard.shaft_name(tower, worst) if worst != 0 else "")]
	return "%s  %s" % [stamp(e[0]), describe(e[1], e[2], e[3], tower.names.name_seed)]


## Every entry as a line, oldest first. Nothing is shortened.
func all_lines() -> Array[String]:
	var lines: Array[String] = []
	for i in _count():
		lines.append(line_for(i))
	return lines


## The lines the open log shows now: the window of ROWS entries starting at first_row.
func visible_lines() -> Array[String]:
	var lines: Array[String] = []
	for i in range(first_row, mini(first_row + ROWS, _count())):
		lines.append(line_for(i))
	return lines


func _refresh(force: bool = false) -> void:
	if _line == null:
		return
	var count := _count()
	var newest := 0
	if count > 0:
		newest = tower.messages.entry(count - 1)[0]
	if not force and count == _shown_count and newest == _shown_tick:
		return
	_shown_count = count
	_shown_tick = newest
	_line.text = EMPTY_TEXT if count == 0 else line_for(count - 1)
	if _follow:
		first_row = _max_offset()
	first_row = clampi(first_row, 0, _max_offset())
	_text.text = "\n".join(visible_lines()) if count > 0 else EMPTY_TEXT
	_bar.max_value = count
	_bar.page = mini(ROWS, count)
	_bar.set_value_no_signal(first_row)
	_bar.visible = count > ROWS


func _on_bar_changed(value: float) -> void:
	scroll_by(roundi(value) - first_row)


## " (Tall)" for a top rank reached on a lot other than Classic (#621), else "": the WEDDING_DONE entry carries the preset.
static func _lot_label(lot_id: int) -> String:
	return " (%s)" % LotScript.NAMES[lot_id] if lot_id > LotScript.CLASSIC and lot_id < LotScript.NAMES.size() else ""
