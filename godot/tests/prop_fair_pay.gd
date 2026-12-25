# PAY2, what three floors pay set right (sim/run.gd fair_pay; net/host_rules.gd add_fair_pay; fair_pay=1). Bots play whole
# floors with it in tests/prop_floor_pay.gd; here:
#   1. Off by default, asked for by its argument, kept by copy().
#   2. Off, nothing changes: the floors ask, the Groundskeeper's lean and the Rigger's visit pay what they did, whatever the
#      new settings say. On, with the old numbers set, too.
#   3. The Annex asks more of more people from two on, less than it did, and one player what it always did; no other floor
#      asks anything else. Its drawers hold what they did, and a puzzle's envelope is the same part of the amount as ever.
#   4. On the Ward one visit pays those in hiding places about their part and hardly more, those he does not look for take
#      none of it, the next visit begins anew, and whoever stands in the open is paid as ever.
#   5. On the Annex one chase pays the one it runs at half of the amount at most, in a crew; alone, all of it.
#   6. Where a pay runs out so, every needle stays the one it was, and the ticking falls to once a second.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Instr = preload("res://sim/instrument.gd")
const Hearing = preload("res://sim/hearing.gd")
const Settings = preload("res://sim/settings.gd")
const LastStand = preload("res://sim/last_stand.gd")
const HostRules = preload("res://net/host_rules.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Places = preload("res://sim/places.gd")
const Entity = preload("res://sim/entity.gd")
const Dangers = preload("res://sim/dangers.gd")
const FP = preload("res://tests/floor_pay.gd")

const DT := 0.05
const OLD := {&"annex.two": 200.0, &"annex.each": 100.0, &"annex.chase_most": 0.0, &"ward.hide_most": 0.0, &"groundskeeper.pay_far": 150.0, &"groundskeeper.pay_near": 300.0}

func test_off_unless_asked_for(t: T) -> void:
	t.check(not HostRules.new(true, 3).fair_pay and not Run.create_run("pay2", _ids(2)).fair_pay, "a run made as before: off")
	t.check(not HostRules.fair_pay_by_arg(), "no fair_pay=1 on this command line: off")
	HostRules.test_on = ["fair_pay"] as Array[String]
	t.check(HostRules.fair_pay_by_arg(), "fair_pay=1: on")
	HostRules.test_on = [] as Array[String]
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("HostRules.fair_pay_by_arg():\n\t\trules.add_fair_pay()"), "server/room.gd asks for it by its argument")
	if FileAccess.file_exists("res://server/run-on-host.sh"):
		t.check((FileAccess.get_file_as_string("res://server/run-on-host.sh") + " ").contains(" fair_pay=1 "), "the home server starts with fair_pay=1")
	var original := Session.deck
	Session.deck = Places.FULL
	for on: bool in [true, false]:
		var off: Array[String] = []
		if not on:
			off.append("fair_pay")
		HostRules.test_off = off
		var room := LocalRoom.new()
		room.open_local("pay2-solo", "Tester", true)
		room.late_archive_root = ""
		room.start_playtest(3)
		for k in 5:
			room.poll(k * 0.05)
		t.eq(room.host.state.fair_pay, on, "playing alone, fair_pay=%d" % int(on))
		room.leave()
	HostRules.test_off = [] as Array[String]
	Session.deck = original
	var r := HostRules.new(true, 3)
	r.add_fair_pay()
	var s := r.prepare(Run.create_run("pay2", _ids(2)))
	t.check(s.fair_pay and s.copy().fair_pay, "asked for: the run has it, and copy() keeps it")

# ---------------------------------------------------------------------------------------------
# What a floor asks.

func test_what_the_annex_asks(t: T) -> void:
	var old := Settings.make(OLD)
	for economy: bool in [false, true]:
		for depth in range(1, 22):
			for crew in range(1, 9):
				var was := Run.floor_quota(depth, crew, null, 1.0, economy)
				t.eq(Run.floor_quota(depth, crew, Settings.make({&"annex.two": 30.0, &"annex.each": 0.0}), 1.0, economy), was, "off: floor %d asks %d of %d, whatever is set" % [depth, was, crew])
				t.eq(Run.floor_quota(depth, crew, old, 1.0, economy, true), was, "on with the old numbers: the same")
				var now := Run.floor_quota(depth, crew, null, 1.0, economy, true)
				var annex := Run.economy_depth(depth) == 3
				if not annex or crew == 1:
					t.eq(now, was, "on: floor %d asks %d of %d as before" % [depth, was, crew])
				else:
					t.check(now < was and (crew == 2 or now > Run.floor_quota(depth, crew - 1, null, 1.0, economy, true)), "on: the Annex (floor %d) asks %d of %d: less than %d, more than of one fewer" % [depth, now, crew, was])
	# The run asks it: set as the car arrives, and what its drawers hold is counted from the same number.
	for crew: int in [1, 2, 4, 8]:
		var s := _run(3, crew, true)
		t.eq(s.floor_needed, Run.floor_quota(3, crew, null, 1.0, s.economy_fix, true), "a run of %d is asked for %d" % [crew, s.floor_needed])
		t.eq(Run.find_base(s, s.players), Run.floor_quota(3, crew, null, 1.0, s.economy_fix), "and its drawers go by what it always asked")

## The drawers of a real floor hold what they did, and an envelope of three drawers' worth is worth as much in the pocket
## and the same part of the floor's amount.
func test_drawers_and_envelopes(t: T) -> void:
	for depth: int in [3, 5]:
		for crew: int in [2, 4, 8]:
			var held: Array = []
			var parts: Array = []
			for on: bool in [false, true]:
				FP.fair = on
				var made := FP.home_run("pay2-drawers", depth, crew)
				var s: Run.RunState = made[1]
				for i in 200:
					if s.find != null:
						break
					var none: Array[Run.PlayerInput] = []
					s = (made[0] as HostRules).step(s, none, DT).state
				held.append((s.find as Run.Findables.FindFloor).fill.credits)
				var c := Dangers.Ctx.new()
				c.s = s
				c.d = s.dangers
				c.players = s.players
				var before := s.floor_earned
				t.check(Dangers._ask(c, &"found", {"id": 1}, [s.players[0].id, 3.0]), "(an envelope is taken)")
				held.append(c.events[-1]["credits"])
				parts.append((s.floor_earned - before) / s.floor_needed)
			FP.fair = true
			t.check(held[0] > 0 and held[0] == held[2] and held[1] == held[3], "floor %d, %d players: the drawers hold %s and the envelope %s, as before" % [depth, crew, held[2], held[3]])
			t.check(absf(parts[1] - parts[0]) < 0.012 and parts[0] > 0.03 and parts[0] < 0.13, "and it is %.3f of the amount, was %.3f" % [parts[1], parts[0]])

# ---------------------------------------------------------------------------------------------
# The Groundskeeper's lean.

func test_what_the_lean_pays(t: T) -> void:
	var k := Hearing.Keeper.new()
	for mode: StringName in [&"coming", &"lean"]:
		k.mode = mode
		var last := INF
		for d: float in [0.5, Hearing.REACH, 2.1, 3.0, 3.7, Hearing.LEAN_RANGE, 9.0]:
			var was := Hearing.lean_pay(k, d)
			t.eq(Hearing.lean_pay(k, d, Settings.make(OLD), true), was, "%s at %.1f m, on with the old numbers: the same" % [mode, d])
			var now := Hearing.lean_pay(k, d, null, true)
			t.check(now == was if mode == &"coming" else now < was, "%s at %.1f m: %.2f, was %.2f" % [mode, d, now, was])
			t.check(now <= last, "and never more for standing further off")
			last = now
	t.eq(Hearing.lean_pay(k, Hearing.REACH, null, true), Hearing.FAIR_LEAN_NEAR, "at its reach")
	t.eq(Hearing.lean_pay(k, Hearing.LEAN_RANGE, null, true), Hearing.FAIR_LEAN_FAR, "at its lean's range")
	t.check(FileAccess.get_file_as_string("res://sim/run.gd").contains("p.body.z - k.body.z), s.tuning, s.fair_pay)"), "the run's garden asks by its own flag")

# ---------------------------------------------------------------------------------------------
# The Ward's hiding places.

## Ticks of the Rigger's arm held out beside everybody: p0 (and p1 with `two`) in a hiding place, the last one in the open.
## Every `gone`th tick of 20 s it is away for 2 s, so that readings close and the next ones pay less.
class Visit:
	var s: Run.RunState
	var got := {}
	var needles: Array = []
	var ticks: Array = []
	## Who may record him (null: everybody), as while he searches one house.
	var holders: Variant = null
	## LS1: p0 is the only one left, so everything pays them this many times.
	var bonus := 1.0

	func _init(fair: bool, crew: int, tuning := {}) -> void:
		s = PayTest._run(6, crew, fair, tuning)

	func play(seconds: float, hidden: Array, visit: int, gaps := true) -> void:
		var inputs: Array[Run.PlayerInput] = []
		var rows := {}
		for k in s.players.size():
			var id := s.players[k].id
			var at := Vector3(0.4 * k, 0.0, 0.0)
			var inp := Run.PlayerInput.make(id, Move.Body.make(at.x, at.z, 0, at.y), 1.65, 0.0, 0.0, 90.0, 60.0)
			inp.raised = true
			inputs.append(inp)
			rows[id] = {"position": at, "aboard": false, "active": true}
		for i in roundi(seconds / DT):
			var near := not gaps or i % 400 < 360
			var limb := PackedVector3Array([Vector3(0, 3, 4.0), Vector3(0, 1.2, 3.5)]) if near else PackedVector3Array()
			if bonus != 1.0:
				s.last_stand = true
				s.stand = LastStand.State.new()
				s.stand.id = "p0"
				s.stand.mult = bonus
			var r := Run.step_ward(s, inputs, rows, limb, &"away", 0.0, [] as Array[String], DT, [] as Array[Dictionary], holders, {"hidden": hidden, "visit": visit, "web": true})
			s = r.state
			var row: Array = []
			for m in s.crew.members:
				got[m.id] = float(got.get(m.id, 0.0)) + m.instrument.rate * DT * Run.pay_multiplier(s)
				row.append([m.instrument.needle, m.instrument.current.shown if m.instrument.current != null else 0.0])
			needles.append(row)
			ticks.append(s.crew.members.map(func(m: Instr.CrewMember) -> float: return m.instrument.tick_hz))

func test_one_visit_pays_hiders_their_part(t: T) -> void:
	for crew: int in [1, 2, 4]:
		for hiders: int in ([1] if crew == 1 else [1, crew - 1]):
			var hidden := _ids(hiders)
			var was := Visit.new(false, crew)
			var old := Visit.new(true, crew, OLD)
			var now := Visit.new(true, crew)
			for v: Visit in [was, old, now]:
				v.play(120.0, hidden, 7)
			var tag := "%d of %d hidden" % [hiders, crew]
			t.eq(str(old.got), str(was.got), "%s, on with the old number: paid as before" % tag)
			t.eq(str(now.needles), str(was.needles), "%s: every needle is the one it was" % tag)
			t.eq(str(old.ticks), str(was.ticks), "%s, on with the old number: every tick too" % tag)
			t.eq(now.ticks[1], was.ticks[1], "%s: and the ticking as it begins" % tag)
			for k in crew:
				# After 17 s of him beside them the part is long full.
				var hz: float = now.ticks[340][k]
				t.check(absf(hz - Instr.TICK_REST_HZ) < 0.05 if k < hiders else hz == float(was.ticks[340][k]), "%s: p%d's ticks %.2f times a second then, was %.2f" % [tag, k, hz, was.ticks[340][k]])
			var part := Run.WARD_HIDE_MOST * now.s.floor_needed / hiders
			for id in _ids(crew):
				if hidden.has(id):
					t.check(float(was.got[id]) > part * 2.0, "%s: (%s was paid %.0f, the part is %.0f)" % [tag, id, was.got[id], part])
					t.check(float(now.got[id]) > part * 0.5 and float(now.got[id]) < part * Run.PLAY_HIDE_TO + float(was.got[id]) * Run.PLAY_HIDE_REST * 1.2, "%s: %s is paid %.0f, a part of %.0f and %.0f in 100 of the %.0f it was" % [tag, id, now.got[id], part, Run.PLAY_HIDE_REST * 100.0, was.got[id]])
				else:
					t.eq(now.got[id], was.got[id], "%s: %s, in the open, is paid as ever" % [tag, id])
			var before: float = now.got["p0"]
			now.play(30.0, hidden, 8, false)
			t.check(float(now.got["p0"]) > before + part * 0.25, "%s: his next visit begins anew (%.0f more)" % [tag, float(now.got["p0"]) - before])
			before = now.got["p0"]
			now.play(30.0, hidden, -20, false)
			t.check(float(now.got["p0"]) < before + part * 0.7, "%s: between two visits it is still the last one" % tag)

## Four in four houses: he looks in p0's, where only p0 can record him, and p0 has all there is of the visit. When he comes
## to p1's in the same visit, p1 has the half of it, though p0 has left the hiding place.
func test_friends_elsewhere_take_no_part(t: T) -> void:
	for crew: int in [4, 8]:
		var alone := Visit.new(true, crew)
		alone.holders = {"p0": true}
		alone.play(60.0, ["p0"], 3)
		var four := Visit.new(true, crew)
		four.holders = {"p0": true}
		four.play(60.0, _ids(4), 3)
		t.eq(four.got["p0"], alone.got["p0"], "crew of %d: p0 has %.0f with three hidden elsewhere, %.0f with nobody" % [crew, four.got["p0"], alone.got["p0"]])
		# Beside it the same, but he comes to p1's on his next visit.
		var one := Visit.new(true, crew)
		one.holders = {"p0": true}
		one.play(60.0, _ids(4), 2)
		one.holders = {"p1": true}
		one.play(20.0, ["p1", "p2", "p3"], 3, false)
		four.holders = {"p1": true}
		four.play(20.0, ["p1", "p2", "p3"], 3, false)
		var ratio := float(four.got["p1"]) / float(one.got["p1"])
		t.check(ratio > 0.4 and ratio < 0.75, "then p1 has %.2f of what a visit pays one" % ratio)

## The only one left, in a hiding place: the needle has their bonus as before, whatever is left of the pay.
func test_the_last_ones_needle(t: T) -> void:
	var runs: Array[Visit] = []
	for fair: bool in [false, true]:
		var v := Visit.new(fair, 1)
		v.bonus = 1.5
		v.play(60.0, ["p0"], 7)
		runs.append(v)
	t.check(absf(float(runs[1].ticks[340][0]) - Instr.TICK_REST_HZ) < 0.05, "and the ticking falls to once a second (%.2f)" % runs[1].ticks[340][0])
	t.eq(str(runs[1].needles), str(runs[0].needles), "every needle is the one it was")
	t.check(float(runs[1].got["p0"]) < float(runs[0].got["p0"]) * 0.5, "(and paid %.0f, was %.0f)" % [runs[1].got["p0"], runs[0].got["p0"]])

## The host says who is hidden and which visit it is, only with the flag on.
func test_the_host_says_who_hides(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://net/host.gd")
	t.check(src.contains("if s.fair_pay:\n\t\topts[\"hidden\"] = _ward_review.hidden.keys()"), "net/host.gd hands them on")
	var v := Visit.new(false, 2)
	v.play(5.0, ["p0"], 3)
	t.eq(v.s.ward_hid, [-1, {}], "off: nothing is noted")

# ---------------------------------------------------------------------------------------------
# One chase on the Annex.

## It runs at p0, who stands 2 m from it with the instrument up.
class Chase:
	var s: Run.RunState
	var needles: Array = []
	var hz := 0.0

	func _init(fair: bool, crew: int, tuning := {}) -> void:
		var was := FP.fair
		FP.fair = fair
		s = FP.home_run("pay2-chase", 3, crew, tuning)[1]
		FP.fair = was
		s = s.copy()
		s.crew = Instr.set_raised(s.crew, "p0", true)

	## What p0 recorded in `seconds`; `anew`: after it has let go of them once.
	func play(seconds: float, anew := false) -> float:
		var paid := 0.0
		var o := s.orderly.body
		var holders: Array[Instr.CrewPlayer] = []
		for p in s.players:
			holders.append(Instr.CrewPlayer.make(p.id, Move.Body.make(o.x + 2.0, o.z, o.level, o.y), true))
		if anew and s.fair_pay:
			Run._chase_pay(s, Instr.EntityTick.make(s.entity_id, &"lonely", s.orderly, s.orderly, []), s.players, "")
		for i in roundi(seconds / DT):
			var et := Instr.EntityTick.make(s.entity_id, &"lonely", s.orderly, s.orderly, [])
			et.acting = true
			et.holders = {"p0": true}
			if s.fair_pay:
				Run._chase_pay(s, et, s.players, "p0")
			s.crew = Run._crew_tick(s, holders, [et] as Array[Instr.EntityTick], DT).crew
			if not s.chase_got.is_empty():
				Run._note_chase(s, DT)
			var inst := s.crew.members[0].instrument
			paid += inst.rate * DT * Run.pay_multiplier(s)
			needles.append([inst.needle, inst.current.shown])
			hz = inst.tick_hz
		return paid

func test_one_chase_pays_half(t: T) -> void:
	for crew: int in [1, 2, 4, 8]:
		var was := Chase.new(false, crew)
		var before := was.play(60.0)
		var old := Chase.new(true, crew, OLD)
		t.eq(old.play(60.0), before, "%d, on with the old numbers: %.0f as before" % [crew, before])
		var now := Chase.new(true, crew)
		var paid := now.play(60.0)
		t.eq(str(now.needles), str(was.needles), "%d: every needle is the one it was" % crew)
		if crew == 1:
			t.eq(paid, before, "alone: all of it, %.0f" % paid)
			t.eq(now.hz, was.hz, "and the same ticking")
			continue
		var half := Run.ANNEX_CHASE_MOST * now.s.floor_needed
		t.check(paid <= half * 1.01 and paid > half * 0.9 and before > half * 3.0, "%d: %.0f, the half is %.0f (was %.0f)" % [crew, paid, half, before])
		t.check(absf(now.hz - Instr.TICK_REST_HZ) < 0.05 and was.hz > 10.0, "%d: and it ticks %.2f times a second then, was %.1f" % [crew, now.hz, was.hz])
		t.check(now.play(60.0, true) > half * 0.9, "%d: the next chase pays anew" % crew)

# ---------------------------------------------------------------------------------------------

const PayTest = preload("res://tests/prop_fair_pay.gd")

static func _ids(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("p%d" % i)
	return out

static func _run(depth: int, crew: int, fair: bool, tuning := {}) -> Run.RunState:
	var s := Run.with_economy_fix(Run.create_run("pay2", _ids(crew), [], false, true, true))
	s.depth = depth
	s.phase = &"away"
	if fair:
		s = Run.with_fair_pay(s)
	if not tuning.is_empty():
		s = Run.with_tuning(s, tuning)
	Run._new_quota_floor(s, s.players)
	return s
