# Gameplay reference: the original game's rules

The knowledge base for the `gameplay-expert` agent and the baseline we replicate. Written in
our own words; no text or images are copied from the sources.

## Sources and how much to trust them

Local copies are in `D:\Claude\Tower Game\references\` (git-ignored, never committed).

| Tag | Source | Trust |
|---|---|---|
| M | User's manual, 1994 (printed page numbers) | Highest. The manual itself says its "Inside the simulation" numbers are illustrative, not the real formulas |
| K | Player FAQ, 2004-05 (finished the game twice) | High for walkthrough facts, notes its own doubts |
| F | Player FAQ, 2006-07 | Medium; some numbers differ from M |
| I | Player guide, 2000 | Medium; short |
| S | Player guide, 2003-04 | Medium; some claims marked unconfirmed by its author |
| W | StrategyWiki overview page (subpages are empty) | Overview only |
| V | Player video guide (one full run to the top rank; captions turned into text, 2026) | Medium-high for on-screen costs, caps and unlocks; medium for mechanics, where it hedges; the author plays at top rent |

**Rule for conflicts (owner, 2026-11-10):** M wins, unless two or more player sources agree
with each other on a different value; then they win. Where M is silent, use a value two player
sources agree on. Anything else is *unverified*: we pick a value, label it, and tune it by play.

## Owner decisions

| Date | Decision |
|---|---|
| 2026-11-10 | Two passenger elevator types: **local** (standard, 17 per car) and **express** (larger, 36 per car). Guide figures of 21, 30 and 42 are set aside |
| 2026-11-10 | Resolved values: one transfer per trip; at most 7 escalators a trip; fire rescue $500,000 and treasure $500,000 (players agree); ransom $200,000 (M) |
| 2026-11-10 | We add our own cheats later (M12+); the original's bugs are not replicated |
| 2026-11-10 | Graphics start as native Godot shapes so the game is playable first; original art comes in M10. No art or animation from the original game is used |
| 2026-11-11 | Office hours are tunable constants, starting at arrive 9:00, break 10:30, lunch 12:00, leave 17:00 (#67) |
| 2026-11-11 | Condo price set before transport (V): fixed for now. A condo cannot sell until people can reach it; may be revisited |
| 2026-12-04 | Floor 1 beside the lobby takes food and shop kinds (fast food, restaurant, retail, cafe, pizza, sushi, fine dining, bar, grocery, deli), reached from the lobby on foot with no lift; offices, condos, hotels, entertainment and services stay refused there. A lobby cannot be placed over them (#549) |
| 2026-12-09 | Medical and security share a limit of 15 per tower (the original gave 10 or 8) (#561) |
| 2026-12-19 | One medical centre per 100 offices (was 20; an emergency room still counts as a centre), `OFFICES_PER_MEDICAL` (#731) |
| 2026-12-09 | A floor-1 food or shop room must touch the lobby, directly or through a chain of floor-1 shops; a free-standing one is refused, and bulldozing a shop that would strand others is refused (#549, #561) |
| 2026-12-09 | Fourth of July onlookers are ours, not source-verified, tune later: 75% of a space's width, cap 48, the city show half, from 20:00 (#561) |
| 2026-12-10 | Ours differs: a quarter is 4 weekdays (WD1 to WD4) and 1 weekend day (WE), so a year is 20 days, not 12 (#586). Rules key on a day type, never a day number: quarter start (WD1: rent, renewals), last weekday (WD4: the day before the weekend), any weekday (WD1 to WD4) and weekend (WE). Rent and running costs stay per quarter; daily shop and food takings are booked at 67%, hotel nights at 60%, and the helipad, hospital and theatre ticket takings (per-day, Ledger.DAILY_INCOME_PERCENT) at 60%; per-quarter rent and costs, one-off events (VIP stay, treasure, condo sales, host-fee refunds) are not scaled, and per-day event odds are cut to 3/5 (burst pipe 1 in 33), so a year pays and strikes about as before. Unverified, tuned by test |
| 2026-12-11 | Ours: from star 3, one office worker in ten (worker id % 10 == 0) lives in a reachable sold condo of the same tower with a free resident slot (#83 part 2, `housing.gd`, run daily). They commute inside and never enter from the lobby edge; they stay workers in the population count, so the star gate (#68) does not see them as condo residents. They go back to commuting from outside if the condo goes or the rating falls below 3. Unverified, tuned by test |
| 2026-12-10 | Ours: event pacing (#586). A random card (burst pipe, stuck elevator, VIP) does not open within 1 day of another random card opening; a blocked roll is skipped, never queued. Fire and bomb threats bypass the gap, then set it. Fixed-date events (festival, parade, Fourth of July, New Year's Eve) are exempt and do not set it |
| 2026-12-11 | Tenant requests (#584): a coming-soon notice does not block a request; assisted living gets no QUIET request |
| 2026-12-04 | The metro stays at star 3 (the original was star 4) |
| 2026-12-04 | Metro visitors shop anywhere in the tower; the original limits them to underground shops |
| 2026-12-04 | Offices leave after 2 days in the red (the original is 1 day): `evaluation.gd OFFICE_RED_DAYS`. Condo mood `LEAVE_DAYS` 5 is also our own number |
| 2026-12-04 | The rent exploits are not replicated: at the lowest rent tenants can still leave, and toggling rent does not clear "conditions are terrible" (#35, #36) |
| 2026-12-04 | No 128-shop customer-draw limit: every shop draws customers up to the 512 per-tower cap |
| 2026-12-04 | The fast food A/B thresholds (25/20, cap 30) are our own; the manual gives restaurant and shop thresholds only |
| 2026-12-12 | Ballroom (#359, gameplay review): needs a restaurant or fine dining room within 10 floors (`needs`, NEEDS_NEAR), not anywhere in the tower, and its top pay tier rises from $24,000 to $30,000 so it beats the $12,000 conference weekday |
| 2026-12-17 | Event rooms (#359, owner answers; ours, owner 2026-12-17, #359): bookings are automatic; outside guests (30 at a ballroom booking, 40 delegates) count towards population while they stay (Commerce `_visitors_in`, `_visitors_today`), unlike the street festival's crowd; a ballroom wedding adds nothing to the cathedral requirement (the top-rank gate is stars, population and the cathedral only); a ballroom or conference center takes a booking only while at least 25% of the reachable hotel rooms hold guests (`Bookings.MIN_OCCUPANCY_PERCENT`; the party hall has no such rule); hotel-district bonus: 3 or more reachable hotel rooms within 10 floors of an event room add 5% to its takings (`Bookings.DISTRICT_*`). The numbers are tunable first values |
| 2026-12-17 | Helipad (#409, owner answers): keeps all four hooks (fire, VIP, income, noise). Ours, owner 2026-12-17, #359 #409: the pad may also stand on a setback roof with open sky (nothing above its span, as the outdoor spaces' `NOT_OPEN_SKY`), still one per tower; its noise reaches hotel rooms and condos up to 3 floors below and beside it (the same floor within 2 units); it never takes the lot's top-floor cathedral slot away |
| 2026-12-17 | School (#370), ours, owner 2026-12-17: a school serves the whole building (its condo demand reaches every floor, not 10); children without a school or daycare place (24 and 12 places, one shared pool, the newest children are the ones left out) lower their home's mood by 3 (`ChildCare.MOOD_PENALTY`) and bring petty crime: 2 percent a day per child up to 30, halved with a security office, costing $1,500 an incident; no visible school-run traffic (the visit rows are counted seats); closed at weekends |
| 2026-12-17 | Hospital (#377), ours, owner 2026-12-17 (upgrade credit, owner 2026-12-17): the old medical center can be upgraded in place (replaced by a hospital room on its floor; the replace is credited half the medical center's cost against the new room's price; it can still not be bulldozed); a room whose needs fail blocks service, not building; outside patients are now simulated people (#703, ours, unverified numbers): three waves a day (9:00, 13:00, 17:00, `ARRIVALS`) walk in from outside to an emergency room and stay `STAY_MINUTES` 90; only those who reach a working room count towards the day's admissions, paid at the next morning's collect; never in the permanent population or the shops' customers |
| 2026-12-17 | 4.5 stars (#377), ours, owner 2026-12-17: a visible half step, derived and never saved: shown while the tower is at 4 stars and the whole hospital wing is serving (all four rooms working, every need met). It shows in the star window and the HUD, with a notice when reached and when lost; it gates nothing and unlocks nothing, and is not shown at 5 stars |
| 2026-12-17 | Assisted living (#378), ours, owner 2026-12-17: seniors only; a clinic, medical center or hospital room within 5 floors is a mood bonus of +10 (`Mood.CARE_BONUS`), no longer a 15 point penalty without one; noise shows as annoyance in the surrounding area like other noise (seniors feel it twice over) |
| 2026-12-12 | School (#370, gameplay review): an empty day loses $2,000, down from $4,000; the room panel says it earns on weekdays only |
| 2026-12-12 | Hospital (#377, gameplay review): `ER_FEE` $1,500 to $2,500, and an emergency room admits at most 3 tower patients a day (`TOWER_PER_ER`), so unhappy residents are not a farm; outside patients are unchanged |
| 2026-12-12 | Assisted living (#378, gameplay review): default rent $3,000 to $2,500 (rent levels $1,500, $2,000, $2,500, $3,500) |
| 2026-12-18 | Co-generation plant (#675), ours (the reference has no power mechanic), owner 2026-12-17 and 2026-12-18: replaces the solar-roof idea in the basement. One per tower, 200 wide (half a basement floor), one floor, any basement floor with no metro or recycling centre on it (the plant on a floor blocks the metro and recycling there only), star 3, $500,000 to build (owner 2026-12-18: was $1,500,000, payback was about 70 quarters), $10,000 a quarter upkeep (owner 2026-12-18: was $40,000). Saves 25% of the tower's other running costs each quarter, capped at $120,000 (`Cogen.SAVING_PERCENT`, `Cogen.CAP`; the plant's own upkeep is not counted), booked as a savings line. Noise (`Noise.REACH_ABOVE`): hotel rooms and condos (and the other noise-sensitive homes) up to 3 floors above it are disturbed, loudness 5 less 1 a floor, so a deeper floor is quieter. The heat bonus is dropped. The plant can be bulldozed, runs without an elevator route (always open, like recycling), saves nothing while burned out, and its saving stacks with solar roofs (each reads the same quarter total). Fire: a room within 3 floors above the plant is 3 times as likely to be the one a fire starts in (`Fire.COGEN_WEIGHT`; no change to how often fires happen). Maintenance: each day start the plant is visited when a working service shaft stops at its floor, else a day is missed; from 2 missed days in a row each day takes half a day (of 5 a quarter) off the quarter's saving. Outage: a rare event card (kind 109, from 3 stars, 1 in 20 a day, at least a quarter apart, paced): wait (default, the plant is down 3 days, losing 3/5 of the quarter's saving) or a $30,000 fast repair (the issue's draft had a 1-day wait and $50,000; the gameplay-expert showed that repair could never pay, so both moved) (`Cogen.REPAIR_COST`, loses nothing). Saved (SAVE_VERSION 82). Unverified, tuned by test |
| 2026-12-12 | Metro (#361, gameplay review): the digest row now matches the built station (400 wide, $3,000,000, star 3) |
| 2026-12-17 | Ours, owner (#369): condo sizes are separate catalogue rows (studio $50,000 and 1 resident, standard condo, penthouse), kept alongside the #321 joined family condos. Unlock rule: studio and condo from star 1, a penthouse only on floor 21 or higher (`PENTHOUSE_MIN_FLOOR`). Penthouse price $140,000 to $200,000 (gameplay review: it was cheaper per resident than a condo). VIP hook (replaces the hidden 150 to 135 shift; the line stays 150): a sold penthouse that is reachable and not disturbed by noise lets its owner host the VIP, a visible verdict line "Penthouse owner hosts: +10 quality", at most one bonus however many qualify; if sold penthouses exist but none is quiet and reachable, a visible -5 line instead (`Vip.penthouse_adjust`, ours, -5 a tunable). Unverified, tuned by test |
| 2026-12-17 | Ours, owner (#379): apartment rent stays on the quarterly office cycle (no new tick); apartment residents count in population and the star rules like condo residents; a couple may form and live in an apartment and have one child beyond its 2 places (`Life.APARTMENT_CHILD_EXTRA`); the renter mood penalty stays small at 5 of 100 (`Mood.RENTER_PENALTY`, a grade C is 25). Unverified, tuned by test |
| 2026-12-11 | Ours, unverified (#621, gameplay review): four lots chosen at new game and saved. Classic 400 wide, B10 to 100 (the original, and the default; older saves load as it); Wide 600 x B10 to 100; Tall 400 x B10 to 130; Grand 600 x B10 to 130. Sky lobbies every 15 floors up to the highest at least 10 below the top (Tall 15 to 120); the cathedral and the top rank go on the lot's top floor; the metro spans the lot's width; local shafts keep the 30-floor limit; the top rank keeps 15,000 on every lot and is labelled with a bigger lot ("top rank (Tall)"). Scenarios play on Classic |
| 2026-12-17 | Metro footprint (#32, superseded by #325/#361): one whole basement floor on any empty basement, not the original's 3 floors with the bottom at B10, so building on B10 can no longer lock the metro out |

## Time

- A day has 6 periods; the clock runs fast at night and slow at rush hours (M p26).
- Ours: a quarter is 4 weekdays (WD1 to WD4) and 1 weekend day (WE), 4 quarters a year, so a year is 20 days (owner, #586).
  The original's quarter is 2 WD and 1 WE, a 12-day year (M, F); we differ on purpose. A game starts at 5:00 on 1st WD, 1Q, year 1 (F).
- The manual's simulation model uses 300 frames a period as an illustration, not a real tick
  count (M p62). Our ticks per period are our own constants, unverified and tunable (owner, #2).
- Offices are empty on weekends; shops and food do most weekend trade (K, I).
- Office rent arrives at the start of each quarter, on the first weekday (K, S). V puts the renewal
  at 5:00 that day (*unverified*; V hedges).
- Office workers eat lunch at fast food if available and leave the tower if not (V). No source reports a direct penalty for a missed lunch; our NO_FOOD penalty (#439) is our own design, unverified.
- Condos do not sell between 21:00 and 7:00; offices lease only until 13:00 on weekdays (V).
- Some events happen only on the first weekday of a quarter or only on the weekend (F). Known: rent on the quarter's
  first weekday (K, S); the wedding and the weekend shop and food trade on the weekend day (M p28, W, K, I). Any other
  quarter-start-only events are unverified. Ours key on a day type (quarter start, any weekday, last weekday, weekend), not a day number (#586).

## Money

- Starting funds $2,000,000 (K). Bulldozing is free (M p48).
- Every room also pays for the floor beneath it, $500 per unit (M p47, K).
- Running costs are charged per quarter: elevators (about $10,000 a quarter each, K),
  security, housekeeping, recycling, parking ramps, escalators, lobbies. Stairs have none (K).
- Condos are sold once. If the owners leave or the condo is destroyed, the sale price is
  refunded, even into a negative balance (M p53, p65; F, V).
- Rent is set per unit, not per type (V).

## Star ratings

| Rank | Requirement (agreed by K, F, S, I unless noted) |
|---|---|
| 1 | Start |
| 2 | Population 300 (V agrees; S says 250) |
| 3 | Population 1,000 and a security office (I says two; K corrected itself to one) |
| 4 | Population 5,000, recycling and medical demand met, more than one hotel suite (K), a good VIP visit |
| 5 | Population 10,000 and a metro station |
| Top rank | 5 stars, population 15,000, a cathedral on the lot's top floor (floor 100 on Classic), and a wedding there on a weekend (M p28, W) |

- Population counts people currently in the tower, so hotels swell it at night (W).
  - **Ours differs (owner ruling 2026-11-23, #456):** stars and the HUD count the permanent population, meaning residents, workers and checked-in hotel guests registered to rooms, whether inside or not. Outside visitors are left out; they were measured at under 1% of the peak.
- *Unverified* (K): hotel guests count toward 3 stars but no longer once there.
- The VIP may be unhappy; another VIP comes later (K, F).

## Construction and placement

| Item | Cost | Unlock | Removable | Size and placement |
|---|---|---|---|---|
| Lobby | $5,000 per unit, plus the $500-per-unit floor under it (I, F, K) | 1 | No | Floor 1, then every 15 floors (15, 30 ... 90). Ground lobby may be 2 or 3 floors tall. Food and shops may stand on floor 1 beside it (owner, 2026-12-04) |
| Floor | $500 per unit | 1 | No | No floor wider than the one below (M p50) |
| Stairs | $5,000 | 1 | Yes | Between two floors; not over elevators |
| Local elevator | $200,000 shaft, $80,000 car | 1 | Yes | Up to 30 floors including basements |
| Office | $40,000 | 1 | Yes | Above ground; 6 workers |
| Condo | $80,000 | 1 | Yes | Above ground; 3 residents |
| Fast food | $100,000 | 1 | Yes | Above or below; 5 kinds (F) |
| Service elevator | $100,000 shaft, $50,000 car | 2 | Yes | Staff only |
| Single hotel room | $20,000 | 2 | Yes | 1 guest |
| Housekeeping | $50,000 | 2 | No (K, S) | 6 staff |
| Security | $100,000 | 2 | No | |
| Escalator | $20,000 | 3 | Yes | Commercial, lobby or empty floor only |
| Express elevator | $400,000 shaft, $150,000 car | 3 | Yes | Any height; stops at lobbies and every basement |
| Twin room | $50,000 | 3 | Yes | 2 guests |
| Suite | $100,000 | 3 | Yes | 2 guests, needs a parking space each |
| Restaurant | $200,000 | 3 | Yes | 5 kinds (F) |
| Retail shop | $100,000 | 3 | Yes | 11 kinds (F) |
| Movie theatre | $500,000 | 3 | No (M p54) | 2 floors; about 14 films (F) |
| Party hall | $100,000 | 3 | Yes | |
| Medical centre | $500,000 | 3 | No (K) | |
| Recycling centre | $500,000 | 3 | Yes | 2 floors, underground, must touch other centres |
| Parking ramp | $50,000 | 3 | Yes | One vertical column under the ground lobby |
| Parking space | $3,000 | 3 | Yes | Must chain to a ramp; broken chains stop working |
| Metro station | $1,000,000 (ours: $3,000,000, #361) | 4 (ours: star 3, owner 2026-12-04) | No | 3 floors, bottom at B10, nothing below; one per tower. **Ours as built (#361):** 1 floor, 400 wide (the full floor), on any basement floor with no rooms, one per tower |
| Cathedral | $3,000,000 | 5 | No | The lot's top floor only (floor 100 on Classic); one per tower |

- Our own extensions with no original counterpart (gameplay reviews, #359, #369, #370, #377, #378, #379): the school, rental apartments, assisted living, the hospital chain (emergency room, operating room, imaging, patient ward) and the event rooms (ballroom, conference center). Every number for them is ours and unverified, tuned by test and playtest.

- Limits (I): 24 shafts, 8 cars per shaft, 64 stairs and escalators together, 512 parking
  spaces and shops, 15 medical and security (owner decision 2026-12-09), 16 theatres and party halls, 1 metro,
  1 cathedral. S says 8 security offices; I and V say 10; the owner set 15.
- A 3-floor ground lobby uses up floors 2 and 3, so rooms start on floor 4 (V). Its price
  per floor of height is *unverified*; proposal: the per-unit price once per floor.
- The tower is 100 floors up and 10 down (M p26). There is no floor 0: floor 1 is the ground
  lobby (a 2- or 3-floor lobby is floors 1-2 or 1-3), and basements are B1-B10 (owner, #3, #10).
  Nothing may be wider than the ground lobby.

## Transport

| Way | Rule | Conflicts |
|---|---|---|
| Stairs | At most 4 in a trip (M) | F: capacity 21; V says 3 (M wins) |
| Escalator | No waiting, so always preferred; at most 7 in a trip (M, I) | Decided: 7; V says 6 |
| Local (standard) elevator | 17 per car, 8 cars (M) | Decided: 17 |
| Express elevator | 36 per car (M) | Decided: 36 |
| Service elevator | 17 per car; housekeepers only; must reach recycling (M) | K doubts the recycling rule |
| Emergency stairs | Outside the tower; security only | |

- **Transfers:** people change between elevators only at lobbies, and only once a trip (M).
  S says twice. Sky lobbies are the only transfer points (K, I).
- Two kinds of transport connect only where one lobby touches both, so a sky lobby need only
  span the shafts. Passing a lobby starts a new leg, which resets the stairs and escalator
  counts (V).
- Tenants go down to shops and food, rarely up (V). Housekeepers use service elevators and
  stairs only, mostly going up (V).
- **Order of preference:** escalator, then a waiting elevator, then stairs (M p59, F).
- Above floor 60 you need express elevators (two 30-floor shafts reach only 60) (K).
- **Car controls:** home floor, per-floor stop on/off, and weekday/weekend schedules per
  period: express to top or bottom, response distance, and wait before departure (0 by
  default; players use 30 to 90 seconds to fill cars) (M p40-41, F, S).

## People, stress and grades

- Stress comes from time spent getting somewhere, 0 to 300. Under 80 calm (black), 80-120
  uneasy (pink), over 120 angry (red) (M p62).
- Quality = 300 minus average stress. Over 200 grade A (blue, tenants bring friends),
  150-200 B (yellow, they stay), under 150 C (red, they leave at the next rest period) (M p63).
- Offices leave after a day in the red (M p52).
- Noise: offices disturb hotels and condos, but not each other (K). Disturbance radiates to
  neighbours above, below and beside (M p27).
- Complaints spread by word of mouth (M p61). Complaint messages include "neighbours too noisy",
  "elevator too far" and "conditions are terrible" (rent too high) (K, F, S).
- Rent has 4 levels. In the original, at the lowest tenants effectively never leave (K): the
  strongest known exploit. Not replicated (owner, 2026-12-04, #36).
- Food and shops are graded by daily customers, not stress. Manual: restaurant A over 25,
  B 18-25, C under 18; shop A over 20, B 15-20, C under 15; daily customers capped at 40
  (restaurant) and 30 (fast food) (M p64-65). F reports daily income tiers by patron count
  (*unverified*).
- Theatre audiences enter at the top floor, leave at the bottom, and shop within 5 floors (M p54, 66).
- Metro visitors shop only underground (M, F). **Ours differs (owner, 2026-12-04):** they shop anywhere in the tower.

## Services

- Housekeeping sends one cleaner per floor and covers about 6 floors (K, I). V: 6 cleaners,
  each on a different floor and about 18 rooms a day; without a service elevator most idle.
- Rooms left dirty get pests, which spread along the floor; the only fix is to demolish (M p55, K).
- Recycling fills each day and empties next morning; full centres stop working (K). Centres
  need no transport link, and about 9 serve a full tower (V).
- Medical centres serve office workers (M p56). The cap of 15 (shared with security; our owner decision, the original gave 10) counts bulldozed ones (V).
- Parking: office workers demand it from 3 stars; each suite needs a space (M p53, K).
  Office and suite demand can share spaces, as their hours are opposite (V).

## Events

| Event | What happens | Values reported |
|---|---|---|
| Fire | Spreads between rooms and upward; security walks there by emergency stairs, or pay for a helicopter | Rescue $500,000 (K, F, I agree; M says $300,000) |
| Bomb threat | Pay, or security searches floor by floor before 1 pm; a miss destroys about 5 floors | Demand $200,000 (M; K says $300,000) |
| VIP | Stays in a suite; verdict gates the 4th star | |
| Buried treasure | Found while building underground | About $500,000 (K, F agree; M says $200,000) |
| Pests | Dirty hotel rooms | |
| Rain | Fewer visitors, mostly hurts food | |
| Santa | Seasonal fly-past in Q4 at night; no effect | |
| Wedding | At the cathedral on a weekend; awards the top rank | |

Fires and threats only happen once the tower has security (M p58).

Our own events (no original equivalent; clean-room designs, every value a tunable, owner request 2026-11-23). Each decides when it
happens from its own seeded stream and opens a manual card (#472 to #474):

| Event | What happens | Our values |
|---|---|---|
| Burst pipe | A pipe bursts in a room on floor 3 or higher; water drops one floor a period; wet rooms lose that day's hotel, shop and food takings only (no refund, eviction or stress) | 2 stars; 1 day in 33, a quarter apart; plumber $25,000 (stops at once), own maintenance (free, 2 periods, housekeeping within 5 floors), ignore (default) |
| Stuck elevator | A local car with riders stalls in a rush; its riders' stress climbs; the shaft's other cars run on; passenger locals only for now | 2 stars and 2+ passenger shafts; one stall per shaft per day; rescue crew $10,000 (back in a period), routine repair (free, out for the day, default) |
| Street festival | Announced on the last weekday before a weekend; outside visitors rise that day, never counted as population or stars (#456) | 3 stars, 4+ food or shop rooms, not Q4; 1 in 4 a weekend, one a year; sponsor $50,000 (+60%), ignore (+20%, default) |

## Known quirks, cheats and exploits

| Quirk | Ruling for our game |
|---|---|
| Lobby placed at the bottom-left of a new game doubles funds (K, F, I, S) | A bug. Offer starting funds as a setting instead |
| Ctrl / Ctrl+Shift for a 2- or 3-floor ground lobby | Keep as a normal option |
| Shift-click replaces a room in one step (K) | Keep as a "replace" tool |
| Lowest rent makes tenants stay forever (K) | Not replicated (owner, 2026-12-04): tenants can still leave at the lowest rent (#35, #36) |
| Lower then restore rent clears "conditions are terrible" (F, V) | Not replicated (owner, 2026-12-04): toggling rent does not clear it (#35, #36) |
| Escalators in office floors by building before the office (K, V) | Bug; don't replicate |
| Raising a condo's price before it has transport sells it at the higher price (V) | Fix for now: no sale until the condo is reachable (owner, 2026-11-11) |
| Only the first 128 shops and food venues draw their own customers (V) | Not replicated (owner, 2026-12-04): no 128-shop limit; every shop draws customers up to the 512 per-tower cap |
| A multi-floor escalator on the ground lobby blocks one directly below (V) | Bug; don't replicate |
| Building on B10 blocks the metro forever (K) | Not replicated (owner, #32): the metro takes any empty basement floor, so B10 needs no reserve |
| Leaving the game running overnight earns fortunes (K) | Background and fast-forward play are fine |

## What players found hard (our improvement targets)

- Changing rent room by room ("my arm hurts"), so a bulk rent tool.
- Messages flash past too fast, so a message log.
- Crashes cost progress, so autosave.
- Hidden rules (why tenants leave, permanent rooms) surprise players, so explain them in
  the UI before placement.
- The elevator panel is hard to read, so a clearer panel with a preview.
- The 3-star stage is a wall: the medical, recycling, parking, VIP and suite demands arrive at once.
