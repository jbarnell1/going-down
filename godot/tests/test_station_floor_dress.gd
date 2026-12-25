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
## MD6 raised them from 2 and 9,000: the gallery's flat boards and desk are modelled bays and sections now.
const MESH_BUDGET := 24
## MD7 raised the triangles from 48,000: the crane was seven boxes and is a model of about 2,000 now. The whole floor's
## own limit (test_reactor_look) is as it was.
const TRI_BUDGET := 50000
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
	# A model has none: its colours are in its picture (test_it_gives_no_light... reads that).
	var c: Variant = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	return c if c is PackedColorArray else PackedColorArray()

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
	var all: Array = lv.get_meta(&"station_dr6_mats", [])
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
	t.check(mats.size() == all.size() and mats.has_all(all) and all.has(own) and not all.has(view.get(&"mat_props")), "every added mesh wears a material of its own (%d of %d)" % [mats.size(), all.size()])
	# The models' painted pictures: old paint, bakelite and paper. Nothing in them is as bright as a lamp or a signal.
	for m: ShaderMaterial in all:
		if m == own:
			continue
		var tex := m.get_shader_parameter("tex") as Texture2D
		if not t.check(tex != null and String(m.shader.resource_path).ends_with("prop.gdshader"), "a model wears the lit prop shader and its own picture"):
			continue
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		# Every texel, not a smaller copy: a painted lamp three centimetres wide is a few hundred of them.
		var pale := 0
		var hot := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				pale += int(_lum(c) > 0.85)
				hot += int(c.s > 0.75 and c.v > 0.75)
		t.check(pale <= 20 and hot <= 100, "%s: dull paint (%d pale, %d loud texels)" % [tex.resource_path.get_file(), pale, hot])
	t.eq(FD.OWN_LIT, View.SELF_LIT, "its own light with the mains is the walls' baked-in light")
	t.eq(FD.OWN_CUT, View.SELF_CUT, "and in the cut the walls' too")
	if own is ShaderMaterial:
		var sm := own as ShaderMaterial
		t.check(String(sm.shader.resource_path).ends_with("prop.gdshader") and sm.get_shader_parameter("tex") == null and float(sm.get_shader_parameter("use_vcol")) == 1.0,
			"it is the lit prop shader in vertex colours")
	for m: ShaderMaterial in all:
		t.check(is_equal_approx(float(m.get_shader_parameter("emit")), View.SELF_LIT), "with the mains it carries the walls' own light (%.2f)" % float(m.get_shader_parameter("emit")))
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
	t.check(all.all(func(m: ShaderMaterial) -> bool: return float(m.get_shader_parameter("emit")) == 0.0)
		and float((view.get(&"mat_wall_c") as ShaderMaterial).get_shader_parameter("self_light")) == 0.0, "at the cut the pieces lose their own light with the walls")
	view.call(&"set_power", 2)
	view.call(&"_apply")
	t.check(all.all(func(m: ShaderMaterial) -> bool: return is_equal_approx(float(m.get_shader_parameter("emit")), View.SELF_LIT)), "and get it back when the power is restored")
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
		var far := 0.0
		for p in _verts(lv.find_child("Station_crane_sdr6", true, false) as MeshInstance3D):
			# The carriages at the walls are out of a grabber's reach: it hangs a cell or more from them.
			if absf(p.x - hall.get_center().x) < hall.size.x * 0.5 - 2.0:
				far = maxf(far, p.z)
		t.check(hall.position.y + FD.GRABBER_FIRST - far >= FD.GRABBER_CLEAR, "%s: the crane is parked clear of the first place a grabber hangs (%.2f m)" % [sd, hall.position.y + FD.GRABBER_FIRST - far])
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

## The switchboard: whole bays side by side, one generator's bay, one that stands open and not next to it, and no bay
## but the common ones twice; the desk's sections side by side with one telephone; every needle's bay faces the room.
func test_the_switchboard_and_the_desk(t: T) -> void:
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var lv := _built(Station.generate_station(sd, 7))
		var rs := _rects(lv)
		var w := FD.gallery_walls(rs[0], rs[1])
		for kind: String in ["board", "desk"]:
			var at: Array[float] = []
			var what: Array[String] = []
			for r: Dictionary in lv.get_meta(&"station_dr6", []):
				if r["kind"] == kind:
					at.append((r["at"] as Vector3).z)
					what.append(r["what"])
			var long: float = FD.BAY if kind == "board" else FD.DESK_W
			for i in range(1, at.size()):
				t.check(at[i] - at[i - 1] > long - 0.001, "%s: %s %d does not run into the one before it" % [sd, kind, i])
			if kind == "desk":
				t.eq(what.count(FD.DESK_CALL), 1, "%s: one telephone" % sd)
				t.check(what.size() < 5 or what.has(FD.DESK_KINDS[0]) and what.has(FD.DESK_KINDS[1]), "%s: both plain sections stand in it (%s)" % [sd, str(what)])
				_desk_as_recorded(t, lv, at, what, w)
				continue
			t.eq(what.count(FD.GENERATOR), 1, "%s: one generator's bay (%s)" % [sd, str(what)])
			t.eq(what.count(FD.BURNT), 1, "%s: one burnt bay (%s)" % [sd, str(what)])
			if what.size() >= 4:
				t.eq(what.count(FD.OPENED), 1, "%s: one bay stands open (%s)" % [sd, str(what)])
				t.check(absi(what.find(FD.OPENED) - what.find(FD.GENERATOR)) > 1, "%s: not beside the generator's" % sd)
			for i in what.size() - 1:
				t.check(not [what[i], what[i + 1]] in [[FD.RELAYS, FD.BURNT], [FD.BURNT, FD.RELAYS]], "%s: the burnt relays do not stand beside the whole ones (%s)" % [sd, str(what)])
			for one in FD.COMMON:
				t.check(what.has(one) or what.size() < 6, "%s: %s is there" % [sd, one])
		var turned := 0
		for mi in _mine(lv):
			for side: Array in [["board_", w["back_n"]], ["desk_", w["glass_n"]]]:
				if String(mi.name).contains(side[0]):
					turned += 1
					t.check(mi.transform.basis.z.is_equal_approx(Vector3(side[1], 0, 0)), "%s: %s faces the room" % [sd, mi.name])
		t.check(turned >= 6, "%s: %d pieces looked at" % [sd, turned])
		lv.free()
	# For any length of wall and any seed, and not every floor in the same order.
	var many := {}
	for n in range(1, 13):
		for q in 24:
			var kinds := FD.bay_kinds(n, "bays-%d" % q)
			t.eq(kinds.size(), n, "%d bays asked, %d given" % [n, kinds.size()])
			t.check(kinds.count(FD.GENERATOR) == 1 and kinds.count(FD.BURNT) == int(n >= 3) and kinds.count(FD.OPENED) == int(n >= 4), "%d bays: each of the three once (%s)" % [n, str(kinds)])
			for i in n - 1:
				t.check(not [kinds[i], kinds[i + 1]] in [[FD.RELAYS, FD.BURNT], [FD.BURNT, FD.RELAYS]], "%d bays: %s" % [n, str(kinds)])
			if n == 8:
				many[str(kinds)] = true
	t.eq(many.size(), 3, "a wall of eight has three orders")

## POL6: every plain section is in one mesh, each as large as the file's half and over its own place, none twice.
func _desk_as_recorded(t: T, lv: Level, at: Array[float], what: Array[String], w: Dictionary) -> void:
	var desks := _mine(lv).filter(func(m: MeshInstance3D) -> bool: return String(m.name).contains("_desk_"))
	t.eq(desks.size(), 2, "%s: the desk is two draws, the telephone's section and the rest" % lv.plan["seed"])
	var plain: MeshInstance3D = desks.filter(func(m: MeshInstance3D) -> bool: return String(m.name).contains(FD.DESK_PLAIN))[0]
	var whole := (FD.ModelBatch.model(FD.DIR + FD.DESK_PLAIN + ".glb")[0] as Mesh)
	var own := [0, 0]
	var f := whole.get_faces()
	for i in range(0, f.size(), 3):
		own[int(f[i].x + f[i + 1].x + f[i + 2].x > 0.0)] += 1
	t.check(own[0] > 500 and own[1] > 500, "the file holds two sections (%s triangles)" % str(own))
	var n := {}
	var tris := _tri_list(plain)
	for i in range(0, tris.size(), 3):
		var z := (tris[i].z + tris[i + 1].z + tris[i + 2].z) / 3.0
		for k in at.size():
			if absf(z - at[k]) <= FD.DESK_W * 0.5:
				n[k] = int(n.get(k, 0)) + 1
				break
	for k in at.size():
		var want: int = 0 if what[k] == FD.DESK_CALL else own[FD.DESK_KINDS.find(what[k])]
		t.check(absi(int(n.get(k, 0)) - want) <= 12, "%s: section %d (%s) is drawn with %d triangles, its own are %d" % [lv.plan["seed"], k, what[k], int(n.get(k, 0)), want])

## The desk does not march: never three alike in a row, both kinds in any desk of six, and not every floor the same.
func test_the_desks_sections_change(t: T) -> void:
	var many := {}
	for n in range(1, 13):
		for q in 24:
			var kinds := FD.desk_kinds(n, "desk-%d" % q)
			t.check(kinds.size() == n and kinds.count(FD.DESK_CALL) == int(n >= 2), "%d sections, one telephone (%s)" % [n, str(kinds)])
			t.eq(str(kinds), str(FD.desk_kinds(n, "desk-%d" % q)), "the same for everybody")
			# (The telephone's section has the first plain one's doors.)
			var looks := kinds.map(func(k: String) -> int: return maxi(0, FD.DESK_KINDS.find(k)))
			var most := 0
			for i in looks.size() - 2:
				most += int(looks[i] == looks[i + 1] and looks[i] == looks[i + 2])
			t.eq(most, 0, "%d sections: no three alike in a row (%s)" % [n, str(kinds)])
			if n == 8:
				many[str(kinds)] = true
	t.check(many.size() >= 6, "a desk of eight has many orders (%d)" % many.size())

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
