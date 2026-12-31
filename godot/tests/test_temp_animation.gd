extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/temp_view.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Bent = preload("res://client/temp_bent.gd")
const CaughtScene = preload("res://client/caught_scene.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const Places = preload("res://sim/places.gd")
const Host = preload("res://net/host.gd")
const Session = preload("res://net/session.gd")
const HostRules = preload("res://net/host_rules.gd")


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


# --- TP1: bent over somebody ----------------------------------------------------------------------------------------

const SEEDS: Array[String] = ["tp1-a", "tp1-b", "tp1-c", "tp1-d", "tp1-e"]
const DEG := 57.29578


static func _bend_of(seed: String, at := 100.0) -> Bent:
	var b := Bent.new()
	b.begin(seed, "p0", at, Vector2(0.218, -0.524))
	return b


## Which way his face points and how it is tilted, as drawn, in the world.
static func _head(v: TempView) -> Quaternion:
	return (v._skel.global_transform.basis * v._pose_bone("Head").basis).get_rotation_quaternion()


static func _apart(a: Quaternion, b: Quaternion) -> float:
	return rad_to_deg(a.angle_to(b))


func test_bent_he_breathes_and_his_head_moves(t: T) -> void:
	for seed in SEEDS:
		var v := _view()
		v._bent = _bend_of(seed)
		v.show_pose(_pose(0.0, "bend", 0.9), true)
		var hung := _head(v)
		var feet: Array[Transform3D] = [v.transform, v._skel.get_bone_global_pose(0), v._skel.get_bone_global_pose(3), v._skel.get_bone_global_pose(8)]
		var early := 0.0
		var most := 0.0
		var chest := 0.0
		var body := 0.0
		var rest := v._pose_bone("Spine2").basis.get_rotation_quaternion()
		for k in range(16, 600):
			var now := k * 0.05
			v.show_pose(_pose(0.0, "bend", now), true)
			var off := _apart(_head(v), hung)
			if now <= CaughtScene.LENGTH_MS / 1000.0:
				early = maxf(early, off)
			most = maxf(most, off)
			chest = maxf(chest, _apart(v._pose_bone("Spine2").basis.get_rotation_quaternion(), rest))
			var i := 0
			for x: Transform3D in [v.transform, v._skel.get_bone_global_pose(0), v._skel.get_bone_global_pose(3), v._skel.get_bone_global_pose(8)]:
				body = maxf(body, x.origin.distance_to(feet[i].origin) * 1000.0 + _apart(x.basis.get_rotation_quaternion(), feet[i].basis.get_rotation_quaternion()))
				i += 1
		t.check(early < 0.05, "%s: still while the caught player's own scene plays (%.2f degrees)" % [seed, early])
		t.check(most > 20.0, "%s: then his head moves (%.0f degrees at most)" % [seed, most])
		t.check(chest > 2.0 and chest < 12.0, "%s: and he breathes (%.1f degrees)" % [seed, chest])
		t.check(body < 1.0, "%s: his place, hips and feet stay as they are (%.3f mm and degrees)" % [seed, body])
		t.eq(v.clicks.size(), 0, seed + ": without a sound of his stapler")
		v.free()


## A pose shown again is drawn again as it was, also while his head is on its way to somebody and the host's time runs on.
func test_bent_a_held_pose_holds_his_head(t: T) -> void:
	var v := _view()
	v._bent = _bend_of("tp1-a")
	var at := 2.0
	while v._bent.look_at_time(at) < 0.9:
		at += 0.05
	v._bent._seen = {10.0: [true, Vector2(0.2, 1.1)], 10.6: [false, Vector2.ZERO]}
	v._host_t = 11.0
	v.show_pose(_pose(0.0, "bend", at), true)
	t.check(v._bent.to_player > 0.1, "his head is on its way to them (%.2f)" % v._bent.to_player)
	var was := v.drawn_signature()
	v._host_t = 11.3
	v.show_pose(_pose(0.0, "bend", at), true)
	t.eq(v.drawn_signature(), was, "held, no joint moves")
	v.show_pose(_pose(0.0, "bend", at + 0.05), true)
	t.check(v.drawn_signature() != was, "let go, he moves on")
	v.free()


## No beat: over thirty seconds no shift in time lays his head's way, or his breath, over itself.
func test_bent_there_is_no_beat_to_learn(t: T) -> void:
	var firsts := {}
	for seed in SEEDS:
		var b := _bend_of(seed)
		var head: Array[Vector3] = []
		var air: Array[Vector3] = []
		for k in 600:
			head.append(b.head_at(1.25 + k * 0.05))
			air.append(Vector3(b.breath_at(1.25 + k * 0.05), 0.0, 0.0))
		for row: Array in [["his head", head, 0.75], ["his breath", air, 0.75]]:
			var best := _repeats(row[1])
			t.check(best < row[2], "%s: %s does not come round again (%.2f)" % [seed, row[0], best])
		var pauses: Array[float] = []
		var speeds: Array[float] = []
		var kinds := {}
		for i in range(1, b._moves.size()):
			var m: Dictionary = b._moves[i]
			pauses.append(m["at"] - b._moves[i - 1]["at"] - b._moves[i - 1]["len"])
			speeds.append((m["to"] as Vector3).distance_to(m["from"]) / m["len"])
			kinds[m["kind"]] = true
		t.check(pauses.max() - pauses.min() > 1.0 and speeds.max() > 2.0 * speeds.min(),
			"%s: no pause and no speed like the last (%.1f to %.1f s, %.2f to %.2f rad/s)" % [seed, pauses.min(), pauses.max(), speeds.min(), speeds.max()])
		firsts[snappedf(b._moves[0]["at"], 0.05)] = true
	t.check(firsts.size() >= 4, "nor does he always begin alike (%s)" % [firsts.keys()])
	var again := _bend_of(SEEDS[0], 163.4)
	t.check(again.head_at(20.0) != _bend_of(SEEDS[0]).head_at(20.0), "the next catch on the same floor is another")
	var wave: Array[Vector3] = []
	for k in 600:
		wave.append(Vector3(0.0, 0.5 - 0.5 * cos(k * 0.05 * TAU * 1.4), 0.0))
	t.check(_repeats(wave) > 0.95, "a steady nod, as he had, would be found out (%.2f)" % _repeats(wave))


## How well the way something moves fits itself moved on in time, by anything up to half its length, once it has first
## stopped fitting (a slow turn is like itself a moment later, and that is no beat): 1 is a perfect beat.
static func _repeats(places: Array[Vector3]) -> float:
	var x: Array[Vector3] = []
	for i in places.size() - 1:
		x.append(places[i + 1] - places[i])
	var best := -1.0
	var parted := false
	for lag in range(1, x.size() / 2):
		var n := x.size() - lag
		var ma := Vector3.ZERO
		var mb := Vector3.ZERO
		for i in n:
			ma += x[i] / n
			mb += x[i + lag] / n
		var ab := 0.0
		var aa := 0.0
		var bb := 0.0
		for i in n:
			ab += (x[i] - ma).dot(x[i + lag] - mb)
			aa += (x[i] - ma).length_squared()
			bb += (x[i + lag] - mb).length_squared()
		if aa > 0.0 and bb > 0.0:
			var fit := ab / sqrt(aa * bb)
			parted = parted or fit < 0.2
			if parted:
				best = maxf(best, fit)
	return best


## The mask, wherever his head may go, stays clear of the collar: his face never turns further from where it hangs than a
## neck lets it, nor further round to a side.
func test_bent_his_neck_has_an_end(t: T) -> void:
	var v := _view()
	v._bent = _bend_of("tp1-a")
	v.show_pose(_pose(0.0, "bend", 1.0), true)
	var hung := v._face_forward()
	var worst := 0.0
	for k in 72:
		var way := Vector2.from_angle(k * TAU / 72.0) * 1.5
		v._bent.face = Vector3(way.x, way.y, 0.0)
		v._pose_figure("bend", 1.0, 0.0)
		worst = maxf(worst, rad_to_deg(v._face_forward().angle_to(hung)))
	t.check(worst > 60.0 and worst < 70.5, "at most 70 degrees from where it hangs (%.1f)" % worst)
	for k in 36:
		var to := Vector2.from_angle((k + 0.5) * TAU / 36.0) * 1.2
		var side := absf(rad_to_deg(atan2(to.x, to.y)))
		t.eq(Bent.in_reach(to), side < 70.0, "somebody %.0f degrees round to a side" % side)
	v.free()


## Out of the bend, healed or out, whatever his head was doing: no joint jumps, and the bend is gone soon after.
func test_bent_he_comes_up_without_a_jump(t: T) -> void:
	for then: String in ["idle", "walk"]:
		var v := _view()
		var plain := _view()
		v._bent = _bend_of("tp1-b")
		var x := 0.0
		var clock := 0.0
		var had: Array[Quaternion] = []
		var worst := 0.0
		var left := 0.0
		for k in 200:
			var bent := k < 100
			if k == 100:
				clock = 0.0
			clock += 0.01
			x += 0.0 if bent or then == "idle" else 0.013
			var pose := _pose(x, "bend" if bent else then, clock + (12.0 if bent else 0.0))
			v._bent.face = Vector3(0.3, 0.9, 0.4)
			v._bent.breath = 1.0
			v.show_pose(pose, true)
			plain.show_pose(pose, true)
			var now: Array[Quaternion] = []
			for b: String in ["Spine1", "Spine2", "Neck", "Head"]:
				now.append(v._pose_bone(b).basis.get_rotation_quaternion())
			for i in had.size():
				if k >= 99 and k < 160:
					worst = maxf(worst, _apart(had[i], now[i]))
			had = now
			if k > 170:
				left = maxf(left, _apart(v._pose_bone("Head").basis.get_rotation_quaternion(), plain._pose_bone("Head").basis.get_rotation_quaternion()))
		t.check(worst < 9.0, "%s: no joint jumps in a hundredth of a second (%.1f degrees)" % [then, worst])
		t.check(left < 0.1, "%s: and nothing of the bend is left (%.2f)" % [then, left])
		v.free()
		plain.free()


## A real host, the Annex, somebody caught: he looks at them now and then while the way is open, never past a wall, and
## every screen shows the same head at the same host time, at 30 and at 144 frames, and one that joined late.
func test_bent_every_screen_shows_the_same_head(t: T) -> void:
	var with_them := 0.0
	var shut := 0
	for seed: String in (["tp1-a", "tp1-b"] if t.quick else ["tp1-a", "tp1-b", "tp1-c", "tp1-d"]):
		var got := _caught(seed)
		var ref: Array = got["p2"]
		t.check(ref.size() > 2000, "%s: he bends over them (%d frames)" % [seed, ref.size()])
		if ref.size() < 100:
			continue
		for who: String in ["p1", "late"]:
			var worst := 0.0
			var i := 0
			var n := 0
			for row: Array in got[who]:
				# One who joined agrees once it has the last moments' snapshots.
				if row[0] < got[who][0][0] + Bent.SPAN_S + 0.1:
					continue
				while i + 1 < ref.size() and ref[i + 1][0] <= row[0]:
					i += 1
				if i + 1 >= ref.size() or ref[i][0] > row[0]:
					continue
				var k: float = (row[0] - ref[i][0]) / maxf(1e-6, ref[i + 1][0] - ref[i][0])
				worst = maxf(worst, _apart((ref[i][1] as Quaternion).slerp(ref[i + 1][1], k), row[1]))
				n += 1
			t.check(n > 100 and worst < 1.0, "%s, %s: the same head at the same host time (%.2f degrees off in %d frames)" % [seed, who, worst, n])
		for row: Array in ref:
			with_them = maxf(with_them, row[2])
			# Nothing of it a second and a half after the way was last open.
			if row[3] > Bent.SPAN_S + 0.1:
				shut += 1
				if row[2] > 0.0:
					t.check(false, "%s: he looks at somebody past a wall at %.2f s" % [seed, row[0]])
					break
	t.check(with_them > 0.9, "and sometimes his head is with them (%.2f)" % with_them)
	t.check(shut > 100, "with a wall between in %d frames, never" % shut)


## Plays a catch and 28 seconds of the bend: each client's [host time, his head, how far with them, how long the way to
## them has been shut in the host's own state]. Whoever is caught crawls out of his sight for a while, and back.
func _caught(seed: String) -> Dictionary:
	var keep := Session.deck
	Session.deck = Places.FULL
	var net := Transport.MemoryNetwork.new(seed + ":net")
	var rules := HostRules.new(true, 3, Places.FULL)
	rules.lonely = true
	rules.downs = true
	rules.down_ring = true
	var prep := func(s: Run.RunState) -> Run.RunState:
		var o := rules.prepare(s).copy()
		var steps := Floor.distances_from(o.plan, o.plan.landing)
		var at := func(far: int) -> Move.Body:
			for j in steps.size():
				var p := Floor.pos_from_index(o.plan, j)
				if steps[j] == far and p.level == o.plan.landing.level:
					return Move.body_at_cell(o.plan, p)
			return null
		var ps: Array[Run.RunPlayer] = []
		for i in o.players.size():
			var pl := o.players[i].copy()
			pl.body = at.call([10, 3, 2][i])
			pl.aboard = false
			ps.append(pl)
		o.players = ps
		o.phase = &"away"
		var e := o.orderly.copy()
		e.body = at.call(11)
		e.mode = &"hunting"
		o.orderly = e
		return o
	var host := Host.new(net.connect_peer("host"), seed, ["p0", "p1", "p2"] as Array[String], 0.0, prep, rules.step)
	var ms: Array[Dictionary] = []
	for row: Array in [["p0", 60.0, 0.01], ["p1", 30.0, 0.09], ["p2", 144.0, 0.04], ["late", 48.0, 0.03]]:
		ms.append({"id": row[0], "fps": row[1], "from": INF if row[0] == "late" else 0.0, "lag": row[2], "client": null, "view": null, "next": 0.0,
			"body": null, "rows": []})
	var way: Array[Move.Body] = []
	var began := INF
	var open: Array[float] = []
	var g := 0.0
	while g < minf(60.0, began + 28.0):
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
		if st.orderly.mode == &"bending":
			var b := _player_of(st, "p0").body
			if began == INF:
				began = g
				ms[3]["from"] = g + 9.0
				way = _out_of_sight(st.plan, st.orderly.body, b)
			if _open(st.plan, st.orderly.body, b) and (open.is_empty() or st.t > open[-1]):
				open.append(st.t)
		for m in ms:
			if g < m["from"]:
				continue
			if m["client"] == null:
				var peer := net.connect_peer(m["id"])
				for pair: Array in [["host", m["id"]], [m["id"], "host"]]:
					net.set_link(pair[0], pair[1], Transport.LinkConfig.make(m["lag"], 0.02, 0.0, 0.0, 0.0, 0.0))
				m["client"] = Client.new(peer, "host", m["id"], g)
				m["view"] = _view()
				(m["view"] as TempView).set_floor(st.plan)
			var c: Client = m["client"]
			c.receive(g)
			if m["next"] > g + 1e-9:
				continue
			m["next"] = g + 1.0 / float(m["fps"])
			var lf := Client.LocalFrame.new()
			lf.body = m["body"] if m["body"] != null else st.players[0].body
			if m["id"] == "p0" and not way.is_empty():
				# There from 6 s on, back from 16 s on, at a crawl.
				var gone := g - began
				var metres := clampf((gone - 6.0) * 0.55, 0.0, 99.0) if gone < 16.0 else maxf(0.0, minf(5.5, (way.size() - 1) * 2.0) - (gone - 16.0) * 0.55)
				var k := clampf(metres / 2.0, 0.0, way.size() - 1.001)
				var a := way[int(k)]
				var to := way[int(k) + 1]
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
			var v: TempView = m["view"]
			v.host_clicks(c)
			v.show_pose(f.orderly, m["id"] != "p0")
			if m["id"] != "p0" and f.orderly != null and f.orderly["anim"] == "bend":
				var last := -INF
				for at: float in open:
					if at <= f.render_time:
						last = at
				m["rows"].append([f.render_time, _head(v), v._bent.to_player, f.render_time - last])
	var out := {}
	for m in ms:
		out[m["id"]] = m["rows"]
		if m["view"] != null:
			m["view"].free()
		m["client"] = null
	Session.deck = keep
	return out


static func _player_of(s: Run.RunState, id: String) -> Run.RunPlayer:
	for p in s.players:
		if p.id == id:
			return p
	return null


static func _open(fp: Floor.FloorPlan, he: Move.Body, they: Move.Body) -> bool:
	return Sight.has_line_of_sight(fp, Sight.Point3.make(he.x, he.y + 1.05, he.z, he.level), Sight.Point3.make(they.x, they.y + 0.3, they.z, they.level))


## The shortest way on foot, cell by cell, from `they` to a cell with no open line to him.
static func _out_of_sight(fp: Floor.FloorPlan, he: Move.Body, they: Move.Body) -> Array[Move.Body]:
	var steps := Floor.distances_from(fp, Move.cell_of(fp, they))
	var goal := -1
	for j in steps.size():
		var p := Floor.pos_from_index(fp, j)
		if p.level == they.level and steps[j] > 0 and (goal < 0 or steps[j] < steps[goal]) and not _open(fp, he, Move.body_at_cell(fp, p)):
			goal = j
	var out: Array[Move.Body] = [Move.body_at_cell(fp, Floor.pos_from_index(fp, goal))]
	var back := Floor.distances_from(fp, Floor.pos_from_index(fp, goal))
	out.clear()
	var here := Move.cell_of(fp, they)
	while true:
		out.append(Move.body_at_cell(fp, here))
		var far := back[Floor.pos_index(fp, here)]
		if far <= 0:
			break
		for by: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := Floor.Pos.make(here.level, here.x + by.x, here.y + by.y)
			if n.x >= 0 and n.y >= 0 and n.x < fp.width and n.y < fp.height and back[Floor.pos_index(fp, n)] == far - 1:
				here = n
				break
	return out
