extends RefCounted
## PERF1: frame-rate guards. Looks and sounds only; nothing here reads or changes a rule.
##  - Every place's drawn floor, built headless for one fixed seed, stays inside a budget of nodes, meshes, lights and
##    shadowed lights (a margin above what it was on 5 Dec 2026), so a later change cannot quietly double a floor.
##  - The Hanging Ward's wind (client/dangers/gusts_view.gd): its muffled copy is made from one copy of the wind's
##    samples (it was 1.4 s, every sample reading a fresh copy of the whole buffer), it is exactly the two-pole
##    low-pass of the wind, and prewarm() (called as the Ward's scene is made behind the shut doors) leaves build()
##    nothing to make.
##  - The Recreation Room's plates (client/recreation/rec_view.gd plate_for): made once per machine and data, the
##    same as Recreation.plate_of.
## The numbers it was built against: tools/perf_floors.mjs, notes in .local/reviews/perf1 (private).

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Clinic = preload("res://sim/clinic.gd")
const Annex = preload("res://sim/annex.gd")
const Playroom = preload("res://sim/playroom.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Station = preload("res://sim/station.gd")
const PrisonView = preload("res://client/prison_view.gd")
const WardFloor = preload("res://client/ward/floor.gd")
const GustsView = preload("res://client/dangers/gusts_view.gd")
const Gusts = preload("res://sim/dangers/gusts.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const Recreation = preload("res://sim/recreation.gd")

const SEED := "perf1"
const WARD_SEED := 270732579

## Per place: [nodes, mesh instances, lights, shadowed lights] of the floor as drawn (Level.build; the Ward's own scene
## with its figure), built headless for seed "perf1" (the Ward: 270732579). Measured on 5 Dec 2026, then about 20 % added
## (shadowed lights: exactly today's, they cost the most). Today:
##   prison 104/84/19/0, clinic 1236/853/210/0, annex 992/852/139/0, playroom 1950/1849/99/0,
##   arboretum 499/477/10/0, reactor 326/218/37/0, ward 4489/2056/50/0.
## A change that needs more must say why and raise its number here.
##   Annex, 21 Dec 2026 (MD2): its near four hundred pieces of furniture are models, batched by kind within 16 m
##   (client/annex_view.gd BATCH; one draw each was 1378/1238), where they were boxes inside the 8 m chunks: 1212/1072
##   for 1000/860. Three runs in the game: about 5 in 100 slower (286 against 301 frames a second).
const BUDGET := {
	"prison": [125, 101, 23, 0],
	"clinic": [1485, 1025, 252, 0],
	# SK1, the second skeleton: measured 1553/1095/208/0 on this seed, then the same 20 %. Over ten seeds it draws fewer
	# than the first (1546/1029 against 1651/1062 on floor 1): "perf1" is a small floor on the first, a full one on it.
	"clinic spine": [1865, 1315, 250, 0],
	"annex": [1270, 1125, 167, 0],
	"playroom": [2340, 2220, 119, 0],
	"arboretum": [600, 573, 12, 0],
	"reactor": [392, 262, 45, 0],
	"ward": [5390, 2470, 60, 0],
}

static func _count(root: Node, out: Array) -> void:
	out[0] += 1
	if root is MeshInstance3D or root is MultiMeshInstance3D:
		out[1] += 1
	if root is Light3D:
		out[2] += 1
		if (root as Light3D).shadow_enabled:
			out[3] += 1
	for c: Node in root.get_children():
		_count(c, out)

static func _level_counts(plan: Dictionary, seed_: String, fp: RefCounted) -> Array:
	var level := Level.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(level)
	if fp != null:
		level.build(plan, seed_, fp)
	else:
		level.build(plan, seed_)
	var out := [0, 0, 0, 0]
	_count(level, out)
	level.get_parent().remove_child(level)
	level.free()
	return out

static func _plan_counts(fp: Floor.FloorPlan) -> Array:
	return _level_counts(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)

static func counts(place: String) -> Array:
	match place:
		"prison":
			return _level_counts(PrisonView.plain_plan(), "prison", null)
		"clinic":
			return _plan_counts(Clinic.generate_clinic(SEED, 1))
		"clinic spine":
			return _plan_counts(Clinic.generate_clinic(SEED, 1, 0, 0, Clinic.SPINE))
		"annex":
			return _plan_counts(Annex.generate_annex(SEED, 3))
		"playroom":
			return _plan_counts(Playroom.generate_playroom(SEED, 4))
		"arboretum":
			return _plan_counts(Arboretum.generate_arboretum(SEED, 5))
		"reactor":
			return _plan_counts(Station.generate_station(SEED, 7))
		"ward":
			var w := WardFloor.new()
			w.setup(WARD_SEED, ResourceLoader.exists(WardFloor.View.RIGGER_PATH), 0, [])
			(Engine.get_main_loop() as SceneTree).root.add_child(w)
			var out := [0, 0, 0, 0]
			_count(w, out)
			w.get_parent().remove_child(w)
			w.free()
			return out
	return []

func test_every_floor_stays_inside_its_budget(t: T) -> void:
	var names := ["nodes", "meshes", "lights", "shadowed lights"]
	for place: String in BUDGET:
		var got := counts(place)
		var cap: Array = BUDGET[place]
		t.note("%s: %s" % [place, got])
		t.eq(got.size(), 4, "%s: counted" % place)
		for k in mini(got.size(), 4):
			t.check(int(got[k]) <= int(cap[k]), "%s: %d %s, budget %d" % [place, int(got[k]), names[k], int(cap[k])])
		# A floor that builds nothing is no floor (the counter itself works).
		t.check(got.size() == 4 and int(got[0]) > 50, "%s: the floor was built (%s nodes)" % [place, got[0] if got.size() > 0 else "no"])

func test_the_muffled_wind_is_quick_and_exactly_the_low_passed_wind(t: T) -> void:
	# Values no floor uses, so nothing is cached yet; the wind first, then the muffled copy is timed alone.
	var rise := 2.37
	var sway := 3.11
	var wind := GustsView.wind(rise, sway)
	var us := Time.get_ticks_usec()
	var muffled := GustsView.muffled(rise, sway)
	var ms := (Time.get_ticks_usec() - us) / 1000.0
	# 13 ms here on the owner's PC; 1450 ms before (a copy of the whole buffer at every sample).
	t.check(ms < 400.0, "the muffled wind is made in %.0f ms (under 400)" % ms)
	var src := wind.data
	var c := 1.0 - exp(-TAU * GustsView.MUFFLED_CUTOFF_HZ / GustsView.RATE)
	var l1 := 0.0
	var l2 := 0.0
	# Samples held as 32-bit floats between steps, as the view holds them.
	var xs := PackedFloat32Array()
	xs.resize(src.size() / 2)
	for i in xs.size():
		xs[i] = src.decode_s16(i * 2) / 32767.0
	var ys := PackedFloat32Array()
	ys.resize(xs.size())
	for i in xs.size():
		l1 += c * (xs[i] - l1)
		l2 += c * (l1 - l2)
		ys[i] = l2
	var want := PackedByteArray()
	want.resize(src.size())
	for i in ys.size():
		want.encode_s16(i * 2, int(clampf(ys[i], -1.0, 1.0) * 32767.0))
	t.check(muffled.data == want, "the muffled wind is the wind through two poles at the muffled cutoff, sample for sample")

func test_prewarm_leaves_the_ward_doors_nothing_to_make(t: T) -> void:
	var rise := Gusts.rise_secs(null)
	var sway := Gusts.sway_secs(null)
	GustsView.prewarm(rise, sway)
	t.check(GustsView.prewarmed(rise, sway), "after prewarm every gust sound for the rules' rise and sway is made")
	t.check(GustsView.wind(rise, sway) == GustsView.wind(rise, sway), "build() reads the made wind (the same stream)")

func test_the_rec_plates_are_made_once_and_match_the_rules(t: T) -> void:
	for name: StringName in Recreation.data_bays():
		var a := RecView.plate_for(name)
		var b := RecView.plate_for(name)
		t.check(is_same(a, b), "%s: the second frame reads the same plate, not a new one" % name)
		t.eq(JSON.stringify(a), JSON.stringify(Recreation.plate_of(name)), "%s: the plate is the rules' own" % name)

func test_the_ward_makes_its_wind_behind_the_shut_doors(t: T) -> void:
	# client/main.gd _enter_ward_floor (the Ward's scene, made while the doors are shut) asks for the wind with the rules'
	# own rise and sway, so the doors' frame finds it made (it was a 1.8 s freeze there).
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	var at := src.find("func _enter_ward_floor(")
	var end := src.find("\nfunc ", at + 10)
	var body := src.substr(at, end - at) if at >= 0 and end > at else ""
	t.check(body.contains("GustsViewScript.prewarm(GustsSim.rise_secs(tuning), GustsSim.sway_secs(tuning))"),
		"the Ward's scene makes the wind for the rules' rise and sway")
