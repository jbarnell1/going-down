# DR6: the Reactor's turbine hall and control gallery dressed (client/station_floor_dress.gd): crane runways on knee
# brackets, the crane parked at the rotor's end, instrument boards on the gallery's back wall, the control desk under the
# wired glass. Over several stations as the game makes them, drawn as a client draws them:
#   1. nothing added can be reached, hides anything or is seen through: every vertex is overhead along a long wall of
#      the hall or in the crane's bay (over every figure, the doors' heads and the glass's head), or on the gallery's back
#      wall or under the glass's sill, at most PROUD from the wall; none enters a body's space, a doorway, the lift or the
#      glass (the station dressing's own keep-out boxes); no collision, light, occluder, particles or text added; every
#      other mesh of the floor exactly as without it;
#   2. it gives no light: the station dressing's own lit steel (no emission, not unshaded), no side-room fill under any
#      piece, so the pieces go dark with the battens at the cut; every colour dull (nothing pale, nothing yellow, orange,
#      red or green enough to read as the cabinet, the fuse, the cassette or a lamp);
#   3. placed grabbers and steam jets (the host's own rules) never have a piece near them; no bracket over a hall jet's
#      band, nothing in the crawl;
#   4. the crane is parked at the rotor's end, clear of the rotor, and nothing hangs from it;
#   5. every station gets both runways with brackets, the crane, boards and the desk;
#   6. the same seed draws the same twice;
#   7. a stated budget of meshes and triangles.
extends RefCounted

const T = preload("res://tests/t.gd")
const FD = preload("res://client/station_floor_dress.gd")
const Station = preload("res://sim/station.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Dangers = preload("res://sim/dangers.gd")
const Steam = preload("res://sim/dangers/steam.gd")
const Look = preload("res://tests/test_reactor_look.gd")
const View = preload("res://client/station_view.gd")
const GrabberTests = preload("res://tests/test_danger_grabber.gd")

const S := 2.0
## Budget: meshes this file adds and the triangles in all.
const MESH_BUDGET := 2
const TRI_BUDGET := 9000
## Dull only: no vertex colour brighter (luminance) or more saturated than these.
const LUM_MAX := 0.7
const SAT_MAX := 0.3
## No bracket nearer a hall jet's line than this (m, along the hall): its scalding sheet (HAZARD_HALF) and more.
const JET_CLEAR := Steam.HAZARD_HALF + 0.3

const SEEDS: Array[String] = ["dr6", "dr6-a", "dr6-b", "alpha", "perf1", "ar1-budget-1"]
const QUICK_SEEDS: Array[String] = ["dr6", "dr6-b", "perf1"]

static func _built(fp: Floor.FloorPlan) -> Level:
	var level := Level.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(level)
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

static func _view(lv: Level) -> Node3D:
	return lv.get_meta(&"station") as Node3D

static func _mine(lv: Level) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in _view(lv).get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_sdr6"):
			out.append(c)
	return out

static func _verts(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return out
	for p: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		out.append(mi.global_transform * p)
	return out

static func _tri_list(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a: Array = mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for p in v:
			out.append(mi.global_transform * p)
	else:
		for k in idx:
			out.append(mi.global_transform * v[k])
	return out

static func _colors(mi: MeshInstance3D) -> PackedColorArray:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return PackedColorArray()
	return mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]

static func _count_class(n: Node, cls: String) -> int:
	var k := 1 if n.is_class(cls) else 0
	for c in n.get_children():
		k += _count_class(c, cls)
	return k

## Every mesh on the level but this file's, by path and vertices (an unnamed node by its parent's path and its order).
static func _others(lv: Level) -> String:
	var parts: Array[String] = []
	var stack: Array = [[lv, ""]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		var n: Node = top[0]
		var i := 0
		for c in n.get_children():
			var path := "%s/%s" % [top[1], ("#%d" % i) if String(c.name).begins_with("@") else String(c.name)]
			stack.append([c, path])
			if c is MeshInstance3D and not String(c.name).ends_with("_sdr6"):
				var mi := c as MeshInstance3D
				parts.append("%s:%s:%s" % [path, str(_verts(mi)).md5_text(), str(mi.transform)])
			i += 1
	parts.sort()
	return "|".join(parts)

static func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

static func _rects(lv: Level) -> Array[Rect2]:
	var a: Dictionary = _view(lv).get(&"anchors")
	return [_view(lv).call(&"rect", a.get("hall")), _view(lv).call(&"rect", a.get("gallery"))]

static func _crane_z(lv: Level) -> float:
	for r: Dictionary in lv.get_meta(&"station_dr6", []):
		if r["kind"] == "crane":
			return float(r["z"])
	return INF

## Where a vertex is: "overhead", "crane", "boards", "desk", or why it is wrong.
static func _where(lv: Level, p: Vector3) -> String:
	var rs := _rects(lv)
	var hall: Rect2 = rs[0]
	var gal: Rect2 = rs[1]
	if p.y > FD.LH + 0.001 or p.y < -0.001:
		return "outside the storey"
	if hall.grow(0.001).has_point(Vector2(p.x, p.z)) and p.y >= FD.HIGH - 0.001:
		var off := minf(p.x - hall.position.x, hall.end.x - p.x)
		if off <= FD.RUNWAY_OUT + 0.001 and off >= FD.WALL_HALF - 0.001:
			return "overhead"
		if absf(p.z - _crane_z(lv)) <= FD.CRANE_HALF + 0.001:
			return "crane"
		return "overhead in the open hall"
	var w := FD.gallery_walls(hall, gal)
	var in_gal := p.z >= gal.position.y - 0.001 and p.z <= gal.end.y + 0.001
	var back := (p.x - float(w["back"])) * float(w["back_n"])
	if in_gal and back >= FD.WALL_HALF - 0.001 and back <= FD.WALL_HALF + FD.PROUD + 0.001:
		return "boards" if p.y <= FD.BOARD_TOP + 0.001 else "boards too high"
	var glass := (p.x - float(w["glass"])) * float(w["glass_n"])
	if in_gal and glass >= FD.WALL_HALF - 0.001 and glass <= FD.WALL_HALF + FD.PROUD + 0.001:
		return "desk" if p.y <= 1.0 else "desk over the sill"
	if hall.grow(0.001).has_point(Vector2(p.x, p.z)):
		return "low in the hall"
	return "elsewhere"

# --- 1 ----------------------------------------------------------------------------------------------------------------

func test_nothing_added_can_be_reached_hides_or_blocks(t: T) -> void:
	var bad: Array[String] = []
	var kinds := {}
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var fp := Station.generate_station(sd, 7)
		var on := _built(fp)
		FD.enabled = false
		var off := _built(fp)
		FD.enabled = true
		t.check(_mine(off).is_empty() and not _mine(on).is_empty(), "%s: drawn only when on" % sd)
		for cls: String in ["CollisionObject3D", "CollisionShape3D", "Light3D", "OccluderInstance3D", "GPUParticles3D", "CPUParticles3D", "Label3D"]:
			t.eq(_count_class(on, cls), _count_class(off, cls), "%s: no %s added" % [sd, cls])
		t.eq(_others(on), _others(off), "%s: every other mesh of the floor is drawn as without it" % sd)
		for mi in _mine(on):
			t.check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s casts no shadow" % [sd, mi.name])
			for p: Vector3 in _verts(mi):
				var w := _where(on, p)
				kinds[w] = int(kinds.get(w, 0)) + 1
				if not w in ["overhead", "crane", "boards", "desk"]:
					bad.append("%s: a vertex %s at %s" % [sd, w, p])
		# The station dressing's own keep-out boxes: a body's space below head height, each doorway, the lift, the glass.
		var boxes := Look._keep_out(on, fp)
		var hits := 0
		var first := ""
		for mi in _mine(on):
			var tris := _tri_list(mi)
			for k in range(0, tris.size(), 3):
				for b in boxes:
					if Look.tri_box(tris[k], tris[k + 1], tris[k + 2], b):
						hits += 1
						if first.is_empty():
							first = "%s in %s" % [(tris[k] + tris[k + 1] + tris[k + 2]) / 3.0, b]
						break
		t.check(hits == 0, "%s: no triangle enters a body's space, a doorway, the lift or the glass (%d: %s)" % [sd, hits, first])
		on.free()
		off.free()
	t.check(int(kinds.get("overhead", 0)) > 200 and int(kinds.get("crane", 0)) > 50 and int(kinds.get("boards", 0)) > 200 and int(kinds.get("desk", 0)) > 20,
		"vertices of every kind were checked: %s" % str(kinds))
	t.check(bad.is_empty(), "every vertex is overhead by a wall, in the crane's bay, on the boards or under the sill (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])

# --- 2 ----------------------------------------------------------------------------------------------------------------

func test_it_gives_no_light_and_nothing_reads_as_a_rule_object(t: T) -> void:
	var lv := _built(Station.generate_station("dr6", 7))
	var view := _view(lv)
	var own: Material = lv.get_meta(&"station_dr6_mat") if lv.has_meta(&"station_dr6_mat") else null
	var mats := {}
	var loud: Array[String] = []
	var seen := 0
	for mi in _mine(lv):
		mats[mi.material_override] = true
		for c: Color in _colors(mi):
			seen += 1
			var sat := c.s
			if _lum(c) > LUM_MAX or sat > SAT_MAX:
				if loud.size() < 3:
					loud.append(str(c))
	t.check(mats.size() == 1 and mats.has(own) and own != view.get(&"mat_props"), "every added mesh wears one material of its own (%d materials)" % mats.size())
	t.eq(FD.OWN_LIT, View.SELF_LIT, "its own light with the mains is the walls' baked-in light")
	t.eq(FD.OWN_CUT, View.SELF_CUT, "and in the cut the walls' too")
	if own is ShaderMaterial:
		var sm := own as ShaderMaterial
		t.check(String(sm.shader.resource_path).ends_with("prop.gdshader") and sm.get_shader_parameter("tex") == null and float(sm.get_shader_parameter("use_vcol")) == 1.0,
			"it is the lit prop shader in vertex colours")
		t.check(is_equal_approx(float(sm.get_shader_parameter("emit")), View.SELF_LIT), "with the mains it carries the walls' own light (%.2f)" % float(sm.get_shader_parameter("emit")))
	t.check(seen > 500 and loud.is_empty(), "every colour is dull: none brighter than %.2f or more saturated than %.2f (%s)" % [LUM_MAX, SAT_MAX, ", ".join(loud)])
	# No side room's fill reaches a piece (the hall and the gallery have none), so the pieces are lit by the station's own
	# lights alone; at the cut the battens go out and only the emergency lamps and the near light are left.
	var filled := 0
	for mi in _mine(lv):
		for p: Vector3 in _verts(mi):
			var cell := Vector2i(floori(p.x / S), floori(p.z / S))
			var f: Vector2 = (view.get(&"fill_cells") as Dictionary).get(cell, Vector2.ZERO)
			if f.x > 0.0:
				filled += 1
	t.check(filled == 0, "no piece stands where the side rooms' fill is drawn (%d vertices)" % filled)
	view.call(&"set_power", 1)
	view.call(&"_apply")
	var lit := 0
	for l: Light3D in lv.main_lights:
		lit += int(l.visible and l.light_energy > 0.0)
	t.check(lit == 0 and view.get(&"fill_k") == 0.0, "at the cut every batten is out (%d on) and no fill is drawn" % lit)
	t.check(own is ShaderMaterial and float((own as ShaderMaterial).get_shader_parameter("emit")) == 0.0
		and float((view.get(&"mat_wall_c") as ShaderMaterial).get_shader_parameter("self_light")) == 0.0, "at the cut the pieces lose their own light with the walls")
	view.call(&"set_power", 2)
	view.call(&"_apply")
	t.check(is_equal_approx(float((own as ShaderMaterial).get_shader_parameter("emit")), View.SELF_LIT), "and get it back when the power is restored")
	lv.free()

# --- 3 ----------------------------------------------------------------------------------------------------------------

func test_placed_grabbers_and_steam_never_meet_a_piece(t: T) -> void:
	var counts := {"grabber": 0, "hall": 0, "crawl": 0}
	var bad: Array[String] = []
	var tuning := {&"danger.per_floor": 3.0, &"danger.per_floor_deep": 3.0}
	for i in (10 if t.quick else 40):
		var rs: Array = GrabberTests._run("dr6-danger-%d" % i, ["a", "b"], tuning, &"reactor", ["grabber", "steam"])
		var s: Run.RunState = rs[1]
		if s.dangers == null or s.plan == null or s.plan.place != &"reactor":
			continue
		var recs: Array = (s.dangers as Dangers.DangerFloor).records
		var lv := _built(s.plan)
		var verts := PackedVector3Array()
		for mi in _mine(lv):
			verts.append_array(_verts(mi))
		var crawl: Array = s.plan.station["crawl"]
		for r: Dictionary in recs:
			var at := Vector2(float(r["x"]), float(r["z"]))
			if r["kind"] == &"grabber":
				counts["grabber"] += 1
				for p in verts:
					if Vector2(p.x, p.z).distance_to(at) < FD.GRABBER_CLEAR:
						bad.append("floor %d: a piece %.2f m from a grabber" % [i, Vector2(p.x, p.z).distance_to(at)])
						break
			elif r["kind"] == &"steam":
				var band: Array = (r["k"] as Dictionary)["band"]
				if int((r["k"] as Dictionary)["which"]) == Steam.WHICH_HALL:
					counts["hall"] += 1
					var line := (float(band[1]) + float(band[3])) * 0.5
					for b: Dictionary in lv.get_meta(&"station_dr6", []):
						if b["kind"] == "bracket" and absf(float(b["z"]) - line) < JET_CLEAR:
							bad.append("floor %d: a bracket at z %.1f by a jet's line %.1f" % [i, b["z"], line])
					# Low pieces inside the band's own cells (the hall's): the gallery's desk may stand beside a band, behind the
					# glass's low wall, where the sheet (which stops at the hall's walls) never reaches.
					for p in verts:
						if p.y < FD.RUNWAY_LOW - 0.001 and absf(p.z - line) < Steam.HAZARD_HALF + 0.1 and p.x > float(band[0]) - 0.05 and p.x < float(band[2]) + 0.05:
							bad.append("floor %d: a piece under the runways in a jet's band at %s" % [i, p])
							break
				else:
					counts["crawl"] += 1
			for p in verts:
				if crawl.has(Vector2i(floori(p.x / S), floori(p.z / S))):
					bad.append("floor %d: a piece in the crawl at %s" % [i, p])
					break
		lv.free()
	t.check(int(counts["grabber"]) > 2 and int(counts["hall"]) > 2 and int(counts["crawl"]) > 2, "placed dangers were checked: %s" % str(counts))
	t.check(bad.is_empty(), "no piece near a grabber, over a hall jet's band or in the crawl (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])

# --- 4 ----------------------------------------------------------------------------------------------------------------

func test_the_crane_is_parked_at_the_rotor_and_nothing_hangs(t: T) -> void:
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var fp := Station.generate_station(sd, 7)
		var lv := _built(fp)
		var rotor: Node3D = (_view(lv).get(&"dresser") as Node).get(&"rotor_node")
		var b: AABB = rotor.get_meta(&"bounds")
		var zc := _crane_z(lv)
		var hall: Rect2 = _rects(lv)[0]
		t.check(zc - hall.position.y < 5.0, "%s: the crane is parked at the rotor's end (%.1f m from the end wall)" % [sd, zc - hall.position.y])
		var low := INF
		var into := 0
		for mi in _mine(lv):
			for p: Vector3 in _verts(mi):
				if absf(p.z - zc) <= FD.CRANE_HALF + 0.001 and hall.has_point(Vector2(p.x, p.z)):
					low = minf(low, p.y)
					if b.grow(0.02).has_point(p):
						into += 1
		t.check(into == 0, "%s: the crane clears the rotor (%d vertices in it)" % [sd, into])
		t.check(low >= FD.CRANE_LOW - 0.001, "%s: nothing of the crane hangs under %.2f m (lowest %.2f)" % [sd, FD.CRANE_LOW, low])
		t.note("%s: rotor top %.2f, crane at z %.1f (rotor %.1f..%.1f)" % [sd, b.end.y, zc, b.position.z, b.end.z])
		lv.free()

# --- 5 ----------------------------------------------------------------------------------------------------------------

func test_every_station_gets_every_piece(t: T) -> void:
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var lv := _built(Station.generate_station(sd, 7))
		var n := {}
		for r: Dictionary in lv.get_meta(&"station_dr6", []):
			n[r["kind"]] = int(n.get(r["kind"], 0)) + 1
		t.check(int(n.get("runway", 0)) == 2 and int(n.get("bracket", 0)) >= 4 and int(n.get("crane", 0)) == 1
			and int(n.get("board", 0)) >= 3 and int(n.get("desk", 0)) >= 1, "%s: runways, brackets, the crane, boards and the desk: %s" % [sd, str(n)])
		lv.free()

# --- 6 ----------------------------------------------------------------------------------------------------------------

func test_the_same_seed_draws_the_same(t: T) -> void:
	var a := _built(Station.generate_station("dr6-b", 7))
	var b := _built(Station.generate_station("dr6-b", 7))
	var c := _built(Station.generate_station("dr6", 7))
	var sig := func(lv: Level) -> String:
		var parts := PackedStringArray()
		for mi in _mine(lv):
			parts.append("%s:%s" % [mi.name, str(_verts(mi)).md5_text()])
		return ",".join(parts)
	t.check(not str(sig.call(a)).is_empty() and sig.call(a) == sig.call(b), "two screens of one floor draw the same pieces")
	t.eq(str(a.get_meta(&"station_dr6", [])), str(b.get_meta(&"station_dr6", [])), "and the same records")
	t.check(sig.call(a) != sig.call(c), "another floor draws its own")
	a.free()
	b.free()
	c.free()

# --- 7 ----------------------------------------------------------------------------------------------------------------

func test_it_costs_few_meshes_and_triangles(t: T) -> void:
	var worst_m := 0
	var worst_t := 0
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var lv := _built(Station.generate_station(sd, 7))
		var mine := _mine(lv)
		var tris := 0
		for mi in mine:
			tris += _tri_list(mi).size() / 3
		worst_m = maxi(worst_m, mine.size())
		worst_t = maxi(worst_t, tris)
		lv.free()
	t.note("worst %d meshes, %d triangles" % [worst_m, worst_t])
	t.check(worst_m <= MESH_BUDGET, "at most %d meshes (%d)" % [MESH_BUDGET, worst_m])
	t.check(worst_t <= TRI_BUDGET, "at most %d triangles (%d)" % [TRI_BUDGET, worst_t])
