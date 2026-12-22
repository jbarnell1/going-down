extends RefCounted
# PC1: the prison cells' furniture and the shop's as hand-made models (assets_src/blender/prison/build_prison.py),
# looks only. In every cell, mirrored or not, each thing stands where the prison records it: the bed under the player's
# sleeping place, the cabinet's door where F opens it, the pillow at the head; the shop's four windows line up with
# their cells, its goods behind SHOP and the files behind SKILLS, and nothing stands in a doorway or a window's glass.

const T = preload("res://tests/t.gd")
const PrisonView = preload("res://client/prison_view.gd")
const Prison = preload("res://sim/prison.gd")
const ModelBatch = preload("res://client/model_batch.gd")
const Models = preload("res://tests/test_clinic_models.gd")

const BUDGET := 8000
const PIECES: Array[String] = ["bunk", "locker", "wash", "shelf", "counter", "stock", "files", "stool"]

static func _prison() -> Level:
	var level := Level.new()
	level.build(PrisonView.plain_plan(), "prison")
	return level

## Every copy of a piece: its triangles in the world.
static func _copies(lv: Level, piece: String) -> Array:
	var out: Array = []
	for c: Node in lv.get_children():
		if not c is MultiMeshInstance3D or not String(c.name) in ["Prison_model_" + piece, "Prison_model_" + piece + "_m"]:
			continue
		var f := (c as MultiMeshInstance3D).multimesh.mesh.get_faces()
		for x: Transform3D in c.get_meta(&"places"):
			var w := PackedVector3Array()
			for p in f:
				w.append(x * p)
			out.append(w)
	return out

func test_each_piece_is_light_enough(t: T) -> void:
	for piece: String in PIECES:
		var m: Mesh = ModelBatch.model(PrisonView.MODEL_DIR % piece)[0]
		var n := m.get_faces().size() / 3
		t.check(n > 100 and n <= BUDGET, "%s: %d triangles, at most %d" % [piece, n, BUDGET])
		t.check(m.get_aabb().position.y > -0.002, "%s: nothing of it is under the floor" % piece)

## The mirrored copy is right side out: its faces look the way its corners say.
func test_the_mirrored_copies(t: T) -> void:
	for piece: String in PrisonView.CELL_MODELS:
		var a: Array = ModelBatch.mirrored(PrisonView.MODEL_DIR % piece).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var out := 0
		for i in range(0, ix.size(), 3):
			out += 1 if (v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]]).dot(n[ix[i]]) >= 0.0 else 0
		t.check(out * 3 > ix.size() * 0.98, "%s: %d of %d faces look outwards" % [piece, out, ix.size() / 3])

func test_every_cell_is_furnished(t: T) -> void:
	var lv := _prison()
	var view: RefCounted = lv.get_meta(&"prison")
	var d: RefCounted = lv.get_meta(&"prison_dressing")
	var beds := _copies(lv, "bunk")
	var lockers := _copies(lv, "locker")
	var shelves := _copies(lv, "shelf")
	var washes := _copies(lv, "wash")
	for row: Array in [["bunk", beds], ["locker", lockers], ["shelf", shelves], ["wash", washes]]:
		t.eq((row[1] as Array).size(), 8, "eight of the %s" % row[0])
	var bunks: Array[Rect2] = d.get("bunks")
	var centres: Array[Vector3] = view.get("bunk_centres")
	var doors: Array[Vector3] = view.get("cabinet_centres")
	for i in 8:
		var bed := _nearest(beds, centres[i])
		var b := Models._box(bed)
		t.check(bunks[i].grow(0.002).encloses(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)), "cell %d: the bed stands on its own footprint (%s in %s)" % [i + 1, b, bunks[i]])
		var top := 3.0 - Models._hit(bed, Vector3(centres[i].x, 3.0, centres[i].z), Vector3.DOWN)
		t.check(top > 0.48 and top < 0.56, "cell %d: the mattress is under the sleeper (%.3f m)" % [i + 1, top])
		# The cabinet: its door where the player opens it, facing the cell.
		var lk := _nearest(lockers, doors[i])
		var lb := Models._box(lk)
		t.check(absf(lb.get_center().x - doors[i].x) < 0.02 and lb.end.y < 2.05, "cell %d: the cabinet is behind its door's middle (%s, %s)" % [i + 1, lb, doors[i]])
		var into := signf(centres[i].z - lb.get_center().z) if absf(centres[i].z - lb.get_center().z) > 0.01 else 1.0
		var front := lb.end.z if into > 0.0 else lb.position.z
		t.check(absf(front - doors[i].z) < 0.10, "cell %d: its door is where F opens it (%.3f, %.3f)" % [i + 1, front, doors[i].z])
		t.check(not Rect2(lb.position.x, lb.position.z, lb.size.x, lb.size.z).grow(-0.002).intersects(bunks[i]), "cell %d: the cabinet keeps off the bed" % (i + 1))
	# Nothing in a doorway, and nothing through a wall: every corner of every piece is on the cell's side of its walls.
	var doorways: Array[AABB] = []
	for dd: Dictionary in lv.plan.doors:
		var a := lv.cell_center(0, int(dd.ax), int(dd.ay))
		var b := lv.cell_center(0, int(dd.bx), int(dd.by))
		var across := Vector3(absf(b.z - a.z), 0, absf(b.x - a.x)).normalized()
		var thru := (b - a).normalized().abs()
		doorways.append(AABB((a + b) * 0.5 - across * (Level.DOOR_W * 0.5) - thru * 0.5, across * Level.DOOR_W + thru + Vector3(0, Level.DOOR_H, 0)))
	for piece: String in PrisonView.CELL_MODELS:
		for f: PackedVector3Array in _copies(lv, piece):
			var b := Models._box(f)
			for o in doorways:
				t.check(not o.intersects(b), "a %s stands in no doorway (%s)" % [piece, b])
			var room := Rect2()
			for r: Dictionary in lv.plan.rooms:
				var rr := Rect2(int(r.x) * 2.0, int(r.y) * 2.0, int(r.w) * 2.0, int(r.h) * 2.0).grow(-PrisonView.T)
				if str(r.kind) == "closet" and rr.has_point(Vector2(b.get_center().x, b.get_center().z)):
					room = rr
			t.check(room.grow(0.001).encloses(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)), "a %s is inside its cell, off the walls' faces (%s in %s)" % [piece, b, room])
	# What the cell's record says lies on the bed or hangs on the wall is there, on that side of the cell.
	var looked := 0
	var pale := {}
	for r: Dictionary in d.get("records"):
		if not str(r.kind) in ["pillow", "blanket", "mug", "book", "mirror", "towel"]:
			continue
		var box: AABB = r.aabb
		if box.size.x < 0.02 or (str(r.kind) == "towel" and box.size.y < 0.1) or (str(r.kind) == "mug" and box.size.y < 0.05):
			continue
		looked += 1
		var where: Array = {"pillow": beds, "blanket": beds, "mirror": washes}.get(str(r.kind), shelves)
		var got := false
		for f: PackedVector3Array in where:
			for i in range(0, f.size(), 3):
				if box.grow(0.03).has_point((f[i] + f[i + 1] + f[i + 2]) / 3.0):
					got = true
					break
			if got:
				break
		t.check(got, "cell %d: the %s is where it is recorded" % [r.cell, r.kind])
		if str(r.kind) in ["pillow", "blanket"]:
			pale[r.kind] = float(pale.get(r.kind, 0.0)) + _luma_in(lv, "bunk", box) / 8.0
	t.check(float(pale.pillow) > float(pale.blanket) * 1.5, "the pale pillow is at the head, the grey blanket at the foot (%s)" % pale)
	t.check(looked >= 48, "%d recorded things looked at" % looked)
	lv.free()

## How light a piece's own picture is, on average, where its triangles lie in `box` (world).
static func _luma_in(lv: Level, piece: String, box: AABB) -> float:
	var got: Array = ModelBatch.model(PrisonView.MODEL_DIR % piece)
	var img: Image = (got[1] as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var sum := 0.0
	var n := 0
	for c: Node in lv.get_children():
		if not c is MultiMeshInstance3D or not String(c.name).begins_with("Prison_model_" + piece):
			continue
		var a := (c as MultiMeshInstance3D).multimesh.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for x: Transform3D in c.get_meta(&"places"):
			for i in range(0, ix.size(), 3):
				if box.has_point(x * ((v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0)):
					var at := (uv[ix[i]] + uv[ix[i + 1]] + uv[ix[i + 2]]) / 3.0
					sum += img.get_pixelv(Vector2i((at * Vector2(img.get_size())).clamp(Vector2.ZERO, Vector2(img.get_size() - Vector2i.ONE)))).get_luminance()
					n += 1
	return sum / maxf(1.0, n)

static func _nearest(copies: Array, at: Vector3) -> PackedVector3Array:
	var best := PackedVector3Array()
	var bd := INF
	for f: PackedVector3Array in copies:
		var c := Models._box(f).get_center()
		var dd := Vector2(c.x - at.x, c.z - at.z).length()
		if dd < bd:
			bd = dd
			best = f
	return best

func test_the_shop(t: T) -> void:
	var lv := _prison()
	var view: RefCounted = lv.get_meta(&"prison")
	var windows: Array[Vector3] = view.get("window_centres")
	var counters := _copies(lv, "counter")
	t.eq(counters.size(), 4, "a counter at every window")
	t.eq(_copies(lv, "stool").size(), 4, "a stool behind each")
	for i in 4:
		var f := _nearest(counters, windows[i])
		var b := Models._box(f)
		t.check(absf(b.get_center().x - windows[i].x) < 0.01 and absf(b.size.x - 1.965) < 0.01, "window %d: its counter is its own width under it (%s)" % [i + 1, b])
		t.check(absf(b.position.z - (windows[i].z - 0.404)) < 0.01 and absf(b.end.z - (windows[i].z + 0.32)) < 0.01, "window %d: its front is to the customer (%.3f to %.3f, the glass at %.2f)" % [i + 1, b.position.z, b.end.z, windows[i].z])
		var top := 1.5 - Models._hit(f, Vector3(windows[i].x + 0.3, 1.5, windows[i].z - 0.33), Vector3.DOWN)
		t.check(absf(top - 1.06) < 0.012, "window %d: the counter's top is at 1.06 m on the customer's side (%.3f)" % [i + 1, top])
		# Standing at the window you see through the glass to what is behind it.
		var eye := Vector3(windows[i].x + 0.35, 1.65, windows[i].z - 1.2)
		t.check(Models._hit(f, eye, Vector3(0, -0.05, 1).normalized()) == INF, "window %d: nothing but its bars before the glass" % (i + 1))
		# And through the speaking grille, between its bars.
		var grille := Vector3(windows[i].x, 1.58 + 0.015, windows[i].z)
		var hole := Vector3(windows[i].x, 1.60, windows[i].z - 1.2)
		t.check(Models._hit(f, hole, (grille - hole).normalized()) == INF, "window %d: the grille is open between its bars" % (i + 1))
		var box := AABB(Vector3(windows[i].x - 0.9, 1.2, windows[i].z - 0.35), Vector3(1.8, 1.1, 0.9))
		for other: String in ["stool", "stock", "files"]:
			for g: PackedVector3Array in _copies(lv, other):
				t.check(not Models._box(g).intersects(box), "window %d: no %s at the glass" % [i + 1, other])
		var kind := "stock" if Prison.SHOP_WINDOWS.has(i + 1) else "files"
		var behind := _nearest(_copies(lv, kind), windows[i])
		t.check(absf(Models._box(behind).get_center().x - windows[i].x) < 0.05, "window %d: the %s are behind it" % [i + 1, kind])
		t.check(Models._hit(behind, eye, Vector3(0, -0.05, 1).normalized()) < 3.2, "window %d: and in sight" % (i + 1))
	lv.free()
