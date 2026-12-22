extends RefCounted
# MD2: the Annex's furniture as hand-made models (assets_src/blender/annex/build_annex.py). A model may look like
# anything, but it may not change play: it covers the floor its boxes covered (annex_view.gd piece_boxes, the rules'
# footprint), what stands on a top is where the dressing records it (annex_dress.gd tops) and is not drawn twice, and
# from inside a hide you see out where the rules say you do.

const T = preload("res://tests/t.gd")
const AV = preload("res://client/annex_view.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const Clinic = preload("res://sim/clinic.gd")
const Dress = preload("res://client/annex_dress.gd")
const Furniture = preload("res://sim/furniture.gd")
const Models = preload("res://tests/test_clinic_models.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Hides = preload("res://sim/hides.gd")
const Run = preload("res://sim/run.gd")
const SearchView = preload("res://client/search_view.gd")

## The most triangles one piece may have: an open office holds a couple of dozen desks and chairs.
const BUDGET := 8000
## How far past its boxes a model may reach. Leaves bend past their pot; nothing solid does.
const REACH := 0.045
const LEAVES := 0.075

static func _faces_of(type: String) -> PackedVector3Array:
	return (AV.model(AV.MODELS[type])[0] as Mesh).get_faces()

## The boxes a model stands in for, in its own frame.
static func _boxes_of(type: String) -> Array:
	match type:
		"hide:table":
			return AV.meeting_table_boxes()
		"hide:desk", "hide:cabinet":
			return AV.hide_boxes(StringName(type.trim_prefix("hide:")), false)
		"chair":
			return AV._chair()
	return (AV.catalogue()[AV.catalogue_name(StringName(type))] as Dictionary).boxes

static func _down(f: PackedVector3Array, x: float, z: float) -> float:
	return 4.0 - Models._hit(f, Vector3(x, 4.0, z), Vector3.DOWN)

func test_each_model_covers_what_its_boxes_did(t: T) -> void:
	for type: String in AV.MODELS:
		var f := _faces_of(type)
		var b := Models._box(f)
		var want := AV.boxes_rect(Transform3D.IDENTITY, _boxes_of(type))
		var slack := LEAVES if type == "plant" or type == "planter" else REACH
		t.check(f.size() / 3 <= BUDGET, "%s: %d triangles, at most %d" % [type, f.size() / 3, BUDGET])
		t.check(absf(b.position.y) < 0.003, "%s stands on the floor (%.3f)" % [type, b.position.y])
		for row: Array in [["left", b.position.x - want.position.x], ["right", want.end.x - b.end.x], ["front", b.position.z - want.position.y], ["back", want.end.y - b.end.z]]:
			t.check(float(row[1]) > -slack and float(row[1]) < 0.09, "%s: its %s is %.3f m inside its boxes" % [type, row[0], row[1]])

## Everything the dressing records on a top is modelled there: something stands in each of those places, no higher than
## recorded, on the right side of the piece (a model turned about or mirrored fails here).
func test_what_stands_on_a_top_is_where_it_is_recorded(t: T) -> void:
	var looked := 0
	for type: String in AV.MODELS:
		var f := _faces_of(type)
		for b: Array in Dress.tops(type):
			var size: Vector3 = b[0]
			var at: Vector3 = b[1]
			if size.x < 0.021:
				continue  # a mug's handle: a model's mug is turned as it was left
			var y := _down(f, at.x, at.z)
			looked += 1
			t.check(y > at.y - size.y * 0.5 - 0.02 and y < 4.0, "%s: something stands at %.2f, %.2f (%.3f, recorded from %.3f)" % [type, at.x, at.z, y, at.y - size.y * 0.5])
		if Dress.tops(type).is_empty():
			continue
		var top := 0.0
		for b: Array in Dress.tops(type) + _boxes_of(type):
			top = maxf(top, (b[1] as Vector3).y + (b[0] as Vector3).y * 0.5)
		var got := Models._box(f).end.y
		t.check(got < top + 0.05, "%s: nothing on it is higher than recorded (%.3f of %.3f)" % [type, got, top])
	t.check(looked > 30, "%d things on tops looked at" % looked)

## The rules' gap of each hide is open in the model, and there is a roof over you and a back behind you.
func test_you_see_out_of_every_hide(t: T) -> void:
	for row: Array in [["hide:desk", 40.0, 0.05], ["hide:table", 55.0, 0.0], ["hide:cabinet", 18.0, 0.0]]:
		var type: String = row[0]
		var spec: Array = Hides.SPEC[StringName(type.trim_prefix("hide:"))]
		var f := _faces_of(type)
		var eye := Vector3(0, int(spec[1]) / 100.0, 0)
		var side := deg_to_rad(float(row[1]))
		for a: float in [-side, -side * 0.5, side * 0.25, side * 0.5, side]:
			var d := Models._hit(f, eye, Vector3.FORWARD.rotated(Vector3.UP, a))
			t.check(d == INF, "%s: nothing between the eye and the room at %d degrees (%.2f m)" % [type, roundi(rad_to_deg(a)), d])
		t.check(Models._hit(f, eye, Vector3.UP) < 0.75, "%s: a roof over you" % type)
		# The back is in front of the drawn wall, or the wallpaper shows through the piece: a hide stands with its back on
		# the wall's middle line (sim/hides.gd), and the wall is drawn WALL_T thick.
		if type != "hide:table":
			var face := AV.hide_half(StringName(type.trim_prefix("hide:"))).y - Level.WALL_T * 0.5
			var back := Models._hit(f, eye, Vector3.BACK)
			t.check(back < face - 0.005, "%s: its back is in front of the wall's face (%.3f of %.3f)" % [type, back, face])

## A terminal's glass and a copier's lamp still give off light; a desk's wood does not.
func test_only_the_glass_glows(t: T) -> void:
	for type: String in ["hide:desk", "copier"]:
		var m: Mesh = AV.model(AV.MODELS[type])[0]
		var cols: PackedColorArray = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var bright := 0
		for c in cols:
			bright += 1 if c.a < 0.9 else 0
		t.check(bright > 0 and bright * 4 < cols.size(), "%s: %d of %d corners glow" % [type, bright, cols.size()])

## A searched piece shows its opened model, the slip lying on it, and shuts again; no drawer of plain boxes is drawn too.
func test_a_searched_piece_opens(t: T) -> void:
	var v := _annex("md2-open", 3)
	var done := {}
	for pc: Furniture.Piece in v.lv.pieces:
		var type := String(pc.kind)
		if not AV.OPENED.has(type) or done.has(type):
			continue
		done[type] = true
		var d: Dictionary = v.models_drawn[pc.id]
		var mats := v.lv.panels.size()
		t.check(AV.show_open(v.lv, pc, true) and AV.show_open(v.lv, pc, true) and d.open != null, type + ": opened (and opening it twice is once)")
		var mi: MeshInstance3D = d.open
		t.check(mi.mesh == AV.model(AV.OPENED[type])[0] and mi.transform == d.xf and mi.get_parent() == v.lv, type + ": its opened model stands where it stood")
		t.eq(mi.layers, (d.node as MultiMeshInstance3D).layers, type + ": in the same light")
		t.eq(v.lv.panels.size(), mats, type + ": opening it makes no new paint")
		var n: Node3D = SearchView._slip_node(pc, true)
		t.eq(n.get_child_count(), 1, type + ": only the slip is drawn over it")
		var at := n.transform * (n.get_node("Slip") as Node3D).position
		var f := PackedVector3Array()
		for p in mi.mesh.get_faces():
			f.append(mi.transform * p)
		# The nearest thing under any part of it: files stand with gaps between.
		var gap := INF
		for x: float in [-0.06, 0.0, 0.06]:
			for z: float in [-0.09, -0.045, 0.0, 0.045, 0.09]:
				gap = minf(gap, Models._hit(f, at + n.basis * Vector3(x, 0.01, z), Vector3.DOWN) - 0.01)
		t.check(gap < 0.03 and gap > -0.004, "%s: the slip lies on it (%.3f over it)" % [type, gap])
		n.free()
		AV.show_open(v.lv, pc, false)
		t.check(d.open == null and mi.is_queued_for_deletion(), type + ": and it shuts again")
	t.eq(done.size(), AV.OPENED.size(), "every searched kind looked at")
	v.lv.free()

## A mirrored model is the model in a mirror: every corner across x, every face still looking outwards.
func test_the_mirrored_meshes(t: T) -> void:
	for name: String in ["desk", "copier", "chair"]:
		var a: Array = (AV.model(name)[0] as Mesh).surface_get_arrays(0)
		var b: Array = AV.mirrored_mesh(name).surface_get_arrays(0)
		var va: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var vb: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
		var nb: PackedVector3Array = b[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = b[Mesh.ARRAY_INDEX]
		var across := va.size() == vb.size()
		for i in range(0, va.size(), 7):
			across = across and vb[i].distance_to(va[i] * Vector3(-1, 1, 1)) < 0.0005
		t.check(across, name + ": every corner across x")
		var out := 0
		for i in range(0, ix.size(), 3):
			# Godot winds a front face clockwise.
			var face := (vb[ix[i + 2]] - vb[ix[i]]).cross(vb[ix[i + 1]] - vb[ix[i]])
			out += 1 if face.dot(nb[ix[i]]) >= 0.0 else 0
		t.check(out * 3 > ix.size() * 0.98, "%s: %d of %d faces look outwards" % [name, out, ix.size() / 3])

static func _annex(sd: String, depth: int) -> AV:
	var fp := AnnexPlan.generate_annex(sd, depth)
	var level := Level.new()
	var plan := PlanDump.dump(fp, Run.car_geometry(fp))
	plan["furnitureLayout"] = true  # as the game's rooms are played: with the benches, planters and wall seating
	level.build(plan, fp.seed, fp)
	return level.get_meta("annex")

## In the game: every piece of the rules' list is one model, on its spot, falling dark with the panels, off the upper
## lamps on the lower storey; and no box is drawn where a model already has the thing.
func test_a_floor_is_furnished_with_models(t: T) -> void:
	for i in (1 if t.quick else 3):
		var v := _annex("md2-%d" % i, 3 + i)
		var panels := {}
		for p: Dictionary in v.lv.panels:
			panels[p.mat] = true
		var kinds := {}
		var mirrored := {}
		var by_id := {}
		for d: Dictionary in v.lv.furniture_drawn:
			by_id[int(d.piece)] = d
		for pc: Furniture.Piece in v.lv.pieces:
			var tag := "md2-%d %s %d" % [i, pc.kind, pc.id]
			if not t.check(v.models_drawn.has(pc.id), tag + " is a model"):
				continue
			var d: Dictionary = v.models_drawn[pc.id]
			var mi: MultiMeshInstance3D = d.node
			var xf: Transform3D = d.xf
			kinds[pc.kind] = true
			var type := ("hide:" if pc.hide >= 0 else "") + String(pc.kind)
			t.check(mi.material_override == v._model_mat(AV.MODELS[type]) and panels.has(mi.material_override), tag + ": its own paint, dimming with the panels")
			# Same-shaped rooms look the same: a mirrored room's pieces are drawn mirrored.
			var mirror := v._mirrored(pc.room)
			mirrored[mirror] = true
			t.check((xf.basis.determinant() < 0.0) == mirror and bool(d.mirror) == mirror, tag + ": mirrored as its room is")
			t.check(mi.multimesh.mesh == (AV.mirrored_mesh(d.name) if mirror else AV.model(d.name)[0]) and d.name == AV.MODELS[type], tag + ": in a batch of its own kind and hand")
			t.check(AV._instance_xf(xf).basis.determinant() > 0.0, tag + ": its batch holds it right side out")
			t.eq(mi.layers, Level.LOWER_LAYER if pc.level == 0 else 1, tag + ": its light layer")
			var r: Rect2 = by_id[pc.id].rect
			var b := xf * (AV.model(d.name)[0] as Mesh).get_aabb()
			var off := maxf(maxf(r.position.x - b.position.x, b.end.x - r.end.x), maxf(r.position.y - b.position.z, b.end.z - r.end.y))
			t.check(off < LEAVES, "%s: inside its footprint (%.3f m past it)" % [tag, off])
			t.check(absf(b.position.y - pc.level * Level.LH) < 0.01, tag + ": on its floor")
		t.eq(mirrored.size(), 2, "md2-%d: rooms of both hands looked at" % i)
		t.check(kinds.size() > 8, "md2-%d: %d kinds of piece" % [i, kinds.size()])
		# Few enough draws, and none so wide that more lamps reach it than the engine lights one mesh with.
		var batches := {}
		for d: Dictionary in v.models_drawn.values():
			var b := (d.xf as Transform3D) * (AV.model(d.name)[0] as Mesh).get_aabb()
			batches[d.node] = b if not batches.has(d.node) else (batches[d.node] as AABB).merge(b)
		var most := 0
		for node: MultiMeshInstance3D in batches:
			var lamps := 0
			for l: Node in v.lv.get_children():
				# As the engine pairs them: the lamp's box against the mesh's.
				if l is Light3D and ((l as Light3D).light_cull_mask & node.layers) != 0:
					lamps += 1 if ((l as Light3D).transform * (l as Light3D).get_aabb()).intersects(batches[node]) else 0
			most = maxi(most, lamps)
		t.check(batches.size() * 5 < v.lv.pieces.size() * 3, "md2-%d: %d pieces in %d draws" % [i, v.lv.pieces.size(), batches.size()])
		t.check(most > 0 and most <= int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - 8, "md2-%d: at most %d lamps reach one draw" % [i, most])
		t.note("md2-%d: %d pieces, %d draws, at most %d lamps on one" % [i, v.lv.pieces.size(), batches.size(), most])
		# The things on the desks: their boxes are not drawn over the models'.
		var boxed := PackedVector3Array()
		for c: Node in v.lv.get_children():
			if c is MeshInstance3D and String(c.name).ends_with("_aprops"):
				boxed.append_array((c as MeshInstance3D).mesh.get_faces())
		var twice := 0
		var desks := 0
		for h: Dictionary in v.hide_pieces:
			if str(h.kind) != "desk":
				continue
			desks += 1
			var o: Vector3 = (h.xf as Transform3D).origin
			for p in boxed:
				if absf(p.x - o.x) < 0.35 and absf(p.z - o.z) < 0.35 and p.y > o.y + 0.74 and p.y < o.y + 1.2:
					twice += 1
					break
		t.check(desks > 0 and twice == 0, "md2-%d: nothing is drawn twice on %d desks (%d)" % [i, desks, twice])
		v.lv.free()

## The Clinic's benches and planters are the same models.
func test_the_clinics_benches_and_planters(t: T) -> void:
	var seen := 0
	for i in 12:
		if seen >= 2:
			break
		var p := Clinic.generate_clinic("md2-c%d" % i, 1 + i % 3)
		var lv := Level.new()
		var plan := PlanDump.dump(p, Run.car_geometry(p))
		plan["furnitureLayout"] = true
		lv.build(plan, p.seed, p)
		for pc: Furniture.Piece in lv.pieces:
			if pc.kind != &"bench" and pc.kind != &"planter":
				continue
			var mesh: Mesh = AV.model(String(pc.kind))[0]
			var found := false
			for n: Node in lv.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi.mesh == mesh:
					var at := (mi.get_parent() as Node3D).transform.origin if mi.get_parent() != lv else mi.transform.origin
					found = found or Vector2(at.x - pc.x / 100.0, at.z - pc.y / 100.0).length() < 0.02
			t.check(found, "md2-c%d: %s %d is a model on its spot" % [i, pc.kind, pc.id])
			seen += 1
		lv.free()
	t.check(seen > 0, "%d benches and planters looked at" % seen)
