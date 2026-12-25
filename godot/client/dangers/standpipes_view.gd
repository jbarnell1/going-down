# The standpipes on screen (PZ3; the rules are sim/dangers/standpipes.gd). One view for the whole set: the pump chest at
# the record's own place, and the three pipes where its codes put them.
#
# Everything drawn is the host's: a valve stands as its digit says, its water runs while it is open, the lid goes by the
# record's state and since in host time, so one who joins late sees it as it stands. The water of a test and its note are
# the host's cue, on every screen at once. The aim (press_of) is only what this screen offers.
#
# WHAT IT SAYS WITHOUT WORDS. The pipes are all alike, and none is marked. A tap tried gives its note and shows its water:
#   low  slow heavy drops        middle  one thin run        high  a fine spray
# On the chest's lid three pipes are scratched side by side, thick, middle and thin, an arrow from each to the next, under
# each its own water drawn as it looks at the spout, and after the last an open padlock. So the lid says the order, by ear
# (a thick pipe sounds low) and by eye. As a valve opens its pipe on the lid fills with light, and at the third the
# padlock on the chest falls open. A wrong valve: all three spit and shriek, and the lid is dull again; while they are
# jammed after it a wheel only jerks under a hand, and only the test is offered.
#   An open pipe runs twice as thick as a tested one, and is heard running for a few metres.
#   A shut pipe knocks now and then, as old pipes do (knock_time): the same knock at all three, so it tells where a pipe is
#   and nothing of its note, and no water is drawn with it. It is a thing of the garden: no resident is told of it.
#
# The models are the lead's (assets/props/standpipes: pipe, valve with its origin on its axle, chest, lid with its origin
# on its hinge, padlock with its origin in its shackle; assets_src/blender/standpipes). The drawing on the lid and the water
# are made here. The envelope and what lies beside it are the first two locks' own models.
#
# Words: F  TEST    HOLD F  OPEN at a pipe (its bar fills while the key is kept down), F  TEST
# while they are jammed, F  OPEN at the chest, F  TAKE at what is in it, and nothing else. Locked, F at the chest is a dull thunk and the padlock jumps.
# Sounds: the notes, the whistles, the shrieks, the knock and the running water are files made from arithmetic
# (assets_src/sfx/dangers/standpipes.mjs). A note is an effect heard for a few metres (NOTE). A whistle and a shriek are heard
# across the garden, as the Groundskeeper hears them: no thicket muffles them for the crew (FAR); at their strongest,
# beside the pipe, they are 3.5 dB under the voice (MIX.md; the roost going up is as loud, a scare may be 4 over it).
# The rest are files the game has: the locked lid and the falling lock search/locker.ogg, the lid
# prison/cell_door.ogg, the envelope, the flare and the carton as the breakers'.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/standpipes.gd")
const Level = preload("res://client/level.gd")

const DIR := "res://assets/props/standpipes/"
const LOCK_DIR := "res://assets/props/dispensary/"
const FLARE_DIR := "res://assets/props/breakers/"

const TEST := "F  TEST    HOLD F  OPEN"
const JAMMED := "F  TEST"
const OPEN := "F  OPEN"
const TAKE := "F  TAKE"

const RUST := Color(0.36, 0.20, 0.12)
const IRON := Color(0.21, 0.22, 0.20)
const PAINT := Color(0.44, 0.13, 0.09)
const SCRATCH := Color(0.74, 0.72, 0.64)
const LIT := Color(0.62, 0.90, 1.0)
const WATER := Color(0.66, 0.78, 0.82)
const AIMED := 1.45

## The valve's wheel on its pipe, the spout's mouth, the lid's hinge (each in its own piece's frame).
const AXLE := Vector3(0.0, Rules.VALVE_Y, 0.09)
const MOUTH := Vector3(0.0, Rules.SPOUT_Y, 0.17)
const HINGE := Vector3(0.0, Rules.BODY_TALL, 0.0)
const LID_TALL := Rules.TALL - Rules.BODY_TALL
## As far as the lid goes before it would touch the wall behind.
const LID_TURN := deg_to_rad(75.0)
const VALVE_TURN := TAU * 0.75
## How far a jammed wheel gives under a hand before it springs back.
const JERK := 0.14
## The padlock on the chest's front, and how long it takes to fall.
const LOCK_AT := Vector3(0.0, 0.62, Rules.DEEP + 0.03)
const FALL := 0.35
## How long a tested tap's water is seen.
const SHOW := 2.0
## The low note's drops: how far apart they hang, and how long one takes to come to the next one's place.
const DROP_APART := 0.185
const DROP_EVERY := 0.45

const SFX_DIR := "res://assets/sfx/dangers/standpipes/"
## [unit size, how far heard (m)]: a tap's note, clear at 5 m and gone by 12 (to the garden it is a step on moss, and it was
## heard at 20 m and more); the chest's lid, which counts for as little; a whistle and a shriek, as loud as beside the pipe
## for some eight metres and then falling away slowly, over a garden 68 m a side; a shut pipe's knock, clear at 5 m and gone by 9; an open one's running water.
const NOTE := [3.0, 12.0]
const LID := [2.0, 12.0]
const FAR := [14.0, 200.0]
const NEAR := [5.0, 10.0]
const RUNNING := [1.5, 8.0]
const KEYS: Array[String] = ["low", "middle", "high", "whistle_low", "whistle_middle", "whistle_high", "shriek_0", "shriek_1", "shriek_2", "knock", "run"]
## A shut pipe knocks every KNOCK_EVERY seconds, give or take KNOCK_WANDER at either end: 3 to 5 s apart.
const KNOCK_EVERY := 4.0
const KNOCK_WANDER := 0.5

const SND_THUNK := preload("res://assets/sfx/search/locker.ogg")
const SND_OPEN := preload("res://assets/sfx/prison/cell_door.ogg")
const SND_PAPER := preload("res://assets/sfx/search/paper.ogg")
const SND_DING := preload("res://assets/sfx/prison/teller_ding.ogg")
const SND_FLARE := preload("res://assets/sfx/search/pickup.ogg")
const SND_CARTON := preload("res://assets/sfx/search/carton.ogg")

static var _sounds := {}
static var _meshes := {}

var pipes: Array[Node3D] = []
var valves: Array[Node3D] = []
var waters: Array[MeshInstance3D] = []
var bars: Array[MeshInstance3D] = []
var lid: Node3D = null
var padlock: Node3D = null
var envelope: Node3D = null
var gift: Node3D = null
## Per pipe: the look of its water now (-1 none, 0 to 2 its note's, 3 spitting), a test's look and until when, and since
## when a hand has been turning it.
var looks: Array[int] = [-1, -1, -1]
## Per pipe: whether its water runs full (open), the player of its running sound, and the number of its last knock.
var full: Array[bool] = [false, false, false]
var running: Array = [null, null, null]
var knocked: Array = [null, null, null]
var tested: Array = [[-1, -1.0], [-1, -1.0], [-1, -1.0]]
var turning: Array[float] = [-1.0, -1.0, -1.0]
var jump_until := -1.0
var aimed_at := -1

func build(rec: Dictionary, _ctx: Dictionary) -> void:
	var back := Transform3D(Basis(Vector3.UP, float(rec["yaw"])), Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))).affine_inverse()
	for i in 3:
		var code := int((rec["n"] as Array)[i])
		var at := Rules.pipe_at(code) + Vector3.UP * float(rec["y"])
		var p := _piece("pipe")
		p.name = "Pipe%d" % i
		p.transform = back * Transform3D(Basis(Vector3.UP, Rules.pipe_yaw(code)), at)
		add_child(p)
		pipes.append(p)
		var v := _piece("valve")
		v.position = AXLE
		p.add_child(v)
		valves.append(v)
		var w := MeshInstance3D.new()
		w.name = "Water"
		w.position = MOUTH
		w.material_override = Level.prop_material(WATER, null, false, 0.0, 0.12)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.visible = false
		p.add_child(w)
		waters.append(w)
	add_child(_piece("chest"))
	lid = _piece("lid")
	lid.position = HINGE
	add_child(lid)
	_draw_sign()
	padlock = _piece("padlock")
	padlock.position = LOCK_AT
	add_child(padlock)
	envelope = _piece("envelope")
	envelope.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 + 0.12), Vector3(-0.17, 0.51, 0.25))
	add_child(envelope)
	gift = _piece("flare" if int((rec["n"] as Array)[5]) == 0 else "carton")
	gift.position = Vector3(0.17, 0.51 if gift.name == "Flare" else 0.552, 0.25)
	gift.rotation.y = 0.4
	add_child(gift)
	for i in 3:
		valves[i].rotation.z = VALVE_TURN if Rules.valve(rec, i) in [1, 2, 3] else 0.0
	frame(rec, float(rec["since"]) + 100.0, 0.0)

# --- the pieces -----------------------------------------------------------------------------------------

static func path_of(what: String) -> String:
	return {"envelope": LOCK_DIR, "carton": LOCK_DIR, "flare": FLARE_DIR}.get(what, DIR) + what + ".glb"

func _piece(what: String) -> Node3D:
	var made: Array = preload("res://client/model_batch.gd").model(path_of(what))
	return _shown(what, made[0], Level.prop_material(Color.WHITE, made[1]))

static func _shown(what: String, mesh: Mesh, m: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _quad(s: SurfaceTool, c: Vector3, u: Vector3, v: Vector3, n: Vector3, col: Color) -> void:
	var p := [c - u - v, c + u - v, c + u + v, c - u + v]
	# Clockwise seen from the front, as the engine wants.
	for i: int in ([0, 2, 1, 0, 3, 2] if u.cross(v).dot(n) > 0.0 else [0, 1, 2, 0, 2, 3]):
		s.set_normal(n)
		s.set_color(col)
		s.set_uv(Vector2.ZERO)
		s.add_vertex(p[i])

## A six-sided rod with flat ends.
static func _rod(s: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP).normalized()
	var v := d.cross(u)
	for k in 6:
		var m := u * cos(TAU * (k + 0.5) / 6.0) + v * sin(TAU * (k + 0.5) / 6.0)
		_quad(s, (a + b) * 0.5 + m * r * cos(PI / 6.0), d.cross(m) * r * 0.5, d * a.distance_to(b) * 0.5, m, col)
	for e: float in [-1.0, 1.0]:
		var c := b if e > 0.0 else a
		_quad(s, c + d * e * 0.0005, u * r * 0.72, v * r * 0.72, d * e, col)

# --- the drawing on the lid -------------------------------------------------------------------------------

## The drawing, in metres on the lid: its size, and where the three pipes stand in it (from its left and its top) and how
## wide each is.
const SIGN := Vector2(0.68, 0.40)
const SIGN_PX := 400.0
const BARS := [[0.09, 0.075], [0.27, 0.042], [0.43, 0.018]]
const BAR_TOP := 0.035
const BAR_LONG := 0.155

## The drawing lies on the lid with its top at the hinge: read by who stands before the chest. Beside the picture each
## pipe is a strip of its own, which lights when its valve is open.
func _draw_sign() -> void:
	var top := LID_TALL + 0.003
	var mid := Rules.DEEP * 0.5 + 0.01
	var q := MeshInstance3D.new()
	q.name = "Sign"
	var pm := PlaneMesh.new()
	pm.size = SIGN
	q.mesh = pm
	q.position = Vector3(0, top, mid)
	if not _meshes.has("sign"):
		_meshes["sign"] = ImageTexture.create_from_image(sign_image())
	q.material_override = Level.prop_material(SCRATCH, _meshes["sign"], false, 0.5, 0.10)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lid.add_child(q)
	for b: Array in BARS:
		var mi := MeshInstance3D.new()
		mi.name = "Bar%d" % bars.size()
		var bm := BoxMesh.new()
		bm.size = Vector3(b[1] - 0.008, 0.004, BAR_LONG - 0.008)
		mi.mesh = bm
		mi.position = Vector3(float(b[0]) - SIGN.x * 0.5, top, mid - SIGN.y * 0.5 + BAR_TOP + BAR_LONG * 0.5)
		mi.material_override = Level.prop_material(IRON * 0.55, null)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lid.add_child(mi)
		bars.append(mi)

## The picture: white where the iron is scratched, clear elsewhere.
static func sign_image() -> Image:
	var img := Image.create_empty(int(SIGN.x * SIGN_PX), int(SIGN.y * SIGN_PX), true, Image.FORMAT_RGBA8)
	var line := 0.006
	for b: Array in BARS:
		# The pipe: its outline, a little bigger than its strip.
		_mark(img, Rect2(float(b[0]) - b[1] * 0.5 - line * 0.5, BAR_TOP - line * 0.5, b[1] + line, BAR_LONG + line))
	# Under the thick one heavy drops, under the middle one a thin run, under the thin one a spray.
	var under := BAR_TOP + BAR_LONG
	for k in 3:
		_dot(img, Vector2(BARS[0][0], under + 0.032 + k * 0.05), 0.0145)
	_mark(img, Rect2(float(BARS[1][0]) - 0.004, under + 0.014, 0.008, 0.135))
	for a in range(-3, 4):
		for k in 4:
			var out := Vector2(sin(a * 0.26), cos(a * 0.26))
			_dot(img, Vector2(BARS[2][0], under + 0.008) + out * (0.022 + 0.032 * k), 0.0045)
	# An arrow from each to the next, and from the last to the open padlock.
	for x: float in [0.19, 0.355, 0.495]:
		var y := BAR_TOP + BAR_LONG * 0.5
		_mark(img, Rect2(x - 0.028, y - 0.004, 0.05, 0.008))
		for k in 12:
			for s: float in [-1.0, 1.0]:
				_dot(img, Vector2(x + 0.026 - k * 0.0018, y + s * k * 0.0018), 0.0045)
	var lock := Vector2(0.618, BAR_TOP + BAR_LONG * 0.5 + 0.03)
	_mark(img, Rect2(lock.x - 0.038, lock.y - 0.025, 0.076, 0.06))
	# Its bow, swung up and clear on one side.
	for k in 25:
		var a := PI * k / 24.0
		_dot(img, lock + Vector2(-0.024 - 0.024 + cos(a) * 0.024, -0.055 - sin(a) * 0.026), 0.0055)
	_mark(img, Rect2(lock.x - 0.0295, lock.y - 0.055, 0.011, 0.035))
	img.generate_mipmaps()
	return img

static func _mark(img: Image, r: Rect2) -> void:
	img.fill_rect(Rect2i(Vector2i((r.position * SIGN_PX).round()), Vector2i((r.size * SIGN_PX).round())), Color.WHITE)

static func _dot(img: Image, at: Vector2, r: float) -> void:
	var c := at * SIGN_PX
	var m := r * SIGN_PX
	for y in range(maxi(0, int(c.y - m)), mini(img.get_height(), int(c.y + m) + 2)):
		for x in range(maxi(0, int(c.x - m)), mini(img.get_width(), int(c.x + m) + 2)):
			if Vector2(x + 0.5, y + 0.5).distance_to(c) <= m:
				img.set_pixel(x, y, Color.WHITE)

# --- the water ----------------------------------------------------------------------------------------------

## The water of look `i` at the mouth of a spout: 0 three heavy drops one over the other, as on the lid, 1 a thin run, 2 a
## fine spray, 3 all of it spitting. `thick`: twice as thick, an open pipe's.
static func _water(i: int, thick := false) -> Mesh:
	var key := "water_%d_%s" % [i, thick]
	var fat := 2.0 if thick else 1.0
	if not _meshes.has(key):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		match i:
			0:
				for k in 3:
					var y := -DROP_APART * k
					_rod(s, Vector3(0, y - 0.03, 0), Vector3(0, y + 0.02, 0), 0.024 * fat, Color.WHITE)
					_rod(s, Vector3(0, y + 0.02, 0), Vector3(0, y + 0.05, 0), 0.010 * fat, Color.WHITE)
			1:
				_rod(s, Vector3.ZERO, Vector3(0, -Rules.SPOUT_Y + 0.02, 0), 0.007 * fat, Color.WHITE)
			_:
				# Streaks thrown out and down in a fan, each a little arc of three.
				for k in (14 if i == 2 else 22):
					var a := (k * 0.618 - floorf(k * 0.618) - 0.5) * (2.0 if i == 2 else 5.0)
					var v := Vector3(sin(a), 0.35 + 0.5 * fposmod(k * 0.37, 1.0), cos(a)) * (0.9 if i == 2 else 1.5)
					for j in 3:
						var t := 0.06 + 0.11 * j + 0.05 * fposmod(k * 0.71, 1.0)
						var p := v * t + Vector3.DOWN * 4.9 * t * t
						var q := v * (t + 0.03) + Vector3.DOWN * 4.9 * (t + 0.03) * (t + 0.03)
						_rod(s, p, q, 0.0032 * fat if i == 2 else 0.005, Color.WHITE)
		_meshes[key] = s.commit()
	return _meshes[key]

func _pour(i: int, look: int, thick: bool, ht: float) -> void:
	var w := waters[i]
	if look != looks[i] or thick != full[i]:
		looks[i] = look
		full[i] = thick
		w.visible = look >= 0
		if look >= 0:
			w.mesh = _water(look, thick)
			w.transform = Transform3D(Basis.IDENTITY, MOUTH)
	match look:
		0:
			# Each falls to where the next one was, so there are always three.
			w.position.y = MOUTH.y - DROP_APART * fposmod(ht, DROP_EVERY) / DROP_EVERY
		1:
			w.scale.x = 1.0 + 0.12 * sin(ht * 31.0)
		2, 3:
			# The streaks jump from place to place a dozen times a second.
			w.rotation.y = 0.35 * sin(floorf(ht * 12.0) * 2.4)

# --- the host's news --------------------------------------------------------------------------------------

func _pipe_near(e: Dictionary) -> int:
	var at := Vector3(float(e.get("x", 0.0)), 0.0, float(e.get("z", 0.0)))
	var best := 0
	for i in 3:
		if _mouth(i).distance_to(at) < _mouth(best).distance_to(at):
			best = i
	return best

## Where pipe `i` is heard from.
func _mouth(i: int) -> Vector3:
	return (transform if not is_inside_tree() else global_transform) * (pipes[i].transform * AXLE)

func event(e: Dictionary, ht: float) -> void:
	match str(e.get("type", "")):
		"dangerCue":
			var cue := str(e["cue"])
			match cue:
				"low", "middle", "high":
					var i := _pipe_near(e)
					tested[i] = [["low", "middle", "high"].find(cue), ht + SHOW]
					var p := play_cue(_sound(cue), _mouth(i), &"effect")
					p.unit_size = NOTE[0]
					p.max_distance = NOTE[1]
				"whistle_low", "whistle_middle", "whistle_high":
					_far(_sound(cue), _pipe_near(e))
				"shriek":
					var i := _pipe_near(e)
					_far(_sound("shriek_%d" % i), i)
				"drop":
					play_cue(SND_THUNK, padlock.global_position, &"effect")
				"held":
					play_cue(SND_THUNK, padlock.global_position, &"effect", -6.0)
					jump_until = ht + 0.25
				"open":
					var p := play_cue(SND_OPEN, lid.global_position, &"effect")
					p.unit_size = LID[0]
					p.max_distance = LID[1]
		"dangerFound":
			play_cue(SND_PAPER, envelope.global_position, &"effect")
			if str(e.get("playerId", "")) == my_id():
				play_cue(SND_DING, envelope.global_position, &"ui", -4.0)
		"dangerFlare":
			play_cue(SND_FLARE, gift.global_position, &"effect")
		"dangerCarton":
			play_cue(SND_CARTON, gift.global_position, &"effect")

## Across the garden, and through the thicket: what the Groundskeeper comes to, the crew hears.
func _far(stream: AudioStream, i: int) -> void:
	var p := play_cue(stream, _mouth(i), &"effect")
	p.unit_size = FAR[0]
	p.max_distance = FAR[1]
	p.volume_db = Sfx.BASE_DB
	p.attenuation_filter_cutoff_hz = CLEAR_CUTOFF_HZ
	p.set_meta(&"muffled", false)
	p.set_meta(&"wall_db", 0.0)

## When pipe `i` (its code) knocks for the `k`th time, in host time: every screen hears the same, and no two pipes at once.
static func knock_time(i: int, code: int, k: int) -> float:
	var wander := sin(code * 12.9898 + k * 78.233) * 43758.5453
	return KNOCK_EVERY * (k + i / 3.0) + KNOCK_WANDER * (2.0 * (wander - floorf(wander)) - 1.0)

func _knock(i: int, code: int, dry: bool, ht: float) -> void:
	var k := floori((ht + KNOCK_WANDER) / KNOCK_EVERY - i / 3.0)
	if knock_time(i, code, k) > ht:
		k -= 1
	var late := ht - knock_time(i, code, k)
	if knocked[i] != null and k > int(knocked[i]) and dry and late < 0.3:
		var p := play_cue(_sound("knock"), _mouth(i), &"effect", 0.0, late)
		p.unit_size = NEAR[0]
		p.max_distance = NEAR[1]
	knocked[i] = k

## The running water of pipe `i`, for as long as it is open.
func _run_water(i: int, open: bool) -> void:
	if open == (running[i] != null):
		return
	if open:
		running[i] = play_loop(_sound("run"), _mouth(i), &"effect", 0.0, i * 0.9)
		running[i].unit_size = RUNNING[0]
		running[i].max_distance = RUNNING[1]
	else:
		running[i].queue_free()
		running[i] = null

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	# The sounds are read one a frame as the floor begins, so none is waited for later.
	for key in KEYS:
		if not _sounds.has(key):
			_sound(key)
			break
	var state := StringName(str(rec["state"]))
	var jammed := state == &"shriek"
	var spit := jammed and ht - float(rec["since"]) < Rules.SHRIEK
	for i in 3:
		var d := Rules.valve(rec, i)
		var open := d in [1, 2, 3]
		if d != Rules.TURNING or jammed:
			turning[i] = -1.0
		elif turning[i] < 0.0:
			turning[i] = ht
		# Under a hand it goes round as the hand is kept there; let go or shrieked shut it spins back. Jammed it only jerks.
		var want := VALVE_TURN if open else (VALVE_TURN * clampf((ht - turning[i]) / Rules.HOLD, 0.0, 1.0) if turning[i] >= 0.0 else 0.0)
		if jammed and d == Rules.TURNING:
			want = JERK * maxf(0.0, sin(ht * 21.0))
		valves[i].rotation.z = move_toward(valves[i].rotation.z, want, VALVE_TURN / 0.25 * delta)
		var test: Array = tested[i]
		_pour(i, 3 if spit else (d - 1 if open else (int(test[0]) if ht < float(test[1]) else -1)), open and not spit, ht)
		_run_water(i, open)
		_knock(i, int((rec["n"] as Array)[i]), not open and looks[i] < 0, ht)
	var have := 3 if state in [&"free", &"opening", &"open"] else Rules.opened(rec)
	for i in 3:
		var m := bars[i].material_override as ShaderMaterial
		m.set_shader_parameter("albedo", LIT if i < have else IRON * 0.55)
		m.set_shader_parameter("emit", 0.7 if i < have else 0.0)
	_pose_chest(rec, state, ht)

## How far the lid is up (0 to 1) in `state` that began `t` seconds ago.
static func swing(state: StringName, t: float) -> float:
	match state:
		&"opening":
			return smoothstep(0.0, Rules.OPEN, t)
		&"open":
			return 1.0
	return 0.0

func _pose_chest(rec: Dictionary, state: StringName, ht: float) -> void:
	var t := maxf(0.0, ht - float(rec["since"]))
	lid.rotation.x = -LID_TURN * swing(state, t)
	# The padlock: on its hasp, jumping at a try; free, it falls open to the ground before the chest and lies there.
	var fallen := 0.0
	if state in [&"free", &"opening", &"open"]:
		fallen = 1.0 if state != &"free" else clampf(t / FALL, 0.0, 1.0)
	var jump := 0.25 * sin(ht * 60.0) if fallen <= 0.0 and ht < jump_until else 0.0
	padlock.position = LOCK_AT + Vector3(0.04 * fallen, -(LOCK_AT.y - 0.02) * fallen * fallen, 0.05 * fallen)
	padlock.rotation = Vector3(-PI * 0.5 * fallen, 0.5 * fallen, jump)
	var taken := int((rec["n"] as Array)[4])
	var in_sight := state in [&"opening", &"open"]
	envelope.visible = taken & 1 == 0 and in_sight
	gift.visible = taken & 2 == 0 and in_sight

# --- the aim -------------------------------------------------------------------------------------------

## What F would do for a player looking so: [the prompt, the thing's number], or [].
func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var i := -1
	if not look.is_empty() and int(look["level"]) == int(rec["level"]):
		i = Rules.aimed(rec, look["at"], float(look["yaw"]), float(look["pitch"]))
		if i >= 0 and walled_off(Rules.thing_at(rec, i), look["at"], i == aimed_at):
			i = -1
	if i != aimed_at:
		_brighten(aimed_at, 1.0)
		_brighten(i, AIMED)
		aimed_at = i
	if i < 0:
		return []
	if i < Rules.LID:
		return [JAMMED if StringName(str(rec["state"])) == &"shriek" else TEST, i]
	return [OPEN if i in [Rules.LID, Rules.TRY] else TAKE, i]

## The prompt's bar at a pipe: how much of the hold is done while this player keeps F down, as the host has it; no bar
## where holding does nothing.
func press_fill_of(rec: Dictionary, holding: bool) -> float:
	if aimed_at < 0 or aimed_at >= Rules.LID or StringName(str(rec["state"])) == &"shriek":
		return -1.0
	if not holding or turning[aimed_at] < 0.0:
		return 0.0
	return clampf((float(base.get("ht")) - turning[aimed_at]) / Rules.HOLD, 0.0, 1.0)

func _brighten(i: int, by: float) -> void:
	var n: Node3D = null
	if i >= 0 and i < Rules.LID:
		n = valves[i]
	elif i in [Rules.LID, Rules.TRY]:
		n = padlock
	elif i == Rules.ENVELOPE:
		n = envelope
	elif i == Rules.GIFT:
		n = gift
	if n != null:
		((n as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("albedo", Color(by, by, by))

# --- the sounds -------------------------------------------------------------------------------------------

## One of the standpipes' own sounds (KEYS), looping or not as it should.
static func _sound(key: String) -> AudioStream:
	if not _sounds.has(key):
		var st := (load(SFX_DIR + "standpipe_%s.ogg" % key) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		st.loop = key == "run"
		_sounds[key] = st
	return _sounds[key]
