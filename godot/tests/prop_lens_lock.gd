# PZ1, the two-view lock (sim/dangers/lens_lock.gd; its place on the dangers' base, sim/dangers.gd "extra").
#   1. Off unless asked by name: not in the shipped list, not in `all`; with it off a run is the run it was, and with it on
#      every danger of the floor is the danger it was, id for id, and the plan is the plan it was.
#   2. Where: at least 8 in 10 first Clinic floors have one; two different side rooms, whole bare walls, 6 to 20 m apart on
#      foot, no spot in the cabinet's room sees the painting, clear of furniture, hides, doors and dangers.
#   3. The rules: the drums, the pull, the stuck handle, what it pays, who may work it, two players at once, once a run.
#   4. The resident and the instrument are what they were. Alone it can be done.
# Its live settings are tests/test_danger_lens_lock.gd's; the screen and the network tests/test_lens_lock_view.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Plans = preload("res://tests/plans.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Walls = preload("res://sim/walls.gd")
const Places = preload("res://sim/places.gd")
const Sight = preload("res://sim/sight.gd")
const Furniture = preload("res://sim/furniture.gd")
const Hides = preload("res://sim/hides.gd")
const Playroom = preload("res://sim/playroom.gd")
const Bot = preload("res://sim/bot.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Lock = preload("res://sim/dangers/lens_lock.gd")

const Me = preload("res://tests/prop_lens_lock.gd")

const DT := 0.05
const EYE := 1.65

static func _rules(kinds: Array, entity := true) -> HostRules:
	var rules := HostRules.new(entity, 1, Places.FULL, false, false, true)
	rules.dangers = Dangers.resolve(kinds)
	rules.furniture = true
	rules.furniture_layout = true
	rules.inventory = true
	rules.findables = true
	rules.lamp = true
	return rules

static func _records(s: Run.RunState, lock := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers != null:
		for r in (s.dangers as DangerFx.DangerFloor).records:
			if (r["kind"] == &"lens_lock") == lock:
				out.append(r)
	return out

## A run at its first floor, one tick in.
static func _floor_of(seed: String, kinds: Array) -> Run.RunState:
	var rules := _rules(kinds)
	var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], Places.FULL))
	return rules.step(s, [] as Array[Run.PlayerInput], DT).state

## A crew that stands where it is put and presses what it is told.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var ids: Array[String]
	var at := {}
	var press := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, ids_: Array[String], tuning := {}, entity := false) -> void:
		ids = ids_
		rules = Me._rules(["lens_lock"], entity)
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
				i.gait = &"creep"
				if press.has(p.id):
					i.inv_op = &"lock"
					i.inv_arg = press[p.id]
				ins.append(i)
			press = {}
			var r := rules.step(s, ins, DT)
			s = r.state
			events.append_array(r.events)

	func cab() -> Dictionary:
		for r in Me._records(s):
			if r["state"] != &"paint":
				return r
		return {}

	func paint() -> Dictionary:
		for r in Me._records(s):
			if r["state"] == &"paint":
				return r
		return {}

	## Stands `id` `out` metres before the cabinet's wall face, `side` metres to the right, facing it (turned by `turn`).
	func stand(id: String, out := 0.95, side := 0.0, turn := 0.0) -> void:
		at[id] = Me._before(cab(), out, side, turn)

	func work(id: String, thing: int) -> void:
		press[id] = thing
		tick()

	func nums() -> Array:
		return (cab()["n"] as Array).duplicate()

	func turn_to_code(id: String) -> int:
		var n := 0
		for i in 3:
			while int(nums()[i]) != int((paint()["n"] as Array)[i]) and n < 40:
				work(id, i)
				n += 1
		return n

	func count(type: String) -> int:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == type).size()

	func member(id: String) -> RefCounted:
		return Run.Instr.member(s.crew, id)

static func _before(rec: Dictionary, out: float, side := 0.0, turn := 0.0) -> Array:
	var p := Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * Vector3(side, 0, out)
	return [Move.Body.make(p.x, p.z, int(rec["level"]), float(rec["y"])), float(rec["yaw"]) + turn]

# --- 1. off unless asked ------------------------------------------------------------------------------------

func test_off_unless_asked_by_name(t: T) -> void:
	t.check(not Dangers.data_enabled().has(&"lens_lock"), "not in the shipped list")
	t.check(not Dangers.all_kinds().has(&"lens_lock") and not Dangers.resolve(["all"]).has(&"lens_lock"), "not in all: it is not a danger")
	t.check(not HostRules.dangers_by_arg().has(&"lens_lock"), "and not in the rooms without its start argument")
	t.eq(Dangers.resolve(["all", "lens_lock"]).size(), Dangers.all_kinds().size() + 1, "asked by name it is there beside them")
	t.check(FileAccess.get_file_as_string("res://net/host_rules.gd").contains("if test_on.has(\"lens_lock\") or _arg_on(\"lens_lock\"):"), "lens_lock=1 asks for it")
	HostRules.test_on = ["lens_lock"]
	t.check(HostRules.dangers_by_arg().has(&"lens_lock"), "and with it a room has it")
	HostRules.test_on = []
	t.eq(Protocol.INV_OPS.slice(0, 13), ["", "drop", "take", "give", "stash", "fetch", "buy", "use", "throw", "skill", "lamp", "stake", "act"] as Array[String], "every older request keeps its number")
	for depth: int in [1, 2, 3]:
		var rules := HostRules.new(true, depth, Places.FULL, false, false, true)
		rules.dangers = Dangers.resolve(["lens_lock"])
		rules.lamp = true
		var s := rules.prepare(Run.create_run("pz1-place", ["a"] as Array[String], Places.FULL))
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		t.eq(_records(s).size(), 2 if depth < 3 else 0, "floor %d (%s): the Clinic only" % [depth, s.plan.place])

func test_the_floor_and_its_dangers_are_what_they_were(t: T) -> void:
	var with_dangers := 0
	for i in (6 if t.quick else 20):
		var seed := "pz1-same-%d" % i
		var off := _floor_of(seed, ["all"])
		var on := _floor_of(seed, ["all", "lens_lock"])
		t.eq(Floor.hash_plan(on.plan), Floor.hash_plan(off.plan), "%s: the plan" % seed)
		t.eq(var_to_str(_records(on, false)), var_to_str(_records(off, false)), "%s: the dangers, id for id" % seed)
		with_dangers += 1 if not _records(off, false).is_empty() else 0
		t.eq(Dangers.block(_floor_of(seed, [])), null, "%s: with nothing on, nothing is sent" % seed)
		var bytes := JSON.stringify(Protocol.enc_dangers(Dangers.block(off)))
		t.check(not bytes.contains("lens_lock") and JSON.stringify(Protocol.enc_dangers(Dangers.block(on))).contains("lens_lock"), "%s: its records are sent only with it on" % seed)
	t.check(with_dangers > 0, "floors with dangers on them were compared (%d)" % with_dangers)

static func _line(s: Run.RunState, events: Array[Dictionary]) -> String:
	var parts: Array[String] = ["%.3f %s" % [s.t, s.phase]]
	for e in events:
		if not str(e["type"]).begins_with("danger"):
			parts.append("%s:%s" % [e["type"], str(e.get("playerId", ""))])
	for m in s.crew.members:
		var i := m.instrument
		parts.append("%s %s %.5f %.5f %.4f %s %d" % [m.id, i.needle, i.rate, i.factor, i.tick_hz, str(i.distance), m.tape.readings.size()])
	if s.orderly != null:
		parts.append("%.4f,%.4f,%d %s" % [s.orderly.body.x, s.orderly.body.z, s.orderly.body.level, s.orderly.mode])
	return " | ".join(parts)

## Two bots creep about with their instruments up; `noisy`: ann stands at the cabinet and pulls it wrong every six seconds.
static func _night(seed: String, on: bool, secs: float, noisy := false) -> Array:
	var ids: Array[String] = ["a", "b"]
	var rules := _rules(["lens_lock"] if on else [])
	var s := rules.prepare(Run.create_run(seed, ids, Places.FULL))
	var bots: Array = []
	for n in 2:
		bots.append(Bot.create_bot(s.plan, ids[n], seed + ":bots", 0.3 + 0.3 * n))
	var out := PackedStringArray()
	var buzzes := 0
	var recorded := 0
	for k in roundi(secs / DT):
		var ins: Array[Run.PlayerInput] = []
		for n in 2:
			var p := s.players[n]
			var b: Bot.Bot = bots[n]
			if p.status != &"ok":
				continue
			Bot.step_bot(s.plan, b, DT, s.orderly.body)
			var i := Run.PlayerInput.make(p.id, b.body, EYE, b.yaw, b.pitch, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG)
			i.gait = &"creep"
			i.raised = true
			ins.append(i)
		var r := rules.step(s, ins, DT)
		s = r.state
		if noisy and on and k % 120 == 60:
			# The pull itself, by the base's own asks, as if someone stood there: the bots' walk is not touched.
			var c := Dangers.Ctx.new()
			c.s = s
			c.d = s.dangers
			c.players = s.players
			c.events = r.events
			c.t = s.t
			c.kind = &"lens_lock"
			var rec := _records(s)[0]
			Dangers._ask(c, &"noise", rec, [Move.Body.make(rec["x"], rec["z"], rec["level"], rec["y"]), Lock.BUZZ_LOUD, "a"])
			buzzes += 1
		for m in s.crew.members:
			recorded += 1 if m.instrument.rate > 0.0 else 0
		out.append(_line(s, r.events))
	return [out, buzzes, recorded]

func test_the_resident_and_the_instrument_do_not_know(t: T) -> void:
	var secs := 60.0 if t.quick else 150.0
	var recorded := 0
	for seed: String in ["pz1-night-1", "pz1-night-2", "pz1-night-3"]:
		var off := _night(seed, false, secs)
		var on := _night(seed, true, secs, true)
		var first := -1
		for k in (off[0] as PackedStringArray).size():
			if off[0][k] != on[0][k]:
				first = k
				break
		t.check(first < 0, "%s: every instrument and the Orderly, tick for tick, with the lock there and buzzing %d times (first difference at tick %d)" % [seed, on[1], first])
		t.check(int(on[1]) > 0, "%s: it buzzed" % seed)
		recorded += int(on[2])
	t.check(recorded > 0, "the instruments did read something (%d ticks)" % recorded)

# --- 2. where ---------------------------------------------------------------------------------------------

func test_where_it_is(t: T) -> void:
	var seeds := 40 if t.quick else 200
	var got := 0
	var near := 0
	var digest := ""
	for i in seeds:
		var seed := "pz1-%d" % i
		var s := _floor_of(seed, ["all", "lens_lock"])
		var recs := _records(s)
		if i < 6:
			digest += var_to_str(recs)
		if recs.is_empty():
			continue
		got += 1
		t.eq(recs.size(), 2, "%s: the cabinet and the painting" % seed)
		var bad := _faults(s, recs[0], recs[1], i < (10 if t.quick else 40))
		t.check(bad.is_empty(), "%s: %s" % [seed, "; ".join(bad)])
		if Vector2(float(recs[0]["x"]) - float(recs[1]["x"]), float(recs[0]["z"]) - float(recs[1]["z"])).length() <= 8.5:
			near += 1
		if i < 6:
			t.eq(var_to_str(_records(_floor_of(seed, ["all", "lens_lock"]))), var_to_str(recs), "%s: the same again" % seed)
	t.check(got * 100 >= seeds * 80, "at least 80 in 100 first floors have one (%d of %d)" % [got, seeds])
	t.check(near * 100 >= got * 80, "and most are within a talking voice's reach of each other (%d of %d)" % [near, got])
	if not Plans.spine():
		t.eq(digest.md5_text(), "cd6cb4fa6a9dc0e092f65841f8c2e653", "the same locks as on every other start of the engine and every machine")
	t.note("%d of %d floors, %d within talking reach" % [got, seeds, near])

static func _room_of(plan: Floor.FloorPlan, r: Dictionary) -> Floor.Room:
	var n := Vector2(sin(float(r["yaw"])), cos(float(r["yaw"])))
	var id := Floor.room_id_at(plan, int(r["level"]), floori((float(r["x"]) + n.x) / 2.0), floori((float(r["z"]) + n.y) / 2.0))
	for room in plan.rooms:
		if room.id == id:
			return room
	return null

static func _faults(s: Run.RunState, cab: Dictionary, paint: Dictionary, look: bool) -> PackedStringArray:
	var bad := PackedStringArray()
	var plan := s.plan
	var ra := _room_of(plan, cab)
	var rb := _room_of(plan, paint)
	if ra == null or rb == null or ra.id == rb.id or ra.branch != &"side" or rb.branch != &"side":
		bad.append("not two side rooms")
		return bad
	var pieces := Furniture.pieces_for(plan, plan.seed, plan.depth, true)
	var hides := Hides.hides_for(plan)
	for r: Dictionary in [cab, paint]:
		var is_paint: bool = r["state"] == &"paint"
		var half := 0.71 if is_paint else 0.48
		var n := Vector2(roundf(sin(float(r["yaw"]))), roundf(cos(float(r["yaw"]))))
		var along := Vector2(n.y, -n.x)
		var line := Vector2(float(r["x"]), float(r["z"])) - n * 0.07
		var v := Vector2i(-roundi(n.x), -roundi(n.y))
		for u: float in [-half, 0.0, half]:
			var p := line + along * u + n
			var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
			if Walls.edge_kind(plan, int(r["level"]), c.x, c.y, c.x + v.x, c.y + v.y) != Walls.WALL:
				bad.append("not on a plain wall")
		if absf(line.dot(n) - roundf(line.dot(n) / 2.0) * 2.0) > 0.001:
			bad.append("off the wall line")
		var a := line - along * half
		var box := Rect2(a, Vector2.ZERO).expand(line + along * half).expand(line + along * half + n * (0.43 if not is_paint else 0.3)).abs()
		for pc in pieces:
			if pc.level == int(r["level"]) and Rect2(pc.foot.position / 100.0, pc.foot.size / 100.0).intersects(box):
				bad.append("%s stands in it" % pc.kind)
		for h in hides:
			if h.level == int(r["level"]) and (box.grow(0.4).has_point(Vector2(h.front.x, h.front.y) / 100.0) or box.grow(0.3).has_point(Vector2(h.inside.x, h.inside.y) / 100.0)):
				bad.append("on a hide")
		for d in _records(s, false):
			if int(d["level"]) == int(r["level"]) and Vector2(float(d["x"]), float(d["z"])).distance_to(line) < 2.9:
				bad.append("at a danger (%s)" % d["kind"])
	for d in plan.doors:
		var mid := Vector2(d.ax + d.bx + 1, d.ay + d.by + 1)
		if d.level == int(cab["level"]) and mid.distance_to(Vector2(float(cab["x"]), float(cab["z"]))) < 1.1:
			bad.append("the cabinet in a doorway")
	var ba: Move.Body = _before(cab, 1.0)[0]
	var bb: Move.Body = _before(paint, 1.0)[0]
	var steps := Floor.distances_from(plan, Move.cell_of(plan, ba))[Floor.pos_index(plan, Move.cell_of(plan, bb))]
	if steps * 2 < 6 or steps * 2 > 20:
		bad.append("%d m on foot" % (steps * 2))
	if look:
		# Every half metre of the cabinet's room, standing and crouched, against the whole painting.
		for x in ra.w * 4 - 1:
			for z in ra.h * 4 - 1:
				for y: float in [1.0, EYE]:
					var e := Vector3(ra.x * 2.0 + 0.5 + x * 0.5, float(cab["y"]) + y, ra.y * 2.0 + 0.5 + z * 0.5)
					for u: float in [-0.71, -0.36, 0.0, 0.36, 0.71]:
						var q := Vector3(float(paint["x"]), float(paint["y"]) + 1.55, float(paint["z"])) + Basis(Vector3.UP, float(paint["yaw"])) * Vector3(u, 0, 0.05)
						if Sight.has_line_of_sight(plan, Sight.Point3.make(e.x, e.y, e.z, ra.level), Sight.Point3.make(q.x, q.y, q.z, rb.level)):
							bad.append("the painting is seen from %s in the cabinet's room" % e)
							return bad
	var code: Array = paint["n"]
	if code.size() != 3 or code[0] == code[1] or code[1] == code[2] or code[0] == code[2] or code.any(func(x: int) -> bool: return x < 0 or x > 5):
		bad.append("not three different pictures: %s" % str(code))
	for i in 3:
		if int((cab["n"] as Array)[i]) == int(code[i]):
			bad.append("drum %d starts on its picture" % i)
	return bad

## A danger already on the spot: put where the cabinet (then the painting) would hang, it sends the lock to other rooms.
func test_it_keeps_off_a_danger(t: T) -> void:
	var across := 0
	for seed: String in ["pz1-0", "pz1-1", "pz1-2", "pz1-3", "pz1-4"]:
		var s := _floor_of(seed, ["lens_lock"])
		var here := _records(s)
		# In the same room but the far side of it: that room is still not used.
		for n in 2:
			var room := _room_of(s.plan, here[n])
			for corner: Vector2 in [Vector2(room.x + 0.5, room.y + 0.5), Vector2(room.x + room.w - 0.5, room.y + room.h - 0.5), Vector2(room.x + 0.5, room.y + room.h - 0.5), Vector2(room.x + room.w - 0.5, room.y + 0.5)]:
				var at := corner * 2.0
				if at.distance_to(Vector2(float(here[n]["x"]), float(here[n]["z"]))) > 3.2:
					across += 1
					for r in _placed(s, [{"x": at.x, "z": at.y, "level": room.level}]):
						t.check(_room_of(s.plan, r).id != room.id, "%s: not in a room with a danger in it" % seed)
					break
		for n in 2:
			var got := _placed(s, [here[n]])
			t.check(got.size() == 2, "%s: there is another place" % seed)
			for r in got:
				t.check(int(r["level"]) != int(here[n]["level"]) or Vector2(float(r["x"]) - float(here[n]["x"]), float(r["z"]) - float(here[n]["z"])).length() >= 2.9, "%s: three metres or more from it" % seed)
				t.check(_room_of(s.plan, r).id != _room_of(s.plan, here[n]).id, "%s: and in another room" % seed)
		t.eq(var_to_str(_placed(s, []).map(func(r: Dictionary) -> Array: return [r["x"], r["z"], r["n"]])), var_to_str(here.map(func(r: Dictionary) -> Array: return [r["x"], r["z"], r["n"]])), "%s: with none, the floor's own" % seed)
	t.check(across > 0, "(rooms wide enough to ask that of: %d)" % across)

## The pictures are read by lamplight: a room started without the players' lamps has no lock nobody could read.
func test_no_lamps_no_lock(t: T) -> void:
	for lamps: bool in [true, false]:
		var rules := _rules(["lens_lock"])
		rules.lamp = lamps
		var s := rules.prepare(Run.create_run("pz1-0", ["a"] as Array[String], Places.FULL))
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		t.eq(_records(s).size(), 2 if lamps else 0, "with lamps %s" % ("carried" if lamps else "switched off"))
		t.eq((s.dangers as DangerFx.DangerFloor).once.is_empty(), not lamps, "(and the run's one lock is not spent)")

## Where the kind itself puts them on this floor with `taken` already there.
static func _placed(s: Run.RunState, taken: Array) -> Array[Dictionary]:
	var p := Dangers.Api.Place.new()
	p.plan = s.plan
	p.place = &"clinic"
	p.depth = s.depth
	p.floor_seed = Run.day_seed(s.seed, s.day_index) + ":%d" % s.depth
	p.tuning = s.tuning
	p.rng = Dangers.Rng.make_rng(p.floor_seed + ":danger:lens_lock")
	p.lift_steps = Floor.distances_from(s.plan, s.plan.landing)
	p.pieces = Furniture.pieces_for(s.plan, s.plan.seed, s.plan.depth, s.furniture_layout)
	p.hides = Hides.hides_for(s.plan)
	p.taken.assign(taken)
	return Lock.new().place(p)

func test_once_a_run(t: T) -> void:
	var s := _floor_of("pz1-once", ["lens_lock"])
	var d := s.dangers as DangerFx.DangerFloor
	t.eq(_records(s).size(), 2, "the first Clinic floor has it")
	t.check(Dangers._may_place_extra(s, d, &"lens_lock", d.floor_key), "a host who puts the crew back on that floor finds it again")
	t.check(not Dangers._may_place_extra(s, d, &"lens_lock", "0:8:0"), "a deeper Clinic has none")
	var next := s.copy()
	next.days = true
	next.day_index = s.day_index + 1
	next.day_state = Run.Day.DayState.new()
	next.day_state.day = 2
	t.check(not Dangers._may_place_extra(next, d, &"lens_lock", "2:1:0"), "nor has the next day")
	next.day_state.day = 1
	t.check(Dangers._may_place_extra(next, d, &"lens_lock", "2:1:0"), "after a game over the days begin again, and so does this")
	var none := DangerFx.DangerFloor.new()
	t.check(Dangers._may_place_extra(s, none, &"lens_lock", "0:8:0"), "a run whose first Clinic had no room for one may still get it on a later one")
	t.eq(d.copy().once, d.once, "kept from tick to tick")

# --- 3. the rules --------------------------------------------------------------------------------------------

func test_a_press_turns_a_drum_one_picture(t: T) -> void:
	var rig := Rig.new("pz1-0", ["a"])
	rig.stand("a")
	for i in 3:
		var was := rig.nums()
		var seen: Array[int] = []
		for _k in 6:
			rig.work("a", i)
			seen.append(int(rig.nums()[i]))
		var want: Array[int] = []
		for k in 6:
			want.append((int(was[i]) + 1 + k) % 6)
		t.eq(seen, want, "drum %d: one picture a press, the same way round, back where it began after six" % i)
		t.eq(rig.nums(), was, "and the others stay")

func test_who_may_work_it(t: T) -> void:
	var rig := Rig.new("pz1-0", ["a"])
	for row: Array in [[0.95, 0.0, 0.0, true, "before it, facing it"], [3.2, 0.0, 0.0, false, "three metres off"], [0.95, 0.0, PI, false, "with their back to it"], [0.95, 0.0, PI * 0.5, false, "side on"]]:
		rig.stand("a", row[0], row[1], row[2])
		var was := rig.nums()
		rig.work("a", 1)
		t.eq(rig.nums() != was, row[3], "a player %s" % row[4])
	rig.stand("a")
	var up: Array = rig.at["a"]
	rig.at["a"] = [Move.Body.make(up[0].x, up[0].z, 1 - up[0].level, 3.2 * (1 - up[0].level)), up[1]]
	var was2 := rig.nums()
	rig.work("a", 1)
	t.eq(rig.nums(), was2, "nobody on the other storey")
	rig.stand("a")
	for n: int in [Lock.ENVELOPE, Lock.CARTON, 6, 7]:
		rig.work("a", n)
	t.eq(rig.nums(), was2, "nothing inside can be taken through the shut door, and a number that means nothing does nothing")
	var w := Dangers.Api.Who.new()
	var k := Dangers.Api.Tick.new()
	k.plan = rig.s.plan
	w.body = up[0]
	w.yaw = up[1]
	t.check(not Lock.may_work(rig.cab(), 1, w, k), "nobody who is down, out or gone")
	w.up = true
	t.check(Lock.may_work(rig.cab(), 1, w, k), "(the same player up may)")
	w.hidden = true
	t.check(not Lock.may_work(rig.cab(), 1, w, k), "nobody in a hide")

func test_a_wrong_pull_sticks_the_handle_and_nothing_else(t: T) -> void:
	var rig := Rig.new("pz1-0", ["a"])
	rig.stand("a")
	var code: Array = (rig.paint()["n"] as Array).duplicate()
	rig.work("a", Lock.HANDLE)
	var t0 := rig.s.t
	t.eq(rig.cab()["state"], &"stuck", "a wrong pull sticks the handle")
	var noise: Array = rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise")
	t.check(noise.size() == 1 and noise[0]["loud"] == Lock.BUZZ_LOUD and noise[0]["by"] == "a", "one buzz, by who pulled")
	t.eq((rig.s.dangers as DangerFx.DangerFloor).heard.size(), 1, "heard as every noise on this base is")
	var was := rig.nums()
	rig.work("a", 0)
	t.check(rig.nums() != was, "the drums still turn")
	rig.work("a", Lock.HANDLE)
	t.eq(rig.count("dangerNoise"), 1, "a stuck handle does nothing")
	while rig.cab()["state"] == &"stuck" and rig.s.t - t0 < 20.0:
		rig.tick()
	t.check(absf(rig.s.t - t0 - Lock.STUCK) < 0.11, "free again after %s s (%.2f)" % [Lock.STUCK, rig.s.t - t0])
	for _k in 5:
		rig.work("a", Lock.HANDLE)
		rig.tick(roundi((Lock.STUCK + 0.2) / DT))
	t.eq(rig.cab()["state"], &"shut", "five more wrong pulls: never locked out")
	t.eq(rig.paint()["n"], code, "and the pictures never change")
	t.eq(rig.s.players[0].status, &"ok", "nobody is hurt")
	rig.turn_to_code("a")
	rig.work("a", Lock.HANDLE)
	t.eq(rig.cab()["state"], &"opening", "and it still opens")

func test_the_right_pull_opens_and_pays(t: T) -> void:
	var rig := Rig.new("pz1-0", ["a", "b"])
	rig.stand("a")
	rig.stand("b", 0.95, 0.35)
	rig.turn_to_code("a")
	rig.work("a", Lock.HANDLE)
	var t0 := rig.s.t
	t.eq(rig.cab()["state"], &"opening", "the right pictures: it opens")
	rig.work("a", Lock.ENVELOPE)
	t.eq(rig.count("dangerFound"), 0, "nothing can be taken while the door still swings")
	while rig.cab()["state"] == &"opening" and rig.s.t - t0 < 10.0:
		rig.tick()
	t.check(rig.cab()["state"] == &"open" and absf(rig.s.t - t0 - Lock.OPEN) < 0.11, "open after %s s (%.2f)" % [Lock.OPEN, rig.s.t - t0])
	var worth := Dangers.drawer_worth(rig.s)
	var fill: Run.Findables.Fill = (rig.s.find as Run.Findables.FindFloor).fill
	t.check(absf(worth * fill.credit_pieces - fill.credits) < 1e-6 and worth > 0.0, "a drawer's worth is this floor's drawers' own (%.2f)" % worth)
	var quota := rig.s.floor_earned
	rig.work("a", Lock.ENVELOPE)
	var tape: Run.TapeLib.Tape = rig.member("a").tape
	t.eq(Run.found_on(tape), float(roundi(3.0 * worth)), "the envelope: three drawers' worth of found credits, on the tape of who took it")
	t.eq(rig.s.floor_earned, quota, "never the floor quota")
	rig.work("b", Lock.ENVELOPE)
	t.check(Run.found_on(rig.member("b").tape) == 0.0 and rig.count("dangerFound") == 1, "taken once, for everyone")
	rig.work("b", Lock.CARTON)
	t.eq(Run.items_in_world(rig.s).get("juice", 0), 1, "one juice carton")
	t.eq(Run.Inventory.bag_of(rig.s.bags, "b").item(0), "juice", "in the bag of who took it")
	rig.work("a", Lock.CARTON)
	t.eq(Run.items_in_world(rig.s).get("juice", 0), 1, "once")
	rig.tick(200)
	t.eq([rig.cab()["state"], rig.nums()[3]], [&"open", 3], "it stands open and empty")
	rig.work("a", 0)
	rig.work("a", Lock.HANDLE)
	t.eq([rig.cab()["state"], rig.nums()[3]], [&"open", 3], "and there is nothing more to work")

func test_full_hands_leave_the_carton(t: T) -> void:
	var rig := Rig.new("pz1-0", ["a"])
	rig.stand("a")
	rig.turn_to_code("a")
	rig.work("a", Lock.HANDLE)
	rig.tick(roundi(Lock.OPEN / DT) + 2)
	var bag := Run.Inventory.Bag.new()
	bag.slots = [["flash", 1], ["glow", 1], ["salts", 1], ["toy", 1]]
	rig.s = rig.s.copy()
	rig.s.bags = {"a": bag}
	rig.work("a", Lock.CARTON)
	t.check(int(rig.nums()[3]) == 0 and rig.count("dangerCarton") == 0, "with four things in hand the carton stays on its shelf")
	t.eq(rig.events[-1].get("why", ""), "full", "and the game says what it says at any pickup")
	rig.s = rig.s.copy()
	rig.s.bags = {}
	rig.work("a", Lock.CARTON)
	t.eq(rig.nums()[3], 2, "it can be taken later")

func test_two_players_at_once(t: T) -> void:
	var rig := Rig.new("pz1-0", ["a", "b"])
	rig.stand("a")
	rig.stand("b", 0.95, 0.35)
	var was := rig.nums()
	rig.press = {"a": 1, "b": 1}
	rig.tick()
	t.eq(int(rig.nums()[1]), (int(was[1]) + 2) % 6, "two hands on one drum in one tick: both count")
	rig.turn_to_code("a")
	# One press short: a turns the last drum and b pulls, in one tick. The host takes a first.
	for _k in 5:
		rig.work("a", 2)
	rig.press = {"a": 2, "b": Lock.HANDLE}
	rig.tick()
	t.eq(rig.cab()["state"], &"opening", "a turn taken just before the pull counts for it")
	var other := Rig.new("pz1-0", ["a", "b"])
	other.stand("a")
	other.stand("b", 0.95, 0.35)
	other.turn_to_code("a")
	for _k in 5:
		other.work("a", 2)
	other.press = {"b": 2, "a": Lock.HANDLE}
	other.tick()
	t.eq(other.cab()["state"], &"stuck", "one taken just after it does not")

# --- 4. it can be done --------------------------------------------------------------------------------------

## The cabinet is solid for a walker, and leaves the way into the room as it was.
func test_the_cabinet_is_solid(t: T) -> void:
	var rig := Rig.new("pz1-0", ["a"])
	var from: Array = _before(rig.cab(), 1.2)
	var n := Vector2(sin(float(rig.cab()["yaw"])), cos(float(rig.cab()["yaw"])))
	var b: Move.Body = from[0]
	for _k in 60:
		b = Run.move_in_run(rig.s, b, -n.x * 0.05, -n.y * 0.05, 0.3)
	var out := (Vector2(b.x, b.z) - Vector2(float(rig.cab()["x"]), float(rig.cab()["z"]))).dot(n)
	t.check(absf(out - (Lock.DEEP + 0.3)) < 0.02, "a walker stops with their body at its front (%.2f m off the wall's face)" % out)

## One player, by the run's own walk (furniture and the cabinet solid): from the lift to the painting, to the cabinet,
## the drums, the pull, and both finds.
func test_alone(t: T) -> void:
	var worst := 0.0
	var most := 0
	for i in (8 if t.quick else 40):
		var rig := Rig.new("pz1-%d" % i, ["a"])
		if rig.cab().is_empty():
			continue
		var plan := rig.s.plan
		var body := Move.body_at_cell(plan, plan.landing)
		var walked := 0.0
		for goal: Dictionary in [rig.paint(), rig.cab()]:
			var end: Move.Body = _before(goal, 1.0)[0]
			var got := _walk(rig.s, body, end)
			if not t.check(got[0] != null, "pz1-%d: the %s is walked to" % [i, "painting" if goal["state"] == &"paint" else "cabinet"]):
				return
			body = got[0]
			walked += float(got[1])
		rig.at["a"] = [body, _before(rig.cab(), 1.0)[1]]
		var presses := rig.turn_to_code("a") + 1
		rig.work("a", Lock.HANDLE)
		rig.tick(roundi(Lock.OPEN / DT) + 2)
		rig.work("a", Lock.ENVELOPE)
		rig.work("a", Lock.CARTON)
		presses += 2
		t.eq(rig.nums()[3], 3, "pz1-%d: alone, the envelope and the carton" % i)
		t.check(walked < 90.0 and presses < 30, "pz1-%d: %.0f s of walking, %d presses" % [i, walked, presses])
		worst = maxf(worst, walked)
		most = maxi(most, presses)
	t.note("the longest walk %.0f s, the most presses %d" % [worst, most])

## A walk along the plan's path at 3 m/s by the run's own moves: [the body there, seconds], [null, 0] when stuck.
static func _walk(s: Run.RunState, from: Move.Body, to: Move.Body) -> Array:
	var path := Floor.find_path(s.plan, Move.cell_of(s.plan, from), Move.cell_of(s.plan, to))
	var stops: Array = path.map(func(c: Floor.Pos) -> Move.Body: return Move.body_at_cell(s.plan, c))
	stops.append(to)
	var b := from
	var secs := 0.0
	for stop: Move.Body in stops:
		var tries := 0
		while Vector2(b.x - stop.x, b.z - stop.z).length() > (0.45 if stop != to else 0.2):
			var d := Vector2(stop.x - b.x, stop.z - b.z).limit_length(3.0 * DT)
			var nb := Run.move_in_run(s, b, d.x, d.y, 0.3)
			if Vector2(nb.x - b.x, nb.z - b.z).length() < 0.02:
				# Along whatever stands there.
				nb = Run.move_in_run(s, b, -d.y, d.x, 0.3)
			b = nb
			secs += DT
			tries += 1
			if tries > 200:
				return [null, 0.0]
	return [b, secs]

# ---------------------------------------------------------------------------------------------
# The same on the second skeleton (SK1; tests/plans.gd on_spine).

func test_where_it_is_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_where_it_is)

func test_it_keeps_off_a_danger_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_it_keeps_off_a_danger)
