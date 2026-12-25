# The two-view lock on screen (PZ1; the rules are sim/dangers/lens_lock.gd). Two views, one a record: the steel cabinet with
# its drums, handle, roller shutter and what is inside, and the painting in the other room.
#
# Everything drawn is the host's: a drum turns when the host says it shows the next picture, and the handle and the door
# go by the record's state and since in host time, so every screen is at the same moment and one that joins late draws it
# as it stands. The aim (press_of) is only what this screen offers; the host decides.
#
# The models are assets_src/blender/dispensary's (assets/props/dispensary); a plain piece made here stands in for a missing
# file. THE PAINT (lens_paint.gdshader): it knows the light of carried lamps and flares because this view hands it their
# places, aims and strengths each frame, from the very nodes client/lamp_view.gd and client/flare_view.gd draw (the base's
# `lamps` and `flares`), each only when no wall stands between it and that picture (sim/sight.gd). No other light is handed
# over, so none can bring the picture out: the room's lamps, the near light and the lift leave it the same smudge.
#
# Words: F  TURN, F  PULL, F  TAKE, one at a time, and nothing else.
# Sounds (all files the game already has): a drum recreation/payroll/stop.wav; the handle recreation/payroll/lever.wav; a
# wrong pull lift/refused.ogg over the handle's own clunk; the door prison/cell_door.ogg; the envelope search/paper.ogg
# and, for who took it, prison/teller_ding.ogg; the carton search/carton.ogg.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/lens_lock.gd")
const Level = preload("res://client/level.gd")
const Lamp = preload("res://sim/lamp.gd")
const LampViewScript = preload("res://client/lamp_view.gd")
const Sight = preload("res://sim/sight.gd")

const DIR := "res://assets/props/dispensary/"
const CELL := 256

const TURN := "F  TURN"
const PULL := "F  PULL"
const TAKE := "F  TAKE"

## In the cabinet's own frame (its foot at 0): the drums' axes and the handle's pivot.
const DRUM_X: Array[float] = [-0.27, 0.0, 0.27]
const DRUM_AT := Vector3(0.0, 0.197, 0.27)
## A drum rests with the picture that counts tipped up at a standing player's eye, alone in its window.
const TILT := PI / 6.0
const HANDLE_AT := Vector3(0.40, 0.24, 0.36)
## The door is a roller shutter, so nothing swings through whoever pulls the handle: SLATS slats, the lowest first, on a
## track (y, z) up the front, round a bend, back under the lid and down behind. Its travel is what the open door has run.
const SLATS := 10
const SLAT_H := 0.0418
const SHUT_FOOT := 0.4245
const SHUT_Z := 0.314
const LID_Y := 0.829
const BACK_Z := 0.024
const BEND := 0.045
const TRAVEL := SLAT_H * 9.0
const STEP := PI / 3.0
## One press's turn of a drum, the handle's pull (seconds), and how far it tips: right, wrong, and where it sticks.
const TURN_TIME := 0.16
const PULL_TIME := 0.18
const PULL_FULL := deg_to_rad(62.0)
const PULL_WRONG := deg_to_rad(34.0)
const PULL_STUCK := deg_to_rad(16.0)
## What a press would work (a drum, the handle, the envelope, the carton) is this much brighter.
const AIMED := 1.35
## The painting's quads stand this far off the wall's face.
const PAINT_OFF := 0.008
const FLARE_REACH := 9.0
const FLARE_FULL := 5.0

const SND_TURN := preload("res://assets/sfx/recreation/payroll/stop.wav")
const SND_LEVER := preload("res://assets/sfx/recreation/payroll/lever.wav")
const SND_WRONG := preload("res://assets/sfx/lift/refused.ogg")
const SND_OPEN := preload("res://assets/sfx/prison/cell_door.ogg")
const SND_PAPER := preload("res://assets/sfx/search/paper.ogg")
const SND_DING := preload("res://assets/sfx/prison/teller_ding.ogg")
const SND_CARTON := preload("res://assets/sfx/search/carton.ogg")
## How far the handle and the door are heard when it opens (m): told from the Clinic's hum to some 14 m. That scrape is a
## quieter noise than a wrong pull's buzz (Rules.SCRAPE_LOUD), and was heard as far.
const OPEN_FAR := 18.0

var drums: Array[Node3D] = []
var handle: Node3D = null
## The shutter's slats, the lip (the lowest) first, and how far it has run (metres).
var slats: Array[Node3D] = []
var run := 0.0
var envelope: Node3D = null
var carton: Node3D = null
## What F works, by the rules' numbers (Rules.THINGS).
var things: Array[Node3D] = []
var quads: Array[MeshInstance3D] = []
## Drum turns, in presses: where each is drawn and where it is going (they only ever grow).
var shown := PackedFloat32Array([0.0, 0.0, 0.0])
var goal := PackedFloat32Array([0.0, 0.0, 0.0])
var aimed_at := -1
## What each of the painting's pictures was given last frame (0 to 1 at its middle; tests).
var glows := PackedFloat32Array([0.0, 0.0, 0.0])
var _mats: Array[ShaderMaterial] = []
var _tint := Color.WHITE
var _plan: Object = null
var _level: Variant = null
var _lower := false

func build(rec: Dictionary, ctx: Dictionary) -> void:
	_plan = ctx.get("plan")
	_level = ctx.get("level")
	_lower = int(rec["level"]) == 0
	if str(rec["state"]) == "paint":
		_build_painting(rec)
	else:
		_build_cabinet(rec)

# --- the cabinet --------------------------------------------------------------------------------------

func _build_cabinet(rec: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Cabinet"
	root.position.y = Rules.FOOT
	add_child(root)
	root.add_child(_piece("cabinet", rec))
	for i in 3:
		var d := _piece("drum", rec)
		d.name = "Drum%d" % i
		d.position = DRUM_AT + Vector3(DRUM_X[i], 0, 0)
		root.add_child(d)
		drums.append(d)
		shown[i] = float((rec["n"] as Array)[i])
		goal[i] = shown[i]
	handle = _piece("handle", rec)
	handle.position = HANDLE_AT
	root.add_child(handle)
	for i in SLATS:
		var s := _piece("lip" if i == 0 else "slat", rec)
		s.name = "Slat%d" % i
		root.add_child(s)
		slats.append(s)
	envelope = _piece("envelope", rec)
	envelope.transform = Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(-0.13, 0.640, 0.17))
	carton = _piece("carton", rec)
	carton.position = Vector3(0.12, 0.634, 0.18)
	carton.rotation.y = 0.3
	root.add_child(envelope)
	root.add_child(carton)
	things.assign(drums + [handle, envelope, carton])
	_pose(rec, float(rec["since"]) + 100.0)

## One of the lead's pieces, or a plain one in its place.
func _piece(what: String, rec: Dictionary) -> Node3D:
	var path := DIR + what + ".glb"
	if ResourceLoader.exists(path):
		var made: Array = preload("res://client/model_batch.gd").model(path)
		var mi := MeshInstance3D.new()
		mi.name = what.capitalize()
		mi.mesh = made[0]
		_dress(mi, Color.WHITE, made[1], rec)
		return mi
	return _stand_in(what, rec)

func _stand_in(what: String, rec: Dictionary) -> Node3D:
	var white := Color(0.78, 0.79, 0.74)
	var n := Node3D.new()
	n.name = what.capitalize()
	var parts: Array = []
	match what:
		"cabinet":
			parts = [[Vector3(0.96, 0.86, 0.015), Vector3(0, 0.43, 0.008), white], [Vector3(0.018, 0.86, 0.34), Vector3(-0.471, 0.43, 0.17), white],
				[Vector3(0.018, 0.86, 0.34), Vector3(0.471, 0.43, 0.17), white], [Vector3(0.96, 0.018, 0.34), Vector3(0, 0.009, 0.17), white],
				[Vector3(0.96, 0.018, 0.34), Vector3(0, 0.411, 0.17), white], [Vector3(0.96, 0.018, 0.34), Vector3(0, 0.851, 0.17), white],
				[Vector3(0.92, 0.4, 0.01), Vector3(0, 0.21, 0.12), Color(0.1, 0.1, 0.1)], [Vector3(0.92, 0.008, 0.26), Vector3(0, 0.569, 0.15), Color(0.4, 0.5, 0.47)]]
		"slat", "lip":
			parts = [[Vector3(0.916, SLAT_H - 0.002, 0.01), Vector3.ZERO, white], [Vector3(0.916, 0.003, 0.012), Vector3(0, SLAT_H * 0.5, 0), Color(0.3, 0.3, 0.28)]]
			if what == "lip":
				parts.append([Vector3(0.17, 0.012, 0.02), Vector3(0, 0, 0.014), Color(0.69, 0.54, 0.27)])
		"envelope":
			parts = [[Vector3(0.21, 0.13, 0.012), Vector3.ZERO, Color(0.72, 0.58, 0.36)], [Vector3(0.05, 0.05, 0.014), Vector3.ZERO, Color(0.55, 0.10, 0.08)]]
		"carton":
			parts = [[Vector3(0.07, 0.104, 0.05), Vector3(0, -0.008, 0), Color(0.86, 0.62, 0.2)], [Vector3(0.07, 0.03, 0.02), Vector3(0, 0.058, 0), white]]
		"handle":
			parts = [[Vector3(0.016, 0.15, 0.016), Vector3(0, 0.075, 0.02), Color(0.6, 0.64, 0.64)], [Vector3(0.045, 0.045, 0.045), Vector3(0, 0.166, 0.03), Color(0.59, 0.2, 0.16)]]
		"drum":
			for k in 6:
				# Face k to the front after k presses: the faces go up and over the back.
				var turn := Basis(Vector3.RIGHT, -STEP * k)
				var face := _box(Vector3(0.15, 0.098, 0.01), Color(0.85, 0.83, 0.76), rec)
				face.transform = Transform3D(turn, turn * Vector3(0, 0, 0.083))
				n.add_child(face)
				var q := MeshInstance3D.new()
				var qm := QuadMesh.new()
				qm.size = Vector2(0.09, 0.09)
				q.mesh = qm
				q.transform = Transform3D(turn, turn * Vector3(0, 0, 0.0895))
				var m := StandardMaterial3D.new()
				m.albedo_texture = picture(k)
				m.albedo_color = Color(0.15, 0.19, 0.18)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				q.material_override = m
				n.add_child(q)
	for p: Array in parts:
		var b := _box(p[0], p[2], rec)
		b.position = p[1]
		n.add_child(b)
	return n

func _box(size: Vector3, col: Color, rec: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	_dress(mi, col, null, rec)
	return mi

## The Clinic's own furniture material for a piece: as grimy as the furniture this far from the lift, lit by the same
## lamps and following them (client/level.gd lit_furniture).
func _dress(mi: MeshInstance3D, col: Color, tex: Texture2D, rec: Dictionary) -> void:
	var share := -1.0
	if _level is Level:
		var lv := _level as Level
		var n := Vector3(sin(float(rec["yaw"])), 0, cos(float(rec["yaw"])))
		share = lv.furniture_share(int(rec["level"]), floori((float(rec["x"]) + n.x) / Level.S), floori((float(rec["z"]) + n.z) / Level.S))
		if share >= 0.0:
			_tint = Level.FURNITURE_GRIME.lerp(Color.WHITE, share)
	var m := Level.prop_material(col * _tint, tex)
	m.set_meta(&"col", col * _tint)
	if share >= 0.0:
		(_level as Level).lit_furniture.append([m, share])
		m.set_shader_parameter("emit", (_level as Level).wall_lit * share)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		mi.layers = Level.LOWER_LAYER
	_mats.append(m)

func changed(rec: Dictionary, before: Dictionary, _ht: float) -> void:
	if drums.is_empty() or not before.has("n"):
		return
	for i in 3:
		goal[i] += float(posmod(int((rec["n"] as Array)[i]) - int((before["n"] as Array)[i]), 6))
		if int((rec["n"] as Array)[i]) != int((before["n"] as Array)[i]):
			play_cue(SND_TURN, drums[i].global_position, &"effect", -4.0)

func event(e: Dictionary, _ht: float) -> void:
	if drums.is_empty():
		return
	match str(e.get("type", "")):
		"dangerCue":
			var pull := play_cue(SND_LEVER, handle.global_position, &"effect")
			if str(e["cue"]) == "wrong":
				play_cue(SND_WRONG, handle.global_position, &"effect")
			else:
				pull.max_distance = OPEN_FAR
				play_cue(SND_OPEN, slats[0].global_position, &"effect").max_distance = OPEN_FAR
		"dangerFound":
			play_cue(SND_PAPER, envelope.global_position, &"effect")
			if str(e.get("playerId", "")) == my_id():
				play_cue(SND_DING, envelope.global_position, &"ui", -4.0)
		"dangerCarton":
			play_cue(SND_CARTON, carton.global_position, &"effect")

## The handle's tip (radians) in `state` that began `t` seconds ago.
static func handle_tip(state: StringName, t: float) -> float:
	match state:
		&"stuck":
			if t < PULL_TIME:
				return PULL_WRONG * smoothstep(0.0, PULL_TIME, t)
			var back := PULL_STUCK + (PULL_WRONG - PULL_STUCK) * exp(-(t - PULL_TIME) * 14.0)
			return back + 0.05 * exp(-(t - PULL_TIME) * 7.0) * sin((t - PULL_TIME) * 60.0)
		&"opening", &"open":
			return PULL_FULL * smoothstep(0.0, PULL_TIME, t) if state == &"opening" else PULL_FULL
		&"shut":
			return PULL_STUCK * (1.0 - smoothstep(0.0, 0.25, t))
	return 0.0

## How far the shutter has run (metres), the same.
static func door_run(state: StringName, t: float) -> float:
	match state:
		&"opening":
			return TRAVEL * smoothstep(0.0, 1.0, (t - PULL_TIME) / (Rules.OPEN - PULL_TIME))
		&"open":
			return TRAVEL
	return 0.0

## Where a slat's middle is when it is `s` metres along the track from the sill, in the cabinet's frame.
static func track(s: float) -> Transform3D:
	var up := LID_Y - BEND - SHUT_FOOT
	var arc := BEND * PI * 0.5
	var back := SHUT_Z - BACK_Z - 2.0 * BEND
	var a := 0.0
	var at := Vector3(0, SHUT_FOOT + s, SHUT_Z)
	if s > up + arc + back + arc:
		a = PI
		at = Vector3(0, LID_Y - BEND - (s - up - arc - back - arc), BACK_Z)
	elif s > up + arc + back:
		a = PI * 0.5 + (s - up - arc - back) / BEND
		at = Vector3(0, LID_Y - BEND + sin(a) * BEND, BACK_Z + BEND + cos(a) * BEND)
	elif s > up + arc:
		a = PI * 0.5
		at = Vector3(0, LID_Y, SHUT_Z - BEND - (s - up - arc))
	elif s > up:
		a = (s - up) / BEND
		at = Vector3(0, LID_Y - BEND + sin(a) * BEND, SHUT_Z - BEND + cos(a) * BEND)
	return Transform3D(Basis(Vector3.RIGHT, -a), at)

func _pose(rec: Dictionary, ht: float) -> void:
	var state := StringName(str(rec["state"]))
	var t := maxf(0.0, ht - float(rec["since"]))
	for i in 3:
		drums[i].rotation.x = STEP * fposmod(shown[i], 6.0) - TILT
	handle.rotation.x = handle_tip(state, t)
	var went := door_run(state, t)
	if went != run or slats[0].position == Vector3.ZERO:
		run = went
		for i in SLATS:
			slats[i].transform = track(SLAT_H * (i + 0.5) + run)
	var taken := int((rec["n"] as Array)[3])
	envelope.visible = taken & 1 == 0
	carton.visible = taken & 2 == 0

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	if not quads.is_empty():
		_light_paint()
		return
	if drums.is_empty():
		return
	for i in 3:
		shown[i] = minf(goal[i], shown[i] + delta / TURN_TIME)
	_pose(rec, ht)

# --- the aim -------------------------------------------------------------------------------------------

## What F would do for a player looking so ({at, yaw, pitch, level}): [the prompt, the thing's number], or [].
func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var i := -1
	if not drums.is_empty() and not look.is_empty() and int(look["level"]) == int(rec["level"]):
		i = Rules.aimed(rec, look["at"], float(look["yaw"]), float(look["pitch"]))
		if i >= 0 and walled_off(Rules.thing_at(rec, i), look["at"], i == aimed_at):
			i = -1
	if i != aimed_at:
		for k in things.size():
			for m in _materials_of(things[k]):
				m.set_shader_parameter("albedo", (m.get_meta(&"col") as Color) * (AIMED if k == i else 1.0))
		aimed_at = i
	if i < 0:
		return []
	return [PULL if i == Rules.HANDLE else (TURN if i < Rules.HANDLE else TAKE), i]

static func _materials_of(n: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	for mi: MeshInstance3D in list:
		if mi.material_override is ShaderMaterial and mi.material_override.has_meta(&"col"):
			out.append(mi.material_override)
	return out

# --- the painting --------------------------------------------------------------------------------------

func _build_painting(rec: Dictionary) -> void:
	for i in 3:
		var q := MeshInstance3D.new()
		q.name = "Picture%d" % i
		var qm := QuadMesh.new()
		qm.size = Vector2(Rules.PAINT_SIZE, Rules.PAINT_SIZE)
		q.mesh = qm
		q.position = Vector3((i - 1) * Rules.PAINT_GAP, Rules.PAINT_Y, PAINT_OFF)
		var m := ShaderMaterial.new()
		m.shader = Level._shader("res://client/dangers/lens_paint.gdshader")
		m.set_shader_parameter("pic", picture(int((rec["n"] as Array)[i])))
		m.set_shader_parameter("slot", float(i))
		m.set_shader_parameter("cone", Vector2(cos(deg_to_rad(Lamp.HALF_DEG)), cos(deg_to_rad(Lamp.HALF_DEG * 0.5))))
		m.set_shader_parameter("flare_reach", FLARE_REACH)
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _lower:
			q.layers = Level.LOWER_LAYER
		add_child(q)
		quads.append(q)
	add_child(_sign())

## The little hand lamp painted over the middle picture, in the frames' own ochre: what these want, without a word.
func _sign() -> MeshInstance3D:
	var q := MeshInstance3D.new()
	q.name = "Sign"
	var qm := QuadMesh.new()
	qm.size = Vector2(Rules.SIGN_SIZE, Rules.SIGN_SIZE)
	q.mesh = qm
	q.position = Vector3(0, Rules.SIGN_Y, PAINT_OFF)
	var m := ShaderMaterial.new()
	m.shader = Level._shader("res://client/dangers/lens_sign.gdshader")
	m.set_shader_parameter("pic", load(DIR + "sign.png") as Texture2D)
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		q.layers = Level.LOWER_LAYER
	return q

## Hands each picture the two lamps and the flare that light it most (see the header).
func _light_paint() -> void:
	var lamps: Array = lamps_of(base.get("lamps") if base != null else null)
	var flares: Array = flares_of(base.get("flares") if base != null else null)
	for i in quads.size():
		var at := quads[i].global_position + quads[i].global_basis.z * 0.05
		var near: Array = []
		for l: Array in lamps:
			var g := lamp_glow(l, at)
			# Its edge may light a corner of the picture while its middle is dark.
			if _within(l, at) and _clear(l[0], at):
				near.append([g, l])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var m := quads[i].material_override as ShaderMaterial
		var sum := 0.0
		for k in 2:
			var name := "lamp_a" if k == 0 else "lamp_b"
			var l: Array = near[k][1] if k < near.size() else [Vector3.ZERO, Vector3.FORWARD, 0.0, 0.0]
			sum += float(near[k][0]) if k < near.size() else 0.0
			_give(m, name, Vector4(l[0].x, l[0].y, l[0].z, l[2]))
			_give(m, name + "_way", Vector4(l[1].x, l[1].y, l[1].z, l[3]))
		var f := Vector4.ZERO
		var best := 0.0
		for fl: Array in flares:
			var g := flare_glow(fl, at)
			if g > best and _clear(fl[0], at):
				best = g
				f = Vector4(fl[0].x, fl[0].y, fl[0].z, fl[1])
		_give(m, "flare", f)
		glows[i] = clampf(sum + best, 0.0, 1.0)

static func _give(m: ShaderMaterial, name: String, v: Vector4) -> void:
	var had: Variant = m.get_shader_parameter(name)
	if not had is Vector4 or had != v:
		m.set_shader_parameter(name, v)

func _clear(from: Vector3, at: Vector3) -> bool:
	if _plan == null:
		return true
	var up := _WALL_MOVE.LEVEL_HEIGHT
	return Sight.has_line_of_sight(_plan, Sight.Point3.make(from.x, from.y, from.z, 1 if from.y >= up else 0), Sight.Point3.make(at.x, at.y, at.z, 1 if at.y >= up else 0))

## The carried lamps that are on (client/lamp_view.gd beams), each [where, the way it points, its reach, its strength].
static func lamps_of(beams: Variant) -> Array:
	var out: Array = []
	if beams is Dictionary:
		for id: String in beams:
			var b: Variant = beams[id]
			if is_instance_valid(b) and (b as SpotLight3D).visible and (b as SpotLight3D).light_energy > 0.0:
				var s := b as SpotLight3D
				out.append([s.global_position, -s.global_basis.z.normalized(), s.spot_range, minf(1.0, s.light_energy / LampViewScript.BEAM_ENERGY)])
	return out

## The flares burning (client/flare_view.gd lights), each [where, its strength].
static func flares_of(lights: Variant) -> Array:
	var out: Array = []
	if lights is Dictionary:
		for id: int in lights:
			var b: Variant = lights[id]
			if is_instance_valid(b) and (b as OmniLight3D).light_energy > 0.0:
				out.append([(b as OmniLight3D).global_position, minf(1.0, (b as OmniLight3D).light_energy / FLARE_FULL)])
	return out

## The shader's lamp_on() and its flare, at a point.
static func lamp_glow(l: Array, at: Vector3) -> float:
	var d: Vector3 = at - (l[0] as Vector3)
	var far := maxf(d.length(), 0.001)
	return float(l[3]) * smoothstep(cos(deg_to_rad(Lamp.HALF_DEG)), cos(deg_to_rad(Lamp.HALF_DEG * 0.5)), (d / far).dot(l[1])) \
		* (1.0 - smoothstep(float(l[2]) * 0.6, float(l[2]), far))

static func flare_glow(f: Array, at: Vector3) -> float:
	return float(f[1]) * (1.0 - smoothstep(FLARE_REACH * 0.5, FLARE_REACH, at.distance_to(f[0])))

static func _within(l: Array, at: Vector3) -> bool:
	return at.distance_to(l[0]) < float(l[2]) + Rules.PAINT_SIZE

## How much of the picture shows at a point: 0 none of it (the smudge), 1 all of it.
static func glow_at(at: Vector3, lamps: Array, flares: Array) -> float:
	var g := 0.0
	for l: Array in lamps:
		g += lamp_glow(l, at)
	for f: Array in flares:
		g += flare_glow(f, at)
	return clampf(g, 0.0, 1.0)

# --- the pictures -------------------------------------------------------------------------------------

static var _pictures := {}

## Picture i by itself, white on clear, from the sheet (or drawn here when the sheet is missing).
static func picture(i: int) -> Texture2D:
	if not _pictures.has(i):
		var img: Image = null
		var path := DIR + "pictures.png"
		if ResourceLoader.exists(path):
			var whole := (load(path) as Texture2D).get_image()
			if whole != null:
				if whole.is_compressed():
					whole.decompress()
				whole.convert(Image.FORMAT_RGBA8)
				img = whole.get_region(Rect2i(i * CELL, 0, CELL, CELL))
		if img == null:
			img = drawn_picture(i)
		img.generate_mipmaps()
		_pictures[i] = ImageTexture.create_from_image(img)
	return _pictures[i]

## A plain picture i (Rules.PICTURES), drawn from outlines in a square from -1 to 1, y up.
static func drawn_picture(i: int, size := 96) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for y in size:
		for x in size:
			var p := Vector2((x + 0.5) / size * 2.3 - 1.15, 1.15 - (y + 0.5) / size * 2.3)
			if _in_picture(i, p):
				img.set_pixel(x, y, Color.WHITE)
	return img

static func _in_picture(i: int, p: Vector2) -> bool:
	match Rules.PICTURES[i]:
		&"cross":
			return (absf(p.x) < 0.27 and absf(p.y) < 0.82) or (absf(p.y) < 0.27 and absf(p.x) < 0.82)
		&"eye":
			var lid := 0.53 * pow(maxf(0.0, cos(clampf(p.x / 0.92, -1.0, 1.0) * PI * 0.5)), 0.85)
			var inner := 0.36 * pow(maxf(0.0, cos(clampf(p.x / 0.74, -1.0, 1.0) * PI * 0.5)), 0.85)
			return (absf(p.y) < lid and absf(p.y) >= inner) or p.length() < 0.27
		&"drop":
			return p.distance_to(Vector2(0, -0.3)) < 0.54 or (p.y > -0.05 and p.y < 0.9 and absf(p.x) < (0.9 - p.y) * 0.5)
		&"tooth":
			var top := absf(p.x) < 0.74 and p.y < 0.72 - 0.16 * cos(p.x * 6.0) and p.y > -0.1
			var root := p.y <= -0.1 and p.y > -0.84 and absf(absf(p.x) - 0.40) < 0.26 * (p.y + 0.95) / 0.85
			return top or root
		&"heart":
			return p.distance_to(Vector2(-0.4, 0.34)) < 0.45 or p.distance_to(Vector2(0.4, 0.34)) < 0.45 or (p.y < 0.36 and p.y > -0.85 and absf(p.x) < (p.y + 0.85) * 0.68)
		&"bone":
			var q := p.rotated(deg_to_rad(-38.0))
			return (absf(q.x) < 0.6 and absf(q.y) < 0.14) or Vector2(absf(q.x), absf(q.y)).distance_to(Vector2(0.62, 0.19)) < 0.225
	return false
