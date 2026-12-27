# AV7A: the Groundskeeper is heard before he is seen, by a player who stands still and by one who runs.
#   1. Every step of a charge clinks, the first as he sets off (it used to wait for the garden's hush, at 8 m).
#   2. On ten seeds, a player running at him through the brush and one standing where the noise was: the first clink comes
#      with his first step, at least HEARD s before the hit, and he is drawn only after it (or after the garden has fallen
#      to half its sound).
#   3. Walked up to while he stands: no badge, the garden goes quiet first, and only then is he drawn.
#   4. While he clinks, the player's own feet and brush go back a little, theirs alone, and come back after.
#   5. In the real game no line of the voice is said over a charge the player hears: one being said stops, with its
#      caption, and is said whole after it; one asked for meanwhile waits. For a charge far off nothing is held.
#   6. After any such hold (announcer.gd hold_all): the danger's own lines at once, the rest CALM_MS later; for a player
#      who is down by then what was broken off is dropped, and the rest waits until CALM_MS after the catch's scene.
# How loud each is over the player's own feet was measured on the recorded buses: MIX.md, "The Arboretum's warning".
extends RefCounted

const T = preload("res://tests/t.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Hearing = preload("res://sim/hearing.gd")
const Noises = preload("res://sim/noise.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const View = preload("res://client/arboretum_view.gd")
const RoomDip = preload("res://client/room_dip.gd")
const KeeperView = preload("res://client/groundskeeper_view.gd")

const GameScene = preload("res://main.tscn")
const Frames = preload("res://tests/test_main_frames.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Announcer = preload("res://client/announcer.gd")

const DT := 1.0 / 60.0
const HEARD := 0.55

## A litter cell for him and one for the player, `near` to `far` metres apart, the way between mostly through brush.
static func _places(plan: Floor.FloorPlan, g: Arboretum.Garden, seed_: int, near: float, far: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var litter: Array[Vector2i] = []
	for y in Arboretum.H:
		for x in Arboretum.W:
			if g.surface(x, y) == Noises.LITTER:
				litter.append(Vector2i(x, y))
	for _n in 4000:
		var a := litter[rng.randi() % litter.size()]
		var b := litter[rng.randi() % litter.size()]
		var d := Vector2(a - b).length() * 2.0
		if d < near or d > far:
			continue
		var way := Hearing.route(plan, Floor.Pos.make(0, b.x, b.y), Floor.Pos.make(0, a.x, a.y))
		var brush := way.filter(func(p: Floor.Pos) -> bool: return g.surface(p.x, p.y) == Noises.LITTER).size()
		if way.size() >= 2 and brush * 10 >= way.size() * 7:
			return [a, b, way]
	return []

## Plays one meeting through the rules and the real views. Times in seconds from the start; INF: it never came.
static func _meet(i: int, kind: String) -> Dictionary:
	var plan := Arboretum.generate_arboretum("av7a-%d" % i, 5)
	var g := Arboretum.garden_of(plan)
	var at := _places(plan, g, i, 13.0, 17.0)
	var root := (Engine.get_main_loop() as SceneTree).root
	var before := root.get_camera_3d()
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var view := View.new()
	view.set_process(false)
	view.g = g
	world.add_child(view)
	view._sounds()
	var keeper := KeeperView.new()
	world.add_child(keeper)
	view.keeper = keeper
	var k := Hearing.create(Move.Body.make((at[0].x + 0.5) * 2.0, (at[0].y + 0.5) * 2.0, 0, 0.0))
	var me := Hearing.Person.make("p0", Move.Body.make((at[1].x + 0.5) * 2.0, (at[1].y + 0.5) * 2.0, 0, 0.0))
	var way: Array[Floor.Pos] = at[2]
	var leg := 1
	var out := {"coming": INF, "clink": INF, "half": INF, "shown": INF, "hit": INF, "clinks": 0, "standing_clinks": 0, "loudest_step": -INF}
	var speed: float = {"stand": 0.0, "run": 5.0, "creep": 1.4}[kind]
	var t := 0.0
	while t < 14.0 and out.hit == INF:
		t += DT
		me.emote = kind == "stand" and out.coming == INF and k.mode == &"listening"
		me.gait = &"sprint" if kind == "run" else &"creep"
		if speed > 0.0:
			var to := Vector2(k.body.x, k.body.z)
			if leg < way.size() - 1:
				to = Vector2(way[leg].x + 0.5, way[leg].y + 0.5) * 2.0
			var d := to - Vector2(me.body.x, me.body.z)
			if d.length() < 0.4 and leg < way.size() - 1:
				leg += 1
			d = d.limit_length(speed * DT)
			me.body = Move.move_with_collision(plan, me.body, d.x, d.y, 0.3)
		var people: Array[Hearing.Person] = [me]
		var none: Array[Noises.Sound] = []
		var res := Hearing.step(plan, g, k, people, none, false, DT)
		k = res.state
		if k.mode == &"coming" and out.coming == INF:
			out.coming = t
		if not res.taken.is_empty():
			out.hit = t
		cam.global_position = Vector3(me.body.x, 1.6, me.body.z)
		var was := keeper._clink_next
		keeper._last_us = Time.get_ticks_usec() - int(DT * 1e6)
		keeper.show_pose({"x": k.body.x, "y": 0.0, "z": k.body.z, "yaw": k.yaw, "anim": String(k.anim), "animTime": k.anim_time}, true)
		if keeper._clink_next != was:
			out.clinks += 1
			out.clink = minf(out.clink, t)
			out.standing_clinks += int(out.coming == INF)
		view._listen(DT)
		if out.clink < INF and view._own.playing:
			out.loudest_step = maxf(out.loudest_step, view._own.volume_db - Sfx.BASE_DB - 4.0)
		if view._hush <= 0.5:
			out.half = minf(out.half, t)
		if keeper.visible:
			out.shown = minf(out.shown, t)
		if kind == "creep" and out.shown < INF:
			break
	world.free()
	if before != null and is_instance_valid(before):
		before.current = true
	return out

func test_he_is_heard_before_he_is_seen_running_and_standing(t: T) -> void:
	for kind: String in ["run", "stand"]:
		var least := INF
		var lead := INF
		for i in 10:
			var m := _meet(i, kind)
			t.check(m.hit < INF and m.coming < INF, "%s %d: he came and took the player (%s)" % [kind, i, m])
			t.check(m.clink - m.coming <= 2.0 * DT + 1e-6, "%s %d: his first step clinks (%.2f s after he set off)" % [kind, i, m.clink - m.coming])
			t.check(m.hit - m.clink >= HEARD, "%s %d: heard %.2f s before the hit" % [kind, i, m.hit - m.clink])
			t.check(m.shown - minf(m.clink, m.half) >= KeeperView.HUSH_LEAD - 0.02, "%s %d: drawn %.2f s after the first warning" % [kind, i, m.shown - minf(m.clink, m.half)])
			if kind == "run":
				t.check(m.loudest_step <= RoomDip.ROOM_DB + 0.01 and m.loudest_step > RoomDip.ROOM_DB - 1.0, "run %d: from the first clink on the runner's own steps are %.1f dB" % [i, m.loudest_step])
			t.check(m.clinks >= 3, "%s %d: %d clinks before the hit" % [kind, i, m.clinks])
			least = minf(least, m.hit - m.clink)
			lead = minf(lead, m.shown - minf(m.clink, m.half))
		t.note("%s: the first clink at least %.2f s before the hit, and %.2f s before he is drawn" % [kind, least, lead])

func test_walked_up_to_he_hangs_silent_and_the_garden_goes_quiet_first(t: T) -> void:
	for i in 4:
		var m := _meet(i, "creep")
		t.eq(m.standing_clinks, 0, "creep %d: standing, his badges hang silent" % i)
		if t.check(m.shown < INF, "creep %d: he is drawn at last" % i):
			t.check(m.shown - minf(m.clink, m.half) >= KeeperView.HUSH_LEAD - 0.02, "creep %d: the garden at half its sound first (%s)" % [i, m])

func test_only_the_players_own_steps_go_back_and_only_for_the_clinks(t: T) -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var before := root.get_camera_3d()
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var view := View.new()
	view.set_process(false)
	view.g = Arboretum.garden_of(Arboretum.generate_arboretum("av7a-0", 5))
	world.add_child(view)
	view._sounds()
	t.eq(view.own_dip(), 0.0, "with nobody about: as loud as ever")
	var keeper := KeeperView.new()
	world.add_child(keeper)
	view.keeper = keeper
	t.eq(view.own_dip(), 0.0, "while he stands silent: as loud as ever")
	keeper.global_position = Vector3(KeeperView.CLINK_NEAR + 3.0, 0.0, 0.0)
	keeper._clink()
	t.eq(view.own_dip(), 0.0, "for a clink too far off to be a warning: as loud as ever")
	keeper.global_position = Vector3(9.0, 0.0, 0.0)
	var buses: Array[float] = []
	for b in AudioServer.bus_count:
		buses.append(AudioServer.get_bus_volume_db(b))
	var badge: float = keeper._clinks[0].volume_db
	keeper._clink()
	t.check(absf(view.own_dip() - RoomDip.ROOM_DB) < 0.01, "with the clink itself they are back")
	for i in roundi((RoomDip.TIMES.y + RoomDip.TIMES.z) / DT) + 2:
		view._listen(DT)
	t.check(absf(view.own_dip()) < 0.001, "and up again after the last one")
	t.eq(keeper._clinks[0].volume_db, badge, "his badges are no louder")
	for b in AudioServer.bus_count:
		t.eq(AudioServer.get_bus_volume_db(b), buses[b], "%s: the bus is left alone" % AudioServer.get_bus_name(b))
	keeper._clink()
	keeper.reset()
	t.eq(view.own_dip(), 0.0, "a new floor starts without it")
	world.free()
	if before != null and is_instance_valid(before):
		before.current = true

## The real game on the Arboretum's floor, a line being said, and a noise at `heard_at` that he comes to.
func _over_a_line(t: T, near: bool) -> void:
	var said := "at the player" if near else "far off"
	var original := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	Frames._frames(game, 20)
	game._open_playtest()
	game.start.press("5")
	for i in 60:
		Frames._frames(game, 30)
		if str(game.snap.get("phase", "")) in ["unloading", "away"]:
			break
	var state: Variant = game.link.rc.host.state
	if not t.check(state.garden != null and game.orderly is KeeperView, "%s: the Arboretum, and its Groundskeeper" % said):
		game.free()
		Session.deck = original
		return
	var g := Arboretum.garden_of(state.plan)
	var at := _places(state.plan, g, 3, 11.0, 14.0)
	var k: Hearing.Keeper = state.garden.keeper
	k.body = Move.Body.make((at[0].x + 0.5) * 2.0, (at[0].y + 0.5) * 2.0, 0, 0.0)
	var here := Move.Body.make((at[1].x + 0.5) * 2.0, (at[1].y + 0.5) * 2.0, 0, 0.0)
	if not near:   # the player stands at the lift, further off than a clink is heard, and he goes the other way
		here = Move.Body.make(game.link.body.x, game.link.body.z, 0, 0.0)
	var lift := Move.Body.make(game.link.body.x, game.link.body.z, 0, 0.0)
	game.link.body = here
	game.link.rc.place(here)
	Frames._frames(game, 10)
	var a: Node = game.announcer
	game._welcome_armed = false   # the greeting is over
	a._cut()
	a.queue.clear()
	a._gap_until = 0
	a.request("ride", Announcer.EXPIRE_LONG_MS, "", "ride_3")
	for i in 60:
		Frames._frames(game, 2)
		if str(a.current.get("id", "")) == "ride_3":
			break
	t.eq(str(a.current.get("id", "")), "ride_3", "%s: a line is being said" % said)
	k = game.link.rc.host.state.garden.keeper   # the rules make a new one every tick
	var goal := here if near else Move.Body.make((at[1].x + 0.5) * 2.0, (at[1].y + 0.5) * 2.0, 0, 0.0)
	var none: Array[Dictionary] = []
	Hearing._tilt(k, Noises.Sound.make("", goal.x, goal.z, 0, 18.0, &"whistle"), none, null)
	var over := 0
	var held := 0
	var leaned := 0
	var before := false
	var asked := false
	for i in 900:
		Frames._frames(game, 1)
		var keeper: KeeperView = game.orderly
		if keeper._anim == "tilt" and not a.current.is_empty():
			before = true
		if keeper.charge and game.charge_heard():
			held += 1
			leaned += int(keeper._anim == "lean")
			if leaned == 60:   # a second into the lean the player is gone (alone, a snatch would end the run)
				game.link.body = lift
				game.link.rc.place(lift)
			if not asked:
				asked = true
				a.request("taken", Announcer.EXPIRE_LONG_MS)
			elif held > 2 and (a.speaking() or game.hud.subtitle != ""):   # the clink's own frame and the next may still have it
				over += 1
		elif held > 0 or (not near and game.link.rc.host.state.garden.keeper.mode == &"sweep"):
			break
	t.check(before, "%s: it goes on while he only tilts his head" % said)
	if near:
		t.check(leaned >= 60 and held > leaned + 60, "%s: held from his first clink into the lean (%d frames, %d of them the lean)" % [said, held, leaned])
		t.eq(over, 0, "%s: and not a word or caption over it" % said)
		var over_at: int = a._ms()
		var early := 0
		for i in 1500:
			Frames._frames(game, 1)
			if a._ms() - over_at < Announcer.CALM_MS - 100 and str(a.current.get("id", "")) == "ride_3":
				early += 1
			if i % 40 == 39 and str(a.current.get("id", "")) != "ride_3" and not a.current.is_empty():
				a.player.stop()
				a._on_finished()   # a recording's end does not reach a test that steps the frames itself
			if a.history.filter(func(h: Dictionary) -> bool: return h.id == "ride_3").size() == 2 and a.history.any(func(h: Dictionary) -> bool: return h.moment == "taken"):
				break
		t.eq(a.history.filter(func(h: Dictionary) -> bool: return h.id == "ride_3").size(), 2, "after it the line is said again from its start")
		t.check(a.history.any(func(h: Dictionary) -> bool: return h.moment == "taken"), "and the one that waited")
		t.eq(early, 0, "but not in the first %d ms" % Announcer.CALM_MS)
	else:
		t.eq(held, 0, "%s: nothing is held" % said)
		t.eq(a.history.filter(func(h: Dictionary) -> bool: return h.id == "ride_3").size(), 1, "%s: the line was not broken off" % said)
	game.free()
	Session.deck = original

func test_no_voice_over_a_charge_at_the_player(t: T) -> void:
	_over_a_line(t, true)

func test_the_voice_goes_on_for_a_charge_far_off(t: T) -> void:
	_over_a_line(t, false)

## The announcer alone, by a clock of its own: a ride line cut by a hold, with a hint, a caption and a dealt line waiting.
static func _held(ann_seed: String) -> Node:
	var a: Node = preload("res://tests/test_intercom.gd").new()._make(ann_seed)
	a.place = "arboretum"
	a.request("ride", Announcer.EXPIRE_LONG_MS, "", "ride_1")
	a.update()
	a.hold_all = true
	_run(a, 300)
	a.request("arrived", 2000)   # shorter than the wait: its life stands still
	return a

static func _run(a: Node, ms: int, seen: Array = []) -> void:
	for i in ms / 50:
		a.clock_ms += 50
		a.update()
		var now: String = a.shown()
		if now != "" and (seen.is_empty() or seen[-1] != now):
			seen.append(now)

static func _times(a: Node, moment: String) -> int:
	return a.history.filter(func(h: Dictionary) -> bool: return h.moment == moment).size()

func test_after_a_hold_only_the_dangers_own_lines_start_at_once(t: T) -> void:
	var a := _held("calm")
	a.request("taken", Announcer.EXPIRE_LONG_MS)
	_run(a, 2000)
	t.eq(_times(a, "taken"), 0, "nothing under the hold itself")
	a.hold_all = false
	_run(a, 300)
	t.eq(_times(a, "taken"), 1, "a danger's own line comes at once after it")
	a._cut()
	var seen: Array = []
	_run(a, Announcer.CALM_MS - 400, seen)
	t.eq(_times(a, "ride") + _times(a, "arrived"), 1, "no other line starts in the calm (the one is from before)")
	t.check(seen.is_empty(), "and no caption is drawn: %s" % [seen])
	_run(a, 25000)
	t.eq(_times(a, "ride"), 2, "then the line that was cut is said again")
	t.eq(_times(a, "arrived"), 1, "and the one that waited, not run out")
	a.free()

func test_what_was_cut_is_dropped_for_a_player_who_goes_down(t: T) -> void:
	for late: int in [0, 200]:   # the rules' word that the player is down may come a moment after the hold has ended
		var a := _held("down")
		a.friend_up = true
		a.hold_all = false
		a.catch_on = true
		a.me_down = late == 0
		_run(a, late)
		a.me_down = true
		a.on_events([{"type": "downed", "t": 3.0, "playerId": "ann", "by": "keeper"}], 1)
		_run(a, 300)
		t.eq(_times(a, "hint_down_you"), 1, "what the voice tells the downed comes at once (%d ms)" % late)
		a._cut()
		_run(a, 1000)
		a.catch_on = false
		var seen: Array = []
		_run(a, Announcer.CALM_MS - 200, seen)
		t.eq(_times(a, "arrived"), 0, "chatter waits until %d ms after the catch's scene" % Announcer.CALM_MS)
		t.check(seen.is_empty(), "its caption too: %s" % [seen])
		_run(a, 25000, seen)
		t.eq(_times(a, "arrived"), 1, "and is said then")
		t.eq(_times(a, "ride"), 1, "what was cut is not said again")
		t.check(not str(a.lines["ride_1"].plain) in seen, "nor shown")
		a.free()

func test_the_captions_with_no_voice_and_the_dealt_lines_wait_too(t: T) -> void:
	for down: bool in [false, true]:
		for kind: String in ["dealt", "caption"]:
			var a: Node = preload("res://tests/test_intercom.gd").new()._make("quiet-" + kind)
			var words := "Words with no recording."
			if kind == "dealt":
				a.deal_say(words)
			else:
				a.request("ride", 6000, words, "no_such_line")
			a.update()
			t.eq(a.shown(), words, "%s: drawn before" % kind)
			a.hold_all = true
			var seen: Array = []
			_run(a, 7000, seen)
			t.check(seen.is_empty(), "%s: gone under the hold: %s" % [kind, seen])
			a.hold_all = false
			a.me_down = down
			_run(a, Announcer.CALM_MS - 100, seen)
			t.check(seen.is_empty(), "%s: and in the calm after it: %s" % [kind, seen])
			_run(a, 3000, seen)
			t.eq(seen, [] if down else [words], "%s: %s" % [kind, "dropped for the downed" if down else "back whole after it"])
			a.free()
