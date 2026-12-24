extends RefCounted
# MD1: the Clinic's furniture as hand-made models (assets_src/blender/clinic/build_clinic.py). A model may look like
# anything, but it may not change play: each stands on the footprint the rules block, a search's drawer comes out of
# its drawer, things stand on its top, and from inside a hide you see out where the rules say you do.

const T = preload("res://tests/t.gd")
const Plans = preload("res://tests/plans.gd")
const ANNEX_VIEW = preload("res://client/annex_view.gd")
const Clinic = preload("res://sim/clinic.gd")
const Furniture = preload("res://sim/furniture.gd")
const PlayroomLib = preload("res://sim/playroom.gd")
const Run = preload("res://sim/run.gd")
const SearchView = preload("res://client/search_view.gd")
const PlanDump = preload("res://client/plan_dump.gd")

const PIECES: Array[String] = ["side_table", "drawers_low", "cabinet_tall", "chair_waiting", "chair_desk", "gurney", "wheelchair"]
## The most triangles one piece may have: a ward holds a dozen beds.
const BUDGET := 8000

static func _faces(n: Node, xf := Transform3D.IDENTITY) -> PackedVector3Array:
	var out := PackedVector3Array()
	var here := xf * (n as Node3D).transform if n is Node3D else xf
	if n is MeshInstance3D:
		for v in (n as MeshInstance3D).mesh.get_faces():
			out.append(here * v)
	for c in n.get_children():
		out.append_array(_faces(c, here))
	return out

static func _box(f: PackedVector3Array) -> AABB:
	var b := AABB(f[0], Vector3.ZERO)
	for v in f:
		b = b.expand(v)
	return b

## The distance along `dir` to the nearest of these triangles (either side of it), or INF.
static func _hit(f: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var best := INF
	for i in range(0, f.size(), 3):
		var p: Variant = Geometry3D.ray_intersects_triangle(from, dir, f[i], f[i + 1], f[i + 2])
		if p != null:
			best = minf(best, from.distance_to(p as Vector3))
	return best

static func _model(name: String) -> PackedVector3Array:
	var n: Node = (load("res://assets/props/%s.glb" % name) as PackedScene).instantiate()
	var f := _faces(n)
	n.free()
	return f

func test_each_piece_fits_the_rules(t: T) -> void:
	for name in PIECES:
		var f := _model(name)
		var b := _box(f)
		var k: Array = Furniture.KINDS[StringName(name)]
		t.check(f.size() / 3 <= BUDGET, "%s: %d triangles, at most %d" % [name, f.size() / 3, BUDGET])
		t.check(absf(b.size.x - float(k[0]) / 100.0) < 0.03 and absf(b.size.z - float(k[1]) / 100.0) < 0.03,
			"%s: %.3f by %.3f m on a footprint of %d by %d cm" % [name, b.size.x, b.size.z, k[0], k[1]])
		t.check(absf(b.position.y) < 0.002, "%s stands on the floor (%.3f)" % [name, b.position.y])

## search_view.gd draws a drawer pulled out at these heights, and clinic_dress.gd stands jugs and boxes on these tops.
func test_drawers_and_tops_are_where_the_game_uses_them(t: T) -> void:
	for row: Array in [["side_table", 0.45], ["drawers_low", 0.45], ["cabinet_tall", 0.55]]:
		var f := _model(row[0])
		var b := _box(f)
		var front := _hit(f, Vector3(0.0, float(row[1]), 2.0), Vector3(0, 0, -1))
		t.check(absf((2.0 - front) - b.end.z) < 0.06, "%s: a drawer front at %.2f m, at the piece's front (%.3f of %.3f)" % [row[0], row[1], 2.0 - front, b.end.z])
		for x: float in [-0.3, 0.0, 0.3]:
			for z: float in [-0.3, 0.0, 0.3]:
				var top := 3.0 - _hit(f, Vector3(x * b.size.x, 3.0, z * b.size.z), Vector3(0, -1, 0))
				t.check(absf(top - b.end.y) < 0.012, "%s: its top is flat at %.2f, %.2f (%.3f of %.3f)" % [row[0], x, z, top, b.end.y])

## A piece searched: what is drawn over it lies on the model, not in the air. The pulled-out drawer starts inside its
## front, and the gurney's sheet is a fold on its pad with the note on top of it.
func test_an_opened_piece_meets_its_model(t: T) -> void:
	for name: String in ["side_table", "drawers_low", "cabinet_tall", "gurney"]:
		var f := _model(name)
		var b := _box(f)
		var k: Array = Furniture.KINDS[StringName(name)]
		var p := Furniture.Piece.new()
		p.kind = StringName(name)
		p.w = int(k[0])
		p.d = int(k[1])
		p.tall = bool(k[2])
		p.facing = &"s"
		var n: Node3D = SearchView._open_node(p, true)
		n.transform = Transform3D.IDENTITY
		var slip: MeshInstance3D = n.get_node("Slip")
		if name == "gurney":
			var fold: MeshInstance3D = n.get_node("Fold")
			var size := (fold.mesh as BoxMesh).size
			for x: float in [-0.4, 0.4]:
				for z: float in [-0.5, 0.5]:
					var at := fold.position + Vector3(size.x * x, 0.0, size.z * z)
					var pad := 3.0 - _hit(f, Vector3(at.x, 3.0, at.z), Vector3(0, -1, 0))
					t.check(fold.position.y - size.y * 0.5 <= pad + 0.012 and fold.position.y + size.y * 0.5 > pad + 0.02,
						"the gurney's fold lies on its pad at %.2f, %.2f (%.3f to %.3f on %.3f)" % [at.x, at.z, fold.position.y - size.y * 0.5, fold.position.y + size.y * 0.5, pad])
			t.check(absf(slip.position.z - fold.position.z) < 0.05 and slip.position.y > fold.position.y + size.y * 0.5, "the note lies on the fold")
		else:
			var drawer: MeshInstance3D = n.get_child(0)
			var size := (drawer.mesh as BoxMesh).size
			var face := 2.0 - _hit(f, Vector3(size.x * 0.45, drawer.position.y, 2.0), Vector3(0, 0, -1))
			t.check(drawer.position.z - size.z * 0.5 < face, "%s: its drawer comes out of its front (from %.3f, the front at %.3f)" % [name, drawer.position.z - size.z * 0.5, face])
			t.check(n.has_node("Front"), "%s: the drawer keeps its painted front" % name)
			t.check(slip.position.z > b.end.z, "%s: the note lies in the open drawer" % name)
		n.free()

## In the game: every bed and cabinet of a Clinic is a model on its own spot, open toward its gap and shut at its back.
func test_you_see_out_of_every_hide(t: T) -> void:
	for i in (2 if t.quick else 5):
		var p := Clinic.generate_clinic("md1-%d" % i, 1 + 2 * (i % 2))
		var lv := Level.new()
		lv.build(PlanDump.dump(p, Run.car_geometry(p)), p.seed, p)
		var seen := {&"bed": 0, &"cabinet": 0}
		for h: PlayroomLib.Hide in lv.hides:
			if not seen.has(h.kind):
				continue
			seen[h.kind] += 1
			var n: Node3D = lv.get_node_or_null("Hide%d" % h.id)
			if not t.check(n != null, "md1-%d hide %d (%s) is a model" % [i, h.id, h.kind]):
				continue
			var tag := "md1-%d %s %d" % [i, h.kind, h.id]
			var f := _faces(n)
			var xf := ANNEX_VIEW.hide_xf(h)
			var want: Rect2 = ANNEX_VIEW.boxes_rect(xf, ANNEX_VIEW.hide_boxes(h.kind, true))
			var b := _box(f)
			var off := maxf(absf(b.position.x - want.position.x), absf(b.position.z - want.position.y))
			off = maxf(off, maxf(absf(b.end.x - want.end.x), absf(b.end.z - want.end.y)))
			t.check(off < 0.03, "%s: on its footprint (%.3f m off)" % [tag, off])
			var eye := xf * Vector3(0, h.eye / 100.0, 0)
			var out := xf.basis * Vector3(0, 0, -1)
			# The rules' gap, turned to each side (a cabinet's doors meet straight ahead: a thin upright, as it always had).
			var side := deg_to_rad(20.0 if h.kind == &"cabinet" else 60.0)
			for a: float in [-side, -side * 0.5, 0.0 if h.kind == &"bed" else side * 0.25, side * 0.5, side]:
				var d := _hit(f, eye, out.rotated(Vector3.UP, a))
				t.check(d == INF, "%s: nothing between the eye and the room at %d degrees (%.2f m)" % [tag, roundi(rad_to_deg(a)), d])
			# Its four legs stand clear of the wall's face (the hide stands on the wall's middle line): with one inside the
			# wall the bed seemed to float.
			if h.kind == &"bed":
				for x: float in [-1.4, 1.4]:
					for z: float in [-0.405, 0.35]:
						t.check(_hit(f, xf * Vector3(x, 0.3, z), xf.basis * Vector3(-signf(x), 0, 0)) < 0.5, "%s: a leg at %.1f, %.2f" % [tag, x, z])
				t.check(0.35 + 0.025 < ANNEX_VIEW.hide_half(&"bed").y - Level.WALL_T * 0.5 + 0.001, "%s: its legs are clear of the wall" % tag)
			# Sat back, against the wall, the bed is as open.
			if h.kind == &"bed":
				for a: float in [-0.6, 0.0, 0.6]:
					t.check(_hit(f, xf * Vector3(0, h.eye / 100.0, 0.3), out.rotated(Vector3.UP, a)) == INF, "%s: open from the back too" % tag)
			# The lower storey's keep the upper storey's lamps off them.
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				t.eq(mi.layers, Level.LOWER_LAYER if h.level == 0 else 1, "%s: its light layer" % tag)
			t.check(_hit(f, eye, Vector3.UP) < 0.65, "%s: a roof over you" % tag)
			# Its back is in front of the drawn wall, or the wall shows through the slats.
			if h.kind == &"cabinet":
				var face := ANNEX_VIEW.hide_half(&"cabinet").y - Level.WALL_T * 0.5
				t.check(_hit(f, eye, -out) < face - 0.005, "%s: a back in front of the wall's face (%.3f of %.3f)" % [tag, _hit(f, eye, -out), face])
			if h.kind == &"cabinet":
				t.check(_hit(f, eye, -out) < 0.35, "%s: shut at its back" % tag)
				t.check(_hit(f, xf * Vector3(0.2, 0.3, 0), out) < 0.35, "%s: its doors are solid at the knees" % tag)
		t.check(seen[&"bed"] > 0 and seen[&"cabinet"] > 0, "md1-%d has beds and cabinets (%s)" % [i, str(seen)])
		lv.free()

# ---------------------------------------------------------------------------------------------
# The same on the second skeleton (SK1; tests/plans.gd on_spine).

func test_you_see_out_of_every_hide_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_you_see_out_of_every_hide)
