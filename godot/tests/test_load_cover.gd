# LOAD1: a new floor's materials are drawn once while it is hidden (client/warm_up.gd), and the stand-by card
# (client/load_cover.gd) covers a load nothing else hides. Checked here:
#   1. the warm-up draws every material the floor's tree can draw (counted by this test's own walk, on the Clinic,
#      the Annex, the Arboretum and the prison, plus a hidden multimesh with a next pass, a label and particles): the
#      shown ones by the sweep from the eye (four ways), the hidden ones and the special nodes on boxes in every light
#      set the floor needs; and then it stops; (SM1) the sweep's second four frames carry a faint omni at the eye (the
#      blackout's light types), off at every other time, and each light set's row is lit by its own lights only;
#   2. the card's states: up, held at least MIN_S, cut when the warm-up is done, off after the cut;
#   3. the cap: a warm-up that never ends still lifts the card at CAP_S;
#   4. the setting: tape effects off, the card is plain black (no tape picture drawn);
#   5. never over danger: the card may only be up while the rules hold everyone aboard behind shut doors (phase
#      arriving or riding), checked against real local rooms on the prison and three floors tick by tick until the
#      doors open; it drops the same frame the doors open; and it never takes the mouse or a key.
extends RefCounted

const T = preload("res://tests/t.gd")
const WarmUp = preload("res://client/warm_up.gd")
const LoadCover = preload("res://client/load_cover.gd")
const Clinic = preload("res://sim/clinic.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const PrisonView = preload("res://client/prison_view.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Places = preload("res://sim/places.gd")
const Session = preload("res://net/session.gd")

## This test's own count of what a tree can draw: material instances (next passes too) and special nodes.
static func _count(n: Node, mats: Dictionary, nodes: Dictionary) -> void:
	var add := func(m: Material) -> void:
		while m != null:
			mats[m.get_instance_id()] = true
			m = m.next_pass
	if n is Label3D or n is Sprite3D or n is GPUParticles3D or n is CPUParticles3D:
		nodes[n.get_instance_id()] = true
	elif n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		for i in mmi.multimesh.mesh.get_surface_count():
			add.call(mmi.material_override if mmi.material_override != null else mmi.multimesh.mesh.surface_get_material(i))
	elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			add.call(mi.get_active_material(i))
		add.call(mi.material_overlay)
	for c: Node in n.get_children():
		_count(c, mats, nodes)

func _extras(root: Node3D) -> void:
	var a := StandardMaterial3D.new()
	var b := StandardMaterial3D.new()
	b.albedo_color = Color.RED
	a.next_pass = b
	var mesh := BoxMesh.new()
	mesh.material = a
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = 3
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var hidden := Node3D.new()
	hidden.visible = false
	hidden.add_child(mmi)
	root.add_child(hidden)
	var label := Label3D.new()
	label.text = "B3"
	label.visible = false
	root.add_child(label)
	var puffs := CPUParticles3D.new()
	root.add_child(puffs)

func _warm_check(t: T, what: String, root: Node3D) -> void:
	_extras(root)
	var mats := {}
	var nodes := {}
	_count(root, mats, nodes)
	var w := WarmUp.new()
	w.setup(World3D.new())
	var eye := Transform3D(Basis(Vector3.UP, 0.3), Vector3(4, 1.6, 7))
	w.start(root, eye)
	var frames := 0
	var boxes := 0
	var yaws := {}
	while not w.done and frames < 2000:
		w.step()
		if frames < WarmUp.sweep_frames():
			t.check(w.cam.transform.origin.is_equal_approx(eye.origin), "%s: sweep frame %d from the eye" % [what, frames])
			yaws[snappedf(fposmod(w.cam.transform.basis.get_euler().y, TAU), 0.01)] = true
		var n := 0
		for row: Node3D in w._rows:
			n += row.get_child_count()
		boxes = maxi(boxes, n)
		frames += 1
	t.check(w.done, "%s: the warm-up ends (%d frames)" % [what, frames])
	var missed := 0
	for id: int in mats:
		if not w.visited.has(id) and not w.swept.has(id):
			missed += 1
	for id: int in nodes:
		if not w.visited.has(id):
			missed += 1
	t.check(mats.size() > 3 and missed == 0 and w.visited.size() + w.swept.size() == mats.size() + nodes.size(),
		"%s: every material (%d) and node (%d) drawn, %d missed (%d swept, %d on boxes)" % [what, mats.size(), nodes.size(), missed, w.swept.size(), w.visited.size()])
	t.check(yaws.size() == WarmUp.SWEEP.size(), "%s: the sweep looks %d ways" % [what, yaws.size()])
	t.check(not w.dark_light.visible, "%s: the dark sweep's light is off once the warm-up ends" % what)
	var sets := WarmUp.SETS.size() if w.shadowed else WarmUp.SETS.size() - 1
	# The hidden multimesh's two materials in every set, plus the label and the particles.
	t.check(boxes >= 2 * sets + 2, "%s: the hidden things on boxes in %d light sets (%d on the stage at once)" % [what, sets, boxes])
	var items := w.visited.size()
	# SM1: the sweep is two passes of four frames now (the floor's lights, then with the dark sweep's light).
	t.check(frames <= WarmUp.sweep_frames() + 2 * (ceili(float(items) / WarmUp.PER_FRAME) + 1),
		"%s: spread over %d frames, no more than the sweep and the batches need" % [what, frames])
	w.free()
	root.free()

func _level(fp: Variant) -> Node3D:
	var root := Node3D.new()
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	root.add_child(level)
	return root

func test_warm_up_visits_every_material(t: T) -> void:
	_warm_check(t, "the Clinic", _level(Clinic.generate_clinic("load1", 1)))
	_warm_check(t, "the Annex", _level(AnnexPlan.generate_annex("load1", 3)))
	_warm_check(t, "the Arboretum", _level(Arboretum.generate_arboretum("load1", 5)))
	var root := Node3D.new()
	var prison := Level.new()
	prison.shadows = true
	prison.build(PrisonView.plain_plan(), "prison")
	root.add_child(prison)
	_warm_check(t, "the prison", root)
	var probe := prison_probe()
	t.check(WarmUp.collect(probe).get("shadowed") == true, "a floor with a shadowed lamp gets the shadowed set")
	probe.free()

## SM1: the blackout brings omni lights (the near light, the amber emergency lights) on top of the ceiling's spots. The
## sweep's second pass draws everything around the car with an omni on it too, at the eye, too faint to show; never
## at any other time, and never after a stop.
func test_dark_sweep(t: T) -> void:
	var root := _level(Clinic.generate_clinic("load1", 1))
	var level: Level = root.get_child(0)
	t.check(not level.emergency_lights.is_empty() and level.emergency_lights.all(func(l: Light3D) -> bool: return l is OmniLight3D),
		"the Clinic's emergency lights are omni lights (%d)" % level.emergency_lights.size())
	t.check(not level.main_lights.is_empty() and level.main_lights.all(func(l: Light3D) -> bool: return l is SpotLight3D),
		"and its ceiling lamps spots (%d): the dark is omni and spot together" % level.main_lights.size())
	var w := WarmUp.new()
	w.setup(World3D.new())
	var eye := Transform3D(Basis(Vector3.UP, 0.3), Vector3(4, 1.6, 7))
	w.start(root, eye)
	t.check(not w.dark_light.visible, "off at the start")
	var on_frames := 0
	var frame := 0
	while not w.done and frame < 2000:
		w.step()
		var want := frame >= WarmUp.SWEEP.size() and frame < WarmUp.sweep_frames()
		if w.dark_light.visible != want:
			t.check(false, "frame %d: the dark sweep's light is %s" % [frame, "on" if w.dark_light.visible else "off"])
			break
		if want:
			on_frames += 1
			t.check(w.dark_light.transform.origin.is_equal_approx(eye.origin), "frame %d: at the eye" % frame)
		frame += 1
	t.eq(on_frames, WarmUp.SWEEP.size(), "on for the four ways of the second pass")
	t.check(w.dark_light.light_energy <= 0.001 and w.dark_light.light_specular == 0.0 and not w.dark_light.shadow_enabled,
		"too faint to show (energy %s), no shine, no shadow" % w.dark_light.light_energy)
	t.check(w.dark_light.omni_range >= WarmUp.FAR, "it reaches as far as the camera sees (%s m)" % w.dark_light.omni_range)
	# Stopped in the middle of the dark pass (the doors opened): off at once.
	w.start(root, eye)
	for i in WarmUp.SWEEP.size() + 1:
		w.step()
	t.check(w.dark_light.visible, "on in the dark pass")
	w.stop()
	t.check(not w.dark_light.visible, "off the moment the warm-up stops")
	w.free()
	root.free()

## SM1: each row of boxes is its own light set: its lights are the set's, and no row's light reaches another row's boxes.
func test_light_set_rows(t: T) -> void:
	var w := WarmUp.new()
	w.setup(World3D.new())
	t.eq(w._rows.size(), WarmUp.SETS.size(), "one row per light set")
	for r in w._rows.size():
		var set: Array = WarmUp.SETS[r]
		var omni := 0
		var spot := 0
		var shadow := 0
		for c: Node in w._rows[r].get_children():
			if c is OmniLight3D:
				if (c as Light3D).shadow_enabled:
					shadow += 1
				else:
					omni += 1
			elif c is SpotLight3D:
				spot += 1
		t.check([omni > 0, spot > 0, shadow > 0] == set, "row %d has the lights of %s (omni %d, spot %d, shadowed %d)" % [r, set, omni, spot, shadow])
	var lights: Array[Light3D] = []
	for n: Node in w.stage.find_children("*", "Light3D", true, false):
		lights.append(n)
	# The boxes of a row span x -1.2..1.2, y -0.25..0.25 and z 0 around its origin (_put_up).
	for l: Light3D in lights:
		var reach := (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
		# In the stage's space (rows are only moved, not turned; the flare hangs on the stage itself).
		var at := l.position if l.get_parent() == w.stage else (l.get_parent() as Node3D).position + l.position
		var own := -1
		for r in w._rows.size():
			if l.get_parent() == w._rows[r] or (l.get_parent() == w.stage and r == 1):
				own = r
		for r in w._rows.size():
			if r == own:
				continue
			var o := WarmUp._row_origin(r)
			var near := Vector3(clampf(at.x, o.x - 1.2, o.x + 1.2), clampf(at.y, o.y - 0.25, o.y + 0.25), o.z)
			t.check(at.distance_to(near) > reach, "%s of row %d does not reach row %d (%.2f m, reach %.2f)" % [l.name, own, r, at.distance_to(near), reach])
	# Every row in the camera's view from the stage's eye (looking down -z; its fov is the vertical one, the picture wider
	# than tall).
	var tan_v := tan(deg_to_rad(w.cam.fov * 0.5))
	var aspect := float(w.picture.size.x) / float(w.picture.size.y)
	for r in w._rows.size():
		var o := WarmUp._row_origin(r)
		for corner: Vector3 in [o + Vector3(-1.2, 0.25, 0), o + Vector3(1.2, -0.25, 0)]:
			var d := -corner.z
			t.check(d > w.cam.near and absf(corner.y) < d * tan_v and absf(corner.x) < d * tan_v * aspect,
				"row %d's boxes in the stage camera's view (%s)" % [r, corner])
	w.free()

static func prison_probe() -> Node3D:
	var r := Node3D.new()
	var o := OmniLight3D.new()
	o.shadow_enabled = true
	r.add_child(o)
	return r

func test_cover_states(t: T) -> void:
	var c := LoadCover.new()
	c.raise(0.0, LoadCover.words_for(3, "annex"), true)
	t.eq(c.state, "up", "raised while allowed: up")
	t.eq(Array(c.lines), ["STAND BY", "FLOOR 3"], "the card's words")
	t.check(LoadCover.words_for(3, "annex").size() <= 2 and " ".join(LoadCover.words_for(12, "x")).split(" ").size() <= 4, "four words at most")
	c.tick(0.2, true, false)
	t.eq(c.state, "up", "the warm-up done before MIN_S: still up (no flash)")
	c.tick(LoadCover.MIN_S + 0.01, true, false)
	t.eq(c.state, "cut", "after MIN_S with the warm-up done: the tape cut")
	t.check(c.covering(), "the cut still covers")
	c.tick(LoadCover.MIN_S + 0.01 + LoadCover.CUT_S * 0.5, true, false)
	t.eq(c.state, "cut", "mid-cut")
	c.tick(LoadCover.MIN_S + 0.02 + LoadCover.CUT_S, true, false)
	t.eq(c.state, "off", "after the cut: off")
	c.raise(10.0, LoadCover.words_for(0, "prison"), false)
	t.eq(c.state, "off", "never raised while not allowed")
	t.eq(Array(LoadCover.words_for(0, "prison")), ["STAND BY"], "the prison: no number")
	c.free()

func test_cover_cap(t: T) -> void:
	var c := LoadCover.new()
	c.raise(5.0, LoadCover.words_for(1, "clinic"), true)
	c.tick(5.0 + LoadCover.CAP_S - 0.05, true, true)
	t.eq(c.state, "up", "work left before the cap: up")
	c.tick(5.0 + LoadCover.CAP_S, true, true)
	t.eq(c.state, "cut", "work left at the cap: lifted anyway")
	c.free()

func test_cover_setting(t: T) -> void:
	var c := LoadCover.new()
	c._ready()
	c.tape = false
	c.raise(0.0, LoadCover.words_for(2, "clinic"), true)
	var black := c.get_child(0) as ColorRect
	var sub := c.get_child(1) as SubViewport
	var screen := c.get_child(2) as TextureRect
	t.check(c.visible and black.visible and not screen.visible and sub.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"tape effects off: plain black, the tape picture not drawn")
	c.tape = true
	c.tick(0.1, true, true)
	t.check(c.visible and not black.visible and screen.visible and sub.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"tape effects on: the tape card")
	c.tick(0.2, false, true)
	t.check(not c.visible and sub.render_target_update_mode == SubViewport.UPDATE_DISABLED, "dropped: hidden, nothing drawn")
	c.free()
	# In the window (its parent is a plain Node, as client/main.gd is): it fills the window when it goes up.
	var holder := Node.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(holder)
	var w := LoadCover.new()
	holder.add_child(w)
	w.raise(0.0, LoadCover.words_for(2, "clinic"), true)
	var want := w.get_viewport_rect().size
	t.check(w.visible and want.x > 0.0 and w.size.is_equal_approx(want) and w.position == Vector2.ZERO,
		"up in the window: it covers the whole window (%s of %s)" % [w.size, want])
	holder.queue_free()

func test_never_over_danger(t: T) -> void:
	for ph: String in ["unloading", "away", "coming", "boarding", "ended", ""]:
		t.check(not LoadCover.allowed(ph, true), "never allowed in a run while the phase is '%s'" % ph)
	t.check(LoadCover.allowed("arriving", true) and LoadCover.allowed("riding", true), "allowed only on arrival and on a ride")
	# Up, then the doors open: gone that same tick, from up and from the cut.
	var c := LoadCover.new()
	c.raise(0.0, LoadCover.words_for(1, "clinic"), true)
	c.tick(0.05, LoadCover.allowed("unloading", true), true)
	t.eq(c.state, "off", "the doors open while it is up: off at once")
	c.raise(1.0, LoadCover.words_for(1, "clinic"), true)
	c.tick(1.0 + LoadCover.MIN_S, true, false)
	c.tick(1.0 + LoadCover.MIN_S + 0.01, false, false)
	t.eq(c.state, "off", "the doors open during the cut: off at once")
	# It takes no input.
	c._ready()
	var takes := c.mouse_filter != Control.MOUSE_FILTER_IGNORE or c.is_processing_input() or c.is_processing_unhandled_input()
	for k: Node in c.get_children():
		if k is Control and (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			takes = true
	t.check(not takes, "the card catches no mouse and no key")
	c.free()
	# Against the rules: real local rooms, tick by tick from the arrival until the doors are open.
	var original_deck := Session.deck
	Session.deck = Places.FULL
	for depth: int in [0, 1, 3, 5]:
		var room := LocalRoom.new()
		room.open_local("load1-cover", "Tester", true)
		t.check(room.start_playtest(depth), "a local run at depth %d" % depth)
		var now := 0.0
		var allowed_ticks := 0
		var bad := ""
		var dropped := false
		for i in 200:
			var st: Run.RunState = room.host.state
			if LoadCover.allowed(str(st.phase), true):
				allowed_ticks += 1
				if Run.doors_open(st):
					bad = "doors open in %s" % st.phase
				for p: Run.RunPlayer in st.players:
					if p.status != &"ok" or not p.aboard:
						bad = "%s %s aboard=%s in %s" % [p.id, p.status, p.aboard, st.phase]
			elif allowed_ticks > 0:
				dropped = Run.doors_open(st)
				break
			now += 0.05
			room.poll(now)
		t.check(bad == "" and allowed_ticks > 5, "depth %d: while the card may be up (%d ticks) everyone is aboard behind shut doors, unharmed %s" % [depth, allowed_ticks, bad])
		t.check(dropped, "depth %d: the card may not be up from the tick the doors open" % depth)
		room.leave()
	Session.deck = original_deck
