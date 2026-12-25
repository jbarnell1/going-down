# The counterweight on screen (PZ4; the rules are sim/dangers/counterweight.gd). One view for all of it: it stands at the
# plate (the record's own place), and the bundle, its pulley and the rope are drawn where the record's numbers put them.
#
# Everything drawn is the host's: how far down the bundle hangs follows from the state, since and the numbers in host time
# (Rules.fall_of), the bags lie where the count says, so one who joins late sees it as it stands. The aim (press_of) is
# only what this screen offers.
#
# WHAT IT SAYS WITHOUT WORDS. One rope, from the plate up its post, through the wall, over the gap, through the other
# wall and over a pulley to the bundle: whoever finds one end can follow it to the other. One weight: the plate dips a
# little, the rope creaks, the bundle sinks a hand's breadth and swings. Two: it comes down.
#
# The models are the lead's (assets/props/counterweight, assets_src/blender/counterweight): plate, bag, load (origin at its
# hook), pulley (origin where it hangs), post. Any that is not there yet is drawn as a plain box of its size. The load and
# the pulley are drawn at SMALL of their size: the homes' ceiling is 2.91 m up. The envelope, the flare and the carton are
# the first two locks' own.
#
# The strip of red rag on the rope at the plate runs up and down with the bundle.
#
# Words: HOLD F  THROW at the stack (its bar fills while the key is kept down), F  TAKE at the bundle while it is down.
# Sounds, all files the game has: a bag's landing orderly/thud.ogg, the bags sliding player/slide_under.ogg and the thud,
# the rope dangers/grabber/creak.wav at both of its ends, the pulley's pawl recreation/payroll/lever.wav at the bundle;
# the envelope, the flare and the carton as the standpipes'. The Ward's own rope sound (playroom/net_flap.ogg) is not used:
# there it means that the Rigger comes.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/counterweight.gd")
const Level = preload("res://client/level.gd")
const Batch = preload("res://client/model_batch.gd")

const DIR := "res://assets/props/counterweight/"
const LOCK_DIR := "res://assets/props/dispensary/"
const FLARE_DIR := "res://assets/props/breakers/"

const THROW := "HOLD F  THROW"
const TAKE := "F  TAKE"
const AIMED := 1.45

## The models' sizes, for the stand-ins: [size, the middle of it from its origin, colour].
const STAND_INS := {
	"plate": [Vector3(1.10, 0.10, 1.10), Vector3(0, 0.05, 0), Color(0.30, 0.31, 0.32)],
	"bag": [Vector3(0.55, 0.20, 0.34), Vector3(0, 0.10, 0), Color(0.50, 0.42, 0.29)],
	"load": [Vector3(0.66, 0.955, 0.55), Vector3(0, -0.4775, 0), Color(0.42, 0.33, 0.24)],
	"pulley": [Vector3(0.12, 0.42, 0.26), Vector3(0, -0.21, 0), Color(0.22, 0.23, 0.24)],
	"post": [Vector3(0.12, 2.30, 0.12), Vector3(0, 1.15, 0), Color(0.24, 0.24, 0.23)],
}
const SMALL := 0.62
## How far out the bundle's front comes where the envelope and the other thing are tucked under its net (metres, as drawn).
const FRONT := 0.147
## Where the pulley hangs over the floor under it, and its wheel (the model's, drawn SMALL).
const CEILING := 2.92
const WHEEL_DOWN := 0.290 * SMALL
const WHEEL_R := 0.130 * SMALL
## The post's wheel, and the ring on the plate's back edge the rope is tied to.
const POST_WHEEL_R := 0.085
const RING := Vector3(0.0, 0.196, -0.475)
const ROPE := 0.035
const ROPE_COLOUR := Color(0.62, 0.50, 0.40)
const COLLAR := Color(0.20, 0.21, 0.22)
## The strip of red rag knotted round the rope at the plate, this high while the bundle is up. It runs up the post by as
## much as the bundle comes down, so who stands at the plate sees that something far off moved, and by how much.
const RAG_UP := 1.05
const RAG_COLOUR := Color(0.58, 0.09, 0.07)
## Its knot and its two ends: [size, middle].
const RAG: Array = [[Vector3(0.075, 0.07, 0.075), Vector3.ZERO], [Vector3(0.06, 0.20, 0.028), Vector3(-0.045, -0.11, 0.045)],
	[Vector3(0.055, 0.14, 0.028), Vector3(0.045, -0.08, 0.055)]]

## The plate sinks this much for one weight and for two (metres), at this speed (m/s).
const DIPS := {&"one": 0.02, &"down": 0.045}
const DIP_SPEED := 0.12
const TREAD := 0.094
## The bags on the plate: along its back, so its front is free to stand on; the third before the ring the rope is tied to.
const LAID: Array[Vector3] = [Vector3(-0.37, TREAD, -0.24), Vector3(0.37, TREAD, -0.24), Vector3(0.0, TREAD, -0.11)]
## A bag flies over in this long, this high; sliding back they take this long.
const FLY := 0.28
const FLY_HIGH := 0.35
const SLIDE := 0.5
const TIP := deg_to_rad(7.0)
## The bundle swings after it is moved: this far (radians), this often a second, and this long.
const SWING := 0.10
const SWING_HZ := 0.45
const SWING_FOR := 5.0
## The rope's creak lasts this long (seconds) before it fades.
const CREAK_FOR := 0.45

const SND_THUD := preload("res://assets/sfx/orderly/thud.ogg")
const SND_SLIDE := preload("res://assets/sfx/player/slide_under.ogg")
const SND_CREAK := preload("res://assets/sfx/dangers/grabber/creak.wav")
const SND_PAWL := preload("res://assets/sfx/recreation/payroll/lever.wav")
const SND_PAPER := preload("res://assets/sfx/search/paper.ogg")
const SND_DING := preload("res://assets/sfx/prison/teller_ding.ogg")
const SND_FLARE := preload("res://assets/sfx/search/pickup.ogg")
const SND_CARTON := preload("res://assets/sfx/search/carton.ogg")
## [unit size, how far heard (m)]: a thud is told from the Ward's hum to some 16 m, about as far as the Rigger
## hears it (Rules.THUD_LOUD; it was heard at 20 and more); a creak its own house.
const FAR := [6.0, 24.0]
const NEAR := [3.0, 20.0]

static var _creak: AudioStreamWAV = null

var plate: Node3D = null
var bags: Array[Node3D] = []
var bundle: Node3D = null
var envelope: Node3D = null
var gift: Node3D = null
## The rope's pieces: ring to post, post to its wall, over the gap, to the pulley, down to the bundle.
var ropes: Array[MeshInstance3D] = []
var rag: MeshInstance3D = null
var aimed_at := -1
## Per bag: [from, to, since when, how long, how high it flies].
var moves: Array = []
var _back := Transform3D.IDENTITY
var _bundle_turn := 0.0
var _dip := 0.0
var _held := false
var _hold_from := -1.0
var _count := -1
## Sounds waiting for their moment: [host time, stream, where, how far, trim].
var _later: Array = []
## The creak that is due: [host time, from where in the sound, trim], or []; and when the last bag thrown lands.
var _creak_at: Array = []
var _landing := -1.0

func build(rec: Dictionary, ctx: Dictionary) -> void:
	_back = Transform3D(Basis(Vector3.UP, float(rec["yaw"])), Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))).affine_inverse()
	_bundle_turn = float((rec["n"] as Array)[3]) - float(rec["yaw"])
	plate = _piece("plate")
	add_child(plate)
	var post := _piece("post")
	post.position = Vector3(0, 0, Rules.POST_Z)
	add_child(post)
	for i in Rules.BAGS:
		var b := _piece("bag")
		b.name = "Bag%d" % i
		b.rotation.y = PI * 0.5 + (0.06 if i % 2 == 0 else -0.05)
		add_child(b)
		bags.append(b)
		var at := _bag_place(rec, i)
		moves.append([at, at, -100.0, 0.01, 0.0])
	_count = Rules.bags_on(rec)
	var under := _back * Rules.under_of(rec)
	var pulley := _piece("pulley")
	pulley.position = under + Vector3.UP * CEILING
	pulley.rotation.y = _bundle_turn
	pulley.scale = Vector3.ONE * SMALL
	add_child(pulley)
	bundle = Node3D.new()
	bundle.name = "Bundle"
	add_child(bundle)
	var load_ := _piece("load")
	load_.scale = Vector3.ONE * SMALL
	bundle.add_child(load_)
	# What is in it sticks out of the net at its front.
	envelope = _piece("envelope")
	envelope.transform = Transform3D(Basis(Vector3.UP, 0.15) * Basis(Vector3.BACK, 0.35), Vector3(-0.07, -Rules.LOAD_TALL * 0.42, FRONT + 0.012))
	bundle.add_child(envelope)
	gift = _piece("carton" if Rules.is_carton(rec) else "flare")
	gift.transform = Transform3D(Basis(Vector3.BACK, 1.1), Vector3(0.08, -Rules.LOAD_TALL * 0.68, FRONT + 0.024))
	bundle.add_child(gift)
	var node: Variant = ctx.get("ward_node")
	var skin: Variant = node.view.colors.get("rope") if node != null and is_instance_valid(node) and node.get("view") != null else null
	var rope: Material = skin if skin is Material else Level.prop_material(ROPE_COLOUR)
	for i in 5:
		var mi := MeshInstance3D.new()
		mi.name = "Rope%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(ROPE, ROPE, 1.0)
		mi.mesh = box
		mi.material_override = rope
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		ropes.append(mi)
	rag = MeshInstance3D.new()
	rag.name = "Rag"
	var cloth := SurfaceTool.new()
	for part: Array in RAG:
		var strip := BoxMesh.new()
		strip.size = part[0]
		cloth.append_from(strip, 0, Transform3D(Basis.IDENTITY, part[1]))
	rag.mesh = cloth.commit()
	rag.material_override = Level.prop_material(RAG_COLOUR)
	rag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rag)
	# Where it goes through a wall, an iron collar on the wall.
	var holes: Array[Vector3] = Rules.rope_holes(ctx["ward"], rec) if ctx.get("ward") != null else [] as Array[Vector3]
	var wheel := Vector3(0, Rules.POST_TOP + POST_WHEEL_R, Rules.POST_Z)
	var over := under + Vector3.UP * (CEILING - WHEEL_DOWN + WHEEL_R)
	if holes.size() == 2:
		var a := _back * holes[0]
		var b := _back * holes[1]
		_span(1, wheel, a)
		_span(2, a, b)
		_span(3, b, over)
		for h: Vector3 in [a, b]:
			var ring := MeshInstance3D.new()
			ring.name = "Collar"
			var box := BoxMesh.new()
			box.size = Vector3(0.16, 0.16, 0.34)
			ring.mesh = box
			ring.material_override = Level.prop_material(COLLAR)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.transform = Transform3D(Basis.looking_at((b - a) * Vector3(1, 0, 1), Vector3.UP), h)
			add_child(ring)
	else:
		_span(1, wheel, over)
		ropes[2].visible = false
		ropes[3].visible = false
	_dip = float(DIPS.get(StringName(str(rec["state"])), 0.0))
	frame(rec, float(rec["since"]) + 100.0, 0.0)

# --- the pieces -----------------------------------------------------------------------------------------

static func path_of(what: String) -> String:
	return {"envelope": LOCK_DIR, "carton": LOCK_DIR, "flare": FLARE_DIR}.get(what, DIR) + what + ".glb"

static func _piece(what: String) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ResourceLoader.exists(path_of(what)):
		var made: Array = Batch.model(path_of(what))
		mi.mesh = made[0]
		mi.material_override = Level.prop_material(Color.WHITE, made[1])
		return mi
	var row: Array = STAND_INS[what]
	var s := SurfaceTool.new()
	var box := BoxMesh.new()
	box.size = row[0]
	s.append_from(box, 0, Transform3D(Basis.IDENTITY, row[1]))
	mi.mesh = s.commit()
	mi.material_override = Level.prop_material(row[2])
	mi.set_meta(&"plain", row[2])
	return mi

## Rope piece `i` from `a` to `b` (this node's frame).
func _span(i: int, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var long := maxf(d.length(), 0.001)
	ropes[i].transform = Transform3D(Basis.looking_at(d / long, Vector3.FORWARD if absf(d.y) > long * 0.99 else Vector3.UP) * Basis.from_scale(Vector3(1, 1, long + ROPE * 0.5)), (a + b) * 0.5)

## Where bag `i` lies: thrown on, on the plate; else in the stack, the first to go on top.
static func _bag_place(rec: Dictionary, i: int) -> Vector3:
	if i < Rules.bags_on(rec):
		return LAID[i]
	return Vector3(Rules.STACK_X * Rules.side_of(rec), Rules.BAG.y * float(Rules.BAGS - 1 - i), Rules.STACK_Z)

# --- the host's news --------------------------------------------------------------------------------------

func _plate_at() -> Vector3:
	return (transform if not is_inside_tree() else global_transform) * Vector3(0, 0.3, 0)

func _bundle_at() -> Vector3:
	return (transform if not is_inside_tree() else global_transform) * (bundle.position + Vector3.DOWN * 0.3)

func event(e: Dictionary, ht: float) -> void:
	match str(e.get("type", "")):
		"dangerCue":
			match str(e["cue"]):
				"thud":
					_landing = ht + FLY
					_later.append([_landing, SND_THUD, _plate_at(), FAR, 0.0])
				"slide":
					_play(SND_SLIDE, _plate_at(), NEAR, 0.0)
					_later.append([ht + SLIDE * 0.8, SND_THUD, _plate_at(), FAR, 0.0])
				"taut":
					_creaks(0.0, 0.0, ht)
				"haul":
					_creaks(0.6, 0.0, ht)
					_play(SND_PAWL, _bundle_at(), NEAR, 0.0)
					_later.append([ht + 0.75, SND_PAWL, _bundle_at(), NEAR, -3.0])
				"rise":
					_creaks(1.8, -6.0, ht)
					_play(SND_PAWL, _bundle_at(), NEAR, -6.0)
		"dangerFound":
			play_cue(SND_PAPER, _bundle_at(), &"effect")
			if str(e.get("playerId", "")) == my_id():
				play_cue(SND_DING, _bundle_at(), &"ui", -4.0)
		"dangerFlare":
			play_cue(SND_FLARE, _bundle_at(), &"effect")
		"dangerCarton":
			play_cue(SND_CARTON, _bundle_at(), &"effect")

## The rope creaks at the post and at the bundle as the plate moves (under a bag, when the bag lands), and no longer than
## that: `from` seconds into the sound, for CREAK_FOR. Not at all while the Ward's own rope sounds for the Rigger, whose
## line often loads at the same moment: that warning is his alone.
func _creaks(from: float, trim: float, ht: float) -> void:
	_creak_at = [maxf(ht, _landing), from, trim]

func _creak_now(ht: float) -> void:
	var from := float(_creak_at[1])
	var trim := float(_creak_at[2])
	_creak_at = []
	if _he_is_heard():
		return
	if _creak == null:
		_creak = SND_CREAK.duplicate() as AudioStreamWAV
		_creak.loop_mode = AudioStreamWAV.LOOP_DISABLED
	for at: Vector3 in [_plate_at() + Vector3.UP * 1.5, _bundle_at()]:
		var p := _play(_creak, at, NEAR, trim, from)
		p.set_meta(&"until", ht + CREAK_FOR)

## Whether the Ward's own warning (client/ward/view.gd, his line loading) is sounding on this screen.
func _he_is_heard() -> bool:
	var ctx: Variant = base.get("_ctx")
	var node: Variant = (ctx as Dictionary).get("ward_node") if ctx is Dictionary else null
	if node == null or not is_instance_valid(node) or node.get("view") == null:
		return false
	return (node.view.load_sound as AudioStreamPlayer3D).playing

func _play(stream: AudioStream, at: Vector3, reach: Array, trim: float, from := 0.0) -> AudioStreamPlayer3D:
	var p := play_cue(stream, at, &"effect", trim, from)
	p.unit_size = reach[0]
	p.max_distance = reach[1]
	return p

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	_sounds_now(ht, delta)
	_pose_bags(rec, ht)
	var state := StringName(str(rec["state"]))
	# Under a bag the plate gives when the bag lands, not when it leaves the hand.
	if state != &"done" and ht >= float((rec["n"] as Array)[6]) + FLY:
		_dip = move_toward(_dip, float(DIPS.get(state, 0.0)), DIP_SPEED * delta)
	plate.position.y = -_dip
	# The plate tips to the stack's side as the bags go.
	var gone := ht - float((rec["n"] as Array)[7])
	plate.rotation.z = -Rules.side_of(rec) * TIP * sin(PI * gone / SLIDE) if float((rec["n"] as Array)[7]) >= 0.0 and gone >= 0.0 and gone < SLIDE else 0.0
	var ring := RING + Vector3.DOWN * _dip
	var top := Vector3(0, Rules.POST_TOP, Rules.POST_Z + POST_WHEEL_R)
	_span(0, ring, top)
	rag.position = ring.lerp(top, (RAG_UP + (Rules.HOOK_UP - Rules.HOOK_DOWN) * Rules.fall_of(rec, ht) - ring.y) / (top.y - ring.y))
	var hook := _back * Rules.hook_of(rec, ht)
	bundle.position = hook
	var t := ht - float(rec["since"])
	var swing := SWING * exp(-t * 0.9) * sin(TAU * SWING_HZ * t) if t >= 0.0 and t < SWING_FOR and float(rec["since"]) > 0.0 else 0.0
	bundle.rotation = Vector3(swing * 0.6, _bundle_turn + swing, 0)
	_span(4, Vector3(hook.x, (_back * Rules.under_of(rec)).y + CEILING - WHEEL_DOWN, hook.z), hook)
	envelope.visible = Rules.taken(rec) & 1 == 0
	gift.visible = Rules.taken(rec) & 2 == 0

func _sounds_now(ht: float, delta: float) -> void:
	if not _creak_at.is_empty() and ht >= float(_creak_at[0]):
		_creak_now(ht)
	var wait: Array = []
	for row: Array in _later:
		if ht >= float(row[0]):
			_play(row[1], row[2], row[3], float(row[4]))
		else:
			wait.append(row)
	_later = wait
	# A creak cut short fades out.
	for c in get_children():
		if c is AudioStreamPlayer3D and c.has_meta(&"until") and ht >= float(c.get_meta(&"until")) and not c.is_queued_for_deletion():
			(c as AudioStreamPlayer3D).volume_db -= 90.0 * delta
			if ht >= float(c.get_meta(&"until")) + 0.4:
				c.queue_free()

func _pose_bags(rec: Dictionary, ht: float) -> void:
	var n: Array = rec["n"]
	for i in bags.size():
		var to := _bag_place(rec, i)
		var m: Array = moves[i]
		if m[1] != to:
			var on := i < Rules.bags_on(rec)
			moves[i] = [bags[i].position, to, float(n[6]) if on else float(n[7]), FLY if on else SLIDE, FLY_HIGH if on else 0.05]
			m = moves[i]
		var k := clampf((ht - float(m[2])) / float(m[3]), 0.0, 1.0)
		var at: Vector3 = (m[0] as Vector3).lerp(to, k) + Vector3.UP * float(m[4]) * sin(PI * k)
		bags[i].position = at - Vector3.UP * (_dip if i < Rules.bags_on(rec) else 0.0) * k

# --- the aim -------------------------------------------------------------------------------------------

## What F would do for a player looking so: [the prompt, the thing's number], or []. Nothing through a wall or a
## shut door, and nothing where F works a door or a winch.
func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var i := -1
	if not look.is_empty():
		i = Rules.aimed(rec, look["at"], float(look["yaw"]), float(look["pitch"]), float(base.get("ht")))
		if i >= 0 and (walled_off(Rules.thing_at(rec, i, float(base.get("ht"))), look["at"], i == aimed_at) or _at_a_door(rec, look["at"])):
			i = -1
	if i != aimed_at:
		_brighten(aimed_at, 1.0)
		_brighten(i, AIMED)
		aimed_at = i
	_count_hold(rec, bool(base.get("holding")))
	if i < 0:
		return []
	return [THROW if i == Rules.STACK else TAKE, i]

## The Ward as this screen's own player walks it, its doors as the host has them.
func _ward() -> Variant:
	var ctx: Variant = base.get("_ctx")
	return (ctx as Dictionary).get("ward") if ctx is Dictionary else null

func _at_a_door(rec: Dictionary, eye: Vector3) -> bool:
	var ward: Variant = _ward()
	if ward == null:
		return false
	# Whose floor they are on: the plate's or the bundle's, the nearer.
	var near := Vector2(eye.x - float(rec["x"]), eye.z - float(rec["z"])).length() < Vector2(eye.x - Rules.under_of(rec).x, eye.z - Rules.under_of(rec).z).length()
	return Rules.door_near(ward, Vector3(eye.x, float(rec["y"]) if near else Rules.under_of(rec).y, eye.z))

## The prompt's bar at the stack: how long this player has kept F down there, pressed there and not brought along from
## elsewhere (the host counts no other). A bag gone over, or the stack let out of sight, it is empty until F is pressed again.
func press_fill_of(_rec: Dictionary, _holding: bool) -> float:
	if aimed_at != Rules.STACK:
		return -1.0
	return clampf((float(base.get("ht")) - _hold_from) / Rules.THROW, 0.0, 1.0) if _hold_from >= 0.0 else 0.0

## Counted every frame, wherever they look: F already down as they turn to the stack was not pressed there.
func _count_hold(rec: Dictionary, holding: bool) -> void:
	if holding and not _held:
		_hold_from = float(base.get("ht"))
	if not holding or aimed_at != Rules.STACK or Rules.bags_on(rec) != _count:
		_hold_from = -1.0
	_held = holding
	_count = Rules.bags_on(rec)

func _brighten(i: int, by: float) -> void:
	var lit: Array[Node3D] = []
	if i == Rules.STACK:
		lit = bags
	elif i == Rules.TAKE:
		lit = [bundle.get_child(0), envelope, gift]
	for n in lit:
		var plain: Color = n.get_meta(&"plain", Color.WHITE)
		((n as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("albedo", Color(plain.r * by, plain.g * by, plain.b * by))
