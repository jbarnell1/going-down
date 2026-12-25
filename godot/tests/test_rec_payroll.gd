# G2, THE PAYROLL (sim/recreation/payroll.gd, client/recreation/payroll_view.gd; the Recreation Room's machine contract,
# section 11 and its round-four changes).
#   1. The plate is honest: the base enumerates the declared outcome space at every printed stake and plays it 100,000
#      times; plates that lie (quietly, by one step, about the top line by a fifth) and a roll off the declared space
#      are refused. The plate's words are the base's.
#   2. Every printed chance is the exact count of the strips' combinations, counted here a second way.
#   3. The same seed and house secret give the same plays (byte-equal ledgers through the game's rules).
#   4. The drums show exactly the three symbols drawn, with the strip's true neighbours, read from the drums' geometry.
#   5. One seat: a second convict is refused "in use" and loses nothing. A pull in the air at lights out, at the
#      morning wake and when its player leaves is paid at once exactly what staying pays; no credit made or lost.
#   6. The allowance cap holds through this machine; the bay says ALLOWANCE SPENT.
#   7. The screen lands on the host's result at 0, 200 ms and 3 s of delay, never resting on anything else first.
#   8. On screen: the base's plate in the bay with exactly the plate's words and who is playing; the cabinet keeps clear
#      of it and inside its bay; the drums and the result card read from the staking spot; the base's stake prompt,
#      the machine's prompt while the pull is in the air, IN USE BY for a second player who watches it turn.
#   9. The result lines are the base's and say the plate's words; the card says the same without colour.
#  10. The sounds sit in the effect band; the machine never reads what would tell it it is being checked.
#  12. G2F, the judges' fixes: the plate is a table over 512, read in the world from the spot and crisp on the HUD when
#      looked at; no prompt over the drums, the card or the plate; an idle machine shows no paying line; the pay line
#      is plain; the lever is seen; the card's words, glow and hold; stakes never past the savings; a big win sounds
#      bigger; the play numbers and the allowance are the day's; the timings are live settings; no snap; the test-only
#      house secret.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Prison = preload("res://sim/prison.gd")
const Shop = preload("res://sim/shop.gd")
const HostRules = preload("res://net/host_rules.gd")
const Recreation = preload("res://sim/recreation.gd")
const Machine = preload("res://sim/recreation/machine.gd")
const Ask = preload("res://sim/recreation/ask.gd")
const Payroll = preload("res://sim/recreation/payroll.gd")
const PayrollView = preload("res://client/recreation/payroll_view.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const PrisonView = preload("res://client/prison_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const TestRec = preload("res://tests/test_recreation.gd")

const DT := 0.05
const BAYS := ["payroll", "coin", "tails_coin"]
const WORDS: Array[String] = ["THE PAYROLL", "STAKE 5, 10 OR 20.",
	"THREE STAMPS: 1 IN 512. PAYS 50 FOR 1.", "THREE BELLS: 2 IN 512. PAYS 8 FOR 1.",
	"THREE KEYS: 3 IN 512. PAYS 6 FOR 1.", "TWO STAMPS: 21 IN 512. PAYS 5 FOR 1.",
	"ONE STAMP: 147 IN 512. PAYS 2 FOR 1.", "NOTHING: 338 IN 512.", "RETURNS 94 IN 100."]
## G2F (the lead's ruling 1): the plate as it is printed, a table, never wrapped.
## TEXT2: 11 rows (was 15): the units in one header row, no IN ALL row.
const TABLE: Array[String] = ["THE PAYROLL", "STAKE 5, 10 OR 20",
	"           IN 512  PAYS",
	"3 STAMPS        1    50", "3 BELLS         2     8", "3 KEYS          3     6", "2 STAMPS       21     5",
	"1 STAMP       147     2", "NOTHING       338     0", "", "RETURNS 94 IN 100"]
## The plate's keep-clear box in the bay's frame (CONTRACT.md CHANGES, G2F): x, y from, z.
const CLEAR_X := Vector2(-1.45, -0.38)
const CLEAR_Y := 0.9
const CLEAR_Z := Vector2(-1.95, -1.15)

## A plate that lies by a few combinations, its sums holding: one stamp printed 5 in 512 likelier, two stamps 2 in
## 512 less likely, nothing 3 in 512 less likely (the return the same to the combination: +5 x 2 - 2 x 5).
class SumsLiar extends Payroll:
	func plate(cfg: Dictionary) -> Dictionary:
		var p := super.plate(cfg)
		for l: Dictionary in p["lines"]:
			match str(l["id"]):
				"one_stamp": l["in"] = [152, 512]
				"two_stamps": l["in"] = [19, 512]
				"nothing": l["in"] = [335, 512]
		return p

## A plate one step off: three keys printed 4 in 512, nothing 337 in 512.
class StepLiar extends Payroll:
	func plate(cfg: Dictionary) -> Dictionary:
		var p := super.plate(cfg)
		for l: Dictionary in p["lines"]:
			match str(l["id"]):
				"three_keys": l["in"] = [4, 512]
				"nothing": l["in"] = [337, 512]
		return p

## A table that lies about its top line by a fifth: three stamps printed 6 in 2560 (1 in 427, not 1 in 512), nothing
## one in 2560 less likely, so the chances still sum to one.
class TopLiar extends Payroll:
	func plate(cfg: Dictionary) -> Dictionary:
		var p := super.plate(cfg)
		for l: Dictionary in p["lines"]:
			match str(l["id"]):
				"three_stamps": l["in"] = [6, 2560]
				"nothing": l["in"] = [1689, 2560]
		return p

## A machine whose first drum rolls past the space it declares.
class RangeLiar extends Payroll:
	func outcomes(cfg: Dictionary) -> Array:
		var o := super.outcomes(cfg)
		o[0] = ["reel1", 0, 6]
		return o

static func cfg() -> Dictionary:
	return Recreation.cfg(&"payroll")

static func home(seed: String, credits: Dictionary) -> Array:
	return TestRec.home(seed, credits, BAYS)

static func credits(s: Run.RunState, id: String) -> int:
	return TestRec.credits(s, id)

# ---------------------------------------------------------------------------------------------
# 1. The plate.

func test_the_plate_holds_over_100000_plays(t: T) -> void:
	var m := Recreation.machine(&"payroll")
	t.check(m != null and m.machine_name() == &"payroll", "the machine loads under its own name")
	t.eq(m.seats(cfg()), 1, "one seat: a slot machine has one player at a time")
	var got := Recreation.check_plate(m, cfg(), 100000, "payroll")
	t.check(bool(got["ok"]), "the plate is honest over 100,000 plays: %s (returns %.2f, %s)" % [got["why"], got["returns"], str(got["lines"])])
	t.eq(Recreation.plate_lines(m.plate(cfg())), WORDS, "the plate's words")
	t.check(bool(Recreation.plate_sums(m.plate(cfg()), cfg())["ok"]), "its sums hold (90..96, chances sum to 1, the lines give the return, max_pay)")
	var exact := Recreation.check_exact(m, cfg())
	t.check(bool(exact["ok"]) and int(exact["total"]) == 512, "the base enumerates all 512 combinations at every printed stake and agrees (%s, %.3f)" % [exact["why"], exact["returns"]])
	t.eq(int(cfg()["max_pay"]), 1000, "the top line at the top stake (20 x 50) is the most one pull pays")
	t.note("the payroll over 100,000: returns %.2f in 100, %s" % [got["returns"], str(got["lines"])])

func test_a_lying_plate_goes_red(t: T) -> void:
	var c := cfg()
	t.check(bool(Recreation.plate_sums(SumsLiar.new().plate(c), c)["ok"]), "the quiet lie's own sums hold: only playing it shows it")
	t.check(not bool(Recreation.check_exact(SumsLiar.new(), c)["ok"]), "the exact count refuses the quiet lie")
	var lie := Recreation.check_plate(SumsLiar.new(), c, 2000, "payroll")
	t.check(not bool(lie["ok"]), "a plate a few combinations off what the drums do is refused (%s)" % lie["why"])
	var step := Recreation.check_plate(StepLiar.new(), c, 2000, "payroll")
	t.check(not bool(step["ok"]), "a plate one step off is refused (%s)" % step["why"])
	var top := Recreation.check_plate(TopLiar.new(), c, 2000, "payroll")
	t.check(not bool(top["ok"]), "a table that makes its top line a fifth likelier than it is is refused (%s)" % top["why"])
	Ask.capture = true
	Ask.faults.clear()
	var off := Recreation.check_plate(RangeLiar.new(), c, 2000, "payroll")
	Ask.capture = false
	t.check(not bool(off["ok"]), "a drum that rolls past its declared space is refused (%s)" % off["why"])
	Ask.faults.clear()
	var p := Payroll.new().plate(c)
	p["returns"] = 96
	t.check(not bool(Recreation.plate_sums(p)["ok"]), "a return that is not the lines' sum is refused")
	var cheap := c.duplicate(true)
	cheap["max_pay"] = 999
	t.check(not bool(Recreation.plate_sums(Payroll.new().plate(cheap), cheap)["ok"]), "a top line past max_pay at the top stake is refused")

# ---------------------------------------------------------------------------------------------
# 2. The exact count, a second way.

## The pay table's rule, written again from the data's words: three stamps, three bells, three keys, then exactly two
## stamps, exactly one, else nothing.
static func _second_way(a: String, b: String, c: String) -> String:
	var stamps := int(a == "stamp") + int(b == "stamp") + int(c == "stamp")
	if stamps == 3:
		return "three_stamps"
	if a == b and b == c and a == "bell":
		return "three_bells"
	if a == b and b == c and a == "keys":
		return "three_keys"
	if stamps == 2:
		return "two_stamps"
	if stamps == 1:
		return "one_stamp"
	return "nothing"

func test_the_printed_chances_are_the_exact_count(t: T) -> void:
	var c := cfg()
	var st: Array = c["reels"]
	var counts := {}
	var all := 0
	for a: String in st[0]:
		for b: String in st[1]:
			for d: String in st[2]:
				var id := _second_way(a, b, d)
				counts[id] = int(counts.get(id, 0)) + 1
				all += 1
	t.eq(all, 512, "three strips of eight stops: 512 combinations")
	var p := Payroll.new().plate(c)
	var paid := 0
	for l: Dictionary in p["lines"]:
		var k := int(counts.get(str(l["id"]), 0))
		t.eq(int(l["in"][0]) * all, k * int(l["in"][1]), "%s: printed %d in %d, counted %d in %d" % [l["text"], int(l["in"][0]), int(l["in"][1]), k, all])
		paid += k * int(l["pays"])
	t.eq(paid, 483, "the table pays 483 for every 512 staked")
	t.check(absf(Payroll.exact_return(c) - 100.0 * 483.0 / 512.0) < 1e-9, "the exact return is 94.34 in 100 (%.4f)" % Payroll.exact_return(c))
	t.eq(int(p["returns"]), 94, "the plate prints it as 94")
	for sym: String in ["lift", "tape", "mask"]:
		var three := 0
		for a: String in st[0]:
			for b: String in st[1]:
				for d: String in st[2]:
					three += int(a == sym and b == sym and d == sym)
		t.eq(three, 0, "three %ss cannot come up (each strip lacks one of the lift, the tape and the mask), so no line is missing" % sym)

# ---------------------------------------------------------------------------------------------
# 3. The same seed.

static func _ledger(s: Run.RunState) -> String:
	return JSON.stringify((s.recreation as Recreation.RecState).ledger)

func test_the_same_seed_gives_the_same_plays(t: T) -> void:
	var n := 40 if t.quick else 200
	var tuned := {&"rec.allowance_min": 100000.0}
	var a := home("pay-same", {"p0": 100000, "p1": 100000})
	var b := home("pay-same", {"p0": 100000, "p1": 100000})
	var c := home("pay-other", {"p0": 100000, "p1": 100000})
	var ra: Run.RunState = TestRec.play_many(a[0], Run.with_tuning(a[1], tuned), 0, 10, n)[0]
	var rb: Run.RunState = TestRec.play_many(b[0], Run.with_tuning(b[1], tuned), 0, 10, n)[0]
	var rc: Run.RunState = TestRec.play_many(c[0], Run.with_tuning(c[1], tuned), 0, 10, n)[0]
	var la := (ra.recreation as Recreation.RecState).ledger
	t.eq(la.size(), n, "%d pulls" % n)
	t.eq(_ledger(ra), _ledger(rb), "the same seed: byte-equal ledgers")
	t.check(_ledger(ra) != _ledger(rc), "another night's seed draws other results")
	t.check(la.all(func(l: Dictionary) -> bool: return str(l["how"]) == "paid"), "every pull was drawn and paid, none refunded")
	var back := 0
	for l: Dictionary in la:
		back += int(l["pay"])
	t.eq(credits(ra, "p0"), 100000 - 10 * n + back, "the wallet is the savings, less every stake, plus every pay")

# ---------------------------------------------------------------------------------------------
# 4. The drums show what was drawn.

static func _view() -> PayrollView:
	var v := PayrollView.new()
	v.bay = 0
	v.machine_name = &"payroll"
	var plate := Recreation.plate_of(&"payroll")
	v.build([0, "payroll", "idle", 0.0, []], {"plate": plate, "lines": Recreation.plate_lines(plate), "cfg": cfg()})
	return v

static func _row(id: int, player: String, stake: int, stops: Array, line: String, pay: int, reveal: float) -> Array:
	return [id, player, 0, "payroll", stake, "spin" if line != "" else "open", reveal - 2.5, stops, line, pay, reveal]

func test_the_drums_show_what_was_drawn(t: T) -> void:
	var c := cfg()
	# The window's neighbours are the strip's own: the stop before above, the stop after below.
	var st: Array = c["reels"]
	for r in 3:
		var strip: Array = st[r]
		for s in strip.size():
			t.eq(Payroll.window(c, r, s), [strip[(s + 7) % 8], strip[s], strip[(s + 1) % 8]] as Array[String], "reel %d stop %d: true neighbours" % [r + 1, s])
	# Every one of the 512 combinations, landed: read the drums' faces from their geometry.
	var v := _view()
	var bad := 0
	var id := 0
	for i in 8:
		for j in 8:
			for k in 8:
				id += 1
				var stops := [i, j, k]
				var line := str(Payroll.line_for(c, Payroll.symbols_at(c, stops))["id"])
				v.frame([0, "payroll", "idle", 0.0, []], [_row(id, "p0", 5, stops, line, 0, 10.0)], 10.5, 0.016)
				for r in 3:
					if v.shown(r) != Payroll.window(c, r, stops[r]) or not v.at_rest(r):
						bad += 1
	t.eq(bad, 0, "on all 512 combinations each drum rests on its drawn stop showing [above, line, below] as the strip has them")
	# Through the rules: the pull is drawn and decided at the stake; its row carries the stops and their line, and the
	# bay keeps them for a screen that joins once the row has gone.
	var h := home("pay-drawn", {"p0": 100000})
	var s: Run.RunState = Run.with_tuning(h[1], {&"rec.allowance_min": 100000.0})
	var r := TestRec.tick(h[0], s, {"p0": TestRec.at_bay(0)}, {"p0": ["stake", 10]})
	var row: Array = (Recreation.block(r.state)["plays"] as Array)[0]
	t.eq((row[7] as Array).size(), 5, "the row carries the three stops and the reel time and stop gap it was decided with")
	t.eq([int(row[7][3]), int(row[7][4])], [2500, 650], "today's reel time 2.5 s and stop gap 0.65 s, in ms")
	t.eq(TestRec.of_type(r.events, "recDecided").size(), 1, "decided the tick it was staked")
	t.eq(str(row[8]), str(Payroll.line_for(c, Payroll.symbols_at(c, row[7]))["id"]), "and the line those symbols pay")
	t.check(absf(float(row[10]) - r.state.t - 2.5) < 1e-6, "landing 2.5 s later (%.2f)" % (float(row[10]) - r.state.t))
	t.eq(Recreation.block(r.state)["bays"][0][4], (row[7] as Array).slice(0, 3), "the bay keeps the stops of the newest pull")
	v.frame([0, "payroll", "idle", 0.0, []], [row], float(row[10]) + 0.1, 0.016)
	for k in 3:
		t.eq(v.shown(k)[1], Payroll.symbols_at(c, row[7])[k], "drum %d lands on the drawn symbol" % (k + 1))
	var late := _view()
	late.build([0, "payroll", "idle", 0.0, (row[7] as Array).slice(0, 3)], {"plate": Recreation.plate_of(&"payroll"), "lines": [], "cfg": c})
	late.frame([0, "payroll", "idle", 0.0, (row[7] as Array).slice(0, 3)], [], float(row[10]) + 30.0, 0.016)
	for k in 3:
		t.eq(late.shown(k)[1], Payroll.symbols_at(c, row[7])[k], "a screen joining later shows drum %d where it stopped" % (k + 1))
	v.free()
	late.free()

# ---------------------------------------------------------------------------------------------
# 5. One seat; lights out, the morning wake and leaving.

## The pull's settle once everyone stays: the host ticked on until it lands.
static func _stay(rules: HostRules, s0: Run.RunState, bodies: Dictionary, id: String) -> Dictionary:
	var s := s0
	for _k in 200:
		var r := TestRec.tick(rules, s, bodies)
		s = r.state
		for e in TestRec.of_type(r.events, "recSettled"):
			if str(e["playerId"]) == id:
				return e
	return {}

func test_one_seat_and_a_pull_closed_early_pays_what_staying_pays(t: T) -> void:
	var h := home("pay-dark", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var bodies := {"p0": TestRec.at_bay(0), "p1": TestRec.at_bay(0)}
	var r := TestRec.tick(rules, h[1], bodies, {"p0": ["stake", 20]})
	r = TestRec.tick(rules, r.state, bodies, {"p1": ["stake", 10]})
	var no := TestRec.of_type(r.events, "recRefused")
	t.check(no.size() == 1 and str(no[0]["why"]) == "in use" and str(no[0].get("by", "")) == "p0", "a second convict is refused while the drums turn: in use, by p0 (%s)" % str(no))
	t.eq(credits(r.state, "p1"), 300, "and loses nothing")
	t.eq(RecView.refused_line(no[0], {"p0": "Ana"}, false, false), "IN USE BY ANA.", "the base's one refusal line names who")
	var s0 := r.state
	var p0: Dictionary = Recreation._open_play_of(s0.recreation, "p0")
	t.check(str(p0.get("line", "")) != "" and float(p0["reveal"]) > s0.t, "p0's pull is decided and in the air")
	var stay := _stay(rules, s0, bodies, "p0")
	t.check(not stay.is_empty() and str(stay["how"]) == "paid" and str(stay["closed"]) == "", "staying: paid at the reveal (%s)" % str(stay))
	var pay := int(stay["pay"])
	t.eq(credits(s0, "p0") + pay, 280 + pay, "staying: 300 less 20, plus %d" % pay)
	# Lights out mid-pull.
	var dark := s0.copy()
	dark.lights_out_t = dark.t
	var rd := TestRec.tick(rules, dark, bodies)
	var sd := TestRec.of_type(rd.events, "recSettled")
	t.check(sd.size() == 1 and str(sd[0]["how"]) == "paid" and int(sd[0]["pay"]) == pay and str(sd[0]["closed"]) == "lights_out", "lights out pays at once what staying pays (%s)" % str(sd))
	t.eq(credits(rd.state, "p0"), 280 + pay, "lights out: no credit made or lost")
	t.eq(RecView.settled_line(sd[0]).begins_with("LIGHTS OUT. "), true, "the base's one line says lights out closed it: %s" % RecView.settled_line(sd[0]))
	# The morning wake in the cells.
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
	t.check(sw.size() == 1 and str(sw[0]["how"]) == "paid" and int(sw[0]["pay"]) == pay and str(sw[0]["closed"]) == "wake", "the morning wake pays what staying pays (%s)" % str(sw))
	t.eq(credits(wake, "p0"), 280 + pay, "the wake: no credit made or lost")
	# Leaving mid-pull.
	var gone := s0.copy()
	var players: Array[Run.RunPlayer] = []
	for pl in gone.players:
		if pl.id != "p0":
			players.append(pl)
	gone.players = players
	var rl := TestRec.tick(rules, gone, {"p1": TestRec.at_bay(0)})
	var sl := TestRec.of_type(rl.events, "recSettled")
	t.check(sl.size() == 1 and int(sl[0]["pay"]) == pay and str(sl[0]["how"]) == "paid" and str(sl[0]["closed"]) == "left", "leaving pays what staying pays (%s)" % str(sl))
	t.eq(credits(rl.state, "p0"), 280 + pay, "leaving: no credit made or lost")
	# The screen after lights out: no drum turns; they rest on the pull's stops, and the card says what it came to.
	var b: Dictionary = Recreation.block(rd.state)
	var v := _view()
	var rows := RecView.plays_at(b, 0)
	v.frame(b["bays"][0], rows, rd.state.t + 0.01, 0.016)
	t.check(not v.turning.has(true) and not v.duty_lit, "after lights out no drum is turning and the lamp is out")
	for k in 3:
		t.eq(v.shown(k)[1], Payroll.symbols_at(cfg(), p0["n"])[k], "drum %d rests on the paid pull's symbol" % (k + 1))
	t.eq(v.card_rows, PayrollView.card_for(cfg(), str(p0["line"]), pay, 20), "the card says what the pull came to")
	# A refunded row (the base refunds what a machine leaves undecided; this one never does) turns nothing.
	var v2 := _view()
	v2.frame([0, "payroll", "idle", 0.0, [3, 4, 5]], [_row(99, "p1", 10, [], "", 0, -1.0)], s0.t + 0.01, 0.016)
	t.check(not v2.turning.has(true) and v2.active.is_empty(), "an undecided row alone turns nothing")
	t.eq(v2.shown(0)[1], Payroll.symbols_at(cfg(), [3, 4, 5])[0], "the drums keep resting where they last were")
	v.free()
	v2.free()

# ---------------------------------------------------------------------------------------------
# 6. The allowance.

func test_the_allowance_cap_holds_here(t: T) -> void:
	var h := home("pay-cap", {"p0": 1000})
	var got := TestRec.play_many(h[0], h[1], 0, 20, 5)
	var s: Run.RunState = got[0]
	var ev: Array = got[1]
	var staked := 0
	var paid := 0
	for e in TestRec.of_type(ev, "recSettled"):
		staked += int(e["stake"])
		paid += int(e["pay"])
	t.eq(staked, 40, "two pulls at 20 take the whole allowance of 40")
	t.eq(TestRec.of_type(ev, "recRefused").filter(func(e: Dictionary) -> bool: return str(e["why"]) == "spent").size(), 3, "the other three are refused: ALLOWANCE SPENT")
	t.eq(credits(s, "p0"), 1000 - staked + paid, "the wallet is the savings, less the stakes, plus the pay")
	t.check(credits(s, "p0") >= 960, "never more than the allowance lost")
	var r := TestRec.tick(h[0], h[1], {"p0": TestRec.at_bay(0)}, {"p0": ["stake", 15]})
	t.eq(str(TestRec.of_type(r.events, "recRefused")[0]["why"]), "stake", "a stake the plate does not print is refused")
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	var rv := RecView.new()
	var me := {"x": Prison.REC_BAY_X_M[0], "z": Prison.REC_BAY_FRONT_Z_M - 1.0, "level": 0}
	rv.update(lv, lv.get_meta(&"prison"), Recreation.block(s), me, "p0", s.t + 10.0, 0.016)
	t.eq(rv.prompt, Recreation.SPENT_TEXT, "at the payroll with the allowance spent: %s" % Recreation.SPENT_TEXT)
	lv.free()

# ---------------------------------------------------------------------------------------------
# 7. The screen lands on the host's result, with delay.

func test_the_view_lands_on_the_hosts_result_with_delay(t: T) -> void:
	var h := home("pay-delay", {"p0": 300})
	var rules: HostRules = h[0]
	var s: Run.RunState = h[1]
	var body := TestRec.at_bay(0)
	# The host: a first pull to set where the drums rest, then the pull we watch; every tick's block kept.
	s = TestRec.play_many(rules, s, 0, 5, 1)[0]
	var before: Array = (Recreation.block(s)["bays"][0][4] as Array)
	var snaps: Array = []
	var r := TestRec.tick(rules, s, {"p0": body}, {"p0": ["stake", 10]})
	var decided_t := r.state.t
	snaps.append([r.state.t, Recreation.block(r.state)])
	s = r.state
	for _k in 70:
		r = TestRec.tick(rules, s, {"p0": body})
		s = r.state
		snaps.append([s.t, Recreation.block(s)])
	var rows: Array = RecView.plays_at(snaps[0][1], 0)
	var row: Array = rows.filter(func(p: Array) -> bool: return str(p[8]) != "" and float(p[10]) > decided_t)[0]
	var final := Payroll.symbols_at(cfg(), row[7])
	var reveal := float(row[10])
	t.eq(before.size(), 3, "the bay's resting stops before the pull: %s" % str(before))
	for d: float in [0.0, 0.2, 3.0]:
		var v := _view()
		var early := 0
		var wrong := 0
		var not_landed := 0
		var spun := false
		var ht := decided_t - 0.3
		while ht < reveal + 1.0:
			# The block this screen holds: the newest the host sent at least `d` ago (before that, the one before).
			var b: Variant = null
			for sn: Array in snaps:
				if float(sn[0]) <= ht - d + 1e-9:
					b = sn[1]
			var plays: Array = RecView.plays_at(b, 0) if b is Dictionary else []
			var bay_row: Array = (b["bays"][0] if b is Dictionary else [0, "payroll", "idle", 0.0, before])
			v.frame(bay_row, plays, ht, 1.0 / 60.0)
			for k in 3:
				spun = spun or v.turning[k]
				if ht < decided_t + d - 1e-6:
					# Before this screen can know of the pull: the drums rest where they were.
					if not v.at_rest(k) or v.shown(k) != Payroll.window(cfg(), k, int(before[k])):
						early += 1
				elif v.at_rest(k):
					if v.shown(k) != Payroll.window(cfg(), k, int(row[7][k])):
						wrong += 1
					if ht < Payroll.stop_time(cfg(), k, reveal) - 1e-6:
						early += 1
				if ht >= maxf(reveal, decided_t + d) + 1e-6 and (not v.at_rest(k) or v.shown(k)[1] != final[k]):
					not_landed += 1
			ht += 1.0 / 60.0
		t.eq(early, 0, "%d ms: nothing looks decided before the host decided it and the screen heard" % roundi(d * 1000.0))
		t.eq(wrong, 0, "%d ms: a drum at rest after the pull is on its drawn stop, never another first" % roundi(d * 1000.0))
		t.eq(not_landed, 0, "%d ms: from the reveal every drum rests on the host's symbol" % roundi(d * 1000.0))
		t.check(spun == (d < reveal - decided_t), "%d ms: the drums turn when the screen hears in time, and a screen later than the reveal shows the rest at once" % roundi(d * 1000.0))
		v.free()

# ---------------------------------------------------------------------------------------------
# 8. On screen.

## The transform of `n` in the frame of its ancestor `top` (no scene tree needed).
static func _in_frame(n: Node3D, top: Node3D) -> Transform3D:
	var tr := n.transform
	var p := n.get_parent()
	while p != null and p != top:
		if p is Node3D:
			tr = (p as Node3D).transform * tr
		p = p.get_parent()
	return tr

## Whether any triangle of `mi` stands between two points of `top`'s frame.
static func _hides(mi: MeshInstance3D, top: Node3D, from: Vector3, to: Vector3) -> bool:
	var back := _in_frame(mi, top).affine_inverse()
	return not mi.mesh.generate_triangle_mesh().intersect_segment(back * from, back * to).is_empty()

static func _meshes(n: Node, out: Array[MeshInstance3D]) -> Array[MeshInstance3D]:
	for c: Node in n.get_children():
		if c is MeshInstance3D:
			out.append(c)
		_meshes(c, out)
	return out

func test_the_cabinet_keeps_clear_of_the_plate_and_reads(t: T) -> void:
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var rv := RecView.new()
	var sp := PrisonView.rec_stake_spot(0)
	var me := {"x": sp.x, "z": sp.y, "level": 0}
	var block := {"bays": [[0, "payroll", "idle", 0.0, []], [1, "", "idle", 0.0, []], [2, "", "idle", 0.0, []]], "plays": [], "allow": [["p0", 40, 0]], "ledger": [], "given": []}
	rv.update(lv, pv, block, me, "p0", 1.0, 0.016)
	var v: PayrollView = rv.views.get(0)
	t.check(v != null and v.get_parent() == lv, "the payroll stands in bay 1")
	t.check(not pv.rec_empty_cards[0].visible if pv.rec_empty_cards[0] != null else true, "its OUT OF ORDER card is gone")
	t.eq(pv.rec_plate_rows[0], PrisonView.rec_plate_wrap(TABLE, [""]), "the bay's one plate prints exactly the plate's table, a row kept for who plays")
	t.eq(rv.prompt, "F  STAKE 5    E  CHANGE", "the base's stake prompt at the staking spot")
	t.eq(rv.request(&"use"), ["stake", 5], "F asks the host for the picked stake, nothing more")
	t.check(v.find_children("*", "Label3D", true, false).is_empty(), "the machine prints no plate of its own")
	# The plate's keep-clear box and the bay's box, in the bay's frame.
	var centre := pv.rec_plate_holders[0] - pv.rec_bay_origins[0]
	t.check(centre.x > CLEAR_X.x and centre.x < CLEAR_X.y and centre.z > CLEAR_Z.x and centre.z < CLEAR_Z.y, "the plate hangs inside the box the machine keeps clear of (%s)" % str(centre))
	var into := 0
	var outside := 0
	for mi in _meshes(v, [] as Array[MeshInstance3D]):
		var box := _in_frame(mi, v) * mi.get_aabb()
		var lo := box.position
		var hi := box.end
		if hi.x > CLEAR_X.x and lo.x < CLEAR_X.y and hi.y > CLEAR_Y and hi.z > CLEAR_Z.x and lo.z < CLEAR_Z.y:
			into += 1
			t.note("in the plate's box: %s %s" % [mi.name, str(box)])
		if lo.x < -Prison.REC_BAY_W_M * 0.5 or hi.x > Prison.REC_BAY_W_M * 0.5 or lo.z < -Prison.REC_BAY_D_M or hi.z > 0.0 or hi.y > 2.6 or lo.y < 0.0:
			outside += 1
			t.note("outside the bay: %s %s" % [mi.name, str(box)])
	t.eq(into, 0, "nothing of the machine is in the plate's box")
	t.eq(outside, 0, "the machine stands inside its bay (3.2 by 1.6 m, 2.6 m high)")
	var lights := v.find_children("*", "OmniLight3D", true, false)
	t.check(lights.size() <= 1 and lights.all(func(l: Node) -> bool: return not (l as Light3D).shadow_enabled), "at most one light, no shadow")
	# Reading from the staking spot, at eye height: rows of the game's 480 x 270 tape at its 70 degree view.
	var px_per := PayrollView.TAPE_ROWS / (2.0 * tan(deg_to_rad(PayrollView.VFOV_DEG) * 0.5))
	var eye := Vector3(sp.x, PrisonView.REC_EYE, sp.y)
	var face: MeshInstance3D = v.faces[0][0]
	var icon_m := (face.mesh as QuadMesh).size.y * 16.0 / 18.0
	var least_icon := INF
	for i in 3:
		var at := v.position + Vector3(PayrollView.DRUM_X[i], PayrollView.DRUM_Y, PayrollView.DRUM_Z - PayrollView.DRUM_R)
		least_icon = minf(least_icon, icon_m / eye.distance_to(at) * px_per)
	# Nothing solid of the cabinet stands between the eye and any drum's face on the line (the glass is clear).
	var drum_faces: Array = []
	for list: Array in v.faces:
		drum_faces.append_array(list)
	var blocked := 0
	var eye_l := eye - v.position
	for i in 3:
		var at := Vector3(PayrollView.DRUM_X[i], PayrollView.DRUM_Y, PayrollView.DRUM_Z - PayrollView.DRUM_R - 0.005)
		for mi in _meshes(v, [] as Array[MeshInstance3D]):
			if drum_faces.has(mi) or (mi.material_override is BaseMaterial3D and (mi.material_override as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
				continue
			# MD8: the case is one hollow piece, so by its triangles, not by the box round it.
			if _hides(mi, v, eye_l, at):
				blocked += 1
				t.note("drum %d hidden by %s" % [i + 1, mi.name])
	t.eq(blocked, 0, "from the staking spot every drum's face is in sight through the window")
	t.check(least_icon >= PayrollView.ICON_PX, "every drum's pictogram covers at least %.0f tape rows from the staking spot (%.1f)" % [PayrollView.ICON_PX, least_icon])
	var size := (v.card.mesh as QuadMesh).size
	var least_card := INF
	for cx: float in [-0.5, 0.5]:
		for cy: float in [-0.5, 0.5]:
			var at := v.position + v.card.position + Vector3(cx * size.x, cy * size.y, 0)
			least_card = minf(least_card, v.card_glyph_m / eye.distance_to(at) * px_per)
	t.check(least_card >= PayrollView.READ_PX, "every capital of the result card covers at least %.0f tape rows from the staking spot (%.1f)" % [PayrollView.READ_PX, least_card])
	t.note("from the staking spot: pictograms %.1f tape rows, card capitals %.1f" % [least_icon, least_card])
	t.check(absf(v.card.rotation.y - PI) < 1e-6 and v.card.position.z < PayrollView.CAB_FRONT_Z, "the card faces into the room on the cabinet's front")
	lv.free()

func test_a_second_player_watches_the_pull(t: T) -> void:
	var h := home("pay-watch", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var bodies := {"p0": TestRec.at_bay(0), "p1": TestRec.at_bay(0)}
	var r := TestRec.tick(rules, h[1], bodies, {"p0": ["stake", 10]})
	var b: Dictionary = Recreation.block(r.state)
	var names := {"p0": "Ana", "p1": "Bo"}
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var sp := PrisonView.rec_stake_spot(0)
	var spot := {"x": sp.x, "z": sp.y, "level": 0}
	var ht := r.state.t + 0.8
	# The player at the machine: the machine's prompt while the pull is in the air, and no key does anything.
	var mine := RecView.new()
	mine.update(lv, pv, b, spot, "p0", ht, 0.016, names)
	t.check(mine.playing, "p0's pull is in play")
	t.eq(mine.prompt, "", "no prompt while the pull is in the air: nothing over the drums (the card says STAKE)")
	t.eq(mine.request(&"use"), [], "F sends nothing while the drums turn")
	t.eq(mine.request(&"alt"), [], "E sends nothing")
	t.check(not (mine.views[0] as PayrollView).uses_hold(), "no hold")
	# A second player: in use, by name; the plate's footer says who and for what; the drums turn on their screen too.
	var watch := RecView.new()
	var lv2 := Level.new()
	lv2.build(PrisonView.plain_plan(true), "prison")
	var pv2: PrisonView = lv2.get_meta(&"prison")
	watch.update(lv2, pv2, b, spot, "p1", ht, 0.016, names)
	t.eq(watch.prompt, "IN USE BY ANA", "the second player's prompt")
	t.eq(watch.request(&"use"), [], "and F stakes nothing")
	var foot := RecView.playing_lines(RecView.plays_at(b, 0), names, ht)
	t.eq(foot, ["IN PLAY: ANA, 10 CREDITS"] as Array[String], "the plate's footer: who is playing and for what")
	t.eq(pv2.rec_plate_rows[0], PrisonView.rec_plate_wrap(TABLE, foot), "printed under the plate's table on the watcher's screen")
	var v: PayrollView = watch.views[0]
	t.check(v.turning.has(true), "the watcher sees the drums turning")
	t.eq(v.card_rows, ["STAKE 10"] as Array[String], "the card says what is staked")
	t.check(v.duty_lit, "the duty lamp is lit while the pull is in the air")
	var pressed := 0
	for i in v.buttons.size():
		if v.buttons[i].position.z > PayrollView.CAB_FRONT_Z - 0.02:
			pressed += 1
			t.eq(int(v.stakes[i]), 10, "the pressed button is the stake in play")
	t.eq(pressed, 1, "one stake button pressed in")
	# Both screens land on the same result.
	var row: Array = RecView.plays_at(b, 0)[0]
	mine.update(lv, pv, b, spot, "p0", float(row[10]) + 0.2, 0.016, names)
	watch.update(lv2, pv2, b, spot, "p1", float(row[10]) + 0.2, 0.016, names)
	var mv: PayrollView = mine.views[0]
	for k in 3:
		t.eq(v.shown(k), mv.shown(k), "drum %d: both screens show the same" % (k + 1))
	t.eq(v.card_rows, PayrollView.card_for(cfg(), str(row[8]), int(row[9]), 10), "the card shows the result in words")
	t.eq(v.duty_lit, str(row[8]) == "three_stamps", "the lamp goes out when the pull lands (it stays lit only for the top line)")
	lv.free()
	lv2.free()

# ---------------------------------------------------------------------------------------------
# 9. The result lines and the card.

func test_every_line_is_said_in_the_plates_words(t: T) -> void:
	var c := cfg()
	for l: Dictionary in c["lines"]:
		var pay := 10 * int(l["pays"])
		var e := {"playerId": "p0", "machine": "payroll", "line": str(l["id"]), "stake": 10, "pay": pay, "how": "paid", "closed": ""}
		var want := ("%s. %d CREDITS INTO YOUR SAVINGS." % [str(l["text"]), pay]) if pay > 0 else ("%s. YOUR 10 CREDITS WENT TO THE COMPANY." % str(l["text"]))
		t.eq(RecView.settled_line(e), want, "the base's one line for %s" % str(l["id"]))
		var rows := PayrollView.card_for(c, str(l["id"]), pay, 10)
		t.eq(rows[0], str(l["text"]), "the card names the line in the plate's words")
		t.eq(rows[1], ("PAID %d" % pay) if pay > 0 else "10 RETAINED", "and says in words what it paid, or what the company retained")
		for row in rows:
			t.check(row.length() <= PayrollView.CARD_CHARS, "%s fits the card" % row)

# ---------------------------------------------------------------------------------------------
# 10. The sounds, and the review rule.

func test_the_sounds_are_in_band(t: T) -> void:
	for s: String in ["lever", "spin", "stop", "pay", "big", "top", "nothing"]:
		var st: AudioStream = load(PayrollView.SND + s + ".wav")
		t.check(st is AudioStreamWAV, "%s.wav loads" % s)
		if st is AudioStreamWAV:
			var m := KindView.measure(st)
			t.check(KindView.in_band(m, &"effect"), "%s.wav sits in the effect band (loudness %.1f, peak %.1f, clipped %d)" % [s, m["loud_db"], m["peak_db"], m["clipped"]])
	t.check(ResourceLoader.exists(PayrollView.TELLER_DING), "the bank room's counter bell is there to ring at the top line")

func test_the_machine_cannot_tell_it_is_checked(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://sim/recreation/payroll.gd")
	t.check(src.length() > 1000, "the rules' source is readable")
	var re := RegEx.create_from_string("\\.(fixed|missing|space)\\b|\\[\"(player|seed|number)\"\\]|\\.get\\(\"(player|seed|number)\"")
	var hits := re.search_all(src)
	t.eq(hits.size(), 0, "the machine never reads ask.fixed, ask.missing, ask.space or its play's player, seed or number (%s)" % str(hits.map(func(m: RegExMatch) -> String: return m.get_string())))
	t.check(not src.contains("randi") and not src.contains("randf") and not src.contains("RandomNumberGenerator"), "no engine randomness: every draw is the base's")

# ---------------------------------------------------------------------------------------------
# 11. With the room off, the payroll changes nothing.

func test_off_the_payroll_changes_nothing(t: T) -> void:
	var off := HostRules.new(false, 1, [], true)
	t.check(not off.recreation, "the room is off by default, the payroll's files and data present or not")
	var rig := TestRec.DayRigLib.DayRig.new("pay-off", TestRec.IDS, true, off.deck)
	rig.until_event("rodeUp", 300.0)
	var s := off.prepare(rig.st)
	t.check(s.recreation == null and Recreation.block(s) == null, "no room state, no block")
	t.eq(s.plan.width, Prison.WIDTH, "the prison is the recorded plan, with no Recreation Room")
	var before := TestRec.credits(s, "p0")
	var i := Run.PlayerInput.make("p0", TestRec.at_bay(0), 1.65, 0.0, 0.0, 90.0, 70.0)
	i.inv_op = &"stake"
	i.inv_arg = 5
	var r := off.step(s, [i] as Array[Run.PlayerInput], DT)
	t.check(TestRec.of_type(r.events, "recStaked").is_empty() and TestRec.of_type(r.events, "recDecided").is_empty() and TestRec.of_type(r.events, "recRefused").is_empty(), "a pull asked for with the room off does nothing")
	t.eq(TestRec.credits(r.state, "p0"), before, "and moves no credit")
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(false), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	t.check(pv.rec_bay_origins.is_empty() and lv.find_children("*", "", true, false).all(func(n: Node) -> bool: return not (n.get_script() == PayrollView)), "the recorded prison has no bay and no payroll in it")
	lv.free()

# ---------------------------------------------------------------------------------------------
# G2F: the live settings rec.payroll.spin and rec.payroll.stop_gap (tests/prop_settings.gd test_payroll_numbers).

## A pull at the host with the reel time and stop gap tuned: the reveal comes that long after the stake, and the pull's
## numbers carry both, so every screen stops the drums alike; untuned, today's 2.5 s and 0.65 s.
static func settings_proof(t: T) -> void:
	for given: Dictionary in [{}, {&"rec.payroll.spin": 4.0, &"rec.payroll.stop_gap": 1.0}]:
		var h := home("pay-tuned", {"p0": 1000})
		var tuned := given.duplicate()
		tuned[&"rec.allowance_min"] = 1000.0
		var s: Run.RunState = Run.with_tuning(h[1], tuned)
		var r := TestRec.tick(h[0], s, {"p0": TestRec.at_bay(0)}, {"p0": ["stake", 10]})
		var row: Array = (Recreation.block(r.state)["plays"] as Array)[0]
		var spin := float(given.get(&"rec.payroll.spin", 2.5))
		var gap := float(given.get(&"rec.payroll.stop_gap", 0.65))
		t.check(absf(float(row[10]) - r.state.t - spin) < 1e-6, "%s: the drums land %.2f s after the stake (want %.2f)" % [str(given), float(row[10]) - r.state.t, spin])
		t.eq([int(row[7][3]), int(row[7][4])], [roundi(spin * 1000.0), roundi(gap * 1000.0)], "%s: the pull's numbers carry the reel time and stop gap" % str(given))
		t.check(absf(Payroll.stop_time(cfg(), 0, float(row[10]), row[7]) - (float(row[10]) - 2.0 * gap)) < 1e-6, "%s: the first drum stops two gaps before the reveal" % str(given))

# ---------------------------------------------------------------------------------------------
# 12. G2F: the judges' fixes.

const Hud = preload("res://client/hud.gd")
const SettingsPanel = preload("res://client/settings_panel.gd")
const LocalRoom = preload("res://net/local_room.gd")

## A prison level in the scene tree (so aiming at the plate can be measured), a rec view, and a block with the payroll
## in bay 1 and player p0's allowance [cap, staked].
static func _room(cap: int = 40, staked: int = 0) -> Array:
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	(Engine.get_main_loop() as SceneTree).root.add_child(lv)
	var block := {"bays": [[0, "payroll", "idle", 0.0, []], [1, "", "idle", 0.0, []], [2, "", "idle", 0.0, []]], "plays": [], "allow": [["p0", cap, staked]], "ledger": [], "given": []}
	return [lv, lv.get_meta(&"prison"), RecView.new(), block]

static func _spot_eye() -> Vector3:
	var sp := PrisonView.rec_stake_spot(0)
	return Vector3(sp.x, PrisonView.REC_EYE, sp.y)

func test_the_plate_is_a_table_read_from_the_spot(t: T) -> void:
	var p := Recreation.plate_of(&"payroll")
	t.eq(Recreation.plate_table(p), TABLE, "the payroll's plate is the table, one line a row, units once")
	t.eq(Recreation.plate_rows(p), TABLE, "and that is what the bay prints")
	for row in TABLE:
		t.check(row.length() <= Recreation.TABLE_COLS and row.length() <= PrisonView.REC_PLATE_CHARS, "%s: fits the plate's %d columns" % [row, PrisonView.REC_PLATE_CHARS])
		t.check(not row.ends_with(" IN") and not row.ends_with(" FOR"), "%s: no number cut from its row" % row)
	t.eq(PrisonView.rec_plate_wrap(TABLE, [""]), TABLE + (["", ""] as Array[String]), "the plate keeps every row exactly as it is (never wrapped)")
	var coin := Recreation.plate_of(&"coin")
	t.check(not Recreation.plate_table(coin).is_empty(), "the template coin prints a table too (the base's helper is any machine's)")
	var chosen := p.duplicate(true)
	chosen["played_well"] = true
	t.eq(Recreation.plate_rows(chosen), Recreation.plate_lines(chosen), "a plate played by choice keeps its sentences")
	# A capital on the world plate, from the real staking spot, through the 480 x 270 tape.
	var rm := _room()
	var lv: Level = rm[0]
	var pv: PrisonView = rm[1]
	var rv: RecView = rm[2]
	var sp := PrisonView.rec_stake_spot(0)
	rv.update(lv, pv, rm[3], {"x": sp.x, "z": sp.y, "level": 0}, "p0", 1.0, 0.016)
	var plate: MeshInstance3D = pv.rec_plates[0]
	var size := (plate.mesh as QuadMesh).size
	var glyph := 7.0 * size.x / float(PrisonView.rec_plate_px_w())
	var px_per := PayrollView.TAPE_ROWS / (2.0 * tan(deg_to_rad(PayrollView.VFOV_DEG) * 0.5))
	var dist := _spot_eye().distance_to(plate.global_position)
	t.note("plate %.2f m wide, %.2f m from the spot, a capital %.1f cm, %.2f tape rows" % [size.x, dist, glyph * 100.0, glyph / dist * px_per])
	t.check(glyph / dist * px_per >= PayrollView.READ_PX, "a capital of the plate covers at least 7 tape rows from the staking spot (%.2f at %.2f m)" % [glyph / dist * px_per, dist])
	t.check((pv.rec_plates[1].mesh as QuadMesh).size.x <= 0.8 + 1e-6, "an empty bay's OUT OF ORDER card keeps its old 0.8 m, out of a watcher's way")
	var c := pv.rec_plate_holders[0] - pv.rec_bay_origins[0]
	t.check(c.x > CLEAR_X.x and c.x < CLEAR_X.y and c.z > CLEAR_Z.x and c.z < CLEAR_Z.y, "the plate hangs inside the contract's keep-clear box (%s)" % str(c))
	lv.free()

## PN1 (owner, 11 Dec: "we don't need the extra floating thing showing the gambling machine's posters, they're
## readable"): replaces G2F's test that the plate was copied crisp onto the HUD when looked at. There is no such copy
## now: the HUD has no plate to draw, the bay's view hands it none, and the game passes none.
func test_the_plate_is_never_copied_onto_the_hud(t: T) -> void:
	var h := Hud.new()
	for name: String in ["plate_rows", "plate_shown_now", "plate_rect", "_draw_plate"]:
		t.check(not (name in h) and not h.has_method(name), "the HUD has no %s" % name)
	h.free()
	var rv := RecView.new()
	t.check(not ("plate_shown" in rv) and not rv.has_method("plate_aimed"), "the bay's view hands the HUD no plate")
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(not main.contains("plate_rows =") and not main.contains("plate_shown"), "main.gd passes no plate to the HUD")
	var hud_src := FileAccess.get_file_as_string("res://client/hud.gd")
	t.check(hud_src.contains("\tif count_text != \"\" and not black:\n") and hud_src.contains("\tif rec_line != \"\" and osd_on:\n"),
		"the bed count and the allowance line are never held back for a plate")

## PN1: with no copy on the HUD the world plate alone prints the odds before a stake (a rule that never bends), so at
## every bay, with each machine's own plate: a capital covers at least READ_PX rows of the 480 x 270 tape from the
## staking spot, and the whole plate is inside the picture from the spot, with the machine's middle, facing the machine
## square on. RC1 (the lead): TURN_DEG was 10, a small turn of the head; now 0, no turn at all.
const TURN_DEG := 0.0
func test_every_bay_reads_its_plate_from_the_staking_spot(t: T) -> void:
	var rm := _room()
	var lv: Level = rm[0]
	var pv: PrisonView = rm[1]
	var machines: Array[StringName] = [&"payroll", &"twenty_one", &"wheel"]
	var px_per := PayrollView.TAPE_ROWS / (2.0 * tan(deg_to_rad(PayrollView.VFOV_DEG) * 0.5))
	var half_v := deg_to_rad(PayrollView.VFOV_DEG) * 0.5
	var half_h := atan(tan(half_v) * 16.0 / 9.0)
	for i in 3:
		var plate_cfg := Recreation.plate_of(machines[i])
		pv.print_plate(i, Recreation.plate_rows(plate_cfg), RecView.plate_footer(plate_cfg, [] as Array[String]))
		var plate: MeshInstance3D = pv.rec_plates[i]
		var size := (plate.mesh as QuadMesh).size
		t.check(size.x > 0.8 + 1e-6, "bay %d (%s): its plate is a full plate, not the empty bay's card (%.2f m)" % [i + 1, machines[i], size.x])
		var sp := PrisonView.rec_stake_spot(i)
		var eye := Vector3(sp.x, PrisonView.REC_EYE, sp.y)
		var glyph := 7.0 * size.x / float(PrisonView.rec_plate_px_w())
		var dist := eye.distance_to(plate.global_position)
		var rows := glyph / dist * px_per
		t.note("bay %d (%s): plate %.2f x %.2f m, %.2f m away, a capital %.2f tape rows" % [i + 1, machines[i], size.x, size.y, dist, rows])
		t.check(rows >= PayrollView.READ_PX, "bay %d (%s): a capital covers at least %d tape rows from the spot (%.2f)" % [i + 1, machines[i], int(PayrollView.READ_PX), rows])
		# The camera at the spot, level, facing the bay's middle (turned toward the plate by up to TURN_DEG, now 0). Before
		# RC1 the plate's outer edge was a few degrees past the picture's edge from here (measured: 55.8 of 51.2).
		var ahead := Vector3(Prison.REC_BAY_X_M[i], PrisonView.REC_EYE, Prison.REC_BAY_FRONT_Z_M + Prison.REC_BAY_D_M * 0.5) - eye
		var corners: Array[Vector3] = []
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			corners.append(plate.global_transform * Vector3(c.x * size.x, c.y * size.y, 0.0))
		var to_plate := plate.global_position - eye
		var side := signf(ahead.cross(to_plate).y)
		var need := -1.0
		var widest := 0.0
		for step in int(TURN_DEG) + 1:
			var dir := ahead.normalized().rotated(Vector3.UP, deg_to_rad(step) * side)
			var cam := Basis.looking_at(dir, Vector3.UP)
			var inside := true
			for corner in corners:
				var local := cam.inverse() * (corner - eye)
				var depth := -local.z
				inside = inside and depth > 0.0 and absf(atan(local.x / depth)) < half_h and absf(atan(local.y / depth)) < half_v
				if step == 0 and depth > 0.0:
					widest = maxf(widest, rad_to_deg(absf(atan(local.x / depth))))
			var machine := cam.inverse() * ahead
			inside = inside and absf(atan(machine.x / -machine.z)) < half_h
			if inside:
				need = step
				break
		t.note("bay %d (%s): facing the machine, the plate's farthest corner is %.1f degrees off the middle (the picture: %.1f); in after a %.0f degree turn" % [
			i + 1, machines[i], widest, rad_to_deg(half_h), need])
		t.check(need >= 0.0, "bay %d (%s): from the spot the whole plate and the machine's middle are in one picture, turning at most %d degrees toward the plate" % [
			i + 1, machines[i], int(TURN_DEG)])
	lv.free()

func test_no_prompt_covers_the_drums_the_card_or_the_plate(t: T) -> void:
	# (a) The machine's own prompt is empty, always (the drums turning).
	var v := _view()
	t.eq(v.prompt("p0", [_row(1, "p0", 5, [1, 1, 1], "nothing", 0, 10.0)]), "", "nothing over the drums while they turn")
	v.free()
	# (b) The stake prompt waits HOLD_AFTER after the player's own play lands.
	var rm := _room(40, 5)
	var lv: Level = rm[0]
	var sp := PrisonView.rec_stake_spot(0)
	var me := {"x": sp.x, "z": sp.y, "level": 0}
	var b: Dictionary = rm[3]
	b["plays"] = [_row(1, "p0", 5, [1, 1, 1, 2500, 650], "nothing", 0, 10.0)]
	var rv: RecView = rm[2]
	rv.update(lv, rm[1], b, me, "p0", 10.0 + RecView.HOLD_AFTER - 0.1, 0.016, {}, 300)
	t.eq(rv.prompt, "", "just landed: no stake prompt over the result")
	t.eq(rv.request(&"use"), [], "and F stakes nothing yet")
	rv.update(lv, rm[1], b, me, "p0", 10.0 + RecView.HOLD_AFTER + 0.1, 0.016, {}, 300)
	t.eq(rv.prompt, "F  STAKE 5    E  CHANGE", "after %.1f s the stake prompt is back" % RecView.HOLD_AFTER)
	lv.free()
	# (c) At a bay the HUD's prompt sits on the low row, clear of every other fixed line.
	for res: Vector2 in [Vector2(1280, 720), Vector2(960, 540)]:
		var h := Hud.new()
		h.size = res
		h.prompt = RecView.stake_prompt(20, true)
		h.rec_line = "ALLOWANCE LEFT 40 OF 40"
		h.count_text = "IN BED 0 OF 4  LIGHTS OUT 20"
		var px := h._scale()
		var mid := h._prompt_y(px)
		h.prompt_low = true
		var low := h._prompt_y(px)
		t.check(low > mid and low >= res.y * 0.84, "%s: the prompt moves to the low row (%.0f, was %.0f)" % [str(res), low, mid])
		var pw := PixelFont.width(h.prompt) * px
		var prompt_r := Rect2((res.x - pw) * 0.5 - 4.0 * px, low - 3.0 * px, pw + 8.0 * px, 16.0 * px)
		var hits := 0
		for r in h.fixed_rects():
			if r.intersects(prompt_r) and not r.is_equal_approx(prompt_r):
				hits += 1
				t.note("%s: the prompt meets %s" % [str(res), str(r)])
		t.eq(hits, 0, "%s: the low prompt touches no other fixed HUD line" % str(res))
		t.check(prompt_r.end.y <= res.y - 21.0 * px, "%s: and stays above the inventory row" % str(res))
		var la := h.rec_line_at(px)
		t.check(absf(la.x + PixelFont.width(h.rec_line) * px * 0.5 - res.x * 0.5) <= px, "%s: the allowance line is centred at the top, off the plate's rows on the right" % str(res))
		h.free()

func test_an_idle_machine_shows_no_paying_line(t: T) -> void:
	var v := _view()
	var syms: Array[String] = []
	for k in 3:
		syms.append(v.shown(k)[1])
	t.eq(str(Payroll.line_for(cfg(), syms)["id"]), "nothing", "a fresh bay's drums rest on a line that pays nothing (%s)" % str(syms))
	t.check(not syms.has("stamp"), "no stamp on the idle line")
	v.free()

func test_the_pay_line_and_the_lever_are_plain(t: T) -> void:
	var v := _view()
	var shades := v.find_children("RowShade*", "MeshInstance3D", true, false)
	t.eq(shades.size(), 2, "the rows above and below the pay line are shaded")
	var rule := v.find_child("PayLineRule", true, false) as MeshInstance3D
	t.check(rule != null and (rule.mesh as BoxMesh).size.x >= PayrollView.WIN_W - 1e-6 and absf(rule.position.y - PayrollView.DRUM_Y) < 1e-6, "a red rule runs across the window on the pay line")
	var ptrs := v.find_children("PayLinePointer*", "MeshInstance3D", true, false)
	t.check(ptrs.size() == 2 and ptrs.all(func(n: Node) -> bool: return ((n as MeshInstance3D).mesh as PrismMesh).size.x >= 0.0399), "a pointer at least 4 cm at each end")
	# The lever's knob, from the staking spot at eye height: nothing of the cabinet stands between.
	var sp := PrisonView.rec_stake_spot(0)
	var eye_l := Vector3(sp.x - Prison.REC_BAY_X_M[0], PrisonView.REC_EYE, sp.y - (Prison.REC_BAY_FRONT_Z_M + Prison.REC_BAY_D_M))
	# MD8: the arm and its ball are one piece, the ball's middle LEVER_LEN up it (tests/test_rec_models.gd).
	var at := v.lever.transform * Vector3(0, PayrollView.LEVER_LEN, 0)
	var lever_parts := _meshes(v.lever, [] as Array[MeshInstance3D])
	var blocked := 0
	for mi in _meshes(v, [] as Array[MeshInstance3D]):
		if lever_parts.has(mi) or (mi.material_override is BaseMaterial3D and (mi.material_override as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
			continue
		if _hides(mi, v, eye_l, at):
			blocked += 1
			t.note("the knob is hidden by %s" % mi.name)
	t.eq(blocked, 0, "the lever's knob is in sight from the staking spot (%s)" % str(at))
	t.check(at.z < PayrollView.CAB_FRONT_Z, "the knob stands in front of the cabinet's face")
	t.check(PayrollView.PULL_DOWN >= 0.35, "the arm reaches the bottom on the lever sound's thunk (%.2f s)" % PayrollView.PULL_DOWN)
	v.free()

func test_the_card_glow_lamp_and_buttons(t: T) -> void:
	var v := _view()
	v.frame([0, "payroll", "idle", 0.0, []], [_row(1, "p0", 10, [6, 6, 1], "three_keys", 60, 10.0)], 10.2, 0.016)
	t.eq(v.card_rows, ["THREE KEYS", "PAID 60"] as Array[String], "the card says the win")
	t.check(v.card_emit >= PayrollView.CARD_EMIT_PAY - 1e-6, "and glows warmer while a pay is shown")
	t.check(not v.duty_lit, "the lamp is out after an ordinary win")
	v.frame([0, "payroll", "idle", 0.0, []], [_row(1, "p0", 10, [6, 6, 1], "three_keys", 60, 10.0)], 10.0 + 6.1, 0.016)
	t.eq(v.card_rows, PayrollView.IDLE_CARD, "6 s after the result the card reads OPEN again")
	t.check(v.card_emit < PayrollView.CARD_EMIT_PAY, "and its glow is back to idle")
	v.frame([0, "payroll", "idle", 0.0, []], [_row(2, "p0", 10, [0, 0, 0], "three_stamps", 500, 30.0)], 31.0, 0.016)
	t.check(v.duty_lit, "the duty lamp stays lit while the top line is shown")
	v.frame([0, "payroll", "idle", 0.0, []], [_row(3, "p0", 5, [1, 1, 1], "nothing", 0, 50.0)], 50.5, 0.016)
	t.eq(v.card_rows, ["NOTHING", "5 RETAINED"] as Array[String], "a loss: the stake the company retained")
	v.pick(20)
	v.frame([0, "payroll", "idle", 0.0, []], [], 60.0, 0.016)
	var pressed: Array = []
	for i in v.buttons.size():
		if v.buttons[i].position.z > PayrollView.CAB_FRONT_Z - 0.02:
			pressed.append(int(v.stakes[i]))
	t.eq(pressed, [20], "the picked stake's button stands pressed in before the pull")
	t.eq(PayrollView.result_cue("three_bells", 80, 10), "big", "three bells (8 for 1) sound the big pay")
	t.eq(PayrollView.result_cue("three_keys", 60, 10), "big", "three keys (6 for 1) too")
	t.eq(PayrollView.result_cue("two_stamps", 50, 10), "pay", "two stamps (5 for 1) the small pay")
	t.eq(PayrollView.result_cue("three_stamps", 500, 10), "top", "the top line its own")
	t.eq(PayrollView.result_cue("nothing", 0, 10), "nothing", "nothing its buzz")
	t.check(absf(PayrollView.spin_db(1) - PayrollView.spin_db(0) + 3.0) < 1e-6 and absf(PayrollView.spin_db(2) - PayrollView.spin_db(1) + 3.0) < 1e-6, "the drums' clatter drops 3 dB at each stop")
	v.free()

func test_back_to_back_pulls_do_not_snap(t: T) -> void:
	var v := _view()
	v.frame([0, "payroll", "idle", 0.0, []], [_row(1, "p0", 5, [3, 5, 2], "nothing", 0, 10.0)], 10.5, 0.016)
	var before: Array[float] = []
	for k in 3:
		before.append(v.drums[k].rotation.x)
	# The next pull, seen on its first frame.
	v.frame([0, "payroll", "idle", 0.0, []], [_row(2, "p0", 5, [6, 1, 4], "nothing", 0, 13.0)], 13.0 - 2.5, 0.016)
	var jump := 0.0
	for k in 3:
		jump = maxf(jump, absf(wrapf(v.drums[k].rotation.x - before[k], -PI, PI)))
	t.check(jump < 0.05, "the drums start the next pull from where they rested (largest jump %.3f rad)" % jump)
	v.frame([0, "payroll", "idle", 0.0, []], [_row(2, "p0", 5, [6, 1, 4], "nothing", 0, 13.0)], 13.2, 0.016)
	var want := [6, 1, 4]
	for k in 3:
		t.check(v.at_rest(k) and v.shown(k) == Payroll.window(cfg(), k, int(want[k])), "drum %d still lands exactly on its stop" % (k + 1))
	v.free()

func test_stakes_never_past_the_savings(t: T) -> void:
	var rm := _room(40, 35)
	var lv: Level = rm[0]
	var sp := PrisonView.rec_stake_spot(0)
	var me := {"x": sp.x, "z": sp.y, "level": 0}
	var rv: RecView = rm[2]
	var b: Dictionary = rm[3]
	rv.update(lv, rm[1], b, me, "p0", 1.0, 0.016, {}, 3)
	t.eq(rv.prompt, RecView.POOR_TEXT % 3, "savings 3, allowance left 5: no stake offered, the savings named")
	t.eq(rv.request(&"use"), [], "and F stakes nothing")
	b["allow"] = [["p0", 40, 0]]
	rv.update(lv, rm[1], b, me, "p0", 1.0, 0.016, {}, 7)
	t.eq(rv.prompt, "F  STAKE 5", "savings 7: only the 5 is offered, no CHANGE")
	b["allow"] = [["p0", 3, 0]]
	rv.update(lv, rm[1], b, me, "p0", 1.0, 0.016, {}, 3)
	t.check(rv.prompt != Recreation.SPENT_TEXT and rv.prompt == RecView.POOR_TEXT % 3, "1 to 4 credits and nothing staked: the true reason, never ALLOWANCE SPENT (%s)" % rv.prompt)
	b["allow"] = [["p0", 40, 40]]
	rv.update(lv, rm[1], b, me, "p0", 1.0, 0.016, {}, 300)
	t.eq(rv.prompt, Recreation.SPENT_TEXT, "spent once it is staked")
	t.eq(RecView.refused_line({"why": "poor"}, {}, false, false, 3), "YOU HAVE 3 CREDITS.", "the refusal names what the player has")
	lv.free()

func test_play_numbers_and_the_allowance_are_the_days(t: T) -> void:
	var h := home("pay-day", {"p0": 1000})
	var rules: HostRules = h[0]
	var r := TestRec.tick(rules, h[1], {"p0": TestRec.at_bay(0)}, {"p0": ["stake", 20]})
	var first: Dictionary = (r.state.recreation as Recreation.RecState).plays[0]
	var day := r.state.day_index
	var s := r.state
	for _k in 80:
		s = TestRec.tick(rules, s, {"p0": TestRec.at_bay(0)}).state
	# Away (down the lift) and home again on the same day.
	var away := s.copy()
	away.depth = 1
	s = TestRec.tick(rules, away, {"p0": TestRec.at_bay(0)}).state
	var back := s.copy()
	back.depth = 0
	t.eq(back.day_index, day, "the same day")
	t.eq(int(Recreation.allowance(back, "p0")["staked"]), 20, "home again the same day: the allowance is not refilled")
	var r2 := TestRec.tick(rules, back, {"p0": TestRec.at_bay(0)}, {"p0": ["stake", 20]})
	var plays := (r2.state.recreation as Recreation.RecState).plays
	t.check(not plays.is_empty() and int(plays[plays.size() - 1]["number"]) == 2 and str(plays[plays.size() - 1]["seed"]) != str(first["seed"]), "the second visit's pull is play 2 with a new seed, never a repeat")
	var r3 := TestRec.tick(rules, r2.state, {"p0": TestRec.at_bay(0)}, {"p0": ["stake", 5]})
	t.check(TestRec.of_type(r3.events, "recRefused").size() >= 1, "and the day's 40 stays spent")
	var next := back.copy()
	next.day_index += 1
	t.eq(int(Recreation.allowance(TestRec.tick(rules, next, {"p0": TestRec.at_bay(0)}).state, "p0")["staked"]), 0, "a new day: a fresh allowance")

## A machine of rolls that also shuffles: the base's exact check refuses it (the G1 judge's N3).
class ShuffleCheat extends Payroll:
	func begin(play: Dictionary, ask: Ask) -> void:
		ask.shuffle(play, "pack", 4)
		super.begin(play, ask)

func test_a_rolls_machine_may_not_shuffle(t: T) -> void:
	Ask.capture = true
	Ask.faults.clear()
	var got := Recreation.check_exact(ShuffleCheat.new(), cfg())
	var faults := Ask.faults.size()
	Ask.capture = false
	Ask.faults.clear()
	t.check(not bool(got["ok"]), "the exact check refuses a machine of rolls that shuffles (%s)" % got["why"])
	t.check(faults > 0, "and it is a fault")

func test_the_rooms_settings_hide_while_it_is_off(t: T) -> void:
	t.check(not SettingsPanel.section_shown(&"recreation", false) and not SettingsPanel.section_shown(&"rec_payroll", false), "room off: its rows are not on the host's panel")
	t.check(SettingsPanel.section_shown(&"recreation", true) and SettingsPanel.section_shown(&"rec_payroll", true), "room on: they are")
	t.check(SettingsPanel.section_shown(&"earning", false), "other sections are untouched")

func test_the_house_secret_hook_is_test_only(t: T) -> void:
	for path: String in ["res://net/host.gd", "res://server/room.gd", "res://net/host_rules.gd", "res://net/room_client.gd"]:
		t.check(not FileAccess.get_file_as_string(path).contains("test_rec_secret"), "%s has no way to set the house secret" % path)
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	var at := main.find("\"recsecret\":\n\t\t\tif")
	t.check(at > 0 and main.substr(at, 200).contains("link.rc is LocalRoom"), "the game's command reaches only the player's own local room")
	var cmd := main.find("func _danger_test_command")
	t.check(cmd > 0 and main.substr(cmd, 120).contains("_test_port <= 0"), "and only with the test channel (testport=)")
	var room := LocalRoom.new()
	t.check(room.test_rec_secret("x").get("ok", false) == false, "a room with no run refuses it")

## G2L (the lead's look): from the staking spot, the machine's stencil is never under a fixed HUD line (the bed count
## and the allowance line at the top centre, the stake prompt on the low row), whether the player looks at the card,
## at the name or at the drums. Each stencil row's quad is projected through the game's camera (VFOV, at eye height).
func test_the_stencil_reads_clear_of_the_hud(t: T) -> void:
	var rm := _room()
	var lv: Level = rm[0]
	var pv: PrisonView = rm[1]
	var rv: RecView = rm[2]
	var sp := PrisonView.rec_stake_spot(0)
	rv.update(lv, pv, rm[3], {"x": sp.x, "z": sp.y, "level": 0}, "p0", 1.0, 0.016)
	var v: Node3D = rv.views[0]
	var eye := _spot_eye()
	var tan_half := tan(deg_to_rad(PayrollView.VFOV_DEG) * 0.5)
	var seen := 0
	for res: Vector2 in [Vector2(1280, 720), Vector2(960, 540)]:
		var h := Hud.new()
		h.size = res
		h.prompt = RecView.stake_prompt(20, true)
		h.prompt_low = true
		h.rec_line = "ALLOWANCE LEFT 40 OF 40"
		h.count_text = "IN BED 0 OF 4  LIGHTS OUT 20"
		var fixed := h.fixed_rects()
		for look_y: float in [PayrollView.CARD_Y, 1.42, PayrollView.DRUM_Y]:
			var target := v.global_transform * Vector3(PayrollView.CAB_X, look_y, PayrollView.CAB_FRONT_Z)
			var basis := Basis.looking_at(target - eye, Vector3.UP)
			for k in PayrollView.STENCIL.size():
				var st: MeshInstance3D = v.get_node("Stencil%d" % k)
				var half := (st.mesh as QuadMesh).size * 0.5
				var box := Rect2()
				for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					var l := basis.inverse() * (st.global_transform * Vector3(c.x * half.x, c.y * half.y, 0.0) - eye)
					var s := Vector2((1.0 + l.x / -l.z / (tan_half * res.x / res.y)) * 0.5 * res.x, (1.0 - l.y / -l.z / tan_half) * 0.5 * res.y)
					box = Rect2(s, Vector2.ZERO) if c == Vector2(-1, -1) else box.expand(s)
				if not Rect2(Vector2.ZERO, res).intersects(box):
					continue
				seen += 1
				for r: Rect2 in fixed:
					t.check(not r.intersects(box), "%s looking at %.2f m: %s is clear of the HUD line at %s (it is at %s)" % [str(res), look_y, PayrollView.STENCIL[k][0], str(r), str(box)])
		h.free()
	# TEXT2: one row now (the name); at least two thirds of the looks, as before (8 of 12 with two rows).
	var looks := 6 * PayrollView.STENCIL.size()
	t.check(seen * 3 >= looks * 2, "the stencil is on the screen in most of those looks (%d of %d)" % [seen, looks])
	# And between the card's frame and the window's frame, so the drums and the card stay whole.
	for k in PayrollView.STENCIL.size():
		var st: MeshInstance3D = v.get_node("Stencil%d" % k)
		var hh := (st.mesh as QuadMesh).size.y * 0.5
		var cy := float(PayrollView.STENCIL[k][1])
		t.check(cy - hh >= PayrollView.DRUM_Y + PayrollView.WIN_H * 0.5 + 0.06 and cy + hh <= PayrollView.CARD_Y - 0.165, "%s sits between the window and the card" % PayrollView.STENCIL[k][0])
	lv.free()
