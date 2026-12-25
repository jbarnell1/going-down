extends RefCounted
## WEAR5: the Orderly, the Temp and the Minder look further gone the second and third time their places come round
## (client/resident_wear.gd). Looks only, by the floor's depth alone: a first visit is drawn as it always was; the worn
## figures hang on the same skeleton, stand as tall, cover as much of the picture and are as bright, and cost at most one
## draw more; the scenes that show a resident show the one that is on that floor.

const T = preload("res://tests/t.gd")
const Places = preload("res://sim/places.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Furniture = preload("res://sim/furniture.gd")
const Caught = preload("res://client/caught_scene.gd")
const Wipe = preload("res://client/wipe_scene.gd")

const DECK: Array[StringName] = [&"clinic", &"annex", &"playroom", &"arboretum", &"cycles", &"skeletons", &"annex2"]
const KINDS: Array[String] = ["orderly", "temp", "minder"]
## A first, a second and a third visit of each one's place.
const FLOORS := {"orderly": [1, 8, 15], "temp": [3, 10, 17], "minder": [4, 11, 18]}
const FILES: Array[String] = ["%s_worn.glb", "%s_worn_body2.webp", "%s_worn_body3.webp", "%s_worn_parts.webp"]
## [pose, its clock, how far it is turned from us]
const POSES := {"orderly": [["idle", 1.0, 0.0], ["reach", 0.6, 0.7]], "temp": [["idle", 1.0, 0.0], ["reach", 0.6, 0.7]],
	"minder": [["idle", 1.0, 0.0], ["idle", 1.0, 1.2]]}
const MOST_AREA := 0.10
const MOST_LIGHT := 0.10
const MOST_BYTES := 600 * 1024

static func _plan(depth: int, sd := "wear5") -> Variant:
	return Places.generate(sd, depth, DECK)

static func _view(kind: String) -> Node3D:
	var v: Node3D = OrderlyView.new() if kind == "orderly" else (TempView.new() if kind == "temp" else MinderView.new())
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	return v

static func _enter(v: Node3D, kind: String, fp: Variant, lv: Level = null) -> void:
	if kind == "orderly":
		v.call(&"set_floor", fp, ([] as Array[Furniture.Piece]))
	else:
		v.call(&"set_floor", fp, lv)

static func _skel(v: Node) -> Skeleton3D:
	for s: Skeleton3D in v.find_children("*", "Skeleton3D", true, false):
		if not (s.get_parent() as Node).name.contains("Trolley"):
			return s
	return null

static func _parts(v: Node) -> MeshInstance3D:
	return _skel(v).get_node_or_null(NodePath(ResidentWear.PARTS)) as MeshInstance3D

## The figure's own skinned mesh.
static func _body(v: Node) -> MeshInstance3D:
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null and mi.name != ResidentWear.PARTS:
			return mi
	return null

## Everything drawn, as built: each mesh by its number, its materials' pictures and cut, and where it hangs.
static func _look(v: Node) -> Array:
	var out := []
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		var row := [String(v.get_path_to(mi)), mi.mesh.get_rid(), mi.transform]
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m is ShaderMaterial:
				var tex: Variant = (m as ShaderMaterial).get_shader_parameter("albedo_tex")
				var cut: Variant = (m as ShaderMaterial).get_shader_parameter("scissor")
				row.append([(m as ShaderMaterial).shader.resource_path, (tex as Texture2D).get_rid() if tex is Texture2D else null, float(cut) if cut != null else 0.0])
			elif m is BaseMaterial3D:
				var b := m as BaseMaterial3D
				row.append([b.albedo_texture.get_rid() if b.albedo_texture != null else null, b.transparency, b.cull_mode, b.albedo_color])
		out.append(row)
	return out

static func _pose(kind: String, p: Array) -> Dictionary:
	return {"x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": PI + float(p[2]), "anim": p[0], "animTime": float(p[1])}

static func _tris(m: Mesh) -> int:
	var n := 0
	for i in m.get_surface_count():
		n += (m.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n

# --- when ---------------------------------------------------------------------------------------------------------------

func test_the_depth_alone_says_how_far_gone(t: T) -> void:
	for row: Array in [[1, 0], [2, 0], [3, 0], [4, 0], [7, 0], [8, 1], [9, 1], [10, 1], [11, 1], [14, 1], [15, 2], [16, 2], [17, 2], [18, 2], [21, 2], [22, 2], [40, 2]]:
		t.eq(ResidentWear.step_of(row[0]), row[1], "floor %d" % row[0])
	for kind in KINDS:
		t.check(ResidentWear.has(kind), "%s has its worn figures" % kind)
		for i in 3:
			for sd: String in ["wear5", "another", "third"]:
				var v := _view(kind)
				_enter(v, kind, _plan(FLOORS[kind][i], sd))
				t.eq(int(v.get(&"wear")), i, "%s on floor %d of %s" % [kind, FLOORS[kind][i], sd])
				t.eq(_parts(v) != null, i > 0, "%s on floor %d of %s: added parts" % [kind, FLOORS[kind][i], sd])
				v.free()
	ResidentWear.here = 0

func test_a_first_visit_is_drawn_as_it_was(t: T) -> void:
	for kind in KINDS:
		var v := _view(kind)
		var before := _look(v)
		_enter(v, kind, _plan(FLOORS[kind][0]))
		t.check(_look(v) == before, "%s: nothing drawn is changed by its first floor" % kind)
		var seen := [before]
		for i: int in [1, 2]:
			_enter(v, kind, _plan(FLOORS[kind][i]))
			var now := _look(v)
			t.check(not seen.has(now), "%s: its look on floor %d is one of its own" % [kind, FLOORS[kind][i]])
			seen.append(now)
		_enter(v, kind, _plan(FLOORS[kind][0]))
		t.check(_look(v) == before, "%s: back on a first floor (a new run) it is as it was" % kind)
		v.free()

# --- the same body ------------------------------------------------------------------------------------------------------

func test_the_worn_parts_hang_on_the_same_skeleton(t: T) -> void:
	for kind in KINDS:
		var v := _view(kind)
		var skel := _skel(v)
		var body := _body(v)
		var rest := {}
		for b in skel.get_bone_count():
			rest[skel.get_bone_name(b)] = skel.get_bone_global_rest(b)
		var bones := _look_of_bones(kind, 0)
		var binds := {}
		for i in body.skin.get_bind_count():
			var n := String(body.skin.get_bind_name(i))
			binds[n if n != "" else skel.get_bone_name(body.skin.get_bind_bone(i))] = body.skin.get_bind_pose(i)
		for i: int in [1, 2]:
			_enter(v, kind, _plan(FLOORS[kind][i]))
			var parts := _parts(v)
			if not t.check(parts != null and parts.skin != null, "%s %d: skinned parts" % [kind, i]):
				continue
			t.check(parts.get_node_or_null(parts.skeleton) == skel, "%s %d: on the figure's own skeleton" % [kind, i])
			t.check(_body(v).skin == body.skin, "%s %d: the body's own binding" % [kind, i])
			for b in skel.get_bone_count():
				if not (rest[skel.get_bone_name(b)] as Transform3D).is_equal_approx(skel.get_bone_global_rest(b)):
					t.check(false, "%s %d: bone %s has moved" % [kind, i, skel.get_bone_name(b)])
			var strange := 0
			for j in parts.skin.get_bind_count():
				var n := String(parts.skin.get_bind_name(j))
				if not binds.has(n):
					strange += int(skel.find_bone(n) < 0)
				else:
					var d := (binds[n] as Transform3D) * (parts.skin.get_bind_pose(j) as Transform3D).affine_inverse()
					strange += int(d.origin.length() > 0.002 or not d.basis.is_equal_approx(Basis.IDENTITY) and (d.basis.x - Vector3.RIGHT).length() > 0.01)
			t.eq(strange, 0, "%s %d: parts bound to a bone it has not, or not as its body is" % [kind, i])
			t.check(_look_of_bones(kind, i) == bones, "%s %d: every joint is posed as on a first visit" % [kind, i])
		v.free()

## The joints as posed in each of the test's poses.
static func _look_of_bones(kind: String, visit: int) -> Array:
	var out := []
	var v := _view(kind)
	_enter(v, kind, _plan(FLOORS[kind][visit]))
	for p: Array in POSES[kind]:
		if kind == "minder":
			# Its walk runs on this screen's clock; its clips held still are what can be compared.
			v.call(&"hold_clip", "stand" if float(p[2]) == 0.0 else "walk", 0.3)
		else:
			v.call(&"show_pose", _pose(kind, p), true)
		for b in _skel(v).get_bone_count():
			out.append(_skel(v).get_bone_pose(b))
	v.free()
	return out

# --- what one sees --------------------------------------------------------------------------------------------------------

## The figure in front of a camera 8 m off with nothing else there: how many dots it covers (four to one of the game's
## picture each way) and how bright they are, its feet and its top, its own surfaces only (not what it pushes).
static func _seen(v: Node3D) -> Dictionary:
	const PER_M := 48.0
	const W := 144
	const H := 168
	var depth := PackedFloat32Array()
	depth.resize(W * H)
	depth.fill(-INF)
	var lum := PackedFloat32Array()
	lum.resize(W * H)
	var skel := _skel(v)
	skel.force_update_all_bone_transforms()
	for mi: MeshInstance3D in [_body(v), _parts(v)]:
		if mi == null:
			continue
		var xf: Array[Transform3D] = []
		for b in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = skel.find_bone(mi.skin.get_bind_name(b))
			xf.append(skel.global_transform * skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var bi: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var bw: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var per := bi.size() / vs.size()
			for i in vs.size():
				var q := Vector3.ZERO
				for k in per:
					var w := bw[i * per + k]
					if w > 0.0:
						q += (xf[bi[i * per + k]] * vs[i]) * w
				vs[i] = Vector3(q.x * PER_M + W * 0.5, H - 8 - q.y * PER_M, q.z * PER_M)
			var pic := _picture(mi.get_active_material(s))
			var img: Image = pic.image
			var size := Vector2(img.get_width(), img.get_height())
			for i in range(0, idx.size(), 3):
				var p := vs[idx[i]]
				var q := vs[idx[i + 1]]
				var r := vs[idx[i + 2]]
				var area := (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x)
				if absf(area) < 1e-6 or (bool(pic.one_side) and area < 0.0):
					continue
				var lit := 0.55 + 0.45 * absf((q - p).cross(r - p).normalized().z)
				for y in range(maxi(0, ceili(minf(p.y, minf(q.y, r.y)) - 0.5)), mini(H - 1, floori(maxf(p.y, maxf(q.y, r.y)) - 0.5)) + 1):
					for x in range(maxi(0, ceili(minf(p.x, minf(q.x, r.x)) - 0.5)), mini(W - 1, floori(maxf(p.x, maxf(q.x, r.x)) - 0.5)) + 1):
						var at := Vector2(x + 0.5, y + 0.5)
						var u := ((q.x - at.x) * (r.y - at.y) - (q.y - at.y) * (r.x - at.x)) / area
						var w := ((r.x - at.x) * (p.y - at.y) - (r.y - at.y) * (p.x - at.x)) / area
						if u < 0.0 or w < 0.0 or u + w > 1.0:
							continue
						var z := p.z * u + q.z * w + r.z * (1.0 - u - w)
						if z <= depth[y * W + x]:
							continue
						var tc := (uv[idx[i]] * u + uv[idx[i + 1]] * w + uv[idx[i + 2]] * (1.0 - u - w)) * size
						var c := img.get_pixel(posmod(int(tc.x), int(size.x)), posmod(int(tc.y), int(size.y)))
						if bool(pic.cut) and c.a < 0.5:
							continue
						depth[y * W + x] = z
						lum[y * W + x] = c.get_luminance() * lit
	var n := 0
	var sum := 0.0
	var top := H
	var low := 0
	for y in H:
		for x in W:
			if depth[y * W + x] > -INF:
				n += 1
				sum += lum[y * W + x]
				top = mini(top, y)
				low = maxi(low, y)
	return {"area": n, "light": sum / maxi(n, 1), "tall": (low - top + 1) / PER_M}

static var _images := {}

static func _picture(m: Material) -> Dictionary:
	var tex: Texture2D = null
	var cut := false
	var one := false
	if m is ShaderMaterial:
		tex = (m as ShaderMaterial).get_shader_parameter("albedo_tex") as Texture2D
		var by: Variant = (m as ShaderMaterial).get_shader_parameter("scissor")
		cut = by != null and float(by) > 0.0 or (m as ShaderMaterial).shader.resource_path.contains("minder")
		one = not (m as ShaderMaterial).shader.resource_path.contains("minder_skin")
	else:
		tex = (m as BaseMaterial3D).albedo_texture
		cut = (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		one = (m as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_BACK
	if not _images.has(tex):
		var img := tex.get_image().duplicate() as Image
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		_images[tex] = img
	return {"image": _images[tex], "cut": cut, "one_side": one}

func test_it_is_as_easy_to_see_as_ever(t: T) -> void:
	for kind in KINDS:
		var v := _view(kind)
		for p: Array in (POSES[kind] as Array).slice(0, 1 if t.quick else 2):
			var was := {}
			for i in 3:
				_enter(v, kind, _plan(FLOORS[kind][i]))
				v.call(&"reset")
				v.call(&"show_pose", _pose(kind, p), true)
				var now := _seen(v)
				if i == 0:
					was = now
					t.check(int(was.area) > 900, "%s %s: the figure is in the picture (%d dots)" % [kind, p[0], was.area])
					continue
				var area := float(now.area) / float(was.area) - 1.0
				var light := float(now.light) / float(was.light) - 1.0
				t.note("%s %s, visit %d: outline %+.1f %%, brightness %+.1f %%, %.2f m tall (%.2f)" % [kind, p[0], i + 1, area * 100.0, light * 100.0, now.tall, was.tall])
				t.check(absf(area) <= MOST_AREA, "%s %s, visit %d: its outline is %+.1f %% of the first's" % [kind, p[0], i + 1, area * 100.0])
				t.check(absf(light) <= MOST_LIGHT, "%s %s, visit %d: it is %+.1f %% brighter than the first" % [kind, p[0], i + 1, light * 100.0])
				t.check(absf(float(now.tall) - float(was.tall)) <= 0.13, "%s %s, visit %d: %.2f m tall, the first %.2f m" % [kind, p[0], i + 1, now.tall, was.tall])
		v.free()
	_images.clear()

# --- what it costs --------------------------------------------------------------------------------------------------------

func test_what_it_costs(t: T) -> void:
	for kind in KINDS:
		var bytes := 0
		for f in FILES:
			var path := ResidentWear.DIR + f % kind
			t.check(FileAccess.file_exists(path), "%s is there" % path)
			bytes += FileAccess.get_file_as_bytes(path).size()
			if path.ends_with(".webp"):
				var tex := load(path) as Texture2D
				t.check(tex.get_width() <= 512 and tex.get_height() <= 512, "%s is %d x %d" % [path, tex.get_width(), tex.get_height()])
		t.check(bytes <= MOST_BYTES, "%s: %d KB added" % [kind, bytes / 1024])
		var v := _view(kind)
		var tris := _tris(_body(v).mesh)
		var draws := _body(v).mesh.get_surface_count()
		for i: int in [1, 2]:
			_enter(v, kind, _plan(FLOORS[kind][i]))
			var now := _tris(_body(v).mesh) + _tris(_parts(v).mesh)
			t.check(now <= tris * 1.25, "%s, visit %d: %d triangles, %d at first" % [kind, i + 1, now, tris])
			t.check(_body(v).mesh.get_surface_count() + _parts(v).mesh.get_surface_count() <= draws + 1, "%s, visit %d: one draw more at most" % [kind, i + 1])
			t.note("%s, visit %d: %+.0f %% triangles, %d KB of files in all" % [kind, i + 1, (float(now) / tris - 1.0) * 100.0, bytes / 1024])
		v.free()

# --- its floor's light, and the scenes ------------------------------------------------------------------------------------

func test_its_floors_light_reaches_the_new_parts(t: T) -> void:
	for kind: String in ["temp", "minder"]:
		var fp: Variant = _plan(FLOORS[kind][1])
		var lv := Level.new()
		lv.build(PlanDump.dump(fp, Run.car_geometry(fp), true), fp.seed, fp)
		(Engine.get_main_loop() as SceneTree).root.add_child(lv)
		var v := _view(kind)
		_enter(v, kind, fp, lv)
		var told := []
		if kind == "temp":
			told = lv.panels.map(func(p: Dictionary) -> Variant: return p.get("mat"))
		else:
			told = (lv.get_meta("playroom") as Object).get(&"_lit_mats")
		for i in _parts(v).mesh.get_surface_count():
			var m := _parts(v).get_active_material(i)
			var glows: bool = kind == "minder" and _parts(v).mesh.surface_get_material(i).resource_name.begins_with("Minder_mask")
			t.check(told.has(m) != glows, "%s: surface %d of the added parts goes dark with its floor's lamps" % [kind, i])
			if glows:
				t.check(m == v.get(&"_mask_mat"), "minder: what is left of the card is the card that glows")
		v.free()
		lv.free()
	var tv := _view("temp") as TempView
	_enter(tv, "temp", _plan(FLOORS["temp"][2]))
	var page := tv.paper_hash()
	tv.set_crew("another", [] as Array[String])
	var drawn: Material = null
	for i in _parts(tv).mesh.get_surface_count():
		if _parts(tv).mesh.surface_get_material(i).resource_name.begins_with("temp_face_sheet"):
			drawn = _parts(tv).get_active_material(i)
	t.check(drawn != null and drawn == tv._paper_mat and tv.paper_hash() != page, "the torn page is still the crew's page")
	tv.free()

## Everything about a material that decides how light falls on it: all it is set to but its picture.
static func _lit_as(m: Material) -> Dictionary:
	var out := {}
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		out["shader"] = sm.shader.resource_path
		for u: Dictionary in sm.shader.get_shader_uniform_list():
			if u["name"] != "albedo_tex":
				out[u["name"]] = sm.get_shader_parameter(u["name"])
	elif m != null:
		for p: Dictionary in m.get_property_list():
			var n := str(p["name"])
			if int(p["usage"]) & PROPERTY_USAGE_STORAGE and n != "albedo_texture" and not n.begins_with("resource_") and not n.begins_with("metadata/"):
				out[n] = m.get(n)
	return out

## [corners whose normal or tangent is no direction, triangles whose normals point away from the side they are drawn on,
## all triangles, closed bodies turned inside out, all closed bodies]
static func _shape_of(a: Array) -> Array:
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var tan: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var lost := 0
	for i in nor.size():
		var g := Vector3(tan[i * 4], tan[i * 4 + 1], tan[i * 4 + 2])
		if not (nor[i].is_finite() and g.is_finite() and absf(nor[i].length() - 1.0) < 0.05 and absf(g.length() - 1.0) < 0.05):
			lost += 1
	var ids := {}
	var up: Array[int] = []
	var weld := PackedInt32Array()
	for p in at:
		var key := Vector3i((p * 20000.0).round())
		if not ids.has(key):
			ids[key] = up.size()
			up.append(up.size())
		weld.append(ids[key])
	var top := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	var away := 0
	var edges := {}
	for i in range(0, ix.size(), 3):
		var p := at[ix[i]]
		if (at[ix[i + 2]] - p).cross(at[ix[i + 1]] - p).dot(nor[ix[i]] + nor[ix[i + 1]] + nor[ix[i + 2]]) < 0.0:
			away += 1
		for e in 3:
			var from := weld[ix[i + e]]
			var to := weld[ix[i + (e + 1) % 3]]
			up[top.call(from)] = top.call(to)
			var edge := Vector2i(mini(from, to), maxi(from, to))
			edges[edge] = int(edges.get(edge, 0)) + 1
	var open := {}
	for edge: Vector2i in edges:
		if edges[edge] != 2:
			open[top.call(edge.x)] = true
	var holds := {}
	for i in range(0, ix.size(), 3):
		var body: int = top.call(weld[ix[i]])
		if not open.has(body):
			holds[body] = float(holds.get(body, 0.0)) + at[ix[i]].dot(at[ix[i + 2]].cross(at[ix[i + 1]]))
	return [lost, away, ix.size() / 3, holds.values().filter(func(v: float) -> bool: return v < 0.0).size(), holds.size()]

func test_the_added_parts_take_light_as_the_body_does(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var sc := Caught.new()
	tree.root.add_child(sc)
	for kind in KINDS:
		for i: int in [1, 2]:
			var v := _view(kind)
			var fp: Variant = _plan(FLOORS[kind][i])
			_enter(v, kind, fp)
			sc.prepare(kind)
			for where: Array in [["on its floor", v], ["in the caught scene", sc._figures[kind]["root"]]]:
				var body := _body(where[1])
				var parts := _parts(where[1])
				var what := "%s, visit %d, %s" % [kind, i + 1, where[0]]
				t.check(parts.layers == body.layers and parts.material_override == null and parts.material_overlay == null
					and body.material_override == null and body.material_overlay == null, what + ": lit by the same lamps, nothing drawn over either")
				t.eq(_lit_as(parts.get_active_material(0)), _lit_as(body.get_active_material(0)), what + ": the added parts' material is set as the body's")
			var parts := _parts(v)
			for s in parts.mesh.get_surface_count():
				var a := parts.mesh.surface_get_arrays(s)
				var got := _shape_of(a)
				var what := "%s, visit %d, surface %d of the added parts" % [kind, i + 1, s]
				t.eq(got[0], 0, what + ": corners without a normal or a tangent")
				t.check(got[1] <= got[2] * 0.02, "%s: %d of %d triangles have their normals on the far side" % [what, got[1], got[2]])
				t.eq(got[3], 0, "%s: turned inside out, of %d closed bodies" % [what, got[4]])
				t.check(a[Mesh.ARRAY_COLOR] == null, what + ": no colours at its corners, which the body's material would not know")
				t.note("%s: %d of %d normals on the far side, %d closed bodies" % [what, got[1], got[2], got[4]])
			v.free()
	sc.free()
	ResidentWear.here = 0

func test_the_caught_scene_shows_the_one_on_this_floor(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var sc := Caught.new()
	tree.root.add_child(sc)
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.position = Vector3(3.0, 1.6, -2.0)
	for kind in KINDS:
		var first := []
		var bare := []
		for i: int in [0, 2, 1, 0]:
			ResidentWear.enter(_plan(FLOORS[kind][i]))
			t.check(sc.start(kind, 1000), "%s has its scene" % kind)
			var f: Dictionary = sc._figures[kind]
			t.eq(_parts(f["root"]) != null, i > 0, "%s, floor %d: the caught scene's figure has the added parts" % [kind, FLOORS[kind][i]])
			t.eq(sc.describe(1000).meshes, (_look(f["root"]) as Array).size(), "%s: all of it is the scene's own" % kind)
			var where := []
			for ms: int in [200, 500, 800]:
				where.append([sc.step(1000 + ms, cam), (f["root"] as Node3D).global_transform, sc.face_dist, sc.clip_t])
			if first.is_empty():
				first = where
				bare = _look(f["root"])
			t.check(where == first, "%s, floor %d: the figure stands before the lens as ever" % [kind, FLOORS[kind][i]])
			if i == 0:
				t.check(_look(f["root"]) == bare, "%s: as it was on a first visit" % kind)
	ResidentWear.here = 0
	sc.free()
	cam.free()

## How many dots of the picture are the ink of the page's face (its eyes with what runs from them, its mouth), as `cam` sees
## the figure `root`: what is behind something, cut away or turned from the camera does not count. [all, left half, right half
## of the page]
static func _face_ink(root: Node3D, cam: Camera3D, page: Image) -> Array:
	const W := 480
	const H := 270
	var per := H * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	var see := cam.global_transform.affine_inverse()
	var near := PackedFloat32Array()   # 1 / distance of what is drawn there
	near.resize(W * H)
	var ink := PackedByteArray()
	ink.resize(W * H)
	var face := Rect2(Vector2(TempView.FACE_RECT.position) / Vector2(TempView.PAGE), Vector2(TempView.FACE_RECT.size) / Vector2(TempView.PAGE))
	var skel := _skel(root)
	skel.force_update_all_bone_transforms()
	for mi: MeshInstance3D in [_body(root), _parts(root)]:
		if mi == null:
			continue
		var xf: Array[Transform3D] = []
		for b in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = skel.find_bone(mi.skin.get_bind_name(b))
			xf.append(see * skel.global_transform * skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var bi: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var bw: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var each := bi.size() / vs.size()
			for i in vs.size():
				var q := Vector3.ZERO
				for k in each:
					if bw[i * each + k] > 0.0:
						q += (xf[bi[i * each + k]] * vs[i]) * bw[i * each + k]
				var far := maxf(-q.z, 1e-4)
				vs[i] = Vector3(W * 0.5 + q.x / far * per, H * 0.5 - q.y / far * per, 1.0 / far)
			var paper := mi.mesh.surface_get_material(s).resource_name.begins_with("temp_face_sheet")
			var pic := _picture(mi.get_active_material(s))
			var img: Image = page if paper else pic.image
			var size := Vector2(img.get_size())
			for i in range(0, idx.size(), 3):
				var p := vs[idx[i]]
				var q := vs[idx[i + 1]]
				var r := vs[idx[i + 2]]
				var area := (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x)
				if absf(area) < 1e-6 or (bool(pic.one_side) and area < 0.0) or maxf(p.z, maxf(q.z, r.z)) > 40.0:
					continue
				for y in range(maxi(0, ceili(minf(p.y, minf(q.y, r.y)) - 0.5)), mini(H - 1, floori(maxf(p.y, maxf(q.y, r.y)) - 0.5)) + 1):
					for x in range(maxi(0, ceili(minf(p.x, minf(q.x, r.x)) - 0.5)), mini(W - 1, floori(maxf(p.x, maxf(q.x, r.x)) - 0.5)) + 1):
						var at := Vector2(x + 0.5, y + 0.5)
						var u := ((q.x - at.x) * (r.y - at.y) - (q.y - at.y) * (r.x - at.x)) / area
						var w := ((r.x - at.x) * (p.y - at.y) - (r.y - at.y) * (p.x - at.x)) / area
						if u < 0.0 or w < 0.0 or u + w > 1.0:
							continue
						var z := p.z * u + q.z * w + r.z * (1.0 - u - w)
						if z <= near[y * W + x]:
							continue
						var on := (uv[idx[i]] * (u * p.z) + uv[idx[i + 1]] * (w * q.z) + uv[idx[i + 2]] * ((1.0 - u - w) * r.z)) / z
						var c := img.get_pixel(posmod(int(on.x * size.x), int(size.x)), posmod(int(on.y * size.y), int(size.y)))
						if bool(pic.cut) and c.a < 0.5:
							continue
						near[y * W + x] = z
						ink[y * W + x] = 0 if not (paper and face.has_point(on) and c.get_luminance() < 0.35) else (1 if on.x < 0.5 else 2)
	return [W * H - ink.count(0), ink.count(1), ink.count(2)]

## Caught, one still looks into the face that the crew drew: on every visit an eye and most of the mouth are on what is left
## of the page, flat to the camera, with the ink running from them.
func test_the_caught_scene_still_shows_the_drawn_face(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var cam := Camera3D.new()
	tree.root.add_child(cam)
	cam.position = Vector3(3.0, 1.6, -2.0)
	var sc := Caught.new()
	tree.root.add_child(sc)
	for ms: int in ([700] if t.quick else [450, 700, 900]):
		var was := []
		for i in 3:
			ResidentWear.enter(_plan(FLOORS["temp"][i]))
			t.check(sc.start("temp", 0), "it has its scene")
			sc.step(ms, cam)
			var page := (sc._paper_mat.albedo_texture as Texture2D).get_image()
			var now := _face_ink(sc._figures["temp"]["root"], cam, page)
			if i == 0:
				was = now
				t.check(int(was[0]) > 300, "%d ms: the drawn face is in the picture (%d dots of ink)" % [ms, was[0]])
				continue
			t.note("%d ms, visit %d: %d dots of the face's ink, %d on a first visit; by halves of the page %s, %s" % [ms, i + 1, now[0], was[0], now.slice(1), was.slice(1)])
			t.check(int(now[0]) * 100 >= int(was[0]) * 40, "%d ms, visit %d: %d dots of the drawn face's ink are seen, %d on a first visit" % [ms, i + 1, now[0], was[0]])
			t.check(maxf(float(now[1]) / was[1], float(now[2]) / was[2]) >= 0.75, "%d ms, visit %d: one half of the face is whole, its eye and its half of the mouth" % [ms, i + 1])
	sc.free()
	cam.free()
	_images.clear()
	ResidentWear.here = 0

func test_the_wipe_and_the_second_orderly_show_it_too(t: T) -> void:
	var fp: Variant = _plan(8)
	var v := _view("orderly") as OrderlyView
	v.use_second_look()
	_enter(v, "orderly", fp)
	var body := _body(v).get_active_material(0) as BaseMaterial3D
	var own := _view("orderly") as OrderlyView
	_enter(own, "orderly", fp)
	t.check(_parts(v) != null and _parts(own) != null, "both Orderlies of floor 8 are worn")
	t.check(body.albedo_color != (_body(own).get_active_material(0) as BaseMaterial3D).albedo_color or body.albedo_texture != (_body(own).get_active_material(0) as BaseMaterial3D).albedo_texture,
		"and the second still has a look of its own")
	v.free()
	own.free()
	for row: Array in [["orderly", 15, 2], ["temp", 10, 1], ["minder", 4, 0]]:
		var plan: Variant = _plan(row[1])
		var lv := Level.new()
		lv.build(PlanDump.dump(plan, Run.car_geometry(plan), true), plan.seed, plan)
		(Engine.get_main_loop() as SceneTree).root.add_child(lv)
		var w := Wipe.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(w)
		w.begin({"at": 0.0, "depth": row[1], "day": 1, "by": row[0], "n": 1, "last": false}, plan, lv, lv, "wear5", [] as Array[String], false)
		var walker: Node3D = null
		for c in w.get_children():
			if c is OrderlyView or c is TempView or c is MinderView:
				walker = c as Node3D
		if t.check(walker != null, "%s walks into the lift" % row[0]):
			t.eq(int(walker.get(&"wear")), row[2], "%s of floor %d in the lift" % [row[0], row[1]])
		w.free()
		lv.free()
	ResidentWear.here = 0
