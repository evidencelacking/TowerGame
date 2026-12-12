# Perf evidence audit, 2026-12-12

Eleven issues in review carry performance targets as acceptance, and a reviewer skipped them as "not
reproducible here". They are reproducible: `tools/perf.py` runs headless on the owner's machine. Each
command below ran 3 times on main at 27fc11e (Godot 4.7.2), and the table gives the best of the 3. All
numbers are **measured under load**: other agents were running Godot at the same time, so a quiet machine
should do the same or better. "Big" is the `perf.py big` fixture (5,430 people, 1,671 rooms, 176 cars).

Two limits on the saves. The owner's `autosave_1.sav` is now a 2.9 KB empty tower (rewritten 2026-12-11), so
the 373-room save behind #415 no longer exists. `autosave_0.sav` and `autosave_2.sav` (Nov 24) each hold 533
rooms and 1,857 people, not the sizes the issues quote, and both load at night with 0 figures on screen. So
the "on autosave_N" targets are judged on the big fixture, which is stricter, and said so below.

Commands (`U` is `%APPDATA%\Godot\app_userdata\Tower Game`):

- A: `python tools/perf.py big noview`
- B: `python tools/perf.py big`
- C: `python tools/perf.py loop big speed=3`
- D: `python tools/perf.py save=U\autosave_2.sav`
- E: `python tools/perf.py loop save=U\autosave_2.sav speed=3`

| Issue | Target | Measured (best of 3, under load) | Result | Command |
|---|---|---|---|---|
| #415 | `refresh_reach` on the 373-room save under 50 ms; one route query under 0.5 ms; hash identical | The save is gone and the harness has no forced `refresh_reach` or single-query timer. Indirect: `refresh_reach` costs 0.001 ms per tick (worst 0.0 to 0.2 ms) on big and autosave_2; `load_state` is 432 ms on autosave_2 (issue: 1.0-1.6 s on the bigger save); fidelity MATCH on every run | Can't measure (save missing, no direct timer); indirect numbers are consistent with it | A, D |
| #418 | autosave_2: `figures()` under 3 ms, `pick` under 2 ms, HUD under 0.1 ms per frame | autosave_2 has 0 figures at load, so it can't test this. Big: `figures()` 1.57 ms (1,512 figures), `pick` 1.73 ms with every person looked up (0.76 ms through the memo), renderer `_process` 3.47 ms. HUD: `hud.gd:119-123` now rebuilds the breakdown only when the head count changes, so the per-frame cost is about 0. The raw `population_breakdown` call is 7.7 ms on big (2.6 ms on autosave_2), but only when the count changes | Met on the big fixture for `figures` and `pick`; HUD met by reading the code, not by a timer. The capture diff was not run | B, D |
| #434 | autosave_2 at speed 3 holds 88+ ticks/s, no frame over 50 ms, view share reported | 90.0 ticks/s; slowest frame 21 ms of work; work 4.2 ms per frame, view 2.7 ms (16%). The 120 sampled frames did not land on a morning rush, and the issue asks for a quiet machine | Met (indicative; rush frames not sampled) | E |
| #455 | `perf.py big`: Trips mean under 3 ms, worst under 20 ms; identical hash | Mean 0.25 ms per tick over all ticks (rush ticks average 5.1 ms); worst tick 25.2 ms best, 36.7 ms worst of the 3. Fidelity MATCH | Mean met, worst **not met** (25.2 ms against 20) | A |
| #456 | HUD population breakdown under 0.1 ms per frame, same numbers | As #418: gated on the head count, about 0 per frame; the function itself is 7.7 ms on big when it runs | Met by reading the code; not timed per frame | B |
| #459 | `perf.py big`: throttled systems together under 1.5 ms per busy tick (was about 13); fire aftermath under 0.3 ms on autosave_0 | Rush-tick means, summed: tenancy 0.003 + hotel 0.095 + recycling 0.025 + vip 0.004 + pests 0.001 + grades 0.002 + housekeeping 0.000 = 0.13 ms. `mood.update` is a once-a-day 21:00 spike (1.2 ms averaged over rush ticks, 32 ms worst). Fire aftermath is 0.004 ms per rush tick, but no fire occurs in the run | Met for the throttled systems; fire aftermath can't be measured (no fire in a headless run, and autosave_0 is not the 2,124-person copy) | A, B |
| #519 | big loop at speed 3: mean frame at most 16.7 ms, view at most 10 ms, no frame over 33 ms, ticks held | 89.9 of 90 ticks/s; mean frame 16.7 ms (the harness floors a frame at 1/60 s, so the work figure is what counts: 6.5 ms); view 4.7 ms (28%); slowest frame 18 ms; 0 of 120 frames hit the tick cap. The hash identity and the by-eye check of both graphics styles were not run | Met | C |
| #524 | big loop at speed 3: view at most 6 ms, mean frame at most 16.7 ms, no frame over 33 ms | View 4.7 ms; frame and ticks as in #519. Capture diff and eye check not run | Met | C |
| #529 | big loop at speed 3: view at most 4 ms, mean frame at most 15 ms, hash unchanged, room changes show within 2 frames | View 4.7 ms best (4.7, 4.9, 4.9), so over 4 ms. The mean frame can't read below 16.7 ms in this harness (work 6.5 ms). Repaint latency was not measured | **Not met** on view (4.7 against 4 ms); the rest can't be measured | C |
| #578 | `perf.py big`: lower mean and 21:00 max than the review (mean 2.02 ms, max 41.4 ms), fidelity MATCH | Mean 1.63 ms per tick (p95 5.3); max 40.2 ms; `mood.update` at 21:00 worst 32.2 ms (review: 37 ms); fidelity MATCH on all 3 runs | Met, by a small margin on max | A |
| #579 | Building on a big tower no longer hitches; big-loop frame time before and after | No before figure exists, and the harness has no timer for the fireworks scan. Big, whole `_process` on a real edit: bulldoze 9.5 ms (worst 12.2), build 10.6 ms (worst 13.7); loop frames at most 18 ms | Can't measure per item; the edit cost is under a 16.7 ms frame, which is indicative only | B, C |

Summary: met on #434, #456, #519, #524, #578 (and #418, #459 on their stated bases); not met on #455 (worst
tick) and #529 (view); #415 and #579 can't be measured as written. #418 and #456 still need the by-eye or
capture check the issues name. #529 and #455 should go back for rework.

## Hotel boom variants (#583)

Four variants of the Hotel boom row in `scripts/sim/scenario_table.gd`, run through `tools/scenario_run.gd`
(`scenario=1 seed=42`, every bot strategy) in a throwaway worktree copy. Nothing was committed and the
shipped scenario is unchanged (16 quarters, $2,000,000, at most 5 offices). Day is the day the scenario ended,
which is the deadline for every loss. Stars and people are at that end.

| Variant | Strategy | Result | Day | Stars | People |
|---|---|---|---|---|---|
| Current (5 offices, 16 quarters, $2.0M) | offices | lost | 80 | 2 | 306 |
| | condos | lost | 80 | 2 | 306 |
| | hotels | lost | 80 | 1 | 189 |
| | mixed | lost | 80 | 1 | 114 |
| 8-office cap | offices | lost | 80 | 2 | 438 |
| | condos | lost | 80 | 2 | 387 |
| | hotels | lost | 80 | 1 | 204 |
| | mixed | lost | 80 | 1 | 54 |
| 5 offices, $3.0M start | offices | lost | 80 | 2 | 441 |
| | condos | lost | 80 | 2 | 375 |
| | hotels | lost | 80 | 1 | 273 |
| | mixed | lost | 80 | 1 | 282 |
| 5 offices, 20 quarters | offices | lost | 100 | 2 | 360 |
| | condos | lost | 100 | 2 | 363 |
| | hotels | lost | 100 | 1 | 189 |
| | mixed | lost | 100 | 1 | 114 |

None of the 16 runs wins, and no strategy gets past 2 stars (the goal is 3). The scripted builder is a
greedy bot, so this says it can't win with any of these changes, not that a person can't. More money or more
offices raise people (about 306 to 440) but not stars; a fifth year adds nothing for the hotel and mixed
strategies, whose results are identical to the 16-quarter run.
