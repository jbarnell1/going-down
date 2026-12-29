# MR1: the Rigger's second figure, the owner's Meshy model rigged by hand (assets_src/blender/rigger/build_rigger_v2.py,
# godot/assets/ward/rigger_v2.glb), shown unless the game was started with `figures=old` (client/figures.gd).
#   1. It has today's climb clip with today's length, and its own clips: climb, hang, reach, search, withdraw.
#   2. Its skeleton has exactly eight leg chains of four bones and one arm (at least six bones shoulder to wrist).
#   3. No vertex of a leg carries weight from another leg; the arm's vertices only from the arm.
#   4. Placed by the Ward's view while he searches, his wrist is at the house's shoulder, his own hand is folded away,
#      and the search hand is at the arm's last point, as for today's figure.
#   5. With no argument the view loads the new figure; with figures=old today's files, wrist and clip, and no lamp.
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const House = preload("res://sim/ward/house.gd")
const Ward = preload("res://sim/ward/state.gd")

const CLIPS := {"climb": 2.5, "hang": 4.0, "reach": 1.5, "search": 2.0, "withdraw": 1.2}

static func _player(scene: Node) -> AnimationPlayer:
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	return players[0] as AnimationPlayer if not players.is_empty() else null

static func _skeleton(scene: Node) -> Skeleton3D:
	var found := scene.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null

## The leg a bone belongs to ("L1".."R4"), or "" for any other bone.
static func leg_of(bone: String) -> String:
	return bone.get_slice("_", 1) if bone.begins_with("leg_") else ""

func test_the_clips_are_there_with_their_lengths(t: T) -> void:
	var today := (load(View.RIGGER_PATH) as PackedScene).instantiate()
	var figure := (load(View.RIGGER_V2_PATH) as PackedScene).instantiate()
	var old_player := _player(today)
	var player := _player(figure)
	if not t.check(old_player != null and player != null, "both figures have an animation player"):
		today.free()
		figure.free()
		return
	var old_clip := old_player.get_animation(&"Rigger Climb")
	var clip: Animation = player.get_animation(&"Rigger Climb") if player.has_animation(&"Rigger Climb") else null
	t.check(old_clip != null and clip != null and absf(clip.length - old_clip.length) < 0.02,
		"\"Rigger Climb\" has today's length (%.3f s, today %.3f s)" % [clip.length if clip else -1.0, old_clip.length if old_clip else -1.0])
	for name: String in CLIPS:
		var a: Animation = player.get_animation(name) if player.has_animation(name) else null
		t.check(a != null and absf(a.length - float(CLIPS[name])) < 0.02 and a.get_track_count() >= 40,
			"%s: %.2f s (want %.2f), %d tracks" % [name, a.length if a else -1.0, CLIPS[name], a.get_track_count() if a else 0])
	today.free()
	figure.free()

func test_eight_legs_and_one_arm(t: T) -> void:
	var figure := (load(View.RIGGER_V2_PATH) as PackedScene).instantiate()
	var skeleton := _skeleton(figure)
	if not t.check(skeleton != null, "the figure has a skeleton"):
		figure.free()
		return
	var legs := {}
	for i in skeleton.get_bone_count():
		var leg := leg_of(skeleton.get_bone_name(i))
		if leg != "":
			legs[leg] = int(legs.get(leg, 0)) + 1
	t.eq(legs.size(), 8, "eight legs (%s)" % [legs.keys()])
	for leg: String in legs:
		# Each chain is coxa > femur > tibia > tarsus, each the parent of the next.
		var names := ["coxa", "femur", "tibia", "tarsus"]
		var linked := true
		for k in range(1, 4):
			var child := skeleton.find_bone("leg_%s_%s" % [leg, names[k]])
			var parent := skeleton.find_bone("leg_%s_%s" % [leg, names[k - 1]])
			linked = linked and child >= 0 and parent >= 0 and skeleton.get_bone_parent(child) == parent
		t.check(legs[leg] == 4 and linked, "leg %s is one chain of four bones" % leg)
	var hands := 0
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_name(i) == "hand":
			hands += 1
	t.eq(hands, 1, "one hand")
	var chain := 0
	var at := skeleton.get_bone_parent(skeleton.find_bone("hand"))
	while at >= 0 and skeleton.get_bone_name(at).begins_with("arm_"):
		chain += 1
		at = skeleton.get_bone_parent(at)
	t.check(chain >= 6, "one arm of %d bones from shoulder to wrist (want at least six)" % chain)
	var lamp := figure.find_child("Lamp", true, false) as Node3D
	t.check(lamp != null, "the helmet carries its Lamp marker")
	figure.free()

func test_no_leg_vertex_is_weighted_to_another_leg(t: T) -> void:
	var figure := (load(View.RIGGER_V2_PATH) as PackedScene).instantiate()
	var skeleton := _skeleton(figure)
	var meshes := figure.find_children("*", "MeshInstance3D", true, false)
	if not t.check(skeleton != null and meshes.size() == 1, "one skinned mesh (%d)" % meshes.size()):
		figure.free()
		return
	var instance := meshes[0] as MeshInstance3D
	var skin := instance.skin
	var vertices := 0
	var crossed := 0
	var per_leg := {}
	for s in instance.mesh.get_surface_count():
		var arrays := instance.mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var per := bones.size() / maxi(1, count)
		for v in count:
			vertices += 1
			var seen := {}
			for k in per:
				if weights[v * per + k] <= 0.0:
					continue
				var bind := bones[v * per + k]
				var bone := skin.get_bind_bone(bind)
				var name: String = skin.get_bind_name(bind) if bone < 0 else skeleton.get_bone_name(bone)
				var leg := leg_of(name)
				if leg != "":
					seen[leg] = true
			if seen.size() > 1:
				crossed += 1
			for leg: String in seen:
				per_leg[leg] = int(per_leg.get(leg, 0)) + 1
	t.check(vertices > 15000, "the mesh was read (%d vertices)" % vertices)
	t.eq(per_leg.size(), 8, "every leg moves vertices (%s)" % [per_leg])
	t.eq(crossed, 0, "no vertex carries weight from two legs")
	figure.free()

## A Ward view searching in house 0, as test_floor_media poses today's figure.
## force: 1 asks for the new figures, 0 for today's, -1 leaves the view as it builds itself (the shared switch).
static func _searching(force: int) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var view := View.new(8143, Vector3.ZERO)
	view.own_hud = false
	if force >= 0:
		view.figures_new = force == 1
	tree.root.add_child(view)
	var room: Dictionary = view.houses[0]
	var fixture: House = room.fixture
	var shoulder := fixture.to_world(fixture.shoulder)
	var reach := fixture.to_world(fixture.shoulder + Vector3(0, -0.4, 1.0))
	var tip := fixture.to_world(fixture.shoulder + Vector3(0, -0.6, 2.0))
	var ward := {"encounter": "searching", "house": 0, "startedAt": 0.0,
		"armPoints": [[reach.x, reach.y, reach.z], [tip.x, tip.y, tip.z]]}
	view._show_rigger(ward, Ward.WARN_SECONDS + Ward.CLIMB_SECONDS + 5.0)
	return {"view": view, "shoulder": shoulder, "tip": tip}

func test_the_wrist_lands_at_the_house_shoulder(t: T) -> void:
	var r := _searching(1)
	var view: View = r.view
	t.check(view.rigger.scene_file_path == View.RIGGER_V2_PATH, "figures=new loads %s (%s)" % [View.RIGGER_V2_PATH, view.rigger.scene_file_path])
	t.eq(view.climb_animation, &"Rigger Climb", "the view plays today's clip name on the new figure")
	var skeleton := _skeleton(view.rigger)
	var hand := skeleton.find_bone("hand")
	var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(hand).origin
	t.check(wrist.distance_to(r.shoulder) < 0.02, "his wrist (the hand bone, posed) is at the house's shoulder (%.3f m off)" % wrist.distance_to(r.shoulder))
	var placed: Vector3 = view.rigger.position + view.rigger.basis * View.RIGGER_WRIST_V2
	t.check(placed.distance_to(r.shoulder) < 0.01, "RIGGER_WRIST_V2 places him there (%.3f m off)" % placed.distance_to(r.shoulder))
	var folded := skeleton.get_bone_global_pose(hand).basis.get_scale()
	t.check(folded.x < 0.1 and folded.y < 0.1 and folded.z < 0.1, "his own hand is folded away while the search hand works (scale %s)" % folded)
	t.check(view.hand.visible and view.hand.position.distance_to(r.tip) < 0.01, "the search hand is at the end of the arm (%.3f m off)" % view.hand.position.distance_to(r.tip))
	var light: OmniLight3D = view.lamp_light
	t.check(light != null and light.is_inside_tree() and light.omni_range <= 3.5 and light.light_energy <= 1.0 and not light.shadow_enabled,
		"the helmet lamp is weak and short (range %.1f m, energy %.1f)" % [light.omni_range if light else -1.0, light.light_energy if light else -1.0])
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin
	t.check(light != null and light.global_position.distance_to(head) < 1.5, "the lamp rides the head (%.2f m from the head bone)" % (light.global_position.distance_to(head) if light else -1.0))
	view.free()

func test_with_no_argument_the_new_figure_loads(t: T) -> void:
	t.eq(Figures.override, "", "the shared override is clear")
	t.check(not OS.get_cmdline_user_args().has("figures=old") and View.new_figures(), "the tests run without figures=old: the new figures")
	var r := _searching(-1)
	var view: View = r.view
	t.check(view.figures_new, "the view asks for the new figures")
	t.check(view.rigger.scene_file_path == View.RIGGER_V2_PATH, "the new figure loads (%s)" % view.rigger.scene_file_path)
	t.eq(view.rigger_wrist, View.RIGGER_WRIST_V2, "the new figure's wrist")
	t.check(view.lamp_light != null, "the helmet lamp is lit while he searches")
	view.free()

func test_with_figures_old_nothing_changes(t: T) -> void:
	Figures.override = "old"
	t.check(not View.new_figures(), "figures=old: not the new figures")
	var r := _searching(-1)
	Figures.override = ""
	var view: View = r.view
	t.check(view.rigger.scene_file_path == View.RIGGER_PATH, "today's figure loads (%s)" % view.rigger.scene_file_path)
	t.eq(view.rigger_wrist, View.RIGGER_WRIST, "today's wrist")
	t.check(str(view.climb_animation).contains("Rigger Climb"), "today's clip (%s)" % view.climb_animation)
	t.check(view.lamp_light == null and view.rigger.find_child("Lamp", true, false) == null, "no lamp")
	var wrist: Vector3 = view.rigger.position + view.rigger.basis * View.RIGGER_WRIST
	t.check(wrist.distance_to(r.shoulder) < 0.01, "today's wrist is at the house's shoulder (%.3f m off)" % wrist.distance_to(r.shoulder))
	view.free()

## RA2. In a window the head leads the chest without carrying the extended
## arm away from its socket. The search around a corner is blind.
func test_the_head_leads_and_the_wrist_stays_on_the_host_arm(t: T) -> void:
	var view: View = _searching(1).view
	var sk := _skeleton(view.rigger)
	var head := sk.find_bone("head")
	var chest := sk.find_bone("chest")
	var wrist := sk.find_bone("hand")
	var block := {"encounter": "searching", "house": 0, "armPoints": [[0.79, 2.48, 4.96], [2.5, 2.48, 5.3], [2.5, 2.48, 8.0]],
		"rigger": {"at": [0, 0, 0], "rot": [0, 0, 0, 1], "out": true}}
	var held := Basis.IDENTITY
	var error := 0.0
	var still := 0.0
	for frame in 49:
		# Only the far end behind the bend moves. It must not pull his gaze.
		if frame == 30:
			block.armPoints[2] = [-2.0, 2.48, 8.0]
		view._show_roaming(block, 10.0 + frame / 24.0)
		sk.reset_bone_poses()
		var before := sk.get_bone_global_pose(wrist)
		view.watch._process_modification()
		var after := sk.get_bone_global_pose(wrist)
		error = maxf(error, before.origin.distance_to(after.origin))
		var face := sk.get_bone_global_pose(head).basis * sk.get_bone_global_rest(head).basis.inverse()
		var lean := sk.get_bone_global_pose(chest).basis * sk.get_bone_global_rest(chest).basis.inverse()
		if frame == 4:
			t.check(face.z.x > 0.18 and absf(lean.z.x) < 0.001, "the head turns first")
		if frame == 24:
			held = face
			t.check(face.z.x > 0.45 and lean.z.x > 0.05, "the shoulders follow toward the opening")
		if frame > 29:
			still = maxf(still, held.z.distance_to(face.z))
	t.check(still < 0.001, "his face stays on the visible segment after the hand turns a corner")
	t.check(error < 0.001, "the wrist stays anchored (worst %.6f m)" % error)
	t.check(view.hand.position.distance_to(Vector3(-2, 2.48, 8)) < 0.001, "the palm stays at the host tip")
	var skin: PackedVector3Array = view.ribbon.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var end := -INF
	for vertex in skin:
		end = maxf(end, (vertex - view.hand.position).dot(view.hand.basis.z))
	t.check(end > -0.10 and end < -0.06, "the arm ends inside the wrist, clear of the knuckles (%.3f)" % end)
	block.encounter = "climbing"
	view._show_roaming(block, 13.0)
	t.check(not view.watch.active, "the climbing clip takes over again")
	# The screen's roaming model and Ward hold references to one another.
	view.walk_model.roam = null
	view.free()

func test_after_a_search_he_listens_once_at_the_opening(t: T) -> void:
	var view: View = _searching(1).view
	var sk := _skeleton(view.rigger)
	var head := sk.find_bone("head")
	var wrist := sk.find_bone("hand")
	var block := {"encounter": "searching", "house": 0, "armPoints": [[0.79, 2.48, 4.96], [2.5, 2.48, 5.3]],
		"rigger": {"at": [0, 0, 0], "rot": [0, 0, 0, 1], "out": true}}
	for frame in 48:
		view._show_roaming(block, 10.0 + frame / 24.0)
	block.armPoints = []
	block.encounter = "lingering"
	block.house = -1
	var start := Transform3D.IDENTITY
	var previous := Transform3D.IDENTITY
	var slip := 0.0
	var jump := 0.0
	for frame in 169:
		view._show_roaming(block, 12.0 + frame / 24.0)
		sk.reset_bone_poses()
		var anchor := sk.get_bone_global_pose(wrist)
		if view.watch.active:
			view.watch._process_modification()
		var face := sk.get_bone_global_pose(head)
		var hand := sk.get_bone_global_pose(wrist)
		slip = maxf(slip, anchor.origin.distance_to(hand.origin))
		if frame == 0:
			start = face
			t.check(not view.hand.visible and not view.watch.fracture.playing, "arm and stretch sound are gone")
		else:
			jump = maxf(jump, previous.origin.distance_to(face.origin))
		previous = face
		if frame == 15:
			t.check(start.basis.y.distance_to(face.basis.y) > 0.20 and start.origin.distance_to(face.origin) < 0.001, "head tips before the shoulders move")
		if frame == 48 or frame == 66:
			var travel := start.origin.distance_to(face.origin)
			t.check(travel > 0.10 and travel < 0.48, "shoulders carry the head into a held lean (%.3f m)" % travel)
			t.check(start.basis.z.distance_to(face.basis.z) < 0.001, "gaze stays on the opening")
	t.check(jump < 0.05 and slip < 0.001, "smooth release, fixed wrist (max step %.4f m, slip %.5f m)" % [jump, slip])
	t.check(not view.watch.active, "the pose releases and does not repeat while he waits")
	view.walk_model.roam = null
	view.free()

func test_fingers_close_at_the_probe_inside_the_palm_radius(t: T) -> void:
	var view: View = _searching(1).view
	var watch := view.watch
	var palm := watch.palm
	var opening := 0.0
	var reaching := 0.0
	var probing := 0.0
	for frame in 61:
		var points := [[0, 0, 0], [0, 0, minf(1.6, frame / 24.0)]]
		watch.search(frame / 24.0, Transform3D.IDENTITY, points)
		if frame == 5:
			opening = palm.get_blend_shape_value(0)
		if frame == 30:
			reaching = palm.get_blend_shape_value(0)
		if frame == 60:
			probing = palm.get_blend_shape_value(0)
	t.check(opening > 0.4 and reaching < 0.05 and probing > 0.8, "unfold at the sill and curl when the palm stops %.2f/%.2f/%.2f" % [opening, reaching, probing])
	var mesh := palm.mesh as ArrayMesh
	for s in mesh.get_surface_count():
		var rest: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var bent: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[0][Mesh.ARRAY_VERTEX]
		var extent := 0.0
		var motion := 0.0
		for i in rest.size():
			extent = maxf(extent, bent[i].length())
			motion = maxf(motion, rest[i].distance_to(bent[i]))
		t.check(extent <= 0.149 and motion > 0.04, "surface %d curls inside the original envelope (%.3f m, motion %.3f m)" % [s, extent, motion])
	watch.clear()
	t.check(is_zero_approx(palm.get_blend_shape_value(0)), "the next encounter starts open")
	view.free()

func test_tendons_turn_the_corner_and_drop_without_flipping(t: T) -> void:
	var view: View = _searching(1).view
	var path := PackedVector3Array([Vector3.ZERO, Vector3.RIGHT * 2, Vector3(2, -2, 0), Vector3(2, -2, 3)])
	var points := View._sections(View.rounded(path))
	var along := PackedFloat32Array([0.0])
	for i in range(1, points.size()):
		along.append(along[-1] + points[i].distance_to(points[i - 1]))
	var rings := view._forearm(points, along, 12, 0.08)
	var knuckle := 0.0
	var flat := 0.0
	var turn := 1.0
	for i in range(1, points.size() - 1):
		var outward := points[i - 1].direction_to(points[i]) - points[i].direction_to(points[i + 1])
		for j in 12:
			var spoke := rings[i][j] - points[i]
			var prior := rings[i - 1][j] - points[i - 1]
			turn = minf(turn, prior.normalized().dot(spoke.normalized()))
			var opposite := points[i].distance_to(rings[i][(j + 6) % 12])
			if outward.dot(spoke.normalized()) > 0.25:
				knuckle = maxf(knuckle, spoke.length() - opposite)
			if outward.is_zero_approx():
				flat = maxf(flat, spoke.length() - points[i].distance_to(rings[i][(j + 3) % 12]))
	t.check(turn > 0.65, "no rolled skin through a vertical drop (%.3f)" % turn)
	t.check(knuckle > 0.024 and flat > 0.018, "outside of bend stands proud and tendons break the circle (%.3f / %.3f)" % [knuckle, flat])
	t.check(absf(rings[-1][0].distance_to(path[-1]) - 0.035) < 0.001, "wrist seam stays narrow")
	view.free()

func test_cracks_only_on_fresh_stretch_in_the_room(t: T) -> void:
	var view: View = _searching(1).view
	var watch := view.watch
	var sound := watch.fracture
	var pose := Transform3D.IDENTITY
	watch.search(0.0, pose, [])
	watch.search(0.2, pose, [[0, 0, 0], [0.4, 0, 0]])
	t.check(sound.stream == null, "quiet at the sill")
	watch.search(0.3, pose, [[0, 0, 0], [0.6, 0, 0]])
	# Flex was pitched in the approved recording. Slowing the player again would
	# delay the transient and change the note.
	t.check(sound.stream == preload("res://assets/sfx/ward/flex_pop.ogg") and sound.pitch_scale == 1.0, "first fracture uses the low Flex pop at its recorded pitch")
	t.check(sound.max_distance <= 14.0 and sound.global_position.distance_to(Vector3(0.42, 0, 0)) < 0.01, "local to the reaching arm")
	for length: float in [0.6, 0.2, 0.7, 1.3]:
		watch.search(watch.last_time + 0.2, pose, [[0, 0, 0], [length, 0, 0]])
	t.eq(watch.cracked_at, 0.3, "no retrigger on hold, retraction or crossing the same stretch again")
	watch.search(1.4, pose, [[0, 0, 0], [1, 0, 0], [1, 0, 0.8]])
	t.check(sound.stream == watch.CRACKS[1], "distance follows the corner, not the chord")
	watch.search(1.8, pose, [[0, 0, 0], [2.6, 0, 0]])
	watch.search(2.2, pose, [[0, 0, 0], [3.5, 0, 0]])
	t.check(sound.stream == watch.CRACKS[2] and sound.pitch_scale < 1.0 and sound.volume_db < watch.Sfx.BASE_DB, "last fracture settles into a softer lower pop")
	watch.search(8.0, pose, [[0, 0, 0], [4, 0, 0]])
	t.check(watch.cracked_at < 0.0 and not sound.playing, "a join or long gap is silent")
	watch.search(8.1, pose, [])
	watch.search(8.4, pose, [[0, 0, 0], [0.6, 0, 0]])
	t.eq(watch.cracked_at, 8.4, "fresh reach after full withdrawal")
	watch.clear()
	t.check(not sound.playing, "stopped on leaving search")
	view.free()

func test_flex_follows_the_host_arm(t: T) -> void:
	var view: View = _searching(1).view
	var watch := view.watch
	var sound := watch.fracture
	var pose := Transform3D.IDENTITY
	watch.search(0.0, pose, [])
	watch.search(0.2, pose, [[0, 0, 0], [0.44, 0, 0]])
	t.eq(watch.cracked_at, 0.2, "first pop shortly after the hand clears the sill")
	watch.search(0.4, pose, [[0, 0, 0], [0.88, 0, 0]])
	watch.search(0.61, pose, [[0, 0, 0], [0.88, 0, 0], [0.88, 0, 0.46]])
	t.eq(watch.cracked_at, 0.61, "normal crew speed reaches the second cue before half a second")
	t.check(sound.stream == preload("res://assets/sfx/ward/flex_pull.ogg") and sound.pitch_scale == 1.0, "the second joint blends into the recorded stretch")
	watch.search(0.8, pose, [[0, 0, 0], [0.88, 0, 0], [0.88, 0, 0.88]])
	t.check(sound.global_position.distance_to(Vector3(0.88, 0, 0.70)) < 0.01, "stretch follows the bending wrist")
	t.eq(watch.cracked_at, 0.61, "moving the source does not restart the pull")
	watch.search(0.9, pose, [])
	t.check(not sound.playing, "no lingering pull inside an empty window")
	watch.clear()
	watch.search(2.0, pose, [])
	watch.search(2.4, pose, [[0, 0, 0], [1.8, 0, 0]])
	t.check(sound.stream == watch.CRACKS[1] and watch.next_crack == 2, "skipping a snapshot plays only the latest cue")
	watch.search(2.5, pose, [[0, 0, 0], [3.6, 0, 0]])
	t.eq(watch.cracked_at, 2.4, "no stack of sounds from a burst of snapshots")
	view.free()
