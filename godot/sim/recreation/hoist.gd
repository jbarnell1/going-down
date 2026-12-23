# THE HOIST (HS1): the Recreation Room's fourth machine, on the east wall, the crew's shared risk. A crate hangs on a
# chain over a pit. Everyone with a stake down rides it together; each decides alone when to let go. Six notches (data
# "notches"): each has what a stake is paid there and the chance that the chain slips on the haul up to it, and from any
# notch one more haul is an even trade, so letting go at any notch gives back exactly the same share (93.75 in 100).
#
# One round, by the bay's state:
#   idle   the crate is down in the pit, stakes are open. F by anyone with a stake down starts the first haul.
#          A stake whose owner walks out of reach before the first haul is given back.
#   call   `call` seconds from an F. Anyone still on may let go (E), paid the notch the crate is at. In the first call there
#          is no notch to be paid at, so nobody can let go; stakes stay open until it ends, so a quick F shuts no one out.
#   shut   `shut` seconds: stakes are closed, no screen offers a let go any more, and nothing is drawn yet. A let go that
#          was pressed while the screen still offered it and arrives only now is taken all the same: nobody has learned
#          anything. At its end the host draws ONCE for everyone still on (ask.roll_shared, its own label per haul), and in
#          that same tick the bay says climb or slip.
#   climb  the crate goes up one notch (`climb` seconds). At the top everyone still on is paid as it arrives.
#   up     the crate hangs at a notch: F hauls again, E lets go. Nobody hauls for `idle` seconds: everyone lets go. A
#          player who walks out of the bay's reach here, or in a call, lets go (ask.away).
#   slip   the chain ran: everyone still on has lost, landing as the crate does (`fall` seconds), then `rest` seconds.
#   down   nobody is on any more: the crate comes down (`down` seconds) and stakes open again.
# So nobody rides or loses by surprise: a let go that arrives after the draw does nothing but a quiet sound
# (the cue "shut"), and each act carries the notch its screen showed, so an old press never counts for the next haul.
#
# A haul is drawn in the tick that shows it. Until then no field, event or time depends on it: the draw is a number made
# from the lowest riding play's seed, and the base never sends a seed or the house secret.
#
# The bay's `n`: [the notch the crate is at (0: the pit), then one code per seat]: NONE, 1..6 (that seat's tag hangs on
# the peg of the notch it let go at), RIDING, SLIPPED. A play's `n`: [its seat]. Lights out, the morning and leaving: a
# play with a notch is paid it at once, one without (no haul yet) is refunded by the base.
#
# The plate: this game is played by choice (when to let go), so the game's plate says "played_well" and prints its own
# rows; the odds stand on the frame beside each notch. For the base's checker every way of letting go is a plate of its
# own (cfg "stop": the notch to let go at), whose rolls are declared, enumerated exactly and played
# (tests/test_rec_hoist.gd).
extends "res://sim/recreation/machine.gd"

const SEATS := 8
## The act codes: let go and haul, each plus the notch the screen showed.
const ACT_LET := 10
const ACT_HAUL := 20
## The bay's numbers and its seats' codes.
const B_NOTCH := 0
const B_SEATS := 1
const NONE := 0
const RIDING := 8
const SLIPPED := 9
## The cue of a let go that came too late.
const CUE_SHUT := &"shut"

func machine_name() -> StringName:
	return &"hoist"

func seats(_cfg: Dictionary) -> int:
	return SEATS

func watches_feet() -> bool:
	return true

# ---------------------------------------------------------------------------------------------
# The notches (pure, static: the view and the tests use the same).

## [[pay num, pay den, slips, in], ...], the lowest notch first.
static func notches(cfg: Dictionary) -> Array:
	var out: Array = []
	for v: Variant in cfg.get("notches", []):
		var pq := Ask.pays_of(v)
		out.append([pq[0], pq[1], int(v["slip"][0]), int(v["slip"][1])])
	return out

static func top(cfg: Dictionary) -> int:
	return (cfg.get("notches", []) as Array).size()

## The chance of still being on at notch `k` (1 the lowest), as [num, den] in lowest terms.
static func reach_chance(cfg: Dictionary, k: int) -> Array[int]:
	var num := 1
	var den := 1
	var all := notches(cfg)
	for i in k:
		num *= int(all[i][3]) - int(all[i][2])
		den *= int(all[i][3])
	var a := num
	var b := den
	while b != 0:
		var r := a % b
		a = b
		b = r
	return [num / a, den / a] as Array[int]

## What notch `k` pays, as it is painted: "X1", "X1.5".
static func pay_text(cfg: Dictionary, k: int) -> String:
	var row: Array = notches(cfg)[k - 1]
	var whole := int(row[0]) / int(row[1])
	return "X%d" % whole if int(row[0]) % int(row[1]) == 0 else "X%.1f" % (float(row[0]) / float(row[1]))

## The chance of a slip on the haul up to notch `k`, as it is painted: "1 IN 3".
static func odds_text(cfg: Dictionary, k: int) -> String:
	var row: Array = notches(cfg)[k - 1]
	return "%d IN %d" % [int(row[2]), int(row[3])]

static func pay_at(cfg: Dictionary, k: int, stake: int) -> int:
	var row: Array = notches(cfg)[k - 1]
	return stake * int(row[0]) / int(row[1])

static func seconds(cfg: Dictionary, key: String) -> float:
	return maxf(0.0, float(cfg.get(key, 0.0)))

static func line_of(k: int) -> String:
	return "notch%d" % k

func outcomes(cfg: Dictionary) -> Array:
	var out: Array = []
	var all := notches(cfg)
	for k in clampi(int(cfg.get("stop", 0)), 0, all.size()):
		out.append([_label(k + 1), 1, int(all[k][3])])
	return out

static func _label(k: int) -> String:
	return "haul%d" % k

func plate(cfg: Dictionary) -> Dictionary:
	var stop := int(cfg.get("stop", 0))
	var lines: Array = []
	for k in range(1, top(cfg) + 1):
		if stop == 0 or k == stop:
			var row: Array = notches(cfg)[k - 1]
			lines.append({"id": line_of(k), "text": "NOTCH %d" % k, "in": reach_chance(cfg, k), "pays": [int(row[0]), int(row[1])]})
	var on := reach_chance(cfg, stop if stop > 0 else top(cfg))
	lines.append({"id": "slip", "text": "IT SLIPPED", "in": [on[1] - on[0], on[1]], "pays": 0})
	var first: Array = notches(cfg)[0]
	var chance := reach_chance(cfg, 1)
	var p := {"title": str(cfg.get("title", "THE HOIST")), "stakes": cfg.get("stakes", [10, 20]),
		"returns": roundi(100.0 * float(chance[0] * int(first[0])) / float(chance[1] * int(first[1]))), "lines": lines}
	if stop == 0:
		p["played_well"] = true
		p["rows"] = cfg.get("rows", [])
	return p

# ---------------------------------------------------------------------------------------------
# The play.

func begin(play: Dictionary, _ask: Ask) -> void:
	play["n"] = []
	play["k"] = {"notch": 0}

## An act is only noted here; the bay's step, in the same tick, takes every let go before any haul.
func act(play: Dictionary, action: int, ask: Ask) -> void:
	var let := action - ACT_LET
	if str(play.get("line", "")) != "":
		if let >= 0 and let <= top(ask.cfg()):
			ask.cue(play, CUE_SHUT)
		return
	if let >= 0 and let <= top(ask.cfg()):
		play["k"]["let"] = let
	elif action >= ACT_HAUL and action <= ACT_HAUL + top(ask.cfg()):
		play["k"]["haul"] = action - ACT_HAUL

func bay_step(bay: Dictionary, plays: Array, t: float, ask: Ask) -> void:
	var cfg := ask.cfg()
	var state := StringName(bay.get("state", &"idle"))
	if plays.is_empty() and state == &"idle":
		if not (bay["n"] as Array).is_empty():
			_fresh(bay, ask)
		return
	var on: Array = []
	for p: Dictionary in plays:
		if str(p["line"]) == "":
			on.append(p)
	var n := _numbers(bay)
	_seat(n, plays, on)
	bay["n"] = n
	# Letting go: only with a notch under the crate, and only while no haul is drawn. By walking off: while no haul is past
	# its call.
	var hangs := int(n[B_NOTCH]) > 0
	var may := hangs and state in [&"up", &"call", &"shut"]
	var may_walk := hangs and state in [&"up", &"call"]
	var hauled := false
	for p: Dictionary in on.duplicate():
		var k: Dictionary = p["k"]
		if k.has("let"):
			if may and int(k["let"]) == int(n[B_NOTCH]):
				_let_go(p, n, on, ask)
			else:
				ask.cue(p, CUE_SHUT)
		elif may_walk and ask.away.has(int(p["id"])):
			_let_go(p, n, on, ask)
		elif not hangs and state in [&"idle", &"call"] and ask.away.has(int(p["id"])) and ask.hand_back(p):
			n[B_SEATS + int(p["n"][0])] = NONE
			on.erase(p)
		elif k.has("haul"):
			hauled = hauled or int(k["haul"]) == int(n[B_NOTCH])
		k.erase("let")
		k.erase("haul")
	if on.is_empty() and state in [&"idle", &"up", &"call", &"shut"]:
		_nobody_on(bay, ask)
		return
	if state in [&"idle", &"up"]:
		if hauled:
			ask.set_state(bay, &"call")
			state = &"call"
		elif state == &"up" and _past(bay, t, seconds(cfg, "idle")):
			for p: Dictionary in on.duplicate():
				_let_go(p, n, on, ask)
			_nobody_on(bay, ask)
			return
	if state == &"call" and _past(bay, t, seconds(cfg, "call")):
		ask.close_stakes(bay)
		ask.set_state(bay, &"shut")
		state = &"shut"
	if state == &"shut" and _past(bay, t, seconds(cfg, "shut")):
		_haul(bay, n, on, ask)
	elif state == &"climb" and _past(bay, t, seconds(cfg, "climb")):
		if int(n[B_NOTCH]) >= top(cfg):
			# The top: everyone still on was paid as the crate got here; their tags hang on the top peg.
			for i in range(B_SEATS, n.size()):
				if int(n[i]) == RIDING:
					n[i] = int(n[B_NOTCH])
			ask.set_state(bay, &"down")
		else:
			ask.set_state(bay, &"up")
	elif state == &"slip" and _past(bay, t, seconds(cfg, "fall") + seconds(cfg, "rest")):
		_fresh(bay, ask)
	elif state == &"down" and _past(bay, t, seconds(cfg, "down")):
		_fresh(bay, ask)

static func _past(bay: Dictionary, t: float, wait: float) -> bool:
	return t + 1e-6 >= float(bay.get("since", t)) + wait

static func _numbers(bay: Dictionary) -> Array:
	var n: Array = (bay["n"] as Array).duplicate()
	while n.size() < B_SEATS + SEATS:
		n.append(0)
	return n

## Every new play its seat (the lowest free one); a rider who has gone (left, or was settled) lets their seat's tag go to
## the peg of the notch they were paid at, or takes it away when there was none.
static func _seat(n: Array, plays: Array, on: Array) -> void:
	var held := {}
	for p: Dictionary in plays:
		if not (p["n"] as Array).is_empty():
			held[int(p["n"][0])] = true
	for i in SEATS:
		if int(n[B_SEATS + i]) == RIDING and not held.has(i):
			n[B_SEATS + i] = int(n[B_NOTCH])
	for p: Dictionary in on:
		if (p["n"] as Array).is_empty():
			for i in SEATS:
				if int(n[B_SEATS + i]) == NONE:
					n[B_SEATS + i] = RIDING
					p["n"] = [i]
					break

## One rider lets go now, paid the notch the crate is at.
func _let_go(p: Dictionary, n: Array, on: Array, ask: Ask) -> void:
	var notch := int(n[B_NOTCH])
	ask.decide(p, line_of(notch), pay_at(ask.cfg(), notch, int(p["stake"])), ask.t)
	n[B_SEATS + int(p["n"][0])] = notch
	on.erase(p)

## Nobody is on: from a notch the crate comes down; from the pit the bay is ready again.
func _nobody_on(bay: Dictionary, ask: Ask) -> void:
	if int(bay["n"][B_NOTCH]) > 0:
		ask.set_state(bay, &"down")
	else:
		_fresh(bay, ask)

func _fresh(bay: Dictionary, ask: Ask) -> void:
	bay["n"] = []
	ask.open_stakes(bay)
	ask.set_state(bay, &"idle")

## The one draw of a haul, for everyone still on, shown in the same tick.
func _haul(bay: Dictionary, n: Array, on: Array, ask: Ask) -> void:
	var cfg := ask.cfg()
	var next := int(n[B_NOTCH]) + 1
	var row: Array = notches(cfg)[next - 1]
	if ask.roll_shared(on, _label(next), 1, int(row[3])) <= int(row[2]):
		for p: Dictionary in on:
			n[B_SEATS + int(p["n"][0])] = SLIPPED
			ask.decide(p, "slip", 0, ask.t + seconds(cfg, "fall"))
		ask.set_state(bay, &"slip")
		return
	n[B_NOTCH] = next
	for p: Dictionary in on:
		p["k"]["notch"] = next
		if next >= top(cfg):
			ask.decide(p, line_of(next), pay_at(cfg, next, int(p["stake"])), ask.t + seconds(cfg, "climb"))
	ask.set_state(bay, &"climb")

## Lights out, the morning, leaving: whoever has a notch is paid it now; without one the base refunds the stake.
func lights_out(play: Dictionary, ask: Ask) -> void:
	var notch := int((play["k"] as Dictionary).get("notch", 0))
	if notch > 0:
		ask.decide(play, line_of(notch), pay_at(ask.cfg(), notch, int(play["stake"])), ask.t)

## The checker's player: haul up to the notch the check names (cfg "stop"), then let go.
func auto(play: Dictionary, cfg: Dictionary) -> int:
	var notch := int((play["k"] as Dictionary).get("notch", 0))
	return ACT_HAUL + notch if notch < maxi(1, int(cfg.get("stop", 1))) else ACT_LET + notch
