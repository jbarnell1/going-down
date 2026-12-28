# Somebody who fits the missing piece (MP1; sim/dangers/track_gap.gd), one tick at a time. Not a test file: tests/prop_track_gap.gd
# and tests/bed_worker.gd use it. It walks as every bot of these tests does. As it stands it knows the way; with `searches` it
# knows only what it has seen and heard since it left the lift: that is how long a crew needs who was never on the floor.
#   What it sees: open floor FLOOR_SEEN metres off, the toy with the gap and the elbow SEES metres, with nothing between.
#   What it hears: the gap's rattle (GAP_HEARD metres of way off), the piece's on the floor (LIES_HEARD, or as near through the floor) and the flap's clap (HEARS), and only at the moments the screen makes
#   them (tests/test_track_gap_view.gd holds both distances against how loud they are there): from about where the screen lets it be
#   heard (client/dangers/way_heard.gd), never how far, and never on which storey.
extends "res://tests/bed_worker.gd"

const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const Rng = preload("res://sim/rng.gd")
const Way = preload("res://client/dangers/way_heard.gd")

const FLOOR_SEEN := 20.0
const SEES := 14.0
const HEARS := 70.0
const GAP_HEARD := 45.0
const LIES_HEARD := 70.0
## How often the screen makes each (client/dangers/track_gap_view.gd CLAP_EVERY, RATTLE_EVERY).
const CLAP_EVERY := 7.0
const RATTLE_EVERY := 6.0
## How far it is out about where a sound came from, and how wide it looks for a way there (degrees).
const DEAF := 12.0
const SIDE := 15.0
## It stands and looks about this long wherever it wanted to go.
const LOOKS := 0.5

var searches := false
var rng: Rng = null
var _seen := {}
## It goes where a sound called it, and how long it has stood there since.
var _led := false
var _waits := 0.0
## Which way the last call was, and how far it went for it.
var _way := 0.0
var _far := FLOOR_SEEN
var _toy := false
var _elbow := false
var _look := 0.0
var _goal: Floor.Pos = null
var _next := 0.0
var _rattle := -1
var _clap: Array = []
## When it first saw the toy, when it took the elbow (run time).
var marks := {}

func fit(s: Run.RunState, from: Move.Body, dt: float) -> bool:
	body = from
	press = -1
	var held := use
	use = false
	var parts := Gap.parts_of(s.dangers.records)
	if parts.is_empty() or str(parts["gap"]["state"]) == "whole":
		return false
	pace = Stamina.WALK_SPEED if pace == PACE else pace
	if searches:
		_notice(s, parts)
	if str(parts["elbow"]["state"]) == "carried" and Gap.carried_by(parts["elbow"], me):
		marks.get_or_add("took", s.t)
	_piece(s, parts, dt, held)
	return true

func _knows(what: String, parts: Dictionary) -> bool:
	return (_toy if what == "toy" else _elbow) if searches else super._knows(what, parts)

# --- not knowing the floor ----------------------------------------------------------------------------------------

func _clear(s: Run.RunState, at: Vector3, level: int, far: float) -> bool:
	return body.level == level and Vector2(at.x - body.x, at.z - body.z).length() <= far \
		and Sight.has_line_of_sight(s.plan, Sight.Point3.make(body.x, body.y + 1.65, body.z, level), Sight.Point3.make(at.x, at.y, at.z, level))

func _notice(s: Run.RunState, parts: Dictionary) -> void:
	if s.t < _next:
		return
	_next = s.t + 0.25
	var plan := s.plan
	var here := Move.cell_of(plan, body)
	var r := int(FLOOR_SEEN / plan.cell_size)
	var nc := plan.width * plan.height
	for y in range(maxi(0, here.y - r), mini(plan.height, here.y + r + 1)):
		for x in range(maxi(0, here.x - r), mini(plan.width, here.x + r + 1)):
			var c := here.level * nc + y * plan.width + x
			if not _seen.has(c) and Floor.is_walkable(plan, here.level, x, y) \
					and _clear(s, Vector3((x + 0.5) * plan.cell_size, body.y + 1.2, (y + 0.5) * plan.cell_size), here.level, FLOOR_SEEN):
				_seen[c] = true
	if not _toy and _clear(s, Toys.thing_at(parts["gap"], Toys.PIECE) + _out(parts["gap"], 0.1), int(parts["gap"]["level"]), SEES):
		_toy = true
		_led = false
		marks["toy"] = s.t
		_goal = null
	if not _elbow and str(parts["elbow"]["state"]) in ["home", "lying"] and _clear(s, Gap.aim_point(parts["elbow"], Gap.TAKE) + _out(parts["elbow"], 0.1), int(parts["elbow"]["level"]), SEES):
		_elbow = true
		_led = false
		marks["elbow"] = s.t
	# (MP1c: the piece rattles where it lies, and then the gap does not.)
	var rattle := floori(s.t / RATTLE_EVERY)
	if rattle != _rattle and Gap.calls(parts["elbow"]):
		if not _elbow:
			_hear(plan, parts["elbow"], LIES_HEARD)
	elif rattle != _rattle and not _toy and str(parts["gap"]["state"]) == "open":
		_hear(plan, parts["gap"], GAP_HEARD)
	_rattle = rattle
	var f: Dictionary = parts["flap"]
	var clap := [f["since"], floori((s.t - float(f["since"])) / CLAP_EVERY)]
	if clap != _clap and str(f["state"]) == "swing" and not _elbow:
		_hear(plan, f, HEARS)
	_clap = clap

## It knows from about where it heard it, give or take DEAF degrees, not how far that is and not on which storey: it goes as far
## that way as it can see, and listens there for the next.
func _hear(plan: Floor.FloorPlan, f: Dictionary, far: float) -> void:
	var ear := Vector3(body.x, body.y + Way.EAR, body.z)
	var at := Vector3(float(f["x"]), float(f["y"]) + 1.2, float(f["z"])) + _out(f, 0.3)
	var from := Way.heard(plan, ear, at)
	if minf(ear.distance_to(from), Way.through(ear, at) if str(f["state"]) == "lying" else INF) > far:
		return
	var yaw_ := atan2(-(from.x - ear.x), -(from.z - ear.z)) + deg_to_rad(DEAF) * (rng.next() * 2.0 - 1.0)
	_far = reach_after(_far, _way, yaw_)
	_way = yaw_
	var to := opening(plan, ear, yaw_, _far)
	if to != null:
		_led = true
		_goal = to
		_look = 0.0
		_waits = 0.0

## How far it goes that way before it listens again: as far as it sees; but if the last call sent it the other way, the opening
## is in between, and it goes half as far (and no further while it is called on along the same line).
static func reach_after(far: float, was: float, now: float) -> float:
	var turned := absf(angle_difference(was, now))
	return maxf(3.0, far * 0.5) if turned > PI / 2.0 else (far if turned < PI / 6.0 else FLOOR_SEEN)

## The furthest floor in view of an ear that way (within SIDE degrees; the nearest to it if there is none) and no further than
## `far`, on either storey.
static func opening(plan: Floor.FloorPlan, ear: Vector3, yaw: float, far: float) -> Floor.Pos:
	var best: Floor.Pos = null
	var most := -INF
	var r := int(FLOOR_SEEN / plan.cell_size)
	var cx := floori(ear.x / plan.cell_size)
	var cy := floori(ear.z / plan.cell_size)
	var on_foot := Floor.distances_from(plan, Way._cell(plan, ear))
	for level in 2:
		for y in range(maxi(0, cy - r), mini(plan.height, cy + r + 1)):
			for x in range(maxi(0, cx - r), mini(plan.width, cx + r + 1)):
				if x == cx and y == cy or not Floor.is_walkable(plan, level, x, y):
					continue
				var c := Floor.Pos.make(level, x, y)
				var b := Move.body_at_cell(plan, c)
				var at := Vector3(b.x, b.y + Way.EAR, b.z)
				var off := absf(rad_to_deg(angle_difference(yaw, atan2(-(at.x - ear.x), -(at.z - ear.z)))))
				var away := Vector2(at.x - ear.x, at.z - ear.z).length()
				var worth := away if off <= SIDE else -off
				# (Not the floor below through a hole in this one: only what it can walk up to.)
				if worth > most and away <= far and on_foot[Floor.pos_index(plan, c)] * float(plan.cell_size) <= away * 1.5 + 4.0 and Way._sees(plan, ear, at):
					most = worth
					best = c
	return best

static func _out(rec: Dictionary, by: float) -> Vector3:
	return Vector3(sin(float(rec["yaw"])), 0, cos(float(rec["yaw"]))) * by

## After a sound, where that called it; else to the nearest floor it has not seen.
func _wander(s: Run.RunState, dt: float) -> void:
	var plan := s.plan
	if _look > 0.0:
		_look -= dt
		return
	if _led:
		if _goal == null or _go(s, Move.body_at_cell(plan, _goal), "led%d" % Floor.pos_index(plan, _goal), dt):
			_waits += dt
			if _waits > CLAP_EVERY + 1.0:
				_led = false
				_goal = null
		return
	if _goal == null:
		var from := Floor.distances_from(plan, Move.cell_of(plan, body))
		var nc := plan.width * plan.height
		var best := INF
		for c in from.size():
			if from[c] < 0 or _seen.has(c):
				continue
			if from[c] < best:
				best = from[c]
				@warning_ignore("integer_division")
				_goal = Floor.Pos.make(c / nc, c % plan.width, (c % nc) / plan.width)
		if _goal == null:
			_seen = {}   # all of it seen, and still nothing: again
			return
	if _go(s, Move.body_at_cell(plan, _goal), "look%d" % Floor.pos_index(plan, _goal), dt) or _seen.has(Floor.pos_index(plan, _goal)) and Vector2((_goal.x + 0.5) * plan.cell_size - body.x, (_goal.y + 0.5) * plan.cell_size - body.z).length() < 4.0:
		_seen[Floor.pos_index(plan, _goal)] = true
		_goal = null
		_look = LOOKS
