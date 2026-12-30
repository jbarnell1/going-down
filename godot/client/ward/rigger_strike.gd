# AV7W: the Rigger's grab out of doors, as every screen draws it. The host's rule is not touched: he stops, rears for
# rigger.reach_pause and at `reachAt` takes the player he chased unless they are in a house (sim/ward/roam.gd
# _rear_step). The host sends no arm until after that moment, and a player alone sees nothing after it, so before this
# the figure only unfolded his arm straight ahead of himself and the player was taken by nobody's hand.
#
# Here the rearing is drawn towards the player he chases (the snapshot's `chase`), and timed by the host's own `reachAt`:
#   wind   chest, head and arm turn to them while the "reach" clip folds and opens the arm;
#   strike in the last moments the hand leaves his wrist, open, on the paid-out arm (client/ward/view.gd), round what
#          stands between, and is on them TOUCH before `reachAt`; the fingers close by `reachAt`;
#   hold   while the host shows the grab (GRAB_SHOW), then the hand goes back up the arm.
# A player who gets into a house or the lift first is not followed: the hand closes on air, SHORT of where they last
# stood outside.
# AV7C (the snapshot's `near`, only with the run flag rigger_near): nor is one who gets out of his reach, by the host's own
# measure on this screen (reaches); the host then goes on with the chase, and the arm is drawn back while he holds still.
# Screen only: nothing here is read by the rules, the instrument or what residents hear.
extends SkeletonModifier3D

const View = preload("res://client/ward/view.gd")
const Graph = preload("res://sim/ward/rigger_graph.gd")
const Roam = preload("res://sim/ward/roam.gd")

## The hand is on them this long before the host's moment, so the fingers are seen to close before the picture cuts.
const TOUCH := 0.10
## How long the hand is on its way: SPEED metres a second on the whole, within these.
const FLIGHT := Vector2(0.34, 0.62)
const SPEED := 24.0
const SHORT := 1.1
const WITHDRAW := 0.5
const MISS_HOLD := 0.3
## The hand that flies is his own, cut from the figure at the wrist (own_hand): its palm's middle from the wrist, and how
## far round the fingers close (radians) over their length.
const PALM_TO_WRIST := 0.42
const FIST := 2.0
const FINGER := 0.85
const TUBE := Vector2(0.13, 0.075)
## The palm's middle on a crewmate: this far from the middle line of their body (the palm is 0.1 m thick to its middle).
## On this player: ahead of and under their own eyes, so that the palm is on the chest and the fingers rise before them.
const ON_CHEST := 0.32
const CHEST := 1.32
const UNDER_EYE := Vector2(0.42, 0.34)
const EYE := 1.56
## Most a joint of the arm turns out of its rest line, and the spine and chest each (radians).
const SHOULDER_TURN := 0.55
const JOINT_TURN := 0.30
const TORSO_TURN := 0.24
const ARM := ["arm_shoulder", "arm_upper_1", "arm_upper_2", "arm_upper_3", "arm_fore_1", "arm_fore_2", "arm_fore_3"]

var view: View = null
var solids: Graph = null
var palm: MeshInstance3D = null
var figure: MeshInstance3D = null
var searching: Array[Node] = []
var bones := PackedInt32Array()
var spine := -1
var chest := -1
var neck := -1
var head := -1
var hand_bone := -1

var phase := ""
var prey := ""
var rear_at := -1.0
var reach_at := -1.0
var now := 0.0
var landed := false
var ended := -1.0
## Where the palm goes, the way it comes from there (level), and the last place they stood out of doors (feet).
var aim := Vector3.INF
var side := Vector3.ZERO
var feet := Vector3.INF
var short := 0.0
## How far the fingers lean over them as the palm meets them (upright before their own eyes, so they are seen to shut).
var lean := 0.45
## How fast they go (as drawn), and where they stood the frame before.
var pace := Vector3.ZERO
var _stood := Vector3.INF
## A point on the way round what stands between, from the feet (INF: straight), and the search for it: a few tries a frame.
var via := Vector3.INF
var _try := 0
var _seeking := false
var _checked := -INF
var weight := 0.0
## The wrist as last posed, and the way the hand has gone (0 at the wrist, 1 on them).
var wrist := Vector3.INF
var lead := Vector3.ZERO
## His own hand's turn as the clip and this last had it (world), from which the flight begins.
var held := Quaternion.IDENTITY
var out := 0.0
## Seconds of the flight, settled as it begins.
var takes := FLIGHT.x
var way := PackedVector3Array()

func setup(sk: Skeleton3D, view_: View, solids_: Graph) -> void:
	view = view_
	solids = solids_
	for bone: String in ARM:
		bones.append(sk.find_bone(bone))
	spine = sk.find_bone("spine")
	chest = sk.find_bone("chest")
	neck = sk.find_bone("neck")
	head = sk.find_bone("head")
	hand_bone = sk.find_bone("hand")
	var meshes: Array[Node] = view.rigger.find_children("*", "MeshInstance3D", true, false)
	if hand_bone >= 0 and not meshes.is_empty():
		figure = meshes[0] as MeshInstance3D
		palm = MeshInstance3D.new()
		palm.name = "OwnHand"
		palm.mesh = own_hand(sk, figure)
		palm.visible = false
		searching = view.hand.find_children("*", "MeshInstance3D", true, false)
		view.hand.add_child(palm)
	active = false

## The rest pose's palm frame: fingers +z, the back of the hand +y, the palm's middle at the origin.
static func _palm_frame(sk: Skeleton3D) -> Transform3D:
	var rest := sk.get_bone_global_rest(sk.find_bone("hand"))
	var z := rest.basis.y.normalized()
	var y := Vector3.UP.slide(z).normalized()
	return Transform3D(Basis(y.cross(z), y, z), rest.origin + z * PALM_TO_WRIST)

## His own hand as a mesh of its own (the figure's triangles that follow the hand and the fingers), in the palm's frame,
## with one blend shape: the fingers rolled shut towards the palm. Made once and kept.
static var _own_hand: ArrayMesh = null
static func own_hand(sk: Skeleton3D, from: MeshInstance3D) -> ArrayMesh:
	if _own_hand != null:
		return _own_hand
	var arrays := from.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per := binds.size() / maxi(1, vertices.size())
	# Which of the skin's binds are the hand (-1) and the fingers (their bone).
	var part := {}
	for bind in from.skin.get_bind_count():
		var bone := from.skin.get_bind_bone(bind)
		if bone < 0:
			bone = sk.find_bone(from.skin.get_bind_name(bind))
		var name_ := sk.get_bone_name(bone)
		if name_ == "hand" or name_.begins_with("finger_"):
			part[bind] = -1 if name_ == "hand" else bone
	var to_palm := _palm_frame(sk).affine_inverse()
	var place := {}
	var open := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
	var shut := [PackedVector3Array(), PackedVector3Array()]
	var triangles := PackedInt32Array()
	for i in range(0, index.size(), 3):
		var all := true
		for j in 3:
			var v := index[i + j]
			if place.has(v):
				all = all and int(place[v]) >= 0
				continue
			var held := 0.0
			var finger := -1
			var most := 0.0
			for k in per:
				var w := weights[v * per + k]
				if w > 0.0 and part.has(binds[v * per + k]):
					held += w
					if int(part[binds[v * per + k]]) >= 0 and w > most:
						most = w
						finger = int(part[binds[v * per + k]])
			if held < 0.5:
				place[v] = -1
				all = false
				continue
			var p := to_palm * vertices[v]
			var n := to_palm.basis * normals[v]
			place[v] = open[0].size()
			open[0].append(p)
			open[1].append(n)
			open[2].append(uvs[v])
			if finger >= 0:
				# Rolled along an arc from the knuckle: further out, further round.
				var root := to_palm * sk.get_bone_global_rest(finger).origin
				var along := clampf(p.z - root.z, 0.0, FINGER * 1.2)
				var angle := FIST * along / FINGER
				var arc := FINGER / FIST
				var off := p - root - Vector3.BACK * along
				var bend := Basis(Vector3.RIGHT, angle)
				var rolled := root + Vector3(0.0, -arc * (1.0 - cos(angle)), arc * sin(angle)) + bend * off
				p = p.lerp(rolled, most)
				n = (bend * n).lerp(n, 1.0 - most).normalized()
			shut[0].append(p)
			shut[1].append(n)
		if all:
			for j in 3:
				triangles.append(int(place[index[i + j]]))
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = open[0]
	made[Mesh.ARRAY_NORMAL] = open[1]
	made[Mesh.ARRAY_TEX_UV] = open[2]
	made[Mesh.ARRAY_INDEX] = triangles
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = shut[0]
	shape[Mesh.ARRAY_NORMAL] = shut[1]
	_own_hand = ArrayMesh.new()
	_own_hand.add_blend_shape(&"Shut")
	_own_hand.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	_own_hand.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [shape])
	return _own_hand

func _wear(on: bool) -> void:
	if palm == null:
		return
	palm.visible = on
	if on:
		# As he is worn this time (client/worn_figure.gd).
		palm.material_override = figure.get_active_material(0)
	else:
		palm.set_blend_shape_value(0, 0.0)
	for part: MeshInstance3D in searching:
		part.visible = not on

## WC2: his own hand worn for the web's scene, closed `shut` (client/ward/view.gd hold_throat); let_go puts it off again.
func hold(at: Transform3D, shut: float) -> void:
	if palm == null:
		return
	_wear(true)
	palm.set_blend_shape_value(0, clampf(shut, 0.0, 1.0))
	view.hand.global_transform = at

func let_go() -> void:
	if phase == "":
		view.hand.hide()
		_wear(false)

func clear() -> void:
	if phase == "":
		return
	phase = ""
	prey = ""
	active = false
	landed = false
	ended = -1.0
	aim = Vector3.INF
	feet = Vector3.INF
	side = Vector3.ZERO
	via = Vector3.INF
	short = 0.0
	pace = Vector3.ZERO
	_stood = Vector3.INF
	weight = 0.0
	out = 0.0
	wrist = Vector3.INF
	view.hand.hide()
	_wear(false)

## How long the hand flies over `metres`.
static func flight(metres: float) -> float:
	return clampf(metres / SPEED, FLIGHT.x, FLIGHT.y)

## The hand's way at `u` of its flight: slow off the wrist, fastest as it arrives, so one who gets away in the last
## moments is not yet touched.
static func gone(u: float) -> float:
	return pow(clampf(u, 0.0, 1.0), 1.5)

## One frame, after the figure is placed. `taken` whether the host has them; `stands` their feet as drawn on this
## screen (INF: not known), `free` whether they are out of doors as far as this screen knows, `eye` this player's own
## camera when it is them (null for a crewmate). True while this draws the arm.
func follow(host_now: float, ward: Dictionary, taken: bool, stands: Vector3, free: bool, eye: Variant) -> bool:
	var r: Dictionary = ward.rigger
	var encounter := str(ward.encounter)
	var dt := clampf(host_now - now, 0.0, 0.1)
	now = host_now
	# His block is drawn a moment behind the Ward's newest word (net/client.gd rigger_drawn): he rears already, and it does
	# not yet say since when, or still tells of the last time. Taken for this one, that put the hand at its end, open at the
	# camera, as every rear began.
	var known := float(r.rearAt) >= 0.0 and (float(r.reachAt) > host_now or phase != "" and float(r.rearAt) == rear_at)
	if encounter == "rearing" and known and str(r.chase) != "":
		if phase == "" or float(r.rearAt) != rear_at or str(r.chase) != prey:
			clear()
			phase = "wind"
			prey = str(r.chase)
			rear_at = float(r.rearAt)
			_wear(true)
			_try = 0
			_seeking = false
			_checked = -INF
		reach_at = float(r.reachAt)
	elif phase == "" or not (encounter in ["lingering", "warning", "rearing"] or r.has("near") and encounter == "chasing"):
		clear()
		return false
	elif ended < 0.0:
		# The host has moved on: he has them, or they got away.
		ended = maxf(reach_at, 0.0)
		landed = taken
	active = view.rigger.visible
	if stands.is_finite() and dt > 0.0:
		var ran := (stands - _stood) / dt if _stood.is_finite() else Vector3.ZERO
		pace = pace.lerp(ran.limit_length(8.0), 1.0 - exp(-dt * 18.0))
		_stood = stands
	if r.has("near") and free and not landed:
		free = ended < 0.0 and stands.is_finite() and reaches(stands, ward)
	if not landed and free and stands.is_finite():
		feet = stands
		# Running for a door they may still be through in time: the hand hangs back until the host's moment.
		var by_then := stands + pace * clampf(reach_at - now, 0.0, 0.5)
		free = ended >= 0.0 or view.in_the_open(by_then) and (not r.has("near") or reaches(by_then, ward))
	if feet == Vector3.INF:
		return true
	short = move_toward(short, 0.0 if landed or free else SHORT, dt * 18.0)
	var from := wrist if wrist.is_finite() else Graph.wrist_at(view.rigger.global_position, view.rigger.global_basis.get_rotation_quaternion())
	from += held * Vector3.BACK * PALM_TO_WRIST if active and lead != Vector3.ZERO else Vector3.ZERO
	if ended < 0.0:
		_find_way(from)
	var level: Vector3 = (feet + via if via.is_finite() else from) - feet
	level.y = 0.0
	if level.length() < 0.2:
		level = view.rigger.global_position - feet
		level.y = 0.0
	level = level.normalized() if level.length() > 0.01 else Vector3.BACK
	var seen := false
	if eye is Transform3D:
		# Their own eyes: it comes round to the front of them unless they look away from it.
		var ahead := -(eye as Transform3D).basis.z
		seen = ahead.dot(feet.direction_to(from)) > -0.2
		ahead.y = 0.0
		if seen and ahead.length() > 0.1:
			level = ahead.normalized()
	side = level if side == Vector3.ZERO else side.slerp(level, 1.0 - exp(-dt * 12.0)).normalized()
	aim = feet + Vector3.UP * CHEST + side * ON_CHEST
	lean = 0.15 if eye is Transform3D else 0.45
	if eye is Transform3D and not landed:
		var view_of := eye as Transform3D
		aim = view_of.origin + (-view_of.basis.z * UNDER_EYE.x - view_of.basis.y * UNDER_EYE.y if seen else side * UNDER_EYE.x - Vector3.UP * UNDER_EYE.y)
		# Looking far up or down, no further from their body than when they look ahead.
		var body := Geometry3D.get_closest_point_to_segment(aim, feet + Vector3.UP * CHEST, feet + Vector3.UP * EYE)
		aim = body + (aim - body).limit_length(UNDER_EYE.x)
	elif eye is Transform3D:
		aim = feet + Vector3.UP * (EYE - UNDER_EYE.y) + side * UNDER_EYE.x
	if short > 0.0:
		# Back along the way it comes, from where they stood.
		var stood := feet + Vector3.UP * CHEST
		var back := stood.direction_to(feet + via if via.is_finite() else from)
		aim = aim.lerp(stood + back * (SHORT + ON_CHEST), short / SHORT)
		# Nor may it brush them as they run past it.
		for _i in 3 if not landed and _stood.is_finite() else 0:
			aim += back * maxf(0.0, short - aim.distance_to(_stood + Vector3.UP * CHEST))
	_time(from)
	if phase == "":
		return false
	_place_hand(from)
	if not active:
		# In his lair he is not drawn, but the rules reach from there: the arm comes up out of the dark.
		wrist = Graph.wrist_at(view.rigger.global_position, view.rigger.global_basis.get_rotation_quaternion())
		lead = Vector3.ZERO
		draw()
	return true

## AV7C: whether he, as drawn, reaches a player standing at `stands`, as the host measures it (sim/ward/roam.gd can_reach).
func reaches(stands: Vector3, ward: Dictionary) -> bool:
	var torso := stands + Vector3.UP * Graph.TORSO
	var within := float(ward.rigger.near)
	return is_finite(solids.arm_way(view.rigger.global_position, view.rigger.global_basis.get_rotation_quaternion(), torso, within, solids.between(torso, within, ward.get("bridgeLowered", false) == true)))

func _time(from: Vector3) -> void:
	var arrives := reach_at - TOUCH
	if phase == "wind":
		takes = minf(flight(_length(_way(from, aim))), maxf(0.1, arrives - rear_at))
	weight = smoothstep(0.1, 0.7, now - rear_at)
	var curl := 0.0
	if ended >= 0.0:
		var stays := ended + (Roam.GRAB_SHOW if landed else MISS_HOLD)
		var back := clampf((now - stays) / WITHDRAW, 0.0, 1.0)
		phase = "hold" if back <= 0.0 else "withdraw"
		out = 1.0 - smoothstep(0.0, 1.0, back)
		weight = 1.0 - smoothstep(0.5, 1.0, back)
		curl = 1.0
		if back >= 1.0:
			clear()
			return
	elif now < arrives - takes:
		phase = "wind"
		out = 0.0
	else:
		phase = "strike"
		var u := (now - (arrives - takes)) / takes
		out = gone(u)
		# As the clip holds them when it leaves, wide open on the way, shut on them by the host's moment.
		curl = 0.2 * (1.0 - smoothstep(0.0, 0.4, u)) + smoothstep(arrives - 0.05, reach_at - 0.03, now)
	if palm != null:
		palm.set_blend_shape_value(0, clampf(curl, 0.0, 1.0))

## The palm along the way: fingers first, then turned up so that the palm meets the body and the fingers close over it.
func _place_hand(from: Vector3) -> void:
	var hand: Node3D = view.hand
	hand.visible = phase != "wind" and phase != ""
	if not hand.visible:
		return
	way = _way(from, aim)
	var gone_by := _length(way) * out
	var spot := _along(way, gone_by)
	var heading := (_along(way, maxf(0.0, gone_by - 0.4))[0]).direction_to(_along(way, gone_by + 0.4)[0])
	if heading == Vector3.ZERO:
		heading = spot[1]
	var over := -side
	var tilt := smoothstep(0.55, 0.95, absf(heading.y))
	var fingers := heading
	var back := Vector3.UP.lerp(side, tilt)
	# Meeting them: fingers up (down, from above), leaning in, the palm on them.
	var meet := smoothstep(0.72, 0.99, out)
	var grip := ((Vector3.DOWN if heading.y < -0.75 else Vector3.UP) + over * lean).normalized()
	var a := _facing(fingers, back)
	var b := _facing(grip, side)
	if active and lead != Vector3.ZERO:
		a = held.slerp(a, smoothstep(0.0, 0.2, out))
	hand.global_transform = Transform3D(Basis(a.slerp(b, meet)), spot[0])

static func _facing(z: Vector3, up: Vector3) -> Quaternion:
	var y := up.slide(z)
	if y.length() < 0.01:
		y = Vector3.RIGHT.slide(z)
	y = y.normalized()
	return Basis(y.cross(z), y, z).orthonormalized().get_rotation_quaternion()

func _way(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not via.is_finite():
		return PackedVector3Array([from, to])
	# The corner is taken in a bend, not on the spot.
	var corner := feet + via
	var a := corner.move_toward(from, minf(BEND, from.distance_to(corner) * 0.5))
	var b := corner.move_toward(to, minf(BEND, to.distance_to(corner) * 0.5))
	var points := PackedVector3Array([from])
	for i in 6:
		var k := i / 5.0
		points.append(a.lerp(corner, k).lerp(corner.lerp(b, k), k))
	points.append(to)
	return points

static func _length(points: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(1, points.size()):
		sum += points[i - 1].distance_to(points[i])
	return sum

## [the point `metres` along, the way it goes there].
static func _along(points: PackedVector3Array, metres: float) -> Array[Vector3]:
	for i in range(1, points.size()):
		var d := points[i - 1].distance_to(points[i])
		if metres <= d or i == points.size() - 1:
			return [points[i - 1].lerp(points[i], clampf(metres / maxf(d, 1e-5), 0.0, 1.0)), points[i - 1].direction_to(points[i])]
		metres -= d
	return [points[-1], Vector3.FORWARD]

## Round a deck, a roof or his own body: beside or above them, the nearest that is clear on both legs. TRIES places are
## tried a frame while he winds up, so no frame does the whole search.
const TURNS := [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, 2.6, -2.6, PI]
const RISES := [0.15, 0.75, 1.2]
const ROUND := [1.7, 3.0]
const TRIES := 2
const BEND := 0.9
func _find_way(from: Vector3) -> void:
	if phase == "strike":
		return
	if now - _checked >= 0.2 or now < _checked:
		_checked = now
		if not blocked(from, feet + Vector3.UP * CHEST):
			via = Vector3.INF
			_seeking = false
		elif via.is_finite() and not blocked(from, feet + via) and not blocked(feet + via, feet + Vector3.UP * CHEST):
			_seeking = false
		else:
			via = Vector3.INF
			_seeking = true
	if not _seeking:
		return
	var base := from - feet
	base.y = 0.0
	base = base.normalized() if base.length() > 0.1 else Vector3.BACK
	for _i in TRIES:
		var ring := TURNS.size() * RISES.size()
		_try %= ring * ROUND.size()
		var rise: float = RISES[_try % ring / TURNS.size()]
		var place := Vector3.UP * CHEST + (base.rotated(Vector3.UP, TURNS[_try % TURNS.size()]) * cos(rise) + Vector3.UP * sin(rise)) * float(ROUND[_try / ring])
		_try += 1
		if not blocked(from, feet + place) and not blocked(feet + place, feet + Vector3.UP * CHEST):
			via = place
			_seeking = false
			return

## Whether a solid of the Ward, or his own body, stands on the straight way from a to b (its last hand's breadth aside).
func blocked(a: Vector3, b: Vector3) -> bool:
	var run := b - a
	var length := run.length()
	if length < 0.1:
		return false
	var dir := run / length
	for k in solids.ob_o.size():
		var d := a - solids.ob_o[k]
		var near := clampf(-d.dot(dir), 0.0, length)
		if (d + dir * near).length() > solids.ob_r[k]:
			continue
		var h := solids.ob_h[k]
		var o := Vector3(solids.ob_x[k].dot(d), solids.ob_y[k].dot(d), solids.ob_z[k].dot(d))
		var v := Vector3(solids.ob_x[k].dot(dir), solids.ob_y[k].dot(dir), solids.ob_z[k].dot(dir))
		var enter := 0.0
		var leave := length - 0.15
		for axis in 3:
			if absf(v[axis]) < 1e-6:
				if absf(o[axis]) > h[axis]:
					leave = -1.0
				continue
			var t1 := (-h[axis] - o[axis]) / v[axis]
			var t2 := (h[axis] - o[axis]) / v[axis]
			enter = maxf(enter, minf(t1, t2))
			leave = minf(leave, maxf(t1, t2))
		if enter < leave:
			return true
	# His abdomen, a little inside the rules' ball round it.
	var belly: Array = Graph.BODY[0]
	var c: Vector3 = view.rigger.global_transform * (belly[0] as Vector3)
	return Geometry3D.get_closest_point_to_segment(c, a, b).distance_to(c) < float(belly[1]) * 0.75

## Chest, head and arm turned to them. Runs before his feet are set (client/ward/rigger_feet.gd), so the legs hold on
## while the body leans.
func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or phase == "" or not aim.is_finite() or bones.has(-1) or mini(mini(spine, chest), mini(neck, hand_bone)) < 0:
		return
	var to_skel := sk.global_transform.affine_inverse()
	var goal := to_skel * (feet + via if via.is_finite() else aim)
	# In the strike the arm runs out to its full line; before it, it stays folded as the clip has it.
	var straight := smoothstep(0.0, 0.25, out)
	for bone in bones:
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(sk.get_bone_rest(bone).basis.get_rotation_quaternion(), straight))
	var turn := _turn(Vector3.BACK, goal - sk.get_bone_global_pose(bones[0]).origin)
	var axis: Vector3 = turn[0]
	var left := float(turn[1]) * weight
	for bone: int in [spine, chest]:
		var share := minf(left * 0.22, TORSO_TURN)
		_bend(sk, bone, axis, share)
		left -= share
	var shoulder := minf(left * 0.3, SHOULDER_TURN)
	_bend(sk, bones[0], axis, shoulder)
	left -= shoulder
	for i in range(1, bones.size()):
		var share := minf(left / (bones.size() - i), JOINT_TURN)
		_bend(sk, bones[i], axis, share)
		left -= share
	# The forearm is off to one side of the shoulder: the last joints take up what is left between it and them.
	for i in range(4, bones.size()):
		var at := sk.get_bone_global_pose(hand_bone).origin
		var rest := _turn(at - sk.get_bone_global_pose(bones[-1]).origin, goal - at)
		_bend(sk, bones[i], rest[0], clampf(float(rest[1]) * weight * straight, 0.0, 0.12))
	_look(sk, goal)
	var hand := sk.get_bone_global_pose(hand_bone)
	var own := hand.basis.orthonormalized() * sk.get_bone_global_rest(hand_bone).basis.orthonormalized().inverse()
	held = (sk.global_basis.orthonormalized() * own * _palm_frame(sk).basis).get_rotation_quaternion()
	if view.hand.visible:
		# His own hand is the one that flies: folded away at the wrist (as in the "hang" clip) from the moment it does.
		hand.basis = hand.basis.orthonormalized() * Basis.from_scale(Vector3.ONE * 0.04)
		sk.set_bone_global_pose(hand_bone, hand)
	wrist = sk.global_transform * hand.origin
	lead = (sk.global_basis * (hand.origin - sk.get_bone_global_pose(bones[-1]).origin)).normalized()
	draw()

static func _turn(from: Vector3, to: Vector3) -> Array:
	var axis := from.cross(to)
	if axis.length() < 1e-4 * from.length() * to.length() or axis.length() < 1e-6:
		return [Vector3.UP, 0.0 if from.dot(to) >= 0.0 else PI]
	return [axis.normalized(), from.angle_to(to)]

static func _bend(sk: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	var pose := sk.get_bone_global_pose(bone)
	pose.basis = Basis(axis, angle) * pose.basis
	sk.set_bone_global_pose(bone, pose)

func _look(sk: Skeleton3D, goal: Vector3) -> void:
	var at := sk.get_bone_global_pose(head).origin
	var turn := _turn(Vector3.BACK, goal - at)
	var angle := minf(float(turn[1]), 1.1) * weight
	_bend(sk, neck, turn[0], angle * 0.3)
	var face := sk.get_bone_global_pose(head)
	var target := Basis(turn[0] as Vector3, angle) * sk.get_bone_global_rest(head).basis
	face.basis = face.basis.orthonormalized().slerp(target.orthonormalized(), weight)
	sk.set_bone_global_pose(head, face)

## The paid-out arm from his wrist to the hand's, wherever the hand is this frame.
func draw() -> void:
	var hand: Node3D = view.hand
	if not hand.visible or not wrist.is_finite():
		view.ribbon.clear_surfaces()
		return
	var fingers := hand.global_basis.z.normalized()
	var end := hand.global_position - fingers * PALM_TO_WRIST
	var points := PackedVector3Array([wrist])
	var length := wrist.distance_to(end)
	if lead != Vector3.ZERO and length > 1.2 and lead.dot(wrist.direction_to(end)) > 0.0:
		points.append(wrist + lead * 0.35)
	var passed := 0.0
	for i in range(1, way.size() - 1):
		passed += way[i - 1].distance_to(way[i])
		if passed > _length(way) * out - PALM_TO_WRIST - 0.1:
			break
		if passed > 0.5:
			points.append(way[i])
	if points[-1].distance_to(end) > 0.8 and fingers.dot(points[-1].direction_to(end)) > 0.0:
		points.append(end - fingers * 0.3)
	points.append(end)
	var kept := PackedVector3Array([wrist])
	for point in points:
		if point.distance_to(kept[-1]) > 0.08:
			kept.append(point)
	if kept.size() < 2:
		view.ribbon.clear_surfaces()
		return
	# The bend is in the way already: only an arm that goes straight has its two short corners rounded.
	kept = kept if via.is_finite() else View.rounded(kept)
	if kept != view.previous_arm:
		view.draw_reach(kept, TUBE)
