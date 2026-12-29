# The human half at the window. Only the host's search path can draw his attention.
extends SkeletonModifier3D

const Graph = preload("res://sim/ward/rigger_graph.gd")
const Sfx = preload("res://client/sfx.gd")
# Flex is the owner's recorded glow stick, twig and peel, already pitched
# and mixed. Split at the lull so a short reach never plays the second joint.
const POP := preload("res://assets/sfx/ward/flex_pop.ogg")
const CRACKS := [
	POP,
	preload("res://assets/sfx/ward/flex_pull.ogg"),
	POP,
]
# Metres along the host path. The next 90 cm take 0.41 s for a crew and
# 0.50 s alone. Leave room for snapshot jitter without stacking missed cues.
const STRETCH := [0.42, 1.32, 3.40]
const MIN_GAP := 0.30
const PITCH := [1.0, 1.0, 0.84]
const TRIM_DB := [0.0, 0.0, -8.0]
var fracture := AudioStreamPlayer3D.new()
var next_crack := 0
var cracked_at := -INF
var chest := -1
var shoulder := -1
var neck := -1
var head := -1
var palm: MeshInstance3D
var focus := Vector2.ZERO
var follow := Vector2.ZERO
var weight := 0.0
var last_time := -1.0
var arrived := -1.0
var listening_since := -1.0
var opened := -1.0
var last_wrist := Vector3.INF
var previous_length := 0.0
var stopped_at := -1.0
var tension := 0.0

func setup(sk: Skeleton3D, hand: Node3D) -> void:
	fracture.bus = &"Effects"
	fracture.max_db = 0.0
	fracture.unit_size = 3.0
	fracture.max_distance = 14.0
	hand.get_parent().add_child(fracture)
	chest = sk.find_bone("chest")
	shoulder = sk.find_bone("arm_shoulder")
	neck = sk.find_bone("neck")
	head = sk.find_bone("head")
	var meshes := hand.find_children("*", "MeshInstance3D", true, false)
	if not meshes.is_empty():
		palm = meshes[0] as MeshInstance3D
		_make_curl()
	clear()

func clear() -> void:
	fracture.stop()
	next_crack = 0
	cracked_at = -INF
	active = false
	weight = 0.0
	focus = Vector2.ZERO
	follow = Vector2.ZERO
	last_time = -1.0
	listening_since = -1.0
	opened = -1.0
	stopped_at = -1.0
	previous_length = 0.0
	tension = 0.0
	if palm != null:
		palm.set_blend_shape_value(0, 0.0)

## A sudden inclination, then the long, still listen. The shoulders follow
## late. Use only the first straight run of the arm, never a hidden player.
func search(now: float, pose: Transform3D, points: Array) -> void:
	var wrist := pose * Graph.WRIST
	if last_time < 0.0 or listening_since >= 0.0 or now < last_time or now - last_time > 0.5 or wrist.distance_to(last_wrist) > 1.5:
		clear()
		arrived = now
		last_time = now
	var dt := now - last_time
	last_time = now
	last_wrist = wrist
	active = true
	var aim := Graph.WRIST
	var length := 0.0
	if points.size() > 1:
		var start := Vector3(points[0][0], points[0][1], points[0][2])
		var tip := Vector3(points[1][0], points[1][1], points[1][2])
		var prev := start
		for raw: Array in points:
			var p := Vector3(raw[0], raw[1], raw[2])
			length += prev.distance_to(p)
			prev = p
		aim = pose.affine_inverse() * start.move_toward(tip, 1.8)
		if opened < 0.0:
			opened = now
	else:
		opened = -1.0
	var direction := (aim - Graph.HEAD).normalized()
	var watch := Vector2(clampf(atan2(direction.x, direction.z), -0.90, 0.90), -asin(clampf(direction.y, -0.75, 0.75)))
	var elapsed := now - arrived
	weight = smoothstep(0.04, 0.29, elapsed)
	focus = focus.lerp(watch, 1.0 - exp(-dt * 17.0))
	var lean := smoothstep(0.19, 0.64, elapsed)
	follow = follow.lerp(focus * lean, 1.0 - exp(-dt * 8.0))
	if absf(length - previous_length) > 0.005 or opened < 0.0:
		stopped_at = now
	_stretch(now, dt, points, length)
	previous_length = length
	# The shoulder takes the strain a beat behind the fingers.
	var probe := smoothstep(0.08, 0.38, now - stopped_at)
	tension = lerpf(tension, probe, 1.0 - exp(-dt * 6.0))
	if palm != null:
		var curl := 0.0
		if opened >= 0.0:
			# The knuckles unfold through the sill, then close as he feels the room.
			curl = 0.70 * (1.0 - smoothstep(0.0, 0.58, now - opened)) + 0.93 * probe
		var old := palm.get_blend_shape_value(0)
		palm.set_blend_shape_value(0, lerpf(old, minf(1.0, curl), 1.0 - exp(-dt * 15.0)))

## Only a completed search leaves him listening at an opening. Keep his
## last sightline, even when a player moves out of sight behind the wall.
func listen(now: float) -> void:
	if now < last_time or now - last_time > 0.5:
		clear()
		return
	if listening_since < 0.0:
		listening_since = now
		fracture.stop()
		if palm != null:
			palm.set_blend_shape_value(0, 0.0)
	last_time = now
	# Let the hang clip take over before he releases the house.
	weight = minf(weight, 1.0 - smoothstep(4.2, 6.4, now - listening_since))
	if weight <= 0.0:
		clear()

func _stretch(now: float, dt: float, points: Array, length: float) -> void:
	if points.size() < 2:
		if next_crack > 0:
			fracture.stop()
		next_crack = 0
		return
	var before := next_crack
	while next_crack < STRETCH.size() and length >= STRETCH[next_crack]:
		next_crack += 1
	# Keep the long pull on the wrist even between threshold crossings.
	var tip := Vector3(points[-1][0], points[-1][1], points[-1][2])
	var back := Vector3(points[-2][0], points[-2][1], points[-2][2])
	fracture.global_position = tip.move_toward(back, 0.18)
	# Joining mid-search or skipping snapshots must never replay missed sounds.
	if next_crack == before or dt <= 0.0 or now - cracked_at < MIN_GAP or length <= previous_length:
		return
	var i := next_crack - 1
	fracture.stream = CRACKS[i]
	fracture.pitch_scale = PITCH[i]
	fracture.volume_db = Sfx.BASE_DB + TRIM_DB[i]
	fracture.play()
	cracked_at = now

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or weight <= 0.0 or mini(mini(chest, shoulder), mini(neck, head)) < 0:
		return
	var anchor := sk.get_bone_global_pose(shoulder)
	var upper := sk.get_bone_global_pose(chest)
	# One quick ear-down tilt, then a slower shift onto the supporting
	# side. No idle loop and no change to the direction he looks.
	var wait := last_time - listening_since if listening_since >= 0.0 else 0.0
	var ear := smoothstep(0.28, 0.74, wait) * (1.0 - smoothstep(3.0, 4.1, wait))
	var load_side := smoothstep(0.68, 1.64, wait) * (1.0 - smoothstep(3.3, 4.8, wait))
	var tilt := smoothstep(0.19, 0.64, last_time - arrived)
	var pitch := follow.y * 0.17 + 0.09 * tilt + 0.068 * tension + 0.14 * load_side
	var release := weight if listening_since >= 0.0 else 1.0
	var roll := Basis(Vector3.BACK, -0.12 * load_side * release)
	upper.basis = roll * Basis(Vector3.UP, follow.x * 0.23 * release) * Basis(Vector3.RIGHT, pitch * release) * upper.basis
	sk.set_bone_global_pose(chest, upper)
	# Preserve the entire outgoing arm, including its exact wrist and heading.
	sk.set_bone_global_pose(shoulder, anchor)
	var turn := Basis(Vector3.UP, focus.x) * Basis(Vector3.RIGHT, focus.y)
	var cock := -0.26 * weight + 0.17 * tilt - 0.36 * ear
	var throat := sk.get_bone_global_pose(neck)
	throat.basis = Basis.IDENTITY.slerp(turn, 0.32 * weight) * throat.basis
	sk.set_bone_global_pose(neck, throat)
	var face := sk.get_bone_global_pose(head)
	# Hold his gaze against the idle clip's side-to-side scanning.
	var target := turn * Basis(Vector3.BACK, cock) * sk.get_bone_global_rest(head).basis
	face.basis = face.basis.slerp(target, weight)
	sk.set_bone_global_pose(head, face)

## search-hand.glb is a small rigid mesh, separate from the folded skinned
## hand. Make one local blend shape once, bending skin and nails together.
func _make_curl() -> void:
	var source := palm.mesh
	var curled := ArrayMesh.new()
	curled.add_blend_shape(&"Feel")
	curled.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		var vertices := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		var normals := (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		var tangents: PackedFloat32Array = PackedFloat32Array()
		if arrays[Mesh.ARRAY_TANGENT] != null:
			tangents = (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
		for i in vertices.size():
			var p := vertices[i]
			var knuckle := Vector3(p.x, 0.0, 0.028)
			var angle := smoothstep(0.028, 0.117, p.z) * (0.94 + p.x * 2.0)
			var bend := Basis(Vector3.RIGHT, angle)
			vertices[i] = knuckle + bend * (p - knuckle)
			normals[i] = bend * normals[i]
			if not tangents.is_empty():
				var j := i * 4
				var t := bend * Vector3(tangents[j], tangents[j + 1], tangents[j + 2])
				tangents[j] = t.x
				tangents[j + 1] = t.y
				tangents[j + 2] = t.z
		shape[Mesh.ARRAY_VERTEX] = vertices
		shape[Mesh.ARRAY_NORMAL] = normals
		if not tangents.is_empty():
			shape[Mesh.ARRAY_TANGENT] = tangents
		curled.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape])
		curled.surface_set_material(surface, source.surface_get_material(surface))
	palm.mesh = curled
