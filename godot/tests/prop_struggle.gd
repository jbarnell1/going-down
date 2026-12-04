# MOVE2: a lone faller's struggle in the Hanging Ward's web (sim/ward/state.gd step_struggles; net/host.gd; the
# screen's E, net/client.gd struggle_press). With the hop's switch on (move.leaps 1):
#   1. alone, a fall into the web, E pressed enough: free, on the floor under the hang point where a walker stands, on
#      their feet (not down), heard as a cut is; over a 200 ms link, the host's own player too;
#   2. alone, no presses: the existing rule for the last one caught (the run is wiped);
#   3. with a crewmate able to cut them down: no struggle; the helper unable: it starts; able again: it stops, bar clear;
#   4. the helper falls too: both struggle (the lead's default, written down in the MOVE2 notes);
#   5. caught by the Rigger, never;
#   6. move.struggle_presses 0, or the edges shut: nothing;
#   7. presses are counted, capped (a script cannot win at once), and a delayed link's bunched presses count the same.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Settings = preload("res://sim/settings.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const FallNet = preload("res://tests/prop_fall_net.gd")
const Transport = preload("res://net/transport.gd")
const Run = preload("res://sim/run.gd")
const Host = preload("res://net/host.gd")

const TICK := 0.05
const VOID := Vector3(999.0, 0.5, 999.0)

static func _ward(tune := {}) -> Ward:
	var w := Ward.new(7001)
	w.phase = &"away"
	w.web = true
	w.open_edges = true
	var all := {&"rigger.cut_heard": 1000.0}
	all.merge(tune, true)
	w.tuning = Settings.make(all)
	return w

static func _fall(w: Ward, id: String, now: float) -> Array[Dictionary]:
	var ev: Array[Dictionary] = []
	w.fell(id, VOID + Vector3(0.0, 3.0, 0.0), VOID, now, ev)
	return ev

## `presses(t)` the presses arriving in the tick ending at host time t. Returns [the tick's events..., ] all of them.
static func _run(w: Ward, crew: Dictionary, from: float, seconds: float, presses: Callable) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	var t := from
	while t < from + seconds - 1e-9:
		t += TICK
		var ev: Array[Dictionary] = []
		w.step_struggles(t, crew, presses.call(t), ev)
		for e in ev:
			e["t"] = t
		all.append_array(ev)
	return all

static func _kinds(ev: Array[Dictionary], id: String) -> Array[String]:
	var out: Array[String] = []
	for e in ev:
		if str(e.get("id", "")) == id:
			out.append(str(e.kind))
	return out

static func _first(ev: Array[Dictionary], kind: String, id: String) -> Dictionary:
	for e in ev:
		if str(e.kind) == kind and str(e.get("id", "")) == id:
			return e
	return {}

func test_alone_pressing_tears_free(t: T) -> void:
	var w := _ward()
	_fall(w, "ann", 1.0)
	t.check(w.webbed.has("ann") and w.hung("ann", 1.0), "a fall into the web hangs them at once")
	# Eight presses a second, an ordinary player's pace.
	var ev := _run(w, {"ann": {"able": false}}, 1.0, 8.0, func(tt: float) -> Dictionary: return {"ann": 1} if fmod(tt + 1e-6, 0.125) < TICK else {})
	var start := _first(ev, "struggle_start", "ann")
	var free := _first(ev, "cut", "ann")
	t.check(not start.is_empty(), "alone, the struggle starts")
	t.check(not free.is_empty() and free.get("free", false) == true and str(free.by) == "ann", "pressing E enough tears them free")
	t.check(not w.webbed.has("ann") and not w.caught.has("ann"), "out of the web, not caught")
	var spot := Vector3(float(free.get("x", 0)), float(free.get("y", 0)), float(free.get("z", 0)))
	t.check(w.walk_clear(spot, spot), "free on a spot a walker stands on (%s)" % str(spot))
	var heard := 0
	for e in ev:
		if float(e.t) == float(free.get("t", -1.0)) and str(e.kind) != "cut":
			heard += 1
	t.check(heard > 0, "heard by the Rigger as a cut is (%d events)" % heard)
	t.check(float(free.t) - float(start.t) < 7.0 and float(free.t) - float(start.t) > 1.0, "in time, and not at once (%.2f s)" % (float(free.t) - float(start.t)))

func test_alone_not_pressing_is_the_existing_ending(t: T) -> void:
	var w := _ward()
	_fall(w, "ann", 1.0)
	var ev := _run(w, {"ann": {"able": false}}, 1.0, 9.0, func(_tt: float) -> Dictionary: return {})
	var lost := _first(ev, "struggle_lost", "ann")
	t.check(not lost.is_empty() and absf(float(lost.t) - (1.0 + Ward.STRUGGLE_TIME + Ward.STRUGGLE_GRACE)) < TICK + 1e-6, "the time runs out (%.2f)" % float(lost.get("t", -1.0)))
	t.check(w.webbed.has("ann") and w.caught.has("ann") and w.struggles.is_empty(), "still caught, still hanging")
	t.eq(_kinds(ev, "ann").count("struggle_start"), 1, "once per fall: it does not start again")

func test_a_helper_able_means_no_struggle(t: T) -> void:
	var w := _ward()
	_fall(w, "ann", 1.0)
	var crew := {"ann": {"able": false}, "bob": {"able": true}}
	var ev := _run(w, crew, 1.0, 3.0, func(_tt: float) -> Dictionary: return {"ann": 1})
	t.check(_kinds(ev, "ann").is_empty() and w.webbed.has("ann"), "bob can cut them down: no struggle, they hang")
	crew["bob"]["able"] = false
	ev = _run(w, crew, 4.0, 1.0, func(_tt: float) -> Dictionary: return {"ann": 1} if _tt < 4.3 else {})
	t.check(_kinds(ev, "ann").has("struggle_start") and float(w.struggles.get("ann", {}).get("fill", 0.0)) > 0.0, "bob down or out: the struggle starts then")
	crew["bob"]["able"] = true
	ev = _run(w, crew, 5.0, 0.1, func(_tt: float) -> Dictionary: return {})
	t.check(_kinds(ev, "ann").has("struggle_stop") and w.struggles.is_empty() and w.webbed.has("ann"), "bob able again: it stops, the bar cleared")
	crew["bob"]["able"] = false
	ev = _run(w, crew, 5.1, 0.1, func(_tt: float) -> Dictionary: return {})
	var s: Dictionary = w.struggles.get("ann", {})
	t.check(not s.is_empty() and float(s.fill) == 0.0, "and starts afresh from an empty bar")

func test_the_helper_falls_too_both_struggle(t: T) -> void:
	var w := _ward()
	_fall(w, "ann", 1.0)
	var crew := {"ann": {"able": false}, "bob": {"able": true}}
	_run(w, crew, 1.0, 1.0, func(_tt: float) -> Dictionary: return {})
	_fall(w, "bob", 2.0)
	crew["bob"]["able"] = false
	var ev := _run(w, crew, 2.0, 0.2, func(_tt: float) -> Dictionary: return {})
	t.check(_kinds(ev, "ann").has("struggle_start") and _kinds(ev, "bob").has("struggle_start"), "both hang after falls, nobody left: both struggle")
	# Ann tears free: she can cut Bob down, so his stops.
	crew["ann"]["able"] = false
	ev = _run(w, crew, 2.2, 3.0, func(_tt: float) -> Dictionary: return {"ann": 1})
	t.check(not w.webbed.has("ann"), "ann free")
	crew["ann"]["able"] = true
	ev = _run(w, crew, 5.2, 0.1, func(_tt: float) -> Dictionary: return {})
	t.check(_kinds(ev, "bob").has("struggle_stop") and w.webbed.has("bob"), "ann on her feet: bob's struggle stops; she cuts him down")

func test_caught_by_the_rigger_never(t: T) -> void:
	var w := _ward()
	var contact := {}
	w.web_catch("ann", VOID, 1.0, contact)
	w.caught.append("ann")
	var ev := _run(w, {"ann": {"able": false}}, 1.0, 9.0, func(_tt: float) -> Dictionary: return {"ann": 1})
	t.check(_kinds(ev, "ann").filter(func(k: String) -> bool: return k.begins_with("struggle")).is_empty() and w.webbed.has("ann"), "his catch: no struggle, his rule unchanged")

func test_off_nothing_changes(t: T) -> void:
	for case: String in ["presses 0", "edges shut"]:
		var w := _ward({&"move.struggle_presses": 0.0} if case == "presses 0" else {})
		_fall(w, "ann", 1.0)
		if case == "edges shut":
			w.open_edges = false
		var ev := _run(w, {"ann": {"able": false}}, 1.0, 9.0, func(_tt: float) -> Dictionary: return {"ann": 1})
		t.check(ev.is_empty() and w.struggles.is_empty() and w.webbed.has("ann") and w.extras().get("struggles") == null, "%s: no struggle, nothing sent" % case)

func test_presses_are_counted_and_capped(t: T) -> void:
	# A script: a hundred presses at once, then a hundred every tick.
	var w := _ward()
	_fall(w, "ann", 1.0)
	var ev := _run(w, {"ann": {"able": false}}, 1.0, 3.0, func(_tt: float) -> Dictionary: return {"ann": 100})
	var start := _first(ev, "struggle_start", "ann")
	var free := _first(ev, "cut", "ann")
	var took := float(free.get("t", 99.0)) - float(start.get("t", 0.0))
	var floor_s := (float(Ward.STRUGGLE_PRESSES) - Ward.STRUGGLE_BURST) / Ward.STRUGGLE_RATE
	t.check(not free.is_empty() and took >= floor_s - TICK, "a script cannot tear free at once (%.2f s, at least %.2f)" % [took, floor_s])
	# The same eight presses a second, evenly or bunched by a 200 ms link (all of each 0.2 s at once): the same.
	var times := []
	for bunch: bool in [false, true]:
		var v := _ward()
		_fall(v, "ann", 1.0)
		var e2 := _run(v, {"ann": {"able": false}}, 1.0, 8.0, func(tt: float) -> Dictionary:
			if bunch:
				return {"ann": 2} if fmod(tt + 1e-6, 0.25) < TICK else {}
			return {"ann": 1} if fmod(tt + 1e-6, 0.125) < TICK else {})
		var f2 := _first(e2, "cut", "ann")
		times.append(float(f2.get("t", 99.0)))
	t.check(absf(float(times[0]) - float(times[1])) <= 0.3, "presses over a delayed link count the same (%.2f s and %.2f s)" % [times[0], times[1]])

## Through the host and the screen: alone, over a 200 ms link (and the host's own player, no delay), E pressed eight
## times a second: free, on their feet, not down; and alone without pressing: the run is wiped, as it was.
func test_alone_with_the_host(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		for case: Array in [["late-5", 0.2, false, true], ["wn3-b", 0.0, true, true], ["late-5", 0.0, false, false]]:
			_alone(t, str(case[0]), float(case[1]), bool(case[2]), bool(case[3])))

static func _alone(t: T, run_seed: String, delay: float, trusted: bool, press: bool) -> void:
	var tag := "%s %s%s" % [run_seed, "pressing" if press else "not pressing", " trusted" if trusted else (" %d ms" % int(delay * 1000.0))]
	var solo: Array[String] = ["ann"]
	var rig := WalkNet.Rig.new(run_seed, Transport.LinkConfig.make(delay), false, solo)
	if trusted:
		rig.host._trusted = {"ann": true}
	var tune := {&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0, &"move.leaps": 1.0}
	rig.host.state = Run.with_tuning(rig.host.state, tune)
	rig.host.set_tuning(tune, 1)
	WalkNet._settle(rig, 1.0)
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
		WalkNet._settle(rig, 1.0 / 60.0)
		if w.webbed.has("ann"):
			break
	ann.f = 0.0
	if not t.check(w.webbed.has("ann"), "%s: fell into the web" % tag):
		rig.close()
		return
	WalkNet._settle(rig, 0.6)
	t.check(w.struggles.has("ann"), "%s: alone, the struggle starts" % tag)
	var shown: Variant = ann.floor.struggle_of("ann", ann.link.client().clock.host_time(rig.now)) if ann.floor != null else null
	t.check(shown is Dictionary, "%s: the screen shows it" % tag)
	var wiped := func() -> bool:
		for le in rig.host.event_log:
			if str(le.e["type"]) == "wiped":
				return true
		return false
	t.check(not wiped.call(), "%s: not wiped while they struggle" % tag)
	var elapsed := 0.0
	while elapsed < 9.0 and w.webbed.has("ann"):
		if press and fmod(elapsed + 1e-6, 0.125) < 1.0 / 60.0:
			ann.link.client().struggle_press()
		WalkNet._settle(rig, 1.0 / 60.0)
		elapsed += 1.0 / 60.0
	var p := Run._player_in(rig.host.state.players, "ann")
	if press:
		t.check(not w.webbed.has("ann") and p != null and p.status == &"ok", "%s: torn free, on their feet (%s)" % [tag, str(p.status) if p != null else "?"])
		t.check(not wiped.call(), "%s: the run goes on" % tag)
		WalkNet._settle(rig, 0.8)
		var feet := rig.host_body("ann")
		t.check(w.walk_clear(feet, feet), "%s: standing where a walker stands (%s)" % [tag, str(feet)])
		t.check(WalkNet.Rig.feet(ann).distance_to(feet) < 0.05, "%s: the screen agrees" % tag)
	else:
		WalkNet._settle(rig, 1.0)
		t.check(wiped.call(), "%s: no presses: the last one caught, the run is wiped as before" % tag)
	rig.close()
