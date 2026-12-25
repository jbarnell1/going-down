# PZ2, the breakers (sim/dangers/breakers.gd; its place on the dangers' base, sim/dangers.gd "extra").
#   1. Off unless asked by name: not in the shipped list, not in `all`; with it off a run is the run it was, and with it on
#      every danger of the floor is the danger it was, id for id, the plan is the plan it was, and the first lock's place
#      in the run is its own.
#   2. Where: at least 8 in 10 first Annex floors have one; four whole blocks on the panel's storey, none its own, the
#      lift's, an atrium's or a stair's, none with a danger in it; no spot of the panel's room sees into any of them;
#      the cabinet in one of them; all on bare wall and clear floor.
#   3. The rules: a pull, the dark and its end, one block at a time, two hands, the magnet, what it pays, once a run.
#   4. The resident and the instrument are what they were. Alone it can be done, and how long that is.
# Its live settings are tests/test_danger_breakers.gd's; the screen and the network tests/test_breakers_view.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Walls = preload("res://sim/walls.gd")
const Places = preload("res://sim/places.gd")
const Sight = preload("res://sim/sight.gd")
const Furniture = preload("res://sim/furniture.gd")
const Hides = preload("res://sim/hides.gd")
const Bot = preload("res://sim/bot.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Breakers = preload("res://sim/dangers/breakers.gd")
const Prop = preload("res://tests/prop_lens_lock.gd")

const Me = preload("res://tests/prop_breakers.gd")

const DT := 0.05
const EYE := 1.65
## The first Annex floor of a run in the game's own order of floors.
const DEPTH := 3

static func _rules(kinds: Array, entity := true, depth := DEPTH, lonely := false) -> HostRules:
	var rules := HostRules.new(entity, depth, Places.FULL, false, false, true)
	rules.dangers = Dangers.resolve(kinds)
	rules.furniture = true
	rules.furniture_layout = true
	rules.inventory = true
	rules.findables = true
	rules.lamp = true
	rules.flare = true
	rules.lonely = lonely
	return rules

static func _records(s: Run.RunState, ours := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers != null:
		for r in (s.dangers as DangerFx.DangerFloor).records:
			if (r["kind"] == &"breakers") == ours:
				out.append(r)
	return out

static func _floor_of(seed: String, kinds: Array, depth := DEPTH) -> Run.RunState:
	var rules := _rules(kinds, true, depth)
	var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], Places.FULL))
	return rules.step(s, [] as Array[Run.PlayerInput], DT).state

## A crew that stands where it is put and presses what it is told.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var at := {}
	var press := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, ids: Array[String], tuning := {}, entity := false, flares := true) -> void:
		rules = Me._rules(["breakers"], entity)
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
				i.gait = &"creep"
				if press.has(p.id):
					i.inv_op = &"lock"
					i.inv_arg = press[p.id]
				ins.append(i)
			press = {}
			var r := rules.step(s, ins, DT)
			s = r.state
			events.append_array(r.events)

	func panel() -> Dictionary:
		return Me._records(s)[0]

	func cab() -> Dictionary:
		return Me._records(s)[1]

	func stand(id: String, rec: Dictionary, out := 1.1, side := 0.0, turn := 0.0) -> void:
		at[id] = Prop._before(rec, out, side, turn)

	func work(id: String, thing: int) -> void:
		press[id] = thing
		tick()

	## The switch (0 to 3) of the cabinet's block, and one of another.
	func right() -> int:
		return (panel()["k"]["blocks"] as Array).find([cab()["n"][2], cab()["n"][3]])

	func wrong() -> int:
		return (right() + 1) % 4

	## Whether the rules hold the middle of switch `i`'s block dark.
	func dark(i: int) -> bool:
		var c: Array = panel()["k"]["blocks"][i]
		return DangerFx.dark_at(s.dangers, int(panel()["level"]), float(c[0]) + 6.0, float(c[1]) + 6.0, s.t)

	func darks() -> Array:
		return range(4).filter(func(i: int) -> bool: return dark(i))

	func count(type: String, cue := "") -> int:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == type and (cue == "" or str(e.get("cue", "")) == cue)).size()

	func member(id: String) -> RefCounted:
		return Run.Instr.member(s.crew, id)

static func _ticks(secs: float) -> int:
	return roundi(secs / DT)

# --- 1. off unless asked ------------------------------------------------------------------------------------

func test_off_unless_asked_by_name(t: T) -> void:
	t.check(not Dangers.data_enabled().has(&"breakers"), "not in the shipped list")
	t.check(not Dangers.all_kinds().has(&"breakers") and not Dangers.resolve(["all"]).has(&"breakers"), "not in all: it is not a danger")
	t.check(not HostRules.dangers_by_arg().has(&"breakers"), "and not in the rooms without its start argument")
	t.check(FileAccess.get_file_as_string("res://net/host_rules.gd").contains("if test_on.has(\"breakers\") or _arg_on(\"breakers\"):"), "breakers=1 asks for it")
	HostRules.test_on = ["breakers"]
	t.check(HostRules.dangers_by_arg().has(&"breakers"), "and with it a room has it")
	HostRules.test_on = []
	for depth: int in [1, 2, 3]:
		var s := _floor_of("pz2-place", ["breakers"], depth)
		t.eq(_records(s).size(), 2 if s.plan.place == &"annex" else 0, "floor %d (%s): the Annex only" % [depth, s.plan.place])
	t.eq(_floor_of("pz2-place", ["breakers"]).plan.place, &"annex", "(floor %d is the Annex)" % DEPTH)

func test_the_floor_and_its_dangers_are_what_they_were(t: T) -> void:
	var with_dangers := 0
	for i in (6 if t.quick else 20):
		var seed := "pz2-same-%d" % i
		var off := _floor_of(seed, ["all"])
		var on := _floor_of(seed, ["all", "breakers"])
		t.eq(Floor.hash_plan(on.plan), Floor.hash_plan(off.plan), "%s: the plan" % seed)
		t.eq(var_to_str(_records(on, false)), var_to_str(_records(off, false)), "%s: the dangers, id for id" % seed)
		with_dangers += 1 if not _records(off, false).is_empty() else 0
		t.eq(Dangers.block(_floor_of(seed, [])), null, "%s: with nothing on, nothing is sent" % seed)
		t.check(not JSON.stringify(Protocol.enc_dangers(Dangers.block(off))).contains("breakers"), "%s: none of its records are sent with it off" % seed)
	t.check(with_dangers > 0, "floors with dangers on them were compared (%d)" % with_dangers)

## A run may have both: the Clinic's lock on its first floor, this on the Annex's.
func test_beside_the_first_lock(t: T) -> void:
	var clinic := _floor_of("pz1-0", ["lens_lock", "breakers"], 1)
	var d := clinic.dangers as DangerFx.DangerFloor
	t.eq(d.records.map(func(r: Dictionary) -> StringName: return r["kind"]), [&"lens_lock", &"lens_lock"], "the Clinic has its lock")
	t.check(Dangers._may_place_extra(clinic, d, &"breakers", "0:2:0"), "which does not use up this one's place")
	var annex := _floor_of("pz2-0", ["lens_lock", "breakers"])
	t.eq(_records(annex).size(), 2, "and the Annex has this")
	t.check(Dangers._may_place_extra(annex, annex.dangers, &"lens_lock", "0:3:0"), "nor this one the lock's")

## Two bots creep about with their instruments up; `noisy`: the panel is worked through its own rules every six seconds.
static func _night(seed: String, on: bool, secs: float, noisy := false) -> Array:
	var ids: Array[String] = ["a", "b"]
	var rules := _rules(["breakers"] if on else [], true, DEPTH, true)
	var s := rules.prepare(Run.create_run(seed, ids, Places.FULL))
	var bots: Array = []
	for n in 2:
		bots.append(Bot.create_bot(s.plan, ids[n], seed + ":bots", 0.3 + 0.3 * n))
	var out := PackedStringArray()
	var clacks := 0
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
		if noisy and on and k % 120 == 60 and not _records(s).is_empty():
			# The clack itself, by the base's own asks: the bots' walk is not touched, and no block goes dark.
			var c := Dangers.Ctx.new()
			c.s = s
			c.d = s.dangers
			c.players = s.players
			c.events = r.events
			c.t = s.t
			c.kind = &"breakers"
			var rec := _records(s)[0]
			Dangers._ask(c, &"noise", rec, [Move.Body.make(rec["x"], rec["z"], rec["level"], rec["y"]), Breakers.CLACK_LOUD, "a"])
			clacks += 1
		for m in s.crew.members:
			recorded += 1 if m.instrument.rate > 0.0 else 0
		out.append(Prop._line(s, r.events))
	return [out, clacks, recorded]

func test_the_resident_and_the_instrument_do_not_know(t: T) -> void:
	var secs := 45.0 if t.quick else 150.0
	var recorded := 0
	for seed: String in ["pz2-0", "pz2-1", "pz2-2"]:
		var off := _night(seed, false, secs)
		var on := _night(seed, true, secs, true)
		var first := -1
		for k in (off[0] as PackedStringArray).size():
			if off[0][k] != on[0][k]:
				first = k
				break
		t.check(first < 0, "%s: every instrument and the Temp, tick for tick, with the panel there and clacking %d times (first difference at tick %d)" % [seed, on[1], first])
		t.check(int(on[1]) > 0, "%s: it clacked" % seed)
		recorded += int(on[2])
	t.check(recorded > 0, "the instruments did read something (%d ticks)" % recorded)

# --- 2. where ---------------------------------------------------------------------------------------------

func test_where_it_is(t: T) -> void:
	var seeds := 40 if t.quick else 200
	var got := 0
	var side := 0
	var digest := ""
	for i in seeds:
		var seed := "pz2-%d" % i
		var s := _floor_of(seed, ["all", "breakers"])
		var recs := _records(s)
		if i < 6:
			digest += var_to_str(recs)
		if recs.is_empty():
			continue
		got += 1
		t.eq(recs.size(), 2, "%s: the panel and the cabinet" % seed)
		var bad := _faults(s, recs[0], recs[1], i < (5 if t.quick else 40))
		t.check(bad.is_empty(), "%s: %s" % [seed, "; ".join(bad)])
		side += 1 if Prop._room_of(s.plan, recs[0]).branch == &"side" else 0
		if i < 6:
			t.eq(var_to_str(_records(_floor_of(seed, ["all", "breakers"]))), var_to_str(recs), "%s: the same again" % seed)
	t.check(got * 100 >= seeds * 80, "at least 80 in 100 first floors have one (%d of %d)" % [got, seeds])
	t.eq(digest.md5_text(), DIGEST, "the same panels as on every other start of the engine and every machine")
	t.note("%d of %d floors, %d with the panel in a stores or a closet" % [got, seeds, side])

const DIGEST := "3ec8cf8dfeda7b5dfdb8be8caa2b8729"

## A room is only said not to see into a block when no line from its floor does (rooms of every kind, not only those the
## placement likes: from a side room hardly any block is seen at all).
func test_what_a_room_sees(t: T) -> void:
	var seen := 0
	var unseen := 0
	for i in (1 if t.quick else 6):
		var plan := _floor_of("pz2-%d" % i, []).plan
		for n in range(0, plan.rooms.size(), 3):
			var r := plan.rooms[n]
			if not Prop.Lock.closed_room(plan, r):
				continue
			for b in Breakers.blocks_of(plan, []):
				if not b.fits or b.level != r.level or b.has(r.level, r.x, r.y):
					continue
				var line := _line_into(plan, r, b)
				if line:
					seen += 1
					t.check(Breakers.room_sees(plan, r, b), "pz2-%d: room %d sees into the block at %d, %d" % [i, r.id, b.x, b.y])
				else:
					unseen += 1
	t.check(seen > 0 and unseen > 0, "(%d pairs with a line, %d without)" % [seen, unseen])

static func _line_into(plan: Floor.FloorPlan, r: Floor.Room, b: Breakers.Block) -> bool:
	var y := b.level * Move.LEVEL_HEIGHT + 1.5
	for x in r.w:
		for z in r.h:
			for c in 36:
				if Sight.has_line_of_sight(plan, Sight.Point3.make((r.x + x) * 2.0 + 1.0, y, (r.y + z) * 2.0 + 1.0, r.level), Sight.Point3.make((b.x + c % 6) * 2.0 + 1.0, y, (b.y + c / 6) * 2.0 + 1.0, b.level)):
					return true
	return false

## Everything the placement promises, asked again from the plan alone.
static func _faults(s: Run.RunState, panel: Dictionary, cab: Dictionary, look: bool) -> PackedStringArray:
	var bad := PackedStringArray()
	var plan := s.plan
	var level := int(panel["level"])
	var ra := Prop._room_of(plan, panel)
	var rb := Prop._room_of(plan, cab)
	if ra == null or rb == null or int(cab["level"]) != level:
		bad.append("not in two rooms of one storey")
		return bad
	var pieces := Furniture.pieces_for(plan, plan.seed, plan.depth, true)
	var hides := Hides.hides_for(plan)
	for r: Dictionary in [panel, cab]:
		var is_cab: bool = r == cab
		var half := 0.42 if is_cab else 0.46
		var n := Vector2(roundf(sin(float(r["yaw"]))), roundf(cos(float(r["yaw"]))))
		var along := Vector2(n.y, -n.x)
		var line := Vector2(float(r["x"]), float(r["z"])) - n * 0.07
		var v := Vector2i(-roundi(n.x), -roundi(n.y))
		for u: float in [-half, 0.0, half]:
			var p := line + along * u + n
			var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
			if Walls.edge_kind(plan, level, c.x, c.y, c.x + v.x, c.y + v.y) != Walls.WALL:
				bad.append("not on a plain wall")
		if absf(line.dot(n) - roundf(line.dot(n) / 2.0) * 2.0) > 0.001:
			bad.append("off the wall line")
		var a := line - along * half
		var b := line + along * half
		# The panel and a body before it; the cabinet, its door's swing (0.22 m past its left side) and a body.
		var box := Rect2(a - along * (0.22 if is_cab else 0.0), Vector2.ZERO).expand(b).expand(b + n * (1.45 if is_cab else 0.85)).abs()
		for pc in pieces:
			if pc.level == level and Rect2(pc.foot.position / 100.0, pc.foot.size / 100.0).intersects(box):
				bad.append("%s stands in it" % pc.kind)
		for h in hides:
			if h.level == level and (box.grow(0.3).has_point(Vector2(h.front.x, h.front.y) / 100.0) or box.grow(0.3).has_point(Vector2(h.inside.x, h.inside.y) / 100.0)):
				bad.append("on a hide")
		for d in _records(s, false):
			if int(d["level"]) == level and Vector2(float(d["x"]), float(d["z"])).distance_to(line) < 2.9:
				bad.append("at a danger (%s)" % d["kind"])
		for d in plan.doors:
			if d.level == level and Vector2(d.ax + d.bx + 1, d.ay + d.by + 1).distance_to(Vector2(float(r["x"]), float(r["z"]))) < 1.05:
				bad.append("in a doorway")
		var steps := Floor.distances_from(plan, plan.landing)[Floor.pos_index(plan, Move.cell_of(plan, Prop._before(r, 0.93)[0]))]
		if steps < 5:
			bad.append("%d cells from the lift" % steps)
	var blocks: Array = panel["k"]["blocks"]
	var seen := {}
	for c: Array in blocks:
		seen[str(c)] = true
	if seen.size() != 4:
		bad.append("not four different blocks")
	if not blocks.has([cab["n"][2], cab["n"][3]]):
		bad.append("the cabinet's block is none of them")
	if not Rect2(cab["n"][2], cab["n"][3], 12.0, 12.0).has_point(Vector2(float(cab["x"]), float(cab["z"]))):
		bad.append("the cabinet is not in its block")
	for c: Array in blocks:
		var x0 := roundi(float(c[0]) / 2.0)
		var y0 := roundi(float(c[1]) / 2.0)
		var rect := Rect2(c[0], c[1], 12.0, 12.0)
		if rect.has_point(Vector2(float(panel["x"]), float(panel["z"]))):
			bad.append("the panel's own block")
		for d in _records(s, false):
			if int(d["level"]) == level and rect.has_point(Vector2(float(d["x"]), float(d["z"]))):
				bad.append("a danger in a block (%s)" % d["kind"])
		var rooms := 0
		for i in 6:
			for v: Array in [[Vector2i(x0 + i, y0), Vector2i(0, -1)], [Vector2i(x0 + i, y0 + 5), Vector2i(0, 1)], [Vector2i(x0, y0 + i), Vector2i(-1, 0)], [Vector2i(x0 + 5, y0 + i), Vector2i(1, 0)]]:
				var o: Vector2i = v[0] + v[1]
				# Its corridors stay lit: what is outside it is never one of its rooms.
				if Floor.cell_at(plan, level, o.x, o.y) == Floor.ROOM:
					bad.append("a block that is not a whole block")
			for j in 6:
				var kind := Floor.cell_at(plan, level, x0 + i, y0 + j)
				if kind in [Floor.STAIR, Floor.ATRIUM_OPEN, Floor.LANDING, Floor.CORRIDOR]:
					bad.append("%s in a block" % kind)
				var id := Floor.room_id_at(plan, level, x0 + i, y0 + j)
				if id >= 0:
					rooms += 1
					for room in plan.rooms:
						if room.id == id and (room.kind == &"lobby" or room.kind == &"atrium"):
							bad.append("the %s's block" % room.kind)
		if rooms == 0:
			bad.append("a block with no rooms")
	if look:
		# Every half metre of the panel's room against the middle of every cell of the four blocks, standing and crouched.
		for x in ra.w * 4 - 1:
			for z in ra.h * 4 - 1:
				for y: float in [1.0, EYE]:
					var e := Sight.Point3.make(ra.x * 2.0 + 0.5 + x * 0.5, float(panel["y"]) + y, ra.y * 2.0 + 0.5 + z * 0.5, level)
					for c: Array in blocks:
						for i in 36:
							if Sight.has_line_of_sight(plan, e, Sight.Point3.make(float(c[0]) + 1.0 + 2.0 * (i % 6), float(panel["y"]) + 1.2, float(c[1]) + 1.0 + 2.0 * (i / 6), level)):
								bad.append("a block is seen into from the panel's room")
								return bad
	return bad

func test_once_a_run(t: T) -> void:
	var s := _floor_of("pz2-0", ["breakers"])
	var d := s.dangers as DangerFx.DangerFloor
	t.eq(_records(s).size(), 2, "the first Annex floor has it")
	t.check(Dangers._may_place_extra(s, d, &"breakers", d.floor_key), "a host who puts the crew back on that floor finds it again")
	t.check(not Dangers._may_place_extra(s, d, &"breakers", "0:7:0"), "a deeper Annex has none")
	t.check(Dangers._may_place_extra(s, DangerFx.DangerFloor.new(), &"breakers", "0:7:0"), "a run whose first Annex had no room for one may still get it on a later one")

# --- 3. the rules --------------------------------------------------------------------------------------------

func test_a_pull_cuts_one_block(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	rig.stand("a", rig.panel())
	t.eq([rig.panel()["state"], rig.darks()], [&"up", []], "all four on, nothing dark")
	for i in 4:
		rig.tick(10)
		rig.work("a", Breakers.SWITCH + i)
		t.eq(rig.panel()["state"], Breakers.DOWN[i], "switch %d comes down" % i)
		t.eq(rig.darks(), [], "the rules' dark waits for the slowest screen")
		rig.tick(_ticks(Breakers.LEAD) + 1)
		t.eq(rig.darks(), [i], "then its block is dark, and only its block")
		t.eq([rig.panel()["n"][1], rig.panel()["n"][2]], rig.panel()["k"]["blocks"][i], "and the screens are told which")
	t.eq(rig.count("dangerNoise"), 4, "one clack a pull, though the one before goes back up")
	var e: Dictionary = rig.events.filter(func(x: Dictionary) -> bool: return x["type"] == "dangerNoise")[0]
	t.eq([e["loud"], e["by"]], [Breakers.CLACK_LOUD, "a"], "an honest noise of its reach, by who pulled")
	var wire := JSON.stringify(Protocol.enc_dangers(Dangers.block(_floor_of("pz2-0", ["breakers"]))))
	t.check(not wire.contains("blocks") and (wire.contains("[0.0,0.0,0.0]") or wire.contains("[0,0,0]")), "which switch is which block is not on the wire before it is pulled")

func test_the_dark_is_inside_the_block_and_its_corridors_stay_lit(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	rig.stand("a", rig.panel())
	var i := rig.wrong()
	rig.work("a", Breakers.SWITCH + i)
	rig.tick(_ticks(Breakers.LEAD) + 1)
	var c: Array = rig.panel()["k"]["blocks"][i]
	var level := int(rig.panel()["level"])
	var at := func(x: float, z: float) -> bool: return DangerFx.dark_at(rig.s.dangers, level, float(c[0]) + x, float(c[1]) + z, rig.s.t)
	t.check(at.call(6.0, 6.0) and at.call(1.2, 1.2) and at.call(10.8, 10.8), "dark from corner to corner of the block")
	t.check(not at.call(1.0, 6.0) and not at.call(-0.5, 6.0) and not at.call(6.0, 12.5) and not at.call(11.0, 6.0), "but not at its walls nor in the corridors round it")
	t.check(not DangerFx.dark_at(rig.s.dangers, 1 - level, float(c[0]) + 6.0, float(c[1]) + 6.0, rig.s.t), "nor on the other storey")

func test_it_throws_itself_back(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	rig.stand("a", rig.panel())
	rig.work("a", Breakers.SWITCH)
	var t0 := rig.s.t
	rig.stand("a", rig.cab())
	while rig.panel()["state"] != &"up" and rig.s.t - t0 < 60.0:
		rig.tick()
	t.check(absf(rig.s.t - t0 - Breakers.DARK) < 0.11, "after %s s (%.2f)" % [Breakers.DARK, rig.s.t - t0])
	t.eq(rig.darks(), [], "and the lights are back at once")
	var last: Dictionary = rig.events.filter(func(x: Dictionary) -> bool: return x["type"] == "dangerNoise")[-1]
	t.eq([rig.count("dangerNoise"), last["by"]], [2, ""], "with a clack that is nobody's")
	for k in 6:
		rig.stand("a", rig.panel())
		rig.tick(_ticks(Breakers.REST) + 1)
		rig.work("a", Breakers.SWITCH + k % 4)
		t.eq(rig.panel()["state"], Breakers.DOWN[k % 4], "pulled again: nothing wears out or locks")
	t.eq(rig.s.players[0].status, &"ok", "nobody is hurt")

func test_a_switch_is_pushed_back_by_hand(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	rig.stand("a", rig.panel())
	rig.work("a", Breakers.SWITCH + 2)
	rig.work("a", Breakers.SWITCH + 2)
	t.eq(rig.panel()["state"], &"three", "not in the first moment: it is still moving")
	rig.tick(_ticks(Breakers.LEAD) + 1)
	t.eq(rig.darks(), [2], "(dark)")
	rig.work("a", Breakers.SWITCH + 2)
	t.eq(rig.panel()["state"], &"three", "nor by a second press right after the first")
	rig.tick(_ticks(Breakers.REST) + 1)
	rig.work("a", Breakers.SWITCH + 2)
	t.eq([rig.panel()["state"], rig.darks()], [&"up", []], "pushed up, and the lights are back")
	# As fast as hands go: no block changes twice in any second.
	var changes: Array[float] = []
	var was := false
	for _k in 300:
		rig.work("a", Breakers.SWITCH + 1)
		var now: bool = rig.panel()["state"] == &"two"
		if now != was:
			changes.append(rig.s.t)
			was = now
	var most := 0
	for a in changes:
		most = maxi(most, changes.filter(func(b: float) -> bool: return b >= a and b < a + 1.0 - 1e-6).size())
	t.check(most <= 1 and changes.size() > 8, "mashed, a block changes at most %d times a second" % most)

func test_two_hands_at_once(t: T) -> void:
	for swap: bool in [false, true]:
		var rig := Rig.new("pz2-0", ["a", "b"])
		rig.stand("a", rig.panel())
		rig.stand("b", rig.panel(), 1.1, 0.3)
		rig.press = {"b": Breakers.SWITCH + (0 if swap else 3), "a": Breakers.SWITCH + (3 if swap else 0)}
		rig.tick()
		t.eq(rig.panel()["state"], &"one" if swap else &"four", "two switches in one tick: taken in the run's order of players, so b's is the one that stays")
		rig.tick(_ticks(Breakers.LEAD) + 1)
		t.eq(rig.darks(), [0 if swap else 3], "and one block is dark, not two")
	var one := Rig.new("pz2-0", ["a", "b"])
	one.stand("a", one.panel())
	one.stand("b", one.panel(), 1.1, 0.3)
	one.press = {"a": Breakers.SWITCH + 1, "b": Breakers.SWITCH + 1}
	one.tick()
	t.eq(one.panel()["state"], &"two", "two hands on one switch: it is down")

func test_who_may_work_it(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	for row: Array in [[3.2, 0.0, 0.0, false, "three metres off"], [1.1, 0.0, PI, false, "with their back to it"], [1.1, 0.0, 0.0, true, "before it, facing it"]]:
		rig.stand("a", rig.panel(), row[0], row[1], row[2])
		rig.work("a", Breakers.SWITCH)
		t.eq(rig.panel()["state"] != &"up", row[3], "a player %s" % row[4])
	rig = Rig.new("pz2-0", ["a"])
	rig.stand("a", rig.panel())
	var up: Array = rig.at["a"]
	rig.at["a"] = [Move.Body.make(up[0].x, up[0].z, 1 - up[0].level, 3.2 * (1 - up[0].level)), up[1]]
	rig.work("a", Breakers.SWITCH)
	t.eq(rig.panel()["state"], &"up", "nobody on the other storey")
	var w := Dangers.Api.Who.new()
	var k := Dangers.Api.Tick.new()
	k.plan = rig.s.plan
	w.body = up[0]
	w.yaw = up[1]
	t.check(not Breakers.may_work(rig.panel(), Breakers.SWITCH, w, k), "nobody who is down, out or gone")
	w.up = true
	t.check(Breakers.may_work(rig.panel(), Breakers.SWITCH, w, k), "(the same player up may)")
	w.hidden = true
	t.check(not Breakers.may_work(rig.panel(), Breakers.SWITCH, w, k), "nobody in a hide")
	# The first lock's numbers and this one's never meet.
	rig.stand("a", rig.panel())
	for n in 8:
		rig.work("a", n)
	t.eq(rig.panel()["state"], &"up", "the first lock's numbers do nothing here")

func test_no_light_no_lock(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a", "b"])
	rig.stand("a", rig.panel())
	rig.stand("b", rig.cab())
	rig.work("b", Breakers.TRY)
	t.eq([rig.cab()["state"], rig.count("dangerCue", "held"), rig.count("dangerNoise")], [&"shut", 1, 0], "while the lamp burns: a thunk, and no noise a resident could hear")
	rig.press = {"b": Breakers.ENVELOPE}
	rig.tick()
	t.eq(int(rig.cab()["n"][0]), 0, "nothing is taken through the shut door")
	rig.work("a", Breakers.SWITCH + rig.wrong())
	rig.tick(20)
	rig.work("b", Breakers.TRY)
	t.eq(rig.cab()["state"], &"shut", "another block's dark does not let it go")
	rig.work("a", Breakers.SWITCH + rig.right())
	rig.tick(_ticks(Breakers.LEAD) + 1)
	t.eq(rig.cab()["state"], &"shut", "its own dark lets go, but somebody has to open it")
	rig.work("b", Breakers.DOOR)
	t.eq([rig.cab()["state"], rig.count("dangerCue", "open")], [&"opening", 1], "and then it opens")
	rig.work("b", Breakers.ENVELOPE)
	t.eq(int(rig.cab()["n"][0]), 0, "nothing can be taken while the door swings")
	rig.tick(_ticks(Breakers.OPEN) + 1)
	rig.tick(_ticks(Breakers.DARK) + 5)
	t.eq([rig.panel()["state"], rig.cab()["state"]], [&"up", &"open"], "the lights come back and it stays open")

func test_a_press_on_its_way_counts(t: T) -> void:
	# Late: the lamp was still dark on that player's screen when they pressed.
	for row: Array in [[Breakers.GRACE - 0.15, &"opening"], [Breakers.GRACE + 0.15, &"shut"]]:
		var rig := Rig.new("pz2-0", ["a", "b"])
		rig.stand("a", rig.panel())
		rig.stand("b", rig.cab())
		rig.work("a", Breakers.SWITCH + rig.right())
		rig.tick(20)
		rig.work("a", Breakers.SWITCH + rig.right())
		rig.tick(_ticks(row[0]) - 1)
		rig.work("b", Breakers.DOOR)
		rig.tick(_ticks(Breakers.WAIT) + 2)
		t.eq(rig.cab()["state"], row[1], "%.2f s after the lights came back" % row[0])
	# Early: the lamp went out on the screen with the pull; the rules' dark is a moment behind it.
	var rig := Rig.new("pz2-0", ["a", "b"])
	rig.stand("a", rig.panel())
	rig.stand("b", rig.cab())
	rig.work("a", Breakers.SWITCH + rig.right())
	rig.work("b", Breakers.DOOR)
	rig.tick(_ticks(Breakers.LEAD) + 1)
	t.eq([rig.cab()["state"], rig.count("dangerCue", "held")], [&"opening", 0], "pressed the moment the lamp died: it opens, with no thunk")
	# A lie: DOOR asked while everything is lit is only a thunk, a moment later.
	var lie := Rig.new("pz2-0", ["a"])
	lie.stand("a", lie.cab())
	lie.work("a", Breakers.DOOR)
	lie.tick(20)
	t.eq([lie.cab()["state"], lie.count("dangerCue", "held")], [&"shut", 1], "asked in the light, whatever the screen said: it holds")

## The lift's own blink and blackout put the block's lights out as well: no light, no lock.
func test_the_lifts_blink_lets_it_go(t: T) -> void:
	for on: bool in [false, true]:
		var rig := Rig.new("pz2-0", ["a"])
		rig.stand("a", rig.cab())
		rig.tick()
		var s := rig.s.copy()
		if on:
			s.blink = Run.BlinkState.new()
			s.blink.ends_at = s.t + 1.0
		var i := Run.PlayerInput.make("a", rig.at["a"][0], EYE, rig.at["a"][1], 0.0, 90.0, 70.0)
		i.inv_op = &"lock"
		i.inv_arg = Breakers.TRY
		var events: Array[Dictionary] = []
		Dangers.step(s, [i] as Array[Run.PlayerInput], DT, events)
		t.eq(_records(s)[1]["state"], &"opening" if on else &"shut", "in the lift's blink" if on else "(and not without it)")

func test_what_it_pays(t: T) -> void:
	for flares: bool in [true, false]:
		var rig := Rig.new("pz2-0", ["a", "b"], {}, false, flares)
		rig.stand("a", rig.cab())
		rig.stand("b", rig.cab(), 1.1, 0.35)
		_open_it(rig)
		var worth := Dangers.drawer_worth(rig.s)
		var quota := rig.s.floor_earned
		rig.work("a", Breakers.ENVELOPE)
		t.eq(Run.found_on(rig.member("a").tape), float(roundi(3.0 * worth)), "the envelope: three drawers' worth of found credits, on the tape of who took it")
		t.check(worth > 0.0 and rig.s.floor_earned == quota, "never the floor quota")
		rig.work("b", Breakers.ENVELOPE)
		t.check(Run.found_on(rig.member("b").tape) == 0.0 and rig.count("dangerFound") == 1, "taken once, for everyone")
		var item := "flare" if flares else "juice"
		var had: int = Run.items_in_world(rig.s).get(item, 0)
		rig.work("b", Breakers.GIFT)
		t.eq(int(Run.items_in_world(rig.s).get(item, 0)) - had, 1, "and one %s" % item)
		t.eq([rig.count("dangerFlare"), rig.count("dangerCarton")], [1, 0] if flares else [0, 1], "a flare where the run has them, else a carton")
		rig.work("a", Breakers.GIFT)
		t.eq(int(Run.items_in_world(rig.s).get(item, 0)) - had, 1, "once")
		t.eq([rig.cab()["state"], int(rig.cab()["n"][0])], [&"open", 3], "it stands open and empty")

static func _open_it(rig: Rig) -> void:
	var k := rig.s.dangers as DangerFx.DangerFloor
	k.forced = {int(rig.cab()["id"]): &"opening"}
	rig.tick(_ticks(Breakers.OPEN) + 3)

func test_full_hands_leave_the_flare(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	rig.stand("a", rig.cab())
	_open_it(rig)
	var bag := Run.Inventory.Bag.new()
	bag.slots = [["flash", 1], ["glow", 1], ["salts", 1], ["toy", 1]]
	rig.s = rig.s.copy()
	rig.s.bags = {"a": bag}
	rig.work("a", Breakers.GIFT)
	t.check(int(rig.cab()["n"][0]) == 0 and rig.count("dangerFlare") == 0, "with four things in hand it stays on its shelf")
	t.eq(rig.events[-1].get("why", ""), "full", "and the game says what it says at any pickup")
	rig.s = rig.s.copy()
	rig.s.bags = {}
	rig.work("a", Breakers.GIFT)
	t.eq(int(rig.cab()["n"][0]), 2, "it can be taken later")

## What the residents do in it is the base's own question, answered as for any dark: one inside is unseen (as in a blink),
## one at the block's walls or in a corridor is not.
func test_residents_in_the_dark(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	rig.stand("a", rig.panel())
	rig.work("a", Breakers.SWITCH + rig.right())
	rig.tick(_ticks(Breakers.LEAD) + 1)
	var c: Array = rig.panel()["n"]
	var level := int(rig.panel()["level"])
	var inside := Move.Body.make(float(c[1]) + 6.0, float(c[2]) + 6.0, level, 3.2 * level)
	var door := Move.Body.make(float(c[1]) + 0.3, float(c[2]) + 6.0, level, 3.2 * level)
	var eye := Move.Body.make(float(c[1]) + 6.0, float(c[2]) + 8.0, level, 3.2 * level)
	t.check(DangerFx.hides_resident(rig.s.dangers, inside, eye, rig.s.t, 2.0), "one well inside the dark is not seen")
	t.check(not DangerFx.hides_resident(rig.s.dangers, door, eye, rig.s.t, 2.0), "one in a doorway is, by the light of the corridor")
	rig.tick(_ticks(Breakers.REST) + 1)
	rig.work("a", Breakers.SWITCH + rig.right())
	t.check(not DangerFx.hides_resident(rig.s.dangers, inside, eye, rig.s.t, 2.0), "and it is over the moment the switch goes up, before any screen lights the room")

# --- 4. it can be done --------------------------------------------------------------------------------------

## The time on foot at walking pace between two spots of one storey, everything solid counted: the shortest way over a
## grid of STEP metres on the cells of the floor's own path and those beside it, each step one the run itself lets a body
## make. -1 when there is none.
const STEP := 0.25
static func _on_foot(s: Run.RunState, from: Move.Body, to: Move.Body) -> float:
	var near := {}
	for c: Floor.Pos in Floor.find_path(s.plan, Move.cell_of(s.plan, from), Move.cell_of(s.plan, to)):
		for x in range(-1, 2):
			for y in range(-1, 2):
				near[Vector2i(c.x + x, c.y + y)] = true
	var ways: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	var best := {Vector2i.ZERO: 0}
	# Lengths in hundredths of a step (a straight one 100, a slanted one 141), taken by the length so far and the least
	# there can be to go.
	var goal := Vector2i(roundi((to.x - from.x) / STEP), roundi((to.z - from.z) / STEP))
	var left := func(p: Vector2i) -> int:
		var d := (goal - p).abs()
		return maxi(0, maxi(d.x, d.y) * 100 + mini(d.x, d.y) * 41 - 200)
	var at: int = left.call(Vector2i.ZERO)
	var open := {at: [Vector2i.ZERO]}
	var last := at
	var done := {}
	while at <= last:
		var row: Array = open.get(at, [])
		var k := 0
		while k < row.size():
			var p: Vector2i = row[k]
			k += 1
			if done.has(p):
				continue
			done[p] = true
			var so_far: int = best[p]
			var b := Move.Body.make(from.x + p.x * STEP, from.z + p.y * STEP, from.level, from.y)
			if Vector2(b.x - to.x, b.z - to.z).length() < STEP:
				return so_far / 100.0 * STEP / Breakers.PACE
			for w in ways:
				var q := p + w
				var len: int = so_far + (141 if w.x != 0 and w.y != 0 else 100)
				if best.get(q, len + 1) <= len or not near.has(Vector2i(floori((from.x + q.x * STEP) / 2.0), floori((from.z + q.y * STEP) / 2.0))):
					continue
				var nb := Run.move_in_run(s, b, w.x * STEP, w.y * STEP, 0.3)
				if absf(nb.x - b.x - w.x * STEP) + absf(nb.z - b.z - w.y * STEP) > 0.01:
					continue
				best[q] = len
				var by: int = maxi(at, len + int(left.call(q)))
				if not open.has(by):
					open[by] = []
				(open[by] as Array).append(q)
				last = maxi(last, by)
		open.erase(at)
		at += 1
	return -1.0

## One player at walking pace by the run's own moves (furniture and both boxes solid): the panel to the cabinet inside
## the dark, and the longest way there is alone: the lift to the panel, then the cabinet's switch tried last, walking to
## the cabinet and back after each.
func test_alone(t: T) -> void:
	var walks: Array[float] = []
	var worst := 0.0
	var done := 0
	for i in (3 if t.quick else 60):
		var rig := Rig.new("pz2-%d" % i, ["a"])
		if _records(rig.s).is_empty():
			continue
		var plan := rig.s.plan
		var before_panel: Array = Prop._before(rig.panel(), 1.0)
		var before_cab: Array = Prop._before(rig.cab(), 1.1)
		var there := Floor.distances_from(plan, plan.landing)[Floor.pos_index(plan, Move.cell_of(plan, before_panel[0]))] * 2.0 / Breakers.PACE
		var go := _on_foot(rig.s, before_panel[0], before_cab[0])
		if not t.check(there > 0.0 and go > 0.0, "pz2-%d: the panel and the cabinet are walked to (%.1f, %.1f s)" % [i, there, go]):
			continue
		t.check(go <= 20.0, "pz2-%d: %.1f s from the panel to the cabinet" % [i, go])
		walks.append(go)
		var order: Array = range(4).filter(func(k: int) -> bool: return k != rig.right())
		order.append(rig.right())
		var from := rig.s.t
		for k: int in order:
			rig.at["a"] = before_panel
			rig.tick(_ticks(Breakers.REST) + 1)
			rig.work("a", Breakers.SWITCH + k)
			t.eq(rig.panel()["state"], Breakers.DOWN[k], "pz2-%d: the switch comes down" % i)
			rig.at["a"] = before_cab
			rig.tick(_ticks(go))
			rig.work("a", Breakers.DOOR if k == rig.right() else Breakers.TRY)
			t.eq(rig.cab()["state"], &"opening" if k == rig.right() else &"shut", "pz2-%d: try %d" % [i, order.find(k) + 1])
			if k != rig.right():
				rig.tick(_ticks(go))
		rig.tick(_ticks(Breakers.OPEN) + 1)
		rig.work("a", Breakers.ENVELOPE)
		rig.work("a", Breakers.GIFT)
		t.eq(int(rig.cab()["n"][0]), 3, "pz2-%d: alone, both finds" % i)
		worst = maxf(worst, rig.s.t - from + there)
		done += 1
	t.check(done > 0, "floors walked: %d" % done)
	walks.sort()
	t.note("%d floors: panel to cabinet on foot %.1f s at the shortest, %.1f in the middle, %.1f at the longest, in %s s of dark; the longest night alone, lift to finds with the right switch last, %.0f s" % [
		done, walks[0], walks[walks.size() / 2], walks[-1], Breakers.DARK, worst])

## Both are solid for a walker.
func test_they_are_solid(t: T) -> void:
	var rig := Rig.new("pz2-0", ["a"])
	for row: Array in [[rig.panel(), Breakers.PANEL_DEEP], [rig.cab(), Breakers.CAB_DEEP]]:
		var n := Vector2(sin(float(row[0]["yaw"])), cos(float(row[0]["yaw"])))
		var b: Move.Body = Prop._before(row[0], 1.2)[0]
		for _k in 60:
			b = Run.move_in_run(rig.s, b, -n.x * 0.05, -n.y * 0.05, 0.3)
		var out := (Vector2(b.x, b.z) - Vector2(float(row[0]["x"]), float(row[0]["z"]))).dot(n)
		t.check(absf(out - (float(row[1]) + 0.3)) < 0.02, "a walker stops with their body at its front (%.2f m off the wall's face)" % out)
