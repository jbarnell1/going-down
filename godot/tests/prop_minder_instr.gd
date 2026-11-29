# PT4, the owner's playtest of 27 Nov (sim/run.gd "PT4", net/host_rules.gd minder_instr): "The playroom even when the
# entity is really close and searching for you doesn't really trigger the instrument, the instrument needs to be
# sensitive enough so that 3 close searches max out the level."
#
# The fault, reproduced here with the flag off: a player sitting back in a hide with the instrument out records
# nothing at all while the Minder searches beside them, even at under a metre. Only peeking or standing out of its
# view recorded. The builder's readings (not the owner's words): "the level" is the floor's quota, as the code has it
# (one number for the crew, the HUD's FLOOR line), for the crew of four the game is designed around; "a close search"
# is a count's search that passes within 2 m of a hidden player.
#
# Proved, on the game's Playroom (the tuned Playroom, the hunt, the party table, MA1, the quota and PY1, floor 4):
#   1. Off, sitting back records nothing during a search however near it comes (the fault, kept as it was). On, it
#      records exactly while the Minder searches within minder.instr_reach (4 m) on the same level, by the nearness
#      curve at the true distance, and never outside a search: the instrument never lies.
#   2. Three close searches fill the floor's quota: three times the median close search (each a player's first
#      count, at full pay) reaches it; one close search alone does not, in the median.
#   3. The step-down is per player and per count: a player's first count pays in full whatever the crew did, a
#      later count pays the next repeat factor, and readings within one count all pay alike.
#   4. Crews: careful (all hidden, sitting back) and careless (all peeking) crews, counts until the quota is met; the
#      floor does not fill in one count (not trivial), and with the flag off a careful crew never earns.
#   5. The flag: off by default in HostRules, only with the hunt, and on it reaches the run.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Playroom = preload("res://sim/playroom.gd")
const Seek = preload("res://sim/seek.gd")
const Instr = preload("res://sim/instrument.gd")
const Settings = preload("res://sim/settings.gd")
const Rng = preload("res://sim/rng.gd")
const M = preload("res://sim/jsmath.gd")
const HostRules = preload("res://net/host_rules.gd")
const CR = preload("res://tests/prop_count_run.gd")

const DT := 0.05
const IDS: Array[String] = ["p0", "p1", "p2", "p3"]
## The builder's reading of "close": the search passes within this of the hidden player (metres).
const CLOSE := 2.0
## The owner's "3 close searches".
const SEARCHES := 3

## The game's Playroom with four players on floor 4, driven by placed bodies, instruments up.
class GRig:
	var st: Run.RunState
	var bodies := {}
	var gait := {}
	var hide := {}
	var peek := {}
	var off := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, on: bool, tuning: Dictionary = {}) -> void:
		var rules := HostRules.new(true, 4, Places.FULL)
		rules.quota = true
		rules.playroom_tuned = true
		rules.minder_hunt = true
		rules.party_table = true
		rules.minder_calm = true
		rules.economy_fix = true
		rules.minder_instr = on
		st = rules.prepare(Run.create_run(seed, IDS, Places.FULL))
		if not tuning.is_empty():
			st = Run.with_tuning(st, tuning)
		for p in st.players:
			bodies[p.id] = p.body
			gait[p.id] = &"creep"

	func sp(id: String) -> Seek.SeekPlayer:
		return Seek.player_of(st.seek, id) if st.seek != null else null

	func mem(id: String) -> Instr.CrewMember:
		return Instr.member(st.crew, id)

	func step() -> Run.RunStep:
		var ins: Array[Run.PlayerInput] = []
		for id in IDS:
			if off.has(id):
				continue
			var inp := Run.PlayerInput.make(id, bodies[id], 1.65, 0.0, 0.0, 90.0, 70.0)
			inp.gait = gait[id]
			inp.hide_use = bool(hide.get(id, false))
			inp.peek = bool(peek.get(id, false))
			inp.raised = true
			ins.append(inp)
		hide = {}
		var r := Run.step_run(st, ins, DT)
		st = r.state
		events.append_array(r.events)
		for p in st.players:
			if Run._seek_holds(sp(p.id)):
				bodies[p.id] = p.body
		return r

	func run(secs: float) -> void:
		for _k in roundi(secs / DT):
			step()

	func until_event(type: String, secs: float) -> Dictionary:
		for _k in roundi(secs / DT):
			for e in step().events:
				if e["type"] == type:
					return e
		return {}

	## Out of the car onto safe cells far from the Minder, until the car has gone.
	func to_away() -> void:
		step()
		until_event("doorsOpened", 3.0)
		var cells := CR.safe_cells(st.plan, 12.0, st.seed)
		for k in IDS.size():
			bodies[IDS[k]] = Move.body_at_cell(st.plan, cells[k * 5 % cells.size()])
		until_event("carLeft", 5.0)

	## Player `id` into hide `h`, the slow way.
	func into(id: String, h: Playroom.Hide) -> void:
		bodies[id] = Seek.hide_front_body(st.plan, h)
		run(0.2)
		hide[id] = true
		run(Seek.IN_SLOW + 0.3)

	## `id` sprints on the spot until a count starts (at most `secs`); true if one did.
	func provoke(id: String, secs: float = 60.0) -> bool:
		gait[id] = &"sprint"
		var started := false
		for _k in roundi(secs / DT):
			bodies[id] = CR.nudge(st.plan, bodies[id], 0.2)
			for e in step().events:
				if e["type"] == "count":
					started = true
			if started:
				break
		gait[id] = &"creep"
		return started

	## The share of the floor's quota for one player.
	func share() -> float:
		return float(st.floor_needed) / float(IDS.size())

## One hidden player's count: p2 sits in a hide (peeking or not), p0 starts the count from far off and leaves the
## floor, the others are off it. Returns {close, min, earned, found, ok} for p2 over that count's search.
static func one_count(i: int, on: bool, peeking: bool, tuning: Dictionary = {}, t: T = null) -> Dictionary:
	var r := GRig.new("pt4-instr-%d" % i, on, tuning)
	r.to_away()
	r.off["p1"] = true
	r.off["p3"] = true
	r.into("p2", CR.a_hide(r.st.plan, i + 1))
	if not r.provoke("p0"):
		return {"ok": false}
	r.off["p0"] = true
	var e0 := r.st.floor_earned
	var mind := INF
	var close := false
	var bad := ""
	var reach := Settings.f(r.st.tuning, &"minder.instr_reach", Run.MINDER_INSTR_REACH)
	var pay := Settings.f(r.st.tuning, &"minder.instr_pay", Run.MINDER_INSTR_PAY * 100.0) / 100.0
	var rec_ticks := 0
	while r.st.seek.counting:
		r.peek["p2"] = peeking
		var was := r.sp("p2")
		r.step()
		var ss: Seek.SeekState = r.st.seek
		var mm := ss.minder
		var sp := r.sp("p2")
		var inst := r.mem("p2").instrument
		if inst.rate > 0.0:
			rec_ticks += 1
		if sp.status != &"ok" or was.status != &"ok":
			continue
		var d3 := Instr.feet_distance(sp.body, mm.body)
		var seeking := Seek.phase_of(ss) == &"seek"
		if seeking and sp.body.level == mm.body.level:
			mind = minf(mind, d3)
			if d3 <= CLOSE:
				close = true
		# 1. The instrument never lies: sitting back, it records exactly while it searches within reach, at the curve.
		if t != null and sp.phase == &"inside" and not sp.peeking:
			var want := on and seeking and sp.body.level == mm.body.level and d3 <= reach + 1e-9
			var rec := inst.needle == &"recording"
			if rec != want and bad == "":
				bad = "seed %d at %.2f s: recording %s at %.2f m (phase %s, flag %s)" % [i, r.st.t, str(rec), d3, Seek.phase_of(ss), str(on)]
			if rec and bad == "":
				var curve := Instr.rate_at(d3, r.st.tuning)
				var factor := inst.rate / (curve * pay) if curve * pay > 0.0 else 0.0
				if absf(factor - 1.0) > 1e-6:
					bad = "seed %d: rate %.3f at %.2f m is not the curve's %.3f times %.2f" % [i, inst.rate, d3, curve, pay]
	if t != null:
		t.check(bad == "", "sitting back: %s" % bad)
	r.run(2.0)
	return {"ok": true, "close": close, "min": mind, "earned": r.st.floor_earned - e0, "found": r.sp("p2").status != &"ok",
		"share": r.share(), "ticks": rec_ticks}

static func median(xs: Array) -> float:
	var a := xs.duplicate()
	a.sort()
	if a.is_empty():
		return 0.0
	var n := a.size()
	return float(a[n / 2]) if n % 2 == 1 else (float(a[n / 2 - 1]) + float(a[n / 2])) * 0.5

# ---------------------------------------------------------------------------------------------
# 1 and 2.

func test_sitting_back_records_a_close_search_only_with_the_flag(t: T) -> void:
	var n := 10 if t.quick else 24
	var on_close: Array = []
	var off_close := 0
	var off_earned := 0.0
	var share := 0.0
	var needed := 0.0
	var far_paid := 0
	for i in n:
		var off := one_count(i, false, false, {}, t)
		var on := one_count(i, true, false, {}, t)
		t.check(off["ok"] and on["ok"], "seed %d: a count started (vacuous)" % i)
		if not (off["ok"] and on["ok"]):
			continue
		share = float(on["share"])
		needed = share * IDS.size()
		# The same seed, the same inputs: the flag changes the pay, not where the Minder goes.
		t.check(absf(float(off["min"]) - float(on["min"])) < 1e-9, "seed %d: the same search with the flag on and off" % i)
		if bool(off["close"]):
			off_close += 1
			off_earned += float(off["earned"])
		if bool(on["close"]):
			on_close.append(float(on["earned"]))
		elif float(on["min"]) > Run.MINDER_INSTR_REACH and float(on["earned"]) > 0.0:
			far_paid += 1
		t.note("seed %d: nearest %.2f m, off %.0f, on %.0f credits (share %.0f)%s" % [i, float(on["min"]), float(off["earned"]), float(on["earned"]), share, " found" if bool(on["found"]) else ""])
	# The fault: off, a close search pays a player sitting back nothing.
	t.check(off_close > 0 and off_earned == 0.0, "off: %d close searches paid %.0f (the playtest's fault: nothing)" % [off_close, off_earned])
	t.check(far_paid == 0, "on: %d searches that never came within reach paid something" % far_paid)
	t.check(on_close.size() >= 2, "close searches seen: %d (vacuous)" % on_close.size())
	var med := median(on_close)
	var three := med * SEARCHES
	t.check(three >= needed, "three close searches (median %.0f: %.0f) fill the floor's quota %.0f" % [med, three, needed])
	t.check(med < needed, "one close search alone (median %.0f) does not fill the quota %.0f" % [med, needed])
	t.note("%d seeds: %d close searches, median %.0f credits, three %.0f, the floor's quota %.0f (a player's share %.0f)" % [n, on_close.size(), med, three, needed, share])

# ---------------------------------------------------------------------------------------------
# 3. Per player and per count.

func test_the_step_down_is_per_player_and_per_count(t: T) -> void:
	var r := GRig.new("pt4-instr-pay", true)
	r.to_away()
	var ss: Seek.SeekState = r.st.seek
	var s := r.st.copy()
	s.minder_rec = {"p0": [1, 2], "p1": [1], "p2": [3]}
	var ns := ss.copy()
	var et := Instr.EntityTick.make(s.entity_id, &"hearing", s.orderly, s.orderly, [] as Array[Dictionary])
	for count: int in [1, 2, 3]:
		ns.counts = count
		Run._minder_instr_pay(s, ns, et, s.players)
		var pay: Dictionary = et.pay
		var want := {"p0": Instr.repeat_factor(count - 1), "p1": Instr.repeat_factor(0 if count == 1 else 1),
			"p2": Instr.repeat_factor(0), "p3": 1.0}
		for id in IDS:
			t.check(absf(float(pay.get(id, -1.0)) - float(want[id]) * Run.MINDER_INSTR_PAY) < 1e-9, "count %d: %s is paid %s (want %s)" % [count, id, str(pay.get(id)), str(want[id])])
		t.check(not et.repeat, "the crew's repeat factor is off for the Minder")
	# Everyone recording it is paid minder.instr_pay of that.
	var r2 := GRig.new("pt4-instr-pay2", true, {&"minder.instr_pay": 50.0})
	r2.to_away()
	r2.into("p2", CR.a_hide(r2.st.plan, 1))
	var s2 := r2.st.copy()
	Run._minder_instr_pay(s2, s2.seek, et, s2.players)
	t.check(absf(float(et.pay["p2"]) - 0.5) < 1e-9 and absf(float(et.pay["p1"]) - 0.5) < 1e-9, "minder.instr_pay 50: half, in a hide or out (%s)" % str(et.pay))
	# In a run: the counts a player recorded in are noted, and a new Playroom empties them.
	# In a run: the counts a player recorded in are noted, and the second count pays the next factor.
	var proved := false
	for i in 12:
		var r3 := GRig.new("pt4-instr-%d" % i, true)
		r3.to_away()
		r3.off["p1"] = true
		r3.off["p3"] = true
		r3.into("p2", CR.a_hide(r3.st.plan, i + 1))
		var ks: Array = [[], []]
		for c in 2:
			if not r3.provoke("p0"):
				break
			r3.off["p0"] = true
			while r3.st.seek.counting:
				r3.step()
				var inst := r3.mem("p2").instrument
				if inst.rate > 0.0 and inst.distance != null:
					ks[c].append(inst.rate / (Instr.rate_at(float(inst.distance), r3.st.tuning) * Run.MINDER_INSTR_PAY))
			r3.off.erase("p0")
			r3.bodies["p0"] = Move.body_at_cell(r3.st.plan, r3.st.plan.landing)
			r3.run(1.0)
			if r3.sp("p2").status != &"ok":
				break
		if (ks[0] as Array).is_empty() or (ks[1] as Array).is_empty():
			continue
		proved = true
		t.check((r3.st.minder_rec.get("p2", []) as Array) == [1, 2], "seed %d: both counts noted (%s)" % [i, str(r3.st.minder_rec)])
		for k: float in ks[0]:
			t.check(absf(k - 1.0) < 1e-6, "seed %d: the first count pays in full (%.4f)" % [i, k])
		for k: float in ks[1]:
			t.check(absf(k - Instr.repeat_factor(1)) < 1e-6, "seed %d: the second count pays the next factor (%.4f)" % [i, k])
		break
	t.check(proved, "a hidden player recorded the Minder in two counts (vacuous)")

# ---------------------------------------------------------------------------------------------
# 4. Crews.

## A crew of four in four hides of four zones (seeded), instruments up, peeking or not; counts started by whoever is
## still up, until the quota is met or `most` counts. Returns {counts, met, found, earned, needed}.
static func crew_run(i: int, on: bool, peeking: bool, most: int) -> Dictionary:
	var r := GRig.new("pt4-crew-%d" % i, on)
	r.to_away()
	var list: Array[Playroom.Hide] = []
	var zones := {}
	var all := Playroom.hides(r.st.plan, r.st.plan.seed)
	var rng := Rng.make_rng("pt4-crew-hides:%d" % i)
	for k in range(all.size() - 1, 0, -1):
		var j := rng.int_in(0, k)
		var tmp := all[k]
		all[k] = all[j]
		all[j] = tmp
	for h in all:
		if h.level == 0 and not zones.has(h.zone) and list.size() < IDS.size():
			zones[h.zone] = true
			list.append(h)
	for k in IDS.size():
		r.into(IDS[k], list[k])
	var counts := 0
	var closes := 0
	while counts < most and floori(r.st.floor_earned) < r.st.floor_needed:
		var who := ""
		for id in IDS:
			if r.sp(id).status == &"ok":
				who = id
				break
		if who == "":
			break
		# Out of the hide, a sprint on the spot, back in during the time to hide.
		r.hide[who] = true
		r.run(Seek.OUT_SLOW + 0.3)
		if not r.provoke(who, 90.0):
			break
		counts += 1
		r.into(who, list[IDS.find(who)])
		var near := {}
		while r.st.seek.counting:
			for id in IDS:
				r.peek[id] = peeking
			r.step()
			var ss: Seek.SeekState = r.st.seek
			if Seek.phase_of(ss) != &"seek":
				continue
			for id in IDS:
				var sp := r.sp(id)
				if sp.status == &"ok" and sp.body.level == ss.minder.body.level and Instr.feet_distance(sp.body, ss.minder.body) <= CLOSE:
					near[id] = true
		closes += near.size()
		r.run(1.0)
	var found := 0
	for id in IDS:
		if r.sp(id).status != &"ok":
			found += 1
	return {"closes": closes, "counts": counts, "met": floori(r.st.floor_earned) >= r.st.floor_needed, "found": found, "earned": r.st.floor_earned, "needed": r.st.floor_needed}

func test_careful_and_careless_crews(t: T) -> void:
	var n := 1 if t.quick else 4
	var most := 4 if t.quick else 6
	for mode: Array in [[true, false], [true, true], [false, false]]:
		var on: bool = mode[0]
		var peeking: bool = mode[1]
		var met := 0
		var counts := 0
		var found := 0
		var first := 0
		var earned := 0.0
		for i in n:
			var c := crew_run(i, on, peeking, most)
			if bool(c["met"]):
				met += 1
				counts += int(c["counts"])
				if int(c["counts"]) <= 1:
					first += 1
			found += int(c["found"])
			earned += float(c["earned"])
			t.note("%s, %s crew %d: %d close searches, %d counts, quota %s (%.0f of %d), %d of 4 found" % ["on" if on else "off", "careless (peeking)" if peeking else "careful (sitting back)", i, int(c["closes"]), int(c["counts"]), "met" if bool(c["met"]) else "not met", float(c["earned"]), int(c["needed"]), int(c["found"])])
		t.check(first == 0, "%s: a crew met the quota in one count %d times (trivial)" % [str(mode), first])
		if not on and not peeking:
			t.check(earned == 0.0, "off, a careful crew earns nothing: %.0f (the playtest's fault)" % earned)
		t.note("%s, %s: %d of %d crews met the quota, in %.1f counts on average; %.1f of 4 found a crew" % ["on" if on else "off", "careless" if peeking else "careful", met, n, float(counts) / maxf(1.0, float(met)), float(found) / float(n)])

# ---------------------------------------------------------------------------------------------
# 5. The flag.

func test_the_flag_is_off_by_default_needs_the_hunt_and_reaches_the_run(t: T) -> void:
	var off := HostRules.new(true, 4, Places.FULL)
	t.check(not off.minder_instr, "off by default")
	t.check(not off.prepare(Run.create_run("pt4-flag", IDS, Places.FULL)).minder_instr, "off: the run does not have it")
	var lone := HostRules.new(true, 4, Places.FULL, false, false, false, false, false, false, false, false, false, false,
		false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
		false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
		false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
		false, false, false, false, [], false, false, true)
	t.check(not lone.minder_instr, "without the hunt it stays off (a tick could be a reason)")
	var both := HostRules.new(true, 4, Places.FULL, false, false, false, false, false, false, false, false, false, false,
		false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
		false, false, false, false, false, false, false, false, false, true, false, false, false, false, false,
		false, false, false, false, false, false, false, false, false, false, false, false, false, false, false,
		false, false, false, false, [], false, false, true)
	t.check(both.minder_hunt and both.minder_instr, "with the hunt, the last parameter turns it on")
	var st := both.prepare(Run.create_run("pt4-flag", IDS, Places.FULL))
	t.check(st.minder_instr and st.copy().minder_instr, "on: the run has it, and copy() keeps it")
	t.check(Instr.EntityTick.new().repeat, "every other resident keeps the crew's repeat factor")

# ---------------------------------------------------------------------------------------------
# tests/prop_settings.gd's proof of minder.instr_reach and minder.instr_pay.

static func settings_proof(t: T) -> void:
	var seen := 0
	for i in 12:
		var c := one_count(i, true, false, {&"minder.instr_reach": 2.0, &"minder.instr_pay": 50.0}, t)
		if bool(c.get("ok", false)) and bool(c["close"]):
			seen += 1
	t.check(seen > 0, "a close search under the tuned reach and pay (vacuous: %d)" % seen)
