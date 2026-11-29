# The Annex's badge doors on screen (DG2; the rules are sim/dangers/badge_doors.gd). One view per door, standing at
# the doorway's middle, turned so local +X runs along the wall and local +Z crosses the doorway from cell a to b.
#
# What is drawn, all from the record's state and since (host time), never from this screen's own clock:
#   - a grey steel frame on both faces, a little prouder and wider than the Annex's cream wooden frame it covers;
#   - the leaf: a grey steel slab with no window (kick plate, panel lines, push plate, edge pull), sliding out of a
#     pocket inside the drawn wall on the side where the wall runs on (nothing ever swings across a room or a hide).
#     Shut while the rules say shut. Held by a body, it stays out against the holder and pushes on each beat;
#   - the lamp: a fitting on both faces, a dark box on a short arm from a wall plate, its lenses set in bezels on its
#     face, both ends and underside under thin guard bars, and a lit band in a dark channel under the frame head, so
#     it reads from down a corridor, from straight on and from under it. Green; amber blinking under the buzzer (the
#     head band flickering against it) and slowly while a body holds it; red; green blinking in the chirp (about to
#     open); steady green while it stands open for the Temp's badge. Glow materials and no light, dimmed but still
#     their colour when the room's light goes;
#   - a black badge reader beside the door on both faces whose LED follows the lamp and, through the red, blinks
#     faster and faster over its last seconds (the wait, without a number); a magnetic lock bar at the head on the
#     room side; on the corridor side a laminated company notice in the Annex's own sign lettering; on the floor each
#     side, a rubber mat edged with yellow tape, the exact patch where a body's feet hold the door.
# Sounds, made here from arithmetic (no files), each set in its stream to the game's loudness for its category and
# played through the base's play_cue (the mix's bus, reach and max_db): the buzzer under every warn, the slide and the
# lock's clunk on every shut, two chirps before it opens, the clack of the lock letting go and the slide back, a
# louder reader beep before the clack when the Temp badges through, and, while a body holds it, the reader's quiet
# beep and the leaf's rubber bump once a second. Each starts part way in when this screen meets the state late, so
# every screen hears the same moment. A player who walks into the shut leaf hears a low "denied" double tone from the
# reader and sees its LED flash: that is only on their own screen, and it is not a prompt.
extends "res://client/dangers/kind_view.gd"

const Level = preload("res://client/level.gd")
const Rules = preload("res://sim/dangers/badge_doors.gd")

## The Temp's badge, on screen (host time into an opening the record marks as the Temp's): it lifts its lanyard card
## to the reader over RAISE_TIME (a short arm raise, like its stapler raise); the accept beep and the reader's green
## flash land at BEEP_AT, on the raise; the lock's clack at CLACK_AT. The leaf slides from the start, as the rules
## open the doorway then.
const RAISE_TIME := 0.4
const BEEP_AT := 0.15
const CLACK_AT := 0.3
const FLASH_TIME := 0.25
## The Temp raises its arm only when it is this near the doorway (it opens the door at the badge reach, 2 m).
const RAISE_NEAR := 3.5

## Holds the Temp's card out towards the reader: added to its skeleton by this view, weighted by `influence` (0 at
## rest), after the Temp's own pose each frame. The left arm (its right hand holds the stapler): the upper arm down
## and forward to an elbow, the forearm bent up to a hand HAND_OUT from the shoulder towards the reader, HAND_Y over
## the floor; the card sits in that hand, its face to the reader. Screen only.
class Raise extends SkeletonModifier3D:
	## The reader on the Temp's side (world), and the floor's height under the Temp.
	var target := Vector3.ZERO
	var floor_y := 0.0
	var card: Node3D = null
	## Where the hand and elbow were aimed on the last update (world), for tests.
	var hand_at := Vector3.ZERO
	var elbow_at := Vector3.ZERO
	var _idx := {}
	func _bone(sk: Skeleton3D, short: String) -> int:
		if not _idx.has(short):
			_idx[short] = -1
			for i in sk.get_bone_count():
				if sk.get_bone_name(i).ends_with(short):
					_idx[short] = i
					break
		return int(_idx[short])
	func _process_modification_with_delta(_delta: float) -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		var sh := _bone(sk, "LeftArm")
		if sh < 0:
			return
		var shoulder: Vector3 = sk.global_transform * sk.get_bone_global_pose(sh).origin
		var d := Vector3(target.x - shoulder.x, 0.0, target.z - shoulder.z)
		d = d.normalized() if d.length() > 1e-4 else Vector3.FORWARD
		hand_at = shoulder + d * HAND_OUT
		hand_at.y = floor_y + HAND_Y
		elbow_at = shoulder + d * (HAND_OUT * 0.45) + Vector3(0.0, -0.24, 0.0)
		var to_sk := sk.global_transform.affine_inverse()
		for pair: Array in [["LeftArm", "LeftForeArm", elbow_at], ["LeftForeArm", "LeftHand", hand_at]]:
			var i := _bone(sk, pair[0])
			var j := _bone(sk, pair[1])
			if i < 0 or j < 0:
				return
			var gi := sk.get_bone_global_pose(i)
			var cur := sk.get_bone_global_pose(j).origin - gi.origin
			var goal: Vector3 = (to_sk * (pair[2] as Vector3)) - gi.origin
			if cur.length() < 1e-4 or goal.length() < 1e-4:
				continue
			var q := Quaternion(cur.normalized(), goal.normalized())
			# As the Temp's own view turns a joint (temp_view.gd _spin): the turn in the parent's frame, on the local pose.
			var parent := sk.get_bone_parent(i)
			var pb := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis()
			var local := pb.inverse() * Basis(q) * pb
			sk.set_bone_pose_rotation(i, (local * Basis(sk.get_bone_pose_rotation(i))).get_rotation_quaternion())
		var h := _bone(sk, "LeftHand")
		if card != null and h >= 0:
			var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(h).origin
			card.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), at + d * 0.06 + Vector3(0, 0.08, 0))

## The card held out: this far from the shoulder towards the reader, this high over the floor (m), and its size.
const HAND_OUT := 0.5
const HAND_Y := 1.4
const CARD_SIZE := Vector3(0.12, 0.08, 0.006)

const RATE := 22050
const WALL_HALF := 0.07
const OPEN_HALF := 0.55
const OPEN_H := 2.1
## The frame: how far it stands off the wall face, the jambs' width, the head's height (all over the cream frame's).
const PROUD := 0.055
const JAMB_W := 0.08
const HEAD_H := 0.04
## The lamp box's middle: above the Annex's running-man sign over every door (2.15 to 2.40 m).
const LAMP_Y := 2.6
## The lamp: a dark box on a short arm from a wall plate, its depth out from the arm, width along the wall and
## height; each lit face is a lens set in a dark bezel BEZEL wide, under two thin guard bars.
const LAMP_OUT := 0.5
const LAMP_W := 0.34
const LAMP_H := 0.34
const LAMP_ARM := 0.08
const BEZEL := 0.04
## The ends (what a corridor sees from far) keep a thinner bezel, so the colour still carries at 14 m.
const END_BEZEL := 0.02
## The leaf: width (overlapping the opening a little each side), height, thickness.
const LEAF_W := 1.18
const LEAF_H := 2.14
const LEAF_T := 0.04
## A door held by a body: how much of the leaf shows in the opening all the while (metres past the jamb), how much
## at the peak of each push (once a second, with the beep and a rubber bump), and how long a push lasts (s).
const HELD_SHOW := 0.17
const NUDGE := 0.26
const NUDGE_TIME := 0.4
## Lamp colours (the glow's colour; energy scaled by the room's light).
const GREEN := Color(0.1, 0.95, 0.25)
const AMBER := Color(1.0, 0.26, 0.0)
const RED := Color(1.0, 0.08, 0.05)
const OFF := Color(0.08, 0.07, 0.06)
const LAMP_ENERGY := 1.9
const DARK_ENERGY := 0.8
## Blinks (Hz): the buzzer's amber, the chirp's green, a held door's slow amber.
const WARN_HZ := 2.75
const CHIRP_HZ := 1.5
const HELD_HZ := 1.0
## The reader's LED through the red: steady until this many seconds are left, then blinking from LED_SLOW to
## LED_FAST periods (seconds).
const LED_COUNT := 6.0
const LED_SLOW := 1.0
const LED_FAST := 0.2
## Each cue's loudness in its stream (dBFS, kind_view.measure's figure) and its category (bus, reach, max distance).
const BUZZ_LOUD := -23.8
const SHUT_LOUD := -22.5
const CHIRP_LOUD := -24.0
const CLACK_LOUD := -24.5
const BADGE_LOUD := -21.0
const BEEP_LOUD := -24.5
const DENIED_LOUD := -24.5
const BUMP_LOUD := -23.0
const PEAK_LIMIT := -1.5
const CAT_FAR := &"effect"
const CAT_NEAR := &"item"
## The denied tone: a body this near the shut leaf's face (across) and within the opening (along), metres; at most
## one every DENIED_GAP seconds of this screen's own clock (it is this screen's own feedback, never the rules').
const DENIED_ACROSS := 0.75
const DENIED_GAP := 1.4
const STEEL := Color(0.6, 0.62, 0.63)
## The holding band's rubber mat and its tape edge.
const MAT_COL := Color(0.40, 0.39, 0.36)
const TAPE_COL := Color(0.98, 0.78, 0.05)
const TAPE_SEG := 0.25
## The tape's width, and how far its top stands over the mat's (so the filter keeps it whole on the carpet).
const TAPE_W := 0.1
const TAPE_RISE := 0.01
const TAPE_EMIT := 0.35
const LEAF_COL := Color(0.68, 0.69, 0.68)
## The notice: its words in the Annex's sign lettering (client/pixel_font.gd), the heading on a slate band.
const NOTICE_HEAD := "SECURE AREA"
const NOTICE_LINES: Array[String] = ["ONE BADGE,", "ONE PERSON.", "DO NOT HOLD", "THIS DOOR."]
const NOTICE_W := 0.6
const NOTICE_H := 0.5
const NOTICE_Y := 1.72
## Slate pixels left clear each side of the heading.
const NOTICE_MARGIN := 3

static var _cache := {}

var _leaf: Node3D
var _pocket := 1.0
var _lamps: Array[ShaderMaterial] = []
var _strips: Array[ShaderMaterial] = []
var _leds: Array[ShaderMaterial] = []
var _beeps_done := -1
var _playing: AudioStreamPlayer3D
var _state: StringName = &""
var _since := -1.0
var _denied_at := -100.0
var _flash_until := -100.0
var _badge_step := 0
var _reader_x := 0.0
var _raise: Raise = null
var _card: MeshInstance3D = null
## How far the Temp's arm is raised now (0 to 1), and whether the reader flashes green (for tests and the look script).
var raise_w := 0.0
var badge_flash := false
## For tests and the look script: the last cues this view started [[name, category], ...].
var played: Array = []

func build(rec: Dictionary, ctx: Dictionary) -> void:
	rotation = Vector3(0.0, float(rec["yaw"]), 0.0)
	var n: Array = rec["n"]
	var a := Vector2i(int(n[0]), int(n[1]))
	var b := Vector2i(int(n[2]), int(n[3]))
	var level := int(rec["level"])
	var lv: Node = ctx.get("level")
	# Which face is the corridor's (+Z is towards b), and which side the wall runs on for the pocket.
	var corridor_z := 1.0
	var plaque_x := 1.0
	_pocket = 1.0
	if lv != null and lv.has_method("kind"):
		if str(lv.kind(level, a.x, a.y)) == "corridor":
			corridor_z = -1.0
		_pocket = _pocket_side(lv, level, a, b)
		# The cream number plaque (client/annex_view.gd) hangs at 0.8 m along (-n) x up, n towards the corridor;
		# the reader and the notice go on the other side.
		var nrm := Vector3(0, 0, corridor_z)
		var along := (-nrm).cross(Vector3.UP)
		plaque_x = signf(along.x) if absf(along.x) > 0.5 else 1.0
	var steel := Level.prop_material(STEEL)
	var leaf_mat := Level.prop_material(LEAF_COL)
	var black := Level.prop_material(Color(0.05, 0.05, 0.06))
	var housing := Level.prop_material(Color(0.2, 0.21, 0.22))
	for face: float in [-1.0, 1.0]:
		var zf := face * (WALL_HALF + PROUD * 0.5)
		# The frame: two jambs and a head on this face.
		for side: float in [-1.0, 1.0]:
			_box(steel, Vector3(JAMB_W, OPEN_H + HEAD_H, PROUD), Vector3(side * (OPEN_HALF + JAMB_W * 0.5), (OPEN_H + HEAD_H) * 0.5, zf))
		_box(steel, Vector3(2.0 * (OPEN_HALF + JAMB_W), HEAD_H, PROUD), Vector3(0, OPEN_H + HEAD_H * 0.5, zf))
		var lens := Level.glow_material(GREEN, LAMP_ENERGY)
		_lamps.append(lens)
		_build_lamp(face, lens, housing, black)
		# The strip under the frame head, across the doorway: a lit band set in a dark channel.
		var strip := Level.glow_material(GREEN, LAMP_ENERGY)
		_strips.append(strip)
		_box(black, Vector3(2.0 * OPEN_HALF + 0.04, 0.05, 0.05), Vector3(0, OPEN_H - 0.025, face * (WALL_HALF + 0.025)))
		_box(strip, Vector3(2.0 * OPEN_HALF - 0.02, 0.02, 0.006), Vector3(0, OPEN_H - 0.027, face * (WALL_HALF + 0.053)))
		_box(strip, Vector3(2.0 * OPEN_HALF - 0.02, 0.006, 0.03), Vector3(0, OPEN_H - 0.052, face * (WALL_HALF + 0.025)))
		# The holding band on the floor: a worn rubber mat edged with yellow tape, exactly where a body's feet hold the
		# door (the rules' band, the body's radius included).
		_build_mat(face)
		# The reader beside the door, with its LED and a pale pad.
		var rx := -plaque_x * (OPEN_HALF + JAMB_W + 0.16)
		_reader_x = rx
		_box(black, Vector3(0.09, 0.14, 0.03), Vector3(rx, 1.2, face * (WALL_HALF + 0.015)))
		_box(Level.prop_material(Color(0.22, 0.23, 0.25)), Vector3(0.06, 0.06, 0.004), Vector3(rx, 1.18, face * (WALL_HALF + 0.032)))
		var led := Level.glow_material(GREEN, LAMP_ENERGY)
		_leds.append(led)
		_box(led, Vector3(0.03, 0.016, 0.006), Vector3(rx, 1.25, face * (WALL_HALF + 0.032)))
		if face == corridor_z:
			# The company notice beside the door over the reader, laminated, in the floor's sign lettering.
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(NOTICE_W, NOTICE_H)
			q.mesh = qm
			q.material_override = Level.prop_material(Color.WHITE, notice_tex(), false, 0.0, 0.3)
			q.position = Vector3(-plaque_x * (OPEN_HALF + JAMB_W + 0.06 + NOTICE_W * 0.5), NOTICE_Y, face * (WALL_HALF + 0.006))
			q.rotation = Vector3(0, 0.0 if face > 0.0 else PI, 0)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(q)
		else:
			# The magnetic lock bar at the head, on the room side.
			# (above the frame head, clear of the lit band under it)
			_box(steel, Vector3(0.62, 0.06, 0.05), Vector3(0, OPEN_H + HEAD_H + 0.06, face * (WALL_HALF + 0.03)))
	# The threshold between the two mats, in the opening itself.
	_box(Level.prop_material(MAT_COL), Vector3(2.0 * OPEN_HALF, 0.008, 2.0 * WALL_HALF + 0.002), Vector3(0, 0.004, 0))
	# The leaf: a slab with a darker kick plate, two panel lines, a steel push plate at hand height and an edge pull.
	_leaf = Node3D.new()
	add_child(_leaf)
	_box(leaf_mat, Vector3(LEAF_W, LEAF_H, LEAF_T), Vector3(0, LEAF_H * 0.5, 0), _leaf)
	var trim := Level.prop_material(Color(0.47, 0.48, 0.49))
	for face: float in [-1.0, 1.0]:
		_box(trim, Vector3(LEAF_W - 0.06, 0.25, 0.004), Vector3(0, 0.16, face * (LEAF_T * 0.5 + 0.002)), _leaf)
		_box(trim, Vector3(LEAF_W - 0.1, 0.025, 0.004), Vector3(0, 0.98, face * (LEAF_T * 0.5 + 0.002)), _leaf)
		_box(trim, Vector3(LEAF_W - 0.1, 0.025, 0.004), Vector3(0, 1.9, face * (LEAF_T * 0.5 + 0.002)), _leaf)
		_box(steel, Vector3(0.12, 0.32, 0.006), Vector3(-_pocket * (LEAF_W * 0.5 - 0.2), 1.2, face * (LEAF_T * 0.5 + 0.003)), _leaf)
		_box(black, Vector3(0.025, 0.3, 0.012), Vector3(-_pocket * (LEAF_W * 0.5 - 0.06), 1.05, face * (LEAF_T * 0.5 + 0.006)), _leaf)
	_apply(rec, 0.0, 0.0)

## The lamp on one face: a wall plate, a short arm, the dark housing, and a lens set in a bezel on its face, both ends
## and underneath, each under two thin guard bars.
func _build_lamp(face: float, lens: Material, housing: Material, black: Material) -> void:
	_box(housing, Vector3(0.24, 0.24, 0.02), Vector3(0, LAMP_Y, face * (WALL_HALF + 0.01)))
	_box(black, Vector3(0.07, 0.07, LAMP_ARM), Vector3(0, LAMP_Y, face * (WALL_HALF + 0.02 + LAMP_ARM * 0.5)))
	var z0 := WALL_HALF + 0.02 + LAMP_ARM
	var zc := face * (z0 + LAMP_OUT * 0.5)
	var bot := LAMP_Y - LAMP_H * 0.5
	_box(housing, Vector3(LAMP_W, LAMP_H, LAMP_OUT), Vector3(0, LAMP_Y, zc))
	var g := 0.012
	# The face.
	var fz := face * (z0 + LAMP_OUT + 0.004)
	_box(lens, Vector3(LAMP_W - 2.0 * BEZEL, LAMP_H - 2.0 * BEZEL, 0.008), Vector3(0, LAMP_Y, fz))
	for k: float in [-1.0, 1.0]:
		_box(black, Vector3(LAMP_W - BEZEL, g, g), Vector3(0, LAMP_Y + k * LAMP_H / 6.0, fz + face * 0.008))
	# Both ends.
	for end: float in [-1.0, 1.0]:
		var ex := end * (LAMP_W * 0.5 + 0.004)
		_box(lens, Vector3(0.008, LAMP_H - 2.0 * END_BEZEL, LAMP_OUT - 2.0 * END_BEZEL), Vector3(ex, LAMP_Y, zc))
		for k: float in [-1.0, 1.0]:
			_box(black, Vector3(g, g, LAMP_OUT - BEZEL), Vector3(ex + end * 0.008, LAMP_Y + k * LAMP_H / 6.0, zc))
	# Underneath.
	_box(lens, Vector3(LAMP_W - 2.0 * BEZEL, 0.008, LAMP_OUT - 2.0 * BEZEL), Vector3(0, bot - 0.004, zc))
	for k: float in [-1.0, 1.0]:
		_box(black, Vector3(g, g, LAMP_OUT - BEZEL), Vector3(k * LAMP_W / 6.0, bot - 0.012, zc))

## The mat on one face: from the wall face out to the band's edge across, and the band's length along, at the feet.
func _build_mat(face: float) -> void:
	var along: float = Rules.BAND_HALF + Rules.PLAYER_R
	var across: float = Rules.BAND_ACROSS + Rules.PLAYER_R
	var deep := across - WALL_HALF
	var zc := face * (WALL_HALF + deep * 0.5)
	_box(Level.prop_material(MAT_COL), Vector3(2.0 * along, 0.008, deep), Vector3(0, 0.004, zc))
	var th := 0.008 + TAPE_RISE
	# Hazard tape round its three open edges: yellow and black in TAPE_SEG lengths, so it reads on the yellow carpet.
	# Safety tape has a little sheen of its own, so its yellow stands clear of the yellow carpet after the filter.
	var yellow := Level.prop_material(TAPE_COL, null, false, 0.0, TAPE_EMIT)
	var black := Level.prop_material(Color(0.04, 0.04, 0.04))
	var tw := TAPE_W
	var segs := int(round(2.0 * along / TAPE_SEG))
	var seg := 2.0 * along / float(segs)
	for k in segs:
		_box(yellow if k % 2 == 0 else black, Vector3(seg, th, tw), Vector3(-along + (k + 0.5) * seg, th * 0.5, face * (across - tw * 0.5)))
	for side: float in [-1.0, 1.0]:
		var n2 := maxi(1, int(round((deep - tw) / TAPE_SEG)))
		var sg := (deep - tw) / float(n2)
		for k in n2:
			var z := WALL_HALF + (k + 0.5) * sg
			_box(black if k % 2 == 0 else yellow, Vector3(tw, th, sg), Vector3(side * (along - tw * 0.5), th * 0.5, face * z))

## The notice's picture: cream paper, a slate heading band, dark words, as the Annex's fire notice is drawn.
static func notice_tex() -> Texture2D:
	if _cache.has("notice_tex"):
		return _cache["notice_tex"]
	# Wide enough that the heading keeps NOTICE_MARGIN pixels of slate each side (it smeared into the edge at 3 m).
	var w := maxi(72, PixelFont.width(NOTICE_HEAD) + 2 * NOTICE_MARGIN + 2)
	var img := Image.create(w, 60, false, Image.FORMAT_RGBA8)
	var paper := Color(0.95, 0.92, 0.8)
	var ink := Color(0.14, 0.13, 0.12)
	img.fill(Color(0.55, 0.55, 0.52))
	img.fill_rect(Rect2i(1, 1, w - 2, 58), paper)
	img.fill_rect(Rect2i(1, 1, w - 2, 11), Color(0.16, 0.2, 0.22))
	PixelFont.blit(img, NOTICE_HEAD, Vector2i((w - PixelFont.width(NOTICE_HEAD)) / 2, 3), paper)
	for i in NOTICE_LINES.size():
		var line: String = NOTICE_LINES[i]
		PixelFont.blit(img, line, Vector2i((w - PixelFont.width(line)) / 2, 16 + i * 10), ink)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["notice_tex"] = tex
	return tex

func _box(mat: Material, size: Vector3, at: Vector3, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(mi)
	return mi

## +1 or -1: the side along local +X where the wall runs on past the doorway (the leaf's pocket).
func _pocket_side(lv: Node, level: int, a: Vector2i, b: Vector2i) -> float:
	var x_dir := global_basis_x()
	var step := Vector2i(roundi(x_dir.x), roundi(x_dir.z))
	var W: int = lv.W
	var e: Dictionary = lv.edges[level]
	for s: int in [1, -1]:
		var kind := ""
		if a.x == b.x:
			var ey := maxi(a.y, b.y)
			var nx := a.x + step.x * s
			if nx >= 0 and nx < W:
				kind = str((e.horizontal as Array)[ey * W + nx])
		else:
			var ex := maxi(a.x, b.x)
			var ny := a.y + step.y * s
			if ny >= 0 and ny < int(lv.H):
				kind = str((e.vertical as Array)[ny * (W + 1) + ex])
		if kind == "wall":
			return float(s)
	return 1.0

func global_basis_x() -> Vector3:
	return Basis(Vector3.UP, rotation.y).x

func changed(rec: Dictionary, before: Dictionary, ht: float) -> void:
	var s: StringName = rec["state"]
	if s != _state or float(rec["since"]) != _since:
		_enter(rec, ht)

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	if StringName(rec["state"]) != _state or float(rec["since"]) != _since:
		_enter(rec, ht)
	var into := seconds_in(rec, ht)
	var now := Time.get_ticks_msec() / 1000.0
	# Held by a body: once a second of host time, the reader's beep and the leaf's rubber bump against the holder.
	# Held for the Temp's badge alone (n[7]): a plain open door, no beep, no push.
	if _state == &"held" and not held_for_badge(rec):
		var k := int(floor(into))
		if k != _beeps_done:
			_beeps_done = k
			_cue(&"beep", beep_stream(), _reader_at(), CAT_NEAR)
			_cue(&"bump", bump_stream(), to_global(Vector3(_pocket * OPEN_HALF, 1.0, 0)), CAT_NEAR)
	# The Temp's badge: the card to the reader, the accept beep and a green flash on the raise, then the clack.
	raise_w = 0.0
	badge_flash = false
	if _state == &"opening" and badged(rec):
		if into < RAISE_TIME:
			raise_w = sin(clampf(into / RAISE_TIME, 0.0, 1.0) * PI)
		badge_flash = into >= BEEP_AT and into < BEEP_AT + FLASH_TIME
		if _badge_step < 1 and into >= BEEP_AT:
			_badge_step = 1
			var bs := badge_stream()
			if into - BEEP_AT < bs.get_length() - 0.02:
				_cue(&"badge", bs, _reader_at(), CAT_FAR, into - BEEP_AT)
		if _badge_step < 2 and into >= CLACK_AT:
			_badge_step = 2
			var cs := clack_stream(maxf(float((rec["n"] as Array)[5]), 0.1))
			if into - CLACK_AT < cs.get_length() - 0.02:
				_playing = _cue(&"clack", cs, global_position + Vector3(0, 1.6, 0), CAT_FAR, into - CLACK_AT)
	_drive_raise(rec)
	# Walked into the shut leaf: the reader says no (this screen only).
	if (_state == &"red" or _state == &"chirp") and now - _denied_at >= DENIED_GAP and _at_leaf(_my_body()):
		_denied_at = now
		_flash_until = now + 0.45
		_cue(&"denied", denied_stream(), _reader_at(), CAT_NEAR)
	_track_side(_my_body())
	_apply(rec, into, now)

## The leaf put a player back out of its way (the rules' push while shut): the rubber bump at the leaf, heard by
## whoever is near, and the reader's no with its flash, never closer than DENIED_GAP to the last one. On the pushed
## player's own screen, a push that landed them on the far side from where they came (they got through) is the bump
## alone: no "no" while it lets them through.
func event(e: Dictionary, ht: float) -> void:
	if str(e.get("type", "")) != "dangerPush":
		return
	_cue(&"bump", bump_stream(), global_position + Vector3(0, 1.0, 0), CAT_NEAR)
	var landed: Variant = _point_of(e.get("at"))
	if str(e.get("playerId", "")) == my_id() and landed is Vector3 and _cam_side != 0.0 and signf(to_local(landed as Vector3).z) != _cam_side:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _denied_at >= DENIED_GAP:
		_cue(&"denied", denied_stream(), _reader_at(), CAT_NEAR)
		_denied_at = now
	_flash_until = now + 0.45

## A point (world) from an event's body, however it arrived: a Move.Body, {x, y, z} or [x, y, z]; else null.
static func _point_of(v: Variant) -> Variant:
	if v is Object and v != null and "x" in v and "z" in v:
		return Vector3(float(v.get("x")), float(v.get("y")) if "y" in v else 0.0, float(v.get("z")))
	if v is Dictionary and (v as Dictionary).has("x") and (v as Dictionary).has("z"):
		return Vector3(float(v["x"]), float(v.get("y", 0.0)), float(v["z"]))
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return null

## Which face of the door this screen's camera was last on while clear of the leaf (-1 or 1; 0 not yet known).
var _cam_side := 0.0
func _track_side(p: Variant) -> void:
	if p is Vector3:
		var z := to_local(p as Vector3).z
		if absf(z) > DENIED_ACROSS:
			_cam_side = signf(z)

func _reader_at() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)

## An opening the record marks as the Temp's badge.
static func badged(rec: Dictionary) -> bool:
	var n: Array = rec["n"]
	return n.size() > 7 and float(n[7]) > 0.5

## The Temp's view on this floor (client/temp_view.gd), or null; looked up once and kept while it lives.
var _temp: Node3D = null
func _find_temp() -> Node3D:
	if _temp != null and is_instance_valid(_temp):
		return _temp
	_temp = null
	var tree := get_tree()
	if tree == null:
		return null
	for nd: Node in tree.root.find_children("*", "Node3D", true, false):
		if nd is TempView:
			_temp = nd as Node3D
			break
	return _temp

## Hold the Temp's card out (raise_w) towards the reader on its side of the door.
func _drive_raise(_rec: Dictionary) -> void:
	if raise_w <= 0.0 and _raise == null:
		return
	var temp := _find_temp() if raise_w > 0.0 else _temp
	var near := temp != null and temp.global_position.distance_to(global_position) <= RAISE_NEAR
	if _raise == null and temp != null and near and raise_w > 0.0:
		var sk := temp.find_children("*", "Skeleton3D", true, false)
		if not sk.is_empty():
			_raise = Raise.new()
			_card = MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = CARD_SIZE
			_card.mesh = cm
			# A faint glow, as the notice paper is lit, so it reads as a pale chip in the hand at 3 to 5 m.
			var glow := StandardMaterial3D.new()
			glow.albedo_color = Color(0.95, 0.95, 0.92)
			glow.emission_enabled = true
			glow.emission = Color(0.95, 0.95, 0.9)
			glow.emission_energy_multiplier = 0.9
			_card.material_override = glow
			_card.top_level = true
			_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_card)
			_raise.card = _card
			(sk[0] as Skeleton3D).add_child(_raise)
	if _raise == null or not is_instance_valid(_raise):
		_raise = null
		return
	var w := raise_w if near else 0.0
	_raise.influence = w
	_raise.active = w > 0.0
	if _card != null:
		_card.visible = w > 0.05
	if temp != null:
		var face := signf(to_local(temp.global_position).z)
		_raise.target = to_global(Vector3(_reader_x, 1.25, (face if face != 0.0 else 1.0) * (WALL_HALF + 0.05)))
		_raise.floor_y = global_position.y

## This screen's own body (the camera's feet), or null.
func _my_body() -> Variant:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	return cam.global_position if cam != null else null

## Whether a point (world) is right against the shut leaf, either face, within the opening.
func _at_leaf(p: Variant) -> bool:
	if not p is Vector3:
		return false
	var local := to_local(p as Vector3)
	return absf(local.x) <= OPEN_HALF and absf(local.z) <= DENIED_ACROSS and local.y > -0.5 and local.y < 2.5

func _cue(name: StringName, st: AudioStreamWAV, at: Vector3, cat: StringName, from := 0.0) -> AudioStreamPlayer3D:
	played.append([name, cat])
	if played.size() > 16:
		played.pop_front()
	return play_cue(st, at, cat, 0.0, from)

## A state begins (or this screen meets it late): its sound, started part way in.
func _enter(rec: Dictionary, ht: float) -> void:
	_state = rec["state"]
	_since = float(rec["since"])
	_beeps_done = -1
	var n: Array = rec["n"]
	var length := float(n[4])
	var slide := float(n[5])
	var into := seconds_in(rec, ht)
	var at := global_position + Vector3(0, 1.6, 0)
	var st: AudioStreamWAV = null
	var name := &""
	match _state:
		&"warn":
			st = buzz_stream(maxf(length, 0.2))
			name = &"buzz"
		&"shutting":
			st = shut_stream(maxf(slide, 0.1))
			name = &"shut"
		&"chirp":
			st = chirp_stream()
			name = &"chirp"
		&"opening":
			# The Temp's badge: its beep and clack come on the arm's raise (frame); a timed opening clacks now.
			_badge_step = 0
			if not badged(rec):
				st = clack_stream(maxf(slide, 0.1))
				name = &"clack"
	if _playing != null and is_instance_valid(_playing) and _state != &"warn":
		_playing.stop()
	if st != null and into < st.get_length() - 0.02:
		_playing = _cue(name, st, at, CAT_FAR, maxf(0.0, into))

## The leaf and the lamps for this moment of the state (`now`: this screen's clock, for the denied flash only).
func _apply(rec: Dictionary, into: float, now: float) -> void:
	var n: Array = rec["n"]
	var length := float(n[4])
	var slide := maxf(0.05, float(n[5]))
	var shut := 0.0
	var col := GREEN
	var led_col := GREEN
	var held_show := -1.0
	match _state if _state != &"" else StringName(rec["state"]):
		&"green":
			col = GREEN
		&"warn":
			col = AMBER if fmod(into * WARN_HZ, 1.0) < 0.55 else OFF
		&"shutting":
			shut = smoothstep(0.0, 1.0, clampf(into / slide, 0.0, 1.0))
			col = RED
		&"red":
			shut = 1.0
			col = RED
		&"chirp":
			shut = 1.0
			col = GREEN if fmod(into * CHIRP_HZ, 1.0) < 0.5 else OFF
		&"opening":
			shut = 1.0 - smoothstep(0.0, 1.0, clampf(into / slide, 0.0, 1.0))
			col = GREEN
		&"held":
			if held_for_badge(rec):
				col = GREEN
			else:
				col = AMBER if fmod(into * HELD_HZ, 1.0) < 0.5 else OFF
				var f := fmod(into, 1.0)
				var push := sin(f / NUDGE_TIME * PI) if f < NUDGE_TIME else 0.0
				held_show = HELD_SHOW + (NUDGE - HELD_SHOW) * push
	led_col = col
	# The head strip follows the lamp, except under the buzzer, where it flickers against it (a shape, not only a hue).
	var strip_col := col
	if (_state if _state != &"" else StringName(rec["state"])) == &"warn":
		strip_col = AMBER if col == OFF else OFF
	var st: StringName = _state if _state != &"" else StringName(rec["state"])
	if st == &"red" and length > 0.0:
		var left := length - into + (float(n[6]) if n.size() > 6 else 0.0)
		led_col = RED if led_on(left) else OFF
	if now < _flash_until:
		led_col = Color(1.0, 0.9, 0.9) if fmod(now * 8.0, 1.0) < 0.5 else RED
	if badge_flash:
		led_col = Color(0.6, 1.0, 0.65)
	if _leaf != null:
		var off := (1.0 - shut) * (LEAF_W + 0.02)
		if held_show >= 0.0:
			off = OPEN_HALF + LEAF_W * 0.5 - held_show
		_leaf.position = Vector3(_pocket * off, 0, 0)
	var energy := LAMP_ENERGY if lit(global_position + Vector3(0, 1.5, 0)) else DARK_ENERGY
	for m in _lamps:
		m.set_shader_parameter("color", col)
		m.set_shader_parameter("energy", energy)
	for m in _strips:
		m.set_shader_parameter("color", strip_col)
		m.set_shader_parameter("energy", energy)
	for m in _leds:
		m.set_shader_parameter("color", led_col)
		m.set_shader_parameter("energy", energy * 0.9)

## Whether a held door is held for the Temp's badge alone (nobody in the doorway): shown as a plain open door.
static func held_for_badge(rec: Dictionary) -> bool:
	var n: Array = rec["n"]
	return n.size() > 7 and float(n[7]) > 0.5

## The reader's LED through the red, `left` seconds before it opens: steady, then blinking faster and faster.
static func led_on(left: float) -> bool:
	if left >= LED_COUNT:
		return true
	var period := lerpf(LED_FAST, LED_SLOW, clampf(left / LED_COUNT, 0.0, 1.0))
	return fmod(left, period) >= period * 0.5

# --- the sounds, from arithmetic (cached; deterministic: no engine randomness) ------------------------------

## Samples scaled so their loudness (kind_view.measure: the RMS of the samples above -50 dBFS) is `loud` dBFS, never
## past PEAK_LIMIT at the peak, then made a 16-bit stream.
static func _wav(a: PackedFloat32Array, loud: float) -> AudioStreamWAV:
	var floor_lin := pow(10.0, -50.0 / 20.0)
	var peak := 0.0
	for v in a:
		peak = maxf(peak, absf(v))
	var sum := 0.0
	var cnt := 0
	if peak > 0.0:
		# The -50 dBFS floor is read after scaling; scale first to the peak limit, measure, then bring it down.
		var k0 := db_to_linear(PEAK_LIMIT) / peak
		for v in a:
			var s := absf(v) * k0
			if s >= floor_lin:
				sum += s * s
				cnt += 1
	var k := 0.0
	if cnt > 0:
		var rms_db := 10.0 * log(sum / cnt) / log(10.0)
		k = (db_to_linear(PEAK_LIMIT) / peak) * db_to_linear(minf(0.0, loud - rms_db))
	var data := PackedByteArray()
	data.resize(a.size() * 2)
	for i in a.size():
		data.encode_s16(i * 2, int(clampf(a[i] * k, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w

## A small fixed noise source (an LCG), so every screen makes the very same samples.
static func _noise(state: Array) -> float:
	state[0] = (int(state[0]) * 1103515245 + 12345) & 0x7fffffff
	return float(int(state[0]) & 0xffff) / 32768.0 - 1.0

static func _cached(key: String, loud: float, maker: Callable) -> AudioStreamWAV:
	if not _cache.has(key):
		_cache[key] = _wav(maker.call(), loud)
	return _cache[key]

## The buzzer: a 60 Hz square through a filter that opens as it goes, with a 240 and 480 Hz edge all through (so small
## speakers carry it from its first moment), rising in level, stopping dead at the end.
static func buzz_stream(seconds: float) -> AudioStreamWAV:
	return _cached("buzz:%.2f" % seconds, BUZZ_LOUD, func() -> PackedFloat32Array:
		var a := PackedFloat32Array()
		a.resize(int(seconds * RATE))
		var lp := 0.0
		var lp2 := 0.0
		for i in a.size():
			var t := float(i) / RATE
			var p := t / seconds
			var sq := 1.0 if fmod(t * 60.0, 1.0) < 0.5 else -1.0
			var saw := fmod(t * 120.0, 1.0) * 2.0 - 1.0
			var k := lerpf(0.15, 0.45, p)
			lp += ((sq * 0.7 + saw * 0.3) - lp) * k
			lp2 += (lp - lp2) * k
			var edge := (sin(TAU * 240.0 * t) * 0.6 + sin(TAU * 480.0 * t) * 0.4) * (1.0 if fmod(t * 60.0, 1.0) < 0.5 else 0.6)
			var env := minf(1.0, t / 0.02) * lerpf(0.55, 1.0, p) * minf(1.0, (seconds - t) / 0.004)
			a[i] = (lp2 * 0.42 + edge * 0.12) * env
		return a)

## The leaf sliding (a low band of rumble) and, at the end, the lock's clunk: a thump and a short metal ring.
static func shut_stream(slide: float) -> AudioStreamWAV:
	return _cached("shut:%.2f" % slide, SHUT_LOUD, func() -> PackedFloat32Array:
		var total := slide + 0.45
		var a := PackedFloat32Array()
		a.resize(int(total * RATE))
		var ns := [77]
		var lp := 0.0
		var bp := 0.0
		for i in a.size():
			var t := float(i) / RATE
			if t < slide:
				var x := _noise(ns)
				lp += (x - lp) * 0.06
				bp += (lp - bp) * 0.3
				var env := sin(clampf(t / slide, 0.0, 1.0) * PI) * 0.8 + 0.2
				a[i] = (lp - bp * 0.5) * env * 0.9 + sin(TAU * 48.0 * t) * env * 0.05
			var c := t - slide
			if c >= 0.0:
				var clunk := sin(TAU * 62.0 * c) * exp(-c * 22.0) * 0.75
				clunk += sin(TAU * 118.0 * c + 0.4) * exp(-c * 30.0) * 0.3
				clunk += (sin(TAU * 1310.0 * c) * 0.5 + sin(TAU * 2270.0 * c) * 0.3) * exp(-c * 18.0) * 0.12
				clunk += _noise(ns) * exp(-c * 160.0) * 0.4
				a[i] += clunk * 0.85
		return a)

## The leaf's rubber edge bumping the holder: a soft low thud.
static func bump_stream() -> AudioStreamWAV:
	return _cached("bump", BUMP_LOUD, func() -> PackedFloat32Array:
		var a := PackedFloat32Array()
		a.resize(int(0.2 * RATE))
		var ns := [919]
		var lp := 0.0
		for i in a.size():
			var t := float(i) / RATE
			lp += (_noise(ns) - lp) * 0.04
			var env := minf(1.0, t / 0.006) * exp(-t * 28.0)
			a[i] = (sin(TAU * 85.0 * t) * 0.7 + sin(TAU * 140.0 * t) * 0.2 + lp * 0.6) * env
		return a)

## Two short high chirps from the reader.
static func chirp_stream() -> AudioStreamWAV:
	return _cached("chirp", CHIRP_LOUD, func() -> PackedFloat32Array:
		var a := PackedFloat32Array()
		a.resize(int(0.42 * RATE))
		for i in a.size():
			var t := float(i) / RATE
			for start: float in [0.0, 0.22]:
				var u := t - start
				if u >= 0.0 and u < 0.11:
					var env := minf(1.0, u / 0.004) * minf(1.0, (0.11 - u) / 0.01)
					a[i] += sin(TAU * lerpf(2200.0, 2600.0, u / 0.11) * u) * env * 0.3
		return a)

## The lock letting go (a sharp clack) and the leaf sliding back.
static func clack_stream(slide: float) -> AudioStreamWAV:
	return _cached("clack:%.2f" % slide, CLACK_LOUD, func() -> PackedFloat32Array:
		var total := slide + 0.1
		var a := PackedFloat32Array()
		a.resize(int(total * RATE))
		var ns := [311]
		var lp := 0.0
		for i in a.size():
			var t := float(i) / RATE
			a[i] = _noise(ns) * exp(-t * 220.0) * 0.3 + sin(TAU * 900.0 * t) * exp(-t * 60.0) * 0.14
			var u := t - 0.05
			if u >= 0.0 and u < slide:
				lp += (_noise(ns) - lp) * 0.05
				a[i] += lp * sin(u / slide * PI) * 0.7
		return a)

## The reader's beep while held: one short, quiet tone.
static func beep_stream() -> AudioStreamWAV:
	return _cached("beep", BEEP_LOUD, func() -> PackedFloat32Array:
		return _tone_samples(1760.0, 0.12))

## The reader taking the Temp's badge: a long two-tone accept beep, carrying down the corridor.
static func badge_stream() -> AudioStreamWAV:
	return _cached("badge", BADGE_LOUD, func() -> PackedFloat32Array:
		var a := _tone_samples(1320.0, 0.14)
		var b := _tone_samples(1980.0, 0.22)
		var out := PackedFloat32Array()
		out.resize(a.size() + int(0.03 * RATE) + b.size())
		for i in a.size():
			out[i] = a[i]
		for i in b.size():
			out[a.size() + int(0.03 * RATE) + i] = b[i]
		return out)

## The reader saying no: two low short tones.
static func denied_stream() -> AudioStreamWAV:
	return _cached("denied", DENIED_LOUD, func() -> PackedFloat32Array:
		var a := _tone_samples(330.0, 0.11, 0.25)
		var out := PackedFloat32Array()
		out.resize(a.size() * 2 + int(0.06 * RATE))
		for i in a.size():
			out[i] = a[i]
			out[a.size() + int(0.06 * RATE) + i] = a[i]
		return out)

static func _tone_samples(hz: float, secs: float, square := 0.0) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(secs * RATE))
	for i in a.size():
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.004) * minf(1.0, (secs - t) / 0.015)
		var s := sin(TAU * hz * t) + 0.2 * sin(TAU * hz * 2.0 * t)
		if square > 0.0:
			s += square * (1.0 if fmod(t * hz, 1.0) < 0.5 else -1.0)
		a[i] = s * env * 0.3
	return a

## How much of the leaf shows in the opening now, metres past the jamb (0 in its pocket, 1.1 shut).
func shows() -> float:
	if _leaf == null:
		return -1.0
	return clampf(OPEN_HALF - (absf(_leaf.position.x) - LEAF_W * 0.5), 0.0, 2.0 * OPEN_HALF)

## For the look script and tests: what this view shows now.
func describe() -> Dictionary:
	return {"state": _state, "shut": 1.0 - absf(_leaf.position.x) / (LEAF_W + 0.02) if _leaf != null else -1.0, "pocket": _pocket,
		"shows": shows(), "raise": raise_w, "flash": badge_flash,
		"strip": _strips[0].get_shader_parameter("color") if not _strips.is_empty() else null,
		"lamp": _lamps[0].get_shader_parameter("color") if not _lamps.is_empty() else null,
		"led": _leds[0].get_shader_parameter("color") if not _leds.is_empty() else null, "played": played.duplicate()}
