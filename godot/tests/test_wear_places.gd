extends RefCounted
## WEAR3: the ruin of the Playroom's and the Arboretum's second and third visits (client/wear_playroom.gd,
## client/wear_garden.gd), looks only. The first visit is
## drawn as it always was; the second is worn and the third wrecked, the same on every screen. No broken thing hangs
## lower than anyone's head, lies in a walkway, or stands in a doorway, by the lift, in or before a hide, on a squeaker, a
## mat's line, a light, a star, a sign or a danger; none is solid; none stands in a line of sight. All of it is in meshes
## the floor already has.

const T = preload("res://tests/t.gd")
const Garden = preload("res://client/wear_garden.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Findables = preload("res://sim/findables.gd")
const Furniture = preload("res://sim/furniture.gd")
const Noises = preload("res://sim/noise.gd")
const GardenCones = preload("res://sim/garden_cones.gd")
const Wear = preload("res://client/wear_playroom.gd")
const TW = preload("res://tests/test_wear.gd")
const PD = preload("res://tests/test_playroom_dress.gd")
const LP = preload("res://tests/test_light_pairs.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Sight = preload("res://sim/sight.gd")
const Dangers = preload("res://sim/dangers.gd")
const HostRules = preload("res://net/host_rules.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const FloorDress = preload("res://client/playroom_floor_dress.gd")

const S := 2.0
const LH := 3.2
const FIRST := 4
const DEEP: Array[int] = [11, 18]
const UNIFORMS: Array[String] = ["wear", "wear_at", "wear_part", "wear_clear", "wear_storey"]
## What must read as it always did: the odds and other printed signs, the balls, what glows.
const NEVER: Array[String] = ["mat_decal", "mat_balls", "mat_ballbed", "mat_strip", "mat_star", "mat_line", "mat_exit"]

static func _built(fp: Variant, off := false) -> Level:
	Wear.forced = 0 if off else -1
	Garden.forced = Wear.forced
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp), true), fp.seed, fp)
	Wear.forced = -1
	Garden.forced = -1
	return level

static func _records(lv: Level) -> Array:
	return lv.get_meta(&"wear_playroom", [])

static func _view(lv: Level) -> Node3D:
	return lv.get_meta(&"playroom")

static func _floors(t: T, quick: int, usual: int) -> int:
	return quick if t.quick else (60 if t.full else usual)

static func _mats(lv: Level) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for g: GeometryInstance3D in lv.find_children("*", "GeometryInstance3D", true, false):
		var m := g.material_override as ShaderMaterial
		if m != null and not out.has(m):
			out.append(m)
	return out

# --- the first visit ------------------------------------------------------------------------------------------------

func test_the_first_visit_is_drawn_as_it_was(t: T) -> void:
	for i in _floors(t, 1, 4):
		var fp: Variant = TW._plan("wear-%d" % i, FIRST)
		var name := "wear-%d/%d" % [i, FIRST]
		t.eq(str(fp.place), "playroom", name + ": the Playroom")
		var on := _built(fp)
		var bare := _built(fp, true)
		t.check(not on.has_meta(&"wear_playroom"), name + ": no ruin is worked out")
		t.check(TW._picture(on) == TW._picture(bare), name + ": every mesh is as without this file")
		var told := 0
		for m in _mats(on):
			for u in UNIFORMS:
				told += int(m.get_shader_parameter(u) != null)
		t.eq(told, 0, name + ": no material is told anything new")
		on.free()
		bare.free()
	for row: Array in [[4, 0], [7, 0], [11, 1], [14, 1], [18, 2], [25, 2]]:
		t.eq(Wear.step({"place": "playroom", "depth": row[0]}), row[1], "floor %d is ruined so far" % row[0])
	t.eq(Wear.step({"place": "clinic", "depth": 18}), 0, "nothing on other places")

func test_without_wear_the_shader_runs_its_old_lines(t: T) -> void:
	var sh := load("res://client/playroom_shade.gdshader") as Shader
	t.check(sh.get_shader_uniform_list().size() > 30, "it compiles")
	t.check(sh.code.contains("uniform float wear = 0.0;"), "0 unless told")
	t.check(sh.code.contains("wear_clear[%d]" % Wear.ZONES) and sh.code.contains("wear_storey[%d]" % Wear.ZONES), "it holds as many boxes as it is sent")
	for part: String in ["void vertex() {", "void fragment() {"]:
		var depth := 0
		var inside := -1
		var loose: Array[String] = []
		for line: String in sh.code.substr(sh.code.find(part)).split("\n"):
			var code := line.get_slice("//", 0)
			if inside < 0 and code.contains("if (wear > 0.0"):
				inside = depth
			elif inside < 0 and (code.contains("wear") or code.contains("worn") or code.contains("holed")):
				loose.append(code.strip_edges())
			depth += code.count("{") - code.count("}")
			if inside >= 0 and depth <= inside:
				inside = -1
			if depth <= 0:
				break
		t.check(loose.is_empty(), "%s nothing of it outside its own condition: %s" % [part.trim_suffix(" {"), "; ".join(loose)])

# --- where things are -----------------------------------------------------------------------------------------------

## What is wrong with one floor's broken things, measured from the plan and from what else is drawn there.
static func _faults(lv: Level, fp: Variant) -> Array[String]:
	var out: Array[String] = []
	var v := _view(lv)
	var recs := _records(lv)
	# The strips, the ceiling's stars, speakers and grilles, and the rest that hangs.
	var over: Array = [[], []]
	for sp: Array in v.get("strip_spots"):
		var half := Vector2(0.92, 0.13) if bool(sp[2]) else Vector2(0.13, 0.92)
		(over[int(sp[0])] as Array).append(["a strip light", Rect2(Vector2(sp[1].x, sp[1].z) - half, half * 2.0)])
	for st: Vector3 in v.get("stars"):
		(over[0 if st.y < LH + 0.1 else 1] as Array).append(["a star", Rect2(st.x, st.z, 0, 0).grow(0.1)])
	for r: Dictionary in lv.get_meta(&"playroom_dr4", []):
		(over[int(r.level)] as Array).append([str(r.kind), TW._flat(r.aabb)])
	var hung: Array = [[], []]
	for r: Dictionary in lv.get_meta(&"playroom_dress", []):
		if not str(r.kind) in ["band", "flatband", "ghost"]:
			(hung[int(r.level)] as Array).append([str(r.kind), r.aabb])
	for r: Dictionary in recs:
		var kind := str(r.kind)
		var level := int(r.level)
		var b: AABB = r.aabb
		var lo := b.position.y - level * LH
		var hi := b.end.y - level * LH
		var f := TW._flat(b)
		var c: Vector2i = r.cell
		var what := "%s at %s" % [kind, b]
		var place := lv.kind(level, c.x, c.y)
		if place != "corridor" and place != "room":
			out.append(what + ": over a " + place)
		if lv.dist[lv.pidx(level, c.x, c.y)] <= 1:
			out.append(what + ": by the lift")
		if lo < 0.0 or hi > LH:
			out.append(what + ": through the floor or the ceiling")
		if kind in Wear.CEILING:
			if lo < 2.65 - 0.001:
				out.append(what + ": hangs down to %.2f m" % lo)
			for o: Array in over[level]:
				if (o[1] as Rect2).intersects(f):
					out.append(what + ": across " + str(o[0]))
			# Whoever stands at a rail above looks down into the open: nothing hangs in the rooms that are open, nor in the
			# walkways within 16 m of an opening.
			if level == 0:
				var rid := int(lv.room_at[0][c.y * lv.W + c.x])
				var look := Rect2i(c - Vector2i(8, 8), Vector2i(17, 17))
				if rid >= 0:
					var room: Dictionary = lv.plan.rooms[rid]
					look = Rect2i(int(room.x), int(room.y), int(room.w), int(room.h))
				look = look.intersection(Rect2i(0, 0, lv.W, lv.H))
				var open := false
				for y in range(look.position.y, look.end.y):
					for x in range(look.position.x, look.end.x):
						open = open or lv.kind(1, x, y) in ["atriumOpen", "stair"]
				if open:
					out.append(what + ": hangs under an opening")
			# Clear of every wall it could reach into.
			for y in range(floori(f.position.y / S), floori(f.end.y / S) + 1):
				for x in range(floori(f.position.x / S), floori(f.end.x / S) + 1):
					for side in TW.DIRS:
						if TW._edge(lv, level, Vector2i(x, y), side) in ["wall", "door", "rail"]:
							var line := Vector2(x + 0.5, y + 0.5) * S + Vector2(side)
							var half := Vector2(0.07, 1.0) if side.x != 0 else Vector2(1.0, 0.07)
							if Rect2(line - half, half * 2.0).intersects(f):
								out.append(what + ": in a wall")
		else:
			var n := (r.xf as Transform3D).basis.z.normalized()
			var side := Vector2i(-roundi(n.x), -roundi(n.z))
			var across := side.x != 0
			var line := (c.x if side.x < 0 else c.x + 1) * S if across else (c.y if side.y < 0 else c.y + 1) * S
			var from := absf((f.position.x if across else f.position.y) - line) - 0.07
			var to := absf((f.end.x if across else f.end.y) - line) - 0.07
			var a := f.position.y if across else f.position.x
			var z := f.end.y if across else f.end.x
			for along: float in [a + 0.01, (a + z) * 0.5, z - 0.01]:
				var q := Vector2i(c.x, floori(along / S)) if across else Vector2i(floori(along / S), c.y)
				if TW._edge(lv, level, q, side) != "wall":
					out.append(what + ": not on a plain wall")
					break
			if minf(from, to) < -0.001 or minf(from, to) > 0.03:
				out.append(what + ": %.3f m off its wall" % minf(from, to))
			if maxf(from, to) > (0.22 if kind in Wear.FLOOR else 0.15) + 0.001:
				out.append(what + ": %.3f m out of the wall" % maxf(from, to))
			if kind in Wear.FLOOR and hi > 0.152:
				out.append(what + ": %.3f m high" % hi)
		for o: Array in hung[level]:
			if (o[1] as AABB).intersects(b):
				out.append(what + ": in a " + str(o[0]))
	for i in recs.size():
		for j in i:
			if int(recs[i].level) == int(recs[j].level) and (recs[i].aabb as AABB).intersects(recs[j].aabb):
				out.append("%s in %s at %s" % [recs[i].kind, recs[j].kind, recs[i].aabb])
	return out

## The dressing's own checks (tests/test_playroom_dress.gd) asked about the broken things instead of it: the floor's list
## of its dressing is this one while they look.
static func _as_dressing(lv: Level, only: Callable) -> void:
	var list: Array[Dictionary] = []
	for r: Dictionary in _records(lv):
		if only.call(r):
			var q := r.duplicate()
			var n: Vector3 = r.n
			q["face"] = (r.aabb as AABB).get_center() if n == Vector3.ZERO else (r.xf as Transform3D).origin
			list.append(q)
	lv.set_meta(&"playroom_dress", list)
	lv.remove_meta(&"playroom_soft")

## Every corner drawn with the mark is its record's: {tris, stray}.
static func _corners(lv: Level) -> Dictionary:
	var tris := 0
	var stray := 0
	var by_mid := {}
	for r: Dictionary in _records(lv):
		var c := (r.aabb as AABB).get_center()
		by_mid[Vector3i(int(r.level), roundi(c.x * 100.0), roundi(c.z * 100.0))] = r.aabb
	for g: MeshInstance3D in lv.find_children("*", "MeshInstance3D", true, false):
		if g.material_override != _view(lv).get("mat_props"):
			continue
		var a := g.mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(pts.size()))
		for i in ids:
			if uvs.size() == 0 or uvs[i].x <= 500.0:
				continue
			tris += 1
			var p := g.transform * pts[i]
			var key := Vector3i(1 if p.y > LH - 0.0005 else 0, roundi((uvs[i].x - 1000.0) * 100.0), roundi((uvs[i].y - 1000.0) * 100.0))
			var ours := false
			for near in 9:
				var k := key + Vector3i(0, [0, -1, 1][near % 3], [0, -1, 1][near / 3])
				if by_mid.has(k) and (by_mid[k] as AABB).grow(0.002).has_point(p):
					ours = true
					break
			stray += int(not ours)
	return {"tris": tris / 3, "stray": stray}

static func _want(lv: Level) -> int:
	var n := 0
	for r: Dictionary in _records(lv):
		n += Wear.triangles(str(r.kind))
	return n

## The broken things somebody has before them on the walk from the lift to the farthest room (tests/test_wear.gd's walk).
static func _met(lv: Level, fp: Variant) -> Vector2:
	var way := TW._way(fp)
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
				if to.length() > TW.MEET or to.normalized().dot(go) < 0.707:
					continue
				var seen := at.lerp(eye, 0.06)
				if Sight.has_line_of_sight(fp, Sight.Point3.make(eye.x, eye.y, eye.z, c.z), Sight.Point3.make(seen.x, clampf(seen.y, c.z * LH + 0.05, c.z * LH + LH - 0.1), seen.z, c.z)):
					met[k] = true
	return Vector2(met.size(), (way.size() - 1) * S / TW.PACE / 60.0)

## Where a plank or a mat has gone the floor shows a shallow bed: nowhere much darker than the floor round it, so that
## nobody takes it for a way down; and on a walkway only hard by a wall, never by a door or where people walk.
func test_a_missing_tile_is_no_hole(t: T) -> void:
	var code := (load("res://client/playroom_shade.gdshader") as Shader).code
	var bed := _paint(code, "const vec3 SCREED = vec3(")
	var least := float(code.substr(code.find("const float SCREED_LEAST = ") + 27).get_slice(";", 0))
	var img := preload("res://client/playroom_view.gd").laminate_tex().get_image()
	img.decompress()
	var floor_ := 0.0
	for y in img.get_height():
		for x in img.get_width():
			floor_ += img.get_pixel(x, y).srgb_to_linear().get_luminance() / (img.get_width() * img.get_height())
	# Shaded twice, by its own unevenness and under its rim.
	var share := bed.get_luminance() * least * least / floor_
	t.note("the bed is at its darkest %.0f %% as light as the planks" % (100.0 * share))
	t.check(share >= 0.35, "the bed is no hole: %.2f of the floor's light at its darkest" % share)
	t.check(bed.get_luminance() < 0.8 * floor_, "and it is seen")
	var of_bed := code.substr(code.find("vec3 screed(vec2 p"))
	of_bed = of_bed.substr(0, of_bed.find("\n}"))
	t.eq(of_bed.count("SCREED_LEAST"), 2, "nothing in the bed goes below its least")
	t.check(code.contains("edge = min(edge, 0.43 + 0.05 * (wn(wpos.xz * 6.0) - 0.5) - walled());"), "a plank is gone only within half a metre of a wall")
	for i in _floors(t, 1, 4):
		var lv := _built(TW._plan("wear-%d" % i, 11))
		var walk := _view(lv).get("mat_walk") as ShaderMaterial
		var map := (walk.get_shader_parameter("wear_walls") as Texture2D).get_image()
		t.eq(walk.get_shader_parameter("wear_deep"), lv.H, "the map's storeys are a floor deep")
		var wrong := 0
		var some := 0
		for l in (lv.plan.cells as Array).size():
			for y in lv.H:
				for x in lv.W:
					var bits := roundi(map.get_pixel(x, y + l * lv.H).r * 255.0 / 16.0)
					for k in 4:
						var wall: bool = _view(lv).call("_edge_kind", l, x, y, Wear.SIDES[k]) == "wall" and lv.kind(l, x, y) == "corridor"
						wrong += int(wall != ((bits >> k) & 1 == 1))
						some += int(wall)
		t.check(some > 100, "walkways have walls (%d)" % some)
		t.eq(wrong, 0, "wear-%d: the shader is told of the walls there are, and of no door as one" % i)
		lv.free()

func test_nothing_is_where_it_must_not_be(t: T) -> void:
	var kinds := {}
	var some := {}
	for depth in DEEP:
		var met := Vector2.ZERO
		var n := _floors(t, 3, 20)
		some[depth] = 0.0
		for i in n:
			var fp: Variant = TW._plan("wear-%d" % i, depth)
			var name := "wear-%d/%d" % [i, depth]
			var lv := _built(fp)
			var bad := _faults(lv, fp)
			t.check(bad.is_empty(), "%s: %d wrong: %s" % [name, bad.size(), "; ".join(bad.slice(0, 3))])
			var c := _corners(lv)
			t.eq(c.stray, 0, name + ": every corner drawn is its record's, and no other corner is taken for one")
			t.eq(c.tris, _want(lv), name + ": every broken thing is drawn, whole")
			t.check(int(c.tris) <= Wear.MOST[Wear.step(lv.plan)], name + ": %d triangles" % c.tris)
			some[depth] += float(_records(lv).size()) / n
			for r: Dictionary in _records(lv):
				kinds[r.kind] = int(kinds.get(r.kind, 0)) + 1
			met += _met(lv, fp)
			_as_dressing(lv, func(_r: Dictionary) -> bool: return true)
			var crowd: PackedStringArray = PD.crowd_faults(lv, fp).bad
			t.check(crowd.is_empty(), "%s: %d crowd something: %s" % [name, crowd.size(), "; ".join(crowd.slice(0, 3))])
			lv.free()
		t.check(met.x / met.y >= 6.0, "floor %d: %.1f broken things met in a minute's walk from the lift to the farthest room" % [depth, met.x / met.y])
		t.note("floor %d: %.1f met a minute, %.0f on a floor" % [depth, met.x / met.y, some[depth]])
	t.eq(kinds.size(), 16, "all sixteen kinds are met: %s" % str(kinds))
	t.check(some[18] > 1.3 * some[11], "the third visit is further gone than the second (%.0f and %.0f a floor)" % [some[18], some[11]])

## None stands in a line the plan sees, nor in the view out of a hide.
func test_no_line_of_sight_is_cut(t: T) -> void:
	for depth: int in ([18] if t.quick else DEEP):
		for i in _floors(t, 1, 3):
			var fp: Variant = TW._plan("wear-%d" % i, depth)
			var lv := _built(fp)
			# Under a hand's breadth high and hard against a wall there is nothing to look for.
			_as_dressing(lv, func(r: Dictionary) -> bool: return not str(r.kind) in Wear.FLOOR)
			var got := PD.sight_faults(lv, fp, t.quick or t.full)
			var faults: PackedStringArray = got.faults
			t.check(faults.is_empty(), "wear-%d/%d: %d lines cut, such as %s" % [i, depth, faults.size(), "; ".join(faults.slice(0, 2))])
			t.check(int(got.tried) > 500, "wear-%d/%d: %d lines tried" % [i, depth, got.tried])
			lv.free()

# --- the same on every screen, and what it costs ----------------------------------------------------------------------

func test_every_screen_draws_the_same_and_it_costs_little(t: T) -> void:
	var most := 0.0
	var draws := 0
	var room := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - LP.HEADROOM
	for depth in DEEP:
		for i in _floors(t, 1, 8):
			var fp: Variant = TW._plan("wear-%d" % i, depth)
			var name := "wear-%d/%d" % [i, depth]
			var on := _built(fp)
			var again := _built(TW._plan("wear-%d" % i, depth))
			t.check(str(_records(on)) == str(_records(again)), name + ": the same things in the same places")
			t.check(TW._picture(on) == TW._picture(again), name + ": the same meshes")
			for part: String in Wear.PARTS:
				var one: ShaderMaterial = _view(on).get(part)
				var two: ShaderMaterial = _view(again).get(part)
				t.check(one.get_shader_parameter("wear") == float(Wear.step(on.plan)) and one.get_shader_parameter("wear_part") == Wear.PARTS[part]
					and one.get_shader_parameter("wear_at") == two.get_shader_parameter("wear_at"), "%s: %s is told the same" % [name, part])
			for part in NEVER:
				t.check((_view(on).get(part) as ShaderMaterial).get_shader_parameter("wear") == null, "%s: %s reads as it always did" % [name, part])
			again.free()
			var bare := _built(fp, true)
			var a := TW._cost(on)
			var b := TW._cost(bare)
			var share := float(a.x - b.x) / b.x
			most = maxf(most, share)
			draws = maxi(draws, a.y - b.y)
			t.check(share <= 0.03, "%s: %.2f %% more triangles" % [name, share * 100.0])
			t.check(a.y - b.y <= 8, "%s: %d more draws" % [name, a.y - b.y])
			var w := LP.worst(on)
			t.check(int(w.met) <= room, "%s: every surface meets at most %d lamps of a kind (%d %s)" % [name, room, w.met, w.what])
			t.eq(on.main_lights.size(), bare.main_lights.size(), name + ": no light more or less")
			t.eq(on.find_children("*", "CollisionObject3D", true, false).size(), bare.find_children("*", "CollisionObject3D", true, false).size(), name + ": nothing solid")
			t.eq(on.find_children("*", "Label3D", true, false).size(), bare.find_children("*", "Label3D", true, false).size(), name + ": no words")
			on.free()
			bare.free()
	t.note("at most %.2f %% more triangles and %d more draws" % [most * 100.0, draws])

func test_the_models_are_small_and_have_no_pictures(t: T) -> void:
	var bytes := 0
	var n := 0
	for f in DirAccess.get_files_at("res://assets/props/wear_playroom"):
		if not f.ends_with(".glb"):
			continue
		n += 1
		bytes += FileAccess.get_file_as_bytes("res://assets/props/wear_playroom/" + f).size()
		var kind := f.get_basename()
		t.check(kind in Wear.CEILING or kind in Wear.WALL or kind in Wear.FLOOR, kind + ": it is used")
		t.check(Wear.triangles(kind) in range(60, 601), "%s: %d triangles" % [f, Wear.triangles(kind)])
		var root := (load("res://assets/props/wear_playroom/" + f) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			t.eq(mi.mesh.get_surface_count(), 1, f + ": one mesh")
			t.check((mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture == null, f + ": no picture")
		root.free()
	t.eq(n, 16, "sixteen models")
	t.check(bytes <= 300 * 1024, "%d KB of models" % (bytes / 1024))

# --- the dangers ------------------------------------------------------------------------------------------------------

## A deep Playroom as the host makes it, with its dangers on: [plan, "dangers" block].
static func _with_dangers(sd: String, depth: int) -> Array:
	var deck: Array[StringName] = [&"playroom"]
	var r := HostRules.new(false, depth, deck, false, false, true)
	r.dangers = Dangers.resolve(["waking_toys", "playthings"])
	var s := r.prepare(Run.create_run(sd, ["a", "b"], deck))
	for _i in 2:
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			ins.append(Run.PlayerInput.make(p.id, Move.body_at_cell(s.plan, s.plan.landing), 1.65, 0.0, 0.0, 90.0, 70.0))
		s = r.step(s, ins, 0.05).state
	return [s.plan, Dangers.block(s)]

## Once the screen has the dangers' records, nothing broken is drawn within reach of one: as the shader does it, by the
## numbers the material was given.
func test_a_danger_is_never_dressed_over(t: T) -> void:
	var kinds := {}
	var hid := 0
	for depth in DEEP:
		for i in _floors(t, 3, 20):
			Wear.forced = 1 if depth == 11 else 2
			var made := _with_dangers("wear-%d" % i, depth)
			var block: Variant = made[1]
			if block == null:
				continue
			var lv := Level.new()
			lv.build(PlanDump.dump(made[0], Run.car_geometry(made[0]), true), made[0].seed, made[0])
			Wear.forced = -1
			var name := "wear-%d/%d" % [i, depth]
			t.check(_records(lv).size() > 0, name + ": a worn floor")
			FloorDress.keep_clear(lv, block)   # as client/dangers/dangers_view.gd does when a record first shows
			var m: ShaderMaterial = _view(lv).get("mat_props")
			var got: Variant = m.get_shader_parameter("wear_clear")
			t.check(got is PackedVector4Array and (got as PackedVector4Array).size() == Wear.ZONES, name + ": the shader has its boxes")
			if not got is PackedVector4Array:
				lv.free()
				continue
			var rects: PackedVector4Array = got
			var storeys: PackedFloat32Array = m.get_shader_parameter("wear_storey")
			for r: Dictionary in (block as Dictionary).get("r", []):
				kinds[r.kind] = true
				var spot := Rect2(float(r.x), float(r.z), 0, 0).grow(0.8)
				for rec: Dictionary in _records(lv):
					if int(rec.level) != int(r.level) or not spot.intersects(TW._flat(rec.aabb)):
						continue
					var c := (rec.aabb as AABB).get_center()
					var gone := false
					for k in rects.size():
						var b := rects[k]
						gone = gone or (b.z > b.x and c.x > b.x and c.x < b.z and c.z > b.y and c.z < b.w and int(storeys[k]) == int(rec.level))
					hid += int(gone)
					t.check(gone, "%s: a %s is drawn on the %s" % [name, rec.kind, r.kind])
			lv.free()
	Wear.forced = -1
	t.eq(kinds.size(), 2, "the dangers met: %s" % str(kinds.keys()))
	t.check(hid > 0 or t.quick, "some thing had to give way (%d)" % hid)
	t.note("%d things gave way" % hid)

# --- the Arboretum ----------------------------------------------------------------------------------------------------

const GARDEN_FIRST := 5
const GARDEN_DEEP: Array[int] = [12, 19]
const GARDEN_SHADERS: Array[Shader] = [Garden.BROKEN, Garden.WORN, Garden.SKY, Garden.GROUND_SHADER, Garden.BARK, Garden.GLASS, Garden.BARE_HEDGE]
## What the feet and the ears go by, and what stands for a rule: drawn as on a first visit, corner for corner.
const GARDEN_SAME: Array[String] = ["moss_", "litter_", "gravel_", "brick_", "stick_", "bark_", "stone_", "iron_", "wood_", "glass_", "pavilion_", "lantern_", "practical_"]

static func _garden(lv: Level) -> Array:
	return lv.get_meta(&"wear_garden", [])

static func _garden_batches(lv: Level) -> Dictionary:
	var out := {}
	for g in (lv.get_meta(&"arboretum") as Node3D).get_children():
		if g is MeshInstance3D and (g as MeshInstance3D).mesh is ArrayMesh:
			out[String(g.name)] = (g as MeshInstance3D).mesh
	return out

func test_the_gardens_first_visit_is_drawn_as_it_was(t: T) -> void:
	for i in _floors(t, 1, 3):
		var fp: Variant = TW._plan("wear-%d" % i, GARDEN_FIRST)
		var name := "wear-%d/%d" % [i, GARDEN_FIRST]
		t.eq(str(fp.place), "arboretum", name + ": the Arboretum")
		var on := _built(fp)
		var bare := _built(fp, true)
		t.check(not on.has_meta(&"wear_garden") and not on.has_meta(Wear.HIDES), name + ": no ruin is worked out")
		t.check(TW._picture(on) == TW._picture(bare), name + ": every mesh is as without this file")
		for m in _mats(on):
			t.check(not m.shader in GARDEN_SHADERS and m.get_shader_parameter("wear") == null, name + ": no material is another")
		on.free()
		bare.free()
	for row: Array in [[5, 0], [12, 1], [19, 2], [26, 2]]:
		t.eq(Garden.step({"place": "arboretum", "depth": row[0]}), row[1], "floor %d is ruined so far" % row[0])
	t.eq(Garden.step({"place": "playroom", "depth": 19}), 0, "nothing on other places")

## What is wrong with one garden's broken things, measured from the plan.
static func _garden_faults(lv: Level, fp: Variant) -> Array[String]:
	var out: Array[String] = []
	var g := Arboretum.garden_of(fp)
	var recs := _garden(lv)
	var keep: Array = []
	for h in Arboretum.hides(fp):
		keep.append(["in a hide", Rect2(h.inside.x / 100.0, h.inside.y / 100.0, 0, 0).grow(1.0)])
		keep.append(["before a hide", Rect2(h.front.x / 100.0, h.front.y / 100.0, 0, 0).grow(1.0)])
	for pc in Findables.spots_for(fp, fp.seed, fp.depth, true):
		keep.append(["by something to search", Rect2(pc.foot.position.x / 100.0, pc.foot.position.y / 100.0, pc.foot.size.x / 100.0, pc.foot.size.y / 100.0).grow(0.6)])
	for i in g.cells.size():
		if g.cells[i] == Noises.TWIG:
			keep.append(["by a twig fall", Rect2(i % Arboretum.W * S, i / Arboretum.W * S, S, S).grow(1.4)])
	for c in GardenCones.placements(fp):
		keep.append(["on a pinecone", Rect2(c.x, c.z, 0, 0).grow(0.2)])
	keep.append(["by the lift", Rect2((fp.landing.x + 0.5) * S, (Arboretum.Y0 + 1.0) * S, 0, 0).grow(4.5)])
	var trunks: Array[Vector2] = []
	for p in Furniture.pieces_for(fp):
		if p.kind == &"trunk":
			trunks.append(Vector2(p.x, p.y) / 100.0)
		else:
			keep.append(["in a " + str(p.kind), Rect2(p.x / 100.0, p.y / 100.0, 0, 0).grow(0.7)])
	for r: Dictionary in recs:
		var kind := str(r.kind)
		var b: AABB = r.aabb
		var f := TW._flat(b)
		var what := "%s at %s" % [kind, b]
		if kind in Garden.ROOF:
			if b.position.y < 10.9 or b.end.y > 12.0:
				out.append(what + ": from %.2f to %.2f m up" % [b.position.y, b.end.y])
			continue
		for k: Array in keep:
			if (k[1] as Rect2).intersects(f):
				out.append(what + ": " + str(k[0]))
		if b.position.y < -0.08 or b.end.y > 2.2:
			out.append(what + ": %.2f to %.2f m up" % [b.position.y, b.end.y])
		if kind in Garden.TREE:
			var near := INF
			var at := Vector2((r.xf as Transform3D).origin.x, (r.xf as Transform3D).origin.z)
			for p in trunks:
				near = minf(near, p.distance_to(at))
			for p: Vector3 in Wear.model(kind, Garden.FOLDER).v:
				var q: Vector3 = r.xf * p
				if near > 0.001 or maxf(absf(q.x - at.x), absf(q.z - at.y)) > 0.15 + 0.15:
					out.append(what + ": out from its trunk")
					break
			continue
		# Hard against a hedge, and a hedge behind the whole of it.
		var n := (r.xf as Transform3D).basis.z.normalized()
		var side := Vector2i(-roundi(n.x), -roundi(n.z))
		var c: Vector2i = r.cell
		var across := side.x != 0
		var line := (c.x if side.x < 0 else c.x + 1) * S if across else (c.y if side.y < 0 else c.y + 1) * S
		var from := absf((f.position.x if across else f.position.y) - line)
		var to := absf((f.end.x if across else f.end.y) - line)
		if maxf(from, to) > (0.22 if kind in Garden.GROUND else 0.15):
			out.append(what + ": %.3f m out of the hedge" % maxf(from, to))
		if kind in Garden.GROUND and b.end.y > 0.16:
			out.append(what + ": %.3f m high" % b.end.y)
		var a := f.position.y if across else f.position.x
		var z := f.end.y if across else f.end.x
		for along: float in [a + 0.01, (a + z) * 0.5, z - 0.01]:
			var q := Vector2i(c.x, floori(along / S)) if across else Vector2i(floori(along / S), c.y)
			# Flat things may lie along the path too, beside it, never on it.
			var beside: bool = kind in Garden.EDGE and b.end.y <= 0.16 and g.surface(q.x, q.y) != Noises.GRAVEL and g.surface(q.x + side.x, q.y + side.y) == Noises.GRAVEL
			if not beside and (Floor.cell_at(fp, 0, q.x, q.y) != Floor.CORRIDOR or Floor.cell_at(fp, 0, q.x + side.x, q.y + side.y) != Floor.VOID):
				out.append(what + ": not before a hedge")
				break
		# The Groundskeeper stands among the hedges: nothing there is upright and as tall as a person.
		if b.end.y > 1.35 or (b.size.y > 0.9 and maxf(b.size.x, b.size.z) < b.size.y * 0.9):
			out.append(what + ": stands %.2f m tall and %.2f wide" % [b.end.y, maxf(b.size.x, b.size.z)])
	for i in recs.size():
		for j in i:
			if (recs[i].aabb as AABB).intersects(recs[j].aabb):
				out.append("%s in %s at %s" % [recs[i].kind, recs[j].kind, recs[i].aabb])
	return out

## From the lift to the farthest ground there is, by the shortest way.
static func _garden_way(fp: Variant) -> Array[Vector3i]:
	var plan := fp as Floor.FloorPlan
	var dist := Floor.distances_from(plan, plan.landing)
	var far := plan.landing
	var most := 0
	for y in Arboretum.H:
		for x in Arboretum.W:
			var q := Floor.Pos.make(0, x, y)
			if dist[Floor.pos_index(plan, q)] > most:
				most = dist[Floor.pos_index(plan, q)]
				far = q
	var out: Array[Vector3i] = [Vector3i(far.x, far.y, 0)]
	while most > 0:
		for q in Floor.neighbours(plan, far):
			if dist[Floor.pos_index(plan, q)] == most - 1:
				far = q
				break
		most -= 1
		out.push_front(Vector3i(far.x, far.y, 0))
	return out

static func _garden_met(lv: Level, fp: Variant) -> Vector2:
	var way := _garden_way(fp)
	var recs := _garden(lv)
	var met := {}
	for i in way.size():
		var c := way[i]
		var ahead := way[mini(i + 3, way.size() - 1)]
		var go := Vector2(ahead.x - c.x, ahead.y - c.y).normalized()
		var eye := Vector3((c.x + 0.5) * S, 1.65, (c.y + 0.5) * S)
		for k in recs.size():
			var at := (recs[k].aabb as AABB).get_center()
			var to := Vector2(at.x - eye.x, at.z - eye.z)
			if met.has(k) or bool(recs[k].high) or to.length() > TW.MEET or to.normalized().dot(go) < 0.707:
				continue
			var seen := at.lerp(eye, 0.12)
			if Sight.has_line_of_sight(fp, Sight.Point3.make(eye.x, eye.y, eye.z, 0), Sight.Point3.make(seen.x, maxf(seen.y, 0.1), seen.z, 0)):
				met[k] = true
	return Vector2(met.size(), (way.size() - 1) * S / TW.PACE / 60.0)

func test_nothing_in_the_garden_is_where_it_must_not_be(t: T) -> void:
	var kinds := {}
	var some := {}
	for depth in GARDEN_DEEP:
		var met := Vector2.ZERO
		var n := _floors(t, 3, 20)
		some[depth] = 0.0
		for i in n:
			var fp: Variant = TW._plan("wear-%d" % i, depth)
			var name := "wear-%d/%d" % [i, depth]
			var lv := _built(fp)
			var bad := _garden_faults(lv, fp)
			t.check(bad.is_empty(), "%s: %d wrong: %s" % [name, bad.size(), "; ".join(bad.slice(0, 3))])
			some[depth] += float(_garden(lv).size()) / n
			var want := 0
			for r: Dictionary in _garden(lv):
				kinds[r.kind] = int(kinds.get(r.kind, 0)) + 1
				want += Garden.triangles(str(r.kind))
			var drawn := 0
			for g: String in _garden_batches(lv):
				if g.begins_with("Wear_"):
					drawn += (_garden_batches(lv)[g] as ArrayMesh).surface_get_array_len(0) / 3
			t.eq(drawn, want, name + ": every broken thing is drawn, whole")
			met += _garden_met(lv, fp)
			lv.free()
		t.check(met.x / met.y >= 6.0, "floor %d: %.1f broken things met in a minute's walk from the lift to the farthest cell" % [depth, met.x / met.y])
		t.note("floor %d: %.1f met a minute, %.0f in a garden" % [depth, met.x / met.y, some[depth]])
	t.eq(kinds.size(), 15, "all fifteen kinds are met: %s" % str(kinds))
	t.check(some[19] > 1.3 * some[12], "the third visit is further gone than the second (%.0f and %.0f a garden)" % [some[19], some[12]])

## The denser garden, which a host that has things to search there makes, keeps every one of them clear.
func test_the_dense_garden_keeps_clear_of_what_is_searched(t: T) -> void:
	var sites := 0
	for depth in GARDEN_DEEP:
		for i in _floors(t, 3, 12):
			var fp: Variant = TW.Places.generate("wear-%d" % i, depth, TW.DECK, true)
			var name := "wear-%d/%d" % [i, depth]
			t.eq(str(fp.place), "arboretum", name + ": the Arboretum")
			var lv := _built(fp)
			var bad := _garden_faults(lv, fp)
			t.check(bad.is_empty(), "%s: %d wrong: %s" % [name, bad.size(), "; ".join(bad.slice(0, 3))])
			lv.free()
			var k := Garden.new()
			k.fp = fp
			k.g = Arboretum.garden_of(fp)
			k._index()
			for pc in Findables.spots_for(fp, fp.seed, fp.depth, true):
				sites += 1
				t.check(k._taken(Rect2(pc.foot.position.x / 100.0 - 0.6, (pc.foot.position.y + pc.foot.size.y * 0.5) / 100.0, 0, 0).grow(0.05)), "%s: nothing broken may lie 60 cm from %s" % [name, pc.kind])
	t.check(sites > 0, "there are things to search")
	t.note("%d things to search, all clear" % sites)

## The ground tells how loud a step is, a hedge is wall, and whoever stands before either is told from it as ever: the
## ground, the trunks and the buildings are drawn corner for corner as on a first visit, a dead hedge has the old hedge's
## shape and is exactly as light, and only leaves are fewer.
## The third garden's hedge shader, like the Playroom's, starts from what the hedge was.
func test_a_living_hedge_is_drawn_as_it_was(t: T) -> void:
	var code := Garden.BARE_HEDGE.code
	t.check(code.contains("vec3 c = texture(tex, UV).rgb * COLOR.rgb;\n\tif (COLOR.r > COLOR.g * 1.15) {"), "its own picture and paint, and the rest only for a dead one")
	t.eq(code.count("ALBEDO"), 1, "and nothing after it")
	# A bare one is as light on the whole as its leaves were, so that whoever stands before it is seen as well.
	var paint := code.substr(code.find("vec3 bare = COLOR.rgb * ") + 24)
	var leaf := float(paint.get_slice(" ", 0))
	var back := float(paint.get_slice("tangle, ", 1).get_slice(",", 0))
	var front := float(paint.get_slice("back), ", 1).get_slice(",", 0))
	var least := float(code.substr(code.find("float tangle = ") + 15).get_slice(" ", 0))
	var light := 0.0
	var n := 0
	for i in 150:
		for j in 40:
			var p := Vector2(i * 0.0971, j * 0.0643)
			var c := least + 0.40 * _gh((p * 30.0).floor())
			c = lerpf(c, back, _twigs(p + Vector2(5, 5), 0.17, 0.011, 40.0))
			light += leaf * lerpf(c, front, _twigs(p, 0.30, 0.017, 3.0))
			n += 1
	var tex := 0.0
	var img: Image = (preload("res://client/arboretum_view.gd")._soil_tex("litter") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	for y in img.get_height():
		for x in img.get_width():
			tex += img.get_pixel(x, y).srgb_to_linear().get_luminance() / (img.get_width() * img.get_height())
	t.note("bare twigs are %.2f times as light as leaves" % (light / n / tex))
	t.check(absf(light / n / tex - 1.0) < 0.04, "a bare hedge is as light as a green one (%.3f and %.3f)" % [light / n, tex])

## The shader's twigs: how much of one there is here.
static func _twigs(p: Vector2, cell: float, thick: float, key: float) -> float:
	var got := 0.0
	var c := (p / cell).floor()
	var k := Vector2(key, key)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var id := c + Vector2(x, y)
			var a := (_gh(id + k + Vector2(13, 13)) - 0.5) * 2.7
			var d := p - (id + Vector2(_gh(id + k), _gh(id + k + Vector2(7, 7)))) * cell
			d = Vector2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a))
			d.x -= absf(d.y) * (_gh(id + k + Vector2(19, 19)) - 0.5) * 0.8
			var w := thick * (1.0 - 0.55 * absf(d.y) / cell)
			if absf(d.y) <= cell * 0.95:
				got = maxf(got, 1.0 - smoothstep(w * 0.4, w, absf(d.x)))
	return got

func test_the_garden_tells_what_it_told(t: T) -> void:
	for depth in GARDEN_DEEP:
		for i in _floors(t, 1, 6):
			var fp: Variant = TW._plan("wear-%d" % i, depth)
			var name := "wear-%d/%d" % [i, depth]
			var on := _built(fp)
			var bare := _built(fp, true)
			var a := _garden_batches(on)
			var b := _garden_batches(bare)
			var dead := 0
			var hedge := 0
			var off := 0.0
			var told := 0
			for key: String in b:
				var kind := key.get_slice("_", 0) + "_"
				if kind in GARDEN_SAME:
					t.check(a.has(key) and a[key].surface_get_arrays(0) == b[key].surface_get_arrays(0), "%s: %s is as it was" % [name, key])
				elif kind == "thicket_":
					var p: Array = a[key].surface_get_arrays(0)
					var q: Array = b[key].surface_get_arrays(0)
					t.check(p[Mesh.ARRAY_VERTEX] == q[Mesh.ARRAY_VERTEX], "%s: %s has its old shape" % [name, key])
					for k in (p[Mesh.ARRAY_COLOR] as PackedColorArray).size():
						hedge += 1
						dead += int(p[Mesh.ARRAY_COLOR][k] != q[Mesh.ARRAY_COLOR][k])
						off = maxf(off, absf(p[Mesh.ARRAY_COLOR][k].get_luminance() - q[Mesh.ARRAY_COLOR][k].get_luminance()))
						# How the third garden's shader tells a dead hedge, which it draws bare, from a living one.
						var c: Color = p[Mesh.ARRAY_COLOR][k]
						told += int((c.r > c.g * 1.15) != (c != q[Mesh.ARRAY_COLOR][k]))
				elif kind == "leaf_" and a.has(key):
					t.check(a[key].surface_get_array_len(0) <= b[key].surface_get_array_len(0), "%s: %s has no new leaf" % [name, key])
			t.check(off < 0.008, "%s: a dead hedge is as light as it was (%.4f)" % [name, off])
			t.eq(told, 0, name + ": a hedge drawn bare is a dead one, and no other")
			var m: Material = null
			for g in (on.get_meta(&"arboretum") as Node3D).get_children():
				if String(g.name).begins_with("thicket_"):
					m = (g as MeshInstance3D).material_override
			t.check((m is ShaderMaterial and (m as ShaderMaterial).shader == Garden.BARE_HEDGE) == (depth == 19), name + ": only the third time is a dead hedge bare")
			var share := float(dead) / hedge
			t.check(share > (0.10 if depth == 12 else 0.40) and share < (0.45 if depth == 12 else 0.85), "%s: %.0f %% of the hedges are dead" % [name, share * 100.0])
			# Above its feet a landmark is the model it was.
			for g in (on.get_meta(&"arboretum") as Node3D).get_children():
				m = (g as MeshInstance3D).material_override as ShaderMaterial if g is MeshInstance3D else null
				if m != null and (m as ShaderMaterial).shader == Garden.WORN:
					var twin := (bare.get_meta(&"arboretum") as Node3D).get_node(NodePath(g.name)) as MeshInstance3D
					var old := twin.material_override as ShaderMaterial
					t.check(m.get_shader_parameter("tex") == old.get_shader_parameter("tex") and m.get_shader_parameter("albedo") == old.get_shader_parameter("albedo"), "%s: %s has its own picture" % [name, g.name])
					t.check(float(m.get_shader_parameter("moss_top")) <= 0.55 * twin.mesh.get_aabb().size.y, "%s: %s is known by its upper part (moss to %.1f of %.1f m)" % [name, g.name, m.get_shader_parameter("moss_top"), twin.mesh.get_aabb().size.y])
			on.free()
			bare.free()

# The shaders' own noise, for counting how much of a surface is worn away.
static func _gh(p: Vector2) -> float:
	var q := Vector3(fposmod(p.x * 0.1031, 1.0), fposmod(p.y * 0.1031, 1.0), fposmod(p.x * 0.1031, 1.0))
	var k := q.x * (q.y + 33.33) + q.y * (q.z + 33.33) + q.z * (q.x + 33.33)
	q += Vector3(k, k, k)
	return fposmod((q.x + q.y) * q.z, 1.0)

static func _gn(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	return lerpf(lerpf(_gh(i), _gh(i + Vector2(1, 0)), f.x), lerpf(_gh(i + Vector2(0, 1)), _gh(i + Vector2(1, 1)), f.x), f.y)

## The two numbers, for the second and the third visit, that follow `before` in a shader as mix(a, b, third).
static func _two(code: String, before: String) -> Vector2:
	var at := code.find(before)
	if at < 0:
		return Vector2(-9, -9)
	var got := code.substr(at + before.length()).get_slice(")", 0).trim_prefix("mix(").split(",")
	return Vector2(float(got[0]), float(got[1]))

## The ground tells how loud a step on it is, so however ruined, most of a path is still stones, and of a lawn and of the
## leaf litter enough is itself; and the sky has as many panels out as there should be.
func test_the_ground_is_still_known_and_the_sky_has_holes(t: T) -> void:
	var code := Garden.GROUND_SHADER.code
	var gone := _two(code, "float line = ")
	var moss := _two(code, "edge * smoothstep(0.0, 0.02, g - ")
	var straw := _two(code, "float dry = smoothstep(")
	var bare := _two(code, "calm * beside * smoothstep(0.0, 0.012, f - ")
	var swept := _two(code, "smoothstep(0.0, 0.015, f - ")
	var sky := _two(Garden.SKY.code, "float gone = (1.0 - wall) * step(")
	t.check(Garden.SKY.code.contains("vec3 lit = c * color.rgb * COLOR.rgb;") and Garden.SKY.code.contains("ALBEDO = lit * energy;"), "the sky is as light as it was, and goes out with the lamps")
	for third in 2:
		var n := 0
		var count := [0, 0, 0, 0, 0, 0]
		for i in 90:
			for j in 90:
				var at := Vector2(i, j) * 0.77 + Vector2(31, 17)
				var rough := _gn(at * 7.3) * 0.65 + _gn(at * 19.0) * 0.35
				n += 1
				var f := _gn(at * 0.62) * 0.55 + _gn(at * 1.9 + Vector2(8, 8)) * 0.28 + rough * 0.17
				var g := _gn(at * 1.15 + Vector2(60, 60)) * 0.5 + _gn(at * 4.1 + Vector2(20, 20)) * 0.28 + rough * 0.22
				count[0] += int(f > gone[third])
				count[1] += int(g > moss[third] and f <= gone[third])
				f = _gn(at * 0.55 + Vector2(30, 30)) * 0.55 + _gn(at * 1.7 + Vector2(4, 4)) * 0.27 + rough * 0.18
				count[2] += int(f > minf(straw[third] + 0.015, bare[third]))
				f = _gn(at * 0.7 + Vector2(90, 90)) * 0.55 + _gn(at * 2.1 + Vector2(14, 14)) * 0.27 + rough * 0.18
				count[3] += int(f > swept[third])
				count[5] += int(_gn(at * 0.37) > 0.585 if third == 0 else _gn(at * 0.37) > 0.36)
				count[4] += int(_gh(Vector2(i, j) * 1.7 + Vector2(31, 31)) >= sky[third])
		var share: Array = count.map(func(c: int) -> float: return 100.0 * c / n)
		var what := ["second", "third"][third] as String
		t.note("%s: of the path's edges %.0f %% is sunk and %.0f %% green, of the lawn %.0f %% dry, of the litter %.0f %% swept off, of the sky %.0f %% out, of the trees %.0f %% peeled" % [what, share[0], share[1], share[2], share[3], share[4], share[5]])
		t.check(share[0] >= [25, 40][third] and share[1] >= [15, 15][third], what + ": the path's edges have sunk and grown over in places")
		t.check(share[2] >= [15, 40][third] and share[2] <= [30, 70][third], what + ": the lawn is dry in places, and still a lawn")
		t.check(share[5] >= [25, 60][third] and share[5] <= [42, 95][third], what + ": so many trees have lost their bark")
		t.check(share[3] >= [15, 25][third] and share[3] <= 50, what + ": the litter is swept off in places, and still leaves")
		t.check(share[4] >= [12.5, 25.0][third] and share[4] <= 36, what + ": the sky has holes")
	t.check(Garden.BARK.code.contains("mix(0.90, 0.46, smoothstep(0.575, 0.595, tree)), 0.60 - smoothstep(0.22, 0.60, tree) * 0.28, third)"), "and those trees are the ones counted here")
	# Twigs are pale sticks on dark litter: nothing is swept bare there and no leaves lie over them.
	t.check(code.contains("own == 4 ? 0.0 : 9.0") and code.count("float bare = calm * ") == 2 and code.contains("leaves(p, calm * "), "round a twig fall the ground is as it was")
	var fp: Variant = TW._plan("wear-0", 19)
	var lv := _built(fp)
	var told := {}
	var wrong := 0
	for mi in (lv.get_meta(&"arboretum") as Node3D).get_children():
		var m := (mi as MeshInstance3D).material_override as ShaderMaterial if mi is MeshInstance3D else null
		if m != null and m.shader == Garden.GROUND_SHADER:
			told[m.get_shader_parameter("part")] = String(mi.name).get_slice("_", 0)
			var map := (m.get_shader_parameter("cells") as Texture2D).get_image()
			for y in Arboretum.H:
				for x in Arboretum.W:
					wrong += int(roundi(map.get_pixel(x, y).r * 255.0 / 24.0) != Arboretum.garden_of(fp).surface(x, y))
	t.eq(told, {1: "gravel", 2: "moss", 3: "litter"}, "path, lawn and litter are each worn as what they are")
	t.eq(wrong, 0, "and the shader knows what lies where, the twigs too")
	lv.free()
	# Where a path's stones have gone small ones lie: its bed is grey, as the stones were, and no lawn's or litter's brown.
	var bed := _paint(code, "vec3 clay = earth(at, vec3(")
	t.check(bed.r < 1.4 * bed.b and _paint(code, "dry = earth(at, vec3(").r > 1.8 * _paint(code, "dry = earth(at, vec3(").b, "a path's bed is grey, the litter's brown")

## The numbers that follow `before` in a shader, up to the first that is none.
static func _nums(code: String, before: String, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var at := code.find(before)
	for part in (code.substr(at + before.length()).get_slice(")", 0) if at >= 0 else "").split(","):
		if out.size() == n or not part.strip_edges().trim_suffix(")").is_valid_float():
			break
		out.append(float(part.strip_edges().trim_suffix(")")))
	while out.size() < n:
		out.append(NAN)
	return out

static func _light(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722

static func _mean_light(tex: Texture2D) -> float:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	var sum := 0.0
	for y in 32:
		for x in 32:
			sum += _light(img.get_pixel(x, y).srgb_to_linear()) / 1024.0
	return sum

## How far the middle of the path stands out from the ground within a metre and a half beside it, by their paint alone, as
## the shader lays it: the light of one over the light of the other as a screen shows them, less one. 0 as on a first visit.
static func _path_stands_out(lv: Level, fp: Variant, how: int) -> float:
	const View = preload("res://client/arboretum_view.gd")
	var code := Garden.GROUND_SHADER.code
	var g := Arboretum.garden_of(fp)
	var third := how - 1
	var band := _nums(code, "float edge = 1.0 - smoothstep(", 2)
	var near := _nums(code, "const vec2 BESIDE_%d = vec2(" % (how + 1), 2)
	var sunk := _two(code, "float line = ")
	var moss := _two(code, "edge * smoothstep(0.0, 0.02, g - ")
	var straw := _two(code, "float dry = smoothstep(")
	var bare := _two(code, "beside * smoothstep(0.0, 0.012, f - ")
	var swept := _two(code, "beside * smoothstep(0.0, 0.015, f - ")
	var at0 := Vector2.ZERO
	for m in _mats(lv):
		if m.shader == Garden.GROUND_SHADER:
			at0 = m.get_shader_parameter("wear_at")
	var stone := _mean_light(View.gravel_tex()) * _light(View.C_GRAVEL)
	var grass := _mean_light(View._soil_tex("moss")) * _light(View.C_MOSS)
	var leaves := _mean_light(View.LITTER_MAP) * _light(View.C_LITTER)
	var path := Vector2.ZERO
	var beside := Vector2.ZERO
	for y in range(Arboretum.Y0, Arboretum.Y1 + 1):
		for x in range(Arboretum.X0, Arboretum.X1 + 1):
			var own := g.surface(x, y)
			if own != Noises.GRAVEL and own != Noises.MOSS and own != Noises.LITTER:
				continue
			for i in 4:
				var f := Vector2(_gh(Vector2(x * 7.0 + i, y * 3.0)), _gh(Vector2(x * 5.0, y * 11.0 + i))) * S
				var p := Vector2(x, y) * S + f
				var at := p + at0
				var side := 9.0
				var to_path := 9.0
				for k in 4:
					var other := g.surface(x + DIRS4[k].x, y + DIRS4[k].y)
					var far: float = [S - f.x, f.x, S - f.y, f.y][k]
					if own == Noises.GRAVEL and other != Noises.GRAVEL:
						side = minf(side, far)
					elif other == Noises.GRAVEL:
						to_path = minf(to_path, far)
				var rough := _gn(at * 7.3) * 0.65 + _gn(at * 19.0) * 0.35
				if own == Noises.GRAVEL:
					if side < 0.4:
						continue
					var light := stone
					if how > 0:
						var loose: float = _gn(at * 1.3 + Vector2(90, 90)) * 0.65 + _gn(at * 4.7) * 0.35 - [0.53, 0.43][third]
						light *= _nums(code.replace(";", ")"), "const float BLEACHED = ", 1)[0] if loose > 0.0 else [1.06, 1.15][third]
						var edge := 1.0 - smoothstep(band[0], band[1], side - 0.10 * (_gn(at * 3.3) - 0.5))
						if _gn(at * 1.15 + Vector2(60, 60)) * 0.5 + _gn(at * 4.1 + Vector2(20, 20)) * 0.28 + rough * 0.22 > moss[third]:
							light = lerpf(light, 0.155, edge)
						if _gn(at * 0.62) * 0.55 + _gn(at * 1.9 + Vector2(8, 8)) * 0.28 + rough * 0.17 > sunk[third]:
							light = lerpf(light, 0.215, edge)
					path += Vector2(light, 1)
				elif to_path < 1.5:
					var light := grass if own == Noises.MOSS else leaves
					if how > 0:
						var far := smoothstep(near[0], near[1], to_path)
						if own == Noises.MOSS:
							var tuft := smoothstep(0.42, 0.62, _gn(at * 2.7 + Vector2(50, 50)) * 0.55 + 0.225 + 0.08 * third)
							light = lerpf(light, 0.26, tuft * [0.80, 0.90][third] * lerpf(_nums(code, "tuft * mix(0.80, 0.90, third) * mix(", 2)[0], 1.0, far))
							var n := _gn(at * 0.55 + Vector2(30, 30)) * 0.55 + _gn(at * 1.7 + Vector2(4, 4)) * 0.27 + rough * 0.18
							if n > straw[third] + 0.015:
								light = lerpf(light, light * 2.3, [0.75, 0.9][third] * lerpf(_nums(code, "dry * mix(0.75, 0.9, third) * mix(", 2)[0], 1.0, far))
							if n > bare[third]:
								light = lerpf(light, 0.24, far)
						elif _gn(at * 0.7 + Vector2(90, 90)) * 0.55 + _gn(at * 2.1 + Vector2(14, 14)) * 0.27 + rough * 0.18 > swept[third]:
							light = lerpf(light, 0.33, far)
					beside += Vector2(light, 1)
	var a := Color(path.x / path.y, 0, 0).linear_to_srgb().r
	var b := Color(beside.x / beside.y, 0, 0).linear_to_srgb().r
	return a / b - 1.0

const DIRS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## The path is the pale line people walk by. Three fifths of its width keep their stones, and it stands out from the ground
## beside it at least three quarters as far as on a first visit the second time the place comes, three fifths the third.
func test_the_path_is_still_the_pale_line(t: T) -> void:
	var code := Garden.GROUND_SHADER.code
	var band := _nums(code, "float edge = 1.0 - smoothstep(", 2)
	t.check(band[1] + 0.05 <= 0.401 and code.contains("min(side.x, side.y) - 0.10 * (gn(at * 3.3) - 0.5));"), "nothing grows or sinks further in than 40 cm: the middle three fifths stay pale")
	var a := code.find("if (part == 1) {")
	var body := code.substr(a, code.find("} else if (part == 2) {") - a)
	t.check(body.contains("- mix(0.53, 0.43, third);") and body.contains("c * mix(1.06, 1.15, third), moved * BLEACHED, step(0.0, loose)"), "its stones are as pale as they are counted here")
	t.check(body.contains("float gone = edge * ") and body.contains("mix(c, moss, edge * ") and body.contains("c *= 1.0 + 0.35 * edge * "), "whatever covers the stones keeps to the edges")
	for i in _floors(t, 2, 8):
		var out: Array[float] = []
		for depth: int in [GARDEN_FIRST, 12, 19]:
			var fp: Variant = TW._plan("wear-%d" % i, depth)
			var lv := _built(fp)
			# One garden, as each visit draws it.
			out.append(_path_stands_out(lv, TW._plan("wear-%d" % i, 12), GARDEN_DEEP.find(depth) + 1))
			lv.free()
		t.note("wear-%d: the path stands out by %.2f, then %.2f and %.2f: %.0f %% and %.0f %% of it" % [i, out[0], out[1], out[2], 100.0 * out[1] / out[0], 100.0 * out[2] / out[0]])
		t.check(out[0] > 0.2, "wear-%d: it does on a first visit" % i)
		t.check(out[1] >= 0.75 * out[0], "wear-%d: the second time at least three quarters as far" % i)
		t.check(out[2] >= 0.60 * out[0], "wear-%d: the third time at least three fifths" % i)

static func _paint(code: String, before: String) -> Color:
	var got := code.substr(code.find(before) + before.length()).get_slice(")", 0).split(",")
	return Color(float(got[0]), float(got[1]), float(got[2])) if code.contains(before) else Color(-1, -1, -1)

func test_every_screen_draws_the_same_garden_and_it_costs_little(t: T) -> void:
	var most := -1.0
	var draws := 0
	var room := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - LP.HEADROOM
	for depth in GARDEN_DEEP:
		for i in _floors(t, 1, 8):
			var fp: Variant = TW._plan("wear-%d" % i, depth)
			var name := "wear-%d/%d" % [i, depth]
			var on := _built(fp)
			var again := _built(TW._plan("wear-%d" % i, depth))
			t.check(str(_garden(on)) == str(_garden(again)), name + ": the same things in the same places")
			t.check(TW._picture(on) == TW._picture(again), name + ": the same meshes")
			again.free()
			var bare := _built(fp, true)
			var a := TW._cost(on)
			var b := TW._cost(bare)
			var share := float(a.x - b.x) / b.x
			most = maxf(most, share)
			draws = maxi(draws, a.y - b.y)
			t.check(share <= 0.03, "%s: %.2f %% more triangles" % [name, share * 100.0])
			t.check(a.y - b.y <= 8, "%s: %d more draws" % [name, a.y - b.y])
			var w := LP.worst(on)
			t.check(int(w.met) <= room, "%s: every surface meets at most %d lamps of a kind (%d %s)" % [name, room, w.met, w.what])
			t.eq(on.main_lights.size(), bare.main_lights.size(), name + ": no light more or less")
			for k in mini(on.main_lights.size(), bare.main_lights.size()):
				t.check(on.main_lights[k].light_energy == bare.main_lights[k].light_energy and on.main_lights[k].transform == bare.main_lights[k].transform, name + ": and each as it was")
			t.eq(on.find_children("*", "CollisionObject3D", true, false).size(), bare.find_children("*", "CollisionObject3D", true, false).size(), name + ": nothing solid")
			t.eq(on.find_children("*", "Label3D", true, false).size(), bare.find_children("*", "Label3D", true, false).size(), name + ": no words")
			# The sky still goes out with the lamps.
			for g: Array in (on.get_meta(&"arboretum") as Node3D).get("_glows"):
				t.check(is_equal_approx(float((g[0] as ShaderMaterial).get_shader_parameter("energy")), float(g[1])), name + ": what glows glows as it did")
			on.free()
			bare.free()
	t.note("at most %.2f %% more triangles and %d more draws" % [most * 100.0, draws])

func test_the_gardens_models_are_small_and_have_no_pictures(t: T) -> void:
	var bytes := 0
	var n := 0
	for dir: String in ["wear_garden", "wear_playroom"]:
		for f in DirAccess.get_files_at("res://assets/props/" + dir):
			if f.ends_with(".glb"):
				bytes += FileAccess.get_file_as_bytes("res://assets/props/%s/%s" % [dir, f]).size()
				n += int(dir == "wear_garden")
				if dir == "wear_garden":
					var kind := f.get_basename()
					t.check(kind in Garden.HEDGE or kind in Garden.GROUND or kind in Garden.TREE or kind in Garden.ROOF, kind + ": it is used")
					t.check(Garden.triangles(kind) in range(40, 251), "%s: %d triangles" % [f, Garden.triangles(kind)])
	t.eq(n, 15, "fifteen models")
	t.check(bytes <= 300 * 1024, "%d KB of models in both places" % (bytes / 1024))

## A deep Arboretum with its dangers on: nothing broken is drawn within reach of one.
func test_a_danger_in_the_garden_is_never_dressed_over(t: T) -> void:
	var kinds := {}
	var hid := 0
	for depth in GARDEN_DEEP:
		for i in _floors(t, 3, 20):
			var deck: Array[StringName] = [&"arboretum"]
			var r := HostRules.new(false, depth, deck, false, false, true)
			r.dangers = Dangers.resolve(["snare", "roost", "standpipes"])
			var s := r.prepare(Run.create_run("wear-%d" % i, ["a", "b"], deck))
			for _i in 2:
				var ins: Array[Run.PlayerInput] = []
				for p in s.players:
					ins.append(Run.PlayerInput.make(p.id, Move.body_at_cell(s.plan, s.plan.landing), 1.65, 0.0, 0.0, 90.0, 70.0))
				s = r.step(s, ins, 0.05).state
			var block: Variant = Dangers.block(s)
			if block == null:
				continue
			Garden.forced = 1 if depth == 12 else 2
			var lv := Level.new()
			lv.build(PlanDump.dump(s.plan, Run.car_geometry(s.plan), true), s.plan.seed, s.plan)
			Garden.forced = -1
			var name := "wear-%d/%d" % [i, depth]
			t.check(_garden(lv).size() > 0, name + ": a worn garden")
			for mi in (lv.get_meta(&"arboretum") as Node3D).get_children():
				if String(mi.name).begins_with("Wear_"):
					t.check((mi as MeshInstance3D).material_override == lv.get_meta(Wear.HIDES), name + ": what is told of a danger is what draws the broken things")
			FloorDress.keep_clear(lv, block)
			var got: Variant = (lv.get_meta(Wear.HIDES) as ShaderMaterial).get_shader_parameter("wear_clear")
			t.check(got is PackedVector4Array and (got as PackedVector4Array).size() == Wear.ZONES, name + ": the shader has its boxes")
			if got is PackedVector4Array:
				for d: Dictionary in (block as Dictionary).get("r", []):
					kinds[d.kind] = true
					var spot := Rect2(float(d.x), float(d.z), 0, 0).grow(0.8)
					for rec: Dictionary in _garden(lv):
						if bool(rec.high) or not spot.intersects(TW._flat(rec.aabb)):
							continue
						var c := (rec.aabb as AABB).get_center()
						var gone := false
						for b: Vector4 in got:
							gone = gone or (c.x > b.x and c.x < b.z and c.z > b.y and c.z < b.w)
						hid += int(gone)
						t.check(gone, "%s: a %s is drawn on the %s" % [name, rec.kind, d.kind])
			lv.free()
	Garden.forced = -1
	t.check(kinds.size() >= 2, "the dangers met: %s" % str(kinds.keys()))
	t.note("%d things gave way" % hid)
