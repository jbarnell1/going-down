# K1, the lift's terminal: contracts and the halt (sim/contract.gd; sim/run.gd "The terminal"; net/host_rules.gd
# terminal_, the last parameter). What is checked:
#   1. Off (HostRules' default, and a run with the deal but not the terminal) nothing changes: no state, no event, no
#      block, the ride's length, the input. On with no record yet a contract is offered at its starting pay and prints
#      "NO RECORD YET."; no simulated or invented number ever reaches a screen (the lead's ruling, 29 Nov).
#   2. The record is kept by kind, place, crew size band and (ON THE CLOCK) cycle; only judged contracts count; the pay
#      is the starting pay until terminal.record_min judged, then floor(edge x judged / made) clamped to 2..9; a day's
#      winnings are capped.
#   3. The same seed gives the same offer; the kind is the seed's draw.
#   4. Each contract's judge, on a made floor and a lost floor, from the run's own record; a dropped player.
#   5. The stake's caps: a share of the tapes held only; never savings; the day's verdict and BANK's lock never move.
#   6. The halt: at most 25 words an offer; the reading time is the longer of the card's and the contract's; the time to
#      answer is never cut, for every card and contract and crews of 1 to 8; it ends on everyone's answers, on its clock.
#   7. 200 ms of delay through a memory network: two clients see the host's offer, answers and settle.
#   8. Nothing a client sends can make a contract: a forged answer or block is refused.
#   9. The data, the words (never a rule's name), the parameter tail and the rooms, the live settings' proof.
# Tests run with a test-only RECORD (rec_table below: 400 judged contracts an entry); a room starts with none.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Deal = preload("res://sim/deal.gd")
const Contract = preload("res://sim/contract.gd")
const Places = preload("res://sim/places.gd")
const Settings = preload("res://sim/settings.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const TapeLib = preload("res://sim/tape.gd")
const Move = preload("res://sim/move.gd")
const Snap = preload("res://tests/snap.gd")
const PropDeal = preload("res://tests/prop_deal.gd")
const HostMove = preload("res://sim/host_move.gd")

const DT := 0.05
const EPS := 1e-6

## The test record's make-rates (of 400 judged): pays 2, 3, 3, 2, 4, 4 for 1 at the edge of 0.9.
const RATE := {&"home": 0.4, &"clock": 0.3, &"soft": 0.25, &"second": 0.4, &"stays": 0.2, &"dark": 0.22}

# ---------------------------------------------------------------------------------------------
# Helpers.

## A record of 400 judged contracts for every place, kind it prints, band in `bands` and cycle in `cycles`, made RATE of
## the time; kinds in `only` (empty: all); `over` {kind: rate} in place of RATE.
static func rec_table(over: Dictionary = {}, only: Array = [], bands: Array = Contract.BANDS, cycles: Array = Contract.CYCLES) -> Dictionary:
	var out := {}
	for place in Contract.PLACES:
		for k in Contract.KINDS:
			if not Contract.prints_on(k, place) or not (only.is_empty() or only.has(k)):
				continue
			var r: float = over.get(k, RATE[k])
			for b: String in bands:
				var n: int = {"1": 1, "2": 2, "3-4": 3, "5-8": 5}[b]
				for c: String in cycles:
					var depth: int = {"c1": 2, "c2": 9, "c3": 16}[c]
					out[Contract.record_key(place, k, n, depth)] = [roundi(r * 400.0), 400]
	return out

## A run of `n` players on floor `depth`, everyone in the car, the deal on, `pot` credits on p0's tape, the terminal on
## (with the record `rates`, default the test record) unless `on` is false.
static func at_floor(seed: String, depth: int, n: int, given: Dictionary = {}, on := true, pot := 200, rates: Variant = null) -> Run.RunState:
	var s := PropDeal.at_floor(seed, depth, n, given)
	if pot > 0:
		s = pay(s, "p0", float(pot))
	if not on:
		return s
	return Run.with_terminal(s, rates if rates is Dictionary else rec_table())

static func term(s: Run.RunState) -> Contract.TerminalState:
	return s.terminal as Contract.TerminalState

static func offer_of(s: Run.RunState) -> Contract.Offer:
	return term(s).offer if s.terminal != null else null

## A contract answer riding on the card's: card [seq, choice] (0 for none) and contract [seq, choice, share, named].
static func ans(card_seq: int, card_choice: int, cseq: int, cchoice: int, share := 1, named := "") -> Array:
	return [card_seq, card_choice, "", 0, -1, cseq, cchoice, share, named]

## Steps the ride with `answers` each tick (as net/host.gd does: the card's, then the contract's), up to `secs` or the
## arrival. Returns [state, events, seconds ridden].
static func ride_for(s0: Run.RunState, secs: float, answers: Dictionary = {}) -> Array:
	var s := s0
	var events: Array[Dictionary] = []
	var t0 := s.t
	for _k in int(roundf(secs / DT)):
		if s.phase != &"riding":
			break
		if not answers.is_empty():
			s = Run.with_deal_answers(s, Run.deal_crew(s), answers, events)
			s = Run.with_terminal_answers(s, Run.deal_crew(s), answers, events)
		var r := Run.step_run(s, PropDeal.still(s), DT)
		events.append_array(r.events)
		s = r.state
	return [s, events, s.t - t0]

## A seed whose ride from floor `from` (n players) offers `kind`, or "".
static func seed_offering(kind: StringName, from: int, n: int, given: Dictionary = {}, rates: Variant = null) -> String:
	for i in 400:
		var seed := "k1-%s-%d" % [kind, i]
		var o := offer_of(PropDeal.ride(at_floor(seed, from, n, given, true, 200, rates))[0])
		if o != null and o.kind == kind:
			return seed
	return ""

## Puts `value` credits of readings on player `id`'s own tape.
static func pay(s0: Run.RunState, id: String, value: float) -> Run.RunState:
	var s := s0.copy()
	var c := s.crew.copy()
	c.members = []
	for m in s0.crew.members:
		var nm := m.copy()
		if m.id == id:
			var r := TapeLib.Reading.new()
			r.id = "k1-r-%s-%d" % [id, m.tape.readings.size()]
			r.player_id = id
			r.entity_id = "orderly-1"
			r.trait_name = &"stillness"
			r.value = value
			nm.tape = TapeLib.add_reading(m.tape, r)
		c.members.append(nm)
	s.crew = c
	return s

## A state on floor `depth` (phase away, doors long open) with a live contract `kind` (named `named`, clock `clock`).
static func live_on(seed: String, kind: StringName, n: int, named := "", clock := 30, stake := 10) -> Run.RunState:
	var s := at_floor(seed, 2, n)
	s = s.copy()
	s.phase = &"away"
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		np.aboard = false
		players.append(np)
	s.players = players
	var ts := Contract.make(rec_table())
	var l := Contract.Live.new()
	l.seq = 1
	l.kind = kind
	l.pay = Contract.pay_for(null, RATE[kind])
	l.stake = stake
	l.depth = s.depth
	l.day = s.day_index
	l.named = named
	l.clock = clock
	for p in s.players:
		l.crew.append(p.id)
	ts.live = l
	s.terminal = ts
	return s

## One judged tick of `s` with `inputs` (Run._step_terminal after a plain step), extra `extra` events in the tick.
static func judge_tick(prev: Run.RunState, s0: Run.RunState, inputs: Array[Run.PlayerInput], extra: Array[Dictionary] = []) -> Array:
	var s := s0.copy()
	s.t = prev.t + DT
	var input_of := {}
	for i in inputs:
		input_of[i.id] = i
	var events: Array[Dictionary] = extra.duplicate()
	Run._step_terminal(prev, s, input_of, s.t, events)
	return [s, events]

static func still_inputs(s: Run.RunState) -> Array[Run.PlayerInput]:
	return PropDeal.still(s)

static func status_of(s: Run.RunState) -> StringName:
	var l := term(s).live
	return l.status if l != null else (term(s).last.status if term(s).last != null else &"")

static func rules_with(names_on: Array[String], depth := 1) -> HostRules:
	var names := init_names()
	var args: Array = [true, depth, Places.FULL]
	for k in range(3, names.size()):
		args.append(names_on.has(names[k]))
	return Callable(HostRules, "new").callv(args)

static func init_names() -> Array[String]:
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if str(m["name"]) == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	return names

## Steps `s0` with everyone still until the doors open on the next floor (and `extra` ticks more). [state, events].
static func to_doors(s0: Run.RunState, extra := 0) -> Array:
	var s := s0
	var events: Array[Dictionary] = []
	var opened := -1
	for k in 4000:
		var r := Run.step_run(s, PropDeal.still(s), DT)
		events.append_array(r.events)
		s = r.state
		if opened < 0:
			for e: Dictionary in r.events:
				if e["type"] == "doorsOpened":
					opened = k
		if opened >= 0 and k - opened >= extra:
			break
	return [s, events]

# ---------------------------------------------------------------------------------------------
# 1. Off, and on with no record yet.

func test_flag_off_changes_nothing(t: T) -> void:
	t.check(not HostRules.new(true, 1, Places.FULL).terminal, "HostRules leaves the terminal off by default")
	var deal_only := rules_with(["deal_"])
	t.check(deal_only.deal and not deal_only.terminal, "the deal alone does not turn it on")
	t.check(not rules_with(["terminal_"]).terminal, "the terminal never without the deal")
	t.check(rules_with(["deal_", "terminal_"]).terminal, "the deal and the terminal: on")
	var s := deal_only.prepare(Run.create_run("k1-off", PropDeal.ids_of(2), Places.FULL))
	t.check(s.deal != null and s.terminal == null, "a run prepared with the deal alone has no terminal")
	var both := rules_with(["deal_", "terminal_"]).prepare(Run.create_run("k1-on", PropDeal.ids_of(2), Places.FULL))
	t.check(both.terminal != null, "prepared with both, it has one")
	# Off: the ride with a card is the deal's; no terminal event, no block.
	var off: Run.RunState = PropDeal.ride(PropDeal.at_floor("k1-off", 1, 3))[0]
	t.eq(off.timer, Deal.RIDE, "off: the ride is the deal's")
	var r: Array = ride_for(off, 60.0)
	for e: Dictionary in r[1]:
		t.check(not str(e["type"]).begins_with("contract") and not str(e["type"]).begins_with("terminal"), "off: no terminal event: %s" % e["type"])
	var net := Transport.MemoryNetwork.new("k1-off")
	var host := Host.new(net.connect_peer("host"), "k1-off", ["p0", "p1", "p2"], 0.0)
	host.state = off
	t.check(not host.world().has("terminal"), "off: the world has no terminal block")
	var inp := {"type": "input", "seq": 1, "ct": 1.0, "body": off.players[0].body, "eye": 1.65, "yaw": 0.0, "pitch": 0.0, "hFovDeg": 90.0, "vFovDeg": 70.0,
		"raised": false, "holdDoors": false, "gait": "walk", "seeing": false, "calls": 0, "pickUps": 0, "ackEvent": 0, "ackHt": -1.0, "renderTime": 0.0, "placeAck": 0, "seen": [],
		"deal": [3, Deal.TAKE, "p1", 1, -1]}
	var back: Variant = Protocol.decode(Protocol.encode(inp))
	t.check(back != null and back.get("deal") == [3, Deal.TAKE, "p1", 1, -1], "a card's answer of five survives the wire as before")
	var same := Run.with_terminal_answers(off, Run.deal_crew(off), {"p0": ans(1, 0, 1, Contract.TAKE)}, [])
	t.check(same == off, "off: a contract answer changes nothing")
	# On, on a ride that offers nothing (floor 5 to the Ward's floor deals no card and no contract): tick for tick the
	# same run and the same events as with it off, through the ride and the arrival.
	var a := PropDeal.at_floor("k1-same", 5, 3)
	var b := Run.with_terminal(a, rec_table())
	var ra: Array = PropDeal.ride(a)
	var rb: Array = PropDeal.ride(b)
	var sa: Run.RunState = ra[0]
	var sb: Run.RunState = rb[0]
	t.check(offer_of(sb) == null, "no offer on a ride that deals no card")
	var ea: Array[Dictionary] = []
	var eb: Array[Dictionary] = []
	ea.append_array(ra[1])
	eb.append_array(rb[1])
	for _k in (200 if t.quick else 600):
		var x := Run.step_run(sa, PropDeal.still(sa), DT)
		var y := Run.step_run(sb, PropDeal.still(sb), DT)
		ea.append_array(x.events)
		eb.append_array(y.events)
		sa = x.state
		sb = y.state
	t.eq(JSON.stringify(Snap.run(sb)), JSON.stringify(Snap.run(sa)), "on with nothing offered, the run is the run with it off")
	t.eq(JSON.stringify(Snap.events(eb)), JSON.stringify(Snap.events(ea)), "and its events too")

## MUST 1 (the lead's ruling, 29 Nov): with no record a contract is offered at its starting pay and prints "NO RECORD
## YET."; the data's simulated rates never reach an offer; every printed count is the record's own.
func test_no_record_no_number(t: T) -> void:
	for place in Contract.PLACES:
		for n in range(1, 9):
			t.check(not Contract.eligible(place, {"crew": n, "lights": true, "quota": true}).is_empty(), "%s, crew %d: kinds are offered without any measured rate" % [place, n])
	var offered := 0
	for i in (6 if t.quick else 24):
		var s0 := at_floor("k1-nrec-%d" % i, 1 + i % 4, 3, {}, true, 500, {})
		var o := offer_of(PropDeal.ride(s0)[0])
		if o == null:
			continue
		offered += 1
		var words := " ".join(Contract.offer_lines(o))
		t.check(words.contains("NO RECORD YET.") and not words.contains("MADE"), "no record: %s" % words)
		t.eq(o.pay, Contract.start_pay(null, o.kind), "no record: the starting pay (%s)" % o.kind)
		t.eq(o.pay, 2, "the starting pay is 2 for 1")
		t.check(not words.contains("%") and not words.contains("IN 100"), "no percent, no simulated figure: %s" % words)
	t.check(offered >= 3, "rides offered contracts (%d)" % offered)
	# A simulated table in the data, even marked measured, changes nothing on an offer.
	var keep := Contract._data
	var fake := keep.duplicate(true)
	var rates: Dictionary = fake.get("rates", {})
	(rates["clinic"]["home"] as Dictionary)["3-4"] = {"measured": true, "rate": 0.25, "runs": 999, "made": 250}
	Contract._data = fake
	var o2 := Contract.preview(null, {}, &"home", Places.CLINIC, 100, 3, 2)
	Contract._data = keep
	t.check(" ".join(Contract.offer_lines(o2)).contains("NO RECORD YET.") and o2.pay == 2, "a simulated rate in the data never reaches the offer")

# ---------------------------------------------------------------------------------------------
# 2. The rates, the pay, the edge.

## The record is kept by kind, place, crew size band (1, 2, 3-4, 5-8) and, for ON THE CLOCK, cycle; an entry counts
## only for its own key; only a judged (made or lost) contract is counted, at the moment it is judged.
func test_the_record_by_place_band_and_cycle(t: T) -> void:
	t.eq(Contract.band_of(1), "1", "band 1")
	t.eq(Contract.band_of(2), "2", "band 2")
	t.check(Contract.band_of(3) == "3-4" and Contract.band_of(4) == "3-4", "band 3-4")
	t.check(Contract.band_of(5) == "5-8" and Contract.band_of(8) == "5-8", "band 5-8")
	t.check(Contract.cycle_key(1) == "c1" and Contract.cycle_key(8) == "c2" and Contract.cycle_key(15) == "c3" and Contract.cycle_key(40) == "c3", "the cycles")
	t.eq(Contract.record_key(Places.CLINIC, &"home", 4, 9), "home:clinic:3-4", "a key: kind, place, band")
	t.eq(Contract.record_key(Places.CLINIC, &"clock", 4, 9), "clock:clinic:3-4:c2", "ON THE CLOCK's key has its cycle")
	var only34 := {"home:clinic:3-4": [7, 12]}
	for n in range(1, 9):
		var o := Contract.preview(null, only34, &"home", Places.CLINIC, 100, n, 2)
		t.eq([o.rec_made, o.rec_judged], [7, 12] if n == 3 or n == 4 else [0, 0], "crew %d reads its own band only" % n)
	var c2 := {"clock:clinic:3-4:c2": [3, 9]}
	for depth: int in [2, 9, 16]:
		var oc := Contract.preview(null, c2, &"clock", Places.CLINIC, 100, 3, depth)
		t.eq(oc.rec_judged, 9 if depth == 9 else 0, "ON THE CLOCK by cycle: floor %d" % depth)
	# Only a judged contract counts, at its judging (Contract.leave); a void one never does.
	for st: StringName in [&"holding", &"made", &"lost", &"void"]:
		var ts := Contract.make({"home:clinic:3-4": [1, 2]})
		var l := Contract.Live.new()
		l.kind = &"home"
		l.rec_key = "home:clinic:3-4"
		l.stake = 10
		l.pay = 2
		l.crew = ["p0"] as Array[String]
		l.status = st
		ts.live = l
		var ok := {"p0": true}
		var evs: Array[Dictionary] = []
		var out := Contract.leave(ts, ok, 1.0, evs)
		var want: Array = [1, 2] if st == &"void" else ([2, 3] if st == &"made" or st == &"holding" else [1, 3])
		t.eq(out.record["home:clinic:3-4"], want, "a contract %s at the departure: the record becomes %s" % [st, want])
		t.eq(ts.record["home:clinic:3-4"], [1, 2], "the old state's record is never edited")
	var tb := Contract.make({"home:clinic:3-4": [1, 2]})
	var lb := Contract.Live.new()
	lb.kind = &"home"
	lb.rec_key = "home:clinic:3-4"
	tb.live = lb
	var eb: Array[Dictionary] = []
	t.eq(Contract.banked(tb, 1.0, eb).record["home:clinic:3-4"], [1, 2], "a contract voided at the bank or a wipe is not counted")

## The pay: the kind's starting pay (2 for 1) below terminal.record_min judged; from it floor(edge x judged / made),
## clamped to terminal.pay_lo .. pay_hi (2 to 9); none made: pay_hi. Fixed at the offer and printed.
func test_pay_from_the_record(t: T) -> void:
	t.eq(Contract.pay_of(null, &"home", 29, 29), 2, "29 judged, all made: under the minimum, the starting 2")
	t.eq(Contract.pay_of(null, &"home", 0, 29), 2, "29 judged, none made: still the starting 2")
	t.eq(Contract.pay_of(null, &"home", 10, 30), 2, "30 judged, 10 made: floor(0.9 x 3) = 2")
	t.eq(Contract.pay_of(null, &"home", 5, 30), 5, "30 judged, 5 made: floor(0.9 x 6) = 5")
	t.eq(Contract.pay_of(null, &"home", 1, 30), 9, "30 judged, 1 made: 27, clamped to 9")
	t.eq(Contract.pay_of(null, &"home", 0, 30), 9, "30 judged, none made: the upper clamp")
	t.eq(Contract.pay_of(null, &"home", 29, 30), 2, "30 judged, 29 made: under 1, clamped to 2")
	var tn := Settings.make({&"terminal.record_min": 10.0, &"terminal.pay_lo": 3.0, &"terminal.pay_hi": 6.0, &"terminal.edge": 0.8, &"terminal.pay.home": 4.0})
	t.eq(Contract.pay_of(tn, &"home", 1, 9), 4, "the starting pay and the minimum are live settings")
	t.eq(Contract.pay_of(tn, &"home", 5, 10), 3, "the lower clamp is a live setting")
	t.eq(Contract.pay_of(tn, &"home", 1, 10), 6, "the upper clamp is a live setting")
	t.eq(Contract.pay_of(tn, &"home", 2, 10), 4, "the edge is a live setting: floor(0.8 x 5)")
	# Through a real ride: the offer prints the record and the pay set from it.
	var seed := seed_offering(&"home", 1, 3)
	if not t.check(seed != "", "a seed offers EVERYONE HOME"):
		return
	var o := offer_of(PropDeal.ride(at_floor(seed, 1, 3))[0])
	t.eq(o.pay, 2, "EVERYONE HOME made 160 of 400: pays 2 for 1")
	var words := " ".join(Contract.offer_lines(o))
	t.check(words.contains("PAYS 2 FOR 1.") and words.contains("COMPANY RECORD: MADE 160 OF 400."), "the offer prints them: %s" % words)
	var b: Dictionary = Contract.block(term(PropDeal.ride(at_floor(seed, 1, 3))[0]))
	t.eq(b["offer"]["record"], [160, 400], "the block carries the counts the offer printed")
	var back := Contract.offer_lines(Contract.offer_of_block(Contract.dec(JSON.parse_string(JSON.stringify(Contract.enc(b))))["offer"]))
	t.eq(" ".join(back), words, "a screen prints exactly the host's words from the wire")

## A whole day of contracts (100 credits of tapes a floor, offers on the rides to floors 2 to 5, the bank after floor
## 5), every pay 2 to 9, every make-rate and every share: never above 1 + terminal.net_cap of the day without them;
## and where the pay is set from a record that matches the play (rate x pay at most 1), never above it on average.
func test_a_day_of_contracts_is_no_farm(t: T) -> void:
	for p in range(2, 10):
		for i in range(1, 100):
			var r := float(i) / 100.0
			for share: int in [1, 2, 3]:
				var ev := 0.0
				var best := 0
				for mask in 16:
					var prob := 1.0
					var net := 0
					for k in 4:
						var tapes := 100 * (k + 1)
						var stake := Contract.stake_of(null, tapes + mini(0, net), share)
						if mask & (1 << k):
							prob *= r
							net += stake * (p - 1)
						else:
							prob *= 1.0 - r
							net -= stake
					var bank := maxi(0, 500 + Contract.counted_net(null, net, 500))
					ev += prob * float(bank)
					best = maxi(best, bank)
				if not t.check(best <= 500 + floori(500.0 * Contract.NET_CAP + 1e-9), "pay %d, rate %.2f, share %d: best %d, never above 1 + terminal.net_cap times the day" % [p, r, share, best]):
					return
				if r * p <= 1.0 + 1e-9:
					t.check(ev <= 500.0 + 1e-6, "pay %d, rate %.2f, share %d: expected %.1f, never above the day" % [p, r, share, ev])

# ---------------------------------------------------------------------------------------------
# 3. The same seed, the same offer.

func test_same_seed_same_offer(t: T) -> void:
	var same_rec := rec_table()
	var kinds := {}
	for i in (16 if t.quick else 60):
		var seed := "k1-same-%d" % i
		var a := offer_of(PropDeal.ride(at_floor(seed, 1, 3, {}, true, 200, same_rec))[0])
		var b := offer_of(PropDeal.ride(at_floor(seed, 1, 3, {}, true, 200, same_rec))[0])
		if not t.check(a != null and b != null, "%s: the ride from floor 1 offers a contract" % seed):
			return
		t.check(a.kind == b.kind and a.pot == b.pot and a.hold_until == b.hold_until and a.pay == b.pay, "%s: the same offer twice" % seed)
		var place := Places.place_at(seed, 2, Places.FULL)
		t.eq(a.kind, Contract.draw(seed, 1, 1, place, {"crew": 3, "lights": false, "quota": false}), "%s: the kind is the seed's draw" % seed)
		kinds[a.kind] = true
	t.check(kinds.size() >= 3, "the seeds offer different contracts: %s" % str(kinds.keys()))

# ---------------------------------------------------------------------------------------------
# 4. Each judge, made and lost, from the run's own record.

func test_everyone_home(t: T) -> void:
	var s := live_on("k1-home", &"home", 3)
	var r: Array = judge_tick(s, s, still_inputs(s))
	t.eq(status_of(r[0]), &"holding", "home: holding while everyone is on their feet")
	var ok := {}
	for p in s.players:
		ok[p.id] = true
	var ev: Array[Dictionary] = []
	var made := Contract.leave(term(r[0]), ok, s.t, ev)
	t.eq(made.last.status, &"made", "home: everyone aboard at the end: made")
	t.eq(made.net, 10 * (2 - 1), "home pays 2 for 1: the stake comes back with as much again")
	var outs := (r[0] as Run.RunState).copy()
	var players: Array[Run.RunPlayer] = []
	for p in outs.players:
		var np := p.copy()
		if p.id == "p1":
			np.status = &"out"
		players.append(np)
	outs.players = players
	var r2: Array = judge_tick(r[0], outs, still_inputs(outs))
	t.eq(status_of(r2[0]), &"lost", "home: lost the tick someone is out")
	var ok2 := ok.duplicate()
	ok2.erase("p2")
	var left := Contract.leave(term(r[0]), ok2, s.t, ev)
	t.eq(left.last.status, &"lost", "home: one not aboard at the end: lost")
	t.eq(left.net, -10, "a lost contract takes its stake")

func test_on_the_clock(t: T) -> void:
	var s := live_on("k1-clock", &"clock", 2, "", 30)
	var r: Array = judge_tick(s, s, still_inputs(s))
	var started := term(r[0]).live.started
	var met := (r[0] as Run.RunState).copy()
	met.quota_met = true
	met.t = started + 29.0
	var prev := (r[0] as Run.RunState).copy()
	prev.t = met.t - DT
	t.eq(status_of(judge_tick(prev, met, still_inputs(met))[0]), &"made", "clock: the quota met within 30 s: made")
	var late := (r[0] as Run.RunState).copy()
	late.t = started + 30.5
	var prev2 := late.copy()
	prev2.t = late.t - DT
	var lr: Array = judge_tick(prev2, late, still_inputs(late))
	t.eq(status_of(lr[0]), &"lost", "clock: 30 s gone without the quota: lost")

## Everyone five metres out of the car, then a quarter of a metre on in one tick.
static func _moved_off(s: Run.RunState) -> Array:
	var at: Array[Run.RunPlayer] = []
	var players: Array[Run.RunPlayer] = []
	for i in s.players.size():
		var np := s.players[i].copy()
		np.body = Run.car_body(s.car, -5.0, -1.0 + i)
		at.append(np)
		var mp := np.copy()
		mp.body = Run.car_body(s.car, -5.25, -1.0 + i)
		players.append(mp)
	var a := s.copy()
	a.players = at
	var b := s.copy()
	b.players = players
	return [a, b]

## SOFT SHOES, and (SHOULD 10) judged by exactly what it prints: a sprint while moving, or a shout, off the car.
func test_soft_shoes(t: T) -> void:
	t.check(Contract.what_line(&"soft").contains("SPRINTS OR SHOUTS") and not Contract.what_line(&"soft").contains("METER"), "SOFT SHOES prints what it judges: %s" % Contract.what_line(&"soft"))
	var pair := _moved_off(live_on("k1-soft", &"soft", 2))
	var s: Run.RunState = pair[0]
	var moved: Run.RunState = pair[1]
	var off_car := false
	for p in moved.players:
		off_car = off_car or not Run.in_car(moved.car, p.body)
	t.check(off_car, "the test's bodies are off the car")
	var walk := still_inputs(moved)
	for i in walk:
		i.gait = &"walk"
	t.eq(status_of(judge_tick(s, moved, walk)[0]), &"holding", "soft: walking keeps it")
	var sprint := still_inputs(moved)
	for i in sprint:
		i.gait = &"sprint"
	t.eq(status_of(judge_tick(s, moved, sprint)[0]), &"lost", "soft: a sprint while moving off the car: lost")
	# A host who tunes a sprint quieter than the meter's red still loses it by a sprint: the words say a sprint.
	var quiet := Run.with_tuning(moved, {&"noise.sprint": 8.0})
	var quiet0 := Run.with_tuning(s, {&"noise.sprint": 8.0})
	t.eq(status_of(judge_tick(quiet0, quiet, sprint)[0]), &"lost", "soft: a sprint is lost however a host tunes its noise")
	# A shout off the car (the microphone on).
	var loud := moved.copy()
	loud.voice = true
	var loud0 := s.copy()
	loud0.voice = true
	var shout := still_inputs(loud)
	shout[0].voice_level = Run.Noises.VOICE_SHOUT_AT
	t.eq(status_of(judge_tick(loud0, loud, shout)[0]), &"lost", "soft: a shout off the car: lost")
	var talk := still_inputs(loud)
	talk[0].voice_level = Run.Noises.VOICE_SHOUT_AT - 1
	t.eq(status_of(judge_tick(loud0, loud, talk)[0]), &"holding", "soft: talking keeps it")
	t.eq(Contract.leave(term(live_on("k1-soft2", &"soft", 2)), {}, 0.0, []).last.status, &"made", "soft: never broken until the car leaves: made")

func test_second_look(t: T) -> void:
	var s := live_on("k1-second", &"second", 3)
	var ev: Array[Dictionary] = []
	for id: String in ["p0", "p0"]:
		var rd := TapeLib.Reading.new()
		rd.player_id = id
		rd.trait_name = &"stillness"
		rd.value = 5.0
		ev.append({"type": "readingClosed", "playerId": id, "reading": rd, "value": 5.0})
	var r: Array = judge_tick(s, s, still_inputs(s), ev)
	t.eq(status_of(r[0]), &"holding", "second: two readings by one player: still holding")
	var found := TapeLib.Reading.new()
	found.player_id = "p1"
	found.trait_name = &"found"
	found.value = 5.0
	var r1: Array = judge_tick(r[0], r[0], still_inputs(r[0]), [{"type": "readingClosed", "playerId": "p1", "reading": found, "value": 5.0}])
	t.eq(status_of(r1[0]), &"holding", "second: found credits are not a look at the resident")
	var rd2 := TapeLib.Reading.new()
	rd2.player_id = "p2"
	rd2.trait_name = &"stillness"
	rd2.value = 3.0
	var r2: Array = judge_tick(r1[0], r1[0], still_inputs(r1[0]), [{"type": "readingClosed", "playerId": "p2", "reading": rd2, "value": 3.0}])
	t.eq(status_of(r2[0]), &"made", "second: a second player's reading: made")
	t.eq(Contract.leave(term(r[0]), {}, 0.0, []).last.status, &"lost", "second: one look by the end: lost")

func test_one_stays(t: T) -> void:
	var s := live_on("k1-stays", &"stays", 3, "p1")
	var inside := s.copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		if p.id == "p1":
			np.body = Run.car_body(s.car, 1.0, 0.0)
		players.append(np)
	inside.players = players
	var r: Array = judge_tick(inside, inside, still_inputs(inside))
	t.eq(status_of(r[0]), &"holding", "stays: the named player in the car: holding")
	var far := inside.copy()
	var players2: Array[Run.RunPlayer] = []
	for p in inside.players:
		var np := p.copy()
		if p.id == "p1":
			np.body = Run.car_body(s.car, -6.0, 0.0)
		players2.append(np)
	far.players = players2
	var r2: Array = judge_tick(r[0], far, still_inputs(far))
	t.eq(status_of(r2[0]), &"lost", "stays: the named player six metres out of the car: lost")
	var ok := {"p0": true, "p1": true, "p2": true}
	t.eq(Contract.leave(term(r[0]), ok, 0.0, []).last.status, &"made", "stays: the named player aboard at the end: made")

## NO LIGHTS: after the doors have opened, a lamp switched on or a flare used loses it.
func test_no_lights(t: T) -> void:
	var s := live_on("k1-dark", &"dark", 2)
	var r: Array = judge_tick(s, s, still_inputs(s))
	t.eq(status_of(r[0]), &"holding", "dark: no light: holding")
	var lit: Array = judge_tick(r[0], r[0], still_inputs(r[0]), [{"type": "lampSwitched", "playerId": "p0", "on": true}])
	t.eq(status_of(lit[0]), &"lost", "dark: a lamp switched on after the doors: lost")
	var flare: Array = judge_tick(r[0], r[0], still_inputs(r[0]), [{"type": "flareUsed", "playerId": "p1"}])
	t.eq(status_of(flare[0]), &"lost", "dark: a flare used: lost")
	t.eq(Contract.leave(term(r[0]), {}, 0.0, []).last.status, &"made", "dark: no light by the end: made")

## MUST 4 (the judge's lamp probe) and SHOULD 12: a real ride with p0's lamp left on, NO LIGHTS taken. The lamp does not
## drain while the car is halted; as the doors open the rules switch it off and the contract holds; a lamp switched on
## after that loses it.
func test_a_lamp_left_on_at_the_doors(t: T) -> void:
	var rates := rec_table({}, [&"dark"])
	var s: Run.RunState = null
	for i in 200:
		var c := PropDeal.at_floor("k1-lamp-%d" % i, 1, 3)
		c = Run.with_lamp(c)
		c = pay(c, "p0", 200.0)
		c = Run.with_terminal(c, rates)
		c.lamps = {"p0": {"on": true, "charge": 50.0}}
		var rode: Run.RunState = PropDeal.ride(c)[0]
		if offer_of(rode) != null and offer_of(rode).kind == &"dark":
			s = rode
			break
	if not t.check(s != null, "a seed offers NO LIGHTS"):
		return
	var o := offer_of(s)
	var take := {}
	for id: String in ["p0", "p1", "p2"]:
		take[id] = ans(0, 0, o.seq, Contract.TAKE, 2)
	# Halted: no drain. (Answering takes it at once, but the card holds the halt to its clock.)
	var held: Array = ride_for(s, 2.0, take)
	var hs: Run.RunState = held[0]
	t.check(term(hs).halted, "the car is still held")
	t.check(absf(float(Run.lamp_of(hs, "p0").get("charge", 0.0)) - 50.0) < 1e-6, "no lamp drains while the car is halted (%.2f)" % float(Run.lamp_of(hs, "p0").get("charge", 0.0)))
	var r: Array = ride_for(hs, 150.0, take)
	var arrived: Run.RunState = r[0]
	if not t.check(term(arrived).live != null and term(arrived).live.kind == &"dark", "NO LIGHTS is live on arrival"):
		return
	t.check(bool(Run.lamp_of(arrived, "p0").get("on", false)), "the lamp is still on before the doors")
	var d: Array = to_doors(arrived, 20)
	var at: Run.RunState = d[0]
	t.eq(status_of(at), &"holding", "the doors opened with a lamp on: still holding")
	t.check(not bool(Run.lamp_of(at, "p0").get("on", true)), "the rules switched the lamp off as the doors opened")
	var said := false
	for e: Dictionary in d[1]:
		said = said or (e["type"] == "lampSwitched" and e.get("on") == false and e.get("by") == "contract")
		t.check(e["type"] != "contractLost", "no contract lost at the doors: %s" % str(e))
	t.check(said, "and said so (lampSwitched off)")
	# A lamp switched on after the doors: lost.
	var inputs := PropDeal.still(at)
	inputs[0].inv_op = &"lamp"
	inputs[0].inv_arg = 1
	var after := Run.step_run(at, inputs, DT)
	t.eq(status_of(after.state), &"lost", "a lamp switched on after the doors: lost")

## SHOULD 8: a player who drops off (no input) leaves the floor's crew; the named player of ONE STAYS dropping off voids
## it, the stake untouched. Round two, SHOULD 6: any of the floor's crew dropping off voids EVERYONE HOME too, so a
## downed friend's quit cannot save it; the stake is returned (a void never costs or pays). Other kinds go on.
func test_a_dropped_player(t: T) -> void:
	var s := live_on("k1-drop", &"home", 3)
	var some: Array[Run.PlayerInput] = []
	for i in still_inputs(s):
		if i.id != "p2":
			some.append(i)
	var r: Array = judge_tick(s, s, some)
	t.eq(status_of(r[0]), &"void", "home: p2 dropped off: void")
	t.eq(term(r[0]).live.why, Contract.DROP_WHY, "with the true reason")
	var hs := Contract.leave(term(r[0]), {"p0": true, "p1": true}, 0.0, [])
	t.check(hs.last.status == &"void" and hs.last.paid == 0 and hs.net == 0, "home voided by a drop: the stake returned, nothing paid")
	var soft := live_on("k1-drop3", &"soft", 3)
	var rs: Array = judge_tick(soft, soft, some)
	t.check(not term(rs[0]).live.crew.has("p2") and status_of(rs[0]) == &"holding", "SOFT SHOES: p2 dropped off: out of the floor's crew, still holding")
	var st := live_on("k1-drop2", &"stays", 3, "p1")
	var no_p1: Array[Run.PlayerInput] = []
	for i in still_inputs(st):
		if i.id != "p1":
			no_p1.append(i)
	var rv: Array = judge_tick(st, st, no_p1)
	t.eq(status_of(rv[0]), &"void", "ONE STAYS: the named player dropped off: void")
	var settled := Contract.leave(term(rv[0]), {"p0": true, "p2": true}, 0.0, [])
	t.check(settled.last.status == &"void" and settled.last.paid == 0 and settled.net == 0, "void: nothing paid, nothing taken")
	t.check(" ".join(Contract.settle_lines(settled.last)).contains("THE STAKE IS UNTOUCHED"), "and the settle says so")
	t.eq(Contract.live_line(term(rv[0]).live), "CONTRACT VOID.", "the floor's line says void")

## A contract live on a floor is judged by the run itself, through a real ride, arrival and leaving; and (MUST 2) what it
## wins is never staked again.
func test_through_a_real_ride(t: T) -> void:
	var seed := seed_offering(&"home", 1, 3)
	if not t.check(seed != "", "a seed offers EVERYONE HOME on the ride from floor 1"):
		return
	var s: Run.RunState = PropDeal.ride(at_floor(seed, 1, 3))[0]
	var o := offer_of(s)
	t.eq(o.pot, 200, "the pot is the crew's tapes")
	# Round two, MUST 2: the stakes are scaled together so the largest one wins at most the day's room (a quarter of 200: 50).
	t.eq(" ".join(Contract.offer_lines(o)).contains("STAKE 10, 25 OR 50."), true, "the stakes printed fit the day's room: %s" % " ".join(Contract.offer_lines(o)))
	var take := {}
	for id: String in ["p0", "p1", "p2"]:
		take[id] = ans(0, 0, o.seq, Contract.TAKE, 3)
	var r: Array = ride_for(s, 120.0, take)
	var arrived: Run.RunState = r[0]
	t.eq(arrived.phase, &"arriving", "the car arrived")
	var live := term(arrived).live
	if not t.check(live != null and live.status == &"holding" and live.stake == 50, "live on floor 2 with the largest printed stake: %s" % str(Contract.block(term(arrived)))):
		return
	var ev: Array[Dictionary] = []
	var leaving := arrived.copy()
	var players: Array[Run.RunPlayer] = leaving.players.duplicate()
	var aboard := {}
	for p in players:
		aboard[p.id] = true
	Run._ride_down(leaving, players, aboard, leaving.t, ev)
	t.eq(term(leaving).last.status, &"made", "everyone aboard as the car leaves: made")
	t.eq(term(leaving).net, 50, "the net is +50")
	t.eq(" ".join(Contract.settle_lines(term(leaving).last)), "CONTRACT MADE: EVERYONE HOME. 50 ADDED TO THE DAY'S PAY. " + Contract.MADE_GLOSS, "the settle prints it")
	t.eq(Contract.bank_counted(leaving.tuning, term(leaving), 200), 50, "and the bank pays exactly what was printed")
	t.eq(Contract.bank_counted(leaving.tuning, term(leaving), 40), 50, "even when fewer tapes reach the bank than were held at the offer")
	t.eq(Run.terminal_pot(leaving), 200, "the pot staked next is the tapes only: winnings are never staked again")
	var lost := leaving.copy()
	var tl := term(lost).copy()
	tl.net = -50
	lost.terminal = tl
	t.eq(Run.terminal_pot(lost), 150, "a loss comes off the pot")

# ---------------------------------------------------------------------------------------------
# 5. The stake's caps.

func test_stake_caps(t: T) -> void:
	for pot: int in [0, 1, 9, 10, 99, 1000]:
		t.check(Contract.stake_of(null, pot, 1) == pot / 10 and Contract.stake_of(null, pot, 2) == pot / 4 and Contract.stake_of(null, pot, 3) == pot / 2,
			"pot %d: a tenth, a quarter, a half" % pot)
		t.check(Contract.stake_of(null, pot, 3) <= pot and Contract.stake_of(null, pot, 4) == 0 and Contract.stake_of(null, pot, 0) == 0, "pot %d: never more than half, nothing else" % pot)
	var q := Run.day_quota_now(Run.create_run("k1-cap", PropDeal.ids_of(2), Places.FULL, true, true, true))
	t.check(q > 0, "the day has a quota (%d)" % q)
	for pre: int in [q + 10, maxi(0, q - 10)]:
		for net: int in [0, -40, -100000, 30, 100000]:
			for lock: bool in [false, true]:
				var s := Run.create_run("k1-cap", PropDeal.ids_of(2), Places.FULL, true, true, true)
				s = Run.with_deal(s)
				s = Run.with_terminal(s)
				if lock:
					s = Run.with_day_lock(s)
					s.day_earned = float(pre)
				var wallets_before := {}
				for id: String in s.wallets:
					wallets_before[id] = (s.wallets[id] as Run.Upgrades.UpgradeState).credits
				var ts := term(s).copy()
				ts.net = net
				s.terminal = ts
				var base := Run.create_run("k1-cap", PropDeal.ids_of(2), Places.FULL, true, true, true)
				if lock:
					base = Run.with_day_lock(base)
					base.day_earned = float(pre)
				var ev: Array[Dictionary] = []
				Run._settle_day(s, 1.0, pre, ev, false)
				Run._settle_day(base, 1.0, pre, ev, false)
				var got: Dictionary = s.day_result
				var want: Dictionary = base.day_result
				t.eq(str(got.get("kind")), str(want.get("kind")), "net %d, lock %s: the day's verdict is the rules' own (%s)" % [net, lock, want.get("kind")])
				# MUST 2: a positive net counts at most terminal.net_cap (a quarter) of what the tapes bank.
				var counted := net if net <= 0 else mini(net, pre / 4)
				t.eq(int(got.get("banked")), maxi(0, pre + counted), "net %d: banked %d, never under 0, a gain capped at a quarter" % [net, int(got.get("banked"))])
				for id: String in s.wallets:
					var after := (s.wallets[id] as Run.Upgrades.UpgradeState).credits
					t.check(after >= int(wallets_before.get(id, 0)) or str(got.get("kind")) != "made", "net %d: %s's savings never go down on a made day" % [net, id])
					var base_after := (base.wallets[id] as Run.Upgrades.UpgradeState).credits
					t.check(after <= base_after or net >= 0, "net %d: a loss never pays more than without it" % net)
					t.check(after >= base_after - maxi(0, -net) and after >= 0, "net %d: the most it can cost is the pot's share, never savings" % net)
				t.eq(term(s).net, 0, "the net is spent at the bank")
	var lk := Run.with_terminal(Run.with_deal(Run.with_day_lock(Run.create_run("k1-lock", PropDeal.ids_of(2), Places.FULL, true, true, true))))
	lk.day_earned = 100000.0
	var before := Run.day_locked(lk)
	var tl := term(lk).copy()
	tl.net = -100000
	lk.terminal = tl
	t.eq(Run.day_locked(lk), before, "BANK's lock is the same with the contracts' net far below 0")
	var w := Run.with_terminal(Run.with_deal(Run.create_run("k1-wipe", PropDeal.ids_of(2), Places.FULL, true, true, true)))
	var tw := term(w).copy()
	tw.net = 500
	w.terminal = tw
	Run._settle_day(w, 1.0, 0, [], true)
	t.eq(int(w.day_result.get("banked")), 0, "a wipe banks nothing, net or not")
	t.eq(term(w).net, 0, "and the net goes with the pot")

## SHOULD 7 (the judge's empty-pot probe): no offer, and no halt, when the smallest stake would be under 1 credit.
func test_nothing_to_stake_no_offer(t: T) -> void:
	for i in (10 if t.quick else 40):
		for pot: int in [0, 9]:
			var s: Run.RunState = PropDeal.ride(at_floor("k1-empty-%d" % i, 1, 3, {}, true, pot))[0]
			var off: Run.RunState = PropDeal.ride(at_floor("k1-empty-%d" % i, 1, 3, {}, false, pot))[0]
			t.check(offer_of(s) == null and not term(s).halted and s.timer == off.timer, "pot %d (seed %d): no offer, the ride as without the terminal" % [pot, i])
	# The lead's ruling, 30 Nov: a pot of 10 has room for 2, too little for three different stakes: no offer; a pot of
	# 100 is offered at any pay the test record sets (2 to 4), its smallest stake at least 1.
	t.eq(offer_of(PropDeal.ride(at_floor("k1-empty-0", 1, 3, {}, true, 10))[0]), null, "a pot of 10: no offer")
	var hundred := offer_of(PropDeal.ride(at_floor("k1-empty-0", 1, 3, {}, true, 100))[0])
	t.check(hundred != null and hundred.stakes[0] >= 1, "a pot of 100: offered, the smallest stake at least 1")

# ---------------------------------------------------------------------------------------------
# 6. The halt.

## MUST 6: every offer is at most 25 words, for every kind, place, pot and clock a host may set.
func test_every_offer_is_at_most_25_words(t: T) -> void:
	var rates := rec_table()
	for k in Contract.KINDS:
		for place in Contract.PLACES:
			if not Contract.prints_on(k, place):
				continue
			for pot: int in [10, 999, 9999999]:
				for clock: float in [60.0, 900.0]:
					var tune := Run.with_tuning(PropDeal.at_floor("k1-words", 1, 1), {StringName("terminal.clock." + String(place)): clock}).tuning
					var o := Contract.preview(tune, rates, k, place, pot, 3, 2)
					var n := Deal.word_count(Contract.offer_lines(o))
					t.check(n <= Contract.MAX_WORDS, "%s on %s, pot %d: %d words (at most 25): %s" % [k, place, pot, n, " ".join(Contract.offer_lines(o))])

## MUST 6 (the judge's ride-length probe) and round two's MUST 5: for every card and contract pair and crews of 1 to 8
## the reading time is the card's and then the contract's (less one notice, Deal.READ_LEAD), the time left to decide
## after reading both in turn is at least the full terminal.answer, and the hold fits under terminal.ceiling (75 s), so
## every pair is offered.
func test_the_answer_time_is_never_cut(t: T) -> void:
	var rates := rec_table()
	var cards: Array = Deal.CARDS.duplicate()
	cards.append(&"")
	var longest := 0.0
	for n in range(1, 9):
		for card: Variant in cards:
			var card_read := Deal.read_time(null, card, n) if card != &"" else 0.0
			for k in Contract.KINDS:
				for place in Contract.PLACES:
					if not Contract.prints_on(k, place):
						continue
					for depth: int in [2, 9, 16]:
						var o := Contract.preview(null, rates, k, place, 9999999, n, depth)
						var cr := Contract.read_time(null, o)
						var times := Contract.halt_times(null, card_read, cr)
						var both := card_read + cr - Deal.READ_LEAD if card_read > 0.0 else cr
						t.check(times[1] - both >= Contract.ANSWER - 1e-9, "crew %d, %s + %s on %s: %.2f s left to decide after reading both in turn (%.2f + %.2f)" % [n, card, k, place, times[1] - both, card_read, cr])
						t.check(absf(times[0] - both) < 1e-9, "crew %d, %s + %s: the reading time is both in turn" % [n, card, k])
						t.check(absf(times[1] - times[0] - Contract.ANSWER) < 1e-9, "crew %d, %s + %s on %s: %.2f s to answer after reading" % [n, card, k, place, times[1] - times[0]])
						t.check(times[1] <= times[2] + 1e-9 and absf(times[2] - Contract.CEILING) < 1e-9, "crew %d, %s + %s: under the 75 s ceiling (%.1f)" % [n, card, k, times[1]])
						longest = maxf(longest, times[1])
	t.check(longest > 0.0 and longest <= Contract.CEILING, "the longest hold of any pair: %.1f s" % longest)
	# Real rides, crews 1 to 8, nobody answering: the halt is the reading time and the full answer time, the ride that
	# and the settle.
	var seen := 0
	for n in range(1, 9):
		for i in (3 if t.quick else 10):
			var s: Run.RunState = PropDeal.ride(at_floor("k1-len-%d-%d" % [n, i], 1 + i % 4, n))[0]
			var o := offer_of(s)
			if o == null:
				continue
			seen += 1
			var d := PropDeal.offer_of(s)
			var card_read := Deal.read_time(s.tuning, d.card, n) if d != null else 0.0
			var cread := Contract.read_time(s.tuning, o)
			var both := card_read + cread - Deal.READ_LEAD if card_read > 0.0 else cread
			t.check(absf((o.read_until - o.opened) - both) < 1e-6, "crew %d: reading %.2f = card %.2f then contract %.2f" % [n, o.read_until - o.opened, card_read, cread])
			t.check(absf((o.hold_until - o.read_until) - Contract.ANSWER) < 1e-6, "crew %d: %.2f s to answer after reading" % [n, o.hold_until - o.read_until])
			var r0: Array = ride_for(s, 150.0)
			t.check(absf(float(r0[2]) - (o.hold_until - o.opened + Contract.SETTLE)) < DT + 1e-6, "crew %d: the ride is the halt and the settle (%.2f)" % [n, float(r0[2])])
			t.check(float(r0[2]) <= Contract.CEILING + Contract.SETTLE + DT, "crew %d: never past the ceiling and the settle" % n)
	t.check(seen >= 8, "real rides with an offer: %d" % seen)

func test_the_halt_ends_on_every_answer(t: T) -> void:
	var s: Run.RunState = PropDeal.ride(at_floor("k1-halt", 1, 3))[0]
	var o := offer_of(s)
	var d := PropDeal.offer_of(s)
	t.check(term(s).halted, "the car halts as the ride starts")
	var read := Contract.halt_times(null, Deal.read_time(null, d.card, 3) if d != null else 0.0, Contract.read_time(null, o))[0]
	t.check(absf((o.hold_until - o.opened) - (read + Contract.ANSWER)) < 1e-6, "the halt is the reading time and the answer time (%.2f)" % (o.hold_until - o.opened))
	t.check(absf(s.timer - (o.hold_until - o.opened + Contract.SETTLE)) < 1e-6, "the ride is the halt and the settle (%.2f)" % s.timer)
	var everyone := {}
	for id: String in ["p0", "p1", "p2"]:
		everyone[id] = ans(d.seq if d != null else 0, Deal.PASS, o.seq, Contract.PASS)
	var r: Array = ride_for(s, 3.0, everyone)
	var held: Run.RunState = r[0]
	t.check(not term(held).halted, "everyone answered both: the car moves at once")
	t.check(held.timer <= Contract.SETTLE + 1e-6, "and arrives the settle after (%.2f)" % held.timer)
	var moved := float(term(held).moved_at)
	var r2: Array = ride_for(held, 30.0)
	t.check(absf((r2[0] as Run.RunState).t - moved - Contract.SETTLE) < 0.11, "arrived %.2f s after moving" % ((r2[0] as Run.RunState).t - moved))

func test_the_halt_ends_on_its_clock_and_an_idle_player_cannot_stall_it(t: T) -> void:
	var s: Run.RunState = PropDeal.ride(at_floor("k1-idle", 1, 4))[0]
	var o := offer_of(s)
	var d := PropDeal.offer_of(s)
	var three := {}
	for id: String in ["p0", "p1", "p2"]:
		three[id] = ans(d.seq if d != null else 0, Deal.PASS, o.seq, Contract.PASS)
	var r: Array = ride_for(s, 150.0, three)
	var moved := -1.0
	for e: Dictionary in r[1]:
		if e["type"] == "terminalMoved":
			moved = float(e["t"])
	t.check(moved > 0.0 and moved <= o.hold_until + DT + 1e-6, "an idle player: the halt ends on its clock (%.2f, clock %.2f)" % [moved, o.hold_until])
	t.check((r[0] as Run.RunState).phase == &"arriving", "and the car arrives")
	t.check(float(r[2]) <= Contract.CEILING + Contract.SETTLE + DT + 1e-6, "never past the ceiling and the settle (%.2f s)" % float(r[2]))
	var r0: Array = ride_for(s, 150.0)
	t.check(absf(float(r0[2]) - (o.hold_until - o.opened + Contract.SETTLE)) < DT + 1e-6, "nobody answering: the ride is the halt and the settle (%.2f)" % float(r0[2]))
	t.eq(offer_of(r0[0]), null, "the offer is gone on arrival")

## The ceiling never cuts the time to answer: a contract whose hold would pass it is not offered (the car rides as it
## would with the card alone); a double or nothing's time raises it once.
func test_the_ceiling(t: T) -> void:
	var tight := {&"terminal.ceiling": 20.0, &"terminal.answer": 30.0}
	for i in 6:
		var s: Run.RunState = PropDeal.ride(at_floor("k1-ceil-%d" % i, 1, 3, tight))[0]
		var off: Run.RunState = PropDeal.ride(at_floor("k1-ceil-%d" % i, 1, 3, tight, false))[0]
		t.check(offer_of(s) == null and not term(s).halted and s.timer == off.timer, "a hold of 30 s and more under a 20 s ceiling: no offer, the card's ride")
	var roomy: Run.RunState = PropDeal.ride(at_floor("k1-ceil-0", 1, 3, {&"terminal.ceiling": 150.0, &"terminal.answer": 30.0}))[0]
	var o := offer_of(roomy)
	if not t.check(o != null, "a 150 s ceiling: offered"):
		return
	t.check(absf(o.hold_until - o.read_until - 30.0) < 1e-6 and absf(o.ceiling_at - o.opened - 150.0) < 1e-6, "the full answer time, the ceiling as set")
	var late := Contract.with_hold(term(roomy).copy(), o.opened + 500.0)
	t.check(absf(late.offer.hold_until - (o.opened + 500.0)) < 1e-6 and late.offer.ceiling_at >= late.offer.hold_until, "a double or nothing's time is never cut either")

## MUST 5: ONE STAYS is taken only if the one named takes it too.
func test_one_stays_needs_the_named_to_take(t: T) -> void:
	var stays_rec := rec_table({}, [&"stays"])
	var seed := seed_offering(&"stays", 1, 4, {}, stays_rec)
	if not t.check(seed != "", "a seed offers ONE STAYS to four"):
		return
	var s: Run.RunState = PropDeal.ride(at_floor(seed, 1, 4, {}, true, 200, stays_rec))[0]
	var o := offer_of(s)
	var bench := {}
	for id: String in ["p0", "p1", "p2"]:
		bench[id] = ans(0, 0, o.seq, Contract.TAKE, 1, "p3")
	bench["p3"] = ans(0, 0, o.seq, Contract.PASS)
	var r: Array = ride_for(s, (o.read_until - o.opened) + 1.0, bench)
	t.eq(offer_of(r[0]).state, &"open", "three take and name a fourth who passes: not taken")
	var r2: Array = ride_for(r[0], 150.0, bench)
	var passed := false
	for e: Dictionary in r2[1]:
		passed = passed or e["type"] == "contractPassed"
		t.check(e["type"] != "contractTaken", "never taken: %s" % str(e))
	t.check(passed and term(r2[0]).live == null, "it is passed when the halt ends")
	var agreed := bench.duplicate()
	agreed["p3"] = ans(0, 0, o.seq, Contract.TAKE, 1, "p3")
	var r3: Array = ride_for(s, (o.read_until - o.opened) + 1.0, agreed)
	var a := offer_of(r3[0])
	t.check(a.state == &"taken" and a.named == "p3", "the one named takes it too: taken, p3 stays (%s, %s)" % [a.state, a.named])
	# K2X (the lead's ruling, from the style judge): the offer no longer says "taker" (engine words); it says one of the
	# crew stays, and the panel's own line names who (client/terminal_view.gd KEYS_STAYS, yourself when you take).
	t.eq(Contract.what_line(&"stays"), "ONE OF YOU NEVER LEAVES THE LIFT.", "the offer says one of the crew never leaves the lift")
	t.eq(Contract.what_line(&"stays", 0, "Ann"), "ANN NEVER LEAVES THE LIFT.", "and, once taken, who")

## MUST 3 (the judge's solo probe): a crew of one is never offered SECOND LOOK or ONE STAYS.
func test_a_crew_of_one(t: T) -> void:
	t.check(not Contract.eligible(Places.CLINIC, {"crew": 1, "lights": true, "quota": true}).has(&"second"), "SECOND LOOK needs two players")
	t.check(Contract.eligible(Places.CLINIC, {"crew": 2, "lights": true, "quota": true}).has(&"second"), "two may be offered it")
	var offers := 0
	var bad := 0
	for i in (60 if t.quick else 300):
		var o := offer_of(PropDeal.ride(at_floor("k1-solo-%d" % i, 1 + i % 4, 1))[0])
		if o != null:
			offers += 1
			if o.kind == &"second" or o.kind == &"stays" or o.kind == &"home":
				bad += 1
	t.check(offers > 0, "solo rides offered contracts (%d)" % offers)
	t.eq(bad, 0, "and never SECOND LOOK, ONE STAYS or EVERYONE HOME")
	# Round two, MUST 3: alone EVERYONE HOME could not be lost (out or caught alone is a wipe, which voids it).
	t.check(not Contract.eligible(Places.CLINIC, {"crew": 1, "lights": true, "quota": true}).has(&"home"), "EVERYONE HOME needs two players")
	t.check(Contract.eligible(Places.CLINIC, {"crew": 2, "lights": true, "quota": true}).has(&"home"), "two may be offered it")

## Round two, MUST 1: a host's move (F6) voids a live contract and an offer still open or taken, and ends the halt: no
## contract is judged on a floor it was not taken for, nothing staked is lost, nothing paid, the record untouched, and
## the lamps drain again.
func test_a_host_move_voids_the_contract(t: T) -> void:
	for k: StringName in [&"soft", &"dark", &"home", &"second", &"clock"]:
		var s := live_on("k1-move-" + String(k), k, 3)
		var rec_before := term(s).record.duplicate()
		var ev: Array[Dictionary] = []
		var m := HostMove.apply(s, 4, s.t, ev)
		var ts := term(m)
		t.check(ts.live == null and ts.last != null and ts.last.status == &"void" and ts.last.why == Contract.MOVED_WHY and ts.last.paid == 0, "%s: moved from 2 to 4: void, %s" % [k, str(Contract.block(ts))])
		var said := false
		for e: Dictionary in ev:
			said = said or (e["type"] == "contractVoid" and e.get("why") == Contract.MOVED_WHY)
		t.check(said, "%s: and the contractVoid event says why" % k)
		var later: Array = to_doors(m, 200)
		var leave_ev: Array[Dictionary] = []
		var gone := (later[0] as Run.RunState).copy()
		var players: Array[Run.RunPlayer] = gone.players.duplicate()
		var aboard := {}
		for p in players:
			aboard[p.id] = true
		Run._ride_down(gone, players, aboard, gone.t, leave_ev)
		t.check(term(gone).net == 0 and term(gone).record == rec_before, "%s: at the next departure nothing is paid or taken, the record unchanged (net %d)" % [k, term(gone).net])
	# During the halt: the open offer is void and the car is no longer held, so lamps drain.
	var hs: Run.RunState = PropDeal.ride(at_floor(seed_offering(&"home", 1, 3), 1, 3))[0]
	if not t.check(offer_of(hs) != null and Run.terminal_halted(hs), "a ride with an offer is held"):
		return
	var hev: Array[Dictionary] = []
	var hm := HostMove.apply(hs, 4, hs.t, hev)
	t.check(not Run.terminal_halted(hm) and offer_of(hm) == null, "moved during the halt: not held, no offer")
	var void_said := false
	for e: Dictionary in hev:
		void_said = void_said or (e["type"] == "contractVoid" and e.get("why") == Contract.MOVED_WHY)
	t.check(void_said, "the open offer is void with the true reason")
	# A taken offer, still riding: void, its stake untouched.
	var o := offer_of(hs)
	var take := {}
	for id: String in ["p0", "p1", "p2"]:
		take[id] = ans(0, 0, o.seq, Contract.TAKE, 1)
	var taken: Run.RunState = ride_for(hs, 1.0, take)[0]
	if t.check(offer_of(taken) != null and offer_of(taken).state == &"taken", "taken on the ride"):
		var tm := HostMove.apply(taken, 4, taken.t, [])
		t.check(term(tm).last != null and term(tm).last.status == &"void" and term(tm).net == 0 and term(tm).live == null, "moved with a taken offer: void, nothing moved")
		var after: Array = to_doors(tm, 40)
		t.eq(term(after[0]).live, null, "and nothing is live on the floor the crew was moved to")

## Round two, MUST 2 (the lead's ruling, 30 Nov): what is printed is paid. The three stakes are scaled together so the
## largest one's win fits the day's room under terminal.net_cap (from the tapes held at the offer). A day of four
## offers at pays 2, 4 and 9, every share and every outcome, the tapes at the bank as many as or far fewer than at the
## offers: the bank is the tapes plus exactly the sum of the printed settles whenever it is not floored at 0. Then real
## rides whose record pays 2, 4 and 9: offered, taken at the largest stake, made, and the bank pays what was printed.
func test_what_is_printed_is_paid(t: T) -> void:
	var tune := Run.create_run("k1-paid", PropDeal.ids_of(2), Places.FULL, true, true, true).tuning
	var checked := 0
	var offered := {}
	for p: int in [2, 4, 9]:
		for share: int in [1, 2, 3]:
			for tapes_end: int in [400, 100, 0]:
				for mask in 16:
					var st := Contract.make()
					var printed := 0
					for k in 4:
						var pot := 100 * (k + 1) + mini(0, st.net)
						var o := Contract.preview(tune, {}, &"soft", Places.CLINIC, pot, 3, 2)
						o.pay = p
						var room := Contract.room_of(tune, pot, st.net)
						var lim := Contract.with_room(o, room)
						if lim == null:
							continue
						offered[p] = true
						for i in 3:
							t.check(lim.stakes[i] * (p - 1) <= room, "pay %d: every printed stake's win fits the room %d" % [p, room])
						st = Contract.open(st, lim, 1, k + 1, 0.0, [1.0, 2.0, 3.0] as Array[float])
						var stake := lim.stakes[share - 1]
						var paid := stake * (p - 1) if mask & (1 << k) else -stake
						printed += paid
						var nst := st.copy()
						nst.net = st.net + paid
						st = nst
					var counted := Contract.bank_counted(tune, st, tapes_end)
					if tapes_end + printed >= 0:
						checked += 1
						if not t.eq(tapes_end + counted, tapes_end + printed, "pay %d share %d tapes %d mask %d: the bank pays every printed settle" % [p, share, tapes_end, mask]):
							return
	t.check(checked > 100 and offered.size() == 3, "days checked: %d, pays offered: %s" % [checked, str(offered.keys())])
	# Real rides: a record that pays 2, 4 or 9 (made 160, 90 or 20 of 400), EVERYONE HOME taken at the largest stake.
	for rate: float in [0.4, 0.225, 0.05]:
		var rec := rec_table({&"home": rate}, [&"home"])
		var seed := seed_offering(&"home", 1, 3, {}, rec)
		if not t.check(seed != "", "rate %.3f: a seed offers EVERYONE HOME" % rate):
			continue
		var s: Run.RunState = PropDeal.ride(at_floor(seed, 1, 3, {}, true, 200, rec))[0]
		var o := offer_of(s)
		var want_pay: int = {0.4: 2, 0.225: 4, 0.05: 9}[rate]
		t.eq(o.pay, want_pay, "rate %.3f: the record's pay" % rate)
		t.check(o.stakes[0] >= 1 and o.stakes[0] < o.stakes[1] and o.stakes[1] < o.stakes[2] and o.stakes[2] * (o.pay - 1) <= 50, "pay %d: three stakes, the largest win within a quarter of 200: %s" % [o.pay, str(o.stakes)])
		var take := {}
		for id: String in ["p0", "p1", "p2"]:
			take[id] = ans(0, 0, o.seq, Contract.TAKE, 3)
		var arrived: Run.RunState = ride_for(s, 150.0, take)[0]
		if not t.check(term(arrived).live != null, "pay %d: live on the floor" % o.pay):
			continue
		var leaving := arrived.copy()
		var players: Array[Run.RunPlayer] = leaving.players.duplicate()
		var aboard := {}
		for p in players:
			aboard[p.id] = true
		Run._ride_down(leaving, players, aboard, leaving.t, [])
		var won := o.stakes[2] * (o.pay - 1)
		t.eq(" ".join(Contract.settle_lines(term(leaving).last)), ("CONTRACT MADE: EVERYONE HOME. %d ADDED TO THE DAY'S PAY. " % won) + Contract.MADE_GLOSS, "pay %d: the settle prints the win" % o.pay)
		for tapes: int in [200, 0]:
			t.eq(Contract.bank_counted(leaving.tuning, term(leaving), tapes), won, "pay %d, %d tapes at the bank: it pays exactly the %d printed" % [o.pay, tapes, won])
	# Through a real ride: a day already up to its room offers nothing, and the ride is the card's.
	for i in 6:
		var s0 := at_floor("k1-room-%d" % i, 1, 3)
		var full := term(s0).copy()
		full.net = 50
		s0.terminal = full
		var s: Run.RunState = PropDeal.ride(s0)[0]
		var off: Run.RunState = PropDeal.ride(at_floor("k1-room-%d" % i, 1, 3, {}, false))[0]
		t.check(offer_of(s) == null and not term(s).halted and s.timer == off.timer, "the day's room used up (50 of a quarter of 200): no offer, the card's ride")

## The lead's ruling, 30 Nov: the three stakes are scaled together, in proportion within rounding, and are always three
## different numbers of at least 1; when scaling would make them otherwise, no offer. Every pot 1 to 1500, pays 2 to 9,
## the day's net so far, and stake shares as set by default and close together (10, 11, 12 percent).
func test_the_stakes_scale_together(t: T) -> void:
	var base := PropDeal.at_floor("k1-scale", 1, 1)
	var tunes := [base.tuning, Run.with_tuning(base, {&"terminal.share1": 10.0, &"terminal.share2": 11.0, &"terminal.share3": 12.0}).tuning]
	var offers := 0
	var refused := 0
	for tune: Variant in tunes:
		for pot in range(1, 1501, 7):
			for p in range(2, 10):
				for net: int in [0, 20, -30]:
					var o := Contract.preview(tune, {}, &"soft", Places.CLINIC, pot, 3, 2)
					o.pay = p
					var room := Contract.room_of(tune, pot, net)
					var lim := Contract.with_room(o, room)
					var top := o.stakes[2]
					var f := 1.0 if top * (p - 1) <= room else float(maxi(0, room)) / float(top * (p - 1))
					var want: Array[int] = [floori(o.stakes[0] * f + 1e-9), floori(o.stakes[1] * f + 1e-9), floori(o.stakes[2] * f + 1e-9)]
					var ok := want[0] >= 1 and want[0] != want[1] and want[1] != want[2] and want[0] != want[2]
					if lim == null:
						refused += 1
						if not t.check(not ok, "pot %d pay %d net %d: refused only when the scaled stakes %s are under 1 or not three different numbers" % [pot, p, net, str(want)]):
							return
						continue
					offers += 1
					var sk := lim.stakes
					if not t.check(sk[0] >= 1 and sk[0] != sk[1] and sk[1] != sk[2] and sk[0] != sk[2], "pot %d pay %d: three different stakes of at least 1: %s" % [pot, p, str(sk)]):
						return
					for i in 3:
						if not t.check(absf(float(sk[i]) - o.stakes[i] * f) < 1.0 + 1e-6 and sk[i] <= o.stakes[i], "pot %d pay %d: stake %d is %d, in proportion (%.2f x %d)" % [pot, p, i + 1, sk[i], f, o.stakes[i]]):
							return
					if not t.check(sk[2] * (p - 1) <= maxi(0, room) and (f >= 1.0 or (sk[2] + 1) * (p - 1) > room), "pot %d pay %d: the largest win fits the room %d, as closely as whole credits allow" % [pot, p, room]):
						return
	t.check(offers > 1000 and refused > 100, "offers %d, refused %d" % [offers, refused])
## Round two, MUST 4: the day's cap on contract winnings is a quarter of the tapes, a live setting.
func test_the_day_cap_is_a_quarter(t: T) -> void:
	t.eq(Contract.NET_CAP, 0.25, "the default is 0.25")
	var tune := Run.create_run("k1-cap4", PropDeal.ids_of(2), Places.FULL, true, true, true).tuning
	t.eq(Contract.net_cap(tune), 0.25, "and the game's value is the default")
	t.eq(Contract.room_of(tune, 200, 0), 50, "a pot of 200 has room for 50")
	t.eq(Contract.room_of(Run.with_tuning(PropDeal.at_floor("k1-cap4", 1, 1), {&"terminal.net_cap": 0.5}).tuning, 200, 0), 100, "terminal.net_cap 0.5: room for 100")

## Round two, SHOULD 8: the words match the judge. ONE STAYS lost with the named player downed at the lift says they went
## down, not that they left; terminal.edge's text claims no edge the clamp removes.
func test_the_words_match_the_judge(t: T) -> void:
	var s := live_on("k1-stays-down", &"stays", 3, "p1")
	var down := s.copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		if p.id == "p1":
			np.body = Run.car_body(s.car, 1.0, 0.0)
			np.status = &"down"
		players.append(np)
	down.players = players
	var r: Array = judge_tick(down, down, still_inputs(down))
	t.eq(status_of(r[0]), &"lost", "the named player downed in the car: lost")
	t.eq(term(r[0]).live.why, "THEY WENT DOWN", "and it says they went down")
	t.check(Deal.word_count(PackedStringArray(["THEY WENT DOWN"])) <= Deal.word_count(PackedStringArray(["THEY LEFT THE LIFT"])), "in no more words")
	var row_text := ""
	for row: Array in Settings.ROWS:
		if row[0] == &"terminal.edge":
			row_text = str(row[3])
	t.check(row_text != "" and not row_text.contains("edge") and row_text.contains("never under"), "terminal.edge's text claims no edge: %s" % row_text)

# ---------------------------------------------------------------------------------------------
# 7. 200 ms of delay: two clients see the host's offer, answers and settle.

func test_two_clients_with_200ms_agree(t: T) -> void:
	var seed := "k1-net"
	var net := Transport.MemoryNetwork.new("%s:net" % seed)
	var ids: Array[String] = ["p0", "p1"]
	var rules := rules_with(["deal_", "terminal_"])
	var rates := rec_table({}, [&"home"])
	var prep := func(s0: Run.RunState) -> Run.RunState:
		var s1: Run.RunState = rules.prepare(s0).copy()
		s1.terminal = Contract.make(rates)
		return s1
	var host := Host.new(net.connect_peer("host"), seed, ids, 0.0, prep, Callable(rules, "step"))
	var clients: Array[Client] = []
	for id in ids:
		var tr := net.connect_peer(id)
		for pair: Array in [["host", id], [id, "host"]]:
			net.set_link(pair[0], pair[1], Transport.LinkConfig.make(0.2))
		clients.append(Client.new(tr, "host", id, 0.0))
	var clock: Array[float] = [0.0]
	var step := func(secs: float, answer: bool) -> void:
		var end: float = clock[0] + secs
		while clock[0] < end:
			clock[0] += 0.025
			var g: float = clock[0]
			net.now = g
			host.update(g)
			for c in clients:
				c.receive(g)
			for i in clients.size():
				var c: Client = clients[i]
				var lf := Client.LocalFrame.new()
				var me: Run.RunPlayer = null
				for p in host.state.players:
					if p.id == ids[i]:
						me = p
				lf.body = me.body if me != null else Move.Body.make(0.0, 0.0, 0, 0.0)
				if answer and c.latest is Dictionary and (c.latest as Dictionary).get("terminal") is Dictionary:
					var tb: Dictionary = c.latest["terminal"]
					if tb["offer"] is Dictionary:
						# p0 takes a quarter, p1 a half: the share is the tie's smaller, a quarter.
						lf.deal = ans(0, 0, int(tb["offer"]["seq"]), Contract.TAKE, 2 if i == 0 else 3)
				c.frame(g, lf)
	step.call(2.0, false)
	for c in clients:
		t.check(c.latest is Dictionary and (c.latest as Dictionary).get("terminal") is Dictionary, "a client knows the terminal is on before any offer")
	var s := host.state.copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		np.aboard = true
		np.body = Run.car_body(s.car, 1.0, 0.0)
		players.append(np)
	s.players = players
	s = pay(s, "p0", 80.0)
	var aboard := {"p0": true, "p1": true}
	var ev: Array[Dictionary] = []
	Run._ride_down(s, players, aboard, s.t, ev)
	s.players = players
	host.state = s
	if not t.check(offer_of(s) != null, "the ride offers a contract"):
		return
	step.call(20.0, true)
	var hs := host.state
	var ts := term(hs)
	t.check((ts.offer != null and ts.offer.state == &"taken") or ts.live != null, "the host took the contract on both answers")
	var seen: Array = []
	for c in clients:
		var latest: Dictionary = c.latest
		var at := host.state_at(int(latest["tick"]))
		if not t.check(at != null and latest.get("terminal") is Dictionary, "the client has a terminal block"):
			return
		var want: Variant = Contract.dec(JSON.parse_string(JSON.stringify(Contract.enc(Contract.block(at.terminal)))))
		t.check(latest["terminal"] == want, "a client's block is the host's at tick %d" % int(latest["tick"]))
		seen.append(latest["terminal"])
	for b: Dictionary in seen:
		var o: Variant = b["offer"]
		var l: Variant = b["live"]
		t.check((o is Dictionary and int(o["stake"]) == 10) or (l is Dictionary and int(l["stake"]) == 10), "both see the middle stake of 80 staked, scaled to the day's room (8, 20, 40 to 4, 10, 20): %s" % str(b))
	step.call(60.0, false)
	if not t.check(host.state.phase != &"riding" and host.state.depth == 2, "the car arrived on floor 2 (%s, %d)" % [host.state.phase, host.state.depth]):
		return
	var after := host.state.copy()
	var ps2: Array[Run.RunPlayer] = after.players.duplicate()
	Run._ride_down(after, ps2, aboard, after.t, ev)
	after.players = ps2
	host.state = after
	t.eq(term(after).last.status if term(after).last != null else &"", &"made", "everyone home: made")
	step.call(3.0, false)
	var settled: Array = []
	for c in clients:
		var tb: Variant = (c.latest as Dictionary).get("terminal")
		settled.append(tb["last"] if tb is Dictionary else null)
	t.check(settled[0] is Dictionary and settled[0] == settled[1] and int(settled[0]["paid"]) == 10, "both clients see the same settle (10 won at 2 for 1): %s" % str(settled))

# ---------------------------------------------------------------------------------------------
# 8. Forged.

func test_a_client_cannot_make_a_contract(t: T) -> void:
	var base := {"type": "input", "seq": 1, "ct": 1.0, "body": Move.Body.make(0.0, 0.0, 0, 0.0), "eye": 1.65, "yaw": 0.0, "pitch": 0.0, "hFovDeg": 90.0, "vFovDeg": 70.0,
		"raised": false, "holdDoors": false, "gait": "walk", "seeing": false, "calls": 0, "pickUps": 0, "ackEvent": 0, "ackHt": -1.0, "renderTime": 0.0, "placeAck": 0, "seen": []}
	var good := base.duplicate()
	good["deal"] = ans(0, 0, 4, Contract.TAKE, 2, "p1")
	var back: Variant = Protocol.decode(Protocol.encode(good))
	t.check(back != null and back.get("deal") == [0, 0, "", 0, -1, 4, Contract.TAKE, 2, "p1"], "a contract answer survives the wire: %s" % str(back.get("deal") if back != null else null))
	var enc: Array = JSON.parse_string(Protocol.encode(good))
	for bad: Array in [[0, 0, "", 0, -1, 4, 1, 2, "p1", "made"], [0, 0, "", 0, -1, 4, 3, 2, "p1"], [0, 0, "", 0, -1, 4, 1, 4, "p1"], [0, 0, "", 0, -1, 4, 1, 2]]:
		var forged := enc.duplicate(true)
		forged[28] = bad
		t.eq(Protocol.decode(JSON.stringify(forged)), null, "a forged answer is refused: %s" % str(bad))
	var s: Run.RunState = PropDeal.ride(at_floor("k1-forge", 1, 2))[0]
	var blk: Dictionary = Contract.block(term(s))
	var text := JSON.stringify(Contract.enc(blk))
	t.check(Contract.dec(JSON.parse_string(text)) is Dictionary, "the host's block decodes")
	var arr: Array = JSON.parse_string(text)
	var odd := arr.duplicate(true)
	odd[3][11] = 7
	t.eq(Contract.dec(odd), null, "an offer state out of range is refused")
	var odd2 := arr.duplicate(true)
	odd2.append(1)
	t.eq(Contract.dec(odd2), null, "a block of the wrong length is refused")
	var odd3 := arr.duplicate(true)
	odd3[3][6] = [5, 4]
	t.eq(Contract.dec(odd3), null, "a record with more made than judged is refused")
	var odd5 := arr.duplicate(true)
	odd5[3][6] = [1, 4, 1]
	t.eq(Contract.dec(odd5), null, "a record that is not two counts (an old rate) is refused")
	var odd4 := arr.duplicate(true)
	odd4[3][2] = 1
	t.eq(Contract.dec(odd4), null, "a pay of 1 for 1 is refused")
	var l := live_on("k1-forge2", &"second", 2)
	var same := Run.with_terminal_answers(l, Run.deal_crew(l), {"p0": ans(0, 0, 1, Contract.TAKE, 3), "p1": ["made", "made", "made", 0, 0, 1, 1, 1, ""]}, [])
	t.check(same == l, "on a floor, an answer changes nothing")
	var ev: Array[Dictionary] = []
	var odd_ans := Contract.answer(term(PropDeal.ride(at_floor("k1-forge3", 1, 2))[0]), ["p0", "p1"] as Array[String], {"p0": [0, 0, "", 0, -1, 1, "made", 1, ""]}, 1.0, ev)
	t.check(odd_ans.offer.votes.is_empty(), "a choice that is not take or pass is no answer")

# ---------------------------------------------------------------------------------------------
# 9. The data, the words, the tail.

func test_which_floors_print_which(t: T) -> void:
	for k in Contract.KINDS:
		var floors: Array = Contract.info(k).get("floors", [])
		t.check(not floors.is_empty(), "%s: printed somewhere" % k)
		for f: Variant in floors:
			t.check(Contract.PLACES.has(StringName(str(f))), "%s: %s is a floor of the deck" % [k, f])
	for place in Contract.PLACES:
		var trait_name := Places.resident(place).trait_name
		t.eq(Contract.prints_on(&"soft", place), trait_name == &"hearing" or trait_name == &"listening", "%s: SOFT SHOES only where the resident hears (%s)" % [place, trait_name])
		# SHOULD 9: never a contract that sets a player up for a resident's rule: ONE STAYS leaves a player alone at the
		# lift, so never where a resident hunts a player who is alone.
		for lonely: bool in [false, true]:
			if Places.resident_in(place, lonely).trait_name == &"lonely":
				t.check(not Contract.prints_on(&"stays", place), "%s: ONE STAYS is never printed where the resident hunts a lone player" % place)
	t.check(not Contract.prints_on(&"stays", Places.ANNEX), "ONE STAYS is never printed on the Annex")
	t.check(not Contract.prints_on(&"stays", Places.PLAYROOM), "ONE STAYS is never printed on the Playroom (nobody can hide in the car from its search)")
	t.check(Contract.eligible(&"ward", {"crew": 4, "lights": true, "quota": true}).is_empty(), "no contract on the Ward")
	t.check(not Contract.eligible(Places.CLINIC, {"crew": 1, "lights": true, "quota": true}).has(&"stays"), "ONE STAYS needs two players")
	t.check(not Contract.eligible(Places.CLINIC, {"crew": 4, "lights": false, "quota": true}).has(&"dark"), "NO LIGHTS needs lights in the run")
	t.check(not Contract.eligible(Places.CLINIC, {"crew": 4, "lights": true, "quota": false}).has(&"clock"), "ON THE CLOCK needs the floor quota")

func test_the_words_never_name_a_rule(t: T) -> void:
	var banned: Array[String] = ["STILLNESS", "HEARING", "HEARS", "LISTEN", "LONELY", "LOOKED AT", "WATCHED", "SEES", "SIGHT", "MOVES WHEN", "ALONE"]
	var lines := PackedStringArray()
	var rates := rec_table()
	for k in Contract.KINDS:
		for place in Contract.PLACES:
			var o := Contract.preview(null, rates, k, place, 120, 3, 2)
			lines.append_array(Contract.offer_lines(o))
			var l := Contract.Live.new()
			l.kind = k
			for st: StringName in Contract.LIVE_STATES:
				l.status = st
				l.why = "A LIGHT WAS USED"
				l.paid = 12 if st == &"made" else -12
				lines.append(Contract.live_line(l))
				lines.append_array(Contract.settle_lines(l))
	for why: String in ["SOMEONE DID NOT COME HOME", "THE CLOCK RAN OUT", "SOMEONE SPRINTED OR SHOUTED", "ONLY ONE LOOK", "THEY LEFT THE LIFT", "A LIGHT WAS USED", "THE FLOOR WAS SKIPPED", "THE ONE NAMED DROPPED OFF", "THEY WENT DOWN", Contract.MOVED_WHY, Contract.DROP_WHY]:
		lines.append(why)
	lines.append(Contract.halt_line())
	for line in lines:
		for w in banned:
			t.check(not line.to_upper().contains(w), "%s names a rule (%s)" % [line, w])
	var o2 := Contract.preview(null, rates, &"clock", Places.ANNEX, 100, 3, 2)
	var words := " ".join(Contract.offer_lines(o2))
	t.check(words.contains("PAYS 3 FOR 1.") and words.contains("STAKE 10, 25 OR 50.") and words.contains("COMPANY RECORD: MADE 120 OF 400."), "the offer prints its pay, its stakes and its record before any answer: %s" % words)
	t.check(words.contains("5:00"), "ON THE CLOCK prints its time")

func test_the_tail_and_the_rooms(t: T) -> void:
	var names := init_names()
	t.eq(names.slice(names.size() - 22), ["minder_instr_", "recreation_", "terminal_", "all_aboard_", "leaps_", "door_time_", "clinic_once_", "rec_pct_", "resume_floors_", "shop_cabinet_", "with_skeletons_", "gone_mark_", "with_annex2_", "deep_pay_", "chase_share_", "assignments_", "rigger_near_", "nerve_recovery_", "solo_desk_", "solo_calm_", "resident_bursts_", "alone_ring_"] as Array[String], "the agreed tail: ..., minder_instr_, recreation_, terminal_, then DOOR1's all_aboard_, MOVE1's leaps_, T6C's door_time_, OC1's clinic_once_ and RC1's rec_pct_, resume_floors_ and shop_cabinet_, SK1's with_skeletons_, NF1's gone_mark_, SK3's with_annex2_, PY4's deep_pay_ and chase_share_, BC1's assignments_, AV7C's rigger_near_, NERVE3's nerve_recovery_, DESK6's solo_desk_")
	# SHIP-ON (owner, 30 Nov): the rooms now switch it on; terminal=0 switches it off (no such argument here).
	t.check(HostRules.terminal_by_arg(), "the rooms switch it on unless started with terminal=0")
	var hr := FileAccess.get_file_as_string("res://net/host_rules.gd")
	t.check(hr.contains("static func terminal_by_arg() -> bool:
	return not _arg_off(\"terminal\")"), "terminal=0 is the switch that turns it off")
	var room := FileAccess.get_file_as_string("res://server/room.gd")
	var local := FileAccess.get_file_as_string("res://net/local_room.gd")
	# DOOR1 added all_aboard_ after it: the terminal's switch is passed just before all aboard's.
	t.check(room.contains("HostRules.terminal_by_arg(),") and room.find("HostRules.terminal_by_arg(),") < room.find("HostRules.all_aboard_by_arg(),"), "server/room.gd passes it, then all aboard's last")
	t.check(local.contains("HostRules.terminal_by_arg(),") and local.find("HostRules.terminal_by_arg(),") < local.find("HostRules.all_aboard_by_arg(),"), "net/local_room.gd passes it, then all aboard's last")
	# SHOULD 13: the checks that run with the terminal off keep their own waits.
	var leave_net := FileAccess.get_file_as_string("res://tests/prop_leave_net.gd")
	t.check(leave_net.contains("const RIDE_WAIT := 60.0"), "tests/prop_leave_net.gd keeps its 60 s ride wait")
	var empty: Variant = Contract.block(Contract.make())
	t.check(empty is Dictionary and empty["offer"] == null and Contract.dec(JSON.parse_string(JSON.stringify(Contract.enc(empty)))) == empty, "the block is there from the first tick, empty, and survives the wire")

# ---------------------------------------------------------------------------------------------
# The settings' proof (tests/prop_settings.gd test_terminal_settings calls it).

static func settings_proof(t: T) -> void:
	# terminal.ceiling: a hold that fits is offered under it; one that does not is not offered (the answer is never cut).
	for v: float in [20.0, 75.0, 150.0]:
		var s: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.ceiling": v, &"terminal.answer": 30.0}))[0]
		var o := offer_of(s)
		if o != null:
			t.check(absf(o.ceiling_at - o.opened - v) < 1e-6 and o.hold_until - o.opened <= v + 1e-9, "terminal.ceiling %.0f: the halt is never longer" % v)
		else:
			var probe: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.ceiling": 500.0, &"terminal.answer": 30.0}))[0]
			t.check(offer_of(probe) != null and offer_of(probe).hold_until - offer_of(probe).opened > v, "terminal.ceiling %.0f: not offered only because its hold would pass it" % v)
		t.check(v != 150.0 or o != null, "terminal.ceiling 150: offered")
		t.check(v != 20.0 or o == null, "terminal.ceiling 20 with 30 s to answer: not offered")
	var base: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.answer": 0.0, &"terminal.ceiling": 150.0}))[0]
	for v: float in [5.0, 12.0]:
		var s2: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.answer": v, &"terminal.ceiling": 150.0}))[0]
		var a := offer_of(s2)
		var b := offer_of(base)
		t.check(absf((a.hold_until - a.opened) - (b.hold_until - b.opened) - v) < 1e-6, "terminal.answer %.0f: the halt is that much longer" % v)
	for v: float in [3.0, 12.0]:
		var s3: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.settle": v}))[0]
		var r: Array = ride_for(s3, 150.0)
		var moved := -1.0
		for e: Dictionary in r[1]:
			if e["type"] == "terminalMoved":
				moved = float(e["t"])
		t.check(moved > 0.0 and absf((r[0] as Run.RunState).t - moved - v) < 0.11, "terminal.settle %.0f: the car arrives that long after the halt (%.2f)" % [v, (r[0] as Run.RunState).t - moved])
	# terminal.edge (with the test record of 400 judged): the pay of a ride's offer, clamped to 2..9.
	for v: float in [0.6, 0.9, 1.0]:
		var se: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.edge": v}))[0]
		var oe := offer_of(se)
		if t.check(oe != null, "terminal.edge %.1f: offered" % v):
			var made := roundi(RATE[oe.kind] * 400.0)
			t.eq(oe.pay, clampi(floori(v * 400.0 / made + 1e-9), 2, 9), "terminal.edge %.1f: %s pays floor(%.1f x 400 / %d)" % [v, oe.kind, v, made])
	# K3: terminal.pay.<kind>, terminal.record_min, terminal.pay_lo, terminal.pay_hi, through a ride's offer.
	var sp: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {}, true, 200, {}))[0]
	var op := offer_of(sp)
	if t.check(op != null, "a ride with no record offers"):
		var key := StringName("terminal.pay." + String(op.kind))
		var o4 := offer_of(PropDeal.ride(at_floor("k1-set", 1, 3, {key: 4.0}, true, 200, {}))[0])
		t.eq(o4.pay, 4, "%s 4: the starting pay" % key)
		var rec := {op.rec_key: [1, 20]}
		t.eq(offer_of(PropDeal.ride(at_floor("k1-set", 1, 3, {}, true, 200, rec))[0]).pay, 2, "20 judged, under terminal.record_min 30: the starting pay")
		t.eq(offer_of(PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.record_min": 20.0}, true, 200, rec))[0]).pay, 9, "terminal.record_min 20: from the record, 18 clamped to 9")
		t.eq(offer_of(PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.net_cap": 2.0, &"terminal.record_min": 20.0, &"terminal.pay_hi": 12.0}, true, 200, rec))[0]).pay, 12, "terminal.pay_hi 12")
		var rec2 := {op.rec_key: [19, 20]}
		t.eq(offer_of(PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.record_min": 20.0, &"terminal.pay_lo": 3.0}, true, 200, rec2))[0]).pay, 3, "terminal.pay_lo 3")
	# terminal.net_cap: what a positive net adds at the bank.
	for v: float in [0.0, 0.5, 1.0]:
		var sc := Run.with_tuning(Run.with_terminal(Run.with_deal(Run.create_run("k1-set-cap", PropDeal.ids_of(2), Places.FULL, true, true, true))), {&"terminal.net_cap": v})
		var tc := term(sc).copy()
		tc.net = 1000
		sc.terminal = tc
		Run._settle_day(sc, 1.0, 200, [], false)
		t.eq(int(sc.day_result.get("banked")), 200 + floori(200.0 * v + 1e-9), "terminal.net_cap %.1f: a net of 1000 adds %d to 200" % [v, floori(200.0 * v + 1e-9)])
	# terminal.net_cap: and the stakes an offer prints win at most that share of the tapes held (round two, MUST 2).
	for v: float in [0.3, 2.0]:
		var sn: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {&"terminal.net_cap": v}, true, 1000, rec_table({}, [&"home", &"second"])))[0]
		var on := offer_of(sn)
		if t.check(on != null, "terminal.net_cap %.1f: offered" % v):
			t.eq(on.stakes[2] * (on.pay - 1), mini(500, floori(1000.0 * v + 1e-9)) / (on.pay - 1) * (on.pay - 1), "terminal.net_cap %.1f: the largest stake printed wins at most %.1f of 1000" % [v, v])
	# terminal.share1 to 3: the stakes a ride's offer prints.
	for i in range(1, 4):
		var key := StringName("terminal.share%d" % i)
		for v: float in [5.0, 40.0]:
			var ss: Run.RunState = PropDeal.ride(at_floor("k1-set", 1, 3, {key: v, &"terminal.net_cap": 2.0}, true, 1000))[0]
			var os := offer_of(ss)
			t.check(os != null and os.stakes[i - 1] == int(10.0 * v), "%s %.0f: the stake is %d of 1000" % [key, v, int(10.0 * v)])
	# terminal.clock.<place>: ON THE CLOCK's printed time on that place, through the offer's words.
	for place in Contract.PLACES:
		var key := StringName("terminal.clock." + String(place))
		for v: float in [120.0, 600.0]:
			var tune := Run.with_tuning(PropDeal.at_floor("k1-set", 1, 1), {key: v}).tuning
			var oc := Contract.preview(tune, rec_table(), &"clock", place, 100, 3, 2)
			t.eq(oc.clock, int(v), "%s %.0f: ON THE CLOCK gives that long" % [key, v])
			t.check(" ".join(Contract.offer_lines(oc)).contains(Contract._secs(int(v))), "%s %.0f: and prints it" % [key, v])
