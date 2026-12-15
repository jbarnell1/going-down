extends RefCounted
## DR8: the Prison's hall, bank room and Recreation Room dressed (client/prison_floor_dress.gd), looks only. On the plan
## without the Recreation Room and on the plan with it (the game's rooms):
##   1. nothing added is solid or gives light: no collision, light, occluder, label or particles; no shadow; every light,
##      every other mesh, the bunks, the cabinets, the windows and the kiosk exactly as without it;
##   2. every piece is on a wall: the panelling flat on it, the services and the horns high up and close to it, nothing
##      on the floor, nothing near the hall's middle line;
##   3. every piece keeps clear of the boards, plates, signs, lamps, kiosk, cassette deck, doorways and open leaves, the
##      cells, the lobby, the counter, the bays, every walking volume and every light, and out of the line from the lift
##      to the hanging sign;
##   4. the same every time, from the plan alone; without the Recreation Room nothing of the room's, and the rest is
##      drawn the same with it as without;
##   5. what is overhead glows exactly as much as the ceiling, the panelling not at all, with no texture and nothing
##      orange overhead, and lights out leaves it as it is;
##   6. a stated budget of meshes and triangles.

const T = preload("res://tests/t.gd")
const PrisonView = preload("res://client/prison_view.gd")
const Prison = preload("res://sim/prison.gd")
const FD = preload("res://client/prison_floor_dress.gd")
const Review = preload("res://net/reactor_review.gd")

const S := 2.0
const LH := 3.2
## The hall's middle line (z, m), and how far from it nothing may come.
const HALL_MID_Z := 17.0
const MID_CLEAR := 0.35
## On a wall: the panelling and the cornice at most WALL_PROUD off it; the services at most SERVICE_OUT off it and
## nowhere under SERVICE_LOW; a horn at most HORN_OUT off it and nowhere under HORN_LOW; anything under FLOOR_Y at most
## FLOOR_PROUD off its wall.
const WALL_PROUD := 0.15
const SERVICE_OUT := 0.35
const SERVICE_LOW := 2.8
const HORN_OUT := 0.5
const HORN_LOW := 2.6
const FLOOR_Y := 0.3
const FLOOR_PROUD := 0.05
## A horn's mouth reads from down the hall at this width along its wall and over.
const HORN_READS := 0.28
## The margin kept round everything that must stay clear.
const MARGIN := 0.1
## The walking volume: every walkable cell less this off its edges, up to this height.
const WALK_IN := 0.3
const WALK_TOP := 2.4
## Budget: meshes of its own and triangles in all, on either plan.
const MESH_BUDGET := 2
const TRI_BUDGET := 5000
## The view's own pieces kept clear of, by name.
const NAMED: Array[String] = ["DayBoard", "ReportBoard", "RemissionNotice", "Kiosk", "WindowSign_", "WindowNumber_",
	"WindowClosed_", "CellNumber_", "BankSign", "BankStrip", "RecSign", "RecHangingSign", "RecNotice_", "RecBayNumber_",
	"RecPlate", "HallLamp_", "RecLamp_", "NightLamp_", "RecNightLamp", "RecClock", "RecInnerNotice"]

static func _prison(rec: bool) -> Level:
	var level := Level.new()
	level.build(PrisonView.plain_plan(rec), "prison")
	return level

static func _mine(lv: Level) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in lv.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("Prison_fd_"):
			out.append(c)
	return out

static func _records(lv: Level) -> Array:
	return lv.get_meta(&"prison_floor_dress", [])

static func _view(lv: Level) -> RefCounted:
	return lv.get_meta(&"prison") as RefCounted

static func _verts(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return out
	for p: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		out.append(mi.transform * p)
	return out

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

## Everything on the level but this file's meshes: every light (name, kind, place, energy, reach, shown), every mesh
## (name, place, box), and where the view put the bunks, cabinets, windows and kiosk.
static func _others(lv: Level) -> String:
	var view := _view(lv)
	var parts := PackedStringArray([str(view.get("cabinet_centres")), str(view.get("bunk_centres")), str(view.get("window_centres")), str(view.get("kiosk_centre"))])
	for c in lv.get_children():
		var n := "unnamed" if String(c.name).begins_with("@") else String(c.name)
		if c is Light3D:
			var l := c as Light3D
			parts.append("%s %s %s %.3f %.3f %s" % [n, l.get_class(), l.position, l.light_energy, float(l.get("omni_range")) if l is OmniLight3D else 0.0, l.visible])
		elif c is MeshInstance3D and not String(c.name).begins_with("Prison_fd_"):
			var mi := c as MeshInstance3D
			parts.append("%s %s %s %s" % [n, mi.position, mi.get_aabb(), str(_verts(mi)).md5_text()])
	return "\n".join(parts)

## How far the box stands off its wall: [nearest, furthest] (m, out along n from the face).
static func _proud(r: Dictionary) -> Vector2:
	var box: AABB = r.aabb
	var face: Vector3 = r.face
	var n: Vector3 = r.n
	var deep := -INF
	var shallow := INF
	for k in 8:
		var p := box.position + Vector3(box.size.x * float(k & 1), box.size.y * float((k >> 1) & 1), box.size.z * float((k >> 2) & 1))
		deep = maxf(deep, (p - face).dot(n))
		shallow = minf(shallow, (p - face).dot(n))
	return Vector2(shallow, deep)

static func _room_at(lv: Level, c: Vector2i) -> Dictionary:
	for r: Dictionary in lv.plan.rooms:
		if c.x >= int(r.x) and c.y >= int(r.y) and c.x < int(r.x) + int(r.w) and c.y < int(r.y) + int(r.h):
			return r
	return {}

static func _box_of(a: Vector3, b: Vector3) -> AABB:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	return AABB(lo, hi - lo)

## What the pieces keep clear of: [what, box], already grown by MARGIN where a margin applies.
static func _keep(lv: Level, rec: bool) -> Array:
	var out: Array = []
	# The view's named pieces: boards, plates, signs, lamps, the kiosk's screen, the clock, the odds plates.
	for c in lv.get_children():
		if not c is MeshInstance3D:
			continue
		var nm := String(c.name)
		for pre: String in NAMED:
			if nm.begins_with(pre):
				var mi := c as MeshInstance3D
				out.append([nm, (mi.transform * mi.get_aabb()).grow(MARGIN)])
				break
	# The kiosk's cabinet and housing (in the merged steel), with its plate.
	var kc := lv.cell_center(0, Prison.KIOSK.x, Prison.KIOSK.y)
	out.append(["the kiosk", AABB(Vector3(kc.x - 0.4, 0.0, Prison.HALL_ROW * S), Vector3(0.8, 2.3, 0.6)).grow(MARGIN)])
	# The cassette deck: the north wall at x 22 to 24 below 2.8 m, as it is and before the tape comes home.
	out.append(["the cassette deck", AABB(Vector3(Review.STATION_POSITION.x - 1.0, 0.0, Prison.HALL_ROW * S), Vector3(2.0, 2.79, 0.8))])
	# The lobby, the cells.
	out.append(["the lobby", AABB(Vector3(Prison.LANDING_CELL.x * S, 0.0, Prison.LANDING_CELL.y * S), Vector3(S, LH, S))])
	for r: Dictionary in lv.plan.rooms:
		if str(r.kind) == "closet":
			out.append(["cell at %d,%d" % [int(r.x), int(r.y)], AABB(Vector3(int(r.x) * S, 0.0, int(r.y) * S), Vector3(int(r.w) * S, LH, int(r.h) * S))])
	# The counter, its glass and cards (to 2.5 m), and the fascia over them.
	var b := Prison.BANK_ROOM
	var glass_z := b.end.y * S
	out.append(["the counter", AABB(Vector3(b.position.x * S, 0.0, glass_z - 0.15), Vector3(b.size.x * S, 2.5, 2.15))])
	out.append(["the fascia", AABB(Vector3(b.position.x * S, 2.4, glass_z + 0.15), Vector3(b.size.x * S, LH - 2.4, 0.3))])
	# Every doorway with its frame, and every open leaf.
	for d: Dictionary in lv.plan.doors:
		var ca := Vector2i(int(d.ax), int(d.ay))
		var cb := Vector2i(int(d.bx), int(d.by))
		var a := lv.cell_center(0, ca.x, ca.y)
		var bb := lv.cell_center(0, cb.x, cb.y)
		var mid := (a + bb) * 0.5
		var across := Vector3(absf(bb.z - a.z), 0, absf(bb.x - a.x)).normalized()
		var thru := (bb - a).normalized().abs()
		var half := Level.DOOR_W * 0.5 + 0.12
		out.append(["a doorway at %s" % mid, AABB(mid - across * half - thru * 0.5, across * half * 2.0 + thru + Vector3(0, Level.DOOR_H + 0.1, 0)).grow(MARGIN)])
		var inside := ca
		var outside := cb
		var room := _room_at(lv, ca)
		if room.is_empty() or not str(room.kind) in ["closet", "ward", "rec"]:
			inside = cb
			outside = ca
			room = _room_at(lv, cb)
		if room.is_empty() or not str(room.kind) in ["closet", "ward", "rec"]:
			continue
		var fwd := Vector3(inside.x - outside.x, 0, inside.y - outside.y)
		var side := Vector3(-fwd.z, 0, fwd.x)
		var centre := Vector3((int(room.x) + int(room.w) * 0.5) * S, 0, (int(room.y) + int(room.h) * 0.5) * S)
		if (centre - mid).dot(side) < 0.0:
			side = -side
		out.append(["an open leaf at %s" % mid, _box_of(mid + side * 0.5, mid + side * 1.66 + fwd * 0.2 + Vector3(0, Level.DOOR_H, 0)).grow(MARGIN)])
	# The hall's east end wall (the mugshot wall's place).
	var end_x := ((Prison.REC_DOOR_X if rec else Prison.HALL_X1) + 1) * S
	out.append(["the hall's end wall", AABB(Vector3(end_x - 0.07 - MARGIN, 0.0, Prison.HALL_ROW * S), Vector3(0.07 + MARGIN, LH, S))])
	if rec:
		# The hanging sign, its frame and rods, to the ceiling.
		var c := PrisonView.rec_hanging_centre()
		out.append(["the hanging sign", AABB(Vector3(c.x - 0.1, c.y - 0.6, c.z - PrisonView.REC_HANG_W * 0.5 - 0.1), Vector3(0.2, LH - c.y + 0.6, PrisonView.REC_HANG_W + 0.2))])
		# The bays: each one's whole column, its plate, rods and lamp, from in front of its line to the back wall.
		for i in Prison.REC_BAY_X_M.size():
			var bx: float = Prison.REC_BAY_X_M[i]
			var z0 := Prison.REC_BAY_FRONT_Z_M - 0.6
			out.append(["bay %d" % (i + 1), AABB(Vector3(bx - Prison.REC_BAY_W_M * 0.5 - 0.2, 0.0, z0), Vector3(Prison.REC_BAY_W_M + 0.4, LH, Prison.REC_ROOM.end.y * S - z0))])
	# Where anyone walks.
	for y in lv.H:
		for x in lv.W:
			if lv.kind(0, x, y) in ["corridor", "room", "landing"]:
				out.append(["the walk in cell %d,%d" % [x, y], AABB(Vector3(x * S + WALK_IN, 0.0, y * S + WALK_IN), Vector3(S - WALK_IN * 2.0, WALK_TOP, S - WALK_IN * 2.0))])
	return out

# --- 1 ----------------------------------------------------------------------------------------------------------------

## Nothing added is solid or gives light, and everything else on the floor is exactly as without it.
func test_nothing_solid_no_light_nothing_else_moves(t: T) -> void:
	for rec: bool in [false, true]:
		var on := _prison(rec)
		FD.off = true
		var bare := _prison(rec)
		FD.off = false
		var what := "with the Recreation Room" if rec else "without the Recreation Room"
		t.check(_mine(bare).is_empty() and not bare.has_meta(&"prison_floor_dress"), "%s: nothing drawn when off" % what)
		t.check(_mine(on).size() >= 1 and _mine(on).size() <= MESH_BUDGET, "%s: %d meshes of its own" % [what, _mine(on).size()])
		for cls: String in ["CollisionObject3D", "CollisionShape3D", "Light3D", "OccluderInstance3D", "Label3D", "GPUParticles3D", "CPUParticles3D"]:
			t.eq(_count_class(on, cls), _count_class(bare, cls), "%s: no %s added" % [what, cls])
		var lamps: Array = _view(on).get("lamp_meshes")
		for mi in _mine(on):
			t.check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and mi.get_child_count() == 0 and not mi in lamps, "%s: %s draws only, casts no shadow and is no lamp" % [what, mi.name])
		var a := _others(on).split("\n")
		var b := _others(bare).split("\n")
		var diff := PackedStringArray()
		for i in maxi(a.size(), b.size()):
			if i >= a.size() or i >= b.size() or a[i] != b[i]:
				diff.append("%s / %s" % [a[i] if i < a.size() else "-", b[i] if i < b.size() else "-"])
		t.check(diff.is_empty(), "%s: every light, mesh, bunk, cabinet, window and the kiosk as without it (%d: %s)" % [what, diff.size(), "; ".join(diff.slice(0, 3))])
		on.free()
		bare.free()

# --- 2 ----------------------------------------------------------------------------------------------------------------

## Every piece is on a wall, never behind it: the panelling and cornice flat on it, the services and horns high and
## close to it; nothing low stands off a wall; nothing in the hall comes near its middle line; every horn reads.
func test_every_piece_is_on_a_wall(t: T) -> void:
	for rec: bool in [false, true]:
		var lv := _prison(rec)
		var bad := PackedStringArray()
		var kinds := {}
		for r: Dictionary in _records(lv):
			var kind := str(r.kind)
			kinds[kind] = int(kinds.get(kind, 0)) + 1
			var box: AABB = r.aabb
			var pr := _proud(r)
			var limit := WALL_PROUD
			var low := 0.0
			match kind:
				"hanger", "tray", "pipe":
					limit = SERVICE_OUT
					low = SERVICE_LOW
				"speaker":
					limit = HORN_OUT
					low = HORN_LOW
				"wainscot", "cornice":
					limit = 0.055
			var tag := "%s (%s) at %s" % [kind, r.place, box.position]
			if pr.x < -0.002:
				bad.append("%s reaches %.3f m behind its wall" % [tag, -pr.x])
			if pr.y > limit + 0.001:
				bad.append("%s stands %.3f m off its wall (at most %.2f)" % [tag, pr.y, limit])
			if box.position.y < low - 0.001:
				bad.append("%s comes down to %.3f m (not under %.2f)" % [tag, box.position.y, low])
			if box.end.y > LH + 0.001:
				bad.append("%s goes through the ceiling (%.3f m)" % [tag, box.end.y])
			if box.position.y < FLOOR_Y and pr.y > FLOOR_PROUD + 0.001:
				bad.append("%s stands %.3f m off its wall low down" % [tag, pr.y])
			if str(r.place) == "hall" and box.end.z > HALL_MID_Z - MID_CLEAR and box.position.z < HALL_MID_Z + MID_CLEAR:
				bad.append("%s comes within %.2f m of the hall's middle line" % [tag, MID_CLEAR])
			if kind == "speaker":
				var n: Vector3 = r.n
				var along := box.size.x if absf(n.z) > 0.5 else box.size.z
				if along < HORN_READS:
					bad.append("%s is only %.3f m across" % [tag, along])
		t.check(bad.is_empty(), "%s: %d: %s" % ["rec" if rec else "plain", bad.size(), "; ".join(bad.slice(0, 4))])
		for k: String in ["speaker", "hanger", "tray", "pipe", "wainscot", "cornice"]:
			t.check(kinds.has(k), "%s: the prison has a %s" % ["rec" if rec else "plain", k])
		t.eq(int(kinds.get("speaker", 0)), 5 if rec else 4, "%s: the loudspeakers" % ("rec" if rec else "plain"))
		t.note("%s: %s" % ["rec" if rec else "plain", kinds])
		lv.free()

# --- 3 ----------------------------------------------------------------------------------------------------------------

## No piece meets, with a margin, anything a player reads, uses or walks through, or any light; nothing stands in the
## line from the lift to the hanging sign.
func test_every_piece_keeps_clear(t: T) -> void:
	for rec: bool in [false, true]:
		var lv := _prison(rec)
		var keep := _keep(lv, rec)
		var named := 0
		for k: Array in keep:
			for pre: String in NAMED:
				if str(k[0]).begins_with(pre):
					named += 1
					break
		t.check(named >= 30, "%s: the view's named pieces found (%d)" % ["rec" if rec else "plain", named])
		var bad := PackedStringArray()
		for r: Dictionary in _records(lv):
			var box: AABB = r.aabb
			for k: Array in keep:
				var kb: AABB = k[1]
				if box.intersects(kb):
					bad.append("%s (%s) at %s meets %s" % [r.kind, r.place, box.position, k[0]])
			for c in lv.get_children():
				if c is Light3D and box.grow(MARGIN).has_point((c as Light3D).position):
					bad.append("%s (%s) at %s is by the light %s" % [r.kind, r.place, box.position, c.name])
		if rec:
			var hang: MeshInstance3D = lv.find_child("RecHangingSign", false, false) as MeshInstance3D
			t.check(hang != null, "the hanging sign is there")
			if hang != null:
				var q := hang.mesh as QuadMesh
				var c := hang.position
				var hw := q.size.x * 0.5
				var hh := q.size.y * 0.5
				for eye: Vector3 in [Vector3(Prison.LANDING_CELL.x * S + 0.5, 1.6, HALL_MID_Z), Vector3(Prison.HALL_X0 * S + 0.2, 1.6, HALL_MID_Z)]:
					for to: Vector3 in [c, c + Vector3(0, hh, hw), c + Vector3(0, hh, -hw), c + Vector3(0, -hh, hw), c + Vector3(0, -hh, -hw)]:
						for r: Dictionary in _records(lv):
							var box: AABB = r.aabb
							if box.intersects_segment(eye, to) != null:
								bad.append("%s (%s) at %s stands between the lift and the hanging sign" % [r.kind, r.place, box.position])
		t.check(bad.is_empty(), "%s: %d: %s" % ["rec" if rec else "plain", bad.size(), "; ".join(bad.slice(0, 4))])
		lv.free()

# --- 4 ----------------------------------------------------------------------------------------------------------------

static func _drawn(lv: Level) -> String:
	var parts: Array[String] = []
	for mi in _mine(lv):
		parts.append("%s:%s" % [mi.name, str(_verts(mi)).md5_text()])
	parts.sort()
	return "|".join(parts)

## Two screens draw the same pieces and vertices; the file draws from the plan alone; without the Recreation Room nothing
## of the room's is drawn, and the hall and the bank room are drawn the same with it as without.
func test_the_same_every_time_from_the_plan(t: T) -> void:
	for rec: bool in [false, true]:
		var a := _prison(rec)
		var b := _prison(rec)
		t.check(not _records(a).is_empty(), "dressed (%d pieces)" % _records(a).size())
		t.eq(str(_records(b)).md5_text(), str(_records(a)).md5_text(), "%s: the same pieces twice" % ("rec" if rec else "plain"))
		t.eq(_drawn(b), _drawn(a), "%s: the same vertices twice" % ("rec" if rec else "plain"))
		a.free()
		b.free()
	var src := FileAccess.get_file_as_string("res://client/prison_floor_dress.gd")
	t.check(src.length() > 1000, "the dressing's source read")
	for w: String in ["randf", "randi", "RandomNumberGenerator", "_rng", "Time.", "hash(", "OS."]:
		t.check(src.find(w) < 0, "the dressing draws nothing by chance or the clock (%s)" % w)
	var plain := _prison(false)
	var roomy := _prison(true)
	var bad := PackedStringArray()
	for r: Dictionary in _records(plain):
		var box: AABB = r.aabb
		if str(r.place) == "rec" or box.end.x > (Prison.HALL_X1 + 1) * S:
			bad.append("%s (%s) at %s" % [r.kind, r.place, box.position])
	for mi in _mine(plain):
		for p: Vector3 in _verts(mi):
			if p.x > (Prison.HALL_X1 + 1) * S:
				bad.append("a vertex at %s" % p)
				break
	t.check(bad.is_empty(), "without the Recreation Room nothing of the room's: %s" % "; ".join(bad.slice(0, 3)))
	var keep_a: Array = []
	var keep_b: Array = []
	for r: Dictionary in _records(plain):
		if str(r.place) != "rec":
			keep_a.append(r)
	var rec_n := 0
	for r: Dictionary in _records(roomy):
		if str(r.place) != "rec":
			keep_b.append(r)
		else:
			rec_n += 1
	t.check(rec_n > 0, "with the Recreation Room, its own pieces (%d)" % rec_n)
	t.eq(str(keep_b), str(keep_a), "the hall and the bank room are drawn the same with the room as without")
	plain.free()
	roomy.free()

# --- 5 ----------------------------------------------------------------------------------------------------------------

## The overhead mesh glows exactly as much as the ceiling (its self light), the panelling not at all; no texture; nothing
## bright or orange overhead; lights out leaves both as they are.
func test_it_glows_as_the_ceiling_and_no_more(t: T) -> void:
	var lv := _prison(true)
	var view := _view(lv)
	var ceiling := float(lv.mat_ceiling.get_shader_parameter("self_light"))
	t.check(ceiling > 0.0, "the ceiling has its own light (%.2f)" % ceiling)
	var high := lv.get_node_or_null("Prison_fd_overhead") as MeshInstance3D
	var walls := lv.get_node_or_null("Prison_fd_walls") as MeshInstance3D
	t.check(high != null and walls != null, "both meshes drawn")
	if high == null or walls == null:
		lv.free()
		return
	var hm := high.material_override as ShaderMaterial
	var wm := walls.material_override as ShaderMaterial
	t.check(is_equal_approx(float(hm.get_shader_parameter("emit")), ceiling), "the overhead pieces glow as the ceiling (%.3f, ceiling %.3f)" % [float(hm.get_shader_parameter("emit")), ceiling])
	t.check(is_zero_approx(float(wm.get_shader_parameter("emit"))), "the panelling does not glow (%.3f)" % float(wm.get_shader_parameter("emit")))
	for m: ShaderMaterial in [hm, wm]:
		t.check(m.get_shader_parameter("tex") == null and (m.shader as Shader).code.find("unshaded") < 0, "a lit material with no texture (no words)")
	var colours: PackedColorArray = high.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var hot := 0
	for c: Color in colours:
		if c.get_luminance() > 0.6 or c.r - c.b > 0.15:
			hot += 1
	t.check(not colours.is_empty() and hot == 0, "nothing bright or orange overhead (%d of %d vertices)" % [hot, colours.size()])
	var before := "%s %s %s %s" % [high.visible, walls.visible, _drawn(lv), [hm.get_shader_parameter("emit"), wm.get_shader_parameter("emit")]]
	view.call("set_lights_out", true)
	var after := "%s %s %s %s" % [high.visible, walls.visible, _drawn(lv), [(high.material_override as ShaderMaterial).get_shader_parameter("emit"), (walls.material_override as ShaderMaterial).get_shader_parameter("emit")]]
	t.eq(after, before, "lights out leaves the dressing as it is")
	t.check(is_equal_approx(float(lv.mat_ceiling.get_shader_parameter("self_light")), ceiling), "and the ceiling too")
	lv.free()

# --- 6 ----------------------------------------------------------------------------------------------------------------

## At most MESH_BUDGET meshes of its own and TRI_BUDGET triangles, on either plan.
func test_it_costs_few_meshes_and_triangles(t: T) -> void:
	for rec: bool in [false, true]:
		var lv := _prison(rec)
		var tris := 0
		for mi in _mine(lv):
			tris += _tris(mi)
		var what := "rec" if rec else "plain"
		t.check(_mine(lv).size() <= MESH_BUDGET, "%s: %d meshes (budget %d)" % [what, _mine(lv).size(), MESH_BUDGET])
		t.check(tris > 0 and tris <= TRI_BUDGET, "%s: %d triangles (budget %d)" % [what, tris, TRI_BUDGET])
		t.note("%s: %d meshes, %d triangles, %d pieces" % [what, _mine(lv).size(), tris, _records(lv).size()])
		lv.free()
