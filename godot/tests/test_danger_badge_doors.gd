# DG2, the Annex's badge doors (sim/dangers/badge_doors.gd; client/dangers/badge_doors_view.gd).
#   - Off, or on but not on this floor, nothing changes; placed from the seed, the same every time and in a fresh
#     process (a digest kept here).
#   - The buzzer starts at least a second before every shut (after a hold too), in host time.
#   - Nothing seals: with every badge door of a floor shut at once, everything still reaches the landing; every badge
#     room has two corridor doors and one badge door; the first one is far from the lift and seen down a corridor.
#   - It never shuts on a body (on their feet, down, or the resident); a shut door blocks walking and the company line,
#     never the 8 m company, and nothing else of the Temp's rule; the Temp badges through; it never downs anyone and
#     asks the base for nothing but its doorway.
#   - Every number is a live setting (test_setting_badge_doors_*), and the sounds sit under the stapler.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const Rng = preload("res://sim/rng.gd")
const Annex = preload("res://sim/annex.gd")
const Lonely = preload("res://sim/lonely.gd")
const Places = preload("res://sim/places.gd")
const Hides = preload("res://sim/hides.gd")
const Bot = preload("res://sim/bot.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Api = preload("res://sim/dangers/api.gd")
const Settings = preload("res://sim/settings.gd")
const Kind = preload("res://sim/dangers/badge_doors.gd")
const View = preload("res://client/dangers/badge_doors_view.gd")
const WallWords = preload("res://tests/wall_words.gd")
const TempView = preload("res://client/temp_view.gd")

const DT := 0.05
## The fresh-process proof: a digest of the doors placed on seeds dg2-0 .. dg2-5 at depths 1 to 3 (recorded once).
const DIGEST := "13c97501b0a566f782264c06e40dadc86fe116dacaef7d5966a1f50d7d1e60d0"

# --- a bench: one record stepped by the kind itself, with a stand-in for the base's asks ----------------------

class Bench:
	extends RefCounted
	var kind: RefCounted
	var rec: Dictionary
	var t := 0.0
	var ops: Array = []
	var shut_until := -1.0
	var players: Array[Api.Who] = []
	var resident: Move.Body = null
	var tuning: Settings.Values = null
	## [t, state] each time the state changed.
	var trail: Array = []
	## [t, player id, dx, dz, shut then] for every push asked.
	var pushes: Array = []

	func _init(r: Dictionary, tune: Dictionary = {}) -> void:
		kind = Kind.new()
		rec = r
		tuning = Settings.make(tune) if not tune.is_empty() else null
		trail.append([0.0, rec["state"]])

	func _do(op: StringName, r: Dictionary, a: Array) -> bool:
		ops.append([t, op])
		match op:
			&"close_edge":
				var mx := float(r["x"])
				var mz := float(r["z"])
				for w in players:
					if Vector2(w.body.x - mx, w.body.z - mz).length() < 0.9:
						return false
				if resident != null and Vector2(resident.x - mx, resident.z - mz).length() < 0.9:
					return false
				if float(a[5]) > t + 30.0 + 1e-6:
					return false
				shut_until = float(a[5])
				return true
			&"open_edge":
				var was := shut_until >= 0.0
				shut_until = -1.0
				return was
			&"push":
				# [t, id, dx, dz, shut at the time]
				pushes.append([t, str(a[0]), float(a[1]), float(a[2]), shut_until >= 0.0])
				return true
		return false

	func step() -> void:
		t = snappedf(t + DT, 0.0001)
		if shut_until >= 0.0 and t >= shut_until - 1e-4:
			shut_until = -1.0
		var k := Api.Tick.new()
		k.t = t
		k.dt = DT
		k.tuning = tuning
		k.players = players
		k._resident = resident
		k._reader = resident != null
		var ask := Api.Asks.new()
		ask.t = t
		ask._do = _do
		var before: StringName = rec["state"]
		kind.step(rec, k, ask)
		if rec["state"] != before:
			trail.append([t, rec["state"]])

	func run(secs: float) -> void:
		for _i in roundi(secs / DT):
			step()

	func state() -> StringName:
		return rec["state"]

	## Steps until the state is `s` (at most `secs`); whether it got there.
	func until(s: StringName, secs := 60.0) -> bool:
		for _i in roundi(secs / DT):
			if rec["state"] == s:
				return true
			step()
		return rec["state"] == s

	func shut() -> bool:
		return shut_until >= 0.0

static func _who(id: String, x: float, z: float, down := false) -> Api.Who:
	var w := Api.Who.new()
	w.id = id
	w.body = Move.Body.make(x, z, 0, 0.0)
	w.up = not down
	w.down = down
	w.stance = &"crawl" if down else &"stand"
	return w

## A door between cells (5, 5) and (5, 6) on level 0: its middle at (11, 12), the wall line z = 12 along x.
static func _rec(first := 4.0) -> Dictionary:
	return {"id": 0, "kind": &"badge_doors", "x": 11.0, "y": 0.0, "z": 12.0, "level": 0, "yaw": 0.0, "state": &"red", "since": 0.0,
		"n": [5, 5, 5, 6, first, Kind.SLIDE, Kind.CHIRP, 0.0], "k": {"first": first, "until": -1.0, "near": -1.0}}

# --- floors -------------------------------------------------------------------------------------------------

## The placement exactly as the base makes it, for an Annex plan at `depth`.
static func _place_for(seed: String, depth: int, tune: Dictionary = {}) -> Array:
	var plan := Annex.generate_annex(seed, depth)
	var rs := Run.RunState.new()
	rs.plan = plan
	var p := Api.Place.new()
	p.plan = plan
	p.place = &"annex"
	p.depth = depth
	p.floor_seed = "%s:%d" % [seed, depth]
	p.tuning = Settings.make(tune) if not tune.is_empty() else null
	p.rng = Rng.make_rng(p.floor_seed + ":danger:badge_doors")
	p.lift_steps = Floor.distances_from(plan, plan.landing)
	p.keep_clear = Dangers.keep_clear_of(rs, null)
	return [plan, Kind.new().place(p), p]

static func _door_of(r: Dictionary) -> Floor.Door:
	var n: Array = r["n"]
	return Floor.Door.make(int(r["level"]), int(n[0]), int(n[1]), int(n[2]), int(n[3]))

static func _digest(seeds: int, depths: int) -> String:
	var parts: Array[String] = []
	for i in seeds:
		for depth in range(1, depths + 1):
			var out: Array = _place_for("dg2-%d" % i, depth)
			for r: Dictionary in out[1]:
				var n: Array = r["n"]
				parts.append("%d:%d:%d,%d-%d,%d:%.2f" % [i, depth, n[0], n[1], n[2], n[3], float(n[4])])
	return "|".join(parts).sha256_text()

## An Annex run (floor 1 is the Annex), the down rule on, Lonely on, with `kinds`.
static func _annex_run(seed: String, kinds: Array, ids: Array[String] = ["a", "b"]) -> Array:
	var r := HostRules.new(true, 1, [&"annex"], false, false, true)
	r.dangers = Dangers.resolve(kinds)
	var s := r.prepare(Run.with_lonely(Run.create_run(seed, ids, [&"annex"], false, false, true)))
	return [r, s]

static func _records(s: Run.RunState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers != null:
		for r in (s.dangers as Dangers.DangerFloor).records:
			if r["kind"] == &"badge_doors":
				out.append(r)
	return out

static func _inputs(s: Run.RunState, bodies: Dictionary) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	for p in s.players:
		var b: Move.Body = bodies.get(p.id, p.body)
		var i := Run.PlayerInput.make(p.id, b, 1.65, 0.0, 0.0, 90.0, 70.0)
		i.gait = &"walk"
		out.append(i)
	return out

## Durations of each state in a bench trail, in order: [[state, seconds], ...] (the last, unfinished, left out).
static func _spans(trail: Array) -> Array:
	var out: Array = []
	for i in trail.size() - 1:
		out.append([trail[i][1], snappedf(float(trail[i + 1][0]) - float(trail[i][0]), 0.001)])
	return out

static func _span_of(trail: Array, state: StringName, nth := 0) -> float:
	var seen := 0
	for sp: Array in _spans(trail):
		if sp[0] == state:
			if seen == nth:
				return float(sp[1])
			seen += 1
	return -1.0

static func _near(a: float, b: float) -> bool:
	return absf(a - b) <= DT + 1e-4

# --- 1. off, and the same every time --------------------------------------------------------------------------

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
				ins.append(i)
		var r := rules.step(s, ins, DT)
		s = r.state
		var parts: Array[String] = ["%.3f %s %d" % [s.t, s.phase, s.depth]]
		for e in r.events:
			if not str(e.get("type", "")).begins_with("danger"):
				parts.append("%s@%.3f:%s" % [str(e.get("type", "")), float(e.get("t", -1.0)), str(e.get("playerId", ""))])
		for p in s.players:
			parts.append("%s %s %.4f,%.4f,%d" % [p.id, p.status, p.body.x, p.body.z, p.body.level])
		parts.append("o %.4f,%.4f %s" % [s.orderly.body.x, s.orderly.body.z, str(s.orderly.mode)])
		out.append(" | ".join(parts))
	return out

func test_off_or_elsewhere_changes_nothing(t: T) -> void:
	var off: Array = _annex_run("dg2-off", [])
	t.check((off[1] as Run.RunState).dangers == null, "an Annex run without the kind has no dangers")
	t.check(not HostRules.new(true, 1).dangers.has(&"badge_doors"), "not on by default")
	# SHIP-ON (owner, 30 Nov): the data file now enables it; the runs here are still the kind switched off.
	t.check(Dangers.data_enabled().has(&"badge_doors"), "enabled in data/dangers.json for the game's rooms")
	t.eq(Dangers.info(&"badge_doors").get("places", []), ["annex"], "its data line names the Annex alone")
	t.check(not bool(Dangers.info(&"badge_doors").get("active", true)), "and calls it passive")
	# Not on this floor (the full deck starts in the Clinic): with it on, the run is the run without it, tick for tick.
	var secs := 20.0 if t.quick else 60.0
	var a := _bot_run("dg2-clinic", [], secs)
	var b := _bot_run("dg2-clinic", ["badge_doors"], secs)
	var first := -1
	for k in a.size():
		if a[k] != b[k]:
			first = k
			break
	t.check(first < 0, "a Clinic floor with the badge doors on is the floor without them (first difference at tick %d)" % first)
	# Placed nowhere but the Annex.
	var clinic: Run.RunState = Run.create_run("dg2-c", ["a"] as Array[String])
	var p := Api.Place.new()
	p.plan = clinic.plan
	p.rng = Rng.make_rng("x")
	p.lift_steps = Floor.distances_from(clinic.plan, clinic.plan.landing)
	t.eq(Kind.new().place(p).size(), 0, "a Clinic plan gets no badge doors")

func test_same_seed_same_doors(t: T) -> void:
	var a: Array = _place_for("dg2-same", 2)
	var b: Array = _place_for("dg2-same", 2)
	t.check(not (a[1] as Array).is_empty(), "an Annex floor gets badge doors")
	t.eq(JSON.stringify(a[1]), JSON.stringify(b[1]), "the same seed places the same doors with the same first locks")
	var c: Array = _place_for("dg2-same-other", 2)
	t.check(JSON.stringify(a[1]) != JSON.stringify(c[1]), "another seed places them elsewhere")
	var d := _digest(6, 3)
	t.note("digest " + d)
	t.eq(d, DIGEST, "the doors on seeds dg2-0..5 at depths 1 to 3 are the ones recorded (a fresh process)")
	# And in a run: two runs of one seed hold the same records, tick for tick.
	var r1: Array = _annex_run("dg2-run", ["badge_doors"])
	var r2: Array = _annex_run("dg2-run", ["badge_doors"])
	var s1: Run.RunState = r1[1]
	var s2: Run.RunState = r2[1]
	var same := true
	for _k in 200:
		s1 = (r1[0] as HostRules).step(s1, _inputs(s1, {}), DT).state
		s2 = (r2[0] as HostRules).step(s2, _inputs(s2, {}), DT).state
		if JSON.stringify(_records(s1)) != JSON.stringify(_records(s2)):
			same = false
	t.check(same and _records(s1).size() > 0, "two runs of one seed: the same doors in the same states every tick")

# --- 2. heard first --------------------------------------------------------------------------------------------

func test_cycle_in_order(t: T) -> void:
	var b := Bench.new(_rec(4.0))
	b.run(60.0)
	var names: Array[StringName] = []
	for sp: Array in _spans(b.trail):
		names.append(sp[0])
	t.eq(names.slice(0, 9), [&"red", &"chirp", &"opening", &"green", &"warn", &"shutting", &"red", &"chirp", &"opening"] as Array[StringName], "the cycle runs red, chirp, opening, green, warn, shutting, red")
	t.check(_near(_span_of(b.trail, &"red") + _span_of(b.trail, &"chirp"), 4.0), "the first lock lasts its seeded length (%.2f)" % (_span_of(b.trail, &"red") + _span_of(b.trail, &"chirp")))
	t.check(_near(_span_of(b.trail, &"green"), Kind.GREEN - Kind.WARN), "green, buzzer not counted: %.2f s" % _span_of(b.trail, &"green"))
	t.check(_near(_span_of(b.trail, &"warn"), Kind.WARN), "the buzzer: %.2f s" % _span_of(b.trail, &"warn"))
	t.check(_near(_span_of(b.trail, &"shutting"), Kind.SLIDE), "the slide: %.2f s" % _span_of(b.trail, &"shutting"))
	t.check(_near(_span_of(b.trail, &"red", 1) + _span_of(b.trail, &"chirp", 1), Kind.RED), "red, chirp included: %.2f s" % (_span_of(b.trail, &"red", 1) + _span_of(b.trail, &"chirp", 1)))
	t.check(_near(_span_of(b.trail, &"chirp", 1), Kind.CHIRP), "the chirp: %.2f s" % _span_of(b.trail, &"chirp", 1))

func test_buzzer_a_second_before_every_shut(t: T) -> void:
	# The bench: a crewmate keeps stepping in and out of the doorway, so shuts after holds happen too.
	var b := Bench.new(_rec(2.0))
	var w := _who("a", 11.0, 16.0)
	b.players = [w]
	var shuts := 0
	var after_hold := 0
	for i in roundi(240.0 / DT):
		var ph := fmod(b.t, 13.7)
		w.body = Move.Body.make(11.0, 12.2 if ph < 2.3 else 16.0, 0, 0.0)
		var before: StringName = b.state()
		b.step()
		if b.state() == &"shutting" and before != &"shutting":
			shuts += 1
			var tr: Array = b.trail
			var warn_at := float(tr[tr.size() - 2][0])
			t.check(tr[tr.size() - 2][1] == &"warn", "every shut comes straight after the buzzer")
			t.check(b.t - warn_at >= 1.0 - 1e-4, "the buzzer began %.2f s before the shut at %.2f" % [b.t - warn_at, b.t])
			if tr.size() >= 3 and tr[tr.size() - 3][1] == &"held":
				after_hold += 1
	t.check(shuts >= 6 and after_hold >= 1, "shuts seen: %d, after a hold: %d" % [shuts, after_hold])
	# In a real run: every door shut (the base's dangerDoor "open": false) comes a second or more after its buzzer began.
	var rs: Array = _annex_run("dg2-heard", ["badge_doors"])
	var r: HostRules = rs[0]
	var s: Run.RunState = rs[1]
	var warn_since := {}
	var seen := 0
	for _k in roundi((40.0 if t.quick else 90.0) / DT):
		var res := r.step(s, _inputs(s, {}), DT)
		s = res.state
		for e in res.events:
			if e["type"] == "dangerDoor" and not bool(e["open"]):
				var id := int(e["id"])
				if warn_since.has(id):
					seen += 1
					t.check(float(e["t"]) - float(warn_since[id]) >= 1.0 - 1e-4, "door %d shut %.2f s after its buzzer" % [id, float(e["t"]) - float(warn_since[id])])
					warn_since.erase(id)
				elif float(e["t"]) > 0.2:
					t.check(false, "door %d shut at %.2f with no buzzer before it" % [id, float(e["t"])])
		for rec in _records(s):
			if rec["state"] == &"warn":
				warn_since[int(rec["id"])] = float(rec["since"])
	t.check(seen >= 4, "shuts after a buzzer in the run: %d" % seen)

# --- 3. nothing seals, and the first is far ---------------------------------------------------------------------

## The test's own flood: cells reached from the landing with `blocked` edges ({"a:b": true}, a < b packed indices).
static func _flood(plan: Floor.FloorPlan, blocked: Dictionary) -> PackedByteArray:
	var n := plan.width * plan.height
	var seen := PackedByteArray()
	seen.resize(2 * n)
	var queue: Array[Floor.Pos] = [plan.landing]
	seen[Floor.pos_index(plan, plan.landing)] = 1
	while not queue.is_empty():
		var p: Floor.Pos = queue.pop_back()
		var pi := Floor.pos_index(plan, p)
		for q in Floor.neighbours(plan, p):
			var qi := Floor.pos_index(plan, q)
			if seen[qi] == 1 or blocked.has("%d:%d" % [mini(pi, qi), maxi(pi, qi)]):
				continue
			seen[qi] = 1
			queue.append(q)
	return seen

func test_nothing_seals(t: T) -> void:
	var seeds := 10 if t.quick else (200 if t.full else 50)
	var floors := 0
	var doors := 0
	var empty := 0
	var min_round := 9999
	var sum_round := 0
	for i in seeds:
		for depth in range(1, 5):
			var out: Array = _place_for("dg2-seal-%d" % i, depth)
			var plan: Floor.FloorPlan = out[0]
			var recs: Array = out[1]
			floors += 1
			doors += recs.size()
			if recs.is_empty():
				empty += 1
			var n := plan.width * plan.height
			var blocked := {}
			var per_room := {}
			var idx := Floor.index_of(plan)
			var steps := Floor.distances_from(plan, plan.landing)
			for r: Dictionary in recs:
				var d := _door_of(r)
				var a := d.level * n + d.ay * plan.width + d.ax
				var b := d.level * n + d.by * plan.width + d.bx
				blocked["%d:%d" % [mini(a, b), maxi(a, b)]] = true
				# A room-to-corridor door of a walk-through room, one per room, not the lobby, not a side branch.
				var ka := Floor.cell_at(plan, d.level, d.ax, d.ay)
				var kb := Floor.cell_at(plan, d.level, d.bx, d.by)
				var room_cell := Vector2i(d.bx, d.by) if ka == Floor.CORRIDOR else Vector2i(d.ax, d.ay)
				if not t.check((ka == Floor.CORRIDOR) != (kb == Floor.CORRIDOR), "seal-%d/%d: a badge door joins a corridor to a room" % [i, depth]):
					continue
				var rid: int = idx.room_at[d.level][room_cell.y * plan.width + room_cell.x]
				var room := plan.rooms[rid]
				t.check(room.kind != &"lobby" and room.branch != &"side", "seal-%d/%d: never the lobby or a side branch (%s)" % [i, depth, room.kind])
				per_room[rid] = int(per_room.get(rid, 0)) + 1
				var corridor_doors := 0
				for od in plan.doors:
					if od.level != d.level:
						continue
					var ra: int = idx.room_at[d.level][od.ay * plan.width + od.ax]
					var rb: int = idx.room_at[d.level][od.by * plan.width + od.bx]
					if (ra == rid and Floor.cell_at(plan, od.level, od.bx, od.by) == Floor.CORRIDOR) or (rb == rid and Floor.cell_at(plan, od.level, od.ax, od.ay) == Floor.CORRIDOR):
						corridor_doors += 1
				t.check(corridor_doors >= 2, "seal-%d/%d: the badge room has %d corridor doors" % [i, depth, corridor_doors])
				# Far from the lift by walking, and seen down a corridor from 8 m or more.
				t.check(mini(steps[a], steps[b]) * plan.cell_size >= Kind.FROM - 0.01, "seal-%d/%d: %d steps from the lift" % [i, depth, mini(steps[a], steps[b])])
				var cs := float(plan.cell_size)
				var corr := Vector2i(d.ax, d.ay) if ka == Floor.CORRIDOR else Vector2i(d.bx, d.by)
				var nrm := Vector2(corr - room_cell)
				var lamp := Sight.Point3.make(float(r["x"]) + nrm.x * 0.12, d.level * Move.LEVEL_HEIGHT + 2.3, float(r["z"]) + nrm.y * 0.12, d.level)
				var seen_far := false
				for y in plan.height:
					for x in plan.width:
						if seen_far or Floor.cell_at(plan, d.level, x, y) != Floor.CORRIDOR:
							continue
						var cx := (x + 0.5) * cs
						var cz := (y + 0.5) * cs
						if Vector2(cx, cz).distance_to(Vector2(float(r["x"]), float(r["z"]))) < 8.0:
							continue
						if Sight.has_line_of_sight(plan, Sight.Point3.make(cx, d.level * Move.LEVEL_HEIGHT + 1.65, cz, d.level), lamp):
							seen_far = true
				t.check(seen_far, "seal-%d/%d: the lamp of the door at %d,%d is seen from a corridor 8 m off" % [i, depth, d.ax, d.ay])
				var wr := Kind.way_round(plan, d)
				t.check(wr > 0, "seal-%d/%d: a way round exists" % [i, depth])
				min_round = mini(min_round, wr)
				sum_round += wr
			for rid: int in per_room:
				t.check(int(per_room[rid]) == 1, "seal-%d/%d: one badge door per room" % [i, depth])
			# Every badge door shut at once: everything that reached the landing still does (both ways: steps are
			# symmetric), so every hide, findable, stair and the lift can still be walked to.
			var open := _flood(plan, {})
			var shut := _flood(plan, blocked)
			t.check(open == shut, "seal-%d/%d: with every badge door shut, every cell still reaches the landing" % [i, depth])
			# Named, not only implied: the landing, every hide and its front spot, every quota thing, findable and mark
			# (the base's keep-clear discs) still reach it, and every badge room keeps a way out that no door shuts, so
			# nobody is ever shut in a room with the Temp.
			var pl: Api.Place = out[2]
			for disc: Dictionary in pl.keep_clear:
				var dc := Floor.Pos.make(int(disc["level"]), int(floor(float(disc["x"]) / plan.cell_size)), int(floor(float(disc["z"]) / plan.cell_size)))
				if Floor.in_bounds(plan, dc.x, dc.y) and Floor.is_walkable(plan, dc.level, dc.x, dc.y):
					t.check(shut[Floor.pos_index(plan, dc)] == 1, "seal-%d/%d: the kept-clear spot at %d,%d,%d still reaches the lift" % [i, depth, dc.level, dc.x, dc.y])
			for r: Dictionary in recs:
				var d := _door_of(r)
				var rcell := Vector2i(d.bx, d.by) if Floor.cell_at(plan, d.level, d.ax, d.ay) == Floor.CORRIDOR else Vector2i(d.ax, d.ay)
				t.check(shut[Floor.pos_index(plan, Floor.Pos.make(d.level, rcell.x, rcell.y))] == 1, "seal-%d/%d: the badge room has a way out with its door shut" % [i, depth])
	t.note("%d floors, %d doors (%.1f a floor), %d floors with none; way round %d steps at least, %.1f on average" % [floors, doors, float(doors) / floors, empty, min_round, float(sum_round) / maxi(1, doors)])
	t.check(empty * 20 <= floors, "at most one floor in twenty without a badge door (%d of %d)" % [empty, floors])

# --- 4. bodies, walking and sight --------------------------------------------------------------------------------

func test_never_shuts_on_a_body(t: T) -> void:
	# In the band but over 0.9 m from the middle (so the base's own refusal does not cover it): the kind's check alone.
	for kind: String in ["up", "down", "resident"]:
		var b := Bench.new(_rec(1.0))
		if kind == "resident":
			b.resident = Move.Body.make(11.8, 12.6, 0, 0.0)
		else:
			b.players = [_who("a", 11.8, 12.6, kind == "down")]
		t.check(b.until(&"warn", 20.0), "%s: reaches the buzzer" % kind)
		b.run(Kind.WARN + DT)
		t.eq(b.state(), &"held", "%s in the doorway band when the buzzer ends: held" % kind)
		t.check(not b.shut(), "%s: the doorway stays open" % kind)
		b.run(5.0)
		t.eq(b.state(), &"held", "%s: held for as long as they stand there" % kind)
		if kind != "resident":
			t.eq(float((b.rec["n"] as Array)[7]), 0.0, "%s: the hold is a body's (the leaf presses against them)" % kind)
		# They leave: the buzzer again (at least a second), then the shut.
		if kind == "resident":
			b.resident = Move.Body.make(11.0, 12.0 + Kind.BADGE + 4.0, 0, 0.0)
		else:
			b.players = [_who("a", 11.0, 18.0, kind == "down")]
		b.step()
		t.eq(b.state(), &"warn", "%s gone: the buzzer" % kind)
		t.check(float((b.rec["n"] as Array)[4]) >= 1.0, "%s: the buzzer after a hold lasts %.2f s" % [kind, float((b.rec["n"] as Array)[4])])
		t.check(b.until(&"shutting", 3.0) and b.shut(), "%s: then it shuts" % kind)
	# The Temp coming at the doorway (within the badge reach) when the buzzer ends: held, never shut on it or in its
	# way, and open the whole way through.
	var r := Bench.new(_rec(1.0))
	t.check(r.until(&"warn", 20.0), "the Temp coming: reaches the buzzer")
	r.run(Kind.WARN - 3.0 * DT)
	# From just inside the guard (the badge reach plus what it walks at its chase speed in a slide), at its chase speed.
	var z := 12.0 + Kind.guard_of(null) - 0.1
	var shut_on := false
	var held_seen := false
	for _i in roundi(6.0 / DT):
		z -= Lonely.CHASE_SPEED * DT
		r.resident = Move.Body.make(11.0, z, 0, 0.0)
		r.step()
		held_seen = held_seen or r.state() == &"held"
		# Coming at it or in it (not yet out of the band on the far side): the doorway must be open, not even a tick shut.
		if z > 12.0 - Kind.BAND_ACROSS - Kind.RESIDENT_R and r.shut():
			shut_on = true
	t.check(held_seen, "the Temp coming at the doorway as the buzzer ends: held")
	t.check(not shut_on, "the doorway is never shut, not for a tick, while the Temp comes at it or stands in it")
	# Somebody already in the band on the floor's first tick: the first lock is not made; the door starts open.
	var f := Bench.new(_rec(6.0))
	f.players = [_who("a", 11.8, 12.6)]
	f.step()
	t.check(not f.shut() and f.state() != &"red", "somebody in the doorway on the first tick: it starts open (%s)" % f.state())
	# A crewmate just outside the band does not hold it.
	var c := Bench.new(_rec(1.0))
	c.players = [_who("a", 11.0, 13.9)]
	c.until(&"warn", 20.0)
	c.run(Kind.WARN + DT)
	t.eq(c.state(), &"shutting", "a crewmate a step back from the doorway does not hold it")

## A badge door of an Annex run, stepped until it is `state`; returns [rules, state, record] or [].
static func _run_until(seed: String, state: StringName) -> Array:
	var rs: Array = _annex_run(seed, ["badge_doors"])
	var r: HostRules = rs[0]
	var s: Run.RunState = rs[1]
	for _k in 1200:
		s = r.step(s, _inputs(s, {}), DT).state
		var recs := _records(s)
		if not recs.is_empty() and recs[0]["state"] == state:
			return [r, s, recs[0]]
	return []

func test_shut_blocks_walking(t: T) -> void:
	for st: StringName in [&"red", &"green"]:
		var got := _run_until("dg2-walk", st)
		if not t.check(not got.is_empty(), "the door reaches %s" % st):
			continue
		var s: Run.RunState = got[1]
		var d := _door_of(got[2])
		var cs := float(s.plan.cell_size)
		var from := Move.Body.make((d.ax + 0.5) * cs, (d.ay + 0.5) * cs, d.level, d.level * Move.LEVEL_HEIGHT)
		var to := Move.cell_of(s.plan, Run.move_in_run(s, from, (d.bx - d.ax) * cs, (d.by - d.ay) * cs, 0.3))
		if st == &"red":
			t.check(to.x == d.ax and to.y == d.ay, "shut: a body walked at the doorway stays on its side")
		else:
			t.check(to.x == d.bx and to.y == d.by, "open: it walks through")

## Lonely.company with the doors in `shut` closed, as sim/run.gd builds its line block.
static func _company(plan: Floor.FloorPlan, a: Move.Body, b: Move.Body, shut: Array) -> bool:
	var dfl := DangerFx.DangerFloor.new()
	dfl.doors = shut
	var cs := float(plan.cell_size)
	var block := func(p: Move.Body, q: Move.Body) -> bool:
		return p.level == q.level and DangerFx.line_blocked(dfl, p.level, p.x, p.z, q.x, q.z, cs)
	return Lonely.company(plan, Lonely.Person.make("a", a, 1.65, true), Lonely.Person.make("b", b, 1.65, true), block)

func test_shut_blocks_the_line_not_the_eight_metres(t: T) -> void:
	# A badge door with a room deep enough behind it for a line of more than 8 m through the doorway.
	var found := false
	for i in 20:
		if found:
			break
		var out: Array = _place_for("dg2-sight-%d" % i, 2)
		var plan: Floor.FloorPlan = out[0]
		var cs := float(plan.cell_size)
		for r: Dictionary in out[1]:
			var d := _door_of(r)
			var ka := Floor.cell_at(plan, d.level, d.ax, d.ay)
			var corr := Vector2i(d.ax, d.ay) if ka == Floor.CORRIDOR else Vector2i(d.bx, d.by)
			var room := Vector2i(d.bx, d.by) if ka == Floor.CORRIDOR else Vector2i(d.ax, d.ay)
			var into := room - corr
			var deep := room
			var k := 0
			while k < 4 and Floor.can_step_xy(plan, d.level, deep.x, deep.y, d.level, deep.x + into.x, deep.y + into.y):
				deep += into
				k += 1
			if k < 3:
				continue
			var y := d.level * Move.LEVEL_HEIGHT
			var a := Move.Body.make((corr.x + 0.5) * cs, (corr.y + 0.5) * cs, d.level, y)
			var b := Move.Body.make((deep.x + 0.5) * cs, (deep.y + 0.5) * cs, d.level, y)
			if Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) <= Lonely.COMPANY_NEAR + 0.01:
				continue
			var shut := [[d.level, d.ax, d.ay, d.bx, d.by, 99.0, 0]]
			found = true
			t.check(_company(plan, a, b, []), "open: two players %.1f m apart through the doorway are company" % Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)))
			t.check(not _company(plan, a, b, shut), "shut: they are not")
			# Shut with the base's resident_passes (how this kind shuts every door): the Temp may walk it, but nobody sees
			# through it: not the two players, not the Temp's chase line.
			var shut_p := [[d.level, d.ax, d.ay, d.bx, d.by, 99.0, 0, true]]
			t.check(not _company(plan, a, b, shut_p), "shut so the Temp may pass: still no line between the two players")
			var dfl_p := DangerFx.DangerFloor.new()
			dfl_p.doors = shut_p
			t.check(DangerFx.line_blocked(dfl_p, d.level, a.x, a.z, b.x, b.z, cs) and DangerFx.hides_resident(dfl_p, b, a, 0.0, cs), "and no line for sight or a resident's chase through it")
			# A step either side of the shut door: still company (8 m through walls is the Temp's rule, untouched).
			var m := Vector2(float(r["x"]), float(r["z"]))
			var dir := Vector2(into) * 0.6
			var a2 := Move.Body.make(m.x - dir.x, m.y - dir.y, d.level, y)
			var b2 := Move.Body.make(m.x + dir.x, m.y + dir.y, d.level, y)
			t.check(_company(plan, a2, b2, shut), "shut: a step either side of the door they are still company")
			break
	t.check(found, "a badge door with a room deep behind it was found")

func test_lonely_unchanged_elsewhere(t: T) -> void:
	# Every badge door of a floor shut: random pairs of players. Company changes only for a pair more than 8 m apart
	# whose straight line crosses a shut door; every other pair gets today's answer.
	var out: Array = _place_for("dg2-lonely", 3)
	var plan: Floor.FloorPlan = out[0]
	var shut: Array = []
	for r: Dictionary in out[1]:
		var d := _door_of(r)
		shut.append([d.level, d.ax, d.ay, d.bx, d.by, 99.0, 0])
	var dfl := DangerFx.DangerFloor.new()
	dfl.doors = shut
	var cells: Array[Floor.Pos] = []
	for level in 2:
		for y in plan.height:
			for x in plan.width:
				if Floor.is_walkable(plan, level, x, y) and Floor.cell_at(plan, level, x, y) != Floor.STAIR:
					cells.append(Floor.Pos.make(level, x, y))
	var rng := Rng.make_rng("dg2-pairs")
	var cs := float(plan.cell_size)
	var changed := 0
	var wrong := 0
	var pairs := 300 if not t.quick else 120
	for _i in pairs:
		var p: Floor.Pos = cells[int(rng.next() * cells.size())]
		var q: Floor.Pos = cells[int(rng.next() * cells.size())]
		var roll := rng.next()
		if roll < 0.3 and not shut.is_empty():
			# A pair straddling a badge door: one in front of it, one somewhere in a straight line beyond.
			var e: Array = shut[int(rng.next() * shut.size())]
			var dx := int(e[3]) - int(e[1])
			var dy := int(e[4]) - int(e[2])
			var back := rng.int_in(0, 2)
			var on := rng.int_in(0, 5)
			p = Floor.Pos.make(int(e[0]), int(e[1]) - dx * back, int(e[2]) - dy * back)
			q = Floor.Pos.make(int(e[0]), int(e[3]) + dx * on, int(e[4]) + dy * on)
			if not Floor.is_walkable(plan, p.level, p.x, p.y) or not Floor.in_bounds(plan, q.x, q.y) or not Floor.is_walkable(plan, q.level, q.x, q.y):
				p = Floor.Pos.make(int(e[0]), int(e[1]), int(e[2]))
				q = Floor.Pos.make(int(e[0]), int(e[3]), int(e[4]))
		elif roll < 0.65:
			q = Floor.Pos.make(p.level, clampi(p.x + rng.int_in(-5, 5), 0, plan.width - 1), clampi(p.y + rng.int_in(-5, 5), 0, plan.height - 1))
			if not Floor.is_walkable(plan, q.level, q.x, q.y):
				q = p
		var a := Move.Body.make((p.x + 0.2 + rng.next() * 0.6) * cs, (p.y + 0.2 + rng.next() * 0.6) * cs, p.level, p.level * Move.LEVEL_HEIGHT)
		var b := Move.Body.make((q.x + 0.2 + rng.next() * 0.6) * cs, (q.y + 0.2 + rng.next() * 0.6) * cs, q.level, q.level * Move.LEVEL_HEIGHT)
		var today := _company(plan, a, b, [])
		var now := _company(plan, a, b, shut)
		if today != now:
			changed += 1
			var far := a.level != b.level or Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) > Lonely.COMPANY_NEAR
			if not (far and DangerFx.line_blocked(dfl, a.level, a.x, a.z, b.x, b.z, cs)):
				wrong += 1
	t.note("%d pairs, %d changed by a shut door" % [pairs, changed])
	t.eq(wrong, 0, "no pair changes but one more than 8 m apart across a shut door")
	if not t.quick:
		t.check(changed > 0, "some pairs across a shut door did change (not vacuous)")
	t.eq(Lonely.COMPANY_NEAR, 8.0, "the Temp's 8 m through walls is untouched")
	t.eq(Lonely.COMPANY_LINE, 20.0, "and its 20 m line")

# --- 5. the Temp badges through ------------------------------------------------------------------------------------

func test_temp_badges_through(t: T) -> void:
	var b := Bench.new(_rec(25.0))
	b.step()
	t.check(b.shut(), "the door starts shut")
	# The Temp walks straight at the doorway from 12 m on the room side at its chase speed, through, and on 12 m. The
	# door opens as it comes within the badge reach (never under its walk's planning reach) and is open every tick it
	# is within that reach, so its walk never meets a shut leaf and never stalls in front of one.
	var reach := Kind.badge_of(null, 2.0)
	var z := 12.0 + reach + 4.0
	var opened_at_d := -1.0
	var badged := false
	var blocked := false
	while z > 12.0 - reach - 4.0:
		z -= Lonely.CHASE_SPEED * DT
		b.resident = Move.Body.make(11.0, z, 0, 0.0)
		var was: StringName = b.state()
		b.step()
		if opened_at_d < 0.0 and b.state() == &"opening" and was != &"opening":
			opened_at_d = absf(z - 12.0)
			badged = float((b.rec["n"] as Array)[7]) > 0.5
		if absf(z - 12.0) < reach - 0.01 and b.shut():
			blocked = true
	t.eq(reach, 2.5, "the badge reach is 2.5 m (the spec's 2 m plus the Temp's body, so it is never drawn in the sliding leaf)")
	t.check(reach >= Lonely.CHASE_SPEED * Kind.SLIDE + Kind.RESIDENT_R, "the leaf is out of the way before the Temp's body reaches it at its chase speed (%.2f >= %.2f)" % [reach, Lonely.CHASE_SPEED * Kind.SLIDE + Kind.RESIDENT_R])
	t.check(opened_at_d > reach - Lonely.CHASE_SPEED * DT - 1e-4 and opened_at_d <= reach + 1e-4, "it opens for the Temp as it comes within %.1f m (at %.2f m)" % [reach, opened_at_d])
	t.check(badged, "the opening is marked as the Temp's badge (the reader's accept beep on every screen)")
	t.check(not blocked, "the doorway is open every tick the Temp is within the reach")
	b.resident = Move.Body.make(11.0, 12.0 - reach - 6.0, 0, 0.0)
	t.check(b.until(&"shutting", 5.0), "it shuts again once the Temp is past and away")
	# Standing still within the reach of a shut door: it opens and stays open while it stands there.
	var c := Bench.new(_rec(25.0))
	c.resident = Move.Body.make(11.0, 12.0 + reach - 1.0, 0, 0.0)
	c.run(12.0)
	t.check(not c.shut() and c.state() == &"held", "the Temp standing near a shut door: open, held (%s)" % c.state())
	t.eq(float((c.rec["n"] as Array)[7]), 1.0, "held for the Temp alone: the record says so (screens show a plain open door)")
	# A crewmate steps into the band: the cause is a body now; they leave: the Temp's badge again.
	c.players = [_who("a", 11.0, 12.3)]
	c.step()
	t.eq(float((c.rec["n"] as Array)[7]), 0.0, "a body in the doorway: the hold is the body's")
	c.players = [_who("a", 11.0, 20.0)]
	c.step()
	t.eq(float((c.rec["n"] as Array)[7]), 1.0, "the body gone, the Temp still near: the Temp's again")
	# Beyond the reach: the door keeps its own cycle.
	var f := Bench.new(_rec(25.0))
	f.resident = Move.Body.make(11.0, 12.0 + reach + 1.0, 0, 0.0)
	f.run(3.0)
	t.eq(f.state(), &"red", "the Temp beyond the reach: the door stays shut")
	# Without the base letting it read the resident, nothing opens.
	var e := Bench.new(_rec(25.0))
	e.run(1.0)
	t.eq(e.state(), &"red", "no resident to read: the cycle alone")

func test_temp_badges_through_in_a_run(t: T) -> void:
	# A real run with the Temp on Lonely and resident navigation on (the game's rooms): a lonely player stands still in
	# the corridor in front of a shut badge door; the Temp hunts from deep in the room behind it, beyond the badge
	# reach, with the door shut when it plans. Its walk never meets the shut leaf (the doors are shut with the base's
	# resident_passes); the door opens for it at the badge reach; it reaches the doorway and passes; it is never frozen
	# short of the door, so a player standing still behind a shut door cannot pin it in place.
	var tried := 0
	var proved := 0
	var seeds := 6 if t.quick else 16
	# Each seed from every depth the room allows, one to three cells past the door's room cell (3, 5, 7 m): from 5 m
	# the door lies inside the walk's first planned leg (sim/follow.gd plans four cells at a time), the stall's case.
	for i in seeds * 3:
		var seed := "dg2-temp-%d" % (i / 3 + 1)
		var depth := i % 3 + 1
		var ids: Array[String] = ["a"]
		var r := HostRules.new(true, 1, [&"annex"], false, false, true)
		r.dangers = Dangers.resolve(["badge_doors"])
		var s := r.prepare(Run.with_lonely(Run.create_run(seed, ids, [&"annex"], false, false, true)))
		s = Run.with_resident_navigation(s)
		# Step until the first door has just shut, with 8 s or more to go.
		var rec := {}
		for _k in 1200:
			s = r.step(s, _inputs(s, {}), DT).state
			var recs := _records(s)
			if not recs.is_empty() and recs[0]["state"] == &"red" and float((recs[0]["n"] as Array)[4]) >= 8.0:
				rec = recs[0]
				break
		if rec.is_empty():
			continue
		var plan := s.plan
		var d := _door_of(rec)
		var cs := float(plan.cell_size)
		var ka := Floor.cell_at(plan, d.level, d.ax, d.ay)
		var corr := Vector2i(d.ax, d.ay) if ka == Floor.CORRIDOR else Vector2i(d.bx, d.by)
		var room := Vector2i(d.bx, d.by) if ka == Floor.CORRIDOR else Vector2i(d.ax, d.ay)
		var into := room - corr
		var start := room
		var ok := true
		for k in depth:
			var nxt := start + into
			if not Floor.is_walkable(plan, d.level, nxt.x, nxt.y) or Floor.room_id_at(plan, d.level, nxt.x, nxt.y) != Floor.room_id_at(plan, d.level, room.x, room.y):
				ok = false
				break
			start = nxt
		if not ok:
			continue
		var y := d.level * Move.LEVEL_HEIGHT
		var prey := Move.Body.make((corr.x + 0.5) * cs, (corr.y + 0.5) * cs, d.level, y)
		s = s.copy()
		s.phase = &"away"
		s.call = null
		s.blink = null
		s.lure = false
		var players: Array[Run.RunPlayer] = []
		for p in s.players:
			var np := p.copy()
			np.body = prey
			np.aboard = false
			players.append(np)
		s.players = players
		var o := s.orderly.copy()
		o.body = Move.Body.make((start.x + 0.5) * cs, (start.y + 0.5) * cs, d.level, y)
		o.yaw = atan2(float(-into.x), float(-into.y))
		o.mode = &"hunting"
		o.lonely_phase = &"lurk"
		o.stand_left = 0.0
		o.replan_in = 0.0
		o.path = []
		s.orderly = o
		tried += 1
		var badged_at := -1.0
		var against := false
		var reached := false
		var still_for := 0.0
		var frozen := 0.0
		var mid := Vector2(float(rec["x"]), float(rec["z"]))
		var start_d := Vector2(o.body.x, o.body.z).distance_to(mid)
		var last := Vector2(o.body.x, o.body.z)
		for _k in roundi(12.0 / DT):
			var res := r.step(s, _inputs(s, {"a": prey}), DT)
			s = res.state
			var cur: Dictionary = _records(s)[0]
			var b := s.orderly.body
			var here := Vector2(b.x, b.z)
			var dist := here.distance_to(mid)
			if badged_at < 0.0 and cur["state"] == &"opening" and float((cur["n"] as Array)[7]) > 0.5:
				badged_at = dist
			var shut := false
			for e: Array in (s.dangers as DangerFx.DangerFloor).doors:
				if int(e[0]) == d.level and ((int(e[1]) == d.ax and int(e[2]) == d.ay and int(e[3]) == d.bx and int(e[4]) == d.by) or (int(e[1]) == d.bx and int(e[2]) == d.by and int(e[3]) == d.ax and int(e[4]) == d.ay)):
					shut = true
			if shut and dist < 0.7 and b.level == d.level:
				against = true
			# Frozen: hunting, not yet at the doorway, not moving.
			if not reached and s.orderly.mode == &"hunting" and here.distance_to(last) < 0.001:
				still_for += DT
				frozen = maxf(frozen, still_for)
			else:
				still_for = 0.0
			last = here
			if dist <= 0.6:
				reached = true
			if reached and s.orderly.mode != &"hunting":
				break
			if reached and dist > 1.5:
				break
		t.note("%s: from %.1f m, badged at %.2f m, reached the doorway %s, longest stand short of it %.2f s, against the shut leaf %s; ends %s %s" % [seed, start_d, badged_at, reached, frozen, against, str(s.orderly.mode), str(s.orderly.lonely_phase)])
		t.check(not against, "%s: the Temp never stands against a shut badge door" % seed)
		t.check(frozen < 0.5, "%s: the Temp is never frozen short of the door (stood %.2f s)" % [seed, frozen])
		t.check(badged_at > 0.0 and badged_at <= Kind.BADGE + Lonely.CHASE_SPEED * DT + 1e-3, "%s: the door opens for it at the badge reach (%.2f m)" % [seed, badged_at])
		t.check(reached, "%s: it reaches the doorway and passes" % seed)
		if badged_at > 0.0 and reached and frozen < 0.5 and not against:
			proved += 1
	t.check(tried >= seeds and proved == tried, "the Temp badged through at %.1f m and passed in every run (%d of %d tries)" % [Kind.BADGE, proved, tried])

## A real Annex run (Lonely, resident navigation, one player, so always lonely) whose first badge door has just shut
## with 8 s or more to go; the player stands in the corridor cell in front of it and the Temp hunts from two cells
## deep in the room behind it, facing the doorway, the player straight ahead through it about 6 m off. With
## `open_door` the base's closed doors are cleared (the control: the same scene with the doorway open).
## Returns [rules, state, record, door, prey body] or [].
static func _chase_scene(seed: String, open_door: bool) -> Array:
	var ids: Array[String] = ["a"]
	var r := HostRules.new(true, 1, [&"annex"], false, false, true)
	r.dangers = Dangers.resolve(["badge_doors"])
	var s := r.prepare(Run.with_lonely(Run.create_run(seed, ids, [&"annex"], false, false, true)))
	s = Run.with_resident_navigation(s)
	var rec := {}
	for _k in 1200:
		s = r.step(s, _inputs(s, {}), DT).state
		var recs := _records(s)
		if not recs.is_empty() and recs[0]["state"] == &"red" and float((recs[0]["n"] as Array)[4]) >= 8.0:
			rec = recs[0]
			break
	if rec.is_empty():
		return []
	var plan := s.plan
	var d := _door_of(rec)
	var cs := float(plan.cell_size)
	var ka := Floor.cell_at(plan, d.level, d.ax, d.ay)
	var corr := Vector2i(d.ax, d.ay) if ka == Floor.CORRIDOR else Vector2i(d.bx, d.by)
	var room := Vector2i(d.bx, d.by) if ka == Floor.CORRIDOR else Vector2i(d.ax, d.ay)
	var into := room - corr
	var start := room + into * 2
	if not Floor.is_walkable(plan, d.level, start.x, start.y) or Floor.room_id_at(plan, d.level, start.x, start.y) != Floor.room_id_at(plan, d.level, room.x, room.y):
		return []
	var y := d.level * Move.LEVEL_HEIGHT
	var prey := Move.Body.make((corr.x + 0.5) * cs, (corr.y + 0.5) * cs, d.level, y)
	s = s.copy()
	s.phase = &"away"
	s.call = null
	s.blink = null
	s.lure = false
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		np.body = prey
		np.aboard = false
		players.append(np)
	s.players = players
	var o := s.orderly.copy()
	o.body = Move.Body.make((start.x + 0.5) * cs, (start.y + 0.5) * cs, d.level, y)
	o.yaw = atan2(float(-into.x), float(-into.y))
	o.mode = &"hunting"
	o.lonely_phase = &"lurk"
	o.stand_left = 0.0
	o.replan_in = 0.0
	o.path = []
	s.orderly = o
	# Turned to face the player (whichever of the four ways the rule's own sight says is its face).
	var person := Lonely.Person.make("a", prey, 1.65, true)
	for q in 4:
		o.yaw = q * PI * 0.5
		if Lonely.sees(plan, o, person):
			break
	if open_door:
		(s.dangers as DangerFx.DangerFloor).doors = []
	return [r, s, rec, d, prey]

func test_temp_never_chases_through_a_shut_door(t: T) -> void:
	# The lead's ruling: a shut badge door blocks the Temp's line of chase. The same scene twice: with the doorway open
	# the Temp starts its chase at once (the player is in its face, 6 m off, in a clear line); with it shut it never
	# starts one while the door stands shut between them, and only after it has badged the door open.
	var tried := 0
	for seed: String in ["dg2-temp-1", "dg2-temp-2", "dg2-temp-3", "dg2-temp-4", "dg2-temp-5", "dg2-temp-6"]:
		var open_sc := _chase_scene(seed, true)
		var shut_sc := _chase_scene(seed, false)
		if open_sc.is_empty() or shut_sc.is_empty():
			continue
		tried += 1
		# Open: a chase within the first few ticks.
		var r: HostRules = open_sc[0]
		var s: Run.RunState = open_sc[1]
		var prey: Move.Body = open_sc[4]
		var open_chase := -1.0
		for _k in roundi(1.0 / DT):
			var res := r.step(s, _inputs(s, {"a": prey}), DT)
			s = res.state
			for e in res.events:
				if e["type"] == "chaseStarted" and open_chase < 0.0:
					open_chase = float(e["t"])
		t.check(open_chase >= 0.0, "%s, doorway open: the Temp chases the player in its face at once" % seed)
		# The rule's own sight, in the shut scene's geometry: with the door shut it neither sees the player to start a
		# chase nor keeps a line to them; open, it does both.
		var ss: Run.RunState = shut_sc[1]
		var sd: Floor.Door = shut_sc[3]
		var person := Lonely.Person.make("a", shut_sc[4], 1.65, true)
		var sdfl: DangerFx.DangerFloor = ss.dangers
		var scs := float(ss.plan.cell_size)
		var block := func(p: Move.Body, q: Move.Body) -> bool:
			return p.level == q.level and DangerFx.line_blocked(sdfl, p.level, p.x, p.z, q.x, q.z, scs)
		t.check(not sdfl.doors.is_empty(), "%s: the door is shut in the scene" % seed)
		t.check(Lonely.sees(ss.plan, ss.orderly, person) and Lonely.line_to(ss.plan, ss.orderly, person), "%s: through the open doorway it sees the player" % seed)
		t.check(not Lonely.sees(ss.plan, ss.orderly, person, block) and not Lonely.line_to(ss.plan, ss.orderly, person, block), "%s: through the shut door it does not (sees, line_to)" % seed)
		# In the run, the base's own wiring: the same scene with the door shut and nothing to open it (its record taken
		# off the floor, so it stays shut until its own time): the Temp, facing the player through the shut leaf, never
		# starts a chase.
		var held_sc := _chase_scene(seed, false)
		var hr: HostRules = held_sc[0]
		var hs: Run.RunState = held_sc[1]
		(hs.dangers as DangerFx.DangerFloor).records = []
		var held_through := 0
		for _k in roundi(2.0 / DT):
			var hdoors: Array = (hs.dangers as DangerFx.DangerFloor).doors.duplicate(true)
			var res := hr.step(hs, _inputs(hs, {"a": prey}), DT)
			hs = res.state
			var htmp := DangerFx.DangerFloor.new()
			htmp.doors = hdoors
			for e in res.events:
				var hat: Move.Body = e.get("at") if e["type"] == "chaseStarted" else null
				if hat != null and DangerFx.line_blocked(htmp, hat.level, hat.x, hat.z, prey.x, prey.z, float(hs.plan.cell_size)):
					held_through += 1
			if hs.orderly.lonely_phase == &"chase" and DangerFx.line_blocked(htmp, hs.orderly.body.level, hs.orderly.body.x, hs.orderly.body.z, prey.x, prey.z, float(hs.plan.cell_size)) and hs.orderly.lonely_lost <= 0.0:
				held_through += 1
		t.check(not (hs.dangers as DangerFx.DangerFloor).doors.is_empty(), "%s: the door is still shut after 2 s" % seed)
		t.check(held_through == 0, "%s, door shut and kept shut: the Temp facing the player through it never starts a chase through it (%d)" % [seed, held_through])
		# Shut: no chase through the door; every chase it does start has a line that no shut door cuts.
		r = shut_sc[0]
		s = shut_sc[1]
		prey = shut_sc[4]
		var d: Floor.Door = shut_sc[3]
		var cs := float(s.plan.cell_size)
		var opened := -1.0
		var chased := -1.0
		var through := 0
		for _k in roundi(8.0 / DT):
			var dfl: DangerFx.DangerFloor = s.dangers
			var doors_before: Array = dfl.doors.duplicate(true)
			var res := r.step(s, _inputs(s, {"a": prey}), DT)
			s = res.state
			var cur: Dictionary = _records(s)[0]
			if opened < 0.0 and cur["state"] == &"opening":
				opened = s.t
			if s.orderly.lonely_phase == &"chase" and opened < 0.0 and DangerFx.line_blocked(dfl, d.level, s.orderly.body.x, s.orderly.body.z, prey.x, prey.z, cs):
				through += 1
			for e in res.events:
				if e["type"] == "chaseStarted":
					if chased < 0.0:
						chased = float(e["t"])
					var at: Move.Body = e["at"]
					var tmp := DangerFx.DangerFloor.new()
					tmp.doors = doors_before
					if DangerFx.line_blocked(tmp, at.level, at.x, at.z, prey.x, prey.z, cs):
						through += 1
		t.note("%s: open, chase at %.2f; shut, badged open at %.2f, chase at %.2f" % [seed, open_chase, opened, chased])
		t.eq(through, 0, "%s, doorway shut: the Temp never starts or holds a chase through the shut door" % seed)
		t.check(chased < 0.0 or (opened >= 0.0 and chased >= opened - 1e-4), "%s: its chase starts only once the door has opened (%.2f, opened %.2f)" % [seed, chased, opened])
		t.check(opened >= 0.0, "%s: the door opens for the Temp as it comes (%.2f, scene at %.2f)" % [seed, opened, ss.t])
	t.check(tried >= 2, "scenes tried: %d" % tried)

# --- 6. passive --------------------------------------------------------------------------------------------------

func test_passive_never_downs(t: T) -> void:
	# The bench: over many cycles with crewmates in and out of the doorway, the kind asks for its doorway and nothing else.
	var b := Bench.new(_rec(2.0))
	var w := _who("a", 11.0, 16.0)
	var lying := _who("b", 11.2, 12.4, true)
	b.players = [w, lying]
	var visited := {}
	for i in roundi(200.0 / DT):
		# One walks through the doorway every few seconds; one lies in it for a while every 30 s.
		w.body = Move.Body.make(11.0, 12.0 + 4.0 * sin(b.t * 0.9), 0, 0.0)
		lying.body = Move.Body.make(11.2, 12.4 if fmod(b.t, 30.0) >= 5.0 and fmod(b.t, 30.0) < 12.0 else 20.0, 0, 0.0)
		b.step()
		visited[b.state()] = true
	t.check(visited.has(&"held") and visited.has(&"shutting") and visited.has(&"chirp"), "the bench saw holds, shuts and opens: %s" % str(visited.keys()))
	var ops := {}
	for o: Array in b.ops:
		ops[o[1]] = true
	var only := true
	for k: StringName in ops:
		if k != &"close_edge" and k != &"open_edge" and k != &"push":
			only = false
	t.check(only, "it asks only to shut and open its doorway, and to put back whoever is in the shut leaf's way: %s" % str(ops.keys()))
	# Every push was asked while the doorway was shut, for a body in the leaf's way (the bench has no walk model, so
	# the walker goes straight into it), never for the one lying down.
	var bad_push := 0
	for pu: Array in b.pushes:
		if not bool(pu[4]) or str(pu[1]) != "a":
			bad_push += 1
	t.check(b.pushes.size() > 0 and bad_push == 0, "%d pushes, every one while shut and for the walker in the leaf (%d not)" % [b.pushes.size(), bad_push])
	# A real Annex run with the Temp on: bots walk the floor for a while; no danger ever touches a player.
	var ids: Array[String] = ["a", "b", "c"]
	var rs: Array = _annex_run("dg2-passive", ["badge_doors"], ids)
	var r: HostRules = rs[0]
	var s: Run.RunState = rs[1]
	var bots: Array = []
	for n in ids.size():
		bots.append(Bot.create_bot(s.plan, ids[n], "dg2-passive:bots", 0.2 + 0.3 * n))
	var touched := 0
	var shuts := 0
	var chases := 0
	var through := 0
	for _k in roundi((40.0 if t.quick else 120.0) / DT):
		var ins: Array[Run.PlayerInput] = []
		for n in ids.size():
			var p := s.players[n]
			if p.status == &"ok":
				var bot: Bot.Bot = bots[n]
				Bot.step_bot(s.plan, bot, DT, s.orderly.body)
				ins.append(Run.PlayerInput.make(p.id, bot.body, 1.65, bot.yaw, bot.pitch, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG))
		var doors_before: Array = (s.dangers as DangerFx.DangerFloor).doors.duplicate(true) if s.dangers != null else []
		var res := r.step(s, ins, DT)
		s = res.state
		for e in res.events:
			var ty := str(e["type"])
			if ty == "chaseStarted":
				chases += 1
				var at: Move.Body = e["at"]
				var prey_body: Move.Body = null
				for p in s.players:
					if p.id == str(e["playerId"]):
						prey_body = p.body
				var tmp := DangerFx.DangerFloor.new()
				tmp.doors = doors_before
				if prey_body != null and DangerFx.line_blocked(tmp, at.level, at.x, at.z, prey_body.x, prey_body.z, float(s.plan.cell_size)):
					through += 1
			if ty in ["dangerPinned", "dangerStumble", "dangerHold", "dangerBlind", "dangerNoise"]:
				touched += 1
			if ty == "dangerDoor" and not bool(e["open"]):
				shuts += 1
			if ty == "downed" and str(e.get("by", "")) == "danger":
				touched += 1
	var dfl: DangerFx.DangerFloor = s.dangers
	t.eq(touched, 0, "no danger event touched a player")
	t.check(dfl.pins.is_empty() and dfl.fx.is_empty(), "nobody pinned, held or blinded")
	t.check(shuts > 0, "the doors shut during the run (%d)" % shuts)
	t.note("%d chases started in the run" % chases)
	t.eq(through, 0, "of %d chases the Temp started, none was through a shut door" % chases)

# --- 7. sound and screen -----------------------------------------------------------------------------------------

const KindView = preload("res://client/dangers/kind_view.gd")

## Every door cue: [name, stream, category].
static func _cues() -> Array:
	return [["buzz", View.buzz_stream(Kind.WARN), View.CAT_FAR], ["buzz after a hold", View.buzz_stream(Kind.HOLD_CLEAR), View.CAT_FAR],
		["shut", View.shut_stream(Kind.SLIDE), View.CAT_FAR], ["chirp", View.chirp_stream(), View.CAT_FAR],
		["clack", View.clack_stream(Kind.SLIDE), View.CAT_FAR], ["badge", View.badge_stream(), View.CAT_FAR],
		["beep", View.beep_stream(), View.CAT_NEAR], ["denied", View.denied_stream(), View.CAT_NEAR],
		["bump", View.bump_stream(), View.CAT_NEAR]]

## The stream's samples as floats.
static func _samples(w: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w.data.size() / 2)
	for i in out.size():
		out[i] = w.data.decode_s16(i * 2) / 32768.0
	return out

## A biquad over `x` ([b0, b1, b2, a1, a2], a0 normalised to 1).
static func _biquad(x: PackedFloat32Array, c: Array) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	y.resize(x.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in x.size():
		var v: float = c[0] * x[i] + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
		x2 = x1
		x1 = x[i]
		y2 = y1
		y1 = v
		y[i] = v
	return y

## Loudness the way the ear weights it (ITU-R BS.1770 K-weighting at the stream's own rate: the high shelf and the
## high pass, then the mean square), in LUFS, over the whole stream (these streams hold no silence to gate).
static func _lufs(w: AudioStreamWAV) -> float:
	return _lufs_x(_samples(w), float(w.mix_rate))

## The same, through a wall as the base plays a kind's sound behind one (kind_view.gd: a low-pass at
## MUFFLED_CUTOFF_HZ, RBJ Q 0.707 here, and MUFFLED_GAIN).
static func _lufs_through_wall(w: AudioStreamWAV) -> float:
	var fs := float(w.mix_rate)
	var w0 := TAU * KindView.MUFFLED_CUTOFF_HZ / fs
	var al := sin(w0) / (2.0 * 0.7071)
	var a0 := 1.0 + al
	var c := [(1.0 - cos(w0)) / 2.0 / a0, (1.0 - cos(w0)) / a0, (1.0 - cos(w0)) / 2.0 / a0, -2.0 * cos(w0) / a0, (1.0 - al) / a0]
	return _lufs_x(_biquad(_samples(w), c), fs) + linear_to_db(KindView.MUFFLED_GAIN)

static func _lufs_x(x: PackedFloat32Array, fs: float) -> float:
	var k := tan(PI * 1681.974450955533 / fs)
	var vh := pow(10.0, 3.999843853973347 / 20.0)
	var vb := pow(vh, 0.4996667741545416)
	var q := 0.7071752369554196
	var a0 := 1.0 + k / q + k * k
	var shelf := [(vh + vb * k / q + k * k) / a0, 2.0 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0]
	k = tan(PI * 38.13547087602444 / fs)
	q = 0.5003270373238773
	a0 = 1.0 + k / q + k * k
	var hp := [1.0, -2.0, 1.0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0]
	var y := _biquad(_biquad(x, shelf), hp)
	var sum := 0.0
	for v in y:
		sum += v * v
	return -0.691 + 10.0 * log(sum / maxf(1.0, y.size())) / log(10.0)

## The true peak (dBFS): the samples upsampled four times through a windowed sinc, the largest magnitude.
static func _true_peak_db(w: AudioStreamWAV) -> float:
	var x := _samples(w)
	var taps := 16
	var peak := 0.0
	for i in x.size():
		peak = maxf(peak, absf(x[i]))
		for ph: float in [0.25, 0.5, 0.75]:
			var acc := 0.0
			for j in range(-taps + 1, taps + 1):
				var n := i + j
				if n < 0 or n >= x.size():
					continue
				var d: float = float(j) - ph
				var sinc := sin(PI * d) / (PI * d)
				var win := 0.5 + 0.5 * cos(PI * d / float(taps))
				acc += x[n] * sinc * win
			peak = maxf(peak, absf(acc))
	return linear_to_db(peak) if peak > 0.0 else -INF

func test_sounds_in_the_mix(t: T) -> void:
	# Every cue sits in its category's loudness band (kind_view.measure: no clipped sample, peak at most -1 dBFS).
	for c: Array in _cues():
		var m := KindView.measure(c[1])
		t.note("%s: loudness %.1f dBFS, peak %.1f dBFS, %d clipped (%s)" % [c[0], float(m["loud_db"]), float(m["peak_db"]), int(m["clipped"]), c[2]])
		t.check(KindView.in_band(m, c[2]), "%s sits in the %s band %s (loudness %.1f, peak %.1f, clipped %d)" % [c[0], c[2], str(KindView.BANDS[c[2]]), float(m["loud_db"]), float(m["peak_db"]), int(m["clipped"])])
	# The buzzer is never louder than the Temp's stapler heard through a wall. The made-in-code click is as loud as the
	# recorded staples (client/temp_view.gd: it plays CLICK_DB over the base, they CLICK_REC_DB, matched to the voice),
	# and a wall takes it down by MUFFLED_GAIN. Loudness against loudness, both played at the base level plus their trim.
	var click := float(KindView.measure(TempView.click_stream())["loud_db"]) + TempView.CLICK_DB
	var through := click + linear_to_db(TempView.MUFFLED_GAIN)
	var buzz := float(KindView.measure(View.buzz_stream(Kind.WARN))["loud_db"])
	t.note("stapler click %.1f dB at its hand, %.1f through a wall; buzzer %.1f" % [click, through, buzz])
	t.check(float(KindView.measure(View.beep_stream())["loud_db"]) <= click - 6.0, "the held beep is at least 6 dB under the stapler")
	# By the ear's weighting (LUFS, K-weighted), against the voice V = -16.1: the buzzer is a warning that must carry,
	# V-12 to V-5, and it is no louder than the stapler at its hand.
	var buzz_lufs := _lufs(View.buzz_stream(Kind.WARN))
	var click_lufs := _lufs(TempView.click_stream()) + TempView.CLICK_DB
	t.note("K-weighted: buzzer %.1f LUFS, stapler click at its hand %.1f LUFS" % [buzz_lufs, click_lufs])
	t.check(buzz_lufs >= -16.1 - 12.0 and buzz_lufs <= -16.1 - 5.0, "the buzzer, by the ear's weighting, is %.1f LUFS: V-12 to V-5" % buzz_lufs)
	t.check(buzz_lufs <= click_lufs, "and no louder than the stapler at its hand (%.1f, %.1f)" % [buzz_lufs, click_lufs])
	var through_lufs := click_lufs + linear_to_db(TempView.MUFFLED_GAIN)
	t.check(buzz_lufs <= through_lufs, "nor than the stapler heard through a wall (%.1f, %.1f)" % [buzz_lufs, through_lufs])
	# Through a wall or a shut door, as the base now plays it: still heard (above V-20), and still under the stapler
	# heard through the same wall.
	var buzz_wall := _lufs_through_wall(View.buzz_stream(Kind.WARN))
	var click_wall := _lufs_through_wall(TempView.click_stream()) + TempView.CLICK_DB
	t.note("through a wall: buzzer %.1f LUFS, stapler click %.1f LUFS" % [buzz_wall, click_wall])
	t.check(buzz_wall >= -16.1 - 20.0, "the buzzer through a wall is still heard: %.1f LUFS (V-20 or more)" % buzz_wall)
	t.check(buzz_wall <= click_wall, "and under the stapler through the same wall (%.1f, %.1f)" % [buzz_wall, click_wall])
	# No cue's true peak (between the samples) reaches -1 dBFS.
	for c: Array in _cues():
		var tp := _true_peak_db(c[1])
		t.check(tp <= -1.0, "%s: true peak %.2f dBFS, at most -1" % [c[0], tp])
	# The buzzer carries on small speakers from its first moment: in its first 0.3 s, the part above about 300 Hz is
	# within 12 dB of the whole.
	var w := View.buzz_stream(Kind.WARN)
	var lp := 0.0
	var hi := 0.0
	var all := 0.0
	var k := 1.0 - exp(-TAU * 300.0 / View.RATE)
	for i in int(0.3 * View.RATE):
		var x := w.data.decode_s16(i * 2) / 32768.0
		lp += (x - lp) * k
		hi += (x - lp) * (x - lp)
		all += x * x
	var ratio := 10.0 * log(hi / all) / log(10.0)
	t.check(ratio >= -12.0, "the buzzer's first 0.3 s above 300 Hz: %.1f dB of the whole" % ratio)
	t.eq(View.buzz_stream(Kind.WARN).data, View.buzz_stream(Kind.WARN).data, "made the same every time")
	t.check(absf(View.buzz_stream(1.5).get_length() - 1.5) < 0.01, "the buzzer lasts the warn")

## A view in the scene tree, built from `rec` (no level: the pocket on +X).
static func _view(rec: Dictionary) -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	var v: Node3D = View.new()
	tree.root.add_child(v)
	v.build(rec, {})
	return v

static func _players(v: Node) -> Array[AudioStreamPlayer3D]:
	var out: Array[AudioStreamPlayer3D] = []
	for c in v.get_children():
		if c is AudioStreamPlayer3D:
			out.append(c)
	return out

func test_sounds_reach_and_order(t: T) -> void:
	var rec := _rec(4.0)
	rec["since"] = 10.0
	var v := _view(rec)
	rec["state"] = &"warn"
	(rec["n"] as Array)[4] = Kind.WARN
	v.frame(rec, 10.1, 0.016)
	var ps := _players(v)
	t.check(ps.size() == 1 and absf(ps[0].max_distance - 30.0) < 1e-3 and ps[0].max_db == 0.0, "the buzzer reaches 30 m at most and is never over its stream's level (%s)" % str(ps.map(func(p: AudioStreamPlayer3D) -> Array: return [p.max_distance, p.max_db])))
	rec["state"] = &"held"
	rec["since"] = 20.0
	v.frame(rec, 20.1, 0.016)
	var beep: AudioStreamPlayer3D = null
	for p in _players(v):
		if p.stream == View.beep_stream():
			beep = p
	t.check(beep != null and absf(beep.max_distance - 8.0) < 1e-3 and beep.max_db == 0.0, "held: the reader's beep reaches 8 m at most")
	# The Temp's badge, by host time into the opening: the arm rises over RAISE_TIME; the accept beep and the reader's
	# green flash land on the raise (BEEP_AT, the arm more than half up); then the clack; the arm is down again after.
	rec["state"] = &"opening"
	rec["since"] = 30.0
	(rec["n"] as Array)[7] = 1.0
	var n0 := (v.describe()["played"] as Array).size()
	var beep_w := -1.0
	var beep_flash := false
	var order: Array = []
	var peak_w := 0.0
	for i in 12:
		var ht := 30.0 + 0.02 + i * 0.05
		v.frame(rec, ht, 0.05)
		var d: Dictionary = v.describe()
		peak_w = maxf(peak_w, float(d["raise"]))
		var now_played: Array = (d["played"] as Array).slice(n0)
		for p: Array in now_played:
			order.append(p[0])
			if p[0] == &"badge":
				beep_w = float(d["raise"])
				beep_flash = bool(d["flash"])
		n0 = (d["played"] as Array).size()
	t.eq(order, [&"badge", &"clack"], "a badge opening plays the accept beep, then the clack")
	t.check(beep_w >= 0.5 and beep_flash, "the beep lands on the raise (arm %.2f up) with the reader's green flash" % beep_w)
	t.check(peak_w > 0.95, "the arm rises all the way (%.2f)" % peak_w)
	v.frame(rec, 30.0 + View.RAISE_TIME + 0.05, 0.05)
	t.eq(float(v.describe()["raise"]), 0.0, "and is down again after %.1f s" % View.RAISE_TIME)
	t.check(View.RAISE_TIME >= 0.3 and View.RAISE_TIME <= 0.5 and View.BEEP_AT < View.CLACK_AT, "a short raise of about 0.4 s; the beep before the clack")
	var names: Array = []
	rec["since"] = 40.0
	(rec["n"] as Array)[7] = 0.0
	v.frame(rec, 40.02, 0.016)
	names = (v.describe()["played"] as Array).map(func(p: Array) -> StringName: return p[0])
	t.check(names[-1] == &"clack" and names[-2] != &"badge", "an opening on the timer is the clack alone")
	# Against the shut leaf: denied (this screen's own feedback); a step back: nothing.
	t.check(v.call("_at_leaf", v.to_global(Vector3(0.2, 1.6, 0.4))), "a body against the shut leaf is at it")
	t.check(not v.call("_at_leaf", v.to_global(Vector3(0.2, 1.6, 1.4))), "a body 1.4 m back is not")
	v.queue_free()

func test_temp_lifts_its_card(t: T) -> void:
	# The Temp's own figure (client/temp_view.gd) 1.8 m from a door it is badging through: on the raise its right hand,
	# with the card in it, goes up towards the reader; before and after, nothing of its pose is touched. (The skeleton
	# applies its modifiers on its update; the card is placed at the hand from inside that update, so the card's place
	# is where the drawn hand is.)
	var rec := _rec(4.0)
	rec["since"] = 30.0
	var v := _view(rec)
	var tv: TempView = TempView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(tv)
	var pose := {"x": 0.3, "y": 0.0, "z": 1.8, "level": 0, "yaw": 0.0, "anim": "idle", "animTime": 0.5}
	tv.show_pose(pose, true)
	var sk := tv.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var hand := -1
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).ends_with("LeftHand"):
			hand = i
	var update := func() -> Vector3:
		tv.show_pose(pose, true)
		sk.advance(0.016)
		sk.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
		return sk.global_transform * sk.get_bone_global_pose(hand).origin
	rec["state"] = &"opening"
	(rec["n"] as Array)[7] = 1.0
	v.frame(rec, 30.0 + View.RAISE_TIME + 0.1, 0.016)
	var rest: Vector3 = update.call()
	v.frame(rec, 30.0 + View.RAISE_TIME * 0.5, 0.016)
	update.call()
	var card: Node3D = v.get("_card")
	var raise: Object = v.get("_raise")
	t.check(raise != null and card != null and card.visible, "on the raise the card shows")
	if raise != null and card != null:
		var reader: Vector3 = raise.get("target")
		var up := card.global_position
		t.check(up.y > rest.y + 0.25, "and the Temp's hand with it lifts (%.2f m to %.2f m)" % [rest.y, up.y])
		t.check(up.distance_to(reader) < rest.distance_to(reader) - 0.25, "towards the reader (%.2f m to %.2f m from it)" % [rest.distance_to(reader), up.distance_to(reader)])
		# Held out, not reached at the door: the hand about half a metre from the shoulder, about 1.4 m up, the elbow
		# below it (the forearm bent up), the card big enough to see and in the hand without the stapler.
		var sh := -1
		var el := -1
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).ends_with("LeftArm"):
				sh = i
			if sk.get_bone_name(i).ends_with("LeftForeArm"):
				el = i
		var shoulder: Vector3 = sk.global_transform * sk.get_bone_global_pose(sh).origin
		# The modifier's pose is applied inside the skeleton's update only: the card (placed at the drawn hand from inside
		# it) is the hand; the elbow is where the modifier aimed the upper arm.
		var elbow: Vector3 = raise.get("elbow_at")
		var hand_now: Vector3 = card.global_position
		var flat := Vector2(hand_now.x - shoulder.x, hand_now.z - shoulder.z).length()
		t.check(flat > 0.3 and flat < 0.75, "the hand is held out about half a metre from the shoulder (%.2f m), not reaching for the door" % flat)
		t.check(absf(hand_now.y - View.HAND_Y) < 0.25, "about %.1f m up (%.2f m)" % [View.HAND_Y, hand_now.y])
		t.check(elbow.y < hand_now.y - 0.05, "the forearm bent up: elbow %.2f m under the hand %.2f m" % [elbow.y, hand_now.y])
		t.check(View.CARD_SIZE.x >= 0.119 and View.CARD_SIZE.y >= 0.079, "the card is 12 by 8 cm")
		v.frame(rec, 30.0 + View.RAISE_TIME + 0.1, 0.016)
		update.call()
		t.check(not card.visible, "after the raise the card is gone")
		# A timed opening (not the Temp's): no raise.
		(rec["n"] as Array)[7] = 0.0
		rec["since"] = 40.0
		v.frame(rec, 40.0 + View.RAISE_TIME * 0.5, 0.016)
		update.call()
		t.check(not card.visible and float(v.get("raise_w")) == 0.0, "an opening on the timer raises nothing")
	tv.queue_free()
	v.queue_free()

func test_view_follows_the_state(t: T) -> void:
	var rec := _rec(4.0)
	rec["since"] = 10.0
	var v := _view(rec)
	var want := {&"red": 1.0, &"chirp": 1.0, &"green": 0.0, &"warn": 0.0}
	for st: StringName in want:
		rec["state"] = st
		v.frame(rec, 10.6, 0.016)
		t.check(absf(float(v.describe()["shut"]) - float(want[st])) < 0.01, "%s: the leaf is %s" % [st, "shut" if float(want[st]) > 0.5 else "open"])
	rec["state"] = &"shutting"
	rec["since"] = 20.0
	v.frame(rec, 20.25, 0.016)
	var half := float(v.describe()["shut"])
	t.check(half > 0.2 and half < 0.8, "half way through the slide the leaf is half across (%.2f)" % half)
	rec["state"] = &"red"
	v.frame(rec, 21.0, 0.016)
	t.eq(v.describe()["lamp"], View.RED, "red: the lamp is red")
	rec["state"] = &"green"
	rec["since"] = 30.0
	v.frame(rec, 30.5, 0.016)
	t.eq(v.describe()["lamp"], View.GREEN, "green: the lamp is green")
	# The chirp blinks green (about to open); held blinks amber, slowly (open, about to shut), and its leaf nudges out.
	rec["state"] = &"chirp"
	rec["since"] = 40.0
	v.frame(rec, 40.05, 0.016)
	t.eq(v.describe()["lamp"], View.GREEN, "chirp: green, blinking")
	v.frame(rec, 40.45, 0.016)
	t.eq(v.describe()["lamp"], View.OFF, "chirp: and off between")
	t.check(View.WARN_HZ >= 1.8 * View.CHIRP_HZ, "about to shut blinks clearly faster than about to open (%.2f Hz against %.2f Hz)" % [View.WARN_HZ, View.CHIRP_HZ])
	rec["state"] = &"held"
	rec["since"] = 50.0
	v.frame(rec, 50.15, 0.016)
	t.eq(v.describe()["lamp"], View.AMBER, "held: amber")
	# Held by a body: how much of the leaf SHOWS in the opening (past the jamb), not how far it travels.
	var peak := float(v.describe()["shows"])
	t.check(peak >= 0.24, "held: at the push the leaf shows %.2f m into the opening (at least 0.24)" % peak)
	v.frame(rec, 50.7, 0.016)
	t.eq(v.describe()["lamp"], View.OFF, "held: a slow blink (%.1f Hz)" % View.HELD_HZ)
	var rest := float(v.describe()["shows"])
	t.check(rest >= 0.15 and rest <= 0.2, "held: between pushes the leaf stays out against the holder, %.2f m showing" % rest)
	rec["state"] = &"green"
	v.frame(rec, 50.75, 0.016)
	t.check(float(v.describe()["shows"]) < 0.001, "open on green: none of the leaf shows (%.3f)" % float(v.describe()["shows"]))
	# Held for the Temp's badge alone (n[7] = 1): steady green, the leaf in its pocket, no beep and no bump.
	rec["state"] = &"held"
	rec["since"] = 60.0
	(rec["n"] as Array)[7] = 1.0
	var before_n := (v.describe()["played"] as Array).size()
	var badge_ok := true
	for i in 30:
		v.frame(rec, 60.0 + i * 0.1, 0.1)
		if v.describe()["lamp"] != View.GREEN or float(v.describe()["shows"]) > 0.001:
			badge_ok = false
	t.check(badge_ok, "held for the Temp: steady green, the leaf in its pocket, for 3 s")
	var after: Array = (v.describe()["played"] as Array).slice(before_n)
	t.check(not after.any(func(p: Array) -> bool: return p[0] == &"beep" or p[0] == &"bump"), "held for the Temp: no beep, no bump (%s)" % str(after))
	(rec["n"] as Array)[7] = 0.0
	# Held by a body: the beep and the rubber bump on each beat.
	rec["since"] = 70.0
	v.frame(rec, 70.05, 0.016)
	var names: Array = (v.describe()["played"] as Array).map(func(p: Array) -> StringName: return p[0])
	t.check(names.size() >= 2 and names[-2] == &"beep" and names[-1] == &"bump", "held by a body: the beep and the bump (%s)" % str(names))
	# Under the buzzer the head strip flickers against the lamp (a shape, not only a hue).
	rec["state"] = &"warn"
	rec["since"] = 80.0
	var against := 0
	for i in 20:
		v.frame(rec, 80.0 + i * 0.07, 0.07)
		var d: Dictionary = v.describe()
		if d["lamp"] != d["strip"] and (d["lamp"] == View.OFF or d["strip"] == View.OFF):
			against += 1
	t.eq(against, 20, "under the buzzer the head strip is lit while the lamp is dark, and dark while it is lit")
	rec["state"] = &"green"
	v.frame(rec, 81.5, 0.016)
	t.eq(v.describe()["strip"], View.GREEN, "otherwise the strip is the lamp's colour")
	t.check(View.AMBER.g <= 0.45 and View.AMBER.r >= 0.95, "amber is a true amber, not lemon")
	t.check(View.WARN_HZ >= 2.5 and View.WARN_HZ <= 3.0, "the buzzer's amber blinks at 2.5 to 3 Hz")
	# The reader's LED counts the red down: steady, then blinking faster and faster over the last seconds.
	t.check(View.led_on(10.0) and View.led_on(7.0), "with more than %.0f s of red left the LED is steady" % View.LED_COUNT)
	var flips := [0, 0]
	for half_i in 2:
		var last := View.led_on(View.LED_COUNT - 3.0 * half_i)
		for i in 300:
			var left := View.LED_COUNT - 3.0 * half_i - i * 0.01
			if View.led_on(left) != last:
				flips[half_i] += 1
				last = not last
	t.check(flips[0] > 0 and flips[1] > flips[0], "over the last %.0f s it blinks, faster near the end (%d then %d changes in 3 s)" % [View.LED_COUNT, flips[0], flips[1]])
	v.queue_free()

# --- 8. every number a live setting --------------------------------------------------------------------------------

func test_setting_badge_doors_green(t: T) -> void:
	var b := Bench.new(_rec(1.0), {Kind.S_GREEN: 8.0})
	b.run(20.0)
	t.check(_near(_span_of(b.trail, &"green"), 8.0 - Kind.WARN), "green 8 s: the plain green lasts %.2f" % _span_of(b.trail, &"green"))

func test_setting_badge_doors_warn(t: T) -> void:
	var b := Bench.new(_rec(1.0), {Kind.S_WARN: 2.5})
	b.run(20.0)
	t.check(_near(_span_of(b.trail, &"warn"), 2.5), "warn 2.5 s: the buzzer lasts %.2f" % _span_of(b.trail, &"warn"))
	var c := Bench.new(_rec(1.0), {Kind.S_WARN: 0.4})
	c.run(20.0)
	t.check(_near(_span_of(c.trail, &"warn"), 1.0), "warn tuned to 0.4 s: never under a second (%.2f)" % _span_of(c.trail, &"warn"))

func test_setting_badge_doors_slide(t: T) -> void:
	var b := Bench.new(_rec(1.0), {Kind.S_SLIDE: 0.8})
	b.run(20.0)
	t.check(_near(_span_of(b.trail, &"shutting"), 0.8) and _near(_span_of(b.trail, &"opening"), 0.8), "slide 0.8 s: shutting %.2f, opening %.2f" % [_span_of(b.trail, &"shutting"), _span_of(b.trail, &"opening")])

func test_setting_badge_doors_red(t: T) -> void:
	var b := Bench.new(_rec(1.0), {Kind.S_RED: 10.0})
	b.run(30.0)
	var shut := _span_of(b.trail, &"red", 1) + _span_of(b.trail, &"chirp", 1)
	t.check(_near(shut, 10.0), "red 10 s: shut %.2f s after the slide" % shut)
	var c := Bench.new(_rec(1.0), {Kind.S_RED: 40.0})
	c.run(60.0)
	var long := _span_of(c.trail, &"shutting") + _span_of(c.trail, &"red", 1) + _span_of(c.trail, &"chirp", 1)
	t.check(long <= 30.0 + DT, "red tuned past the base's longest: slide and red together %.2f s, never past 30" % long)

func test_setting_badge_doors_chirp(t: T) -> void:
	var b := Bench.new(_rec(1.0), {Kind.S_CHIRP: 2.0})
	b.run(40.0)
	t.check(_near(_span_of(b.trail, &"chirp", 1), 2.0), "chirp 2 s: %.2f" % _span_of(b.trail, &"chirp", 1))

func test_setting_badge_doors_hold_clear(t: T) -> void:
	var b := Bench.new(_rec(1.0), {Kind.S_HOLD_CLEAR: 2.5})
	b.players = [_who("a", 11.0, 12.3)]
	b.until(&"held", 20.0)
	b.players = [_who("a", 11.0, 18.0)]
	b.step()
	var start := b.t
	b.until(&"shutting", 5.0)
	t.check(_near(b.t - start, 2.5), "hold_clear 2.5 s: the buzzer after a hold lasts %.2f" % (b.t - start))

func test_setting_badge_doors_badge(t: T) -> void:
	for want: Array in [[3.5, 3.5], [1.5, 1.5]]:
		var b := Bench.new(_rec(25.0), {Kind.S_BADGE: want[0]})
		b.step()
		var z := 26.0
		var at := -1.0
		while z > 12.0 and at < 0.0:
			z -= 0.1
			b.resident = Move.Body.make(11.0, z, 0, 0.0)
			b.step()
			if b.state() == &"opening":
				at = z - 12.0
		t.check(at > float(want[1]) - 0.2 and at <= float(want[1]) + 1e-4, "badge %.1f m: it opens for the Temp at %.2f m (want %.1f)" % [want[0], at, want[1]])

func test_setting_badge_doors_count(t: T) -> void:
	t.eq((_place_for("dg2-count", 2)[1] as Array).size(), 4, "four by default on this floor")
	t.eq((_place_for("dg2-count", 2, {Kind.S_COUNT: 2})[1] as Array).size(), 2, "count 2: two")
	t.eq((_place_for("dg2-count", 2, {Kind.S_COUNT: 0})[1] as Array).size(), 0, "count 0: none")

func test_setting_badge_doors_from(t: T) -> void:
	var nearest := 999
	var tuned_nearest := 999
	for i in 6:
		for tune: Dictionary in [{}, {Kind.S_FROM: 30.0}]:
			var out: Array = _place_for("dg2-from-%d" % i, 2, tune)
			var plan: Floor.FloorPlan = out[0]
			var steps := Floor.distances_from(plan, plan.landing)
			var n := plan.width * plan.height
			for r: Dictionary in out[1]:
				var d := _door_of(r)
				var st := mini(steps[d.level * n + d.ay * plan.width + d.ax], steps[d.level * n + d.by * plan.width + d.bx])
				if tune.is_empty():
					nearest = mini(nearest, st)
				else:
					tuned_nearest = mini(tuned_nearest, st)
	t.check(nearest < 15, "by default some door is under 30 m from the lift (%d steps)" % nearest)
	t.check(tuned_nearest >= 15, "from 30 m: none nearer than 15 steps (%d)" % tuned_nearest)

func test_setting_badge_doors_apart(t: T) -> void:
	var closest := 999.0
	var tuned := 999.0
	for i in 6:
		for tune: Dictionary in [{}, {Kind.S_APART: 30.0}]:
			var recs: Array = _place_for("dg2-apart-%d" % i, 2, tune)[1]
			for x in recs.size():
				for y in range(x + 1, recs.size()):
					if int(recs[x]["level"]) != int(recs[y]["level"]):
						continue
					var dist := Vector2(float(recs[x]["x"]), float(recs[x]["z"])).distance_to(Vector2(float(recs[y]["x"]), float(recs[y]["z"])))
					if tune.is_empty():
						closest = minf(closest, dist)
					else:
						tuned = minf(tuned, dist)
	t.check(closest < 30.0, "by default two doors stand under 30 m apart (%.1f)" % closest)
	t.check(tuned >= 30.0, "apart 30 m: none closer (%.1f)" % tuned)

func test_setting_badge_doors_push(t: T) -> void:
	for want: float in [2.0, 1.0]:
		var tune := {} if want == 2.0 else {Kind.S_PUSH: want}
		var b := Bench.new(_rec(25.0), tune)
		b.step()
		b.players = [_who("a", 11.0, 12.1)]
		b.step()
		var got := -1.0 if b.pushes.is_empty() else absf(float(b.pushes[0][3]))
		t.check(absf(got - want) < 1e-4, "push %.1f m: the leaf puts the player back %.2f m" % [want, got])
	var c := Bench.new(_rec(25.0), {Kind.S_PUSH: 5.0})
	c.step()
	c.players = [_who("a", 11.0, 12.1)]
	c.step()
	t.check(not c.pushes.is_empty() and absf(float(c.pushes[0][3])) <= 2.0 + 1e-4, "tuned past 2 m: never more than the base's 2 m")

# --- the shut leaf puts back whoever is in its way (the lead's ruling: 2 m, the way they came) ---------------------

func test_shut_leaf_puts_back(t: T) -> void:
	# The bench: the door shut (a 25 s first lock). The wall line is z = 12 along x; cell a (5, 5) is the z < 12 side.
	var cases := [
		# [label, x, z, down, want dz (0: no push)]
		["in the leaf, on the far side's half", 11.0, 12.1, false, 2.0],
		["in the leaf, on the near side's half", 11.3, 11.85, false, -2.0],
		["on the wall line itself (back to cell a's side)", 10.8, 12.0, false, -2.0],
		["standing against the shut leaf", 11.0, 12.46, false, 0.0],
		["beside the opening, against the jamb", 11.7, 12.1, false, 0.0],
		["a downed player lying in it", 11.0, 12.1, true, 0.0],
	]
	for cs: Array in cases:
		var b := Bench.new(_rec(25.0))
		b.step()
		t.check(b.shut(), "%s: the door is shut" % cs[0])
		b.players = [_who("a", float(cs[1]), float(cs[2]), bool(cs[3]))]
		b.step()
		var want := float(cs[4])
		if want == 0.0:
			t.eq(b.pushes.size(), 0, "%s: left where they are" % cs[0])
		else:
			var ok: bool = b.pushes.size() == 1 and absf(float(b.pushes[0][2])) < 1e-4 and absf(float(b.pushes[0][3]) - want) < 1e-4
			t.check(ok, "%s: put back %.1f m across the wall line (%s)" % [cs[0], want, str(b.pushes)])
	# Never while the door is open, never while it is held, and never on the tick it opens for the Temp.
	var g := Bench.new(_rec(1.0))
	t.check(g.until(&"green", 10.0), "the door reaches green")
	g.players = [_who("a", 11.0, 12.1)]
	g.run(Kind.GREEN + 2.0)
	t.check(g.state() == &"held", "a body in the doorway when the buzzer ends holds it (%s)" % g.state())
	t.eq(g.pushes.size(), 0, "open, buzzing or held: nobody is pushed")
	var r := Bench.new(_rec(25.0))
	r.step()
	r.players = [_who("a", 11.0, 12.1)]
	r.resident = Move.Body.make(11.0, 12.0 + Kind.BADGE - 0.5, 0, 0.0)
	r.step()
	t.check(r.state() == &"opening" and r.pushes.is_empty(), "the Temp badging it open: nobody pushed on that tick (%s, %d)" % [r.state(), r.pushes.size()])
	# The cost comes only after the buzzer: in the whole cycle, every push falls in a shut state that a buzzer of at
	# least a second began (or the floor's first lock, which nobody can be in: it is never made on a body).
	var w := Bench.new(_rec(2.0))
	var walker := _who("a", 11.0, 16.0)
	w.players = [walker]
	var last_warn := -100.0
	var early := 0
	for _i in roundi(120.0 / DT):
		walker.body = Move.Body.make(11.0, 12.0 + 3.0 * sin(w.t * 1.3), 0, 0.0)
		var before: StringName = w.state()
		var n0 := w.pushes.size()
		w.step()
		if before == &"warn":
			last_warn = maxf(last_warn, w.t)
		if w.pushes.size() > n0 and w.t > 2.5 and w.t - last_warn > 30.0:
			early += 1
	t.check(w.pushes.size() > 0, "the walker is put back now and then (%d)" % w.pushes.size())
	t.eq(early, 0, "no push without a buzzer before it")
	# A real Annex run: a player stands in a shut leaf's way (as a delayed screen would put them). The host puts them
	# back the way they came, out of the leaf, by the walk model, and nobody goes down.
	var got := _run_until("dg2-push", &"red")
	if not t.check(not got.is_empty(), "the door reaches red"):
		return
	var hr: HostRules = got[0]
	var s: Run.RunState = got[1]
	var rec: Dictionary = got[2]
	var d := _door_of(rec)
	var mid := Vector2(float(rec["x"]), float(rec["z"]))
	var to_b := Vector2(d.bx - d.ax, d.by - d.ay)
	for side: float in [1.0, -1.0]:
		var at := mid + to_b * 0.1 * side
		var body := Move.Body.make(at.x, at.y, d.level, d.level * Move.LEVEL_HEIGHT)
		s.players[0].body = body
		var res := hr.step(s, _inputs(s, {"a": body}), DT)
		s = res.state
		var pushed := false
		for e in res.events:
			if str(e["type"]) == "dangerPush" and str(e["playerId"]) == "a":
				pushed = true
			if str(e["type"]) == "downed":
				pushed = false
		var a: Move.Body = s.players[0].body
		var off := (Vector2(a.x, a.z) - mid).dot(to_b)
		t.check(pushed, "side %+.0f: a dangerPush for the player" % side)
		t.check(signf(off) == side and absf(off) >= 1.0, "side %+.0f: put back the way they came, %.2f m from the wall line" % [side, off])
		t.eq(s.players[0].status, &"ok", "side %+.0f: still on their feet" % side)
		t.check(Kind.new().in_leaf(rec, a.level, a.x, a.z, Kind.PLAYER_R) == false, "side %+.0f: out of the leaf's way" % side)

func test_push_is_heard(t: T) -> void:
	# The leaf putting a player back is heard at the door: the rubber bump and the reader's no (item reach, 8 m).
	var rec := _rec(25.0)
	rec["since"] = 10.0
	var v := _view(rec)
	# The test's own camera, well clear of the leaf: a view left queued for freeing by an earlier test in the same
	# engine (the runner draws no frame between tests) may still hold the current camera, and one standing at the
	# leaf would spend the reader's "no" in the frame below, before the push.
	var own_cam := Camera3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(own_cam)
	own_cam.global_position = v.global_position + Vector3(0.0, 1.6, 6.0)
	own_cam.make_current()
	v.frame(rec, 10.1, 0.016)
	var n0 := (v.describe()["played"] as Array).size()
	v.event({"type": "dangerNoise", "id": 0}, 10.2)
	t.eq((v.describe()["played"] as Array).size(), n0, "another event plays nothing")
	v.event({"type": "dangerPush", "id": 0, "playerId": "a"}, 10.2)
	var got: Array = (v.describe()["played"] as Array).slice(n0)
	t.eq(got, [[&"bump", &"item"], [&"denied", &"item"]], "a push: the bump, then the reader's no, both near sounds")
	own_cam.free()
	v.queue_free()

## Steps a bench `secs` seconds and counts warn -> held -> warn cycles (a buzzer that cries wolf).
static func _buzz_loops(b: Bench, secs: float) -> int:
	var from := b.trail.size()
	b.run(secs)
	var loops := 0
	for i in range(maxi(from, 2), b.trail.size()):
		if b.trail[i][1] == &"warn" and b.trail[i - 1][1] == &"held" and b.trail[i - 2][1] == &"warn":
			loops += 1
	return loops

func test_no_buzzer_loop(t: T) -> void:
	# A player waiting just in front of the doorway, outside the band but inside the base's refusal disc (0.85 m).
	var b := Bench.new(_rec(1.0))
	b.players = [_who("a", 11.0, 12.85)]
	t.check(b.until(&"held", 20.0), "a player 0.85 m in front: the door holds")
	var loops := _buzz_loops(b, 20.0)
	t.eq(loops, 0, "a player 0.85 m in front for 20 s: no buzzer-hold-buzzer loop (%d)" % loops)
	t.eq(b.state(), &"held", "and it stays held")
	t.eq(float((b.rec["n"] as Array)[7]), 0.0, "held as a body's hold: the leaf presses, the beep sounds")
	t.eq(Kind.CLEAR, Dangers.DOOR_CLEAR, "the kind's disc is the base's refusal disc")
	# The Temp lingering 3 m out (beyond its badge reach, inside the guard) when the buzzer ends.
	var r := Bench.new(_rec(1.0))
	t.check(r.until(&"warn", 20.0), "the Temp lingering: reaches the buzzer")
	r.resident = Move.Body.make(11.0, 15.0, 0, 0.0)
	t.check(r.until(&"held", 5.0), "the Temp 3 m out: held")
	var rl := _buzz_loops(r, 20.0)
	t.eq(rl, 0, "the Temp 3 m out for 20 s: no buzzer-hold-buzzer loop (%d)" % rl)
	t.check(r.state() == &"held" and float((r.rec["n"] as Array)[7]) == 1.0, "held quietly for the Temp (%s)" % r.state())
	# It leaves: one buzzer, then the shut.
	r.resident = Move.Body.make(11.0, 30.0, 0, 0.0)
	r.step()
	t.eq(r.state(), &"warn", "the Temp gone: the buzzer")
	t.check(r.until(&"shutting", 3.0), "then the shut")
	# Controls: 1.0 m in front and the Temp 5 m out keep the plain cycle.
	var c := Bench.new(_rec(1.0))
	c.players = [_who("a", 11.0, 13.0)]
	c.resident = Move.Body.make(11.0, 17.0, 0, 0.0)
	t.check(c.until(&"shutting", 20.0), "a player 1 m out and the Temp 5 m out: it shuts")

func test_push_sounds_honest(t: T) -> void:
	# The pushed player's own screen (my_id() is "" here, so playerId ""): pushed back to the side they came from, the
	# bump and the reader's no; pushed on through to the far side, the bump alone.
	var rec := _rec(25.0)
	rec["since"] = 10.0
	var v := _view(rec)
	v.set("_cam_side", 1.0)
	var n0 := (v.describe()["played"] as Array).size()
	v.event({"type": "dangerPush", "id": 0, "playerId": "", "at": Move.Body.make(0.0, 2.0, 0, 0.0)}, 10.2)
	t.eq((v.describe()["played"] as Array).slice(n0), [[&"bump", &"item"], [&"denied", &"item"]], "put back on their own side: the bump and the no")
	v.set("_denied_at", -100.0)
	n0 = (v.describe()["played"] as Array).size()
	v.event({"type": "dangerPush", "id": 0, "playerId": "", "at": Move.Body.make(0.0, -2.0, 0, 0.0)}, 10.3)
	t.eq((v.describe()["played"] as Array).slice(n0), [[&"bump", &"item"]], "put through to the far side: the bump alone")
	# The no never sounds twice within the gap: a touch of the shut leaf, then the push, is one "denied".
	var w := _view(rec)
	w.set("_cam_side", 1.0)
	w.set("_denied_at", Time.get_ticks_msec() / 1000.0)
	n0 = (w.describe()["played"] as Array).size()
	w.event({"type": "dangerPush", "id": 0, "playerId": "x", "at": Move.Body.make(0.0, 2.0, 0, 0.0)}, 10.2)
	t.eq((w.describe()["played"] as Array).slice(n0), [[&"bump", &"item"]], "a no a moment ago: the push adds only the bump")
	v.queue_free()
	w.queue_free()

func test_mat_and_notice_read(t: T) -> void:
	# The mat is worn rubber, lighter than the leaf's kick plate, never a black hole; the tape is wide, in long lengths,
	# and stands over the mat; the notice's words keep a paper margin each side.
	var lum := func(c: Color) -> float: return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	t.check(lum.call(View.MAT_COL) >= 0.25, "the mat is mid grey (%.2f), not black" % lum.call(View.MAT_COL))
	t.check(View.TAPE_W >= 0.1 and View.TAPE_SEG >= 0.25 and View.TAPE_RISE >= 0.01, "tape %.2f m wide in %.2f m lengths, %.3f m over the mat" % [View.TAPE_W, View.TAPE_SEG, View.TAPE_RISE])
	var rec := _rec(4.0)
	var v := _view(rec)
	var mat_y := -1.0
	var tape_top := -1.0
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		var bm := mi.mesh as BoxMesh
		if bm == null or mi.position.y > 0.05:
			continue
		var top := mi.position.y + bm.size.y * 0.5
		if bm.size.y <= 0.0085:
			mat_y = maxf(mat_y, top)
		else:
			tape_top = maxf(tape_top, top)
	t.check(mat_y > 0.0 and tape_top >= mat_y + 0.0099, "the tape's top %.3f m stands a centimetre over the mat's %.3f m" % [tape_top, mat_y])
	var widest := 0
	for line: String in View.NOTICE_LINES:
		widest = maxi(widest, PixelFont.width(line) * 2)
	var tex := View.notice_tex()
	var margin := (tex.get_width() - 2 - widest) / 2
	t.check(margin >= View.NOTICE_MARGIN, "the words keep %d px of paper each side (at least %d)" % [margin, View.NOTICE_MARGIN])
	t.eq(WallWords.read(tex.get_image()), "ONE AT A TIME", "the notice says so, large")
	v.queue_free()
