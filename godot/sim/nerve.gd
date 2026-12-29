extends RefCounted
## FD12 passive preview. This reading is per floor and never enters signed progression.

const FULL := 100.0
const NEAR_METRES := 8.0
const DARK := -3.0
const NEAR_RESIDENT := -2.0
const APART := -1.0
const WITH_CREW := 1.0
const WITNESSED_CATCH := 15.0
const SHAKEN_BELOW := 25.0
const SHAKEN_SPRINT := 3.0
const SHAKEN_SEARCH := 4.0

static func step(value: float, dt: float, dark: bool, near_resident: bool, apart: bool, with_crew: bool) -> float:
	var rate := (DARK if dark else 0.0) + (NEAR_RESIDENT if near_resident else 0.0)
	rate += (APART if apart else 0.0) + (WITH_CREW if with_crew else 0.0)
	return clampf(value + rate * dt, 0.0, FULL)

## The host sends the same rates its own step uses. The view can print them without guessing.
static func view(value: float) -> Array[float]:
	return [value, DARK, NEAR_RESIDENT, APART, WITH_CREW, -WITNESSED_CATCH, 1.0 if shaken(value) else 0.0]

## NERVE3, only with the run's nerve_recovery: what comes back once somebody has been clear of danger for CLEAR seconds,
## in Nerve a second (all five are live settings, section NERVE). Standing still gives REST and moving slowly in the light
## WALK, both up to CAP. Standing by a teammate gives CREW, and the returned lift BOARD while it boards: at once, up to FULL.
const CLEAR := 5.0
const REST := 1.5
const WALK := 0.5
const CAP := 60.0
const CREW := 3.0
const BOARD := 5.0
## Seconds without a step before somebody rests alone. Until then they are still walking: a late packet stands for a tick.
const STILL := 0.25
## Seconds the bar's arrow stays after a single blow or a drink, which last one tick.
const PULSE := 0.5

## `value` after `dt` seconds of the best one of `gains` ([rate a second, up to]): never two of them, and never less than
## `value` where it is above a gain's limit already. In whole millionths, so that ten seconds of 1.5 make fifteen exactly.
static func recover(value: float, dt: float, gains: Array) -> float:
	var best := value
	for g: Array in gains:
		best = maxf(best, minf(minf(float(g[1]), FULL), value + float(g[0]) * dt))
	return maxf(value, snappedf(best, 1e-6)) if best > value else value

static func shaken(value: float) -> bool:
	return value < SHAKEN_BELOW

## A found carton, drunk from the hand (only while this bar is on): it takes DRINK_SECONDS, then gives JUICE back (up
## to FULL), fills the stamina tank, and in the Playroom gives JUICE_HEALTH health. Nothing else.
const JUICE := 50.0
const DRINK_SECONDS := 1.0
const JUICE_HEALTH := 40.0

static func drink(value: float) -> float:
	return minf(FULL, value + JUICE)
