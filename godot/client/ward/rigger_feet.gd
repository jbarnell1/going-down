# RR1 stage 2: the crawling Rigger's feet on the surfaces he crawls (client only; the host's rules never read this).
# A modifier on his skeleton (assets/ward/rigger_v2.glb), after his clip each frame: for each of his eight legs, a hold
# is found on a real solid of the Ward under the hip (a ray from the hip towards the surface his back is away from,
# splayed outward, against the same boxes his surface graph is built from: sim/ward/rigger_graph.gd), and the leg is
# solved to it by two-bone IK (the knee bending away from the surface, the lower leg pointing down at the hold). A
# planted foot stays where it is until the hold under the hip is more than STEP from it; then it steps there, lifted
# in an arc, the two sets of four legs (L1 R2 L3 R4 and the others) taking turns, so he walks over a roof, across a
# wall and under a walkway rather than floating. RW1: holds are chosen from the solids within the leg's reach (find_hold);
# a leg with none folds in under him.
extends SkeletonModifier3D

const G = preload("res://sim/ward/rigger_graph.gd")

const LEGS := ["L1", "L2", "L3", "L4", "R1", "R2", "R3", "R4"]
const SET_A := ["L1", "R2", "L3", "R4"]
## How far a hold may be (metres along the ray), how far the hold under the hip may drift before the foot steps, how
## long a step takes and how high it lifts, how long each set has its turn.
const RAY := 6.5
const STEP := 1.1
const STEP_TIME := 0.25
const LIFT := 0.35
const TURN := 0.3
## The lower leg (tarsus) above its hold, along the surface's normal.
const TARSUS := 0.9
## RW1: the share of a leg's length (femur and tibia) its ankle may be from the hip, so a leg never draws straight as a
## stick; where each leg aims for a hold (out from its hip, and down towards the surface he holds); the knee's lean
## outward as well as up (a spider's arch); a leg with no hold in reach folds in that far out and down from its hip.
const REACH_K := 0.95
const AIM_OUT := 1.6
const AIM_DOWN := 2.4
const KNEE_OUT := 0.6
const TUCK_OUT := 0.7
const TUCK_DOWN := 0.2
## A planted foot more than this from its hold while the hold keeps still (he hangs, searches or waits) steps onto it,
## so every screen's feet settle on the same holds whatever steps came before.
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
## Tests: the last foot point each leg was solved to (world), or INF when it kept its clip.
var feet: Array = []
## RW1: each leg's hold this frame (INF: none in reach, the leg folded) and last frame's (whether it keeps still).
var holds: Array = []
var last_hold: Array = []
## Tests: the ankle each held leg was solved to (world) this frame.
var ankles: Array = []

func setup(sk: Skeleton3D, solids_: G) -> void:
	solids = solids_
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
	holds.resize(LEGS.size())
	last_hold.resize(LEGS.size())
	ankles.resize(LEGS.size())
	reset()

## Forget every hold (he was drawn somewhere new: out of his lair, or a jump in the host's pose).
func reset() -> void:
	for i in LEGS.size():
		planted[i] = Vector3.INF
		step_at[i] = -1.0
		feet[i] = Vector3.INF
		holds[i] = Vector3.INF
		last_hold[i] = Vector3.INF

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or solids == null or chains.is_empty():
		return
	var to_world := sk.global_transform
	var to_skel := to_world.affine_inverse()
	var up := to_world.basis.y.normalized()
	var forward := to_world.basis.z.normalized()
	var centre := to_world.origin
	for i in LEGS.size():
		var ids: PackedInt32Array = chains[i]
		if ids.has(-1):
			continue
		var hip := to_world * sk.get_bone_global_pose(ids[1]).origin
		var out := hip - centre
		out -= up * out.dot(up)
		out = out.normalized() if out.length() > 1e-4 else Vector3.ZERO
		var hold := find_hold(hip, out, up, forward, lengths[i])
		holds[i] = hold
		if hold == Vector3.INF:
			# RW1: nothing within the leg's reach (hanging in the open from a line): the leg folds in under him, the knee
			# high and the foot tucked by the body, rather than keeping the clip's pose stuck out into the air.
			feet[i] = Vector3.INF
			planted[i] = Vector3.INF
			var tuck := hip + out * TUCK_OUT - up * TUCK_DOWN
			solve_leg(sk, ids, lengths[i], to_skel * (tuck + up * TARSUS), to_skel.basis * (up + out * KNEE_OUT).normalized(), to_skel * tuck)
			continue
		var foot := _stepped(i, hold, up)
		feet[i] = foot
		var way := ankle_way(hip, foot, up, lengths[i])
		var ankle := foot + (way if way != Vector3.INF else up) * TARSUS
		ankles[i] = ankle
		solve_leg(sk, ids, lengths[i], to_skel * ankle, to_skel.basis * (up + out * KNEE_OUT).normalized(), to_skel * foot)

## RW1: the hold for a leg whose hip is at `hip` (world), `out` the way from his body to the hip (across his back), on
## the geometry that is really there (the solids: houses, roofs, decks, walkways, his lines, the lift's posts). Each
## solid offers the point of it nearest the spot the leg aims for (out from the hip and down at the surface his legs
## hold, as a spider's legs splay), or nearest the hip itself; a point counts only when an ankle TARSUS from it (ankle_way) is
## within REACH_K of the leg's length, so the knee always bends, and when nothing solid lies between the hip and it
## (the first solid on that way is taken instead: a post in front of a wall is gripped, not passed through). The
## nearest to the aim wins. Only the pose decides it, so every screen with the same pose finds the same holds.
func find_hold(hip: Vector3, out: Vector3, up: Vector3, forward: Vector3, lens: Array) -> Vector3:
	var limb := (float(lens[0]) + float(lens[1])) * REACH_K
	var aims: Array[Vector3] = [hip + out * AIM_OUT - up * AIM_DOWN, hip + (forward + out * 0.5).normalized() * AIM_OUT - up * AIM_DOWN * 0.5, hip]
	for aim: Vector3 in aims:
		var best := Vector3.INF
		var best_d := INF
		for k in solids.ob_o.size():
			if (hip - solids.ob_o[k]).length() - solids.ob_r[k] > limb + TARSUS:
				continue
			var p := nearest_on(k, aim)
			var way := p - hip
			if way.length() < 1e-3:
				continue
			var first := ray_hold(hip, way.normalized())
			if first != Vector3.INF and hip.distance_to(first) < way.length() - 0.05:
				p = first
			var way_up := ankle_way(hip, p, up, lens)
			if way_up == Vector3.INF:
				continue
			var ankle := p + way_up * TARSUS
			var knee := knee_at(hip, ankle, (up + out * KNEE_OUT).normalized(), lens)
			if not _clear(hip, knee) or not _clear(knee, ankle) or not _clear(ankle, p):
				continue
			var d := p.distance_to(aim)
			if d < best_d - 1e-6:
				best_d = d
				best = p
		if best != Vector3.INF:
			return best
	return Vector3.INF

## RW1: the way from a hold to the ankle above it: his back's up when the ankle there is within the leg's bent reach
## (REACH_K of its length, and not folded tighter than its two bones allow); else leaning back towards the hip (a hold on
## a wall or post beside him); INF when neither is in reach.
func ankle_way(hip: Vector3, p: Vector3, up: Vector3, lens: Array) -> Vector3:
	var a := float(lens[0])
	var b := float(lens[1])
	var back := (hip - p).normalized()
	for way: Vector3 in [up, (up + back * 2.0).normalized()]:
		var d := (p + way * TARSUS - hip).length()
		if d <= (a + b) * REACH_K and d >= absf(a - b) + 0.3:
			return way
	return Vector3.INF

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

## The foot of leg i this frame: planted until the hold drifts STEP away, then stepping there in its set's turn.
func _stepped(i: int, hold: Vector3, up: Vector3) -> Vector3:
	if planted[i] == Vector3.INF or (planted[i] as Vector3).distance_to(hold) > STEP * 3.0:
		planted[i] = hold
		step_at[i] = -1.0
		return hold
	var still := (last_hold[i] as Vector3).distance_to(hold) < 1e-3
	last_hold[i] = hold
	if float(step_at[i]) >= 0.0:
		var k := clampf((now - float(step_at[i])) / STEP_TIME, 0.0, 1.0)
		var at: Vector3 = (step_from[i] as Vector3).lerp(step_to[i], k) + up * LIFT * sin(PI * k)
		if k >= 1.0:
			planted[i] = step_to[i]
			step_at[i] = -1.0
		return at
	var turn := int(floorf(now / TURN)) % 2 == (0 if SET_A.has(LEGS[i]) else 1)
	var far := (planted[i] as Vector3).distance_to(hold)
	if turn and (far > STEP or (still and far > SETTLE)):
		step_from[i] = planted[i]
		step_to[i] = hold
		step_at[i] = now
	return planted[i]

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
	var bend := pole - axis * pole.dot(axis)
	if bend.length() < 1e-4:
		bend = axis.cross(Vector3.RIGHT)
	bend = bend.normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var knee := hip + axis * along + bend * sqrt(maxf(0.0, a * a - along * along))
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
