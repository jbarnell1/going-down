# MOVE1: the hop (stage 1 of the movement update). Pure and deterministic: the host and every screen use the same
# numbers through these functions, so a player's own hop is predicted by the very rules the host runs.
#
# Behind the run flag `leaps` (sim/run.gd RunState.leaps, net/host_rules.gd; the game's rooms ask for it, leaps=0 removes
# it) AND the live setting move.leaps (0 or 1, default 1 since MOVE2): with either off nothing here is ever asked and
# nothing changes.
#
# The hop:
#   - Space. It rises move.hop_height metres and lasts move.hop_time seconds (a parabola).
#   - It changes nothing about where the body goes: the walk under it is the walk the player already has, at the same
#     speed, through the same walls and furniture. So a hop never gains speed and never puts anyone anywhere a walker
#     could not already stand (no perch). It is the eyes and the figure that rise, never the feet the rules read.
#   - It costs move.hop_cost in 100 of a full tank. A winded player, or one whose tank holds less than the cost,
#     cannot hop. Spending the last of the tank leaves the player winded, as sprinting dry does.
#   - Not while creeping, in a hide, down (or caught, or out), held or pinned by a danger, or already in the air.
#   - The landing is a noise as loud as a sprint step, heard by every listener by the rules a sprint step already
#     uses (sim/run.gd PlayerInput.landing; the Ward's net/host.gd row "land"), and shown on the noise meter.
extends RefCounted

const Settings = preload("res://sim/settings.gd")
const Stamina = preload("res://sim/stamina.gd")

const HOP_HEIGHT := 0.45
const HOP_TIME := 0.5
## In 100 of a full tank.
const HOP_COST := 15

## MOVE1 stage 2: how long a short fall's stumble holds the player (live setting move.stumble_time).
const STUMBLE_TIME := 0.5

static func stumble_time(tuning: Settings.Values) -> float:
	return maxf(0.0, Settings.f(tuning, &"move.stumble_time", STUMBLE_TIME))

## MOVE1 stage 2: a drop under the feet bigger than this (m, the Ward's step) is a fall a screen shows falling, at this
## gravity (m/s2).
const FALL_FROM := 0.25
const GRAVITY := 9.8

## Whether hops exist in a run with the flag `flag_on` and this tuning.
static func on(flag_on: bool, tuning: Settings.Values) -> bool:
	return flag_on and Settings.i(tuning, &"move.leaps", LEAPS_DEFAULT) == 1

## MOVE2 (the owner, 4 Dec: "turn on jumping"): the live setting move.leaps is 1 unless the host sets it to 0.
const LEAPS_DEFAULT := 1

static func height(tuning: Settings.Values) -> float:
	return maxf(0.0, Settings.f(tuning, &"move.hop_height", HOP_HEIGHT))

static func time(tuning: Settings.Values) -> float:
	return maxf(0.05, Settings.f(tuning, &"move.hop_time", HOP_TIME))

## The share of a full tank one hop costs (0 to 1).
static func cost(tuning: Settings.Values) -> float:
	return clampf(float(Settings.i(tuning, &"move.hop_cost", HOP_COST)) / 100.0, 0.0, 1.0)

## Whether a hop may start now. `creeping`: the gait asked or given is a creep. `blocked`: in a hide, down or
## otherwise not on their feet, held or pinned by a danger. `airborne`: a hop has not landed yet.
static func can_hop(st: Stamina.Stamina, creeping: bool, blocked: bool, airborne: bool, tuning: Settings.Values) -> bool:
	if creeping or blocked or airborne or st == null:
		return false
	return not st.winded and st.level >= cost(tuning) - 1e-9

## The tank after a hop.
static func spend(st: Stamina.Stamina, tuning: Settings.Values) -> Stamina.Stamina:
	var level := st.level - cost(tuning)
	var winded := st.winded
	if level <= 1e-9:
		level = 0.0
		winded = true
	return Stamina.Stamina.make(level, winded, st.tank)

## The small dip of the eyes as a hop lands (the knees taking it): metres at its deepest, and how long it lasts.
const LAND_DIP := 0.06
const LAND_DIP_TIME := 0.18

## The eyes of the player who hops, `since` seconds into it: the hop's rise, then the landing's dip (never below
## the feet's own eye by more than LAND_DIP). Others' figures use rise() alone.
static func eyes(since: float, tuning: Settings.Values) -> float:
	var d := time(tuning)
	if since >= d and since < d + LAND_DIP_TIME:
		return -LAND_DIP * sin(PI * (since - d) / LAND_DIP_TIME)
	return rise(since, tuning)

## How far the eyes and the figure are above the feet `since` seconds into a hop (0 before and after it).
static func rise(since: float, tuning: Settings.Values) -> float:
	var d := time(tuning)
	if since <= 0.0 or since >= d:
		return 0.0
	var u := since / d
	return 4.0 * height(tuning) * u * (1.0 - u)
