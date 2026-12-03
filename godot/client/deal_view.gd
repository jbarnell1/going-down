# The elevator deal on screen (ED1; sim/deal.gd has the rule, net/host.gd sends its "deal" block). Nothing is
# predicted: every line is drawn from the host's block of the newest snapshot, against its host time.
#   - During a ride with a card: the card, at the top of the screen in three boxes (PT4-LIFT, _draw_card). Its face:
#     the card's name, what each side of it does (WIN: and LOSE:, one short line each), who carries it. Its back,
#     printed before anyone chooses: the odds ("WIN 1 IN 2. LOSE 1 IN 2."). Under it the keys, this player's answer
#     once given, the count of answers and the seconds to the car (TEXT2: short_rows; what a deal is and how the crew
#     decides are on the controls card). Y takes, N passes; a card the crew picks for is taken with the number key of the one picked
#     (1 to 8, the crew in seat order, shown on the card). The answer can change until the card is decided.
#   - Decided: TAKEN or PASSED, the roll and what it landed, on whom. After a boon the second card of double or
#     nothing is shown with its worse odds; its carrier draws again with Y or keeps the boon with N.
#   - On the floor the card was for: one line under the HUD's corner for everyone ("SAM: SQUEAKY SOLES"), and for a
#     Second Opinion not yet used, "O: SECOND OPINION (ONE 10 S LOOK)". The look itself is client/crew_watch.gd's view.
#   - The intercom reads it: `said` collects the lines for client/announcer.gd deal_say (subtitles; no recording yet).
# The answer this player sends (net/client.gd LocalFrame.deal) is `answer()`: [offer seq, choice, pick, double, use].
extends Control

const Deal = preload("res://sim/deal.gd")
const Settings = preload("res://sim/settings.gd")
const Rng = preload("res://sim/rng.gd")

const AMBER := Color("#ffd27a")
const PALE := Color("#f4f4ec")
const DIM := Color(0.62, 0.64, 0.6, 0.85)
const RED := Color("#ff7a6a")
const GREEN := Color("#9fe0a0")
const CARD_FACE := Color(0.09, 0.075, 0.05, 0.94)
const CARD_BACK := Color(0.16, 0.035, 0.03, 0.94)

## The host's block (decoded), or null; who I am; the crew's names in seat order; the tuning; the host's time now;
## the floor and day shown; whether the run is riding down.
var block: Variant = null
var my_id := ""
var crew: Array[String] = []
var names: Dictionary = {}
var tuning: Settings.Values = null
var host_now := 0.0
var depth := -1
var day := -1
var riding := false
## This player's answer to the card `_seq` (0 none), and the second opinion asked for.
var _seq := 0
var _choice := 0
var _pick := ""
var _dbl := 0
var _use := -1
## Intercom lines to say (client/main.gd drains it into the announcer), and what has been said already.
var said: Array[String] = []
## K2: with the lift's terminal on, the card is drawn on the terminal's panel beside the contract
## (client/terminal_view.gd), not here; its keys and its answer stay here.
var hide_card := false
## TEXT2 (rule B): the intercom lines of the card now up (its reading, its outcome, its double): their captions are
## not drawn while the card prints every fact in them (card_up).
var card_said: Array[String] = []
var _said_offer := 0
var _said_state := ""
var _said_dbl := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

# ---------------------------------------------------------------------------------------------
# The numbers the views use (pure).

## The Novelty Torch's strength, 0 to 1 (deal.torch_dim in 100).
static func torch_strength(tn: Settings.Values) -> float:
	return Settings.f(tn, &"deal.torch_dim", float(Deal.TORCH_DIM)) / 100.0

## The torch's flicker at host time `t`: the same on every screen. Mostly lit, with sags and short drop-outs.
static func torch_flicker(t: float) -> float:
	var k := int(floorf(t * 8.0))
	var r := Rng.hash_seed("torch:%d" % k) % 11
	if r == 0:
		return 0.1
	if r <= 2:
		return 0.55
	return 1.0

## The faces in force on floor `d` of day `dd` in `b` (a block): [[face, carrier id], ...].
static func faces_here(b: Variant, d: int, dd: int) -> Array:
	if not b is Dictionary or int(b["depth"]) != d or int(b["day"]) != dd:
		return []
	var out: Array = []
	for f: Array in b["active"]:
		out.append([Deal.FACES[int(f[0])], str(f[1])])
	return out

## The carrier of `face` on that floor, or "".
static func carrier_here(b: Variant, face: StringName, d: int, dd: int) -> String:
	for f: Array in faces_here(b, d, dd):
		if f[0] == face:
			return str(f[1])
	return ""

## Whether that floor's lights are out (Lights Out, either face).
static func lights_out(b: Variant, d: int, dd: int) -> bool:
	return carrier_here(b, &"dark_pay", d, dd) != "" or carrier_here(b, &"dark", d, dd) != ""

## Whether `id` is looking through a crewmate's eyes now (the Second Opinion's one use).
static func second_watching(b: Variant, id: String, now: float, tn: Settings.Values) -> bool:
	return b is Dictionary and str(b["secondBy"]) == id and id != "" and now >= float(b["secondAt"]) and now < float(b["secondAt"]) + Deal.second_time(tn)

# ---------------------------------------------------------------------------------------------
# This frame.

func update(b: Variant, me: String, crew_ids: Array[String], crew_names: Dictionary, tn: Settings.Values, now: float, d: int, dd: int, is_riding: bool) -> void:
	block = b
	my_id = me
	crew = crew_ids
	names = crew_names
	tuning = tn
	host_now = now
	depth = d
	day = dd
	riding = is_riding
	var o: Variant = _offer()
	if o != null and int(o["seq"]) != _seq:
		_seq = int(o["seq"])
		_choice = 0
		_pick = ""
		_dbl = 0
	_speak(o)
	queue_redraw()

func _offer() -> Variant:
	if block is Dictionary and bool(block["live"]) and block.get("offer") is Dictionary:
		return block["offer"]
	return null

func _name(id: String) -> String:
	return str(names.get(id, id)).to_upper()

## The card's own name.
static func card_of(o: Dictionary) -> StringName:
	return Deal.CARDS[int(o["card"])]

func _speak(o: Variant) -> void:
	if o == null:
		return
	var seq := int(o["seq"])
	var card := card_of(o)
	if seq != _said_offer:
		card_said.clear()
	var before := said.size()
	_speak_card(o, seq, card)
	for i in range(before, said.size()):
		card_said.append(said[i])

func _speak_card(o: Dictionary, seq: int, card: StringName) -> void:
	if seq != _said_offer:
		_said_offer = seq
		_said_state = "open"
		_said_dbl = ""
		said.append(Deal.read_line(card))
	var st := String(Deal.STATES[int(o["state"])])
	if st != _said_state:
		_said_state = st
		if st == "passed":
			said.append(Deal.passed_line())
		elif st == "taken":
			var face: StringName = Deal.CARD[card]["boon"] if int(o["outcome"]) == 1 else Deal.CARD[card]["curse"]
			said.append(Deal.outcome_line(face, str(names.get(str(o["carrier"]), ""))))
	var dbl: Array = o["dbl"]
	var ds := String(Deal.DOUBLE_STATES[int(dbl[2])])
	if ds != _said_dbl:
		_said_dbl = ds
		if ds == "offered":
			said.append(Deal.double_line())
		elif ds == "taken":
			var c2: StringName = Deal.CARDS[int(dbl[0])]
			var face2: StringName = Deal.CARD[c2]["boon"] if int(dbl[4]) == 1 else Deal.CARD[c2]["curse"]
			said.append(Deal.outcome_line(face2, str(names.get(str(o["carrier"]), ""))))

## TEXT2: whether the card is on screen now (here, or on the terminal's panel with hide_card).
func card_up() -> bool:
	return _offer() != null and riding

## A key press: true when the deal used it. Y / N / 1-8 on an open card; Y / N on a double for its carrier; O for a
## Second Opinion on its floor.
func key(k: InputEventKey) -> bool:
	var o: Variant = _offer()
	if o != null and riding:
		var st := int(o["state"])
		var vote_card: bool = Deal.CARD[card_of(o)]["who"] == Deal.WHO_VOTE
		if st == 0:
			if k.physical_keycode == KEY_Y:
				_choice = Deal.TAKE
				return true
			if k.physical_keycode == KEY_N:
				_choice = Deal.PASS
				_pick = ""
				return true
			var n := k.physical_keycode - KEY_1
			if vote_card and n >= 0 and n < mini(8, crew.size()):
				_choice = Deal.TAKE
				_pick = crew[n]
				return true
		var dbl: Array = o["dbl"]
		if st == 1 and int(dbl[2]) == 1 and str(o["carrier"]) == my_id:
			if k.physical_keycode == KEY_Y:
				_dbl = 1
				return true
			if k.physical_keycode == KEY_N:
				_dbl = 2
				return true
		return false
	if k.physical_keycode == KEY_O and second_available():
		_use = _second_seq()
		return true
	return false

func _second_seq() -> int:
	if not block is Dictionary:
		return -1
	var b: Dictionary = block
	if b.get("offer") is Dictionary:
		return int(b["offer"]["seq"])
	return -1

## Whether this player may use the Second Opinion now.
func second_available() -> bool:
	return not riding and carrier_here(block, &"second", depth, day) != "" and str((block as Dictionary)["secondBy"]) == ""

## What this player sends with each input, or null when there is nothing to answer.
func answer() -> Variant:
	if _offer() != null and riding:
		return [_seq, _choice, _pick, _dbl, -1]
	if _use >= 0 and block is Dictionary and str(block["secondBy"]) == "" and carrier_here(block, &"second", depth, day) != "":
		return [0, 0, "", 0, _use]
	_use = -1
	return null

## Tests and the tools: what is on the card now, as plain lines.
func lines() -> PackedStringArray:
	var out := PackedStringArray()
	var o: Variant = _offer()
	if o != null and riding:
		out.append_array(_card_lines(o))
	out.append_array(_floor_lines())
	return out

## The crew's names in seat order, as the card prints them (at most 8).
func _crew_names() -> Array[String]:
	var out: Array[String] = []
	for i in mini(8, crew.size()):
		out.append(_name(crew[i]))
	return out

## The card's printed lines (sim/deal.gd card_lines: the same words the host times the reading by).
func _printed(o: Dictionary) -> PackedStringArray:
	var carrier := str(o["carrier"])
	return Deal.card_lines(tuning, card_of(o), int(o["n"]), _crew_names(), _name(carrier) if carrier != "" else "")

## TEXT2: the words the short card draws that the rules' timed card does not print (tests/test_terminal_view.gd: every
## word drawn is a timed one or one of these, and fewer are drawn than timed).
const SHORT_WORDS: Array[String] = ["CARRIER", "S", "EXTRA", "PAY", "TO"]

## TEXT2: the card as it is DRAWN (here and on the terminal's panel), shorter than the rules' card_lines, which stay
## what the host times the reading by: the same seconds now cover fewer words. Every odds figure of the rules' card is
## on it. [0] the name, [1] WIN: what a win does, [2] LOSE: what a loss does, [3] who carries it, [4] the back's label,
## [5] the odds, [6] the keys.
static func short_rows(tn: Settings.Values, card: StringName, n: int, names: Array[String], carrier := "") -> PackedStringArray:
	var c: Dictionary = Deal.CARD[card]
	return PackedStringArray([
		str(c["name"]),
		"WIN: " + short_face(c["boon"], carrier, tn),
		"LOSE: " + short_face(c["curse"], carrier, tn),
		short_who(c["who"]),
		"ON THE BACK",
		short_odds(n),
		short_keys(c["who"], names),
	])

## A face's line as drawn: the rules' face_line with its numbers, in fewer words.
static func short_face(face: StringName, name: String, tn: Settings.Values) -> String:
	var l := Deal.face_line(face, name, tn)
	if name == "":
		l = l.replace("THE CARRIER", "CARRIER")
	var rx := RegEx.create_from_string("^ONE (\\d+)-SECOND LOOK")
	l = rx.sub(l, "A $1 S LOOK")
	l = l.replace("THE NEXT FLOOR IS DARK AND PAYS X", "NEXT FLOOR DARK, PAYS X")
	l = l.replace("THE NEXT FLOOR IS DARK, FOR NOTHING", "NEXT FLOOR DARK, NO EXTRA PAY")
	l = l.replace("SKIP A FLOOR. THE ONE AFTER PAYS X", "SKIP A FLOOR, NEXT PAYS X")
	return l

## Who carries it, as drawn.
static func short_who(who: StringName) -> String:
	match who:
		Deal.WHO_VOTE:
			return "CARRIER: CREW PICKS"
		Deal.WHO_FLARES:
			return "CARRIER: MOST FLARES"
	return "CARRIER: FIRST TO TAKE IT"

## The odds as drawn: "WIN 3 IN 4. LOSE 1 IN 4." (the rules' fractions).
static func short_odds(n: int) -> String:
	return "WIN %s. LOSE %s." % [Deal.fraction(n).to_upper(), Deal.fraction(Deal.TWELFTHS - n).to_upper()]

## The keys as drawn, in the terminal's one form (key, space, what it does; pairs apart by a comma).
static func short_keys(who: StringName, names: Array[String]) -> String:
	if who == Deal.WHO_VOTE:
		var picks: Array[String] = []
		for i in mini(8, names.size()):
			picks.append("%d %s" % [i + 1, names[i].to_upper()])
		return "NUMBER PICKS THE CARRIER: " + ", ".join(picks) + ", N PASS"
	return "Y TAKE, N PASS"

## The drawn card for offer `o` (short_rows with this crew's names).
func drawn_rows(o: Dictionary) -> PackedStringArray:
	var carrier := str(o["carrier"])
	return short_rows(tuning, card_of(o), int(o["n"]), _crew_names(), _name(carrier) if carrier != "" else "")

## Tests: every line drawn on the card now (the face, the back, the answer box), or [] with no card up.
func drawn_card() -> PackedStringArray:
	var out := PackedStringArray()
	var o: Variant = _offer()
	if o == null or not riding:
		return out
	var d := drawn_rows(o)
	out.append_array(d.slice(0, 6))
	var c: Dictionary = Deal.CARD[card_of(o)]
	var carrier := str(o["carrier"])
	for r: Array in _answer_rows(o, d, int(o["state"]), c, carrier, _name(carrier) if carrier != "" else "", true):
		out.append(str(r[0]))
	return out

func _card_lines(o: Dictionary) -> PackedStringArray:
	var out := _printed(o)
	out.append("ODDS: " + Deal.odds_line(card_of(o), int(o["n"])).to_upper())
	return out

## K2: how many floor lines are drawn now (the terminal's floor line goes under them).
func floor_line_count() -> int:
	return _floor_lines().size()

func _floor_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if riding:
		return out
	for f: Array in faces_here(block, depth, day):
		var face: StringName = f[0]
		var who := str(f[1])
		if Deal.PERSONAL.has(face):
			out.append("%s: %s" % ["YOU" if who == my_id else _name(who), Deal.FACE_NAME[face]])
		elif face == &"second":
			if str((block as Dictionary)["secondBy"]) == "":
				out.append("O: SECOND OPINION (ONE %d S LOOK)" % int(Deal.second_time(tuning)))
		else:
			out.append(Deal.FACE_NAME[face])
	return out

func _process(_d: float) -> void:
	var want := get_parent_area_size() if get_parent() is Control else get_viewport_rect().size
	if size != want:
		position = Vector2.ZERO
		size = want

func _draw() -> void:
	var px := maxf(2.0, floorf(size.y / 320.0))
	var o: Variant = _offer()
	if o != null and riding and not hide_card:
		_draw_card(o, px)
	var fl := _floor_lines()
	var y := floorf(size.y * 0.30)
	for l in fl:
		var mine := l.begins_with("YOU:")
		PixelFont.draw_shadowed(self, l, Vector2(10.0 * px, y), px, AMBER if mine else PALE)
		y += 10.0 * px

## PT4-LIFT: the card is laid out in three boxes, read top to bottom by a first-timer: what is offered (the face:
## its name, what a deal is, what a win and a loss do, who carries it), what it costs (the back: the odds), and how to
## answer (the keys, how the crew decides, this player's answer, the count and the seconds to the car). Every word
## printed before anyone answers is sim/deal.gd card_lines', which the host times the reading by.
const ANSWER_BOX := Color(0.03, 0.03, 0.035, 0.94)

func _draw_card(o: Dictionary, px: float) -> void:
	var card := card_of(o)
	var c: Dictionary = Deal.CARD[card]
	var st := int(o["state"])
	var carrier := str(o["carrier"])
	var who := _name(carrier) if carrier != "" else ""
	var p := drawn_rows(o)
	var lh := 10.0 * px
	var w := minf(size.x - 20.0 * px, 330.0 * px)
	var x0 := floorf((size.x - w) * 0.5)
	var y0 := floorf(size.y * 0.07)
	var tx := x0 + 14.0 * px
	var tw := w - 26.0 * px
	var gap := 3.0 * px
	# The face: what is offered (TEXT2: no title line, no explanation; the amber frame and the voice say what it is).
	var face_h := 5.0 * px + lh * 1.9 + _h(p[1], tw, px) + _h(p[2], tw, px) + 3.0 * px + _h(p[3], tw, px) + 4.0 * px
	var face := Rect2(Vector2(x0, y0), Vector2(w, face_h))
	draw_rect(face, CARD_FACE)
	draw_rect(face, AMBER, false, px * 2.0)
	draw_rect(Rect2(face.position + Vector2(4, 4) * px, Vector2(6, 6) * px), AMBER)
	var y := y0 + 5.0 * px
	PixelFont.draw_shadowed(self, p[0], Vector2(tx, y), px * 2.0, AMBER)
	y += lh * 1.9
	y += _text(p[1], tx, y, tw, px, GREEN)
	y += _text(p[2], tx, y, tw, px, RED) + 3.0 * px
	_text(p[3], tx, y, tw, px, PALE)
	# The back: what it costs, the odds, printed before anyone chooses.
	var back_h := 4.0 * px + lh + _h(p[5], tw, px) + 3.0 * px
	var back := Rect2(Vector2(x0, face.end.y + gap), Vector2(w, back_h))
	draw_rect(back, CARD_BACK)
	draw_rect(back, AMBER, false, px)
	PixelFont.draw(self, p[4], back.position + Vector2(14.0, 4.0) * px, px, DIM)
	_text(p[5], tx, back.position.y + 4.0 * px + lh, tw, px, PALE)
	# How to answer, and then what came of it.
	var rows := _answer_rows(o, p, st, c, carrier, who, PixelFont.width(p[6]) * 2.0 * px <= tw)
	var box_h := 6.0 * px
	for r: Array in rows:
		box_h += (lh * float(r[2]) + 2.0 * px) if float(r[2]) > 1.0 else _h(str(r[0]), tw, px)
		box_h += float(r[3]) * px
	var box := Rect2(Vector2(x0, back.end.y + gap), Vector2(w, box_h))
	draw_rect(box, ANSWER_BOX)
	draw_rect(box, DIM, false, px)
	y = box.position.y + 4.0 * px
	for r: Array in rows:
		var scale := float(r[2])
		if scale > 1.0:
			PixelFont.draw_shadowed(self, str(r[0]), Vector2(tx, y), px * scale, r[1])
			y += lh * scale + 2.0 * px
		else:
			y += _text(str(r[0]), tx, y, tw, px, r[1])
		y += float(r[3]) * px

## The answer box's rows: [text, colour, scale (1 or 2), space after (in px units)]. `p`: the drawn rows (short_rows).
func _answer_rows(o: Dictionary, p: PackedStringArray, st: int, c: Dictionary, carrier: String, who: String, keys_fit_big: bool) -> Array:
	var left := maxi(0, ceili(float(o["closes"]) - host_now))
	var car := "CAR IN %d S" % left
	var takes := 0
	var passes := 0
	for v: Array in o["votes"]:
		if int(v[1]) == Deal.TAKE:
			takes += 1
		else:
			passes += 1
	var rows: Array = []
	if st == 0:
		rows.append([p[6], AMBER, 2.0 if keys_fit_big else 1.0, 3.0])
		# TEXT2: nothing until this player answers (the amber keys already ask).
		if _choice != 0:
			var mine := ("YOU: TAKE" + ((", " + _name(_pick) + " CARRIES IT") if _pick != "" else "")) if _choice == Deal.TAKE else "YOU: PASS"
			rows.append([mine, PALE, 1.0, 0.0])
		rows.append(["TAKE %d  PASS %d  OF %d" % [takes, passes, crew.size()], PALE, 1.0, 0.0])
		rows.append([car, PALE, 1.0, 0.0])
		return rows
	if st == 2:
		rows.append(["PASSED.", PALE, 1.0, 0.0])
		rows.append([car, PALE, 1.0, 0.0])
		return rows
	var landed := int(o["outcome"]) == 1
	var face_name: String = Deal.FACE_NAME[c["boon"] if landed else c["curse"]]
	rows.append(["TAKEN. %s CARRIES IT." % who, PALE, 1.0, 0.0])
	rows.append(["ROLLED %d OF 12: %s (%s)" % [int(o["roll"]) + 1, "WIN" if landed else "LOSE", face_name], GREEN if landed else RED, 1.0, 3.0])
	var dbl: Array = o["dbl"]
	var ds := int(dbl[2])
	if ds >= 1 and int(dbl[0]) >= 0:
		var c2: StringName = Deal.CARDS[int(dbl[0])]
		var dl := short_double(c2, int(dbl[1]), carrier == my_id, who)
		rows.append([dl[0], AMBER, 1.0, 0.0])
		rows.append([dl[1], GREEN, 1.0, 0.0])
		rows.append([dl[2], RED, 1.0, 0.0])
		rows.append([dl[3], PALE, 1.0, 2.0])
		if ds == 1:
			rows.append([dl[4], AMBER if carrier == my_id else PALE, 1.0, 0.0])
		elif ds == 2:
			var won := int(dbl[4]) == 1
			rows.append(["DREW AGAIN, ROLLED %d OF 12: %s" % [int(dbl[3]) + 1, Deal.FACE_NAME[Deal.CARD[c2]["boon"] if won else Deal.CARD[c2]["curse"]]], GREEN if won else RED, 1.0, 0.0])
		else:
			rows.append(["KEPT.", PALE, 1.0, 0.0])
	rows.append([car, PALE, 1.0, 0.0])
	return rows

## TEXT2: double or nothing as drawn (the rules' double_lines, shorter; the odds row is the rules' own).
static func short_double(card2: StringName, n2: int, mine: bool, who: String) -> PackedStringArray:
	var c2: Dictionary = Deal.CARD[card2]
	var name := who.to_upper() if who != "" else "THE CARRIER"
	return PackedStringArray([
		"DOUBLE OR NOTHING: %s" % str(c2["name"]),
		"WIN: KEEP BOTH, PLUS " + Deal.FACE_NAME[c2["boon"]],
		"LOSE: FIRST WIN GOES, AND " + Deal.FACE_NAME[c2["curse"]],
		Deal.odds_line(card2, n2).to_upper(),
		"Y DRAW AGAIN, N KEEP" if mine else "%s MAY DRAW AGAIN" % name,
	])

## The height `_text` takes for `s` (without drawing it).
func _h(s: String, width: float, px: float) -> float:
	var chars := maxi(8, int(width / (6.0 * px)))
	return maxf(10.0 * px, PixelFont.wrap(s, chars).size() * 9.0 * px + px)

## One line, wrapped to the card's width.
func _text(s: String, x: float, y: float, width: float, px: float, col: Color) -> float:
	var chars := maxi(8, int(width / (6.0 * px)))
	var rows := PixelFont.wrap_even(s, chars)
	var yy := y
	for r in rows:
		PixelFont.draw_shadowed(self, r, Vector2(x, yy), px, col)
		yy += 9.0 * px
	return maxf(10.0 * px, yy - y + px)
