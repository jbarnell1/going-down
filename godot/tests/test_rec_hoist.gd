# HS1, THE HOIST (sim/recreation/hoist.gd, client/recreation/hoist_view.gd): the Recreation Room's fourth machine, on the
# east wall, switched on only with hoist=1.
#   1. The odds: letting go at each notch gives back exactly 93.75 in 100, enumerated over every haul and played through
#      the base's checker; every pay a whole credit at every stake the room offers; what is painted is what is drawn.
#   2. The call: it closes before the draw, one draw for everyone; until the draw nothing a client gets (block, events,
#      every message of the real host, the welcome among them) differs between a coming slip and a coming climb.
#   3. Letting go: four at four notches, two hands on one haul, too late, idle, walking off, lights out, the morning,
#      leaving and coming back.
#   4. The network: 200 ms each way, a late E is refused, two screens and a late joiner draw the same hoist.
#   5. The bay: on the east wall, reached without going through bay 3's place, and nobody at bay 3 is taken for its.
#   6. The screen: words counted, plate and notches read from the staking spot, nothing swings out at a player.
#   7. Off: no fourth bay in the block, on the wire or in the drawn room.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Prison = preload("res://sim/prison.gd")
const Shop = preload("res://sim/shop.gd")
const Places = preload("res://sim/places.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Session = preload("res://net/session.gd")
const Transport = preload("res://net/transport.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Recreation = preload("res://sim/recreation.gd")
const Ask = preload("res://sim/recreation/ask.gd")
const Hoist = preload("res://sim/recreation/hoist.gd")
const HoistView = preload("res://client/recreation/hoist_view.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const PayrollView = preload("res://client/recreation/payroll_view.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const Registry = preload("res://client/recreation/registry.gd")
const PrisonView = preload("res://client/prison_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const TestRec = preload("res://tests/test_recreation.gd")
const TestPct = preload("res://tests/test_rec_pct.gd")

const DT := 0.05
const EAST := Prison.REC_EAST_BAY
const BAYS: Array = ["coin", "wait_coin", "tails_coin", "hoist"]
const IDS4: Array[String] = ["p0", "p1", "p2", "p3"]
const PAYS: Array[float] = [1.0, 1.5, 2.0, 3.0, 4.0, 8.0]

static func cfg() -> Dictionary:
	return Recreation.cfg(&"hoist")

## The plate of letting go at notch `k`, its clock at nothing (the draw never reads it) unless `real`.
static func stopping(k: int, real := false) -> Dictionary:
	var c := cfg().duplicate(true)
	c["stop"] = k
	if not real:
		for key: String in ["call", "shut", "climb", "fall"]:
			c[key] = 0.0
	return c

static func at_hoist(k := 0) -> Move.Body:
	return Move.Body.make(37.5, Prison.REC_EAST_Z_M - 0.8 + 0.4 * float(k), 0, 0.0)

static func home(seed: String, ids: Array[String] = TestRec.IDS, credits := 300) -> Array:
	var purse := {}
	for id in ids:
		purse[id] = credits
	return TestRec.home(seed, purse, BAYS, ids)

static func bodies(ids: Array) -> Dictionary:
	var out := {}
	for i in ids.size():
		out[ids[i]] = at_hoist(i)
	return out

static func bay(s: Run.RunState) -> Dictionary:
	return Recreation._bay_of(s.recreation, EAST)

static func state_of(s: Run.RunState) -> String:
	return String(bay(s)["state"])

static func notch_of(s: Run.RunState) -> int:
	var n: Array = bay(s)["n"]
	return int(n[0]) if not n.is_empty() else 0

## The run with every open play drawing hauls that come out as `climbs` (true up, false a slip) from the crate's notch.
static func fated(s0: Run.RunState, climbs: Array) -> Run.RunState:
	var s := s0.copy()
	var r := (s.recreation as Recreation.RecState).copy()
	s.recreation = r
	var rows := Hoist.notches(cfg())
	var k0 := notch_of(s0)
	for i in 100000:
		var seed := "fate:%d" % i
		var ok := true
		for j in climbs.size():
			var row: Array = rows[k0 + j]
			ok = ok and (Ask.draw("%s:haul%d" % [seed, k0 + j + 1], 1, int(row[3])) > int(row[2])) == bool(climbs[j])
			if not ok:
				break
		if ok:
			for p in r.plays:
				p["seed"] = seed
			return s
	return s

## Ticks everyone at the hoist until the bay is in `state` (at most `most` s); [state, every event].
static func until(rules: HostRules, s0: Run.RunState, who: Dictionary, state: String, most := 30.0) -> Array:
	var s := s0
	var all: Array[Dictionary] = []
	for _k in int(most / DT):
		if state_of(s) == state:
			break
		var r := TestRec.tick(rules, s, who)
		s = r.state
		all.append_array(r.events)
	return [s, all]

## One haul by `by`, right through to where the crate hangs again (or the round's end): [state, events].
static func haul(rules: HostRules, s0: Run.RunState, who: Dictionary, by: String) -> Array:
	var r := TestRec.tick(rules, s0, who, {by: ["act", Hoist.ACT_HAUL + notch_of(s0)]})
	var all: Array[Dictionary] = []
	all.append_array(r.events)
	var s := r.state
	for _k in 400:
		if state_of(s) in ["up", "slip", "down", "idle"]:
			break
		r = TestRec.tick(rules, s, who)
		s = r.state
		all.append_array(r.events)
	return [s, all]

static func settled(events: Array) -> Dictionary:
	var out := {}
	for e: Dictionary in TestRec.of_type(events, "recSettled"):
		out[str(e["playerId"])] = e
	return out

static func cues(events: Array) -> int:
	return TestRec.of_type(events, "recCue").filter(func(e: Dictionary) -> bool: return str(e["cue"]) == "shut").size()

# ---------------------------------------------------------------------------------------------
# 1. The odds.

func test_every_notch_gives_back_the_same(t: T) -> void:
	var m := Recreation.machine(&"hoist")
	t.check(m != null and m.machine_name() == &"hoist", "the hoist loads under its own name")
	t.eq(Hoist.top(cfg()), 6, "six notches")
	var n := 2400 if t.quick else 60000
	for k in range(1, 7):
		var c := stopping(k)
		var p := m.plate(c)
		var sums := Recreation.plate_sums(p, c)
		t.check(bool(sums["ok"]), "notch %d: its sums hold (%s)" % [k, sums["why"]])
		# The exact share, in whole numbers: chance x pay = 15 / 16.
		var ch := Hoist.reach_chance(cfg(), k)
		var row: Array = Hoist.notches(cfg())[k - 1]
		t.eq(ch[0] * int(row[0]) * 16, ch[1] * int(row[1]) * 15, "notch %d gives back exactly 93.75 in 100 (%d in %d, paid %d for %d)" % [k, ch[0], ch[1], row[0], row[1]])
		var exact := Recreation.check_exact(m, c)
		t.check(bool(exact["ok"]) and absf(float(exact["returns"]) - 93.75) < 1e-9, "notch %d: every haul enumerated (%d ways) returns %.4f (%s)" % [k, exact["total"], exact["returns"], exact["why"]])
		var alone := Recreation.check_plate(m, c, n, "hoist-%d-1" % k, 1)
		t.check(bool(alone["ok"]), "notch %d, one riding: honest over %d (%s; returns %.2f)" % [k, n, alone["why"], alone["returns"]])
		# Four riding share every draw, so n plays are n / 4 draws. check_plate's band takes each play for a draw of its
		# own, which is half as wide as it should be here; the same 4.5 deviations, counted over the draws there are.
		var four := Recreation.check_plate(m, c, n, "hoist-%d-4" % k, 4)
		var hits: Dictionary = four["lines"]
		t.eq(hits.size(), 2, "notch %d, four riding: reached or slipped and nothing else (%s)" % [k, four["why"]])
		if hits.size() != 2:
			continue
		var reached: Array = hits[Hoist.line_of(k)]
		var draws := int(reached[1]) / 4
		t.check(int(reached[1]) == n and int(reached[0]) % 4 == 0, "notch %d: the four rise or fall together (%s)" % [k, str(hits)])
		var q := float(ch[0]) / float(ch[1])
		var off := (float(reached[0]) / 4.0 - float(draws) * q) / sqrt(float(draws) * q * (1.0 - q))
		t.check(absf(off) < 4.5, "notch %d, four riding: honest over %d draws (%.2f deviations off)" % [k, draws, off])
	t.eq(int(Recreation.check_exact(m, stopping(6))["total"]), 4608, "to the top is 4608 ways")
	var real := Recreation.check_exact(m, stopping(2, true))
	t.check(bool(real["ok"]) and absf(float(real["returns"]) - 93.75) < 1e-9, "with the real clock the same count (%s)" % real["why"])
	# A frame that painted a better chance than the draw's would be found out.
	var lie := stopping(3)
	lie["notches"][2]["slip"] = [1, 5]
	t.check(not bool(Recreation.plate_sums(m.plate(lie), lie)["ok"]) or not bool(Recreation.check_exact(m, lie)["ok"]), "odds that do not balance go red")

func test_the_painted_odds_are_the_drawn(t: T) -> void:
	var pays: Array = []
	var odds: Array = []
	for k in range(1, 7):
		pays.append(Hoist.pay_text(cfg(), k))
		odds.append(Hoist.odds_text(cfg(), k))
	t.eq(pays, ["X1", "X1.5", "X2", "X3", "X4", "X8"], "the pays painted by the notches")
	t.eq(odds, ["1 IN 16", "1 IN 3", "1 IN 4", "1 IN 3", "1 IN 4", "1 IN 2"], "the slips painted by the notches")
	var plate := Recreation.plate_of(&"hoist")
	t.eq(Recreation.plate_rows(plate), ["THE HOIST", "STAKE 10 OR 20", "RETURNS 94 IN 100"] as Array[String], "the plate's three rows")
	t.eq(Recreation.plate_rows(plate, true), ["THE HOIST", "RETURNS 94 IN 100"] as Array[String], "with percentage stakes the stake row goes, as at every machine")
	t.eq(int(plate["returns"]), 94, "the return is worked out from the notches, not typed")

func test_pays_are_whole_credits(t: T) -> void:
	var plate := Recreation.plate_of(&"hoist")
	t.eq(Recreation.stake_step(plate), 2, "the stake step is 2, so half as much again is whole")
	var bad := 0
	for left in range(0, 1300):
		for st in Recreation.pct_stakes(left, plate):
			for k in range(1, 7):
				if float(Hoist.pay_at(cfg(), k, st)) != float(st) * PAYS[k - 1]:
					bad += 1
	t.eq(bad, 0, "every offered stake, for every allowance up to 1300, is paid the whole of every notch")
	# Through the rules with percentage stakes: a stake of 14 let go at 1.5 is paid 21.
	var h := TestPct.home(true, "hoist-pct", 800, 1000, BAYS)
	var who := {"p0": at_hoist(0), "p1": TestRec.at_door()}
	var r := TestRec.tick(h[0], h[1], who, {"p0": ["stake", 13]})
	t.eq(TestRec.of_type(r.events, "recStaked").size(), 0, "an odd stake is refused")
	r = TestRec.tick(h[0], r.state, who, {"p0": ["stake", 14]})
	var s := fated(r.state, [true, true])
	s = haul(h[0], s, who, "p0")[0]
	s = haul(h[0], s, who, "p0")[0]
	r = TestRec.tick(h[0], s, who, {"p0": ["act", Hoist.ACT_LET + 2]})
	var e: Dictionary = settled(r.events).get("p0", {})
	t.eq([str(e.get("line")), int(e.get("pay", -1)), TestRec.credits(r.state, "p0")], ["notch2", 21, 1007], "14 staked, let go at notch 2: 21 credits")

# ---------------------------------------------------------------------------------------------
# 2. The call and the draw.

func test_the_call_closes_before_the_draw(t: T) -> void:
	var h := home("hoist-call")
	var rules: HostRules = h[0]
	var who := bodies(TestRec.IDS)
	var r := TestRec.tick(rules, h[1], who, {"p0": ["stake", 10], "p1": ["stake", 20]})
	t.eq(TestRec.of_type(r.events, "recStaked").size(), 2, "both stakes are taken at the east bay")
	var s := fated(r.state, [true, true])
	# Before the first haul there is no notch: E does nothing but the quiet sound.
	r = TestRec.tick(rules, s, who, {"p0": ["act", Hoist.ACT_LET]})
	t.check(cues(r.events) == 1 and settled(r.events).is_empty(), "before the first haul a stake cannot be let go")
	# Two hands in one tick: one call, one haul.
	r = TestRec.tick(rules, r.state, who, {"p0": ["act", Hoist.ACT_HAUL], "p1": ["act", Hoist.ACT_HAUL]})
	s = r.state
	t.eq(state_of(s), "call", "the first F starts the call")
	t.check(bool(bay(s)["open"]), "and shuts nobody out: stakes stay open through the first call")
	var t0 := float(bay(s)["since"])
	var drew := -1.0
	var shut := -1.0
	for _k in 200:
		r = TestRec.tick(rules, s, who, {"p1": ["act", Hoist.ACT_HAUL]} if _k < 5 else {})
		s = r.state
		if state_of(s) == "shut" and shut < 0.0:
			shut = s.t - t0
		t.check(bool(bay(s)["open"]) == (state_of(s) == "call"), "%s: stakes are open until the first call ends, never at a draw" % state_of(s))
		if state_of(s) == "climb":
			drew = s.t - t0
			break
		t.check(notch_of(s) == 0 and TestRec.of_type(r.events, "recDecided").is_empty(), "nothing is drawn while the call runs or as it shuts")
	t.check(absf(shut - 3.0) < DT + 1e-6, "letting go shuts 3 s after the F, more hands on it or not (%.2f)" % shut)
	t.check(drew > shut + 0.4, "and the draw comes after that (%.2f)" % drew)
	t.eq(notch_of(s), 1, "two hands hauled one notch")
	s = until(rules, s, who, "up")[0]
	t.eq(notch_of(s), 1, "and the crate hangs there: an F left over does not haul again")
	r = TestRec.tick(rules, s, who, {"p0": ["act", Hoist.ACT_HAUL]})
	t.eq(state_of(r.state), "up", "an F meant for the haul before is not taken for this one")
	# In the call from a notch a rider may still let go, up to its last tick, and is paid the notch the crate is at.
	r = TestRec.tick(rules, s, who, {"p0": ["act", Hoist.ACT_HAUL + 1]})
	s = r.state
	while s.t - float(bay(s)["since"]) < 2.9:
		s = TestRec.tick(rules, s, who).state
	t.eq(state_of(s), "call", "the call still runs")
	r = TestRec.tick(rules, s, who, {"p1": ["act", Hoist.ACT_LET + 1]})
	var e: Dictionary = settled(r.events).get("p1", {})
	t.check(str(e.get("line")) == "notch1" and int(e.get("pay", 0)) == 20, "an E as the call ends is paid the notch the crate is at (%s)" % str(e))
	# An E that was pressed in time and comes in while the haul is still undrawn is paid too, up to the last tick of it.
	var late := until(rules, r.state, who, "shut")[0] as Run.RunState
	t.check(not bool(bay(late)["open"]), "from a notch no stake is taken")
	r = TestRec.tick(rules, late, who, {"p0": ["act", Hoist.ACT_LET + 1]})
	t.check(int(settled(r.events).get("p0", {}).get("pay", 0)) == 10 and cues(r.events) == 0, "an E that arrives after the call, before the draw, is paid the notch (%s)" % str(settled(r.events)))
	# After the draw, refused, whichever way it went: they ride.
	for climbs: bool in [true, false]:
		s = until(rules, fated(late, [climbs, climbs]), who, "climb" if climbs else "slip")[0]
		t.eq(state_of(s), "climb" if climbs else "slip", "the haul is drawn")
		# Whichever notch it names: the one it left, or the one the haul is on its way to.
		for notch: int in [1, 2]:
			r = TestRec.tick(rules, s, who, {"p0": ["act", Hoist.ACT_LET + notch]})
			t.check(cues(r.events) == 1 and settled(r.events).is_empty(), "an E for notch %d after the draw (%s) is refused with the quiet sound" % [notch, state_of(s)])
	# A friend who stakes in the first call rides that haul.
	r = TestRec.tick(rules, h[1], who, {"p0": ["stake", 10]})
	r = TestRec.tick(rules, fated(r.state, [true, true]), who, {"p0": ["act", Hoist.ACT_HAUL]})
	r = TestRec.tick(rules, r.state, who, {"p1": ["stake", 20]})
	t.eq([state_of(r.state), TestRec.of_type(r.events, "recStaked").size()], ["call", 1], "a stake in the first call is taken")
	s = until(rules, r.state, who, "up")[0]
	t.eq((bay(s)["n"] as Array).count(Hoist.RIDING), 2, "and both ride up to the first notch")

## Two secrets whose first haul differs, for p0's first stake at the hoist: [one that climbs, one that slips].
static func _two_secrets(s: Run.RunState) -> Array[String]:
	var out: Array[String] = ["", ""]
	for i in 2000:
		var secret := "house-%04d" % i
		var climbs := Ask.draw(Recreation.seed_of(s.base_seed, secret, s.day_index, "p0", &"hoist", 1) + ":haul1", 1, 16) > 1
		var k := 0 if climbs else 1
		if out[k] == "":
			out[k] = secret
		if out[0] != "" and out[1] != "":
			break
	return out

static func with_secret(s0: Run.RunState, secret: String) -> Run.RunState:
	var s := s0.copy()
	var r := (s.recreation as Recreation.RecState).copy()
	r.secret = secret
	s.recreation = r
	return s

func test_a_coming_slip_cannot_be_read(t: T) -> void:
	# The rules: the whole block, as the wire carries it, and every event, tick by tick up to the draw.
	var h := home("hoist-blind")
	var rules: HostRules = h[0]
	var who := bodies(TestRec.IDS)
	var logs: Array = []
	var ends: Array[String] = []
	for secret in _two_secrets(h[1]):
		t.check(secret != "", "a secret was found")
		var s := with_secret(h[1], secret)
		var seen := PackedStringArray()
		var v := HoistView.new()
		v.build([], {"cfg": cfg()})
		for k in 200:
			var ask := {}
			if k == 2:
				ask = {"p0": ["stake", 10], "p1": ["stake", 20]}
			elif k == 10:
				ask = {"p1": ["act", Hoist.ACT_HAUL]}
			var r := TestRec.tick(rules, s, who, ask)
			s = r.state
			if state_of(s) in ["climb", "slip"]:
				ends.append(state_of(s))
				break
			var b: Dictionary = Recreation.block(s)
			v.frame(b["bays"][EAST], RecView.plays_at(b, EAST), s.t, DT)
			seen.append(JSON.stringify([Protocol.enc_rec(b), r.events, str(shown(v))]))
		logs.append(seen)
		v.free()
	t.eq(ends, ["climb", "slip"] as Array[String], "one secret climbs, the other slips")
	t.check((logs[0] as PackedStringArray).size() > 70, "the call and its shutting were compared (%d ticks)" % (logs[0] as PackedStringArray).size())
	t.eq(logs[0], logs[1], "until the draw every block, every event and everything a screen shows of it, the winch too, is the same")
	# The real host: every message it sends to two screens, one of them joining as the call runs (its welcome).
	var saved := Session.deck
	Session.deck = Places.FULL
	var sent: Array = []
	var fate: Array[String] = []
	for secret in _two_secrets(h[1]):
		var rig := NetRig.new("hoist-blind-net", rules, with_secret(h[1], secret), who, {"p0": 0.0, "p1": 3.0}, 0.02)
		rig.net.log_sends = true
		rig.plan = [[1.0, "p0", "stake", 10], [2.0, "p0", "act", Hoist.ACT_HAUL]]
		while rig.g < 9.0 and not state_of(rig.host.state) in ["climb", "slip"]:
			rig.step()
		fate.append(state_of(rig.host.state))
		var rows := PackedStringArray()
		var welcomes := 0
		for x: Array in rig.net.sends:
			# The last update made the draw; what it sent is past it.
			if str(x[1]) == "host" and float(x[0]) < rig.g - 1e-6:
				rows.append("%.3f %s %s" % [float(x[0]), x[2], x[3]])
				if str(x[2]) == "p1" and str(x[3]).contains("\"W\""):
					welcomes += 1
		t.check(welcomes > 0 and rows.size() > 50, "the messages have the late screen's welcome among them (%d, %d)" % [rows.size(), welcomes])
		sent.append(rows)
		rig.free_views()
	Session.deck = saved
	t.eq(fate, ["climb", "slip"] as Array[String], "one host's crate climbs, the other's slips")
	t.check(sent[0] == sent[1], "until the draw the two hosts send the same, message for message")

func test_the_machine_reads_nothing_it_should_not(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://sim/recreation/hoist.gd")
	var re := RegEx.create_from_string("\\.(fixed|missing|space)\\b|\\[\"(player|seed|number)\"\\]|\\.get\\(\"(player|seed|number)\"")
	t.eq(re.search_all(src).size(), 0, "it never reads the checker's fields or its play's player, seed or number")
	t.check(not src.contains("randi") and not src.contains("randf") and not src.contains("Ask.draw") and not src.contains("HashingContext"), "it draws only through the base")
	# What a client can send is a number: none of them states a result.
	var h := home("hoist-forge")
	var rules: HostRules = h[0]
	var who := bodies(TestRec.IDS)
	var s := TestRec.tick(rules, h[1], who, {"p0": ["stake", 10]}).state
	s = haul(rules, fated(s, [true, false]), who, "p0")[0]
	for code in range(0, Recreation.ACT_MAX + 1):
		if code == Hoist.ACT_LET + 1:
			continue
		var r := TestRec.tick(rules, s, who, {"p0": ["act", code]})
		t.check(settled(r.events).is_empty() and TestRec.of_type(r.events, "recDecided").is_empty() and TestRec.credits(r.state, "p0") == 290, "act %d pays nothing" % code)
	var far := {"p0": at_hoist(0), "p1": at_hoist(1)}
	var r2 := TestRec.tick(rules, s, far, {"p1": ["act", Hoist.ACT_LET + 6]})
	t.check(str(TestRec.of_type(r2.events, "recRefused")[0]["why"]) == "nothing", "who has no stake there cannot let go")

# ---------------------------------------------------------------------------------------------
# 3. Letting go.

func test_four_let_go_at_four_notches(t: T) -> void:
	var h := home("hoist-four", IDS4)
	var rules: HostRules = h[0]
	var who := bodies(IDS4)
	var asks := {}
	for id in IDS4:
		asks[id] = ["stake", 20]
	var r := TestRec.tick(rules, h[1], who, asks)
	var s := fated(r.state, [true, true, true, true, true, true])
	var seats: Array = (bay(s)["n"] as Array).slice(1)
	t.eq(seats, [8, 8, 8, 8, 0, 0, 0, 0], "four tags on the chain, a seat each")
	var paid := {}
	for k in range(1, 7):
		var got := haul(rules, s, who, "p3")
		s = got[0]
		paid.merge(settled(got[1]))
		t.eq(notch_of(s), k, "haul %d" % k)
		if k < 6 and k % 2 == 1:
			var id := "p%d" % (k / 2)
			r = TestRec.tick(rules, s, who, {id: ["act", Hoist.ACT_LET + k]})
			s = r.state
			paid.merge(settled(r.events))
			t.eq(int((bay(s)["n"] as Array)[1 + k / 2]), k, "%s's tag hangs on the peg of notch %d" % [id, k])
	t.eq([paid["p0"]["pay"], paid["p1"]["pay"], paid["p2"]["pay"], paid["p3"]["pay"]], [20, 40, 80, 160], "each is paid their own notch, the last at the top")
	t.eq(state_of(s), "down", "at the top the round is over")
	t.eq((bay(s)["n"] as Array).slice(1, 5), [1, 3, 5, 6], "every tag on its peg while the crate comes down")
	r = TestRec.tick(rules, s, who, {"p0": ["stake", 10]})
	t.eq(str(TestRec.of_type(r.events, "recRefused")[0]["why"]), "closed", "no stake while the crate comes down")
	var back := until(rules, s, who, "idle", 6.0)
	t.check(state_of(back[0]) == "idle" and bool(bay(back[0])["open"]) and (bay(back[0])["n"] as Array).is_empty(), "a few seconds later stakes are open and the pegs are clear")
	r = TestRec.tick(rules, back[0], who, {"p0": ["stake", 10]})
	t.eq(TestRec.of_type(r.events, "recStaked").size(), 1, "and one is taken")

func test_a_slip_takes_everyone_still_on(t: T) -> void:
	var h := home("hoist-slip", IDS4)
	var rules: HostRules = h[0]
	var who := bodies(IDS4)
	var r := TestRec.tick(rules, h[1], who, {"p0": ["stake", 20], "p1": ["stake", 20], "p2": ["stake", 10]})
	var s := fated(r.state, [true, false])
	s = haul(rules, s, who, "p0")[0]
	r = TestRec.tick(rules, s, who, {"p2": ["act", Hoist.ACT_LET + 1]})
	t.eq(int(settled(r.events)["p2"]["pay"]), 10, "one lets go first")
	var got := haul(rules, r.state, who, "p1")
	s = got[0]
	t.eq(state_of(s), "slip", "the chain slips")
	t.eq((bay(s)["n"] as Array).slice(0, 5), [1, 9, 9, 1, 0], "two tags go down with the crate, the third stays on its peg")
	t.check(settled(got[1]).is_empty(), "the loss lands with the crate, not before")
	r = TestRec.tick(rules, s, who, {"p0": ["act", Hoist.ACT_LET + 1]})
	t.check(cues(r.events) == 1, "letting go of a crate that is falling does nothing but the quiet sound")
	var rest := until(rules, r.state, who, "idle", 6.0)
	var lost := settled(rest[1])
	t.eq([lost["p0"]["line"], lost["p0"]["pay"], lost["p1"]["line"], lost["p1"]["pay"]], ["slip", 0, "slip", 0], "both lose their stake")
	s = rest[0]
	t.eq([TestRec.credits(s, "p0"), TestRec.credits(s, "p1"), TestRec.credits(s, "p2"), TestRec.credits(s, "p3")], [280, 280, 300, 300], "and nobody else anything")
	t.eq(RecView.settled_line(lost["p0"]), "IT SLIPPED. YOUR 20 CREDITS WENT TO THE COMPANY.", "what the loser reads")
	t.eq(RecView.settled_line({"machine": "hoist", "line": "notch3", "stake": 10, "pay": 20, "how": "paid"}), "NOTCH 3. 20 CREDITS INTO YOUR SAVINGS.", "what a winner reads")

func test_nobody_hauls_and_nobody_stays_up(t: T) -> void:
	var h := home("hoist-idle")
	var rules: HostRules = h[0]
	var who := bodies(TestRec.IDS)
	var r := TestRec.tick(rules, h[1], who, {"p0": ["stake", 10], "p1": ["stake", 20]})
	# Down in the pit a stake may wait as long as it likes.
	var s := r.state
	for _k in 300:
		s = TestRec.tick(rules, s, who).state
	t.eq([state_of(s), (s.recreation as Recreation.RecState).booked.size()], ["idle", 2], "before the first haul nothing is let go for them, 15 s on")
	s = haul(rules, fated(s, [true, true, true]), who, "p0")[0]
	s = haul(rules, s, who, "p0")[0]
	var up := s
	var got := until(rules, s, who, "down", 20.0)
	var paid := settled(got[1])
	t.eq(paid.size(), 2, "nobody hauls: both are let go within 20 s")
	if paid.size() < 2:
		return
	t.check(absf(float(paid["p0"]["t"]) - float(bay(up)["since"]) - 12.0) < 2.0 * DT, "nobody hauls for 12 s and everyone lets go (%.2f)" % (float(paid["p0"]["t"]) - float(bay(up)["since"])))
	t.eq([paid["p0"]["pay"], paid["p1"]["pay"]], [15, 30], "paid the notch they are at")
	# Walking off with the crate up is letting go; the other rides on.
	var off := {"p0": at_hoist(0), "p1": Move.Body.make(33.0, 20.6, 0, 0.0)}
	r = TestRec.tick(rules, up, off)
	paid = settled(r.events)
	t.check(paid.size() == 1 and int(paid["p1"]["pay"]) == 30 and str(paid["p1"]["how"]) == "paid" and str(paid["p1"]["closed"]) == "", "who walks out of reach lets go at once (%s)" % str(paid))
	t.eq(state_of(r.state), "up", "the crate still hangs for the one who stayed")
	# In a call too.
	r = TestRec.tick(rules, up, who, {"p0": ["act", Hoist.ACT_HAUL + 2]})
	r = TestRec.tick(rules, r.state, off)
	t.check(settled(r.events).has("p1"), "and in the call")
	# Once the call has shut they ride: nobody dodges a haul by running.
	s = until(rules, TestRec.tick(rules, up, who, {"p0": ["act", Hoist.ACT_HAUL + 2]}).state, who, "shut")[0]
	r = TestRec.tick(rules, s, off)
	t.check(settled(r.events).is_empty(), "after it, walking off changes nothing")
	got = until(rules, r.state, off, "up")
	r = TestRec.tick(rules, got[0], off)
	t.check(int(settled(r.events).get("p1", {}).get("pay", 0)) == 40, "and once the crate hangs again they are paid the notch it reached (%s)" % str(settled(r.events)))
	# Before the first haul a stake goes home with its owner, whole: it must not keep them from the other machines.
	for hauling: bool in [false, true]:
		var h2 := TestRec.tick(rules, h[1], who, {"p0": ["stake", 10], "p1": ["stake", 20]})
		if hauling:
			h2 = TestRec.tick(rules, h2.state, who, {"p0": ["act", Hoist.ACT_HAUL]})
		r = TestRec.tick(rules, h2.state, off)
		var home_ := settled(r.events)
		t.check(home_.size() == 1 and str(home_["p1"]["how"]) == "refund" and int(home_["p1"]["pay"]) == 20, "walking off before the first haul%s gives the stake back (%s)" % [" is drawn" if hauling else "", str(home_)])
		t.eq([TestRec.credits(r.state, "p1"), int(Recreation.allowance(r.state, "p1")["left"])], [TestRec.credits(h[1], "p1"), int(Recreation.allowance(TestRec.tick(rules, h[1], who, {}).state, "p1")["left"])], "all of it, and the allowance too")
		t.check(Recreation._open_play_of(r.state.recreation, "p1").is_empty() and state_of(r.state) == ("call" if hauling else "idle"), "they are free to play elsewhere, and p0 stays on")
		r = TestRec.tick(rules, r.state, off)
		t.check(settled(r.events).is_empty(), "once")

static func _without(s0: Run.RunState, id: String) -> Run.RunState:
	var s := s0.copy()
	var players: Array[Run.RunPlayer] = []
	for pl in s.players:
		if pl.id != id:
			players.append(pl)
	s.players = players
	return s

func test_lights_out_the_morning_and_leaving(t: T) -> void:
	var h := home("hoist-dark")
	var rules: HostRules = h[0]
	var who := bodies(TestRec.IDS)
	var fresh := fated(TestRec.tick(rules, h[1], who, {"p0": ["stake", 20], "p1": ["stake", 10]}).state, [true, true, false])
	var call0 := TestRec.tick(rules, fresh, who, {"p0": ["act", Hoist.ACT_HAUL]}).state
	var up1: Run.RunState = haul(rules, fresh, who, "p0")[0]
	var up2: Run.RunState = haul(rules, up1, who, "p0")[0]
	var climb: Run.RunState = until(rules, TestRec.tick(rules, up1, who, {"p0": ["act", Hoist.ACT_HAUL + 1]}).state, who, "climb")[0]
	var shut: Run.RunState = until(rules, TestRec.tick(rules, up2, who, {"p0": ["act", Hoist.ACT_HAUL + 2]}).state, who, "shut")[0]
	var slip: Run.RunState = until(rules, shut, who, "slip")[0]
	for c: Array in [["before the first haul", fresh, "refund", 20, 10], ["in the first call", call0, "refund", 20, 10], ["at notch 1", up1, "paid", 20, 10],
			["at notch 2", up2, "paid", 30, 15], ["as the call has shut", shut, "paid", 30, 15], ["on the way up to 2", climb, "paid", 30, 15], ["as it slips", slip, "paid", 0, 0]]:
		var s0: Run.RunState = c[1]
		for why: String in ["lights_out", "wake", "left"]:
			var s := s0.copy()
			var events: Array = []
			if why == "lights_out":
				s.lights_out_t = s.t
				events = TestRec.tick(rules, s, who).events
			elif why == "left":
				events = TestRec.tick(rules, _without(_without(s, "p0"), "p1"), who).events
			else:
				s.shop = true
				var sh := Shop.ShopState.new() if s.shop_state == null else (s.shop_state as Shop.ShopState).copy()
				sh.wake_until = s.t + 10.0
				s.shop_state = sh
				var ev: Array[Dictionary] = []
				Recreation.step(s, [] as Array[Run.PlayerInput], DT, ev)
				events = ev
			var got := settled(events)
			t.check(got.size() == 2 and str(got["p0"]["how"]) == c[2] and int(got["p0"]["pay"]) == c[3] and int(got["p1"]["pay"]) == c[4] and str(got["p0"]["closed"]) == why,
				"%s, %s: settled at once, %s %d and %d (%s)" % [c[0], why, c[2], c[3], c[4], str(got.values())])
	# One leaves with the crate up: paid, the tag on its peg, the other rides on; and coming back they may only watch.
	var r := TestRec.tick(rules, _without(up2, "p1"), {"p0": at_hoist(0)})
	t.eq([int(settled(r.events)["p1"]["pay"]), state_of(r.state), (bay(r.state)["n"] as Array).slice(0, 3)], [15, "up", [2, 8, 2]], "who leaves the game is paid their notch and their tag stays there")
	var again := r.state.copy()
	again.players = up2.players
	r = TestRec.tick(rules, again, who, {"p1": ["act", Hoist.ACT_LET + 2]})
	t.check(settled(r.events).is_empty() and str(TestRec.of_type(r.events, "recRefused")[0]["why"]) == "nothing", "back again, there is nothing left to let go")
	t.eq(TestRec.credits(r.state, "p1"), 305, "and the pay is there")
	r = TestRec.tick(rules, r.state, who, {"p1": ["stake", 10]})
	t.eq(str(TestRec.of_type(r.events, "recRefused")[0]["why"]), "closed", "a new stake waits for the crate")
	# In bed: the bay is out of reach there, so nobody lies up with a crate hanging.
	t.check(Recreation.bay_at(up2, up2.recreation, Move.Body.make(3.0, 20.0, 0, 0.0)) < 0, "a bunk is out of the hoist's reach, so going to bed lets go")

# ---------------------------------------------------------------------------------------------
# 4. The network.

## The real host and two real clients, each with its own delay and its own time of joining, a HoistView on each screen.
class NetRig:
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var clients := {}
	var views := {}
	var joins := {}
	var bodies := {}
	var g := 0.0
	var next_frame := 0.0
	var delay := 0.2
	## [[when, who, op, arg]], sent in that client's next frame.
	var plan: Array = []
	var events: Array[Dictionary] = []
	var _seen := 0

	func _init(name: String, rules_: HostRules, s: Run.RunState, where: Dictionary, joins_: Dictionary, delay_: float) -> void:
		rules = rules_
		delay = delay_
		joins = joins_
		net = Transport.MemoryNetwork.new(name)
		host = Host.new(net.connect_peer("host"), name, TestRec.IDS, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
		host.state = s
		for id: String in where:
			bodies[id] = where[id]
			host.place_player(id, where[id])

	func step() -> void:
		g += 0.025
		net.now = g
		for id: String in joins:
			if not clients.has(id) and g >= float(joins[id]):
				var tr := net.connect_peer(id)
				net.set_link("host", id, Transport.LinkConfig.make(delay))
				net.set_link(id, "host", Transport.LinkConfig.make(delay))
				var c := Client.new(tr, "host", id, g)
				c.floor_deck = rules.deck
				clients[id] = c
				var v := HoistView.new()
				v.build([], {"cfg": Recreation.cfg(&"hoist")})
				v.set_me(id)
				views[id] = v
		host.update(g)
		while _seen < host.event_log.size():
			events.append((host.event_log[_seen] as Host.LoggedEvent).e)
			_seen += 1
		for id: String in clients:
			(clients[id] as Client).receive(g)
			draw(id)
		if g >= next_frame:
			next_frame += 0.05
			for id: String in clients:
				var lf := Client.LocalFrame.new()
				lf.body = bodies[id]
				for k in plan.size():
					if str(plan[k][1]) == id and g >= float(plan[k][0]):
						lf.inv_op = str(plan[k][2])
						lf.inv_arg = int(plan[k][3])
						plan.remove_at(k)
						break
				var f: Client.Frame = (clients[id] as Client).frame(g, lf)
				if f.placed != null:
					bodies[id] = f.placed

	func rec(id: String) -> Variant:
		return (clients[id] as Client).rec() if clients.has(id) else null

	## Screen `id` draws its newest block at the moment the host stamped it.
	func draw(id: String) -> bool:
		var b: Variant = rec(id)
		if not b is Dictionary or (b["bays"] as Array).size() <= EAST:
			return false
		(views[id] as HoistView).frame(b["bays"][EAST], RecView.plays_at(b, EAST), g - delay, 0.025)
		return true

	func free_views() -> void:
		for v: HoistView in views.values():
			v.free()

## What a screen shows of the hoist, as plain data.
static func shown(v: HoistView) -> Array:
	var tags: Array = []
	for i in v.tags.size():
		if v.tags[i].visible:
			tags.append([i, v.tags[i].position.snapped(Vector3.ONE * 0.001)])
	return [v.bay_state, v.notch, snappedf(v.crate.position.y, 0.001), v.lamp_lit, tags, grip(v).snapped(Vector3.ONE * 0.001)]

## Which way the winch's crank points, read from the node itself (straight up with the crate at rest).
static func grip(v: HoistView) -> Vector3:
	return v.winch.transform.basis * Vector3.UP

func test_two_screens_with_delay_and_one_that_joins_late(t: T) -> void:
	var h := home("hoist-net")
	var rules: HostRules = h[0]
	var saved := Session.deck
	Session.deck = Places.FULL
	# Both stakes are down and the fate is set before the clients play: two climbs, then a slip.
	var s := fated(TestRec.tick(rules, h[1], bodies(TestRec.IDS), {"p0": ["stake", 10], "p1": ["stake", 20]}).state, [true, true, false])
	var rig := NetRig.new("hoist-net", rules, s, bodies(TestRec.IDS), {"p0": 0.0, "p1": 7.0}, 0.2)
	rig.plan = [[1.0, "p0", "act", Hoist.ACT_HAUL]]
	var gaps := 0
	var together := 0
	var loose := 0
	var states := {}
	var hauled2 := false
	var call_end := -1.0
	var asked := -1.0
	while rig.g < 26.0:
		rig.step()
		if rig.clients.size() == 2 and rig.rec("p1") is Dictionary and (rig.views["p1"] as HoistView).hung.size() == 8:
			var a := shown(rig.views["p0"])
			states[a[0]] = true
			together += 1
			for id: String in TestRec.IDS:
				var w: HoistView = rig.views[id]
				loose += 0 if grip(w).distance_to(Vector3.UP.rotated(Vector3.BACK, TAU * (w.foot - HoistView.REST) / 0.35)) < 1e-3 else 1
			gaps += 0 if str(a) == str(shown(rig.views["p1"])) else 1
		# The second haul once both are there; p0 presses E when p0's own screen still shows the call, too late for the host.
		if not hauled2 and rig.g > 8.5 and state_of(rig.host.state) == "up":
			hauled2 = true
			rig.plan.append([rig.g, "p1", "act", Hoist.ACT_HAUL + 1])
		if hauled2 and call_end < 0.0 and state_of(rig.host.state) == "call":
			call_end = rig.g + 3.0
			asked = call_end - 0.1
			rig.plan.append([asked, "p0", "act", Hoist.ACT_LET + 1])
	Session.deck = saved
	t.check(together > 300 and gaps == 0, "the two screens draw the same crate, lamp, tags and pegs at every moment, the late one too (%d of %d differ)" % [gaps, together])
	t.eq(loose, 0, "on both, from the late one's first frame, the winch stands where the crate's height puts it")
	t.check(states.has("call") and states.has("climb") and states.has("shut"), "through a call and a climb (%s)" % str(states.keys()))
	var shut_cues := rig.events.filter(func(e: Dictionary) -> bool: return str(e.get("type")) == "recCue" and str(e.get("cue")) == "shut")
	t.eq(shut_cues.size(), 0, "the E sent 0.1 s before the call closed reached the host after it, and is not refused")
	for id: String in TestRec.IDS:
		var got: Array = (rig.clients[id] as Client).events.filter(func(e: Dictionary) -> bool: return str(e.get("type")) == "recCue" and str(e.get("cue")) == "shut")
		t.eq(got.size(), 0, "%s's screen hears no refusal" % id)
	var early := rig.events.filter(func(e: Dictionary) -> bool: return str(e.get("type")) == "recSettled" and str(e.get("line")) == "notch1")
	t.check(early.size() == 1 and str(early[0]["playerId"]) == "p0", "p0 was let go at the notch their screen showed")
	var paid := settled(rig.events)
	t.check(paid.size() == 2 and int(paid["p0"]["pay"]) == 10 and str(paid["p1"]["line"]) == "notch2" and int(paid["p1"]["pay"]) == 30, "p1 rode on to notch 2 and, nobody hauling, was paid it (%s)" % str(paid))
	for id: String in TestRec.IDS:
		t.eq(TestRec.credits(rig.host.state, id), 300 + (0 if id == "p0" else 10), "%s's wallet on the host" % id)
	# The screen itself takes no E past the call's end by the host's clock, even before the host's next word.
	var v: HoistView = rig.views["p0"]
	var row := [EAST, "hoist", "call", 10.0, [1, 8, 0, 0, 0, 0, 0, 0, 0]]
	var plays := [[1, "p0", EAST, "hoist", 10, "open", 0.0, [0], "", 0, -1.0]]
	v.frame(row, plays, 12.9, 0.02)
	t.check(v.calling and v.prompt("p0", plays) == "E  LET GO" and v.request(&"alt", "p0", plays) == ["act", Hoist.ACT_LET + 1], "in the call E lets go, to its last moment")
	# The red lamp: it blinks through a call, and burns from its end until the crate hangs again; it blinks quicker for the
	# last 3 of the 12 s after which everyone is let go.
	var lamp := func(state: String, k: int, from: float, to: float) -> Array:
		var lit := 0
		var turns := 0
		var was := false
		for j in int((to - from) / 0.02):
			v.frame([EAST, "hoist", state, 0.0, [k, 8, 0, 0, 0, 0, 0, 0, 0]], plays, from + 0.02 * j + 0.001, 0.02)
			lit += 1 if v.lamp_lit else 0
			turns += 1 if v.lamp_lit and not was else 0
			was = v.lamp_lit
		return [snappedf(float(lit) * 0.02 / (to - from), 0.1), turns]
	for x: Array in [["idle", 0, 0.0, 5.0, 0.0, 0], ["call", 0, 0.0, 3.0, 0.5, 3], ["call", 2, 0.0, 3.0, 0.5, 3], ["call", 2, 3.0, 3.4, 1.0, 1], ["shut", 2, 0.0, 0.5, 1.0, 1], ["climb", 3, 0.0, 1.6, 1.0, 1],
			["slip", 2, 0.0, 4.0, 1.0, 1], ["up", 2, 0.0, 9.0, 0.0, 0], ["up", 2, 9.0, 12.0, 0.5, 6], ["down", 2, 0.0, 4.0, 0.0, 0]]:
		t.eq(lamp.call(x[0], x[1], x[2], x[3]), [x[4], x[5]], "the lamp, %s at notch %d from %.0f s to %.0f s: how much of it lit, how many times" % [x[0], x[1], x[2], x[3]])
	# Stakes are offered in the first call as the host takes them, and in no other.
	v.frame([EAST, "hoist", "call", 10.0, [0, 8, 0, 0, 0, 0, 0, 0, 0]], plays, 11.0, 0.02)
	t.check(not v.stakes_closed(), "a friend is offered a stake in the first call")
	v.frame(row, plays, 11.0, 0.02)
	t.check(v.stakes_closed() and v.closed_text() != "", "and none in a later one")
	v.frame(row, plays, 13.05, 0.02)
	t.check(v.lamp_lit and v.prompt("p0", plays) == "" and v.request(&"alt", "p0", plays) == [], "past it: the lamp burns and E is neither offered nor sent")
	rig.free_views()

# ---------------------------------------------------------------------------------------------
# 5. The bay.

func test_the_east_bay_is_reached_and_in_nobodys_way(t: T) -> void:
	var h := home("hoist-bay")
	var s: Run.RunState = h[1]
	var r: Recreation.RecState = s.recreation
	var at := func(x: float, z: float) -> int:
		return Recreation.bay_at(s, r, Move.Body.make(x, z, 0, 0.0))
	var spot := PrisonView.rec_stake_spot(EAST)
	t.eq(at.call(spot.x, spot.y), EAST, "the staking spot is at the hoist")
	t.eq(Prison.rec_bay_facing(EAST), Vector2(-1, 0), "it faces west, to the room")
	for i in 3:
		var sp := PrisonView.rec_stake_spot(i)
		t.eq(at.call(sp.x, sp.y), i, "bay %d's staking spot is still bay %d" % [i + 1, i + 1])
	# Everyone along bay 3's front, wherever its own reach goes (from the middle of the gap to bay 2 on), is at bay 3.
	var wrong := 0
	var tried := 0
	for ix in 61:
		for iz in 25:
			var x := 36.05 + 0.0625 * ix
			var z := 23.0 + 0.05 * iz
			if Prison.rec_bay_front_dist(2, x, z) <= 1.2:
				tried += 1
				wrong += 0 if at.call(x, z) == 2 else 1
	t.check(tried > 500 and wrong == 0, "nobody at bay 3's front is taken for the hoist's (%d of %d)" % [wrong, tried])
	t.check(Prison.REC_BAY_FRONT_Z_M - (Prison.REC_EAST_Z_M + Prison.REC_EAST_W_M * 0.5) >= 2.0, "two metres and more between the two front lines")
	# The way from the door, and between the bays, is clear floor.
	for leg: Array in [[Vector2(29, 19), spot], [spot, PrisonView.rec_stake_spot(2)], [Vector2(29, 19), PrisonView.rec_stake_spot(2)]]:
		var ok := true
		for k in 41:
			var q: Vector2 = (leg[0] as Vector2).lerp(leg[1], float(k) / 40.0)
			ok = ok and Move.clear_at(s.plan, null, 0, q.x, q.y, 0.3)
		t.check(ok, "the way from %s to %s is clear" % [str(leg[0]), str(leg[1])])
	t.eq(at.call(29.0, 19.0), -1, "inside the door you are at no bay")
	# The screen finds the same bay as the host, over the whole room.
	var b: Dictionary = Recreation.block(s)
	var differ := 0
	for ix in 49:
		for iz in 33:
			var x := 28.0 + 0.25 * ix
			var z := 18.0 + 0.25 * iz
			differ += 0 if RecView.bay_near(b, minf(x, 39.99), minf(z, 25.99), 0) == at.call(minf(x, 39.99), minf(z, 25.99)) else 1
	t.eq(differ, 0, "the screen and the host agree on the bay at every spot of the room")

# ---------------------------------------------------------------------------------------------
# 6. The screen.

static func _room() -> Array:
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(true), "prison")
	(Engine.get_main_loop() as SceneTree).root.add_child(lv)
	return [lv, lv.get_meta(&"prison")]

static func _blk(state: String, since: float, n: Array, plays: Array, pct := true) -> Dictionary:
	var b := {"bays": [[0, "payroll", "idle", 0.0, []], [1, "twenty_one", "idle", 0.0, []], [2, "wheel", "idle", 0.0, []], [EAST, "hoist", state, since, n]],
		"plays": plays, "allow": [["p0", 40, 0], ["p1", 40, 0]], "ledger": [], "given": []}
	if pct:
		b["pct"] = true
	return b

static func _me_at_spot() -> Dictionary:
	var sp := PrisonView.rec_stake_spot(EAST)
	return {"x": sp.x, "z": sp.y, "level": 0}

## The words among `texts`: what is not a figure of the odds ("X1.5", "1 IN 3") or a number; and every mark counted.
static func count_words(texts: Array) -> Array[int]:
	var words := 0
	var marks := 0
	var odds := RegEx.create_from_string("^(X[0-9.]+|[0-9]+ IN [0-9]+)$")
	for x: String in texts:
		for w: String in x.split(" ", false):
			marks += 1
			if odds.search(x) == null and not w.is_valid_int():
				words += 1
	return [words, marks] as Array[int]

func test_the_words_are_few(t: T) -> void:
	var made := _room()
	var lv: Level = made[0]
	var pv: PrisonView = made[1]
	var rv := RecView.new()
	var mine := [[1, "p0", EAST, "hoist", 10, "open", 0.0, [0], "", 0, -1.0]]
	var said := {}
	var worst: Array[int] = [0, 0]
	for c: Array in [["idle", [], [], "F  STAKE 2 (1%)    E  CHANGE"], ["idle", [0, 8, 0, 0, 0, 0, 0, 0, 0], mine, "F  HAUL"], ["call", [0, 8, 0, 0, 0, 0, 0, 0, 0], mine, ""],
			["up", [1, 8, 0, 0, 0, 0, 0, 0, 0], mine, "F  HAUL    E  LET GO"], ["call", [1, 8, 0, 0, 0, 0, 0, 0, 0], mine, "E  LET GO"], ["shut", [1, 8, 0, 0, 0, 0, 0, 0, 0], mine, ""],
			["climb", [2, 8, 0, 0, 0, 0, 0, 0, 0], mine, ""], ["up", [1, 0, 8, 0, 0, 0, 0, 0, 0], [], "WAIT FOR THE CRATE."]]:
		rv.update(lv, pv, _blk(c[0], 10.0, c[1], c[2]), _me_at_spot(), "p0", 11.0, 0.016, {"p0": "Ana"}, 300)
		t.eq(rv.bay_here, EAST, "%s: at the hoist" % c[0])
		t.eq(rv.prompt, c[3], "%s: the prompt" % c[0])
		var texts: Array = ["BAY 4", rv.prompt]
		texts.append_array(pv.rec_plate_rows[EAST])
		var v: HoistView = rv.views[EAST]
		t.eq([v.labels.size(), v.odds.size()], [6, 6], "a label by each notch, and the odds of each haul")
		for k in range(1, 7):
			texts.append(Hoist.pay_text(cfg(), k))
			texts.append(Hoist.odds_text(cfg(), k))
		if v.next_odds.visible:
			texts.append(HoistView.NEXT_WORD)
		# While nothing is staked the last result may still be up.
		if c[3] == "WAIT FOR THE CRATE.":
			texts.append(RecView.settled_line({"machine": "hoist", "line": "slip", "stake": 10, "pay": 0, "how": "paid"}))
		var n := count_words(texts)
		said[c[3]] = n
		worst = [maxi(worst[0], n[0]), maxi(worst[1], n[1])] as Array[int]
		t.check(n[0] <= 25, "%s: at most 25 words, the odds' own figures aside (%d: %s)" % [c[0], n[0], str(texts)])
	t.note("words at each prompt [words, every mark with the odds]: %s; the most %s" % [str(said), str(worst)])
	t.check(rv.views[EAST].find_children("*", "Label3D", true, false).is_empty(), "no floating text")
	t.eq(pv.rec_plate_rows[EAST], ["THE HOIST", "RETURNS 94 IN 100"], "the plate in the room, percentage stakes on, and no IN PLAY lines")
	rv.update(lv, pv, _blk("idle", 10.0, [], [], false), _me_at_spot(), "p0", 11.0, 0.016, {}, 300)
	t.eq(pv.rec_plate_rows[EAST], ["THE HOIST", "STAKE 10 OR 20", "RETURNS 94 IN 100"], "the three rows without them")
	lv.free()

func test_the_odds_read_from_the_staking_spot(t: T) -> void:
	var made := _room()
	var lv: Level = made[0]
	var pv: PrisonView = made[1]
	var rv := RecView.new()
	rv.update(lv, pv, _blk("up", 10.0, [2, 8, 8, 1, 0, 0, 0, 0, 0], []), _me_at_spot(), "p0", 11.0, 0.016)
	var v: HoistView = rv.views[EAST]
	var half_v := deg_to_rad(PayrollView.VFOV_DEG) * 0.5
	var px_per := PayrollView.TAPE_ROWS / (2.0 * tan(half_v))
	var sp := PrisonView.rec_stake_spot(EAST)
	var eye := Vector3(sp.x, PrisonView.REC_EYE, sp.y)
	# Facing the hoist square on, no turn of the head.
	var cam := Basis.looking_at(Vector3(1, 0, 0), Vector3.UP)
	var plate: MeshInstance3D = pv.rec_plates[EAST]
	var things: Array = [["the plate", plate, 7.0 / float(PrisonView.rec_plate_px_w()) * (plate.mesh as QuadMesh).size.x]]
	for k in 6:
		things.append(["notch %d's pay" % (k + 1), v.labels[k], 21.0 * HoistView.LABEL_PX])
		things.append(["haul %d's odds" % (k + 1), v.odds[k], 14.0 * HoistView.LABEL_PX])
	for x: Array in things:
		var mi: MeshInstance3D = x[1]
		var size := (mi.mesh as QuadMesh).size
		var dist := eye.distance_to(mi.global_position)
		var rows := float(x[2]) / (dist if x[0] == "the plate" else -(cam.inverse() * (mi.global_position - eye)).z) * px_per
		t.check(rows >= PayrollView.READ_PX, "%s: a capital covers %.2f rows of the tape (at least %d)" % [x[0], rows, int(PayrollView.READ_PX)])
		var inside := true
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			var local := cam.inverse() * (mi.global_transform * Vector3(c.x * size.x, c.y * size.y, 0.0) - eye)
			inside = inside and local.z < 0.0 and absf(local.x / -local.z) < tan(half_v) * 16.0 / 9.0 and absf(local.y / -local.z) < tan(half_v)
		t.check(inside, "%s is whole in the picture, facing the hoist" % x[0])
		t.check((mi.global_transform.basis * Vector3(0, 0, 1)).dot((eye - mi.global_position).normalized()) > 0.4, "%s faces the player" % x[0])
	# Nothing of the frame stands before a label: no line from the eye to it goes through the right-hand post (its brass
	# measure on its front included), from the spot and from a step to either side.
	var post := AABB(Vector3(HoistView.POST_X - HoistView.POST * 0.5, 0.0, -HoistView.FRAME_D - 0.012), Vector3(HoistView.POST, HoistView.FRAME_H, HoistView.POST + 0.012))
	for side: float in [-0.6, 0.0, 0.6]:
		var hidden := PackedStringArray()
		for mi: MeshInstance3D in v.labels + v.odds:
			var size := (mi.mesh as QuadMesh).size
			for cx: float in [-0.49, -0.25, 0.0, 0.25, 0.49]:
				var to_eye := v.global_transform.affine_inverse() * (eye + Vector3(0, 0, side))
				if post.intersects_segment(to_eye, mi.transform * Vector3(cx * size.x, 0, 0)) != null:
					hidden.append("%s at %.2f" % [mi.name, cx])
		t.check(hidden.is_empty(), "%.1f m to the side of the spot the post hides no odds: %s" % [side, ", ".join(hidden)])
	# The red lamp is in the picture from the spot with no turn of the head, well inside it, before nothing that hides it:
	# not the post, the boards, or the crate at any notch.
	var at := v.global_transform * v.lamp.position
	var seen := cam.inverse() * (at - eye)
	t.check(absf(seen.x / -seen.z) < tan(half_v) * 16.0 / 9.0 * 0.8 and absf(seen.y / -seen.z) < tan(half_v) * 0.8, "the lamp is in the picture, facing the hoist (%s)" % str(seen))
	t.check(2.0 * HoistView.LAMP_R / -seen.z * px_per >= 8.0, "and at least 8 rows of the tape high (%.1f)" % (2.0 * HoistView.LAMP_R / -seen.z * px_per))
	var eye_in := v.global_transform.affine_inverse() * eye
	t.check(post.intersects_segment(eye_in, v.lamp.position) == null, "the post is not before it")
	for k in 7:
		var hook := HoistView.height_of(k) + HoistView.CRATE.y
		var body := AABB(Vector3(-0.4, hook - HoistView.CRATE.y, HoistView.CRATE_Z - 0.32), Vector3(0.72, HoistView.CRATE.y, 0.64))
		t.check(body.intersects_segment(eye_in, v.lamp.position) == null and not body.grow(-0.001).intersects(AABB(v.lamp.position - Vector3.ONE * 0.075, Vector3.ONE * 0.15)), "nor the crate at notch %d, and it does not touch the lamp" % k)
	# The bright board says what its odds are odds of, whole in the picture at every height, its left edge the others'.
	for k in range(1, 7):
		v.frame([EAST, "hoist", "idle" if k == 1 else "up", 0.0, [k - 1, 8, 0, 0, 0, 0, 0, 0, 0]], [], 0.1, 0.02)
		t.eq(HoistView.next_text(cfg(), k), "SLIPS " + Hoist.odds_text(cfg(), k), "the bright board of haul %d" % k)
		t.check(PixelFont.width(HoistView.next_text(cfg(), k)) * 2 <= HoistView.NEXT_SIZE.x - 4, "its text fits on it")
		var big := (v.next_odds.mesh as QuadMesh).size
		var whole := v.next_odds.visible
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			var q := cam.inverse() * (v.next_odds.global_transform * Vector3(c.x * big.x, c.y * big.y, 0.0) - eye)
			whole = whole and absf(q.x / -q.z) < tan(half_v) * 16.0 / 9.0 * 0.92 and absf(q.y / -q.z) < tan(half_v)
		t.check(whole, "haul %d's bright board is whole in the picture, facing the hoist (its foot at %.4f of %.4f)" % [k, absf((cam.inverse() * (v.next_odds.global_transform * Vector3(0, -0.5 * big.y, 0) - eye)).y / (cam.inverse() * (v.next_odds.global_position - eye)).z), tan(half_v)])
		t.check(absf((v.next_odds.position.x + big.x * 0.5) - (v.odds[0].position.x + (v.odds[0].mesh as QuadMesh).size.x * 0.5)) < 1e-4, "in line with the others")
	# A tag on a peg hangs clear of the post, for whoever let go first above all.
	for k in range(1, 7):
		for seat in 4:
			var tag := v.tag_place(k, seat)
			t.check(post.intersects_segment(eye_in, tag + Vector3(-0.03, -0.04, 0)) == null and post.intersects_segment(eye_in, tag + Vector3(0.03, -0.04, 0)) == null and tag.x > HoistView.POST_X + 0.2, "seat %d's tag on peg %d is well clear of the post" % [seat, k])
	# The plate hides neither a notch nor the crate from there.
	var psize := (plate.mesh as QuadMesh).size
	var lo := INF
	for c: float in [-0.5, 0.5]:
		var q := cam.inverse() * (plate.global_transform * Vector3(c * psize.x, 0, 0) - eye)
		lo = minf(lo, -q.x / -q.z)
	var crate_edge := (HoistView.CRATE.x * 0.5) / (PrisonView.REC_STAKE_SPOT + Prison.REC_BAY_D_M + HoistView.CRATE_Z - HoistView.CRATE.z * 0.5)
	t.check(lo > crate_edge, "from the staking spot the plate is left of the crate (%.2f, the crate's edge %.2f)" % [lo, crate_edge])
	t.check(v.labels.all(func(l: MeshInstance3D) -> bool: return (cam.inverse() * (l.global_position - eye)).x > 0.0), "and every notch's odds are on the right")
	lv.free()

static func _box_in(mi: MeshInstance3D, top: Node3D) -> AABB:
	var xf := Transform3D.IDENTITY
	var n: Node = mi
	while n != top:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf * mi.mesh.get_aabb()

func test_nothing_swings_out_at_a_player(t: T) -> void:
	var v := HoistView.new()
	v.build([], {"cfg": cfg()})
	v.set_me("p0")
	for cls: String in ["CollisionObject3D", "Light3D", "Label3D"]:
		t.check(v.find_children("*", cls, true, false).is_empty(), "no %s" % cls)
	var all := AABB(Vector3.ZERO, Vector3.ZERO)
	var worst := 0.0
	var steps := 0
	for c: Array in [["call", 2], ["climb", 6], ["slip", 5], ["down", 6], ["up", 6], ["idle", 0]]:
		for k in 80:
			v.frame([EAST, "hoist", c[0], 0.0, [c[1], 8, 9, 8, 8, 6, 5, 3, 1]], [[1, "p0", EAST, "hoist", 10, "open", 0.0, [0], "", 0, -1.0]], 0.05 * k, 0.05)
			steps += 1
			for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
				if mi.visible:
					all = all.merge(_box_in(mi, v))
			worst = maxf(worst, v.crate.position.y + HoistView.LINK * v.chain.multimesh.visible_instance_count)
	t.note("the hoist's box over every move: %s" % str(all))
	t.check(all.position.z > -1.1, "nothing of it comes further out than 1.1 m from the wall, half a metre behind the front line (%.2f)" % all.position.z)
	t.check(all.position.x > -2.0 and all.end.x < 1.0 and all.end.z < 0.05, "nor past its sides or the wall")
	t.check(all.end.y < Level.LH and worst < Level.LH, "nor through the ceiling (%.2f, the chain %.2f)" % [all.end.y, worst])
	v.free()

func test_the_crate_is_where_the_rules_say(t: T) -> void:
	var c := cfg()
	t.eq(HoistView.HEIGHTS, [0.55, 0.90, 1.25, 1.60, 1.95, 2.30] as Array[float], "the notches' heights")
	for k in range(1, 7):
		t.eq(HoistView.foot_at(c, "up", 3.0, k, 9.0), HoistView.HEIGHTS[k - 1], "up at notch %d" % k)
		t.check(absf(HoistView.foot_at(c, "climb", 3.0, k, 4.6) - HoistView.HEIGHTS[k - 1]) < 1e-6, "the climb to %d ends at the notch" % k)
		t.check(absf(HoistView.foot_at(c, "climb", 3.0, k, 3.0) - HoistView.height_of(k - 1)) < 1e-6, "and starts at the one before")
		# A slip on the way to k starts as the climb does and ends in the pit as the loss lands.
		var same := true
		for j in 15:
			var x := 3.0 + HoistView.SLIP_LIFT * float(j) / 15.0
			same = same and absf(HoistView.foot_at(c, "climb", 3.0, k, x) - HoistView.foot_at(c, "slip", 3.0, k - 1, x)) < 1e-6
		t.check(same, "haul %d: a slip's first moments are a climb's" % k)
		t.check(absf(HoistView.foot_at(c, "slip", 3.0, k - 1, 3.0 + 1.1) - HoistView.REST) < 1e-6, "and it lies in the pit as the loss lands")
		t.check(absf(HoistView.foot_at(c, "down", 3.0, k, 7.0) - HoistView.REST) < 1e-6, "from notch %d it is down as stakes open" % k)
	_check_the_winch(t)
	# The tags: riders on the chain, mine the big one; let go on their peg, by that notch's height.
	var v := HoistView.new()
	v.build([], {"cfg": c})
	v.set_me("p1")
	v.frame([EAST, "hoist", "up", 0.0, [3, 8, 8, 1, 3, 0, 0, 0, 0]], [[1, "p0", EAST, "hoist", 10, "open", 0.0, [0], "", 0, -1.0], [2, "p1", EAST, "hoist", 10, "open", 0.0, [1], "", 0, -1.0]], 1.0, 0.02)
	t.eq(v.tags.map(func(m: MeshInstance3D) -> bool: return m.visible), [true, true, true, true, false, false, false, false], "four seats, four tags")
	t.check(v.tags[0].position.y > v.crate.position.y and v.tags[1].position.y > v.crate.position.y, "the riders' are on the chain over the crate")
	t.check(absf(v.tags[2].position.y - HoistView.HEIGHTS[0]) < 0.2 and absf(v.tags[3].position.y - HoistView.HEIGHTS[2]) < 0.2, "the others' on the pegs of notches 1 and 3")
	t.check(v.tags[1].scale.x > v.tags[0].scale.x, "mine is the big one")
	var lit := v.labels.map(func(m: MeshInstance3D) -> bool: return float((m.material_override as ShaderMaterial).get_shader_parameter("emit")) > 0.5)
	t.eq(lit, [false, false, true, false, false, false], "the bright label is the notch E would be paid")
	# The bright label goes out with the offer: E is paid it while the crate hangs and while a call runs, and not after.
	for x: Array in [["up", 5.0, 3], ["call", 2.9, 3], ["call", 3.1, 0], ["shut", 0.1, 0], ["climb", 0.1, 0], ["slip", 0.1, 0]]:
		v.frame([EAST, "hoist", x[0], 0.0, [3, 8, 8, 0, 0, 0, 0, 0, 0]], [], x[1], 0.02)
		var bright: Array = range(6).filter(func(i: int) -> bool: return float((v.labels[i].material_override as ShaderMaterial).get_shader_parameter("emit")) > 0.5)
		t.eq(bright, [] if int(x[2]) == 0 else [int(x[2]) - 1], "%s, %.1f s in: the bright label" % [x[0], x[1]])
	# One bright board of odds: the haul an F would start, or has started, between the crate's notch and the next. None
	# once the haul is drawn, the same for a climb and a slip, and none at the top.
	for k in 6:
		var below := HoistView.REST if k == 0 else HoistView.HEIGHTS[k - 1]
		t.check(v.odds[k].position.y > below + 0.05 and v.odds[k].position.y < HoistView.HEIGHTS[k] - 0.05, "haul %d's odds stand between its two notches" % (k + 1))
	for x: Array in [["idle", 0, 0], ["call", 0, 0], ["up", 1, 1], ["call", 3, 3], ["shut", 3, 3], ["up", 5, 5], ["climb", 3, -1], ["slip", 3, -1], ["down", 3, -1], ["up", 6, -1]]:
		v.frame([EAST, "hoist", x[0], 0.0, [x[1], 8, 8, 0, 0, 0, 0, 0, 0]], [], 0.1, 0.02)
		var on: Array = range(6).filter(func(i: int) -> bool: return v.next_odds.visible and v.next_haul == i + 1 and absf(v.next_odds.position.y - v.odds[i].position.y) < 1e-4)
		t.eq(on, [] if int(x[2]) < 0 else [x[2]], "%s at notch %d: the bright odds are the next haul's" % [x[0], x[1]])
	for i in 8:
		for j in i:
			var a := HoistView.TAGS[i]
			var b := HoistView.TAGS[j]
			t.check(Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() > 0.2, "tags %d and %d are told apart" % [i, j])
	v.free()

## The winch turns with the crate and only with it.
func _check_the_winch(t: T) -> void:
	var early := HoistView.new()
	early.build([], {"cfg": cfg()})
	var n := [2, 8, 0, 0, 0, 0, 0, 0, 0]
	# One notch up is one full turn, the grip over the top towards the crate (-x here); a slip spins it back.
	t.check(absf(HoistView.turn_of(HoistView.HEIGHTS[3]) - HoistView.turn_of(HoistView.HEIGHTS[2]) - TAU) < 1e-5, "a notch is a full turn")
	early.frame([EAST, "hoist", "climb", 0.0, n], [], 0.0, 0.02)
	t.check(grip(early).distance_to(Vector3.UP) < 1e-3, "the grip is at the top at a notch (%s)" % str(grip(early)))
	early.frame([EAST, "hoist", "climb", 0.0, n], [], 0.25, 0.02)
	t.check(grip(early).x < -0.05 and grip(early).y > 0.0, "a climb takes the grip from the top towards the crate (%s)" % str(grip(early)))
	early.frame([EAST, "hoist", "slip", 0.0, n], [], 0.9, 0.02)
	var turn := HoistView.turn_of(early.foot)
	early.frame([EAST, "hoist", "slip", 0.0, n], [], 0.95, 0.02)
	t.check(HoistView.turn_of(early.foot) < turn - 0.3 and grip(early).distance_to(Vector3.UP.rotated(Vector3.BACK, HoistView.turn_of(early.foot))) < 1e-3, "a slip spins it backwards with the fall")
	# It hangs still while the crate does: up at a notch, and all through a call and its shutting.
	early.frame([EAST, "hoist", "up", 0.0, n], [], 0.0, 0.02)
	var still := grip(early)
	var moved := 0
	for state: String in ["up", "call", "shut"]:
		for k in 60:
			early.frame([EAST, "hoist", state, 0.0, n], [], 0.05 * k, 0.05)
			moved += 0 if grip(early).distance_to(still) < 1e-6 else 1
	t.eq(moved, 0, "the winch moves nowhere while the crate hangs")
	# A screen that comes to it in the middle of a fall has it where the others do.
	var late := HoistView.new()
	late.build([], {"cfg": cfg()})
	for x: float in [0.1, 0.5, 0.8, 1.4]:
		early.frame([EAST, "hoist", "slip", 0.0, n], [], x, 0.02)
		late.frame([EAST, "hoist", "slip", 0.0, n], [], x, 0.02)
		t.check(grip(early).distance_to(grip(late)) < 1e-6, "%.1f s into a slip a late screen's winch is at the same angle" % x)
		late.free()
		late = HoistView.new()
		late.build([], {"cfg": cfg()})
	late.free()
	early.free()

## The pointer at the crate's foot (0.39 m to the player's right) passes every notch: nothing of the view's own, tags on
## every peg among it, is in its way. (The frame stands all round it; test_nothing_goes_through_anything has its faces.)
func test_the_pointer_passes_freely(t: T) -> void:
	var v := HoistView.new()
	v.build([], {"cfg": cfg()})
	v.set_me("p0")
	var hits := PackedStringArray()
	var way := AABB(Vector3(-0.39, 0.5, -HoistView.FRAME_D - 0.1), Vector3(0.39 - HoistView.CRATE.x * 0.5 - 0.02, 2.1, HoistView.FRAME_D + 0.1))
	for notch in range(1, 7):
		var n: Array = [0]
		for i in 8:
			n.append(notch)
		for mine in 8:
			v.frame([EAST, "hoist", "down", 0.0, n], [[1, "p0", EAST, "hoist", 10, "open", 0.0, [mine], "", 0, -1.0]], 9.0, 0.02)
			for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
				if mi.visible and not v.crate.is_ancestor_of(mi) and not mi.get_parent().name == &"Frame" and way.intersects(_box_in(mi, v)):
					hits.append("%s %s" % [mi.name, str(_box_in(mi, v))])
	t.eq(hits.size(), 0, "nothing stands in the pointer's way from the lowest notch to the top (%s)" % ", ".join(hits.slice(0, 3)))
	v.free()

## A drawn piece as its faces are: [name, its corners, its edges as pairs of corners, its triangles to cast at], in `top`'s frame.
static func _solid(mi: MeshInstance3D, top: Node3D) -> Dictionary:
	var xf := Transform3D.IDENTITY
	var node: Node = mi
	while node != top:
		xf = (node as Node3D).transform * xf
		node = node.get_parent()
	var corners := PackedVector3Array()
	var edges := PackedVector3Array()
	var seen := {}
	var faces := xf * mi.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		for k in 3:
			var a := faces[i + k]
			var b := faces[i + (k + 1) % 3]
			if not seen.has(a):
				seen[a] = true
				corners.append(a)
			var key := [a, b] if a < b else [b, a]
			if not seen.has(key):
				seen[key] = true
				edges.append(a)
				edges.append(b)
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	return {"name": str(mi.name) if mi.get_parent() == top else str(mi.get_parent().name), "corners": corners, "edges": edges, "tm": tm,
		"box": AABB(corners[0], Vector3.ZERO).merge(xf * mi.mesh.get_aabb())}

## Where the faces of `a`, moved by `m`, go through those of `b`: points in `b`'s frame.
static func _crossings(a: Dictionary, m: Transform3D, b: Dictionary) -> Array:
	var out: Array = []
	if not (m * (a["box"] as AABB)).intersects((b["box"] as AABB).grow(0.001)):
		return out
	var back := m.affine_inverse()
	for turn: Array in [[a, m, b, Transform3D.IDENTITY], [b, back, a, m]]:
		var edges: PackedVector3Array = turn[1] * (turn[0]["edges"] as PackedVector3Array)
		var into := (turn[2]["box"] as AABB).grow(0.001)
		var tm: TriangleMesh = turn[2]["tm"]
		for i in range(0, edges.size(), 2):
			if into.intersects_segment(edges[i], edges[i + 1]) or into.has_point(edges[i]):
				var hit := tm.intersect_segment(edges[i], edges[i + 1])
				if not hit.is_empty():
					out.append((turn[3] as Transform3D) * (hit["position"] as Vector3))
	return out

static func _say(hits: Dictionary) -> String:
	var out := PackedStringArray()
	for k: String in hits:
		out.append("%s: %d, one at %s" % [k, hits[k][0], str(hits[k][1])])
	return "; ".join(out)

static func _add(hits: Dictionary, key: String, at: Vector3) -> void:
	hits[key] = [int((hits.get(key, [0]) as Array)[0]) + 1, at]

## With the real models, face by face: the crate with its pointer and the riders' tags on its whole way up and down, and
## the winch all the way round, go through nothing of the frame, the well's curb, the labels, the pegs or the tags on them.
func test_nothing_goes_through_anything(t: T) -> void:
	for what: String in ["frame", "crate", "link", "tag", "pit", "winch"]:
		t.check(ResourceLoader.exists(HoistView.DIR + what + ".glb"), "the %s's model is there" % what)
	var v := HoistView.new()
	v.build([], {"cfg": cfg()})
	v.set_me("p0")
	var low := HoistView.REST
	var high := HoistView.HEIGHTS[-1]
	var hits := {}
	var draw := func(codes: Array, mine: int) -> void:
		v.frame([EAST, "hoist", "idle", 0.0, [0] + codes], [[1, "p0", EAST, "hoist", 10, "open", 0.0, [mine], "", 0, -1.0]], 0.0, 0.02)
	# What moves up and down: the crate at rest, and every rider's tag, once with each half of them the big one's size.
	var movers: Array = []
	draw.call([8, 8, 8, 8, 8, 8, 8, 8], 0)
	movers.append(_solid(v.crate.find_child("Crate", false, false).get_child(0), v))
	for mine: int in [0, 7]:
		draw.call([8, 8, 8, 8, 8, 8, 8, 8], mine)
		for i in 8:
			movers.append(_solid(v.tags[i], v))
	# What stands: everything else but the winch; and on every peg, every seat's tag, each as its rider sees it.
	var still: Array = []
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if not v.crate.is_ancestor_of(mi) and not v.winch.is_ancestor_of(mi) and not mi in v.tags:
			still.append(_solid(mi, v))
	for notch in range(1, 7):
		for mine: int in [0, 7]:
			draw.call([notch, notch, notch, notch, notch, notch, notch, notch], mine)
			for i in 8:
				still.append(_solid(v.tags[i], v))
	t.check(still.size() > 100, "%d standing pieces" % still.size())
	# Every corner's whole way at once, both ways, hanging straight and at either end of the shiver.
	var hook := Vector3(0, low + HoistView.CRATE.y, HoistView.CRATE_Z)
	var way := Vector3(0, high - low, 0)
	for tilt: float in [0.0, -0.012, 0.012]:
		var swing := Transform3D(Basis(Vector3.BACK, tilt), hook) * Transform3D(Basis.IDENTITY, -hook)
		for m: Dictionary in movers:
			var swept := swing * (m["box"] as AABB)
			swept.size += way
			for s: Dictionary in still:
				if not swept.intersects(s["box"]):
					continue
				for c: Vector3 in m["corners"]:
					var from := swing * c
					var hit := (s["tm"] as TriangleMesh).intersect_segment(from, from + way)
					# (The crate sinks through the well's black bottom, at the floor.)
					if not hit.is_empty() and (hit["position"] as Vector3).y < 0.02:
						hit = (s["tm"] as TriangleMesh).intersect_segment(from + Vector3.UP * maxf(0.0, 0.02 - from.y), from + way)
					if not hit.is_empty():
						_add(hits, "%s up through %s" % [m["name"], s["name"]], hit["position"])
				var back := swing.affine_inverse()
				for c: Vector3 in s["corners"]:
					if c.y > 0.02 and swept.grow(0.001).has_point(c) and not (m["tm"] as TriangleMesh).intersect_segment(back * c, back * (c - way)).is_empty():
						_add(hits, "%s in the way of %s" % [s["name"], m["name"]], c)
	# And edge against edge, at heights all the way.
	var steps := 24 if t.quick else 245
	for k in steps + 1:
		var m := Transform3D(Basis.IDENTITY, way * float(k) / float(steps))
		for a: Dictionary in movers:
			for s: Dictionary in still:
				for at: Vector3 in _crossings(a, m, s):
					if at.y > 0.02:
						_add(hits, "%s through %s" % [a["name"], s["name"]], at)
	t.eq(_say(hits), "", "the crate, its pointer and the riders' tags pass everything")
	# The riders' tags and the crate that carries them.
	var on := {}
	for m: Dictionary in movers.slice(1):
		for at: Vector3 in _crossings(m, Transform3D.IDENTITY, movers[0]):
			_add(on, "%s through the crate" % m["name"], at)
	t.eq(_say(on), "", "the riders' tags hang clear of the crate and its sling")
	# Tags beside each other, riding or on one peg: the first eight of each, where the first seat's is the big one, and the next.
	var close := {}
	var hung: Array = [movers.slice(1, 9), movers.slice(9, 17)]
	for k in range(still.size() - 96, still.size(), 8):
		hung.append(still.slice(k, k + 8))
	for row: Array in hung:
		for i in 8:
			for j in i:
				for at: Vector3 in _crossings(row[i], Transform3D.IDENTITY, row[j]):
					_add(close, "%s through %s" % [row[i]["name"], row[j]["name"]], at)
	t.eq(_say(close), "", "no tag goes through its neighbour")
	# The winch, all the way round. It runs in its bearings and its cable leaves the drum: those are touched, close to the shaft.
	var turned := {}
	var wheel := _solid(v.winch.get_child(0), v)
	var shaft := Transform3D(Basis.IDENTITY, HoistView.WINCH_AT)
	var teeth := 0
	var round_ := 24 if t.quick else 180
	for k in round_:
		var m := shaft * Transform3D(Basis(Vector3.BACK, TAU * (float(k) + 0.37) / float(round_)), Vector3.ZERO) * shaft.affine_inverse()
		for s: Dictionary in still:
			for at: Vector3 in _crossings(wheel, m, s):
				var off := Vector2(at.x - HoistView.WINCH_AT.x, at.y - HoistView.WINCH_AT.y)
				# The pawl over the toothed wheel: its tip reaches among the teeth, no deeper than a tooth's own height.
				if off.y > 0.0 and off.length() > 0.158 and off.length() < 0.17 and absf(at.z + 0.814) < 0.01:
					teeth += 1
				elif off.length() > 0.066:
					_add(turned, "the winch through %s" % s["name"], at)
		t.check((m * (wheel["box"] as AABB)).position.x > 0.0, "the winch is on its own side")
	t.eq(_say(turned), "", "the winch and its crank pass everything as they turn")
	var reach := 0.0
	for c: Vector3 in wheel["corners"]:
		reach = maxf(reach, Vector2(c.x - HoistView.WINCH_AT.x, c.y - HoistView.WINCH_AT.y).length())
	var right := 0.0
	for m: Dictionary in movers:
		right = maxf(right, (m["box"] as AABB).end.x)
	t.note("the pawl's tip among the teeth: %d touches in %d angles" % [teeth, round_])
	t.note("the crank reaches %.3f from its shaft; from it to the crate's side %.3f m" % [reach, HoistView.WINCH_AT.x - reach - right])
	t.check(HoistView.WINCH_AT.x - reach > right + 0.03, "and never come near the crate")
	v.free()

## What the machine costs a frame, beside the three others: pieces drawn (one draw each) and their triangles.
func test_what_it_costs_to_draw(t: T) -> void:
	var note := {}
	for name_: StringName in [&"payroll", &"twenty_one", &"wheel", &"hoist"]:
		var v: Node3D = Registry.make(name_)
		v.build([], {"cfg": Recreation.cfg(name_)})
		if v is HoistView:
			v.frame([EAST, "hoist", "idle", 0.0, [0, 8, 8, 8, 8, 8, 8, 8, 8]], [], 0.0, 0.02)
		var got := [0, 0, 0]
		for n: Node in v.find_children("*", "", true, false):
			var tris := 0
			var draws := 0
			if n is MeshInstance3D and (n as MeshInstance3D).visible and (n as MeshInstance3D).mesh != null:
				draws = (n as MeshInstance3D).mesh.get_surface_count()
				tris = (n as MeshInstance3D).mesh.get_faces().size() / 3
			elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
				var mm := (n as MultiMeshInstance3D).multimesh
				draws = mm.mesh.get_surface_count()
				tris = mm.mesh.get_faces().size() / 3 * (mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count)
			got = [got[0] + 1, got[1] + draws, got[2] + tris]
		note[str(name_)] = got
		v.free()
	t.note("[nodes, draws, triangles] of each machine, the hoist with eight tags and its whole chain: %s" % str(note))
	var mine: Array = note["hoist"]
	t.check(int(mine[0]) <= 40 and int(mine[1]) <= 34, "the hoist is at most 40 nodes and 34 draws (%s)" % str(mine))
	t.check(int(mine[2]) > 1000 and int(mine[2]) <= 22000, "and 22 thousand triangles")

func test_the_sounds_are_in_band(t: T) -> void:
	for s: String in HoistView.SOUNDS:
		var path: String = HoistView.SOUNDS[s]
		t.check(ResourceLoader.exists(path), "%s: %s is a file the game already has" % [s, path])
		var st: AudioStream = load(path)
		if st is AudioStreamWAV:
			var m := KindView.measure(st)
			t.check(KindView.in_band(m, &"scare" if s == "crash" else &"effect"), "%s sits in its band (%s)" % [s, str(m)])
	# A slip sounds as a climb does until it shows: the same first ratchet, at the same moment.
	var v := HoistView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.build([], {"cfg": cfg()})
	var heard: Array = []
	for state: String in ["climb", "slip"]:
		v._heard.clear()
		var row: Array = []
		for j in 17:
			var had := v._heard.size()
			v.frame([EAST, "hoist", state, 5.0, [2, 8, 0, 0, 0, 0, 0, 0, 0]], [], 5.0 + 0.02 * j, 0.02)
			for x: String in v._heard.keys().slice(had):
				row.append([j, x])
		heard.append(row)
	t.check((heard[0] as Array).size() == 1 and heard[0] == heard[1], "until the crate falls the two sound the same (%s)" % str(heard))
	v.free()
	t.check(HoistView.CRASH_DB <= -3.0, "the crash is turned down under the voice's level (its file is about the voice's)")

# ---------------------------------------------------------------------------------------------
# 7. Off, and the switch.

static func _rules_as_started(on: Array[String], off: Array[String]) -> HostRules:
	var names := TestRec.init_names()
	var args: Array = [false, 1, []]
	for k in range(3, names.size()):
		args.append(names[k] in ["days_", "recreation_"])
	HostRules.test_on = on
	HostRules.test_off = off
	var r: HostRules = HostRules.new.callv(args)
	HostRules.test_on = [] as Array[String]
	HostRules.test_off = [] as Array[String]
	r.rec_secret = TestRec.SECRET
	return r

## Every node under `n` with its place, as text.
static func _drawn(n: Node, out: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	for c in n.get_children():
		if c is Node3D:
			out.append("%s %s %s" % [c.get_class(), str((c as Node3D).transform), str((c as MeshInstance3D).mesh.get_aabb()) if c is MeshInstance3D and (c as MeshInstance3D).mesh != null else ""])
		_drawn(c, out)
	return out

func test_off_nothing_changes(t: T) -> void:
	var off := _rules_as_started([], [])
	var on := _rules_as_started(["hoist"], [])
	t.eq(off.rec_bays, [], "off unless started with hoist=1: the data's bays stand")
	t.eq(on.rec_bays, ["payroll", "twenty_one", "wheel", "hoist"], "hoist=1 adds the fourth and leaves the three")
	t.eq(_rules_as_started(["hoist"], ["wheel"]).rec_bays, ["payroll", "twenty_one", "", "hoist"], "with wheel=0 beside it too")
	t.check(FileAccess.get_file_as_string("res://net/host_rules.gd").contains("return test_on.has(\"hoist\") or _arg_on(\"hoist\")"), "hoist=1 is the switch")
	t.check(not Recreation.data_bays().has(&"hoist") and not (Recreation.data()["machines"] as Dictionary).has("hoist"), "the data names it for no bay")
	var rig := TestRec.DayRigLib.DayRig.new("hoist-off", TestRec.IDS, true, off.deck)
	rig.until_event("rodeUp", 300.0)
	rig.until(func(s: Run.RunState) -> bool: return s.phase != &"arriving", 10.0)
	var so := off.prepare(rig.st)
	var sn := on.prepare(rig.st)
	t.eq((so.recreation as Recreation.RecState).bays.size(), 3, "off: three bays")
	var bo: Dictionary = Recreation.block(so)
	var bn: Dictionary = Recreation.block(sn)
	t.check(not JSON.stringify(Protocol.enc_rec(bo)).contains("hoist"), "off: nothing of it on the wire")
	t.eq((bn["bays"] as Array).size(), 4, "on: four")
	bn["bays"] = (bn["bays"] as Array).slice(0, 3)
	t.eq(JSON.stringify(Protocol.enc_rec(bn)), JSON.stringify(Protocol.enc_rec(bo)), "but for that bay the two blocks are the same")
	# A stake where the bay would be, and the same evening either way.
	var ins: Array[Run.PlayerInput] = []
	var i := Run.PlayerInput.make("p0", at_hoist(0), 1.65, 0.0, 0.0, 90.0, 70.0)
	i.inv_op = &"stake"
	i.inv_arg = 10
	ins.append(i)
	t.eq(str(TestRec.of_type(off.step(so, ins, DT).events, "recRefused")[0]["why"]), "bay", "off: there is nothing to stake at by the east wall")
	# The drawn room: the hoist's bay is laid only for a block that has it.
	var made := _room()
	var plain := _drawn(made[0])
	var rv := RecView.new()
	rv.update(made[0], made[1], bo, _me_at_spot(), "p0", so.t, 0.016)
	var pv: PrisonView = made[1]
	t.eq([pv.rec_bay_origins.size(), pv.rec_lights.size(), pv.rec_plates.size(), rv.views.size(), rv.bay_here, rv.prompt], [3, 5, 3, 3, -1, ""], "off: three bays, their lamps and plates, and nothing to press by the east wall")
	var with_three := _drawn(made[0])
	var made2 := _room()
	t.eq(_drawn(made2[0]), plain, "the room as built is the same, whatever the switch")
	var rv2 := RecView.new()
	rv2.update(made2[0], made2[1], Recreation.block(sn), _me_at_spot(), "p0", sn.t, 0.016)
	var pv2: PrisonView = made2[1]
	t.eq([pv2.rec_bay_origins.size(), pv2.rec_plates.size(), rv2.views.has(EAST), rv2.bay_here], [4, 4, true, EAST], "on: the fourth bay, its plate and its machine")
	var with_four := _drawn(made2[0])
	var kept := 0
	for line in with_three:
		kept += 1 if with_four.has(line) else 0
	t.check(kept == with_three.size() and with_four.size() > with_three.size() + 20, "on: everything of the other three bays is where it was (%d of %d)" % [kept, with_three.size()])
	t.check(rv2.views[EAST].global_transform.origin.distance_to(Vector3(39.93, 0, Prison.REC_EAST_Z_M)) < 1e-4, "it stands on the east wall")
	t.check((rv2.views[EAST].global_transform.basis * Vector3(0, 0, -1)).distance_to(Vector3(-1, 0, 0)) < 1e-4, "facing west")
	pv2.set_lights_out(true)
	t.check(not pv2.lamp_meshes[-1].visible, "its lamp goes dark with the others at lights out")
	made[0].free()
	made2[0].free()

func test_it_is_on_where_it_should_be(t: T) -> void:
	# Playing alone, as the game starts it (client/main.gd): on, and out with hoist=0. Without the Recreation Room, none.
	var saved := Session.deck
	Session.deck = Places.FULL
	for off: String in ["", "hoist", "recreation", "wheel"]:
		HostRules.test_off = [off] as Array[String]
		var room := LocalRoom.new()
		room.open_local("hoist-alone-%s" % off, "ANA", false)
		room.start_run()
		var bays := room.rules.rec_bays.duplicate()
		HostRules.test_off = [] as Array[String]
		var want: Array = {"": ["payroll", "twenty_one", "wheel", "hoist"], "hoist": [], "recreation": [], "wheel": ["payroll", "twenty_one", "", "hoist"]}[off]
		t.eq(bays, want, "alone%s" % ("" if off == "" else ", started with %s=0" % off))
		room.rules.add_hoist()
		t.eq(room.rules.rec_bays.count("hoist"), 0 if off == "recreation" else 1, "never twice, and never without the room")
		room.leave()
	Session.deck = saved
	# The home server's start line.
	var line := ""
	for l: String in FileAccess.get_file_as_string("res://server/run-on-host.sh").split("\n"):
		if l.contains(" going-down-server "):
			line = l
	t.check(line.contains(" hoist=1 "), "the home server starts with hoist=1 (%s)" % line.right(80))

func test_the_look_runs_haul_hook(t: T) -> void:
	# The look runs' `hoistnext climb | slip`, on the player's own room only.
	var h := home("hoist-look")
	var rules: HostRules = h[0]
	var who := bodies(TestRec.IDS)
	var room := LocalRoom.new()
	t.eq(room.test_hoist_next(true), {"ok": false}, "nothing to do before a run")
	for climb: bool in [true, false]:
		var rig := NetRig.new("hoist-look-%s" % climb, rules, TestRec.tick(rules, h[1], who, {"p0": ["stake", 10]}).state, who, {}, 0.0)
		room.host = rig.host
		t.eq(room.test_hoist_next(climb), {"ok": true, "notch": 1}, "the next haul is told what to do")
		t.eq(state_of(haul(rules, rig.host.state, who, "p0")[0]), "up" if climb else "slip", "and does it")
	room.host = null
	t.check(FileAccess.get_file_as_string("res://server/room.gd").find("hoist_next") < 0 and FileAccess.get_file_as_string("res://net/host.gd").find("hoist_next") < 0, "no real room has the hook")
