# WC1 on screen (client/ward/web_view.gd, client/ward/view.gd, client/ward/floor.gd):
#   1. the caught player's sequence runs on the host's times: the grab holds the camera where it was, the pull draws it
#      out along the arm and rolls it upside down in grey, then the main scene's watch view is asked for (DV1's
#      watch_crewmate) after defer_watching, and stop_watching when cut free, in that order; without those hooks the
#      screen holds the grey, upside-down view at the hang point; cut free, the grey peels away;
#   2. the HUD's words for the called lift (every floor's where true; no clock);
#   3. (AV7V) in the real game: the watch view comes when it should, and never over a player tearing free;
#   4. the cocoon is a solid wrapped shape hanging about two metres under its tie, not a flat picture.
extends RefCounted

const T = preload("res://tests/t.gd")
const WebView = preload("res://client/ward/web_view.gd")
const WardView = preload("res://client/ward/view.gd")
const WardFloor = preload("res://client/ward/floor.gd")

class Stub extends RefCounted:
	var calls: Array[String] = []
	func defer_watching() -> void:
		calls.append("defer_watching")
	func watch_crewmate() -> void:
		calls.append("watch_crewmate")
	func stop_watching() -> void:
		calls.append("stop_watching")

func _run(w: WebView, row: Variant, from: float, to: float, eye: Transform3D, limb: Array, hang: Vector3) -> void:
	var t := from
	while t <= to + 1e-9:
		w.update(row, t, eye, limb, hang)
		t += 0.05

func test_sequence_calls_the_watch_view_in_order(t: T) -> void:
	var w := WebView.new()
	var stub := Stub.new()
	w.scene = stub
	var eye := Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	var limb := [[5.0, 2.0, 0.0], [2.0, 1.4, 0.0], [0.0, 1.4, 0.0]]
	var row := {"point": 0, "caughtAt": 10.0, "hangAt": 12.0}
	_run(w, row, 10.0, 10.2, eye, limb, Vector3(3, 0, 3))
	t.eq(w.phase, "grab", "the grab first")
	t.check(w.camera() is Transform3D and (w.camera() as Transform3D).origin.distance_to(eye.origin) < 1e-6, "the camera holds where the player looked")
	t.check(w.grab_point().y < eye.origin.y, "the hand closes under the camera")
	_run(w, row, 10.25, 11.2, eye, limb, Vector3(3, 0, 3))
	t.eq(w.phase, "pull", "then the pull")
	var mid: Transform3D = w.camera()
	t.check(mid.origin.x > 0.3, "drawn out along the arm (x %.2f)" % mid.origin.x)
	t.check(w.grey > 0.4 and w.web > 0.4, "going grey, the web closing")
	_run(w, row, 11.25, 12.5, eye, limb, Vector3(3, 0, 3))
	t.eq(w.phase, "held", "then held")
	t.check(w.camera() == null, "the watch view has the camera")
	t.check(absf(w.roll - PI) < 1e-6 and w.grey == 1.0, "upside down and grey")
	_run(w, null, 30.0, 31.0, eye, limb, Vector3(3, 0, 3))
	t.eq(stub.calls, ["defer_watching", "watch_crewmate", "stop_watching"] as Array[String], "the hooks, in order")
	t.check(w.grey < 1e-6 and w.web < 1e-6 and w.phase == "", "cut free: the grey has peeled away")
	t.check(w.camera() == null, "the player's own camera again")
	w.free()

func test_without_the_watch_view_the_screen_holds_upside_down(t: T) -> void:
	var w := WebView.new()
	var eye := Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	var row := {"point": 0, "caughtAt": 0.0, "hangAt": 2.0}
	_run(w, row, 0.0, 3.0, eye, [], Vector3(4, 0, 4))
	t.eq(w.phase, "held", "held")
	var cam: Variant = w.camera()
	t.check(cam is Transform3D and (cam as Transform3D).basis.y.y < 0.0, "upside down")
	t.check(cam is Transform3D and Vector2((cam as Transform3D).origin.x - 4.0, (cam as Transform3D).origin.z - 4.0).length() < 0.2, "at the hang point")
	t.eq(w.calls, ["defer_watching", "watch_crewmate"] as Array[String], "asked for the watch view; none here")
	w.free()

func test_called_lift_words(t: T) -> void:
	t.eq(WardView.called_line({"phase": "unloading"}, "unloading", {}, "a", "X"), "STEP OUT OF THE LIFT", "arrival")
	t.eq(WardView.called_line({"phase": "away"}, "away", {}, "a", "LAMPKEEPER'S COTTAGE"), "THE LIFT'S CALL BUTTON IS IN THE LAMPKEEPER'S COTTAGE", "away: where to call it")
	t.eq(WardView.called_line({"phase": "coming", "floorsAway": 3}, "away", {}, "a", ""), "LIFT COMING: 3 FLOORS AWAY", "coming")
	t.eq(WardView.called_line({"phase": "boarding", "bellLeft": 12.2}, "boarding", {}, "a", ""), "DOORS CLOSE IN 13   LEFT: BANK   RIGHT: DOWN", "boarding")
	t.eq(WardView.called_line({"phase": "riding"}, "departed", {"boarded": ["a"]}, "a", ""), "ABOARD", "aboard")
	var called := {"phase": "away", "extras": {"called": true}, "lift": {"phase": "away"}, "collectionAt": 600.0}
	t.check(not WardFloor.lift_line(called, 0.0, "a").contains("RETURNS"), "no clock when called: %s" % WardFloor.lift_line(called, 0.0, "a"))
	t.eq(WardFloor.lift_line({"phase": "away", "collectionAt": 600.0}, 0.0, "a"), "LIFT RETURNS IN 10:00", "the clock as before without the call")
	# POL4: the possessive house names keep their apostrophe (the old expectation held the typo).
	t.eq(WardView.house_words("lampkeepers_cottage"), "LAMPKEEPER'S COTTAGE", "a house's name")

func test_cocoon_is_a_solid_shape(t: T) -> void:
	var c := WardView.make_cocoon({})
	var wrap := c.get_node("Wrap") as MeshInstance3D
	t.check(wrap != null and wrap.mesh != null, "a wrapped mesh")
	var box := wrap.mesh.get_aabb()
	t.check(absf(box.size.y - 2.05) < 0.05 and box.end.y <= 0.01, "hangs about 2.05 m under its tie (%s)" % str(box))
	t.check(box.size.x > 0.4 and box.size.z > 0.4, "round: a body's width, not a flat card (%s)" % str(box))
	t.check(c.get_child_count() > 5, "wound with strands")
	c.free()

# --- AV7V: held on the Ward, through the real game (its keys, its host, a crewmate played by the game) ---------------

const GameScene = preload("res://main.tscn")
const Frames = preload("res://tests/test_main_frames.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const HostRules = preload("res://net/host_rules.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Grab = preload("res://tests/test_rigger_grab.gd")

var _deck: Variant = null

func _on_the_ward(t: T, bots := 1) -> Node:
	_deck = Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	Frames._frames(game, 20)
	game._test_port = 1
	game._solo_bots = bots
	game._open_playtest()
	game.start.press(str(HostRules.WARD_DEPTH))
	for i in 60:
		Frames._frames(game, 10)
		if game._ward_floor != null and str(_ward(game).phase) == "away":
			break
	t.check(game._ward_floor != null and (game.snap.get("others", []) as Array).size() == bots, "on the Ward with %d crewmates" % bots)
	return game

func _ward(game: Node) -> Variant:
	return game.link.rc.host._ward_review

func _done(game: Node) -> void:
	game.free()
	Session.deck = _deck

## A fall into the depths, as the host takes one from this player's own walking (net/host.gd fall_pending).
func _fall(game: Node) -> void:
	var feet := Vector3(game.link.body.x, game.link.body.y, game.link.body.z)
	game.link.rc.host._players[LocalRoom.ME].fall_pending = [feet, Vector3(999.0, 0.5, 999.0)]

## The crewmate on their feet (`ok`), down, or out (`caught`), by the host.
func _friend(game: Node, status: StringName) -> void:
	var host: Object = game.link.rc.host
	var s: Run.RunState = host.state.copy()
	var players: Array[Run.RunPlayer] = []
	for q in s.players:
		players.append(q)
	for k in players.size():
		if players[k].id == LocalRoom.ME:
			continue
		if status == &"down":
			var ev: Array[Dictionary] = []
			Run._go_down(s, players, k, s.t, &"fall", ev)
		else:
			var up := players[k].copy()
			up.status = status
			players[k] = up
			var left := s.down.duplicate()
			left.erase(up.id)
			s.down = left
	s.players = players
	host.state = s

## Frames until `until` holds or `seconds` of the game's own clock have gone: the seconds it took, or -1.0. `each` runs
## after every frame.
func _until(game: Node, seconds: float, until: Callable, each := func() -> void: pass) -> float:
	var from: float = game._now()
	while game._now() - from < seconds:
		Frames._frames(game, 1)
		each.call()
		if until.call():
			return game._now() - from
	return -1.0

func _press_e(game: Node) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_E
		e.physical_keycode = KEY_E
		e.pressed = down
		game._input(e)

## In the web with a crewmate up: the hand's scene, then the crewmate's eyes. With nobody left to cut them down they tear
## free by themselves (E), and that is all the screen shows: their own view, the key and the seconds, never a watch view,
## however long since the catch. Torn free, their own view is back.
## Break: `and not tearing` out of client/main.gd _update_watch.
func test_tearing_free_is_never_taken_away_by_the_watch_view(t: T) -> void:
	var game := _on_the_ward(t)
	_fall(game)
	t.check(_until(game, 4.0, func() -> bool: return game.crew_watch.watching) > 1.0, "held, a crewmate up: after the hand's scene, a watch view")
	t.check(game.crew_watch.watch_id != "" and str(game.hud.prompt).ends_with("EYES"), "through the crewmate's eyes (%s)" % game.hud.prompt)
	_friend(game, &"down")
	t.check(_until(game, 2.0, func() -> bool: return game._ward_floor.struggle_of(LocalRoom.ME, 0.0) != null) >= 0.0, "nobody left to help: the struggle")
	var seen := [0, 0, 0]
	_until(game, 2.5, func() -> bool: return false, func() -> void:
		seen[0] += 1
		if game.crew_watch.watching or game.cam_feed.on_cam:
			seen[1] += 1
		if not str(game.hud.prompt).contains("TEAR FREE"):
			seen[2] += 1)
	t.check(seen[0] > 60 and seen[1] == 0 and seen[2] == 0, "for 2.5 s of it, long past the watch's delay, their own view and its line (%d frames, %d watching, %d without the line)" % seen)
	t.check(game.cam.position.distance_to(Vector3(game.link.body.x, game.cam.position.y, game.link.body.z)) < 0.3, "the camera where they hang")
	var free := _until(game, 4.0, func() -> bool: return not _ward(game).webbed.has(LocalRoom.ME), func() -> void: _press_e(game))
	t.check(free >= 0.0, "E tears them free")
	Frames._frames(game, 30)
	t.check(not game.crew_watch.watching and str((game.snap.get("me", {}) as Dictionary).get("status")) == "ok", "free: their own view")
	_done(game)

## Caught with no web (`ward_web=0`): the watch view after WATCH_DELAY seconds, not after two thousand of them.
## Break: `* 1000.0` back behind WATCH_DELAY in client/main.gd _update_watch.
func test_caught_without_a_web_the_watch_view_comes_after_its_delay(t: T) -> void:
	var game := _on_the_ward(t)
	_ward(game).caught.append(LocalRoom.ME)
	var took := _until(game, 5.0, func() -> bool: return game.crew_watch.watching)
	t.check(took > WardFloor.View.WATCH_DELAY - 0.1 and took < WardFloor.View.WATCH_DELAY + 1.0, "the watch view after two seconds (%.2f)" % took)
	t.check(game.hud.prompt == game.crew_watch.caption and game.crew_watch.caption != "", "with its caption (%s)" % game.hud.prompt)
	_ward(game).caught.erase(LocalRoom.ME)
	t.check(_until(game, 2.0, func() -> bool: return not game.crew_watch.watching) >= 0.0, "let go: their own view")
	_done(game)

# --- WC2: his own catch, on the caught player's screen ---------------------------------------------------------------

## The Rigger's hand closes on this player where they stand, out of doors: the last moment of his reach (sim/ward/roam.gd).
func _rigger_takes(game: Node) -> void:
	var host: Object = game.link.rc.host
	var st: Run.RunState = host.state.copy()
	st.phase = &"away"
	host.state = st
	# The middle of the first walkway: out of doors.
	var at := Vector3.ZERO
	for bridge: Dictionary in _ward(game).layout.bridges:
		at = Grab._along(bridge.path, Grab._length(bridge.path) * 0.5)
		if str(bridge.kind) != "winch" and _ward(game).roam.house_holding(at) < 0:
			break
	var body: Move.Body = Move.Body.make(at.x, at.z, 0, at.y)
	host.place_player(LocalRoom.ME, body)
	game.link.body = body
	Frames._frames(game, 30)
	_ward(game).encounter = &"rearing"
	var r: Variant = _ward(game).roam
	r.near = false
	r.chase_id = LocalRoom.ME
	r.reach_at = 0.0

## The pictures of a catch from its first frame on, for `ms`: what covered it, the scene's parts and how far the view went.
func _watch_catch(game: Node, ms: int) -> Dictionary:
	var o := {"frames": 0, "covered": 0, "worded": 0, "back": 0, "bundle": 0, "phases": [], "far": 0.0, "left": 0, "grab": 0, "hand": 0, "said": ""}
	var from: Vector3 = game.cam.global_position
	for i in 900:
		Frames._frames(game, 1)
		if game.caught_at < 0:
			continue
		if game._ticks() - game.caught_at >= ms:
			break
		o.frames += 1
		if game.hud.black or float(game.tape_mat.get_shader_parameter("snow")) > 0.0:
			o.covered += 1
		if game._ward_floor == null:
			o.left += 1
			continue
		var web: Object = game._ward_floor.web_view
		if not o.phases.has(web.phase):
			o.phases.append(web.phase)
		if str(game.snap.get("phase")) == "riding" and str(game.hud.prompt) != "":
			o.said = str(game.hud.prompt)
		if web.phase in ["grab", "pull"] and str(game.hud.prompt) != "":
			o.worded += 1
		var view: Object = game._ward_floor.view
		if view.carried != null and view.carried.visible:
			o.bundle += 1
		if web.phase == "grab":
			o.grab += 1
			if view.hand.visible:
				o.hand += 1
		var gone: float = game.cam.global_position.distance_to(from)
		if gone < o.far - 0.05:
			o.back += 1
		o.far = maxf(o.far, gone)
	return o

func _check_catch(t: T, o: Dictionary, who: String) -> void:
	t.check(o.frames > 60 and o.covered == 0, "%s: no black and no static over it (%s)" % [who, o])
	# Every frame drawn of the grab, not a number of them: it lasts 0.35 s of real time, and a busy PC draws only a few.
	t.check(o.phases.slice(0, 2) == ["grab", "pull"] and o.hand > 0 and o.hand >= o.grab - 1, "%s: his hand first, then the pull (%d of %d frames)" % [who, o.hand, o.grab])
	t.check(o.far > 2.0 and o.back == 0, "%s: drawn away along his arm, and never back to where they stood" % who)
	t.check(o.worded == 0 and o.bundle == 0, "%s: no words and no wrapped bundle before their eyes" % who)

## Breaks: `not _ward_scene_on(now)` out of `noise` in client/main.gd; `limb = _limb` out of client/ward/web_view.gd;
## `wid != id` out of client/ward/view.gd _show_web.
func test_his_catch_shows_the_hand_and_the_pull(t: T) -> void:
	var game := _on_the_ward(t)
	_rigger_takes(game)
	_check_catch(t, _watch_catch(game, 1800), "with a crewmate up")
	t.check(_until(game, 3.0, func() -> bool: return game.crew_watch.watching) >= 0.0, "then the crewmate's eyes")
	_done(game)

## Alone, and as the last of a crew whose other is out. No line says that a crewmate can still come: there is none.
## Breaks: `not _ward_held_on(...)` out of client/main.gd's early leaving of the Ward; `_ward_floor.prompt_line = ""` out
## of `if held_on:` there.
func test_the_last_one_standing_sees_it_too(t: T) -> void:
	_last_one(t, 0, "alone")

func test_the_last_of_a_crew_sees_it_too(t: T) -> void:
	_last_one(t, 1, "the last of two")

func _last_one(t: T, bots: int, who: String) -> void:
	var game := _on_the_ward(t, bots)
	if bots > 0:
		_friend(game, &"caught")
		Frames._frames(game, 3)
	_rigger_takes(game)
	var o := _watch_catch(game, 1750)
	_check_catch(t, o, who)
	var rest := _watch_catch(game, 2100)
	t.eq(o.said + rest.said, "", "%s: nothing is promised, to the scene's last frame" % who)
	t.check(_until(game, 2.0, func() -> bool: return game._ward_floor == null) >= 0.0, "then the Ward is gone")
	t.check(str(game.snap.get("phase")) == "riding", "and the run ends as it did (%s)" % game.snap.get("phase"))
	_done(game)

## A fall is no catch of his: the static as before. Whoever rides up is not kept on the Ward.
func test_a_fall_and_a_ride_are_as_before(t: T) -> void:
	var game := _on_the_ward(t)
	_fall(game)
	t.check(_until(game, 1.0, func() -> bool: return game.caught_at >= 0) >= 0.0 and not game._ward_catch, "a fall")
	Frames._frames(game, 80)
	t.check(not game._ward_scene_on(game._ticks()), "the scene does not take the picture")
	t.check(not game.ward_scene_held(false, -1, -1, 5000) and game.ward_scene_held(true, 1000, -1, 2800) and not game.ward_scene_held(true, 1000, -1, 2850), "held for his own catch only, 1.85 s")
	_done(game)

## Out of doors his hand is on them before the scene begins: it stays, and does not come up from below a second time.
## Break: `came = null` for `came = view.hand.global_transform` in client/ward/floor.gd is seen only in a real chase; here
## `if came is Transform3D:` made false in client/ward/web_view.gd hand().
func test_a_hand_already_on_them_stays(t: T) -> void:
	var w: Node = WebView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(w)
	var eye := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))
	var row := {"point": 0, "caughtAt": 10.0, "hangAt": 11.85}
	w.update(row, 10.0, eye, [], Vector3.INF)
	t.check(eye.origin.y - w.hand().origin.y > 0.4, "from below, when it was nowhere yet (%s)" % w.hand().origin)
	w.came = Transform3D(Basis.IDENTITY, eye.origin + Vector3(0.0, -0.34, -0.42))
	var low := 0.0
	for i in 20:
		w.update(row, 10.0 + i * 0.0175, eye, [], Vector3.INF)
		low = maxf(low, eye.origin.y - w.hand().origin.y)
	t.check(low < 0.3 and w.shut() < 1.0 and w.shut() > 0.4, "never let go downwards (%.2f)" % low)
	w.free()
