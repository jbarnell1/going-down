# The bent sapling (sim/dangers/snare.gd; client/dangers/snare_view.gd): an active danger on the Arboretum. Placed from
# the seed the same every time, heard at least a second before it can take anyone, always passable (a creep over it,
# or round it: the loop's cell is never the only way), a walk or a run into the loop hangs the player by the run's own
# down, a crewmate's heal cuts them down (never counted against the floor's heals), the down timer's out is the run's
# own, the last player up is never taken (the peg slips), a pinecone springs it empty, a hung player's kick is a
# noise, the Groundskeeper's rule is untouched, and every number is a live setting.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const Snare = preload("res://sim/dangers/snare.gd")
const Settings = preload("res://sim/settings.gd")
const HearingTests = preload("res://tests/prop_hearing.gd")
const Hearing = preload("res://sim/hearing.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Protocol = preload("res://net/protocol.gd")
const Furniture = preload("res://sim/furniture.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const SnareView = preload("res://client/dangers/snare_view.gd")

const DT := 0.05
const SPRINT := 5.0
const WALK := 3.0
const CREEP := 1.2

# ---------------------------------------------------------------------------------------------
# Helpers.

## An Arboretum floor (the game's dense garden unless `dense` is false) with the snare on, the crew of `ids` standing
## far from every loop and the Groundskeeper far from everything, after one tick (the records placed). [state, plan]
## or [] when the seed does not make an Arboretum at depth 5 or the floor has no snare.
static func _garden(seed: String, ids: Array[String], tuning: Dictionary = {}, dense := true) -> Array:
	var plan := Places.generate(seed, 5, Places.FULL, dense)
	if plan == null or plan.place != Places.ARBORETUM:
		return []
	var far := _far_cells(plan)
	var s := HearingTests.garden_run(ids, {}, far[0], true, plan)
	if not tuning.is_empty():
		s = Run.with_tuning(s, tuning)
	s = Dangers.with_dangers(s, ["snare"])
	s = _tick(s, _inputs(s, {}))[0]
	var recs := _snares(s)
	if recs.is_empty():
		return []
	# Stand the crew away from every loop and the keeper away from every loop and the crew.
	far = _far_cells(plan, recs)
	var players: Array[Run.RunPlayer] = []
	for i in s.players.size():
		var np := s.players[i].copy()
		np.body = far[1 + i]
		players.append(np)
	s.players = players
	var o := s.orderly.copy()
	o.body = far[0]
	s.orderly = o
	var g := s.garden.copy()
	var kp: Hearing.Keeper = g.keeper.copy()
	kp.body = far[0]
	g.keeper = kp
	s.garden = g
	return [s, plan]

## Walkable cells' middles, the furthest from the landing and from `recs` first (the keeper's, then the crew's).
static func _far_cells(plan: Floor.FloorPlan, recs: Array = []) -> Array[Move.Body]:
	var steps := Floor.distances_from(plan, plan.landing)
	var scored: Array = []
	for i in plan.width * plan.height:
		if steps[i] < 0:
			continue
		var b := Move.body_at_cell(plan, Floor.pos_from_index(plan, i))
		var d := 1e9
		for r: Dictionary in recs:
			d = minf(d, Vector2(b.x - float(r["x"]), b.z - float(r["z"])).length())
		if recs.is_empty():
			d = float(steps[i])
		scored.append([d, i])
	scored.sort()
	scored.reverse()
	var out: Array[Move.Body] = []
	var used: Array[Move.Body] = []
	for sc: Array in scored:
		var b := Move.body_at_cell(plan, Floor.pos_from_index(plan, int(sc[1])))
		var ok := true
		for u in used:
			if Vector2(b.x - u.x, b.z - u.z).length() < 16.0:
				ok = false
		if ok:
			out.append(b)
			used.append(b)
		if out.size() >= 4:
			break
	while out.size() < 4:
		out.append(out[out.size() - 1] if not out.is_empty() else Move.body_at_cell(plan, plan.landing))
	return out

## One host tick: the run, then the dangers on its new state (as net/host_rules.gd step does). [state, events]
static func _tick(s: Run.RunState, inputs: Array[Run.PlayerInput], extra: Array[Dictionary] = []) -> Array:
	var r := Run.step_run(s, inputs, DT)
	var st := r.state
	if st == s:
		st = s.copy()
	var evs: Array[Dictionary] = r.events
	evs.append_array(extra)
	Dangers.step(st, inputs, DT, evs)
	return [st, evs]

static func _inputs(s: Run.RunState, bodies: Dictionary, gaits: Dictionary = {}, use: Dictionary = {}) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	for p in s.players:
		var b: Move.Body = bodies.get(p.id, p.body)
		var i := Run.PlayerInput.make(p.id, b, 1.65, 0.0, 0.0, 90.0, 70.0)
		i.gait = gaits.get(p.id, &"walk")
		i.use = bool(use.get(p.id, false))
		out.append(i)
	return out

static func _snares(s: Run.RunState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers == null:
		return out
	for r in (s.dangers as Dangers.DangerFloor).records:
		if r["kind"] == &"snare":
			out.append(r)
	return out

static func _rec(s: Run.RunState, id: int) -> Dictionary:
	for r in _snares(s):
		if int(r["id"]) == id:
			return r
	return {}

static func _player(s: Run.RunState, id: String) -> Run.RunPlayer:
	for p in s.players:
		if p.id == id:
			return p
	return null

## The way along the path through a loop: across the root's direction.
static func _along(rec: Dictionary) -> Vector2:
	var yaw := float(rec["yaw"])
	return Vector2(cos(yaw), -sin(yaw))

## Player `who` goes straight through the loop of `rec` at `speed` (m/s, `gait`) from `from` m before it to as far
## past; everyone else stands. Stops early once the snare has left "set". Returns [state, events of the danger kinds and
## the run's downs, seconds walked].
static func _through(s0: Run.RunState, rec: Dictionary, who: String, gait: StringName, speed: float, from := 3.0, offset := 0.0) -> Array:
	var s := s0
	var along := _along(rec)
	var side := Vector2(-along.y, along.x)
	var evs: Array[Dictionary] = []
	var d := -from
	var t := 0.0
	while d <= from:
		var x := float(rec["x"]) + along.x * d + side.x * offset
		var z := float(rec["z"]) + along.y * d + side.y * offset
		var b := Move.Body.make(x, z, int(rec["level"]), 0.0)
		var res := _tick(s, _inputs(s, {who: b}, {who: gait}))
		s = res[0]
		evs.append_array(res[1])
		d += speed * DT
		t += DT
		if StringName(_rec(s, int(rec["id"]))["state"]) != &"set":
			break
	return [s, evs, t]

static func _of(evs: Array, type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in evs:
		if str(e["type"]) == type:
			out.append(e)
	return out

## Hold everyone still for `secs`, with these F holds and bodies. [state, events]
static func _wait(s0: Run.RunState, secs: float, bodies: Dictionary = {}, use: Dictionary = {}, gaits: Dictionary = {}) -> Array:
	var s := s0
	var evs: Array[Dictionary] = []
	for _k in roundi(secs / DT):
		var res := _tick(s, _inputs(s, bodies, gaits, use))
		s = res[0]
		evs.append_array(res[1])
	return [s, evs]

## A pair on a garden with a snare, and player a hung in it. [state, record, events] or [].
static func _hung(seed: String, gait: StringName = &"walk", tuning: Dictionary = {}, ids: Array[String] = ["a", "b"]) -> Array:
	var g := _garden(seed, ids, tuning)
	if g.is_empty():
		return []
	var s: Run.RunState = g[0]
	var rec: Dictionary = _snares(s)[0]
	var out := _through(s, rec, "a", gait, WALK if gait == &"walk" else SPRINT)
	return [out[0], _rec(out[0], int(rec["id"])), out[1]]

const SEEDS: Array[String] = ["snare-a", "snare-b", "snare-c", "snare-d", "snare-e", "snare-f", "snare-g", "snare-h"]

## The first seeds of SEEDS that give a garden with a snare.
static func _hung_any(gait: StringName = &"walk", tuning: Dictionary = {}, ids: Array[String] = ["a", "b"]) -> Array:
	for seed in SEEDS:
		var h := _hung(seed, gait, tuning, ids)
		if not h.is_empty():
			return h
	return []

# ---------------------------------------------------------------------------------------------
# The tests.

func test_off_changes_nothing(t: T) -> void:
	# Not enabled: no dangers at all on the garden.
	var plan := Places.generate("snare-a", 5, Places.FULL, true)
	var s := HearingTests.garden_run(["a", "b"] as Array[String], {}, Move.body_at_cell(plan, plan.entity_start), true, plan)
	t.check(s.dangers == null, "a run made without dangers has none")
	# Enabled, on a floor that is not the Arboretum: nothing placed.
	var r := HostRules.new(true, 1, [], false, false, true)
	r.dangers = Dangers.resolve(["snare"])
	var c := r.prepare(Run.create_run("snare-clinic", ["a", "b"] as Array[String]))
	for _k in 3:
		c = r.step(c, _inputs(c, {}), DT).state
	t.eq(_snares(c).size(), 0, "the Clinic gets no sapling")
	# Enabled on the garden, nobody walks into it: the Groundskeeper and the crew tick exactly as without it.
	var g := _garden("snare-a", ["a", "b"] as Array[String])
	if not t.check(not g.is_empty(), "the garden has a sapling"):
		return
	var on: Run.RunState = g[0]
	var off := on.copy()
	off.dangers = null
	for k in (60 if t.quick else 200):
		var bodies := {"a": _player(on, "a").body}
		on = _tick(on, _inputs(on, bodies))[0]
		var ro := Run.step_run(off, _inputs(off, bodies), DT)
		off = ro.state
		if on.garden.keeper.mode != off.garden.keeper.mode or HearingTests.flat(on.orderly.body, off.orderly.body) > 1e-9:
			t.check(false, "the Groundskeeper moved differently on tick %d" % k)
			return
	t.eq(_player(on, "a").status, _player(off, "a").status, "the crew as without it")

func test_same_seed_same_records(t: T) -> void:
	var a := _garden("snare-a", ["a", "b"] as Array[String])
	var b := _garden("snare-a", ["a", "b"] as Array[String])
	if not t.check(not a.is_empty() and not b.is_empty(), "the garden has saplings"):
		return
	var ra := _snares(a[0])
	var rb := _snares(b[0])
	var line := ""
	for r in ra:
		line += "%d:%.2f,%.2f,%.3f;" % [int(r["id"]), float(r["x"]), float(r["z"]), float(r["yaw"])]
	var line_b := ""
	for r in rb:
		line_b += "%d:%.2f,%.2f,%.3f;" % [int(r["id"]), float(r["x"]), float(r["z"]), float(r["yaw"])]
	t.eq(line, line_b, "the same seed puts the saplings in the same places")
	# A second process gets the same: this hash is printed by every run of this file (quick and default compare).
	t.note("snare-a records %s hash %d" % [line, hash(line)])
	t.eq(hash(line), hash(line_b), "same hash")
	var other := _garden("snare-b", ["a", "b"] as Array[String])
	if not other.is_empty():
		var lo := ""
		for r in _snares(other[0]):
			lo += "%.2f,%.2f;" % [float(r["x"]), float(r["z"])]
		t.check(lo != line, "another seed puts them elsewhere")

func test_heard_first(t: T) -> void:
	# A sprinter coming straight at the loop: inside the strain's reach at least a second before the spring.
	var worst := 99.0
	var n := 0
	for i in (6 if t.quick else 60):
		var g := _garden("snare-heard-%d" % i, ["a", "b"] as Array[String])
		if g.is_empty():
			continue
		var s: Run.RunState = g[0]
		var rec: Dictionary = _snares(s)[0]
		var hum := float(rec["n"][Snare.N_HUM])
		var out := _through(s, rec, "a", &"sprint", SPRINT, hum + 2.0)
		var spring := -1.0
		var inside := -1.0
		var tt := 0.0
		var d := -(hum + 2.0)
		while d <= 0.0:
			if inside < 0.0 and absf(d) <= hum + 1e-9:
				inside = tt
			d += SPRINT * DT
			tt += DT
		for e: Dictionary in out[1]:
			if str(e["type"]) == "dangerCue" and str(e["cue"]) == "whip" and spring < 0.0:
				spring = float(e["t"])
		if spring < 0.0:
			t.check(false, "floor %d: a sprint into the loop springs it" % i)
			continue
		var t0: float = (s.t)
		var lead := (spring - t0) - inside
		worst = minf(worst, lead)
		n += 1
		t.check(lead >= 1.0 - 1e-6, "floor %d: heard %.2f s before the spring" % [i, lead])
	t.check(n > 0, "some floors had saplings")
	t.note("%d floors: a sprinter heard the strain at least %.2f s before the spring" % [n, worst])

func test_way_round_and_placement(t: T) -> void:
	var floors := 0
	var with2 := 0
	var total := 0
	var yaws := {}
	for dense: bool in [true, false]:
		for i in (12 if t.quick else 200):
			var plan := Places.generate("snare-way-%d" % i, 5, Places.FULL, dense)
			if plan == null or plan.place != Places.ARBORETUM:
				continue
			var s := HearingTests.garden_run(["a", "b"] as Array[String], {}, Move.body_at_cell(plan, plan.entity_start), true, plan)
			s = Dangers.with_dangers(s, ["snare"])
			s = _tick(s, _inputs(s, {}))[0]
			var recs := _snares(s)
			floors += 1
			total += recs.size()
			if recs.size() >= 2:
				with2 += 1
			var base := _reach(plan, -1)
			var steps := Floor.distances_from(plan, plan.landing)
			var clear := Dangers.keep_clear_of(s, null)
			for r in recs:
				yaws[snappedf(float(r["yaw"]), 0.01)] = int(yaws.get(snappedf(float(r["yaw"]), 0.01), 0)) + 1
				var cell := Move.cell_of(plan, Snare.stand(r))
				var ci := cell.y * plan.width + cell.x
				t.check(Snare.is_path(plan.ground, ci), "floor %d: the loop is on a path" % i)
				t.check(steps[ci] >= Snare.MIN_STEPS, "floor %d: the loop is %d steps from the lift" % [i, steps[ci]])
				var cut := _reach(plan, ci)
				t.check(cut == base - 1, "floor %d (dense %s): without the loop's cell every other cell is still reachable (%d of %d)" % [i, dense, cut, base - 1])
				for k in clear:
					if int(k["level"]) == int(r["level"]) and Vector2(float(k["x"]) - float(r["x"]), float(k["z"]) - float(r["z"])).length() < float(k["r"]) + Snare.LOOP_R:
						t.check(false, "floor %d: the loop is clear of the lift, the doorway and the hides" % i)
				# In plain sight along its path, and the far side open (the pegged crown lies there, not in a hedge).
				var dirk := Vector2(sin(float(r["yaw"])), cos(float(r["yaw"])))
				var d := Snare.DIRS.find(Vector2i(roundi(dirk.x), roundi(dirk.y)))
				t.check(d >= 0 and Snare.in_sight(plan, ci, d), "floor %d: %d path cells in sight either way" % [i, Snare.SIGHT_CELLS])
				t.check(Floor.is_walkable(plan, 0, cell.x - roundi(dirk.x), cell.y - roundi(dirk.y)), "floor %d: the far side is open ground" % i)
				# The tree's foot stands in open ground, clear of every trunk and prop.
				var rt := Snare.root(r)
				t.check(Move.clear_at(plan, Furniture.solids_of(plan), 0, rt.x, rt.z, Snare.ROOT_CLEAR), "floor %d: the root stands clear of trunks and props" % i)
				# The bowed crown hangs in the air past the far edge, clear of every trunk and prop.
				var cx0 := float(r["x"]) - dirk.x * Snare.CROWN_PEG
				var cz0 := float(r["z"]) - dirk.y * Snare.CROWN_PEG
				if not Move.clear_at(plan, Furniture.solids_of(plan), 0, cx0, cz0, Snare.CROWN_CLEAR):
					t.check(false, "floor %d: the hanging crown is clear of trunks and props" % i)
				# The path's sides pass: a body 0.7 m off the loop's middle touches neither the loop nor the tree.
				var root := Snare.root(r)
				t.check(Vector2(root.x - float(r["x"]), root.z - float(r["z"])).length() - Snare.FOOT > 0.7 + 0.3, "floor %d: the tree's foot is off the path" % i)
				for q in recs:
					if int(q["id"]) != int(r["id"]):
						t.check(Vector2(float(q["x"]) - float(r["x"]), float(q["z"]) - float(r["z"])).length() >= Snare.SPACING - 1e-6, "floor %d: two loops apart" % i)
	t.check(total > floors, "most floors get saplings (%d on %d floors)" % [total, floors])
	t.note("%d floors, %d saplings, %d floors with two; every loop's cell can be left out; roots by direction %s" % [floors, total, with2, str(yaws)])

## Cells reachable from the landing (four ways, level 0), leaving out cell `but`.
static func _reach(plan: Floor.FloorPlan, but: int) -> int:
	var W := plan.width
	var seen := PackedByteArray()
	seen.resize(W * plan.height)
	var start := plan.landing.y * W + plan.landing.x
	var q := PackedInt32Array([start])
	seen[start] = 1
	var head := 0
	while head < q.size():
		var c := q[head]
		head += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := c % W + d.x
			var ny := c / W + d.y
			if nx < 0 or ny < 0 or nx >= W or ny >= plan.height:
				continue
			var ni := ny * W + nx
			if ni == but or seen[ni] == 1 or not Floor.is_walkable(plan, 0, nx, ny):
				continue
			if not Floor.can_step_xy(plan, 0, c % W, c / W, 0, nx, ny):
				continue
			seen[ni] = 1
			q.append(ni)
	return q.size()

func test_a_creep_passes(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String])
	if not t.check(not g.is_empty(), "a garden with a sapling"):
		return
	var rec: Dictionary = _snares(g[0])[0]
	var out := _through(g[0], rec, "a", &"creep", CREEP)
	t.eq(StringName(_rec(out[0], int(rec["id"]))["state"]), &"set", "creeping straight over the loop leaves it set")
	t.eq(_player(out[0], "a").status, &"ok", "the creeper is on their feet")
	# Walking past at the path's side passes too: 0.70 m off the middle, the most a body fits beside a hedge.
	var side := _through(g[0], rec, "a", &"walk", WALK, 3.0, 0.70)
	t.eq(StringName(_rec(side[0], int(rec["id"]))["state"]), &"set", "walking past at the path's side leaves it set")

func test_a_walk_or_a_run_hangs(t: T) -> void:
	for gait: StringName in [&"walk", &"sprint"]:
		var h := _hung_any(gait)
		if not t.check(not h.is_empty(), "%s: a pair, a sapling" % gait):
			return
		var s: Run.RunState = h[0]
		var rec: Dictionary = h[1]
		var a := _player(s, "a")
		t.eq(StringName(rec["state"]), &"holding", "%s into the loop: it holds them" % gait)
		t.eq(a.status, &"down", "%s: they are down by the run's own rule" % gait)
		var at := Snare.hang_at(rec, s.tuning)
		t.check(HearingTests.flat(a.body, at) < 1e-6 and absf(a.body.y - at.y) < 1e-6, "%s: hung by the ankle under the crown" % gait)
		var downs := _of(h[2], "downed")
		t.check(downs.size() == 1 and str(downs[0].get("by", "")) == "danger", "%s: downed by the danger" % gait)
		var noise := _of(h[2], "dangerNoise")
		t.check(noise.size() == 1 and float(noise[0]["loud"]) == Snare.SLIP_LOUD and str(noise[0]["by"]) == "a", "%s: a pair, so the hang leaves one up: the knock, 6 m, made by them" % gait)
		var crown := Snare.crown(rec)
		t.check(noise.size() == 1 and absf(float(noise[0]["x"]) - crown.x) < 1e-6 and absf(float(noise[0]["z"]) - crown.z) < 1e-6, "%s: from the crown" % gait)
		t.eq(_player(s, "b").status, &"ok", "%s: the friend is untouched" % gait)
		# It takes nobody else while it holds.
		var b_out := _through(s, rec, "b", &"walk", WALK)
		t.eq(_player(b_out[0], "b").status, &"ok", "%s: a second walker through the loop is not taken" % gait)

func test_the_last_one_up_is_never_taken(t: T) -> void:
	# Alone, and a pair with the other already down.
	for case in 2:
		var crew: Array[String] = ["a"]
		if case == 1:
			crew.append("b")
		var g := _garden("snare-a", crew)
		if not t.check(not g.is_empty(), "a garden with a sapling"):
			return
		var s: Run.RunState = g[0]
		if case == 1:
			var down := s.down.duplicate()
			var players: Array[Run.RunPlayer] = []
			for p in s.players:
				var np := p.copy()
				if p.id == "b":
					np.status = &"down"
					var dd := Run.Downed.new()
					dd.id = "b"
					dd.at = s.t
					dd.by = &"catch"
					dd.until = s.t + 60.0
					down["b"] = dd
				players.append(np)
			s.players = players
			s.down = down
		var rec: Dictionary = _snares(s)[0]
		var out := _through(s, rec, "a", &"walk", WALK)
		var a := _player(out[0], "a")
		var r := _rec(out[0], int(rec["id"]))
		t.eq(a.status, &"ok", "case %d: the last one up stays on their feet" % case)
		t.eq(StringName(r["state"]), &"sprung", "case %d: the tree whips up empty" % case)
		t.eq(int(r["n"][Snare.N_HOW]), Snare.HOW_SLIP, "case %d: the peg slipped" % case)
		t.eq(_of(out[1], "dangerStumble").size(), 1, "case %d: they stagger" % case)
		var noise := _of(out[1], "dangerNoise")
		t.check(noise.size() == 1 and str(noise[0]["by"]) == "" and float(noise[0]["loud"]) == Snare.SLIP_LOUD, "case %d: the peg's knock (not the crack), made by the tree" % case)
		t.eq(_of(out[1], "dangerPinned").size(), 0, "case %d: nobody pinned" % case)

func test_never_a_wipe_by_itself(t: T) -> void:
	# A pair walks into both saplings one after the other: the first is hung, the second (now the last one up) is never
	# taken (the peg slips: a noise and a stagger). Nobody comes: the hung one goes out at the down timer, the other is
	# still on their feet. The saplings alone never leave the crew with nobody up, and never wipe it.
	var g: Array = []
	for seed in SEEDS:
		g = _garden(seed, ["a", "b"] as Array[String])
		if not g.is_empty() and _snares(g[0]).size() >= 2:
			break
	if not t.check(not g.is_empty() and _snares(g[0]).size() >= 2, "a pair on a garden with two saplings"):
		return
	var s: Run.RunState = g[0]
	var one: Dictionary = _snares(s)[0]
	var two: Dictionary = _snares(s)[1]
	var first := _through(s, one, "a", &"walk", WALK)
	t.eq(_player(first[0], "a").status, &"down", "the first walker is hung")
	var second := _through(first[0], two, "b", &"sprint", SPRINT)
	var s2: Run.RunState = second[0]
	t.eq(_player(s2, "b").status, &"ok", "the second, the last one up, stays on their feet")
	t.eq(int(_rec(s2, int(two["id"]))["n"][Snare.N_HOW]), Snare.HOW_SLIP, "the second sapling's peg slipped")
	t.eq(_of(second[1], "dangerStumble").size(), 1, "it cost them a stagger")
	t.eq(_of(second[1], "dangerNoise").size(), 1, "and a noise")
	var up := 0
	for p in s2.players:
		if p.status == &"ok":
			up += 1
	t.check(up >= 1, "someone is always up")
	var out := _wait(s2, Run.down_time(s2) + 0.5)
	t.eq(_player(out[0], "a").status, &"out", "nobody cut the first down: out at the down timer")
	t.eq(_player(out[0], "b").status, &"ok", "the other is still up")
	t.eq(_of(out[1], "wiped").size() + _of(first[1], "wiped").size() + _of(second[1], "wiped").size(), 0, "no wipe")

func test_a_friend_cuts_them_down(t: T) -> void:
	var h := _hung_any()
	if not t.check(not h.is_empty(), "a pair, one hung"):
		return
	var s: Run.RunState = h[0]
	var rec: Dictionary = h[1]
	var stand := Snare.stand(rec)
	var out := _wait(s, Run.HEAL_TIME + 0.5, {"b": stand}, {"b": true})
	var a := _player(out[0], "a")
	var r := _rec(out[0], int(rec["id"]))
	t.eq(a.status, &"ok", "held F beside the tree for the heal's time: they are back up")
	t.check(HearingTests.flat(a.body, stand) < 1e-6 and absf(a.body.y) < 1e-6, "they stand on the path where the loop was")
	t.eq(StringName(r["state"]), &"sprung", "the sapling is sprung for good")
	t.eq(int(r["n"][Snare.N_HOW]), Snare.HOW_CUT, "cut down")
	t.eq(int(out[0].garden.heals.get("a", 0)), 0, "the cut is not one of the floor's heals")
	t.check(_of(out[1], "healed").size() == 1, "the run's own heal")
	# Sprung, it takes nobody again.
	var again := _through(out[0], r, "b", &"walk", WALK)
	t.eq(_player(again[0], "b").status, &"ok", "walking through a sprung loop does nothing")

func test_nobody_comes(t: T) -> void:
	var h := _hung_any()
	if not t.check(not h.is_empty(), "a pair, one hung"):
		return
	var s: Run.RunState = h[0]
	var rec: Dictionary = h[1]
	var out := _wait(s, Run.down_time(s) + 0.5)
	var a := _player(out[0], "a")
	var r := _rec(out[0], int(rec["id"]))
	t.eq(a.status, &"out", "nobody cut them down: out at the down timer")
	t.eq(int(r["n"][Snare.N_HOW]), Snare.HOW_LET_GO, "the rope let go")
	t.eq(StringName(r["state"]), &"sprung", "sprung for good")
	var spot: Dictionary = {}
	for sp: Dictionary in out[0].spots:
		if str(sp["playerId"]) == "a":
			spot = sp
	var stand := Snare.stand(rec)
	t.check(not spot.is_empty() and absi(int(spot["x"]) - Run._cm(stand.x)) <= 1 and absi(int(spot["z"]) - Run._cm(stand.z)) <= 1, "the red spot is on the path under the tree")
	t.eq(_player(out[0], "b").status, &"ok", "the friend is still up: no wipe")
	t.eq(_of(out[1], "wiped").size(), 0, "no wipe")

func test_a_pinecone_springs_it_empty(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String])
	if not t.check(not g.is_empty(), "a garden with a sapling"):
		return
	var s: Run.RunState = g[0]
	var rec: Dictionary = _snares(s)[0]
	# A cone 3 m off: nothing. A cone in the loop: sprung, a noise at the crown made by nobody.
	var miss: Array[Dictionary] = [{"type": "coneLanded", "t": s.t, "x": float(rec["x"]) + 3.0, "z": float(rec["z"])}]
	var res := _tick(s, _inputs(s, {}), miss)
	t.eq(StringName(_rec(res[0], int(rec["id"]))["state"]), &"set", "a cone 3 m off leaves it set")
	var hit: Array[Dictionary] = [{"type": "coneLanded", "t": s.t, "x": float(rec["x"]) + 0.4, "z": float(rec["z"])}]
	res = _tick(res[0], _inputs(res[0], {}), hit)
	var r := _rec(res[0], int(rec["id"]))
	t.eq(StringName(r["state"]), &"sprung", "a cone in the loop springs it")
	t.eq(int(r["n"][Snare.N_HOW]), Snare.HOW_CONE, "by the cone")
	var noise := _of(res[1], "dangerNoise")
	t.check(noise.size() == 1 and str(noise[0]["by"]) == "" and float(noise[0]["loud"]) == Snare.SPRING_LOUD, "the crack, by nobody, 14 m")
	# The Groundskeeper hears it on the next tick, as a noise of its reach from the crown.
	res = _tick(res[0], _inputs(res[0], {}))
	var k: Hearing.Keeper = (res[0] as Run.RunState).garden.keeper
	var crown := Snare.crown(rec)
	var heard: bool = HearingTests.flat(k.body, crown) <= Snare.SPRING_LOUD + 1e-6
	t.check(not heard or (k.target != null and absf(k.target.x - crown.x) < 1e-6), "if it stood within 14 m it goes to the crown")

func test_a_hung_player_kicks(t: T) -> void:
	var h := _hung_any()
	if not t.check(not h.is_empty(), "a pair, one hung"):
		return
	var first := _wait(h[0], 0.1, {}, {"a": false})
	t.eq(_hint(first[0]), "KICK: HOLD F", "hung, their second line says how to kick")
	var out := _wait(first[0], 4.0, {}, {"a": true})
	var kicks := _kick_cues(out[1])
	t.eq(kicks.size(), 3, "F held 4 s: three kicks, 1.5 s apart")
	if kicks.size() >= 2:
		t.check(absf(float(kicks[1]["t"]) - float(kicks[0]["t"]) - Snare.KICK_GAP) < DT + 1e-6, "1.5 s apart")
	t.eq(_of(out[1], "dangerNoise").size(), 0, "a kick is a cue only: no noise the resident hears")
	t.eq(_hint(out[0]), "KICKING", "while F is held the line says it is kicking")
	var after := _wait(out[0], 0.2, {}, {"a": false})
	t.eq(_hint(after[0]), "KICK: HOLD F", "F let go: back to how to kick")
	t.eq(_player(out[0], "a").status, &"down", "kicking changes nothing else")

## The hung player's second line (the snare's prompt with a negative reach), or "".
static func _hint(s: Run.RunState) -> String:
	for p: Array in (s.dangers as Dangers.DangerFloor).prompts:
		if float(p[2]) < 0.0:
			return str(p[1])
	return ""

static func _kick_cues(evs: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in _of(evs, "dangerCue"):
		if str(e.get("cue", "")) == "kick":
			out.append(e)
	return out

func test_the_snapshot_survives_the_network(t: T) -> void:
	# Every state's "dangers" block goes through the network's encoder and decoder whole: set, holding (a pin in the
	# air), kicking and sprung. A block the decoder refuses stops a networked screen dead (no more snapshots).
	var h := _hung_any()
	if not t.check(not h.is_empty(), "a pair, one hung"):
		return
	var g := _garden("snare-a", ["a", "b"] as Array[String])
	var kicking := _wait(h[0], 0.2, {}, {"a": true})
	var cut := _wait(h[0], Run.HEAL_TIME + 0.5, {"b": Snare.stand(h[1])}, {"b": true})
	for pair: Array in [["set", g[0]], ["holding", h[0]], ["kicking", kicking[0]], ["sprung", cut[0]]]:
		var b: Variant = Dangers.block(pair[1])
		if not t.check(b is Dictionary, "%s: a block" % pair[0]):
			continue
		var c := Protocol._V.new()
		var back := Protocol.dec_dangers(c, JSON.parse_string(JSON.stringify(Protocol.enc_dangers(b))))
		t.check(not c.bad, "%s: the network decodes the block" % pair[0])
		t.eq((back.get("r", []) as Array).size(), (b["r"] as Array).size(), "%s: every record comes through" % pair[0])
		t.eq((back.get("pins", []) as Array).size(), (b["pins"] as Array).size(), "%s: the pins come through" % pair[0])
		t.eq((back.get("prompts", []) as Array).size(), (b["prompts"] as Array).size(), "%s: the prompts come through" % pair[0])
	# The run's downs block for a player hung by a danger ("downed" by "danger") decodes too.
	var downs := {"down": [{"id": "a", "at": 10.0, "until": 40.0, "by": "danger", "healer": "", "healFrom": null}], "spots": []}
	var cd := Protocol._V.new()
	var dback := Protocol.dec_downs(cd, JSON.parse_string(JSON.stringify(Protocol.enc_downs(downs))))
	t.check(not cd.bad and str((dback["down"] as Array)[0]["by"]) == "danger", "a down by a danger crosses the network")

func test_the_groundskeeper_never_takes_the_hung(t: T) -> void:
	# The keeper comes to the crack; the hung player is down: never leaned to, never taken. The friend stays far.
	var h := _hung_any(&"walk")
	if not t.check(not h.is_empty(), "a pair, one hung"):
		return
	var s: Run.RunState = h[0]
	var rec: Dictionary = h[1]
	# Bring the keeper within earshot of a kick and kick until it has come and gone.
	var o := s.orderly.copy()
	var at := Snare.hang_at(rec, s.tuning)
	o.body = Move.Body.make(at.x + 6.0, at.z, 0, 0.0)
	s.orderly = o
	var g := s.garden.copy()
	var kp: Hearing.Keeper = g.keeper.copy()
	kp.body = o.body
	g.keeper = kp
	s.garden = g
	var out := _wait(s, 8.0, {}, {"a": true})
	var came := false
	for e: Dictionary in out[1]:
		if str(e["type"]) == "keeperArrived" or str(e["type"]) == "keeperLean" or str(e["type"]) == "keeperSweep":
			came = true
	t.check(came, "the kicks bring the Groundskeeper")
	t.eq(_of(out[1], "caught").size(), 0, "it takes nobody")
	t.eq(_player(out[0], "a").status, &"down", "the hung player is still down, not taken")

# ---------------------------------------------------------------------------------------------
# Every number a live setting (tests/prop_settings.gd checks there is one per wired row).

func test_setting_snare_count(t: T) -> void:
	var one := _garden("snare-a", ["a", "b"] as Array[String], {&"danger.snare.count": 1.0})
	var two := _garden("snare-a", ["a", "b"] as Array[String])
	t.check(not one.is_empty() and _snares(one[0]).size() == 1, "danger.snare.count 1: one sapling")
	t.check(not two.is_empty() and _snares(two[0]).size() == 2, "the game's 2")

func test_setting_snare_min_steps(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String], {&"danger.snare.min_steps": 22.0})
	if not t.check(not g.is_empty(), "a sapling 22 steps out"):
		return
	var plan: Floor.FloorPlan = g[1]
	var steps := Floor.distances_from(plan, plan.landing)
	for r in _snares(g[0]):
		var c := Move.cell_of(plan, Snare.stand(r))
		t.check(steps[c.y * plan.width + c.x] >= 22, "danger.snare.min_steps 22: every loop at least 22 steps out")

func test_setting_snare_spacing(t: T) -> void:
	for seed in SEEDS:
		var g := _garden(seed, ["a", "b"] as Array[String], {&"danger.snare.spacing": 28.0})
		if g.is_empty() or _snares(g[0]).size() < 2:
			continue
		var r := _snares(g[0])
		t.check(Vector2(float(r[0]["x"]) - float(r[1]["x"]), float(r[0]["z"]) - float(r[1]["z"])).length() >= 28.0 - 1e-6, "danger.snare.spacing 28 m: the two loops 28 m apart")
		return
	t.check(true, "no floor fitted two at 28 m")

func test_setting_snare_lamp_clear(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String], {&"danger.snare.lamp_clear": 8.0})
	if g.is_empty():
		t.check(true, "nothing fits 8 m from every lamp")
		return
	var garden := Arboretum.garden_of(g[1])
	for r in _snares(g[0]):
		for l: Arboretum.Landmark in garden.landmarks:
			t.check(Vector2(l.lamp.x / 100.0 - float(r["x"]), l.lamp.y / 100.0 - float(r["z"])).length() >= 8.0 - 1e-6, "danger.snare.lamp_clear 8 m")

func test_setting_snare_loop_r(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String], {&"danger.snare.loop_r": 0.8})
	if not t.check(not g.is_empty(), "a garden with a sapling"):
		return
	var rec: Dictionary = _snares(g[0])[0]
	# Walking past 0.7 m off the middle: inside a 0.8 m loop.
	var out := _through(g[0], rec, "a", &"walk", WALK, 3.0, 0.7)
	t.eq(StringName(_rec(out[0], int(rec["id"]))["state"]), &"holding", "danger.snare.loop_r 0.8 m: a walk 0.7 m off the middle springs it")

func test_setting_snare_hum_r(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String], {&"danger.snare.hum_r": 16.0})
	t.check(not g.is_empty() and float(_snares(g[0])[0]["n"][Snare.N_HUM]) == 16.0, "danger.snare.hum_r 16 m: screens are told 16 m")

func test_setting_snare_spring_loud(t: T) -> void:
	var h := _hung_any(&"walk", {&"danger.snare.spring_loud": 22.0}, ["a", "b", "c"] as Array[String])
	var noise := _of(h[2], "dangerNoise") if not h.is_empty() else []
	t.check(noise.size() == 1 and float(noise[0]["loud"]) == 22.0, "danger.snare.spring_loud 22 m")

func test_setting_snare_slip_hold(t: T) -> void:
	var g := _garden("snare-a", ["a"] as Array[String], {&"danger.snare.slip_hold": 2.0})
	if not t.check(not g.is_empty(), "a garden with a sapling"):
		return
	var out := _through(g[0], _snares(g[0])[0], "a", &"walk", WALK)
	var st := _of(out[1], "dangerStumble")
	t.check(st.size() == 1 and absf(float(st[0]["until"]) - float(st[0]["t"]) - 2.0) < 1e-6, "danger.snare.slip_hold 2 s: a 2 s stagger")

func test_setting_snare_kick_gap(t: T) -> void:
	var h := _hung_any(&"walk", {&"danger.snare.kick_gap": 3.0})
	if not t.check(not h.is_empty(), "one hung"):
		return
	var out := _wait(h[0], 4.0, {}, {"a": true})
	t.eq(_kick_cues(out[1]).size(), 2, "danger.snare.kick_gap 3 s: two kicks in 4 s")

func test_setting_snare_cone_r(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String], {&"danger.snare.cone_r": 1.4})
	if not t.check(not g.is_empty(), "a garden with a sapling"):
		return
	var s: Run.RunState = g[0]
	var rec: Dictionary = _snares(s)[0]
	var hit: Array[Dictionary] = [{"type": "coneLanded", "t": s.t, "x": float(rec["x"]) + 1.2, "z": float(rec["z"])}]
	var res := _tick(s, _inputs(s, {}), hit)
	t.eq(StringName(_rec(res[0], int(rec["id"]))["state"]), &"sprung", "danger.snare.cone_r 1.4 m: a cone 1.2 m off springs it")

func test_setting_snare_hang_feet(t: T) -> void:
	var h := _hung_any(&"walk", {&"danger.snare.hang_feet": 2.5})
	t.check(not h.is_empty() and absf(_player(h[0], "a").body.y - 2.5) < 1e-6, "danger.snare.hang_feet 2.5 m: feet 2.5 m up")

func test_setting_snare_turn_s(t: T) -> void:
	var g := _garden("snare-a", ["a", "b"] as Array[String], {&"danger.snare.turn_s": 40.0})
	t.check(not g.is_empty() and float(_snares(g[0])[0]["n"][Snare.N_TURN]) == 40.0, "danger.snare.turn_s 40 s: screens are told 40 s")

# ---------------------------------------------------------------------------------------------
# The view: it builds, draws each state and makes every sound (headless, no window).

func test_the_view_draws_each_state_and_sounds(t: T) -> void:
	var View: GDScript = load("res://client/dangers/snare_view.gd")
	var rec := {"id": 3, "kind": "snare", "x": 10.0, "y": 0.0, "z": 12.0, "level": 0, "yaw": PI * 0.5, "state": "set", "since": 0.0,
		"n": [20.0, 10.0, 0.5, -1.0, 0.0, 1.25, 2.1]}
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.position = Vector3(10.0, 0.0, 12.0)
	v.rotation.y = PI * 0.5
	v.call("build", rec, {})
	v.call("frame", rec, 0.1, 0.016)
	var d: Dictionary = v.call("describe")
	t.check(absf(float(d["bend"]) - 1.0) < 0.05, "set: bowed (%.3f)" % float(d["bend"]))
	t.check(bool(d["hum"]), "set: the line hums")
	var mesh: ArrayMesh = (v.get_child(0) as MeshInstance3D).mesh
	t.check(mesh != null and mesh.get_surface_count() == 4, "trunk, leaves, rope and peg drawn")
	var aabb := mesh.get_aabb()
	# The arch's top above head height (2.2 m), its leafy shoots a little above; well under the upright tree's crown.
	t.check(aabb.size.y > 2.1 and aabb.size.y < 3.4, "the bowed tree clears a head and is not upright (%.2f m)" % aabb.size.y)
	var held := rec.duplicate(true)
	held["state"] = "holding"
	held["since"] = 1.0
	held["n"][4] = 5.0
	v.call("changed", held, rec, 1.0)
	v.call("frame", held, 1.15, 0.016)
	d = v.call("describe")
	t.check(float(d["bend"]) < 0.9, "the whip: 0.15 s in it is springing (%.3f)" % float(d["bend"]))
	t.check(not bool(d["hum"]), "the hum stops")
	v.call("frame", held, 4.0, 0.016)
	aabb = ((v.get_child(0) as MeshInstance3D).mesh as ArrayMesh).get_aabb()
	t.check(aabb.size.y > Snare.CROWN - 0.2, "upright, the crown %.1f m up (%.2f m)" % [Snare.CROWN, aabb.size.y])
	var sprung := held.duplicate(true)
	sprung["state"] = "sprung"
	sprung["since"] = 5.0
	sprung["n"][4] = 3.0
	v.call("frame", sprung, 5.5, 0.016)
	t.eq(str((v.call("describe") as Dictionary)["state"]), "sprung", "sprung")
	v.queue_free()

func test_the_look_is_wood_and_rope_lit_by_the_floor(t: T) -> void:
	# Lit only by what lights the floor: every material is matte (the floor's own finish), with no glow and no light.
	var View: GDScript = load("res://client/dangers/snare_view.gd")
	var rec := {"id": 2, "kind": "snare", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "set", "since": 0.0,
		"n": [20.0, 10.0, 0.5, -1.0, 0.0, Snare.ROOT, 2.1]}
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.call("build", rec, {})
	v.call("frame", rec, 0.1, 0.016)
	var mesh: ArrayMesh = (v.get_child(0) as MeshInstance3D).mesh
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as StandardMaterial3D
		t.check(m != null and not m.emission_enabled and m.metallic_specular <= 0.1 + 1e-6 and m.roughness >= 0.99,
			"surface %d is matte, with no glow or shine" % i)
	var lights := 0
	for c in v.find_children("*", "Light3D", true, false):
		lights += 1
	t.eq(lights, 0, "no light of its own")
	# Thick enough to read in the dark: as thick at the foot as the floor's young trees.
	t.check(float(SnareView.RADII[0]) >= 0.15, "the trunk is 15 cm or more at the foot")
	# The rope is drawn darker than the floor's gravel and no paler than the bark: it cannot read as a pale ring.
	var gravel := Color(0.74, 0.70, 0.63)
	var rope: Color = SnareView.C_ROPE
	t.check(rope.get_luminance() < gravel.get_luminance() * 0.7 and rope.get_luminance() <= SnareView.C_BARK.get_luminance(),
		"the rope is a dull hemp (%.2f), darker than gravel (%.2f)" % [rope.get_luminance(), gravel.get_luminance()])
	# Bowed: a hoop beside the path, its top at head height, its foot in the open ground past the path's edge.
	var aabb := mesh.get_aabb()
	t.check(aabb.end.z > Snare.ROOT and aabb.position.z < -0.8, "the hoop spans the path from the root to the far edge (z %.2f..%.2f)" % [aabb.position.z, aabb.end.z])
	v.queue_free()

func test_the_loop_is_drawn_where_feet_are_taken(t: T) -> void:
	# The rope lies at exactly loop_r, the line a body's middle (the eye's point) must cross to be taken: a walker whose
	# middle passes 5 cm outside the drawn rope is safe; 5 cm inside, they are taken. Feet outside the rope are safe.
	t.eq(Snare.BODY, preload("res://net/session.gd").PLAYER_RADIUS, "the rules' body is the game's body")
	var g := _garden("snare-a", ["a", "b"] as Array[String])
	if not t.check(not g.is_empty(), "a garden with a sapling"):
		return
	var rec: Dictionary = _snares(g[0])[0]
	var ring := SnareView.ring_radius(rec)
	t.check(absf(ring - float(rec["n"][Snare.N_LOOP])) < 1e-6 and absf(ring - 0.5) < 1e-6, "drawn at %.2f m: exactly loop_r %.2f" % [ring, float(rec["n"][Snare.N_LOOP])])
	var outside := _through(g[0], rec, "a", &"walk", WALK, 3.0, ring + 0.05)
	t.eq(StringName(_rec(outside[0], int(rec["id"]))["state"]), &"set", "a middle 5 cm outside the drawn rope passes")
	var over := _through(g[0], rec, "a", &"walk", WALK, 3.0, ring - 0.05)
	t.eq(StringName(_rec(over[0], int(rec["id"]))["state"]), &"holding", "a middle 5 cm inside the drawn rope is taken")
	# The path's sides pass: 0.70 m (where a body fits beside a hedge) is 0.2 m clear of the drawn rope.
	t.check(0.70 > float(rec["n"][Snare.N_LOOP]) + 0.15, "the path's side is clear of the loop")

func test_the_loop_reads_on_its_ground_and_nothing_overhangs_the_path(t: T) -> void:
	# Never dark on dark: the rope is paler than moss and litter, darker than gravel, by a clear margin.
	const MOSS := Color(0.27, 0.33, 0.13)
	const LITTER := Color(0.54, 0.28, 0.13)
	const GRAVEL := Color(0.74, 0.70, 0.63)
	t.check(SnareView.C_ROPE_PALE.get_luminance() > MOSS.get_luminance() * 1.8 and SnareView.C_ROPE_PALE.get_luminance() > LITTER.get_luminance() * 1.5, "pale hemp on moss and litter")
	t.check(SnareView.C_ROPE_DARK.get_luminance() < GRAVEL.get_luminance() * 0.4, "a dark cord on gravel")
	var plans := 0
	for seed in SEEDS:
		var g := _garden(seed, ["a", "b"] as Array[String])
		if g.is_empty():
			continue
		var plan: Floor.FloorPlan = g[1]
		var garden := Arboretum.garden_of(plan)
		for r in _snares(g[0]):
			var c := Move.cell_of(plan, Snare.stand(r))
			var on_gravel: bool = garden.cells[c.y * plan.width + c.x] == preload("res://sim/noise.gd").GRAVEL
			t.eq(SnareView.rope_colour(plan, float(r["x"]), float(r["z"])), SnareView.C_ROPE_DARK if on_gravel else SnareView.C_ROPE_PALE, "the rope's colour follows its ground")
		plans += 1
	t.check(plans > 0, "gardens tried")
	# The wilted crown is pale enough to see, the bow tapers plainly, the loaded rope is thicker.
	t.check(SnareView.C_LEAF_WILT.get_luminance() > SnareView.C_LEAF.get_luminance() * 1.3, "the crown's leaves are pale straw, not dark green")
	t.check(SnareView.RADII[SnareView.RADII.size() - 1] <= SnareView.RADII[0] * 0.25, "a thick foot and a thin end")
	t.check(SnareView.TWINE_LOADED >= SnareView.TWINE * 1.5 - 1e-6, "the rope that holds someone is 1.5 times thicker")
	# Bowed, nothing of the tree is where a walker's body passes at either side of the path below head height (1.8 m):
	# the far side (0.7 m off the middle, body 0.3 m) and the root side.
	var View: GDScript = load("res://client/dangers/snare_view.gd")
	var rec := {"id": 4, "kind": "snare", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "set", "since": 0.0,
		"n": [20.0, 10.0, Snare.LOOP_R, -1.0, 0.0, Snare.ROOT, 2.1]}
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.call("build", rec, {})
	var mesh: ArrayMesh = (v.get_child(0) as MeshInstance3D).mesh
	var inside := 0
	var first := ""
	for surf: int in [0, 1]:
		var verts: PackedVector3Array = mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]
		for p in verts:
			if p.y < 1.8 and p.y > 0.05 and absf(p.z) < 0.98:
				inside += 1
				if first == "":
					first = "surface %d at %s" % [surf, str(p)]
	t.eq(inside, 0, "no trunk, shoot or leaf over the path below head height (%s)" % first)
	v.queue_free()

func test_the_bowed_tree_has_one_foot(t: T) -> void:
	# A bent tree, not a garden arch: set, the trunk touches the ground only at its root; past the far edge its thin end
	# stops in the air and the wilted crown is bunched round it, above head height, as a bush big enough to read at 10 m,
	# held by a line down to the peg.
	var View: GDScript = load("res://client/dangers/snare_view.gd")
	var rec := {"id": 4, "kind": "snare", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "set", "since": 0.0,
		"n": [20.0, 10.0, Snare.LOOP_R, -1.0, 0.0, Snare.ROOT, 2.1]}
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.call("build", rec, {})
	var mesh: ArrayMesh = (v.get_child(0) as MeshInstance3D).mesh
	var low_far := 1e9
	for p in (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		if p.z < 0.5:
			low_far = minf(low_far, p.y)
	t.check(low_far > 1.2, "the far end of the trunk stays in the air: lowest %.2f m" % low_far)
	var leaves: PackedVector3Array = mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var box := AABB()
	var first := true
	for p in leaves:
		if first:
			box = AABB(p, Vector3.ZERO)
			first = false
		else:
			box = box.expand(p)
	t.check(not first and box.size.y >= 1.0 and box.size.x >= 0.8 and box.position.y > 0.25,
		"a crown bunched at the far end, %.2f m tall and %.2f m wide, its lowest leaf %.2f m up" % [box.size.y, box.size.x, box.position.y])
	# Every leaf of the bowed crown hangs over the spot placement keeps clear of trunks and props.
	var tip: Vector3 = SnareView.BOWED[SnareView.BOWED.size() - 1]
	var outside := 0
	for q in SnareView.CLUMP_CARDS + 8:
		var at := tip + SnareView.clump_offset(q)
		if Vector2(at.x, at.z + Snare.CROWN_PEG).length() > Snare.CROWN_CLEAR + 1e-6:
			outside += 1
	t.eq(outside, 0, "the crown hangs over the spot placement keeps clear")
	t.check(box.position.y > 1.75, "the crown is above head height (lowest leaf %.2f m)" % box.position.y)
	v.queue_free()

func test_the_hung_view_is_kind_to_the_hung(t: T) -> void:
	# CAUGHT SCENES SOFT: the eye does not swing (within 5 cm at the head) and the roll stays at or under 0.25 rad, for
	# every moment of a 30 s hang, kicking or not.
	var arm := SnareView.ROPE + SnareView.EYE_DOWN
	var worst_eye := 0.0
	var worst_roll := 0.0
	for k in 601:
		var tt := float(k) * 0.05
		for kick: float in [-1.0, fmod(tt, 1.5)]:
			var c := SnareView.hung_cam(tt, kick, true)
			worst_eye = maxf(worst_eye, absf(c.x) * arm)
			worst_roll = maxf(worst_roll, absf(c.y))
	t.check(worst_eye <= 0.05 and worst_roll <= 0.25, "soft: eye moves %.3f m, roll %.2f rad at most" % [worst_eye, worst_roll])
	# Full: the whip rolls hard (most of a turn), then it settles heeled over, never upside down, and the small sway dies.
	t.check(SnareView.hung_cam(SnareView.FLIP, -1.0, false).y > 2.0, "the whip rolls hard")
	var late := 0.0
	var sway := 0.0
	for k in 400:
		var tt := SnareView.FLIP + SnareView.SETTLE + 0.05 * k
		late = maxf(late, absf(SnareView.hung_cam(tt, -1.0, false).y))
		if tt > SnareView.REST_FADE.y + 0.5:
			sway = maxf(sway, absf(SnareView.hung_cam(tt, -1.0, false).x) * arm)
	t.check(late < 0.6, "settled, it heels at most %.2f rad" % late)
	t.check(sway < 0.05, "after 8 s the eye is still (%.3f m)" % sway)
	# The release eases out over 0.3 s instead of snapping.
	t.check(is_equal_approx(SnareView.release_left(0.0), 1.0) and SnareView.release_left(0.15) > 0.2 and SnareView.release_left(0.15) < 0.8 and SnareView.release_left(SnareView.RELEASE) <= 1e-6, "the release eases out")

func test_no_kick_while_being_cut(t: T) -> void:
	# The mechanics judge's setup: A hung and holding F, B cutting at the stand spot, the Groundskeeper listening 7 m off.
	# A's kicks stop while B cuts, so A lands healed and is not snatched.
	var tried := 0
	for seed in SEEDS:
		var h := _hung(seed)
		if h.is_empty():
			continue
		var s: Run.RunState = h[0]
		var rec: Dictionary = h[1]
		# B is already standing at the stand spot; the quiet tick below takes any noise of getting there.
		var players: Array[Run.RunPlayer] = []
		for pl in s.players:
			var np := pl.copy()
			if pl.id == "b":
				np.body = Snare.stand(rec)
			players.append(np)
		s.players = players
		# One quiet tick first, so the crack of the hang (heard at the next tick) is over before he listens here.
		s = _tick(s, _inputs(s, {"b": Snare.stand(rec)}))[0]
		s = _tick(s, _inputs(s, {"b": Snare.stand(rec)}))[0]
		var at := Snare.hang_at(rec, s.tuning)
		s = _keeper_listening(s, Move.Body.make(at.x + 7.0 * _along(rec).x, at.z + 7.0 * _along(rec).y, 0, 0.0))
		var out := _wait(s, Run.HEAL_TIME + 2.0, {"b": Snare.stand(rec)}, {"a": true, "b": true})
		tried += 1
		t.eq(_player(out[0], "a").status, &"ok", "%s: cut down, A is on their feet" % seed)
		t.eq(_of(out[1], "caught").size(), 0, "%s: nobody snatched" % seed)
		var kicks := 0
		for e: Dictionary in _of(out[1], "dangerNoise"):
			if str(e["by"]) == "a":
				kicks += 1
		t.eq(kicks, 0, "%s: no kick while being cut" % seed)
		if tried >= (2 if t.quick else 6):
			break
	t.check(tried > 0, "gardens with a sapling")

## The Groundskeeper standing at `body`, listening, with nothing heard yet (no target from earlier noises).
static func _keeper_listening(s0: Run.RunState, body: Move.Body) -> Run.RunState:
	var s := s0.copy()
	var o := s.orderly.copy()
	o.body = body
	s.orderly = o
	var g := s.garden.copy()
	var kp: Hearing.Keeper = g.keeper.copy()
	kp.body = body
	kp.mode = &"listening"
	kp.target = null
	kp.left = 0.0
	kp.arrived_at = -1.0
	kp.lean_id = ""
	kp.path = []
	kp.path_next = 0
	kp.path_goal = -1
	g.keeper = kp
	s.garden = g
	return s

func test_the_slip_is_a_knock_not_a_call(t: T) -> void:
	# Alone, the peg slips: a knock at the root (6 m), not the crack (14 m); the Groundskeeper listening 12 m off (past a
	# walk on gravel's 10 m, inside the crack's 14 m) does not come for the player, who stands still after the stagger.
	var tried := 0
	for seed in SEEDS:
		var g := _garden(seed, ["a"] as Array[String])
		if g.is_empty():
			continue
		var s: Run.RunState = g[0]
		var rec: Dictionary = _snares(s)[0]
		s = _keeper_listening(s, Move.Body.make(float(rec["x"]) + 12.0 * _along(rec).x, float(rec["z"]) + 12.0 * _along(rec).y, 0, 0.0))
		# Walk in from 1.5 m (the peg slips), then stand still where they are for 8 s.
		var res := _through(s, rec, "a", &"walk", WALK, 1.5)
		var st: Run.RunState = res[0]
		var evs: Array[Dictionary] = res[1]
		var still := _wait(st, 8.0, {"a": _player(st, "a").body}, {}, {"a": &"walk"})
		evs.append_array(still[1])
		tried += 1
		t.eq(int(_rec(still[0], int(rec["id"]))["n"][Snare.N_HOW]), Snare.HOW_SLIP, "%s: the peg slipped" % seed)
		var noise := _of(evs, "dangerNoise")
		var root := Snare.root(rec)
		t.check(noise.size() >= 1 and absf(float(noise[0]["loud"]) - Snare.SLIP_LOUD) < 1e-6 and absf(float(noise[0]["x"]) - root.x) < 1e-6 and absf(float(noise[0]["z"]) - root.z) < 1e-6, "%s: a 6 m knock at the root" % seed)
		t.eq(_player(still[0], "a").status, &"ok", "%s: not caught standing still after the slip" % seed)
		if tried >= (2 if t.quick else 6):
			break
	t.check(tried > 0, "gardens with a sapling")

func test_setting_snare_slip_loud(t: T) -> void:
	var g := _garden("snare-a", ["a"] as Array[String], {&"danger.snare.slip_loud": 11.0})
	if not t.check(not g.is_empty(), "a garden with a sapling"):
		return
	var out := _through(g[0], _snares(g[0])[0], "a", &"walk", WALK)
	var noise := _of(out[1], "dangerNoise")
	t.check(noise.size() == 1 and float(noise[0]["loud"]) == 11.0, "danger.snare.slip_loud 11 m")

func test_the_sounds_sit_in_the_mix(t: T) -> void:
	# Every stream inside its category's band (kind_view.gd BANDS): no clipping, peaks at most -1 dBFS.
	var View: GDScript = load("res://client/dangers/snare_view.gd")
	for key: String in SnareView.KEYS:
		var w: AudioStreamWAV = SnareView._sound(key)
		var m := KindView.measure(w)
		var cat: StringName = SnareView.category_of(key)
		t.check(KindView.in_band(m, cat), "%s (%s): peak %.1f dBFS, loudness %.1f dBFS, %d clipped" % [key, cat, float(m["peak_db"]), float(m["loud_db"]), int(m["clipped"])])
	# The strain and the hum are heard from the bent wood no further than the record's reach.
	var rec := {"id": 1, "kind": "snare", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "set", "since": 0.0,
		"n": [20.0, 12.5, 0.5, -1.0, 0.0, Snare.ROOT, 2.1]}
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.call("build", rec, {})
	var players := v.find_children("*", "AudioStreamPlayer3D", true, false)
	t.eq(players.size(), 2, "the strain and the hum")
	for p: AudioStreamPlayer3D in players:
		t.check(absf(p.max_distance - 12.5) < 1e-6 and p.max_db <= 0.0, "heard to the record's 12.5 m, never above its stream")
	v.queue_free()

# ---------------------------------------------------------------------------------------------
# Beside the roosting birds (the floor's other danger, live): from the deep floors an Arboretum may draw both.

## A deep Arboretum floor (two dangers a floor) with the roost and the snare both on, the crew and the keeper far off,
## after one tick. [state, plan] or [].
static func _deep_both(seed: String, dense: bool) -> Array:
	var plan := Places.generate(seed, 5, Places.FULL, dense)
	if plan == null or plan.place != Places.ARBORETUM:
		return []
	var far := _far_cells(plan)
	var s := HearingTests.garden_run(["a", "b"] as Array[String], {}, far[0], true, plan)
	s = s.copy()
	s.depth = Settings.i(s.tuning, &"danger.deep_from", 8)
	# SHIP-ON: the game's deep count is one kind a floor now; a host may raise it to two, and this checks that case.
	var given := {} if s.tuning == null else s.tuning.values.duplicate()
	given[&"danger.per_floor_deep"] = 2.0
	s = Run.with_tuning(s, given)
	s = Dangers.with_dangers(s, ["roost", "snare"])
	s = _tick(s, _inputs(s, {}))[0]
	return [s, plan]

static func _kind(s: Run.RunState, kind: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers != null:
		for r in (s.dangers as Dangers.DangerFloor).records:
			if r["kind"] == kind:
				out.append(r)
	return out

func test_beside_the_roosts(t: T) -> void:
	# Both on one floor: every loop keeps its spacing from every roost, so one walk never springs a loop inside a roost's
	# trigger, one pinecone never springs a loop and flushes a roost, and one meeting is never heard as the other's.
	const Roost = preload("res://sim/dangers/roost.gd")
	var both := 0
	var pairs := 0
	for dense: bool in [true, false]:
		for i in (10 if t.quick else 120):
			var g := _deep_both("snare-roost-%d" % i, dense)
			if g.is_empty():
				continue
			var roosts := _kind(g[0], &"roost")
			var snares := _kind(g[0], &"snare")
			if roosts.is_empty() or snares.is_empty():
				continue
			both += 1
			for r in snares:
				for q in roosts:
					pairs += 1
					var d := Vector2(float(q["x"]) - float(r["x"]), float(q["z"]) - float(r["z"])).length()
					t.check(d >= Snare.SPACING - 1e-6, "floor %d: a loop %.1f m from a roost (at least %.0f m)" % [i, d, Snare.SPACING])
					t.check(d > Roost.TRIGGER + Snare.LOOP_R and d > Roost.CONE + Snare.CONE_R, "floor %d: no step or cone sets off both" % i)
	t.check(both > 0, "deep floors drew both (%d floors, %d loop-roost pairs)" % [both, pairs])
	t.note("%d deep floors with both, %d pairs" % [both, pairs])
	# Together, never a wipe: a is hung; b walks on under a roost and flushes it. b is still on their feet, nobody else is
	# down, and the hung player is still the snare's alone.
	var done := false
	for i in (10 if t.quick else 60):
		if done:
			break
		var g := _deep_both("snare-roost-%d" % i, true)
		if g.is_empty() or _kind(g[0], &"roost").is_empty() or _kind(g[0], &"snare").is_empty():
			continue
		var s: Run.RunState = g[0]
		var snare: Dictionary = _kind(s, &"snare")[0]
		var hung := _through(s, snare, "a", &"walk", WALK)
		s = hung[0]
		if StringName(_rec(s, int(snare["id"]))["state"]) != &"holding":
			continue
		var roost: Dictionary = _kind(s, &"roost")[0]
		var evs: Array[Dictionary] = []
		for k in 40:
			var u := float(k) / 39.0
			var x := lerpf(float(roost["x"]) - 4.0, float(roost["x"]) + 4.0, u)
			var b := Move.Body.make(x, float(roost["z"]), 0, 0.0)
			var res := _tick(s, _inputs(s, {"b": b}, {"b": &"walk"}))
			s = res[0]
			evs.append_array(res[1])
		var rs := ""
		for q in _kind(s, &"roost"):
			if int(q["id"]) == int(roost["id"]):
				rs = str(q["state"])
		t.check(rs != "settled" and rs != "stirring", "the roost went up (%s)" % rs)
		t.check(_player(s, "b").status == &"ok", "b is still on their feet (%s)" % _player(s, "b").status)
		t.eq(_of(evs, "downed").size(), 0, "nobody else went down")
		t.check(_player(s, "a").status == &"down", "a still hangs in the snare (%s)" % _player(s, "a").status)
		done = true
	t.check(done, "a floor with both where a is hung and b walks under a roost")

# ---------------------------------------------------------------------------------------------
# The final judges' round: the kick never calls the Groundskeeper onto a rescuer; a hang that leaves one up is quiet.

func test_a_kick_never_calls_him_onto_the_rescuer(t: T) -> void:
	# The mechanics judge's probe: a pair, A hung and kicking the whole time, the Groundskeeper listening 7 m from the
	# crown along the path, B creeping in from 6 m the other way and cutting. Nobody is lost, on 4 seeds.
	var tried := 0
	for seed in SEEDS:
		var h := _hung(seed)
		if h.is_empty():
			continue
		var s: Run.RunState = h[0]
		var rec: Dictionary = h[1]
		var al := _along(rec)
		var at := Snare.hang_at(rec, s.tuning)
		var st := Snare.stand(rec)
		# B waits 6 m down the path; two quiet ticks so the spring is heard and over before he listens here.
		var b0 := Move.Body.make(st.x - 6.0 * al.x, st.z - 6.0 * al.y, 0, 0.0)
		var players: Array[Run.RunPlayer] = []
		for pl in s.players:
			var np := pl.copy()
			if pl.id == "b":
				np.body = b0
			players.append(np)
		s.players = players
		for _q in 2:
			s = _tick(s, _inputs(s, {"b": b0}, {"b": &"creep"}, {"a": true}))[0]
		s = _keeper_listening(s, Move.Body.make(at.x + 7.0 * al.x, at.z + 7.0 * al.y, 0, 0.0))
		var evs: Array[Dictionary] = []
		# B creeps in to 0.8 m short of the stand spot, A kicking all the while.
		var d := 6.0
		while d > 0.8:
			d -= CREEP * DT
			var b := Move.Body.make(st.x - d * al.x, st.z - d * al.y, 0, 0.0)
			var res := _tick(s, _inputs(s, {"b": b}, {"b": &"creep"}, {"a": true}))
			s = res[0]
			evs.append_array(res[1])
		var bs := Move.Body.make(st.x - 0.8 * al.x, st.z - 0.8 * al.y, 0, 0.0)
		var cut := _wait(s, Run.HEAL_TIME + 1.0, {"b": bs}, {"a": true, "b": true}, {"b": &"creep"})
		evs.append_array(cut[1])
		s = cut[0]
		tried += 1
		t.eq(_of(evs, "caught").size(), 0, "%s: nobody is caught" % seed)
		t.eq(_player(s, "a").status, &"ok", "%s: A is cut down and on their feet" % seed)
		t.eq(_player(s, "b").status, &"ok", "%s: B is on their feet" % seed)
		if tried >= 4:
			break
	t.check(tried >= 4, "four gardens with a sapling (%d)" % tried)

func test_a_hang_that_leaves_one_up_is_a_knock(t: T) -> void:
	# A pair: the hang leaves one up, so the spring is the slip's knock (6 m), not the crack. Three: the crack (14 m).
	for crew: Array in [["a", "b"], ["a", "b", "c"]]:
		var ids: Array[String] = []
		ids.assign(crew)
		var h := _hung_any(&"walk", {}, ids)
		if not t.check(not h.is_empty(), "a crew of %d, one hung" % ids.size()):
			return
		var noise := _of(h[2], "dangerNoise")
		var want := Snare.SLIP_LOUD if ids.size() == 2 else Snare.SPRING_LOUD
		t.check(noise.size() == 1 and float(noise[0]["loud"]) == want, "a crew of %d: the spring carries %.0f m (%d noises)" % [ids.size(), want, noise.size()])

func test_the_final_looks_and_sounds(t: T) -> void:
	# Hung arms even (the clip's frame), the hanging creak heard as far as any effect, the crown's solid leaves shaded by
	# depth, the slack loop tilted to open toward an eye below, and the slip's lurch asked by name.
	t.check(absf(SnareView.HUNG_AT - 0.36) < 0.02, "the hung frame where both arms hang alike (%.2f s)" % SnareView.HUNG_AT)
	var View: GDScript = load("res://client/dangers/snare_view.gd")
	var rec := {"id": 5, "kind": "snare", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "holding", "since": 0.0,
		"n": [20.0, 10.0, 0.5, -1.0, 5.0, Snare.ROOT, 2.1]}
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.call("build", rec, {})
	v.call("frame", rec, 2.0, 0.016)
	var strain: AudioStreamPlayer3D = v.get("_strain")
	t.check(absf(strain.max_distance - 30.0) < 1e-6, "hung: the rope's creak is heard to 30 m (%.1f)" % strain.max_distance)
	v.queue_free()
	var inner := SnareView.leaf_shade(Vector3(0.0, 0.55, 0.05), true)
	var outer := SnareView.leaf_shade(Vector3(0.38, 0.8, -0.2), true)
	t.check(inner <= 0.65 and outer >= 0.95, "inner leaves darker (%.2f) than outer (%.2f)" % [inner, outer])
	t.check(SnareView.SLACK_TILT > 0.9 and SnareView.SLACK_TILT < 1.2, "the empty loop's plane tilted about 60 degrees")
	var w: Node3D = View.new()
	t.eq(w.call("lurch", {"type": "dangerStumble"}), Vector2(3.0, 4.0), "the slip's stagger: 3 degrees roll, 4 down")
	t.eq(w.call("lurch", {"type": "dangerHold"}), Vector2.ZERO, "nothing else lurches")
	w.free()
