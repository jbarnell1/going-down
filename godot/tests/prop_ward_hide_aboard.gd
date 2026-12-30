# WR8: on the Hanging Ward no line says F does something while the host works no key. Until the lift has left the crew (somebody
# still in it or in its doorway) the Ward takes no hide, no door and no winch; so nothing is offered then.
#   1. Two real screens and the real host, in every phase of the lift and every state of the player: the hide's line stands exactly
#      when F, asked of the host at that moment, gets them in; and once the friend is out the offer is there at once.
#   2. The whole game (client/main.gd) with a real second client in the lift: at a hide, a door and a winch the line under the
#      crosshair and F agree, before the lift has left and after it.
#   3. The whole game on every floor with hides: in a hide the way out is the only line, also for somebody new to the game and
#      beside a friend who is down, and F gets them out.
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const HideRace = preload("res://tests/prop_ward_hide_race.gd")
const Walls = preload("res://tests/prop_ward_hide_walls.gd")
const WardButton = preload("res://tests/test_ward_button.gd")
const HidesView = preload("res://client/ward/hides_view.gd")
const HideView = preload("res://client/hide_view.gd")
const FirstSteps = preload("res://client/first_steps.gd")
const Ward = preload("res://sim/ward/state.gd")
const Exchange = preload("res://sim/dangers/wrong_address.gd")
const Run = preload("res://sim/run.gd")
const Seek = preload("res://sim/seek.gd")
const Move = preload("res://sim/move.gd")
const HostRules = preload("res://net/host_rules.gd")
const Transport = preload("res://net/transport.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")

const GET_OUT := HideRace.GET_OUT
const STEP_OUT := "STEP OUT OF THE LIFT"

## A place (feet) at a hide with no door and no button near: [house, hide, feet].
static func _at_a_hide(w: Ward) -> Array:
	for house in range(1, w.houses.size()):
		for hide in w.houses[house].hides.size():
			for feet in Walls._about(w, house, hide, 0.2):
				if HidesView.near(w, feet, null) == [house, hide] and w._inner_door_near(feet)[0] < 0 and feet.distance_to(w.station) > 4.0:
					return [house, hide, feet]
	return []

static func _phase(rig: HideRace.Rig, phase: StringName) -> void:
	var s := rig.host.state.copy()
	s.phase = phase
	s.bell_left = 60.0
	s.timer = 60.0
	rig.host.state = s

static func _status(rig: HideRace.Rig, id: String, status: StringName) -> void:
	var s := rig.host.state.copy()
	for k in s.players.size():
		if s.players[k].id == id:
			s.players[k] = s.players[k].copy()
			s.players[k].status = status
	rig.host.state = s

## Whether the host, asked for ann's hide now by the press that comes over the wire, gets her in one; she is out of it again after.
static func _taken(rig: HideRace.Rig) -> bool:
	var w := rig.ward()
	w.hidden.clear()
	rig.host._players["ann"].hide_pending = true
	for k in 6:
		rig.frame()
		if w.hidden.has("ann"):
			w.hidden.clear()
			WalkNet._settle(rig, 0.4)
			return true
	WalkNet._settle(rig, 0.3)
	return false

static func _agree(t: T, rig: HideRace.Rig, what: String, want: bool) -> void:
	var line := rig.note("ann")
	var near := int(rig.snaps["ann"].nearHide)
	t.eq([line == HideView.HIDE_PROMPT, near >= 0], [want, want], "%s: the hide's line ('%s') and its F" % [what, line])
	t.eq(_taken(rig), want, "%s: what the host does with F" % what)

func test_the_line_and_the_host_agree(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		for i in (1 if t.quick else 4):
			var rig := HideRace.Rig.new("wr5-%d" % i, Transport.LinkConfig.make(0.04), false, ["ann", "bob"] as Array[String])
			rig.host.set_tuning({&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0}, rig.host.tune_rev + 1)
			WalkNet._settle(rig, 1.0)
			var w := rig.ward()
			var c := _at_a_hide(w)
			var door := w.lift_door()
			var what := "wr5-%d" % i
			# Somebody is still in it, then in its doorway: the lift waits, and so does the Ward.
			for friend: Array in [["in the lift", Vector3(0.0, 0.0, -1.6)], ["in its doorway", Vector3(0.0, 0.0, 0.0)]]:
				HideRace._put(rig, "bob", door + friend[1])
				HideRace._put(rig, "ann", c[2])
				WalkNet._settle(rig, 1.2)
				t.check(w.phase == &"unloading" and rig.host_body("ann").distance_to(c[2]) < 0.02, "%s: a friend %s, she is at the hide (%s)" % [what, friend[0], w.phase])
				_agree(t, rig, "%s, a friend %s" % [what, friend[0]], false)
				# Her own key: nothing goes out, and her feet are not held for an answer.
				var asked: int = rig.screens[0].link.client()._hides
				rig.keys = {"ann": [true, false]}
				rig.frame()
				WalkNet._settle(rig, 0.1)
				t.check(rig.screens[0].link.client()._hides == asked and rig.screens[0].link._hide_wait <= 0.0, "%s, a friend %s: F asks for nothing" % [what, friend[0]])
			# He steps out: the offer is there with the snapshot that says the lift has gone, and it is honest.
			HideRace._put(rig, "bob", door + Vector3(0.0, 0.0, 1.6))
			var frames := 0
			while w.phase != &"away" and frames < 60:
				rig.frame()
				frames += 1
			var late := 0
			while rig.note("ann") != HideView.HIDE_PROMPT and late < 60:
				rig.frame()
				late += 1
			t.check(w.phase == &"away" and late <= 8, "%s: out: offered %d frames after the lift went" % [what, late])
			rig.keys = {"ann": [true, false]}
			rig.frame()
			WalkNet._settle(rig, 0.4)
			t.check(w.hidden.keys() == ["ann"] and rig.note("ann") == GET_OUT, "%s: F: in it" % what)
			rig.keys = {"ann": [true, false]}
			rig.frame()
			WalkNet._settle(rig, 0.4)
			t.check(w.hidden.is_empty() and rig.note("ann") == HideView.HIDE_PROMPT, "%s: F: out, and offered again" % what)
			for phase: StringName in [&"away", &"coming", &"boarding"]:
				_phase(rig, phase)
				WalkNet._settle(rig, 0.3)
				t.eq(rig.host.state.phase, phase, "%s: the lift's phase" % what)
				_agree(t, rig, "%s, %s" % [what, phase], true)
			# A friend back in it for the way down: hers is still open to her.
			HideRace._put(rig, "bob", door + Vector3(0.0, 0.0, -1.6))
			WalkNet._settle(rig, 0.3)
			t.eq(rig.host.state.phase, &"boarding", "%s: boarding" % what)
			_agree(t, rig, "%s, boarding, a friend in the lift" % what, true)
			HideRace._put(rig, "bob", door + Vector3(0.0, 0.0, 1.6))
			_phase(rig, &"away")
			for status: StringName in [&"caught", &"out", &"leftBehind"]:
				_status(rig, "ann", status)
				WalkNet._settle(rig, 0.3)
				_agree(t, rig, "%s, %s" % [what, status], false)
			_status(rig, "ann", &"ok")
			WalkNet._settle(rig, 0.3)
			_agree(t, rig, "%s, on her feet again" % what, true)
			_phase(rig, &"riding")
			WalkNet._settle(rig, 0.2)
			t.check(rig.note("ann") != HideView.HIDE_PROMPT, "%s: the lift has gone for good: no line" % what)
			rig.close())

# ---------------------------------------------------------------------------------------------
# The whole game, a real second client beside it.

## The game on floor `depth`, the friend (net/local_crew_bot.gd, a client of its own) kept in the car.
static func _game(t: T, depth: int) -> WardButton.Game:
	var game := WardButton.GameScene.instantiate() as WardButton.Game
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	game.start.show_screen("playtest")
	game._solo_bots = 1
	game._test_port = 1   # (for the friend alone: no port is opened)
	game._select_playtest(str(depth))
	var lr := (game.link.rc if game.link != null else null) as LocalRoom
	if t.check(lr != null, "floor %d was picked (%s)" % [depth, game.start.error]):
		for k in 60:
			WardButton._frames(game, 0.2)
			if str(lr.host.state.phase) == "unloading" and (depth != HostRules.WARD_DEPTH or game._ward_floor != null):
				return game
	t.check(false, "floor %d: the lift arrived" % depth)
	game.free()
	return null

static func _friend(lr: LocalRoom, at: Vector3, level := 0) -> void:
	lr.test_standin(Move.Body.make(at.x, at.z, level, at.y), 0.0)

static func _stand(game: WardButton.Game, at: Vector3, look: Vector3) -> void:
	game._ward_test_command(PackedStringArray(["wardat", str(at.x), str(at.y), str(at.z)]))
	WardButton._frames(game, 0.3)
	WardButton._look(game, look)
	WardButton._frames(game, 0.2)

static func _tap(game: WardButton.Game) -> void:
	WardButton._f(game, true)
	WardButton._frames(game, 0.15)
	WardButton._f(game, false)
	WardButton._frames(game, 0.35)

## Where a winch is in reach and no door and no hide is: [feet, the winch], or [].
static func _at_a_winch(w: Ward) -> Array:
	for s: Dictionary in w.switches:
		var on: Vector3 = s.position
		for k in 48:
			var at := on + Vector3(0.3 + 0.3 * float(k / 16), 0.0, 0.0).rotated(Vector3.UP, TAU * float(k % 16) / 16.0)
			var y := w.footing.walking_height(Vector2(at.x, at.z), at.y, w.bridge_lowered)
			if not is_finite(y):
				continue
			at.y = y
			if at.distance_to(on) < 1.1 and w.walk_clear(at, at) and w._inner_door_near(at)[0] < 0 and w.hide_in_reach(at)[0] < 0:
				return [at, on]
	return []

func test_the_whole_game_with_a_friend_in_the_lift(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	var game := _game(t, HostRules.WARD_DEPTH)
	if game != null:
		var lr := game.link.rc as LocalRoom
		var w: Ward = lr.host._ward_review
		_friend(lr, w.lift_door() + Vector3(0.0, 0.0, -1.6))
		var by := WardButton._by_a_hide(w, w.station, Exchange.hub_of(Exchange.parts_of(lr.host.state.dangers.records)[0]))
		var winch := _at_a_winch(w)
		if t.check(not by.is_empty() and not winch.is_empty(), "a hide and a door, and a winch"):
			for gone: bool in [false, true]:
				if gone:
					_friend(lr, w.lift_door() + Vector3(0.0, 0.0, 1.8))
					WardButton._frames(game, 0.5)
				t.eq(str(lr.host.state.phase), "away" if gone else "unloading", "the lift")
				var at: Vector3 = by[0]
				for spot: String in ["hide", "door", "winch"]:
					if spot == "winch":
						_stand(game, winch[0], winch[1] + Vector3.UP)
					else:
						# (The look on the furniture, or straight away from it.)
						_stand(game, at, by[1] if spot == "hide" else at * 2.0 - Vector3(by[1].x, at.y - 1.65, by[1].z))
					var what := "%s, %s" % [spot, "the lift gone" if gone else "a friend in the lift"]
					var was := [w.hidden.size(), WardButton._doors(w), w.bridge_lowered]
					var line: String = game.hud.prompt
					var note: String = game.hud.seek_note
					_tap(game)
					var did := was != [w.hidden.size(), WardButton._doors(w), w.bridge_lowered]
					if not gone:
						t.eq([line, note, did], [STEP_OUT, "", false], "%s: no line but the lift's, and F does nothing" % what)
						continue
					t.check(did, "%s: F works it" % what)
					match spot:
						"hide":
							t.eq([line, note, w.hidden.size()], ["", HideView.HIDE_PROMPT, 1], "%s: its line, and in it" % what)
							_tap(game)
							t.eq(w.hidden.size(), 0, "%s: and out" % what)
						"door":
							t.check(line in ["F   CLOSE DOOR", "F   OPEN DOOR"], "%s: its line (%s)" % [what, line])
						"winch":
							t.check(line in ["F   RAISE BRIDGE", "F   LOWER BRIDGE"], "%s: its line (%s)" % [what, line])
		Input.action_release("use")
		game.free()
	Session.deck = deck

func test_in_a_hide_only_the_way_out(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	for depth: int in ([1] if t.quick else [1, 3, 4, 5, HostRules.WARD_DEPTH]):
		var game := _game(t, depth)
		if game == null:
			continue
		var lr := game.link.rc as LocalRoom
		var w: Ward = lr.host._ward_review
		var me: String = lr.host.state.players[0].id
		var at: Move.Body
		if w != null:
			_friend(lr, w.lift_door() + Vector3(0.0, 0.0, 1.8))
			var c := _at_a_hide(w)
			at = Move.Body.make(c[2].x, c[2].z, 0, c[2].y)
		else:
			at = Seek.hide_front_body(lr.host.state.plan, game.link.hides[game.link.hides.size() / 2])
			# (Whoever lives here sleeps through it.)
			var asleep := lr.host.state.orderly.copy()
			asleep.mode = &"dormant"
			asleep.dormant_left = 1000.0
			lr.host.replace_orderly(asleep)
		lr.host.place_player(me, at)
		WardButton._frames(game, 0.5)
		var what := "floor %d" % depth
		if w == null:
			t.eq(game.hud.prompt, FirstSteps.INSTRUMENT, "%s: new here, before the hide: the first lesson's line" % what)
		lr.host._players[me].hide_pending = true   # (a desk has no key to get in by)
		for k in 20:
			WardButton._frames(game, 0.1)
			if game._in_hide():
				break
		WardButton._frames(game, 0.2)
		t.check(game._in_hide() and game.hud.prompt == "" and game.hud.seek_note.contains("OUT"), "%s: in it: the way out (%s, %s)" % [what, game.hud.prompt, game.hud.seek_note])
		# A friend goes down right beside it.
		var body := lr.host.state.players[0].body
		_friend(lr, Vector3(body.x, body.y, body.z), body.level)
		WardButton._frames(game, 0.2)
		var s := lr.host.state.copy()
		var events: Array[Dictionary] = []
		Run._go_down(s, s.players, 1, s.t, &"catch", events)
		lr.host.state = s
		WardButton._frames(game, 0.4)
		t.check(game.down_view.prompt.begins_with("HOLD F TO HELP"), "%s: a friend is down in reach (%s)" % [what, game.down_view.prompt])
		t.check(game._in_hide() and game.hud.prompt == "" and game.hud.seek_note.contains("OUT"), "%s: beside a downed friend: the way out (%s, %s)" % [what, game.hud.prompt, game.hud.seek_note])
		_tap(game)
		WardButton._frames(game, 0.6)
		t.check(not game._in_hide(), "%s: F: out" % what)
		if w == null:
			t.check(game.hud.prompt.begins_with("HOLD F TO HELP"), "%s: and out of it the friend's line (%s)" % [what, game.hud.prompt])
		Input.action_release("use")
		game.free()
	Session.deck = deck
