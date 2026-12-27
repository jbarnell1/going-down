# AX1: the arrows of the crew that was here before (sim/former_marks.gd, client/former_marks_view.gd): that they are true,
# that they lie on open carpet with nothing over them, that every machine has the same, and that nobody can peel them.
extends RefCounted

const T = preload("res://tests/t.gd")
const Job = preload("res://tests/prop_signatures.gd")
const Former = preload("res://sim/former_marks.gd")
const View = preload("res://client/former_marks_view.gd")
const DeskView = preload("res://client/dangers/signatures_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const MarksView = preload("res://client/marks_view.gd")
const Marks = preload("res://sim/marks.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Dangers = preload("res://sim/dangers.gd")
const Furniture = preload("res://sim/furniture.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Protocol = preload("res://net/protocol.gd")
const Session = preload("res://net/session.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Level = preload("res://client/level.gd")
const Wear = preload("res://client/wear.gd")

const HALF := 0.38
## 10 on the middle floor of 100; the floor with the most had 15.
const MOST := 16

static func _floor(i: int, kinds: Array = ["all", "breakers"]) -> Run.RunState:
	return Job.Rig.new("ax-old-%d" % i, ["a"] as Array[String], 1 + i % 5, {}, false, kinds).s

## The first `few` floors (`all` at default size), and with them the one where a badge door is on the shortest way (23) and the one
## where a trapdoor is (122).
static func _some(t: T, few: int, all := 100) -> Array:
	return (range(few) + [23] if t.quick else range(all)) + [122]

static func _arrows(s: Run.RunState) -> Array[Dictionary]:
	return Former.arrows(s.plan, s.dangers.records, Furniture.pieces_for(s.plan, s.plan.seed, s.plan.depth, s.furniture_layout))

static func _cell(plan: Floor.FloorPlan, a: Dictionary) -> int:
	return Floor.pos_index(plan, Floor.Pos.make(int(a["level"]), floori(float(a["x"]) / plan.cell_size), floori(float(a["z"]) / plan.cell_size)))

## One step the way `dir` (of eight) points, or -1 at a wall.
static func _on(plan: Floor.FloorPlan, at: int, dir: int) -> int:
	var v := Marks.dir_vector(dir)
	var adj := Floor.adjacency_of(plan)
	var p := Floor.pos_from_index(plan, at)
	for k in range(adj.start[at], adj.start[at + 1]):
		var q := Floor.pos_from_index(plan, adj.list[k])
		if q.x - p.x == roundi(v.x) and q.y - p.y == roundi(v.y):
			return adj.list[k]
	return -1

static func _room_of(plan: Floor.FloorPlan, at: int) -> int:
	var p := Floor.pos_from_index(plan, at)
	for r in plan.rooms:
		if r.level == p.level and Rect2i(r.x, r.y, r.w, r.h).has_point(Vector2i(p.x, p.y)):
			return r.id
	return -1

## Whether `at` is a hall that only goes on round a corner: the way on, or -1.
static func _round(plan: Floor.FloorPlan, at: int, from: int) -> int:
	var on: Array[int] = []
	for dir: int in [0, 2, 4, 6]:
		var to := _on(plan, at, dir)
		if to >= 0 and to != from and _room_of(plan, to) < 0:
			on.append(dir)
	return on[0] if on.size() == 1 and _room_of(plan, at) < 0 else -1

## Goes from `at` by the arrows in `mine` alone: straight on, round a bend, to the next one it sees ahead or aside. Nothing of how
## the ways were found is used here. What went wrong, or "".
static func _follow(plan: Floor.FloorPlan, at: int, mine: Array, goal: int, closed: Dictionary, traps: Dictionary, met: Dictionary) -> String:
	var here := {}
	var dir := -1
	var from := -1
	for _k in 300:
		if from >= 0 and _room_of(plan, at) == goal:
			return ""
		var p := Floor.pos_from_index(plan, at)
		var under := mine.filter(func(a: Dictionary) -> bool: return _cell(plan, a) == at)
		if not under.is_empty():
			if here.has(at):
				return "round in a circle"
			here[at] = true
			met[at] = true
			dir = int(under[0]["dir"])
		else:
			for a: Dictionary in mine:
				var q := Floor.pos_from_index(plan, _cell(plan, a))
				var way := Vector2i(q.x - p.x, q.y - p.y)
				if q.level != p.level or here.has(_cell(plan, a)) or (way.x != 0 and way.y != 0) or way.length() > float(Former.SEEN) + 0.1:
					continue
				var to := 0
				for d: int in [0, 2, 4, 6]:
					if Vector2i(Marks.dir_vector(d).round()) == way.sign():
						to = d
				var clear := true
				var c := at
				while clear and c != _cell(plan, a):
					c = _on(plan, c, to)
					clear = c >= 0
				if clear and (dir < 0 or to != (dir + 4) % 8):   # nobody looks behind
					dir = to
					break
		var next := _on(plan, at, dir) if dir >= 0 else -1
		if next < 0 and dir >= 0:
			dir = _round(plan, at, from)
			next = _on(plan, at, dir) if dir >= 0 else -1
		if next < 0:
			return "into a wall at %d,%d,%d" % [p.level, p.x, p.y]
		if closed.has(Vector2i(at, next)):
			return "through a badge door"
		from = at
		at = next
		if traps.has(at):
			return "over a trap"
	return "never there"

func test_the_arrows_are_true(t: T) -> void:
	var counts := {}
	var wrong: Array[String] = []
	for i: int in _some(t, 12):
		var s := _floor(i)
		var job := Rules.parts_of(s.dangers.records)
		var rows := _arrows(s)
		if job.is_empty() or rows.is_empty():
			wrong.append("floor %d: none" % i)
			continue
		counts[rows.size()] = int(counts.get(rows.size(), 0)) + 1
		var closed := Rules.closable(s.plan, s.dangers.records)
		var traps := {}
		for r: Dictionary in s.dangers.records:
			if str(r["kind"]) in ["trapdoor", "grabber"]:
				traps[_cell(s.plan, r)] = true
		var at := {}
		for part: String in ["one", "two", "blot"]:
			at[part] = Former.cell_before(s.plan, job[part])
		var met := {"one": {}, "two": {}, "blot": {}}
		for way: Array in [["", "one"], ["one", "two"], ["one", "blot"], ["two", "blot"]]:
			var mine := rows.filter(func(a: Dictionary) -> bool: return way[1] in a["signs"])
			# The first: in the room one comes from, or the nearest to the lift.
			var steps := Floor.distances_from(s.plan, s.plan.landing if way[0] == "" else Floor.pos_from_index(s.plan, at[way[0]]))
			var first := mine.filter(func(a: Dictionary) -> bool: return way[0] == "" or _room_of(s.plan, _cell(s.plan, a)) == _room_of(s.plan, at[way[0]]))
			first.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return steps[_cell(s.plan, a)] < steps[_cell(s.plan, b)])
			var why := "no arrow to begin with" if first.is_empty() else _follow(s.plan, _cell(s.plan, first[0]), mine, _room_of(s.plan, at[way[1]]), closed, traps, met[way[1]])
			if why != "":
				wrong.append("floor %d, %s to %s: %s" % [i, way[0], way[1], why])
		for a in rows:
			if not (a["signs"] as Array).any(func(part: String) -> bool: return met[part].has(_cell(s.plan, a))):
				wrong.append("floor %d: an arrow nobody comes by at %s" % [i, a["cell"]])
	t.eq(wrong, [] as Array[String], "every arrow leads there")
	t.check(counts.keys().max() <= MOST, "at most %d arrows (%s)" % [MOST, counts])
	t.note("arrows on a floor: %s" % counts)

func test_on_open_carpet_with_nothing_over_them(t: T) -> void:
	var bad: Array[String] = []
	var n := 0
	for i: int in _some(t, 12):
		var s := _floor(i)
		var solids := Run.solids_in(s)
		var rows := _arrows(s)
		var pieces := Furniture.pieces_for(s.plan, s.plan.seed, s.plan.depth, s.furniture_layout)
		for k in rows.size():
			var a := rows[k]
			n += 1
			var level := int(a["level"])
			var paper := Rect2(float(a["x"]) - HALF, float(a["z"]) - HALF, 2.0 * HALF, 2.0 * HALF)
			var c := _cell(s.plan, a)
			var p := Floor.pos_from_index(s.plan, c)
			if not Floor.cell_at(s.plan, level, p.x, p.y) in [Floor.CORRIDOR, Floor.ROOM]:
				bad.append("%d: on no floor" % i)
			if not Rect2(p.x * 2.0, p.y * 2.0, 2.0, 2.0).encloses(paper):
				bad.append("%d: through a wall" % i)
			for pc in pieces:
				if pc.level == level and Rect2(pc.foot.position.x * 0.01, pc.foot.position.y * 0.01, pc.foot.size.x * 0.01, pc.foot.size.y * 0.01).intersects(paper):
					bad.append("%d: under a %s" % [i, pc.kind])
			# A player can stand on its middle, with everything the floor has put down.
			if not Move.clear_at(s.plan, solids, level, float(a["x"]), float(a["z"]), 0.35):
				bad.append("%d: something solid stands there" % i)
			for r: Dictionary in s.dangers.records:
				if str(r["kind"]) == "trapdoor" and int(r["level"]) == level and Vector2(float(r["x"]) - float(a["x"]), float(r["z"]) - float(a["z"])).length() < 1.0:
					bad.append("%d: on the trapdoor" % i)
			for j in k:
				var b := rows[j]
				if int(b["level"]) == level and Vector2(float(b["x"]) - float(a["x"]), float(b["z"]) - float(a["z"])).length() < 0.6:
					bad.append("%d: one on another" % i)
	t.eq(bad, [] as Array[String], "open carpet under each of %d" % n)
	t.check(n > 60, "there were some (%d)" % n)

## The screen makes them itself, from the plan it built and the records it was sent; whatever has happened on the floor since.
func test_the_same_on_the_host_and_on_every_screen(t: T) -> void:
	for i: int in _some(t, 5, 40):
		var rig := Job.Rig.new("ax-old-%d" % i, ["a"] as Array[String], 1 + i % 5, {}, false, ["all", "breakers"])
		var here := _arrows(rig.s)
		rig.signed_by("a")
		rig.away("a")
		rig.tick(30)
		var text := JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))
		t.check(not text.contains("signs"), "nothing of them on the wire")
		var sent: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(text))
		var plan := Session.plan_for(str(rig.s.seed), rig.s.depth, rig.rules.deck)
		t.check(plan != rig.s.plan, "a plan of its own")
		var v := View.new()
		v.lay(plan, sent["r"], Furniture.pieces_for(plan, plan.seed, plan.depth, rig.s.furniture_layout))
		t.eq(v.rows, here, "floor %d: the same arrows" % i)
		v.free()

func test_none_without_the_job(t: T) -> void:
	var rules := Job._rules(false)
	var s := rules.prepare(Run.create_run("ax-old-0", ["a"] as Array[String], rules.deck))
	s = rules.step(s, [] as Array[Run.PlayerInput], 0.05).state
	t.eq(s.plan.place, &"annex", "an Annex")
	t.eq(Former.arrows(s.plan, s.dangers.records if s.dangers != null else [], []), [] as Array[Dictionary], "no job, no arrow")

## The host knows no such mark: whoever asks to peel one where it lies gets nothing, and the pad stays as it was.
func test_nobody_can_peel_one(t: T) -> void:
	var rig := Job.Rig.new("ax-old-1", ["a"] as Array[String], 2)
	var rows := _arrows(rig.s)
	var pad: int = rig.s.annex.marks.pad
	var v := View.new()
	v.lay(rig.s.plan, rig.s.dangers.records, Furniture.pieces_for(rig.s.plan, rig.s.plan.seed, rig.s.plan.depth, rig.s.furniture_layout))
	var crew := MarksView.new()
	for i in rows.size():
		var a := rows[i]
		var body := Move.Body.make(a["x"], a["z"], int(a["level"]), int(a["level"]) * Move.LEVEL_HEIGHT)
		var eye := Vector3(body.x, body.y + 1.65, body.z)
		t.eq(crew.peel_target(rig.s.annex.marks.marks, rig.s.plan, Vector3(body.x, body.y, body.z), eye, Vector3.DOWN, body.level), -1, "no prompt over arrow %d" % i)
		for id: int in [0, 1, i]:
			var inp := Run.PlayerInput.make("a", body, 1.65, 0.0, -1.5, 90.0, 70.0)
			inp.peel = id
			rig.s = rig.rules.step(rig.s, [inp] as Array[Run.PlayerInput], 0.05).state
	t.eq([rig.s.annex.marks.pad, rig.s.annex.marks.marks.size()], [pad, 0], "the pad is what it was")
	t.eq(_arrows(rig.s), rows, "and every arrow lies where it lay")
	v.free()
	crew.free()

static func _ink_at(m: StandardMaterial3D, p: Vector2i) -> bool:
	return (m.albedo_texture as ImageTexture).get_image().get_pixelv(p).is_equal_approx(View.STAMP)

## How many bars one crosses down the middle of its tail.
static func _bars(m: StandardMaterial3D) -> int:
	var n := 0
	for y in range(34, 57):
		n += 1 if _ink_at(m, Vector2i(32, y)) and not _ink_at(m, Vector2i(32, y - 1)) else 0
	return n

## The picture: a crew's mark to the last corner but for its colour, its wear and its stamp.
func test_drawn_as_a_mark_and_as_nobodys(t: T) -> void:
	var s := _floor(2)
	var base := DangersView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(base)
	base.setup({"plan": s.plan})
	base.update(Dangers.block(s), s.t, null, 0.0)
	var v: View = null
	for d: Node in (base.get("_views") as Dictionary).values():
		if d is DeskView and (d as DeskView).former != null:
			t.check(v == null, "one view lays them")
			v = (d as DeskView).former
	t.check(v != null and not v.rows.is_empty(), "the floor's arrows are laid")
	if v != null:
		var crew := MarksView.new()
		base.add_child(crew)
		for i in v.rows.size():
			var a := v.rows[i]
			var mi := v.papers[i]
			crew.show_marks([{"id": i, "x": a["x"], "z": a["z"], "level": a["level"], "dir": a["dir"], "player": "c1"}], s.plan, {})
			var theirs: MeshInstance3D = crew.arrows[i]
			var over := mi.global_position.y - int(a["level"]) * Move.LEVEL_HEIGHT
			t.check(over > 0.012 and over < theirs.position.y - int(a["level"]) * Move.LEVEL_HEIGHT, "over the carpet and under a mark of the crew's (%.3f)" % over)
			t.check(mi.global_basis.is_equal_approx(theirs.basis) and (mi.mesh as QuadMesh).size == (theirs.mesh as QuadMesh).size, "it lies as theirs does")
			var m := mi.material_override as StandardMaterial3D
			var n := theirs.material_override as StandardMaterial3D
			t.eq([m.shading_mode, m.albedo_color, m.transparency], [n.shading_mode, n.albedo_color, n.transparency], "it glows as theirs does")
			t.eq(_bars(m), 2 if "two" in a["signs"] else (1 if "one" in a["signs"] else 0), "bars across the tail: %s" % [a["signs"]])
			t.eq(_ink_at(m, Vector2i(32, 24)), "blot" in a["signs"], "a drop on the head: %s" % [a["signs"]])
	for ink: Color in MarksView.INKS:
		var far := Vector3(ink.r - View.INK.r, ink.g - View.INK.g, ink.b - View.INK.b).length()
		t.check(far > 0.25 and ink.s > View.INK.s + 0.1, "no player's colour (%s, %.2f)" % [ink.to_html(false), far])
	base.free()

## On the ruined floors nothing that has fallen lies on one.
func test_no_ruin_lies_on_them(t: T) -> void:
	var was := Wear.forced
	Wear.forced = 2
	var on := 0
	var looked := 0
	for i in 3 if t.quick else 12:
		var s := _floor(i)
		var level := Level.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(level)
		level.build(PlanDump.dump(s.plan, Run.car_geometry(s.plan), s.furniture_layout), s.plan.seed, s.plan)
		Wear.keep_clear(level, Dangers.block(s))
		var boxes := Wear.danger_boxes(true, Dangers.block(s))
		for r: Dictionary in level.get_meta(&"wear", []):
			var b: AABB = r.aabb
			if b.position.y > int(r.level) * Move.LEVEL_HEIGHT + 0.5 or Wear.hidden(r, boxes):
				continue
			looked += 1
			for a in _arrows(s):
				if int(a["level"]) == int(r.level) and Rect2(b.position.x, b.position.z, b.size.x, b.size.z).intersects(Rect2(float(a["x"]) - HALF, float(a["z"]) - HALF, 2.0 * HALF, 2.0 * HALF)):
					on += 1
					print("  %s on an arrow, floor %d: %s" % [r.kind, i, b])
		level.free()
	Wear.forced = was
	t.check(looked > 0, "there was ruin on the floor (%d)" % looked)
	t.eq(on, 0, "nothing lies on an arrow")
