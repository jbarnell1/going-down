extends RefCounted
# MD4: the Arboretum's small landmarks, hides and storage as hand-made models (assets_src/blender/garden/build_garden.py),
# looks only. Every hide has its own model round the spot a player crouches on, off the wall behind it and open where the
# rules say you look out; every storage piece stands on its own footprint shut and open, and a slip found in one lies on
# something and under nothing; the fallen statue lies.
# (That the landmarks keep to their solids and nothing is brighter: test_arboretum_dress. That a camera in a hide is
# inside it and sees out: test_hide_inside.)

const T = preload("res://tests/t.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Findables = preload("res://sim/findables.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const View = preload("res://client/arboretum_view.gd")
const SearchView = preload("res://client/search_view.gd")
const ModelBatch = preload("res://client/model_batch.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Models = preload("res://tests/test_clinic_models.gd")

## The most triangles of each: the landmarks stand once on a floor, the rest up to a dozen times.
const BUDGET := {"statue": 14000, "fountain": 10000, "sundial": 6000, "sheds": 6000, "bandstand": 15000, "lodge": 13000, "aviary": 9000, "arch": 14000, "bench": 8000, "log": 9000, "shed": 4000,
	"shed_roof": 1000, "under": 2000, "potting": 4000, "potting_open": 4000, "seeds": 4000, "seeds_open": 4000,
	"chest": 4000, "chest_open": 5000, "bin": 4000, "bin_open": 5000}
## How far the wall behind each hide is from the spot a player crouches on (sim/arboretum.gd HIDE_SPEC), m.
const HIDES: Array[StringName] = [&"shed", &"bench", &"under", &"log"]
const SEEDS: Array[String] = ["lk1", "alpha", "night", "garden-1"]

static func _of(name: String) -> PackedVector3Array:
	return (ModelBatch.model(View.MODEL_DIR % name)[0] as Mesh).get_faces()

func test_each_piece_is_light_enough_and_stands_on_the_ground(t: T) -> void:
	for name: String in BUDGET:
		var f := _of(name)
		var n := f.size() / 3
		t.check(n >= 100 and n <= int(BUDGET[name]), "%s: %d triangles, at most %d" % [name, n, BUDGET[name]])
		var low := Models._box(f).position.y
		var lowest := 1.8 if name == "shed_roof" else 0.0
		t.check(low > lowest - 0.012 and low < lowest + 0.1, "%s stands on the ground (its lowest point %.3f m)" % [name, low])

## This is the darkest floor: nothing modelled is drawn paler than the gravel (0.33 of the light), and nothing is lost.
func test_each_piece_is_dark_enough(t: T) -> void:
	for name: String in BUDGET:
		var c := View._mean(name)
		var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
		t.check(l > 0.008 and l < 0.2, "%s throws back %.3f of the light" % [name, l])
		# (In a hide its own boards are a hand from the eye, in the player's near light: a pale edge burns out there.)
		var top: float = View._model_top[name]
		var most := 0.12 if StringName(name) in HIDES else 0.3
		t.check(top < most, "%s: its palest parts throw back %.3f, at most %.2f" % [name, top, most])

func test_a_hide_keeps_off_the_wall_behind_it(t: T) -> void:
	for kind: StringName in HIDES:
		var b := Models._box(_of(String(kind)))
		var wall := float(Arboretum.HIDE_SPEC[kind][3]) / 100.0
		t.check(-b.position.z < wall, "%s: its back is %.3f m behind the player, the wall %.2f m" % [kind, -b.position.z, wall])
		t.check(b.size.x < 1.9 and b.end.z < 0.46, "%s: %.2f m across, %.2f m out in front" % [kind, b.size.x, b.end.z])

func test_every_hide_and_landmark_on_a_floor_has_its_model(t: T) -> void:
	var buildings := {}
	var lodge_sheds := 0
	for seed_: String in SEEDS:
		var plan := Arboretum.generate_arboretum(seed_, 5)
		var level := Level.new()
		level.build(PlanDump.dump(plan, Run.car_geometry(plan)), plan.seed, plan)
		var view: Node = level.get_meta(&"arboretum")
		var stood := {}
		for c: Node in view.get_children():
			if String(c.name).begins_with("Model_"):
				stood[String(c.name)] = c
		var looked := 0
		for p in Furniture.pieces_for(plan):
			if not p.kind in HIDES and not p.kind in [&"fountain", &"statue", &"sundial", &"arch"]:
				continue
			looked += 1
			var key := "Model_%s_%d_%d" % [p.kind, p.x, p.y]
			if not t.check(stood.has(key), "%s: the %s at %d, %d has its model" % [seed_, p.kind, p.x, p.y]):
				continue
			var mi: MeshInstance3D = stood[key]
			t.check(mi.mesh == ModelBatch.model(View.MODEL_DIR % p.kind)[0], "%s: %s is drawn as itself" % [seed_, key])
			if p.kind in HIDES:
				var f := Vector3(Furniture.dir_vec(p.facing).x, 0, Furniture.dir_vec(p.facing).y)
				t.check((mi.basis * Vector3(0, 0, 1)).distance_to(f) < 0.001, "%s: %s opens the way it is used from" % [seed_, key])
			if p.kind == &"shed":
				t.check(stood.has("Model_shed_roof_%d_%d" % [p.x, p.y]), "%s: %s has its roof" % [seed_, key])
		# The buildings: each its own model in the middle of its cell, the lodge's front away from the hide against it.
		for l in Arboretum.garden_of(plan).landmarks:
			if l.building < 0 or not l.kind in [&"bandstand", &"lodge", &"aviary", &"sheds"]:
				continue
			buildings[l.kind] = true
			var mid := Vector3((l.building % Arboretum.W) * 2.0 + 1.0, 0, (l.building / Arboretum.W) * 2.0 + 1.0)
			var key := "Model_%s_%d_%d" % [l.kind, roundi(mid.x * 100.0), roundi(mid.z * 100.0)]
			if not t.check(stood.has(key), "%s: the %s has its model (%s)" % [seed_, l.kind, key]) or l.kind != &"lodge":
				continue
			var front := (stood[key] as Node3D).basis * Vector3(0, 0, 1)
			for p in Furniture.pieces_for(plan):
				var to := Vector3(p.x / 100.0, 0, p.y / 100.0) - mid
				if p.kind == &"shed" and to.length() < 1.6:
					lodge_sheds += 1
					t.check(front.dot(to.normalized()) < -0.9, "%s: the lodge's windows look away from the shed against it (%s, %s)" % [seed_, front, to])
		t.check(looked >= 10, "%s: %d hides and small landmarks looked at" % [seed_, looked])
		level.free()
	t.check(lodge_sheds >= 2, "%d lodges with a hide shed against them were looked at" % lodge_sheds)
	t.eq(buildings.size(), 4, "the bandstand, the lodge, the aviary and the shed row were all seen (%s)" % [buildings.keys()])

## Lying down, in pieces: past the plinth nothing of the figure is higher than a knee but the one arm, and on the plinth
## nothing is left above the ankles.
func test_the_statue_lies(t: T) -> void:
	var f := _of("statue")
	var body := 0.0
	var arm := 0.0
	var arm_box := AABB()
	var plinth := 0.0
	for v in f:
		if v.x < -0.08:
			plinth = maxf(plinth, v.y)
		elif v.y > 0.44:
			arm = maxf(arm, v.y)
			arm_box = AABB(v, Vector3.ZERO) if arm_box.size == Vector3.ZERO and arm_box.position == Vector3.ZERO else arm_box.expand(v)
		else:
			body = maxf(body, v.y)
	t.check(plinth > 0.95 and plinth < 1.25, "the plinth and what is left on it end at %.2f m" % plinth)
	t.check(arm > 0.55 and arm < 0.85, "the raised hand ends at %.2f m" % arm)
	t.check(arm_box.size.x < 0.16 and arm_box.size.z < 0.18, "nothing but an arm is raised (%s)" % arm_box)

# --- POL6: the rose arch is found from across the garden; the aviary's door is ajar -------------------------------------

## What of the arch is painted pale over a head's height (m2 of surface, its picture as the garden shows it), and its box
## over and under that height.
static func _arch_top() -> Dictionary:
	var made := ModelBatch.model(View.MODEL_DIR % "arch")
	var a: Array = (made[0] as Mesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var img := (made[1] as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var tint := (View.MODEL_TINTS.get("arch", View.TINT_WOOD) as Color).srgb_to_linear()
	var pale := 0.0
	var over := 0.0
	var under := 0.0
	for i in range(0, ix.size(), 3):
		var p := [v[ix[i]], v[ix[i + 1]], v[ix[i + 2]]]
		var mid: Vector3 = (p[0] + p[1] + p[2]) / 3.0
		if mid.y < 2.2:
			under = maxf(under, absf(mid.x))
			continue
		over = maxf(over, absf(mid.x))
		var at := (uv[ix[i]] + uv[ix[i + 1]] + uv[ix[i + 2]]) / 3.0
		var c := img.get_pixel(clampi(int(at.x * img.get_width()), 0, img.get_width() - 1), clampi(int(at.y * img.get_height()), 0, img.get_height() - 1))
		if (c.srgb_to_linear() * tint).get_luminance() > 0.12:
			pale += (p[1] - p[0]).cross(p[2] - p[0]).length() * 0.5
	return {"pale": pale, "over": over, "under": under}

func test_the_rose_arch_is_known_by_its_top(t: T) -> void:
	var d := _arch_top()
	t.check(d["over"] > 1.0 and d["under"] < 0.76, "it is wide at the top and narrow below (%.2f and %.2f m to a side)" % [d["over"], d["under"]])
	t.check(d["pale"] > 1.0, "its top carries pale roses (%.2f m2 of them)" % d["pale"])
	t.note("pale over a head's height: %.2f m2" % d["pale"])
	var f := _of("arch")
	var shut := 0
	for x: float in [-0.25, 0.0, 0.25]:
		for y: float in [1.6, 1.8, 2.0, 2.2]:
			shut += int(Models._hit(f, Vector3(x, y, 1.0), Vector3(0, 0, -1)) < 2.0)
	t.check(shut <= 1, "between its gates and its round top one sees through it (%d of 12 rays stopped)" % shut)

## The trees off the arch's open sides hang no leaf lower than ARCH_LEAVES, so none of them is before its crown; the trunks are
## the rules', the same with it and without.
func test_no_leaves_hang_before_the_rose_arch(t: T) -> void:
	var met := [0, 0]
	var rays := 0
	var gardens := 0
	for k in (12 if t.quick else 30):
		var plan := Arboretum.generate_arboretum("arch-%d" % k, 5)
		var arch: Arboretum.Landmark = null
		for l in Arboretum.garden_of(plan).landmarks:
			if l.kind == &"arch":
				arch = l
		if arch == null:
			continue
		gardens += 1
		var at := Vector3((arch.x + 1) * 2.0, 0, (arch.y + 1) * 2.0)
		var trunks := ["", ""]
		for low in 2:
			View.arch_trees_low = low == 1
			View.recording = true
			var level := Level.new()
			level.build(PlanDump.dump(plan, Run.car_geometry(plan)), plan.seed, plan)
			View.recording = false
			View.arch_trees_low = false
			var leaves := PackedVector3Array()
			var feet := PackedStringArray()
			var hung := 0
			for r: Array in (level.get_meta(&"arboretum") as Node).get(&"records"):
				if String(r[0]) != "":   # (the thicket's own cards and the landmarks' ivy carry their tags)
					continue
				var least := minf(r[2].y, minf(r[3].y, r[4].y))
				if r[1] == "bark" and least < 2.0:
					feet.append("%s%s%s" % [r[2], r[3], r[4]])
				if r[1] != "leaf" and r[1] != "thicket":
					continue
				for c in 3:
					leaves.append(r[2 + c])
				if least < View.ARCH_LEAVES - 0.01:
					var d: Vector3 = (r[2] + r[3] + r[4]) / 3.0 - at
					hung += int(Vector2(d.x, d.z).length() < 6.5 and absf(d.z) > absf(d.x))
			trunks[low] = "".join(feet).md5_text()
			if low == 0:
				t.eq(hung, 0, "arch-%d: no tree's leaves hang before it" % k)
			if leaves.is_empty():
				level.free()
				continue
			var tm := TriangleMesh.new()
			tm.create_from_faces(leaves)
			for y in Arboretum.H:
				for x in Arboretum.W:
					var eye := Vector3(x * 2.0 + 1.0, 1.6, y * 2.0 + 1.0)
					var d := Vector2(eye.x - at.x, eye.z - at.z)
					if Floor.cell_at(plan, 0, x, y) == Floor.VOID or d.length() < 6.0 or d.length() > 9.0 or absf(d.y) < absf(d.x):
						continue
					for i in 7:
						for j in 4:
							rays += low
							met[low] += int(not tm.intersect_segment(eye, at + Vector3(-1.05 + 0.35 * i, 2.45 + 0.28 * j, 0)).is_empty())
			level.free()
		t.eq(trunks[0], trunks[1], "arch-%d: every trunk stands where it stood" % k)
	t.note("%d gardens: from 6 to 9 m off its open sides the trees' leaves are before %d of %d points of its crown, %d with trees as elsewhere" % [gardens, met[0], rays, met[1]])
	t.check(gardens >= 5 and met[1] > 100 and met[0] * 4 < met[1], "the leaves are out of the way (%d and %d of %d)" % [met[0], met[1], rays])

## The aviary's door: its free edge hangs 15 to 20 cm off the post it would shut against, outward. (The door is on the model's
## corner at -x, +z; round the cage every upright stands 0.9 m from the middle, so what is farther out is the door.)
func test_the_aviarys_door_is_ajar(t: T) -> void:
	var corner := Vector2(-1, 1).normalized()
	var side := Vector2(1, 1).normalized()
	var free_edge := Vector2.ZERO
	var out := -INF
	for v in _of("aviary"):
		var p := Vector2(v.x, v.z)
		if v.y > 0.6 and v.y < 1.7 and p.dot(corner) > 0.5 and p.dot(corner) > out:
			out = p.dot(corner)
			free_edge = p
	var posts: Array[Vector2] = []
	for s: float in [-1.0, 1.0]:
		posts.append(corner.rotated(s * deg_to_rad(18.0)) * 0.9)
	# It is hinged on the farther post.
	var gap := minf(free_edge.distance_to(posts[0]), free_edge.distance_to(posts[1]))
	t.check(gap > 0.15 and gap < 0.21 and free_edge.length() > 0.93, "it stands %.3f m ajar (its edge at %s, %.2f along)" % [gap, free_edge, free_edge.dot(side)])

func _storage() -> Dictionary:
	var out := {}
	for k in 12:
		var plan := Arboretum.generate_arboretum("md4-%d" % k, 5)
		for p in Findables.spots_for(plan, "", -1, true):
			if not out.has(p.kind):
				out[p.kind] = p
		if out.size() == 4:
			break
	return out

func test_storage_shut_and_open(t: T) -> void:
	var got := _storage()
	t.eq(got.size(), 4, "the four kinds of storage")
	for kind: StringName in got:
		var p: Furniture.Piece = got[kind]
		var foot := Rect2(p.foot.position.x / 100.0, p.foot.position.y / 100.0, p.foot.size.x / 100.0, p.foot.size.y / 100.0)
		var shut := SearchView._garden_storage(p)
		t.check(shut.has_node("Shut"), "%s: what is hidden when it is opened" % kind)
		var b := Models._box(Models._faces(shut))
		t.check(foot.grow(0.065).encloses(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)), "%s shut stands on its footprint (%s on %s)" % [kind, b, foot])
		var open := SearchView._open_node(p, true)
		var slip := open.get_node("Slip") as MeshInstance3D
		var here := open.transform * slip.transform
		open.remove_child(slip)
		var of := Models._faces(open)
		t.check(of != Models._faces(shut), "%s: it looks opened" % kind)
		var up := 0
		var lies := 0
		for c: Vector2 in [Vector2.ZERO, Vector2(-0.07, -0.10), Vector2(0.07, -0.10), Vector2(-0.07, 0.10), Vector2(0.07, 0.10)]:
			var at := here * Vector3(c.x, 0.003, c.y)
			if Models._hit(of, at, Vector3.UP) == INF:
				up += 1
			if Models._hit(of, at, Vector3.DOWN) < 0.075:
				lies += 1
		t.check(up >= 4, "%s: the slip lies open to the eye (%d of 5 points)" % [kind, up])
		t.check(lies >= 2, "%s: the slip lies on something (%d of 5 points)" % [kind, lies])
		slip.free()
		shut.free()
		open.free()
