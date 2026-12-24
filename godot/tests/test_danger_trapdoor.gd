# DG8, the trapdoor (sim/dangers/trapdoor.gd; client/dangers/trapdoor_view.gd): a rotten patch of upper floor on the
# Clinic and the Annex (the Playroom is left out for now). Placed from the seed the same every time and never where its loss would cut a
# room or the floor in two; heard (its draught) at least a second before the first step on it; the first hard step
# only cracks it; the second, or two on it at once, opens it under them; creeping alone never does; a friend pulls
# the hanging player up by the run's own heal, or they drop to the floor below, out by the run's own rule; it never
# takes the last player up; the open hole is solid; the residents are untouched by it; every number a live setting.
extends RefCounted

const T = preload("res://tests/t.gd")
const Plans = preload("res://tests/plans.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Rng = preload("res://sim/rng.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const Api = preload("res://sim/dangers/api.gd")
const Trapdoor = preload("res://sim/dangers/trapdoor.gd")
const Settings = preload("res://sim/settings.gd")
const Furniture = preload("res://sim/furniture.gd")
const Instr = preload("res://sim/instrument.gd")
const TapeLib = preload("res://sim/tape.gd")

const DT := 0.05
## The fixed floors: the Clinic 1, the Annex 3, the Playroom 4.
const DEPTH := {&"clinic": 1, &"annex": 3, &"playroom": 4}
## Speeds the run's players move at (metres a second): creep, walk, sprint.
const SPEED := {&"creep": 1.2, &"walk": 3.0, &"sprint": 5.0}
## Placements recorded (again on 27 Nov, round four, when the landing spot first kept clear of the floor below) (seed "dg8-same-<place>"): [cell x, cell y, yaw quarter turns]. A fresh process must
## place exactly these, so nothing but the seed decides where a trapdoor lies.
const RECORDED := {&"clinic": [18, 24, 2], &"annex": [29, 20, 0]}

# --- helpers -----------------------------------------------------------------------------------------

## The rules with the down rule on (as in the game's rooms), the resident off unless asked, the kinds by name.
static func _rules(place: StringName, kinds: Array, entity := false) -> HostRules:
	var depth: int = DEPTH[place]
	var r := HostRules.new(entity, depth, Places.FULL if depth > 2 else [], false, false, true)
	r.dangers = Dangers.resolve(kinds)
	return r

## A run with the trapdoor on, players `ids`, stepped twice; returns [rules, state]. Tries seeds until the floor has one.
static func _run(place: StringName, seed: String, ids: Array[String], tuning: Dictionary = {}) -> Array:
	for k in 40:
		var r := _rules(place, ["trapdoor"])
		var s := r.prepare(Run.create_run("%s-%d" % [seed, k] if k > 0 else seed, ids))
		if not tuning.is_empty():
			s = Run.with_tuning(s, tuning)
		# Everyone steps out of the car onto the landing (in the car nobody counts as up).
		var park := {}
		for id in ids:
			park[id] = Move.body_at_cell(s.plan, s.plan.landing)
		for _i in 2:
			s = r.step(s, _inputs(s, park), DT).state
		if not _rec(s).is_empty():
			return [r, s]
	return []

static func _inputs(s: Run.RunState, bodies: Dictionary, gaits: Dictionary = {}, use: Dictionary = {}) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	for p in s.players:
		var b: Move.Body = bodies.get(p.id, p.body)
		var i := Run.PlayerInput.make(p.id, b, 1.65, 0.0, 0.0, 90.0, 70.0)
		i.gait = gaits.get(p.id, &"walk")
		i.use = bool(use.get(p.id, false))
		out.append(i)
	return out

static func _rec(s: Run.RunState) -> Dictionary:
	if s.dangers == null:
		return {}
	for r in (s.dangers as Dangers.DangerFloor).records:
		if r["kind"] == &"trapdoor":
			return r
	return {}

static func _player(s: Run.RunState, id: String) -> Run.RunPlayer:
	for p in s.players:
		if p.id == id:
			return p
	return null

static func _pinned(s: Run.RunState, id: String) -> bool:
	return s.dangers != null and (s.dangers as Dangers.DangerFloor).pins.has(id)

## The sides of the panel that open onto its room (Trapdoor.SIDES order).
static func _open_sides(s: Run.RunState, rec: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var c: Array = rec["k"]["cell"]
	for i in 4:
		var d: Vector2i = Trapdoor.SIDES[i]
		if Floor.can_step_xy(s.plan, 1, int(c[0]), int(c[1]), 1, int(c[0]) + d.x, int(c[1]) + d.y):
			out.append(i)
	return out

static func _point(rec: Dictionary, side: int, dist: float) -> Move.Body:
	var d: Vector2i = Trapdoor.SIDES[side]
	return Move.Body.make(float(rec["x"]) + d.x * dist, float(rec["z"]) + d.y * dist, 1, Move.LEVEL_HEIGHT)

## Steps the run while the players in `walks` ({id: [from side, to side, gait]}) walk from 1.8 m out on their first
## side, through the panel's middle, to 1.8 m out on the second, each at their gait's speed; `hold` ({id: Body})
## stand still where given; `use` hold F. Then `after` seconds more. Returns [state, danger events, run events].
static func _walk(r: HostRules, s0: Run.RunState, walks: Dictionary, after := 0.5, hold: Dictionary = {}, use: Dictionary = {}) -> Array:
	var s := s0
	var rec := _rec(s)
	var dev: Array[Dictionary] = []
	var rev: Array[Dictionary] = []
	var paths := {}
	var longest := 0.0
	for id: String in walks:
		var w: Array = walks[id]
		var pts: Array[Move.Body] = [_point(rec, int(w[0]), 1.8), _point(rec, int(w[0]), 0.0), _point(rec, int(w[1]), 1.8)]
		paths[id] = pts
		longest = maxf(longest, 3.6 / float(SPEED[w[2]]))
	var ticks := roundi((longest + after) / DT)
	for k in ticks:
		var bodies := hold.duplicate()
		var gaits := {}
		for id: String in paths:
			var pts: Array[Move.Body] = paths[id]
			var gait: StringName = walks[id][2]
			var d := minf(3.6, float(k) * DT * float(SPEED[gait]))
			var a := pts[0] if d < 1.8 else pts[1]
			var b := pts[1] if d < 1.8 else pts[2]
			var f := (d if d < 1.8 else d - 1.8) / 1.8
			bodies[id] = Move.Body.make(lerpf(a.x, b.x, f), lerpf(a.z, b.z, f), 1, Move.LEVEL_HEIGHT)
			gaits[id] = gait if d < 3.6 else &"walk"
		var res := r.step(s, _inputs(s, bodies, gaits, use), DT)
		s = res.state
		for e in res.events:
			if str(e["type"]).begins_with("danger"):
				dev.append(e)
			else:
				rev.append(e)
	return [s, dev, rev]

## Steps the run `secs` with everyone where they are (past the crack's grace, say).
static func _wait(r: HostRules, s0: Run.RunState, secs: float) -> Run.RunState:
	var s := s0
	for _k in roundi(secs / DT):
		s = r.step(s, _inputs(s, {}), DT).state
	return s

static func _cues(evs: Array, cue: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in evs:
		if e["type"] == "dangerCue" and str(e["cue"]) == cue:
			out.append(e)
	return out

static func _of(evs: Array, ty: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in evs:
		if e["type"] == ty:
			out.append(e)
	return out

## Placement straight from the kind for one floor, as the base would hand it (keep_clear, lift steps, taken none).
static func _place_floor(place: StringName, seed: String, tuning: Dictionary = {}) -> Array:
	var depth: int = DEPTH[place]
	var plan := Places.generate(seed, depth, Places.FULL)
	if plan.place != place:
		return [plan, null, []]
	var s := Run.RunState.new()
	s.plan = plan
	s.car = Run.car_geometry(plan)
	s.furniture_layout = true
	var p := Api.Place.new()
	p.plan = plan
	p.place = place
	p.depth = depth
	p.floor_seed = seed
	p.tuning = Settings.make(tuning) if not tuning.is_empty() else null
	p.rng = Rng.make_rng(seed + ":danger:trapdoor")
	p.lift_steps = Floor.distances_from(plan, plan.landing)
	p.keep_clear = Dangers.keep_clear_of(s, null)
	return [plan, p, Trapdoor.new().place(p)]

static func _floors(t: T, default_n: int) -> int:
	return 6 if t.quick else (default_n * 3 if t.full else default_n)

# --- the switch and the seed ---------------------------------------------------------------------------

func test_off_means_nothing(t: T) -> void:
	var r := _rules(&"clinic", [])
	var s := r.prepare(Run.create_run("dg8-off", ["a", "b"] as Array[String]))
	for _i in 5:
		s = r.step(s, _inputs(s, {}), DT).state
	t.check(s.dangers == null, "no kinds asked: no dangers state at all")
	var r2 := _rules(&"clinic", ["test_tile"])
	var s2 := r2.prepare(Run.create_run("dg8-off", ["a", "b"] as Array[String]))
	for _i in 3:
		s2 = r2.step(s2, _inputs(s2, {}), DT).state
	t.check(_rec(s2).is_empty(), "another kind on, the trapdoor not asked for: no trapdoor")
	for place: StringName in [&"arboretum", &"reactor", &"ward", &"prison", &"playroom"]:
		var p := Api.Place.new()
		p.place = place
		p.plan = Places.generate("dg8-off", 1)
		p.rng = Rng.make_rng("x")
		p.lift_steps = Floor.distances_from(p.plan, p.plan.landing)
		t.eq(Trapdoor.new().place(p).size(), 0, "never on %s" % place)
	var places: Array = Dangers.info(&"trapdoor").get("places", [])
	places.sort()
	t.eq(places, ["annex", "clinic"], "its data line names the Clinic and the Annex (the Playroom is left out for now)")
	t.check(bool(Dangers.info(&"trapdoor").get("active", false)), "it is an active kind")

func test_same_seed_same_trapdoor(t: T) -> void:
	for place: StringName in [&"clinic", &"annex"]:
		var seed := "dg8-same-%s" % place
		var a: Array = _place_floor(place, seed)[2]
		var b: Array = _place_floor(place, seed)[2]
		t.check(not a.is_empty(), "%s: the floor has a trapdoor" % place)
		if a.is_empty():
			continue
		t.eq(JSON.stringify(a), JSON.stringify(b), "%s: the same seed places it the same, twice" % place)
		var got := [int(a[0]["k"]["cell"][0]), int(a[0]["k"]["cell"][1]), roundi(float(a[0]["yaw"]) / (PI * 0.5))]
		t.eq(got, RECORDED[place], "%s: and exactly where it was recorded (a fresh process)" % place)

# --- heard first ---------------------------------------------------------------------------------------

## Walks the shortest way from the lift to the panel at a sprint; returns the seconds from first being within the
## draught's reach (feet to the panel's middle, through floors as sound goes) to stepping onto the panel.
static func _warning(plan: Floor.FloorPlan, rec: Dictionary, hiss: float) -> float:
	var c: Array = rec["k"]["cell"]
	var path := Floor.find_path(plan, plan.landing, Floor.Pos.make(1, int(c[0]), int(c[1])))
	if path.size() < 2:
		return INF
	var centre := Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))
	var cs := float(plan.cell_size)
	var heard_at := -1.0
	var walked := 0.0
	var prev := Vector3.ZERO
	for i in path.size():
		var b := Move.body_at_cell(plan, path[i])
		var here := Vector3(b.x, b.y, b.z)
		var seg := 0.0 if i == 0 else prev.distance_to(here)
		# Sample the segment finely; stepping onto the panel is crossing its edge.
		var n := maxi(1, ceili(seg / 0.05))
		for j in n:
			var q := prev.lerp(here, float(j + 1) / float(n)) if i > 0 else here
			var dist := walked + seg * float(j + 1) / float(n)
			if heard_at < 0.0 and q.distance_to(centre) <= hiss:
				heard_at = dist
			if i > 0 and path[i].level == 1 and absf(q.x - centre.x) < cs * 0.5 and absf(q.z - centre.z) < cs * 0.5:
				return (dist - maxf(heard_at, 0.0)) / float(SPEED[&"sprint"])
		walked += seg
		prev = here
	return INF

func test_heard_a_second_before_the_first_step(t: T) -> void:
	var n := _floors(t, 100)
	var worst := INF
	var floors := 0
	for place: StringName in [&"clinic", &"annex"]:
		for i in n:
			var got := _place_floor(place, "dg8-hear-%s-%d" % [place, i])
			for rec: Dictionary in got[2]:
				var w := _warning(got[0], rec, float(rec["n"][2]))
				worst = minf(worst, w)
				floors += 1
	t.check(floors > 0, "trapdoors were placed (%d)" % floors)
	t.check(worst >= 1.0, "a sprinter from the lift hears the draught at least 1 s before stepping on (worst %.2f s, %d floors)" % [worst, floors])
	# And in a run: the draught's reach is sent to every screen, and a sprinter's first step only cracks it.
	var rs := _run(&"clinic", "dg8-hear", ["a", "b"] as Array[String])
	var rec := _rec(rs[1])
	t.eq(float(rec["n"][2]), Trapdoor.HISS_R, "the record carries the draught's reach for the screens")
	var sides := _open_sides(rs[1], rec)
	# In host time: a sprinter coming straight at it from 10 m.
	var r: HostRules = rs[0]
	var s: Run.RunState = rs[1]
	var heard := -1.0
	var crack := -1.0
	var d: Vector2i = Trapdoor.SIDES[sides[0]]
	for k in roundi(2.6 / DT):
		var dist := 10.0 - float(k) * DT * float(SPEED[&"sprint"])
		var b := Move.Body.make(float(rec["x"]) + d.x * dist, float(rec["z"]) + d.y * dist, 1, Move.LEVEL_HEIGHT)
		var res := r.step(s, _inputs(s, {"a": b}, {"a": &"sprint"}), DT)
		s = res.state
		if heard < 0.0 and absf(dist) <= float(_rec(s)["n"][2]):
			heard = s.t
		for e: Dictionary in _cues(res.events, "crack"):
			crack = float(e["t"]) if crack < 0.0 else crack
	t.check(heard > 0.0 and crack > 0.0 and crack - heard >= 1.0, "in host time the draught is in reach %.2f s before the first strike" % (crack - heard))
	t.check(not _pinned(s, "a") and StringName(_rec(s)["state"]) == &"cracked", "a sprint onto it only cracks it: nobody falls on the first strike")

# --- placement and the careful way ---------------------------------------------------------------------

func test_placement_keeps_every_way(t: T) -> void:
	var n := _floors(t, 100)
	for place: StringName in Plans.places([&"clinic", &"annex"]):
		var placed := 0
		var bad := 0
		var tried := 0
		var below_hide := 0
		for i in n:
			var got := _place_floor(place, "dg8-place-%s-%d" % [place, i])
			var plan: Floor.FloorPlan = got[0]
			var p: Api.Place = got[1]
			if p == null:
				continue
			tried += 1
			var before := Floor.distances_from(plan, plan.landing)
			for rec: Dictionary in got[2]:
				placed += 1
				var cx := int(rec["k"]["cell"][0])
				var cy := int(rec["k"]["cell"][1])
				var ok := int(rec["level"]) == 1 and Floor.cell_at(plan, 1, cx, cy) == Floor.ROOM
				ok = ok and (Floor.cell_at(plan, 0, cx, cy) == Floor.ROOM or Floor.cell_at(plan, 0, cx, cy) == Floor.CORRIDOR)
				for d: Vector2i in Trapdoor.SIDES:
					ok = ok and not Floor.has_door(plan, 1, cx, cy, cx + d.x, cy + d.y)
				ok = ok and p.clear(1, float(rec["x"]), float(rec["z"]), Trapdoor.CLEAR_R)
				var fb := Trapdoor.fall_body(rec)
				if not p.clear(0, fb.x, fb.z, Trapdoor.FALL_CLEAR_R):
					ok = false
					below_hide += 1
				ok = ok and before[Floor.pos_index(plan, Floor.Pos.make(1, cx, cy))] >= Trapdoor.MIN_STEPS
				# The floor with the cell gone (the open hole is solid): every place reachable before still is.
				var cut := plan.copy()
				var up: Array = (plan.cells[1] as Array).duplicate()
				up[cy * plan.width + cx] = Floor.VOID
				cut.cells = [plan.cells[0], up]
				var after := Floor.distances_from(cut, cut.landing)
				var gone := Floor.pos_index(plan, Floor.Pos.make(1, cx, cy))
				for k in before.size():
					if k != gone and before[k] >= 0 and after[k] < 0:
						ok = false
				if not ok:
					bad += 1
		t.eq(bad, 0, "%s: every trapdoor on an upper room cell, no doorway, floor below, clear, far from the lift, and the floor whole without it (%d placed on %d floors)" % [place, placed, tried])
		t.eq(below_hide, 0, "%s: and where a player who drops lands is clear of every hide and doorway of the floor below" % place)
		if not t.quick:
			t.check(placed * 10 >= tried * 9, "%s: nearly every floor gets one (%d of %d)" % [place, placed, tried])

# --- the steps ----------------------------------------------------------------------------------------

func test_creeping_alone_never_strikes(t: T) -> void:
	for place: StringName in [&"clinic", &"annex"]:
		var rs := _run(place, "dg8-creep-" + place, ["a", "b"] as Array[String])
		var r: HostRules = rs[0]
		var s: Run.RunState = rs[1]
		var sides := _open_sides(s, _rec(s))
		var evs: Array = []
		for i in 10:
			var out := _walk(r, s, {"a": [sides[i % sides.size()], sides[(i + 1) % sides.size()], &"creep"]}, 0.2)
			s = out[0]
			evs.append_array(out[1])
		t.eq(StringName(_rec(s)["state"]), &"intact", "%s: crept over ten times alone, it holds" % place)
		t.eq(_cues(evs, "crack").size(), 0, "%s: never a crack" % place)
		t.check(_cues(evs, "creak_soft").size() >= 10, "%s: but it creaks softly under each careful step" % place)

func test_first_walk_cracks_the_follower_hangs(t: T) -> void:
	for place: StringName in [&"clinic", &"annex"]:
		var rs := _run(place, "dg8-follow-" + place, ["a", "b", "c"] as Array[String])
		var r: HostRules = rs[0]
		var sides := _open_sides(rs[1], _rec(rs[1]))
		var out := _walk(r, rs[1], {"a": [sides[0], sides[1], &"walk"]})
		var s: Run.RunState = out[0]
		t.eq(StringName(_rec(s)["state"]), &"cracked", "%s: the first walker cracks it" % place)
		t.eq(_cues(out[1], "crack").size(), 1, "%s: with one loud crack" % place)
		var noise := _of(out[1], "dangerNoise")
		t.check(noise.size() == 1 and str(noise[0]["by"]) == "a" and float(noise[0]["loud"]) == Trapdoor.CRACK_LOUD, "%s: a noise blamed on the walker" % place)
		t.check(not _pinned(s, "a") and _player(s, "a").status == &"ok", "%s: the first walker is fine" % place)
		s = _wait(r, s, Trapdoor.CRACK_GRACE)
		var out2 := _walk(r, s, {"b": [sides[0], sides[1], &"walk"]}, 0.3)
		s = out2[0]
		t.check(_pinned(s, "b"), "%s: the follower in their steps hangs on the edge" % place)
		t.eq(_player(s, "b").status, &"down", "%s: down by the run's own rule" % place)
		t.eq(StringName(_rec(s)["state"]), &"open", "%s: it is open" % place)
		var pin: Dictionary = (s.dangers as Dangers.DangerFloor).pins.get("b", {})
		var at: Move.Body = pin.get("at")
		var side := int(sides[0])
		t.check(at != null and at.same(Trapdoor.at_body(_rec(s), side, 1.0)), "%s: on the edge they came in by" % place)
		# Their own camera (a downed player's eye height over the held body) is at the lip, just over the floor.
		var eye := at.y + preload("res://client/eye_height.gd").DOWN - Move.LEVEL_HEIGHT if at != null else -9.0
		t.check(eye > 0.05 and eye < 0.3, "%s: their own eye is at the lip, %.2f m over the floor" % [place, eye])
		t.eq(_cues(out2[1], "give").size(), 1, "%s: it gives with a crash" % place)
		var loud := _of(out2[1], "dangerNoise")
		t.check(not loud.is_empty() and float(loud[0]["loud"]) == Trapdoor.OPEN_LOUD and str(loud[0]["by"]) == "b", "%s: heard 14 m off, blamed on the follower" % place)

func test_two_on_it_at_once_is_a_strike(t: T) -> void:
	var rs := _run(&"clinic", "dg8-two", ["a", "b", "c"] as Array[String])
	var r: HostRules = rs[0]
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var out := _walk(r, rs[1], {"a": [sides[0], sides[0], &"creep"], "b": [sides[1], sides[1], &"creep"]}, 0.0)
	t.eq(StringName(_rec(out[0])["state"]), &"cracked", "two creeping onto it together crack it")
	t.eq(_cues(out[1], "crack").size(), 1, "with one crack")
	# On a cracked panel: one creeps on and stands; a second creeps on beside them: both go.
	var s: Run.RunState = _wait(r, out[0], Trapdoor.CRACK_GRACE)
	var rec := _rec(s)
	var mid_a := _point(rec, sides[0], 0.4)
	var hold := {"a": mid_a}
	for k in 8:
		s = r.step(s, _inputs(s, {"a": _point(rec, sides[0], 1.6 - 1.2 * float(k) / 7.0)}, {"a": &"creep"}), DT).state
	t.eq(StringName(_rec(s)["state"]), &"cracked", "one creeping onto the cracked panel: it holds")
	var out2 := _walk(r, s, {"b": [sides[1], sides[1], &"creep"]}, 0.3, hold)
	s = out2[0]
	t.check(_pinned(s, "a") and _pinned(s, "b"), "a second body on it while another stands there: it opens under both")
	t.eq(StringName(_rec(s)["state"]), &"open", "it is open")

func test_never_takes_the_last_one_up(t: T) -> void:
	# Alone: walk across twice, and again: never pinned; it holds with a stumble and a loud noise.
	var rs := _run(&"clinic", "dg8-solo", ["a"] as Array[String])
	var r: HostRules = rs[0]
	var s: Run.RunState = rs[1]
	var sides := _open_sides(s, _rec(s))
	var evs: Array = []
	for i in 3:
		var out := _walk(r, s, {"a": [sides[0], sides[1], &"walk"]}, 1.5)
		s = out[0]
		evs.append_array(out[1])
	t.check(not _pinned(s, "a") and _player(s, "a").status == &"ok", "a lone player never falls")
	t.eq(StringName(_rec(s)["state"]), &"cracked", "it stays cracked")
	var st := _of(evs, "dangerStumble")
	t.eq(st.size(), 2, "each step that would open it is a stumble instead")
	var loud := false
	for e: Dictionary in _of(evs, "dangerNoise"):
		if float(e["loud"]) == Trapdoor.OPEN_LOUD and str(e["by"]) == "a":
			loud = true
	t.check(loud, "and a noise as loud as it giving way")
	t.eq(_cues(evs, "sag").size(), 2, "with its groan")
	# Two players both on it: it takes one, puts the other back off the hole.
	var rs2 := _run(&"clinic", "dg8-pair", ["a", "b"] as Array[String])
	var r2: HostRules = rs2[0]
	var s2: Run.RunState = rs2[1]
	var sides2 := _open_sides(s2, _rec(s2))
	s2 = _walk(r2, s2, {"a": [sides2[0], sides2[1], &"walk"]})[0]
	var out2 := _walk(r2, s2, {"a": [sides2[0], sides2[0], &"creep"], "b": [sides2[1], sides2[1], &"creep"]}, 0.0)
	s2 = out2[0]
	var hung := int(_pinned(s2, "a")) + int(_pinned(s2, "b"))
	t.eq(hung, 1, "the last of the crew is never taken: one hangs, not both")
	var other := "b" if _pinned(s2, "a") else "a"
	t.eq(_player(s2, other).status, &"ok", "the other is still up")
	t.check(not Trapdoor.on_panel(_rec(s2), _player(s2, other).body, 1.0), "and off the hole")

func test_never_wipes_by_itself(t: T) -> void:
	# Crews of two and three, nobody ever pulling anyone up, everyone walking across it again and again, one by one
	# and all at once, on the default panel and on the cruellest (it gives at the first step): somebody is always
	# still on their feet, and the run never wipes.
	var worst := 99
	var falls := 0
	for place: StringName in [&"clinic", &"annex"]:
		for ids: Array[String] in [["a", "b"] as Array[String], ["a", "b", "c"] as Array[String]]:
			for strikes: float in [2.0, 1.0]:
				var rs := _run(place, "dg8-wipe-%s-%d" % [place, ids.size()], ids, {&"danger.trapdoor.strikes": strikes})
				var r: HostRules = rs[0]
				var s: Run.RunState = rs[1]
				var sides := _open_sides(s, _rec(s))
				var evs: Array = []
				var plan: Array = []
				# All of them onto it at once first (so it opens under everyone on it), then one by one.
				for _r in 3:
					var all := {}
					for id in ids:
						all[id] = [sides[ids.find(id) % sides.size()], sides[ids.find(id) % sides.size()], &"walk"]
					plan.append(all)
					for id in ids:
						plan.append({id: [sides[0], sides[1 % sides.size()], &"walk"]})
				for walks: Dictionary in plan:
					var out := _walk(r, s, walks, 0.4)
					s = out[0]
					evs.append_array(out[2])
					var up := 0
					for p in s.players:
						up += 1 if p.status == &"ok" else 0
					worst = mini(worst, up)
				# And long enough for every hanging player to drop.
				var out2 := _walk(r, s, {}, Trapdoor.LIP + 1.0)
				s = out2[0]
				evs.append_array(out2[2])
				var up2 := 0
				for p in s.players:
					up2 += 1 if p.status == &"ok" else 0
				worst = mini(worst, up2)
				falls += _of(evs, "out").size()
				t.check(_of(evs, "wiped").is_empty() and s.phase != &"ended", "%s, %d players, gives at step %d: no wipe" % [place, ids.size(), int(strikes)])
	t.check(worst >= 1, "somebody is always still on their feet (fewest up at any check: %d)" % worst)
	t.check(falls > 0, "and it did take players out meanwhile (%d), so this is not vacuous" % falls)

## A crew in file: `ids` in order, `gap` metres apart, walking straight across the panel (side a to side b) at
## `gait`. Returns [state, danger events].
static func _file(r: HostRules, s0: Run.RunState, ids: Array[String], gap: float, gait: StringName) -> Array:
	var s := s0
	var rec := _rec(s)
	var sides := _open_sides(s, rec)
	var a: Move.Body = _point(rec, sides[0], 2.0)
	var d: Vector2i = Trapdoor.SIDES[sides[0]]
	var speed := float(SPEED[gait])
	var dev: Array = []
	var span := 4.0 + gap * float(ids.size())
	for k in roundi((span / speed + 0.5) / DT):
		var bodies := {}
		var gaits := {}
		for i in ids.size():
			var along := clampf(float(k) * DT * speed - gap * float(i), 0.0, 5.0)
			bodies[ids[i]] = Move.Body.make(a.x - d.x * along, a.z - d.y * along, 1, Move.LEVEL_HEIGHT)
			gaits[ids[i]] = gait
		var res := r.step(s, _inputs(s, bodies, gaits), DT)
		s = res.state
		for e in res.events:
			if str(e["type"]).begins_with("danger"):
				dev.append(e)
	return [s, dev]

func test_a_crew_in_file_hears_the_crack_and_gets_off(t: T) -> void:
	# Four in file 1 m apart onto a fresh panel, at a walk and at a sprint: it cracks under the leader, and nobody
	# behind goes over (the crack's grace); two 1 m apart: the leader is fine. After the grace, a walk gives way.
	var ids4: Array[String] = ["a", "b", "c", "d"]
	var ids2: Array[String] = ["a", "b"]
	for place: StringName in [&"clinic", &"annex"]:
		for gait: StringName in [&"walk", &"sprint"]:
			var rs := _run(place, "dg8-file-" + place, ids4)
			var out := _file(rs[0], rs[1], ids4, 1.0, gait)
			var s: Run.RunState = out[0]
			var hung := 0
			for id in ids4:
				hung += int(_pinned(s, id))
			t.check(StringName(_rec(s)["state"]) == &"cracked" and hung == 0 and _cues(out[1], "crack").size() == 1,
				"%s, four in file 1 m apart at a %s: one crack, nobody on the lip (%s, %d hang)" % [place, gait, _rec(s)["state"], hung])
		var rs2 := _run(place, "dg8-pair-" + place, ids2)
		var s2: Run.RunState = _file(rs2[0], rs2[1], ids2, 1.0, &"walk")[0]
		t.check(not _pinned(s2, "a") and not _pinned(s2, "b") and StringName(_rec(s2)["state"]) == &"cracked",
			"%s, two walking 1 m apart: the leader and the follower are fine" % place)
		s2 = _wait(rs2[0], s2, Trapdoor.CRACK_GRACE)
		var sd := _open_sides(s2, _rec(s2))
		s2 = _walk(rs2[0], s2, {"b": [sd[1], sd[0], &"walk"]}, 0.2)[0]
		t.check(_pinned(s2, "b"), "%s: after the grace, a walk across gives way" % place)

func test_a_friend_ten_metres_off_has_time(t: T) -> void:
	# b goes over; a friend 10 m from where b hangs notices after 0.7 s, walks straight to b's side at a walk and
	# holds F for the pull: b is pulled up before the lip runs out.
	for place: StringName in [&"clinic", &"annex"]:
		var rs := _run(place, "dg8-window-" + place, ["a", "b", "c"] as Array[String])
		var r: HostRules = rs[0]
		var sides := _open_sides(rs[1], _rec(rs[1]))
		var s: Run.RunState = _wait(r, _walk(r, rs[1], {"a": [sides[0], sides[1], &"walk"]})[0], Trapdoor.CRACK_GRACE)
		var out := _walk(r, s, {"b": [sides[0], sides[1], &"walk"]}, 0.0, {"a": _point(_rec(s), sides[1], 2.6)})
		s = out[0]
		var pin: Dictionary = (s.dangers as Dangers.DangerFloor).pins.get("b", {})
		if not t.check(not pin.is_empty(), "%s: b hangs" % place):
			continue
		var at: Move.Body = pin["at"]
		var d: Vector2i = Trapdoor.SIDES[sides[0]]
		var goal := Vector2(at.x + d.x * 1.0, at.z + d.y * 1.0)
		var from := Vector2(at.x, at.z) + Vector2(d.x, d.y) * 10.0
		var c := from
		var t0 := s.t
		var saved_at := -1.0
		for k in roundi((Trapdoor.LIP + 1.0) / DT):
			if s.t - t0 > 0.7:
				c += (goal - c).limit_length(float(SPEED[&"walk"]) * DT)
			var near := c.distance_to(goal) < 0.05
			var res := r.step(s, _inputs(s, {"c": Move.Body.make(c.x, c.y, 1, Move.LEVEL_HEIGHT), "a": _point(_rec(s), sides[1], 2.6)}, {}, {"c": near}), DT)
			s = res.state
			for e: Dictionary in res.events:
				if e["type"] == "healed" and str(e["playerId"]) == "b" and saved_at < 0.0:
					saved_at = s.t - t0
		t.check(saved_at > 0.0 and _player(s, "b").status == &"ok", "%s: a friend 10 m off at a walk, 0.7 s to react, pulls them up (%.2f s of a %.1f s lip)" % [place, saved_at, Trapdoor.LIP])

func test_two_from_one_edge_hang_apart(t: T) -> void:
	# Cracked, past the grace: a stands on it near side a; b creeps on from side a too: both go, apart along the edge.
	var rs := _run(&"clinic", "dg8-apart", ["a", "b", "c"] as Array[String])
	var r: HostRules = rs[0]
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var s: Run.RunState = _wait(r, _walk(r, rs[1], {"a": [sides[1], sides[0], &"walk"]})[0], Trapdoor.CRACK_GRACE)
	var rec := _rec(s)
	for k in 10:
		s = r.step(s, _inputs(s, {"a": _point(rec, sides[0], 1.6 - 1.0 * float(k) / 9.0)}, {"a": &"creep"}), DT).state
	var out := _walk(r, s, {"b": [sides[0], sides[0], &"creep"]}, 0.3, {"a": _point(rec, sides[0], 0.6)})
	s = out[0]
	var pins: Dictionary = (s.dangers as Dangers.DangerFloor).pins
	if t.check(pins.has("a") and pins.has("b"), "both on the lip"):
		var pa: Move.Body = pins["a"]["at"]
		var pb: Move.Body = pins["b"]["at"]
		t.check(Vector2(pa.x - pb.x, pa.z - pb.z).length() >= 0.4, "a and b hang apart along the edge (%.2f m)" % Vector2(pa.x - pb.x, pa.z - pb.z).length())
		var sa: Move.Body = pins["a"]["stand"]
		var sb: Move.Body = pins["b"]["stand"]
		t.check(Vector2(sa.x - sb.x, sa.z - sb.z).length() > 0.5, "and are pulled up to different spots")

# --- the save and the fall ----------------------------------------------------------------------------

## A floor where b has just fallen in (a cracked it first); returns [rules, state, side b came in by, host time of
## the fall].
static func _hanging(place: StringName, seed: String, tuning: Dictionary = {}) -> Array:
	var rs := _run(place, seed, ["a", "b"] as Array[String], tuning)
	var r: HostRules = rs[0]
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var s: Run.RunState = _wait(r, _walk(r, rs[1], {"a": [sides[0], sides[1], &"walk"]})[0], Trapdoor.CRACK_GRACE)
	var out := _walk(r, s, {"b": [sides[0], sides[1], &"walk"]}, 0.1, {"a": _point(_rec(s), sides[1], 2.6)})
	var pin := _of(out[1], "dangerPinned")
	return [r, out[0], sides[0], float(pin[0]["t"]) if not pin.is_empty() else -1.0]

func test_a_friend_pulls_them_up(t: T) -> void:
	for place: StringName in [&"clinic", &"annex"]:
		var h := _hanging(place, "dg8-pull-" + place)
		var r: HostRules = h[0]
		var s: Run.RunState = h[1]
		var rec := _rec(s)
		var stand := Trapdoor.stand_body(rec, int(h[2]), 1.0, Trapdoor.STAND_ASIDE)
		t.check(_pinned(s, "b"), "%s: b hangs" % place)
		var friend := Move.Body.make(stand.x, stand.z, 1, Move.LEVEL_HEIGHT)
		var evs: Array = []
		var pinned_at := _player(s, "b").body
		var seen_pull := false
		for k in roundi(4.0 / DT):
			var res := r.step(s, _inputs(s, {"a": friend}, {}, {"a": true}), DT)
			s = res.state
			evs.append_array(res.events)
			# While the friend's bar fills, the record says so (for every screen's rising figure): when it began and
			# ends, and whose body.
			var n: Array = _rec(s)["n"]
			if k == roundi(1.5 / DT) and _pinned(s, "b"):
				seen_pull = n.size() >= 7 and float(n[3]) >= 0.0 and absf(float(n[4]) - float(n[3]) - 3.0) < 0.06 and absf(float(n[5]) - pinned_at.x) < 1e-3 and absf(float(n[6]) - pinned_at.z) < 1e-3
		t.check(seen_pull, "%s: half way through the pull the record carries it (from, to, whose)" % place)
		t.check(float(_rec(s)["n"][3]) < 0.0, "%s: and once they are up, no pull" % place)
		var b := _player(s, "b")
		t.eq(b.status, &"ok", "%s: holding F beside them pulls them up (the run's heal)" % place)
		t.check(b.body.level == 1 and Vector2(b.body.x - stand.x, b.body.z - stand.z).length() < 0.5, "%s: they stand a step back from the hole on the side they fell in (%.2f m from it)" % [place, Vector2(b.body.x - stand.x, b.body.z - stand.z).length()])
		t.check(not Trapdoor.on_panel(rec, b.body, 1.0), "%s: off the hole" % place)
		t.eq(_cues(evs, "pull").size(), 1, "%s: with a scrape and a thump" % place)
		t.eq(StringName(_rec(s)["state"]), &"hole", "%s: the hole stays" % place)

## A copy of the run with one reading on player `id`'s tape (an empty tape never drops).
static func _with_reading(s0: Run.RunState, id: String) -> Run.RunState:
	var s := s0.copy()
	var crew: Instr.CrewState = s.crew.copy()
	var members: Array[Instr.CrewMember] = []
	for m in crew.members:
		var nm := m.copy()
		if nm.id == id:
			var rd := TapeLib.Reading.new()
			rd.id = "r1"
			rd.player_id = id
			rd.value = 5.0
			var tp := nm.tape.copy()
			tp.readings.append(rd)
			tp.total = 5.0
			nm.tape = tp
		members.append(nm)
	crew.members = members
	s.crew = crew
	return s

func test_nobody_pulls_they_drop_below_and_are_out(t: T) -> void:
	var h := _hanging(&"clinic", "dg8-fall")
	var r: HostRules = h[0]
	var s: Run.RunState = _with_reading(h[1], "b")
	var rec := _rec(s)
	var away := _point(rec, int(h[2]), 4.0)
	var evs: Array = []
	var out_t := -1.0
	var start := float(h[3])
	for k in roundi((Trapdoor.LIP + 1.0) / DT):
		var res := r.step(s, _inputs(s, {"a": away}), DT)
		s = res.state
		for e: Dictionary in res.events:
			evs.append(e)
			if e["type"] == "out" and str(e["playerId"]) == "b":
				out_t = float(e["t"])
	var b := _player(s, "b")
	t.eq(b.status, &"out", "nobody pulls: out by the run's own rule")
	t.check(out_t > 0.0 and absf(out_t - start - Trapdoor.LIP) < 0.25, "after the edge's own time (%.2f s)" % (out_t - start))
	var fall := Trapdoor.fall_body(rec)
	t.check(b.body.level == 0 and b.body.same(fall), "their body is on the floor below")
	var spot_ok := false
	for sp: Dictionary in s.spots:
		if str(sp["playerId"]) == "b" and int(sp["level"]) == 0 and absf(float(sp["x"]) - fall.x) < 0.02 and absf(float(sp["z"]) - fall.z) < 0.02:
			spot_ok = true
	t.check(spot_ok, "the red spot is on the floor below (%s, fall %.2f %.2f)" % [JSON.stringify(s.spots), fall.x, fall.z])
	var tapes := 0
	for f in s.crew.floor:
		tapes += 1
		t.check(f.at.level == 0 and absf(f.at.x - fall.x) < 0.02 and absf(f.at.z - fall.z) < 0.02, "their tape lies on the floor below, where they landed (%.2f, %.2f, level %d)" % [f.at.x, f.at.z, f.at.level])
	t.eq(tapes, 1, "their tape dropped there for the crew to fetch")
	t.eq(_player(s, "a").status, &"ok", "the other player is untouched")
	t.check(s.phase != &"ended" and _of(evs, "wiped").is_empty(), "no wipe while another is up")
	t.eq(_cues(evs, "fall").size(), 1, "a fall is heard below")
	t.eq(_cues(evs, "fall")[0]["level"], 0, "on the floor below")
	t.eq(StringName(_rec(s)["state"]), &"hole", "the hole stays")

func test_the_hole_is_solid(t: T) -> void:
	var h := _hanging(&"annex", "dg8-solid")
	var s: Run.RunState = h[1]
	var rec := _rec(s)
	var side := int(h[2])
	var from := _point(rec, side, 2.0)
	var d: Vector2i = Trapdoor.SIDES[side]
	var b := from
	for k in 40:
		b = Run.move_in_run(s, b, -d.x * 0.1, -d.y * 0.1, 0.3)
	t.check(not Trapdoor.on_panel(rec, b, 1.0), "walking at the hole stops at its edge")
	t.check(absf((b.x - float(rec["x"])) * d.x + (b.z - float(rec["z"])) * d.y - 1.3) < 0.05, "a body's width from it")

# --- the residents ------------------------------------------------------------------------------------

func test_residents_unchanged_by_it(t: T) -> void:
	for place: StringName in [&"clinic", &"annex"]:
		var digests: Array[String] = []
		# A seed whose floor has a trapdoor.
		var seed := ""
		for i in 30:
			var pf: Array = _place_floor(place, "dg8-resident-%s-%d" % [place, i])
			if not (pf[2] as Array).is_empty():
				seed = "dg8-resident-%s-%d" % [place, i]
				break
		for kinds: Array in [[], ["trapdoor"]]:
			var r := _rules(place, kinds, true)
			var s := r.prepare(Run.create_run(seed, ["a", "b"] as Array[String]))
			# The resident wakes early, so it hunts through most of the minute watched.
			s = Run.with_tuning(s, {&"resident.wake_after": 15.0})
			var parts: PackedStringArray = []
			var park := {"a": Move.body_at_cell(s.plan, s.plan.landing), "b": Move.body_at_cell(s.plan, s.plan.landing)}
			for k in 1200:
				s = r.step(s, _inputs(s, park), DT).state
				if k % 20 == 0:
					parts.append("%.3f,%.3f,%d,%s" % [s.orderly.body.x, s.orderly.body.z, s.orderly.body.level, str(s.orderly.mode)])
					if s.seek != null:
						var m: Run.Seek.MinderState = s.seek.minder
						parts.append("%.4f,%s,%.3f,%.3f" % [s.seek.anger, str(m.mode), m.body.x, m.body.z])
			if not kinds.is_empty():
				# Not vacuous: the trapdoor really is on this floor in the second run.
				t.check(s.dangers != null and not _rec(s).is_empty(), "%s: the floor with it on has its trapdoor" % place)
			digests.append("|".join(parts))
		t.eq(digests[1], digests[0], "%s: nobody touches it: the resident does exactly what it does without it" % place)

func test_joined_check_refuses_a_cut(t: T) -> void:
	# Every upper room cell whose loss would leave some place unreachable (a doorway cell before a dead-end room, say)
	# is refused by the placement's own check, measured here independently.
	var found := 0
	var wrong := 0
	for place: StringName in [&"clinic", &"annex"]:
		for i in (1 if t.quick else 3):
			var plan := Places.generate("dg8-cut-%s-%d" % [place, i], DEPTH[place], Places.FULL)
			var before := Floor.distances_from(plan, plan.landing)
			for y in plan.height:
				for x in plan.width:
					if Floor.cell_at(plan, 1, x, y) != Floor.ROOM or Floor.room_id_at(plan, 1, x, y) < 0:
						continue
					var gone := Floor.pos_index(plan, Floor.Pos.make(1, x, y))
					if before[gone] < 0:
						continue
					var cut := plan.copy()
					var up: Array = (plan.cells[1] as Array).duplicate()
					up[y * plan.width + x] = Floor.VOID
					cut.cells = [plan.cells[0], up]
					var after := Floor.distances_from(cut, cut.landing)
					var splits := false
					for k in before.size():
						if k != gone and before[k] >= 0 and after[k] < 0:
							splits = true
							break
					if splits:
						found += 1
						if Trapdoor.keeps_joined(plan, Vector2i(x, y), before):
							wrong += 1
	t.check(found > 0, "upper room cells whose loss would cut the floor exist (%d)" % found)
	t.eq(wrong, 0, "and the placement's check refuses every one")

# --- the view -----------------------------------------------------------------------------------------

func test_view_follows_the_record(t: T) -> void:
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	# The test's own camera above the patch: a view left queued for freeing by an earlier test in the same engine (the
	# runner draws no frame between tests) may still hold the current camera, and one below the floor would turn the
	# hanging figure's arms down.
	var above_cam := Camera3D.new()
	root.add_child(above_cam)
	above_cam.global_position = Vector3(5.0, 4.8, 9.0)
	above_cam.make_current()
	for place: String in ["clinic", "annex", "playroom"]:
		var v: Node3D = View.new()
		root.add_child(v)
		v.position = Vector3(5.0, 3.2, 7.0)
		var rec :={"id": 3, "kind": "trapdoor", "x": 5.0, "y": 3.2, "z": 7.0, "level": 1, "yaw": 0.0, "state": "intact", "since": 10.0, "n": [0, 0, 8.0]}
		v.call("build", rec, {"place": place, "floor_seed": "dg8-view", "depth": 1})
		var hole: MeshInstance3D = v.get("_hole")
		t.check(not hole.visible, "%s: intact, no hole drawn" % place)
		var hiss: AudioStreamPlayer3D = v.get("_hiss")
		t.eq(hiss.max_distance, 8.0, "%s: the draught is heard as far as the record says" % place)
		t.check(hiss.stream is AudioStreamWAV and (hiss.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s: and loops" % place)
		var cracked := rec.duplicate()
		cracked["state"] = "cracked"
		cracked["since"] = 12.0
		v.call("changed", cracked, rec, 12.5)
		t.eq(float((v.get("_panel_mat") as ShaderMaterial).get_shader_parameter("sag")), 1.0, "%s: cracked, the panel sags" % place)
		var open := cracked.duplicate()
		open["state"] = "open"
		open["n"] = [2, 1, 8.0]
		v.call("changed", open, cracked, 14.0)
		t.check(hole.visible and (v.get("_after") as Node3D).visible and not (v.get("_before") as Node3D).visible, "%s: open, the black hole and its broken edges" % place)
		t.check((v.get("_under_after") as Node3D).visible and (v.get("_under_after") as Node3D).get_child_count() > 0, "%s: and the broken patch under the ceiling below" % place)
		t.eq(float((v.get("_under_mat") as ShaderMaterial).get_shader_parameter("broken")), 1.0, "%s: the ceiling below is broken" % place)
		# A player hanging on its east edge (the pinned body as the rules hold it): the crew's own figure hangs there,
		# chest to the lip, head and hands over the floor, legs down through the ceiling below; the game's own downed
		# figure of that player (others_view.gd's Crew_<id>) is hidden meanwhile, and shown again after.
		var base: Node3D = load("res://client/dangers/dangers_view.gd").new()
		root.add_child(base)
		var others := OthersView.new()
		root.add_child(others)
		others.update(0.016, [{"id": "b", "index": 1, "x": 5.8, "y": 3.2 - Trapdoor.HANG_DROP, "z": 7.0, "yaw": 0.0, "gait": "walk", "raised": false, "status": "down"}], Vector3(0, 10, 0))
		var crew_b: CrewView = others.figures["b"]["view"]
		base.set("block", {"pins": [["b", "ledge", 5.8, 3.2 - Trapdoor.HANG_DROP, 7.0, 3]]})
		v.set("base", base)
		v.call("frame", open, 14.1, 0.016)
		var figs: Dictionary = v.get("_figures")
		var fig: CrewView = figs.get("b")
		t.check(fig != null and fig.visible, "%s: the hanging player's figure is drawn" % place)
		if fig != null:
			var sk := fig.skel
			var head := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin
			var hand_l := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
			var hand_r := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand")).origin
			var foot := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftFoot")).origin
			var lip_x := 5.0 + 1.0
			t.check(head.y > 3.2 + 0.1 and head.y < 3.2 + 0.5, "%s: head over the floor (%.2f m)" % [place, head.y - 3.2])
			t.check(absf(head.x - lip_x) < 0.35, "%s: at the east lip (head %.2f from it)" % [place, head.x - lip_x])
			for hand: Vector3 in [hand_l, hand_r]:
				t.check(hand.x > lip_x + 0.1 and absf(hand.y - 3.2) < 0.12, "%s: a hand on the floor beyond the lip (%.2f out, %.2f up)" % [place, hand.x - lip_x, hand.y - 3.2])
			t.check(foot.y < 3.2 - 1.0 and foot.x < lip_x, "%s: legs down through the hole (foot %.2f under the floor)" % [place, 3.2 - foot.y])
			# Forearms flat on the floor beyond the lip (elbow and hand at one height, both on the floor), the hands palm
			# down, so the arms read as arms on a ledge, not as legs.
			for side: String in ["Left", "Right"]:
				var el := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(side + "ForeArm")).origin
				var hg := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(side + "Hand"))
				t.check(absf(el.y - hg.origin.y) < 0.06 and el.y - 3.2 < 0.12 and el.x > lip_x - 0.08, "%s: %s forearm flat on the floor at the lip (elbow %.2f up, %.2f out; hand %.2f up)" % [place, side, el.y - 3.2, el.x - lip_x, hg.origin.y - 3.2])
				t.check(hg.basis.z.normalized().dot(Vector3.DOWN) > 0.9, "%s: %s hand palm down (%.2f)" % [place, side, hg.basis.z.normalized().dot(Vector3.DOWN)])
				t.check(absf(hg.origin.z - 7.0) < absf(el.z - 7.0) + 0.02, "%s: %s forearm angled in along the lip" % [place, side])
			# A friend's pull under way (from the record): the figure rises with the bar, up to PULL_RISE at its end.
			var low := fig.global_position.y
			var pulling := open.duplicate()
			pulling["n"] = [2, 1, 8.0, 14.0, 17.0, 5.8, 7.0]
			v.call("frame", pulling, 15.5, 0.016)
			t.check(absf(fig.global_position.y - low - 0.5 * float(View.get_script_constant_map()["PULL_RISE"])) < 0.01, "%s: half way through the pull, half risen (%.2f m)" % [place, fig.global_position.y - low])
			var other := open.duplicate()
			other["n"] = [2, 1, 8.0, 14.0, 17.0, 3.0, 7.0]
			v.call("frame", other, 15.5, 0.016)
			t.check(absf(fig.global_position.y - low) < 0.01, "%s: a pull of someone else lifts nobody here" % place)
			v.call("frame", open, 15.6, 0.016)
		# The base hides the game's own lying figure of them while this view draws them (draws_pinned).
		t.check(bool(v.call("draws_pinned", ["b", "ledge", 5.8, 2.9, 7.0, 3])) and not bool(v.call("draws_pinned", ["b", "hang", 5.8, 2.9, 7.0, 3])), "%s: the view draws a ledge player itself (the base hides the game's own figure)" % place)
		# Seen from the floor below, the figure hangs arms down (its arms on the floor above would show through the
		# ceiling's plane there); seen from above again, its arms are back over the lip.
		var below_cam := Camera3D.new()
		root.add_child(below_cam)
		below_cam.global_position = Vector3(5.0, 1.6, 9.0)
		below_cam.make_current()
		v.call("frame", open, 14.12, 0.016)
		if fig != null:
			var hy := (fig.skel.global_transform * fig.skel.get_bone_global_pose(fig.skel.find_bone("LeftHand")).origin).y
			t.check(hy < 3.2 - 0.3, "%s: from below, arms down (hand %.2f m under the floor)" % [place, 3.2 - hy])
		below_cam.free()
		above_cam.make_current()
		v.call("frame", open, 14.13, 0.016)
		if fig != null:
			var hy2 := (fig.skel.global_transform * fig.skel.get_bone_global_pose(fig.skel.find_bone("LeftHand")).origin).y
			t.check(absf(hy2 - 3.2) < 0.12, "%s: from above again, hands on the floor (%.2f)" % [place, hy2 - 3.2])
		# On their own screen, no figure: their camera is at its head.
		base.set("me", "b")
		v.call("frame", open, 14.15, 0.016)
		t.check(fig != null and not fig.visible, "%s: not drawn on the hanging player's own screen" % place)
		base.set("me", "")
		base.set("block", {"pins": []})
		v.call("frame", open, 14.2, 0.016)
		t.check((v.get("_figures") as Dictionary).is_empty(), "%s: gone when nobody hangs" % place)
		others.free()
		v.call("event", {"type": "dangerCue", "cue": "give", "t": 14.2, "x": 5.0, "y": 3.2, "z": 7.0, "id": 3}, 14.2)
		var cue_far := -1.0
		var cue_max := 1.0
		for ch: Node in v.get_children():
			if ch is AudioStreamPlayer3D and (ch as AudioStreamPlayer3D).stream == View.call("cue_stream", "give", place):
				cue_far = (ch as AudioStreamPlayer3D).max_distance
				cue_max = (ch as AudioStreamPlayer3D).max_db
		t.check(cue_far == 24.0 and cue_max == 0.0, "%s: giving way plays in the mix (max_db 0) and carries 24 m (%.0f)" % [place, cue_far])
		v.queue_free()
		base.queue_free()
	above_cam.free()
	for cue: String in ["creak_soft", "crack", "give", "sag", "pull", "fall"]:
		for place: String in ["clinic", "playroom"]:
			var st: AudioStream = View.call("cue_stream", cue, place)
			t.check(st != null and st.get_length() > 0.1, "%s on the %s has a sound (%.2f s)" % [cue, place, st.get_length() if st != null else 0.0])
	t.check(View.call("cue_stream", "nothing", "clinic") == null, "an unknown cue has none")
	# Every made sound sits in the game's mix: no clipping, peak under -1 dBFS, loudness in its category's band.
	var KV: GDScript = load("res://client/dangers/kind_view.gd")
	var loud: Dictionary = View.get_script_constant_map()["LOUD"]
	for name: String in loud:
		var m: Dictionary = KV.call("measure", View.call("_sound", name))
		var cat := &"room" if name == "hiss" or name == "grit_loop" else &"effect"
		t.check(KV.call("in_band", m, cat), "%s sits in the %s band (loudness %.1f dBFS, peak %.1f, clipped %d)" % [name, cat, m["loud_db"], m["peak_db"], m["clipped"]])
	# The draught is steady (a breath swells; this must not): its loudness over 0.4 s windows varies under 4 dB.
	var hiss: AudioStreamWAV = View.call("_sound", "hiss")
	var win := int(0.4 * hiss.mix_rate)
	var lo := INF
	var hi := -INF
	var i0 := 0
	while i0 + win <= hiss.data.size() / 2:
		var sum := 0.0
		for i in range(i0, i0 + win):
			var v := hiss.data.decode_s16(i * 2) / 32768.0
			sum += v * v
		var db := 10.0 * log(sum / win) / log(10.0)
		lo = minf(lo, db)
		hi = maxf(hi, db)
		i0 += win
	t.check(hi - lo < 4.0, "the draught is steady, not a breath (%.1f dB between its quietest and loudest 0.4 s)" % (hi - lo))
	# The crack's splinters are low-passed and it is kept well under full scale, so its true peak stays under -1 dBTP.
	var cm: Dictionary = KV.call("measure", View.call("_sound", "crack"))
	t.check(float(cm["peak_db"]) <= -4.0, "the crack's peak is at most -4 dBFS (%.1f)" % float(cm["peak_db"]))
	# Cues carry a room or a wing, never the whole floor.
	var far: Dictionary = View.get_script_constant_map()["CUE_FAR"]
	for cue: String in far:
		t.check(float(far[cue]) <= 24.0, "%s carries at most 24 m (%.0f)" % [cue, far[cue]])

# --- live settings ------------------------------------------------------------------------------------

func test_setting_trapdoor_count(t: T) -> void:
	var most := 0
	for i in 6:
		most = maxi(most, (_place_floor(&"annex", "dg8-count-%d" % i, {&"danger.trapdoor.count": 2.0})[2] as Array).size())
	t.eq(most, 2, "danger.trapdoor.count 2: two on a floor")
	t.eq((_place_floor(&"annex", "dg8-count-0", {&"danger.trapdoor.count": 0.0})[2] as Array).size(), 0, "count 0: none")

func test_setting_trapdoor_min_steps(t: T) -> void:
	# The upper storeys start some way from the lift, so the setting is measured on the cells it leaves.
	var fewer := 0
	var too_near := 0
	for i in 4:
		var a := _place_floor(&"annex", "dg8-min-%d" % i, {&"danger.trapdoor.min_steps": 30.0})
		var b := _place_floor(&"annex", "dg8-min-%d" % i)
		var pa: Api.Place = a[1]
		var ca := Trapdoor.candidates(pa)
		if ca.size() < Trapdoor.candidates(b[1]).size():
			fewer += 1
		var plan: Floor.FloorPlan = a[0]
		for c: Vector2i in ca:
			if pa.lift_steps[Floor.pos_index(plan, Floor.Pos.make(1, c.x, c.y))] < 30:
				too_near += 1
	t.eq(too_near, 0, "danger.trapdoor.min_steps 30: no cell nearer the lift than 30 cells is a candidate")
	t.check(fewer > 0, "and it leaves fewer cells than the game's 6 (on %d of 4 floors)" % fewer)

func test_setting_trapdoor_strikes(t: T) -> void:
	var rs := _run(&"clinic", "dg8-strikes", ["a", "b"] as Array[String], {&"danger.trapdoor.strikes": 1.0})
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var out1 := _walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]})
	var s: Run.RunState = out1[0]
	t.check(not _pinned(s, "a") and StringName(_rec(s)["state"]) == &"cracked" and _cues(out1[1], "crack").size() == 1,
		"danger.trapdoor.strikes 1 is never taken below 2: the first walker only cracks it (there is always a crack first)")
	var rs3 := _run(&"clinic", "dg8-strikes", ["a", "b"] as Array[String], {&"danger.trapdoor.strikes": 3.0})
	var s3: Run.RunState = rs3[1]
	for id: String in ["a", "b"]:
		s3 = _walk(rs3[0], s3, {id: [sides[0], sides[1], &"walk"]})[0]
	t.check(not _pinned(s3, "b") and StringName(_rec(s3)["state"]) == &"cracked", "3: the second walker only cracks it more")

func test_setting_trapdoor_hiss_r(t: T) -> void:
	var rs := _run(&"clinic", "dg8-hiss", ["a", "b"] as Array[String], {&"danger.trapdoor.hiss_r": 12.0})
	t.eq(float(_rec(rs[1])["n"][2]), 12.0, "danger.trapdoor.hiss_r 12 m: the screens hear the draught 12 m off")
	# The least a host may set still gives a sprinter (5 m/s) a second of draught before the patch's edge (1 m in).
	var row := Settings.row(&"danger.trapdoor.hiss_r")
	t.check((row.lo - 1.0) / 5.0 >= 1.0 - 1e-9, "its least (%.0f m) is heard a second before a sprinter reaches the edge" % row.lo)

func test_setting_trapdoor_crack_loud(t: T) -> void:
	var rs := _run(&"clinic", "dg8-crackloud", ["a", "b"] as Array[String], {&"danger.trapdoor.crack_loud": 10.0})
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var out := _walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]})
	var n := _of(out[1], "dangerNoise")
	t.check(n.size() == 1 and float(n[0]["loud"]) == 10.0, "danger.trapdoor.crack_loud 10 m: the crack carries 10 m")

func test_setting_trapdoor_open_loud(t: T) -> void:
	var found := false
	var rs := _run(&"clinic", "dg8-openloud", ["a", "b"] as Array[String], {&"danger.trapdoor.open_loud": 20.0})
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var s: Run.RunState = _wait(rs[0], _walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]})[0], Trapdoor.CRACK_GRACE)
	var out := _walk(rs[0], s, {"b": [sides[0], sides[1], &"walk"]}, 0.2, {"a": _point(_rec(s), sides[1], 2.6)})
	for e: Dictionary in _of(out[1], "dangerNoise"):
		found = found or float(e["loud"]) == 20.0
	t.check(found, "danger.trapdoor.open_loud 20 m: giving way carries 20 m")

func test_setting_trapdoor_lip(t: T) -> void:
	var rs := _run(&"clinic", "dg8-lip", ["a", "b"] as Array[String], {&"danger.trapdoor.lip": 9.0})
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var s: Run.RunState = _wait(rs[0], _walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]})[0], Trapdoor.CRACK_GRACE)
	var out := _walk(rs[0], s, {"b": [sides[0], sides[1], &"walk"]}, 0.2, {"a": _point(_rec(s), sides[1], 2.6)})
	var pin := _of(out[1], "dangerPinned")
	t.check(pin.size() == 1 and absf(float(pin[0]["until"]) - float(pin[0]["t"]) - 9.0) < 1e-6, "danger.trapdoor.lip 9 s: they hang 9 s")
	# Never shorter than the pull plus 2 s: a 3 s lip is not settable (a friend could never save them).
	var rs2 := _run(&"clinic", "dg8-lip", ["a", "b"] as Array[String], {&"danger.trapdoor.lip": 3.0})
	var s2: Run.RunState = _wait(rs2[0], _walk(rs2[0], rs2[1], {"a": [sides[0], sides[1], &"walk"]})[0], Trapdoor.CRACK_GRACE)
	var pin2 := _of(_walk(rs2[0], s2, {"b": [sides[0], sides[1], &"walk"]}, 0.2, {"a": _point(_rec(s2), sides[1], 2.6)})[1], "dangerPinned")
	var held := float(pin2[0]["until"]) - float(pin2[0]["t"]) if not pin2.is_empty() else -1.0
	t.check(held >= 3.0 + Trapdoor.LIP_OVER_PULL - 1e-6, "lip 3 s asked: they hang at least the pull plus 2 s (%.1f s)" % held)

func test_setting_trapdoor_crack_grace(t: T) -> void:
	# A second walker entering about 2 s after the crack: inside a 3 s grace it only creaks; with the default 1.5 s
	# it gives way.
	for g: float in [3.0, Trapdoor.CRACK_GRACE]:
		var rs := _run(&"clinic", "dg8-grace", ["a", "b", "c"] as Array[String], {&"danger.trapdoor.crack_grace": g})
		var sides := _open_sides(rs[1], _rec(rs[1]))
		var s: Run.RunState = _walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]}, 0.0)[0]
		var since := float(_rec(s)["since"])
		s = _wait(rs[0], s, 2.0 - (s.t - since) - 0.27)
		s = _walk(rs[0], s, {"b": [sides[0], sides[1], &"walk"]}, 0.2, {"a": _point(_rec(s), sides[1], 2.6)})[0]
		if g > 2.5:
			t.check(not _pinned(s, "b") and StringName(_rec(s)["state"]) == &"cracked", "danger.trapdoor.crack_grace 3 s: a walker 2 s after the crack only makes it creak")
		else:
			t.check(_pinned(s, "b"), "the default %.1f s: a walker 2 s after the crack goes over" % g)

func test_setting_trapdoor_failsafe_hold(t: T) -> void:
	var rs := _run(&"clinic", "dg8-hold", ["a"] as Array[String], {&"danger.trapdoor.failsafe_hold": 2.0})
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var s: Run.RunState = _walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]}, 1.0)[0]
	var out := _walk(rs[0], s, {"a": [sides[0], sides[1], &"walk"]}, 2.5)
	var st := _of(out[1], "dangerStumble")
	t.check(st.size() == 1 and absf(float(st[0]["until"]) - float(st[0]["t"]) - 2.0) < 1e-6, "danger.trapdoor.failsafe_hold 2 s: held 2 s when it will not take them")

## Once the patch is broken, a fitting of the level hung under the ceiling below it (a lamp's panel) is hidden, so it is
## never drawn inside the black of the hole; a fitting a step away, and anything on the floor above, stay; mended (the
## test channel forcing it back), the fitting shows again.
func test_a_lamp_under_the_patch_is_hidden_while_broken(t: T) -> void:
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var level := Node3D.new()
	root.add_child(level)
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.03, 1.2)
	var lamp := MeshInstance3D.new()
	lamp.mesh = box
	level.add_child(lamp)
	lamp.global_position = Vector3(5.3, 3.18, 7.2)
	var far := MeshInstance3D.new()
	far.mesh = box
	level.add_child(far)
	far.global_position = Vector3(8.0, 3.18, 7.0)
	# A long lamp whose middle is outside the cell but whose end reaches over the hole.
	var long := BoxMesh.new()
	long.size = Vector3(1.2, 0.03, 0.6)
	var edge := MeshInstance3D.new()
	edge.mesh = long
	level.add_child(edge)
	edge.global_position = Vector3(5.0 + 1.25, 3.18, 7.0)
	var spot := PlaneMesh.new()
	spot.size = Vector2(0.8, 0.8)
	var decal := MeshInstance3D.new()
	decal.mesh = spot
	level.add_child(decal)
	decal.global_position = Vector3(5.0, 3.205, 7.0)
	var v: Node3D = View.new()
	level.add_child(v)
	v.position = Vector3(5.0, 3.2, 7.0)
	var rec := {"id": 3, "kind": "trapdoor", "x": 5.0, "y": 3.2, "z": 7.0, "level": 1, "yaw": 0.0, "state": "intact", "since": 10.0, "n": [0, 0, 8.0]}
	v.call("build", rec, {"place": "clinic", "floor_seed": "dg8-lamp", "depth": 1, "level": level})
	t.check(lamp.visible, "intact: the lamp under the patch is drawn")
	var open := rec.duplicate()
	open["state"] = "open"
	open["since"] = 12.0
	v.call("changed", open, rec, 12.5)
	t.check(not lamp.visible, "broken: the lamp under the patch is hidden")
	t.check(not edge.visible, "and a lamp whose end reaches over the hole, its middle outside the cell")
	t.check(far.visible, "a lamp a step away stays")
	t.check(decal.visible, "a mark on the floor above stays")
	var mended := open.duplicate()
	mended["state"] = "cracked"
	mended["since"] = 14.0
	v.call("changed", mended, open, 14.5)
	t.check(lamp.visible and edge.visible, "forced back to cracked: the lamps show again")
	level.queue_free()

## Once cracked, the cracks run out unevenly, from the floor seed and the record (the same on every screen), so the split
## floor never reads as an even star of legs round a dark body, a figure or a letter: a split right across it, bent at a
## start a little off the middle, and one shorter branch leaving one arm at a shallow angle outside the split's middle
## third, each 0.30 to 0.42 of the patch long.
func test_the_cracks_run_out_unevenly(t: T) -> void:
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var counts := {}
	var worst_len := 1.0
	var worst_gap := 1.0
	for i in 60:
		var cr: Dictionary = View.call("crack_pattern", "dg8-cracks-%d" % i, i % 3)
		var lens: Array = cr["len"]
		var angs: Array = cr["ang"]
		var n := lens.size()
		counts[n] = true
		t.check(n == 3 and angs.size() == n and (cr["start"] as Array).size() == n, "seed %d: a split and a branch (%d)" % [i, n])
		var lo := 1.0
		var hi := 0.0
		for x: float in lens:
			lo = minf(lo, x)
			hi = maxf(hi, x)
		var from: Vector2 = cr["from"]
		t.check(lo >= 0.30 - 1e-6 and hi <= 0.42 + 1e-6, "seed %d: each 0.30 to 0.42 long (%.2f to %.2f)" % [i, lo, hi])
		t.check(from.length() >= 0.06 - 1e-6 and from.length() <= 0.1 + 1e-6, "seed %d: starting a little off the middle (%.3f)" % [i, from.length()])
		worst_len = minf(worst_len, hi - lo)
		# The split: two arms nearly opposite (bent 0.15 to 0.35 rad off straight).
		var bend := absf(wrapf(float(angs[1]) - float(angs[0]) - PI, -PI, PI))
		t.check(bend >= 0.15 - 1e-6 and bend <= 0.35 + 1e-6, "seed %d: the split bends %.2f rad" % [i, bend])
		# The branch leaves one arm at a shallow angle, never from the split's middle third.
		var par := int(cr["parent"][2])
		var at := float(cr["at"][2])
		var off := absf(wrapf(float(angs[2]) - float(angs[par]), -PI, PI))
		t.check(par == 0 or par == 1, "seed %d: the branch leaves an arm" % i)
		t.check(off >= 0.45 - 1e-6 and off <= 0.7 + 1e-6, "seed %d: at a shallow angle (%.2f rad)" % [i, off])
		t.check(at > (float(lens[0]) + float(lens[1])) / 6.0 and at <= float(lens[par]) - 0.1, "seed %d: outside the split's middle third (%.2f along)" % [i, at])
		worst_gap = minf(worst_gap, off)
		t.eq(View.call("crack_pattern", "dg8-cracks-%d" % i, i % 3), cr, "seed %d: the same pattern again" % i)
	t.check(worst_len >= 0.05, "the branch is always clearly shorter than the split (worst %.2f)" % worst_len)
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var v: Node3D = View.new()
	root.add_child(v)
	var rec := {"id": 2, "kind": "trapdoor", "x": 5.0, "y": 3.2, "z": 7.0, "level": 1, "yaw": 0.0, "state": "intact", "since": 10.0, "n": [0, 0, 8.0]}
	v.call("build", rec, {"place": "clinic", "floor_seed": "dg8-cracks-view", "depth": 1})
	var m: ShaderMaterial = v.get("_panel_mat")
	var want: Dictionary = View.call("crack_pattern", "dg8-cracks-view", 2)
	t.eq(int(m.get_shader_parameter("cracks")), (want["len"] as Array).size(), "the view draws that many cracks")
	var lens2: PackedFloat32Array = m.get_shader_parameter("crack_len")
	var angs2: PackedFloat32Array = m.get_shader_parameter("crack_ang")
	t.check(lens2.size() == 7 and absf(lens2[0] - float(want["len"][0])) < 1e-6 and absf(angs2[1] - float(want["ang"][1])) < 1e-6, "with those lengths and directions")
	t.eq(m.get_shader_parameter("crack_from"), want["from"], "from that start")
	# Each of the view's shaders compiles (the headless server compiles shader code; a failed one lists no uniforms).
	for key: String in ["PANEL_SHADER", "HOLE_SHADER", "UNDER_SHADER"]:
		var sh := Shader.new()
		sh.code = str(View.get_script_constant_map()[key])
		t.check(not sh.get_shader_uniform_list().is_empty(), "%s compiles" % key)
	v.queue_free()

## The Annex: its tile is drawn clearly darker than the carpet round it, the folded corner's backing is a mid brown that
## glows at half the floor's own light (it never reads as white paper); the Clinic's tide lines are a soft brown, never
## the darkest tone on the patch (the cracks own that).
func test_the_annex_tile_reads_and_the_stain_is_brown(t: T) -> void:
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var v: Node3D = View.new()
	root.add_child(v)
	var rec := {"id": 1, "kind": "trapdoor", "x": 5.0, "y": 3.2, "z": 7.0, "level": 1, "yaw": 0.0, "state": "intact", "since": 10.0, "n": [0, 0, 8.0]}
	v.call("build", rec, {"place": "annex", "floor_seed": "dg8-annex-tile", "depth": 3})
	var m: ShaderMaterial = v.get("_panel_mat")
	t.check(float(m.get_shader_parameter("tile_dark")) >= 0.36, "the tile's dark cover is at least 0.36 (%.2f)" % float(m.get_shader_parameter("tile_dark")))
	var back: StandardMaterial3D = null
	var stack: Array[Node] = [v]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D and (n as MeshInstance3D).material_override is StandardMaterial3D:
			var sm := (n as MeshInstance3D).material_override as StandardMaterial3D
			if sm.has_meta(&"backing"):
				back = sm
			if sm.has_meta(&"carpet_top"):
				t.check(sm.albedo_color.get_luminance() <= 0.45 and sm.emission.get_luminance() <= 0.45, "the folded top is tinted to the carpet (%s)" % str(sm.albedo_color))
	t.check(back != null, "the folded corner shows its backing")
	if back != null:
		var c := back.albedo_color
		t.check(c.get_luminance() <= 0.26 and c.r > c.b, "the backing is a mid brown (%.2f, %.2f, %.2f)" % [c.r, c.g, c.b])
		t.check(back.emission_energy_multiplier <= 0.41 * 0.5 + 1e-6, "and glows at half the floor's light (%.2f)" % back.emission_energy_multiplier)
	v.queue_free()
	var code := str(View.get_script_constant_map()["PANEL_SHADER"])
	var cover := code.get_slice("const float TIDE_COVER = ", 1).get_slice(";", 0)
	t.check(cover.is_valid_float() and float(cover) <= 0.25, "the Clinic's tide lines cover at most 0.25 (%s)" % cover)
	t.check(code.contains("vec3(0.3, 0.19, 0.08), tide * TIDE_COVER"), "in a soft brown")

## The Annex's ceiling below: its sagging tile and its damp patch are exactly the middle tile of the ceiling's own grid
## over the cell (annex_view.gd's ceiling: a grid line every 21 of 64 pixels to a 2 m cell), not a square across four.
func test_the_annex_ceiling_tile_sits_on_its_grid(t: T) -> void:
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var ct: Vector2 = View.call("annex_ceiling_tile", 2.0)
	var line := 2.0 * 21.0 / 64.0
	t.check(absf(ct.y - line) < 1e-6, "one tile is %.3f m" % ct.y)
	# The tile's edges, measured from the cell's corner, fall on two of the grid's lines.
	var lo := 1.0 + ct.x - ct.y * 0.5
	var hi := 1.0 + ct.x + ct.y * 0.5
	t.check(absf(lo - line) < 1e-6 and absf(hi - 2.0 * line) < 1e-6, "its edges are on the grid's lines (%.3f, %.3f)" % [lo, hi])
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var v: Node3D = View.new()
	root.add_child(v)
	var rec := {"id": 1, "kind": "trapdoor", "x": 5.0, "y": 3.2, "z": 7.0, "level": 1, "yaw": 0.0, "state": "intact", "since": 10.0, "n": [0, 0, 8.0]}
	v.call("build", rec, {"place": "annex", "floor_seed": "dg8-annex-ceil", "depth": 3})
	var m: ShaderMaterial = v.get("_under_mat")
	t.check(absf(float(m.get_shader_parameter("tile_half")) - ct.y * 0.25) < 1e-6, "the damp patch is that one tile")
	var sag: MeshInstance3D = (v.get("_under_before") as Node3D).get_child(0)
	t.check(absf((sag.mesh as BoxMesh).size.x - (ct.y - 0.03)) < 1e-6 and absf(sag.position.x - ct.x) < 1e-6, "and so is the sagging tile")
	v.queue_free()

## A friend who lets go before the bar is full: the record drops the pull, so the hanging figure sinks back on every
## screen.
func test_a_pull_let_go_is_dropped_from_the_record(t: T) -> void:
	var h := _hanging(&"clinic", "dg8-letgo")
	var r: HostRules = h[0]
	var s: Run.RunState = h[1]
	var stand := Trapdoor.stand_body(_rec(s), int(h[2]), 1.0, Trapdoor.STAND_ASIDE)
	var friend := Move.Body.make(stand.x, stand.z, 1, Move.LEVEL_HEIGHT)
	for _k in roundi(1.0 / DT):
		s = r.step(s, _inputs(s, {"a": friend}, {}, {"a": true}), DT).state
	t.check(float(_rec(s)["n"][3]) >= 0.0, "holding F: a pull under way")
	for _k in roundi(0.3 / DT):
		s = r.step(s, _inputs(s, {"a": friend}, {}, {"a": false}), DT).state
	t.check(_pinned(s, "b") and float(_rec(s)["n"][3]) < 0.0, "let go: still hanging, and no pull")

## A cracked patch sounds worse than an intact one (for a crewmate who never heard the crack): its draught louder and
## grit trickling through it; intact and open, no grit. Sound only (no noise a resident hears: see crack's own test).
func test_a_cracked_patch_sounds_worse(t: T) -> void:
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	for place: String in ["clinic", "annex"]:
		var v: Node3D = View.new()
		root.add_child(v)
		var rec := {"id": 1, "kind": "trapdoor", "x": 5.0, "y": 3.2, "z": 7.0, "level": 1, "yaw": 0.0, "state": "intact", "since": 10.0, "n": [0, 0, 8.0]}
		v.call("build", rec, {"place": place, "floor_seed": "dg8-cracked-sound", "depth": 1})
		var hiss: AudioStreamPlayer3D = v.get("_hiss")
		var grit: AudioStreamPlayer3D = v.get("_grit_loop")
		var quiet := hiss.volume_db
		t.check(grit != null and grit.volume_db <= -60.0, "%s: intact, no grit" % place)
		var cracked := rec.duplicate()
		cracked["state"] = "cracked"
		cracked["since"] = 12.0
		v.call("changed", cracked, rec, 12.5)
		# The base's wall check re-applies each loop's level a few times a second: it keeps the new one.
		v.call("wall_check", 1.0e6)
		t.check(hiss.volume_db >= quiet + 2.5, "%s: cracked, the draught is louder, also after the wall check (%.1f against %.1f dB)" % [place, hiss.volume_db, quiet])
		t.check(grit != null and grit.volume_db > -30.0 and grit.stream is AudioStreamWAV and (grit.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s: and grit trickles through it" % place)
		var open := cracked.duplicate()
		open["state"] = "open"
		v.call("changed", open, cracked, 14.0)
		v.call("wall_check", 2.0e6)
		t.check(grit.volume_db <= -60.0, "%s: open, the grit stops (after the wall check too)" % place)
		v.queue_free()

## The first, free step is felt as well as heard: the one who cracks it is held a moment as the floor dips (where the
## base eases a lurch, their camera dips with it). Nobody else is held, and nothing else costs.
func test_the_crack_dips_under_the_step(t: T) -> void:
	var rs := _run(&"clinic", "dg8-dip", ["a", "b"] as Array[String])
	var sides := _open_sides(rs[1], _rec(rs[1]))
	var out := _walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]})
	var holds := _of(out[1], "dangerHold")
	t.check(holds.size() == 1 and str(holds[0]["playerId"]) == "a" and absf(float(holds[0]["until"]) - float(holds[0]["t"]) - Trapdoor.CRACK_HOLD) < 1e-6, "the one who cracked it is held %.1f s (%s)" % [Trapdoor.CRACK_HOLD, str(holds)])
	t.eq(StringName(_rec(out[0])["state"]), &"cracked", "and it only cracked")
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var v: Node = View.new()
	var dip: Vector2 = v.call("lurch", {"type": "dangerHold"})
	t.check(dip.y >= 1.5 and dip.y <= 4.0, "their camera dips %.1f degrees" % dip.y)
	t.eq(v.call("lurch", {"type": "dangerNoise"}), Vector2.ZERO, "nothing else lurches")
	v.free()

func test_setting_trapdoor_crack_hold(t: T) -> void:
	for want: float in [0.0, 0.6]:
		var rs := _run(&"clinic", "dg8-crackhold", ["a", "b"] as Array[String], {&"danger.trapdoor.crack_hold": want})
		var sides := _open_sides(rs[1], _rec(rs[1]))
		var holds := _of(_walk(rs[0], rs[1], {"a": [sides[0], sides[1], &"walk"]})[1], "dangerHold")
		if want == 0.0:
			t.eq(holds.size(), 0, "danger.trapdoor.crack_hold 0: nobody is held")
		else:
			t.check(holds.size() == 1 and absf(float(holds[0]["until"]) - float(holds[0]["t"]) - want) < 1e-6, "danger.trapdoor.crack_hold %.1f s: held that long" % want)

## On a real Annex floor the folded corner's top is the floor's own carpet material (tinted and lit as the carpet round
## it), never a pale stand-in.
func test_the_annex_corner_is_the_floors_own_carpet(t: T) -> void:
	var View: GDScript = load("res://client/dangers/trapdoor_view.gd")
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var holder := GDScript.new()
	holder.source_code = "extends RefCounted\nvar mat_floor: Material\n"
	holder.reload()
	var ann: RefCounted = holder.new()
	var carpet := ShaderMaterial.new()
	ann.set("mat_floor", carpet)
	var level := Node3D.new()
	level.set_meta("annex", ann)
	root.add_child(level)
	var v: Node3D = View.new()
	level.add_child(v)
	var rec := {"id": 1, "kind": "trapdoor", "x": 5.0, "y": 3.2, "z": 7.0, "level": 1, "yaw": 0.0, "state": "intact", "since": 10.0, "n": [0, 0, 8.0]}
	v.call("build", rec, {"place": "annex", "floor_seed": "dg8-corner", "depth": 3, "level": level})
	var found := 0
	var stack: Array[Node] = [v]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D and (n as MeshInstance3D).material_override == carpet:
			found += 1
	t.eq(found, 1, "the folded top is drawn with the floor's carpet")
	level.queue_free()

# ---------------------------------------------------------------------------------------------
# The same on the second skeleton (SK1; tests/plans.gd on_spine).

func test_placement_keeps_every_way_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_placement_keeps_every_way)
