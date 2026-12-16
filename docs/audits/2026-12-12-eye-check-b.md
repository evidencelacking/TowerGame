# Eye check B (2026-12-12): shots for owner approval

Screenshots of the issues in review, taken from the real game (or the issue's own capture tool) so each can be approved
from a picture. Shots are in `docs/shots/review/`, scaled to 1280 px wide at most. `tools/capture_eye_check.gd` and
`tools/capture_eye_cards.gd` made the new ones: they load a saved 24-floor mixed tower (1,668 people, 5 stars) into the
real `main.tscn` in a window, at about 09:54 on the first weekday, paused. The older issue captures (`capture_lobby`,
`capture_fireworks`, `capture_new_year`, `capture_parade`, `capture_elevator_strip`, `capture_follow_diary`,
`capture_photo`, `capture_detailed_shops`, `capture_recipes`) were re-run unchanged.

## Found while shooting (read first)

1. **The toolbar runs off the screen at 1920 px.** Its single row puts Disruptions, Overlay (H), Map, Bulk rent,
   Graphics, Sound and Settings past the right edge (the heat button sits at x=2088), so the buttons for #487, #488 and
   #489 cannot be clicked at the default 1920x1080 (their keys I, H and P still work). I tried making the row an
   `HFlowContainer` so it wraps to a second line: it works (the 487 to 489, 516 and 525 shots were taken with it, so
   they show both lines), but `tools/ui_test.py` then failed two cases (`behind.shaft.place`: "the toolbar would not
   select local_shaft", and `behind.shaft.bulldoze_front`), so the change is **not** in this PR. It needs its own issue.
2. **#518 Monster Trainer Academy (Detailed):** the wall emblem is a red-over-white ball with a black band and a centre
   button. It reads as a well-known capture ball, which #516 rules out ("no recognisable balls"). Needs an owner decision
   (recolour or reshape); not changed here.
3. **#487:** with several sources the "noise from the office" label is drawn three times on top of itself and is
   unreadable (see both shots).
4. **#489:** the map's filter row sits under the Save/Load/Quit buttons at the top right, and the tower is a thin strip at
   the bottom of a tall, mostly empty panel.
5. **#542 and #552 cards:** the event card is drawn over the Save/Load/Quit buttons at the top right.

## Per issue

| # | Look for | Shots | Notes |
|---|---|---|---|
| 431 | A faint floor number in each shaft cell, readable but quieter than the car. Basements read B1, B2. | `431_shaft_numbers_classic_close.png`, `431_shaft_numbers_detailed_far.png` | Looks right: numbers on every floor close up (Classic), thinned out at zoom 1 (Detailed). No basements in this fixture. Frame time not measured here. |
| 487 | Rooms tinted red by suffering, a marker on the causes, red links with a reason on hover. | `487_disruptions_classic.png`, `487_disruptions_detailed.png` | Hovered a condo: links from the offices beside it ("noise from the office") and "no grocery store in the tower". Garbled repeated label, see found item 3. No distance or rent reason in this fixture. |
| 488 | Each mode colours rooms and the legend names the colours (second toolbar line). | `488_heat_modes_sheet.png` (Traffic, Rent / Grade, Hotel) | Legends show. Traffic is almost uncoloured because the lifts are quiet at 09:54: to see red, watch it at speed 3 around 08:30 to 09:00. Rent is all yellow (every room at the default rent). Hotel: vacant clean rooms green. Timing was not checked here. |
| 489 | Whole tower small in the corner, filter buttons, camera box, click to jump. | `489_overview_map_mood_zoom.png` (3x crop of the top-right corner) | See found item 4. Click-to-jump is not a still: press P, then click the map. |
| 516 | A look picker in the room window: name with previous and next. Shops have 12 looks. | `516_room_look_picker.png`, `516_retail_looks_classic.png` | Picker shows "Meeting room (auto)" with `<` `>` and "Auto" on an office. The sheet shows all 12 retail looks in Classic; the "empty" and "in use" halves look the same. |
| 518 | All 12 retail looks in Detailed, each with its own awning colour. | `518_detailed_shops.png` | All 12 draw. See found item 2. |
| 525 | A strip of Auto plus each look name when the shop tool is picked; the ghost previews the pick; "Pet store". Art fixes. | `525_toolbar_look_strip_pick.png`, plus the Detailed look sheet `518_detailed_shops.png` | Strip shows Auto and the 12 names ("Pet store"). With Monster Trainer Academy picked, the green ghost shows its art. Detailed academy now has a ring, mat marks and pennants; bike shop tyres read as tyres, wheels have spokes. |
| 540 | Hosted show: trails rise, bursts open over the tower, a finale; windows stay lit. | `540_fireworks_detailed_hosted.png`, `540_fireworks_detailed_city.png` | Windows stay lit, bursts have cores and streaks. A few bursts (second row, right) still read as thin dotted rings. Motion cannot be shown: play to 21:00 on Q3 WD1 at speed 1 with a roof deck built. |
| 541 | Six moments of New Year's Eve: lights, countdown "5", midnight volley, "HAPPY NEW YEAR", streamers next day. | `541_new_year_detailed.png` | Looks right. The booking, turned-away and demand text is not in a still; it shows in the message log on Q4 WE. |
| 542 | Parade card with Watch or Sponsor ($40,000), and the street dressed for Thanksgiving. | `542_parade_card.png`, `542_parade_detailed.png` | Real card at Q4 WD2 05:04 (3 stars, 64-wide lobby, 6 shops, 800+ people all met). The street banner and bunting show. The march itself is motion: let it run at speed 1 from 09:00. |
| 552 | The Fourth of July card: Host ($50,000) or ignore, with the boosts in words. | `552_fourth_card.png`, plus `540_fireworks_detailed_hosted.png` for the art | Real card at Q3 WD1 05:04 with a roof deck built, so both choices show. Without a deck the card offers only "Ignore it" and says why (seen while setting up). Card overlap: found item 5. |
| 559 | A shaft picture in the elevator window: floors, stops, cars with load, queued changes outlined. | `559_elevator_strip_classic_pending.png`, `559_elevator_strip_detailed_pending.png` | Shows "-stop" in red, "+stop" in green, a "+ new car at 12" box, sky lobby and lobby tags. The strip is small (about 175 px tall for 24 floors), but readable. |
| 560 | A lobby with a desk, directory board and so on; floor-1 shops drawn as lobby storefronts. | `560_lobby_full_detailed.png`, `560_lobby_full_classic.png` | The restaurant at the left end and the clothing shop at the right end sit in the lobby floor as glass shopfronts under a sign. Reads as one floor. |
| 581 | The person window with Follow on and the follow panel listing the commute. | `581_follow_diary.png` | The panel lists plan, boarding the local elevator, arriving, with stress at each step. The camera following is motion: click a person, press Follow, run at speed 2. |
| 585 | Photo mode framing at three heights, day and night. | `585_photo_h6_1200.png` (6 floors), `585_photo_h20_1200.png` and `585_photo_h20_2200.png` (20 floors, noon and 22:00), `585_photo_h60_1200.png` (60 floors, shown at half size) | The whole tower fits with a sky margin and the ground line at all three. These come from a hand-built tower with vacant ("for lease") rooms, so they show framing, not a real tower. In the game the key is F8, not P (P opens the overview map), and pictures go to Pictures/Tower Game or `user://photos`. |

## Not captured

- Frame time for #431, #488 and #489, and the perf checks on #540 to #542: not measured in this pass.
- #489 click-to-jump, #581 camera follow, #540 to #542 motion: stills cannot show them (how to see each is in the table).
