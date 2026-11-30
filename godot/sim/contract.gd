# The lift's terminal: contracts (K1; the lead's gambling design, "The lift: the terminal"). Pure and deterministic: no
# drawing, no network. Only for a run made with the terminal (sim/run.gd with_terminal; net/host_rules.gd terminal_,
# the last parameter, only with the deal). Off, nothing here is called and RunState.terminal stays null.
#
# The owner, 28 Nov: "For elevator, think kiosk, which we will have to adjust elevator timing for". The design keeps the
# card (D1, sim/deal.gd) exactly and offers a CONTRACT beside it: a wager on the crew's own play on the next floor, won
# by doing it, never by a draw. Rules that never bend: odds are printed before a chance is taken (the pay, the stakes
# and the company's real record of that contract are printed on the offer); one bad roll never ends a run (a contract
# is not a roll, its stake is a share of the tapes held only, and a lost one never changes the day's verdict); the
# instrument never lies (the lead's ruling, 29 Nov: the offer prints the REAL RECORD of real play, "COMPANY RECORD:
# MADE n OF m." or "NO RECORD YET.", never a simulated or invented number) and a resident's rule is never named
# (tests/prop_terminal.gd reads every line).
#
# How a ride goes (numbers: live settings "THE TERMINAL", sim/settings.gd; data/contracts.json for floors and pays):
#  - The rides that deal the card (Deal.deals_on) may also offer one contract, for the floor one down: Rng
#    "contract:<seed>:<day>:<from depth>" picks among the kinds that floor's place may print (data "floors") and the
#    run allows (ONE STAYS and SECOND LOOK need two or more players, NO LIGHTS lamps or flares in the run, ON THE CLOCK
#    the quota; EVERYONE HOME also needs two or more: alone it could not be lost). A pot whose smallest stake is under
#    1 credit, stakes that fitted to the day's room left under terminal.net_cap would be under 1 credit or not three
#    different numbers (with_room), or a halt that would not fit: no offer, no halt.
#  - The record (TerminalState.record, kept by the host, carried run to run by the room): per kind, place, crew band
#    (1, 2, 3-4, 5-8) and, for ON THE CLOCK, cycle, how many taken contracts were judged and how many made (a void
#    one never counts). The pay is fixed at the offer: the kind's starting pay (2 for 1) until the entry has
#    terminal.record_min (30) judged, then floor(terminal.edge x judged / made) clamped to terminal.pay_lo to pay_hi
#    (2 to 9; none made: pay_hi). The data's simulated "rates" (K3's tool) are never used for an offer.
#  - The offer prints its name, what must be done, its pay, its record, and the three stakes (terminal.share1
#    to 3 percent of the tapes the crew holds; contract winnings are never staked again), scaled down together when
#    the largest one's win would pass the day's room under terminal.net_cap, so every win printed is paid in full
#    (with_room). At most 25 words.
#  - Each living player in the car answers: pass, or take with a share (1 to 3; a take with no share is the first);
#    ONE STAYS's take also names who stays. TAKEN the moment more than half take (ONE STAYS: and the one named is one
#    of the takers, their own consent); PASSED the moment half or more pass; no majority before the reading time unless
#    everyone has answered; nobody answering is a pass. The share is the most chosen among the takers, a tie to the
#    smaller; who stays is the most named, a tie or none to the first taker. The stake is fixed when it is taken.
#  - The halt: the car holds between floors (halted) until the card has nothing left to choose and the contract is
#    decided, or the reading time and terminal.answer run out. A player reads the card and then the contract, so the
#    reading time is the two together less one Deal.READ_LEAD (halt_times; the judge's round two, MUST 5); the time to
#    answer always starts after it and is never cut: a contract whose halt would pass terminal.ceiling (75 s) is not
#    offered.
#  - On arrival a taken contract is LIVE on that floor (VOID, the stake untouched, if the car stopped elsewhere: an
#    Express). The host judges it every tick from the run's own record (observe) and once more as the car leaves
#    (leave): MADE adds stake x (pay - 1) to the net, LOST takes the stake from it. The bank adds the net to what the
#    tapes bank, never under 0 (sim/run.gd _settle_day); a positive net is capped at terminal.net_cap of the larger of
#    that and the largest pot offered from today (bank_counted), which every printed win already fits under.
#  - A host's move (sim/host_move.gd, F6) voids a live contract and an offer still open or taken, and the halt ends
#    (moved): nothing staked is lost, nothing is paid, and nothing is judged on a floor it was not taken for.
#
# The six (see judge rules in observe and leave):
#   home    EVERYONE HOME   nobody of the floor's crew out, caught or left behind; all aboard, on their feet, at the end
#   clock   ON THE CLOCK    the floor quota met within the printed time of the doors opening
#   soft    SOFT SHOES      nobody sprints (moving) or shouts while on their feet off the car
#   second  SECOND LOOK     two different players each close a reading of a resident on the floor
#   stays   ONE STAYS       the named taker stays at the lift (in the car, or within the call button's reach of its
#                           doors: the car must leave and come back, C5) and is aboard on their feet at the end
#   dark    NO LIGHTS       lamps are switched off as the doors open; no lamp switched on and no flare used after that
# A player who drops off (sends no input) leaves the floor's crew; if the named player of ONE STAYS drops, or any of the
# floor's crew under EVERYONE HOME (so quitting cannot save it), it is VOID: the stake is returned, nothing paid.
extends RefCounted

const Rng = preload("res://sim/rng.gd")
const Settings = preload("res://sim/settings.gd")
const Deal = preload("res://sim/deal.gd")
const Places = preload("res://sim/places.gd")

const DATA_PATH := "res://data/contracts.json"
static var _data: Dictionary = {}

## The kinds, in order. The wire carries a kind as its index here.
const KINDS: Array[StringName] = [&"home", &"clock", &"soft", &"second", &"stays", &"dark"]
const NAME := {&"home": "EVERYONE HOME", &"clock": "ON THE CLOCK", &"soft": "SOFT SHOES", &"second": "SECOND LOOK",
	&"stays": "ONE STAYS", &"dark": "NO LIGHTS"}
## The places a contract may be for (the deck's floors; the Ward and the Reactor never print one).
const PLACES: Array[StringName] = [&"clinic", &"annex", &"playroom", &"arboretum"]
## The crew size bands the rates are kept by, and the cycles ON THE CLOCK's are kept by (3 is cycle 3 and deeper).
const BANDS: Array[String] = ["1", "2", "3-4", "5-8"]
const CYCLES: Array[String] = ["c1", "c2", "c3"]
## The offer's states and the live contract's. The wire carries a state as its index.
const STATES: Array[StringName] = [&"open", &"taken", &"passed"]
const LIVE_STATES: Array[StringName] = [&"holding", &"made", &"lost", &"void"]

const TAKE := 1
const PASS := 2

## The most words an offer prints (the owner, 27 Nov: not "enough time to read").
const MAX_WORDS := 25
## The pays the wire accepts (N for 1). The pay itself is set from the record (pay_of) within terminal.pay_lo to pay_hi.
const PAY_MIN := 2
const PAY_MAX := 99
## The record (the lead's ruling, 29 Nov: the kiosk prints the real record of real play, never a simulated rate): below
## RECORD_MIN judged contracts an entry pays its kind's starting pay (data "pay", live setting terminal.pay.<kind>);
## from it, floor(edge x judged / made) clamped to PAY_LO to PAY_HI (made 0: PAY_HI). All live settings.
const RECORD_MIN := 30
const PAY_LO := 2
const PAY_HI := 9
const PAY_START := 2

## The live settings' today (THE TERMINAL).
const CEILING := 75.0
const ANSWER := 8.0
const SETTLE := 7.0
## The share of a fair pay a contract with a record pays (pay = floor(EDGE x judged / made)), never under PAY_LO: so
## a contract made more often than EDGE / PAY_LO of the time has no house edge at all; the day's cap bounds it.
const EDGE := 0.9
## A day's positive net from contracts is at most this share of the tapes (the judge's round two, MUST 4: 0.25).
const NET_CAP := 0.25
## Why a host's move voids a contract, and why a drop voids EVERYONE HOME (printed after "CONTRACT VOID: <name>.").
const MOVED_WHY := "THE CREW WAS MOVED"
const DROP_WHY := "SOMEONE DROPPED OFF"
## The three stakes, percent of the tapes held (index 1 to 3).
const SHARES: Array[int] = [0, 10, 25, 50]

## One ride's contract. Replaced, never edited (copy()).
class Offer extends RefCounted:
	var seq := 0
	var kind: StringName = &""
	var pay := 2
	var place: StringName = &""
	## The floor it is for (one down from the ride's), its day and the ride's floor.
	var depth := 0
	var day := 0
	var from_depth := 0
	## The tapes held when it was offered, whole credits, and the three stakes printed (index 0 to 2: share 1 to 3).
	var pot := 0
	var stakes: Array[int] = [0, 0, 0]
	## ON THE CLOCK's printed seconds (0 for the others); the record it was offered on (its key, how many judged
	## contracts of it were made, how many were judged), printed as they are.
	var clock := 0
	var rec_key := ""
	var rec_made := 0
	var rec_judged := 0
	var opened := 0.0
	var read_until := 0.0
	var hold_until := 0.0
	var ceiling_at := 0.0
	var votes: Dictionary = {}
	var shares: Dictionary = {}
	var picks: Dictionary = {}
	var takers: Array[String] = []
	var state: StringName = &"open"
	var decided_at := -1.0
	var share := 0
	var stake := 0
	var named := ""

	func copy() -> Offer:
		var o := Offer.new()
		o.seq = seq
		o.kind = kind
		o.pay = pay
		o.place = place
		o.depth = depth
		o.day = day
		o.from_depth = from_depth
		o.pot = pot
		o.stakes = stakes.duplicate()
		o.clock = clock
		o.rec_key = rec_key
		o.rec_made = rec_made
		o.rec_judged = rec_judged
		o.opened = opened
		o.read_until = read_until
		o.hold_until = hold_until
		o.ceiling_at = ceiling_at
		o.votes = votes.duplicate()
		o.shares = shares.duplicate()
		o.picks = picks.duplicate()
		o.takers = takers.duplicate()
		o.state = state
		o.decided_at = decided_at
		o.share = share
		o.stake = stake
		o.named = named
		return o

## A contract in force on a floor (and, once settled, the last one). Replaced, never edited.
class Live extends RefCounted:
	var seq := 0
	var kind: StringName = &""
	var pay := 2
	var stake := 0
	var depth := 0
	var day := 0
	var named := ""
	var clock := 0
	## The record entry it is counted in when it is judged (Contract.record_key at the offer).
	var rec_key := ""
	var status: StringName = &"holding"
	## When it was made, lost or void (-1 while holding), and when the doors opened on its floor (-1 before).
	var at := -1.0
	var started := -1.0
	## The floor's crew (ids on their feet at arrival, less any who dropped off), who has recorded a resident, and why
	## it was lost or void.
	var crew: Array[String] = []
	var lookers: Array[String] = []
	var why := ""
	## Settled: the credits it moved (signed: + made, - lost, 0 void).
	var paid := 0
	var settled := false

	func copy() -> Live:
		var l := Live.new()
		l.seq = seq
		l.kind = kind
		l.pay = pay
		l.stake = stake
		l.depth = depth
		l.day = day
		l.named = named
		l.clock = clock
		l.rec_key = rec_key
		l.status = status
		l.at = at
		l.started = started
		l.crew = crew.duplicate()
		l.lookers = lookers.duplicate()
		l.why = why
		l.paid = paid
		l.settled = settled
		return l

## The run's terminal. Replaced, never edited (copy()).
class TerminalState extends RefCounted:
	var seq := 0
	var offer: Offer = null
	var live: Live = null
	var last: Live = null
	## Credits settled contracts have moved into (or out of) what will be banked since the last bank.
	var net := 0
	var halted := false
	var moved_at := -1.0
	## A double or nothing on the card has had its time added to the halt.
	var dbl_added := false
	## The largest pot an offer was opened from since the bank: the base of the day's cap (bank_counted).
	var cap_pot := 0
	## The record (record_key -> [made, judged]): every contract taken and judged made or lost, kept by the host and
	## carried from run to run by the room (server/room.gd, net/local_room.gd). Replaced, never edited in place.
	var record: Dictionary = {}

	func copy() -> TerminalState:
		var s := TerminalState.new()
		s.seq = seq
		s.offer = offer
		s.live = live
		s.last = last
		s.net = net
		s.halted = halted
		s.moved_at = moved_at
		s.dbl_added = dbl_added
		s.cap_pot = cap_pot
		s.record = record
		return s

## A new terminal carrying the record `record` (null: empty).
static func make(record: Variant = null) -> TerminalState:
	var st := TerminalState.new()
	st.record = record if record is Dictionary else {}
	return st

# ---------------------------------------------------------------------------------------------
# The data and the numbers.

static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
	return _data

static func info(kind: StringName) -> Dictionary:
	var c: Dictionary = data().get("contracts", {})
	return c.get(String(kind), {})

## The SIMULATED rates table in data/contracts.json (K3's tool, tests/contract_bench.gd). Kept for that tool and its
## checks only: since the lead's ruling of 29 Nov nothing here is ever used for an offer or printed (data_rates, rate_entry,
## entry_at, entry_ok, measured_rate, pay_for, offerable).
static func data_rates() -> Dictionary:
	var r: Variant = data().get("rates")
	return r if r is Dictionary else {}

## Whether `place` may print `kind` (data "floors").
static func prints_on(kind: StringName, place: StringName) -> bool:
	return (info(kind).get("floors", []) as Array).has(String(place))

## ON THE CLOCK's time on `place` as data has it (the live setting's today).
static func clock_default(place: StringName) -> int:
	var c: Dictionary = info(&"clock").get("clock", {})
	return int(c.get(String(place), 300))

## ON THE CLOCK's printed seconds on `place` (live setting terminal.clock.<place>).
static func clock_of(tuning: Settings.Values, place: StringName) -> int:
	return Settings.i(tuning, StringName("terminal.clock." + String(place)), clock_default(place))

static func ceiling(tuning: Settings.Values) -> float:
	return Settings.f(tuning, &"terminal.ceiling", CEILING)

static func answer_time(tuning: Settings.Values) -> float:
	return Settings.f(tuning, &"terminal.answer", ANSWER)

static func settle_time(tuning: Settings.Values) -> float:
	return Settings.f(tuning, &"terminal.settle", SETTLE)

static func edge(tuning: Settings.Values) -> float:
	return Settings.f(tuning, &"terminal.edge", EDGE)

static func net_cap(tuning: Settings.Values) -> float:
	return Settings.f(tuning, &"terminal.net_cap", NET_CAP)

## Share `share`'s percent of the pot (1 to 3; live settings terminal.share1 to 3).
static func share_pct(tuning: Settings.Values, share: int) -> int:
	if share < 1 or share > 3:
		return 0
	return clampi(Settings.i(tuning, StringName("terminal.share%d" % share), SHARES[share]), 0, 100)

## The stake of share `share` (1 to 3) of a pot of `pot` credits.
static func stake_of(tuning: Settings.Values, pot: int, share: int) -> int:
	return maxi(0, pot) * share_pct(tuning, share) / 100

## The three stakes of a pot (share 1 to 3).
static func stakes_of(tuning: Settings.Values, pot: int) -> Array[int]:
	return [stake_of(tuning, pot, 1), stake_of(tuning, pot, 2), stake_of(tuning, pot, 3)] as Array[int]

## The smallest stake a pot offers: under 1, no contract is offered (nothing to stake).
static func least_stake(tuning: Settings.Values, pot: int) -> int:
	var s := stakes_of(tuning, pot)
	return mini(s[0], mini(s[1], s[2]))

## A share's name on the screen ("A TENTH" for 10 percent, else the percent).
static func share_label(tuning: Settings.Values, share: int) -> String:
	var p := share_pct(tuning, share)
	match p:
		10:
			return "A TENTH"
		25:
			return "A QUARTER"
		50:
			return "A HALF"
	return "%d%%" % p

## The band a crew of `n` players on their feet is measured in.
static func band_of(n: int) -> String:
	if n <= 1:
		return "1"
	if n == 2:
		return "2"
	return "3-4" if n <= 4 else "5-8"

## The cycle key of floor `depth` (ON THE CLOCK's rates; cycle 3 and deeper share "c3").
static func cycle_key(depth: int) -> String:
	return "c%d" % clampi(Places.cycle_of(depth), 1, 3)

## The rates table's entry for `kind` on `place` with a crew of `crew_n` on floor `depth`: {"measured", "rate", "runs"},
## or {} when the table has none.
static func rate_entry(rates: Dictionary, place: StringName, kind: StringName, crew_n: int, depth: int) -> Dictionary:
	var by_kind: Variant = (rates.get(String(place), {}) as Dictionary).get(String(kind))
	if not by_kind is Dictionary:
		return {}
	var e: Variant = (by_kind as Dictionary).get(band_of(crew_n))
	if kind == &"clock" and e is Dictionary:
		e = (e as Dictionary).get(cycle_key(depth))
	return e if e is Dictionary else {}

## The entry at band key `band` (and cycle key `cyc` for ON THE CLOCK, else ""), {} when absent (data_check).
static func entry_at(rates: Dictionary, place: StringName, kind: StringName, band: String, cyc: String) -> Dictionary:
	var by_kind: Variant = (rates.get(String(place), {}) as Dictionary).get(String(kind))
	var e: Variant = (by_kind as Dictionary).get(band) if by_kind is Dictionary else null
	if cyc != "" and e is Dictionary:
		e = (e as Dictionary).get(cyc)
	return e if e is Dictionary else {}

## Whether an entry is in shape: measured true or false, a rate 0 to 1, whole runs; a measured one has runs and a rate.
static func entry_ok(e: Dictionary) -> bool:
	if not e.get("measured") is bool or not (e.get("rate") is float or e.get("rate") is int) or not (e.get("runs") is float or e.get("runs") is int):
		return false
	var r := float(e["rate"])
	var n := float(e["runs"])
	if r < 0.0 or r > 1.0 or n < 0.0 or n != floorf(n):
		return false
	return not bool(e["measured"]) or (r > 0.0 and n >= 1.0)

## The measured make-rate of an entry (0 to 1), or -1 when it is not measured (never printed, never offered).
static func measured_rate(e: Dictionary) -> float:
	if e.get("measured") != true or not (e.get("rate") is float or e.get("rate") is int):
		return -1.0
	var r := float(e["rate"])
	return r if r > 0.0 and r <= 1.0 else -1.0

## The pay (N for 1) for a measured rate: floor(edge / rate), the house edge printed in it.
static func pay_for(tuning: Settings.Values, rate: float) -> int:
	if rate <= 0.0:
		return 0
	return floori(edge(tuning) / rate + 1e-9)

## Whether an entry may be offered: measured, and its pay within PAY_MIN to PAY_MAX.
static func offerable(tuning: Settings.Values, e: Dictionary) -> bool:
	var r := measured_rate(e)
	if r < 0.0:
		return false
	var p := pay_for(tuning, r)
	return p >= PAY_MIN and p <= PAY_MAX

# ---------------------------------------------------------------------------------------------
# The record (the real counts of real play) and the pay set from it.

## The record's key of `kind` on `place` for a crew of `crew_n` on floor `depth`: "<kind>:<place>:<band>" and, for ON
## THE CLOCK, ":<cycle>".
static func record_key(place: StringName, kind: StringName, crew_n: int, depth: int) -> String:
	var k := "%s:%s:%s" % [kind, place, band_of(crew_n)]
	return k + ":" + cycle_key(depth) if kind == &"clock" else k

## [made, judged] of a key in a record ([0, 0] when it has none).
static func record_counts(record: Dictionary, key: String) -> Array[int]:
	var v: Variant = record.get(key)
	if v is Array and (v as Array).size() == 2:
		return [int(v[0]), int(v[1])] as Array[int]
	return [0, 0] as Array[int]

## The record a room keeps after a tick of run `s` (a RunState or null): the run's own when it has the terminal (the
## host added to it), else `kept` itself. So with the terminal off nothing is ever changed or written.
static func record_after(s: Variant, kept: Dictionary) -> Dictionary:
	if s == null or s.get("terminal") == null:
		return kept
	return (s.terminal as TerminalState).record

## A copy of `record` with one more judged contract on `key` (made or not).
static func record_add(record: Dictionary, key: String, made: bool) -> Dictionary:
	var out := record.duplicate()
	var c := record_counts(record, key)
	out[key] = [c[0] + (1 if made else 0), c[1] + 1]
	return out

static func record_min(tuning: Settings.Values) -> int:
	return Settings.i(tuning, &"terminal.record_min", RECORD_MIN)

static func pay_lo(tuning: Settings.Values) -> int:
	return clampi(Settings.i(tuning, &"terminal.pay_lo", PAY_LO), PAY_MIN, PAY_MAX)

static func pay_hi(tuning: Settings.Values) -> int:
	return clampi(Settings.i(tuning, &"terminal.pay_hi", PAY_HI), pay_lo(tuning), PAY_MAX)

## A kind's starting pay (data "pay"; live setting terminal.pay.<kind>), within the wire's bounds.
static func start_pay(tuning: Settings.Values, kind: StringName) -> int:
	return clampi(Settings.i(tuning, StringName("terminal.pay." + String(kind)), int(info(kind).get("pay", PAY_START))), PAY_MIN, PAY_MAX)

## The pay (N for 1) of `kind` with `made` of `judged` on its record: under terminal.record_min judged, the starting
## pay; from it, floor(edge x judged / made) clamped to terminal.pay_lo to pay_hi, or pay_hi when none was made.
static func pay_of(tuning: Settings.Values, kind: StringName, made: int, judged: int) -> int:
	if judged < record_min(tuning):
		return start_pay(tuning, kind)
	if made <= 0:
		return pay_hi(tuning)
	return clampi(floori(edge(tuning) * float(judged) / float(made) + 1e-9), pay_lo(tuning), pay_hi(tuning))

## The record as text, for a save file (net/local_room.gd): "GDK1|<kind>.<place>.<band>[.<cycle>]=<made>/<judged>,..."
## with each part as its index (so a full record fits a save line), sorted.
static func record_text(record: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: Variant in record:
		var code := _record_code(str(key))
		var c := record_counts(record, str(key))
		if code != "" and c[1] > 0 and c[0] >= 0 and c[0] <= c[1]:
			parts.append("%s=%d/%d" % [code, c[0], c[1]])
	parts.sort()
	return "GDK1|" + ",".join(parts)

## The record read from record_text's text; anything out of shape (or missing) is an empty record, never an error.
static func record_from_text(text: String) -> Dictionary:
	var out := {}
	var t := text.strip_edges()
	if not t.begins_with("GDK1|"):
		return out
	var body := t.substr(5)
	if body == "":
		return out
	for part in body.split(","):
		var kv := part.split("=")
		if kv.size() != 2:
			return {}
		var key := _record_key_of(kv[0])
		var mj := kv[1].split("/")
		if key == "" or mj.size() != 2 or not mj[0].is_valid_int() or not mj[1].is_valid_int():
			return {}
		var made := mj[0].to_int()
		var judged := mj[1].to_int()
		if made < 0 or judged < 1 or made > judged or judged > 999999999 or out.has(key):
			return {}
		out[key] = [made, judged]
	return out

static func _record_code(key: String) -> String:
	var p := key.split(":")
	if p.size() < 3 or p.size() > 4:
		return ""
	var k := KINDS.find(StringName(p[0]))
	var pl := PLACES.find(StringName(p[1]))
	var b := BANDS.find(p[2])
	if k < 0 or pl < 0 or b < 0:
		return ""
	if KINDS[k] == &"clock":
		if p.size() != 4 or CYCLES.find(p[3]) < 0:
			return ""
		return "%d.%d.%d.%d" % [k, pl, b, CYCLES.find(p[3])]
	return "%d.%d.%d" % [k, pl, b] if p.size() == 3 else ""

static func _record_key_of(code: String) -> String:
	var p := code.split(".")
	for x in p:
		if not x.is_valid_int():
			return ""
	if p.size() < 3 or p.size() > 4:
		return ""
	var k := p[0].to_int()
	var pl := p[1].to_int()
	var b := p[2].to_int()
	if k < 0 or k >= KINDS.size() or pl < 0 or pl >= PLACES.size() or b < 0 or b >= BANDS.size():
		return ""
	var key := "%s:%s:%s" % [KINDS[k], PLACES[pl], BANDS[b]]
	if KINDS[k] == &"clock":
		if p.size() != 4 or p[3].to_int() < 0 or p[3].to_int() >= CYCLES.size():
			return ""
		return key + ":" + CYCLES[p[3].to_int()]
	return key if p.size() == 3 else ""

# ---------------------------------------------------------------------------------------------
# Which contract.

## The kinds a floor of `place` may print in a run whose facts are `facts` ({"crew": players on their feet,
## "lights": lamps or flares in the run, "quota": the floor quota on}), in KINDS order: every kind whose own conditions
## hold (the lead's ruling, 29 Nov: no measured rate is needed; no number that is not a real count is ever printed).
static func eligible(place: StringName, facts: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	if not PLACES.has(place):
		return out
	var crew := int(facts.get("crew", 0))
	for k in KINDS:
		if not prints_on(k, place):
			continue
		if (k == &"stays" or k == &"second" or k == &"home") and crew < 2:
			continue
		if k == &"dark" and not bool(facts.get("lights", false)):
			continue
		if k == &"clock" and not bool(facts.get("quota", false)):
			continue
		out.append(k)
	return out

## The contract for the ride from `from_depth` on day `day` (a pure function of the seed), or &"" for none.
static func draw(seed: String, day: int, from_depth: int, place: StringName, facts: Dictionary) -> StringName:
	var kinds := eligible(place, facts)
	if kinds.is_empty():
		return &""
	return Rng.make_rng("contract:%s:%d:%d" % [seed, day, from_depth]).pick(kinds)

## The offer's reading time: the words it prints (offer_lines) at deal.read_wps after Deal.READ_LEAD.
static func read_time(tuning: Settings.Values, o: Offer) -> float:
	return Deal.read_seconds(tuning, offer_lines(o))

## The halt's times from its start: [reading time, hold, ceiling]. A player reads the card and then the contract, so
## the reading time is the two together less one Deal.READ_LEAD (the notice is spent once; `card_read` 0 without a
## card: the contract's alone); the hold is that and terminal.answer, never cut; the ceiling is terminal.ceiling. A hold past the ceiling is never cut to fit: that ride
## offers no contract (sim/run.gd _terminal_ride), and the car rides as it would with the card alone.
static func halt_times(tuning: Settings.Values, card_read: float, contract_read: float) -> Array[float]:
	var read := maxf(card_read, contract_read)
	if card_read > 0.0 and contract_read > 0.0:
		read = maxf(read, card_read + contract_read - Deal.READ_LEAD)
	var hold := read + answer_time(tuning)
	return [read, hold, ceiling(tuning)] as Array[float]

## Whether a halt of `times` (halt_times) fits under its ceiling with the full time to answer.
static func fits(times: Array[float]) -> bool:
	return times[1] <= times[2] + 1e-9

## The offer of `kind` for floor `depth` of `place` with a crew of `crew_n`, the tapes held `pot` (not yet opened), on
## the record `record`: its counts and the pay set from them, fixed now and printed.
static func preview(tuning: Settings.Values, record: Dictionary, kind: StringName, place: StringName, pot: int, crew_n: int, depth: int) -> Offer:
	var o := Offer.new()
	o.kind = kind
	o.place = place
	o.depth = depth
	o.pot = maxi(0, pot)
	o.stakes = stakes_of(tuning, o.pot)
	o.clock = clock_of(tuning, place) if kind == &"clock" else 0
	o.rec_key = record_key(place, kind, crew_n, depth)
	var c := record_counts(record, o.rec_key)
	o.rec_made = c[0]
	o.rec_judged = c[1]
	o.pay = pay_of(tuning, kind, c[0], c[1])
	return o

## The day's room for contract winnings with the tapes held `pot` and the net `net` so far today:
## floor(terminal.net_cap x pot) less what has been won net so far (a loss lowers the pot instead).
static func room_of(tuning: Settings.Values, pot: int, net: int) -> int:
	return floori(float(maxi(0, pot)) * net_cap(tuning) + 1e-9) - maxi(0, net)

## Offer `o` (preview) with its stakes fitted to the day's room `room` (the lead's ruling, 30 Nov): when the largest
## stake's win (stake x (pay - 1)) would pass the room, all three are scaled by the same factor so that win exactly
## fits, each floored to whole credits, keeping their proportions. Null (no contract that ride) when the smallest is
## then under 1 credit or the three are not three different numbers. Every printed win then fits the room: what is
## printed is always what is paid, and a long shot comes back as a small stake at its full pay.
## What a contract of `pay` for 1 at `stake` adds to the day's net when it settles as `status`: made stake x (pay - 1),
## lost -stake, anything else 0. The one sum leave() pays and every screen prints before the take (K2X).
static func paid_for(status: StringName, stake: int, pay: int) -> int:
	if status == &"made":
		return stake * (pay - 1)
	if status == &"lost":
		return -stake
	return 0

static func with_room(o: Offer, room: int) -> Offer:
	var per := maxi(1, o.pay - 1)
	var top := maxi(o.stakes[0], maxi(o.stakes[1], o.stakes[2]))
	var out := o.copy()
	if top * per > room:
		var den := maxi(1, top * per)
		var r := maxi(0, room)
		out.stakes = [o.stakes[0] * r / den, o.stakes[1] * r / den, o.stakes[2] * r / den] as Array[int]
	var sk := out.stakes
	if mini(sk[0], mini(sk[1], sk[2])) < 1 or sk[0] == sk[1] or sk[1] == sk[2] or sk[0] == sk[2]:
		return null
	return out

## The state with offer `o` (preview) opened at `t` for the ride from `from_depth` on day `day`. `times`: halt_times.
static func open(st: TerminalState, o0: Offer, day: int, from_depth: int, t: float, times: Array[float]) -> TerminalState:
	var out := st.copy()
	var o := o0.copy()
	out.seq = st.seq + 1
	o.seq = out.seq
	o.day = day
	o.from_depth = from_depth
	o.opened = t
	o.read_until = t + times[0]
	o.hold_until = t + times[1]
	o.ceiling_at = t + times[2]
	out.offer = o
	out.halted = true
	out.moved_at = -1.0
	out.dbl_added = false
	out.cap_pot = maxi(st.cap_pot, o.pot)
	return out

# ---------------------------------------------------------------------------------------------
# Answers.

## The crew's answers this tick. `crew`: the living players in the car, in seat order. `answers`: {player id: the
## deal's answer, [seq, choice, pick, double, use, contract seq, contract choice, share, named]}; shorter answers
## carry no contract answer. Returns the new state (or `st` itself) and appends what happened to `events`.
static func answer(st: TerminalState, crew: Array[String], answers: Dictionary, t: float, events: Array[Dictionary]) -> TerminalState:
	if st.offer == null or st.offer.state != &"open":
		return st
	var o := st.offer
	var no := o.copy()
	var changed := false
	for id in crew:
		var a: Variant = answers.get(id)
		if not a is Array or (a as Array).size() < 9 or int(a[5]) != o.seq:
			continue
		var choice := int(a[6])
		if choice != TAKE and choice != PASS:
			continue
		if int(no.votes.get(id, 0)) != choice:
			no.votes[id] = choice
			changed = true
			if choice == TAKE and not no.takers.has(id):
				no.takers.append(id)
			elif choice == PASS:
				no.takers.erase(id)
				no.shares.erase(id)
				no.picks.erase(id)
		if choice == TAKE:
			var share := int(a[7])
			if share < 1 or share > 3:
				share = 1
			if int(no.shares.get(id, 0)) != share:
				no.shares[id] = share
				changed = true
			var pick := str(a[8])
			if o.kind == &"stays" and pick != "" and crew.has(pick) and str(no.picks.get(id, "")) != pick:
				no.picks[id] = pick
				changed = true
	for id: String in no.votes.keys():
		if not crew.has(id):
			no.votes.erase(id)
			no.takers.erase(id)
			no.shares.erase(id)
			no.picks.erase(id)
			changed = true
	var takes := 0
	var passes := 0
	for id: String in no.votes:
		if int(no.votes[id]) == TAKE:
			takes += 1
		else:
			passes += 1
	var n := crew.size()
	var may_decide := t >= o.read_until - 1e-9 or (n > 0 and no.votes.size() >= n)
	var take_ok := n > 0 and takes * 2 > n
	if take_ok and no.kind == &"stays":
		# ONE STAYS counts as taken only if the one named is one of the takers: their own take is their consent.
		take_ok = no.takers.has(named_of(no, crew))
	var would := take_ok or (n > 0 and passes * 2 >= n)
	if not changed and not (may_decide and would):
		return st
	var out := st.copy()
	if may_decide and take_ok:
		no.state = &"taken"
		no.decided_at = t
		no.share = share_of(no)
		no.stake = no.stakes[no.share - 1]
		no.named = named_of(no, crew) if no.kind == &"stays" else ""
		events.append({"type": "contractTaken", "t": t, "seq": no.seq, "kind": String(no.kind), "share": no.share, "stake": no.stake, "named": no.named})
	elif may_decide and n > 0 and passes * 2 >= n:
		no.state = &"passed"
		no.decided_at = t
		events.append({"type": "contractPassed", "t": t, "seq": no.seq, "kind": String(no.kind)})
	out.offer = no
	return out

## The share the takers chose most (a tie to the smaller).
static func share_of(o: Offer) -> int:
	var counts := [0, 0, 0, 0]
	for id: String in o.shares:
		if int(o.votes.get(id, 0)) == TAKE:
			counts[clampi(int(o.shares[id]), 1, 3)] += 1
	var best := 1
	for k: int in [1, 2, 3]:
		if counts[k] > counts[best]:
			best = k
	return best

## Who stays: the most named by the takers; a tie, or nobody named, to the first taker.
static func named_of(o: Offer, crew: Array[String]) -> String:
	var first := o.takers[0] if not o.takers.is_empty() else (crew[0] if not crew.is_empty() else "")
	var counts := {}
	for id: String in o.picks:
		if int(o.votes.get(id, 0)) == TAKE:
			var p := str(o.picks[id])
			counts[p] = int(counts.get(p, 0)) + 1
	var best := ""
	var best_n := 0
	var tie := false
	for id in crew:
		var c := int(counts.get(id, 0))
		if c > best_n:
			best = id
			best_n = c
			tie = false
		elif c == best_n and c > 0:
			tie = true
	return best if best != "" and not tie else first

## Whether the offer needs nothing more from the crew (taken or passed, or no offer).
static func decided(st: TerminalState) -> bool:
	return st.offer == null or st.offer.state != &"open"

## The halt ends at `t`: an open offer is passed; the car moves.
static func release(st: TerminalState, t: float, events: Array[Dictionary]) -> TerminalState:
	if not st.halted:
		return st
	var out := st.copy()
	if st.offer != null and st.offer.state == &"open":
		var no := st.offer.copy()
		no.state = &"passed"
		no.decided_at = t
		out.offer = no
		events.append({"type": "contractPassed", "t": t, "seq": no.seq, "kind": String(no.kind)})
	out.halted = false
	out.moved_at = t
	events.append({"type": "terminalMoved", "t": t, "seq": st.offer.seq if st.offer != null else 0})
	return out

## The halt's clock pushed to `until` (a double or nothing's reading and answer time, once a ride): its answer time is
## never cut either, so the ceiling is raised with it if needed. The state unchanged when it would not move later.
static func with_hold(st: TerminalState, until: float) -> TerminalState:
	if st.offer == null:
		return st
	if until <= st.offer.hold_until:
		var o0 := st.copy()
		o0.dbl_added = true
		return o0
	var out := st.copy()
	out.offer = st.offer.copy()
	out.offer.hold_until = until
	out.offer.ceiling_at = maxf(st.offer.ceiling_at, until)
	out.dbl_added = true
	return out

# ---------------------------------------------------------------------------------------------
# The floor.

## The car has arrived on floor `depth` of day `day` with `crew` (ids on their feet): a taken offer for this floor is
## live; one for another floor (an Express) is void.
static func arrive(st: TerminalState, depth: int, day: int, crew: Array[String], t: float, events: Array[Dictionary]) -> TerminalState:
	if st.offer == null:
		return st
	var out := st.copy()
	var o := st.offer
	out.offer = null
	out.halted = false
	if o.state != &"taken":
		return out
	var l := Live.new()
	l.seq = o.seq
	l.kind = o.kind
	l.pay = o.pay
	l.stake = o.stake
	l.depth = o.depth
	l.day = o.day
	l.named = o.named
	l.clock = o.clock
	l.rec_key = o.rec_key
	l.crew = crew.duplicate()
	if depth != o.depth or day != o.day:
		l.status = &"void"
		l.why = "THE FLOOR WAS SKIPPED"
		l.at = t
		l.settled = true
		out.last = l
		events.append({"type": "contractSettled", "t": t, "seq": l.seq, "kind": String(l.kind), "status": "void", "paid": 0, "net": out.net})
		return out
	out.live = l
	events.append({"type": "contractLive", "t": t, "seq": l.seq, "kind": String(l.kind), "depth": depth, "named": l.named})
	return out

## One tick of judging from the run's own record. `facts`: {"players": [{"id", "status", "aboard", "at_lift", "red"}],
## "recorders": [ids who closed a resident reading this tick], "lights": a lamp switched on or a flare used this tick,
## "quota_met": the floor quota met, "dropped": [ids of the floor's crew who sent no input this tick]}. Only while the
## live contract is holding.
static func observe(st: TerminalState, facts: Dictionary, t: float, events: Array[Dictionary]) -> TerminalState:
	var l := st.live
	if l == null or l.status != &"holding":
		return st
	var nl := l.copy()
	var changed := false
	if nl.started < 0.0:
		nl.started = t
		changed = true
	# A player who drops off leaves the floor's crew (the crew pays for its play, never for the network); the named
	# player of ONE STAYS dropping off makes it void, the stake untouched.
	for id: Variant in facts.get("dropped", []):
		var was_crew := nl.crew.has(str(id))
		if was_crew:
			nl.crew.erase(str(id))
			changed = true
		if (l.kind == &"stays" and str(id) == nl.named) or (l.kind == &"home" and was_crew):
			nl.status = &"void"
			nl.at = t
			nl.why = "THE ONE NAMED DROPPED OFF" if l.kind == &"stays" else DROP_WHY
			events.append({"type": "contractVoid", "t": t, "seq": nl.seq, "kind": String(nl.kind), "why": nl.why})
			var vo := st.copy()
			vo.live = nl
			return vo
	var players: Array = facts.get("players", [])
	var lost_why := ""
	var made := false
	match l.kind:
		&"home":
			for r: Dictionary in players:
				if nl.crew.has(str(r["id"])) and str(r["status"]) in ["out", "caught", "leftBehind"]:
					lost_why = "SOMEONE DID NOT COME HOME"
		&"clock":
			if bool(facts.get("quota_met", false)) and t - nl.started <= float(nl.clock) + 1e-9:
				made = true
			elif t - nl.started > float(nl.clock) + 1e-9:
				lost_why = "THE CLOCK RAN OUT"
		&"soft":
			for r: Dictionary in players:
				if bool(r.get("red", false)):
					lost_why = "SOMEONE SPRINTED OR SHOUTED"
		&"second":
			for id: Variant in facts.get("recorders", []):
				if not nl.lookers.has(str(id)):
					nl.lookers.append(str(id))
					changed = true
			if nl.lookers.size() >= 2:
				made = true
		&"stays":
			for r: Dictionary in players:
				if str(r["id"]) == nl.named and str(r["status"]) != "ok":
					lost_why = "THEY WENT DOWN"
				elif str(r["id"]) == nl.named and not bool(r.get("at_lift", false)):
					lost_why = "THEY LEFT THE LIFT"
		&"dark":
			if bool(facts.get("lights", false)):
				lost_why = "A LIGHT WAS USED"
	if lost_why != "":
		nl.status = &"lost"
		nl.at = t
		nl.why = lost_why
		events.append({"type": "contractLost", "t": t, "seq": nl.seq, "kind": String(nl.kind), "why": lost_why})
	elif made:
		nl.status = &"made"
		nl.at = t
		events.append({"type": "contractMade", "t": t, "seq": nl.seq, "kind": String(nl.kind)})
	elif not changed:
		return st
	var out := st.copy()
	out.live = nl
	return out

## The car leaves the live contract's floor with `ok` ({id: true}: aboard and on their feet): judged one last time,
## then settled into the net.
static func leave(st: TerminalState, ok: Dictionary, t: float, events: Array[Dictionary]) -> TerminalState:
	var l := st.live
	if l == null:
		return st
	var nl := l.copy()
	if nl.status == &"holding":
		var lost_why := ""
		match nl.kind:
			&"home":
				for id in nl.crew:
					if not ok.has(id):
						lost_why = "SOMEONE DID NOT COME HOME"
			&"clock":
				lost_why = "THE CLOCK RAN OUT"
			&"second":
				lost_why = "ONLY ONE LOOK"
			&"stays":
				if not ok.has(nl.named):
					lost_why = "THEY LEFT THE LIFT"
		if lost_why != "":
			nl.status = &"lost"
			nl.why = lost_why
			events.append({"type": "contractLost", "t": t, "seq": nl.seq, "kind": String(nl.kind), "why": lost_why})
		else:
			nl.status = &"made"
			events.append({"type": "contractMade", "t": t, "seq": nl.seq, "kind": String(nl.kind)})
		nl.at = t
	var out := st.copy()
	nl.paid = paid_for(nl.status, nl.stake, nl.pay)
	nl.settled = true
	out.net = st.net + nl.paid
	# The record: a contract judged made or lost counts (a void one never does), at this moment, by the host.
	if (nl.status == &"made" or nl.status == &"lost") and nl.rec_key != "":
		out.record = record_add(st.record, nl.rec_key, nl.status == &"made")
	out.live = null
	out.last = nl
	events.append({"type": "contractSettled", "t": t, "seq": nl.seq, "kind": String(nl.kind), "status": String(nl.status), "paid": nl.paid, "net": out.net})
	return out

## What the net adds to `banked` (what the tapes bank): a loss in full (never under 0 in all), a gain at most
## terminal.net_cap of `banked`.
static func counted_net(tuning: Settings.Values, net: int, banked: int) -> int:
	if net <= 0:
		return maxi(net, -maxi(0, banked))
	return mini(net, floori(float(maxi(0, banked)) * net_cap(tuning) + 1e-9))

## What the net adds to `banked` at the bank: a loss as counted_net; a gain at most terminal.net_cap of the larger of
## `banked` and the largest pot offered from today (TerminalState.cap_pot). Every printed win was limited to the room
## left under that cap at its offer (with_room), so the sum of printed settles is always paid in full.
static func bank_counted(tuning: Settings.Values, st: TerminalState, banked: int) -> int:
	if st.net <= 0:
		return counted_net(tuning, st.net, banked)
	return counted_net(tuning, st.net, maxi(banked, st.cap_pot))

## A host's move (sim/host_move.gd apply, F6) at `t`: a live contract (whatever it has done so far) and an offer still
## open or taken are void (the stake untouched, nothing paid, never counted in the record), and the halt ends, so lamps
## drain again and no contract is ever judged on a floor it was not taken for. `st` itself when there is nothing to do.
static func moved(st: TerminalState, t: float, events: Array[Dictionary]) -> TerminalState:
	if st.live == null and st.offer == null and not st.halted:
		return st
	var out := st.copy()
	out.offer = null
	out.halted = false
	var o := st.offer
	if o != null and o.state != &"passed":
		events.append({"type": "contractVoid", "t": t, "seq": o.seq, "kind": String(o.kind), "why": MOVED_WHY})
		if o.state == &"taken":
			var lt := Live.new()
			lt.seq = o.seq
			lt.kind = o.kind
			lt.pay = o.pay
			lt.stake = o.stake
			lt.depth = o.depth
			lt.day = o.day
			lt.named = o.named
			lt.clock = o.clock
			lt.rec_key = o.rec_key
			lt.status = &"void"
			lt.why = MOVED_WHY
			lt.at = t
			lt.settled = true
			out.last = lt
			events.append({"type": "contractSettled", "t": t, "seq": lt.seq, "kind": String(lt.kind), "status": "void", "paid": 0, "net": out.net})
	if st.live != null:
		var nl := st.live.copy()
		nl.status = &"void"
		nl.why = MOVED_WHY
		nl.at = t
		nl.paid = 0
		nl.settled = true
		out.live = null
		out.last = nl
		events.append({"type": "contractVoid", "t": t, "seq": nl.seq, "kind": String(nl.kind), "why": MOVED_WHY})
		events.append({"type": "contractSettled", "t": t, "seq": nl.seq, "kind": String(nl.kind), "status": "void", "paid": 0, "net": out.net})
	return out

## The day is banked (or wiped): the net is spent, and a contract still live (none should be) is void. `counted`: what
## the net added to the bank (counted_net; 0 on a wipe).
static func banked(st: TerminalState, t: float, events: Array[Dictionary], counted := 0) -> TerminalState:
	if st.net == 0 and st.live == null and st.offer == null and st.cap_pot == 0:
		return st
	var out := st.copy()
	out.cap_pot = 0
	if st.net != 0:
		events.append({"type": "terminalBanked", "t": t, "net": st.net, "counted": counted})
	out.net = 0
	out.offer = null
	out.halted = false
	if st.live != null:
		var nl := st.live.copy()
		nl.status = &"void"
		nl.at = t
		nl.settled = true
		nl.paid = 0
		out.last = nl
		out.live = null
		events.append({"type": "contractSettled", "t": t, "seq": nl.seq, "kind": String(nl.kind), "status": "void", "paid": 0, "net": 0})
	return out

# ---------------------------------------------------------------------------------------------
# The words. Every line the offer, the floor and the settle print. None names a resident's rule.

static func _secs(n: int) -> String:
	return "%d:%02d" % [n / 60, n % 60]

## What must be done, in one plain line. Each is judged by exactly what it says (observe, leave). K3 shortened three by a
## word or two so an offer with the rate line "COMPANY TRIALS: MADE N IN 100." stays at most MAX_WORDS ("arrival" is the
## doors opening, when the clock starts; "departure" is the car leaving; "the lift" is the car or within the call
## button's reach of its doors, as judged).
static func what_line(kind: StringName, clock := 0, named := "") -> String:
	match kind:
		&"home":
			return "NOBODY DOWN OR LEFT BEHIND AT DEPARTURE."
		&"clock":
			return "QUOTA MET WITHIN %s OF ARRIVAL." % _secs(clock)
		&"soft":
			return "NOBODY SPRINTS OR SHOUTS OFF THE CAR."
		&"second":
			return "TWO DIFFERENT PLAYERS EACH RECORD THE RESIDENT."
		&"stays":
			return ("%s NEVER LEAVES THE LIFT." % named.to_upper()) if named != "" else "ONE OF YOU NEVER LEAVES THE LIFT."
		&"dark":
			return "NO LAMP OR FLARE LIT ON THE FLOOR."
	return ""

## How often it was made: the real record of real play, as it is, however small (the lead's ruling, 29 Nov): "COMPANY
## RECORD: MADE n OF m." with the judged contracts on the offer's record entry, or "NO RECORD YET." with none. No
## percent, no simulated figure: never a number that is not a real count.
static func rate_line(o: Offer) -> String:
	if o.rec_judged <= 0:
		return "NO RECORD YET."
	return "COMPANY RECORD: MADE %d OF %d." % [o.rec_made, o.rec_judged]

static func pay_line(o: Offer) -> String:
	return "PAYS %d FOR 1." % o.pay

## The three stakes (share 1 to 3), numbers only: the keys 1 to 8 are the card's, so no digit reads as a key.
static func stakes_line(o: Offer) -> String:
	return "STAKE %d, %d OR %d." % [o.stakes[0], o.stakes[1], o.stakes[2]]

## The offer as it is printed before anyone answers, in order: the name, what must be done, the pay, its record, the
## stakes. At most MAX_WORDS words; they are the reading time's (read_time). The screen may print fewer,
## never more (the crew's names to pick who stays are picked, not read).
static func offer_lines(o: Offer) -> PackedStringArray:
	return PackedStringArray([
		str(NAME.get(o.kind, "")),
		what_line(o.kind, o.clock),
		pay_line(o),
		rate_line(o),
		stakes_line(o),
	])

## The halt's lamp.
static func halt_line() -> String:
	return "HELD FOR SELF-ASSESSMENT"

## The floor's HUD line.
static func live_line(l: Live) -> String:
	if l == null:
		return ""
	match l.status:
		&"holding":
			return "CONTRACT: %s. HOLDING." % str(NAME.get(l.kind, ""))
		&"made":
			return "CONTRACT: %s. MADE." % str(NAME.get(l.kind, ""))
		&"lost":
			return "CONTRACT LOST."
		&"void":
			return "CONTRACT VOID."
	return ""

## The company's word after a settle's true number (K2X): one dry line for a win and one for a loss.
const MADE_GLOSS := "WELL ASSESSED."
const LOST_GLOSS := "THANK YOU FOR YOUR CONFIDENCE."

## The settle, as the terminal prints it on the ride after. `who`: the name of the one named (ONE STAYS), printed in
## place of THEY in the why when given (the rules keep the why as judged).
static func settle_lines(l: Live, who := "") -> PackedStringArray:
	if l == null:
		return PackedStringArray()
	var n := str(NAME.get(l.kind, ""))
	match l.status:
		&"made":
			return PackedStringArray(["CONTRACT MADE: %s." % n, "%d ADDED TO THE DAY'S PAY." % l.paid, MADE_GLOSS])
		&"lost":
			var why := l.why
			if who != "" and why.begins_with("THEY "):
				why = who.to_upper() + why.substr(4)
			return PackedStringArray(["CONTRACT LOST: %s." % n, why + ".", "%d TAKEN FROM THE DAY'S PAY." % -l.paid, LOST_GLOSS])
		&"void":
			return PackedStringArray(["CONTRACT VOID: %s." % n, l.why + "." if l.why != "" else "", "THE STAKE IS UNTOUCHED."])
	return PackedStringArray()

# ---------------------------------------------------------------------------------------------
# The block every screen reads (net/host.gd, net/protocol.gd "term"): plain values only. Present from the first tick of
# a run with the terminal (so a screen knows it is on), absent with it off.

static func block(st: TerminalState) -> Variant:
	if st == null:
		return null
	var out := {"halted": st.halted, "movedAt": st.moved_at, "net": st.net, "offer": null, "live": null, "last": null}
	if st.offer != null:
		var o := st.offer
		var votes: Array = []
		for id: String in o.votes:
			votes.append([id, int(o.votes[id]), int(o.shares.get(id, 0)), str(o.picks.get(id, ""))])
		votes.sort()
		out["offer"] = {"seq": o.seq, "kind": KINDS.find(o.kind), "pay": o.pay, "depth": o.depth, "pot": o.pot, "clock": o.clock,
			"record": [o.rec_made, o.rec_judged], "opened": o.opened, "readUntil": o.read_until,
			"holdUntil": o.hold_until, "ceilingAt": o.ceiling_at, "state": STATES.find(o.state), "share": o.share,
			"stake": o.stake, "named": o.named, "votes": votes, "stakes": [o.stakes[0], o.stakes[1], o.stakes[2]]}
	for key: String in ["live", "last"]:
		var l: Live = st.live if key == "live" else st.last
		if l != null:
			out[key] = {"seq": l.seq, "kind": KINDS.find(l.kind), "pay": l.pay, "stake": l.stake, "depth": l.depth, "day": l.day,
				"named": l.named, "clock": l.clock, "status": LIVE_STATES.find(l.status), "at": l.at, "started": l.started,
				"why": l.why, "paid": l.paid}
	return out

## An offer from the block (what a screen reads) for its words: offer_lines(offer_of_block(b["offer"])).
static func offer_of_block(b: Dictionary) -> Offer:
	var o := Offer.new()
	o.kind = KINDS[clampi(int(b["kind"]), 0, KINDS.size() - 1)]
	o.pay = int(b["pay"])
	o.depth = int(b["depth"])
	o.pot = int(b["pot"])
	o.clock = int(b["clock"])
	o.rec_made = int(b["record"][0])
	o.rec_judged = int(b["record"][1])
	var sk: Array = b["stakes"]
	o.stakes = [int(sk[0]), int(sk[1]), int(sk[2])] as Array[int]
	return o

static func _q3(x: float) -> float:
	return roundf(x * 1000.0) / 1000.0

static func enc(b: Dictionary) -> Array:
	var a: Array = [1 if b["halted"] else 0, _q3(float(b["movedAt"])), int(b["net"])]
	var o: Variant = b["offer"]
	if o is Dictionary:
		var od: Dictionary = o
		a.append([int(od["seq"]), int(od["kind"]), int(od["pay"]), int(od["depth"]), int(od["pot"]), int(od["clock"]),
			(od["record"] as Array).duplicate(), _q3(float(od["opened"])), _q3(float(od["readUntil"])), _q3(float(od["holdUntil"])),
			_q3(float(od["ceilingAt"])), int(od["state"]), int(od["share"]), int(od["stake"]), str(od["named"]), (od["votes"] as Array).duplicate(true),
			(od["stakes"] as Array).duplicate()])
	else:
		a.append([])
	for key: String in ["live", "last"]:
		var l: Variant = b[key]
		if l is Dictionary:
			var ld: Dictionary = l
			a.append([int(ld["seq"]), int(ld["kind"]), int(ld["pay"]), int(ld["stake"]), int(ld["depth"]), int(ld["day"]), str(ld["named"]),
				int(ld["clock"]), int(ld["status"]), _q3(float(ld["at"])), _q3(float(ld["started"])), str(ld["why"]), int(ld["paid"])])
		else:
			a.append([])
	return a

static func _num(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(float(x))

static func _whole(x: Variant, lo: int, hi: int) -> bool:
	return _num(x) and float(x) == floorf(float(x)) and float(x) >= lo and float(x) <= hi

const BIG := 1000000000

## The block from the wire, checked; null when anything is out of shape (the snapshot is then refused).
static func dec(v: Variant) -> Variant:
	if not v is Array or (v as Array).size() != 6:
		return null
	var a: Array = v
	if not (_whole(a[0], 0, 1) and _num(a[1]) and _whole(a[2], -BIG, BIG) and a[3] is Array and a[4] is Array and a[5] is Array):
		return null
	var out := {"halted": int(a[0]) == 1, "movedAt": float(a[1]), "net": int(a[2]), "offer": null, "live": null, "last": null}
	var o: Array = a[3]
	if not o.is_empty():
		if o.size() != 17:
			return null
		for k: int in [0, 3, 4, 5, 12, 13]:
			if not _whole(o[k], 0, BIG):
				return null
		if not _whole(o[1], 0, KINDS.size() - 1) or not _whole(o[2], PAY_MIN, PAY_MAX) or not _whole(o[11], 0, STATES.size() - 1) or not _whole(o[12], 0, 3):
			return null
		for k: int in [7, 8, 9, 10]:
			if not _num(o[k]):
				return null
		# The record: [made, judged], real counts (0 to judged, judged 0 or more).
		if not o[6] is Array or (o[6] as Array).size() != 2 or not _whole(o[6][1], 0, BIG) or not _whole(o[6][0], 0, int(o[6][1]) if _whole(o[6][1], 0, BIG) else 0):
			return null
		if not o[14] is String or not o[15] is Array or not o[16] is Array or (o[16] as Array).size() != 3:
			return null
		for k: int in 3:
			if not _whole(o[16][k], 0, BIG):
				return null
		var votes: Array = []
		for r: Variant in o[15]:
			if not r is Array or (r as Array).size() != 4 or not r[0] is String or not _whole(r[1], 1, 2) or not _whole(r[2], 0, 3) or not r[3] is String:
				return null
			votes.append([str(r[0]), int(r[1]), int(r[2]), str(r[3])])
		out["offer"] = {"seq": int(o[0]), "kind": int(o[1]), "pay": int(o[2]), "depth": int(o[3]), "pot": int(o[4]), "clock": int(o[5]),
			"record": [int(o[6][0]), int(o[6][1])], "opened": float(o[7]), "readUntil": float(o[8]), "holdUntil": float(o[9]),
			"ceilingAt": float(o[10]), "state": int(o[11]), "share": int(o[12]), "stake": int(o[13]), "named": str(o[14]), "votes": votes,
			"stakes": [int(o[16][0]), int(o[16][1]), int(o[16][2])]}
	for i in 2:
		var l: Array = a[4 + i]
		if l.is_empty():
			continue
		if l.size() != 13:
			return null
		for k: int in [0, 3, 4, 5, 7]:
			if not _whole(l[k], 0, BIG):
				return null
		if not _whole(l[1], 0, KINDS.size() - 1) or not _whole(l[2], PAY_MIN, PAY_MAX) or not _whole(l[8], 0, LIVE_STATES.size() - 1) or not _whole(l[12], -BIG, BIG):
			return null
		if not l[6] is String or not l[11] is String or not _num(l[9]) or not _num(l[10]):
			return null
		out["live" if i == 0 else "last"] = {"seq": int(l[0]), "kind": int(l[1]), "pay": int(l[2]), "stake": int(l[3]), "depth": int(l[4]),
			"day": int(l[5]), "named": str(l[6]), "clock": int(l[7]), "status": int(l[8]), "at": float(l[9]), "started": float(l[10]),
			"why": str(l[11]), "paid": int(l[12])}
	return out
