# DOOR1, all aboard (sim/run.gd "All aboard"; net/host_rules.gd all_aboard, the last parameter; client/all_aboard_view.gd).
# The owner, 2 Dec: "We also need a way to close the elevator doors quicker when everyone is on the elevator". While the
# car is boarding, once everyone still in the run on the floor is aboard, the bell comes after lift.all_aboard seconds
# (5) instead of the rest of the boarding time. Checked here:
#   1. off by default (HostRules, a run made as before), on as the last parameter, on in the game's rooms (allaboard=0
#      switches it off), and copy() keeps it;
#   2. flag off nothing changes: all aboard, the bell at the full boarding time; and a run with the flag on but someone
#      outside the whole time has the same bell time and the same events, tick for tick, as the run with it off;
#   3. everyone aboard starts the short count and the bell comes at its end, for a crew of one, four and eight, and when
#      the last one boards late;
#   4. one player not aboard (on their feet outside; down; held in the web, "caught"; without a connection) and the
#      full time runs;
#   5. stepping out drops the count and puts the bell back to the normal time left (never later than with the rule
#      off), and boarding again starts a fresh count;
#   6. a hold pauses the count, and the hold's limit still ends the hold;
#   7. with less normal time left than the count, nothing changes; lift.all_aboard 0 is off;
#   8. players already out for the day ("out", "leftBehind") do not keep it from counting;
#   9. the wire carries the truth: the snapshot's bellLeft is the rules' time on a client, and the words on screen
#      count it ("ALL ABOARD. DOORS CLOSE IN 5"), only while everyone is aboard;
#  10. a few hundred seeded boardings (crews of 1 to 8, random steps in and out, holds, someone down, held, out or
#      gone): the bell is never later than with the rule off, nobody aboard is ever left out, and whenever the bell
#      came sooner than it would have, everyone still in the run was aboard.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const HostRules = preload("res://net/host_rules.gd")
const Places = preload("res://sim/places.gd")
const Entity = preload("res://sim/entity.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Protocol = preload("res://net/protocol.gd")
const AllAboardView = preload("res://client/all_aboard_view.gd")

const DT := 0.05
const EPS := 1e-6

static func ids(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("p%d" % i)
	return out

## A floor whose car has just opened its doors for boarding: `n` players, the car waits and downs on (as in the game's
## rooms), all aboard on when `on`, the tuning `given` (a down lasts 60 s so a down player stays down), the resident
## parked.
static func rig(seed: String, n: int, on: bool, given: Dictionary = {}) -> Run.RunState:
	var rules := HostRules.new(true, 1, Places.FULL, false, false, true, false, false, true, true, true)
	var s := rules.prepare(Run.create_run(seed, ids(n), Places.FULL))
	if on:
		s = Run.with_all_aboard(s)
	var g := {&"down.time": 60.0}
	g.merge(given, true)
	s = Run.with_tuning(s, g)
	s = s.copy()
	s.orderly = HostRules.parked_orderly(s)
	s.phase = &"boarding"
	s.timer = 0.0
	s.call = null
	s.bell_left = Run.board_time(s)
	s.hold_left = Run.hold_limit(s)
	s.held = false
	return s

## Sets player `id`'s status: "down" through the rules' own _go_down, anything else as it is.
static func set_status(s0: Run.RunState, id: String, status: StringName) -> Run.RunState:
	var s := s0.copy()
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	for k in players.size():
		if players[k].id != id:
			continue
		if status == &"down":
			var events: Array[Dictionary] = []
			Run._go_down(s, players, k, s.t, &"catch", events)
		else:
			var np := players[k].copy()
			np.status = status
			np.side = null
			players[k] = np
	s.players = players
	return s

## Where player number `i` stands: in the car (two to a row), or on the landing outside it.
static func spot(s: Run.RunState, i: int, inside: bool) -> Move.Body:
	if inside:
		return Run.car_body(s.car, 0.9 + 0.45 * float(i / 2), -0.7 if i % 2 == 0 else 0.7)
	return Run.car_body(s.car, -1.3, -0.45 + 0.13 * float(i % 8))

## The inputs for one tick: `want` id -> "in" (the default), "out", "hold" (in, holding the doors) or "gone" (no input).
static func inputs(s: Run.RunState, want: Dictionary) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	for i in s.players.size():
		var id := s.players[i].id
		var w := str(want.get(id, "in"))
		if w == "gone":
			continue
		var inp := Run.PlayerInput.make(id, spot(s, i, w != "out"), 1.65, Entity.yaw_toward(s.car.in_x, s.car.in_z), 0.0, 90.0, 70.0)
		inp.hold_doors = w == "hold"
		out.append(inp)
	return out

## One boarding to its bell: what happened.
class Rec:
	## Seconds from the doors opening to the bell (-1: none within the limit).
	var bell_at := -1.0
	## When the short count first started (-1: never).
	var rush_at := -1.0
	## bell_left after every tick, and whether everyone still in the run was aboard on it.
	var lefts := PackedFloat64Array()
	var all_in: Array[bool] = []
	## Every event, and at the bell: who was left out, who was aboard, and the state.
	var events: Array[Dictionary] = []
	var left_out: Dictionary = {}
	var aboard: Array = []
	var state: Run.RunState = null

## Steps `s` with `plan` (seconds since the doors opened -> the `want` of inputs()) until the bell, at most `limit` s.
static func board(s0: Run.RunState, plan: Callable, limit: float = 120.0) -> Rec:
	var rec := Rec.new()
	var s := s0
	var t0 := s.t
	for _k in roundi(limit / DT):
		var want: Dictionary = plan.call(s.t - t0)
		var inp := inputs(s, want)
		var r := Run.step_run(s, inp, DT)
		s = r.state
		var input_of := {}
		for i in inp:
			input_of[i.id] = i
		rec.lefts.append(s.bell_left)
		rec.all_in.append(Run.everyone_aboard(s.players, input_of))
		if s.rush and rec.rush_at < 0.0:
			rec.rush_at = s.t - t0
		for e in r.events:
			rec.events.append(e)
			if e["type"] == "bell" and rec.bell_at < 0.0:
				rec.bell_at = s.t - t0
		for e in r.events:
			if e["type"] == "doorsClosed":
				rec.aboard = e["aboard"]
		if rec.bell_at >= 0.0:
			rec.left_out = s.left_out
			rec.state = s
			return rec
	rec.state = s
	return rec

## Seconds from the doors opening to the bell for `plan`.
static func bell_after(s: Run.RunState, plan: Callable) -> float:
	return board(s, plan).bell_at

static func near(a: float, b: float, slack: float = DT + EPS) -> bool:
	return absf(a - b) <= slack

## The number of HostRules._init's parameters, and the name of its last.
## [the parameter count up to and including all_aboard_, its name]: MOVE1 added leaps_ after it.
static func init_args() -> Array:
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			var args: Array = m["args"]
			# RC1 added rec_pct_, resume_floors_ and shop_cabinet_ after clinic_once_ (tests/test_rc1_flags.gd checks
			# that tail): the list as it stood, up to OC1's clinic_once_.
			var cut := args.size()
			for k in args.size():
				if str((args[k] as Dictionary)["name"]) == "clinic_once_":
					cut = k + 1
			args = args.slice(0, cut)
			for k in args.size():
				if str((args[k] as Dictionary)["name"]) == "all_aboard_":
					return [k + 1, "all_aboard_", str((args[args.size() - 1] as Dictionary)["name"])]
	return [0, "", ""]

# ---------------------------------------------------------------------------------------------
# 1. The flag.

func test_off_by_default_and_on_in_the_rooms(t: T) -> void:
	t.check(not HostRules.new(true, 1).all_aboard, "HostRules: off unless asked")
	t.check(not Run.create_run("door1", ids(2)).all_aboard, "a run made as before: off")
	var a := init_args()
	t.eq(a[1], "all_aboard_", "all_aboard_ is a parameter of HostRules._init")
	t.eq(a[2], "clinic_once_", "followed by MOVE1's leaps_, T6C's door_time_ and OC1's clinic_once_, the last")
	var args: Array = [true, 1, Places.FULL]
	while args.size() < int(a[0]) - 1:
		args.append(false)
	args.append(true)
	var rules: HostRules = Callable(HostRules, "new").callv(args)
	t.check(rules.all_aboard, "passed by position as the last parameter: on")
	var s := rules.prepare(Run.create_run("door1", ids(2), Places.FULL))
	t.check(s.all_aboard, "asked for: the prepared run has it")
	args[args.size() - 1] = false
	t.check(not (Callable(HostRules, "new").callv(args) as HostRules).all_aboard, "false in the same place: off")
	t.check(Run.with_all_aboard(Run.create_run("door1", ids(2))).copy().all_aboard, "copy() keeps it")
	var rushed := Run.with_all_aboard(Run.create_run("door1", ids(2)))
	rushed.rush = true
	rushed.board_left = 12.5
	var c := rushed.copy()
	t.check(c.rush and c.board_left == 12.5, "copy() keeps the running count and the time behind it")
	t.check(HostRules.all_aboard_by_arg(), "no allaboard=0 on this command line: the rooms ask for it")
	HostRules.test_off = ["allaboard"] as Array[String]
	t.check(not HostRules.all_aboard_by_arg(), "allaboard=0: off")
	HostRules.test_off = [] as Array[String]
	for f: String in ["res://server/room.gd", "res://net/local_room.gd"]:
		var src := FileAccess.get_file_as_string(f)
		var at := src.find("HostRules.all_aboard_by_arg()")
		t.check(at > 0 and at > src.find("HostRules.terminal_by_arg()") and at < src.find("HostRules.leaps_by_arg()"), "%s passes it, after the terminal, before the hop" % f)

# ---------------------------------------------------------------------------------------------
# 2. Off, nothing changes.

func test_flag_off_changes_nothing(t: T) -> void:
	for n: int in [1, 4]:
		var off := board(rig("door1-off", n, false), func(_tt: float) -> Dictionary: return {})
		var full := Run.board_time(rig("door1-off", n, false))
		t.check(near(off.bell_at, full), "crew of %d, off, all aboard: the bell at the full %.0f s (%.2f)" % [n, full, off.bell_at])
		t.check(off.rush_at < 0.0, "crew of %d, off: no count ever starts" % n)
	# On with someone outside the whole time is the run with it off, tick for tick.
	var plan := func(tt: float) -> Dictionary: return {"p2": "out"} if tt < 100.0 else {}
	var hold := func(tt: float) -> Dictionary:
		var w := {"p2": "out"}
		if tt > 4.0 and tt < 9.0:
			w["p0"] = "hold"
		return w
	for p: Callable in [plan, hold]:
		var a := board(rig("door1-same", 4, false), p)
		var b := board(rig("door1-same", 4, true), p)
		t.check(a.bell_at > 0.0 and a.bell_at == b.bell_at, "someone outside: the bell at %.2f s off and %.2f s on" % [a.bell_at, b.bell_at])
		t.check(a.lefts == b.lefts, "someone outside: bell_left the same on every tick")
		t.check(str(a.events) == str(b.events), "someone outside: the same events")
		t.check(a.left_out == b.left_out and a.left_out.has("p2"), "and p2 is left out either way: %s" % str(b.left_out))

# ---------------------------------------------------------------------------------------------
# 3. All aboard: the short count.

func test_all_aboard_starts_the_count(t: T) -> void:
	var lines: Array[String] = []
	for n: int in [1, 4, 8]:
		var r := board(rig("door1-crew", n, true), func(_tt: float) -> Dictionary: return {})
		t.check(near(r.rush_at, DT), "crew of %d aboard as the doors open: the count starts on the first tick (%.2f)" % [n, r.rush_at])
		t.check(near(r.lefts[0], Run.ALL_ABOARD_COUNT), "crew of %d: %.2f s to the bell when it starts" % [n, r.lefts[0]])
		t.check(near(r.bell_at, Run.ALL_ABOARD_COUNT + DT), "crew of %d: the bell at the count's end (%.2f s)" % [n, r.bell_at])
		t.eq(r.aboard.size(), n, "crew of %d: everyone rides" % n)
		t.check(r.left_out.is_empty(), "crew of %d: nobody left out" % n)
		lines.append("%d: %.2f s" % [n, r.bell_at])
	# The last one boards 12 s in: the bell 5 s after that.
	var late := board(rig("door1-late", 4, true), func(tt: float) -> Dictionary: return {"p3": "out"} if tt < 12.0 else {})
	t.check(near(late.rush_at, 12.0 + DT), "the last aboard at 12 s: the count starts then (%.2f)" % late.rush_at)
	t.check(near(late.bell_at, 17.0 + DT, 2.0 * DT), "and the bell 5 s later (%.2f)" % late.bell_at)
	t.check(late.left_out.is_empty(), "nobody left out")
	t.note("all aboard from the doors opening, the bell after: %s; the last aboard at 12 s, the bell at %.2f s" % [", ".join(lines), late.bell_at])

# ---------------------------------------------------------------------------------------------
# 4. Anyone still in the run not aboard: the full time.

func test_one_not_aboard_and_the_full_time_runs(t: T) -> void:
	var full := Run.board_time(rig("door1-one", 4, true))
	var cases := {
		"on their feet outside": [&"ok", "out"],
		"down outside": [&"down", "out"],
		"down in the car": [&"down", "in"],
		"held in the web (caught)": [&"caught", "out"],
		"without a connection, outside": [&"ok", "gone"],
		"without a connection, in the car": [&"ok", "gone_in"],
	}
	for what: String in cases:
		var c: Array = cases[what]
		var s := set_status(rig("door1-one", 4, true), "p3", c[0])
		var how: String = c[1]
		if how == "gone_in":
			# Was aboard, then lost their connection: still in the car, no input.
			var np := s.players[3].copy()
			np.body = spot(s, 3, true)
			np.aboard = true
			var ps: Array[Run.RunPlayer] = s.players.duplicate()
			ps[3] = np
			s = s.copy()
			s.players = ps
			how = "gone"
		var r := board(s, func(_tt: float) -> Dictionary: return {"p3": how})
		t.check(r.rush_at < 0.0, "%s: no count starts" % what)
		t.check(near(r.bell_at, full), "%s: the bell at the full %.0f s (%.2f)" % [what, full, r.bell_at])

# ---------------------------------------------------------------------------------------------
# 5. Stepping out.

func test_stepping_out_puts_the_bell_back(t: T) -> void:
	var plan := func(tt: float) -> Dictionary:
		if tt >= 3.0 and tt < 10.0:
			return {"p1": "out"}
		return {}
	var on := board(rig("door1-step", 4, true), plan)
	var off := board(rig("door1-step", 4, false), plan)
	var k := roundi(3.0 / DT)
	t.check(near(on.lefts[k - 2], Run.ALL_ABOARD_COUNT - 3.0 + 2.0 * DT, 2.0 * DT), "counting down before the step: %.2f" % on.lefts[k - 2])
	t.check(near(on.lefts[k + 1], off.lefts[k + 1], EPS), "stepped out: the bell back where it would have been (%.2f, normal %.2f)" % [on.lefts[k + 1], off.lefts[k + 1]])
	var later := false
	for i in mini(on.lefts.size(), off.lefts.size()):
		if on.lefts[i] > off.lefts[i] + EPS:
			later = true
	t.check(not later, "never later than the normal time on any tick")
	t.check(near(on.bell_at, 10.0 + Run.ALL_ABOARD_COUNT + DT, 2.0 * DT), "aboard again at 10 s: a fresh count, the bell at %.2f" % on.bell_at)
	t.check(on.left_out.is_empty(), "nobody left out")
	# Stepping out on the count's last tick: the bell does not ring on the one outside.
	var last := func(tt: float) -> Dictionary: return {"p2": "out"} if tt >= Run.ALL_ABOARD_COUNT - DT * 0.5 else {}
	var r := board(rig("door1-step", 4, true), last)
	t.check(r.bell_at > Run.ALL_ABOARD_COUNT + 1.0 and r.left_out.has("p2"), "out on the last tick: the normal bell (%.2f), not the count's" % r.bell_at)
	var normal := board(rig("door1-step", 4, false), last)
	t.check(r.bell_at == normal.bell_at, "the same as with the rule off (%.2f)" % normal.bell_at)

# ---------------------------------------------------------------------------------------------
# 6. Holding.

func test_a_hold_pauses_the_count(t: T) -> void:
	var held := board(rig("door1-hold", 4, true), func(tt: float) -> Dictionary: return {"p0": "hold"} if tt >= 1.0 and tt < 4.0 else {})
	t.check(near(held.bell_at, Run.ALL_ABOARD_COUNT + 3.0 + DT, 2.0 * DT), "held 3 s: the bell at %.2f" % held.bell_at)
	var ever := board(rig("door1-hold", 4, true), func(_tt: float) -> Dictionary: return {"p0": "hold"})
	var limit := Run.hold_limit(rig("door1-hold", 4, true))
	t.check(near(ever.bell_at, Run.ALL_ABOARD_COUNT + limit + DT, 2.0 * DT), "held throughout: the hold's limit (%.0f s) ends it, the bell at %.2f" % [limit, ever.bell_at])
	t.check(ever.state.hold_left <= EPS, "the hold used up")
	# Held with someone outside, then they board: the count starts and is paused while held.
	var mixed := board(rig("door1-hold", 4, true), func(tt: float) -> Dictionary:
		var w := {}
		if tt < 6.0:
			w["p3"] = "out"
		if tt >= 5.0 and tt < 8.0:
			w["p0"] = "hold"
		return w)
	t.check(near(mixed.bell_at, 8.0 + Run.ALL_ABOARD_COUNT + DT, 2.0 * DT), "boarded during a hold: the count runs once it is let go (%.2f)" % mixed.bell_at)

# ---------------------------------------------------------------------------------------------
# 7. Little time left; the setting at 0.

func test_little_time_left_and_zero(t: T) -> void:
	var full := Run.board_time(rig("door1-few", 4, true))
	var plan := func(tt: float) -> Dictionary: return {"p0": "out"} if tt < full - 3.0 else {}
	var r := board(rig("door1-few", 4, true), plan)
	var o := board(rig("door1-few", 4, false), plan)
	t.check(r.rush_at < 0.0 and r.bell_at == o.bell_at and r.lefts == o.lefts, "aboard with 3 s left: nothing changes (%.2f, %.2f)" % [r.bell_at, o.bell_at])
	var zero := board(rig("door1-few", 4, true, {&"lift.all_aboard": 0.0}), func(_tt: float) -> Dictionary: return {})
	t.check(zero.rush_at < 0.0 and near(zero.bell_at, full), "lift.all_aboard 0: off, the bell at %.2f" % zero.bell_at)
	var ten := board(rig("door1-few", 4, true, {&"lift.all_aboard": 10.0}), func(_tt: float) -> Dictionary: return {})
	t.check(near(ten.bell_at, 10.0 + DT), "lift.all_aboard 10: the bell at %.2f" % ten.bell_at)

# ---------------------------------------------------------------------------------------------
# 8. Those already out.

func test_those_already_out_do_not_count(t: T) -> void:
	var s := set_status(rig("door1-out", 4, true), "p2", &"out")
	s = set_status(s, "p3", &"leftBehind")
	var r := board(s, func(_tt: float) -> Dictionary: return {"p2": "out", "p3": "out"})
	t.check(near(r.bell_at, Run.ALL_ABOARD_COUNT + DT), "two out for the day on the landing: the count runs (%.2f)" % r.bell_at)
	t.eq(r.aboard.size(), 2, "the two aboard ride")
	var gone := set_status(rig("door1-out", 4, true), "p3", &"out")
	var g := board(gone, func(_tt: float) -> Dictionary: return {"p3": "gone"})
	t.check(near(g.bell_at, Run.ALL_ABOARD_COUNT + DT), "out and without a connection: the count runs (%.2f)" % g.bell_at)

# ---------------------------------------------------------------------------------------------
# 9. On screen and on the wire.

static func _snap(s: Run.RunState, active: Dictionary) -> Dictionary:
	var players: Array = []
	for p in s.players:
		players.append({"id": p.id, "status": String(p.status), "active": active.has(p.id), "aboard": p.aboard})
	return {"phase": String(s.phase), "bellLeft": s.bell_left, "held": s.held, "players": players}

func test_the_screen_tells_the_truth(t: T) -> void:
	var s := rig("door1-wire", 2, true)
	var everyone := {"p0": true, "p1": true}
	var r := Run.step_run(s, inputs(s, {}), DT)
	s = r.state
	for _k in roundi(1.3 / DT):
		s = Run.step_run(s, inputs(s, {}), DT).state
	t.check(s.rush, "the count is running")
	var shown := AllAboardView.text(_snap(s, everyone))
	t.eq(shown, "ALL ABOARD. DOORS CLOSE IN %d" % ceili(s.bell_left - EPS), "the words count the rules' time (%.2f s)" % s.bell_left)
	t.check(shown.ends_with(" 4"), "1.35 s into a 5 s count: 4 (%s)" % shown)
	# Over the wire, as a second client gets it: the welcome's world carries the same bellLeft.
	var w := _snap(s, everyone)
	var enc := Protocol.q2(s.bell_left)
	t.check(absf(float(enc) - s.bell_left) < 0.006, "the wire's bellLeft %.3f is the rules' %.3f" % [float(enc), s.bell_left])
	w["bellLeft"] = float(enc)
	t.eq(AllAboardView.text(w), shown, "and a client shows the same words from it")
	# Held, outside, orientation, before boarding: honest or nothing.
	var held := _snap(s, everyone)
	held["held"] = true
	t.eq(AllAboardView.text(held), "ALL ABOARD. DOORS HELD", "held: the words say so")
	var out := Run.step_run(s, inputs(s, {"p1": "out"}), DT).state
	t.check(not out.rush, "p1 stepped out: the count dropped")
	t.eq(AllAboardView.text(_snap(out, everyone)), "", "and the words go")
	var down := set_status(s, "p1", &"down")
	t.eq(AllAboardView.text(_snap(down, everyone)), "", "someone down: nothing")
	t.eq(AllAboardView.text(_snap(s, {"p0": true})), "", "someone without a connection: nothing")
	var gone := set_status(s, "p1", &"out")
	t.eq(AllAboardView.text(_snap(gone, everyone)), "ALL ABOARD. DOORS CLOSE IN %d" % ceili(s.bell_left - EPS), "someone out for the day: still all aboard")
	t.eq(AllAboardView.text(_snap(s, everyone), true), "", "not on the orientation car")
	var away := _snap(s, everyone)
	away["phase"] = "riding"
	t.eq(AllAboardView.text(away), "", "not once the car has gone")
	t.eq(AllAboardView.text(null), "", "nothing before a snapshot")

# ---------------------------------------------------------------------------------------------
# 10. A few hundred seeded boardings.

## A random boarding script for `n` players from `rng`: each player steps in and out at random moments, one may hold
## for a while, one may be gone (no connection) for a stretch.
static func random_plan(seed: String, n: int) -> Callable:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed)
	var swaps := {}
	for i in n:
		var times: Array[float] = []
		var at := rng.randf_range(0.0, 8.0) if rng.randf() < 0.6 else 0.0
		while at < 40.0 and times.size() < 6:
			times.append(at)
			at += rng.randf_range(0.5, 14.0)
		swaps["p%d" % i] = [times, rng.randf() < 0.5]
	var hold_from := rng.randf_range(0.0, 25.0)
	var hold_len := rng.randf_range(0.0, 20.0) if rng.randf() < 0.4 else 0.0
	var gone_id := "p%d" % rng.randi_range(0, n - 1) if rng.randf() < 0.15 else ""
	var gone_from := rng.randf_range(0.0, 20.0)
	return func(tt: float) -> Dictionary:
		var w := {}
		for id: String in swaps:
			var times: Array[float] = swaps[id][0]
			var inside: bool = swaps[id][1]
			for x in times:
				if tt >= x:
					inside = not inside
			w[id] = "in" if inside else "out"
		if hold_len > 0.0 and tt >= hold_from and tt < hold_from + hold_len and w["p0"] == "in":
			w["p0"] = "hold"
		if gone_id != "" and tt >= gone_from and tt < gone_from + 8.0:
			w[gone_id] = "gone"
		return w

func test_seeded_boardings(t: T) -> void:
	var runs := 60 if t.quick else 300
	var sooner := 0
	var counted := 0
	for k in runs:
		var seed := "door1-prop-%d" % k
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(seed + ":crew")
		var n := rng.randi_range(1, 8)
		var plan := random_plan(seed, n)
		var a := rig(seed, n, false)
		var b := rig(seed, n, true)
		# Someone down, held or already out, now and then.
		if n > 1 and rng.randf() < 0.3:
			var st: StringName = [&"down", &"caught", &"out", &"leftBehind"][rng.randi_range(0, 3)]
			a = set_status(a, "p%d" % (n - 1), st)
			b = set_status(b, "p%d" % (n - 1), st)
		var off := board(a, plan)
		var on := board(b, plan)
		if not t.check(off.bell_at > 0.0 and on.bell_at > 0.0, "%s: both bells rang (%.2f, %.2f)" % [seed, off.bell_at, on.bell_at]):
			continue
		var m := mini(on.lefts.size(), off.lefts.size())
		var bad := -1
		var unjust := -1
		for i in m:
			if on.lefts[i] > off.lefts[i] + EPS:
				bad = i
				break
			if on.lefts[i] < off.lefts[i] - EPS and not on.all_in[i]:
				unjust = i
				break
		t.check(bad < 0, "%s: the bell never later than with the rule off (tick %d)" % [seed, bad])
		t.check(unjust < 0, "%s: the bell is only ever sooner than normal with everyone aboard (tick %d)" % [seed, unjust])
		t.check(on.bell_at <= off.bell_at + EPS, "%s: the bell at %.2f, never after %.2f" % [seed, on.bell_at, off.bell_at])
		for id: String in on.aboard:
			t.check(not on.left_out.has(id), "%s: %s was aboard and is not left out" % [seed, id])
		if on.bell_at < off.bell_at - EPS:
			sooner += 1
			t.check(on.all_in[on.all_in.size() - 1], "%s: the bell came sooner (%.2f < %.2f) only with everyone still in the run aboard" % [seed, on.bell_at, off.bell_at])
			t.check(on.left_out == b.left_out, "%s: nobody left out by a sooner bell (%s)" % [seed, str(on.left_out)])
		else:
			t.check(on.bell_at == off.bell_at and on.left_out == off.left_out, "%s: no sooner bell, the same bell and the same left out" % seed)
		if on.rush_at >= 0.0:
			counted += 1
	t.check(sooner > runs / 10, "a fair share rang sooner (%d of %d)" % [sooner, runs])
	t.note("%d seeded boardings: the count started in %d, the bell sooner in %d" % [runs, counted, sooner])
