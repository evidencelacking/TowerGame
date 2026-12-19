"""Launches the game: imports first when Godot's class cache is stale, then runs it full screen.

  python tools/play.py [--demo] [--scene res://path.tscn] [extra Godot arguments]

--dev launches silent and off-screen (--audio-driver Dummy --windowed --position -20000,-20000) for
development and tests. Plain play.py is the owner's launch, with sound and full screen.
--demo starts a new tower with a huge balance, the top star rating and everything unlocked (#262).
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from check import DEV_ARGS, ensure_imported, find_game_exe, find_godot  # noqa: E402


def main(extra):
    exe = find_game_exe()
    if not exe:
        print("Godot not found. Install it or set the GODOT environment variable.")
        return 1
    # Import with the console exe when there is one: it waits for the import to finish.
    problems = ensure_imported(ROOT, find_godot() or exe)
    if problems:
        print("\n".join(problems))
        return 1
    return subprocess.call(launch_command(exe, extra))


def launch_command(exe, extra):
    """The Godot command line for the given play.py arguments."""
    # "--scene res://x.tscn" runs that scene instead of the main one (Godot takes it positionally).
    args = []
    demo = "--demo" in extra
    dev = "--dev" in extra
    it = iter([a for a in extra if a not in ("--demo", "--dev")])
    for a in it:
        args.append(next(it, "") if a == "--scene" else a)
    if demo:  # Godot hands everything after "--" to the game (OS.get_cmdline_user_args).
        args += ["--demo"] if "--" in args else ["--", "--demo"]
    if dev:  # a dev launch never reads or writes the owner's settings and saves (#708)
        args += ["--test-user"] if "--" in args else ["--", "--test-user"]
    return [exe, "--path", str(ROOT), *(DEV_ARGS if dev else ["--fullscreen"]), *args]


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
