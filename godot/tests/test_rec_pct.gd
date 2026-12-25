# RC1, percentage stakes in the Recreation Room (sim/recreation.gd "RC1": pct_stakes, stake_step, pct_left,
# double_ok; sim/recreation/ask.gd top_pay; net/protocol.gd the rec block's sixth element). Checked:
#   1. the steps: 1, 10, 25, 50, 75 and 100 in 100 of what is left, rounded down to the machine's step, at least one
#      step, at most STAKE_MAX, repeats dropped (worked lists at small, medium and large allowances);
#   2. 10,000 random allowances: every offered stake is inside what is left and the wire's limit, a whole step, and
#      every pay of its machine on it a whole credit;
#   3. the host takes every offered stake, from the allowance left now, and (RC1b) any other whole step inside what is
#      left, STAKE_MAX and the credits, so a stake from a list a frame old is taken; zero, a part step, past what is
#      left or STAKE_MAX ("stake") and past the credits ("poor") are refused with nothing moved; off, only the printed
#      stakes, as before;
#   4. the pay limit follows the stake: a big stake's top pay is booked with the flag, a fault without it;
#   5. TWENTY-ONE's double: refused after a stake of more than half of what was left, booked after half or less, and
#      double_ok says the same as the host's booking;
#   6. the plate without its stake row, and the block and the wire carry "pct" only with the flag;
#   7. off, nothing changes: the printed stakes are taken and others refused as before, the block and the plate rows
#      are as before.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Places = preload("res://sim/places.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Recreation = preload("res://sim/recreation.gd")
const Ask = preload("res://sim/recreation/ask.gd")
const TwentyOne = preload("res://sim/recreation/twenty_one.gd")
const TestRec = preload("res://tests/test_recreation.gd")
const DayRigLib = preload("res://tests/day_rig.gd")
const Rng = preload("res://sim/rng.gd")
const T21 = preload("res://tests/test_rec_twenty_one.gd")
const RecView = preload("res://client/recreation/rec_view.gd")

const BAYS: Array = ["payroll", "twenty_one", "wheel"]
const IDS: Array[String] = ["p0", "p1"]

static func rules(pct: bool, bays: Array = BAYS) -> HostRules:
	var names := TestRec.init_names()
	var args: Array = [false, 1, []]
	for k in range(3, names.size()):
		args.append(names[k] in ["days_", "recreation_"] or (pct and names[k] == "rec_pct_"))
	var r: HostRules = HostRules.new.callv(args)
	r.rec_bays = bays
	r.rec_secret = TestRec.SECRET
	return r

## The crew at home with the room; p0 banked `share` today (cap max(40, share / 4)) and holds `credits`.
static func home(pct: bool, seed: String, share: int, credits: int, bays: Array = BAYS) -> Array:
	var r := rules(pct, bays)
	var rig := DayRigLib.DayRig.new(seed, IDS, true, r.deck)
	rig.until_event("rodeUp", 300.0)
	rig.until(func(s: Run.RunState) -> bool: return s.phase != &"arriving", 10.0)
	var s := r.prepare(rig.st).copy()
	var w := s.wallets.duplicate()
	for id in IDS:
		w[id] = Upgrades.UpgradeState.make(credits)
	s.wallets = w
	var dr: Dictionary = (s.day_result as Dictionary).duplicate(true) if s.day_result is Dictionary else {}
	dr["shares"] = {"p0": share, "p1": share}
	s.day_result = dr
	return [r, s]

static func plate(name: String) -> Dictionary:
	return Recreation.plate_of(StringName(name))

static func stake_at(r: HostRules, s: Run.RunState, bay: int, stake: int) -> Run.RunStep:
	return TestRec.tick(r, s, {"p0": TestRec.at_bay(bay)}, {"p0": ["stake", stake]})

# ---------------------------------------------------------------------------------------------
# 1. The steps.

func test_the_steps(t: T) -> void:
	t.eq(Recreation.stake_pcts(), [1, 10, 25, 50, 75, 100] as Array[int], "the percents are the owner's six, from the data")
	t.check(Recreation.stake_pcts_ok(), "and the data's list is fit")
	t.eq(Recreation.stake_step(plate("payroll")), 1, "THE PAYROLL steps by 1")
	t.eq(Recreation.stake_step(plate("wheel")), 1, "THE WHEEL steps by 1")
	t.eq(Recreation.stake_step(plate("twenty_one")), 2, "TWENTY-ONE steps by 2 (a natural pays 5 for 2)")
	var p := plate("payroll")
	var b := plate("twenty_one")
	t.eq(Recreation.pct_stakes(150, p), [1, 15, 37, 75, 112, 150] as Array[int], "150 left at THE PAYROLL")
	t.eq(Recreation.pct_stakes(150, b), [2, 14, 36, 74, 112, 150] as Array[int], "150 left at TWENTY-ONE: each rounded down to an even stake")
	t.eq(Recreation.pct_stakes(40, p), [1, 4, 10, 20, 30, 40] as Array[int], "40 left (a day with nothing banked)")
	t.eq(Recreation.pct_stakes(7, p), [1, 3, 5, 7] as Array[int], "7 left: four stakes, the repeats dropped")
	t.eq(Recreation.pct_stakes(7, b), [2, 4, 6] as Array[int], "7 left at TWENTY-ONE: 2, 4 and 6")
	t.eq(Recreation.pct_stakes(1, p), [1] as Array[int], "1 left: one stake")
	t.eq(Recreation.pct_stakes(1, b), [] as Array[int], "1 left at TWENTY-ONE: nothing (under one step)")
	t.eq(Recreation.pct_stakes(0, p), [] as Array[int], "nothing left: nothing")
	t.eq(Recreation.pct_stakes(5000, p), [50, 500, 1000] as Array[int], "5000 left: cut to the wire's 1000, repeats dropped")
	t.eq(Recreation.pct_stakes(1001, b), [10, 100, 250, 500, 750, 1000] as Array[int], "1001 left at TWENTY-ONE")

func test_the_steps_hold_everywhere(t: T) -> void:
	var rng := Rng.make_rng("rc1-steps")
	var bad := 0
	var first := ""
	var plates := {}
	for name: String in BAYS:
		plates[name] = plate(name)
	for k in 10000:
		var left := rng.int_in(0, 5000)
		for name: String in BAYS:
			var pl: Dictionary = plates[name]
			var step := Recreation.stake_step(pl)
			var got := Recreation.pct_stakes(left, pl)
			var why := ""
			if left >= step and got.is_empty():
				why = "nothing offered"
			if got.size() > 6:
				why = "more than six"
			for i in got.size():
				var v := got[i]
				if v > left or v > Recreation.STAKE_MAX or v < step or v % step != 0 or (i > 0 and v <= got[i - 1]):
					why = "stake %d" % v
				for l: Dictionary in pl.get("lines", []):
					var pq := Ask.pays_of(l)
					if v * pq[0] % pq[1] != 0:
						why = "pay of %d not whole" % v
			if not got.is_empty() and got[-1] != mini(left, Recreation.STAKE_MAX) / step * step:
				why = "the top is not all that is left (%d)" % got[-1]
			if why != "":
				bad += 1
				if first == "":
					first = "%s at %d: %s" % [name, left, why]
	t.eq(bad, 0, "30,000 lists: every stake inside what is left, a whole step and whole pays (%s)" % first)

# ---------------------------------------------------------------------------------------------
# 2. The host.

func test_the_host_takes_only_the_offered(t: T) -> void:
	var h := home(true, "rc1-host", 600, 1000)
	var r: HostRules = h[0]
	var s: Run.RunState = h[1]
	t.check(s.rec_pct, "the run has the flag")
	t.eq(Recreation.pct_left(s, "p0"), 150, "150 may be staked tonight (a quarter of 600)")
	# RC1b: a whole step inside the limits is taken even off the list (38 and 20 were refused before), so only stakes
	# outside every list are refused here.
	for wrong: int in [0, -3, 151]:
		var x := stake_at(r, s, 0, wrong)
		var refused := TestRec.of_type(x.events, "recRefused")
		t.check(TestRec.of_type(x.events, "recStaked").is_empty() and refused.size() == 1 and str(refused[0]["why"]) == "stake", "a stake of %d is not offered: refused \"stake\"" % wrong)
		t.eq(TestRec.credits(x.state, "p0"), 1000, "and nothing moved")
	var a := stake_at(r, s, 0, 37)
	var st := TestRec.of_type(a.events, "recStaked")
	t.check(st.size() == 1 and int(st[0]["stake"]) == 37 and int(st[0]["left"]) == 113, "25 in 100 (37) is taken; 113 left (%s)" % str(st))
	t.eq(TestRec.credits(a.state, "p0"), 963, "it leaves the wallet")
	# The next list is from what is left now: its 100 is 113, and 150 is refused.
	var s2 := a.state
	for _k in 80:
		if Recreation._open_play_of(s2.recreation, "p0").is_empty():
			break
		s2 = TestRec.tick(r, s2, {"p0": TestRec.at_bay(0)}).state
	t.check(Recreation._open_play_of(s2.recreation, "p0").is_empty(), "the pull is settled")
	t.eq(Recreation.pct_stakes(Recreation.pct_left(s2, "p0"), plate("payroll"))[-1], 113, "the list's top is what is left")
	t.check(TestRec.of_type(stake_at(r, s2, 0, 150).events, "recStaked").is_empty(), "150 is no longer offered")
	var all := stake_at(r, s2, 0, 113)
	t.eq(TestRec.of_type(all.events, "recStaked").size(), 1, "all that is left is taken")
	t.eq(int(Recreation.allowance(all.state, "p0")["left"]), 0, "and the allowance is spent")
	# Credits under the allowance: the list is from the credits.
	var poor := home(true, "rc1-poor", 600, 60)
	t.eq(Recreation.pct_left(poor[1], "p0"), 60, "60 credits and 150 allowed: 60")
	t.eq(TestRec.of_type(stake_at(poor[0], poor[1], 0, 60).events, "recStaked").size(), 1, "100 in 100 of it is taken")

func test_every_offered_stake_is_taken(t: T) -> void:
	var rng := Rng.make_rng("rc1-take")
	var n := 0
	var bad := ""
	for k in 6:
		var share := rng.int_in(0, 4000)
		var credits := rng.int_in(1, 1500)
		var h := home(true, "rc1-take-%d" % k, share, credits)
		var left := Recreation.pct_left(h[1], "p0")
		for bay in 3:
			for v in Recreation.pct_stakes(left, plate(BAYS[bay])):
				var x := stake_at(h[0], h[1], bay, v)
				n += 1
				if TestRec.of_type(x.events, "recStaked").size() != 1 and bad == "":
					bad = "%s %d of %d left refused %s" % [BAYS[bay], v, left, str(TestRec.of_type(x.events, "recRefused"))]
	t.check(n > 30 and bad == "", "%d offered stakes at random allowances and credits, each taken by the host (%s)" % [n, bad])

## RC1b, the judge's first should: a stake the player saw is not refused because the credits moved between the frame
## and the tick. Any whole step inside what is left, STAKE_MAX and the credits is taken; everything else is refused
## before any money moves.
static func _refused_and_still(t: T, x: Run.RunStep, s: Run.RunState, why: String, what: String) -> void:
	var refused := TestRec.of_type(x.events, "recRefused")
	t.check(TestRec.of_type(x.events, "recStaked").is_empty() and refused.size() == 1 and str(refused[0]["why"]) == why,
		"%s: refused \"%s\" (%s)" % [what, why, str(refused)])
	t.eq(TestRec.credits(x.state, "p0"), TestRec.credits(s, "p0"), "%s: no credit moved" % what)
	t.eq(Recreation.allowance(x.state, "p0"), Recreation.allowance(s, "p0"), "%s: the allowance as it was" % what)

func test_a_stake_between_the_steps_is_taken(t: T) -> void:
	var p := plate("payroll")
	var b := plate("twenty_one")
	t.eq(Recreation.pct_refusal(150, 1000, p, 20), "", "20 of 150 at THE PAYROLL: between the steps, taken")
	t.eq(Recreation.pct_refusal(150, 1000, b, 38), "", "38 of 150 at TWENTY-ONE: a whole step, taken")
	t.eq(Recreation.pct_refusal(150, 1000, b, 37), "stake", "37 at TWENTY-ONE: not a whole step")
	t.eq(Recreation.pct_refusal(150, 1000, p, 0), "stake", "nothing staked")
	t.eq(Recreation.pct_refusal(150, 1000, p, 151), "stake", "past what is left")
	t.eq(Recreation.pct_refusal(2000, 5000, p, Recreation.STAKE_MAX + 1), "stake", "past the wire's limit")
	t.eq(Recreation.pct_refusal(60, 60, p, 61), "poor", "past the credits")
	for left: int in [1, 2, 7, 40, 150, 1001, 5000]:
		for pl: Dictionary in [p, b]:
			for v in Recreation.pct_stakes(left, pl):
				if Recreation.pct_refusal(left, left, pl, v) != "":
					t.check(false, "the offered %d of %d is refused" % [v, left])
	# Through the host: 150 left.
	var h := home(true, "rc1b-between", 600, 1000)
	var r: HostRules = h[0]
	var s: Run.RunState = h[1]
	var a := stake_at(r, s, 0, 20)
	var st := TestRec.of_type(a.events, "recStaked")
	t.check(st.size() == 1 and int(st[0]["stake"]) == 20 and int(st[0]["left"]) == 130, "20 of 150, on no list, is taken; 130 left (%s)" % str(st))
	t.eq(TestRec.credits(a.state, "p0"), 980, "and leaves the wallet")
	t.eq(TestRec.of_type(stake_at(r, s, 1, 38).events, "recStaked").size(), 1, "TWENTY-ONE takes 38, a whole step on no list")
	_refused_and_still(t, stake_at(r, s, 1, 37), s, "stake", "TWENTY-ONE 37")
	_refused_and_still(t, stake_at(r, s, 0, 0), s, "stake", "a stake of 0")
	_refused_and_still(t, stake_at(r, s, 0, 151), s, "stake", "151 of 150 left")
	# The judge's case: the list was made at 30 credits (100 in 100 is 30, 75 is 22); the credits are 35 at the tick.
	var was := Recreation.pct_stakes(30, p)
	var now := home(true, "rc1b-stale", 0, 35)
	t.eq(Recreation.pct_left(now[1], "p0"), 35, "35 credits, 40 allowed: 35")
	for v: int in [22, 30]:
		t.check(was.has(v) and not Recreation.pct_stakes(35, p).has(v), "%d was offered at 30 credits and is not at 35" % v)
		t.eq(TestRec.of_type(stake_at(now[0], now[1], 0, v).events, "recStaked").size(), 1, "the %d shown a frame before is taken" % v)
	# Under the allowance by the credits: past them is refused as "poor", naming the savings.
	var poor := home(true, "rc1b-poor", 600, 60)
	_refused_and_still(t, stake_at(poor[0], poor[1], 0, 61), poor[1], "poor", "61 with 60 credits")
	# The wire's limit: 2000 may be staked, 1000 is the most one stake can be.
	var rich := home(true, "rc1b-rich", 8000, 5000)
	t.eq(Recreation.pct_left(rich[1], "p0"), 2000, "a quarter of 8000 may be staked")
	_refused_and_still(t, stake_at(rich[0], rich[1], 0, Recreation.STAKE_MAX + 1), rich[1], "stake", "1001")
	t.eq(TestRec.of_type(stake_at(rich[0], rich[1], 0, Recreation.STAKE_MAX).events, "recStaked").size(), 1, "1000 is taken")

## RC1b: off, the rule above does not reach the host: a stake between the printed ones is refused as before.
func test_off_a_stake_between_is_refused(t: T) -> void:
	var h := home(false, "rc1b-off", 600, 1000)
	t.check(not (h[1] as Run.RunState).rec_pct, "off")
	for v: int in [21, 38, 6]:
		_refused_and_still(t, stake_at(h[0], h[1], 0, v), h[1], "stake", "off, %d at THE PAYROLL" % v)
	_refused_and_still(t, stake_at(h[0], h[1], 1, 38), h[1], "stake", "off, 38 at TWENTY-ONE")

# ---------------------------------------------------------------------------------------------
# 3. The pay limit, the double.

static func _ask(pct: bool, name: String) -> Ask:
	var a := Ask.new()
	a._cfg = Recreation.cfg(StringName(name))
	a._plate = plate(name)
	a.pct = pct
	a.t = 1.0
	return a

func test_the_pay_limit_follows_the_stake(t: T) -> void:
	t.eq(Ask.top_pay(plate("payroll"), 150), 7500, "THREE STAMPS on 150 pays 7500")
	t.eq(Ask.top_pay(plate("twenty_one"), 150), 375, "a natural on 150 pays 375")
	Ask.capture = true
	Ask.faults = []
	var on := _ask(true, "payroll")
	var play := {"id": 1, "bay": 0, "machine": "payroll", "stake": 150}
	on.booked = {1: {"stake": 150, "line": "", "pay": 0, "reveal": -1.0}}
	t.check(on.decide(play, "three_stamps", 7500, 2.0), "with the flag: the top pay on a big stake is booked")
	t.eq(Ask.faults.size(), 0, "and is no fault")
	var off := _ask(false, "payroll")
	var play2 := {"id": 2, "bay": 0, "machine": "payroll", "stake": 150}
	off.booked = {2: {"stake": 150, "line": "", "pay": 0, "reveal": -1.0}}
	t.check(not off.decide(play2, "three_stamps", 7500, 2.0), "without it: past max_pay is refused")
	t.eq(Ask.faults.size(), 1, "as a fault, as before")
	Ask.capture = false
	Ask.faults = []

## Stakes `stake` at TWENTY-ONE and asks the base for the double, as the table's turn does.
static func _double_after(stake: int) -> Array:
	var h := home(true, "rc1-double", 600, 1000)
	var r: HostRules = h[0]
	var x := stake_at(r, h[1], 1, stake)
	var s := x.state.copy()
	var rec: Recreation.RecState = (s.recreation as Recreation.RecState).copy()
	s.recreation = rec
	var play := Recreation._open_play_of(rec, "p0")
	var events: Array[Dictionary] = []
	var al := Recreation.allowance(s, "p0")
	var asked := Recreation.double_ok(int(al["left"]), TestRec.credits(s, "p0"), stake)
	var booked := Recreation._ask_for(s, rec, s.t, &"twenty_one", events).raise(play, stake)
	return [asked, booked, events, TestRec.credits(s, "p0")]

func test_the_double(t: T) -> void:
	for pair: Array in [[112, false], [150, false], [74, true], [36, true], [2, true]]:
		var got := _double_after(int(pair[0]))
		t.eq(bool(got[1]), bool(pair[1]), "a stake of %d of 150: the double is %s" % [int(pair[0]), "booked" if pair[1] else "refused"])
		t.eq(bool(got[0]), bool(got[1]), "double_ok says the same before it is offered")
		if not bool(pair[1]):
			var ref := TestRec.of_type(got[2], "recRefused")
			t.check(ref.size() == 1 and str(ref[0]["why"]) == "spent", "refused as \"spent\" (%s)" % str(ref))
			t.eq(int(got[3]), 1000 - int(pair[0]), "and nothing more taken")
		else:
			t.eq(TestRec.of_type(got[2], "recRaised").size(), 1, "booked as a raise")

# ---------------------------------------------------------------------------------------------
# 4. The plate, the block, the wire; off.

func test_the_plate_without_its_stake_row(t: T) -> void:
	for name: String in BAYS:
		var pl := plate(name)
		var rows := Recreation.plate_rows(pl)
		var pct_rows := Recreation.plate_rows(pl, true)
		var staked := rows.filter(func(x: String) -> bool: return x.begins_with("STAKE "))
		t.eq(staked.size(), 1, "%s: the plate prints one stake row" % name)
		t.check(pct_rows.filter(func(x: String) -> bool: return x.begins_with("STAKE ")).is_empty(), "%s: with percent stakes, none" % name)
		var rest := rows.filter(func(x: String) -> bool: return not x.begins_with("STAKE "))
		t.eq(pct_rows, rest, "%s: every other row, odds and pays, as before" % name)

func test_the_block_and_the_wire(t: T) -> void:
	var on := home(true, "rc1-block", 600, 1000)
	var off := home(false, "rc1-block", 600, 1000)
	var b_on: Dictionary = Recreation.block(on[1])
	var b_off: Dictionary = Recreation.block(off[1])
	t.check(bool(b_on.get("pct", false)), "the block says so with the flag")
	t.check(not b_off.has("pct"), "and has no such field without it")
	t.eq(Protocol.enc_rec(b_off).size(), 5, "off: the wire's block is five as before")
	var e_on := Protocol.enc_rec(b_on)
	t.eq(e_on.size(), 6, "on: one more element")
	var c := Protocol._V.new()
	var back := Protocol.dec_rec(c, JSON.parse_string(JSON.stringify(e_on)))
	t.check(not c.bad and bool(back.get("pct", false)), "and it comes back")
	var c2 := Protocol._V.new()
	var back2 := Protocol.dec_rec(c2, JSON.parse_string(JSON.stringify(Protocol.enc_rec(b_off))))
	t.check(not c2.bad and not back2.has("pct"), "off comes back without it")
	var forged := e_on.duplicate()
	forged[5] = 2
	var c3 := Protocol._V.new()
	Protocol.dec_rec(c3, JSON.parse_string(JSON.stringify(forged)))
	t.check(c3.bad, "anything but 1 there is refused")

func test_off_changes_nothing(t: T) -> void:
	var h := home(false, "rc1-off", 600, 1000)
	var r: HostRules = h[0]
	var s: Run.RunState = h[1]
	t.check(not s.rec_pct and not r.rec_pct, "off")
	var x := stake_at(r, s, 0, 20)
	t.eq(TestRec.of_type(x.events, "recStaked").size(), 1, "a printed stake (20) is taken")
	for wrong: int in [37, 15, 150]:
		var y := stake_at(r, s, 0, wrong)
		var ref := TestRec.of_type(y.events, "recRefused")
		t.check(ref.size() == 1 and str(ref[0]["why"]) == "stake", "%d is not printed: refused \"stake\"" % wrong)
	var tw := stake_at(r, s, 1, 10)
	t.eq(TestRec.of_type(tw.events, "recStaked").size(), 1, "TWENTY-ONE's printed 10 is taken")
	for name: String in BAYS:
		t.eq(Recreation.plate_rows(plate(name)), Recreation.plate_rows(plate(name), false), "%s: the plate rows as before" % name)

## The table on screen: after a stake of more than half of what was left, the turn's keys say why there is no double,
## and a double sent anyway is refused; after half, the double is offered and booked. Without the flag's word the
## prompt is as before.
func test_the_table_says_why_there_is_no_double(t: T) -> void:
	var saved := T21.quick_table()
	var seen := {}
	for k in 16:
		for pair: Array in [[112, false], [74, true]]:
			if seen.has(pair[1]):
				continue
			var h := home(true, "rc1-t21-%d" % k, 600, 1000, ["twenty_one"])
			var r: HostRules = h[0]
			var ids: Array = ["p0"]
			var x := T21.tick(r, h[1], ids, {"p0": ["stake", int(pair[0])]})
			x = T21.until(r, x, ids, func(st: Run.RunState) -> bool: return StringName(T21.bay(st)["state"]) not in [&"call", &"deal"], 10.0)
			if StringName(T21.bay(x.state)["state"]) != &"turn" or T21.cards(T21.play_of(x.state, "p0")).size() != 2:
				continue
			seen[pair[1]] = true
			var blk: Dictionary = Recreation.block(x.state)
			var v := T21._view()
			v.frame(blk["bays"][0], RecView.plays_at(blk, 0), x.state.t, 0.016)
			var al := Recreation.allowance(x.state, "p0")
			v.set_purse(int(al["left"]), TestRec.credits(x.state, "p0"))
			var rows := RecView.plays_at(blk, 0)
			var plain: String = v.prompt("p0", rows)
			t.eq(v.no_double_now("p0", rows), "", "%d of 150: without the word, no reason given, as before" % int(pair[0]))
			v.say_no_double = true
			var said: String = v.prompt("p0", rows)
			t.eq(said, plain, "%d of 150: the turn's keys are the same either way (%s)" % [int(pair[0]), said])
			if not bool(pair[1]):
				t.check(not plain.contains("DOUBLE"), "%d of 150: no double offered (%s)" % [int(pair[0]), plain])
				t.eq(v.no_double_now("p0", rows), T21.TableView.NO_DOUBLE_ALLOWANCE, "%d of 150: the reason, for the allowance line" % int(pair[0]))
				t.eq(v.request(&"hold", "p0", rows), [], "and holding F sends nothing")
			else:
				t.check(said.ends_with("HOLD F  DOUBLE"), "%d of 150: the double is offered (%s)" % [int(pair[0]), said])
				t.eq(v.no_double_now("p0", rows), "", "and no reason is given")
			v.free()
			var y := T21.tick(r, x.state, ids, {"p0": ["act", TwentyOne.ACT_DOUBLE]})
			if bool(pair[1]):
				t.eq(TestRec.of_type(y.events, "recRaised").size(), 1, "%d: the double is booked" % int(pair[0]))
			else:
				var no := TestRec.of_type(y.events, "recRefused")
				t.check(no.size() == 1 and str(no[0]["why"]) == "spent", "%d: a double sent by hand is refused \"spent\" (%s)" % [int(pair[0]), str(no)])
	T21.restore(saved)
	t.check(seen.size() == 2, "both hands were dealt (%s)" % str(seen))

# ---------------------------------------------------------------------------------------------
# 8. The bay's own view (client/recreation/rec_view.gd): with the block's "pct", E steps through exactly the stakes the
#    host takes, the world plate prints no stake row, and TWENTY-ONE's view is told to say why there is no double;
#    without it, the printed stakes and rows as before.

const PrisonView = preload("res://client/prison_view.gd")

func test_the_bay_offers_exactly_the_host_stakes(t: T) -> void:
	for on: bool in [true, false]:
		for share: int in [0, 600, 4000]:
			var h := home(on, "rc1-view-%d" % share, share, 1000)
			var r: HostRules = h[0]
			var s: Run.RunState = h[1]
			var c := Protocol._V.new()
			var blk: Dictionary = Protocol.dec_rec(c, JSON.parse_string(JSON.stringify(Protocol.enc_rec(Recreation.block(s)))))
			t.check(not c.bad, "the block comes off the wire")
			var lv := Level.new()
			lv.build(PrisonView.plain_plan(true), "prison")
			(Engine.get_main_loop() as SceneTree).root.add_child(lv)
			var pv: PrisonView = lv.get_meta(&"prison")
			var rv := RecView.new()
			for i in BAYS.size():
				var sp := PrisonView.rec_stake_spot(i)
				var me := {"x": sp.x, "z": sp.y, "level": 0}
				rv.update(lv, pv, blk, me, "p0", s.t, 0.016, {}, 1000)
				rv.update(lv, pv, blk, me, "p0", s.t, 0.016, {}, 1000)
				var offered: Array[int] = []
				var p := plate(BAYS[i])
				var left_now := Recreation.pct_left(s, "p0")
				for k in 10:
					var m := RegEx.create_from_string("^F  STAKE (\\d+)( \\((\\d+)%\\))?(    E  CHANGE)?$").search(rv.prompt)
					t.check(m != null, "%s %s: the prompt reads as a stake (%s)" % ["on" if on else "off", BAYS[i], rv.prompt])
					if m == null:
						break
					var st := int(m.get_string(1))
					if st not in offered:
						offered.append(st)
					if on:
						# The share it stands for: the largest of the data's percents that gives this stake.
						var want_pct := -1
						for q: int in Recreation.stake_pcts():
							if clampi(left_now * q / 100 / Recreation.stake_step(p) * Recreation.stake_step(p), Recreation.stake_step(p), Recreation.STAKE_MAX / Recreation.stake_step(p) * Recreation.stake_step(p)) == st:
								want_pct = maxi(want_pct, q)
						t.eq(m.get_string(3), str(want_pct), "%s, %d left: STAKE %d says (%d%%) (%s)" % [BAYS[i], left_now, st, want_pct, rv.prompt])
					else:
						t.eq(m.get_string(2), "", "off: no percent (%s)" % rv.prompt)
					t.check(PixelFont.width(rv.prompt) * 2.0 <= 640.0, "the prompt fits 640 pixels (%s)" % rv.prompt)
					rv.step_stake()
				offered.sort()
				var want: Array[int] = []
				if on:
					want = Recreation.pct_stakes(Recreation.pct_left(s, "p0"), p)
				else:
					var left := int(Recreation.allowance(s, "p0")["left"])
					for st: Variant in p.get("stakes", []):
						if int(st) <= left:
							want.append(int(st))
				t.eq(offered, want, "%s, banked %d, %s: E steps through %s" % ["on" if on else "off", share, BAYS[i], str(want)])
				for st in offered:
					var y := stake_at(r, s, i, st)
					t.check(TestRec.of_type(y.events, "recRefused").is_empty(), "%s %s: the host takes the offered %d" % ["on" if on else "off", BAYS[i], st])
				var rows: Array = pv.rec_plate_rows[i]
				var has_stake_row := rows.any(func(row: Variant) -> bool: return str(row).begins_with("STAKE "))
				t.check(has_stake_row != on, "%s %s: the world plate %s a stake row (%s)" % ["on" if on else "off", BAYS[i], "has no" if on else "keeps its", str(rows)])
				var v: Node3D = rv.views.get(i)
				if BAYS[i] == "payroll" and v != null:
					# The Payroll's painted stake buttons: RC1b, none with the flag (blank ones looked unfinished from the
					# staking spot), and no STAKE stencilled over where they were; its 5 / 10 / 20 and the stencil without.
					var painted: Array = v.get("buttons")
					t.eq(painted.size(), 0 if on else 3, "%s: the Payroll's stake buttons are %s" % ["on" if on else "off", "gone" if on else "the printed 5, 10, 20"])
					t.eq(v.find_children("StakeBlank*", "", true, false).size(), 0, "no blank button faces")
					t.eq(v.find_children("StakeStencil", "", true, false).size(), 0 if on else 1, "%s: the STAKE stencil %s" % ["on" if on else "off", "is gone too" if on else "is there"])
					t.check(on == v.find_children("Stake5", "", true, false).is_empty(), "and no button reads 5 with the flag")
				if v != null and "say_no_double" in v:
					t.eq(bool(v.get("say_no_double")), on, "%s: TWENTY-ONE's view says why there is no double only with the flag" % ("on" if on else "off"))
			lv.free()

## RC1b, the judge's second should: the picked stake is kept by its share, not its place in the list. Picked at 150
## left, the list then made shorter (10 or 3 left): the pick is the stake that stands for the same percent, never a
## bigger share, and never all that is left unless 100 in 100 was picked.
static func _view_at_payroll(blk: Dictionary, s: Run.RunState) -> Array:
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	(Engine.get_main_loop() as SceneTree).root.add_child(lv)
	var pv: PrisonView = lv.get_meta(&"prison")
	var rv := RecView.new()
	var sp := PrisonView.rec_stake_spot(0)
	var me := {"x": sp.x, "z": sp.y, "level": 0}
	rv.update(lv, pv, blk, me, "p0", s.t, 0.016, {}, 1000)
	rv.update(lv, pv, blk, me, "p0", s.t, 0.016, {}, 1000)
	return [lv, pv, rv, me]

func test_the_pick_is_kept_by_its_share(t: T) -> void:
	t.eq(RecView.pick_for_pct([1, 3, 5], 3), 1, "the stake itself when it is there")
	t.eq(RecView.pick_for_pct([1, 3, 5], 4), 1, "else the largest under it, never a bigger one")
	t.eq(RecView.pick_for_pct([2, 4], 1), 0, "else the smallest")
	# [picked percent, left after, the stake and percent the prompt must show]. At 10 left THE PAYROLL offers
	# 1, 2, 5, 7, 10: the third place (25 in 100 at 150) would be 5 (50 in 100); at 3 left 1, 2, 3: the fifth place
	# (75) clamps to 3, all that is left.
	for c: Array in [[25, 10, "F  STAKE 2 (25%)    E  CHANGE"], [75, 3, "F  STAKE 2 (75%)    E  CHANGE"],
			[100, 10, "F  STAKE 10 (100%)    E  CHANGE"], [1, 10, "F  STAKE 1 (10%)    E  CHANGE"]]:
		var h := home(true, "rc1b-keep", 600, 1000)
		var s: Run.RunState = h[1]
		var c0 := Protocol._V.new()
		var blk: Dictionary = Protocol.dec_rec(c0, JSON.parse_string(JSON.stringify(Protocol.enc_rec(Recreation.block(s)))))
		var got := _view_at_payroll(blk, s)
		var lv: Level = got[0]
		var rv: RecView = got[2]
		var want := " (%d%%)" % int(c[0])
		for k in 8:
			if rv.prompt.contains(want):
				break
			rv.step_stake()
		t.check(rv.prompt.contains(want), "picked %d in 100 at 150 left (%s)" % [int(c[0]), rv.prompt])
		# The list gets shorter: p0 has staked all but c[1] of 150.
		var b2 := blk.duplicate(true)
		b2["allow"] = [["p0", 150, 150 - int(c[1])]]
		rv.update(lv, got[1], b2, got[3], "p0", s.t, 0.016, {}, 1000)
		t.eq(rv.prompt, str(c[2]), "picked %d in 100, %d left: the same share" % [int(c[0]), int(c[1])])
		var m := RegEx.create_from_string("STAKE (\\d+)").search(str(c[2]))
		t.eq(rv.request(&"use"), ["stake", int(m.get_string(1))], "and F sends that stake")
		lv.free()

## The allowance line with the reason fits the smallest picture (640 x 360) and the usual one, at the HUD's own scale,
## with five-figure numbers; without a reason the line is as before.
func test_the_reason_fits_the_allowance_line(t: T) -> void:
	t.eq(RecView.with_no_double("ALLOWANCE LEFT 10 OF 40", ""), "ALLOWANCE LEFT 10 OF 40", "no reason: the line as before")
	t.eq(RecView.with_no_double("", T21.TableView.NO_DOUBLE_ALLOWANCE), "", "no line outside the room: nothing")
	# RC1b, the judge's fifth should: plain words, not jargon (the owner asked for less text).
	t.eq(T21.TableView.NO_DOUBLE_ALLOWANCE, "CANNOT DOUBLE", "the allowance reason in plain words")
	t.eq(T21.TableView.NO_DOUBLE_SAVINGS, "NO DOUBLE: CREDITS", "the other reason, in the one word for money (TX2)")
	t.eq(RecView.with_no_double("ALLOWANCE LEFT 10 OF 40", T21.TableView.NO_DOUBLE_ALLOWANCE), "ALLOWANCE LEFT 10 OF 40    CANNOT DOUBLE", "the line with it")
	for reason: String in [T21.TableView.NO_DOUBLE_ALLOWANCE, T21.TableView.NO_DOUBLE_SAVINGS]:
		for res: Vector2 in [Vector2(640, 360), Vector2(1280, 720)]:
			var h := Hud.new()
			h.size = res
			h.rec_line = RecView.with_no_double("ALLOWANCE LEFT 99999 OF 99999", reason)
			var px := h._scale()
			var at := h.rec_line_at(px)
			var w := PixelFont.width(h.rec_line) * px
			t.check(at.x >= 0.0 and at.x + w <= res.x, "%s: \"%s\" fits (%.0f to %.0f of %.0f)" % [str(res), h.rec_line, at.x, at.x + w, res.x])
			h.free()

## The longest stake prompt with its share fits the smallest picture at the HUD's scale.
func test_the_share_prompt_fits(t: T) -> void:
	var longest := RecView.stake_prompt(Recreation.STAKE_MAX, true, 100)
	t.eq(longest, "F  STAKE 1000 (100%)    E  CHANGE", "the prompt names the share")
	t.eq(RecView.stake_prompt(20, true), "F  STAKE 20    E  CHANGE", "without a share, as before")
	var h := Hud.new()
	h.size = Vector2(640, 360)
	t.check(PixelFont.width(longest) * h._scale() <= 640.0, "%s fits 640 pixels (%.0f)" % [longest, PixelFont.width(longest) * h._scale()])
	h.free()
	t.eq(Recreation.pct_of_stakes(7, plate("twenty_one")), {2: 50, 4: 75, 6: 100}, "7 left at TWENTY-ONE: 2 is 50 in 100 (1, 10, 25 and 50 all give 2), 4 is 75, 6 is 100")

## The judge: the plate's last column (PAYS) stands clear of the plate's right edge line, so the turned plate's frame
## and edge never take its last digits: no ink in the EDGE_CLEAR columns before the edge (it was 2), on every
## machine's plate, as printed with and without percentage stakes.
const EDGE_CLEAR := 5
## The plate's ink as stored in an 8-bit picture (is_equal_approx alone misses it: 0.1 is kept as 26/255).
static func _is_ink(c: Color) -> bool:
	var k := PrisonView.REC_PLATE_INK
	return absf(c.r - k.r) < 0.01 and absf(c.g - k.g) < 0.01 and absf(c.b - k.b) < 0.01
func test_the_last_column_is_clear_of_the_edge(t: T) -> void:
	for name: String in BAYS:
		for pct: bool in [false, true]:
			var rows := PrisonView.rec_plate_wrap(Recreation.plate_rows(plate(name), pct), [""])
			var img := PrisonView.rec_plate_image(rows)
			var w := img.get_width()
			t.eq(w, PrisonView.rec_plate_px_w(), "%s: the picture is the plate's width" % name)
			var inked := 0
			for x in range(w - 1 - EDGE_CLEAR, w - 1):
				for y in range(1, img.get_height() - 1):
					if _is_ink(img.get_pixel(x, y)):
						inked += 1
			t.eq(inked, 0, "%s (pct %s): nothing printed in the last %d columns before the edge" % [name, str(pct), EDGE_CLEAR])
	# The widest row a plate can hold (REC_PLATE_CHARS characters): the real plates' rows are shorter today, so this
	# is what holds the margin for any longer line later. Its last glyph really reaches the margin, and no further.
	for ch: String in ["M", "8"]:
		var img := PrisonView.rec_plate_image([ch.repeat(PrisonView.REC_PLATE_CHARS)])
		var w := img.get_width()
		var ink_at := func(x: int) -> int:
			var n := 0
			for y in range(1, img.get_height() - 1):
				if _is_ink(img.get_pixel(x, y)):
					n += 1
			return n
		var inked := 0
		for x in range(w - 1 - EDGE_CLEAR, w - 1):
			inked += int(ink_at.call(x))
		t.eq(inked, 0, "a full row of %d %s: nothing printed in the last %d columns before the edge" % [PrisonView.REC_PLATE_CHARS, ch, EDGE_CLEAR])
		t.check(int(ink_at.call(w - 2 - EDGE_CLEAR)) > 0, "a full row of %s reaches the column just inside the margin" % ch)
