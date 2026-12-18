class_name PlacementGhost
extends Node2D
## The build-tool ghost: follows the mouse snapped to the grid and shows whether the build is
## valid, its total cost, a plain refusal reason, and a warning for rooms that cannot be removed.
## View only. Every verdict comes from the sim's read-only check_* functions; this file only
## words them. A left click enqueues the matching command. The toolbar (toolbar.gd) picks the
## tool too. Keys: L lobby, F floor, S stairs, O office, C condo, E local shaft, A local car, B bulldoze,
## R replace, Esc none. Shaft tools use a vertical drag and the lobby and floor tools a horizontal one
## (DragGesture): press, drag, release sends. A plain click on a lobby or floor tool is a 1-unit span.
## The keyboard (#613) moves build_cursor (build_cursor.gd, driven by build_keys.gd) and the ghost follows it
## while it is engaged, judging and sending exactly as it does for the mouse.

const VC := preload("res://scripts/view/view_consts.gd")
const RoomRecipes := preload("res://scripts/view/room_recipes.gd")
const RoomLook := preload("res://scripts/view/room_look.gd")
const DetailRooms := preload("res://scripts/view/detail_rooms.gd")
const Palette := preload("res://scripts/view/palette.gd")
const ViewSettings := preload("res://scripts/view/view_settings.gd")
const AutoFill := preload("res://scripts/view/auto_fill.gd")
const RoomsScript := preload("res://scripts/sim/rooms.gd")
const FloorsScript := preload("res://scripts/sim/floors.gd")
const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const TowerSim := preload("res://scripts/sim/tower.gd")
const GridScript := preload("res://scripts/sim/grid.gd")
const SynergyScript := preload("res://scripts/sim/synergy.gd")
const ElevatorTools := preload("res://scripts/view/elevator_tools.gd")
const DragScript := preload("res://scripts/view/drag_gesture.gd")

const BULLDOZE := "bulldoze"  ## Tools that are not catalogue ids: BULLDOZE and REPLACE.
const REPLACE := "replace"  ## Bulldoze the room under the cursor and build last_room there.
const STAIRS := "stairs"
const ESCALATOR := "escalator"
const HANDLE_TINT := Color(1.0, 0.9, 0.3)  ## A hovered shaft's resize handles.
const PERMANENT_TEXT := "Permanent: cannot be removed once built"
const CV := preload("res://scripts/view/colour_vision.gd")

## Refusal code -> our own short wording, one table per sim source (codes overlap across them).
const FLOOR_TEXT: Dictionary = {
	FloorsScript.BAD_FLOOR: "Not a floor",
	FloorsScript.BAD_SPAN: "Runs off the tower's edge",
	FloorsScript.NOTHING_BELOW: "Nothing below to rest on",
	FloorsScript.WIDER_THAN_BELOW: "Too wide for the floor below",
	FloorsScript.OVER_SHAFT: "Over a shaft",
	FloorsScript.ALREADY_BUILT: "Already built",
	FloorsScript.OCCUPIED_BY_LOBBY: "Overlaps the lobby",
	FloorsScript.LOBBY_BAD_FLOOR: "Lobbies go on floor 1, or 15, 30, 45, 60, 75, 90",
	FloorsScript.SKY_NEEDS_LOBBY: "Build the ground lobby first",
	FloorsScript.SKY_WIDER_THAN_LOBBY: "A sky lobby is no wider than the ground lobby",
	FloorsScript.SKY_OCCUPIED: "A room is in the way",
	FloorsScript.LOBBY_OVER_ROOM: "A shop is in the way",
	FloorsScript.LOBBY_BAD_HEIGHT: "Lobby must be 1 to 3 floors tall",
	FloorsScript.LOBBY_EXISTS: "The lobby is already built",
	FloorsScript.LOBBY_GAPPED: "Must touch the existing lobby",
	FloorsScript.TOO_MANY_BUILDINGS: "A lot holds two buildings at most",
	FloorsScript.GAP_TOO_NARROW: "Leave at least 24 clear units between the buildings",
	FloorsScript.BUILDING_TOO_NARROW: "Each building needs a lobby at least 100 units wide",
	FloorsScript.GAP_NOT_OPEN: "The ground between the buildings must be clear",
	FloorsScript.IN_GAP: "The ground between the buildings stays open",
	FloorsScript.BRIDGE_NEEDS_STARS: "Sky bridges unlock at 4 stars",
	FloorsScript.BRIDGE_NEEDS_TWO_TOWERS: "A sky bridge joins two buildings",
	FloorsScript.BRIDGE_BAD_FLOOR: "Sky bridges go on sky-lobby floors (15, 30, ...), never floor 1",
	FloorsScript.BRIDGE_NEEDS_SKY_LOBBIES: "Both buildings need a sky lobby on this floor",
	FloorsScript.BRIDGE_NEEDS_ENDS: "Both buildings need floor at the gap's edge here",
	FloorsScript.BRIDGE_LIMIT: "A lot holds three sky bridges at most",
	FloorsScript.BRIDGE_EXISTS: "There is a sky bridge here already",
	FloorsScript.BRIDGE_ABOVE: "A sky bridge stands over that ground",
	FloorsScript.SHORT_OF_FUNDS: "Not enough money",
}
const ROOM_TEXT: Dictionary = {
	RoomsScript.SHORT_OF_FUNDS: "Not enough money",
	RoomsScript.BAD_FLOOR: "Not a floor",
	RoomsScript.UNKNOWN_KIND: "Cannot be built yet",
	RoomsScript.BELOW_GROUND: "Above ground only",
	RoomsScript.NOT_UNDERGROUND: "Needs two basement floors (B2 or deeper)",
	RoomsScript.NOT_TOUCHING: "Must touch another recycling centre",
	RoomsScript.TALL_REPLACE: "Bulldoze first, then build it",
	RoomsScript.SAME_KIND: "Already that room",
	RoomsScript.NOT_BASEMENT: "Parking and the metro station go below ground",
	RoomsScript.ONE_STATION: "The tower already has its metro station",
	RoomsScript.ONE_PLANT: "The tower already has its co-generation plant",
	RoomsScript.PLANT_FLOOR: "The plant shares no basement floor with the metro or recycling",
	RoomsScript.TOO_LOW: "Penthouses stand above floor 20",
	RoomsScript.JOIN_NEEDS_TWO: "Pick a neighbouring condo to join with",
	RoomsScript.JOIN_NOT_CONDOS: "Only standard condos and family condos join",
	RoomsScript.JOIN_NOT_TOUCHING: "The condos must stand side by side on one floor",
	RoomsScript.JOIN_TOO_BIG: "A family condo is at most three condos wide",
	RoomsScript.NOT_JOINED: "Only a family condo splits",
	RoomsScript.JOIN_BURNED: "Repair the burned-out condo first",
	RoomsScript.NOT_TOP: "The observation deck goes on the top floor; the helicopter pad on the top floor or a setback roof, with no room above it",
	RoomsScript.ONE_HELIPAD: "The tower already has its helicopter pad",
	RoomsScript.BANNED_KIND: "Not allowed in this scenario",
	RoomsScript.FLOOR_CAP: "Above this scenario's height limit",
	RoomsScript.COUNT_LIMIT: "This scenario limits how many of these you may build",
	RoomsScript.GROUP_FULL: "Limit reached: medical and security 15, theatres and halls 16, parking and shops 512",
	RoomsScript.ONE_CASINO: "The tower already has its casino",
	RoomsScript.NOT_OPEN_SKY: "Needs open sky: the top roof or a setback with nothing built above",
	RoomsScript.ONE_DECK: "The tower already has its observation deck",
	RoomsScript.NOT_TOP_FLOOR: "The cathedral goes on the top floor",
	RoomsScript.ONE_CATHEDRAL: "The tower already has its cathedral",
	RoomsScript.NOT_CHAINED: "Must touch the ramp or a working space",
	RoomsScript.RAMP_COLUMN: "Ramps share one column",
	RoomsScript.RAMP_NOT_UNDER_LOBBY: "The first ramp goes on B1 under the lobby",
	RoomsScript.RAMP_NOT_BELOW_RAMP: "A ramp goes directly below a ramp",
	RoomsScript.LOBBY_FLOOR: "Floor 1 takes only food and shops beside the lobby",
	RoomsScript.NOT_LOBBY_FLOOR: "The parcel room goes on a lobby floor: the ground floor or a sky lobby",
	RoomsScript.NOT_ON_LOBBY: "Ground-floor shops must open onto the lobby",
	RoomsScript.OFF_TOWER: "Runs off the tower's edge",
	RoomsScript.OVERLAPS_ROOM: "Overlaps another room",
	RoomsScript.OVERLAPS_LOBBY: "Overlaps the lobby",
	RoomsScript.IN_GAP: "The ground between the buildings stays open",
	RoomsScript.OVER_SHAFT: "Over a shaft",
	RoomsScript.NOTHING_BELOW: "Nothing below to rest on",
	RoomsScript.OVERHANG: "Too wide for the floor below",
	RoomsScript.NO_FLOOR_FOR_STAIRS: "Needs a floor on both levels",
	RoomsScript.NO_FLOOR_FOR_ESCALATOR: "Needs a floor on both levels",
	RoomsScript.ESCALATOR_FLOOR: "Escalators need commercial, lobby or empty floors",
	RoomsScript.OVERLAPS_LINK: "Overlaps stairs, an escalator or a shaft",
	RoomsScript.STAIRS_LIMIT: "Too many stairs and escalators",
	RoomsScript.MAX_SHAFT_FLOORS: "A shaft spans at most 30 floors",
	RoomsScript.MAX_SHAFTS: "The tower has the most shafts (24)",
	RoomsScript.NO_FLOOR_FOR_SHAFT: "Needs a built floor on every level",
	RoomsScript.BAD_SHAFT_SPAN: "The top must be above the bottom",
}
const BULLDOZE_TEXT: Dictionary = {
	RoomsScript.BAD_FLOOR: "Not a floor",
	RoomsScript.NOTHING_THERE: "Nothing to remove here",
	RoomsScript.PERMANENT: "Permanent: cannot be removed",
	RoomsScript.NOT_A_ROOM: "Not a room",
	RoomsScript.STRANDS_SHOPS: "Ground-floor shops beside it would lose their way to the lobby",
}

var tower: TowerSim = null
var lobby_height: int = 1  ## Floors a new ground lobby gets: 1 to 3, cycled with PageUp/PageDown.
const RIGHT_CLICK_SLOP_PX := 4.0  ## A right press and release this close is a click; further is a camera pan.
var _right_down: Vector2 = Vector2(-1e9, -1e9)
var tool: String = ""  ## "" (off), BULLDOZE, or a catalogue id.
var stars: int:  ## Current star rating, read from the sim.
	get:
		return tower.unlocked_stars() if tower != null else TowerSim.START_STARS
var shop_look: int = -1  ## The look the next placed shop takes (#516): the one last picked in a room window or on the toolbar strip, -1 for automatic.
var build_looks: Dictionary = {}  ## Kind to the look the next room of that kind takes (#525), for the kinds other than shops; absent is automatic.
const PREVIEW_ID := -1000  ## The room id the ghost's preview is drawn under; no real room has a negative id.
var last_room: String = "office"  ## The room the replace tool builds: the last room tool chosen.
const SNAP_GAP := 2  ## A room placed this many units or fewer from a neighbour snaps flush against it (#381).
var free_place: bool = false  ## True while Alt is held: place without snapping.
var _last_key: Array = []  ## What result was computed for; check_* only reruns when it changes.
var result: Dictionary = {}  ## Last evaluate() verdict, for the label and the tests.
var _drag: DragScript = DragScript.new(DragScript.Axis.VERTICAL)  ## Drag tools: press, drag, release.
var _panel: PanelContainer
var _cursor: Input.CursorShape = Input.CURSOR_ARROW
var _label: Label
var build_cursor: BuildCursor = BuildCursor.new()  ## The keyboard cell (#613); the input layer drives it, the ghost follows it while it is engaged.


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)
	layer.add_child(_panel)
	_panel.visible = false


func set_tower(value: TowerSim) -> void:
	tower = value


func set_tool(value: String) -> void:
	tool = value
	_drag = DragScript.new(DragScript.Axis.HORIZONTAL if is_span_tool(value) else DragScript.Axis.VERTICAL)
	if RoomsScript.is_placeable(value):
		last_room = value
	build_cursor.extent = 0
	_last_key = []


## True for every tool the sim can build today (the rest show in the toolbar but cannot be picked).
static func is_buildable(tool_id: String) -> bool:
	return tool_id in [BULLDOZE, REPLACE, STAIRS, ESCALATOR, "lobby", "floor", "sky_bridge"] or RoomsScript.is_placeable(tool_id) \
		or ElevatorTools.handles(tool_id)


## True for the tools dragged sideways to any width: the lobby and the floor.
static func is_span_tool(tool_id: String) -> bool:
	return tool_id == "lobby" or tool_id == "floor"


## Wording for a sim refusal code. source is "floors", "rooms" or "bulldoze".
static func reason_text(source: String, code: int) -> String:
	var table: Dictionary = FLOOR_TEXT
	match source:
		"rooms": table = ROOM_TEXT
		"bulldoze": table = BULLDOZE_TEXT
		"replace": table = BULLDOZE_TEXT.merged(ROOM_TEXT)
		"elevator": table = ROOM_TEXT.merged(ElevatorTools.TEXT)
	return table.get(code, "Cannot build here")


## True when the catalogue marks the row as not removable.
static func is_permanent(kind: String) -> bool:
	return CatalogueScript.has(kind) and not CatalogueScript.is_removable(kind)


## Footprint width in cells of a tool's ghost.
static func width_of(tool_id: String) -> int:
	if CatalogueScript.has(tool_id):
		return CatalogueScript.field(tool_id, "width")
	return 1


## Judges a tool at (floor_number, x_left) by asking the sim's check_* functions. Returns
## {valid, cost, text, permanent, floor, x, width, height}. Reads only; never changes the tower.
## For shaft tools, gesture is {"start_floor", "start_column"} of a drag in progress (else the
## verdict is for a click at the cell). For the lobby and floor tools x_left is the column the
## pointer is on and gesture {"start_column"} the column the drag began on: the span runs between
## them, both ends included (no gesture: a 1-unit span).
static func evaluate(t: TowerSim, tool_id: String, floor_number: int, x_left: int, star_rating: int, kind: String = "", gesture: Dictionary = {}) -> Dictionary:
	if ElevatorTools.handles(tool_id):
		return _evaluate_elevator(t, tool_id, floor_number, x_left, star_rating, gesture)
	var out := {"valid": false, "cost": 0, "text": "", "permanent": false,
		"floor": floor_number, "x": x_left, "width": width_of(tool_id), "height": 1}
	if tool_id == BULLDOZE:
		return _evaluate_bulldoze(t, floor_number, x_left, out)
	if tool_id == REPLACE:
		return _evaluate_replace(t, kind if kind != "" else "office", floor_number, x_left, star_rating, out)
	if is_span_tool(tool_id):
		var first: int = gesture.get("start_column", x_left)
		out["x"] = mini(first, x_left)
		out["width"] = absi(x_left - first) + 1
		out["note"] = "%d unit%s" % [out["width"], "" if out["width"] == 1 else "s"]
	out["permanent"] = is_permanent(tool_id)
	if not CatalogueScript.has(tool_id):
		out["text"] = reason_text("rooms", RoomsScript.UNKNOWN_KIND)
		return out
	var code: int = 0
	var source := "rooms"
	match tool_id:
		"lobby":
			source = "floors"
			var lobby := t.floors.check_lobby(floor_number, out["x"], out["x"] + out["width"] - 1, int(gesture.get("lobby_height", 1)), t.grid)
			code = lobby["reason"]
			out["cost"] = lobby["cost"]
			if lobby["x_end"] >= lobby["x_start"]:  ## Show the span as clamped to the grid.
				out["x"] = maxi(lobby["x_start"], 0)
				out["width"] = mini(lobby["x_end"], VC.columns() - 1) - out["x"] + 1
			if floor_number == 1 and t.floors.has_lobby():  ## Extending: the lobby's height, and say so.
				out["height"] = lobby["height"]
				out["note"] = "Widen lobby, %d unit%s" % [out["width"], "" if out["width"] == 1 else "s"]
			else:
				out["height"] = int(gesture.get("lobby_height", 1))
				if out["height"] > 1:
					out["note"] = "Lobby, %d floors" % out["height"]
		"sky_bridge":  # a click anywhere on a floor: the bridge fills the whole gap there (#624)
			source = "floors"
			var bridge := t.floors.check_bridge(floor_number, star_rating)
			code = bridge["reason"]
			out["cost"] = bridge["cost"]
			if bridge["x_end"] >= bridge["x_start"]:
				out["x"] = bridge["x_start"]
				out["width"] = bridge["x_end"] - bridge["x_start"] + 1
			out["note"] = "Ride to the sky lobby, walk across, ride on: a trip may change cars once"
		"floor":
			source = "floors"
			var span := t.floors.check_span(floor_number, out["x"], out["x"] + out["width"] - 1)
			code = span["reason"]
			out["cost"] = span["cost"]
		STAIRS, ESCALATOR:
			var stairs := t.rooms.check_place_escalator(t.grid, t.floors, floor_number, x_left) if tool_id == ESCALATOR else t.rooms.check_place_stairs(t.grid, t.floors, floor_number, x_left)
			code = stairs["reason"]
			out["cost"] = stairs["cost"]
			out["height"] = 2
		_:
			var placed := t.rooms.check_place(t.grid, t.floors, tool_id, floor_number, x_left, star_rating)
			code = placed["reason"]
			out["cost"] = placed["cost"]
	if code == RoomsScript.NEEDS_STARS or CatalogueScript.star(tool_id) > star_rating:  ## Rooms refuse in the sim; links and floors are still gated here.
		out["text"] = "Needs %d stars" % CatalogueScript.star(tool_id)
	elif code == RoomsScript.COUNT_LIMIT:
		out["text"] = t.scenario.limit_text(tool_id)
	elif code != 0:
		out["text"] = reason_text(source, code)
	elif out["cost"] > t.ledger.balance:
		out["text"] = reason_text("rooms", RoomsScript.SHORT_OF_FUNDS)
	else:
		out["valid"] = true
		if not is_span_tool(tool_id) and tool_id != "sky_bridge":  ## Auto-fill (#273): floor between the item and the floor beside it.
			var levels: Array[int] = [floor_number]
			if tool_id == STAIRS or tool_id == ESCALATOR or RoomsScript.TALL_KINDS.has(tool_id):
				levels.append(t.lot.above(floor_number))
			AutoFill.apply(t, out, levels, x_left, out["width"])
			if not out["valid"]:
				out["text"] = reason_text("rooms", RoomsScript.SHORT_OF_FUNDS)
			elif RoomsScript.is_placeable(tool_id):  ## Synergies (#293): what the neighbours gain or lose.
				var effects: Array[String] = []
				for entry: Dictionary in SynergyScript.preview_at(t.grid, t.rooms, tool_id, floor_number, x_left):
					effects.append(SynergyScript.text_of(entry))
				out["effects"] = effects
	return out


## Sticky placement (#381): the left column for a room at x_left, snapped flush to the nearer
## neighbour on the same floor when 1 or 2 empty units separate them and the snapped spot is valid.
## Falls back to x_left. Only plain catalogue rooms snap; the lobby, stairs, shafts and floor tools do not.
static func snap_x(t: TowerSim, tool_id: String, floor_number: int, x_left: int, star_rating: int) -> int:
	if not CatalogueScript.has(tool_id) or tool_id in [STAIRS, ESCALATOR] or is_span_tool(tool_id) or ElevatorTools.handles(tool_id):
		return x_left
	var width: int = width_of(tool_id)
	var right_edge: int = x_left + width - 1
	for gap: int in range(1, SNAP_GAP + 1):  ## Nearest first; the left neighbour wins a tie.
		var candidates: Array[int] = []
		if _is_flush_gap(t, floor_number, x_left - gap, x_left - 1, x_left - gap - 1):
			candidates.append(x_left - gap)
		if _is_flush_gap(t, floor_number, right_edge + 1, right_edge + gap, right_edge + gap + 1):
			candidates.append(x_left + gap)
		for candidate: int in candidates:
			if evaluate(t, tool_id, floor_number, candidate, star_rating)["valid"]:
				return candidate
	return x_left


## True if columns first..last are empty and the column next to them (wall) holds a room.
static func _is_flush_gap(t: TowerSim, floor_number: int, first: int, last: int, wall: int) -> bool:
	if first < 0 or last >= VC.columns() or wall < 0 or wall >= VC.columns():
		return false
	for column: int in range(first, last + 1):
		if t.grid.cell_at(floor_number, column) != GridScript.EMPTY:
			return false
	return t.grid.cell_at(floor_number, wall) != GridScript.EMPTY


static func _evaluate_elevator(t: TowerSim, tool_id: String, floor_number: int, x_left: int, star_rating: int, gesture: Dictionary) -> Dictionary:
	var column: int = x_left + width_of(tool_id) / 2
	var out: Dictionary
	if ElevatorTools.is_shaft_tool(tool_id):
		out = ElevatorTools.evaluate_shaft(t, tool_id, floor_number, gesture.get("start_floor", floor_number), gesture.get("start_column", column), star_rating)
		if out.get("mode", "") == "place" and out["valid"]:  ## Auto-fill (#273) beside every stop.
			var levels: Array[int] = []
			var level: int = out["floor"]
			while true:
				levels.append(level)
				if level == out["top"]:
					break
				level = t.lot.above(level)
			AutoFill.apply(t, out, levels, out["x"], out["width"])
	else:
		out = ElevatorTools.evaluate_car(t, tool_id, floor_number, column, star_rating)
	if out["code"] != 0 and out["text"] == "":  ## A star lock was worded already.
		out["text"] = reason_text("elevator", out["code"])
	return out


## Replace: the room under column x goes and kind is built from that room's left edge.
static func _evaluate_replace(t: TowerSim, kind: String, floor_number: int, x: int, star_rating: int, out: Dictionary) -> Dictionary:
	out["permanent"] = is_permanent(kind)
	out["width"] = width_of(kind)
	var hit := t.rooms.check_bulldoze(t.grid, t.floors, floor_number, x)
	if hit["reason"] != 0:
		out["text"] = reason_text("replace", hit["reason"])
		return out
	out["x"] = t.rooms.run_of(t.grid, hit["room_id"])[1]
	var checked := t.rooms.check_replace(t.grid, t.floors, t.ledger.balance, kind, floor_number, out["x"], star_rating)
	out["cost"] = checked["net"]
	if checked["reason"] == RoomsScript.NEEDS_STARS:
		out["text"] = "Needs %d stars" % CatalogueScript.star(kind)
	elif checked["reason"] == RoomsScript.COUNT_LIMIT:
		out["text"] = t.scenario.limit_text(kind)
	elif checked["reason"] != 0:
		out["text"] = reason_text("replace", checked["reason"])
	else:
		out["valid"] = true
		out["text"] = "Replace with %s: net $%d" % [kind, checked["net"]]
	return out


## The commands a click sends: the auto-fill floor spans first (#273), then the item's own command.
static func commands_for(tool_id: String, verdict: Dictionary, tick: int, kind: String = "", look: int = -1) -> Array[TowerSim.Command]:
	var out: Array[TowerSim.Command] = []
	var main := command_for(tool_id, verdict, tick, kind, look)
	if main == null:
		return out
	for span: Array in verdict.get("fill", []):
		out.append(TowerSim.Command.make(tick + 1, TowerSim.Command.BUILD_FLOOR, [span[0], span[1], span[2]] as Array[int]))
	out.append(main)
	return out


## The command a click sends for a valid verdict, due the tick after `tick`; null if invalid.
## A shop (retail) placed with a look (>= 0) carries it as the fourth PLACE_ROOM arg (#516).
static func command_for(tool_id: String, verdict: Dictionary, tick: int, kind: String = "", look: int = -1) -> TowerSim.Command:
	if not verdict["valid"]:
		return null
	var floor_number: int = verdict["floor"]
	var x: int = verdict["x"]
	var due := tick + 1
	var Cmd := TowerSim.Command
	match tool_id:
		BULLDOZE: return Cmd.make(due, Cmd.BULLDOZE, [floor_number, x] as Array[int])
		REPLACE: return Cmd.make(due, Cmd.REPLACE_ROOM, [CatalogueScript.IDS.find(kind), floor_number, x] as Array[int])
		STAIRS: return Cmd.make(due, Cmd.PLACE_STAIRS, [floor_number, x] as Array[int])
		ESCALATOR: return Cmd.make(due, Cmd.PLACE_ESCALATOR, [floor_number, x] as Array[int])
		"local_shaft", "service_shaft", "express_shaft", "local_car", "service_car", "express_car":
			return Cmd.make(due, verdict["command"], verdict["args"])
		"lobby": return Cmd.make(due, Cmd.BUILD_LOBBY, [floor_number, x, x + verdict["width"] - 1, verdict["height"]] as Array[int])
		"sky_bridge": return Cmd.make(due, Cmd.BUILD_BRIDGE, [floor_number] as Array[int])
		"floor": return Cmd.make(due, Cmd.BUILD_FLOOR, [floor_number, x, x + verdict["width"] - 1] as Array[int])
	if CatalogueScript.has(tool_id):
		var place_args: Array[int] = [CatalogueScript.IDS.find(tool_id), floor_number, x]
		if look >= 0 and RoomLooks.count(tool_id) > 1 and look < RoomLooks.count(tool_id):
			place_args.append(look)
		return Cmd.make(due, Cmd.PLACE_ROOM, place_args)
	return null


static func _evaluate_bulldoze(t: TowerSim, floor_number: int, x: int, out: Dictionary) -> Dictionary:
	if t.floors.has_bridge_at(floor_number, x):  # a sky bridge goes first, free (#624)
		var gap := t.floors.gap_range()
		out["x"] = gap[0]
		out["width"] = gap[1] - gap[0] + 1
		out["valid"] = true
		out["text"] = "Remove sky bridge (free, no refund)"
		return out
	var checked := t.rooms.check_bulldoze(t.grid, t.floors, floor_number, x)
	out["width"] = 1
	if checked["reason"] != 0:
		out["text"] = reason_text("bulldoze", checked["reason"])
		out["permanent"] = checked["reason"] == RoomsScript.PERMANENT
		return out
	var run := t.rooms.run_of(t.grid, checked["room_id"])
	out["x"] = run[1]
	out["width"] = run[2]
	out["valid"] = true
	var text := "Remove %s (free)" % t.rooms.kind_of(checked["room_id"])
	if checked["refund"] > 0:
		text += ", pays back $%d" % checked["refund"]
	if checked["occupants"] > 0:
		text += ", %d people leave" % checked["occupants"]
	out["text"] = text
	return out


## Text lines for the label: kind and cost, the refusal if any, the permanent warning.
static func lines_for(tool_id: String, verdict: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if tool_id == BULLDOZE or tool_id == REPLACE:
		lines.append(verdict["text"])
		return lines
	var tool_name := CatalogueScript.display_name(tool_id)
	if verdict["cost"] > 0:
		lines.append("%s: $%d" % [tool_name, verdict["cost"]])
	else:
		lines.append(tool_name)
	if verdict.get("note", "") != "":
		lines.append(verdict["note"])
	if not verdict["valid"]:
		lines.append(verdict["text"])
	if verdict.get("hint", "") != "":
		lines.append(verdict["hint"])
	for effect: String in verdict.get("effects", []):
		lines.append(effect)
	if verdict["permanent"]:
		lines.append(PERMANENT_TEXT)
	return lines


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var tool_keys: Dictionary = {
		"tool_lobby": "lobby", "tool_floor": "floor", "tool_stairs": STAIRS, "tool_escalator": ESCALATOR,
		"tool_office": "office", "tool_condo": "condo", "tool_shaft": "local_shaft", "tool_car": "local_car",
		"tool_bulldoze": BULLDOZE, "tool_replace": REPLACE,
	}
	for action: String in tool_keys:  # rebindable in Settings (#248); the first match wins, as the old match did
		if KeyBindings.is_key(key, action):
			set_tool(tool_keys[action] as String)
			return
	match key.keycode:
		KEY_ESCAPE: set_tool("")
		KEY_PAGEUP, KEY_PAGEDOWN:
			if tool == "lobby" and tower != null and not tower.floors.has_lobby():
				lobby_height = (lobby_height % 3 + 1) if key.keycode == KEY_PAGEUP else ((lobby_height + 1) % 3 + 1)


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_RIGHT:
		if click.pressed:
			right_press(click.position)
		else:
			right_release(click.position)
		return
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var cell := _mouse_cell()
	if click.pressed:
		press(cell.x, cell.y)
	else:
		release(cell.x, cell.y)


## Right button down (#375): remembers where, so a release without a drag can cancel the tool.
func right_press(screen: Vector2) -> void:
	_right_down = screen


## Right button up: a click (no drag, so the camera did not pan) cancels the tool or placement and
## returns to the pointer. Returns true if it cancelled.
func right_release(screen: Vector2) -> bool:
	var was_click := _right_down.distance_to(screen) <= RIGHT_CLICK_SLOP_PX
	_right_down = Vector2(-1e9, -1e9)
	if not was_click or tool == "":
		return false
	set_tool("")
	return true


## The cell under the mouse as Vector2i(floor number, column).
func _mouse_cell() -> Vector2i:
	var world := get_global_mouse_position()
	var row := floori(world.y / VC.CELL_H)
	return Vector2i(VC.index_to_floor(VC.floor_count() - 1 - row), floori(world.x / VC.CELL_W))


## Left button down on a cell. Shaft, lobby and floor tools start a drag; every other tool
## builds at once. Returns true if a command was queued (or, for a drag tool, a drag began).
func press(floor_number: int, column: int) -> bool:
	if tower == null or tool == "":
		return false
	if ElevatorTools.is_shaft_tool(tool) or is_span_tool(tool):
		_drag.begin(floor_number, column)
		hover(floor_number, column)
		return true
	hover(floor_number, column)
	return commit()


## Left button up. Ends a drag and sends its command if the verdict is valid.
func release(floor_number: int, column: int) -> bool:
	if not _drag.active or tower == null:
		return false
	hover(floor_number, column)
	_drag.cancel()
	return commit()


## True for the tools whose gesture is a vertical drag (the shafts); the lobby and floor tools drag sideways.
func cursor_is_vertical() -> bool:
	return ElevatorTools.is_shaft_tool(tool)


## True when the tool's gesture can be stretched from the keyboard cursor.
func cursor_can_stretch() -> bool:
	return ElevatorTools.is_shaft_tool(tool) or is_span_tool(tool)


## Judges the tool at the keyboard cursor, as the mouse would: a drag tool judges the whole stretch.
func apply_cursor() -> Dictionary:
	if tower == null or tool == "":
		return {}
	var start := Vector2i(build_cursor.floor_number, build_cursor.column)
	if not cursor_can_stretch():
		_drag.cancel()
		return hover(start.x, start.y)
	var end := build_cursor.end_cell(cursor_is_vertical())
	_drag.begin(start.x, start.y)
	return hover(end.x, end.y)


## Places at the keyboard cursor: the same command a click (or a drag and release) sends. True if queued.
func place_at_cursor() -> bool:
	apply_cursor()
	_drag.cancel()
	var queued := commit()
	build_cursor.extent = 0
	return queued


## The mouse took over again: drop the keyboard gesture.
func release_cursor() -> void:
	build_cursor.engaged = false
	build_cursor.extent = 0
	_drag.cancel()
	_last_key = []


## Judges the tool at a cell (the mouse position each frame; tests call it directly). Reruns
## the sim checks only when something changed. Returns the verdict.
func hover(floor_number: int, column: int) -> Dictionary:
	if tower == null or tool == "":
		return {}
	_drag.update(floor_number, column)
	if is_span_tool(tool) and _drag.active:
		floor_number = _drag.start_floor  ## A sideways drag stays on the floor it began on.
	var x_left := column if tool in [BULLDOZE, REPLACE] or is_span_tool(tool) else column - width_of(tool) / 2
	if tool == "metro":  # the station spans the whole floor (#361): wherever the mouse is, it covers columns 0 to the last
		x_left = 0
	var key: Array = [tool, last_room, floor_number, x_left, stars, tower.ledger.balance, _drag.key(), lobby_height, free_place]
	if key != _last_key:  ## check_replace copies the grid, so only judge when something changed.
		_last_key = key
		var gesture := {}
		if _drag.active:
			gesture = {"start_floor": _drag.start_floor, "start_column": _drag.start_column}
			if is_span_tool(tool):
				gesture = {"start_column": _drag.start_column}
		gesture["lobby_height"] = lobby_height
		if not free_place:
			x_left = snap_x(tower, tool, floor_number, x_left, stars)
		result = evaluate(tower, tool, floor_number, x_left, stars, last_room, gesture)
		if _label != null:
			_label.text = "\n".join(lines_for(tool, result))
		queue_redraw()
	return result


## The look the next room of a kind takes (#525): -1 for automatic, or for a kind with no choice.
func look_for(kind: String) -> int:
	if RoomLooks.count(kind) <= 1:
		return -1
	if kind == "retail":
		return shop_look
	return build_looks.get(kind, -1)


## Sets the look the next room of a kind takes (-1 automatic); the toolbar's look strip calls it.
func set_look_for(kind: String, look: int) -> void:
	if kind == "retail":
		shop_look = look
	elif look < 0:
		build_looks.erase(kind)
	else:
		build_looks[kind] = look
	queue_redraw()


## Sends the current verdict to the sim as a command. Returns true if one was queued.
func commit() -> bool:
	if tower == null or tool == "" or result.is_empty():
		return false
	var commands := commands_for(tool, result, tower.tick, last_room, look_for(tool))
	_last_key = []  ## The build changes the verdict: recompute on the next frame.
	if commands.is_empty():
		return false
	var queued := true
	for command: TowerSim.Command in commands:
		queued = tower.enqueue(command) and queued
	return queued


## The cursor over a shaft end a drag can resize (#365): its top or bottom floor, or its machine room.
static func cursor_for(verdict: Dictionary, floor_number: int) -> Input.CursorShape:
	if verdict.has("shaft") and (verdict.get("mode", "") == "resize" or floor_number in [verdict["shaft"]["top"], verdict["shaft"]["bottom"]]):
		return Input.CURSOR_VSIZE
	return Input.CURSOR_ARROW


func _set_cursor(shape: Input.CursorShape) -> void:
	if shape != _cursor:
		_cursor = shape
		Input.set_default_cursor_shape(shape)


func _process(_delta: float) -> void:
	if tower == null or tool == "" or _panel == null:
		_set_cursor(Input.CURSOR_ARROW)
		if _panel != null:
			_panel.visible = false
		if not result.is_empty():
			result = {}
			queue_redraw()
		return
	free_place = Input.is_key_pressed(KEY_ALT)
	if build_cursor.engaged:
		apply_cursor()
		_set_cursor(Input.CURSOR_ARROW)
		_panel.visible = true
		var corner: Vector2 = get_viewport().get_canvas_transform() * Vector2((build_cursor.column + 1) * VC.CELL_W, (VC.floor_to_row(build_cursor.floor_number) + 1) * VC.CELL_H)
		var room: Vector2 = get_viewport().get_visible_rect().size - _panel.size
		_panel.position = (corner + Vector2(18, 18)).clamp(Vector2.ZERO, room.max(Vector2.ZERO))
		return
	var cell := _mouse_cell()
	hover(cell.x, cell.y)
	_set_cursor(cursor_for(result, cell.x))
	_panel.visible = true
	_panel.position = get_viewport().get_mouse_position() + Vector2(18, 18)


## The tint of a valid or refused placement in the chosen colour vision mode (#612).
static func _tint(valid: bool) -> Color:
	return CV.colour("valid") if valid else CV.colour("invalid")


func _draw() -> void:
	if result.is_empty() or not VC.lot.is_floor(result["floor"]):
		return
	if result.has("shaft") and not _drag.active:
		_draw_handles(result["shaft"])
	var top: int = result["floor"]
	var rows: int = result["height"]
	if result.has("machines"):  ## A shaft's machine rooms: a cap above the top and below the bottom stop.
		for machine: int in result["machines"]:
			var cap := Rect2i(result["x"] * VC.CELL_W, VC.floor_to_row(machine) * VC.CELL_H, result["width"] * VC.CELL_W, VC.CELL_H)
			draw_rect(cap, Color(_tint(result["valid"]), 0.35))
			draw_rect(cap, Color(0.9, 0.9, 0.95), false, 1.0)
	if result.has("top"):  ## A shaft: from its top floor down to its bottom.
		top = result["top"]
		rows = VC.floor_to_row(result["floor"]) - VC.floor_to_row(top) + 1
	elif result["height"] > 1:
		for _i in range(result["height"] - 1):  ## Stairs span two floors, a lobby up to three: draw from the top one.
			top = tower.lot.above(top)
	var rect := Rect2i(result["x"] * VC.CELL_W, VC.floor_to_row(top) * VC.CELL_H,
		result["width"] * VC.CELL_W, rows * VC.CELL_H)
	var tint := _tint(result["valid"])
	for span: Array in result.get("fill", []):  ## Auto-fill cells (#273): a lighter tint.
		var fill := Rect2i(span[1] * VC.CELL_W, VC.floor_to_row(span[0]) * VC.CELL_H, (span[2] - span[1] + 1) * VC.CELL_W, VC.CELL_H)
		draw_rect(fill, Color(tint, 0.25))
		draw_rect(fill, Color(tint, 0.8), false, 1.0)
	var shown_look := look_for(tool) if CatalogueScript.has(tool) else -1
	if shown_look >= 0 and result["valid"] and rect.size.y == VC.CELL_H:
		_draw_look_preview(tool, rect, shown_look)  # the picked look under a light tint (#525)
		draw_rect(rect, Color(tint, 0.2))
	else:
		draw_rect(rect, tint)
	draw_rect(rect, Color(tint, 1.0), false, 1.0)
	if not result["valid"]:  # a cross as well as the colour: a refusal never rests on colour alone (#612)
		var ink := Color(tint, 1.0)
		draw_line(Vector2(rect.position), Vector2(rect.end), ink, 1.0)
		draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y), ink, 1.0)


## The room's art in the picked look inside rect: the same recipes the renderer uses, in the style on screen.
## RoomRecipes.chosen is borrowed for the draw and handed back, so no real room is touched.
func _draw_look_preview(kind: String, rect: Rect2i, look: int) -> void:
	var saved: Dictionary = RoomRecipes.chosen
	RoomRecipes.chosen = {PREVIEW_ID: look}
	var hue := Palette.hue(RoomRecipes.hue_key(kind))
	if ViewSettings.detailed_graphics and DetailRooms.handles(kind):
		DetailRooms.draw(self, kind, rect, hue, true, false, PREVIEW_ID)
	else:
		RoomLook.draw_recipe(self, kind, rect, hue, true, false, PREVIEW_ID)
	RoomRecipes.chosen = saved


## A hovered shaft's two ends as resize handles: its top and bottom floor, with the machine rooms.
func _draw_handles(shaft: Dictionary) -> void:
	var x: int = shaft["x"] * VC.CELL_W
	var w: int = shaft["width"] * VC.CELL_W
	for floor_number: int in [shaft["top"], shaft["bottom"]]:
		var rect := Rect2i(x, VC.floor_to_row(floor_number) * VC.CELL_H, w, VC.CELL_H)
		draw_rect(rect, Color(HANDLE_TINT, 0.3))
		draw_rect(rect, HANDLE_TINT, false, 1.0)
