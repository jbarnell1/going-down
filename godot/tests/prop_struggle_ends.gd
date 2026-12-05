# FALL5: a lost struggle in the Hanging Ward's web ends the run (the owner, 5 Dec, on failing to tear free alone: it
# "should end the run"). Through the host and the screens (net/host.gd, sim/run.gd _wipe_if_out), with move.leaps 1:
#   1. alone, no presses: the run is wiped in the very tick the struggle is lost;
#   2. Bob down (not out yet, his clock still running), Ann's struggle lost: wiped at once, not when his clock ends;
#      over a 200 ms link both screens get the same ending, stamped the same host moment, in the same frame;
#   3. Bob down, Ann presses enough: torn free, the run goes on;
#   4. Bob down, then back on his feet before her time is up: her struggle stops, and the run goes on past the time;
#   5. the struggle's line says it is the last chance;
#   6. move.struggle_presses 0: no struggle, and with Bob down the run waits for his clock as before; move.leaps 0: the
#      walk is held at the edge, nothing happens.
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const FallNet = preload("res://tests/prop_fall_net.gd")
const Transport = preload("res://net/transport.gd")
const Run = preload("res://sim/run.gd")
const Ward = preload("res://sim/ward/state.gd")
const Main = preload("res://client/main.gd")

const DT := 1.0 / 60.0

## A rig for `ids` on `run_seed`, the Rigger deaf to walks, doors and the fall (this file is about the struggle).
static func _rig(ids: Array[String], delay: float, tune_more := {}) -> WalkNet.Rig:
	var rig := WalkNet.Rig.new("late-5", Transport.LinkConfig.make(delay), false, ids)
	var tune := {&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0, &"rigger.cut_heard": 0.0,
		&"move.leaps": 1.0, &"down.time": 30.0, &"down.ring": 30.0}
	tune.merge(tune_more, true)
	rig.host.state = Run.with_tuning(rig.host.state, tune)
	rig.host.set_tuning(tune, 1)
	WalkNet._settle(rig, 1.0)
	return rig

## Ann walks to the walkway nearest the lift and off its side. True when she hangs in the web.
static func _drop_ann(rig: WalkNet.Rig) -> bool:
	var ann := rig.screens[0]
	var w := rig.ward()
	var spot := FallNet.near_span(w)
	var path := WalkNet.route(WalkNet.Rig.model(ann), WalkNet.Rig.feet(ann), [spot[0]] as Array[Vector3], 0.15)
	WalkNet.walk(rig, ann, path, func() -> void: pass)
	WalkNet._settle(rig, 0.5)
	var side: Vector2 = spot[1]
	ann.yaw = atan2(-side.x, -side.y)
	ann.f = 1.0
	for i in 90:
		WalkNet._settle(rig, DT)
		if w.webbed.has("ann"):
			break
	ann.f = 0.0
	return w.webbed.has("ann")

## The host puts `id` down (as a fall a storey does: sim/run.gd _go_down), or back on their feet.
static func _set_down(rig: WalkNet.Rig, id: String, down: bool) -> void:
	var s: Run.RunState = rig.host.state.copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		players.append(p)
	for k in players.size():
		if players[k].id != id:
			continue
		if down:
			var ev: Array[Dictionary] = []
			Run._go_down(s, players, k, s.t, &"fall", ev)
		else:
			var up := players[k].copy()
			up.status = &"ok"
			players[k] = up
			var left := s.down.duplicate()
			left.erase(id)
			s.down = left
	s.players = players
	rig.host.state = s

static func _host_first(rig: WalkNet.Rig, kind: String) -> Dictionary:
	for le in rig.host.event_log:
		if str(le.e["type"]) == kind:
			return le.e
	return {}

static func _status(rig: WalkNet.Rig, id: String) -> StringName:
	var p := Run._player_in(rig.host.state.players, id)
	return p.status if p != null else &"?"

## Runs `seconds` of frames, pressing E for Ann eight times a second when `press`; stops early once the run is wiped.
## Returns {id: the frame time each screen first had the wiped event}.
static func _play(rig: WalkNet.Rig, seconds: float, press: bool) -> Dictionary:
	var seen := {}
	var elapsed := 0.0
	while elapsed < seconds:
		if press and fmod(elapsed + 1e-6, 0.125) < DT:
			rig.screens[0].link.client().struggle_press()
		WalkNet._settle(rig, DT)
		elapsed += DT
		for s in rig.screens:
			if seen.has(s.id):
				continue
			for e in s.link.client().events:
				if str(e.get("type", "")) == "wiped":
					seen[s.id] = [rig.now, float(e.get("t", -1.0))]
					break
		if seen.size() == rig.screens.size():
			break
	return seen

func test_alone_lost_ends_the_run(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var solo: Array[String] = ["ann"]
		var rig := _rig(solo, 0.2)
		if t.check(_drop_ann(rig), "alone: fell into the web"):
			_play(rig, 9.0, false)
			var lost := _host_first(rig, "ward_struggle_lost")
			var wiped := _host_first(rig, "wiped")
			t.check(not lost.is_empty(), "alone: the struggle is lost")
			t.check(not wiped.is_empty() and absf(float(wiped.get("t", -1.0)) - float(lost.get("t", -9.0))) < 1e-6,
				"alone: wiped in the tick it is lost (lost %.2f, wiped %.2f)" % [float(lost.get("t", -1.0)), float(wiped.get("t", -1.0))])
		rig.close())

func test_friend_down_lost_ends_the_run_at_once(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := _rig(["ann", "bob"] as Array[String], 0.2)
		if t.check(_drop_ann(rig), "two: ann fell into the web"):
			WalkNet._settle(rig, 0.3)
			t.check(not rig.ward().struggles.has("ann"), "bob on his feet: no struggle")
			_set_down(rig, "bob", true)
			WalkNet._settle(rig, 0.3)
			t.check(rig.ward().struggles.has("ann"), "bob down: ann struggles")
			var seen := _play(rig, 10.0, false)
			var lost := _host_first(rig, "ward_struggle_lost")
			var wiped := _host_first(rig, "wiped")
			t.check(not lost.is_empty() and not wiped.is_empty() and absf(float(wiped.get("t", -1.0)) - float(lost.get("t", -9.0))) < 1e-6,
				"bob down: wiped in the tick ann's struggle is lost (lost %.2f, wiped %.2f)" % [float(lost.get("t", -1.0)), float(wiped.get("t", -1.0))])
			var d: Variant = rig.host.state.down.get("bob")
			t.check(_status(rig, "bob") == &"down" and d != null and float(d.until) > float(wiped.get("t", 0.0)) + 5.0,
				"not his clock running out: bob still down with time left (%s)" % str(_status(rig, "bob")))
			t.check(seen.has("ann") and seen.has("bob"), "both screens get the ending (%s)" % str(seen.keys()))
			if seen.has("ann") and seen.has("bob"):
				t.check(float(seen.ann[1]) == float(seen.bob[1]) and absf(float(seen.ann[1]) - float(wiped.get("t", -1.0))) < 1e-6,
					"the same host moment on both (%.2f, %.2f)" % [float(seen.ann[1]), float(seen.bob[1])])
				t.check(absf(float(seen.ann[0]) - float(seen.bob[0])) <= DT + 1e-6, "in the same frame (%.3f, %.3f)" % [float(seen.ann[0]), float(seen.bob[0])])
		rig.close())

func test_friend_down_pressing_tears_free(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := _rig(["ann", "bob"] as Array[String], 0.2)
		if t.check(_drop_ann(rig), "pressing: ann fell into the web"):
			_set_down(rig, "bob", true)
			WalkNet._settle(rig, 0.3)
			_play(rig, 9.0, true)
			t.check(not rig.ward().webbed.has("ann") and _status(rig, "ann") == &"ok", "pressing: torn free (%s)" % str(_status(rig, "ann")))
			t.check(_host_first(rig, "ward_struggle_lost").is_empty() and _host_first(rig, "wiped").is_empty(), "pressing: the run goes on")
		rig.close())

func test_helper_able_again_in_time_cancels(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := _rig(["ann", "bob"] as Array[String], 0.2)
		if t.check(_drop_ann(rig), "helper: ann fell into the web"):
			_set_down(rig, "bob", true)
			WalkNet._settle(rig, 3.0)
			t.check(rig.ward().struggles.has("ann"), "helper: bob down, ann struggles")
			_set_down(rig, "bob", false)
			WalkNet._settle(rig, 0.3)
			t.check(not rig.ward().struggles.has("ann") and not _host_first(rig, "ward_struggle_stop").is_empty(), "bob up again: her struggle stops")
			_play(rig, 8.0, false)
			t.check(_host_first(rig, "ward_struggle_lost").is_empty() and _host_first(rig, "wiped").is_empty() and rig.ward().webbed.has("ann"),
				"past her time: nothing lost, the run goes on, she hangs for bob to cut down")
		rig.close())

func test_off_nothing_changes(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := _rig(["ann", "bob"] as Array[String], 0.2, {&"move.struggle_presses": 0.0})
		if t.check(_drop_ann(rig), "presses 0: ann fell into the web"):
			_set_down(rig, "bob", true)
			_play(rig, 9.0, false)
			t.check(_host_first(rig, "ward_struggle_start").is_empty() and _host_first(rig, "wiped").is_empty(),
				"presses 0: no struggle, and the run waits for bob's clock as before")
		rig.close()
		var shut := _rig(["ann", "bob"] as Array[String], 0.2, {&"move.leaps": 0.0})
		t.check(not _drop_ann(shut) and not shut.ward().open_edges, "leaps 0: held at the edge, no fall")
		_play(shut, 1.0, false)
		t.check(_host_first(shut, "ward_struggle_start").is_empty() and _host_first(shut, "wiped").is_empty(), "leaps 0: nothing happens")
		shut.close())

func test_the_line_says_last_chance(t: T) -> void:
	t.eq(Main.struggle_line("E", 4.2), "E  TEAR FREE  LAST CHANCE  5", "the struggle's line")
