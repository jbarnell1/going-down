# How one of the Reactor's four goes from one clip to the next (client/station_crew_view.gd): the host says only what a body
# does from one tick to the next, and where it is; how it gets there is drawn here, on the skeleton, over the clip.
#
# Up from the floor (`rise`): both palms stay on the floor where they are and the body goes past them, one knee is drawn in
# and that foot set down under the body, it pushes the hips up, the other foot comes forward into the clip's own first
# step. A palm or a foot that bears weight stays where it is in the world while the body moves at the host's pace, so each
# is placed by two-bone reach and not by a cross-fade of the two clips (that would slide all four, and have the legs go
# through the floor). Every other change (`blend`) is a cross-fade, and lying to crawling, which is a turn from the back
# onto the front with the head the other way, goes round along the floor.
#
# It is a skeleton modifier, last on the skeleton: what the clip put there is untouched under it, it reaches with the limbs
# as thin as they are drawn, and with nothing to do it is off. Nothing here moves the figure from the host's place.
extends SkeletonModifier3D

## How long the way up takes. The host cannot let one catch sooner than 0.40 s after it stands, and the picture runs 0.1 s
## behind the host: by 0.30 s into it the head is over a metre high (tests/test_crew_rise.gd).
const RISE := 0.76
const TURN := 1.4       # from the back onto the front
const FADE := 0.35       # between two clips on its feet
const DROP := 0.5        # from its feet to the floor
const HURRY := 1.3       # how much faster it may go when it was seen late
const JUMP := 6.0        # metres a second that no body goes
## The first foot: from the floor to under the body, and when it lifts again; the second goes straight into the clip.
const TALL := 0.42       # the hips and the trunk have their height
const STEP_BY := 0.32
const PUSH_TO := 0.44
const STRIDE_BY := 0.74
const SECOND := Vector2(0.03, 0.44)
const STEP_AT := -0.06    # metres before the hips the first foot's toes come down
const TOES := 0.02
const LIFT := 0.07
const HAND_TO := 0.27
const HAND_BACK := 0.32
const PALM := 0.09       # the wrist over a palm that lies on the floor
const KNEE := 0.07       # a knee or an elbow no lower than this
const SIDE := 0.11       # the trunk's joints no lower than this on its side
const FULL := 0.985      # of a limb's length: beyond it a hand or a foot lets go

const LIMBS := {
	"lead": ["RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"], "trail": ["LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase"],
	"left": ["LeftArm", "LeftForeArm", "LeftHand"], "right": ["RightArm", "RightForeArm", "RightHand"]}
const LOW: Array[String] = ["Hips", "Head", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand",
	"LeftLeg", "RightLeg", "LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"]

var kind := ""                    # "", "rise" or "blend"
var u := 0.0                      # seconds into it
var length := 0.0
var _late := 0.0                  # how far behind the host it began
var _rolls := false
var _swung := INF
var _rolled := INF
var _from: Array[Quaternion] = [] # the pose it began in, bone by bone
var _from_hip := Vector3.ZERO
var _place0 := Transform3D()      # where the skeleton stood then
var _place := Transform3D()       # and now
var _from_g: Array[Transform3D] = []
var _out: Array[Quaternion] = []  # the pose drawn last
var _out_hip := Vector3.ZERO
var _under: Array[Quaternion] = [] # a clip left during the way up, fading
var _under_hip := Vector3.ZERO
var _under_u := FADE
var _base: Array[Quaternion] = []  # the clip under the way up, as drawn last
var _base_hip := Vector3.ZERO
var arm := {}                     # the right forearm and hand as drawn last, on the skeleton (station_crew_view.gd's glint)
var _vel := Vector3.ZERO
var _limb := {}
var _low := PackedInt32Array()
var _aside := {}
var _let_go := {}                 # limb -> when it left the floor
var _held := {}                   # limb -> where in the world it is held

func _ready() -> void:
	_find()

func _find() -> void:
	var sk := get_skeleton()
	if sk == null or not _limb.is_empty():
		return
	for k: String in LIMBS:
		var ids := PackedInt32Array()
		for b: String in LIMBS[k]:
			ids.append(sk.find_bone(b))
		_limb[k] = ids
	for b: String in LOW:
		_low.append(sk.find_bone(b))

func busy() -> bool:
	return kind != ""

func stop() -> void:
	kind = ""
	active = false

## Begins the way from the pose drawn now (the clip on the skeleton, or what this drew last) to the clip put there next.
## `late`: how many seconds ago the host began it, as far as is known.
func begin(what: String, seconds: float, late := 0.0, rolls := false) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_find()
	if kind == "rise" and what == "blend" and not rolls and seconds < DROP:
		# On its way up and the clip under it changes (it lost who it was after, or found them): the way up goes on.
		_under = _base.duplicate()
		_under_hip = _base_hip
		_under_u = 0.0
		return
	if kind != "" and _out.size() == sk.get_bone_count():
		_from = _out.duplicate()
		_from_hip = _out_hip
	else:
		_from = _pose(sk)
		_from_hip = sk.get_bone_pose_position(0)
	kind = what
	length = seconds
	_late = late
	_rolls = rolls
	_swung = INF
	_rolled = INF
	u = 0.0
	_under_u = FADE
	_place0 = sk.global_transform
	_place = _place0
	_vel = Vector3.ZERO
	_from_g.clear()
	_let_go.clear()
	_held.clear()
	_aside.clear()
	_out.clear()
	arm.clear()
	active = true

## One frame on, with the figure put where the host has it.
func step(dt: float) -> void:
	var sk := get_skeleton()
	if kind == "" or sk == null:
		return
	var by := dt
	if _late > 0.0:
		by = minf(dt * HURRY, dt + _late)
		_late -= by - dt
	u += by
	_under_u += dt
	var was := _place
	_place = sk.global_transform
	var gone := _place.origin - was.origin
	if gone.length() > JUMP * dt and dt > 0.0:
		# Messages were lost and the host has it further on: what holds the floor goes along with it.
		var over := gone - _vel * dt
		_place0.origin += over
		for b in _from_g.size():
			_from_g[b].origin += over
		if _held.has("lead"):
			_held["lead"] += over
	elif dt > 0.0:
		var v := gone / dt
		v.y = 0.0
		_vel = v if _vel == Vector3.ZERO else _vel.lerp(v, minf(1.0, dt * 12.0))
	if u >= length:
		stop()

static func _pose(sk: Skeleton3D) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for b in sk.get_bone_count():
		out.append(sk.get_bone_pose_rotation(b))
	return out

static func _put(sk: Skeleton3D, rots: Array[Quaternion], hip: Vector3) -> void:
	for b in rots.size():
		sk.set_bone_pose_rotation(b, rots[b])
	sk.set_bone_pose_position(0, hip)

## Even most of the way, soft at both ends: a step has a top speed not far over its mean.
static func stride(from: float, to: float, x: float) -> float:
	var k := clampf((x - from) / maxf(1e-4, to - from), 0.0, 1.0)
	return 0.6 * k + 0.4 * k * k * (3.0 - 2.0 * k)

func _process_modification() -> void:
	var sk := get_skeleton()
	if kind == "" or sk == null or _from.size() != sk.get_bone_count():
		return
	var to := _pose(sk)
	var to_hip := sk.get_bone_pose_position(0)
	if _under_u < FADE and _under.size() == to.size():
		var k := smoothstep(0.0, FADE, _under_u)
		for b in to.size():
			to[b] = _under[b].slerp(to[b], k)
		to_hip = _under_hip.lerp(to_hip, k)
		_put(sk, to, to_hip)
	_base = to
	_base_hip = to_hip
	var goal := {}
	for k: String in _limb:
		goal[k] = sk.get_bone_global_pose((_limb[k] as PackedInt32Array)[2])
	var low_to := _lowest(sk)
	# Where it began, in the world, as thin as it is drawn; the figure may have turned since.
	_put(sk, _from, _from_hip)
	if _from_g.is_empty():
		for b in sk.get_bone_count():
			_from_g.append(_place0 * sk.get_bone_global_pose(b))
	var low_from := _lowest(sk)
	var turned := (_place.basis.inverse() * _place0.basis).orthonormalized()
	var hip0 := Quaternion(turned) * _from[0]
	var at0 := turned * _from_hip
	if kind == "rise":
		_rise(sk, to, to_hip, hip0, at0, goal)
	else:
		_blend(sk, to, to_hip, hip0, at0, low_from, low_to)
	_out = _pose(sk)
	_out_hip = sk.get_bone_pose_position(0)
	for b: String in ["RightForeArm", "RightHand"]:
		arm[b] = sk.get_bone_global_pose(sk.find_bone(b))

func _lowest(sk: Skeleton3D) -> float:
	var y := INF
	for b in _low:
		y = minf(y, sk.get_bone_global_pose(b).origin.y)
	return y

func _keep_over(sk: Skeleton3D, floor_y: float) -> void:
	var under := floor_y - _lowest(sk)
	if under > 0.0:
		sk.set_bone_pose_position(0, sk.get_bone_pose_position(0) + Vector3(0, under, 0))

# --- a cross-fade ---------------------------------------------------------------------------------------------------

func _blend(sk: Skeleton3D, to: Array[Quaternion], to_hip: Vector3, hip0: Quaternion, at0: Vector3, low_from: float, low_to: float) -> void:
	var w := smoothstep(0.0, length, u)
	var rots: Array[Quaternion] = []
	for b in to.size():
		rots.append(_from[b].slerp(to[b], w))
	rots[0] = _along_floor(hip0, to[0], w) if _rolls else hip0.slerp(to[0], w)
	_put(sk, rots, at0.lerp(to_hip, w))
	var floor_y := lerpf(low_from, low_to, w)
	if not _rolls:
		_keep_over(sk, floor_y)
		return
	# On its side for a moment: the trunk lies on the floor, and an arm or a leg that would be in it lies along it.
	var under := 0.0
	for name: String in ["Hips", "Head", "LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg"]:
		under = maxf(under, SIDE - sk.get_bone_global_pose(sk.find_bone(name)).origin.y)
	sk.set_bone_pose_position(0, sk.get_bone_pose_position(0) + Vector3(0, under, 0))
	for k: String in _limb:
		var ids: PackedInt32Array = _limb[k]
		var end := sk.get_bone_global_pose(ids[2])
		var last := sk.get_bone_global_pose(ids[ids.size() - 1]).origin.y
		var low := minf(end.origin.y, last)
		if low < floor_y or sk.get_bone_global_pose(ids[1]).origin.y < KNEE:
			_reach(sk, ids, end.origin + Vector3(0, maxf(0.0, floor_y - low), 0), ids.size() > 3)
			_turn(sk, ids[2], end.basis.get_rotation_quaternion())

## From one lying pose to another: the body's length swings round over the floor while it rolls about it. The clip it goes to
## moves meanwhile, so the way round is picked once.
func _along_floor(a: Quaternion, b: Quaternion, w: float) -> Quaternion:
	var ha := a * Vector3.UP   # the hips' bone points up the back
	var hb := b * Vector3.UP
	var turn := _near(wrapf(atan2(hb.x, hb.z) - atan2(ha.x, ha.z), -PI, PI), _swung)
	var back := Quaternion(Vector3.UP, -turn)
	var left := (back * b * a.inverse()).normalized()
	var roll := _near(wrapf(2.0 * atan2(Vector3(left.x, left.y, left.z).dot(ha), left.w), -PI, PI), _rolled)
	_swung = turn
	_rolled = roll
	var rest := (left * Quaternion(ha, roll).inverse()).normalized()
	return Quaternion(Vector3.UP, turn * w) * Quaternion.IDENTITY.slerp(rest if rest.w >= 0.0 else -rest, w) * Quaternion(ha, roll * w) * a

static func _near(angle: float, was: float) -> float:
	return angle if was == INF else angle + TAU * roundf((was - angle) / TAU)

# --- the way up -----------------------------------------------------------------------------------------------------

func _rise(sk: Skeleton3D, to: Array[Quaternion], to_hip: Vector3, hip0: Quaternion, at0: Vector3, goal: Dictionary) -> void:
	var tall := smoothstep(0.0, TALL, u)
	var rots: Array[Quaternion] = []
	var limb_w := smoothstep(0.05, 0.5, u)
	for b in to.size():
		rots.append(_from[b].slerp(to[b], limb_w))
	var trunk := smoothstep(0.08, TALL, u)
	for name: String in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
		var b := sk.find_bone(name)
		rots[b] = _from[b].slerp(to[b], trunk)
	rots[0] = hip0.slerp(to[0], trunk)
	_put(sk, rots, Vector3(lerpf(at0.x, to_hip.x, tall), lerpf(at0.y, to_hip.y, tall), lerpf(at0.z, to_hip.z, tall)))
	_lead(sk, u, to, goal["lead"])
	_trail(sk, u, to, goal["trail"])
	for k: String in ["left", "right"]:
		_hand(sk, k, u, goal[k])

func _model(world: Vector3) -> Vector3:
	return _place.affine_inverse() * world

## The first foot: in under the body, down flat, up on its toes as the body goes over it, off into the clip.
func _lead(sk: Skeleton3D, x: float, to: Array[Quaternion], goal: Transform3D) -> void:
	var ids: PackedInt32Array = _limb["lead"]
	var hip := sk.get_bone_global_pose(ids[0]).origin
	var flat := sk.get_bone_global_rest(ids[2]).basis.get_rotation_quaternion()
	var sole := sk.get_bone_global_rest(ids[2]).origin - sk.get_bone_global_rest(ids[3]).origin
	var start := _model(_from_g[ids[2]].origin)
	var away: float = _let_go.get("lead", PUSH_TO)
	if x < STEP_BY and not _held.has("lead"):
		var ahead := _place.basis.inverse() * (_vel * (STEP_BY - x))
		var toes := Vector3(goal.origin.x * 0.5 + hip.x * 0.5, TOES, STEP_AT) + ahead
		var in_k := stride(0.0, STEP_BY, x)
		var at := start.lerp(toes + sole, in_k) + Vector3(0, LIFT * sin(PI * in_k), 0)
		_reach(sk, ids, at, true)
		_ankle(sk, ids, to, in_k)
		_turn(sk, ids[2], sk.get_bone_global_pose(ids[2]).basis.get_rotation_quaternion().slerp(flat, smoothstep(0.0, 1.0, in_k)))
		return
	if not _held.has("lead"):
		_held["lead"] = _place * Vector3(goal.origin.x * 0.5 + hip.x * 0.5, TOES, STEP_AT)
	var held := _model(_held["lead"])
	var tip := _tip(sk, ids, hip, held, sole)
	if tip > 1.0 and x < away:
		away = x
		_let_go["lead"] = x
	var up := Quaternion(Vector3.RIGHT, minf(tip, 1.0))
	var k := stride(away, STRIDE_BY, x)
	var at := (held + up * sole).lerp(goal.origin, k) + Vector3(0, LIFT * sin(PI * k), 0)
	_reach(sk, ids, at, true)
	var goal_rot := goal.basis.get_rotation_quaternion()
	_turn(sk, ids[2], (up * flat).slerp(goal_rot, k))
	var toe_flat := sk.get_bone_global_rest(ids[3]).basis.get_rotation_quaternion()
	var toe_goal := goal_rot * to[ids[3]]
	_turn(sk, ids[3], toe_flat.slerp(toe_goal, k))

## A foot in the air goes with its shin.
func _ankle(sk: Skeleton3D, ids: PackedInt32Array, to: Array[Quaternion], k: float) -> void:
	for b: int in [ids[2], ids[3]]:
		sk.set_bone_pose_rotation(b, _from[b].slerp(to[b], k))

## How far (radians) a foot must tip up on its toes at `held` for the leg to reach it; over 1: it cannot.
func _tip(sk: Skeleton3D, ids: PackedInt32Array, hip: Vector3, held: Vector3, sole: Vector3) -> float:
	var leg := _len(sk, ids) * FULL
	for i in 21:
		var a := i * 0.05
		if (held + Quaternion(Vector3.RIGHT, a) * sole).distance_to(hip) <= leg:
			return a
	return 1.01

## The second foot trails with the body and comes through into the step the clip is taking.
func _trail(sk: Skeleton3D, x: float, to: Array[Quaternion], goal: Transform3D) -> void:
	var ids: PackedInt32Array = _limb["trail"]
	var start := _model(_from_g[ids[2]].origin)
	var k := stride(SECOND.x, SECOND.y, x)
	_reach(sk, ids, start.lerp(goal.origin, k) + Vector3(0, LIFT * sin(PI * k), 0), true)
	_ankle(sk, ids, to, k)

## A palm lies where it lay until the body is past it or the arm is at its end, then the arm swings into the clip.
func _hand(sk: Skeleton3D, which: String, x: float, goal: Transform3D) -> void:
	var ids: PackedInt32Array = _limb[which]
	var g := _from_g[ids[2]]
	var down := g.origin
	down.y = lerpf(g.origin.y, minf(g.origin.y, _place.origin.y + PALM), smoothstep(0.0, 0.07, x))
	var held := _model(down)
	var shoulder := sk.get_bone_global_pose(ids[0]).origin
	if not _let_go.has(which) and (x >= HAND_TO or held.distance_to(shoulder) > _len(sk, ids) * FULL):
		_let_go[which] = x
		_held[which] = held   # (from here on beside the body)
	var rot := Quaternion((_place.basis.inverse() * g.basis).orthonormalized())
	if not _let_go.has(which):
		_reach(sk, ids, held, false)
		_turn(sk, ids[2], rot)
		return
	var k := smoothstep(0.0, HAND_BACK, x - float(_let_go[which]))
	_reach(sk, ids, (_held[which] as Vector3).lerp(goal.origin, k), false)
	_turn(sk, ids[2], rot.slerp(goal.basis.get_rotation_quaternion(), k))

# --- reach ----------------------------------------------------------------------------------------------------------

func _len(sk: Skeleton3D, ids: PackedInt32Array) -> float:
	var a := sk.get_bone_global_pose(ids[0]).origin
	var m := sk.get_bone_global_pose(ids[1]).origin
	return a.distance_to(m) + m.distance_to(sk.get_bone_global_pose(ids[2]).origin)

## Turns a bone, with what hangs on it, by `by` (the skeleton's space).
static func _swing(sk: Skeleton3D, bone: int, by: Quaternion) -> void:
	_turn(sk, bone, by * sk.get_bone_global_pose(bone).basis.get_rotation_quaternion())

static func _turn(sk: Skeleton3D, bone: int, to: Quaternion) -> void:
	var p := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, (p.inverse() * to).normalized())

## The limb's end at `at` (or as near as it is long), bent the way it is bent now. Three rounds: the trunk is drawn thinner
## across, so a turned bone does not keep its length exactly.
func _reach(sk: Skeleton3D, ids: PackedInt32Array, at: Vector3, leg: bool) -> void:
	for pass_no in 3:
		var a := sk.get_bone_global_pose(ids[0]).origin
		var m := sk.get_bone_global_pose(ids[1]).origin
		var e := sk.get_bone_global_pose(ids[2]).origin
		var la := a.distance_to(m)
		var lb := m.distance_to(e)
		var d := clampf(at.distance_to(a), absf(la - lb) + 0.02, (la + lb) * 0.995)
		var n := (a - m).cross(e - m)
		var side := n.normalized() if n.length() > 0.01 * la * lb else sk.get_bone_global_pose(ids[1]).basis.x.normalized() * (1.0 if leg else -1.0)
		var now := (a - m).angle_to(e - m)
		var want := acos(clampf((la * la + lb * lb - d * d) / (2.0 * la * lb), -1.0, 1.0))
		_swing(sk, ids[1], Quaternion(side, want - now))
		e = sk.get_bone_global_pose(ids[2]).origin
		if e.distance_to(a) > 0.01 and at.distance_to(a) > 0.01:
			_swing(sk, ids[0], Quaternion((e - a).normalized(), (at - a).normalized()))
	_clear(sk, ids)

## A knee or an elbow that would be in the floor goes out sideways, the hand or foot staying where it is: to the side it comes
## up on first, and to that side for as long as it needs to.
func _clear(sk: Skeleton3D, ids: PackedInt32Array) -> void:
	var a := sk.get_bone_global_pose(ids[0]).origin
	var m := sk.get_bone_global_pose(ids[1]).origin
	var e := sk.get_bone_global_pose(ids[2]).origin
	if m.y >= KNEE or a.y < KNEE:
		_aside.erase(ids[1])
		return
	var axis := (e - a).normalized()
	var out := (m - a) - axis * (m - a).dot(axis)
	if not _aside.has(ids[1]):
		_aside[ids[1]] = 1.0 if axis.cross(out).y >= 0.0 else -1.0
	var dir: float = _aside[ids[1]]
	var rot := sk.get_bone_global_pose(ids[2]).basis.get_rotation_quaternion()
	# The height goes round as a wave: where it comes to KNEE.
	var top := Vector2(out.y, axis.cross(out).y * dir)
	var need := KNEE - (m.y - out.y)
	if top.length() < need or top.length() < 1e-4:
		return
	var by := fposmod(top.angle() - acos(clampf(need / top.length(), -1.0, 1.0)), TAU)
	_swing(sk, ids[0], Quaternion(axis, dir * by))
	_turn(sk, ids[2], rot)
