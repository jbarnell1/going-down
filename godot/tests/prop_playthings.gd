# PZ5, the Playroom's playthings (sim/dangers/playthings.gd; their asks in sim/dangers.gd, what they do to the Minder in
# sim/seek.gd, the hiding pay in sim/run.gd).
#   1. Off unless asked by name, and then nothing moves: the plan, the floor's other dangers, what is sent.
#   2. Where: every floor gets its number for its crew, one of each sort at least, each in a zone of its own, against a
#      wall, in no way, before no hide, with one near enough to run to and none at hand; all of them reached on foot.
#   3. The three sorts: three stages each, kept as they are left, for anyone to go on with; the track is always solvable
#      and never solved as it stands; a wrong note begins the same tune again.
#   4. The Minder: the noises fill its bar by their amounts, blamed on who made them; the calm after a count takes none;
#      no toy can be worked while a count runs; it walks round the toys, and never through.
#   5. The pay: a third of a toy at each stage; as many toys as are said fill the floor; what was earned stays when its
#      earner is taken, and their tape drops as ever. The other places' locked chests count to their floor too, and only
#      in a run with the playthings.
#   6. Crews on foot, awake Minder and all: they fill the floor, mostly by the toys.
# The live settings and the room for one are tests/test_danger_playthings.gd's; the screen's tests/test_playthings_view.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Follow = preload("res://sim/follow.gd")
const Places = preload("res://sim/places.gd")
const Playroom = preload("res://sim/playroom.gd")
const Seek = preload("res://sim/seek.gd")
const Rng = preload("res://sim/rng.gd")
const Sight = preload("res://sim/sight.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Toys = preload("res://sim/dangers/playthings.gd")
const Api = preload("res://sim/dangers/api.gd")
const Cut = preload("res://tests/prop_breakers.gd")
const CR = preload("res://tests/prop_count_run.gd")
const Reach = preload("res://tests/prop_reach.gd")
const Walls = preload("res://sim/walls.gd")

const Me = preload("res://tests/prop_playthings.gd")

const DT := 0.05
const EYE := 1.65
## The first Playroom floor of a run.
const DEPTH := 4

static func _ids(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("p%d" % i)
	return out

## The rules of the game's own Playroom, with the floor's own dangers, and the playthings or not.
static func _rules(on: bool, entity := true, depth := DEPTH, more: Array = []) -> HostRules:
	var kinds: Array = Dangers.data_enabled().map(func(k: StringName) -> String: return String(k)) + more
	if on:
		kinds.append("playthings")
	var rules := Cut._rules(kinds, entity, depth)
	rules.quota = true
	rules.playroom_tuned = true
	rules.minder_hunt = true
	rules.party_table = true
	rules.minder_calm = true
	rules.economy_fix = true
	rules.minder_instr = true
	return rules

static func _records(s: Run.RunState, ours := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers != null:
		for r in (s.dangers as DangerFx.DangerFloor).records:
			if (r["kind"] == &"playthings") == ours:
				out.append(r)
	return out

static func _floor_of(seed: String, ids: Array[String], on := true, depth := DEPTH) -> Run.RunState:
	var rules := _rules(on, true, depth)
	return rules.step(rules.prepare(Run.create_run(seed, ids, Places.FULL)), [] as Array[Run.PlayerInput], DT).state

static func _ticks(secs: float) -> int:
	return roundi(secs / DT)

## A crew that stands where it is put and does what it is told.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var ids: Array[String] = []
	## id -> [body, yaw, pitch]
	var at := {}
	var press := {}
	var held := {}
	var hide := {}
	var gait := {}
	var raised := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, crew: int, on := true, tuning := {}, entity := true, depth := DEPTH, more: Array = []) -> void:
		ids = Me._ids(crew)
		rules = Me._rules(on, entity, depth, more)
		s = rules.prepare(Run.create_run(seed, ids, Places.FULL))
		if not tuning.is_empty():
			s = Run.with_tuning(s, tuning)
		for p in s.players:
			at[p.id] = [p.body, 0.0, 0.0]
		tick()

	func tick(n := 1) -> void:
		for _k in n:
			var ins: Array[Run.PlayerInput] = []
			for p in s.players:
				var b: Array = at[p.id]
				var i := Run.PlayerInput.make(p.id, b[0], EYE, b[1], b[2], 90.0, 70.0)
				i.gait = gait.get(p.id, &"creep")
				i.raised = raised.has(p.id)
				i.use = held.has(p.id)
				i.hide_use = hide.has(p.id)
				if press.has(p.id):
					i.inv_op = &"lock"
					i.inv_arg = press[p.id]
				ins.append(i)
			press = {}
			hide = {}
			var r := rules.step(s, ins, DT)
			s = r.state
			events.append_array(r.events)
			for p in s.players:
				if Run._seek_holds(sp(p.id)):
					at[p.id][0] = p.body

	func sp(id: String) -> Seek.SeekPlayer:
		return Seek.player_of(s.seek, id) if s.seek != null else null

	func until(type: String, secs: float) -> bool:
		var from := events.size()
		for _k in Me._ticks(secs):
			tick()
			for e: Dictionary in events.slice(from):
				if e["type"] == type:
					return true
			from = events.size()
		return false

	## Out of the car, onto quiet cells far from the Minder, and the car gone.
	func out_of_car(far := 12.0) -> void:
		until("doorsOpened", 5.0)
		var cells := CR.safe_cells(s.plan, far, s.seed)
		for k in ids.size():
			at[ids[k]][0] = Move.body_at_cell(s.plan, cells[k * 5 % cells.size()])
		until("carLeft", 8.0)

	func rec(sort: int) -> Dictionary:
		for r in Me._records(s):
			if int(r["n"][0]) == sort:
				return r
		return {}

	## `id` before thing `i` of the toy of this sort.
	func to(id: String, sort: int, i: int, out := 0.6) -> void:
		at[id] = Me._before(rec(sort), i, out)

	func tap(id: String, i: int) -> void:
		press[id] = i
		held[id] = true
		tick()
		held.erase(id)
		tick()

	## The wind-up's key kept down for `secs`.
	func wind(id: String, secs: float) -> void:
		press[id] = Toys.KEY
		held[id] = true
		tick(Me._ticks(secs))
		held.erase(id)

	func of(type: String) -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)

	func cues() -> Array:
		return of("dangerCue").map(func(e: Dictionary) -> String: return String(e["cue"]))

	func anger() -> float:
		return s.seek.anger

	func rec_id(id: int) -> Dictionary:
		for r in Me._records(s):
			if int(r["id"]) == id:
				return r
		return {}

	func counting() -> bool:
		return s.seek != null and s.seek.counting

	## One stage of toy `t`, by `id`, without a mistake; the seconds it took. Left where it is when a count begins.
	func do_stage(id: String, t: int) -> float:
		var r := rec_id(t)
		var t0 := s.t
		var had := int(r["n"][1])
		match int(r["n"][0]):
			Toys.WINDUP:
				at[id] = Me._before(r, Toys.KEY)
				press[id] = Toys.KEY
				held[id] = true
				while int(rec_id(t)["n"][1]) == had and s.t - t0 < 60.0 and not counting():
					tick()
				held.erase(id)
				tick()
			Toys.MARBLE:
				var layout := int(r["n"][3])
				for j in 4:
					at[id] = Me._before(r, Toys.PIECE + j)
					while Toys.piece(int(rec_id(t)["n"][2]), j) != Toys.right_way(layout, j) and s.t - t0 < 60.0 and not counting():
						tap(id, Toys.PIECE + j)
				at[id] = Me._before(r, Toys.LEVER)
				tap(id, Toys.LEVER)
				tick(Me._ticks(Toys.run_time(4) + 0.1))
			Toys.CHIMES:
				for b: int in (r["k"]["tunes"][had] as Array).duplicate():
					at[id] = Me._before(r, Toys.BAR + b)
					if counting():
						break
					tap(id, Toys.BAR + b)
		return s.t - t0

## Standing `out` metres off the front of the toy, square before its thing `i`, looking at it.
static func _before(rec: Dictionary, i: int, out := 0.6) -> Array:
	var n := Vector3(sin(float(rec["yaw"])), 0, cos(float(rec["yaw"])))
	var at := Toys.thing_at(rec, i)
	var deep: float = (Toys.SIZE[int(rec["n"][0])] as Vector3).z
	var stand := at + n * (deep - (Toys.THINGS[i] as Vector3).z + out)
	var d := at - Vector3(stand.x, float(rec["y"]) + EYE, stand.z)
	return [Move.Body.make(stand.x, stand.z, int(rec["level"]), float(rec["y"])), float(rec["yaw"]), atan2(d.y, Vector2(d.x, d.z).length())]

# --- 1. off unless asked ------------------------------------------------------------------------------------

func test_where_it_is_on(t: T) -> void:
	t.check(not Dangers.data_enabled().has(&"playthings"), "not in the shipped list")
	t.check(not Dangers.all_kinds().has(&"playthings") and not Dangers.resolve(["all"]).has(&"playthings"), "not in all: it is not a danger")
	t.check(not HostRules.dangers_by_arg().has(&"playthings"), "nor in a room begun without its start argument")
	t.check(HostRules.playthings_alone_by_arg(), "but on for who plays alone")
	t.check(FileAccess.get_file_as_string("res://net/host_rules.gd").contains("if test_on.has(\"playthings\") or _arg_on(\"playthings\"):"), "playthings=1 asks for it")
	HostRules.test_on = ["playthings"]
	t.check(HostRules.dangers_by_arg().has(&"playthings"), "and with it a room has it")
	HostRules.test_on = []
	t.check(FileAccess.get_file_as_string("res://server/run-on-host.sh").contains(" playthings=1 "), "as the home server does")
	for depth: int in [1, 3, 4]:
		var s := _floor_of("pz5-place", _ids(1), true, depth)
		t.eq(_records(s).size(), 3 if s.plan.place == &"playroom" else 0, "floor %d (%s): the Playroom only" % [depth, s.plan.place])

func test_the_floor_and_its_dangers_are_what_they_were(t: T) -> void:
	var with_dangers := 0
	for i in (4 if t.quick else 12):
		var seed := "pz5-same-%d" % i
		var off := _floor_of(seed, _ids(2), false)
		var on := _floor_of(seed, _ids(2))
		t.eq(Floor.hash_plan(on.plan), Floor.hash_plan(off.plan), "%s: the plan" % seed)
		t.eq(var_to_str(_records(on, false)), var_to_str(_records(off, false)), "%s: the dangers, id for id" % seed)
		with_dangers += 1 if not _records(off, false).is_empty() else 0
		var a := JSON.stringify(Protocol.enc_dangers(Dangers.block(off)))
		t.check(not a.contains("playthings"), "%s: none of it is sent with it off" % seed)
		t.check(JSON.stringify(Protocol.enc_dangers(Dangers.block(on))) != a, "%s: (on, it is on the wire)" % seed)
		(on.dangers as DangerFx.DangerFloor).records = _records(on, false)
		(on.dangers as DangerFx.DangerFloor).solids = (off.dangers as DangerFx.DangerFloor).solids
		t.eq(JSON.stringify(Protocol.enc_dangers(Dangers.block(on))), a, "%s: and without its records the rest is byte for byte what it was" % seed)
	t.check(with_dangers > 0, "floors with dangers on them were compared (%d)" % with_dangers)
	t.check(not Run.playthings(_floor_of("pz5-same-0", _ids(2), false)), "a run without them has the old hiding pay and the old chests")

# --- 2. where ---------------------------------------------------------------------------------------------

func test_where_they_stand(t: T) -> void:
	# 200 were walked when it was built, none short; 100 keep the file under ten minutes.
	var seeds := 40 if t.quick else 100
	var short: Array = []
	var sorts := {}
	var walked := 0
	for i in seeds:
		var crew: int = [1, 2, 3, 4, 5, 8][i % 6]
		var seed := "pz5-where-%d" % i
		var s := _floor_of(seed, _ids(crew))
		var plan := s.plan
		var recs := _records(s)
		var want: Array = {1: [3, 2], 2: [4, 3], 3: [5, 4], 4: [5, 4], 5: [7, 5], 8: [7, 5]}[crew]
		if recs.size() != int(want[0]):
			short.append(seed)
		var lay := Playroom.layout_of(plan)
		var hides := Playroom.hides(plan, plan.seed)
		var fronts := {}
		for h in hides:
			fronts[Floor.pos_index(plan, Move.cell_of(plan, Seek.hide_front_body(plan, h)))] = true
		var zones := {}
		var have := {}
		var bad: Array = []
		for r in recs:
			var box := Toys.box_of(r)
			var level := int(r["level"])
			have[int(r["n"][0])] = true
			sorts[int(r["n"][0])] = int(sorts.get(int(r["n"][0]), 0)) + 1
			t.eq(int(r["k"]["need"]), int(want[1]), "%s: how many of them fill the floor" % seed)
			var middle := box.get_center()
			var home := Floor.Pos.make(level, int(middle.x / 2.0), int(middle.y / 2.0))
			var room := Floor.room_id_at(plan, level, home.x, home.y)
			if room < 0 or String(plan.rooms[room].kind) in ["lobby", "party", "ballpit"]:
				bad.append("in no room for it")
			else:
				if zones.has(lay.room_zone[room]):
					bad.append("two in a zone")
				zones[lay.room_zone[room]] = true
			for d in plan.doors:
				for c: Vector2i in [Vector2i(d.ax, d.ay), Vector2i(d.bx, d.by)]:
					if d.level == level and Rect2(Vector2(c) * 2.0, Vector2.ONE * 2.0).intersects(box):
						bad.append("at a door")
			for k in Playroom.squeakers(plan, plan.seed):
				if k == Floor.pos_index(plan, home):
					bad.append("on a squeaker")
			for h in hides:
				for b: Move.Body in [Seek.hide_inside_body(plan, h), Seek.hide_front_body(plan, h)]:
					if b.level == level and box.grow(0.6).has_point(Vector2(b.x, b.z)):
						bad.append("at a hide")
			for o in _records(s, false):
				if int(o["level"]) == level and Vector2(float(o["x"]), float(o["z"])).distance_to(middle) < 4.0:
					bad.append("by a waking toy")
			# On foot to the nearest hide, in metres.
			var dist := Floor.distances_from(plan, home)
			var near := 1 << 20
			for f: int in fronts:
				if dist[f] >= 0:
					near = mini(near, dist[f])
			if near * 2 < 3 or near * 2 > 14:
				bad.append("the nearest hide %d m off" % (near * 2))
			if not Move.clear_at(plan, Run.solids_in(s), level, Toys.before(r).x, Toys.before(r).z, 0.3):
				bad.append("nobody can stand before it")
			for thing in Toys.open_things(r):
				var b: Move.Body = _before(r, thing, 0.45)[0]
				if not Move.clear_at(plan, Run.solids_in(s), level, b.x, b.z, 0.3):
					bad.append("no room to work thing %d" % thing)
			if i % 8 == 0:
				walked += 1
				if not _walk_to(s, Move.cell_of(plan, Toys.before(r))):
					bad.append("not reached on foot")
		t.check(have.size() == 3, "%s: one of each sort" % seed)
		t.check(bad.is_empty(), "%s: %s" % [seed, str(bad)])
	t.check(short.is_empty(), "every floor has its number (short: %s)" % str(short))
	t.check(walked > 0, "(%d were walked to from the lift)" % walked)
	t.note("%d seeds, %s of the three sorts, short: %d" % [seeds, str(sorts), short.size()])

static func _walk_to(s: Run.RunState, cell: Floor.Pos) -> bool:
	var b := Move.body_at_cell(s.plan, s.plan.landing)
	var walk := Follow.PathWalk.make(Floor.find_path(s.plan, s.plan.landing, cell), 1)
	for _k in 3000:
		b = Follow.step_path_walk(s.plan, walk, b, 0.15, 0.3, Run.solids_in(s))
		if Move.cell_of(s.plan, b).equals(cell):
			return true
	return false

## The walk the Minder does, to the middle of each toy's cell and to the open floor before it: it gets there, and is never
## in the toy.
func test_the_minder_walks_round_them(t: T) -> void:
	var trips := 0
	var past := 0
	for i in (6 if t.quick else 24):
		var s := _floor_of("pz5-round-%d" % i, _ids(4))
		var round := DangerFx.own_solids(s.dangers, 2.0)
		t.check(round != null and round.count() == _records(s).size(), "all of them are in its way")
		for r in _records(s):
			var mid := Toys.box_of(r).get_center()
			var front := mid + Vector2(sin(float(r["yaw"])), cos(float(r["yaw"]))) * ((Toys.SIZE[int(r["n"][0])] as Vector3).z * 0.5 - 0.1)
			var home := Move.cell_of(s.plan, Move.Body.make(mid.x, mid.y, int(r["level"]), 0.0))
			var trips_: Array = [[s.seek.minder.body, Move.body_at_cell(s.plan, home)], [s.seek.minder.body, Toys.before(r)],
				# And to a point just inside its front: it stops before it.
				[s.seek.minder.body, Move.Body.make(front.x, front.y, int(r["level"]), float(r["y"]))]]
			# And past it, along the wall, through the cell it stands in.
			var along := Vector2i(roundi(absf(cos(float(r["yaw"])))), roundi(absf(sin(float(r["yaw"])))))
			var a := Floor.Pos.make(home.level, home.x - along.x, home.y - along.y)
			var b := Floor.Pos.make(home.level, home.x + along.x, home.y + along.y)
			if Floor.can_step_xy(s.plan, home.level, a.x, a.y, home.level, home.x, home.y) and Floor.can_step_xy(s.plan, home.level, home.x, home.y, home.level, b.x, b.y):
				trips_.append([Move.body_at_cell(s.plan, a), Move.body_at_cell(s.plan, b)])
				past += 1
			for trip: Array in trips_:
				var m: Seek.MinderState = s.seek.minder.copy()
				m.body = trip[0]
				m.path = [] as Array[Floor.Pos]
				Seek._goal_body(s.plan, m, &"spot", 0, trip[1])
				Seek._round = round
				var got := 0
				var within := 0
				for _k in 2400:
					m.replan_in -= DT
					got = Seek._walk(s.plan, m, Seek.SEARCH_SPEED, DT, false)
					if m.body.level == int(r["level"]) and Toys.box_of(r).grow(0.2).has_point(Vector2(m.body.x, m.body.z)):
						within += 1
					if got != 0:
						break
				Seek._round = null
				trips += 1
				t.eq([got, within], [1, 0], "%s: it gets where it goes by toy %d and not into it" % [s.seed, int(r["id"])])
	t.check(past > 0, "(%d walks went past one)" % past)
	t.note("%d walks" % trips)

# --- 3. the three sorts -------------------------------------------------------------------------------------------

func test_the_track_is_never_solved_and_always_can_be(t: T) -> void:
	for layout in 16:
		var ways := 0
		for code in 256:
			ways += 1 if Toys.reaches(layout, code) == 4 else 0
		t.eq(ways, 1, "layout %d: one way of the pieces, and only one, lets the ball through" % layout)
	for i in (4 if t.quick else 20):
		for r in _records(_floor_of("pz5-track-%d" % i, _ids(8))):
			var own: Dictionary = r["k"]
			if int(r["n"][0]) == Toys.MARBLE:
				for st in 3:
					for j in 4:
						t.check(Toys.piece(int(own["starts"][st]), j) != Toys.right_way(int(own["layouts"][st]), j), "every piece of a new stage stands wrong")
				t.check(own["layouts"][0] != own["layouts"][1] and own["layouts"][1] != own["layouts"][2], "and each stage is another")
			elif int(r["n"][0]) == Toys.CHIMES:
				t.eq((own["tunes"] as Array).map(func(a: Array) -> int: return a.size()), [3, 4, 5], "three tunes, longer each time")

func test_the_wind_up(t: T) -> void:
	var rig := Rig.new("pz5-7", 2, true, {}, false)
	rig.to("p0", Toys.WINDUP, Toys.KEY)
	rig.wind("p0", Toys.STAGE * 0.5)
	rig.tick(6)
	t.eq([int(rig.rec(0)["n"][1]), int(rig.rec(0)["n"][3])], [0, 0], "half a stage, and let go")
	var at := int(rig.rec(0)["n"][2])
	t.check(at >= 45 and at <= 56, "half wound (%d in 100)" % at)
	rig.tick(_ticks(5.0))
	t.eq(int(rig.rec(0)["n"][2]), at, "it stays wound")
	rig.to("p1", Toys.WINDUP, Toys.KEY)
	rig.wind("p1", Toys.STAGE * 0.5 + 0.4)
	rig.tick()
	t.eq(int(rig.rec(0)["n"][1]), 1, "someone else goes on with it, and the stage is done")
	# Two hands wind no faster than one; whoever walks off with F down is off the key.
	var two := Rig.new("pz5-7", 2, true, {}, false)
	for id: String in ["p0", "p1"]:
		two.to(id, Toys.WINDUP, Toys.KEY)
		two.press[id] = Toys.KEY
		two.held[id] = true
	two.tick(_ticks(Toys.STAGE * 0.5))
	t.check(absi(int(two.rec(0)["n"][2]) - 50) <= 3, "two hands: as one (%d)" % int(two.rec(0)["n"][2]))
	for id: String in ["p0", "p1"]:
		two.at[id][0] = Move.body_at_cell(two.s.plan, two.s.plan.landing)
	two.tick(8)
	var left := int(two.rec(0)["n"][2])
	two.tick(20)
	t.eq([int(two.rec(0)["n"][2]), int(two.rec(0)["n"][3])], [left, 0], "walked away from, it stops")
	for _k in 2:
		rig.do_stage("p0", int(rig.rec(0)["id"]))
	t.eq([String(rig.rec(0)["state"]), int(rig.rec(0)["n"][1]), Toys.open_things(rig.rec(0)).size()], ["done", 3, 0], "three stages, and it is done for good")

func test_the_marble_run(t: T) -> void:
	var rig := Rig.new("pz5-7", 2, true, {}, false)
	var r := rig.rec(Toys.MARBLE).duplicate(true)
	var was := int(r["n"][2])
	rig.to("p0", Toys.MARBLE, Toys.PIECE)
	rig.tap("p0", Toys.PIECE)
	t.eq(int(rig.rec(1)["n"][2]) & 3, ((was & 3) + 1) % 4, "a press turns a piece a quarter")
	t.check(rig.of("dangerNoise").is_empty(), "and nobody hears it")
	for j in 4:
		for _n in 4:
			if Toys.piece(int(rig.rec(1)["n"][2]), j) != Toys.right_way(int(r["n"][3]), j):
				rig.to("p0", Toys.MARBLE, Toys.PIECE + j)
				rig.tap("p0", Toys.PIECE + j)
		rig.to("p1", Toys.MARBLE, Toys.LEVER)
		rig.tap("p1", Toys.LEVER)
		t.eq([String(rig.rec(1)["state"]), int(rig.rec(1)["n"][4])], ["run", j + 1], "%d pieces right: the ball gets as far" % (j + 1))
		rig.to("p0", Toys.MARBLE, Toys.PIECE + j)
		var held_ := int(rig.rec(1)["n"][2])
		rig.tap("p0", Toys.PIECE + j)
		t.eq(int(rig.rec(1)["n"][2]), held_, "and the pieces hold while it runs")
		rig.tick(_ticks(Toys.run_time(j + 1)))
		t.eq([String(rig.rec(1)["state"]), rig.cues()[-1] if j < 3 else rig.cues()[-2]], ["idle", "clatter" if j < 3 else "bell"], "it lands")
		t.eq(int(rig.rec(1)["n"][1]), 0 if j < 3 else 1, "the bell alone ends a stage")
	t.check(int(rig.rec(1)["n"][2]) == int(r["k"]["starts"][1]) and int(rig.rec(1)["n"][3]) == int(r["k"]["layouts"][1]), "and the next one is set")

func test_the_chimes(t: T) -> void:
	var rig := Rig.new("pz5-7", 2, true, {}, false)
	var tune: Array = rig.rec(2)["k"]["tunes"][0]
	rig.to("p0", Toys.CHIMES, Toys.LISTEN)
	rig.tap("p0", Toys.LISTEN)
	rig.tick(_ticks(3.0))
	t.eq(rig.cues(), tune.map(func(b: int) -> String: return "note%d" % b), "the key plays the tune, a cue a note")
	t.eq(String(rig.rec(2)["state"]), "idle", "and stops")
	rig.events = []
	rig.to("p0", Toys.CHIMES, Toys.BAR + int(tune[0]))
	rig.tap("p0", Toys.BAR + int(tune[0]))
	t.eq(int(rig.rec(2)["n"][2]), 1, "the first note is right")
	var other := (int(tune[1]) + 1) % 4
	rig.to("p1", Toys.CHIMES, Toys.BAR + other)
	rig.tap("p1", Toys.BAR + other)
	t.check(int(rig.rec(2)["n"][2]) == 0 and rig.cues().has("wrong"), "a wrong one, and it begins again")
	t.eq(rig.rec(2)["k"]["tunes"][0], tune, "the same tune")
	rig.events = []
	rig.tick(_ticks(Toys.AGAIN_IN + Toys.NOTE_GAP * 3.0 + 0.1))
	t.eq([rig.cues(), String(rig.rec(2)["state"])], [tune.map(func(b: int) -> String: return "note%d" % b), "idle"], "which it plays once more by itself")
	for b: int in tune:
		rig.to("p1", Toys.CHIMES, Toys.BAR + b)
		rig.tap("p1", Toys.BAR + b)
	t.eq([int(rig.rec(2)["n"][1]), int(rig.rec(2)["n"][2]), int(rig.rec(2)["n"][3])], [1, 0, 4], "played back it is done, and the next has four")

func test_hands_off_what_is_out_of_reach(t: T) -> void:
	var rig := Rig.new("pz5-7", 1, true, {}, false)
	var was := int(rig.rec(1)["n"][2])
	for how: Array in [["too far", 3.0, 0.0], ["with their back to it", 0.6, PI]]:
		rig.to("p0", Toys.MARBLE, Toys.PIECE, how[1])
		rig.at["p0"][1] += float(how[2])
		rig.tap("p0", Toys.PIECE)
		t.eq(int(rig.rec(1)["n"][2]), was, "%s: nothing turns" % how[0])
	rig.to("p0", Toys.MARBLE, Toys.PIECE)
	rig.tap("p0", Toys.BAR)
	t.eq(int(rig.rec(1)["n"][2]), was, "nor by another toy's number")

## Everywhere a body can stand within three metres of a toy, on its own storey and on the other, and with a wall between, told
## from the walls a body walks into (tests/prop_reach.gd between). [body, yaw, pitch, thing] of each.
static func behind_walls(plan: Floor.FloorPlan, r: Dictionary, solids: Move.Solids) -> Array:
	var out: Array = []
	var cs := float(plan.cell_size)
	for level in 2:
		for gx in range(-12, 13):
			for gz in range(-12, 13):
				var x := float(r["x"]) + gx * 0.25
				var z := float(r["z"]) + gz * 0.25
				if not Move.clear_at(plan, solids, level, x, z, 0.3):
					continue
				var y := float(r["y"]) + (level - int(r["level"])) * Move.LEVEL_HEIGHT
				var segs := Walls.segments_near(plan, level, int(floor(x / cs)), int(floor(z / cs)))
				for i in Toys.open_things(r):
					var at := Toys.thing_at(r, i)
					if level == int(r["level"]) and Reach.between(segs, Vector2(x, z), Vector2(at.x, at.z)) != Reach.WALL:
						continue
					var d := at - Vector3(x, y + EYE, z)
					out.append([Move.Body.make(x, z, level, y), atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()), i])
	return out

func test_nobody_works_one_through_a_wall(t: T) -> void:
	var w := Api.Who.new()
	w.up = true
	var tried := 0
	var would := 0
	var through := 0
	for k in (10 if t.quick else 40):
		var s := _floor_of("pz5-wall-%d" % k, _ids(8))
		var solids := Run.solids_in(s)
		var here := Reach._tick_of(s)
		for r in _records(s):
			for b: Array in behind_walls(s.plan, r, solids):
				tried += 1
				w.body = b[0]
				w.yaw = b[1]
				# How often it would be so with no look at the walls.
				would += 1 if Toys.may_work(r, b[3], w, Api.Tick.new()) else 0
				if Toys.may_work(r, b[3], w, here):
					through += 1
			# And from where one stands to work it nothing is refused.
			for i in Toys.open_things(r):
				var from := _before(r, i, 0.45)
				w.body = from[0]
				w.yaw = from[1]
				t.check(Toys.may_work(r, i, w, here) and Toys.aimed(r, Vector3(w.body.x, w.body.y + EYE, w.body.z), from[1], from[2], s.plan) == i, "%s: thing %d worked from before it" % [s.seed, i])
	t.eq(through, 0, "nothing is worked from behind a wall or from the other storey")
	t.check(would > 0, "(and it would be, but for the walls: %d of %d)" % [would, tried])
	t.note("%d places behind a wall or on the other storey, %d of them near enough" % [tried, would])
	# As the game steps it: a press and a held F from there.
	for k in 40:
		var rig := Rig.new("pz5-wall-%d" % k, 8, true, {}, false)
		for r in _records(rig.s):
			for b: Array in behind_walls(rig.s.plan, r, Run.solids_in(rig.s)):
				w.body = b[0]
				w.yaw = b[1]
				if int(b[3]) in [Toys.BAR, Toys.LISTEN, Toys.LEVER] or not Toys.may_work(r, b[3], w, Api.Tick.new()):
					continue
				rig.at["p0"] = [b[0], b[1], b[2]]
				rig.held["p0"] = true
				rig.press["p0"] = int(b[3])
				rig.tick(4)
				for o in _records(rig.s):
					if o["id"] == r["id"]:
						t.eq(o["n"], r["n"], "%s: F through a wall leaves toy %d as it was" % [rig.s.seed, int(r["id"])])
				return
	t.check(false, "(nowhere to try it)")

## Where a wall's or a doorway's edge begins to hide a toy's thing from an eye a metre and a half away: [thing, the last place
## it is offered from, a place a hair further on where it is not] of each.
static func edges_of(plan: Floor.FloorPlan, r: Dictionary) -> Array:
	var out: Array = []
	for i in Toys.open_things(r):
		var at := Toys.thing_at(r, i)
		var offered := func(eye: Vector3) -> bool:
			var look := Reach.looking(eye, at)
			return Toys.aimed(r, eye, look["yaw"], look["pitch"], plan) == i
		for n in 32:
			var by := Vector2.from_angle(TAU * n / 32) * 1.5
			# From the open into the wall's shade, sideways.
			var seen := Vector3(at.x + by.x, float(r["y"]) + EYE, at.z + by.y)
			var shade := seen + Vector3(-by.y, 0, by.x).normalized() * 0.5
			if not offered.call(seen) or offered.call(shade) or not Toys._before(r, at, shade) or shade.distance_to(at) > Toys.REACH:
				continue
			for _n in 8:
				var mid := (seen + shade) * 0.5
				if offered.call(mid):
					seen = mid
				else:
					shade = mid
			out.append([i, seen, shade])
	return out

## Who has a hand on it keeps it: just past the last place it is offered from, the rules go on offering it to them and to
## nobody else, and the host takes it.
func test_a_hand_on_it_is_not_lost_at_an_edge(t: T) -> void:
	var edges := 0
	var w := Api.Who.new()
	w.up = true
	for k in (10 if t.quick else 40):
		var s := _floor_of("pz5-wall-%d" % k, _ids(8))
		var here := Reach._tick_of(s)
		for r in _records(s):
			for e: Array in edges_of(s.plan, r):
				var i: int = e[0]
				var shade: Vector3 = e[2]
				var look := Reach.looking(shade, Toys.thing_at(r, i))
				edges += 1
				w.body = Move.Body.make(shade.x, shade.z, int(r["level"]), float(r["y"]))
				w.yaw = look["yaw"]
				if Toys.aimed(r, shade, look["yaw"], look["pitch"], s.plan, i) != i or not Toys.may_work(r, i, w, here):
					t.check(false, "%s: thing %d of toy %d is lost at (%.2f, %.2f)" % [s.seed, i, int(r["id"]), shade.x, shade.z])
					return
	t.check(edges > 0, "(%d edges)" % edges)
	t.note("%d edges" % edges)

# --- 4. the Minder -------------------------------------------------------------------------------------------------

## The calm after a count, begun now.
static func _into_calm(rig: Rig) -> void:
	var s := rig.s.copy()
	var sk: Seek.SeekState = (s.seek as Seek.SeekState).copy()
	sk.counting = false
	sk.ended = 1
	sk.anger = 0.0
	sk.calm_until = s.t + Seek.CALM_TIME
	s.seek = sk
	rig.s = s

func test_the_noise_fills_its_bar(t: T) -> void:
	var rig := Rig.new("pz5-7", 2)
	rig.until("doorsOpened", 5.0)
	rig.to("p0", Toys.WINDUP, Toys.KEY)
	rig.at["p1"][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	rig.until("carLeft", 8.0)
	var a0 := rig.anger()
	rig.wind("p0", 3.0)
	t.check(absf(rig.anger() - a0 - 3.0 / Toys.WIND) < 0.01, "3 s of winding: their part of the bar (%.3f)" % (rig.anger() - a0))
	rig.tick(6)
	a0 = rig.anger()
	rig.to("p0", Toys.MARBLE, Toys.LEVER)
	rig.tap("p0", Toys.LEVER)
	t.check(absf(rig.anger() - a0) < 0.001, "the lever is quiet")
	rig.tick(_ticks(Toys.run_time(4)))
	t.check(absf(rig.anger() - a0 - Toys.DROP / 100.0) < 0.001, "the ball landing is heard (%.3f)" % (rig.anger() - a0))
	a0 = rig.anger()
	var tune: Array = rig.rec(2)["k"]["tunes"][0]
	rig.to("p0", Toys.CHIMES, Toys.BAR + int(tune[0]))
	rig.tap("p0", Toys.BAR + int(tune[0]))
	t.check(absf(rig.anger() - a0 - Toys.NOTE / 100.0) < 0.001, "a right note a little (%.3f)" % (rig.anger() - a0))
	a0 = rig.anger()
	rig.to("p0", Toys.CHIMES, Toys.BAR + (int(tune[1]) + 1) % 4)
	rig.tap("p0", Toys.BAR + (int(tune[1]) + 1) % 4)
	t.check(absf(rig.anger() - a0 - Toys.WRONG / 100.0) < 0.001, "a wrong one more (%.3f)" % (rig.anger() - a0))
	t.check(Toys.WRONG >= 2.0 * Toys.NOTE and Toys.DROP > Toys.WRONG, "(in that order)")
	# It starts the count, and is who it was by; in the calm after one nothing adds.
	rig.events = []
	rig.to("p0", Toys.WINDUP, Toys.KEY)
	for _k in 6:
		if rig.of("count").is_empty():
			rig.wind("p0", 5.0)
	var count := rig.of("count")
	t.check(count.size() == 1 and count[0]["by"] == "p0", "full, the count begins, by who made the noise (%s)" % str(count))
	_into_calm(rig)
	rig.rec(0)["n"] = [Toys.WINDUP, 0, 0, 0]
	rig.rec(0)["k"]["wound"] = 0.0
	var was := int(rig.rec(0)["n"][1]) * 100 + int(rig.rec(0)["n"][2])
	rig.wind("p0", 6.0)
	t.eq(rig.anger(), 0.0, "in the calm after a count it takes none of it")
	t.check(int(rig.rec(0)["n"][1]) * 100 + int(rig.rec(0)["n"][2]) > was + 50, "(while the toy winds on)")

## Several at work fill it as the loudest of them, not all together; other noises add as they always did.
func test_many_hands_are_no_louder_than_the_loudest(t: T) -> void:
	var rates := {}
	for many: int in [0, 1, 3]:
		for sprint: bool in [false, true]:
			var rig := Rig.new("pz5-loud", 8)
			rig.until("doorsOpened", 5.0)
			for id in rig.ids:
				rig.at[id][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
			rig.until("carLeft", 8.0)
			# As many wind-ups as there are winders, whatever the seed laid out.
			var recs := _records(rig.s)
			for k in many:
				recs[k]["n"] = [Toys.WINDUP, 0, 0, 0]
				recs[k]["k"].merge({"wound": 0.0, "hands": {}, "shown": -1.0}, true)
				rig.at["p%d" % k] = _before(recs[k], Toys.KEY)
				rig.press["p%d" % k] = Toys.KEY
				rig.held["p%d" % k] = true
			if sprint:
				rig.gait["p7"] = &"sprint"
			var a0 := rig.anger()
			var secs := 0.5 if sprint else 3.0
			for _k in _ticks(secs):
				if sprint:
					rig.at["p7"][0] = CR.nudge(rig.s.plan, rig.at["p7"][0], 0.2)
				rig.tick()
			rates[[many, sprint]] = (rig.anger() - a0) / secs
	t.check(absf(rates[[1, false]] - 1.0 / Toys.WIND) < 0.004 and absf(rates[[3, false]] - rates[[1, false]]) < 0.005, "three winding fill it as one does (%.3f and %.3f a second)" % [rates[[3, false]], rates[[1, false]]])
	for many: int in [1, 3]:
		t.check(absf(rates[[many, true]] - rates[[0, true]] - rates[[1, false]]) < 0.03 and rates[[0, true]] > 0.3, "and somebody sprinting adds what sprinting always added (%.3f alone, %.3f beside %d)" % [rates[[0, true]], rates[[many, true]], many])

## While a count runs, the counting aloud and the search, no toy can be worked: a crew that sets counts off on purpose and
## stays at the toys gets nothing out of it. What was under way waits, but for a ball already rolling.
func test_a_count_stops_the_toys(t: T) -> void:
	for sort: int in 3:
		var rig := Rig.new("pz5-7", 2)
		_to_play(rig)
		var rec := rig.rec(sort)
		var id := int(rec["id"])
		# Each half way: wound a while, a piece turned, a note played and the tune begun again.
		match sort:
			Toys.WINDUP:
				rig.to("p0", sort, Toys.KEY)
				rig.press["p0"] = Toys.KEY
				rig.held["p0"] = true
				rig.tick(_ticks(3.0))
			Toys.MARBLE:
				rig.to("p0", sort, Toys.PIECE)
				rig.tap("p0", Toys.PIECE)
			Toys.CHIMES:
				rig.to("p0", sort, Toys.LISTEN)
				rig.tap("p0", Toys.LISTEN)
				rig.tick(_ticks(1.0))
				t.eq(String(rig.rec_id(id)["state"]), "tune", "(the tune plays)")
		_count_now(rig)
		var paid: float = rig.s.floor_earned
		var was := JSON.stringify([rig.rec_id(id)["n"].slice(0, 3), rig.rec_id(id)["k"].get("wound", 0)])
		rig.events = []
		var ticks := 0
		var phases := {}
		while rig.s.seek.counting and ticks < _ticks(120.0):
			phases[Seek.phase_of(rig.s.seek)] = true
			for p: Seek.SeekPlayer in rig.s.seek.players:
				p.status = &"ok"
			for p in rig.s.players:
				p.status = &"ok"
			var things := Toys.open_things(rig.rec_id(id))
			if things.is_empty():
				t.check(false, "sort %d: it was worked to its end in a count" % sort)
				break
			var thing: int = things[(ticks / 4) % things.size()]
			rig.at["p0"] = _before(rec, thing)
			if sort != Toys.WINDUP and ticks % 4 == 0:
				rig.press["p0"] = thing
			rig.tick()
			ticks += 1
		t.check(phases.has(&"hide") and phases.has(&"seek") and ticks > _ticks(10.0), "sort %d: a whole count (%s, %d ticks)" % [sort, str(phases.keys()), ticks])
		t.eq(JSON.stringify([rig.rec_id(id)["n"].slice(0, 3), rig.rec_id(id)["k"].get("wound", 0)]), was, "sort %d: as it was left, however it is worked" % sort)
		t.check(rig.cues().is_empty() and rig.of("dangerNoise").is_empty(), "sort %d: and still (%s)" % [sort, str(rig.cues())])
		t.eq(rig.s.floor_earned, paid, "sort %d: nothing earned" % sort)
		if sort == Toys.WINDUP:
			t.eq(int(rig.rec_id(id)["n"][3]), 0, "nobody winds it")
	# A hand that never left the key goes on when it is over.
	var on := Rig.new("pz5-7", 2)
	_to_play(on)
	on.press["p0"] = Toys.KEY
	on.held["p0"] = true
	on.tick(_ticks(2.0))
	_count_now(on)
	on.tick(_ticks(2.0))
	var at := float(on.rec(0)["k"]["wound"])
	t.check(on.s.seek.counting and at < 2.8, "(a count, and it waits at %.2f)" % at)
	_into_calm(on)
	on.tick(_ticks(1.0))
	t.check(absf(float(on.rec(0)["k"]["wound"]) - at - 1.0) < 0.1, "and with F still down it winds on after (%.2f)" % float(on.rec(0)["k"]["wound"]))
	# A ball let go before the voice begins still lands, and pays.
	var rig := Rig.new("pz5-7", 2)
	_to_play(rig)
	var r := rig.rec(Toys.MARBLE)
	r["n"][2] = 0
	for j in 4:
		r["n"][2] = int(r["n"][2]) | (Toys.right_way(int(r["n"][3]), j) << (2 * j))
	rig.to("p0", Toys.MARBLE, Toys.LEVER)
	rig.tap("p0", Toys.LEVER)
	_count_now(rig)
	var had: float = rig.s.floor_earned
	rig.tick(_ticks(Toys.run_time(4)))
	t.check(rig.s.seek.counting and rig.cues().has("bell"), "a ball already on its way rings the bell in the count")
	t.check(int(rig.rec(Toys.MARBLE)["n"][1]) == 1 and rig.s.floor_earned > had, "and pays")

## The car gone, everybody but p0 on the landing, and the Minder far.
static func _to_play(rig: Rig) -> void:
	rig.until("doorsOpened", 5.0)
	rig.to("p0", Toys.WINDUP, Toys.KEY)
	for id: String in rig.ids.slice(1):
		rig.at[id][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	rig.until("carLeft", 8.0)

## The bar full, and p1 sprints: the count begins.
static func _count_now(rig: Rig) -> void:
	rig.gait["p1"] = &"sprint"
	for k in 40:
		if rig.s.seek.counting:
			break
		rig.s.seek.anger = 1.0
		rig.at["p1"][0] = CR.nudge(rig.s.plan, rig.at["p1"][0], 0.2)
		rig.tick()
	rig.gait.erase("p1")

## Looking behind oneself, or a moment of lost packets, only stops the winding: it goes on by itself while F is down.
func test_the_winding_waits_for_who_looks_round(t: T) -> void:
	var rig := Rig.new("pz5-7", 1, true, {}, false)
	rig.to("p0", Toys.WINDUP, Toys.KEY)
	rig.press["p0"] = Toys.KEY
	rig.held["p0"] = true
	rig.tick(_ticks(2.0))
	var wound := func() -> float: return float(rig.rec(0)["k"]["wound"])
	var a: float = wound.call()
	rig.at["p0"][1] += PI
	rig.tick(_ticks(2.5))
	t.check(wound.call() - a <= DT + 1e-6 and int(rig.rec(0)["n"][3]) == 0, "looking behind them it stops (%.2f after %.2f)" % [wound.call(), a])
	rig.at["p0"][1] -= PI
	rig.tick(_ticks(2.0))
	t.check(absf(wound.call() - a - 2.0) < 0.1, "and goes on when they look back, with no new press (%.2f)" % wound.call())
	a = wound.call()
	rig.held = {}
	rig.tick(_ticks(0.6))
	var gap: float = wound.call()
	rig.held["p0"] = true
	rig.tick(_ticks(1.0))
	t.check(gap - a < 0.3 and absf(wound.call() - gap - 1.0) < 0.1, "0.6 s not heard of: it waits, and goes on (%.2f, %.2f, %.2f)" % [a, gap, wound.call()])
	rig.held = {}
	rig.tick(_ticks(1.4))
	a = wound.call()
	rig.held["p0"] = true
	rig.tick(_ticks(1.0))
	t.eq(wound.call(), a, "let go for 1.4 s, F must be pressed again")
	rig.press["p0"] = Toys.KEY
	rig.tick(_ticks(0.5))
	rig.at["p0"][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	rig.tick(4)
	a = wound.call()
	rig.to("p0", Toys.WINDUP, Toys.KEY)
	rig.tick(_ticks(1.0))
	t.eq(wound.call(), a, "and so it must after walking off")

## One player at one toy, from an empty bar to its end: how much of the bar it takes, and where in it the count begins.
func test_how_loud_a_whole_toy_is(t: T) -> void:
	# [sort, mistakes, whether the count comes before the third stage is done]
	for row: Array in [[Toys.WINDUP, 0, true], [Toys.MARBLE, 0, false], [Toys.MARBLE, 2, true], [Toys.CHIMES, 0, false], [Toys.CHIMES, 2, true]]:
		var rig := Rig.new("pz5-7", 1)
		_to_play(rig)
		var id := int(rig.rec(row[0])["id"])
		rig.s.seek.anger = 0.0
		var noise := 0.0
		for stage in 3:
			if rig.s.seek.counting:
				break
			var r := rig.rec_id(id)
			if row[0] == Toys.CHIMES:
				rig.at["p0"] = _before(r, Toys.LISTEN)
				rig.tap("p0", Toys.LISTEN)
				rig.tick(_ticks(Toys.TUNE_IN + Toys.NOTE_GAP * 6.0))
			if stage < int(row[1]):
				_mistake(rig, id)
			rig.do_stage("p0", id)
			noise = maxf(noise, rig.anger())
		var done := int(rig.rec_id(id)["n"][1])
		t.note("sort %d with %d mistakes: %s, %d stages done, the bar at %.2f" % [row[0], row[1], "a count" if rig.s.seek.counting else "no count", done, noise])
		t.eq(rig.s.seek.counting and done < 3, row[2], "sort %d, %d mistakes: %s" % [row[0], row[1], "it brings a count before its end" if row[2] else "it can be done in one go"])

## A ball dropped with the last piece wrong, or the tune played wrong at its second note.
static func _mistake(rig: Rig, id: int) -> void:
	var r := rig.rec_id(id)
	if int(r["n"][0]) == Toys.MARBLE:
		rig.at["p0"] = _before(r, Toys.LEVER)
		rig.tap("p0", Toys.LEVER)
		rig.tick(_ticks(Toys.run_time(4) + 0.1))
		return
	var tune: Array = r["k"]["tunes"][int(r["n"][1])]
	for b: int in [int(tune[0]), (int(tune[1]) + 1) % 4]:
		rig.at["p0"] = _before(r, Toys.BAR + b)
		rig.tap("p0", Toys.BAR + b)
	rig.tick(_ticks(Toys.AGAIN_IN + Toys.NOTE_GAP * 6.0))

static func _ctx(s: Run.RunState, kind: StringName) -> Dangers.Ctx:
	var c := Dangers.Ctx.new()
	c.s = s
	c.players = s.players
	c.d = s.dangers
	c.kind = kind
	c.events = [] as Array[Dictionary]
	c.t = s.t
	return c

# --- 5. the pay ----------------------------------------------------------------------------------------------------------

func test_the_toys_fill_the_floor(t: T) -> void:
	for crew: int in [1, 2, 4, 8]:
		# Nobody to interrupt, and the floor asking all the same (with the resident off the rooms' rules ask nothing).
		var rig := Rig.new("pz5-pay-%d" % crew, crew, true, {}, false)
		rig.s = Run.with_quota(rig.s)
		var recs := _records(rig.s)
		var need := int(recs[0]["k"]["need"])
		var stage := ceili(float(rig.s.floor_needed) / (need * 3))
		t.check(rig.s.floor_needed > 0, "(the floor asks %d)" % rig.s.floor_needed)
		for k in need:
			for st in 3:
				t.check(not Run.quota_reached(rig.s), "crew of %d: not full before the last stage of the last" % crew)
				var had := rig.s.floor_earned
				rig.do_stage("p0", int(recs[k]["id"]))
				t.eq(rig.s.floor_earned - had, float(stage), "crew of %d: a stage pays a third of a toy, at once" % crew)
			t.eq(int(rig.rec_id(int(recs[k]["id"]))["n"][1]), 3, "(toy %d done)" % k)
		t.check(Run.quota_reached(rig.s) and rig.of("quotaMet").size() == 1, "crew of %d: %d toys fill it" % [crew, need])
		t.eq(Run.found_on(Run.Instr.member(rig.s.crew, "p0").tape), float(stage * need * 3), "and it is all on the tape of who did it")

func test_taken_they_lose_the_tape_and_the_floor_keeps_the_pay(t: T) -> void:
	var rig := Rig.new("pz5-7", 2)
	rig.until("doorsOpened", 5.0)
	rig.at["p1"][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	rig.until("carLeft", 8.0)
	rig.do_stage("p0", int(rig.rec(2)["id"]))
	var had := rig.s.floor_earned
	t.check(had > 0.0 and Run.found_on(Run.Instr.member(rig.s.crew, "p0").tape) == had, "(p0 has earned %.0f)" % had)
	for _k in 600:
		if rig.sp("p0").status != &"ok":
			break
		var mb: Move.Body = rig.s.seek.minder.body
		rig.at["p0"][0] = Move.Body.make(mb.x + 0.4, mb.z, mb.level, mb.y)
		rig.tick()
	t.check(rig.sp("p0").status != &"ok", "(it has them)")
	rig.tick(_ticks(30.0))
	t.eq(Run.found_on(Run.Instr.member(rig.s.crew, "p0").tape), 0.0, "their tape is off them")
	t.check(rig.s.floor_earned >= had, "the floor's amount stays")

## An envelope of another place's chest, taken in a run with the playthings and in one without: whatever kind asks.
func test_other_places_chests_count_to_their_floor(t: T) -> void:
	for on: bool in [true, false]:
		for kind: StringName in [&"standpipes", &"breakers", &"lens_lock", &"any_other"]:
			var rules := _rules(on, false, 5)
			var s := rules.step(rules.prepare(Run.create_run("pz5-chest", _ids(1), Places.FULL)), [] as Array[Run.PlayerInput], DT).state
			s = Run.with_quota(s)
			var c := _ctx(s, kind)
			var had := s.floor_earned
			t.check(Dangers._ask(c, &"found", {"id": 3, "x": 0.0, "y": 0.0, "z": 0.0, "level": 0}, ["p0", 3.0]), "(%s pays)" % kind)
			var worth := float(c.events[0]["credits"])
			t.check(worth > 0.0, "(%.0f)" % worth)
			t.eq(s.floor_earned - had, worth if on else 0.0, "%s, playthings %s: what it holds counts to the floor" % [kind, "on" if on else "off"])

# --- 6. crews on foot --------------------------------------------------------------------------------------

## A crew that plays the floor on foot: each takes a toy, works it as a person would (looks, tries, errs), walks to the
## nearest hide when a count begins, sits it out with the instrument up, and goes back to it. They do not know the floor: a
## toy is theirs to go to once one of them has seen it (they talk), and until then they look into one room after another.
## The Minder they know of only while it is near.
class Crew:
	extends Rig
	const THINK := 3.0
	const TURN_GAP := 0.9
	const NOTE_GAP := 0.75
	const LOOKS_WRONG := 0.2
	const HEARS_WRONG := 0.04
	const SHY := 5.0
	const SEES := 20.0
	var rng: Rng.Rng
	var minds := {}
	var hides: Array[Playroom.Hide] = []
	## The toys seen so far, and the rooms looked into (toy id, room id -> true).
	var known := {}
	var rooms := {}
	var counts := 0
	## What each of them was found by, over the floor, and how often a table was freed.
	var found: Array[String] = []
	var freed := 0
	## What filled the bar each time.
	var whys: Array[String] = []
	## Stages finished, and those of them finished in the calm after a count.
	var stages := 0
	var calm := 0
	var toys_paid := 0.0
	## Of what the floor asks, in 100, what those who sat back recorded in each count.
	var hid := {}
	var in_box := 0
	var ticks := 0
	var stood_still := 0.0
	## Whether they see the squeaky tiles and go over them on tiptoe.
	var careful := false
	var _seen := 0

	func _init(seed: String, crew: int, on := true, tuning := {}, careful_ := false, more: Array = []) -> void:
		careful = careful_
		super(seed, crew, on, tuning, true, DEPTH, more)
		rng = Rng.make_rng(seed + ":crew")
		until("doorsOpened", 5.0)
		for id in ids:
			at[id][0] = Move.body_at_cell(s.plan, s.plan.landing)
			minds[id] = {"toy": -1, "walk": null, "goal": null, "wait": 0.0, "do": &"toy", "plan": [], "hide": null, "tune": []}
		hides = Playroom.hides(s.plan, s.plan.seed)

	func by_id(id: int) -> Dictionary:
		for r in Me._records(s):
			if int(r["id"]) == id:
				return r
		return {}

	func minder() -> Move.Body:
		return s.seek.minder.body

	func gap(b: Move.Body) -> float:
		return INF if b.level != minder().level else Vector2(b.x - minder().x, b.z - minder().z).length()

	func filled() -> bool:
		return floori(s.floor_earned) >= s.floor_needed

	func up() -> Array:
		return ids.filter(func(id: String) -> bool: return sp(id) != null and sp(id).status == &"ok")

	## Plays until the floor is full, nobody is left, or `most` seconds. Returns the seconds it took.
	func play(most: float) -> float:
		var t0 := s.t
		while s.t - t0 < most and not filled() and not up().is_empty() and s.seek != null:
			for id in ids:
				if sp(id) != null and sp(id).status == &"ok":
					_think(id)
			tick()
			_watch()
		return s.t - t0

	func _watch() -> void:
		if s.seek == null:
			return
		if ticks % 5 == 0:
			for id: String in up():
				_look_round(at[id][0])
		ticks += 1
		if int(s.play_hid[0]) > 0 and s.floor_needed > 0:
			hid[s.play_hid[0]] = roundi(float((s.play_hid[1] as Dictionary).values().reduce(func(a: float, b: float) -> float: return a + b, 0.0)) / s.floor_needed * 100.0)
		for e: Dictionary in events.slice(_seen):
			match str(e["type"]):
				"count":
					counts += 1
					whys.append(str(e["why"]))
				"found":
					found.append(str(e["cause"]))
				"tableFreed":
					freed += 1
				"dangerFound":
					if not by_id(int(e["id"])).is_empty():
						toys_paid += float(e["credits"])
						stages += 1
						calm += 1 if s.seek.counts > 0 and not s.seek.counting and s.t < s.seek.calm_until else 0
		_seen = events.size()
		for r in Me._records(s):
			if int(r["level"]) == minder().level and Toys.box_of(r).grow(Seek.MINDER_RADIUS - 0.02).has_point(Vector2(minder().x, minder().z)) \
					and not _corner(Toys.box_of(r)):
				in_box += 1

	## Off a corner of the box its round edge is nearer than the grown box says.
	func _corner(box: Rect2) -> bool:
		var p := Vector2(minder().x, minder().z)
		return p.distance_to(p.clamp(box.position, box.end)) >= Seek.MINDER_RADIUS - 0.02

	func _look_round(b: Move.Body) -> void:
		var room := Floor.room_id_at(s.plan, b.level, int(b.x / 2.0), int(b.z / 2.0))
		if room >= 0:
			rooms[room] = true
		for r in Me._records(s):
			var to_ := Toys.before(r)
			if not known.has(int(r["id"])) and to_.level == b.level and Vector2(to_.x - b.x, to_.z - b.z).length() < SEES \
					and Sight.has_line_of_sight(s.plan, Sight.Point3.make(b.x, b.y + EYE, b.z, b.level), Sight.Point3.make(to_.x, to_.y + 1.0, to_.z, to_.level)):
				known[int(r["id"])] = true

	## Into the nearest room nobody has looked into or is on their way to; none left: any.
	func _explore(id: String, m: Dictionary, dist: PackedInt32Array) -> void:
		var to_: Variant = m.get("room")
		if to_ == null or rooms.has(to_):
			var best := -1
			var best_d := 1 << 20
			for room in s.plan.rooms:
				if rooms.has(room.id) or ids.any(func(i: String) -> bool: return i != id and minds[i].get("room") == room.id):
					continue
				var d := dist[Floor.pos_index(s.plan, _middle(room))]
				if d >= 0 and d < best_d:
					best = room.id
					best_d = d
			if best < 0:
				rooms = {}
				return
			m["room"] = best
		for room in s.plan.rooms:
			if room.id == m["room"]:
				_go(id, _middle(room))

	func _middle(room: Floor.Room) -> Floor.Pos:
		return Floor.Pos.make(room.level, room.x + room.w / 2, room.y + room.h / 2)

	func _go(id: String, cell: Floor.Pos) -> bool:
		var m: Dictionary = minds[id]
		var b: Move.Body = at[id][0]
		if m["goal"] == null or not (m["goal"] as Floor.Pos).equals(cell):
			m["goal"] = cell
			m["way"] = Floor.find_path(s.plan, Move.cell_of(s.plan, b), cell)
			m["leg"] = mini(1, (m["way"] as Array).size() - 1)
			m["walk"] = null
			m["stuck"] = 0
		var way: Array[Floor.Pos] = m["way"]
		var solids := Run.solids_in(s)
		while int(m["leg"]) < way.size() - 1 and _by(b, way[int(m["leg"])], solids).length() < 0.35:
			m["leg"] = int(m["leg"]) + 1
		# Into a pool of balls on tiptoe, as anybody does who has walked into one before.
		var quiet: bool = not s.seek.counting and not way.is_empty() and Seek._room_kind(s.plan, Move.body_at_cell(s.plan, way[int(m["leg"])])) == &"ballpit"
		if careful and not s.seek.counting and not way.is_empty() and m.get("on_purpose") != true:
			quiet = quiet or _squeaks(Move.cell_of(s.plan, b)) or _squeaks(way[int(m["leg"])])
		gait[id] = &"creep" if quiet else &"walk"
		var far := (1.5 if quiet else 3.0) * DT
		var to_ := b
		if m["walk"] != null:
			to_ = Follow.step_path_walk(s.plan, m["walk"], b, far, 0.3, solids)
		elif not way.is_empty():
			var by := _by(b, way[int(m["leg"])], solids).limit_length(far)
			to_ = Move.move_with_collision(s.plan, b, by.x, by.y, 0.3, solids)
			m["stuck"] = int(m["stuck"]) + 1 if Vector2(to_.x - b.x, to_.z - b.z).length() < far * 0.3 else 0
			# Behind some furniture: the careful way round it, which is dear to work out and so only then.
			if int(m["stuck"]) > 8:
				m["walk"] = Follow.PathWalk.make(Floor.find_path(s.plan, Move.cell_of(s.plan, b), cell), 1)
		if Vector2(to_.x - b.x, to_.z - b.z).length() > 1e-4:
			at[id][1] = atan2(-(to_.x - b.x), -(to_.z - b.z))
		at[id][0] = to_
		var end := Move.body_at_cell(s.plan, cell)
		return to_.level == cell.level and Vector2(to_.x - end.x, to_.z - end.z).length() < 0.9

	func _squeaks(cell: Floor.Pos) -> bool:
		return s.seek.floor.squeak.has(Floor.pos_index(s.plan, cell))

	## On a floor without playthings only a count pays: whoever is careful sets one off, on the nearest squeaky tile.
	func _provoke(id: String, m: Dictionary) -> void:
		m["on_purpose"] = true
		var here := Move.cell_of(s.plan, at[id][0])
		if m.get("tile") == null or (_squeaks(here) and here.equals(m["tile"])):
			var dist := Floor.distances_from(s.plan, here)
			var best := -1
			for k: int in s.seek.floor.squeak:
				if dist[k] > 0 and (best < 0 or dist[k] < dist[best]):
					best = k
			m["tile"] = Floor.pos_from_index(s.plan, best) if best >= 0 else null
		if m["tile"] != null:
			_go(id, m["tile"])

	## From a body to the middle of a cell, or to beside what stands in it.
	func _by(b: Move.Body, cell: Floor.Pos, solids: Move.Solids) -> Vector2:
		var x := (cell.x + 0.5) * 2.0
		var z := (cell.y + 0.5) * 2.0
		if solids != null:
			var p := Move._push_boxes(solids, cell.level, x, z, 0.35)
			x = p[0]
			z = p[1]
		return Vector2(x - b.x, z - b.z)

	func _straight(id: String, body: Move.Body) -> bool:
		var b: Move.Body = at[id][0]
		var d := Vector2(body.x - b.x, body.z - b.z)
		if d.length() < 0.12:
			return true
		var by := d.limit_length(3.0 * DT)
		at[id][0] = Move.move_with_collision(s.plan, b, by.x, by.y, 0.3, Run.solids_in(s))
		gait[id] = &"walk"
		return false

	func _think(id: String) -> void:
		var m: Dictionary = minds[id]
		var p := sp(id)
		gait[id] = &"creep"
		held.erase(id)
		raised.erase(id)
		if s.seek.counting:
			_hide(id, m, p)
			return
		if p.phase == &"inside":
			hide[id] = true
			return
		if p.phase != &"out":
			return
		m["hide"] = null
		if not Seek.seated_ids(s.seek).is_empty() and _nearest_up() == id:
			_fetch(id, m)
		else:
			_work(id, m)

	func _seat() -> Move.Body:
		return Seek.point_body(s.plan, s.seek.floor.seats[0].at, s.seek.floor.seats[0].level)

	var _nearest := ""
	var _nearest_at := -1.0
	func _nearest_up() -> String:
		if _nearest_at > s.t and up().has(_nearest):
			return _nearest
		_nearest = _find_nearest()
		_nearest_at = s.t + 0.5
		return _nearest

	func _find_nearest() -> String:
		var dist := Floor.distances_from(s.plan, Move.cell_of(s.plan, _seat()))
		var best := ""
		var best_d := 1 << 20
		for id: String in up():
			var d := dist[Floor.pos_index(s.plan, Move.cell_of(s.plan, at[id][0]))]
			if d >= 0 and d < best_d:
				best = id
				best_d = d
		return best

	## To the party table, and F kept down there, to free whoever sits at it.
	func _fetch(id: String, m: Dictionary) -> void:
		m["toy"] = -1
		if Seek.at_table(s.seek, at[id][0], s.tuning):
			held[id] = true
		else:
			_go(id, Move.cell_of(s.plan, _seat()))

	func _hide(id: String, m: Dictionary, p: Seek.SeekPlayer) -> void:
		if p.phase == &"inside":
			raised[id] = true
			m["goal"] = null
			return
		if p.phase != &"out":
			return
		if m["hide"] == null:
			var dist := Floor.distances_from(s.plan, Move.cell_of(s.plan, at[id][0]))
			# Half a minute is long: not the nearest, but one of many together, not where the noise was.
			var best: Playroom.Hide = null
			var best_d := INF
			for h in hides:
				var full := minds.values().filter(func(o: Dictionary) -> bool: return is_same(o["hide"], h)).size() >= 1
				var d := dist[Floor.pos_index(s.plan, Move.cell_of(s.plan, Seek.hide_front_body(s.plan, h)))]
				var score := float(d) + (60.0 if d > 22 else 0.0) - 5.0 * minf(4.0, hides.filter(func(o: Playroom.Hide) -> bool: return o.zone == h.zone).size())
				if not full and d >= 0 and score < best_d:
					best = h
					best_d = score
			m["hide"] = best
			m["goal"] = null
		var front := Seek.hide_front_body(s.plan, m["hide"])
		if not Move.cell_of(s.plan, at[id][0]).equals(Move.cell_of(s.plan, front)):
			_go(id, Move.cell_of(s.plan, front))
		elif _straight(id, front):
			hide[id] = true

	## Out of the way of the Minder when it is near: to the farthest cell from it they reach well before it would.
	func _flee(id: String, m: Dictionary) -> void:
		if m.get("run") == null or float(m.get("ran", 0.0)) < s.t:
			var from_it := Floor.distances_from(s.plan, Move.cell_of(s.plan, minder()))
			var mine := Floor.distances_from(s.plan, Move.cell_of(s.plan, at[id][0]))
			var best := -1
			for c in mine.size():
				if mine[c] >= 0 and mine[c] <= 9 and from_it[c] - mine[c] >= 1 and (best < 0 or from_it[c] > from_it[best]):
					best = c
			m["ran"] = s.t + 1.0
			m["run"] = Floor.pos_from_index(s.plan, best) if best >= 0 else null
		if m["run"] != null:
			_go(id, m["run"])

	func _work(id: String, m: Dictionary) -> void:
		var b: Move.Body = at[id][0]
		var r := by_id(int(m["toy"]))
		if gap(b) < SHY - 1.0:
			m["toy"] = -1
			_flee(id, m)
			return
		# Away from the Minder when it comes near: to another toy, far from it.
		if gap(b) < SHY and float(m.get("shy", 0.0)) < s.t:
			m["shy"] = s.t + 3.0
			m["room"] = null
			r = {}
		if r.is_empty() or int(r["n"][1]) >= Toys.STAGES:
			# On the way to a room they make up their mind twice a second, not at every step.
			if m.get("room") != null and m["goal"] != null and float(m.get("mused", -1.0)) > s.t:
				_go(id, m["goal"])
				return
			m["mused"] = s.t + 0.5
			if careful and Me._records(s).is_empty() and s.t >= s.seek.calm_until:
				_provoke(id, m)
				return
			var dist := Floor.distances_from(s.plan, Move.cell_of(s.plan, b))
			var best := {}
			var best_d := INF
			for o in Me._records(s):
				if int(o["n"][1]) >= Toys.STAGES or not known.has(int(o["id"])):
					continue
				var busy := ids.any(func(i: String) -> bool: return i != id and sp(i) != null and sp(i).status == &"ok" and int(minds[i]["toy"]) == int(o["id"]))
				var d := float(dist[Floor.pos_index(s.plan, _cell(o))]) + (100.0 if busy else 0.0) + (50.0 if gap(Toys.before(o)) < 8.0 or _past_it(b, _cell(o)) else 0.0)
				if d < best_d:
					best = o
					best_d = d
			# Somebody is at every one that is known (or the Minder is): look for another.
			if best_d >= 50.0 and known.size() < Me._records(s).size() or best.is_empty():
				m["toy"] = -1
				_explore(id, m, dist)
				return
			r = best
			m["toy"] = int(r["id"])
			m["goal"] = null
			m["near"] = false
			m["plan"] = []
			m["wait"] = THINK
		if b.level != int(r["level"]) or Vector2(b.x - float(r["x"]), b.z - float(r["z"])).length() > 2.3:
			m["plan"] = []
			m["wait"] = THINK
			_go(id, _cell(r))
			return
		match int(r["n"][0]):
			Toys.WINDUP:
				_stand(id, r, Toys.KEY)
				if at_it(id, r, Toys.KEY):
					if int(r["n"][3]) == 0:
						press[id] = Toys.KEY
					held[id] = true
			Toys.MARBLE:
				_marble(id, m, r)
			Toys.CHIMES:
				_chimes(id, m, r)

	## Whether the way there begins past the Minder, when it is near.
	func _past_it(b: Move.Body, cell: Floor.Pos) -> bool:
		if gap(b) > 9.0:
			return false
		for c: Floor.Pos in Floor.find_path(s.plan, Move.cell_of(s.plan, b), cell).slice(1, 7):
			if gap(Move.body_at_cell(s.plan, c)) < 3.0:
				return true
		return false

	func _cell(r: Dictionary) -> Floor.Pos:
		return Move.cell_of(s.plan, Toys.before(r))

	func _stand(id: String, r: Dictionary, i: int) -> void:
		var want := Me._before(r, i, 0.45)
		_straight(id, want[0])
		at[id][1] = want[1]
		at[id][2] = want[2]

	func at_it(id: String, r: Dictionary, i: int) -> bool:
		var b: Move.Body = at[id][0]
		return Toys.aimed(r, Vector3(b.x, b.y + EYE, b.z), at[id][1], at[id][2], s.plan) == i

	## A press at thing `i` when the hand is free and it is aimed at; then `after` seconds till the next.
	func _do(id: String, m: Dictionary, r: Dictionary, i: int, after: float) -> bool:
		_stand(id, r, i)
		m["wait"] = float(m["wait"]) - DT
		if float(m["wait"]) > 0.0 or not at_it(id, r, i):
			return false
		press[id] = i
		m["wait"] = after
		return true

	func _marble(id: String, m: Dictionary, r: Dictionary) -> void:
		if r["state"] != &"idle":
			m["plan"] = []
			m["wait"] = TURN_GAP
			return
		var plan: Array = m["plan"]
		if plan.is_empty():
			# What they mean each piece to be: now and then one is seen wrong, and the ball shows it.
			for j in 4:
				plan.append(Toys.right_way(int(r["n"][3]), j) if rng.next() > LOOKS_WRONG / 2.0 else rng.int_in(0, 3))
		for j in 4:
			if Toys.piece(int(r["n"][2]), j) != int(plan[j]):
				_do(id, m, r, Toys.PIECE + j, TURN_GAP)
				return
		if _do(id, m, r, Toys.LEVER, TURN_GAP):
			m["plan"] = []

	func _chimes(id: String, m: Dictionary, r: Dictionary) -> void:
		if r["state"] == &"tune":
			m["wait"] = NOTE_GAP
			m["heard"] = int(r["n"][1])
			return
		if int(m.get("heard", -1)) != int(r["n"][1]) or float(m["wait"]) >= THINK:
			_do(id, m, r, Toys.LISTEN, 0.0)
			return
		var tune: Array = r["k"]["tunes"][int(r["n"][1])]
		var b := int(tune[int(r["n"][2])])
		if m.get("slip") == null:
			m["slip"] = rng.next() < HEARS_WRONG * tune.size() / 3.0
		if bool(m["slip"]):
			b = (b + 1) % Toys.BARS
		if _do(id, m, r, Toys.BAR + b, NOTE_GAP):
			# Whoever got it wrong listens again.
			if bool(m["slip"]):
				m["heard"] = -1
			m["slip"] = null

## One crew's floor: {secs, filled, counts, caught, toys (the share of the pay from them), box (ticks in a toy)}.
static func crew_floor(i: int, crew: int, tuning := {}, most := 1500.0, on := true, careful := false) -> Dictionary:
	var c := Crew.new("pz5-crew-%d" % i, crew, on, tuning, careful)
	var secs := c.play(most)
	return {"secs": secs, "filled": c.filled(), "counts": c.counts, "caught": c.found.size(), "by": c.found, "why": c.whys, "hid": c.hid.values(), "known": c.known.size(), "freed": c.freed, "toys": c.toys_paid / maxf(1.0, c.s.floor_earned),
		"box": c.in_box, "all": c.stages, "calm": c.calm, "stages": _records(c.s).map(func(r: Dictionary) -> int: return int(r["n"][1])), "earned": c.s.floor_earned, "need": c.s.floor_needed}

## (Pairs on several floors: one that is caught early leaves a floor with little of anything, and two floors say nothing.)
func test_crews_fill_the_floor(t: T) -> void:
	for row: Array in ([[2, 4], [4, 1]] if t.quick else [[1, 2], [2, 6], [4, 3], [8, 1]]):
		var full := 0
		var toys := 0.0
		for i: int in row[1]:
			var c := crew_floor(i, row[0])
			full += 1 if c["filled"] else 0
			toys += float(c["toys"])
			t.eq(c["box"], 0, "crew of %d, seed %d: the Minder is never in a toy" % [row[0], i])
			t.check(int(c["all"]) > 0, "crew of %d, seed %d: they got stages done (%d)" % [row[0], i, int(c["all"])])
			t.note("crew of %d, seed %d: %s in %.1f min, %d counts, %d taken, %.0f in 100 of it from the toys" % [row[0], i, "full" if c["filled"] else "not full", float(c["secs"]) / 60.0, int(c["counts"]), int(c["caught"]), float(c["toys"]) * 100.0])
		t.check(full > 0, "crews of %d fill it (%d of %d)" % [row[0], full, row[1]])
		t.check(toys / float(row[1]) > 0.5, "crews of %d: most of it from the toys (%.2f)" % [row[0], toys / float(row[1])])
