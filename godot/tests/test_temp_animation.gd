extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/temp_view.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")


func _view() -> TempView:
	var v := View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	return v


func _pose(x: float, anim: String, at: float) -> Dictionary:
	return {"x": x, "y": 0.0, "z": 0.0, "level": 0, "yaw": PI, "anim": anim, "animTime": at}


func test_animated_staging(t: T) -> void:
	var v := _view()
	var player := v.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for name: StringName in [&"idle", &"walk", &"chase", &"look", &"reach", &"bend"]:
		t.check(player.has_animation(name), "the skinned Temp carries %s" % name)
	v.show_pose(_pose(0.0, "idle", 0.5), true)
	var height := v.standing_height()
	t.check(height >= 1.7 and height <= 1.9, "Temp stands at desk-worker height (%.2f m)" % height)
	var player_names: Array[String] = []
	for name: String in ["temp_stapler", "temp_notes"]:
		var item := v.find_child(name, true, false)
		t.check(item is MeshInstance3D and item.get_parent() is BoneAttachment3D, "%s follows a hand bone" % name)
		if item != null and item.get_parent() is BoneAttachment3D:
			player_names.append((item.get_parent() as BoneAttachment3D).bone_name)
	t.check(player_names.size() == 2 and player_names[0].ends_with("RightHand")
		and player_names[1].ends_with("LeftHand"), "stapler and notes are on the correct hands")
	var old_hash := v.paper_hash()
	v.set_crew("annex", [FaceCodec.encode(FacePaint.starter(FacePaint.STARTERS[0]))])
	t.check(v.paper_hash() != old_hash, "the skinned paper uses the seed-selected photocopy")
	v.show_pose(_pose(0.0, "idle", 15.0), true)
	t.eq(player.assigned_animation, &"look", "standing long enough samples the waiting clip")
	v.show_pose(_pose(0.0, "walk", 0.1), true)
	v.show_pose(_pose(0.13, "walk", 0.2), true)
	t.eq(player.assigned_animation, &"walk", "a slow move samples the shuffling walk")
	v.show_pose(_pose(0.5, "walk", 0.3), true)
	t.eq(player.assigned_animation, &"chase", "a fast move samples the fast walk")
	v.show_pose(_pose(0.5, "reach", 0.6), true)
	t.eq(player.assigned_animation, &"reach", "the catch samples the right-arm jab")
	t.check(absf(player.current_animation_position - player.current_animation_length) < 0.001,
		"the jab hits by the rules' catch deadline")
	v.show_pose(_pose(0.5, "bend", 0.8), true)
	t.eq(player.assigned_animation, &"bend", "the caught pose uses the attack's downward motion")
	t.check(v.standing_height() < height - 0.25, "the Temp folds down toward the victim")
	v.free()


func test_held_frame_freezes_skin_and_props(t: T) -> void:
	var v := _view()
	v.show_pose(_pose(0.0, "walk", 0.1), true)
	var straight := v.drawn_signature()
	v.set_watched(Vector3(2.0, 1.8, 1.0))
	var pose := _pose(0.13, "walk", 0.2)
	v.show_pose(pose, true)
	var watched := v.drawn_signature()
	t.check(straight != watched, "motion and the one-watcher gesture affect the imported bones")
	var prop := v.find_child("temp_stapler", true, false) as MeshInstance3D
	var height := prop.global_position.y
	t.check(height > 1.4, "the stapler rises to face height (%.2f m)" % height)
	# The receiver omits the watched eye point when Stillness holds the last visible frame.
	v.set_watched(null)
	v.show_pose(pose, true)
	t.eq(v.drawn_signature(), watched, "the same held snapshot preserves the complete bone pose")
	t.eq(prop.global_position.y, height, "the held stapler stays exactly where the frozen hand put it")
	t.eq(v.clicks.size(), 0, "holding a pose emits no extra click")
	v.show_pose(_pose(0.26, "walk", 0.3), true)
	t.check(v.drawn_signature() != watched, "new motion releases the held pose")
	t.check(prop.global_position.y < height - 0.25, "the arm drops after the watch ends")
	v.free()


## TL1: a client whose host is this test. `said`: the host times of its clicks so far.
static func _told(said: Array, now: float) -> Client:
	var c := Client.new(Transport.MemoryNetwork.new("told").connect_peer("me"), "host", "me", 0.0)
	for at: Array in said:
		c.events.append({"type": "click", "t": at[0], "why": at[1]})
	c.last_frame = Client.Frame.new()
	c.last_frame.render_time = now
	return c


func test_stapler_sound_is_at_the_held_prop_on_each_click(t: T) -> void:
	var v := _view()
	var camera := Camera3D.new()
	v.get_viewport().add_child(camera)
	camera.position = Vector3(0.0, 1.65, 2.6)
	camera.make_current()
	var stapler := v.find_child("temp_stapler", true, false) as Node3D
	var c := _told([[4.0, "wait"], [4.35, "walk"]], 3.95)
	v.host_clicks(c)
	v.show_pose(_pose(0.0, "idle", 3.95), true)
	t.eq(v.clicks.size(), 0, "no click before the host's own time for it")
	c.last_frame.render_time = 4.08
	v.host_clicks(c)
	v.show_pose(_pose(0.0, "idle", 4.08), true)
	if not t.eq(v.clicks.size(), 1, "one click as the host's standing beat is drawn"):
		camera.free()
		v.free()
		return
	var first: Vector3 = v.clicks[0]["at"]
	t.check(first.is_equal_approx(stapler.global_position), "the idle clip moves the actual held source")
	t.check(v._player.global_position.is_equal_approx(first), "the recorded idle stream emits at the measured prop")
	t.check(v._player.stream.resource_path in View.STAPLES, "the idle cue uses the original recordings")
	var gain := pow(1.0 - camera.global_position.distance_to(first) / View.HEAR_RANGE, 2.0)
	t.check(is_equal_approx(v.clicks[0]["gain"], gain), "the same distance attenuation uses the heard point")
	v.host_clicks(c)
	v.show_pose(_pose(0.0, "idle", 4.08), true)
	t.eq(v.clicks.size(), 1, "a still frame cannot repeat the click")

	# The Temp advances out of view. The host's walking click samples its new fast pose for audio; the metres alone do nothing.
	for at: Array in [[0.45, 4.18], [0.85, 4.28], [1.28, 4.34]]:
		c.last_frame.render_time = at[1]
		v.host_clicks(c)
		v.show_pose(_pose(at[0], "walk", at[1]), false)
	t.eq(v.clicks.size(), 1, "1.28 m walked, and no click the host has not said")
	c.last_frame.render_time = 4.38
	v.host_clicks(c)
	var arrival := _pose(1.43, "walk", 4.38)
	arrival.yaw = PI * 0.5
	v.show_pose(arrival, false)
	if t.eq(v.clicks.size(), 2, "one walking click at the host's beat"):
		var next: Vector3 = v.clicks[1]["at"]
		t.check(not v.visible and next.is_equal_approx(stapler.global_position), "the hidden chase also positions the sound at its posed prop")
		t.check(v._player.global_position.is_equal_approx(next) and next.distance_to(first) > 0.75, "the later click uses its new world location")
		t.check(v._player.stream.resource_path in View.STAPLES, "the walk cue preserves the recorded takes")
		t.eq(v.clicks[0]["at"], first, "later motion does not move the earlier logged origin")
	camera.free()
	v.free()


## The click moved to the host's moment; what it sounds like did not: the four takes, never one twice running, as loud as
## the distance says and dulled by a wall as before.
func test_the_hosts_click_sounds_as_it_always_did(t: T) -> void:
	var v := _view()
	var camera := Camera3D.new()
	v.get_viewport().add_child(camera)
	camera.make_current()
	v._staple_heard = true
	var c := _told([], 0.0)
	var takes: Array[String] = []
	var off := 0.0
	var pitch := Vector2(INF, -INF)
	for k in 40:
		var now := 1.0 + k * 0.6
		camera.position = Vector3(0.0, 1.2, 1.0 + (k % 14) * 2.0)
		c.events.append({"type": "click", "t": now, "why": "walk"})
		c.last_frame.render_time = now
		v.host_clicks(c)
		v.show_pose(_pose(0.02 * k, "walk", now), true)
		takes.append(v._player.stream.resource_path)
		pitch = Vector2(minf(pitch.x, v._player.pitch_scale), maxf(pitch.y, v._player.pitch_scale))
		var d := camera.global_position.distance_to(v._player.global_position)
		off = maxf(off, absf(v._player.volume_db - (linear_to_db(pow(1.0 - d / 30.0, 2.0)) + Sfx.BASE_DB + 5.0)))
	t.eq(v.clicks.size(), 40, "each of the host's clicks once")
	t.check(off < 0.01, "as loud at every distance as before (%.3f dB off)" % off)
	var twice := 0
	var all := {}
	for k in takes.size():
		all[takes[k]] = true
		if k > 0 and takes[k] == takes[k - 1]:
			twice += 1
	t.eq([all.size(), twice], [4, 0], "all four takes, never the same twice running")
	t.check(pitch.x >= 0.97 and pitch.y <= 1.03, "at the pitch they had (%.3f to %.3f)" % [pitch.x, pitch.y])
	camera.free()
	v.free()


## The hand closes on the click and is open again 22 cm of walk (or 0.2 s of standing) later, whatever moment the host says.
func test_the_hand_closes_on_the_hosts_click(t: T) -> void:
	for walk: bool in [true, false]:
		var v := _view()
		var plain := _view()
		var c := _told([[2.0, "walk" if walk else "wait"]], 1.9)
		var most := 0.0
		var most_at := 0.0
		var after := 0.0
		for k in 40:
			var now := 1.9 + k * 0.01
			c.last_frame.render_time = now
			var pose := _pose(k * 0.013, "walk", now) if walk else _pose(0.0, "idle", now)
			v.host_clicks(c)
			v.show_pose(pose, true)
			plain.show_pose(pose, true)
			var hand := int(v._bones["RightHand"])
			var turned := v._skel.get_bone_pose_rotation(hand).angle_to(plain._skel.get_bone_pose_rotation(hand))
			if turned > most:
				most = turned
				most_at = now
			if now < 2.0 - 1e-6 or now > 2.0 + 0.21:
				after = maxf(after, turned)
		t.check(most > 0.13 and most < 0.145 and absf(most_at - 2.09) < 0.025, "%s: it closes on the click (%.3f rad at %.2f s)" % ["walking" if walk else "standing", most, most_at])
		t.check(after < 0.002, "and neither before nor long after (%.4f rad)" % after)
		v.free()
		plain.free()
