# The Groundskeeper, the Rigger and the Reactor's four, as they look the second and the third time their place comes
# (client/worn_figure.gd; the models: assets_src/blender/wear_residents_b). For looks only, so what is held here is that
# they are still themselves:
#   1. the state follows from the floor's number alone, and the views read it from the floor they are on;
#   2. on a first visit nothing at all is set, and a figure that has been worn goes back to exactly that;
#   3. the new parts hang on the same bones in the same rest pose, and stand no higher than the figure does;
#   4. seen from 8 m the outline's area and its brightness are within a tenth of the first state's, from round about and in
#      more than one pose;
#      and the parts are drawn as he is, by the same lamps, their paint within a quarter of his as the screen shows it;
#   5. the budgets: file sizes, pictures, triangles, one more thing to draw a figure, and not one triangle more on the
#      Reactor's floor;
#   6. a bone that the parts need and do not find: the figure looks as ever, and nothing fails. No clip is named by them;
#   7. the caught scene's figure is as worn as the floor's own;
#   8. the numbers and the drawings on the four's screens can still be told.
extends RefCounted

const T = preload("res://tests/t.gd")
const Worn = preload("res://client/worn_figure.gd")
const Keeper = preload("res://client/groundskeeper_view.gd")
const Crew = preload("res://client/station_crew_view.gd")
const Ward = preload("res://client/ward/view.gd")
const Caught = preload("res://client/caught_scene.gd")
const Faces = preload("res://client/station_faces.gd")
const Station = preload("res://sim/station.gd")
const StationTest = preload("res://tests/test_station_view.gd")
const LocalRoom = preload("res://net/local_room.gd")
const PlayLink = preload("res://client/play_link.gd")
const Main = preload("res://client/main.gd")

const DIR := "res://assets/entities/worn/"
const LIMIT := 0.10
const BYTES := 600 * 1024
## From 8 m a dot of the game's picture is about this wide.
const DOT := 0.04
## A side of a part may grow by this much (m) when every joint is turned at random by up to 40 degrees at once: the lines
## from his knees to his back do, over their whole length of two metres.
const STRETCH := 0.35

class Told extends Node:
	var depth := 0
	var plan := {}

## What the game asks its client for when it enters the Ward.
class Heard extends RefCounted:
	var events := []
	var tuning: Variant = null

static func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

static func _floor(depth: int) -> Told:
	var l := Told.new()
	l.plan = {"depth": depth}
	l.depth = depth
	return l

static func _parts(figure: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for m: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if m.name == Worn.NODE and not m.is_queued_for_deletion():
			out.append(m)
	return out

static func _skeleton(figure: Node) -> Skeleton3D:
	return figure.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D

static func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n

## [the figure's root, the node with the look] of `kind` in state `how`, in the tree.
static func _figure(kind: String, how: int, seat := 1) -> Node3D:
	match kind:
		"keeper":
			var k := (load(Keeper.MODEL_NEW) as PackedScene).instantiate() as Node3D
			_root().add_child(k)
			Keeper.wear(k, how)
			return k
		"rigger":
			var r := (load(Ward.RIGGER_V2_PATH) as PackedScene).instantiate() as Node3D
			_root().add_child(r)
			Worn.dress(r, Worn.RIGGER_KIT, Worn.RIGGER_SKIN, how)
			return r
	var v := CrewView.new()
	_root().add_child(v)
	v.set_process(false)
	var was := Crew.worn_now
	Crew.worn_now = how
	var dresser := Crew.new()
	dresser._dress(v, seat)
	dresser.free()
	Crew.worn_now = was
	return v

## Everything a figure shows, to compare: each mesh, what it is painted with, and how that is cut.
static func _sign(figure: Node) -> Array:
	var out := []
	for m: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if m.is_queued_for_deletion() or m.mesh == null:
			continue
		var row := [str(m.name), m.visible, m.mesh.get_rid()]
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat is ShaderMaterial:
				var tex: Variant = (mat as ShaderMaterial).get_shader_parameter("tex")
				row.append([(tex as Texture2D).get_rid() if tex != null else null, float((mat as ShaderMaterial).get_shader_parameter("scissor"))])
			else:
				row.append(mat.get_rid() if mat != null else null)
		out.append(row)
	return out

# --- 1. which state ---------------------------------------------------------------------------------------------------

func test_the_state_follows_the_floors_number_alone(t: T) -> void:
	for d in range(0, 30):
		t.eq(Worn.step(d), 0 if d <= 7 else (1 if d <= 14 else 2), "floor %d" % d)
	t.eq(Worn.step_of(null), 0, "no floor: as on a first visit")
	for row: Array in [[5, 0], [12, 1], [19, 2], [5, 0]]:
		var lv := _floor(row[0])
		var k := Keeper.new()
		k.figure_model = Keeper.MODEL_NEW
		_root().add_child(k)
		k.set_floor(lv)
		t.eq(_parts(k).size(), 1 if row[1] > 0 and Keeper.model_path() == Keeper.MODEL_NEW else 0, "the Groundskeeper on floor %d" % row[0])
		t.eq(Keeper.worn_now, row[1], "and what the caught scene is told")
		k.free()
		var r := (load(Ward.RIGGER_V2_PATH) as PackedScene).instantiate() as Node3D
		_root().add_child(r)
		var ward := _floor(row[0] + 1)
		t.eq(Worn.dress_rigger(r, ward), row[1] > 0, "the Rigger on floor %d" % ward.depth)
		r.free()
		ward.free()
		lv.free()
	var bare := Node.new()
	t.eq(Worn.step_at(bare), 0, "a view that is not told its floor: as on a first visit")
	bare.free()

## The Ward as the game makes it (client/main.gd), on each of its floors, both ways: ahead, on the ride there, and on arrival
## where nothing was made ahead. The Rigger that hangs there is as worn as the floor, without anyone having told him.
func test_the_ward_the_game_builds_has_him_as_worn_as_its_floor(t: T) -> void:
	for row: Array in [[6, 0], [13, 1], [20, 2]]:
		for ride: bool in [true, false]:
			var main := Main.new()
			main.hud = Hud.new()
			main.link = PlayLink.new(LocalRoom.new(), true)
			main.announcer = Announcer.new()
			main.warm_up = Main.WarmUpScript.new()
			main._seen_phase = "riding"
			main.world = Node3D.new()
			_root().add_child(main.world)
			var ward: Variant = null
			if ride:
				var ahead := {"floor": {"dict": {"depth": row[0]}}}
				main._ahead_ward(ahead, 8143, [])
				ward = ahead.get("ward")
			else:
				main.snap = {"depth": row[0]}
				main._enter_ward_floor(8143, Heard.new())
				ward = main._ward_floor
			var what := "floor %d, made %s" % [row[0], "on the ride" if ride else "on arrival"]
			var rigger: Node = ward.view.rigger if ward != null and ward.view != null else null
			if t.check(rigger != null, "%s: the Ward and its Rigger are there" % what):
				var worn := _parts(rigger)
				t.eq(worn.size(), 1 if row[1] > 0 else 0, "%s: new parts on the Rigger" % what)
				if not worn.is_empty() and row[1] > 0:
					t.check(worn[0].mesh == Worn._part(Worn.RIGGER_KIT, "worn_%d" % (row[1] + 1))["mesh"], "%s: those of state %d" % [what, row[1] + 1])
			main.world.free()
			main.announcer.free()
			main.warm_up.free()
			main.hud.free()
			main.free()

func test_the_reactors_four_are_as_worn_as_their_floor_and_cost_no_triangle_more(t: T) -> void:
	var cost := {}
	for depth: int in [7, 14, 21]:
		var lv: Level = StationTest._level(Station.generate_station("wear-b", depth))
		var four := lv.find_child("StationCrew", true, false)
		if not t.check(four != null and four.figures.size() == 4, "floor %d has its four" % depth):
			lv.free()
			continue
		cost[depth] = 0
		for i in 4:
			var v: CrewView = four.figures[i]
			t.eq(_parts(v).size(), 0 if depth == 7 else 1, "floor %d, seat %d" % [depth, i + 1])
			cost[depth] += _tris(v.body_mesh.mesh)
			for p in _parts(v):
				cost[depth] += _tris(p.mesh)
		lv.free()
	t.note("the four: %s triangles" % str(cost))
	t.check(int(cost.get(14, 1 << 30)) <= int(cost.get(7, 0)), "floor 14's four are no more triangles than floor 7's")
	t.check(int(cost.get(21, 1 << 30)) <= int(cost.get(7, 0)), "nor are floor 21's")
	Crew.worn_now = 0

# --- 2. the first visit -----------------------------------------------------------------------------------------------

func test_on_a_first_visit_nothing_is_set_and_it_can_be_gone_back_to(t: T) -> void:
	for kind: String in ["keeper", "rigger", "crew"]:
		var f := _figure(kind, 0)
		var first := _sign(f)
		t.eq(_parts(f).size(), 0, kind + ": no new part")
		if kind != "crew":
			var raw := (load(Keeper.MODEL_NEW if kind == "keeper" else Ward.RIGGER_V2_PATH) as PackedScene).instantiate()
			t.eq(first, _sign(raw), kind + ": as its own file has it")
			raw.free()
		for how: int in [1, 2, 0]:
			match kind:
				"keeper": Keeper.wear(f, how)
				"rigger": Worn.dress(f, Worn.RIGGER_KIT, Worn.RIGGER_SKIN, how)
				_: Crew.wear(f as CrewView, 1, how)
			t.eq(_parts(f).size(), mini(how, 1), "%s: one part at most, state %d" % [kind, how + 1])
			t.check((_sign(f) == first) == (how == 0), "%s: state %d is %s the first" % [kind, how + 1, "just" if how == 0 else "not"])
		f.free()

# --- 3. the same body -------------------------------------------------------------------------------------------------

func test_the_parts_hang_on_the_same_bones_and_stand_no_higher(t: T) -> void:
	for kind: String in ["keeper", "rigger", "crew"]:
		var kit := (load(DIR + kind + "_worn.glb") as PackedScene).instantiate()
		var mine := _skeleton(kit)
		t.eq(kit.find_children("*", "AnimationPlayer", true, false).size(), 0, kind + ": the parts bring no clip")
		var f := _figure(kind, 0)
		var own := _skeleton(f)
		var off := 0.0
		for b in mine.get_bone_count():
			var o := own.find_bone(mine.get_bone_name(b))
			if not t.check(o >= 0, "%s: %s is a bone of the figure" % [kind, mine.get_bone_name(b)]):
				continue
			var a := mine.get_bone_global_rest(b)
			var c := own.get_bone_global_rest(o)
			off = maxf(off, a.origin.distance_to(c.origin) + a.basis.x.distance_to(c.basis.x) + a.basis.y.distance_to(c.basis.y))
		t.check(off < 0.01, "%s: the rest pose is the figure's (%.4f)" % [kind, off])
		var body := Worn._body(f)
		var top := body.get_aabb().end.y
		for p: MeshInstance3D in kit.find_children("worn_*", "MeshInstance3D", true, false):
			t.check(p.get_aabb().end.y <= top + 0.01, "%s %s: no higher than the figure (%.2f, %.2f)" % [kind, p.name, p.get_aabb().end.y, top])
			t.check(p.get_aabb().position.y >= body.get_aabb().position.y - 0.01, "%s %s: nor lower" % [kind, p.name])
			var a := p.mesh.surface_get_arrays(0)
			var ww: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := ww.size() / (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var loose := 0
			for i in range(0, ww.size(), per):
				var sum := 0.0
				for k in per:
					sum += ww[i + k]
				loose += int(absf(sum - 1.0) > 0.02)
			t.eq(loose, 0, "%s %s: every corner is held by bones" % [kind, p.name])
		kit.free()
		f.free()

# --- 4. seen from 8 m -------------------------------------------------------------------------------------------------

## The figure's meshes as they are posed now: [corners, index, uv, colours, picture or null, tint, cut, both sides].
static func _posed(figure: Node3D) -> Array:
	var out := []
	for m: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.visible or m.is_queued_for_deletion() or m.skin == null:
			continue
		var sk := m.get_node(m.skeleton) as Skeleton3D
		var mats: Array[Transform3D] = []
		for i in m.skin.get_bind_count():
			var b := sk.find_bone(m.skin.get_bind_name(i)) if m.skin.get_bind_name(i) != &"" else m.skin.get_bind_bone(i)
			mats.append(sk.global_transform * sk.get_bone_global_pose(b) * m.skin.get_bind_pose(i))
		for s in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(s)
			var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bb: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var ww: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := bb.size() / vv.size()
			var pos := PackedVector3Array()
			pos.resize(vv.size())
			for i in vv.size():
				var q := Vector3.ZERO
				for k in per:
					var w := ww[i * per + k]
					if w > 0.0:
						q += (mats[bb[i * per + k]] * vv[i]) * w
				pos[i] = q
			var mat := m.get_active_material(s)
			var tex: Texture2D = null
			var tint := Color.WHITE
			var cut := false
			var both := false
			var colours := false
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				tex = bm.albedo_texture
				tint = bm.albedo_color
				cut = bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				both = bm.cull_mode == BaseMaterial3D.CULL_DISABLED
				colours = bm.vertex_color_use_as_albedo
			elif mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				tex = sm.get_shader_parameter("tex")
				tint = sm.get_shader_parameter("albedo")
				cut = float(sm.get_shader_parameter("scissor")) > 0.0
				colours = float(sm.get_shader_parameter("use_vcol")) > 0.0
			var img: Image = null
			if tex != null:
				img = tex.get_image().duplicate()
				if img.is_compressed():
					img.decompress()
			out.append([pos, a[Mesh.ARRAY_INDEX], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_COLOR] if colours else null, img, tint, cut, both])
	return out

## [dots covered, their mean brightness] of a posed figure seen level from `way`.
static func _seen(meshes: Array, way: float) -> Vector2:
	var right := Vector3(cos(way), 0, -sin(way))
	var into := Vector3(-sin(way), 0, -cos(way))
	var near := {}
	var light := {}
	for m: Array in meshes:
		var pos: PackedVector3Array = m[0]
		var index: PackedInt32Array = m[1]
		var img: Image = m[4]
		var flat := PackedVector3Array()
		flat.resize(pos.size())
		for i in pos.size():
			flat[i] = Vector3(pos[i].dot(right) / DOT, pos[i].y / DOT, pos[i].dot(into))
		for i in range(0, index.size(), 3):
			var a := flat[index[i]]
			var b := flat[index[i + 1]]
			var c := flat[index[i + 2]]
			var det := (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
			if absf(det) < 1e-9 or (det > 0.0 and not m[7]):
				continue
			for y in range(ceili(minf(a.y, minf(b.y, c.y)) - 0.5), floori(maxf(a.y, maxf(b.y, c.y)) - 0.5) + 1):
				for x in range(ceili(minf(a.x, minf(b.x, c.x)) - 0.5), floori(maxf(a.x, maxf(b.x, c.x)) - 0.5) + 1):
					var px := x + 0.5 - a.x
					var py := y + 0.5 - a.y
					var u := (px * (c.y - a.y) - (c.x - a.x) * py) / det
					var v := ((b.x - a.x) * py - px * (b.y - a.y)) / det
					if u < 0.0 or v < 0.0 or u + v > 1.0:
						continue
					var z := a.z + (b.z - a.z) * u + (c.z - a.z) * v
					var at := Vector2i(x, y)
					if near.has(at) and near[at] <= z:
						continue
					var col: Color = m[5]
					col = col.srgb_to_linear()
					if img != null and m[2] != null:
						var uv: PackedVector2Array = m[2]
						var w := uv[index[i]] * (1.0 - u - v) + uv[index[i + 1]] * u + uv[index[i + 2]] * v
						var tx := img.get_pixel(posmod(int(floorf(w.x * img.get_width())), img.get_width()), posmod(int(floorf(w.y * img.get_height())), img.get_height()))
						if m[6] and tx.a < 0.5:
							continue
						col *= tx.srgb_to_linear()
					if m[3] != null:
						var cc: PackedColorArray = m[3]
						# The game's renderer takes a corner's colour for what is shown on the screen.
						col *= (cc[index[i]] * (1.0 - u - v) + cc[index[i + 1]] * u + cc[index[i + 2]] * v).srgb_to_linear()
					near[at] = z
					light[at] = col.r * 0.2126 + col.g * 0.7152 + col.b * 0.0722
	var sum := 0.0
	for k: Vector2i in light:
		sum += light[k]
	return Vector2(light.size(), sum / maxf(1.0, light.size()))

func test_from_eight_metres_it_is_as_large_and_as_bright(t: T) -> void:
	var poses := {"keeper": ["listen", "walk", "snatch"], "rigger": ["hang", "climb", "reach"], "crew": ["get_up", "run", "crawl"]}
	for kind: String in poses:
		var clips: Array = poses[kind]
		var seats := [1, 2] if kind == "crew" and t.quick else ([1, 2, 3, 4] if kind == "crew" else [1])
		var area := [0.0, 0.0, 0.0]
		var light := [0.0, 0.0, 0.0]
		for how in 3:
			for seat: int in seats:
				var f := _figure(kind, how, seat)
				var ap := f.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
				for clip: String in (clips.slice(0, 2) if t.quick else clips):
					if not t.check(ap.has_animation(clip), "%s has the clip %s" % [kind, clip]):
						continue
					ap.play(clip)
					ap.seek(ap.get_animation(clip).length * 0.4, true)
					_skeleton(f).force_update_all_bone_transforms()
					var meshes := _posed(f)
					for k in (3 if t.quick else 6):
						var s := _seen(meshes, k * TAU / (3 if t.quick else 6) + 0.3)
						area[how] += s.x
						light[how] += s.x * s.y
				f.free()
		if not t.check(area[0] > 300.0, "%s was drawn (%d dots)" % [kind, int(area[0])]):
			continue
		for how: int in [1, 2]:
			var a: float = area[how] / area[0]
			var b: float = (light[how] / area[how]) / (light[0] / area[0])
			t.note("%s, state %d: area %.3f, brightness %.3f" % [kind, how + 1, a, b])
			t.check(absf(a - 1.0) <= LIMIT, "%s, state %d: its outline is as large (%.3f)" % [kind, how + 1, a])
			t.check(absf(b - 1.0) <= LIMIT, "%s, state %d: it is as bright (%.3f)" % [kind, how + 1, b])

# --- 4b. lit as he is -------------------------------------------------------------------------------------------------

## How light a mesh's paint is as it is shown on the screen (0 to 1), by area. The game's renderer (Compatibility) takes a
## corner's colour for what is shown, as it takes a picture's: a part whose file holds linear colours is a sixth as light.
static func _paint_shown(mesh: Mesh, surface: int, mat: Material) -> float:
	var a := mesh.surface_get_arrays(surface)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var vcol := false
	var tex: Texture2D = null
	if mat is BaseMaterial3D:
		vcol = (mat as BaseMaterial3D).vertex_color_use_as_albedo
		tex = (mat as BaseMaterial3D).albedo_texture
	else:
		vcol = float((mat as ShaderMaterial).get_shader_parameter("use_vcol")) > 0.0
		tex = (mat as ShaderMaterial).get_shader_parameter("tex")
	var img: Image = null
	if tex != null and a[Mesh.ARRAY_TEX_UV] != null:
		img = tex.get_image().duplicate()
		if img.is_compressed():
			img.decompress()
	var sum := 0.0
	var all := 0.0
	for i in range(0, index.size(), 3):
		var area := (pos[index[i + 1]] - pos[index[i]]).cross(pos[index[i + 2]] - pos[index[i]]).length()
		var c := Color.WHITE
		if img != null:
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var w := (uv[index[i]] + uv[index[i + 1]] + uv[index[i + 2]]) / 3.0
			c = img.get_pixel(posmod(int(w.x * img.get_width()), img.get_width()), posmod(int(w.y * img.get_height()), img.get_height()))
			if c.a < 0.5:
				continue
		if vcol:
			var cc: PackedColorArray = a[Mesh.ARRAY_COLOR]
			c *= (cc[index[i]] + cc[index[i + 1]] + cc[index[i + 2]]) / 3.0
		sum += area * (c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722)
		all += area
	return sum / maxf(all, 1e-9)

const SAME := ["shading_mode", "diffuse_mode", "specular_mode", "metallic", "emission_enabled", "disable_ambient_light", "disable_fog",
	"disable_receive_shadows", "normal_enabled", "ao_enabled", "backlight_enabled", "rim_enabled", "blend_mode", "no_depth_test"]

func test_the_parts_are_lit_as_he_is(t: T) -> void:
	for kind: String in ["keeper", "rigger", "crew"]:
		for how: int in [1, 2]:
			for seat: int in ([1, 2, 3, 4] if kind == "crew" else [1]):
				var name := "%s %d, state %d" % [kind, seat, how + 1]
				var f := _figure(kind, how, seat)
				var body := Worn._body(f)
				var part := _parts(f)[0]
				t.eq(part.layers, body.layers, name + ": the same lamps reach them")
				t.eq(part.skeleton.is_empty(), false, name + ": they are skinned")
				var a := body.get_active_material(0)
				var b := part.get_active_material(0)
				t.eq(b.get_class(), a.get_class(), name + ": drawn in the same way")
				if a is BaseMaterial3D and b is BaseMaterial3D:
					for flag: String in SAME:
						t.eq(b.get(flag), a.get(flag), "%s: %s" % [name, flag])
					t.check(absf((a as BaseMaterial3D).roughness - (b as BaseMaterial3D).roughness) <= 0.15, name + ": as rough")
				elif a is ShaderMaterial and b is ShaderMaterial:
					t.eq((b as ShaderMaterial).shader, (a as ShaderMaterial).shader, name + ": the same shader")
					for u: String in ["emit", "triplanar", "rise"]:
						t.eq((b as ShaderMaterial).get_shader_parameter(u), (a as ShaderMaterial).get_shader_parameter(u), "%s: %s" % [name, u])
				# The sides that are drawn look outwards, and so do their normals.
				var m := part.mesh.surface_get_arrays(0)
				var pos: PackedVector3Array = m[Mesh.ARRAY_VERTEX]
				var nor: PackedVector3Array = m[Mesh.ARRAY_NORMAL]
				var index: PackedInt32Array = m[Mesh.ARRAY_INDEX]
				var against := 0
				var inside := 0.0
				for i in range(0, index.size(), 3):
					var p := pos[index[i]]
					var way := (pos[index[i + 2]] - p).cross(pos[index[i + 1]] - p)
					against += int(way.dot(nor[index[i]] + nor[index[i + 1]] + nor[index[i + 2]]) < 0.0)
					inside += p.dot(way)
				t.check(against * 100 <= index.size() / 3 * 4, "%s: %d of %d sides have normals that look inwards" % [name, against, index.size() / 3])
				t.check(inside > 0.0, name + ": the parts are not inside out")
				var his := _paint_shown(body.mesh, 0, a)
				var new := _paint_shown(part.mesh, 0, b)
				if seat == 1:
					t.note("%s: his paint %.3f, the parts' %.3f, %.2f of it" % [name, his, new, new / his])
				t.check(new >= his * 0.75 and new <= his * 1.25, "%s: the parts' paint is within a quarter of his (%.2f)" % [name, new / his])
				f.free()

# --- 5. budgets -------------------------------------------------------------------------------------------------------

func test_the_budgets(t: T) -> void:
	for kind: String in ["keeper", "rigger", "crew"]:
		var bytes := 0
		var found := 0
		for file in ResourceLoader.list_directory(DIR):
			if not file.begins_with(kind + "_"):
				continue
			found += 1
			var raw := FileAccess.open(DIR + file, FileAccess.READ)
			if raw != null:
				bytes += raw.get_length()
			if file.ends_with(".webp"):
				var tex := load(DIR + file) as Texture2D
				t.check(maxi(tex.get_width(), tex.get_height()) <= 512, "%s: %d x %d" % [file, tex.get_width(), tex.get_height()])
				t.check(tex.get_image().has_mipmaps(), file + " has its smaller copies")
		t.check(found >= 3, "%s: its files are there (%d)" % [kind, found])
		t.check(bytes <= BYTES, "%s: %d bytes" % [kind, bytes])
		for how: int in [1, 2]:
			for seat: int in ([1, 2, 3, 4] if kind == "crew" else [1]):
				var bare := _figure(kind, 0, seat)
				var was := _tris(Worn._body(bare).mesh)
				bare.free()
				var f := _figure(kind, how, seat)
				var name := "%s %d, state %d" % [kind, seat, how + 1]
				var p := _parts(f)
				if t.eq(p.size(), 1, name + ": one more thing to draw"):
					t.eq(p[0].mesh.get_surface_count(), 1, name + ": with one paint")
					var now := _tris(Worn._body(f).mesh) + _tris(p[0].mesh)
					var most := was if kind == "crew" else was * 5 / 4
					t.check(now <= most, "%s: %d triangles, at most %d" % [name, now, most])
				f.free()

# --- 6. a skeleton that has changed -----------------------------------------------------------------------------------

func test_a_missing_bone_leaves_the_figure_as_ever(t: T) -> void:
	for kind: String in ["keeper", "rigger"]:
		var path: String = Keeper.MODEL_NEW if kind == "keeper" else Ward.RIGGER_V2_PATH
		var kit: String = DIR + kind + "_worn.glb"
		var used := {}
		for how: int in [1, 2]:
			var part := Worn._part(kit, "worn_%d" % (how + 1))
			for i: int in part["used"]:
				used[str((part["skin"] as Skin).get_bind_name(i))] = true
		var names := used.keys()
		t.check(names.size() > 3, "%s: the parts use %d bones" % [kind, names.size()])
		for name: String in (names.slice(0, 4) if t.quick else names):
			var f := (load(path) as PackedScene).instantiate() as Node3D
			_root().add_child(f)
			var first := _sign(f)
			var sk := _skeleton(f)
			sk.set_bone_name(sk.find_bone(name), "renamed")
			var some := false
			for how: int in [1, 2]:
				var on := Worn.dress(f, kit, DIR + kind, how)
				var needs := false
				var part := Worn._part(kit, "worn_%d" % (how + 1))
				for i: int in part["used"]:
					needs = needs or str((part["skin"] as Skin).get_bind_name(i)) == name
				some = some or needs
				t.eq(on, not needs, "%s without %s, state %d" % [kind, name, how + 1])
				if needs:
					t.check(_sign(f) == first, "%s without %s, state %d: as ever, nothing cut and nothing hung" % [kind, name, how + 1])
			t.check(some, name + " is one that some part needs")
			f.free()
		# One that no part hangs on may go, and the parts are drawn.
		var f := (load(path) as PackedScene).instantiate() as Node3D
		_root().add_child(f)
		var sk := _skeleton(f)
		for b in sk.get_bone_count():
			if not used.has(sk.get_bone_name(b)):
				sk.set_bone_name(b, "renamed")
				t.check(Worn.dress(f, kit, DIR + kind, 2), "%s: a bone that no part hangs on may be gone" % kind)
				var skin := _parts(f)[0].skin
				for i in skin.get_bind_count():
					t.check(sk.find_bone(skin.get_bind_name(i)) >= 0, "%s: bind %d is a bone that is there" % [kind, i])
				break
		f.free()

## The parts know no clip: in poses that no clip of today has, none of them is torn or drawn out into a thread.
func test_the_parts_hold_in_poses_that_no_clip_has(t: T) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	for how: int in [1, 2]:
		var f := _figure("rigger", how)
		var sk := _skeleton(f)
		var a := _parts(f)[0].mesh.surface_get_arrays(0)
		var rest: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var worst := 0.0
		for round in (3 if t.quick else 12):
			for b in sk.get_bone_count():
				var turn := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized()
				sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(turn, rng.randf_range(-0.7, 0.7)))
			sk.force_update_all_bone_transforms()
			var now := PackedVector3Array()
			for m: Array in _posed(f):
				if (m[0] as PackedVector3Array).size() == rest.size():
					now = m[0]
			if not t.eq(now.size(), rest.size(), "the parts are drawn"):
				break
			for i in index.size():
				var p := index[i]
				var q := index[i + 1 if i % 3 < 2 else i - 2]
				worst = maxf(worst, now[p].distance_to(now[q]) - rest[p].distance_to(rest[q]))
		t.note("state %d: a side grows by %.2f m at most" % [how + 1, worst])
		t.check(worst < STRETCH, "state %d: no side of any part grows by more than %.2f m (%.2f)" % [how + 1, STRETCH, worst])
		f.free()

# --- 7. caught --------------------------------------------------------------------------------------------------------

func test_the_caught_scene_shows_the_floors_own(t: T) -> void:
	var c := Caught.new()
	_root().add_child(c)
	for how: int in [0, 1, 2, 0]:
		Keeper.worn_now = how
		Crew.worn_now = how
		for kind: String in ["keeper", "crew"]:
			c.prepare(kind)
			var f: Dictionary = c._figures.get(kind, {})
			if t.check(not f.is_empty(), kind + " is there"):
				t.eq(_parts(f["root"]).size(), mini(how, 1) if kind == "crew" or Keeper.model_path() == Keeper.MODEL_NEW else 0, "%s, state %d" % [kind, how + 1])
		if c._figures.has("crew"):
			for seat: int in [3, 1]:
				c._dress_crew(c._figures["crew"], seat)
				var v: CrewView = c._figures["crew"]["root"]
				var tex: Texture2D = (v._mats["convict_suit"] as ShaderMaterial).get_shader_parameter("tex")
				if how > 0:
					t.eq(tex.resource_path, Crew.WORN_SUIT % [how + 1, seat], "the suit of the seat that has the player")
	Keeper.worn_now = 0
	Crew.worn_now = 0
	c.free()

# --- 8. told apart ----------------------------------------------------------------------------------------------------

func test_the_numbers_and_the_drawings_are_still_there(t: T) -> void:
	for seat: int in [1, 2, 3, 4]:
		var hashes := {}
		for how in 3:
			var v := _figure("crew", how, seat) as CrewView
			var patch: Texture2D = (v._mats["number_patch"] as ShaderMaterial).get_shader_parameter("tex")
			hashes[CrewView.texture_hash(patch)] = true
			v.free()
		t.eq(hashes.size(), 1, "seat %d: the same number in every state" % seat)
		# The drawings are pale lines on dark glass; the first visit's crack and dead band take a little of them already.
		var own := Faces.drawing(seat)
		var first := 0
		for how in 3:
			var img := Faces.damaged(seat, how).get_image()
			var lines := 0
			var left := 0
			var out := 0
			for y in Faces.N:
				for x in Faces.N:
					var was := own.get_pixel(x, y)
					var now := img.get_pixel(x, y)
					if was.get_luminance() > 0.6:
						lines += 1
						left += int(now.get_luminance() > 0.6)
					elif now.r > now.b + 0.03 and now.get_luminance() < 0.3:
						out += 1
			if how == 0:
				first = left
			t.check(lines > 60 and left >= first and left * 4 >= lines * 3, "seat %d, state %d: %d of the drawing's %d dots are there (%d on a first visit)" % [seat, how + 1, left, lines, first])
			t.check((out == 0) == (how == 0) and out * 4 <= Faces.N * Faces.N, "seat %d, state %d: %d dots of the glass are out" % [seat, how + 1, out])
