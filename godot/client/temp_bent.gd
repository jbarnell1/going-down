# TP1: what the Temp does while he stands bent over somebody he caught: he breathes, and now and then his head moves.
# It is drawn only. His body, his place, his sound and every rule are as they were.
#
# Nothing here runs on this screen's clock. Every breath and every move is drawn from the floor's seed and the host's own
# time of the catch, and laid out on the bend's clock (the pose's animTime), so every screen shows the same at the same
# host time and one that joins late finds him in the middle of the same move. Pause, size, direction and speed are each
# drawn on their own: there is no beat to learn, and he may be still for ten seconds.
#
# Sometimes (never on a sign of the player's) his head turns to whoever he caught and stays with them. Where they lie is
# read from the snapshots, one by one: only over an open line, only on his storey and only as far round as a neck goes.
# What counts is the mean over the last SPAN_S seconds, so a wall coming between lets his head sink back instead of
# snapping, and a screen that joined SPAN_S ago agrees with the rest exactly.
#
# Where his face points is a pair of angles from straight down (radians): x to his left, y ahead of him. The third number
# is the tilt round that line.
extends "res://client/bent.gd"

## The floor where he caught them, as his face finds it, and how far round it he looks.
const SPOT := Vector2(0.0, 0.30)
const SPOT_ROUND := Vector2(0.45, 0.32)
## How far round to a side his head goes to somebody (radians from straight ahead: 70 degrees).
const SIDE_MAX := 1.22
## His eyes when bent, in his own space.
const EYES := Vector3(0.1, 1.05, 0.35)

## This frame's values (step): the face's two angles and the tilt, how far to a player it is, and the breath (0 to 1).
var face := Vector3.ZERO
var to_player := 0.0
var breath := 0.0

var _rest := Vector2.ZERO
var _head_rng := RandomNumberGenerator.new()
var _look_rng := RandomNumberGenerator.new()
var _breath_rng := RandomNumberGenerator.new()
var _moves: Array[Dictionary] = []     # {kind, at, len, from, to}
var _looks: Array[Dictionary] = []     # {at, come, stay, go}
var _breaths: Array[Dictionary] = []   # {at, up, down, rest, deep}

## A new catch: `rest` is where his face points when the bend is done and nothing has moved yet.
func begin(seed: String, id: String, at: float, rest: Vector2) -> void:
	victim = id
	since = at
	_rest = rest
	_seen.clear()
	_moves.clear()
	_looks.clear()
	_breaths.clear()
	var key := "%s:temp:bent:%d" % [seed, roundi(at * 1000.0)]
	_head_rng.seed = Rng.hash_seed(key + ":head")
	_look_rng.seed = Rng.hash_seed(key + ":look")
	_breath_rng.seed = Rng.hash_seed(key + ":breath")

## Lays this frame's values out: `t` is the bend's clock, `host_t` the host time drawn.
func step(t: float, host_t: float) -> void:
	face = head_at(t)
	breath = breath_at(t)
	to_player = 0.0
	var they := _lately(host_t)
	if they[0] > 0.0:
		to_player = look_at_time(t) * float(they[0]) / float(they[1])
		var there: Vector2 = they[2]
		face.x = lerpf(face.x, there.x, to_player)
		face.y = lerpf(face.y, there.y, to_player)

# --- the draws ----------------------------------------------------------------------------------

func _next_move() -> void:
	var r := _head_rng
	var from := Vector3(_rest.x, _rest.y, 0.0)
	var at := START_S
	if not _moves.is_empty():
		var last: Dictionary = _moves[-1]
		from = last["to"]
		at = float(last["at"]) + float(last["len"])
	at += r.randf_range(5.0, 10.0) if r.randf() < 0.12 else _mostly_short(r, 0.2, 6.0)
	var to := from
	var length := 0.0
	var pick := r.randf()
	var kind := "turn"
	if pick < 0.32:
		kind = "tilt"
		to.z = _side(r) * r.randf_range(0.10, 0.45)
		if absf(to.z - from.z) < 0.12:
			to.z = -to.z
		to.x += r.randf_range(-0.10, 0.10)
		to.y += r.randf_range(-0.10, 0.10)
		length = absf(to.z - from.z) / r.randf_range(0.15, 1.1)
	elif pick < 0.58:
		# A jerk back: most of the way to where he hung to begin with, or a start from there.
		kind = "jerk"
		var rest := Vector3(_rest.x, _rest.y, 0.0)
		to = from.lerp(rest, r.randf_range(0.35, 1.0))
		var by := to - from
		if by.length() < 0.12:
			by = Vector3(_side(r) * r.randf_range(0.08, 0.25), r.randf_range(0.05, 0.25), _side(r) * r.randf_range(0.05, 0.2))
		to = from + by.limit_length(0.55)
		length = r.randf_range(0.10, 0.22)
	else:
		for _try in 4:
			to.x = SPOT.x + r.randf_range(-SPOT_ROUND.x, SPOT_ROUND.x)
			to.y = SPOT.y + r.randf_range(-SPOT_ROUND.y, SPOT_ROUND.y)
			if from.distance_to(to) >= 0.2:
				break
		to.z = from.z * r.randf_range(0.3, 1.0)
		length = from.distance_to(to) / r.randf_range(0.12, 0.6)
	_moves.append({"kind": kind, "at": at, "len": maxf(length, 0.10 if kind == "jerk" else 0.35), "from": from, "to": to})

## Where his face points by itself at `t`, and its tilt.
func head_at(t: float) -> Vector3:
	while _moves.is_empty() or float(_moves[-1]["at"]) + float(_moves[-1]["len"]) <= t:
		_next_move()
	for i in range(_moves.size() - 1, -1, -1):
		var m := _moves[i]
		if t >= float(m["at"]):
			return (m["from"] as Vector3).lerp(m["to"], smoothstep(0.0, 1.0, (t - float(m["at"])) / float(m["len"])))
	return Vector3(_rest.x, _rest.y, 0.0)

## How far his head would be with whoever he caught at `t` (0 to 1), if they lie in his open view.
func look_at_time(t: float) -> float:
	var r := _look_rng
	while _looks.is_empty() or _look_end(_looks[-1]) <= t:
		var at := START_S + r.randf_range(0.5, 9.0) if _looks.is_empty() else _look_end(_looks[-1]) + r.randf_range(1.5, 13.0)
		_looks.append({"at": at, "come": r.randf_range(1.2, 4.5), "stay": _mostly_short(r, 1.0, 12.0),
			"go": r.randf_range(0.18, 0.35) if r.randf() < 0.3 else r.randf_range(1.0, 4.0)})
	for k in _looks:
		var a := t - float(k["at"])
		if a >= 0.0 and t < _look_end(k):
			return smoothstep(0.0, float(k["come"]), a) * (1.0 - smoothstep(0.0, float(k["go"]), a - float(k["come"]) - float(k["stay"])))
	return 0.0

static func _look_end(k: Dictionary) -> float:
	return float(k["at"]) + float(k["come"]) + float(k["stay"]) + float(k["go"])

## How full his chest is at `t`, 0 to 1.
func breath_at(t: float) -> float:
	var r := _breath_rng
	while _breaths.is_empty() or _breath_end(_breaths[-1]) <= t:
		var at := START_S + r.randf_range(0.0, 0.8) if _breaths.is_empty() else _breath_end(_breaths[-1])
		_breaths.append({"at": at, "up": r.randf_range(0.8, 2.0), "down": r.randf_range(1.2, 3.2),
			"rest": r.randf_range(2.5, 5.5) if r.randf() < 0.15 else _mostly_short(r, 0.0, 1.6), "deep": r.randf_range(0.45, 1.0)})
	for i in range(_breaths.size() - 1, -1, -1):
		var b := _breaths[i]
		var a := t - float(b["at"])
		if a >= 0.0:
			return float(b["deep"]) * smoothstep(0.0, float(b["up"]), a) * (1.0 - smoothstep(0.0, float(b["down"]), a - float(b["up"])))
	return 0.0

static func _breath_end(b: Dictionary) -> float:
	return float(b["at"]) + float(b["up"]) + float(b["down"]) + float(b["rest"])

# --- whom he caught -----------------------------------------------------------------------------

func _eye_y() -> float:
	return EYES.y

func _way(o: Dictionary, b: Move.Body) -> Vector2:
	return angles_to(o, b)

func _can_turn(way_to: Vector2) -> bool:
	return in_reach(way_to)

## His face's two angles to a player on the floor, his body staying as it is.
static func angles_to(o: Dictionary, b: Move.Body) -> Vector2:
	var root := Transform3D(Basis(Vector3.UP, float(o["yaw"]) + PI), Vector3(float(o["x"]), float(o["y"]), float(o["z"])))
	var by := root.affine_inverse() * Vector3(b.x, b.y + LYING_Y, b.z) - EYES
	var flat := Vector2(by.x, by.z)
	return flat.normalized() * atan2(flat.length(), -by.y)

## Straight below him anything goes; further off only what is not too far round to a side or behind him.
static func in_reach(to: Vector2) -> bool:
	return to.length() < 0.35 or absf(atan2(to.x, to.y)) <= SIDE_MAX
