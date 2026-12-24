# RX4, measured: does the stopped engine at the end of the Reactor's turbine hall make a safe place? One player keeps
# within ZONE metres of it and dodges `bodies` standing bodies that hunt them by the game's own rules
# (sim/station_floor.gd), with the engine only drawn (as before) and with it solid. The player knows where every body is
# and five times a second plays out every way over one or two places about the engine against bodies that run straight
# at them, and takes the one that ends furthest from being caught, walking while they are far and sprinting (on a real
# tank) when one is near: a far better player than a frightened one. It starts in front of the engine. The bodies start on the player's heels, two ways: "never lose them" (each knows where the player is all
# the while, as if they never stopped making noise: only the way round the engine counts), and "by their senses" (they
# may lose the player, who is then shaken off: no body hunting or making for them for SHAKEN seconds, which is what
# standing still in the dark does with or without the engine, and is counted apart). The engine stands against the hall's end wall: the way is a U about it, never a ring. Headless:
#   "$GODOT" --headless --path godot --script res://tools/engine_circle.gd -- seeds=60 [bodies=1,2,4] [set=reactor.run_speed:3.4]
extends SceneTree

const SR = preload("res://sim/station_floor.gd")
const Station = preload("res://sim/station.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Stamina = preload("res://sim/stamina.gd")
const Settings = preload("res://sim/settings.gd")
const Rng = preload("res://sim/rng.gd")

const DT := 0.05
const LIMIT := 60.0
const SHAKEN := 8.0
## The player stays this near the engine, and the bodies start this far from them.
const ZONE := 3.0
const RADIUS := 0.3
const NEAR := 4.0
## How far ahead it plays a way out, and in what steps.
const AHEAD := 3.2
const STEP := 0.16

func _init() -> void:
	var seeds := 60
	var counts: Array[int] = [1, 2, 4]
	var given := {}
	for raw in OS.get_cmdline_user_args():
		var a := raw.trim_prefix("--")
		var val := a.get_slice("=", 1)
		match a.get_slice("=", 0):
			"seeds": seeds = int(val)
			"bodies":
				counts.clear()
				for v in val.split(","):
					counts.append(int(v))
			"set":
				for kv in val.split(","):
					given[StringName(kv.get_slice(":", 0))] = float(kv.get_slice(":", 1))
	print("seeds %d, zone %.1f m, limit %.0f s, settings %s" % [seeds, ZONE, LIMIT, given])
	for senses: bool in [false, true]:
		print("the bodies %s:" % ("go by their senses" if senses else "never lose them"))
		for n in counts:
			for solid: bool in [false, true]:
				var times: Array[float] = []
				var over := 0
				var free := 0
				var shaken := 0
				for i in seeds:
					var t := circle("circle-%d" % i, n, solid, given, senses)
					if t < 0.0:
						shaken += 1
						continue
					times.append(t)
					over += 1 if t > 30.0 else 0
					free += 1 if t >= LIMIT else 0
				times.sort()
				var k := times.size()
				if k == 0:
					print("  %d bodies, engine %s: shaken off in all" % [n, "solid" if solid else "drawn"])
					continue
				print("  %d bodies, engine %s: caught after median %.1f s, middle half %.1f to %.1f, longest %.1f; over 30 s: %d of %d; not caught in %.0f s: %d; shaken off: %d of %d" % [
					n, "solid" if solid else "drawn", times[k / 2], times[k / 4], times[k * 3 / 4], times[k - 1], over, k, LIMIT, free, shaken, seeds])
	quit(0)

## Whether the straight way between two points keeps clear of the box `b` (a player's radius already added).
static func clear(b: Rect2, p: Vector2, q: Vector2) -> bool:
	if not b.has_area():
		return true
	# The stretch of the way inside the box's span on each axis (the box's edge itself is clear).
	var t0 := 0.0
	var t1 := 1.0
	for k in 2:
		var d := q[k] - p[k]
		if absf(d) < 1e-9:
			if p[k] <= b.position[k] or p[k] >= b.end[k]:
				return true
			continue
		var u := (b.position[k] - p[k]) / d
		var v := (b.end[k] - p[k]) / d
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
	return t0 >= t1

## The way from p to q round the box: its points after p.
static func way(b: Rect2, p: Vector2, q: Vector2) -> Array[Vector2]:
	if clear(b, p, q):
		return [q] as Array[Vector2]
	var sw := Vector2(b.position.x - 0.02, b.end.y + 0.02)
	var se := Vector2(b.end.x + 0.02, b.end.y + 0.02)
	var best: Array[Vector2] = [sw, se, q]
	if p.x >= b.get_center().x:
		best = [se, sw, q]
	for c: Vector2 in [sw, se]:
		if clear(b, p, c) and clear(b, c, q):
			best = [c, q]
	return best

static func length(p: Vector2, points: Array[Vector2]) -> float:
	var d := 0.0
	var at := p
	for c in points:
		d += at.distance_to(c)
		at = c
	return d

## Seconds until the player is caught (LIMIT: not in that time; -1: they shook the bodies off).
static func circle(seed: String, n: int, solid: bool, given: Dictionary, senses: bool) -> float:
	var plan := Station.generate_station(seed, 7)
	var hall: Rect2 = plan.station["hall"]
	var real := Station.engine_box(plan)
	var box := real.grow(RADIUS) if solid else Rect2()
	var solids := Station.with_engine(plan, null) if solid else null
	var r := Rng.make_rng("circle:%s" % seed)
	var tuning := Settings.make(given)
	var st := SR.make(plan)
	st.seek_fix = true
	st.engine_solid = solid
	st.power = SR.Power.EMERGENCY
	st.awake = 200.0
	st.bodies.resize(n)
	for b in st.bodies:
		b.phase = "zombie_run"
		b.body = Move.Body.make(hall.position.x + 1.0 + r.next() * 8.0, real.end.y + 4.0 + r.next() * 3.0, 0, 0.0)
	var side := -1.0 if r.chance(0.5) else 1.0
	var me := Move.Body.make(real.get_center().x + side * 1.0, real.end.y + 0.8, 0, 0.0)
	for b in st.bodies:
		b.mode = "seek"
		SR._begin_seek(st, b, Vector2(me.x, me.z), tuning)
	var quiet := 0.0
	var tank := Stamina.fresh_stamina()
	# The places the player may make for: both bays, the corners and a row in front.
	var hallin := hall.grow(-0.4)
	var spots: Array[Vector2] = []
	for sx: float in [-1.0, 1.0]:
		var out := real.get_center().x + sx * (real.size.x * 0.5 + 0.4)
		spots.append_array([Vector2(out, real.position.y + 0.5), Vector2(out, real.end.y - 0.6), Vector2(out, real.end.y + 0.4),
			Vector2(real.get_center().x + sx * (real.size.x * 0.5 + 1.8), real.end.y + 0.4), Vector2(real.get_center().x + sx * ZONE, real.end.y + ZONE),
			Vector2(real.get_center().x + sx * (real.size.x * 0.5 + 1.8), real.position.y + 0.8)] as Array[Vector2])
	spots.append(Vector2(real.get_center().x, real.end.y + 0.4))
	spots.append(Vector2(real.get_center().x, real.end.y + ZONE))
	for i in spots.size():
		spots[i] = spots[i].clamp(hallin.position, hallin.end)
	var run := SR.pursuit_speed(1, tuning)
	var goal := Vector2(me.x, me.z)
	var events: Array[Dictionary] = []
	var t := 0.0
	var tick := 0
	while t < LIMIT:
		var here := Vector2(me.x, me.z)
		var near := INF
		for b in st.bodies:
			near = minf(near, length(here, way(box, here, Vector2(b.body.x, b.body.z))))
		var sprint := near < NEAR
		var gait := Stamina.gait_for(tank, sprint, false, true, INF)
		var speed := Stamina.speed_for(gait)
		if tick % 4 == 0:
			var best := -INF
			for q in spots:
				var first := way(box, here, q)
				for q2 in spots:
					var points := first.duplicate()
					points.append_array(way(box, q, q2))
					var score := _play(box, st, here, points, speed, run)
					if score > best + 1e-9:
						best = score
						goal = q if here.distance_to(q) > 0.15 else q2
		var to := way(box, here, goal)[0]
		var d := here.distance_to(to)
		var from := me
		if d > 1e-6:
			var step := minf(d, speed * DT)
			me = Move.move_with_collision(plan, me, (to.x - here.x) / d * step, (to.y - here.y) / d * step, RADIUS, solids)
		tank = Stamina.step_stamina(tank, gait, Vector2(me.x - from.x, me.z - from.z).length() / DT, DT)
		var crew: Array[SR.Crew] = [SR.Crew.make("p", me, &"ok", gait, false, true)]
		if not senses:
			for b in st.bodies:
				if b.mode != "hunt":
					b.mode = "seek"
					SR._begin_seek(st, b, Vector2(me.x, me.z), tuning)
		t += DT
		tick += 1
		if not SR.step(st, crew, t, DT, tuning, events).is_empty():
			return t
		events.clear()
		var after := false
		for b in st.bodies:
			after = after or b.mode == "hunt" or b.mode == "seek"
		quiet = 0.0 if after else quiet + DT
		if quiet >= SHAKEN:
			return -1.0
	return LIMIT

## A way played out: the seconds until a body is within reach, or AHEAD and a little for how far off they are then.
static func _play(box: Rect2, st: SR.StationFloor, here: Vector2, points: Array[Vector2], speed: float, run: float) -> float:
	var at := here
	var next := 0
	var them: Array[Vector2] = []
	for b in st.bodies:
		them.append(Vector2(b.body.x, b.body.z))
	var t := 0.0
	var near := INF
	while t < AHEAD:
		var left := speed * STEP
		while next < points.size() and left > 0.0:
			var d := at.distance_to(points[next])
			if d <= left:
				at = points[next]
				next += 1
				left -= d
			else:
				at = at.move_toward(points[next], left)
				left = 0.0
		near = INF
		for i in them.size():
			var to := way(box, them[i], at)[0]
			them[i] = them[i].move_toward(to, (SR.LUNGE_SPEED if them[i].distance_to(at) < SR.LUNGE_RANGE else run) * STEP)
			near = minf(near, them[i].distance_to(at))
		t += STEP
		if near < SR.REACH + 0.1:
			return t
	return AHEAD + minf(near, 6.0)
