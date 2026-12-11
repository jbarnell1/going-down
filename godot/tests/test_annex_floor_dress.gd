# DR3: the Annex's second dressing (client/annex_floor_dress.gd): the wall's paint, the grids under the fittings, the
# clocks at the T-junctions and the sprinkler heads. Over several generated Annex floors, as the game draws them:
#   1. the Annex's own rule: nothing added tells one place from another. Every corridor cell gets exactly what every
#      other cell of its make gets, in the same places of its own frame (drawn vertices, not the builder's notes);
#      every panel's grid is the same; every T-junction with a plain wall has its clock and nothing else has one; the
#      wall's paint is level, the same in every column of the one wall picture;
#   2. nothing added is solid or stands out: no collision, no light; every vertex flat under a ceiling or on a wall face;
#   3. nothing lies on or near a danger's tell (the trapdoor, the grabber, the badge doors, placed by the host's own
#      rules on many seeds), and the screen's dangers view keeps it so by itself; the grids never reach past a panel;
#      every corridor cell away from the tells keeps exactly its dressing (a gap in the pattern never points at a danger);
#      every clock is the same size, big enough to read down a corridor, with a dark rim;
#   4. the same seed draws the same twice; the Clinic is drawn exactly as without this file;
#   5. a stated budget of meshes and triangles.
extends RefCounted

const T = preload("res://tests/t.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const AV = preload("res://client/annex_view.gd")
const FD = preload("res://client/annex_floor_dress.gd")
const Clinic = preload("res://sim/clinic.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const AnnexDressTest = preload("res://tests/test_annex_dress.gd")
const GrabberView = preload("res://client/dangers/grabber_view.gd")
const TrapdoorView = preload("res://client/dangers/trapdoor_view.gd")

const S := 2.0
const LH := 3.2
## The grabber's shade: half its rim's width (assets_src/blender/dangers/grabber.py SHADE_RADIUS).
const GRABBER_SHADE_R := 0.4
## A drawn wall's half thickness (client/annex_view.gd WALL_T / 2).
const WALL_HALF := 0.07
## A clock reads as a clock from down a corridor (about 4 m) at this radius and over.
const CLOCK_READS := 0.25
## Budget: this file's own meshes on a floor (one material, each storey in quarters), and triangles it adds in all.
const MESH_BUDGET := 8
const TRI_BUDGET := 30000

const SEEDS: Array[String] = ["dr3-a", "dr3-b", "dr3-c", "alpha", "beta"]
const QUICK_SEEDS: Array[String] = ["dr3-a", "beta"]

static func _built(fp: Floor.FloorPlan) -> Level:
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

static func _floors(quick: bool) -> Array[Level]:
	var out: Array[Level] = []
	var i := 0
	for sd: String in (QUICK_SEEDS if quick else SEEDS):
		out.append(_built(AnnexPlan.generate_annex(sd, 3 + i % 2)))
		i += 1
	return out

static func _free(levels: Array) -> void:
	for lv: Level in levels:
		lv.free()

static func _mine(lv: Level) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in lv.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_adr3"):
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
	return lv.get_meta(&"annex_dr3", [])

static func _view(lv: Level) -> AV:
	return lv.get_meta(&"annex") as AV

## The storey a world point of the dressing belongs to (its ceiling is the storey's, or the upper ceiling over an
## opening, which this file never dresses).
static func _storey(p: Vector3) -> int:
	return 1 if p.y > LH + 0.3 else 0

# --- 1 ----------------------------------------------------------------------------------------------------------------

## Every corridor cell's added vertices (clocks, sprinklers: this file's meshes), read in the cell's own frame under each
## of the symmetries that give its make, equal those of the first cell of the make met; nothing outside the corridors.
func test_every_corridor_cell_is_dressed_like_every_other_of_its_make(t: T) -> void:
	var problems: Array[String] = []
	var cells := 0
	var dressed := 0
	var makes := {}
	var levels := _floors(t.quick)
	for lv: Level in levels:
		var v := _view(lv)
		var by_cell := {}
		var stray := 0
		for mi in _mine(lv):
			for p: Vector3 in _verts(mi):
				var l := _storey(p)
				var hit := false
				for cz in range(floori((p.z - 0.002) / S), floori((p.z + 0.002) / S) + 1):
					for cx in range(floori((p.x - 0.002) / S), floori((p.x + 0.002) / S) + 1):
						if lv.kind(l, cx, cz) != "corridor":
							continue
						hit = true
						var key := Vector3i(l, cx, cz)
						if not by_cell.has(key):
							by_cell[key] = []
						(by_cell[key] as Array).append(p)
				if not hit:
					stray += 1
		t.check(stray == 0, "every vertex added lies in a corridor cell (%d do not)" % stray)
		var groups := {}
		for level in 2:
			for y in v.H:
				for x in v.W:
					# A corridor cupboard (furniture of the rules' with no room) makes its cell unlike others: left out, as
					# tests/test_annex_dress.gd leaves it out.
					if lv.kind(level, x, y) != "corridor" or FD.held(lv, level, Vector2i(x, y)):
						continue
					var c := Vector2i(x, y)
					var best := ""
					var syms: Array[int] = []
					for k in 8:
						var m := AnnexDressTest._make(v, level, c, k)
						if best == "" or m < best:
							best = m
							syms = [k]
						elif m == best:
							syms.append(k)
					var high := v._ceiling_y(level, x, y) > level * LH + LH
					var gkey := "%s|%s" % [best, "high" if high else ""]
					var cc := lv.cell_center(level, x, y)
					var mine: Array = by_cell.get(Vector3i(level, x, y), [])
					if not mine.is_empty():
						dressed += 1
					var lists: Array = []
					for k: int in syms:
						var out: Array[String] = []
						for p: Vector3 in mine:
							var q := AnnexDressTest._sym(k, Vector2(p.x - cc.x, p.z - cc.z))
							out.append("%d %d %d" % [roundi(q.x * 1000.0), roundi((p.y - level * LH) * 1000.0), roundi(q.y * 1000.0)])
						out.sort()
						lists.append(out)
					cells += 1
					makes[gkey] = true
					if not groups.has(gkey):
						groups[gkey] = [lists[0], "%d:%d,%d" % [level, x, y]]
						continue
					var ok := false
					for l2: Array in lists:
						if l2 == groups[gkey][0]:
							ok = true
							break
					if not ok:
						problems.append("corridor %d:%d,%d is dressed unlike %s of its make (%d vertices against %d)" % [level, x, y, groups[gkey][1], (lists[0] as Array).size(), (groups[gkey][0] as Array).size()])
	t.check(cells > 300 and dressed > 200 and makes.size() > 3, "corridor cells compared: %d (%d dressed, %d makes)" % [cells, dressed, makes.size()])
	t.check(problems.is_empty(), "every corridor cell is dressed like every other of its make (%d differ: %s)" % [problems.size(), "; ".join(problems.slice(0, 3))])
	_free(levels)

## Every panel the view drew has the same grid under it: the panels' own meshes' vertices just under each panel's bottom
## face, in the panel's frame (x along its length), are the same list for every panel of every floor.
func test_every_light_fitting_has_the_same_grid(t: T) -> void:
	var want: Array = []
	var panels := 0
	var bad: Array[String] = []
	var levels := _floors(t.quick)
	for lv: Level in levels:
		var v := _view(lv)
		# Every vertex at the grids' height, by the chunk it was drawn in.
		var pts: Array[Vector3] = []
		for c in lv.get_children():
			if c is MeshInstance3D and String(c.name).ends_with("_apanel"):
				pts.append_array(_verts(c))
		var by_spot := {}
		for p: Vector3 in pts:
			by_spot[Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))] = p
		for spot: Array in v.panel_spots:
			var pos: Vector3 = spot[1]
			var along_x: bool = spot[2]
			var y := pos.y + 0.02 - FD.PANEL_BOTTOM - FD.LOUVER_GAP
			var mine: Array[String] = []
			for p: Vector3 in pts:
				if absf(p.y - y) > 0.0005 or absf(p.x - pos.x) > 0.61 or absf(p.z - pos.z) > 0.61:
					continue
				var u := (p.x - pos.x) if along_x else (p.z - pos.z)
				var w := (p.z - pos.z) if along_x else (p.x - pos.x)
				if absf(u) > FD.PANEL_SIZE.x * 0.5 + 0.0005 or absf(w) > FD.PANEL_SIZE.y * 0.5 + 0.0005:
					bad.append("a grid vertex past its panel at %s" % p)
					continue
				mine.append("%.3f %.3f" % [u, w])
			mine.sort()
			panels += 1
			if want.is_empty():
				want = mine
			elif mine != want:
				bad.append("the panel at %s has %d grid vertices against %d" % [pos, mine.size(), want.size()])
	t.check(panels > 200 and want.size() >= 16, "panels compared: %d, each with %d grid vertices" % [panels, want.size()])
	t.check(bad.is_empty(), "every fitting has the same grid, inside its panel (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])
	_free(levels)

## A clock on the plain wall of every T-junction (none where furniture stands against it), and on no other cell.
func test_every_t_junction_has_its_clock_and_nothing_else_has_one(t: T) -> void:
	var ts := 0
	var clocks := 0
	var bad: Array[String] = []
	var levels := _floors(t.quick)
	for lv: Level in levels:
		var v := _view(lv)
		var at := {}
		for r: Dictionary in _records(lv):
			if str(r.kind) == "clock":
				at[Vector3i(int(r.level), (r.cell as Vector2i).x, (r.cell as Vector2i).y)] = r
				clocks += 1
		for level in 2:
			for y in v.H:
				for x in v.W:
					var key := Vector3i(level, x, y)
					var t_wall := false
					if lv.kind(level, x, y) == "corridor" and v.exits(level, x, y).size() == 3:
						for d: Vector2i in AV.DIRS:
							if not v.exits(level, x, y).has(d) and v.edge_kind(level, x, y, d) == "wall":
								t_wall = true
					if t_wall:
						ts += 1
						if not at.has(key) and not FD.held(lv, level, Vector2i(x, y)):
							bad.append("the T at %s has no clock" % key)
					elif at.has(key):
						bad.append("a clock off a T at %s" % key)
		# Every clock (what stands on a wall, under 2.6 m) is the clock's picture; everything else one plain spot.
		var rect: Rect2 = AV.atlas_uv(AV.ATLAS["clock"])
		for mi in _mine(lv):
			var arr: Array = mi.mesh.surface_get_arrays(0)
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var ps: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in ps.size():
				var clock := ps[i].y - _storey(ps[i]) * LH < 2.6
				# A clock's vertex is its face (the rooms' clock picture) or its rim (the plain spot, dark).
				var rim := uvs[i].distance_to(FD.WHITE_UV) < 0.0001 and (arr[Mesh.ARRAY_COLOR][i] as Color).get_luminance() < 0.15
				if clock and not rect.grow(0.0001).has_point(uvs[i]) and not rim:
					bad.append("a clock vertex off the clock's picture (%s)" % uvs[i])
					break
				if not clock and uvs[i].distance_to(FD.WHITE_UV) > 0.0001:
					bad.append("a sprinkler vertex off its plain spot (%s)" % uvs[i])
					break
	t.check(ts > 10 and clocks > 10, "T-junctions %d, clocks %d" % [ts, clocks])
	t.check(bad.is_empty(), "every T has its clock, nothing else has one (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])
	_free(levels)

## The wall's paint: one picture for every Annex wall, mapped by height alone (client/level.gd _wall_face: v = 1 - y /
## LH); in it the rail and the lower paint are the same in every column (each pixel differs from its row's mean only by
## grain), the rail stands out from the paint above and below it, and the lower paint is darker than the wallpaper.
func test_the_wall_paint_is_level_and_the_same_on_every_wall(t: T) -> void:
	var img := AV.wall_tex().get_image()
	img.clear_mipmaps()
	var rows := img.get_height()
	var cols := img.get_width()
	var mean := func(y: int) -> float:
		var s := 0.0
		for x in cols:
			s += img.get_pixel(x, y).get_luminance()
		return s / cols
	var worst := 0.0
	var r0 := FD.row_at(FD.RAIL_TOP, rows)
	for y in range(r0, FD.LOWER_TO_ROW + 1):
		var m: float = mean.call(y)
		for x in cols:
			worst = maxf(worst, absf(img.get_pixel(x, y).get_luminance() - m))
	t.check(worst < 0.03, "the rail and the lower paint are the same in every column (worst %.3f off its row)" % worst)
	var above: float = mean.call(r0 - 3)
	var rail: float = mean.call(r0 + 1)
	var below: float = mean.call(r0 + FD.RAIL_ROWS + 3)
	t.check(rail < below - 0.08 and rail < above - 0.08, "the rail stands out (%.2f, paint %.2f above, %.2f below)" % [rail, above, below])
	t.check(below < above - 0.05 and below > 0.45, "the lower paint is darker than the wallpaper, not dark (%.2f against %.2f)" % [below, above])
	var lv := _built(AnnexPlan.generate_annex("dr3-a", 3))
	var v := _view(lv)
	t.check(v.mat_wall.get_shader_parameter("albedo_tex") == AV.wall_tex(), "the Annex's walls wear it")
	FD.enabled = false
	var plain := AV.wall_tex().get_image()
	FD.enabled = true
	plain.clear_mipmaps()
	t.check(absf(plain.get_pixel(3, r0 + 1).get_luminance() - rail) > 0.08, "without this file the wall is as it was")
	lv.free()

# --- 2 ----------------------------------------------------------------------------------------------------------------

static func _count_class(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for k in n.get_children():
		c += _count_class(k, cls)
	return c

static func _lights(lv: Level) -> Array[String]:
	var out: Array[String] = []
	for c in lv.get_children():
		if c is Light3D:
			out.append("%s %s %.3f" % [c.get_class(), str((c as Light3D).position), (c as Light3D).light_energy])
	out.sort()
	return out

## Nothing to walk into, climb or hide behind: no collision and no light added; every vertex of the clocks within 2 cm
## of a wall's face, between 1.7 and 2.3 m up (over the notes' band, 1.33 to 1.65 m); every sprinkler vertex within
## SPRINKLER_DROP under its ceiling; every grid vertex 4 cm under its ceiling at most.
func test_nothing_added_is_solid_or_stands_out(t: T) -> void:
	var bad: Array[String] = []
	var seen := 0
	for sd: String in ["dr3-a", "gamma"]:
		var fp := AnnexPlan.generate_annex(sd, 3)
		var on := _built(fp)
		FD.enabled = false
		var off := _built(fp)
		FD.enabled = true
		t.check(_mine(off).is_empty() and not _mine(on).is_empty(), "%s: drawn only when on" % sd)
		for cls: String in ["CollisionObject3D", "CollisionShape3D", "Light3D", "OccluderInstance3D"]:
			t.eq(_count_class(on, cls), _count_class(off, cls), "%s: no %s added" % [sd, cls])
		t.check(_lights(on) == _lights(off), "%s: the same lights" % sd)
		# Level.update_lights reads every registered material's "energy" back each frame: none may be unset.
		var unset := 0
		for pe: Dictionary in on.panels:
			if (pe.mat as ShaderMaterial).get_shader_parameter("energy") == null:
				unset += 1
		t.check(unset == 0, "%s: every material the lights drive has its energy set (%d unset)" % [sd, unset])
		on.update_lights(0.016, Vector3.ZERO)
		var v := _view(on)
		for mi in _mine(on):
			for p: Vector3 in _verts(mi):
				seen += 1
				var l := _storey(p)
				var h := p.y - l * LH
				var clock := h < 2.6
				if clock:
					var off_wall := minf(absf(p.x - roundf(p.x / S) * S), absf(p.z - roundf(p.z / S) * S))
					if off_wall > FD.FACE + 0.02 or h < 1.7 or h > 2.3:
						bad.append("a clock vertex %.3f m off a wall line, %.2f m up" % [off_wall, h])
				else:
					var ceil := v._ceiling_y(l, floori(p.x / S), floori(p.z / S)) + 0.02 - l * LH
					if h > ceil + 0.001 or h < ceil - FD.SPRINKLER_DROP - 0.001:
						bad.append("a sprinkler vertex %.3f m under its ceiling" % (ceil - h))
		for r: Dictionary in _records(on):
			if str(r.kind) == "louver":
				var b: AABB = r.aabb
				var l := int(r.level)
				if b.position.y < l * LH + LH - 0.04 or b.size.y > 0.001:
					bad.append("a grid %.3f m under its ceiling" % (l * LH + LH - b.position.y))
		on.free()
		off.free()
	t.check(seen > 1000, "vertices checked: %d" % seen)
	t.check(bad.is_empty(), "everything added is flat on a wall or under a ceiling (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])

# --- 3 ----------------------------------------------------------------------------------------------------------------

## An Annex floor as the host makes it with the trapdoor, the grabber and the badge doors on: [plan, "dangers" block]
## (block null when the floor placed none).
static func _with_dangers(seed: String, depth: int) -> Array:
	var r := HostRules.new(false, depth, [&"annex"], false, false, true)
	r.dangers = Dangers.resolve(["trapdoor", "grabber", "badge_doors"])
	var s := r.prepare(Run.create_run(seed, ["a", "b"], [&"annex"]))
	for _i in 2:
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			ins.append(Run.PlayerInput.make(p.id, Move.body_at_cell(s.plan, s.plan.landing), 1.65, 0.0, 0.0, 90.0, 70.0))
		s = r.step(s, ins, 0.05).state
	return [s.plan, Dangers.block(s)]

## Where each danger shows itself, measured here without the dressing's numbers, per storey: the trapdoor's 2 m cell
## inside its walls (past the wall is another place), and on the storey below its underside, the middle ceiling tile of
## the cell (client/dangers/trapdoor_view.gd annex_ceiling_tile) and a hand; the grabber's rose and its shade at the full
## swing toward a target, and a hand (its pool of light is on the floor, where nothing of this file is); a badge door's
## frame, reader, notice and lamp on both faces (the doorway's middle, the door's half width and 0.9 m along the wall,
## 0.4 m either side of it).
static func _tells(lv: Level, block: Dictionary) -> Array:
	var out: Array = [[], []]
	for r: Dictionary in block.get("r", []):
		var level := int(r.level)
		var at := Vector2(float(r.x), float(r.z))
		var box: Rect2
		match str(r.kind):
			"badge_doors":
				var yaw := float(r.yaw)
				var along := Vector2(cos(yaw), -sin(yaw)).abs()
				var half := along * (Level.DOOR_W * 0.5 + 0.9) + Vector2(along.y, along.x) * 0.4
				box = Rect2(at - half, half * 2.0)
			"grabber":
				var reach := GrabberView.SWING + GRABBER_SHADE_R + 0.1
				box = Rect2(at - Vector2(reach, reach), Vector2(reach, reach) * 2.0)
			_:
				var inside := S * 0.5 - WALL_HALF
				box = Rect2(at - Vector2(inside, inside), Vector2(inside, inside) * 2.0)
		(out[level] as Array).append([str(r.kind), box])
		if level == 1 and str(r.kind) == "trapdoor":
			var tile := TrapdoorView.annex_ceiling_tile(S)
			var half := tile.y * 0.5 + 0.15
			var mid := at + Vector2(tile.x, tile.x)
			(out[0] as Array).append(["trapdoor (underside)", Rect2(mid - Vector2(half, half), Vector2(half, half) * 2.0)])
	return out

## On many seeds, with the floor's dangers placed by the host's own rules, once the screen has the dangers' records no
## clock or sprinkler vertex lies on a danger's tell; two screens keep the same clear; every grid stays inside its
## panel (it is part of a fitting already there). The kinds met include all three.
func test_nothing_lies_on_or_near_a_danger(t: T) -> void:
	var kinds := {}
	var floors := 0
	var removed := 0
	var kept_cells := 0
	var changed: Array[String] = []
	for j in (12 if t.quick else 32):
		var i := j / 2
		var got := _with_dangers("dr3-dg-%d" % i, 1 + 2 * (j % 2))
		var fp: Floor.FloorPlan = got[0]
		if fp.place != &"annex" or not got[1] is Dictionary:
			continue
		var block: Dictionary = got[1]
		floors += 1
		for r: Dictionary in block.get("r", []):
			kinds[str(r.kind)] = true
		var a := _built(fp)
		var before := _records(a).size()
		var others := a.get_child_count() - _mine(a).size()
		FD.keep_clear(a, block)
		removed += before - _records(a).size()
		var tells := _tells(a, block)
		var bad := PackedStringArray()
		for mi in _mine(a):
			for p: Vector3 in _verts(mi):
				for z: Array in tells[_storey(p)]:
					if (z[1] as Rect2).has_point(Vector2(p.x, p.z)):
						bad.append("a %s vertex on the %s at %s" % [mi.name, z[0], p])
		t.check(bad.is_empty(), "the Annex dr3-dg-%d: nothing on a danger (%d before, %d after): %s" % [i, before, _records(a).size(), "; ".join(bad.slice(0, 3))])
		t.eq(a.get_child_count() - _mine(a).size(), others, "dr3-dg-%d: nothing else on the level changes" % i)
		var louvers := 0
		for r: Dictionary in _records(a):
			if str(r.kind) == "louver":
				louvers += 1
		t.eq(louvers, _view(a).panel_spots.size(), "dr3-dg-%d: every fitting keeps its grid" % i)
		var b := _built(fp)
		FD.keep_clear(b, block)
		t.eq(str(_records(b)).md5_text(), str(_records(a)).md5_text(), "dr3-dg-%d: two screens keep the same clear" % i)
		# Away from the tells nothing is taken: every corridor cell whose square meets no tell is dressed exactly as on the
		# same floor before any danger showed (which test 1 proves is dressed like every other cell of its make).
		var plain := _built(fp)
		var got_a := _by_cell(a)
		var got_p := _by_cell(plain)
		var v := _view(a)
		for level in 2:
			for y in v.H:
				for x in v.W:
					if a.kind(level, x, y) != "corridor":
						continue
					var sq := Rect2(x * S, y * S, S, S)
					var near := false
					for z: Array in tells[level]:
						if (z[1] as Rect2).intersects(sq):
							near = true
					if near:
						continue
					kept_cells += 1
					var key := Vector3i(level, x, y)
					if got_a.get(key, []) != got_p.get(key, []):
						changed.append("dr3-dg-%d: corridor %s, away from every tell, lost %d of %d vertices" % [i, key, (got_p.get(key, []) as Array).size() - (got_a.get(key, []) as Array).size(), (got_p.get(key, []) as Array).size()])
		a.free()
		b.free()
		plain.free()
	t.check(floors >= 3 and kinds.has("trapdoor") and kinds.has("grabber") and kinds.has("badge_doors"), "floors with dangers: %d, kinds %s" % [floors, kinds.keys()])
	# With each zone the size of what its danger shows, the host's placements rarely put a danger by a clock or a
	# sprinkler at all; test_each_kind_clears_what_stands_on_its_tell proves the clearing itself, kind by kind.
	t.note("pieces left out by the placed dangers: %d" % removed)
	t.check(kept_cells > 300, "corridor cells away from the tells compared: %d" % kept_cells)
	t.check(changed.is_empty(), "every corridor cell away from the tells keeps its dressing (%d lost some: %s)" % [changed.size(), "; ".join(changed.slice(0, 3))])

## Each kind of danger the Annex has, set down on a sprinkler and on a clock, has that piece cleared when its record first
## shows (so the clearing works for every kind, whatever the host's placements happened to meet); every corridor cell
## whose square meets none of its tell (_tells) keeps exactly its dressing, so no gap reaches past the tell; and a
## trapdoor on the storey above a sprinkler or a clock leaves it where it is.
func test_each_kind_clears_what_stands_on_its_tell(t: T) -> void:
	var fp := AnnexPlan.generate_annex("dr3-a", 3)
	var spots: Array[Dictionary] = []
	var lv0 := _built(fp)
	for want: String in ["sprinkler", "clock"]:
		for r: Dictionary in _records(lv0):
			if str(r.kind) == want:
				spots.append(r)
				break
	lv0.free()
	t.check(spots.size() == 2, "a sprinkler and a clock to stand dangers on")
	for kind: String in ["trapdoor", "grabber", "badge_doors"]:
		for spot: Dictionary in spots:
			var lv := _built(fp)
			var at: Vector3 = spot.at
			var level := int(spot.level)
			var near := func() -> int:
				var n := 0
				for mi in _mine(lv):
					for p: Vector3 in _verts(mi):
						if _storey(p) == level and Vector2(p.x - at.x, p.z - at.z).length() < 0.3:
							n += 1
				return n
			var before: int = near.call()
			var rec := {"id": 1, "kind": kind, "x": at.x, "y": level * LH, "z": at.z, "level": level, "yaw": 0.0, "state": "idle", "since": 0.0, "n": [0, 0, 1, 0, 0.0, 0.0, 1.0, 0.0]}
			FD.keep_clear(lv, {"r": [rec]})
			var after: int = near.call()
			t.check(before > 0 and after == 0, "a %s on a %s: %d vertices by it before, %d after" % [kind, spot.kind, before, after])
			var plain := _built(fp)
			var got_a := _by_cell(lv)
			var got_p := _by_cell(plain)
			var tells := _tells(lv, {"r": [rec]})
			var lost: Array[String] = []
			for key: Vector3i in got_p:
				var sq := Rect2(key.y * S, key.z * S, S, S)
				var hit := false
				for z: Array in tells[key.x]:
					if (z[1] as Rect2).intersects(sq):
						hit = true
				if not hit and got_a.get(key, []) != got_p[key]:
					lost.append(str(key))
			t.check(lost.is_empty(), "a %s on a %s: nothing taken from a cell away from its tell (%s)" % [kind, spot.kind, ", ".join(lost)])
			plain.free()
			lv.free()
	# A trapdoor overhead: its underside is one ceiling tile in the middle of the cell below; the clocks and sprinklers of
	# the storey below stay.
	for spot: Dictionary in spots:
		if int(spot.level) != 0:
			continue
		var lv := _built(fp)
		var at: Vector3 = spot.at
		var below := func() -> String:
			var out := {}
			var cells := _by_cell(lv)
			for key: Vector3i in cells:
				if key.x == 0:
					out[key] = cells[key]
			return str(out)
		var before: String = below.call()
		var rec := {"id": 1, "kind": "trapdoor", "x": at.x, "y": LH, "z": at.z, "level": 1, "yaw": 0.0, "state": "idle", "since": 0.0, "n": []}
		FD.keep_clear(lv, {"r": [rec]})
		t.check(below.call() == before, "a trapdoor over a %s on the storey below leaves that storey's pieces as they were" % spot.kind)
		lv.free()

## This file's vertices by the corridor cell they lie in (a vertex on a cell's edge counts for both), each list sorted.
static func _by_cell(lv: Level) -> Dictionary:
	var out := {}
	for mi in _mine(lv):
		for p: Vector3 in _verts(mi):
			var l := _storey(p)
			for cz in range(floori((p.z - 0.002) / S), floori((p.z + 0.002) / S) + 1):
				for cx in range(floori((p.x - 0.002) / S), floori((p.x + 0.002) / S) + 1):
					var key := Vector3i(l, cx, cz)
					if not out.has(key):
						out[key] = []
					(out[key] as Array).append("%d %d %d" % [roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0)])
	for key: Vector3i in out:
		(out[key] as Array).sort()
	return out

## Every clock reads as a clock from down a corridor: the same size everywhere, at least CLOCK_READS across its half
## (measured from its drawn vertices), the rooms' clock picture on its face, and a dark rim round its edge.
func test_every_clock_reads_down_a_corridor(t: T) -> void:
	var lv := _built(AnnexPlan.generate_annex("dr3-a", 3))
	var clocks := 0
	var radii := {}
	var bad: Array[String] = []
	var rect: Rect2 = AV.atlas_uv(AV.ATLAS["clock"])
	for r: Dictionary in _records(lv):
		if str(r.kind) != "clock":
			continue
		clocks += 1
		var at: Vector3 = r.at
		var far := 0.0
		var pts: Array = []
		for mi in _mine(lv):
			var arr: Array = mi.mesh.surface_get_arrays(0)
			var ps: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for k in ps.size():
				var p := mi.transform * ps[k]
				if p.distance_to(at) < 0.4:
					pts.append([p.distance_to(at), arr[Mesh.ARRAY_COLOR][k], arr[Mesh.ARRAY_TEX_UV][k]])
					far = maxf(far, p.distance_to(at))
		radii[snappedf(far, 0.001)] = true
		var face := 0
		for q: Array in pts:
			if float(q[0]) > far - 0.005 and (q[1] as Color).get_luminance() > 0.15:
				bad.append("a clock's edge is not dark at %s (%s)" % [at, q[1]])
				break
			if rect.grow(0.0001).has_point(q[2]):
				face += 1
		if face == 0:
			bad.append("a clock with no face at %s" % at)
	t.check(clocks > 5, "clocks checked: %d" % clocks)
	t.check(radii.size() == 1, "every clock is the same size (%s)" % str(radii.keys()))
	var rr: float = radii.keys()[0] if radii.size() > 0 else 0.0
	t.check(rr >= CLOCK_READS and rr <= 0.3, "a clock is %.3f m across its half (at least %.2f, so it reads at 4 m)" % [rr, CLOCK_READS])
	t.check(bad.is_empty(), "every clock has its face and a dark rim (%d: %s)" % [bad.size(), "; ".join(bad.slice(0, 3))])
	lv.free()

## The screen's dangers view keeps the dressing clear by itself: the first time a record shows in the "dangers" block
## the clocks and sprinklers by it are gone (here a record of a kind with no view, set down on a sprinkler).
func test_the_dangers_view_clears_it_when_a_record_first_shows(t: T) -> void:
	var fp := AnnexPlan.generate_annex("dr3-a", 3)
	var lv := _built(fp)
	var spot: Dictionary = {}
	for r: Dictionary in _records(lv):
		if str(r.kind) == "sprinkler":
			spot = r
			break
	t.check(not spot.is_empty(), "a sprinkler to stand a record on")
	if spot.is_empty():
		lv.free()
		return
	var at: Vector3 = spot.at
	var level := int(spot.level)
	var near := func() -> int:
		var n := 0
		for mi in _mine(lv):
			for p: Vector3 in _verts(mi):
				if _storey(p) == level and Vector2(p.x - at.x, p.z - at.z).length() < 0.8:
					n += 1
		return n
	var before: int = near.call()
	var dv: Node3D = load("res://client/dangers/dangers_view.gd").new()
	dv.setup({"plan": fp, "place": "annex", "level": lv})
	var rec := {"id": 1, "kind": "nothing_drawn", "x": at.x, "y": level * LH, "z": at.z, "level": level, "yaw": 0.0, "state": "idle", "since": 0.0, "n": []}
	dv.update({"r": [rec]}, 0.0, null, 0.016)
	var after: int = near.call()
	t.check(before > 0 and after == 0, "vertices by the record: %d before it showed, %d after" % [before, after])
	dv.free()
	lv.free()

# --- 4 ----------------------------------------------------------------------------------------------------------------

static func _drawn(lv: Level) -> String:
	var parts: Array[String] = []
	for c in lv.get_children():
		if c is MeshInstance3D and ((c as MeshInstance3D).name.ends_with("_adr3") or (c as MeshInstance3D).name.ends_with("_apanel")):
			parts.append("%s:%s" % [c.name, str(_verts(c)).md5_text()])
	parts.sort()
	return "|".join(parts)

## Two builds of one floor seed (two players' screens) draw identical pieces; another floor draws others.
func test_the_same_seed_draws_the_same(t: T) -> void:
	var fp := AnnexPlan.generate_annex("dr3-a", 3)
	var a := _built(fp)
	var b := _built(AnnexPlan.generate_annex("dr3-a", 3))
	var c := _built(AnnexPlan.generate_annex("dr3-b", 3))
	t.check(not _records(a).is_empty(), "dressed (%d pieces)" % _records(a).size())
	t.eq(str(_records(b)).md5_text(), str(_records(a)).md5_text(), "the same seed places the same pieces")
	t.eq(_drawn(b), _drawn(a), "the same seed draws the same vertices")
	t.check(str(_records(c)) != str(_records(a)), "another floor is dressed by its own plan")
	a.free()
	b.free()
	c.free()

## The Clinic (and a plan with no place) is drawn exactly as without this file: the same meshes, vertex for vertex.
func test_the_clinic_is_unchanged(t: T) -> void:
	for d: int in [1, 2]:
		var fp := Clinic.generate_clinic("dr3-c", d)
		var on := _built(fp)
		FD.enabled = false
		var off := _built(fp)
		FD.enabled = true
		var sig := func(lv: Level) -> String:
			var parts: Array[String] = []
			for c in lv.get_children():
				if c is MeshInstance3D:
					# A mesh made without a name has an engine-made one that differs from build to build.
					var n := "unnamed" if String(c.name).begins_with("@") else String(c.name)
					parts.append("%s:%s" % [n, str(_verts(c)).md5_text()])
			parts.sort()
			return "|".join(parts)
		t.check(_mine(on).is_empty() and not on.has_meta(&"annex_dr3"), "the Clinic %d: nothing of this file" % d)
		var son: String = sig.call(on)
		var soff: String = sig.call(off)
		var diff: Array[String] = []
		var offs := soff.split("|")
		for part in son.split("|"):
			if not offs.has(part):
				diff.append(part.get_slice(":", 0))
		t.check(son == soff, "the Clinic %d: every mesh the same with this file on as off (differ: %s)" % [d, ", ".join(diff.slice(0, 6))])
		# The screen's dangers view asks this file to keep clear on every floor: on the Clinic it does nothing.
		var n := on.get_child_count()
		var rec := {"id": 1, "kind": "trapdoor", "x": 10.0, "y": 0.0, "z": 10.0, "level": 0, "yaw": 0.0, "state": "idle", "since": 0.0, "n": []}
		FD.keep_clear(on, {"r": [rec]})
		t.check(on.get_child_count() == n and not on.has_meta(&"annex_dr3"), "the Clinic %d: keeping clear of a danger, this file adds nothing" % d)
		on.free()
		off.free()

# --- 5 ----------------------------------------------------------------------------------------------------------------

## At most MESH_BUDGET meshes of its own a floor, and TRI_BUDGET triangles in all (its own and the grids).
func test_it_costs_few_meshes_and_triangles(t: T) -> void:
	for sd: String in ["dr3-a", "beta"]:
		for depth: int in [3, 6]:
			var fp := AnnexPlan.generate_annex(sd, depth)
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
			t.check(meshes <= MESH_BUDGET, "%s/%d: %d meshes of its own (budget %d)" % [sd, depth, meshes, MESH_BUDGET])
			t.check(added > 0 and added <= TRI_BUDGET, "%s/%d: %d triangles added (budget %d)" % [sd, depth, added, TRI_BUDGET])
			t.note("%s/%d: %d meshes, %d triangles" % [sd, depth, meshes, added])
			on.free()
			off.free()
