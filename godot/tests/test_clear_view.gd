# AV7V: what a player sees and hears when a resident comes for them is clear.
#   1. A new player's one-time key lines sit on the low row, on every floor, and meet nothing else on the screen;
#      a prompt for doing something at a thing stays where the eye is.
extends RefCounted

const T = preload("res://tests/t.gd")
const Hud = preload("res://client/hud.gd")
const PlayLink = preload("res://client/play_link.gd")
const FirstSteps = preload("res://client/first_steps.gd")
const QuotaView = preload("res://client/quota_view.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const Captions = preload("res://tests/test_caption_band.gd")

const SIZES: Array[Vector2] = [Vector2(640, 360), Vector2(960, 540), Vector2(1280, 720), Vector2(1920, 1080)]

func test_the_key_lines_leave_the_middle_of_the_picture(t: T) -> void:
	var steps: Array[String] = [FirstSteps.LAMP, FirstSteps.INSTRUMENT, FirstSteps.RECORD, FirstSteps.FLARE_IN_HAND, FirstSteps.FLARE_SLOT % 3]
	var caps := Captions._captions()
	for wh in SIZES:
		var hud: Hud = Hud.new()
		hud.size = wh
		hud.osd_on = true
		hud.nerve = [40.0, -3.0, -2.0, -1.0, 1.0, -15.0, 0.0]
		hud.health = 60.0
		hud.floor_quota_line = "FLOOR RECORDED 1160/1160"
		hud.job_line = "BANDS READ 1/2"
		hud.job_rows = PackedStringArray(["REGISTER  104  417  233", "          417  580", "BED 2  417  12 MAR", "BED 3  104  11 MAR", "STAMP JAMMED"])
		hud.eyes = {"on": true, "need": 3, "lit": 1, "all": false}
		hud.plan(0)
		var px := hud._scale()
		for line in steps:
			hud.subtitle = ""
			hud.quota_line = ""
			hud.prompt = line
			var w := PixelFont.width(line) * px
			var r := Rect2((wh.x - w) * 0.5 - 4.0 * px, hud._prompt_y(px) - 3.0 * px, w + 8.0 * px, 13.0 * px)
			t.check(r.position.y >= wh.y * 0.77, "%s: \"%s\" is under the middle of the picture (%s)" % [wh, line, r])
			t.check(r.end.y <= hud.slot_row_top() and r.position.x >= 0.0, "%s: and over the belt" % wh)
			t.check(not r.intersects(hud.nerve_box(px)), "%s: clear of the nerve" % wh)
			var health := Rect2(maxf(wh.x * 0.06, 16.0), wh.y - maxf(wh.y * 0.06, 12.0) - 44.0 * px, 82.0 * px, 16.0 * px)
			if line == FirstSteps.INSTRUMENT:   # the others are the practice floor's, which has no health
				t.check(not r.intersects(health), "%s: and of the health %s" % [wh, health])
			for row: Array in hud.job_rows_at(100.0):
				t.check(not r.intersects(Rect2(row[1], Vector2(PixelFont.width(row[0]), 8) * float(row[2]))), "%s: and of the crew's list" % wh)
			for quota: String in ["", QuotaView.PRACTICE_MET, "WAITING FOR BOT-1, BOT-2, BOT-3"]:
				hud.quota_line = quota
				var lift := Rect2(0.0, hud._quota_y(px) - 3.0 * px, wh.x, 13.0 * px)
				if quota != "":
					t.check(not lift.intersects(r) and absf(lift.position.y + 3.0 * px - wh.y * 0.62) <= 1.0, "%s: the lift's line is in its own place, off it" % wh)
				for c in caps:
					hud.subtitle = c
					var sr := hud.subtitle_rect()
					if sr.intersects(r) or (quota != "" and sr.intersects(lift)) or sr.position.y < 0.0:
						t.check(false, "%s: \"%s\" or the lift's line \"%s\" is met by the caption %s" % [wh, line, quota, sr])
						break
					var e := hud.eyes_y(px)
					var eyes := Rect2(0.0, e - 3.5 * px, wh.x, 7.0 * px)
					if eyes.intersects(r) or eyes.intersects(sr):
						t.check(false, "%s: the eye marks %s meet \"%s\" or the caption %s" % [wh, eyes, line, sr])
						break
		hud.quota_line = ""
		hud.subtitle = "LISTEN. SOMETHING ON THIS FLOOR HAS STARTED TO MOVE."
		hud.prompt = ""
		var bare := float(hud._subtitle_layout()["sc"])
		hud.prompt = FirstSteps.INSTRUMENT
		t.eq(float(hud._subtitle_layout()["sc"]), bare, "%s: the voice's words are no smaller for it" % wh)
		for at_a_thing: String in ["F  CALL", "F  PICK UP", "HOLD F TO HELP", "F  HIDE: WARDROBE    SHIFT+F  QUICK BUT LOUD"]:
			hud.prompt = at_a_thing
			t.eq(hud._prompt_y(px), wh.y * 0.62, "%s: \"%s\" stays where the eye is" % [wh, at_a_thing])
		hud.free()

# 2. The Reactor, downed: the view goes along the open floor, once, and is the player's own; the one who struck does not
#    stand in the camera.

const DownView = preload("res://client/down_view.gd")
const CrewFour = preload("res://client/station_crew_view.gd")
const GameScene = preload("res://main.tscn")
const Frames = preload("res://tests/test_main_frames.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Move = preload("res://sim/move.gd")
const StationFloor = preload("res://sim/station_floor.gd")
const EyeHeight = preload("res://client/eye_height.gd")

static func _off_view(yaw: float, from: Vector2, to: Vector2) -> float:
	return absf(rad_to_deg(Vector2(-sin(yaw), -cos(yaw)).angle_to(to - from)))

func test_the_downed_view_is_open_floor_with_nobody_over_it(t: T) -> void:
	# A corridor 2 m wide along x, the attacker at every side.
	var free := func(q: Vector2) -> bool: return absf(q.y) <= 0.7 and q.x >= -9.0 and q.x <= 9.0
	for deg in range(0, 360, 15):
		var him: Array[Vector2] = [Vector2.from_angle(deg_to_rad(deg)) * 0.6]
		var yaw := DownView.clear_look(Vector2.ZERO, him, free)
		t.check(_off_view(yaw, Vector2.ZERO, him[0]) >= 80.0, "he strikes from %d: he is out of the picture (%.0f off)" % [deg, _off_view(yaw, Vector2.ZERO, him[0])])
		if absf(cos(deg_to_rad(deg))) > 0.3:
			t.check(absf(sin(yaw)) > 0.95, "from %d: down the corridor, not at its wall (yaw %.2f)" % [deg, yaw])
		for free_spot: bool in [true, false]:
			var spot := func(_q: Vector2) -> bool: return free_spot
			var at := Vector3(him[0].x, 0.0, him[0].y)
			var d := (at + CrewFour.stand_off(at, Vector3.ZERO, spot)).length()
			t.check(absf(d - (CrewFour.KEEP if free_spot else 0.6)) < 0.001, "drawn %.2f m off" % d)
	t.eq(CrewFour.stand_off(Vector3(0.6, 0, 0), Vector3.INF, func(_q: Vector2) -> bool: return true), Vector3.ZERO, "for a player on their feet he is drawn where he is")

## The real game on the Reactor: caught by the rules, crawling by the real key, looking round, and helped up by a friend.
func test_down_on_the_reactor_in_the_real_game(t: T) -> void:
	for soft: bool in [false, true]:
		_down_on_the_reactor(t, soft)

func _down_on_the_reactor(t: T, soft: bool) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	game._test_port = 1   # a friend from the room's own crew (net/local_room.gd test_standin); no channel is opened
	game._solo_bots = 1
	game.caught_pref.soft = soft
	Frames._frames(game, 20)
	game._open_playtest()
	game.start.press("7")
	var drawn := {}   # the station's view: a node here is not run by the engine between the frames
	var frames := func(n: int) -> void:
		for i in n:
			Frames._frames(game, 1)
			if not drawn.is_empty():
				drawn["view"]._process(1.0 / 60.0)
	for i in 60:
		Frames._frames(game, 30)
		if game.level != null and game.level.has_meta(&"station") and str(game.snap.get("phase", "")) in ["unloading", "away"]:
			break
	var host: Object = game.link.rc.host
	var view: Node = game.level.get_meta(&"station")
	drawn["view"] = view
	var said := "SOFT" if soft else "FULL"
	t.check(host.state.station != null and view != null, "%s: the Reactor is on screen" % said)
	# On open floor in the hall, the power gone, one of the four just behind and the others far.
	var plan: Variant = game.link.plan
	var solids: Variant = game.link.floor_solids()
	var b0: StationFloor.Body4 = host.state.station.bodies[0]
	var spot := Vector2.INF
	for r in range(6, 40):
		for a in 16:
			var q := Vector2(b0.body.x, b0.body.z) + Vector2.from_angle(TAU * a / 16.0) * r * 0.25
			if spot == Vector2.INF and Move.clear_at(plan, solids, 0, q.x, q.y, 0.35) and Move.clear_at(plan, solids, 0, q.x + 0.65, q.y, 0.35) \
					and Move.clear_at(plan, solids, 0, q.x - 0.8, q.y, 0.35) and Move.clear_at(plan, solids, 0, q.x + 1.3, q.y, 0.35):
				spot = q
	t.check(spot != Vector2.INF, "%s: open floor to stand on" % said)
	var me := Move.Body.make(spot.x, spot.y, 0, 0.0)
	game.link.body = me
	game.link.rc.place(me)
	game.yaw = -PI / 2.0   # looking at him
	game.pitch = 0.3
	var st: StationFloor.StationFloor = host.state.station.copy()
	st.power = StationFloor.Power.EMERGENCY
	st.hold_left = 0.0
	st.awake = 30.0
	for i in st.bodies.size():
		st.bodies[i] = st.bodies[i].copy()
		st.bodies[i].phase = "zombie_run"
		if i > 0:
			st.bodies[i].quiet_until = INF
	st.bodies[0].body = Move.Body.make(spot.x + 0.65, spot.y, 0, 0.0)
	var ns: Variant = host.state.copy()
	ns.station = st
	host.state = ns
	var status := func() -> String: return str((game.snap.get("me", {}) as Dictionary).get("status", ""))
	for i in 240:
		frames.call(1)
		if status.call() == "down":
			break
	t.eq(status.call(), "down", "%s: the rules put the player down" % said)
	frames.call(90 if soft else 3)
	var him := Vector2(host.state.station.bodies[0].body.x, host.state.station.bodies[0].body.z)
	var here := Vector2(game.link.body.x, game.link.body.z)
	t.check(him.distance_to(here) < CrewFour.KEEP, "%s: by the rules he is right over them (%.2f m)" % [said, him.distance_to(here)])
	t.check(absf(game.pitch) < 0.12, "%s: the view is level, along the floor (%.2f)" % [said, game.pitch])
	t.check(_off_view(game.yaw, here, him) >= 75.0, "%s: and he is not in it (%.0f off)" % [said, _off_view(game.yaw, here, him)])
	var yaw := float(game.yaw)
	frames.call(80)
	t.check(is_equal_approx(yaw, game.yaw), "%s: nothing turns it after that (%.3f, %.3f)" % [said, yaw, game.yaw])
	t.check(absf(game.cam.position.y - EyeHeight.DOWN) < 0.03, "%s: from the floor (%.2f)" % [said, game.cam.position.y])
	t.note("%s: states %s, drawn %s" % [said, view.crew.states, view.crew.figures.map(func(f: Node3D) -> Vector3: return f.global_position)])
	for f: Node3D in view.crew.figures:
		var d := Vector2(f.global_position.x - game.cam.global_position.x, f.global_position.z - game.cam.global_position.z).length()
		t.check(d >= CrewFour.KEEP - 0.1, "%s: nobody stands in the camera (%.2f m)" % [said, d])
	# The crawl, by the key.
	var from := here
	Frames._key(KEY_W, true)
	Input.flush_buffered_events()
	frames.call(90)
	Frames._key(KEY_W, false)
	Input.flush_buffered_events()
	var went := Vector2(game.link.body.x, game.link.body.z) - from
	t.check(went.length() > 0.3 and absf(went.angle_to(Vector2(-sin(yaw), -cos(yaw)))) < 0.2, "%s: W crawls the way the view shows (%.2f m)" % [said, went.length()])
	game.yaw += 1.0
	game.pitch = 0.2
	frames.call(20)
	t.check(is_equal_approx(game.yaw, yaw + 1.0) and is_equal_approx(game.pitch, 0.2), "%s: the player looks where they like" % said)
	# A friend helps them up.
	var lies: Move.Body = game.link.body
	var by := game.link.rc.test_standin(Move.Body.make(lies.x + 0.5, lies.z, 0, 0.0), 0.0) as String
	game.link.rc.test_standin_use(true)
	for i in 60 * 6:
		frames.call(1)
		if status.call() == "ok":
			break
	t.check(by != "" and status.call() == "ok", "%s: helped up (%s, %s)" % [said, by, status.call()])
	frames.call(30)
	t.check(is_equal_approx(game.yaw, yaw + 1.0) and is_equal_approx(game.pitch, 0.2), "%s: up again with their own view" % said)
	t.check(view.crew.lying_at == Vector3.INF, "%s: and he is drawn where he is again" % said)
	game.free()
	Session.deck = original

# 3. The Playroom, caught: the smile and FOUND have the picture first, and the keys work under them.

const CaughtScene = preload("res://client/caught_scene.gd")
const HideView = preload("res://client/hide_view.gd")
const Stale = preload("res://tests/test_stale_lines.gd")

func test_the_smile_comes_before_the_lifts_words(t: T) -> void:
	var hud: Hud = Hud.new()
	hud.size = Vector2(1280, 720)
	hud.osd_on = true
	hud.big_note = "FOUND"
	hud.prompt = "CAM 1  FLOOR 4  LIFT LANDING   E NEXT   Q BACK"
	hud.watch_note = "OUT   YOU REJOIN WHEN THE CAR NEXT MOVES"
	hud.subtitle = "NOBODY LEFT TO BOARD."
	hud.skip_line = "SPACE TO SKIP 0/1"
	var all := hud.fixed_rects().size()
	hud.first_beat = true
	t.eq(hud.fixed_rects().size(), 1, "with the smile: PLAY and no other line (%d without it)" % all)
	hud.menu_on = true
	t.check(not hud.beat_on(), "a card the player opens is not held back")
	hud.free()
	var clear := 0
	for ms in range(0, CaughtScene.LENGTH_MS, 10):
		var d := CaughtScene._timeline("minder", float(ms))
		if bool(d["shown"]) and absf(float(d["y"])) < 0.08 and float(d["snow"]) < 0.2 and float(d["black"]) == 0.0:
			clear += 10
	for ms in range(0, 1080, 40):
		var d := CaughtScene._timeline("minder", float(ms))
		var on_card := float(d["light"]) * pow((d["light_at"] as Vector3).distance_to(Vector3(d["x"], d["y"], -float(d["dist"]))), -CaughtScene.LIGHT_FALL)
		t.check(on_card > 0.3 and on_card < 0.8, "%d ms: the card is lit, not burnt out to white (%.2f)" % [ms, on_card])
	t.check(clear >= CaughtScene.SMILE_ALONE - 80, "it is in place in a clean picture for %d ms" % clear)

## The Minder's card as it is drawn now, on a screen 1 high and 16/9 wide (its corner of the picture's middle at 0, 0).
static func _card(scene: Node3D, cam: Camera3D) -> Rect2:
	var f: Dictionary = scene._figures["minder"]
	var skel: Skeleton3D = f["skel"]
	var b := int(f["bone"])
	var carry := skel.global_transform * skel.get_bone_global_pose(b) * skel.get_bone_global_rest(b).affine_inverse()
	var out := Rect2()
	var first := true
	for mi: MeshInstance3D in (f["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree():
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat == null or not mat.resource_name.begins_with("Minder_mask"):
				continue
			var to_skel := skel.global_transform.affine_inverse() * mi.global_transform
			for v: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var q := cam.global_transform.affine_inverse() * (carry * (to_skel * v)) - Vector3(cam.h_offset, cam.v_offset, 0.0)
				if q.z > -cam.near:
					return Rect2()   # through the lens
				var p := Vector2(q.x, -q.y) / (-q.z * 2.0 * tan(deg_to_rad(cam.fov) * 0.5))
				out = Rect2(p, Vector2.ZERO) if first else out.expand(p)
				first = false
	return out

## What lies over the smile in this frame, "" for nothing: what is drawn, not what the script meant.
static func _over_the_smile(game: Node) -> String:
	var bad: Array[String] = []
	var tape: ShaderMaterial = game.tape_mat
	for k: String in ["snow", "glitch", "cctv"]:
		if float(tape.get_shader_parameter(k)) > 0.05:
			bad.append("%s %.2f" % [k, float(tape.get_shader_parameter(k))])
	var over: Control = game.caught_scene.overlay
	if over.flash > 0.02 or over.black > 0.0 or over.bar_a > 0.0:
		bad.append("flash or black")
	if game.hud.black or game.hud.letterbox or game.hud.fade > 0.0 or game.wipe_on:
		bad.append("the hud's black or the wipe")
	var flat: Control = game.hide_view.overlay
	if flat.draws_anything(flat.mode, flat.catch_k, flat.hat):
		bad.append("the flat card")
	if game.sub.render_target_update_mode != SubViewport.UPDATE_ALWAYS or game.sub.scaling_3d_scale != 1.0:
		bad.append("a camera feed's coarse picture")
	if game.orderly.visible:
		bad.append("the floor's own Minder in the way")
	if game.cam.position.distance_to(PlayLink.camera_point(game.snap["me"])) > 0.05:
		bad.append("not the player's own eye")
	var card := _card(game.caught_scene, game.cam)
	if card.size.y < 0.45 or card.size.y > 0.95 or card.get_center().length() > 0.15:
		bad.append("the card %s" % card)
	var hud: Hud = game.hud
	var on_screen := Rect2(card.position * hud.size.y + hud.size * 0.5, card.size * hud.size.y)
	var lines := hud.fixed_rects()
	if hud.big_note != "":
		lines.append(hud.big_note_rect(hud._scale()))
	for r in lines:
		if r.intersects(on_screen):
			bad.append("a line %s on the card %s" % [r, on_screen])
	return "; ".join(bad)

func test_the_smile_is_drawn_when_the_run_ends_with_it(t: T) -> void:
	_smile(t, 0)

func test_the_smile_is_drawn_while_friends_are_still_up(t: T) -> void:
	_smile(t, 2)

func _smile(t: T, friends: int) -> void:
	var said := "alone" if friends == 0 else "with friends"
	var original := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	Frames._frames(game, 20)
	if friends > 0:
		game._test_port = 1
		game._solo_bots = friends
	game._open_playtest()
	game.start.press("4")
	for i in 60:
		Frames._frames(game, 30)
		if str(game.snap.get("phase", "")) in ["unloading", "away"]:
			break
	t.eq(str(game.link.plan_dict.get("place", "")), "playroom", "the Playroom is on screen")
	t.eq((game.snap.get("others", []) as Array).size(), friends, "%s: %d others" % [said, friends])
	# The screen's clock by the frame, as filmed: sixty of them are a second.
	game._film_ms0 = game._ticks()
	game._film_t = game._now()
	game._film_from = game._film_t
	game._film_fps = 60.0
	var clean := 0
	var most := 0
	var worst := {}
	var frames := 0
	var pressed := false
	var held_back := 0
	var found_said := 0
	var words_wait := 0
	for i in 1500:
		if game.caught_scene.started < 0 and frames == 0 and i % 60 == 0:
			var o: Move.Body = game.link.rc.host.state.seek.minder.body
			game.link.body = Move.Body.make(o.x + 0.6, o.z, o.level, o.y)
			game.link.rc.place(game.link.body)
		Frames._frames(game, 1)
		if game.caught_scene.started < 0:
			if frames > 0:
				break
			continue
		frames += 1
		var bad := _over_the_smile(game)
		if bad == "":
			clean += 1
			held_back += int(game.hud.prompt != "" or game.hud.watch_note != "" or game.hud.skip_line != "")
			found_said += int(game.hud.big_note == HideView.FOUND)
			words_wait += int(game.announcer._smile_ms >= 0)
		else:
			worst[bad.left(200)] = frames
			clean = 0
		most = maxi(most, clean)
		if not pressed and game.cam_feed.active() and clean > 0:
			pressed = true
			var camera_was: int = game.cam_feed.index
			var eyes_was: String = game.cam_feed.eyes_id
			Frames._key(KEY_E, true)
			Input.flush_buffered_events()
			Frames._key(KEY_E, false)
			Input.flush_buffered_events()
			Frames._frames(game, 2)
			frames += 2
			clean += 2
			t.check(game.cam_feed.index != camera_was or game.cam_feed.eyes_id != eyes_was, "%s: E goes to the next camera under the smile (%d, %d)" % [said, camera_was, game.cam_feed.index])
	t.check(most >= 46, "%s: the 3D smile clear and whole for %d frames of sixty a second on end (of %d; else %s)" % [said, most, frames, worst])
	t.check(held_back > 0, "%s: lines were held back under it" % said)
	t.check(pressed, "%s: and a key was tried" % said)
	t.check(found_said >= 44, "%s: FOUND is said with the smile (%d frames)" % [said, found_said])
	t.check(words_wait >= 44, "%s: and the voice's words wait for it to end (%d frames)" % [said, words_wait])
	Frames._frames(game, 12)
	# AV7A: what the voice said with the smile is on the screen after it, alone too (there the ride's reel already runs).
	var last: Dictionary = game.announcer.said_count.back()
	t.eq(str(last["line"]), "grab", "%s: the voice said a line with the smile" % said)
	t.check(game.hud.subtitle.begins_with(str(last["text"])) and not game.hud.beat_on(), "%s: and its caption is drawn after it (\"%s\")" % [said, game.hud.subtitle])
	# AV7A: FOUND goes when the watched view begins, though the rules' row says "found" for ten seconds more.
	t.eq(str(((game.snap.get("mySeek", {}) as Dictionary)).get("status", "")), "found", "%s: by the rules still found" % said)
	t.check(game.crew_watch.watching and game.hud.big_note == "", "%s: watching, and FOUND is gone (\"%s\")" % [said, game.hud.big_note])
	t.eq(game.announcer._smile_ms, -1, "%s: the voice's words are free again" % said)
	if friends == 0:
		t.check(game.wipe_on and float(game.tape_mat.get_shader_parameter("cctv")) == 0.0 and game.sub.scaling_3d_scale == 1.0 and is_equal_approx(game.cam.fov, game.VFOV), "alone: then the wipe's own scene, not through a security camera")
	else:
		t.check(not game.wipe_on and game.crew_watch.watching and game.hud.prompt != "", "with friends: then what the player watches, and its line (%s)" % game.hud.prompt)
		# A feed moves: a new picture twelve times a second (it stood still, and its first picture was the burnt-out smile).
		# By _update_watch alone: whole frames would soon seat the player at the party's table, which has a view of its own.
		var out: Dictionary = game.snap
		game.cam_feed.jump(0, game._ticks())
		game._update_watch(out, false)
		var pictures := {}
		for i in 36:
			game._film_t += 1.0 / 60.0
			game._update_watch(out, false)
			pictures[game._feed_frame_ms] = true
		t.check(game.cam_feed.on_cam and game.sub.scaling_3d_scale < 1.0 and pictures.size() >= 5 and pictures.size() <= 8, "a camera's feed is drawn anew: %d pictures in 0.6 s" % pictures.size())
		# And the feeds go round by themselves, by the same clock.
		var rounds: int = game.cam_feed.cycles
		game.cam_feed.changed_at = game._ticks() - game.CamFeed.CYCLE_MS
		game.cam_feed.key_at = game._ticks() - game.CamFeed.HOLD_MS
		game._update_watch(out, false)
		t.eq(game.cam_feed.cycles, rounds + 1, "with no key pressed the next camera comes")
	game.free()
	Session.deck = original

## AV7A: what the voice says as the Minder takes someone is read in full once the smile is over, and no other line starts
## under it.
func test_a_line_said_under_the_smile_has_its_caption_after_it(t: T) -> void:
	for id: String in ["grab_1", "grab_2", "grab_3"]:
		var a := Stale._ann("smile-" + id, "playroom")
		a.decks["grab"] = [id]
		a.friend_up = false
		a.under_the_smile(true)
		t.eq(a.say_grab(HideView.LINE_MS, true), id, "alone the grab's line is said at once, with the smile")
		t.check(a.speaking() and a.said_count.size() == 1, "%s: nobody else is up, so nothing waits" % id)
		var text := str(a.lines[id].plain)
		for i in 24:
			a.clock_ms += 50
			a.under_the_smile(true)
			a.update()
		a.under_the_smile(false)
		t.eq(a.shown(), text, "%s: the caption stands right after it" % id)
		var ms := 0
		while a.shown() == text and ms < 9000:
			ms += 50
			a.clock_ms += 50
			a.under_the_smile(false)
		t.check(ms >= a._length_ms(id, 0) - 50 and ms >= HideView.LINE_MS - 50, "%s: for as long as the line is (%d ms)" % [id, ms])
		a.free()
	# With a friend still up voice and caption start together as the smile gives way to the friend's view, and end together.
	for id: String in ["grab_1", "grab_2", "grab_3"]:
		var f := Stale._ann("smile-friend-" + id, "playroom")
		f.decks["grab"] = [id]
		f.friend_up = true
		t.eq(f.say_grab(HideView.LINE_MS, true), id, "the grab has its line")
		f.under_the_smile(false)   # (the host's word can be here a frame or two before the smile)
		for i in 24:
			f.clock_ms += 50
			f.under_the_smile(true)
			f.update()
			t.check(not f.speaking() and f.shown() == "" and f.said_count.is_empty(), "%s: nothing is said over the smile" % id)
		f.clock_ms += 50
		f.under_the_smile(false)
		var words := str(f.lines[id].plain)
		var ran := 0
		while f.speaking() and ran < 9000:
			t.eq(f.shown(), words, "%s: its caption stands while it is said (%d ms)" % [id, ran])
			ran += 50
			f.clock_ms += 50
			f.under_the_smile(false)
			f.update()
		t.check(ran >= f._length_ms(id, 0) - 50 and f.said_count.size() == 1, "%s: said once, whole, from the cut (%d ms)" % [id, ran])
		f.free()
	# Whenever the host's word comes, and whenever the welcome falls: once, never over the smile, and at the latest with the
	# friend's view (the smile has frames 10 to 79 here; the word comes in the frame, after the smile is told of).
	for word: int in [9, 10, 11, 40, 79, 80, 81, 95]:
		for welcome: int in [-1, 9, 10, 40, 79, 80]:
			var g := Stale._ann("smile-when", "playroom")
			g.friend_up = true
			var at := -1
			for i in 130:
				g.clock_ms += 17
				if i == welcome:
					g.start_run()
				g.under_the_smile(i >= 10 and i < 80)
				if i == word:
					g.say_grab(HideView.LINE_MS, true)
				g.update()
				if at < 0 and not g.said_count.is_empty():
					at = i
			t.eq([g.said_count.size(), at], [1, maxi(80, word)], "the word in frame %d, the welcome in %d: said once, in frame" % [word, welcome])
			g.free()
	# One long frame before the smile is no wait for it.
	var l := Stale._ann("smile-long", "playroom")
	l.friend_up = true
	l.say_grab(HideView.LINE_MS, true)
	l.clock_ms += 900
	l.under_the_smile(false)
	t.check(l.said_count.is_empty(), "a long frame, and the smile may still come")
	l.under_the_smile(true)
	l.drop_grab()
	l.under_the_smile(false)
	t.check(l.said_count.is_empty(), "another run does not begin with it")
	l.free()
	# Whoever only sees it happen hears it at once; and with no smile it is not lost.
	var o := Stale._ann("smile-others", "playroom")
	o.friend_up = true
	o.say_grab(HideView.LINE_MS, false)
	t.check(o.speaking() and o.shown() != "", "a friend who sees it hears it at once")
	o.free()
	var n := Stale._ann("smile-none", "playroom")
	n.friend_up = true
	n.say_grab(HideView.LINE_MS, true)
	for i in 12:
		n.clock_ms += 50
		n.under_the_smile(false)
	t.eq(n.said_count.size(), 1, "with no smile it is said all the same")
	n.free()
	# With nothing of the count being said, another line waits for the smile's end, and is then said.
	var w := Stale._ann("smile-wait", "playroom")
	w.under_the_smile(true)
	w.request("taken")
	for i in 24:
		w.clock_ms += 50
		w.under_the_smile(true)
		w.update()
	t.check(not Stale._said(w, "taken"), "no other line starts under the smile")
	w.under_the_smile(false)
	Stale._run(w, 300)
	t.check(Stale._said(w, "taken") and w.shown() != "", "it is said after it, with its caption")
	w.free()
	# The recordings are longer than the caption used to be.
	var b := Stale._ann("smile-real", "playroom")
	b.fake = false
	for v: String in ["bella", "brian"]:
		b.voice = v
		t.check(b._said_ms("grab_3") > 3500, "%s's party line is %d ms" % [v, b._said_ms("grab_3")])
	b.free()

func test_the_last_caption_and_the_skip_line_have_places_of_their_own(t: T) -> void:
	for size: Vector2 in [Vector2(1280, 720), Vector2(640, 360), Vector2(1920, 1080)]:
		for wipe: bool in [true, false]:
			var hud: Hud = Hud.new()
			hud.size = size
			hud.letterbox = wipe
			hud.subtitle = "And that is everyone! Thank you for your service. A new crew will be along shortly."
			hud.skip_line = "SPACE TO SKIP 0/1"
			var gap := hud.skip_rect().position.y - hud.subtitle_rect().end.y
			t.check(gap >= 3.0 * hud._scale(), "%s, wipe %s: the caption ends %.0f over the skip line" % [size, wipe, gap])
			t.check(hud.skip_rect().end.y <= size.y and (not wipe or hud.skip_rect().position.y >= size.y - floorf(size.y * 0.12)), "%s, wipe %s: which is whole, in the bar's black" % [size, wipe])
			if wipe:
				t.check(hud.subtitle_rect().end.y <= size.y - floorf(size.y * 0.12), "%s: the caption on the picture, not in the bar" % size)
			if not wipe:
				t.check(hud.skip_rect().end.y <= hud.slot_row_top(), "%s: and over the slots" % size)
				hud.prompt = FirstSteps.INSTRUMENT
				t.check(hud.skip_rect().end.y <= hud._prompt_y(hud._scale()) and hud.subtitle_rect().end.y < hud.skip_rect().position.y, "%s: with a key line too" % size)
			hud.free()

# 4. The Annex: the first staple steps out of the hum, and the page at the lens keeps its ink and its edges.

const TempView = preload("res://client/temp_view.gd")
const Run = preload("res://sim/run.gd")
const Sight = preload("res://sim/sight.gd")

func test_the_first_staple_steps_out_of_the_hum(t: T) -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var bus := AudioServer.get_bus_index(&"Ambience")
	var stages := AudioServer.get_bus_effect_count(bus)
	var level := AudioServer.get_bus_volume_db(bus)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var v: Node3D = TempView.new()
	root.add_child(v)
	v._click("walk", Vector3(0, 1, 28))
	v._process(0.02)
	t.eq([AudioServer.get_bus_effect_count(bus), v._player.playing], [stages, true], "28 m off: a staple as before, and the hum as before")
	v._player.stop()
	v._click("walk", Vector3(0, 1, 23))
	t.check(not v._player.playing, "the first near enough: the hum first")
	var fall := linear_to_db(1.0 - 23.0 / TempView.HEAR_RANGE)
	t.check(absf(v._player.volume_db + fall - TempView.FIRST_AT_EAR) < 0.1, "and never so far under it at the ear (%.1f dB)" % (v._player.volume_db + fall))
	t.eq(TempView.first_db(-10.0, 12.0), -10.0, "one that is loud enough is not lifted")
	var at_staple := 0.0
	var deepest := 0.0
	var since := -1
	for k in 180:
		v._process(1.0 / 60.0)
		if v._player.playing and since < 0:
			since = k
			at_staple = v._room.amp.volume_db
		deepest = minf(deepest, v._room.amp.volume_db)
	t.check(since >= 0 and since <= 9 and at_staple <= -5.5, "the staple %d frames later, the hum %.1f dB back" % [since, at_staple])
	t.check(deepest >= -6.01 and is_zero_approx(v._room.amp.volume_db), "a few dB, and all of it back in three seconds")
	v._player.stop()
	# Behind a wall, as on the Annex: the first is not dulled (the wall's filter takes the staple's own band), the next is.
	var plan: Object = Session.plan_for(Run.day_seed("21", 0), 3, Places.FULL, true)
	var ear := Vector3.INF
	var at := Vector3.INF
	for i in 400:
		var a := Vector3(4.0 + (i % 20) * 3.0, 1.6, 4.0 + (i / 20) * 2.0)
		var b := a + Vector3(16.0, -0.6, 16.0)
		if not Sight.has_line_of_sight(plan, Sight.Point3.make(a.x, a.y, a.z, 0), Sight.Point3.make(b.x, b.y, b.z, 0)):
			ear = a
			at = b
			break
	t.check(ear.is_finite(), "a wall between two spots 23 m apart")
	v._plan = plan
	cam.position = ear
	v._staple_heard = false
	v._click("walk", at)
	var first := [v.clicks[-1]["muffled"], v._player.attenuation_filter_cutoff_hz]
	for k in 200:
		v._process(1.0 / 60.0)
	v._click("walk", at)
	t.eq([first, [v.clicks[-1]["muffled"], v._player.attenuation_filter_cutoff_hz]], [[true, 20500.0], [true, 1300.0]], "a wall dulls the next one, not the first")
	v._plan = null
	cam.position = Vector3.ZERO
	v._player.stop()
	v._click("walk", Vector3(0, 1, 23))
	t.check(v._player.playing, "the next one sounds at once")
	t.check(absf(v._player.volume_db - (linear_to_db(pow(1.0 - 23.0 / TempView.HEAR_RANGE, 2.0)) + Sfx.BASE_DB + TempView.CLICK_REC_DB)) < 0.1, "at the level it always had")
	v._process(0.2)
	t.check(is_zero_approx(v._room.amp.volume_db), "and the hum is left alone")
	t.eq(AudioServer.get_bus_volume_db(bus), level, "the bus's own level is client/sfx.gd's")
	v.free()
	t.eq(AudioServer.get_bus_effect_count(bus), stages, "nothing left on the bus")
	cam.free()

func test_the_page_at_the_lens_keeps_its_ink_and_edges(t: T) -> void:
	for ms in range(0, 960, 40):
		var d := CaughtScene._timeline("temp", float(ms))
		var gap := (d["light_at"] as Vector3).distance_to(Vector3(d["x"], d["y"], -float(d["dist"])))
		var on_page := float(d["light"]) * pow(gap, -CaughtScene.LIGHT_FALL)
		t.check(on_page > 0.3 and on_page < 0.8, "%d ms, %.2f m off: the paper is lit, not burnt out (%.2f)" % [ms, float(d["dist"]), on_page])
		if ms >= 200:
			t.check(float(d["flash"]) <= 0.15, "%d ms: no flash washes over the ink" % ms)
	var page := TempView.photocopy(TempView.blank_face(), "edges")
	var run := CaughtScene.ink_run(page, 1.0)
	var w := run.get_width()
	var h := run.get_height()
	for at: Vector2i in [Vector2i(0, h / 2), Vector2i(w - 1, h / 2), Vector2i(w / 2, 0), Vector2i(w / 2, h - 1)]:
		t.check(run.get_pixelv(at).get_luminance() < 0.55, "the page's edge at %s is dark (%.2f)" % [at, run.get_pixelv(at).get_luminance()])
	t.check(run.get_pixel(6, 8).get_luminance() > 0.6, "its paper is not (%.2f)" % run.get_pixel(6, 8).get_luminance())

# 5. The Reactor's crawl in the dark: the emergency lamp's light in a narrow line on one sleeve and hand.

const StationTests = preload("res://tests/test_station_view.gd")
const Station = preload("res://sim/station.gd")

func test_the_crawl_shines_on_one_arm_and_the_room_stays_dark(t: T) -> void:
	var level := StationTests._level(Station.generate_station("rn2-crew", 7))
	var view := StationTests._view(level)
	var crew: Node3D = view.get("crew")
	view.call(&"follow", null, null)
	t.check((crew.em_lamps as Array).size() > 0, "the emergency lamps are known (%d)" % (crew.em_lamps as Array).size())
	var poses := [[10, 0, 10, 0.3, 0, "still", 0.0], [11, 0, 10, 0.3, 0, "zombie_crawl", 1.0], [12, 0, 10, 0.3, 0, "zombie_run", 0.2], [13, 0, 10, 0.3, 0, "stand", 0.4]]
	var shine := func() -> Array: return (crew._glints as Array).map(func(m: ShaderMaterial) -> float: return float(m.get_shader_parameter("strength")))
	crew._cue_at = 0.0
	crew.call(&"show_blocks", null, {"crew": poses}, 1.0)
	t.eq(shine.call(), [0.0, 0.0, 0.0, 0.0], "with the power on: nothing")
	var lights_before := level.find_children("*", "Light3D", true, false).size()
	crew.power = 1
	crew.call(&"show_blocks", null, {"crew": poses}, 1.0)
	t.eq(shine.call(), [0.0, CrewFour.GLINT, 0.0, 0.0], "in the cut, the one that crawls and no other")
	t.eq(level.find_children("*", "Light3D", true, false).size(), lights_before, "it is no light: the room is as dark")
	var m: ShaderMaterial = crew._glints[1]
	var v: Node3D = crew.figures[1]
	var was := Vector3.INF
	var moved := 0.0
	for k in 10:
		poses[1][6] = 0.5 * k
		crew.call(&"show_blocks", null, {"crew": poses}, 1.0)
		var a: Vector3 = m.get_shader_parameter("elbow")
		var b: Vector3 = m.get_shader_parameter("wrist")
		var tips: Vector3 = m.get_shader_parameter("tips")
		t.check((tips - b).angle_to(b - a) < 1.8 and absf(tips.distance_to(b) - 0.16) < 0.01, "and on along the hand")
		var hand: Vector3 = v.skel.global_transform * v.skel.get_bone_global_pose(v.skel.find_bone("RightHand")).origin
		var left: Vector3 = v.skel.global_transform * v.skel.get_bone_global_pose(v.skel.find_bone("LeftHand")).origin
		var on := func(p: Vector3) -> float: return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p)
		t.check(float(on.call(hand)) < 0.02 and a.distance_to(b) > 0.15 and a.distance_to(b) < 0.5, "from the elbow to the wrist (%.2f m)" % a.distance_to(b))
		t.check(float(on.call(left)) > 0.1, "not the other hand (%.2f m off)" % float(on.call(left)))
		moved += hand.distance_to(was) if was != Vector3.INF else 0.0
		was = hand
	t.check(moved > 0.5, "and it goes with the arm (%.2f m)" % moved)
	t.check(m.get_shader_parameter("lamp") in crew.em_lamps, "by a lamp that is lit")
	var worn := 0
	for mname: String in v._mats:
		worn += int((v._mats[mname] as ShaderMaterial).next_pass == m)
	t.check(worn > 0 and (v._mats["face_screen"] as ShaderMaterial).next_pass == null, "on its clothes and hands (%d), not its face" % worn)
	level.free()

# 9. PO1: what a catch leaves to be read comes after its picture: in the Arboretum how many more times a friend can get you
#    up, with the downed view; on the Hanging Ward, alone, the end of the run, once the static over the hand is gone.

const Hearing = preload("res://sim/hearing.gd")

## The real game alone or with `friends`, on floor `key`, its clock by the frame.
static func _on_floor(key: String, friends: int) -> Node:
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	if friends > 0:
		game._test_port = 1
		game._solo_bots = friends
	Frames._frames(game, 20)
	game._open_playtest()
	game.start.press(key)
	for i in 60:
		Frames._frames(game, 30)
		if str(game.snap.get("phase", "")) in ["unloading", "away"]:
			break
	game._film_ms0 = game._ticks()
	game._film_t = game._now()
	game._film_from = game._film_t
	game._film_fps = 60.0
	game._welcome_armed = false
	return game

func test_the_downed_note_waits_for_the_downed_view(t: T) -> void:
	_downed_note(t, 1)

## EV1: alone, "NOBODY IS LEFT TO HELP YOU UP" stands without "DOWN. 1 MORE." beside it.
func test_alone_no_note_of_how_often_friends_can_help(t: T) -> void:
	_downed_note(t, 0)

func _downed_note(t: T, friends: int) -> void:
	var original := Session.deck
	var game := _on_floor("5", friends)
	var host: Object = game.link.rc.host
	if not t.check(host.state.garden != null, "the Arboretum is on screen"):
		game.free()
		Session.deck = original
		return
	for i in 1500:   # out of the lift, which has left
		if not bool((game.snap.get("me", {}) as Dictionary).get("aboard", true)):
			break
		var car: Dictionary = game.link.plan_dict["car"]
		var out := Move.Body.make(float(car["doorX"]) - float(car["inX"]) * 4.0, float(car["doorZ"]) - float(car["inZ"]) * 4.0, 0, 0.0)
		game.link.body = out
		game.link.rc.place(out)
		Frames._frames(game, 1)
	if friends > 0:   # by the lift, still and out of his reach: caught as well, nobody would be left to help, and no note
		var lift: Dictionary = game.link.plan_dict["car"]
		game.link.rc.test_standin(Move.Body.make(float(lift["doorX"]) - float(lift["inX"]) * 0.8, float(lift["doorZ"]) - float(lift["inZ"]) * 0.8, 0, 0.0), 0.0, false)
	host.state.garden.keeper.body = Move.Body.make(game.link.body.x + 1.2, game.link.body.z, 0, 0.0)
	game._send_emote("button")   # within his reach
	Frames._frames(game, 1)
	game._note_until = 0   # the horn's own word
	var early := {}
	var picture := 0
	var first := ""
	var ring := false
	for i in 900:
		Frames._frames(game, 1)
		var over: bool = game._noise_on() or bool(game.caught_scene.call(&"playing", game._ticks())) or game.hud.black
		if over:
			picture += 1
			if game.hud.note != "":
				early[game.hud.note] = int(early.get(game.hud.note, 0)) + 1
		elif game.hud.down_head != "":
			ring = true
			first = game.hud.note
			break
	t.check(picture >= 40, "the catch has the picture (%d frames)" % picture)
	t.eq(early, {}, "with no note over it")
	if friends > 0:
		var up := true
		for p: Variant in host.state.players:
			up = up and (str(p.id) == str(game.link.my_id()) or str(p.status) == "ok")
		t.check(up, "the friend is still on their feet")
		t.check(ring and first.begins_with("DOWN. "), "the note comes with the downed view: \"%s\"" % first)
	else:
		t.check(ring and game.hud.down_line == "NOBODY IS LEFT TO HELP YOU UP" and first == "", "alone: \"%s\", and no note: \"%s\"" % [game.hud.down_line, first])
	Frames._frames(game, 300)
	t.eq(game.hud.note, first if game.hud.down_head != "" else "", "and stays to be read")
	game.free()
	Session.deck = original

func test_on_the_ward_the_end_is_said_after_the_static(t: T) -> void:
	var original := Session.deck
	var game := _on_floor("6", 0)
	var host: Object = game.link.rc.host
	var w: Variant = host._ward_review
	if not t.check(w != null and game._ward_floor != null, "the Hanging Ward is on screen"):
		game.free()
		Session.deck = original
		return
	var path: Array = w.layout.bridges[0].path
	var mid: Variant = path[path.size() / 2]
	var at := mid as Vector3 if mid is Vector3 else Vector3(float(mid[0]), float(mid[1]), float(mid[2]))
	var here := Move.Body.make(at.x, at.z, 0, at.y)
	game.link.body = here
	game.link.rc.place(here)
	Frames._frames(game, 30)
	var a: Node = game.announcer
	a._cut()
	a.queue.clear()
	w.roam.near = false
	w.roam.trip = &""
	w.roam.chase_id = game.link.my_id()
	w.roam.reach_at = 0.0
	w.encounter = &"rearing"
	var caught := -1
	var said := -1
	var gone := -1
	var over := 0
	for i in 600:
		Frames._frames(game, 1)
		if caught < 0 and game.caught_at >= 0:
			caught = i
		if caught < 0:
			continue
		var static_on: bool = game._noise_on() and not game.wipe_on
		if not static_on and gone < 0:
			gone = i
		if str(a.current.get("moment", "")) == "wipe" and said < 0:
			said = i
		over += int(static_on and (a.speaking() or game.hud.subtitle != ""))
	t.check(caught >= 0 and gone > caught + 30, "he takes the player, and the static has the picture for %d frames" % (gone - caught))
	t.eq(over, 0, "without a word or a caption over it")
	t.check(said >= gone and said - gone <= 20, "the end is said %d frames after it" % (said - gone))
	game.free()
	Session.deck = original
