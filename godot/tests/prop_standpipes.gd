# PZ3, the standpipes (sim/dangers/standpipes.gd; their place on the dangers' base, sim/dangers.gd "extra").
#   1. Off unless asked by name: not in the shipped list, not in `all`; with them off a run is the run it was, and with them
#      on every danger of the floor is the danger it was, id for id, the plan is the plan it was, and the Groundskeeper and
#      every instrument are what they were until somebody works a pipe.
#   2. Where: at least 8 in 10 first Arboretum floors have a set; three landmarks and a fourth; on nothing and in no way;
#      every one reached on moss; the walk alone at most 90 s.
#   3. The rules: a test, a hand kept down, the order, a wrong valve, two hands, who leaves, what it pays, once a run.
#   4. The Groundskeeper: a whistle is a noise like any other, at the pipe, and what it does is its own rule. Nobody can
#      keep it at one pipe with a wrong valve, nor earn a night's pay beside it that way.
#   5. Alone it can be done, in every order of trying; on foot, on moss, with the Groundskeeper awake.
# The live settings are tests/test_danger_standpipes.gd's; the screen and the network tests/test_standpipes_view.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Furniture = preload("res://sim/furniture.gd")
const Hides = preload("res://sim/hides.gd")
const Noises = preload("res://sim/noise.gd")
const Hearing = preload("res://sim/hearing.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const GardenSites = preload("res://sim/garden_sites.gd")
const Bot = preload("res://sim/bot.gd")
const Stamina = preload("res://sim/stamina.gd")
const Sight = preload("res://sim/sight.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Pipes = preload("res://sim/dangers/standpipes.gd")
const Lock = preload("res://tests/prop_lens_lock.gd")
const Cut = preload("res://tests/prop_breakers.gd")

const Me = preload("res://tests/prop_standpipes.gd")

const DT := 0.05
const EYE := 1.65
## The first Arboretum floor of a run in the game's own order of floors.
const DEPTH := 5

static func _rules(kinds: Array, entity := true, depth := DEPTH, lonely := false) -> HostRules:
	var rules := Cut._rules(kinds, entity, depth, lonely)
	rules.garden_search = true
	rules.garden_cones = true
	return rules

static func _records(s: Run.RunState, ours := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers != null:
		for r in (s.dangers as DangerFx.DangerFloor).records:
			if (r["kind"] == &"standpipes") == ours:
				out.append(r)
	return out

static func _floor_of(seed: String, kinds: Array, depth := DEPTH) -> Run.RunState:
	var rules := _rules(kinds, true, depth)
	var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], Places.FULL))
	return rules.step(s, [] as Array[Run.PlayerInput], DT).state

## A crew that stands where it is put, presses what it is told and keeps F down while it is told to.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var at := {}
	var press := {}
	var held := {}
	## Who walks this tick (the rest creep or stand), and who has the instrument up.
	var walks := {}
	var raised := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, ids: Array[String], tuning := {}, entity := false, flares := true) -> void:
		rules = Me._rules(["standpipes"], entity)
		rules.flare = flares
		s = rules.prepare(Run.create_run(seed, ids, Places.FULL))
		if not tuning.is_empty():
			s = Run.with_tuning(s, tuning)
		tick()

	func tick(n := 1) -> void:
		for _k in n:
			var ins: Array[Run.PlayerInput] = []
			for p in s.players:
				var b: Array = at.get(p.id, [p.body, 0.0])
				var i := Run.PlayerInput.make(p.id, b[0], EYE, b[1], 0.0, 90.0, 70.0)
				i.gait = &"walk" if walks.has(p.id) else &"creep"
				i.raised = raised.has(p.id)
				i.use = held.has(p.id)
				if press.has(p.id):
					i.inv_op = &"lock"
					i.inv_arg = press[p.id]
				ins.append(i)
			press = {}
			var r := rules.step(s, ins, DT)
			s = r.state
			events.append_array(r.events)

	func rec() -> Dictionary:
		return Me._records(s)[0]

	func state() -> StringName:
		return rec()["state"]

	## Which pipe has note `r` (1 low, 2 middle, 3 high).
	func pipe(r: int) -> int:
		return (rec()["k"]["pitch"] as Array).find(r)

	func at_pipe(id: String, i: int, out := 0.8, turn := 0.0) -> void:
		at[id] = Me._before_pipe(rec(), i, out, turn)

	func at_chest(id: String, side := 0.0) -> void:
		at[id] = Lock._before(rec(), 1.0, side)

	## A tap of the key.
	func tap(id: String, thing: int) -> void:
		press[id] = thing
		held[id] = true
		tick()
		held.erase(id)
		tick()

	## The key kept down for `secs`.
	func hold(id: String, i: int, secs := Pipes.HOLD + 0.1) -> void:
		press[id] = i
		held[id] = true
		tick(Me._ticks(secs))
		held.erase(id)
		tick()

	func open_all(id: String) -> void:
		for r: int in [1, 2, 3]:
			at_pipe(id, pipe(r))
			hold(id, pipe(r))

	func cues() -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerCue").map(func(e: Dictionary) -> String: return e["cue"])

	func noises() -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise")

	func of(type: String) -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)

	func member(id: String) -> RefCounted:
		return Run.Instr.member(s.crew, id)

static func _before_pipe(rec: Dictionary, i: int, out := 0.8, turn := 0.0) -> Array:
	var code := int(rec["n"][i])
	var yaw := Pipes.pipe_yaw(code)
	var p := Pipes.pipe_at(code) + Vector3(sin(yaw), 0, cos(yaw)) * out
	return [Move.Body.make(p.x, p.z, 0, 0.0), yaw + turn]

static func _ticks(secs: float) -> int:
	return roundi(secs / DT)

# --- 1. off unless asked ------------------------------------------------------------------------------------

func test_off_unless_asked_by_name(t: T) -> void:
	t.check(not Dangers.data_enabled().has(&"standpipes"), "not in the shipped list")
	t.check(not Dangers.all_kinds().has(&"standpipes") and not Dangers.resolve(["all"]).has(&"standpipes"), "not in all: it is not a danger")
	t.check(not HostRules.dangers_by_arg().has(&"standpipes"), "and not in the rooms without its start argument")
	t.check(FileAccess.get_file_as_string("res://net/host_rules.gd").contains("if test_on.has(\"standpipes\") or _arg_on(\"standpipes\"):"), "standpipes=1 asks for it")
	HostRules.test_on = ["standpipes"]
	t.check(HostRules.dangers_by_arg().has(&"standpipes"), "and with it a room has it")
	HostRules.test_on = []
	for depth: int in [1, 3, 5]:
		var s := _floor_of("pz3-place", ["standpipes"], depth)
		t.eq(_records(s).size(), 1 if s.plan.place == &"arboretum" else 0, "floor %d (%s): the Arboretum only" % [depth, s.plan.place])
	t.eq(_floor_of("pz3-place", ["standpipes"]).plan.place, &"arboretum", "(floor %d is the Arboretum)" % DEPTH)

func test_the_floor_and_its_dangers_are_what_they_were(t: T) -> void:
	var with_dangers := 0
	for i in (6 if t.quick else 20):
		var seed := "pz3-same-%d" % i
		var off := _floor_of(seed, ["all"])
		var on := _floor_of(seed, ["all", "standpipes"])
		t.eq(Floor.hash_plan(on.plan), Floor.hash_plan(off.plan), "%s: the plan" % seed)
		t.eq(var_to_str(_records(on, false)), var_to_str(_records(off, false)), "%s: the dangers, id for id" % seed)
		with_dangers += 1 if not _records(off, false).is_empty() else 0
		t.eq(Dangers.block(_floor_of(seed, [])), null, "%s: with nothing on, nothing is sent" % seed)
		t.check(not JSON.stringify(Protocol.enc_dangers(Dangers.block(off))).contains("standpipes"), "%s: none of it is sent with it off" % seed)
	t.check(with_dangers > 0, "floors with dangers on them were compared (%d)" % with_dangers)

## Two bots walk and creep about with their instruments up beside the Groundskeeper.
static func _night(seed: String, on: bool, secs: float) -> Array:
	var ids: Array[String] = ["a", "b"]
	var rules := _rules(["standpipes"] if on else [], true, DEPTH, true)
	var s := rules.prepare(Run.create_run(seed, ids, Places.FULL))
	var bots: Array = []
	for n in 2:
		bots.append(Bot.create_bot(s.plan, ids[n], seed + ":bots", 0.3 + 0.3 * n))
	var out := PackedStringArray()
	var moved := 0
	var stood := 0
	for k in roundi(secs / DT):
		var ins: Array[Run.PlayerInput] = []
		for n in 2:
			var p := s.players[n]
			var b: Bot.Bot = bots[n]
			if p.status != &"ok":
				continue
			Bot.step_bot(s.plan, b, DT, s.orderly.body)
			var i := Run.PlayerInput.make(p.id, b.body, EYE, b.yaw, b.pitch, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG)
			i.gait = &"walk" if (k / 40 + n) % 3 == 0 else &"creep"
			i.raised = true
			ins.append(i)
		var r := rules.step(s, ins, DT)
		s = r.state
		# Counted as the night begins: a run whose players are all caught is over, and has no floor.
		if k == 0:
			stood = _records(s).size()
		moved += 1 if s.garden != null and s.garden.keeper.mode != &"listening" else 0
		out.append(Lock._line(s, r.events))
	return [out, moved, stood]

func test_the_groundskeeper_and_the_instrument_do_not_know(t: T) -> void:
	var secs := 45.0 if t.quick else 150.0
	var moved := 0
	for seed: String in ["pz3-7", "pz3-1", "pz3-2"]:
		var off := _night(seed, false, secs)
		var on := _night(seed, true, secs)
		var first := -1
		for k in (off[0] as PackedStringArray).size():
			if off[0][k] != on[0][k]:
				first = k
				break
		t.check(first < 0, "%s: every instrument and the Groundskeeper, tick for tick, with the pipes standing there (first difference at tick %d)" % [seed, first])
		t.eq([off[2], on[2]], [0, 1], "%s: (and they were)" % seed)
		moved += int(on[1])
	t.check(moved > 0, "it did hear them now and then (%d ticks)" % moved)

# --- 2. where ---------------------------------------------------------------------------------------------

func test_where_it_is(t: T) -> void:
	var seeds := 40 if t.quick else 200
	var got := 0
	var digest := ""
	var kinds := {}
	var walks: Array[float] = []
	var quiet: Array[float] = []
	var orders := {}
	for i in seeds:
		var seed := "pz3-%d" % i
		var s := _floor_of(seed, ["all", "standpipes"])
		var recs := _records(s)
		if i < 6:
			digest += var_to_str(recs)
		if recs.is_empty():
			continue
		got += 1
		orders[str(recs[0]["k"]["pitch"])] = true
		t.eq(recs.size(), 1, "%s: one set" % seed)
		var bad := _faults(s, recs[0], kinds)
		t.check(bad.is_empty(), "%s: %s" % [seed, "; ".join(bad)])
		var w := Pipes.walk_of(s.plan, recs[0])
		var q := Pipes.walk_of(s.plan, recs[0], true)
		t.check(w > 0.0 and w <= 90.0, "%s: %.0f s to do it alone at walking pace" % [seed, w])
		t.check(q >= w, "%s: and on moss alone %.0f s" % [seed, q])
		walks.append(w)
		quiet.append(q)
		if i < 6:
			t.eq(var_to_str(_records(_floor_of(seed, ["all", "standpipes"]))), var_to_str(recs), "%s: the same again" % seed)
	t.check(got * 100 >= seeds * 80, "at least 80 in 100 first floors have one (%d of %d)" % [got, seeds])
	t.eq(digest.md5_text(), DIGEST, "the same pipes as on every other start of the engine and every machine")
	t.eq(orders.size(), 6, "the notes lie in every order")
	walks.sort()
	quiet.sort()
	t.note("%d of %d floors; the walk alone (lift, three pipes, back to low, middle, high, chest) %.0f s at the shortest, %.0f in the middle, %.0f at the longest; on moss alone %.0f, %.0f, %.0f; the chests stand at %s" % [
		got, seeds, walks[0], walks[walks.size() / 2], walks[-1], quiet[0], quiet[quiet.size() / 2], quiet[-1], str(kinds)])

const DIGEST := "b3df058db09cfeafff6edecbaff2f92f"

static func _boxes(rec: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i in 3:
		var p := Pipes.pipe_at(int(rec["n"][i]))
		out.append(Rect2(p.x - 0.15, p.z - 0.15, 0.3, 0.3))
	var n := Vector2(roundf(sin(float(rec["yaw"]))), roundf(cos(float(rec["yaw"]))))
	var a := Vector2(float(rec["x"]), float(rec["z"])) - Vector2(n.y, -n.x) * 0.4
	out.append(Rect2(a, Vector2.ZERO).expand(a + Vector2(n.y, -n.x) * 0.8 + n * 0.5).expand(a + n * 0.5).expand(a + Vector2(n.y, -n.x) * 0.8).abs())
	return out

static func _gap(b: Rect2, p: Vector2) -> float:
	return p.distance_to(p.clamp(b.position, b.end))

## Everything the placement promises, asked again from the plan alone.
static func _faults(s: Run.RunState, rec: Dictionary, kinds: Dictionary) -> PackedStringArray:
	var bad := PackedStringArray()
	var plan := s.plan
	var g := Arboretum.garden_of(plan)
	var steps := Floor.distances_from(plan, plan.landing)
	var boxes := _boxes(rec)
	var keeper := plan.entity_start.y * plan.width + plan.entity_start.x
	# Each in the clearing of a landmark of its own, never the lift's.
	var marks := {}
	for k in 4:
		var mid := boxes[k].get_center()
		if k == 3:
			mid += Vector2(sin(float(rec["yaw"])), cos(float(rec["yaw"]))) * 0.5
		var cell := floori(mid.y / 2.0) * plan.width + floori(mid.x / 2.0)
		for l in g.landmarks:
			if l.cells().has(cell):
				marks[l.id] = l
				if l.id == 0:
					bad.append("by the lift")
				if k < 3 and l.cells().has(keeper):
					bad.append("a pipe where the Groundskeeper starts")
				if k == 3:
					kinds[l.kind] = int(kinds.get(l.kind, 0)) + 1
		if g.cells[cell] != Noises.MOSS:
			bad.append("not on worn ground")
		if steps[cell] < 5:
			bad.append("%d cells from the lift" % steps[cell])
	if marks.size() != 4:
		bad.append("not by four landmarks")
	if [1, 2, 3].any(func(r: int) -> bool: return not (rec["k"]["pitch"] as Array).has(r)):
		bad.append("not three notes")
	# The quiet way: moss from the lift's apron to every pipe and to the chest.
	var ok := PackedByteArray()
	ok.resize(g.cells.size())
	for c in ok.size():
		ok[c] = 1 if g.cells[c] == Noises.MOSS else 0
	var from := PackedInt32Array()
	for c in g.landmarks[0].cells():
		for v: Vector2i in Arboretum.DIRS:
			if ok[c + v.y * plan.width + v.x] == 1:
				from.append(c + v.y * plan.width + v.x)
	var moss := Arboretum._dist(from, ok)
	for k in 4:
		var mid := boxes[k].get_center() + (Vector2(sin(float(rec["yaw"])), cos(float(rec["yaw"]))) * 0.5 if k == 3 else Vector2.ZERO)
		if moss[floori(mid.y / 2.0) * plan.width + floori(mid.x / 2.0)] < 0:
			bad.append("no quiet way to it")
	# On nothing: the floor's own solids, the hides, what is searched and where a body stands to search it, a danger.
	var pieces := GardenSites.pieces(plan)
	for b in boxes:
		for p in Furniture.pieces_for(plan, plan.seed, plan.depth, true):
			if p.solid and Rect2(p.block.position / 100.0, p.block.size / 100.0).grow(0.05).intersects(b):
				bad.append("%s stands in it" % p.kind)
		for p in pieces:
			var turned: bool = p.facing in [&"e", &"w"]
			var size := Vector2(p.d if turned else p.w, p.w if turned else p.d) / 100.0
			if Rect2(Vector2(p.x, p.y) / 100.0 - size * 0.5, size).intersects(b):
				bad.append("%s stands in it" % p.kind)
			if floori(p.x / 200.0) == floori(b.get_center().x / 2.0) and floori(p.y / 200.0) == floori(b.get_center().y / 2.0):
				bad.append("%s is searched from the same spot" % p.kind)
		for h in Hides.hides_for(plan):
			if _gap(b, Vector2(h.front) / 100.0) < 0.6 or _gap(b, Vector2(h.inside) / 100.0) < 0.6:
				bad.append("on a hide")
		for d in _records(s, false):
			if _gap(b, Vector2(float(d["x"]), float(d["z"]))) < 2.4:
				bad.append("at a danger (%s)" % d["kind"])
		# In no way: a body still walks from the middle of every cell to the middle of the next.
		var c := Vector2i((b.get_center() / 2.0).floor())
		for x in range(c.x - 1, c.x + 2):
			for y in range(c.y - 1, c.y + 2):
				if not Floor.is_walkable(plan, 0, x, y):
					continue
				for v: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
					if not Floor.is_walkable(plan, 0, x + v.x, y + v.y):
						continue
					for u in 9:
						if _gap(b, Vector2(x * 2.0 + 1.0, y * 2.0 + 1.0) + Vector2(v) * 0.25 * u) < 0.3:
							bad.append("in the way")
	# The chest's back is against its landmark's building.
	var n := Vector2(sin(float(rec["yaw"])), cos(float(rec["yaw"])))
	for u: float in [-0.4, 0.0, 0.4]:
		var behind := Vector2(float(rec["x"]), float(rec["z"])) - n * 0.2 + Vector2(n.y, -n.x) * u
		if Floor.is_walkable(plan, 0, floori(behind.x / 2.0), floori(behind.y / 2.0)):
			bad.append("the chest is not against a wall")
	return bad

## The placement's own measure of the walk is a body's: the same legs walked, step by step, in the run's own walk model with
## every trunk, lamp, pipe and hide standing.
func test_the_walk_on_foot(t: T) -> void:
	var longest := 0.0
	for i in (10 if t.quick else 60):
		var rig := Rig.new("pz3-%d" % i, ["a"])
		if _records(rig.s).is_empty():
			continue
		var rec := rig.rec()
		var plan := rig.s.plan
		var bare := Pipes.bare_corners(plan)
		var ways: Array = []
		for k in 3:
			ways.append(Pipes.ways_from(plan, int(rec["n"][k]) / 4))
		var at := Floor.pos_index(plan, plan.landing)
		var b := Move.body_at_cell(plan, plan.landing)
		var secs := 0.0
		# Nearest first, as somebody who knows nothing goes, then in the order of the notes, then the chest.
		var left := [0, 1, 2]
		var stops: Array = []
		var from := at
		while not left.is_empty():
			left.sort_custom(func(x: int, y: int) -> bool: return ways[x][from] < ways[y][from] or (ways[x][from] == ways[y][from] and x < y))
			stops.append(left.pop_front())
			from = int(rec["n"][stops[-1]]) / 4
		stops.append_array([rig.pipe(1), rig.pipe(2), rig.pipe(3)])
		for k in 7:
			var goal: PackedInt32Array = ways[stops[k]] if k < 6 else Pipes.ways_from(plan, Pipes.front_cell(plan, rec))
			while goal[at] > 0:
				# The next cell on the way: the one that much nearer.
				var next := -1
				for v: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
					var c := at + v.y * plan.width + v.x
					if goal[c] >= 0 and goal[at] - goal[c] == (Pipes.ACROSS if v.x != 0 and v.y != 0 else Pipes.CELL) \
							and (v.x == 0 or v.y == 0 or bare[at] + bare[c] + bare[at + v.x] + bare[at + v.y * plan.width] == 4):
						next = c
						break
				if not t.check(next >= 0, "pz3-%d: a way on" % i):
					return
				var to := Vector2(next % plan.width, next / plan.width) * 2.0 + Vector2.ONE
				var guard := 0
				while Vector2(b.x, b.z).distance_to(to) > 0.01 and guard < 60:
					var d := (to - Vector2(b.x, b.z)).limit_length(Pipes.PACE * DT)
					b = Run.move_in_run(rig.s, b, d.x, d.y, 0.3)
					secs += d.length() / Pipes.PACE
					guard += 1
				if not t.check(guard < 60, "pz3-%d: a body gets through at %s" % [i, str(to)]):
					return
				at = next
		longest = maxf(longest, secs)
		t.check(secs <= 90.0 and absf(secs - Pipes.walk_of(plan, rec)) < 1.5, "pz3-%d: %.1f s on foot (the placement says %.1f)" % [i, secs, Pipes.walk_of(plan, rec)])
	t.note("the longest of these on foot %.0f s" % longest)

func test_once_a_run(t: T) -> void:
	var s := _floor_of("pz3-7", ["standpipes"])
	var d := s.dangers as DangerFx.DangerFloor
	t.eq(_records(s).size(), 1, "the first Arboretum floor has it")
	t.check(Dangers._may_place_extra(s, d, &"standpipes", d.floor_key), "a host who puts the crew back on that floor finds it again")
	t.check(not Dangers._may_place_extra(s, d, &"standpipes", "0:11:0"), "a deeper Arboretum has none")
	t.check(Dangers._may_place_extra(s, DangerFx.DangerFloor.new(), &"standpipes", "0:11:0"), "a run whose first Arboretum had no room for one may still get it on a later one")

# --- 3. the rules --------------------------------------------------------------------------------------------

func test_a_tap_tests(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a"])
	t.eq(rig.rec()["k"]["pitch"], [2, 3, 1], "(a floor whose first pipe is not its lowest: a pipe's number is not its note)")
	for i in 3:
		rig.at_pipe("a", i)
		rig.events = []
		rig.tap("a", i)
		rig.tick(_ticks(1.5))
		t.eq(rig.cues(), [String(Pipes.NOTES[int(rig.rec()["k"]["pitch"][i]) - 1])], "pipe %d: one note, its own" % i)
		var e: Dictionary = rig.of("dangerCue")[0]
		var at := Pipes.pipe_at(int(rig.rec()["n"][i]))
		t.check(Vector2(e["x"], e["z"]).distance_to(Vector2(at.x, at.z)) < 0.001, "from that pipe")
		var n := rig.noises()
		t.check(n.size() == 1 and n[0]["loud"] == 3.0 and n[0]["by"] == "a", "one small noise, by who tried it")
		t.check(Vector2(n[0]["x"], n[0]["z"]).distance_to(Vector2(rig.at["a"][0].x, rig.at["a"][0].z)) < 0.001, "where they stand")
		t.check(float(n[0]["loud"]) <= Noises.WALK_MOSS, "no more than a step on moss")
		t.eq([rig.state(), int(rig.rec()["n"][3])], [&"shut", 0], "and nothing has opened")

func test_the_notes_are_not_told_before(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a"])
	var sent := func() -> String: return JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))
	var wire: String = sent.call()
	t.check(not wire.contains("pitch") and int(rig.rec()["n"][3]) == 0, "which note is which pipe's is not on the wire")
	t.check((rig.rec()["n"] as Array).size() <= 8, "(what is on it fits the wire's eight numbers)")
	# A hand on a valve says only that: the same digit at every pipe.
	for i in 3:
		rig.at_pipe("a", i)
		rig.press["a"] = i
		rig.held["a"] = true
		rig.tick(4)
		t.eq(Pipes.valve(rig.rec(), i), Pipes.TURNING, "a valve being turned is seen to be turned, not what it is")
		rig.held.erase("a")
		rig.tick(8)
		t.eq(int(rig.rec()["n"][3]), 0, "and let go it is shut")

func test_a_hand_kept_down_opens(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a"])
	var low := rig.pipe(1)
	rig.at_pipe("a", low)
	rig.hold("a", low, Pipes.HOLD - 0.15)
	rig.tick(_ticks(1.0))
	t.eq(rig.state(), &"shut", "let go just before: nothing")
	rig.press["a"] = low
	rig.held["a"] = true
	rig.tick(_ticks(Pipes.HOLD) - 1)
	t.eq(rig.state(), &"shut", "not before its time")
	rig.tick(2)
	t.eq([rig.state(), Pipes.valve(rig.rec(), low)], [&"one", 1], "kept down it opens")
	rig.tick(_ticks(3.0))
	t.eq([rig.state(), rig.cues().count("whistle_low")], [&"one", 1], "once, however long the key is kept down")
	# The key tapped fast, over and over, is tests and nothing else.
	var fast := Rig.new("pz3-7", ["a"])
	fast.at_pipe("a", low)
	for _k in 25:
		fast.tap("a", low)
	t.eq([fast.state(), fast.cues().size() > 3], [&"shut", true], "tapped for two seconds and more, it is tried, not opened")
	# One lost packet is not a hand off the valve; a hand off it, a turned back and a step away are.
	var mid := rig.pipe(2)
	for row: Array in [["a lost packet", true], ["a hand off it", false], ["a turned back", false], ["a step away", false]]:
		var r2 := Rig.new("pz3-7", ["a"])
		r2.at_pipe("a", low)
		r2.press["a"] = low
		r2.held["a"] = true
		r2.tick(8)
		match row[0]:
			"a lost packet":
				r2.held.erase("a")
				r2.tick(2)
				r2.held["a"] = true
			"a hand off it":
				r2.held.erase("a")
				r2.tick(6)
				r2.held["a"] = true
			"a turned back":
				r2.at_pipe("a", low, 0.8, PI)
				r2.tick(1)
				r2.at_pipe("a", low)
			"a step away":
				r2.at_pipe("a", low, 3.0)
				r2.tick(1)
				r2.at_pipe("a", low)
		r2.tick(_ticks(Pipes.HOLD))
		t.eq(r2.state(), &"one" if row[1] else &"shut", str(row[0]))
	t.check(mid != low, "(two pipes)")

func test_low_to_high_drops_the_lock(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a"])
	rig.at_chest("a")
	rig.tap("a", Pipes.TRY)
	t.eq([rig.state(), rig.cues(), rig.noises().size()], [&"shut", ["held"], 1], "locked: a thunk")
	_a_search(t, rig, "the thunk")
	rig.tap("a", Pipes.LID)
	t.eq(rig.state(), &"shut", "whatever number is sent")
	rig.events = []
	for r: int in [1, 2, 3]:
		rig.at_pipe("a", rig.pipe(r))
		rig.hold("a", rig.pipe(r))
		t.eq([rig.state(), Pipes.valve(rig.rec(), rig.pipe(r))], [[&"one", &"two", &"free"][r - 1], r], "valve %d stays open" % r)
	var loud := rig.noises().filter(func(e: Dictionary) -> bool: return e["loud"] == 90.0)
	t.eq(loud.size(), 3, "three whistles")
	for r in 3:
		var at := Pipes.pipe_at(int(rig.rec()["n"][rig.pipe(r + 1)]))
		var out := Vector2(loud[r]["x"], loud[r]["z"]) - Vector2(at.x, at.z)
		var yaw := Pipes.pipe_yaw(int(rig.rec()["n"][rig.pipe(r + 1)]))
		t.check(absf(out.length() - Pipes.OUT) < 0.001 and out.length() > 0.4 and out.length() < 0.6 and out.normalized().dot(Vector2(sin(yaw), cos(yaw))) > 0.999, "each before its own pipe's spout, where something can stand")
		t.check(Move.clear_at(rig.s.plan, Run.solids_in(rig.s), 0, loud[r]["x"], loud[r]["z"], 0.3), "on open floor, clear of the pipe for a body as wide as a player's")
		t.check(loud[r]["by"] == "" and loud[r]["cause"] == "a", "the pipe's own noise")
	t.eq(rig.cues().filter(func(c: String) -> bool: return c.length() > 6 or c == "drop"), ["whistle_low", "whistle_middle", "whistle_high", "drop"], "low, middle, high, and the lock drops")
	rig.at_chest("a")
	rig.events = []
	rig.tap("a", Pipes.LID)
	t.eq(rig.state(), &"opening", "the lid opens")
	_a_search(t, rig, "the lid")
	rig.tick(_ticks(Pipes.OPEN))
	t.eq(rig.state(), &"open", "and stays open")
	for i in 3:
		rig.at_pipe("a", i)
		rig.hold("a", i)
	t.eq(rig.state(), &"open", "the valves take nothing more")

## The one noise there was is a careful search's, by player a, where they stand.
static func _a_search(t: T, rig: Rig, what: String) -> void:
	var n := rig.noises()
	if t.check(n.size() == 1, "%s is one noise (%d)" % [what, n.size()]):
		t.eq([n[0]["loud"], n[0]["by"]], [Noises.search_radius(false, rig.s.tuning), "a"], "%s carries as far as a search, by who did it" % what)
		t.check(Vector2(n[0]["x"], n[0]["z"]).distance_to(Vector2(rig.at["a"][0].x, rig.at["a"][0].z)) < 0.001, "%s: where they stand" % what)

## This used to ask that they could be opened again within five seconds. That let one player shriek every two or three
## seconds and hold the Groundskeeper at one pipe all night (test_nobody_can_keep_it_there), so now no valve turns for
## fifteen. The taps still answer at once, so nobody is left with nothing to do.
func test_a_wrong_valve(t: T) -> void:
	for have in 3:
		for r in range(have + 2, 4):
			var rig := Rig.new("pz3-7", ["a"])
			for q in have:
				rig.at_pipe("a", rig.pipe(q + 1))
				rig.hold("a", rig.pipe(q + 1))
			rig.events = []
			rig.at_pipe("a", rig.pipe(r))
			rig.hold("a", rig.pipe(r))
			var what := "%d open, then note %d" % [have, r]
			t.eq([rig.state(), int(rig.rec()["n"][3])], [&"shriek", 0], "%s: all of them shut" % what)
			t.eq(rig.cues().count("shriek"), 3, "%s: all three shriek" % what)
			t.eq(rig.noises().filter(func(e: Dictionary) -> bool: return e["loud"] == 90.0).size(), 3, "%s: once each" % what)
			var began := float(rig.rec()["since"])
			# Every tap still says its note.
			for i in 3:
				rig.at_pipe("a", i)
				rig.events = []
				rig.tap("a", i)
				t.eq(rig.cues(), [String(Pipes.NOTES[int(rig.rec()["k"]["pitch"][i]) - 1])], "%s: jammed, tap %d still says its note" % [what, i])
			# And no valve turns, the right one or another, however long it is held.
			for i: int in [rig.pipe(1), rig.pipe(3)]:
				rig.at_pipe("a", i)
				rig.events = []
				rig.hold("a", i, 3.0)
				t.eq([rig.state(), Pipes.opened(rig.rec())], [&"shriek", 0], "%s: held, it does not turn" % what)
				t.check(rig.noises().size() <= 1 and rig.noises().all(func(e: Dictionary) -> bool: return e["loud"] == Pipes.TAP_LOUD), "%s: and is no louder than a tap" % what)
			t.check(rig.s.t - began < 14.0, "(all that in less than the jam)")
			# A hand kept there from before it frees opens it its own time after, not at once.
			rig.at_pipe("a", rig.pipe(1))
			rig.press["a"] = rig.pipe(1)
			rig.held["a"] = true
			var freed := -1.0
			while rig.state() != &"one" and rig.s.t - began < 20.0:
				if freed < 0.0 and rig.state() == &"shut":
					freed = rig.s.t
				rig.tick()
			rig.held.erase("a")
			t.check(absf(freed - began - 15.0) < 0.11, "%s: free again after fifteen seconds (%.2f)" % [what, freed - began])
			t.check(rig.state() == &"one" and absf(rig.s.t - freed - Pipes.HOLD) < 0.11, "%s: and the hand that waited turns it in its own time" % what)
			t.eq(rig.s.players[0].status, &"ok", "%s: nobody hurt" % what)
			rig.tick()
			for q: int in [2, 3]:
				rig.at_pipe("a", rig.pipe(q))
				rig.hold("a", rig.pipe(q))
			t.eq(rig.state(), &"free", "%s: and can still be done" % what)

func test_two_hands_at_once(t: T) -> void:
	# The low and the middle one let go of in one tick: the run's order of players says which was first.
	for swap: bool in [false, true]:
		var rig := Rig.new("pz3-7", ["a", "b"])
		rig.at_pipe("a", rig.pipe(2 if swap else 1))
		rig.at_pipe("b", rig.pipe(1 if swap else 2))
		rig.press = {"b": rig.pipe(1 if swap else 2), "a": rig.pipe(2 if swap else 1)}
		rig.held = {"b": true, "a": true}
		rig.tick(_ticks(Pipes.HOLD) + 1)
		t.eq(rig.state(), &"shriek" if swap else &"two", "a before b, however they are sent")
	# Two hands on one valve are one: the first has it, the other's press is a test of its own.
	var one := Rig.new("pz3-7", ["a", "b"])
	var low := one.pipe(1)
	one.at_pipe("a", low)
	one.at_pipe("b", low, 0.9)
	one.press = {"a": low, "b": low}
	one.held = {"a": true, "b": true}
	one.tick(_ticks(Pipes.HOLD) + 1)
	t.eq([one.state(), one.cues()], [&"one", ["low", "whistle_low"]], "two hands on one valve: one note, one whistle")
	# Three people at three pipes, each on the last one's whistle, are done in seconds.
	var three := Rig.new("pz3-7", ["a", "b", "c"])
	for r in 3:
		three.at_pipe(["a", "b", "c"][r], three.pipe(r + 1))
	three.tick()
	var from := three.s.t
	for r in 3:
		three.hold(["a", "b", "c"][r], three.pipe(r + 1))
	t.check(three.state() == &"free" and three.s.t - from < 5.0, "three at three pipes: %.1f s" % (three.s.t - from))

func test_who_may_work_it(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a"])
	for row: Array in [[3.2, 0.0, false, "three metres off"], [0.8, PI, false, "with their back to it"], [0.8, 0.0, true, "before it, facing it"]]:
		rig.at_pipe("a", 0, row[0], row[1])
		rig.events = []
		rig.tap("a", 0)
		t.eq(not rig.cues().is_empty(), row[2], "a player %s" % row[3])
	var w := Dangers.Api.Who.new()
	var k := Dangers.Api.Tick.new()
	k.plan = rig.s.plan
	w.body = _before_pipe(rig.rec(), 0)[0]
	w.yaw = _before_pipe(rig.rec(), 0)[1]
	t.check(not Pipes.may_work(rig.rec(), 0, w, k), "nobody who is down, out or gone")
	w.up = true
	t.check(Pipes.may_work(rig.rec(), 0, w, k), "(the same player up may)")
	w.hidden = true
	t.check(not Pipes.may_work(rig.rec(), 0, w, k), "nobody in a hide")
	for i in 3:
		rig.at_pipe("a", i)
		for other: int in [(i + 1) % 3, 7, 8, 15]:
			rig.events = []
			rig.hold("a", other)
			t.check(rig.cues().is_empty(), "standing at pipe %d, thing %d is not theirs to work" % [i, other])

## Someone who drops off or goes down with a hand on a valve lets go, and what is open stays as it is.
func test_who_leaves(t: T) -> void:
	for how: String in ["gone", "silent", "down"]:
		var rig := Rig.new("pz3-7", ["a", "b"])
		rig.at_pipe("a", rig.pipe(1))
		rig.hold("a", rig.pipe(1))
		rig.at_pipe("a", rig.pipe(2))
		rig.press["a"] = rig.pipe(2)
		rig.held["a"] = true
		rig.tick(5)
		t.eq(Pipes.valve(rig.rec(), rig.pipe(2)), Pipes.TURNING, "%s: (their hand is on it)" % how)
		rig.s = rig.s.copy()
		if how == "gone":
			rig.s.players = rig.s.players.filter(func(p: Run.RunPlayer) -> bool: return p.id != "a")
		else:
			var np := rig.s.players[0].copy()
			np.status = &"down" if how == "down" else &"out"
			var list := rig.s.players.duplicate()
			list[0] = np
			rig.s.players = list
		rig.tick(_ticks(2.0))
		t.eq([rig.state(), Pipes.valve(rig.rec(), rig.pipe(2)), Pipes.valve(rig.rec(), rig.pipe(1))], [&"one", 0, 1], "%s: the valve they held is shut, the open one open" % how)
		rig.at_pipe("b", rig.pipe(2))
		rig.hold("b", rig.pipe(2))
		t.eq(rig.state(), &"two", "%s: and another goes on from there" % how)

func test_what_it_pays(t: T) -> void:
	for flares: bool in [true, false]:
		var rig := Rig.new("pz3-7", ["a", "b"], {}, false, flares)
		_open_it(rig)
		rig.at_chest("a")
		rig.at_chest("b", 0.35)
		var worth := Dangers.drawer_worth(rig.s)
		var quota := rig.s.floor_earned
		rig.tap("a", Pipes.ENVELOPE)
		t.eq(Run.found_on(rig.member("a").tape), float(roundi(3.0 * worth)), "the envelope: three drawers' worth of found credits, on the tape of who took it")
		t.check(worth > 0.0 and rig.s.floor_earned == quota, "never the floor quota")
		rig.tap("b", Pipes.ENVELOPE)
		t.check(Run.found_on(rig.member("b").tape) == 0.0 and rig.of("dangerFound").size() == 1, "taken once, for everyone")
		var item := "flare" if flares else "juice"
		var had: int = Run.items_in_world(rig.s).get(item, 0)
		rig.tap("b", Pipes.GIFT)
		rig.tap("a", Pipes.GIFT)
		t.eq(int(Run.items_in_world(rig.s).get(item, 0)) - had, 1, "and one %s, once" % item)
		t.eq([rig.of("dangerFlare").size(), rig.of("dangerCarton").size()], [1, 0] if flares else [0, 1], "a flare where the run has them, else a carton")
		t.eq([rig.state(), int(rig.rec()["n"][4])], [&"open", 3], "it stands open and empty")

static func _open_it(rig: Rig) -> void:
	(rig.s.dangers as DangerFx.DangerFloor).forced = {int(rig.rec()["id"]): &"opening"}
	rig.tick(_ticks(Pipes.OPEN) + 3)

func test_full_hands_leave_the_flare(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a"])
	_open_it(rig)
	rig.at_chest("a")
	var bag := Run.Inventory.Bag.new()
	bag.slots = [["flash", 1], ["glow", 1], ["salts", 1], ["toy", 1]]
	rig.s = rig.s.copy()
	rig.s.bags = {"a": bag}
	rig.tap("a", Pipes.GIFT)
	t.check(int(rig.rec()["n"][4]) == 0 and rig.of("dangerFlare").is_empty(), "with four things in hand it stays where it lies")
	rig.s = rig.s.copy()
	rig.s.bags = {}
	rig.tap("a", Pipes.GIFT)
	t.eq(int(rig.rec()["n"][4]), 2, "it can be taken later")

## All four are solid for a walker, and low enough to see over.
func test_they_are_solid(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a"])
	for k in 4:
		var box := _boxes(rig.rec())[k]
		var from: Move.Body = Lock._before(rig.rec(), 1.0)[0] if k == 3 else _before_pipe(rig.rec(), k, 1.0)[0]
		var to := (box.get_center() - Vector2(from.x, from.z)).normalized() * 0.05
		var b := from
		for _k in 60:
			b = Run.move_in_run(rig.s, b, to.x, to.y, 0.3)
		t.check(_gap(box, Vector2(b.x, b.z)) >= 0.29 and _gap(box, Vector2(b.x, b.z)) < 0.36 or not box.grow(0.36).has_point(Vector2(b.x, b.z)), "a walker does not go through %d" % k)
		t.check(_gap(box, Vector2(from.x, from.z)) > 0.3, "(and began outside it)")
	t.check(Pipes.PIPE_TALL < 1.2 and Pipes.TALL < 0.9, "nothing a standing player cannot see over")

# --- 4. the Groundskeeper ---------------------------------------------------------------------------------------------

static func _keeper(rig: Rig) -> Hearing.Keeper:
	return rig.s.garden.keeper

## A whistle is heard from the garden's far side, and all that follows is what its rule says of any noise: the tilt, the
## walk to where it was, at its own pace, and a sweep when nobody is there.
func test_a_whistle_brings_it_and_no_more(t: T) -> void:
	for i in (3 if t.quick else 20):
		var rig := Rig.new("pz3-%d" % i, ["a"], {}, true)
		if _records(rig.s).is_empty():
			continue
		var low := rig.pipe(1)
		var at := Pipes.spout_body(rig.rec(), low)
		rig.at_pipe("a", low)
		rig.tick(2)
		t.eq(_keeper(rig).mode, &"listening", "pz3-%d: it stands and listens, whoever stands at a pipe" % i)
		var began := Vector2(_keeper(rig).body.x, _keeper(rig).body.z)
		rig.hold("a", low)
		t.eq(rig.state(), &"one", "pz3-%d: opened" % i)
		rig.tick(2)
		var tilt := rig.of("keeperTilt")
		t.check(tilt.size() == 1 and Vector2(tilt[0]["x"], tilt[0]["z"]).distance_to(Vector2(at.x, at.z)) < 0.001, "pz3-%d: it tilts to the pipe, from %.0f m" % [i, began.distance_to(Vector2(at.x, at.z))])
		t.check(tilt[0]["kind"] == "danger" and tilt[0]["by"] == "", "pz3-%d: as to any noise of a thing" % i)
		# Away at once, out of its lean.
		rig.at["a"] = [Move.body_at_cell(rig.s.plan, rig.s.plan.landing), 0.0]
		var t0 := float(tilt[0]["t"])
		for _k in _ticks(25.0):
			rig.tick()
			if not rig.of("keeperArrived").is_empty():
				break
		var come := rig.of("keeperArrived")
		if t.check(come.size() == 1, "pz3-%d: it comes" % i):
			var least := 0.8 + began.distance_to(Vector2(at.x, at.z)) / 6.0
			t.check(float(come[0]["t"]) - t0 >= least - 0.11 and float(come[0]["t"]) - t0 <= least * 1.6 + 1.0, "pz3-%d: in %.1f s, at its own pace (%.1f in a straight line)" % [i, float(come[0]["t"]) - t0, least])
			t.check(Vector2(come[0]["x"], come[0]["z"]).distance_to(Vector2(at.x, at.z)) < 0.001, "pz3-%d: to where the whistle was" % i)
			t.eq(rig.of("keeperSweep").size(), 1, "pz3-%d: nobody there: it sweeps" % i)
		rig.tick(_ticks(6.0))
		t.eq([_keeper(rig).mode, rig.of("keeperSnatch").size(), rig.of("keeperTilt").size()], [&"listening", 0, 1], "pz3-%d: and listens again; the open valve says no more" % i)

## Who stays by the pipe is leaned to and taken, by its own rule.
func test_who_stays_is_taken(t: T) -> void:
	var rig := Rig.new("pz3-7", ["a", "b"], {}, true)
	rig.at_pipe("a", rig.pipe(1))
	rig.hold("a", rig.pipe(1))
	rig.tick(_ticks(25.0))
	t.check(rig.of("keeperLean").size() >= 1 and rig.of("keeperSnatch").size() >= 1 and rig.of("keeperSnatch")[0]["why"] == "lean", "it leans to who is still there, and takes them")

## The tap is a step's worth: heard where a step on moss is heard, not beyond.
func test_a_tap_is_a_step(t: T) -> void:
	for row: Array in [[2.9, true], [3.2, false]]:
		var rig := Rig.new("pz3-7", ["a"], {}, true)
		rig.at_pipe("a", 0)
		rig.tick(2)
		_put_keeper(rig, rig.at["a"][0], row[0])
		rig.tap("a", 0)
		rig.tick(2)
		t.eq(not rig.of("keeperTilt").is_empty(), row[1], "a tap tried %.1f m from it" % row[0])

static func _spout(rig: Rig, i: int) -> Vector2:
	var b := Pipes.spout_body(rig.rec(), i)
	return Vector2(b.x, b.z)

## The chest is worked as loud as a drawer: it hears both the locked lid's thunk and the lid 4 m off, and not beyond.
func test_the_chest_is_heard(t: T) -> void:
	for thing: int in [Pipes.TRY, Pipes.LID]:
		for row: Array in [[3.9, true], [4.2, false]]:
			var rig := Rig.new("pz3-7", ["a"], {}, true)
			if thing == Pipes.LID:
				(rig.s.dangers as DangerFx.DangerFloor).forced = {int(rig.rec()["id"]): &"free"}
			rig.at_chest("a")
			rig.tick(2)
			_put_keeper(rig, rig.at["a"][0], row[0])
			rig.tap("a", thing)
			rig.tick(2)
			t.eq(not rig.of("keeperTilt").is_empty(), row[1], "%s, %.1f m from it" % ["the lock tried" if thing == Pipes.TRY else "the lid opened", row[0]])

## The Groundskeeper stands `far` metres from `feet`.
static func _put_keeper(rig: Rig, feet: Move.Body, far: float) -> void:
	var k := _keeper(rig).copy()
	k.body = Move.Body.make(feet.x + far, feet.z, 0, 0.0)
	rig.s = rig.s.copy()
	rig.s.garden = rig.s.garden.copy()
	rig.s.garden.keeper = k

## Two players try to live off it: one turns a wrong valve as often as it will turn, the other stands just out of reach at
## the pipe it comes to, the instrument up. For a minute from the first shriek: how long it is kept busy, and what is on
## the tape. One lean recorded from there is worth most of a floor by the game's own rule, whatever noise brought it; what
## must not be is that it goes on. With the jam each shriek after the first is a reading of its own, a fifth of the pay by
## the third, and the minute comes to about one and a half floors; without it, three and a half, in one endless reading.
func test_nobody_can_keep_it_there(t: T) -> void:
	var worst := 0.0
	var most := 0.0
	var least_ask := INF
	for i in (4 if t.quick else 12):
		var rig := Rig.new("pz3-%d" % i, ["ann", "bo"], {}, true)
		if _records(rig.s).is_empty():
			continue
		rig.tick(2)
		var k := Vector2(_keeper(rig).body.x, _keeper(rig).body.z)
		var there := 0
		for j in 3:
			if k.distance_to(_spout(rig, j)) < k.distance_to(_spout(rig, there)):
				there = j
		var bad := 3 if rig.pipe(3) != there else 2
		rig.at["ann"] = _beside(rig, _spout(rig, there), 2.1)
		if not t.check(not (rig.at["ann"] as Array).is_empty(), "pz3-%d: there is a place to stand 2.1 m off" % i):
			continue
		rig.raised["ann"] = true
		rig.at_pipe("bo", rig.pipe(bad))
		rig.held["bo"] = true
		var from := -1.0
		var busy := 0.0
		while from < 0.0 or rig.s.t - from < 60.0:
			if rig.rec()["k"]["hold"][rig.pipe(bad)] == null:
				rig.press["bo"] = rig.pipe(bad)
			rig.tick()
			if from < 0.0 and rig.state() == &"shriek":
				from = rig.s.t
			if from >= 0.0 and _keeper(rig).mode != &"listening":
				busy += DT
			if from < 0.0 and rig.s.t > 30.0:
				break
		if not t.check(from >= 0.0, "pz3-%d: (it shrieked)" % i):
			continue
		var m: RefCounted = rig.member("ann")
		var pay: float = m.tape.total + (m.instrument.current.value if m.instrument.current != null else 0.0)
		var ask := Run.floor_quota(rig.s.depth, 2)
		least_ask = minf(least_ask, ask)
		worst = maxf(worst, busy)
		most = maxf(most, pay)
		t.check(rig.of("keeperLean").size() >= 1 and pay > 0.0, "pz3-%d: (it leaned at her, and she had it on tape: %.0f)" % [i, pay])
		t.check(busy < 35.0, "pz3-%d: it was kept from listening %.0f s of the sixty" % [i, busy])
		t.check(pay < ask * 2.0 and m.tape.readings.size() >= 3, "pz3-%d: %.0f on the tape in a minute, of the %.0f the floor asks" % [i, pay, ask])
	t.note("at worst it was kept busy %.0f s of 60, and at most %.0f was taped (the floor asks %.0f)" % [worst, most, least_ask])

## A clear place `far` metres from `at`, seen from there, and facing it; [] when there is none.
static func _beside(rig: Rig, at: Vector2, far: float) -> Array:
	for j in 16:
		var a := TAU * j / 16.0
		var p := at + Vector2(sin(a), cos(a)) * far
		if Move.clear_at(rig.s.plan, Run.solids_in(rig.s), 0, p.x, p.y, 0.3) \
				and Sight.has_line_of_sight(rig.s.plan, Sight.Point3.make(p.x, EYE, p.y, 0), Sight.Point3.make(at.x, 1.7, at.y, 0)):
			return [Move.Body.make(p.x, p.y, 0, 0.0), atan2(-(at.x - p.x), -(at.y - p.y))]
	return []

## A wrong valve is three noises alike: it goes for the one nearest to it, whoever turned which.
func test_a_shriek_brings_it_to_the_nearest(t: T) -> void:
	var elsewhere := 0
	for i in (4 if t.quick else 20):
		var rig := Rig.new("pz3-%d" % i, ["a"], {}, true)
		if _records(rig.s).is_empty():
			continue
		var bad := rig.pipe(3)
		rig.at_pipe("a", bad)
		rig.tick(2)
		var k := Vector2(_keeper(rig).body.x, _keeper(rig).body.z)
		var near := 0
		for j in 3:
			if k.distance_to(_spout(rig, j)) < k.distance_to(_spout(rig, near)):
				near = j
		rig.hold("a", bad)
		rig.tick(2)
		var tilt := rig.of("keeperTilt")
		t.check(tilt.size() == 1 and Vector2(tilt[0]["x"], tilt[0]["z"]).distance_to(_spout(rig, near)) < 0.001, "pz3-%d: to the nearest pipe" % i)
		t.check(rig.of("keeperSnatch").is_empty(), "pz3-%d: and takes nobody for it from afar" % i)
		elsewhere += 1 if near != bad else 0
	t.check(elsewhere > 0, "(not always the one that was turned: %d)" % elsewhere)

# --- 5. alone -----------------------------------------------------------------------------------------------------

func test_alone(t: T) -> void:
	for i in (3 if t.quick else 30):
		var rig := Rig.new("pz3-%d" % i, ["a"])
		if _records(rig.s).is_empty():
			continue
		# Try each, remember its note, then open them in order. Nothing but the cues is used.
		var heard := {}
		for j in 3:
			rig.at_pipe("a", j)
			rig.events = []
			rig.tap("a", j)
			heard[rig.cues()[0]] = j
		for note: String in ["low", "middle", "high"]:
			rig.at_pipe("a", heard[note])
			rig.hold("a", heard[note])
		rig.at_chest("a")
		rig.tap("a", Pipes.LID)
		rig.tick(_ticks(Pipes.OPEN))
		rig.tap("a", Pipes.ENVELOPE)
		rig.tap("a", Pipes.GIFT)
		t.eq([rig.state(), int(rig.rec()["n"][4])], [&"open", 3], "pz3-%d: alone, both finds" % i)

## Somebody on their own two feet: `id` walks over moss from cell to cell in the run's own walk model. Near the
## Groundskeeper they creep, which on moss is silent, and go by it while it listens; while it is after something they come
## no nearer to it than its reach and a bit.
class Walker:
	const NEAR := 4.5
	var rig: Rig
	var id: String
	var body: Move.Body
	var moss: PackedByteArray
	var walked := 0.0
	var waited := 0.0

	func _init(rig_: Rig, id_: String) -> void:
		rig = rig_
		id = id_
		body = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
		moss = Pipes.quiet_ground(rig.s.plan)
		rig.at[id] = [body, 0.0]

	func up() -> bool:
		return rig.s.players[0].status == &"ok"

	func gap(p: Vector2) -> float:
		var k := rig.s.garden.keeper.body
		return p.distance_to(Vector2(k.x, k.z))

	## One tick toward `to`; whether they are there.
	func toward(to: Vector2) -> bool:
		var here := Vector2(body.x, body.z)
		if here.distance_to(to) < 0.02:
			return true
		var quiet := gap(here) < NEAR
		var step := (to - here).limit_length((Stamina.CREEP_SPEED if quiet else Stamina.WALK_SPEED) * DT)
		var keep := 0.9 if rig.s.garden.keeper.mode == &"listening" else 2.6
		if gap(here + step) < keep and gap(here + step) < gap(here):
			waited += DT
			step = Vector2.ZERO
		else:
			walked += DT
		if quiet:
			rig.walks.erase(id)
		else:
			rig.walks[id] = true
		body = Run.move_in_run(rig.s, body, step.x, step.y, 0.3)
		rig.at[id] = [body, atan2(-step.x, -step.y) if step != Vector2.ZERO else rig.at[id][1]]
		rig.tick()
		return false

	## All the way to the middle of `cell` over moss, or until `secs` are gone or they are taken.
	func go(cell: int, secs := 200.0) -> bool:
		var plan := rig.s.plan
		var far := Arboretum._dist(PackedInt32Array([cell]), moss)
		var until := rig.s.t + secs
		while up() and rig.s.t < until:
			var at := floori(body.z / 2.0) * plan.width + floori(body.x / 2.0)
			var next := at
			for v: Vector2i in Arboretum.DIRS:
				var c := at + v.y * plan.width + v.x
				if far[c] >= 0 and (far[at] < 0 or far[c] < far[at]) and (next == at or far[c] < far[next]):
					next = c
			var to := Vector2(next % plan.width, next / plan.width) * 2.0 + Vector2.ONE
			while up() and rig.s.t < until and not toward(to):
				pass
			if next == at:
				rig.walks.erase(id)
				return up() and at == cell
		return false

## One opens the lowest valve and really walks off, over moss, to the next pipe. The Groundskeeper comes to where the
## whistle was, as it must, finds nobody and takes nobody.
func test_one_opens_and_walks_off(t: T) -> void:
	var closest := INF
	for i in (4 if t.quick else 30):
		var rig := Rig.new("pz3-%d" % i, ["a"], {}, true)
		if _records(rig.s).is_empty():
			continue
		var who := Walker.new(rig, "a")
		var low := rig.pipe(1)
		who.body = _before_pipe(rig.rec(), low, 0.96)[0]
		rig.at["a"] = _before_pipe(rig.rec(), low, 0.96)
		rig.tick(2)
		rig.hold("a", low)
		t.eq(rig.state(), &"one", "pz3-%d: opened" % i)
		var began := rig.s.t
		who.go(int(rig.rec()["n"][rig.pipe(2)]) / 4, 30.0)
		rig.tick(maxi(0, _ticks(30.0 - (rig.s.t - began))))
		t.eq([rig.of("keeperArrived").size() >= 1, rig.of("keeperSnatch").size(), who.up()], [true, 0, true], "pz3-%d: it came, and took nobody" % i)
		if not rig.of("keeperArrived").is_empty():
			closest = minf(closest, float(rig.of("keeperArrived")[0]["t"]) - began)
	t.note("the quickest it was there: %.1f s after the whistle" % closest)

## Alone with it awake, from the lift, all on foot and on moss: each tap tried, the three opened, the chest emptied.
func test_alone_with_it_awake(t: T) -> void:
	var times: Array[float] = []
	var came := 0
	for i in (3 if t.quick else 20):
		var rig := Rig.new("pz3-%d" % i, ["a"], {}, true)
		if _records(rig.s).is_empty():
			continue
		var who := Walker.new(rig, "a")
		rig.tick(2)
		var heard := {}
		var ok := true
		for j in 3:
			ok = ok and who.go(int(rig.rec()["n"][j]) / 4)
			rig.at["a"][1] = _before_pipe(rig.rec(), j)[1]
			rig.events = rig.events.filter(func(e: Dictionary) -> bool: return e["type"] != "dangerCue")
			rig.tap("a", j)
			if not rig.cues().is_empty():
				heard[rig.cues()[0]] = j
		t.check(ok and heard.size() == 3, "pz3-%d: all three tried on foot (%s)" % [i, str(heard)])
		for note: String in ["low", "middle", "high"]:
			if not heard.has(note):
				continue
			ok = ok and who.go(int(rig.rec()["n"][heard[note]]) / 4)
			rig.at["a"][1] = _before_pipe(rig.rec(), heard[note])[1]
			rig.hold("a", heard[note])
		t.eq(rig.state(), &"free", "pz3-%d: all three opened on foot" % i)
		ok = ok and who.go(Pipes.front_cell(rig.s.plan, rig.rec()))
		var before: Array = _at_chest(rig)
		for _k in 60:
			if not who.up() or who.toward(Vector2(before[0].x, before[0].z)):
				break
		rig.walks.erase("a")
		rig.at["a"][1] = before[1]
		rig.tap("a", Pipes.LID)
		rig.tick(_ticks(Pipes.OPEN))
		rig.tap("a", Pipes.ENVELOPE)
		rig.tap("a", Pipes.GIFT)
		came += rig.of("keeperArrived").size()
		t.eq([ok, rig.state(), int(rig.rec()["n"][4]), who.up(), rig.of("keeperSnatch").size()], [true, &"open", 3, true, 0], "pz3-%d: both finds, and never taken (%.0f s, %.0f of them waiting)" % [i, rig.s.t, who.waited])
		times.append(rig.s.t)
	t.check(came > 0, "(it came %d times)" % came)
	times.sort()
	if not times.is_empty():
		t.note("alone, on moss, with it awake: %.0f s at the quickest, %.0f in the middle, %.0f at the longest" % [times[0], times[times.size() / 2], times[-1]])

static func _at_chest(rig: Rig) -> Array:
	return Lock._before(rig.rec(), 1.0)
