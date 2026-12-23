# The Recreation Room (G1; the lead's design after the owner's words of 28 Nov; the contract every machine codes
# against is the lead's machine contract). Pure rules: no drawing, no network, no engine randomness, no clock but the
# host time passed in. The run keeps one RecState (RunState.recreation, null with the run flag off) and only this file
# writes it, after the run's own step (net/host_rules.gd step), so a run without the flag never reaches anything here.
#
# What the base does, for every machine (DESIGN.md "Rules that hold for every game here"):
#   - The allowance (rule 4): each convict's cap for the day is the larger of rec.allowance_min (40) and
#     rec.allowance_share (25) in 100 of what they banked today (the day's share, RunState.day_result "shares"),
#     never more than their credits when they first stake that day. All they stake that day together never exceeds
#     it; a refund gives the room back. Winnings are real credits, staked again only inside the same cap, so a night
#     of the worst luck costs the cap and never a credit of the savings beyond it. A refused first stake fixes
#     nothing.
#   - A stake (rule 7): a client asks with the inventory's op "stake" (inv_arg the credits) standing at a bay; the
#     host finds the bay from where it has them standing; the stake must be one the machine's plate prints, inside
#     the allowance left and the wallet, at a bay whose stakes are open. The stake leaves the wallet at once; the pay
#     comes back at the reveal. Both go through RunState.wallets, the one place the stamped save is collected from
#     (net/profiles.gd), and the events recStaked / recRaised / recSettled checkpoint it as a purchase does. A client
#     can ask; it can never state a result: no field of any message carries one (net/protocol.gd).
#   - The seed (rule 2): every draw is from `rec:<night seed>:<house secret>:<day>:<player id>:<machine>:<play
#     number>` (seed_of). The house secret (RecState.secret) is made by the host for each room (net/host_rules.gd
#     prepare, the engine's secure random), and is never in a block, an event, the welcome or a log, so no client can
#     work a result out before staking; a test sets it, and the same secret and seed give the same plays. Draws are
#     asked of the machine's ask by label (sim/recreation/ask.gd: roll, shuffle, roll_shared).
#   - The result (rules 1, 2, 6): a machine fixes it with ask.decide (line, pay, reveal time); the base keeps its own
#     booked copy of every play's stake, line and pay and puts it back after every machine call if the machine wrote
#     them itself (a fault). A machine that is not played by choice must decide in the same call it draws.
#   - Lights out, the morning wake and leaving (rule 5): every open play's machine first decides what its rules say
#     (lights_out); then every decided play is paid at once and every undecided stake refunded. A player who leaves
#     the game is settled the same way, the same tick: leaving is never better than staying.
#   - The ledger: one line per settled play, the night's; the award (rule 6): the player who gave the most back over
#     the whole night (the block carries each player's total, not only the newest ledger rows).
#   - The plate (rules 1, 3): check_plate holds a machine to its plate. A machine whose result comes only from its
#     rolls declares its outcome space and is enumerated exactly (every line's chance and the return to the printed
#     rounding), then simulated as a second check; a machine played by choice says "PLAYED WELL" and is simulated a
#     million times with its best-play `auto` inside 0.5 in 100.
#
# API (static):
#   with_recreation(s, bays := [], secret := "") -> RunState   the flag on (a copy)
#   step(s, inputs, dt, events) -> void             one tick, on the tick's new state (writes s.recreation, s.wallets)
#   block(s) -> Variant                             the snapshot's "rec" block, or null (not at home, or off)
#   allowance(s, id) -> Dictionary                  {"cap", "staked", "left"} for the HUD and the tests
#   award(s) -> Dictionary                          {} or {"player", "n", "title", "line"}
#   seed_of(night, secret, day, player, machine, number) -> String
#   machine(name) -> Machine (or null), cfg(name) -> Dictionary, plate_of(name) -> Dictionary
#   plate_lines(plate) -> Array[String]             every word the plate prints, in order
#   check_plate(m, cfg, plays, seed, seats := 1) -> Dictionary   the verdict on a plate (CONTRACT.md section 5)
#   pct_stakes(left, plate) -> Array[int]           RC1: the stakes offered with percentage stakes on
#
# RC1, percentage stakes (the owner, 11 Dec: "we should be able to gamble more. Maybe percentages. 1,10, 25, 50, 75,
# and 100% of allowable credits."), on only for a run made with it (Run.with_rec_pct: net/host_rules.gd rec_pct turns
# it on for the game's rooms; tests and every stored result leave it off, and then nothing below changes). With it on:
#   - What a player may stake is a percent (data "stake_pcts": 1, 10, 25, 50, 75, 100) of what they may still stake
#     tonight (pct_left: the allowance left, never more than their credits). Each is rounded down to the machine's
#     stake step (stake_step: the smallest stake every pay of the plate turns into whole credits, so 2 at TWENTY-ONE),
#     at least one step and at most STAKE_MAX, repeats dropped: a small allowance offers fewer stakes. The host takes
#     any stake that is a whole number of steps and fits what is left, STAKE_MAX and the credits (pct_refusal, RC1b), so
#     every listed stake, even from a list a frame old; the printed stakes no longer matter, and the plate does not
#     print them.
#   - A machine's pay limit is its stake times the plate's top pay (Ask.top_pay), not data's max_pay.
#   - TWENTY-ONE's double still needs the same again inside the allowance left and the credits (ask.raise): after a
#     stake of more than half of what was left, it is refused, and the table says so.
#   - The block carries "pct": true, so every screen draws the percent prompt and the plate without its stake row.
#   lights_out_now(s, t, events) -> void            settle every open play as lights out does (tests, and the step)
extends RefCounted

const Run = preload("res://sim/run.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Settings = preload("res://sim/settings.gd")
const Prison = preload("res://sim/prison.gd")
const Places = preload("res://sim/places.gd")
const Day = preload("res://sim/day.gd")
const Move = preload("res://sim/move.gd")
const Shop = preload("res://sim/shop.gd")
const Machine = preload("res://sim/recreation/machine.gd")
const Ask = preload("res://sim/recreation/ask.gd")

const DATA_PATH := "res://data/recreation.json"

## Every machine: name -> its rules file. A machine whose file does not exist is skipped (its bay stands empty).
const MACHINES := {
	&"payroll": "res://sim/recreation/payroll.gd",
	&"twenty_one": "res://sim/recreation/twenty_one.gd",
	&"wheel": "res://sim/recreation/wheel.gd",
	&"hoist": "res://sim/recreation/hoist.gd",
	&"coin": "res://sim/recreation/coin.gd",
}
## Never in a bay of the game unless a test or the start argument rec_bays= asks for it.
const TEST_ONLY: Array[StringName] = [&"coin"]

## What the machines say once the day's allowance is staked.
const SPENT_TEXT := "ALLOWANCE SPENT. REST WELL."
## What a game played by choice prints before its return (its return is for the best play).
const PLAYED_WELL_TEXT := "PLAYED WELL, "
## The live settings' fallbacks (sim/settings.gd section recreation).
const ALLOWANCE_MIN := 40
const ALLOWANCE_SHARE := 25
const REVEAL_MAX := 8.0
const KEEP_SHOWN := 6.0
## The newest ledger lines the block carries (the award does not depend on it: the block carries each total).
const LEDGER_SHOWN := 24
## The largest act code and the largest stake a request may carry (net/protocol.gd checks the same).
const ACT_MAX := 63
const STAKE_MAX := 1000
## The most numbers a play's or a bay's "n" may hold (the wire refuses more): the base cuts it and reports a fault.
const N_MAX := 16
## The most plays the block sends (the wire's limit, net/protocol.gd dec_rec).
const PLAYS_MAX := 64
## The checker's tick, the longest a simulated play may stay open (s), the most combinations it enumerates.
const SIM_DT := 0.05
const SIM_MAX_SECONDS := 120.0
const ENUM_MAX := 2000000
## The checker's band for a game played by choice: its real return within this of the plate (in 100).
const CHOICE_BAND := 0.5

## RC1: the percent steps when data/recreation.json has none.
const STAKE_PCTS: Array[int] = [1, 10, 25, 50, 75, 100]

## The tests' deliberate breaks (tests/test_recreation.gd): "no_cap" lets a stake past the allowance; "no_refund"
## keeps an undecided stake at lights out.
static var test_break := ""

## The room's state in a run. Replaced, never edited, once in a RunState (copy() first).
class RecState:
	## The house secret in every seed (net/host_rules.gd makes it; never sent, never logged).
	var secret: String = ""
	## The run's day_index this night belongs to (a new day clears the ledger and the allowance).
	var day: int = -1
	## One per bay: {bay, machine, state, since, n, k, open}.
	var bays: Array[Dictionary] = []
	## Open plays, and plays settled within rec.keep_shown seconds (done true), in id order.
	var plays: Array[Dictionary] = []
	## The base's own copies of every open play's money fields {play id: {stake, line, pay, reveal}}.
	var booked: Dictionary = {}
	## The night's settled plays: {play, player, machine, stake, pay, line, how, t}.
	var ledger: Array[Dictionary] = []
	## {player: {"cap": int, "staked": int}} for today.
	var allow: Dictionary = {}
	## {"<player>|<machine>": plays made today}.
	var counts: Dictionary = {}
	## The night's last play id.
	var seq: int = 0

	func copy() -> RecState:
		var r := RecState.new()
		r.secret = secret
		r.day = day
		r.bays = []
		for b in bays:
			r.bays.append(b.duplicate(true))
		r.plays = []
		for p in plays:
			r.plays.append(p.duplicate(true))
		r.booked = booked.duplicate(true)
		r.ledger = ledger.duplicate()
		r.allow = allow.duplicate(true)
		r.counts = counts.duplicate()
		r.seq = seq
		return r

# ---------------------------------------------------------------------------------------------
# Data and machines.

static var _data: Dictionary = {}
static var _machines: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var text := FileAccess.get_file_as_string(DATA_PATH)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		_data = parsed if parsed is Dictionary else {}
	return _data

## The machine `name`'s rules, or null when it has no file.
static func machine(name: StringName) -> Machine:
	if _machines.has(name):
		return _machines[name]
	var m: Machine = null
	var path: String = MACHINES.get(name, "")
	if path != "" and ResourceLoader.exists(path):
		var script: Script = load(path)
		if script != null:
			m = script.new()
	_machines[name] = m
	return m

## A machine's block in data/recreation.json: in "machines", or in "east" (HS1: the east wall's bay, which is there only
## when it is switched on, net/host_rules.gd hoist_by_arg; "machines" is what the room's three bays are made from).
static func cfg(name: StringName) -> Dictionary:
	var ms: Dictionary = data().get("machines", {})
	if not ms.has(String(name)):
		ms = data().get("east", {})
	var c: Variant = ms.get(String(name), {})
	return c if c is Dictionary else {}

static func plate_of(name: StringName) -> Dictionary:
	var m := machine(name)
	return m.plate(cfg(name)) if m != null else {}

## The bays the data file names (bay 1, 2, 3).
static func data_bays() -> Array[StringName]:
	var out: Array[StringName] = []
	for n: Variant in data().get("bays", []):
		out.append(StringName(str(n)))
	return out

static func seed_of(night: String, secret: String, day: int, player: String, machine_name: StringName, number: int) -> String:
	return "rec:%s:%s:%d:%s:%s:%d" % [night, secret, day, player, String(machine_name), number]

## Whether a machine is played by choice (its plate says "played_well"; it declares no outcome space).
static func by_choice(m: Machine, c: Dictionary) -> bool:
	return bool(m.plate(c).get("played_well", false))

# ---------------------------------------------------------------------------------------------
# The switch.

## The flag on: a copy of the run with an empty room. `bays` (names, bay 1 first) overrides the data file's; `secret`
## is the house secret (net/host_rules.gd makes one per room; "" only in tests that set nothing).
static func with_recreation(s0: Run.RunState, bays: Array = [], secret: String = "") -> Run.RunState:
	var s := s0.copy()
	var r := RecState.new()
	r.secret = secret
	var names: Array = bays if not bays.is_empty() else data_bays()
	for i in Prison.REC_BAY_X_M.size():
		var name := StringName(str(names[i])) if i < names.size() else &""
		if name != &"" and machine(name) == null:
			name = &""
		r.bays.append(_fresh_bay(i, name, 0.0))
	# HS1: a fourth name is the east wall's bay. Without one there is no such bay at all.
	if names.size() > Prison.REC_EAST_BAY and machine(StringName(str(names[Prison.REC_EAST_BAY]))) != null:
		r.bays.append(_fresh_bay(Prison.REC_EAST_BAY, StringName(str(names[Prison.REC_EAST_BAY])), 0.0))
	s.recreation = r
	return s

static func _fresh_bay(i: int, name: StringName, t: float) -> Dictionary:
	return {"bay": i, "machine": name, "state": &"idle", "since": t, "n": [], "k": {}, "open": true}

static func _tuning_f(s: Run.RunState, id: StringName, fallback: float) -> float:
	return Settings.f(s.tuning, id, fallback)

# ---------------------------------------------------------------------------------------------
# The allowance.

static func _credits(s: Run.RunState, id: String) -> int:
	var w: Upgrades.UpgradeState = s.wallets.get(id)
	return w.credits if w != null else 0

## What player `id` banked today: their share of the day settled at BANK (0 before, or on a wipe).
static func banked_today(s: Run.RunState, id: String) -> int:
	if s.day_result is Dictionary:
		var shares: Variant = (s.day_result as Dictionary).get("shares", {})
		if shares is Dictionary:
			return int((shares as Dictionary).get(id, 0))
	return 0

## The cap before savings: max(min, share% of today's bank).
static func full_cap(s: Run.RunState, id: String) -> int:
	var least := int(_tuning_f(s, &"rec.allowance_min", ALLOWANCE_MIN))
	var share := int(_tuning_f(s, &"rec.allowance_share", ALLOWANCE_SHARE))
	return maxi(least, banked_today(s, id) * share / 100)

## The cap a player would get if they staked now: the full cap, never more than their credits.
static func cap_now(s: Run.RunState, id: String) -> int:
	return clampi(full_cap(s, id), 0, _credits(s, id))

## RC1: the percent steps (data "stake_pcts", each 1 to 100, rising), or STAKE_PCTS when the data has none fit.
static func stake_pcts() -> Array[int]:
	var v: Variant = data().get("stake_pcts")
	var out: Array[int] = []
	if v is Array:
		for x: Variant in v:
			if not (x is int or x is float) or float(x) != floorf(float(x)) or int(x) < 1 or int(x) > 100 \
					or (not out.is_empty() and int(x) <= out[-1]):
				return STAKE_PCTS.duplicate()
			out.append(int(x))
	return out if not out.is_empty() else STAKE_PCTS.duplicate()

## Whether data/recreation.json's "stake_pcts" is present and fit (server/data_check.gd).
static func stake_pcts_ok() -> bool:
	var v: Variant = data().get("stake_pcts")
	var got := stake_pcts()
	if not v is Array or (v as Array).size() != got.size():
		return false
	for i in got.size():
		if not (v[i] is int or v[i] is float) or float(v[i]) != float(got[i]):
			return false
	return true

## RC1: the machine's stake step: the smallest stake whose every pay on the plate is a whole credit (the least common
## multiple of the pays' denominators: 2 at TWENTY-ONE, whose natural pays 5 for 2; 1 elsewhere).
static func stake_step(p: Dictionary) -> int:
	var step := 1
	for l: Dictionary in p.get("lines", []):
		var d := maxi(1, Ask.pays_of(l)[1])
		step = step * d / _gcd(step, d)
	return step

## RC1: the stakes offered for `left` credits still allowed: each percent of it rounded down to the step, at least one
## step, at most STAKE_MAX, repeats dropped, rising. Nothing when `left` is under one step.
static func pct_stakes(left: int, p: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var step := stake_step(p)
	if left < step:
		return out
	for pct in stake_pcts():
		var v := left * pct / 100
		v = clampi(v / step * step, step, STAKE_MAX / step * step)
		if not out.has(v):
			out.append(v)
	return out

## RC1b: the stake percent `pct` of `left` stands for (as pct_stakes rounds it), or 0 when `left` is under one step.
static func pct_stake(left: int, p: Dictionary, pct: int) -> int:
	var step := stake_step(p)
	if left < step:
		return 0
	return clampi(left * pct / 100 / step * step, step, STAKE_MAX / step * step)

## RC1b: why the host refuses `stake` with percentage stakes on ("" when it takes it). It takes a whole number of the
## machine's steps, at least one, no more than what is still allowed tonight (`left`, pct_left), STAKE_MAX and the
## credits. Every stake pct_stakes offers is one, and so is any other step inside those limits, so a stake from a list
## a frame old (the credits changed before the tick) is not refused while it still fits. Past the credits it is "poor"
## (the screen names the savings); anything else "stake".
static func pct_refusal(left: int, credits: int, p: Dictionary, stake: int) -> String:
	var step := stake_step(p)
	if stake < step or stake % step != 0 or stake > STAKE_MAX:
		return "stake"
	if stake > credits:
		return "poor"
	if stake > left:
		return "stake"
	return ""

## RC1: the percent each of pct_stakes(left, p)'s stakes stands for, for the prompt ("F  STAKE 100 (25%)"): stake ->
## the largest percent in stake_pcts() that gives it (several give one stake when they round to the same, or are
## raised to one step or cut to STAKE_MAX).
static func pct_of_stakes(left: int, p: Dictionary) -> Dictionary:
	var out := {}
	var step := stake_step(p)
	if left < step:
		return out
	for pct in stake_pcts():
		var v := clampi(left * pct / 100 / step * step, step, STAKE_MAX / step * step)
		out[v] = maxi(int(out.get(v, 0)), pct)
	return out

## Whether a double of `stake` would be booked (the base's raise): the same again fits what is still allowed tonight
## after the stake (`left_after`) and the credits. The screens ask this before offering it.
static func double_ok(left_after: int, credits: int, stake: int) -> bool:
	return stake > 0 and stake <= left_after and stake <= credits

## RC1: what player `id` may still stake tonight, the base of the percents: the allowance left, never more than their
## credits.
static func pct_left(s: Run.RunState, id: String) -> int:
	return mini(int(allowance(s, id)["left"]), _credits(s, id))

## {"cap", "staked", "left"}: the day's allowance (the cap fixed at the first stake taken; before it, what it would be).
static func allowance(s: Run.RunState, id: String) -> Dictionary:
	var cap := cap_now(s, id)
	var staked := 0
	var r: RecState = s.recreation
	if r != null and r.allow.has(id):
		cap = int(r.allow[id]["cap"])
		staked = int(r.allow[id]["staked"])
	return {"cap": cap, "staked": staked, "left": maxi(0, cap - staked)}

# ---------------------------------------------------------------------------------------------
# The step.

## Which bay player body `b` is at (its machine's reach of the bay's front, in the room), or -1.
static func bay_at(s: Run.RunState, r: RecState, b: Move.Body) -> int:
	if b == null or b.level != 0 or s.plan == null or s.plan.width != Prison.REC_WIDTH:
		return -1
	var cs := float(s.plan.cell_size)
	if not Prison.in_rec_room(Vector2i(floori(b.x / cs), floori(b.z / cs))):
		return -1
	var best := -1
	var best_d := INF
	for bay in r.bays:
		var name := StringName(bay["machine"])
		if name == &"":
			continue
		var m := machine(name)
		var d := Prison.rec_bay_front_dist(int(bay["bay"]), b.x, b.z)
		if d <= m.reach(cfg(name)) + 1e-6 and d < best_d:
			best = int(bay["bay"])
			best_d = d
	return best

static func _body_of(s: Run.RunState, id: String) -> Move.Body:
	for p in s.players:
		if p.id == id:
			return p.body
	return null

static func _open_play_of(r: RecState, id: String) -> Dictionary:
	for p in r.plays:
		if str(p["player"]) == id and not bool(p["done"]):
			return p
	return {}

static func _set_credits(s: Run.RunState, id: String, delta: int) -> int:
	var wallets := s.wallets.duplicate()
	var w: Upgrades.UpgradeState = wallets.get(id)
	var nw := w.copy() if w != null else Upgrades.UpgradeState.make(0)
	nw.credits += delta
	wallets[id] = nw
	s.wallets = wallets
	return nw.credits

## A context for one machine call: the ask, its raise booked against this run.
static func _ask_for(s: Run.RunState, r: RecState, t: float, name: StringName, events: Array[Dictionary]) -> Ask:
	var a := Ask.new()
	a.t = t
	a.tuning = s.tuning
	a.reveal_max = _tuning_f(s, &"rec.reveal_max", REVEAL_MAX)
	a.space = _space_of(machine(name), cfg(name))
	a._cfg = cfg(name)
	a._plate = machine(name).plate(a._cfg)
	# RC1: with percentage stakes the pay limit follows the stake.
	a.pct = s.rec_pct
	a.events = events
	a.booked = r.booked
	a.raise_fn = func(play: Dictionary, extra: int) -> bool:
		var id := str(play["player"])
		var al: Dictionary = r.allow.get(id, {"cap": 0, "staked": 0})
		if (int(al["staked"]) + extra > int(al["cap"]) and test_break != "no_cap") or extra > _credits(s, id):
			events.append({"type": "recRefused", "t": t, "playerId": id, "why": "spent" if extra <= _credits(s, id) else "poor"})
			return false
		al["staked"] = int(al["staked"]) + extra
		r.allow[id] = al
		var b: Dictionary = r.booked.get(int(play["id"]), {})
		b["stake"] = int(b.get("stake", play["stake"])) + extra
		r.booked[int(play["id"])] = b
		play["stake"] = int(b["stake"])
		_set_credits(s, id, -extra)
		events.append({"type": "recRaised", "t": t, "playerId": id, "play": int(play["id"]), "extra": extra, "left": int(al["cap"]) - int(al["staked"])})
		return true
	return a

## After every machine call: the money fields back to the base's booked copies, "n" cut to N_MAX, and a draw left
## undecided by a machine that is not played by choice reported (each a fault: an engine error).
static func _guard(r: RecState, name: StringName, bay: Dictionary, a: Ask) -> void:
	var choice := bool(a._plate.get("played_well", false))
	for p in r.plays:
		if bool(p["done"]) or int(p["bay"]) != int(bay["bay"]):
			continue
		var id := int(p["id"])
		var b: Dictionary = r.booked.get(id, {})
		if b.is_empty():
			continue
		for key: String in ["stake", "line", "pay", "reveal"]:
			if str(p.get(key)) != str(b[key]):
				Ask.fault("recreation: %s wrote the play's %s itself (%s, booked %s); the booked copy stands" % [String(name), key, str(p.get(key)), str(b[key])])
				p[key] = b[key]
		if p.get("n") is Array and (p["n"] as Array).size() > N_MAX:
			Ask.fault("recreation: %s put %d numbers in a play's n (at most %d)" % [String(name), (p["n"] as Array).size(), N_MAX])
			p["n"] = (p["n"] as Array).slice(0, N_MAX)
		if a.drew.has(id) and str(b["line"]) == "" and not choice:
			Ask.fault("recreation: %s drew for play %d without deciding it in the same call" % [String(name), id])
		if a.drew.has(id):
			p["drawn"] = true
	if bay.get("n") is Array and (bay["n"] as Array).size() > N_MAX:
		Ask.fault("recreation: %s put %d numbers in its bay's n (at most %d)" % [String(name), (bay["n"] as Array).size(), N_MAX])
		bay["n"] = (bay["n"] as Array).slice(0, N_MAX)

## Every bay idle with nothing kept (as a fresh evening leaves it).
static func _bays_fresh(r: RecState) -> bool:
	for b in r.bays:
		if StringName(b["state"]) != &"idle" or not (b["n"] as Array).is_empty() or not (b["k"] as Dictionary).is_empty():
			return false
	return true

static func _bay_of(r: RecState, i: int) -> Dictionary:
	for b in r.bays:
		if int(b["bay"]) == i:
			return b
	return {}

## One tick on the tick's new state `s` (a copy the caller owns): requests, machines, reveals, lights out.
static func step(s: Run.RunState, inputs: Array[Run.PlayerInput], _dt: float, events: Array[Dictionary]) -> void:
	var r0: RecState = s.recreation
	if r0 == null:
		return
	var t := s.t
	var home := Run.at_home(s)
	# Closed: lights out, and the morning wake in the cells (the shop's) after it.
	var waking := s.shop and s.shop_state != null and (s.shop_state as Shop.ShopState).wake_until >= 0.0
	var dark := s.lights_out_t >= 0.0 or (s.bed != null and Day.is_lights_out(s.bed, t)) or waking
	# Nothing to do: away from home with nothing open and the night's record already cleared.
	# G2F (the G2 mechanics judge): the allowance and the play numbers belong to the day, not to the visit home, so they
	# are kept on leaving and cleared only when the day changes (below): a second visit home in one day can never repeat
	# a result or refill the allowance.
	if not home and r0.plays.is_empty() and r0.ledger.is_empty() and _bays_fresh(r0):
		return
	var r := r0.copy()
	s.recreation = r
	if not home:
		_settle_all(s, r, t, events, "away")
		r.plays = []
		r.booked = {}
		r.ledger = []
		for i in r.bays.size():
			r.bays[i] = _fresh_bay(int(r.bays[i]["bay"]), StringName(r.bays[i]["machine"]), t)
		return
	if r.day != s.day_index:
		r.day = s.day_index
		r.ledger = []
		r.allow = {}
		r.counts = {}
	# Who has gone: a player not in the run, or not on their feet at home, is settled as lights out settles them.
	var here := {}
	for p in s.players:
		if p.status == &"ok":
			here[p.id] = true
	for p in r.plays:
		if not bool(p["done"]) and not here.has(str(p["player"])):
			_close_play(s, r, p, t, events, "left")
	if dark:
		_settle_all(s, r, t, events, "wake" if waking and s.lights_out_t < 0.0 else "lights_out")
		for i in inputs:
			if i.inv_op in [&"stake", &"act"]:
				events.append({"type": "recRefused", "t": t, "playerId": i.id, "why": "closed"})
	else:
		var by_id := {}
		for i in inputs:
			by_id[i.id] = i
		for p in s.players:
			var i: Run.PlayerInput = by_id.get(p.id)
			if i == null or p.status != &"ok" or not (i.inv_op in [&"stake", &"act"]):
				continue
			_request(s, r, p, i, t, events)
		# The machines, bay by bay, then each open play.
		for bay in r.bays:
			var name := StringName(bay["machine"])
			if name == &"":
				continue
			var at_bay: Array = []
			for p in r.plays:
				if int(p["bay"]) == int(bay["bay"]) and not bool(p["done"]):
					at_bay.append(p)
			var m := machine(name)
			var a := _ask_for(s, r, t, name, events)
			if m.watches_feet():
				for p: Dictionary in at_bay:
					if bay_at(s, r, _body_of(s, str(p["player"]))) != int(bay["bay"]):
						a.away[int(p["id"])] = true
			m.bay_step(bay, at_bay, t, a)
			_guard(r, name, bay, a)
			for p: Dictionary in at_bay:
				if a.back.has(int(p["id"])):
					_settle_one(s, r, p, t, events, true, "walked")
			for p: Dictionary in at_bay:
				if not bool(p["done"]) and str(r.booked.get(int(p["id"]), {}).get("line", "")) == "":
					a = _ask_for(s, r, t, name, events)
					m.step(p, t, a)
					_guard(r, name, bay, a)
	# Reveals due: pay what was decided.
	for p in r.plays:
		if not bool(p["done"]) and str(p["line"]) != "" and float(p["reveal"]) <= t + 1e-9:
			_settle_one(s, r, p, t, events, false)
	# Forget plays settled long enough ago.
	var keep := _tuning_f(s, &"rec.keep_shown", KEEP_SHOWN)
	var kept: Array[Dictionary] = []
	for p in r.plays:
		if not bool(p["done"]) or t - float(p["settled"]) < keep - 1e-9:
			kept.append(p)
	r.plays = kept

static func _request(s: Run.RunState, r: RecState, p: Run.RunPlayer, i: Run.PlayerInput, t: float, events: Array[Dictionary]) -> void:
	var refuse := func(why: String) -> void:
		events.append({"type": "recRefused", "t": t, "playerId": p.id, "why": why})
	if s.bed != null and s.bed.in_bed.has(p.id):
		refuse.call("busy")
		return
	var bay := bay_at(s, r, p.body)
	var open := _open_play_of(r, p.id)
	if i.inv_op == &"act":
		var a := int(i.inv_arg) if i.inv_arg is int or i.inv_arg is float else -1
		if open.is_empty() or a < 0 or a > ACT_MAX:
			refuse.call("nothing")
			return
		if int(open["bay"]) != bay:
			refuse.call("bay")
			return
		var name := StringName(open["machine"])
		var ask := _ask_for(s, r, t, name, events)
		machine(name).act(open, a, ask)
		_guard(r, name, _bay_of(r, bay), ask)
		return
	# A stake.
	var stake := int(i.inv_arg) if i.inv_arg is int or i.inv_arg is float else -1
	if bay < 0:
		refuse.call("bay")
		return
	if not open.is_empty():
		refuse.call("open")
		return
	var bay_rec := _bay_of(r, bay)
	if not bool(bay_rec.get("open", true)):
		refuse.call("closed")
		return
	var name := StringName(bay_rec["machine"])
	var m := machine(name)
	var c := cfg(name)
	# Seats: past the machine's seats the bay is in use (the first other player in it is named).
	var others: Array[String] = []
	for q in r.plays:
		if int(q["bay"]) == bay and not bool(q["done"]) and str(q["player"]) != p.id and not others.has(str(q["player"])):
			others.append(str(q["player"]))
	if others.size() >= maxi(1, m.seats(c)):
		events.append({"type": "recRefused", "t": t, "playerId": p.id, "why": "in use", "by": others[0]})
		return
	var stakes: Array = m.plate(c).get("stakes", [])
	if s.rec_pct:
		# RC1b: any whole-step stake inside what is still allowed, the wire's limit and the credits (pct_refusal), so a
		# stake from the list a frame old is not refused.
		var no := pct_refusal(pct_left(s, p.id), _credits(s, p.id), m.plate(c), stake)
		if no != "":
			refuse.call(no)
			return
	elif not stakes.has(stake) and not stakes.has(float(stake)):
		refuse.call("stake")
		return
	# The cap is fixed by the first stake TAKEN: a refused first stake stores nothing.
	var al: Dictionary = r.allow.get(p.id, {})
	var first := al.is_empty()
	if first:
		al = {"cap": cap_now(s, p.id), "staked": 0}
	if stake > _credits(s, p.id) or (first and stake > int(al["cap"]) and int(al["cap"]) < full_cap(s, p.id)):
		refuse.call("poor")
		return
	if int(al["staked"]) + stake > int(al["cap"]) and test_break != "no_cap":
		refuse.call("spent")
		return
	al["staked"] = int(al["staked"]) + stake
	r.allow[p.id] = al
	var key := "%s|%s" % [p.id, String(name)]
	var number := int(r.counts.get(key, 0)) + 1
	r.counts[key] = number
	r.seq += 1
	var play := {"id": r.seq, "player": p.id, "bay": bay, "machine": name, "number": number,
		"seed": seed_of(s.base_seed, r.secret, s.day_index, p.id, name, number), "stake": stake, "state": &"open", "since": t,
		"n": [], "k": {}, "line": "", "pay": 0, "reveal": -1.0, "done": false, "settled": -1.0, "drawn": false}
	r.booked[r.seq] = {"stake": stake, "line": "", "pay": 0, "reveal": -1.0}
	_set_credits(s, p.id, -stake)
	r.plays.append(play)
	events.append({"type": "recStaked", "t": t, "playerId": p.id, "play": r.seq, "bay": bay, "machine": String(name), "stake": stake, "left": int(al["cap"]) - int(al["staked"])})
	var ask := _ask_for(s, r, t, name, events)
	m.begin(play, ask)
	_guard(r, name, bay_rec, ask)

## Pays a decided play now, or refunds an undecided one (`refund_undecided`; else an undecided play is left open).
## The money is the base's booked copy, never the machine's record.
static func _settle_one(s: Run.RunState, r: RecState, p: Dictionary, t: float, events: Array[Dictionary], refund_undecided: bool, closed := "") -> void:
	var id := str(p["player"])
	var b: Dictionary = r.booked.get(int(p["id"]), {"stake": int(p["stake"]), "line": str(p["line"]), "pay": int(p["pay"]), "reveal": float(p["reveal"])})
	var decided := str(b["line"]) != ""
	if not decided and not refund_undecided:
		return
	var how := "paid" if decided else "refund"
	var stake := int(b["stake"])
	var back := int(b["pay"]) if decided else stake
	if not decided and test_break == "no_refund":
		back = 0
	if not decided:
		var al: Dictionary = r.allow.get(id, {"cap": 0, "staked": 0})
		al["staked"] = maxi(0, int(al["staked"]) - stake)
		r.allow[id] = al
	var credits := _set_credits(s, id, back) if back != 0 else _credits(s, id)
	p["stake"] = stake
	p["line"] = str(b["line"])
	p["pay"] = int(b["pay"])
	p["done"] = true
	p["settled"] = t
	if decided:
		p["reveal"] = minf(float(b["reveal"]), t)
	r.booked.erase(int(p["id"]))
	r.ledger.append({"play": int(p["id"]), "player": id, "machine": String(p["machine"]), "stake": stake,
		"pay": back if decided else 0, "line": str(p["line"]), "how": how, "t": t})
	# `closed`: "" at the play's own reveal, else what closed it early ("lights_out", "wake", "left", "away"), so the
	# player's screen can say where the stake went.
	events.append({"type": "recSettled", "t": t, "playerId": id, "play": int(p["id"]), "bay": int(p["bay"]), "machine": String(p["machine"]),
		"stake": stake, "pay": back, "line": str(p["line"]), "how": how, "credits": credits, "closed": closed})

## One open play closed as lights out closes it: its machine decides what its rules say, then paid or refunded.
static func _close_play(s: Run.RunState, r: RecState, p: Dictionary, t: float, events: Array[Dictionary], why := "lights_out") -> void:
	if bool(p["done"]):
		return
	var name := StringName(p["machine"])
	var m := machine(name)
	if m != null and str(r.booked.get(int(p["id"]), {}).get("line", p["line"])) == "":
		var a := _ask_for(s, r, t, name, events)
		m.lights_out(p, a)
		_guard(r, name, _bay_of(r, int(p["bay"])), a)
		if str(r.booked.get(int(p["id"]), {}).get("line", "")) == "" and bool(p.get("drawn", false)):
			Ask.fault("recreation: %s left play %d undecided at lights out after drawing for it (refunded)" % [String(name), int(p["id"])])
	_settle_one(s, r, p, t, events, true, why)

## Lights out, the morning wake, or the crew leaving home: every open play closed.
static func _settle_all(s: Run.RunState, r: RecState, t: float, events: Array[Dictionary], why := "lights_out") -> void:
	for p in r.plays:
		_close_play(s, r, p, t, events, why)

## Settles every open play as lights out does (a copy of the room on `s`, which the caller owns).
static func lights_out_now(s: Run.RunState, t: float, events: Array[Dictionary]) -> void:
	if s.recreation == null:
		return
	var r := (s.recreation as RecState).copy()
	s.recreation = r
	_settle_all(s, r, t, events)

# ---------------------------------------------------------------------------------------------
# The block, the award.

## Each player's credits given back over the whole night (staked minus paid on settled plays, refunds aside).
static func given_of(r: RecState) -> Dictionary:
	var given := {}
	for l in r.ledger:
		if str(l["how"]) == "paid":
			given[str(l["player"])] = int(given.get(str(l["player"]), 0)) + int(l["stake"]) - int(l["pay"])
	return given

## The snapshot's "rec" block (CONTRACT.md section 4), or null when the flag is off or the crew is not at home.
static func block(s: Run.RunState) -> Variant:
	var r: RecState = s.recreation
	if r == null or not Run.at_home(s):
		return null
	var bays := []
	for b in r.bays:
		bays.append([int(b["bay"]), String(b["machine"]), String(b["state"]), float(b["since"]), (b["n"] as Array).slice(0, N_MAX)])
	var plays := []
	# Never more than the wire carries (PLAYS_MAX): every open play first, then the newest settled ones.
	var shown: Array[Dictionary] = []
	for p in r.plays:
		if not bool(p["done"]):
			shown.append(p)
	var settled_ones: Array[Dictionary] = []
	for p in r.plays:
		if bool(p["done"]):
			settled_ones.append(p)
	settled_ones.reverse()
	for p in settled_ones:
		if shown.size() >= PLAYS_MAX:
			break
		shown.append(p)
	shown = shown.slice(0, PLAYS_MAX)
	shown.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["id"]) < int(y["id"]))
	for p in shown:
		plays.append([int(p["id"]), str(p["player"]), int(p["bay"]), String(p["machine"]), int(p["stake"]), String(p["state"]),
			float(p["since"]), (p["n"] as Array).slice(0, N_MAX), str(p["line"]), int(p["pay"]), float(p["reveal"])])
	var allow := []
	var ids: Array[String] = []
	for p in s.players:
		ids.append(p.id)
	ids.sort()
	for id in ids:
		var a := allowance(s, id)
		allow.append([id, int(a["cap"]), int(a["staked"])])
	var ledger := []
	for i in range(maxi(0, r.ledger.size() - LEDGER_SHOWN), r.ledger.size()):
		var l: Dictionary = r.ledger[i]
		ledger.append([int(l["play"]), str(l["player"]), str(l["machine"]), int(l["stake"]), int(l["pay"]), str(l["line"]), str(l["how"])])
	var given := []
	var g := given_of(r)
	var gids: Array = g.keys()
	gids.sort()
	for id: String in gids:
		given.append([id, int(g[id])])
	var out := {"bays": bays, "plays": plays, "allow": allow, "ledger": ledger, "given": given}
	if s.rec_pct:
		# RC1: percentage stakes (only with the flag: without it the block is exactly as before).
		out["pct"] = true
	return out

## The award from {player: given back} (or the block's "given" rows): the most given back, at least 1; ties to the
## first id in sorted order.
static func award_from(given: Variant) -> Dictionary:
	var g := {}
	if given is Dictionary:
		g = given
	elif given is Array:
		for row: Variant in given:
			g[str(row[0])] = int(row[1])
	var ids: Array = g.keys()
	ids.sort()
	var best := ""
	var most := 0
	for id: String in ids:
		if int(g[id]) > most:
			most = int(g[id])
			best = id
	if best == "":
		return {}
	var a: Dictionary = data().get("award", {})
	return {"player": best, "n": most, "title": str(a.get("title", "")), "line": str(a.get("line", ""))}

static func award(s: Run.RunState) -> Dictionary:
	var r: RecState = s.recreation
	return award_from(given_of(r)) if r != null else {}

# ---------------------------------------------------------------------------------------------
# The plate and its check.

## "47 IN 100" for [47, 100].
static func chance_text(c: Array) -> String:
	return "%d IN %d" % [int(c[0]), int(c[1])]

## "PAYS 2 FOR 1." / "PAYS 5 FOR 2." / "" for nothing back.
static func pays_text(line: Dictionary) -> String:
	var pq := Ask.pays_of(line)
	if pq[0] <= 0:
		return ""
	return " PAYS %d FOR %d." % [pq[0], pq[1]]

## Every word the plate prints, in order: the title, the stakes, each line with its chance and pay, the return.
static func plate_lines(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	out.append(str(p.get("title", "")))
	var st := PackedStringArray()
	for v: Variant in p.get("stakes", []):
		st.append(str(int(v)))
	if st.size() == 1:
		out.append("STAKE %s." % st[0])
	elif st.size() > 1:
		out.append("STAKE %s OR %s." % [", ".join(st.slice(0, st.size() - 1)), st[st.size() - 1]])
	for l: Dictionary in p.get("lines", []):
		if bool(l.get("rest", false)):
			continue
		out.append("%s: %s.%s" % [str(l["text"]), chance_text(l["in"]), pays_text(l)])
	out.append("%sRETURNS %d IN 100." % [PLAYED_WELL_TEXT if bool(p.get("played_well", false)) else "", int(p.get("returns", 0))])
	return out

## The plate as a printed table (G2F, the lead's ruling: never wrapped), for a plate whose every chance is over one
## total and every pay is "n for 1": the title, the stakes, the units once in two header rows, one row per line (its
## short name left, its count in the total and its pay right-aligned), the total, the return. TABLE_COLS characters a
## row at most. [] for any other plate (played well, mixed totals, a pay of n for 2): that plate prints plate_lines.
## G4: a plate of several bets ("bets": the wheel's colour and number) prints each bet's own chance over the same total,
## so its rows need not sum to it; its "rest" line (what a bet loses to otherwise) is never printed.
const TABLE_COLS := 23
const TABLE_NAME := 10
const TABLE_COUNT := 7
static func plate_table(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var lines: Array = p.get("lines", [])
	if bool(p.get("played_well", false)) or lines.is_empty():
		return out
	var total := int((lines[0] as Dictionary)["in"][1])
	var sum := 0
	var printed: Array = lines.filter(func(l: Dictionary) -> bool: return not bool(l.get("rest", false)))
	for l: Dictionary in printed:
		if int(l["in"][1]) != total or Ask.pays_of(l)[1] != 1 or str(l.get("short", l["text"])).length() > TABLE_NAME:
			return out
		sum += int(l["in"][0])
	if sum != total and not bool(p.get("bets", false)):
		return out
	var pay_w := TABLE_COLS - TABLE_NAME - TABLE_COUNT - 1
	var row := func(a: String, b: String, c: String) -> String:
		return (a.rpad(TABLE_NAME) + b.lpad(TABLE_COUNT) + " " + c.lpad(pay_w)).strip_edges(false, true)
	out.append(str(p.get("title", "")))
	var st := PackedStringArray()
	for v: Variant in p.get("stakes", []):
		st.append(str(int(v)))
	if st.size() == 1:
		out.append("STAKE %s" % st[0])
	elif st.size() > 1:
		out.append("STAKE %s OR %s" % [", ".join(st.slice(0, st.size() - 1)), st[st.size() - 1]])
	out.append(row.call("", "IN %d" % total, "PAYS"))
	for l: Dictionary in printed:
		var pq := Ask.pays_of(l)
		out.append(row.call(str(l.get("short", l["text"])), str(int(l["in"][0])), str(maxi(0, pq[0]))))
	out.append("")
	out.append("RETURNS %d IN 100" % int(p.get("returns", 0)))
	return out

## The rows a bay's plate prints (client/prison_view.gd print_plate, and the same rows crisp on the HUD): the table
## when the plate is one, else plate_lines.
## G3: a plate that carries its own printed rows ("rows": TWENTY-ONE's, whose odds are the hand's own) prints those.
## RC1: `pct` (percentage stakes) leaves the stake row out: the stake is chosen at the bay, and the prompt shows it.
static func plate_rows(p: Dictionary, pct := false) -> Array[String]:
	if p.get("rows") is Array:
		var own: Array[String] = []
		for r: Variant in p["rows"]:
			if pct and str(r).begins_with("STAKE "):
				continue
			own.append(str(r))
		return own
	var q := p
	if pct:
		q = p.duplicate()
		q["stakes"] = []
	var t := plate_table(q)
	return t if not t.is_empty() else plate_lines(q)

## The plate's own sums: {"ok", "why"}: returns 90..96; every pay a whole [num, den] (never variable); every printed
## stake times every pay a whole credit and within the machine's max_pay (`c`, its data block); the chances summing to
## exactly 1; the printed return the lines' expectation to the printed rounding (within 0.5).
static func plate_sums(p: Dictionary, c: Dictionary = {}) -> Dictionary:
	var ret := int(p.get("returns", 0))
	if ret < 90 or ret > 96:
		return {"ok": false, "why": "returns %d is outside 90..96" % ret}
	var stakes: Array = p.get("stakes", [])
	var most := int(c.get("max_pay", 0))
	var num := 0
	var den := 1
	var expect := 0.0
	for l: Dictionary in p.get("lines", []):
		var ch: Array = l["in"]
		if int(ch[1]) <= 0 or int(ch[0]) < 0:
			return {"ok": false, "why": "line %s has no chance" % str(l["id"])}
		var pq := Ask.pays_of(l)
		if pq[0] < 0:
			return {"ok": false, "why": "line %s pays %s, not a whole n or [num, den]" % [str(l["id"]), str(l.get("pays"))]}
		for st: Variant in stakes:
			if int(st) * pq[0] % pq[1] != 0:
				return {"ok": false, "why": "line %s pays %d for %d: a stake of %d is not a whole credit" % [str(l["id"]), pq[0], pq[1], int(st)]}
			if most > 0 and int(st) * pq[0] / pq[1] > most:
				return {"ok": false, "why": "line %s at stake %d pays %d, past max_pay %d" % [str(l["id"]), int(st), int(st) * pq[0] / pq[1], most]}
		# The exact sum of the chances, as a fraction.
		num = num * int(ch[1]) + int(ch[0]) * den
		den = den * int(ch[1])
		var g := _gcd(num, den)
		num /= g
		den /= g
		expect += float(ch[0]) / float(ch[1]) * float(pq[0]) / float(pq[1])
	if num != den:
		return {"ok": false, "why": "the chances sum to %d/%d, not 1" % [num, den]}
	if absf(expect * 100.0 - float(ret)) > 0.5:
		return {"ok": false, "why": "the lines return %.2f, the plate says %d" % [expect * 100.0, ret]}
	return {"ok": true, "why": ""}

static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var t := a % b
		a = b
		b = t
	return maxi(1, absi(a))

## A machine's declared outcome space as {label: [lo, hi]} (the ask's range check).
static func _space_of(m: Machine, c: Dictionary) -> Dictionary:
	var out := {}
	if m == null:
		return out
	for o: Array in m.outcomes(c):
		out[str(o[0])] = [int(o[1]), int(o[2])]
	return out

## A checker's play looks like a play in the game: a player id of the game's shape, a seed of the game's shape with a
## secret of its own (the check's text hashed), so a machine cannot tell it is being checked (it must not look anyway).
static func _sim_play(n: int, seed: String, _secret: String, name: StringName, stake: int) -> Dictionary:
	return {"id": n, "player": "p%d" % (n % 4), "bay": 0, "machine": name, "number": floori(n / 4.0) + 1,
		"seed": seed_of(seed, seed.sha256_text().left(32), 1 + floori(n / 400.0), "p%d" % (n % 4), name, n), "stake": stake, "state": &"open", "since": 0.0,
		"n": [], "k": {}, "line": "", "pay": 0, "reveal": -1.0, "done": false, "settled": -1.0, "drawn": false}

static func _sim_ask(c: Dictionary, p: Dictionary, booked: Dictionary, events: Array[Dictionary], space: Dictionary = {}) -> Ask:
	var a := Ask.new()
	a.space = space
	a.reveal_max = REVEAL_MAX
	a._cfg = c
	a._plate = p
	a.events = events
	a.booked = booked
	a.raise_fn = func(pl: Dictionary, extra: int) -> bool:
		var b: Dictionary = booked.get(int(pl["id"]), {})
		b["stake"] = int(b["stake"]) + extra
		pl["stake"] = int(b["stake"])
		return true
	return a

## Plays one round of `seats` plays (one stake) until each is decided, the machine's `auto` acting; `fixed` fixes
## every roll (enumeration). Returns the plays, or [] when one never decided.
static func _round(m: Machine, c: Dictionary, p: Dictionary, first_id: int, seats: int, stake: int, seed: String, fixed: Dictionary, missing: Dictionary) -> Array:
	var booked := {}
	var events: Array[Dictionary] = []
	var plays: Array = []
	var bay := _fresh_bay(0, m.machine_name(), 0.0)
	var t := 0.0
	var space := _space_of(m, c)
	for k in seats:
		var play := _sim_play(first_id + k, seed, "", m.machine_name(), stake)
		booked[int(play["id"])] = {"stake": stake, "line": "", "pay": 0, "reveal": -1.0}
		plays.append(play)
		var a := _sim_ask(c, p, booked, events, space)
		a.fixed = fixed
		m.begin(play, a)
		_note_missing(missing, a)
	while t < SIM_MAX_SECONDS:
		var open: Array = []
		for play: Dictionary in plays:
			if str(booked[int(play["id"])]["line"]) == "":
				open.append(play)
		if open.is_empty():
			break
		for play: Dictionary in open:
			var act := m.auto(play, c)
			if act >= 0:
				var a := _sim_ask(c, p, booked, events, space)
				a.t = t
				a.fixed = fixed
				m.act(play, act, a)
				_note_missing(missing, a)
		var ab := _sim_ask(c, p, booked, events, space)
		ab.t = t
		ab.fixed = fixed
		m.bay_step(bay, open, t, ab)
		_note_missing(missing, ab)
		for play: Dictionary in open:
			if str(booked[int(play["id"])]["line"]) == "":
				var a2 := _sim_ask(c, p, booked, events, space)
				a2.t = t
				a2.fixed = fixed
				m.step(play, t, a2)
				_note_missing(missing, a2)
		t += SIM_DT
		events.clear()
	for play: Dictionary in plays:
		var b: Dictionary = booked[int(play["id"])]
		if str(b["line"]) == "":
			return []
		play["line"] = b["line"]
		play["pay"] = b["pay"]
		play["stake"] = b["stake"]
	return plays

## Labels rolled outside the outcome space, and declared labels rolled with another range ("flip 0..100").
static func _note_missing(missing: Dictionary, a: Ask) -> void:
	missing.merge(a.missing)
	for label: String in a.bad_range:
		missing["%s %d..%d" % [label, int(a.bad_range[label][0]), int(a.bad_range[label][1])]] = true

## The exact check (CONTRACT.md section 5): every combination of the machine's declared outcome space played once,
## each equally likely. {"ok", "why", "returns": the exact return in 100, "counts": {line: count}, "total"}.
static func check_exact(m: Machine, c: Dictionary) -> Dictionary:
	var p := m.plate(c)
	var space := m.outcomes(c)
	var total := 1
	for o: Array in space:
		total *= int(o[2]) - int(o[1]) + 1
	if space.is_empty() or total <= 0 or total > ENUM_MAX:
		return {"ok": false, "why": "no outcome space to enumerate (%d combinations)" % total, "returns": 0.0, "counts": {}, "total": total}
	# Every printed stake is enumerated on its own: a machine whose odds change with the stake is held at each one.
	var stakes: Array = p.get("stakes", [1])
	var counts := {}
	var exact := 0.0
	for st: Variant in stakes:
		var one := _check_exact_at(m, c, p, space, total, int(st))
		if not bool(one["ok"]):
			return one
		counts = one["counts"]
		exact = float(one["returns"])
	return {"ok": true, "why": "", "returns": exact, "counts": counts, "total": total}

static func _check_exact_at(m: Machine, c: Dictionary, p: Dictionary, space: Array, total: int, stake: int) -> Dictionary:
	var counts := {}
	var pay_num := 0
	var missing := {}
	var fixed := {}
	for k in total:
		var rest := k
		for o: Array in space:
			var size := int(o[2]) - int(o[1]) + 1
			fixed[str(o[0])] = int(o[1]) + rest % size
			rest /= size
		var got := _round(m, c, p, k + 1, 1, stake, "enum", fixed, missing)
		if got.is_empty():
			return {"ok": false, "why": "combination %s never decided" % str(fixed), "returns": 0.0, "counts": counts, "total": total}
		var play: Dictionary = got[0]
		counts[str(play["line"])] = int(counts.get(str(play["line"]), 0)) + 1
		pay_num += int(play["pay"])
	if not missing.is_empty():
		return {"ok": false, "why": "it rolls labels or ranges outside its outcome space: %s" % str(missing.keys()), "returns": 0.0, "counts": counts, "total": total}
	var exact := 100.0 * float(pay_num) / float(stake * total)
	for l: Dictionary in p.get("lines", []):
		var ch: Array = l["in"]
		var got_n := int(counts.get(str(l["id"]), 0))
		if got_n * int(ch[1]) != int(ch[0]) * total:
			return {"ok": false, "why": "%s comes %d in %d at stake %d, the plate says %s" % [str(l["text"]), got_n, total, stake, chance_text(ch)], "returns": exact, "counts": counts, "total": total}
	for id: String in counts:
		var known := false
		for l: Dictionary in p.get("lines", []):
			known = known or str(l["id"]) == id
		if not known:
			return {"ok": false, "why": "result %s is not on the plate" % id, "returns": exact, "counts": counts, "total": total}
	if absf(exact - float(p.get("returns", 0))) > 0.5:
		return {"ok": false, "why": "it returns exactly %.3f in 100 at stake %d, the plate says %d" % [exact, stake, int(p.get("returns", 0))], "returns": exact, "counts": counts, "total": total}
	return {"ok": true, "why": "", "returns": exact, "counts": counts, "total": total}

## Holds machine `m` to its plate (CONTRACT.md section 5). A machine with an outcome space: its sums, the exact
## enumeration, then `plays` simulated plays as a second check (4.5 standard errors, at least 0.5 in 100 on the return;
## 4.5 standard errors plus 2 in 100 of the chance on each line). A machine played by choice: its plate says
## "played_well", and `plays` (a million) simulated plays of its best-play `auto` return within CHOICE_BAND of the
## plate. `seats` plays at once share every round (the wheel's riders, the table's seats), each on its own seed.
static func check_plate(m: Machine, c: Dictionary, plays: int, seed: String, seats: int = 1) -> Dictionary:
	var p := m.plate(c)
	var sums := plate_sums(p, c)
	if not bool(sums["ok"]):
		return {"ok": false, "why": str(sums["why"]), "returns": 0.0, "lines": {}}
	if seats > maxi(1, m.seats(c)):
		return {"ok": false, "why": "%d seats asked of a machine that seats %d" % [seats, m.seats(c)], "returns": 0.0, "lines": {}}
	var choice := bool(p.get("played_well", false))
	var space := m.outcomes(c)
	if choice == not space.is_empty():
		return {"ok": false, "why": "a machine either declares its outcome space or is played by choice (played_well), not both or neither", "returns": 0.0, "lines": {}}
	var exact := {}
	if not choice:
		exact = check_exact(m, c)
		if not bool(exact["ok"]):
			return {"ok": false, "why": "exact: " + str(exact["why"]), "returns": float(exact["returns"]), "lines": {}}
	var hits := {}
	for l: Dictionary in p.get("lines", []):
		hits[str(l["id"])] = 0
	var stakes: Array = p.get("stakes", [])
	var staked := 0.0
	var paid := 0.0
	var sum_r := 0.0
	var sum_r2 := 0.0
	var done := 0
	var n := 0
	var missing := {}
	while n < plays:
		var stake := int(stakes[(n / maxi(1, seats)) % stakes.size()])
		var got := _round(m, c, p, n + 1, seats, stake, seed, {}, missing)
		n += seats
		if got.is_empty():
			return {"ok": false, "why": "a round never decided", "returns": 0.0, "lines": {}}
		for play: Dictionary in got:
			var st := float(play["stake"])
			var pay := float(play["pay"])
			staked += st
			paid += pay
			sum_r += pay / st
			sum_r2 += (pay / st) * (pay / st)
			hits[str(play["line"])] = int(hits.get(str(play["line"]), 0)) + 1
			done += 1
	if not missing.is_empty():
		return {"ok": false, "why": "it rolls labels or ranges outside its outcome space: %s" % str(missing.keys()), "returns": 0.0, "lines": {}}
	var real := 100.0 * paid / staked if staked > 0.0 else 0.0
	var lines := {}
	for id: String in hits:
		lines[id] = [int(hits[id]), done]
	var mean := sum_r / float(done)
	var var_r := maxf(0.0, sum_r2 / float(done) - mean * mean)
	var band := CHOICE_BAND if choice else maxf(0.5, 4.5 * 100.0 * sqrt(var_r / float(done)))
	if absf(real - float(p["returns"])) > band:
		return {"ok": false, "why": "returns %.2f in 100, the plate says %d (band %.2f)" % [real, int(p["returns"]), band], "returns": real, "lines": lines}
	for l: Dictionary in p.get("lines", []):
		var q := float(l["in"][0]) / float(l["in"][1])
		var got_q := float(hits.get(str(l["id"]), 0)) / float(done)
		var tol := 4.5 * sqrt(q * (1.0 - q) / float(done)) + 0.02 * q
		if absf(got_q - q) > tol:
			return {"ok": false, "why": "%s came %.5f, the plate says %s" % [str(l["text"]), got_q, chance_text(l["in"])], "returns": real, "lines": lines}
	for id: String in hits:
		var known := false
		for l: Dictionary in p.get("lines", []):
			known = known or str(l["id"]) == id
		if not known:
			return {"ok": false, "why": "result %s is not on the plate" % id, "returns": real, "lines": lines}
	return {"ok": true, "why": "", "returns": real, "lines": lines, "exact": exact.get("returns", -1.0)}
