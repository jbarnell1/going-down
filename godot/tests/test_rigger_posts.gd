# RW1: the crawling Rigger and the lift shaft's timber posts (client/ward/skin.gd lift_shaft).
#   1. His feet's solids (client/ward/rigger_feet.gd, a screen's own copy) carry the four posts, at the shaft's corners
#      and from under the car to the roof; the host's graph for the same Ward has none (the rules are unchanged).
#   2. Drawn legs never pass through a post: at every pose of his graph whose body comes within reach of a post, the
#      view's feet are solved there and no leg (hip, knee, ankle, foot) runs through a post.
#   3. For the record (not a check): how many of those poses the rules let his body itself through a post. That is
#      the rules' graph (sim/ward/rigger_graph.gd _solids has the car, not the shaft); the fix belongs there.
#   4. The paid-out arm wears the new figure's skin (client/ward/view.gd wear_skin): the figure's own textured
#      material, every vertex of the drawn tube inside a small patch of its forearm whose colour is the forearm's, and
#      the search hand's skin in the same tone; today's figure (figures=old) keeps its flat arm.
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const WardSkin = preload("res://client/ward/skin.gd")
const G = preload("res://sim/ward/rigger_graph.gd")
const Roam = preload("res://sim/ward/roam.gd")
const House = preload("res://sim/ward/house.gd")

static func _view(new_figure := true) -> View:
	var view := View.new(8143, Vector3.ZERO)
	view.own_hud = false
	view.figures_new = new_figure
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

## The posts' world columns: [centre (x, z), half].
static func _posts(view: View) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c: Vector3 in WardSkin.shaft_corners(view.lift_car):
		out.append(c)
	return out

## How far point p is inside post column c (positive: inside by that much, less `r`).
static func _into(p: Vector3, c: Vector3, r: float) -> float:
	var dx := maxf(absf(p.x - c.x) - View.SHAFT_POST_HALF, 0.0)
	var dz := maxf(absf(p.z - c.z) - View.SHAFT_POST_HALF, 0.0)
	return r - Vector2(dx, dz).length()

## Whether point p is inside post column c by more than 2 cm (a foot on a post's face grips it; it is not through it).
static func _through(p: Vector3, c: Vector3) -> bool:
	return absf(p.x - c.x) < View.SHAFT_POST_HALF - 0.02 and absf(p.z - c.z) < View.SHAFT_POST_HALF - 0.02

func test_his_feet_hold_the_posts_and_the_host_graph_does_not_have_them(t: T) -> void:
	var view := _view()
	if not t.check(view.feet != null and view.lift_car != null, "the new figure's feet and the lift car"):
		view.free()
		return
	var solids: G = view.feet.solids
	var shaft := 0
	for k in solids.ob_o.size():
		if solids.ob_what[k][0] != "shaft":
			continue
		shaft += 1
		var o := solids.ob_o[k]
		var near := INF
		for c: Vector3 in _posts(view):
			near = minf(near, Vector2(o.x - c.x, o.z - c.z).length())
		var bottom := o.y - solids.ob_h[k].y
		var top := o.y + solids.ob_h[k].y
		t.check(near < 0.001 and bottom <= view.lift_car.global_position.y - 8.9 and top >= view.roof_y - 0.01,
			"post %d at a shaft corner (%.3f m off), %.1f to %.1f m" % [shaft, near, bottom, top])
	t.eq(shaft, 4, "the feet's solids carry the shaft's four posts")
	var host: G = G.solids_only(view.walk_model.layout, view.walk_model.houses, view.walk_model.lift_door())
	var host_shaft := 0
	for what: Array in host.ob_what:
		if what[0] == "shaft":
			host_shaft += 1
	t.eq(host_shaft, 0, "the rules' solids are unchanged (no shaft)")
	# A leg's ray past a post stops on it.
	var c0: Vector3 = _posts(view)[0]
	var from := c0 + Vector3(1.0, 3.0, 0.0)
	var hold: Vector3 = view.feet.ray_hold(from, Vector3.LEFT)
	t.check(hold != Vector3.INF and absf(hold.x - (c0.x + View.SHAFT_POST_HALF)) < 0.01, "a ray at a post holds on its face (%s)" % str(hold))
	view.free()

func test_drawn_legs_never_pass_through_a_post(t: T) -> void:
	var view := _view()
	if not t.check(view.feet != null, "the new figure's feet"):
		view.free()
		return
	var g: G = Roam.graph_for(view.walk_model)
	var posts := _posts(view)
	var tested := 0
	var legs_through := 0
	var body_through := 0
	var worst := ""
	for i in g.pos.size():
		if not g.joined(i):
			continue
		var near := INF
		for c: Vector3 in posts:
			near = minf(near, Vector2(g.pos[i].x - c.x, g.pos[i].z - c.z).length())
		if near > G.BODY_REACH:
			continue
		var q := g.rot[i]
		var block := {"encounter": "climbing", "house": 0, "startedAt": 0.0, "armPoints": [], "phase": "away",
			"bridgeLowered": false, "doors": [true, true, true, true, true, true, true, true], "caught": [],
			"rigger": {"at": [g.pos[i].x, g.pos[i].y, g.pos[i].z], "rot": [q.x, q.y, q.z, q.w], "out": true}}
		view._show_rigger(block, 10.0 + tested)
		view.feet.reset()
		view.feet.now = 10.0 + tested
		view.feet._process_modification()
		tested += 1
		var b := Basis(q)
		var body_in := false
		for sphere: Array in G.BODY:
			var p: Vector3 = g.pos[i] + b * (sphere[0] as Vector3)
			if posts.any(func(c: Vector3) -> bool: return _into(p, c, float(sphere[1])) > 0.0):
				body_in = true
		if body_in:
			# Where the rules have his body in the shaft, his legs are too: nothing the screen may change.
			body_through += 1
			continue
		var sk := view.feet.get_skeleton()
		for leg: int in view.feet.chains.size():
			var foot: Vector3 = view.feet.feet[leg]
			if foot == Vector3.INF:
				continue
			var ids: PackedInt32Array = view.feet.chains[leg]
			var joints: Array[Vector3] = []
			for k in range(1, 4):
				joints.append(sk.global_transform * sk.get_bone_global_pose(ids[k]).origin)
			joints.append(foot)
			var hit := -1
			for s in 3:
				for u in 21:
					var p: Vector3 = joints[s].lerp(joints[s + 1], u / 20.0)
					for c: Vector3 in posts:
						if _through(p, c) and p.y > c.y - 9.0:
							hit = s
			if hit >= 0:
				legs_through += 1
				if worst == "":
					worst = "pose %d (%s) leg %s segment %d %s" % [i, G.KIND_NAMES[g.kind[i]], view.feet.LEGS[leg], hit, str(joints)]
	t.check(tested > 5, "%d of his poses are within reach of the shaft" % tested)
	t.eq(legs_through, 0, "where his body is clear of the posts, no drawn leg passes through one (%s)" % worst)
	t.note("the rules put his body through a post at %d of those %d poses (the graph's fault: see the header)" % [body_through, tested])
	view.free()

func test_the_arm_wears_the_figures_skin(t: T) -> void:
	var view := _view()
	var worn := view.colors.get("arm_v2") as StandardMaterial3D
	var figure := (view.rigger.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	if not t.check(worn != null and worn.albedo_texture != null and worn.albedo_texture == figure.albedo_texture, "the arm's material carries the figure's own skin texture"):
		view.free()
		return
	t.check(view.arm_uv_span.x > 0.0 and view.arm_uv_span.y > 0.0 and view.arm_uv_span.x <= View.ARM_PATCH_MAX and view.arm_uv_span.y <= View.ARM_PATCH_MAX,
		"a small patch of the atlas (%s)" % str(view.arm_uv_span))
	var img := worn.albedo_texture.get_image()
	if img.is_compressed():
		img.decompress()
	var mean := Color(0, 0, 0)
	for a in 5:
		for b in 5:
			var uv := view.arm_uv + view.arm_uv_span * Vector2(a / 4.0 - 0.5, b / 4.0 - 0.5)
			mean += img.get_pixel(int(uv.x * (img.get_width() - 1)), int(uv.y * (img.get_height() - 1))) / 25.0
	var want := Color(View.ARM_COLOR_V2)
	var off := maxf(absf(mean.r - want.r), maxf(absf(mean.g - want.g), absf(mean.b - want.b)))
	t.check(off < 0.08, "the patch is the forearm's skin: mean %s against %s (%.3f off)" % [mean.to_html(false), View.ARM_COLOR_V2, off])
	# Draw an arm from the house's shoulder into it; every vertex reads inside the patch.
	var fixture: House = view.houses[0].fixture
	var pts := PackedVector3Array([fixture.shoulder + Vector3(0, 0.4, -1.5), fixture.shoulder, fixture.shoulder + Vector3(0, -0.4, 1.4), fixture.shoulder + Vector3(1.2, -0.5, 2.6)])
	view._draw_arm(fixture, pts)
	var uvs: PackedVector2Array = view.ribbon.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var outside := 0
	for uv: Vector2 in uvs:
		if absf(uv.x - view.arm_uv.x) > view.arm_uv_span.x * 0.5 + 1e-4 or absf(uv.y - view.arm_uv.y) > view.arm_uv_span.y * 0.5 + 1e-4:
			outside += 1
	t.check(uvs.size() > 0 and outside == 0, "every vertex of the drawn tube reads the patch (%d of %d outside)" % [outside, uvs.size()])
	# Two hands hang there: the search hand, and his own for a grab out of doors (client/ward/rigger_strike.gd), which is
	# hidden and bare until he strikes, and then wears what the figure wears.
	var tone := Color()
	var own: MeshInstance3D = view.strike.palm
	t.check(own != null and not own.visible, "his own hand is there for a grab, and hidden until then")
	for part: MeshInstance3D in view.hand.find_children("*", "MeshInstance3D", true, false):
		if part != own:
			tone = (part.get_active_material(0) as StandardMaterial3D).albedo_color
	t.check(tone.is_equal_approx(want), "the search hand's skin is the figure's tone (%s)" % tone.to_html(false))
	view.strike._wear(true)
	t.check(own.visible and own.get_active_material(0) != null and own.get_active_material(0) == view.strike.figure.get_active_material(0), "in a grab his own hand wears the figure's skin")
	view.strike._wear(false)
	t.check(not own.visible, "and is put away after it")
	view.free()
	var old := _view(false)
	var flat := old.colors.get("arm") as StandardMaterial3D
	t.check(old.arm_material == "arm" and flat.albedo_texture == null and old.arm_uv_span == Vector2.ZERO, "today's figure keeps its flat arm")
	old.free()