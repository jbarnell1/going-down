# THE PAYROLL (G2): the Recreation Room's slot machine, bay 1. The company's dry joke: this is where the pay comes
# from. Three drums of the company's own pictograms (the lift, the tape, the mask, the bell, the keys, the warden's
# stamp), each a strip of stops in data/recreation.json (machines.payroll.reels). One pull (F) at a stake of 5, 10 or
# 20: the host draws one stop per drum from the play's named seed (labels "reel1".."reel3", each 0..strip length - 1)
# and decides the play in that same call (begin), so nothing is ever drawn and left open. The three symbols on the
# line pay the first line of the pay table they match ("all": three of that symbol; "count"/"n": exactly n of that
# symbol on any drums; neither: the NOTHING line).
#
# The printed odds are worked out here by exact counting: every one of the strips' stop combinations is read once,
# so each line's chance is (combinations it matches) in (all combinations), never reduced, so every chance on the plate
# is over the same total (512) and they compare at a glance; the return is the sum of chance times pay, rounded to the
# whole number the plate prints. The base's checker enumerates the declared outcome
# space itself at every printed stake and refuses a plate that differs (tests/test_rec_payroll.gd).
#
# A near miss is never faked: the play's numbers `n` are the three stops drawn, the screens show exactly the strip's
# symbols at those stops with the strip's own neighbours above and below (window()), and nothing else is drawn.
# One seat (seats() is the base's default 1): while a pull is in the air the base refuses a second convict "in use".
# The bay's record keeps the stops of the newest decided pull (bay `n`), so a screen that joins after the row has
# gone shows the drums where everyone saw them stop; while a pull's row is up, the screens follow the row instead.
# A pull is decided at the stake, so lights out, the morning wake and leaving find it decided and the base pays it at
# once, exactly as it does the template coin.
extends "res://sim/recreation/machine.gd"

const Settings = preload("res://sim/settings.gd")

const REELS := 3
## The reel time (s) from the pull to the third reel's stop, and the gap between stops, when the data has none.
const SPIN := 2.5
const STOP_GAP := 0.65
## G2F: a pull's numbers `n` are its three stops, then the reel time and the stop gap it was decided with (ms), so every
## screen turns and stops the drums alike when a host tunes them (live settings rec.payroll.spin and .stop_gap).
const N_SPIN := 3
const N_GAP := 4

func machine_name() -> StringName:
	return &"payroll"

## The whole roll space (CONTRACT.md section 5): one stop per reel, so the base can count every line exactly.
func outcomes(cfg: Dictionary) -> Array:
	var out: Array = []
	var st := strips(cfg)
	for i in REELS:
		out.append(["reel%d" % (i + 1), 0, (st[i] as Array).size() - 1 if i < st.size() else 0])
	return out

# ---------------------------------------------------------------------------------------------
# The strips and the pay table (pure, static: the view and the tests use the same).

## The three strips (symbol names), from the data block.
static func strips(cfg: Dictionary) -> Array:
	var out: Array = []
	for r: Variant in cfg.get("reels", []):
		var strip: Array[String] = []
		for s: Variant in r:
			strip.append(str(s))
		out.append(strip)
	return out

## The symbols on the line for these stops.
static func symbols_at(cfg: Dictionary, stops: Array) -> Array[String]:
	var st := strips(cfg)
	var out: Array[String] = []
	for i in mini(st.size(), stops.size()):
		var strip: Array = st[i]
		out.append(str(strip[posmod(int(stops[i]), strip.size())]))
	return out

## What the window shows on reel `reel` stopped at `stop`: [above, on the line, below], the strip's true neighbours
## (above is the stop before on the strip, below the stop after; the drum turns so the strip passes downward).
static func window(cfg: Dictionary, reel: int, stop: int) -> Array[String]:
	var strip: Array = strips(cfg)[reel]
	var n := strip.size()
	return [str(strip[posmod(stop - 1, n)]), str(strip[posmod(stop, n)]), str(strip[posmod(stop + 1, n)])] as Array[String]

## The pay table line these three symbols pay (the first that matches; the NOTHING line otherwise).
static func line_for(cfg: Dictionary, syms: Array) -> Dictionary:
	var last: Dictionary = {}
	for l: Dictionary in cfg.get("lines", []):
		last = l
		if l.has("all"):
			var all := true
			for s: Variant in syms:
				all = all and str(s) == str(l["all"])
			if all and syms.size() == REELS:
				return l
		elif l.has("count"):
			var k := 0
			for s: Variant in syms:
				if str(s) == str(l["count"]):
					k += 1
			if k == int(l["n"]):
				return l
		else:
			return l
	return last

## The exact count: {line id: combinations it pays, "_all": every combination}. Every stop combination once.
static func exact_counts(cfg: Dictionary) -> Dictionary:
	var st := strips(cfg)
	var out := {}
	for l: Dictionary in cfg.get("lines", []):
		out[str(l["id"])] = 0
	if st.size() != REELS:
		out["_all"] = 0
		return out
	var a: Array = st[0]
	var b: Array = st[1]
	var c: Array = st[2]
	for i in a.size():
		for j in b.size():
			for k in c.size():
				var l := line_for(cfg, [a[i], b[j], c[k]])
				var id := str(l.get("id", ""))
				out[id] = int(out.get(id, 0)) + 1
	out["_all"] = a.size() * b.size() * c.size()
	return out

## The return, exactly, in every 100 (a float: the plate prints it rounded).
static func exact_return(cfg: Dictionary) -> float:
	var counts := exact_counts(cfg)
	var all := int(counts["_all"])
	if all <= 0:
		return 0.0
	var paid := 0
	for l: Dictionary in cfg.get("lines", []):
		paid += int(counts.get(str(l["id"]), 0)) * int(l.get("pays", 0))
	return 100.0 * float(paid) / float(all)

func plate(cfg: Dictionary) -> Dictionary:
	var counts := exact_counts(cfg)
	var all := int(counts["_all"])
	var lines: Array = []
	for l: Dictionary in cfg.get("lines", []):
		var k := int(counts.get(str(l["id"]), 0))
		# Over the whole count, never reduced (the lead's ruling): the plate's table prints every chance in 512.
		lines.append({"id": str(l["id"]), "text": str(l["text"]), "short": str(l.get("short", l["text"])), "in": [k, all], "pays": int(l.get("pays", 0))})
	return {"title": str(cfg.get("title", "THE PAYROLL")), "stakes": cfg.get("stakes", [5, 10, 20]),
		"returns": roundi(exact_return(cfg)), "lines": lines}

## When reel `reel` (0..2) comes to rest, for a pull whose third reel stops at `reveal` (the view and the sounds); `n`:
## the pull's numbers (their stop gap), or [] for the data's.
static func stop_time(cfg: Dictionary, reel: int, reveal: float, n: Array = []) -> float:
	return reveal - float(REELS - 1 - reel) * gap_of(cfg, n)

## The reel time and the stop gap a pull was decided with (its numbers), else the data's.
static func spin_of(cfg: Dictionary, n: Array = []) -> float:
	return float(n[N_SPIN]) / 1000.0 if n.size() > N_SPIN else float(cfg.get("spin", SPIN))

static func gap_of(cfg: Dictionary, n: Array = []) -> float:
	return float(n[N_GAP]) / 1000.0 if n.size() > N_GAP else float(cfg.get("stop_gap", STOP_GAP))

# ---------------------------------------------------------------------------------------------
# The play.

## The stake is booked: draw the three stops and decide now (the base's "draw and decide together").
func begin(play: Dictionary, ask: Ask) -> void:
	var cfg := ask.cfg()
	var st := strips(cfg)
	var stops: Array = []
	for i in REELS:
		stops.append(ask.roll(play, "reel%d" % (i + 1), 0, (st[i] as Array).size() - 1))
	var l := line_for(cfg, symbols_at(cfg, stops))
	var tu := ask.tuning as Settings.Values
	var spin := Settings.f(tu, &"rec.payroll.spin", float(cfg.get("spin", SPIN)))
	var gap := Settings.f(tu, &"rec.payroll.stop_gap", float(cfg.get("stop_gap", STOP_GAP)))
	play["n"] = stops + [roundi(spin * 1000.0), roundi(gap * 1000.0)]
	ask.set_state(play, &"spin")
	ask.decide(play, str(l["id"]), int(play["stake"]) * int(l.get("pays", 0)), ask.t + spin)

## The bay keeps the stops of the newest decided pull (the same tick it is decided: the base runs the bays right after
## the stakes), so a screen that joins once the pull's row has gone still shows where the drums came to rest.
func bay_step(bay: Dictionary, plays: Array, _t: float, _ask: Ask) -> void:
	for p: Dictionary in plays:
		if str(p["line"]) != "" and (p["n"] as Array).size() >= REELS:
			bay["n"] = (p["n"] as Array).slice(0, REELS)

func auto(_play: Dictionary, _cfg: Dictionary) -> int:
	return -1
