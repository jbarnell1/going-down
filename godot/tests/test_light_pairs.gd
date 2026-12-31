extends RefCounted
## LT1: the floors' lamps hold steady as the player walks. The Compatibility renderer lights each
## mesh with at most `rendering/limits/opengl/max_lights_per_object` lights of each type, the first ones
## paired with it, in no useful order; a mesh that meets more loses some of them, and which ones
## changes as lights change (a carried lamp moving each frame). That was the Clinic's dark circles.

const T = preload("res://tests/t.gd")
const Shade = preload("res://client/clinic_shade.gd")
const Plans = preload("res://tests/plans.gd")
const Clinic = preload("res://sim/clinic.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const Playroom = preload("res://sim/playroom.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Station = preload("res://sim/station.gd")
const PrisonView = preload("res://client/prison_view.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const LampCut = preload("res://client/lamp_cut.gd")
const WallDress = preload("res://client/clinic_dress.gd")
const FloorDress = preload("res://client/clinic_floor_dress.gd")
const PlayroomFloorDress = preload("res://client/playroom_floor_dress.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const WardView = preload("res://client/ward/view.gd")
const WardLayout = preload("res://sim/ward/layout.gd")

## Slots kept free on every mesh for the crew's carried lamps (spots) and the Flare/glow sticks (omnis).
const HEADROOM := 4
## Floors where a patch met too many before it was cut (tools/lamp_survey.gd cut=0): a Playroom of floor 4, and a
## Clinic of floor 1 whose wall dressing does.
const PLAYROOM_OVER := 14
const DRESS_OVER := 30

func _cap() -> int:
	return int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object"))

func _built(fp: Variant, shadows := true) -> Level:
	var level := Level.new()
	level.shadows = shadows
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

func _check_pairs(t: T, what: String, level: Level) -> void:
	var r := pair_counts(level)
	var room := _cap() - HEADROOM
	t.check(r.worst_spot <= room and r.worst_omni <= room,
		"%s: every mesh meets at most %d lamps of a kind (worst %d spots on %s, %d omnis on %s; %d lamps)" % [what, room, r.worst_spot, r.spot_mesh, r.worst_omni, r.omni_mesh, r.spots + r.omnis])
	level.free()

func test_clinic_meshes_meet_few_enough_lamps(t: T) -> void:
	for sd: String in ["alpha", "beta", "night-1", "lt1-4"]:
		for depth: int in [1, 3]:
			_check_pairs(t, "the Clinic %s/%d" % [sd, depth], _built(Clinic.generate_clinic(sd, depth)))

func test_other_floors_meet_few_enough_lamps(t: T) -> void:
	for sd: String in ["alpha", "beta"]:
		_check_pairs(t, "the Annex " + sd, _built(AnnexPlan.generate_annex(sd, 3)))
		_check_pairs(t, "the Playroom " + sd, _built(Playroom.generate_playroom(sd, 4)))
		_check_pairs(t, "the Arboretum " + sd, _built(Arboretum.generate_arboretum(sd, 5)))
		_check_pairs(t, "the Reactor " + sd, _built(Station.generate_station(sd, 7)))
	var prison := Level.new()
	prison.shadows = true
	prison.build(PrisonView.plain_plan(), "prison")
	_check_pairs(t, "the Prison", prison)
	# G1: the prison with the Recreation Room (on in the game's rooms).
	var rec := Level.new()
	rec.shadows = true
	rec.build(PrisonView.plain_plan(true), "prison")
	_check_pairs(t, "the Prison with the Recreation Room", rec)

func test_upper_lamps_leave_the_storey_below_alone(t: T) -> void:
	var level := _built(Clinic.generate_clinic("alpha", 3))
	var upper := 0
	var over_opening := 0
	var ok := true
	for l: Light3D in level.main_lights:
		if l.position.y < Level.LH:
			ok = ok and (l.light_cull_mask & Level.LOWER_LAYER) != 0
			continue
		var k := level.kind(1, int(floor(l.position.x / Level.S)), int(floor(l.position.z / Level.S)))
		if k == "atriumOpen" or k == "stair":
			over_opening += 1
			ok = ok and (l.light_cull_mask & Level.LOWER_LAYER) != 0
		else:
			upper += 1
			ok = ok and (l.light_cull_mask & Level.LOWER_LAYER) == 0
	t.check(upper > 10 and over_opening > 0, "the floor has upper lamps (%d) and lamps over the atrium (%d)" % [upper, over_opening])
	t.check(ok, "an upper lamp skips the storey below; a lamp over an opening and a lower lamp light it")
	var lower_chunks := 0
	var lower_ok := true
	for c in level.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("0_"):
			lower_chunks += 1
			lower_ok = lower_ok and (c as MeshInstance3D).layers == Level.LOWER_LAYER
	t.check(lower_chunks > 10 and lower_ok, "the lower storey's %d chunks are on their own layer" % lower_chunks)
	level.free()

## A walk through the Clinic's main room (the cells under the atrium): no lamp near the camera fades,
## goes dark or gains or loses a shadow, except the lamps built to flicker. AV12: one lamp of the floor throws shadows
## (client/clinic_shade.gd), always the same one through the walk; every other one never does.
func test_clinic_lamps_hold_steady_on_a_walk(t: T) -> void:
	var level := _built(Clinic.generate_clinic("alpha", 3))
	var path: Array[Vector3] = []
	for y in level.H:
		for x in level.W:
			if level.kind(1, x, y) == "atriumOpen":
				path.append(level.cell_center(0, x, y) + Vector3(0, 1.6, 0))
	t.check(path.size() >= 6, "the Clinic has a main room under an open atrium (%d cells)" % path.size())
	var flicker := {}
	for f: Dictionary in level.flickers:
		flicker[int(f.i)] = true
	var steady := true
	var shadowed := (Shade.of(level) as Shade).shadow_lamp
	t.check(shadowed >= 0, "one lamp is picked to throw shadows")
	var faded := true
	var why := ""
	var flicker_moved := false
	var first := {}
	for step in path.size() * 3:
		var cam: Vector3 = path[step % path.size()]
		level.update_lights(0.1, cam)
		for i in level.main_lights.size():
			var l := level.main_lights[i]
			if flicker.has(i):
				if first.has(i) and not is_equal_approx(float(first[i]), l.light_energy):
					flicker_moved = true
				first[i] = l.light_energy
				continue
			if not l.visible or l.shadow_enabled != (i == shadowed) or not is_equal_approx(l.light_energy, level._base_energy[i]):
				steady = false
				why = "lamp %d at %s" % [i, l.position]
			if l.position.distance_to(cam) < 25.0 and l.distance_fade_enabled and l.distance_fade_begin < 25.0:
				faded = false
	t.check(steady, "every steady lamp stays on, unshadowed but for the one, at its energy on the walk " + why)
	t.check(faded, "no lamp within 25 m of the camera has begun to fade")
	t.check(level.flickers.is_empty() or flicker_moved, "the lamps built to flicker still flicker")
	level.free()

## Every place a floor can be, for tools/lamp_survey.gd and the wide check: [name, the floors it is drawn at, whether
## the seed changes it].
const PLACES: Array = [
	["ring", [1, 2, 3, 8], true], ["spine", [1, 2, 3, 8], true], ["annex", [3, 10], true], ["playroom", [4, 11], true],
	["arboretum", [5, 12], true], ["ward", [6], true], ["reactor", [7, 14], true], ["prison", [0], false], ["prison with the Recreation Room", [0], false],
]

## A floor of one of PLACES as the game draws it (free it after).
static func built(place: String, sd: String, depth: int) -> Node3D:
	var fp: Floor.FloorPlan = null
	match place:
		"ring":
			fp = Clinic.generate_clinic(sd, depth, 0, 0, Clinic.RING)
		"spine":
			fp = Clinic.generate_clinic(sd, depth, 0, 0, Clinic.SPINE)
		"annex":
			fp = AnnexPlan.generate_annex(sd, depth)
		"playroom":
			fp = Playroom.generate_playroom(sd, depth)
		"arboretum":
			fp = Arboretum.generate_arboretum(sd, depth, true)
		"reactor":
			fp = Station.generate_station(sd, depth)
		"ward":
			var layout := WardLayout.options(null, true)
			layout["homes"] = 1
			layout["stairs"] = 1
			var view := WardView.new(hash(sd) & 0x7fffffff, Vector3.ZERO, WardLayout.to_wire(layout))
			view.own_hud = false
			view.own_camera = false
			view.own_environment = false
			(Engine.get_main_loop() as SceneTree).root.add_child(view)
			return view
	var level := Level.new()
	level.shadows = true
	if fp == null:
		level.build(PrisonView.plain_plan(place != "prison"), "prison")
	else:
		level.build(PlanDump.dump(fp, Run.car_geometry(fp), true), sd, fp)
	return level

## The renderer's pairing, as Godot 4's scene cull does it: a light pairs with a geometry instance when
## both are visible, the light's world AABB meets the instance's, and the light's cull mask meets the
## instance's layers. Counted per type (spot, omni), as the Compatibility renderer caps them.
static func pair_counts(level: Node3D) -> Dictionary:
	var out := {"spots": 0, "omnis": 0, "meshes": 0, "worst_spot": 0, "worst_omni": 0, "spot_mesh": "", "omni_mesh": ""}
	var lights: Array[Light3D] = []
	var lboxes: Array[AABB] = []
	_lights(level, Transform3D.IDENTITY, false, lights, lboxes)
	for l in lights:
		if l is SpotLight3D:
			out.spots += 1
		elif l is OmniLight3D:
			out.omnis += 1
	for m: Dictionary in meshes_met(level):
		out.meshes += 1
		if m.spot > out.worst_spot:
			out.worst_spot = m.spot
			out.spot_mesh = m.name
		if m.omni > out.worst_omni:
			out.worst_omni = m.omni
			out.omni_mesh = m.name
	return out

## Every mesh drawn under `root` and how many lamps of a kind it pairs with: [{name, box, spot, omni, node}]. `unlit_too`
## counts the lamps that are off as well (the emergency lights, which come on in a blackout).
static func meshes_met(root: Node3D, unlit_too := false) -> Array[Dictionary]:
	var lights: Array[Light3D] = []
	var lboxes: Array[AABB] = []
	_lights(root, Transform3D.IDENTITY, unlit_too, lights, lboxes)
	var boxes: Array[AABB] = []
	var geoms: Array[GeometryInstance3D] = []
	_meshes(root, Transform3D.IDENTITY, geoms, boxes)
	var out: Array[Dictionary] = []
	for gi in geoms.size():
		var ns := 0
		var no := 0
		var box := boxes[gi]
		var layers := geoms[gi].layers
		for li in lights.size():
			if not lboxes[li].intersects(box) or (lights[li].light_cull_mask & layers) == 0:
				continue
			if lights[li] is SpotLight3D:
				ns += 1
			elif lights[li] is OmniLight3D:
				no += 1
		out.append({"name": String(geoms[gi].name), "box": box, "spot": ns, "omni": no, "node": geoms[gi]})
	return out

static func _lights(n: Node, xf: Transform3D, unlit_too: bool, lights: Array[Light3D], lboxes: Array[AABB]) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			if not (c as Node3D).visible and not unlit_too:
				continue
			cx = xf * (c as Node3D).transform
		if c is Light3D:
			lights.append(c)
			lboxes.append(cx * (c as Light3D).get_aabb())
		_lights(c, cx, unlit_too, lights, lboxes)

static func _meshes(n: Node, xf: Transform3D, geoms: Array[GeometryInstance3D], boxes: Array[AABB]) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			if not (c as Node3D).visible:
				continue
			cx = xf * (c as Node3D).transform
		if c is GeometryInstance3D:
			var aabb := batch_box(c) if c is MultiMeshInstance3D else (c as VisualInstance3D).get_aabb()
			if aabb.size != Vector3.ZERO:
				geoms.append(c)
				boxes.append(cx * aabb)
		_meshes(c, cx, geoms, boxes)

## A batch's box: round every copy, from the places its maker keeps in its "places" meta (without a window the engine
## keeps no copy's place and gives an empty box, so a batch used to be left out of the count).
static func batch_box(b: MultiMeshInstance3D) -> AABB:
	var out := AABB()
	if b.multimesh == null or b.multimesh.mesh == null:
		return out
	var one := b.multimesh.mesh.get_aabb()
	var places: Array = b.get_meta(&"places", [])
	for i in places.size():
		var at := (places[i] as Transform3D) * one
		out = at if i == 0 else out.merge(at)
	return out

# ---------------------------------------------------------------------------------------------
# CL9: every place, many seeds (client/lamp_cut.gd cuts the patches that meet too many; tools/lamp_survey.gd counts more).

## The quick run's floors: [place, floor, seeds]. First the floors that were worst before the patches were cut (a mesh
## met up to 48 lamps), then some of every place.
const QUICK_FLOORS: Array = [
	["ring", 1, [4, 19, 20]], ["ring", 2, [4, 6, 12]], ["ring", 3, [1, 23]], ["ring", 8, [5, 16]],
	["spine", 1, [0, 1]], ["spine", 2, [0]], ["spine", 3, [13, 0]], ["spine", 8, [14]],
	["annex", 3, [0]], ["annex", 10, [2]], ["playroom", 4, [12, 14]], ["playroom", 11, [0]],
	["arboretum", 5, [0]], ["arboretum", 12, [0]], ["ward", 6, [0]], ["reactor", 7, [0]], ["reactor", 14, [0]],
	["prison", 0, [0]], ["prison with the Recreation Room", 0, [0]],
]

## The worst mesh of a floor among those lamps light, for either kind and with the emergency lights counted:
## [lamps, what], and the batches whose copies' places are not known (they could not be counted).
static func worst(root: Node3D) -> Dictionary:
	var out := {"met": 0, "what": "", "meshes": 0, "unknown": []}
	for m: Dictionary in meshes_met(root, true):
		if not LampCut.lit(m.node):
			continue
		out.meshes += 1
		for kind: String in ["spot", "omni"]:
			if int(m[kind]) > int(out.met):
				out.met = m[kind]
				out.what = "%ss on %s" % [kind, m.name]
	for b: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		if b.multimesh != null and b.multimesh.instance_count > 0 and batch_box(b).size == Vector3.ZERO:
			(out.unknown as Array).append(String(b.name))
	return out

func test_every_place_meets_few_enough_lamps_on_many_floors(t: T) -> void:
	var room := _cap() - HEADROOM
	var floors: Array = []
	if t.quick:
		floors = QUICK_FLOORS
	else:
		for row: Array in PLACES:
			for depth: int in row[1]:
				floors.append([row[0], depth, range((100 if t.full else 30) if row[2] else 1)])
	var seen := {}
	var n := 0
	for f: Array in floors:
		seen[f[0]] = true
		for i: int in f[2]:
			var level := built(f[0], "seed-%d" % i, f[1])
			var w := worst(level)
			t.check(w.met <= room, "%s seed-%d/%d: every mesh meets at most %d lamps of a kind, the emergency lights too (worst %d %s)" % [f[0], i, f[1], room, w.met, w.what])
			t.check(int(w.meshes) > 40, "%s seed-%d/%d: its meshes were counted (%d)" % [f[0], i, f[1], w.meshes])
			t.check((w.unknown as Array).is_empty(), "%s seed-%d/%d: every batch says where its copies stand: %s" % [f[0], i, f[1], ", ".join(w.unknown)])
			n += 1
			level.free()
	t.eq(seen.size(), PLACES.size(), "every place was looked at")
	t.note("%d floors" % n)

## What is drawn, patch by patch: a patch's name -> its parts' triangles (place, normal, colour, picture spot), sorted, and how
## it is drawn. A cut patch's parts count as the patch they were. The triangles are read out only for the patches in
## `over`; any other is compared as the whole it is.
static func _drawn(level: Level, over: Dictionary) -> Dictionary:
	var parts := {}
	var part := RegEx.create_from_string("^(\\d+_-?\\d+_-?\\d+)c\\d+_")
	for c in level.get_children():
		var mi := c as MeshInstance3D
		if mi == null or not mi.mesh is ArrayMesh or String(mi.name).begins_with("@"):
			continue
		var name := part.sub(String(mi.name), "$1_")
		if not parts.has(name):
			parts[name] = []
		(parts[name] as Array).append(mi)
	var out := {}
	for name: String in parts:
		var triangles := PackedStringArray()
		var how := {}
		for mi: MeshInstance3D in parts[name]:
			how[[mi.layers, mi.cast_shadow, mi.visible, mi.transform, (mi.material_override as ShaderMaterial).shader.resource_path if mi.material_override is ShaderMaterial else ""]] = true
			var a := mi.mesh.surface_get_arrays(0)
			if not over.has(name):
				triangles.append(str(hash(a)))
				continue
			var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bytes := PackedStringArray()
			for v in at.size():
				bytes.append(str(at[v], (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[v].snappedf(0.001),
					(a[Mesh.ARRAY_COLOR] as PackedColorArray)[v].to_rgba32() if a[Mesh.ARRAY_COLOR] != null else 0,
					(a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[v] if a[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO))
			var index: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(at.size()))
			for i in range(0, index.size(), 3):
				triangles.append(bytes[index[i]] + bytes[index[i + 1]] + bytes[index[i + 2]])
		triangles.sort()
		out[name] = {"hash": "|".join(triangles).md5_text(), "how": how.keys(), "parts": (parts[name] as Array).size()}
	return out

## Cutting changes nothing that is drawn: the same triangles, colours, layers and materials, the same lamps, in a few
## more meshes, and only where a patch met too many.
func test_a_cut_patch_draws_the_very_same(t: T) -> void:
	var room := _cap() - HEADROOM
	for f: Array in [["ring", "seed-4", 1], ["playroom", "seed-%d" % PLAYROOM_OVER, 4]]:
		LampCut.off = true
		var whole := built(f[0], f[1], f[2]) as Level
		LampCut.off = false
		var cut := built(f[0], f[1], f[2]) as Level
		var what := "%s %s/%d" % f
		var over := {}
		for m: Dictionary in meshes_met(whole, true):
			if LampCut.lit(m.node) and maxi(m.spot, m.omni) > room:
				over[String(m.name)] = true
		t.check(not over.is_empty(), "%s: uncut, a patch meets more than %d lamps (%d do)" % [what, room, over.size()])
		var a := _drawn(whole, over)
		var b := _drawn(cut, over)
		t.eq(b.keys(), a.keys(), "%s: the same patches" % what)
		var more := 0
		var wrong := PackedStringArray()
		for name: String in a:
			var x: Dictionary = a[name]
			var y: Dictionary = b.get(name, {})
			more += int(y.get("parts", 0)) - int(x.parts)
			if y.get("hash") != x.hash or y.get("how") != x.how or (int(y.get("parts", 0)) > 1) != over.has(name):
				wrong.append(name)
		t.check(wrong.is_empty(), "%s: every patch draws the same triangles the same way, and only the crowded ones are cut: %s" % [what, ", ".join(wrong.slice(0, 5))])
		t.check(more > 0 and more <= 4 * over.size(), "%s: %d meshes more for %d crowded patches" % [what, more, over.size()])
		t.eq(cut.get_child_count() - whole.get_child_count(), more, "%s: and nothing else is added" % what)
		var lamps := func(lv: Level) -> Array:
			return lv.main_lights.map(func(l: Light3D) -> Array: return [l.position, l.light_energy, l.light_color, l.light_cull_mask, (l as SpotLight3D).spot_range if l is SpotLight3D else (l as OmniLight3D).omni_range])
		t.eq(lamps.call(cut), lamps.call(whole), "%s: the lamps are as they were" % what)
		whole.free()
		cut.free()

## A dressing hung again to keep clear of a danger is cut again too.
func test_a_dressing_laid_again_is_cut_again(t: T) -> void:
	var room := _cap() - HEADROOM
	var danger := {"r": [{"kind": "trapdoor", "x": 1.0, "z": 1.0, "level": 0}]}
	var toys := {"r": [{"kind": "waking_toys", "x": 1.0, "z": 1.0, "level": 0}]}
	for f: Array in [["ring", "seed-4", 1, "_lflush"], ["ring", "seed-%d" % DRESS_OVER, 1, "_ldress"], ["playroom", "seed-%d" % PLAYROOM_OVER, 4, "_pdr4"]]:
		# (AV14: with the Clinic's narrower lamps no piece of its wall dressing meets too many of them any more, so it is hung
		# with the lamps as the level built them: what is checked here is the cutting, not the light.)
		Shade.off = str(f[0]) == "ring"
		var level := built(f[0], f[1], f[2]) as Level
		Shade.off = false
		var suffix: String = f[3]
		var what := "%s %s/%d %s" % f
		var before := _ending(level, suffix)
		var ids := before.map(func(n: Node) -> int: return n.get_instance_id())
		var parts := before.filter(func(n: Node) -> bool: return String(n.name).contains("c1_")).size()
		t.check(parts > 0, "%s: some were cut as the floor was built (%d)" % [what, parts])
		match suffix:
			"_lflush": FloorDress.keep_clear(level, danger)
			"_pdr4": PlayroomFloorDress.keep_clear(level, toys)
			"_ldress": WallDress.keep_clear(level, _lock_in_the_way(level))
		var after := _ending(level, suffix)
		t.check(not after.is_empty() and not ids.has((after[0] as Node).get_instance_id()), "%s: it was laid again" % what)
		var w := worst(level)
		t.check(w.met <= room, "%s: laid again, every mesh still meets at most %d lamps (worst %d %s)" % [what, room, w.met, w.what])
		level.free()

static func _ending(level: Level, suffix: String) -> Array:
	return level.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and String(n.name).ends_with(suffix))

## A two-view lock's cabinet standing where one small piece of this floor's dressing hangs.
static func _lock_in_the_way(level: Level) -> Dictionary:
	for r: Dictionary in level.get_meta(&"dressing"):
		var c := (r.aabb as AABB).get_center()
		var block := {"r": [{"kind": "lens_lock", "state": "cabinet", "yaw": 0.0, "x": c.x, "y": int(r.level) * Level.LH, "z": c.z, "level": int(r.level)}]}
		if WallDress.in_the_way(level, WallDress.lock_zones(block)):
			return block
	return {}

# ---------------------------------------------------------------------------------------------
# The same on the second skeleton (SK1; tests/plans.gd on_spine).

func test_clinic_meshes_meet_few_enough_lamps_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_clinic_meshes_meet_few_enough_lamps)

func test_upper_lamps_leave_the_storey_below_alone_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_upper_lamps_leave_the_storey_below_alone)

func test_clinic_lamps_hold_steady_on_a_walk_on_the_spine(t: T) -> void:
	Plans.on_spine(t, test_clinic_lamps_hold_steady_on_a_walk)
