class_name UserFiles
extends RefCounted
## Where the game keeps its user files (#708). The owner's folder (user://) is only ever used by a normal game launch.
## Tests, UI tests, captures, benches and every other run started with a script, and `play.py --dev` (which passes
## the user argument --test-user), get a private folder of their own, user://_test/<process id>/, emptied when the
## run starts, so they start from defaults and never read or overwrite the owner's settings, saves, autosaves or
## mods. The user argument --real-user turns the isolation off for a script that truly needs the owner's files.

const FLAG := "--test-user"
const REAL_FLAG := "--real-user"
const TEST_ROOT := "user://_test"
const STALE_SECONDS := 86400  ## Folders left by crashed runs are removed once every file in them is this old.

static var _forced: int = -1  ## -1 follow the command line, 0 not isolated, 1 isolated (tests of this class).
static var _dir: String = ""


## True when this process must not touch the owner's user files.
static func isolated() -> bool:
	if _forced >= 0:
		return _forced == 1
	var user_args := OS.get_cmdline_user_args()
	if user_args.has(REAL_FLAG):
		return false
	if user_args.has(FLAG):
		return true
	var args := OS.get_cmdline_args()
	return args.has("--script") or args.has("-s")


## Maps "user://name" to this run's file: the same path normally, a private folder when isolated.
static func path(name: String) -> String:
	if not isolated():
		return "user://" + name
	return _private_dir().path_join(name)


## The private folder of this run (created and emptied the first time it is asked for).
static func _private_dir() -> String:
	if _dir == "":
		_remove_stale()
		var folder := TEST_ROOT.path_join(str(OS.get_process_id()))
		_empty(folder)
		DirAccess.make_dir_recursive_absolute(folder)
		_dir = folder
	return _dir


## Test hook: pretend the command line said isolated (true) or normal (false); null returns to the command line.
static func force(on: Variant) -> void:
	_forced = -1 if on == null else (1 if on else 0)


static func _empty(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for sub: String in da.get_directories():
		_empty(dir.path_join(sub))
		DirAccess.remove_absolute(dir.path_join(sub))
	for file: String in da.get_files():
		DirAccess.remove_absolute(dir.path_join(file))


## Removes folders of earlier runs whose files are all old. A folder with no files is left: it may be another run's, just made.
static func _remove_stale() -> void:
	var da := DirAccess.open(TEST_ROOT)
	if da == null:
		return
	var now := int(Time.get_unix_time_from_system())
	for sub: String in da.get_directories():
		var folder := TEST_ROOT.path_join(sub)
		var inner := DirAccess.open(folder)
		if inner == null:
			continue
		var newest := 0
		for file: String in inner.get_files():
			newest = maxi(newest, FileAccess.get_modified_time(folder.path_join(file)))
		if newest > 0 and now - newest > STALE_SECONDS:
			_empty(folder)
			DirAccess.remove_absolute(folder)
