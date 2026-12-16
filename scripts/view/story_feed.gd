extends RefCounted
## Tenant stories for the view (#632): the open stories and the last finished ones as lines of text with a click target, the
## story lines for the person and room windows and the follow diary. Reads the sim's story state (StoryArcs) and the message log
## only; nothing is written and nothing is kept, so a tower with no story costs a count and an empty loop.
## An open story is {"template", "title", "cast": Array[int], "names": String, "line": String, "due": String, "phase", "step", "steps"}.
## A finished story is {"tick", "template", "title", "cast", "names", "line", "sad": bool}.

const SA := preload("res://scripts/sim/story_arcs.gd")
const Msg := preload("res://scripts/sim/messages.gd")
const TR := preload("res://scripts/sim/tenant_requests.gd")
const PeopleScript := preload("res://scripts/sim/people.gd")
const MoodScript := preload("res://scripts/sim/mood.gd")
const VC := preload("res://scripts/view/view_consts.gd")

const FINISHED_SHOWN := 10  ## Finished stories listed.


## The cast's names, "Ann" or "Ann and Bob", from the names the player sees (renames included).
static func names_of(tower: Object, cast: Array[int]) -> String:
	var out: Array[String] = []
	for id in cast:
		out.append(tower.names.name_of(id))
	return " and ".join(out)


## A template line with {a} and {b} filled in.
static func fill(tower: Object, line: String, cast: Array[int]) -> String:
	return line.replace("{a}", tower.names.name_of(cast[0])).replace("{b}", tower.names.name_of(cast[1]) if cast.size() > 1 else "")


## Open story i as an item (see the header).
static func open_item(tower: Object, i: int) -> Dictionary:
	var v: Dictionary = tower.story_arcs.story_view(i)
	var tmpl: Dictionary = SA.template_of(v["template"])
	var cast: Array[int] = v["cast"]
	var line := fill(tower, (tmpl["lines"] as Array)[v["step"]], cast)
	var due := ""
	var left: int = int(v["day"]) - TR.day_of(tower.clock)
	match int(v["phase"]):
		SA.PENDING: due = "about to ask for %s" % SA.ASK_WANTS.get(v["ask_kind"], "something")
		SA.OPEN: due = "asks for %s, %s" % [SA.ASK_WANTS.get(v["ask_kind"], "something"), _days(left)]
		SA.STALLED: due = "will ask again in %d day%s" % [maxi(left, 0), "" if left == 1 else "s"]
	return {"template": v["template"], "title": tmpl["title"], "cast": cast, "names": names_of(tower, cast), "line": line, "due": due,
		"phase": v["phase"], "step": v["step"], "steps": v["steps"]}


static func _days(left: int) -> String:
	if left < 0:
		return "overdue"
	return "due today" if left == 0 else "due in %d day%s" % [left, "" if left == 1 else "s"]


## The open stories, oldest first.
static func open_items(tower: Object) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for i in tower.story_arcs.open_count():
		items.append(open_item(tower, i))
	return items


## The newest `limit` finished stories, newest first, read from the message log: a story's epilogue step and a story that ended early.
static func finished(tower: Object, limit: int = FINISHED_SHOWN) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var i: int = tower.messages.count() - 1
	while i >= 0 and items.size() < limit:
		var e: Array[int] = tower.messages.entry(i)
		i -= 1
		if e[1] != Msg.STORY_STEP and e[1] != Msg.STORY_ENDED:
			continue
		var tmpl: Dictionary = SA.template_of(SA.template_of_pack(e[2]))
		var step := SA.step_of_pack(e[2])
		if e[1] == Msg.STORY_STEP and step < (tmpl["beats"] as Array).size():
			continue  # a start or a middle step, not an ending
		items.append(ending_item(tower, e))
	return items


## The finished-story item for a STORY_STEP epilogue or STORY_ENDED entry [tick, code, a, b].
static func ending_item(tower: Object, e: Array[int]) -> Dictionary:
	var tmpl: Dictionary = SA.template_of(SA.template_of_pack(e[2]))
	var cast := SA.cast_of_pack(e[3])
	var sad := e[1] == Msg.STORY_ENDED and SA.kind_of_pack(e[2]) == 1
	var line: String
	if e[1] == Msg.STORY_STEP:
		line = (tmpl["lines"] as Array)[SA.step_of_pack(e[2])]
	else:
		line = tmpl["sad"] if sad else (tmpl.get("gentle", SA.GONE_LINE) if SA.kind_of_pack(e[2]) == SA.END_GENTLE else SA.GONE_LINE)
	return {"tick": e[0], "template": tmpl["id"], "title": tmpl["title"], "cast": cast, "names": names_of(tower, cast), "line": fill(tower, line, cast), "sad": sad}


## The first of the cast still in the tower, or -1.
static func first_present(tower: Object, cast: Array[int]) -> int:
	for id in cast:
		if tower.people.index_of(id) != -1:
			return id
	return -1


## Lines for a person's info window: the open stories they are cast in.
static func person_lines(tower: Object, id: int) -> Array[String]:
	var out: Array[String] = []
	if tower.story_arcs.open_count() == 0:
		return out
	for i in tower.story_arcs.stories_of(id):
		var item := open_item(tower, i)
		out.append("Story: %s (step %d of %d)" % [item["title"], int(item["step"]) + 1, int(item["steps"]) + 1])
	return out


## Lines for a room's info window: the open stories whose cast live or work in it.
static func room_lines(tower: Object, room: int) -> Array[String]:
	var out: Array[String] = []
	if room == PeopleScript.NONE:
		return out
	for i in tower.story_arcs.open_count():
		var item := open_item(tower, i)
		for id: int in item["cast"]:
			var p: int = tower.people.index_of(id)
			if p != -1 and (tower.people.home_of(p) == room or tower.people.work_of(p) == room):
				out.append("Story: %s, with %s" % [item["title"], item["names"]])
				break
	return out


## Where a cast member's marker sits: the cast's ids in an open story, for the marker layer.
static func cast_ids(tower: Object) -> Array[int]:
	var ids: Array[int] = []
	for i in tower.story_arcs.open_count():
		ids.append_array(SA.cast_of(tower.story_arcs.arc_at(i)))
	return ids
