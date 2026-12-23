# The Recreation Room (G1): what a machine may ask of the base (CONTRACT.md section 2). The ONLY ways a machine draws a
# number, fixes a result, raises a stake, opens or closes its bay's stakes or makes a sound. Made by sim/recreation.gd
# for each machine call; it keeps nothing between calls: every number comes from the play's named seed and a label, so
# the same label in the same play gives the same number every time. The base checks the play's money fields against
# its own booked copies after every call (sim/recreation.gd _guard): a machine never sets stake, line or pay itself.
extends RefCounted


## Host time now.
var t := 0.0
## The run's live settings (Settings.Values or null), for a machine's own rows.
var tuning: RefCounted = null
## The longest a decided result may wait for its reveal (rec.reveal_max).
var reveal_max := 8.0
## The events of this tick (the base appends them to the run's).
var events: Array[Dictionary] = []
var _cfg: Dictionary = {}
var _plate: Dictionary = {}
## func(play, extra: int) -> bool: the base's booking of a raise.
var raise_fn: Callable
## The base's booked copies {play id: {"stake", "line", "pay", "reveal"}} (decide and raise write them).
var booked: Dictionary = {}
## The plays that drew a number in this call {play id: true} (the base's draw-before-decide guard).
var drew: Dictionary = {}
## The checker's enumeration: {label: value} fixes every roll (CONTRACT.md section 5); labels asked that are not in it
## are noted in `missing`. Empty in the game. A machine never reads these, nor its play's player, seed or number (a
## review rule in the contract: a machine must not be able to tell it is being checked).
var fixed: Dictionary = {}
var missing: Dictionary = {}
## The machine's declared outcome space {label: [lo, hi]} (its `outcomes`): a roll of a declared label with another
## range is a fault, in the game and in the check, and is noted in `bad_range`.
var space: Dictionary = {}
var bad_range: Dictionary = {}
## RC1, percentage stakes (the run's rec_pct): the pay limit is the stake times the plate's top pay (top_pay), not the
## data's max_pay.
var pct := false
## HS1: {play id: true} for the open plays whose player no longer stands at this bay, in bay_step only and only for a
## machine that asks (Machine.watches_feet).
var away: Dictionary = {}
## HS1: {play id: true} for the undecided plays a machine hands back (hand_back): the base refunds them after bay_step.
var back: Dictionary = {}

## A machine's broken promise (an unknown line, a wrong pay, a money field written by hand, a draw before deciding):
## an engine error, which fails every test file it happens in. A test that provokes one on purpose sets `capture`
## and reads `faults` instead.
static var capture := false
static var faults: Array[String] = []

static func fault(message: String) -> void:
	if capture:
		faults.append(message)
	else:
		push_error(message)

## This machine's block in data/recreation.json.
func cfg() -> Dictionary:
	return _cfg

## This machine's plate, as plate(cfg) gave it.
func plate() -> Dictionary:
	return _plate

## [num, den] of a plate line's "pays" (an int n is [n, 1]); [-1, 1] when it is not a valid pay.
static func pays_of(line: Dictionary) -> Array[int]:
	var out: Array[int] = [-1, 1]
	var v: Variant = line.get("pays", 0)
	if (v is int or v is float) and float(v) == floorf(float(v)) and float(v) >= 0.0:
		out = [int(v), 1]
	elif v is Array and (v as Array).size() == 2 and (v[0] is int or v[0] is float) and (v[1] is int or v[1] is float):
		var a := int(v[0])
		var b := int(v[1])
		if a >= 0 and b >= 1 and float(v[0]) == float(a) and float(v[1]) == float(b):
			out = [a, b]
	return out

## RC1: the most a stake of `stake` can be paid on plate `p` (its top line's pay at that stake).
static func top_pay(p: Dictionary, stake: int) -> int:
	var most := 0
	for l: Dictionary in p.get("lines", []):
		var pq := pays_of(l)
		if pq[0] > 0:
			most = maxi(most, stake * pq[0] / pq[1])
	return most

func _value(play: Dictionary, label: String, lo: int, hi: int) -> int:
	drew[int(play.get("id", -1))] = true
	if space.has(label) and (int(space[label][0]) != lo or int(space[label][1]) != hi):
		bad_range[label] = [lo, hi]
		fault("recreation: %s rolled %s over %d..%d, its outcome space says %d..%d" % [str(play.get("machine", "")), label, lo, hi, int(space[label][0]), int(space[label][1])])
	if not fixed.is_empty():
		if not fixed.has(label):
			missing[label] = true
			return lo
		return clampi(int(fixed[label]), lo, hi)
	return draw("%s:%s" % [str(play["seed"]), label], lo, hi)

## One draw in [lo, hi] from the text (a play's seed, with the house secret in it, and a label): SHA-256 of the text,
## its first 7 bytes as a number below 2^56, taken only below the largest multiple of the range's size (no modulo
## bias; the next 7 bytes, and then a fresh hash, when it is not). Nothing short of the whole text names the result,
## so no client can work back from results it has seen (the house secret is 128 bits, and nothing cuts it shorter).
static func draw(text: String, lo: int, hi: int) -> int:
	var size := hi - lo + 1
	if size <= 1:
		return lo
	var top := (1 << 56) / size * size
	var again := 0
	while true:
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update((text if again == 0 else "%s:again:%d" % [text, again]).to_utf8_buffer())
		var d := h.finish()
		for k in 4:
			var v := 0
			for b in 7:
				v = (v << 8) | int(d[k * 7 + b])
			if v < top:
				return lo + v % size
		again += 1
	return lo

## An integer in [lo, hi] drawn from `play.seed + ":" + label` (draw). Draw a result only in the call that
## decides it (CONTRACT.md section 2, "Draw and decide together").
func roll(play: Dictionary, label: String, lo: int, hi: int) -> int:
	return _value(play, label, lo, hi)

## A permutation of 0..n-1 (Fisher-Yates), each swap its own draw (`label:i`), so a pack cannot be rebuilt from the
## few cards seen. Not enumerable: a machine that shuffles is played by choice (CONTRACT.md section 5).
func shuffle(play: Dictionary, label: String, n: int) -> Array[int]:
	drew[int(play.get("id", -1))] = true
	# G2F (the G1 judge's N3): a shuffle is never fixed or range-checked, so a machine of rolls (one that declares an
	# outcome space) must not shuffle: a fault, and in the exact check a label outside the space, which refuses the plate.
	if not space.is_empty():
		fault("recreation: %s shuffled (%s) but declares an outcome space: a machine of rolls only rolls" % [str(play.get("machine", "")), label])
		if not fixed.is_empty():
			missing["shuffle:" + label] = true
	var out: Array[int] = []
	for i in n:
		out.append(i)
	for i in range(n - 1, 0, -1):
		var j := draw("%s:%s:%d" % [str(play["seed"]), label, i], 0, i)
		var k := out[i]
		out[i] = out[j]
		out[j] = k
	return out

## A shared draw (the wheel's one spin, the table's dealer): from the seed of the lowest-id play in `plays` (the open
## plays at the bay), and it counts as a draw for every one of them. Close the bay's stakes first (close_stakes).
func roll_shared(plays: Array, label: String, lo: int, hi: int) -> int:
	if plays.is_empty():
		return lo
	var first: Dictionary = plays[0]
	for p: Dictionary in plays:
		if int(p["id"]) < int(first["id"]):
			first = p
	for p: Dictionary in plays:
		drew[int(p["id"])] = true
	return _value(first, label, lo, hi)

## Stakes at this bay: closed refuses every new stake ("closed") until opened again. Close them before a shared draw.
func close_stakes(bay: Dictionary) -> void:
	bay["open"] = false

func open_stakes(bay: Dictionary) -> void:
	bay["open"] = true

## The state of a play or a bay record; stamps "since".
func set_state(rec: Dictionary, state: StringName) -> void:
	if StringName(rec.get("state", &"")) == state:
		return
	rec["state"] = state
	rec["since"] = t

## Fixes the play's result now: `line` (a plate line's id), `pay` (credits back, the stake included: exactly
## stake x num / den of the line's pays), landing on the screens at `reveal_at` (clamped to now .. now + reveal_max).
## Refused when already decided, for an unknown line, a pay that is not the line's, or past the machine's max_pay.
func decide(play: Dictionary, line: String, pay: int, reveal_at: float) -> bool:
	var id := int(play.get("id", -1))
	var b: Dictionary = booked.get(id, {"stake": int(play.get("stake", 0)), "line": "", "pay": 0, "reveal": -1.0})
	if str(b["line"]) != "" or bool(play.get("done", false)):
		return false
	var found: Dictionary = {}
	for l: Dictionary in _plate.get("lines", []):
		if str(l["id"]) == line:
			found = l
	if found.is_empty():
		fault("recreation: %s decided an unknown line %s" % [str(play.get("machine", "")), line])
		return false
	var pq := pays_of(found)
	var stake := int(b["stake"])
	if pq[0] < 0 or stake * pq[0] % pq[1] != 0 or pay != stake * pq[0] / pq[1]:
		fault("recreation: %s decided %s with pay %d, the plate says %d" % [str(play.get("machine", "")), line, pay, stake * maxi(0, pq[0]) / pq[1]])
		return false
	var most := top_pay(_plate, stake) if pct else int(_cfg.get("max_pay", 0))
	if most > 0 and pay > most:
		fault("recreation: %s decided a pay of %d past its max_pay %d" % [str(play.get("machine", "")), pay, most])
		return false
	var reveal := clampf(reveal_at, t, t + reveal_max)
	b["line"] = line
	b["pay"] = pay
	b["reveal"] = reveal
	booked[id] = b
	play["line"] = line
	play["pay"] = pay
	play["reveal"] = reveal
	events.append({"type": "recDecided", "t": t, "play": id, "bay": int(play["bay"]), "line": line, "pay": pay, "reveal": reveal})
	return true

## Gives the stake of an undecided play back, whole, as lights out would (in bay_step only). Not once it was drawn for.
func hand_back(play: Dictionary) -> bool:
	var id := int(play.get("id", -1))
	if str(play.get("line", "")) != "" or drew.has(id) or bool(play.get("drawn", false)):
		return false
	back[id] = true
	return true

## More stake on this play (a double), booked by the base: refused past the allowance left or the wallet.
func raise(play: Dictionary, extra: int) -> bool:
	if extra <= 0 or str(booked.get(int(play.get("id", -1)), {}).get("line", play.get("line", ""))) != "" or not raise_fn.is_valid():
		return false
	return bool(raise_fn.call(play, extra))

## A one-off sound every screen plays (the event recCue), at the play's or bay's bay.
func cue(rec: Dictionary, name: StringName) -> void:
	events.append({"type": "recCue", "t": t, "bay": int(rec.get("bay", -1)), "cue": String(name)})
