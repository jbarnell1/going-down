# OWALL1: where there is no room for his head the Orderly draws it in (client/orderly_view.gd _draw_in, client/head_room.gd).
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/orderly_view.gd")
const HeadRoom = preload("res://client/head_room.gd")
const Move = preload("res://sim/move.gd")
const Entity = preload("res://sim/entity.gd")
const Walls = preload("res://sim/walls.gd")
const Floor = preload("res://sim/floor.gd")
const Clinic = preload("res://sim/clinic.gd")
## As client/level.gd draws them.
const HALF_WALL := 0.07
const LINTEL := 2.1

## Walls that are nowhere near: what he would look like without any of this.
class Open extends HeadRoom:
	func between(_plan: Floor.FloorPlan, _level: int, _at: Vector2, _head: Vector2, _by := Vector2.ZERO) -> Vector2:
		return Vector2(9.0, 9.0)

func _view(plan: Floor.FloorPlan, figures := "new") -> View:
	View.figures_override = figures
	var v := View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	View.figures_override = ""
	v.floor_plan = plan
	return v

func _pose(anim: String, at: float, x: float, z: float, yaw: float) -> Dictionary:
	return {"anim": anim, "animTime": at, "catch_active": anim == "bend", "x": x, "y": 0.0, "z": z, "yaw": yaw, "level": 0}

## What the rules say he does there, going.
static func _word(plan: Floor.FloorPlan, x: float, z: float) -> String:
	var body := Move.Body.new()
	body.x = x
	body.z = z
	body.level = 0
	return "duck" if Entity.near_door(plan, body) else "walk"

## The outside of the head (every vertex that hangs on a head bone first of all, one for each 4 cm), in the head bone's space.
func _skull(v: View) -> PackedVector3Array:
	var out := PackedVector3Array()
	var head := v.skel.find_bone("head")
	var seen := {}
	for m: MeshInstance3D in v.model.find_children("*", "MeshInstance3D", true, false):
		if m.skin == null:
			continue
		for s in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var n := bones.size() / vs.size()
			for i in vs.size():
				var most := i * n
				for k in n:
					if weights[i * n + k] > weights[most]:
						most = i * n + k
				var bind := bones[most]
				var bone := m.skin.get_bind_bone(bind)
				if bone < 0:
					bone = v.skel.find_bone(m.skin.get_bind_name(bind))
				if bone != head:
					continue
				var p := m.skin.get_bind_pose(bind) * vs[i]
				var key := Vector3i((v.skel.get_bone_global_rest(head).basis * p / 0.04).round())
				if not seen.has(key):
					seen[key] = true
					out.append(p)
	return out

static func _bones(v: View) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in v.skel.get_bone_count():
		out.append(v.skel.get_bone_global_pose(i))
	return out

## To half a millimetre and a tenth of a degree: the arms' last steps round off differently from one call to the next.
static func _same(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.0005 and a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()) < 0.002

static func _walls_near(plan: Floor.FloorPlan, x: float, z: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var s := float(plan.cell_size)
	var seg := Walls.segments_near(plan, 0, floori(x / s), floori(z / s))
	for i in range(0, seg.size(), 4):
		var a := Vector2(seg[i], seg[i + 1])
		var b := Vector2(seg[i + 2], seg[i + 3])
		if Walls.RAIL in [Walls.west_edge(plan, 0, roundi(a.x / s), floori((a.y + b.y) * 0.5 / s)) if a.x == b.x else Walls.north_edge(plan, 0, floori((a.x + b.x) * 0.5 / s), roundi(a.y / s))]:
			continue
		out.append(Rect2(a, b - a).grow_individual(HALF_WALL if a.x == b.x else 0.0, HALF_WALL if a.y == b.y else 0.0, HALF_WALL if a.x == b.x else 0.0, HALF_WALL if a.y == b.y else 0.0))
	return out

## How many of the head's points are in a wall, or on the other side of one.
static func _in_walls(v: View, skull: PackedVector3Array, walls: Array[Rect2]) -> int:
	var to := v.skel.global_transform * v.skel.get_bone_global_pose(v.skel.find_bone("head"))
	var on := Vector2(v.skel.global_position.x, v.skel.global_position.z)
	var n := 0
	for p in skull:
		var at := to * p
		for w in walls:
			if w.has_point(Vector2(at.x, at.z)):
				n += 1
				break
			var long := Vector2(w.size.x if w.size.x > w.size.y else 0.0, w.size.y if w.size.y >= w.size.x else 0.0) * 0.5
			if Geometry2D.segment_intersects_segment(on, Vector2(at.x, at.z), w.get_center() - long, w.get_center() + long) != null:
				n += 1
				break
	return n

func _spots(plan: Floor.FloorPlan, rng: RandomNumberGenerator, count: int, near: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	while out.size() < count:
		var at := Vector2(rng.randf_range(1.0, plan.width * plan.cell_size - 1.0), rng.randf_range(1.0, plan.height * plan.cell_size - 1.0))
		if not Floor.is_walkable(plan, 0, floori(at.x / plan.cell_size), floori(at.y / plan.cell_size)):
			continue
		var clear := Move.wall_clearance(plan, 0, at.x, at.y)
		if clear >= near.x and clear <= near.y:
			out.append(at)
	return out

## Any place near a wall, any way round, at rest and straining to either side, on both figures: no head in a wall.
func test_his_head_stays_out_of_the_walls(t: T) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for figures: String in ["new", "old"]:
		var poses := 0
		var through := 0
		var drew := 0
		for k in 2 if t.quick else 6:
			var plan := Clinic.generate_clinic("near-%d" % k, 1)
			var v := _view(plan, figures)
			var skull := _skull(v)
			t.check(skull.size() > 60, "the %s head has an outside: %d points" % [figures, skull.size()])
			for at in _spots(plan, rng, 60 if t.quick else 150, Vector2(0.35, 0.8)):
				var yaw := rng.randf_range(-PI, PI)
				var stride := rng.randf()
				var walls := _walls_near(plan, at.x, at.y)
				for pull: float in [0.0, 1.0, -1.0]:
					v.reset()
					v._stride = stride
					v.set_held_hunt_strain(absf(pull), true, true, "hunting", pull, 20.0)
					v.show_pose(_pose("walk", 0.4, at.x, at.y, yaw), true)
					poses += 1
					drew += int(v.drawn_in > 0.0)
					through += int(_in_walls(v, skull, walls) > 1)
			v.free()
		t.note("%s figure: %d of %d poses with the head in a wall, drawn in %d times" % [figures, through, poses, drew])
		t.check(through <= poses / 100, "the %s head is in a wall in %d of %d poses" % [figures, through, poses])
		t.check(drew > poses / 10, "and it had to be drawn in for that (%d)" % drew)

## Away from walls nothing of him is changed, and near them only from the hips up, and nothing of the place, the trolley or
## the bend over somebody.
func test_only_his_back_and_head_and_only_near_a_wall(t: T) -> void:
	var plan := Clinic.generate_clinic("near-0", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var v := _view(plan)
	var near := 0
	var folds := 0
	for at in _spots(plan, rng, 80, Vector2(0.35, 1.0)):
		var yaw := rng.randf_range(-PI, PI)
		for anim: String in ["walk", "bend", "reach"]:
			var p := _pose(anim, 0.6, at.x, at.y, yaw)
			v.reset()
			# Looked at, so his left arm hangs and does not take hold of the trolley.
			v.set_watched(Vector3(1.0, 1.65, 1.0))
			v.show_pose(p, true)
			if anim != "walk":
				t.check(v.drawn_in == 0.0, "the end of the reach and the bend are as they were")
				continue
			if v.drawn_in == 0.0:
				continue
			near += 1
			var place := v.transform
			var cart := v.trolley.transform
			var with := _bones(v)
			# The same with no wall for his head.
			v.reset()
			v.set_watched(Vector3(1.0, 1.65, 1.0))
			v._head_room._from.clear()
			v._head_room._to.clear()
			v.show_pose(p, true)
			t.check(v.drawn_in == 0.0, "the walls are out of the way")
			t.check(v.transform == place and _same(v.trolley.transform, cart), "he and the trolley stand where they stood")
			var without := _bones(v)
			var face := with[v.skel.find_bone("head")].basis.get_rotation_quaternion().angle_to(without[v.skel.find_bone("head")].basis.get_rotation_quaternion())
			t.check(face < 0.02, "his face looks where it looked: %.3f" % face)
			var arm := with[v.skel.find_bone("upperarm.L")].basis.get_rotation_quaternion().angle_to(without[v.skel.find_bone("upperarm.L")].basis.get_rotation_quaternion())
			t.check(arm < 0.02, "the arm that hangs, hangs as it did: %.3f" % arm)
			# Beside a doorway his knees give, or his cap would be in the lintel: the feet slide a little for that, on the floor.
			var gives := with[v.skel.find_bone("hips")].origin.distance_to(without[v.skel.find_bone("hips")].origin) > 0.001
			folds += int(gives)
			for bone: String in ["foot.L", "foot.R"]:
				var slid := with[v.skel.find_bone(bone)].origin - without[v.skel.find_bone(bone)].origin
				t.check(slid.length() < (0.13 if gives else 0.001) and absf(slid.y) < 0.02, "%s slides %s" % [bone, slid])
			v._head_room._cell = Vector3i(-1, -1, -1)
	t.check(near > 15, "%d near ones" % near)
	t.check(folds < near / 2, "his knees give in %d of %d" % [folds, near])
	for at in _spots(plan, rng, 20, Vector2(1.45, 9.0)):
		v.show_pose(_pose("walk", 0.6, at.x, at.y, rng.randf_range(-PI, PI)), true)
		t.check(v.drawn_in == 0.0, "out in a room he is as he was")
	v.free()

## Held by a look he keeps still to the bit, whatever the clock says, and somebody who comes now sees him as everybody does.
func test_held_near_a_wall_he_keeps_still(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var near := 0
	var v := _view(plan)
	for at in _spots(plan, rng, 40, Vector2(0.35, 0.7)):
		var yaw := rng.randf_range(-PI, PI)
		v.reset()
		v.floor_plan = plan
		# He comes there, and has stood a moment.
		for k in 9:
			var left := maxi(0, 5 - k)
			v.set_held_hunt_strain(0.0, false, false, "hunting", 1.0, 19.0 + 0.1 * k)
			v.show_pose(_pose(_word(plan, at.x + 0.02 * left, at.y), 0.1 * mini(k, 5), at.x + 0.02 * left, at.y, yaw + 0.05 * left), true)
		if v.drawn_in == 0.0:
			continue
		near += 1
		var held := _bones(v)
		for k in 30:
			v.set_held_hunt_strain(0.0, true, true, "hunting", 1.0, 20.0 + k / 30.0)
			v.show_pose(_pose(_word(plan, at.x, at.y), 0.5, at.x, at.y, yaw), true)
		var now := _bones(v)
		var fresh := _view(plan)
		fresh._stride = v._stride
		fresh.show_pose(_pose(_word(plan, at.x, at.y), 0.5, at.x, at.y, yaw), true)
		var theirs := _bones(fresh)
		fresh.free()
		for i in held.size():
			t.check(_same(now[i], held[i]), "held, %s moved" % v.skel.get_bone_name(i))
			t.check(_same(theirs[i], held[i]), "who comes late sees %s elsewhere" % v.skel.get_bone_name(i))
	t.check(near > 8, "%d near ones" % near)
	v.free()

## Along a wall he does not tremble, and round the end of one his head comes in and goes out again without a jump.
func test_it_comes_and_goes_smoothly(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var v := _view(plan)
	var most := 0.0
	var turns := 0
	var drew := 0
	for at in _spots(plan, rng, 25 if t.quick else 80, Vector2(0.5, 1.1)):
		var from := rng.randf_range(-PI, PI)
		var was := -1.0
		var way := 0.0
		# Round on the spot, a degree at a time.
		for k in 360:
			v.reset()
			v._stride = 0.3
			v.show_pose(_pose("walk", 0.4, at.x, at.y, from + deg_to_rad(k)), true)
			drew += int(v.drawn_in > 0.0)
			if was >= 0.0:
				var by := v.drawn_in - was
				most = maxf(most, absf(by))
				if absf(by) > 0.002:
					turns += int(signf(by) != way and way != 0.0)
					way = signf(by)
			was = v.drawn_in
	t.note("at most %.3f m for a degree, %d turns in %d frames drawn in" % [most, turns, drew])
	t.check(drew > 500, "he had to draw it in")
	t.check(most < 0.06, "the head jumps %.3f m for one degree" % most)
	t.check(turns < drew / 25, "it goes to and fro %d times in %d frames" % [turns, drew])
	v.free()

## The brace stays what tells of a throw: with his head drawn in he still wrings it to that side, and it shudders.
func test_the_brace_still_shows_at_a_wall(t: T) -> void:
	var plan := Clinic.generate_clinic("near-0", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var v := _view(plan)
	var near := 0
	var small := 0
	for at in _spots(plan, rng, 120, Vector2(0.4, 0.7)):
		var yaw := rng.randf_range(-PI, PI)
		var tops: Array[Vector3] = []
		for pull: float in [0.0, 1.0, -1.0]:
			v.reset()
			v._stride = 0.3
			v.set_held_hunt_strain(absf(pull), true, true, "hunting", pull, 20.0)
			v.show_pose(_pose("walk", 0.4, at.x, at.y, yaw), true)
			if pull == 0.0 and v.drawn_in < 0.1:
				break
			tops.append(v.skel.get_bone_global_pose(v.skel.find_bone("head_end")).origin)
		if tops.size() < 3:
			continue
		near += 1
		small += int(tops[1].distance_to(tops[0]) < 0.18 or tops[2].distance_to(tops[0]) < 0.18 or tops[1].distance_to(tops[2]) < 0.4)
	t.check(near > 15, "%d near ones" % near)
	t.check(small <= near / 20, "in %d of %d the brace is hardly to be seen" % [small, near])
	v.free()

## Running round corners and door frames, standing or ducking, and stopped by a look at any moment of it: no jump of his head
## that his own run does not make, none when he is stopped, and from then on not a hair of movement.
func test_running_past_a_corner_and_stopped_on_the_way(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	var v := _view(plan)
	var bare := _view(plan)
	bare._head_room = Open.new()
	var skull := _skull(v)
	var most := 0.0
	var stop := 0.0
	var creeps := 0.0
	var drew := 0
	var walled := 0
	var passes := 0
	var low := INF
	var bare_low := INF
	var runs := 60 if t.quick else 240
	for k in runs:
		var at := _spots(plan, rng, 1, Vector2(0.5, 0.9))[0]
		var anim := "walk" if k % 3 == 0 else "duck"
		var yaw := rng.randf_range(-PI, PI)
		var spin := rng.randf_range(-5.0, 5.0)
		var stops := rng.randi_range(4, 30)
		var was := [Vector3.INF, Vector3.INF]
		for v2: View in [v, bare]:
			v2.reset()
		for n in 42:
			var held := n >= stops
			if not held:
				var on := at + Vector2(-sin(yaw), -cos(yaw)) * (4.0 / 60.0)
				if Move.wall_clearance(plan, 0, on.x, on.y) > 0.4:
					at = on
				yaw += spin / 60.0
			var now: Array[Vector3] = []
			for v2: View in [v, bare]:
				# In some the picture hangs for a second while he is held.
				v2.set_held_hunt_strain(0.0, held, held, "hunting", 1.0, 50.0 + n / 60.0 + float(k % 2 == 0 and n > stops + 3))
				v2.show_pose(_pose(anim, 0.4, at.x, at.y, yaw), true)
				now.append(v2.skel.get_bone_global_pose(v2.skel.find_bone("head")).origin)
			low = minf(low, v.skel.get_bone_global_pose(v.skel.find_bone("hips")).origin.y)
			bare_low = minf(bare_low, bare.skel.get_bone_global_pose(bare.skel.find_bone("hips")).origin.y)
			if n > 0:
				var by := now[0].distance_to(was[0]) - now[1].distance_to(was[1])
				if n < stops:
					most = maxf(most, by)
				elif n == stops:
					stop = maxf(stop, by)
				else:
					creeps = maxf(creeps, now[0].distance_to(was[0]))
			drew += int(v.drawn_in > 0.0)
			# The first moment of it he was put there, and had no time to see it coming.
			if n >= 15 and not held:
				passes += int(_in_walls(v, skull, _walls_near(plan, at.x, at.y)) > 1)
			was = [now[0], now[1]]
		walled += int(_in_walls(v, skull, _walls_near(plan, at.x, at.y)) > 1)
	t.note("at most %.3f m more in a frame than his run makes, %.3f when stopped, %.5f after; in a wall for %d frames on the way and after %d of %d stops; hips down to %.2f m, %.2f without" % [most, stop, creeps, passes, walled, runs, low, bare_low])
	t.check(drew > runs * 10, "he had to draw it in: %d" % drew)
	t.check(most < 0.12, "his head jumps %.3f m in a frame" % most)
	t.check(stop < 0.02, "it jumps %.3f m when a look stops him" % stop)
	t.check(creeps < 0.0005, "it creeps %.4f m a frame under the look" % creeps)
	t.check(walled <= runs / 20, "stopped on the way he has it in a wall %d times of %d" % [walled, runs])
	t.check(low > bare_low - 0.08, "his hips come down to %.2f m, without this to %.2f" % [low, bare_low])
	v.free()
	bare.free()

## Round a door frame at a run, from along the wall: he begins to draw his head in before he is there, so that it does not
## pass through the frame on the way, and a look that stops him there finds him as he would stand.
func test_he_sees_the_door_frame_coming(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var s := float(plan.cell_size)
	var v := _view(plan)
	var placed := _view(plan)
	var skull := _skull(v)
	var late := 0
	var runs := 0
	var frames := 0
	var through := 0
	for y in plan.height:
		for x in range(1, plan.width):
			if Walls.west_edge(plan, 0, x, y) != Walls.DOOR or runs >= (40 if t.quick else 160):
				continue
			var door := Vector2(x * s, (y + 0.5) * s)
			for from: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
				var at := door + from * Vector2(0.55, 1.5)
				if not Floor.is_walkable(plan, 0, floori(at.x / s), floori(at.y / s)) or Move.wall_clearance(plan, 0, at.x, at.y) < 0.4:
					continue
				runs += 1
				v.reset()
				var yaw := atan2(0.0, from.y)
				for n in 50:
					var to := door + Vector2(from.x * 0.45, 0.0) if absf(at.y - door.y) > 0.05 else door - Vector2(from.x, 0.0)
					at = at.move_toward(to, 4.0 / 60.0)
					yaw = rotate_toward(yaw, atan2(at.x - to.x, at.y - to.y), 5.0 / 60.0) if at != to else yaw
					v.set_held_hunt_strain(0.0, false, false, "hunting", 1.0, 50.0 + n / 60.0)
					v.show_pose(_pose("duck", 0.4, at.x, at.y, yaw), true)
					# He was put there in the first frame, and had no time yet.
					if n > 8:
						frames += 1
						placed.reset()
						placed.show_pose(_pose("duck", 0.4, at.x, at.y, yaw), true)
						late += int(placed.drawn_in - v.drawn_in > 0.05)
						through += int(_in_walls(v, skull, _walls_near(plan, at.x, at.y)) > 1)
	t.note("%d runs, %d of %d frames with the head in the frame, %d with it not yet as far in as it belongs" % [runs, through, frames, late])
	t.check(runs >= 20, "there are doorways to run through: %d" % runs)
	t.check(through <= frames / 100, "his head passes through the door frame in %d of %d frames" % [through, frames])
	t.check(late <= frames / 50, "he draws it in too late in %d of %d frames" % [late, frames])
	v.free()
	placed.free()
