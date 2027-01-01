# The rendered resident follows the shared catch clock and needs no client frame history.
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/orderly_view.gd")
const Sfx = preload("res://client/sfx.gd")
const Move = preload("res://sim/move.gd")

func test_a_hard_push_is_heard_and_a_slow_one_hardly(t: T) -> void:
	t.check(View.push_db(Vector2(1.76, 0.39)) >= 8.0, "the hardest lands over the hum of the corridor")
	t.check(View.push_db(Vector2(1.45, 0.58)) >= 4.0, "a long one too")
	t.check(View.push_db(Vector2(0.31, 1.11)) <= -2.0, "a slow half step only just")

func _pose(anim: String, t: float, catching: bool = false, x: float = 0.0) -> Dictionary:
	return {"anim": anim, "animTime": t, "catch_active": catching, "x": x, "y": 0.0, "z": 0.0, "yaw": 0.0}

func _view() -> View:
	var view := View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

func _bone(view: View, name: String) -> Transform3D:
	view.skel.force_update_all_bone_transforms()
	if name == "head_end" and view.skel.find_bone(name) < 0:
		# The first model has no bone at the top of its head: the top of its skull at rest, measured on its mesh.
		var head := view.skel.find_bone("head")
		var rest := view.skel.get_bone_global_rest(head)
		return view.skel.get_bone_global_pose(head) * rest.affine_inverse() * Transform3D(rest.basis, rest.origin + Vector3.UP * 0.318)
	return view.skel.get_bone_global_pose(view.skel.find_bone(name))

func test_imported_motion_moves_original_rig(t: T) -> void:
	var view := _view()
	for clip: String in ["mixamo_idle", "mixamo_walk", "mixamo_reach", "mixamo_roar", "bellydance"]:
		t.check(view.ap.has_animation(clip), "import includes " + clip)
	view.show_pose(_pose("idle", 0.25), true)
	var idle_head := _bone(view, "head")
	view.show_pose(_pose("idle", 1.25), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_idle", "idle uses the delivered performance")
	t.check(not _bone(view, "head").is_equal_approx(idle_head), "idle animates the head")
	view.show_pose(_pose("walk", 0.0), true)
	var foot := _bone(view, "foot.L")
	view.show_pose(_pose("walk", 0.0, false, 0.45), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_walk", "walk uses the delivered performance")
	t.check(not _bone(view, "foot.L").is_equal_approx(foot), "distance walked advances the foot")
	view.show_pose(_pose("walk", 0.3, false, 0.45), true)
	var held := _bone(view, "foot.L")
	view.show_pose(_pose("walk", 0.7, false, 0.45), true)
	t.eq(_bone(view, "foot.L"), held, "without travel the walk holds its pose")
	view.show_pose(_pose("reach", 0.25), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "the original reach includes the downloaded attack")
	var reach_hand := _bone(view, "hand.R")
	view.show_pose(_pose("reach", View.WIND_UP_TIME), true)
	t.check(_bone(view, "hand.R").origin.distance_to(reach_hand.origin) > 0.1, "the reach extends toward the player")
	view.show_pose(_pose("duck", 0.4), true)
	t.eq(str(view.ap.assigned_animation), "duck", "the authored door pose still clears the frame")
	view.free()

func test_dance_follows_bend_and_stops_on_rescue_or_exit(t: T) -> void:
	var view := _view()
	var fresh := _view()
	t.check(not view.bellydance_on_catch, "dance is off by default")
	view.show_pose(_pose("bend", 3.0, true), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "the default stays bent")
	t.eq(view.bend, 1.0, "the default finishes the bend")
	view.bellydance_on_catch = true
	view.show_pose(_pose("reach", 0.6), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "wind-up precedes the dance")
	view.show_pose(_pose("bend", 0.45), true)
	var head_without_roar := _bone(view, "head")
	view.show_pose(_pose("bend", 0.45, true), true)
	t.check(view.bend > 0.0 and view.bend < 1.0, "the bend is partway through")
	t.check(not _bone(view, "head").is_equal_approx(head_without_roar), "the roar changes the early head pose")
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "the roar and bend finish before the dance")
	view.show_pose(_pose("bend", View.DANCE_AFTER, true), true)
	t.eq(view.bend, 1.0, "the full bend happens first")
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "the transition starts from the bend")
	view.show_pose(_pose("bend", 2.0, true), true)
	var first := _bone(view, "hand.L")
	t.eq(str(view.ap.assigned_animation), "bellydance", "the optional bellydance starts during the catch")
	view.show_pose(_pose("bend", 3.0, true), true)
	var second := _bone(view, "hand.L")
	t.check(not first.is_equal_approx(second), "the dance changes the pose")
	fresh.bellydance_on_catch = true
	fresh.show_pose(_pose("bend", 3.0, true), true)
	t.eq(_bone(fresh, "hand.L"), second, "clients agree when arriving on the same catch frame")
	t.eq(view.position, Vector3.ZERO, "the dance leaves the resident's game position alone")
	view.bellydance_on_catch = false
	view.show_pose(_pose("bend", 3.0, true), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "switching the setting off stops the dance")
	view.bellydance_on_catch = true
	view.show_pose(_pose("bend", 3.0, true), true)
	view.show_pose(_pose("bend", 3.0), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "rescue stops the dance even while Stillness holds the bend")
	fresh.show_pose(_pose("idle", 0.25), true)
	t.eq(str(fresh.ap.assigned_animation), "mixamo_idle", "leaving the catch exits the dance")
	view.show_pose(_pose("bend", 5.0, true), true)
	view.reset()
	t.check(not view.visible and view.bend == 0.0 and not view.ap.is_playing(), "floor reset clears the dance")
	view.show_pose(_pose("bend", 0.1, true), true)
	t.eq(str(view.ap.assigned_animation), "mixamo_reach", "the next catch starts its own bend")
	view.show_pose(null, false)
	t.check(not view.visible and view.bend == 0.0 and not view.ap.is_playing(), "a removed resident clears its catch playback")
	view.free()
	fresh.free()

func test_fold_lowers_head_to_prone_crew_and_keeps_both_feet_planted(t: T) -> void:
	var view := _view()
	view.show_pose(_pose("bend", 0.0, true), true)
	var foot := _bone(view, "foot.R").origin.y
	view.show_pose(_pose("bend", 0.9, true), true)
	var head := _bone(view, "head").origin
	t.check(head.y > 0.32 and head.y < 0.68, "head reaches prone crew height")
	t.check(absf(_bone(view, "foot.R").origin.y - foot) < 0.06, "catch keeps the planted foot at floor level")
	var left := _bone(view, "hand.L").origin.y
	var right := _bone(view, "hand.R").origin.y
	t.check(minf(left,right) > 0.12, "hands stay above the floor while bracing")
	view.show_pose(_pose("bend", 1.10, true), true)
	t.check(head.distance_to(_bone(view, "head").origin) > 0.015, "head works over the crew after the fold")
	view.free()

func test_door_pose_holds_still_and_keeps_approved_walk(t: T) -> void:
	var view := _view()
	var plan := preload("res://sim/clinic.gd").generate_clinic("av4-clinic", 1)
	view.floor_plan = plan
	var frame := _pose("walk", 0.0)
	frame.x = 60.355
	frame.z = 39.80
	frame.level = 0
	view.show_pose(frame, true)
	var bones: Array[Transform3D] = []
	for i in view.skel.get_bone_count():
		bones.append(view.skel.get_bone_global_pose(i))
	var placement := view.model.transform
	view.show_pose(frame, true)
	t.eq(view.model.transform, placement, "wall clearance is stationary on a held frame")
	for i in bones.size():
		t.check(view.skel.get_bone_global_pose(i).is_equal_approx(bones[i]), "held bone stays still: " + view.skel.get_bone_name(i))
	t.eq(str(view.ap.assigned_animation), "mixamo_walk", "jamb clearance retains the approved walk")
	t.check((view.global_position - Vector3(frame.x, 0, frame.z)).length() < 0.0001, "replicated root stays at the host position")
	view.free()

func test_clinic_door_clears_head_and_hands_from_either_side(t: T) -> void:
	var view := _view()
	var plan := preload("res://sim/clinic.gd").generate_clinic("av4-clinic", 1)
	var door := plan.doors[0]
	view.floor_plan = plan
	var centre := Vector2(door.ax + door.bx + 1, door.ay + door.by + 1) * (0.5 * plan.cell_size)
	var forward := Vector2(door.bx - door.ax, door.by - door.ay)
	var across := Vector2(-forward.y, forward.x)
	for direction: float in [-1.0, 1.0]:
		var location := centre + direction * (0.18 * across + 0.08 * forward)
		var pose := _pose("duck", 0.0)
		pose.x = location.x
		pose.z = location.y
		pose.yaw = atan2(-forward.x * direction, -forward.y * direction)
		pose.level = door.level
		view.show_pose(pose, true)
		var head := view.skel.to_global(_bone(view, "head").origin)
		t.check(head.y < 1.96, "head and cap pass below the Clinic lintel")
		for hand: String in ["hand.L", "hand.R"]:
			var wrist := view.skel.to_global(_bone(view, hand).origin)
			t.check(absf((Vector2(wrist.x, wrist.z) - centre).dot(across)) < 0.49,
				"wrist has room inside the jamb from direction %s" % direction)
	view.free()

func test_early_catch_keeps_reaching_hands_on_the_room_side_of_a_wall(t: T) -> void:
	var view := _view()
	var plan := preload("res://sim/clinic.gd").generate_clinic("clinic-thursday", 1)
	view.floor_plan = plan
	for door in plan.doors:
		if door.ay == door.by:
			continue
		var centre := Vector2(door.ax + door.bx + 1, door.ay + door.by + 1) * (0.5 * plan.cell_size)
		var forward := Vector2(door.bx - door.ax, door.by - door.ay)
		var along := Vector2(-forward.y, forward.x)
		for side: float in [1.0, -1.0]:
			var at := centre + along * 0.85 + forward * 0.42 * side
			var aim := along * 0.8 - forward * 0.08 * side
			var pose := _pose("bend", 0.0, true)
			pose.x = at.x
			pose.z = at.y
			pose.yaw = atan2(-aim.x, -aim.y)
			pose.level = door.level
			for clock: float in [0.0, 0.1, 0.3, 0.5, 0.8, 1.3, 2.2]:
				pose.animTime = clock
				view.show_pose(pose, true)
				for name: String in ["hand.L", "hand.R"]:
					var bone := view.skel.find_bone(name)
					var wrist := view.skel.to_global(view.skel.get_bone_global_pose(bone).origin)
					var inside := (Vector2(wrist.x, wrist.z) - centre).dot(forward) * side
					t.check(inside >= 0.06, "%s crosses the room-side wall face at %.2f s" % [name, clock])
		view.free()
		return
	view.free()
	t.check(false, "the seed contains a doorway with a north/south normal")

func test_small_arm_tuck_moves_the_forearm_during_the_catch_fold(t: T) -> void:
	var view := _view()
	# First rejected pose from a linked witness in the seeded Clinic.
	view.floor_plan = preload("res://sim/clinic.gd").generate_clinic("down-1", 1)
	var pose := _pose("bend", 0.411, true, 51.1541217241805)
	pose.z = 5.84372882721202
	pose.yaw = 0.1806753890036
	pose.level = 0
	var tuck := Vector3(0.0, -0.95, -0.20).normalized()
	view._show_bend(pose.animTime, true)
	var untucked := (_bone(view, "forearm.R").origin - _bone(view, "upperarm.R").origin).normalized()
	view.show_pose(pose, true)
	var tucked := (_bone(view, "forearm.R").origin - _bone(view, "upperarm.R").origin).normalized()
	t.check(tucked.distance_to(tuck) < untucked.distance_to(tuck) - 0.0005,
		"the forearm turns toward its wall-clearance direction while the catch is still folding")
	view.free()

func test_the_trolley_contacts_the_floor_and_clears_the_jamb(t: T) -> void:
	var view := _view()
	var plan := preload("res://sim/clinic.gd").generate_clinic("av4-clinic", 1)
	view.floor_plan = plan
	var door := plan.doors[0]
	var centre := Vector2(door.ax + door.bx + 1, door.ay + door.by + 1) * (0.5 * plan.cell_size)
	var forward := Vector2(door.bx - door.ax, door.by - door.ay)
	var across := Vector2(-forward.y, forward.x)
	var wheels := 0
	var failures := 0
	for direction: float in [-1.0, 1.0]:
		for step in 22:
			var at := centre + direction * (0.18 * across + lerpf(-1.70, 1.40, step / 21.0) * forward)
			var pose := _pose("duck", 0.0)
			pose.x = at.x
			pose.z = at.y
			pose.yaw = atan2(-forward.x * direction, -forward.y * direction)
			pose.level = door.level
			view.show_pose(pose, true)
			var cart := view.trolley.global_position
			var floor_y := Move.feet_height(plan, door.level, cart.x, cart.z)
			wheels = 0
			for mesh: MeshInstance3D in view.trolley.find_children("*", "MeshInstance3D", true, false):
				var bounds := mesh.global_transform * mesh.get_aabb()
				if str(mesh.name).begins_with("Caster tire"):
					wheels += 1
					var low := INF
					for vertex: Vector3 in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
						low = minf(low, (mesh.global_transform * vertex).y)
					if absf(low - floor_y) > 0.012:
						failures += 1
				var near := INF
				var far := -INF
				var side := 0.0
				for corner in 8:
					var p := bounds.get_endpoint(corner)
					var off := Vector2(p.x, p.z) - centre
					near = minf(near, off.dot(forward))
					far = maxf(far, off.dot(forward))
					side = maxf(side, absf(off.dot(across)))
				if near <= 0.075 and far >= -0.075 and (side > 0.55 or bounds.end.y > 2.10):
					failures += 1
	t.eq(wheels, 4, "four modeled tires touch the floor")
	t.eq(failures, 0, "the cart clears floor, jamb and lintel over 44 offsets")
	view.free()

func test_the_orderly_pushes_and_then_releases_the_trolley(t: T) -> void:
	var view := _view()
	view.show_pose(_pose("walk", 0.25), true)
	var grip := view.trolley.find_child("GripRight", true, false) as Node3D
	var wrist := view.skel.to_global(_bone(view, "hand.R").origin)
	t.check(wrist.distance_to(grip.global_position) < 0.04, "the walking right hand grips the physical bar")
	view.set_watched(Vector3(2, 1.65, -3))
	view.show_pose(_pose("walk", 0.25), true)
	wrist = view.skel.to_global(_bone(view, "hand.R").origin)
	var left := view.skel.to_global(_bone(view, "hand.L").origin)
	t.check(wrist.distance_to(grip.global_position) < 0.04 and left.distance_to(grip.global_position) > 0.25,
		"the watched walk pushes with its right hand alone")
	var pushing := view.trolley.global_position
	view.show_pose(_pose("reach", View.WIND_UP_TIME), true)
	var parked := view.trolley.global_position
	t.check(parked.distance_to(pushing) > 0.5, "the released cart rolls clear before the fold")
	view.show_pose(_pose("bend", 0.9, true), true)
	t.eq(view.trolley.global_position, parked, "the cart remains where it stopped during the meal")
	view.free()

func test_the_recorded_trolley_audio_follows_its_wheel_while_unseen(t: T) -> void:
	var view := _view()
	var world := Node3D.new()
	view.add_child(world)
	var audio := Sfx.new()
	world.add_child(audio)
	audio.setup(world)
	var pose := _pose("walk", 0.20, false, 4.0)
	view.show_pose(pose, false)
	var source := view.trolley_squeak_at()
	t.check(not view.visible and source.distance_to(Vector3(4.0, 0.4, 0.0)) > 0.5, "the unseen cart has a current wheel position off the resident")
	# The squeak is one short event in the first cue now and not a loop (client/trolley_sound.gd): up to it, with the
	# squeak's and the roll's own cuts of the two recordings.
	for i in 60:
		audio.update(0.016, {"gain": 0.8}, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, 2.0, source)
		if audio.squeak.playing:
			break
	t.check(audio.squeak.stream.resource_path.begins_with("res://assets/sfx/orderly/trolley_squeak_"), "the original recorded squeak plays")
	t.eq(audio.roll.stream.resource_path, "res://assets/sfx/orderly/trolley_roll_soft.ogg", "the original recorded roll plays, its squeaks taken off")
	t.check(audio.squeak is AudioStreamPlayer3D and audio.roll is AudioStreamPlayer3D,
		"both sounds come from world-space emitters")
	t.eq(audio.squeak.global_position, source, "the squeak co-locates with the wheel")
	t.eq(audio.roll.global_position, source, "the roll co-locates with the wheel")
	t.check(audio.squeak.playing and audio.roll.playing, "the cart remains audible while off-camera")
	view.free()

func test_prison_empty_furniture_can_be_passed_to_the_trolley(t: T) -> void:
	var level := preload("res://client/level.gd").new()
	const Furniture = preload("res://sim/furniture.gd")
	var empty: Array[Furniture.Piece] = []
	t.check(level.pieces.is_same_typed(empty), "a floor with no props supplies a typed empty piece list")
	level.free()

func _segments(view: View, side: String) -> Vector2:
	var a := _bone(view, "upperarm" + side).origin
	var b := _bone(view, "forearm" + side).origin
	var c := _bone(view, "hand" + side).origin
	return Vector2(a.distance_to(b), b.distance_to(c))

## The owner's playtest, 19 Nov: the fingers "just keep growing". Holding the trolley rewrites the arm
## bones every frame; the arm and fingers must stay their own length however long it walks.
func test_the_arms_and_fingers_keep_their_length_over_many_frames(t: T) -> void:
	var view := _view()
	view.show_pose(_pose("walk", 0.0), true)
	var start := {}
	for side: String in [".L", ".R"]:
		start[side] = _segments(view, side)
	var finger := -1
	for i in view.skel.get_bone_count():
		if view.skel.get_bone_name(i).to_lower().contains("index") or view.skel.get_bone_name(i).to_lower().contains("finger"):
			finger = i
			break
	var finger_scale := view.skel.get_bone_global_pose(finger).basis.get_scale().length() if finger >= 0 else 0.0
	for f in 600:
		view.show_pose(_pose("walk" if f % 200 < 150 else "idle", f * 0.016, false, f * 0.02), true)
	for side: String in [".L", ".R"]:
		var now := _segments(view, side)
		var was: Vector2 = start[side]
		t.check(absf(now.x - was.x) < 0.01 and absf(now.y - was.y) < 0.01, "the %s arm keeps its length (%s then %s)" % [side, was, now])
	if finger >= 0:
		var grown := view.skel.get_bone_global_pose(finger).basis.get_scale().length()
		t.check(grown <= finger_scale * 1.05 + 0.001, "the fingers keep their size (%.4f then %.4f)" % [finger_scale, grown])
	for i in view.skel.get_bone_count():
		var s := view.skel.get_bone_pose_scale(i)
		if not s.is_equal_approx(view.skel.get_bone_rest(i).basis.get_scale()):
			t.check(false, "bone %s keeps its rest scale (now %s)" % [view.skel.get_bone_name(i), s])
			break
	view.free()

## The owner's playtest, 19 Nov: the Orderly's breathing was heard from way too far away. The throat
## rattle (the farthest of its breathing sounds) is now silent beyond 10 m; the slow breath beyond 8 m.
func test_the_orderly_breathing_is_not_heard_from_far_away(t: T) -> void:
	for d: float in [10.5, 14.0, 20.0, 26.0]:
		t.eq(Sfx.breath_db(d, 0.0, "rattle"), -80.0, "the rattle is silent at %.1f m" % d)
		t.eq(Sfx.breath_db(d, 0.0), -80.0, "the slow breath is silent at %.1f m" % d)
	t.check(Sfx.breath_db(4.0, 0.0, "rattle") > -80.0, "the rattle is still heard close by")

## The owner's playtest, 19 Nov: the Orderly was heard through the floor above. Its breath and rattle
## belong to its own storey: standing, creeping or under it, an ear on another storey is a different one.
func test_the_orderly_is_not_heard_through_a_floor(t: T) -> void:
	for level in 3:
		var feet := level * Sfx.LH
		t.eq(Sfx.storey_of_feet(feet), level, "feet on storey %d" % level)
		for eye: float in [1.0, 1.6, 1.75]:
			t.eq(Sfx.storey_of_eye(feet + eye), level, "an eye %.2f m up on storey %d is on it" % [eye, level])
	t.check(Sfx.storey_of_eye(Sfx.LH + 1.6) != Sfx.storey_of_feet(0.0), "the floor above is another storey")
	t.check(Sfx.storey_of_eye(1.6) != Sfx.storey_of_feet(Sfx.LH), "the floor below is another storey")

## The owner's playtest, 19 Nov: standing perfectly still, its arm and fingers grew as he watched. Every
## pose, and the same held frame posed again and again, keeps every bone below the hips its own length.
func test_no_bone_stretches_in_any_pose_or_while_held_still(t: T) -> void:
	var view := _view()
	var sk := view.skel
	var worst := 1.0
	var at := ""
	var frames: Array = []
	for a: String in ["walk", "idle", "reach", "bend", "duck"]:
		for k in 40:
			frames.append(_pose(a, k * 0.03, a == "bend", k * 0.05))
	for k in 400:
		frames.append(_pose("idle", 0.5))   # held: the very same frame, posed again every frame
	for pose: Dictionary in frames:
		view.show_pose(pose, true)
		sk.force_update_all_bone_transforms()
		for i in sk.get_bone_count():
			var p := sk.get_bone_parent(i)
			if p < 0 or sk.get_bone_name(i) == "hips":
				continue
			var r := sk.get_bone_global_rest(i).origin.distance_to(sk.get_bone_global_rest(p).origin)
			var ratio := sk.get_bone_global_pose(i).origin.distance_to(sk.get_bone_global_pose(p).origin) / maxf(r, 0.0001)
			if absf(ratio - 1.0) > absf(worst - 1.0):
				worst = ratio
				at = "%s in %s" % [sk.get_bone_name(i), pose.anim]
	t.check(absf(worst - 1.0) < 0.02, "every bone keeps its length (worst %.3f, %s)" % [worst, at])
	view.free()

## RB1: a held hunt briefly pitches the torso forward from host strain. Feet, root, trolley,
## and the regular held pose keep their places regardless of how often it is drawn.
func test_held_hunt_strain_is_cosmetic_and_host_driven(t: T) -> void:
	var view := _view()
	var fresh := _view()
	var pose := _pose("walk", 0.25)
	view.show_pose(pose, true)
	var start := _bone(view, "head")
	var feet := [_bone(view, "foot.L"), _bone(view, "foot.R")]
	var hips := _bone(view, "hips")
	var root := view.transform
	var cart := view.trolley.transform
	for gate: Array in [[0.0, true, true, "hunting"], [1.0, false, true, "hunting"],
		[1.0, true, false, "hunting"], [1.0, true, true, "windUp"]]:
		view.set_held_hunt_strain(gate[0], gate[1], gate[2], gate[3])
		view.show_pose(pose, true)
		t.check(_bone(view, "head").is_equal_approx(start), "flinch requires an enabled, confirmed held hunt")
	view.set_held_hunt_strain(1.0, true, true, "hunting")
	view.show_pose(pose, true)
	var flinch := _bone(view, "head")
	t.check(flinch.origin.distance_to(start.origin) > 0.025, "the upper body flinches during the held hunt")
	fresh.set_held_hunt_strain(1.0, true, true, "hunting")
	fresh.show_pose(pose, true)
	t.check(_bone(fresh, "head").is_equal_approx(flinch), "another client draws the same flinch without frame history")
	for i in 30:
		view.show_pose(pose, true)
		t.check(_bone(view, "head").is_equal_approx(flinch), "drawing the same host strain cannot accumulate a flinch")
		t.check(_bone(view, "foot.L").is_equal_approx(feet[0]) and _bone(view, "foot.R").is_equal_approx(feet[1]),
			"the feet stay fixed through the flinch")
		t.check(_bone(view, "hips").is_equal_approx(hips), "hips keep their held pose")
		t.eq(view.transform, root, "root follows the held authoritative frame")
		t.eq(view.trolley.transform, cart, "the trolley stays still")
	view.set_held_hunt_strain(0.0, true, true, "hunting")
	view.show_pose(pose, true)
	t.check(_bone(view, "head").is_equal_approx(start), "the flinch ends at the ordinary held pose")
	view.set_held_hunt_strain(1.0, true, true, "hunting")
	view.show_pose(pose, true)
	view.set_held_hunt_strain(0.0, true, true, "hunting")
	view.show_pose(pose, true)
	t.check(_bone(view, "head").is_equal_approx(start), "switching off during a flinch restores the pose")
	view.second_look = true
	view.set_held_hunt_strain(0.0, true, true, "hunting")
	view.show_pose(pose, true)
	t.check(_bone(view, "head").is_equal_approx(start), "the second Orderly stays still when its own strain is zero")
	view.set_held_hunt_strain(1.0, true, true, "hunting")
	view.show_pose(pose, true)
	t.check(_bone(view, "head").origin.distance_to(start.origin) > 0.025, "the second Orderly also flinches")
	# A stale held-hunt flag cannot ever overlay a reach or bend.
	view.show_pose(_pose("reach", 0.25), true)
	fresh.show_pose(_pose("reach", 0.25), true)
	t.check(not view.straining and not fresh.straining, "the reach never gets a flinch")
	view.bellydance_on_catch = true
	view.show_pose(_pose("bend", 3.0, true), true)
	t.check(not view.straining, "the catch and the dance never get a flinch")
	view.free()
	fresh.free()

## His steps fit the metres he makes, short or long: over a push of any length a foot that is down stays where it is in the
## room, and none is ever farther from the hips than the leg is long.
func test_the_steps_fit_the_length_of_the_push(t: T) -> void:
	for push: Vector2 in [Vector2(0.0, 0.3), Vector2(0.25, 0.3), Vector2(1.0, 0.5), Vector2(1.5, 0.9), Vector2(2.0, 0.5), Vector2(2.0, 1.6), Vector2(3.0, 1.0)]:
		var view := _view()
		var last := {}
		var slid := {"foot.L": 0.0, "foot.R": 0.0}
		var stretch := 0.0
		var pose := _pose("idle", 0.25)
		view.show_pose(pose, true)
		var floor_y := {"foot.L": _bone(view, "foot.L").origin.y, "foot.R": _bone(view, "foot.R").origin.y}
		var first := {"foot.L": _bone(view, "foot.L").origin, "foot.R": _bone(view, "foot.R").origin}
		var head := _bone(view, "head").origin
		var lurch := 0.0
		var frames := ceili(push.y * 60.0)
		for i in frames + 1:
			var u := float(i) / frames
			pose.z = -push.x * smoothstep(0.0, 1.0, u)
			view.set_shove(u, "hunting", push)
			view.show_pose(pose, true)
			lurch = maxf(lurch, _bone(view, "head").origin.distance_to(head))
			for b: String in slid:
				var at := _bone(view, b).origin
				var p := view.to_global(view.model.transform * at)
				if last.has(b) and at.y < floor_y[b] + 0.012 and last[b][1]:
					slid[b] += Vector2(p.x - last[b][0].x, p.z - last[b][0].z).length()
				last[b] = [p, at.y < floor_y[b] + 0.012]
				stretch = maxf(stretch, absf(at.z - first[b].z))
		t.check(slid["foot.L"] < 0.05 and slid["foot.R"] < 0.05, "%s: no foot slides (%s)" % [push, slid])
		t.check(stretch < 0.75, "%s: no foot is %.2f m from where it hangs" % [push, stretch])
		t.check(lurch > 0.03, "%s: he throws himself (%.2f m)" % [push, lurch])
		view.free()

## From the bracing into the push nothing springs: the head does not come up again, and the feet step on from the stride he
## was held in. Drawn at 60 frames a second, from the held walk and from standing.
func test_no_jump_from_the_held_pose_into_the_push(t: T) -> void:
	for anim: String in ["walk", "idle"]:
		for stride: float in [0.1, 0.35, 0.6]:
			var view := _view()
			view._stride = stride
			var last := {}
			var most := {"head": 0.0, "foot.L": 0.0, "foot.R": 0.0}
			var back := 0.0
			for i in 80:
				var at := i / 60.0
				var u := clampf((at - 0.65) / 0.5, 0.0, 1.0)
				var pose := _pose(anim, 0.25)
				pose.z = -smoothstep(0.0, 1.0, u)
				view.set_held_hunt_strain(at / 0.65 if u == 0.0 else 0.0, true, true, "hunting")
				view.set_shove(u if u < 1.0 else 0.0, "hunting")
				view.show_pose(pose, true)
				for b: String in most:
					var p := view.skel.global_transform * _bone(view, b).origin
					if last.has(b):
						most[b] = maxf(most[b], p.distance_to(last[b]))
						if b == "head" and u > 0.0 and u < 0.4:
							back = maxf(back, maxf(p.z - last[b].z, p.y - last[b].y))
					last[b] = p
			t.check(absf(view._stride - stride) < 0.0001, "%s: a push is no walk, his stride waits" % anim)
			t.check(back < 0.005, "%s: the head does not spring back or up (%.3f m in a frame)" % [anim, back])
			t.check(most["foot.L"] < 0.16 and most["foot.R"] < 0.16, "%s: no foot jumps (%s)" % [anim, most])
			view.free()

## A real shove is drawn at the host's root and uses two distinct bracing steps instead of a
## walk cycle. Repeated rendering, catch interruption, and settling do not accumulate poses.
func test_shove_stumbles_and_braces_instead_of_walking(t: T) -> void:
	var view := _view()
	var fresh := _view()
	var pose := _pose("idle", 0.25)
	view.show_pose(pose, true)
	var left := _bone(view, "foot.L")
	var right := _bone(view, "foot.R")
	var head := _bone(view, "head")
	var steps := [0.21, 0.71]
	for progress: float in steps:
		pose.z = -smoothstep(0.0, 1.0, progress)
		view.set_shove(progress, "hunting")
		view.show_pose(pose, true)
		fresh.set_shove(progress, "hunting")
		fresh.show_pose(pose, true)
		t.eq(str(view.ap.assigned_animation), "mixamo_idle", "a shove is performed over the idle clip")
		t.check(view.position.is_equal_approx(Vector3(0, 0, pose.z)), "only the authoritative frame moves the root")
		t.check(_bone(view, "head").origin.distance_to(head.origin) > 0.03, "the torso overbalances as it jerks")
		var lifting := "foot.R" if progress < 0.42 else "foot.L"
		var other := "foot.L" if progress < 0.42 else "foot.R"
		var base_lift := right if progress < 0.42 else left
		var base_other := left if progress < 0.42 else right
		t.check(_bone(view, lifting).origin.y > base_lift.origin.y + 0.025, "the %s swings clear of the floor" % lifting)
		t.check(absf(_bone(view, other).origin.y - base_other.origin.y) < 0.12, "the other foot stays near the floor")
		for bone: String in ["head", "hips", "foot.L", "foot.R", "shin.L", "shin.R"]:
			t.check(_bone(view, bone).is_equal_approx(_bone(fresh, bone)), "the same progress produces the same %s" % bone)
		for i in 10:
			view.show_pose(pose, true)
			t.check(_bone(view, lifting).is_equal_approx(_bone(fresh, lifting)), "the stumble does not accumulate with frames")
	view.set_shove(1.0, "hunting")
	pose.z = -1.0
	view.show_pose(pose, true)
	t.check(_bone(view, "foot.L").is_equal_approx(left) and _bone(view, "foot.R").is_equal_approx(right), "both feet settle as the jerk ends")
	t.check(_bone(view, "head").is_equal_approx(head), "the torso settles")
	view.set_shove(0.3, "windUp")
	view.show_pose(pose, true)
	t.check(_bone(view, "head").is_equal_approx(head), "wind-up never gets a shove pose")
	view.set_shove(0.3, "hunting")
	view.show_pose(pose, true)
	view.show_pose(_pose("bend", 0.5, true), true)
	t.check(view._stumble_rest.is_empty(), "catching interrupts the stumble")
	view.free()
	fresh.free()

## Straining, his outline moves far enough to be seen against a wall from the front and from the side: head and shoulders. Feet,
## hips, trolley and the place he stands in do not. Both hands hold on to the handle.
func test_he_visibly_strains_against_the_stare(t: T) -> void:
	for anim: String in ["walk", "idle"]:
		for watched: bool in [true, false]:
			for pull: float in [0.7, 1.0, -0.7, -1.0]:
				var view := _view()
				if watched:
					view.set_watched(Vector3(0.0, 1.65, -3.0))
				view._stride = 0.35
				var pose := _pose(anim, 0.4)
				var bones := ["head", "head_end", "upperarm.L", "upperarm.R", "foot.L", "foot.R", "hips"]
				var was := {}
				view.show_pose(pose, true)
				for b: String in bones:
					was[b] = _bone(view, b).origin
				var cart := view.trolley.transform
				view.set_held_hunt_strain(1.0, true, true, "hunting", pull, 20.0)
				view.show_pose(pose, true)
				var by := {}
				for b: String in bones:
					by[b] = _bone(view, b).origin - (was[b] as Vector3)
				var what := "%s, watched %s, %.1f: %s" % [anim, watched, pull, by]
				t.check(signf((by["head_end"] as Vector3).x) == signf(pull) and absf((by["head_end"] as Vector3).x) > 0.28, "the head goes to that side, " + what)
				t.check((by["head_end"] as Vector3).z > 0.08, "and forward, " + what)
				var higher := (by["upperarm.L"] as Vector3).y - (by["upperarm.R"] as Vector3).y
				t.check(absf(higher) > 0.05, "one shoulder comes up over the other, " + what)
				for b: String in ["foot.L", "foot.R", "hips"]:
					t.check((by[b] as Vector3).length() < 0.0005, b + " stays, " + what)
				t.check(view.trolley.transform == cart and view.position == Vector3.ZERO, "he and the trolley stay where they are")
				for side: String in [".L", ".R"]:
					var grip: Node3D = view._grip_left if side == ".L" else view._grip_right
					t.check((view.skel.global_transform * _bone(view, "hand" + side).origin).distance_to(grip.global_position) < 0.02, "the hand%s holds on, %s %.1f: %.3f m off" % [side, anim, pull, (view.skel.global_transform * _bone(view, "hand" + side).origin).distance_to(grip.global_position)])
				view.free()

## The frames of a screen change nothing: at the same time of the host 30 and 144 a second draw the same bones, in the brace, in
## the push after it, and in what is left of one that was cut off.
func test_every_frame_rate_draws_the_same_strain(t: T) -> void:
	for cut: float in [INF, 1.1, 2.25]:
		var seen := {}
		for rate: int in [30, 144]:
			var view := _view()
			var rows: Array = []
			for i in 3 * rate + 1:
				var at := float(i) / rate
				var u := clampf((at - 2.0) / 0.5, 0.0, 1.0)
				var off := at >= cut or u >= 1.0
				view.set_held_hunt_strain(clampf(at / 0.2, 0.0, 1.0) if u == 0.0 and not off else 0.0, true, true, "hunting", -0.8, 100.0 + at)
				view.set_shove(0.0 if off else u, "hunting", Vector2(1.0, 0.5))
				view.show_pose(_pose("walk", 0.4), true)
				# Both have a frame at each sixth of a second; not at the instants of the change itself, which a slow screen draws late.
				if i % (rate / 6) == 0:
					rows.append([at, _bone(view, "head_end").origin, _bone(view, "hand.L").origin, _bone(view, "foot.L").origin])
			seen[rate] = rows
			view.free()
		for k: int in (seen[30] as Array).size():
			for j in 3:
				var apart: float = (seen[30][k][j + 1] as Vector3).distance_to(seen[144][k][j + 1])
				t.check(apart < (0.08 if seen[30][k][0] >= minf(cut, 2.5) and seen[30][k][0] < minf(cut, 2.5) + View.EASE else 0.002), "cut at %.2f, %.2f s: %.3f m apart" % [cut, seen[30][k][0], apart])

## A brace or a push that is switched off or cut short does not make him snap back.
func test_cut_short_he_eases_back(t: T) -> void:
	for cut: float in [0.6, 1.05, 1.2, 1.35]:
		var view := _view()
		var last := {}
		var most := 0.0
		var rest := Vector3.ZERO
		view.show_pose(_pose("walk", 0.4), true)
		rest = _bone(view, "head_end").origin
		var out := 0.0
		for i in 144:
			var at := i / 60.0
			var u := clampf((at - 1.0) / 0.5, 0.0, 1.0)
			var on := at < cut
			view.set_held_hunt_strain(clampf(at / 0.2, 0.0, 1.0) if on and u == 0.0 else 0.0, true, true, "hunting", 1.0, 50.0 + at)
			view.set_shove(u if on else 0.0, "hunting", Vector2(1.0, 0.5))
			view.show_pose(_pose("walk", 0.4), true)
			for b: String in ["head_end", "foot.L", "foot.R", "hand.R"]:
				var p := _bone(view, b).origin
				if last.has(b) and at >= cut:
					most = maxf(most, p.distance_to(last[b]))
				last[b] = p
			if at < cut:
				out = maxf(out, (last["head_end"] as Vector3).distance_to(rest))
		t.check(out > 0.3 and most < 0.08, "cut at %.2f s: out by %.2f m, at most %.3f m back in a frame" % [cut, out, most])
		t.check(_bone(view, "head_end").origin.distance_to(rest) < 0.001, "and he is as he was")
		view.free()
