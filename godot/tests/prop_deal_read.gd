# PT4-LIFT, time to read the elevator deal's card (sim/deal.gd "Time to read it", the run's deal_read; net/host_rules.gd
# deal_read_, the last parameter). The owner's playtest: the card "doesn't have enough time to read and understand
# what's going on". What is checked:
#   1. Off (HostRules' default, and a run with the deal but not deal_read) nothing changes: the ride is deal.ride
#      long, a majority decides the moment it answers, and the car arrives SETTLED after.
#   2. The reading time is worked out from the words the card prints (sim/deal.gd card_lines, which client/deal_view.gd
#      draws): READ_LEAD plus the words at deal.read_wps; the ride is at least that and deal.answer more.
#   3. No majority decides before the reading time is over; once it is, the answers given decide on the next tick;
#      everyone in the car having answered decides at once.
#   4. Nobody answering (bots): the car arrives no sooner than the reading time and the time to answer.
#   5. Once decided, the car arrives deal.settle later; a double or nothing gets its own reading and answer time.
#   6. The card is laid out for a first-timer: what is offered, what it costs (the odds, before any answer), how to
#      answer; and its words never name a resident's rule.
#   7. The rooms pass deal_read_ last, and only with the deal.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Deal = preload("res://sim/deal.gd")
const Places = preload("res://sim/places.gd")
const Settings = preload("res://sim/settings.gd")
const HostRules = preload("res://net/host_rules.gd")
const PropDeal = preload("res://tests/prop_deal.gd")
const DealView = preload("res://client/deal_view.gd")

const DT := 0.05

## A run of `n` players on floor 1, everyone in the car, the deal on, and deal_read on unless `read` is false.
static func at_floor(seed: String, n: int, given: Dictionary = {}, read := true) -> Run.RunState:
	var s := PropDeal.at_floor(seed, 1, n, given)
	return Run.with_deal_read(s) if read else s

static func offer_of(s: Run.RunState) -> Deal.Offer:
	return PropDeal.offer_of(s)

## Steps `secs` of the ride, sending `answers` every tick (as net/host.gd does). Returns [state, events].
static func step_for(s0: Run.RunState, secs: float, answers: Dictionary) -> Array:
	var s := s0
	var events: Array[Dictionary] = []
	for _k in int(roundf(secs / DT)):
		if s.phase != &"riding":
			break
		s = Run.with_deal_answers(s, Run.deal_crew(s), answers, events)
		var r := Run.step_run(s, PropDeal.still(s), DT)
		events.append_array(r.events)
		s = r.state
	return [s, events]

static func names_of(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("P%d" % (i + 1))
	return out

# ---------------------------------------------------------------------------------------------
# 1. Off.

func test_off_changes_nothing(t: T) -> void:
	var rules := HostRules.new(true, 1, Places.FULL)
	t.check(not rules.deal_read, "HostRules leaves deal_read off by default")
	var by_name := PropDeal.rules_with_deal(1)
	t.check(by_name.deal and not by_name.deal_read, "the deal alone does not turn it on")
	var s := by_name.prepare(Run.create_run("pt4-off", PropDeal.ids_of(2), Places.FULL))
	t.check(s.deal != null and not s.deal_read, "a run prepared with the deal alone has no reading time")
	var r: Run.RunState = PropDeal.ride(at_floor("pt4-off", 4, PropDeal.only(&"squeak"), false))[0]
	var o := offer_of(r)
	t.eq(r.timer, Deal.RIDE, "off: the ride with a card is deal.ride long")
	t.eq(o.read_until, -1.0, "off: no reading time on the card")
	var Y := Deal.TAKE
	var ev: Array[Dictionary] = []
	var three := Run.with_deal_answers(r, Run.deal_crew(r), {"p0": PropDeal.answer(o.seq, Y), "p1": PropDeal.answer(o.seq, Y), "p2": PropDeal.answer(o.seq, Y)}, ev)
	t.eq(offer_of(three).state, &"taken", "off: three takes of four decide at once")
	var stepped: Run.RunState = step_for(r, 8.0, {})[0]
	var passed := Run.with_deal_answers(stepped, Run.deal_crew(stepped), {"p0": PropDeal.answer(o.seq, Deal.PASS), "p1": PropDeal.answer(o.seq, Deal.PASS)}, ev)
	t.check(absf(passed.timer - Deal.SETTLED) < 1e-6, "off: once passed the car arrives SETTLED later (%.2f)" % passed.timer)

# ---------------------------------------------------------------------------------------------
# 2. The reading time, from the words.

func test_the_reading_time_comes_from_the_words(t: T) -> void:
	for card in Deal.CARDS:
		for n: int in [1, 2, 4, 8]:
			var lines := Deal.card_lines(null, card, Deal.odds_of(null, card), names_of(n))
			var words := Deal.word_count(lines)
			var want := Deal.READ_LEAD + float(words) / Deal.READ_WPS
			t.check(absf(Deal.read_time(null, card, n) - want) < 1e-9, "%s, crew of %d: %d words read in %.1f s" % [card, n, words, want])
			t.check(words >= 50, "%s: the card prints enough to explain itself (%d words)" % [card, words])
	t.eq(Deal.word_count(PackedStringArray(["1 IN 2: HAZARD PAY.", "  Y  "])), 6, "words are what lies between spaces")
	# The ride: the reading time and the time to answer, never shorter than deal.ride.
	for card: StringName in [&"squeak", &"torch"]:
		var s: Run.RunState = PropDeal.ride(at_floor("pt4-words", 4, PropDeal.only(card)))[0]
		var o := offer_of(s)
		var read := Deal.read_time(s.tuning, card, 4)
		t.check(absf(o.read_until - (o.opened + read)) < 1e-9, "%s: the card is read until %.1f s after it opens" % [card, read])
		t.check(absf(s.timer - maxf(Deal.RIDE, read + Deal.ANSWER)) < 1e-9, "%s: the ride lasts %.1f s (reading %.1f + answering %.1f)" % [card, s.timer, read, Deal.ANSWER])
		t.check(s.timer > Deal.RIDE, "%s: longer than today's %.0f s ride" % [card, Deal.RIDE])
	# What the client draws is what the host times: the view's printed lines are card_lines with the crew's names.
	var v := DealView.new()
	var s4: Run.RunState = PropDeal.ride(at_floor("pt4-view", 3, PropDeal.only(&"torch")))[0]
	var names := {"p0": "Ann", "p1": "Bob", "p2": "Cy"}
	v.update(PropDeal._client_block(s4), "p0", Run.deal_crew(s4), names, null, s4.t, s4.depth, s4.day_index, true)
	var shown := v.lines()
	var want_lines := Deal.card_lines(null, &"torch", Deal.odds_of(null, &"torch"), ["ANN", "BOB", "CY"] as Array[String])
	t.eq(shown.slice(0, want_lines.size()), want_lines, "the view prints the words the host times")
	t.eq(Deal.word_count(want_lines), Deal.word_count(Deal.card_lines(null, &"torch", Deal.odds_of(null, &"torch"), names_of(3))), "one word a name, as the host counts")
	v.free()

# ---------------------------------------------------------------------------------------------
# 3. No majority before the reading time; everyone answering decides at once.

func test_no_majority_before_the_card_is_read(t: T) -> void:
	var Y := Deal.TAKE
	var N := Deal.PASS
	for card: StringName in [&"squeak", &"dark"]:
		var s: Run.RunState = PropDeal.ride(at_floor("pt4-wait-%s" % card, 4, PropDeal.only(card)))[0]
		var o := offer_of(s)
		var read := o.read_until - o.opened
		# Three of four take at once: not decided while the card is read.
		var ans := {"p0": PropDeal.answer(o.seq, Y), "p1": PropDeal.answer(o.seq, Y), "p2": PropDeal.answer(o.seq, Y)}
		var early: Array = step_for(s, read - 1.0, ans)
		var e0: Run.RunState = early[0]
		t.eq(offer_of(e0).state, &"open", "%s: three takes of four wait while the card is read (%.1f s)" % [card, read])
		t.eq(offer_of(e0).votes.size(), 3, "%s: their answers are kept" % card)
		t.check((early[1] as Array).filter(func(e: Dictionary) -> bool: return str(e["type"]) == "dealTaken").is_empty(), "%s: no dealTaken yet" % card)
		# Once it is read, the answers already given decide.
		var later: Array = step_for(e0, 1.5, ans)
		var l0: Run.RunState = later[0]
		t.eq(offer_of(l0).state, &"taken", "%s: taken once the reading time is over" % card)
		t.check(offer_of(l0).decided_at >= o.read_until - 1e-6, "%s: decided at %.2f, not before %.2f" % [card, offer_of(l0).decided_at, o.read_until])
		# A pass majority waits too.
		var p: Run.RunState = step_for(s, 2.0, {"p0": PropDeal.answer(o.seq, N), "p1": PropDeal.answer(o.seq, N)})[0]
		t.eq(offer_of(p).state, &"open", "%s: two passes of four wait too" % card)
	# Everyone in the car answers: decided at once (they have read it).
	var a: Run.RunState = PropDeal.ride(at_floor("pt4-all", 4, PropDeal.only(&"squeak")))[0]
	var ao := offer_of(a)
	var all := {"p0": PropDeal.answer(ao.seq, Deal.PASS), "p1": PropDeal.answer(ao.seq, Deal.PASS), "p2": PropDeal.answer(ao.seq, Deal.TAKE), "p3": PropDeal.answer(ao.seq, Deal.PASS)}
	var done := Run.with_deal_answers(a, Run.deal_crew(a), all, [] as Array[Dictionary])
	t.eq(offer_of(done).state, &"passed", "everyone answered at once: decided at once")
	var solo: Run.RunState = PropDeal.ride(at_floor("pt4-solo", 1, PropDeal.only(&"squeak")))[0]
	var so := offer_of(solo)
	t.eq(offer_of(Run.with_deal_answers(solo, Run.deal_crew(solo), {"p0": PropDeal.answer(so.seq, Deal.TAKE)}, [] as Array[Dictionary])).state, &"taken", "alone: your answer decides at once")
	# Changing one's mind while it is read still counts.
	var c: Run.RunState = step_for(a, 1.0, {"p0": PropDeal.answer(ao.seq, Deal.TAKE), "p1": PropDeal.answer(ao.seq, Deal.TAKE), "p2": PropDeal.answer(ao.seq, Deal.TAKE)})[0]
	c = step_for(c, 1.0, {"p0": PropDeal.answer(ao.seq, Deal.PASS), "p1": PropDeal.answer(ao.seq, Deal.PASS), "p2": PropDeal.answer(ao.seq, Deal.PASS)})[0]
	t.eq(offer_of(c).votes.get("p0"), Deal.PASS, "an answer changed while the card is read is the one kept")

# ---------------------------------------------------------------------------------------------
# 4. Nobody answering.

func test_the_car_waits_for_the_reading_and_the_answer(t: T) -> void:
	for n: int in [2, 4, 8]:
		var s: Run.RunState = PropDeal.ride(at_floor("pt4-bots-%d" % n, n, PropDeal.only(&"torch")))[0]
		var o := offer_of(s)
		var ev: Array[Dictionary] = []
		var arrived := PropDeal.to_arrival(s, {}, ev)
		var took := arrived.t - o.opened
		var need := Deal.read_time(s.tuning, &"torch", n) + Deal.ANSWER
		t.check(took >= need - DT - 1e-6, "crew of %d, nobody answers: the car arrives after %.2f s (reading and answering %.2f)" % [n, took, need])
		t.eq((arrived.deal as Deal.DealState).last.state, &"passed", "crew of %d: nobody answering is a pass" % n)

# ---------------------------------------------------------------------------------------------
# 5. The result stays; a double gets its own time.

func test_the_result_stays_and_a_double_gets_its_time(t: T) -> void:
	var s: Run.RunState = PropDeal.ride(at_floor("pt4-settle", 2, PropDeal.only(&"squeak")))[0]
	var o := offer_of(s)
	var both := {"p0": PropDeal.answer(o.seq, Deal.PASS), "p1": PropDeal.answer(o.seq, Deal.PASS)}
	var later: Run.RunState = step_for(s, 10.0, {})[0]
	var passed := Run.with_deal_answers(later, Run.deal_crew(later), both, [] as Array[Dictionary])
	t.check(absf(passed.timer - Deal.SETTLE) < 1e-6 and absf(offer_of(passed).closes - (passed.t + Deal.SETTLE)) < 1e-6, "decided 10 s in: the car arrives %.2f s later (deal.settle %.0f)" % [passed.timer, Deal.SETTLE])
	# A double or nothing: the carrier gets its reading time and the time to answer.
	var seeds := PropDeal.double_seeds()
	if not t.check(seeds.has("both"), "a seed with a double: %s" % str(seeds)):
		return
	var d: Run.RunState = PropDeal.ride(Run.with_deal_read(PropDeal.at_floor(seeds["both"], 1, 2, PropDeal.DOUBLE_DECK)))[0]
	var dofr := offer_of(d)
	d = step_for(d, (dofr.read_until - dofr.opened) + 4.0, {})[0]
	var take := {"p0": PropDeal.answer(dofr.seq, Deal.TAKE), "p1": PropDeal.answer(dofr.seq, Deal.TAKE)}
	var taken := Run.with_deal_answers(d, Run.deal_crew(d), take, [] as Array[Dictionary])
	var to := offer_of(taken)
	if not t.check(to.dbl_state == &"offered", "a boon offers the double (%s)" % to.dbl_state):
		return
	var need := Deal.double_read_time(taken.tuning, to.dbl_card) + Deal.ANSWER
	t.check(taken.timer >= need - 1e-6, "the double: %.2f s left for its %.2f s of reading and answering" % [taken.timer, need])
	t.check(absf(to.closes - (taken.t + taken.timer)) < 1e-6, "the card's seconds left show it")

# ---------------------------------------------------------------------------------------------
# 6. Laid out for a first-timer.

func test_the_card_says_what_it_costs_and_how_to_answer(t: T) -> void:
	for card in Deal.CARDS:
		var c: Dictionary = Deal.CARD[card]
		var l := Deal.card_lines(null, card, Deal.odds_of(null, card), names_of(4))
		var all := "\n".join(l)
		t.eq(l[1], str(c["name"]), "%s: its name" % card)
		t.check(l[2].contains("TAKE IT") and l[2].contains("WIN OR LOSE"), "%s: what a deal is, in words" % card)
		t.check(l[3].begins_with("IF IT WINS: ") and l[4].begins_with("IF IT LOSES: "), "%s: what each side does" % card)
		t.eq(l[5], Deal.who_line(c["who"]), "%s: who carries it" % card)
		t.check(l[7] == Deal.odds_line(card, Deal.odds_of(null, card)).to_upper() and l[7].contains(Deal.fraction(Deal.odds_of(null, card)).to_upper()), "%s: the odds, printed before anyone answers" % card)
		if c["who"] == Deal.WHO_VOTE:
			t.check(l[8].contains("1 P1") and l[8].contains("4 P4") and l[8].contains("PASS: N"), "%s: the crew's numbers and the pass key: %s" % [card, l[8]])
		else:
			t.eq(l[8], "TAKE IT: Y   PASS: N", "%s: the keys" % card)
		t.check(l[9].contains("MOST OF THE CREW") and l[9].contains("NO ANSWER IS A PASS"), "%s: how the crew decides" % card)
		for word: String in ["SEES YOU", "HEARS", "RULE", "MOVES WHEN", "LOOK AWAY"]:
			t.check(not all.contains(word), "%s: no resident's rule on the card (%s)" % [card, word])
	var dl := Deal.double_lines(&"dark", 3, true, "", 4)
	t.check(dl[0].begins_with("DOUBLE OR NOTHING") and dl[2].contains("FIRST WIN GOES") and dl[3] == Deal.odds_line(&"dark", 3).to_upper() and dl[4].contains("Y") and dl[4].contains("N"), "the double says what it costs and how to answer: %s" % str(dl))
	t.eq(Deal.double_lines(&"dark", 3, false, "Bob", 4)[4], "BOB MAY DRAW AGAIN", "the others see who may draw")

# ---------------------------------------------------------------------------------------------
# 7. The rooms.

func test_the_rooms_ask_for_it(t: T) -> void:
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if str(m["name"]) == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	# Counted from deal_read_ itself: later branches (T6C, OC1, RC1) add their flags after these.
	var at_dr := names.find("deal_read_")
	t.eq(str(names.slice(at_dr, at_dr + 6)), str(["deal_read_", "minder_instr_", "recreation_", "terminal_", "all_aboard_", "leaps_"]), "deal_read_ is followed by the Playroom instrument flag, then G1's recreation_, K1's terminal_, DOOR1's all_aboard_ and MOVE1's leaps_")
	var args: Array = [true, 1, Places.FULL]
	for k in range(3, names.size()):
		args.append(names[k] == "deal_read_")
	var alone: HostRules = Callable(HostRules, "new").callv(args)
	t.check(not alone.deal_read, "without the deal, deal_read_ asks for nothing")
	var both_args: Array = [true, 1, Places.FULL]
	for k in range(3, names.size()):
		both_args.append(names[k] == "deal_read_" or names[k] == "deal_")
	var both: HostRules = Callable(HostRules, "new").callv(both_args)
	var s := both.prepare(Run.create_run("pt4-rooms", PropDeal.ids_of(2), Places.FULL))
	t.check(both.deal_read and s.deal_read, "with the deal, prepare turns it on")
	t.check(HostRules.deal_read_by_arg(), "on unless the room is started with deal_read=0")
	var room := FileAccess.get_file_as_string("res://server/room.gd")
	var local := FileAccess.get_file_as_string("res://net/local_room.gd")
	t.check(room.contains("HostRules.deal_read_by_arg(),"), "server/room.gd passes it last")
	t.check(local.contains("HostRules.deal_read_by_arg(),"), "net/local_room.gd passes it last")

# ---------------------------------------------------------------------------------------------
# The settings' proof (tests/prop_settings.gd test_deal_read_settings calls it).

static func settings_proof(t: T) -> void:
	var tt := func(g: Dictionary) -> Settings.Values: return Settings.make(g)
	var slow := Deal.read_time(tt.call({&"deal.read_wps": 1.5}), &"squeak", 4)
	var fast := Deal.read_time(tt.call({&"deal.read_wps": 6.0}), &"squeak", 4)
	var words := Deal.word_count(Deal.card_lines(null, &"squeak", Deal.odds_of(null, &"squeak"), names_of(4)))
	t.check(absf(slow - (Deal.READ_LEAD + words / 1.5)) < 1e-9 and absf(fast - (Deal.READ_LEAD + words / 6.0)) < 1e-9, "deal.read_wps: %.1f s at 1.5 words a second, %.1f s at 6" % [slow, fast])
	var s: Run.RunState = PropDeal.ride(at_floor("pt4-set", 2, PropDeal.only(&"squeak", {&"deal.answer": 12.0})))[0]
	t.check(absf(s.timer - (Deal.read_time(s.tuning, &"squeak", 2) + 12.0)) < 1e-9, "deal.answer: the ride is the reading time and 12 s more (%.2f)" % s.timer)
	var r: Run.RunState = PropDeal.ride(at_floor("pt4-set", 2, PropDeal.only(&"squeak", {&"deal.settle": 15.0, &"deal.answer": 20.0})))[0]
	var o := offer_of(r)
	r = step_for(r, 20.0, {})[0]
	t.check(r.timer > 15.0, "deal.settle: the ride has more than 15 s left (%.2f)" % r.timer)
	var passed := Run.with_deal_answers(r, Run.deal_crew(r), {"p0": PropDeal.answer(o.seq, Deal.PASS), "p1": PropDeal.answer(o.seq, Deal.PASS)}, [] as Array[Dictionary])
	t.check(absf(passed.timer - 15.0) < 1e-6, "deal.settle: the car arrives %.2f s after the choice (want 15)" % passed.timer)
