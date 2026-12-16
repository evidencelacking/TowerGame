extends RefCounted
## Tenant stories, view (#632): the Stories list from a tower with one open and one finished story, the finished list's cap and
## order, the click that opens and follows a cast member, the diary lines for a story's beats, the story named in the person and
## room windows, the cast markers (and that they cost nothing with no open story), and that none of it changes the sim hash.

const TowerSim := preload("res://scripts/sim/tower.gd")
const SA := preload("res://scripts/sim/story_arcs.gd")
const Messages := preload("res://scripts/sim/messages.gd")
const Life := preload("res://scripts/sim/life.gd")
const TestStoryArcs := preload("res://tests/test_story_arcs.gd")
const StoryFeed := preload("res://scripts/view/story_feed.gd")
const FollowDiary := preload("res://scripts/view/follow_diary.gd")
const NewsTicker := preload("res://scripts/view/news_ticker.gd")
const StoryMarkers := preload("res://scripts/view/story_markers.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const MessageLogScript := preload("res://scripts/view/message_log.gd")


static func _contains(lines: Array[String], needle: String) -> bool:
	for line in lines:
		if needle in line:
			return true
	return false


static func run(check: Callable) -> void:
	# A tower with one open story (Last season, waiting for the retirement) and one finished (Rising firm's epilogue, from the log).
	var t := TestStoryArcs._tower(7, 6)
	var senior: int = t.people.id_at(0)
	var other: int = t.people.id_at(1)
	var senior_room: int = t.people.work_of(0)
	t.story_arcs.load_ints(TestStoryArcs._state(t, [[SA.TEMPLATE_LAST_SEASON, senior, -1, 1, SA.WAITING, 0, 0, t.tick, 0]]))
	t.messages.add(100, Messages.STORY_STEP, SA.pack(SA.TEMPLATE_RISING, 2, 0), SA.pack_cast([other] as Array[int]))
	var hash_before := t.state_hash()

	var open := StoryFeed.open_items(t)
	check.call(open.size() == 1 and open[0]["title"] == "Last season" and open[0]["names"] == t.names.name_of(senior), "stories: one open story, its title and cast name")
	check.call((open[0]["line"] as String).contains("counting the days to retirement") and (open[0]["line"] as String).contains(t.names.name_of(senior)), "stories: the current beat as one line with the name")
	var done := StoryFeed.finished(t)
	check.call(done.size() == 1 and done[0]["title"] == "Rising firm" and (done[0]["line"] as String).contains("bonus") and not done[0]["sad"], "stories: one finished story with its epilogue line")

	# Open ask: the deadline shows as days left.
	var asking := TestStoryArcs._tower(7, 6)
	var asker: int = asking.people.id_at(0)
	asking.story_arcs.load_ints(TestStoryArcs._state(asking, [[SA.TEMPLATE_LAST_SEASON, asker, -1, 0, SA.PENDING, 0, 0, asking.tick, 0]]))
	asking.story_arcs._step(asking, 0, SA.TR.day_of(asking.clock), true)
	var ask_item := StoryFeed.open_item(asking, 0)
	check.call(ask_item["phase"] == SA.OPEN and (ask_item["due"] as String).contains("cafe") and (ask_item["due"] as String).contains("due in %d days" % SA.ASK_DEADLINE_DAYS), "stories: an open ask names what is wanted and the days left")

	# The finished list: newest first, capped at 10, early endings included (sad and gone).
	var many := TowerSim.new(1, 0)
	many.names.name_seed = 7
	for n in 12:
		many.messages.add(10 + n, Messages.STORY_ENDED, SA.pack(SA.TEMPLATE_NEWLYWEDS, 1, n % 2), SA.pack_cast([n, n + 20] as Array[int]))
	many.messages.add(5, Messages.STORY_STEP, SA.pack(SA.TEMPLATE_NEWLYWEDS, 1, 0), SA.pack_cast([1, 2] as Array[int]))  # a middle step is not a finish
	var list := StoryFeed.finished(many)
	check.call(list.size() == StoryFeed.FINISHED_SHOWN and list[0]["tick"] == 21 and list[9]["tick"] == 12, "stories: the last 10 finished, newest first, a middle step not counted")
	check.call(list[0]["sad"] == true and list[1]["sad"] == false and (list[1]["line"] as String).contains("left the tower"), "stories: a sad ending and a cast who left read differently")

	# Ticker wording: every story message is a short line (it shows on the one-line ticker and log).
	var longest := 0
	for tmpl: Dictionary in SA.TEMPLATES:
		for step in (tmpl["lines"] as Array).size():
			longest = maxi(longest, SA.text(Messages.STORY_STEP, SA.pack(tmpl["id"], step, 0), SA.pack_cast([0, 1] as Array[int]), 7).length())
		longest = maxi(longest, SA.text(Messages.STORY_ENDED, SA.pack(tmpl["id"], 1, 1), SA.pack_cast([0, 1] as Array[int]), 7).length())
		for kind: int in SA.ASK_WANTS:
			longest = maxi(longest, SA.text(Messages.STORY_ASKED, SA.pack(tmpl["id"], 0, kind), SA.pack_cast([0, 1] as Array[int]), 7).length())
	check.call(longest > 0 and longest <= 140, "stories: the longest story log line is %d characters (at most 140)" % longest)
	check.call(MessageLogScript.describe(Messages.STORY_STEP, SA.pack(SA.TEMPLATE_RISING, 0, 0), SA.pack_cast([3] as Array[int]), 7).begins_with("Rising firm: "), "stories: the log words a story beat with its title")

	# The Stories tab: rows for the open and the finished, a click opens and follows the cast member.
	var camera := TowerCamera.new()
	var window := PersonWindow.new()
	window.bind(t, null, camera)
	var ticker := NewsTicker.new()
	ticker.bind(t, camera, window, null)
	check.call(not ticker.is_stories_open(), "stories tab: closed at the start")
	ticker.set_stories_open(true)
	check.call(ticker.is_stories_open() and ticker.stories_button.button_pressed and ticker.story_rows.size() == 2, "stories tab: opens with a row for the open story and one for the finished")
	check.call(ticker.story_rows[0].name == "Open0" and ticker.story_rows[0].text.contains("Last season") and ticker.story_rows[0].text.contains(t.names.name_of(senior)), "stories tab: the open row has title, cast and the beat")
	check.call(ticker.story_rows[1].name == "Done0" and ticker.story_rows[1].text.begins_with("Rising firm: "), "stories tab: the finished row has its epilogue")
	check.call(ticker.open_story(0) and window.person_id == senior and window.is_following() and camera.is_following(), "stories tab: a click opens the cast member and follows them")
	window.close()
	check.call(not ticker.open_story(1) or window.person_id == other, "stories tab: a finished story follows its cast if still here")
	check.call(not ticker.open_story(9), "stories tab: a click past the last row does nothing")
	ticker.set_stories_open(false)
	check.call(not ticker.is_stories_open(), "stories tab: closes")
	var empty := NewsTicker.new()
	empty.bind(TowerSim.new(1, 0), camera, window, null)
	empty.set_stories_open(true)
	check.call(empty.story_rows.is_empty() and empty.stories_panel.get_node("StoriesList/Empty") != null, "stories tab: a tower with no story says so")

	# The person and room windows name the story.
	window.open_person(senior)
	check.call(StoryFeed.person_lines(t, senior) == ["Story: Last season (step 2 of 3)"] and window.panel.body_text().contains("Story: Last season"), "windows: the person window names the story and the step")
	check.call(StoryFeed.person_lines(t, other).is_empty(), "windows: a person outside any story gets no line")
	var room_lines := StoryFeed.room_lines(t, senior_room)
	check.call(room_lines.size() == 1 and room_lines[0].contains("Last season") and room_lines[0].contains(t.names.name_of(senior)), "windows: the room window names the story and the cast")
	check.call(StoryFeed.room_lines(t, -1).is_empty(), "windows: a room with no cast gets no line")

	# Diary: the beats of a followed cast member's story, from the arc state.
	var d := TestStoryArcs._tower(7, 6)
	var who: int = d.people.id_at(0)
	d.story_arcs.load_ints(TestStoryArcs._state(d, [[SA.TEMPLATE_LAST_SEASON, who, -1, 0, SA.PENDING, 0, 0, d.tick, 0]]))
	var diary := FollowDiary.new()
	diary.begin(d, who)
	check.call(_contains(diary.events(), "Story, Last season: ") and _contains(diary.events(), "one last wish"), "diary: following a cast member starts with the story's current beat")
	d.story_arcs._step(d, 0, SA.TR.day_of(d.clock), true)  # the ask is raised
	diary.observe(d)
	check.call(_contains(diary.events(), "asks for a cafe or food place") and _contains(diary.events(), "due in"), "diary: the ask and its deadline")
	TestStoryArcs._place(d, "cafe", 5, 300)
	d.story_arcs._step(d, 0, SA.TR.day_of(d.clock) + 1, false)  # met: on to the wait
	diary.observe(d)
	check.call(_contains(diary.events(), "enjoyed the new lunch spot"), "diary: the next beat when the ask is met")
	var count_before := diary.events().size()
	diary.observe(d)
	check.call(diary.events().size() == count_before, "diary: an unchanged story adds no line")
	d.story_arcs._end(d, 0, true)  # a second missed ask in the sim ends it
	diary.observe(d)
	check.call(_contains(diary.events(), "gave up") or _contains(diary.events(), "without the last wish"), "diary: the ending is read from the log")
	var plain := TestStoryArcs._tower(7, 6)
	var loner := FollowDiary.new()
	loner.begin(plain, plain.people.id_at(0))
	check.call(not _contains(loner.events(), "Story,"), "diary: no story lines when the person is in none")

	# Markers: over the cast's figures only, hidden by the setting and by distance, and free with no open story.
	var markers := StoryMarkers.new()
	markers.bind(t, null, null)
	var figures: Array[Dictionary] = [{"id": senior, "x": 3, "floor": 1}, {"id": other, "x": 6, "floor": 1}]
	check.call(markers.pick(t, figures).size() == 1, "markers: one marker, over the cast member's figure")
	markers.update(figures)
	check.call(markers.picks().size() == 1, "markers: shown with the setting on")
	ViewSettings.story_markers = false
	markers.update(figures)
	check.call(markers.picks().is_empty(), "markers: the setting turns them off")
	ViewSettings.story_markers = true
	var far := Camera2D.new()
	far.zoom = Vector2(1, 1)
	markers.camera = far
	markers.update(figures)
	check.call(markers.picks().is_empty(), "markers: hidden at the whole-tower zoom")
	far.zoom = Vector2(StoryMarkers.MIN_ZOOM, StoryMarkers.MIN_ZOOM)
	markers.update(figures)
	check.call(markers.picks().size() == 1, "markers: shown from zoom %d" % StoryMarkers.MIN_ZOOM)
	var quiet := TowerSim.new(1, 0)
	var idle := StoryMarkers.new()
	idle.bind(quiet, TowerRenderer.new(), null)
	var started := Time.get_ticks_usec()
	for n in 10000:
		quiet.tick += 1
		idle._process(0.0)
	var micros := Time.get_ticks_usec() - started
	check.call(idle.work_done == 0 and idle.picks().is_empty(), "markers: with no open story 10000 frames do no work (%d microseconds in all)" % micros)
	check.call(t.state_hash() == hash_before, "stories view: reading and clicking leave the sim hash unchanged")
	idle.renderer.free()
	for node: Node in [idle, markers, far, ticker, empty, window, camera]:
		node.free()
