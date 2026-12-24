# G4, THE WHEEL (sim/recreation/wheel.gd, client/recreation/wheel_view.gd; the Recreation Room's machine contract,
# section 11).
#   1. The plate is honest: each bet (cream, green, a number) is its own plate, enumerated exactly over the wheel and
#      played 100,000 times, also with 2 and 4 riders on one spin; the game's plate prints those same figures as a table
#      and returns inside its printed band; a plate one step off, or lying about the number by a fifth, goes red.
#   2. Several riders on one spin: one segment for all, each settled by what it backs, the warden's taking every stake.
#   3. The same seed and house secret give the same spins; another secret other spins; a client cannot choose, predict
#      or state a result (acts only, refused off the bay, a result field nowhere).
#   4. The allowance cap; lights out, the morning wake and leaving before the pull refund, after it pay at once.
#   5. The screen: the wheel rests under the pointer on the host's segment, read from its geometry, for every segment;
#      it turns only once the host decided, also with 200 ms of delay, and two screens are on one segment at one moment.
#   6. On screen: clear of the plate, inside the bay, the prompt and keys, the coins on the board, sounds in band.
#   7. Off: `wheel=0` leaves the bay as it was (OUT OF ORDER); with the room off nothing at all changes.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Prison = preload("res://sim/prison.gd")
const Shop = preload("res://sim/shop.gd")
const HostRules = preload("res://net/host_rules.gd")
const Recreation = preload("res://sim/recreation.gd")
const Ask = preload("res://sim/recreation/ask.gd")
const Wheel = preload("res://sim/recreation/wheel.gd")
const WheelView = preload("res://client/recreation/wheel_view.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const PrisonView = preload("res://client/prison_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const TestRec = preload("res://tests/test_recreation.gd")
const Net = preload("res://tests/test_recreation_net.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Transport = preload("res://net/transport.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const PixelFont = preload("res://client/pixel_font.gd")

const DT := 0.05
const BAYS := ["wheel", "coin", "tails_coin"]
const IDS4: Array[String] = ["p0", "p1", "p2", "p3"]
## The plate as it is printed: a table over the wheel's 24 segments.
const TABLE: Array[String] = ["THE WHEEL", "STAKE 5, 10 OR 20",
	"            IN 24  PAYS",
	"COLOUR         11     2", "NUMBER          1    22", "WARDEN          2     0", "", "RETURNS 92 IN 100"]
const CLEAR_X := Vector2(-1.45, -0.38)
const CLEAR_Y := 0.9
const CLEAR_Z := Vector2(-1.95, -1.15)

## A plate one step off: cream printed 12 in 24, what it loses to 10.
class StepLiar extends Wheel:
	func plate(c: Dictionary) -> Dictionary:
		var p := super.plate(c)
		for l: Dictionary in p["lines"]:
			match str(l["id"]):
				"colour": l["in"] = [12, 24]
				"lost": l["in"] = [10, 24]
		return p

## A number plate that lies about the number by a fifth (6 in 120, not 5), the rest one in 120 less.
class NumberLiar extends Wheel:
	func plate(c: Dictionary) -> Dictionary:
		var p := super.plate(c)
		for l: Dictionary in p["lines"]:
			match str(l["id"]):
				"number": l["in"] = [6, 120]
				"warden": l["in"] = [10, 120]
				"lost": l["in"] = [104, 120]
		return p

static func cfg() -> Dictionary:
	return Recreation.cfg(&"wheel")

## One bet's plate config. G4B: the volume checks run with no call (the call only waits; the draw never reads the
## clock), so 100,000 spins stay quick; test_each_bet_holds_its_plate_over_100000_spins also checks with the real call.
static func bet(back: String, real_call := false) -> Dictionary:
	var c := cfg().duplicate(true)
	c["back"] = back
	if not real_call:
		c["call"] = 0.0
	return c

static func home(seed: String, credits: Dictionary, ids: Array[String] = TestRec.IDS) -> Array:
	return TestRec.home(seed, credits, BAYS, ids)

static func credits(s: Run.RunState, id: String) -> int:
	return TestRec.credits(s, id)

static func bodies(ids: Array) -> Dictionary:
	var out := {}
	for id: String in ids:
		out[id] = TestRec.at_bay(0)
	return out

## Ticks with everyone at the wheel, `asks` this tick only; returns the step.
static func tick(rules: HostRules, s: Run.RunState, ids: Array, asks: Dictionary = {}) -> Run.RunStep:
	return TestRec.tick(rules, s, bodies(ids), asks)

## G4B: from the tick of a pull, the ticks of the call until the host draws (at most 10 s); returns the tick that
## decided. Nothing may be decided before the call's end.
static func through_call(rules: HostRules, r: Run.RunStep, ids: Array, asks: Dictionary = {}) -> Run.RunStep:
	var s := r.state
	for _k in 200:
		if not TestRec.of_type(r.events, "recDecided").is_empty():
			return r
		r = tick(rules, s, ids, asks)
		s = r.state
	return r

# ---------------------------------------------------------------------------------------------
# 1. The plate.

func test_each_bet_holds_its_plate_over_100000_spins(t: T) -> void:
	var m := Recreation.machine(&"wheel")
	t.check(m != null and m.machine_name() == &"wheel", "the wheel loads under its own name")
	t.check(m.seats(cfg()) >= 4, "any number of convicts ride one spin (seats %d)" % m.seats(cfg()))
	var n := 20000 if t.quick else 100000
	for back: String in ["cream", "green", "number"]:
		var c := bet(back)
		t.check(bool(Recreation.plate_sums(m.plate(c), c)["ok"]), "%s: its sums hold (%s)" % [back, Recreation.plate_sums(m.plate(c), c)["why"]])
		var exact := Recreation.check_exact(m, c)
		t.check(bool(exact["ok"]) and int(exact["total"]) == 24, "%s: the base enumerates all 24 segments at every stake and agrees (%s, %.3f)" % [back, exact["why"], exact["returns"]])
		for seats: int in [1, 2, 4]:
			var got := Recreation.check_plate(m, c, n if seats == 1 else n / 4, "wheel-%s-%d" % [back, seats], seats)
			t.check(bool(got["ok"]), "%s, %d riding: honest over %d spins (%s; returns %.2f, %s)" % [back, seats, n if seats == 1 else n / 4, got["why"], got["returns"], str(got["lines"])])
			if seats == 1:
				t.note("wheel %s over %d: returns %.2f in 100, %s" % [back, n, got["returns"], str(got["lines"])])
	# G4B: with the real 2 s call the same exact counts and an honest plate.
	for back: String in ["cream", "number"]:
		var rc := bet(back, true)
		var ex2 := Recreation.check_exact(m, rc)
		t.check(bool(ex2["ok"]) and int(ex2["total"]) == 24, "%s with the 2 s call: the same exact count (%s)" % [back, ex2["why"]])
		var got2 := Recreation.check_plate(m, rc, 2000, "wheel-call-%s" % back, 2)
		t.check(bool(got2["ok"]), "%s with the 2 s call, 2 riding: honest over 2000 spins (%s)" % [back, got2["why"]])
	# Every number, not only the checker's 7: one in 24 exactly.
	for k in range(1, Wheel.numbers(cfg()) + 1):
		var c := bet("number")
		c["back_number"] = k
		var ex := Recreation.check_exact(m, c)
		t.check(bool(ex["ok"]), "number %d: exactly 1 in 24 (%s)" % [k, ex["why"]])

func test_the_game_plate_prints_each_bets_figures(t: T) -> void:
	var m := Recreation.machine(&"wheel")
	var p := m.plate(cfg())
	t.eq(Recreation.plate_rows(p), TABLE, "the plate as printed")
	t.eq(Wheel.count_of(cfg(), "cream"), Wheel.count_of(cfg(), "green"), "cream and green are the same count, so one COLOUR row is true for both")
	var sub := {"colour": m.plate(bet("cream")), "number": m.plate(bet("number"))}
	for l: Dictionary in p["lines"]:
		if bool(l.get("rest", false)):
			t.eq(str(l["id"]), "lost", "the one line not printed is what a bet loses to")
			continue
		for b: String in sub:
			for sl: Dictionary in (sub[b] as Dictionary)["lines"]:
				if str(sl["id"]) == str(l["id"]):
					t.eq([sl["in"], sl["pays"]], [l["in"], l["pays"]], "%s on the plate is the %s bet's own checked figure" % [l["id"], b])
	for b: String in sub:
		t.eq(int((sub[b] as Dictionary)["returns"]), int(p["returns"]), "the %s bet returns what the plate prints" % b)
	t.check(int(p["returns"]) >= 90 and int(p["returns"]) <= 96, "the return is inside the band the base enforces (%d)" % int(p["returns"]))
	t.eq(int(cfg()["max_pay"]), 20 * 22, "a number at the top stake (20 x 22) is the most one spin pays")
	var words := 0
	for r: String in Recreation.plate_rows(p):
		words += r.split(" ", false).size()
	t.check(words <= 25, "the plate is short: %d words" % words)

func test_a_lying_plate_goes_red(t: T) -> void:
	var c := bet("cream")
	t.check(not bool(Recreation.check_exact(StepLiar.new(), c)["ok"]), "a colour printed one step off is refused by the exact count")
	var cn := bet("number")
	t.check(not bool(Recreation.check_exact(NumberLiar.new(), cn)["ok"]), "a number printed a fifth likelier is refused by the exact count")
	t.check(not bool(Recreation.check_plate(NumberLiar.new(), cn, 2000, "liar")["ok"]), "a number printed a fifth likelier is refused")
	t.check(not bool(Recreation.check_plate(Recreation.machine(&"wheel"), cfg(), 100, "game")["ok"]), "the game's plate of several bets is never taken as one bet's (its rest line has no chance)")

# ---------------------------------------------------------------------------------------------
# 2. Several riders on one spin.

func test_several_riders_settle_on_one_spin(t: T) -> void:
	var seen_warden := false
	var seen_number := false
	var round_n := 0
	var h := home("wheel-riders", {"p0": 100000, "p1": 100000, "p2": 100000, "p3": 100000}, IDS4)
	var rules: HostRules = h[0]
	var s: Run.RunState = Run.with_tuning(h[1], {&"rec.allowance_min": 100000.0})
	var backs := [Wheel.BACK_CREAM, Wheel.BACK_GREEN, 1 + 7, 1 + 22]
	var stakes := [5, 10, 20, 5]
	var bad := 0
	var made := 0
	while round_n < (40 if t.quick else 120) and not (seen_warden and seen_number and round_n >= 30):
		round_n += 1
		var before := {}
		for id: String in IDS4:
			before[id] = credits(s, id)
		# Everyone stakes, then changes what they back, then p2 pulls.
		var r := tick(rules, s, IDS4, {"p0": ["stake", stakes[0]], "p1": ["stake", stakes[1]], "p2": ["stake", stakes[2]], "p3": ["stake", stakes[3]]})
		r = tick(rules, r.state, IDS4, {"p1": ["act", backs[1]], "p2": ["act", backs[2]], "p3": ["act", backs[3]]})
		if not TestRec.of_type(r.events, "recDecided").is_empty():
			bad += 1
		r = tick(rules, r.state, IDS4, {"p2": ["act", Wheel.ACT_PULL]})
		var pull_t := r.state.t
		if not TestRec.of_type(r.events, "recDecided").is_empty():
			bad += 1
		r = through_call(rules, r, IDS4)
		if r.state.t < pull_t + Wheel.call_of(cfg()) - 1e-6:
			bad += 1
		var dec := TestRec.of_type(r.events, "recDecided")
		if dec.size() != 4:
			bad += 1
			break
		var seg := int(Recreation.block(r.state)["bays"][0][4][0])
		var settled := {}
		s = r.state
		for _k in 200:
			r = tick(rules, s, IDS4)
			s = r.state
			for e in TestRec.of_type(r.events, "recSettled"):
				settled[str(e["playerId"])] = e
			if settled.size() == 4:
				break
		var lay: Array = Wheel.layout(cfg())[seg]
		seen_warden = seen_warden or str(lay[0]) == "warden"
		for k in 4:
			var id: String = IDS4[k]
			var want := Wheel.result_for(cfg(), backs[k], seg, stakes[k])
			var e: Dictionary = settled.get(id, {})
			if e.is_empty() or str(e["line"]) != str(want[0]) or int(e["pay"]) != int(want[1]) or credits(s, id) != int(before[id]) - stakes[k] + int(want[1]):
				bad += 1
			if str(lay[0]) == "warden" and int(e.get("pay", -1)) != 0:
				bad += 1
			seen_number = seen_number or str(want[0]) == "number"
			made += int(want[1]) - stakes[k]
		# The stakes open again the tick after the last rider settles.
		s = tick(rules, s, IDS4).state
	t.eq(bad, 0, "in %d spins every rider settled by what it backs on the one segment drawn, the warden's taking all" % round_n)
	t.check(seen_warden, "the warden's segment came up and took every stake")
	t.note("riders: %d spins, the crew's net %d, a number paid: %s" % [round_n, made, str(seen_number)])

func test_a_pull_closes_the_stakes(t: T) -> void:
	var h := home("wheel-close", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var ids: Array = ["p0", "p1"]
	var r := tick(rules, h[1], ids, {"p0": ["stake", 10]})
	r = tick(rules, r.state, ids, {"p0": ["act", Wheel.ACT_PULL]})
	t.eq(TestRec.of_type(r.events, "recDecided").size(), 0, "G4B: the pull starts the call; nothing is drawn yet")
	t.eq(str(Recreation.block(r.state)["bays"][0][2]), "call", "the bay says the call is running")
	r = tick(rules, r.state, ids, {"p1": ["stake", 5]})
	var no0 := TestRec.of_type(r.events, "recRefused")
	t.check(no0.size() == 1 and str(no0[0]["why"]) == "closed", "a new stake in the call is refused: closed (%s)" % str(no0))
	r = through_call(rules, r, ids)
	t.eq(TestRec.of_type(r.events, "recDecided").size(), 1, "a lone rider may pull: drawn at the call's end")
	r = tick(rules, r.state, ids, {"p1": ["stake", 5]})
	var no := TestRec.of_type(r.events, "recRefused")
	t.check(no.size() == 1 and str(no[0]["why"]) == "closed", "a stake while the wheel turns is refused: closed (%s)" % str(no))
	t.eq(RecView.refused_line(no[0], {}, false, false), RecView.CLOSED_BAY, "and the line says wait for the next pull")
	t.eq(credits(r.state, "p1"), 300, "it costs nothing")
	var s := r.state
	for _k in 200:
		r = tick(rules, s, ids)
		s = r.state
		if Recreation._open_play_of(s.recreation, "p0").is_empty():
			break
	r = tick(rules, s, ids)
	r = tick(rules, r.state, ids, {"p1": ["stake", 5]})
	t.eq(TestRec.of_type(r.events, "recStaked").size(), 1, "once it lands the stakes open again")
	r = tick(rules, r.state, ids, {"p0": ["act", 63]})
	t.eq(str(TestRec.of_type(r.events, "recRefused")[0]["why"]) if not TestRec.of_type(r.events, "recRefused").is_empty() else "", "nothing", "an act with no stake of your own does nothing")
	var row := Recreation._open_play_of(r.state.recreation, "p1")
	r = tick(rules, r.state, ids, {"p1": ["act", 63]})
	t.eq(row["n"], Recreation._open_play_of(r.state.recreation, "p1")["n"], "an act code the wheel does not know changes nothing")

## G4B: the first pull starts a call; in it every rider may still change what it backs, and the host draws only at its
## end, so a friend half-way to a number is never frozen on one they did not pick.
func test_a_choice_changed_in_the_call_is_the_one_that_rides(t: T) -> void:
	var call := Wheel.call_of(cfg())
	t.check(absf(call - 2.0) < 1e-6 and absf(float(cfg()["call"]) - 2.0) < 1e-6, "the call is 2 s, a data value beside the wheel's spin (%.2f)" % call)
	var seen_rides := 0
	for round_n in 6:
		var h := home("wheel-call-%d" % round_n, {"p0": 300, "p1": 300, "p2": 300, "p3": 300}, IDS4)
		var rules: HostRules = h[0]
		var r := tick(rules, h[1], IDS4, {"p0": ["stake", 10], "p1": ["stake", 5]})
		r = tick(rules, r.state, IDS4, {"p0": ["act", Wheel.ACT_PULL]})
		var pull_t := r.state.t
		var early := TestRec.of_type(r.events, "recDecided").size()
		var refused := ""
		var want_back := 1 + 3 + 3 * round_n
		var k := 0
		# p1 steps through the call; p0 pulls again (it hastens nothing); a watcher tries to stake.
		while r.state.t < pull_t + call - 0.1 - 1e-6:
			k += 1
			var asks := {}
			if k == 5:
				asks = {"p1": ["act", Wheel.BACK_GREEN], "p0": ["act", Wheel.ACT_PULL]}
			elif k == 10:
				asks = {"p2": ["stake", 5]}
			r = tick(rules, r.state, IDS4, asks)
			early += TestRec.of_type(r.events, "recDecided").size()
			for e in TestRec.of_type(r.events, "recRefused"):
				refused = str(e["why"])
		# The last change in the call's final tenth of a second.
		r = tick(rules, r.state, IDS4, {"p1": ["act", want_back]})
		early += TestRec.of_type(r.events, "recDecided").size()
		if early > 0:
			t.check(false, "round %d: something was drawn in the call" % round_n)
			return
		r = through_call(rules, r, IDS4)
		t.check(r.state.t >= pull_t + call - 1e-6, "round %d: the host drew at the call's end, not before (%.2f s after the pull)" % [round_n, r.state.t - pull_t])
		t.eq(refused, "closed", "round %d: a watcher's stake in the call is refused" % round_n)
		var seg := int(Recreation.block(r.state)["bays"][0][4][0])
		var p1 := Recreation._open_play_of(r.state.recreation, "p1")
		t.eq(int(p1["n"][Wheel.N_BACK]), want_back, "round %d: p1's last change rides (number %d)" % [round_n, want_back - 1])
		var want := Wheel.result_for(cfg(), want_back, seg, 5)
		t.eq([str(p1["line"]), int(p1["pay"])], [str(want[0]), int(want[1])], "round %d: and is decided on it (segment %d)" % [round_n, seg])
		seen_rides += 1
	t.eq(seen_rides, 6, "six calls, each change made in it rode")

# ---------------------------------------------------------------------------------------------
# 3. Seeds, secrets and the client's hands.

static func _spins(seed: String, secret: String, n: int) -> Array:
	var h := home(seed, {"p0": 100000, "p1": 100000})
	var rules: HostRules = h[0]
	rules.rec_secret = secret
	var s: Run.RunState = Run.with_tuning(h[1], {&"rec.allowance_min": 100000.0})
	(s.recreation as Recreation.RecState).secret = secret
	var ids: Array = ["p0", "p1"]
	for _k in n:
		var r := tick(rules, s, ids, {"p0": ["stake", 5], "p1": ["stake", 10]})
		r = tick(rules, r.state, ids, {"p1": ["act", Wheel.BACK_GREEN]})
		r = tick(rules, r.state, ids, {"p0": ["act", Wheel.ACT_PULL]})
		s = r.state
		for _w in 200:
			r = tick(rules, s, ids)
			s = r.state
			if Recreation._open_play_of(s.recreation, "p0").is_empty() and Recreation._open_play_of(s.recreation, "p1").is_empty():
				break
		s = tick(rules, s, ids).state
	var out: Array = []
	for l: Dictionary in (s.recreation as Recreation.RecState).ledger:
		out.append([str(l["player"]), int(l["stake"]), int(l["pay"]), str(l["line"])])
	return out

func test_the_same_seed_gives_the_same_spins(t: T) -> void:
	var n := 12 if t.quick else 40
	var a := _spins("wheel-same", TestRec.SECRET, n)
	t.eq(a.size(), 2 * n, "%d spins, two riders each" % n)
	t.eq(a, _spins("wheel-same", TestRec.SECRET, n), "the same seed and secret: the same ledger")
	t.check(a != _spins("wheel-same", "another-house-secret", n), "another house secret: other spins (no client holds it)")

func test_a_client_cannot_state_or_choose_a_result(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://sim/recreation/wheel.gd")
	t.check(src.length() > 1000, "the rules' source is readable")
	var re := RegEx.create_from_string("\\.(fixed|missing|space)\\b|\\[\"(player|seed|number)\"\\]|\\.get\\(\"(player|seed|number)\"")
	t.eq(re.search_all(src).size(), 0, "the wheel never reads ask.fixed, ask.missing, ask.space or its play's player, seed or number")
	t.check(not src.contains("randi") and not src.contains("randf") and not src.contains("RandomNumberGenerator") and not src.contains("Ask.draw") and not src.contains("HashingContext"), "no randomness of its own: one shared draw from the base")
	# A hand-made win: the only things a client sends are a stake and an act code; neither carries a result.
	var h := home("wheel-hand", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var ids: Array = ["p0", "p1"]
	var r := tick(rules, h[1], ids, {"p0": ["stake", 10]})
	var s := r.state
	for code: int in [Wheel.ACT_PULL - 1, 63, -1, 64]:
		r = tick(rules, s, ids, {"p0": ["act", code]})
		t.eq(TestRec.of_type(r.events, "recDecided").size(), 0, "act %d is not a pull and decides nothing" % code)
	# Pulling from off the rail is refused; the stake rides on.
	r = TestRec.tick(rules, s, {"p0": TestRec.at_door(), "p1": TestRec.at_bay(0)}, {"p0": ["act", Wheel.ACT_PULL]})
	var no := TestRec.of_type(r.events, "recRefused")
	t.check(no.size() == 1 and str(no[0]["why"]) == "bay" and TestRec.of_type(r.events, "recDecided").is_empty(), "a pull from the door is refused: stand at the bay (%s)" % str(no))
	# Backing after the draw changes nothing: the result was fixed at the draw.
	r = through_call(rules, tick(rules, s, ids, {"p0": ["act", Wheel.ACT_PULL]}), ids)
	var seg := int(Recreation.block(r.state)["bays"][0][4][0])
	var line := str(Recreation._open_play_of(r.state.recreation, "p0")["line"])
	r = tick(rules, r.state, ids, {"p0": ["act", Wheel.BACK_GREEN]})
	t.eq(str(Recreation._open_play_of(r.state.recreation, "p0")["line"]), line, "backing green after the draw changes nothing (segment %d)" % seg)

# ---------------------------------------------------------------------------------------------
# 4. The allowance; lights out, the wake and leaving.

func test_the_allowance_cap_holds_here(t: T) -> void:
	var h := home("wheel-cap", {"p0": 1000, "p1": 1000})
	var rules: HostRules = h[0]
	var ids: Array = ["p0", "p1"]
	var s: Run.RunState = h[1]
	var staked := 0
	var spent := 0
	for _k in 5:
		var r := tick(rules, s, ids, {"p0": ["stake", 20]})
		staked += 20 * TestRec.of_type(r.events, "recStaked").size()
		spent += TestRec.of_type(r.events, "recRefused").filter(func(e: Dictionary) -> bool: return str(e["why"]) == "spent").size()
		r = tick(rules, r.state, ids, {"p0": ["act", Wheel.ACT_PULL]})
		s = r.state
		for _w in 200:
			r = tick(rules, s, ids)
			s = r.state
			if Recreation._open_play_of(s.recreation, "p0").is_empty():
				break
		s = tick(rules, s, ids).state
	t.eq(staked, 40, "two stakes of 20 take the whole allowance of 40")
	t.eq(spent, 3, "the other three are refused: ALLOWANCE SPENT")
	t.check(credits(s, "p0") >= 960, "never more than the allowance lost (%d)" % credits(s, "p0"))

static func _without(s0: Run.RunState, id: String) -> Run.RunState:
	var s := s0.copy()
	var players: Array[Run.RunPlayer] = []
	for pl in s.players:
		if pl.id != id:
			players.append(pl)
	s.players = players
	return s

func test_closed_early_pays_or_refunds_as_staying_would(t: T) -> void:
	var h := home("wheel-dark", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var ids: Array = ["p0", "p1"]
	var r := tick(rules, h[1], ids, {"p0": ["stake", 20], "p1": ["stake", 10]})
	var before_pull := r.state
	# Before the pull nothing is drawn: lights out, the wake and leaving all give the stake back.
	var dark := before_pull.copy()
	dark.lights_out_t = dark.t
	var rd := tick(rules, dark, ids)
	var sd := TestRec.of_type(rd.events, "recSettled")
	t.check(sd.size() == 2 and sd.all(func(e: Dictionary) -> bool: return str(e["how"]) == "refund"), "lights out before the pull refunds both stakes (%s)" % str(sd))
	t.eq([credits(rd.state, "p0"), credits(rd.state, "p1")], [300, 300], "no credit made or lost")
	var gone := _without(before_pull, "p1")
	var rl := TestRec.tick(rules, gone, {"p0": TestRec.at_bay(0)})
	var sl := TestRec.of_type(rl.events, "recSettled")
	t.check(sl.size() == 1 and str(sl[0]["playerId"]) == "p1" and str(sl[0]["how"]) == "refund" and str(sl[0]["closed"]) == "left", "a rider who leaves before the pull gets the stake back (%s)" % str(sl))
	t.eq(credits(rl.state, "p1"), 300, "leaving costs nothing")
	t.check(not Recreation._open_play_of(rl.state.recreation, "p0").is_empty(), "the others' stakes still ride")
	# G4B: in the call nothing is drawn yet: lights out refunds both.
	r = tick(rules, before_pull, ids, {"p0": ["act", Wheel.ACT_PULL]})
	var in_call := r.state.copy()
	in_call.lights_out_t = in_call.t
	var rc := tick(rules, in_call, ids)
	var sc := TestRec.of_type(rc.events, "recSettled")
	t.check(sc.size() == 2 and sc.all(func(e: Dictionary) -> bool: return str(e["how"]) == "refund"), "lights out in the call refunds both stakes (%s)" % str(sc))
	# After the draw: decided, paid at once what staying pays.
	r = through_call(rules, r, ids)
	var s0 := r.state
	var stay := {}
	var s := s0
	for _k in 200:
		var rr := tick(rules, s, ids)
		s = rr.state
		for e in TestRec.of_type(rr.events, "recSettled"):
			stay[str(e["playerId"])] = e
		if stay.size() == 2:
			break
	t.check(stay.size() == 2 and str(stay["p0"]["how"]) == "paid" and str(stay["p0"]["closed"]) == "", "staying: paid at the reveal")
	var d2 := s0.copy()
	d2.lights_out_t = d2.t
	var r2 := tick(rules, d2, ids)
	for e in TestRec.of_type(r2.events, "recSettled"):
		var id := str(e["playerId"])
		t.check(str(e["how"]) == "paid" and int(e["pay"]) == int(stay[id]["pay"]) and str(e["closed"]) == "lights_out", "lights out mid-spin pays %s what staying pays (%s)" % [id, str(e)])
		t.eq(credits(r2.state, id), credits(s, id), "lights out: %s's credits as if they stayed" % id)
	t.eq(TestRec.of_type(r2.events, "recSettled").size(), 2, "both riders settled at lights out")
	var wake: Run.RunState = s0.copy()
	wake.shop = true
	var sh := Shop.ShopState.new() if wake.shop_state == null else (wake.shop_state as Shop.ShopState).copy()
	sh.wake_until = wake.t + 10.0
	wake.shop_state = sh
	var ins: Array[Run.PlayerInput] = []
	for pl in wake.players:
		ins.append(Run.PlayerInput.make(pl.id, TestRec.at_bay(0), 1.65, 0.0, 0.0, 90.0, 70.0))
	var ev: Array[Dictionary] = []
	Recreation.step(wake, ins, DT, ev)
	var sw := TestRec.of_type(ev, "recSettled")
	t.check(sw.size() == 2 and sw.all(func(e: Dictionary) -> bool: return str(e["how"]) == "paid" and int(e["pay"]) == int(stay[str(e["playerId"])]["pay"]) and str(e["closed"]) == "wake"), "the morning wake mid-spin pays what staying pays (%s)" % str(sw))
	var g2 := _without(s0, "p0")
	var rg := TestRec.tick(rules, g2, {"p1": TestRec.at_bay(0)})
	var sg := TestRec.of_type(rg.events, "recSettled")
	t.check(sg.size() == 1 and str(sg[0]["how"]) == "paid" and int(sg[0]["pay"]) == int(stay["p0"]["pay"]) and str(sg[0]["closed"]) == "left", "the puller leaving mid-spin is paid what staying pays (%s)" % str(sg))
	t.eq(credits(rg.state, "p0"), credits(s, "p0"), "leaving: no credit made or lost")

# ---------------------------------------------------------------------------------------------
# 5. The screen lands on the host's segment.

static func _view() -> WheelView:
	var v := WheelView.new()
	v.bay = 0
	v.machine_name = &"wheel"
	var plate := Recreation.plate_of(&"wheel")
	v.build([0, "wheel", "idle", 0.0, []], {"plate": plate, "lines": Recreation.plate_lines(plate), "cfg": cfg()})
	return v

static func _row(id: int, player: String, stake: int, back: int, line: String, pay: int, reveal: float) -> Array:
	return [id, player, 0, "wheel", stake, "open", 0.0, [back, 1 if line != "" else 0], line, pay, reveal]

func test_the_wheel_rests_on_every_segment_drawn(t: T) -> void:
	var v := _view()
	var bad := 0
	var snap := 0
	for prev in 24:
		for seg in 24:
			var res := Wheel.result_for(cfg(), 0, seg, 5)
			var id := prev * 24 + seg + 1
			# Resting on `prev`, then the pull: at its start the wheel stands where it rested (no snap, with or without
			# the blend), and at the reveal it rests under the pointer on the drawn segment, lit.
			v.frame([0, "wheel", "idle", 0.0, [prev, 0, 6000]], [], 1.0, 0.016)
			if v.under_pointer() != prev or not v.at_rest():
				bad += 1
			var row := _row(id, "p0", 5, 0, str(res[0]), int(res[1]), 16.0)
			v.frame([0, "wheel", "spin", 0.0, [seg, prev, 6000]], [row], 10.0 + 1e-4, 0.016)
			if absf(wrapf(v.wheel.rotation.z - v.angle_of(prev), -PI, PI)) > 1e-3:
				snap += 1
			if absf(wrapf(v.angle_of(seg) - WheelView.remaining(6.0, v.turn_of(prev, seg), 6.0) - v.angle_of(prev), -PI, PI)) > 1e-4:
				snap += 1
			v.frame([0, "wheel", "spin", 0.0, [seg, prev, 6000]], [row], 16.01, 0.016)
			if v.under_pointer() != seg or not v.at_rest() or v.lit != seg:
				bad += 1
	t.eq(bad, 0, "from every resting segment to every drawn one, the wheel rests under the pointer on the drawn segment, lit")
	t.eq(snap, 0, "and starts every turn exactly where it stood")
	# A wheel that turned at least three times, clockwise, slowing to the end.
	var spd: Array[float] = []
	var last := 0.0
	v.frame([0, "wheel", "idle", 0.0, [9, 0, 6000]], [], 99.0, 0.016)
	for k in 7:
		v.frame([0, "wheel", "spin", 0.0, [5, 9, 6000]], [_row(9999, "p0", 5, 0, "lost", 0, 106.0)], 100.0 + float(k), 0.016)
		if k > 0:
			spd.append(v.wheel.rotation.z - last)
		last = v.wheel.rotation.z
	t.check(spd.all(func(x: float) -> bool: return x >= 0.0), "it turns one way only, clockwise as the player sees it (%s)" % str(spd))
	var sum := 0.0
	for x in spd:
		sum += x
	t.check(sum >= 3.0 * TAU, "at least three whole turns in six seconds (%.1f rad)" % sum)
	t.check(spd[0] > spd[5] * 4.0, "slowing to the end (%s)" % str(spd))
	var late := _view()
	late.build([0, "wheel", "idle", 0.0, [17, 3, 6000]], {"plate": Recreation.plate_of(&"wheel"), "lines": [], "cfg": cfg()})
	late.frame([0, "wheel", "idle", 0.0, [17, 3, 6000]], [], 500.0, 0.016)
	t.eq(late.under_pointer(), 17, "a screen that joins later shows the wheel where it stopped")
	v.free()
	late.free()

func test_the_screen_turns_only_after_the_host_decided_with_delay(t: T) -> void:
	var h := home("wheel-delay", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var ids: Array = ["p0", "p1"]
	var r := tick(rules, h[1], ids, {"p0": ["stake", 10], "p1": ["stake", 5]})
	var snaps: Array = [[r.state.t, Recreation.block(r.state)]]
	r = tick(rules, r.state, ids, {"p1": ["act", Wheel.BACK_GREEN]})
	snaps.append([r.state.t, Recreation.block(r.state)])
	r = tick(rules, r.state, ids, {"p1": ["act", Wheel.ACT_PULL]})
	var pull_t := r.state.t
	snaps.append([r.state.t, Recreation.block(r.state)])
	# G4B: the call runs before the draw; every block of it is a snapshot a screen may get.
	while TestRec.of_type(r.events, "recDecided").is_empty() and r.state.t < pull_t + 10.0:
		r = tick(rules, r.state, ids)
		snaps.append([r.state.t, Recreation.block(r.state)])
	var decided_t := r.state.t
	t.check(decided_t >= pull_t + Wheel.call_of(cfg()) - 1e-6, "the host drew at the call's end (%.2f s after the pull)" % (decided_t - pull_t))
	var s := r.state
	for _k in 140:
		r = tick(rules, s, ids)
		s = r.state
		snaps.append([s.t, Recreation.block(s)])
	var seg := int(Recreation.block(s)["bays"][0][4][0])
	var reveal := decided_t + 6.0
	var at := {}
	for d: float in [0.0, 0.2]:
		for screen in 2:
			var v := _view()
			var early := 0
			var wrong := 0
			var spun := false
			var ht := pull_t - 0.5
			var pos: Array = []
			while ht < reveal + 1.0:
				var b: Variant = null
				for sn: Array in snaps:
					if float(sn[0]) <= ht - d + 1e-9:
						b = sn[1]
				var plays: Array = RecView.plays_at(b, 0) if b is Dictionary else []
				var bay_row: Array = b["bays"][0] if b is Dictionary else [0, "wheel", "idle", 0.0, []]
				v.frame(bay_row, plays, ht, 1.0 / 60.0)
				spun = spun or v.turning
				if ht < decided_t + d - 1e-6 and (v.turning or v.under_pointer() != 0):
					early += 1
				if not v.turning and ht > decided_t + d + 1e-6 and v.under_pointer() != seg:
					wrong += 1
				pos.append(snappedf(v.wheel.rotation.z, 1e-4))
				ht += 1.0 / 60.0
			t.eq(early, 0, "%d ms, screen %d: nothing turns or looks decided before the host decided it" % [roundi(d * 1000.0), screen])
			t.eq(wrong, 0, "%d ms, screen %d: at rest after the pull it is only ever on the drawn segment %d" % [roundi(d * 1000.0), screen, seg])
			t.check(spun, "%d ms, screen %d: it turns" % [roundi(d * 1000.0), screen])
			at["%d:%d" % [roundi(d * 1000.0), screen]] = pos
			v.free()
	t.eq(at["0:0"], at["0:1"], "two screens with the same news are at one angle at every moment")
	t.eq(at["200:0"], at["200:1"], "two screens 200 ms behind are at one angle at every moment")
	var tail0: Array = (at["0:0"] as Array).slice(-60)
	var tail2: Array = (at["200:0"] as Array).slice(-60)
	t.eq(tail0, tail2, "and in the last second before the reveal and after it, the late screen is where the prompt one is")

func test_two_clients_over_the_network_see_one_spin(t: T) -> void:
	# The real host and two real clients with 200 ms each way (as test_recreation_net), the wheel in every bay.
	var saved := Session.deck
	Session.deck = Places.FULL
	var h := TestRec.home("wheel-net", {"p0": 300, "p1": 300}, ["wheel", "coin", "coin"])
	var rules: HostRules = h[0]
	var net := Transport.MemoryNetwork.new("wheel-net:net")
	var host := Host.new(net.connect_peer("host"), "wheel-net", TestRec.IDS, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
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
	var g := 0.0
	var next_frame := 0.0
	var step_no := {"p0": 0, "p1": 0}
	# G4B: p0 changes to number 5 in the call p1's pull started (sent at 3.6 s, on the host about 3.8 s, the call ending
	# about 4.2 s): what p0 changed to is what rides.
	var plan := {"p0": [["stake", 10], ["act", Wheel.BACK_GREEN], ["act", 1 + 5, 3.6]], "p1": [["stake", 5], ["act", 1 + 13], ["act", Wheel.ACT_PULL]]}
	var settled := {}
	var rode := {}
	var decided_t := -1.0
	var first_seen := {}
	var seen_events := 0
	var views := {"p0": _view(), "p1": _view()}
	var angle_gap := 0.0
	var bodies := {"p0": TestRec.at_bay(0), "p1": TestRec.at_bay(0)}
	while g < 13.0:
		g += 0.025
		net.now = g
		host.update(g)
		while seen_events < host.event_log.size():
			var le: Host.LoggedEvent = host.event_log[seen_events]
			seen_events += 1
			if str(le.e.get("type")) == "recDecided" and decided_t < 0.0:
				decided_t = float(le.e["t"])
			if str(le.e.get("type")) == "recSettled":
				settled[str(le.e["playerId"])] = le.e
			if str(le.e.get("type")) == "recDecided":
				for p: Array in Recreation.block(host.state)["plays"]:
					if int(p[0]) == int(le.e["play"]):
						rode[str(p[1])] = int(p[7][Wheel.N_BACK])
		var ang := {}
		for id: String in TestRec.IDS:
			var c: Client = clients[id]
			c.receive(g)
			var rb: Variant = c.rec()
			if rb is Dictionary and c.latest != null:
				for p: Array in rb["plays"]:
					if str(p[8]) != "" and not first_seen.has(id):
						first_seen[id] = float(c.latest["ht"])
				(views[id] as WheelView).frame(rb["bays"][0], RecView.plays_at(rb, 0), g - 0.2, 0.025)
				ang[id] = (views[id] as WheelView).wheel.rotation.z
		if ang.size() == 2:
			angle_gap = maxf(angle_gap, absf(float(ang["p0"]) - float(ang["p1"])))
		if g >= next_frame:
			next_frame += 0.05
			for id: String in TestRec.IDS:
				var c: Client = clients[id]
				var lf := Client.LocalFrame.new()
				lf.body = bodies[id]
				var k: int = step_no[id]
				var at := 1.0 + 0.4 * float(k) + (0.2 if id == "p1" else 0.0)
				if k < (plan[id] as Array).size() and (plan[id][k] as Array).size() > 2:
					at = float(plan[id][k][2])
				if g > at and k < (plan[id] as Array).size() and c.rec() is Dictionary:
					lf.inv_op = str(plan[id][k][0])
					lf.inv_arg = int(plan[id][k][1])
					step_no[id] = k + 1
				var f := c.frame(g, lf)
				if f.placed != null:
					bodies[id] = f.placed
	Session.deck = saved
	var want: Variant = Recreation.block(host.state)
	t.check(decided_t > 0.0, "the pull was taken and decided on the host at %.2f" % decided_t)
	t.eq(Net.ledger_of(want).size(), 2, "both riders settled into the ledger (%s)" % str(Net.ledger_of(want)))
	for id: String in TestRec.IDS:
		t.eq(Net.ledger_of((clients[id] as Client).rec()), Net.ledger_of(want), "%s's screen has the host's ledger" % id)
		t.check(first_seen.has(id) and float(first_seen[id]) >= decided_t - 1e-6, "%s first sees a result in a snapshot at or after the host decided it (%s)" % [id, str(first_seen.get(id))])
	t.check(angle_gap < 1e-4, "the two screens' wheels were at one angle at every moment (largest gap %.5f rad)" % angle_gap)
	var seg := int(want["bays"][0][4][0])
	var p0_want := Wheel.result_for(cfg(), 1 + 5, seg, 10)
	t.check(settled.has("p0") and str(settled["p0"]["line"]) == str(p0_want[0]) and int(settled["p0"]["pay"]) == int(p0_want[1]), "200 ms each way: the number p0 changed to in the call is what rode (segment %d, %s, %s)" % [seg, str(p0_want), str(settled.get("p0"))])
	t.eq(rode.get("p0", -1), 1 + 5, "and the host decided p0's stake on number 5, not the green it backed before")
	t.check(decided_t > 3.9, "the host drew only at the call's end, after p0's change arrived (%.2f)" % decided_t)
	for v: WheelView in views.values():
		v.free()

# ---------------------------------------------------------------------------------------------
# 6. On screen.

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

func test_the_wheel_keeps_clear_of_the_plate_and_inside_its_bay(t: T) -> void:
	var v := _view()
	var outside := 0
	var out_names: Array[String] = []
	var on_plate := 0
	for mi in _meshes(v, [] as Array[MeshInstance3D]):
		# By its corners, not by the box round its turned box: the face stands at an angle in the bay.
		var xf := _in_frame(mi, v)
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for p: Vector3 in mi.mesh.get_faces():
			lo = lo.min(xf * p)
			hi = hi.max(xf * p)
		if lo.x < -Prison.REC_BAY_W_M * 0.5 - 1e-3 or hi.x > Prison.REC_BAY_W_M * 0.5 + 1e-3 or hi.z > 1e-3 or lo.z < -Prison.REC_BAY_D_M - 1e-3 or hi.y > 2.6 or lo.y < -1e-3:
			outside += 1
			out_names.append("%s %s to %s" % [mi.name, str(lo), str(hi)])
		if hi.x > CLEAR_X.x and lo.x < CLEAR_X.y and hi.z > CLEAR_Z.x and lo.z < CLEAR_Z.y and hi.y > CLEAR_Y:
			on_plate += 1
	t.eq(outside, 0, "every part inside the bay's box (%s)" % str(out_names))
	t.eq(on_plate, 0, "nothing in the plate's keep-clear box")
	t.eq(v.find_children("*", "Label3D", true, false).size(), 0, "no floating text: numbers are painted on")
	t.eq(v.find_children("*", "OmniLight3D", true, false).size() + v.find_children("*", "SpotLight3D", true, false).size(), 0, "no light of its own")
	v.free()

## ROUGH1: from the room's door the wheel was a dartboard seen side-on. Its face turns towards the door and the room's
## middle, and still faces the staking spot at the rail.
func test_the_wheel_faces_the_door_and_the_rail(t: T) -> void:
	var v := _view()
	var z_back := float(Prison.REC_ROOM.position.y + Prison.REC_ROOM.size.y) * 2.0 - 0.07
	var bx: float = Prison.REC_BAY_X_M[2]
	var door := Vector3((Prison.REC_DOOR_X + 0.5) * 2.0 - bx, 1.6, float(Prison.REC_ROOM.position.y) * 2.0 + 0.9 - z_back)
	var middle := Vector3((Prison.REC_ROOM.position.x + Prison.REC_ROOM.size.x * 0.5) * 2.0 - bx, 1.6, (Prison.REC_ROOM.position.y + Prison.REC_ROOM.size.y * 0.5) * 2.0 - z_back)
	var rail := Vector3(0.0, 1.6, 23.25 - z_back)
	var centre := _in_frame(v.wheel, v).origin
	# The wheel's painted side is seen from its -Z.
	var normal := (_in_frame(v.wheel, v).basis * Vector3(0, 0, -1)).normalized()
	for spot: Array in [["the door", door, 30.0], ["the room's middle", middle, 30.0], ["the rail's staking spot", rail, 25.0]]:
		var to := (spot[1] as Vector3) - centre
		to.y = 0.0
		var off := rad_to_deg(normal.angle_to(to.normalized()))
		t.check(off <= float(spot[2]), "the wheel's face is within %d degrees of %s (%.1f)" % [int(spot[2]), spot[0], off])
	t.check(absf(normal.y) < 0.01, "and it hangs upright")
	v.free()

func test_the_prompt_the_keys_and_the_coins(t: T) -> void:
	var v := _view()
	var mine := [_row(1, "p0", 10, Wheel.BACK_CREAM, "", 0, -1.0)]
	t.eq(v.prompt("p0", mine), "ON CREAM    F  PULL    E  CHANGE (HOLD)", "riding: what it backs, then the keys")
	t.check(v.prompt("p0", mine).split(" ", false).size() <= 8, "eight words at most")
	t.eq(v.request(&"use", "p0", mine), ["act", Wheel.ACT_PULL], "F pulls")
	t.eq(v.request(&"alt", "p0", mine), ["act", Wheel.BACK_GREEN], "E backs the next: green")
	t.eq(v.prompt("p0", mine), "ON GREEN    F  PULL    E  CHANGE (HOLD)", "the prompt follows E before the host answers")
	t.eq(v.request(&"alt", "p0", mine), ["act", 2], "and the next E steps on from what was asked: number 1")
	# G4B: E held repeats, never faster than REPEAT_MS, so number 22 is about 2.5 s of holding, not 23 presses.
	t.eq(v.request(&"alt_repeat", "p0", mine), [], "a key repeat straight after a step waits its turn")
	v._asked_ms = Time.get_ticks_msec() - WheelView.REPEAT_MS - 5
	t.eq(v.request(&"alt_repeat", "p0", mine), ["act", 3], "a held E steps on: number 2")
	t.check(WheelView.REPEAT_MS >= 80 and WheelView.REPEAT_MS <= 150 and 23.0 * WheelView.REPEAT_MS / 1000.0 <= 3.5, "the whole wheel in at most 3.5 s of holding, slow enough to stop on a number")
	# G4B: in the call (the host's bay state), E still changes; F has nothing more to do.
	v.frame([0, "wheel", "call", 1.0, []], mine, 1.2, 0.016)
	t.eq(v.prompt("p0", mine), "ON 2    E  CHANGE (HOLD)", "in the call: what it backs and E CHANGE")
	t.eq(v.request(&"use", "p0", mine), [], "F sends nothing in the call")
	t.eq(v.request(&"alt", "p0", mine), ["act", 4], "E still changes in the call")
	t.check(v.calling and v.stakes_closed(), "the screen knows the call runs and the stakes are closed")
	t.check(v.lamp_lit, "the call lamp is lit at the call's start")
	t.check(v.lamps.size() == 2 and v.lamps.all(func(l: MeshInstance3D) -> bool: return l.material_override == v._lamp_on), "both lamps over the wheel are lit")
	v.frame([0, "wheel", "call", 1.0, []], mine, 1.0 + WheelView.TICK * 1.5, 0.016)
	t.check(not v.lamp_lit, "and blinks with the clacker's tick")
	t.eq(v.under_pointer(), 0, "nothing turns in the call")
	v.frame([0, "wheel", "idle", 0.0, []], mine, 3.0, 0.016)
	t.check(not v.calling and not v.lamp_lit and not v.stakes_closed(), "idle: no call, lamp dark, stakes open")
	var walk: Array[String] = []
	var b := 0
	for _k in 25:
		walk.append(Wheel.back_text(cfg(), b))
		b = Wheel.next_back(cfg(), b)
	t.eq(walk.slice(0, 4), ["CREAM", "GREEN", "1", "2"] as Array[String], "E steps cream, green, 1, 2 ...")
	t.eq(walk.slice(22, 25), ["21", "22", "CREAM"] as Array[String], "... 21, 22, then cream again")
	t.eq(v.request(&"hold", "p0", mine), [], "nothing on a hold")
	var spinning := [_row(1, "p0", 10, 3, "lost", 0, 50.0)]
	t.eq(v.prompt("p0", spinning), "", "once pulled: nothing to press")
	t.eq(v.request(&"use", "p0", spinning), [], "and F sends nothing")
	t.eq(v.prompt("p1", mine), "", "another player's stake gives me no keys")
	v.frame([0, "wheel", "idle", 0.0, []], [_row(1, "p0", 10, 0, "", 0, -1.0), _row(2, "p1", 20, 1 + 7, "", 0, -1.0), _row(3, "p2", 5, 0, "", 0, -1.0)], 1.0, 0.016)
	t.eq(v.coins(), 2 + 4 + 1, "the board carries a stack per stake, a coin per 5 credits")
	v.frame([0, "wheel", "idle", 0.0, []], [], 2.0, 0.016)
	t.eq(v.coins(), 0, "and clears when nothing rides")
	# G4B: landed, a winner's coins stay through the hold and a loser's go at once.
	var landed := [_row(1, "p0", 10, 0, "colour", 20, 5.0), _row(2, "p1", 20, 1 + 7, "lost", 0, 5.0)]
	v.frame([0, "wheel", "spin", 0.0, [1, 0, 6000]], landed, 4.9, 0.016)
	t.eq(v.coins(), 2 + 4, "turning: every stake's coins stand")
	v.frame([0, "wheel", "spin", 0.0, [1, 0, 6000]], landed, 5.1, 0.016)
	t.eq(v.coins(), 2, "landed: only the winner's coins stay")
	v.frame([0, "wheel", "spin", 0.0, [1, 0, 6000]], landed, 5.0 + WheelView.HOLD + 0.1, 0.016)
	t.eq(v.coins(), 0, "and they go after the hold")
	# The board's squares do not overlap and each number sits in its own.
	var rects: Array[Rect2i] = []
	for k in Wheel.numbers(cfg()) + 2:
		rects.append(WheelView.box_of(cfg(), k))
	var overlap := 0
	for i in rects.size():
		t.check(Rect2i(0, 0, roundi(WheelView.BOARD_W * WheelView.BOARD_PX), roundi(WheelView.BOARD_D * WheelView.BOARD_PX)).encloses(rects[i]), "square %d on the board" % i)
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				overlap += 1
	t.eq(overlap, 0, "no two squares on the board overlap")
	# G4B: the numbers are read at the rail: each square holds its number painted 2 px wide and 3 px tall a pixel, with
	# room above and below, and the board is wider and deeper than G4's 1.7 x 0.34 m.
	var small := 0
	for k in range(2, Wheel.numbers(cfg()) + 2):
		var r := WheelView.box_of(cfg(), k)
		if r.size.x < 2 * PixelFont.width(str(k - 1)) or r.size.y < 7 * 3 + 12:
			small += 1
	t.eq(small, 0, "every number's square holds it at its bigger size")
	t.check(WheelView.BOARD_W >= 1.9 and WheelView.BOARD_D >= 0.44, "the board is 1.9 x 0.44 m")
	v.free()
	# Every result line is the base's, in the plate's words; G4B: led by the segment landed on.
	t.eq(WheelView.landed_words(cfg(), 15), "14 GREEN", "segment 15 is the green 14")
	t.eq(WheelView.landed_words(cfg(), 1), "1 CREAM", "segment 1 is the cream 1")
	t.eq(WheelView.landed_words(cfg(), 12), "", "the warden's: the line names it")
	t.eq(RecView.settled_line({"machine": "wheel", "line": "colour", "stake": 5, "pay": 10, "how": "paid"}, "14 GREEN"), "14 GREEN. YOUR COLOUR. 10 CREDITS INTO YOUR SAVINGS.", "a colour won, the segment first")
	t.eq(RecView.settled_line({"machine": "wheel", "line": "lost", "stake": 5, "pay": 0, "how": "paid"}, "7 CREAM"), "7 CREAM. NOT YOURS. YOUR 5 CREDITS WENT TO THE COMPANY.", "a loss, the segment first")
	t.eq(RecView.settled_line({"machine": "wheel", "line": "", "stake": 5, "pay": 5, "how": "refund", "closed": "lights_out"}, "7 CREAM"), "LIGHTS OUT. 5 CREDITS BACK TO SAVINGS.", "a refund names no segment")
	t.eq(RecView.settled_line({"machine": "wheel", "line": "colour", "stake": 10, "pay": 20, "how": "paid"}), "YOUR COLOUR. 20 CREDITS INTO YOUR SAVINGS.", "a colour won")
	t.eq(RecView.settled_line({"machine": "wheel", "line": "warden", "stake": 10, "pay": 0, "how": "paid"}), "THE WARDEN'S. YOUR 10 CREDITS WENT TO THE COMPANY.", "the warden's")
	t.eq(RecView.settled_line({"machine": "wheel", "line": "lost", "stake": 5, "pay": 0, "how": "paid"}), "NOT YOURS. YOUR 5 CREDITS WENT TO THE COMPANY.", "a loss")

## G4B: while a result shows, every other segment (the warden's red too) is darker than the landed one, and so are their
## labels.
func test_the_landed_segment_is_the_brightest(t: T) -> void:
	var v := _view()
	var bad := 0
	var lum := func(m: Material) -> float:
		var c: Color = (m as ShaderMaterial).get_shader_parameter("albedo")
		var e := float((m as ShaderMaterial).get_shader_parameter("emit"))
		return c.get_luminance() * (1.0 + e)
	for seg in 24:
		v.frame([0, "wheel", "spin", 0.0, [seg, 0, 6000]], [_row(seg + 1, "p0", 5, 0, "lost", 0, 1.0)], 2.0, 0.016)
		if v.lit != seg:
			bad += 1
			continue
		var top := float(lum.call(v.wedges[seg].material_override))
		for i in 24:
			if i == seg:
				continue
			if float(lum.call(v.wedges[i].material_override)) >= top * 0.75:
				bad += 1
			if v._labels[i].material_override != v._label_dim[i]:
				bad += 1
		if v._labels[seg].material_override != v._label_mat[seg]:
			bad += 1
	t.eq(bad, 0, "for every segment landed on, it is lit and every other segment is at most three quarters as bright, labels dimmed")
	v.frame([0, "wheel", "idle", 0.0, [3, 0, 6000]], [], 50.0, 0.016)
	t.check(v.lit == -1 and v.wedges.all(func(w: MeshInstance3D) -> bool: return w.material_override == v._wedge_mat[v.wedges.find(w)]), "after the hold every segment is its own colour again")
	v.free()

## G4B: a watcher (no stake) sees WAIT FOR THE NEXT PULL while the stakes are closed and is offered nothing to press; a
## rider in the call sees E CHANGE; the plate prints no IN PLAY lines under the wheel; the line names the segment.
func test_a_watcher_is_offered_nothing_while_stakes_are_closed(t: T) -> void:
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var rv := RecView.new()
	var f := Prison.rec_bay_front(2)
	var me := {"x": f.x, "z": f.y - 1.0, "level": 0}
	var names := {"p0": "Ana", "p1": "Bo"}
	var riding := [[1, "p0", 2, "wheel", 10, "open", 0.0, [Wheel.BACK_CREAM, 1], "", 0, -1.0]]
	var blk := func(state: String, plays: Array, n: Array) -> Dictionary:
		return {"bays": [[0, "", "idle", 0.0, []], [1, "", "idle", 0.0, []], [2, "wheel", state, 1.0, n]], "plays": plays,
			"allow": [["p0", 40, 10], ["p1", 40, 0]], "ledger": [], "given": []}
	for state: String in ["call", "spin"]:
		var plays: Array = riding if state == "call" else [[1, "p0", 2, "wheel", 10, "decided", 0.0, [Wheel.BACK_CREAM, 1], "colour", 20, 9.0]]
		rv.update(lv, pv, blk.call(state, plays, [15, 0, 6000]), me, "p1", 3.0, 0.016, names)
		t.eq(rv.bay_here, 2, "%s: the watcher stands at the wheel" % state)
		t.eq(rv.prompt, RecView.CLOSED_BAY, "%s: the watcher is told to wait" % state)
		t.eq(rv.request(&"use"), [], "%s: and F sends nothing, so nothing is refused" % state)
		t.check(not rv.step_stake() and rv.request(&"alt") == [], "%s: and E sends nothing" % state)
		t.check(not (pv.rec_plate_rows[2] as Array).any(func(r: String) -> bool: return r.begins_with("IN PLAY")), "%s: the plate prints no IN PLAY lines (%s)" % [state, str(pv.rec_plate_rows[2])])
	rv.update(lv, pv, blk.call("call", riding, [15, 0, 6000]), me, "p0", 3.0, 0.016, names)
	t.eq(rv.prompt, "ON CREAM    E  CHANGE (HOLD)", "the rider in the call: what it is on and E CHANGE")
	t.eq(rv.landed_of({"type": "recSettled", "bay": 2, "machine": "wheel", "how": "paid", "line": "colour"}), "14 GREEN", "the line's segment is the bay's")
	t.eq(RecView.note_for({"type": "recSettled", "playerId": "p0", "bay": 2, "machine": "wheel", "how": "paid", "line": "colour", "stake": 10, "pay": 20}, "p0", names, false, false, -1, rv.landed_of({"type": "recSettled", "bay": 2, "machine": "wheel", "how": "paid", "line": "colour"})), "14 GREEN. YOUR COLOUR. 20 CREDITS INTO YOUR SAVINGS.", "the rider's whole line")
	t.eq(rv.landed_of({"type": "recSettled", "bay": 2, "machine": "wheel", "how": "refund", "line": ""}), "", "a refund: no segment")
	rv.update(lv, pv, blk.call("idle", [], [15, 0, 6000]), me, "p1", 20.0, 0.016, names)
	t.eq(rv.prompt, "F  STAKE 5    E  CHANGE", "stakes open again: the base's stake prompt")
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(main.contains("_rec_savings(), rec_view.landed_of(e))"), "client/main.gd gives the line its segment")
	t.check(main.contains("_rec_send(&\"alt_repeat\")"), "client/main.gd sends E's repeat to the bay")
	lv.free()

func test_the_sounds_are_in_band(t: T) -> void:
	for s: String in ["lever", "stop", "pay", "big", "nothing"]:
		var st: AudioStream = load(WheelView.SND + s + ".wav")
		t.check(st is AudioStreamWAV, "%s.wav loads" % s)
		if st is AudioStreamWAV:
			var m := KindView.measure(st)
			t.check(KindView.in_band(m, &"effect"), "%s.wav sits in the effect band" % s)
	t.check(ResourceLoader.exists(WheelView.TELLER_DING), "the bank's counter bell is there for a number")
	t.check(WheelView.CLACK_DB < 0.0 and WheelView.CLACK_GAP >= 0.05, "the pegs' clacks are quieter than the brake and never a buzz")
	t.eq(WheelView.result_cue([_row(1, "a", 5, 2, "number", 110, 1.0), _row(2, "b", 5, 0, "lost", 0, 1.0)]), "big", "a number paid rings big")
	t.eq(WheelView.result_cue([_row(1, "a", 5, 0, "colour", 10, 1.0)]), "pay", "a colour paid: the small pay")
	t.eq(WheelView.result_cue([_row(1, "a", 5, 0, "warden", 0, 1.0)]), "nothing", "the warden's: the buzz")

# ---------------------------------------------------------------------------------------------
# 7. Off.

func test_off_nothing_changes(t: T) -> void:
	# wheel=0: the bay is left as it was before the wheel (no machine, OUT OF ORDER).
	var names := TestRec.init_names()
	var args: Array = [false, 1, []]
	for k in range(3, names.size()):
		args.append(names[k] in ["days_", "recreation_"])
	HostRules.test_off = ["wheel"] as Array[String]
	var off: HostRules = HostRules.new.callv(args)
	HostRules.test_off = [] as Array[String]
	var on: HostRules = HostRules.new.callv(args)
	t.eq(off.rec_bays, ["payroll", "twenty_one", ""], "wheel=0: the third bay is empty")
	t.eq(on.rec_bays, [], "without it the data's bays stand")
	var rig := TestRec.DayRigLib.DayRig.new("wheel-off", TestRec.IDS, true, off.deck)
	rig.until_event("rodeUp", 300.0)
	rig.until(func(s: Run.RunState) -> bool: return s.phase != &"arriving", 10.0)
	off.rec_secret = TestRec.SECRET
	on.rec_secret = TestRec.SECRET
	var so := off.prepare(rig.st)
	var sn := on.prepare(rig.st)
	var bo: Array = Recreation.block(so)["bays"]
	var bn: Array = Recreation.block(sn)["bays"]
	t.eq(str(bo[2][1]), "", "off: no machine in bay 3")
	t.eq(str(bn[2][1]), "wheel", "on: the wheel in bay 3")
	t.eq([bo[0], bo[1]], [bn[0], bn[1]], "bays 1 and 2 the same either way")
	var i := Run.PlayerInput.make("p0", TestRec.at_bay(2), 1.65, 0.0, 0.0, 90.0, 70.0)
	i.inv_op = &"stake"
	i.inv_arg = 5
	var r := off.step(so, [i] as Array[Run.PlayerInput], DT)
	t.check(TestRec.of_type(r.events, "recStaked").is_empty(), "off: a stake at bay 3 is taken by nothing")
	# The room off: no room, the wheel's files present or not.
	var none := HostRules.new(false, 1, [], true)
	t.check(not none.recreation, "the room off by its own flag")
	var s2 := none.prepare(rig.st)
	t.check(s2.recreation == null and Recreation.block(s2) == null, "no room state, no block")
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(false), "prison")
	t.check(lv.find_children("*", "", true, false).all(func(n: Node) -> bool: return not (n.get_script() == WheelView)), "the recorded prison has no wheel in it")
	lv.free()
	# In the real room with the wheel=0 block, the third bay keeps its OUT OF ORDER card.
	var lv2 := Level.new()
	lv2.build(PrisonView.plain_plan(true), "prison")
	var rv := RecView.new()
	rv.update(lv2, lv2.get_meta(&"prison"), Recreation.block(so), {"x": -100.0, "z": -100.0, "level": 0}, "p0", so.t, 0.016)
	t.check(not rv.views.has(2), "wheel=0: no view in bay 3")
	var pv: PrisonView = lv2.get_meta(&"prison")
	t.check(pv.rec_empty_cards[2] != null and pv.rec_empty_cards[2].visible, "and its card still says OUT OF ORDER")
	var rv2 := RecView.new()
	rv2.update(lv2, pv, Recreation.block(sn), {"x": -100.0, "z": -100.0, "level": 0}, "p0", sn.t, 0.016)
	t.check(rv2.views.has(2) and rv2.views[2].get_script() == WheelView, "on: the wheel hangs in bay 3")
	lv2.free()
