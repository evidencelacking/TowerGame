class_name Messages
extends RefCounted
## The message record: a bounded list of (tick, code, a, b) integer entries, oldest first. The sim
## appends when it refuses a command or something notable happens; the view words each code and
## stamps the tick with the game clock. Integers only, so it saves and hashes exactly.

## Refusal codes: a is the sim's reason code (Ledger, Floors or Rooms), b is extra detail.
const PURCHASE_REFUSED := 10
const FLOOR_REFUSED := 11  ## b: floor number.
const LOBBY_REFUSED := 12
const ROOM_REFUSED := 13  ## b: catalogue index.
const BULLDOZE_REFUSED := 14  ## b: floor number.
const REPLACE_REFUSED := 15  ## b: catalogue index.
const STAIRS_REFUSED := 16  ## b: floor number.
const RENT_REFUSED := 17  ## a: Rent result code, b: room id.
## Event codes.
const FLOOR_BUILT := 20  ## a: floor number.
const LOBBY_BUILT := 21  ## a: height in floors.
const ROOM_BUILT := 22  ## a: catalogue index, b: floor number.
const STAIRS_BUILT := 23  ## a: lower floor.
const ROOM_REMOVED := 24  ## a: catalogue index, b: floor number.
const ROOM_REPLACED := 25  ## a: new catalogue index, b: floor number.
const CONDO_REFUND := 26  ## a: dollars paid back.
const STAR_PROMOTED := 27  ## a: the new star rating.
const ESCALATOR_BUILT := 28  ## a: lower floor.
const RENT_SET := 29  ## a: room id, b: new level.
const QUARTER_SETTLED := 30  ## a: rent collected, b: running costs charged, in dollars; logged at a quarter start when either is above 0.
const FRIEND_ARRIVED := 31  ## a: catalogue index, b: floor number.
const TENANT_LEFT := 32  ## a: catalogue index, b: floor number.
const DAILY_SALES := 35  ## a: net dollars across open shops (a loss is negative), b: shops settled; logged each day at settlement.

const GUEST_UNREACHED := 33  ## a: room id. Hotel guests could not reach their room and left.
const PESTS_WARNING := 36  ## a: room id. A dirty hotel room will get pests soon (#149).
const PESTS_FOUND := 37  ## a: room id. A hotel room is infested; only demolition clears it (#149).
const DEMAND_RAISED := 38  ## a: Demands id. The tower needs something (#168).
const DEMAND_CLEARED := 39  ## a: Demands id. The need is met.
const VIP_ARRIVED := 40  ## a: suite room id. A VIP arrived and awaits the owner's answer on the notice (#173, #219).
const VIP_GOOD := 41  ## a: suite room id. The VIP left happy: star 4 can follow.
const VIP_BAD := 42  ## a: suite room id, b: Vip.WHY_* mask of why. The VIP left unhappy; another comes in a few days.
const TRIP_UNREACHABLE := 43  ## a: people whose trip needed a second transfer this minute (#184). Logged at most once a day.
const FIRE_STARTED := 44  ## a: catalogue index, b: floor number. A fire broke out in a room (#217).
const FIRE_OUT := 45  ## a: catalogue index, b: floor number. Guards put the fire in a room out.
const ROOM_BURNED := 46  ## a: catalogue index, b: floor number. A burning room was destroyed.
const RESCUE_ARRIVED := 47  ## a: fires put out, b: rooms lost. The paid rescue craft came.
const THREAT_NOTICE := 48  ## An anonymous notice: a device is hidden in the tower (#218).
const THREAT_PAID := 49  ## The owner paid and it ended.
const THREAT_FOUND := 50  ## a: floor. Guards found the device in time.
const THREAT_EXPLODED := 51  ## a: lowest floor, b: highest floor destroyed.
const CASINO_INCIDENT := 52  ## a: casino room id. A brawl or a cheat with no security office to stop it (#319).
const ROOM_REPAIRED := 53  ## a: catalogue index, b: floor number. A burned-out room was repaired (#373).
const TREASURE_FOUND := 54  ## a: floor number, b: dollars. Digging uncovered the tower's buried treasure (#220).
const FLYPAST := 55  ## A lantern craft drifts across the night sky on a Q4 weekend (#222).
const VIP_DECLINED := 56  ## a: suite room id. The owner turned the VIP away; the visit is put off (#219).
const PIPE_BURST := 57  ## a: catalogue index, b: floor number. A pipe burst in a room and water starts to spread down (#472).
const PIPE_STOPPED := 58  ## a: lowest wet floor, b: how it ended (Pipe.END_*). The water stopped spreading.
const CAR_STALLED := 59  ## a: shaft id, b: floor. An elevator car stalled with riders aboard (#473).
const CAR_RESUMED := 60  ## a: shaft id. A stalled car is back in service.
const FESTIVAL_NOTICE := 61  ## A street festival is announced for the weekend (#474).
const FESTIVAL_BEGAN := 62  ## a: 1 when the owner sponsored it, 0 when not. The festival crowd arrives.
const WEDDING_SET := 63  ## a: quarter, b: year. The cathedral wedding is set for that weekend at midday (#33).
const WEDDING_CALLED_OFF := 64  ## a: Wedding.CALLED_OFF_*. It is retried next weekend.
const WEDDING_FAILED := 65  ## a: guests who arrived, b: guests needed. Retried next weekend.
const WEDDING_DONE := 66  ## a: guests who came, b: 1 if cheats were used (#39) plus 2 * the Lot preset (#621; 0 on Classic) plus 1024 if the tower runs on mods (#627). The top rank is reached.
const DISTRICT_FORMED := 67  ## a: anchor room id (names the district, Districts.name_of), b: rooms in it. Linked rooms became a district (#295).
const DISTRICT_BROKEN := 68  ## a: anchor room id, b: rooms it had. A district fell apart.
const CONDOS_JOINED := 69  ## a: catalogue index of the new family condo, b: floor number (#321).
const CONDOS_SPLIT := 70  ## a: standard condos made, b: floor number (#321).
const JOIN_REFUSED := 71  ## a: the Rooms reason code (#321).
const FOOD_WARNING := 72  ## a: catalogue index, b: floor number. A food shop had a grade C day and closes at tomorrow's evaluation unless trade picks up (#406).
const FOOD_CLOSED := 73  ## a: catalogue index, b: floor number. A food shop closed after grade C (#406).
const NYE_SKIPPED := 74  ## a: NewYear.WHY_*, b: the number wanted. No New Year's crowd: the first requirement the tower misses (#541).
const NYE_BOOKED := 75  ## a: hotel rooms, b: 1 when a deck hosts the volley. Every hotel room is booked tonight.
const NYE_TURNED := 76  ## a: guests turned away at 18:00. The city wants more hotel rooms.
const NYE_MIDNIGHT := 77  ## a: 1 when the volley is from the roof. Midnight: the fireworks.
const NYE_SUMMARY := 78  ## a: stays hosted, b: guests turned away. New Year's Day.
const NYE_TAKINGS := 79  ## a: dollars the New Year's premium added.
const PARADE_SKIPPED := 80  ## a: Parade.WHY_*, b: the number wanted. No parade this year: the first requirement the tower misses (#542).
const PARADE_NOTICE := 81  ## The Thanksgiving parade is announced: the card is open until 09:00.
const PARADE_BEGAN := 82  ## a: 1 when the owner sponsored a float. The parade steps off.
const FOURTH_SKIPPED := 83  ## a: FourthOfJuly.WHY_*, b: the number wanted. No Fourth of July this year: the first requirement missed (#552).
const FOURTH_NOTICE := 84  ## a: 1 when the tower can host. The Fourth of July card is open until 17:00.
const FOURTH_BEGAN := 85  ## a: 1 when the tower hosts the show at 21:00.
const FOURTH_POSTPONED := 86  ## Rain: the hosted show moves to tomorrow night.
const DEMAND_COMING := 88  ## a: Demands id. A demand will open soon (early warning, #558).
const FOURTH_TAKINGS := 87  ## a: extra customers the evening brought, b: 1 when hosted.
const RUSH_REPORT := 90  ## a, b: RushReport.pack_a / pack_b (period and worst shaft, its average wait and the riders who gave up). A rush with riders ended (#582).
const TENANT_ASKED := 91  ## a: TenantRequests.pack (request kind, person id), b: the floor. A tenant asks the owner for something (#584).
const TENANT_MET := 92  ## a: TenantRequests.pack, b: floor * 1000000 + dollars paid. The ask was met in time.
const TENANT_MISSED := 93  ## a: TenantRequests.pack, b: the floor. The deadline passed unmet.
const STORY_STEP := 94  ## a: StoryArcs.pack (template, step), b: StoryArcs.pack_cast. A tenant story began or reached its next step (#631).
const STORY_ASKED := 95  ## a: StoryArcs.pack (template, step, ask kind), b: pack_cast. A story asks the owner for something.
const STORY_STALLED := 96  ## a, b: as STORY_ASKED. The ask was missed once: the story rests and asks again later.
const STORY_ENDED := 97  ## a: StoryArcs.pack (template, step, 1 if a sad ending), b: pack_cast. The story ended early.
const FOURTH_REFUND := 89  ## a: dollars paid back. The roof deck was gone at 17:00 (or on the moved night): the host fee is refunded (#574).
const COGEN_OUTAGE := 99  ## a: floor. The basement plant tripped out; a card offers a fast repair (#675).
const COGEN_UNSERVICED := 100  ## a: floor. The plant missed its second maintenance visit in a row: it saves half until visited (#675).
const PETTY_CRIME := 98  ## a: room id (home of an unplaced child). Petty crime, more of it while children have no school or daycare place (#370).
const ROOM_DIRTY := 34  ## a: room id. Hotel guests checked out; the room needs cleaning (#147).

const CAP := 500  ## Entries kept; the oldest drop first.
const FIELDS := 4

var _entries: Array[int] = []  ## Flat: tick, code, a, b per entry.


func add(at_tick: int, code: int, a: int = 0, b: int = 0) -> void:
	_entries.append_array([at_tick, code, a, b] as Array[int])
	if count() > CAP:
		_entries = _entries.slice(FIELDS)


## True when an entry with this code was logged at or after since_tick. Reads from the newest back.
func recent(code: int, since_tick: int) -> bool:
	var i := count() - 1
	while i >= 0 and _entries[i * FIELDS] >= since_tick:
		if _entries[i * FIELDS + 1] == code:
			return true
		i -= 1
	return false


func count() -> int:
	return _entries.size() / FIELDS


## Entry i (0 is the oldest) as [tick, code, a, b].
func entry(i: int) -> Array[int]:
	var base := i * FIELDS
	return [_entries[base], _entries[base + 1], _entries[base + 2], _entries[base + 3]] as Array[int]


## Flat ints for hashing and saving: the count, then the entries.
func state_ints() -> Array[int]:
	var ints: Array[int] = [count()]
	ints.append_array(_entries)
	return ints


static func valid_ints(ints: Array) -> bool:
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	return ints.size() >= 1 and ints[0] >= 0 and ints[0] <= CAP and ints.size() == 1 + FIELDS * ints[0]


func load_ints(ints: Array) -> void:
	_entries = []
	for i in range(1, ints.size()):
		_entries.append(ints[i])
