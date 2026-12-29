# OR2: the Orderly's trolley heard through the air of the floor, not straight through walls and floors. Client only:
# the rules' own number (sim/entity.gd audibility, a straight line to HEAR_RANGE) is unchanged and still what every
# recorded result holds; this is what the screens play.
#
# The owner (20 Nov): "The two orderlies still have super loud breathing throughout the whole clinic level ... I can
# still hear the breathing on lower floors, instead of sound having to travel through air and not open spaces." The
# breath loops were already near and on the listener's storey only (client/sfx.gd breath_db, BREATH_FAR 8 m). What
# carried across the floor was the trolley's wheels: its squeak and roll loop, audible to 34 m in a straight line
# through any wall and through the floor between storeys, and through a wall made LOUDER (the low-pass and
# MUFFLED_DB +5 dB) while its distance took only 3 dB off (client/sfx.gd update). Low-passed through walls, the
# rolling loop reads as a heavy breath.
#
# Now: the distance is the walk through the floor's air (Floor.distances_from the listener's cell, steps x cell size,
# never less than the straight line), so a room behind a wall with the door at the far end is as far as the walk to
# it, and the other storey is as far as the stair; the other storey loses CROSS_STOREY of its gain on top, and a
# place with no walk to it is silent. The gain then falls on Sfx.trolley_db's curve.
extends RefCounted

const Entity = preload("res://sim/entity.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const M = preload("res://sim/jsmath.gd")

## The gain left on the other storey (on top of the walk by the stair).
const CROSS_STOREY := 0.25

## One walk field, from the listener's cell asked for last (the listener moves a cell in many frames).
static var _plan: Floor.FloorPlan = null
static var _from := -1
static var _field := PackedInt32Array()

## The walk in cells from the listener's cell to every cell of `plan` (-1: none), cached for the last cell asked.
static func field_from(plan: Floor.FloorPlan, cell: Floor.Pos) -> PackedInt32Array:
	var index := Floor.pos_index(plan, cell)
	if _plan != plan or _from != index:
		_plan = plan
		_from = index
		_field = Floor.distances_from(plan, cell)
	return _field

## The listener's cell for the walk: their own, or the nearest walkable one round it (in the car, on a threshold).
static func _ear_cell(plan: Floor.FloorPlan, body: Move.Body) -> Floor.Pos:
	var c := Move.cell_of(plan, body)
	if Floor.is_walkable(plan, c.level, c.x, c.y):
		return c
	for r: int in [1, 2]:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if Floor.is_walkable(plan, c.level, c.x + dx, c.y + dy):
					return Floor.Pos.make(c.level, c.x + dx, c.y + dy)
	return null

## Metres walked from the listener's cell to `source`'s (steps x cell size), or -1 for no walk.
static func air_metres(plan: Floor.FloorPlan, listener: Move.Body, source: Move.Body) -> float:
	var ear := _ear_cell(plan, listener)
	var at := _ear_cell(plan, source)
	if ear == null or at == null:
		return -1.0
	var steps := field_from(plan, ear)[Floor.pos_index(plan, at)]
	if steps < 0:
		return -1.0
	return float(steps) * float(plan.cell_size)

## The rules' audibility of a moving Orderly, through the air (see the header). A body that clicks (the Temp) is
## left as the rules give it.
static func audibility(plan: Floor.FloorPlan, state: Entity.OrderlyState, listener: Move.Body, eye: float) -> Entity.Audibility:
	var a := Entity.audibility(plan, state, listener, eye)
	var k := Entity.kind_of(state)
	if a.gain <= 0.0 or k.clicks() or state.relocated:
		return a
	var walk := air_metres(plan, listener, state.body)
	if walk < 0.0:
		return Entity.Audibility.make(0.0, false)
	# Never nearer than the rules' own straight line, from the wheels to the ear.
	var ear := Sight.eye_point(listener, eye)
	var b := state.body
	var d := maxf(walk, M.hypot3(b.x - ear.x, b.y + k.sound_height - ear.y, b.z - ear.z))
	if d >= k.hear_range:
		return Entity.Audibility.make(0.0, false)
	var g := M.pow_js(1.0 - d / k.hear_range, 2.0)
	var other := listener.level != state.body.level
	if other:
		g *= CROSS_STOREY
	# Never louder than the rules' own number (its muffling through a wall stays).
	return Entity.Audibility.make(minf(g * (Entity.MUFFLED_GAIN if a.muffled else 1.0), a.gain), a.muffled or other)

# --- Standing still (HEAR1, HEAR2) -----------------------------------------------------------------------------
# A trolley that stands makes no cue as it comes, so the one creak it has for each listener before they first see it
# (client/trolley_sound.gd stand()) goes by where the listener is: near it by the way, or with the line to it open or
# about to open.

## The creak falls once the way on foot is no longer than this, on the same storey (metres).
const STAND_M := 14.0
## Or, on the same storey and no further off than this in a straight line, once a line to its figure is open, or will be
## SIGHT_AHEAD_M further on the way the listener is moving. From further off nobody makes it out in the dark: such a sight
## is no first one, and spends no creak.
const SIGHT_M := 24.0
const SIGHT_AHEAD_M := 3.0
const CRACK_M := 0.15

static var _stander: Entity.OrderlyState = null

## How an Orderly drawn standing at `body` is to this listener: {walk (on foot; INF: another storey, no way, or far off),
## sight (within SIGHT_M a line is open or about to be, along `way`: a direction, or zero), apart (another storey, or beyond
## SIGHT_M), gain and muffled (how its trolley would sound: round the corners by the way, as when it rolls; for a sight along
## the straight line), line (the straight line in metres; INF on another storey)}. The sight takes many times what the rest does: only with `look`.
static func standing(plan: Floor.FloorPlan, body: Move.Body, listener: Move.Body, eye: float, way := Vector2.ZERO, look := true) -> Dictionary:
	var straight := M.hypot2(body.x - listener.x, body.z - listener.z)
	var out := {"walk": INF, "sight": false, "apart": body.level != listener.level or straight > SIGHT_M, "gain": 0.0, "muffled": false, "line": straight if body.level == listener.level else INF}
	if out.apart:
		return out
	# The way is never much shorter than the straight line: the walk field is made only near it.
	if straight <= STAND_M + 3.0 * plan.cell_size:
		var walk := air_metres(plan, listener, body)
		if walk >= 0.0:
			out.walk = walk
	var near: bool = out.walk <= STAND_M
	out.sight = look and not near and sight_coming(plan, body, listener, eye, way)
	if near or out.sight:
		if _stander == null:
			_stander = Entity.OrderlyState.new()
			_stander.kind = Entity.orderly_body()
			_stander.moving = true
		_stander.body = body
		var a := audibility(plan, _stander, listener, eye) if near else Entity.audibility(plan, _stander, listener, eye)
		out.gain = a.gain
		out.muffled = a.muffled
	return out

## Whether anything of its figure is in the open to the listener's eyes, whichever way they look.
static func in_the_open(plan: Floor.FloorPlan, body: Move.Body, listener: Move.Body, eye: float) -> bool:
	var ear := Sight.eye_point(listener, eye)
	for p in Sight.figure_points(body, ear.x, ear.z, Entity.ORDERLY_HEIGHT, Entity.ORDERLY_RADIUS):
		if Sight.has_line_of_sight(plan, ear, p):
			return true
	return false

## The same, but not for a line through the crack between two walls that meet at a corner: the rules let one through in the
## viewer's favour (sim/sight.gd CORNER_SLACK), but nobody sees through it, and a step to either side it is gone.
static func _open_to(plan: Floor.FloorPlan, body: Move.Body, listener: Move.Body, eye: float) -> bool:
	if not in_the_open(plan, body, listener, eye):
		return false
	var across := Vector2(body.x - listener.x, body.z - listener.z).normalized().orthogonal() * CRACK_M
	for side: float in [1.0, -1.0]:
		if in_the_open(plan, body, Move.Body.make(listener.x + across.x * side, listener.z + across.y * side, listener.level, listener.y), eye):
			return true
	return false

## Whether it is in the open now, or will be within SIGHT_AHEAD_M along `way`: only where the listener can walk to, with
## nothing between them and that place (no look through a wall into the next hall).
static func sight_coming(plan: Floor.FloorPlan, body: Move.Body, listener: Move.Body, eye: float, way: Vector2) -> bool:
	if _open_to(plan, body, listener, eye):
		return true
	if way == Vector2.ZERO:
		return false
	var ear := Sight.eye_point(listener, eye)
	for i in int(SIGHT_AHEAD_M):
		var on := Move.Body.make(listener.x + way.x * (i + 1.0), listener.z + way.y * (i + 1.0), listener.level, listener.y)
		var c := Move.cell_of(plan, on)
		if not Floor.is_walkable(plan, c.level, c.x, c.y) or not Sight.has_line_of_sight(plan, ear, Sight.eye_point(on, eye)):
			return false
		if _open_to(plan, body, on, eye):
			return true
	return false

## `sq` (what the wheels are given each frame) with "seen" (a first sight of it: within SIGHT_M), "far" (it is looked at in
## the open from beyond that) and, while it stands and may still creak, "stand". `o`: {mode, moving, seeing, taken} of this
## Orderly on this screen. Held by somebody else's look, or by a look of one's own that shows nothing of it, it stands too.
static func with_stand(sq: Dictionary, wheels: RefCounted, plan: Floor.FloorPlan, pose: Variant, o: Dictionary, listener: Move.Body, eye: float) -> Dictionary:
	if plan == null or pose == null or listener == null or not wheels.call(&"can_creak"):
		return sq
	var out := sq.duplicate()
	var way: Vector2 = wheels.call(&"heading", listener.x, listener.z)
	var at: Dictionary = pose
	var body := Move.Body.make(float(at["x"]), float(at["z"]), int(at["level"]), float(at["y"]))
	# The rules' sight is generous (a figure twice as wide as it is: sim/entity.gd SEEN_RADIUS) and holds it before anything
	# of it shows; only a real sight is a first one.
	var looked := bool(o.get("seeing", false)) and body.level == listener.level and in_the_open(plan, body, listener, eye)
	var near := M.hypot2(body.x - listener.x, body.z - listener.z) <= SIGHT_M
	out["seen"] = looked and near
	out["close"] = looked and M.hypot2(body.x - listener.x, body.z - listener.z) <= STAND_M
	out["far"] = looked and not near
	if not bool(o.get("moving", false)) and not bool(o.get("taken", false)) and not str(o.get("mode", "")) in ["windUp", "bending"]:
		out["stand"] = standing(plan, body, listener, eye, way, looked or bool(wheels.call(&"may_look")))
	return out

# --- About to come into sight (OA1) -----------------------------------------------------------------------------
# The trolley is quiet for long stretches (client/trolley_sound.gd), so a cue has to fall before its Orderly can first
# be seen. The screen has the floor and both places, so it can tell: a few cells on along the shortest way to the
# listener, would anything of the figure be in the open? It says so whichever way the listener is looking.

const Me = preload("res://client/air_sound.gd")
## So many cells on (8 m: 2.2 s at the Orderly's 3.7 m/s).
const AHEAD_CELLS := 4

static func sight_ahead(plan: Floor.FloorPlan, state: Entity.OrderlyState, listener: Move.Body, eye: float) -> bool:
	var ear := _ear_cell(plan, listener)
	var at := _ear_cell(plan, state.body)
	if ear == null or at == null:
		return false
	var field := field_from(plan, ear)
	var left := field[Floor.pos_index(plan, at)]
	var ring: Array[Floor.Pos] = [at]
	var there := state.copy()
	there.moving = true
	for i in mini(AHEAD_CELLS, left):
		left -= 1
		# Every cell a shortest way could take next: it may pick any of them.
		var next: Array[Floor.Pos] = []
		var seen := {}
		for c in ring:
			for n in Floor.neighbours(plan, c):
				var index := Floor.pos_index(plan, n)
				if field[index] != left or seen.has(index):
					continue
				seen[index] = true
				next.append(n)
				there.body = Move.body_at_cell(plan, n)
				var a := Entity.audibility(plan, there, listener, eye)
				if a.gain > 0.0 and not a.muffled:
					return true
		ring = next
	return false

## sight_ahead() for one Orderly, worked out again only when it or the listener is on another cell.
class Ahead extends RefCounted:
	var _plan: Floor.FloorPlan = null
	var _cells := Vector2i(-1, -1)
	var _is := false

	func look(plan: Floor.FloorPlan, state: Entity.OrderlyState, listener: Move.Body, eye: float) -> bool:
		var cells := Vector2i(Floor.pos_index(plan, Move.cell_of(plan, state.body)), Floor.pos_index(plan, Move.cell_of(plan, listener)))
		if plan != _plan or cells != _cells:
			_plan = plan
			_cells = cells
			_is = Me.sight_ahead(plan, state, listener, eye)
		return _is
