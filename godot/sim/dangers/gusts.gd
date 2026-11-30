# Dangers, the Hanging Ward's gusts (DG5). Every so often a wind comes through the cavern: it is heard rising for
# danger.gusts.rise seconds, then every walkway sways for danger.gusts.sway seconds. Galleries, houses and the lift's
# ramp never sway. A player on a walkway who keeps walking or running through the sway (faster than
# danger.gusts.hold_speed, after the first danger.gusts.grace seconds of it) stumbles once: held where they stand for
# danger.gusts.stumble_hold and a bang of the boards at their feet, which the Rigger hears as a noise of theirs.
# Standing still is always safe, and so is creeping (crouched), while danger.gusts.creep_safe is on.
#
# One record per Ward floor, nothing placed on any surface, nothing solid, never a push: a gust moves nobody, changes
# no surface, bridge or door, so it can never throw anyone off or strand them. Pure logic: the schedule comes from the
# kind's own generator (unit draws made once in place(), scaled by the live settings when used) and the host time the
# lift left the crew, so it is the same on every screen and in every re-run.
#
# The record's "n", sent to screens: [next rise (host time, -1 none yet), rise s, sway s, gusts so far, wind heading].
extends "res://sim/dangers/kind.gd"

const Settings = preload("res://sim/settings.gd")
const Move = preload("res://sim/move.gd")
const Footing = preload("res://sim/ward/footing.gd")
const Roam = preload("res://sim/ward/roam.gd")

## Today's values of the live settings (sim/settings.gd, section danger_gusts).
const RISE := 2.5
const SWAY := 3.0
const FIRST_MIN := 25.0
const FIRST_MAX := 45.0
const GAP_MIN := 40.0
const GAP_MAX := 70.0
const HOLD_SPEED := 0.6
const STUMBLE_HOLD := 0.8
const GRACE := 0.45
const ON := 1.0
## Whether a crouched creep crosses a sway safely (1) or stumbles like a walk (0).
const CREEP_SAFE := 1.0
## How far the bang of a stumble carries to the Rigger (metres from the house he is at). Far enough for any house of
## the Ward: a stumble is heard as a sprint's step is, wherever it is.
const LOUD := 80.0
## The heard-first floor for the rise, whatever a host sets (the 1 s rule, delay and a reaction).
const RISE_FLOOR := 1.5
## The longest a stumble may hold anyone: a second under the stillness after which a chasing Rigger rears, so a
## stumble alone never makes a fleeing player "still" (sim/ward/roam.gd CHASE_STILL).
const HOLD_CAP := Roam.CHASE_STILL - 1.0
## Unit draws made at placement: enough gaps for any clock (the first and then one per gust, cycled after).
const DRAWS := 48
## Speed is measured over this many host ticks, so a jittery input stream reads as its true pace. Only samples taken
## at or after the sway's start plus the grace count: a player who stopped within the grace is never read as moving.
const TRAIL := 5
## A stumble's hold is also kept this far under the Rigger's rear-to-grab pause (rigger.reach_pause), whatever a host
## sets: a stumble at his rear still leaves the player time to reach a door.
const UNDER_REACH := 0.5
## Feet within this height of a deck count as on it.
const DECK_RISE := 0.5

func kind_name() -> StringName:
	return &"gusts"

func states() -> Array[StringName]:
	return [&"calm", &"rising", &"swaying"]

static func _f(tuning: Settings.Values, name: String, fallback: float) -> float:
	return Settings.f(tuning, StringName("danger.gusts." + name), fallback)

## The rise and the sway as used now (the rise never under RISE_FLOOR).
static func rise_secs(tuning: Settings.Values) -> float:
	return maxf(RISE_FLOOR, _f(tuning, "rise", RISE))

static func sway_secs(tuning: Settings.Values) -> float:
	return maxf(0.5, _f(tuning, "sway", SWAY))

static func hold_secs(tuning: Settings.Values) -> float:
	var reach := Settings.f(tuning, &"rigger.reach_pause", Roam.REACH_PAUSE) - UNDER_REACH
	return clampf(_f(tuning, "stumble_hold", STUMBLE_HOLD), 0.0, maxf(0.0, minf(HOLD_CAP, reach)))

func place(p: Api.Place) -> Array[Dictionary]:
	if p.ward == null:
		return []
	var draws: Array = []
	for i in DRAWS:
		draws.append(p.rng.next())
	var heading := p.rng.next() * TAU
	# The record sits over the middle of the Ward (its view draws the whole cavern's weather from there).
	var mid := Vector2.ZERO
	var houses: Array = p.ward.layout.houses
	for site: Dictionary in houses:
		mid += Vector2(float(site.x), float(site.y))
	if not houses.is_empty():
		mid /= houses.size()
	var rec := {"x": mid.x, "y": 0.0, "z": mid.y, "level": 0, "yaw": 0.0, "state": &"calm",
		"n": [-1.0, rise_secs(p.tuning), sway_secs(p.tuning), 0, snappedf(heading, 0.001)],
		"k": {"u": draws, "away": -1.0, "next": -1.0, "i": 0, "hit": {}, "trail": {}}}
	return [rec]

## Whether a new rise may start now: gusts on, the lift away and not called to come (a gust already going finishes).
static func may_rise(k: Api.Tick) -> bool:
	if _f(k.tuning, "on", ON) < 0.5 or k.ward == null:
		return false
	if StringName(k.ward.phase) != &"away":
		return false
	if k.phase == &"coming" or k.phase == &"boarding":
		return false
	return true

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var ward: Variant = k.ward
	if ward == null:
		return
	var mem: Dictionary = rec["k"]
	var n: Array = rec["n"]
	_track(mem, k)
	var draws: Array = mem["u"]
	# The schedule starts when the lift first leaves the crew.
	if float(mem["away"]) < 0.0 and StringName(ward.phase) == &"away":
		mem["away"] = k.t
		mem["next"] = k.t + lerpf(_f(k.tuning, "first_min", FIRST_MIN), maxf(_f(k.tuning, "first_min", FIRST_MIN), _f(k.tuning, "first_max", FIRST_MAX)), float(draws[0]))
		mem["i"] = 1
	var state := StringName(rec["state"])
	var since := float(rec["since"])
	match state:
		&"calm":
			if float(mem["next"]) >= 0.0 and k.t >= float(mem["next"]) - 1e-9 and may_rise(k):
				ask.set_state(rec, &"rising")
				n[1] = rise_secs(k.tuning)
				n[2] = sway_secs(k.tuning)
		&"rising":
			if k.t - since >= float(n[1]) - 1e-9:
				ask.set_state(rec, &"swaying")
				mem["hit"] = {}
		&"swaying":
			if k.t - since >= float(n[2]) - 1e-9:
				ask.set_state(rec, &"calm")
				var i := int(mem["i"])
				var lo := _f(k.tuning, "gap_min", GAP_MIN)
				var hi := maxf(lo, _f(k.tuning, "gap_max", GAP_MAX))
				mem["next"] = k.t + lerpf(lo, hi, float(draws[i % draws.size()]))
				mem["i"] = i + 1
				n[3] = int(n[3]) + 1
			elif k.t - since >= _f(k.tuning, "grace", GRACE) - 1e-9:
				_stumbles(rec, k, ask)
	n[0] = float(mem["next"])
	rec["n"] = n

## Each player's last TRAIL + 1 flat positions, for their pace.
static func _track(mem: Dictionary, k: Api.Tick) -> void:
	var trail: Dictionary = mem["trail"]
	var seen := {}
	for w: Api.Who in k.players:
		if w.body == null:
			continue
		seen[w.id] = true
		var list: Array = trail.get(w.id, [])
		list.append([w.body.x, w.body.z, k.t])
		while list.size() > TRAIL + 1:
			list.pop_front()
		trail[w.id] = list
	for id: Variant in trail.keys():
		if not seen.has(id):
			trail.erase(id)

## A player's flat pace (m/s) over the trail's samples taken at host time `from` or later; 0 with fewer than two.
static func pace(mem: Dictionary, id: String, dt: float, from := -INF) -> float:
	var all: Array = (mem["trail"] as Dictionary).get(id, [])
	var list: Array = []
	for row: Array in all:
		if row.size() < 3 or float(row[2]) >= from - 1e-9:
			list.append(row)
	if list.size() < 2 or dt <= 0.0:
		return 0.0
	var a: Array = list[0]
	var b: Array = list[-1]
	return Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).length() / (dt * float(list.size() - 1))

func _stumbles(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var mem: Dictionary = rec["k"]
	var hit: Dictionary = mem["hit"]
	var limit := _f(k.tuning, "hold_speed", HOLD_SPEED)
	var from := float(rec["since"]) + _f(k.tuning, "grace", GRACE)
	# Nobody stumbles while the Ward's hearing is shut (the lift arrived): the noise would light a meter nobody hears.
	if StringName(k.ward.phase) != &"away" and StringName(k.ward.phase) != &"boarding":
		return
	var ids: Array[String] = []
	for w: Api.Who in k.players:
		ids.append(w.id)
	ids.sort()
	for id in ids:
		var w: Api.Who = k.who(id)
		if hit.has(id) or not can_stumble(k, w):
			continue
		if pace(mem, id, k.dt, from) <= limit:
			continue
		if w.gait == &"creep" and _f(k.tuning, "creep_safe", CREEP_SAFE) >= 0.5:
			continue
		hit[id] = true
		ask.stumble(rec, id, hold_secs(k.tuning), maxf(0.0, _f(k.tuning, "loud", LOUD)))
		ask.cue(rec, &"gust_stumble", w.body)
	mem["hit"] = hit

## Whether a player is one a sway can trip: on their feet, free, out of doors, feet on a walkway's deck.
static func can_stumble(k: Api.Tick, w: Api.Who) -> bool:
	if w == null or w.body == null or not w.up or w.down or w.out or w.hidden or w.pinned or w.aboard:
		return false
	var ward: Variant = k.ward
	if ward.webbed.has(w.id) or ward.caught.has(w.id) or ward.hidden.has(w.id):
		return false
	var feet := Vector3(w.body.x, w.body.y, w.body.z)
	if ward.roam != null and ward.roam.house_holding(feet) >= 0:
		return false
	return on_walkway(ward, feet)

## Whether feet stand on a walkway's deck (a span of the footing, or a joint between two of its spans; the drawbridge
## only while lowered). Never a gallery, a house or the lift's ramp: a span runs from one gallery's outer edge to the
## other's, and its ends are not counted past them.
static func on_walkway(ward: Variant, feet: Vector3) -> bool:
	var flat := Vector2(feet.x, feet.z)
	for span: Dictionary in ward.footing.spans:
		if span.shortcut and not ward.bridge_lowered:
			continue
		var p: Vector3 = span.from
		var q: Vector3 = span.to
		var from := Vector2(p.x, p.z)
		var to := Vector2(q.x, q.z)
		var length := from.distance_to(to)
		if length <= 0.0:
			continue
		var dir := (to - from) / length
		var along := (flat - from).dot(dir)
		var side := absf((flat - from).cross(dir))
		if along >= 0.0 and along <= length and side <= Footing.DECK_WIDTH * 0.5:
			if absf(feet.y - lerpf(p.y, q.y, along / length)) <= DECK_RISE:
				return true
		if span.joint:
			var d := (flat - to).abs()
			if d.x <= Footing.JOINT_WIDTH * 0.5 and d.y <= Footing.JOINT_WIDTH * 0.5 and absf(feet.y - q.y) <= DECK_RISE:
				return true
	return false

## The test channel's `dangerstate`: calm, rising or swaying now (a forced sway clears who was hit; a forced calm
## sets the next rise one gap ahead).
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	var mem: Dictionary = rec["k"]
	var n: Array = rec["n"]
	ask.set_state(rec, state)
	n[1] = rise_secs(k.tuning)
	n[2] = sway_secs(k.tuning)
	if state == &"swaying":
		mem["hit"] = {}
	elif state == &"calm":
		mem["next"] = k.t + _f(k.tuning, "gap_min", GAP_MIN)
	n[0] = float(mem["next"])
	rec["n"] = n
