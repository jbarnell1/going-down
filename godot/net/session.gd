# What the host and the clients share: timing constants, the floor plans, the one sight test both
# sides use for "can this player see the Orderly where it is drawn", and the host-clock estimator.
# Port of src/net/session.ts.
#
# Joining a run in progress: a new player is told the seed and the whole state at once (welcome) and
# watches as a spectator; they become a player at the next elevator stop, i.e. the next time the car
# is at a landing with its doors shut and the crew inside ('arriving': the start of the run and every
# arrival after a ride). They appear in the car with an empty tape. Players named in the host's
# starting roster are players from the first tick.
#
# Leaving: a player who leaves (or whose connection drops) becomes inactive at once and stays so: the
# run keeps them in its player list (their share of a bank is still theirs), they are never hunted,
# never vote and never count against a wipe.
extends RefCounted

const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Move = preload("res://sim/move.gd")
const Stamina = preload("res://sim/stamina.gd")
const Pose = preload("res://net/pose.gd")

## Logic ticks per second on the host, and snapshots per second.
const TICK_HZ := 20
const TICK := 1.0 / TICK_HZ
## Seconds between a client's inputs (it also sends at once when it starts seeing the Orderly).
const INPUT_INTERVAL := 1.0 / 20.0
## Clients draw other players and the Orderly this far behind the newest snapshot they could have.
const INTERP_DELAY := 0.1
## Seconds of Orderly history the host keeps for put-backs (must exceed the worst round trip plus INTERP_DELAY).
const HISTORY_SECONDS := 3.0
## The host puts the Orderly back to where a client saw it only if that is within this many metres.
const PUT_BACK_MAX := 4.0
## A player's "I can see it" stops counting if no input has come for this long (seconds).
const SEEING_TIMEOUT := 1.0
## A catch whose victim has not confirmed their screen within this long is completed anyway (seconds).
const CATCH_CONFIRM_MAX := 1.5
## Fastest a player's body may move (m/s): a sprint, and only while the host's copy of their tank
## allows it; otherwise walking pace. JUMP_SLACK is the most distance (m) the allowance banks.
const MAX_PLAYER_SPEED := Stamina.SPRINT_SPEED
const JUMP_SLACK := 0.75
## Events per snapshot are capped at roughly this many bytes (at least one event is always sent).
const EVENT_BUDGET := 560
## A body's radius when the client moves its own player.
const PLAYER_RADIUS := 0.3
## A host clock that disagrees with the estimate by more than this (plus a round trip) has jumped.
const CLOCK_JUMP := 0.5

# ---------------------------------------------------------------------------------------------
# Floors.

static var _plans := {}
static var _plan_order: Array[String] = []
static var _cars := {}
## The places this machine's floors are drawn from, the same deck the host's run has (sim/places.gd):
## Clinic only until the game says otherwise. The game sets Places.FULL at start (client/main.gd,
## server/server.gd); tests leave it, or set it and put it back.
static var deck: Array[StringName] = Places.CLINIC_ONLY

## The floor plan of a depth (every machine builds the same one from the seed and the deck, through
## Places.generate, as the host's run does). Keeps the last 16. SPD3: `ready`, that very plan, if the caller has made it.
static func plan_for(seed: String, depth: int, run_deck: Array[StringName] = [], garden_dense: bool = false, ready: Floor.FloorPlan = null) -> Floor.FloorPlan:
	var floor_deck := deck if run_deck.is_empty() else run_deck
	var key := "%s/%d/%s/%d" % [seed, depth, ",".join(PackedStringArray(floor_deck)), int(garden_dense)]
	if _plans.has(key):
		return _plans[key]
	var p := ready if ready != null else Places.generate(seed, depth, floor_deck, garden_dense)
	_plans[key] = p
	_plan_order.append(key)
	if _plan_order.size() > 16:
		var first: String = _plan_order.pop_front()
		_cars.erase(_plans[first])
		_plans.erase(first)
	return p

## The car of a plan (cached per plan object).
static func car_for(plan: Floor.FloorPlan) -> Run.CarGeometry:
	if _cars.has(plan):
		return _cars[plan]
	var c := Run.car_geometry(plan)
	_cars[plan] = c
	return c

static func doors_open_in(phase: Variant) -> bool:
	return phase == "unloading" or phase == "boarding"

## T6C: whether the lift's doors are drawn open. The bell has rung and the doors are closing (sim/run.gd "The doors take
## time") while the phase is still "boarding" with the host's bellLeft at or below zero: drawn shutting from then, so
## on every screen they meet before the rules shut them (lift.close, longer than the drawn slide). With the rule off a
## snapshot never shows that, and this is doors_open_in.
static func doors_drawn_open(phase: Variant, bell_left: Variant) -> bool:
	if phase == "boarding" and bell_left != null and float(bell_left) <= 0.0:
		return false
	return doors_open_in(phase)

## T6C: the phase this player walks by. Once the doors are drawn shut (DRAWN_SHUT seconds after the bell), a player
## outside the doorway walks into shut doors, as they see them, and one inside stays in; a body already in the doorway
## keeps it open (the rules take it in at the shut). The rules' own doors stay open longer (lift.close), so nothing that
## was let through on this screen is refused by the host.
const DRAWN_SHUT := 0.9
static func walk_phase(plan: Floor.FloorPlan, phase: Variant, bell_left: Variant, body: Move.Body) -> Variant:
	if phase != "boarding" or bell_left == null or float(bell_left) > -DRAWN_SHUT or body == null:
		return phase
	if Run.in_doorway(car_for(plan), body):
		return phase
	return "riding"

## Moves the local player the way the run does (move_in_run: walls, stairs, the car's doorway while
## the doors are open). move_in_run takes a whole RunState but reads only the plan, the car, the phase and
## which furniture layout the host selected (the world's "solid" code, Protocol).
## `dangers` (DG0): the world's "dangers" block, or null: its closed doors and solids are boxes in the walk, as on the host.
## `engine` (RX4): the host says the Reactor's stopped engine is solid (engine_solid below).
static func move_local(plan: Floor.FloorPlan, phase: Variant, body: Move.Body, dx: float, dz: float, radius: float = PLAYER_RADIUS, solid: bool = false, furniture_layout: bool = false, dangers: Variant = null, engine: bool = false) -> Move.Body:
	return Run.move_in_run(walk_view(plan, phase, solid, furniture_layout, dangers, engine), body, dx, dz, radius)

## RX4: whether the host's world says the Reactor's stopped engine is solid (its "reactor" block's "engine"; absent: no).
static func engine_solid(world: Variant) -> bool:
	if not world is Dictionary:
		return false
	var block: Variant = (world as Dictionary).get("reactor")
	return block is Dictionary and (block as Dictionary).get("engine", false) == true

## The little RunState a screen walks in (move_local): the plan, the car, the phase, the furniture layout and the
## dangers block. Run.solids_in of it is the screen's walk model (tests/prop_furniture_layout.gd compares it with the host's).
static func walk_view(plan: Floor.FloorPlan, phase: Variant, solid: bool, furniture_layout: bool, dangers: Variant, engine: bool = false) -> Run.RunState:
	var view := Run.RunState.new()
	view.plan = plan
	view.car = car_for(plan)
	view.phase = StringName(phase)
	view.furniture = solid
	view.furniture_layout = furniture_layout
	view.engine_solid = engine
	if dangers is Dictionary:
		if not is_same(dangers, _danger_block):
			_danger_block = dangers
			_danger_floor = Run.DangerFx.from_block(dangers)
		view.dangers = _danger_floor
	return view

static var _danger_block: Variant = null
static var _danger_floor: RefCounted = null

## Whether a camera could be showing the Orderly drawn at `pose` (Pose.camera_sees with the plan's car).
static func camera_sees(plan: Floor.FloorPlan, cam: Pose.Camera, pose: Dictionary, doors_open: bool) -> bool:
	return Pose.camera_sees(plan, car_for(plan), cam, pose, doors_open)

# ---------------------------------------------------------------------------------------------
# The host clock, as a client estimates it.

## Round-trip samples: the client stamps each input with its own clock; the host echoes the stamp of
## the newest input it has with how long it held it, and stamps its own clock on the snapshot. The
## estimate uses the sample with the smallest round trip in a recent window; its offset error is at
## most half that round trip, whatever the asymmetry. That bound is the guard.
class HostClock:
	var _rtts := PackedFloat64Array()
	var _offsets := PackedFloat64Array()
	var _window: int

	func _init(window: int = 120) -> void:
		_window = window

	## One echo: client sent at `t0`, the host held it `hold` s and stamped `host_send`; it arrived at `t3`.
	func sample(t0: float, hold: float, host_send: float, t3: float) -> void:
		var rtt := t3 - t0 - hold
		if not (rtt >= 0.0) or not (hold >= 0.0):
			return
		var off := host_send + rtt / 2.0 - t3
		if ready() and absf(off - offset()) > 0.5 + rtt_best():
			_rtts.clear()
			_offsets.clear()
		_rtts.append(rtt)
		_offsets.append(off)
		if _rtts.size() > _window:
			_rtts.remove_at(0)
			_offsets.remove_at(0)

	func ready() -> bool:
		return _rtts.size() > 0

	func _best() -> int:
		var b := 0
		for i in range(1, _rtts.size()):
			if _rtts[i] < _rtts[b]:
				b = i
		return b

	## Host time minus local time.
	func offset() -> float:
		return _offsets[_best()] if ready() else 0.0

	## The smallest recent round trip, seconds.
	func rtt_best() -> float:
		return _rtts[_best()] if ready() else 0.5

	## How far the estimated host time can be from the real one (seconds).
	func error_bound() -> float:
		return rtt_best() / 2.0 if ready() else 0.5

	func host_time(local: float) -> float:
		return local + offset()
