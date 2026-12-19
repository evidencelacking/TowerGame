class_name Ageing
extends RefCounted
## Ages and life stages (#713). A person has a birth day (a sim day count, People column); their age in life years is a pure
## function of today and that day, so nothing about age is stored but the birth day. The whole table is data here.
##
## LIFE_YEARS_PER_YEAR life years pass in one game year (Clock.DAYS_PER_YEAR days): at 4, a life year is 5 days, a child comes
## of age 90 days (4.5 game years) after birth and a worker is 65 at most 325 days after arriving at 0. Integers only.

const Clock := preload("res://scripts/sim/clock.gd")
const Names := preload("res://scripts/sim/names.gd")

const LIFE_YEARS_PER_YEAR := 4  ## Life years in one game year (owner design call 2026-12-18).
const COME_OF_AGE := 18  ## A child becomes a young adult at this age.
const RETIRE_AGE := 65  ## An office worker may retire from this age.
const RETIRE_BY_AGE := 70  ## Every office worker still working at this age retires (no draw), so nobody works on for ever.
const MOVE_AWAY_AGE := 85  ## From this age a non-worker has a daily chance to move away to family (no death).
const YOUNG_UNTIL := 30  ## Ages 18 to 29 are the young band.
const SENIOR_FROM := 55  ## Age 55 and over is the senior band (workers arrive at most 64).
const WORKER_MAX_ARRIVAL := 64

## Life stages for the view: ages 0-17, 18-29, 30-54, 55-64 and 65 and over.
const STAGE_CHILD := 0
const STAGE_YOUNG_ADULT := 1
const STAGE_ADULT := 2
const STAGE_SENIOR := 3
const STAGE_ELDER := 4


## Whole days of the sim that make `years` life years, rounded up.
static func days_for(years: int) -> int:
	return (years * Clock.DAYS_PER_YEAR + LIFE_YEARS_PER_YEAR - 1) / LIFE_YEARS_PER_YEAR


## Age in life years on `day` for a person born on `birth` (never below 0).
static func age_on(birth: int, day: int) -> int:
	return maxi(day - birth, 0) * LIFE_YEARS_PER_YEAR / Clock.DAYS_PER_YEAR


## The birth day that makes someone exactly `age` on `day`; roll spreads their birthday over the days of that year of life.
static func birth_for(age: int, day: int, roll: int) -> int:
	var first := days_for(age)  # fewest days lived that read as this age
	var last := days_for(age + 1) - 1  # most days lived that still read as this age
	return day - first - roll % (last - first + 1)


## The age band (Names.BAND_*) for an age: young under 30, adult under 55, senior after.
static func band_of(age: int) -> int:
	if age < YOUNG_UNTIL:
		return Names.BAND_YOUNG
	return Names.BAND_ADULT if age < SENIOR_FROM else Names.BAND_SENIOR


## The life stage (STAGE_*) for an age.
static func stage_of(age: int) -> int:
	if age < COME_OF_AGE:
		return STAGE_CHILD
	if age < YOUNG_UNTIL:
		return STAGE_YOUNG_ADULT
	if age < SENIOR_FROM:
		return STAGE_ADULT
	return STAGE_SENIOR if age < RETIRE_AGE else STAGE_ELDER


## The sim day count the clock stands at (as Hotel.night_of).
static func day_of(clock: Object) -> int:
	return ((clock.year() - 1) * Clock.QUARTERS_PER_YEAR + clock.quarter() - 1) * Clock.DAYS_PER_QUARTER + clock.day_of_week()
