# THE WHEEL (G4): the Recreation Room's wall wheel, bay 3, the crew's game. A wheel of equal segments (data
# machines.wheel.segments, 24): the warden's segments (machines.wheel.warden, two, opposite) and the rest numbered 1, 2,
# 3... clockwise from the top, odd numbers cream and even numbers green. Because every segment is the same width, the
# wheel is its own printed odds: a colour is (that colour's segments) in 24, a number 1 in 24.
#
# Any number of convicts stake at the rail (the base's stake: F, E for the next printed stake). Each open play backs
# cream when it opens; the player's E steps what it backs (cream, green, 1, 2, ... 22, round again), F pulls. Anyone
# with a stake down may pull. The first pull closes new stakes and starts the call (data "call", 2 s), in which every
# rider may still change what it backs; at its end the host draws ONE segment for everyone riding (ask.roll_shared,
# label "spin", 0..segments - 1) and decides every riding play in that same call, landing `spin` seconds later on
# every screen. A colour pays 2 for 1, a number 22 for 1; the warden's segments pay nobody.
#
# The plate: the game's plate prints each bet's chance and pay (COLOUR, NUMBER, WARDEN); what a stake loses to otherwise
# ("NOT YOURS") is a line the plate does not print (a "rest" line, plate "bets"). Each bet is also a plate of its own
# (cfg "back": "cream", "green" or "number"), whose lines are every result of that bet and sum to the whole wheel; the
# base's checker enumerates the wheel exactly and plays it, backing that bet (tests/test_rec_wheel.gd).
#
# A play's numbers `n`: [what it backs (0 cream, 1 green, 1 + k number k), 1 once it asked to pull]. The bay's `n`:
# [the segment drawn, the segment it rested on before, the spin time in ms], so every screen turns the wheel alike from
# the same place to the same place. Lights out, the morning wake or leaving before the pull: nothing was drawn, and the
# base refunds the stake; after the pull everything is decided and the base pays it at once.
extends "res://sim/recreation/machine.gd"

const SEGMENTS := 24
const WARDEN: Array = [0, 12]
const SPIN := 6.0
## The call between the first pull and the draw, when the data names none.
const CALL := 2.0
## The back codes: cream, green, then 1 + the number.
const BACK_CREAM := 0
const BACK_GREEN := 1
## The act that pulls the wheel (the backs take 0 .. 1 + the highest number).
const ACT_PULL := 40
## A play's numbers and the bay's.
const N_BACK := 0
const N_PULL := 1
const B_SEG := 0
const B_PREV := 1
const B_SPIN := 2

func machine_name() -> StringName:
	return &"wheel"

func seats(_cfg: Dictionary) -> int:
	return 8

func outcomes(cfg: Dictionary) -> Array:
	return [["spin", 0, segments(cfg) - 1]]

# ---------------------------------------------------------------------------------------------
# The wheel (pure, static: the view and the tests use the same).

static func segments(cfg: Dictionary) -> int:
	return int(cfg.get("segments", SEGMENTS))

static func warden(cfg: Dictionary) -> Array:
	var out: Array = []
	for w: Variant in cfg.get("warden", WARDEN):
		out.append(int(w))
	return out

## Every segment clockwise from the top: [kind ("warden" or "number"), number (0 for the warden's), colour ("cream",
## "green", "warden")].
static func layout(cfg: Dictionary) -> Array:
	var out: Array = []
	var wd := warden(cfg)
	var k := 0
	for i in segments(cfg):
		if wd.has(i):
			out.append(["warden", 0, "warden"])
		else:
			k += 1
			out.append(["number", k, "cream" if k % 2 == 1 else "green"])
	return out

## The highest number on the wheel (22).
static func numbers(cfg: Dictionary) -> int:
	return segments(cfg) - warden(cfg).size()

## How many segments are this colour.
static func count_of(cfg: Dictionary, colour: String) -> int:
	var n := 0
	for s: Array in layout(cfg):
		if str(s[2]) == colour:
			n += 1
	return n

## The back code's words: "CREAM", "GREEN", or the number.
static func back_text(cfg: Dictionary, back: int) -> String:
	if back == BACK_CREAM:
		return "CREAM"
	if back == BACK_GREEN:
		return "GREEN"
	return str(clampi(back - 1, 1, numbers(cfg)))

## The next back after `back` (E): cream, green, 1 .. the highest number, then cream again.
static func next_back(cfg: Dictionary, back: int) -> int:
	return (back + 1) % (numbers(cfg) + 2)

## The line and the pay for a stake backing `back` when segment `seg` comes up.
static func result_for(cfg: Dictionary, back: int, seg: int, stake: int) -> Array:
	var s: Array = layout(cfg)[posmod(seg, segments(cfg))]
	if str(s[0]) == "warden":
		return ["warden", 0]
	if back == BACK_CREAM or back == BACK_GREEN:
		if str(s[2]) == ("cream" if back == BACK_CREAM else "green"):
			return ["colour", stake * pays_of(cfg, "colour")]
		return ["lost", 0]
	if int(s[1]) == back - 1:
		return ["number", stake * pays_of(cfg, "number")]
	return ["lost", 0]

static func _line_cfg(cfg: Dictionary, id: String) -> Dictionary:
	for l: Variant in cfg.get("lines", []):
		if l is Dictionary and str((l as Dictionary).get("id", "")) == id:
			return l
	return {}

static func pays_of(cfg: Dictionary, id: String) -> int:
	return int(_line_cfg(cfg, id).get("pays", 0))

## The call: seconds from the first pull to the draw (data "call").
static func call_of(cfg: Dictionary) -> float:
	return maxf(0.0, float(cfg.get("call", CALL)))

## The spin time a pull was decided with (the bay's numbers), else the data's.
static func spin_of(cfg: Dictionary, bay_n: Array = []) -> float:
	return float(bay_n[B_SPIN]) / 1000.0 if bay_n.size() > B_SPIN else float(cfg.get("spin", SPIN))

func plate(cfg: Dictionary) -> Dictionary:
	var segs := segments(cfg)
	var wn := warden(cfg).size()
	var mk := func(id: String, k: int) -> Dictionary:
		var l := _line_cfg(cfg, id)
		return {"id": id, "text": str(l.get("text", id.to_upper())), "short": str(l.get("short", l.get("text", id.to_upper()))),
			"in": [k, segs], "pays": int(l.get("pays", 0))}
	var back := str(cfg.get("back", ""))
	var lines: Array = []
	var won := 0
	var pays := 0
	if back == "cream" or back == "green":
		won = count_of(cfg, back)
		pays = pays_of(cfg, "colour")
		lines = [mk.call("colour", won), mk.call("warden", wn), mk.call("lost", segs - won - wn)]
	elif back == "number":
		won = 1
		pays = pays_of(cfg, "number")
		lines = [mk.call("number", 1), mk.call("warden", wn), mk.call("lost", segs - 1 - wn)]
	else:
		# The game's plate: each bet's chance and pay, then the line nobody prints (every other result of a bet).
		won = count_of(cfg, "cream")
		pays = pays_of(cfg, "colour")
		var rest: Dictionary = mk.call("lost", 0)
		rest["in"] = [0, 0]
		rest["rest"] = true
		lines = [mk.call("colour", won), mk.call("number", 1), mk.call("warden", wn), rest]
	var p := {"title": str(cfg.get("title", "THE WHEEL")), "stakes": cfg.get("stakes", [5, 10, 20]),
		"returns": roundi(100.0 * float(won * pays) / float(segs)), "lines": lines}
	if back == "":
		p["bets"] = true
	return p

# ---------------------------------------------------------------------------------------------
# The play.

## The stake is booked: it backs cream until the player says otherwise, and waits for a pull.
func begin(play: Dictionary, _ask: Ask) -> void:
	play["n"] = [BACK_CREAM, 0]

func act(play: Dictionary, action: int, ask: Ask) -> void:
	if str(play.get("line", "")) != "":
		return
	var n: Array = (play["n"] as Array).duplicate()
	if n.size() < 2:
		n = [BACK_CREAM, 0]
	if action == ACT_PULL:
		n[N_PULL] = 1
	elif action >= 0 and action <= numbers(ask.cfg()) + 1:
		n[N_BACK] = action
	play["n"] = n

## The bay: once anyone riding asks to pull, new stakes close and the call runs (bay state "call", `call` seconds from
## its "since"): every rider may still change what it backs. At the call's end one segment is drawn for every riding play
## and each is decided in that same call; once nothing is open, the stakes open again.
func bay_step(bay: Dictionary, plays: Array, _t: float, ask: Ask) -> void:
	if plays.is_empty():
		if not bool(bay.get("open", true)):
			ask.open_stakes(bay)
			ask.set_state(bay, &"idle")
		return
	var riding: Array = []
	var pulled := false
	for p: Dictionary in plays:
		if str(p["line"]) == "":
			riding.append(p)
			pulled = pulled or (p["n"] as Array).size() > N_PULL and int(p["n"][N_PULL]) == 1
	if riding.is_empty():
		return
	var cfg := ask.cfg()
	if StringName(bay.get("state", &"idle")) != &"call":
		if not pulled:
			return
		ask.close_stakes(bay)
		ask.set_state(bay, &"call")
	if ask.t + 1e-6 < float(bay.get("since", ask.t)) + call_of(cfg):
		return
	var seg := ask.roll_shared(riding, "spin", 0, segments(cfg) - 1)
	var prev := int(bay["n"][B_SEG]) if (bay["n"] as Array).size() > B_SEG else 0
	var spin := spin_of(cfg)
	bay["n"] = [seg, prev, roundi(spin * 1000.0)]
	ask.set_state(bay, &"spin")
	for p: Dictionary in riding:
		var r := result_for(cfg, int(p["n"][N_BACK]), seg, int(p["stake"]))
		ask.decide(p, str(r[0]), int(r[1]), ask.t + spin)

## The checker's player: back what the check names (cfg "back"; "number" backs cfg "back_number", 7), then pull.
func auto(play: Dictionary, cfg: Dictionary) -> int:
	var back := str(cfg.get("back", "cream"))
	var want := BACK_GREEN if back == "green" else (1 + int(cfg.get("back_number", 7)) if back == "number" else BACK_CREAM)
	var n: Array = play.get("n", [])
	if n.size() < 2:
		return -1
	if int(n[N_BACK]) != want:
		return want
	if int(n[N_PULL]) == 0:
		return ACT_PULL
	return -1
