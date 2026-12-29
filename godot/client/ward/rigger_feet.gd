# The host moves the Rigger. This post-animation modifier keeps each claw in world space
# while its leg carries weight, then reaches for the next real support.
extends SkeletonModifier3D

const G = preload("res://sim/ward/rigger_graph.gd")

const LEGS := ["L1", "L2", "L3", "L4", "R1", "R2", "R3", "R4"]
# Distances along each terminal bone's local +Y to the weighted mesh tip in rigger_v2.glb.
# glTF exports joint origins but omits the ends of leaf bones.
const TIP_LENGTH := [2.941, 2.899, 3.191, 2.881, 3.012, 2.836, 3.144, 3.238]
# Front claws reach ahead, rear claws brace behind. Diagonal groups trade the load
# with a slight ripple within each group (fractions of a complete stride).
const FAN := [0.76, 0.29, -0.38, -0.83]
const PHASE := [0.0, 0.53, 0.06, 0.59, 0.5, 0.03, 0.56, 0.09]
const STRIDE := 2.45
const SWING := 0.36
const RAY := 8.5
const REACH_K := 0.95
const SETTLE := 0.03

## The Ward's solids (a graph with only its solids built: G.solids_only).
var solids: G = null
## Host time (client/ward/view.gd sets it each frame); the steps are timed by it.
var now := 0.0
## Each leg: [coxa, femur, tibia, tarsus] bone ids.
var chains: Array = []
var lengths: Array = []
## Each leg: the planted foot (world), the step's start, its target, its start time (-1 not stepping).
var planted: Array = []
var step_from: Array = []
var step_to: Array = []
var step_at: Array = []
## Tests: the last foot point each leg was solved to (world), or INF when folded.
var feet: Array = []
var spine := -1
var abdomen := -1
var crawling := false
var load_amount := 0.0
var last_centre := Vector3.INF
var last_time := -1.0
var cycle := -0.001
var step_duration := PackedFloat32Array()
var resting_since := -1.0
## Once planted at rest, the breathing clip must not trigger tiny repeated steps.
var settled := PackedByteArray()
## The loaded leg can swivel a little around its fixed hip-to-claw axis.
## Check room only when taking a hold, never raycast on every idle frame.
var bracing := false
var brace_limit := PackedFloat32Array()
var brace_angle := PackedFloat32Array()

## Tests: the ankle each held leg was solved to (world) this frame.
var ankles: Array = []

func setup(sk: Skeleton3D, solids_: G) -> void:
	solids = solids_
	spine = sk.find_bone("spine")
	abdomen = sk.find_bone("abdomen")
	chains.clear()
	lengths.clear()
	for leg: String in LEGS:
		var ids := PackedInt32Array()
		for part: String in ["coxa", "femur", "tibia", "tarsus"]:
			ids.append(sk.find_bone("leg_%s_%s" % [leg, part]))
		chains.append(ids)
		if ids.has(-1):
			lengths.append([0.0, 0.0])
			continue
		var femur := sk.get_bone_rest(ids[2]).origin.length()
		var tibia := sk.get_bone_rest(ids[3]).origin.length()
		lengths.append([femur, tibia])
	planted.resize(LEGS.size())
	step_from.resize(LEGS.size())
	step_to.resize(LEGS.size())
	step_at.resize(LEGS.size())
	feet.resize(LEGS.size())
	settled.resize(LEGS.size())
	brace_limit.resize(LEGS.size())
	brace_angle.resize(LEGS.size())
	step_duration.resize(LEGS.size())
	ankles.resize(LEGS.size())
	reset()

## Forget every hold (he was drawn somewhere new: out of his lair, or a jump in the host's pose).
func reset() -> void:
	load_amount = 0.0
	brace_limit.fill(INF)
	brace_angle.fill(0.0)
	last_centre = Vector3.INF
	last_time = -1.0
	cycle = -0.001
	resting_since = -1.0
	for i in LEGS.size():
		planted[i] = Vector3.INF
		step_at[i] = -1.0
		feet[i] = Vector3.INF
		settled[i] = 0
		step_duration[i] = 0.0

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or solids == null or chains.is_empty():
		return
	var to_world := sk.global_transform
	var to_skel := to_world.affine_inverse()
	var up := to_world.basis.y.normalized()
	var forward := to_world.basis.z.normalized()
	var centre := to_world.origin
	var dt := now - last_time
	if last_centre != Vector3.INF and (dt < 0.0 or dt > 0.5 or centre.distance_to(last_centre) > 4.0):
		reset()
	var velocity := Vector3.ZERO
	if last_centre != Vector3.INF and dt > 0.0001:
		velocity = (centre - last_centre) / dt
	var speed := velocity.length()
	var previous := cycle
	if speed > 0.08:
		cycle += minf(speed, 9.0) * dt / STRIDE
		resting_since = -1.0
	elif resting_since < 0.0:
		resting_since = now
	last_time = now
	last_centre = centre
	# Ease through a brief gap in snapshots without bobbing the torso upright.
	load_amount = move_toward(load_amount, minf(speed / 2.0, 1.0), clampf(dt, 0.0, 0.1) * 6.0) if crawling else 0.0
	if load_amount > 0.0 and spine >= 0 and abdomen >= 0:
		_transfer_weight(sk, load_amount)
	var side := to_world.basis.x.normalized()
	for i in LEGS.size():
		var ids: PackedInt32Array = chains[i]
		if ids.has(-1):
			continue
		var hip := to_world * sk.get_bone_global_pose(ids[1]).origin
		var lateral := side if i < 4 else -side
		var out := lateral.rotated(up, -float(FAN[i % 4]) * (1.0 if i < 4 else -1.0))
		var lens: Array = lengths[i]
		var tip: float = TIP_LENGTH[i]
		var phase: float = PHASE[i]
		var turn := floorf(cycle - phase) != floorf(previous - phase)
		if speed > 0.08:
			settled[i] = 0
		var settle := settled[i] == 0 and resting_since >= 0.0 and now - resting_since > 0.10 + phase * 0.40
		# Re-evaluate only on a new stride or at rest. A changing nearest face must
		# never drag a planted foot along a wall or snap it across a corner.
		var unplanted: bool = planted[i] == Vector3.INF
		if unplanted or (float(step_at[i]) < 0.0 and (turn or settle)):
			var lead := Vector3.ZERO
			if turn and not settle:
				lead = velocity.normalized() * STRIDE * (0.5 + SWING * 0.5)
			# The front pair explores the eaves. The rest brace on this line
			# until the body rounds the edge, even beside another taut cable.
			var brace := i % 4 != 0 and absf(forward.y) > 0.97
			var hold := find_hold(hip, out, up, forward, lens, tip, lead, brace)
			if settle:
				settled[i] = 1
			if unplanted:
				planted[i] = hold
			elif hold != Vector3.INF and (planted[i] as Vector3).distance_to(hold) > SETTLE:
				step_from[i] = planted[i]
				step_to[i] = hold
				step_at[i] = now
				step_duration[i] = clampf(STRIDE * SWING / maxf(speed, 0.1), 0.10, 0.26)
		var foot: Vector3 = planted[i]
		if float(step_at[i]) >= 0.0:
			var k := clampf((now - float(step_at[i])) / step_duration[i], 0.0, 1.0)
			var span := (step_from[i] as Vector3).distance_to(step_to[i])
			var arc := (up + lateral * 0.45) * minf(span * 0.22, 0.48)
			foot = (step_from[i] as Vector3).lerp(step_to[i], smoothstep(0.0, 1.0, k)) + arc * sin(PI * k)
			if k >= 1.0:
				planted[i] = step_to[i]
				step_at[i] = -1.0
		var ankle := Vector3.INF
		var pole := up
		if foot != Vector3.INF:
			ankle = ankle_at(hip, foot, up, out, lens, tip)
		if ankle == Vector3.INF:
			# Free of the line in the open shaft, curl the claws under the body.
			brace_limit[i] = INF
			brace_angle[i] = 0.0
			planted[i] = Vector3.INF
			step_at[i] = -1.0
			feet[i] = Vector3.INF
			foot = hip + out * 0.65 - up * 1.6
			ankle = ankle_at(hip, foot, up, out, lens, tip)
		else:
			feet[i] = foot
			var target := 0.0
			if bracing and settled[i] != 0 and step_at[i] < 0.0:
				if brace_limit[i] == INF:
					brace_limit[i] = _brace_room(hip, ankle, foot, up, lens, i)
				target = brace_limit[i] * _pressure(now, i)
			else:
				brace_limit[i] = INF
			# Ease out on release even when a snapshot switches directly to crawling.
			brace_angle[i] = move_toward(brace_angle[i], target, 0.24 * clampf(dt, 0.0, 0.1))
			if brace_angle[i] != 0.0:
				var axis := hip.direction_to(foot)
				ankle = hip + (ankle - hip).rotated(axis, brace_angle[i])
				pole = up.rotated(axis, brace_angle[i])
		ankles[i] = ankle
		if ankle != Vector3.INF:
			solve_leg(sk, ids, lens, to_skel * ankle, to_skel.basis * pole, to_skel * foot)

## A short pull, a pause under load and a slow release. The diagonal groups
## trade support as on the climb, with the rear joints following the front.
static func _pressure(clock: float, leg: int) -> float:
	var beat := fposmod(clock - 5.8 * float(PHASE[leg]), 5.8)
	return smoothstep(0.0, 0.65, beat) * (1.0 - smoothstep(1.05, 2.8, beat))

## Rotating the pole and ankle together preserves both bone lengths and the
## knee bend. Leave a leg still if its sweep would cross the wall or a line.
func _brace_room(hip: Vector3, ankle: Vector3, foot: Vector3, up: Vector3, lens: Array, leg: int) -> float:
	var axis := hip.direction_to(foot)
	var angle := 0.065 if leg < 4 else -0.065
	var knee := knee_at(hip, ankle, up, lens)
	for fraction: float in [0.5, 1.0]:
		var a := hip + (ankle - hip).rotated(axis, angle * fraction)
		var k := hip + (knee - hip).rotated(axis, angle * fraction)
		if not _clear(hip, k) or not _clear(k, a) or not _clear(a, foot):
			return 0.0
	return angle

## Lean the shoulders into the pull as the front claw lands. The abdomen
## follows late. SkeletonModifier3D restores the underlying clip after drawing.
## Only the climb uses this pose: the reaching wrist stays on the host's arm.
func _transfer_weight(sk: Skeleton3D, amount: float) -> void:
	var beat := TAU * (cycle - SWING)
	var lean := sin(beat) * 0.068 * amount
	var pull := cos(beat * 2.0) * 0.032 * amount
	var pitch := Quaternion(Vector3.RIGHT, (0.16 * amount) + pull)
	var twist := Quaternion(Vector3.BACK, lean)
	sk.set_bone_pose_rotation(spine, twist * pitch * sk.get_bone_pose_rotation(spine))
	var lag := Quaternion(Vector3.BACK, -0.045 * sin(beat - 0.85) * amount)
	sk.set_bone_pose_rotation(abdomen, lag * sk.get_bone_pose_rotation(abdomen))

## Pick a claw contact on the first accessible face. The diagonal legs reach
## past one another along a cable, while on a broad face they fan out.
func find_hold(hip: Vector3, out: Vector3, up: Vector3, forward: Vector3, lens: Array, tip: float, lead: Vector3, brace: bool) -> Vector3:
	var limb := (float(lens[0]) + float(lens[1])) * REACH_K
	var stance := hip + out * 2.65 - up * G.STAND
	var next_hip := hip + lead.normalized() * STRIDE
	var aims: Array[Vector3] = [stance + lead, hip + forward * 0.5 - up * 1.8, hip]
	for aim: Vector3 in aims:
		var best := Vector3.INF
		var best_d := INF
		for k in solids.ob_o.size():
			if (hip - solids.ob_o[k]).length() - solids.ob_r[k] > limb + tip:
				continue
			var p := nearest_on(k, aim)
			var way := p - hip
			if way.length() < 1e-3:
				continue
			var first := ray_hold(hip, way.normalized())
			if first != Vector3.INF and hip.distance_to(first) < way.length() - 0.05:
				p = first
			# He must be able to keep the new grip until this leg lifts again.
			# A tempting far edge can otherwise force a one-frame fold mid-pull.
			if next_hip.distance_to(p) > limb + tip - 0.01:
				continue
			var ankle := ankle_at(hip, p, up, out, lens, tip)
			if ankle == Vector3.INF:
				continue
			var knee := knee_at(hip, ankle, up, lens)
			if not _clear(hip, knee) or not _clear(knee, ankle) or not _clear(ankle, p):
				continue
			var d := p.distance_to(aim)
			if brace and solids.ob_what[k][0] == "line":
				var contact := last_centre - up * G.STAND
				if absf(solids.box_distance(k, contact)) < 0.12 and absf(solids.box_distance(k, p)) < 0.01:
					return p
			if d < best_d - 1e-6:
				best_d = d
				best = p
		if best != Vector3.INF:
			return best
	return Vector3.INF

## The ankle lies on two spheres, one about the claw and one about the hip.
## Choose the outward side of their intersection so the long lower leg hooks
## back onto a rope instead of spearing through it. Keep the upper knee bent.
static func ankle_at(hip: Vector3, foot: Vector3, up: Vector3, out: Vector3, lens: Array, tip: float) -> Vector3:
	var span := foot - hip
	var d := span.length()
	var a := float(lens[0])
	var b := float(lens[1])
	var low := maxf(absf(a - b) + 0.30, absf(d - tip) + 0.01)
	var high := minf((a + b) * REACH_K, d + tip - 0.01)
	if low > high or d < 0.001:
		return Vector3.INF
	var reach := clampf((a + b) * 0.76, low, high)
	var axis := span / d
	var along := (reach * reach + d * d - tip * tip) / (2.0 * d)
	var bend := (out + up * 0.65).slide(axis)
	if bend.length_squared() < 0.0001:
		bend = up.slide(axis)
	return hip + axis * along + bend.normalized() * sqrt(maxf(0.0, reach * reach - along * along))

## Where solve_leg puts the knee for a hip, an ankle and a pole (world; the same two-bone sum).
static func knee_at(hip: Vector3, ankle: Vector3, pole: Vector3, lens: Array) -> Vector3:
	var a := float(lens[0])
	var b := float(lens[1])
	var reach := ankle - hip
	var d := clampf(reach.length(), absf(a - b) + 1e-3, a + b - 1e-3)
	var axis := reach.normalized()
	var bend := pole - axis * pole.dot(axis)
	if bend.length() < 1e-4:
		bend = axis.cross(Vector3.RIGHT)
	bend = bend.normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	return hip + axis * along + bend * sqrt(maxf(0.0, a * a - along * along))

## Whether the straight way from a to b meets no solid before b (a leg drawn along it passes through nothing).
func _clear(a: Vector3, b: Vector3) -> bool:
	var way := b - a
	if way.length() < 0.06:
		return true
	var first := ray_hold(a, way.normalized())
	return first == Vector3.INF or a.distance_to(first) >= way.length() - 0.05

## The point of solid k nearest `p` (on its surface: a point inside is taken to the nearest face).
func nearest_on(k: int, p: Vector3) -> Vector3:
	var d := p - solids.ob_o[k]
	var h := solids.ob_h[k]
	var l := Vector3(solids.ob_x[k].dot(d), solids.ob_y[k].dot(d), solids.ob_z[k].dot(d))
	var inside := absf(l.x) <= h.x and absf(l.y) <= h.y and absf(l.z) <= h.z
	l = l.clamp(-h, h)
	if inside:
		var axis := 0
		var room := h.x - absf(l.x)
		for a: int in [1, 2]:
			if h[a] - absf(l[a]) < room:
				room = h[a] - absf(l[a])
				axis = a
		l[axis] = h[axis] * (1.0 if l[axis] >= 0.0 else -1.0)
	return solids.ob_o[k] + solids.ob_x[k] * l.x + solids.ob_y[k] * l.y + solids.ob_z[k] * l.z

## The nearest point a ray from `from` along `dir` meets a solid within RAY metres, or INF.
func ray_hold(from: Vector3, dir: Vector3) -> Vector3:
	var best := RAY
	for k in solids.ob_o.size():
		var d := from - solids.ob_o[k]
		if d.length() - solids.ob_r[k] > RAY:
			continue
		var o := Vector3(solids.ob_x[k].dot(d), solids.ob_y[k].dot(d), solids.ob_z[k].dot(d))
		var v := Vector3(solids.ob_x[k].dot(dir), solids.ob_y[k].dot(dir), solids.ob_z[k].dot(dir))
		var h := solids.ob_h[k]
		var low := 0.0
		var high := best
		var hit := true
		for axis in 3:
			if absf(v[axis]) < 1e-9:
				if absf(o[axis]) > h[axis]:
					hit = false
					break
				continue
			var t1 := (-h[axis] - o[axis]) / v[axis]
			var t2 := (h[axis] - o[axis]) / v[axis]
			low = maxf(low, minf(t1, t2))
			high = minf(high, maxf(t1, t2))
			if low > high:
				hit = false
				break
		if hit and low > 1e-4 and low < best:
			best = low
	return from + dir * best if best < RAY else Vector3.INF

## Two-bone IK in skeleton space: the femur and tibia put the tibia's end (the ankle) at `ankle` (or as near as their
## lengths allow), the knee bending towards `pole`; the tarsus then points at `foot`.
static func solve_leg(sk: Skeleton3D, ids: PackedInt32Array, lens: Array, ankle: Vector3, pole: Vector3, foot: Vector3) -> void:
	var a := float(lens[0])
	var b := float(lens[1])
	if a <= 0.0 or b <= 0.0:
		return
	var hip := sk.get_bone_global_pose(ids[1]).origin
	var reach := ankle - hip
	var d := clampf(reach.length(), absf(a - b) + 1e-3, a + b - 1e-3)
	var axis := reach.normalized()
	var knee := knee_at(hip, ankle, pole, lens)
	var end := hip + axis * d
	_aim(sk, ids[1], ids[2], knee - hip)
	_aim(sk, ids[2], ids[3], end - knee)
	var tarsus := sk.get_bone_global_pose(ids[3])
	var down := foot - tarsus.origin
	if down.length() > 1e-4:
		var parent := sk.get_bone_global_pose(sk.get_bone_parent(ids[3]))
		var cur := tarsus.basis.y.normalized()
		var turn := Quaternion(cur, down.normalized())
		sk.set_bone_pose_rotation(ids[3], Quaternion((parent.basis.inverse() * Basis(turn) * tarsus.basis).orthonormalized()))

## Turns `bone` so that its child's head lies along `dir` (skeleton space), as client/crew_view.gd RaiseArm does.
static func _aim(sk: Skeleton3D, bone: int, child: int, dir: Vector3) -> void:
	if dir.length() < 1e-5:
		return
	var pg := sk.get_bone_global_pose(sk.get_bone_parent(bone))
	var g := pg * Transform3D(Basis(sk.get_bone_pose_rotation(bone)), sk.get_bone_pose_position(bone))
	var cur := (g.basis * sk.get_bone_pose_position(child)).normalized()
	var turn := Quaternion(cur, dir.normalized())
	sk.set_bone_pose_rotation(bone, Quaternion((pg.basis.inverse() * Basis(turn) * g.basis).orthonormalized()))
