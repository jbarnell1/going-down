# DR7: the Hanging Ward's homes dressed outside (client/ward_floor_dress.gd): a slate roof with gables and a ridge, the
# chimney where the rules have one, corner boards, string courses, a door hood, lintels and sills, gutters and a
# downpipe, and timber surrounds round the windows inside. Looks only. Checked here:
#   1. with the homes off nothing is added; with them every home is dressed, roof, slopes and chimney;
#   2. nothing added is solid, gives light or is text, and every body, line and the lift are as they were without it;
#   3. every vertex drawn lies inside the rules' own box for that house and its roof, or the rules' chimney
#      (sim/ward/rigger_graph.gd _solids), so the Rigger's feet on a roof and the drawn roof agree;
#   4. the chimney drawn is the rules' chimney, within 2 cm on every face, on every home;
#   5. nothing added is in a window or the door, and nothing comes near the Rigger's arm on its routes to every room
#      and every hide, with the inner doors open and shut;
#   6. inside, every board lies flat on an outside wall's face and off the furniture, stairs and doorways; outside,
#      nothing stands on the parlour's lift side by the shaft, near its posts or in the car;
#   7. no rail: nothing added stands in a stair's shaft or away from the walls;
#   8. every material is one of the Ward's textured, shaded ones, none glowing;
#   9. the same seed dresses the same, as recorded; a house is dressed from its own site and rules only;
#  10. each mesh added meets at most the renderer's cap less HEADROOM lamps;
#  11. the triangles added stay under BUDGET;
#  12. no face added lies in the same plane as another face of its house (added or not), facing the same way and
#      overlapping it (as tests/prop_prison.gd no_two_faces_share_a_plane): such faces flicker.
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const Layout = preload("res://sim/ward/layout.gd")
const House = preload("res://sim/ward/house.gd")
const Ward = preload("res://sim/ward/state.gd")
const Graph = preload("res://sim/ward/rigger_graph.gd")
const ArmSearch = preload("res://sim/ward/arm.gd")
const WardSkin = preload("res://client/ward/skin.gd")
const HomesDress = preload("res://client/ward/homes_dress.gd")
const HidesView = preload("res://client/ward/hides_view.gd")
const D = preload("res://client/ward_floor_dress.gd")
const SkinTest = preload("res://tests/test_ward_skin.gd")

## The most triangles the dressing may add to one Ward.
const BUDGET := 15000
## Room past the arm's own radius kept between its routes and anything added (all but the hand's last stretch).
const ARM_SLACK := 0.04
## Slots kept free on every mesh for the crew's carried lamps (tests/test_light_pairs.gd HEADROOM).
const HEADROOM := 4
## Recorded with DR7 (RECORD prints each line): a digest of every house's dressing on three seeds, to the millimetre.
const RECORD := false
## Recorded 15 Dec after the judge's edits (pale outline, turned ridge, brackets, gable gap).
const GOLDEN := {8143: "02008b1f", 26: "7fd88c2e", 31827: "774fdaa4"}

## The game's Ward (sim/ward/layout.gd options as the rooms ask: the lift's house clear, the homes, the stairs).
static func _options(homes := true) -> Dictionary:
	var o := Layout.options(null, true)
	if homes:
		o["homes"] = 1
		o["stairs"] = 1
	return o

static func _view(seed_value: int, homes := true) -> View:
	var view := View.new(seed_value, Vector3.ZERO, Layout.to_wire(_options(homes)))
	view.own_hud = false
	view.own_camera = false
	view.own_environment = false
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

static func _seeds(t: T, quick: int, full: int) -> Array[int]:
	var out: Array[int] = [8143]
	for k in (quick if t.quick else full):
		out.append(1 + k * 7919)
	return out

## The dressing's meshes under one view: [house index, mesh].
static func _meshes(view: View) -> Array:
	var out := []
	for i in view.houses.size():
		var root: Node3D = view.houses[i].root
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			if node.is_in_group(D.GROUP):
				out.append([i, node])
	return out

## A batch's meshes, uncommitted to any node: {key: ArrayMesh}.
static func _batch_meshes(batch: WardSkin.Batch) -> Dictionary:
	var out := {}
	for key: String in batch.tools:
		out[key] = (batch.tools[key] as SurfaceTool).commit()
	return out

## Every part of a house's dressing as a local box: [key, AABB, "out" | "in"].
static func _parts(fixture: House, site: Dictionary) -> Array:
	var made := D.dress(fixture, site)
	var out := []
	for side: String in ["out", "in"]:
		var batch: WardSkin.Batch = made[side]
		for key: String in batch.parts:
			for part: Array in batch.parts[key]:
				out.append([key, (part[0] as Transform3D) * (part[1] as AABB), side])
	return out

## Whether a world point is inside one of the rules' boxes `which` (centre, axes, half), within `slack`.
static func _inside(g: Graph, which: PackedInt32Array, p: Vector3, slack: float) -> bool:
	for k: int in which:
		var d := p - g.ob_o[k]
		var h := g.ob_h[k]
		if absf(d.dot(g.ob_x[k])) <= h.x + slack and absf(d.dot(g.ob_y[k])) <= h.y + slack and absf(d.dot(g.ob_z[k])) <= h.z + slack:
			return true
	return false

## The rules' house and chimney boxes for house i.
static func _rules_boxes(g: Graph, i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in g.ob_what.size():
		var what: Array = g.ob_what[k]
		if int(what[1]) == i and (what[0] == "house" or what[0] == "chimney"):
			out.append(k)
	return out

func test_with_the_homes_off_nothing_is_added_and_with_them_every_home_is_dressed(t: T) -> void:
	var off := _view(8143, false)
	t.eq(_meshes(off).size(), 0, "the Ward without the homes has no DR7 dressing")
	off.free()
	for s: int in [8143, 26]:
		var view := _view(s)
		var dressed := {}
		for row: Array in _meshes(view):
			dressed[int(row[0])] = true
		t.eq(dressed.size(), view.houses.size(), "seed %d: every home is dressed (%d of %d)" % [s, dressed.size(), view.houses.size()])
		view.free()
	var none := 0
	var short: Array[String] = []
	for s: int in _seeds(t, 6, 40):
		var w := Ward.new(s, _options())
		for i in w.houses.size():
			var parts := _parts(w.houses[i], w.layout.houses[i])
			var slopes := 0
			for p: Array in parts:
				slopes += 1 if p[0] == "slate" and (p[1] as AABB).position.y > House.HEIGHT else 0
			if parts.is_empty():
				none += 1
			elif slopes < 2:
				short.append("seed %d house %d: %d slopes" % [s, i, slopes])
	t.eq(none, 0, "every home has its dressing")
	t.check(short.is_empty(), "every home has its two slate slopes: %s" % str(short.slice(0, 4)))

func test_nothing_added_is_solid_light_or_text_and_the_rest_is_unchanged(t: T) -> void:
	for s: int in [8143, 26]:
		var view := _view(s)
		var bad: Array[String] = []
		var count := 0
		for node: Node in view.get_tree().get_nodes_in_group(D.GROUP):
			if not view.is_ancestor_of(node):
				continue
			count += 1
			for n: Node in [node] + node.find_children("*", "", true, false):
				if n is CollisionObject3D or n is CollisionShape3D or n is Light3D or n is OccluderInstance3D or n is Label3D \
						or n is GPUParticles3D or n is CPUParticles3D or n is AnimationPlayer:
					bad.append("%s %s" % [n.get_class(), n.name])
			# Outside pieces cast shadows as the walls do; the small inside boards cast none.
			if node is GeometryInstance3D:
				var inside_board := str(node.get_parent().name).begins_with("HomeInside")
				var want := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if inside_board else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if (node as GeometryInstance3D).cast_shadow != want:
					bad.append("%s/%s casts shadows %s" % [node.get_parent().name, node.name, "off" if (node as GeometryInstance3D).cast_shadow == 0 else "on"])
		t.check(count > 8, "seed %d: the dressing's nodes were found (%d)" % [s, count])
		t.check(bad.is_empty(), "seed %d: nothing added is a body, a light, an occluder, text or moving: %s" % [s, str(bad.slice(0, 4))])
		var with := SkinTest.digest(view)
		view.free()
		D.enabled = false
		var without := _view(s)
		var plain := SkinTest.digest(without)
		t.eq(_meshes(without).size(), 0, "seed %d: switched off, nothing is added" % s)
		without.free()
		D.enabled = true
		t.eq(with, plain, "seed %d: every body, line and the lift are the same with the dressing and without" % s)

func test_every_vertex_is_inside_the_rules_box_for_its_house_or_chimney(t: T) -> void:
	# Drawn, in the game's views.
	for s: int in [8143, 26, 31827]:
		var view := _view(s)
		var g := Graph.solids_only(view.walk_model.layout, view.walk_model.houses, view.walk_model.lift_door())
		var out: Array[String] = []
		var seen := 0
		for row: Array in _meshes(view):
			var mesh: MeshInstance3D = row[1]
			var which := _rules_boxes(g, int(row[0]))
			for p: Vector3 in mesh.mesh.get_faces():
				seen += 1
				var at := mesh.global_transform * p
				if not _inside(g, which, at, 0.001):
					out.append("house %d %s at %s" % [int(row[0]), mesh.name, str(at.snappedf(0.01))])
		t.check(seen > 1000, "seed %d: the drawn vertices were looked at (%d)" % [s, seen])
		t.check(out.is_empty(), "seed %d: every drawn vertex is inside the rules' house and roof box or its chimney (%d outside: %s)" % [s, out.size(), ", ".join(out.slice(0, 3))])
		view.free()
	# From the rules alone, on many Wards.
	var out: Array[String] = []
	var near_top := 0
	var homes := 0
	for s: int in _seeds(t, 8, 60):
		var w := Ward.new(s, _options())
		var g := Graph.solids_only(w.layout, w.houses, w.lift_door())
		for i in w.houses.size():
			var h: House = w.houses[i]
			homes += 1
			var which := _rules_boxes(g, i)
			var made := D.dress(h, w.layout.houses[i])
			var high := -INF
			for side: String in ["out", "in"]:
				var meshes := _batch_meshes(made[side])
				for key: String in meshes:
					for p: Vector3 in (meshes[key] as ArrayMesh).get_faces():
						var at := h.to_world(p)
						if not _inside(g, which, at, 0.001):
							out.append("seed %d house %d %s at %s" % [s, i, key, str(p.snappedf(0.01))])
						if key == "plaster":
							high = maxf(high, p.y)
			# The ridge (the highest pale piece) reaches the rules' roof top (his feet on the ridge stand on it), within 2 cm.
			if absf(high - Graph.roof_top(h)) < 0.02:
				near_top += 1
	t.check(out.is_empty(), "every vertex of every home's dressing is inside its rules' boxes (%d outside: %s)" % [out.size(), ", ".join(out.slice(0, 3))])
	t.eq(near_top, homes, "on every home the ridge is within 2 cm of the rules' roof top")

func test_the_chimney_drawn_is_the_rules_chimney(t: T) -> void:
	var off: Array[String] = []
	var homes := 0
	for s: int in _seeds(t, 8, 60):
		var w := Ward.new(s, _options())
		for i in w.houses.size():
			var h: House = w.houses[i]
			homes += 1
			var rules := D.chimney_box(h)
			# The rules' own chimney, from the graph's numbers.
			var g_roof := House.HEIGHT * float(h.storeys.size() - 1)
			var want := AABB(Vector3(-h.floor_bounds.size.x * 0.28 - 0.25, g_roof + 0.1, h.floor_bounds.size.y * 0.5 - 0.61 - 0.25), Vector3(0.5, 1.0, 0.5))
			if not rules.is_equal_approx(want):
				off.append("seed %d house %d: the file's chimney box %s is not the rules' %s" % [s, i, str(rules), str(want)])
				continue
			var drawn := AABB()
			var first := true
			for p: Array in _parts(h, w.layout.houses[i]):
				var b: AABB = p[1]
				if want.grow(0.02).encloses(b):
					drawn = b if first else drawn.merge(b)
					first = false
			if first or (drawn.position - want.position).abs()[(drawn.position - want.position).abs().max_axis_index()] > 0.02 \
					or (drawn.end - want.end).abs()[(drawn.end - want.end).abs().max_axis_index()] > 0.02:
				off.append("seed %d house %d: drawn %s, the rules' %s" % [s, i, str(drawn), str(want)])
	t.check(homes > 40, "homes looked at (%d)" % homes)
	t.check(off.is_empty(), "on every home the chimney drawn fills the rules' chimney to within 2 cm: %s" % str(off.slice(0, 3)))

func test_nothing_added_is_in_an_opening_or_across_the_arms_routes(t: T) -> void:
	var in_hole: Array[String] = []
	for s: int in _seeds(t, 8, 60):
		var w := Ward.new(s, _options())
		for i in w.houses.size():
			var h: House = w.houses[i]
			var holes: Array[AABB] = [h.door]
			for o: Dictionary in h.openings():
				if (o.hole as AABB).has_volume():
					holes.append(o.hole)
			for p: Array in _parts(h, w.layout.houses[i]):
				for hole: AABB in holes:
					if (p[1] as AABB).intersects(hole.grow(-0.002)):
						in_hole.append("seed %d house %d %s %s in the hole %s" % [s, i, p[0], str(p[1]), str(hole)])
	t.check(in_hole.is_empty(), "nothing added is in a window or the front door: %s" % str(in_hole.slice(0, 3)))
	var crossed: Array[String] = []
	var routes := 0
	var shut_routes := 0
	for s: int in _seeds(t, 2, 20):
		var w := Ward.new(s, _options())
		for i in w.houses.size():
			var h: House = w.houses[i]
			var parts := _parts(h, w.layout.houses[i])
			for o: Dictionary in h.openings():
				var level := int(o.get("storey", 0))
				# To every room's probe and every hide's eyes on the opening's storey, with the inner doors open and then
				# with every inner door on that storey shut (the walls the arm then has to go round).
				var targets: Array[Vector3] = []
				for p: Vector3 in h.probes_for(o).values():
					targets.append(p)
				for k in h.hides.size():
					if int(h.hides[k].level) == level:
						targets.append(HidesView.eye_local(h, k))
				var shut: Array[AABB] = []
				for d: Dictionary in h.inner_doors:
					if int(d.level) == level:
						shut.append(d.leaf)
				for doors: Array in [[], shut]:
					var extra: Array[AABB] = []
					extra.assign(doors)
					var arm := h.make_arm_at(o, extra)
					for target in targets:
						var route := arm._find_route(target)
						if route.is_empty():
							continue
						routes += 1
						shut_routes += 1 if not doors.is_empty() else 0
						var path := PackedVector3Array([o.shoulder])
						path.append_array(route)
						for n in range(1, path.size()):
							# As the rules test the arm against a door (sim/ward/arm.gd _touches_door): the hand's size on the
							# last stretch, the arm's own on the rest, here with ARM_SLACK more.
							var radius := ArmSearch.PALM_RADIUS if n == path.size() - 1 else ArmSearch.ARM_RADIUS + ARM_SLACK
							for p: Array in parts:
								if _near(path[n - 1], path[n], p[1], radius):
									crossed.append("seed %d house %d opening %d%s: the %s %s" % [s, i, int(o.index), " doors shut" if not doors.is_empty() else "", p[0], str(p[1])])
	t.check(shut_routes > 10, "routes with the inner doors shut were walked (%d)" % shut_routes)
	t.check(routes > 50, "the arm's routes were walked (%d)" % routes)
	t.check(crossed.is_empty(), "nothing added comes near the arm on its routes (the hand by its size, the arm by its own and 4 cm): %s" % str(crossed.slice(0, 3)))

## Whether the segment a-b comes nearer than `radius` to the box (its true distance, measured every centimetre along it;
## sim/ward/arm.gd _hits_box grows the box square, which also flags clear lines past its corners).
static func _near(a: Vector3, b: Vector3, box: AABB, radius: float) -> bool:
	if not box.grow(radius).intersects_segment(a, b) and not box.grow(radius).has_point(a):
		return false
	var steps := maxi(1, ceili(a.distance_to(b) / 0.01))
	for k in steps + 1:
		var p := a.lerp(b, float(k) / float(steps))
		if p.distance_to(p.clamp(box.position, box.end)) < radius:
			return true
	return false

## Whether a box lies flat on the inside face of an outside wall of `h`, at most `proud` off it.
static func _on_a_wall(h: House, b: AABB, proud: float) -> bool:
	var half := h.floor_bounds.size.x * 0.5
	var depth := h.floor_bounds.size.y
	var level := int(floor((b.position.y + 0.05) / House.HEIGHT))
	var back := depth if level == 0 else depth - House.WALL_THICKNESS * 0.5
	var front := House.WALL_THICKNESS * 0.5
	if b.position.x >= -half - 0.001 and b.end.x <= -half + proud + 0.001:
		return true
	if b.end.x <= half + 0.001 and b.position.x >= half - proud - 0.001:
		return true
	if b.position.z >= front - 0.001 and b.end.z <= front + proud + 0.001:
		return true
	return b.end.z <= back + 0.001 and b.position.z >= back - proud - 0.001

func test_inside_boards_lie_on_the_walls_and_nothing_comes_near_the_lift(t: T) -> void:
	var loose: Array[String] = []
	var kept: Array[String] = []
	var inside := 0
	for s: int in _seeds(t, 8, 60):
		var w := Ward.new(s, _options())
		for i in w.houses.size():
			var h: House = w.houses[i]
			for p: Array in _parts(h, w.layout.houses[i]):
				if p[2] != "in":
					continue
				inside += 1
				var b: AABB = p[1]
				if not _on_a_wall(h, b, 0.045):
					loose.append("seed %d house %d %s" % [s, i, str(b)])
				var level := int(floor((b.position.y + 0.05) / House.HEIGHT))
				for k: AABB in D._keep_out(h, level):
					if k.intersects(b.grow(-0.002)):
						kept.append("seed %d house %d %s in %s" % [s, i, str(b), str(k)])
	t.check(inside > 200, "inside boards looked at (%d)" % inside)
	t.check(loose.is_empty(), "every inside board lies flat on an outside wall, 4.5 cm proud at most: %s" % str(loose.slice(0, 3)))
	t.check(kept.is_empty(), "no inside board meets furniture, a stair, a doorway's approach or the front door's leaf: %s" % str(kept.slice(0, 3)))
	for s: int in [8143, 26, 31827]:
		var view := _view(s)
		var root: Node3D = view.houses[0].root
		var to_local := root.global_transform.affine_inverse()
		var posts: Array[Vector3] = []
		for c: Vector3 in WardSkin.shaft_corners(view.lift_car):
			posts.append(to_local * c)
		var zlo := INF
		var zhi := -INF
		for c in posts:
			zlo = minf(zlo, c.z)
			zhi = maxf(zhi, c.z)
		var half: float = (view.houses[0].fixture as House).floor_bounds.size.x * 0.5
		var near: Array[String] = []
		var car_regions := []
		for region: Array in SkinTest.keep_clear(view):
			if str(region[0]).begins_with("lift"):
				car_regions.append(region)
		for row: Array in _meshes(view):
			if int(row[0]) != 0:
				continue
			var mesh: MeshInstance3D = row[1]
			for part: Array in mesh.get_meta(&"parts"):
				var world := mesh.global_transform * (part[0] as Transform3D)
				var b := to_local * world * (part[1] as AABB)
				# Past the slates' eave on the lift's side, where the shaft stands.
				if b.position.x < -half - 0.1 and b.end.z > zlo - 0.3 and b.position.z < zhi + 0.3:
					near.append("%s %s on the lift's side" % [mesh.name, str(b)])
				for c in posts:
					var flat := Vector2(clampf(c.x, b.position.x, b.end.x), clampf(c.z, b.position.z, b.end.z))
					if flat.distance_to(Vector2(c.x, c.z)) < View.SHAFT_POST_HALF + 0.08:
						near.append("%s %s by a shaft post" % [mesh.name, str(b)])
				for region: Array in car_regions:
					if SkinTest.Dressing._overlaps(world, part[1], region[1], region[2]):
						near.append("%s in the %s" % [mesh.name, region[0]])
		t.check(near.is_empty(), "seed %d: nothing added stands on the lift's side by the shaft, near its posts or in the car: %s" % [s, str(near.slice(0, 3))])
		view.free()

func test_no_rail_by_a_stair_or_away_from_the_walls(t: T) -> void:
	var rails: Array[String] = []
	for s: int in _seeds(t, 8, 60):
		var w := Ward.new(s, _options())
		for i in w.houses.size():
			var h: House = w.houses[i]
			var half := h.floor_bounds.size.x * 0.5
			var depth := h.floor_bounds.size.y
			var top := House.HEIGHT * float(h.rooms_by_level.size())
			for p: Array in _parts(h, w.layout.houses[i]):
				var b: AABB = p[1]
				for st: House.Stair in h.stairs:
					var shaft := AABB(Vector3(st.shaft.position.x, minf(st.from.y, st.to.y), st.shaft.position.y), Vector3(st.shaft.size.x, absf(st.to.y - st.from.y) + 1.2, st.shaft.size.y))
					if shaft.intersects(b):
						rails.append("seed %d house %d %s %s by a stair" % [s, i, p[0], str(b)])
				# Below the roof, everything is on a wall: inside, within 5 cm of its face; outside, within the box.
				if b.end.y < top - 0.1 and b.position.x > -half + 0.05 and b.end.x < half - 0.05 and b.position.z > House.WALL_THICKNESS * 0.5 + 0.05 and b.end.z < depth - House.WALL_THICKNESS * 0.5 - 0.05:
					rails.append("seed %d house %d %s %s stands in a room" % [s, i, p[0], str(b)])
	t.check(rails.is_empty(), "nothing added stands by a stair or in a room away from the walls (no rails): %s" % str(rails.slice(0, 3)))

func test_every_material_is_the_wards_own_textured_and_none_glows(t: T) -> void:
	var view := _view(8143)
	var bad: Array[String] = []
	var n := 0
	for row: Array in _meshes(view):
		var mesh: MeshInstance3D = row[1]
		n += 1
		var m := mesh.material_override
		var key: Variant = view.colors.find_key(m)
		if key == null or not WardSkin.textured(m) or WardSkin.FLAT_ON_PURPOSE.has(str(key)):
			bad.append("%s: %s" % [mesh.name, str(key)])
		if m is BaseMaterial3D and (m as BaseMaterial3D).emission_enabled:
			bad.append("%s glows" % mesh.name)
	t.check(n > 16, "the dressing's meshes were found (%d)" % n)
	t.check(bad.is_empty(), "every mesh added is in one of the Ward's textured, shaded materials: %s" % str(bad))
	view.free()

static func _r(v: float) -> String:
	return "%d" % roundi(v * 1000.0)

static func _digest(fixture: House, site: Dictionary) -> String:
	var rows := PackedStringArray()
	for p: Array in _parts(fixture, site):
		var b: AABB = p[1]
		rows.append("%s %s %s %s %s %s %s %s" % [p[0], p[2], _r(b.position.x), _r(b.position.y), _r(b.position.z), _r(b.size.x), _r(b.size.y), _r(b.size.z)])
	rows.sort()
	return "%08x" % "|".join(rows).hash()

func test_the_same_seed_dresses_the_same_from_the_house_alone(t: T) -> void:
	for s: int in GOLDEN:
		var a := Ward.new(s, _options())
		var b := Ward.new(s, _options())
		var lines := PackedStringArray()
		for i in a.houses.size():
			var one := _digest(a.houses[i], a.layout.houses[i])
			t.eq(_digest(b.houses[i], b.layout.houses[i]), one, "seed %d house %d: dressed twice the same" % [s, i])
			# From the house's own site and rules alone: a fresh house, outside any Ward's state.
			t.eq(_digest(House.new(a.layout.houses[i], s), a.layout.houses[i]), one, "seed %d house %d: the same from the house alone" % [s, i])
			lines.append(one)
		var got := "%08x" % "\n".join(lines).hash()
		if RECORD:
			print("DR7 %d: \"%s\"," % [s, got])
		else:
			t.eq(got, str(GOLDEN[s]), "seed %d: the dressing as recorded" % s)

## The lights of a view that pair with a box (as tests/test_light_pairs.gd pair_counts: the light's box meets it).
func test_each_mesh_added_meets_few_enough_lamps_and_the_triangles_stay_in_budget(t: T) -> void:
	var cap := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - HEADROOM
	for s: int in [8143, 26, 31827]:
		var view := _view(s)
		var lights: Array[AABB] = []
		for node: Node in view.find_children("*", "OmniLight3D", true, false):
			var l := node as OmniLight3D
			if l.is_visible_in_tree():
				lights.append(l.global_transform * l.get_aabb())
		var worst := 0
		var worst_name := ""
		var tris := 0
		for row: Array in _meshes(view):
			var mesh: MeshInstance3D = row[1]
			var box := mesh.global_transform * mesh.get_aabb()
			var met := 0
			for l: AABB in lights:
				met += 1 if l.intersects(box) else 0
			if met > worst:
				worst = met
				worst_name = "house %d %s" % [int(row[0]), mesh.name]
			tris += mesh.mesh.get_faces().size() / 3
		t.check(lights.size() > 20, "seed %d: the Ward's lamps were found (%d)" % [s, lights.size()])
		t.check(worst <= cap, "seed %d: every mesh added meets at most %d lamps (worst %d, %s)" % [s, cap, worst, worst_name])
		t.check(tris > 1000 and tris <= BUDGET, "seed %d: the dressing adds %d triangles, within %d" % [s, tris, BUDGET])
		t.note("seed %d: %d triangles added, worst mesh meets %d lamps" % [s, tris, worst])
		view.free()

## Every triangle drawn under a house's root, in the root's own frame: [a, b, c, normal, plane distance, name, added].
static func _house_triangles(root: Node3D) -> Array:
	var out := []
	var to_local := root.global_transform.affine_inverse()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf := to_local * mi.global_transform
		var added := mi.is_in_group(D.GROUP)
		var label := "%s/%s" % [mi.get_parent().name, mi.name]
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count := idx.size() if idx.size() > 0 else verts.size()
			for i in range(0, count - 2, 3):
				var a := xf * verts[idx[i] if idx.size() > 0 else i]
				var b := xf * verts[idx[i + 1] if idx.size() > 0 else i + 1]
				var c := xf * verts[idx[i + 2] if idx.size() > 0 else i + 2]
				var nn := (b - a).cross(c - a)
				if nn.length() < 1e-8:
					continue
				nn = nn.normalized()
				out.append([a, b, c, nn, nn.dot(a), label, added])
	return out

## How far two triangles in one plane overlap (tests/prop_prison.gd _overlap_in_plane): zero or less, apart or touching.
static func _overlap_in_plane(p: Array, q: Array, n: Vector3) -> float:
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := n.cross(u)
	var pa: Array[Vector2] = []
	var qa: Array[Vector2] = []
	for i in 3:
		pa.append(Vector2((p[i] as Vector3).dot(u), (p[i] as Vector3).dot(v)))
		qa.append(Vector2((q[i] as Vector3).dot(u), (q[i] as Vector3).dot(v)))
	var least := INF
	for tri: Array[Vector2] in [pa, qa]:
		for i in 3:
			var e := tri[(i + 1) % 3] - tri[i]
			var ax := Vector2(-e.y, e.x).normalized()
			var lo1 := INF
			var hi1 := -INF
			var lo2 := INF
			var hi2 := -INF
			for w in pa:
				lo1 = minf(lo1, w.dot(ax))
				hi1 = maxf(hi1, w.dot(ax))
			for w in qa:
				lo2 = minf(lo2, w.dot(ax))
				hi2 = maxf(hi2, w.dot(ax))
			least = minf(least, minf(hi1, hi2) - maxf(lo1, lo2))
	return least

## Pairs of faces in one plane (within `tol` m), facing the same way and overlapping by more than 2 mm, at least one of
## them added by the dressing.
static func _fighting_faces(root: Node3D, tol: float) -> Array[String]:
	var buckets := {}
	for tr: Array in _house_triangles(root):
		var nn: Vector3 = tr[3]
		var key := "%d,%d,%d|%d" % [roundi(nn.x * 1000), roundi(nn.y * 1000), roundi(nn.z * 1000), roundi(float(tr[4]) * 1000.0)]
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(tr)
	var out: Array[String] = []
	for key: String in buckets.keys():
		var nk := key.get_slice("|", 0)
		var d := int(key.get_slice("|", 1))
		var mine: Array = buckets[key]
		var others: Array = []
		for dd in range(d + 1, d + roundi(tol * 1000.0) + 1):
			others.append_array(buckets.get("%s|%d" % [nk, dd], []))
		for i in mine.size():
			var p: Array = mine[i]
			var cands: Array = mine.slice(i + 1)
			cands.append_array(others)
			for q: Array in cands:
				if not (bool(p[6]) or bool(q[6])):
					continue
				if absf(float(p[4]) - float(q[4])) > tol or (p[3] as Vector3).dot(q[3]) < 0.999:
					continue
				if _overlap_in_plane(p, q, p[3]) > 0.002:
					var cp := ((p[0] as Vector3) + (p[1] as Vector3) + (p[2] as Vector3)) / 3.0
					out.append("%s / %s near (%.2f, %.2f, %.2f), normal %s" % [p[5], q[5], cp.x, cp.y, cp.z, str(-(p[3] as Vector3))])
	return out

func test_no_face_added_shares_a_plane_with_another(t: T) -> void:
	for s: int in [8143, 26, 31827]:
		var view := _view(s)
		var fights: Array[String] = []
		var tris := 0
		for i in view.houses.size():
			var root: Node3D = view.houses[i].root
			tris += _house_triangles(root).size()
			for f: String in _fighting_faces(root, 0.001):
				fights.append("house %d: %s" % [i, f])
		t.check(tris > 1000, "seed %d: the houses' triangles were looked at (%d)" % [s, tris])
		t.check(fights.is_empty(), "seed %d: %d pairs of faces in one plane with a face added, e.g. %s" % [s, fights.size(), "; ".join(PackedStringArray(fights.slice(0, 4)))])
		for f: String in fights.slice(0, 12):
			t.note("  " + f)
		view.free()
