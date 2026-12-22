# Tuning: the knobs that make the game easier or harder

Every value lives in `scripts/sim/` as a named `const`, so changing one is a one-line edit plus the
pinned-hash tests it moves. Values were read from the code on 2026-11-24. **Easier** says which way
to turn the knob to make the game easier. This list feeds difficulty settings (#380): a preset would set a group
of these together. "Ref" means the value comes from the reference; anything else is our own guess.

## Money

| Knob | File | Now | Easier | Notes |
|---|---|---|---|---|
| Starting funds | `ledger.gd` DEFAULT_STARTING_FUNDS | $2,000,000 | Up | Already a new-game setting |
| Fire rescue cost | `fire.gd` RESCUE_COST / _WITH_PAD | $500,000 / $300,000 | Down | Ref (owner ruling) |
| Ransom | `threat.gd` PAY_COST | $200,000 | Down | Ref (owner ruling) |
| Repair cost | `fire.gd` REPAIR_PERCENT | 50% of build cost | Down | Owner ruling #373 |
| Plumber | `pipe.gd` PLUMBER_COST | $25,000 | Down | Ours |
| Festival sponsor | `festival.gd` SPONSOR_COST | $50,000 | Down | Ours |

## Tenants, grades and mood

| Knob | File | Now | Easier | Notes |
|---|---|---|---|---|
| Grade bands | `grades.gd` B_FROM (A over 200) | B 150, A 200 | Down | Ref (plan 5.1) |
| Rent stress | `rent.gd` level offsets | -30 / -15 / 0 / +30 | Smaller penalty | Ref |
| Office leaves after C days | `evaluation.gd` OFFICE_RED_DAYS | 2 | Up | Ref |
| Condo leaves on C | `evaluation.gd` CONDO_LEAVE_PERCENT | 100% | Down | Ref |
| Friends fill vacancies (A rooms) | `evaluation.gd` FRIEND_PERCENT / FRIEND_REACH | 100% / 12 cols | Up | Ref |
| Mood change per day | `mood.gd` STEP | 8 | Up (faster recovery) | Ours |
| Low mood line / days to notice | `mood.gd` LOW_BELOW / LEAVE_DAYS | 35 / 5 | Down / up | Ours |
| Fire / threat mood shock | `mood.gd` FIRE_SHOCK / THREAT_SHOCK | 25 / 15 | Down | Ours |
| Noise: complaint line, stress per level | `complaints.gd` NOISE_FROM, `noise.gd` STRESS_PER_NOISE_LEVEL | 3 / 5 | Up / down (0 turns it off) | Ours |
| Word of mouth: stress per C neighbour | `word_of_mouth.gd` STRESS_PER_COMPLAINER | 8 | Down | Ours |
| Stress shown as uneasy / angry | `people.gd` UNEASY_FROM / ANGRY_OVER | 80 / 120 | Up | Display only |
| Life years per game year | `ageing.gd` LIFE_YEARS_PER_YEAR | 4 (a life year is 5 days) | Down (slower lives) | Ours (#713) |
| Coming of age / retiring / moving away | `ageing.gd` COME_OF_AGE / RETIRE_AGE / MOVE_AWAY_AGE | 18 / 65 / 85 | Up | Ours (#713) |
| Retirement chance | `life.gd` RETIRE_PER_100000 | 205 a day per office worker aged 65 or more | Down | Tuned so the first year retires as many as the old flat rule did (#713) |
| Old resident moves away | `life.gd` MOVE_AWAY_PER_100000 | 1,500 a day from age 85 (no death) | Down | Ours (#713) |

## Stars and the top rank

| Knob | File | Now | Easier | Notes |
|---|---|---|---|---|
| Population per star | `star_rules.gd` REQUIREMENTS | 300 / 1,000 / 5,000 / 10,000 | Down | Ref |
| Top rank population | `star_rules.gd` TOP_RANK | 15,000 | Down | Ref |
| VIP good verdict line | `vip.gd` GOOD_FROM | 150 | Down | Ref (B line) |
| VIP retry after a bad verdict | `vip.gd` RETRY_DAYS | 3 days | Down | Ours |
| Wedding guests needed | `wedding.gd` MIN_GUESTS / GUESTS / CROWD_LIMIT | 20 of 40, lobby queue under 30 | Fewer / higher | Ours |
| Offices per medical centre | `demands.gd` OFFICES_PER_MEDICAL | 100 | Up | Owner ruling #731 (was 20, #170) |

## Events

| Knob | File | Now | Easier | Notes |
|---|---|---|---|---|
| Fire chance | `fire.gd` CHANCE | about 2.4% a day | Down | Ours |
| Fire spread | `fire.gd` SPREAD_PERCENT | 35% a period | Down | Ours |
| Threat chance | `threat.gd` CHANCE | about 1.8% a day | Down | Ours |
| Stuck elevator | `stall.gd` ARM_ONE_IN | about 1 day in 13 | Up | Ours |
| Street festival | `festival.gd` ONE_IN / YEARLY_CAP | 1 in 4 weekends, 1 a year | n/a | Mostly an upside |
| Burst pipe | `pipe.gd` ONE_DAY_IN | 1 day in 33 | Up | Ours |
| Event gap | `events.gd` GAP_TICKS | 1 day between random cards | Up | Ours |
| Daily shop and food takings | `commerce.gd` DAILY_TAKINGS_PERCENT | 67% booked | Up | Ours |
| Hotel night takings | `hotel.gd` NIGHT_PERCENT | 60% booked | Up | Ours |
| Open event cap | `events.gd` MAX_OPEN | 3 | Down | Ours |

## Hotel, cleaning and services

| Knob | File | Now | Easier | Notes |
|---|---|---|---|---|
| Booking chance | `hotel.gd` BOOK_PERCENT | 70% a night | Up | Ours |
| Guest patience | `hotel.gd` PATIENCE_MINUTES | 90 | Up | Ours |
| Days dirty before pests | `pests.gd` INFEST_DAYS | 3 | Up | Owner-accepted guess |
| Clean time per room | `housekeeping.gd` CLEAN_MINUTES | 30 | Down | Ours |
| Recycling capacity | `recycling.gd` CAPACITY | 18,000 | Up | Ours |
| Guards per security office | `security.gd` GUARDS_PER_OFFICE | 4 | Up | Ours |

## Entertainment: bowling alley and arcade (#324)

Our own design, no reference numbers: every one is a tunable. Visitors pay at the door; the day's takings are the fees less the
wages (an empty day loses the wages), as for the pool. The street's visitors are per clock period, on a weekday and at the weekend.

| Knob | File | Bowling alley | Arcade | Notes |
|---|---|---|---|---|
| Cost, width, unlock | `room_catalogue.gd` | $160,000, 24 wide, 3 stars | $70,000, 12 wide, 2 stars | The alley is between a shop (16) and the theatre (32) |
| Staff | `room_catalogue.gd` | 3 | 1 | Names in `names.gd` |
| Seats, stay | `commerce.gd` PROFILES | 24, 60 min (72 a wave) | 16, 30 min (64 and 80 a wave) | |
| Waves | `commerce.gd` MEALS | 18:30 to 22:00, after offices close | 15:00 to 17:00 and 18:00 to 20:30 | None at night or in the morning |
| Tower people who come | `commerce.gd` | 7% of those inside | 5% afternoon, 6% evening | |
| Street visitors, weekday / weekend | `commerce.gd` VISITORS | 6 / 18 in the evening | 4 / 10 afternoon, 4 / 10 evening | Weekend peak |
| Entry fee, wages | `commerce.gd` ENTRY_FEES | $180, $3,000 a day | $60, $1,000 a day | Break-even 17 bowlers, 17 players a day |
| Grade A / B (visitors a day) | `commerce.gd` PROFILES | 24 / 12 | 20 / 10 | Bar scale 40 |
| Noise at the wall | `noise.gd` SOURCES | 6 | 4 | Like the theatre (6) and the pool (3) |

## Transport

| Knob | File | Now | Easier | Notes |
|---|---|---|---|---|
| Car capacity | `cars.gd` / catalogue | local 17, express 36 | Up | Ref (owner ruling) |
| Idle car returns home after | `cars.gd` IDLE_DWELL | 2 sim minutes | Down | Ours |
| Arrival spread | `people.gd` ARRIVAL_SPREAD | 0 to 15 minutes late | Up (flatter rush) | Ours |

## Presets

Difficulty (#380, #639) is Easy, Normal, Hard or Custom, picked on the New game screen (with the starting funds, which moved
there from Settings) and fixed when a tower is built (the Settings panel shows the running tower's preset read-only). It is saved with the tower; saves from before it load as Normal. The
table is `scripts/sim/difficulty.gd`: integer percent multipliers applied where the knob is read, as `value * pct / 100`.
Normal is all 100, so it is exactly the game above.

| Knob group | Easy | Normal | Hard | Applied to |
|---|---|---|---|---|
| Starting funds | 150% | 100% | 75% | the new-game funds setting |
| Rent and hotel income | 120% | 100% | 90% | `Ledger.income`, `Ledger.hotel` |
| Event chances | 50% | 100% | 150% | fire, threat, stuck elevator (the elevator's odds are `ARM_ONE_IN * 100 / pct`) |
| Event costs | 50% | 100% | 125% | fire rescue, ransom, repair, plumber, elevator crew |
| Mood change per day | 125% | 100% | 75% | `Mood.STEP` (the low-mood line is not scaled) |
| Construction cost (#639) | 80% | 100% | 120% | every build price: `Rooms.check_place`, stairs, shafts, cars, `Floors` spans and lobbies (`build_pct`). Demolishing is free, so there is no price to scale; a sold condo's refund stays at list price |

### Custom and sandbox (#639)

Custom has every knob above (each 50 to 200%, default 100) plus the ones below, and four toggles. The values are saved as
one 13-int array (`Tower.custom`, order of `Difficulty.PERCENT_KNOBS` then `TOGGLE_KNOBS`). A preset leaves the extra
knobs at 100 and the toggles on, so Easy, Normal and Hard play exactly as before.

| Knob | Range | Applied to |
|---|---|---|
| Tenant patience | 50 to 200% | `Mood.leave_days` (5) and `Evaluation.red_limit` (2): `Difficulty.days`, rounded, at least 1 day |
| Elevator patience | 50 to 200% | the stress a queued minute adds (`Trips.queue_pct`, `Difficulty.queue_stress`): more patience, slower to give up |
| Demand pace | 50 to 200% | the days between star-demand releases (`Demands.gap_pct`) and between VIP visits (`Vip.gap_pct`); never skips a demand, and the one-day gap cannot shrink below 1 |
| Stuck elevators, pests, fire, bomb threats | on or off | `Stall.enabled`, `Pests.enabled`, `Fire.enabled`, `Threat.enabled`. There is no VIP toggle (a VIP visit gates star 4). Star 3 still needs a security office, and no star counts a survived threat |

Sandbox is a separate switch (`Tower.sandbox`): the balance is topped up to $1,000,000,000 whenever it falls under half of
that, and the mark is saved and never cleared. Star thresholds stay real. Custom and sandbox towers are labelled in the
HUD, the save list and the scenario card, and never count for scenario completion (a scenario is never judged on one).
Scenarios themselves always start on Normal. All numbers are our own guesses.

Never scaled, under any preset: star population thresholds, the top rank, unlock order, structural rules, the clock. A
test asserts the star thresholds are identical under every preset. All the percentages are our own guesses.

## Outdoor spaces (#320)

Our own design; every number is a guess. Four kinds stand on a roof open to the sky: the top of the tower or a setback
(no floor unit above any unit of the span). Closed in rain, in cold quarters, and for good once a room is built over any
unit of them. A closed space is no synergy source. Code: `scripts/sim/outdoors.gd`, rules in `scripts/sim/synergy.gd`.

| Kind | Width | Cost | Star | Upkeep/qtr | Boost (open) | Closed in |
|---|---|---|---|---|---|---|
| Roof deck | 16 | $120,000 | 2 | $3,000 | office mood +3, restaurant sales +6%, condo mood +2, within 4 floors | rain, Q4 |
| Terrace garden | 16 | $150,000 | 3 | $4,000 | restaurant sales +8% tower-wide (the old garden rule), office mood +2, condo mood +3 and price +8%, within 5 floors | rain, Q4 |
| Pool deck | 20 | $300,000 | 3 | $6,000 | hotel mood +4 within 8 floors, restaurant sales +4% within 8 | rain, Q1, Q4 |
| Playground | 12 | $90,000 | 2 | $2,000 | condo mood +4 and price +10% within 6 floors | rain, Q4 |

Reasons: prices sit between a shop and the observation deck ($800,000) because a roof space has no income of its own,
only boosts; the pool deck costs most and reaches furthest because it serves the dearest rooms (hotels). Q4 is winter (the
quarter of the seasonal fly-past); only the pool also stays shut in the cold Q1. Rain closes all four at any tick it
rains (Weather.is_raining). Totals add up under the existing per-effect caps in `Synergy.CAPS`.

## Life cycle: reading it from the view (#713)

Ages are a birth day per person (People), never a stored age: `people.age_of(i)` or `life.age_of(tower, id)` (life years today,
-1 when the person is not in the tower), `life.stage_of(tower, id)` (`Ageing.STAGE_*`: child, young adult, adult, senior 55-64,
elder 65+), `life.age_band_of(tower, id)` and `life.title_for(tower, id, kind)`. The life record, for the Life tab:
`life.record_count(id)`, `life.record_entry(id, n)` as `[type, day, other id or -1]` with types `Life.REC_*` and days as
`Ageing.day_of(clock)` counts (-1 when unknown, as on an old save), `life.record_of(id)` as flat triples, `life.has_left(id)`
for the last 500 people who left for good (their record is still readable), `life.partner_of(id)`, `life.is_child(id)`. Entries are
capped at 8 a person; a full list drops the oldest entry after the first. Story kinds `Life.KIND_NAMES` describe each event.

The view's side (#713 part 3, `scripts/view/life_view.gd`): the person window's Life button shows age and stage, a timeline worded from
the record codes ("Y2 Q3  Retired"; a day of -1 reads "before records began"), and family links (partner, children from
`REC_CHILD_BORN`, parents from `REC_BORN`, so a record that dropped an entry shows fewer). A link opens and follows that person; someone
who left reads "(moved away)" with no link. The Tower Desk's Milestones tab has a People block: births, coming of age, retirements and
moves away, this year and last, counted from every record in the tower and the departures ring (read as stored: no accessor lists the
departed). Captures: `tools/capture_life_view.gd`.
