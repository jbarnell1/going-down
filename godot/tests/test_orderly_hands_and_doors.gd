# OWALL2: the Orderly goes over from walking to ducking on his way to a door and does not jump from the one to the other, and
# his hands and the arm that hangs stay out of the walls (client/orderly_view.gd _go_over, _spare_claws, _fold_arm).
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/orderly_view.gd")
const Entity = preload("res://sim/entity.gd")
const HeadRoom = preload("res://client/head_room.gd")
const Move = preload("res://sim/move.gd")
const Walls = preload("res://sim/walls.gd")
const Floor = preload("res://sim/floor.gd")
const Clinic = preload("res://sim/clinic.gd")
## As client/level.gd draws them.
const HALF_WALL := 0.07
const CLAWS := 0.5
## Half as wide as they spread.
const SPREAD := 0.06
const RUN := 3.8 / 60.0

## No wall is ever before his hands.
class NoHands extends HeadRoom:
	func ahead(_plan: Floor.FloorPlan, _level: int, _at: Vector2, _from: Vector2, _way: Vector2, _air: float) -> float:
		return 9.0

func _view(plan: Floor.FloorPlan, figures := "new") -> View:
	View.figures_override = figures
	var v := View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	View.figures_override = ""
	v.floor_plan = plan
	return v

func _pose(anim: String, at: float, x: float, z: float, yaw: float) -> Dictionary:
	return {"anim": anim, "animTime": at, "catch_active": false, "x": x, "y": 0.0, "z": z, "yaw": yaw, "level": 0}

static func _bone(v: View, bone: String) -> Transform3D:
	return v.skel.global_transform * v.skel.get_bone_global_pose(v.skel.find_bone(bone))

static func _tip(v: View, side: String) -> Vector3:
	var hand := _bone(v, "hand" + side)
	return hand.origin + hand.basis.y.normalized() * CLAWS

static func _all(v: View) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in v.skel.get_bone_count():
		out.append(v.skel.get_bone_global_pose(i))
	return out

static func _moved(a: Array[Transform3D], b: Array[Transform3D]) -> float:
	var most := 0.0
	for i in a.size():
		most = maxf(most, maxf(a[i].origin.distance_to(b[i].origin), 0.2 * a[i].basis.get_rotation_quaternion().angle_to(b[i].basis.get_rotation_quaternion())))
	return most

## The doors in walls that run north and south, with floor straight before and behind.
func _doors(plan: Floor.FloorPlan, most: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var s := float(plan.cell_size)
	for y in plan.height:
		for x in range(1, plan.width):
			if out.size() < most and Walls.west_edge(plan, 0, x, y) == Walls.DOOR and Floor.is_walkable(plan, 0, x, y) and Floor.is_walkable(plan, 0, x - 1, y):
				out.append(Vector2(x * s, (y + 0.5) * s))
	return out

func _spots(plan: Floor.FloorPlan, rng: RandomNumberGenerator, count: int, near: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	while out.size() < count:
		var at := Vector2(rng.randf_range(1.0, plan.width * plan.cell_size - 1.0), rng.randf_range(1.0, plan.height * plan.cell_size - 1.0))
		if Floor.is_walkable(plan, 0, floori(at.x / plan.cell_size), floori(at.y / plan.cell_size)):
			var clear := Move.wall_clearance(plan, 0, at.x, at.y)
			if clear >= near.x and clear <= near.y:
				out.append(at)
	return out

## What the rules say he does there, going.
static func _word(plan: Floor.FloorPlan, x: float, z: float) -> String:
	var body := Move.Body.new()
	body.x = x
	body.z = z
	body.level = 0
	return "duck" if Entity.near_door(plan, body) else "walk"

## How deep from `from` to `to` goes into a wall, seen from where he stands: 0 when it stays on his side.
static func _deep(plan: Floor.FloorPlan, on: Vector2, from: Vector2, to: Vector2) -> float:
	var s := float(plan.cell_size)
	var seg := Walls.segments_near(plan, 0, floori(on.x / s), floori(on.y / s))
	var most := 0.0
	for i in range(0, seg.size(), 4):
		var a := Vector2(seg[i], seg[i + 1])
		var b := Vector2(seg[i + 2], seg[i + 3])
		var c := 0 if a.x == b.x else 1
		if Walls.RAIL == (Walls.west_edge(plan, 0, roundi(a.x / s), floori((a.y + b.y) * 0.5 / s)) if c == 0 else Walls.north_edge(plan, 0, floori((a.x + b.x) * 0.5 / s), roundi(a.y / s))):
			continue
		var side := signf(on[c] - a[c])
		for k in 9:
			var p := from.lerp(to, k / 8.0)
			if p[1 - c] <= a[1 - c] or p[1 - c] >= b[1 - c]:
				continue
			if on[1 - c] > a[1 - c] and on[1 - c] < b[1 - c]:
				most = maxf(most, HALF_WALL + SPREAD - (p[c] - a[c]) * side)
			elif absf(p[c] - a[c]) < HALF_WALL + SPREAD:
				# From a doorway, past the end of it.
				most = maxf(most, SPREAD + minf(p[1 - c] - a[1 - c], b[1 - c] - p[1 - c]))
	return most

## Through a door at a run his head comes down over several steps and goes up again the same way.
func test_through_a_door_he_goes_down_step_by_step(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	for figures: String in ["new", "old"]:
		var v := _view(plan, figures)
		var most := 0.0
		var starts := {}
		var doors := _doors(plan, 12 if t.quick else 40)
		for k in doors.size():
			v.reset()
			v._stride = 0.37 * k
			var was := Vector3.INF
			var high := 0.0
			var low := INF
			var starts_at := 0.0
			for n in 64:
				var off := 2.0 - n * RUN
				v.set_held_hunt_strain(0.0, false, false, "hunting", 1.0, 30.0 + n / 60.0)
				v.show_pose(_pose(_word(plan, doors[k].x + off, doors[k].y), 0.1 + n / 60.0, doors[k].x + off, doors[k].y, PI / 2.0), true)
				var head := v.skel.get_bone_global_pose(v.skel.find_bone("head")).origin
				if n > 1:
					most = maxf(most, head.distance_to(was))
				if v.ducks > 0.0 and starts_at == 0.0:
					starts_at = off
				if absf(off) < 0.1:
					low = minf(low, head.y)
				if n < 4:
					high = maxf(high, head.y)
				was = head
			t.check(low < high - 0.5, "the %s one ducks in the doorway: %.2f, before it %.2f" % [figures, low, high])
			starts[snappedf(starts_at, 0.03)] = true
		t.note("%s figure: %d doors, at most %.3f m in a frame, begins at %s" % [figures, doors.size(), most, starts.keys()])
		t.check(doors.size() >= 10, "there are doors: %d" % doors.size())
		t.check(most < 0.26, "the %s head jumps %.3f m in a frame" % [figures, most])
		t.check(starts.size() >= 3, "he does not begin at the same spot each time: %s" % [starts.keys()])
		v.free()

## Who only runs past a door in the middle of a corridor does not bow to it.
func test_he_does_not_bow_to_a_door_he_runs_past(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var v := _view(plan)
	for door in _doors(plan, 12):
		for side: float in [-1.0, 1.0]:
			v.reset()
			for n in 50:
				v._stride = 0.13 * n
				v.show_pose(_pose("walk", 0.1, door.x + side, door.y - 1.6 + n * RUN, PI), true)
				t.check(v.ducks < 0.001, "%.2f ducked beside the door" % v.ducks)
	v.free()

## From walking to standing and back he does not change in one frame either.
func test_he_stops_and_starts_without_a_jump(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var v := _view(plan)
	var most := 0.0
	var took := {}
	for at in _spots(plan, rng, 30, Vector2(1.45, 9.0)):
		v.reset()
		v._stride = rng.randf_range(0.0, 9.0)
		v.set_watched(Vector3(at.x + 3.0, 1.65, at.y))
		var was: Array[Transform3D] = []
		var frames := 0
		for n in 60:
			v.set_held_hunt_strain(0.0, false, false, "hunting", 1.0, 30.0 + n / 60.0)
			v.show_pose(_pose("idle" if n >= 10 and n < 40 else "walk", 0.5 + n / 60.0, at.x, at.y, 1.0), true)
			var now := _all(v)
			if n > 0:
				for bone: String in ["head", "hand.L", "hand.R", "hips"]:
					var i := v.skel.find_bone(bone)
					most = maxf(most, now[i].origin.distance_to(was[i].origin))
			frames += int(v.stands > 0.0 and v.stands < 1.0 and n < 40)
			was = now
		took[frames] = true
	t.note("at most %.3f m in a frame, over %s frames" % [most, took.keys()])
	t.check(most < 0.17, "something of him jumps %.3f m in a frame" % most)
	t.check(took.size() >= 3, "he takes as long each time: %s" % [took.keys()])
	v.free()

## Stopped by a look half down, by a wall, on the way to standing: not a hair of him moves, and who comes late sees the same.
func test_stopped_on_the_way_he_keeps_still(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var v := _view(plan)
	var halfway := 0
	var most := 0.0
	var late := 0.0
	for door in _doors(plan, 12):
		for off: float in [1.3, 1.1, 0.95, 0.8]:
			v.reset()
			for n in 40:
				var held := n >= 12
				var at := off + RUN * maxi(0, 12 - n)
				v.set_held_hunt_strain(0.0, held, held, "hunting", 1.0, 30.0 + n / 60.0 + (1.0 if n > 25 else 0.0))
				v.set_watched(Vector3(door.x, 1.65, door.y))
				v.show_pose(_pose(_word(plan, door.x + at, door.y), 0.5 + minf(n, 12) / 60.0, door.x + at, door.y, PI / 2.0), true)
				if n == 12:
					halfway += int(v.ducks > 0.05 and v.ducks < 0.95)
					v.set_meta("was", _all(v))
				elif n > 12:
					most = maxf(most, _moved(v.get_meta("was"), _all(v)))
			var fresh := _view(plan)
			fresh._stride = v._stride
			fresh.set_watched(Vector3(door.x, 1.65, door.y))
			fresh.show_pose(_pose(_word(plan, door.x + off, door.y), 0.7, door.x + off, door.y, PI / 2.0), true)
			# His head may still be on its way out of the door frame, and his knees give for that (OWALL1).
			late = maxf(late, absf(fresh.ducks - v.ducks))
			fresh.free()
	t.note("%d stopped half ducked; moved %.5f, who comes late sees %.5f" % [halfway, most, late])
	t.check(halfway >= 10, "some are stopped half ducked: %d" % halfway)
	t.check(most < 0.0006, "held he moves %.4f" % most)
	t.check(late < 0.0006, "who comes late sees him %.4f more or less ducked" % late)
	# On the way from walking to standing the look holds him too.
	var spot := _spots(plan, RandomNumberGenerator.new(), 1, Vector2(1.45, 9.0))[0]
	v.reset()
	for n in 30:
		var held := n >= 6
		v.set_held_hunt_strain(0.0, held, held, "hunting", 1.0, 30.0 + n / 60.0)
		v.show_pose(_pose("walk" if n < 3 else "idle", 0.5, spot.x, spot.y, 1.0), true)
		if n == 6:
			t.check(v.stands > 0.05 and v.stands < 0.95, "stopped on the way to standing: %.2f" % v.stands)
			v.set_meta("was", _all(v))
		elif n > 6:
			t.check(_moved(v.get_meta("was"), _all(v)) < 0.0006, "held on the way to standing he moves")
	v.free()

## Near a wall the arm that hangs folds and the claws turn up or down: neither goes through, and the hands on the trolley keep
## their hold.
func test_his_hands_stay_on_his_side_of_the_wall(t: T) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for figures: String in ["new", "old"]:
		var plan := Clinic.generate_clinic("near-1", 1)
		var v := _view(plan, figures)
		var bare := _view(plan, figures)
		bare._head_room = NoHands.new()
		var ins := {}
		var spots := _spots(plan, rng, 100 if t.quick else 400, Vector2(0.45, 0.8))
		# In the middle of a doorway and along the wall, the claws on the trolley are by the frame.
		var ways: Array[float] = []
		for at in spots:
			ways.append(rng.randf_range(-PI, PI))
		for door in _doors(plan, 12 if t.quick else 40):
			for k in 16:
				spots.append(door + Vector2(rng.randf_range(-0.3, 0.3) if k % 4 > 1 else 0.0, 0.0))
				ways.append(PI * (k % 2) + rng.randf_range(-0.03, 0.03) * (1.0 if k % 4 < 2 else 20.0))
		for place in spots.size():
			var at := spots[place]
			var yaw := ways[place]
			var stride := rng.randf_range(0.0, 9.0)
			for alone: bool in [true, false]:
				for v2: View in [v, bare]:
					v2.reset()
					v2._stride = stride
					v2.set_watched(Vector3(at.x, 1.65, at.y) + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 3.0 if alone else null)
					v2.show_pose(_pose(_word(plan, at.x, at.y), 0.4, at.x, at.y, yaw), true)
					var on := Vector2(v2.skel.global_position.x, v2.skel.global_position.z)
					for side: String in [".L", ".R"]:
						var wrist := _bone(v2, "hand" + side).origin
						var tip := _tip(v2, side)
						var deep := _deep(plan, on, Vector2(wrist.x, wrist.z), Vector2(tip.x, tip.z))
						var key := "%s %s" % ["hangs" if alone and side == ".L" else "holds" + side, "as he is" if v2 == v else "without"]
						ins[key] = ins.get(key, 0) + int(deep > 0.03)
				for side: String in [".L", ".R"]:
					if side == ".R" or not alone:
						t.check(_bone(v, "hand" + side).origin.distance_to(_bone(bare, "hand" + side).origin) < 0.0005, "the %s hand keeps its hold" % side)
				t.check(v.trolley.global_position.distance_to(bare.trolley.global_position) < 0.0001, "the trolley stands where it stood")
		t.note("%s figure, %d places: in a wall %s" % [figures, spots.size(), ins])
		t.check(ins["hangs without"] > spots.size() / 10 and minf(ins["holds.L without"], ins["holds.R without"]) >= 8, "there are walls in the way: %s" % ins)
		t.check(ins["hangs as he is"] <= ins["hangs without"] / 8, "the arm that hangs goes into the wall: %s" % ins)
		for side: String in [".L", ".R"]:
			t.check(ins["holds%s as he is" % side] <= ins["holds%s without" % side] / 8, "the claws on the trolley go into the wall: %s" % ins)
		v.free()
		bare.free()

## Running along walls and turning there, his claws do not flick from one side to the other.
func test_his_claws_turn_without_a_jump(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var v := _view(plan)
	var bare := _view(plan)
	bare._head_room = NoHands.new()
	var most := 0.0
	for k in 60 if t.quick else 240:
		var at := _spots(plan, rng, 1, Vector2(0.45, 0.9))[0]
		var yaw := rng.randf_range(-PI, PI)
		var spin := rng.randf_range(-5.0, 5.0)
		var alone := k % 2 == 0
		var was := {}
		for v2: View in [v, bare]:
			v2.reset()
		for n in 40:
			var on := at + Vector2(-sin(yaw), -cos(yaw)) * RUN
			if Move.wall_clearance(plan, 0, on.x, on.y) > 0.4:
				at = on
			yaw += spin / 60.0
			for side: String in [".L", ".R"]:
				var by: Array[float] = []
				for v2: View in [v, bare]:
					if side == ".L":
						v2.set_watched(Vector3(at.x + 3.0, 1.65, at.y) if alone else null)
						v2.set_held_hunt_strain(0.0, false, false, "hunting", 1.0, 30.0 + n / 60.0)
						v2.show_pose(_pose(_word(plan, at.x, at.y), 0.4, at.x, at.y, yaw), true)
					var hand := v2.skel.get_bone_global_pose(v2.skel.find_bone("hand" + side))
					var tip := hand.origin + hand.basis.y.normalized() * CLAWS
					var key := "%s %s" % [side, v2 == v]
					by.append(tip.distance_to(was.get(key, tip)))
					was[key] = tip
				if n > 1:
					most = maxf(most, by[0] - by[1])
	t.note("at most %.3f m more in a frame than without a wall" % most)
	t.check(most < 0.28, "his claws jump %.3f m in a frame" % most)
	v.free()
	bare.free()

## Thrown out from under a look he keeps the way he went, upright or ducked, whatever door is by; let go again he goes over
## to what belongs there step by step.
func test_thrown_to_a_door_he_stays_as_he_was(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var v := _view(plan)
	for door in _doors(plan, 8):
		v.reset()
		var was := 0.0
		for n in 70:
			var held := n >= 10 and n < 50
			var shove := clampf((n - 20) / 15.0, 0.0, 1.0) if n < 36 else 0.0
			var off := 1.9 - 1.5 * clampf((n - 20) / 15.0, 0.0, 1.0)
			v.set_held_hunt_strain(0.0, held, held, "hunting", 1.0, 30.0 + n / 60.0)
			v.set_shove(shove, "hunting", Vector2(-1.0, 0.0))
			v.show_pose(_pose("walk" if n < 50 else "duck", 0.5, door.x + off, door.y, PI / 2.0), true)
			if held:
				t.check(v.ducks == was, "held he goes from %.2f to %.2f ducked" % [was, v.ducks])
			elif n > 0:
				t.check(absf(v.ducks - was) < 0.25, "let go he goes from %.2f to %.2f ducked in a frame" % [was, v.ducks])
			was = v.ducks
		t.check(was == 1.0, "and then he ducks: %.2f" % was)
	v.free()

## Who sees him for the first time where a throw left him sees what the rules say he does, whatever door is by.
func test_first_seen_he_does_what_the_rules_say(t: T) -> void:
	var plan := Clinic.generate_clinic("near-1", 1)
	var v := _view(plan)
	for door in _doors(plan, 8):
		for anim: String in ["walk", "duck"]:
			for off: float in [0.2, 1.9]:
				v.reset()
				v.show_pose(_pose(anim, 0.5, door.x + off, door.y, PI / 2.0), true)
				t.check(v.ducks == float(anim == "duck"), "%s %.1f m from a door: %.2f ducked" % [anim, off, v.ducks])
	v.free()
