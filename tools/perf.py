"""Timing harness for the view and sim (#399): not part of the test suite.

  python tools/perf.py [samples=300] [frames=400] [warmup=700]
  python tools/perf.py save=<path> [ticks=2550] [noview]   per-system day profile of a save (#419)
  python tools/perf.py mixed [ticks=2550] [noview]         the same on the mixed fixture
  python tools/perf.py big [ticks=2550] [noview]           the same on the huge fixture (about 100 floors, 5,000+ people, #447)
  python tools/perf.py big outings=off [noview]             the same with outings switched off, to set their cost against (#713)
  python tools/perf.py big lot=grand [noview]               the huge fixture on another lot (classic, wide, tall, grand; #621)
  python tools/perf.py loop save=<path>|mixed|big speed=1|2|3 [frames=120 warmup=500] [changes]   real frame loop

On a save: [at=<minute of day>] steps the view part to that clock time (at=720 is noon) with the camera over the lobby, and
[fire=<n>] lights n fires before the day to time the fire steps (#459). The save part also times one Routes.find, lobby to floor
40 (#415). `changes` (loop) times how many frames a burn-out, a repair and a vacancy take to repaint (#529). Time a copy of the
owner's save, never the original: copy %APPDATA%\\Godot\\app_userdata\\Tower Game\\autosave_N.sav aside and pass its path.

Builds a 60-floor tower with a dozen elevators and several hundred people, headless, and prints the
mean and p95 milliseconds of a sim tick, the view's figures, thought-icon picking, the renderer's
_process and the sound ambience (tools/perf.gd). The run ends when the Godot script quits, or is
killed after TIMEOUT_SECONDS; the exit code is Godot's, so a tower that came up short fails.
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from check import ensure_imported, find_godot, kill_tree  # noqa: E402

TIMEOUT_SECONDS = 900  # a day of a large real save can take minutes


def script_for(args):
    """The save and fixture profiler for save=, mixed, big or loop; else the synthetic tower."""
    if any(a.startswith("save=") or a in ("mixed", "big", "loop") for a in args):
        return "res://tools/perf_save.gd"
    return "res://tools/perf.gd"


def main(args):
    godot = find_godot()
    if not godot:
        print("Godot not found. Install it or set the GODOT environment variable.")
        return 1
    problems = ensure_imported(ROOT, godot)
    if problems:
        print("\n".join(problems))
        return 1
    out = ROOT / "perf_output.txt"
    with open(out, "w", encoding="utf-8") as log:
        process = subprocess.Popen(
            [godot, "--headless", "--path", str(ROOT), "--script", script_for(args), "--", *args],
            stdout=log,
            stderr=subprocess.STDOUT,
        )
        try:
            code = process.wait(timeout=TIMEOUT_SECONDS)
        except subprocess.TimeoutExpired:
            kill_tree(process)
            print(f"Timed out after {TIMEOUT_SECONDS} s; partial output in {out}")
            return 1
    print(out.read_text(encoding="utf-8", errors="replace"))
    out.unlink()
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
