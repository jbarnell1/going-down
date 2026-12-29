# HEAR1, HEAR2: the one creak of the Orderly's trolley while it stands (client/trolley_sound.gd stand(), client/air_sound.gd
# standing() and with_stand()): whoever walks up to a standing Orderly hears it once before they first see it, by the way
# near it or as the line to it opens. Walked on real Clinics with the real rules, from the lift to where the game puts it;
# the sight is the oracle's (tests/prop_entity.gd), not the client's own.
extends RefCounted

const T = preload("res://tests/t.gd")
const Trolley = preload("res://client/trolley_sound.gd")
const AirSound = preload("res://client/air_sound.gd")
const Plans = preload("res://tests/plans.gd")
const Bot = preload("res://sim/bot.gd")
const PropEntity = preload("res://tests/prop_entity.gd")
const Entity = preload("res://sim/entity.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Relocate = preload("res://sim/relocate.gd")
const Sfx = preload("res://client/sfx.gd")
const View = preload("res://client/orderly_view.gd")
const Ear = preload("res://tests/test_puzzle_sounds.gd")
const Clinic = preload("res://sim/clinic.gd")
const Run = preload("res://sim/run.gd")
const OrderlyFix = preload("res://sim/orderly_fix.gd")
const Second = preload("res://tests/prop_second_orderly.gd")
const Client = preload("res://net/client.gd")
const DayNet = preload("res://tests/prop_day_net.gd")
const Downs = preload("res://tests/prop_downs.gd")

const DT := 1.0 / 20.0
const WALK := 3.0
const SEEDS := {"quick": 12, "sub": 60, "full": 200}
## The reaches, written again on purpose: by the way, and for a line that is open or opens within AHEAD_M. Nothing creaks beyond.
const REACH_M := 14.0
const LINE_M := 24.0
const AHEAD_M := 3.0

## A listener who walks the cells of `way` and then on to wherever `to` stands.
class Walker extends RefCounted:
	var id := ""
	var plan: Floor.FloorPlan
	var body: Move.Body
	var yaw := 0.0
	var way: Array[Floor.Pos] = []
	var wheels: Array[Trolley] = []
	## The same ears as they were before there was a creak.
	var before: Array[Trolley] = []
	var asked := 0.0
	## For each Orderly: when it could first be seen on the walker's storey, whichever way they look, and by what way then;
	## when the walker had it in view; what was heard, {t, kind: cue, squeak or creak} (`old`: without the creak).
	var could: Array = []
	var could_walk: Array = []
	## Since when it has been on the walker's storey, and for how long it had been as it could first be seen.
	var level_with: Array = []
	var could_level: Array = []
	var seen: Array = []
	## The first possible sight from within LINE_M: when, and how far off in a straight line; and when it was looked at so.
	var could_near: Array = []
	var could_line: Array = []
	var seen_near: Array = []
	## The direction of the last step (zero: none for three frames).
	var step := Vector2.ZERO
	var stopped := 0
	var was := Vector2.INF
	var heard: Array = []
	var old: Array = []

	func go(to: Entity.OrderlyState, t: float, dt: float) -> void:
		if way.is_empty() and t >= asked:
			asked = t + 1.0
			way = Floor.find_path(plan, Move.cell_of(plan, body), Move.cell_of(plan, to.body))
			if not way.is_empty():
				way.pop_front()
		var left := WALK * dt
		while left > 0.0 and not way.is_empty():
			var c := Move.body_at_cell(plan, way[0])
			var d := Vector2(c.x - body.x, c.z - body.z)
			if d.length() > 0.01:
				yaw = atan2(-d.x, -d.y)
			if d.length() <= left:
				left -= d.length()
				body = c
				way.pop_front()
			else:
				d = d.normalized() * left
				left = 0.0
				var level := body.level if absf(body.y - c.y) < 2.0 else c.level
				body = Move.Body.make(body.x + d.x, body.z + d.y, level, Move.feet_height(plan, level, body.x + d.x, body.z + d.y))

	func view() -> Entity.PlayerView:
		return Entity.PlayerView.make(id, body, Bot.BOT_EYE, yaw, 0.0, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG, true)

	## Whether anything of a figure at `it` shows at `me`, by the oracle's line: from the feet to the head and to both sides
	## (the oracle's own question is only chest and head, in the middle), with a hand's breadth more for a line that grazes a
	## corner: the rules let such a one through.
	static func shows(p: Floor.FloorPlan, me: Move.Body, it: Move.Body) -> bool:
		var to := Vector2(it.x - me.x, it.z - me.z).normalized().orthogonal()
		for side: float in [0.0, -0.5, 0.5, -1.0, 1.0, -1.3, 1.3]:
			for h: float in [0.1, 0.5, 1.0, 1.7, 2.2, 2.6]:
				if PropEntity.oracle_los(p, me.x, me.y + Bot.BOT_EYE, me.z, it.x + to.x * side * Entity.ORDERLY_RADIUS, it.y + h, it.z + to.y * side * Entity.ORDERLY_RADIUS):
					return true
		return false

	## Whether the line to `it` is open at `me`, or opens within AHEAD_M straight on along `way` without passing a wall
	## (and a hand's breadth beside it and beyond, for a line that grazes a corner there).
	static func opens(p: Floor.FloorPlan, me: Move.Body, way: Vector2, it: Move.Body) -> bool:
		if it.level != me.level:
			return false
		for i in (int(AHEAD_M * 4.0) + 2 if way != Vector2.ZERO else 1):
			var on := Move.Body.make(me.x + way.x * i * 0.25, me.z + way.y * i * 0.25, me.level, me.y)
			var c := Move.cell_of(p, on)
			if i > 0 and not Floor.is_walkable(p, c.level, c.x, c.y):
				return false
			for side: float in [0.0, -0.15, 0.15]:
				if shows(p, Move.Body.make(on.x + way.y * side, on.z - way.x * side, on.level, on.y), it):
					return true
		return false

	## One frame of this screen's ears and eyes.
	func hear(o: Array[Entity.OrderlyState], t: float, dt: float) -> void:
		var here := Vector2(body.x, body.z)
		var gone := (here - was).normalized() if was.is_finite() else Vector2.ZERO
		stopped = 0 if gone != Vector2.ZERO else stopped + 1
		if gone != Vector2.ZERO or stopped > 3:
			step = gone
		was = here
		for k in o.size():
			var st := o[k]
			var look := Entity.seen_by(plan, st.body, [view()] as Array[Entity.PlayerView]) != null
			var a := AirSound.audibility(plan, st, body, Bot.BOT_EYE)
			var on := a.gain > 0.0 and not look and st.moving
			var pose := {"x": st.body.x, "y": st.body.y, "z": st.body.z, "level": st.body.level}
			var sq := AirSound.with_stand({"gain": a.gain if on else 0.0, "muffled": a.muffled}, wheels[k], plan, pose, {"mode": String(st.mode), "moving": st.moving, "seeing": look}, body, Bot.BOT_EYE)
			var ahead := a.muffled and on and AirSound.sight_ahead(plan, st, body, Bot.BOT_EYE)
			for w: Array in [[wheels[k], heard[k]], [before[k], old[k]]]:
				var squeaks: int = w[0].squeaks
				var cues: int = w[0].cues
				w[0].step(dt, on, float(sq.gain), st.speed, not a.muffled, ahead)
				if w[0].cues > cues:
					w[1].append({"t": t, "kind": "cue"})
				if w[0].squeaks > squeaks:
					w[1].append({"t": t, "kind": "squeak"})
			var line := here.distance_to(Vector2(st.body.x, st.body.z))
			if wheels[k].stand(dt, sq, on):
				heard[k].append({"t": t, "kind": "creak", "walk": AirSound.air_metres(plan, body, st.body), "line": line, "opens": opens(plan, body, step, st.body), "same": st.body.level == body.level, "moving": st.moving})
			if st.body.level != body.level:
				level_with[k] = INF
				continue
			level_with[k] = minf(level_with[k], t)
			if look and is_inf(seen[k]):
				seen[k] = t
			var open := PropEntity.oracle_could_see(plan, body, Bot.BOT_EYE, st.body)
			if open and line <= LINE_M:
				if is_inf(could_near[k]):
					could_near[k] = t
					could_line[k] = line
				if look and is_inf(seen_near[k]):
					seen_near[k] = t
			if is_inf(could[k]) and open:
				could[k] = t
				could_level[k] = t - level_with[k]
				could_walk[k] = AirSound.air_metres(plan, body, st.body)

	## Seconds from the start of the last sound before `t` (within `span`), or -1; `was`: as it was before the creak.
	func lead(k: int, t: float, was := false, span := 8.0) -> float:
		var out := -1.0
		for e: Dictionary in (old[k] if was else heard[k]):
			if e.kind != "squeak" and e.t < t and t - e.t <= span:
				out = maxf(out, t - e.t)
		return out

	## Whether the creak could have come in time: the first sight well inside its reach, and not from a stair's top step.
	func near_enough(k := 0) -> bool:
		return could_walk[k] <= REACH_M - 2.0 and could_level[k] >= 1.0

	## Whether the line to it opened well inside its reach, and not in a car or at a stair's top step.
	func line_opened(k := 0) -> bool:
		return is_equal_approx(could[k], could_near[k]) and could_line[k] <= LINE_M - 2.0 and could_level[k] >= 1.0

	func creaks(k := 0) -> Array:
		return heard[k].filter(func(e: Dictionary) -> bool: return e.kind == "creak")

static func _walker(p: Floor.FloorPlan, called: String, n: int, way: Array[Floor.Pos], at: Floor.Pos = null) -> Walker:
	var w := Walker.new()
	w.id = called
	w.plan = p
	w.body = Move.body_at_cell(p, at if at != null else p.landing)
	w.way = way.duplicate()
	for k in n:
		var wheels := Trolley.new()
		wheels.reset(p.seed, p.depth, k)
		w.wheels.append(wheels)
		var was := Trolley.new()
		was.reset(p.seed, p.depth, k)
		w.before.append(was)
		w.could.append(INF)
		w.could_walk.append(INF)
		w.level_with.append(INF)
		w.could_level.append(INF)
		w.seen.append(INF)
		w.could_near.append(INF)
		w.could_line.append(INF)
		w.seen_near.append(INF)
		w.heard.append([])
		w.old.append([])
	if n == 2:
		w.wheels[0].pair(w.wheels[1])
	return w

## The shortest way from the lift to where it stands, and one that comes at it from another side (or [] without one).
static func _ways(p: Floor.FloorPlan) -> Array:
	var to := p.entity_start
	var straight := Floor.find_path(p, p.landing, to)
	var from_it := Floor.distances_from(p, to)
	var on := {}
	for c in straight:
		if from_it[Floor.pos_index(p, c)] in range(3, 9):
			on[Floor.pos_index(p, c)] = true
	var best: Array[Floor.Pos] = []
	var fewest := on.size()
	for y in p.height:
		for x in p.width:
			var c := Floor.Pos.make(to.level, x, y)
			if not Floor.is_walkable(p, to.level, x, y) or not from_it[Floor.pos_index(p, c)] in [9, 10]:
				continue
			var last := Floor.find_path(p, c, to)
			var shared := 0
			for q in last:
				shared += 1 if on.has(Floor.pos_index(p, q)) else 0
			if shared < fewest:
				var first := Floor.find_path(p, p.landing, c)
				if first.is_empty() or first.any(func(q: Floor.Pos) -> bool: return from_it[Floor.pos_index(p, q)] < 7):
					continue
				fewest = shared
				last.pop_front()
				best = first + last
	return [straight, best]

## The floors as the game draws them for this seed, with the first Orderly where the game puts it (sim/run.gd _fix_starts).
static func _floor(n: int, depth := 1) -> Floor.FloorPlan:
	var called := "creak-%d" % n
	var p := Clinic.generate_clinic(called, depth, 0, 0, Clinic.skeleton_for(called, depth))
	var car := Run.car_geometry(p)
	var starts := OrderlyFix.starts(p, called, depth, PackedFloat64Array([car.rect.x0, car.rect.z0, car.rect.x1, car.rect.z1]), car.level, 1, float(OrderlyFix.DIRTY_FROM))
	if not starts.is_empty():
		p.entity_start = starts[0]
	return p

## Places on its storey 9 to 11 cells from where it stands (`steps`) with no sight of it, well apart from each other.
static func _corners(p: Floor.FloorPlan, to: Move.Body, most: int, steps := [9, 10, 11]) -> Array[Floor.Pos]:
	var from_it := Floor.distances_from(p, Move.cell_of(p, to))
	var out: Array[Floor.Pos] = []
	for y in p.height:
		for x in p.width:
			var c := Floor.Pos.make(to.level, x, y)
			if out.size() < most and Floor.is_walkable(p, to.level, x, y) and from_it[Floor.pos_index(p, c)] in steps \
				and not out.any(func(q: Floor.Pos) -> bool: return absi(q.x - x) + absi(q.y - y) < 5) \
				and not PropEntity.oracle_could_see(p, Move.body_at_cell(p, c), Bot.BOT_EYE, to):
				out.append(c)
	return out

## One listener walks `way` from `at` (null: the lift) until the first Orderly is in view from within LINE_M, and `after`
## seconds more.
static func _meet(p: Floor.FloorPlan, o: Array[Entity.OrderlyState], way: Array[Floor.Pos], at: Floor.Pos = null, after := 0.0, secs := 110.0) -> Walker:
	var w := _walker(p, "me", o.size(), way, at)
	var t := 0.0
	var end := secs
	while t < end:
		t += DT
		w.go(o[0], t, DT)
		for k in o.size():
			o[k] = Entity.step_entity(p, o[k], [w.view()] as Array[Entity.PlayerView], DT).state
		w.hear(o, t, DT)
		if o.any(func(st: Entity.OrderlyState) -> bool: return st.mode in [&"windUp", &"dormant"]):
			break
		if end == secs and not is_inf(w.seen_near.min()):
			end = minf(secs, t + after)
	return w

static func _median(v: Array) -> float:
	v.sort()
	return v[v.size() / 2] if not v.is_empty() else -1.0

## Every creak of a walk: near by the way or with the line open or opening, on the same storey, of a trolley that stands,
## no later than the frame it is first looked at from within LINE_M.
static func _right(t: T, w: Walker, what: String) -> void:
	for k in w.heard.size():
		for c: Dictionary in w.creaks(k):
			t.check(c.same and (c.walk >= 0.0 and c.walk <= REACH_M or c.line <= LINE_M and c.opens), "%s: a creak from %.0f m by the way, %.1f m in a line (open, or soon: %s), on the same storey (%s)" % [what, c.walk, c.line, c.opens, c.same])
			t.check(not c.moving and c.t <= w.seen_near[k], "%s: before it is in view, and while it stands" % what)
			for e: Dictionary in w.heard[k]:
				t.check(e.kind != "squeak" or absf(e.t - c.t) >= 2.0, "%s: no squeak of the wheels beside the creak (%.2f s)" % [what, e.t - c.t])
		t.check(w.creaks(k).size() <= 1, "%s: one creak and no more (%d)" % [what, w.creaks(k).size()])

## Breaks: SIGHT_AHEAD_M 0.0; SIGHT_M 14.0.
func test_who_walks_up_to_it_hears_it_before_they_can_see_it(t: T) -> void:
	var leads := {false: [], true: []}
	var met := 0
	var walks := 0
	var opened := 0
	var opened_heard := 0
	var early := 0
	for n: int in SEEDS[t.size_key()]:
		var p := _floor(n)
		var tries: Array = []
		for way: Array[Floor.Pos] in _ways(p):
			if not way.is_empty():
				tries.append([way, null])
		var stands := Entity.create_orderly(p)
		for c in _corners(p, stands.body, 2):
			tries.append([Floor.find_path(p, c, p.entity_start), c])
		for k in tries.size():
			var from_lift: bool = tries[k][1] == null
			var w := _meet(p, [stands.copy()] as Array[Entity.OrderlyState], tries[k][0], tries[k][1])
			var what := "creak-%d, %s %d" % [n, "from the lift" if from_lift else "round a corner", k]
			_right(t, w, what)
			walks += 1
			if is_inf(w.could_near[0]):
				early += w.creaks().size()
				continue
			met += 1
			for was: bool in [false, true]:
				leads[was].append(w.lead(0, w.could_near[0], was))
			if w.near_enough():
				t.check(w.lead(0, w.could[0]) >= 0.5, "%s: it is heard before it could be seen (%.2f s)" % [what, w.lead(0, w.could[0])])
			elif w.line_opened():
				opened += 1
				opened_heard += 1 if w.lead(0, w.could[0]) >= 0.25 else 0
	var share := func(was: bool, least: float) -> int:
		return leads[was].filter(func(x: float) -> bool: return x >= least).size()
	t.check(met >= SEEDS[t.size_key()] / 2, "(%d meetings)" % met)
	t.check(opened >= SEEDS[t.size_key()] / 4 and opened_heard >= opened * 0.8, "where the line opens far off by the way: heard 0.25 s before in %d of %d" % [opened_heard, opened])
	t.check(share.call(false, 0.25) >= met * 0.8, "of all, heard 0.25 s before the first possible sight within %.0f m in %d of %d" % [LINE_M, share.call(false, 0.25), met])
	t.check(_median(leads[false]) >= 0.8, "%.2f s before it (the middle one)" % _median(leads[false]))
	t.note("%d walks on %d floors, %d with a possible sight within %.0f m; a sound 0.25 s or more before it in %d, without the creak %d; 0.5 s or more: %d, %d; the middle one %.2f s; the line opened far off by the way %d times, heard before %d; %d creaks of walks without such a sight" % [walks, SEEDS[t.size_key()],
		met, LINE_M, share.call(false, 0.25), share.call(true, 0.25), share.call(false, 0.5), share.call(true, 0.5), _median(leads[false]), opened, opened_heard, early])

## Everywhere on its storey within reach, standing and going four ways: a line that the oracle finds shut, here and three
## metres on, brings nothing (the next hall behind a wall); one that is open does; from further off nothing does.
## Breaks: sight_coming() without its walkable places; _open_to() without its two sides; SIGHT_AHEAD_M 6.0; SIGHT_M 40.0.
func test_no_creak_through_a_wall_that_does_not_open(t: T) -> void:
	var shut := 0
	var beside := 0
	var open := 0
	var beyond := 0
	for n in (4 if t.quick else 12):
		var p := _floor(n)
		var o := Entity.create_orderly(p)
		for y in p.height:
			for x in p.width:
				if not Floor.is_walkable(p, o.body.level, x, y):
					continue
				var me := Move.body_at_cell(p, Floor.Pos.make(o.body.level, x, y))
				var line := Vector2(me.x - o.body.x, me.z - o.body.z).length()
				if line > 34.0:
					continue
				for way: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
					var at := AirSound.standing(p, o.body, me, Bot.BOT_EYE, way)
					if line > LINE_M:
						beyond += 1 if way == Vector2.ZERO and Walker.shows(p, me, o.body) else 0
						t.check(not at.sight and at.gain == 0.0, "creak-%d: nothing from %.1f m" % [n, line])
					elif at.walk > REACH_M:
						t.check(at.gain == 0.0 if not at.sight else Walker.opens(p, me, way, o.body), "creak-%d %d,%d going %s: the line stays shut and nothing creaks, %.1f m off, %.0f m by the way" % [n, x, y, way, line, at.walk])
						t.check(at.sight or not PropEntity.oracle_could_see(p, me, Bot.BOT_EYE, o.body), "creak-%d %d,%d: the line is open" % [n, x, y])
						shut += 0 if at.sight else 1
						beside += 0 if at.sight or line > 10.0 else 1
						open += 1 if at.sight else 0
	# A place between two walls that meet at a corner: the rules let a line through the crack, and nothing opens there.
	var s: Run.RunState = Second.start("creak-40", ["me"] as Array[String], 3, true)[1]
	var it := s.orderly2.body
	var crack := Move.Body.make(43.0, 14.65, it.level, it.y)
	t.check(AirSound.in_the_open(s.plan, it, crack, Bot.BOT_EYE), "(there is a crack)")
	t.check(not AirSound.sight_coming(s.plan, it, crack, Bot.BOT_EYE, Vector2.ZERO), "nothing creaks through the crack between two corners")
	t.check(beside >= 20 and open >= 20 and beyond >= 5, "(%d places with a shut line, %d of them within 10 m; %d open or soon; %d open from too far)" % [shut, beside, open, beyond])
	t.note("%d with a shut line, %d of them within 10 m; %d open or soon; %d open from beyond %.0f m" % [shut, beside, open, beyond, LINE_M])

## The cells straight on from `a` to `b` along a row or a column, or [] where something is in the way.
static func _straight(p: Floor.FloorPlan, a: Floor.Pos, b: Floor.Pos) -> Array[Floor.Pos]:
	var out: Array[Floor.Pos] = []
	if a.x != b.x and a.y != b.y:
		return out
	var way := Floor.find_path(p, a, b)
	for c in way:
		if a.x == b.x and c.x != a.x or a.y == b.y and c.y != a.y or c.level != a.level:
			return out
	return way

## Up a long hall with its eyes on it all the way: the far sight spends nothing, and the one creak falls as they come near
## enough to make it out. And ten seconds of quick turns, left and right, where the line is open: one creak.
## Breaks: with_stand(), "seen" from any distance; stand() without `_creaked = true`.
func test_sight_from_far_off_and_quick_turns(t: T) -> void:
	var halls := 0
	var turned := 0
	for n in (12 if t.quick else 40):
		var p := _floor(n)
		var stands := Entity.create_orderly(p)
		var far: Floor.Pos = null
		var mid: Floor.Pos = null
		for y in p.height:
			for x in p.width:
				var c := Floor.Pos.make(stands.body.level, x, y)
				if not Floor.is_walkable(p, c.level, x, y):
					continue
				var me := Move.body_at_cell(p, c)
				var line := Vector2(me.x - stands.body.x, me.z - stands.body.z).length()
				if line < 16.0 or line > 40.0 or not PropEntity.oracle_could_see(p, me, Bot.BOT_EYE, stands.body):
					continue
				if line > LINE_M + 2.0 and not _straight(p, c, p.entity_start).is_empty():
					far = c
				elif line < LINE_M - 1.0:
					mid = c
		if far != null:
			halls += 1
			var w := _walker(p, "me", 1, _straight(p, far, p.entity_start), far)
			var o := [stands.copy()] as Array[Entity.OrderlyState]
			w.yaw = atan2(-(o[0].body.x - w.body.x), -(o[0].body.z - w.body.z))
			var time := 0.0
			while time < 12.0 and is_inf(w.seen_near[0]):
				time += DT
				w.go(o[0], time, DT)
				w.yaw = atan2(-(o[0].body.x - w.body.x), -(o[0].body.z - w.body.z))
				o[0] = Entity.step_entity(p, o[0], [w.view()] as Array[Entity.PlayerView], DT).state
				w.hear(o, time, DT)
			var c := w.creaks()
			t.check(w.seen[0] <= DT * 1.5 and c.size() == 1 and c[0].line > LINE_M - 1.0 and c[0].line <= LINE_M, "creak-%d: in view from the start, and one creak as they come within %.0f m (%s)" % [n, LINE_M, c])
			_right(t, w, "creak-%d, up the hall" % n)
		if mid != null:
			turned += 1
			var w := _walker(p, "me", 1, [] as Array[Floor.Pos], mid)
			var o := [stands.copy()] as Array[Entity.OrderlyState]
			var to := atan2(-(o[0].body.x - w.body.x), -(o[0].body.z - w.body.z))
			for i in int(10.0 / DT):
				# Away from it, round to it and past it, 170 degrees and back, twice a second.
				w.yaw = to + PI / 2.0 + deg_to_rad(85.0) * cos(i * DT * TAU)
				o[0] = Entity.step_entity(p, o[0], [w.view()] as Array[Entity.PlayerView], DT).state
				w.hear(o, i * DT, DT)
			t.eq(w.creaks().size(), 1, "creak-%d: ten seconds of quick turns, one creak" % n)
			_right(t, w, "creak-%d, turning" % n)
	t.check(halls >= 1 and turned >= 4, "(%d long halls, %d places to turn)" % [halls, turned])
	t.note("%d long halls, %d places to turn" % [halls, turned])

## Break: air_sound.gd standing(), the storeys not compared.
func test_nothing_from_the_other_storey(t: T) -> void:
	var tried := 0
	for n in 12:
		var p := _floor(n)
		var o := Entity.create_orderly(p)
		var pose := {"x": o.body.x, "y": o.body.y, "z": o.body.z, "level": o.body.level}
		var c := Move.cell_of(p, o.body)
		for y in p.height:
			for x in p.width:
				if not Floor.is_walkable(p, 1 - c.level, x, y) or absi(x - c.x) + absi(y - c.y) > 4:
					continue
				tried += 1
				var me := Move.body_at_cell(p, Floor.Pos.make(1 - c.level, x, y))
				var w := Trolley.new()
				var sq := AirSound.with_stand({}, w, p, pose, {"mode": "waiting"}, me, Bot.BOT_EYE)
				if not t.check(sq.has("stand") and not w.stand(DT, sq, false), "creak-%d: silent to somebody %s it" % [n, "over" if c.level == 0 else "under"]):
					return
	t.check(tried >= 20, "(%d places over and under it)" % tried)

## A place on the lift's storey that is first seen on the way from the lift 8 to 12 m off, or null.
static func _round_a_corner(p: Floor.FloorPlan) -> Floor.Pos:
	var far := Floor.distances_from(p, p.landing)
	for y in p.height:
		for x in p.width:
			var c := Floor.Pos.make(p.landing.level, x, y)
			if not Floor.is_walkable(p, c.level, x, y) or not far[Floor.pos_index(p, c)] in range(10, 20):
				continue
			var way := Floor.find_path(p, p.landing, c)
			var it := Move.body_at_cell(p, c)
			var first := -1
			for i in way.size():
				if way[i].level != c.level or PropEntity.oracle_could_see(p, Move.body_at_cell(p, way[i]), Bot.BOT_EYE, it):
					first = way.size() - 1 - i
					break
			if first in [4, 5, 6]:
				return c
	return null

## Break: air_sound.gd with_stand(), only mode "waiting" stands (the second comes while the first one's look holds it).
func test_two_screens_over_the_network(t: T) -> void:
	var played := 0
	var far := 0
	for n in (2 if t.quick else 12):
		var s := Second.NSess.new("creak-net-%d" % n, ["a", "b"] as Array[String])
		var corner := _round_a_corner(s.plan)
		if corner == null or s.host.state.orderly2 == null:
			continue
		var o := s.host.state.orderly.copy()
		o.body = Move.body_at_cell(s.plan, corner)
		s.host.replace_orderly(o)
		var car := Second.Session.car_for(s.plan)
		var ears := {}
		var walks := {}
		for b in s.bots:
			b.body = Downs.player(s.host.state, b.id).body
			var w := Trolley.new()
			w.reset(s.plan.seed, 2, 0)
			ears[b.id] = {"wheels": w, "creak": INF, "seen": INF, "walk": INF, "line": INF, "sight": INF, "mode": "", "yaw": 0.0}
		var out := INF
		while s.g < 90.0 and is_inf(ears["b"].seen):
			s.g += 0.025
			s.net.now = s.g
			s.host.update(s.g)
			if is_inf(out) and s.host.state.phase == &"away":
				out = s.g
			for b in s.bots:
				b.client.receive(s.g + b.offset)
			for b in s.bots:
				var e: Dictionary = ears[b.id]
				# The first goes at once and stays with their eyes on it, the second ten seconds after that.
				if not is_inf(out) and is_inf(e.seen) and (b.id == "a" or s.g > float(ears["a"].seen) + 10.0):
					var was := b.body
					if Run.in_car(car, b.body) or Run.car_local(car, b.body.x, b.body.z)[0] > -0.9:
						b.body = DayNet.walk_toward(s.plan, "away", car, b.body, Run.car_body(car, -1.0, 0.0))
					else:
						b.body = Downs.walk_to(s.plan, walks, b.id, b.body, o.body, WALK, 0.025)
					if Second.flat(was, b.body) > 0.001:
						e.yaw = Entity.yaw_toward(b.body.x - was.x, b.body.z - was.z)
				elif not is_inf(e.seen):
					e.yaw = Entity.yaw_toward(o.body.x - b.body.x, o.body.z - b.body.z)
				while b.next_frame <= s.g + 1e-9:
					b.next_frame += 0.05
					var lf := Client.LocalFrame.new()
					lf.body = b.body
					lf.yaw = e.yaw
					lf.h_fov_deg = Bot.BOT_HFOV_DEG
					lf.v_fov_deg = Bot.BOT_VFOV_DEG
					var f := b.client.frame(s.g + b.offset, lf)
					if f.placed != null:
						b.body = f.placed
					if b.client.latest == null or f.orderly == null:
						continue
					var lo: Dictionary = b.client.latest["orderly"]
					var moving := float(lo["speed"]) > 0.0
					var sq := AirSound.with_stand({}, e.wheels, s.plan, f.orderly, {"mode": lo["mode"], "moving": moving, "seeing": f.seeing, "taken": f.taken}, b.body, Bot.BOT_EYE)
					e.wheels.step(0.05, moving and not f.held, 0.2, float(lo["speed"]), false, false)
					if e.wheels.stand(0.05, sq, moving and not f.held):
						e.creak = s.g
						e.walk = sq.stand.walk
						e.line = Vector2(b.body.x - o.body.x, b.body.z - o.body.z).length()
						e.mode = str(lo["mode"])
					if is_inf(e.seen) and bool(sq.get("seen", false)):
						e.seen = s.g
						e.sight = AirSound.air_metres(s.plan, b.body, o.body)
		if not t.check(not is_inf(ears["b"].seen), "creak-net-%d: both get there" % n):
			continue
		# Across an open room the sight opens further off by the way than the creak reaches: it goes by the line there.
		if float(ears["a"].sight) > REACH_M or float(ears["b"].sight) > REACH_M:
			far += 1
		played += 1
		for id: String in ears:
			var e: Dictionary = ears[id]
			t.check(e.wheels.creaks == 1 and (e.walk <= REACH_M or e.line <= LINE_M) and e.seen - e.creak >= 0.25, "creak-net-%d: %s hears one creak, from %.0f m by the way (%.1f in a line), %.2f s before the first sight on their screen (%d)" % [n, id, e.walk, e.line, e.seen - e.creak, e.wheels.creaks])
		t.check(ears["b"].creak > ears["a"].seen + 9.0 and ears["b"].mode == "hunting", "creak-net-%d: the second's long after the first's, while the first one's look holds it (%s)" % [n, ears["b"].mode])
	t.check(played >= (1 if t.quick else 5), "(%d meetings of two)" % played)
	t.note("%d meetings of two; in %d one first saw it from beyond %.0f m by the way" % [played, far, REACH_M])

static func _at(walk: float, gain := 0.3) -> Dictionary:
	return {"stand": {"walk": walk, "gain": gain, "muffled": true}}

## Frames of a trolley that stands at `walk` for `secs`; its creaks in them.
static func _wait(w: Trolley, walk: float, secs: float, seen := false) -> int:
	var was := w.creaks
	for i in int(secs / DT):
		w.step(DT, false, 0.0, 0.0, false, false)
		var sq := _at(walk)
		sq["seen"] = seen
		w.stand(DT, sq, false)
	return w.creaks - was

static func _new() -> Trolley:
	var w := Trolley.new()
	w.reset("creak", 1, 0)
	return w

## Breaks: stand() without `_creaked = true`; STAND_M 6.0.
func test_one_for_a_meeting_and_no_loop(t: T) -> void:
	var w := _new()
	t.eq(_wait(w, REACH_M + 2.0, 20.0), 0, "nothing from 16 m")
	t.eq(_wait(w, REACH_M, 100.0), 1, "one, and no second however long they stand there")
	for i in 40:
		_wait(w, REACH_M + 2.0, 2.0)
		_wait(w, REACH_M, 2.0)
	t.eq(w.creaks, 1, "to and fro over the edge: no other")
	t.eq(_wait(w, INF, Trolley.AWAY_S - 5.0) + _wait(w, 8.0, 5.0), 0, "a short way off and back: no other")
	t.eq(_wait(w, INF, Trolley.AWAY_S + 1.0) + _wait(w, 8.0, 60.0), 1, "never seen, long gone and back: a new meeting has its one")
	_wait(w, 6.0, 0.2, true)
	t.eq(_wait(w, INF, 200.0) + _wait(w, 8.0, 60.0), 0, "once seen, never again on this floor")
	t.check(not w.can_creak(), "and nobody measures the way any more")
	w.reset("creak", 2, 0)
	t.eq(_wait(w, 8.0, 10.0), 1, "the next floor has its own")
	var s := _new()
	_wait(s, INF, 1.0, true)
	t.eq(_wait(s, 8.0, 60.0), 0, "seen before from within reach: none")
	# HEAR2: a sight from too far off to make it out is no first one.
	var f := _new()
	for i in 100:
		f.step(DT, false, 0.0, 0.0, false, false)
		t.check(not f.stand(DT, {"far": true, "stand": {"walk": 30.0, "sight": false, "gain": 0.0, "muffled": false}}, false), "looked at from far off: nothing")
	f.step(DT, false, 0.0, 0.0, false, false)
	var on := {"seen": true, "stand": {"walk": 24.0, "sight": true, "gain": 0.1, "muffled": false}}
	t.check(f.stand(DT, on, false) and f.creaks == 1, "and its one as they come within reach, eyes on it")
	var turned := _new()
	turned.step(DT, false, 0.0, 0.0, false, false)
	t.check(not turned.stand(DT, on, false) and not turned.can_creak(), "in view all at once: none over the picture")

## Break: trolley_sound.gd _start(), `_squeaked = false`.
func test_starting_to_roll_does_not_squeak_twice(t: T) -> void:
	for gap: float in [0.05, 0.3, 1.0, 4.0]:
		var w := _new()
		t.eq(_wait(w, 12.0, gap), 1, "the creak")
		var top := 0.0
		for i in int(Trolley.CUE_S / DT):
			w.step(DT, true, 0.3, Entity.HUNT_SPEED, false, false)
			t.check(not w.stand(DT, _at(12.0), true), "rolling, no creak")
			top = maxf(top, w.level)
		t.check(w.squeaks == 0 and w.cues == 1 and top > 0.99, "%.2f s after the creak it rolls: the roll swells and nothing squeaks again" % gap)
		for i in int(20.0 / DT):
			w.step(DT, true, 0.3, Entity.HUNT_SPEED, false, false)
		t.check(w.squeaks >= 1, "the next cue has its squeak")
	var late := _new()
	_wait(late, 12.0, Trolley.PAUSE_S + 0.5)
	for i in int(1.5 / DT):
		late.step(DT, true, 0.3, Entity.HUNT_SPEED, false, false)
	t.eq(late.squeaks, 1, "long after it, a cue as ever")
	var at_once := _new()
	at_once.step(DT, true, 0.3, Entity.HUNT_SPEED, false, false)
	t.check(not at_once.stand(DT, _at(12.0), true), "it starts to roll in the very frame: the cue alone")
	t.eq(_wait(at_once, 12.0, 5.0), 0, "and none if it stops again at once")

## Break: air_sound.gd with_stand(), nothing for one that is held (mode "waiting" only).
func test_two_who_meet_it_at_different_times_each_hear_it(t: T) -> void:
	var pairs := 0
	for n: int in SEEDS[t.size_key()]:
		var p := _floor(n)
		var o := [Entity.create_orderly(p)] as Array[Entity.OrderlyState]
		var from := _corners(p, o[0].body, 6)
		if from.size() < 2:
			continue
		var a := _walker(p, "a", 1, [] as Array[Floor.Pos], from[0])
		var b := _walker(p, "b", 1, [] as Array[Floor.Pos], from[-1])
		var time := 0.0
		while time < 60.0 and is_inf(b.seen[0]):
			time += DT
			# The first goes up to it and stays with their eyes on it; the second sets out ten seconds after.
			if is_inf(a.seen[0]):
				a.go(o[0], time, DT)
			else:
				a.yaw = atan2(-(o[0].body.x - a.body.x), -(o[0].body.z - a.body.z))
				if time > a.seen[0] + 10.0:
					b.go(o[0], time, DT)
			o[0] = Entity.step_entity(p, o[0], [a.view(), b.view()] as Array[Entity.PlayerView], DT).state
			a.hear(o, time, DT)
			b.hear(o, time, DT)
		if is_inf(b.seen[0]) or not (b.near_enough() or b.line_opened()):
			continue
		pairs += 1
		for w: Walker in [a, b]:
			_right(t, w, "creak-%d, %s" % [n, w.id])
			t.check(not w.near_enough() or w.heard[0].any(func(e: Dictionary) -> bool: return e.t < w.could[0]), "creak-%d: %s hears it before they could see it" % [n, w.id])
		if b.old[0].is_empty():
			t.eq(b.creaks().size(), 1, "creak-%d: it stands under the first one's eyes, and the second has a creak of their own" % n)
	t.check(pairs >= SEEDS[t.size_key()] / 8, "(%d pairs met it one after the other)" % pairs)
	t.note("%d pairs" % pairs)

## Break: stand() does not hush the other trolley.
func test_a_second_orderly_has_its_own(t: T) -> void:
	var a := _new()
	var b := Trolley.new()
	b.reset("creak", 2, 1)
	a.pair(b)
	var at := [-1.0, -1.0]
	for i in int(20.0 / DT):
		var k := 0
		for w: Trolley in [a, b]:
			w.step(DT, false, 0.0, 0.0, false, false)
			if w.stand(DT, _at(10.0), false):
				at[k] = i * DT
			k += 1
	t.check(a.creaks == 1 and b.creaks == 1 and at[1] - at[0] >= Trolley.APART_S - DT, "both near: each its one, not together (%.2f s apart)" % (at[1] - at[0]))
	var met := 0
	for n: int in SEEDS[t.size_key()]:
		for depth: int in [2 + n % 3]:
			var s: Run.RunState = Second.start("creak-%d" % n, ["me"] as Array[String], depth, true)[1]
			if not t.check(s.orderly2 != null, "a second one on floor %d" % depth):
				continue
			for k in 2:
				# Up to the one, then with the same ears on to the other.
				var o := [s.orderly, s.orderly2] as Array[Entity.OrderlyState]
				if k == 1:
					o.reverse()
				var from := _corners(s.plan, o[0].body, 1)
				if from.is_empty():
					continue
				var w := _meet(s.plan, o, Floor.find_path(s.plan, from[0], Move.cell_of(s.plan, o[0].body)), from[0])
				_right(t, w, "creak-%d floor %d, the %s" % [n, depth, ["first", "second"][k]])
				if w.near_enough():
					met += 1
					t.check(w.lead(0, w.could[0]) >= 0.5, "creak-%d floor %d: the %s is heard before it could be seen" % [n, depth, ["first", "second"][k]])
	t.check(met >= SEEDS[t.size_key()] / 6, "(%d meetings on deeper floors)" % met)
	t.note("%d meetings with one of two" % met)

## Break: with_stand() without its "taken" or its modes; seeing counted from the other storey.
func test_only_a_trolley_that_stands_out_of_view(t: T) -> void:
	var p := _floor(3)
	var o := Entity.create_orderly(p)
	var me := Move.body_at_cell(p, _corners(p, o.body, 1, [5, 6])[0])
	var pose := {"x": o.body.x, "y": o.body.y, "z": o.body.z, "level": o.body.level}
	var w := _new()
	for how: Dictionary in [{"mode": "waiting"}, {"mode": "hunting"}, {"mode": "dormant"}]:
		t.check(AirSound.with_stand({}, w, p, pose, how, me, Bot.BOT_EYE).has("stand"), "it stands: %s" % how)
	for how: Dictionary in [{"mode": "hunting", "moving": true}, {"mode": "windUp"}, {"mode": "bending"}, {"mode": "dormant", "taken": true}]:
		t.check(not AirSound.with_stand({}, w, p, pose, how, me, Bot.BOT_EYE).has("stand"), "nothing for %s" % how)
	t.check(AirSound.with_stand({}, w, p, null, {}, me, Bot.BOT_EYE).is_empty(), "nor where nobody is drawn")
	var held := AirSound.with_stand({}, w, p, pose, {"mode": "hunting", "seeing": true}, me, Bot.BOT_EYE)
	t.check(not held.seen and held.has("stand"), "the rules' wide sight holds it and nothing of it shows: not met yet")
	var open := Move.body_at_cell(p, Floor.find_path(p, Move.cell_of(p, me), Move.cell_of(p, o.body))[-2])
	t.check(AirSound.with_stand({}, w, p, pose, {"seeing": true}, open, Bot.BOT_EYE).seen, "in view it is met")
	t.check(AirSound.standing(p, o.body, open, Bot.BOT_EYE).gain > 0.0 and AirSound.standing(p, o.body, me, Bot.BOT_EYE, Vector2.ZERO, false).walk <= REACH_M, "near by the way it needs no line")
	t.check(not AirSound.with_stand({}, w, p, pose, {}, open, Bot.BOT_EYE).seen, "beside it and looking away it is not")
	var over := Move.Body.make(open.x, open.z, 1 - open.level, open.y)
	t.check(not AirSound.with_stand({}, w, p, pose, {"seeing": true}, over, Bot.BOT_EYE).seen, "from the other storey it is not")

## Break: STAND_DB -24.0 (too faint), or 0.0 (not soft).
func test_soft_but_told_from_the_hum(t: T) -> void:
	var hum := Ear._hum("clinic")
	var told := []
	var levels := []
	for file: String in [Trolley.SQUEAKS[Trolley.STAND_TAKE]]:
		var m := Ear._measure(Ear._samples(load("res://assets/sfx/%s.ogg" % file), 0.0, Trolley.STAND_PITCH))
		for wall: bool in [false, true]:
			for d: float in [9.0, REACH_M, LINE_M]:
				var g := pow(1.0 - d / Entity.HEAR_RANGE, 2.0) * (Entity.MUFFLED_GAIN if wall else 1.0)
				var level := Sfx.BASE_DB + Sfx.trolley_db(g, wall) + Trolley.STAND_DB
				var best := -200.0
				for i in Ear.HZ.size():
					# Behind the listener the panning takes 7 dB, and a wall the top (the Trolley bus: two poles at 4 kHz).
					var top := 10.0 * log(1.0 + pow(Ear.HZ[i] / 4000.0, 4.0)) / log(10.0) if wall else 0.0
					best = maxf(best, Array(m["bands"][i]).max() + level - 7.0 - top - hum[i])
				told.append(best)
				levels.append("%.0f m%s %.1f" % [d, " wall" if wall else "", best])
				# Behind a wall at the very end of its reach only the start of it is as faint as that: the line opens in a second.
				t.check(best >= (Ear.PLAIN if not wall or d < LINE_M else Ear.PLAIN - 2.0), "%s at %.0f m%s: plain over the hum (%.1f dB)" % [file, d, " through a wall" if wall else "", best])
				t.check(float(m["loud"]) + level <= Ear.V - 10.0, "%s: soft, %.1f LU under the voice" % [file, Ear.V - float(m["loud"]) - level])
	t.check(Trolley.STAND_DB < Trolley.SQUEAK_DB, "and softer than a squeak on the way")
	t.note("dB over the hum in its best band, from behind: %s" % ", ".join(levels))

## Breaks: sfx.gd update(), the creak left to sound() to stop; or its bus left open; sound(), cut off when seen.
func test_the_two_players_sound_it(t: T) -> void:
	var world := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	var sfx := Sfx.new()
	world.add_child(sfx)
	sfx.setup(world)
	sfx.wheels.reset("creak", 1, 0)
	var second := View.new()
	world.add_child(second)
	second.wheels.reset("creak", 1, 1)
	var pose := {"x": 0.0, "y": 0.0, "z": -12.0, "yaw": 0.0, "level": 0, "anim": "idle", "animTime": 0.0}
	var bus := AudioServer.get_bus_index("Trolley")
	var frame := func(sq: Dictionary) -> void:
		sfx.update(DT, sq, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, 0.0)
		second.voice(DT, {"pose": pose, "mode": "waiting", "speed": 0.0, "squeak": sq}, Vector3(0.0, 1.6, 0.0))
	frame.call({"gain": 0.0})
	t.check(not sfx.squeak.playing and not second._v_wheel.playing, "it stands: nothing")
	frame.call(_at(12.0))
	var want := Sfx.BASE_DB + Sfx.trolley_db(0.3, true) + Trolley.STAND_DB
	for v: Array in [["the first", sfx.squeak, sfx.roll, sfx.wheels], ["the second", second._v_wheel, second._v_roll, second.wheels]]:
		t.check(v[1].playing and not v[2].playing and v[3].creaks == 1, "%s: one creak and no roll" % v[0])
		t.check(is_equal_approx(v[1].volume_db, want) and is_equal_approx(v[1].pitch_scale, Trolley.STAND_PITCH), "%s: soft and low (%.1f dB)" % [v[0], v[1].volume_db])
		t.check(v[3].duck == 0.0, "%s: the breath does not change for it" % v[0])
	t.check(AudioServer.is_bus_effect_enabled(bus, 0) and second._v_wheel.attenuation_filter_cutoff_hz < 3000.0, "dull through the wall")
	frame.call(_at(12.0))
	t.check(sfx.squeak.playing and second._v_wheel.playing and is_equal_approx(sfx.squeak.volume_db, want), "it is not cut off in the next frame")
	var seen := _at(12.0)
	seen["seen"] = true
	frame.call(seen)
	t.check(sfx.squeak.playing and second._v_wheel.playing and sfx.wheels.creaking and second.wheels.creaking, "seen, it rings out")
	t.check(not sfx.wheels.can_creak() and not second.wheels.can_creak(), "(it is met)")
	# It begins to roll under it: the roll comes in, the creak goes on, and no squeak on top.
	var roll := {"gain": 0.3, "muffled": true}
	for i in 4:
		sfx.update(DT, roll, pose, Entity.HUNT_SPEED, 0.0, 0.0, false, 0.0, Vector3.ZERO, 0.0)
		second.voice(DT, {"pose": pose, "mode": "hunting", "speed": Entity.HUNT_SPEED, "squeak": roll}, Vector3(0.0, 1.6, 0.0))
	for v: Array in [["the first", sfx.squeak, sfx.roll, sfx.wheels], ["the second", second._v_wheel, second._v_roll, second.wheels]]:
		t.check(v[1].playing and v[2].playing and v[3].creaking and v[3].squeaks == 0, "%s: it rolls, and the creak rings out" % v[0])
	t.check(load("res://assets/sfx/%s.ogg" % Trolley.SQUEAKS[Trolley.STAND_TAKE]).get_length() / Trolley.STAND_PITCH <= 1.0, "it is short")
	world.free()
