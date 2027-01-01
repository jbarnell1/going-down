# LOAD1: the first time this renderer (Compatibility, OpenGL) draws a material with a given set of lights, it compiles
# a shader on the spot and that frame runs long. It cannot compile ahead of time, so a new floor is drawn once more,
# while the closed car doors (or the stand-by card, client/load_cover.gd) still hide it, by a small picture of its own
# that shares the floor's world (its lights, fog and ambient light):
#   1. a sweep: from the player's eye in the car, four frames looking four ways, so everything around the car is drawn
#      with the very lights that touch it (the player's own picture only drew what was in front); then (SM1) the same
#      four frames again with a faint omni light at the eye, as the blackout's near light and amber emergency lights
#      (omni lights) join the ceiling's spots: this renderer builds a shader per material for each mix of light types,
#      so without this the first blink or blackout of a floor compiled them all on its first dark frame;
#   2. the hidden things (the resident before it is seen, the crew's figures, the caught scene, the flare's ember)
#      and the floor's labels, sprites and particles: each on a small box far below the floor, under a lamp and
#      under a lamp with a carried lamp's spot, (SM1) under a spot alone (a ceiling lamp's) and under no light (a dark
#      corner), and under a shadowed lamp where the floor has one, as in the prison.
# ENTRY2: the sweep reaches as far as the player's camera and no farther, and the residents mostly start beyond that: shown,
# so not among the hidden things, and never drawn. The first time one came into the picture its shaders were compiled there,
# on the open floor, and the picture stood still for a second and a half. So a resident beyond the sweep is put on the boxes
# as the hidden things are (start), and the next floor's is drawn on the ride already, one thing at a time (start_ahead).
# A few frames. It stops the moment the doors open (client/main.gd), plays nothing, and draws nothing the player sees.
extends Node

const FlareViewScript = preload("res://client/flare_view.gd")
const LampViewScript = preload("res://client/lamp_view.gd")

## Where the boxes are drawn: far below every floor and out of the player's camera's reach (60 m).
const DEPTH := -2000.0
## The light sets, one row of boxes each: [omni, spot, shadowed omni]. The shadowed one (last) only on a floor with a
## shadowed lamp. SM1 added a spot alone and no light at all.
const SETS: Array = [[true, false, false], [true, true, false], [false, true, false], [false, false, false], [true, true, true]]
## SM1: the dark sweep's light: an omni at the eye reaching as far as the camera, too faint to show (well under one step
## of an 8-bit colour), there only so every material around the car is also drawn with an omni light on it.
const DARK_ENERGY := 0.0001
## The sweep's directions (yaw, radians) from the eye.
const SWEEP: Array = [0.0, PI * 0.5, PI, PI * 1.5]
## Things put up per frame (each in every light set).
const PER_FRAME := 80
## Frames each batch stays drawn.
const HOLD_FRAMES := 1
## The sweep camera's reach: the player's camera's (client/main.gd cam.far).
const FAR := 60.0
## ENTRY2: a resident this far from the eye is taken to be beyond the sweep: a little nearer than FAR, for its size.
const RESIDENT_REACH := FAR - 5.0
## On a ride one thing in one light set is put up at a time, in this order of SETS (no shadowed lamp: the prison's own).
const RIDE_SETS: Array[int] = [3, 2, 0, 1]
## On a ride: a frame longer than this (microseconds) compiled something, and the car is drawn in peace for RIDE_REST_US.
const RIDE_LONG_US := 30000
const RIDE_REST_US := 100000

var picture: SubViewport
var cam: Camera3D
var stage: Node3D
## Everything still to draw: {"mat": Material, "multi": MultiMesh or null} or {"node": Node3D}.
var queue: Array = []
## The sweep's frames still to draw.
var sweep_left := 0
var eye := Transform3D()
## Whether this floor has a shadowed lamp (the shadowed light set is drawn too).
var shadowed := false
## What start() found and what has been drawn (instance ids), for the tests: materials drawn by the sweep
## (`swept`, every material of a shown thing) and put up on a box (`visited`, hidden things and special nodes).
var found := {}
var swept: Dictionary = {}
var visited: Dictionary = {}
var done := true
## ENTRY2: what is being drawn is the ride's (start_ahead), not a floor's.
var riding := false
var _rest_until := 0
var _stepped_at := 0
var _batch: Array[Node] = []
var _hold := 0
var _box: BoxMesh
var _rows: Array[Node3D] = []
## SM1: the dark sweep's faint omni (see DARK_ENERGY); visible only during the dark sweep's frames.
var dark_light: OmniLight3D

## The materials and the special nodes a tree can draw. Returns {"shown": {id: Material}, "hidden": {id: Material}
## (under a hidden node: not drawn until shown), "multi": {id: MultiMesh}, "nodes": Array[Node3D], "shadowed": bool}.
static func collect(root: Node, skip: Node = null) -> Dictionary:
	var out := {"shown": {}, "hidden": {}, "multi": {}, "nodes": [], "shadowed": false}
	_walk(root, skip, false, out)
	for id: int in (out["hidden"] as Dictionary).keys():
		if (out["shown"] as Dictionary).has(id):
			(out["hidden"] as Dictionary).erase(id)
	return out

static func _add_mat(out: Dictionary, m: Material, multi: MultiMesh, hidden: bool) -> void:
	var guard := 0
	while m != null and guard < 4:
		var id := m.get_instance_id()
		out["hidden" if hidden else "shown"][id] = m
		if multi != null:
			out["multi"][id] = multi
		m = m.next_pass
		guard += 1

static func _walk(n: Node, skip: Node, hidden: bool, out: Dictionary) -> void:
	if n == skip:
		return
	if n is Node3D and not (n as Node3D).visible:
		hidden = true
	if n is Light3D and (n as Light3D).shadow_enabled:
		out["shadowed"] = true
	if n is Label3D or n is Sprite3D or n is AnimatedSprite3D or n is GPUParticles3D or n is CPUParticles3D:
		(out["nodes"] as Array).append(n)
	elif n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm != null and mm.mesh != null:
			for i in mm.mesh.get_surface_count():
				_add_mat(out, mmi.material_override if mmi.material_override != null else mm.mesh.surface_get_material(i), mm, hidden)
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				_add_mat(out, mi.get_active_material(i), null, hidden)
			if mi.material_overlay != null:
				_add_mat(out, mi.material_overlay, null, hidden)
	elif n is CSGShape3D:
		_add_mat(out, (n as GeometryInstance3D).material_override, null, hidden)
	for c: Node in n.get_children():
		_walk(c, skip, hidden, out)

## Make the small picture (once): it shares `world` (the floor's world).
func setup(world: World3D) -> void:
	picture = SubViewport.new()
	picture.name = "WarmUpPicture"
	picture.size = Vector2i(96, 64)
	picture.world_3d = world
	picture.msaa_3d = Viewport.MSAA_DISABLED
	picture.positional_shadow_atlas_size = 2048
	picture.audio_listener_enable_3d = false
	picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(picture)
	cam = Camera3D.new()
	cam.fov = 100.0
	cam.near = 0.05
	cam.far = FAR
	cam.current = true
	picture.add_child(cam)
	stage = Node3D.new()
	stage.name = "WarmUpStage"
	stage.position = Vector3(0, DEPTH, 0)
	picture.add_child(stage)
	dark_light = OmniLight3D.new()
	dark_light.name = "WarmUpDark"
	dark_light.light_energy = DARK_ENERGY
	dark_light.light_specular = 0.0
	dark_light.omni_range = FAR
	dark_light.shadow_enabled = false
	dark_light.visible = false
	picture.add_child(dark_light)
	_box = BoxMesh.new()
	_box.size = Vector3(0.12, 0.12, 0.12)
	# One row per light set, in front of the stage's eye, each row's lights reaching only its own row.
	for r in SETS.size():
		var row := Node3D.new()
		row.position = _row_origin(r)
		stage.add_child(row)
		_rows.append(row)
		var set: Array = SETS[r]
		if set[0]:
			var o := OmniLight3D.new()
			o.omni_range = 0.9
			o.position = Vector3(0, 0.25, 0.3)
			row.add_child(o)
		if set[1]:
			# The carried lamp's own beam, as the game makes it.
			var s := LampViewScript.make_beam()
			s.spot_range = 1.2
			s.position = Vector3(0, 0, 0.6)
			row.add_child(s)
		if set[2]:
			var so := OmniLight3D.new()
			so.omni_range = 0.9
			so.shadow_enabled = true
			so.position = Vector3(0.1, -0.25, 0.3)
			row.add_child(so)
	# The flare's burst (its light and ember) as the game makes it, by the second row.
	var flare: OmniLight3D = FlareViewScript._make_light()
	flare.omni_range = 0.9
	flare.position = _row_origin(1) + Vector3(0.9, 0, 0.2)
	stage.add_child(flare)

## Row r's centre: rows stacked under each other, 4 m in front of the stage's eye and 2 m apart, so no row's lights
## (reach at most 1.2 m) touch another row's boxes and each row is its own light set; all in the camera's view.
static func _row_origin(r: int) -> Vector3:
	return Vector3(0, 4.0 - float(r) * 2.0, -4.0)

## Begin: the sweep from `eye_at` (the player's eye), then the hidden things and the special nodes of `root`.
## `residents`: the floor's own figures; what is shown of one beyond the sweep is put up like the hidden things.
func start(root: Node, eye_at: Transform3D, residents: Array[Node3D] = []) -> void:
	_clear_batch()
	riding = false
	queue = []
	swept = {}
	visited = {}
	found = collect(root, self)
	shadowed = bool(found["shadowed"])
	var hidden: Dictionary = found["hidden"]
	for id: int in hidden:
		queue.append({"mat": hidden[id], "multi": (found["multi"] as Dictionary).get(id)})
	for n: Node3D in found["nodes"]:
		queue.append({"node": n})
	for r: Node3D in residents:
		if r.is_visible_in_tree() and r.global_position.distance_to(eye_at.origin) > RESIDENT_REACH:
			var its := collect(r)
			for id: int in its["shown"]:
				queue.append({"mat": its["shown"][id], "multi": (its["multi"] as Dictionary).get(id)})
	eye = eye_at
	sweep_left = sweep_frames()
	done = false
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	print("LOAD1 warm-up: %d shown materials swept, %d hidden materials and %d nodes put up%s" % [(found["shown"] as Dictionary).size(), hidden.size(), (found["nodes"] as Array).size(), ", shadowed" if shadowed else ""])

## ENTRY2, on a ride: what `who` (the next floor's resident, unseen) is drawn with, one material in one light set at a time.
func start_ahead(who: Node) -> void:
	stop()
	visited = {}
	shadowed = false
	var its := collect(who)
	for part: String in ["shown", "hidden"]:
		for id: int in its[part]:
			for r: int in RIDE_SETS:
				queue.append({"mat": its[part][id], "multi": (its["multi"] as Dictionary).get(id), "row": r})
	riding = not queue.is_empty()
	done = queue.is_empty()
	_stepped_at = Time.get_ticks_usec()
	_rest_until = _stepped_at + RIDE_REST_US   # not on the frame that made the figure

## One frame of the ride's: nothing at all while the car rests, else the next thing. The picture is drawn once for each.
func _step_ahead() -> void:
	var now := Time.get_ticks_usec()
	if now - _stepped_at > RIDE_LONG_US and not _batch.is_empty():
		_rest_until = now + RIDE_REST_US
	_stepped_at = now
	_clear_batch()
	if now < _rest_until:
		return
	if queue.is_empty():
		stop()
		return
	cam.transform = Transform3D(Basis(), stage.position)
	_put_up(queue.pop_front(), 0)
	picture.render_target_update_mode = SubViewport.UPDATE_ONCE

## The sweep's frames: four ways under the floor's own lights, then the same four with the dark sweep's light.
static func sweep_frames() -> int:
	return SWEEP.size() * 2

## How many things are left to draw (sweep frames included).
func left() -> int:
	return queue.size() + sweep_left

## Stop at once (the doors opened, the floor was swapped): nothing is left drawn.
func stop() -> void:
	queue = []
	sweep_left = 0
	_clear_batch()
	riding = false
	done = true
	if dark_light != null:
		dark_light.visible = false
	if picture != null:
		picture.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _clear_batch() -> void:
	for n: Node in _batch:
		if is_instance_valid(n):
			n.queue_free()
	_batch = []
	_hold = 0

## One frame: a sweep direction, or the last batch held HOLD_FRAMES frames, or the next batch.
func step() -> void:
	if done:
		return
	if riding:
		_step_ahead()
		return
	if sweep_left > 0:
		var k := sweep_frames() - sweep_left
		cam.transform = Transform3D(Basis(Vector3.UP, eye.basis.get_euler().y + float(SWEEP[k % SWEEP.size()])), eye.origin)
		dark_light.transform = Transform3D(Basis(), eye.origin)
		dark_light.visible = k >= SWEEP.size()
		sweep_left -= 1
		if sweep_left == 0:
			for id: int in found["shown"]:
				swept[id] = true
		return
	dark_light.visible = false
	cam.transform = Transform3D(Basis(), stage.position)
	if _hold > 0:
		_hold -= 1
		return
	_clear_batch()
	if queue.is_empty():
		done = true
		picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var n := mini(PER_FRAME, queue.size())
	for k in n:
		_put_up(queue.pop_front(), k)
	_hold = HOLD_FRAMES

func _put_up(item: Dictionary, k: int) -> void:
	var x := (float(k % 16) - 7.5) * 0.15
	var y := 0.2 * (float(k / 16) - 2.0) * 0.5
	if item.has("node"):
		var src: Node3D = item["node"]
		if not is_instance_valid(src):
			return
		visited[src.get_instance_id()] = true
		var copy := src.duplicate(0) as Node3D
		for c: Node in copy.get_children():
			copy.remove_child(c)
			c.queue_free()
		copy.visible = true
		copy.transform = Transform3D(Basis().scaled(Vector3.ONE * 0.2), Vector3(x, y, 0))
		if copy is GPUParticles3D:
			(copy as GPUParticles3D).emitting = true
		elif copy is CPUParticles3D:
			(copy as CPUParticles3D).emitting = true
		_rows[1].add_child(copy)
		_batch.append(copy)
		return
	var mat: Material = item["mat"]
	if mat == null:
		return
	visited[mat.get_instance_id()] = true
	for r in SETS.size():
		if bool((SETS[r] as Array)[2]) and not shadowed or int(item.get("row", r)) != r:
			continue
		var g: GeometryInstance3D
		var multi: Variant = item.get("multi")
		if multi is MultiMesh:
			var src_mm := multi as MultiMesh
			var mm := MultiMesh.new()
			mm.transform_format = src_mm.transform_format
			mm.use_colors = src_mm.use_colors
			mm.use_custom_data = src_mm.use_custom_data
			mm.mesh = _box
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D())
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			g = mmi
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = _box
			g = mi
		g.material_override = mat
		g.position = Vector3(x, y, 0)
		_rows[r].add_child(g)
		_batch.append(g)
