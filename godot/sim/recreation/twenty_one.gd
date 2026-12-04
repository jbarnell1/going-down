# TWENTY-ONE (G3): the Recreation Room's card table, bay 2. A dealing machine behind wire glass lays real cards on a
# felt tray. One to four convicts each play their own hand against ONE dealer hand, from one fresh pack shuffled per
# hand from the host's seed (ask.shuffle, from the lowest-id play seated, label "pack"; the house secret is in every
# seed, so no client can work the order out).
#
# The hand, on the host (the bay's state):
#   idle    nothing open. The first stake starts the call.
#   call    data "call" seconds (4): anyone may still stake and sit (up to four). Then stakes close and the pack is
#           shuffled; every card of the deal is fixed at once (each seat one card, the dealer one face up, each seat a
#           second, the dealer one face down), but each is SHOWN (written into the block's numbers) only one by one,
#           data "card" seconds apart, so no card reaches a screen before it is laid.
#   deal    laying the deal. A natural (an ace and a ten-card) stands at once.
#   turn    the seats act one at a time in seat order (the order they staked), each with a clock of data "turn" seconds
#           (8), fresh after every card: F hit, E stand, F held double (first two cards only, and only when the
#           allowance and the savings cover the same again: ask.raise refuses it otherwise). The clock running out
#           stands. 21 stands. Over 21 is a bust, decided at once.
#   dealer  the face-down card is turned; the dealer draws to 17 or more (stands on every 17) only while some hand is
#           standing; each card laid "card" seconds apart. When the last is laid, every standing hand is decided.
#   done    the result shows for data "hold" seconds, then the table clears and stakes open.
# A natural pays 5 for 2; a win 2 for 1; a tie gives the stake back; no splits, no insurance; the dealer does not
# look at the face-down card first, so a dealer natural beats every hand but a natural (a tie).
#
# Host-only memory: the bay's "k" ({"pack", "next", "seats", "cards", "dealer", "queue", "at", "hand"}) and each
# play's "k" (its hand, the pack, the dealer's whole hand: what lights out needs, the machine having no bay there, and
# the act asked for). Neither is ever in the block. The block's numbers:
#   bay  [play id on turn (0 none), 1 while a face-down card lies, the hand's number, the dealer's cards shown...]
#   play [seat 0..3 (-1 none yet), the hand's number, state, 1 once doubled, its cards shown...]
# A card is 0..51: rank card % 13 (0 ace, 1..9 two to ten, 10..12 jack, queen, king), suit card / 13.
#
# Lights out, the morning or leaving: before the deal nothing is drawn and the base refunds the stake; after it the
# hand stands as it is and the dealer's hand is played out from the same pack, so it is decided and paid at once.
extends "res://sim/recreation/machine.gd"

const CALL := 4.0
const TURN := 8.0
const CARD := 0.45
const HOLD := 3.0
const REVEAL := 0.6
## The acts: stand, double, and a hit, which carries how many cards the player's screen showed (ACT_HIT + n), so a late
## or repeated hit never draws for a hand that has changed since.
const ACT_STAND := 1
const ACT_DOUBLE := 2
const ACT_HIT := 10
## The bay's numbers.
const B_TURN := 0
const B_HOLE := 1
const B_HAND := 2
const B_CARDS := 3
## A play's numbers, and its states.
const N_SEAT := 0
const N_HAND := 1
const N_STATE := 2
const N_DOUBLED := 3
const N_CARDS := 4
const WAIT := 0
const ON_TURN := 1
const STOOD := 2
const BUST := 3
const NATURAL := 4
## Queue targets that are not a play: the dealer's face-up card, the face-down card laid, the face-down card turned.
const Q_DEALER := 0
const Q_HOLE := -1
const Q_TURN_HOLE := -2

func machine_name() -> StringName:
	return &"twenty_one"

func seats(_cfg: Dictionary) -> int:
	return 4

# ---------------------------------------------------------------------------------------------
# Cards (pure, static: the view and the tests use the same).

static func rank(c: int) -> int:
	return posmod(c, 13)

static func suit(c: int) -> int:
	return posmod(c, 52) / 13

## A card's count: an ace 1 (11 when it fits), a two to ten its number, a face card 10.
static func value(c: int) -> int:
	var r := rank(c)
	return 1 if r == 0 else mini(10, r + 1)

## Every ace counted as 1.
static func hard(cards: Array) -> int:
	var t := 0
	for c: Variant in cards:
		t += value(int(c))
	return t

## The best count: one ace as 11 when that stays at 21 or under.
static func best(cards: Array) -> int:
	var t := hard(cards)
	for c: Variant in cards:
		if rank(int(c)) == 0 and t + 10 <= 21:
			return t + 10
	return t

static func is_natural(cards: Array) -> bool:
	return cards.size() == 2 and best(cards) == 21

## [how many of `unseen` cards bust a hand of `cards` if dealt next, how many there are]: exact for what is seen.
static func bust_odds(cards: Array, unseen: Array) -> Array[int]:
	var room := 21 - hard(cards)
	var n := 0
	for c: Variant in unseen:
		if value(int(c)) > room:
			n += 1
	return [n, unseen.size()]

## Every card of the pack not in `seen`.
static func unseen_of(seen: Array) -> Array:
	var out: Array = []
	for c in 52:
		if not seen.has(c):
			out.append(c)
	return out

## The line a standing hand comes to against the dealer's whole hand.
static func line_of(cards: Array, dealer: Array) -> String:
	if best(cards) > 21:
		return "bust"
	var dn := is_natural(dealer.slice(0, 2))
	if is_natural(cards):
		return "push" if dn else "natural"
	if dn:
		return "lose"
	var p := best(cards)
	var d := best(dealer)
	if d > 21 or p > d:
		return "win"
	return "push" if p == d else "lose"

## The pay for a line on a stake (the stake included): natural 5 for 2, win 2 for 1, push the stake.
static func pay_of(line: String, stake: int) -> int:
	match line:
		"natural":
			return stake * 5 / 2
		"win":
			return stake * 2
		"push":
			return stake
	return 0

## The dealer's draw: on to 17 or more (every 17 stands) from `pack` at `next`. Returns [cards, next].
static func dealer_out(dealer: Array, pack: Array, next: int) -> Array:
	var d := dealer.duplicate()
	var k := next
	while best(d) < 17 and k < pack.size():
		d.append(int(pack[k]))
		k += 1
	return [d, k]

static func f_of(cfg: Dictionary, key: String, fallback: float) -> float:
	return maxf(0.0, float(cfg.get(key, fallback)))

## The plate. The chance of each line is for a plain player (hit below 17, stand on 17 or more, never double), measured
## (tests/test_rec_twenty_one.gd plays it 100,000 times through these rules). The printed rows: the title, the stakes,
## the rule, the pays, the return (G3B: six rows; the chances stay in "lines" for the check).
func plate(cfg: Dictionary) -> Dictionary:
	var lines: Array = []
	for l: Variant in cfg.get("lines", []):
		if l is Dictionary:
			var d := (l as Dictionary).duplicate(true)
			lines.append(d)
	var st: Array = cfg.get("stakes", [10, 20])
	var stakes := PackedStringArray()
	for v: Variant in st:
		stakes.append(str(int(v)))
	var ret := int(cfg.get("returns", 94))
	var rows: Array[String] = [str(cfg.get("title", "TWENTY-ONE")), "STAKE " + " OR ".join(stakes)]
	for r: Variant in cfg.get("rows", []):
		rows.append(str(r))
	# G3B: the plate prints the rule, the pays and the return; each result's chance stays in "lines" for the base's
	# check of the plate. The chance a player's own choice turns on is the live bust chance, printed as they choose.
	for r: Variant in cfg.get("pays", []):
		rows.append(str(r))
	rows.append("RETURNS %d IN 100" % ret)
	return {"title": str(cfg.get("title", "TWENTY-ONE")), "stakes": st, "returns": ret, "played_well": true,
		"lines": lines, "rows": rows}

# ---------------------------------------------------------------------------------------------
# The play.

func begin(play: Dictionary, _ask: Ask) -> void:
	play["n"] = [-1, 0, WAIT, 0]
	play["k"] = {}

func act(play: Dictionary, action: int, _ask: Ask) -> void:
	if str(play.get("line", "")) != "":
		return
	var k: Dictionary = (play.get("k", {}) as Dictionary).duplicate()
	k["ask"] = action
	play["k"] = k

static func _cards(play: Dictionary) -> Array:
	var n: Array = play.get("n", [])
	return n.slice(N_CARDS) if n.size() > N_CARDS else []

static func _state(play: Dictionary) -> int:
	var n: Array = play.get("n", [])
	return int(n[N_STATE]) if n.size() > N_STATE else WAIT

static func _set_n(play: Dictionary, i: int, v: int) -> void:
	var n: Array = (play["n"] as Array).duplicate()
	n[i] = v
	play["n"] = n

## The bay: the hand's steps, as far as this tick takes them (with no waits, a whole hand in one call).
func bay_step(bay: Dictionary, plays: Array, _t: float, ask: Ask) -> void:
	var cfg := ask.cfg()
	var by_id := {}
	for p: Dictionary in plays:
		by_id[int(p["id"])] = p
	for _i in 12:
		if not _advance(bay, plays, by_id, cfg, ask):
			break
	if StringName(bay.get("state", &"idle")) in [&"deal", &"turn", &"dealer"]:
		_mirror(bay, plays)
	# An act not taken this tick (not the player's turn, or not now) is forgotten, never kept for later.
	for p: Dictionary in plays:
		if (p.get("k", {}) as Dictionary).has("ask"):
			var k: Dictionary = (p["k"] as Dictionary).duplicate()
			k.erase("ask")
			p["k"] = k

## One step of the hand; true when the bay moved on and may move again this tick.
func _advance(bay: Dictionary, plays: Array, by_id: Dictionary, cfg: Dictionary, ask: Ask) -> bool:
	var st := StringName(bay.get("state", &"idle"))
	var t := ask.t
	var since := float(bay.get("since", t))
	match st:
		&"idle":
			if plays.is_empty():
				if not bool(bay.get("open", true)):
					ask.open_stakes(bay)
				return false
			ask.set_state(bay, &"call")
			bay["n"] = []
			return true
		&"call":
			var ordered := _by_id(plays)
			for i in ordered.size():
				if (ordered[i]["n"] as Array).size() > N_SEAT and int(ordered[i]["n"][N_SEAT]) != i:
					_set_n(ordered[i], N_SEAT, i)
			if plays.is_empty():
				ask.set_state(bay, &"idle")
				return false
			if t + 1e-6 < since + f_of(cfg, "call", CALL):
				return false
			_deal(bay, ordered, ask)
			return true
		&"deal", &"turn", &"dealer":
			if plays.is_empty():
				_finish(bay, ask)
				return false
	match st:
		&"deal":
			if not _drain(bay, by_id, cfg, t):
				return false
			for p: Dictionary in plays:
				if _state(p) == WAIT and is_natural(_cards(p)):
					_set_n(p, N_STATE, NATURAL)
			_next_turn(bay, by_id, plays, ask)
			return true
		&"turn":
			return _turn(bay, by_id, plays, cfg, ask)
		&"dealer":
			if not _drain(bay, by_id, cfg, t):
				return false
			var k: Dictionary = bay["k"]
			for p: Dictionary in plays:
				if _state(p) in [STOOD, NATURAL] and str(p["line"]) == "":
					var cards: Array = (k["cards"] as Dictionary).get(int(p["id"]), [])
					var line := line_of(cards, k["dealer"])
					ask.decide(p, line, pay_of(line, int(p["stake"])), t + REVEAL)
			_finish(bay, ask)
			return true
		&"done":
			if plays.is_empty() and t + 1e-6 >= since + f_of(cfg, "hold", HOLD):
				bay["n"] = []
				ask.set_state(bay, &"idle")
				ask.open_stakes(bay)
				_set_turn(bay, 0)
			return false
	return false

static func _by_id(plays: Array) -> Array:
	var out := plays.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
	return out

func _finish(bay: Dictionary, ask: Ask) -> void:
	_set_turn(bay, 0)
	ask.set_state(bay, &"done")

static func _set_turn(bay: Dictionary, id: int) -> void:
	var n: Array = (bay.get("n", []) as Array).duplicate()
	if n.size() > B_TURN:
		n[B_TURN] = id
		bay["n"] = n

## The call is over: stakes close, one pack is shuffled, every card of the deal fixed and queued to be laid.
func _deal(bay: Dictionary, ordered: Array, ask: Ask) -> void:
	ask.close_stakes(bay)
	var old: Dictionary = bay.get("k", {})
	var hand := int(old.get("hand", 0)) + 1
	var pack := ask.shuffle(ordered[0], "pack", 52)
	var k := {"pack": Array(pack), "next": 0, "seats": [], "cards": {}, "dealer": [], "queue": [], "at": ask.t, "hand": hand}
	for p: Dictionary in ordered:
		(k["seats"] as Array).append(int(p["id"]))
		(k["cards"] as Dictionary)[int(p["id"])] = []
		var n: Array = (p["n"] as Array).duplicate()
		play_reset(n, hand)
		p["n"] = n
	for round_k in 2:
		for p: Dictionary in ordered:
			var c := _take(k)
			((k["cards"] as Dictionary)[int(p["id"])] as Array).append(c)
			(k["queue"] as Array).append([int(p["id"]), c])
		var d := _take(k)
		(k["dealer"] as Array).append(d)
		(k["queue"] as Array).append([Q_DEALER if round_k == 0 else Q_HOLE, d])
	bay["k"] = k
	bay["n"] = [0, 0, hand]
	ask.set_state(bay, &"deal")

static func play_reset(n: Array, hand: int) -> void:
	n.resize(N_CARDS)
	n[N_HAND] = hand
	n[N_STATE] = WAIT
	n[N_DOUBLED] = 0

static func _take(k: Dictionary) -> int:
	var i := int(k["next"])
	k["next"] = i + 1
	return int((k["pack"] as Array)[i])

## Lays the queued cards whose time has come ("card" seconds apart). True when the queue is empty.
func _drain(bay: Dictionary, by_id: Dictionary, cfg: Dictionary, t: float) -> bool:
	var k: Dictionary = bay["k"]
	var q: Array = k["queue"]
	var gap := f_of(cfg, "card", CARD)
	while not q.is_empty() and t + 1e-6 >= float(k["at"]):
		var item: Array = q.pop_front()
		var who := int(item[0])
		var c := int(item[1])
		var n: Array = (bay["n"] as Array).duplicate()
		if who == Q_DEALER:
			n.append(c)
		elif who == Q_HOLE:
			n[B_HOLE] = 1
		elif who == Q_TURN_HOLE:
			n[B_HOLE] = 0
			n.append(c)
		elif by_id.has(who):
			var p: Dictionary = by_id[who]
			var pn: Array = (p["n"] as Array).duplicate()
			pn.append(c)
			p["n"] = pn
		bay["n"] = n
		k["at"] = float(k["at"]) + gap
	return q.is_empty()

## The next seat in order still to act gets the turn and a fresh clock; none left: the dealer's turn.
func _next_turn(bay: Dictionary, by_id: Dictionary, plays: Array, ask: Ask) -> void:
	var k: Dictionary = bay["k"]
	for id: Variant in k["seats"]:
		var p: Dictionary = by_id.get(int(id), {})
		if not p.is_empty() and _state(p) == WAIT:
			_set_n(p, N_STATE, ON_TURN)
			_set_turn(bay, int(id))
			ask.set_state(bay, &"turn")
			bay["since"] = ask.t
			return
	# The dealer: the face-down card turned, then cards to 17 while any hand stands.
	_set_turn(bay, 0)
	var standing := false
	for p: Dictionary in plays:
		standing = standing or _state(p) == STOOD
	var q: Array = [[Q_TURN_HOLE, int((k["dealer"] as Array)[1])]]
	if standing:
		var out := dealer_out(k["dealer"], k["pack"], int(k["next"]))
		for i in range((k["dealer"] as Array).size(), (out[0] as Array).size()):
			q.append([Q_DEALER, int(out[0][i])])
		k["dealer"] = out[0]
		k["next"] = out[1]
	k["queue"] = q
	k["at"] = ask.t + f_of(ask.cfg(), "card", CARD)
	ask.set_state(bay, &"dealer")

## The seat on turn: its act, or its clock.
func _turn(bay: Dictionary, by_id: Dictionary, plays: Array, cfg: Dictionary, ask: Ask) -> bool:
	var k: Dictionary = bay["k"]
	var cur := int(bay["n"][B_TURN]) if (bay["n"] as Array).size() > B_TURN else 0
	var p: Dictionary = by_id.get(cur, {})
	if p.is_empty() or _state(p) != ON_TURN:
		_next_turn(bay, by_id, plays, ask)
		return true
	var cards: Array = (k["cards"] as Dictionary).get(cur, [])
	var a := int((p.get("k", {}) as Dictionary).get("ask", -1))
	var done := false
	if a == ACT_HIT + cards.size() and _cards(p).size() == cards.size():
		_hit(bay, p, ask)
		cards = (k["cards"] as Dictionary)[cur]
		done = hard(cards) > 21 or best(cards) == 21
		bay["since"] = ask.t
	elif a == ACT_STAND:
		done = true
	elif a == ACT_DOUBLE and cards.size() == 2 and int(p["n"][N_DOUBLED]) == 0:
		if ask.raise(p, int(p["stake"])):
			_set_n(p, N_DOUBLED, 1)
			_hit(bay, p, ask)
			done = true
	elif ask.t + 1e-6 >= float(bay.get("since", ask.t)) + f_of(cfg, "turn", TURN):
		done = true
	if not done:
		return false
	cards = (k["cards"] as Dictionary)[cur]
	if hard(cards) > 21:
		_set_n(p, N_STATE, BUST)
		ask.decide(p, "bust", 0, ask.t + REVEAL)
	else:
		_set_n(p, N_STATE, STOOD)
	_next_turn(bay, by_id, plays, ask)
	return true

## One card from the pack to the play on turn, shown at once (the player asked for it).
func _hit(bay: Dictionary, p: Dictionary, _ask: Ask) -> void:
	var k: Dictionary = bay["k"]
	var c := _take(k)
	((k["cards"] as Dictionary)[int(p["id"])] as Array).append(c)
	var pn: Array = (p["n"] as Array).duplicate()
	pn.append(c)
	p["n"] = pn

## Each seated play keeps what lights out needs (its own hand, the dealer's, the pack and where it stands).
func _mirror(bay: Dictionary, plays: Array) -> void:
	var k: Dictionary = bay["k"]
	for p: Dictionary in plays:
		var mine: Array = (k["cards"] as Dictionary).get(int(p["id"]), [])
		var had: Dictionary = p.get("k", {})
		if int(had.get("next", -1)) == int(k["next"]) and (had.get("cards", []) as Array).size() == mine.size() and (had.get("dealer", []) as Array).size() == (k["dealer"] as Array).size():
			continue
		var pk: Dictionary = had.duplicate()
		pk["cards"] = ((k["cards"] as Dictionary).get(int(p["id"]), []) as Array).duplicate()
		pk["dealer"] = (k["dealer"] as Array).duplicate()
		pk["pack"] = k["pack"]
		pk["next"] = int(k["next"])
		p["k"] = pk

## Lights out, the morning or leaving: after the deal the hand stands and the dealer's is played out from the same pack.
func lights_out(play: Dictionary, ask: Ask) -> void:
	var pk: Dictionary = play.get("k", {})
	if not pk.has("cards") or str(play.get("line", "")) != "":
		return
	var cards: Array = pk["cards"]
	var dealer: Array = pk["dealer"]
	if hard(cards) <= 21 and not is_natural(cards):
		dealer = dealer_out(dealer, pk["pack"], int(pk["next"]))[0]
	var line := line_of(cards, dealer)
	ask.decide(play, line, pay_of(line, int(play["stake"])), ask.t)

## The checker's player, the plain way the plate is printed for: hit below 17, stand on 17 or more, never double.
func auto(play: Dictionary, _cfg: Dictionary) -> int:
	if _state(play) != ON_TURN:
		return -1
	var cards := _cards(play)
	return ACT_HIT + cards.size() if best(cards) < 17 else ACT_STAND
