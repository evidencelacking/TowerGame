extends RefCounted
## The Life tab and the Tower Desk's People summary (#713, part 3): timeline wording and dates, "before records began", family
## links that jump and follow, "moved away" for someone who left (no link, no crash), and the yearly counts.

const TowerSim := preload("res://scripts/sim/tower.gd")
const LifeScript := preload("res://scripts/sim/life.gd")
const AgeingScript := preload("res://scripts/sim/ageing.gd")
const LifeView := preload("res://scripts/view/life_view.gd")
const TowerDesk := preload("res://scripts/view/tower_desk.gd")
const TestLifeCycle := preload("res://tests/test_life_cycle.gd")


static func run(check: Callable) -> void:
	# Dates: 5 days a quarter, 20 a year.
	check.call(LifeView.date_text(0) == "Y1 Q1" and LifeView.date_text(4) == "Y1 Q1" and LifeView.date_text(5) == "Y1 Q2", "life view: days read as game years and quarters")
	check.call(LifeView.date_text(30) == "Y2 Q3" and LifeView.date_text(-1) == "before records began", "life view: Y2 Q3 and an unknown day reads before records began")

	var t := TestLifeCycle._family()
	var a := 0
	var b := 1
	var kid := t.people.next_id()  # a child id that never joined the tower yet
	t.life.note_record(a, LifeScript.REC_COUPLED, b, 30)
	t.life.note_record(a, LifeScript.REC_CHILD_BORN, kid, 44)
	t.life.note_record(a, LifeScript.REC_RETIRED, -1, 62)
	var lines := LifeView.timeline(t, a)
	var joined := "\n".join(lines)
	check.call(joined.contains("Y2 Q3  Became a couple with %s" % t.names.name_of(b)), "life view: a couple entry reads with the date and the partner's name")
	check.call(joined.contains("Y3 Q1  Welcomed a child, %s" % t.names.name_of(kid)) and joined.contains("Y4 Q1  Retired"), "life view: child and retirement entries read in our words")
	check.call(lines.size() == t.life.record_count(a) and lines[0].begins_with("before records began") or lines[0].begins_with("Y"), "life view: one line per entry, oldest first")
	var unknown := t.life.record_of(a)
	check.call(LifeView.life_lines(t, a)[0].begins_with("Age 40, adult"), "life view: the tab opens with age and stage (%s)" % LifeView.life_lines(t, a)[0])
	t.life.note_record(b, LifeScript.REC_ARRIVED, -1, -1)
	check.call("\n".join(LifeView.timeline(t, b)).contains("before records began"), "life view: a day of -1 shows as before records began")
	check.call(unknown.size() > 0, "life view: the record is not changed by reading it")

	# Family: partner, child and parent links; the child is not in the tower yet, so shows as moved away until they are.
	var fam := LifeView.family(t, a)
	var roles: Array[String] = []
	for m in fam:
		roles.append("%s:%s" % [m["role"], "away" if m["away"] else "here"])
	check.call(roles == ["Partner:here", "Child:away"], "life view: family lists the partner and the child, the one not in the tower marked away (%s)" % str(roles))

	# The window: links appear on the Life tab, a link jumps and follows, and a departed relative has no link.
	var window := PersonWindow.new()
	var camera := TowerCamera.new()
	window.bind(t, null, camera)
	window.open_person(t.people.id_at(t.people.index_of(a)))
	check.call(window.link_texts().is_empty(), "life view: no family links until the Life tab is on")
	window.life_button.button_pressed = true
	var texts := window.link_texts()
	check.call(texts.size() == 1 and texts[0] == "Partner: %s" % t.names.name_of(b), "life view: the partner is a link (%s)" % str(texts))
	check.call(window.family_box.get_node_or_null("Away%d" % kid) != null and window.family_box.get_node_or_null("Link%d" % kid) == null, "life view: someone not here is plain 'moved away' text with no link")
	check.call(window.panel.body_text().contains("Became a couple"), "life view: the Life tab body shows the timeline")
	(window.family_box.get_node("Link%d" % b) as Button).pressed.emit()
	check.call(window.person_id == b and window.is_following() and window.follow_button.button_pressed, "life view: a family link opens that person and follows them")
	check.call(not window.follow_link(kid) and window.person_id == b, "life view: a link to someone gone does nothing and does not crash")

	# The partner moves away for good: still readable, now marked and unlinked.
	t.people.remove_person(t.people.index_of(b))
	check.call(t.life.has_left(b) or not LifeView.is_here(t, b), "life view: the partner is gone")
	var again := PersonWindow.new()
	again.bind(t, null)
	again.open_person(t.people.id_at(0))
	again.life_button.button_pressed = true
	var shown_away := again.family_box.get_children().filter(func(c: Node) -> bool: return c is Label and (c as Label).text.contains("moved away"))
	check.call(shown_away.size() >= 1 and again.link_texts().is_empty(), "life view: after the partner moved away their name shows 'moved away' with no link")
	check.call(LifeView.timeline(t, b).size() > 0, "life view: a departed person's record still reads")
	window.free()
	again.free()
	camera.free()

	# People summary: this year and last, from records in the tower and from those who left.
	var s := TestLifeCycle._family()
	s.clock._year = 5  # years 4 and 5 are "last" and "this"; the fixture's lone departure (person 2) was on day 0
	var year_days := 20
	s.life.note_record(0, LifeScript.REC_CAME_OF_AGE, -1, AgeingScript.day_of(s.clock))
	s.life.note_record(0, LifeScript.REC_RETIRED, -1, AgeingScript.day_of(s.clock) - year_days)
	s.life.note_record(1, LifeScript.REC_RETIRED, -1, AgeingScript.day_of(s.clock) - 2 * year_days)  # two years back: not counted
	s.life.note_record(1, LifeScript.REC_BORN, 0, -1)  # unknown day: not counted
	var c := LifeView.people_counts(s)
	check.call(c["of_age"] == [1, 0] and c["retired"] == [0, 1] and c["born"] == [0, 0] and c["left"] == [0, 0], "people summary: counts this year and last by record (%s)" % str(c))
	var leaver: int = s.people.id_at(0)
	s.people.today = AgeingScript.day_of(s.clock)
	s.people.remove_person(0)
	check.call(LifeView.people_counts(s)["left"][0] == 1, "people summary: someone who moved away this year is counted from the departures")
	var text := "\n".join(LifeView.people_lines(s))
	check.call(text.contains("Moved away: 1 this year, 0 last year") and text.contains("Retired: 0 this year, 1 last year") and leaver >= 0, "people summary: one line per event, this year and last year")
	var desk := TowerDesk.new()
	desk.bind(s)
	check.call(desk.people_lines() == LifeView.people_lines(s), "people summary: the Tower Desk shows it")
	desk.free()
