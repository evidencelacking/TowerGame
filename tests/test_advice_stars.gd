extends RefCounted
## The advice at each star (#700): facts as the scripted bots' towers gave them (tools/advice_survey.gd on tools/balance_play.gd
## towers, and the bench towers for the top two) and the rows they must rank. One example per star, plus the misfires that survey
## found: "Needed for star 6" at 5 stars, "1 rooms", and "build more homes" beside "add offices".

const Advice := preload("res://scripts/sim/advice.gd")


static func _ids(f: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in Advice.rank(f):
		out.append(str(row["id"]))
	return out


static func run(check: Callable) -> void:
	# 1 star: eleven offices and no homes yet. Homes are the way to star 2.
	var one := {"stars": 1, "star": 2, "pop": 66, "offices": 11, "condos": 0, "pop_short": 234, "grow_condo": 234}
	check.call(_ids(one) == ["grow_condo"], "advice stars: one star with offices only is told to add condos")
	# 2 stars: security is the gate for star 3, then lunch, then homes.
	var two := {"stars": 2, "star": 3, "pop": 300, "offices": 50, "security_short": 1, "c_food": 50, "w_food": 1029, "grow_condo": 700}
	check.call(_ids(two) == ["security", "no_food", "grow_condo"], "advice stars: two stars wants security, lunch and homes in that order")
	# 3 stars: suites for star 4 lead, then the open demands.
	var three := {"stars": 3, "star": 4, "pop": 1014, "suites_short": 2, "demand_medical": 1, "demand_recycling": 1, "c_food": 169, "grow_condo": 3986}
	check.call(_ids(three).slice(0, 3) == ["suites", "medical", "no_food"], "advice stars: three stars leads with suites and the open demands")
	# 4 stars: the metro for star 5.
	var four := {"stars": 4, "star": 5, "pop": 2459, "metro_short": 1, "cut_off": 1, "demand_medical": 1, "c_food": 349}
	check.call(_ids(four)[0] == "metro", "advice stars: four stars leads with the metro")
	# 5 stars: the top rank is the goal, never "star 6".
	var five := {"stars": 5, "star": 6, "pop": 5584, "cut_off": 18, "cathedral_short": 1, "grow_condo": 9416, "demand_medical": 1}
	var rows := Advice.rank(five, 10)
	var texts := ""
	for row: Dictionary in rows:
		texts += str(row["text"]) + " " + str(row["reason"]) + " "
	check.call("star 6" not in texts and "the top rank" in texts, "advice stars: five stars talks of the top rank, not a sixth star")
	check.call(_ids(five).has("cathedral"), "advice stars: five stars without a cathedral is told to build one")
	# Singular counts read right.
	var one_cut := Advice.rank({"cut_off": 1, "stars": 3, "star": 4})
	check.call(one_cut.size() == 1 and "1 rooms" not in str(one_cut[0]["reason"]), "advice stars: one cut-off room does not read '1 rooms'")
