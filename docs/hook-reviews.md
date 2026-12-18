# Hook reviews

Newest first. The latest date here sets when the next review is due. Firings logged on that
date count as reviewed.

## 2026-12-18

Firings since 2026-12-09: script-logic 63, unbounded-script 23, protected-file 4, history-rewrite 1,
manual-full-check 1, no-verify 1, hooks-path 1.

- **Fix (root cause, needs the owner):** hooks run the guard from the main checkout
  (`D:\Claude\TowerGame`), which sits 384 commits behind origin/main, at #507. Its guard.py predates
  8336cae (2026-12-11), so firings are still logged without command text and unbounded-script still
  uses the old, loose pattern. That explains the jump to 23 unbounded-script firings and why no
  logged commands exist. Fast-forward the main checkout (`git pull` on main; it is clean apart from
  an untracked `out_probe.txt`). Every pending fix from earlier reviews (command logging, the
  unbounded-script tightening) is already on main and takes effect then.
- **Working as designed:** script-logic (deny-once nudges across many builder runs);
  protected-file (asks); history-rewrite, no-verify, hooks-path, manual-full-check (one each).
- **Owner-move anchoring (2026-11-22):** not fired since; still open, low priority.
- **Retire:** none. The never-fired rules (force-push, push-main, pr-merge, raw-issue-close,
  raw-status-label, raw-api, owner-move, recursive-delete, pr-closing-keyword) guard rare but costly
  mistakes. **Trim:** CLAUDE.md is 51 lines.
- **Add:** none until the updated guard has logged a review period of commands.

## 2026-12-09

Firings since 2026-11-25: script-logic 67, unbounded-script 8, owner-move 1, force-push 1,
recursive-delete 1. The log still records rule and tool only.

- **Working as designed:** script-logic (deny-once nudges across the round-2 builder lanes);
  force-push and recursive-delete (one ask each); owner-move (once, quiet since).
- **Watch resolved:** recursive-delete fell from 6 asks to 1, so no scratchpad allowance needed.
- **unbounded-script:** 8 firings, the most yet. Without command text it is unclear whether
  these were real slips or the docs-search false positive from 2026-11-11.
- **Add (still waiting, fourth review):** log the first 120 characters of each denied command.
  Every open question above hinges on it. guard.py is protected, so this needs the owner.
- **Fix (still waiting):** the unbounded-script tightening (2026-11-11) and the owner-move
  anchoring (2026-11-22).
- **Retire:** none. **Trim:** CLAUDE.md is 50 lines.

## 2026-11-25

Firings since 2026-11-22: script-logic 31, recursive-delete 6, unbounded-script 3,
manual-full-check 1. The log still records rule and tool only.

- **Working as designed:** script-logic (deny-once nudges, from the many builder runs on
  2026-11-23 and 24); unbounded-script and manual-full-check (each caught a real slip).
- **Watch:** recursive-delete asked 6 times in one evening, most likely builders clearing
  build or export folders for the release zip (#496). Each ask interrupts autonomous runs. If it
  keeps up, allow recursive deletes inside the scratchpad, `build/` and `.godot/` only. Needs the
  command text to confirm, so it waits on the logging change below.
- **Add (still waiting, third review):** log the first 120 characters of each denied command.
  guard.py is protected, so this needs the owner.
- **Fix (still waiting):** anchor owner-move to a command position. It has not fired since
  2026-11-22, so it is less urgent.
- **Retire:** none. **Trim:** CLAUDE.md is 50 lines.

## 2026-11-22

Firings since 2026-11-19: script-logic 9, owner-move 4, protected-file 3, manual-full-check 1.
The log still records rule and tool only.

- **Working as designed:** script-logic (Write nudges, clustered in one builder run);
  protected-file (asks, as intended); manual-full-check.
- **Fix (proposed again, needs owner approval):** owner-move fired 4 more times. Sessions only
  ever run `issue.py finish`, so these are most likely handoff or comment text that names the
  owner's `ready`/`close`/`status` commands. Anchor the pattern to a command position (start of
  the command or after `&&`, `;`, `|`), not anywhere in the text. guard.py is protected.
- **Add (still waiting):** log the first 120 characters of each denied command.
- **Retire:** none. **Trim:** CLAUDE.md is 49 lines.

## 2026-11-19

Firings since 2026-11-12: script-logic 8, history-rewrite 6, unbounded-script 5, raw-api 1,
owner-move 1. The log records rule and tool only, so most firings can't be traced to a command.

- **Working as designed:** script-logic (deny-once nudge per new script); history-rewrite, most
  likely builders resetting reused worktree branches to origin/main, which a fresh branch avoids;
  raw-api.
- **Fix (proposed, needs owner approval):** owner-move fired on a heredoc that wrote HANDOFF.md
  and only mentioned the owner's close command in its text. Match owner moves only when
  `issue.py` is the command being run, not text inside a heredoc body.
- **Fix (still waiting):** the unbounded-script tightening from 2026-11-11.
- **Add (proposed):** log the first 120 characters of the command with each firing, so reviews
  can tell a real catch from a false positive. Protected file, so it waits for the owner.
- **Retire:** none. The never-fired rules guard rare but costly mistakes.
- **Trim:** CLAUDE.md is under 60 lines.

## 2026-11-12

No firings logged after 2026-11-11 (`hook_report.py`); the start-of-session count included
firings already reviewed on that date.

- **Fix:** the unbounded-script tightening from 2026-11-11 still waits for the owner.
- **Retire:** none. The never-fired rules (force-push, push-main, history-rewrite and the like)
  guard rare but costly mistakes, so silence is expected.
- **Add, Promote, Trim:** nothing new.

## 2026-11-11

Firings since 2026-11-10: script-logic 16, owner-move 4, raw-api 1, history-rewrite 1,
unbounded-script 1.

- **script-logic, owner-move, raw-api, history-rewrite:** working as designed. script-logic is a
  deny-once nudge on each new script; owner-move fired when coordinators reached for `ready`,
  which the owner has since covered by consenting to hand-starts (`issue.py start`). No change.
- **Fix (proposed, needs owner approval):** unbounded-script fired on a docs search whose
  pattern contained `--script` (`Select-String ... -Pattern 'capture|--script'`), not a Godot run.
  Tighten the pattern in `.claude/hooks/guard.py` to
  `(?s)^(?!.*\btimeout\s+\d).*--(headless|path)\b.*--script\b`, and add that search command
  to the allowed list in `tools/tests/test_workflow.py`. The edit is a protected file, so it waits
  for the owner.
- **Retire:** none; this is the first review after bootstrap.
- **Trim:** CLAUDE.md is under 60 lines. `check.py --full` timing not measured (the guard
  rightly blocks a manual full check; push times it).

## 2026-11-10

Bootstrap. The guard rules and git hooks were adapted from the strategy game's workflow, with
two additions for this repo: `private-port` (never read the owner's private native port) and the
clean-room check in `tools/check.py`. No firings yet.
