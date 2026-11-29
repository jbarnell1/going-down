# Dangers: the bent sapling (kind snare), an active danger on the Arboretum. A young tree beside a path is bowed
# over and its crown pegged to the ground; a pale rope loop lies open on the path. While it is set it can be heard
# (screens play its strain within danger.snare.hum_r, sent in n[1]). An up player whose middle comes within
# danger.snare.loop_r of the loop at a walk or a sprint springs it: they are hung by the ankle under the crown (the
# base's hang: the run's own down, a crewmate's heal is the cut down, the down timer's out is the run's own) and the
# crack is a noise of danger.snare.spring_loud at the crown, made by them. A creep or a stand never springs it. The
# last player on their feet is never hung: the base refuses, the peg slips, the tree whips up empty (a noise at the
# crown made by nobody) and they stagger for danger.snare.slip_hold. A pinecone landing within danger.snare.cone_r of
# the loop springs it empty: the same noise, made by nobody. A hung player holding F kicks: a cue (no noise the
# resident hears) where they hang every danger.snare.kick_gap seconds (the first at once). If a hang leaves only one
# player on their feet, the spring is the slip's knock (danger.snare.slip_loud), not the crack. Once sprung, a
# sapling stays sprung for the floor. States: set -> holding -> sprung, or set -> sprung.
#
# Record: x, z the loop's middle on a path cell (gravel walk or worn moss, outside every landmark's clearing and the
# ring round it), yaw the direction from the loop to the tree's root (in a neighbouring cell of open ground, just past
# the path's edge; bowed, the trunk bends over the path above head height and its crown is held down in the air past
# the far edge by a line to a peg).
# n = [turn_s (seconds per slow turn on the rope: the slot the base reads for a hang), hum_r, loop_r, kick host time
# or -1, how, root distance, hang_feet]; how: 0 set, 1 a cone, 2 the peg slipped, 3 cut down, 4 let go (out),
# 5 holding. k = {victim, solid, kick (host time of the last kick), dx, dz (the root's direction)}.
extends "res://sim/dangers/kind.gd"

const Arboretum = preload("res://sim/arboretum.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Move = preload("res://sim/move.gd")
const Noises = preload("res://sim/noise.gd")
const Settings = preload("res://sim/settings.gd")

## The live settings' game values (sim/settings.gd rows danger.snare.*).
const COUNT := 2
const MIN_STEPS := 8
const SPACING := 10.0
const LAMP_CLEAR := 4.0
const LOOP_R := 0.5
## A player's body radius (net/session.gd PLAYER_RADIUS). The loop is drawn at exactly loop_r, the line a body's
## middle must cross to be taken: standing with your feet outside the rope you see is always safe.
const BODY := 0.3
const HUM_R := 10.0
const SPRING_LOUD := 14.0
const SLIP_HOLD := 1.0
## The peg slipping (the last one up is never taken): a knock at the tree's root as loud as a heal or a drop, not the
## crack, so the stagger is the cost and not a call to the Groundskeeper.
const SLIP_LOUD := 6.0
const KICK_GAP := 1.5
const CONE_R := 0.8
const HANG_FEET := 2.1
const TURN_S := 20.0
## The tree's root, metres from the loop's middle into the neighbouring cell (just past the path's edge: the bowed
## trunk arches over the path above head height, its crown pegged at the far edge); how far the sprung crown leans back
## over the path; the crown's height sprung; the solid box at the root (half its side); the clearance asked round the
## root from every trunk and prop; the clearance round the loop from everything the base keeps clear.
const ROOT := 1.25
const LEAN := 0.9
const CROWN := 3.8
const FOOT := 0.12
const ROOT_CLEAR := 0.3
const LOOP_CLEAR := 0.8
## The bowed crown, metres from the loop's middle the other way from the root (bunched in the air over the far edge),
## and the room it needs there, clear of every trunk and prop.
const CROWN_PEG := 1.25
const CROWN_CLEAR := 0.5
## Cells of walkable path to either side of the loop along its path, so it is in plain sight for that far (2 m cells).
const SIGHT_CELLS := 3
const EPS := 1e-9

## n's slots and the hows.
const N_TURN := 0
const N_HUM := 1
const N_LOOP := 2
const N_KICK := 3
const N_HOW := 4
const N_ROOT := 5
const N_FEET := 6
const HOW_SET := 0
const HOW_CONE := 1
const HOW_SLIP := 2
const HOW_CUT := 3
const HOW_LET_GO := 4
const HOW_HOLDING := 5

const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

func kind_name() -> StringName:
	return &"snare"

func states() -> Array[StringName]:
	return [&"set", &"holding", &"sprung"]

# ---------------------------------------------------------------------------------------------
# Placement.

## Every cell a snare may lie on, with its root's direction: [cell index, dir index], in cell order. A pure function
## of the plan and the settings (tests use it for the way round).
static func candidates(p: Api.Place) -> Array:
	var out: Array = []
	var plan := p.plan
	var g := Arboretum.garden_of(plan)
	if g == null:
		return out
	var W := plan.width
	var cs := float(plan.cell_size)
	var near_mark := PackedByteArray()
	near_mark.resize(W * plan.height)
	for l in g.landmarks:
		for cy in range(l.y - 1, l.y + l.h + 1):
			for cx in range(l.x - 1, l.x + l.w + 1):
				if cx >= 0 and cy >= 0 and cx < W and cy < plan.height:
					near_mark[cy * W + cx] = 1
	var min_steps := Settings.i(p.tuning, &"danger.snare.min_steps", MIN_STEPS)
	var lamp_clear := Settings.f(p.tuning, &"danger.snare.lamp_clear", LAMP_CLEAR)
	var loop_r := Settings.f(p.tuning, &"danger.snare.loop_r", LOOP_R)
	var solids := Furniture.solids_of(plan)
	for i in W * plan.height:
		if near_mark[i] == 1 or i >= p.lift_steps.size() or p.lift_steps[i] < min_steps:
			continue
		if not is_path(g, i):
			continue
		var x := (i % W + 0.5) * cs
		var z := (i / W + 0.5) * cs
		if not p.clear(0, x, z, loop_r + LOOP_CLEAR):
			continue
		var lit := false
		for l in g.landmarks:
			if Vector2(l.lamp.x / 100.0 - x, l.lamp.y / 100.0 - z).length() < lamp_clear - EPS:
				lit = true
		if lit:
			continue
		for d in DIRS.size():
			var nx := i % W + DIRS[d].x
			var ny := i / W + DIRS[d].y
			if nx < 0 or ny < 0 or nx >= W or ny >= plan.height:
				continue
			var ni := ny * W + nx
			if g.cells[ni] != Noises.LITTER or near_mark[ni] == 1 or not Floor.is_walkable(plan, 0, nx, ny):
				continue
			var rx := x + DIRS[d].x * ROOT
			var rz := z + DIRS[d].y * ROOT
			if not Move.clear_at(plan, solids, 0, rx, rz, ROOT_CLEAR) or not p.clear(0, rx, rz, ROOT_CLEAR):
				continue
			# The far side is open ground too (the pegged crown lies there, in view, never over the path or in a hedge).
			var fx := i % W - DIRS[d].x
			var fy := i / W - DIRS[d].y
			if fx < 0 or fy < 0 or fx >= W or fy >= plan.height or not Floor.is_walkable(plan, 0, fx, fy):
				continue
			var cx0 := x - DIRS[d].x * CROWN_PEG
			var cz0 := z - DIRS[d].y * CROWN_PEG
			if not Move.clear_at(plan, solids, 0, cx0, cz0, CROWN_CLEAR) or not p.clear(0, cx0, cz0, CROWN_CLEAR):
				continue
			if not in_sight(plan, i, d):
				continue
			out.append([i, d])
	return out

## Whether the loop in cell i (root toward DIRS[d]) is in plain sight along its path: SIGHT_CELLS walkable cells
## straight on to either side, across the root's direction.
static func in_sight(plan: Floor.FloorPlan, i: int, d: int) -> bool:
	var W := plan.width
	var ax := DIRS[(d + 1) % 4].x
	var ay := DIRS[(d + 1) % 4].y
	for sgn: int in [1, -1]:
		for k in range(1, SIGHT_CELLS + 1):
			var nx := i % W + ax * k * sgn
			var ny := i / W + ay * k * sgn
			if nx < 0 or ny < 0 or nx >= W or ny >= plan.height or not Floor.is_walkable(plan, 0, nx, ny):
				return false
	return true

## Whether cell i of a garden is a path: the gravel walk (not the pavilion's floor) or a worn moss line.
static func is_path(g: Arboretum.Garden, i: int) -> bool:
	var s := g.cells[i]
	return (s == Noises.GRAVEL and g.walk.has(i)) or (s == Noises.MOSS and g.worn[i] == 1)

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p.plan == null or Arboretum.garden_of(p.plan) == null:
		return out
	var count := Settings.i(p.tuning, &"danger.snare.count", COUNT)
	var spacing := Settings.f(p.tuning, &"danger.snare.spacing", SPACING)
	var pool := candidates(p)
	var W := p.plan.width
	var cs := float(p.plan.cell_size)
	var placed: Array[Vector2] = []
	for r in p.taken:
		placed.append(Vector2(float(r["x"]), float(r["z"])))
	while out.size() < count and not pool.is_empty():
		var pick: Array = pool.pop_at(p.rng.int_in(0, pool.size() - 1))
		var i: int = pick[0]
		var d: int = pick[1]
		var at := Vector2((i % W + 0.5) * cs, (i / W + 0.5) * cs)
		var far := true
		for q in placed:
			if q.distance_to(at) < spacing - EPS:
				far = false
		if not far:
			continue
		placed.append(at)
		var dir := DIRS[d]
		out.append({"x": at.x, "y": 0.0, "z": at.y, "level": 0, "yaw": atan2(float(dir.x), float(dir.y)),
			"n": [Settings.f(p.tuning, &"danger.snare.turn_s", TURN_S), Settings.f(p.tuning, &"danger.snare.hum_r", HUM_R), Settings.f(p.tuning, &"danger.snare.loop_r", LOOP_R), -1.0,
				float(HOW_SET), ROOT, Settings.f(p.tuning, &"danger.snare.hang_feet", HANG_FEET)],
			"k": {"victim": "", "solid": false, "kick": -1.0, "dx": dir.x, "dz": dir.y}})
	return out

# ---------------------------------------------------------------------------------------------
# The tick.

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var kk: Dictionary = rec["k"]
	if not bool(kk.get("solid", false)):
		var r := root(rec)
		ask.solid(rec, 0, int(rec["level"]), r.x - FOOT, r.z - FOOT, r.x + FOOT, r.z + FOOT)
		kk["solid"] = true
	match StringName(rec["state"]):
		&"set":
			_step_set(rec, k, ask)
		&"holding":
			_step_holding(rec, k, ask)
		_:
			pass

func _step_set(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var loop_r := Settings.f(k.tuning, &"danger.snare.loop_r", LOOP_R)
	var loud := Settings.f(k.tuning, &"danger.snare.spring_loud", SPRING_LOUD)
	for w in k.players:
		if not w.up or w.aboard or w.pinned or w.hidden or w.body == null or w.body.level != int(rec["level"]):
			continue
		var fast := w.speed == &"walk" or w.speed == &"sprint"
		if not fast or _flat(rec, w.body) > loop_r + EPS:
			continue
		# How many others are on their feet now (as the base counts them): if the hang leaves only one, the tree springs
		# with the slip's knock, not the crack, so one step never calls the resident onto the last one up.
		var others := 0
		for o in k.players:
			if o.id != w.id and o.up and not o.aboard and not o.pinned:
				others += 1
		if ask.hang(rec, w.id, hang_at(rec, k.tuning), stand(rec)):
			ask.set_state(rec, &"holding")
			rec["k"]["victim"] = w.id
			rec["n"][N_HOW] = float(HOW_HOLDING)
			ask.cue(rec, &"whip", crown(rec))
			ask.noise(rec, crown(rec), loud if others > 1 else Settings.f(k.tuning, &"danger.snare.slip_loud", SLIP_LOUD), w.id)
		else:
			# The last one up: the peg slips. The tree whips up empty; they stagger.
			ask.stumble(rec, w.id, Settings.f(k.tuning, &"danger.snare.slip_hold", SLIP_HOLD), 0.0)
			ask.cue(rec, &"slip", root(rec))
			ask.noise(rec, root(rec), Settings.f(k.tuning, &"danger.snare.slip_loud", SLIP_LOUD), "")
			rec["n"][N_HOW] = float(HOW_SLIP)
			ask.set_state(rec, &"sprung")
		return
	# A pinecone into the loop: sprung empty, far from whoever threw it.
	var cone_r := Settings.f(k.tuning, &"danger.snare.cone_r", CONE_R)
	for e in k.events:
		if str(e.get("type", "")) != "coneLanded":
			continue
		if Vector2(float(e["x"]) - float(rec["x"]), float(e["z"]) - float(rec["z"])).length() <= cone_r + EPS:
			ask.cue(rec, &"whip", crown(rec))
			ask.noise(rec, crown(rec), loud, "")
			rec["n"][N_HOW] = float(HOW_CONE)
			ask.set_state(rec, &"sprung")
			return

func _step_holding(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var kk: Dictionary = rec["k"]
	var id := str(kk.get("victim", ""))
	# Down is the run's: healed (the cut down) they are up again, out (the down timer, the car) they are gone.
	var how := -1
	var w := k.who(id)
	if w == null or w.out:
		how = HOW_LET_GO
	elif not w.down:
		how = HOW_CUT
	if how >= 0:
		ask.cue(rec, &"cut" if how == HOW_CUT else &"drop", stand(rec))
		rec["n"][N_HOW] = float(how)
		ask.set_state(rec, &"sprung")
		return
	# A crewmate cutting them down (the run's healStart / healStop on them): no kick then, so the button the victim is
	# offered can never spoil their own save.
	for e in k.events:
		if str(e.get("target", "")) != id:
			continue
		if str(e.get("type", "")) == "healStart":
			kk["cut_by"] = str(e.get("playerId", ""))
		elif str(e.get("type", "")) == "healStop":
			kk["cut_by"] = ""
	if str(kk.get("cut_by", "")) != "":
		return
	# The hung player's second line (a negative reach: the base shows it on their down screen): what F does, and while
	# it is held, that it is doing it (as CRAWL: W A S D becomes BEING DRAGGED), so the key answers with the sound low.
	ask.prompt(rec, "KICKING" if w.use else "KICK: HOLD F", -1.0)
	# The kick: F held, at once and then every kick_gap (tapping F is no faster). A cue only (the thrash and twang every
	# screen hears, the crown shaking, the body swinging): no noise the resident hears, so it never calls him onto a
	# crewmate on their way to cut.
	if w.use:
		var gap := Settings.f(k.tuning, &"danger.snare.kick_gap", KICK_GAP)
		var last := float(kk.get("kick", -1.0))
		if last < 0.0 or k.t - last >= gap - EPS:
			ask.cue(rec, &"kick", hang_at(rec, k.tuning))
			kk["kick"] = k.t
			rec["n"][N_KICK] = k.t

# ---------------------------------------------------------------------------------------------
# Where things are.

static func _flat(rec: Dictionary, b: Move.Body) -> float:
	return Vector2(b.x - float(rec["x"]), b.z - float(rec["z"])).length()

static func _dir(rec: Dictionary) -> Vector2:
	var kk: Dictionary = rec.get("k", {})
	if kk.has("dx"):
		return Vector2(float(kk["dx"]), float(kk["dz"]))
	var yaw := float(rec["yaw"])
	return Vector2(sin(yaw), cos(yaw))

## The tree's root (feet).
static func root(rec: Dictionary) -> Move.Body:
	var d := _dir(rec)
	return Move.Body.make(float(rec["x"]) + d.x * ROOT, float(rec["z"]) + d.y * ROOT, int(rec["level"]), float(rec["y"]))

## The sprung crown, leaning back toward the path.
static func crown(rec: Dictionary) -> Move.Body:
	var d := _dir(rec)
	var off := ROOT - LEAN
	return Move.Body.make(float(rec["x"]) + d.x * off, float(rec["z"]) + d.y * off, int(rec["level"]), float(rec["y"]) + CROWN)

## Where a hung player's feet are: under the crown, hang_feet up.
static func hang_at(rec: Dictionary, tuning: Settings.Values) -> Move.Body:
	var c := crown(rec)
	return Move.Body.make(c.x, c.z, c.level, float(rec["y"]) + Settings.f(tuning, &"danger.snare.hang_feet", HANG_FEET))

## Where a hung player stands when cut down, and where a crewmate cuts from: the loop's middle, on the path.
static func stand(rec: Dictionary) -> Move.Body:
	return Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]))
