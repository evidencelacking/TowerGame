class_name Looks
extends RefCounted
## The look the player chose for a room (#516): an index into the kind's looks, or none (-1, automatic: the
## view picks one from the room id). The sim holds only the number; the art and the names live in the view.
## How many looks a kind has comes from RoomCatalogue.look_count, so a SET_LOOK is checked without any art.
## A look costs nothing and changes no rule. Saved: the chosen rooms only, so an untouched tower adds nothing.

const CatalogueScript := preload("res://scripts/sim/room_catalogue.gd")
const AUTOMATIC := -1
const MAX_LOOK := 99  ## Largest index a save may hold (a sanity bound, well above any real count).
const OK := 0
const BAD_LOOK := 85  ## Set look: no such room, the kind has one look only, or the index is out of range (last_refusal).

var chosen: Dictionary = {}  ## Room id to its chosen look (never AUTOMATIC: a room with no entry is automatic). Read by the view.


## The chosen look of a room, or AUTOMATIC.
func look_of(room: int) -> int:
	return chosen.get(room, AUTOMATIC)


## Sets a room's look (AUTOMATIC clears it). Returns OK or BAD_LOOK, changing nothing on a refusal.
func set_look(rooms: Object, room: int, look: int) -> int:
	var kind: String = rooms.kind_of(room)
	if kind == "":
		return BAD_LOOK
	if look == AUTOMATIC:
		chosen.erase(room)
		rooms.note_changed(room)
		return OK
	var count := CatalogueScript.look_count(kind)
	if count <= 1 or look < 0 or look >= count:  # a kind with one look takes no choice
		return BAD_LOOK
	chosen[room] = look
	rooms.note_changed(room)
	return OK


## Lets go of a room that is gone.
func remove_room(room: int) -> void:
	chosen.erase(room)


## Flat ints: the count, then (room id, look) pairs by room id.
func state_ints() -> Array[int]:
	var ids: Array = chosen.keys()
	ids.sort()
	var ints: Array[int] = [ids.size()]
	for id: int in ids:
		ints.append(id)
		ints.append(chosen[id])
	return ints


## The same for the state hash: empty until a look is chosen, so a tower that never chose one hashes as before.
func hash_ints() -> Array[int]:
	if chosen.is_empty():
		return [] as Array[int]
	return state_ints()


static func valid_ints(ints: Array) -> bool:
	if ints.is_empty() or typeof(ints[0]) != TYPE_INT or ints[0] < 0 or ints.size() != 1 + 2 * ints[0]:
		return false
	for value in ints:
		if typeof(value) != TYPE_INT:
			return false
	for k in range(2, ints.size(), 2):
		if ints[k] < 0 or ints[k] > MAX_LOOK:
			return false
	return true


## rooms, when given, drops looks for rooms that no longer stand (a stale or hand-edited save).
func load_ints(ints: Array, rooms: Object = null) -> void:
	chosen = {}
	for k in range(1, ints.size(), 2):
		if rooms == null or rooms.has_room(ints[k]):
			chosen[ints[k]] = ints[k + 1]
