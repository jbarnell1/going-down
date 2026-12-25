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

## POL6: the cabinet's three cables end in collars on a box on the wall, none in the air: over the head, whatever is black
## and round stops short of the wall behind something that is not.
func test_the_cabinets_cables_go_into_the_wall(t: T) -> void:
	var f := (ModelBatch.model(View.MODELS + "cabinet.glb")[0] as Mesh).get_faces()
	var on_wall := Array(f).filter(func(p: Vector3) -> bool: return p.y > 1.72 and p.z < 0.021)
	t.check(not on_wall.is_empty(), "something is on the wall over it")
	if on_wall.is_empty():
		return
	var box := AABB(on_wall[0], Vector3.ZERO)
	for p: Vector3 in on_wall:
		box = box.expand(p)
	t.check(box.size.x > 0.55 and box.size.y > 0.06 and box.position.z < 0.001, "a box on the wall takes them (%s)" % box)
	var tm := TriangleMesh.new()
	tm.create_from_faces(f)
	for x: float in [-0.2, 0.0, 0.2]:
		# From before and above, down to the wall where the cable goes in: it meets the cable or its collar, never the wall.
		for dx: float in [-0.022, 0.0, 0.022]:
			var hit := tm.intersect_segment(Vector3(x + dx, 1.86, 0.30), Vector3(x + dx, 1.775, 0.0))
			t.check(not hit.is_empty() and (hit["position"] as Vector3).z > 0.019, "the cable at %.1f goes into its collar (%s)" % [x, hit.get("position", "nothing met")])

## POL6: a coat peg is told from across the landing: pale knobs on a dark board, three of them, the longest well off the wall.
const KNOBS: Array[Vector3] = [Vector3(0, 0.066, 0.123), Vector3(-0.08, -0.026, 0.088), Vector3(0.08, -0.026, 0.088)]   # (build_station.py hook)
func test_a_peg_reads_as_a_peg(t: T) -> void:
	var made := ModelBatch.model(View.MODELS + "hook.glb")
	var a: Array = (made[0] as Mesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var img := (made[1] as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var knobs := {}
	var pale := 0.0
	var np := 0
	var dark := 0.0
	var nd := 0
	for i in range(0, ix.size(), 3):
		var mid := (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0
		var at := (uv[ix[i]] + uv[ix[i + 1]] + uv[ix[i + 2]]) / 3.0
		var lum := img.get_pixel(clampi(int(at.x * img.get_width()), 0, img.get_width() - 1), clampi(int(at.y * img.get_height()), 0, img.get_height() - 1)).get_luminance()
		var k := KNOBS.find_custom(func(p: Vector3) -> bool: return p.distance_to(mid) < 0.022)
		if k >= 0:
			knobs[k] = true
			pale += lum
			np += 1
		elif mid.z < 0.027 and mid.z > 0.015 and absf(mid.y) < 0.13 and absf(mid.x) < 0.13 and absf(mid.x) > 0.03 and mid.y < 0.09:
			dark += lum
			nd += 1
	t.eq(knobs.size(), 3, "three knobs")
	t.check(np > 40 and nd > 1 and pale / maxf(1, np) > dark / maxf(1, nd) + 0.3, "pale on dark (%.2f on %.2f)" % [pale / maxf(1, np), dark / maxf(1, nd)])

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

# --- the turbine and the crane -------------------------------------------------------------------------------------------

## The turbine stands with its back on the end wall in the middle of the hall, on the floor, inside the box the rules keep
## for it (2.5 m wide, 2.75 m deep from the wall's line); its wheel looks down the hall at the lift, pale enough to be
## made out from there, and three of its blades are gone.
func test_the_turbine_stands_in_its_box_and_looks_at_the_lift(t: T) -> void:
	for sd: String in ["dr6", "md7-1", "md7-2", "md7-3"]:
		var plan := Station.generate_station(sd, 7)
		var lv := Dress._built(plan)
		var view := Dress._view(lv)
		var node: Node3D = (view.get(&"dresser") as Node).get(&"rotor_node")
		var box: AABB = node.get_meta(&"bounds")
		var hall: Rect2 = Dress._rects(lv)[0]
		var mid := hall.get_center().x
		var keep := AABB(Vector3(mid - 1.25, 0.0, hall.position.y), Vector3(2.5, 2.6, 2.75)).grow(0.001)
		t.check(keep.encloses(box), "%s: %s to %s stays in %s" % [sd, box.position, box.end, keep])
		t.check(absf(box.position.y) < 0.001 and box.position.z - hall.position.y < 0.1, "%s: on the floor and against the wall" % sd)
		var mi: MeshInstance3D = node.get_child(0)
		var img := (ModelBatch.model("res://assets/props/station/turbine.glb")[1] as Texture2D).get_image()
		img.decompress()
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var pale := 0.0
		var n := 0
		var steps := {}
		for i in v.size():
			var p := mi.transform * v[i]
			var r := Vector2(p.x - mid, p.y - 1.40)
			if r.length() > 0.55 and r.length() < 1.03 and p.z > hall.position.y + 2.05 and p.z < hall.position.y + 2.40:
				var c := img.get_pixel(clampi(int(uv[i].x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv[i].y * img.get_height()), 0, img.get_height() - 1))
				pale += c.srgb_to_linear().get_luminance()
				n += 1
				if r.length() > 0.98:
					steps[roundi(rad_to_deg(r.angle()) / 5.0)] = true
		t.check(n > 200 and pale / maxf(1.0, n) > 0.2, "%s: the wheel toward the lift is pale (%.2f over %d points)" % [sd, pale / maxf(1.0, n), n])
		t.check(steps.size() > 25, "%s: its blades go all round (%d of 72 steps have a tip)" % [sd, steps.size()])
		lv.free()

func test_the_crane_reaches_from_runway_to_runway(t: T) -> void:
	var lv := Dress._built(Station.generate_station("dr6", 7))
	var view := Dress._view(lv)
	var hall: Rect2 = Dress._rects(lv)[0]
	var crane := view.find_child("Station_crane_sdr6", true, false) as MeshInstance3D
	var box := crane.transform * crane.get_aabb()
	t.check(box.position.x > hall.position.x + 0.1 and box.end.x < hall.end.x - 0.1, "it is clear of both walls (%.2f to %.2f)" % [box.position.x, box.end.x])
	t.check(box.position.x < hall.position.x + 0.5 and box.end.x > hall.end.x - 0.5, "and hangs under both runways")
	t.check(box.end.y < 3.2, "it stays under the ceiling (%.2f)" % box.end.y)
	lv.free()

func test_they_go_dark_in_the_cut(t: T) -> void:
	var lv := Dress._built(Station.generate_station("dr6", 7))
	var view := Dress._view(lv)
	var node: Node3D = (view.get(&"dresser") as Node).get(&"rotor_node")
	var crane := view.find_child("Station_crane_sdr6", true, false) as MeshInstance3D
	var seen := []
	for p: int in [0, 1]:
		view.call(&"set_power", p)
		view.call(&"_apply")
		for mi: MeshInstance3D in [node.get_child(0), crane]:
			seen.append(float((mi.material_override as ShaderMaterial).get_shader_parameter("emit")))
	t.check(seen[0] > 0.3 and seen[1] > 0.1 and seen[2] < 0.001 and seen[3] < 0.001, "both show nothing of themselves when the power is cut: %s" % str(seen))
	# With the mains on but the lamps nearly out (a dark floor, a blink) the wheel goes down with them.
	view.call(&"set_power", 0)
	lv._level = 0.09
	view.call(&"_apply")
	var dim := float(((node.get_child(0) as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("emit"))
	t.check(dim < 0.25, "and the turbine goes down with the lamps (%.2f at a level of 0.09)" % dim)
	lv.free()

## From the lift one sees the end of the hall: the lamps over it do not go out with the player's distance, and those
## nearer do, as everywhere.
func test_the_halls_end_is_lit_from_the_lift(t: T) -> void:
	for sd: String in ["dr6", "md7-1", "md7-2"]:
		var lv := Dress._built(Station.generate_station(sd, 7))
		var view := Dress._view(lv)
		var hall: Rect2 = Dress._rects(lv)[0]
		var lift: Vector3 = view.get(&"anchors")["lift_door"]
		var at_end := 0
		var near := 0
		var lights: Array = lv.main_lights.duplicate()
		for d: Dictionary in view.get(&"lamps"):
			lights.append(d["light"])
		for l: Light3D in lights:
			var seen := l.distance_fade_begin > l.position.distance_to(lift)
			if hall.has_point(Vector2(l.position.x, l.position.z)) and l.position.z < hall.position.y + View.END_LIT:
				at_end += 1
				t.check(seen, "%s: the lamp at %s is drawn from the lift, %.0f m off" % [sd, l.position, l.position.distance_to(lift)])
			else:
				near += int(l.distance_fade_begin < 25.0)
		t.check(at_end >= 2 and at_end <= 6 and near > 10, "%s: %d lamps burn at the hall's end; the other %d fade with distance" % [sd, at_end, near])
		lv.free()
