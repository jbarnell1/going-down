# MD6: the modelled pieces of the station's landing and switch room (client/station_view.gd _model; made by
# assets_src/blender/station). They stand where the plain boxes stood and are no larger, so nothing the rules know
# changed; the cabinet keeps clear what is drawn on it (its lettered plate, its stripes, its lamp) and its clips meet the
# fuse; the table's top is where the cassette lies; and they go dark in the cut as the other landing props do.
extends RefCounted

const T = preload("res://tests/t.gd")
const Station = preload("res://sim/station.gd")
const View = preload("res://client/station_view.gd")
const ModelBatch = preload("res://client/model_batch.gd")
const Dress = preload("res://tests/test_station_floor_dress.gd")

## Each model's room in its own frame, front to +z (metres): what the boxes took, and what a hand may add.
const FITS := {
	"cabinet": [Vector3(-0.415, 0.0, -0.01), Vector3(0.415, 1.81, 0.43)],
	"hook": [Vector3(-0.151, -0.151, -0.001), Vector3(0.151, 0.151, 0.145)],
	"card_slot": [Vector3(-0.081, -0.151, -0.001), Vector3(0.081, 0.151, 0.066)],
	"table": [Vector3(-0.331, 0.0, -0.251), Vector3(0.331, View.PLINTH_TOP + 0.0005, 0.251)],
}

static func _pieces(view: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in view.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_smodel"):
			out.append(c)
	return out

func test_the_models_fit(t: T) -> void:
	for what: String in FITS:
		var made := ModelBatch.model(View.MODELS + what + ".glb")
		var box := (made[0] as Mesh).get_aabb()
		var fit: Array = FITS[what]
		t.check(AABB(fit[0], fit[1] - fit[0]).grow(0.001).encloses(box), "%s: %s to %s" % [what, box.position, box.end])
		t.check(box.size.x > (fit[1] - fit[0]).x * 0.9 and box.size.y > (fit[1] - fit[0]).y * 0.9, "%s: as large as what it stands for (%s)" % [what, box.size])
		var tris := (made[0] as Mesh).get_faces().size() / 3
		t.check(tris > 300 and tris < 3000 and made[1] is Texture2D, "%s: %d triangles, painted" % [what, tris])
	t.check(absf((ModelBatch.model(View.MODELS + "table.glb")[0] as Mesh).get_aabb().end.y - View.PLINTH_TOP) < 0.001, "the cassette lies on the table, not in it")

func test_the_cabinet_keeps_its_marks_clear(t: T) -> void:
	var lv := Dress._built(Station.generate_station("dr6", 7))
	var view := Dress._view(lv)
	var cab: MeshInstance3D = _pieces(view).filter(func(m: MeshInstance3D) -> bool: return String(m.name).contains("_cabinet_"))[0]
	var faces := cab.mesh.get_faces()
	var into := cab.global_transform.affine_inverse()
	var plate := view.find_child("FuseLabelPlate", false, false) as MeshInstance3D
	var words := view.find_child("FuseLabel", false, false) as Label3D
	var at := into * plate.global_position
	var half := (plate.mesh as BoxMesh).size * 0.5
	var over := 0
	var front := -INF
	for p in faces:
		if absf(p.x - at.x) < half.x - 0.01 and absf(p.y - at.y) < half.y - 0.01:
			over += int(p.z > at.z + half.z - 0.001)
	for p in faces:
		if p.y > 0.03 and p.y < 0.19 and absf(p.x) < 0.39:
			front = maxf(front, p.z)
	t.check(over == 0 and (into * words.global_position).z > at.z + half.z, "nothing stands before its lettered plate (%d points)" % over)
	t.check(front < 0.3645, "nor before its stripes (%.3f)" % front)
	# The lamp stands out of its ring, and the fuse, when it is in, lies in the clips.
	var ring := -INF
	var clip := [INF, -INF, -INF]
	var fuse := into * (view.get(&"socket_fuse") as Node3D).global_position
	for p in faces:
		if Vector2(p.x - 0.2, p.y - 1.05).length() < 0.05:
			ring = maxf(ring, p.z)
		if absf(p.x) < 0.09 and absf(p.y - 1.05) < 0.05 and p.z > 0.375:
			clip = [minf(clip[0], p.y), maxf(clip[1], p.y), maxf(clip[2], p.z)]
	t.check(ring > 0.36 and ring < 0.38, "the lamp stands out of its ring (%.3f)" % ring)
	t.check(clip[0] < fuse.y - 0.02 and clip[1] > fuse.y + 0.02 and clip[2] > fuse.z, "the fuse lies in its clips (%s about %s)" % [str(clip), fuse])
	lv.free()

func test_they_stand_at_their_places_and_go_dark_with_the_rest(t: T) -> void:
	for sd: String in (Dress.QUICK_SEEDS if t.quick else Dress.SEEDS):
		var lv := Dress._built(Station.generate_station(sd, 7))
		var view := Dress._view(lv)
		var a: Dictionary = view.get(&"anchors")
		var n := {}
		var lit: Array = (view.get(&"_fill_mats") as Array).map(func(e: Array) -> Material: return e[0])
		for mi in _pieces(view):
			var what := String(mi.name).trim_prefix("Station_").trim_suffix("_smodel").rsplit("_", true, 1)[0]
			n[what] = int(n.get(what, 0)) + 1
			t.check(lit.has(mi.material_override), "%s: %s takes a side room's fill as the landing props do" % [sd, what])
			t.eq(float((mi.material_override as ShaderMaterial).get_shader_parameter("emit")), 0.0, "%s: %s has no light of its own" % [sd, what])
			var spots: Array = {"cabinet": [a["cabinet"]], "table": [a["plinth"]], "hook": a["lockers"], "card_slot": a["time_cards"]}[what]
			var near := INF
			for s: Variant in spots:
				var q := view.call(&"_anchor_at", s) as Vector3
				near = minf(near, Vector2(q.x - mi.global_position.x, q.z - mi.global_position.z).length())
			t.check(near < 0.001, "%s: %s stands at its own place (%.3f off)" % [sd, what, near])
		t.eq(str(n), str({"hook": 4, "card_slot": 4, "table": 1, "cabinet": 1}), "%s: each as often as the rules have it" % sd)
		lv.free()
