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

## WR2: while a count runs the words are about hiding: that it is worth recording now is not said over it, and once the search is
## over it is no longer true (the bar is empty), so it is not said at all.
func test_a_count_is_no_time_for_recording(t: T) -> void:
	for n in 12:
		var a: Node = Intercom.new()._make("line moments count %d" % n)
		a.place = "playroom"
		a.clock_ms = 60000
		a.count_ctx = {"phase": "hide", "left": 30.0, "len": 30, "last": false}
		a.say_count("hide", "HIDE.", 2200)
		for k in 1400:
			a.clock_ms += 50
			var left := 60.0 - k * 0.05
			a.count_ctx = {"phase": "hide" if left > 30.0 else ("seek" if left > 0.0 else "over"), "left": maxf(0.0, left - 30.0 if left > 30.0 else left), "len": 30, "last": false}
			a.update()
			t.check(not a.shown().contains("worth recording"), "%d: at %.1f s of the count: %s" % [n, k * 0.05, a.shown()])
		t.eq(_said(a, "hint_play_instruments"), ["hint_play_instruments_1"], "%d: told to hide, once" % n)
		a.free()

## WR2: one number in a count, the one in HIDE: the voice's is not written a second time under it, and the two are the same at
## every moment, for a time to hide of any length; a caption that is no number stands its time.
func test_one_number_in_a_count(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := _game("4")
	if t.check(str(game.link.plan_dict.get("place", "")) == "playroom", "the Playroom"):
		var n := 700
		for row: Array in [[30.0, 60.0], [35.0, 20.0], [12.4, 60.0], [12.6, 60.0], [0.0, 60.0]]:
			n += 1
			var t0 := 1000.1 + n / 3.0
			var ev := {"n": n, "by": "", "why": "", "t0": t0, "len": 30.0, "last": false}
			if float(row[0]) > 0.0:
				ev["hide"] = row[0]
			game.announcer._clear_search_handoff()
			game.announcer.said_count.clear()
			var twice := {}
			var apart := {}
			var numbers := {}
			var past := {}
			var hides: float = row[0] if float(row[0]) > 0.0 else 6.0
			for k in int((hides + (30.0 if float(row[0]) <= 0.0 else 0.5)) * float(row[1])):
				var s: Dictionary = game.snap.duplicate()
				s["countEvent"] = ev
				s["hostNow"] = t0 + k / float(row[1])
				s["events"] = []
				game._show_count(s, 1.0 / float(row[1]))
				var on: PackedStringArray = str(game.hud.count_text).split(" ", false)
				var shown := int(on[-1]) if not on.is_empty() else -1
				if game.announcer.shown().trim_suffix(".").is_valid_int():
					twice[game.announcer.shown()] = game.hud.count_text
				for c: Dictionary in game.announcer.said_count:
					if str(c["line"]) == "number":
						numbers[str(c["text"])] = true
						if "%d." % shown != str(c["text"]):
							apart[str(c["text"])] = game.hud.count_text
					past[c["line"]] = true
				game.announcer.said_count.clear()
				game.announcer._clear_search_handoff()   # (the host's clock runs faster here than the voice's)
			t.check(numbers.size() >= int(hides if float(row[0]) > 0.0 else 30.0) - 3, "%s: the voice counts (%d numbers)" % [str(row), numbers.size()])
			t.eq(twice, {}, "%s: written twice" % str(row))
			t.eq(apart, {}, "%s: another number than the one said" % str(row))
			t.check(past.has("hide") and past.has("search"), "%s: and the other lines came (%s)" % [str(row), past.keys()])
	game.free()
	Session.deck = original
	# Where no number stands on the screen it is written as it was.
	var a := _voice("playroom")
	a.say_count("number", "7.", 950, 7, 30)
	t.eq(a.shown(), "7.", "without the number on the screen the caption has it")
	a.free()
