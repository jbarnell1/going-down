# OH1: what the Orderly does while he is down over somebody he caught. It is drawn only: his body, his place, his sound and
# every rule are as they were.
#
# He breathes hard, with his whole back. His head sinks to the floor and smells its way along it, in short uneven pulls.
# A shudder goes through his shoulders. His neck is wrenched round all at once, and hangs there. And then for a long time
# nothing of him moves at all, not even the breath. Seldom, and never on a sign of the player's, the mask comes round to
# whoever he caught, and then he pushes it as near to them as he can without touching.
#
# Nothing here runs on this screen's clock. Pause, size, side and speed are each drawn on their own from the floor's seed
# and the host's own time of the catch, and laid out on the bend's clock (the pose's animTime): no beat to learn, and every
# screen shows the same at the same host time. Where they lie, and when a wall, a shut door or a drawn bed curtain is
# between, is client/bent.gd's.
extends "res://client/bent.gd"

## How high his eyes are down there, how far round to a side he comes to somebody (70 degrees from straight ahead), and how
## near they may lie for that not to count.
const EYE_Y := 0.8
const SIDE_MAX := 1.22
const UNDER_M := 0.35
## Up to here they lie right under him, from there on they do not (m).
const CLOSE_M := Vector2(0.95, 1.45)
## How far up he holds himself over somebody right under him as he comes down on them: near enough, and clear of their eyes
## (they have the picture back from the moment their own scene is over). And where he hangs once he has risen a little.
const DOWN_TO := Vector2(0.92, 1.0)
const HANGS := Vector2(1.08, 1.4)
## His breath and a shudder stop over this long as he freezes, and start again over this long.
const STOP_S := 0.5
const GO_S := 0.15

## This frame's values (step). `head`: how far it is down along the floor (0 to 1), how far to his left (radians), its tilt,
## and its nod. `to_player`: how far he is with whoever he caught, who lies at `there` in his own space (metres to his left
## and ahead). `breath` 0 to 1. `shoulders`: the shudder (up, round, over), each about -1 to 1.
var head := Vector4.ZERO
var to_player := 0.0
var there := Vector2.ZERO
## How far up he holds himself because they lie right under him (about 1; 0: not at all), how far he has risen from where he
## came down to (0 to 1), to which side he leans in it (radians, his left), whether they still lie there (1 to 0) and where,
## whatever is between, and where they fell (INF: not known).
var close := 0.0
var risen := 0.0
var lean := 0.0
var lies := 0.0
var lately: Array[Array] = []   # where they lay lately: [place, how much it counts (all of them: `lies`)]
var beneath := Vector2.ZERO
var fell := Vector2.INF
var _down_to := 1.0
var _hangs := 1.2
var _rise_at := START_S
var _room_s := 0.8
var breath := 0.0
var shoulders := Vector3.ZERO

var _seed := ""
var _stepped := [-INF, -INF]
var _head_rng := RandomNumberGenerator.new()
var _look_rng := RandomNumberGenerator.new()
var _breath_rng := RandomNumberGenerator.new()
var _shudder_rng := RandomNumberGenerator.new()
var _moves: Array[Dictionary] = []     # {kind, at, len, from, to}
var _stills: Array[Vector2] = []       # he freezes: from, until
var _looks: Array[Dictionary] = []     # {at, come, stay, go}
var _breaths: Array[Dictionary] = []   # {at, up, down, rest, deep}
var _shudders: Array[Dictionary] = []  # {at, len, size, times, ways}

func begin(seed: String, id: String, at: float) -> void:
	victim = id
	since = at
	_seed = seed
	_stepped = [-INF, -INF]
	for list: Array in [_moves, _stills, _looks, _breaths, _shudders]:
		list.clear()
	_seen.clear()
	fell = Vector2.INF
	var key := "%s:%s:bent:%d" % [seed, row, roundi(at * 1000.0)]
	_head_rng.seed = Rng.hash_seed(key + ":head")
	_look_rng.seed = Rng.hash_seed(key + ":look")
	_breath_rng.seed = Rng.hash_seed(key + ":breath")
	_shudder_rng.seed = Rng.hash_seed(key + ":shudder")
	var r := RandomNumberGenerator.new()
	r.seed = Rng.hash_seed(key + ":room")
	_down_to = r.randf_range(DOWN_TO.x, DOWN_TO.y)
	_hangs = r.randf_range(HANGS.x, HANGS.y)
	_rise_at = START_S + _mostly_short(r, 0.0, 1.6)
	_room_s = r.randf_range(0.2, 0.5) if r.randf() < 0.4 else r.randf_range(0.5, 1.6)
	lean = _side(r) * r.randf_range(0.02, 0.2)

## Takes in what the host has said up to `host_t` (`snaps`: the client's snapshots of this floor, oldest first), and lays
## this frame's values out for `t` of the bend's clock. While the pose is held still, so is all of this.
func follow(seed: String, t: float, host_t: float, now: Dictionary, snaps: Array, plan: Floor.FloorPlan) -> void:
	var caught := caught_in(now, row) if not now.is_empty() else []
	if not caught.is_empty() and (caught[0] != victim or caught[1] != since):
		begin(seed, caught[0], caught[1])
	elif since == -INF or (caught.is_empty() and seed != _seed):
		begin(seed, "", 0.0)
	if not caught.is_empty():
		for snap: Dictionary in snaps:
			if float(snap["ht"]) > host_t - SPAN_S and float(snap["ht"]) <= host_t:
				note(snap, plan)
	step(t, host_t)

## How far up he holds himself over somebody `far` from him. He comes down on them no further than that, and rises from there
## once their scene is over, sooner or later and quicker or slower: his head never goes through their eyes.
func over_them(t: float, far: float) -> float:
	return (1.0 - smoothstep(CLOSE_M.x, CLOSE_M.y, far)) * lerpf(_down_to, _hangs, rise_at(t))

func rise_at(t: float) -> float:
	return smoothstep(_rise_at, _rise_at + _room_s, t)

func step(t: float, host_t: float) -> void:
	if _stepped[0] == t and _stepped[1] <= host_t:
		return
	_stepped = [t, host_t]
	head = head_at(t)
	var awake := awake_at(t)
	breath = breath_at(t) * awake
	shoulders = shudder_at(t) * awake
	to_player = 0.0
	close = 0.0
	lies = 0.0
	lately = _places(host_t)
	risen = rise_at(t)
	var mean := Vector2.ZERO
	for lay in lately:
		lies += float(lay[1])
		mean += (lay[0] as Vector2) * float(lay[1])
	if lies > 0.0:
		beneath = mean / lies
		close = lies * over_them(t, beneath.length())
		if fell == Vector2.INF:
			fell = beneath
	var they := _lately(host_t)
	if they[0] > 0.0:
		var open := float(they[0]) / float(they[1])
		there = they[2]
		to_player = look_at_time(t) * open

# --- the draws ----------------------------------------------------------------------------------

## The next thing his head does, and the pause before it. A smell along the floor is several short moves, one after another.
func _next_move() -> void:
	var r := _head_rng
	var from := Vector4.ZERO
	var at := START_S
	if not _moves.is_empty():
		from = _moves[-1]["to"]
		at = float(_moves[-1]["at"]) + float(_moves[-1]["len"])
	var pick := r.randf()
	if pick < 0.20 and not _moves.is_empty():
		var still := Vector2(at, at + r.randf_range(4.0, 11.0))
		_stills.append(still)
		at = still.y
		pick = r.randf_range(0.20, 1.0)
	else:
		at += _mostly_short(r, 0.15, 4.5)
	if pick < 0.42:
		# He sinks to the floor, or comes up a little from it.
		var to := from
		to.x = r.randf_range(0.55, 1.0) if from.x < 0.5 else r.randf_range(0.15, 0.45)
		to.y = from.y * r.randf_range(0.2, 0.8) + r.randf_range(-0.2, 0.2)
		to.z = from.z * r.randf_range(0.0, 0.7)
		to.w = r.randf_range(-0.15, 0.15)
		_add(&"sink", at, absf(to.x - from.x) / r.randf_range(0.14, 0.7), from, to)
	elif pick < 0.74:
		for _i in r.randi_range(3, 8):
			var to := Vector4(r.randf_range(0.6, 1.0), r.randf_range(-0.6, 0.6), from.z * 0.5 + r.randf_range(-0.12, 0.12), r.randf_range(-0.25, 0.2))
			if r.randf() < 0.4:
				# A pull of breath at one spot: a little nod, hardly a step to the side.
				to.y = from.y + r.randf_range(-0.12, 0.12)
				to.w = -signf(from.w + 0.001) * r.randf_range(0.10, 0.28)
			_add(&"smell", at, maxf(absf(to.y - from.y) / (r.randf_range(0.10, 0.35) if r.randf() < 0.3 else r.randf_range(0.35, 1.5)), r.randf_range(0.16, 0.5)) + absf(to.x - from.x) * r.randf_range(0.4, 1.0), from, to)
			from = to
			at = float(_moves[-1]["at"]) + float(_moves[-1]["len"]) + _mostly_short(r, 0.0, 1.1)
	else:
		for _i in 2 if r.randf() < 0.4 else 1:
			var way := _side(r)
			if signf(from.z) == way and absf(from.z) > 0.25:
				way = -way
			var to := Vector4(maxf(0.25, from.x * r.randf_range(0.6, 1.0)), -way * r.randf_range(0.10, 0.65), way * r.randf_range(0.30, 0.85), r.randf_range(-0.45, 0.1))
			_add(&"wrench", at, r.randf_range(0.09, 0.2), from, to)
			from = to
			at = float(_moves[-1]["at"]) + float(_moves[-1]["len"]) + r.randf_range(0.12, 0.9)

func _add(kind: StringName, at: float, length: float, from: Vector4, to: Vector4) -> void:
	_moves.append({"kind": kind, "at": at, "len": length if kind == &"wrench" else maxf(length, 0.16), "from": from, "to": to})

func _moves_until(t: float) -> void:
	while _moves.is_empty() or float(_moves[-1]["at"]) + float(_moves[-1]["len"]) <= t:
		_next_move()

## Where his head is at `t`: down, side, tilt, nod.
func head_at(t: float) -> Vector4:
	_moves_until(t)
	for i in range(_moves.size() - 1, -1, -1):
		var m := _moves[i]
		if t >= float(m["at"]):
			return (m["from"] as Vector4).lerp(m["to"], smoothstep(0.0, 1.0, (t - float(m["at"])) / float(m["len"])))
	return Vector4.ZERO

## 0 while he is frozen, 1 while he is not.
func awake_at(t: float) -> float:
	_moves_until(t)
	for s in _stills:
		if t >= s.x and t < s.y + GO_S:
			return maxf(1.0 - smoothstep(0.0, STOP_S, t - s.x), smoothstep(0.0, GO_S, t - s.y))
	return 1.0

## How far he would be with whoever he caught at `t` (0 to 1), if they lie in his open view.
func look_at_time(t: float) -> float:
	var r := _look_rng
	while _looks.is_empty() or _look_end(_looks[-1]) <= t:
		var at := START_S + r.randf_range(2.5, 15.0) if _looks.is_empty() else _look_end(_looks[-1]) + r.randf_range(6.0, 28.0)
		_looks.append({"at": at, "come": r.randf_range(0.16, 0.4) if r.randf() < 0.3 else r.randf_range(1.4, 5.0), "stay": _mostly_short(r, 1.2, 9.0),
			"go": r.randf_range(0.2, 0.4) if r.randf() < 0.4 else r.randf_range(0.9, 3.0)})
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
		var at := START_S + r.randf_range(0.0, 0.5) if _breaths.is_empty() else _breath_end(_breaths[-1])
		_breaths.append({"at": at, "up": r.randf_range(0.45, 1.5), "down": r.randf_range(0.7, 2.6),
			"rest": r.randf_range(1.8, 4.0) if r.randf() < 0.12 else _mostly_short(r, 0.0, 1.2), "deep": r.randf_range(0.35, 1.0)})
	for i in range(_breaths.size() - 1, -1, -1):
		var b := _breaths[i]
		var a := t - float(b["at"])
		if a >= 0.0:
			return float(b["deep"]) * smoothstep(0.0, float(b["up"]), a) * (1.0 - smoothstep(0.0, float(b["down"]), a - float(b["up"])))
	return 0.0

static func _breath_end(b: Dictionary) -> float:
	return float(b["at"]) + float(b["up"]) + float(b["down"]) + float(b["rest"])

## The shudder in his shoulders at `t`: a run of jerks, each of its own length and way, dying away.
func shudder_at(t: float) -> Vector3:
	var r := _shudder_rng
	while _shudders.is_empty() or float(_shudders[-1]["at"]) + float(_shudders[-1]["len"]) <= t:
		var at := START_S + r.randf_range(1.0, 9.0) if _shudders.is_empty() \
			else float(_shudders[-1]["at"]) + float(_shudders[-1]["len"]) + (_mostly_short(r, 0.3, 3.0) if r.randf() < 0.25 else r.randf_range(3.0, 15.0))
		var length := _mostly_short(r, 0.3, 1.9)
		var times: Array[float] = [0.0]
		var ways: Array[Vector3] = [Vector3.ZERO]
		while times[-1] < length:
			times.append(times[-1] + r.randf_range(0.035, 0.13))
			ways.append(Vector3(r.randf_range(0.0, 1.0), r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0)))
		_shudders.append({"at": at, "len": length, "size": r.randf_range(0.35, 1.0), "times": times, "ways": ways})
	for s in _shudders:
		var a := t - float(s["at"])
		if a >= 0.0 and a < float(s["len"]):
			var i := 0
			while float(s["times"][i + 1]) <= a:
				i += 1
			var k := smoothstep(float(s["times"][i]), float(s["times"][i + 1]), a)
			return (s["ways"][i] as Vector3).lerp(s["ways"][i + 1], k) * float(s["size"]) * (1.0 - smoothstep(0.3, 1.0, a / float(s["len"])))
	return Vector3.ZERO

# --- where they lie -----------------------------------------------------------------------------

func _eye_y() -> float:
	return EYE_Y

## In his own space: metres to his left and ahead of him.
func _way(o: Dictionary, b: Move.Body) -> Vector2:
	var by := Basis(Vector3.UP, float(o["yaw"]) + PI).inverse() * Vector3(b.x - float(o["x"]), 0.0, b.z - float(o["z"]))
	return Vector2(by.x, by.z)

func _can_turn(way_to: Vector2) -> bool:
	return way_to.length() < UNDER_M or absf(atan2(way_to.x, way_to.y)) <= SIDE_MAX
