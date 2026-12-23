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
