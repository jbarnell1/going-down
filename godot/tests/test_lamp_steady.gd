extends RefCounted
## LAMP1: the carried lamp is drawn without stutter. Only how it is drawn: whether a lamp is on, its charge and its
## reach stay the host's rows, and the rules' beam (sim/lamp.gd, what counts as light on a resident) is not touched.
## - this player's own beam is posed every drawn frame from this screen's eye and aim, and that pose is the rules'
##   own beam for the same body, eye, yaw and pitch (no offset that lights what the rules' beam does not reach);
## - another player's beam eases toward its newest row between the host's 20-a-second updates, and jumps (never
##   sweeps) on a teleport or when it comes on;
## - each carrier's light is one node kept for the floor: switching off hides it, switching on shows the same one.

const T = preload("res://tests/t.gd")
const LampView = preload("res://client/lamp_view.gd")
const Lamp = preload("res://sim/lamp.gd")
const Move = preload("res://sim/move.gd")
const PlayLink = preload("res://client/play_link.gd")

static func _row(id: String, on: bool, x: float, yaw: float, pitch := 0.0) -> Dictionary:
	return {"playerId": id, "on": on, "x": x, "y": 1.65, "z": 2.0, "pitch": pitch, "yaw": yaw, "range": 12.0, "charge": 30.0}

static func _fwd(n: Node3D) -> Vector3:
	return -n.transform.basis.z

func test_own_beam_is_posed_every_frame_from_this_screen(t: T) -> void:
	var level := Node3D.new()
	var view := LampView.new()
	# The host's row is stale (a round trip late, 20 a second); the view has turned since.
	var stale := [_row("me", true, 1.0, 0.0)]
	var body := Move.Body.make(3.0, 4.0, 0, 0.5)
	var me := {"x": body.x, "y": body.y, "z": body.z, "eye": 1.55}
	var poses := {}
	for f in 10:
		var yaw := 0.3 + 0.05 * f
		var pitch := -0.1 + 0.01 * f
		view.update(level, stale, "me", {"at": PlayLink.camera_point(me), "yaw": yaw, "pitch": pitch}, 1.0 / 60.0)
		var beam: SpotLight3D = view.beams.get("me")
		if not t.check(beam != null, "frame %d: the own lamp is lit" % f):
			break
		poses[str(beam.transform)] = true
		# The rules' beam for this body, eye and aim (sim/lamp.gd), as the host will compute it once the input lands.
		var rules := Lamp.beam(null, body, 1.55, yaw, pitch)
		var want := Node3D.new()
		want.rotation = Vector3(rules.pitch, rules.yaw, 0.0)
		var off := beam.position.distance_to(Vector3(rules.x, rules.y, rules.z))
		var ang := rad_to_deg(_fwd(beam).angle_to(_fwd(want)))
		want.free()
		if f == 0 or f == 9:
			t.check(off < 0.0001, "frame %d: the own beam starts at the rules' eye point (off by %.4f m)" % [f, off])
			t.check(ang < 0.01, "frame %d: the own beam aims where the view and the rules' beam aim (off by %.3f deg)" % [f, ang])
		elif off >= 0.0001 or ang >= 0.01:
			t.check(false, "frame %d: own beam off the view (%.4f m, %.3f deg)" % [f, off, ang])
	t.eq(poses.size(), 10, "a new pose on each of 10 drawn frames with one unchanged host row")
	t.eq((view.beams["me"] as SpotLight3D).spot_range, 12.0, "the reach is still the host's row")
	# Not on their feet or watching a crewmate (no eye passed): the row poses it.
	view.update(level, stale, "me", {}, 1.0 / 60.0)
	t.check((view.beams["me"] as Node3D).position.is_equal_approx(Vector3(1.0, 1.65, 2.0)), "with no eye of its own the row poses the own beam")
	# On and off stay the host's: a row saying off hides the own beam whatever the screen's eye.
	view.update(level, [_row("me", false, 1.0, 0.0)], "me", {"at": Vector3.ONE, "yaw": 0.0, "pitch": 0.0}, 1.0 / 60.0)
	t.check(view.beams.is_empty(), "the host's off hides the own beam")
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("lamp_view.update(lights_in, s.get(\"lamps\"), link.my_id(), own_eye, dt)") and src.contains("own_eye = {\"at\": PlayLink.camera_point(me), \"yaw\": yaw, \"pitch\": pitch}"),
		"the game passes this screen's own eye and aim, every frame")
	view.free()
	level.free()

func test_other_beams_ease_between_updates_and_jump_on_a_teleport(t: T) -> void:
	var level := Node3D.new()
	var view := LampView.new()
	var dt := 1.0 / 60.0
	view.update(level, [_row("b", true, 1.0, 0.0)], "me", {}, dt)
	var beam: SpotLight3D = view.beams.get("b")
	t.check(beam != null and is_equal_approx(beam.rotation.y, 0.0), "a crewmate's lamp coming on appears at its row at once")
	# The next host update turns them 0.5 rad: one drawn frame later the beam is part of the way there, not all of it.
	view.update(level, [_row("b", true, 1.0, 0.5)], "me", {}, dt)
	var y1 := beam.rotation.y
	t.check(y1 > 0.05 and y1 < 0.45, "one frame after an update the beam has eased part of the way (%.3f of 0.5 rad)" % y1)
	for i in 30:
		view.update(level, [_row("b", true, 1.0, 0.5)], "me", {}, dt)
	t.check(absf(beam.rotation.y - 0.5) < 0.01, "half a second on it aims where the row does (%.4f)" % beam.rotation.y)
	# Across the half-turn (pi to -pi) the short way round, never a full sweep the other way.
	view.update(level, [_row("b", true, 1.0, 3.1)], "me", {}, 0.0)
	view.update(level, [_row("b", true, 1.0, -3.1)], "me", {}, dt)
	t.check(absf(angle_difference(beam.rotation.y, 3.1)) < 0.09, "across the half-turn it eases the short way (%.3f)" % beam.rotation.y)
	# A teleport (more than SNAP_METRES between rows) jumps.
	view.update(level, [_row("b", true, 9.0, -3.1)], "me", {}, dt)
	t.check(is_equal_approx(beam.position.x, 9.0), "a teleport jumps the beam, never sweeps it across the floor (x %.2f)" % beam.position.x)
	view.free()
	level.free()

func test_one_light_per_carrier_shown_and_hidden(t: T) -> void:
	var level := Node3D.new()
	var view := LampView.new()
	view.update(level, [_row("me", true, 1.0, 0.0)], "me", {}, 0.0)
	var first: Node = view.beams.get("me")
	var lights := func() -> int:
		var n := 0
		for c in level.get_children():
			if c is SpotLight3D and not c.is_queued_for_deletion():
				n += 1
		return n
	for i in 3:
		view.update(level, [_row("me", false, 1.0, 0.0)], "me", {}, 0.0)
		t.check(view.beams.is_empty() and is_instance_valid(first) and not (first as Node3D).visible, "press %d off: the beam is hidden, not freed" % i)
		view.update(level, [_row("me", true, 1.0, 0.0)], "me", {}, 0.0)
		t.check(view.beams.get("me") == first and (first as Node3D).visible, "press %d on: the same light is shown again" % i)
	t.eq(lights.call(), 1, "one light on the level after three presses off and on")
	view.free()
	level.free()
