# G3, TWENTY-ONE (sim/recreation/twenty_one.gd, client/recreation/twenty_one_view.gd; the Recreation Room's machine
# contract).
#   1. The plate is honest: 100,000 hands played the plain way (hit below 17, stand on 17 or more, never double) return
#      what it prints, inside the base's band; the bust chance a player is shown is exact for the cards not face up.
#   2. The hand: the dealer stands on every 17; natural, tie, bust, win, loss and a double each settle by the player's
#      own hand against the one dealer hand, one to four seats.
#   3. The join call, the turns in seat order and the turn clock that stands a silent player.
#   4. The allowance: a double that would break it is never offered and is refused when sent by hand.
#   5. Lights out before the deal refunds, after it the hand stands; a player who leaves mid-hand is settled the same.
#   6. Two clients with 200 ms of delay see the same cards at the same moment; no card, above all the face-down one,
#      reaches a client before the host shows it; the pack is the host's secret.
#   7. On screen: inside the bay and clear of the plate, cards readable from the rail, the prompt and keys, the lines.
#   8. Off: `twentyone=0` leaves bay 2 as it was (OUT OF ORDER); with the room off nothing changes.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Prison = preload("res://sim/prison.gd")
const HostRules = preload("res://net/host_rules.gd")
const Recreation = preload("res://sim/recreation.gd")
const Ask = preload("res://sim/recreation/ask.gd")
const TwentyOne = preload("res://sim/recreation/twenty_one.gd")
const TableView = preload("res://client/recreation/twenty_one_view.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const PrisonView = preload("res://client/prison_view.gd")
const TestRec = preload("res://tests/test_recreation.gd")
const Net = preload("res://tests/test_recreation_net.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Transport = preload("res://net/transport.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")

const DT := 0.05
const BAYS := ["twenty_one", "coin", "tails_coin"]
const IDS4: Array[String] = ["p0", "p1", "p2", "p3"]
## The plate's keep-clear box (as tests/test_rec_wheel.gd).
const CLEAR_X := Vector2(-1.45, -0.38)
const CLEAR_Y := 0.9
const CLEAR_Z := Vector2(-1.95, -1.15)
## G3B: six rows (the live bust chance is the odds printed as a player chooses; the per-result chances stay in the data).
const PLATE_ROWS: Array[String] = ["TWENTY-ONE", "STAKE 10 OR 20", "DEALER STANDS ON 17", "NATURAL PAYS 5 FOR 2",
	"WIN 2 FOR 1, TIE BACK", "RETURNS 94 IN 100"]

static func cfg() -> Dictionary:
	return Recreation.cfg(&"twenty_one")

## The table's waits made short (the rules read the data's block; the clock of a turn is kept), restored by `restore`.
static func quick_table() -> Dictionary:
	var c := cfg()
	var saved := {}
	for key: String in ["call", "card", "hold"]:
		saved[key] = c.get(key)
	c["call"] = 0.3
	c["card"] = 0.05
	c["hold"] = 0.1
	return saved

static func restore(saved: Dictionary) -> void:
	var c := cfg()
	for key: String in saved:
		c[key] = saved[key]

static func fast() -> Dictionary:
	var c := cfg().duplicate(true)
	c["call"] = 0.0
	c["card"] = 0.0
	c["hold"] = 0.0
	return c

static func home(seed: String, credits: Dictionary, ids: Array[String] = TestRec.IDS) -> Array:
	return TestRec.home(seed, credits, BAYS, ids)

static func bodies(ids: Array) -> Dictionary:
	var out := {}
	for id: String in ids:
		out[id] = TestRec.at_bay(0)
	return out

static func tick(rules: HostRules, s: Run.RunState, ids: Array, asks: Dictionary = {}) -> Run.RunStep:
	return TestRec.tick(rules, s, bodies(ids), asks)

static func bay(s: Run.RunState) -> Dictionary:
	return (s.recreation as Recreation.RecState).bays[0]

static func play_of(s: Run.RunState, id: String) -> Dictionary:
	return Recreation._open_play_of(s.recreation, id)

static func cards(p: Dictionary) -> Array:
	return TwentyOne._cards(p)

static func state(p: Dictionary) -> int:
	return TwentyOne._state(p)

## Ticks (no acts) until `pred(state)` or `secs` pass; returns the last step.
static func until(rules: HostRules, r: Run.RunStep, ids: Array, pred: Callable, secs: float) -> Run.RunStep:
	var t0 := r.state.t
	while not pred.call(r.state) and r.state.t < t0 + secs:
		r = tick(rules, r.state, ids)
	return r

# ---------------------------------------------------------------------------------------------
# 1. The plate and the bust chance.

func test_the_plate_holds_for_the_plain_player(t: T) -> void:
	var m := Recreation.machine(&"twenty_one")
	t.check(m != null and m.machine_name() == &"twenty_one", "the table loads under its own name")
	t.eq(m.seats(cfg()), 4, "one to four convicts at the table")
	var p := m.plate(cfg())
	t.check(bool(Recreation.plate_sums(p, cfg())["ok"]), "its sums hold (%s)" % Recreation.plate_sums(p, cfg())["why"])
	t.check(int(p["returns"]) >= 90 and int(p["returns"]) <= 96, "the printed return is inside the base's band (%d)" % int(p["returns"]))
	t.eq(Recreation.plate_rows(p), PLATE_ROWS, "the plate prints the rule, the pays and the return, in numbers, in six rows")
	t.check(PLATE_ROWS.all(func(r: String) -> bool: return r.length() <= Recreation.TABLE_COLS), "no row wider than a plate's table row")
	# The base's check: the plain player (the machine's auto: hit below 17, stand on 17 or more, never double), four to
	# a hand on one dealer, 100,000 hands, inside 0.5 in 100 of the plate, every line inside its band.
	var n := 100000
	var got := Recreation.check_plate(m, fast(), n, "twenty-one-plain", 4)
	t.check(bool(got["ok"]), "100,000 plain hands return what the plate prints (%s; returns %.2f, %s)" % [got["why"], got["returns"], str(got["lines"])])
	t.note("twenty-one, %d plain hands: returns %.2f in 100, %s" % [n, got["returns"], str(got["lines"])])
	# With the real waits the same machine settles the same way (a few hands).
	var real := Recreation.check_plate(m, cfg(), 200, "twenty-one-real", 4)
	t.check(not (real["lines"] as Dictionary).is_empty(), "with the real call and the laying of cards, hands still settle (%s)" % real["why"])

func test_the_bust_chance_is_exact_for_what_is_seen(t: T) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2112
	var bad := 0
	for k in 3000:
		var pack: Array = []
		for c in 52:
			pack.append(c)
		for i in range(51, 0, -1):
			var j := rng.randi_range(0, i)
			var x: Variant = pack[i]
			pack[i] = pack[j]
			pack[j] = x
		var mine: Array = pack.slice(0, rng.randi_range(2, 4))
		var shown: Array = pack.slice(6, 6 + rng.randi_range(1, 12))
		var seen := mine + shown
		# Brute force: every card not face up, dealt next, and the hand's best count after it.
		var busts := 0
		var left := 0
		for c in 52:
			if seen.has(c):
				continue
			left += 1
			var after := mine.duplicate()
			after.append(c)
			if TwentyOne.best(after) > 21:
				busts += 1
		var o := TwentyOne.bust_odds(mine, TwentyOne.unseen_of(seen))
		if o[0] != busts or o[1] != left or left != 52 - seen.size():
			bad += 1
		var g := 1
		for d in range(1, busts + 1):
			if busts % d == 0 and left % d == 0:
				g = d
		var want := "BUST %d IN %d" % [busts / g, left / g] if busts > 0 else "BUST 0 IN %d" % left
		if TableView.bust_text(mine, seen) != want:
			bad += 1
	t.eq(bad, 0, "the printed bust chance equals a count over every card not face up, in 3000 random mid-hand tables")
	t.eq(TableView.bust_text([9, 4], [9, 4, 22]), "BUST 26 IN 49", "10 and 5 against a dealer's 10: 26 of the 49 cards not seen bust it")
	t.eq(TableView.bust_text([0, 4], [0, 4, 22]), "BUST 0 IN 49", "a soft 16 cannot bust on one card")

# ---------------------------------------------------------------------------------------------
# 2. The hand.

func test_the_dealer_stands_on_17_and_each_line_settles(t: T) -> void:
	# Cards: rank = card % 13 (0 ace ... 9 ten ... 12 king).
	var A := 0
	var C6 := 5
	var C7 := 6
	var C5 := 4
	var K := 12
	var C9 := 8
	t.eq(TwentyOne.dealer_out([A, C6], [K, K], 0)[0], [A, C6], "a soft 17 stands")
	t.eq(TwentyOne.dealer_out([K, C7], [K], 0)[0], [K, C7], "a hard 17 stands")
	t.eq(TwentyOne.dealer_out([K, C6], [C5, K], 0)[0], [K, C6, C5], "16 draws, 21 stands")
	t.eq(TwentyOne.dealer_out([C5, C6], [C5, K], 0)[0], [C5, C6, C5, K], "11 draws to 16, draws again, busts at 26")
	t.eq(TwentyOne.line_of([A, K], [K, C9]), "natural", "a natural against 19 is a natural")
	t.eq(TwentyOne.line_of([A, K], [A, 22]), "push", "natural against natural is a tie")
	t.eq(TwentyOne.line_of([K, C9, C5], [A, K]), "bust", "over 21 is a bust whatever the dealer has")
	t.eq(TwentyOne.line_of([K, C9, 1], [A, K]), "lose", "21 in three cards loses to a dealer natural")
	t.eq(TwentyOne.line_of([K, C9], [K, C7]), "win", "19 beats 17")
	t.eq(TwentyOne.line_of([K, C9], [K, C5, K]), "win", "the dealer's bust pays a standing hand")
	t.eq(TwentyOne.line_of([K, C7], [K, C7]), "push", "17 ties 17")
	t.eq(TwentyOne.line_of([K, C6], [K, C7]), "lose", "16 loses to 17")
	t.eq([TwentyOne.pay_of("natural", 10), TwentyOne.pay_of("win", 20), TwentyOne.pay_of("push", 10), TwentyOne.pay_of("lose", 10), TwentyOne.pay_of("bust", 40)], [25, 40, 10, 0, 0], "natural 5 for 2, win 2 for 1, tie the stake back, loss and bust nothing")

func test_one_to_four_hands_settle_each_by_its_own_cards(t: T) -> void:
	var saved := quick_table()
	var h := home("t21-hands", {"p0": 100000, "p1": 100000, "p2": 100000, "p3": 100000}, IDS4)
	var rules: HostRules = h[0]
	var s: Run.RunState = Run.with_tuning(h[1], {&"rec.allowance_min": 100000.0})
	var seen := {}
	var bad: Array[String] = []
	var rounds := 0
	var doubled := 0
	var limit := 40 if t.quick else 90
	while rounds < limit and not (rounds >= 12 and seen.has("natural") and seen.has("push") and seen.has("bust") and seen.has("win") and seen.has("lose") and doubled > 0):
		rounds += 1
		var sitting: Array[String] = IDS4.slice(0, 1 + rounds % 4)
		var before := {}
		var asks := {}
		for id: String in sitting:
			before[id] = TestRec.credits(s, id)
			asks[id] = ["stake", 10 if id != "p3" else 20]
		var r := tick(rules, s, IDS4, asks)
		var settled := {}
		var final_n := {}
		for _k in 1200:
			# Each seat's way: p0 plain, p1 always stands, p2 doubles when it may, p3 hits below 19.
			var acts := {}
			for id: String in sitting:
				var p := play_of(r.state, id)
				if p.is_empty() or state(p) != TwentyOne.ON_TURN:
					continue
				var cs := cards(p)
				var b := TwentyOne.best(cs)
				match id:
					"p0":
						acts[id] = ["act", TwentyOne.ACT_HIT + cs.size() if b < 17 else TwentyOne.ACT_STAND]
					"p1":
						acts[id] = ["act", TwentyOne.ACT_STAND]
					"p2":
						acts[id] = ["act", TwentyOne.ACT_DOUBLE if cs.size() == 2 else TwentyOne.ACT_STAND]
					"p3":
						acts[id] = ["act", TwentyOne.ACT_HIT + cs.size() if b < 19 else TwentyOne.ACT_STAND]
			for id: String in sitting:
				var p := play_of(r.state, id)
				if not p.is_empty():
					final_n[id] = (p["n"] as Array).duplicate()
			r = tick(rules, r.state, IDS4, acts)
			for e in TestRec.of_type(r.events, "recSettled"):
				settled[str(e["playerId"])] = e
			if settled.size() == sitting.size():
				break
		s = r.state
		var dealer: Array = (bay(s)["n"] as Array).slice(TwentyOne.B_CARDS)
		for id: String in sitting:
			var e: Dictionary = settled.get(id, {})
			if e.is_empty():
				bad.append("round %d: %s never settled" % [rounds, id])
				continue
			var row: Array = []
			for pr: Array in Recreation.block(s)["plays"]:
				if int(pr[0]) == int(e["play"]):
					row = pr
			var hand: Array = (row[7] as Array).slice(TwentyOne.N_CARDS) if not row.is_empty() else []
			var want := TwentyOne.line_of(hand, dealer)
			var dbl := not row.is_empty() and int(row[7][TwentyOne.N_DOUBLED]) == 1
			var stake := (10 if id != "p3" else 20) * (2 if dbl else 1)
			if str(e["line"]) != want or int(e["stake"]) != stake or int(e["pay"]) != TwentyOne.pay_of(want, stake) or TestRec.credits(s, id) != int(before[id]) - stake + int(e["pay"]):
				bad.append("round %d %s: %s on %s v %s, stake %d pay %d" % [rounds, id, str(e["line"]), str(hand), str(dealer), int(e["stake"]), int(e["pay"])])
			if dbl and hand.size() != 3:
				bad.append("round %d %s: a double took %d cards" % [rounds, id, hand.size()])
			seen[str(e["line"])] = int(seen.get(str(e["line"]), 0)) + 1
			doubled += 1 if dbl else 0
		# The table clears before the next hand.
		r = until(rules, r, IDS4, func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) == &"idle", 5.0)
		s = r.state
	restore(saved)
	t.eq(bad, [] as Array[String], "in %d hands of one to four seats every hand settled by its own cards against the one dealer hand" % rounds)
	for line: String in ["natural", "push", "bust", "win", "lose"]:
		t.check(seen.has(line), "a %s came up and settled (%s)" % [line, str(seen)])
	t.check(doubled > 0, "a double was taken: one card, the stake twice (%d)" % doubled)

# ---------------------------------------------------------------------------------------------
# 3. The call, the turns, the clock.

func test_the_join_call_then_turns_in_seat_order_with_a_clock(t: T) -> void:
	var h := home("t21-call", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var ids: Array = ["p0", "p1"]
	var r := tick(rules, h[1], ids, {"p0": ["stake", 10]})
	var t0 := r.state.t
	t.eq(StringName(bay(r.state)["state"]), &"call", "the first stake starts the call")
	t.check(bool(bay(r.state)["open"]), "and stakes stay open in it")
	r = until(rules, r, ids, func(st: Run.RunState) -> bool: return st.t >= t0 + 2.0, 3.0)
	r = tick(rules, r.state, ids, {"p1": ["stake", 20]})
	t.eq(TestRec.of_type(r.events, "recStaked").size(), 1, "a friend sits down two seconds into the call")
	r = until(rules, r, ids, func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) != &"call", 6.0)
	var call := TwentyOne.f_of(cfg(), "call", TwentyOne.CALL)
	t.check(absf(r.state.t - t0 - call) < 0.11, "the deal starts when the call ends (%.2f s after the first stake, call %.1f)" % [r.state.t - t0, call])
	t.check(call >= 3.0 and call <= 6.0, "the call is about four seconds (%.1f)" % call)
	t.check(not bool(bay(r.state)["open"]), "stakes are closed from the deal")
	t.eq((bay(r.state)["n"] as Array).size(), TwentyOne.B_CARDS, "no card is shown at the deal's first tick")
	t.check(cards(play_of(r.state, "p0")).size() + cards(play_of(r.state, "p1")).size() <= 1, "and at most the first card is laid at once: the rest follow one by one")
	var late := TestRec.tick(rules, r.state, {"p0": TestRec.at_bay(0), "p1": TestRec.at_bay(0)}, {})
	r = until(rules, late, ids, func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) != &"deal", 6.0)
	var turn_id := int(bay(r.state)["n"][TwentyOne.B_TURN])
	var first := "p0" if not TwentyOne.is_natural(cards(play_of(r.state, "p0"))) else "p1"
	if StringName(bay(r.state)["state"]) != &"turn":
		t.note("both dealt naturals: no turn to test on this seed")
		return
	t.eq(turn_id, int(play_of(r.state, first)["id"]), "the first seat not holding a natural has the turn (%s)" % first)
	var other := "p1" if first == "p0" else "p0"
	var other_n := cards(play_of(r.state, other)).size()
	r = tick(rules, r.state, ids, {other: ["act", TwentyOne.ACT_HIT + other_n]})
	t.eq(cards(play_of(r.state, other)).size(), other_n, "a seat not on turn cannot hit")
	var first_n := cards(play_of(r.state, first)).size()
	r = tick(rules, r.state, ids, {first: ["act", TwentyOne.ACT_HIT + first_n + 1]})
	t.eq(cards(play_of(r.state, first)).size(), first_n, "a hit sent for a hand the player no longer sees (a late or repeated F) draws nothing")
	var turn := TwentyOne.f_of(cfg(), "turn", TwentyOne.TURN)
	t.check(turn >= 6.0 and turn <= 10.0, "each turn's clock is about eight seconds (%.1f)" % turn)
	var since := float(bay(r.state)["since"])
	r = until(rules, r, ids, func(st: Run.RunState) -> bool: return st.t >= since + turn - 0.2, turn + 1.0)
	t.eq(state(play_of(r.state, first)), TwentyOne.ON_TURN, "a silent player keeps the turn until the clock runs out")
	r = until(rules, r, ids, func(st: Run.RunState) -> bool: return st.t >= since + turn + 0.06, 1.0)
	t.eq(state(play_of(r.state, first)), TwentyOne.STOOD, "then stands")
	t.check(int(bay(r.state)["n"][TwentyOne.B_TURN]) != int(play_of(r.state, first)["id"]), "and the turn moves on")
	# A third convict who comes after the deal is told the table is closed.
	var h3 := home("t21-call", {"p0": 300, "p1": 300, "p2": 300}, ["p0", "p1", "p2"] as Array[String])
	var r3 := tick(h3[0], h3[1], ["p0", "p1", "p2"], {"p0": ["stake", 10]})
	r3 = until(h3[0], r3, ["p0", "p1", "p2"], func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) != &"call", 6.0)
	r3 = tick(h3[0], r3.state, ["p0", "p1", "p2"], {"p2": ["stake", 10]})
	var no := TestRec.of_type(r3.events, "recRefused")
	t.check(no.size() == 1 and str(no[0]["why"]) == "closed", "a stake after the deal is refused: closed (%s)" % str(no))

# ---------------------------------------------------------------------------------------------
# 4. The allowance and the double.

func test_a_double_past_the_allowance_is_not_offered_and_refused(t: T) -> void:
	for k in 12:
		var h := home("t21-cap-%d" % k, {"p0": 30})
		var rules: HostRules = h[0]
		var ids: Array = ["p0"]
		var r := tick(rules, h[1], ids, {"p0": ["stake", 20]})
		r = until(rules, r, ids, func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) not in [&"call", &"deal"], 10.0)
		var p := play_of(r.state, "p0")
		if StringName(bay(r.state)["state"]) != &"turn":
			continue
		t.eq(Recreation.allowance(r.state, "p0")["left"], 10, "30 saved: the allowance is 30, 20 staked, 10 left")
		var v := _view()
		var blk: Dictionary = Recreation.block(r.state)
		v.frame(blk["bays"][0], RecView.plays_at(blk, 0), r.state.t, 0.016)
		v.set_purse(10, 10)
		var rows := RecView.plays_at(blk, 0)
		t.check(not v.prompt("p0", rows).contains("DOUBLE"), "a double that would break the allowance is not offered (%s)" % v.prompt("p0", rows))
		t.eq(v.request(&"hold", "p0", rows), [], "and holding F sends nothing")
		v.set_purse(40, 100)
		t.check(v.prompt("p0", rows).ends_with("HOLD F  DOUBLE"), "with room for it, it is offered (%s)" % v.prompt("p0", rows))
		v.free()
		var r2 := tick(rules, r.state, ids, {"p0": ["act", TwentyOne.ACT_DOUBLE]})
		var no := TestRec.of_type(r2.events, "recRefused")
		var p2 := play_of(r2.state, "p0")
		t.check(no.size() == 1 and str(no[0]["why"]) in ["spent", "poor"], "a double sent by hand is refused (%s)" % str(no))
		t.check(int(p2["stake"]) == 20 and int(p2["n"][TwentyOne.N_DOUBLED]) == 0 and cards(p2).size() == cards(p).size() and state(p2) == TwentyOne.ON_TURN, "and nothing changed: the stake, the cards, the turn")
		t.eq(TestRec.credits(r2.state, "p0"), 10, "no credit moved")
		return
	t.check(false, "no seed gave a hand to test on")

# ---------------------------------------------------------------------------------------------
# 5. Lights out, leaving.

static func _without(s0: Run.RunState, id: String) -> Run.RunState:
	var s := s0.copy()
	var players: Array[Run.RunPlayer] = []
	for pl in s.players:
		if pl.id != id:
			players.append(pl)
	s.players = players
	return s

func test_lights_out_refunds_before_the_deal_and_stands_after(t: T) -> void:
	var h := home("t21-dark", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var ids: Array = ["p0", "p1"]
	var r := tick(rules, h[1], ids, {"p0": ["stake", 20], "p1": ["stake", 10]})
	var dark := r.state.copy()
	dark.lights_out_t = dark.t
	var rd := tick(rules, dark, ids)
	var sd := TestRec.of_type(rd.events, "recSettled")
	t.check(sd.size() == 2 and sd.all(func(e: Dictionary) -> bool: return str(e["how"]) == "refund"), "lights out in the call refunds both stakes (%s)" % str(sd))
	t.eq([TestRec.credits(rd.state, "p0"), TestRec.credits(rd.state, "p1")], [300, 300], "no credit made or lost")
	# After the deal (mid-laying, then on a turn): the hand stands; the dealer's is played out from the same pack.
	var dealt := until(rules, r, ids, func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) == &"deal", 6.0)
	var mid := tick(rules, dealt.state, ids)
	for when: String in ["laying the deal", "on a turn"]:
		if when == "on a turn":
			mid = until(rules, mid, ids, func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) != &"deal", 6.0)
		var s0 := mid.state
		var d2 := s0.copy()
		d2.lights_out_t = d2.t
		var r2 := tick(rules, d2, ids)
		var got := TestRec.of_type(r2.events, "recSettled")
		var ok := got.size() == 2
		for e in got:
			var p := play_of(s0, str(e["playerId"]))
			var pk: Dictionary = p.get("k", {})
			var hand: Array = pk.get("cards", [])
			var dealer: Array = TwentyOne.dealer_out(pk.get("dealer", []), pk.get("pack", []), int(pk.get("next", 0)))[0] if TwentyOne.hard(hand) <= 21 and not TwentyOne.is_natural(hand) else pk.get("dealer", [])
			var want := TwentyOne.line_of(hand, dealer)
			ok = ok and hand.size() >= 2 and str(e["how"]) == "paid" and str(e["closed"]) == "lights_out" and str(e["line"]) == want and int(e["pay"]) == TwentyOne.pay_of(want, int(e["stake"]))
			ok = ok and TestRec.credits(r2.state, str(e["playerId"])) == TestRec.credits(s0, str(e["playerId"])) + int(e["pay"])
		t.check(ok, "lights out %s: each hand stands as dealt and is paid against the dealer's hand played out (%s)" % [when, str(got)])
	# A player who leaves mid-hand is settled at once the same way; the other plays on.
	var on_turn := until(rules, mid, ids, func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) == &"turn", 6.0)
	if StringName(bay(on_turn.state)["state"]) != &"turn":
		t.note("no turn on this seed")
		return
	var gone := _without(on_turn.state, "p0")
	var rl := TestRec.tick(rules, gone, {"p1": TestRec.at_bay(0)})
	var sl := TestRec.of_type(rl.events, "recSettled")
	t.check(sl.size() == 1 and str(sl[0]["playerId"]) == "p0" and str(sl[0]["how"]) == "paid" and str(sl[0]["closed"]) == "left", "a player who leaves mid-hand is settled as standing (%s)" % str(sl))
	var rest := until(rules, rl, ["p1"], func(st: Run.RunState) -> bool: return play_of(st, "p1").is_empty() or str(play_of(st, "p1")["line"]) != "", 20.0)
	t.check(play_of(rest.state, "p1").is_empty() or str(play_of(rest.state, "p1")["line"]) != "", "the other's hand plays on to its result")

# ---------------------------------------------------------------------------------------------
# 6. The network: the same cards at the same moment; nothing before it is shown; the pack is the host's.

func test_two_clients_see_the_same_cards_and_nothing_early(t: T) -> void:
	var saved := Session.deck
	Session.deck = Places.FULL
	var h := TestRec.home("t21-net", {"p0": 300, "p1": 300}, ["twenty_one", "coin", "coin"])
	var rules: HostRules = h[0]
	var net := Transport.MemoryNetwork.new("t21-net:net")
	var host := Host.new(net.connect_peer("host"), "t21-net", TestRec.IDS, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
	host.state = h[1]
	host.place_player("p0", TestRec.at_bay(0))
	host.place_player("p1", TestRec.at_bay(0))
	var clients := {}
	for id: String in TestRec.IDS:
		var tr := net.connect_peer(id)
		net.set_link("host", id, Transport.LinkConfig.make(0.2))
		net.set_link(id, "host", Transport.LinkConfig.make(0.2))
		var c := Client.new(tr, "host", id, 0.0)
		c.floor_deck = rules.deck
		clients[id] = c
	var views := {"p0": _view(), "p1": _view()}
	var bodies := {"p0": TestRec.at_bay(0), "p1": TestRec.at_bay(0)}
	var g := 0.0
	var next_frame := 0.0
	var staked := {}
	var early: Array[String] = []
	var table_gap := 0
	var settled := 0
	var seen_hole_down := false
	var seen_turned := false
	var seen_events := 0
	var end_at := 30.0
	while g < end_at:
		if settled >= 2 and end_at > g + 1.0:
			end_at = g + 1.0
		g += 0.025
		net.now = g
		host.update(g)
		while seen_events < host.event_log.size():
			var le: Host.LoggedEvent = host.event_log[seen_events]
			seen_events += 1
			if str(le.e.get("type")) == "recSettled":
				settled += 1
		var hb: Dictionary = (host.state.recreation as Recreation.RecState).bays[0]
		var hk: Dictionary = hb.get("k", {})
		var hn: Array = hb.get("n", [])
		var shown_d: Array = hn.slice(TwentyOne.B_CARDS) if hn.size() > TwentyOne.B_CARDS else []
		var tables := {}
		for id: String in TestRec.IDS:
			var c: Client = clients[id]
			c.receive(g)
			var rb: Variant = c.rec()
			if not rb is Dictionary:
				continue
			var cb: Array = rb["bays"][0][4]
			var cd: Array = (cb.slice(TwentyOne.B_CARDS) if cb.size() > TwentyOne.B_CARDS else []).map(func(x: Variant) -> int: return int(x))
			# Nothing early: the dealer's cards on a screen are never more than the host has shown, and while the host's
			# face-down card lies, it is nowhere in a screen's cards.
			if cd.size() > shown_d.size() or cd != shown_d.slice(0, cd.size()):
				early.append("%.2f %s dealer %s host shown %s" % [g, id, str(cd), str(shown_d)])
			if hn.size() > TwentyOne.B_HOLE and int(hn[TwentyOne.B_HOLE]) == 1 and (hk.get("dealer", []) as Array).size() > 1:
				seen_hole_down = true
				var hole := int(hk["dealer"][1])
				if cd.has(hole):
					early.append("%.2f %s holds the face-down card" % [g, id])
				for p: Array in rb["plays"]:
					if (p[7] as Array).slice(TwentyOne.N_CARDS).map(func(x: Variant) -> int: return int(x)).has(hole) and int(p[7][TwentyOne.N_HAND]) == int(hn[TwentyOne.B_HAND]):
						early.append("%.2f %s: the face-down card in a hand" % [g, id])
			if shown_d.size() >= 2:
				seen_turned = true
			(views[id] as TableView).frame(rb["bays"][0], RecView.plays_at(rb, 0), g - 0.2, 0.025)
			tables[id] = JSON.stringify((views[id] as TableView).table)
		if tables.size() == 2 and tables["p0"] != tables["p1"]:
			table_gap += 1
		if g >= next_frame:
			next_frame += 0.05
			for id: String in TestRec.IDS:
				var c: Client = clients[id]
				var lf := Client.LocalFrame.new()
				lf.body = bodies[id]
				var rb2: Variant = c.rec()
				if rb2 is Dictionary:
					if not staked.has(id) and g > (1.0 if id == "p0" else 1.6):
						lf.inv_op = "stake"
						lf.inv_arg = 10
						staked[id] = true
					else:
						var v: TableView = views[id]
						var rows := RecView.plays_at(rb2, 0)
						var mine := v._mine(id, rows)
						if not mine.is_empty() and v.my_turn(mine) and fmod(g, 0.5) < 0.05:
							var want: Array = v.request(&"use" if TwentyOne.best(TableView.cards_of(mine)) < 15 else &"alt", id, rows)
							if not want.is_empty():
								lf.inv_op = str(want[0])
								lf.inv_arg = int(want[1])
				var f := c.frame(g, lf)
				if f.placed != null:
					bodies[id] = f.placed
	Session.deck = saved
	t.eq(settled, 2, "both hands were dealt, played over the link and settled")
	t.check(seen_hole_down and seen_turned, "the face-down card lay, then was turned")
	t.eq(early, [] as Array[String], "200 ms each way: no screen ever held a card before the host showed it")
	t.eq(table_gap, 0, "the two screens drew the same table at every moment")
	var want_l: Variant = Recreation.block(host.state)
	for id: String in TestRec.IDS:
		t.eq(Net.ledger_of((clients[id] as Client).rec()), Net.ledger_of(want_l), "%s's screen has the host's ledger" % id)
	for v: TableView in views.values():
		v.free()

func test_the_pack_is_the_hosts_and_a_client_cannot_choose_it(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://sim/recreation/twenty_one.gd")
	t.check(src.length() > 1000, "the rules' source is readable")
	var re := RegEx.create_from_string("\\.(fixed|missing|space)\\b|\\[\"(player|seed|number)\"\\]|\\.get\\(\"(player|seed|number)\"")
	t.eq(re.search_all(src).size(), 0, "the table never reads ask.fixed, ask.missing, ask.space or its play's player, seed or number")
	t.check(not src.contains("randi") and not src.contains("randf") and not src.contains("RandomNumberGenerator") and not src.contains("Ask.draw") and not src.contains("HashingContext"), "no randomness of its own: the base's shuffle")
	var block_src := FileAccess.get_file_as_string("res://sim/recreation.gd")
	t.check(block_src.contains("bays.append([int(b[\"bay\"]), String(b[\"machine\"]), String(b[\"state\"]), float(b[\"since\"]), (b[\"n\"] as Array).slice(0, N_MAX)])"), "the block carries a bay's numbers only, never its host memory (k: the pack)")
	# The same secret and seed give the same pack; another secret another; only stakes and act codes go up the wire.
	var packs := []
	for secret: String in [TestRec.SECRET, TestRec.SECRET, "another-secret"]:
		var h := home("t21-pack", {"p0": 300})
		var rules: HostRules = h[0]
		var s: Run.RunState = h[1]
		(s.recreation as Recreation.RecState).secret = secret
		var r := tick(rules, s, ["p0"], {"p0": ["stake", 10]})
		r = until(rules, r, ["p0"], func(st: Run.RunState) -> bool: return StringName(bay(st)["state"]) == &"deal", 6.0)
		packs.append(bay(r.state)["k"]["pack"])
	t.eq(packs[0], packs[1], "the same secret and seed: the same pack")
	t.check(packs[0] != packs[2], "another house secret: another pack")
	var h2 := home("t21-hand", {"p0": 300})
	var r2 := tick(h2[0], h2[1], ["p0"], {"p0": ["stake", 10]})
	for code: int in [3, 9, 40, 63, -1, 64]:
		var r3 := tick(h2[0], r2.state, ["p0"], {"p0": ["act", code]})
		t.check(TestRec.of_type(r3.events, "recDecided").is_empty() and cards(play_of(r3.state, "p0")).is_empty(), "act %d in the call decides and deals nothing" % code)

# ---------------------------------------------------------------------------------------------
# 7. On screen.

static func _view() -> TableView:
	var v := TableView.new()
	v.bay = 0
	v.machine_name = &"twenty_one"
	var plate := Recreation.plate_of(&"twenty_one")
	v.build([0, "twenty_one", "idle", 0.0, []], {"plate": plate, "lines": Recreation.plate_lines(plate), "cfg": cfg()})
	return v

static func _meshes(n: Node, out: Array[MeshInstance3D]) -> Array[MeshInstance3D]:
	for c: Node in n.get_children():
		if c is MeshInstance3D:
			out.append(c)
		_meshes(c, out)
	return out

static func _in_frame(n: Node3D, top: Node3D) -> Transform3D:
	var tr := n.transform
	var p := n.get_parent()
	while p != null and p != top:
		if p is Node3D:
			tr = (p as Node3D).transform * tr
		p = p.get_parent()
	return tr

static func _row(id: int, player: String, stake: int, n: Array, line := "", pay := 0, reveal := -1.0) -> Array:
	return [id, player, 0, "twenty_one", stake, "open", 0.0, n, line, pay, reveal]

func test_the_table_on_screen(t: T) -> void:
	var v := _view()
	# Four hands of six cards and a dealer of six: everything inside the bay, nothing in the plate's box.
	var plays: Array = []
	for i in 4:
		plays.append(_row(i + 1, "p%d" % i, 20, [i, 1, TwentyOne.STOOD, 0, 0, 13, 26, 39, 1, 14]))
	v.frame([0, "twenty_one", "dealer", 1.0, [0, 0, 1, 2, 15, 28, 41, 3, 16]], plays, 50.0, 0.016)
	var outside: Array[String] = []
	var on_plate := 0
	for mi in _meshes(v, [] as Array[MeshInstance3D]):
		var aabb := _in_frame(mi, v) * mi.get_aabb()
		var lo := aabb.position
		var hi := aabb.end
		if lo.x < -Prison.REC_BAY_W_M * 0.5 - 1e-3 or hi.x > Prison.REC_BAY_W_M * 0.5 + 1e-3 or hi.z > 1e-3 or lo.z < -Prison.REC_BAY_D_M - 1e-3 or hi.y > 2.6 or lo.y < -1e-3:
			outside.append("%s %s" % [mi.name, str(aabb)])
		if hi.x > CLEAR_X.x and lo.x < CLEAR_X.y and hi.z > CLEAR_Z.x and lo.z < CLEAR_Z.y and hi.y > CLEAR_Y:
			on_plate += 1
	t.eq(outside, [] as Array[String], "every part inside the bay's box")
	t.eq(on_plate, 0, "nothing in the plate's keep-clear box")
	t.eq(v.find_children("*", "Label3D", true, false).size() + v.find_children("*", "Sprite3D", true, false).size(), 0, "no floating text or sprites: cards and tiles are 3D things on the felt")
	t.eq(v.find_children("*", "OmniLight3D", true, false).size() + v.find_children("*", "SpotLight3D", true, false).size(), 0, "no light of its own")
	t.eq(int(v.table["cards"]), 4 * 6 + 6, "every card on the table is a card on the felt (%d)" % int(v.table["cards"]))
	var cards_on := v._cards_root.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	t.check(cards_on.all(func(c: Node) -> bool: return ((c.get_child(0) as MeshInstance3D).mesh as BoxMesh).size.y <= 0.006), "each card is a thin box lying on the felt")
	# Read from the staking spot at the game's 480 x 270: a card's rank and a tile's total cover 7 rows or more.
	var eye := Vector3(0, PrisonView.REC_EYE, -Prison.REC_BAY_D_M - PrisonView.REC_STAKE_SPOT)
	for i in 4:
		var spot: Vector3 = v.tray.transform * Vector3(TableView.seat_x(i), 0, TableView.HAND_Z)
		var up: Vector3 = v.tray.transform.basis * Vector3(0, 0, 1)
		var to := (eye - spot).normalized()
		var glyph := TableView.CARD_H * 7.0 * float(TableView.RANK_SCALE.y) / float(TableView.CARD_PX.y)
		var rows := glyph * up.cross(to).length() / (eye - spot).length() * 270.0 / (2.0 * tan(deg_to_rad(35.0)))
		t.check(rows >= 7.0, "seat %d: a card's rank covers %.1f rows from the staking spot" % [i, rows])
	v.free()

func test_the_prompt_the_keys_and_the_lines(t: T) -> void:
	var v := _view()
	var mine := [_row(1, "p0", 10, [0, 1, TwentyOne.ON_TURN, 0, 9, 4]), _row(2, "p1", 10, [1, 1, TwentyOne.WAIT, 0, 13, 30])]
	var bay_n := [1, 1, 1, 22]
	v.frame([0, "twenty_one", "turn", 10.0, bay_n], mine, 11.0, 0.016)
	v.set_purse(-1, -1)
	var pr := v.prompt("p0", mine)
	t.eq(pr, "15  BUST 26 IN 47    F  HIT    E  STAND    HOLD F  DOUBLE", "on my turn: my total, the bust chance (the 47 cards not face up, a friend's hand counted), then the keys, one word each")
	t.check(pr.split(" ", false).size() <= 12, "twelve words at most")
	t.eq(v.request(&"use", "p0", mine), ["act", TwentyOne.ACT_HIT + 2], "F hits, carrying the two cards seen")
	t.eq(v.request(&"alt", "p0", mine), ["act", TwentyOne.ACT_STAND], "E stands")
	t.eq(v.request(&"hold", "p0", mine), ["act", TwentyOne.ACT_DOUBLE], "F held doubles")
	t.check(v.uses_hold() and RecView.HOLD_SECONDS >= 0.5, "a hold is its own key (sent once, past %.1f s; a tap is sent on release), so a held F is never two hits" % RecView.HOLD_SECONDS)
	t.eq(v.request(&"alt_repeat", "p0", mine), [], "E's key repeat sends nothing")
	t.eq(v.prompt("p1", mine), "WAIT FOR YOUR TURN", "a seat not on turn waits")
	t.eq([v.request(&"use", "p1", mine), v.request(&"alt", "p1", mine), v.request(&"hold", "p1", mine)], [[], [], []], "and sends nothing")
	t.eq(str(v.table["hands"]["1"]["style"]), "turn", "the seat on turn is lit on the table")
	t.check(v._bars[0].visible and not v._bars[1].visible, "its clock bar runs under its tile, nobody else's")
	t.eq(str(v.table["hands"]["1"]["total"]), "15", "each hand's total is on its tile")
	v.frame([0, "twenty_one", "call", 10.0, []], [_row(1, "p0", 10, [0, 0, 0, 0])], 11.2, 0.016)
	t.eq(v.prompt("p0", [_row(1, "p0", 10, [0, 0, 0, 0])]), "DEAL IN 3", "in the call: the count")
	t.check(v.calling and v.lamp_lit and not v.stakes_closed(), "the call: lamps lit, stakes open")
	t.eq(v._dealer_key, "call|3", "the dealer's tile counts down")
	for st: String in ["deal", "turn", "dealer", "done"]:
		v.frame([0, "twenty_one", st, 10.0, bay_n], mine, 11.0, 0.016)
		t.check(v.stakes_closed(), "%s: stakes closed" % st)
	t.eq(v.closed_text(), "WAIT FOR THE NEXT HAND.", "what a watcher is told")
	# The results: each looks different on its tile, and each player's line names it.
	var dealer := [9, 7]
	var done := [_row(1, "p0", 10, [0, 1, TwentyOne.STOOD, 0, 9, 8], "win", 20, 5.0), _row(2, "p1", 10, [1, 1, TwentyOne.BUST, 0, 13, 30, 31], "bust", 0, 5.0),
		_row(3, "p2", 10, [2, 1, TwentyOne.NATURAL, 0, 0, 12], "natural", 25, 5.0), _row(4, "p3", 10, [3, 1, TwentyOne.STOOD, 0, 9, 34], "push", 10, 5.0)]
	v.frame([0, "twenty_one", "done", 5.0, [0, 0, 1, 9, 7]], done, 6.0, 0.016)
	var styles: Array = []
	for id: String in ["1", "2", "3", "4"]:
		styles.append(str(v.table["hands"][id]["style"]))
	t.eq(styles, ["win", "bust", "natural", "push"], "win, bust, natural and tie each have their own tile")
	var looks := {}
	for s: String in ["win", "bust", "natural", "push", "lose"]:
		looks[str(TableView.STYLE[s][0]) + str(TableView.STYLE[s][2])] = true
	t.eq(looks.size(), 5, "five results, five looks (colour and word)")
	t.eq(TableView.landed_words("win", [9, 8], dealer), "19 BEATS 18", "a win names both counts")
	t.eq(TableView.landed_words("win", [9, 8], [9, 5, 9]), "DEALER BUST AT 26", "a dealer's bust")
	t.eq(TableView.landed_words("lose", [9, 6], dealer), "17 LOSES TO 18", "a loss")
	t.eq(TableView.landed_words("push", [9, 7], dealer), "18 TIES 18", "a tie")
	t.eq(TableView.landed_words("natural", [0, 12], dealer), "NATURAL 21", "a natural")
	t.eq(TableView.landed_words("bust", [9, 8, 9], dealer), "BUST AT 29", "a bust")
	t.eq(TableView.landed_words("lose", [9, 8, 2], [0, 12]), "DEALER NATURAL", "a dealer's natural")
	t.eq(RecView.settled_line({"machine": "twenty_one", "line": "win", "stake": 10, "pay": 20, "how": "paid"}, "19 BEATS 18"), "19 BEATS 18. 20 CREDITS INTO YOUR SAVINGS.", "the whole line: what happened, then the credits")
	t.eq(RecView.settled_line({"machine": "twenty_one", "line": "lose", "stake": 10, "pay": 0, "how": "paid"}, "17 LOSES TO 18"), "17 LOSES TO 18. YOUR 10 CREDITS WENT TO THE COMPANY.", "a loss's line")
	t.eq(RecView.settled_line({"machine": "twenty_one", "line": "win", "stake": 10, "pay": 20, "how": "paid", "closed": "lights_out"}, ""), "LIGHTS OUT. WIN. 20 CREDITS INTO YOUR SAVINGS.", "closed early: the plate's word")
	v._plays = done
	t.eq(v.landed_for({"type": "recSettled", "play": 1, "line": "win", "how": "paid"}), "19 BEATS 18", "the view finds the hand the line is for")
	t.eq(RecView.settled_line({"machine": "wheel", "line": "colour", "stake": 5, "pay": 10, "how": "paid"}, "14 GREEN"), "14 GREEN. YOUR COLOUR. 10 CREDITS INTO YOUR SAVINGS.", "the wheel's line is as it was")
	v.free()

func test_a_watcher_is_offered_nothing_mid_hand(t: T) -> void:
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var rv := RecView.new()
	var f := Prison.rec_bay_front(1)
	var me := {"x": f.x, "z": f.y - 1.0, "level": 0}
	var names := {"p0": "Ana", "p1": "Bo"}
	var hand := [[1, "p0", 1, "twenty_one", 10, "open", 0.0, [0, 1, TwentyOne.ON_TURN, 0, 9, 4], "", 0, -1.0]]
	var blk := {"bays": [[0, "payroll", "idle", 0.0, []], [1, "twenty_one", "turn", 1.0, [1, 1, 1, 22]], [2, "wheel", "idle", 0.0, []]], "plays": hand,
		"allow": [["p0", 40, 10], ["p1", 40, 0]], "ledger": [], "given": []}
	rv.update(lv, pv, blk, me, "p1", 3.0, 0.016, names, 100)
	t.eq(rv.bay_here, 1, "the watcher stands at the table")
	t.eq(rv.prompt, "WAIT FOR THE NEXT HAND.", "and is told to wait")
	t.eq(rv.request(&"use"), [], "F sends nothing, so nothing is refused")
	t.check(not rv.step_stake() and rv.request(&"alt") == [], "and E sends nothing")
	t.check(not (pv.rec_plate_rows[1] as Array).any(func(r: String) -> bool: return r.begins_with("IN PLAY")), "the plate prints no IN PLAY lines (the seats' name plates show who is in)")
	t.eq(pv.rec_plate_rows[1], PLATE_ROWS, "the plate in the world prints the table's rows")
	rv.update(lv, pv, blk, me, "p0", 3.0, 0.016, names, 100)
	t.eq(rv.prompt, "15  BUST 26 IN 49    F  HIT    E  STAND    HOLD F  DOUBLE", "the player on turn: allowance 30 left, the double offered")
	t.eq(rv.request(&"hold"), ["act", TwentyOne.ACT_DOUBLE], "and sent")
	rv.update(lv, pv, blk, me, "p0", 3.0, 0.016, names, 5)
	t.check(not rv.prompt.contains("DOUBLE") and rv.request(&"hold") == [], "with 5 saved, no double is offered or sent (%s)" % rv.prompt)
	var tv: TableView = rv.views[1]
	t.eq(str(tv._name_key[0]), "Ana", "the seat's name plate names its player")
	lv.free()

# ---------------------------------------------------------------------------------------------
# 7b. G3B: an ace shows both counts, my own hand says YOU, a stood player waits, a fifth is told the table is full.

func test_soft_totals_my_tile_and_a_full_table(t: T) -> void:
	t.eq(TableView.total_text([0, 5]), "7/17", "an ace and a six: both counts")
	t.eq(TableView.total_text([0]), "1/11", "a lone ace")
	t.eq(TableView.total_text([0, 13]), "2/12", "two aces")
	t.eq(TableView.total_text([0, 12]), "21", "a natural is 21")
	t.eq(TableView.total_text([0, 4, 17]), "21", "an ace that makes 21: one count")
	t.eq(TableView.total_text([0, 5, 9]), "17", "an ace that must count one: one count")
	t.eq(TableView.total_text([9, 8]), "19", "no ace: one count")
	t.eq(TableView.total_scale("10/20"), 2, "the widest soft total prints smaller to fit")
	t.eq(TableView.total_scale("17"), 3, "a plain total keeps its size")
	for tot: String in ["10/20", "7/17", "1/11", "21"]:
		t.check(PixelFont.width(tot) * TableView.total_scale(tot) <= TableView.TILE_PX.x - 2, "%s fits its tile" % tot)
	# A card's rank is drawn bold: more ink than one pass of the font.
	var one := Image.create(TableView.CARD_PX.x, TableView.CARD_PX.y, false, Image.FORMAT_RGBA8)
	one.fill(TableView.CARD_FACE)
	PixelFont.blit(one, "10", Vector2i(3, 3), TableView.CARD_INK, TableView.RANK_SCALE)
	var card := TableView.card_image(9 + 26)
	var inked := [0, 0]
	for y in range(2, 40):
		for x in range(2, TableView.CARD_PX.x - 1):
			inked[0] += 1 if one.get_pixel(x, y).get_luminance() < 0.5 else 0
			inked[1] += 1 if card.get_pixel(x, y).get_luminance() < 0.5 else 0
	t.check(inked[1] > inked[0] + 20, "a card's rank is bolder than one pass of the font (%d vs %d inked)" % [inked[1], inked[0]])
	# The win tile reads on the felt: its ink far darker than its ground.
	var win: Array = TableView.STYLE["win"]
	t.check((win[0] as Color).get_luminance() - (win[1] as Color).get_luminance() >= 0.6, "the WIN tile's ink stands out from its green")
	t.check((win[0] as Color).get_luminance() - TableView.FELT.get_luminance() >= 0.5, "and the tile from the felt")
	# Through the room's view: my tile says YOU, a friend's does not; the dealer's lone ace shows both counts.
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var f := Prison.rec_bay_front(1)
	var me := {"x": f.x, "z": f.y - 1.0, "level": 0}
	var names := {"p0": "Ana", "p1": "Bo", "p2": "Cy", "p3": "Dee", "p4": "Eve"}
	var hand := [[1, "p0", 1, "twenty_one", 10, "open", 0.0, [0, 1, TwentyOne.WAIT, 0, 0, 5], "", 0, -1.0],
		[2, "p1", 1, "twenty_one", 10, "open", 0.0, [1, 1, TwentyOne.ON_TURN, 0, 9, 4], "", 0, -1.0]]
	var blk := {"bays": [[0, "payroll", "idle", 0.0, []], [1, "twenty_one", "turn", 1.0, [2, 1, 1, 0]], [2, "wheel", "idle", 0.0, []]], "plays": hand,
		"allow": [["p0", 40, 10], ["p1", 40, 10]], "ledger": [], "given": []}
	var rv := RecView.new()
	rv.update(lv, pv, blk, me, "p0", 3.0, 0.016, names, 100)
	var tv: TableView = rv.views[1]
	t.eq(str(tv.table["hands"]["1"]["tile"]), "wait|7/17|YOU", "my waiting hand: its soft total and YOU")
	t.eq(str(tv.table["hands"]["2"]["tile"]), "turn|15", "a friend's hand on turn: no YOU")
	t.eq(tv._dealer_key, "|1/11", "the dealer's lone ace shows both counts")
	t.eq(TableView.tile_style("wait", true)[0], TableView.CREAM, "my waiting tile is cream")
	t.eq(TableView.tile_style("wait", false)[0], TableView.INK, "a friend's is dark")
	t.eq(TableView.tile_style("turn", true)[0], TableView.STYLE["turn"][0], "on turn mine is lit like any seat on turn")
	# Over the network the cards arrive as floats: the bust chance still counts them seen (52 less the 4 on the table).
	var floats := JSON.parse_string(JSON.stringify(hand)) as Array
	t.eq(tv.prompt("p1", floats), tv.prompt("p1", hand), "cards sent as floats are counted seen as whole cards")
	t.check(not tv.prompt("p1", hand).contains("IN 52"), "and the cards on the table are not counted unseen: %s" % tv.prompt("p1", hand))
	rv.update(lv, pv, blk, me, "p1", 3.0, 0.016, names, 100)
	t.eq(str(tv.table["hands"]["2"]["tile"]), "turn|15|YOU", "on the friend's screen, theirs says YOU")
	t.eq(str(tv.table["hands"]["1"]["tile"]), "wait|7/17", "and mine does not")
	# A player who stood waits while a friend still plays; the dealer's turn is named only once it begins.
	var stood := [[1, "p0", 1, "twenty_one", 10, "open", 0.0, [0, 1, TwentyOne.STOOD, 0, 9, 8], "", 0, -1.0], hand[1]]
	blk["plays"] = stood
	rv.update(lv, pv, blk, me, "p0", 3.0, 0.016, names, 100)
	t.eq(rv.prompt, "WAIT", "stood while a friend plays: WAIT")
	t.eq(str(tv.table["hands"]["1"]["tile"]), "wait|19|YOU", "and the tile still says YOU")
	# A soft hand on my turn: both counts lead the prompt; the tile prints them taller, in near-black on the amber.
	var soft := [[1, "p0", 1, "twenty_one", 10, "open", 0.0, [0, 1, TwentyOne.ON_TURN, 0, 0, 4], "", 0, -1.0], hand[1]]
	blk["plays"] = soft
	blk["bays"][1] = [1, "twenty_one", "turn", 1.0, [1, 1, 1, 0]]
	rv.update(lv, pv, blk, me, "p0", 3.0, 0.016, names, 100)
	t.check(rv.prompt.begins_with("6/16  BUST 0 IN "), "my soft total leads my turn's prompt: %s" % rv.prompt)
	t.eq(TableView.total_size("5/15"), Vector2i(3, 4), "a two-count total is drawn taller")
	t.eq(TableView.total_size("15"), Vector2i(3, 3), "a plain total as before")
	var amber: Array = TableView.STYLE["turn"]
	t.check((amber[0] as Color).get_luminance() - (amber[1] as Color).get_luminance() >= 0.55 and float(amber[3]) <= 0.3, "the turn tile's ink is near-black on the amber, its glow low")
	blk["plays"] = stood
	blk["bays"][1] = [1, "twenty_one", "dealer", 1.0, [0, 0, 1, 9, 7]]
	rv.update(lv, pv, blk, me, "p0", 3.0, 0.016, names, 100)
	t.eq(rv.prompt, "DEALER'S TURN", "once the dealer plays: DEALER'S TURN")
	# Four seated in the call: a fifth is told the table is full.
	var four: Array = []
	for k in 4:
		four.append([k + 1, "p%d" % k, 1, "twenty_one", 10, "open", 0.0, [k, 0, TwentyOne.WAIT, 0], "", 0, -1.0])
	blk["plays"] = four
	blk["bays"][1] = [1, "twenty_one", "call", 2.9, []]
	rv.update(lv, pv, blk, me, "p4", 3.0, 0.016, names, 100)
	t.eq(rv.prompt, "TABLE FULL", "a fifth player at a table of four")
	t.eq(rv.request(&"use"), [], "and F sends nothing")
	lv.free()

# ---------------------------------------------------------------------------------------------
# 8. Off.

func test_off_nothing_changes(t: T) -> void:
	var names := TestRec.init_names()
	var args: Array = [false, 1, []]
	for k in range(3, names.size()):
		args.append(names[k] in ["days_", "recreation_"])
	HostRules.test_off = ["twentyone"] as Array[String]
	var off: HostRules = HostRules.new.callv(args)
	HostRules.test_off = ["twentyone", "wheel"] as Array[String]
	var both: HostRules = HostRules.new.callv(args)
	HostRules.test_off = [] as Array[String]
	var on: HostRules = HostRules.new.callv(args)
	t.eq(off.rec_bays, ["payroll", "", "wheel"], "twentyone=0: the second bay is empty")
	t.eq(both.rec_bays, ["payroll", "", ""], "with wheel=0 as well, both are")
	t.eq(on.rec_bays, [], "without it the data's bays stand")
	var rig := TestRec.DayRigLib.DayRig.new("t21-off", TestRec.IDS, true, off.deck)
	rig.until_event("rodeUp", 300.0)
	rig.until(func(s: Run.RunState) -> bool: return s.phase != &"arriving", 10.0)
	off.rec_secret = TestRec.SECRET
	on.rec_secret = TestRec.SECRET
	var so := off.prepare(rig.st)
	var sn := on.prepare(rig.st)
	var bo: Array = Recreation.block(so)["bays"]
	var bn: Array = Recreation.block(sn)["bays"]
	t.eq(str(bo[1][1]), "", "off: no machine in bay 2")
	t.eq(str(bn[1][1]), "twenty_one", "on: the table in bay 2")
	t.eq([bo[0], bo[2]], [bn[0], bn[2]], "bays 1 and 3 the same either way")
	var i := Run.PlayerInput.make("p0", TestRec.at_bay(1), 1.65, 0.0, 0.0, 90.0, 70.0)
	i.inv_op = &"stake"
	i.inv_arg = 10
	var r := off.step(so, [i] as Array[Run.PlayerInput], DT)
	t.check(TestRec.of_type(r.events, "recStaked").is_empty(), "off: a stake at bay 2 is taken by nothing")
	var none := HostRules.new(false, 1, [], true)
	var s2 := none.prepare(rig.st)
	t.check(s2.recreation == null and Recreation.block(s2) == null, "the room off: no room state, no block")
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var rv := RecView.new()
	rv.update(lv, pv, Recreation.block(so), {"x": -100.0, "z": -100.0, "level": 0}, "p0", so.t, 0.016)
	t.check(not rv.views.has(1), "twentyone=0: no view in bay 2")
	t.check(pv.rec_empty_cards[1] != null and pv.rec_empty_cards[1].visible, "and its card still says OUT OF ORDER")
	var rv2 := RecView.new()
	rv2.update(lv, pv, Recreation.block(sn), {"x": -100.0, "z": -100.0, "level": 0}, "p0", sn.t, 0.016)
	t.check(rv2.views.has(1) and rv2.views[1].get_script() == TableView, "on: the table stands in bay 2")
	lv.free()
