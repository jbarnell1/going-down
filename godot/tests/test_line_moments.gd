# PO2: when a line may be said.
#   1. Of the two recordings about running in the Minder's search only the one that does not say how it finds people is dealt.
#   2. "Beds, cabinets, desks" is said of furniture alone: on every floor by the hides that really stand there.
#      So is "we do not pay for furniture", to somebody who sits in one.
#   3. It does not begin while something is worked by hand or a thing of the floor's open job stands before the player, nor
#      just after: it waits for that, and is said if the hide is before them still.
#   4. The real game: before the Annex's first desk the line is held, away from it it is not; and in the Playroom the dangers'
#      view is told who hides from a search.
#   5. After a count nothing explains the health bar; and "Creep with Control" is said only where Control creeps (MP1d).
extends RefCounted

const T = preload("res://tests/t.gd")
const Announcer = preload("res://client/announcer.gd")
const Cues = preload("res://client/hint_cues.gd")
const Hints = preload("res://client/hints.gd")
const Intercom = preload("res://tests/test_intercom.gd")
const Frames = preload("res://tests/test_main_frames.gd")
const Sign = preload("res://tests/prop_signatures.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Hides = preload("res://sim/hides.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const Session = preload("res://net/session.gd")
const GameScene = preload("res://main.tscn")
const Main = preload("res://client/main.gd")

static func _voice(place: String) -> Node:
	var a: Node = Intercom.new()._make("line moments " + place)
	a.place = place
	a.clock_ms = 60000
	return a

## `ms` of a player's screen: before a hide of `kind` ("": none).
static func _run(a: Node, cues: Cues, kind: String, ms: int) -> void:
	for _k in ms / 50:
		a.clock_ms += 50
		a.update()
		cues.update(a, {"me": {"id": "ann"}, "phase": "away", "depth": 1, "nearHide": 0 if kind != "" else -1, "nearHideKind": kind}, null, null, "", a.clock_ms)

static func _said(a: Node, moment: String) -> Array:
	return a.history.filter(func(h: Dictionary) -> bool: return h.moment == moment).map(func(h: Dictionary) -> String: return h.id)

func test_how_it_finds_people_is_never_said(t: T) -> void:
	var a := _voice("playroom")
	var dealt := {}
	for _k in 40:
		dealt[a._deal("hint_play_no_run")] = true
	t.eq(dealt.keys(), ["hint_play_no_run_1"], "one of the two is dealt")
	t.eq(str(a.lines["hint_play_no_run_1"].plain), "It is hunting now. I would not run.", "the one that tells no rule")
	a.free()

## MP1d: after a count nothing explains the health bar any more: neither is dealt nor asked for.
func test_nothing_is_said_after_a_count(t: T) -> void:
	var a := _voice("playroom")
	for _k in 40:
		t.eq(a._deal("hint_play_after"), "", "neither of the two")
	a.say_count("done", "All done!", 1500)
	for _k in 300:
		a.clock_ms += 50
		a.update()
	t.eq(a.hint_log.filter(func(e: Dictionary) -> bool: return str(e.get("moment", "")) == "hint_play_after"), [], "nor asked for after \"All done!\"")
	t.eq(_said(a, "hint_play_after"), [], "nor said")
	a.free()

## MP1d: "Creep with Control." only where Control is a creep key: in the game's own keys it is, and with another key set it is not said.
func test_creep_with_control_is_true(t: T) -> void:
	var had: Variant = InputMap.action_get_events("creep") if InputMap.has_action("creep") else null
	if had != null:
		InputMap.erase_action("creep")
	Main._add_actions()
	t.check(InputMap.action_get_events("creep").any(func(e: InputEvent) -> bool: return (e as InputEventKey).physical_keycode == KEY_CTRL), "the game makes Control a creep key")
	var a := _voice("playroom")
	t.eq(str(a.lines["hint_play_arrive_2"].plain), "Welcome to the Playroom! Quiet children last longest. Creep with Control.", "(the line)")
	for own: bool in [true, false]:
		if not own:
			InputMap.action_erase_events("creep")
			var key := InputEventKey.new()
			key.physical_keycode = KEY_X
			InputMap.action_add_event("creep", key)
		var dealt := {}
		for _k in 40:
			dealt[a._deal("hint_play_arrive")] = true
		t.eq(dealt.has("hint_play_arrive_2"), own, "%s: the line is %s" % [["creeping on X", "the game's own keys"][int(own)], ["not said", "dealt"][int(own)]])
		t.check(dealt.has("hint_play_arrive_1"), "the other line is")
	a.free()
	InputMap.erase_action("creep")
	if had != null:
		InputMap.add_action("creep")
		for e: InputEvent in had:
			InputMap.action_add_event("creep", e)

func test_the_furniture_line_only_where_furniture_hides(t: T) -> void:
	var kinds := {}
	for place: StringName in [&"clinic", &"annex", &"arboretum", &"playroom"]:
		var s := Run.create_run("lm-%s" % place, ["a"] as Array[String], [place] as Array[StringName])
		t.eq(s.plan.place, place, "(a floor of it)")
		kinds[place] = {}
		for h in Hides.hides_for(s.plan):
			kinds[place][String(h.kind)] = true
		t.check(not kinds[place].is_empty(), "%s: hides of %s" % [place, kinds[place].keys()])
	for place: StringName in kinds:
		for kind: String in kinds[place]:
			var a := _voice(String(place))
			_run(a, Cues.new(), kind, 3000)
			var want := 1 if place in [&"clinic", &"annex"] else 0
			t.eq(_said(a, "hint_hide").size(), want, "%s, before a %s: said %d times" % [place, kind, want])
			a.free()

## Sat in a hide of `kind` for `ms`: what is said of it.
static func _sit(a: Node, cues: Cues, kind: String, ms: int, phase := "away", quota: Variant = null) -> void:
	for _k in ms / 50:
		a.clock_ms += 50
		a.update()
		cues.update(a, {"me": {"id": "ann"}, "phase": phase, "depth": 1, "nearHide": -1, "nearHideKind": "", "mySeek": {"phase": "inside", "status": "ok"}, "hideCam": {"kind": kind}}, null, quota, "", a.clock_ms)

func test_nothing_is_paid_for_furniture_only_in_furniture(t: T) -> void:
	for row: Array in [["clinic", "bed", true], ["annex", "desk", true], ["arboretum", "shed", false], ["arboretum", "log", false], ["playroom", "chest", false], ["playroom", "bed", false]]:
		var a := _voice(row[0])
		_sit(a, Cues.new(), row[1], 40000)
		t.eq(_said(a, "hint_hide_idle").size(), 1, "%s, in a %s: it speaks once" % [row[0], row[1]])
		var dealt := {}
		for _k in 20:
			dealt[a._deal("hint_hide_idle")] = true
		t.eq(dealt.has("hint_hide_idle_2"), row[2], "%s, in a %s: furniture %s" % [row[0], row[1], dealt.keys()])
		t.check(dealt.has("hint_hide_idle_1") and (row[2] or _said(a, "hint_hide_idle") == ["hint_hide_idle_1"]), "and the other line anywhere")
		a.free()

## EV1: "The quota is out there" is said only while it is: not with the floor paid, nor with the car called.
func test_hiding_is_not_blamed_once_the_floor_is_paid(t: T) -> void:
	for row: Array in [["away", null, 1], ["away", {"earned": 300, "needed": 840}, 1], ["away", {"earned": 841, "needed": 840}, 0],
			["coming", {"earned": 841, "needed": 840}, 0], ["coming", null, 0], ["boarding", {"earned": 841, "needed": 840}, 0]]:
		var a := _voice("annex")
		_sit(a, Cues.new(), "desk", 40000, row[0], row[1])
		t.eq(_said(a, "hint_hide_idle").size(), row[2], "%s, pay %s: said %d times" % row)
		a.free()

func test_it_waits_while_a_job_is_worked(t: T) -> void:
	for stays: bool in [true, false]:
		var a := _voice("annex")
		var cues := Cues.new()
		a.at_a_job = true
		_run(a, cues, "desk", 9000)
		t.eq(_said(a, "hint_hide"), [], "not while it is worked")
		a.at_a_job = false
		_run(a, cues, "desk" if stays else "", 1400)
		t.eq(_said(a, "hint_hide"), [], "nor before the stamp has rung out")
		_run(a, cues, "desk" if stays else "", 600)
		t.eq(_said(a, "hint_hide").size(), 1 if stays else 0, "then, %s" % ("the hide being there still" if stays else "but not once the hide is out of reach"))
		a.free()
	# Asked for already, and behind another line, when the hand goes down.
	var b := _voice("annex")
	b.request("ride", Announcer.EXPIRE_LONG_MS, "", "ride_1")
	_run(b, Cues.new(), "desk", 200)
	t.check(b.queue.any(func(q: Dictionary) -> bool: return q.moment == "hint_hide"), "(it waits for the line before it)")
	b.at_a_job = true
	b._fake_until["main"] = b.clock_ms
	_run(b, Cues.new(), "", 3000)
	t.eq(_said(b, "hint_hide"), [], "it does not begin under the hand")
	b.request("arrived", Announcer.EXPIRE_LONG_MS)
	_run(b, Cues.new(), "", 200)
	t.eq(_said(b, "arrived").size(), 1, "every other line does")
	b.free()

func test_before_a_thing_of_the_open_job(t: T) -> void:
	var rig := Sign.Rig.new("ax-two", ["a"] as Array[String])
	var me := func(part: String, away: float) -> Dictionary:
		var p := Rules.point_of(rig.job()[part], Vector3(0, 0, away))
		return {"x": p.x, "y": p.y, "z": p.z, "level": int(rig.job()[part]["level"])}
	for part: String in ["one", "two", "blot"]:
		t.check(Cues.at_a_job(rig.job(), me.call(part, 1.2), rig.s.plan), "%s: before it" % part)
		t.check(not Cues.at_a_job(rig.job(), me.call(part, -1.2), rig.s.plan), "%s: not behind its wall" % part)
	var lift := Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	t.check(not Cues.at_a_job(rig.job(), {"x": lift.x, "y": lift.y, "z": lift.z, "level": lift.level}, rig.s.plan), "not at the lift")
	var here: Dictionary = me.call("one", 1.2)
	Sign.Worker.sign_off(rig.s)
	t.check(not Cues.at_a_job(rig.job(), here, rig.s.plan), "nor once the job is done")
	t.check(not Cues.at_a_job({}, here, rig.s.plan), "nor on a floor without one")

static func _game(key: String) -> Node:
	var game := GameScene.instantiate()
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	Frames._frames(game, 20)
	game._open_playtest()
	game.start.press(key)
	for i in 60:
		Frames._frames(game, 30)
		if str(game.snap.get("phase", "")) in ["unloading", "away"] and game.dangers_view != null:
			break
	return game

func test_the_real_game_tells_them(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := _game("3")
	var job: Dictionary = game.job_view.job
	if t.check(job.get("job") == &"signatures", "the Annex and its job (%s)" % job.get("job")):
		var lift: Move.Body = game.link.body
		Frames._frames(game, 3)
		t.check(not game.announcer.at_a_job, "at the lift nothing is held")
		var p := Rules.point_of(job["one"], Vector3(0, 0, 4.0))
		var held := 0
		for i in 60:
			game.link.body = Move.Body.make(p.x, p.z, int(job["one"]["level"]), p.y)
			game.link.rc.place(game.link.body)
			Frames._frames(game, 1)
			held += int(game.announcer.at_a_job)
		t.check(held >= 30, "four metres before the first desk it is (%d of 60 frames)" % held)
		for i in 20:
			game.link.body = lift
			game.link.rc.place(lift)
			Frames._frames(game, 1)
		t.check(not game.announcer.at_a_job, "back at the lift it is not")
		# Any other thing a hand works, on any floor.
		game.dangers_view.press = 1
		game.dangers_view.holding = true
		t.check(game.job_at_hand(), "F down on it")
		game.dangers_view.holding = false
		t.check(not game.job_at_hand(), "only looked at")
	game.free()
	game = _game("4")
	if t.check(game.dangers_view != null and str(game.link.plan_dict.get("place", "")) == "playroom", "the Playroom"):
		for row: Array in [["seek", "inside", true, true], ["seek", "out", true, false], ["hide", "inside", false, true], ["", "inside", false, true]]:
			game.hide_view.count_phase = row[0]
			var s: Dictionary = game.snap.duplicate()
			s["mySeek"] = {"phase": row[1], "status": "ok"}
			game._dangers_frame(s, s["me"], 0.016)
			t.eq([game.dangers_view.searching, game.dangers_view.hidden], [row[2], row[3]], "count \"%s\", %s" % [row[0], row[1]])
		# MP1c: whether F would hide here, and the host's live settings.
		for near: int in [-1, 0, 7]:
			var s: Dictionary = game.snap.duplicate()
			s["nearHide"] = near
			game._dangers_frame(s, s["me"], 0.016)
			t.eq(game.dangers_view.at_hide, near >= 0, "hide %d in reach" % near)
		# MP1d: F at a thing whose line says that a tap hides: let go at once it hides, held it does not; with nothing said of a tap, never.
		var v: Node = game.dangers_view
		for row: Array in [[true, 0, true], [true, 1, false], [false, 0, false]]:
			game.snap["nearHide"] = 0
			v.press = 14
			v.press_prompt = "x"
			game.hud.prompt = "x"
			v.tap_hides = row[0]
			game.t_use = true
			game.pending_hide = false
			t.check(game.press_lock() and game.pending_inv_op == "lock", "(F at it)")
			t.check(game._game_input(0.016)["hide"] != true, "while it is down it does not hide")
			if row[1] == 1:
				OS.delay_msec(game.TAP_MS + 30)
			game.t_use = false
			t.eq(game._game_input(0.016)["hide"] == true, row[2], "tap hides %s, held %d: %s" % [row[0], row[1], row[2]])
			t.check(game._game_input(0.016)["hide"] != true, "once")
		game.t_use = null
		# Who sits where, and whether there is room, by the host's word.
		var link: Object = game.link
		var block: Dictionary = link.client().latest["seek"]
		var rows: Array = block["players"]
		var two: int = link.hides.filter(func(h: Object) -> bool: return h.capacity == 2)[0].id
		var one: int = link.hides.filter(func(h: Object) -> bool: return h.capacity == 1)[0].id
		for row: Array in [[two, "inside", true, 1], [two, "entering", true, 0], [one, "inside", false, 1], [one, "out", true, 0]]:
			var mine: Dictionary = (rows[0] as Dictionary).duplicate()
			mine["hide"] = row[0]
			mine["phase"] = row[1]
			block["players"] = [mine]
			t.eq([link.hide_has_room(row[0]), link.hide_fronts().size()], [row[2], row[3]], "one player %s hide %d" % [row[1], row[0]])
			var s: Dictionary = game.snap.duplicate()
			s["nearHide"] = row[0]
			game._dangers_frame(s, s["me"], 0.016)
			t.eq([v.room_here, v.fronts.size()], [row[2], row[3]], "and the dangers' view is told")
		block["players"] = rows
		t.check(not link.hide_has_room(-1), "no hide, no room")
		var had: Variant = game.link.client().tuning
		game.link.client().tuning = load("res://sim/settings.gd").make({&"danger.track_gap.fit": 7.0})
		game._dangers_frame(game.snap, game.snap["me"], 0.016)
		t.check(game.dangers_view.tuning != null and game.dangers_view.tuning == game.link.client().tuning, "the live settings as the client has them")
		game.link.client().tuning = had
	game.free()
	Session.deck = original
