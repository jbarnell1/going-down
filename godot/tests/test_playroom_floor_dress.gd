# DR4: the Playroom's ceilings dressed (client/playroom_floor_dress.gd): speakers, fittings over the strip lights, air
# grilles. Over several generated Playrooms, as the game draws them:
#   1. nothing added is solid or stands out: no collision, no light; every vertex flat under a flat ceiling, above every
#      point of a figure; everything else on the floor is drawn exactly as without this file;
#   2. it never adds light: one material, the view's lit one, which falls to 0 with the strips in the count's dark;
#   3. every strip has one fitting and nothing covers any strip's glowing body; nothing is near a ceiling star, a strip
#      or a hanging piece;
#   4. nothing near a waking toy once the screen has the dangers' records (placed by the host's own rules), and the
#      screen's dangers view keeps it so by itself;
#   5. the same seed draws the same twice; far from the lift only, some speakers have lost their grille; the Clinic and
#      the Annex are drawn as without it;
#   6. a stated budget of meshes and triangles;
#   7. every speaker is big enough to read at eye height, its grille clearly darker than its rim.
extends RefCounted

const T = preload("res://tests/t.gd")
const Playroom = preload("res://sim/playroom.gd")
const FD = preload("res://client/playroom_floor_dress.gd")
const PlayroomDress = preload("res://client/playroom_dress.gd")
const Clinic = preload("res://sim/clinic.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")

const S := 2.0
const LH := 3.2
## The strip lights as client/playroom_view.gd draws them: 1.7 by 0.04 by 0.16 m round each strip spot.
const STRIP := Vector3(1.7, 0.04, 0.16)
## The highest point of a figure the rules look at, over its floor.
const FIGURE_TOP := 2.6
## Budget: this file's own meshes on a floor (one per 24 m square per storey) and the triangles it adds in all.
const MESH_BUDGET := 36
const TRI_BUDGET := 34000
## A speaker reads at eye height at this radius and over, with its grille at least this much darker than its rim
## (luminance of the atlas colours drawn).
const SPEAKER_READS := 0.24
const GRILLE_DARKER := 0.15
## Measured here without the file's numbers: a speaker or grille is "near" a toy within this many metres.
const TOY_NEAR := 4.0

const SEEDS: Array[String] = ["dr4-a", "dr4-b", "alpha", "perf1"]
const QUICK_SEEDS: Array[String] = ["dr4-a", "perf1"]

static func _built(fp: Floor.FloorPlan) -> Level:
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

static func _mine(lv: Level) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in lv.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_pdr4"):
			out.append(c)
	return out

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

static func _records(lv: Level) -> Array:
	return lv.get_meta(&"playroom_dr4", [])

static func _view(lv: Level) -> Node3D:
	return lv.get_meta(&"playroom") as Node3D

static func _storey(p: Vector3) -> int:
	return 1 if p.y > LH + 0.3 else 0

static func _count_class(n: Node, cls: String) -> int:
	var k := 1 if n.is_class(cls) else 0
	for c in n.get_children():
		k += _count_class(c, cls)
	return k

## Every mesh on the level but this file's, by name and vertices (meshes made without a name left out by name).
static func _others(lv: Level) -> String:
	var parts: Array[String] = []
	for c in lv.get_children():
		if c is MeshInstance3D and not String(c.name).ends_with("_pdr4"):
			var n := "unnamed" if String(c.name).begins_with("@") else String(c.name)
			parts.append("%s:%s" % [n, str(_verts(c)).md5_text()])
	parts.sort()
	return "|".join(parts)

# --- 1 ----------------------------------------------------------------------------------------------------------------

## Every vertex added lies within 4 cm under the drawn ceiling of a walkway or room cell of its storey whose ceiling is
## the storey's own (never over an opening to the storey above), so far above every figure; no collision, light or
## occluder is added, the lights are the same, and every other mesh on the floor is the same vertex for vertex.
func test_nothing_added_is_solid_or_stands_out(t: T) -> void:
	var bad: Array[String] = []
	var seen := 0
	for sd: String in (QUICK_SEEDS if t.quick else SEEDS):
		var fp := Playroom.generate_playroom(sd, 4)
		var on := _built(fp)
		FD.enabled = false
		var off := _built(fp)
		FD.enabled = true
		t.check(_mine(off).is_empty() and not _mine(on).is_empty(), "%s: drawn only when on" % sd)
		for cls: String in ["CollisionObject3D", "CollisionShape3D", "Light3D", "OccluderInstance3D", "GPUParticles3D", "CPUParticles3D"]:
			t.eq(_count_class(on, cls), _count_class(off, cls), "%s: no %s added" % [sd, cls])
		t.eq(_others(on), _others(off), "%s: every other mesh of the floor is drawn as without it" % sd)
		for mi in _mine(on):
			for p: Vector3 in _verts(mi):
				seen += 1
				var l := _storey(p)
				var x := floori(p.x / S)
				var z := floori(p.z / S)
				# The ceiling over it: its storey's own over a walkway, room or landing cell; over an opening (only a strip's
				# fitting hangs there, from the upper ceiling) the upper storey's, over the lower storey's cell.
				var k := on.kind(l, x, z)
				var walk := k == "corridor" or k == "room" or k == "landing"
				if l == 1 and not walk and (k == "atriumOpen" or k == "stair"):
					walk = on.kind(0, x, z) in ["corridor", "room", "landing"]
				var ceil := l * LH + LH
				if not walk:
					bad.append("%s: a vertex over a %s cell at %s" % [sd, k, p])
				elif p.y > ceil + 0.001 or p.y < ceil - FD.DROP_MAX or p.y - l * LH < FIGURE_TOP:
					bad.append("%s: a vertex %.3f m under its ceiling at %s" % [sd, ceil - p.y, p])
		on.free()
		off.free()
	t.check(seen > 5000, "vertices checked: %d" % seen)
	t.check(bad.is_empty(), "everything added lies flat under a flat ceiling (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])

# --- 2 ----------------------------------------------------------------------------------------------------------------

## The added meshes all wear the view's one lit dressing material, the one the view drives with the strip lights: lit,
## it is at full energy; in the count's dark (and the run's blackout) its energy is 0, so nothing added gives light.
func test_it_goes_dark_with_the_strips(t: T) -> void:
	var lv := _built(Playroom.generate_playroom("dr4-a", 4))
	var v := _view(lv)
	var mat: ShaderMaterial = v.get("mat_dress")
	var other := 0
	for mi in _mine(lv):
		if mi.material_override != mat:
			other += 1
	t.check(not _mine(lv).is_empty() and other == 0, "every added mesh wears the view's lit dressing material (%d others)" % other)
	t.check((mat.shader as Shader).code.find("unshaded") < 0, "that material is lit, not a glow")
	v.call("_apply", 1.0, 0.0)
	var lit := float(mat.get_shader_parameter("energy"))
	v.call("set_count_dark", 1.0)
	v.call("_apply", 1.0, 0.0)
	var dark := float(mat.get_shader_parameter("energy"))
	v.call("set_count_dark", 0.0)
	v.call("_apply", 1.0, 1.0)
	var blackout := float(mat.get_shader_parameter("energy"))
	t.check(is_equal_approx(lit, 1.0) and is_zero_approx(dark) and is_zero_approx(blackout), "energy lit %.2f, count dark %.2f, blackout %.2f" % [lit, dark, blackout])
	lv.free()

# --- 3 ----------------------------------------------------------------------------------------------------------------

## Every strip the view drew has exactly one fitting round it; no vertex added lies inside or under any strip's glowing
## body (its box as drawn and straight under it); no speaker or grille is within 0.25 m of a ceiling star or over a
## strip, or under a hanging piece of LA6.
func test_fittings_cover_no_strip_and_pieces_keep_off_stars(t: T) -> void:
	var bad: Array[String] = []
	var pieces := 0
	for sd: String in QUICK_SEEDS:
		var lv := _built(Playroom.generate_playroom(sd, 4))
		var v := _view(lv)
		var strips: Array = v.get("strip_spots")
		var fits := 0
		for r: Dictionary in _records(lv):
			if str(r.kind) == "fitting":
				fits += 1
		t.eq(fits, strips.size(), "%s: one fitting a strip (%d strips)" % [sd, strips.size()])
		# The strips' boxes, filed by cell.
		var grid := {}
		for sp: Array in strips:
			var p: Vector3 = sp[1]
			var size := STRIP if bool(sp[2]) else Vector3(STRIP.z, STRIP.y, STRIP.x)
			var b := AABB(p - size * 0.5, size)
			var g := Vector3i(int(sp[0]), floori(p.x / S), floori(p.z / S))
			if not grid.has(g):
				grid[g] = []
			(grid[g] as Array).append(b)
		for mi in _mine(lv):
			for p: Vector3 in _verts(mi):
				for gz in range(floori(p.z / S) - 1, floori(p.z / S) + 2):
					for gx in range(floori(p.x / S) - 1, floori(p.x / S) + 2):
						for b: AABB in grid.get(Vector3i(_storey(p), gx, gz), []):
							var inside := p.x > b.position.x + 0.001 and p.x < b.end.x - 0.001 and p.z > b.position.z + 0.001 and p.z < b.end.z - 0.001
							if inside and p.y < b.end.y - 0.0005:
								bad.append("%s: a vertex inside or under a strip at %s" % [sd, p])
		var hangs: Array = []
		for r: Dictionary in lv.get_meta(&"playroom_dress", []):
			if str(r.kind) in ["hang", "bar", "bunting"]:
				hangs.append(r)
		for r: Dictionary in _records(lv):
			if str(r.kind) == "fitting":
				continue
			pieces += 1
			var b: AABB = r.aabb
			var foot := Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
			var l := int(r.level)
			for s: Vector3 in v.get("stars"):
				if absf(s.y - b.position.y) < 0.5 and foot.grow(0.25).has_point(Vector2(s.x, s.z)):
					bad.append("%s: a %s by a star at %s" % [sd, r.kind, s])
			for sp: Array in strips:
				var q: Vector3 = sp[1]
				var size := STRIP if bool(sp[2]) else Vector3(STRIP.z, STRIP.y, STRIP.x)
				if int(sp[0]) == l and Rect2(q.x - size.x * 0.5, q.z - size.z * 0.5, size.x, size.z).intersects(foot):
					bad.append("%s: a %s over a strip at %s" % [sd, r.kind, q])
			for h: Dictionary in hangs:
				var hb: AABB = h.aabb
				if int(h.level) == l and Rect2(hb.position.x, hb.position.z, hb.size.x, hb.size.z).intersects(foot):
					bad.append("%s: a %s over a hanging %s" % [sd, r.kind, h.kind])
		lv.free()
	t.check(pieces > 40, "speakers and grilles checked: %d" % pieces)
	t.check(bad.is_empty(), "nothing covers a strip, a star or a hanging piece (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])

# --- 4 ----------------------------------------------------------------------------------------------------------------

## A Playroom as the host makes it with the waking toys on: [plan, "dangers" block] (block null when none were placed).
static func _with_toys(seed: String) -> Array:
	var r := HostRules.new(false, 4, [&"playroom"], false, false, true)
	r.dangers = Dangers.resolve(["waking_toys"])
	var s := r.prepare(Run.create_run(seed, ["a", "b"], [&"playroom"]))
	for _i in 2:
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			ins.append(Run.PlayerInput.make(p.id, Move.body_at_cell(s.plan, s.plan.landing), 1.65, 0.0, 0.0, 90.0, 70.0))
		s = r.step(s, ins, 0.05).state
	return [s.plan, Dangers.block(s)]

## With the toys placed by the host's own rules, once the screen has the records no speaker or grille vertex lies
## within TOY_NEAR m of a toy on its storey or (for a toy upstairs) on the ceiling under it; every strip keeps its
## fitting; nothing else on the level changes; two screens keep the same clear.
func test_nothing_hangs_near_a_waking_toy(t: T) -> void:
	var floors := 0
	var toys := 0
	var removed := 0
	for i in (3 if t.quick else 6):
		var got := _with_toys("dr4-toy-%d" % i)
		var fp: Floor.FloorPlan = got[0]
		if fp.place != &"playroom" or not got[1] is Dictionary:
			continue
		var block: Dictionary = got[1]
		var at: Array = [[], []]
		for r: Dictionary in block.get("r", []):
			if str(r.kind) == "waking_toys":
				toys += 1
				(at[int(r.level)] as Array).append(Vector2(float(r.x), float(r.z)))
				if int(r.level) == 1:
					(at[0] as Array).append(Vector2(float(r.x), float(r.z)))
		floors += 1
		var a := _built(fp)
		var before := _records(a).size()
		var fits := 0
		for r: Dictionary in _records(a):
			fits += 1 if str(r.kind) == "fitting" else 0
		var others := _others(a)
		FD.keep_clear(a, block)
		removed += before - _records(a).size()
		var bad := PackedStringArray()
		for r: Dictionary in _records(a):
			if str(r.kind) == "fitting":
				fits -= 1
				continue
			var b: AABB = r.aabb
			for q: Vector2 in at[int(r.level)]:
				for c: Vector2 in [Vector2(b.position.x, b.position.z), Vector2(b.end.x, b.end.z), Vector2(b.position.x, b.end.z), Vector2(b.end.x, b.position.z)]:
					if c.distance_to(q) < TOY_NEAR:
						bad.append("a %s %.1f m from a toy at %s" % [r.kind, c.distance_to(q), q])
		for mi in _mine(a):
			for p: Vector3 in _verts(mi):
				for q: Vector2 in at[_storey(p)]:
					if Vector2(p.x, p.z).distance_to(q) < TOY_NEAR and _near_piece(a, p):
						bad.append("a drawn vertex %.1f m from a toy" % Vector2(p.x, p.z).distance_to(q))
		t.check(bad.is_empty(), "dr4-toy-%d: nothing hangs near a toy (%d pieces before, %d after): %s" % [i, before, _records(a).size(), "; ".join(bad.slice(0, 3))])
		t.eq(fits, 0, "dr4-toy-%d: every strip keeps its fitting" % i)
		t.eq(_others(a), others, "dr4-toy-%d: nothing else on the level changes" % i)
		var b2 := _built(fp)
		FD.keep_clear(b2, block)
		t.eq(str(_records(b2)).md5_text(), str(_records(a)).md5_text(), "dr4-toy-%d: two screens keep the same clear" % i)
		a.free()
		b2.free()
	t.check(floors >= 2 and toys >= 4, "floors with toys: %d, toys %d" % [floors, toys])
	t.check(removed > 0, "pieces near a toy were left out (%d)" % removed)

## Whether a drawn vertex belongs to a speaker or grille, not a fitting: it lies outside every strip's 1.84 by 0.26 m.
static func _near_piece(lv: Level, p: Vector3) -> bool:
	for sp: Array in _view(lv).get("strip_spots"):
		var q: Vector3 = sp[1]
		var along := absf(p.x - q.x) if bool(sp[2]) else absf(p.z - q.z)
		var across := absf(p.z - q.z) if bool(sp[2]) else absf(p.x - q.x)
		# By height, not storey: a lower strip over an opening hangs from the upper storey's ceiling.
		if absf(p.y - q.y) < 0.1 and along <= 0.921 and across <= 0.131:
			return false
	return true

## The screen's dangers view keeps the ceilings clear by itself: the first time a toy's record shows in the "dangers"
## block, the speakers by it are gone.
func test_the_dangers_view_clears_it_when_a_toy_first_shows(t: T) -> void:
	var fp := Playroom.generate_playroom("dr4-a", 4)
	var lv := _built(fp)
	var spot: Dictionary = {}
	for r: Dictionary in _records(lv):
		if str(r.kind) == "speaker":
			spot = r
			break
	t.check(not spot.is_empty(), "a speaker to set a toy under")
	if spot.is_empty():
		lv.free()
		return
	var at: Vector3 = spot.at
	var level := int(spot.level)
	var near := func() -> int:
		var n := 0
		for r: Dictionary in _records(lv):
			var c: Vector3 = r.at
			if str(r.kind) == "speaker" and int(r.level) == level and Vector2(c.x - at.x, c.z - at.z).length() < 1.0:
				n += 1
		return n
	var before: int = near.call()
	var dv: Node3D = load("res://client/dangers/dangers_view.gd").new()
	dv.setup({"plan": fp, "place": "playroom", "level": lv})
	var rec := {"id": 1, "kind": "nothing_drawn", "x": at.x, "y": level * LH, "z": at.z, "level": level, "yaw": 0.0, "state": "idle", "since": 0.0, "n": []}
	dv.update({"r": [rec]}, 0.0, null, 0.016)
	var after: int = near.call()
	t.check(before > 0 and after == 0, "speakers by the record: %d before it showed, %d after" % [before, after])
	dv.free()
	lv.free()

# --- 5 ----------------------------------------------------------------------------------------------------------------

static func _drawn(lv: Level) -> String:
	var parts: Array[String] = []
	for mi in _mine(lv):
		parts.append("%s:%s" % [mi.name, str(_verts(mi)).md5_text()])
	parts.sort()
	return "|".join(parts)

## Two builds of one floor seed (two players' screens) draw identical pieces; another floor draws others. Some speakers
## far from the lift have lost their grille, none near it.
func test_the_same_seed_draws_the_same_and_only_far_speakers_are_bare(t: T) -> void:
	var a := _built(Playroom.generate_playroom("dr4-b", 4))
	var b := _built(Playroom.generate_playroom("dr4-b", 4))
	var c := _built(Playroom.generate_playroom("dr4-a", 4))
	t.check(not _records(a).is_empty(), "dressed (%d pieces)" % _records(a).size())
	t.eq(str(_records(b)).md5_text(), str(_records(a)).md5_text(), "the same seed places the same pieces")
	t.eq(_drawn(b), _drawn(a), "the same seed draws the same vertices")
	t.check(str(_records(c)) != str(_records(a)), "another floor is dressed by its own plan")
	var bare := 0
	var whole := 0
	var near_bare := 0
	for lv: Level in [a, c]:
		for r: Dictionary in _records(lv):
			if str(r.kind) != "speaker":
				continue
			var at: Vector3 = r.at
			var corr := lv.corruption(int(r.level), floori(at.x / S), floori(at.z / S))
			if bool(r.bare):
				bare += 1
				if corr < 0.7:
					near_bare += 1
			else:
				whole += 1
	t.check(bare > 0 and whole > bare * 3 and near_bare == 0, "speakers: %d whole, %d bare (%d of them nearer the lift)" % [whole, bare, near_bare])
	a.free()
	b.free()
	c.free()

## The Clinic and the Annex are drawn exactly as without this file, and keeping clear of a danger there adds nothing.
func test_other_places_are_unchanged(t: T) -> void:
	for fp: Floor.FloorPlan in [Clinic.generate_clinic("dr4-c", 1), AnnexPlan.generate_annex("dr4-c", 3)]:
		var on := _built(fp)
		FD.enabled = false
		var off := _built(fp)
		FD.enabled = true
		t.check(_mine(on).is_empty() and not on.has_meta(&"playroom_dr4"), "%s: nothing of this file" % fp.place)
		t.eq(_others(on), _others(off), "%s: every mesh the same with this file on as off" % fp.place)
		var n := on.get_child_count()
		var rec := {"id": 1, "kind": "trapdoor", "x": 10.0, "y": 0.0, "z": 10.0, "level": 0, "yaw": 0.0, "state": "idle", "since": 0.0, "n": []}
		FD.keep_clear(on, {"r": [rec]})
		t.check(on.get_child_count() == n and not on.has_meta(&"playroom_dr4"), "%s: keeping clear of a danger adds nothing" % fp.place)
		on.free()
		off.free()

# --- 6 ----------------------------------------------------------------------------------------------------------------

## At most MESH_BUDGET meshes of its own on a floor and TRI_BUDGET triangles added in all; speakers, fittings and
## grilles all drawn.
func test_it_costs_few_meshes_and_triangles(t: T) -> void:
	for sd: String in QUICK_SEEDS:
		for depth: int in [4, 7]:
			var fp := Playroom.generate_playroom(sd, depth)
			var on := _built(fp)
			FD.enabled = false
			var off := _built(fp)
			FD.enabled = true
			var count := func(lv: Level) -> int:
				var n := 0
				for c in lv.get_children():
					if c is MeshInstance3D:
						n += _tris(c)
				return n
			var meshes := _mine(on).size()
			var added: int = count.call(on) - count.call(off)
			var kinds := {}
			for r: Dictionary in _records(on):
				kinds[str(r.kind)] = int(kinds.get(str(r.kind), 0)) + 1
			t.check(kinds.has("speaker") and kinds.has("fitting") and kinds.has("grille"), "%s/%d: all three drawn %s" % [sd, depth, kinds])
			t.check(meshes <= MESH_BUDGET, "%s/%d: %d meshes of its own (budget %d)" % [sd, depth, meshes, MESH_BUDGET])
			t.check(added > 0 and added <= TRI_BUDGET, "%s/%d: %d triangles added (budget %d)" % [sd, depth, added, TRI_BUDGET])
			t.note("%s/%d: %d meshes, %d triangles, %s" % [sd, depth, meshes, added, kinds])
			on.free()
			off.free()

# --- 7 ----------------------------------------------------------------------------------------------------------------

## Every speaker reads at eye height: measured from its drawn vertices, its rim is at least SPEAKER_READS across its half,
## and the grille inside the rim (a ring of it clear of the holes) is drawn at least GRILLE_DARKER darker than the rim.
func test_every_speaker_reads_at_eye_height(t: T) -> void:
	var img: Image = PlayroomDress.atlas().get_image()
	var lum := func(uv: Vector2) -> float:
		return img.get_pixel(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1)).get_luminance()
	var speakers := 0
	var bad: Array[String] = []
	for sd: String in QUICK_SEEDS:
		var lv := _built(Playroom.generate_playroom(sd, 4))
		var pts: Array = []
		for mi in _mine(lv):
			var arr: Array = mi.mesh.surface_get_arrays(0)
			var ps: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			for k in ps.size():
				pts.append([mi.transform * ps[k], uvs[k]])
		for r: Dictionary in _records(lv):
			if str(r.kind) != "speaker":
				continue
			speakers += 1
			var at: Vector3 = r.at
			var mine: Array = []
			var far := 0.0
			for q: Array in pts:
				var p: Vector3 = q[0]
				var d := Vector2(p.x - at.x, p.z - at.z).length()
				if d < 0.32 and absf(p.y - at.y) < 0.02:
					mine.append([d, q[1]])
					far = maxf(far, d)
			var rim := 1.0
			var grille := 1.0
			for q: Array in mine:
				var d: float = q[0]
				if d > far - 0.002:
					rim = minf(rim, lum.call(q[1]))
				elif d > 0.17 and d < far - 0.01:
					grille = minf(grille, lum.call(q[1]))
			if far < SPEAKER_READS:
				bad.append("%s: a speaker %.3f m across its half at %s" % [sd, far, at])
			elif grille > rim - GRILLE_DARKER:
				bad.append("%s: a grille %.2f against its rim %.2f at %s" % [sd, grille, rim, at])
		lv.free()
	t.check(speakers > 20, "speakers checked: %d" % speakers)
	t.check(bad.is_empty(), "every speaker reads at eye height, its grille darker than its rim (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])
