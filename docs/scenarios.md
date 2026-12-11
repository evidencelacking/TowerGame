# Scenarios (#583)

A scenario is a row in `scripts/sim/scenario_table.gd`: a start (empty, or the prebuilt Rescue tower), starting
funds, a goal, a deadline in quarters (4 quarters of 5 days make a year), and optional limits. The running state lives
in `scripts/sim/scenario.gd` and is saved with the tower (save version 66, older saves load as "no scenario").

Play one: start menu, Scenarios, Start. A banner under the news ticker shows the goal and the time left. A win card
shows the date, the score and "Keep playing"; a loss card offers "Keep playing freely" (limits lifted, nothing judged).

| Scenario | Start | Goal | Deadline | Limits and fail |
|---|---|---|---|---|
| Hotel boom | empty, $2,000,000 | 3 stars | 12 quarters (day 60) | no offices |
| Rescue | prebuilt 2-star tower, about 470 people, -$300,000 | 3 stars | 8 quarters (day 40) | lost below -$1,000,000 at a quarter start |
| Skyline | empty, $2,000,000 | a room on floor 60 the lobby reaches, 500 people, funds above zero | 16 quarters (day 80) | none |

When it is judged: stars, floor and people once a day; anything about funds only at a quarter start, and the deadline is a
quarter start. A goal held at a quarter start wins before the fail floor or the deadline can lose. Limits are placement
refusals (ghost text "Not allowed in this scenario", "Above this scenario's height limit") and lift when the scenario ends.

The floor goal counts rooms the lobby's routes reach, so a spire nobody can climb does not count.

Score (our own): 1000 per star, 250 per quarter left, 1 per $1,000 of funds, 1 per person.

Rescue's tower is `data/scenarios/rescue.txt`, made by `tools/make_rescue_fixture.gd` from our own scripted builder
(rerun it to regenerate). `tools/scenario_run.gd` plays the scripted builder on each scenario (`tools/scenario_bot.gd`).

## Winnability, scripted builder, seed 42 (first values, for the owner to set final dates)

| Scenario | office-first | condos | hotels | mixed |
|---|---|---|---|---|
| Hotel boom (no offices: office-first is condos too) | lost, 2 stars, 330 people | lost, 2 stars, 330 people | lost, 1 star | lost, 1 star |
| Rescue | won day 29 | won day 29 | lost, 2 stars | won day 29 |
| Skyline | won day 70 (spire built at 3 stars) | lost, 2 stars | lost, 2 stars | lost, 2 stars |
