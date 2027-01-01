# OH1: what the Orderly does over somebody he caught (client/orderly_bent.gd, client/bent.gd, client/orderly_view.gd).
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/orderly_view.gd")
const Bent = preload("res://client/orderly_bent.gd")
const TempTest = preload("res://tests/test_temp_animation.gd")
const Second = preload("res://tests/prop_second_orderly.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const Clinic = preload("res://sim/clinic.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")

const SEEDS: Array[String] = ["oh1-a", "oh1-b", "oh1-c", "oh1-d", "oh1-e"]
const JOINTS: Array[String] = ["spine", "spine1", "spine2", "clavicle.L", "clavicle.R", "neck", "head"]

func _view() -> View:
	var v := View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	return v

func _pose(anim: String, at: float, catching := false, x := 0.0) -> Dictionary:
	return {"anim": anim, "animTime": at, "catch_active": catching, "x": x, "y": 0.0, "z": 0.0, "yaw": PI}

static func _bend_of(seed: String, at := 100.0) -> Bent:
	var b := Bent.new()
	b.begin(seed, "p1", at)
	# A view without a floor has no seed: it goes on with these draws.
	b._seed = ""
	return b

static func _bone(v: View, name: String) -> Transform3D:
	return v.skel.get_bone_global_pose(v.skel.find_bone(name))

static func _head(v: View) -> Quaternion:
	return _bone(v, "head").basis.orthonormalized().get_rotation_quaternion()

static func _joints(v: View) -> String:
	var out := PackedStringArray()
	for i in v.skel.get_bone_count():
		out.append(str(v.skel.get_bone_pose(i)))
	return "|".join(out)

## As the view of somebody who gets everything from a host: `they` is where the caught player lies, in his own space.
static func _show(v: View, b: Bent, at: float, they: Variant = null) -> void:
	v.bent_over = b
	b.step(at, -1.0)
	b.to_player = b.look_at_time(at) if they != null else 0.0
	b.there = they if they != null else Vector2.ZERO
	b.close = b.over_them(at, b.there.length()) if they != null else 0.0
	b.lies = 1.0 if they != null else 0.0
	b.beneath = b.there
	b.lately.clear()
	if they != null:
		b.lately.append([they, 1.0])
	if they == null or b.fell == Vector2.INF:
		b.fell = they if they != null else Vector2.INF
	v.show_pose({"anim": "bend", "animTime": at, "catch_active": true, "x": 0.0, "y": 0.0, "z": 0.0, "yaw": PI}, true)


## Some of the points of his mesh, each with the bones it hangs on: [point, [skin bind, weight] and so on].
static func _points(v: View, every: int) -> Array:
	var mesh: MeshInstance3D = v.find_child("Orderly", true, false)
	var out := []
	for s in mesh.mesh.get_surface_count():
		var a := mesh.mesh.surface_get_arrays(s)
		var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var per: int = a[Mesh.ARRAY_BONES].size() / at.size()
		for i in range(0, at.size(), every):
			var on := []
			for k in per:
				if a[Mesh.ARRAY_WEIGHTS][i * per + k] > 0.02:
					on.append([int(a[Mesh.ARRAY_BONES][i * per + k]), float(a[Mesh.ARRAY_WEIGHTS][i * per + k])])
			out.append([at[i], on])
	return out

## How near the nearest of those points is to `eye` (m), as he is drawn now.
static func _nearest(v: View, points: Array, eye: Vector3) -> float:
	var skin: Skin = (v.find_child("Orderly", true, false) as MeshInstance3D).skin
	var to := v.global_transform.affine_inverse() * v.skel.global_transform
	var at: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		at.append(to * v.skel.get_bone_global_pose(b if b >= 0 else v.skel.find_bone(skin.get_bind_name(i))) * skin.get_bind_pose(i))
	var best := INF
	for p: Array in points:
		var q := Vector3.ZERO
		var sum := 0.0
		for on: Array in p[1]:
			q += (at[on[0]] * (p[0] as Vector3)) * float(on[1])
			sum += on[1]
		best = minf(best, (q / sum).distance_squared_to(eye))
	return sqrt(best)

## Nothing of him is at the eyes of whoever he caught, from the end of their own scene on, wherever they fell and however he
## comes up: a player's camera draws nothing nearer than its near plane, and would show him cut open. Its corners are 9 cm off.
func test_nothing_of_his_is_at_their_eyes(t: T) -> void:
	var keep := View.figures_override
	for figure: String in ["new", "old"]:
		View.figures_override = figure
		var v := _view()
		var points := _points(v, 9 if figure == "new" else 5)
		t.check(points.size() > 2000, "%s figure: %d points of his mesh" % [figure, points.size()])
		var falls: Array[Vector2] = [Vector2(0.0, 0.6), Vector2(0.03, 0.6), Vector2(-0.03, 0.6), Vector2(0.0, 0.45), Vector2(0.05, 0.1), Vector2(-0.2, 0.3), Vector2(0.3, 0.6), Vector2(-0.3, 1.1)]
		# The last ones crawl off at once: to a side, past his arm, and straight ahead.
		var off: Array[Vector2] = []
		off.resize(falls.size())
		for way: Vector2 in [Vector2(0.6, 0.0), Vector2(-0.6, 0.0), Vector2(0.3, 0.52), Vector2(0.0, 0.6)]:
			falls.append(Vector2(0.0, 0.6))
			off.append(way)
		for i in falls.size():
			var near := INF
			var when := 0.0
			for n in (1 if t.quick else 4):
				var b := _bend_of("eyes-%d" % n, 100.0 + i)
				var at := 0.75
				while at < 3.0:
					var they := falls[i] + off[i] * maxf(0.0, at - 1.0)
					_show(v, b, at, they)
					var d := _nearest(v, points, Vector3(they.x, 0.45, they.y))
					if d < near:
						near = d
						when = at
					at += 0.05 if t.quick else 0.025
			t.check(near > 0.1, "%s figure, they at %s, off by %s: nothing of him nearer than %.1f cm (at %.2f s)" % [figure, falls[i], off[i], near * 100.0, when])
		v.free()
	View.figures_override = keep

## To kneel clear of them he needs room behind him: his figure never goes into a wall for it, only where his own place is so
## near one that it is there already.
func test_he_does_not_kneel_into_a_wall(t: T) -> void:
	var v := _view()
	var plan: Floor.FloorPlan = Second.start("oh1-wall", ["p0"] as Array[String], 1, false)[1].plan
	v.floor_plan = plan
	var steps := Floor.distances_from(plan, plan.landing)
	var back := 0
	var aside := 0
	for i in steps.size():
		if steps[i] < 1 or i % (7 if t.quick else 2) != 0:
			continue
		var at := Move.body_at_cell(plan, Floor.pos_from_index(plan, i))
		for turn in 4:
			for with_back_to_it: bool in [false, true]:
				var yaw := turn * PI / 2.0
				var on := Vector2(at.x, at.z)
				var behind := Vector2(sin(yaw), cos(yaw)) * 0.05
				for k in 60:
					if with_back_to_it and Move.wall_clearance(plan, at.level, on.x + behind.x, on.y + behind.y) > 0.5:
						on += behind
				if Move.wall_clearance(plan, at.level, on.x, on.y) < 0.45:
					continue
				var b := _bend_of("wall")
				b._seed = str(plan.seed)
				b.step(3.0, -1.0)
				b.fell = Vector2(0.0, 0.3)
				b.beneath = b.fell
				b.lies = 1.0
				b.close = 1.0
				v.bent_over = b
				v.show_pose({"anim": "bend", "animTime": 3.0, "catch_active": true, "x": on.x, "y": at.y, "z": on.y, "yaw": yaw, "level": at.level}, true)
				var is_at := v.global_transform * v.model.position
				t.check(Move.wall_clearance(plan, at.level, is_at.x, is_at.z) > 0.39, "cell %d, turn %d, his back to it %s: clear of the walls" % [i, turn, with_back_to_it])
				if absf(v._knelt.x) < 0.01:
					back += 1
				else:
					aside += 1
	t.check(back > 30 and aside > 30, "he gave way straight back %d times, and %d times to a side" % [back, aside])
	v.free()

## He comes up off them sooner or later, slower or quicker, more or less far and to either side; and nobody sees him jump,
## from the catch on, nor when they crawl away from under him or are no longer there.
func test_he_comes_up_off_them_another_way_each_time(t: T) -> void:
	var begins: Array[float] = []
	var takes: Array[float] = []
	var ups: Array[float] = []
	var sides := [0, 0]
	for i in 60:
		var b := _bend_of("up", 100.0 + i * 7.3)
		begins.append(b._rise_at)
		takes.append(b._room_s)
		ups.append(b.over_them(9.0, 0.6) - b.over_them(0.0, 0.6))
		sides[0 if b.lean < 0.0 else 1] += 1
		t.check(b.over_them(Bent.START_S, 0.6) >= 0.9, "never further down on them than that")
	for row: Array in [[begins, 1.0, "begins"], [takes, 1.0, "takes"], [ups, 0.25, "goes up"]]:
		row[0].sort()
		t.check(row[0][-1] - row[0][0] > row[1], "%s: from %.2f to %.2f" % [row[2], row[0][0], row[0][-1]])
	t.check(mini(sides[0], sides[1]) > 15, "to either side (%s)" % [sides])
	for figure: String in ["new", "old"]:
		var keep := View.figures_override
		View.figures_override = figure
		for how: String in ["lies there", "crawls off to a side", "crawls off ahead", "is gone"]:
			for n in 3:
				# Just as the host would say it, a snapshot every twentieth of a second; only the draws of his head are left out.
				var v := _view()
				var b := Lies.new()
				b.begin("jump-%d" % n, "p1", 100.0)
				b._seed = ""
				v.bent_over = b
				var last := {}
				var jump := {"head": 0.0, "hand.L": 0.0, "hand.R": 0.0, "hips": 0.0}
				var when := {}
				for k in 360:
					var at := k / 60.0
					var gone := maxf(0.0, at - 1.0) * 0.6
					var they: Vector2 = Vector2(0.02, 0.6) + {"crawls off to a side": Vector2(0.8, 0.6) * gone, "crawls off ahead": Vector2(0.0, gone)}.get(how, Vector2.ZERO)
					if k % 3 == 0:
						b._seen[100.0 + at - 0.001] = [false, they, how != "is gone" or at < 2.0, true]
					v._at = 100.0 + at
					v.show_pose(_pose("bend", at, true), true)
					for what: String in jump:
						var now := v.model.position + _bone(v, what).origin
						if at > 1.0 and now.distance_to(last[what]) > jump[what]:
							jump[what] = now.distance_to(last[what])
							when[what] = at
						last[what] = now
				for what: String in jump:
					t.check(jump[what] < 0.05, "%s figure, whoever he caught %s: no jump of his %s (%.1f cm in a frame at %.2f s)" % [figure, how, what, jump[what] * 100.0, when.get(what, 0.0)])
				v.free()
		View.figures_override = keep

class Lies extends Bent:
	func head_at(_t: float) -> Vector4:
		return Vector4.ZERO

## No beat: over thirty seconds no shift in time lays his head's way, his breath or his shoulders over themselves.
func test_there_is_no_beat_to_learn(t: T) -> void:
	for seed in SEEDS:
		var b := _bend_of(seed)
		var v := _view()
		var ways := {"head": [] as Array[Vector3], "breath": [] as Array[Vector3], "shoulders": [] as Array[Vector3]}
		for k in 601:
			var at := 1.25 + k * 0.05
			_show(v, b, at, Vector2(0.2, 1.1))
			(ways["head"] as Array[Vector3]).append(_bone(v, "head").origin + _head(v) * Vector3.BACK * 0.2)
			(ways["breath"] as Array[Vector3]).append(Vector3(b.breath, 0.0, 0.0))
			(ways["shoulders"] as Array[Vector3]).append(b.shoulders)
		for what: String in ways:
			var fit := TempTest._repeats(ways[what])
			t.check(fit < 0.6, "%s: no beat in his %s (%.2f)" % [seed, what, fit])
		v.free()
	var nod: Array[Vector3] = []
	for k in 601:
		nod.append(Vector3(0.0, 0.5 - 0.5 * cos(k * 0.05 * TAU * 1.4), 0.0))
	t.check(TempTest._repeats(nod) > 0.95, "a steady nod would be found")
	t.check(_bend_of(SEEDS[0], 163.4).head_at(20.0) != _bend_of(SEEDS[0]).head_at(20.0), "the next catch on the same floor is another")


## He smells along the floor, sinks, is wrenched round and shudders; the lengths of the pauses are all over; and when he
## freezes not a joint of him moves, for four seconds and more.
func test_his_moves_and_his_stillness(t: T) -> void:
	var kinds := {}
	var pauses: Array[float] = []
	var longest := 0.0
	for seed in SEEDS:
		var b := _bend_of(seed)
		b.head_at(90.0)
		for i in range(1, b._moves.size()):
			pauses.append(float(b._moves[i]["at"]) - float(b._moves[i - 1]["at"]) - float(b._moves[i - 1]["len"]))
			kinds[b._moves[i]["kind"]] = int(kinds.get(b._moves[i]["kind"], 0)) + 1
			if b._moves[i]["kind"] == &"wrench":
				t.check(float(b._moves[i]["len"]) <= 0.21, "a wrench is sudden")
		var v := _view()
		if t.check(not b._stills.is_empty(), "%s: he freezes" % seed):
			var s: Vector2 = b._stills[0]
			longest = maxf(longest, s.y - s.x)
			_show(v, b, s.x + Bent.STOP_S + 0.01)
			var was := _joints(v)
			var still := true
			for k in 30:
				_show(v, b, lerpf(s.x + Bent.STOP_S + 0.01, s.y - 0.01, k / 29.0))
				still = still and _joints(v) == was
			t.check(still, "%s: frozen for %.1f s, and no joint moves" % [seed, s.y - s.x])
		v.free()
	for kind: StringName in [&"sink", &"smell", &"wrench"]:
		t.check(int(kinds.get(kind, 0)) >= 5, "%s: %d times" % [kind, int(kinds.get(kind, 0))])
	pauses.sort()
	t.check(pauses[pauses.size() / 10] < 0.35 and pauses[-1] > 6.0, "pauses from %.2f to %.1f s" % [pauses[pauses.size() / 10], pauses[-1]])
	t.check(longest > 5.0, "he can freeze for long (%.1f)" % longest)
	var v := _view()
	# How far up his back is at the deepest breath and at the emptiest: [breath, height].
	var full := [-INF, 0.0]
	var empty := [INF, 0.0]
	var b := _bend_of("oh1-a")
	for k in 400:
		b.step(1.3 + k * 0.05, 0.0)
		b.head = Vector4.ZERO
		b.shoulders = Vector3.ZERO
		v.bent_over = b
		v.show_pose(_pose("bend", 1.3 + k * 0.05), true)
		var up := _bone(v, "spine2").origin.y
		if b.breath > full[0]:
			full = [b.breath, up]
		if b.breath < empty[0]:
			empty = [b.breath, up]
	t.check(full[1] - empty[1] > 0.035, "his back goes up with the breath (%.1f cm)" % ((full[1] - empty[1]) * 100.0))
	v.free()


## Up to the bottom of the second time his head goes down over them the catch is what it was, and the dance is all through:
## head, left hand and right foot as the code before this had them.
func test_the_catch_and_the_dance_are_as_they_were(t: T) -> void:
	var was: Array = [
		[true, 0.20, Vector3(-0.0042, 1.9932, 0.6150), Vector3(0.0243, 1.4247, 0.3095), Vector3(-0.1119, 0.1564, 0.1685)],
		[true, 0.50, Vector3(0.0122, 1.0726, 0.5599), Vector3(0.1078, 0.6788, 0.5629), Vector3(-0.1119, 0.1564, 0.1898)],
		[true, 1.15, Vector3(0.0014, 0.5097, 0.4081), Vector3(0.2562, 0.4600, 0.7600), Vector3(-0.1119, 0.1564, 0.2019)],
		[true, 1.30, Vector3(-0.0041, 0.8832, 0.6172), Vector3(0.2231, 0.6197, 0.7639), Vector3(-0.0774, 0.0852, 0.1856)],
		[true, 1.50, Vector3(-0.0336, 2.1771, 0.4849), Vector3(0.9183, 1.1090, 0.4333), Vector3(-0.0589, 0.1432, 0.1384)],
		[true, 4.00, Vector3(-0.1600, 2.3191, 0.3171), Vector3(1.2153, 1.8381, 0.4266), Vector3(-0.0889, 0.2198, 0.1402)],
		[true, 9.00, Vector3(-0.0375, 2.4611, 0.3889), Vector3(1.0649, 2.4457, 0.8627), Vector3(-0.1026, 0.2458, 0.1170)],
		[false, 0.20, Vector3(-0.0042, 1.9932, 0.6150), Vector3(0.0243, 1.4247, 0.3095), Vector3(-0.1119, 0.1564, 0.1685)],
		[false, 0.50, Vector3(0.0122, 1.0726, 0.5599), Vector3(0.1078, 0.6788, 0.5629), Vector3(-0.1119, 0.1564, 0.1898)],
		[false, 0.90, Vector3(0.0013, 0.4992, 0.4221), Vector3(0.2562, 0.4600, 0.7600), Vector3(-0.1119, 0.1564, 0.2019)],
		[false, 1.07, Vector3(0.0014, 0.5134, 0.4037), Vector3(0.2562, 0.4600, 0.7600), Vector3(-0.1119, 0.1564, 0.2019)],
	]
	var keep := View.figures_override
	View.figures_override = "new"
	var v := _view()
	for row: Array in was:
		v.bellydance_on_catch = row[0]
		v.show_pose(_pose("bend", row[1], true), true)
		var off := 0.0
		for i in 3:
			off = maxf(off, _bone(v, ["head", "hand.L", "foot.R"][i]).origin.distance_to(row[2 + i]))
		t.check(off < 0.0005, "%s at %.2f s: as it was (%.1f mm off)" % ["the dance" if row[0] else "the catch", row[1], off * 1000.0])
	v.bellydance_on_catch = false
	v.show_pose(_pose("bend", View.CHEW_UNTIL, true), true)
	var low := _joints(v)
	v.show_pose(_pose("bend", Bent.START_S, true), true)
	t.eq(_joints(v), low, "then he is still until the scene of the caught player is over")
	v.free()
	View.figures_override = keep


## While the host holds the pose, nothing of this goes on either.
func test_a_held_pose_holds_him(t: T) -> void:
	var v := _view()
	var b := _bend_of("")
	v.bent_over = b
	var at := 2.0
	while b.look_at_time(at) < 0.9:
		at += 0.05
	b._seen = {10.0: [true, Vector2(0.2, 1.1), true, true], 10.6: [false, Vector2.ZERO, false, true]}
	v._at = 11.0
	v.show_pose(_pose("bend", at), true)
	t.check(b.to_player > 0.1, "he is on his way to them (%.2f)" % b.to_player)
	var was := _joints(v)
	v._at = 11.3
	v.show_pose(_pose("bend", at), true)
	t.eq(_joints(v), was, "held, no joint moves")
	v.show_pose(_pose("bend", at + 0.05), true)
	t.check(_joints(v) != was, "let go, he moves on")
	v.free()


## Whatever he does: his hands and feet stay where they were, his place and his trolley too; the mask keeps out of his own
## chest and the trolley, above the floor, and no deeper between his legs than it hung there before; and when he is with
## whoever he caught, his face is at them.
func test_his_body_stays_and_the_mask_keeps_clear(t: T) -> void:
	var keep := View.figures_override
	View.figures_override = "new"
	var v := _view()
	v.show_pose(_pose("bend", 1.2), true)
	var mask := _mask(v)
	t.check(mask.size() > 200, "the mask's points (%d)" % mask.size())
	var fixed: Array[Transform3D] = []
	for name: String in ["hand.L", "hand.R", "foot.L", "foot.R", "hips"]:
		fixed.append(_bone(v, name))
	var cart := v.trolley.position
	var off := 0.0
	var turned := 0.0
	var worst := {"chest": -INF, "legs": -INF, "arms": -INF, "trolley": -INF, "floor": INF}
	var aim := 0.0
	var near := INF
	var eyes := INF
	var full := 0
	# First with them still close by, then with them gone some way off: he goes down lower then.
	for s in 2 * SEEDS.size():
		var b := _bend_of(SEEDS[s % SEEDS.size()])
		var side: float = [-1.15, -0.5, 0.0, 0.5, 1.15][s % SEEDS.size()]
		for k in 400:
			var at := 1.26 + k * 0.1
			# They crawl off from right under him.
			var they := Vector2(sin(side), cos(side)) * ((0.62 if s < SEEDS.size() else 1.4) + 0.006 * k)
			_show(v, b, at, they)
			for i in fixed.size():
				# His hands are in his lap as long as somebody lies within his arms.
				if i < 2 and they.length() < View.SPARE_M.y:
					continue
				var now := _bone(v, ["hand.L", "hand.R", "foot.L", "foot.R", "hips"][i])
				off = maxf(off, now.origin.distance_to(fixed[i].origin))
				turned = maxf(turned, rad_to_deg(now.basis.get_rotation_quaternion().angle_to(fixed[i].basis.get_rotation_quaternion())))
			off = maxf(off, maxf(v.position.length(), v.trolley.position.distance_to(cart)))
			var head := _bone(v, "head")
			for p: Vector3 in mask:
				var q := head * p
				for what: String in LIMBS:
					for l: Array in LIMBS[what]:
						var a := _bone(v, l[0]).origin
						var z := _bone(v, l[1]).origin
						worst[what] = maxf(worst[what], float(l[2]) - q.distance_to(Geometry3D.get_closest_point_to_segment(q, a, z)))
				worst["floor"] = minf(worst["floor"], q.y)
				worst["trolley"] = maxf(worst["trolley"], q.z - (cart.z - 0.33))
			if b.to_player > 0.98:
				full += 1
				var eye := Vector3(they.x, 0.45, they.y)
				var middle := head * _middle(mask)
				aim = maxf(aim, rad_to_deg((_way_of_face(v)).angle_to(eye - middle)))
				if they.length() < 1.0:
					near = minf(near, middle.distance_to(eye))
			# Nor in the eyes of the player on the floor, as soon as he has made room over them.
			if at > Bent.START_S + 0.5:
				var at_eye := Vector3(they.x, 0.45, they.y)
				for p: Vector3 in mask:
					eyes = minf(eyes, (head * p).distance_to(at_eye))
	# Whoever stays lying right under him, as most do at first, has neither his mask nor his neck in their eyes.
	# And his knees make way for his face: with nobody by, it is down between them, not in them.
	var in_legs := 0
	for seed in SEEDS:
		var b := _bend_of(seed)
		for k in 60:
			_show(v, b, 2.0 + k * 0.5)
			var head := _bone(v, "head")
			var deep := -INF
			for p: Vector3 in mask:
				for l: Array in LIMBS["legs"]:
					deep = maxf(deep, float(l[2]) - (head * p).distance_to(Geometry3D.get_closest_point_to_segment(head * p, _bone(v, l[0]).origin, _bone(v, l[1]).origin)))
			in_legs += 1 if deep > 0.03 else 0
	t.check(in_legs < 90, "his knees make way for his face (in them %d times of 300)" % in_legs)
	var neck := INF
	var eye_there := Vector3(0.0, 0.45, 0.6)
	for seed in SEEDS:
		var b := _bend_of(seed)
		for k in 100:
			_show(v, b, Bent.START_S + 0.95 + k * 0.1, Vector2(0.0, 0.6))
			var head := _bone(v, "head")
			neck = minf(neck, eye_there.distance_to(Geometry3D.get_closest_point_to_segment(eye_there, head.origin, _bone(v, "neck").origin)))
			for p: Vector3 in mask:
				eyes = minf(eyes, (head * p).distance_to(eye_there))
	t.check(neck > 0.2, "his neck is not in their eyes (%.0f cm)" % (neck * 100.0))
	t.check(off < 0.003, "hands, feet, hips, place and trolley stay (%.1f mm)" % (off * 1000.0))
	t.check(turned < 0.5, "and lie as they lay (%.2f degrees)" % turned)
	t.check(worst["chest"] < 0.01, "no mask in his chest or collar (%.1f cm)" % (worst["chest"] * 100.0))
	t.check(worst["legs"] < 0.056, "nor deeper at his legs than it hung there before (%.1f cm)" % (worst["legs"] * 100.0))
	t.check(worst["arms"] < 0.035, "at most it brushes an arm (%.1f cm)" % (worst["arms"] * 100.0))
	t.check(worst["trolley"] < 0.0, "nor in the trolley (%.1f cm to go)" % (-worst["trolley"] * 100.0))
	t.check(worst["floor"] > 0.02, "nor in the floor (%.1f cm)" % (worst["floor"] * 100.0))
	t.check(eyes > 0.12, "nor in the eyes of whoever lies there (%.0f cm)" % (eyes * 100.0))
	t.check(near < 0.45, "and yet very near (%.0f cm)" % (near * 100.0))
	t.check(full > 100 and aim < 30.0, "with them, his face is at them (%.0f degrees off at most, %d times)" % [aim, full])
	v.free()
	View.figures_override = keep

const LIMBS := {
	"chest": [["hips", "spine", 0.13], ["spine", "spine1", 0.13], ["spine1", "spine2", 0.12]],
	"legs": [["thigh.L", "shin.L", 0.055], ["shin.L", "foot.L", 0.045], ["thigh.R", "shin.R", 0.055], ["shin.R", "foot.R", 0.045]],
	"arms": [["upperarm.L", "forearm.L", 0.04], ["forearm.L", "hand.L", 0.03], ["upperarm.R", "forearm.R", 0.04], ["forearm.R", "hand.R", 0.03]],
}

static func _middle(points: Array[Vector3]) -> Vector3:
	var out := Vector3.ZERO
	for p in points:
		out += p / points.size()
	return out

static func _way_of_face(v: View) -> Vector3:
	return _bone(v, "head").basis.orthonormalized() * (v.skel.get_bone_global_rest(v.skel.find_bone("head")).basis.orthonormalized().inverse() * Vector3.BACK)

## The front of his head, every few points of it, in the head joint's own space.
static func _mask(v: View) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var mi: MeshInstance3D = v.find_child("Orderly", true, false)
	var a := mi.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / at.size()
	var head := v.skel.find_bone("head")
	for i in at.size():
		for k in per:
			var b := mi.skin.get_bind_bone(bones[i * per + k])
			if b < 0:
				b = v.skel.find_bone(mi.skin.get_bind_name(bones[i * per + k]))
			if b == head and weights[i * per + k] > 0.9:
				out.append(mi.skin.get_bind_pose(bones[i * per + k]) * at[i])
	var turn := v.skel.get_bone_global_rest(head).basis.orthonormalized()
	var deep := out.map(func(p: Vector3) -> float: return (turn * p).z)
	var half: float = (deep.min() + deep.max()) / 2.0
	var front: Array[Vector3] = []
	for i in out.size():
		if deep[i] > half and i % 3 == 0:
			front.append(out[i])
	return front


## Let go of, he comes up without a jump, and his trolley comes back to his hands; then nothing of the bend is left. One
## who stands somewhere else by then does not drag it after him.
func test_he_comes_up_without_a_jump(t: T) -> void:
	for then: String in ["idle", "walk"]:
		var v := _view()
		var plain := _view()
		v.bent_over = _bend_of("")
		var x := 0.0
		var had: Array[Quaternion] = []
		var hips := Vector3.ZERO
		var cart := 0.0
		var worst := 0.0
		var slid := 0.0
		var left := 0.0
		for k in 200:
			var bent := k < 100
			var clock := 30.0 + k * 0.01
			x += 0.0 if bent or then == "idle" else 0.013
			var pose := _pose("bend" if bent else then, 12.0 + clock - 30.0 if bent else clock - 31.0, false, x)
			v._at = clock
			v.show_pose(pose, true)
			plain.show_pose(pose, true)
			var now: Array[Quaternion] = []
			for b: String in JOINTS:
				now.append(_bone(v, b).basis.get_rotation_quaternion())
			if k >= 99 and not had.is_empty():
				for i in had.size():
					worst = maxf(worst, rad_to_deg(had[i].angle_to(now[i])))
				slid = maxf(slid, maxf(hips.distance_to(_bone(v, "hips").origin), absf(cart - v.trolley.position.z)))
			had = now
			hips = _bone(v, "hips").origin
			cart = v.trolley.position.z
			if k > 150:
				left = maxf(left, maxf(rad_to_deg(_head(v).angle_to(_head(plain))), absf(cart - plain.trolley.position.z) * 1000.0))
		t.check(worst < 9.0, "%s: no joint jumps in a hundredth of a second (%.1f degrees)" % [then, worst])
		t.check(slid < 0.04, "%s: nor his hips, nor the trolley (%.1f cm)" % [then, slid * 100.0])
		t.check(left < 0.1, "%s: and nothing of the bend is left (%.2f)" % [then, left])
		v._at = 40.0
		v.show_pose(_pose("bend", 14.0, false, x), true)
		v._at = 40.01
		v.show_pose(_pose("idle", 0.0, false, x + 5.0), true)
		plain.show_pose(_pose("idle", 0.0, false, x + 5.0), true)
		t.check(rad_to_deg(_head(v).angle_to(_head(plain))) < 0.1, "%s: somewhere else he simply stands" % then)
		v.free()
		plain.free()


## A bed curtain that is drawn and a door that is shut are walls to him; drawn back and open they are not.
func test_he_does_not_see_through_a_curtain_or_a_shut_door(t: T) -> void:
	var fp := Clinic.generate_clinic("oh1-clinic", 1)
	var cell: Floor.Pos = null
	for i: int in fp.width * fp.height:
		var p := Floor.pos_from_index(fp, i)
		if Floor.is_walkable(fp, p.level, p.x, p.y) and Floor.is_walkable(fp, p.level, p.x + 1, p.y) \
				and TempTest._open(fp, Move.body_at_cell(fp, p), Move.body_at_cell(fp, Floor.Pos.make(p.level, p.x + 1, p.y))):
			cell = p
			break
	var he := Move.body_at_cell(fp, cell)
	var they := Move.body_at_cell(fp, Floor.Pos.make(cell.level, cell.x + 1, cell.y))
	var middle := [(he.x + they.x) / 2.0, he.z]
	var curtain := {"kind": preload("res://sim/dangers/bed_bay.gd").KIND, "state": "drawn", "level": cell.level, "x": middle[0], "z": middle[1], "yaw": 0.0}
	var open := curtain.duplicate()
	open["state"] = "open"
	var door := [cell.level, cell.x, cell.y, cell.x + 1, cell.y, 0.0]
	for row: Array in [["nothing between", null, true], ["a drawn curtain", {"r": [curtain], "doors": [], "solids": []}, false],
			["a curtain drawn back", {"r": [open], "doors": [], "solids": []}, true], ["a shut door", {"r": [], "doors": [door], "solids": []}, false]]:
		for which: String in ["orderly", "orderly2"]:
			var b := Bent.new()
			b.row = which
			b.begin("oh1", "p1", 10.0)
			# He faces along +x: to them.
			var o := {"x": he.x, "y": he.y, "z": he.z, "level": cell.level, "yaw": PI / 2.0 + PI, "mode": "bending", "anim": "bend", "animTime": 2.0}
			var snap := {"ht": 12.0, "depth": 1, "orderly": {"mode": "hunting"}, "players": [{"id": "p1", "status": "down", "body": they}]}
			snap[which] = o
			if row[1] != null:
				snap["dangers"] = row[1]
			b.note(snap, fp)
			t.eq(b._seen[12.0][0], row[2], "%s, %s: %s" % [which, row[0], "he sees them" if row[2] else "he does not"])
			if row[2]:
				t.check((b._seen[12.0][1] as Vector2).distance_to(Vector2(0.0, they.x - he.x)) < 0.01, "and they lie straight ahead (%s)" % b._seen[12.0][1])
			o["yaw"] = PI / 2.0
			b.note(snap.merged({"ht": 12.1}, true), fp)
			t.eq(b._seen[12.1][0], false, "%s: never behind him" % which)


## A real host, a deeper Clinic, two of them, each over somebody he caught: every screen shows the same heads at the same
## host time, at 30 and at 144 frames and one that joined late; each is with his own now and then, never past a wall, and
## the two of them do not move together.
func test_every_screen_shows_the_same_heads(t: T) -> void:
	var with_them := [0.0, 0.0]
	var shut := [0, 0]
	for seed: String in (["oh1-b"] if t.quick else ["oh1-a", "oh1-b", "oh1-c", "oh1-d"]):
		var got := _caught(seed)
		for n in 2:
			var ref: Array = got["p3"][n]
			if not t.check(ref.size() > 2000, "%s, %d: he bends over them (%d frames)" % [seed, n + 1, ref.size()]):
				continue
			for who: String in ["p2", "late"]:
				var worst := 0.0
				var i := 0
				var seen := 0
				for row: Array in got[who][n]:
					if row[0] < got[who][n][0][0] + Bent.SPAN_S + 0.1:
						continue
					while i + 1 < ref.size() and ref[i + 1][0] <= row[0]:
						i += 1
					if i + 1 >= ref.size() or ref[i][0] > row[0]:
						continue
					var k: float = (row[0] - ref[i][0]) / maxf(1e-6, ref[i + 1][0] - ref[i][0])
					worst = maxf(worst, rad_to_deg((ref[i][1] as Quaternion).slerp(ref[i + 1][1], k).angle_to(row[1])))
					seen += 1
				t.check(seen > 100 and worst < 1.0, "%s, %d, %s: the same head at the same host time (%.2f degrees off in %d frames)" % [seed, n + 1, who, worst, seen])
			for row: Array in ref:
				with_them[n] = maxf(with_them[n], row[2])
				if row[3] > Bent.SPAN_S + 0.1:
					shut[n] += 1
					if row[2] > 0.0:
						t.check(false, "%s, %d: he looks at somebody past a wall at %.2f s" % [seed, n + 1, row[0]])
						break
		t.check(got["keys"][0] != got["keys"][1], "%s: each has his own draws" % seed)
	for n in 2:
		t.check(with_them[n] > 0.9, "%d: sometimes he is with them (%.2f)" % [n + 1, with_them[n]])
		t.check(shut[n] > 100, "%d: with a wall between in %d frames, never" % [n + 1, shut[n]])


## He would be with them most of the time, so that what stops him is what lies between.
class Looks extends Bent:
	func look_at_time(t: float) -> float:
		var turn := fmod(t, 12.0)
		return smoothstep(3.0, 3.5, t) * smoothstep(0.0, 0.5, turn) * (1.0 - smoothstep(10.0, 10.5, turn))

## Plays two catches and 30 seconds of the bends. Each client's rows for each of the two: [host time, his head, how far
## with them, how long the way to them has been shut in the host's own state].
func _caught(seed: String) -> Dictionary:
	var net := Transport.MemoryNetwork.new(seed + ":net")
	var rules := Second.rules(2, true)
	rules.down_ring = true
	var ids: Array[String] = ["p0", "p1", "p2", "p3"]
	var prep := func(s: Run.RunState) -> Run.RunState:
		var o := rules.prepare(s).copy()
		var steps := Floor.distances_from(o.plan, o.plan.landing)
		var at := func(far: int) -> Move.Body:
			for j in steps.size():
				if steps[j] == far:
					return Move.body_at_cell(o.plan, Floor.pos_from_index(o.plan, j))
			return null
		var ps: Array[Run.RunPlayer] = []
		for i in o.players.size():
			var pl := o.players[i].copy()
			pl.body = at.call([12, 30, 2, 1][i])
			pl.aboard = false
			ps.append(pl)
		o.players = ps
		o.phase = &"away"
		for row: Array in [[o.orderly, 13], [o.orderly2, 31]]:
			var e: Variant = row[0].copy()
			e.body = at.call(row[1])
			e.mode = &"hunting"
			if row[1] == 13:
				o.orderly = e
			else:
				o.orderly2 = e
		return o
	var host := Host.new(net.connect_peer("host"), seed, ids, 0.0, prep, rules.step)
	var ms: Array[Dictionary] = []
	for row: Array in [["p0", 30.0, 0.01], ["p1", 30.0, 0.02], ["p2", 30.0, 0.09], ["p3", 144.0, 0.04], ["late", 48.0, 0.03]]:
		ms.append({"id": row[0], "fps": row[1], "from": INF if row[0] == "late" else 0.0, "lag": row[2], "client": null, "views": [], "next": 0.0,
			"body": null, "rows": [[], []]})
	var way: Array = [[], []]
	var began := [INF, INF]
	var open: Array = [[], []]
	var g := 0.0
	while g < minf(70.0, maxf(began[0], began[1]) + 30.0):
		var next := host.next_tick_at()
		for m in ms:
			next = minf(next, maxf(m["next"], m["from"]))
		var d: Variant = net.next_delivery()
		if d != null:
			next = minf(next, d)
		g = maxf(g, next)
		net.now = g
		host.update(g)
		var st := host.state
		for n in 2:
			var o: Variant = st.orderly if n == 0 else st.orderly2
			if o == null or o.mode != &"bending":
				continue
			var b := TempTest._player_of(st, str(o.bend_target)).body
			if began[n] == INF:
				began[n] = g
				ms[4]["from"] = g + 9.0
				way[n] = [str(o.bend_target), TempTest._out_of_sight(st.plan, o.body, b)]
			if _open(st.plan, o.body, b) and (open[n].is_empty() or st.t > open[n][-1]):
				open[n].append(st.t)
		for m in ms:
			if g < m["from"]:
				continue
			if m["client"] == null:
				var peer := net.connect_peer(m["id"])
				for pair: Array in [["host", m["id"]], [m["id"], "host"]]:
					net.set_link(pair[0], pair[1], Transport.LinkConfig.make(m["lag"], 0.02, 0.0, 0.0, 0.0, 0.0))
				m["client"] = Client.new(peer, "host", m["id"], g)
				if m["id"] in ["p2", "p3", "late"]:
					for n in 2:
						var v := _view()
						v.floor_plan = st.plan
						v.bent_over = Looks.new()
						m["views"].append(v)
			var c: Client = m["client"]
			c.receive(g)
			if m["next"] > g + 1e-9:
				continue
			m["next"] = g + 1.0 / float(m["fps"])
			var lf := Client.LocalFrame.new()
			lf.body = m["body"] if m["body"] != null else st.players[maxi(0, ids.find(m["id"]))].body
			for n in 2:
				if not way[n].is_empty() and way[n][0] == m["id"]:
					# Out of his sight from 4 s on, back from 20 s on, at a crawl.
					var path: Array = way[n][1]
					var gone: float = g - began[n]
					var metres := clampf((gone - 4.0) * 0.55, 0.0, 99.0) if gone < 20.0 else maxf(0.0, minf(8.8, (path.size() - 1) * 2.0) - (gone - 20.0) * 0.55)
					var k := clampf(metres / 2.0, 0.0, path.size() - 1.001)
					var a: Move.Body = path[int(k)]
					var to: Move.Body = path[int(k) + 1]
					lf.body = Move.Body.make(lerpf(a.x, to.x, k - int(k)), lerpf(a.z, to.z, k - int(k)), a.level, a.y)
			lf.eye = 1.65
			lf.pitch = 1.4
			lf.h_fov_deg = 90.0
			lf.v_fov_deg = 70.0
			var f := c.frame(g, lf)
			if f.render_time < 0.0:
				continue
			if f.placed != null:
				m["body"] = f.placed
			for n: int in m["views"].size():
				var v: View = m["views"][n]
				var pose: Variant = f.orderly if n == 0 else f.orderly2
				v.set_host(c, ["orderly", "orderly2"][n])
				v.set_held_hunt_strain(0.0, false, false, "", 0.0, c.drawn_at())
				v.show_pose(pose, pose != null)
				# At 30 s the host lets go of them; a screen that is looking may hold the last of the bend a little longer.
				if pose != null and pose["anim"] == "bend" and float(pose["animTime"]) < 29.5:
					var last := -INF
					for at: float in open[n]:
						if at <= f.render_time:
							last = at
					m["rows"][n].append([f.render_time, _head(v), v.bent_over.to_player, f.render_time - last])
	var out := {"keys": [ms[3]["views"][0].bent_over._head_rng.seed, ms[3]["views"][1].bent_over._head_rng.seed]}
	for m in ms:
		out[m["id"]] = m["rows"]
		for v: View in m["views"]:
			v.free()
		m["client"] = null
	return out

static func _open(fp: Floor.FloorPlan, he: Move.Body, they: Move.Body) -> bool:
	return Sight.has_line_of_sight(fp, Sight.Point3.make(he.x, he.y + Bent.EYE_Y, he.z, he.level), Sight.Point3.make(they.x, they.y + Bent.LYING_Y, they.z, they.level))

## His face meets theirs on either figure, whatever its bones are, and does not go into his own trolley for it.
func test_his_face_meets_theirs_on_either_figure(t: T) -> void:
	var keep := View.figures_override
	for figure: String in ["new", "old"]:
		View.figures_override = figure
		var view := _view()
		view.show_pose(_pose("bend", 1.2), true)
		var mask := _mask(view)
		var b: Bent = view.bent_over
		var off := 0.0
		var room := INF
		for side: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
			for far: float in [0.7, 1.0, 1.3, 1.6, 4.0]:
				b.begin("", "", 0.0)
				b._stepped = [3.0, -INF]
				b.head = Vector4.ZERO
				b.breath = 0.0
				b.shoulders = Vector3.ZERO
				b.to_player = 1.0
				b.there = Vector2(sin(side), cos(side)) * far
				b.close = b.over_them(3.0, far)
				view.show_pose(_pose("bend", 3.0), true)
				var head := _bone(view, "head")
				var rest := view.skel.get_bone_global_rest(view.skel.find_bone("head")).basis.orthonormalized()
				var turned := head.basis.orthonormalized() * rest.inverse()
				var middle := head.origin + 0.1 * (turned * Vector3.BACK + turned * Vector3.UP)
				off = maxf(off, rad_to_deg((turned * Vector3.BACK).angle_to(Vector3(b.there.x, 0.45, b.there.y) - middle)))
				for p: Vector3 in mask:
					room = minf(room, 1.20 - (head * p).z)
		# Whoever crawls by right under him does not make his head jump: a centimetre of theirs is a small turn of his.
		var jump := 0.0
		var there := Vector2.ZERO
		for line: Array in [[Vector2(-0.3, 0.2), Vector2(0.3, 1.4)], [Vector2(0.0, 0.05), Vector2(0.02, 1.6)], [Vector2(0.9, 0.75), Vector2(-0.9, 0.75)], [Vector2(0.5, 0.45), Vector2(-0.5, 0.45)]]:
			var last: Variant = null
			for k in 181:
				b.begin("", "", 0.0)
				b._stepped = [3.0, -INF]
				b.to_player = 1.0
				b.there = (line[0] as Vector2).lerp(line[1], k / 180.0)
				b.close = b.over_them(3.0, b.there.length())
				view.show_pose(_pose("bend", 3.0), true)
				var now := _bone(view, "head").basis.orthonormalized().get_rotation_quaternion()
				if last != null and now.angle_to(last) > jump:
					jump = now.angle_to(last)
					there = b.there
				last = now
		t.check(rad_to_deg(jump) < 6.0, "%s figure: his head does not jump (%.1f degrees in a centimetre, they at %s)" % [figure, rad_to_deg(jump), there])
		t.check(off < 20.0, "%s figure: the face is at most %.0f degrees off their eyes" % [figure, off])
		t.check(room > 0.02, "%s figure: and %.0f cm short of his trolley" % [figure, room * 100.0])
		view.free()
	View.figures_override = keep
