# G1, the Recreation Room's base after the mechanics judge (its findings M1 to M5 and S1 to S3):
#   M1 a dropped connection mid-play loses neither the stake nor a decided win from the save (the real server room, a
#      real leave and a rejoin with the save the player holds);
#   M2 leaving mid-hand closes the play as lights out does (the machine's own rule first): never better than staying;
#   M3 the house secret: from the welcome alone no client predicts the results; the secret is in no message;
#   M4 the plate check: exact enumeration for a machine of rolls (the judge's lying tables red on every seed), a
#      million plays within 0.5 for a game played by choice, which must print PLAYED WELL;
#   M5 the contract's guards: whole-fraction pays, money fields only through the ask, a draw decided in its own call,
#      "n" cut to 16, a shared draw with stakes closed and several seats, act codes to 63, max_pay;
#   S1 the award over the whole night; S2 a refused first stake fixes nothing; S3 no stakes in the morning wake.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Prison = preload("res://sim/prison.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Shop = preload("res://sim/shop.gd")
const Rng = preload("res://sim/rng.gd")
const HostRules = preload("res://net/host_rules.gd")
const Host = preload("res://net/host.gd")
const Transport = preload("res://net/transport.gd")
const Protocol = preload("res://net/protocol.gd")
const Profiles = preload("res://net/profiles.gd")
const Save = preload("res://net/save_slip.gd")
const WsServer = preload("res://net/ws_server.gd")
const Room = preload("res://server/room.gd")
const Recreation = preload("res://sim/recreation.gd")
const Coin = preload("res://sim/recreation/coin.gd")
const Machine = preload("res://sim/recreation/machine.gd")
const Ask = preload("res://sim/recreation/ask.gd")
const TR = preload("res://tests/test_recreation.gd")

## Waits for act 0 to flip (act 1 doubles first); its lights_out stands and loses (a hand of 16 against a 10).
class HandCoin extends Coin:
	func machine_name() -> StringName:
		return &"hand_coin"
	func plate(cfg: Dictionary) -> Dictionary:
		var p := super.plate(cfg)
		p["played_well"] = true
		return p
	func outcomes(_cfg: Dictionary) -> Array:
		return []
	func begin(_p: Dictionary, _a: Machine.Ask) -> void:
		pass
	func act(play: Dictionary, action: int, ask: Machine.Ask) -> void:
		if action == 1:
			ask.raise(play, int(play["stake"]))
		if action == 0 or action == 1:
			super.begin(play, ask)
	func lights_out(play: Dictionary, ask: Machine.Ask) -> void:
		ask.decide(play, "tails", 0, ask.t)
	func auto(_play: Dictionary, _cfg: Dictionary) -> int:
		return 0

## The judge's slot-like table, with its outcome space declared: prints `printed` (in 6000ths), plays `real`.
class Table extends Machine:
	const DEN := 6000
	var printed: Array = []
	var real: Array = []
	var pays: Array = [100, 10, 3, 2, 0]
	func machine_name() -> StringName:
		return &"table"
	func plate(_c: Dictionary) -> Dictionary:
		var lines := []
		for i in printed.size():
			lines.append({"id": "l%d" % i, "text": "L%d" % i, "in": [int(printed[i]), DEN], "pays": int(pays[i])})
		return {"title": "T", "stakes": [5, 10, 20], "returns": 94, "lines": lines}
	func outcomes(_c: Dictionary) -> Array:
		return [["spin", 0, DEN - 1]]
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		var r := ask.roll(play, "spin", 0, DEN - 1)
		var acc := 0
		for i in real.size():
			acc += int(real[i])
			if r < acc:
				ask.decide(play, "l%d" % i, int(play["stake"]) * int(pays[i]), ask.t + 1.0)
				return

static func table(real: Array) -> Table:
	var m := Table.new()
	m.printed = [12, 120, 600, 720, 4548]
	m.real = real
	return m

## The coin played by choice (no outcome space; PLAYED WELL), honest or printing 96.
class ChoiceCoin extends Coin:
	var lie := false
	func machine_name() -> StringName:
		return &"choice_coin"
	func outcomes(_cfg: Dictionary) -> Array:
		return []
	func plate(cfg: Dictionary) -> Dictionary:
		var p := super.plate(cfg)
		p["played_well"] = true
		if lie:
			p["lines"][0]["in"] = [48, 100]
			p["lines"][1]["in"] = [52, 100]
			p["returns"] = 96
		return p

## Heads pays 5 for 2 (47 in 125): the stakes must be even.
class FracCoin extends Coin:
	func machine_name() -> StringName:
		return &"frac_coin"
	func plate(cfg: Dictionary) -> Dictionary:
		return {"title": "HALF", "stakes": cfg.get("stakes", [2, 4]), "returns": 94, "lines": [
			{"id": "heads", "text": "HEADS", "in": [47, 125], "pays": [5, 2]},
			{"id": "tails", "text": "TAILS", "in": [78, 125], "pays": 0}]}
	func outcomes(_cfg: Dictionary) -> Array:
		return [["flip", 0, 124]]
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		var heads := ask.roll(play, "flip", 0, 124) < 47
		ask.decide(play, "heads" if heads else "tails", int(play["stake"]) * 5 / 2 if heads else 0, ask.t + 1.0)

## Decides tails, then writes a pay of 999 and a stake of 1 by hand, and 20 numbers into n.
class CheatCoin extends Coin:
	func machine_name() -> StringName:
		return &"cheat_coin"
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		ask.decide(play, "tails", 0, ask.t + 1.0)
		play["pay"] = 999
		play["stake"] = 1
		var n := []
		for i in 20:
			n.append(i)
		play["n"] = n

## Rolls at the stake and shows it, decides only on act 0: a draw before deciding.
class PeekCoin extends Coin:
	func machine_name() -> StringName:
		return &"peek_coin"
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		play["n"] = [ask.roll(play, "flip", 0, 99)]
	func act(play: Dictionary, action: int, ask: Machine.Ask) -> void:
		if action == 0:
			super.begin(play, ask)

## A shared spin: any player's act 0 pulls; the bay closes its stakes, draws once from the lowest play's seed and
## decides every play riding on it; stakes open again once nothing is open.
class SpinCoin extends Coin:
	func machine_name() -> StringName:
		return &"spin_coin"
	func seats(_cfg: Dictionary) -> int:
		return 4
	func begin(_p: Dictionary, _a: Machine.Ask) -> void:
		pass
	func act(play: Dictionary, action: int, _ask: Machine.Ask) -> void:
		if action == 0:
			play["k"]["pull"] = true
	func outcomes(_cfg: Dictionary) -> Array:
		return [["spin", 0, 99]]
	func bay_step(bay: Dictionary, plays: Array, _t: float, ask: Machine.Ask) -> void:
		if plays.is_empty():
			ask.open_stakes(bay)
			return
		var pulled := false
		for p: Dictionary in plays:
			pulled = pulled or bool(p["k"].get("pull", false))
		if not pulled:
			return
		ask.close_stakes(bay)
		var r := ask.roll_shared(plays, "spin", 0, 99)
		bay["n"] = [r]
		for p: Dictionary in plays:
			var heads := r < 47
			ask.decide(p, "heads" if heads else "tails", int(p["stake"]) * 2 if heads else 0, ask.t + 2.0)
	func auto(_play: Dictionary, _cfg: Dictionary) -> int:
		return 0

static func _register() -> void:
	for m: Machine in [HandCoin.new(), ChoiceCoin.new(), FracCoin.new(), CheatCoin.new(), PeekCoin.new(), SpinCoin.new()]:
		Recreation._machines[m.machine_name()] = m

static func _gone(s0: Run.RunState, id: String) -> Run.RunState:
	var s := s0.copy()
	var ps: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		if np.id == id:
			np.status = &"leftBehind"
		ps.append(np)
	s.players = ps
	return s

# ---------------------------------------------------------------------------------------------
# M1. A dropped connection, through the real server room.

## A socket server that sends into a list.
class FakeWs extends WsServer:
	var sent: Array = []
	func _init() -> void:
		super._init("x", true, func(_l: String) -> void: pass)
	func send(id: String, text: String) -> void:
		sent.append([id, text])
	func kick(_id: String, _code: int, _reason: String) -> void:
		pass
	func profile_line(id: String) -> String:
		var line := ""
		for m: Array in sent:
			if str(m[0]) == id and str(m[1]).begins_with("m|"):
				var p: Variant = JSON.parse_string(str(m[1]).substr(2))
				if p is Dictionary and str(p.get("t", "")) == "profile":
					line = str(p["line"])
		return line

static func _key() -> PackedByteArray:
	var key := PackedByteArray()
	for i in 32:
		key.append(i * 3 + 11)
	return key

## A room with Ann and Bo, Bo's save holding 200; the run swapped to the crew at home with the room. Returns
## [room, ws, rules (the test's, for staking), Bo's save number].
static func _room(seed: String, bays: Array) -> Array:
	var ws := FakeWs.new()
	var room := Room.new(ws, func(_l: String) -> void: pass)
	room.enable_stamped_profiles(_key())
	var lines := {}
	for id: String in ["a", "b"]:
		var f := Save.fresh(("%016d" % (1 if id == "a" else 2)))
		f.credits = 200
		lines[id] = Save.seal(f, _key())
	ws.events.append({"kind": "joined", "id": "a", "name": "Ann"})
	ws.events.append({"kind": "joined", "id": "b", "name": "Bo"})
	for id: String in ["a", "b"]:
		ws.events.append({"kind": "message", "id": id, "data": "m|" + JSON.stringify({"t": "profile", "line": lines[id]})})
	room.update(0.0)
	room.ready = {"a": 0.0, "b": 0.0}
	room._start(0.05)
	var h := TR.home(seed, {"a": 200, "b": 200}, bays, ["a", "b"] as Array[String])
	room.host.state = h[1]
	room.host.place_player("b", TR.at_bay(0))
	room.host.place_player("a", TR.at_door())
	return [room, ws, h[0], "%016d" % 2]

static func _leave_and_back(t: T, seed: String, bays: Array, what: String) -> void:
	var rr := _room(seed, bays)
	var room: Room = rr[0]
	var ws: FakeWs = rr[1]
	var rules: HostRules = rr[2]
	var r := TR.tick(rules, room.host.state, {"b": TR.at_bay(0)}, {"b": ["stake", 10]})
	room.host.state = r.state
	room._checkpoint_profiles(r.events)
	var held := ws.profile_line("b")
	var held_credits := int(Save.open(held, _key()).fields.get("credits", -1))
	t.eq(held_credits, 190, "%s: after the stake Bo's client holds a save of 190" % what)
	var decided: Dictionary = Recreation._open_play_of(room.host.state.recreation, "b")
	var due := 200 - 10 + (int(decided["pay"]) if str(decided.get("line", "")) != "" else 10)
	# The connection drops.
	ws.events.append({"kind": "left", "id": "b"})
	var now := 0.1
	for k in 40:
		now += 0.05
		room.update(now)
	var settled := TR.of_type(_logged(room.host), "recSettled")
	t.check(not settled.is_empty() and str(settled[0]["playerId"]) == "b", "%s: the room settled Bo's play after he left (%s)" % [what, str(settled)])
	t.eq(int(room.profiles.latest["%016d" % 2]["credits"]), due, "%s: the save the room keeps for Bo's number holds %d" % [what, due])
	# Bo rejoins the same room with the save he held (190).
	ws.events.append({"kind": "joined", "id": "b2", "name": "Bo"})
	ws.events.append({"kind": "message", "id": "b2", "data": "m|" + JSON.stringify({"t": "profile", "line": held})})
	room.update(now + 0.05)
	var back := room.profiles.apply_for(room.host.state, "b2", "Bo")
	t.eq(TR.credits(back, "b2"), due, "%s: Bo rejoins with %d credits, not the 190 he held" % [what, due])

static func _logged(host: Host) -> Array:
	var out: Array = []
	for le: Host.LoggedEvent in host.event_log:
		out.append(le.e)
	return out

func test_m1_a_dropped_connection_keeps_the_money(t: T) -> void:
	_register()
	_leave_and_back(t, "rec-m1-refund", ["wait_coin", "coin", "coin"], "an undecided play (refunded)")
	_leave_and_back(t, "rec-m1-win", ["coin", "coin", "coin"], "a decided play (paid)")

# ---------------------------------------------------------------------------------------------
# M2.

func test_m2_leaving_is_lights_out(t: T) -> void:
	_register()
	var h := TR.home("rec-m2", {"p0": 200, "p1": 200}, ["hand_coin", "coin", "coin"])
	var rules: HostRules = h[0]
	var s: Run.RunState = TR.tick(rules, h[1], {"p1": TR.at_bay(0)}, {"p1": ["stake", 10]}).state
	t.eq(TR.credits(s, "p1"), 190, "the hand is staked")
	var dark := s.copy()
	dark.lights_out_t = dark.t
	var by_dark := TR.tick(rules, dark, {"p1": TR.at_bay(0)}).state
	var by_leave := TR.tick(rules, _gone(s, "p1"), {}).state
	t.eq(TR.credits(by_dark, "p1"), 190, "lights out: the open hand stands and loses")
	t.eq(TR.credits(by_leave, "p1"), TR.credits(by_dark, "p1"), "leaving mid-hand gives exactly what staying to lights out gives")

# ---------------------------------------------------------------------------------------------
# M3.

func test_m3_no_client_can_work_out_a_result(t: T) -> void:
	var h := TR.home("rec-m3", {"p0": 100000}, ["coin", "coin", "coin"])
	var s: Run.RunState = Run.with_tuning(h[1], {&"rec.allowance_min": 400.0})
	var got := TR.play_many(h[0], s, 0, 10, 30)
	var lines: Array = (got[0].recreation as Recreation.RecState).ledger.map(func(l: Dictionary) -> String: return str(l["line"]))
	t.eq(lines.size(), 30, "thirty plays")
	# Everything a client has: the welcome's seed, the day, its own id, the machine, its play count, and the code.
	var best := 0
	for guess: String in ["rec:%s:%d:p0:coin:%d", "rec:%s::%d:p0:coin:%d"]:
		var same := 0
		for n in range(1, 31):
			var seed := guess % [s.base_seed, s.day_index, n]
			var heads := Rng.make_rng(seed + ":flip").int_in(0, 99) < 47
			if ("heads" if heads else "tails") == lines[n - 1]:
				same += 1
		best = maxi(best, same)
	t.check(best <= 22, "from the welcome alone the best guess matches %d of 30 (chance is about 15; foresight would be 30)" % best)
	# The secret is in no block, event or welcome.
	var secret := (s.recreation as Recreation.RecState).secret
	t.eq(secret, TR.SECRET, "the room's secret is the one the rules were given")
	var net := Transport.MemoryNetwork.new("rec-m3:net")
	var host := Host.new(net.connect_peer("host"), "rec-m3", ["p0", "p1"] as Array[String], 0.0, Callable(h[0], "prepare"), Callable(h[0], "step"))
	host.state = got[0]
	var welcome := Protocol.encode({"type": "welcome", "you": "p0", "seed": host.seed, "playing": true, "evFrom": 0, "world": host.world(true)})
	t.check(not welcome.contains(secret) and not JSON.stringify(Recreation.block(got[0])).contains(secret) and not JSON.stringify(got[1]).contains(secret), "the secret is in no welcome, block or event")
	# Same secret, same plays; another secret, other plays.
	var other := TR.rules_on(["coin", "coin", "coin"])
	other.rec_secret = "another-secret"
	var s2: Run.RunState = Recreation.with_recreation(h[1], ["coin", "coin", "coin"], "another-secret")
	var got2 := TR.play_many(other, Run.with_tuning(s2, {&"rec.allowance_min": 400.0}), 0, 10, 30)
	var lines2: Array = (got2[0].recreation as Recreation.RecState).ledger.map(func(l: Dictionary) -> String: return str(l["line"]))
	t.check(lines2 != lines, "another house secret draws other results")
	# The rooms make a fresh one per room.
	var r1 := TR.rules_on([])
	var r2 := TR.rules_on([])
	r1.rec_secret = ""
	r2.rec_secret = ""
	var home1: Run.RunState = (h[1] as Run.RunState).copy()
	home1.recreation = null
	var a1 := (r1.prepare(home1).recreation as Recreation.RecState).secret
	var home2: Run.RunState = (h[1] as Run.RunState).copy()
	home2.recreation = null
	var a2 := (r2.prepare(home2).recreation as Recreation.RecState).secret
	t.check(a1.length() == 32 and a2.length() == 32 and a1 != a2, "each room's rules make their own 128-bit secret")

# ---------------------------------------------------------------------------------------------
# M4.

func test_m4_the_plate_is_held_exactly(t: T) -> void:
	var coin := Recreation.check_exact(Recreation.machine(&"coin"), Recreation.cfg(&"coin"))
	t.check(bool(coin["ok"]) and absf(float(coin["returns"]) - 94.0) < 1e-9 and int(coin["counts"]["heads"]) == 47, "the coin, enumerated: 47 heads in 100, exactly 94 in 100 (%s)" % str(coin))
	var cases := {"honest (94.0)": [[12, 120, 600, 720, 4548], true], "jackpot 1 in 400 (99.0)": [[15, 120, 600, 720, 4545], false],
		"jackpot 1 in 375 (100.7)": [[16, 120, 600, 720, 4544], false], "two small lies (99.8)": [[15, 120, 600, 745, 4520], false],
		"jackpot 1 in 333 (104)": [[18, 120, 600, 720, 4542], false]}
	for name: String in cases:
		var real: Array = cases[name][0]
		for k in 3:
			var got := Recreation.check_plate(table(real), {}, 20000, "rec-m4-%d" % k)
			t.eq(bool(got["ok"]), bool(cases[name][1]), "the judge's table %s, seed %d: %s" % [name, k, str(got["why"])])
	# Played by choice: a million plays, within 0.5, and PLAYED WELL printed.
	var choice := ChoiceCoin.new()
	var c := Recreation.cfg(&"coin")
	var honest := Recreation.check_plate(choice, c, 1000000 if t.full or not t.quick else 200000, "rec-m4-choice")
	t.check(bool(honest["ok"]), "the coin played by choice holds its plate (%s, returns %.3f)" % [honest["why"], honest["returns"]])
	t.check(Recreation.plate_lines(choice.plate(c))[-1] == "PLAYED WELL, THIS MACHINE RETURNS 94 IN EVERY 100.", "its plate says PLAYED WELL")
	choice.lie = true
	t.check(not bool(Recreation.check_plate(choice, c, 200000, "rec-m4-choice")["ok"]), "printing 96 for it goes red")
	var neither := Recreation.check_plate(WaitNoSpace.new(), c, 1000, "x")
	t.check(not bool(neither["ok"]), "a machine with neither an outcome space nor PLAYED WELL is refused (%s)" % neither["why"])

## A coin that hides its outcome space and does not print PLAYED WELL.
class WaitNoSpace extends Coin:
	func outcomes(_cfg: Dictionary) -> Array:
		return []

# ---------------------------------------------------------------------------------------------
# M5.

func test_m5_the_contracts_guards(t: T) -> void:
	_register()
	# Pays as fractions, whole credits.
	var frac := FracCoin.new()
	t.check(bool(Recreation.check_plate(frac, {}, 20000, "rec-m5-frac")["ok"]), "a line paying 5 for 2 at even stakes holds")
	t.eq(Recreation.plate_lines(frac.plate({}))[2], "HEADS: 47 IN 125. PAYS 5 FOR 2.", "printed as PAYS 5 FOR 2")
	t.check(not bool(Recreation.plate_sums(frac.plate({"stakes": [5]}), {})["ok"]), "a stake of 5 at 5 for 2 is not a whole credit: refused")
	var var_pay := Recreation.machine(&"coin").plate({})
	var_pay["lines"][0]["pays"] = -1
	t.check(not bool(Recreation.plate_sums(var_pay)["ok"]), "a variable pay (-1) is refused")
	# A plate whose sums would hold if -1 were a pay: refused for the -1 alone.
	var sly := {"title": "S", "stakes": [5, 10], "returns": 94, "lines": [{"id": "a", "text": "A", "in": [57, 100], "pays": 2},
		{"id": "b", "text": "B", "in": [20, 100], "pays": -1}, {"id": "c", "text": "C", "in": [23, 100], "pays": 0}]}
	var sly_got := Recreation.plate_sums(sly)
	t.check(not bool(sly_got["ok"]) and str(sly_got["why"]).contains("not a whole n"), "a -1 line is refused even where the sums would hold (%s)" % sly_got["why"])
	t.check(not bool(Recreation.plate_sums(Recreation.machine(&"coin").plate(Recreation.cfg(&"coin")), {"max_pay": 15})["ok"]), "a line past max_pay is refused")
	# Money fields written by hand, and n past 16.
	Ask.capture = true
	Ask.faults.clear()
	var h := TR.home("rec-m5-cheat", {"p0": 100}, ["cheat_coin", "peek_coin", "coin"])
	var rules: HostRules = h[0]
	var r := TR.tick(rules, h[1], {"p0": TR.at_bay(0)}, {"p0": ["stake", 10]})
	var p: Dictionary = Recreation._open_play_of(r.state.recreation, "p0")
	t.check(int(p["stake"]) == 10 and int(p["pay"]) == 0 and (p["n"] as Array).size() == Recreation.N_MAX, "the booked stake and pay stand, n is cut to 16")
	t.check(Ask.faults.size() >= 3, "each is reported as a fault (%s)" % str(Ask.faults))
	var s := r.state
	for k in 40:
		s = TR.tick(rules, s, {"p0": TR.at_bay(0)}).state
	t.eq(TR.credits(s, "p0"), 90, "the pay of 999 written by hand never reached the wallet")
	# A draw before deciding.
	Ask.faults.clear()
	r = TR.tick(rules, s, {"p0": TR.at_bay(1)}, {"p0": ["stake", 5]})
	t.check(Ask.faults.size() == 1 and str(Ask.faults[0]).contains("without deciding"), "a draw left undecided by a machine of rolls is a fault (%s)" % str(Ask.faults))
	Ask.capture = false
	Ask.faults.clear()
	# The wire carries acts 0..63 (the wheel's choices).
	t.eq(Protocol.REC_ACT_MAX, 63, "act codes 0 to 63")
	var msg: Variant = Protocol.decode(Protocol.encode({"type": "input", "seq": 1, "ct": 1.0, "body": Move.Body.make(30.0, 23.4, 0, 0.0), "eye": 1.65, "yaw": 0.0, "pitch": 0.0,
		"hFovDeg": 90.0, "vFovDeg": 70.0, "raised": false, "holdDoors": false, "gait": "walk", "seeing": false, "calls": 0,
		"pickUps": 0, "ackEvent": 0, "ackHt": 0.0, "renderTime": 0.0, "placeAck": 0, "seen": [], "invSel": -1, "invs": 1, "invOp": "act", "invArg": 63}))
	t.check(msg is Dictionary and int(msg["invArg"]) == 63, "act 63 goes up")

func test_m5_a_shared_spin(t: T) -> void:
	_register()
	var spin := SpinCoin.new()
	for seats: int in [1, 2, 4]:
		var got := Recreation.check_plate(spin, Recreation.cfg(&"coin"), 20000, "rec-spin", seats)
		t.check(bool(got["ok"]), "the shared spin holds its plate with %d seats (%s)" % [seats, got["why"]])
	var h := TR.home("rec-spin", {"p0": 100, "p1": 100, "p2": 100}, ["spin_coin", "coin", "coin"], ["p0", "p1", "p2"] as Array[String])
	var rules: HostRules = h[0]
	var s: Run.RunState = TR.tick(rules, h[1], {"p0": TR.at_bay(0), "p1": TR.at_bay(0)}, {"p0": ["stake", 10], "p1": ["stake", 5]}).state
	var r := TR.tick(rules, s, {"p0": TR.at_bay(0), "p1": TR.at_bay(0)}, {"p0": ["act", 0]})
	s = r.state
	var d := TR.of_type(r.events, "recDecided")
	t.eq(d.size(), 2, "one pull decides both stakes riding on it")
	t.check(d.size() == 2 and str(d[0]["line"]) == str(d[1]["line"]), "on the same spin")
	var plays: Array = (s.recreation as Recreation.RecState).plays
	var lowest: Dictionary = plays[0]
	var want := Machine.Ask.draw(str(lowest["seed"]) + ":spin", 0, 99)
	t.eq(int((s.recreation as Recreation.RecState).bays[0]["n"][0]), want, "drawn from the lowest open play's seed")
	var late := TR.tick(rules, s, {"p2": TR.at_bay(0)}, {"p2": ["stake", 5]})
	t.check(TR.of_type(late.events, "recStaked").is_empty() and str(TR.of_type(late.events, "recRefused")[0]["why"]) == "closed", "a third convict cannot ride a spin already drawn (closed)")

# ---------------------------------------------------------------------------------------------
# S1, S2, S3.

func test_s_the_award_the_first_stake_and_the_morning(t: T) -> void:
	_register()
	var h := TR.home("rec-s1", {"p0": 100000, "p1": 100000}, ["coin", "coin", "coin"])
	var s: Run.RunState = Run.with_tuning(h[1], {&"rec.allowance_min": 400.0})
	s = TR.play_many(h[0], s, 0, 10, 30, "p0")[0]
	s = TR.play_many(h[0], s, 1, 5, 2, "p1")[0]
	var b: Dictionary = Recreation.block(s)
	t.eq((b["ledger"] as Array).size(), Recreation.LEDGER_SHOWN, "the block's ledger keeps the newest 24")
	t.eq(Recreation.award_from(b["given"]), Recreation.award(s), "the screen's award is the host's over all 32 plays")
	# S2: 8 credits saved, a stake of 10: refused as too poor, and nothing fixed.
	var h2 := TR.home("rec-s2", {"p0": 8}, ["coin", "coin", "coin"])
	var r := TR.tick(h2[0], h2[1], {"p0": TR.at_bay(0)}, {"p0": ["stake", 10]})
	t.eq(str(TR.of_type(r.events, "recRefused")[0]["why"]), "poor", "refused as poor, not as spent")
	t.check(not (r.state.recreation as Recreation.RecState).allow.has("p0"), "and no cap is stored")
	var rich := r.state.copy()
	var w := rich.wallets.duplicate()
	w["p0"] = Upgrades.UpgradeState.make(600)
	rich.wallets = w
	r = TR.tick(h2[0], rich, {"p0": TR.at_bay(0)}, {"p0": ["stake", 10]})
	t.eq(Recreation.allowance(r.state, "p0")["cap"], 40, "with 600 again the cap is the full 40")
	# S3: the morning wake in the cells.
	var h3 := TR.home("rec-s3", {"p0": 100}, ["coin", "coin", "coin"])
	var wake: Run.RunState = h3[1].copy()
	wake.shop = true
	var sh := Shop.ShopState.new() if wake.shop_state == null else (wake.shop_state as Shop.ShopState).copy()
	sh.wake_until = wake.t + 10.0
	wake.shop_state = sh
	var ins: Array[Run.PlayerInput] = []
	for pl in wake.players:
		var i := Run.PlayerInput.make(pl.id, TR.at_bay(0), 1.65, 0.0, 0.0, 90.0, 70.0)
		if pl.id == "p0":
			i.inv_op = &"stake"
			i.inv_arg = 5
		ins.append(i)
	var ev: Array[Dictionary] = []
	Recreation.step(wake, ins, 0.05, ev)
	t.check(TR.of_type(ev, "recStaked").is_empty() and not TR.of_type(ev, "recRefused").is_empty() and str(TR.of_type(ev, "recRefused")[0]["why"]) == "closed", "no stakes in the morning wake (%s)" % str(ev))

# ---------------------------------------------------------------------------------------------
# Round four (the UX judge): seats, reach along the bay's front line, and what a settle tells the screen.

func test_r4_seats_reach_and_what_a_settle_says(t: T) -> void:
	_register()
	var h := TR.home("rec-r4", {"p0": 200, "p1": 200}, ["wait_coin", "coin", "coin"])
	var rules: HostRules = h[0]
	var r := TR.tick(rules, h[1], {"p0": TR.at_bay(0), "p1": TR.at_bay(0)}, {"p0": ["stake", 5]})
	var s: Run.RunState = r.state
	t.eq(TR.of_type(r.events, "recStaked").size(), 1, "the first convict stakes at the one-seat machine")
	r = TR.tick(rules, s, {"p0": TR.at_bay(0), "p1": TR.at_bay(0)}, {"p1": ["stake", 5]})
	var no := TR.of_type(r.events, "recRefused")
	t.check(no.size() == 1 and str(no[0]["why"]) == "in use" and str(no[0].get("by", "")) == "p0", "a second is refused: in use, by p0 (%s)" % str(no))
	t.eq(TR.credits(r.state, "p1"), 200, "and loses nothing")
	s = r.state
	# Reach: 1 m in front of the bay's corner is at the bay; 1.3 m in front of its middle is not (1.2 m from the line).
	var f := Prison.rec_bay_front(1)
	var corner := Move.Body.make(f.x + Prison.REC_BAY_W_M * 0.5 - 0.1, f.y - 1.0, 0, 0.0)
	r = TR.tick(rules, s, {"p0": TR.at_bay(0), "p1": corner}, {"p1": ["stake", 5]})
	var st := TR.of_type(r.events, "recStaked")
	t.check(st.size() == 1 and int(st[0]["bay"]) == 1, "a stake from the bay's corner (%s)" % str(r.events))
	s = r.state
	var far := Move.Body.make(f.x, f.y - 1.3, 0, 0.0)
	var r_far := TR.tick(rules, h[1], {"p1": far}, {"p1": ["stake", 5]})
	var nf := TR.of_type(r_far.events, "recRefused")
	t.check(nf.size() == 1 and str(nf[0]["why"]) == "bay", "1.3 m in front of the line is out of reach")
	# The coin lands: its settle names the bay and says it closed itself.
	var settled: Array[Dictionary] = []
	for k in 60:
		r = TR.tick(rules, s, {"p0": TR.at_bay(0), "p1": corner})
		s = r.state
		settled.append_array(TR.of_type(r.events, "recSettled"))
		if not settled.is_empty():
			break
	t.check(settled.size() == 1 and int(settled[0]["bay"]) == 1 and str(settled[0]["closed"]) == "", "a landed play's settle names its bay, closed by nothing (%s)" % str(settled))
	# Lights out closes the waiting play: refunded, and the settle says lights out closed it.
	var dark := s.copy()
	dark.lights_out_t = dark.t
	r = TR.tick(rules, dark, {"p0": TR.at_bay(0)})
	var lo := TR.of_type(r.events, "recSettled")
	t.check(lo.size() == 1 and str(lo[0]["how"]) == "refund" and str(lo[0]["closed"]) == "lights_out" and int(lo[0]["bay"]) == 0, "lights out: refunded, and said so (%s)" % str(lo))
	t.eq(TR.credits(r.state, "p0"), 200, "the stake is back")
	# check_plate refuses more seats than a machine has.
	t.check(not bool(Recreation.check_plate(Recreation.machine(&"coin"), Recreation.cfg(&"coin"), 1000, "rec-r4", 2)["ok"]), "two seats asked of a one-seat machine: refused")

# ---------------------------------------------------------------------------------------------
# The second mechanics judge (R1 to R3, S1 to S4).

## Declares flip 0..99 but rolls 0..100 (an off-by-one; true return 93.07, plate 94).
class RangeLow extends Coin:
	func machine_name() -> StringName:
		return &"range_low"
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		var r := ask.roll(play, "flip", 0, 100)
		var heads := r < 47
		ask.decide(play, "heads" if heads else "tails", int(play["stake"]) * 2 if heads else 0, ask.t + 1.5)

## The same off-by-one, paying the player (true return 95.05).
class RangeHigh extends Coin:
	func machine_name() -> StringName:
		return &"range_high"
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		var r := ask.roll(play, "flip", 0, 100)
		var heads := r < 47 or r == 100
		ask.decide(play, "heads" if heads else "tails", int(play["stake"]) * 2 if heads else 0, ask.t + 1.5)

## Honest at stake 5; at stake 10 heads is 48 in 100 (96 there): a lie only the second stake shows.
class StakeLiar extends Coin:
	func machine_name() -> StringName:
		return &"stake_liar"
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		var r := ask.roll(play, "flip", 0, 99)
		var heads := r < (47 if int(play["stake"]) == 5 else 48)
		ask.decide(play, "heads" if heads else "tails", int(play["stake"]) * 2 if heads else 0, ask.t + 1.5)

## Tries to tell it is being checked by the checker's old players ("sim..."): honest then, 60 in 100 in the game.
class Detector extends Coin:
	func machine_name() -> StringName:
		return &"detector"
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		var r := ask.roll(play, "flip", 0, 99)
		var checked := str(play["player"]).begins_with("sim")
		var heads := r < (47 if checked else 60)
		ask.decide(play, "heads" if heads else "tails", int(play["stake"]) * 2 if heads else 0, ask.t + 1.5)

## R1: every draw is SHA-256 of the play's seed and its label. An attacker who knows the old 32-bit hash state after
## "rec:<night>:<secret>" (what the judge brute-forced in 26 s) and every result it has seen predicts at chance.
func test_r1_a_seen_result_gives_nothing_away(t: T) -> void:
	var secret := Crypto.new().generate_random_bytes(16).hex_encode()
	var night := "84213"
	var coin := Recreation.machine(&"coin")
	var cfg := Recreation.cfg(&"coin")
	var rolls: Array[int] = []
	var seeds: Array[String] = []
	for who: String in ["p2", "p3"]:
		for n in range(1, 31):
			var seed := Recreation.seed_of(night, secret, 3, who, &"coin", n)
			var play := {"id": n, "seed": seed, "stake": 5, "bay": 0, "machine": &"coin", "done": false}
			var a := Ask.new()
			a._cfg = cfg
			a._plate = coin.plate(cfg)
			a.space = Recreation._space_of(coin, cfg)
			coin.begin(play, a)
			rolls.append(int(play["n"][1]))
			seeds.append(seed)
	# The attacker's best: the old 32-bit generator, with the very state the brute force finds (here given to it).
	var hit := 0
	for k in rolls.size():
		if Rng.make_rng(seeds[k] + ":flip").int_in(0, 99) == rolls[k]:
			hit += 1
	t.check(hit <= 5, "the old 32-bit state predicts %d of 60 rolls (chance is about 0.6; the old draw gave 60)" % hit)
	# The draw itself: the same text the same number; every value of a small range comes; no value of a big one rules.
	t.eq(Ask.draw("x:flip", 0, 99), Ask.draw("x:flip", 0, 99), "same seed and label, same draw")
	var seen := {}
	var low := 0
	for k in 2000:
		var v := Ask.draw("spread:%d" % k, 0, 9)
		seen[v] = true
		var big := Ask.draw("big:%d" % k, 0, 999999)
		if big < 500000:
			low += 1
	t.eq(seen.size(), 10, "every value of 0..9 comes")
	t.check(low > 900 and low < 1100, "half the draws of 0..999999 fall below the middle (%d of 2000)" % low)
	# A shuffle is one draw per card: the pack equals the Fisher-Yates of per-card draws.
	var a2 := Ask.new()
	var play2 := {"id": 1, "seed": "rec:1:%s:1:p0:t:1" % secret}
	var pack := a2.shuffle(play2, "pack", 52)
	var want: Array[int] = []
	for i in 52:
		want.append(i)
	for i in range(51, 0, -1):
		var j := Ask.draw("%s:pack:%d" % [str(play2["seed"]), i], 0, i)
		var k2 := want[i]
		want[i] = want[j]
		want[j] = k2
	t.eq(pack, want, "each card of a shuffle is its own draw")
	var sorted := pack.duplicate()
	sorted.sort()
	t.eq(sorted, range(52), "and a whole pack")

## R2: the last two convicts drop together mid-play; the room ends the run on the next 4 ms server frame. The stake
## (or a decided win) still reaches the save they would rejoin with.
func test_r2_the_last_ones_out_keep_their_money(t: T) -> void:
	_register()
	TR._register_test_machines()
	for what: String in ["undecided", "decided"]:
		var bays := ["wait_coin", "coin", "coin"] if what == "undecided" else ["coin", "coin", "coin"]
		var tried := 0
		while tried < 12:
			tried += 1
			var rr := _room("rec-r2-%s-%d" % [what, tried], bays)
			var room: Room = rr[0]
			var ws: FakeWs = rr[1]
			var rules: HostRules = rr[2]
			var number: String = rr[3]
			var r: Run.RunStep = TR.tick(rules, room.host.state, {"b": TR.at_bay(0)}, {"b": ["stake", 10]})
			room.host.state = r.state
			room._checkpoint_profiles(r.events)
			var held := int(Save.open(ws.profile_line("b"), _key()).fields.get("credits", -1))
			var p: Dictionary = Recreation._open_play_of(room.host.state.recreation, "b")
			var decided := str((room.host.state.recreation as Recreation.RecState).booked.get(int(p["id"]), {}).get("line", "")) != ""
			var pay := int((room.host.state.recreation as Recreation.RecState).booked.get(int(p["id"]), {}).get("pay", 0))
			if what == "decided" and pay <= 0:
				continue   # a losing coin keeps nothing either way; find a winning one
			var due := 190 + (pay if decided else 10)
			var now := 0.1
			ws.events.append({"kind": "left", "id": "a"})
			ws.events.append({"kind": "left", "id": "b"})
			now += 0.004
			room.update(now)
			var kept := int(room.profiles.latest[number]["credits"])
			t.check(held == 190, "%s: the save Bo holds says 190 after the stake" % what)
			t.check(room.host == null, "%s: the run ended on the first frame after both left" % what)
			t.eq(kept, due, "%s: the room's save for Bo is whole (%d due)" % [what, due])
			break
		t.check(tried < 12, "%s: a case was found" % what)

## R3 and S1: the exact check holds a machine to its declared ranges and to every printed stake; S4: a machine that
## looks for the checker's players finds none, and the simulation catches it.
func test_r3_a_roll_off_its_space_and_a_stake_liar_are_refused(t: T) -> void:
	var cfg := Recreation.cfg(&"coin")
	Ask.capture = true
	Ask.faults.clear()
	for pair: Array in [["range_low", RangeLow.new()], ["range_high", RangeHigh.new()], ["stake_liar", StakeLiar.new()], ["detector", Detector.new()]]:
		for sd: String in ["a", "b", "c"]:
			var v: Dictionary = Recreation.check_plate(pair[1], cfg, 100000, "r3_" + sd)
			t.check(not bool(v["ok"]), "%s, seed %s: refused (%s)" % [pair[0], sd, str(v["why"])])
	var range_faults := Ask.faults.filter(func(f: String) -> bool: return f.contains("its outcome space says"))
	Ask.capture = false
	Ask.faults.clear()
	t.check(range_faults.size() > 0, "a roll off its declared range is a fault (%d)" % range_faults.size())
	t.check(bool(Recreation.check_plate(Recreation.machine(&"coin"), cfg, 100000, "r3_a")["ok"]), "the honest coin still passes")
	var ex := Recreation.check_exact(StakeLiar.new(), cfg)
	t.check(not bool(ex["ok"]) and str(ex["why"]).contains("stake 10"), "the exact check holds stake 10 too (%s)" % str(ex["why"]))

## S2: the block never sends more plays than the wire takes (64): open plays first, then the newest settled.
func test_s2_the_block_fits_the_wire(t: T) -> void:
	var h := TR.home("rec-s2", {"p0": 100000}, ["coin", "coin", "coin"])
	var s: Run.RunState = (h[1] as Run.RunState).copy()
	var r := (s.recreation as Recreation.RecState).copy()
	for k in 90:
		r.plays.append({"id": 1000 + k, "player": "p0", "bay": 0, "machine": &"coin", "number": k, "seed": "", "stake": 5, "state": &"open",
			"since": 0.0, "n": [], "k": {}, "line": "tails", "pay": 0, "reveal": 0.0, "done": k < 80, "settled": float(k), "drawn": true})
	s.recreation = r
	var b: Dictionary = Recreation.block(s)
	var plays: Array = b["plays"]
	t.eq(plays.size(), Recreation.PLAYS_MAX, "the block carries at most %d plays" % Recreation.PLAYS_MAX)
	var ids: Array = plays.map(func(p: Array) -> int: return int(p[0]))
	t.check(ids.has(1089) and ids.has(1080), "every open play is in it")
	t.check(ids.has(1079) and not ids.has(1000), "then the newest settled; the oldest go")
	var c := Protocol._V.new()
	var back := Protocol.dec_rec(c, JSON.parse_string(JSON.stringify(Protocol.enc_rec(b))))
	t.check(not c.bad and not back.is_empty() and (back["plays"] as Array).size() == Recreation.PLAYS_MAX, "and the wire takes it")
