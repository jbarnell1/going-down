# RUN1: the voice asks for a colleague to be cut down from the Hanging Ward's web ("A colleague is currently on hold.
# Please cut them down at your convenience.") only while someone could. Seen 5 Dec: alone in the web, with the
# struggle's E  TEAR FREE  LAST CHANCE up, the line played and its caption crowded the prompt. Through the host and a
# screen (net/host.gd, sim/ward/state.gd step_struggles), the screen's events told to the voice as the Ward's view
# tells it (client/ward/view.gd web_voice, client/announcer.gd ward_line), with move.leaps 1:
#   1. alone: the struggle starts with the hang; no line, no caption;
#   2. Bob on his feet: the line, once;
#   3. Bob down as Ann falls: no line while she struggles; Bob up again (the struggle stops): the line, once;
#   4. no struggle (move.struggle_presses 0, Bob down; or a hang from the Rigger's own catch with jumping off): the line
#      as before.
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const Ends = preload("res://tests/prop_struggle_ends.gd")
const View = preload("res://client/ward/view.gd")
const AnnouncerScript = preload("res://client/announcer.gd")

const DT := 1.0 / 60.0
const LINE := "ward_hung"

class Ear:
	var a: Node
	var seen := 0
	var shown_on_hold := 0
	var struggles := 0

	func _init() -> void:
		a = AnnouncerScript.new()
		a.fake = true
		a.persist = false
		a.clock_ms = 0
		a.my_id = "ann"
		a.days_on = true
		a._rng.seed = 7
		var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json"))
		a.use_manifest(m if m is Dictionary else {})
		a.start_run(true, "w")
		a.place = "ward"
		# The run's first line said and done: the voice is free when the web's events come.
		for i in 900:
			a.clock_ms += 17
			a.update()

	## The screen's new events, as its Ward view tells them to the voice (with the newest block's struggles, as
	## client/ward/floor.gd update gives it), then one frame of the voice.
	func hear(events: Array, block := {}) -> void:
		var fights: Variant = (block.get("extras", {}) as Dictionary).get("struggles", {})
		while seen < events.size():
			var e: Dictionary = events[seen]
			seen += 1
			for said: Array in View.web_voice(e, fights if fights is Dictionary else {}):
				if str(said[0]) == "ward_struggle_start":
					struggles += 1
				a.ward_line(str(said[0]), str(said[1]))
		a.clock_ms += roundi(DT * 1000.0)
		a.update()
		if a.shown().to_upper().contains("ON HOLD"):
			shown_on_hold += 1

	func heard() -> int:
		return a.history.filter(func(h: Dictionary) -> bool: return str(h.moment) == LINE).size()

	func done() -> void:
		a.free()

## Ann's screen's newest Ward block.
static func _block(rig: WalkNet.Rig) -> Dictionary:
	var latest: Variant = WalkNet.Rig.latest(rig.screens[0])
	if latest is Dictionary and (latest as Dictionary).get("ward") is Dictionary:
		return latest.ward
	return {}

static func _run(rig: WalkNet.Rig, ear: Ear, seconds: float) -> void:
	var elapsed := 0.0
	while elapsed < seconds:
		WalkNet._settle(rig, DT)
		elapsed += DT
		ear.hear(rig.screens[0].link.client().events, _block(rig))

## Everyone walks out of the lift, so the Ward's floor begins (it waits while anyone is in the car: sim/run.gd
## _step_ward_lift) and a hang is said in the very tick it happens; true once the car has gone.
static func _all_out(rig: WalkNet.Rig) -> bool:
	var door := rig.ward().lift_door()
	var k := 0
	for s: WalkNet.Screen in rig.screens:
		var out := WalkNet.route(WalkNet.Rig.model(s), WalkNet.Rig.feet(s), [door + Vector3(-0.6 + 1.2 * k, 0, 2.5)] as Array[Vector3])
		WalkNet.walk(rig, s, out, func() -> void: pass)
		k += 1
	WalkNet._settle(rig, 1.0)
	return rig.ward().phase != &"unloading"

## Ann walks off a walkway's side, her screen's events heard as she goes.
static func _drop(rig: WalkNet.Rig, ear: Ear) -> bool:
	var fell := Ends._drop_ann(rig)
	ear.hear(rig.screens[0].link.client().events, _block(rig))
	return fell

func test_alone_no_line(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := Ends._rig(["ann"] as Array[String], 0.2)
		var ear := Ear.new()
		if t.check(_all_out(rig) and _drop(rig, ear), "alone: fell into the web"):
			_run(rig, ear, 5.0)
			t.check(ear.struggles >= 1, "alone: she struggles")
			t.check(ear.a.current.is_empty() or str(ear.a.current.moment) != "board", "alone: the voice was free")
			t.eq(ear.heard(), 0, "alone: the cut-them-down line is not heard")
			t.eq(ear.shown_on_hold, 0, "alone: nor its caption shown")
		ear.done()
		rig.close())

func test_able_friend_line_once(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := Ends._rig(["ann", "bob"] as Array[String], 0.2)
		var ear := Ear.new()
		if t.check(_all_out(rig) and _drop(rig, ear), "bob up: ann fell into the web"):
			_run(rig, ear, 8.0)
			t.check(rig.ward().phase != &"unloading", "bob up: the floor has begun")
			t.eq(ear.struggles, 0, "bob up: no struggle")
			t.eq(ear.heard(), 1, "bob up: the cut-them-down line once")
			t.check(ear.shown_on_hold > 0, "bob up: its caption shown")
		ear.done()
		rig.close())

func test_friend_up_mid_struggle_line_once(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := Ends._rig(["ann", "bob"] as Array[String], 0.2)
		var ear := Ear.new()
		t.check(_all_out(rig), "out of the lift, the car gone")
		Ends._set_down(rig, "bob", true)
		WalkNet._settle(rig, 0.2)
		if t.check(_drop(rig, ear), "bob down: ann fell into the web"):
			_run(rig, ear, 3.0)
			t.check(rig.ward().struggles.has("ann") and ear.struggles >= 1, "bob down: ann struggles")
			t.eq(ear.heard(), 0, "bob down: no line while she struggles")
			t.eq(ear.shown_on_hold, 0, "bob down: no caption while she struggles")
			Ends._set_down(rig, "bob", false)
			_run(rig, ear, 8.0)
			t.check(not rig.ward().struggles.has("ann") and rig.ward().webbed.has("ann"), "bob up: her struggle stopped, she hangs")
			t.eq(ear.heard(), 1, "bob up: the line once")
		ear.done()
		rig.close())

func test_no_struggle_nothing_changes(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := Ends._rig(["ann", "bob"] as Array[String], 0.2, {&"move.struggle_presses": 0.0})
		var ear := Ear.new()
		t.check(_all_out(rig), "out of the lift, the car gone")
		Ends._set_down(rig, "bob", true)
		WalkNet._settle(rig, 0.2)
		if t.check(_drop(rig, ear), "presses 0: ann fell into the web"):
			_run(rig, ear, 8.0)
			t.eq(ear.struggles, 0, "presses 0: no struggle")
			t.eq(ear.heard(), 1, "presses 0: the line once, as before")
		ear.done()
		rig.close())
	# Jumping off: a hang is his catch's, with no struggle: the line once, then the welcome back.
	var ear := Ear.new()
	ear.hear([{"type": "ward_hung", "id": "ann", "t": 1.0}])
	for i in 400:
		ear.hear([])
	t.eq(ear.heard(), 1, "his catch: the line once")
	ear.done()
