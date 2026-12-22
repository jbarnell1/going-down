extends RefCounted
## POL-A (28 Nov polish, looks only): the Clinic, the Annex and the Arboretum, faults a player would notice on screen.

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const DoorFramesTest = preload("res://tests/test_door_frames.gd")

static func _annex(seed_: String) -> Level:
	var fp := AnnexPlan.generate_annex(seed_, 3)
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

## The Annex's door frames are lit like the rest of the Annex (its own baked-in light and haze, falling with the
## panels): with the plain prop material they read as near-black outlines on the cream walls.
func test_annex_frames_lit_like_the_annex(t: T) -> void:
	for i in (2 if t.quick else 5):
		var lv := _annex("pola-%d" % i)
		var view: Variant = lv.get_meta("annex")
		var meshes := DoorFramesTest.frame_meshes(lv)
		t.check(meshes.size() > 0, "annex pola-%d has door frames" % i)
		for mi in meshes:
			var m := mi.material_override as ShaderMaterial
			t.check(m != null and m.shader.resource_path == "res://client/annex_shade.gdshader", "pola-%d %s: frame drawn with the Annex's own shade" % [i, mi.name])
			if m != null and m.shader.resource_path == "res://client/annex_shade.gdshader":
				t.check(float(m.get_shader_parameter("self_light")) > 0.2, "pola-%d %s: the frame has the Annex's baked-in light" % [i, mi.name])
				t.check(float(m.get_shader_parameter("use_vcol")) > 0.5, "pola-%d %s: the frame keeps its cream tint" % [i, mi.name])
				t.check(m == view.mat_props, "pola-%d %s: the frame dims with the panels (the props' material)" % [i, mi.name])
		lv.free()

const Clinic = preload("res://sim/clinic.gd")

static func _clinic(seed_: String, depth: int) -> Level:
	var fp := Clinic.generate_clinic(seed_, depth)
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

## Every material on a drawn node's meshes.
static func _mats_of(n: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is ShaderMaterial:
			out.append(mi.material_override)
		for i in mi.get_surface_override_material_count():
			if mi.get_surface_override_material(i) is ShaderMaterial:
				out.append(mi.get_surface_override_material(i))
	return out

## The Clinic's furniture keeps the walls' own light where the walls have it: a piece near the lift glows with the
## wall's share, a piece on the far side none, and it all follows the lamps (dark in a blackout, as the walls).
func test_clinic_furniture_lit_like_its_walls(t: T) -> void:
	for i in (2 if t.quick else 4):
		var lv := _clinic("pola-%d" % i, 1 + 2 * (i % 2))
		t.check(lv.wall_lit > 0.0, "clinic pola-%d: the walls have their own light" % i)
		var near := 0
		var far := 0
		var hides_lit := 0
		var hides_plain := 0
		var lit_mats := {}
		for lf: Array in lv.lit_furniture:
			lit_mats[lf[0]] = true
		for c: Node in lv.get_children():
			# The beds and cabinets are models (MD1), each with this floor's own lit materials; a chunk is a bench's.
			if String(c.name).begins_with("Hide") and _mats_of(c).size() > 0:
				if _mats_of(c).all(func(m: ShaderMaterial) -> bool: return lit_mats.has(m)):
					hides_lit += 1
				else:
					hides_plain += 1
			elif c is MeshInstance3D and String(c.name).ends_with("_hidef"):
				hides_plain += 1
			if c is Node3D and not (c is MeshInstance3D) and c.find_children("*", "MeshInstance3D", true, false).size() > 0 and c.get_parent() == lv:
				var p := (c as Node3D).global_position if c.is_inside_tree() else (c as Node3D).position
				var cell := Vector2i(floori(p.x / Level.S), floori(p.z / Level.S))
				var level := 1 if p.y > Level.LH - 0.5 else 0
				var share := lv.furniture_share(level, cell.x, cell.y)
				var mats := _mats_of(c)
				if mats.is_empty():
					continue
				var e := float(mats[0].get_shader_parameter("emit"))
				if share >= 0.75:
					near += 1
					t.check(absf(e - lv.wall_lit * share) < 1e-4 and e > 0.2, "pola-%d %s near the lift keeps the walls' light (%.2f)" % [i, c.name, e])
				elif share == 0.0:
					far += 1
					t.check(e == 0.0, "pola-%d %s on the far side has none (%.2f)" % [i, c.name, e])
		t.check(near > 0, "pola-%d: furniture near the lift (%d)" % [i, near])
		t.check(far > 0, "pola-%d: furniture on the far side (%d)" % [i, far])
		t.check(hides_lit > 0, "pola-%d: the hides are lit like the walls (%d)" % [i, hides_lit])
		t.eq(hides_plain, 0, "pola-%d: no Clinic hide left unlit" % i)
		# The lamps out: nothing keeps its own light.
		lv.set_light_level(0.0)
		lv.update_lights(0.016, Vector3.ZERO)
		var lit_left := 0
		for lf: Array in lv.lit_furniture:
			if float((lf[0] as ShaderMaterial).get_shader_parameter("emit")) > 0.0:
				lit_left += 1
		t.check(lv.lit_furniture.size() > 0, "pola-%d: lit furniture registered (%d)" % [i, lv.lit_furniture.size()])
		t.eq(lit_left, 0, "pola-%d: with the lamps out no furniture keeps its own light" % i)
		lv.free()

## Every other floor keeps its furniture as it was: no share, no lit chunk.
func test_furniture_light_is_the_clinics_only(t: T) -> void:
	var lv := _annex("pola-x")
	t.eq(lv.furniture_share(0, 3, 3), -1.0, "the Annex's walls have no own light: no share")
	t.eq(lv.lit_furniture.size(), 0, "the Annex registers no lit furniture")
	lv.free()

static func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

## The Annex's door frames are a darker trim than the wall beside them, not the wall's own cream (the opening vanished)
## nor black: on screen the frame comes to about 0.6 to 0.8 of the wall's brightness. From the materials: the frame's
## paint and the props' own light against the wall paper's mean and the walls' own light, linear, then display gamma.
func test_annex_frames_darker_trim_than_the_wall(t: T) -> void:
	var lv := _annex("pola-trim")
	var view: Variant = lv.get_meta("annex")
	var img: Image = (view.wall_tex() as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var sum := 0.0
	var n := 0
	for y in range(0, 100, 3):
		for x in range(0, img.get_width(), 3):
			sum += _luma(img.get_pixel(x, y).srgb_to_linear())
			n += 1
	var wall := sum / n * float(view.mat_wall.get_shader_parameter("self_light"))
	var frame := _luma(view.FRAME_TRIM.srgb_to_linear()) * float(view.mat_props.get_shader_parameter("self_light"))
	var ratio := pow(frame / wall, 1.0 / 2.2)
	t.check(ratio >= 0.6 and ratio <= 0.8, "the frame shows at %.2f of the wall's brightness (0.6 to 0.8)" % ratio)
	t.note("frame to wall on screen: %.2f" % ratio)
	lv.free()
