# TL3. The Temp's uneven walk. It clicks once per 1.2 m (sim/entity.gd), so an even pace is a beat that can be counted.
# In the stroll and in the chase its way is cut into stretches, each drawn alone from the floor's seed and its number:
# what it is (quick, slow or a stop), its pace, its length. None knows of the one before it and none makes up for it.
# How often each kind comes follows from the pace he keeps: quick, slow and standing together are on average exactly that.
#   - Never faster than `gain` above his pace, and never past the two caps below: whoever walks away from him alone is not
#     overtaken.
#   - He never stops within CLEAR of anybody (he creeps for as much longer instead), and does not catch in a stop nor
#     after one until he has clicked (sim/lonely.gd reads pace_still).
#   - Setting off from a stand within CLEAR of somebody he keeps to his usual pace for the first click's way.
# Only the host draws. Steps null: nothing here happens.
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const Move = preload("res://sim/move.gd")
const M = preload("res://sim/jsmath.gd")

const QUICK := 0
const SLOW := 1
const STOP := 2

## The fastest a stretch may be, whatever the host adds (m/s): alone below a walk, in a crew below a sprint.
const TOP_ALONE := 2.98
const TOP_CREW := 4.95
## Quick stretches: this much of the room above his pace is drawn, the rest always used.
const BAND := 0.15
## Slow ones, in parts of his pace: least, most, and how much the draw leans to the least (Vector3, as the lengths).
const CREEP := Vector3(0.3, 0.8, 1.5)
## The seconds of each kind.
const LENGTH: Array[Vector3] = [Vector3(0.15, 1.0, 2.0), Vector3(0.15, 0.9, 5.0), Vector3(0.2, 0.9, 4.0)]
## The part of his time he stands, and how much of what the quick stretches gain it may cost at most.
const STANDS := 0.03
const STANDS_COST := 0.4
## Metres round anybody in which he neither stops nor sets off at a run: a click's way and his reach, and a little more.
const CLEAR := 3.0
const EPS := 1e-9

## What a tick needs to know: the floor's key (Run.burst_key) and the host's setting, as a part of his pace.
class Steps:
	var key: String
	var gain: float

	static func make(key_: String, gain_: float) -> Steps:
		var s := Steps.new()
		s.key = key_
		s.gain = gain_
		return s

## How much faster than `base` he may go.
static func room(base: float, gain: float, solo: bool) -> float:
	return minf(base * gain, maxf(0.0, (TOP_ALONE if solo else TOP_CREW) - base))

static func _mean(r: Vector3) -> float:
	return r.x + (r.y - r.x) / (r.z + 1.0)

static func _draw(r: Vector3, u: float) -> float:
	return r.x + (r.y - r.x) * pow(u, r.z)

static func _roll(key: String, n: int, what: String) -> float:
	return float(hash([key, n, what]) % 10000) / 9999.0

## The part of his time each kind takes (quick, slow, stop) so that he makes `base` on average.
static func shares(base: float, up: float) -> Vector3:
	var gained := up * (1.0 - BAND / 2.0)
	var stop := minf(STANDS, STANDS_COST * gained / base)
	var slow := maxf(0.0, ((1.0 - stop) * gained - stop * base) / (base * (1.0 - _mean(CREEP)) + gained))
	return Vector3(1.0 - stop - slow, slow, stop)

static func _next(s: Entity.OrderlyState, steps: Steps, base: float, up: float, near: float) -> void:
	var n := s.pace_n
	s.pace_n += 1
	var time := shares(base, up)
	var often := Vector3(time.x / _mean(LENGTH[QUICK]), time.y / _mean(LENGTH[SLOW]), time.z / _mean(LENGTH[STOP]))
	var u := _roll(steps.key, n, "pace kind") * (often.x + often.y + often.z)
	s.pace_kind = STOP if u < often.z else (SLOW if u < often.z + often.y else QUICK)
	s.pace_at = _roll(steps.key, n, "pace")
	s.pace_left = _draw(LENGTH[s.pace_kind], _roll(steps.key, n, "pace long"))
	if s.pace_kind == SLOW:
		s.pace_at = _draw(CREEP, s.pace_at)
	elif s.pace_kind == STOP and near < CLEAR:
		s.pace_kind = SLOW
		s.pace_at = CREEP.x * (1.0 + s.pace_at)
		s.pace_left /= 1.0 - s.pace_at

## His speed over this tick, `near` metres from whoever is nearest. Takes the tick from the stretch he is in. Mutates `s`.
static func advance(s: Entity.OrderlyState, steps: Steps, base: float, solo: bool, near: float, dt: float) -> float:
	var up := room(base, steps.gain, solo)
	if up <= EPS or dt <= EPS:
		return base
	var left := dt
	var way := 0.0
	while left > EPS:
		if s.pace_left <= EPS:
			_next(s, steps, base, up, near)
		var d := minf(left, s.pace_left)
		match s.pace_kind:
			QUICK:
				way += (base + up * (1.0 - BAND * s.pace_at)) * d
			SLOW:
				way += base * s.pace_at * d
			_:
				s.pace_still = true
		s.pace_left -= d
		left -= d
	var pace := way / dt
	return minf(pace, base) if near < CLEAR and s.pace_run < Entity.TEMP_CLICK_STEP else pace

## After the tick: the way since he last stood, and whether he has clicked since his last stop. Mutates `s`.
static func settle(prev: Entity.OrderlyState, s: Entity.OrderlyState) -> void:
	s.pace_run = prev.pace_run + M.hypot2(s.body.x - prev.body.x, s.body.z - prev.body.z) if s.moving else 0.0
	var stopping := s.pace_kind == STOP and s.pace_left > EPS and (s.lonely_phase == &"approach" or s.lonely_phase == &"chase")
	if s.clicks > 0 and not stopping:
		s.pace_still = false
