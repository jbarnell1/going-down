# Dangers (DG7) on screen: the ceiling grabber (sim/dangers/grabber.gd). A deep cream enamel lamp on too long a cord
# from a ceiling rose and a reel, its bulb buzzing and its reel clicking every four seconds as the cord breathes a
# hand's width down and up; a long gaunt hand clutching the bulb, seen when you look up into the shade.
# Waking: the reel whirrs, the light flares a filament's orange-red, the shade drops and swings toward the one who woke
# it, the forearm slides out of the collar and the hand opens. Holding: the reel draws the hung player in from where
# they stood and up under the lamp, the forearm reaching down to their collar, the hand hooked in it, the whole lamp
# turning slowly with them, rattling when they kick, shaking while a crewmate cuts. A player who stands in the pool
# sees the bulb stutter, faster as they stay. Spent, the bulb stays low until the reel winds it back up. Dead: the shade on its side on the floor, the fingers limp, a frayed
# stub of cord swinging from the rose. Everything is from the record's state, since and numbers in host time, so every
# screen shows the same moment. The figure is assets/dangers/grabber/grabber.glb (assets_src/blender/dangers/grabber.py);
# its sounds are assets/sfx/dangers/grabber/ (assets_src/sfx/dangers/grabber.py). One light (a spot straight down), no shadows.
extends "res://client/dangers/kind_view.gd"

const MODEL := "res://assets/dangers/grabber/grabber.glb"
const SFX := "res://assets/sfx/dangers/grabber/"
## The figure's own measures (assets_src/blender/dangers/grabber.py).
const SHADE_DEPTH := 0.35
const ARM_TOP := -0.06
## The arm: upper arm and forearm (assets_src/blender/dangers/grabber.py UPPER, FORE), bent at the elbow, each
## segment scaled evenly and never past ARM_STRETCH.
const UPPER := 0.42
const MAX_REACH := 0.92
const FORE := 0.42
const ARM_STRETCH := 1.3
const REST_REACH := 0.07       # the wrist just under the collar, the hand round the bulb
const WAKE_REACH := 0.80       # waking: the spread hand down below the rim, in the light
## Holding: the shade's top this far over the held collar (its rim then 0.35 m clear of the head), hung this far behind
## them; the wrist this far above and behind the collar (the hand over it from behind the neck).
const HOLD_ABOVE := 1.1
const SHADE_BEHIND := 0.25
const WRIST_ABOVE := 0.14
const WRIST_FRONT := 0.14
const WRIST_SIDE := 0.1
const HOLD_SNAP := 0.12        # seconds the shade takes to swing out behind the one it took
const SPLAY := 0.2             # radians between fingers when the hand is open
const THUMB_OUT := 0.6
const ROSE_DROP := 0.13       # the reel's underside below the ceiling, where the cord leaves it
## Where the shade's rim hangs (metres above the floor): at rest, at the lunge.
const REST_RIM := 2.45
const BULB_BELOW_RIM_UP := 0.115  # the bulb sits this far above the rim (0.235 under the collar, the rim at 0.35)
const LUNGE_RIM := 1.9
const HOLD_TOP_BELOW := 0.18  # holding: the shade's top this far under the ceiling
const COLLAR := 1.42          # a standing figure's collar above its feet
const SWING := 0.55           # how far the shade swings toward its target at the lunge (m)
const BREATHE := 4.0          # the cord's breath (s), as the breathe sound
const BREATHE_DROP := 0.06
const HOIST := 1.2            # seconds the reel takes to draw a hung player up
const SETTLE := 1.5           # seconds back to rest after a miss or a let go
const FALL := 0.45            # the dead shade's fall
## Finger bends (knuckle, middle, tip), radians; a +X turn curls a finger inward (see the Blender script).
const BEND_REST := Vector3(-0.55, 1.25, 1.35)
const BEND_OPEN := Vector3(-0.95, 0.15, 0.25)
const BEND_HOOK := Vector3(0.35, 1.05, 1.25)
const BEND_GRIP := Vector3(0.1, 0.45, 0.6)   # holding: spread over the front of a collar, the tips dug in
const BEND_LIMP := Vector3(-0.2, 0.35, 0.5)
const WARM := Color(1.0, 0.8, 0.55)
## The warning and the hold: a filament driven too hard (deep orange-red), never an alarm's pink; the hold an ember.
const RED := Color(1.0, 0.38, 0.08)
const EMBER := Color(0.95, 0.45, 0.16)
## The thumb's bends are the fingers' (middle and tip) times this.
const THUMB_BEND := 0.45
## The pool: one spot straight down from the bulb (no shadow), its cone narrow enough that the shade's dark green inside
## stays unlit. Its lit disc on the floor is the ground that wakes it: the cone's edge at the floor is the rules' pool
## (danger.grabber.trigger_r's default, sim/dangers/grabber.gd TRIGGER_R) plus a hand's width, measured from the bulb at
## rest, with a firm rim (an attenuation under 1 hardens it, client/lamp_view.gd), so "do not step in the light" is
## exactly the rule. The radius is the record's n[6] (danger.grabber.trigger_r as the host has it), so a tuned pool is drawn
## at its tuned size.
const Grabber = preload("res://sim/dangers/grabber.gd")
const LIGHT_ENERGY := 3.2
## The Reactor's turbine hall is lit warm and bright by its battens while the power is on: there the pool and the shade
## are driven harder so the lamp is found at 12 m, and the cream outside catches a little light of its own.
const REACTOR_ENERGY := 7.0
const REACTOR_SHELL_GLOW := 0.35
const LIGHT_RANGE := 4.6
const POOL_EDGE := 0.1
const LIGHT_SOFT := 0.8
static func light_half_deg(trigger := Grabber.TRIGGER_R) -> float:
	return rad_to_deg(atan((trigger + POOL_EDGE) / (REST_RIM + BULB_BELOW_RIM_UP)))

var _fig: Node3D = null
var _rose: Node3D = null
var _cord: Node3D = null
var _shade: Node3D = null
var _arm: Node3D = null
var _palm: Node3D = null
var _fore: Node3D = null
var _knuckles: Array = []
var _thumb_root: Node3D = null
var _thumb_base := Basis()
var _limb: Array = []
var _arm_scale := 1.0
var _elbow_deg := 0.0
var _wrist_reach := 0.0
var _glow_extra := 0.0
var _fingers: Array = []        # [[seg0, seg1, seg2], ...], index to little
var _thumb: Array = []          # [seg0, seg1]
var _shell_mat: StandardMaterial3D = null
## The hand's skin, lit by the bulb it holds: a little of the bulb's light on its own map, so from under the shade it
## reads as a pale hand round the bulb, not a dark lump.
var _skin_mats: Array = []
var _limb_mats: Array = []
const SKIN_GLOW := 0.45
## The hand's own glow is the bulb's colour mixed halfway to a grey-white: a pale hand caught by warm light, not a glove.
const SKIN_PALE := Color(0.85, 0.8, 0.75)
const HAND_FLARE := 0.5        # the hand's extra glow while it reaches out in the warning
var _energy := LIGHT_ENERGY
var _bulb_mat: StandardMaterial3D = null
## The shade's green inside, glowing a little with the bulb's light: the lamp's own lit feature, so it reads as a lit
## dome at 10 m on a dark floor (the Reactor's cut) and the fingers show dark against it, without lighting the floor.
var _inner_mat: StandardMaterial3D = null
const INNER_GLOW := 0.55
## The rolled rim, lit from inside by the bulb: a thin warm ring that reads from the side at 10 m on a dark floor.
var _rim_mat: StandardMaterial3D = null
const RIM_GLOW := 1.4
var _light: SpotLight3D = null
var _ceil := 3.2
var _phase := 0.0               # this lamp's own sway offset (from its id)

var _hum: AudioStreamPlayer3D = null
var _breathe: AudioStreamPlayer3D = null
var _creak: AudioStreamPlayer3D = null
var _rasp: AudioStreamPlayer3D = null

## The pose the lamp had when its state last changed: what it blends from.
var _from := {}
var _now := {}
var _flash_until := -1.0
## The hung crewmate as this view draws them (the game's own crew figure, upright, turning on the cord), and whom.
var _hung: Node3D = null
var _hung_id := ""
var _hung_pose := {}
var _lying: Node3D = null

static var _streams := {}

## Each sound's mix category (kind_view.gd CATS and BANDS; the loudness is in the file, assets_src/sfx/dangers/grabber.py)
## and its trim (at most 0 dB). The loops: hum, breathe, creak, rasp.
const SOUNDS := {
	"hum": [&"room", -2.0], "breathe": [&"room", 0.0], "creak": [&"effect", -5.0], "rasp": [&"effect", -2.0],
	"whirr": [&"effect", 0.0], "clasp": [&"scare", 0.0], "kick": [&"effect", 0.0], "whoosh": [&"effect", -2.0],
	"clang": [&"scare", 0.0], "snap": [&"effect", 0.0], "let_go": [&"effect", 0.0], "rearm": [&"effect", -2.0],
}
const LOOPS := ["hum", "breathe", "creak", "rasp"]

## The sound `name` (assets/sfx/dangers/grabber/<name>.wav), set to loop for the four loops; null when missing.
static func stream(name: String) -> AudioStreamWAV:
	if _streams.has(name):
		return _streams[name]
	var path := SFX + name + ".wav"
	var st: AudioStreamWAV = null
	if ResourceLoader.exists(path):
		st = load(path) as AudioStreamWAV
		if st != null and name in LOOPS and st.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			st = st.duplicate() as AudioStreamWAV
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_begin = 0
			st.loop_end = st.data.size() / 2
	_streams[name] = st
	return st

## The ceiling over the lamp, metres above its floor, from the floor's plan (two storeys under an atrium's opening);
## ctx "ceiling" if given (tests); one storey otherwise.
static func ceiling_for(rec: Dictionary, ctx: Dictionary) -> float:
	if ctx.has("ceiling"):
		return float(ctx["ceiling"])
	var plan: Variant = ctx.get("plan")
	if plan is Floor.FloorPlan:
		var cs := float((plan as Floor.FloorPlan).cell_size)
		return Grabber.ceiling_over(plan, Floor.Pos.make(int(rec.get("level", 0)), int(floor(float(rec["x"]) / cs)), int(floor(float(rec["z"]) / cs))))
	return Move.LEVEL_HEIGHT

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")

## The pool's radius the host has (n[6], danger.grabber.trigger_r), its default when the record has none.
static func _trigger(rec: Dictionary) -> float:
	var n: Array = rec.get("n", [])
	return clampf(float(n[6]), 0.3, 2.0) if n.size() > 6 and n[6] != null and float(n[6]) > 0.0 else Grabber.TRIGGER_R

## The game's own lying figure of a pinned player is hidden by this view while it draws them hanging (also asked of the
## base where it can do it itself).
func draws_pinned(pin: Array) -> bool:
	return str(pin[1]) == "hang"

func build(rec: Dictionary, _ctx: Dictionary) -> void:
	var n: Array = rec.get("n", [])
	_ceil = ceiling_for(rec, _ctx)
	var reactor := str(_ctx.get("place", "")) == "reactor"
	_energy = REACTOR_ENERGY if reactor else LIGHT_ENERGY
	_phase = float(int(rec.get("id", 0)) % 7) * 0.9
	var scene := load(MODEL) as PackedScene if ResourceLoader.exists(MODEL) else null
	if scene != null:
		_fig = scene.instantiate() as Node3D
		add_child(_fig)
		_rose = _fig.find_child("Rose", true, false) as Node3D
		_cord = _fig.find_child("Cord", true, false) as Node3D
		_shade = _fig.find_child("Shade", true, false) as Node3D
		_arm = _fig.find_child("Arm", true, false) as Node3D
		_palm = _fig.find_child("Palm", true, false) as Node3D
		_fore = _fig.find_child("Fore", true, false) as Node3D
		for nm: String in ["Arm", "Fore", "Bandage"]:
			var m := _fig.find_child(nm, true, false)
			if m is VisualInstance3D:
				_limb.append(m)
		for i in 4:
			_knuckles.append(_fig.find_child("F%d" % i, true, false))
		_thumb_root = _fig.find_child("T", true, false) as Node3D
		if _thumb_root != null:
			_thumb_base = _thumb_root.basis
		for i in 4:
			var segs: Array = []
			for j in 3:
				segs.append(_fig.find_child("F%d_%d" % [i, j], true, false))
			_fingers.append(segs)
		for j in 2:
			_thumb.append(_fig.find_child("T_%d" % j, true, false))
		var bulb := _fig.find_child("Bulb", true, false) as MeshInstance3D
		_bulb_mat = StandardMaterial3D.new()
		_bulb_mat.albedo_color = Color(1.0, 0.9, 0.7)
		_bulb_mat.emission_enabled = true
		_bulb_mat.emission = WARM
		_bulb_mat.emission_energy_multiplier = 3.0
		if bulb != null:
			bulb.material_override = _bulb_mat
		for mi: Node in _fig.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var skins := {}
		for mi: Node in _fig.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			if mesh == null:
				continue
			for i in mesh.get_surface_count():
				var m := mesh.surface_get_material(i) as StandardMaterial3D
				if m == null or not m.resource_name.begins_with("Pale skin"):
					continue
				# The hand's skin and the arm's are kept apart: only the hand is lit up by the flare, so the arm reads as a
				# pale limb and never as a beam of light.
				var limb := String(mi.name) in ["Arm", "Fore"]
				var key := [m, limb]
				if not skins.has(key):
					var d := m.duplicate() as StandardMaterial3D
					d.emission_enabled = true
					d.emission = WARM
					d.emission_texture = m.albedo_texture
					d.emission_energy_multiplier = SKIN_GLOW
					skins[key] = d
					if limb:
						_limb_mats.append(d)
					else:
						_skin_mats.append(d)
				(mi as MeshInstance3D).set_surface_override_material(i, skins[key])
		var shade_mesh := _fig.find_child("Shade", true, false) as MeshInstance3D
		if shade_mesh != null and shade_mesh.mesh != null:
			for i in shade_mesh.mesh.get_surface_count():
				var m := shade_mesh.mesh.surface_get_material(i) as StandardMaterial3D
				if m != null and m.resource_name.begins_with("Shade green"):
					_inner_mat = m.duplicate() as StandardMaterial3D
					_inner_mat.emission_enabled = true
					_inner_mat.emission = WARM
					_inner_mat.emission_energy_multiplier = INNER_GLOW
					shade_mesh.set_surface_override_material(i, _inner_mat)
				elif m != null and m.resource_name.begins_with("Cream enamel") and reactor:
					_shell_mat = m.duplicate() as StandardMaterial3D
					_shell_mat.emission_enabled = true
					_shell_mat.emission = Color(1.0, 0.9, 0.72)
					_shell_mat.emission_energy_multiplier = REACTOR_SHELL_GLOW
					shade_mesh.set_surface_override_material(i, _shell_mat)
				elif m != null and m.resource_name.begins_with("Rust ring"):
					_rim_mat = m.duplicate() as StandardMaterial3D
					_rim_mat.emission_enabled = true
					_rim_mat.emission = WARM
					_rim_mat.emission_energy_multiplier = RIM_GLOW
					shade_mesh.set_surface_override_material(i, _rim_mat)
	_light = SpotLight3D.new()
	_light.light_color = WARM
	_light.light_energy = _energy
	_light.spot_range = LIGHT_RANGE
	_light.spot_angle = light_half_deg(_trigger(rec))
	_light.spot_angle_attenuation = LIGHT_SOFT
	_light.spot_attenuation = 0.6
	_light.light_specular = 0.3
	_light.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	_light.shadow_enabled = false
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 22.0
	_light.distance_fade_length = 6.0
	add_child(_light)
	var hum_r := float(n[1]) if n.size() > 1 and n[1] != null else 10.0
	_hum = _loop_player("hum", hum_r)
	_breathe = _loop_player("breathe", hum_r)
	_creak = _loop_player("creak", hum_r + 4.0)
	_rasp = _loop_player("rasp", 14.0)
	_now = _target(rec, 0.0)
	_from = _now.duplicate()
	_apply(_now)
	_sounds(rec, 0.0)

## A loop at the bulb in the game's mix (its category's bus, unit and level), heard as far as `far` (the hum reach for
## the hum and the reel, so the live setting is what a player hears); stopped until its state wants it.
func _loop_player(name: String, far: float) -> AudioStreamPlayer3D:
	var st := stream(name)
	if st == null:
		return null
	var row: Array = SOUNDS[name]
	var p := play_loop(st, global_position + Vector3(0.0, REST_RIM + 0.1, 0.0) if is_inside_tree() else Vector3(0.0, REST_RIM + 0.1, 0.0), row[0], float(row[1]))
	p.stop()
	p.max_distance = far
	return p

func changed(rec: Dictionary, before: Dictionary, ht: float) -> void:
	if str(before.get("state", "")) != str(rec["state"]) or float(before.get("since", 0.0)) != float(rec["since"]):
		_from = _now.duplicate()
	if _light != null:
		_light.spot_angle = light_half_deg(_trigger(rec))
	_sounds(rec, ht)

func event(e: Dictionary, ht: float) -> void:
	if str(e.get("type", "")) != "dangerCue":
		return
	var cue := str(e.get("cue", ""))
	var st := stream(cue) if SOUNDS.has(cue) and not cue in LOOPS else null
	var at := Vector3(float(e.get("x", global_position.x)), float(e.get("y", global_position.y)), float(e.get("z", global_position.z)))
	var late := maxf(0.0, ht - float(e.get("t", ht)))
	if cue == "clang":
		_flash_until = float(e.get("t", ht)) + 0.3
	if st != null and late < st.get_length():
		var row: Array = SOUNDS[cue]
		play_cue(st, at, row[0], float(row[1]), late)

## The loops a state plays, each started part way in by host time so every screen hears the same moment.
func _sounds(rec: Dictionary, ht: float) -> void:
	var state := str(rec["state"])
	var n: Array = rec.get("n", [])
	_loop(_hum, state != "dead", fmod(ht, 2.0))
	_loop(_breathe, state == "armed", fmod(seconds_in(rec, ht), BREATHE))
	_loop(_creak, state == "holding", fmod(seconds_in(rec, ht), 3.0))
	var cut := float(n[7]) if n.size() > 7 and n[7] != null else -1.0
	_loop(_rasp, state == "holding" and cut >= 0.0, fmod(maxf(0.0, ht - cut), 1.2))

static func _loop(p: AudioStreamPlayer3D, on: bool, from: float) -> void:
	if p == null or p.stream == null:
		return
	if on and not p.playing:
		p.play(maxf(0.0, from))
	elif not on and p.playing:
		p.stop()

func frame(rec: Dictionary, ht: float, _delta: float) -> void:
	var into := seconds_in(rec, ht)
	var target := _target(rec, ht)
	var dur := _blend_time(rec)
	var k := clampf(into / dur, 0.0, 1.0) if dur > 0.0 else 1.0
	var state := str(rec["state"])
	if state == "dead":
		k = k * k   # it falls
	else:
		k = k * k * (3.0 - 2.0 * k)
	_now = _mix(_from, target, k) if not _from.is_empty() else target
	_apply(_now)
	_light_and_glow(rec, ht)
	_hung_figure(rec, ht)
	_cutter_step(rec, ht, _delta)
	_soft_drop(rec, ht, _delta)
	_stander_sign(rec, ht)
	# The loops are the game's top-level players: kept at the bulb as it swings, drops and turns.
	var bulb := _bulb_world()
	for lp: AudioStreamPlayer3D in [_hum, _breathe, _creak, _rasp]:
		if lp != null and lp.playing:
			lp.global_position = bulb

## How long a state's pose takes to reach its target from the last one.
func _blend_time(rec: Dictionary) -> float:
	match str(rec["state"]):
		"waking":
			return 0.5
		"holding":
			return HOLD_SNAP
		"spent", "armed":
			return SETTLE
		"dead":
			return FALL
	return 0.0

## The pose a state wants at host time ht: shade top height, swing offset (x, z), tilt, turn about the cord, how far the
## wrist hangs below the shoulder ("reach"; holding: the wrist's own target cx, cy, cz instead), finger bends, how open
## the hand is (splayed fingers, thumb out, palm turned to "ax", "az"), the skin's extra glow, the dead stub and lie.
func _target(rec: Dictionary, ht: float) -> Dictionary:
	var n: Array = rec.get("n", [])
	var into := seconds_in(rec, ht)
	var state := str(rec["state"])
	var p := {"top": REST_RIM + SHADE_DEPTH, "sx": 0.0, "sz": 0.0, "tilt_x": 0.0, "tilt_z": 0.0, "turn": 0.0,
		"reach": REST_REACH, "bend": BEND_REST, "stub": -1.0, "lie": 0.0, "open": 0.0, "glow": 0.0, "upright": 0.0,
		"hold": 0.0, "cx": 0.0, "cy": 0.0, "cz": 0.0, "ax": 0.0, "az": 0.0}
	match state:
		"armed":
			# The breath: the cord pays out a hand's width with the reel's three clicks and takes it back.
			var b := fmod(into, BREATHE)
			var down := 0.0
			if b < 0.4:
				down = smoothstep(0.05, 0.4, b)
			elif b < 1.55:
				down = 1.0
			else:
				down = 1.0 - smoothstep(1.55, 1.9, b)
			p["top"] = REST_RIM + SHADE_DEPTH - BREATHE_DROP * down
			p["sx"] = 0.025 * sin(ht * 0.8 + _phase)
			p["sz"] = 0.018 * sin(ht * 0.57 + _phase * 1.3)
			p["bend"] = BEND_REST + Vector3(0.0, 0.08, 0.06) * down
		"waking":
			# The warning: the shade drops and swings toward them, and the hand comes down out of it first, below the rim
			# into its own light, spread and turned to them, its skin lit by the flare.
			var aim := Vector2(float(n[3]) if n.size() > 3 and n[3] != null else 0.0, float(n[4]) if n.size() > 4 and n[4] != null else 0.0)
			var sw := aim if aim.length() <= SWING else aim.normalized() * SWING
			p["top"] = LUNGE_RIM + SHADE_DEPTH
			p["sx"] = sw.x
			p["sz"] = sw.y
			p["reach"] = WAKE_REACH
			p["bend"] = BEND_OPEN
			p["open"] = 1.0
			p["glow"] = 1.0
			p["ax"] = aim.x
			p["az"] = aim.y
		"holding":
			var turn_s := float(n[0]) if n.size() > 0 and n[0] != null else 20.0
			var turn := _turn(rec, ht)
			# The collar it holds, where the hung player is drawn: where they stood at the take, drawn in and up.
			var off := _take_offset(rec, ht)
			var c := Vector3(off.x, lerpf(COLLAR, _collar(rec), _rise(rec, ht)), off.y)
			var h := _behind(off, turn)
			# The shade swings out on its cord to hang behind them, its rim HEAD_CLEAR over their head, held near upright;
			# the arm bends at the elbow down to the back of their neck and the hand closes over their collar.
			p["top"] = minf(_ceil - HOLD_TOP_BELOW, c.y + HOLD_ABOVE)
			p["sx"] = c.x + h.x * SHADE_BEHIND
			p["sz"] = c.z + h.y * SHADE_BEHIND
			p["upright"] = 1.0
			p["hold"] = 1.0
			# The arm comes over their left shoulder from behind and the hand spreads over the front of their collar, palm
			# on their chest, so it is seen as a hand from the front and the side.
			var fa := turn + PI
			var fwd := Vector2(sin(fa), cos(fa))
			var left := Vector2(cos(fa), -sin(fa))
			p["cx"] = c.x + fwd.x * WRIST_FRONT + left.x * WRIST_SIDE
			p["cy"] = c.y + WRIST_ABOVE
			p["cz"] = c.z + fwd.y * WRIST_FRONT + left.y * WRIST_SIDE
			p["ax"] = -fwd.x
			p["az"] = -fwd.y
			p["turn"] = turn
			p["bend"] = BEND_GRIP
			p["open"] = 0.5
			p["glow"] = 0.3
			# A kick rattles it; a crewmate cutting shakes it.
			var kick := float(n[2]) if n.size() > 2 and n[2] != null else -1.0
			if kick >= 0.0 and ht >= kick and ht - kick < 0.9:
				var a := ht - kick
				p["tilt_x"] = 0.14 * sin(a * 24.0) * exp(-a * 4.5)
				p["tilt_z"] = 0.09 * sin(a * 19.0 + 1.0) * exp(-a * 4.5)
			var cut := float(n[7]) if n.size() > 7 and n[7] != null else -1.0
			if cut >= 0.0 and ht >= cut:
				p["tilt_x"] = float(p["tilt_x"]) + 0.035 * sin(ht * 37.0)
				p["tilt_z"] = float(p["tilt_z"]) + 0.03 * sin(ht * 29.0 + 0.5)
		"spent":
			p["top"] = REST_RIM + SHADE_DEPTH
			p["sx"] = 0.06 * sin(into * 3.1) * exp(-into * 0.8)
		"dead":
			p["top"] = 0.07
			p["sx"] = 0.3
			p["sz"] = 0.15
			p["lie"] = 1.0
			p["reach"] = 0.55
			p["bend"] = BEND_LIMP
			p["open"] = 0.5
			p["stub"] = 0.35
	return p

## Behind the held player (flat, a unit vector): toward the lamp's axis from where they are, and toward their back.
static func _behind(off: Vector2, turn: float) -> Vector2:
	var back := Vector2(-sin(turn + PI), -cos(turn + PI))
	var v := -off + back * 0.5
	return v.normalized() if v.length() > 1e-3 else Vector2(0.0, 1.0)

## Holding: where the hung player is drawn off the lamp's point (metres, x and z) at host time ht: from where they stood
## when it took them (the rules' n[3], n[4]) to under the lamp over the hoist, so nobody jumps and everyone sees the
## reel pull them in.
func _take_offset(rec: Dictionary, ht: float) -> Vector2:
	var n: Array = rec.get("n", [])
	var off := Vector2(float(n[3]) if n.size() > 3 and n[3] != null else 0.0, float(n[4]) if n.size() > 4 and n[4] != null else 0.0)
	if off.length() > 3.0:
		off = off.normalized() * 3.0
	var k := clampf(seconds_in(rec, ht) / _hoist(), 0.0, 1.0)
	return off * (1.0 - k * k * (3.0 - 2.0 * k))

## How far up the hoist has drawn them (0 at the take, 1 hung), eased out.
func _rise(rec: Dictionary, ht: float) -> float:
	var r := clampf(seconds_in(rec, ht) / _hoist(), 0.0, 1.0)
	return 1.0 - (1.0 - r) * (1.0 - r)

## The hoist's length: longer and gentler with CAUGHT SCENES SOFT.
func _hoist() -> float:
	return HOIST * (1.8 if _soft() else 1.0)

func _soft() -> bool:
	return base != null and bool(base.get("soft"))

## A hung player's collar above this lamp's floor, from the base's pin (its feet); a standing figure's otherwise.
func _collar(rec: Dictionary) -> float:
	if base != null:
		for pin: Array in (base.get("block") as Dictionary).get("pins", []):
			if absf(float(pin[2]) - float(rec["x"])) < 0.05 and absf(float(pin[4]) - float(rec["z"])) < 0.05:
				return float(pin[3]) - float(rec["y"]) + COLLAR
	return Grabber.HANG_FEET + COLLAR

static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key: String in b:
		var va: Variant = a.get(key, b[key])
		var vb: Variant = b[key]
		if key in ["stub", "hold", "cx", "cy", "cz"]:
			out[key] = vb
		elif vb is Vector3:
			out[key] = (va as Vector3).lerp(vb, k)
		else:
			out[key] = lerpf(float(va), float(vb), k)
	return out

func _apply(p: Dictionary) -> void:
	if _shade == null:
		return
	var top := float(p["top"])
	var lie := float(p["lie"])
	var shade_at := Vector3(float(p["sx"]), top, float(p["sz"]))
	if _rose != null:
		_rose.position = Vector3(0.0, _ceil, 0.0)
	var cord_top := Vector3(0.0, _ceil - ROSE_DROP, 0.0)
	# The cord from the reel to the shade's collar (or a stub when it has parted).
	var stub := float(p["stub"])
	if _cord != null:
		_cord.position = cord_top
		var to := shade_at - cord_top
		if stub > 0.0:
			to = Vector3(0.0, -stub, 0.0)
		var len := maxf(0.01, to.length())
		_cord.basis = _point_down(to) * Basis.from_scale(Vector3(1.0, len, 1.0))
	# The shade hangs along its cord (a pendulum), held near upright while it holds someone, tilted by a kick, turning
	# with the hung player; dead, on its side.
	var down := (shade_at - cord_top).normalized() if stub <= 0.0 else Vector3.DOWN
	down = down.lerp(Vector3.DOWN, clampf(float(p.get("upright", 0.0)), 0.0, 1.0)).normalized()
	var b := _point_down(down) * Basis(Vector3.UP, float(p["turn"]))
	b = Basis(Vector3.RIGHT, float(p["tilt_x"])) * Basis(Vector3.FORWARD, float(p["tilt_z"])) * b
	if lie > 0.0:
		# On its side: the opening tipped up 45 degrees, its brass collar on the floor.
		b = b.slerp(Basis(Vector3.UP, 0.6) * Basis(Vector3.BACK, 2.36), clampf(lie, 0.0, 1.0))
	_shade.position = shade_at
	_shade.basis = b.orthonormalized()
	# The arm: two true-length segments bent at the elbow so the wrist is where the pose wants it, each scaled evenly and
	# never more than ARM_STRETCH (out of reach, it reaches as far as it can).
	var shoulder := Vector3(0.0, ARM_TOP, 0.0)
	var wrist := shoulder + Vector3(0.0, -float(p["reach"]), 0.0)
	var pole := Vector3(1.0, 0.35, 0.0)
	if float(p.get("hold", 0.0)) > 0.0:
		wrist = _shade.transform.affine_inverse() * Vector3(float(p["cx"]), float(p["cy"]), float(p["cz"]))
		var away := -(wrist - shoulder)
		away.y = 0.0
		pole = (away.normalized() if away.length() > 1e-3 else Vector3.RIGHT) + Vector3(0.0, 0.6, 0.0)
	_reach_arm(shoulder, wrist, pole)
	# The hand: fingers bent, splayed as it opens, the thumb swung out, the palm turned to whoever it reaches for.
	var bend: Vector3 = p["bend"]
	var open := float(p["open"])
	for i in _fingers.size():
		var segs: Array = _fingers[i]
		if _knuckles.size() > i and _knuckles[i] != null:
			(_knuckles[i] as Node3D).rotation = Vector3(0.0, 0.0, (float(i) - 1.5) * SPLAY * open)
		for j in 3:
			var s := segs[j] as Node3D
			if s != null:
				s.rotation = Vector3(bend[j], 0.0, 0.0)
	if _thumb_root != null:
		_thumb_root.basis = Basis(Vector3.BACK, THUMB_OUT * open) * _thumb_base
	for j in _thumb.size():
		var s := _thumb[j] as Node3D
		if s != null:
			s.rotation = Vector3(bend[j + 1] * THUMB_BEND, 0.0, 0.0)
	_face_palm(Vector2(float(p["ax"]), float(p["az"])), open + float(p.get("hold", 0.0)))
	_glow_extra = float(p["glow"])

## Two-segment reach in the shade's frame: the elbow on the side of `pole`, the segments' scale even and at most
## ARM_STRETCH. Records how far it reached for describe().
func _reach_arm(shoulder: Vector3, wrist: Vector3, pole: Vector3) -> void:
	if _arm == null or _fore == null:
		return
	var d := wrist - shoulder
	var dist := maxf(1e-4, d.length())
	var full := UPPER + FORE
	# Never reached out straight: at most MAX_REACH of its length, so the elbow always shows (about 45 degrees at
	# full reach); out of that reach, the hand stops short and the shade's swing carries the rest.
	var s := clampf(dist / (full * MAX_REACH), 1.0, ARM_STRETCH)
	var l1 := UPPER * s
	var l2 := FORE * s
	var dn := d / dist
	dist = minf(dist, (l1 + l2) * MAX_REACH)
	wrist = shoulder + dn * dist
	var elbow := shoulder + dn * l1
	if dist < l1 + l2:
		var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
		var hh := sqrt(maxf(0.0, l1 * l1 - a * a))
		var side := pole - dn * pole.dot(dn)
		if side.length() < 1e-4:
			side = Vector3.RIGHT - dn * Vector3.RIGHT.dot(dn)
		elbow = shoulder + dn * a + side.normalized() * hh
	var rot_a := _point_down(elbow - shoulder)
	_arm.position = shoulder
	_arm.basis = rot_a.scaled(Vector3(s, s, s))
	var end := wrist if dist < l1 + l2 else shoulder + dn * (l1 + l2)
	_fore.position = Vector3(0.0, -UPPER, 0.0)
	_fore.basis = _point_down(rot_a.inverse() * (end - elbow))
	_arm_scale = s
	_elbow_deg = rad_to_deg((elbow - shoulder).angle_to(end - elbow))
	_wrist_reach = (end - shoulder).length()
	# Hidden while folded up inside the shade (only the hand round the bulb shows).
	var show := _wrist_reach > 0.3
	for m: Node in _limb:
		(m as VisualInstance3D).layers = 1 if show else 0
	# The hand is drawn on every screen (the hung player's own screen hides it again after this, in _own_camera).
	if _palm != null:
		for m: Node in [_palm] + _palm.find_children("*", "VisualInstance3D", true, false):
			if m is VisualInstance3D:
				(m as VisualInstance3D).layers = 1

## The palm turned about the forearm toward the flat direction `aim` (lamp-local), by `k` (0: as modelled).
func _face_palm(aim: Vector2, k: float) -> void:
	if _palm == null:
		return
	_palm.basis = Basis()
	if k <= 0.01 or aim.length() < 1e-3 or not _palm.is_inside_tree():
		return
	var axis := _palm.global_basis.y.normalized()
	var front := _palm.global_basis * Vector3(0.0, 0.0, -1.0)
	var want := global_basis * Vector3(aim.x, 0.0, aim.y)
	front = (front - axis * front.dot(axis))
	want = (want - axis * want.dot(axis))
	if front.length() < 1e-3 or want.length() < 1e-3:
		return
	var ang := front.signed_angle_to(want, axis) * clampf(k, 0.0, 1.0)
	_palm.basis = Basis(Vector3.UP, ang)

## A basis whose -Y points along `dir` (the figure's parts hang down their -Y).
static func _point_down(dir: Vector3) -> Basis:
	var d := dir.normalized()
	if d.length() < 0.5:
		return Basis()
	var y := -d
	var x := Vector3.RIGHT
	if absf(x.dot(y)) > 0.95:
		x = Vector3.BACK
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)

func _bulb_world() -> Vector3:
	if _shade == null:
		return global_position + Vector3(0, REST_RIM, 0)
	return _shade.global_transform * Vector3(0.0, -0.235, 0.0)

## The bulb and its pool: warm at rest, stuttering while someone stands in the pool (faster as they stay), flaring a
## filament's orange-red as it wakes, an ember while it holds, low and flickering while spent until the reel winds it
## back up (the record says when: n[2]), a white flash on a miss, out when dead. It is not on the mains: only a
## danger's dark region puts it out.
func _light_and_glow(rec: Dictionary, ht: float) -> void:
	var state := str(rec["state"])
	var into := seconds_in(rec, ht)
	var n: Array = rec.get("n", [])
	var n2 := float(n[2]) if n.size() > 2 and n[2] != null else -1.0
	var col := WARM
	var e := 1.0
	match state:
		"armed":
			e = 1.0 + 0.04 * sin(ht * 13.0 + _phase)
			e *= stutter(n2, ht, _soft())
			# Just re-armed: the bulb comes back up to full over the first half second.
			if into < 0.5:
				e *= 0.35 + 0.65 * smoothstep(0.0, 0.5, into)
		"waking":
			var k := clampf(into / 0.35, 0.0, 1.0)
			# The warning: the pool flares a filament's orange-red, readable in a still from across the room.
			col = WARM.lerp(RED, k)
			e = 1.0 + 0.35 * k + 0.2 * sin(ht * 50.0) * k
		"holding":
			col = EMBER
			e = 0.9 + 0.08 * sin(ht * 2.2)
		"spent":
			# Low and guttering until it re-arms, so a crew using the bait can see the window.
			var k := clampf(into / 1.0, 0.0, 1.0)
			col = RED.lerp(WARM, k)
			e = 0.35 if fmod(into, 0.37) > 0.06 else 0.15
		"dead":
			e = 0.0
	if ht < _flash_until:
		col = Color(1, 0.97, 0.9)
		e = 3.0
	# The room's light where the lamp hangs, asked at its own floor (the bulb is 2.5 m up, which the base would read as
	# the storey above).
	var bw := _bulb_world()
	var dark := base != null and not lit(Vector3(bw.x, float(rec.get("y", 0.0)) + 0.1, bw.z)) and not bool(base.get("blink_dark"))
	if dark:
		e *= 0.08
	if _light != null:
		_light.position = to_local(_bulb_world()) + Vector3(0.0, -0.04, 0.0)
		_light.light_color = col
		_light.light_energy = _energy * e
		_light.visible = e > 0.01
	if _rim_mat != null:
		_rim_mat.emission = col
		_rim_mat.emission_energy_multiplier = RIM_GLOW * e
	if _inner_mat != null:
		_inner_mat.emission = col.lerp(Color(0.55, 0.75, 0.5), 0.35)
		_inner_mat.emission_energy_multiplier = INNER_GLOW * e
	if _bulb_mat != null:
		_bulb_mat.emission = col
		_bulb_mat.emission_energy_multiplier = 3.0 * e
		_bulb_mat.albedo_color = Color(1.0, 0.9, 0.7) if e > 0.01 else Color(0.25, 0.24, 0.22)
	if _shell_mat != null:
		_shell_mat.emission_energy_multiplier = REACTOR_SHELL_GLOW * minf(1.0, e)
	for sm: StandardMaterial3D in _skin_mats:
		sm.emission = col.lerp(SKIN_PALE, 0.5)
		sm.emission_energy_multiplier = SKIN_GLOW * minf(1.2, e) * (1.0 + HAND_FLARE * _glow_extra)
	for lm: StandardMaterial3D in _limb_mats:
		lm.emission = col
		lm.emission_energy_multiplier = SKIN_GLOW * 0.5 * minf(1.0, e)
	if _breathe != null:
		# The reel's clicks quicken as someone stays in the pool.
		_breathe.pitch_scale = 1.0 + 0.6 * _stay(n2, ht) if state == "armed" else 1.0

## How far someone's stay in the pool has gone toward waking it (0 none, 1 the default linger), from the host time the
## stay began (the record's n[2] while armed; -1 nobody).
static func _stay(began: float, ht: float) -> float:
	if began < 0.0 or ht < began:
		return 0.0
	return clampf((ht - began) / Grabber.LINGER, 0.0, 1.0)

## The bulb's stutter while someone stands in the pool: nothing for the first second, then short dips, faster and
## deeper as the stay goes on (a multiplier on the light, 1 when steady). The same on every screen at a host time.
static func stutter(began: float, ht: float, soft := false) -> float:
	var s := _stay(began, ht)
	if s * Grabber.LINGER < 1.0:
		return 1.0
	# At most about three dips a second; half as deep with CAUGHT SCENES SOFT.
	# The dips quicken smoothly (the phase is the integral of the rate, so it never jumps and never doubles a dip).
	var f0 := 1.0 / 0.55
	var f1 := 1.0 / STUTTER_MIN_PERIOD
	var tau := ht - began
	var lt := Grabber.LINGER
	var ph := tau * f0 + (f1 - f0) * (minf(tau, lt) * minf(tau, lt) / (2.0 * lt) + maxf(0.0, tau - lt))
	var rate := lerpf(f0, f1, s)
	return 1.0 - lerpf(0.45, 0.8, s) * (0.5 if soft else 1.0) if fposmod(ph, 1.0) < 0.05 * rate else 1.0

const STUTTER_MIN_PERIOD := 0.36

## The one standing in the pool cannot see the bulb or the floor under them: the pool's warm light shows at the top
## edge of their own view, dipping with the bulb. Only for this screen's player inside the drawn pool of an armed lamp.
var _edge: CanvasLayer = null
var _edge_rect: TextureRect = null
func _stander_sign(rec: Dictionary, ht: float) -> void:
	var n: Array = rec.get("n", [])
	var began := float(n[2]) if n.size() > 2 and n[2] != null else -1.0
	var inside := false
	if str(rec["state"]) == "armed" and is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		inside = cam != null and Vector2(cam.global_position.x - float(rec["x"]), cam.global_position.z - float(rec["z"])).length() <= _trigger(rec)
	if not inside:
		if _edge != null:
			_edge.visible = false
		return
	if _edge == null:
		_edge = CanvasLayer.new()
		_edge.layer = 5
		add_child(_edge)
		_edge_rect = TextureRect.new()
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.75, 0.45, 1.0))
		g.set_color(1, Color(1.0, 0.75, 0.45, 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = Vector2(0.5, 0.0)
		gt.fill_to = Vector2(0.5, 1.0)
		_edge_rect.texture = gt
		_edge_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_edge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_edge_rect.anchor_right = 1.0
		_edge_rect.anchor_bottom = 0.18
		_edge.add_child(_edge_rect)
	_edge.visible = true
	_edge_rect.modulate = Color(1, 1, 1, EDGE_GLOW * stutter(began, ht, _soft()))

const EDGE_GLOW := 0.16

## With CAUGHT SCENES SOFT, the eye eases down from where it hung to the player's own over SOFT_DROP at the cut.
func _soft_drop(_rec: Dictionary, _ht: float, delta: float) -> void:
	if _eye_at == Vector3.INF or _hung_id == my_id():
		return
	if not _soft():
		_eye_at = Vector3.INF
		return
	if _eye_ht_left < 0.0:
		_eye_ht_left = SOFT_DROP
	_eye_ht_left -= delta
	if _eye_ht_left <= 0.0:
		_eye_at = Vector3.INF
		return
	call_deferred(&"_soft_drop_apply", _eye_ht_left / SOFT_DROP)

func _soft_drop_apply(k: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null and _eye_at != Vector3.INF:
		cam.global_position.y = lerpf(cam.global_position.y, _eye_at.y, clampf(k, 0.0, 1.0))

## The test channel and the look script: what this lamp is showing.
func describe() -> Dictionary:
	return {"top": _now.get("top", 0.0), "arm": _wrist_reach / (UPPER + FORE), "arm_scale": _arm_scale, "elbow": _elbow_deg, "skin": (_skin_mats[0] as StandardMaterial3D).emission_energy_multiplier if not _skin_mats.is_empty() else 0.0, "light": _light.light_energy if _light != null else 0.0,
		"red": (_light.light_color.r - _light.light_color.g) if _light != null else 0.0, "cone": _light.spot_angle if _light != null else 0.0,
		"hum": _hum != null and _hum.playing, "breathe": _breathe != null and _breathe.playing, "creak": _creak != null and _creak.playing,
		"inner": _inner_mat.emission_energy_multiplier if _inner_mat != null else -1.0,
		"rim": _rim_mat.emission_energy_multiplier if _rim_mat != null else -1.0, "hung": _hung_id, "hung_drawn": _hung != null}

# --- the hung player -------------------------------------------------------------------------------------------------
# The base draws a pinned player with the game's normal crew figure, which lies on the floor pose while down. This view
# hides that one (after the frame's own drawing has placed it) and draws the same crewmate, in the same clothes,
# hanging under the lamp: drawn in from where it took them and up over the hoist, both hands clawing at the collar it
# holds, head down, toes pointing at the floor, legs swinging a little, turning one turn in n[0] seconds with the shade.
# For the hung player themselves it carries their camera from their standing eye to a standing eye at the pin as the
# reel hoists them, turning with the cord with their mouse look free within 40 degrees of it, and free to look up into
# the lamp. With CAUGHT SCENES SOFT the hoist is slower and the cord does not turn their view at all.

const CrewViewScript = preload("res://client/crew_view.gd")
## Mouse look while hung: the game's own range (client/main.gd MAX_PITCH), so the mouse has no dead zone.
const LOOK_PITCH := Vector2(-1.45, 1.45)
## The kick on the kicker's own screen: how long it shows and the most the view rolls.
const KICK_JOLT_FOR := 0.4
const KICK_ROLL_DEG := 3.0
## Arm segments this near the hung player's eye are not drawn on their own screen.
const NEAR_EYE := 0.5
## With CAUGHT SCENES SOFT the eye eases down from the hung eye to their own over this long at the cut.
const SOFT_DROP := 0.2
var _eye_at := Vector3.INF
var _eye_ht_left := -1.0
## The cutter's look up the cord: how far it is lifted now (0..1), eased in and out.
var _cut_lift := 0.0
const HUNG_EYE := 1.62
## The held hand on the hung player's camera, and its finger bends there (knuckle, middle, tip).
const CAM_HAND_AT := Vector3(-0.32, 0.42, -0.5)
const CAM_BEND := [0.2, 0.5, 0.6]
const CAM_HAND_TIP := 0.7     # tipped forward so the fingertips and nails hang toward the eye
## A crewmate cutting within this flat reach of the spot looks up this far (radians) while the cut goes on.
const CUT_LOOK_REACH := 1.6
const CUT_LOOK_PITCH := 0.55
const CUT_LOOK_OUT := 0.4
var _cam_hand: Node3D = null

## This lamp's pin [id, style, x, y, z] in the base's block, or null.
func _my_pin(rec: Dictionary) -> Variant:
	if base == null:
		return null
	for pin: Array in (base.get("block") as Dictionary).get("pins", []):
		if str(pin[1]) == "hang" and absf(float(pin[2]) - float(rec["x"])) < 0.05 and absf(float(pin[4]) - float(rec["z"])) < 0.05:
			return pin
	return null

## The turn round the cord (radians) at host time ht, from when the lamp took them.
static func _turn(rec: Dictionary, ht: float) -> float:
	var n: Array = rec.get("n", [])
	var turn_s := float(n[0]) if n.size() > 0 and n[0] != null else 20.0
	var start := float(n[5]) if n.size() > 5 and n[5] != null else 0.0
	return start + TAU * maxf(0.0, ht - float(rec["since"])) / maxf(1.0, turn_s)

func _hung_figure(rec: Dictionary, ht: float) -> void:
	var pin: Variant = _my_pin(rec) if str(rec["state"]) == "holding" else null
	var id := str((pin as Array)[0]) if pin is Array else ""
	if id == "" or id != _hung_id:
		_drop_cam_hand()
		if _hung != null:
			_hung.queue_free()
			_hung = null
		if _lying != null and is_instance_valid(_lying):
			_lying.visible = true
		_lying = null
		_hung_id = id
	if id == "":
		return
	var at := hung_feet(rec, ht, Vector3(float(pin[2]), float(pin[3]), float(pin[4])))
	var turn := _turn(rec, ht)
	if id == my_id():
		var nk: Array = rec.get("n", [])
		var kick_at := float(nk[2]) if nk.size() > 2 and nk[2] != null else -1.0
		call_deferred(&"_own_camera", at, turn, ht - kick_at if kick_at >= 0.0 and ht >= kick_at else -1.0)
		return

	if _hung == null:
		_hung = CrewViewScript.new()
		_hung.top_level = true
		add_child(_hung)
		var index := _crew_index(id)
		if index >= 0:
			_hung.call(&"set_skin", index % 4)
			_hung.call(&"set_headwear", [&"knit", &"hair", &"none"][index % 3])
			_hung.call(&"set_number", index + 1)
		# Held still in its standing frame, then posed hanging by the collar (HangPose, after the figure's own).
		_hung.call(&"debug_pose", "idle", 0.0)
		var sk := _hung.get("skel") as Skeleton3D
		if sk != null:
			var hp := HangPose.new()
			hp.name = "HangPose"
			hp.setup(sk)
			sk.add_child(hp)
	_hung.call(&"set_body", at, turn)
	# Legs swinging a little from the collar; a kick swings them hard.
	var n: Array = rec.get("n", [])
	var kick := float(n[2]) if n.size() > 2 and n[2] != null else -1.0
	var swing := 0.05 * sin(ht * 1.7 + _phase)
	if kick >= 0.0 and ht >= kick and ht - kick < 1.2:
		swing += 0.22 * sin((ht - kick) * 9.0) * exp(-(ht - kick) * 2.5)
	_hung_pose = {"at": at, "turn": turn, "swing": swing}
	call_deferred(&"_after_frame", id)

## After the frame's crew drawing: the game's own figure of the hung player hidden, this view's posed.
func _after_frame(id: String) -> void:
	if _lying == null or not is_instance_valid(_lying):
		_lying = get_tree().root.find_child("Crew_%s" % id, true, false) as Node3D if is_inside_tree() else null
	if _lying != null and is_instance_valid(_lying):
		_lying.visible = false
	if _hung != null and not _hung_pose.is_empty():
		var at: Vector3 = _hung_pose["at"]
		var collar := at + Vector3(0.0, COLLAR, 0.0)
		# Turned about the collar (where the hand holds them), so the feet swing and the collar stays put.
		var b := Basis(Vector3.UP, float(_hung_pose["turn"]) + PI) * Basis(Vector3.RIGHT, float(_hung_pose["swing"]))
		_hung.global_transform = Transform3D(b, collar - b * Vector3(0.0, COLLAR, 0.0))

## Where the hung player's feet are drawn at host time ht, from the pin's feet: at the take, on the floor where it
## took them (the rules' offset); over the hoist, drawn in under the lamp and up to the pin. The same on every screen.
func hung_feet(rec: Dictionary, ht: float, pin_feet: Vector3) -> Vector3:
	var off := _take_offset(rec, ht)
	var rise := _rise(rec, ht)
	var floor_y := float(rec["y"])
	return Vector3(pin_feet.x + off.x, floor_y + (pin_feet.y - floor_y) * rise, pin_feet.z + off.y)

## A crewmate hung by the collar: both upper arms out and forward, both hands up at the throat clawing at the grip,
## the head down, the knees a little bent and the toes pointing at the floor. Aimed in the figure's own space (+Z
## forward, +X its left, as client/crew_view.gd's RaiseArm), after its own clip.
class HangPose extends SkeletonModifier3D:
	const AIMS := [
		["LeftArm", "LeftForeArm", Vector3(0.5, 0.05, 0.75)],
		["LeftForeArm", "LeftHand", Vector3(-0.55, 0.6, -0.55)],
		["RightArm", "RightForeArm", Vector3(-0.5, 0.05, 0.75)],
		["RightForeArm", "RightHand", Vector3(0.55, 0.6, -0.55)],
		["Neck", "Head", Vector3(0.0, 1.0, 0.42)],
		["LeftUpLeg", "LeftLeg", Vector3(0.05, -1.0, 0.22)],
		["LeftLeg", "LeftFoot", Vector3(0.0, -1.0, -0.32)],
		["LeftFoot", "LeftToeBase", Vector3(0.0, -0.9, 0.42)],
		["RightUpLeg", "RightLeg", Vector3(-0.05, -1.0, 0.12)],
		["RightLeg", "RightFoot", Vector3(0.0, -1.0, -0.22)],
		["RightFoot", "RightToeBase", Vector3(0.0, -0.9, 0.42)],
	]
	var pairs: Array = []   # [bone, child, dir]

	func setup(sk: Skeleton3D) -> void:
		for a: Array in AIMS:
			var b := sk.find_bone(a[0])
			var c := sk.find_bone(a[1])
			if b >= 0 and c >= 0:
				pairs.append([b, c, (a[2] as Vector3).normalized()])

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		for pr: Array in pairs:
			_aim(sk, int(pr[0]), int(pr[1]), pr[2])

	func _aim(sk: Skeleton3D, bone: int, child: int, dir: Vector3) -> void:
		var pg := sk.get_bone_global_pose(sk.get_bone_parent(bone))
		var g := pg * Transform3D(Basis(sk.get_bone_pose_rotation(bone)), sk.get_bone_pose_position(bone))
		var cur := (g.basis * sk.get_bone_pose_position(child)).normalized()
		var turn := Quaternion(cur, dir)
		sk.set_bone_pose_rotation(bone, Quaternion((pg.basis.inverse() * Basis(turn) * g.basis).orthonormalized()))

## The game's dress index of a crewmate (client/others_view.gd's figures), -1 when unknown.
func _crew_index(id: String) -> int:
	if not is_inside_tree():
		return -1
	var fig := get_tree().root.find_child("Crew_%s" % id, true, false)
	if fig == null:
		return -1
	var others: Variant = fig.get_parent().get("figures")
	if others is Dictionary and (others as Dictionary).has(id):
		return int((others as Dictionary)[id].get("index", -1))
	return -1

## The hung player's own camera, set after the frame's own camera: a standing eye over the drawn feet (so it starts
## where their eye was and rises with them, never dipping), turned by the cord unless CAUGHT SCENES SOFT is on.
func _own_camera(at: Vector3, turn: float, kick_age := -1.0) -> void:
	if not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	cam.global_position = at + Vector3(0.0, HUNG_EYE, 0.0)
	cam.rotation = own_look(cam.rotation, turn, _soft())
	# A kick jolts their own view (a small roll, never with SOFT) as well as the hand, so F is seen to do something.
	var jolt := kick_jolt(kick_age, _soft())
	cam.rotation.z = float(jolt[1])
	_eye_at = cam.global_position
	_eye_ht_left = -1.0
	# The arm passes their head on its way to the collar: segments within NEAR_EYE of the eye are not drawn on their own
	# screen (at that range they would be a wall of skin, not an arm).
	for m: Node in _limb:
		var seg := m as Node3D
		var a := seg.global_position
		var b := seg.global_transform * Vector3(0.0, -UPPER, 0.0)
		var q := Geometry3D.get_closest_point_to_segment(cam.global_position, a, b)
		if q.distance_to(cam.global_position) < NEAR_EYE:
			(seg as VisualInstance3D).layers = 0
	# Their own screen shows the hand that holds them as the fingers over the top of their view (below); the lamp's own
	# hand, a few centimetres from their eye on their collar, is not drawn there (it would be a wall of skin).
	if _palm != null:
		for m: Node in [_palm] + _palm.find_children("*", "VisualInstance3D", true, false):
			if m is VisualInstance3D:
				(m as VisualInstance3D).layers = 0
	# What holds them, at the top of their own view: the fingertips and nails curled over their collar (a copy of the
	# lamp's own hand on the camera, lit by the same ember). Still, so CAUGHT SCENES SOFT changes nothing here.
	if _cam_hand == null and _palm != null:
		_cam_hand = _palm.duplicate() as Node3D
		_cam_hand.name = "HeldHand"
		for m: Node in [_cam_hand] + _cam_hand.find_children("*", "VisualInstance3D", true, false):
			if m is VisualInstance3D:
				(m as VisualInstance3D).layers = 1
		cam.add_child(_cam_hand)
		for c: Node in _cam_hand.find_children("*", "Node3D", true, false):
			var nm := String(c.name)
			if nm.length() == 4 and nm.begins_with("F") and nm[2] == "_":
				(c as Node3D).rotation = Vector3(CAM_BEND[int(nm[3])], 0.0, 0.0)
			elif nm.length() == 2 and nm.begins_with("F"):
				(c as Node3D).rotation = Vector3(0.0, 0.0, (float(int(nm[1])) - 1.5) * SPLAY * 0.8)
	if _cam_hand != null:
		_cam_hand.transform = cam_hand_transform(kick_age, _soft())

## Where the held hand sits in the hung player's camera: its wrist above the top edge, the curled fingertips hanging into
## the top of the view, the backs of the fingers (the nails) toward them.
static func cam_hand_transform(kick_age := -1.0, soft := false) -> Transform3D:
	var jolt := kick_jolt(kick_age, soft)
	return Transform3D(Basis(Vector3.RIGHT, CAM_HAND_TIP) * Basis(Vector3.FORWARD, float(jolt[1]) * 2.0), CAM_HAND_AT + (jolt[0] as Vector3))

## A kick seen on the kicker's own screen, `age` seconds after it (-1: none): [the hand's swing (a few cm), the view's
## roll (radians, at most 3 degrees; none with SOFT)], decaying over about 0.4 s.
static func kick_jolt(age: float, soft: bool) -> Array:
	if age < 0.0 or age > KICK_JOLT_FOR:
		return [Vector3.ZERO, 0.0]
	var fade := exp(-age * 7.0) * (1.0 - age / KICK_JOLT_FOR)
	var swing := Vector3(0.07 * sin(age * 16.0), 0.05 * sin(age * 12.0 + 0.8), 0.0) * fade
	var roll := 0.0 if soft else deg_to_rad(KICK_ROLL_DEG) * sin(age * 26.0) * fade
	return [swing, roll]

func _exit_tree() -> void:
	_drop_cam_hand()

func _drop_cam_hand() -> void:
	if _cam_hand != null and is_instance_valid(_cam_hand):
		_cam_hand.queue_free()
	_cam_hand = null

static func _is_cut_under_way(rec: Dictionary, ht: float) -> bool:
	var n: Array = rec.get("n", [])
	var cut := float(n[7]) if n.size() > 7 and n[7] != null else -1.0
	return str(rec["state"]) == "holding" and cut >= 0.0 and ht >= cut

## The player cutting a hung crewmate down: this screen's player is within the cut's reach of the spot holding F while a
## cut goes on. Their view eases up the cord (half as far with SOFT) and eases back over CUT_LOOK_OUT when it ends.
func _cutter_step(rec: Dictionary, ht: float, delta: float) -> void:
	var me := false
	if _is_cut_under_way(rec, ht) and is_inside_tree() and InputMap.has_action("use") and Input.is_action_pressed("use"):
		var cam := get_viewport().get_camera_3d()
		me = cam != null and Vector2(cam.global_position.x - float(rec["x"]), cam.global_position.z - float(rec["z"])).length() <= CUT_LOOK_REACH
	_cut_lift = cut_lift_next(_cut_lift, me, delta)
	if _cut_lift > 0.001:
		call_deferred(&"_cutter_camera")

## The cutter's lift after `delta` s: up over 0.5 s while cutting, down over CUT_LOOK_OUT after.
static func cut_lift_next(lift: float, cutting: bool, delta: float) -> float:
	return minf(1.0, lift + delta / 0.5) if cutting else maxf(0.0, lift - delta / CUT_LOOK_OUT)

func _cutter_camera() -> void:
	if not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var k := smoothstep(0.0, 1.0, _cut_lift)
	cam.rotation.x = maxf(cam.rotation.x, CUT_LOOK_PITCH * (0.5 if _soft() else 1.0) * k)

## The hung player's look: exactly their own mouse look (the game's own pitch range), never turned by the cord, so it
## neither snaps at the take nor at the cut. `turn` and `soft` are kept for callers; neither changes the look.
static func own_look(rot: Vector3, _turn_now: float, _soft_on: bool) -> Vector3:
	return Vector3(clampf(rot.x, LOOK_PITCH.x, LOOK_PITCH.y), rot.y, rot.z)