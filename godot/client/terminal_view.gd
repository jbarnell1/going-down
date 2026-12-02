# The lift's terminal on screen (K2; the rules are K1's, sim/contract.gd; the lead's gambling design, "The lift: the
# terminal"). Only in a run with the terminal: the host then sends its "terminal" block in every snapshot
# (net/host.gd), and with the flag off there is no block, so nothing here draws, plays or answers.
# Nothing is predicted. Every line is drawn from the newest snapshot's blocks against its host time: the offers, the
# answers (the lamps), the halt and its countdown, the floor's line and the settle. This player's own key presses are
# shown as theirs only once the host has them ("SENDING" until then).
#
# While a ride's offer is up, each player's own screen shows the two offers side by side (the owner, 27 Nov, of the
# card as it was: two voices over it and not enough time to read it; "it's not clear"):
#   - THE CARD (D1, sim/deal.gd card_lines: the card exactly as client/deal_view.gd printed it, which no longer draws
#     its own while the terminal is on) on the left; THE CONTRACT (sim/contract.gd offer_lines) on the right.
#   - A strip across the top: the halt ("HELD FOR SELF-ASSESSMENT", Contract.halt_line) and its countdown from the
#     host's clock, then "THE CAR MOVES" and the seconds to the doors.
#   - A strip across the foot: every living player in the car with two lamps, the card's (left) and the contract's
#     (right): green has taken, red has passed, dark has not answered; then WAITING FOR and the names once this
#     player has answered both.
# Answering (the keys never overlap, so a take of one can never answer the other):
#   - THE CARD: Y takes, N passes; a card the crew picks for is taken with the number key of the one picked (1 to 8,
#     the numbers beside the names on the foot strip). All as before (client/deal_view.gd key).
#   - THE CONTRACT: K takes it, J passes it; Z and X pick the smaller or bigger stake (the three the host sends, the
#     smallest until moved); for ONE STAYS, P names who stays (yourself when you take, then the living crew in the car
#     in turn). The answer rides on the deal's own answer (four more values, net/protocol.gd), and may change until the
#     contract is decided. The arrows are not used: they walk (client/main.gd _add_actions). K, J, Z, X and P are no
#     other key in the game.
#   - A player not in the car's crew (down, out, left on a floor, or not aboard) answers nothing: one aboard sees the
#     panel with one line saying why in place of the keys; one not aboard sees no panel.
# THE READING RULE (tests/test_terminal_view.gd proves it over the longest texts at 960x540 and 1280x720):
#   1. Every glyph is drawn at the HUD's own pixel size, px = max(2, floor(window height / 320)): 7 px of font drawn at
#      2 px or more, so a line is never under 14 window pixels tall, the size the HUD's own lines use.
#   2. Every line is wrapped inside its column; none is cut, none runs past the panel.
#   3. The panel never touches any of the HUD's fixed elements (Hud.fixed_rects: the corners, the bank vote's line,
#      the captions, the prompts, the notes) or the inventory row: it sits in the band they leave, and when the full
#      card does not fit there it drops its explanatory lines (layouts ROOMY, COMPACT, TIGHT, the first that fits).
#   4. Every word of the two offers it prints before anyone answers is one of the words the host timed the reading
#      by (Deal.card_lines and Contract.offer_lines): never more to read than the time given.
# On a floor: one line under the deal's marks (client/deal_view.gd floor lines, the left of the screen at 30 % of
# its height): "CONTRACT: SOFT SHOES. HOLDING." / "MADE." / "CONTRACT LOST." (Contract.live_line), never a rule.
# The settle, on the ride after: what the contract made or lost and the credits (Contract.settle_lines), with the coin
# counter's sound (assets/sfx/terminal, made by assets_src/sfx/terminal/terminal.mjs).
# Sounds, all on the Ambience and Effects buses at the mix's level, never through the announcer's one voice queue:
# the chime when an offer opens, the car's hum while it is held, the counter at the settle.
extends Control

const Contract = preload("res://sim/contract.gd")
const Deal = preload("res://sim/deal.gd")
const Settings = preload("res://sim/settings.gd")

const AMBER := Color("#ffd27a")
const PALE := Color("#f4f4ec")
const DIM := Color(0.62, 0.64, 0.6, 0.85)
const RED := Color("#ff7a6a")
const GREEN := Color("#9fe0a0")
const CARD_FACE := Color(0.09, 0.075, 0.05, 0.94)
const TERM_FACE := Color(0.04, 0.07, 0.07, 0.94)
const STRIP := Color(0.03, 0.03, 0.035, 0.94)
const LAMP_OFF := Color(0.22, 0.23, 0.22, 1.0)
const TEAL := Color("#8fc9c0")

## The contract's keys (the card keeps Y, N and 1 to 8: client/deal_view.gd).
## Printed in one form for the card and the contract (K2X): the key, a space, what it does; the pairs apart by a comma
## (the pixel font's wrap draws a run of spaces as one, so spaces alone ran the pairs together).
const KEY_TAKE := KEY_K
const KEY_PASS := KEY_J
const KEY_LESS := KEY_Z
const KEY_MORE := KEY_X
const KEY_STAYS := KEY_P
const KEYS_LINE := "K TAKE, J PASS, Z/X STAKE"
const KEYS_STAYS := "P CHOOSE WHO STAYS"
const KEYS_CARD := "Y TAKE, N PASS"
const KEYS_VOTE := "1-8 TAKE FOR WHO CARRIES IT, N PASS"
## K2X: the contract box's eyebrow and heading (what the box is, and that it is the machine's), and the strip's line
## saying there are two answers and how each is decided (sim/contract.gd: most of the takers' crew; none is a pass).
const EYEBROW := "THE TERMINAL"
const HEADING := "COMPANY CONTRACT"
const TWO_ANSWERS := "TWO ANSWERS: CARD Y/N, CONTRACT K/J. MAJORITY DECIDES. NO ANSWER IS A PASS."
## K2X: the settle's sound and the next offer's chime on their own players; the chime waits this long after a settle.
const CHIME_AFTER := 1.5
## K2X: the lamps' glyphs (7 x 7 font pixels; '#' drawn dark on the lamp): took, passed. Not answered is an empty lamp.
const GLYPH_TICK: Array[String] = [".......", "......#", ".....#.", "#...#..", ".#.#...", "..#....", "......."]
const GLYPH_CROSS: Array[String] = [".......", ".#...#.", "..#.#..", "...#...", "..#.#..", ".#...#.", "......."]
const GLYPH_INK := Color(0.04, 0.05, 0.04, 1.0)
## The layouts, the first that fits wins.
const ROOMY := 0
const COMPACT := 1
const TIGHT := 2
const MODES: Array[String] = ["roomy", "compact", "tight"]

const SFX_DIR := "res://assets/sfx/terminal/"
## Every sound plays at the voice's own level (client/sfx.gd BASE_DB); the hum a little under it as a bed.
const BASE_DB := -5.0
const HUM_DB := -2.0
## POL3: each one-off sound's length (seconds, the files' own: tests/test_terminal_view.gd checks them). While one plays
## the voice starts no new line (`voice`, the announcer: hold_lines), so a chime or the coins are never under the first
## words of the card's reading (the owner, 27 Nov: the lift "has two voices playing over it").
const SOUND_SECS := {"terminal_chime": 1.1, "terminal_coins": 1.7, "terminal_debit": 1.4}
## The announcer (client/main.gd sets it), or null: told to hold its next line while a terminal sound plays.
var voice: Object = null

## The host's terminal block (decoded, net/protocol.gd "term") and the deal's, or null; whether this run has the
## terminal (a terminal block has been seen); who I am; the living players in the car in seat order; every player's
## name in seat order (the host prints ONE STAYS's list from it); names by id; the tuning; the host's time; the floor
## and day shown; whether the run is riding, and riding up.
var term: Variant = null
var deal: Variant = null
var on := false
var my_id := ""
var crew: Array[String] = []
var all_names: Array[String] = []
var names: Dictionary = {}
var tuning: Settings.Values = null
var host_now := 0.0
var depth := -1
var day := -1
var riding := false
var going_up := false
## The HUD's fixed elements this frame (window pixels; client/main.gd: Hud.fixed_rects plus the inventory row).
var avoid: Array[Rect2] = []
## The HUD (client/hud.gd): its fixed elements are read when the panel is drawn, after this frame's lines are set.
var hud_node: Object = null
## A prompt for an action while the panel is up: client/main.gd hands it here (the HUD then draws none) and the strip
## prints it, so the panel and a prompt never sit on each other.
var prompt := ""
## Where the floor line goes (client/main.gd: under the deal's own floor lines).
var floor_line_y := -1.0
## The card's answer as this player pressed it (client/deal_view.gd), for SENDING.
var card_choice := 0
var card_pick := ""
## The deal's view, for the card's decided rows (client/deal_view.gd _answer_rows).
var deal_view: Object = null
## This player as the newest snapshot has them (client/main.gd sets these before update): their status ("ok", "down",
## "out", ...) and whether they are aboard. Only a player aboard sees the panel; only one in `crew` answers.
var me_status := "ok"
var me_aboard := true

## This player's answer to the contract `_cseq`: TAKE or PASS (0 none), the share (1 to 3) and who stays.
var _cseq := 0
var _cchoice := 0
var _cshare := 1
var _cpick := ""
## The settle shown on this ride (its seq, 0 none), and the last one already shown on an earlier ride.
var _settle_seq := 0
var _settle_done := 0
var _was_riding := false
var _chimed := 0
## Whether TIGHT draws its titles at the title size on their own rows (layout's first TIGHT try).
var _titles := false
## Whether the strip prints the settle's short form (layout's last try).
var _short_settle := false
## What the last layout chose (tests, the state command).
var last_layout: Dictionary = {}
## Sounds: the hum, the settle (coins or debit) and the chime, each on its own player.
var _hum: AudioStreamPlayer = null
var _fx: AudioStreamPlayer = null
var _chime_fx: AudioStreamPlayer = null
## The chime waiting for the settle to be heard (seconds left, -1 none); seconds since the settle's sound; this view's
## own clock (seconds of _process).
var _chime_wait := -1.0
var _settle_age := 1e9
var _clock := 0.0
## What was played (tests, the state command): names in order; and [name, player, clock] per sound started.
var played: Array[String] = []
var sound_log: Array = []
## Every lamp drawn this frame: [rect, "tick" | "cross" | "empty"] (tests).
var glyphs: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _process(d: float) -> void:
	tick_sounds(d)
	if not is_inside_tree():
		return
	var want := get_parent_area_size() if get_parent() is Control else get_viewport_rect().size
	if size != want:
		position = Vector2.ZERO
		size = want

## Advances the sounds' own clock by `d` seconds: a chime held back for a settle starts once its wait is over.
func tick_sounds(d: float) -> void:
	_clock += d
	_settle_age += d
	if _chime_wait >= 0.0:
		_chime_wait -= d
		if _chime_wait <= 0.0:
			_chime_wait = -1.0
			_sound("terminal_chime", true)

# ---------------------------------------------------------------------------------------------
# The blocks as the rules' own objects (for their words).

## The wire's offer as a Contract.Offer for its words (the rules' own: Contract.offer_of_block).
static func offer_of(o: Dictionary) -> Contract.Offer:
	return Contract.offer_of_block(o)

## The three stakes the host sends (credits, share 1 to 3), already scaled to the day's cap by the rules (K1F: three
## different whole numbers, exactly what a win pays). Never computed here.
static func stakes_of(o: Dictionary) -> Array[int]:
	var sk: Array = o["stakes"]
	return [int(sk[0]), int(sk[1]), int(sk[2])] as Array[int]

## The wire's live (or last) contract as a Contract.Live.
static func live_of(l: Dictionary) -> Contract.Live:
	var x := Contract.Live.new()
	x.seq = int(l["seq"])
	x.kind = Contract.KINDS[clampi(int(l["kind"]), 0, Contract.KINDS.size() - 1)]
	x.pay = int(l["pay"])
	x.stake = int(l["stake"])
	x.depth = int(l["depth"])
	x.day = int(l["day"])
	x.named = str(l["named"])
	x.clock = int(l["clock"])
	x.status = Contract.LIVE_STATES[clampi(int(l["status"]), 0, Contract.LIVE_STATES.size() - 1)]
	x.at = float(l["at"])
	x.started = float(l["started"])
	x.why = str(l["why"])
	x.paid = int(l["paid"])
	x.settled = true
	return x

# ---------------------------------------------------------------------------------------------
# This frame.

func update(term_b: Variant, deal_b: Variant, me: String, crew_ids: Array[String], seat_names: Array[String], crew_names: Dictionary,
		tn: Settings.Values, now: float, d: int, dd: int, is_riding: bool, up: bool) -> void:
	term = term_b
	deal = deal_b
	if term_b is Dictionary:
		on = true
	my_id = me
	crew = crew_ids
	all_names = seat_names
	names = crew_names
	tuning = tn
	host_now = now
	depth = d
	day = dd
	riding = is_riding
	going_up = up
	var o: Variant = contract_offer()
	if o is Dictionary and int(o["seq"]) != _cseq:
		_cseq = int(o["seq"])
		_cchoice = 0
		_cshare = 1
		_cpick = ""
	# The settle: shown on the first ride after it, once.
	var last: Variant = term["last"] if term is Dictionary else null
	if riding and last is Dictionary and int(last["seq"]) > _settle_done and _settle_seq == 0:
		_settle_seq = int(last["seq"])
		_sound("terminal_coins" if int(last["status"]) == Contract.LIVE_STATES.find(&"made") else ("terminal_debit" if int(last["status"]) == Contract.LIVE_STATES.find(&"lost") else ""))
	if _was_riding and not riding and _settle_seq != 0:
		_settle_done = maxi(_settle_done, _settle_seq)
		_settle_seq = 0
	_was_riding = riding
	if o is Dictionary and int(o["seq"]) != _chimed:
		_chimed = int(o["seq"])
		# The settle is heard first: a chime in the same moment waits CHIME_AFTER after it.
		if _settle_age < CHIME_AFTER:
			_chime_wait = CHIME_AFTER - _settle_age
		else:
			_sound("terminal_chime", true)
	_hum_on(halted())
	queue_redraw()

## The ride's contract offer, or null (none, the flag off, or not riding down).
func contract_offer() -> Variant:
	if riding and not going_up and term is Dictionary and (term as Dictionary).get("offer") is Dictionary:
		return term["offer"]
	return null

## The ride's card, or null.
func card_offer() -> Variant:
	if riding and deal is Dictionary and bool(deal["live"]) and (deal as Dictionary).get("offer") is Dictionary:
		return deal["offer"]
	return null

## Whether the host holds the car between floors now.
func halted() -> bool:
	return riding and term is Dictionary and bool(term["halted"]) and contract_offer() != null

## The settle to show now (a last contract settled since the last ride), or null.
func settle() -> Variant:
	if riding and _settle_seq != 0 and term is Dictionary and term["last"] is Dictionary and int(term["last"]["seq"]) == _settle_seq:
		return term["last"]
	return null

## Whether the panel is up: only on a ride with a contract (or its settle) and only for a player aboard. With nothing
## offered the ride is the card's alone, drawn by client/deal_view.gd exactly as with the terminal off.
func panel_up() -> bool:
	return on and riding and me_aboard and (contract_offer() != null or settle() != null)

## Whether this player answers the contract (a living player in the car, as the host counts them).
func answering() -> bool:
	return me_aboard and crew.has(my_id)

## Why this player does not answer, one line for the panel in place of the keys ("" when they do).
func not_answering_line() -> String:
	if answering():
		return ""
	if me_status == "down":
		return "YOU ARE DOWN: THE CREW ANSWERS. YOUR LAMPS STAY DARK."
	return "YOU ARE NOT IN THE CREW FOR THIS RIDE: THE CREW ANSWERS."

## Whether the terminal has had anything to show this run (an offer, a contract in force or settled): the kiosk is put
## in the car only then, so a run whose terminal offers nothing looks exactly like one without it.
func ever_offered() -> bool:
	return term is Dictionary and ((term as Dictionary).get("offer") is Dictionary or (term as Dictionary).get("live") is Dictionary \
		or (term as Dictionary).get("last") is Dictionary)

## The name the settle prints in place of THEY (the one named, ONE STAYS), or "".
func settle_who(s: Dictionary) -> String:
	var n := str(s.get("named", ""))
	return _name(n) if n != "" else ""

## POL1: ONE STAYS's own line under the stakes, read in order: the key, what it does, who is chosen now ("YOU" for
## yourself). It was "P NAME WHO STAYS: YOU", which a first-time reader took for nonsense. `short` drops "IN THE LIFT"
## for a column too narrow for the whole on one line (shown_text).
static func stays_line(who: String, short := false) -> String:
	return "%s%s. CHOSEN NOW: %s" % [KEYS_STAYS, "" if short else " IN THE LIFT", who]

func _name(id: String) -> String:
	return str(names.get(id, id)).to_upper()

# ---------------------------------------------------------------------------------------------
# Keys and the answer.

## A key press: true when the terminal used it. K / J / Z / X (and P for ONE STAYS) while the contract is open and this
## player answers it; nothing else, and nothing at all otherwise.
func key(k: InputEventKey) -> bool:
	var o: Variant = contract_offer()
	if o == null or int(o["state"]) != 0 or not answering():
		return false
	var stays := Contract.KINDS[int(o["kind"])] == &"stays"
	match k.physical_keycode:
		KEY_TAKE:
			_cchoice = Contract.TAKE
			if stays and _cpick == "":
				_cpick = my_id   # the one named must be a taker: yourself, until you name another
			return true
		KEY_PASS:
			_cchoice = Contract.PASS
			return true
		KEY_LESS:
			_cshare = maxi(1, _cshare - 1)
			return true
		KEY_MORE:
			_cshare = mini(3, _cshare + 1)
			return true
		KEY_STAYS:
			if not stays or crew.is_empty():
				return false
			if _cpick == "" or not crew.has(_cpick):
				_cpick = my_id
			else:
				_cpick = crew[posmod(crew.find(_cpick) + 1, crew.size())]
			return true
	return false

## The contract's four values for the deal's answer, [contract seq, choice, share, named], or [] when there is no open
## contract (client/main.gd appends them to client/deal_view.gd answer()).
func contract_answer() -> Array:
	var o: Variant = contract_offer()
	if o == null or int(o["state"]) != 0 or int(o["seq"]) != _cseq or not answering():
		return []
	return [_cseq, _cchoice, _cshare if _cchoice == Contract.TAKE else 0, _cpick if _cchoice == Contract.TAKE else ""]

## The host's record of `id`'s answer to the contract: [choice, share, pick] ([0, 0, ""] none).
static func contract_vote(o: Dictionary, id: String) -> Array:
	for v: Array in o["votes"]:
		if str(v[0]) == id:
			return [int(v[1]), int(v[2]), str(v[3])]
	return [0, 0, ""]

## The host's record of `id`'s answer to the card (Deal TAKE / PASS, 0 none).
static func card_vote(o: Variant, id: String) -> int:
	if not o is Dictionary:
		return 0
	for v: Array in o["votes"]:
		if str(v[0]) == id:
			return int(v[1])
	return 0

## Each living player in the car: [id, name, card answer, contract answer] as the host has them (0 none, 1 take,
## 2 pass), in seat order. The lamps.
func lamps() -> Array:
	var out: Array = []
	var c: Variant = card_offer()
	var o: Variant = contract_offer()
	for id in crew:
		out.append([id, _name(id), card_vote(c, id), int(contract_vote(o, id)[0]) if o is Dictionary else 0])
	return out

## Who has not answered an open offer yet (names), as the host has it.
func waiting_for() -> Array[String]:
	var out: Array[String] = []
	var c: Variant = card_offer()
	var o: Variant = contract_offer()
	var card_open := c is Dictionary and int(c["state"]) == 0
	var term_open := o is Dictionary and int(o["state"]) == 0
	for l: Array in lamps():
		if (card_open and int(l[2]) == 0) or (term_open and int(l[3]) == 0):
			out.append(str(l[1]))
	return out

# ---------------------------------------------------------------------------------------------
# The words.

## The card's printed lines (sim/deal.gd card_lines, the words the host times the reading by).
func card_printed(o: Dictionary) -> PackedStringArray:
	var carrier := str(o["carrier"])
	var seat: Array[String] = []
	for i in mini(8, crew.size()):
		seat.append(_name(crew[i]))
	return Deal.card_lines(tuning, Deal.CARDS[int(o["card"])], int(o["n"]), seat, _name(carrier) if carrier != "" else "")

## The contract's printed lines (sim/contract.gd offer_lines, the words the host times the reading by): the name, what
## must be done, the pay, the company's record of it (worded by the rules), the stakes.
func contract_printed(o: Dictionary) -> PackedStringArray:
	return Contract.offer_lines(offer_of(o))

## One row: text, colour, scale, the space after it (px units), and whether its words are the offer's own (checked
## by the reading rule) or the panel's (keys, answers, lamps, the countdown).
static func _row(t: String, c: Color, s := 1.0, after := 0.0, printed := true) -> Dictionary:
	return {"t": t, "c": c, "s": s, "after": after, "printed": printed}

## The card's column in `mode`.
func card_rows(mode: int) -> Array:
	var o: Variant = card_offer()
	if o == null:
		return []
	var p := card_printed(o)
	var card: StringName = Deal.CARDS[int(o["card"])]
	var c: Dictionary = Deal.CARD[card]
	var st := int(o["state"])
	var rows: Array = []
	# The card's own title (p[0], THE ELEVATOR DEAL) only when there is room to spare: its amber frame beside the
	# contract's teal one already says which is which, and every word left out is reading time given back.
	if mode == TIGHT and _titles:
		rows.append(_row(p[1], AMBER, 2.0, 1.0))   # the same words as TIGHT, the title at the title size
	elif mode == TIGHT:
		rows.append(_row(p[1], AMBER, 1.0, 1.0))
	else:
		if mode == ROOMY:
			rows.append(_row(p[0], DIM))
		rows.append(_row(p[1], AMBER, 2.0, 2.0))
	if st == 0:
		if mode == ROOMY:
			rows.append(_row(p[2], PALE, 1.0, 2.0))
		rows.append(_row(p[3], GREEN))
		rows.append(_row(p[4], RED, 1.0, 1.0))
		rows.append(_row(p[5], PALE, 1.0, 1.0))
		if mode == ROOMY:
			rows.append(_row(p[6], DIM))
		rows.append(_row(p[7], PALE, 1.0, 2.0))
		var vote_card: bool = c["who"] == Deal.WHO_VOTE
		var mine := card_vote(o, my_id)
		if not answering():
			rows.append(_row(not_answering_line(), DIM, 1.0, 0.0, false))
		elif mode != TIGHT or (mine == 0 and (vote_card or not keys_in_strip())):
			# One prompt form for the card and the contract (K2X): the keys line, never the card's own wording of them.
			# TIGHT leaves Y and N to the strip's two-answers line while it is up (a card the crew picks for keeps its own).
			rows.append(_row(KEYS_VOTE if vote_card else KEYS_CARD, AMBER, 1.0, 0.0, false))
		var cm := _card_mine(o, mine) if answering() else ""
		if cm != "":
			rows.append(_row(cm, AMBER if mine == 0 else PALE, 1.0, 0.0, false))
		if mode == ROOMY:
			rows.append(_row(p[9], DIM, 1.0, 0.0))
		return rows
	# Decided: the deal's own rows (client/deal_view.gd), without its arrival line (the strip has it).
	if deal_view != null and deal_view.has_method(&"_answer_rows"):
		var carrier := str(o["carrier"])
		var arows: Array = deal_view.call(&"_answer_rows", o, p, st, c, carrier, _name(carrier) if carrier != "" else "", false)
		for r: Array in arows:
			if str(r[0]).begins_with("THE CAR ARRIVES"):
				continue
			rows.append(_row(str(r[0]), r[1], 1.0, minf(float(r[3]), 2.0), false))
	return rows

func _card_mine(o: Dictionary, mine: int) -> String:
	var sending := card_choice != 0 and card_choice != mine
	if mine == Deal.TAKE:
		var pick := ""
		for v: Array in o["votes"]:
			if str(v[0]) == my_id:
				pick = str(v[2])
		return "YOU: TAKE" + ((", " + _name(pick) + " CARRIES IT") if pick != "" else "") + (" (SENDING)" if sending else "")
	if mine == Deal.PASS:
		return "YOU: PASS" + (" (SENDING)" if sending else "")
	return "YOU: SENDING" if sending else ""

## The contract's column in `mode`.
func contract_rows(mode: int) -> Array:
	var o: Variant = contract_offer()
	if o == null:
		return []
	var p := contract_printed(o)
	var kind: StringName = Contract.KINDS[int(o["kind"])]
	var st := int(o["state"])
	var rows: Array = []
	# The offer's own lines, in the rules' order: p[0] the name, p[1] what must be done, p[2] the pay, p[3] the
	# company's record of it ("COMPANY RECORD: MADE n OF m." or "NO RECORD YET."), p[4] the stakes (drawn as three boxes: the word STAKE and the three numbers).
	# K2X: what the box is, at every size: the machine's eyebrow and the heading (the panel's words, not the offer's).
	# TIGHT puts them before the name and what must be done on its one row (a row of the panel's own words).
	if mode == ROOMY:
		rows.append(_row(EYEBROW, DIM, 1.0, 0.0, false))
		rows.append(_row(HEADING, TEAL, 1.0, 1.0, false))
	elif mode == COMPACT:
		rows.append(_row("%s: %s" % [EYEBROW, HEADING], TEAL, 1.0, 0.0, false))
	if mode == TIGHT and _titles:
		# The same words as TIGHT's one row, laid out: the eyebrow small, the name at the title size, what must be done.
		rows.append(_row("%s: %s" % [EYEBROW, HEADING], TEAL, 1.0, 0.0, false))
		rows.append(_row(p[0], AMBER, 2.0, 0.0))
		rows.append(_row(p[1], PALE, 1.0, 1.0))
	elif mode == TIGHT:
		rows.append(_row("%s: %s. %s: %s" % [EYEBROW, HEADING, p[0], p[1]], AMBER, 1.0, 1.0, false))
	else:
		rows.append(_row(p[0], AMBER, 2.0, 1.0))
		rows.append(_row(p[1], PALE, 1.0, 2.0))
	if st == 0:
		rows.append(_row(p[2], GREEN, 1.0, 0.0 if mode == TIGHT else 1.0))
		rows.append(_row(p[3], PALE, 1.0, 1.0))
		rows.append({"stakes": true, "vals": stakes_of(o), "sel": _cshare, "after": 0.0, "printed": true})
		# K2X: what the stake now picked costs and wins, in credits, from the rules' own sum (Contract.paid_for).
		# TIGHT keeps the short form in hand for a column too narrow for the whole row on one line (shown_text).
		var cost := _row(cost_line(o, _cshare), PALE, 1.0, 1.0, false)
		if mode == TIGHT:
			cost["alt"] = cost_line(o, _cshare, true)
		rows.append(cost)
		var mine := contract_vote(o, my_id)
		if not answering():
			rows.append(_row(not_answering_line(), DIM, 1.0, 0.0, false))
			return rows
		# TIGHT leaves K and J to the strip's two-answers line, and Z and X are drawn either side of the stakes.
		if mode != TIGHT or (int(mine[0]) == 0 and not keys_in_strip()):
			rows.append(_row(KEYS_LINE, AMBER, 1.0, 0.0, false))
		if kind == &"stays":
			var who := _name(_cpick) if _cpick != "" and _cpick != my_id else "YOU"
			var sr := _row(stays_line(who), PALE, 1.0, 0.0, false)
			sr["alt"] = stays_line(who, true)
			rows.append(sr)
		var tm := _contract_mine(o, mine)
		if tm != "":
			rows.append(_row(tm, AMBER if int(mine[0]) == 0 else PALE, 1.0, 0.0, false))
		return rows
	if st == 1:
		rows.append(_row("TAKEN: %d STAKED." % int(o["stake"]), GREEN, 1.0, 1.0, false))
		rows.append(_row(Contract.what_line(kind, int(o["clock"]), _name(str(o["named"])) if str(o["named"]) != "" else ""), PALE, 1.0, 1.0, false))
		rows.append(_row(p[2], PALE, 1.0, 0.0, false))
	else:
		rows.append(_row("PASSED. NOTHING IS STAKED.", PALE, 1.0, 0.0, false))
	return rows

## Whether the strip prints the two answers' keys (TWO_ANSWERS): while the contract is open.
func keys_in_strip() -> bool:
	var o: Variant = contract_offer()
	return o is Dictionary and int(o["state"]) == 0

## The cost row for share `share` (1 to 3) of offer block `o`: "STAKE 20 FROM THE DAY'S PAY. MADE: +20. LOST: -20.",
## both numbers the rules' (Contract.paid_for, what leave() then pays).
## `short` (TIGHT, under the boxed stake): "DAY'S PAY: MADE +20, LOST -20." on one row of the narrow column.
static func cost_line(o: Dictionary, share: int, short := false) -> String:
	var stake: int = stakes_of(o)[clampi(share, 1, 3) - 1]
	var pay := int(o["pay"])
	var made := Contract.paid_for(&"made", stake, pay)
	var lost := Contract.paid_for(&"lost", stake, pay)
	if short:
		return "DAY'S PAY: MADE %+d, LOST %d." % [made, lost]
	return "STAKE %d FROM THE DAY'S PAY. MADE: %+d. LOST: %d." % [stake, made, lost]

## K2X: the crew's answers so far, while the contract is open and someone has taken it: the stake the takers lead with
## (Contract.share_of, the rules' own count) and, for ONE STAYS, the one most named when one leads alone (a tie goes to
## the first taker, which the block does not say, so it is not printed). "" when nobody has taken it yet.
func crew_line() -> String:
	var o: Variant = contract_offer()
	if not o is Dictionary or int(o["state"]) != 0:
		return ""
	var x := Contract.Offer.new()
	var counts := {}
	for v: Array in o["votes"]:
		if int(v[1]) == Contract.TAKE:
			x.votes[str(v[0])] = Contract.TAKE
			x.shares[str(v[0])] = int(v[2])
			if str(v[3]) != "":
				counts[str(v[3])] = int(counts.get(str(v[3]), 0)) + 1
	if x.votes.is_empty():
		return ""
	var out := "CREW SO FAR: STAKE %d" % stakes_of(o)[Contract.share_of(x) - 1]
	if Contract.KINDS[int(o["kind"])] == &"stays":
		var best := ""
		var best_n := 0
		var tie := false
		for id: String in counts:
			if int(counts[id]) > best_n:
				best = id
				best_n = int(counts[id])
				tie = false
			elif int(counts[id]) == best_n:
				tie = true
		if best != "" and not tie:
			out += ", YOU STAY" if best == my_id else ", %s STAYS" % _name(best)
	return out + "."

func _contract_mine(o: Dictionary, mine: Array) -> String:
	var choice := int(mine[0])
	var sending := _cchoice != 0 and (_cchoice != choice or (_cchoice == Contract.TAKE and int(mine[1]) != _cshare) or (_cchoice == Contract.TAKE and _cpick != str(mine[2])))
	var tail := " (SENDING)" if sending else ""
	if choice == Contract.TAKE:
		var sh := clampi(int(mine[1]), 1, 3)
		return "YOU: TAKE, STAKE %d%s" % [stakes_of(o)[sh - 1], tail]
	if choice == Contract.PASS:
		return "YOU: PASS" + tail
	return "YOU: SENDING" if sending else ""

## The strip across the foot: the settle, the halt and its countdown (or the car moving), the lamps, who the crew is
## waiting for, and a prompt for an action while the panel is up (client/main.gd hands it here so nothing covers it).
func strip_rows(mode: int) -> Array:
	var o: Variant = contract_offer()
	var c: Variant = card_offer()
	var rows: Array = []
	var s: Variant = settle()
	if s is Dictionary:
		var parts: Array[String] = []
		var sl := Contract.settle_lines(live_of(s), settle_who(s))
		for i in sl.size():
			# The short form: what was settled and its true number (the first line and the credits line).
			if sl[i] != "" and (not _short_settle or i == 0 or sl[i].contains("THE DAY'S PAY") or sl[i].contains("UNTOUCHED")):
				parts.append(sl[i])
		var made := int(s["status"]) == Contract.LIVE_STATES.find(&"made")
		var lost := int(s["status"]) == Contract.LIVE_STATES.find(&"lost")
		rows.append(_row(" ".join(parts), GREEN if made else (RED if lost else PALE), 1.0, 1.0, false))
	if o is Dictionary and bool(term["halted"]):
		var left := maxi(0, ceili(minf(float(o["holdUntil"]), float(o["ceilingAt"])) - host_now))
		rows.append({"lamp": true, "t": Contract.halt_line(), "right": "MOVES IN %d S" % left, "c": AMBER})
	elif riding:
		var at := -1.0
		if c is Dictionary:
			at = float(c["closes"])
		elif term is Dictionary and float(term["movedAt"]) >= 0.0:
			at = float(term["movedAt"]) + Contract.settle_time(tuning)
		var right := ("ARRIVES IN %d S" % maxi(0, ceili(at - host_now))) if at >= 0.0 else ""
		rows.append({"lamp": false, "t": "THE CAR MOVES" if o is Dictionary else "", "right": right, "c": PALE})
	if o == null and c == null:
		return rows
	# K2X: at every size while the contract is open, that there are two answers, their keys and how each is decided (the
	# lamps beside each name are the two answers in that order, a tick took and a cross passed); then the crew's lead.
	if keys_in_strip():
		rows.append(_row(TWO_ANSWERS, PALE, 1.0, 0.0, false))
		var cl := crew_line()
		if cl != "":
			rows.append(_row(cl, AMBER, 1.0, 0.0, false))
	# The numbers beside the names are the card's keys on a card the crew picks for (1 to 8); otherwise names alone.
	var numbered: bool = c is Dictionary and int(c["state"]) == 0 and Deal.CARD[Deal.CARDS[int(c["card"])]]["who"] == Deal.WHO_VOTE
	rows.append({"lamps": lamps(), "numbered": numbered})
	var w := waiting_for()
	var mine_done := true
	if c is Dictionary and int(c["state"]) == 0 and card_vote(c, my_id) == 0:
		mine_done = false
	if o is Dictionary and int(o["state"]) == 0 and int(contract_vote(o, my_id)[0]) == 0:
		mine_done = false
	if not w.is_empty() and mine_done:
		rows.append(_row("WAITING FOR: " + ", ".join(w), AMBER, 1.0, 0.0, false))
	if prompt != "":
		rows.append(_row(prompt, PALE, 1.0, 0.0, false))
	return rows

# ---------------------------------------------------------------------------------------------
# The layout (pure: tests call it).

## The HUD's fixed elements and the inventory's row along the foot (client/inventory_view.gd: 18 px squares 3 px up).
static func hud_rects(fixed: Array, sz: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Rect2 in fixed:
		out.append(r)
	var px := px_for(sz)
	out.append(Rect2(0.0, sz.y - 23.0 * px, sz.x, 23.0 * px))
	return out

## The HUD's pixel size at a window of `sz`.
static func px_for(sz: Vector2) -> float:
	return maxf(2.0, floorf(sz.y / 320.0))

## Characters a row at scale `s` in `width` window pixels.
static func chars_for(width: float, px: float, s: float) -> int:
	return maxi(8, int(width / (6.0 * px * s)))

## The line pitch (font pixels, the glyph is 7) and the boxes' padding per layout.
const PITCH: Array[float] = [9.0, 9.0, 8.0]
const PAD: Array[float] = [5.0, 4.0, 2.0]

## A row's height (window pixels) in a column `width` wide at line pitch `lh`.
static func row_h(r: Dictionary, width: float, px: float, lh := 9.0) -> float:
	# TIGHT (the smaller pitch) drops the space between rows.
	var after := float(r.get("after", 0.0)) * px if lh >= 9.0 else 0.0
	if r.has("stakes"):
		return (lh + 5.0) * px + after
	if r.has("lamps"):
		return lamp_rows(r["lamps"], width, px, bool(r.get("numbered", true))).size() * lamp_pitch(lh) * px
	if r.has("lamp"):
		return lamp_pitch(lh) * px
	var s := float(r["s"])
	var n := PixelFont.wrap(shown_text(r, width, px), chars_for(width, px, s)).size()
	return maxf((lh + 1.0) * px, n * lh * px * s + px) + after

## The most of a name a lamp prints (names may be 16 long: client/start_screen.gd MAX_NAME).
const LAMP_NAME := 12

## The lamps' entries laid out in rows: [[entry text, card answer, contract answer, x offset], ...] per row.
static func lamp_rows(entries: Array, width: float, px: float, numbered := true) -> Array:
	var rows: Array = []
	var row: Array = []
	var x := 0.0
	for i in entries.size():
		var e: Array = entries[i]
		var label := ("%d %s" % [i + 1, str(e[1]).substr(0, LAMP_NAME)]) if numbered else str(e[1]).substr(0, LAMP_NAME)
		var w := (PixelFont.width(label) + 22.0) * px
		if not row.is_empty() and x + w > width:
			rows.append(row)
			row = []
			x = 0.0
		row.append([label, int(e[2]), int(e[3]), x])
		x += w + 6.0 * px
	if not row.is_empty():
		rows.append(row)
	return rows

## A row's text as drawn in a column `width` wide: its short form ("alt") when the whole would not fit one line.
static func shown_text(r: Dictionary, width: float, px: float) -> String:
	var t := str(r["t"])
	if r.has("alt") and PixelFont.wrap(t, chars_for(width, px, float(r["s"]))).size() > 1:
		return str(r["alt"])
	return t

## The pitch of a lamp row (font pixels): a line and two, one in TIGHT (K2X: room for the two-answers line).
static func lamp_pitch(lh: float) -> float:
	return lh + (2.0 if lh >= 9.0 else 1.0)

static func rows_h(rows: Array, width: float, px: float, lh := 9.0) -> float:
	var h := 0.0
	for r: Dictionary in rows:
		h += row_h(r, width, px, lh)
	return h

## The band the HUD leaves free (window pixels) at `sz` with its fixed elements `rects`.
static func free_band(sz: Vector2, rects: Array[Rect2]) -> Rect2:
	var px := px_for(sz)
	var top := 0.0
	var bottom := sz.y
	for r in rects:
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if r.get_center().y < sz.y * 0.45:
			top = maxf(top, r.end.y)
		else:
			bottom = minf(bottom, r.position.y)
	top = ceilf(top + 3.0 * px)
	bottom = floorf(bottom - 3.0 * px)
	var mx := maxf(6.0 * px, floorf(sz.x * 0.015))
	return Rect2(mx, top, sz.x - 2.0 * mx, maxf(0.0, bottom - top))

## The panel at window `sz` with the HUD's `rects`: {"mode", "fits", "px", "band", "panel", "card", "contract", "foot"
## (rects), "rows": {part: rows}, "pad", "lh"}. The two offers side by side at the band's top, the strip under them.
## The first layout whose height fits the band, else TIGHT with fits false (its rows past the band are not drawn).
func layout(sz: Vector2, rects: Array[Rect2]) -> Dictionary:
	var px := px_for(sz)
	var band := free_band(sz, rects)
	var out := {}
	# K2X: the last try is TIGHT with the settle's short form (a settle and a new offer on one ride at the smallest
	# window with everything else up: the settle's name and the company's word wait for the kiosk's glass).
	# K2X follow-up: TIGHT's words with the titles at the title size first (the lead: a title's size is not words).
	for variant: Array in [[ROOMY, false, false], [COMPACT, false, false], [TIGHT, false, true], [TIGHT, false, false], [TIGHT, true, false]]:
		var mode: int = variant[0]
		_short_settle = variant[1]
		_titles = variant[2]
		if _short_settle and settle() == null:
			break
		var gap := (2.0 if mode == TIGHT else 3.0) * px
		var lh: float = PITCH[mode]
		var pad: float = PAD[mode] * px
		var cr := card_rows(mode)
		var tr := contract_rows(mode)
		var fr := strip_rows(mode)
		# The contract (usually the taller) gets a little more of the width.
		var both := not cr.is_empty() and not tr.is_empty()
		var card_w := floorf((band.size.x - gap) * 0.47) if both else band.size.x
		var term_w := (band.size.x - gap - card_w) if both else band.size.x
		var cols_h := 0.0
		if not cr.is_empty():
			cols_h = maxf(cols_h, rows_h(cr, card_w - 2.0 * pad, px, lh) + 2.0 * pad)
		if not tr.is_empty():
			cols_h = maxf(cols_h, rows_h(tr, term_w - 2.0 * pad, px, lh) + 2.0 * pad)
		var foot_h := (rows_h(fr, band.size.x - 2.0 * pad, px, lh) + 2.0 * pad) if not fr.is_empty() else 0.0
		var total := cols_h + (gap if cols_h > 0.0 and foot_h > 0.0 else 0.0) + foot_h
		var y := band.position.y
		var card_r := Rect2(band.position.x, y, card_w, cols_h) if not cr.is_empty() else Rect2()
		var term_r := Rect2(band.position.x + (card_w + gap if both else 0.0), y, term_w, cols_h) if not tr.is_empty() else Rect2()
		var foot_r := Rect2(band.position.x, y + cols_h + (gap if cols_h > 0.0 else 0.0), band.size.x, foot_h) if foot_h > 0.0 else Rect2()
		out = {"mode": mode, "fits": total <= band.size.y + 0.5 and (mode == TIGHT or reads_in_time(cr + tr + fr)), "px": px, "band": band, "lh": lh, "pad": pad, "need": total,
			"heights": [cols_h, foot_h, rows_h(cr, card_w - 2.0 * pad, px, lh), rows_h(tr, term_w - 2.0 * pad, px, lh)],
			"panel": Rect2(band.position, Vector2(band.size.x, total)), "head": Rect2(), "card": card_r, "contract": term_r, "foot": foot_r,
			"rows": {"head": [], "card": cr, "contract": tr, "foot": fr}, "short_settle": _short_settle, "titles": _titles}
		if bool(out["fits"]):
			break
	_short_settle = false
	_titles = false
	if not bool(out["fits"]):
		# Nothing fits (a caption of four rows or more at the smallest window): every box stops at the band's foot and
		# its rows past it are not drawn (_draw_rows), so the panel still covers nothing of the HUD.
		var foot_y := band.end.y
		for part: String in ["panel", "card", "contract", "foot"]:
			var r: Rect2 = out[part]
			if r.size.y > 0.0:
				r.size.y = maxf(0.0, minf(r.end.y, foot_y) - r.position.y)
				out[part] = r
	return out

## K2X: the words of `rows` as drawn (every run between spaces, keys and numbers included; the names by the lamps are
## known at a glance and not counted, as the tests count them).
static func words_in(rows: Array) -> int:
	var n := 0
	for r: Dictionary in rows:
		if r.has("stakes"):
			n += 2 + (r["vals"] as Array).size()   # STAKE, Z, the three, X
		elif r.has("lamp"):
			n += str(r["t"]).split(" ", false).size() + str(r["right"]).split(" ", false).size()
		elif r.has("t"):
			n += str(r["t"]).split(" ", false).size()
	return n

## K2X: whether rows `rows` read in the time the host gives the open contract (READ_LEAD to notice, every word at
## deal.read_wps, a second to press): a layout with more to read than that gives way to a tighter one, which drops its
## explanatory lines. True when nothing is open.
func reads_in_time(rows: Array) -> bool:
	var o: Variant = contract_offer()
	if not o is Dictionary or int(o["state"]) != 0:
		return true
	var given := float(o["holdUntil"]) - float(o["opened"])
	return Deal.READ_LEAD + float(words_in(rows)) / Deal.read_wps(tuning) + PRESS_S <= given + 1e-6

## A second to press a key after the last word is read.
const PRESS_S := 1.0

## Every word the panel prints of the two offers (the rows marked printed), for the reading rule.
func printed_words(lay: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for part: String in ["card", "contract"]:
		for r: Dictionary in lay["rows"][part]:
			if r.has("stakes"):
				out.append(STAKE_WORD)
				for v: int in r["vals"]:
					out.append(str(v))
			elif bool(r.get("printed", false)) and r.has("t"):
				out.append_array(str(r["t"]).split(" ", false))
	return out

## Every line as drawn: [text, rect (window pixels)] (tests: the lines are inside their boxes and inside the panel).
var drawn: Array = []

# ---------------------------------------------------------------------------------------------
# Drawing.

## Draws nothing, only records (tests: what would be drawn, without a screen).
var _dry := false
## Every box drawn: [rect, filled].
var boxes: Array = []

func _text(t: String, pos: Vector2, px: float, col: Color) -> void:
	drawn.append([t, Rect2(pos, Vector2(PixelFont.width(t) * px, 7.0 * px))])
	if not _dry:
		PixelFont.draw_shadowed(self, t, pos, px, col)

func _rect(r: Rect2, col: Color, filled := true, width := -1.0) -> void:
	boxes.append([r, filled])
	if not _dry:
		draw_rect(r, col, filled, width)

## The frame as it would be drawn, recorded in `drawn` and `boxes` (tests).
func dry_draw() -> void:
	_dry = true
	_draw()
	_dry = false

func _draw() -> void:
	drawn.clear()
	boxes.clear()
	glyphs.clear()
	if not on:
		return
	if hud_node != null and hud_node.has_method(&"fixed_rects"):
		avoid = hud_rects(hud_node.call(&"fixed_rects"), size)
	if panel_up():
		var lay := layout(size, avoid)
		last_layout = {"mode": MODES[int(lay["mode"])], "fits": lay["fits"], "panel": lay["panel"], "px": lay["px"], "short_settle": lay["short_settle"], "titles": lay["titles"]}
		_draw_panel(lay)
	else:
		last_layout = {}
	_draw_floor_line()

func _draw_panel(lay: Dictionary) -> void:
	var px := float(lay["px"])
	var pad := float(lay["pad"])
	var rows: Dictionary = lay["rows"]
	var head_r: Rect2 = lay["head"]
	if head_r.size.y > 0.0:
		_rect(head_r, STRIP)
		_rect(head_r, AMBER if halted() else DIM, false, px)
		_draw_rows(rows["head"], head_r, pad, px, float(lay["lh"]))
	for part: String in ["card", "contract"]:
		var r: Rect2 = lay[part]
		if r.size.y <= 0.0:
			continue
		_rect(r, CARD_FACE if part == "card" else TERM_FACE)
		_rect(r, AMBER if part == "card" else TEAL, false, px * 2.0)
		_draw_rows(rows[part], r, pad, px, float(lay["lh"]))
	var foot_r: Rect2 = lay["foot"]
	if foot_r.size.y > 0.0:
		_rect(foot_r, STRIP)
		_rect(foot_r, DIM, false, px)
		_draw_rows(rows["foot"], foot_r, pad, px, float(lay["lh"]))

func _draw_rows(rows: Array, box: Rect2, pad: float, px: float, lh: float) -> void:
	var x := box.position.x + pad
	var w := box.size.x - 2.0 * pad
	var y := box.position.y + pad
	var blink := int(floorf(host_now * 2.0)) % 2 == 0
	var limit := box.end.y - pad + 0.5
	for r: Dictionary in rows:
		var h := row_h(r, w, px, lh)
		if y + h - (float(r.get("after", 0.0)) * px if lh >= 9.0 else 0.0) > limit:
			break   # never past its box (only when no layout fits: the band is smaller than the tightest)
		if r.has("lamp"):
			var lamp := Rect2(Vector2(x, y), Vector2(7.0, 7.0) * px)
			if bool(r["lamp"]):
				_rect(lamp, AMBER if blink else AMBER.darkened(0.6))
			_text(str(r["t"]), Vector2(x + (11.0 * px if bool(r["lamp"]) else 0.0), y), px, r["c"])
			var right := str(r["right"])
			if right != "":
				var rx := box.end.x - pad - PixelFont.width(right) * px
				_text(right, Vector2(rx, y), px, r["c"])
		elif r.has("stakes"):
			_draw_stakes(r, x, y, w, px, lh)
		elif r.has("lamps"):
			var ly := y
			for row: Array in lamp_rows(r["lamps"], w, px, bool(r.get("numbered", true))):
				for e: Array in row:
					var ex := x + float(e[3])
					_text(str(e[0]), Vector2(ex, ly), px, PALE)
					var lx := ex + (PixelFont.width(str(e[0])) + 4.0) * px
					_draw_lamp(Rect2(Vector2(lx, ly), Vector2(7.0, 7.0) * px), int(e[1]), px)
					_draw_lamp(Rect2(Vector2(lx + 9.0 * px, ly), Vector2(7.0, 7.0) * px), int(e[2]), px)
				ly += lamp_pitch(lh) * px
		else:
			var s := float(r["s"])
			var yy := y
			for line in PixelFont.wrap_even(shown_text(r, w, px), chars_for(w, px, s)):
				_text(line, Vector2(x, yy), px * s, r["c"])
				yy += lh * px * s
		y += h

## One lamp: green with a tick took it, red with a cross passed, an empty dark lamp has not answered (K2X: never told
## apart by colour alone).
func _draw_lamp(r: Rect2, v: int, px: float) -> void:
	var g := "tick" if v == 1 else ("cross" if v == 2 else "empty")
	if v == 1:
		_rect(r, GREEN)
	elif v == 2:
		_rect(r, RED)
	else:
		_rect(r, LAMP_OFF)
		_rect(r, DIM, false, px)
	# The glyph's pixels, dark on the lamp (recorded for the tests: [rect, name, pixels inked]).
	var pat := glyph_of(v)
	var gp := r.size.x / 7.0
	var inked := 0
	for y in pat.size():
		for x in pat[y].length():
			if pat[y][x] == "#":
				inked += 1
				if not _dry:
					draw_rect(Rect2(r.position + Vector2(x, y) * gp, Vector2(gp, gp)), GLYPH_INK)
	glyphs.append([r, g, inked])

## The glyph pattern of a lamp's answer (tests): its '#' pixels.
static func glyph_of(v: int) -> Array[String]:
	if v == 1:
		return GLYPH_TICK
	if v == 2:
		return GLYPH_CROSS
	var none: Array[String] = []
	return none

## The stakes row: the word STAKE, then the three stakes the host sent in boxes with Z before the smallest and X after
## the biggest (the keys that move the pick), the one this player has picked boxed in amber. Only STAKE and the three
## numbers are the offer's words (stakes_line); Z and X are keys, as in the keys line.
const STAKE_WORD := "STAKE"
func _draw_stakes(r: Dictionary, x: float, y: float, w: float, px: float, lh := 9.0) -> void:
	var vals: Array = r["vals"]
	var label_w := (PixelFont.width(STAKE_WORD) + 4.0) * px
	var key_w := (PixelFont.width("Z") + 3.0) * px
	_text(STAKE_WORD, Vector2(x, y + 2.0 * px), px, PALE)
	var x0 := x + label_w
	_text("Z", Vector2(x0, y + 2.0 * px), px, AMBER)
	var bw := floorf((w - label_w - 2.0 * key_w - 4.0 * px) / 3.0)
	var bx0 := x0 + key_w
	for k: int in [1, 2, 3]:
		var bx := bx0 + float(k - 1) * (bw + 2.0 * px)
		var box := Rect2(Vector2(bx, y), Vector2(bw, (lh + 3.0) * px))
		var sel: bool = int(r["sel"]) == k
		_rect(box, Color(0.0, 0.0, 0.0, 0.5))
		_rect(box, AMBER if sel else DIM, false, px * (2.0 if sel else 1.0))
		var t := str(int(vals[k - 1]))
		var tx := bx + floorf((bw - PixelFont.width(t) * px) * 0.5)
		_text(t, Vector2(tx, y + 2.0 * px), px, AMBER if sel else PALE)
	_text("X", Vector2(bx0 + 3.0 * bw + 4.0 * px + 3.0 * px, y + 2.0 * px), px, AMBER)

## The floor's line: the contract in force here.
func live_text() -> String:
	if riding or not term is Dictionary or not term["live"] is Dictionary:
		return ""
	var l: Dictionary = term["live"]
	if int(l["depth"]) != depth or int(l["day"]) != day:
		return ""
	return Contract.live_line(live_of(l))

## K2X: the floor's second line while a contract holds: for ONE STAYS who stays ("YOU STAY IN THE LIFT." on the named
## player's screen, "ANN STAYS IN THE LIFT." on the others'), then what is at stake. "" otherwise.
func live_text2() -> String:
	if live_text() == "":
		return ""
	var l: Dictionary = term["live"]
	if Contract.LIVE_STATES[clampi(int(l["status"]), 0, Contract.LIVE_STATES.size() - 1)] != &"holding":
		return ""
	var stake := "%d AT STAKE." % int(l["stake"])
	if Contract.KINDS[clampi(int(l["kind"]), 0, Contract.KINDS.size() - 1)] == &"stays" and str(l["named"]) != "":
		var who := "YOU STAY IN THE LIFT." if str(l["named"]) == my_id else "%s STAYS IN THE LIFT." % _name(str(l["named"]))
		return who + " " + stake
	return stake

## Where the floor lines are drawn (window pixels; tests): one box round both.
func live_rect() -> Rect2:
	var t := live_text()
	if t == "":
		return Rect2()
	var t2 := live_text2()
	var px := px_for(size)
	var y := floor_line_y if floor_line_y >= 0.0 else floorf(size.y * 0.30)
	var w := maxf(PixelFont.width(t), PixelFont.width(t2))
	return Rect2(Vector2(10.0 * px - 3.0 * px, y - 2.0 * px), Vector2((w + 6.0) * px, (11.0 + (9.0 if t2 != "" else 0.0)) * px))

func _draw_floor_line() -> void:
	var t := live_text()
	if t == "":
		return
	var px := px_for(size)
	var r := live_rect()
	var l: Dictionary = term["live"]
	var st: StringName = Contract.LIVE_STATES[clampi(int(l["status"]), 0, 3)]
	_rect(r, Color(0, 0, 0, 0.45))
	_text(t, r.position + Vector2(3.0, 2.0) * px, px, GREEN if st == &"made" else (RED if st == &"lost" else PALE))
	var t2 := live_text2()
	if t2 != "":
		_text(t2, r.position + Vector2(3.0, 11.0) * px, px, AMBER)

# ---------------------------------------------------------------------------------------------
# The kiosk's own screen (client/terminal_kiosk.gd draws it from this).

## What the machine's screen shows now: {"mode": "off" | "offer" | "settle", ...} (plain values).
func screen() -> Dictionary:
	if not on or not ever_offered():
		return {"mode": "off"}
	var o: Variant = contract_offer()
	var c: Variant = card_offer()
	var s: Variant = settle()
	if o == null and s == null:
		return {"mode": "idle"}
	var out := {"mode": "offer" if o != null else "settle", "halted": halted(), "lamps": lamps(), "t": host_now}
	if c is Dictionary:
		var card: StringName = Deal.CARDS[int(c["card"])]
		out["card"] = str(Deal.CARD[card]["name"])
		out["card_odds"] = Deal.odds_line(card, int(c["n"])).to_upper()
		out["card_state"] = int(c["state"])
	if o is Dictionary:
		out["contract"] = str(Contract.NAME.get(Contract.KINDS[int(o["kind"])], ""))
		# The rules' own words (Contract.offer_lines): the pay line without its full stop, and the record line (the
		# kiosk's glass has no room for it; the test channel reads it).
		var p := contract_printed(o)
		out["pays"] = p[2].trim_suffix(".")
		out["record"] = p[3]
		out["stakes"] = stakes_of(o)
		out["contract_state"] = int(o["state"])
		out["left"] = maxi(0, ceili(minf(float(o["holdUntil"]), float(o["ceilingAt"])) - host_now))
	if s is Dictionary:
		out["settle"] = Contract.settle_lines(live_of(s), settle_who(s))
		out["settle_status"] = int(s["status"])
	return out

# ---------------------------------------------------------------------------------------------
# Sound.

func _stream(name: String, loop: bool) -> AudioStream:
	var path := SFX_DIR + name + ".ogg"
	if not ResourceLoader.exists(path):
		return null
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = loop
	return st

## Plays `name` once: the chime on its own player, the settle's coins or debit on another, so neither cuts the other.
func _sound(name: String, chime := false) -> void:
	if name == "":
		return
	played.append(name)
	if not chime:
		_settle_age = 0.0
	sound_log.append([name, "chime" if chime else "settle", _clock])
	if voice != null and voice.has_method(&"hold_lines"):
		voice.call(&"hold_lines", int(float(SOUND_SECS.get(name, 0.0)) * 1000.0))
	if not is_inside_tree():
		return
	var p := _chime_fx if chime else _fx
	if p == null:
		p = AudioStreamPlayer.new()
		p.name = "ChimePlayer" if chime else "SettlePlayer"
		p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		add_child(p)
		if chime:
			_chime_fx = p
		else:
			_fx = p
	var st := _stream(name, false)
	if st != null:
		p.stream = st
		p.volume_db = BASE_DB
		p.play()

## The player a sound of that kind plays on (tests): "chime" or "settle"; null before the first.
func sound_player(kind: String) -> AudioStreamPlayer:
	return _chime_fx if kind == "chime" else _fx

func _hum_on(want: bool) -> void:
	if not is_inside_tree():
		return
	if want and _hum == null:
		var st := _stream("terminal_hum", true)
		if st == null:
			return
		_hum = AudioStreamPlayer.new()
		_hum.bus = "Ambience" if AudioServer.get_bus_index("Ambience") >= 0 else "Master"
		_hum.stream = st
		_hum.volume_db = BASE_DB + HUM_DB
		add_child(_hum)
		_hum.play()
		played.append("terminal_hum")
	elif not want and _hum != null:
		_hum.stop()
		_hum.queue_free()
		_hum = null

## Whether the hum plays now (tests, the state command).
func humming() -> bool:
	return _hum != null

## The state command's view.
func describe() -> Dictionary:
	var o: Variant = contract_offer()
	return {"on": on, "panel": panel_up(), "halted": halted(), "layout": last_layout, "lamps": lamps(), "waiting": waiting_for(),
		"answer": contract_answer(), "offer": o, "live": live_text(), "live2": live_text2(), "settle": settle(), "humming": humming(), "played": played,
		"screen": screen(), "cost": cost_line(o, _cshare) if o is Dictionary else "", "crew": crew_line(), "glyphs": glyph_names(),
		"sounds": sound_log}

## The glyphs drawn on the lamps this frame, in order (the state command).
func glyph_names() -> Array:
	var out: Array = []
	for g: Array in glyphs:
		out.append(g[1])
	return out
