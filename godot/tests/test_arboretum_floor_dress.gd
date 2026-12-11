# DR5: the hall round the Arboretum dressed (client/arboretum_floor_dress.gd): the roof frame under the painted sky,
# sprinkler mains, wall columns with a ring beam, the pavilion's gutter and downpipes. Over several gardens as the game
# makes them (the dense garden of sim/places.gd), drawn as a client draws them:
#   1. nothing added can be reached or stands in the garden: every vertex is overhead (over every tree and the roost's
#      circling birds), or over a cell nobody walks (the hedge ring, the hall's edge, never the car), or within the
#      furniture rule's reach of the pavilion's walls; no collision, light, occluder or particles; every other mesh of
#      the floor and every surface exactly as without it;
#   2. it gives no light and nothing is pale: one plain lit material (no emission, no texture, not unshaded), every
#      colour dark;
#   3. placed snares and roosts (the host's own rules) never have a piece near them, and the birds never reach one;
#   4. the frame follows the painted sky's own seams (read from the sky's texture);
#   5. the same seed draws the same twice;
#   6. a stated budget of meshes and triangles;
#   7. the roof frame is the same size both ways (no compass overhead); nothing in the pavilion's doorway or lobby; the
#      lowest piece overhead is over the tallest thing drawn in the garden.
extends RefCounted

const T = preload("res://tests/t.gd")
const FD = preload("res://client/arboretum_floor_dress.gd")
const ArbView = preload("res://client/arboretum_view.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Places = preload("res://sim/places.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Dangers = preload("res://sim/dangers.gd")
const RoostView = preload("res://client/dangers/roost_view.gd")
const SnareTests = preload("res://tests/test_danger_snare.gd")

const S := 2.0
## The furniture rule's reach (client/arboretum_dress.gd REACH): how far a drawn piece may stand off a solid.
const REACH := 0.15
## The pavilion's wall thickness and height (client/arboretum_view.gd _pavilion).
const WALL_T := 0.16
const WALL_H := 3.0
## Over the roost's circling birds: their flying ceiling and the height of a bird's body over its middle.
const BIRD := 0.3
## A low piece (not overhead) is "near" a danger within this many metres of its record.
const DANGER_NEAR := 4.0
## Budget: meshes this file adds and the triangles in all.
const MESH_BUDGET := 24
const TRI_BUDGET := 30000
## Darkest-only: no vertex colour brighter than this (luminance).
const DARK_MAX := 0.15

const SEEDS: Array[String] = ["dr5-a", "dr5-b", "alpha", "perf1"]
const QUICK_SEEDS: Array[String] = ["dr5-a", "perf1"]

static func _plan(sd: String) -> Floor.FloorPlan:
	var fp := Places.generate(sd, 5, Places.FULL, true)
	if fp == null or fp.place != Places.ARBORETUM:
		fp = Arboretum.generate_arboretum(sd, 5)
	return fp

static func _built(fp: Floor.FloorPlan) -> Level:
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

static func _view(lv: Level) -> Node3D:
	return lv.get_meta(&"arboretum") as Node3D

static func _mine(lv: Level) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in _view(lv).get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_adr5"):
			out.append(c)
	return out

static func _verts(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return out
	for p: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		out.append(mi.transform * p)
	return out

static func _colors(mi: MeshInstance3D) -> PackedColorArray:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return PackedColorArray()
	return mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]

static func _tris(mi: MeshInstance3D) -> int:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return 0
	var a: Array = mi.mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	return (idx.size() if not idx.is_empty() else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3

static func _count_class(n: Node, cls: String) -> int:
	var k := 1 if n.is_class(cls) else 0
	for c in n.get_children():
		k += _count_class(c, cls)
	return k

## Every mesh on the level but this file's, by path and vertices (unnamed nodes by their parent and order).
static func _others(lv: Level) -> String:
	var parts: Array[String] = []
	var stack: Array[Node] = [lv]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var i := 0
		for c in n.get_children():
			stack.append(c)
			if c is MeshInstance3D and not String(c.name).ends_with("_adr5"):
				var nm := "%s#%d" % [n.name, i] if String(c.name).begins_with("@") else String(c.name)
				var mi := c as MeshInstance3D
				parts.append("%s:%s:%s" % [nm, str(_verts(mi)).md5_text(), str(mi.transform)])
			i += 1
	parts.sort()
	return "|".join(parts)

static func _surfaces(lv: Level) -> String:
	var v := _view(lv)
	var out := PackedStringArray()
	for y in Arboretum.H:
		for x in Arboretum.W:
			out.append(str(v.call(&"surface_at", (x + 0.5) * S, (y + 0.5) * S)))
	return ",".join(out)

static func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

## The pavilion's outer walls (m): x from, x to, z from (back), z to (front face), as client/arboretum_view.gd draws it.
static func _pavilion(fp: Floor.FloorPlan) -> Rect2:
	var x0 := (fp.landing.x - 1) * S - WALL_T * 0.5
	var x1 := (fp.landing.x + 2) * S + WALL_T * 0.5
	var z0 := Arboretum.Y0 * S - WALL_T * 0.5
	var z1 := (Arboretum.Y0 + 2) * S + WALL_T * 0.5
	return Rect2(x0, z0, x1 - x0, z1 - z0)

## Where a vertex is: "overhead", "pavilion", "edge" (over a cell nobody walks), or why it is wrong.
static func _where(fp: Floor.FloorPlan, p: Vector3) -> String:
	if p.y >= FD.OVERHEAD_MIN - 0.001:
		return "overhead" if p.y <= FD.SKY_H + 0.001 else "above the sky"
	if p.y < -0.001:
		return "under the ground"
	var pav := _pavilion(fp).grow(REACH + 0.001)
	if pav.has_point(Vector2(p.x, p.z)) and p.y <= WALL_H:
		return "pavilion"
	var cx := floori(p.x / S)
	var cz := floori(p.z / S)
	var lift_x := (fp.landing.x + 0.5) * S
	if cz < Arboretum.Y0 and absf(p.x - lift_x) < 4.0:
		return "beside the car"
	if cx < 0 or cz < 0 or cx >= Arboretum.W or cz >= Arboretum.H or Floor.cell_at(fp, 0, cx, cz) == Floor.VOID:
		return "edge"
	return "low over open ground"

## How far a point stands out from the nearest of the hall's four painted walls (m).
static func _wall_gap(p: Vector3) -> float:
	var hd := FD.hall()
	return minf(minf(p.x - float(hd["x0"]), float(hd["x1"]) - p.x), minf(p.z - float(hd["z0"]), float(hd["z1"]) - p.z))

# --- 1 ----------------------------------------------------------------------------------------------------------------

func test_nothing_added_can_be_reached_or_stands_in_the_garden(t: T) -> void:
	var bad: Array[String] = []
	var kinds := {}
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var fp := _plan(sd)
		var on := _built(fp)
		FD.enabled = false
		var off := _built(fp)
		FD.enabled = true
		t.check(_mine(off).is_empty() and not _mine(on).is_empty(), "%s: drawn only when on" % sd)
		for cls: String in ["CollisionObject3D", "CollisionShape3D", "Light3D", "OccluderInstance3D", "GPUParticles3D", "CPUParticles3D"]:
			t.eq(_count_class(on, cls), _count_class(off, cls), "%s: no %s added" % [sd, cls])
		t.eq(_others(on), _others(off), "%s: every other mesh of the floor is drawn as without it" % sd)
		t.eq(_surfaces(on), _surfaces(off), "%s: every surface reads as without it" % sd)
		for mi in _mine(on):
			for p: Vector3 in _verts(mi):
				var w := _where(fp, p)
				kinds[w] = int(kinds.get(w, 0)) + 1
				if not w in ["overhead", "pavilion", "edge"]:
					bad.append("%s: a vertex %s at %s" % [sd, w, p])
		on.free()
		off.free()
	t.check(int(kinds.get("overhead", 0)) > 5000 and int(kinds.get("pavilion", 0)) > 50 and int(kinds.get("edge", 0)) > 100,
		"vertices of every kind were checked: %s" % str(kinds))
	t.check(bad.is_empty(), "every vertex is overhead, at the hall's edge or on the pavilion's walls (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])

# --- 2 ----------------------------------------------------------------------------------------------------------------

func test_one_plain_lit_material_and_nothing_pale(t: T) -> void:
	var lv := _built(_plan("dr5-a"))
	var mats := {}
	var bright := 0
	var seen := 0
	for mi in _mine(lv):
		mats[mi.material_override] = true
		for c: Color in _colors(mi):
			seen += 1
			if _lum(c) > DARK_MAX:
				bright += 1
	t.check(mats.size() == 1, "every added mesh wears one material (%d)" % mats.size())
	var m: Variant = mats.keys()[0] if mats.size() > 0 else null
	t.check(m is StandardMaterial3D, "the material is a plain lit StandardMaterial3D")
	if m is StandardMaterial3D:
		var sm := m as StandardMaterial3D
		t.check(not sm.emission_enabled and sm.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and sm.albedo_texture == null,
			"it gives no light of its own: no emission, not unshaded, no texture")
		t.check(_lum(sm.albedo_color) <= 1.0 and sm.vertex_color_use_as_albedo, "its colour is the vertices' own")
	t.check(seen > 1000 and bright == 0, "every colour is dark (%d of %d brighter than %.2f)" % [bright, seen, DARK_MAX])
	# The blackout: every light of the floor goes out and the sky's glow with it, so a lit material shows nothing.
	_view(lv).call(&"_apply", 0.0)
	var lit := 0
	for l: Light3D in lv.main_lights:
		if l.visible and l.light_energy > 0.0:
			lit += 1
	var glowing := 0
	for gl: Array in _view(lv).get(&"_glows"):
		if float(gl[2]) == 0.0 and float((gl[0] as ShaderMaterial).get_shader_parameter("energy")) > 0.0:
			glowing += 1
	t.check(lit == 0 and glowing == 0, "in the blackout nothing lights the pieces (%d lights, %d glows still on)" % [lit, glowing])
	lv.free()

# --- 3 ----------------------------------------------------------------------------------------------------------------

func test_placed_snares_and_roosts_never_meet_a_piece(t: T) -> void:
	var low_ceiling := RoostView.FLY_CEILING + BIRD
	var counts := {&"snare": 0, &"roost": 0}
	var bad: Array[String] = []
	var lowest := INF
	for i in (12 if t.quick else 60):
		var g := SnareTests._deep_both("dr5-danger-%d" % i, true)
		if g.is_empty():
			continue
		var recs: Array = (g[0].dangers as Dangers.DangerFloor).records
		if recs.is_empty():
			continue
		var lv := _built(g[1])
		var low: Array[Vector3] = []
		for mi in _mine(lv):
			for p: Vector3 in _verts(mi):
				if p.y < FD.OVERHEAD_MIN - 0.001:
					low.append(p)
				else:
					lowest = minf(lowest, p.y)
		for r: Dictionary in recs:
			var k := StringName(r["kind"])
			if not counts.has(k):
				continue
			counts[k] = int(counts[k]) + 1
			var at := Vector2(float(r["x"]), float(r["z"]))
			for p in low:
				# A roost often stands by the hall's edge, its birds circling over the hedge and against the painted wall;
				# a column flush with that wall stands where the wall already is, so it meets nothing the wall does not.
				# Nothing else low may be near a roost, and nothing low at all near a snare.
				if k == &"roost" and _wall_gap(p) <= FD.COL_D + 0.02:
					continue
				if Vector2(p.x, p.z).distance_to(at) < DANGER_NEAR:
					bad.append("floor %d: a piece %.1f m from a %s" % [i, Vector2(p.x, p.z).distance_to(at), k])
					break
		lv.free()
	t.check(int(counts[&"snare"]) > 3 and int(counts[&"roost"]) > 1, "placed dangers were checked: %s" % str(counts))
	t.check(bad.is_empty(), "no piece below the birds stands near a placed danger (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])
	t.check(lowest > low_ceiling, "everything overhead is over the circling birds (lowest %.2f m, birds under %.2f m)" % [lowest, low_ceiling])

## The world box of every triangle under `n` that is not this file's (meshes nested in the view read through their
## parents' transforms; the level is not in a tree here).
static func _other_points(n: Node, xf: Transform3D, out: PackedVector3Array, names: PackedStringArray) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		if c is MeshInstance3D and not String(c.name).ends_with("_adr5"):
			var mi := c as MeshInstance3D
			if mi.mesh != null:
				for si in mi.mesh.get_surface_count():
					for p: Vector3 in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
						out.append(cx * p)
						names.append(String(c.name))
		_other_points(c, cx, out, names)

## The pavilion's doorway and lobby are left clear: no triangle of this file reaches into the front door's opening (its
## width and height, through the wall and half a metre out in front, where the crew steps out) or into the room inside
## the walls. And the lowest piece overhead is over the tallest thing drawn in the garden (trees and all), measured here
## from the drawn vertices, not from this file's numbers.
func test_the_doorway_and_lobby_are_clear_and_overhead_is_over_every_tree(t: T) -> void:
	var bad: Array[String] = []
	var tri_seen := 0
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var fp := _plan(sd)
		var lv := _built(fp)
		var x0 := (fp.landing.x - 1) * S
		var x1 := (fp.landing.x + 2) * S
		var z0 := Arboretum.Y0 * S
		var z1 := (Arboretum.Y0 + 2) * S
		var mid := (fp.landing.x + 0.5) * S
		var door := AABB(Vector3(mid - ArbView.DOOR_W * 0.5, 0.0, z1 - WALL_T * 0.5), Vector3(ArbView.DOOR_W, ArbView.DOOR_H, WALL_T + 0.5))
		var lobby := AABB(Vector3(x0 + WALL_T * 0.5, 0.0, z0 + WALL_T * 0.5), Vector3(x1 - x0 - WALL_T, WALL_H, z1 - z0 - WALL_T))
		for mi in _mine(lv):
			var tr := _triangles(mi)
			for k in range(0, tr.size(), 3):
				var box := AABB(tr[k], Vector3.ZERO).expand(tr[k + 1]).expand(tr[k + 2])
				tri_seen += 1
				for z: Array in [["the doorway", door], ["the lobby", lobby]]:
					var zb: AABB = (z[1] as AABB).grow(-0.001)
					if box.intersects(zb) or zb.encloses(box):
						bad.append("%s: a triangle in %s at %s" % [sd, z[0], box.get_center()])
		# The tallest thing in the garden: every other vertex under the sky, over a metre in from the painted walls.
		var pts := PackedVector3Array()
		var names := PackedStringArray()
		_other_points(lv, Transform3D.IDENTITY, pts, names)
		var tallest := 0.0
		var what := ""
		for i in pts.size():
			var p := pts[i]
			if p.y < FD.SKY_H - 0.05 and _wall_gap(p) > 1.0 and p.y > tallest:
				tallest = p.y
				what = names[i]
		var lowest := INF
		for mi in _mine(lv):
			for p: Vector3 in _verts(mi):
				# Over the garden: higher than the pavilion, over a metre in from the painted walls (not a column).
				if p.y > WALL_H + 0.5 and _wall_gap(p) > 1.0:
					lowest = minf(lowest, p.y)
		t.note("%s: lowest overhead %.2f m, tallest in the garden %.2f m (%s)" % [sd, lowest, tallest, what])
		t.check(tallest > 6.0 and lowest - tallest > 0.3,
			"%s: the lowest piece overhead (%.2f m) is over the tallest thing in the garden (%.2f m, %s)" % [sd, lowest, tallest, what])
		lv.free()
	t.check(tri_seen > 1000, "triangles checked: %d" % tri_seen)
	t.check(bad.is_empty(), "nothing in the pavilion's doorway or lobby (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])

# --- 4 ----------------------------------------------------------------------------------------------------------------

func test_the_frame_follows_the_painted_seams(t: T) -> void:
	var img: Image = ArbView._sky_tex().get_image()
	var n := img.get_width()
	var seam_px: Array[int] = []
	for x in range(1, n):
		var c := img.get_pixel(x, 5)
		if _lum(c) < 0.05:
			seam_px.append(x)
	t.check(seam_px.size() == FD.PANELS - 1, "the sky texture has %d inner seams (%s)" % [seam_px.size(), str(seam_px)])
	var lv := _built(_plan("dr5-a"))
	var w := Arboretum.W * S
	var beams: Array[float] = []
	var cross: Array[float] = []
	for r: Dictionary in lv.get_meta(&"arboretum_dr5", []):
		if r["kind"] == "beam":
			beams.append(float(r["x"]))
		elif r["kind"] == "cross":
			cross.append(float(r["z"]))
	var off: Array[String] = []
	for list: Array in [beams, cross]:
		for i in list.size():
			var want := w * float(seam_px[i]) / n if i < seam_px.size() else -1.0
			if absf(list[i] - want) > w / n:
				off.append("%.2f (seam at %.2f)" % [list[i], want])
	t.check(beams.size() == seam_px.size() and cross.size() == seam_px.size(), "one main and one cross beam a seam (%d, %d)" % [beams.size(), cross.size()])
	t.check(off.is_empty(), "every beam is under its seam, within a texel (%s)" % ", ".join(off))
	lv.free()

## Every triangle of a mesh, three world points each (the index read through when the mesh has one).
static func _triangles(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return out
	var a: Array = mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for p in vs:
			out.append(mi.transform * p)
	else:
		for k in idx:
			out.append(mi.transform * vs[k])
	return out

## The beams' size under one seam, measured from the drawn triangles: [depth under the sky, bottom flange width].
## `along_x`: a beam under a seam at x = `at` (it runs north-south), else under a seam at z = `at`. Only triangles within
## 0.5 m of the seam, over the sprinkler mains and their rods' feet, whose middle is over a metre from every wall count
## (so the pipes, the heads, the columns and the ring beam are left out).
static func _beam_size(lv: Level, at: float, along_x: bool) -> Vector2:
	var pts: Array[Vector3] = []
	for mi in _mine(lv):
		var tr := _triangles(mi)
		for k in range(0, tr.size(), 3):
			var ok := _wall_gap((tr[k] + tr[k + 1] + tr[k + 2]) / 3.0) > 1.0
			for p: Vector3 in [tr[k], tr[k + 1], tr[k + 2]]:
				if absf((p.x if along_x else p.z) - at) > 0.5 or p.y < FD.PIPE_Y + FD.PIPE_R + 0.05:
					ok = false
			if ok:
				pts.append_array([tr[k], tr[k + 1], tr[k + 2]])
	var low := INF
	for p in pts:
		low = minf(low, p.y)
	var half := 0.0
	for p in pts:
		if p.y < low + 0.001:
			half = maxf(half, absf((p.x if along_x else p.z) - at))
	return Vector2(FD.SKY_H - low, half * 2.0)

## The roof gives no direction: the beams under the north-south seams and those under the east-west seams are the same
## depth and the same flange width, measured from the vertices, so looking up cannot tell the hall's axes apart.
func test_the_roof_frame_is_the_same_both_ways(t: T) -> void:
	var lv := _built(_plan("dr5-a"))
	var hd := FD.hall()
	for i: int in [0, 3]:
		var a := _beam_size(lv, FD.seams(float(hd["w"]))[i], true)
		var b := _beam_size(lv, FD.seams(float(hd["h"]))[i], false)
		t.note("seam %d: north-south %s, east-west %s (depth, flange)" % [i, a, b])
		t.check(a.x > 0.2 and a.y > 0.1, "a north-south beam is measured (depth %.3f, flange %.3f)" % [a.x, a.y])
		t.check(absf(a.x - b.x) < 0.005 and absf(a.y - b.y) < 0.005,
			"the north-south and east-west beams are the same size (depth %.3f against %.3f, flange %.3f against %.3f)" % [a.x, b.x, a.y, b.y])
	lv.free()

# --- 5 ----------------------------------------------------------------------------------------------------------------

func test_the_same_seed_draws_the_same(t: T) -> void:
	var fp := _plan("dr5-b")
	var a := _built(fp)
	var b := _built(_plan("dr5-b"))
	var sa := PackedStringArray()
	var sb := PackedStringArray()
	for mi in _mine(a):
		sa.append("%s:%s" % [mi.name, str(_verts(mi)).md5_text()])
	for mi in _mine(b):
		sb.append("%s:%s" % [mi.name, str(_verts(mi)).md5_text()])
	t.check(not sa.is_empty() and sa == sb, "two screens of one floor draw the same pieces")
	t.eq(str(a.get_meta(&"arboretum_dr5", [])), str(b.get_meta(&"arboretum_dr5", [])), "and the same records")
	a.free()
	b.free()

# --- 6 ----------------------------------------------------------------------------------------------------------------

func test_it_costs_few_meshes_and_triangles(t: T) -> void:
	var worst_m := 0
	var worst_t := 0
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var lv := _built(_plan(sd))
		var mine := _mine(lv)
		var tris := 0
		for mi in mine:
			tris += _tris(mi)
		worst_m = maxi(worst_m, mine.size())
		worst_t = maxi(worst_t, tris)
		lv.free()
	t.check(worst_m <= MESH_BUDGET, "at most %d meshes (%d)" % [MESH_BUDGET, worst_m])
	t.check(worst_t <= TRI_BUDGET, "at most %d triangles (%d)" % [TRI_BUDGET, worst_t])
