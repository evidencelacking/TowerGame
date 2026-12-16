# Eye check A (2026-12-12)

Shots of the real game (main scene, demo mode, off-screen window) for issues waiting on an owner's look. Made by
`tools/capture_review.gd` (`shot=outdoors|metro|transit|kinds|event|alerts|flypast|rain|wedding|suites|shafts`, `classic=1`
for Classic); #241, #242 and #302 come from `tools/capture_recipes.gd`. Shots are in `docs/shots/review/`, scaled to
1280 px wide. The tower for each is built through the sim's own calls, saved and loaded into the running game. Detailed
style unless a name says classic.

## Things that looked wrong

- #215 the event card sits over the Save, Load autosave and Quit buttons at the top right (they show through behind it).
- #33 the wedding fireworks are very faint at midday (a dotted ring on a bright sky); the cathedral on floor 100 sits
  under the top HUD bar, because the camera cannot scroll above the world top.
- #382 a car's street run is drawn inside the lobby hall when the ramp stands under a wide lobby (cars cross the lobby floor).
- News line: "A pipe burst in a hotel_single on floor 4" uses the raw kind id, not "Hotel Single" (seen in the #222 shot, not part of any issue here).
- #242 recipes sheet: empty and in-use halves look the same at this setting, and the metro and cathedral views are not in the sheet. Judge by eye.

## Per issue

| Issue | Look for | Shots |
|---|---|---|
| #33 wedding finale | Goals window says the wedding is set; on the day HUD shows "Top rank", the news line reports the bells, fireworks start | `33_wedding_set_goals_window`, `33_wedding_day_guests_arriving`, `33_wedding_celebration`, `33_wedding_celebration_later`. Motion and sound: in game, use the demo tower, set top rank by the cheats or play to 15,000 people. |
| #155 room kinds | Hotel clean, dirty and pests (red frame), fast food, restaurant, shops, security, medical and the service lift read as different at every zoom | `155_kinds_detailed_zoom1/2/4`, `155_kinds_classic_zoom1/2/3/4`. Known nit from the issue: the pests badge covers the bed on a single. |
| #215 event dialogs | Street-festival card lists text, "if ignored", time left and both choices; the buttons answer it | `215_event_card_zoom1`, `215_event_card_zoom2`, `215_event_card_answered` |
| #221 rain | Rain streaks over the sky and tower in the morning period; compare with the dry shot | `221_rain_zoom1`, `221_rain_zoom2`, `221_dry_zoom2`. The fall animation is motion: see it in game. |
| #222 Q4 fly-past | A lantern craft drifts across the sky behind the tower on a Q4 weekend night (two moments) | `222_flypast_a`, `222_flypast_b` (progress 34% then 61%) |
| #223 alert markers | A red "Fire: floor 30" marker at the screen edge; clicking it jumps the camera | `223_alert_marker_offscreen`, `223_alert_marker_after_click` (fire card hidden in the second) |
| #228 elevator ends | Machine-room caps above and below; ghost of one floor on click; ghost for dragging the cap up shows the span, "free" and the caps | `228_shaft_machine_rooms`, `228_shaft_click_ghost`, `228_shaft_click_placed`, `228_shaft_drag_end_ghost`, `228_shaft_dragged_taller` |
| #241 recipes 1 | Lobby, offices, condos, hotel rooms and housekeeping each have a look (Classic) | `241_recipes_batch1_classic` |
| #242 recipes 2 | Food, shops, services, parking, recycling, stairs, escalators, lift (Classic) | `242_recipes_batch2_classic` |
| #275 variants | A floor of five offices with gaps shows five different offices; restaurants and shops also differ | `275_276_variants_and_suites_detailed_zoom2/4` |
| #276 suites | Five touching offices join into one long room with a boardroom table | same shots |
| #302 detailed batch 1 | Detailed lobby, offices, condo, hotel, housekeeping at day and at night | `302_detailed_batch1_day`, `302_detailed_batch1_night` (the issue says the polish pass is still due) |
| #320 outdoor spaces | Roof deck and pool deck on the top roof; terrace garden and playground on a setback, open to the sky | `320_outdoors_roof_and_setback`, `320_outdoors_zoom1`. Closing in rain or Q4 is not shown. |
| #361 metro floor | Full-width platform with a train standing, doors open, walkers stepping off | `361_metro_train_in_station`, `361_metro_closeup`. Train motion in and out: in game, build a metro on B1 linked by stairs. |
| #382 transit people | Cars on the street and in the ramp column, drivers walking to the stairs, walkers off the train | `382_parking_cars`, `382_parking_drivers_walking`, `382_metro_walkers`. Motion: in game. |

## Not captured as stills

Sound (#33 bells), rain and fly-past movement, train and car movement, and the wedding fireworks timing need the game running.
