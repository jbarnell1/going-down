extends RefCounted
# MD3: the Playroom's hides and party things as hand-made models (assets_src/blender/playroom/build_playroom.py). A
# model may look like anything, but it may not change play: it covers the floor its boxes covered, you see out of a
# hide where the rules say its gap is and nowhere else, what the game paints on it still lies on it, and its colours
# are the floor's four, faded with the walk in, as the boxes' were.

const T = preload("res://tests/t.gd")
const Models = preload("res://tests/test_clinic_models.gd")
const PV = preload("res://client/playroom_view.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Playroom = preload("res://sim/playroom.gd")
const Run = preload("res://sim/run.gd")

const BUDGET := 8000
## Each piece's boxes: half across, back (-z), front (+z), top, and how far past them its model may reach.
const SIZE := {
	"den": [0.54, -0.43, 0.43, 1.15, 0.05], "playhouse": [0.66, -0.50, 0.50, 1.94, 0.07],
	"chest": [0.47, -0.30, 0.30, 0.72, 0.04], "cubby": [0.40, -0.40, 0.40, 1.90, 0.02],
	"cubby_shelf": [0.40, -0.17, 0.17, 1.90, 0.02], "party_set": [1.30, -0.55, 0.55, 0.26, 0.0],
	"kid_chair": [0.18, -0.19, 0.17, 0.69, 0.03],
}

static func _faces_of(name: String) -> PackedVector3Array:
	return (PV.model(name)[0] as Mesh).get_faces()

func test_each_model_covers_what_its_boxes_did(t: T) -> void:
	t.eq(SIZE.size(), PV.MODELS.size(), "every model measured")
	for name: String in PV.MODELS:
		var f := _faces_of(name)
		var b := Models._box(f)
		var k: Array = SIZE[name]
		var slack: float = k[4]
		t.check(f.size() / 3 <= BUDGET, "%s: %d triangles, at most %d" % [name, f.size() / 3, BUDGET])
		t.check(absf(b.position.y) < 0.01, "%s stands on the floor (%.3f)" % [name, b.position.y])
		t.check(maxf(-b.position.x, b.end.x) < float(k[0]) + slack, "%s: %.3f m to its side, its boxes %.2f" % [name, maxf(-b.position.x, b.end.x), k[0]])
		t.check(b.position.z > float(k[1]) - slack and b.end.z < float(k[2]) + slack, "%s: from %.3f to %.3f, its boxes %.2f to %.2f" % [name, b.position.z, b.end.z, k[1], k[2]])
		# And no less than most of it: a model half the size would be no measure of what it stands for.
		var least := 0.85 if name != "party_set" else 0.75
		t.check(b.size.x > float(k[0]) * 2.0 * least and b.size.z > (float(k[2]) - float(k[1])) * least and b.end.y > float(k[3]) * least,
			"%s: %.2f by %.2f by %.2f m, most of its boxes" % [name, b.size.x, b.size.z, b.end.y])
		t.check(b.end.y < float(k[3]) + 0.09, "%s: %.3f m tall, its boxes %.2f" % [name, b.end.y, k[3]])

## From each hide's eye: out of the rules' gap nothing of the model stands in the way (its own bar, slat or lid apart: the
## thin things the boxes had there too), and to the back and the sides you are shut in.
func test_you_see_out_of_every_hide(t: T) -> void:
	for name: String in ["den", "playhouse", "chest", "cubby"]:
		var spec: Array = Playroom.HIDE_SPEC[StringName(name)]
		var f := _faces_of(name)
		var eye := Vector3(0, int(spec[1]) / 100.0, 0)
		if name == "chest":
			eye.y = (PV.CHEST_SLOT.x + PV.CHEST_SLOT.y) * 0.5  # sat back, you look out of its carrying slot
		if name == "playhouse":
			eye.y -= 0.07  # under the shutter's one bar, which is at the eye's own height
		var half := deg_to_rad(float(spec[2]))
		var clear := 0
		for i in 9:
			var a := half * 0.9 * (i / 4.0 - 1.0)
			var d := Models._hit(f, eye, Vector3.BACK.rotated(Vector3.UP, a))
			clear += 1 if d == INF else 0
			if name != "cubby":
				t.check(d == INF, "%s: nothing between the eye and the room at %d degrees (%.2f m)" % [name, roundi(rad_to_deg(a)), d])
		t.check(clear >= 7, "%s: %d of 9 ways out of its gap are open" % [name, clear])
		for dir: Vector3 in [Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
			t.check(Models._hit(f, eye, dir) < 0.65, "%s: shut in towards %s" % [name, dir])
		t.check(Models._hit(f, Vector3(0, eye.y, -0.1), Vector3.UP) < 1.4, "%s: something over you" % name)

## What the game paints on them afterwards (playroom_dress.gd's door and window box on the playhouse, TOYS on the chest)
## lies on a flat front: the surface under it is where it always was, and nothing stands in front of it.
func test_the_painted_fronts_are_flat(t: T) -> void:
	for row: Array in [["playhouse", 0.42, Rect2(-0.55, 0.06, 0.26, 0.72)], ["playhouse", 0.42, Rect2(-0.25, 0.695, 0.5, 0.09)], ["chest", PV.CHEST.z * 0.5, Rect2(-0.2, 0.096, 0.4, 0.16)]]:
		var f := _faces_of(row[0])
		var r: Rect2 = row[2]
		for u: float in [0.02, 0.35, 0.65, 0.98]:
			for w: float in [0.02, 0.5, 0.98]:
				var at := Vector3(r.position.x + r.size.x * u, r.position.y + r.size.y * w, 3.0)
				var z := 3.0 - Models._hit(f, at, Vector3.FORWARD)
				t.check(absf(z - float(row[1])) < 0.0012, "%s: its front at %.2f, %.2f is at %.4f of %.4f" % [row[0], at.x, at.y, z, row[1]])

## The marks the shader paints by: a den and a chest have both their own colours, a cubby and a chair one, the rest none.
func test_which_parts_take_the_pieces_colours(t: T) -> void:
	for name: String in PV.MODELS:
		var arr: Array = (PV.model(name)[0] as Mesh).surface_get_arrays(0)
		var a := 0
		var b := 0
		if arr[Mesh.ARRAY_COLOR] != null:
			for c in (arr[Mesh.ARRAY_COLOR] as PackedColorArray):
				a += 1 if c.r < 0.5 else 0
				b += 1 if c.g < 0.5 else 0
		t.eq(a > 0, name in ["den", "chest", "cubby", "cubby_shelf", "kid_chair"], name + ": its first colour")
		t.eq(b > 0, name in ["den", "chest"], name + ": its second colour")

## A chest is never lost against a wall of its own colour: its other colour runs right across its front, foot and rim.
func test_a_chest_has_bands_of_its_other_colour(t: T) -> void:
	var arr: Array = (PV.model("chest")[0] as Mesh).surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var foot := false
	var rim := false
	for i in range(0, ix.size(), 3):
		var a := v[ix[i]]
		var b := v[ix[i + 1]]
		var d := v[ix[i + 2]]
		if c[ix[i]].g > 0.5 or minf(a.z, minf(b.z, d.z)) < PV.CHEST.z * 0.5:
			continue
		if maxf(a.x, maxf(b.x, d.x)) - minf(a.x, minf(b.x, d.x)) > PV.CHEST.x * 0.95:
			foot = foot or maxf(a.y, maxf(b.y, d.y)) < 0.09
			rim = rim or (minf(a.y, minf(b.y, d.y)) > PV.CHEST_SLOT.y and maxf(a.y, maxf(b.y, d.y)) <= PV.CHEST.y)
	t.check(foot and rim, "a band across its front at the foot (%s) and at the rim (%s)" % [foot, rim])

## In the game: every den, playhouse, chest and cubby of the rules is one model on its spot, in two of the floor's
## colours, faded with the walk in, dimmed in the dark, off the upper lamps downstairs.
func test_a_floor_is_furnished_with_models(t: T) -> void:
	for i in (1 if t.quick else 3):
		var fp := Playroom.generate_playroom("md3-%d" % i, 4)
		var lv := Level.new()
		lv.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
		var v: Object = lv.get_meta("playroom")
		var lit: Array = v.get("_lit_mats")
		var by_hide := {}
		var names := {}
		for d: Dictionary in v.get("models_drawn"):
			names[d.name] = int(names.get(d.name, 0)) + 1
			t.check(lit.has((d.node as GeometryInstance3D).material_override), "%s: it goes dark in a count" % d.name)
			t.eq((d.node as VisualInstance3D).layers, Level.LOWER_LAYER if int(d.level) == 0 else 1, "%s: its light layer" % d.name)
			var m := (d.node as GeometryInstance3D).material_override as ShaderMaterial
			t.check(absf(float(m.get_shader_parameter("corr_fixed")) - lv.corruption_at((d.xf as Transform3D).origin)) < (0.26 if d.name == "kid_chair" else 0.06), "%s: as faded as the floor under it" % d.name)
			if d.name in ["den", "chest", "cubby", "cubby_shelf", "kid_chair"]:
				t.check(PV.PAL.has(d.col), "%s: one of the floor's colours" % d.name)
			if d.name in ["den", "chest"]:
				t.check(PV.PAL.has(d.col2) and d.col2 != d.col, "%s: and another" % d.name)
			if int(d.hide) >= 0:
				t.check(not by_hide.has(d.hide), "hide %d has one model" % d.hide)
				by_hide[d.hide] = d
		for h: Playroom.Hide in v.get("hides"):
			var want: String = {&"den": "den", &"playhouse": "playhouse", &"chest": "chest", &"cubby": "cubby", &"table": "party_set"}.get(h.kind, "")
			if want == "":
				continue
			if not t.check(by_hide.has(h.id) and by_hide[h.id].name == want, "md3-%d hide %d (%s) is its model" % [i, h.id, h.kind]):
				continue
			var xf: Transform3D = by_hide[h.id].xf
			t.check(Vector2(xf.origin.x - h.inside.x / 100.0, xf.origin.z - h.inside.y / 100.0).length() < 0.01, "%s %d: on its spot" % [h.kind, h.id])
			t.check(xf.basis.z.distance_to(PV.gap_vec(h.gap)) < 0.01, "%s %d: open towards its gap" % [h.kind, h.id])
		t.check(names.size() >= 6, "md3-%d: %s" % [i, names])
		t.note("md3-%d: %s" % [i, names])
		lv.free()
