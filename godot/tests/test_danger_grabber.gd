# DG7, the ceiling grabber (sim/dangers/grabber.gd; client/dangers/grabber_view.gd). A lamp over the middle of a room
# on the Clinic, the Annex and the Reactor's turbine hall that hooks a player who walks into its pool of light and
# hangs them for a crewmate to cut down. Checked here:
#   off means nothing changes; the same seed places the same lamps; its hum is heard a second and more before it can
#   take anyone; a way round it always exists; creeping through passes; standing in the pool wakes it; walking and
#   sprinting through are taken; the bait; it never takes the last player standing; the cut down; nobody coming; the
#   resident's run unchanged when nobody walks under it; the kick; every number a live setting.
extends RefCounted

const T = preload("res://tests/t.gd")
const Plans = preload("res://tests/plans.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Bot = preload("res://sim/bot.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const Grabber = preload("res://sim/dangers/grabber.gd")
const Settings = preload("res://sim/settings.gd")

const DT := 0.05
const CREEP := 1.2
const WALK := 3.0
const SPRINT := 5.0
const PLACES: Array[StringName] = [&"clinic", &"annex", &"reactor"]

static func _rules(kinds: Array, place: StringName = &"clinic") -> HostRules:
	# The down rule on (as in the game's rooms), the dangers asked for by name (the last parameter's field).
	# The Reactor is a place only from local floor 7 with the late floors and the Reactor's own place on; on floor 1
	# a deck of [reactor] deals a Clinic. So the Reactor's runs are floor 7 with both on (asserted in _run).
	var reactor := place == &"reactor"
	var r := HostRules.new(true, 7 if reactor else 1, [place], false, false, true)
	if reactor:
		r.late_floors = true
		r.reactor_place = true
	r.dangers = Dangers.resolve(kinds)
	return r

## A run on `place` with the grabber on (or `kinds`), stepped two ticks with nobody moving: [rules, state].
static func _run(seed: String, ids: Array[String] = ["a", "b"], tuning: Dictionary = {}, place: StringName = &"clinic", kinds: Array = ["grabber"]) -> Array:
	var r := _rules(kinds, place)
	var s := r.prepare(Run.create_run(seed, ids, [place]))
	if not tuning.is_empty():
		s = Run.with_tuning(s, tuning)
	for _k in 2:
		s = r.step(s, _inputs(s, {}), DT).state
	return [r, s]

static func _inputs(s: Run.RunState, bodies: Dictionary, gait: StringName = &"walk", use: Dictionary = {}) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	for p in s.players:
		var b: Move.Body = bodies.get(p.id, p.body)
		var i := Run.PlayerInput.make(p.id, b, 1.65, 0.0, 0.0, 90.0, 70.0)
		i.gait = gait
		i.use = bool(use.get(p.id, false))
		out.append(i)
	return out

static func _lamps(s: Run.RunState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers == null:
		return out
	for r in (s.dangers as Dangers.DangerFloor).records:
		if r["kind"] == &"grabber":
			out.append(r)
	return out

static func _lamp(s: Run.RunState, i := 0) -> Dictionary:
	var l := _lamps(s)
	return l[i] if l.size() > i else {}

static func _player(s: Run.RunState, id: String) -> Run.RunPlayer:
	for p in s.players:
		if p.id == id:
			return p
	return null

## The first seed from `base-0`, `base-1`, ... whose floor has a lamp (and `want` of them).
static func _seed_with_lamp(base: String, place: StringName = &"clinic", want := 1, tuning: Dictionary = {}) -> String:
	for i in 60:
		var seed := "%s-%d" % [base, i]
		var s: Run.RunState = _run(seed, ["a", "b"], tuning, place)[1]
		if _lamps(s).size() >= want:
			return seed
	return ""

## Steps `secs` with `moves[id]` = Callable(t_since_start) -> Move.Body (or absent: stand where they are). Returns
## [events, state]. `gait` and `use` per player id.
static func _play(r: HostRules, s0: Run.RunState, secs: float, moves: Dictionary, gaits: Dictionary = {}, use: Dictionary = {}) -> Array:
	var s := s0
	var evs: Array[Dictionary] = []
	var t0 := s.t
	for _k in roundi(secs / DT):
		var bodies := {}
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			var b: Move.Body = p.body
			if moves.has(p.id) and p.status == &"ok":
				b = (moves[p.id] as Callable).call(s.t - t0)
			var i := Run.PlayerInput.make(p.id, b, 1.65, 0.0, 0.0, 90.0, 70.0)
			i.gait = StringName(gaits.get(p.id, &"walk"))
			i.use = bool(use.get(p.id, false))
			ins.append(i)
		var res := r.step(s, ins, DT)
		s = res.state
		for e in res.events:
			evs.append(e)
	return [evs, s]

## A straight line through the lamp's point along x: from `from` metres before it to `to` metres past it at `speed`.
static func _line(lamp: Dictionary, from: float, to: float, speed: float, z_off := 0.0) -> Callable:
	return func(t: float) -> Move.Body:
		var x := minf(float(lamp["x"]) - from + speed * t, float(lamp["x"]) + to)
		return Move.Body.make(x, float(lamp["z"]) + z_off, int(lamp["level"]), float(lamp["y"]))

## Stand still at `d` metres from the lamp's point.
static func _at(lamp: Dictionary, d: float, dz := 0.0) -> Callable:
	return func(_t: float) -> Move.Body:
		return Move.Body.make(float(lamp["x"]) + d, float(lamp["z"]) + dz, int(lamp["level"]), float(lamp["y"]))

static func _first(evs: Array, type: String, key := "", value := "") -> Dictionary:
	for e: Dictionary in evs:
		if str(e.get("type", "")) == type and (key == "" or str(e.get(key, "")) == value):
			return e
	return {}

static func _count(evs: Array, type: String, key := "", value := "") -> int:
	var n := 0
	for e: Dictionary in evs:
		if str(e.get("type", "")) == type and (key == "" or str(e.get(key, "")) == value):
			n += 1
	return n

# ---------------------------------------------------------------------------------------------------------------

func test_off_means_nothing(t: T) -> void:
	var off: Run.RunState = _run("dg7-off", ["a", "b"], {}, &"clinic", [])[1]
	t.check(off.dangers == null, "with no kinds the run has no dangers at all")
	var other: Run.RunState = _run("dg7-off", ["a", "b"], {}, &"clinic", ["test_tile"])[1]
	t.check(_lamps(other).is_empty(), "with another kind on and the grabber not enabled, no lamp is placed")
	# SHIP-ON (owner, 30 Nov): the data file now enables it; the runs above and below are still the kind switched off.
	t.check(Dangers.data_enabled().has(&"grabber"), "the data file enables it for the game's rooms")
	t.eq(Dangers.info(&"grabber").get("places", []), ["clinic", "annex", "reactor"], "its places: the Clinic, the Annex, the Reactor")
	t.check(bool(Dangers.info(&"grabber").get("active", false)), "it is an active kind")
	# A run whose lamp nobody comes near is the run without it, tick for tick (players, resident, events).
	var secs := 20.0 if t.quick else 45.0
	for seed: String in ["dg7-quiet-1", "dg7-quiet-2"]:
		var a := _bot_run(seed, [], secs)
		var b := _bot_run(seed, ["grabber"], secs)
		var first := -1
		for k in a.size():
			if a[k] != b[k]:
				first = k
				break
		t.check(first < 0, "%s: identical with a lamp nobody walks under (first difference at tick %d)" % [seed, first])

## Every place's runs in this file are on that place (the Reactor is a turbine hall at floor 7, never a Clinic dealt
## in its stead), so the place loops below test the floor they name.
func test_each_place_is_that_place(t: T) -> void:
	for place in PLACES:
		for i in (3 if place != &"reactor" else (12 if t.quick else 60)):
			var s: Run.RunState = _run("dg7-place-%s-%d" % [place, i], ["a", "b"], {}, place)[1]
			t.eq(s.plan.place if s.plan != null else &"none", place, "%s run %d is dealt %s" % [place, i, place])
			if place == &"reactor":
				t.check(s.plan != null and s.plan.station.has("hall"), "the Reactor run %d has its turbine hall" % i)
				var l := _lamp(s)
				if not l.is_empty():
					var room := Floor.room_id_at(s.plan, int(l["level"]), int(floor(float(l["x"]) / s.plan.cell_size)), int(floor(float(l["z"]) / s.plan.cell_size)))
					t.eq(room, int((s.plan.station.get("rooms", {}) as Dictionary).get("hall", -2)), "the Reactor's lamp %d hangs in the hall" % i)
					var nearest := INF
					for d: Dictionary in s.plan.station.get("bodies", []):
						nearest = minf(nearest, Vector2((d["at"] as Vector3).x - float(l["x"]), (d["at"] as Vector3).z - float(l["z"])).length())
					t.check(nearest >= Grabber.BODY_CLEAR - 1e-6, "the Reactor's lamp %d hangs clear of where the four lie (%.2f m)" % [i, nearest])

## Creeping bots (the base's quiet run); a bot that came near a lamp would show up as a difference.
static func _bot_run(seed: String, kinds: Array, secs: float) -> PackedStringArray:
	var ids: Array[String] = ["a", "b"]
	var rules := HostRules.new(true, 1, Places.FULL, false, false, true)
	rules.dangers = Dangers.resolve(kinds)
	var s := rules.prepare(Run.create_run(seed, ids, Places.FULL))
	var bots: Array = []
	for n in ids.size():
		bots.append(Bot.create_bot(s.plan, ids[n], "%s:bots" % seed, 0.3 + 0.3 * n))
	var out := PackedStringArray()
	for _k in roundi(secs / DT):
		var ins: Array[Run.PlayerInput] = []
		for n in ids.size():
			var p := s.players[n]
			var b: Bot.Bot = bots[n]
			if p.status == &"ok":
				Bot.step_bot(s.plan, b, DT, s.orderly.body)
				var i := Run.PlayerInput.make(p.id, b.body, 1.65, b.yaw, b.pitch, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG)
				i.gait = &"creep"
				ins.append(i)
		var r := rules.step(s, ins, DT)
		s = r.state
		var parts: Array[String] = ["%.3f %s %d" % [s.t, s.phase, s.depth]]
		for e in r.events:
			var ty := str(e.get("type", ""))
			if not ty.begins_with("danger"):
				parts.append("%s@%.3f:%s" % [ty, float(e.get("t", -1.0)), str(e.get("playerId", ""))])
		for p in s.players:
			parts.append("%s %s %.4f,%.4f,%d" % [p.id, p.status, p.body.x, p.body.z, p.body.level])
		if s.orderly != null:
			parts.append("o %.4f,%.4f %s" % [s.orderly.body.x, s.orderly.body.z, str(s.orderly.mode)])
		out.append(" | ".join(parts))
	return out

func test_same_seed_same_lamps(t: T) -> void:
	for place in PLACES:
		var seed := _seed_with_lamp("dg7-seed-" + String(place), place)
		if not t.check(seed != "", "%s: some floor has a lamp" % place):
			continue
		var a := _lamp(_run(seed, ["a", "b"], {}, place)[1])
		var b := _lamp(_run(seed, ["a", "b"], {}, place)[1])
		t.eq([a["x"], a["z"], a["level"], a["state"]], [b["x"], b["z"], b["level"], b["state"]], "%s: the same seed hangs the same lamp, armed" % place)
		t.eq(StringName(a["state"]), &"armed", "%s: it starts armed" % place)
	# A fresh process: the places recorded from this file's own first run (they must never move).
	var seed := "dg7-fixed-0"
	var l := _lamp(_run(seed)[1])
	t.check(not l.is_empty(), "the fixed seed has a lamp")
	if not l.is_empty():
		t.eq("%.2f,%.2f,%d" % [float(l["x"]), float(l["z"]), int(l["level"])], FIXED_CLINIC, "the fixed seed's lamp is where it always was")

## Recorded once from this file (a fresh process every run of the suite); changing placement moves it.
const FIXED_CLINIC := "39.00,27.00,0"

## Every floor of `n` seeds per place with a lamp: [plan, lamp, state].
static func _floors(t: T, place: StringName, n: int) -> Array:
	var out: Array = []
	for i in n:
		var s: Run.RunState = _run("dg7-floors-%s-%d" % [place, i], ["a", "b"], {}, place)[1]
		var l := _lamp(s)
		if not l.is_empty():
			out.append([s.plan, l, s])
	return out

func test_heard_first_and_far_from_the_lift(t: T) -> void:
	var n := 30 if t.quick else 120
	for place in Plans.places(PLACES):
		var floors := _floors(t, place, n)
		t.note("%s: %d of %d floors have a lamp" % [place, floors.size(), n])
		t.check(floors.size() * 4 >= n, "%s: at least a quarter of floors get a lamp (%d of %d)" % [place, floors.size(), n])
		var worst := INF
		for f: Array in floors:
			var plan: Floor.FloorPlan = f[0]
			var l: Dictionary = f[1]
			var lamp_cell := Floor.Pos.make(int(l["level"]), int(floor(float(l["x"]) / plan.cell_size)), int(floor(float(l["z"]) / plan.cell_size)))
			var steps := Floor.distances_from(plan, plan.landing)[Floor.pos_index(plan, lamp_cell)]
			t.check(steps >= Grabber.MIN_STEPS, "%s %s: the lamp is %d cells' walk from the landing" % [place, plan.seed, steps])
			var gap := _hum_lead(plan, l, SPRINT)
			worst = minf(worst, gap)
			t.check(gap >= 1.0, "%s %s: a sprinter from the lift hears it %.2f s before its pool" % [place, plan.seed, gap])
		t.note("%s: the shortest lead from first hearing to the pool at a sprint, %.2f s" % [place, worst])

## Sprinting the shortest walk from the landing to the lamp's cell: seconds from first within hum reach (straight-line,
## from the bulb) to first within the pool (flat).
static func _hum_lead(plan: Floor.FloorPlan, l: Dictionary, speed: float, hum := Grabber.HUM_R, trigger := Grabber.TRIGGER_R) -> float:
	var goal := Floor.Pos.make(int(l["level"]), int(floor(float(l["x"]) / plan.cell_size)), int(floor(float(l["z"]) / plan.cell_size)))
	var path := Floor.find_path(plan, plan.landing, goal)
	if path.is_empty():
		return INF
	var bulb := Vector3(float(l["x"]), float(l["y"]) + 2.6, float(l["z"]))
	var pts: Array[Vector3] = []
	for c in path:
		var b := Move.body_at_cell(plan, c)
		pts.append(Vector3(b.x, b.y + 1.65, b.z))
	pts[-1] = Vector3(float(l["x"]), float(l["y"]) + 1.65, float(l["z"]))
	var heard := -1.0
	var tt := 0.0
	var step := 0.02
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var len := a.distance_to(b)
		var k := 0.0
		while k <= len:
			var p := a.lerp(b, k / maxf(len, 1e-6))
			if heard < 0.0 and p.distance_to(bulb) < hum:
				heard = tt
			var same := absf(p.y - (float(l["y"]) + 1.65)) < 0.5
			if same and Vector2(p.x - bulb.x, p.z - bulb.z).length() < trigger:
				return tt - heard if heard >= 0.0 else 0.0
			k += step * speed
			tt += step
	return INF

func test_a_way_round_always(t: T) -> void:
	var n := 30 if t.quick else 120
	for place in Plans.places(PLACES):
		for f: Array in _floors(t, place, n):
			var plan: Floor.FloorPlan = f[0]
			var l: Dictionary = f[1]
			var cell := Floor.Pos.make(int(l["level"]), int(floor(float(l["x"]) / plan.cell_size)), int(floor(float(l["z"]) / plan.cell_size)))
			var before := _reach(plan, null)
			var after := _reach(plan, cell)
			var lost := 0
			for i in before.size():
				if before[i] and not after[i] and i != Floor.pos_index(plan, cell):
					lost += 1
			t.check(lost == 0, "%s %s: with the lamp's cell walled off, %d cells can no longer be reached from the lift" % [place, plan.seed, lost])
			# The pool lies inside its cell: a body in any neighbouring cell is never in it.
			var cs := float(plan.cell_size)
			var cx := (cell.x + 0.5) * cs
			var cz := (cell.y + 0.5) * cs
			t.check(absf(float(l["x"]) - cx) < 1e-6 and absf(float(l["z"]) - cz) < 1e-6 and Grabber.TRIGGER_R <= cs * 0.5 + 1e-6,
				"%s %s: the pool is centred in one cell and no wider than it" % [place, plan.seed])
			# Walking round it in the next ring of cells is always open: all eight are floor of its own room.
			var room := Floor.room_id_at(plan, cell.level, cell.x, cell.y)
			var ring := Floor.cell_at(plan, cell.level, cell.x, cell.y) == Floor.ROOM and room >= 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					ring = ring and Floor.cell_at(plan, cell.level, cell.x + dx, cell.y + dy) == Floor.ROOM and Floor.room_id_at(plan, cell.level, cell.x + dx, cell.y + dy) == room
			t.check(ring, "%s %s: its cell and its eight neighbours are floor of one room" % [place, plan.seed])
			if plan.place == &"reactor":
				t.check(cell.x != plan.landing.x, "the Reactor %s: never on the hall's centre line (the lift-to-rotor sight)" % plan.seed)

## Which cells are reachable from the landing, with `wall` (a cell) taken out of the walk.
static func _reach(plan: Floor.FloorPlan, wall: Floor.Pos) -> Array[bool]:
	var total := plan.width * plan.height * 2
	var seen: Array[bool] = []
	seen.resize(total)
	seen.fill(false)
	var skip := Floor.pos_index(plan, wall) if wall != null else -1
	var queue: Array[Floor.Pos] = [plan.landing]
	seen[Floor.pos_index(plan, plan.landing)] = true
	while not queue.is_empty():
		var p: Floor.Pos = queue.pop_back()
		for q in Floor.neighbours(plan, p):
			var i := Floor.pos_index(plan, q)
			if i == skip or seen[i]:
				continue
			seen[i] = true
			queue.append(q)
	return seen

func test_creep_through_passes(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed)
	var s: Run.RunState = rs[1]
	var l := _lamp(s)
	var out := _play(rs[0], s, 4.0, {"a": _line(l, 2.0, 2.0, CREEP)}, {"a": &"creep"})
	t.eq(_count(out[0], "dangerCue"), 0, "creeping straight across the middle of the pool wakes nothing")
	t.eq(StringName(_lamp(out[1])["state"]), &"armed", "it stays armed")
	t.eq(_player(out[1], "a").status, &"ok", "the creeper is on their feet")

func test_standing_in_it_wakes_it(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed)
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 2.5, {"a": _at(l, 0.3), "b": _at(l, 5.0)}, {"a": &"creep"})
	t.eq(StringName(_lamp(out[1])["state"]), &"armed", "standing in the pool 2.5 s: still armed")
	out = _play(rs[0], out[1], 1.5, {"a": _at(l, 0.3), "b": _at(l, 5.0)}, {"a": &"creep"})
	var whirr := _first(out[0], "dangerCue", "cue", "whirr")
	t.check(not whirr.is_empty(), "standing there past 3 s wakes it (the whirr)")
	t.eq(_player(out[1], "a").status, &"down", "and it takes them")
	t.check((out[1].dangers as Dangers.DangerFloor).pins.has("a"), "hung on its pin")

func test_walk_and_sprint_through_are_taken(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	for g: Array in [[&"walk", WALK], [&"sprint", SPRINT]]:
		var rs := _run(seed)
		var l := _lamp(rs[1])
		var out := _play(rs[0], rs[1], 3.0, {"a": _line(l, 2.0, 6.0, float(g[1])), "b": _at(l, 5.0)}, {"a": g[0]})
		var evs: Array = out[0]
		var whirr := _first(evs, "dangerCue", "cue", "whirr")
		var pinned := _first(evs, "dangerPinned", "playerId", "a")
		t.check(not whirr.is_empty() and not pinned.is_empty(), "%s through the pool: woken and taken" % g[0])
		if not whirr.is_empty() and not pinned.is_empty():
			t.check(float(pinned["t"]) - float(whirr["t"]) >= Grabber.TELL - 1e-6, "%s: the whirr comes %.2f s before the lunge" % [g[0], float(pinned["t"]) - float(whirr["t"])])
			t.check(not _first(evs, "dangerCue", "cue", "clasp").is_empty(), "%s: the clasp" % g[0])
		var a := _player(out[1], "a")
		t.eq(a.status, &"down", "%s: down" % g[0])
		t.check(absf(a.body.x - float(l["x"])) < 1e-6 and absf(a.body.y - (float(l["y"]) + Grabber.HANG_FEET)) < 1e-6, "%s: held under the lamp, feet %.2f m up" % [g[0], a.body.y - float(l["y"])])
		t.eq(StringName(_lamp(out[1])["state"]), &"holding", "%s: the lamp holds" % g[0])
		var d := _first(evs, "downed", "playerId", "a")
		t.eq(str(d.get("by", "")), "danger", "%s: down by the run's own rule, by a danger" % g[0])

## a steps from 1.5 m off just into the pool's edge (0.9 m off) at a walk and backs straight out to 4 m.
static func _bait(l: Dictionary) -> Callable:
	return func(tt: float) -> Move.Body:
		var d := 1.5 - WALK * tt if tt < 0.2 else minf(4.0, 0.9 + WALK * (tt - 0.2))
		return Move.Body.make(float(l["x"]) + d, float(l["z"]), int(l["level"]), float(l["y"]))

func test_the_bait(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed)
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 1.5, {"a": _bait(l)}, {"a": &"walk"})
	t.check(not _first(out[0], "dangerCue", "cue", "whirr").is_empty(), "stepping in wakes it")
	t.check(not _first(out[0], "dangerCue", "cue", "whoosh").is_empty(), "backing straight out: it lunges at nothing")
	t.eq(_player(out[1], "a").status, &"ok", "the baiter is on their feet")
	t.eq(StringName(_lamp(out[1])["state"]), &"spent", "and it is spent")
	# Inside the rearm time a second player walks straight through and is safe.
	var out2 := _play(rs[0], out[1], 3.0, {"b": _line(l, 2.5, 4.0, WALK)}, {"b": &"walk"})
	t.eq(_player(out2[1], "b").status, &"ok", "a walker crossing while it is spent is safe")
	t.eq(_count(out2[0], "dangerCue", "cue", "whirr"), 0, "it does not wake while spent")
	# After the rearm time it is armed again.
	var out3 := _play(rs[0], out2[1], Grabber.REARM, {}, {})
	t.eq(StringName(_lamp(out3[1])["state"]), &"armed", "armed again after the rearm time")

func test_never_the_last_one_standing(t: T) -> void:
	# Alone: it misses on purpose: a flash, a clang and a noise, and nobody is taken.
	var seed := _seed_with_lamp("dg7-solo")
	var rs := _run(seed, ["a"] as Array[String])
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 3.0, {"a": _line(l, 2.0, 0.0, WALK)}, {"a": &"walk"})
	var evs: Array = out[0]
	t.eq(_player(out[1], "a").status, &"ok", "a lone walker is never hung")
	t.check(_first(evs, "dangerPinned").is_empty(), "no pin")
	t.check(not _first(evs, "dangerBlind", "playerId", "a").is_empty(), "the flash")
	t.check(not _first(evs, "dangerCue", "cue", "clang").is_empty(), "the clang")
	var noise := _first(evs, "dangerNoise", "by", "a")
	t.check(not noise.is_empty() and float(noise["loud"]) >= Grabber.MISS_LOUD - 1e-6, "a loud noise blamed on them")
	t.eq(StringName(_lamp(out[1])["state"]), &"spent", "spent")
	# Two lamps, two players: one hung on the first, the other walks into the second and is the last up.
	var tun := {&"danger.grabber.count": 2.0}
	var seed2 := _seed_with_lamp("dg7-pair", &"clinic", 2, tun)
	if not t.check(seed2 != "", "some floor has two lamps when two are asked for"):
		return
	var rs2 := _run(seed2, ["a", "b"], tun)
	var l0 := _lamp(rs2[1], 0)
	var l1 := _lamp(rs2[1], 1)
	var o1 := _play(rs2[0], rs2[1], 2.5, {"b": _line(l0, 2.0, 0.0, WALK), "a": _at(l1, 6.0)}, {"b": &"walk"})
	t.eq(_player(o1[1], "b").status, &"down", "b is hung on the first lamp")
	var o2 := _play(rs2[0], o1[1], 2.5, {"a": _line(l1, 2.0, 0.0, WALK)}, {"a": &"walk"})
	t.eq(_player(o2[1], "a").status, &"ok", "a, the last one standing, is never taken by the second")
	t.check(not _first(o2[0], "dangerCue", "cue", "clang").is_empty(), "it misses with a clang")
	t.check(not _first(o2[0], "dangerBlind", "playerId", "a").is_empty(), "and a flash")

static func _hang_b(seed: String) -> Array:
	var rs := _run(seed)
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 2.5, {"b": _line(l, 2.0, 0.0, WALK), "a": _at(l, 5.0)}, {"b": &"walk"})
	return [rs[0], out[1], l]

func test_cut_down(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var h := _hang_b(seed)
	var r: HostRules = h[0]
	var s: Run.RunState = h[1]
	var l: Dictionary = h[2]
	if not t.eq(_player(s, "b").status, &"down", "b hung"):
		return
	# a comes under them and holds F for the heal's time.
	var out := _play(r, s, Run.HEAL_TIME + 0.6, {"a": _at(l, 0.6)}, {}, {"a": true})
	var evs: Array = out[0]
	t.check(not _first(evs, "healStart", "target", "b").is_empty(), "holding F under them is the run's own heal")
	t.check(not _first(evs, "healed", "playerId", "b").is_empty(), "cut down")
	var b := _player(out[1], "b")
	t.eq(b.status, &"ok", "back on their feet")
	t.check(absf(b.body.y - float(l["y"])) < 1e-6 and absf(b.body.x - float(l["x"])) < 1e-6, "standing on the floor under the lamp")
	t.eq(StringName(_lamp(out[1])["state"]), &"dead", "the lamp is dead")
	var snap := _first(evs, "dangerCue", "cue", "snap")
	t.check(not snap.is_empty(), "the snap and crash")
	var noise := {}
	for e: Dictionary in evs:
		if str(e["type"]) == "dangerNoise" and str(e.get("by", "")) == "a":
			noise = e
	t.check(not noise.is_empty() and float(noise["loud"]) >= Grabber.CUT_LOUD - 1e-6, "a 12 m noise blamed on the cutter")
	# Dead stays dead: walking under it now is safe.
	var out2 := _play(r, out[1], 3.0, {"a": _line(l, 3.0, 3.0, WALK)}, {"a": &"walk"})
	t.eq(_count(out2[0], "dangerCue", "cue", "whirr"), 0, "a dead lamp never wakes again")

func test_nobody_comes(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var h := _hang_b(seed)
	var r: HostRules = h[0]
	var s: Run.RunState = h[1]
	var l: Dictionary = h[2]
	var out := _play(r, s, Run.down_time(s) + 0.5, {}, {})
	var evs: Array = out[0]
	t.check(not _first(evs, "out", "playerId", "b").is_empty(), "out when the down timer ends")
	t.check(not _first(evs, "dangerCue", "cue", "let_go").is_empty(), "it lets go")
	t.eq(_player(out[1], "b").status, &"out", "b is out")
	t.eq(_player(out[1], "a").status, &"ok", "a, still up, means no wipe")
	t.check(out[1].phase != &"ended", "the run goes on")
	var spot := {}
	for sp: Dictionary in out[1].spots:
		if str(sp["playerId"]) == "b":
			spot = sp
	t.check(not spot.is_empty() and absf(float(spot["x"]) - Run._cm(float(l["x"]))) <= 1.0 and absf(float(spot["y"]) - Run._cm(float(l["y"]))) <= 1.0,
		"the red spot is on the floor under the lamp (%s)" % str(spot))
	t.eq(StringName(_lamp(out[1])["state"]), &"spent", "spent")
	var out2 := _play(r, out[1], Grabber.REARM + 0.2, {}, {})
	t.eq(StringName(_lamp(out2[1])["state"]), &"armed", "armed again after the rearm time")

func test_kick(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var h := _hang_b(seed)
	var out := _play(h[0], h[1], 4.0, {}, {}, {"b": true})
	var kicks := []
	for e: Dictionary in out[0]:
		if str(e["type"]) == "dangerCue" and str(e.get("cue", "")) == "kick":
			kicks.append(float(e["t"]))
	t.eq(kicks.size(), 3, "holding F for 4 s: three kicks")
	if kicks.size() >= 2:
		t.check(absf(kicks[1] - kicks[0] - Grabber.KICK_GAP) < DT + 1e-6, "%.2f s apart" % (kicks[1] - kicks[0]))
	t.eq(_count(out[0], "dangerNoise", "by", "b"), 0, "a kick is a rattle the crew hears, never a noise the resident hears")
	t.eq(_player(out[1], "b").status, &"down", "kicking frees nobody")
	var pr: Array = (out[1].dangers as Dangers.DangerFloor).prompts
	t.check(pr.size() == 1 and str(pr[0][1]) == Grabber.KICKING_PROMPT and float(pr[0][2]) < 0.0, "F held: their own line says KICKING (%s)" % str(pr))
	var rest := _play(h[0], out[1], 0.2, {}, {}, {})
	var pr2: Array = (rest[1].dangers as Dangers.DangerFloor).prompts
	t.check(pr2.size() == 1 and str(pr2[0][1]) == Grabber.KICK_PROMPT, "F let go: it says how to kick (%s)" % str(pr2))
	# Once a crewmate starts cutting there is no kick line at all.
	var l: Dictionary = h[2]
	var cut := _play(h[0], rest[1], 1.0, {"a": _at(l, 0.6)}, {}, {"a": true, "b": true})
	t.check(not _first(cut[0], "healStart", "target", "b").is_empty(), "a starts cutting")
	t.eq(((cut[1] as Run.RunState).dangers as Dangers.DangerFloor).prompts.size(), 0, "while the cut goes on, no kick line")

## b walks into the lamp's pool on `place` from 2 m before it and is hung, a standing 5 m off: [rules, state, lamp, events].
static func _hang_b_on(seed: String, place: StringName) -> Array:
	var rs := _run(seed, ["a", "b"], {}, place)
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 2.5, {"b": _line(l, 2.0, 0.0, WALK), "a": _at(l, 5.0)}, {"b": &"walk"})
	return [rs[0], out[1], l, out[0]]

func test_no_kick_while_a_crewmate_cuts(t: T) -> void:
	# The kick is a call for help: once a crewmate is cutting, holding F makes no noise (it would only draw the floor's
	# resident onto the cutter, as the Reactor's four come to a noise). On every place, the cut still works.
	for place in PLACES:
		var seed := _seed_with_lamp("dg7-cutkick-" + String(place), place)
		if not t.check(seed != "", "%s: a floor with a lamp" % place):
			continue
		var h := _hang_b_on(seed, place)
		var l: Dictionary = h[2]
		if not t.eq(_player(h[1], "b").status, &"down", "%s: b hung" % place):
			continue
		# b kicks alone for a second: heard.
		var o := _play(h[0], h[1], 1.0, {}, {}, {"b": true})
		t.check(_count(o[0], "dangerCue", "cue", "kick") >= 1, "%s: kicking alone is heard" % place)
		# a comes under b and cuts while b keeps holding F.
		o = _play(h[0], o[1], Run.HEAL_TIME + 0.6, {"a": _at(l, 0.6)}, {}, {"a": true, "b": true})
		var start := _first(o[0], "healStart", "target", "b")
		t.check(not start.is_empty(), "%s: a starts cutting" % place)
		var late := 0
		for e: Dictionary in o[0]:
			if str(e["type"]) == "dangerCue" and str(e.get("cue", "")) == "kick" and not start.is_empty() and float(e["t"]) >= float(start["t"]) - 1e-6:
				late += 1
		t.eq(late, 0, "%s: no kick once the cut has begun" % place)
		t.eq(_player(o[1], "b").status, &"ok", "%s: cut down" % place)

const StationRules = preload("res://sim/station_floor.gd")

static func _walkable(plan: Floor.FloorPlan, level: int, q: Vector2) -> bool:
	var k := Floor.cell_at(plan, level, int(floor(q.x / plan.cell_size)), int(floor(q.y / plan.cell_size)))
	return k == Floor.ROOM or k == Floor.CORRIDOR

## One Reactor rescue: b walks into the lamp and is hung, holding F (kicking) from then on; one of the four is awake
## `d` m off beyond the lamp; a creeps in from 5 m on the other side, holds F under b, then both creep away.
## Returns "skip", "saved" (cut down, nobody caught) or "lost".
static func _reactor_rescue(seed: String, d: float) -> String:
	var rs := _run(seed, ["a", "b"], {}, &"reactor")
	var r: HostRules = rs[0]
	var s: Run.RunState = rs[1]
	var l := _lamp(s)
	if l.is_empty():
		return "skip"
	var lx := float(l["x"])
	var lz := float(l["z"])
	var lv := int(l["level"])
	var ly := float(l["y"])
	var c := Vector2(lx, lz)
	var u := Vector2.INF
	for a in 16:
		var v := Vector2(cos(a * TAU / 16.0), sin(a * TAU / 16.0))
		var ok := true
		for k in 13:
			ok = ok and _walkable(s.plan, lv, c + v * (0.5 * k)) and _walkable(s.plan, lv, c - v * (0.5 * k))
		if ok:
			u = v
			break
	if u == Vector2.INF:
		return "skip"
	var b_in := func(tt: float) -> Move.Body:
		var q := c - u * maxf(0.0, 2.0 - WALK * tt)
		return Move.Body.make(q.x, q.y, lv, ly)
	var a_wait := c - u * 5.0
	var o := _play(r, s, 1.5, {"b": b_in, "a": func(_t: float) -> Move.Body: return Move.Body.make(a_wait.x, a_wait.y, lv, ly)}, {"b": &"walk", "a": &"creep"})
	s = o[1]
	if _player(s, "b").status != &"down":
		return "skip"
	# One of the four awake d m beyond the lamp, the power cut, the others asleep for good.
	var st: StationRules.StationFloor = (s.station as StationRules.StationFloor).copy()
	st.power = StationRules.Power.EMERGENCY
	st.hold_left = 0.0
	st.awake = 200.0
	for i in st.bodies.size():
		var bd := st.bodies[i].copy()
		if i == 0:
			var p := c + u * d
			bd.body = Move.Body.make(p.x, p.y, lv, ly)
			bd.phase = "zombie_walk"
		else:
			bd.quiet_until = 1e9
		st.bodies[i] = bd
	s.station = st
	var stand := c - u * 0.6
	var t0 := s.t
	var healed := -1.0
	for _k in roundi(14.0 / DT):
		var tt := s.t - t0
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			var body := p.body
			var use := false
			if p.id == "a" and p.status == &"ok":
				if healed < 0.0:
					var k := minf(1.0, CREEP * tt / a_wait.distance_to(stand))
					var q := a_wait.lerp(stand, k)
					body = Move.Body.make(q.x, q.y, lv, ly)
					use = k >= 1.0
				else:
					var q2 := stand - u * minf(10.0, CREEP * maxf(0.0, s.t - healed - 0.3))
					body = Move.Body.make(q2.x, q2.y, lv, ly)
			if p.id == "b":
				if p.status == &"down":
					use = true
				elif p.status == &"ok" and healed >= 0.0:
					var q3 := c - u.rotated(0.4) * minf(10.0, CREEP * maxf(0.0, s.t - healed - 0.3))
					body = Move.Body.make(q3.x, q3.y, lv, ly)
			var i := Run.PlayerInput.make(p.id, body, 1.65, 0.0, 0.0, 90.0, 70.0)
			i.gait = &"creep"
			i.use = use
			ins.append(i)
		var res := r.step(s, ins, DT)
		s = res.state
		for e: Dictionary in res.events:
			var ty := str(e.get("type", ""))
			if ty == "healed" and str(e.get("playerId", "")) == "b":
				healed = s.t
			if ty == "caught":
				return "lost"
		if healed >= 0.0 and s.t - healed > 6.0:
			break
	return "saved" if healed >= 0.0 else "lost"

func test_a_kick_never_draws_the_four_onto_the_rescuer(t: T) -> void:
	# On the Reactor the four come to a noise. The hung player kicks the whole time (as the screen invites) while a
	# friend creeps over and cuts, one of the four awake 6 m beyond the lamp: the kick is a rattle for the crew only, so
	# the friend is never caught for it.
	var want := 3 if t.quick else 6
	var tried := 0
	var saved := 0
	var i := 0
	while tried < want and i < 40:
		var res := _reactor_rescue("dg7-kickres-%d" % i, 6.0)
		i += 1
		if res == "skip":
			continue
		tried += 1
		saved += 1 if res == "saved" else 0
	t.check(tried == want, "%d Reactor rescues tried" % tried)
	t.eq(saved, tried, "kicking all the while, the friend cuts them down and nobody is caught (%d of %d)" % [saved, tried])

func test_the_take_is_where_they_stood(t: T) -> void:
	# The record carries where the hung player stood when the lamp took them, so screens draw the reel pulling them in
	# from there instead of jumping them to the pin.
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed)
	var l := _lamp(rs[1])
	var s: Run.RunState = rs[1]
	var walk := _line(l, 2.0, 3.0, WALK)
	var t0 := s.t
	var taken_at := Vector2.INF
	for _k in roundi(2.5 / DT):
		var ins := _inputs(s, {"b": walk.call(s.t - t0), "a": Move.Body.make(float(l["x"]) - 5.0, float(l["z"]), int(l["level"]), float(l["y"]))})
		s = (rs[0] as HostRules).step(s, ins, DT).state
		if taken_at == Vector2.INF and StringName(_lamp(s)["state"]) == &"holding":
			var bb: Move.Body = walk.call(s.t - DT - t0)
			taken_at = Vector2(bb.x - float(l["x"]), bb.z - float(l["z"]))
	var h := _lamp(s)
	if not t.eq(StringName(h["state"]), &"holding", "b walked in and is hung"):
		return
	var n: Array = h["n"]
	t.check(float(n[3]) > 0.3, "taken past the lamp's point at a walk: the record's offset is ahead of it (%.2f m)" % float(n[3]))
	t.check(absf(float(n[3]) - taken_at.x) < WALK * DT + 0.02 and absf(float(n[4]) - taken_at.y) < 0.02, "the offset is where b stood at the take (%.2f, %.2f against %s)" % [float(n[3]), float(n[4]), str(taken_at)])

func test_a_stay_in_the_pool_shows(t: T) -> void:
	# Standing in the pool counts toward waking it; the record says since when (n[2]), so the bulb can stutter faster
	# as the stay goes on; leaving clears it.
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed)
	var l := _lamp(rs[1])
	var t0: float = (rs[1] as Run.RunState).t
	var o := _play(rs[0], rs[1], 1.5, {"a": _at(l, 0.5)}, {"a": &"creep"})
	var n: Array = _lamp(o[1])["n"]
	t.eq(StringName(_lamp(o[1])["state"]), &"armed", "still armed after 1.5 s")
	t.check(float(n[2]) >= t0 and float(n[2]) <= t0 + 0.2, "the stay began when a stepped in (%.2f, from %.2f)" % [float(n[2]), t0])
	o = _play(rs[0], o[1], 0.5, {"a": _at(l, 4.0)}, {"a": &"creep"})
	t.eq(float(_lamp(o[1])["n"][2]), -1.0, "stepping out clears it")

func test_rearming_is_heard(t: T) -> void:
	# After a lunge at nothing the lamp is spent for danger.grabber.rearm seconds; the reel winding back up is heard at
	# the moment it re-arms, so the bait's window can be heard shutting.
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed)
	var l := _lamp(rs[1])
	# Step 0.8 m in at a walk and straight back out 3 m: it lunges at nothing.
	var bait := func(tt: float) -> Move.Body:
		var x := float(l["x"]) + 1.6 - minf(tt, 0.27) * WALK + maxf(0.0, tt - 0.27) * WALK * 2.0
		return Move.Body.make(minf(x, float(l["x"]) + 4.0), float(l["z"]), int(l["level"]), float(l["y"]))
	var o := _play(rs[0], rs[1], 2.0, {"a": bait}, {"a": &"walk"})
	if not t.eq(StringName(_lamp(o[1])["state"]), &"spent", "the bait: spent"):
		return
	var spent_t := float(_lamp(o[1])["since"])
	o = _play(rs[0], o[1], Grabber.REARM + 0.3, {}, {})
	var cue := _first(o[0], "dangerCue", "cue", "rearm")
	t.check(not cue.is_empty() and absf(float(cue["t"]) - spent_t - Grabber.REARM) <= DT + 1e-6, "the reel's wind-up is heard as it re-arms (%s)" % str(cue))
	t.eq(StringName(_lamp(o[1])["state"]), &"armed", "armed again")

func test_residents_unchanged(t: T) -> void:
	# A hung player is down to the run (so no resident counts them as watching, as any downed player).
	var seed := _seed_with_lamp("dg7-play")
	var h := _hang_b(seed)
	t.eq(_player(h[1], "b").status, &"down", "hung means down")
	t.check(not Run._is_active(_player(h[1], "b"), {}), "and not one of the run's active players (no watcher)")

func test_places_are_in_rooms_not_closets(t: T) -> void:
	var n := 20 if t.quick else 30
	for place in PLACES:
		for f: Array in _floors(t, place, n):
			var plan: Floor.FloorPlan = f[0]
			var l: Dictionary = f[1]
			var cell := Move.cell_of(plan, Grabber.point(l))
			var room := Grabber._room(plan, Floor.room_id_at(plan, cell.level, cell.x, cell.y))
			t.check(room != null and room.kind != &"closet", "%s %s: over a room, not a closet (%s)" % [place, plan.seed, room.kind if room != null else &"none"])
			t.check((f[2] as Run.RunState).dangers != null and Dangers.keep_clear_of(f[2], null).all(func(c: Dictionary) -> bool:
				return int(c["level"]) != int(l["level"]) or Vector2(float(c["x"]) - float(l["x"]), float(c["z"]) - float(l["z"])).length() >= float(c["r"]) + Grabber.REACH - 1e-6),
				"%s %s: no doorway, hide or quota thing within its reach" % [place, plan.seed])

# --- the lead's rules for an active danger, in host time ----------------------------------------------------------

const Sight = preload("res://sim/sight.gd")

## The walk from the landing to the lamp's point as a list of bodies `speed` * DT apart (one per host tick), and the
## index where the lamp's pool begins (-1 if the walk never gets there).
static func _approach(plan: Floor.FloorPlan, l: Dictionary, speed: float) -> Array:
	var goal := Floor.Pos.make(int(l["level"]), int(floor(float(l["x"]) / plan.cell_size)), int(floor(float(l["z"]) / plan.cell_size)))
	var path := Floor.find_path(plan, plan.landing, goal)
	var pts: Array[Move.Body] = []
	for c in path:
		pts.append(Move.body_at_cell(plan, c))
	if pts.is_empty():
		return [[], -1]
	pts[-1] = Grabber.point(l)
	var out: Array[Move.Body] = [pts[0]]
	var step := speed * DT
	var carry := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var len := Vector2(b.x - a.x, b.z - a.z).length()
		var k := step - carry
		while k <= len + 1e-9:
			var f := k / maxf(len, 1e-9)
			out.append(Move.Body.make(lerpf(a.x, b.x, f), lerpf(a.z, b.z, f), b.level if f > 0.5 else a.level, lerpf(a.y, b.y, f)))
			k += step
		carry = len - (k - step)
	var pool := -1
	for i in out.size():
		if _flat_to(l, out[i]) < Grabber.TRIGGER_R:
			pool = i
			break
	return [out, pool]

static func _flat_to(l: Dictionary, b: Move.Body) -> float:
	if b.level != int(l["level"]):
		return INF
	return Vector2(b.x - float(l["x"]), b.z - float(l["z"])).length()

func test_heard_first_in_host_time(t: T) -> void:
	# A crewmate sprints the shortest way from the landing straight into the pool, in the real run, tick by tick: the
	# host time they first come within the hum's reach of the bulb, against the host time of the whirr and of the take.
	var n := 4 if t.quick else 12
	for place in PLACES:
		var worst := INF
		var measured := 0
		for i in n:
			var rs := _run("dg7-host-%s-%d" % [place, i], ["a", "b"], {}, place)
			var s: Run.RunState = rs[1]
			var l := _lamp(s)
			if l.is_empty():
				continue
			var ap := _approach(s.plan, l, SPRINT)
			var pts: Array = ap[0]
			if int(ap[1]) < 0:
				continue
			var bulb := Vector3(float(l["x"]), float(l["y"]) + 2.6, float(l["z"]))
			var landing := Move.body_at_cell(s.plan, s.plan.landing)
			var heard := -1.0
			var whirr := -1.0
			var taken := -1.0
			for k in pts.size() + 30:
				var b: Move.Body = pts[mini(k, pts.size() - 1)]
				if heard < 0.0 and b.level == int(l["level"]) and Vector3(b.x, b.y + 1.65, b.z).distance_to(bulb) < Grabber.HUM_R:
					heard = s.t
				var out := _play(rs[0], s, DT, {"a": func(_t: float) -> Move.Body: return b, "b": func(_t: float) -> Move.Body: return landing}, {"a": &"sprint"})
				s = out[1]
				var w := _first(out[0], "dangerCue", "cue", "whirr")
				if whirr < 0.0 and not w.is_empty():
					whirr = float(w["t"])
				var pin := _first(out[0], "dangerPinned", "playerId", "a")
				if not pin.is_empty():
					taken = float(pin["t"])
					break
				if _player(s, "a").status != &"ok":
					break
			if whirr < 0.0 or heard < 0.0:
				continue
			measured += 1
			worst = minf(worst, whirr - heard)
			t.check(whirr - heard >= 1.0 - 1e-6, "%s %s: heard %.2f s (host time) before the whirr" % [place, s.plan.seed, whirr - heard])
			if taken >= 0.0:
				t.check(taken - heard >= 1.0 + Grabber.TELL - 1e-6, "%s %s: heard %.2f s before the take" % [place, s.plan.seed, taken - heard])
		t.note("%s: %d sprints measured in host time; the shortest lead from first heard to the whirr %.2f s" % [place, measured, worst])
		t.check(measured * 2 >= n, "%s: most floors measured (%d of %d)" % [place, measured, n])

func test_seen_from_a_distance(t: T) -> void:
	# Walking the shortest way in from the landing (the speed that wakes it at once): the shade is in plain sight (a
	# clear line from the eye to the shade) for at least 1.5 s before the pool, and the line stays clear from then on.
	var n := 30 if t.quick else 100
	for place in PLACES:
		var worst := INF
		var worst_sprint := INF
		for f: Array in _floors(t, place, n):
			var plan: Floor.FloorPlan = f[0]
			var l: Dictionary = f[1]
			var shade := Sight.Point3.make(float(l["x"]), float(l["y"]) + 2.6, float(l["z"]), int(l["level"]))
			for sp: float in [WALK, SPRINT]:
				var ap := _approach(plan, l, sp)
				var pts: Array = ap[0]
				var pool := int(ap[1])
				if pool < 0:
					continue
				var first := pool
				# Walking back from the pool: the earliest tick from which the shade is never out of sight again.
				for k in range(pool, -1, -1):
					var b: Move.Body = pts[k]
					if not Sight.has_line_of_sight(plan, Sight.eye_point(b, 1.65), shade):
						break
					first = k
				var lead := float(pool - first) * DT
				if sp == WALK:
					worst = minf(worst, lead)
					t.check(lead >= 1.5 - 1e-6, "%s %s: walking in, the shade is in sight %.2f s before its pool" % [place, plan.seed, lead])
				else:
					worst_sprint = minf(worst_sprint, lead)
		t.note("%s: in sight before the pool, the shortest lead at a walk %.2f s, at a sprint %.2f s" % [place, worst, worst_sprint])

func test_a_friend_has_a_real_window(t: T) -> void:
	# b is hung; a starts 10 m off, walks to stand under them and holds F: cut down well inside the down timer.
	var seed := _seed_with_lamp("dg7-play")
	var h := _hang_b(seed)
	var r: HostRules = h[0]
	var s: Run.RunState = h[1]
	var l: Dictionary = h[2]
	if not t.eq(_player(s, "b").status, &"down", "b hung"):
		return
	var hung_at := s.t
	var start := 10.0
	var walk_in := func(tt: float) -> Move.Body:
		var d := maxf(0.6, start - WALK * tt)
		return Move.Body.make(float(l["x"]) + d, float(l["z"]), int(l["level"]), float(l["y"]))
	var out := _play(r, s, (start - 0.6) / WALK + Run.HEAL_TIME + 0.6, {"a": walk_in}, {}, {"a": true})
	var healed := _first(out[0], "healed", "playerId", "b")
	t.check(not healed.is_empty(), "a friend 10 m off walks over and cuts them down")
	if not healed.is_empty():
		var used := float(healed["t"]) - hung_at
		t.check(used < Run.down_time(out[1]) - 1.0, "in %.1f s of the %.0f s down timer (the game's rooms give 30 s)" % [used, Run.down_time(out[1])])
	t.eq(_player(out[1], "b").status, &"ok", "back on their feet")

func test_never_causes_a_wipe(t: T) -> void:
	# Three of a crew, three lamps, and every crewmate walks straight into a pool, one after another: at most two are
	# hung, the last up is always missed, and when every down timer has run out the run goes on (no wipe).
	var tun := {&"danger.grabber.count": 3.0, &"danger.grabber.min_steps": 4.0}
	var ids: Array[String] = ["a", "b", "c"]
	var tried := 0
	for i in (6 if t.quick else 10):
		var seed := "dg7-wipe-%d" % i
		var rs := _run(seed, ids, tun)
		var s: Run.RunState = rs[1]
		var ls := _lamps(s)
		if ls.size() < 3:
			continue
		tried += 1
		var evs: Array = []
		for k in 3:
			var o := _play(rs[0], s, 2.5, {ids[k]: _line(ls[k], 2.0, 0.0, WALK)}, {ids[k]: &"walk"})
			s = o[1]
			evs.append_array(o[0])
		var down := 0
		for p: Run.RunPlayer in s.players:
			down += 1 if p.status == &"down" else 0
		t.eq(down, 2, "%s: two hung, the third (the last on their feet) missed" % seed)
		t.check(not _first(evs, "dangerCue", "cue", "clang").is_empty(), "%s: the miss on the last one up, with its clang" % seed)
		var o2 := _play(rs[0], s, Run.down_time(s) + 1.0, {}, {})
		var up := 0
		for p: Run.RunPlayer in (o2[1] as Run.RunState).players:
			up += 1 if p.status == &"ok" else 0
		t.eq(up, 1, "%s: when the timers run out the last one is still up" % seed)
		t.check(_first(o2[0], "wiped").is_empty() and o2[1].phase != &"ended", "%s: no wipe" % seed)
	t.check(tried >= 2, "some floors have three lamps when three are asked for (%d)" % tried)

# --- its sounds in the game's mix --------------------------------------------------------------------------------

func test_its_sounds_sit_in_the_mix(t: T) -> void:
	for name: String in GrabberView.SOUNDS:
		var st := GrabberView.stream(name)
		if not t.check(st != null, "%s.wav is there and loads as a WAV" % name):
			continue
		var cat: StringName = GrabberView.SOUNDS[name][0]
		var m := KindView.measure(st)
		t.check(KindView.in_band(m, cat), "%s sits in the %s band %s (loudness %.1f, peak %.1f, clipped %d)" % [name, cat, str(KindView.BANDS[cat]), float(m["loud_db"]), float(m["peak_db"]), int(m["clipped"])])
		t.check(float(GrabberView.SOUNDS[name][1]) <= 0.0, "%s: its trim only lowers it" % name)
		t.eq(st.loop_mode != AudioStreamWAV.LOOP_DISABLED, name in GrabberView.LOOPS, "%s loops only if it is one of the loops" % name)

# --- every number a live setting (tests/prop_settings.gd checks one of these per wired row) ----------------------

func test_setting_grabber_count(t: T) -> void:
	var seed := _seed_with_lamp("dg7-pair", &"clinic", 2, {&"danger.grabber.count": 2.0})
	t.check(seed != "", "danger.grabber.count 2: some floor has two lamps")
	t.eq(_lamps(_run(_seed_with_lamp("dg7-play"), ["a", "b"], {&"danger.grabber.count": 0.0})[1]).size(), 0, "danger.grabber.count 0: none")

func test_setting_grabber_min_steps(t: T) -> void:
	var tun := {&"danger.grabber.min_steps": 20.0}
	for i in 10:
		var s: Run.RunState = _run("dg7-min-%d" % i, ["a", "b"], tun)[1]
		var l := _lamp(s)
		if l.is_empty():
			continue
		var steps := Floor.distances_from(s.plan, s.plan.landing)[Floor.pos_index(s.plan, Move.cell_of(s.plan, Grabber.point(l)))]
		t.check(steps >= 20, "danger.grabber.min_steps 20: %d cells from the landing" % steps)

func test_setting_grabber_trigger_r(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.trigger_r": 1.4})
	var l := _lamp(rs[1])
	# A walker passing 1.2 m to the side: outside the default pool, inside a 1.4 m one.
	var out := _play(rs[0], rs[1], 3.0, {"a": _line(l, 2.5, 3.0, WALK, 1.2)}, {"a": &"walk"})
	t.check(not _first(out[0], "dangerCue", "cue", "whirr").is_empty(), "danger.grabber.trigger_r 1.4: a walker 1.2 m off its point wakes it")
	var rs2 := _run(seed)
	var out2 := _play(rs2[0], rs2[1], 3.0, {"a": _line(l, 2.5, 3.0, WALK, 1.2)}, {"a": &"walk"})
	t.eq(_count(out2[0], "dangerCue", "cue", "whirr"), 0, "at 1.0 m the same walker passes")
	# The screens are told the tuned pool (n[6]) and draw it at that size, so the light still marks where feet wake it.
	t.eq(float(_lamp(rs[1])["n"][6]), 1.4, "the record carries the tuned pool, 1.4 m")
	t.eq(float(_lamp(rs2[1])["n"][6]), Grabber.TRIGGER_R, "and the default one")
	for want: float in [0.6, 1.4]:
		var bv := _view()
		var v: Node3D = bv[1]
		var n := [20.0, 10.0, -1.0, 1.0, 0.0, 3.2, want, -1.0]
		var rec := _view_rec("armed", 0.0, n)
		v.call("build", rec, {})
		v.call("frame", rec, 5.0, 0.016)
		var cone := float((v.call("describe") as Dictionary)["cone"])
		var lit_r := tan(deg_to_rad(cone)) * (GrabberView.REST_RIM + GrabberView.BULB_BELOW_RIM_UP)
		t.check(lit_r >= want and lit_r <= want + 0.15, "a %.1f m pool is drawn %.2f m round" % [want, lit_r])
		(bv[0] as Node).queue_free()

func test_setting_grabber_linger(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.linger": 1.5})
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 2.0, {"a": _at(l, 0.3)}, {"a": &"creep"})
	var w := _first(out[0], "dangerCue", "cue", "whirr")
	t.check(not w.is_empty(), "danger.grabber.linger 1.5 s: standing 2 s wakes it")

func test_setting_grabber_tell(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.tell": 1.2})
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 3.0, {"a": _at(l, 0.2), "b": _at(l, 5.0)}, {"a": &"walk"})
	# Teleported in at a "walk" and standing: wakes on the first tick (moved), taken 1.2 s later.
	var w := _first(out[0], "dangerCue", "cue", "whirr")
	var p := _first(out[0], "dangerPinned", "playerId", "a")
	t.check(not w.is_empty() and not p.is_empty() and absf(float(p["t"]) - float(w["t"]) - 1.2) < DT + 1e-6, "danger.grabber.tell 1.2 s: the lunge 1.2 s after the whirr")

func test_setting_grabber_reach(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	# A sprinter crossing at 5 m/s is about 2 m past the point at the lunge: taken at 2.4 m reach, missed at 1.5 m.
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.reach": 1.5})
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 3.0, {"a": _line(l, 1.2, 6.0, SPRINT), "b": _at(l, 5.0)}, {"a": &"sprint"})
	t.eq(_player(out[1], "a").status, &"ok", "danger.grabber.reach 1.5 m: a sprinter through is out of reach at the lunge")
	t.check(not _first(out[0], "dangerCue", "cue", "whoosh").is_empty(), "it lunges at nothing")

func test_setting_grabber_rearm(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.rearm": 12.0})
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 1.5, {"a": _bait(l)}, {"a": &"walk"})
	out = _play(rs[0], out[1], 8.0, {}, {})
	t.eq(StringName(_lamp(out[1])["state"]), &"spent", "danger.grabber.rearm 12 s: still spent 8 s after the miss")

func test_setting_grabber_hum_r(t: T) -> void:
	var s: Run.RunState = _run(_seed_with_lamp("dg7-play"), ["a", "b"], {&"danger.grabber.hum_r": 15.0})[1]
	t.eq(float(_lamp(s)["n"][1]), 15.0, "danger.grabber.hum_r 15 m: the screens are told 15 m")

func test_setting_grabber_hang_feet(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.hang_feet": 0.5})
	var l := _lamp(rs[1])
	var out := _play(rs[0], rs[1], 2.5, {"a": _line(l, 2.0, 0.0, WALK), "b": _at(l, 5.0)}, {"a": &"walk"})
	t.check(absf(_player(out[1], "a").body.y - float(l["y"]) - 0.5) < 1e-6, "danger.grabber.hang_feet 0.5 m: feet 0.5 m up")

func test_setting_grabber_turn_s(t: T) -> void:
	var s: Run.RunState = _run(_seed_with_lamp("dg7-play"), ["a", "b"], {&"danger.grabber.turn_s": 30.0})[1]
	t.eq(float(_lamp(s)["n"][0]), 30.0, "danger.grabber.turn_s 30 s: one turn in 30 s (n[0], where the base reads it)")

func test_setting_grabber_kick_loud(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.kick_loud": 0.0})
	var l := _lamp(rs[1])
	var o := _play(rs[0], rs[1], 2.5, {"b": _line(l, 2.0, 0.0, WALK), "a": _at(l, 5.0)}, {"b": &"walk"})
	o = _play(rs[0], o[1], 3.0, {}, {}, {"b": true})
	t.eq(_count(o[0], "dangerCue", "cue", "kick"), 0, "danger.grabber.kick_loud 0: no kick")

func test_setting_grabber_kick_gap(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.kick_gap": 3.0})
	var l := _lamp(rs[1])
	var o := _play(rs[0], rs[1], 2.5, {"b": _line(l, 2.0, 0.0, WALK), "a": _at(l, 5.0)}, {"b": &"walk"})
	o = _play(rs[0], o[1], 4.0, {}, {}, {"b": true})
	t.eq(_count(o[0], "dangerCue", "cue", "kick"), 2, "danger.grabber.kick_gap 3 s: two kicks in 4 s")

func test_setting_grabber_cut_loud(t: T) -> void:
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed, ["a", "b"], {&"danger.grabber.cut_loud": 20.0})
	var l := _lamp(rs[1])
	var o := _play(rs[0], rs[1], 2.5, {"b": _line(l, 2.0, 0.0, WALK), "a": _at(l, 5.0)}, {"b": &"walk"})
	o = _play(rs[0], o[1], Run.HEAL_TIME + 0.6, {"a": _at(l, 0.6)}, {}, {"a": true})
	var loud := -1.0
	for e: Dictionary in o[0]:
		if str(e["type"]) == "dangerNoise" and str(e.get("by", "")) == "a":
			loud = float(e["loud"])
	t.eq(loud, 20.0, "danger.grabber.cut_loud 20 m")

func test_setting_grabber_miss_loud(t: T) -> void:
	var seed := _seed_with_lamp("dg7-solo")
	var rs := _run(seed, ["a"] as Array[String], {&"danger.grabber.miss_loud": 20.0})
	var l := _lamp(rs[1])
	var o := _play(rs[0], rs[1], 2.5, {"a": _line(l, 2.0, 0.0, WALK)}, {"a": &"walk"})
	t.eq(float(_first(o[0], "dangerNoise", "by", "a").get("loud", -1.0)), 20.0, "danger.grabber.miss_loud 20 m")

func test_setting_grabber_miss_blind(t: T) -> void:
	var seed := _seed_with_lamp("dg7-solo")
	var rs := _run(seed, ["a"] as Array[String], {&"danger.grabber.miss_blind": 2.0})
	var l := _lamp(rs[1])
	var o := _play(rs[0], rs[1], 2.5, {"a": _line(l, 2.0, 0.0, WALK)}, {"a": &"walk"})
	var b := _first(o[0], "dangerBlind", "playerId", "a")
	t.check(not b.is_empty() and absf(float(b["until"]) - float(b["t"]) - 2.0) < 1e-6, "danger.grabber.miss_blind 2 s")

# --- the view (client/dangers/grabber_view.gd), headless: each state's pose, light and loops from host time ---------

const GrabberView = preload("res://client/dangers/grabber_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")

class FakeBase:
	extends Node
	var block: Dictionary = {}
	var blink_dark := false
	var dark := false
	var dark_upstairs := false
	var soft := false
	func lit(at: Vector3) -> bool:
		# As the base: the storey from the height asked (above 1.6 m reads as the floor above).
		return not dark and not blink_dark and not (dark_upstairs and at.y > 1.6)
	func my_id() -> String:
		return "me"

static func _view_rec(state: String, since: float, n: Array = [20.0, 10.0, -1.0, 1.0, 0.0, 3.2, 0, -1.0]) -> Dictionary:
	return {"id": 0, "kind": "grabber", "x": 10.0, "y": 0.0, "z": 10.0, "level": 0, "yaw": 0.0, "state": state, "since": since, "n": n}

static func _view() -> Array:
	var b := FakeBase.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(b)
	var v: Node3D = GrabberView.new()
	v.set("base", b)
	v.set("rec_id", 0)
	b.add_child(v)
	v.position = Vector3(10.0, 0.0, 10.0)
	return [b, v]

static func _show(v: Node3D, before: Dictionary, rec: Dictionary, ht: float) -> Dictionary:
	v.call("changed", rec, before, ht)
	for i in 4:
		v.call("frame", rec, ht + 0.0, 0.016)
	return v.call("describe")

func test_view_follows_the_record(t: T) -> void:
	var bv := _view()
	var b: Node = bv[0]
	var v: Node3D = bv[1]
	var armed := _view_rec("armed", 0.0)
	v.call("build", armed, {})
	t.check(v.find_child("Shade", true, false) != null and v.find_child("F2_2", true, false) != null, "the Blender figure is loaded with its shade and fingers")
	t.check(v.find_child("F3_2", true, false) != null and v.find_child("T_1", true, false) != null and v.find_child("F3_nail", true, false) != null,
		"a hand: four fingers with nails and a thumb")
	var lights := v.find_children("*", "Light3D", true, false)
	t.eq(lights.size(), 1, "one light, no more")
	t.check(lights.size() == 1 and not (lights[0] as Light3D).shadow_enabled, "and it casts no shadow")
	v.call("frame", armed, 10.0, 0.016)
	var d: Dictionary = v.call("describe")
	t.check(absf(float(d["top"]) - (GrabberView.REST_RIM + GrabberView.SHADE_DEPTH)) < 0.07, "at rest the rim hangs at 2.45 m (%.2f)" % (float(d["top"]) - GrabberView.SHADE_DEPTH))
	t.check(bool(d["hum"]) and bool(d["breathe"]), "armed: the hum and the reel's breath play")
	t.check(float(d["arm"]) < 0.1, "the arm is drawn up into the collar")
	var warm := float(d["light"])
	t.check(warm > 1.0, "the pool is lit (%.2f)" % warm)
	t.check(float(d["inner"]) > 0.3, "the inside of the shade glows with the bulb: the lamp's own lit feature (%.2f)" % float(d["inner"]))
	t.check(float(d["rim"]) > 1.0, "its rim glows, a warm ring seen from the side on a dark floor (%.2f)" % float(d["rim"]))
	# The lit disc on the floor is the ground that wakes it: the cone's edge at the floor from the bulb at rest.
	var lit_r := tan(deg_to_rad(float(d["cone"]))) * (GrabberView.REST_RIM + GrabberView.BULB_BELOW_RIM_UP)
	t.check(lit_r >= Grabber.TRIGGER_R and lit_r <= Grabber.TRIGGER_R + 0.15, "the pool of light is the pool that wakes it (%.2f m against %.2f m)" % [lit_r, Grabber.TRIGGER_R])
	var waking := _view_rec("waking", 10.0)
	d = _show(v, armed, waking, 10.6)
	t.check(absf(float(d["top"]) - (GrabberView.LUNGE_RIM + GrabberView.SHADE_DEPTH)) < 0.05, "waking: the shade drops to a 1.9 m rim")
	t.check(float(d["arm"]) > 0.9, "and the arm reaches out")
	t.check(float(d["red"]) > 0.5, "the pool turns red (%.2f)" % float(d["red"]))
	var lc := (v.find_children("*", "Light3D", true, false)[0] as Light3D).light_color
	t.check(lc.b < 0.15 and lc.g > 0.3, "a filament's orange-red, not an alarm's pink (%s)" % str(lc))
	t.check(float(d["light"]) >= warm, "and flares, not dims, so the warning reads from across the room")
	t.check(not bool(d["breathe"]), "the breath stops")
	var holding := _view_rec("holding", 10.6)
	b.set("block", {"pins": [["b", "hang", 10.0, 0.75, 10.0]]})
	d = _show(v, waking, holding, 12.5)
	t.check(float(d["top"]) > 2.9, "holding: drawn up under the ceiling (%.2f)" % float(d["top"]))
	var palm := (v.find_child("Palm", true, false) as Node3D).global_position
	t.check(_at_collar(palm, Vector3(10.0, 0.75 + GrabberView.COLLAR, 10.0)), "the hand at the hung player's collar (wrist %s)" % str(palm))
	t.check(bool(d["creak"]), "the loaded cord creaks")
	t.check(str(d["hung"]) == "b" and bool(d["hung_drawn"]), "the hung crewmate is drawn upright under it by this view")
	var fig := v.find_children("*", "CrewView", true, false)
	t.check(fig.size() == 1 and absf((fig[0] as Node3D).global_position.y - 0.75) < 0.2, "feet at the pin (%s)" % (str((fig[0] as Node3D).global_position) if fig.size() > 0 else "none"))
	var dead := _view_rec("dead", 13.0)
	d = _show(v, holding, dead, 14.0)
	t.check(float(d["top"]) < 0.2, "dead: the shade lies on the floor")
	t.check(not bool(d["hung_drawn"]), "and nobody hangs from it")
	t.eq(float(d["light"]), 0.0, "dark")
	t.check(not bool(d["hum"]), "silent")
	t.check(float(d["inner"]) < 0.01, "and its inside no longer glows")
	t.check(float(d["rim"]) < 0.01, "nor its rim")
	b.queue_free()

func test_view_spent_and_a_stay(t: T) -> void:
	var bv := _view()
	var v: Node3D = bv[1]
	var armed := _view_rec("armed", 0.0)
	v.call("build", armed, {})
	v.call("frame", armed, 5.0, 0.016)
	var on := float((v.call("describe") as Dictionary)["light"])
	var spent := _view_rec("spent", 6.0)
	var lows := 0
	for k in 20:
		v.call("frame", spent, 6.5 + 0.2 * k, 0.016)
		lows += 1 if float((v.call("describe") as Dictionary)["light"]) < on * 0.5 else 0
	t.eq(lows, 20, "spent: the bulb stays low the whole time, so the bait's window can be seen")
	# Someone standing in the pool: steady for a second, then the bulb stutters, more often as they stay.
	t.eq(GrabberView.stutter(-1.0, 3.0), 1.0, "nobody in the pool: steady")
	var dips_early := 0
	var dips_late := 0
	for k in 200:
		dips_early += 1 if GrabberView.stutter(10.0, 10.0 + 0.0 + 0.005 * k) < 1.0 else 0
		dips_late += 1 if GrabberView.stutter(10.0, 12.0 + 0.005 * k) < 1.0 else 0
	t.eq(dips_early, 0, "the first second of a stay: no stutter")
	t.check(dips_late > 10, "two seconds in: the bulb stutters (%d dips in a second)" % dips_late)
	(bv[0] as Node).queue_free()

func test_view_light_and_dark(t: T) -> void:
	var bv := _view()
	var b: Node = bv[0]
	var v: Node3D = bv[1]
	var armed := _view_rec("armed", 0.0)
	v.call("build", armed, {})
	v.call("frame", armed, 5.0, 0.016)
	var on := float((v.call("describe") as Dictionary)["light"])
	b.set("blink_dark", true)
	v.call("frame", armed, 5.0, 0.016)
	t.eq(float((v.call("describe") as Dictionary)["light"]), on, "not on the mains: the lift's blackout leaves it burning")
	b.set("blink_dark", false)
	b.set("dark_upstairs", true)
	v.call("frame", armed, 5.0, 0.016)
	t.eq(float((v.call("describe") as Dictionary)["light"]), on, "a dark region on the storey above leaves a ground-floor lamp burning")
	b.set("dark_upstairs", false)
	b.set("dark", true)
	v.call("frame", armed, 5.0, 0.016)
	t.check(float((v.call("describe") as Dictionary)["light"]) < on * 0.2, "a danger's dark region puts it out")
	b.queue_free()

func test_view_same_moment_on_every_screen(t: T) -> void:
	# Two screens at the same host time show the same pose, whatever their own frame history.
	var one := _view()
	var two := _view()
	var rec := _view_rec("armed", 2.0)
	(one[1] as Node3D).call("build", rec, {})
	(two[1] as Node3D).call("build", rec, {})
	for k in 30:
		(one[1] as Node3D).call("frame", rec, 2.0 + 0.1 * k, 0.1)
	(two[1] as Node3D).call("frame", rec, 4.9, 0.5)
	var a: Dictionary = (one[1] as Node3D).call("describe")
	var b: Dictionary = (two[1] as Node3D).call("describe")
	t.check(absf(float(a["top"]) - float(b["top"])) < 1e-4, "the cord's breath is at the same height (%.4f, %.4f)" % [float(a["top"]), float(b["top"])])
	(one[0] as Node).queue_free()
	(two[0] as Node).queue_free()
func test_view_holds_them_under_an_atrium(t: T) -> void:
	# Under an atrium's opening the ceiling is two storeys up (6.4 m): holding, the shade stops just over the hung
	# player's head and the hand is still at their collar, so nobody hangs from nothing.
	var bv := _view()
	var b: Node = bv[0]
	var v: Node3D = bv[1]
	var n := [20.0, 10.0, -1.0, 1.0, 0.0, 0.0, 0, -1.0]
	var armed := _view_rec("armed", 0.0, n)
	v.call("build", armed, {"ceiling": 6.4})
	v.call("frame", armed, 5.0, 0.016)
	b.set("block", {"pins": [["b", "hang", 10.0, 0.75, 10.0, 0]]})
	var d := _show(v, armed, _view_rec("holding", 5.0, n), 9.0)
	var palm := (v.find_child("Palm", true, false) as Node3D).global_position
	t.check(_at_collar(palm, Vector3(10.0, 0.75 + GrabberView.COLLAR, 10.0)), "the hand at the hung player's collar (wrist %s)" % str(palm))
	t.check(float(d["top"]) < 3.4, "the shade just over their head, not up at the roof (%.2f)" % float(d["top"]))
	b.queue_free()

func test_view_draws_the_take_without_a_jump(t: T) -> void:
	# Taken 2 m east of the lamp's point: at the take the hung crewmate is drawn there, feet on the floor, the hand at
	# their collar; over the hoist they are drawn in under the lamp and up to the pin.
	var bv := _view()
	var b: Node = bv[0]
	var v: Node3D = bv[1]
	var n := [20.0, 10.0, -1.0, 2.0, 0.0, 3.2, 1.0, -1.0]
	var armed := _view_rec("armed", 0.0, n)
	v.call("build", armed, {})
	var waking := _view_rec("waking", 9.4, n)
	_show(v, armed, waking, 9.9)
	b.set("block", {"pins": [["b", "hang", 10.0, 0.75, 10.0, 0]]})
	var holding := _view_rec("holding", 10.0, n)
	_show(v, waking, holding, 10.0)
	var fig := v.find_children("*", "CrewView", true, false)
	if t.check(fig.size() == 1, "the hung crewmate is drawn"):
		var at := (fig[0] as Node3D).get("position") as Vector3
		var feet: Vector3 = v.call("hung_feet", holding, 10.0, Vector3(10.0, 0.75, 10.0))
		t.check(feet.distance_to(Vector3(12.0, 0.0, 10.0)) < 0.01, "at the take: where they stood, feet on the floor (%s)" % str(feet))
		t.check(at.distance_to(feet) < 0.01, "and the figure is placed there (%s)" % str(at))
	# The shade swings out behind them in HOLD_SNAP; from then the hand is over their collar where they stood.
	_show(v, holding, holding, 10.0 + GrabberView.HOLD_SNAP + 0.02)
	var palm := (v.find_child("Palm", true, false) as Node3D).global_position
	var c0: Vector3 = v.call("hung_feet", holding, 10.0 + GrabberView.HOLD_SNAP + 0.02, Vector3(10.0, 0.75, 10.0)) + Vector3(0.0, GrabberView.COLLAR, 0.0)
	t.check(_at_collar(palm, c0), "the hand is at their collar as the reel starts (wrist %s, collar %s)" % [str(palm), str(c0)])
	var end_ht := 10.0 + GrabberView.HOIST + 0.05
	_show(v, holding, holding, end_ht)
	var feet2: Vector3 = v.call("hung_feet", holding, end_ht, Vector3(10.0, 0.75, 10.0))
	t.check(feet2.distance_to(Vector3(10.0, 0.75, 10.0)) < 0.01, "after the hoist: at the pin (%s)" % str(feet2))
	palm = (v.find_child("Palm", true, false) as Node3D).global_position
	t.check(_at_collar(palm, Vector3(10.0, 0.75 + GrabberView.COLLAR, 10.0)), "the hand still at the collar (wrist %s)" % str(palm))
	# No frame jumps: the drawn feet move at most a hoist's worth per 1/60 s.
	var worst := 0.0
	var last: Vector3 = v.call("hung_feet", holding, 10.0, Vector3(10.0, 0.75, 10.0))
	for k in 90:
		var f: Vector3 = v.call("hung_feet", holding, 10.0 + k / 60.0, Vector3(10.0, 0.75, 10.0))
		worst = maxf(worst, f.distance_to(last))
		last = f
	t.check(worst < 0.1, "drawn in smoothly: at most %.3f m a frame" % worst)
	# With CAUGHT SCENES SOFT the hoist is slower.
	b.set("soft", true)
	var mid: Vector3 = v.call("hung_feet", holding, 10.0 + GrabberView.HOIST, Vector3(10.0, 0.75, 10.0))
	t.check(mid.distance_to(Vector3(10.0, 0.75, 10.0)) > 0.01, "soft: not yet hung at the hard hoist's end (%s)" % str(mid))
	b.queue_free()

## The wrist of a hand gripping a collar from behind the neck: above it and within a hand's length of it.
static func _at_collar(wrist: Vector3, collar: Vector3) -> bool:
	return wrist.y > collar.y and wrist.distance_to(collar) < 0.35

## The nearest distance from point p to the shade's rim (a circle of the shade's radius round its mouth).
static func _rim_gap(shade: Node3D, p: Vector3) -> float:
	var xf := shade.global_transform
	var centre := xf * Vector3(0.0, -GrabberView.SHADE_DEPTH, 0.0)
	var nrm := xf.basis.y.normalized()
	var q := p - nrm * (p - centre).dot(nrm)
	var dir := q - centre
	if dir.length() < 1e-5:
		dir = xf.basis.x
	return p.distance_to(centre + dir.normalized() * 0.4)

func test_view_the_arm_bends_and_the_shade_keeps_off_the_head(t: T) -> void:
	# Taken 2.4 m out: the arm reaches with an elbow, never stretched more than ARM_STRETCH, the shade swings out behind
	# them with its rim kept clear of their head through the whole hoist, and the hand stays at their collar.
	var bv := _view()
	var b: Node = bv[0]
	var v: Node3D = bv[1]
	var n := [20.0, 10.0, -1.0, 2.4, 0.0, 3.2, 1.0, -1.0]
	var armed := _view_rec("armed", 0.0, n)
	v.call("build", armed, {})
	var waking := _view_rec("waking", 9.4, n)
	_show(v, armed, waking, 9.9)
	b.set("block", {"pins": [["b", "hang", 10.0, Grabber.HANG_FEET, 10.0, 0]]})
	var holding := _view_rec("holding", 10.0, n)
	var shade := v.find_child("Shade", true, false) as Node3D
	var worst_scale := 0.0
	var least_gap := INF
	var off_collar := 0
	var bent_end := 0.0
	var least_elbow := INF
	var before := waking
	for k in 100:
		var ht := 10.0 + k / 50.0
		var d := _show(v, before, holding, ht)
		before = holding
		worst_scale = maxf(worst_scale, float(d["arm_scale"]))
		least_elbow = minf(least_elbow, float(d["elbow"]))
		if ht >= 10.0 + GrabberView.HOLD_SNAP + 0.01:
			var c: Vector3 = v.call("hung_feet", holding, ht, Vector3(10.0, Grabber.HANG_FEET, 10.0)) + Vector3(0.0, GrabberView.COLLAR, 0.0)
			least_gap = minf(least_gap, _rim_gap(shade, c + Vector3(0.0, HEAD_TOP_OVER_COLLAR, 0.0)))
			if not _at_collar((v.find_child("Palm", true, false) as Node3D).global_position, c):
				off_collar += 1
		bent_end = float(d["elbow"])
	t.check(worst_scale <= GrabberView.ARM_STRETCH + 1e-4, "the arm is never stretched past %.1f (worst %.2f)" % [GrabberView.ARM_STRETCH, worst_scale])
	t.check(least_gap >= 0.35 - 1e-3, "the shade's rim stays at least 0.35 m from their head (nearest %.2f m)" % least_gap)
	t.eq(off_collar, 0, "the hand stays at their collar through the hoist")
	t.check(bent_end >= 15.0, "hung, the arm is bent at the elbow (%.0f degrees)" % bent_end)
	t.check(least_elbow >= 20.0, "never a straight rod: the elbow bent at least 20 degrees through the whole take (least %.0f)" % least_elbow)
	b.queue_free()

const HEAD_TOP_OVER_COLLAR := 0.36

func test_view_the_warning_shows_the_hand(t: T) -> void:
	# Waking: the hand comes down below the rim into its own light, spread, its skin lit brighter than at rest.
	var bv := _view()
	var v: Node3D = bv[1]
	var n := [20.0, 10.0, -1.0, 1.5, 0.0, 3.2, 1.0, -1.0]
	var armed := _view_rec("armed", 0.0, n)
	v.call("build", armed, {})
	var rest := _show(v, armed, armed, 5.0)
	var waking := _view_rec("waking", 9.4, n)
	var d := _show(v, armed, waking, 9.9)
	var shade := v.find_child("Shade", true, false) as Node3D
	var rim_y := (shade.global_transform * Vector3(0.0, -GrabberView.SHADE_DEPTH, 0.0)).y
	var knuckle := (v.find_child("F1", true, false) as Node3D).global_position.y
	t.check(knuckle < rim_y - 0.25, "the hand is down below the rim, in the light (knuckles %.2f, rim %.2f)" % [knuckle, rim_y])
	t.check(float(d["skin"]) > float(rest["skin"]) * 1.4, "its skin lit by the flare (%.2f against %.2f at rest)" % [float(d["skin"]), float(rest["skin"])])
	var splay := absf((v.find_child("F0", true, false) as Node3D).rotation.z - (v.find_child("F3", true, false) as Node3D).rotation.z)
	t.check(splay >= deg_to_rad(30.0), "the fingers spread (%.0f degrees index to little)" % rad_to_deg(splay))
	t.check(float(d["elbow"]) <= 60.0, "and the arm out of the shade, not folded (%.0f)" % float(d["elbow"]))
	(bv[0] as Node).queue_free()

func test_view_the_hung_player_sees_the_hand(t: T) -> void:
	# The held hand sits on the hung player's camera with its wrist just over the top edge of the view, so the curled
	# fingertips and nails hang into the top of the picture.
	var xf: Transform3D = GrabberView.cam_hand_transform()
	var edge := -xf.origin.z * tan(deg_to_rad(37.5))
	t.check(xf.origin.y > edge and xf.origin.y < edge + 0.15, "the wrist just above the top edge (%.2f, edge %.2f)" % [xf.origin.y, edge])
	t.check(xf.origin.z < -0.3, "in front of their eye (%.2f)" % xf.origin.z)
	t.check(xf.origin.x < -0.15, "at the top left, clear of the banner line (%.2f)" % xf.origin.x)

func test_view_the_cord_turns_from_their_own_facing(t: T) -> void:
	# The rules keep the target's facing at the take (n[5]); the hung figure and the shade's turn start from it, so the
	# crewmate does not spin on the spot when they are taken.
	var seed := _seed_with_lamp("dg7-play")
	var rs := _run(seed)
	var l := _lamp(rs[1])
	var s: Run.RunState = rs[1]
	var walk := _line(l, 2.0, 3.0, WALK)
	var t0 := s.t
	for _k in roundi(2.5 / DT):
		var ins := _inputs(s, {"b": walk.call(s.t - t0), "a": Move.Body.make(float(l["x"]) - 5.0, float(l["z"]), int(l["level"]), float(l["y"]))})
		for i in ins:
			if i.id == "b":
				i.yaw = 1.1
		s = (rs[0] as HostRules).step(s, ins, DT).state
		if StringName(_lamp(s)["state"]) == &"holding":
			break
	if not t.eq(StringName(_lamp(s)["state"]), &"holding", "b walked in and is hung"):
		return
	# b looked at 1.1 but was walking along +x: every screen draws a walking crewmate facing the way they walk, so the
	# record keeps that heading (-PI/2), and the hung figure keeps facing it.
	t.check(absf(angle_difference(float(_lamp(s)["n"][5]), -PI / 2.0)) < 1e-3, "the record keeps b's facing at the take (%.3f)" % float(_lamp(s)["n"][5]))
	var bv := _view()
	var b: Node = bv[0]
	var v: Node3D = bv[1]
	var n := [20.0, 10.0, -1.0, 1.0, 0.0, 1.1, 1.0, -1.0]
	var rec := _view_rec("holding", 10.0, n)
	v.call("build", rec, {})
	b.set("block", {"pins": [["b", "hang", 10.0, Grabber.HANG_FEET, 10.0, 0]]})
	_show(v, rec, rec, 10.0)
	var fig := v.find_children("*", "CrewView", true, false)
	if t.check(fig.size() == 1, "the hung crewmate is drawn"):
		var faces := (fig[0] as Node3D).rotation.y - PI
		t.check(absf(angle_difference(faces, 1.1)) < 0.05, "at the take the figure faces the way they faced (%.2f against 1.10)" % faces)
	b.queue_free()

func test_view_a_kick_shows_on_their_own_screen(t: T) -> void:
	# The kicker sees each kick: the hand at the top of their view swings and their view rolls a little (at most 3
	# degrees; the hand only with SOFT), for about 0.4 s.
	var rest: Transform3D = GrabberView.cam_hand_transform(-1.0, false)
	var kicked: Transform3D = GrabberView.cam_hand_transform(0.1, false)
	t.check(kicked.origin.distance_to(rest.origin) > 0.01, "0.1 s after a kick the hand has swung (%.3f m)" % kicked.origin.distance_to(rest.origin))
	var worst := 0.0
	for k in 40:
		worst = maxf(worst, absf(float(GrabberView.kick_jolt(k * 0.01, false)[1])))
	t.check(worst > 0.0 and worst <= deg_to_rad(3.0) + 1e-6, "the view rolls, never past 3 degrees (%.2f)" % rad_to_deg(worst))
	t.eq(float(GrabberView.kick_jolt(0.1, true)[1]), 0.0, "soft: the view does not roll")
	t.check(GrabberView.cam_hand_transform(0.1, true).origin.distance_to(rest.origin) > 0.01, "soft: the hand still swings")
	t.eq(GrabberView.cam_hand_transform(0.6, false), rest, "and it is over by 0.4 s")

func test_view_cutter_and_stander(t: T) -> void:
	# The cutter's look up the cord eases back over 0.4 s when the cut ends, not in one frame.
	var lift := GrabberView.cut_lift_next(1.0, false, 0.1)
	t.check(lift > 0.5 and lift < 1.0, "0.1 s after the cut the lift is easing out (%.2f)" % lift)
	t.eq(GrabberView.cut_lift_next(lift, false, 0.4), 0.0, "and gone by 0.4 s")
	# The stander's stutter: never more than about 3 dips a second; half as deep with SOFT.
	var dips := 0
	var was := false
	var deepest := 1.0
	var deepest_soft := 1.0
	for k in 1000:
		var ht := 12.0 + k * 0.001
		var dip := GrabberView.stutter(10.0, ht) < 1.0
		if dip and not was:
			dips += 1
		was = dip
		deepest = minf(deepest, GrabberView.stutter(10.0, ht))
		deepest_soft = minf(deepest_soft, GrabberView.stutter(10.0, ht, true))
	t.check(dips <= 3, "at most 3 dips in a second (%d)" % dips)
	t.check(absf((1.0 - deepest_soft) - 0.5 * (1.0 - deepest)) < 1e-6, "soft: half as deep (%.2f against %.2f)" % [1.0 - deepest_soft, 1.0 - deepest])

func test_view_own_look_while_hung(t: T) -> void:
	# The hung player's look is their own mouse look: the game's whole pitch range (no dead zone), and a yaw the cord
	# never turns, so nothing snaps at the take or at the cut, with or without CAUGHT SCENES SOFT.
	t.eq(GrabberView.LOOK_PITCH, Vector2(-1.45, 1.45), "the game's own pitch range")
	var up: Vector3 = GrabberView.own_look(Vector3(1.2, 0.0, 0.0), 0.0, false)
	t.check(absf(up.x - 1.2) < 1e-6, "looking up as far as the mouse goes (%.2f)" % up.x)
	for soft_on: bool in [false, true]:
		var got: Vector3 = GrabberView.own_look(Vector3(0.0, 2.0, 0.0), 0.0, soft_on)
		t.eq(got.y, 2.0, "the yaw it was given, soft %s" % str(soft_on))
	# Their eye starts where a standing eye is (feet on the floor at the take) and only rises: it never dips.
	var bv := _view()
	var v: Node3D = bv[1]
	var rec := _view_rec("holding", 10.0, [20.0, 10.0, -1.0, 0.8, 0.0, 3.2, 1.0, -1.0])
	v.call("build", rec, {})
	var lowest := INF
	for k in 80:
		var f: Vector3 = v.call("hung_feet", rec, 10.0 + k / 60.0, Vector3(10.0, 0.75, 10.0))
		lowest = minf(lowest, f.y + GrabberView.HUNG_EYE)
	t.check(lowest >= 1.6, "the hung eye never drops below a standing eye (lowest %.2f m)" % lowest)
	(bv[0] as Node).queue_free()

func test_view_reactor_reads(t: T) -> void:
	# The Reactor's hall is lit by its battens while the power is on: the lamp's pool is driven harder there and its
	# cream outside glows a little, so it is found from across the hall.
	var one := _view()
	var two := _view()
	var rec := _view_rec("armed", 0.0)
	(one[1] as Node3D).call("build", rec, {"place": &"clinic"})
	(two[1] as Node3D).call("build", rec, {"place": &"reactor"})
	(one[1] as Node3D).call("frame", rec, 5.0, 0.016)
	(two[1] as Node3D).call("frame", rec, 5.0, 0.016)
	var a := float(((one[1] as Node3D).call("describe") as Dictionary)["light"])
	var b := float(((two[1] as Node3D).call("describe") as Dictionary)["light"])
	t.check(b >= a * 2.0, "the Reactor's pool is at least twice the Clinic's (%.2f against %.2f)" % [b, a])
	(one[0] as Node).queue_free()
	(two[0] as Node).queue_free()

# --- over the network: a real host and two real players' screens (as tests/test_dangers_net.gd) ---------------------

const NetT = preload("res://tests/test_dangers_net.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const PlayLink = preload("res://client/play_link.gd")
const NDT := 1.0 / 60.0

class NetRig:
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var links := {}
	var inp := {}
	var now := 0.0
	func _init(run_seed: String, delay: float) -> void:
		rules = HostRules.new(false, 1, Places.FULL, false, false, true)
		rules.dangers = Dangers.resolve(["grabber"])
		net = Transport.MemoryNetwork.new(run_seed, Transport.LinkConfig.make(delay))
		var roster: Array[String] = ["ann", "bob"]
		host = Host.new(net.connect_peer("host"), run_seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), [])
		for p in host.state.players:
			host.place_player(p.id, p.body)
		for id in roster:
			var c := Client.new(net.connect_peer(id), "host", id, now, Session.INTERP_DELAY, Session.INPUT_INTERVAL)
			c.floor_deck = rules.deck
			links[id] = PlayLink.new(NetT.Seat.new(c, id), false)
			inp[id] = {"f": 0.0, "yaw": 0.0, "use": false}
	func frame() -> void:
		now += NDT
		net.now = now
		host.update(now)
		for id: String in links:
			var i: Dictionary = inp[id]
			(links[id] as PlayLink).step(now, {"dt": NDT, "f": i["f"], "r": 0.0, "yaw": i["yaw"], "pitch": 0.0, "use": i["use"], "hfov": 90.0, "vfov": 70.0})
	func settle(secs: float) -> void:
		for _i in ceili(secs / NDT):
			frame()
	func lamp() -> Dictionary:
		if host.state.dangers == null:
			return {}
		for r in (host.state.dangers as Dangers.DangerFloor).records:
			if r["kind"] == &"grabber":
				return r
		return {}
	func block(id: String) -> Dictionary:
		var c: Client = (links[id] as PlayLink).client()
		var b: Variant = (c.latest as Dictionary).get("dangers") if c.latest is Dictionary else null
		return b if b is Dictionary else {}
	func seen_lamp(id: String) -> Dictionary:
		for r: Dictionary in block(id).get("r", []):
			if str(r["kind"]) == "grabber":
				return r
		return {}
	func status(id: String) -> StringName:
		for p in host.state.players:
			if p.id == id:
				return p.status
		return &""
	func screen_body(id: String) -> Vector3:
		var b: Move.Body = (links[id] as PlayLink).body
		return Vector3(b.x, b.y, b.z) if b != null else Vector3.INF

static func _net_hang(t: T, delay: float) -> void:
	var tag := "%d ms each way" % roundi(delay * 1000.0)
	var rig: NetRig = null
	var l := {}
	for i in 30:
		rig = NetRig.new("dg7-net-%d" % i, delay)
		rig.settle(1.5)
		l = rig.lamp()
		if not l.is_empty():
			break
	if not t.check(not l.is_empty(), "%s: a first floor with a lamp" % tag):
		return
	var lv := int(l["level"])
	var lx := float(l["x"])
	var lz := float(l["z"])
	var ly := float(l["y"])
	# bob 2 m east of its point facing west, ann 2 m west of it; both settle on every screen.
	rig.host.place_player("bob", Move.Body.make(lx + 2.0, lz, lv, ly))
	rig.host.place_player("ann", Move.Body.make(lx - 2.0, lz, lv, ly))
	rig.settle(1.0 + 2.0 * delay)
	rig.inp["bob"]["yaw"] = PI * 0.5
	rig.inp["bob"]["f"] = 1.0
	for _i in ceili(3.0 / NDT):
		rig.frame()
		if StringName(rig.lamp().get("state", &"")) == &"holding":
			break
	rig.inp["bob"]["f"] = 0.0
	if not t.eq(StringName(rig.lamp().get("state", &"")), &"holding", "%s: bob walked into the pool and is hung on the host" % tag):
		return
	rig.settle(0.6 + 2.0 * delay)
	t.eq(rig.status("bob"), &"down", "%s: down by the run's own rule" % tag)
	var seen := rig.seen_lamp("ann")
	t.eq(str(seen.get("state", "")), "holding", "%s: ann's screen shows the lamp holding" % tag)
	var pins: Array = rig.block("ann").get("pins", [])
	t.check(pins.size() == 1 and str(pins[0][0]) == "bob" and str(pins[0][1]) == "hang", "%s: and bob on its pin (%s)" % [tag, str(pins)])
	var pin := Vector3(lx, ly + Grabber.HANG_FEET, lz)
	t.check(rig.screen_body("bob").distance_to(pin) <= 0.05, "%s: bob's own screen holds him at the pin (%.3f m off)" % [tag, rig.screen_body("bob").distance_to(pin)])
	var hint := false
	for p: Array in rig.block("bob").get("prompts", []):
		hint = hint or (str(p[1]) == Grabber.KICK_PROMPT and float(p[2]) < 0.0)
	t.check(hint, "%s: bob's screen has his hint line" % tag)
	# bob kicks: his F crosses the network to the kind, and the kick reaches ann's screen.
	rig.inp["bob"]["use"] = true
	rig.settle(1.0 + 2.0 * delay)
	rig.inp["bob"]["use"] = false
	var seen_n: Array = rig.seen_lamp("ann").get("n", [])
	var kick := float(seen_n[2]) if seen_n.size() > 2 else -1.0
	t.check(kick >= 0.0, "%s: bob's kick (F held while hung) reaches the kind and ann's screen (%.2f)" % [tag, kick])
	# ann comes under him and holds F: cut down on every screen, standing on the floor under the lamp.
	rig.host.place_player("ann", Move.Body.make(lx + 0.6, lz, lv, ly))
	rig.settle(0.3 + 2.0 * delay)
	rig.inp["ann"]["use"] = true
	rig.settle(Run.HEAL_TIME + 0.8 + 2.0 * delay)
	rig.inp["ann"]["use"] = false
	t.eq(rig.status("bob"), &"ok", "%s: ann's hold is the cut down" % tag)
	t.eq(str(rig.seen_lamp("ann").get("state", "")), "dead", "%s: ann's screen shows the lamp dead" % tag)
	t.eq(str(rig.seen_lamp("bob").get("state", "")), "dead", "%s: and so does bob's" % tag)
	t.check(rig.screen_body("bob").distance_to(Vector3(lx, ly, lz)) <= 0.05, "%s: bob's screen stands him on the floor under the lamp (%.3f m off)" % [tag, rig.screen_body("bob").distance_to(Vector3(lx, ly, lz))])
	t.eq(rig.host.stats.clamped_inputs, 0, "%s: the host never refuses a step" % tag)

func test_hung_and_cut_down_over_the_network(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	_net_hang(t, 0.0)
	_net_hang(t, 0.2)
	Session.deck = original

# ---------------------------------------------------------------------------------------------
# The same on the second skeleton (SK1; tests/plans.gd on_spine).

func test_heard_first_and_far_from_the_lift_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_heard_first_and_far_from_the_lift)

func test_a_way_round_always_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_a_way_round_always)
