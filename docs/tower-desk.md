# Tower Desk: advice and milestone tracking (design proposal)

Status: proposal for the owner. Nothing is built yet. refs #692.

## The problem

The game already knows most of what a player needs, but it is spread out:

- The **Needs** line on the HUD names missing services ("security, medical, recycling, food").
- The **Goals / star window** lists the next star's requirements with progress bars and one how-to line each
  (`star_window.gd`, `HOWTO`).
- **Room windows** list complaints, worst first ("Too far from the lobby or lifts", "Nowhere to eat lunch").
- The **finance window**, the **rush card** and the **news feed** report money, rush-hour trouble and events.

What is missing is one place that answers, at any moment: *what should I do next, how close am I to the next
milestone, and what are my options?* New players stall at 1 and 2 stars without knowing why; experienced players
want the status at a glance.

## Proposal: the Tower Desk

One panel in the right-hand dock (added in #683), opened from the toolbar or with a hotkey (D). Three tabs.
Everything it shows is read from the sim; it never changes play.

### Tab 1: Next steps (the default)

A short, ranked list of the 3 to 5 most useful actions right now. Each row has a reason and a **Show** button that
moves the camera to the place (or opens the build menu for the room it suggests).

```
 TOWER DESK                                 [Next] [Milestones] [Approaches]
 ------------------------------------------------------------------------
  1  Build a security office        Needed for 3 stars           [Show]
  2  Add a lift on the east wing    14 offices are too far       [Show]
     from the lobby
  3  Open a restaurant              38 workers have nowhere      [Show]
                                    to eat lunch
  4  Raise rent on floor 6 condos   Full for 2 quarters,         [Show]
                                    waiting list
  ------------------------------------------------------------------------
  Funds $1,240,000 (+$96,000 a quarter)      Next star: 612 / 1,000 people
```

How it ranks: a fixed table of rules, each with a weight, scored from data the sim already has (star
requirements not met, complaint counts by reason, cut-off rooms, vacancy, funds trend, open demands, VIP visit due).
Rules are plain data, so tuning and modding stay easy. No randomness: the same tower always gives the same advice.

### Tab 2: Milestones

The star requirements (what the Goals window shows today), plus the player's own history and the scenario goal
when one is running:

```
  ★★★☆☆  Next: 3 stars
  [##########------]  612 / 1,000 people
  [ ] Security office         Build one reachable from the lobby
  [x] Medical centre
  ------------------------------------------------------------------------
  Reached:  ★ day 6   ★★ day 31
  Scenario: Hotel boom: 41 / 60 rooms, 2 stars ✓, 5 quarters left
  Records:  tallest floor 24, most people 640, best quarter +$180,000
```

### Tab 3: Approaches

Short guides to ways of growing the tower, each marked by whether it suits this tower right now. These are written
in our own words, from our own play and the bot results (the scenario bot shows, for example, that 8 offices plus
condos is the fastest route to 2 stars).

```
  Office-first     Steady rent; best early income.       Suits you now ✓
  Condo-first      Sells at once; cash back fast,        Low on funds: good
                   little steady income.
  Hotel            Needs housekeeping and a service lift; From 2 stars
                   slow payback, big later.
  Mixed-use        Shops and food make offices and       Needs 300+ people
                   homes happier.
```

Each opens to a few lines: when to use it, what it needs, the common mistake.

### Quarterly review (folds into the Desk)

At each quarter start, a short card in the Desk (not a modal): income and spending versus last quarter, the biggest
complaint, the star progress made, and the one top suggestion. The finance window keeps the full numbers.

## Options for the owner

1. **All three tabs** as above (recommended). The Next steps tab does most of the work; Milestones replaces the
   Goals window; Approaches is mostly text.
2. **Next steps only**, merged into the existing Goals window as a section at the top. Smallest change, no new
   panel.
3. **An advisor character**: the same ranked advice delivered as short messages from a building manager, with a
   portrait, shown in the news bar and the Desk. More personality, more art and writing to do.

Also to decide:

- Should advice ever pop up unasked (for example when a star is reached, or funds will run out within a quarter)?
  Suggested: only for those two, and the player can turn it off in Settings.
- Should the Desk open by itself in the first game? Suggested: yes, until the tutorial is finished or skipped.

## Build plan (if option 1)

1. `scripts/sim/advice.gd`: deterministic rule table and scorer, returning ranked advice rows with a target room or
   floor. Tests per rule.
2. `scripts/view/tower_desk.gd`: the dock panel with tabs, Show buttons and the quarterly card. The Goals window's
   rows move into the Milestones tab.
3. Records (reached-star days, highs) are saved with the tower.
4. Shots at 1920x1080 and 2560x1440; a check that the bot's towers produce sensible advice at each star.
