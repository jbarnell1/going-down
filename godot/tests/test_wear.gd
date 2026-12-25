extends RefCounted
## WEAR1: the deeper floors' ruin (client/wear.gd), looks only. A place's first visit is drawn as it always was; the
## second and third are worn and wrecked, the same on every screen. No broken thing hangs over a walked place lower than
## anyone's head, lies in a walkway, or stands in a doorway, on a stair, by the lift, in or before a hide or a drawer, or
## over a lamp, a sign or a danger; none is solid; none stands in a line of sight. In the Annex rooms of one shape are
## ruined alike and a hall looks the same from both its ends. All of it is in meshes the floor already has.

const T = preload("res://tests/t.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const Dangers = preload("res://sim/dangers.gd")
const HostRules = preload("res://net/host_rules.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Wear = preload("res://client/wear.gd")
const AV = preload("res://client/annex_view.gd")
const AnnexDress = preload("res://client/annex_dress.gd")
const CD = preload("res://tests/test_clinic_dress.gd")
const LP = preload("res://tests/test_light_pairs.gd")

const S := 2.0
const LH := 3.2
## The floors with a second or third visit of these two places, and the first visits.
const DEEP: Array[int] = [8, 9, 10, 15, 16, 17]
const FIRST: Array[int] = [1, 2, 3]
const DECK: Array[StringName] = [&"clinic", &"annex", &"playroom", &"arboretum", &"cycles", &"skeletons", &"annex2"]
const CEILING: Array[String] = ["open_tile", "panel_hang", "cable_loop", "light_hang", "pipe_burst", "grille_hang", "wool_hang"]
const WALL: Array[String] = ["plaster_lath", "paper_sheet", "trunk_hang"]
const FOOT: Array[String] = ["tile_heap", "fallen_panel", "carpet_curl", "paper_roll", "paper_spill"]
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

static func _plan(sd: String, depth: int) -> Variant:
	return Places.generate(sd, depth, DECK)

static func _built(fp: Variant, off := false) -> Level:
	Wear.forced = 0 if off else -1
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp), true), fp.seed, fp)
	Wear.forced = -1
	return level

static func _records(lv: Level) -> Array:
	return lv.get_meta(&"wear", [])

## Everything drawn, name by name: its meshes' arrays and places as one number.
static func _picture(lv: Level) -> Dictionary:
	var out := {}
	for g: MeshInstance3D in lv.find_children("*", "MeshInstance3D", true, false):
		var sum := [g.transform, g.layers]
		for s in (g.mesh.get_surface_count() if g.mesh != null else 0):
			sum.append(g.mesh.surface_get_arrays(s))
		var key := String(g.name) if not String(g.name).begins_with("@") else str(out.size())
		while out.has(key):
			key += "+"
		out[key] = hash(sum)
	return out

## [triangles, draws] of a built floor, every copy of a batch counted.
static func _cost(lv: Level) -> Vector2i:
	var out := Vector2i.ZERO
	for g: GeometryInstance3D in lv.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var n := 1
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
			n = (g as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			out.y += 1
			var a := mesh.surface_get_arrays(s)
			out.x += n * ((a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return out

static func _surface_materials(lv: Level) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for g: MeshInstance3D in lv.find_children("*", "MeshInstance3D", true, false):
		var m := g.material_override as ShaderMaterial
		if m != null and m.shader != null and m.shader.resource_path.get_file() in ["surface.gdshader", "annex_shade.gdshader"] and not out.has(m):
			out.append(m)
	return out

# --- the first visit ------------------------------------------------------------------------------------------------

func test_a_places_first_visit_is_drawn_as_it_was(t: T) -> void:
	for depth in FIRST:
		for i in (1 if t.quick else (60 if t.full else 4)):
			var fp: Variant = _plan("wear-%d" % i, depth)
			var name := "%s wear-%d/%d" % [fp.place, i, depth]
			var on := _built(fp)
			var bare := _built(fp, true)
			t.check(not on.has_meta(&"wear"), name + ": no ruin is worked out")
			t.check(_picture(on) == _picture(bare), name + ": every mesh is as without this file")
			var set_ := 0
			for m in _surface_materials(on):
				for u: String in ["wear", "wear_at", "wear_part", "wear_clear", "wear_storey"]:
					set_ += int(m.get_shader_parameter(u) != null)
			t.eq(set_, 0, name + ": no material is told anything new")
			on.free()
			bare.free()
	for row: Array in [[1, 0], [7, 0], [8, 1], [10, 1], [14, 1], [15, 2], [17, 2], [22, 2], [30, 2]]:
		t.eq(Wear.step({"place": "clinic", "depth": row[0]}), row[1], "floor %d is ruined so far" % row[0])
	t.eq(Wear.step({"place": "playroom", "depth": 15}), 0, "nothing on other places")

## What the shaders do for it is all inside "if (wear > 0.0": with 0, the lines that ran before are the lines that run.
func test_without_wear_the_shaders_run_their_old_lines(t: T) -> void:
	for file: String in ["surface", "annex_shade"]:
		var sh := load("res://client/%s.gdshader" % file) as Shader
		for with: bool in [false, true]:
			var v := Shader.new()
			v.code = sh.code.replace("shader_type spatial;", "shader_type spatial;\n#define BREAKERS") if with else sh.code
			t.check(v.get_shader_uniform_list().size() > 8, "%s compiles%s" % [file, ", and as the breakers' floor has it" if with else ""])
		t.check(sh.code.contains("wear_clear[%d]" % Wear.ZONES) and sh.code.contains("wear_storey[%d]" % Wear.ZONES), file + " holds as many boxes as it is sent")
		t.check(sh.code.contains("uniform float wear = 0.0;"), file + ": 0 unless told")
		for part: String in ["void vertex() {", "void fragment() {"]:
			var depth := 0
			var inside := -1
			var loose: Array[String] = []
			for line: String in sh.code.substr(sh.code.find(part)).split("\n"):
				var code := line.get_slice("//", 0)
				if inside < 0 and code.contains("if (wear > 0.0"):
					inside = depth
				elif inside < 0 and (code.contains("wear") and not code.contains("tile_wear") or code.contains("worn")):
					loose.append(code.strip_edges())
				depth += code.count("{") - code.count("}")
				if inside >= 0 and depth <= inside:
					inside = -1
				if depth <= 0:
					break
			t.check(loose.is_empty(), "%s %s nothing of it outside its own condition: %s" % [file, part.trim_suffix(" {"), "; ".join(loose)])

# --- where things are -----------------------------------------------------------------------------------------------

static func _flat(b: AABB) -> Rect2:
	return Rect2(b.position.x, b.position.z, b.size.x, b.size.z)

static func _edge(lv: Level, level: int, c: Vector2i, v: Vector2i) -> String:
	return CD.edge(lv, level, c.x, c.y, v)

## Whether an opening in the upper storey's floor is within `steps` open steps (no wall, no door between) of a cell below.
static func _under_an_opening(lv: Level, c: Vector2i, steps: int) -> bool:
	var seen := {c: true}
	var edge: Array[Vector2i] = [c]
	for i in steps + 1:
		var next: Array[Vector2i] = []
		for q in edge:
			if lv.kind(1, q.x, q.y) in ["atriumOpen", "stair"]:
				return true
			for d in DIRS:
				if not seen.has(q + d) and _edge(lv, 0, q, d) == "open":
					seen[q + d] = true
					next.append(q + d)
		edge = next
	return false

## What is wrong with one floor's broken things, measured from the plan, the furniture and the fittings themselves.
static func _faults(lv: Level) -> Array[String]:
	var out: Array[String] = []
	var annex := lv.has_meta(&"annex")
	var v: AV = lv.get_meta(&"annex") if annex else null
	var hides: Array = v.hides if annex else lv.hides
	var doors: Array = [[], []]
	for d: Dictionary in lv.plan.doors:
		var m := (lv.cell_center(int(d.level), int(d.ax), int(d.ay)) + lv.cell_center(int(d.level), int(d.bx), int(d.by))) * 0.5
		var along_x: bool = int(d.ax) == int(d.bx)
		var half := Vector2(Level.DOOR_W * 0.5, 0.5) if along_x else Vector2(0.5, Level.DOOR_W * 0.5)
		(doors[int(d.level)] as Array).append(Rect2(Vector2(m.x, m.z) - half, half * 2.0))
	var solid: Array = [[], []]
	var level_of := {}
	for pc in lv.pieces:
		level_of[pc.id] = pc.level
	for d: Dictionary in lv.furniture_drawn:
		if level_of.has(d.piece):
			(solid[int(level_of[d.piece])] as Array).append(d.rect)
	var lamps: Array = [[], []]
	var signs: Array = [[], []]
	if annex:
		for p: Array in v.panel_spots:
			var half := Vector2(0.6, 0.3) if p[2] else Vector2(0.3, 0.6)
			(lamps[int(p[0])] as Array).append(Rect2(Vector2(p[1].x, p[1].z) - half, half * 2.0))
		for s: Dictionary in v.signs:
			(signs[int(s.level)] as Array).append(Vector2(s.pos.x, s.pos.z))
	else:
		for level in 2:
			for y in lv.H:
				for x in lv.W:
					if lv._want_panel(level, x, y):
						(lamps[level] as Array).append(Rect2((x + 0.5) * S - 0.6, (y + 0.5) * S - 0.6, 1.2, 1.2))
		for r: Dictionary in lv.get_meta(&"dressing", []):
			if str(r.kind) == "ward_sign":
				var c := (r.aabb as AABB).get_center()
				(signs[int(r.level)] as Array).append(Vector2(c.x, c.z))
	var hung: Array = [[], []]
	if annex:
		for d: Dictionary in AnnexDress.world_boxes(v):
			(hung[int(d.level)] as Array).append([str(d.type), d.aabb])
		for r: Dictionary in lv.get_meta(&"annex_dr3", []):
			(hung[int(r.level)] as Array).append([str(r.kind), r.aabb])
	else:
		for r: Dictionary in lv.get_meta(&"dressing", []):
			(hung[int(r.level)] as Array).append([str(r.kind), r.aabb])
	var done: Array = [[], []]
	for r: Dictionary in _records(lv):
		var kind := str(r.kind)
		var level := int(r.level)
		var b: AABB = r.aabb
		var lo := b.position.y - level * LH
		var hi := b.end.y - level * LH
		var f := _flat(b)
		var what := "%s at %s" % [kind, b]
		var c: Vector2i = r.cell
		var place := lv.kind(level, c.x, c.y)
		if place != "corridor" and place != "room":
			out.append(what + ": over a " + place)
		if not annex and lv.dist[lv.pidx(level, c.x, c.y)] <= 1:
			out.append(what + ": by the lift")
		if not annex and level == 0 and not kind in FOOT and lo > 2.0 and _under_an_opening(lv, c, 3):
			out.append(what + ": in the view down through an opening")
		if lo < 0.0 or hi > LH:
			out.append(what + ": through the floor or the ceiling")
		if kind in CEILING:
			if lo < 2.65 - 0.001:
				out.append(what + ": hangs down to %.2f m" % lo)
			for l: Rect2 in lamps[level]:
				if l.intersects(f):
					out.append(what + ": across a lamp")
			for s: Vector2 in signs[level]:
				if s.distance_to(f.get_center()) < 1.5:
					out.append(what + ": by a sign")
		elif kind in WALL or kind in FOOT:
			# Its back on a plain wall, all along it, and how far it comes out.
			var n := (r.xf as Transform3D).basis.z.normalized()
			var side := Vector2i(-roundi(n.x), -roundi(n.z))
			var line := (c.x if side.x < 0 else c.x + 1) * S if side.x != 0 else (c.y if side.y < 0 else c.y + 1) * S
			var out_to := maxf(absf((f.position.x if side.x != 0 else f.position.y) - line), absf((f.end.x if side.x != 0 else f.end.y) - line)) - 0.07
			var at_wall := minf(absf((f.position.x if side.x != 0 else f.position.y) - line), absf((f.end.x if side.x != 0 else f.end.y) - line)) - 0.07
			var a := f.position.y if side.x != 0 else f.position.x
			var z := f.end.y if side.x != 0 else f.end.x
			for along: float in [a + 0.01, (a + z) * 0.5, z - 0.01]:
				var q := Vector2i(c.x, floori(along / S)) if side.x != 0 else Vector2i(floori(along / S), c.y)
				if _edge(lv, level, q, side) != "wall":
					out.append(what + ": not on a plain wall")
					break
			if at_wall < -0.001 or at_wall > 0.03:
				out.append(what + ": %.3f m off its wall" % at_wall)
			if out_to > (0.22 if kind in FOOT else 0.16) + 0.001:
				out.append(what + ": %.3f m out of the wall" % out_to)
			if kind in FOOT and hi > 0.152:
				out.append(what + ": %.3f m high" % hi)
			if kind in WALL and lo < (2.2 if annex else 1.35):
				out.append(what + ": low on the wall")
		else:
			out.append(what + ": what is it?")
		for d: Rect2 in doors[level]:
			if d.intersects(f):
				out.append(what + ": in a doorway")
		for s: Rect2 in solid[level]:
			if s.intersects(f) and (kind in CEILING or kind in FOOT):
				out.append(what + ": over or in a piece of furniture")
		for h: Variant in hides:
			if int(h.level) == level and (f.grow(0.1).has_point(Vector2(h.front.x, h.front.y) / 100.0) or f.grow(0.1).has_point(Vector2(h.inside.x, h.inside.y) / 100.0)):
				out.append(what + ": at a hide")
		for o: Array in hung[level]:
			if str(o[0]) != "skirting" and (o[1] as AABB).intersects(b):
				out.append(what + ": in a " + str(o[0]))
		for o: Array in done[level]:
			if (o[1] as AABB).intersects(b):
				out.append(what + ": in a " + str(o[0]))
		(done[level] as Array).append([kind, b])
	return out

## The broken things' own corners in the floor's meshes: how many, those outside their record, and any corner of the floor
## itself that the shaders would take for one; and how many of their triangles show their back where their front should be.
static func _corners(lv: Level) -> Dictionary:
	var annex := lv.has_meta(&"annex")
	var tris := 0
	var stray := 0
	var inside := 0
	var grime := 0.0
	var by_mid := {}
	var mark := 1000.0 if annex else 0.0
	for r: Dictionary in _records(lv):
		var c := (r.aabb as AABB).get_center()
		by_mid[Vector3i(int(r.level), roundi(c.x * 100.0), roundi(c.z * 100.0))] = r.aabb
	for g: MeshInstance3D in lv.find_children("*", "MeshInstance3D", true, false):
		var m := g.material_override as ShaderMaterial
		if m == null or not m in Wear.worn_materials(lv) or (annex and m != (lv.get_meta(&"annex") as AV).mat_props):
			continue
		var a := g.mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(pts.size()))
		for j in ids.size():
			var i := ids[j]
			if (uvs.size() > 0 and uvs[i].x > 500.0) if annex else (cols.size() > 0 and cols[i].a < 0.5):
				tris += 1
				grime = maxf(grime, 0.0 if annex else cols[i].a / 0.45)
				if j % 3 == 0:
					var face := (pts[ids[j + 1]] - pts[i]).cross(pts[ids[j + 2]] - pts[i])
					inside += int(face.dot(ns[i]) > 0.0)
				var p := g.transform * pts[i]
				# Its middle to the centimetre; a number on the line between two may have gone either way.
				var key := Vector3i(1 if p.y > LH - 0.0005 else 0, roundi((uvs[i].x - mark) * 100.0), roundi((uvs[i].y - mark) * 100.0))
				var ours := false
				for near in 9:
					var k := key + Vector3i(0, [0, -1, 1][near % 3], [0, -1, 1][near / 3])
					if by_mid.has(k) and (by_mid[k] as AABB).grow(0.002).has_point(p):
						ours = true
						break
				stray += int(not ours)
	return {"tris": tris / 3, "stray": stray, "inside": inside, "grime": grime}

static func _want_tris(lv: Level) -> int:
	var n := 0
	for r: Dictionary in _records(lv):
		n += (Wear.model(str(r.kind)).i as PackedInt32Array).size() / 3
	return n

func test_nothing_is_where_it_must_not_be(t: T) -> void:
	var kinds := {}
	var some := {1: 0, 2: 0}
	var met := {}
	var dearest := 0.0
	var sorts := 99
	var crowd := 0.0
	_ceil = {"tiles": 0, "clean": 0, "few": 0, "marked": 0, "beside": 0}
	var floors := {1: 0, 2: 0}
	for depth in DEEP:
		# The quick set has the Annexes in which the share of a kind and the new meshes come to their limits.
		for i: int in ([0, 1, 2] + {10: [12, 17], 17: [27, 28]}.get(depth, []) if t.quick else range(60)):
			var fp: Variant = _plan("wear-%d" % i, depth)
			var name := "%s wear-%d/%d" % [fp.place, i, depth]
			var lv := _built(fp)
			var bad := _faults(lv)
			t.check(bad.is_empty(), "%s: %d wrong: %s" % [name, bad.size(), "; ".join(bad.slice(0, 3))])
			var c := _corners(lv)
			t.eq(c.stray, 0, name + ": every corner drawn is its record's, and no other corner is taken for one")
			t.eq(c.tris, _want_tris(lv), name + ": every broken thing is drawn, whole")
			t.check(int(c.inside) <= int(c.tris) / 50, name + ": none is inside out, mirrored or not (%d of %d triangles)" % [c.inside, c.tris])
			t.check(c.grime <= 0.46, name + ": no broken thing is shown grimed out of sight (%.2f)" % c.grime)
			t.check((lv._wear._fresh as Dictionary).size() <= 6, name + ": %d new meshes" % (lv._wear._fresh as Dictionary).size())
			t.check(int(c.tris) <= Wear.most(lv.plan), name + ": %d triangles" % c.tris)
			var recs := _records(lv)
			t.check(recs.size() >= (12 if depth < 14 else 20), name + ": enough to be seen (%d)" % recs.size())
			some[Wear.step(lv.plan)] += recs.size()
			floors[Wear.step(lv.plan)] += 1
			var here := {}
			for r: Dictionary in recs:
				kinds[r.kind] = int(kinds.get(r.kind, 0)) + 1
				here[r.kind] = int(here.get(r.kind, 0)) + 1
			t.check(here.size() >= 5, "%s: five kinds or more (%s)" % [name, str(here)])
			if lv.has_meta(&"annex"):
				t.check(int(here.values().max()) * 3 <= recs.size(), "%s: no kind is more than a third of the %d (%s)" % [name, recs.size(), str(here)])
				sorts = mini(sorts, here.size())
				crowd = maxf(crowd, float(here.values().max()) / recs.size())
			if lv.has_meta(&"annex"):
				_check_annex(t, name, lv)
			var tris := 0
			for r: Dictionary in lv.get_meta(&"wear", []):
				tris += (Wear.model(r.kind).i as PackedInt32Array).size() / 3
			var share := float(tris) / (_cost(lv).x - tris)
			dearest = maxf(dearest, share)
			t.check(share <= 0.03, name + ": %.2f %% more triangles" % (share * 100.0))
			var m := _met(lv, fp)
			if not met.has(depth):
				met[depth] = Vector2.ZERO
			met[depth] += Vector2((m.met as Array).size(), m.minutes)
			lv.free()
	t.note("at most %.2f %% more triangles" % (dearest * 100.0))
	var all := Vector2.ZERO
	for depth: int in met:
		all += met[depth]
		t.check(met[depth].x / met[depth].y >= (5.0 if t.quick else 6.0), "floor %d: %.1f broken things met in a minute's walk from the lift to the farthest room" % [depth, met[depth].x / met[depth].y])
		t.note("floor %d: %.1f met a minute" % [depth, met[depth].x / met[depth].y])
	t.check(all.x / all.y >= 6.0, "%.1f met a minute on all of them" % (all.x / all.y))
	t.check(_ceil.clean >= 0.5 * _ceil.tiles and _ceil.clean <= 0.9 * _ceil.tiles, "half or more of the Annex's tiles are clean (%d of %d)" % [_ceil.clean, _ceil.tiles])
	t.check(_ceil.beside >= 0.8 * _ceil.marked, "its marks run over several tiles (%d of %d have a marked one beside them)" % [_ceil.beside, _ceil.marked])
	t.check(_ceil.few >= 0.01 * _ceil.tiles and _ceil.few <= 0.06 * _ceil.tiles, "a few are soaked or gone (%d)" % _ceil.few)
	t.eq(kinds.size(), 15, "all fifteen kinds are met: %s" % str(kinds))
	t.note("an Annex has %d kinds or more, and at most %.0f %% of one" % [sorts, crowd * 100.0])
	t.check(float(some[2]) / floors[2] > 1.3 * float(some[1]) / floors[1], "the third visit is further gone than the second (%.0f and %.0f a floor)" % [float(some[2]) / floors[2], float(some[1]) / floors[1]])

# --- the Annex tells nobody the way ----------------------------------------------------------------------------------

## The torn paper of the wall on `side` of a cell, as drawn: the COLOR.b of the wall's face there (0 to 255).
static func _papers(lv: Level) -> Dictionary:
	var out := {}
	for g: MeshInstance3D in lv.find_children("*", "MeshInstance3D", true, false):
		if g.material_override != (lv.get_meta(&"annex") as AV).mat_wall or String(g.name).contains("arail"):
			continue
		var a := g.mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in range(0, ids.size(), 3):
			var n := ns[ids[k]]
			if absf(n.y) > 0.5:
				continue
			var mid := (pts[ids[k]] + pts[ids[k + 1]] + pts[ids[k + 2]]) / 3.0 + n * 0.3
			var code := roundi(cols[ids[k]].b * 255.0)
			if code > 0:
				out["%d %d %d %d %d" % [int(mid.y / LH), floori(mid.x / S), floori(mid.z / S), -roundi(n.x), -roundi(n.z)]] = code
	return out

func _check_annex(t: T, name: String, lv: Level) -> void:
	var v: AV = lv.get_meta(&"annex")
	var stats := {}
	var bad := v.same_shape_problems(stats)
	t.check(bad.is_empty(), "%s: rooms of one shape are ruined alike: %s" % [name, "; ".join(bad.slice(0, 2))])
	var papers := _papers(lv)
	t.check(papers.size() > 200, "%s: the walls have their papers (%d)" % [name, papers.size()])
	# Halls: the wall on one side, read from one end, is the wall on the other side read from the other end; and halls of
	# one length are the same hall. The things in them likewise.
	var of_length := {}
	var wrong := 0
	var lone := 0
	t.check(str(lv._wear.stretches()) == str(AnnexDress.bare_stretches(v)), name + ": the halls it hangs things in are the bare ones")
	var things := {}
	for r: Dictionary in _records(lv):
		if int(r.room) < 0:
			var o := (r.xf as Transform3D).origin
			things["%s %d %.2f %.2f" % [r.kind, r.level, o.x, o.z]] = true
	for st: Dictionary in AnnexDress.bare_stretches(v):
		var n := int(st.cells)
		var dir: Vector2i = st.dir
		var side := Vector2i(-dir.y, dir.x)
		var one: Array = []
		var two: Array = []
		for i in n:
			var c: Vector2i = st.from + dir * i
			var d: Vector2i = st.from + dir * (n - 1 - i)
			one.append(papers.get("%d %d %d %d %d" % [st.level, c.x, c.y, side.x, side.y], -1))
			two.append(papers.get("%d %d %d %d %d" % [st.level, d.x, d.y, -side.x, -side.y], -1))
		# A bare stretch is the whole of its wall only where the wall ends with it on both sides.
		var ends := true
		for e: Vector2i in [st.from - dir, st.from + dir * n]:
			for q: Vector2i in [side, -side]:
				if lv.kind(st.level, e.x, e.y) == "corridor" and v.edge_kind(st.level, e.x, e.y, q) == "wall":
					ends = false
		if ends:
			wrong += int(one != two)
			if not of_length.has(n):
				of_length[n] = one
			wrong += int(of_length[n] != one)
		var a := lv.cell_center(st.level, st.from.x, st.from.y)
		var z := lv.cell_center(st.level, st.from.x + dir.x * (n - 1), st.from.y + dir.y * (n - 1))
		var mid := (a + z) * 0.5
		for r: Dictionary in _records(lv):
			var o := (r.xf as Transform3D).origin
			if int(r.room) < 0 and int(r.level) == int(st.level) and Rect2(minf(a.x, z.x) - 1.0, minf(a.z, z.z) - 1.0, absf(z.x - a.x) + 2.0, absf(z.z - a.z) + 2.0).has_point(Vector2(o.x, o.z)):
				var found := false
				for dx: float in [-0.01, 0.0, 0.01]:
					for dz: float in [-0.01, 0.0, 0.01]:
						found = found or things.has("%s %d %.2f %.2f" % [r.kind, r.level, 2.0 * mid.x - o.x + dx, 2.0 * mid.z - o.z + dz])
				lone += int(not found)
	t.eq(wrong, 0, name + ": a hall's papers are the same read from either end, and in every hall of its length")
	t.eq(lone, 0, name + ": what hangs in a hall hangs again where one would meet it from the other end")
	# Rooms with one shape and only one way to lay it over another: the same papers, wall by wall.
	var first := {}
	var unlike := 0
	for r: Dictionary in lv.plan.rooms:
		var sh := AV.shape_of(lv, r)
		if sh.syms.size() > 1:
			continue
		var got := {}
		for y in int(r.h):
			for x in int(r.w):
				for q in DIRS:
					var key := "%d %d %d %d %d" % [int(r.level), int(r.x) + x, int(r.y) + y, q.x, q.y]
					if papers.has(key):
						var m := AV.local_to_canon(sh.sym, int(r.w) * S, int(r.h) * S, (Vector2(x, y) + Vector2(0.5, 0.5) + Vector2(q) * 0.5) * S)
						got["%.1f %.1f" % [m.x, m.y]] = int(papers[key]) % 128
		if not first.has(sh.key):
			first[sh.key] = got
		unlike += int(first[sh.key] != got)
	t.eq(unlike, 0, name + ": rooms of one shape have the same papers")
	_check_ceiling(t, name, lv)
	# Round a doorway, on the wall it is in, the paper is whole: nothing beside a frame that was not there on floor 3.
	var torn := 0
	for key: String in papers:
		var p := key.split(" ")
		torn += int(_edge(lv, int(p[0]), Vector2i(int(p[1]), int(p[2])), Vector2i(int(p[3]), int(p[4]))) != "wall")
	t.eq(torn, 0, name + ": no torn paper beside a door's frame")

## The hung ceiling's cells as drawn: "level x y" -> COLOR as three whole numbers.
static func _tiles(lv: Level) -> Dictionary:
	var out := {}
	for g: MeshInstance3D in lv.find_children("*", "MeshInstance3D", true, false):
		if g.material_override != (lv.get_meta(&"annex") as AV).mat_ceiling:
			continue
		var a := g.mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in range(0, ids.size(), 3):
			var mid := (pts[ids[k]] + pts[ids[k + 1]] + pts[ids[k + 2]]) / 3.0
			var c := cols[ids[k]]
			out["%d %d %d" % [int((mid.y - 0.1) / LH), floori(mid.x / S), floori(mid.z / S)]] = Vector3i(roundi(c.r * 255.0), roundi(c.g * 255.0), roundi(c.b * 255.0))
	return out

## As worn_tiles() in the shader has it: which tile of its room's own frame the tile `td` (-1 to 1 each way) of a cell is.
static func _tile_id(code: Vector3i, td: Vector2) -> Vector2:
	var way := code.z - 1
	var turn := Vector2(-1.0 if way % 2 == 1 else 1.0, -1.0 if (way / 2) % 2 == 1 else 1.0)
	return Vector2(code.x, code.y) * 3.0 + (Vector2(td.y, td.x) if way > 3 else td) * turn

static func _fr(x: float) -> float:
	return x - floorf(x)

static func _wh(p: Vector2) -> float:
	var q := Vector3(_fr(p.x * 0.1031), _fr(p.y * 0.1031), _fr(p.x * 0.1031))
	var d := q.dot(Vector3(q.y + 33.33, q.z + 33.33, q.x + 33.33))
	q += Vector3(d, d, d)
	return _fr((q.x + q.y) * q.z)

static func _wn(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	return lerpf(lerpf(_wh(i), _wh(i + Vector2(1, 0)), f.x), lerpf(_wh(i + Vector2(0, 1)), _wh(i + Vector2(1, 1)), f.x), f.y)

## A pair of numbers the Annex's shader has by name: for the second visit and the third.
static func _pair(name: String) -> Vector2:
	var code := (load("res://client/annex_shade.gdshader") as Shader).code
	var at := code.get_slice("const vec2 %s = vec2(" % name, 1).get_slice(")", 0).split(",")
	return Vector2(float(at[0]), float(at[1]))

var _ceil := {"tiles": 0, "clean": 0, "few": 0, "marked": 0, "beside": 0}

func _check_ceiling(t: T, name: String, lv: Level) -> void:
	var v: AV = lv.get_meta(&"annex")
	var tiles := _tiles(lv)
	var step := Wear.step(lv.plan) - 1
	var pool := _pair("POOL")[step]
	var few := _pair("FEW")[step]
	var jumps := 0
	# Rooms of one shape: tile for tile the same place of the pattern, seen in the shape's own frame.
	var first := {}
	var unlike := 0
	for r: Dictionary in lv.plan.rooms:
		var sh := AV.shape_of(lv, r)
		var got := {}
		var marked := {}
		for y in int(r.h):
			for x in int(r.w):
				var code: Variant = tiles.get("%d %d %d" % [int(r.level), int(r.x) + x, int(r.y) + y])
				if code == null or (code as Vector3i).z == 0:
					continue
				for i in 9:
					var td := Vector2(i % 3 - 1, i / 3 - 1)
					var at := (Vector2(x, y) + Vector2(0.5, 0.5)) * S + td * 0.6
					var c := AV.local_to_canon(sh.sym, int(r.w) * S, int(r.h) * S, at)
					var id := _tile_id(code, td)
					got["%.1f %.1f" % [c.x, c.y]] = id
					# And how much of it is marked.
					var q := id * (2.0 / 3.0) + Vector2(1, 1)
					var f := _wn(q * 0.42) * 0.72 + _wn(q * 1.7 + Vector2(17, 17)) * 0.20 + _wn(q * 6.0 + Vector2(5, 5)) * 0.08
					_ceil.tiles += 1
					_ceil.clean += int(f <= pool)
					_ceil.few += int(td != Vector2.ZERO and _wh(id + Vector2(77.5, 77.5)) < few)
					if f > pool:
						marked[id] = true
		# The pattern runs on from cell to cell: the last tile of one is next to the first of the other.
		for y in int(r.h):
			for x in int(r.w):
				for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					var a: Variant = tiles.get("%d %d %d" % [int(r.level), int(r.x) + x, int(r.y) + y])
					var b: Variant = tiles.get("%d %d %d" % [int(r.level), int(r.x) + x + d.x, int(r.y) + y + d.y])
					if x + d.x < int(r.w) and y + d.y < int(r.h) and a != null and b != null and (a as Vector3i).z > 0 and (b as Vector3i).z > 0:
						jumps += int(not is_equal_approx(_tile_id(a, Vector2(d)).distance_to(_tile_id(b, -Vector2(d))), 1.0))
		for id: Vector2 in marked:
			_ceil.marked += 1
			_ceil.beside += int(marked.has(id + Vector2(1, 0)) or marked.has(id - Vector2(1, 0)) or marked.has(id + Vector2(0, 1)) or marked.has(id - Vector2(0, 1)))
		if sh.syms.size() > 1:
			continue
		if not first.has(sh.key):
			first[sh.key] = got
		unlike += int(str(first[sh.key]) != str(got) and not _same(first[sh.key], got))
	t.eq(unlike, 0, name + ": rooms of one shape have the same ceiling")
	t.eq(jumps, 0, name + ": a room's ceiling is one pattern, not one a cell")
	# Halls: turned end for end, the same tiles.
	var odd := 0
	for st: Dictionary in AnnexDress.bare_stretches(v):
		var n := int(st.cells)
		var dir: Vector2i = st.dir
		var whole := true
		for e: Vector2i in [st.from - dir, st.from + dir * n]:
			var q: Vector2i = e
			whole = whole and not (lv.kind(st.level, q.x, q.y) == "corridor" and _edge(lv, st.level, q, Vector2i(dir.y, dir.x)) != "open" and _edge(lv, st.level, q, -Vector2i(dir.y, dir.x)) != "open")
		if not whole:
			continue
		for i in n:
			var a: Vector2i = st.from + dir * i
			var b: Vector2i = st.from + dir * (n - 1 - i)
			var ca: Vector3i = tiles["%d %d %d" % [st.level, a.x, a.y]]
			var cb: Vector3i = tiles["%d %d %d" % [st.level, b.x, b.y]]
			odd += int((ca.z == 0) != (cb.z == 0))
			if ca.z > 0 and cb.z > 0:
				for k in 9:
					var td := Vector2(k % 3 - 1, k / 3 - 1)
					odd += int(_tile_id(ca, td) != _tile_id(cb, -td))
	t.eq(odd, 0, name + ": a hall's ceiling is the same from either end")

static func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k: String in a:
		if not b.has(k) or a[k] != b[k]:
			return false
	return true

## The mean colour (linear) of a picture between two heights, 0 its top.
static func _mean(img: Image, top: float, foot: float) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for y in range(int(img.get_height() * top), int(img.get_height() * foot)):
		for x in img.get_width():
			var c := img.get_pixel(x, y).srgb_to_linear()
			sum += Vector3(c.r, c.g, c.b)
			n += 1
	return sum / n

## A doorway of the deep Annex is told from the wall as on floor 3: the paper beside its frame is whole (above, floor by
## floor), the frame's own paint does not wear, and an opened joint of the paper, 12 m off in the game's picture of 270
## lines, is at most half as strong a line as a frame is. The paint flaked under the rail likewise.
func test_a_doorway_stands_out_as_it_did(t: T) -> void:
	var img := AV.wall_tex().get_image()
	if img.is_compressed():
		img.decompress()
	var grey := Vector3(0.2126, 0.7152, 0.0722)
	var lv := _built(_plan("wear-0", 17))
	var v: AV = lv.get_meta(&"annex")
	var wall := _mean(img, 0.15, 0.55).dot(grey) * float(v.mat_wall.get_shader_parameter("self_light"))
	var frame := Vector3(AV.FRAME_TRIM.r, AV.FRAME_TRIM.g, AV.FRAME_TRIM.b).dot(grey) * float(v.mat_props.get_shader_parameter("self_light"))
	t.eq(v.mat_props.get_shader_parameter("wear_part"), 4, "the frames' paint is the part the shader never wears")
	var self_light: Variant = v.mat_wall.get_shader_parameter("self_light")
	lv.free()
	var code := (load("res://client/annex_shade.gdshader") as Shader).code
	t.check(code.contains("if (wear > 0.0 && wear_part > 0 && wear_part < 4) {"), "and it does not")
	t.check(code.contains("* step(0.5, abs(td.x) + abs(td.y));"), "a cell's middle tile, a trapdoor's to change, is never soaked or gone")
	var stands := absf(1.0 - frame / wall)
	var dot := 12.0 * 2.0 * tan(deg_to_rad(35.0)) / 270.0
	var half := float(code.get_slice("const float SEAM_HALF = ", 1).get_slice(";", 0))
	var dark := _pair("SEAM_DARK")
	var share := _pair("SEAM_SHARE")
	for k in 2:
		var line := dark[k] * minf(1.0, 2.0 * half / dot)
		t.check(line <= 0.5 * stands, "visit %d: an open joint 12 m off is %.3f darker than the wall, a frame %.3f" % [k + 2, line, stands])
	t.check(share.x > 0.1 and share.x <= 0.25 and share.y > share.x and share.y <= 0.45, "most joints stay shut (%.2f and %.2f open)" % [share.x, share.y])
	# Under the rail, where a door's posts are plainest: what has flaked is much nearer the paint than a post is.
	var paint := _mean(img, 0.75, 0.93).dot(grey) * float(self_light)
	var rgb := code.get_slice("const vec3 PLASTER = vec3(", 1).get_slice(")", 0).split(",")
	var flake := Vector3(float(rgb[0]), float(rgb[1]), float(rgb[2])).dot(grey) * float(code.get_slice("const float FLAKE = ", 1).get_slice(";", 0)) * float(self_light)
	var post := absf(1.0 - frame / paint)
	t.check(flake > 0.0 and absf(1.0 - flake / paint) <= 0.5 * post, "a flake differs from the paint by %.3f, a post by %.3f" % [absf(1.0 - flake / paint), post])
	t.note("a post differs from the paint under the rail by %.3f, a flake by %.3f" % [post, absf(1.0 - flake / paint)])
	t.note("a frame differs from the wall by %.3f, an open joint by %.3f and %.3f" % [stands, dark.x * minf(1.0, 2.0 * half / dot), dark.y * minf(1.0, 2.0 * half / dot)])

# --- the same on every screen, and what it costs ----------------------------------------------------------------------

func test_every_screen_draws_the_same_ruin(t: T) -> void:
	for depth in DEEP:
		for i in (1 if t.quick else (60 if t.full else 6)):
			var fp: Variant = _plan("wear-%d" % i, depth)
			var one := _built(fp)
			var two := _built(_plan("wear-%d" % i, depth))
			t.check(str(_records(one)) == str(_records(two)), "wear-%d/%d: the same things in the same places" % [i, depth])
			t.check(_picture(one) == _picture(two), "wear-%d/%d: the same meshes" % [i, depth])
			var a := Wear.worn_materials(one)
			var b := Wear.worn_materials(two)
			for k in a.size():
				t.check(a[k].get_shader_parameter("wear") == float(Wear.step(one.plan)) and a[k].get_shader_parameter("wear_at") == b[k].get_shader_parameter("wear_at"), "wear-%d/%d: surface %d is told the same" % [i, depth, k])
			one.free()
			two.free()

func test_it_costs_little(t: T) -> void:
	var most := 0.0
	var draws := 0
	var room := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - LP.HEADROOM
	for depth in DEEP:
		# wear-3/8 has a wall that meets too many lamps when it is not cut; wear-7/17 asks for many a mesh of its own.
		for i: int in ([3 if depth == 8 else (7 if depth == 17 else 0)] if t.quick else range(60 if t.full else 10)):
			var fp: Variant = _plan("wear-%d" % i, depth)
			var on := _built(fp)
			var bare := _built(fp, true)
			var a := _cost(on)
			var b := _cost(bare)
			var share := float(a.x - b.x) / b.x
			most = maxf(most, share)
			draws = maxi(draws, a.y - b.y)
			t.check(share <= 0.03, "wear-%d/%d: %.2f %% more triangles" % [i, depth, share * 100.0])
			t.check(a.y - b.y <= 8, "wear-%d/%d: %d more draws" % [i, depth, a.y - b.y])
			var w := LP.worst(on)
			t.check(int(w.met) <= room, "wear-%d/%d: every surface meets at most %d lamps of a kind (%d %s)" % [i, depth, room, w.met, w.what])
			t.eq(on.main_lights.size(), bare.main_lights.size(), "wear-%d/%d: no light more or less" % [i, depth])
			t.eq(on.find_children("*", "CollisionObject3D", true, false).size(), 0, "wear-%d/%d: nothing solid" % [i, depth])
			t.eq(on.find_children("*", "Label3D", true, false).size(), bare.find_children("*", "Label3D", true, false).size(), "wear-%d/%d: no words" % [i, depth])
			on.free()
			bare.free()
	t.note("at most %.2f %% more triangles and %d more draws" % [most * 100.0, draws])

func test_the_models_are_small_and_have_no_pictures(t: T) -> void:
	var bytes := 0
	var n := 0
	for f in DirAccess.get_files_at("res://assets/props/wear"):
		if not f.ends_with(".glb"):
			continue
		n += 1
		bytes += FileAccess.get_file_as_bytes("res://assets/props/wear/" + f).size()
		var m := Wear.model(f.get_basename())
		t.check((m.i as PackedInt32Array).size() / 3 in range(100, 601), "%s: %d triangles" % [f, (m.i as PackedInt32Array).size() / 3])
		t.eq((m.c as PackedColorArray).size(), (m.v as PackedVector3Array).size(), f + ": every corner has its paint")
		var root := (load("res://assets/props/wear/" + f) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			t.eq(mi.mesh.get_surface_count(), 1, f + ": one mesh")
			t.check((mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture == null, f + ": no picture")
		root.free()
	t.eq(n, 15, "fifteen models")
	t.check(bytes <= 400 * 1024, "%d KB of models" % (bytes / 1024))

## A broken thing under the Clinic's ceiling is told from it, near the lift and far from it. What hangs has no lamp on its
## underside: it and the ceiling are seen by the light of their own that surface.gdshader gives them, worked out here as
## it is there. In the middle of the walk, where the ceiling turns from white to black, its paint turns the other way.
func test_a_broken_thing_is_told_from_what_is_behind_it(t: T) -> void:
	var grey := Vector3(0.2126, 0.7152, 0.0722)
	var lv := _built(_plan("wear-0", 15))
	var mat := lv.mat_ceiling
	var img := (mat.get_shader_parameter("albedo_tex") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var bare := _mean(img, 0.0, 1.0).dot(grey)
	var own := float(mat.get_shader_parameter("self_dirt"))
	var white := float(mat.get_shader_parameter("whiten"))
	lv.free()
	var code := (load("res://client/surface.gdshader") as Shader).code
	t.check(code.contains("piece = 0.3;") and code.contains("t = COLOR.a / 0.45;") and code.contains("EMISSION = c * self_light * max(1.0 - dirt * self_dirt, piece);"), "the shader lights them as reckoned here")
	var least := 99.0
	for kind: String in ["cable_loop", "light_hang", "pipe_burst", "panel_hang"]:
		for corr: float in [0.05, 0.2, 0.35, 0.7, 0.8, 1.0]:
			var dirt := smoothstep(0.2, 0.85, corr)
			var behind := lerpf(bare, 0.9 * (0.82 + 0.18 * bare / 0.6), white * (1.0 - smoothstep(0.1, 0.7, corr)))
			behind *= lerpf(1.0, Vector3(0.74, 0.70, 0.52).dot(grey), dirt) * (1.0 - dirt * own)
			# As it is put into the mesh: its paint, its grime in the alpha.
			var paint := Wear._painted(kind, Wear.tone(kind, false, corr), minf(corr, Wear.GRIME_MOST) * 0.45)
			var sum := 0.0
			for c in paint:
				sum += Vector3(c.r, c.g, c.b).dot(grey)
			var shown := smoothstep(0.2, 0.85, paint[0].a / 0.45)
			t.check(1.0 - shown * own >= 0.5, "%s at corruption %.2f keeps half of the light it has of its own (%.2f)" % [kind, corr, 1.0 - shown * own])
			var piece := sum / paint.size() * lerpf(1.0, Vector3(0.80, 0.74, 0.58).dot(grey), shown) * maxf(1.0 - shown * own, 0.3)
			var apart := maxf(piece / behind, behind / piece)
			least = minf(least, apart)
			t.check(apart >= 2.5, "%s at corruption %.2f: %.3f before %.3f, %.1f times" % [kind, corr, piece, behind, apart])
	t.note("at the least %.1f times as light or as dark as the ceiling behind it" % least)

# --- sight ----------------------------------------------------------------------------------------------------------

## The Clinic's own check of its dressing (tests/test_clinic_dress.gd), asked about the broken things on and over its walls.
func test_no_line_of_sight_is_cut(t: T) -> void:
	for depth: int in ([15] if t.quick else [8, 15, 16]):
		for i: int in ([5] if t.quick else range(6)):
			var fp: Variant = _plan("wear-%d" % i, depth)
			var lv := _built(fp)
			var as_dressing: Array[Dictionary] = []
			for r: Dictionary in _records(lv):
				if str(r.kind) in FOOT:
					continue   # under a hand's breadth high, at a wall's foot
				var wall: bool = str(r.kind) in WALL
				var n := (r.xf as Transform3D).basis.z.normalized() if wall else Vector3.ZERO
				as_dressing.append({"piece": as_dressing.size(), "kind": r.kind, "level": r.level, "aabb": r.aabb, "high": not wall, "on": -1, "n": n, "face": (r.xf as Transform3D).origin, "cell": r.cell})
			lv.set_meta(&"dressing", as_dressing)
			var got := CD.sight_faults(lv, fp, t.quick)
			t.check((got.faults as PackedStringArray).is_empty(), "wear-%d/%d: %d lines cut, such as %s" % [i, depth, got.faults.size(), "; ".join((got.faults as PackedStringArray).slice(0, 2))])
			t.check(int(got.tried) > 500, "wear-%d/%d: %d lines tried" % [i, depth, got.tried])
			lv.free()

# --- the dangers ------------------------------------------------------------------------------------------------------

## A deep floor as the host makes it, with every danger of that floor on: [plan, "dangers" block].
static func _with_dangers(sd: String, depth: int) -> Array:
	var place := &"annex" if depth in [10, 17] else &"clinic"
	var deck: Array[StringName] = [place]
	var r := HostRules.new(false, depth, deck, false, false, true)
	r.dangers = Dangers.resolve(["trapdoor", "grabber", "failing_lights", "lens_lock"] if place == &"clinic" else ["trapdoor", "grabber", "badge_doors", "breakers"])
	r.lamp = true   # the lens lock's paint is read by a carried lamp
	var s := r.prepare(Run.create_run(sd, ["a", "b"], deck))
	for _i in 2:
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			ins.append(Run.PlayerInput.make(p.id, Move.body_at_cell(s.plan, s.plan.landing), 1.65, 0.0, 0.0, 90.0, 70.0))
		s = r.step(s, ins, 0.05).state
	return [s.plan, Dangers.block(s)]

## Once the screen has the dangers' records, nothing broken is drawn on a danger's cell (nor, under a trapdoor, on the
## ceiling below it), and the surfaces round a trapdoor are calm on both storeys. As the shader does it: by the numbers the
## materials were given.
func test_a_danger_is_never_dressed_over(t: T) -> void:
	# Two dangers on one floor, the calm one last on the wire: it is still first in the shaders' list.
	for annex: bool in [true, false]:
		var both := Wear.danger_boxes(annex, {"r": [{"kind": "grabber", "level": 1, "x": 9.0, "z": 9.0, "n": []}, {"kind": "trapdoor", "level": 1, "x": 31.0, "z": 31.0, "n": []}]})
		var order := both.map(func(b: Dictionary) -> bool: return b.calm)
		t.check(order.size() >= 3 and order.count(true) == 2 and order[0] and order[1], "a trapdoor's two boxes come first: %s" % str(order))
	var kinds := {}
	var hid := 0
	for depth: int in [8, 10, 15, 17]:
		for i in (3 if t.quick else 20):
			var made := _with_dangers("wear-%d" % i, depth)
			var block: Variant = made[1]
			if block == null:
				continue
			var lv := _built(made[0])
			var name := "%s wear-%d/%d" % [made[0].place, i, depth]
			t.check(Wear.step(lv.plan) > 0, name + ": a worn floor")
			Wear.keep_clear(lv, block)
			var mats := Wear.worn_materials(lv)
			var rects: PackedVector4Array = mats[0].get_shader_parameter("wear_clear")
			var storeys: PackedFloat32Array = mats[0].get_shader_parameter("wear_storey")
			t.check(rects.size() == Wear.ZONES and storeys.size() == Wear.ZONES, name + ": the shaders' boxes are full length")
			for m in mats:
				t.check(m.get_shader_parameter("wear_clear") == rects and m.get_shader_parameter("wear_storey") == storeys, name + ": every surface is told")
			var plain := false
			for s in storeys:
				t.check(s < 10.0 or not plain, name + ": the calm boxes come first (the shader stops at the first other)")
				plain = plain or s < 10.0
			for r: Dictionary in (block as Dictionary).get("r", []):
				kinds[r.kind] = true
				var at := Vector2(float(r.x), float(r.z))
				var tells: Array = [[int(r.level), Rect2(at - Vector2(1, 1), Vector2(2, 2))]]
				if str(r.kind) == "trapdoor":
					tells.append([0, Rect2(at - Vector2(1, 1), Vector2(2, 2))])
				if str(r.kind) == "failing_lights":
					var half := Vector2(float(r.n[0]), float(r.n[1])) * 0.5
					if absf(sin(float(r.yaw))) > 0.5:
						half = Vector2(half.y, half.x)
					tells = [[int(r.level), Rect2(at - half, half * 2.0)]]
				if str(r.kind) == "lens_lock":
					tells = [[int(r.level), Rect2(at - Vector2(0.3, 0.3), Vector2(0.6, 0.6))]]
				for tell: Array in tells:
					for rec: Dictionary in _records(lv):
						if int(rec.level) != int(tell[0]) or not (tell[1] as Rect2).intersects(_flat(rec.aabb)):
							continue
						var c := (rec.aabb as AABB).get_center()
						var gone := false
						for k in rects.size():
							var b := rects[k]
							gone = gone or (b.z > b.x and c.x > b.x and c.x < b.z and c.z > b.y and c.z < b.w and int(storeys[k]) % 10 == int(rec.level))
						hid += int(gone)
						t.check(gone, "%s: a %s is drawn on the %s" % [name, rec.kind, r.kind])
					if str(r.kind) == "trapdoor":
						var calm := false
						for k in rects.size():
							calm = calm or (storeys[k] == 10.0 + float(tell[0]) and rects[k].x <= at.x - 1.0 and rects[k].z >= at.x + 1.0 and rects[k].y <= at.y - 1.0 and rects[k].w >= at.y + 1.0)
						t.check(calm, name + ": the surfaces round the trapdoor are calm on storey %d" % tell[0])
			lv.free()
	t.check(kinds.size() >= (4 if t.quick else 6), "the dangers met: %s" % str(kinds.keys()))
	t.check(hid > 0 or t.quick, "some thing had to give way (%d)" % hid)
	t.note("%d things gave way" % hid)

# --- met on the way ---------------------------------------------------------------------------------------------------

## The walk from the lift to the farthest room by the shortest way: its cells in order.
static func _way(fp: Variant) -> Array[Vector3i]:
	var plan := fp as Floor.FloorPlan
	var dist := Floor.distances_from(plan, plan.landing)
	var far: Floor.Pos = null
	var most := -1
	for r in plan.rooms:
		for y in range(r.y, r.y + r.h):
			for x in range(r.x, r.x + r.w):
				var q := Floor.Pos.make(r.level, x, y)
				if dist[Floor.pos_index(plan, q)] > most:
					most = dist[Floor.pos_index(plan, q)]
					far = q
	var out: Array[Vector3i] = [Vector3i(far.x, far.y, far.level)]
	while most > 0:
		for q in Floor.neighbours(plan, far):
			if dist[Floor.pos_index(plan, q)] == most - 1:
				far = q
				break
		most -= 1
		out.push_front(Vector3i(far.x, far.y, far.level))
	return out

## The broken things somebody walking that way has before them: nearer than MEET metres, no further than 45 degrees off the
## way they are going, nothing between. {met, minutes, cells}
const MEET := 6.0
## Walking pace, metres a second.
const PACE := 3.0
static func _met(lv: Level, fp: Variant) -> Dictionary:
	var way := _way(fp)
	var recs := _records(lv)
	var met := {}
	for i in way.size():
		var c := way[i]
		var ahead := way[mini(i + 2, way.size() - 1)]
		var go := Vector2(ahead.x - c.x, ahead.y - c.y).normalized()
		for part in 2:
			var eye := Vector3((c.x + 0.5) * S, c.z * LH + 1.65, (c.y + 0.5) * S) + Vector3(go.x, 0, go.y) * part
			for k in recs.size():
				if met.has(k) or int(recs[k].level) != c.z:
					continue
				var at := (recs[k].aabb as AABB).get_center()
				var to := Vector2(at.x - eye.x, at.z - eye.z)
				if to.length() > MEET or to.normalized().dot(go) < 0.707:
					continue
				var seen := at.lerp(eye, 0.06)
				if Sight.has_line_of_sight(fp, Sight.Point3.make(eye.x, eye.y, eye.z, c.z), Sight.Point3.make(seen.x, clampf(seen.y, c.z * LH + 0.05, c.z * LH + LH - 0.1), seen.z, c.z)):
					met[k] = str(recs[k].kind)
	return {"met": met.values(), "minutes": (way.size() - 1) * S / PACE / 60.0, "cells": way.size()}
