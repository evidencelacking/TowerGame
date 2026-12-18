extends SceneTree
## Payback of the basement co-generation plant (#675): builds each strategy's tower with money no object, then plays one
## year twice from the same save, once as it stands and once with the plant added on B2 (its floor filled for free, so
## the plant's own $1,500,000 is the whole price). Prints per strategy:
##   `ROW|strategy|build days|people|stars|running costs a quarter|saving a quarter|net gain a quarter|payback quarters`
##   --script res://tools/cogen_balance.gd -- [strategy ...] [days=60,120]
## Run under `timeout`; each build takes minutes. Measures only; nothing here is enforced. Also see docs/balance.md.

const Play := preload("res://tools/balance_play.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const COST := 1500000


func _year(save: Dictionary, with_plant: bool) -> Dictionary:
	var t: TowerSim = TowerSim.new(0)
	if not t.load_state(save):
		return {}
	var spent := 0
	if with_plant:
		var reason := -1
		for f in range(-2, -10, -1):  # the first basement floor the plant is allowed on (the metro or recycling may hold some)
			for g in range(-1, f - 1, -1):
				t.floors.fill_span(g, 0, 399)
			var before: int = t.ledger.balance
			reason = t.rooms.place_room(t.grid, t.floors, t.ledger, 0, CatalogueScript.IDS.find("cogen_plant"), f, 100)
			if reason == 0:
				spent = before - t.ledger.balance
				break
		if reason != 0:
			print("FAILED|plant refused %d" % reason)
			return {}
	var start: int = t.ledger.balance
	var first: int = t.ledger.lines.size()
	for _i in 20 * 2550:
		t.step()
	var by_kind: Dictionary = {}
	for n in range(first, t.ledger.lines.size()):
		var line: Array = t.ledger.lines[n]
		by_kind[line[2]] = int(by_kind.get(line[2], 0)) + int(line[1])
	return {"net": t.ledger.balance - start, "kinds": by_kind, "people": t.permanent_population(), "stars": t.stars, "spent": spent}


func _init() -> void:
	var days: Array[int] = [60, 120]
	var names: Array[String] = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("days="):
			days.clear()
			for d: String in a.substr(5).split(","):
				days.append(int(d))
		elif Play.STRATEGIES.has(a):
			names.append(a)
	if names.is_empty():
		names = ["offices", "mixed", "hotels"]
	for strategy in names:
		for d in days:
			var built: Dictionary = Play.build_save(strategy, d)
			var plain := _year(built["save"], false)
			var plant := _year(built["save"], true)
			if plain.is_empty() or plant.is_empty():
				print("FAILED|%s %d" % [strategy, d])
				continue
			var running: int = -int(plain["kinds"].get(6, 0)) / 4
			var saving: int = int(plant["kinds"].get(13, 0)) / 4 - int(plain["kinds"].get(13, 0)) / 4
			var gain: int = (int(plant["net"]) - int(plain["net"])) / 4
			var payback := "never" if gain <= 0 else str((int(plant["spent"]) + gain - 1) / gain)
			print("ROW|%s|%d|%d|%d|%d|%d|%d|%s" % [strategy, d, plain["people"], plain["stars"], running, saving, gain, payback])
	print("DONE")
	quit(0)
