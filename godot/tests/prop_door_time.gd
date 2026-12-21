# T6C, the lift's doors take time to close (sim/run.gd "The doors take time"; net/host_rules.gd door_time, the last
# parameter; net/session.gd doors_drawn_open; client/all_aboard_view.gd). When the boarding time runs out the bell rings
# and the doors start to close; they shut lift.close seconds later (1.5). Checked here:
#   1. off by default (HostRules, a run made as before), on as the last parameter, on in the game's rooms (doortime=0
#      switches it off), copy() keeps it;
#   2. off nothing changes: no "doorsClosing", the bell and the shut on one tick; and with the flag on but lift.close 0
#      every tick, event and left-out player is the run with it off, for several boarding plans;
#   3. on: "doorsClosing" as the boarding time runs out, the doors open in the rules and the phase "boarding" until
#      lift.close later, then the bell's count, "bell", "doorsClosed" and the ride, once each, in that order;
#   4. the votes are frozen at the bell (crossing sides while the doors close changes nothing) and a hold does nothing;
#   5. a late runner who gets into the car while the doors close rides (with the flag off the same runner is left out);
#      one who steps out while they close is left, by their own choice;
#   6. anyone on their feet in the doorway at the shut is taken in (just inside, aboard, listed in "pulledIn"), never
#      left out; someone clear of the door line, or down in the doorway, is not taken;
#   7. the same on the Hanging Ward's own lift (sim/run.gd _step_ward_lift with the Ward's car) and on the training car
#      nothing changes (its doors shut with its bell);
#   8. the screen: the doors are drawn shutting from the bell (bellLeft at or below zero while boarding), the words
#      "ALL ABOARD. DOORS CLOSE IN" go then, and with the rule off a snapshot never shows that;
#   9. a few hundred seeded boardings with random late runners and doorway stands: nobody in the car or the doorway at
#      the shut is ever left out, the shut is always lift.close after the bell, and nobody aboard at the bell is lost.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const HostRules = preload("res://net/host_rules.gd")
const Places = preload("res://sim/places.gd")
const Entity = preload("res://sim/entity.gd")
const Move = preload("res://sim/move.gd")
const Session = preload("res://net/session.gd")
const Host = preload("res://net/host.gd")
const AllAboard = preload("res://tests/prop_all_aboard.gd")
const AllAboardView = preload("res://client/all_aboard_view.gd")

const DT := 0.05
const EPS := 1e-6

## A boarding floor as the game's rooms have it (the car waits, downs, all aboard on), the doors' time on when `on`.
static func rig(seed: String, n: int, on: bool, given: Dictionary = {}) -> Run.RunState:
	var s := AllAboard.rig(seed, n, true, given)
	if on:
		s = Run.with_door_time(s)
	return s

## Where a player stands by want: "in" (the car), "out" (the landing, 1.3 m out), "door" (overlapping the door line,
## centre 0.1 m out), "near" (0.5 m out, clear of the door line), "swap" (in, on the other half of the car).
static func spot(s: Run.RunState, i: int, w: String) -> Move.Body:
	match w:
		"out", "gone":
			return AllAboard.spot(s, i, false)
		"door":
			return Run.car_body(s.car, -0.1, -0.2 + 0.1 * float(i % 4))
		"near":
			return Run.car_body(s.car, -0.5, 0.0)
		"swap":
			return Run.car_body(s.car, 0.9 + 0.45 * float(i / 2), 0.7 if i % 2 == 0 else -0.7)
	return AllAboard.spot(s, i, true)

## The inputs for one tick: `want` id -> "in" (default), "out", "door", "near", "swap", "hold" (in, holding) or "gone".
static func inputs(s: Run.RunState, want: Dictionary) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	for i in s.players.size():
		var id := s.players[i].id
		var w := str(want.get(id, "in"))
		if w == "gone":
			continue
		var inp := Run.PlayerInput.make(id, spot(s, i, "in" if w == "hold" else w), 1.65, Entity.yaw_toward(s.car.in_x, s.car.in_z), 0.0, 90.0, 70.0)
		inp.hold_doors = w == "hold"
		out.append(inp)
	return out

## One boarding to its shut.
class Rec:
	var closing_at := -1.0   # seconds from the doors opening to "doorsClosing" (-1: none)
	var bell_at := -1.0      # ... to "bell"
	var shut_at := -1.0      # ... to "doorsClosed"
	var events: Array[Dictionary] = []
	var lefts := PackedFloat64Array()
	var aboard: Array = []
	var pulled: Dictionary = {}
	var bell: Dictionary = {}
	var left_out: Dictionary = {}
	var state: Run.RunState = null
	## Per tick: phase, doors open in the rules, closing.
	var phases: Array[String] = []
	var open: Array[bool] = []

static func board(s0: Run.RunState, plan: Callable, limit: float = 120.0) -> Rec:
	var rec := Rec.new()
	var s := s0
	var t0 := s.t
	for _k in roundi(limit / DT):
		var want: Dictionary = plan.call(s.t - t0)
		var r := Run.step_run(s, inputs(s, want), DT)
		s = r.state
		rec.lefts.append(s.bell_left)
		rec.phases.append(String(s.phase))
		rec.open.append(Run.doors_open(s))
		for e in r.events:
			rec.events.append(e)
			match str(e["type"]):
				"doorsClosing":
					rec.closing_at = s.t - t0
				"bell":
					rec.bell_at = s.t - t0
					rec.bell = e
				"doorsClosed":
					rec.shut_at = s.t - t0
					rec.aboard = e["aboard"]
					rec.pulled = e.get("pulledIn", {})
		if rec.shut_at >= 0.0:
			rec.left_out = s.left_out
			rec.state = s
			return rec
	rec.state = s
	return rec

## Seconds from the bell starting the doors (or the bell itself, with no closing) to the shut.
static func shut_after_bell(s: Run.RunState, plan: Callable) -> float:
	var r := board(s, plan)
	return r.shut_at - (r.closing_at if r.closing_at >= 0.0 else r.bell_at)

## The events as text, with object ids (a summary's) left out.
static func plain(events: Array[Dictionary]) -> String:
	var re := RegEx.create_from_string("#-?[0-9]+")
	return re.sub(str(events), "#", true)

static func near(a: float, b: float, slack: float = DT + EPS) -> bool:
	return absf(a - b) <= slack

static func types(r: Rec) -> Array[String]:
	var out: Array[String] = []
	for e in r.events:
		var ty := str(e["type"])
		if ty in ["doorsClosing", "bell", "doorsClosed", "carLeft", "voteChanged", "holdChanged"]:
			out.append(ty)
	return out

## [HostRules._init's parameter count, its last parameter's name, the one before it].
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
			return [args.size(), str((args[args.size() - 1] as Dictionary)["name"]), str((args[args.size() - 2] as Dictionary)["name"]), str((args[args.size() - 3] as Dictionary)["name"])]
	return [0, "", "", ""]

# ---------------------------------------------------------------------------------------------
# 1. The flag.

func test_off_by_default_and_on_in_the_rooms(t: T) -> void:
	t.check(not HostRules.new(true, 1).door_time, "HostRules: off unless asked")
	t.check(not Run.create_run("t6c", AllAboard.ids(2)).door_time, "a run made as before: off")
	var a := init_args()
	t.eq(a[1], "clinic_once_", "HostRules._init's parameters up to OC1's clinic_once_ end with it (RC1's flags follow it: test_rc1_flags)")
	t.eq(a[2], "door_time_", "door_time_ right before it")
	t.eq(a[3], "leaps_", "right after MOVE1's leaps_")
	var args: Array = [true, 1, Places.FULL]
	while args.size() < int(a[0]) - 2:
		args.append(false)
	args.append(true)
	args.append(false)
	var rules: HostRules = Callable(HostRules, "new").callv(args)
	var s := rules.prepare(Run.create_run("t6c", AllAboard.ids(2), Places.FULL))
	t.check(rules.door_time and s.door_time, "passed by position, the last but one: the prepared run has it")
	t.check(not s.closing, "and no doors closing yet")
	args[args.size() - 2] = false
	t.check(not (Callable(HostRules, "new").callv(args) as HostRules).door_time, "false in the same place: off")
	var c := Run.with_door_time(Run.create_run("t6c", AllAboard.ids(2)))
	c.closing = true
	t.check(c.copy().door_time and c.copy().closing, "copy() keeps the flag and the doors closing")
	t.check(HostRules.door_time_by_arg(), "no doortime=0 on this command line: the rooms ask for it")
	HostRules.test_off = ["doortime"] as Array[String]
	t.check(not HostRules.door_time_by_arg(), "doortime=0: off")
	HostRules.test_off = [] as Array[String]
	for f: String in ["res://server/room.gd", "res://net/local_room.gd"]:
		var src := FileAccess.get_file_as_string(f)
		var at := src.find("HostRules.door_time_by_arg()")
		t.check(at > 0 and at > src.find("HostRules.leaps_by_arg()"), "%s passes it, after the hop" % f)

# ---------------------------------------------------------------------------------------------
# 2. Off, nothing changes.

static func plans() -> Dictionary:
	return {
		"all aboard": func(_tt: float) -> Dictionary: return {},
		"one outside throughout": func(_tt: float) -> Dictionary: return {"p2": "out"},
		"one in the doorway throughout": func(_tt: float) -> Dictionary: return {"p1": "door"},
		"steps in and out": func(tt: float) -> Dictionary: return {"p1": "out"} if tt >= 2.0 and tt < 9.0 else {},
		"held a while, one outside": func(tt: float) -> Dictionary:
			var w := {"p3": "out"}
			if tt > 4.0 and tt < 9.0:
				w["p0"] = "hold"
			return w,
		"swaps sides late": func(tt: float) -> Dictionary: return {"p0": "swap"} if tt >= 4.9 else {"p3": "out"} if tt < 1.0 else {},
	}

func test_flag_off_changes_nothing(t: T) -> void:
	var ps := plans()
	for name: String in ps:
		var off := board(rig("t6c-off", 4, false), ps[name])
		var zero := board(rig("t6c-off", 4, true, {&"lift.close": 0.0}), ps[name])
		t.check(off.closing_at < 0.0 and off.bell_at > 0.0 and off.bell_at == off.shut_at, "%s, off: no doors closing, the bell and the shut on one tick (%.2f)" % [name, off.bell_at])
		t.check(not ("doorsClosing" in types(off)), "%s, off: no doorsClosing event" % name)
		t.check(off.pulled.is_empty(), "%s, off: nobody taken in" % name)
		t.check(zero.lefts == off.lefts and plain(zero.events) == plain(off.events) and zero.left_out == off.left_out and zero.phases == off.phases,
			"%s: on with lift.close 0 is the run with it off, tick for tick" % name)
	# Off, someone in the doorway at the bell is pushed by nothing and left out, as today.
	var door_off := board(rig("t6c-off", 2, false), func(_tt: float) -> Dictionary: return {"p1": "door"})
	t.check(door_off.left_out.has("p1"), "off: one in the doorway at the bell is left out, as before")

# ---------------------------------------------------------------------------------------------
# 3. On: the bell starts the doors; they shut later.

func test_the_bell_starts_the_doors_and_they_shut_later(t: T) -> void:
	var lines: Array[String] = []
	for n: int in [1, 4, 8]:
		var r := board(rig("t6c-on", n, true), func(_tt: float) -> Dictionary: return {})
		t.check(near(r.closing_at, Run.ALL_ABOARD_COUNT + DT), "crew of %d: the doors start closing as the count ends (%.2f)" % [n, r.closing_at])
		t.check(near(r.shut_at - r.closing_at, Run.DOOR_CLOSE_TIME), "crew of %d: shut %.2f s later (lift.close %.1f)" % [n, r.shut_at - r.closing_at, Run.DOOR_CLOSE_TIME])
		t.check(r.bell_at == r.shut_at, "crew of %d: the bell's count is made at the shut" % n)
		t.eq(str(types(r).filter(func(x: String) -> bool: return x != "voteChanged").slice(0, 3)), str(["doorsClosing", "bell", "doorsClosed"]), "crew of %d: the order of the events" % n)
		var k0 := roundi(r.closing_at / DT) - 1
		var k1 := roundi(r.shut_at / DT) - 1
		var stays := true
		for k in range(k0, k1):
			stays = stays and r.phases[k] == "boarding" and r.open[k]
		t.check(stays, "crew of %d: boarding, the doors open in the rules, while they close" % n)
		t.check(r.lefts[k1 - 1] < 0.0 and r.lefts[k0] <= EPS, "crew of %d: bell_left runs on below zero (%.2f)" % [n, r.lefts[k1 - 1]])
		t.check(r.phases[k1] != "boarding" and not r.open[k1], "crew of %d: the doors shut and the car goes (%s)" % [n, r.phases[k1]])
		t.eq(r.aboard.size(), n, "crew of %d: everyone rides" % n)
		t.check(not r.state.closing, "crew of %d: nothing left closing" % n)
		lines.append("%d: closing %.2f, shut %.2f" % [n, r.closing_at, r.shut_at])
	# With someone outside the full boarding time runs first.
	var full := Run.board_time(rig("t6c-on", 4, true))
	var r2 := board(rig("t6c-on", 4, true), func(_tt: float) -> Dictionary: return {"p3": "out"})
	t.check(near(r2.closing_at, full) and near(r2.shut_at, full + Run.DOOR_CLOSE_TIME), "one outside: closing at %.2f (full %.0f), shut at %.2f" % [r2.closing_at, full, r2.shut_at])
	t.check(r2.left_out.has("p3"), "and the one who stayed out is left out")
	t.note("the doors' closing: %s" % "; ".join(lines))

# ---------------------------------------------------------------------------------------------
# 4. Votes frozen at the bell; no hold while the doors close.

func test_votes_frozen_and_no_hold(t: T) -> void:
	var s := rig("t6c-vote", 4, true)
	var calm := board(s, func(_tt: float) -> Dictionary: return {})
	var swap := board(s, func(tt: float) -> Dictionary: return {"p0": "swap", "p1": "swap", "p2": "swap"} if tt >= Run.ALL_ABOARD_COUNT + 2.0 * DT else {})
	t.check(calm.bell.has("bank") and int(swap.bell["bank"]) == int(calm.bell["bank"]) and int(swap.bell["down"]) == int(calm.bell["down"]),
		"three crossed sides while the doors closed: the count is the bell's (%s against %s)" % [str(swap.bell), str(calm.bell)])
	t.check(not ("voteChanged" in types(swap).slice(types(swap).find("doorsClosing"))), "no vote changes after the doors start closing")
	var before := board(s, func(tt: float) -> Dictionary: return {"p0": "swap", "p1": "swap", "p2": "swap"} if tt >= Run.ALL_ABOARD_COUNT - 1.0 else {})
	t.check(str(before.bell) != str(calm.bell), "crossing before the bell does change it (%s)" % str(before.bell))
	var held := board(s, func(tt: float) -> Dictionary: return {"p0": "hold"} if tt >= Run.ALL_ABOARD_COUNT + 2.0 * DT else {})
	t.check(near(held.shut_at, calm.shut_at, EPS) and not ("holdChanged" in types(held)), "a hold while the doors close does nothing: shut at %.2f (%.2f)" % [held.shut_at, calm.shut_at])

# ---------------------------------------------------------------------------------------------
# 5. A late runner; one who steps out.

func test_a_late_runner_rides(t: T) -> void:
	var full := Run.board_time(rig("t6c-late", 2, true))
	var late := func(tt: float) -> Dictionary: return {"p1": "out"} if tt < full + 0.6 else {}
	var on := board(rig("t6c-late", 2, true), late)
	t.check(on.aboard.has("p1") and not on.left_out.has("p1"), "in 0.6 s after the bell: rides (aboard %s)" % str(on.aboard))
	var off := board(rig("t6c-late", 2, false), late)
	t.check(off.left_out.has("p1"), "with the rule off the same runner is left out")
	var quit := board(rig("t6c-late", 2, true), func(tt: float) -> Dictionary: return {"p1": "out"} if tt >= Run.ALL_ABOARD_COUNT + 0.5 else {})
	t.check(quit.left_out.has("p1") and not quit.aboard.has("p1"), "stepped well out while the doors closed: left, by choice")
	t.eq(str(quit.aboard), str(["p0"]), "the one who stayed rides")

# ---------------------------------------------------------------------------------------------
# 6. The doorway at the shut.

func test_the_doorway_is_taken_in(t: T) -> void:
	var full := Run.board_time(rig("t6c-door", 3, true))
	var r := board(rig("t6c-door", 3, true), func(tt: float) -> Dictionary: return {"p1": "door", "p2": "door"} if tt >= 1.0 else {"p1": "out", "p2": "out"})
	t.check(near(r.closing_at, full), "two in the doorway: they are not aboard, the full time runs (%.2f)" % r.closing_at)
	t.check(r.pulled.has("p1") and r.pulled.has("p2"), "both taken in at the shut (%s)" % str(r.pulled.keys()))
	t.check(r.aboard.has("p1") and r.aboard.has("p2") and r.left_out.is_empty(), "both ride; nobody left out")
	for id: String in r.pulled:
		var b: Move.Body = r.pulled[id]
		t.check(Run.in_car(r.state.car, b), "%s is put just inside the car" % id)
	# The host places them where the rules put them (net/host.gd door_placements on "doorsClosed").
	var closed: Dictionary = {}
	for e in r.events:
		if e["type"] == "doorsClosed":
			closed = e
	var moved := Host.door_placements(closed)
	t.check(moved.has("p1") and moved.has("p2") and moved["p1"] == r.pulled["p1"], "the host places those taken in (%s)" % str(moved.keys()))
	t.check(Host.door_placements({"pushedOut": {"x": r.pulled["p1"]}}).has("x"), "and still those pushed out")
	var clear := board(rig("t6c-door", 2, true), func(_tt: float) -> Dictionary: return {"p1": "near"})
	t.check(clear.pulled.is_empty() and clear.left_out.has("p1"), "0.5 m out, clear of the door line: not taken, left out")
	var down := AllAboard.set_status(rig("t6c-door", 2, true), "p1", &"down")
	var d := board(down, func(_tt: float) -> Dictionary: return {"p1": "door"})
	t.check(d.pulled.is_empty() and not d.aboard.has("p1"), "down in the doorway: not taken (the crew carries the down)")
	var gone := board(rig("t6c-door", 2, true), func(tt: float) -> Dictionary: return {"p1": "door"} if tt < 2.0 else {"p1": "gone"})
	t.check(gone.pulled.is_empty(), "without a connection: not taken")

# ---------------------------------------------------------------------------------------------
# 7. The Ward's own lift; the training car.

func test_the_wards_lift_and_the_training_car(t: T) -> void:
	var s := rig("t6c-ward", 2, true)
	var wc := Run.ward_car(Vector3(4.0, 0.0, 2.0), 4.0, 4.0)
	s = s.copy()
	s.car = wc
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	var closing_at := -1.0
	var shut_at := -1.0
	var aboard: Array = []
	var pulled := {}
	for k in roundi(60.0 / DT):
		var tt := float(k) * DT
		var input_of := {}
		for i in players.size():
			var id := players[i].id
			var b := Run.car_body(wc, 1.2, -0.6 + 1.2 * float(i)) if id == "p0" or tt >= 3.0 else Run.car_body(wc, -1.5, 0.0)
			if id == "p1" and tt >= 3.0:
				b = Run.car_body(wc, -0.1, 0.0)
			var inp := Run.PlayerInput.make(id, b, 1.65, 0.0, 0.0, 90.0, 70.0)
			input_of[id] = inp
			var np := players[i].copy()
			np.body = b
			np.aboard = Run.in_car(wc, b)
			players[i] = np
		var events: Array[Dictionary] = []
		s.t += DT
		Run._step_ward_lift(s, players, input_of, {"car": wc}, DT, events)
		players = s.players
		for e in events:
			if e["type"] == "doorsClosing":
				closing_at = tt + DT
			if e["type"] == "doorsClosed":
				shut_at = tt + DT
				aboard = e["aboard"]
				pulled = e.get("pulledIn", {})
		if shut_at >= 0.0:
			break
	t.check(closing_at > 0.0 and near(shut_at - closing_at, Run.DOOR_CLOSE_TIME), "the Ward's lift: the doors close %.2f s after its bell (%.2f, %.2f)" % [shut_at - closing_at, closing_at, shut_at])
	t.check(pulled.has("p1") and aboard.has("p1"), "the Ward's lift: one in its doorway is taken in (%s)" % str(aboard))
	# The training car: its doors shut with its bell, as before.
	var o := rig("t6c-train", 1, true)
	o.orientation = true
	t.eq(Run.door_close_time(o), 0.0, "the training car: no closing time")

# ---------------------------------------------------------------------------------------------
# 8. The screen.

func test_the_screen_draws_the_doors_from_the_bell(t: T) -> void:
	t.check(Session.doors_drawn_open("boarding", 3.0), "boarding with time left: drawn open")
	t.check(not Session.doors_drawn_open("boarding", 0.0) and not Session.doors_drawn_open("boarding", -0.7), "from the bell: drawn shutting")
	t.check(Session.doors_drawn_open("unloading", -1.0), "unloading: open whatever bellLeft says")
	t.check(not Session.doors_drawn_open("riding", 2.0), "riding: shut")
	t.check(Session.doors_drawn_open("boarding", null), "no bellLeft: as the phase says")
	# The drawn slide meets before the rules shut: the client's slide (client/lift.gd DOOR_SECONDS) is shorter.
	var lift_src := FileAccess.get_file_as_string("res://client/lift.gd")
	var at := lift_src.find("const DOOR_SECONDS := ")
	var slide := float(lift_src.substr(at + 23, 6).split("\n")[0])
	t.check(at > 0 and slide > 0.0 and slide + 0.5 <= Run.DOOR_CLOSE_TIME, "the drawn slide (%.1f s) ends at least 0.5 s before the rules shut (%.1f s)" % [slide, Run.DOOR_CLOSE_TIME])
	t.check(absf(Session.DRAWN_SHUT - slide) < 1e-6, "the screen's walk treats the doors as shut when they are drawn shut (%.1f s)" % Session.DRAWN_SHUT)
	# Walking: once drawn shut, a player outside walks into the doors and one inside stays in; the doorway stays open.
	var ws := rig("t6c-walk", 1, true)
	var outside := Run.car_body(ws.car, -1.0, 0.0)
	var inside := Run.car_body(ws.car, 1.0, 0.0)
	var doorway := Run.car_body(ws.car, -0.1, 0.0)
	t.eq(Session.walk_phase(ws.plan, "boarding", -0.5, outside), "boarding", "still drawn closing: walk in")
	t.eq(Session.walk_phase(ws.plan, "boarding", -1.0, outside), "riding", "drawn shut: outside, the doors are shut")
	t.eq(Session.walk_phase(ws.plan, "boarding", -1.0, inside), "riding", "drawn shut: inside, stay in")
	t.eq(Session.walk_phase(ws.plan, "boarding", -1.0, doorway), "boarding", "drawn shut: in the doorway, the way in stays open")
	t.eq(Session.walk_phase(ws.plan, "boarding", 4.0, outside), "boarding", "before the bell: as the phase")
	var walked := Session.move_local(ws.plan, Session.walk_phase(ws.plan, "boarding", -1.0, outside), outside, 0.9 * ws.car.in_x, 0.9 * ws.car.in_z)
	t.check(not Run.in_car(ws.car, walked), "walking at drawn-shut doors from outside does not get in")
	# With the rule on, a snapshot shows boarding with bellLeft below zero while the doors close; off, never.
	var on := board(rig("t6c-screen", 2, true), func(_tt: float) -> Dictionary: return {})
	var off := board(rig("t6c-screen", 2, false), func(_tt: float) -> Dictionary: return {})
	var shown_on := false
	var shown_off := false
	for k in on.phases.size():
		shown_on = shown_on or (on.phases[k] == "boarding" and not Session.doors_drawn_open(on.phases[k], on.lefts[k]))
	for k in off.phases.size():
		shown_off = shown_off or (off.phases[k] == "boarding" and not Session.doors_drawn_open(off.phases[k], off.lefts[k]))
	t.check(shown_on and not shown_off, "on: drawn shutting while boarding (%s); off: never (%s)" % [shown_on, shown_off])
	var w := {"phase": "boarding", "bellLeft": 2.0, "held": false, "players": [{"id": "p0", "status": "ok", "active": true, "aboard": true}]}
	t.eq(AllAboardView.text(w), "ALL ABOARD. DOORS CLOSE IN 2", "the words before the bell")
	w["bellLeft"] = -0.3
	t.eq(AllAboardView.text(w), "", "and gone while the doors close")

# ---------------------------------------------------------------------------------------------
# 9. Seeded boardings.

func test_seeded_boardings(t: T) -> void:
	var runs := 60 if t.quick else 300
	var taken := 0
	var late_in := 0
	for k in runs:
		var seed := "t6c-prop-%d" % k
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(seed)
		var n := rng.randi_range(1, 8)
		var close: float = [0.5, 1.0, 1.5, 2.5][rng.randi_range(0, 3)]
		var s := rig(seed, n, true, {&"lift.close": close})
		var full := Run.board_time(s)
		# Each player: in from the start, or arrives at a random moment (some during the closing), or stands in the
		# doorway from a random moment, or stays out.
		var how := {}
		for i in n:
			var kind: String = ["in", "late", "door", "out"][rng.randi_range(0, 3)] if i > 0 else "in"
			how["p%d" % i] = [kind, rng.randf_range(0.0, full + close + 0.5)]
		var plan := func(tt: float) -> Dictionary:
			var w := {}
			for id: String in how:
				var kind: String = how[id][0]
				var at: float = how[id][1]
				match kind:
					"late":
						w[id] = "in" if tt >= at else "out"
					"door":
						w[id] = "door" if tt >= at else "out"
					"out":
						w[id] = "out"
			return w
		var r := board(s, plan)
		if not t.check(r.closing_at > 0.0 and r.shut_at > 0.0, "%s: the doors closed and shut" % seed):
			continue
		t.check(near(r.shut_at - r.closing_at, close), "%s: shut %.2f s after the bell (lift.close %.1f)" % [seed, r.shut_at - r.closing_at, close])
		var at_shut: Dictionary = plan.call(r.shut_at - DT)
		for i in n:
			var id := "p%d" % i
			var w := str(at_shut.get(id, "in"))
			if w == "in" or w == "door":
				t.check(r.aboard.has(id) and not r.left_out.has(id), "%s: %s (%s at the shut) rides" % [seed, id, w])
			if w == "door":
				taken += 1
			var kind: String = how[id][0]
			if kind == "late" and float(how[id][1]) > r.closing_at and w == "in":
				late_in += 1
		var at_bell: Dictionary = plan.call(r.closing_at - DT)
		for i in n:
			var id := "p%d" % i
			if str(at_bell.get(id, "in")) == "in":
				t.check(r.aboard.has(id), "%s: %s, aboard at the bell, is still aboard at the shut" % [seed, id])
	t.check(taken > 0 and late_in > 0, "the doorway and the late runners were tried (%d taken in, %d in while closing)" % [taken, late_in])
	t.note("%d seeded boardings: %d taken in from the doorway, %d got in while the doors closed" % [runs, taken, late_in])
