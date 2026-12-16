# Reduce flashing and motion (#614)

Settings > Game > "Reduce flashing and motion", saved in user://settings.cfg (section `accessibility`, key `reduce_motion`).
View only: the sim never reads it. Notices and the message log are unchanged.

| Effect | With the option on |
|---|---|
| Fireworks (hosted, city, volley, wedding) | Soft glow per burst: swells 0.3 s, then fades. Bursts open at least 0.7 s apart, so at most 3 brightness changes a second. No sparks, core flash or crackle strobe |
| Sky and window wash of a burst | Off |
| New Year bulbs, banner, hats, confetti flutter | Steady. Confetti falls at half speed. The warm glow still breathes slowly (about 0.5 changes a second) |
| Parade | Dressing, lamps and light bars hold still. The march becomes a still lead banner parked at the grandstand. No balloons |
| Fly-past | The lantern hangs still mid-sky, no bob, no spark trail |
| Fire, threat marker, water outline, stalled car | Steady at every game speed (they blinked with the sim tick, up to 15 Hz at 3x) |
| Camera | Never moved by an event (a test checks no event layer touches it) |

`tests/test_reduce_motion.gd` checks each effect's timing table (`MotionSettings.TIMING`) and the real fireworks schedule.

Shot: `reduce_motion_fireworks_hosted.png` and `reduce_motion_fireworks_city.png`, made with
`capture_fireworks.gd -- reduced=1`. Not captured: the parade, fly-past and New Year layers (checked by tests only).
