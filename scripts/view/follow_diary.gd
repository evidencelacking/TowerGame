extends RefCounted
## The diary of a followed person (#581): short lines about their day, built only from sim facts seen
## while following (the plan, the room they head for, how long they queued for a lift and which shaft
## they rode, stress at each trip on the 0 to 300 scale, lunch place, mood and its biggest reason,
## complaints about their rooms). Nothing is guessed: a line is written only when the sim state changed.
## The sim keeps no per-person history, so this view-side ring buffer holds the newest MAX_EVENTS lines
## and is thrown away when following ends or the person leaves. It reads the sim and never writes it.
## Nothing runs unless a window has called begin(): an unfollowed tower pays nothing.

const PeopleScript := preload("res://scripts/sim/people.gd")
const CarsScript := preload("res://scripts/sim/cars.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const PersonInfo := preload("res://scripts/view/person_info.gd")
const DisruptionLook := preload("res://scripts/view/disruption_look.gd")
const StoryFeed := preload("res://scripts/view/story_feed.gd")
const StoryArcsScript := preload("res://scripts/sim/story_arcs.gd")

const MAX_EVENTS := 24  ## Lines kept; the oldest drop off.

var person_id: int = -1  ## The person followed, or -1 when not following.
var _events: Array[String] = []
var _name: String = ""
var _goal: int = -1
var _trip: int = PeopleScript.TRIP_IDLE
var _trip_start: int = 0  ## Minute of the day the current trip began.
var _queued: bool = false
var _queue_shaft: int = -1
var _queue_floor: int = 0
var _wait_start: int = -1  ## Minute of the day the person joined a lift queue, or -1 when the join was not seen.
var _ride_shaft: int = -1  ## Shaft of the car being ridden, or -1.
var _ride_dest: int = 0  ## Floor the rider is bound for (the car may move several floors between two looks).
var _band: int = 0
var _origin: int = PeopleScript.NONE  ## Room the person was last seen in while idle (trip_from is stale until the router starts the trip).
var _mood: int = 0
var _cross_seen: Array = []  ## The latest crossing noted in the diary: [mode, bridge floor, building entered] (#712).
var _complaints: Dictionary = {}  ## "home"/"work" -> Array of reasons last seen.
var _stories: Dictionary = {}  ## Story template id -> [step, phase, misses] last seen, for the stories this person is cast in (#632).


## The lines kept, oldest first.
func events() -> Array[String]:
	return _events


func person_name() -> String:
	return _name


func is_active() -> bool:
	return person_id != -1


## Starts following a person: clears the diary and notes where they stand now. False if there is no such person.
func begin(tower: Object, id: int) -> bool:
	end()
	var i: int = tower.people.index_of(id)
	if i == -1:
		return false
	person_id = id
	var people: PeopleScript = tower.people
	_name = tower.names.name_of(id)
	_goal = people.goal_of(i)
	_trip = people.trip_state(i)
	_trip_start = _now(tower)
	_band = people.stress_band(i)
	_mood = people.mood_of(i)
	_origin = people.location_of(i)
	_read_lift(tower, id)
	_complaints = {}
	for slot: String in ["home", "work"]:
		_complaints[slot] = _reasons_for(tower, _room_of(people, i, slot))
	var parts: Array[String] = []
	if people.home_of(i) != PeopleScript.NONE:
		parts.append("lives in %s" % PersonInfo.room_label(tower, people.home_of(i)))
	if people.work_of(i) != PeopleScript.NONE:
		parts.append("works in %s" % PersonInfo.room_label(tower, people.work_of(i)))
	if parts.is_empty():
		parts.append("is visiting")
	_add(tower, "Following %s, who %s. Stress %s, mood %d." % [_name, " and ".join(parts), _stress_text(people, i), _mood])
	_stories = {}
	_cross_seen = tower.crossing.last_crossing(id)  # only crossings made while following are written
	_observe_stories(tower)
	return true


## Forgets everything (the person left, or following stopped).
func end() -> void:
	person_id = -1
	_events = []
	_stories = {}
	_cross_seen = []
	_wait_start = -1


## Notes what changed since the last call. Returns false, and ends the diary, when the person is gone.
func observe(tower: Object) -> bool:
	if person_id == -1:
		return false
	var people: PeopleScript = tower.people
	var i: int = people.index_of(person_id)
	if i == -1:
		end()
		return false
	var goal := people.goal_of(i)
	if goal != _goal:
		_goal = goal
		_add(tower, _plan_text(tower, i, goal))
	var trip := people.trip_state(i)
	if trip != PeopleScript.TRIP_IDLE and _trip == PeopleScript.TRIP_IDLE:
		_trip_start = _now(tower)
		_add(tower, "Sets off from %s for %s. Stress %s." % [PersonInfo.room_label(tower, _origin), PersonInfo.room_label(tower, people.goal_room(i)), _stress_text(people, i)])
	_observe_lift(tower, people, i)
	_observe_crossing(tower)
	if trip == PeopleScript.TRIP_IDLE and _trip != PeopleScript.TRIP_IDLE:
		var place := people.location_of(i)
		if place == PeopleScript.NONE:
			_add(tower, "Leaves the tower after %d min. Stress %s." % [_since(tower, _trip_start), _stress_text(people, i)])
		else:
			_add(tower, "Arrives at %s after %d min. Stress %s." % [PersonInfo.room_label(tower, place), _since(tower, _trip_start), _stress_text(people, i)])
	_trip = trip
	if trip == PeopleScript.TRIP_IDLE:
		_origin = people.location_of(i)
	var band := people.stress_band(i)
	if band != _band:
		_add(tower, ("Stress rises: %s." if band > _band else "Calms down: stress %s.") % _stress_text(people, i))
		_band = band
	var mood := people.mood_of(i)
	if mood != _mood:
		_add(tower, _mood_text(tower, i, _mood, mood))
		_mood = mood
	for slot: String in ["home", "work"]:
		var room := _room_of(people, i, slot)
		var now := _reasons_for(tower, room)
		var before: Array = _complaints.get(slot, [])
		for reason: int in now:
			if not before.has(reason):
				_add(tower, "Complains about their %s room (%s): %s." % [slot, PersonInfo.room_label(tower, room), DisruptionLook.reason_text(reason)])
		_complaints[slot] = now
	_observe_stories(tower)
	return true


## A crossing between the towers (#712), read from the sim's record of the person's latest one: "Crosses to the east tower by
## the 30th-floor bridge." or "... by the street."
func _observe_crossing(tower: Object) -> void:
	var crossing: Array = tower.crossing.last_crossing(person_id)
	if crossing.is_empty() or crossing == _cross_seen:
		return
	_cross_seen = crossing
	var side := "east" if int(crossing[2]) == 1 else "west"
	if int(crossing[0]) == 2:
		_add(tower, "Crossed to the %s tower by the %s-floor bridge." % [side, ordinal(int(crossing[1]))])
	else:
		_add(tower, "Crossed to the %s tower by the street." % side)


## 1st, 2nd, 3rd, 11th, 30th.
static func ordinal(n: int) -> String:
	var tail := n % 100
	var suffix := "th"
	if tail < 11 or tail > 13:
		match n % 10:
			1:
				suffix = "st"
			2:
				suffix = "nd"
			3:
				suffix = "rd"
	return "%d%s" % [n, suffix]


## Story beats (#632), read from the sim's story state: a line when a story this person is cast in starts (or is first seen),
## reaches its next step, asks, is disappointed, or ends (the ending is found in the message log).
func _observe_stories(tower: Object) -> void:
	var arcs = tower.story_arcs
	if arcs.open_count() == 0 and _stories.is_empty():
		return
	var seen := {}
	for n: int in arcs.stories_of(person_id):
		var item := StoryFeed.open_item(tower, n)
		var key: int = item["template"]
		var sig: Array = [item["step"], item["phase"], arcs.story_view(n)["misses"]]
		var was: Variant = _stories.get(key)
		seen[key] = true
		_stories[key] = sig
		if was == null or was[0] != sig[0]:
			_add(tower, "Story, %s: %s" % [item["title"], item["line"]])
		elif was[1] != sig[1] and sig[1] == StoryArcsScript.OPEN:
			_add(tower, "Story, %s: %s." % [item["title"], item["due"]])
		elif was[2] != sig[2]:
			_add(tower, "Story, %s: %s" % [item["title"], StoryFeed.fill(tower, StoryArcsScript.STALL_LINE, item["cast"])])
	for key: int in _stories.keys():
		if seen.has(key):
			continue
		_stories.erase(key)
		for done: Dictionary in StoryFeed.finished(tower, 4):
			if done["template"] == key and (done["cast"] as Array).has(person_id):
				_add(tower, "Story, %s: %s" % [done["title"], done["line"]])
				break


func _observe_lift(tower: Object, people: PeopleScript, i: int) -> void:
	var was_queued := _queued
	var was_ride := _ride_shaft
	var was_dest := _ride_dest
	var was_shaft := _queue_shaft
	var was_qfloor := _queue_floor
	_read_lift(tower, person_id)
	if _queued and not was_queued:
		_wait_start = _now(tower)
		_add(tower, "Waits for the %s at floor %s." % [_shaft_name(tower, _queue_shaft), _floor_name(_queue_floor)])
	if _ride_shaft != -1 and was_ride == -1:
		var waited := "" if _wait_start < 0 else " after waiting %d min" % _since(tower, _wait_start)
		var at := " at floor %s" % _floor_name(was_qfloor) if was_queued else ""  # the floor is known only if the queue was seen
		_add(tower, "Boards the %s%s%s, bound for floor %s. Stress %s." % [_shaft_name(tower, _ride_shaft), at, waited, _floor_name(_ride_dest), _stress_text(people, i)])
		_wait_start = -1
	elif _ride_shaft == -1 and was_ride != -1 and not _queued:
		_add(tower, "Gets off the %s at floor %s." % [_shaft_name(tower, was_ride), _floor_name(was_dest)])
	if not _queued and was_queued and _ride_shaft == -1:
		_wait_start = -1  # left the queue without a car
		_add(tower, "Leaves the queue for the %s at floor %s. Stress %s." % [_shaft_name(tower, was_shaft), _floor_name(was_qfloor), _stress_text(people, i)])


## Where the person stands in the lift system now: in a hall queue, or in a car.
func _read_lift(tower: Object, id: int) -> void:
	_queued = false
	_ride_shaft = -1
	var entry: Array = tower.rooms._queue.get(id, [])
	if not entry.is_empty():
		_queued = true
		_queue_shaft = entry[1]
		_queue_floor = entry[2]
		return
	for n in tower.rooms._cars.size():
		for rider: Array in tower.rooms._riders[n]:
			if rider[0] == id:
				_ride_shaft = tower.rooms._cars[n][CarsScript.SHAFT]
				_ride_dest = rider[1]
				return


func _plan_text(tower: Object, i: int, goal: int) -> String:
	var people: PeopleScript = tower.people
	if goal == PeopleScript.DEST_LUNCH and people.lunch_room.is_valid():
		var room: int = people.lunch_room.call(person_id)
		if room == PeopleScript.LUNCH_AT_DESK:
			return "Lunch time: eats at the desk."
		if room == PeopleScript.NONE:
			return "Lunch time: leaves the tower to eat."
		return "Lunch time: goes to %s." % PersonInfo.room_label(tower, room)
	if goal == PeopleScript.DEST_BREAK:
		return "Break time."
	return "Plan: %s (%s)." % [PersonInfo.DEST_NAMES[goal].to_lower(), PersonInfo.room_label(tower, people.goal_room(i))]


## "Mood 62 -> 58 (travel waits -17)": the biggest reason the sim gives, or none when it lists none.
func _mood_text(tower: Object, i: int, before: int, after: int) -> String:
	var reasons: Array[Array] = tower.mood_factors(i)
	var text := "Mood %d -> %d" % [before, after]
	if reasons.is_empty():
		return text + "."
	var best: Array = reasons[0]
	for factor: Array in reasons:
		if absi(factor[1]) > absi(best[1]):
			best = factor
	return "%s (%s %+d)." % [text, MoodScript.REASON_NAMES[best[0]], best[1]]


func _reasons_for(tower: Object, room: int) -> Array:
	if room == PeopleScript.NONE:
		return []
	return tower.complaint_reasons(room)


func _room_of(people: PeopleScript, i: int, slot: String) -> int:
	return people.home_of(i) if slot == "home" else people.work_of(i)


func _stress_text(people: PeopleScript, i: int) -> String:
	return "%d/%d (%s)" % [people.stress_of(i), PeopleScript.STRESS_MAX, PersonInfo.BAND_NAMES[people.stress_band(i)].to_lower()]


func _shaft_name(tower: Object, shaft: int) -> String:
	return "%s (column %d)" % [CatalogueScript.display_name(tower.rooms.kind_of(shaft)).to_lower(), tower.rooms.shaft_x(shaft)]


func _now(tower: Object) -> int:
	return tower.clock.minute_of_day()


## Game minutes since a minute of the day (a tick is not a minute: the clock scales them).
func _since(tower: Object, start: int) -> int:
	return posmod(_now(tower) - start, 1440)


func _floor_name(floor_number: int) -> String:
	return "B%d" % -floor_number if floor_number < 0 else str(floor_number)


func _add(tower: Object, text: String) -> void:
	_events.append("%s  %s" % [PersonInfo.clock_text(tower.clock.minute_of_day()), text])
	if _events.size() > MAX_EVENTS:
		_events.pop_front()
