# Built backlog audit, 2026-12-11

Nine "Guides" issues sat in backlog although their work had shipped under other issue numbers, so no
PR ever cited them. A read-only code check on 2026-12-09 found each one built, and the cited tests and
files were re-checked on main on 2026-12-11. The owner asked for them to be closed. This page is the
evidence each one is finished against.

| Issue | What it asked for | Where it lives | Tests |
|---|---|---|---|
| #22 | The owner's conflict rulings: 17 local and 36 express per car, one transfer, 7 escalators, rescue and treasure $500,000, ransom $200,000 | `scripts/sim/room_catalogue.gd` (car sizes, rescue), `routes.gd` (escalators, one transfer), `weather.gd` (treasure), `threat.gd` (ransom) | `test_boarding`, `test_express`, `test_room_catalogue`, `test_threat`, `test_weather` |
| #23 | Permanent rooms refuse bulldoze, with a warning before placing | `room_catalogue.gd` (not removable), `rooms.gd` (bulldoze refusal), `scripts/view/placement_ghost.gd` (warning) | `test_bulldoze`, `test_ghost` |
| #26 | Message log | `scripts/sim/messages.gd`, `scripts/view/message_log.gd` (M or a click, scrolls) | `test_messages` |
| #27 | Autosave | `scripts/view/save_files.gd` (3 rotating slots, one save per quarter), turned on in `scripts/main.gd` | `test_save_load` |
| #29 | Complaint reasons in info windows | `scripts/view/room_info.gd`, `room_window.gd` (every reason, worst first) | `test_room_window`, `test_complaints` |
| #30 | Recycling: 2 floors, touching, fills and empties daily | `scripts/sim/recycling.gd`, touching rule in `rooms.gd` | `test_recycling` |
| #31 | Parking ramp column and chained spaces | `scripts/sim/parking.gd`, NOT_CHAINED refusal in `rooms.gd` | `test_parking` |
| #34 | Rain and the seasonal fly-past | `scripts/sim/weather.gd`, `scripts/view/flypast_layer.gd` (our own lantern craft) | `test_weather` |
| #35 | Don't replicate the bugs; starting funds become a setting | `ledger.gd`, `tower.gd`, `scripts/view/new_game_settings.gd` (funds setting); office-escalator bug guarded in `rooms.gd`; no path doubles funds | `test_settings`, `test_links` |

Left open on purpose: #20 (built, comment fixed in PR #569; owner check), #24 (tall-lobby price
unverified without the references), #32 (metro design question to the owner), #36 (in review).
