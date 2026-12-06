extends RefCounted
## T14: the Clinic's flush dressing (client/clinic_floor_dress.gd), looks only. The same floor seed draws the same
## pieces on every screen; every piece is a flat sheet on the floor (under the crew's marks) or flush in the ceiling,
## with no light, no shadow and nothing under it; nothing lies on furniture, a hide or a findable or the floor in front
## of one, in a doorway or on a stair; no line the plan's sight check lets through, and no view out of a hide, passes
## through a piece; far from the lift the floor differs from near it; the meshes stay few; and nothing else on the floor,
## and nothing on any other place, changes.

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Clinic = preload("res://sim/clinic.gd")
const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const Station = preload("res://sim/station.gd")
const PrisonView = preload("res://client/prison_view.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Flush = preload("res://client/clinic_floor_dress.gd")
const CD = preload("res://tests/test_clinic_dress.gd")
const Dress = preload("res://client/clinic_dress.gd")
const EyeHeight = preload("res://client/eye_height.gd")
const ANNEX_VIEW = preload("res://client/annex_view.gd")

const S := 2.0
const LH := 3.2

static func _built(fp: Variant) -> Level:
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

## The Clinic floors checked: [name, plan, level] (floors 1 and 2 are the Clinic's).
static func _floors(quick: bool) -> Array:
	var out: Array = []
	for i in (2 if quick else 6):
		for depth: int in [1, 2]:
			var fp := Clinic.generate_clinic("t14-%d" % i, depth)
			out.append(["the Clinic t14-%d/%d" % [i, depth], fp, _built(fp)])
	# A floor with corridors two cells wide (seen drawn as a ladder of lines before they were handled).
	var wide := Clinic.generate_clinic("t14", 2)
	out.append(["the Clinic t14/2", wide, _built(wide)])
	return out

static func _free(floors: Array) -> void:
	for f: Array in floors:
		(f[2] as Node).free()

static func records(lv: Level) -> Array:
	return lv.get_meta(&"floor_dressing", [])

static func _flush_meshes(lv: Level) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in lv.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_lflush"):
			out.append(c)
	return out

## Two builds of one floor seed (what two players' screens do) draw identical pieces; another seed draws others.
func test_the_same_floor_seed_draws_the_same_floor_dressing(t: T) -> void:
	for sd: String in ["t14-same", "alpha"]:
		var a := _built(Clinic.generate_clinic(sd, 2))
		var b := _built(Clinic.generate_clinic(sd, 2))
		var hs: Array[PackedStringArray] = [PackedStringArray(), PackedStringArray()]
		for i in 2:
			var lv: Level = a if i == 0 else b
			for mi in _flush_meshes(lv):
				var arr := mi.mesh.surface_get_arrays(0)
				hs[i].append("%s:%s:%s" % [mi.name, str(arr[Mesh.ARRAY_VERTEX]).md5_text(), str(arr[Mesh.ARRAY_COLOR]).md5_text()])
			hs[i].append(str(records(lv)).md5_text())
		t.check(hs[0].size() > 3 and hs[0] == hs[1], "the Clinic %s: two builds draw identical floor dressing (%d meshes)" % [sd, hs[0].size() - 1])
		var other := _built(Clinic.generate_clinic(sd + "-other", 2))
		t.check(str(records(other)) != str(records(a)), "the Clinic %s: another seed dresses differently" % sd)
		a.free()
		b.free()
		other.free()

## Every vertex of every piece lies within FLOOR_TOP over its storey's floor (under the crew's marks at 2.5 cm) or within
## CEIL_DROP under its ceiling; so does every record.
func test_every_piece_is_flat_on_the_floor_or_flush_in_the_ceiling(t: T) -> void:
	var floors := _floors(t.quick)
	for f: Array in floors:
		var lv: Level = f[2]
		var bad := PackedStringArray()
		var verts := 0
		for mi in _flush_meshes(lv):
			for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				verts += 1
				var p := mi.transform * v
				var level := 1 if p.y >= LH - 0.0005 else 0
				var h := p.y - level * LH
				if not ((h >= 0.0 and h <= Flush.FLOOR_TOP) or (h >= LH - 0.001 - Flush.CEIL_DROP and h <= LH)):
					bad.append("%s vertex at %.3f m over its floor" % [mi.name, h])
		for r: Dictionary in records(lv):
			var box: AABB = r.aabb
			var h0 := box.position.y - int(r.level) * LH
			var h1 := box.end.y - int(r.level) * LH
			if not ((h0 >= 0.0 and h1 <= Flush.FLOOR_TOP) or (h0 >= LH - 0.001 - Flush.CEIL_DROP and h1 <= LH)):
				bad.append("%s at %.3f..%.3f m" % [r.kind, h0, h1])
		t.check(verts > 500, "%s: vertices checked (%d)" % [f[0], verts])
		t.check(bad.is_empty(), "%s: %d pieces stand off the floor or hang under the ceiling: %s" % [f[0], bad.size(), "; ".join(bad.slice(0, 4))])
	_free(floors)

## No piece lies on the rules' furniture, a hide's or a findable's front, a doorway's opening (a step either side),
## a stair, or outside the walkable floor.
func test_nothing_lies_on_furniture_a_hide_a_findable_a_doorway_or_a_stair(t: T) -> void:
	var floors := _floors(t.quick)
	for f: Array in floors:
		var lv: Level = f[2]
		var keep: Array = [[], []]
		var named: Array = [[], []]
		var by_id := {}
		for pc in lv.pieces:
			by_id[pc.id] = pc
		for d: Dictionary in lv.furniture_drawn:
			var pc: Variant = by_id.get(d.piece)
			if pc == null:
				continue
			var level := int(pc.level)
			var rect: Rect2 = d.rect
			(keep[level] as Array).append(rect)
			(named[level] as Array).append("%s %d" % [pc.kind, pc.id])
			if int(pc.hide) < 0 and not bool(pc.searchable):
				continue
			var fr: Rect2
			if int(pc.hide) >= 0:
				var h: Variant = lv.hides[int(pc.hide)]
				var xf := ANNEX_VIEW.hide_xf(h)
				var hh := ANNEX_VIEW.hide_half(h.kind)
				var zf := (xf.affine_inverse() * Vector3(h.front.x / 100.0, level * LH, h.front.y / 100.0)).z - CD.BODY
				var a := xf * Vector3(-hh.x, 0, zf)
				var b := xf * Vector3(hh.x, 0, -hh.y)
				fr = Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(b.x - a.x), absf(b.z - a.z)))
			else:
				var fv := Vector2i(Floor.dir_dx(pc.facing), Floor.dir_dy(pc.facing))
				if fv.x > 0: fr = Rect2(rect.end.x, rect.position.y, 0.7, rect.size.y)
				elif fv.x < 0: fr = Rect2(rect.position.x - 0.7, rect.position.y, 0.7, rect.size.y)
				elif fv.y > 0: fr = Rect2(rect.position.x, rect.end.y, rect.size.x, 0.7)
				else: fr = Rect2(rect.position.x, rect.position.y - 0.7, rect.size.x, 0.7)
			(keep[level] as Array).append(fr)
			(named[level] as Array).append("the front of %s %d" % [pc.kind, pc.id])
		for d: Dictionary in lv.plan.doors:
			var level := int(d.level)
			var a := lv.cell_center(level, int(d.ax), int(d.ay))
			var b := lv.cell_center(level, int(d.bx), int(d.by))
			var m := (a + b) * 0.5
			var across := Vector3(absf(b.z - a.z), 0, absf(b.x - a.x)).normalized()
			var thru := (b - a).normalized().abs()
			var lo := m - across * (Level.DOOR_W * 0.5) - thru * 0.5
			var sz := across * Level.DOOR_W + thru * 1.0
			(keep[level] as Array).append(Rect2(lo.x, lo.z, sz.x, sz.z))
			(named[level] as Array).append("the doorway at %s" % m)
		var bad := PackedStringArray()
		var tested := 0
		for r: Dictionary in records(lv):
			var level := int(r.level)
			var box: AABB = r.aabb
			var fr := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			for corner: Vector2 in [fr.position, fr.end, Vector2(fr.position.x, fr.end.y), Vector2(fr.end.x, fr.position.y)]:
				var k := lv.kind(level, floori(corner.x / S), floori(corner.y / S))
				if k != "corridor" and k != "room" and k != "landing":
					bad.append("%s reaches a %s cell at %s" % [r.kind, k, corner])
					break
			for i in (keep[level] as Array).size():
				tested += 1
				if (keep[level][i] as Rect2).intersects(fr):
					bad.append("%s meets %s" % [r.kind, named[level][i]])
		t.check(tested > 2000, "%s: pieces tried against furniture, hides, findables and doorways (%d)" % [f[0], tested])
		t.check(bad.is_empty(), "%s: %d: %s" % [f[0], bad.size(), "; ".join(bad.slice(0, 5))])
	_free(floors)

## A spread of lines the plan's sight check lets through (standing and creeping eyes to every point of a figure, on a
## storey and between them), and the view out of every hide to the spots round it: no piece in the way.
func test_no_line_the_plan_sees_and_no_view_out_of_a_hide_passes_through_a_piece(t: T) -> void:
	var floors := _floors(t.quick)
	for f: Array in floors:
		var lv: Level = f[2]
		var fp: Floor.FloorPlan = f[1]
		var foot := CD.furniture_feet(lv)
		var sp := CD.spots(lv, foot)
		var all: Array[Vector3] = []
		for level in 2:
			for q: Vector2 in sp[level]:
				all.append(Vector3(q.x, level * LH, q.y))
		var boxes: Array[AABB] = []
		var kinds: Array[String] = []
		for r: Dictionary in records(lv):
			boxes.append((r.aabb as AABB).grow(0.002))
			kinds.append(str(r.kind))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("t14-spread:" + fp.seed)
		var seen := 0
		var cut := PackedStringArray()
		for i in (8000 if t.quick else 20000):
			var a := all[rng.randi_range(0, all.size() - 1)]
			var b := all[rng.randi_range(0, all.size() - 1)]
			if a.distance_to(b) > 30.0:
				continue
			var eye := a + Vector3(0, EyeHeight.STAND if i % 2 == 0 else EyeHeight.CREEP, 0)
			var fig := b + Vector3(0, CD.FIGURE[i % CD.FIGURE.size()], 0)
			if not Sight.has_line_of_sight(fp, CD._pt(eye), CD._pt(fig)):
				continue
			seen += 1
			for k in boxes.size():
				if CD.seg_hits(eye, fig, boxes[k]):
					cut.append("%s %s -> %s" % [kinds[k], eye, fig])
		var hide_lines := 0
		for h in lv.hides:
			var e := Vector3(h.inside.x / 100.0, h.level * LH + h.eye / 100.0, h.inside.y / 100.0)
			for q: Vector2 in sp[h.level]:
				if Vector2(q.x - e.x, q.y - e.z).length() > 8.0:
					continue
				for hf: float in (CD.FIGURE_QUICK if t.quick else CD.FIGURE):
					var fig := Vector3(q.x, h.level * LH + hf, q.y)
					hide_lines += 1
					for k in boxes.size():
						if CD.seg_hits(e, fig, boxes[k]):
							cut.append("%s cuts the view out of hide %d: %s -> %s" % [kinds[k], h.id, e, fig])
		t.check(seen > 300 and hide_lines > 300, "%s: lines the plan sees (%d) and out of hides (%d)" % [f[0], seen, hide_lines])
		t.check(cut.is_empty(), "%s: %d lines pass through a piece: %s" % [f[0], cut.size(), "; ".join(cut.slice(0, 4))])
	_free(floors)

## Near the lift the line is whole and clean and nothing has fallen; far from it the paint is yellowed and worn away in
## places, ceiling tiles are missing and lie on the floor, and drag marks run along the corridors.
func test_far_from_the_lift_the_floor_differs_from_near_it(t: T) -> void:
	var floors := _floors(t.quick)
	var far_holes := 0
	var far_tiles := 0
	var far_smears := 0
	var inlays := 0
	var total_wide := 0
	for f: Array in floors:
		var lv: Level = f[2]
		var near_cells := 0
		var near_lined := 0
		var far_cells := 0
		var far_lined := 0
		var lined := {}
		var links := Flush.links_of(lv)
		var bad := PackedStringArray()
		for r: Dictionary in records(lv):
			var c: float = r.corr
			var kind := str(r.kind)
			if kind == "line" or kind == "inlay" or kind == "cross":
				lined["%d:%s" % [int(r.level), r.cell]] = true
			if c < 0.25:
				if kind == "hole" or kind == "tile" or kind == "smear":
					bad.append("%s near the lift (%.2f)" % [kind, c])
				if (kind == "line" or kind == "cross") and (r.tint as Color) != Flush.PAINT:
					bad.append("%s near the lift (%.2f) is worn" % [kind, c])
			if c > 0.75:
				if kind == "hole": far_holes += 1
				if kind == "tile": far_tiles += 1
				if kind == "smear": far_smears += 1
				if kind == "line" and (r.tint as Color).is_equal_approx(Flush.PAINT):
					bad.append("a line far from the lift (%.2f) is clean" % c)
			if kind == "inlay":
				inlays += 1
		for level in 2:
			for y in lv.H:
				for x in lv.W:
					var k := lv.kind(level, x, y)
					if k != "corridor" and k != "landing":
						continue
					if not links.has(Vector3i(level, x, y)):
						continue
					var c := lv.corruption(level, x, y)
					var on := lined.has("%d:%s" % [level, Vector2i(x, y)])
					if c < 0.25:
						near_cells += 1
						near_lined += 1 if on else 0
					elif c > 0.8:
						far_cells += 1
						far_lined += 1 if on else 0
		# A corridor two cells wide carries its line along it, not a ladder of rungs across it: no join crosses a corridor
		# that is two cells across and runs on at least three cells the other way at both ends of the join.
		var ladder := 0
		var wide_cells := 0
		for at: Vector3i in links:
			for v: Vector2i in (links[at] as Array):
				var c := Vector2i(at.y, at.z)
				if _run(lv, at.x, c, v) == 2 and _run(lv, at.x, c, Vector2i(v.y, v.x)) >= 3 and _run(lv, at.x, c + v, Vector2i(v.y, v.x)) >= 3:
					ladder += 1
				# And one lane: the same join one cell over on the lower side is not lined too.
				var lane := Vector2i(v.y, v.x)
				var b := Vector3i(at.x, at.y - lane.x, at.z - lane.y)
				if links.has(b) and (links[b] as Array).has(v) and _run(lv, at.x, c, lane) == 2:
					ladder += 1
				if _run(lv, at.x, c, lane) == 2 and _run(lv, at.x, c, v) >= 3:
					wide_cells += 1
		t.eq(ladder, 0, "%s: rungs across a wide corridor, or both its lanes lined (%d joins in wide corridors)" % [f[0], wide_cells])
		total_wide += wide_cells
		t.check(bad.is_empty(), "%s: %s" % [f[0], "; ".join(bad.slice(0, 4))])
		t.check(near_cells > 5 and near_lined >= near_cells - 1, "%s: near the lift the line runs through %d of %d corridor cells" % [f[0], near_lined, near_cells])
		t.check(far_cells < 4 or far_lined < far_cells, "%s: far from the lift the line is worn away in places (%d of %d)" % [f[0], far_lined, far_cells])
	t.check(far_holes >= floors.size() and far_tiles >= floors.size() / 2, "far from the lift: %d holes and %d fallen tiles on %d floors" % [far_holes, far_tiles, floors.size()])
	t.check(total_wide > 5, "wide corridors on the floors checked (%d joins)" % total_wide)
	t.check(far_smears > 0, "far from the lift: %d drag marks" % far_smears)
	t.check(inlays >= floors.size() / 2, "an inlay in the atrium on most floors (%d of %d)" % [inlays, floors.size()])
	_free(floors)

## How many corridor or landing cells joined by open sides run through c along v (both ways, c counted), up to 9.
static func _run(lv: Level, level: int, c: Vector2i, v: Vector2i) -> int:
	var n := 1
	for s: Vector2i in [v, -v]:
		var p := c
		while n < 9:
			var q := p + s
			var k := lv.kind(level, q.x, q.y)
			var k0 := lv.kind(level, p.x, p.y)
			if not ((k == "corridor" or k == "landing") and (k0 == "corridor" or k0 == "landing") and CD.edge(lv, level, p.x, p.y, s) == "open"):
				break
			p = q
			n += 1
	return n

## Built without it, every other mesh, light and lamp of the Clinic is the same (the level's random stream is left as it
## was); its own meshes are few, one material, casting no shadow and not glowing, on their storey's layer.
func test_it_adds_no_light_few_meshes_and_changes_nothing_else(t: T) -> void:
	for sd: String in ["t14-a", "alpha"]:
		var fp := Clinic.generate_clinic(sd, 1)
		var on := _built(fp)
		Flush.off = true
		var bare := _built(fp)
		Flush.off = false
		var others: Array[Dictionary] = [{}, {}]
		var flush: Array[MeshInstance3D] = []
		for i in 2:
			var lv: Level = on if i == 0 else bare
			var nl := 0
			for c in lv.get_children():
				if c is Light3D:
					nl += 1
					var l := c as Light3D
					others[i]["L%d" % nl] = "%s %s %.3f %s" % [l.get_class(), l.position, l.light_energy, l.light_color]
				elif c is MeshInstance3D and String(c.name).ends_with("_lflush"):
					if i == 0:
						flush.append(c)
					else:
						others[i]["flush in the bare build"] = true
				elif c is MeshInstance3D:
					var mi := c as MeshInstance3D
					var nm := String(mi.name)
					others[i][("mesh" if nm.begins_with("@") else nm) + str(mi.position)] = "%s %d" % [mi.get_aabb(), mi.layers]
				elif c is CollisionObject3D:
					others[i]["solid %d" % c.get_index()] = true
			var fl := ""
			for k: Dictionary in lv.flickers:
				fl += str(k)
			others[i]["flickers"] = fl.md5_text()
			var dead := ""
			for p: Dictionary in lv.panels:
				dead += "1" if bool(p.dead) else "0"
			others[i]["dead"] = dead
		var diff := PackedStringArray()
		for k: String in others[0]:
			if str(others[0][k]) != str(others[1].get(k, "")):
				diff.append("%s: %s / %s" % [k, others[0][k], others[1].get(k, "missing")])
		for k: String in others[1]:
			if not others[0].has(k):
				diff.append("%s missing with it" % k)
		t.check(diff.is_empty(), "the Clinic %s: every other mesh, light and lamp is the same with and without it: %s" % [sd, "; ".join(diff.slice(0, 4))])
		var mats := {}
		var ok := true
		var verts := 0
		for mi in flush:
			mats[mi.material_override] = true
			verts += mi.mesh.surface_get_array_len(0)
			ok = ok and mi.get_child_count() == 0 and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ok = ok and float((mi.material_override as ShaderMaterial).get_shader_parameter("emit")) == 0.0
			ok = ok and (String(mi.name).begins_with("1_") or mi.layers == Level.LOWER_LAYER)
		var cap := 2 * ceili(on.W / float(Dress.GROUP)) * ceili(on.H / float(Dress.GROUP))
		t.check(not flush.is_empty() and ok, "the Clinic %s: %d floor dressing meshes, drawing only, no shadow, no glow, on their storey's layer" % [sd, flush.size()])
		t.eq(mats.size(), 1, "the Clinic %s: one material for the floor dressing" % sd)
		t.check(flush.size() <= cap and verts < 40000, "the Clinic %s: merged into few meshes (%d of at most %d), %d vertices" % [sd, flush.size(), cap, verts])
		t.note("the Clinic %s: %d meshes, %d vertices, %d pieces" % [sd, flush.size(), verts, records(on).size()])
		on.free()
		bare.free()

## The other places draw nothing of it: the Annex, the Reactor, the Prison; and asked to dress one of them, it adds
## nothing.
func test_no_other_place_gets_it(t: T) -> void:
	var others: Array = [
		["the Annex", _built(AnnexPlan.generate_annex("t14", 3))],
		["the Reactor", _built(Station.generate_station("t14", 7))],
	]
	var prison := Level.new()
	prison.build(PrisonView.plain_plan(), "prison")
	others.append(["the Prison", prison])
	for o: Array in others:
		var lv: Level = o[1]
		t.check(_flush_meshes(lv).is_empty() and not lv.has_meta(&"floor_dressing"), "%s: no floor dressing drawn" % o[0])
		var n := lv.get_child_count()
		var got := Flush.build(lv)
		t.check(got.is_empty() and lv.get_child_count() == n, "%s: asked to dress it, it adds nothing" % o[0])
		lv.free()
