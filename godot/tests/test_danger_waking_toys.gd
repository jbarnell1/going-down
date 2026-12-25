extends RefCounted
## DG3, the Playroom's toys that wake (sim/dangers/waking_toys.gd, client/dangers/waking_toys_view.gd). Proved:
##   - off, or on with only another kind, changes nothing: a Playroom run steps to the same state and snapshots;
##   - the same seed gives the same toys, twice here and in a fresh process;
##   - the sound comes first: a walker heading for any toy hears the snore at least a second before the song's noise,
##     and the yawn always lasts at least a second;
##   - careful players pass: creeping round every toy close in, or standing beside it, never wakes one; walking past it
##     does (so the check is not empty); on hundreds of floors every toy keeps the placement rules and the quiet way;
##   - the freeze: a waker who stops for the yawn's last part sends it back to sleep; one who keeps walking makes it
##     sing; a second waker who keeps walking makes it sing even if the first froze;
##   - the cost: one song is one noise of `loud` at the toy blamed on the first waker still walking at the yawn's end
##     (never on one who froze); on the Playroom run it raises
##     the Minder's anger by exactly one noise lump; nothing else is ever asked (never down, held, moved or blinded);
##   - only players wake toys: the Minder walking past never does; the Minder's own rule is unchanged while no toy sings;
##   - every number is a live setting (test_setting_waking_toys_<name>).

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Playroom = preload("res://sim/playroom.gd")
const Annex = preload("res://sim/annex.gd")
const Rng = preload("res://sim/rng.gd")
const Settings = preload("res://sim/settings.gd")
const Seek = preload("res://sim/seek.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const Api = preload("res://sim/dangers/api.gd")
const Kind = preload("res://sim/dangers/waking_toys.gd")
const View = preload("res://client/dangers/waking_toys_view.gd")

const DT := 0.05
const IDS: Array[String] = ["p0", "p1", "p2"]
const KIND := &"waking_toys"
## Set in a child process (the fresh-process check): only the digest prints, every other test returns at once.
const CHILD_ENV := "DG3_CHILD_SEEDS"
const WALK := 3.0
const CREEP := 1.2
const SPRINT := 5.0

static func _child() -> bool:
	return OS.get_environment(CHILD_ENV) != ""

# --- placing on a bare floor ------------------------------------------------------------------------------------------

## A run state that is only a Playroom floor (what Dangers.keep_clear_of reads).
static func floor_state(seed: String, depth: int) -> Run.RunState:
	var s := Run.RunState.new()
	s.plan = Playroom.generate_playroom(seed, depth)
	s.car = Run.car_geometry(s.plan)
	return s

static func place_on(s: Run.RunState, tuning: Settings.Values = null, taken: Array[Dictionary] = []) -> Api.Place:
	var p := Api.Place.new()
	p.plan = s.plan
	p.place = &"playroom"
	p.depth = s.plan.depth
	p.floor_seed = s.plan.seed
	p.tuning = tuning
	p.rng = Rng.make_rng(s.plan.seed + ":danger:" + String(KIND))
	p.lift_steps = Floor.distances_from(s.plan, s.plan.landing)
	p.keep_clear = Dangers.keep_clear_of(s, null)
	p.taken = taken
	return p

static func toys(seed: String, depth: int, tuning: Settings.Values = null) -> Array[Dictionary]:
	var s := floor_state(seed, depth)
	return Kind.new().place(place_on(s, tuning))

static func digest(recs: Array[Dictionary]) -> String:
	var parts: Array[String] = []
	for r in recs:
		parts.append("%d:%.3f,%.3f,%.3f:%.4f:%s" % [int(r["level"]), float(r["x"]), float(r["y"]), float(r["z"]), float(r["yaw"]), str(r["n"])])
	return ";".join(parts).sha256_text().substr(0, 16)

# --- driving one toy's rules directly ---------------------------------------------------------------------------------

## One toy and the players near it, stepped tick by tick; every ask is recorded (op, host time, args).
class Bench:
	var kind := Kind.new()
	var plan: Floor.FloorPlan
	var rec: Dictionary
	var tuning: Settings.Values
	var t := 0.0
	var asks: Array = []
	## id -> {body, gait, up, hidden}
	var who := {}
	var last := {}

	func _init(plan_: Floor.FloorPlan, rec_: Dictionary, tuning_: Settings.Values = null) -> void:
		plan = plan_
		rec = rec_.duplicate(true)
		rec["since"] = 0.0
		rec["id"] = 0
		rec["kind"] = &"waking_toys"
		tuning = tuning_

	func put(id: String, x: float, z: float, gait: StringName = &"walk", up := true, hidden := false) -> void:
		var b := Move.Body.make(x, z, int(rec["level"]), float(rec["y"]))
		who[id] = {"body": b, "gait": gait, "up": up, "hidden": hidden}

	func step() -> void:
		var k := Api.Tick.new()
		k.t = t
		k.dt = 0.05
		k.place = &"playroom"
		k.plan = plan
		k.tuning = tuning
		for id: String in who:
			var d: Dictionary = who[id]
			var w := Api.Who.new()
			w.id = id
			w.body = d["body"]
			w.cell = Move.cell_of(plan, w.body)
			var before: Move.Body = last.get(id)
			var moved := before != null and (absf(before.x - w.body.x) > 1e-6 or absf(before.z - w.body.z) > 1e-6)
			w.speed = StringName(d["gait"]) if moved else &"still"
			w.up = bool(d["up"])
			w.hidden = bool(d["hidden"])
			w.down = not w.up
			k.players.append(w)
		var a := Api.Asks.new()
		a.t = t
		var log := asks
		var now := t
		a._do = func(op: StringName, _r: Dictionary, args: Array) -> bool:
			log.append([op, now, args])
			return true
		kind.step(rec, k, a)
		for id: String in who:
			last[id] = who[id]["body"]
		t = snappedf(t + 0.05, 0.0001)

	func state() -> StringName:
		return StringName(rec["state"])

	func ops(op: StringName) -> Array:
		var out: Array = []
		for c: Array in asks:
			if c[0] == op:
				out.append(c)
		return out

## The first toy of a floor, with its plan.
static func first_toy(seed: String) -> Array:
	var s := floor_state(seed, 4)
	var recs := Kind.new().place(place_on(s))
	return [s.plan, recs[0] if not recs.is_empty() else {}]

## A point `d` metres from the toy, along the direction the toy faces (into the room; it sits against a wall).
static func out_front(rec: Dictionary, d: float) -> Vector2:
	var yaw := float(rec["yaw"])
	return Vector2(float(rec["x"]) - sin(yaw) * d, float(rec["z"]) - cos(yaw) * d)

## Walks a player from `d0` to `d1` metres in front of the toy at `speed` with `gait`, stepping the bench each tick.
static func walk_in(b: Bench, id: String, d0: float, d1: float, speed: float, gait: StringName) -> void:
	var d := d0
	while d > d1:
		var p := out_front(b.rec, d)
		b.put(id, p.x, p.y, gait)
		b.step()
		d -= speed * DT

# --- 1. off changes nothing ---------------------------------------------------------------------------------------------

class Rig:
	var st: Run.RunState
	var bodies := {}
	var gait := {}
	var events: Array[Dictionary] = []
	var blocks: Array[String] = []

	var rules: HostRules

	func _init(seed: String, kinds: Variant, tuned := true) -> void:
		# The tuned Playroom (its anger bar), floor 4 of the full deck; the dangers asked for by name.
		rules = HostRules.new(true, 4, Places.FULL, false, false, false, false, false, false, false, false, false, tuned)
		if kinds != null:
			rules.dangers = Dangers.resolve(kinds)
		st = rules.prepare(Run.create_run(seed, IDS, Places.FULL))
		for p in st.players:
			bodies[p.id] = p.body
			gait[p.id] = &"creep"

	func inputs() -> Array[Run.PlayerInput]:
		var out: Array[Run.PlayerInput] = []
		for id in IDS:
			var inp := Run.PlayerInput.make(id, bodies[id], 1.65, 0.0, 0.0, 90.0, 70.0)
			inp.gait = gait[id]
			out.append(inp)
		return out

	func step() -> Array[Dictionary]:
		var inp := inputs()
		var r := rules.step(st, inp, DT)
		st = r.state
		var evs: Array[Dictionary] = r.events
		events.append_array(evs)
		blocks.append(JSON.stringify(Dangers.block(st)))
		return evs

	func toys() -> Array:
		if st.dangers == null:
			return []
		var out: Array = []
		for r: Dictionary in st.dangers.records:
			if StringName(r["kind"]) == &"waking_toys":
				out.append(r)
		return out

## The parts of a run state that the dangers may never touch while no toy sings: the Minder, the players, the phase.
static func run_digest(st: Run.RunState) -> String:
	var parts: Array[String] = [str(st.t), String(st.phase)]
	for p in st.players:
		parts.append("%s %s %.4f %.4f %d" % [p.id, p.status, p.body.x, p.body.z, p.body.level])
	if st.seek != null:
		var m: Variant = st.seek.minder
		parts.append("%.4f %.4f %s %.4f" % [m.body.x, m.body.z, m.mode, st.seek.anger])
	return "|".join(parts)

## A creeping route for p0 from the landing past the floor's nearest `n` toys (to 0.9 m in front of each, well inside
## where it snores, never walking): [level, x, z, jump] points, the same for every rig of the seed. A jump point is
## reached in one tick (still a creep to the rules, which read the gait), so the run reaches the toys quickly.
static func route(seed: String, n: int) -> Array:
	var r := Rig.new(seed, [KIND])
	r.step()
	var plan := r.st.plan
	var pts: Array = []
	var here := plan.landing
	var toys := r.toys()
	for i in mini(n, toys.size()):
		# The nearest toy not yet passed, by the walk.
		var dist := Floor.distances_from(plan, here)
		var best := 0
		for j in toys.size():
			var cj := Floor.Pos.make(int(toys[j]["level"]), int(toys[j]["k"]["cx"]), int(toys[j]["k"]["cy"]))
			var cb := Floor.Pos.make(int(toys[best]["level"]), int(toys[best]["k"]["cx"]), int(toys[best]["k"]["cy"]))
			if dist[Floor.pos_index(plan, cj)] >= 0 and (dist[Floor.pos_index(plan, cb)] < 0 or dist[Floor.pos_index(plan, cj)] < dist[Floor.pos_index(plan, cb)]):
				best = j
		var toy: Dictionary = toys[best]
		toys.remove_at(best)
		var f := out_front(toy, 0.9)
		var goal := Floor.Pos.make(int(toy["level"]), int(floor(f.x / plan.cell_size)), int(floor(f.y / plan.cell_size)))
		# Most of the way in one step (the rules read only the gait, a creep), the last few cells crept.
		var path := Floor.find_path(plan, here, goal)
		for ci in path.size():
			var c := path[ci]
			if ci >= path.size() - 4 or ci == 0:
				pts.append([c.level, (c.x + 0.5) * plan.cell_size, (c.y + 0.5) * plan.cell_size, ci == 0 or ci == path.size() - 4])
		pts.append([goal.level, f.x, f.y])
		here = goal
	return pts

## Creeps p0 along `pts` for `secs` with the other two still; returns each tick's run digest.
static func _creep_run(r: Rig, secs: float, pts: Array) -> Array[String]:
	var out: Array[String] = []
	var plan := r.st.plan
	var i := 0
	var at := Vector2(r.bodies["p0"].x, r.bodies["p0"].z)
	for _k in roundi(secs / DT):
		if i < pts.size():
			var pt: Array = pts[i]
			var goal := Vector2(float(pt[1]), float(pt[2]))
			var to := goal - at
			if to.length() < CREEP * DT or (pt.size() > 3 and bool(pt[3])):
				i += 1
				at = goal
			else:
				at += to.normalized() * CREEP * DT
			var lv := int(pt[0])
			r.bodies["p0"] = Move.Body.make(at.x, at.y, lv, Move.feet_height(plan, lv, at.x, at.y))
		r.step()
		out.append(run_digest(r.st))
	return out

## Whether any toy of the run was ever aware (the snapshots' blocks say so).
static func _ever_aware(r: Rig) -> bool:
	for b in r.blocks:
		if b.contains("\"aware\""):
			return true
	return false

func test_off_changes_nothing(t: T) -> void:
	if _child():
		return
	var secs := 60.0 if t.quick else 150.0
	var pts := route("dg3-off", 2 if t.quick else 4)
	var off := Rig.new("dg3-off", null)
	var other := Rig.new("dg3-off", [&"test_tile"])
	var on := Rig.new("dg3-off", [KIND])
	t.check(off.st.plan.place == &"playroom", "the rig is on the Playroom (got %s)" % off.st.plan.place)
	var a := _creep_run(off, secs, pts)
	var b := _creep_run(other, secs, pts)
	var c := _creep_run(on, secs, pts)
	t.check(_ever_aware(on), "the creeping player passed close enough for a toy to snore (the check is not empty)")
	t.eq(off.st.dangers, null, "with the switch off the run has no dangers")
	var first_b := -1
	var first_c := -1
	for i in a.size():
		if first_b < 0 and a[i] != b[i]:
			first_b = i
		if first_c < 0 and a[i] != c[i]:
			first_c = i
	t.eq(first_b, -1, "on with only another kind (test_tile, not on this floor), every tick's run state equals off")
	t.eq(first_c, -1, "on with the toys and a crew that only creeps, every tick's run state equals off")
	var blank := true
	for s in off.blocks:
		blank = blank and s == "null"
	t.check(blank, "off: no dangers block in any snapshot")
	t.check(not on.toys().is_empty(), "on: the floor has toys (got %d)" % on.toys().size())
	var woke := false
	for r: Dictionary in on.toys():
		woke = woke or StringName(r["state"]) in [Kind.WAKING, Kind.SINGING, Kind.SPENT]
	t.check(not woke, "creeping the whole way woke no toy")

# --- 2. same seed, same toys --------------------------------------------------------------------------------------------

func test_same_seed_same_toys(t: T) -> void:
	var seeds: Array[String] = []
	var env := OS.get_environment(CHILD_ENV)
	if env != "":
		for s in env.split(","):
			print("DG3 %s %s" % [s, digest(toys(s, 4))])
		return
	for i in (3 if t.quick else 12):
		seeds.append("dg3-same-%d" % i)
	var mine := {}
	for s in seeds:
		mine[s] = digest(toys(s, 4))
		t.eq(digest(toys(s, 4)), mine[s], "%s: placed twice here, the same toys" % s)
	t.check(mine[seeds[0]] != mine[seeds[1]], "two seeds, two different sets of toys")
	OS.set_environment(CHILD_ENV, ",".join(seeds))
	var args: Array[String] = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/run_tests.gd", "--", "--quick", "test_danger_waking_toys"]
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	OS.set_environment(CHILD_ENV, "")
	if not t.check(code == 0, "a fresh process placed the toys (exit %d)" % code):
		return
	var lines := {}
	for chunk: String in out:
		for l: String in chunk.split("\n"):
			if l.begins_with("DG3 "):
				var w := l.strip_edges().split(" ")
				lines[w[1]] = w[2]
	for s in seeds:
		t.eq(lines.get(s, "missing"), mine[s], "%s: a fresh process places the same toys" % s)

# --- 3. the sound first -------------------------------------------------------------------------------------------------

func test_sound_first(t: T) -> void:
	if _child():
		return
	var floors := 3 if t.quick else 12
	var tried := 0
	var worst := INF
	for f in floors:
		var s := floor_state("dg3-first-%d" % f, 4)
		var recs := Kind.new().place(place_on(s))
		for rec in recs:
			for gait: StringName in [&"walk", &"sprint"]:
				var speed := SPRINT if gait == &"sprint" else WALK
				# Straight in from 9 m, then about beside it until it sings; the snore is the state leaving asleep.
				var b2 := Bench.new(s.plan, rec)
				var d := 9.0
				var t_aware := INF
				var t_noise := INF
				while d > 0.3 or b2.t < 12.0:
					var p2 := out_front(b2.rec, maxf(d, 0.3 + 0.2 * float(int(b2.t * 20.0) % 2)))
					b2.put("p0", p2.x, p2.y, gait)
					b2.step()
					if t_aware == INF and b2.state() != Kind.ASLEEP:
						t_aware = b2.t
					if not b2.ops(&"noise").is_empty():
						t_noise = float(b2.ops(&"noise")[0][1])
						break
					d -= speed * DT
					if b2.t > 20.0:
						break
				tried += 1
				if t.check(t_noise < INF, "%s toy %s: walking at a %s, it sang" % [s.plan.seed, str(rec["n"]), gait]):
					worst = minf(worst, t_noise - t_aware)
					t.check(t_noise - t_aware >= 1.0, "%s: the snore %.2f s before the song's noise (want 1 s or more)" % [s.plan.seed, t_noise - t_aware])
	t.check(tried > 0, "toys to try")
	t.check(Kind.wake_time(Settings.make({&"danger.waking_toys.wake": 0.5})) >= 1.0, "the yawn is never shorter than a second, whatever the host sets")
	t.note("%d approaches; the shortest warning %.2f s" % [tried, worst])

# --- 4. careful players pass --------------------------------------------------------------------------------------------

func test_careful_never_wakes(t: T) -> void:
	if _child():
		return
	var floors := 2 if t.quick else 6
	var n := 0
	for f in floors:
		var s := floor_state("dg3-careful-%d" % f, 4)
		for rec in Kind.new().place(place_on(s)):
			# Creeping round it at 0.5 m for 60 s (where a body can be; through the wall behind it counts too).
			var b := Bench.new(s.plan, rec)
			for i in roundi((20.0 if t.quick else 60.0) / DT):
				var a := float(i) * CREEP * DT / 0.5
				b.put("p0", float(rec["x"]) + cos(a) * 0.5, float(rec["z"]) + sin(a) * 0.5, &"creep")
				b.step()
			t.check(b.state() != Kind.WAKING and b.ops(&"noise").is_empty(), "%s: creeping round a toy at 0.5 m never wakes it (state %s)" % [s.plan.seed, b.state()])
			# Standing beside it, then walking right past it: it wakes (the check above is not empty).
			var c := Bench.new(s.plan, rec)
			var p := out_front(rec, 0.6)
			for _k in 40:
				c.put("p0", p.x, p.y, &"walk")
				c.step()
			t.check(c.state() == Kind.AWARE, "%s: standing beside it only makes it aware (state %s)" % [s.plan.seed, c.state()])
			walk_in(c, "p0", 4.0, 0.2, WALK, &"walk")
			t.check(c.state() == Kind.WAKING, "%s: walking up to it wakes it (state %s)" % [s.plan.seed, c.state()])
			# A player in a hide, or down, never counts.
			var h := Bench.new(s.plan, rec)
			for i in 40:
				var q := out_front(rec, 1.0 - 0.02 * float(i))
				h.put("p1", q.x, q.y, &"walk", true, true)
				h.put("p2", q.x + 0.1, q.y, &"walk", false)
				h.step()
			t.eq(h.state(), Kind.ASLEEP, "%s: a hidden player and a downed one, walking right by it, never wake or stir it" % s.plan.seed)
			n += 1
	t.check(n > 0, "toys to try")
	t.note("%d toys" % n)

## The placement rules and the quiet way on many floors, recomputed here without the kind's own helpers.
func test_quiet_way(t: T) -> void:
	if _child():
		return
	var floors := 40 if t.quick else 800
	var total := 0
	var empty := 0
	var walkway := 0
	var bad := 0
	for f in floors:
		var depth := 1 + f % 4
		var s := floor_state("dg3-way-%d" % f, depth)
		var p := place_on(s)
		var recs := Kind.new().place(p)
		total += recs.size()
		if recs.is_empty():
			empty += 1
		var why := _check_floor(s, p, recs)
		if why != "":
			bad += 1
			if bad <= 8:
				t.check(false, "%s depth %d: %s" % [s.plan.seed, depth, why])
		for r in recs:
			if Floor.room_id_at(s.plan, int(r["level"]), int(r["k"]["cx"]), int(r["k"]["cy"])) < 0:
				walkway += 1
	t.eq(bad, 0, "floors breaking a placement rule")
	t.check(float(total) / float(floors) >= 4.0, "at least four toys a floor on average (got %.1f)" % (float(total) / float(floors)))
	# Walkway toys are allowed only where the quiet walkway keeps a loop without their segment, and the squeakers
	# have usually taken every such segment already: so they are rare (often none). Counted, not required.
	t.note("%d floors, %d toys (%d on walkways), %d floors without one" % [floors, total, walkway, empty])

static func _check_floor(s: Run.RunState, p: Api.Place, recs: Array[Dictionary]) -> String:
	var plan := s.plan
	var w := plan.width
	var nc := w * plan.height
	var far := 0
	for d in p.lift_steps:
		far = maxi(far, d)
	var squeak := {}
	for k in Playroom.squeakers(plan, plan.seed):
		squeak[k] = true
	var lay := Playroom.layout_of(plan)
	var junction := {}
	for level in 2:
		for j in lay.lat.n + 1:
			for i in lay.lat.n + 1:
				junction[level * nc + (lay.lat.y0 + Playroom.PITCH * j) * w + lay.lat.x0 + Playroom.PITCH * i] = true
	var stairs := {}
	for st in plan.stairs:
		for c in Floor.stair_cells(st):
			stairs[Floor.pos_index(plan, c)] = true
		stairs[Floor.pos_index(plan, Floor.stair_bottom(st))] = true
		var top := Floor.stair_top(st)
		for i in 3:
			stairs[nc + (top.y + Floor.dir_dy(st.dir) * i) * w + top.x + Floor.dir_dx(st.dir) * i] = true
	var doors := {}
	for d in plan.doors:
		doors[d.level * nc + d.ay * w + d.ax] = true
		doors[d.level * nc + d.by * w + d.bx] = true
	var loud := {}
	var signs := 0
	var in_rooms := 0
	for r in recs:
		signs += int((r["n"] as Array)[2])
		if Floor.room_id_at(plan, int(r["level"]), int(r["k"]["cx"]), int(r["k"]["cy"])) >= 0:
			in_rooms += 1
		elif int((r["n"] as Array)[2]) == 1:
			return "the printed note behind a walkway toy"
	if signs != (1 if in_rooms > 0 else 0):
		return "%d printed notes on a floor with %d room toys (want one)" % [signs, in_rooms]
	if recs.size() > Kind.COUNT:
		return "%d toys, more than %d" % [recs.size(), Kind.COUNT]
	for i in recs.size():
		var r := recs[i]
		var level := int(r["level"])
		var x := float(r["x"])
		var z := float(r["z"])
		var cell := Move.cell_of(plan, Move.Body.make(x, z, level, 0.0))
		var idx := Floor.pos_index(plan, cell)
		var rid := Floor.room_id_at(plan, level, cell.x, cell.y)
		if not Floor.is_walkable(plan, level, cell.x, cell.y):
			return "a toy on a cell nobody stands on"
		if rid >= 0 and not (plan.rooms[rid].kind in [&"toddler", &"den", &"deck", &"nook", &"cloak"]):
			return "a toy in a %s room" % plan.rooms[rid].kind
		if float(p.lift_steps[idx]) < 0.3 * float(far) or (rid < 0 and p.lift_steps[idx] * 2 < far):
			return "a toy %d steps from the landing (farthest %d)" % [p.lift_steps[idx], far]
		if not p.clear(level, x, z, Kind.CLEAR_R):
			return "a toy on a keep-clear disc"
		for h in Playroom.hides(plan, plan.seed):
			for spot: Vector2i in [h.inside, h.front]:
				if h.level == level and Vector2(spot.x / 100.0 - x, spot.y / 100.0 - z).length() < Kind.TRIGGER:
					return "a trigger circle over a hide's spot"
		for st in Playroom.seats(plan):
			if st.level == level and Vector2(st.at.x / 100.0 - x, st.at.y / 100.0 - z).length() < Kind.TRIGGER:
				return "a trigger circle over a party-table seat"
		for j in recs.size():
			if j != i and int(recs[j]["level"]) == level and Vector2(x - float(recs[j]["x"]), z - float(recs[j]["z"])).length() < Kind.APART:
				return "two toys %.2f m apart" % Vector2(x - float(recs[j]["x"]), z - float(recs[j]["z"])).length()
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if squeak.has(idx + dy * w + dx):
					return "a toy on or beside a squeaker"
		# The cells the trigger circle touches.
		var cs := float(plan.cell_size)
		for cy in range(cell.y - 2, cell.y + 3):
			for cx in range(cell.x - 2, cell.x + 3):
				if not Floor.in_bounds(plan, cx, cy):
					continue
				var nx := clampf(x, cx * cs, (cx + 1) * cs)
				var nz := clampf(z, cy * cs, (cy + 1) * cs)
				if Vector2(nx - x, nz - z).length() >= Kind.TRIGGER:
					continue
				var k := level * nc + cy * w + cx
				# Through a wall a toy hears nobody (it counts only players on its side).
				if not _same_side(plan, level, cell.x, cell.y, cx, cy):
					continue
				if doors.has(k):
					return "a trigger circle on a door's cell"
				if stairs.has(k):
					return "a trigger circle on a stair, its foot or its head"
				if junction.has(k):
					return "a trigger circle on a junction"
				loud[k] = true
	# The quiet walkway: walkway cells (on a present segment, or a junction) outside squeakers and trigger circles are
	# one piece on each level, and the toys add no bridge to it.
	for level in 2:
		var cells := {}
		for sgi in lay.lat.count:
			if lay.present[level][sgi] == 0:
				continue
			for c in lay.lat.cells(sgi):
				cells[level * nc + c.y * w + c.x] = true
		for k: int in junction:
			if k / nc == level and Floor.is_walkable(plan, level, k % w, (k % nc) / w):
				cells[k] = true
		var before := {}
		var after := {}
		for k: int in cells:
			if not squeak.has(k):
				before[k] = true
				if not loud.has(k):
					after[k] = true
		var a := _graph(plan, before)
		var b := _graph(plan, after)
		if b[0] > 1:
			return "level %d: the quiet walkway is in %d pieces" % [level, b[0]]
		if b[1] > a[1]:
			return "level %d: the toys add %d bridges to the quiet walkway" % [level, b[1] - a[1]]
	# Inside every room with a toy, its doors are joined by cells outside squeakers and trigger circles.
	for r in recs:
		var rid := Floor.room_id_at(plan, int(r["level"]), int(r["k"]["cx"]), int(r["k"]["cy"]))
		if rid < 0:
			continue
		var room := plan.rooms[rid]
		var base := room.level * nc
		var dcells: Array[int] = []
		for d in plan.doors:
			if d.level != room.level:
				continue
			for c: Vector2i in [Vector2i(d.ax, d.ay), Vector2i(d.bx, d.by)]:
				if c.x >= room.x and c.y >= room.y and c.x < room.x + room.w and c.y < room.y + room.h:
					dcells.append(base + c.y * w + c.x)
		if dcells.is_empty():
			continue
		var seen := {dcells[0]: true}
		var stack: Array[int] = [dcells[0]]
		while not stack.is_empty():
			var i: int = stack.pop_back()
			var cx := (i - base) % w
			var cy := (i - base) / w
			for st: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx := cx + st.x
				var ny := cy + st.y
				if nx < room.x or ny < room.y or nx >= room.x + room.w or ny >= room.y + room.h:
					continue
				var ni := base + ny * w + nx
				if seen.has(ni) or loud.has(ni) or squeak.has(ni) or not Floor.can_step_xy(plan, room.level, cx, cy, room.level, nx, ny):
					continue
				seen[ni] = true
				stack.append(ni)
		for d in dcells:
			if not seen.has(d):
				return "room %d (%s): a toy cuts a door off from the others" % [rid, room.kind]
	return ""

## The toy's own cell, a cell a walker steps to from it, or a diagonal cell reached by two such steps.
static func _same_side(plan: Floor.FloorPlan, level: int, cx: int, cy: int, px: int, py: int) -> bool:
	var dx := px - cx
	var dy := py - cy
	if absi(dx) > 1 or absi(dy) > 1:
		return false
	if dx == 0 and dy == 0:
		return true
	if absi(dx) + absi(dy) == 1:
		return Floor.can_step_xy(plan, level, cx, cy, level, px, py)
	return (Floor.can_step_xy(plan, level, cx, cy, level, px, cy) and Floor.can_step_xy(plan, level, px, cy, level, px, py)) 		or (Floor.can_step_xy(plan, level, cx, cy, level, cx, py) and Floor.can_step_xy(plan, level, cx, py, level, px, py))

## [pieces, bridges] of the walking graph on the given cells (one level).
static func _graph(plan: Floor.FloorPlan, cells: Dictionary) -> Array:
	var w := plan.width
	var nc := w * plan.height
	var disc := {}
	var low := {}
	var timer := 0
	var pieces := 0
	var bridges := 0
	for start: int in cells:
		if disc.has(start):
			continue
		pieces += 1
		# Iterative Tarjan: [cell, parent, next neighbour to try].
		var stack: Array = [[start, -1, 0]]
		disc[start] = timer
		low[start] = timer
		timer += 1
		while not stack.is_empty():
			var top: Array = stack.back()
			var v: int = top[0]
			var lv := v / nc
			var vx := (v % nc) % w
			var vy := (v % nc) / w
			var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			if int(top[2]) < 4:
				var d: Vector2i = dirs[int(top[2])]
				top[2] = int(top[2]) + 1
				var u := lv * nc + (vy + d.y) * w + vx + d.x
				if not cells.has(u) or not Floor.can_step_xy(plan, lv, vx, vy, lv, vx + d.x, vy + d.y):
					continue
				if u == int(top[1]):
					continue
				if disc.has(u):
					low[v] = mini(low[v], disc[u])
				else:
					disc[u] = timer
					low[u] = timer
					timer += 1
					stack.append([u, v, 0])
			else:
				stack.pop_back()
				var parent: int = top[1]
				if parent >= 0:
					low[parent] = mini(low[parent], low[v])
					if low[v] > disc[parent]:
						bridges += 1
	return [pieces, bridges]

# --- 5. the freeze ------------------------------------------------------------------------------------------------------

func test_freeze(t: T) -> void:
	if _child():
		return
	var ft := first_toy("dg3-freeze")
	var plan: Floor.FloorPlan = ft[0]
	var rec: Dictionary = ft[1]
	if not t.check(not rec.is_empty(), "a toy to try"):
		return
	# Walks in and stops just in time: still for the last 0.7 s of the yawn.
	var a := Bench.new(plan, rec)
	walk_in(a, "p0", 4.0, 1.0, WALK, &"walk")
	t.eq(a.state(), Kind.WAKING, "walked within reach: it yawns")
	var woke := float(a.rec["since"])
	while a.t < woke + Kind.WAKE + 0.5:
		a.step()
	t.eq(a.ops(&"noise").size(), 0, "froze through the yawn's end: no song, no noise")
	t.eq(a.ops(&"cue").size(), 1, "it mumbles once")
	t.eq(a.state(), Kind.AWARE, "and is back asleep (aware: the player still stands near)")
	# Freezes too late: still only for the last 0.5 s.
	var b := Bench.new(plan, rec)
	walk_in(b, "p0", 4.0, 1.2, WALK, &"walk")
	var w2 := float(b.rec["since"])
	var d := 1.2
	while b.t < w2 + Kind.WAKE - 0.5:
		d = 1.2 + 0.4 * sin(b.t * 3.0)
		var p := out_front(rec, d)
		b.put("p0", p.x, p.y, &"walk")
		b.step()
	while b.t < w2 + Kind.WAKE + 0.2:
		b.step()
	t.eq(b.ops(&"noise").size(), 1, "kept walking until 0.5 s before the end: it sings")
	t.eq(b.state(), Kind.SINGING, "singing")
	# Two wakers: the first freezes, the second keeps walking (out of reach, still a waker): it sings, blamed on the first.
	var c := Bench.new(plan, rec)
	var p0 := out_front(rec, 1.0)
	var p1 := out_front(rec, 1.3)
	c.put("p0", p0.x, p0.y, &"walk")
	c.put("p1", p1.x, p1.y, &"walk")
	c.step()
	var q0 := out_front(rec, 0.9)
	var q1 := out_front(rec, 1.2)
	c.put("p0", q0.x, q0.y, &"walk")
	c.put("p1", q1.x, q1.y, &"walk")
	c.step()
	t.eq(c.state(), Kind.WAKING, "both walked in: it yawns")
	var w3 := float(c.rec["since"])
	var k := 0
	while c.t < w3 + Kind.WAKE + 0.2:
		var r := out_front(rec, 3.0 + 0.5 * sin(float(k) * 0.3))
		c.put("p1", r.x, r.y, &"walk")
		c.step()
		k += 1
	t.eq(c.ops(&"noise").size(), 1, "the second waker kept walking: it sings though the first froze")
	if not c.ops(&"noise").is_empty():
		t.eq(String(c.ops(&"noise")[0][2][2]), "p1", "the song is blamed on the one who kept walking, never on the one who froze")
	# Both keep walking: the first waker is blamed.
	var e := Bench.new(plan, rec)
	e.put("p0", p0.x, p0.y, &"walk")
	e.put("p1", p1.x, p1.y, &"walk")
	e.step()
	e.put("p0", q0.x, q0.y, &"walk")
	e.put("p1", q1.x, q1.y, &"walk")
	e.step()
	var w4 := float(e.rec["since"])
	k = 0
	while e.t < w4 + Kind.WAKE + 0.2:
		var r0 := out_front(rec, 1.0 + 0.2 * float(k % 2))
		var r1 := out_front(rec, 3.0 + 0.5 * sin(float(k) * 0.3))
		e.put("p0", r0.x, r0.y, &"walk")
		e.put("p1", r1.x, r1.y, &"walk")
		e.step()
		k += 1
	if t.check(e.ops(&"noise").size() == 1, "both kept walking: it sings"):
		t.eq(String(e.ops(&"noise")[0][2][2]), "p0", "both kept walking: blamed on the first waker")
	# The blame rule itself: the first waker moving after the window's start; a forced song with nobody moving falls
	# back to the first waker, and with no waker to nobody.
	t.eq(Kind.blame({"wakers": ["a", "b", "c"], "moved": {"a": 1.0, "b": 2.0, "c": 3.0}}, 1.5), "b", "the first waker moving inside the window")
	t.eq(Kind.blame({"wakers": ["a", "b"], "moved": {"a": 1.0, "b": 1.2}}, 1.5), "a", "nobody moving in the window (a forced song): the first waker")
	t.eq(Kind.blame({"wakers": [], "moved": {}}, 1.5), "", "no waker: nobody (the base names the nearest)")

# --- 6. the cost --------------------------------------------------------------------------------------------------------

func test_cost_one_noise(t: T) -> void:
	if _child():
		return
	var ft := first_toy("dg3-cost")
	var plan: Floor.FloorPlan = ft[0]
	var rec: Dictionary = ft[1]
	var b := Bench.new(plan, rec)
	walk_in(b, "p0", 5.0, 0.4, WALK, &"walk")
	for i in roundi(40.0 / DT):
		var p := out_front(rec, 0.4 + 0.3 * float(i % 2))
		b.put("p0", p.x, p.y, &"walk")
		b.step()
	var noises := b.ops(&"noise")
	# 40 s of walking beside it: yawn 1.5 + song 4 + rest 20, then again: two songs.
	t.eq(noises.size(), 2, "40 s of walking right beside it: two songs, each one noise")
	if not noises.is_empty():
		var args: Array = noises[0][2]
		t.eq(float(args[1]), Kind.LOUD, "the noise reaches `loud`")
		t.eq(String(args[2]), "p0", "blamed on the waker")
		var at: Move.Body = args[0]
		t.check(absf(at.x - float(rec["x"])) < 1e-6 and absf(at.z - float(rec["z"])) < 1e-6, "made where the toy sits")
	var other := false
	for c: Array in b.asks:
		if not (c[0] in [&"noise", &"cue", &"lure"]):
			other = true
	t.check(not other, "nothing but a noise, a cue and a lure is ever asked: never down, held, moved, blinded or pinned")
	# The gift: with each song's noise, one lure at the toy of the song's reach for `lure` seconds (the base hears it
	# only in a count's search). A base without the lure gets none, and the toy sings the same.
	if Api.Asks.new().has_method(&"lure"):
		var lures := b.ops(&"lure")
		t.eq(lures.size(), noises.size(), "one lure with each song")
		if not lures.is_empty():
			var la: Array = lures[0][2]
			t.check(float(lures[0][1]) == float(noises[0][1]) and (la[0] as Move.Body).x == float(rec["x"]) and float(la[1]) == Kind.LOUD and float(la[2]) == Kind.LURE,
				"at the song's first tick, at the toy, reach %.0f m, for %.0f s (%s)" % [Kind.LOUD, Kind.LURE, str(la.slice(1))])
	else:
		t.note("this base has no ask.lure: the toy only makes its noise")
	# On the Playroom run: the song raises the Minder's anger by exactly one noise lump.
	var r := Rig.new("dg3-cost-run", [KIND])
	# The song carries the whole floor here, so the Minder (wherever it wanders) is in reach.
	r.st = Run.with_tuning(r.st, {&"danger.waking_toys.loud": 500.0})
	# Until the doors open on the floor (no anger in the car), then a few seconds more.
	var opened := -1
	for k in roundi(60.0 / DT):
		for e in r.step():
			if e["type"] == "doorsOpened" and opened < 0:
				opened = k
		if opened >= 0 and k > opened + 60:
			break
	t.check(opened >= 0, "the doors opened on the Playroom")
	var tys := r.toys()
	if not t.check(not tys.is_empty(), "the run's floor has toys"):
		return
	# A toy on the Minder's storey; the crew steps out of the car beside it (creeping, so it only snores) and the car
	# leaves (no anger while it stands open).
	var toy: Dictionary = tys[0]
	for ty: Dictionary in tys:
		if int(ty["level"]) == r.st.seek.minder.body.level:
			toy = ty
			break
	var id := int(toy["id"])
	for p in r.st.players:
		r.bodies[p.id] = Move.Body.make(float(toy["x"]) - 0.6, float(toy["z"]), int(toy["level"]), float(toy["y"]))
	for _k in roundi(30.0 / DT):
		r.step()
		if r.st.phase == &"away":
			break
	t.eq(r.st.phase, &"away", "the car left the crew on the floor")
	Dangers.force_state(r.st, id, &"singing")
	var before := -1.0
	var after := -1.0
	for _k in roundi(3.0 / DT):
		var a0: float = r.st.seek.anger
		var evs := r.step()
		for e in evs:
			if e["type"] == "dangerNoise" and before < 0.0:
				before = a0
		if before >= 0.0 and after < 0.0:
			# Heard at the next run tick.
			r.step()
			after = r.st.seek.anger
			break
	# One noise lump, as the floor's other one-off noises (a dropped tape, the shop's toy).
	var lump := Seek.anger_gain(&"toy", DT, r.st.tuning, false)
	t.check(before >= 0.0, "the song made a noise on the run")
	t.check(absf((after - before) - minf(lump, 1.0 - before)) < 0.02, "the Minder's anger rose by one noise lump (%.3f to %.3f; lump %.3f)" % [before, after, lump])

# --- 7. only players; the Minder's rule -------------------------------------------------------------------------------

func test_only_players_wake_toys(t: T) -> void:
	if _child():
		return
	# The kind reads nothing of the resident (it is not a resident reader) and counts only players: a run where the
	# Minder wanders the floor for a while with the crew creeping never wakes a toy, and its own state equals off.
	t.check(not Dangers.RESIDENT_READERS.has(KIND), "the toys never read the resident")
	var secs := 60.0 if t.quick else 150.0
	var off := Rig.new("dg3-minder", null)
	var on := Rig.new("dg3-minder", [KIND])
	var pts := route("dg3-minder", 2 if t.quick else 4)
	var a := _creep_run(off, secs, pts)
	var b := _creep_run(on, secs, pts)
	t.check(_ever_aware(on), "the creeping player passed close enough for a toy to snore")
	t.eq(a, b, "the Minder's own steps, the players and the phase, tick for tick, with the toys on and nobody walking")
	var sang := false
	for e in on.events:
		sang = sang or e["type"] == "dangerNoise"
	t.check(not sang, "no toy sang in %d s of the Minder's wandering" % roundi(secs))

# --- 8. the view --------------------------------------------------------------------------------------------------------

func test_view_sounds_and_poses(t: T) -> void:
	if _child():
		return
	var KV: Script = load("res://client/dangers/kind_view.gd")
	var loud := {}
	for name: String in ["snore", "yawn", "song", "mumble", "down"]:
		var st := View.stream(name)
		var cat: StringName = View.SOUNDS[name][0]
		var m: Dictionary = KV.measure(st)
		loud[name] = float(m["loud_db"])
		t.check(KV.in_band(m, cat), "%s: in the mix's %s band %s, no clipping, peak %.1f dBFS (at most -1), loudness %.1f" % [name, cat, str(KV.BANDS[cat]), m["peak_db"], m["loud_db"]])
		t.note("%s: %.2f s, %s, peak %.1f dBFS, loudness %.1f" % [name, st.get_length(), cat, m["peak_db"], m["loud_db"]])
	t.check(float(loud["song"]) > float(loud["yawn"]) and float(loud["yawn"]) > float(loud["snore"]), "the song is the loudest, then the yawn, then the snore: %s" % str(loud))
	# The tune never opens with the count's rising call (a rising major triad from its first note).
	t.check(not (View.TUNE[1] - View.TUNE[0] == 4 and View.TUNE[2] - View.TUNE[1] == 3), "the song does not open on a rising major triad (%s)" % str(View.TUNE.slice(0, 3)))
	# Waking reads by eye with the sound low: by half the yawn the eyes are wide and it leans back.
	var wk: Dictionary = View.pose(Kind.WAKING, View.YAWN_TIME * 0.5)
	t.check(float(wk["slit"]) >= View.SLIT_WIDE - 1e-6 and (wk["rot"] as Vector3).x >= 0.25, "half way through the yawn its eyes are wide and it sits up (%s)" % str(wk))
	t.check(float((View.pose(Kind.SINGING, 0.125)["pos"] as Vector3).y) * View.SIZE >= 0.07, "singing, it hops 7 cm or more")
	# The printed note: short lines in big letters, every line on the sheet; it never names a moon.
	var font_w := 0
	for line: String in View.NOTE_LINES:
		font_w = maxi(font_w, PixelFont.width(line) * View.NOTE_SCALE)
		t.check(not line.contains("MOON"), "the note says nothing of moons: %s" % line)
	t.check(font_w <= View.NOTE_PX.x - 8 and View.NOTE_LINES.size() <= 3, "the note's %d lines fit its sheet at its size (widest %d px of %d)" % [View.NOTE_LINES.size(), font_w, View.NOTE_PX.x])
	t.check(View.stream("yawn").get_length() >= 1.0, "the yawn lasts at least a second")
	t.check(absf(View.stream("song").get_length() - Kind.SONG) < 0.05, "the song is the rules' 4 s")
	t.eq(View.sound_for(Kind.ASLEEP, 0.0), "", "asleep: silent")
	t.eq(View.sound_for(Kind.AWARE, 0.0), "snore", "aware: the snore")
	t.eq(View.sound_for(Kind.WAKING, 0.2), "yawn", "waking: the yawn")
	t.eq(View.sound_for(Kind.SINGING, 3.0), "song", "singing: the song")
	t.check(float(View.pose(Kind.ASLEEP, 0.0)["slit"]) < float(View.pose(Kind.AWARE, 0.0)["slit"]), "aware opens the eyes a crack")
	t.check(float(View.pose(Kind.SINGING, 0.1)["eye"]) > float(View.pose(Kind.AWARE, 0.1)["eye"]), "singing glows brighter than aware")
	t.check(float(View.pose(Kind.ASLEEP, 0.0)["eye"]) > 0.0, "asleep the slits keep a faint glow (seen in the dark)")
	var tris := View.body_mesh().surface_get_array_len(0) / 3
	t.check(tris < 1500, "the body is under 1,500 triangles (got %d)" % tris)

## The view built in the tree and run through every state by host time: no engine error, the eyes follow the state,
## and each state plays its own sound from the moment the host says (the same moment on every screen).
func test_view_follows_the_record(t: T) -> void:
	if _child():
		return
	var ft := first_toy("dg3-view")
	var rec: Dictionary = (ft[1] as Dictionary).duplicate(true)
	rec["id"] = 7
	rec["kind"] = &"waking_toys"
	rec["since"] = 10.0
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.position = Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))
	# A level carrying the Playroom's view (as Level does when the floor is dressed): the toy registers its plastic
	# with it and reads its count dark.
	var lvl := Node3D.new()
	var pv: Node3D = load("res://client/playroom_view.gd").new()
	lvl.set_meta(&"playroom", pv)
	v.build(rec, {"plan": ft[0], "place": &"playroom", "depth": 4, "floor_seed": "dg3-view", "level": lvl})
	var skin: ShaderMaterial = v.get("_skin")
	t.check((pv.get("_lit_mats") as Array).has(skin), "the toy's plastic is the Playroom's lit material, registered with the floor's view (it dims with the room)")
	t.eq(String(skin.shader.resource_path), "res://client/playroom_shade.gdshader", "the plastic is drawn in the floor's own shader")
	var glow := {}
	var heard := {}
	for st: StringName in [Kind.ASLEEP, Kind.AWARE, Kind.WAKING, Kind.SINGING, Kind.SPENT]:
		var before := rec.duplicate(true)
		rec["state"] = st
		rec["since"] = 10.0
		v.changed(rec, before, 10.3)
		v.frame(rec, 10.3, 0.016)
		glow[st] = v.get("_eye_mat").emission_energy_multiplier
		heard[st] = v.get("_playing")
	t.check(float(glow[Kind.ASLEEP]) < float(glow[Kind.AWARE]) and float(glow[Kind.AWARE]) < float(glow[Kind.SINGING]), "the eyes glow more as it wakes: %s" % str(glow))
	t.eq(heard, {Kind.ASLEEP: "", Kind.AWARE: "snore", Kind.WAKING: "yawn", Kind.SINGING: "song", Kind.SPENT: "down"}, "each state's sound")
	# A screen that sees the song 2.5 s late starts it 2.5 s in.
	rec["state"] = Kind.ASLEEP
	v.changed(rec, rec, 20.0)
	rec["state"] = Kind.SINGING
	rec["since"] = 20.0
	v.changed(rec, rec, 22.5)
	var pl: AudioStreamPlayer3D = v.get("_player")
	t.check(pl != null and absf(pl.get_playback_position() - 2.5) < 0.1, "joined 2.5 s into the song, it plays from 2.5 s (at %.2f)" % (pl.get_playback_position() if pl != null else -1.0))
	# The mix: never louder than its stream however close, at the voice's level, on the effects' bus.
	if pl != null:
		t.check(pl.max_db == 0.0 and pl.volume_db <= Sfx.BASE_DB + 1e-6 and pl.bus == &"Effects", "the song: max_db %.1f, volume %.1f (voice %.1f), bus %s" % [pl.max_db, pl.volume_db, Sfx.BASE_DB, pl.bus])
	# An aware toy's snore starts at its purr (so the first thing heard is a machine, not air).
	rec["state"] = Kind.AWARE
	rec["since"] = 30.0
	v.changed(rec, rec, 30.0)
	pl = v.get("_player")
	t.check(pl != null and absf(pl.get_playback_position() - View.SNORE_FROM) < 0.1, "the snore starts at its purr, %.2f s in (at %.2f)" % [View.SNORE_FROM, pl.get_playback_position() if pl != null else -1.0])
	# The count's dark: the grille off, the eyes off asleep and only a faint slit from aware on.
	pv.set("count_dark", 1.0)
	var dark := {}
	for st: StringName in [Kind.ASLEEP, Kind.AWARE, Kind.WAKING, Kind.SINGING]:
		rec["state"] = st
		rec["since"] = 40.0
		v.changed(rec, rec, 40.3)
		v.frame(rec, 40.3, 0.016)
		dark[st] = [v.get("_eye_mat").emission_energy_multiplier, v.get("_grille_mat").emission_energy_multiplier]
	t.eq(float(dark[Kind.ASLEEP][0]), 0.0, "count dark, asleep: the eyes are off")
	for st: StringName in [Kind.AWARE, Kind.WAKING, Kind.SINGING]:
		t.check(float(dark[st][0]) > 0.0 and float(dark[st][0]) <= View.EYE_DARK + 1e-6 and float(dark[st][1]) == 0.0, "count dark, %s: a faint slit at most %.1f, no grille (%s)" % [st, View.EYE_DARK, str(dark[st])])
	pv.set("count_dark", 0.0)
	v.frame(rec, 40.3, 0.016)
	t.check(float(v.get("_grille_mat").emission_energy_multiplier) > 0.0, "lit again, singing, the grille glows")
	v.free()
	pv.free()
	lvl.free()

# --- 9. live settings ---------------------------------------------------------------------------------------------------

static func _tun(name: String, v: float) -> Settings.Values:
	return Settings.make({StringName("danger.waking_toys." + name): v})

## Steps until the first noise: [time of waking, time of noise] for a walker coming in from `d0` to `d1` and staying.
static func _wake_and_sing(tun: Settings.Values, d0: float, d1: float) -> Array:
	var ft := first_toy("dg3-set")
	var b := Bench.new(ft[0], ft[1], tun)
	var tw := INF
	var d := d0
	while b.t < 30.0:
		var p := out_front(b.rec, maxf(d, d1) + (0.05 if int(b.t * 20.0) % 2 == 0 else 0.0))
		b.put("p0", p.x, p.y, &"walk")
		b.step()
		d -= WALK * DT
		if tw == INF and b.state() == Kind.WAKING:
			tw = b.t
		if not b.ops(&"noise").is_empty():
			return [tw, float(b.ops(&"noise")[0][1]), b]
	return [tw, INF, b]

static func _first_state_at(tun: Settings.Values, d: float) -> StringName:
	var ft := first_toy("dg3-set")
	var b := Bench.new(ft[0], ft[1], tun)
	var p := out_front(b.rec, d)
	for _k in 4:
		b.put("p0", p.x, p.y, &"creep")
		b.step()
	return b.state()

func test_setting_waking_toys_notice(t: T) -> void:
	if _child():
		return
	t.eq(_first_state_at(null, 4.0), Kind.AWARE, "at 4 m it is aware")
	t.eq(_first_state_at(_tun("notice", 3.0), 4.0), Kind.ASLEEP, "notice 3 m: at 4 m it sleeps on")

func test_setting_waking_toys_trigger(t: T) -> void:
	if _child():
		return
	var a := _wake_and_sing(null, 4.0, 1.3)
	var b := _wake_and_sing(_tun("trigger", 1.0), 4.0, 1.3)
	t.check(a[0] < INF, "walking to 1.3 m wakes it")
	t.eq(b[0], INF, "trigger 1 m: walking to 1.3 m does not")

func test_setting_waking_toys_wake(t: T) -> void:
	if _child():
		return
	var a := _wake_and_sing(null, 4.0, 0.4)
	var b := _wake_and_sing(_tun("wake", 2.5), 4.0, 0.4)
	t.check(absf((a[1] - a[0]) - Kind.WAKE) < 0.11, "the yawn lasts 1.5 s (got %.2f)" % (a[1] - a[0]))
	t.check(absf((b[1] - b[0]) - 2.5) < 0.11, "wake 2.5 s: it lasts 2.5 s (got %.2f)" % (b[1] - b[0]))

func test_setting_waking_toys_freeze(t: T) -> void:
	if _child():
		return
	# Stops 0.5 s before the yawn ends: today (0.7 s) it sings; with freeze 0.4 s it goes back to sleep.
	var out: Array = []
	for tun: Settings.Values in [null, _tun("freeze", 0.4)]:
		var ft := first_toy("dg3-set")
		var b := Bench.new(ft[0], ft[1], tun)
		walk_in(b, "p0", 4.0, 1.2, WALK, &"walk")
		var w := float(b.rec["since"])
		var k := 0
		while b.t < w + Kind.WAKE - 0.5:
			var p := out_front(b.rec, 1.2 + 0.2 * float(k % 2))
			b.put("p0", p.x, p.y, &"walk")
			b.step()
			k += 1
		while b.t < w + Kind.WAKE + 0.2:
			b.step()
		out.append(b.ops(&"noise").size())
	t.eq(out, [1, 0], "stopping 0.5 s before the end: a song today, none with freeze 0.4 s")

func test_setting_waking_toys_song(t: T) -> void:
	if _child():
		return
	for v: float in [Kind.SONG, 7.0]:
		var r := _wake_and_sing(null if v == Kind.SONG else _tun("song", v), 4.0, 0.4)
		var b: Bench = r[2]
		var t0 := float(r[1])
		while b.state() == Kind.SINGING and b.t < 40.0:
			b.step()
		t.check(absf((b.t - 0.05) - t0 - v) < 0.11, "song %.0f s: it sings %.0f s (got %.2f)" % [v, v, b.t - 0.05 - t0])

func test_setting_waking_toys_rest(t: T) -> void:
	if _child():
		return
	for v: float in [Kind.REST, 8.0]:
		var r := _wake_and_sing(null if v == Kind.REST else _tun("rest", v), 4.0, 0.4)
		var b: Bench = r[2]
		while b.state() != Kind.SPENT and b.t < 40.0:
			b.step()
		var t0 := float(b.rec["since"])
		b.who.clear()
		while b.state() == Kind.SPENT and b.t < 60.0:
			b.step()
		t.check(absf((b.t - 0.05) - t0 - v) < 0.11, "rest %.0f s: spent for %.0f s (got %.2f)" % [v, v, b.t - 0.05 - t0])

func test_setting_waking_toys_loud(t: T) -> void:
	if _child():
		return
	var a := _wake_and_sing(null, 4.0, 0.4)
	var b := _wake_and_sing(_tun("loud", 20.0), 4.0, 0.4)
	t.eq(float((a[2] as Bench).ops(&"noise")[0][2][1]), Kind.LOUD, "the song reaches 30 m")
	var heard: float = float(View.SOUNDS["song"][2])
	t.check(Kind.LOUD <= heard + 1e-6, "the Minder is reached no farther than the song is heard (%.0f m against %.0f m)" % [Kind.LOUD, heard])
	t.eq(float((b[2] as Bench).ops(&"noise")[0][2][1]), 20.0, "loud 20: it reaches 20 m")

func test_setting_waking_toys_count(t: T) -> void:
	if _child():
		return
	var a := toys("dg3-count", 4)
	var b := toys("dg3-count", 4, _tun("count", 2.0))
	t.check(a.size() > 2, "today more than two toys (got %d)" % a.size())
	t.eq(b.size(), 2, "count 2: two toys")

func test_setting_waking_toys_apart(t: T) -> void:
	if _child():
		return
	# With room for every toy that fits (count 24), a wider spacing fits fewer.
	var many := Settings.make({&"danger.waking_toys.count": 24.0})
	var a := toys("dg3-apart", 4, many)
	var b := toys("dg3-apart", 4, Settings.make({&"danger.waking_toys.count": 24.0, &"danger.waking_toys.apart": 14.0}))
	var closest := INF
	for i in b.size():
		for j in range(i + 1, b.size()):
			if int(b[i]["level"]) == int(b[j]["level"]):
				closest = minf(closest, Vector2(float(b[i]["x"]) - float(b[j]["x"]), float(b[i]["z"]) - float(b[j]["z"])).length())
	t.check(closest >= 14.0, "apart 14 m: none closer (closest %.1f)" % closest)
	t.check(b.size() < a.size(), "and fewer fit (%d against %d)" % [b.size(), a.size()])

func test_setting_waking_toys_from(t: T) -> void:
	if _child():
		return
	var s := floor_state("dg3-from", 4)
	var steps := Floor.distances_from(s.plan, s.plan.landing)
	var far := 0
	for d in steps:
		far = maxi(far, d)
	var recs := Kind.new().place(place_on(s, _tun("from", 60.0)))
	var near := 999
	for r in recs:
		near = mini(near, steps[Floor.pos_index(s.plan, Floor.Pos.make(int(r["level"]), int(r["k"]["cx"]), int(r["k"]["cy"])))])
	t.check(not recs.is_empty(), "from 60: some toys")
	t.check(float(near) >= 0.6 * float(far), "from 60: none nearer than 60 in 100 of the farthest walk (%d of %d)" % [near, far])

func test_setting_waking_toys_lure(t: T) -> void:
	if _child():
		return
	if not Api.Asks.new().has_method(&"lure"):
		t.note("this base has no ask.lure: nothing to measure")
		t.check(Settings.WIRED_IDS.has(&"danger.waking_toys.lure"), "the row is wired")
		return
	var got := []
	for v: float in [Kind.LURE, 45.0]:
		var r: Array = _wake_and_sing(_tun("lure", v), 5.0, 0.4)
		var b: Bench = r[2]
		var lures := b.ops(&"lure")
		got.append(float(lures[0][2][2]) if not lures.is_empty() else -1.0)
	t.eq(got, [Kind.LURE, 45.0], "the lure lasts as the setting says")

# --- 10. the gift: a song in a count's search draws the Minder ------------------------------------------------------------

## A Playroom run on the floor with the car gone and the crew standing still at a toy on the other storey from the
## Minder (out of its sight): [rig, a toy on the Minder's storey] or [] if the floor has none.
## Not `real`: the song is heard wherever the Minder is on its storey (500 m), so the first toy there will do, and the
## lure is kept 60 s (the setting's top) because such a toy can be across the whole floor. `real`: the game's own
## defaults (heard within 30 m, given up after 20 s), and the toy is the nearest on its storey within that reach.
static func _lure_rig(seed: String, real := false) -> Array:
	var r := Rig.new(seed, [KIND])
	if not real:
		r.st = Run.with_tuning(r.st, {&"danger.waking_toys.loud": 500.0, &"danger.waking_toys.lure": 60.0})
	var opened := -1
	for k in roundi(60.0 / DT):
		for e in r.step():
			if e["type"] == "doorsOpened" and opened < 0:
				opened = k
		if opened >= 0 and k > opened + 20:
			break
	var ml: int = r.st.seek.minder.body.level
	var mine: Dictionary = {}
	var other: Dictionary = {}
	for ty: Dictionary in r.toys():
		if int(ty["level"]) == ml and mine.is_empty():
			mine = ty
		elif int(ty["level"]) != ml and other.is_empty():
			other = ty
	if mine.is_empty() or other.is_empty():
		return []
	for p in r.st.players:
		r.bodies[p.id] = Move.Body.make(float(other["x"]) - 0.3, float(other["z"]), int(other["level"]), float(other["y"]))
	for _k in roundi(30.0 / DT):
		r.step()
		if r.st.phase == &"away":
			break
	if real:
		var m: Variant = r.st.seek.minder
		var best := Kind.LOUD
		mine = {}
		for ty: Dictionary in r.toys():
			var d := Vector2(float(ty["x"]) - m.body.x, float(ty["z"]) - m.body.z).length()
			if int(ty["level"]) == m.body.level and d < best:
				best = d
				mine = ty
		if mine.is_empty():
			return []
	return [r, mine]

## Puts the run's Minder in a count, `into` seconds after the time to hide ended (negative: still in the time to hide).
static func _counting(r: Rig, into: float) -> void:
	var ss: Seek.SeekState = (r.st.seek as Seek.SeekState).copy()
	ss.counting = true
	ss.t0 = r.st.t - ss.hide_len - into
	ss.len = 60.0
	var st := r.st.copy()
	st.seek = ss
	r.st = st

## Forces the toy's song and steps until its noise, then `after` seconds more; returns whether it sang.
static func _sing(r: Rig, id: int, after: float) -> bool:
	Dangers.force_state(r.st, id, &"singing")
	var sang := false
	for _k in roundi(4.0 / DT):
		for e in r.step():
			sang = sang or e["type"] == "dangerNoise"
		if sang:
			break
	for _k in roundi(after / DT):
		r.step()
	return sang

func test_a_song_in_a_search_draws_the_minder(t: T) -> void:
	if _child():
		return
	if not Api.Asks.new().has_method(&"lure"):
		t.note("this base has no ask.lure (DG0R4): the gift needs it; nothing else of the toy depends on it")
		return
	var seeds: Array[String] = ["dg3-lure-a", "dg3-lure-b"]
	if not t.quick:
		seeds.append_array(["dg3-lure-c", "dg3-lure-d", "dg3-lure-e"])
	var tried := 0
	for seed in seeds:
		var got := _lure_rig(seed)
		if got.is_empty():
			continue
		tried += 1
		var r: Rig = got[0]
		var toy: Dictionary = got[1]
		var at := Vector2(float(toy["x"]), float(toy["z"]))
		# In the search: the Minder hears it, walks there at its search speed and sweeps, by its own rule.
		_counting(r, 0.5)
		t.check(_sing(r, int(toy["id"]), DT * 2.0), "%s: the toy sang" % seed)
		var ss: Seek.SeekState = r.st.seek
		t.check(ss.lure != null and Vector2(float(ss.lure[0]), float(ss.lure[1])).distance_to(at) < 0.01, "%s: the Minder took the song for a lure at the toy" % seed)
		t.check(ss.minder.goal_kind == &"spot" and ss.minder.goal_id == Seek.LURE_GOAL, "%s: it goes there (goal %s %d)" % [seed, ss.minder.goal_kind, ss.minder.goal_id])
		var start := Vector2(ss.minder.body.x, ss.minder.body.z).distance_to(at)
		var closest := start
		for _k in roundi(60.0 / DT):
			r.step()
			var m: Variant = r.st.seek.minder
			if m.body.level == int(toy["level"]):
				closest = minf(closest, Vector2(m.body.x, m.body.z).distance_to(at))
			if r.st.seek.lure == null:
				break
		t.check(closest < 2.0, "%s: it came to the toy (%.1f m -> %.2f m)" % [seed, start, closest])
		# In the time to hide: not heard (the Minder does not listen then). A fresh rig of the same seed.
		var r2: Rig = _lure_rig(seed)[0]
		_counting(r2, -3.0)
		t.check(_sing(r2, int(toy["id"]), DT * 2.0), "%s: the toy sang in the time to hide" % seed)
		t.check(r2.st.seek.lure == null, "%s: in the time to hide the song draws nothing" % seed)
	t.check(tried > 0, "some floor had a toy on each storey (%d of %d)" % [tried, seeds.size()])

# --- 11. one family with the floor, and quiet under the count -------------------------------------------------------------

## The owner's playtest (27 Nov: props that did not match their neighbours in colour or brightness): a toy is drawn
## as the floor's own plastic. Its colours are the floor's palette, toned as the floor tones its props, at the props'
## baked-in light, worn as the slides are, shaded over its shape as the tube slides; its plastic never glows; and it is
## about as bright as the floor's own coloured plastic (its mean shade).
func test_view_is_the_floors_plastic(t: T) -> void:
	if _child():
		return
	var PV: Script = load("res://client/playroom_view.gd")
	var pal: Array = PV.get_script_constant_map()["PAL"]
	var props: float = PV.get_script_constant_map()["SELF_PROPS"]
	for c: Color in View.COLOURS:
		t.check(pal.has(c), "colourway %s is one of the floor's own faded colours" % c)
	var mesh := View.body_mesh()
	var cols: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var lo := 1.0
	var hi := 0.0
	var mean := 0.0
	var glowing := 0
	for c in cols:
		lo = minf(lo, c.r)
		hi = maxf(hi, c.r)
		mean += c.r
		if c.a < 0.999:
			glowing += 1
	mean /= maxf(float(cols.size()), 1.0)
	t.eq(glowing, 0, "no vertex of the body glows")
	var cm: Dictionary = PV.get_script_constant_map()
	var shade: float = float(cm.get("SLIDE_SHADE", View.SHADE))
	t.check(cols.size() > 0 and absf(View.SHADE - shade) < 1e-6 and lo >= 1.0 - shade - 1e-3 and hi <= 1.0 + 1e-6 and hi - lo > shade * 0.8,
		"the body is shaded over its shape as the floor's tube slides (%.2f to %.2f, mean %.2f; the slides' range %.2f)" % [lo, hi, mean, shade])
	for corr: float in [0.0, 0.6, 1.0]:
		for i in View.COLOURS.size():
			var m := View.lit_mat(View.COLOURS[i], corr, View.SELF_LIGHT)
			t.eq(float(m.get_shader_parameter("mode")), 1.0, "drawn as the floor's furniture is (colour times the shape's shade)")
			t.eq(float(m.get_shader_parameter("self_light")), props, "the props' own baked-in light")
			t.check(float(m.get_shader_parameter("grime_amt")) > 0.0 and m.get_shader_parameter("grime_tex") == PV.get_script_constant_map()["GRIME_PHOTO"], "worn with the floor's grime")
			var img: Image = (m.get_shader_parameter("albedo_tex") as Texture2D).get_image()
			var got := img.get_pixel(0, 0).srgb_to_linear()
			var want := View.toned(View.COLOURS[i], corr)
			t.check(absf(got.r - want.r) < 0.01 and absf(got.g - want.g) < 0.01 and absf(got.b - want.b) < 0.01, "corr %.1f colour %d: toned as the floor tones its props (%s, want %s)" % [corr, i, got, want])
	# As bright as the floor's own coloured plastic: the mean luminance of its colours, shaded, near the lift, is the
	# palette's (the tube slides') within a tenth; never the pale glowing moon it was (round 2's yellow was 1.6 times).
	var y := 0.0
	var ref := 0.0
	for c: Color in View.COLOURS:
		var l := c.srgb_to_linear()
		y += (l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722) * mean
	for c: Color in pal:
		var l := c.srgb_to_linear()
		ref += (l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722) * (1.0 - shade * 0.5)
	y /= float(View.COLOURS.size())
	ref /= float(pal.size())
	t.check(y / ref > 0.9 and y / ref < 1.15, "a toy's plastic is about as bright as the floor's (%.3f against %.3f: %.2f)" % [y, ref, y / ref])

class FakeCount extends Node:
	var count_phase := ""
	var tuning: Settings.Values = null

## A song never masks the count's call, its numbers and bell, or the Minder's music box: while this screen's Playroom
## speaks its count every toy sound is duck_count (10 dB) quieter; in the search, where only the box plays, only
## duck_search (4 dB), so the crew still hears the song that turned the Minder; each change eases over DUCK_EASE of host
## time, never a jump in one frame; after the count, as loud as before.
static func _duck_rig(tun: Settings.Values = null) -> Array:
	var ft := first_toy("dg3-duck")
	var rec: Dictionary = (ft[1] as Dictionary).duplicate(true)
	rec["id"] = 3
	rec["kind"] = &"waking_toys"
	rec["state"] = Kind.SINGING
	rec["since"] = 5.0
	var root := (Engine.get_main_loop() as SceneTree).root
	var hv := FakeCount.new()
	hv.name = "HideView"
	hv.tuning = tun
	root.add_child(hv)
	var v: Node3D = View.new()
	root.add_child(v)
	v.build(rec, {"plan": ft[0], "place": &"playroom", "depth": 4, "floor_seed": "dg3-duck"})
	v.changed(rec, rec, 5.1)
	v.frame(rec, 5.1, 0.016)
	return [v, hv, rec]

## The song's volume `secs` of host time after the count's phase becomes `phase` (frames every 1/60 s).
static func _duck_after(v: Node3D, hv: FakeCount, rec: Dictionary, phase: String, from: float, secs: float) -> float:
	hv.count_phase = phase
	var ht := from
	while ht < from + secs - 1e-6:
		ht = minf(ht + 1.0 / 60.0, from + secs)
		v.frame(rec, ht, 1.0 / 60.0)
	var pl: AudioStreamPlayer3D = v.get("_player")
	return pl.volume_db if pl != null else 99.0

## How loud a player is `d` metres off (dB on its file), as the engine reckons it: its volume and the distance, at most
## max_db, then the fade to nothing at max_distance.
static func _at_ear(p: AudioStreamPlayer3D, d: float) -> float:
	return minf(p.volume_db + linear_to_db(p.unit_size / d), p.max_db) + linear_to_db(1.0 - d / p.max_distance)

## The duck is all there for whoever stands beside the toy, where a sound stands at the most it may play at: with that left
## as it was, the song lost 5.5 of its 10 dB a metre off, and none of the search's 4.
## Break: _set_duck without its max_db line.
func test_the_duck_is_whole_beside_the_toy(t: T) -> void:
	if _child():
		return
	var got := _duck_rig()
	var v: Node3D = got[0]
	var hv: FakeCount = got[1]
	var rec: Dictionary = got[2]
	var far: Array[float] = [0.5, 1.0, 3.0, 12.0]
	var full: Array = far.map(func(d: float) -> float: return _at_ear(v.get("_player"), d))
	for row: Array in [["hide", View.DUCK_DB, 5.1], ["seek", View.DUCK_SEARCH_DB, 5.6], ["over", 0.0, 6.1]]:
		_duck_after(v, hv, rec, row[0], row[2], View.DUCK_EASE + 0.05)
		for i in far.size():
			var less: float = full[i] - _at_ear(v.get("_player"), far[i])
			t.check(absf(less - float(row[1])) < 0.01, "%s: %.1f dB quieter %.1f m off, of %.0f" % [row[0], less, far[i], row[1]])
	# One that begins while it is ducked is as quiet from its first instant.
	_duck_after(v, hv, rec, "hide", 6.6, View.DUCK_EASE + 0.05)
	var begun: AudioStreamPlayer3D = v.call("_cue", "song", 0.0)
	t.check(absf(full[1] - _at_ear(begun, 1.0) - View.DUCK_DB) < 0.01, "begun during the count: %.1f dB quieter" % (full[1] - _at_ear(begun, 1.0)))
	v.free()
	hv.free()

func test_view_ducks_under_the_count(t: T) -> void:
	if _child():
		return
	var got := _duck_rig()
	var v: Node3D = got[0]
	var hv: FakeCount = got[1]
	var rec: Dictionary = got[2]
	var pl: AudioStreamPlayer3D = v.get("_player")
	t.check(pl != null, "the song plays")
	var loud := pl.volume_db if pl != null else 99.0
	# One frame into the count: on its way down, not there (eased, never a jump).
	var first := _duck_after(v, hv, rec, "hide", 5.1, 1.0 / 60.0)
	t.check(loud - first > 0.0 and loud - first < View.DUCK_DB * 0.2, "one frame in, the duck has only begun (%.2f dB)" % (loud - first))
	var hide_db := _duck_after(v, hv, rec, "hide", 5.1 + 1.0 / 60.0, View.DUCK_EASE + 0.05)
	var seek_db := _duck_after(v, hv, rec, "seek", 5.5, View.DUCK_EASE + 0.05)
	var after := _duck_after(v, hv, rec, "over", 6.0, View.DUCK_EASE + 0.05)
	t.check(absf(loud - hide_db - View.DUCK_DB) < 0.01, "while the count is spoken, %.0f dB quieter (%.1f to %.1f)" % [View.DUCK_DB, loud, hide_db])
	t.check(absf(loud - seek_db - View.DUCK_SEARCH_DB) < 0.01, "in the search, only %.0f dB quieter (%.1f to %.1f)" % [View.DUCK_SEARCH_DB, loud, seek_db])
	t.check(View.DUCK_SEARCH_DB < View.DUCK_DB, "the search's duck is the smaller")
	t.check(absf(after - loud) < 0.01, "after the count, as loud as before")
	# A song that starts during the search starts at the search's duck.
	_duck_after(v, hv, rec, "seek", 6.5, 0.5)
	rec["state"] = Kind.ASLEEP
	v.changed(rec, rec, 8.9)
	v.frame(rec, 8.9, 0.016)
	rec["state"] = Kind.SINGING
	rec["since"] = 9.0
	v.changed(rec, rec, 9.0)
	v.frame(rec, 9.0, 0.016)
	pl = v.get("_player")
	t.check(pl != null and absf(pl.volume_db - (loud - View.DUCK_SEARCH_DB)) < 0.01, "a song started in the search starts at its duck")
	v.free()
	hv.free()

func test_setting_waking_toys_duck_count(t: T) -> void:
	if _child():
		return
	var got := _duck_rig(_tun("duck_count", 16.0))
	var loud := float(((got[0] as Node3D).get("_player") as AudioStreamPlayer3D).volume_db)
	var db := _duck_after(got[0], got[1], got[2], "hide", 5.1, 1.0)
	t.check(absf(loud - db - 16.0) < 0.01, "duck_count 16: 16 dB quieter while the count is spoken (%.1f)" % (loud - db))
	(got[0] as Node3D).free()
	(got[1] as Node).free()

func test_setting_waking_toys_duck_search(t: T) -> void:
	if _child():
		return
	var got := _duck_rig(_tun("duck_search", 0.0))
	var loud := float(((got[0] as Node3D).get("_player") as AudioStreamPlayer3D).volume_db)
	var db := _duck_after(got[0], got[1], got[2], "seek", 5.1, 1.0)
	t.check(absf(loud - db) < 0.01, "duck_search 0: not ducked in the search (%.1f)" % (loud - db))
	(got[0] as Node3D).free()
	(got[1] as Node).free()

## The eyes hold their amber through the tape look: their glow is low (they clipped to white at 4.2 and 6) and their
## colour warm. A sample of the brightest eye pixel in a picture is the check by eye.
func test_view_eyes_stay_amber(t: T) -> void:
	if _child():
		return
	t.check(View.EYE_AWARE <= 1.4 + 1e-6 and View.EYE_WAKE <= 2.2 + 1e-6 and View.EYE_SING <= 2.8 + 1e-6,
		"eye glow aware %.1f, waking %.1f, singing %.1f (at most 1.4, 2.2, 2.8)" % [View.EYE_AWARE, View.EYE_WAKE, View.EYE_SING])
	t.check(View.EYE_ASLEEP < View.EYE_AWARE and View.EYE_AWARE < View.EYE_WAKE and View.EYE_WAKE < View.EYE_SING, "still brighter as it wakes")
	var top := 0.0
	for st: StringName in [Kind.AWARE, Kind.WAKING, Kind.SINGING]:
		for k in 40:
			top = maxf(top, float(View.pose(st, float(k) * 0.1)["eye"]))
	t.check(top <= View.EYE_SING + 1e-6, "no pose drives the eyes past the singing glow (%.2f)" % top)
	t.check(View.EYE.r > View.EYE.b * 2.0, "the eyes' colour is amber (%s)" % View.EYE)
	# Emission is added to the lit colour: past 1 in a channel the tape look clips it toward white.
	t.check(View.EYE.r * View.EYE_SING <= 1.0 + 1e-6, "at its brightest the eye's red is %.2f (at most 1: it stays amber)" % (View.EYE.r * View.EYE_SING))
	var gr := 0.0
	for k in 40:
		gr = maxf(gr, float(View.pose(Kind.SINGING, float(k) * 0.05)["grille"]))
	t.check(View.EYE.r * gr <= 1.0 + 1e-6, "the singing grille's red peaks at %.2f (at most 1)" % (View.EYE.r * gr))

## In the count's dark a toy is no lighter than the floor's average plastic: the yellow comes down to it (the final
## style judge measured a yellow toy 1.35 times the padding behind it in the dark), the blue and red keep their colour;
## the view swaps the dark plastic in as the room goes dark and back as it lights.
func test_view_dark_plastic(t: T) -> void:
	if _child():
		return
	var mean := 0.0
	for c: Color in View.PlayroomView.PAL:
		var l := c.srgb_to_linear()
		mean += l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722
	mean /= float(View.PlayroomView.PAL.size())
	for c: Color in View.COLOURS:
		var l := c.srgb_to_linear()
		var y := (l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722) * View.dark_skin(c)
		t.check(y <= mean + 1e-4, "colourway %s in the dark: luminance %.3f, at most the floor's mean %.3f" % [c, y, mean])
	t.check(View.dark_skin(View.PlayroomView.YELLOW) < 0.8, "the yellow is darkened in the dark (%.2f)" % View.dark_skin(View.PlayroomView.YELLOW))
	var ft := first_toy("dg3-dark")
	var rec: Dictionary = (ft[1] as Dictionary).duplicate(true)
	rec["id"] = 5
	rec["kind"] = &"waking_toys"
	rec["since"] = 1.0
	rec["n"] = [0, 0, 0]
	var v: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	var lvl := Node3D.new()
	var pv: Node3D = load("res://client/playroom_view.gd").new()
	lvl.set_meta(&"playroom", pv)
	v.build(rec, {"plan": ft[0], "place": &"playroom", "depth": 4, "floor_seed": "dg3-dark", "level": lvl})
	var mi: MeshInstance3D = v.get("_body_mi")
	v.frame(rec, 1.1, 0.016)
	t.check(mi.material_override == v.get("_skin"), "lit: the plastic's own colour")
	pv.set("count_dark", 1.0)
	v.frame(rec, 1.2, 0.016)
	t.check(mi.material_override == v.get("_skin_dark"), "count dark: the dark plastic")
	t.check((pv.get("_lit_mats") as Array).has(v.get("_skin_dark")), "the dark plastic dims with the room too")
	pv.set("count_dark", 0.0)
	v.frame(rec, 1.3, 0.016)
	t.check(mi.material_override == v.get("_skin"), "lit again: back")
	v.free()
	pv.free()
	lvl.free()

## A lured search never ends beside a hide: no toy's cell middle (where a lured Minder sweeps) is within the floor's
## minder.instr_reach (4 m) of any hide's inside spot, on many floors, and the setting moves the rule.
static func _nearest_hide(s: Run.RunState, recs: Array[Dictionary]) -> float:
	var near := 99.0
	for r in recs:
		var cx := (int(r["k"]["cx"]) + 0.5) * s.plan.cell_size
		var cz := (int(r["k"]["cy"]) + 0.5) * s.plan.cell_size
		for h in Playroom.hides(s.plan, s.plan.seed):
			if h.level == int(r["level"]):
				near = minf(near, Vector2(h.inside.x / 100.0 - cx, h.inside.y / 100.0 - cz).length())
	return near

func test_no_toy_beside_a_hide(t: T) -> void:
	if _child():
		return
	var n := 30 if t.quick else 200
	var bad := 0
	var placed := 0
	var near := 99.0
	for i in n:
		var s := floor_state("dg3-hide-%d" % i, 4 + i % 5)
		var recs := Kind.new().place(place_on(s))
		placed += recs.size()
		var d := _nearest_hide(s, recs)
		near = minf(near, d)
		if d < Kind.HIDE_REACH - 1e-6:
			bad += 1
	t.eq(bad, 0, "floors with a toy's sweep spot within %.0f m of a hide's inside (nearest %.2f m over %d floors)" % [Kind.HIDE_REACH, near, n])
	t.check(placed >= n * 5, "the floors still have toys (%d on %d floors)" % [placed, n])
	# The setting moves the rule: at 9 m (its top) the nearest is at least 9 m.
	var s9 := floor_state("dg3-hide-0", 4)
	var near9 := _nearest_hide(s9, Kind.new().place(place_on(s9, Settings.make({&"minder.instr_reach": 9.0}))))
	t.check(near9 >= 9.0 - 1e-6, "minder.instr_reach 9: nearest %.2f m" % near9)

## The gift at the game's own numbers (heard within 30 m, given up after 20 s): the Minder, in its search, takes the
## song of the nearest toy within reach and arrives before it gives up.
func test_a_song_draws_the_minder_at_the_defaults(t: T) -> void:
	if _child():
		return
	if not Api.Asks.new().has_method(&"lure"):
		t.note("this base has no ask.lure (DG0R4)")
		return
	var seeds: Array[String] = ["dg3-real-a", "dg3-real-b", "dg3-real-c"]
	if not t.quick:
		seeds.append_array(["dg3-real-d", "dg3-real-e", "dg3-real-f", "dg3-real-g", "dg3-real-h"])
	var tried := 0
	for seed in seeds:
		var got := _lure_rig(seed, true)
		if got.is_empty():
			continue
		tried += 1
		var r: Rig = got[0]
		var toy: Dictionary = got[1]
		var at := Vector2(float(toy["x"]), float(toy["z"]))
		_counting(r, 0.5)
		t.check(_sing(r, int(toy["id"]), 0.0), "%s: the toy sang" % seed)
		var t0: float = r.st.t
		r.step()
		var ss: Seek.SeekState = r.st.seek
		t.check(ss.lure != null, "%s: heard within the song's reach" % seed)
		var start := Vector2(ss.minder.body.x, ss.minder.body.z).distance_to(at)
		var arrived := -1.0
		for _k in roundi((Kind.LURE + 1.0) / DT):
			var m: Variant = r.st.seek.minder
			if m.body.level == int(toy["level"]) and Vector2(m.body.x, m.body.z).distance_to(at) < 2.0:
				arrived = r.st.t - t0
				break
			if r.st.seek.lure == null:
				break
			r.step()
		t.check(arrived >= 0.0 and arrived < Kind.LURE, "%s: from %.1f m it arrived in %.1f s (before the %.0f s give-up)" % [seed, start, arrived, Kind.LURE])
	t.check(tried >= 2, "floors with a toy within reach of the Minder: %d of %d" % [tried, seeds.size()])
