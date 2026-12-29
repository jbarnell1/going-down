# RW1 (5 Dec): the crawling Rigger's drawn legs and body (client/ward/rigger_feet.gd, client/ward/view.gd), screen only.
#   1. Over three seeds and poses of every kind of surface he crawls, every leg either holds the geometry that is
#      really there (its foot within FOOT_ON of a solid: a house, roof, deck, walkway, line or a lift post) with the
#      ankle solved onto it and the knee bent (never a straight stick), or folds in by his body (none in reach). Few
#      fold where there is something to hold.
#   2. Near the lift's shaft his drawn body is nudged round the posts the rules do not know (view.gd clear_of_posts):
#      never more than POST_SHIFT_MAX from the rules' place, and what still overlaps a post is measured and bounded.
#   3. His reach on screen is the rules' reach: the search hand is drawn at the rules' last arm point, however the body
#      is nudged, and the drawn wrist is never further from the rules' wrist than the nudge.
#   4. Two screens, one drawing at 60 frames a second from the start and one at 23 joining late, settle his feet on the
#      same holds once he keeps still (the holds come from the pose alone).
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const WardSkin = preload("res://client/ward/skin.gd")
const G = preload("res://sim/ward/rigger_graph.gd")
const Roam = preload("res://sim/ward/roam.gd")
const Feet = preload("res://client/ward/rigger_feet.gd")
const House = preload("res://sim/ward/house.gd")

const SEEDS := [8143, 101, 2026]
## A held foot is on a surface within this; a solved ankle within ANKLE_ON of where it was asked to be; a knee bent by
## at least KNEE_MIN degrees from straight.
const FOOT_ON := 0.03
const ANKLE_ON := 0.05
const KNEE_MIN := 15.0
## At most this share of legs folds at poses on a roof, wall, underside, deck or reach (about 7% do on three seeds).
const FOLD_MAX := 0.10
## What may still overlap a post after the nudge (metres into a body sphere), at any pose near the shaft: 1.83 m before
## the nudge, 1.05 m after it on seed 8143 (the rest needs the posts in the rules: see view.gd clear_of_posts).
const POST_OVERLAP_MAX := 1.1

static func _view(seed_value: int) -> View:
	var view := View.new(seed_value, Vector3.ZERO)
	view.own_hud = false
	view.figures_new = true
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

static func _pose(view: View, at: Vector3, q: Quaternion, now: float, frames := 3, dt := 0.05) -> void:
	view.rigger.visible = true
	view.rigger.global_transform = Transform3D(Basis(q), at)
	for k in frames:
		view.feet.now = now + float(k) * dt
		view.feet._process_modification()

static func _on_solid(feet: Feet, p: Vector3) -> float:
	var best := INF
	for k in feet.solids.ob_o.size():
		best = minf(best, absf(feet.solids.box_distance(k, p)))
	return best

func test_every_leg_holds_real_geometry_or_folds_and_bends_like_a_limb(t: T) -> void:
	var lines: Array[String] = []
	for seed_value: int in SEEDS:
		var view := _view(seed_value)
		if not t.check(view.feet != null, "seed %d: the new figure's feet" % seed_value):
			view.free()
			continue
		var g: G = Roam.graph_for(view.walk_model)
		var sk: Skeleton3D = view.feet.get_skeleton()
		var poses := 0
		var held := 0
		var folded := 0
		var off_surface := 0
		var unsolved := 0
		var straight := 0
		var worst := ""
		var stride := maxi(1, g.pos.size() / 90)
		for i in range(0, g.pos.size(), stride):
			if not g.joined(i) or g.kind[i] == G.LAIR or g.kind[i] == G.LINE:
				continue
			view.feet.reset()
			_pose(view, g.pos[i], g.rot[i], 10.0)
			poses += 1
			var up := view.rigger.global_transform.basis.y.normalized()
			for leg: int in view.feet.chains.size():
				var ids: PackedInt32Array = view.feet.chains[leg]
				var hip := sk.global_transform * sk.get_bone_global_pose(ids[1]).origin
				var knee := sk.global_transform * sk.get_bone_global_pose(ids[2]).origin
				var ankle := sk.global_transform * sk.get_bone_global_pose(ids[3]).origin
				var bend := rad_to_deg((knee - hip).angle_to(ankle - knee))
				if bend < KNEE_MIN:
					straight += 1
					if worst == "":
						worst = "seed %d pose %d leg %s bent %.1f deg" % [seed_value, i, Feet.LEGS[leg], bend]
				var foot: Vector3 = view.feet.feet[leg]
				if foot == Vector3.INF:
					folded += 1
					continue
				held += 1
				var on := _on_solid(view.feet, foot)
				if on > FOOT_ON:
					off_surface += 1
					if worst == "":
						worst = "seed %d pose %d leg %s foot %.3f m off" % [seed_value, i, Feet.LEGS[leg], on]
				if ankle.distance_to(view.feet.ankles[leg]) > ANKLE_ON or absf((view.feet.ankles[leg] as Vector3).distance_to(foot) - float(Feet.TIP_LENGTH[leg])) > 1e-3:
					unsolved += 1
		lines.append("seed %d: %d poses, %d legs held, %d folded" % [seed_value, poses, held, folded])
		t.check(poses > 30, "seed %d: %d poses tried" % [seed_value, poses])
		t.eq(off_surface, 0, "seed %d: every held foot is on a real surface (%s)" % [seed_value, worst])
		t.eq(unsolved, 0, "seed %d: every held leg's ankle is solved onto its hold" % seed_value)
		t.eq(straight, 0, "seed %d: no leg is drawn straight as a stick (%s)" % [seed_value, worst])
		t.check(float(folded) <= FOLD_MAX * float(held + folded), "seed %d: few legs fold where there is something to hold (%d of %d)" % [seed_value, folded, held + folded])
		view.free()
	t.note("; ".join(lines))

func test_his_drawn_body_leans_round_the_lift_posts(t: T) -> void:
	var view := _view(8143)
	var g: G = Roam.graph_for(view.walk_model)
	var posts := WardSkin.shaft_corners(view.lift_car)
	var near := 0
	var before := 0.0
	var after := 0.0
	var nudged := 0
	var too_far := 0
	for i in g.pos.size():
		if not g.joined(i):
			continue
		var close := INF
		for c: Vector3 in posts:
			close = minf(close, Vector2(g.pos[i].x - c.x, g.pos[i].z - c.z).length())
		if close > G.BODY_REACH:
			continue
		near += 1
		var shift := view.clear_of_posts(g.pos[i], g.rot[i])
		if shift.length() > View.POST_SHIFT_MAX + 1e-4 or absf(shift.y) > 1e-6:
			too_far += 1
		if shift.length() > 1e-3:
			nudged += 1
		before = maxf(before, _overlap(view, g.pos[i], g.rot[i], posts))
		after = maxf(after, _overlap(view, g.pos[i] + shift, g.rot[i], posts))
	t.check(near > 5, "%d of his poses are near the shaft" % near)
	t.eq(too_far, 0, "the nudge is level and never more than %.1f m" % View.POST_SHIFT_MAX)
	t.check(nudged > 0 and after < before, "some poses are nudged (%d), and the worst overlap shrinks (%.2f to %.2f m)" % [nudged, before, after])
	t.check(after <= POST_OVERLAP_MAX, "what still overlaps a post is at most %.2f m (%.2f m)" % [POST_OVERLAP_MAX, after])
	t.note("%d poses near the shaft, %d nudged; worst overlap of a post %.2f m before, %.2f m after" % [near, nudged, before, after])
	# Away from the shaft nothing moves.
	var far := 0
	for i in range(0, g.pos.size(), 7):
		if g.joined(i) and g.pos[i].distance_to(view.lift_car.global_position) > 30.0 and view.clear_of_posts(g.pos[i], g.rot[i]) != Vector3.ZERO:
			far += 1
	t.eq(far, 0, "away from the shaft he is drawn exactly at the rules' place")
	view.free()

static func _overlap(view: View, at: Vector3, q: Quaternion, posts: Array[Vector3]) -> float:
	var worst := 0.0
	var bottom := view.lift_car.global_position.y + View.SHAFT_BOTTOM
	for sphere: Array in G.BODY:
		var c: Vector3 = at + Basis(q) * (sphere[0] as Vector3)
		if c.y - float(sphere[1]) > view.roof_y or c.y + float(sphere[1]) < bottom:
			continue
		for p: Vector3 in posts:
			var d := Vector2(maxf(absf(c.x - p.x) - View.SHAFT_POST_HALF, 0.0), maxf(absf(c.z - p.z) - View.SHAFT_POST_HALF, 0.0)).length()
			worst = maxf(worst, float(sphere[1]) - d)
	return worst

func test_his_reach_on_screen_is_the_rules_reach(t: T) -> void:
	var view := _view(8143)
	var g: G = Roam.graph_for(view.walk_model)
	var posts := WardSkin.shaft_corners(view.lift_car)
	# The pose near the shaft nudged the most, searching with an arm from his wrist into the parlour.
	var pick := -1
	var most := 0.0
	for i in g.pos.size():
		if g.joined(i):
			var s := view.clear_of_posts(g.pos[i], g.rot[i]).length()
			if s > most:
				most = s
				pick = i
	if not t.check(pick >= 0 and most > 0.05, "a pose near the shaft that is nudged (%.2f m)" % most):
		view.free()
		return
	var wrist := g.pos[pick] + Basis(g.rot[pick]) * G.WRIST
	var arm := [[wrist.x, wrist.y, wrist.z], [wrist.x + 0.5, wrist.y - 0.3, wrist.z + 1.0], [wrist.x + 1.0, wrist.y - 0.6, wrist.z + 2.5]]
	var q := g.rot[pick]
	var block := {"encounter": "searching", "house": 0, "startedAt": 0.0, "armPoints": arm, "phase": "away",
		"bridgeLowered": false, "doors": [true, true, true, true, true, true, true, true], "caught": [],
		"rigger": {"at": [g.pos[pick].x, g.pos[pick].y, g.pos[pick].z], "rot": [q.x, q.y, q.z, q.w], "out": true}}
	view._show_rigger(block, 10.0)
	var feet: Feet = view.feet
	t.check(feet.bracing, "the search loads the planted legs")
	var last := Vector3(arm[-1][0], arm[-1][1], arm[-1][2])
	t.check(view.hand.visible and view.hand.global_position.distance_to(last) < 0.01, "the hand is drawn at the rules' last arm point (%.3f m off)" % view.hand.global_position.distance_to(last))
	var drawn_wrist := view.rigger.global_transform * view.rigger_wrist
	t.check(drawn_wrist.distance_to(wrist) <= View.POST_SHIFT_MAX + 0.01, "the drawn wrist is within the nudge of the rules' wrist (%.2f m)" % drawn_wrist.distance_to(wrist))
	t.check(view.rigger.global_position.distance_to(g.pos[pick]) > 0.05, "and the figure itself was nudged (%.2f m)" % view.rigger.global_position.distance_to(g.pos[pick]))
	# The rules' body on this screen's walk model stays exactly where the rules have it.
	t.check(view.walk_model.roam.at.is_equal_approx(g.pos[pick]), "the walk model keeps him at the rules' place")
	block.armPoints = []
	block.encounter = "lingering"
	view._show_rigger(block, 10.05)
	t.check(feet.bracing, "the legs still take weight after the hand leaves")
	block.encounter = "warning"
	view._show_rigger(block, 10.10)
	t.check(not feet.bracing, "a warning must not start another brace")
	view.free()

func test_two_screens_settle_his_feet_on_the_same_holds(t: T) -> void:
	var a := _view(8143)
	var b := _view(8143)
	var g: G = Roam.graph_for(a.walk_model)
	# Two joined neighbouring wall or roof poses, crawled from one to the other in 2 s, then kept still.
	var from := -1
	var to := -1
	for i in g.pos.size():
		if g.joined(i) and (g.kind[i] == G.WALL or g.kind[i] == G.ROOF):
			for j in g.pos.size():
				if j != i and g.joined(j) and g.kind[j] == g.kind[i] and g.pos[i].distance_to(g.pos[j]) > 1.8 and g.pos[i].distance_to(g.pos[j]) < G.EDGE_R:
					to = j
					break
			if to >= 0:
				from = i
				break
	if not t.check(from >= 0, "two neighbouring poses"):
		a.free()
		b.free()
		return
	for view: View in [a, b]:
		view.feet.reset()
	var drive := func(view: View, start: float, fps: float) -> void:
		var now := start
		while now <= 4.0:
			var k := clampf(now / 2.0, 0.0, 1.0)
			view.rigger.visible = true
			view.rigger.global_transform = Transform3D(Basis(g.rot[from].slerp(g.rot[to], k)), g.pos[from].lerp(g.pos[to], k))
			view.feet.now = now
			view.feet._process_modification()
			now += 1.0 / fps
	drive.call(a, 0.0, 60.0)
	drive.call(b, 0.7, 23.0)
	var worst := 0.0
	var both := 0
	for leg: int in a.feet.chains.size():
		var fa: Vector3 = a.feet.feet[leg]
		var fb: Vector3 = b.feet.feet[leg]
		if fa == Vector3.INF or fb == Vector3.INF:
			t.check(fa == fb, "leg %s folds on both screens or neither" % Feet.LEGS[leg])
			continue
		both += 1
		worst = maxf(worst, fa.distance_to(fb))
	t.check(both >= 4, "%d legs hold on both screens" % both)
	t.check(worst < 0.01, "once he keeps still both screens draw every foot on the same hold (worst %.3f m apart)" % worst)
	a.free()
	b.free()

## 5. The paid-out arm bends like a limb: its corners are rounded with its ends kept (the hand is the rules' hand), and
## it leaves his wrist the way his forearm points.
func test_the_arm_bends_like_a_limb(t: T) -> void:
	var corner := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 2.0), Vector3(2.0, 0, 2.0), Vector3(2.0, -1.0, 3.0)])
	var drawn := View.rounded(corner)
	var worst := 0.0
	for i in range(1, drawn.size() - 1):
		worst = maxf(worst, rad_to_deg((drawn[i] - drawn[i - 1]).angle_to(drawn[i + 1] - drawn[i])))
	t.check(drawn[0] == corner[0] and drawn[-1] == corner[-1], "the ends stay where they are")
	t.check(drawn.size() > corner.size() and worst <= 30.0, "a square corner turns at most 30 degrees at a time (%.1f)" % worst)
	var view := _view(8143)
	var g: G = Roam.graph_for(view.walk_model)
	var pick := -1
	for i in g.pos.size():
		if g.joined(i) and g.kind[i] == G.REACH:
			pick = i
			break
	var q := g.rot[pick]
	var wrist := g.pos[pick] + Basis(q) * G.WRIST
	var ahead := Basis(q) * Vector3(0, -0.4, 1.0).normalized()
	var arm := [[wrist.x + ahead.x * 1.5, wrist.y + ahead.y * 1.5, wrist.z + ahead.z * 1.5], [wrist.x + ahead.x * 3.0, wrist.y + ahead.y * 3.0 - 0.5, wrist.z + ahead.z * 3.0]]
	var block := {"encounter": "searching", "house": 0, "startedAt": 0.0, "armPoints": arm, "phase": "away",
		"bridgeLowered": false, "doors": [true, true, true, true, true, true, true, true], "caught": [],
		"rigger": {"at": [g.pos[pick].x, g.pos[pick].y, g.pos[pick].z], "rot": [q.x, q.y, q.z, q.w], "out": true}}
	view._show_rigger(block, 10.0)
	var fixture: House = view.houses[0].fixture
	var p0: Vector3 = fixture.to_world(view.previous_arm[0])
	var p1: Vector3 = fixture.to_world(view.previous_arm[1])
	var lead := view.forearm_way()
	t.check(lead != Vector3.ZERO and rad_to_deg((p1 - p0).angle_to(lead)) < 1.0 and absf(p0.distance_to(p1) - View.ARM_LEAD) < 0.01,
		"the tube leaves the wrist along his forearm (%.1f degrees off)" % rad_to_deg((p1 - p0).angle_to(lead)))
	view.free()

## Use the mesh itself as a ruler. The end of a terminal bone is absent in glTF.
func test_the_bare_claws_end_at_the_solver_contacts(t: T) -> void:
	var view := _view(8143)
	var mesh := view.rigger.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var sk: Skeleton3D = view.feet.get_skeleton()
	var longest := {}
	for surface in mesh.mesh.get_surface_count():
		var data := mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / vertices.size()
		for v in vertices.size():
			for k in per:
				if weights[v * per + k] < 0.8:
					continue
				var bind := bones[v * per + k]
				var bone := mesh.skin.get_bind_bone(bind)
				if bone < 0:
					bone = sk.find_bone(mesh.skin.get_bind_name(bind))
				var local := mesh.skin.get_bind_pose(bind) * vertices[v]
				longest[bone] = maxf(float(longest.get(bone, 0.0)), local.y)
	for i in Feet.LEGS.size():
		var tip: int = view.feet.chains[i][3]
		var error := absf(float(longest.get(tip, 0.0)) - float(Feet.TIP_LENGTH[i]))
		t.check(error < 0.01, "%s claw length agrees with skinned mesh to 1 cm (%.4f m off)" % [Feet.LEGS[i], error])
	view.free()

## Watch a complete exchange of weight while the claw tips stay on a wall.
func test_search_flexes_the_legs_without_moving_the_claws(t: T) -> void:
	var view := _view(15)
	var feet: Feet = view.feet
	var sk := feet.get_skeleton()
	var graph := G.new()
	graph._box(Vector3.FORWARD, Basis.IDENTITY, Vector3(15, 30, 1), ["wall", 0])
	feet.setup(sk, graph)
	_pose(view, Vector3.BACK * G.STAND, G.pose_basis(Vector3.BACK, Vector3.UP), 0.0, 24)
	var holds := feet.feet.duplicate()
	var rest := feet.ankles.duplicate()
	var hand := sk.find_bone("hand")
	var wrist := sk.get_bone_global_pose(hand)
	var tip_error := 0.0
	var travel := 0.0
	var shift := 0.0
	var slipped := false
	var hand_moved := false
	feet.bracing = true
	for frame in 156:
		var previous := feet.ankles.duplicate()
		feet.now = 1.2 + float(frame) / 24.0
		feet._process_modification()
		if not wrist.is_equal_approx(sk.get_bone_global_pose(hand)):
			hand_moved = true
		for leg in Feet.LEGS.size():
			var foot: Vector3 = holds[leg]
			if foot != feet.feet[leg] or feet.step_at[leg] >= 0.0:
				slipped = true
			if foot == Vector3.INF:
				continue
			var ankle: Vector3 = feet.ankles[leg]
			travel = maxf(travel, ankle.distance_to(rest[leg]))
			shift = maxf(shift, ankle.distance_to(previous[leg]))
			var bone := sk.global_transform * sk.get_bone_global_pose(feet.chains[leg][3])
			var tip := bone * (Vector3.UP * float(Feet.TIP_LENGTH[leg]))
			tip_error = maxf(tip_error, tip.distance_to(foot))
	t.check(not slipped and tip_error < FOOT_ON, "no steps or sliding under load, claw error %.4f m" % tip_error)
	t.check(travel > 0.05 and travel < 0.23, "a visible, restrained shift of weight (%.3f m)" % travel)
	t.check(shift < 0.04, "no sudden joint snap at 24 fps (%.4f m per frame)" % shift)
	t.check(not hand_moved, "the brace leaves the wrist in place")
	feet.bracing = false
	for frame in 10:
		feet.now += 1.0 / 24.0
		feet._process_modification()
	for leg in Feet.LEGS.size():
		if holds[leg] != Vector3.INF:
			t.check((feet.ankles[leg] as Vector3).is_equal_approx(rest[leg]), "leg %d unloads" % leg)
	view.free()

## Static poses cannot catch synchronous hopping or stepping straight through
## a cable. Move the real rig at the host speeds, including inverted travel.
func test_claws_alternate_and_stay_put_under_load(t: T) -> void:
	var view := _view(8143)
	var feet: Feet = view.feet
	var sk := feet.get_skeleton()
	for surface: String in ["line", "line beside house", "wall", "roof", "span"]:
		var graph := G.new()
		var up := Vector3.BACK
		var forward := Vector3.UP
		var half := Vector3(0.05, 30, 0.05)
		var centre := Vector3.ZERO
		if surface == "wall":
			half = Vector3(15, 30, 1)
			centre = -up
		elif surface == "roof" or surface == "span":
			up = Vector3.UP if surface == "roof" else Vector3.DOWN
			forward = Vector3.BACK
			half = Vector3(12.0 if surface == "roof" else 0.8, 0.58, 30)
			centre = -up * half.y
		var cable := surface.begins_with("line")
		graph._box(centre, Basis.IDENTITY, half, ["line" if cable else surface, 0])
		if surface == "line beside house":
			graph._box(Vector3(0, 0, -1.25), Basis.IDENTITY, Vector3(12, 30, 1), ["house", 0])
		feet.setup(sk, graph)
		var pace := Roam.CLIMB_SPEED if cable else Roam.CRAWL_SPEED
		var minimum := 8
		var worst := 0.0
		var changed := PackedInt32Array()
		changed.resize(8)
		for frame in 72:
			var time := float(frame) / 24.0
			view.rigger.global_transform = Transform3D(Basis(G.pose_basis(up, forward)), up * G.STAND + forward * time * pace)
			var previous := feet.feet.duplicate()
			feet.now = time
			feet._process_modification()
			var bearing := 0
			for leg in 8:
				var foot: Vector3 = feet.feet[leg]
				if foot == Vector3.INF:
					continue
				var bone := sk.global_transform * sk.get_bone_global_pose(feet.chains[leg][3])
				var tip := bone * (Vector3.UP * float(Feet.TIP_LENGTH[leg]))
				worst = maxf(worst, tip.distance_to(foot))
				if float(feet.step_at[leg]) < 0.0:
					if surface == "line beside house" and leg % 4 == 0:
						worst = maxf(worst, _on_solid(feet, tip))
					else:
						worst = maxf(worst, absf(graph.box_distance(0, tip)))
					if foot == previous[leg]:
						bearing += 1
				elif foot != previous[leg]:
					changed[leg] += 1
			if frame > 0:
				minimum = mini(minimum, bearing)
		t.check(worst < FOOT_ON, "%s: solved claw contacts stay within %.3f m (worst %.4f)" % [surface, FOOT_ON, worst])
		t.check(minimum >= 3, "%s: at least three claws bear weight even at handoff (%d)" % [surface, minimum])
		t.check(not changed.has(0), "%s: every leg took a step %s" % [surface, changed])
		t.note("%s: minimum %d stationary grips at 24 fps, worst claw error %.4f m" % [surface, minimum, worst])
	view.free()
