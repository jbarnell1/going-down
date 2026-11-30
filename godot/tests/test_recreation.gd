# G1, the Recreation Room's base (sim/recreation.gd; the lead's machine contract). Through the game's own rules
# (net/host_rules.gd with the flag recreation on, the day loop to the prison, the room's bays):
#   1. the template coin's real return and each result's real chance sit inside its plate's band over 100,000 plays,
#      and the checker goes red for a plate that lies (by one point of chance);
#   2. the allowance: a night of the worst luck costs at most the cap, never a credit of the savings beyond it, and
#      winnings are staked again only up to the cap;
#   3. lights out pays what was decided and refunds what was not;
#   4. a forged result from a client is refused: the wire has no field for one, refuses any other op and any arg out
#      of range, and what a client sends cannot change what the host draws;
#   5. the same seed gives the same plays;
#   6. with the flag off nothing changes: the prison's plan, the deck, the world and the parameter list.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Prison = preload("res://sim/prison.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Settings = preload("res://sim/settings.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Profiles = preload("res://net/profiles.gd")
const Recreation = preload("res://sim/recreation.gd")
const Coin = preload("res://sim/recreation/coin.gd")
const Machine = preload("res://sim/recreation/machine.gd")
const DayRigLib = preload("res://tests/day_rig.gd")

const DT := 0.05
const IDS: Array[String] = ["p0", "p1"]
## The tests' house secret (the rooms make a fresh one per room; net/host_rules.gd rec_secret).
const SECRET := "test-house-secret"

## A coin that never decides at the stake: it waits for act 0 (an unfinished hand at lights out).
class WaitCoin extends Coin:
	func machine_name() -> StringName:
		return &"wait_coin"
	func begin(_play: Dictionary, _ask: Machine.Ask) -> void:
		pass
	func act(play: Dictionary, action: int, ask: Machine.Ask) -> void:
		if action == 0:
			super.begin(play, ask)

## A coin whose plate lies by two points of chance: it prints heads 45 in 100 and returns 90 (sums that hold), and still
## flips at 47.
class LiarCoin extends Coin:
	func plate(cfg: Dictionary) -> Dictionary:
		var p := super.plate(cfg)
		p["lines"][0]["in"] = [45, 100]
		p["lines"][1]["in"] = [55, 100]
		p["returns"] = 90
		return p

## A coin that always lands tails (the worst luck).
class TailsCoin extends Coin:
	func machine_name() -> StringName:
		return &"tails_coin"
	func begin(play: Dictionary, ask: Machine.Ask) -> void:
		ask.decide(play, "tails", 0, ask.t + 0.1)

## The rooms' rules with the day loop and the Recreation Room on, filled by name (every other flag off).
static func rules_on(bays: Array = ["coin", "wait_coin", "tails_coin"]) -> HostRules:
	var names := init_names()
	var args: Array = [false, 1, []]
	for k in range(3, names.size()):
		args.append(names[k] in ["days_", "recreation_"])
	var r: HostRules = HostRules.new.callv(args)
	r.rec_bays = bays
	r.rec_secret = SECRET
	return r

static func init_names() -> Array[String]:
	var names: Array[String] = []
	for m: Dictionary in HostRules.new(true, 1).get_script().get_script_method_list():
		if str(m["name"]) == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	return names

static func _register_test_machines() -> void:
	Recreation._machines[&"wait_coin"] = WaitCoin.new()
	Recreation._machines[&"tails_coin"] = TailsCoin.new()

## The crew at home in the prison with the room, through the day loop; wallets given.
static func home(seed: String, credits: Dictionary, bays: Array = ["coin", "wait_coin", "tails_coin"], ids: Array[String] = IDS) -> Array:
	_register_test_machines()
	var rules := rules_on(bays)
	var rig := DayRigLib.DayRig.new(seed, ids, true, rules.deck)
	rig.until_event("rodeUp", 300.0)
	rig.until(func(s: Run.RunState) -> bool: return s.phase != &"arriving", 10.0)
	var s := rules.prepare(rig.st)
	s = s.copy()
	var w := s.wallets.duplicate()
	for id: String in credits:
		w[id] = Upgrades.UpgradeState.make(int(credits[id]))
	s.wallets = w
	return [rules, s]

## Where a player stands to play bay `i`.
static func at_bay(i: int) -> Move.Body:
	var f := Prison.rec_bay_front(i)
	return Move.Body.make(f.x, f.y - 1.0, 0, 0.0)

static func at_door() -> Move.Body:
	return Move.Body.make(Prison.REC_DOOR_X * 2.0 + 1.0, Prison.HALL_ROW * 2.0 + 1.0, 0, 0.0)

## One tick: bodies {id: body}, asks {id: [op, arg]}.
static func tick(rules: HostRules, s: Run.RunState, bodies: Dictionary, asks: Dictionary = {}) -> Run.RunStep:
	var ins: Array[Run.PlayerInput] = []
	for p in s.players:
		var i := Run.PlayerInput.make(p.id, bodies.get(p.id, p.body), 1.65, 0.0, 0.0, 90.0, 70.0)
		if asks.has(p.id):
			i.inv_op = StringName(asks[p.id][0])
			i.inv_arg = asks[p.id][1]
		ins.append(i)
	return rules.step(s, ins, DT)

static func of_type(events: Array, ty: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if str(e.get("type")) == ty:
			out.append(e)
	return out

static func credits(s: Run.RunState, id: String) -> int:
	var w: Upgrades.UpgradeState = s.wallets.get(id)
	return w.credits if w != null else 0

## Plays `n` stakes for p0 at bay `bay` (waiting out each reveal), returning [state, every event].
static func play_many(rules: HostRules, s0: Run.RunState, bay: int, stake: int, n: int, id := "p0") -> Array:
	var s := s0
	var all: Array[Dictionary] = []
	var body := at_bay(bay)
	for _k in n:
		var r := tick(rules, s, {id: body}, {id: ["stake", stake]})
		s = r.state
		all.append_array(r.events)
		for _w in 60:
			r = tick(rules, s, {id: body})
			s = r.state
			all.append_array(r.events)
			if Recreation._open_play_of(s.recreation, id).is_empty():
				break
	return [s, all]

# ---------------------------------------------------------------------------------------------
# 1. The plate.

func test_the_coin_keeps_its_plate(t: T) -> void:
	var coin := Recreation.machine(&"coin")
	var c := Recreation.cfg(&"coin")
	var got := Recreation.check_plate(coin, c, 100000, "coin")
	t.check(bool(got["ok"]), "the coin's plate is honest over 100,000 plays: %s (returns %.2f, %s)" % [got["why"], got["returns"], str(got["lines"])])
	t.eq(Recreation.plate_lines(coin.plate(c)), ["THE COIN", "STAKE 5 OR 10 CREDITS FROM YOUR SAVINGS.", "HEADS: 47 IN 100. PAYS 2 FOR 1.", "TAILS: 53 IN 100.", "THIS MACHINE RETURNS 94 IN EVERY 100."] as Array[String], "the plate's words")
	t.check(bool(Recreation.plate_sums(coin.plate(c))["ok"]), "its sums hold (90..96, chances sum to 1, the lines give the return)")
	t.note("the coin over 100,000: returns %.2f in 100, %s" % [got["returns"], str(got["lines"])])

func test_a_plate_that_lies_goes_red(t: T) -> void:
	var c := Recreation.cfg(&"coin")
	var lie := Recreation.check_plate(LiarCoin.new(), c, 100000, "coin")
	t.check(bool(Recreation.plate_sums(LiarCoin.new().plate(c))["ok"]), "the lying plate's own sums hold: only playing it shows the lie")
	t.check(not bool(lie["ok"]), "a plate two points of chance off what the coin does is refused (%s)" % lie["why"])
	var c2 := c.duplicate()
	c2["heads_in"] = 49
	var high := Recreation.check_plate(Recreation.machine(&"coin"), c2, 2000, "coin")
	t.check(not bool(high["ok"]) and str(high["why"]).contains("outside 90..96"), "a plate returning 98 in 100 is refused (%s)" % high["why"])
	var p := Recreation.machine(&"coin").plate(c)
	p["returns"] = 92
	t.check(not bool(Recreation.plate_sums(p)["ok"]), "a return that is not the lines' sum is refused")

# ---------------------------------------------------------------------------------------------
# 2. The allowance.

func test_the_worst_night_costs_only_the_allowance(t: T) -> void:
	var h := home("rec-cap", {"p0": 1000, "p1": 30})
	var rules: HostRules = h[0]
	var s: Run.RunState = h[1]
	t.check(Run.at_home(s) and s.recreation != null and s.plan.width == Prison.REC_WIDTH, "home, with the room")
	t.eq(Recreation.allowance(s, "p0")["cap"], 40, "banked nothing today: the least allowance, 40")
	t.eq(Recreation.allowance(s, "p1")["cap"], 30, "never more than their savings (30)")
	# The worst luck: every stake at the always-tails machine, until refused.
	var got := play_many(rules, s, 2, 10, 8)
	s = got[0]
	var ev: Array = got[1]
	t.eq(credits(s, "p0"), 960, "eight tries at 10 with the worst luck: the cap of 40 went, nothing more")
	t.eq(of_type(ev, "recStaked").size(), 4, "four stakes taken")
	var spent := of_type(ev, "recRefused").filter(func(e: Dictionary) -> bool: return str(e["why"]) == "spent")
	t.eq(spent.size(), 4, "the rest refused: ALLOWANCE SPENT")
	t.eq(Recreation.allowance(s, "p0")["left"], 0, "nothing left")
	# p1: 30 of savings, a cap of 30: never below zero.
	var got1 := play_many(rules, s, 2, 10, 5, "p1")
	t.eq(credits(got1[0], "p1"), 0, "p1 can lose their 30 of savings and not a credit more")

func test_winnings_restake_only_up_to_the_allowance(t: T) -> void:
	var h := home("rec-win", {"p0": 500})
	var rules: HostRules = h[0]
	var s: Run.RunState = h[1]
	var got := play_many(rules, s, 0, 10, 12)
	s = got[0]
	var ev: Array = got[1]
	var staked := 0
	var paid := 0
	for e in of_type(ev, "recSettled"):
		staked += int(e["stake"])
		paid += int(e["pay"])
	t.eq(staked, 40, "stakes total exactly the allowance, wins or no wins (%d staked, %d paid back)" % [staked, paid])
	t.check(paid > 0, "the coin paid something back on this seed (so winnings were there to restake)")
	t.eq(credits(s, "p0"), 500 - staked + paid, "the wallet is the savings, less the stakes, plus the pay")
	# A share of what was banked, when larger: 25 in 100 of 400 is 100.
	var s2: Run.RunState = h[1].copy()
	s2.day_result = {"shares": {"p0": 400}}
	t.eq(Recreation.allowance(s2, "p0")["cap"], 100, "a quarter of 400 banked today is 100")
	var tuned := Run.with_tuning(s2, {&"rec.allowance_share": 50.0})
	t.eq(Recreation.allowance(tuned, "p0")["cap"], 200, "the host's share setting moves it")

# ---------------------------------------------------------------------------------------------
# 3. Lights out.

func test_lights_out_pays_the_decided_and_refunds_the_rest(t: T) -> void:
	var h := home("rec-dark", {"p0": 200, "p1": 200})
	var rules: HostRules = h[0]
	var s: Run.RunState = h[1]
	var r := tick(rules, s, {"p0": at_bay(0), "p1": at_bay(1)}, {"p0": ["stake", 10], "p1": ["stake", 5]})
	s = r.state
	var p0_play: Dictionary = Recreation._open_play_of(s.recreation, "p0")
	var p1_play: Dictionary = Recreation._open_play_of(s.recreation, "p1")
	t.check(str(p0_play.get("line", "")) != "" and str(p1_play.get("line", "x")) == "", "p0's coin is decided (still spinning), p1's waits for an act")
	t.eq([credits(s, "p0"), credits(s, "p1")], [190, 195], "both stakes taken")
	var dark := s.copy()
	dark.lights_out_t = dark.t
	r = tick(rules, dark, {"p0": at_bay(0), "p1": at_bay(1)})
	s = r.state
	var settled := of_type(r.events, "recSettled")
	t.eq(settled.size(), 2, "both settled at lights out")
	t.eq(credits(s, "p0"), 190 + int(p0_play["pay"]), "p0 is paid what was decided (%d)" % int(p0_play["pay"]))
	t.eq(credits(s, "p1"), 200, "p1's undecided stake is refunded")
	t.eq(Recreation.allowance(s, "p1")["staked"], 0, "and the refund gives the allowance back")
	r = tick(rules, s, {"p0": at_bay(0)}, {"p0": ["stake", 5]})
	t.check(of_type(r.events, "recStaked").is_empty() and str(of_type(r.events, "recRefused")[0]["why"]) == "closed", "no stake after lights out")
	# A player who leaves is settled the same way at once.
	var h2 := home("rec-leave", {"p0": 200, "p1": 200})
	s = tick(h2[0], h2[1], {"p1": at_bay(1)}, {"p1": ["stake", 10]}).state
	var gone := s.copy()
	var players: Array[Run.RunPlayer] = []
	for p in gone.players:
		if p.id != "p1":
			players.append(p)
	gone.players = players
	r = tick(h2[0], gone, {})
	t.eq(credits(r.state, "p1"), 200, "a player who leaves the game mid-play has the stake back")

# ---------------------------------------------------------------------------------------------
# 4. Never in the client's hands.

static func _input_msg(op: String, arg: int) -> Dictionary:
	return {"type": "input", "seq": 1, "ct": 1.0, "body": Move.Body.make(30.0, 23.4, 0, 0.0), "eye": 1.65, "yaw": 0.0, "pitch": 0.0,
		"hFovDeg": 90.0, "vFovDeg": 70.0, "raised": false, "holdDoors": false, "gait": "walk", "seeing": false, "calls": 0,
		"pickUps": 0, "ackEvent": 0, "ackHt": 0.0, "renderTime": 0.0, "placeAck": 0, "seen": [],
		"invSel": -1, "invs": 1, "invOp": op, "invArg": arg}

func test_a_forged_result_is_refused(t: T) -> void:
	var ok: Variant = Protocol.decode(Protocol.encode(_input_msg("stake", 10)))
	t.check(ok is Dictionary and str(ok["invOp"]) == "stake" and int(ok["invArg"]) == 10, "a stake goes up as op and credits")
	var act: Variant = Protocol.decode(Protocol.encode(_input_msg("act", 3)))
	t.check(act is Dictionary and str(act["invOp"]) == "act" and int(act["invArg"]) == 3, "an act goes up as op and code")
	for op: String in ["win", "result", "pay", "decide", "settle", "heads"]:
		var raw: Array = JSON.parse_string(Protocol.encode(_input_msg("stake", 10)))
		raw[25] = Protocol.INV_OPS.size()
		t.eq(Protocol.decode(JSON.stringify(raw)), null, "an op past the list (a forged '%s') is refused by the wire" % op)
		t.eq(Protocol.INV_OPS.find(op), -1, "there is no op '%s'" % op)
	for bad: Array in [["stake", 0], ["stake", Protocol.REC_STAKE_MAX + 1], ["act", -1], ["act", Protocol.REC_ACT_MAX + 1]]:
		var raw: Array = JSON.parse_string(Protocol.encode(_input_msg(str(bad[0]), 1)))
		raw[26] = bad[1]
		t.eq(Protocol.decode(JSON.stringify(raw)), null, "%s %d is refused by the wire" % [bad[0], bad[1]])
	var forged := _input_msg("stake", 10)
	forged["line"] = "heads"
	forged["pay"] = 9999
	forged["rec"] = {"plays": [[1, "p0", 0, "coin", 10, "open", 0.0, [], "heads", 9999, 0.0]]}
	t.eq(Protocol.encode(forged), Protocol.encode(_input_msg("stake", 10)), "a message carrying a result encodes to exactly the plain stake: there is nowhere to put it")
	t.eq(Protocol.REC_STAKE_MAX, Recreation.STAKE_MAX, "the wire's largest stake is the rules'")
	t.eq(Protocol.REC_ACT_MAX, Recreation.ACT_MAX, "the wire's largest act is the rules'")
	# Through the rules: an act with nothing open, a stake away from a bay, a stake not on the plate.
	var h := home("rec-forge", {"p0": 100})
	var rules: HostRules = h[0]
	var s: Run.RunState = h[1]
	var whys: Array = []
	for ask: Array in [[at_bay(0), ["act", 0]], [at_door(), ["stake", 5]], [at_bay(0), ["stake", 7]]]:
		var r := tick(rules, s, {"p0": ask[0]}, {"p0": ask[1]})
		whys.append(str(of_type(r.events, "recRefused")[0]["why"]) if not of_type(r.events, "recRefused").is_empty() else "")
		t.eq(credits(r.state, "p0"), 100, "refused: nothing moved (%s)" % str(ask[1]))
	t.eq(whys, ["nothing", "bay", "stake"], "each is refused for its reason")
	# The result is the seed's, whatever the client asked: two different askers' stakes on one seed draw the same.
	var a := tick(rules, s, {"p0": at_bay(0)}, {"p0": ["stake", 5]}).state
	var b := tick(rules, s, {"p0": at_bay(0)}, {"p0": ["stake", 5]}).state
	t.eq(Recreation._open_play_of(a.recreation, "p0")["line"], Recreation._open_play_of(b.recreation, "p0")["line"], "the host's draw alone decides")
	t.eq(str(Recreation._open_play_of(a.recreation, "p0")["seed"]), Recreation.seed_of(s.base_seed, SECRET, s.day_index, "p0", &"coin", 1), "from the named seed rec:<night>:<house secret>:<day>:<player>:<machine>:<play number>")

# ---------------------------------------------------------------------------------------------
# 5. The same seed.

static func _ledger_text(s: Run.RunState) -> String:
	return JSON.stringify((s.recreation as Recreation.RecState).ledger)

func test_the_same_seed_gives_the_same_plays(t: T) -> void:
	var a := home("rec-same", {"p0": 100000, "p1": 100000})
	var b := home("rec-same", {"p0": 100000, "p1": 100000})
	var c := home("rec-other", {"p0": 100000, "p1": 100000})
	var tuned := {&"rec.allowance_min": 400.0}
	var ra := play_many(a[0], Run.with_tuning(a[1], tuned), 0, 10, 40)
	var rb := play_many(b[0], Run.with_tuning(b[1], tuned), 0, 10, 40)
	var rc := play_many(c[0], Run.with_tuning(c[1], tuned), 0, 10, 40)
	t.eq((ra[0].recreation as Recreation.RecState).ledger.size(), 40, "forty plays")
	t.eq(_ledger_text(ra[0]), _ledger_text(rb[0]), "the same seed: byte-equal ledgers")
	var lines_a := (ra[0].recreation as Recreation.RecState).ledger.map(func(l: Dictionary) -> String: return str(l["line"]))
	var lines_c := (rc[0].recreation as Recreation.RecState).ledger.map(func(l: Dictionary) -> String: return str(l["line"]))
	t.check(lines_a != lines_c, "another night's seed draws other results")

# ---------------------------------------------------------------------------------------------
# 6. The room, the award, the save.

func test_the_room_is_off_the_hall(t: T) -> void:
	var plain := Prison.prison_plan()
	var rec := Prison.prison_plan(true)
	t.eq(Floor.hash_plan(Places.generate("x", 0, Places.FULL)), Floor.hash_plan(plain), "without the marker the prison is the recorded plan")
	t.eq(Floor.hash_plan(Places.generate("x", 0, Places.with_recreation(Places.FULL))), Floor.hash_plan(rec), "with it, the room's plan")
	t.eq(Places.place_at("seed", 3, Places.with_recreation(Places.FULL)), Places.place_at("seed", 3, Places.FULL), "the marker changes no floor below")
	var dist := Floor.distances_from(rec, rec.landing)
	var room_cell := Vector2i(Prison.REC_ROOM.position.x + 1, Prison.REC_ROOM.end.y - 2)
	t.check(dist[room_cell.y * rec.width + room_cell.x] > 0, "the room is walkable from the lift")
	t.check(Floor.has_door(rec, 0, Prison.REC_DOOR_X, Prison.HALL_ROW, Prison.REC_DOOR_X, Prison.REC_ROOM.position.y), "through a door on the right of the hall")
	var plain_dist := Floor.distances_from(plain, plain.landing)
	for b: Vector2i in Prison.bunk_positions():
		t.eq(dist[b.y * rec.width + b.x], plain_dist[b.y * plain.width + b.x], "bunk %s is as far from the lift as before" % str(b))
	for i in 3:
		var f := Prison.rec_bay_front(i)
		var c := Vector2i(floori(f.x / 2.0), floori(f.y / 2.0))
		t.check(Prison.in_rec_room(c) and Prison.in_rec_room(Vector2i(floori((f.x - Prison.REC_BAY_W_M / 2.0) / 2.0), c.y)) and Prison.in_rec_room(Vector2i(floori((f.x + Prison.REC_BAY_W_M / 2.0 - 0.01) / 2.0), c.y)), "bay %d stands inside the room" % (i + 1))

func test_the_award_and_the_save(t: T) -> void:
	var h := home("rec-award", {"p0": 300, "p1": 300})
	var rules: HostRules = h[0]
	var s: Run.RunState = play_many(rules, h[1], 2, 10, 2, "p1")[0]
	var a := Recreation.award(s)
	t.eq([a.get("player"), a.get("n")], ["p1", 20], "the award goes to whoever gave the most back")
	t.eq(str(a.get("title")), "Most Generous to the Company", "under its title")
	t.eq(Recreation.award_from(Recreation.block(s)["given"]), a, "a screen works it out from the block the same")
	var ch := Profiles.changed([{"type": "recSettled", "playerId": "p1"}, {"type": "recStaked", "playerId": "p0"}])
	t.check((ch["ids"] as Dictionary).has("p1") and (ch["ids"] as Dictionary).has("p0"), "a stake and a settle checkpoint the stamped save, as a purchase does")
	var fields := Profiles.collect(s, "p1", {"player": "0123456789abcdef", "name": "Bo", "credits": 300, "nodes": [], "days": 0, "records": {}}, "Bo", false)
	t.eq(int(fields["credits"]), 280, "the save collects the credits the room left")

# ---------------------------------------------------------------------------------------------
# 7. Off.

func test_off_changes_nothing(t: T) -> void:
	var names := init_names()
	var at := names.find("recreation_")
	t.check(at > 0 and names[at - 1] == "minder_instr_", "recreation_ comes right after minder_instr_ (%s)" % str(names.slice(at - 1, at + 2)))
	var plain := HostRules.new(true, 1, Places.FULL, true)
	t.check(not plain.recreation and not plain.deck.has(Places.RECREATION), "off by default: no marker in the deck")
	var args: Array = [false, 1, []]
	for k in range(3, names.size()):
		args.append(names[k] == "recreation_")
	t.check(not HostRules.new.callv(args).recreation, "not without the day loop")
	var off := HostRules.new(false, 1, [], true)
	var rig := DayRigLib.DayRig.new("rec-off", IDS, true, off.deck)
	rig.until_event("rodeUp", 300.0)
	var s := off.prepare(rig.st)
	t.check(s.recreation == null and Recreation.block(s) == null, "no room state, no block")
	t.eq(s.plan.width, Prison.WIDTH, "the prison is the recorded plan")
	var before := s.wallets.duplicate()
	var i := Run.PlayerInput.make("p0", at_bay(0), 1.65, 0.0, 0.0, 90.0, 70.0)
	i.inv_op = &"stake"
	i.inv_arg = 5
	var r := off.step(s, [i] as Array[Run.PlayerInput], DT)
	t.check(of_type(r.events, "recStaked").is_empty() and of_type(r.events, "recRefused").is_empty(), "a stake asked for with the flag off does nothing of the room's")
	t.eq(r.state.wallets.keys(), before.keys(), "and touches no wallet")
	var room := FileAccess.get_file_as_string("res://server/room.gd")
	var local := FileAccess.get_file_as_string("res://net/local_room.gd")
	# K1 added terminal_ after it, so the rooms pass it next to last.
	t.check(room.contains("and HostRules.recreation_by_arg(),"), "server/room.gd passes it, right before the terminal")
	t.check(local.contains("and HostRules.recreation_by_arg(),"), "net/local_room.gd passes it, right before the terminal")
	# SHIP-ON (owner, 30 Nov): the rooms now switch it on; recreation=0 switches it off (no such argument here).
	t.check(HostRules.recreation_by_arg(), "the rooms switch it on unless started with recreation=0")
	var hr := FileAccess.get_file_as_string("res://net/host_rules.gd")
	t.check(hr.contains("static func recreation_by_arg() -> bool:
	return not _arg_off(\"recreation\")"), "recreation=0 is the switch that turns it off")

# ---------------------------------------------------------------------------------------------
# The settings' proof (tests/prop_settings.gd test_recreation_numbers calls it).

static func settings_proof(t: T) -> void:
	var h := home("rec-settings", {"p0": 1000})
	var s: Run.RunState = h[1]
	t.eq(Recreation.allowance(Run.with_tuning(s, {&"rec.allowance_min": 100.0}), "p0")["cap"], 100, "rec.allowance_min moves the least cap")
	var shared := s.copy()
	shared.day_result = {"shares": {"p0": 800}}
	t.eq(Recreation.allowance(Run.with_tuning(shared, {&"rec.allowance_share": 10.0}), "p0")["cap"], 80, "rec.allowance_share moves the share")
	# rec.reveal_max: the coin asks for 1.5 s; held to 2 s at most it still lands at 1.5, and a 4 s reveal is held to it.
	var r := tick(h[0], Run.with_tuning(s, {&"rec.reveal_max": 2.0}), {"p0": at_bay(0)}, {"p0": ["stake", 5]})
	var d := of_type(r.events, "recDecided")
	t.check(not d.is_empty() and absf(float(d[0]["reveal"]) - (r.state.t + 1.5)) < 1e-6, "inside rec.reveal_max the machine's own reveal stands")
	var ask := Machine.Ask.new()
	ask.t = 10.0
	ask.reveal_max = 2.0
	ask._plate = Recreation.machine(&"coin").plate(Recreation.cfg(&"coin"))
	var play := {"id": 1, "bay": 0, "stake": 5, "line": "", "done": false}
	ask.decide(play, "tails", 0, 14.0)
	t.eq(float(play["reveal"]), 12.0, "a reveal past rec.reveal_max is held to it")
	# rec.keep_shown: a settled play stays in the block this long.
	var kept := Run.with_tuning(r.state, {&"rec.keep_shown": 1.0})
	var steps := 0
	while steps < 200 and not (kept.recreation as Recreation.RecState).plays.is_empty():
		kept = tick(h[0], kept, {"p0": at_bay(0)}).state
		steps += 1
	t.check(steps * DT > 1.5 and steps * DT < 1.5 + 1.0 + 0.2, "with rec.keep_shown 1 s the play leaves the block a second after it settles (%.2f s)" % (steps * DT))
