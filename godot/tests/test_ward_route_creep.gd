# PLAY3: tools/play_late.mjs walks its Ward routes (client/ward/route.gd) CREEPING near an open drop (the waypoints
# Route.near_drop marks, main.gd `wardroute`'s fourth number) and walking elsewhere. With the edges open a route runs
# along open lips, and the script steers its walker only once a poll, which under load can be half a second. In build
# 44's playthrough Hal, walking out of the call button's house (house 2, seed 183025961), fell from its upper storey to
# its ground floor and was down. This replays his way out on the Ward's walk model, steered every 0.33-0.75 s as a
# loaded poll does: walking all the way falls off a lip in some of the walks (so the check is not vacuous), the
# script's way (creeping from the waypoint before a marked one to the fourth after it) in none, and it gets to the end.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Route = preload("res://client/ward/route.gd")
const Footing = preload("res://sim/ward/footing.gd")

const OPTIONS := {"version": 2, "spread": 1.1, "rise": 1.5, "lift_clear": true, "homes": 1, "stairs": 1}
## Where Hal called the car from in the playthrough (the host's row for the press).
const CALL_SPOT := Vector3(-16.79, 0.85, -17.40)
const WALKS := 12

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## As tools/play_late.mjs follow(): EDGE_BEHIND and EDGE_AHEAD waypoints round a marked one are crept.
const EDGE_BEHIND := 1
const EDGE_AHEAD := 4

## The script's follow(): pass a waypoint within 0.2 m or once nearer the next; face the current one at each poll and
## hold that heading (and gait) until the next poll. `edges`: per waypoint, whether it is marked near a drop; empty:
## walk all the way. "" when it got to the end, else what happened.
static func _walk(w: Ward, route: Array, seed_: int, edges: Array) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var careful := false
	var p: Vector3 = route[0]
	var i := 0
	var dir := Vector2.ZERO
	var next_poll := 0
	for frame in 60 * 300:
		if frame >= next_poll:
			while i < route.size() - 1 and (_flat(p, route[i]) < 0.2 or _flat(p, route[i + 1]) < _flat(route[i], route[i + 1])):
				i += 1
			var wp: Vector3 = route[i]
			if i == route.size() - 1 and _flat(p, wp) < 0.3:
				return ""
			dir = Vector2(wp.x - p.x, wp.z - p.z).normalized()
			careful = false
			for j in range(maxi(0, i - EDGE_BEHIND), mini(edges.size(), i + EDGE_AHEAD + 1)):
				careful = careful or bool(edges[j])
			next_poll = frame + rng.randi_range(20, 45)
		var r := w.walk_lip(p, dir * (1.2 if careful else 1.5) / 60.0, careful)
		if (r[0] as Vector3).y < p.y - Footing.MAX_STEP_UP - 1e-6:
			return "fell at step %d of %d (%s to %s)" % [i, route.size(), str(r[1]), str(r[0])]
		p = r[0]
	return "out of time at step %d" % i

func test_a_creeping_route_walker_never_steps_off_a_lip(t: T) -> void:
	var w := Ward.new(183025961, OPTIONS)
	w.phase = &"away"
	w.bridge_lowered = false
	var door := w.lift_door()
	var route := Route.find(w, CALL_SPOT, Vector2(door.x - 0.3, door.z + 2.2), 0.45, 40000)
	t.check(route.size() > 100, "Hal's way out of the call button's house is found (%d steps)" % route.size())
	if route.size() <= 100:
		return
	var edges: Array = []
	for q: Vector3 in route:
		edges.append(Route.near_drop(w, q))
	var marked := edges.count(true)
	t.check(not w.open_edges, "marking the waypoints leaves the model's edges switch as it was")
	t.check(marked > 0 and marked < route.size(), "some waypoints are marked near a drop and some not (%d of %d)" % [marked, route.size()])
	w.open_edges = true
	var plain := 0
	var crept := 0
	var first := ""
	for k in WALKS:
		var a := _walk(w, route, k, [])
		if a.begins_with("fell"):
			plain += 1
		var b := _walk(w, route, k, edges)
		if b != "":
			crept += 1
			if first == "":
				first = b
	t.check(plain > 0, "not vacuous: walking, steered that late, steps off a lip in some walks (%d of %d)" % [plain, WALKS])
	t.check(crept == 0, "creeping near the marked waypoints, every walk gets out without a fall (%d of %d did not%s)" % [crept, WALKS, "" if first == "" else ": " + first])
