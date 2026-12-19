# Scenarios (#583)

A scenario is a row in `scripts/sim/scenario_table.gd`: a start (empty, or the prebuilt Rescue tower), starting
funds, a goal, a deadline in quarters (4 quarters of 5 days make a year), and optional limits. Scenarios play on the difficulty the player chose (#690): the deadline is the row's quarters times the deadline percent (Easy 150, Normal 100, Hard 100, Custom 50 to 200), rounded to the nearest quarter, at least 1, and starting funds scale with the funds knob. A scenario on Hard reads its own money row, `Difficulty.SCENARIO_HARD` (funds 100%, rent 95%, building cost 100%; `Difficulty.value_in`, decided by the tower's saved scenario id, so it survives a save): a mild penalty, never a poor start. Hard's event chance, event cost and mood still apply. Easy reads its own row too, `Difficulty.SCENARIO_EASY` (#701): funds, rent and building cost are all Normal's (Easy's 150% funds and 80% building cost won Hotel boom on day 15), while Easy's events, mood and the 150% deadline still apply. Rescue's -$300,000 is part of its saved tower and is never scaled; its fail line stays -$1,000,000. A Custom tower is never judged (see Difficulty.counts_for_scenarios), so Custom's deadline only shows on the card and banner. The running state lives
in `scripts/sim/scenario.gd` and is saved with the tower (save version 68, older saves load as "no scenario").

Play one: start menu, Scenarios, Start. A banner under the news ticker shows the goal and the time left. A win card
shows the date, the score and "Keep playing"; a loss card offers "Keep playing freely" (limits lifted, nothing judged).

| Scenario | Start | Goal | Deadline | Limits and fail |
|---|---|---|---|---|
| Hotel boom | empty, $2,000,000 | 2 stars and 60 built hotel rooms (single, twin, suite; judged at quarter starts) | 17 quarters (day 85) | at most 8 offices |
| Rescue | prebuilt 2-star tower, about 470 people, -$300,000 | 3 stars | 7 quarters (day 35) | lost below -$1,000,000 at a quarter start |
| Skyline | empty, $2,000,000 | a room on floor 60 the lobby reaches, 500 people, funds above zero | 16 quarters (day 80) | none |

When it is judged: stars, floor and people once a day; anything about funds only at a quarter start, and the deadline is a
quarter start. A goal held at a quarter start wins before the fail floor or the deadline can lose. Limits are placement
refusals (ghost text "Not allowed in this scenario", "Above this scenario's height limit", "This scenario allows at most 5 offices") and lift when the scenario ends.

The floor goal counts rooms the lobby's routes reach, so a spire nobody can climb does not count.

Score (our own): 1000 per star, 250 per quarter left, 1 per $1,000 of funds, 1 per person.

Rescue's tower is `data/scenarios/rescue.txt`, made by `tools/make_rescue_fixture.gd` from our own scripted builder
(rerun it to regenerate). `tools/scenario_run.gd` plays the scripted builder on each scenario (`tools/scenario_bot.gd`).

## Checked in a real window (#583)

`tools/capture_scenario_flow.gd` (needs a window; see its header) presses the real buttons: start menu, Scenarios, Start
Hotel boom, then lets the running sim cross the deadline (only the clock is moved to 40 ticks before it) for the loss
card, and starts Rescue and lets the daily judging see 3 stars (only `stars` is set) for the win card. It fails if any
step does not show. Seen in a 1920x1080 window: the list shows Hotel boom, Rescue and Skyline; Start puts the goal on the
HUD banner; the loss and win cards show. A bug found there: the list's dim let the start menu's buttons show through the
cards (fixed, `ScenarioMenu.DIM_ALPHA`). Start for Rescue and Skyline from the list was not clicked; only the Hotel boom
Start was, and Rescue was started through the same pending-scenario path the button sets.

- [The list](shots/scenario_menu.png)
- [Hotel boom just started](shots/scenario_started.png)
- [Loss card](shots/scenario_loss.png)
- [Win card](shots/scenario_win.png)

## Winnability, scripted builder, seed 42 (after the owner's retune: Hotel boom 16 quarters and at most 5 offices, Rescue 6 quarters)

| Scenario | office-first | condos | hotels | mixed |
|---|---|---|---|---|
| Hotel boom (offices capped at 5, then condos) | lost, 2 stars, 303 people | lost, 2 stars, 303 people | lost, 1 star | lost, 1 star |
| Rescue | won day 29 of 30 | won day 29 of 30 | lost, 2 stars | won day 29 of 30 |
| Skyline | won day 70 of 80 (spire built at 3 stars) | lost, 2 stars | lost, 2 stars | lost, 2 stars |

Hotel boom: the builder stalls once its ground floors fill (one-off condo sales leave nothing to fund a wing), so the
longer deadline did not help it. Rescue: the builder wins one day inside the deadline.

Hotel boom after the 2-stars-and-150-rooms retune (#583), scripted builder, seed 42: all four strategies lose on day 80 (offices and condos reach 2 stars with 441 and 387 people and no hotel room; hotels and mixed stall at 1 star, 204 and 54 people). The builder swaps offices for condos at the cap and stalls, so this is a builder limit, not proof the goal is unwinnable; the gameplay review's winning run (hotels, day 67) used a different builder setup.

Hotel boom at 60 rooms (owner, 2026-12-18, #583): the `boom` strategy of `tools/scenario_bot.gd` (run with `scenario=1 boom`) wins on the deadline day, quarter 16 (day 80), so the 16 quarters stay. It builds one 68-column ground lobby and one lift (one car), eight offices, then 84 condos (a sale returns the price, so only floors are spent; 300 people and 2 stars by about day 40), then single hotel rooms as funds allow, with no security, housekeeping or service lift (the goal counts built rooms). Margin is thin: seed 42 holds 58 rooms at quarter 15 and 60 at quarter 16.

| Seed | Result | Stars | People | Rooms | Funds |
|---|---|---|---|---|---|
| 42 | won day 80 | 2 | 300 | 60 | $78,000 |
| 7 | won day 80 | 2 | 300 | 60 | $80,400 |
| 1 | won day 80 | 2 | 300 | 60 | $74,400 |

## By difficulty (#690), scripted builder, seeds 42 and 7

Normal deadlines are now Hotel boom 17 quarters, Rescue 7, Skyline 16; Easy scales them by 150% (26, 11, 24 quarters), Hard keeps them. Run: `tools/scenario_run.gd -- difficulty=easy|normal|hard seed=N [scenario=ID]`. Seeds 42 and 7 gave the same win or loss on every row; days differ only where noted.

| Scenario | Difficulty | Winning strategies (day, seed 42 / 7) | Best loss |
|---|---|---|---|
| Hotel boom | Easy | boom (day 15 / 15) | offices and condos, 3 stars, no rooms goal |
| Hotel boom | Normal | boom (day 80 / 80) | offices, 2 stars, 456 people |
| Hotel boom | Hard | none | boom, 1 star, 171 people |
| Rescue | Easy | offices (21), condos (22), mixed (21) | hotels, 2 stars |
| Rescue | Normal | offices, condos, mixed (29 / 29) | hotels, 2 stars |
| Rescue | Hard | none | offices, 2 stars, 954 people |
| Skyline | Easy | offices (40), condos (35), mixed (55) | hotels, 2 stars |
| Skyline | Normal | offices (75 / 70) | condos, 2 stars |
| Skyline | Hard | none | offices, 2 stars, 438 / 468 people |

Hard is not winnable by any strategy of the scripted builder on any scenario (it also loses Rescue at day 35 with 2 stars). Nothing else was retuned: this is a builder result, not proof Hard is unwinnable. Easy Hotel boom is won on day 15 because $3,000,000 buys the whole 60-room build at once.

## Winnability by difficulty, scripted builder (#690), deadline 100%

The bot now answers event cards (`_answer_cards` in `tools/scenario_bot.gd`, one `NOTE ... card:` line per card in the run output): fire, threat and stuck lift are paid for when the balance covers them; a burst pipe takes free maintenance if a housekeeping room stands, else the plumber when spare funds allow; the VIP gets the standard rate; a festival or parade is sponsored, and the Fourth of July hosted, when the cost is under a third of the spare funds; anything unaffordable is declined. Run with `scenario_run.gd difficulty=hard|normal seed=42|7`. Hard rent is 95% (building cost stays 100%): at 102% building cost or more the Hotel boom win is lost (it wins with no days to spare), so the strongest Hard that keeps a winner everywhere is rent 95%. Hard's deadline stays 100%.

| Scenario | Normal, seed 42 | Normal, seed 7 | Hard, seed 42 | Hard, seed 7 |
|---|---|---|---|---|
| Hotel boom (17 quarters, day 85) | boom, day 80, $78,000 | boom, day 80, $80,400 | boom, day 85, $45,190 | boom, day 85, $40,630 |
| Rescue (7 quarters, day 35) | offices day 29 (1020 people, $567,300); condos, mixed day 29 | same | offices day 31 (1032, $516,040); condos day 30; mixed day 31 | same as seed 42 |
| Skyline (16 quarters, day 80) | offices, day 70, $351,740 | offices, day 70, $368,840 | offices, day 80, $425,390 | offices, day 75, $357,070 |

Every scenario keeps a winner on both seeds, and Hard now differs from Normal in day, funds and people. Events answered over all strategies: Normal 24 (seed 42) and 9 (seed 7), Hard 30 and 21.

The Skyline "stall at floor 29" was the bot, not the game: the condos, hotels and mixed strategies never reach 3 stars, and only the spire (built once at 3 stars) goes past floor 29. With Hard's old 120% building cost the offices strategy reached 3 stars but its fixed $1,500,000 spire threshold left the upper lift refused for lack of funds after the express lift, floors and lobby were paid, and the spire was never retried. The threshold now scales with the build percent.

## Easy plays Normal's money in a scenario (#701), scripted builder, seeds 42 and 7

`Difficulty.SCENARIO_EASY` sets funds, rent and building cost to Normal's (100, 100, 100) in a scenario; Easy keeps its gentler events (chance and cost), faster mood and 150% deadline. Free play on Easy is unchanged (150% funds, 120% rent, 80% building). Run: `tools/scenario_run.gd -- difficulty=easy seed=N scenario=ID`. Winning strategies only; both seeds won every row listed.

| Scenario | Normal (day) | Easy before #701 | Easy with funds only | Easy now (day, seed 42 / 7) |
|---|---|---|---|---|
| Hotel boom | boom 80 | boom 15 | boom 15 | boom 80 / 80 |
| Rescue | offices, condos, mixed 29 | 21 to 22 | 21 | offices, condos, mixed 29 / 29 |
| Skyline | offices 75 / 70 | offices 40, condos 35, mixed 55 | offices 50, condos 40 | offices 75 / 70 |

Finding: with Normal money Easy wins on the same days as Normal, not sooner; Easy's remaining help is the longer deadline (more slack on a slower build), gentler events and faster mood, which the scripted builder (a winning line, not a struggling player) does not need. Hotel boom is no longer won early.
