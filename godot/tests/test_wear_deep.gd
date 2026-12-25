extends RefCounted
## WEAR4: the Hanging Ward and the Reactor when a crew comes back to them (client/wear_ward.gd, client/wear_station.gd),
## looks only. The first visit is drawn as it always was; the second is worn, the third wrecked, the same on every screen.
## On the Ward only the houses are: no walkway, rope, plank, ladder, stair, rail or deck, nor any body or light, is
## another. Nothing broken stands in a doorway, a window, a stair, before a hide, on the arm's ways, by a lamp, the lift, a
## hanging place or the station, or on a danger's things. The Reactor has no triangle more, and its walls are whole round
## what is read or used there.

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const Layout = preload("res://sim/ward/layout.gd")
const House = preload("res://sim/ward/house.gd")
const Wear = preload("res://client/wear_ward.gd")
const WearStation = preload("res://client/wear_station.gd")
const RoofDress = preload("res://client/ward_floor_dress.gd")
const HomesDress = preload("res://client/ward/homes_dress.gd")
const HidesView = preload("res://client/ward/hides_view.gd")
const Homes = preload("res://sim/ward/homes.gd")
const ArmSearch = preload("res://sim/ward/arm.gd")
const Rules = preload("res://sim/dangers/counterweight.gd")
const RopeTest = preload("res://tests/prop_counterweight.gd")
const DressTest = preload("res://tests/test_ward_floor_dress.gd")
const SkinTest = preload("res://tests/test_ward_skin.gd")
const Station = preload("res://sim/station.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")

## The depths of the two places, first visit to third.
const WARD: Array[int] = [6, 13, 20]
const REACTOR: Array[int] = [7, 14, 21]
const OUTSIDE: Array[String] = ["gutter_hang", "slate_fall", "roof_hole", "brick_gone", "casement_hang", "shutter_hang", "creeper"]
const LOW: Array[String] = ["plaster_heap"]
const UNIFORMS: Array[String] = ["wear", "wear_at", "wear_kind", "wear_calm", "wear_clear"]
const HEADROOM := 4

static func _view(seed_value: int, depth: int) -> View:
	var view := View.new(seed_value, Vector3.ZERO, Layout.to_wire(DressTest._options()))
	view.own_hud = false
	view.own_camera = false
	view.own_environment = false
	view.depth = depth
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

static func _seeds(t: T, quick: int, some: int, full: int) -> Array[int]:
	var out: Array[int] = [8143]
	for k in (quick if t.quick else (full if t.full else some)) - 1:
		out.append(1 + k * 7919)
	return out

static func _records(view: View) -> Array:
	return (view.get_meta(Wear.GROUP) as Dictionary).records if view.has_meta(Wear.GROUP) else []

## Every mesh drawn that is not a worn house's: where it is, what it is made of (by name) and its corners, as rows.
static func _picture(view: View, plain := false) -> Array[int]:
	var out: Array[int] = []
	for g: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		if g.is_in_group(Wear.GROUP) and not plain:
			continue
		var row := [g.global_transform, g.is_visible_in_tree(), str(view.colors.find_key(g.material_override))]
		for s in (g.mesh.get_surface_count() if g.mesh != null else 0):
			var a := g.mesh.surface_get_arrays(s)
			row.append(hash(a[Mesh.ARRAY_VERTEX]))
			row.append(hash(a[Mesh.ARRAY_COLOR]))
		out.append(hash(row))
	return out

static func _worn_nodes(view: View) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for house: Dictionary in view.houses:
		for n: Node in (house.root as Node3D).get_children():
			if n.is_in_group(Wear.GROUP):
				out.append(n)
	return out

static func _triangles(root: Node) -> Vector2i:
	var out := Vector2i.ZERO
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D else null)
		if mesh == null or not g.is_visible_in_tree():
			continue
		out.x += (g.multimesh.instance_count if g is MultiMeshInstance3D else 1) * mesh.get_faces().size() / 3
		out.y += mesh.get_surface_count()
	return out

## A thing's corners, local to its house.
static func _corners(rec: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector3 in Wear.model(rec.kind).v:
		out.append((rec.xf as Transform3D) * p)
	return out

# --- the first visit --------------------------------------------------------------------------------------------------

func test_the_first_visit_is_drawn_as_it_was(t: T) -> void:
	for s in _seeds(t, 1, 3, 12):
		var bare := _view(s, 0)
		var first := _view(s, WARD[0])
		t.check(not first.has_meta(Wear.GROUP) and _worn_nodes(first).is_empty(), "seed %d: no wear is worked out on floor 6" % s)
		t.check(_picture(first, true) == _picture(bare, true), "seed %d: floor 6 is drawn as without this file" % s)
		var told := 0
		for m: Material in first.colors.values():
			for u in UNIFORMS:
				told += int(m is ShaderMaterial and (m as ShaderMaterial).get_shader_parameter(u) != null)
		t.eq(told, 0, "seed %d: no material is told anything new" % s)
		bare.free()
		first.free()
	for row: Array in [[0, 0], [6, 0], [7, 0], [13, 1], [14, 1], [20, 2], [21, 2], [27, 2]]:
		t.eq(Wear.step(row[0]), row[1], "the Ward at %d is worn so far" % row[0])
		t.eq(WearStation.step(row[0]), row[1], "the Reactor at %d is worn so far" % row[0])

## What the shaders do for it is all inside "if (wear > 0.0": with 0, the lines that ran before are the lines that run.
func test_without_wear_the_shaders_run_their_old_lines(t: T) -> void:
	for row: Array in [["ward/ward_house", "wear_calm[%d]" % Wear.ZONES], ["ward/ward_tri", ""], ["station_surface", "wear_calm[%d]" % WearStation.CALM], ["wire_glass", ""]]:
		var sh := load("res://client/%s.gdshader" % row[0]) as Shader
		t.check(sh.get_shader_uniform_list().size() > 4, "%s compiles" % row[0])
		t.check(sh.code.contains("uniform float wear = 0.0;") and (str(row[1]).is_empty() or sh.code.contains(row[1])), "%s: 0 unless told, and as many spheres as it is sent" % row[0])
		var depth := 0
		var inside := -1
		var loose: Array[String] = []
		for line: String in sh.code.substr(sh.code.find("void fragment() {")).split("\n"):
			var code := line.get_slice("//", 0)
			if inside < 0 and code.contains("if (wear > 0.0"):
				inside = depth
			elif inside < 0 and (code.contains("wear") or code.contains("worn")):
				loose.append(code.strip_edges())
			depth += code.count("{") - code.count("}")
			if inside >= 0 and depth <= inside:
				inside = -1
			if depth <= 0:
				break
		t.check(loose.is_empty(), "%s: nothing of it outside its own condition: %s" % [row[0], "; ".join(loose)])
	var worn := load("res://client/ward/ward_worn.gdshader") as Shader
	t.check(worn.get_shader_uniform_list().size() > 3 and worn.code.contains("wear_clear[%d]" % Wear.ZONES), "ward_worn compiles, and holds as many spheres as it is sent")

# --- what is never touched ----------------------------------------------------------------------------------------------

func test_the_ways_over_the_drop_are_as_they_were(t: T) -> void:
	for s in _seeds(t, 1, 3, 12):
		var bare := _view(s, WARD[0])
		var was := _picture(bare)
		var digest := SkinTest.digest(bare)
		for depth: int in [WARD[1], WARD[2]]:
			var view := _view(s, depth)
			# The Rigger wears too (client/worn_figure.gd, tests/test_wear_resident_b.gd): here he is put back as he was.
			preload("res://client/worn_figure.gd").dress(view.rigger, "res://assets/entities/worn/rigger_worn.glb", "", 0)
			t.check(_picture(view) == was, "seed %d floor %d: every other mesh is as on the first visit" % [s, depth])
			t.eq(SkinTest.digest(view), digest, "seed %d floor %d: the bodies, lines and lift too" % [s, depth])
			for kind: String in ["Light3D", "CollisionObject3D", "Label3D", "AudioStreamPlayer3D"]:
				t.eq(view.find_children("*", kind, true, false).size(), bare.find_children("*", kind, true, false).size(), "seed %d floor %d: as many of %s" % [s, depth, kind])
			var told: Array[String] = []
			for key: String in view.colors:
				var m := view.colors[key] as ShaderMaterial
				if m != null and m.get_shader_parameter("wear") != null:
					told.append(key)
			told.sort()
			t.eq(told, ["brick", "house", "plaster", "slate"], "seed %d floor %d: only these surfaces wear" % [s, depth])
			# And those are the houses' alone: none of them is drawn on a walkway, a deck, a rail, a stair or a rope.
			var elsewhere: Array[String] = []
			for g: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
				var key: Variant = view.colors.find_key(g.material_override)
				if key == null or not Wear.WORN.has(str(key)):
					continue
				var on_house := false
				for house: Dictionary in view.houses:
					on_house = on_house or (house.root as Node3D).is_ancestor_of(g)
				if not on_house:
					elsewhere.append("%s %s" % [key, g.get_path()])
			t.check(elsewhere.is_empty(), "seed %d floor %d: a worn surface off the houses: %s" % [s, depth, ", ".join(elsewhere.slice(0, 3))])
			view.free()
		bare.free()

# --- where things are ---------------------------------------------------------------------------------------------------

static func _faults(view: View) -> Array[String]:
	var out: Array[String] = []
	for rec: Dictionary in _records(view):
		var h: House = view.houses[int(rec.house)].fixture
		var kind := str(rec.kind)
		var name := "house %d %s" % [int(rec.house), kind]
		var level := int(rec.level)
		var base := float(level) * House.HEIGHT
		var pts := _corners(rec)
		var lo := pts[0]
		var hi := pts[0]
		for p in pts:
			lo = lo.min(p)
			hi = hi.max(p)
		var box := AABB(lo, hi - lo)
		var bounds := h.floor_bounds
		if kind in OUTSIDE:
			if not RoofDress.house_box(h).grow(0.001).encloses(box):
				out.append(name + " sticks out of the house's box")
			for p in pts:
				if p.y < h.rooms_by_level.size() * House.HEIGHT - 0.1 and Rect2(bounds.position, bounds.size).grow(0.03).has_point(Vector2(p.x, p.z)):
					out.append(name + " is in the house")
					break
			if int(rec.house) == 0 and lo.x < bounds.position.x - 0.05 and str(rec.where) != "roof":
				out.append(name + " is on the lift's side")
		else:
			if lo.x < bounds.position.x - 0.01 or hi.x > bounds.end.x + 0.01 or lo.z < 0.0 or hi.z > bounds.end.y + 0.01 or lo.y < base or hi.y > base + House.HEIGHT - 0.139:
				out.append(name + " is out of its storey")
			if kind == "board_hang" and lo.y < base + 2.3:
				out.append("%s hangs %.2f m over the floor" % [name, lo.y - base])
			if kind in LOW and hi.y > base + 0.15:
				out.append("%s stands %.2f m high" % [name, hi.y - base])
			for st: Dictionary in [(h.plan.storeys[level] as Dictionary).stair, (h.plan.storeys[level + 1] as Dictionary).stair if level + 1 < h.rooms_by_level.size() else {}]:
				if not st.is_empty() and Homes.shaft(st).intersects(Rect2(lo.x, lo.z, hi.x - lo.x, hi.z - lo.z)):
					out.append(name + " is on a stair")
			# Low things keep out of the ways to the doors; whatever is lower than a head is hard against a wall.
			if kind in LOW:
				for k: AABB in RoofDress._keep_out(h, level):
					if k.intersects(box):
						out.append(name + " lies in a way, or in a piece of furniture")
						break
			for view_: Array in HomesDress.views(h, level):
				for p in pts:
					var d: Vector3 = p - (view_[0] as Vector3)
					if d.length() < HomesDress.VIEW_REACH and Vector2(d.x, d.z).angle_to(Vector2((view_[1] as Vector3).x, (view_[1] as Vector3).z)) < 0.1 and d.normalized().dot(view_[1]) > 0.985:
						out.append(name + " is before a hide's eyes")
						break
		var holes: Array[AABB] = [h.door]
		for o: Dictionary in h.openings():
			if (o.hole as AABB).has_volume():
				holes.append(o.hole)
		for hole in holes:
			# In the hole or before it, to an arm's length either side of the wall.
			var before := hole.grow(-0.02)
			var thin := 0 if hole.size.x < hole.size.z else 2
			before.position[thin] -= 0.5
			before.size[thin] += 1.0
			for p in pts:
				if before.has_point(p):
					out.append(name + " is in a doorway or a window")
					break
		for piece: Dictionary in h.furniture:
			if int(piece.level) == level and not kind in OUTSIDE and (piece.box as AABB).grow(-0.005).intersects(box) and not _apart(pts, piece.box):
				out.append("%s is in a %s" % [name, piece.kind])
		var root: Node3D = view.houses[int(rec.house)].root
		for lamp: OmniLight3D in root.find_children("*", "OmniLight3D", true, false):
			var at := root.global_transform.affine_inverse() * lamp.global_position
			if at.distance_to(at.clamp(lo, hi)) < 0.6:
				out.append(name + " is by a lamp")
		if int(view.walk_model.station_house) == int(rec.house):
			var at := h.to_local(view.walk_model.station)
			if at.distance_to(at.clamp(lo, hi)) < 1.4:
				out.append(name + " is by the station")
		for spot: Dictionary in view.walk_model.hang_points:
			if int(spot.house) == int(rec.house) and not kind in OUTSIDE:
				var at: Vector3 = h.to_local(spot.at)
				if Vector2(at.x, at.z).distance_to(Vector2(clampf(at.x, lo.x, hi.x), clampf(at.z, lo.z, hi.z))) < 0.4 and absf(at.y - base) < 1.0:
					out.append(name + " is where people are hung")
	return out

static func _apart(pts: PackedVector3Array, box: AABB) -> bool:
	for p in pts:
		if box.grow(-0.005).has_point(p):
			return false
	return true

func test_nothing_is_where_it_must_not_be(t: T) -> void:
	var kinds := {}
	for s in _seeds(t, 2, 8, 60):
		for depth: int in [WARD[1], WARD[2]]:
			var view := _view(s, depth)
			var name := "seed %d floor %d" % [s, depth]
			var faults := _faults(view)
			t.check(faults.is_empty(), "%s: %d of %d things: %s" % [name, faults.size(), _records(view).size(), "; ".join(faults.slice(0, 4))])
			var houses := {}
			for rec: Dictionary in _records(view):
				kinds[rec.kind] = int(kinds.get(rec.kind, 0)) + 1
				houses[rec.house] = int(houses.get(rec.house, 0)) + 1
			t.eq(houses.size(), 8, name + ": every house has some")
			t.check((houses.values().min() as int) >= (3 if depth == WARD[1] else 5), "%s: the house with least has %d" % [name, houses.values().min()])
			# What people walk through, and look through, is free: the galleries, the walkways, the doors, the lift.
			var met: Array[String] = []
			for region: Array in SkinTest.keep_clear(view):
				if not str(region[0]) in ["walkway", "gallery", "lift car", "lift doorway"]:
					continue
				var inv := (region[1] as Transform3D).affine_inverse()
				for n in _worn_nodes(view):
					var to := inv * n.global_transform
					if not (to * n.get_aabb()).intersects(region[2]):
						continue
					for p: Vector3 in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
						if (region[2] as AABB).has_point(to * p):
							met.append(str(region[0]))
							break
			t.check(met.is_empty(), "%s: in a %s" % [name, ", ".join(met.slice(0, 3))])
			view.free()
	t.eq(kinds.size(), Wear.KINDS.size(), "every kind is met: %s" % str(kinds))
	t.note(str(kinds))

func test_the_arm_comes_by_nothing(t: T) -> void:
	var routes := 0
	var crossed: Array[String] = []
	for s in _seeds(t, 1, 2, 12):
		var view := _view(s, WARD[2])
		for i in view.houses.size():
			var h: House = view.houses[i].fixture
			var near: Array = _records(view).filter(func(r: Dictionary) -> bool: return int(r.house) == i and not str(r.kind) in OUTSIDE)
			for o: Dictionary in h.openings():
				var level := int(o.get("storey", 0))
				var targets: Array = h.probes_for(o).values()
				for k in h.hides.size():
					if int(h.hides[k].level) == level:
						targets.append(HidesView.eye_local(h, k))
				var arm := h.make_arm_at(o, [] as Array[AABB])
				for target: Vector3 in targets:
					var route := arm._find_route(target)
					if route.is_empty():
						continue
					routes += 1
					var path := PackedVector3Array([o.shoulder])
					path.append_array(route)
					for n in range(1, path.size()):
						var radius: float = ArmSearch.PALM_RADIUS if n == path.size() - 1 else ArmSearch.ARM_RADIUS + DressTest.ARM_SLACK
						for r: Dictionary in near:
							if int(r.level) == level and DressTest._near(path[n - 1], path[n], r.box, radius) and _near_corner(path[n - 1], path[n], _corners(r), radius):
								crossed.append("seed %d house %d: the %s" % [s, i, r.kind])
		view.free()
	t.check(routes > 40, "the arm's ways were walked (%d)" % routes)
	t.check(crossed.is_empty(), "the arm goes through %d things: %s" % [crossed.size(), "; ".join(crossed.slice(0, 4))])

static func _near_corner(a: Vector3, b: Vector3, pts: PackedVector3Array, radius: float) -> bool:
	for p in pts:
		if Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p) < radius:
			return true
	return false

# --- alike on every screen, further each time, and cheap ------------------------------------------------------------------

func test_every_screen_draws_the_same_and_the_third_visit_is_further(t: T) -> void:
	var made := []
	for s in _seeds(t, 1, 3, 12):
		var count := []
		for depth: int in [WARD[1], WARD[2]]:
			var one := _view(s, depth)
			var two := _view(s, depth)
			var name := "seed %d floor %d" % [s, depth]
			t.check(str(_records(one)) == str(_records(two)) and _picture(one, true) == _picture(two, true), name + ": the same on two screens")
			for key: String in Wear.WORN:
				for u: String in ["wear", "wear_at"]:
					t.check(one.colors[key].get_shader_parameter(u) == two.colors[key].get_shader_parameter(u), "%s: %s of %s is told the same" % [name, u, key])
			t.eq(one.colors["house"].get_shader_parameter("wear"), float(Wear.step(depth)), name + ": worn so far")
			count.append(_records(one).size())
			made.append(str(_records(one)))
			one.free()
			two.free()
		t.check(count[1] >= count[0] * 1.35, "seed %d: %d broken things, then %d" % [s, count[0], count[1]])
	var other := _view(26, WARD[1])
	t.check(not made.has(str(_records(other))), "another floor is broken otherwise")
	other.free()

func test_it_costs_little(t: T) -> void:
	var room := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - HEADROOM
	var most := 0.0
	var slow := 0
	for s in _seeds(t, 1, 4, 30):
		var bare := _view(s, WARD[0])
		var was := _triangles(bare)
		bare.free()
		for depth: int in [WARD[1], WARD[2]]:
			var view := _view(s, depth)
			var now := _triangles(view)
			var name := "seed %d floor %d" % [s, depth]
			var share := float(now.x - was.x) / was.x
			most = maxf(most, share)
			t.check(now.x > was.x and share <= 0.03, "%s: %d triangles more on %d, %.2f %%" % [name, now.x - was.x, was.x, share * 100.0])
			t.check(now.y - was.y <= 8, "%s: %d more draws" % [name, now.y - was.y])
			var lamps: Array[AABB] = []
			for l: OmniLight3D in view.find_children("*", "OmniLight3D", true, false):
				if l.is_visible_in_tree():
					lamps.append(l.global_transform * l.get_aabb())
			for n in _worn_nodes(view):
				var box := n.global_transform * n.get_aabb()
				var met := 0
				for l: AABB in lamps:
					met += int(l.intersects(box))
				t.check(met <= room, "%s: %s meets %d lamps" % [name, n.get_parent().name, met])
			for n in _worn_nodes(view):
				n.free()
			var t0 := Time.get_ticks_usec()
			Wear.build(view, depth)
			slow = maxi(slow, (Time.get_ticks_usec() - t0) / 1000)
			view.free()
	t.note("at most %.2f %% more triangles; at most %d ms" % [most * 100.0, slow])
	t.check(slow < 400, "a floor's wear is worked out in %d ms (a machine doing other work too)" % slow)

func test_the_models_are_small_and_have_no_pictures(t: T) -> void:
	var bytes := 0
	for kind in Wear.KINDS:
		var path := "res://assets/props/wear_ward/%s.glb" % kind
		bytes += FileAccess.get_file_as_bytes(path).size()
		var m := Wear.model(kind)
		t.check((m.i as PackedInt32Array).size() / 3 in range(40, 301), "%s: %d triangles" % [kind, (m.i as PackedInt32Array).size() / 3])
		t.eq((m.c as PackedColorArray).size(), (m.v as PackedVector3Array).size(), kind + ": every corner has its paint")
		var root := (load(path) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			t.check((mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture == null, kind + ": no picture")
		root.free()
	t.check(bytes <= 300 * 1024, "%d KB of models" % (bytes / 1024))

# --- the dangers ----------------------------------------------------------------------------------------------------------

## A floor's node as the dangers' view holds it (client/ward/floor.gd).
class Floor_:
	extends Node
	var view: Node3D

func test_the_rope_and_its_weights_are_as_easy_to_see(t: T) -> void:
	var hid := 0
	var looked := 0
	for s in _seeds(t, 2, 6, 40):
		var view := _view(s, WARD[2])
		var floor_ := Floor_.new()
		floor_.view = view
		var recs: Array = RopeTest.place_on(view.walk_model, "wear-%d" % s, null, true)
		var block := {"r": recs.map(func(r: Dictionary) -> Dictionary:
			var c := r.duplicate(true)
			c["kind"] = "counterweight"
			return c)}
		Wear.keep_clear(floor_, block)
		var gone: Variant = (view.get_meta(Wear.GROUP).made as ShaderMaterial).get_shader_parameter("wear_clear")
		var calm: Variant = view.colors["house"].get_shader_parameter("wear_calm")
		t.check(gone is PackedVector4Array and (gone as PackedVector4Array).size() == Wear.ZONES and gone == calm, "seed %d: both shaders are told, in full" % s)
		if gone is PackedVector4Array:
			for r: Dictionary in block.r:
				looked += 1
				var met := {}
				var spots: Array = [[Vector3(r.x, r.y, r.z) + Vector3.UP * 0.4, 0.75], [Rules.post_of(r) + Vector3.UP * 2.0, 0.6], [Rules.stack_of(r) + Vector3.UP * 0.4, 0.5], [Rules.under_of(r) + Vector3.UP * 2.3, 0.8]]
				for hole: Vector3 in Rules.rope_holes(view.walk_model, r):
					spots.append([hole, 0.4])
				# As the shader does it, corner by corner, from the numbers the houses' meshes carry.
				for node in _worn_nodes(view):
					var arrays := node.mesh.surface_get_arrays(0)
					var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
					var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
					var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var was := Vector3.INF
					var hidden := false
					for k in corners.size():
						var mid := Vector3(uv[k].x, uv2[k].x, uv[k].y)
						if mid != was:
							was = mid
							hidden = false
							for z: Vector4 in gone:
								hidden = hidden or (z.w > 0.0 and (node.global_transform * mid).distance_to(Vector3(z.x, z.y, z.z)) < z.w + uv2[k].y)
							hid += int(hidden)
						if hidden:
							continue
						for spot: Array in spots:
							if (node.global_transform * corners[k]).distance_to(spot[0]) < float(spot[1]):
								met[str(node.get_parent().name) + str(mid)] = true
								break
				t.check(met.is_empty(), "seed %d: %d things are drawn on the weights or the rope's hole: %s" % [s, met.size(), str(met.keys().slice(0, 3))])
				for spot: Array in spots:
					var whole := false
					for z: Vector4 in calm:
						whole = whole or (z.w > 0.0 and Vector3(z.x, z.y, z.z).distance_to(spot[0]) + float(spot[1]) * 0.5 < z.w)
					t.check(whole, "seed %d: the wall is whole by %s" % [s, str(spot[0])])
		# A first visit's Ward is told nothing.
		var bare := _view(s, WARD[0])
		floor_.view = bare
		Wear.keep_clear(floor_, block)
		t.check(bare.colors["house"].get_shader_parameter("wear_calm") == null, "seed %d: nothing on a first visit" % s)
		bare.free()
		view.free()
		floor_.free()
	Wear.keep_clear(null, {"r": []})
	t.check(Wear.danger_zones(self, {"r": [{"kind": "gusts", "x": 0.0, "y": 0.0, "z": 0.0}]}).is_empty(), "the wind clears nothing")
	t.check(looked > 0, "weights were placed (%d)" % looked)
	t.note("%d floors with weights, %d things gave way" % [looked, hid])

# --- the Reactor ------------------------------------------------------------------------------------------------------------

static func _station(sd: String, depth: int) -> Level:
	var fp: Variant = Station.generate_station(sd, depth)
	var level := Level.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(level)
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

static func _drawn(level: Level) -> Array[int]:
	var out: Array[int] = []
	for g: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
		var row := [g.global_transform, g.visible]
		for s in (g.mesh.get_surface_count() if g.mesh != null else 0):
			row.append(hash(g.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]))
		out.append(hash(row))
	return out

func test_the_reactor_wears_without_a_triangle_more(t: T) -> void:
	var places := 0
	for i in (1 if t.quick else (20 if t.full else 4)):
		for k in 3:
			var level := _station("wear-%d" % i, REACTOR[k])
			var view: Node3D = level.get_meta(&"station")
			var name := "wear-%d/%d" % [i, REACTOR[k]]
			WearStation.forced = 0
			var bare := _station("wear-%d" % i, REACTOR[k])
			WearStation.forced = -1
			t.check(_drawn(level) == _drawn(bare), name + ": every mesh is as without wear")
			t.eq(level.find_children("*", "Node", true, false).size(), bare.find_children("*", "Node", true, false).size(), name + ": and every other node")
			var worn := WearStation.materials(view)
			for g: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
				var m := g.material_override as ShaderMaterial
				if m == view.get("mat_glass") and m != null:
					t.eq(m.get_shader_parameter("wear"), float(k) if k > 0 else null, name + ": the glass is cracked so far")
					continue
				if m == null or worn.has(m):
					continue
				for u in UNIFORMS:
					if m.get_shader_parameter(u) != null:
						t.check(false, "%s: %s is told of wear" % [name, g.name])
			for m in worn:
				if k == 0:
					t.check(m.get_shader_parameter("wear") == null and m.get_shader_parameter("wear_calm") == null, name + ": a first visit is told nothing")
				else:
					t.eq(m.get_shader_parameter("wear"), float(k), name + ": worn so far")
			t.eq(view.has_meta(WearStation.META), k > 0, name + ": noted only when worn")
			if k > 0:
				var calm: PackedVector4Array = worn[0].get_shader_parameter("wear_calm")
				t.eq(calm.size(), WearStation.CALM, name + ": the spheres in full")
				var must: Array = []
				for p: Dictionary in view.get("placed"):
					if str(p.kind) in ["locker", "time_card", "cabinet", "sill", "plinth"]:
						var at: Vector3 = p.at
						must.append([str(p.kind), Vector3(at.x, floorf((at.y + 0.1) / 3.2) * 3.2 + 1.35, at.z)])
				for l: Label3D in level.find_children("*", "Label3D", true, false):
					must.append(["sign", l.global_position])
				for row: Array in must:
					places += 1
					var whole := false
					for z in calm:
						whole = whole or (z.w > 0.0 and Vector3(z.x, z.y, z.z).distance_to(row[1]) < z.w * 0.67)
					t.check(whole, "%s: the wall is whole by the %s at %s" % [name, row[0], str(row[1])])
				# Nothing gives away where the fuse may lie: no sphere that none of the things above asked for.
				t.check((view.get_meta(WearStation.META).calm as Array).size() <= 7 + level.find_children("*", "Label3D", true, false).size(), name + ": no other place is kept whole")
			level.free()
			bare.free()
	t.check(places > 10, "places looked at (%d)" % places)
