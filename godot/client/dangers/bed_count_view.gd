# The bed count on screen (BC1; the rules are sim/dangers/bed_count.gd). A view for each bed (the bed, whoever lies in it,
# the curtain round it) and one for the register at its desk.
#
# Everything drawn is the host's: the curtain, the patient's clip and where it is in it go by the record's state and since
# in host time, so every screen sees the same moment and one that joins late sees the bay as it stands. Nothing here tells
# a springer from the dead before it stirs: the host does not send it.
#
# The models are assets_src/blender/bed_count's (assets/props/bed_count). They are built with the patient's near arm at +x;
# a bed whose arm lies the other way is the same one mirrored, its writing not.
#
# Words: what F does, one at a time, and nothing else. What was read stands on the thing itself (the band, the chart at the
# foot, the page) and in the crew's list (client/job_view.gd).
# Sounds: assets_src/sfx/dangers/bed_count.sh makes them from the game's own; the page and the band are search/paper.ogg,
# a wrong stamp lift/refused.ogg.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Level = preload("res://client/level.gd")
const Batch = preload("res://client/model_batch.gd")
const JobView = preload("res://client/job_view.gd")

const DIR := "res://assets/props/bed_count/"
const SFX := "res://assets/sfx/dangers/bed_count/"

const DRAW := "F  DRAW CURTAIN"
const READ_BAND := "HOLD F  READ BAND"
const VOID_IT := "HOLD F  VOID THIS BED"
const READ_BOOK := "F  READ REGISTER"

## The curtain takes this long to run back; its cloth: columns and rows a half.
const DRAWN_BACK := 0.7
const COLUMNS := 102
const ROWS := 5
## The patient's clips and how long those that go round are (assets_src/blender/bed_count).
const ROUND := {&"breathe": 4.0, &"turn": 9.0, &"sunk": 5.0}
const ONCE := {&"stir": 1.0, &"rise": 1.5, &"still": 0.0}
## Nearer than this a patient moves on this screen; further off it lies as it lay.
const MOVES_WITHIN := 24.0
## Whoever stands no further from the hips than this has the prompt gone and the voice held while the patient stirs and
## swipes: more than the arm's reach and a step.
const WARNS_WITHIN := 3.0
## How each bed's curtain is played, by its number: [where in the recording it starts (s), how fast], so that no two on a
## floor sound the same. Beds next to each other are furthest apart.
const CURTAIN_TAKES := [[0.0, 1.0], [0.07, 0.90], [0.03, 1.06], [0.10, 0.95], [0.05, 1.10], [0.02, 1.03]]
const FLESH: Array[Color] = [Color(1, 1, 1), Color(0.90, 0.93, 0.98), Color(1.0, 0.93, 0.84), Color(0.80, 0.76, 0.74)]
## The little light beside a bed whose curtain is drawn back (client/dangers/bed_side.gdshader), so that a hand on the rail
## and the eyes are seen in the darkest room: where (x to the arm's side), how strong, and the bed's own share of it, less,
## so that the hand stands out from the sheet. The same in every bay, whoever lies in it and whatever they do.
const SIDE_LIGHT := Vector3(0.85, 1.30, 0.62)
const SIDE_STRENGTH := 3.0
const SIDE_ON_BED := 0.25
const INK := Color(0.10, 0.10, 0.12)
const RED := Color(0.62, 0.10, 0.07)
## The light a written sheet has of its own (_print), as a share of what the walls by the lift had when they were built (Level.WALL_LIT).
const SHEET_LIT := 1.7

var bed: Node3D = null
var patient: Node3D = null
var player: AnimationPlayer = null
var curtain: MeshInstance3D = null
var cloth: ShaderMaterial = null
var chart: MeshInstance3D = null
var band: MeshInstance3D = null
var pages: Array[MeshInstance3D] = []
## The clip shown and the second of it (tests).
var clip := &""
var clip_at := 0.0
## What the light beside the bed falls on: [material, its share].
var side_lit: Array = []
var _hand_on := -1.0
var _breath: AudioStreamPlayer3D = null
var _level: Variant = null
var _lower := false
var _tint := Color.WHITE
var _side := 1.0
var _open := -1.0

static var _cloth_mesh: ArrayMesh = null

static func _sound(name: String) -> AudioStream:
	var path := SFX + name + ".ogg"
	return load(path) as AudioStream if ResourceLoader.exists(path) else null

func build(rec: Dictionary, ctx: Dictionary) -> void:
	_level = ctx.get("level")
	_lower = int(rec["level"]) == 0
	if Rules.is_register(rec):
		_build_register(rec)
	else:
		_build_bed(rec)

# --- making it ------------------------------------------------------------------------------------------

func _build_bed(rec: Dictionary) -> void:
	var side := float((rec["n"] as Array)[Rules.SIDE])
	_side = signf(side)
	bed = Node3D.new()
	bed.name = "Bed"
	bed.scale = Vector3(signf(side), 1, 1)
	add_child(bed)
	bed.add_child(_piece("bed", rec))
	add_child(_piece("rail", rec))
	_build_patient(rec)
	curtain = MeshInstance3D.new()
	curtain.name = "Curtain"
	curtain.mesh = cloth_mesh()
	cloth = ShaderMaterial.new()
	cloth.shader = Level._shader("res://client/dangers/bed_curtain.gdshader")
	cloth.set_shader_parameter("seed", fmod(float(rec["x"]) * 1.7 + float(rec["z"]) * 2.3, TAU))
	cloth.set_shader_parameter("side", Bay.HALF - 0.02)
	cloth.set_shader_parameter("deep", Bay.DEEP - 0.02)
	cloth.set_shader_parameter("top", Bay.RAIL)
	cloth.set_shader_parameter("hem", Bay.HEM)
	_light(cloth, rec)
	curtain.material_override = cloth
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		curtain.layers = Level.LOWER_LAYER
	add_child(curtain)
	# The number over the foot, read across the room; the chart below it.
	var plate := _sheet(Vector2(0.28, 0.15), 56, 30)
	plate.name = "Plate"
	plate.position = Vector3(0, Bay.RAIL + 0.03 - 0.185, Bay.DEEP - 0.02 + 0.028)
	add_child(plate)
	_print(plate, 56, 30, [["BED", INK, 1, 4], [str(int((rec["n"] as Array)[Rules.PLATE])), INK, 2, 13]], Color("#cfd3c6"))
	chart = _sheet(Vector2(0.27, 0.195), 72, 52)
	chart.name = "Chart"
	chart.position = Vector3(0, 0.735, 2.0945)
	add_child(chart)
	band = _sheet(Vector2(0.043, 0.0262), 40, 24)
	band.name = "Band"
	add_child(band)
	_written(rec)
	_side_light(bed.get_node("Bed") as MeshInstance3D, SIDE_ON_BED)
	if patient != null:
		for mi: MeshInstance3D in patient.find_children("*", "MeshInstance3D", true, false):
			_side_light(mi, 1.0)
	_pose(rec, float(rec["since"]) + 100.0)

func _build_patient(rec: Dictionary) -> void:
	if not ResourceLoader.exists(DIR + "patient.glb"):
		return
	patient = (load(DIR + "patient.glb") as PackedScene).instantiate()
	patient.name = "Patient"
	bed.add_child(patient)
	var pick := absi(roundi(float(rec["x"]) * 3.0) + roundi(float(rec["z"]) * 5.0) + int((rec["n"] as Array)[Rules.PLATE]))
	for mi: MeshInstance3D in patient.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).begins_with("hair"):
			mi.visible = pick % 3 == 0
		elif String(mi.name).begins_with("gauze"):
			mi.visible = pick % 3 == 1
		var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
		_dress(mi, FLESH[pick % FLESH.size()], mat.albedo_texture if mat != null else null, rec)
		mi.extra_cull_margin = 0.8
	player = patient.find_children("*", "AnimationPlayer", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func _build_register(rec: Dictionary) -> void:
	add_child(_piece("desk", rec))
	var slope := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(12.0)), Vector3(0, 1.005, 0.235))
	for s: int in [-1, 1]:
		var q := _sheet(Vector2(0.205, 0.285), 62, 86)
		q.name = "Page%d" % (0 if s < 0 else 1)
		q.transform = slope * Transform3D(Basis(Vector3.RIGHT, -PI / 2.0) * Basis(Vector3.UP, deg_to_rad(2.6) * s), Vector3(0.122 * s, 0.0455, 0.02))
		add_child(q)
		pages.append(q)
	var sign := _sheet(Vector2(0.62, 0.17), 124, 34)
	sign.name = "Sign"
	sign.position = Vector3(0, 1.72, 0.012)
	add_child(sign)
	_print(sign, 124, 34, [["BED REGISTER", INK, 1, 6], ["VOID THE FALSE ONE", RED, 1, 19]], Color("#d8d1b8"))
	_written(rec)

func _piece(what: String, rec: Dictionary) -> MeshInstance3D:
	var made: Array = Batch.model(DIR + what + ".glb")
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	mi.mesh = made[0]
	_dress(mi, Color.WHITE, made[1], rec)
	return mi

## The Clinic's own furniture material: as grimy as the furniture this far from the lift and as dim (lens_lock_view.gd).
func _dress(mi: MeshInstance3D, col: Color, tex: Texture2D, rec: Dictionary) -> void:
	var share := _share(rec)
	var tint := Level.FURNITURE_GRIME.lerp(Color.WHITE, share) if share >= 0.0 else Color.WHITE
	var m := Level.prop_material(col * tint, tex)
	_light(m, rec)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		mi.layers = Level.LOWER_LAYER

## The light beside the bed falls on `mi` too, by `share`.
func _side_light(mi: MeshInstance3D, share: float) -> void:
	var m := mi.material_override as ShaderMaterial
	m.shader = Level._shader("res://client/dangers/bed_side.gdshader")
	side_lit.append([m, share])

func _share(rec: Dictionary) -> float:
	if not _level is Level:
		return -1.0
	var n := Vector3(sin(float(rec["yaw"])), 0, cos(float(rec["yaw"])))
	return (_level as Level).furniture_share(int(rec["level"]), floori((float(rec["x"]) + n.x) / Level.S), floori((float(rec["z"]) + n.z) / Level.S))

func _light(m: ShaderMaterial, rec: Dictionary) -> void:
	var share := _share(rec)
	if share >= 0.0:
		(_level as Level).lit_furniture.append([m, share])
		m.set_shader_parameter("emit", (_level as Level).wall_lit * share)

## The curtain's cloth, flat: its shader hangs it.
static func cloth_mesh() -> ArrayMesh:
	if _cloth_mesh != null:
		return _cloth_mesh
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var uv := PackedVector2Array()
	var half := PackedVector2Array()
	var ix := PackedInt32Array()
	for s: int in [-1, 1]:
		var from := v.size()
		for c in COLUMNS + 1:
			for r in ROWS + 1:
				# Where it hangs drawn, near enough, for whoever asks the mesh its size.
				v.append(Vector3(Bay.HALF * s, lerpf(Bay.RAIL, Bay.HEM, float(r) / ROWS), Bay.DEEP * c / COLUMNS))
				nm.append(Vector3(s, 0, 0))
				uv.append(Vector2(float(c) / COLUMNS, float(r) / ROWS))
				half.append(Vector2(s, 0))
		for c in COLUMNS:
			for r in ROWS:
				var a := from + c * (ROWS + 1) + r
				ix.append_array([a, a + ROWS + 1, a + 1, a + 1, a + ROWS + 1, a + ROWS + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = half
	arrays[Mesh.ARRAY_INDEX] = ix
	_cloth_mesh = ArrayMesh.new()
	_cloth_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cloth_mesh.custom_aabb = AABB(Vector3(-0.75, 0.2, -0.05), Vector3(1.5, 2.15, 2.35))
	return _cloth_mesh

# --- what is written ---------------------------------------------------------------------------------------

func _sheet(size: Vector2, w: int, h: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		mi.layers = Level.LOWER_LAYER
	mi.set_meta(&"px", Vector2i(w, h))
	return mi

## Writes `lines` ([words, colour, size, y, x (left out: in the middle)]) and `bars` ([x, y, w, h, colour]) on a sheet.
static func _write(mi: MeshInstance3D, w: int, h: int, lines: Array, paper: Color, bars: Array = []) -> void:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(paper)
	for b: Array in bars:
		img.fill_rect(Rect2i(b[0], b[1], b[2], b[3]), b[4])
	for l: Array in lines:
		var x: int = l[4] if l.size() > 4 else (w - PixelFont.width(str(l[0])) * int(l[2])) / 2
		PixelFont.blit(img, str(l[0]), Vector2i(x, l[3]), l[1], Vector2i(l[2], l[2]))
	mi.material_override = Level.text_material(ImageTexture.create_from_image(PixelFont.sharp(img)))
	mi.set_meta(&"says", lines.map(func(l: Array) -> String: return str(l[0])))

## Writes on a sheet a job needs (the register's sign and pages, a bed's plate and chart), with the paper's own light: on the
## Clinic's dark walls it is the sheet that is lit, not the wall. The same for every bed; it goes out with the lamps.
func _print(mi: MeshInstance3D, w: int, h: int, lines: Array, paper: Color, bars: Array = []) -> void:
	var old := mi.material_override
	_write(mi, w, h, lines, paper, bars)
	if not _level is Level or (_level as Level).wall_lit <= 0.0:
		return
	var lv := _level as Level
	var m := ShaderMaterial.new()
	m.shader = Level._shader("res://client/dangers/bed_sheet.gdshader")
	m.set_shader_parameter("tex", (mi.material_override as ShaderMaterial).get_shader_parameter("tex"))
	m.set_shader_parameter("emit", lv.wall_self_light(lv._level, lv._emergency) * SHEET_LIT)
	mi.material_override = m
	for i in lv.lit_furniture.size():
		if lv.lit_furniture[i][0] == old:
			lv.lit_furniture[i] = [m, SHEET_LIT]
			return
	lv.lit_furniture.append([m, SHEET_LIT])

## The band, the chart and the pages as the record has them.
func _written(rec: Dictionary) -> void:
	var n: Array = rec["n"]
	var faint := Color("#a79f88")
	if Rules.is_register(rec):
		var read := int(n[0]) > 0
		for k in 2:
			var lines: Array = [["PATIENTS" if k == 0 else "NUMBERS", INK, 1, 5]]
			var bars: Array = [[5, 14, 52, 1, INK]]
			for i in 3:
				var at := k * 3 + i
				if read and at < n.size():
					lines.append(["NO %d" % int(n[at]), INK, 1, 21 + i * 15])
				elif not read:
					bars.append([9, 24 + i * 15, 38 - 7 * ((i + k) % 3), 2, faint])
				bars.append([5, 32 + i * 15, 52, 1, faint])
			if str(rec["state"]) == "done":
				lines.append(["VOIDED" if k == 0 else "CORRECT", RED, 1, 72])
			_print(pages[k], 62, 86, lines, Color("#d8d1b8"), bars)
		return
	var mark := int(n[Rules.MARK])
	var plate := "BED %d" % int(n[Rules.PLATE])
	if mark == Rules.UNREAD:
		_print(chart, 72, 52, [[plate, INK, 1, 4]], Color("#d8d1b8"), [[8, 14, 56, 1, INK], [12, 23, 40, 2, faint], [12, 33, 30, 2, faint]])
		_write(band, 40, 24, [], Color("#e9e7dc"), [[6, 7, 26, 2, faint], [6, 14, 20, 2, faint]])
		_band_lit()
		return
	var no := "NO %d" % int(n[Rules.NUMBER])
	var day := JobView.date_of(int(n[Rules.DAY]))
	var lines: Array = [[plate, INK, 1, 4], [no, INK, 1, 19], [day, INK, 1, 29]]
	if mark == Rules.VOIDED:
		lines.append(["VOID", RED, 1, 41])
	elif mark == Rules.NOT_FALSE:
		lines.append(["NOT FALSE", Color("#2c4a35"), 1, 41])
	_print(chart, 72, 52, lines, Color("#d8d1b8"), [[8, 14, 56, 1, INK]])
	_write(band, 40, 24, [[no, INK, 1, 3], [day, INK, 1, 13]], Color("#e9e7dc"))
	_band_lit()

## What is written on the band takes the light beside the bed, as the wrist it is on does.
func _band_lit() -> void:
	var m := ShaderMaterial.new()
	m.shader = Level._shader("res://client/dangers/bed_side.gdshader")
	m.set_shader_parameter("words", (band.material_override as ShaderMaterial).get_shader_parameter("tex"))
	m.set_shader_parameter("written", 1.0)
	band.material_override = m
	_shine(m, 1.0)

func _shine(m: ShaderMaterial, share: float) -> void:
	m.set_shader_parameter("side_at", global_transform * Vector3(SIDE_LIGHT.x * _side, SIDE_LIGHT.y, SIDE_LIGHT.z))
	m.set_shader_parameter("side_on", SIDE_STRENGTH * share * _open)

# --- as it goes --------------------------------------------------------------------------------------------

func changed(rec: Dictionary, before: Dictionary, _ht: float) -> void:
	if before.get("n") != rec["n"] or before.get("state") != rec["state"]:
		_written(rec)

func event(e: Dictionary, _ht: float) -> void:
	if str(e.get("type", "")) != "dangerCue":
		return
	var hip := to_global(Vector3(0, 1.0, Rules.HIP))
	match str(e["cue"]):
		"curtain":
			var take := take_of(CURTAIN_TAKES)
			play_cue(_sound("curtain"), to_global(Vector3(0, 1.7, Bay.DEEP)), &"effect", 0.0, take[0]).pitch_scale = take[1]
		"stir":
			play_cue(_sound("stir"), hip, &"effect")
		"lunge":
			play_cue(_sound("lunge"), hip, &"scare")
		"hit":
			play_cue(_sound("hit"), hip, &"effect")
		"stamp":
			play_cue(_sound("stamp"), to_global(Rules.FOOT_PLATE), &"effect")
		"wrong":
			play_cue(_sound("stamp"), to_global(Rules.FOOT_PLATE), &"effect")
			play_cue(preload("res://assets/sfx/lift/refused.ogg"), to_global(Rules.FOOT_PLATE), &"effect")
		"band":
			play_cue(preload("res://assets/sfx/search/paper.ogg"), hip, &"item").pitch_scale = take_of(CURTAIN_TAKES)[1]
		"page":
			play_cue(preload("res://assets/sfx/search/paper.ogg"), to_global(Rules.BOOK), &"item")

## The bed's own of `takes`, by its number: the same on every screen, and nothing about who lies there.
func take_of(takes: Array) -> Array:
	return takes[posmod(int(((base._recs[rec_id] as Dictionary)["n"] as Array)[Rules.PLATE]) - 1, takes.size())]

## The patient's clip for the record, and the second of it, at host time `ht`: [clip, second].
static func clip_of(rec: Dictionary, ht: float) -> Array:
	var t := maxf(0.0, ht - float(rec["since"]))
	match StringName(str(rec["state"])):
		&"stir":
			return [&"stir", minf(t, 1.0)]
		&"rise":
			return [&"rise", minf(t, 1.5)]
		&"sunk":
			return [&"sunk", fmod(t, 5.0)]
	var look := int((rec["n"] as Array)[Rules.LOOK])
	# Each at its own place in it, the same on every screen: from the host's clock and the bed.
	var at := ht + float(rec["x"]) * 1.3 + float(rec["z"]) * 0.7 + 1000.0
	if look == Rules.BREATHES:
		return [&"breathe", fmod(at, 4.0)]
	if look == Rules.TURNS:
		return [&"turn", fmod(at, 9.0)]
	return [&"still", 0.0]

static func open_of(rec: Dictionary, ht: float) -> float:
	match StringName(str(rec["state"])):
		&"drawn":
			return 0.0
		&"open":
			var u := clampf((ht - float(rec["since"])) / DRAWN_BACK, 0.0, 1.0)
			return 1.0 - (1.0 - u) * (1.0 - u)
	return 1.0

func _pose(rec: Dictionary, ht: float) -> void:
	var open := open_of(rec, ht)
	cloth.set_shader_parameter("open", open)
	if open != _open:
		_open = open
		for row: Array in side_lit:
			_shine(row[0], row[1])
		_shine(band.material_override as ShaderMaterial, 1.0)
	# Behind a drawn curtain nobody is drawn at all, so no crouch under the hem and no gap shows one.
	if patient != null:
		patient.visible = open > 0.0
	band.visible = open > 0.0
	if open <= 0.0 or patient == null:
		return
	var c := clip_of(rec, ht)
	clip = c[0]
	clip_at = c[1]
	if String(player.assigned_animation) != String(clip):
		player.play(String(clip))
	player.seek(clip_at, true)
	_lay_band(rec)

## The writing on the band goes with the wrist.
func _lay_band(rec: Dictionary) -> void:
	var sk := patient.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var i := sk.find_bone("fore_R")
	if i < 0:
		i = sk.find_bone("fore.R")
	if i < 0:
		return
	var rest := sk.get_bone_global_rest(i)
	var now := _in_view(sk) * sk.get_bone_global_pose(i) * rest.affine_inverse()
	# Where the plate on the band is as it was built (build_bed_count.py band()).
	var wrist := Vector3(0.36, 0.775, 1.12)
	var d := (wrist - Vector3(0.305, 0.775, 0.855)).normalized()
	var at := now * (wrist - d * 0.022 + Vector3(0, 0.0292, 0))
	var up := (now.basis * Vector3.UP).normalized()
	var along := (now.basis * d).normalized()
	# Read from beside the bed: the lines run along the arm, their top to the bed.
	var side := signf(float((rec["n"] as Array)[Rules.SIDE]))
	var right := -along * side
	band.transform = Transform3D(Basis(right, up.cross(right), up), at)

func _in_view(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = n
	while at != self and at is Node3D:
		t = (at as Node3D).transform * t
		at = at.get_parent()
	return t

func frame(rec: Dictionary, ht: float, _delta: float) -> void:
	if bed == null:
		return
	if _near() or StringName(str(rec["state"])) in [&"stir", &"rise"] or clip == &"":
		_pose(rec, ht)
	var breathing := StringName(str(rec["state"])) == &"sunk" or StringName(str(rec["state"])) == &"open" and int((rec["n"] as Array)[Rules.LOOK]) in [Rules.BREATHES, Rules.TURNS]
	if breathing and _breath == null:
		var s := _sound("breathe")
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_breath = play_loop(s, to_global(Vector3(0, 1.0, 0.4)), &"item", 0.0, fmod(ht + 1000.0, 4.0))

func _near() -> bool:
	if not is_inside_tree():
		return true
	var cam := get_viewport().get_camera_3d()
	return cam == null or cam.global_position.distance_to(global_position) < MOVES_WITHIN

# --- the aim -------------------------------------------------------------------------------------------------

func press_of(rec: Dictionary, look: Dictionary) -> Array:
	if look.is_empty() or int(look["level"]) != int(rec["level"]):
		_hand_on = -1.0
		return []
	var reg := Rules.register_of((base.get("block") as Dictionary).get("r", []))
	var thing := Rules.aimed(rec, look["at"], float(look["yaw"]), float(look["pitch"]), reg)
	if thing < 0 or walled_off(Rules.aim_point(rec, thing) if str(rec["state"]) != "drawn" else to_global(Vector3(0, 1.2, Bay.DEEP * 0.5)), look["at"], false):
		_hand_on = -1.0
		return []
	if thing == Rules.REGISTER:
		return [READ_BOOK, thing]
	if thing == Rules.thing_of(rec, true):
		return [VOID_IT, thing]
	return [DRAW if str(rec["state"]) == "drawn" else READ_BAND, thing]

## From the breath's catch until the arm has sunk back, for whoever stands at the bed.
func warns(rec: Dictionary, feet: Vector3) -> bool:
	return StringName(str(rec["state"])) in [&"stir", &"rise"] and feet.distance_to(Rules.point_of(rec, Vector3(0, 0, Rules.HIP))) <= WARNS_WITHIN

func bar_from_press() -> bool:
	return true

## The bar while a hand is on the band or the chart; none for what one press does.
func press_fill_of(rec: Dictionary, holding: bool) -> float:
	if Rules.is_register(rec) or str(rec["state"]) == "drawn":
		return -1.0
	var ht := float(base.get("ht"))
	if not holding:
		_hand_on = -1.0
		return 0.0
	if _hand_on < 0.0:
		_hand_on = ht
	return clampf((ht - _hand_on) / (Rules.VOID if int(base.get("press")) == Rules.thing_of(rec, true) else host_number(Rules.S_READ, Rules.READ)), 0.0, 1.0)
