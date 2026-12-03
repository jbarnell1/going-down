# K2, the lift's terminal on screen (client/terminal_view.gd, client/terminal_kiosk.gd; the rules are K1's,
# sim/contract.gd). What is checked:
#   1. The reading rule over the longest card (a card the crew picks for, eight long names) and the longest contract
#      (ONE STAYS, eight long names, a six-figure pot, a long company record) at the smallest supported window
#      (960x540) and at 1280x720 and 1920x1080: every glyph at the HUD's own size (14 window pixels tall at least),
#      every line inside its box and the panel, a layout that fits.
#   2. Nothing of the panel touches the HUD's fixed elements, the bank vote's line, the captions, the prompts or the
#      inventory row, with each of them up and all of them up at once.
#   3. Every word of the offers the panel prints before anyone answers is a word the host timed the reading by, for
#      every card with every contract, in every layout.
#   4. The lamps are the host's answers: a key press alone lights nothing; the player's own row says SENDING.
#   5. The keys cannot be confused: no card key answers the contract and no contract key answers the card.
#   6. The kiosk leaves the BANK and DOWN halves room for eight bodies each, the doorway clear, and every screen and
#      paper in the car readable; it stands inside the car.
#   7. With the flag off (no terminal block) nothing is drawn, played, answered or put in the car.
#   9. The kiosk's own screen reads from a metre: few characters, each at least 2.4 cm wide on the glass, and every
#      card's and contract's name, pay and stakes whole on it, with eight lamps along its foot.
#   8. Through a memory network at 0 and 200 ms: no screen shows an answer, the halt's end or a settle before the host
#      decided it, and both clients see the same lamps.
#  10. The block as the fixed rules send it: the stakes are the host's (never computed here), the record is worded by the
#      rules, the words "NOT YET MEASURED" never appear, and nothing at all shows on a ride with nothing offered.
#  11. Every word the panel draws before an answer can be read at deal.read_wps in the time the host gives (the longer
#      of the card's and the contract's reading, then terminal.answer), for crews of 1, 4 and 8 at 1280x720 and 960x540.
#  12. The keys: none is a key the game already uses (the walking actions, the controls card), the panel prints them as
#      the HUD prints its prompts, and a player who is down or not in the car answers nothing and is told why.
#  13. The record: "NO RECORD YET." with none and "COMPANY RECORD: MADE 7 OF 12." when seeded, on the panel and the
#      test channel, no percent; the old terminal_rates=test argument is gone; the seed (tools/) never ships.
#  14. Every settle "why" (THE CREW WAS MOVED., SOMEONE DROPPED OFF., THEY WENT DOWN., THEY LEFT THE LIFT., ...) is drawn
#      whole inside its row at 1280x720 and 960x540, and every word of the settle reaches the kiosk's glass, page by page.
#  15. A host's move during the halt sends no terminalMoved: the lamp, the HELD row, the countdown and the hum clear on
#      the block's halted false alone.
#  16-22 (K2X, the judges' fixes): the contract box's heading and the strip's two-answers line at every size, also with
#      a settle up; the cost row is what the settle then pays (pays 2, 4, 9); the lamps carry a tick, a cross or nothing;
#      ONE STAYS's floor line says who stays; the settle's sound has its own player and the chime waits for it; the
#      crew's lead on the strip is the rules' own; the settle names who and adds the company's word.
#  (11 reads the host's own holdUntil: since K1F the card's and the contract's readings one after the other, less the
#  notice, then terminal.answer; the screen computes no time of its own.)
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Deal = preload("res://sim/deal.gd")
const Contract = preload("res://sim/contract.gd")
const Settings = preload("res://sim/settings.gd")
const TerminalView = preload("res://client/terminal_view.gd")
const TerminalKiosk = preload("res://client/terminal_kiosk.gd")
const DealView = preload("res://client/deal_view.gd")
const HudView = preload("res://client/hud.gd")
const LiftLook = preload("res://tests/test_lift_look.gd")
const PropTerminal = preload("res://tests/prop_terminal.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Move = preload("res://sim/move.gd")
const HostRules = preload("res://net/host_rules.gd")
const DayRoom = preload("res://tools/day_room.gd")
const StaleLines = preload("res://tests/test_stale_lines.gd")

const SMALLEST := Vector2(960, 540)
const SIZES: Array[Vector2] = [Vector2(960, 540), Vector2(1280, 720), Vector2(1920, 1080)]
const LONG_NAMES: Array[String] = ["ALEXANDRA", "BARTHOLOMEW", "CHRISTOPHER", "DOMINIQUE", "EVANGELINE", "FREDERICKA", "GWENDOLYN", "HUMPHREY"]

# ---------------------------------------------------------------------------------------------
# Helpers.

static func ids(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("p%d" % i)
	return out

static func names_of(n: int, long := true) -> Dictionary:
	var out := {}
	for i in n:
		out["p%d" % i] = LONG_NAMES[i] if long else ["SAM", "JO", "AL", "MO", "ED", "KAY", "LIN", "RAY"][i]
	return out

## A card's block on the wire (sim/deal.gd block, through enc and dec) for `card`, open, with `votes` ([id, choice,
## pick]), opened at 100 and closing at 160.
static func card_block(card: StringName, votes: Array = [], state := 0) -> Dictionary:
	var b := {"live": true, "depth": 1, "day": 1, "secondBy": "", "secondAt": -1.0, "active": [],
		"offer": {"seq": 1, "card": Deal.CARDS.find(card), "n": Deal.odds_of(null, card), "opened": 100.0, "closes": 160.0, "from": 1,
			"state": state, "carrier": "", "roll": 0, "outcome": 0, "votes": votes, "dbl": [-1, 0, 0, 0, 0]}}
	return Deal.dec(JSON.parse_string(JSON.stringify(Deal.enc(b))))

## A place `kind` is printed on (the test table measures every kind where it prints).
static func place_for(kind: StringName) -> StringName:
	for pl: StringName in Contract.PLACES:
		if Contract.prints_on(kind, pl):
			return pl
	return Contract.PLACES[0]

## A long company record: every kind on every place, band and cycle at 1234 of 9999 (the widest record line the tests
## print: "COMPANY RECORD: MADE 1234 OF 9999."; the word count is the same for any record, so the reading too).
static func long_record() -> Dictionary:
	return DayRoom.even_record(1234, 9999)

## The terminal with `kind` offered on a pot of `pot` with the company record `record` (null: long_record(); {}: none),
## opened at 100 for crew `crew` with the host's own halt times (the longer of `card`'s reading and the contract's, then
## the answer time), answered with `answers` ({id: [choice, share, pick]}) at 101, released at 140 unless `halted`.
static func term_state(kind: StringName, pot: int, crew: Array[String], answers: Dictionary = {}, halted := true, card: StringName = &"", record: Variant = null) -> Contract.TerminalState:
	var rec: Dictionary = record if record is Dictionary else long_record()
	var o := Contract.preview(null, rec, kind, place_for(kind), pot, maxi(1, crew.size()), 2)
	var card_read := Deal.read_time(null, card, crew.size()) if card != &"" else 0.0
	var st := Contract.open(Contract.make(rec), o, 1, 1, 100.0, Contract.halt_times(null, card_read, Contract.read_time(null, o)))
	if not answers.is_empty():
		var a := {}
		for id: String in answers:
			var v: Array = answers[id]
			a[id] = [0, 0, "", 0, -1, st.offer.seq, int(v[0]), int(v[1]), str(v[2])]
		var ev: Array[Dictionary] = []
		st = Contract.answer(st, crew, a, 101.0, ev)
	if not halted:
		var ev2: Array[Dictionary] = []
		st = Contract.release(st, 140.0, ev2)
	return st

## The block on the wire (through enc and dec, as a client gets it).
static func wire(st: Contract.TerminalState) -> Dictionary:
	return Contract.dec(JSON.parse_string(JSON.stringify(Contract.enc(Contract.block(st)))))

static func term_block(kind: StringName, pot: int, crew: Array[String], answers: Dictionary = {}, halted := true, card: StringName = &"", record: Variant = null) -> Dictionary:
	return wire(term_state(kind, pot, crew, answers, halted, card, record))

static func view(sz: Vector2, term: Variant, deal: Variant, n: int, me := "p0", long := true, now := 101.0) -> TerminalView:
	var v := TerminalView.new()
	v.size = sz
	var dv := DealView.new()
	v.deal_view = dv
	var crew := ids(n)
	var seat: Array[String] = []
	var nm := names_of(n, long)
	for id in crew:
		seat.append(str(nm[id]))
	v.update(term, deal, me, crew, seat, nm, null, now, 1, 1, true, false)
	return v

static func free_view(v: TerminalView) -> void:
	if v.deal_view != null:
		(v.deal_view as Node).free()
	v.free()

## The busiest HUD a held car can have at `sz`: PLAY, the day and Tenant lines in the corner, the bank vote's line
## (never up in a riding car, but avoided if it were), a three-row caption (the announcer reading a card), the noise
## meter and marks. A prompt for an action is not the HUD's while the panel is up (client/main.gd hands it to the
## panel's strip): PROMPT is put on the view by longest().
const PROMPT := "F  GIVE THE FLARE TO BARTHOLOMEW"
static func busy_hud(sz: Vector2, prompt := true, caption := true, vote := true) -> Node:
	var hud: Node = HudView.new()
	hud.size = sz
	hud.osd_on = true
	hud.tape_text = "#x3 0340"
	hud.day_line = "DAY 1 EARNED 900 OF 2400"
	# No Tenant clock: it is never on the glass while the car rides (client/tenant_clock.gd left_of).
	hud.mark_line = "MARKS 2/3   Q"
	if caption:
		hud.subtitle = Deal.read_line(&"express")
	hud.set_meta(&"prompt", PROMPT if prompt else "")
	if vote:
		hud.quota_line = "CAR WAITING FOR: BARTHOLOMEW, CHRISTOPHER"
	return hud

static func avoid_of(hud: Node, sz: Vector2) -> Array[Rect2]:
	return TerminalView.hud_rects(hud.fixed_rects(), sz)

## The longest offers: a card the crew picks for and ONE STAYS, eight long names, a big pot, nobody answered.
static func longest(sz: Vector2, hud: Node) -> TerminalView:
	var crew := ids(8)
	var v := view(sz, term_block(&"stays", 123456, crew), card_block(&"express"), 8)
	v.prompt = str(hud.get_meta(&"prompt", ""))
	v.avoid = avoid_of(hud, sz)
	return v

# ---------------------------------------------------------------------------------------------
# 1. The reading rule.

func test_the_reading_rule_holds_for_the_longest_texts(t: T) -> void:
	for sz: Vector2 in SIZES:
		for card: StringName in [&"express", &"torch", &"second", &"squeak", &"dark"]:
			for kind: StringName in Contract.KINDS:
				var hud := busy_hud(sz, true, true, false)
				var v := view(sz, term_block(kind, 123456, ids(8)), card_block(card), 8)
				v.prompt = PROMPT
				v.avoid = avoid_of(hud, sz)
				var lay := v.layout(sz, v.avoid)
				var tag := "%dx%d %s+%s" % [int(sz.x), int(sz.y), card, kind]
				t.check(bool(lay["fits"]), "%s: a layout fits the band the HUD leaves (%s, panel %s in band %s)" % [tag, TerminalView.MODES[int(lay["mode"])], lay["panel"], lay["band"]])
				t.check(float(lay["px"]) >= 2.0 and float(lay["px"]) == maxf(2.0, floorf(sz.y / 320.0)), "%s: the HUD's own pixel size (%.0f)" % [tag, float(lay["px"])])
				v.dry_draw()
				var panel: Rect2 = lay["panel"]
				var boxes: Array[Rect2] = [lay["head"], lay["card"], lay["contract"], lay["foot"]]
				var bad := 0
				var small := 0
				for d: Array in v.drawn:
					var r: Rect2 = d[1]
					if r.size.y < 14.0 - 1e-6:
						small += 1
					var inside := false
					for b in boxes:
						if b.size.y > 0.0 and b.grow(-1.0).encloses(r):
							inside = true
					if not inside or not panel.encloses(r):
						bad += 1
						if bad <= 3:
							t.note("%s: %s at %s is outside its box" % [tag, d[0], r])
				t.check(bad == 0, "%s: every line is inside its box and the panel (%d outside)" % [tag, bad])
				t.check(small == 0, "%s: every glyph is 14 px tall or more (%d smaller)" % [tag, small])
				t.check(v.drawn.size() > 20, "%s: the panel prints its lines (%d)" % [tag, v.drawn.size()])
				free_view(v)
				hud.free()
	# What the rule gave at the smallest window, for the report.
	var h0 := busy_hud(SMALLEST, true, true, false)
	var v0 := longest(SMALLEST, h0)
	var l0 := v0.layout(SMALLEST, v0.avoid)
	t.note("960x540, all of the HUD up: %s, px %.0f, band %s, panel %s, needs %.0f (columns, strip, card, contract: %s)" % [TerminalView.MODES[int(l0["mode"])], float(l0["px"]), l0["band"], l0["panel"], float(l0["need"]), l0["heights"]])
	var h1 := busy_hud(SMALLEST, false, false, false)
	var v1 := longest(SMALLEST, h1)
	var l1 := v1.layout(SMALLEST, v1.avoid)
	t.note("960x540, no prompt, caption or vote line: %s, panel %s" % [TerminalView.MODES[int(l1["mode"])], l1["panel"]])
	var h2 := busy_hud(Vector2(1280, 720), false, true, false)
	var v2 := longest(Vector2(1280, 720), h2)
	var l2 := v2.layout(Vector2(1280, 720), v2.avoid)
	t.note("1280x720, a caption: %s, panel %s" % [TerminalView.MODES[int(l2["mode"])], l2["panel"]])
	for x: Array in [[v0, h0], [v1, h1], [v2, h2]]:
		free_view(x[0])
		(x[1] as Node).free()

## POL5: no line of the card's side ends its wrap with one word alone on the last line ("...THE CARRIER'S SHOES SQUEAK
## ALL" / "FLOOR"), for every card and contract, crews of 1, 4 and 8, at every size. A one-word line is fine only when
## the row itself is one word (a card's name).
func test_no_card_line_leaves_one_word_alone(t: T) -> void:
	var seen := 0
	for sz: Vector2 in SIZES:
		for card: StringName in [&"express", &"torch", &"second", &"squeak", &"dark"]:
			for kind: StringName in Contract.KINDS:
				for n: int in [1, 4, 8]:
					var v := view(sz, term_block(kind, 123456, ids(n)), card_block(card), n)
					var hud := busy_hud(sz, true, true, false)
					v.avoid = avoid_of(hud, sz)
					var lay := v.layout(sz, v.avoid)
					v.dry_draw()
					var whole := {}
					for r: Dictionary in v.card_rows(int(lay["mode"])):
						if r.has("t"):
							whole[str(r["t"])] = true
							if r.has("alt"):
								whole[str(r["alt"])] = true
					var box: Rect2 = lay["card"]
					for d: Array in v.drawn:
						var s := str(d[0])
						if not box.grow(-1.0).encloses(d[1]):
							continue
						seen += 1
						if not s.contains(" ") and not whole.has(s):
							t.check(false, "%dx%d %s+%s crew %d: the card's side leaves '%s' alone on its last line" % [int(sz.x), int(sz.y), card, kind, n, s])
					free_view(v)
					hud.free()
	t.check(seen > 100, "the card's lines were drawn and read (%d)" % seen)
	# The line the owner saw, at the width it had (1280 wide, the card's column): greedy leaves FLOOR alone; the even
	# wrap uses the same number of lines and none is longer than the column.
	var line := "IF IT LOSES: THE CARRIER'S SHOES SQUEAK ALL FLOOR"
	var greedy := PixelFont.wrap(line, 44)
	var even := PixelFont.wrap_even(line, 44)
	t.eq(greedy[greedy.size() - 1], "FLOOR", "the greedy wrap leaves FLOOR alone (the bug this guards)")
	t.eq(even.size(), greedy.size(), "the even wrap takes no more lines")
	t.check(even[even.size() - 1].contains(" "), "the even wrap's last line holds more than one word: %s" % [even])
	for l in even:
		t.check(l.length() <= 44, "no even line is longer than the column: %s" % l)
	t.eq(" ".join(even), line, "the same words in the same order")

# ---------------------------------------------------------------------------------------------
# 2. Nothing overlaps the HUD.

func test_the_panel_never_touches_the_hud(t: T) -> void:
	for sz: Vector2 in [SMALLEST, Vector2(1280, 720)]:
		for mask in 8:
			var hud := busy_hud(sz, mask & 1 != 0, mask & 2 != 0, mask & 4 != 0)
			var v := longest(sz, hud)
			v.dry_draw()
			var lay := v.layout(sz, v.avoid)
			var tag := "%dx%d prompt %s caption %s vote %s" % [int(sz.x), int(sz.y), mask & 1 != 0, mask & 2 != 0, mask & 4 != 0]
			var shown: Array[Rect2] = []
			for d: Array in v.drawn:
				shown.append(d[1])
			for b: Array in v.boxes:
				shown.append(b[0])
			var hits := 0
			for r: Rect2 in shown:
				if not Rect2(Vector2.ZERO, sz).encloses(r):
					hits += 1
				for k: Rect2 in v.avoid:
					if k.size.x > 0.0 and k.size.y > 0.0 and r.intersects(k):
						hits += 1
						if hits <= 2:
							t.note("%s: %s touches %s" % [tag, r, k])
			t.check(hits == 0, "%s: nothing drawn (%d pieces, layout %s, fits %s) touches the HUD's %d fixed elements or leaves the screen" % [tag, shown.size(), TerminalView.MODES[int(lay["mode"])], lay["fits"], v.avoid.size()])
			if not (mask & 4 != 0):
				t.check(bool(lay["fits"]), "%s: with no vote line (never up while riding) the whole panel fits" % tag)
			free_view(v)
			hud.free()
	# The floor's line: clear of the HUD's fixed elements at the sizes players use.
	for sz: Vector2 in SIZES:
		var hud := busy_hud(sz)
		var v := view(sz, null, null, 4)
		var crew := ids(4)
		var a := {}
		for id in crew:
			a[id] = [Contract.TAKE, 1, ""]
		var st := term_state(&"soft", 400, crew, a)
		var ev: Array[Dictionary] = []
		st = Contract.arrive(st, 2, 1, crew, 150.0, ev)
		var b: Variant = wire(st)
		v.update(b, null, "p0", crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 151.0, 2, 1, false, false)
		t.eq(v.live_text(), "CONTRACT: SOFT SHOES. HOLDING.", "%dx%d: the floor's line" % [int(sz.x), int(sz.y)])
		var r := v.live_rect()
		for k: Rect2 in TerminalView.hud_rects(hud.fixed_rects(), sz):
			t.check(not r.intersects(k), "%dx%d: the floor line %s is clear of %s" % [int(sz.x), int(sz.y), r, k])
		free_view(v)
		hud.free()

# ---------------------------------------------------------------------------------------------
# 3. Every word printed was timed.

## A word without the punctuation round it ("(12345)," is 12345).
static func bare(w: String) -> String:
	return w.lstrip("(").rstrip("),.:;")

static func words_of(lines: PackedStringArray) -> Dictionary:
	var out := {}
	for l in lines:
		for w in l.split(" ", false):
			out[bare(w)] = true
	return out

func test_every_printed_word_was_timed(t: T) -> void:
	var crew := ids(8)
	for card: StringName in Deal.CARDS:
		for kind: StringName in Contract.KINDS:
			var tb := term_block(kind, 777, crew)
			var cb := card_block(card)
			var v := view(Vector2(1920, 1080), tb, cb, 8)
			var timed := words_of(v.card_printed(cb["offer"]))
			timed.merge(words_of(v.contract_printed(tb["offer"])))
			var timed_n := Deal.word_count(v.card_printed(cb["offer"])) + Deal.word_count(v.contract_printed(tb["offer"]))
			# TEXT2: the card is drawn short (DealView.short_rows): its words are the timed ones or the few short forms
			# DealView.SHORT_WORDS names, and there are fewer of them than the host timed the reading by.
			var allowed := timed.duplicate()
			for w: String in DealView.SHORT_WORDS:
				allowed[w] = true
			var timed_text := " ".join(v.card_printed(cb["offer"]))
			for sz: Vector2 in [Vector2(1920, 1080), SMALLEST]:
				var hud := busy_hud(sz, sz == SMALLEST, sz == SMALLEST, sz == SMALLEST)
				v.size = sz
				var lay := v.layout(sz, avoid_of(hud, sz))
				var extra: Array[String] = []
				for w in v.printed_words(lay):
					# A number the timed card prints inside a word ("10-SECOND") may stand alone ("A 10 S LOOK").
					if not allowed.has(bare(w)) and not (bare(w).is_valid_int() and timed_text.contains(bare(w) + "-")):
						extra.append(w)
				t.check(extra.is_empty(), "%s+%s at %dx%d (%s): every printed word was timed (not: %s)" % [card, kind, int(sz.x), int(sz.y), TerminalView.MODES[int(lay["mode"])], extra])
				t.check(v.printed_words(lay).size() < timed_n, "%s+%s at %dx%d: fewer words printed (%d) than timed (%d)" % [card, kind, int(sz.x), int(sz.y), v.printed_words(lay).size(), timed_n])
				hud.free()
			free_view(v)
	# The words the host timed are the words the panel reads from: the same lines the host's reading time counts.
	var o := Contract.preview(null, long_record(), &"stays", place_for(&"stays"), 500, 2, 2)
	t.check(absf(Contract.read_time(null, o) - Deal.read_seconds(null, Contract.offer_lines(o))) < 1e-9, "the contract's reading time is its printed lines'")
	# And the panel's words are those the rules give from the block itself (Contract.offer_of_block), not rebuilt here.
	var tb := term_block(&"stays", 500, ids(2))
	var v2 := view(Vector2(1280, 720), tb, null, 2)
	t.eq(v2.contract_printed(tb["offer"]), Contract.offer_lines(Contract.offer_of_block(tb["offer"])), "the panel prints the rules' own lines of the block")
	free_view(v2)

# ---------------------------------------------------------------------------------------------
# 4. The lamps are the host's.

func test_the_lamps_follow_the_hosts_answers(t: T) -> void:
	var crew := ids(4)
	# The host has p1 taking the contract at a half and p2 passing it; p0 and p3 have not answered.
	var tb := term_block(&"soft", 400, crew, {"p1": [Contract.TAKE, 3, ""], "p2": [Contract.PASS, 0, ""]})
	var cb := card_block(&"squeak", [["p0", Deal.PASS, ""], ["p3", Deal.TAKE, ""]])
	var v := view(Vector2(1280, 720), tb, cb, 4, "p0", false)
	var lamps := v.lamps()
	t.eq(lamps.size(), 4, "a lamp pair for each of the four in the car")
	t.eq([int(lamps[0][2]), int(lamps[0][3])], [Deal.PASS, 0], "p0: passed the card, the contract not answered")
	t.eq([int(lamps[1][2]), int(lamps[1][3])], [0, Contract.TAKE], "p1: took the contract")
	t.eq([int(lamps[2][2]), int(lamps[2][3])], [0, Contract.PASS], "p2: passed the contract")
	t.eq([int(lamps[3][2]), int(lamps[3][3])], [Deal.TAKE, 0], "p3: took the card")
	t.eq(v.waiting_for(), ["SAM", "JO", "AL", "MO"] as Array[String], "everyone has an offer left to answer")
	# p0 presses K: nothing lights until the host has it; the panel says SENDING.
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	t.check(v.key(k), "K is the contract's")
	t.eq(int(v.lamps()[0][3]), 0, "a press alone lights no lamp")
	var mine := ""
	for r: Dictionary in v.contract_rows(TerminalView.ROOMY):
		if str(r.get("t", "")).begins_with("YOU"):
			mine = str(r["t"])
	t.eq(mine, "YOU: SENDING", "the player's own row says SENDING until the host has it")
	t.eq(v.contract_answer(), [1, Contract.TAKE, 1, ""], "the answer sent: the contract's seq, take, a tenth")
	# The host's next block has it.
	var tb2 := term_block(&"soft", 400, crew, {"p0": [Contract.TAKE, 1, ""], "p1": [Contract.TAKE, 3, ""], "p2": [Contract.PASS, 0, ""]})
	v.update(tb2, cb, "p0", crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 102.0, 1, 1, true, false)
	t.eq(int(v.lamps()[0][3]), Contract.TAKE, "the host's block lights p0's contract lamp")
	for r: Dictionary in v.contract_rows(TerminalView.ROOMY):
		if str(r.get("t", "")).begins_with("YOU"):
			mine = str(r["t"])
	t.eq(mine, "YOU: TAKE, STAKE 40", "and the row says what the host has (the host's smallest stake of 400)")
	var w := v.waiting_for()
	t.check(not w.has("SAM") and w.has("JO") and w.has("MO"), "p0 has answered both; JO (the card) and MO (the contract) have not: %s" % [w])
	free_view(v)
	# The kiosk's screen lamps are the same.
	var ki := TerminalKiosk.new()
	ki.build()
	var v3 := view(Vector2(1280, 720), tb, cb, 4, "p0", false)
	var sc := v3.screen()
	free_view(v3)
	t.eq(sc["lamps"], lamps, "the kiosk's screen shows the same lamps")
	ki.show_screen(sc)
	t.check(ki.screen_rows.has("SOFT SHOES") and ki.screen_rows.has("SQUEAKY SOLES"), "the kiosk's screen names both offers: %s" % [ki.screen_rows])
	t.check(ki.screen_rows[0].begins_with("HELD "), "and says the car is held: %s" % ki.screen_rows[0])
	ki.free()

# ---------------------------------------------------------------------------------------------
# 5. The keys.

static func key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.pressed = true
	return k

func test_the_card_and_contract_keys_never_cross(t: T) -> void:
	var crew := ids(4)
	for card: StringName in [&"squeak", &"torch"]:
		var tb := term_block(&"stays", 400, crew)
		var cb := card_block(card)
		var v := view(Vector2(1280, 720), tb, cb, 4)
		var dv: DealView = v.deal_view
		dv.update(cb, "p0", crew, names_of(4), null, 101.0, 1, 1, true)
		var before_c := v.contract_answer()
		for code: Key in [KEY_Y, KEY_N, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_O]:
			t.check(not v.key(key(code)), "%s: the contract ignores %s" % [card, OS.get_keycode_string(code)])
		t.eq(v.contract_answer(), before_c, "%s: no card key changed the contract's answer" % card)
		var before_d: Variant = dv.answer()
		for code: Key in [KEY_K, KEY_J, KEY_Z, KEY_X, KEY_P]:
			t.check(not dv.key(key(code)), "%s: the card ignores %s" % [card, OS.get_keycode_string(code)])
		t.eq(dv.answer(), before_d, "%s: no contract key changed the card's answer" % card)
		# A take of each answers only its own.
		t.check(dv.key(key(KEY_Y if card == &"squeak" else KEY_2)), "%s: the card's take" % card)
		t.eq(int(v.contract_answer()[1]), 0, "%s: the card's take leaves the contract unanswered" % card)
		t.check(v.key(key(KEY_K)), "%s: K takes the contract" % card)
		var da: Array = dv.answer()
		t.eq(int(da[1]), Deal.TAKE, "%s: the card is still the card's take" % card)
		t.eq(int(v.contract_answer()[1]), Contract.TAKE, "%s: the contract is taken" % card)
		t.check(v.key(key(KEY_J)), "%s: J passes the contract" % card)
		t.eq(int((dv.answer() as Array)[1]), Deal.TAKE, "%s: passing the contract leaves the card's take" % card)
		# The stake: Z and X, the smallest to the biggest and no further.
		v.key(key(KEY_K))
		t.eq(str(v.contract_answer()[3]), "p0", "%s: taking ONE STAYS names yourself (the one named must take)" % card)
		for _i in 4:
			v.key(key(KEY_X))
		t.eq(int(v.contract_answer()[2]), 3, "%s: X moves the stake to the biggest and stops there" % card)
		for _i in 4:
			v.key(key(KEY_Z))
		t.eq(int(v.contract_answer()[2]), 1, "%s: Z back to the smallest" % card)
		v.key(key(KEY_P))
		t.eq(str(v.contract_answer()[3]), "p1", "%s: P names the next of the crew for ONE STAYS" % card)
		for _i in 3:
			v.key(key(KEY_P))
		t.eq(str(v.contract_answer()[3]), "p0", "%s: and round to yourself again" % card)
		# The arrows walk (client/main.gd _add_actions): never the terminal's, even with a contract open.
		for code: Key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			t.check(not v.key(key(code)), "%s: %s is not the terminal's (it walks)" % [card, OS.get_keycode_string(code)])
		free_view(v)
	# P only on ONE STAYS.
	var soft := view(Vector2(1280, 720), term_block(&"soft", 400, crew), null, 4)
	t.check(not soft.key(key(KEY_P)), "P is not used on a contract with nobody to name")
	free_view(soft)
	# No contract: none of its keys is the terminal's.
	var none := view(Vector2(1280, 720), null, card_block(&"squeak"), 4)
	for code: Key in [KEY_K, KEY_J, KEY_Z, KEY_X, KEY_P]:
		t.check(not none.key(key(code)), "with no contract, %s is not the terminal's" % OS.get_keycode_string(code))
	free_view(none)

# ---------------------------------------------------------------------------------------------
# 6. The kiosk in the car.

func test_the_kiosk_leaves_the_car_clear(t: T) -> void:
	var lift: Lift = LiftLook._game_car()
	var ki := TerminalKiosk.new()
	ki.build()
	lift.add_child(ki)
	ki.place(lift.half, lift.depth)
	var fp := ki.footprint()
	t.note("the kiosk's footprint in the car: %s (car half %.2f, depth %.2f)" % [fp, lift.half, lift.depth])
	t.check(fp.position.x >= -lift.half - 1e-3 and fp.end.x <= lift.half and fp.position.y >= -lift.depth - 1e-3 and fp.end.y <= 0.0,
		"the kiosk stands inside the car (%s)" % fp)
	t.check(fp.end.x <= 0.0, "it stands on the BANK half's side wall corner, not across the middle line (%s)" % fp)
	# The doorway and the way in: the doors' width and a body either side, the front 1.5 m of the car.
	var doorway := Rect2(Vector2(-lift.door_half - 0.3, -1.5), Vector2(lift.door_half * 2.0 + 0.6, 1.5))
	t.check(not fp.intersects(doorway), "the doorway and the way in are clear (%s)" % doorway)
	# Each half holds eight bodies (radius 0.3 m, a body's width apart) clear of the kiosk, the walls and each other.
	var r := 0.3
	for side: float in [-1.0, 1.0]:
		var fits := 0
		var x0 := r if side > 0.0 else -lift.half + r
		var x1 := lift.half - r if side > 0.0 else -r
		var z := -lift.depth + r
		while z <= -r + 1e-6:
			var x := x0
			while x <= x1 + 1e-6:
				var body := Rect2(Vector2(x - r, z - r), Vector2(2.0 * r, 2.0 * r))
				if not body.intersects(fp):
					fits += 1
				x += 2.0 * r + 0.02
			z += 2.0 * r + 0.02
		t.check(fits >= 8, "the %s half holds %d bodies clear of the kiosk (8 or more)" % ["DOWN" if side > 0.0 else "BANK", fits])
	var bank := Rect2(Vector2(-lift.half, -lift.depth), Vector2(lift.half, lift.depth))
	var share := fp.intersection(bank).get_area() / bank.get_area()
	t.check(share < 0.05, "the kiosk covers %.1f %% of the BANK half (under 5 %%)" % (share * 100.0))
	# The game's own car slots (four, the crew's spawn spots) are clear of it.
	var car := Run.car_geometry(preload("res://sim/clinic.gd").generate_clinic("la1-car", 1))
	for i in 8:
		var b := Run._car_slot(car, i)
		var l := Run.car_local(car, b.x, b.z)
		var at := Vector2(float(l[1]), -float(l[0]))
		t.check(not fp.grow(r).has_point(at), "car slot %d (%s) is clear of the kiosk" % [i, at])
	# Every screen and paper in the car stays readable: the kiosk is clear of each one and the space in front of it.
	var kiosk_box := AABB()
	var first := true
	for m: Array in LiftLook.meshes(lift):
		var n: Node = m[0]
		if ki.is_ancestor_of(n):
			kiosk_box = m[1] if first else kiosk_box.merge(m[1])
			first = false
	for rd: Array in LiftLook.readables(lift):
		if str(rd[0]) in ["FloorBank", "FloorDown"]:
			continue   # the floor's paint: the share of it covered is checked above
		t.check(not kiosk_box.intersects(rd[1]), "the kiosk is clear of %s" % rd[0])
	t.check(kiosk_box.end.y <= Lift.CAR_H + 1e-3, "the kiosk is under the ceiling (%.2f m)" % kiosk_box.end.y)
	# Its own screen faces the doors.
	var screen := ki.get_node("TerminalScreen") as Node3D
	t.check(screen.global_transform.basis.z.z > 0.99 if screen.is_inside_tree() else (ki.transform * screen.transform).basis.z.z > 0.99, "its screen faces the doors")
	lift.free()

# ---------------------------------------------------------------------------------------------
# 7. Off.

func test_with_the_flag_off_nothing_shows(t: T) -> void:
	var v := view(Vector2(1280, 720), null, card_block(&"squeak"), 4)
	t.check(not v.on, "no terminal block: the terminal is off")
	t.check(not v.panel_up(), "no panel")
	v.dry_draw()
	t.eq(v.drawn.size() + v.boxes.size(), 0, "nothing drawn")
	t.eq(v.played, [] as Array[String], "nothing played")
	t.eq(v.contract_answer(), [], "nothing answered")
	t.check(not v.key(key(KEY_K)), "K is not the terminal's")
	t.eq(v.screen()["mode"], "off", "the kiosk would show nothing (it is never made)")
	# The deal's own card is drawn as before (the terminal hides it only when on).
	var dv: DealView = v.deal_view
	t.check(not dv.hide_card, "the card's own view draws the card")
	free_view(v)
	# On (terminal=1) with nothing offered (no kind eligible, or nothing to stake): exactly as off. The block the fixed rules send from the
	# first tick, through the wire, for a whole ride: no panel, nothing drawn or played, the card's own view keeps the
	# card (client/main.gd hides it only while the panel is up), no kiosk (it is made only once something was offered),
	# no key taken, no answer sent.
	var empty := wire(Contract.make())
	t.eq([empty["offer"], empty["live"], empty["last"], empty["halted"]], [null, null, null, false], "the rules' block with nothing offered")
	var v2 := view(Vector2(1280, 720), empty, card_block(&"squeak"), 4)
	for now: float in [100.0, 110.0, 130.0, 150.0]:
		v2.update(empty, card_block(&"squeak"), "p0", ids(4), ["SAM", "JO", "AL", "MO"], names_of(4, false), null, now, 1, 1, true, false)
		v2.dry_draw()
		t.check(not v2.panel_up() and v2.drawn.is_empty() and v2.boxes.is_empty(), "%.0f s: no panel, nothing drawn" % now)
	t.check(not v2.ever_offered(), "nothing offered yet: the kiosk is never made")
	t.eq(v2.screen()["mode"], "off", "the kiosk's screen would show nothing")
	t.eq(v2.played, [] as Array[String], "nothing played (no chime, no hum)")
	t.check(not v2.humming(), "the car is not held")
	t.eq(v2.contract_answer(), [], "nothing answered")
	for code: Key in [KEY_K, KEY_J, KEY_Z, KEY_X, KEY_P]:
		t.check(not v2.key(key(code)), "%s is not the terminal's" % OS.get_keycode_string(code))
	free_view(v2)

# ---------------------------------------------------------------------------------------------
# 8. 0 and 200 ms of delay.

func _net_run(t: T, delay: float) -> void:
	var seed := "k1-net"
	var net := Transport.MemoryNetwork.new("%s:k2:%d" % [seed, int(delay * 1000.0)])
	var pids: Array[String] = ["p0", "p1"]
	var rules := PropTerminal.rules_with(["deal_", "terminal_"])
	var rec := PropTerminal.rec_table()
	var prep := func(s0: Run.RunState) -> Run.RunState:
		var s1: Run.RunState = rules.prepare(s0).copy()
		s1.terminal = Contract.make(rec)
		return s1
	var host := Host.new(net.connect_peer("host"), seed, pids, 0.0, prep, Callable(rules, "step"))
	var clients: Array[Client] = []
	var views: Array[TerminalView] = []
	for id in pids:
		var tr := net.connect_peer(id)
		for pair: Array in [["host", id], [id, "host"]]:
			net.set_link(pair[0], pair[1], Transport.LinkConfig.make(delay))
		clients.append(Client.new(tr, "host", id, 0.0))
		var v := TerminalView.new()
		v.size = Vector2(1280, 720)
		views.append(v)
	var clock: Array[float] = [0.0]
	var pressed: Array[float] = [-1.0]
	var lit_at: Array[float] = [-1.0]
	var early: Array[int] = [0, 0, 0]   # lamps ahead of the host, a moved car before the host moved it, a settle early
	var step := func(secs: float, press: bool) -> void:
		var end: float = clock[0] + secs
		while clock[0] < end:
			clock[0] += 0.025
			var g: float = clock[0]
			net.now = g
			host.update(g)
			for c in clients:
				c.receive(g)
			for i in clients.size():
				var c: Client = clients[i]
				var v: TerminalView = views[i]
				var lf := Client.LocalFrame.new()
				var me: Run.RunPlayer = null
				for p in host.state.players:
					if p.id == pids[i]:
						me = p
				lf.body = me.body if me != null else Move.Body.make(0.0, 0.0, 0, 0.0)
				if c.latest is Dictionary:
					var latest: Dictionary = c.latest
					var crew: Array[String] = []
					for row: Dictionary in latest["players"]:
						if str(row["status"]) == "ok" and bool(row.get("aboard", false)):
							crew.append(str(row["id"]))
					var hn: float = c.clock.host_time(g)
					v.update(latest.get("terminal"), latest.get("deal"), pids[i], crew, ["SAM", "JO"], {"p0": "SAM", "p1": "JO"}, null, hn,
						int(latest.get("depth", 0)), 1, str(latest.get("phase", "")) == "riding", bool(latest.get("goingUp", false)))
					# The screen against the host's own state at the snapshot's tick: never ahead of it.
					var at := host.state_at(int(latest["tick"]))
					if at != null and at.terminal != null:
						var ts: Contract.TerminalState = at.terminal
						for l: Array in v.lamps():
							var hv := int(ts.offer.votes.get(str(l[0]), 0)) if ts.offer != null else 0
							if int(l[3]) != hv:
								early[0] += 1
						if v.contract_offer() != null and not v.halted() and ts.halted:
							early[1] += 1
						if v.settle() != null and (ts.last == null or not ts.last.settled):
							early[2] += 1
					if i == 0 and press and pressed[0] < 0.0 and v.contract_offer() != null:
						v.key(key(KEY_K))
						pressed[0] = g
					if i == 0 and pressed[0] >= 0.0 and lit_at[0] < 0.0 and int(v.lamps()[0][3]) == Contract.TAKE:
						lit_at[0] = g
					var ca := v.contract_answer()
					if not ca.is_empty():
						lf.deal = [0, 0, "", 0, -1] + ca
				c.frame(g, lf)
	step.call(2.0, false)
	var s := host.state.copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		np.aboard = true
		np.body = Run.car_body(s.car, 1.0, 0.0)
		players.append(np)
	s.players = players
	s = PropTerminal.pay(s, "p0", 80.0)
	var ev: Array[Dictionary] = []
	Run._ride_down(s, players, {"p0": true, "p1": true}, s.t, ev)
	s.players = players
	host.state = s
	if not t.check(PropTerminal.offer_of(s) != null, "%d ms: the ride offers a contract" % int(delay * 1000.0)):
		return
	step.call(3.0, true)
	var tag := "%d ms" % int(delay * 1000.0)
	t.check(pressed[0] >= 0.0 and lit_at[0] > 0.0, "%s: p0's take reached the host and came back as a lamp" % tag)
	if lit_at[0] > 0.0:
		t.check(lit_at[0] - pressed[0] >= 2.0 * delay - 1e-6, "%s: the lamp lit %.3f s after the press (a round trip at least)" % [tag, lit_at[0] - pressed[0]])
	t.eq(views[0].lamps(), views[1].lamps(), "%s: both screens show the same lamps" % tag)
	step.call(70.0, false)
	t.eq(early, [0, 0, 0], "%s: no lamp, no moving car and no settle ahead of the host" % tag)
	for v in views:
		v.free()

func test_no_screen_runs_ahead_of_the_host(t: T) -> void:
	_net_run(t, 0.0)
	_net_run(t, 0.2)

# ---------------------------------------------------------------------------------------------
# 9. The sounds sit under the voice: on the Ambience and Effects buses, never through the announcer's queue.

func test_the_hum_and_the_counter_are_not_a_voice(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var crew := ids(4)
	var v := view(Vector2(1280, 720), null, null, 4)
	tree.root.add_child(v)
	v.update(term_block(&"soft", 400, crew), card_block(&"squeak"), "p0", crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 101.0, 1, 1, true, false)
	t.check(v.humming(), "held: the car hums")
	t.check(v.played.has("terminal_chime") and v.played.has("terminal_hum"), "the chime when the offer opens, then the hum: %s" % [v.played])
	for p: Node in v.get_children():
		if p is AudioStreamPlayer:
			var bus := (p as AudioStreamPlayer).bus
			t.check(bus != "Voice", "%s plays on %s, not the voice's bus" % [(p as AudioStreamPlayer).stream.resource_path.get_file() if (p as AudioStreamPlayer).stream != null else "?", bus])
	# The car moves: the hum stops.
	v.update(term_block(&"soft", 400, crew, {}, false), card_block(&"squeak"), "p0", crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 141.0, 1, 1, true, false)
	t.check(not v.humming(), "moving: the hum stops")
	# The view never speaks: it has no announcer and adds nothing to the voice's queue (client/announcer.gd).
	var src := FileAccess.get_file_as_string("res://client/terminal_view.gd")
	t.check(not src.contains("announcer.") and not src.contains("deal_say") and not src.contains("said.append"), "the terminal's view never queues a voice line")
	tree.root.remove_child(v)
	free_view(v)

# ---------------------------------------------------------------------------------------------
# 9. The kiosk's screen at a metre.

func test_the_kiosk_screen_reads_from_a_metre(t: T) -> void:
	var pitch := TerminalKiosk.SCREEN_M.x / float(TerminalKiosk.SCREEN_PX.x) * 6.0
	t.check(pitch >= 0.024, "a character is %.1f cm wide on the glass (2.4 at least, so it reads from a metre)" % (pitch * 100.0))
	t.check(TerminalKiosk.SCREEN_CHARS * 6 - 1 <= TerminalKiosk.SCREEN_PX.x - 2, "a full row fits the screen's width")
	# The rows of an offer end above the lamps.
	t.check(2 + (TerminalKiosk.SCREEN_ROWS - 2) * 9 + 7 <= TerminalKiosk.SCREEN_PX.y - 8, "an offer's five rows end above the lamps")
	t.check(2 + 7 * 10 + 5 + 4 <= TerminalKiosk.SCREEN_PX.x, "eight players' lamp pairs fit along the foot")
	var ki := TerminalKiosk.new()
	ki.build()
	var crew := ids(8)
	for card: StringName in Deal.CARDS:
		for kind: StringName in Contract.KINDS:
			var vv := view(Vector2(1280, 720), term_block(kind, 4000, crew), card_block(card), 8, "p0", true)
			var sc := vv.screen()
			free_view(vv)
			ki.show_screen(sc)
			var tb := term_block(kind, 4000, crew)
			for want: String in [str(Deal.CARD[card]["name"]), str(Contract.NAME[kind]), "PAYS %d FOR 1" % int(tb["offer"]["pay"]), "400/1000/2000"]:
				t.check(ki.screen_rows.has(want), "%s with %s: the screen shows %s whole: %s" % [card, kind, want, ki.screen_rows])
	# A pot too big for the row prints the half alone, never a cut number.
	t.eq(TerminalKiosk.stakes_text([12345, 30864, 61728]), "HALF 61728", "a six-figure pot prints its half")
	ki.free()

# ---------------------------------------------------------------------------------------------
# 10. The block as the fixed rules send it.

## Every line drawn, as one list of texts.
static func texts(v: TerminalView) -> Array[String]:
	var out: Array[String] = []
	for d: Array in v.drawn:
		out.append(str(d[0]))
	return out

func test_the_panel_prints_the_block_as_the_rules_send_it(t: T) -> void:
	var crew := ids(4)
	# The stakes are the host's: a host whose live settings set other shares sends other numbers, and the panel and the
	# kiosk print exactly those.
	var tb := term_block(&"home", 400, crew, {}, true, &"squeak")
	tb["offer"]["stakes"] = [7, 19, 43]
	var v := view(Vector2(1280, 720), tb, card_block(&"squeak"), 4, "p0", false)
	v.dry_draw()
	var tx := texts(v)
	for n: String in ["7", "19", "43"]:
		t.check(tx.has(n), "the stake %s the host sent is drawn: %s" % [n, tx])
	t.check(not tx.has("40") and not tx.has("100") and not tx.has("200"), "no stake is computed on the screen from the pot")
	t.eq(v.contract_printed(tb["offer"])[4], "STAKE 7, 19 OR 43.", "the rules' stakes line of that block")
	t.eq(v.screen()["stakes"], [7, 19, 43], "the kiosk's screen has the host's stakes")
	t.eq(TerminalKiosk.stakes_text(v.screen()["stakes"]), "7/19/43", "and prints them")
	# The record line as the rules word it, whole on one line.
	var rate: String = Contract.offer_lines(Contract.offer_of_block(tb["offer"]))[3]
	t.check(tx.has(rate), "the record line is drawn as the rules word it (%s)" % rate)
	free_view(v)
	# "NOT YET MEASURED" (or any word of measuring) never appears: every card, every kind, open, taken, passed.
	var bad := 0
	var unknown := {}
	var ki := TerminalKiosk.new()
	ki.build()
	for card: StringName in Deal.CARDS:
		for kind: StringName in Contract.KINDS:
			var blocks: Array = [term_block(kind, 400, crew, {}, true, card)]
			var a := {}
			for id in crew:
				a[id] = [Contract.TAKE, 2, "p0"]
			blocks.append(term_block(kind, 400, crew, a, false, card))
			var p := {}
			for id in crew:
				p[id] = [Contract.PASS, 0, ""]
			blocks.append(term_block(kind, 400, crew, p, false, card))
			for b: Dictionary in blocks:
				var vv := view(Vector2(960, 540), b, card_block(card), 4)
				vv.dry_draw()
				ki.show_screen(vv.screen())
				for s: String in texts(vv) + ki.screen_rows:
					if s.contains("MEASURED"):
						bad += 1
					for ch in s:
						if ch != " " and not PixelFont.known(ch) and not PixelFont.known(ch.to_upper()):
							unknown[ch] = s
				free_view(vv)
	ki.free()
	t.eq(bad, 0, "no line on the panel or the kiosk speaks of measuring")
	t.eq(unknown, {}, "every character drawn on the panel and the kiosk has a glyph in the camcorder's font (none drawn blank)")
	t.check(not FileAccess.get_file_as_string("res://client/terminal_view.gd").contains("NOT YET MEASURED") \
		and not FileAccess.get_file_as_string("res://client/terminal_kiosk.gd").contains("NOT YET MEASURED"), "neither screen file has those words")

# ---------------------------------------------------------------------------------------------
# 11. The panel reads in the time the host gives.

## The words drawn (every run of letters or digits between spaces, keys included), and of them the lamp row's names
## (each crew member's own name beside their lamps: known at a glance, never read as text).
static func drawn_words(v: TerminalView) -> Array[int]:
	var n := 0
	var names := 0
	for s: String in texts(v):
		var k := s.split(" ", false).size()
		n += k
		if LONG_NAMES.has(s) or (s.length() > 2 and s.substr(0, 1).is_valid_int() and s.substr(1, 1) == " " and LONG_NAMES.has(s.substr(2))):
			names += k
	return [n, names] as Array[int]

## A second to press a key after the last word is read.
const PRESS := 1.0

func test_every_word_on_the_panel_reads_in_the_time_given(t: T) -> void:
	var worst := {}
	var cards: Array = Deal.CARDS if not t.quick else [&"express", &"torch", &"squeak", &"second"]
	for n: int in [1, 4, 8]:
		for sz: Vector2 in [Vector2(1280, 720), SMALLEST]:
			for card: StringName in cards:
				for rec: Variant in [null, {}]:   # a long record ("COMPANY RECORD: MADE 1234 OF 9999.") and none ("NO RECORD YET.")
					for kind: StringName in Contract.KINDS:
						if n < 2 and (kind == &"stays" or kind == &"second"):
							continue   # never offered to a crew of one (sim/contract.gd eligible)
						var tb := term_block(kind, 123456, ids(n), {}, true, card, rec)
						var o: Dictionary = tb["offer"]
						var hud := busy_hud(sz, true, true, false)
						var v := view(sz, tb, card_block(card), n, "p0", true, float(o["opened"]) + 0.5)
						v.prompt = PROMPT
						v.avoid = avoid_of(hud, sz)
						var lay := v.layout(sz, v.avoid)
						v.dry_draw()
						var dw := drawn_words(v)
						var words := dw[0] - dw[1]
						var need := Deal.READ_LEAD + float(words) / Deal.read_wps(null) + PRESS
						var given := float(o["holdUntil"]) - float(o["opened"])
						var tag := "crew %d %dx%d %s+%s %s" % [n, int(sz.x), int(sz.y), card, kind, "record" if rec == null else "no record"]
						t.check(bool(lay["fits"]), "%s: the panel fits" % tag)
						if not t.check(need <= given + 1e-6, "%s: %d words drawn (and %d names by the lamps) need %.1f s to read and press; the host gives %.1f s (%s)" % [tag, words, dw[1], need, given, TerminalView.MODES[int(lay["mode"])]]):
							t.note(str(texts(v)))
						var wk := "%d %dx%d" % [n, int(sz.x), int(sz.y)]
						if not worst.has(wk) or given - need < float(worst[wk][0]):
							worst[wk] = [given - need, tag, words, need, given, TerminalView.MODES[int(lay["mode"])], dw[1]]
						# The lamp row: every one in the car has a whole name and two lamps inside the strip.
						var lamps := 0
						for d: Array in v.drawn:
							var s := str(d[0])
							if LONG_NAMES.has(s) or (s.length() > 2 and s.substr(0, 1).is_valid_int() and s.substr(1, 1) == " " and LONG_NAMES.has(s.substr(2))):
								lamps += 1
								t.check((lay["foot"] as Rect2).encloses(d[1]), "%s: lamp %s inside the strip" % [tag, s])
						t.eq(lamps, n, "%s: one whole name and its lamps a player in the car" % tag)
						free_view(v)
						hud.free()
	for wk: String in worst:
		var w: Array = worst[wk]
		t.note("tightest, crew and window %s: %s, %d words (+%d names), %.1f s to read and press of %.1f s given (%s); with the names read too %.1f s" % [wk, w[1], w[2], w[6], w[3], w[4], w[5], float(w[3]) + float(w[6]) / Deal.read_wps(null)])

# ---------------------------------------------------------------------------------------------
# 12. The keys, and who answers.

func test_the_keys_are_free_and_printed_as_prompts(t: T) -> void:
	var ours: Array[Key] = [TerminalView.KEY_TAKE, TerminalView.KEY_PASS, TerminalView.KEY_LESS, TerminalView.KEY_MORE, TerminalView.KEY_STAYS]
	# The game's polled actions (walking, sprint, creep, use): none is one of ours.
	preload("res://client/main.gd")._add_actions()
	for action: StringName in InputMap.get_actions():
		for ev: InputEvent in InputMap.action_get_events(action):
			if ev is InputEventKey:
				var code := (ev as InputEventKey).physical_keycode
				t.check(not ours.has(code), "%s is not on %s" % [action, OS.get_keycode_string(code)])
	# The controls card and every HUD prompt in the client (a key, two spaces, what it does): none is ours.
	var used := {}
	for row: Array in HudView.MENU_ROWS:
		for w in str(row[0]).split(" ", false):
			used[w] = true
	var rx := RegEx.create_from_string("\"([A-Z0-9]{1,3})  [A-Z]")
	for f in DirAccess.get_files_at("res://client"):
		if f.ends_with(".gd") and f != "terminal_view.gd":
			for m in rx.search_all(FileAccess.get_file_as_string("res://client/" + f)):
				used[m.get_string(1)] = true
	for k in ours:
		t.check(not used.has(OS.get_keycode_string(k)), "%s is no key the game prints elsewhere" % OS.get_keycode_string(k))
	t.check(used.has("L") and used.has("F"), "the scan finds the game's own prompts (L for the lamp, F to use): %s" % [used.keys()])
	# K2X: one prompt form for the card and the contract: the key, one space, what it does; the pairs apart by a comma
	# (the pixel font's wrap draws a run of spaces as one, so a gap of spaces alone ran "J PASS Z X STAKE" together).
	var px := RegEx.create_from_string("^[A-Z0-9/-]+ [A-Z][A-Z ]*$")
	for line: String in [TerminalView.KEYS_LINE, TerminalView.KEYS_CARD, TerminalView.KEYS_VOTE, TerminalView.KEYS_STAYS]:
		t.check(not line.contains("  "), "'%s' has no run of spaces (drawn as one)" % line)
		for part in line.split(", ", false):
			t.check(px.search(part) != null, "'%s' is printed as a prompt (KEY WHAT)" % part)
	t.eq(TerminalView.KEYS_CARD.substr(0, 7) + TerminalView.KEYS_LINE.substr(0, 7), "Y TAKE,K TAKE,", "the card and the contract print their keys in one form: take first, then pass")

func test_who_answers_and_who_is_told_why(t: T) -> void:
	var crew := ids(4)
	var tb := term_block(&"soft", 400, crew, {}, true, &"squeak")
	var cb := card_block(&"squeak")
	var seat: Array[String] = ["SAM", "JO", "AL", "MO"]
	# Down in the car: the panel, no keys, one line why; K does nothing; nothing is sent.
	var v := view(Vector2(1280, 720), tb, cb, 4, "p0", false)
	var others: Array[String] = ["p1", "p2", "p3"]
	v.me_status = "down"
	v.me_aboard = true
	v.update(tb, cb, "p0", others, seat, names_of(4, false), null, 101.0, 1, 1, true, false)
	t.check(v.panel_up(), "down in the car: the panel is up (the crew's answer is theirs to see)")
	var rows: Array[String] = []
	for r: Dictionary in v.contract_rows(TerminalView.ROOMY) + v.card_rows(TerminalView.ROOMY):
		rows.append(str(r.get("t", "")))
	t.check(rows.has(v.not_answering_line()) and v.not_answering_line().begins_with("YOU ARE DOWN"), "it says why: %s" % v.not_answering_line())
	t.check(not rows.has(TerminalView.KEYS_LINE), "and prints no keys")
	t.check(not v.key(key(KEY_K)), "K does nothing")
	t.eq(v.contract_answer(), [], "nothing is sent")
	t.eq(v.lamps().size(), 3, "the lamps are the three who answer")
	free_view(v)
	# Out of the car (left on a floor, out): no panel at all.
	var w := view(Vector2(1280, 720), tb, cb, 4, "p0", false)
	w.me_status = "out"
	w.me_aboard = false
	w.update(tb, cb, "p0", others, seat, names_of(4, false), null, 101.0, 1, 1, true, false)
	w.dry_draw()
	t.check(not w.panel_up() and w.drawn.is_empty(), "not aboard: no panel, nothing drawn")
	free_view(w)
	# Late: a fifth player aboard and counted by the host after the offer opened sees it as it stands and answers.
	var x := view(Vector2(1280, 720), tb, cb, 5, "p4", false)
	t.check(x.panel_up() and x.answering(), "a player who joined late and is in the car answers")
	t.check(x.key(key(KEY_K)), "K takes for them")
	t.eq(int(x.contract_answer()[1]), Contract.TAKE, "and is sent")
	t.eq(x.lamps().size(), 5, "their lamp is in the row")
	free_view(x)
	# client/main.gd: the card moves to the panel only while the panel is up, and the kiosk is made only once something
	# was offered (a ride with nothing offered is the card's alone, exactly as off).
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("deal_view.hide_card = terminal_view.panel_up()"), "main hides the deal's own card only while the panel is up")
	t.check(src.contains("if not terminal_view.on or not terminal_view.ever_offered():"), "main makes the kiosk only once something was offered")
	t.check(src.contains("terminal_view.me_status = me_status") and src.contains("terminal_view.me_aboard = me_aboard"), "main tells the view who this player is")

# ---------------------------------------------------------------------------------------------
# 13. The record: the room's own, printed as the rules word it; tests and the look seed it.

func test_the_record_is_printed_as_kept_and_tests_can_seed_it(t: T) -> void:
	# The old test-only measured table (start argument terminal_rates=test) is gone: the host reads only the record.
	t.check(not FileAccess.get_file_as_string("res://net/host_rules.gd").contains("terminal_rates"), "no terminal_rates argument in the host's rules")
	# A real ride down with no record at all offers a contract at once, at 2 for 1, with no record printed as a number.
	var s0: Run.RunState = PropTerminal.PropDeal.ride(PropTerminal.at_floor("k2r-arg", 1, 4, {}, true, 400, {}))[0]
	var o0 := PropTerminal.offer_of(s0)
	t.check(o0 != null, "no record: the first ride down still offers a contract")
	if o0 != null:
		var l0 := Contract.offer_lines(o0)
		t.eq([l0[2], l0[3]], ["PAYS 2 FOR 1.", "NO RECORD YET."], "no record: it pays 2 for 1 and says there is no record")
	# The test seed (tools/day_room.gd record, the look's "record 7 12"): every offer prints exactly that record.
	t.eq(DayRoom.even_record(0, 0), {}, "record 0 0 is no record")
	var seeded := DayRoom.even_record(7, 12)
	var s1: Run.RunState = PropTerminal.PropDeal.ride(PropTerminal.at_floor("k2r-arg", 1, 4, {}, true, 400, seeded))[0]
	var o1 := PropTerminal.offer_of(s1)
	t.check(o1 != null and Contract.offer_lines(o1)[3] == "COMPANY RECORD: MADE 7 OF 12." and o1.pay == 2, "record 7 12: the ride's offer prints it and still pays 2 for 1 (under 30 judged)")
	# The panel and the test channel show what the rules print for each record, for every kind; no percent anywhere.
	var crew := ids(4)
	for rec: Array in [[{}, "NO RECORD YET."], [seeded, "COMPANY RECORD: MADE 7 OF 12."]]:
		for kind: StringName in Contract.KINDS:
			var tb := term_block(kind, 400, crew, {}, true, &"", rec[0])
			for sz: Vector2 in [Vector2(1280, 720), SMALLEST]:
				var v := view(sz, tb, null, 4)
				v.dry_draw()
				var tx := texts(v)
				t.check(tx.has(rec[1]), "%s at %dx%d: the panel draws %s" % [kind, int(sz.x), int(sz.y), rec[1]])
				t.eq(v.screen().get("record", ""), rec[1], "%s: the test channel reads the record line" % kind)
				t.eq(v.screen().get("pays", ""), Contract.offer_lines(Contract.offer_of_block(tb["offer"]))[2].trim_suffix("."), "%s: the kiosk's pay is the rules' own line" % kind)
				for x: String in tx:
					t.check(not x.contains("%"), "%s: no percent drawn (%s)" % [kind, x])
				free_view(v)
	# The seed lives in tools/, which no export ships.
	var cfg := ConfigFile.new()
	t.eq(cfg.load("res://export_presets.cfg"), OK, "the export presets read")
	var presets := 0
	for sec in cfg.get_sections():
		if sec.begins_with("preset.") and not sec.ends_with(".options"):
			presets += 1
			t.check(str(cfg.get_value(sec, "exclude_filter", "")).contains("tools/*"), "%s (%s) leaves tools/ out" % [sec, cfg.get_value(sec, "name", "")])
	t.check(presets >= 3, "the presets were read (%d)" % presets)

# ---------------------------------------------------------------------------------------------
# 14. The settle's "why" lines (K1F): every one whole in its row at 1280x720 and 960x540, and whole on the kiosk.

## The terminal after a settled contract of `kind` with `status` and `why`, paid `paid`, and nothing offered (the ride after).
static func settled_block(kind: StringName, status: StringName, why: String, paid: int) -> Dictionary:
	var st := term_state(kind, 400, ids(4), {}, false)
	st.offer = null
	st.halted = false
	var l := Contract.Live.new()
	l.seq = 1
	l.kind = kind
	l.pay = 2
	l.stake = 1234
	l.depth = 1
	l.day = 1
	l.named = "p1" if kind == &"stays" else ""
	l.status = status
	l.why = why
	l.paid = paid
	l.at = 120.0
	l.settled = true
	st.last = l
	return wire(st)

const WHYS: Array = [[&"made", "", 2468], [&"lost", "THEY LEFT THE LIFT", -1234], [&"lost", "THEY WENT DOWN", -1234],
	[&"void", Contract.MOVED_WHY, 0], [&"void", Contract.DROP_WHY, 0], [&"void", "THE ONE NAMED DROPPED OFF", 0]]

func test_every_settle_why_fits_its_row(t: T) -> void:
	var ki := TerminalKiosk.new()
	ki.build()
	for w: Array in WHYS:
		for kind: StringName in Contract.KINDS:
			var tb := settled_block(kind, w[0], w[1], w[2])
			var who := "BARTHOLOMEW" if kind == &"stays" else ""
			var lines := Contract.settle_lines(TerminalView.live_of(tb["last"]), who)
			if w[1] != "":
				var why := str(w[1]).replace("THEY ", "BARTHOLOMEW ") if who != "" else str(w[1])
				t.check(lines.has(why + "."), "%s %s: the rules print the why %s (%s)" % [kind, w[0], why, lines])
			for sz: Vector2 in [Vector2(1280, 720), SMALLEST]:
				var tag := "%dx%d %s %s %s" % [int(sz.x), int(sz.y), kind, w[0], w[1]]
				var hud := busy_hud(sz, true, true, false)
				var v := view(sz, tb, null, 4, "p0", true, 130.0)
				v.prompt = PROMPT
				v.avoid = avoid_of(hud, sz)
				t.check(v.settle() != null and v.panel_up() and not v.halted(), "%s: the settle is up, no halt" % tag)
				var lay := v.layout(sz, v.avoid)
				t.check(bool(lay["fits"]), "%s: the panel fits" % tag)
				v.dry_draw()
				var panel: Rect2 = lay["panel"]
				var boxes: Array[Rect2] = [lay["head"], lay["card"], lay["contract"], lay["foot"]]
				var joined := " "
				for d: Array in v.drawn:
					var r: Rect2 = d[1]
					var inside := false
					for b in boxes:
						if b.size.y > 0.0 and b.grow(-1.0).encloses(r):
							inside = true
					t.check(inside and panel.encloses(r) and r.size.y >= 14.0 - 1e-6, "%s: \"%s\" at %s inside its row, the panel, at the HUD's size" % [tag, d[0], r])
					joined += str(d[0]) + " "
				# Each settle line drawn whole (a long row wraps only at a space), every word of it in order.
				for l: String in lines:
					if l == "":
						continue
					var from := 0
					var got := true
					for word in l.split(" ", false):
						var at := joined.find(" " + word + " ", from)
						if at < 0:
							got = false
							break
						from = at + 1
					t.check(got, "%s: \"%s\" drawn whole: %s" % [tag, l, joined])
				# The kiosk: every word of every line on the glass, page by page, none cut at the foot.
				var seen := ""
				for page in 4:
					var sc := v.screen()
					sc["t"] = 130.0 + page * TerminalKiosk.PAGE_S
					ki.show_screen(sc)
					t.check(ki.screen_rows.size() <= TerminalKiosk.SCREEN_ROWS, "%s: the kiosk's page fits the glass" % tag)
					seen += " " + " ".join(ki.screen_rows) + " "
				for l: String in lines:
					for word in l.split(" ", false):
						t.check(seen.contains(" " + word + " "),"%s: the kiosk shows %s of \"%s\" (%s)" % [tag, word, l, seen])
				free_view(v)
				hud.free()
	ki.free()

# ---------------------------------------------------------------------------------------------
# 15. A host's move during the halt (K1F): the block says halted false with no offer and no terminalMoved event is
#     sent; the halt lamp, the HELD row, the countdown and the hum clear on the block alone.

func test_a_host_move_clears_the_halt_on_the_block_alone(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var crew := ids(4)
	var ki := TerminalKiosk.new()
	ki.build()
	for taken: bool in [false, true]:
		var answers := {}
		if taken:
			for id in crew:
				answers[id] = [Contract.TAKE, 2, ""]
		var st := term_state(&"soft", 400, crew, answers, true, &"squeak")
		var v := view(Vector2(1280, 720), null, null, 4)
		tree.root.add_child(v)
		var nm := names_of(4, false)
		var seat: Array[String] = ["SAM", "JO", "AL", "MO"]
		v.update(wire(st), card_block(&"squeak"), "p0", crew, seat, nm, null, 102.0, 1, 1, true, false)
		var tag := "taken" if taken else "open"
		ki.show_screen(v.screen())
		t.check(v.halted() and v.humming() and ki.lamp_lit, "%s, held: the lamp is lit and the car hums" % tag)
		t.check(_has_halt_row(v), "%s, held: the strip prints the halt" % tag)
		t.check(ki.screen_rows.size() > 0 and ki.screen_rows[0].begins_with("HELD "), "%s, held: the kiosk says HELD (%s)" % [tag, ki.screen_rows])
		# The host moves the crew (Contract.moved): halted false, no offer, and no terminalMoved among the events.
		var ev: Array[Dictionary] = []
		var st2 := Contract.moved(st, 110.0, ev)
		var types := []
		for e in ev:
			types.append(str(e["type"]))
		t.check(not types.has("terminalMoved"), "%s: the move sends no terminalMoved (%s)" % [tag, types])
		var b2 := wire(st2)
		t.eq([b2["halted"], b2["offer"]], [false, null], "%s: the block after the move" % tag)
		v.update(b2, card_block(&"squeak"), "p0", crew, seat, nm, null, 110.0, 1, 1, true, false)
		var sc := v.screen()
		ki.show_screen(sc)
		t.check(not v.halted() and not v.humming(), "%s, moved: not held, no hum" % tag)
		t.check(not _has_halt_row(v), "%s, moved: no HELD FOR SELF-ASSESSMENT row and no countdown" % tag)
		t.check(not bool(sc.get("halted", false)) and not ki.lamp_lit and is_zero_approx(ki._lamp_light.light_energy), "%s, moved: the kiosk's lamp is dark (%s)" % [tag, sc])
		t.check(ki.screen_rows.is_empty() or not ki.screen_rows[0].begins_with("HELD "), "%s, moved: the kiosk no longer says HELD (%s)" % [tag, ki.screen_rows])
		if taken:
			t.eq(Array(sc.get("settle", [])), ["CONTRACT VOID: SOFT SHOES.", "THE CREW WAS MOVED.", "THE STAKE IS UNTOUCHED."], "taken, moved: the void is printed with its why")
		tree.root.remove_child(v)
		free_view(v)
	ki.free()

static func _has_halt_row(v: TerminalView) -> bool:
	for r: Variant in v.strip_rows(0):
		if r is Dictionary and str((r as Dictionary).get("t", "")) == Contract.halt_line():
			return true
	v.dry_draw()
	for s: String in texts(v):
		if s == Contract.halt_line() or s.begins_with("MOVES IN "):
			return true
	return false

# ---------------------------------------------------------------------------------------------
# 16 to 22 (K2X, the two judges' fixes).

## The terminal with `kind` open and held for crew `crew` and, on the same ride, the settle of the last contract
## (ONE STAYS, named crew[1], `status`, paid `paid`): both on the panel at once.
static func open_with_settle(kind: StringName, crew: Array[String], status: StringName, paid: int) -> Dictionary:
	var st := term_state(kind, 400, crew)
	var l := Contract.Live.new()
	l.seq = 7
	l.kind = &"stays"
	l.pay = 2
	l.stake = 20
	l.depth = 1
	l.day = 1
	l.named = crew[1]
	l.status = status
	l.why = "THEY LEFT THE LIFT" if status == &"lost" else ""
	l.paid = paid
	l.at = 99.0
	l.settled = true
	st.last = l
	return wire(st)

## 16. The contract box says what it is and the strip that there are two answers, at every size, with a settle row up.
func test_the_contract_says_what_it_is_and_that_there_are_two_answers(t: T) -> void:
	var crew := ids(8)
	for sz: Vector2 in [SMALLEST, Vector2(1280, 720), Vector2(1920, 1080)]:
		for with_settle: bool in [false, true]:
			var tb: Dictionary = open_with_settle(&"stays", crew, &"lost", -20) if with_settle else term_block(&"stays", 123456, crew)
			var hud := busy_hud(sz, true, true, false)
			var v := view(sz, tb, card_block(&"second"), 8)
			v.prompt = PROMPT
			v.avoid = avoid_of(hud, sz)
			var lay := v.layout(sz, v.avoid)
			v.dry_draw()
			var tag := "%dx%d %s (%s)" % [int(sz.x), int(sz.y), "with a settle" if with_settle else "no settle", TerminalView.MODES[int(lay["mode"])]]
			t.check(bool(lay["fits"]), "%s: the panel fits" % tag)
			var in_box := ""
			var in_strip := ""
			for d: Array in v.drawn:
				if (lay["contract"] as Rect2).encloses(d[1]):
					in_box += str(d[0]) + " "
				if (lay["foot"] as Rect2).encloses(d[1]):
					in_strip += str(d[0]) + " "
			t.check(in_box.contains(TerminalView.HEADING), "%s: the contract box is headed %s (%s)" % [tag, TerminalView.HEADING, in_box.substr(0, 60)])
			# TEXT2: no two-answers line; each box prints its own keys instead, at every size, until this player answers.
			t.check(in_box.contains(TerminalView.KEYS_LINE), "%s: the contract box prints its keys: %s" % [tag, in_box.substr(0, 200)])
			var in_card := ""
			for d: Array in v.drawn:
				if (lay["card"] as Rect2).encloses(d[1]):
					in_card += str(d[0]) + " "
			t.check(in_card.contains(TerminalView.KEYS_CARD) or in_card.contains(TerminalView.KEYS_VOTE), "%s: the card box prints its keys: %s" % [tag, in_card.substr(0, 200)])
			t.check(not in_strip.contains("TWO ANSWERS"), "%s: the strip no longer explains the two answers: %s" % [tag, in_strip.substr(0, 200)])
			if with_settle:
				# The settle is on it too: whole, or (only at the smallest window with everything up) its short form.
				t.check(in_strip.contains("CONTRACT LOST: ONE STAYS.") and in_strip.contains("20 TAKEN FROM THE DAY'S PAY."), "%s: and the settle is on it too: %s" % [tag, in_strip.substr(0, 120)])
				t.check(bool(lay["short_settle"]) or in_strip.contains("THANK YOU FOR YOUR CONFIDENCE."), "%s: with the company's word unless short" % tag)
				t.check(not bool(lay["short_settle"]) or sz == SMALLEST, "%s: the short form only at the smallest window" % tag)
				# The cost row whole where the column holds it on one line, its short form only where it does not.
				# TEXT2: one short form at every size.
				var cost := TerminalView.cost_line(tb["offer"], 1)
				t.eq(cost, TerminalView.cost_line(tb["offer"], 1, true), "%s: one cost form" % tag)
				t.check(in_box.contains(cost), "%s: the cost row (%s)" % [tag, in_box])
			free_view(v)
			hud.free()
	# TEXT2: how the crew decides moved to the controls card (start screen and Esc).
	var card_text := ""
	for row: Array in HudView.MENU_ROWS:
		card_text += " " + str(row[1])
	var on_card := card_text.contains("MAJORITY DECIDES") and card_text.contains("NO ANSWER IS A PASS")
	t.check(on_card, "the controls card says the crew decides by most and no answer is a pass")

## 17. The cost row: what the picked stake costs and wins is what the settle then pays, at pays 2, 4 and 9.
func test_the_cost_row_is_what_the_settle_pays(t: T) -> void:
	for rate: float in [0.4, 0.225, 0.05]:
		var rec := PropTerminal.rec_table({&"home": rate}, [&"home"])
		var seed := PropTerminal.seed_offering(&"home", 1, 3, {}, rec)
		if not t.check(seed != "", "rate %.3f: a seed offers EVERYONE HOME" % rate):
			continue
		var s: Run.RunState = PropTerminal.PropDeal.ride(PropTerminal.at_floor(seed, 1, 3, {}, true, 200, rec))[0]
		var o := PropTerminal.offer_of(s)
		var tb := wire(PropTerminal.term(s))
		var v := view(Vector2(1280, 720), tb, null, 3, "p0", false)
		var rows: Array[String] = []
		for share: int in [1, 2, 3]:
			rows.append(TerminalView.cost_line(tb["offer"], share))
		v._cshare = 3
		t.eq(str(v.describe()["cost"]), rows[2], "pay %d: the panel's cost row is the picked stake's" % o.pay)
		free_view(v)
		# Taken at the largest stake: the settle pays exactly the row's MADE, or takes its LOST.
		var take := {}
		for id: String in ["p0", "p1", "p2"]:
			take[id] = PropTerminal.ans(0, 0, o.seq, Contract.TAKE, 3)
		var arrived: Run.RunState = PropTerminal.ride_for(s, 150.0, take)[0]
		if not t.check(PropTerminal.term(arrived).live != null, "pay %d: live on the floor" % o.pay):
			continue
		var stake := o.stakes[2]
		t.eq(rows[2], "DAY'S PAY: +%d OR -%d" % [stake * (o.pay - 1), stake], "pay %d: the row, short (TEXT2)" % o.pay)
		var ev: Array[Dictionary] = []
		var made := Contract.leave(PropTerminal.term(arrived), {"p0": true, "p1": true, "p2": true}, arrived.t, ev)
		t.check(made.last.status == &"made" and rows[2].contains(": %+d OR" % made.last.paid), "pay %d: made, the settle pays %+d, as the row printed (%s)" % [o.pay, made.last.paid, rows[2]])
		var lost := Contract.leave(PropTerminal.term(arrived), {"p0": true, "p1": true}, arrived.t, ev)
		t.check(lost.last.status == &"lost" and rows[2].ends_with(" OR %d" % lost.last.paid), "pay %d: lost, the settle takes %d, as the row printed" % [o.pay, lost.last.paid])
		t.check(" ".join(Contract.settle_lines(made.last)).contains("%d ADDED" % made.last.paid), "pay %d: the settle's words carry the same number" % o.pay)

## 18. The lamps are told apart by a glyph as well as a colour: a tick took, a cross passed, empty has not answered.
func test_the_lamps_carry_a_glyph(t: T) -> void:
	var crew := ids(3)
	var tb := term_block(&"soft", 400, crew, {"p0": [Contract.TAKE, 1, ""], "p1": [Contract.PASS, 0, ""]})
	var cb := card_block(&"squeak", [["p0", Deal.TAKE, ""], ["p1", Deal.PASS, ""]])
	for sz: Vector2 in [SMALLEST, Vector2(1280, 720)]:
		var v := view(sz, tb, cb, 3, "p2", false)
		v.dry_draw()
		t.eq(v.glyph_names(), ["tick", "tick", "cross", "cross", "empty", "empty"], "%dx%d: the lamps' glyphs, card then contract, per player" % [int(sz.x), int(sz.y)])
		for g: Array in v.glyphs:
			t.check((str(g[1]) == "empty") == (int(g[2]) == 0), "%dx%d: a %s lamp inks %d pixels" % [int(sz.x), int(sz.y), g[1], g[2]])
		free_view(v)
	t.check(TerminalView.glyph_of(1) != TerminalView.glyph_of(2), "the tick and the cross are different shapes")

## 19. On the floor, ONE STAYS says who stays: YOU on the named player's screen, the name on the others'.
func test_the_floor_says_who_stays(t: T) -> void:
	var crew := ids(4)
	var a := {}
	for id in crew:
		a[id] = [Contract.TAKE, 2, "p1"]
	var st := term_state(&"stays", 400, crew, a)
	var ev: Array[Dictionary] = []
	st = Contract.arrive(st, 2, 1, crew, 150.0, ev)
	var b: Variant = wire(st)
	if not t.check(b["live"] is Dictionary, "ONE STAYS is live on the floor"):
		return
	var stake := int(b["live"]["stake"])
	for me: String in ["p1", "p0"]:
		for sz: Vector2 in SIZES:
			var hud := busy_hud(sz)
			var v := view(sz, null, null, 4)
			v.update(b, null, me, crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 151.0, 2, 1, false, false)
			var want := ("YOU STAY IN THE LIFT." if me == "p1" else "JO STAYS IN THE LIFT.") + " %d AT STAKE." % stake
			t.eq([v.live_text(), v.live_text2()], ["CONTRACT: ONE STAYS. HOLDING.", want], "%s at %dx%d: the floor's two lines" % [me, int(sz.x), int(sz.y)])
			v.dry_draw()
			t.check(texts(v).has(want), "%s: the second line is drawn" % me)
			var r := v.live_rect()
			for d: Array in v.drawn:
				t.check(r.encloses(d[1]), "%s: %s inside the floor box %s" % [me, d[0], r])
			for k: Rect2 in TerminalView.hud_rects(hud.fixed_rects(), sz):
				t.check(not r.intersects(k), "%dx%d: the floor lines %s are clear of %s" % [int(sz.x), int(sz.y), r, k])
			free_view(v)
			hud.free()

## 20. The settle is heard: its sound on its own player, the next offer's chime CHIME_AFTER later on another.
func test_the_settle_is_heard_before_the_chime(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var crew := ids(4)
	for status: StringName in [&"made", &"lost"]:
		var v := view(Vector2(1280, 720), null, null, 4)
		tree.root.add_child(v)
		var tb := open_with_settle(&"soft", crew, status, 20 if status == &"made" else -20)
		v.update(tb, null, "p0", crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 101.0, 1, 1, true, false)
		var want := "terminal_coins" if status == &"made" else "terminal_debit"
		t.eq(v.sound_log.size(), 1, "%s: the settle's sound alone at first (%s)" % [status, v.sound_log])
		t.check(not v.sound_log.is_empty() and v.sound_log[0][0] == want and v.sound_log[0][1] == "settle", "%s: %s on the settle's player" % [status, want])
		v.tick_sounds(1.0)
		t.eq(v.sound_log.size(), 1, "%s: no chime a second later" % status)
		v.tick_sounds(0.6)
		t.check(v.sound_log.size() == 2 and v.sound_log[1][0] == "terminal_chime" and v.sound_log[1][1] == "chime", "%s: then the chime on its own player (%s)" % [status, v.sound_log])
		if v.sound_log.size() == 2:
			t.check(float(v.sound_log[1][2]) - float(v.sound_log[0][2]) >= TerminalView.CHIME_AFTER - 1e-6, "%s: %.1f s after the settle" % [status, float(v.sound_log[1][2]) - float(v.sound_log[0][2])])
		var sp := v.sound_player("settle")
		var cp := v.sound_player("chime")
		t.check(sp != null and cp != null and sp != cp, "%s: two players, so the chime never cuts the settle off" % status)
		if sp != null and sp.stream != null:
			t.check(sp.stream.resource_path.get_file().begins_with(want), "%s: the settle's player still holds %s after the chime" % [status, want])
		tree.root.remove_child(v)
		free_view(v)
	# With no settle the chime is at once, as before.
	var w := view(Vector2(1280, 720), null, null, 4)
	w.update(term_block(&"soft", 400, crew), null, "p0", crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 101.0, 1, 1, true, false)
	t.eq(w.played, ["terminal_chime"] as Array[String], "no settle: the chime at once")
	free_view(w)

## 20b. POL3: a terminal sound is heard on its own: while the chime (or the settle's coins or debit) plays, the voice
## starts no new line, so a sound is never under the first words of the card's reading; the line follows it.
func test_no_line_starts_under_a_terminal_sound(t: T) -> void:
	for n: String in TerminalView.SOUND_SECS:
		var st: AudioStream = load(TerminalView.SFX_DIR + n + ".ogg")
		t.check(st != null and absf(st.get_length() - float(TerminalView.SOUND_SECS[n])) < 0.06, "%s: the held time is the file's length (%.2f s)" % [n, st.get_length() if st != null else -1.0])
	var crew := ids(4)
	var a: Node = StaleLines._ann("pol3-chime")
	var w := view(Vector2(1280, 720), null, null, 4)
	w.voice = a
	w.update(term_block(&"soft", 400, crew), null, "p0", crew, ["SAM", "JO", "AL", "MO"], names_of(4, false), null, 101.0, 1, 1, true, false)
	t.eq(w.played, ["terminal_chime"] as Array[String], "the offer's chime")
	a.request("wipe", 9000)
	a.update()
	t.check(a.current.is_empty(), "a line asked for with the chime does not start under it (%s)" % str(a.current.get("moment", "")))
	StaleLines._run(a, 1000)
	t.check(a.current.is_empty(), "still held 1.0 s in (the chime is 1.1 s)")
	StaleLines._run(a, 200)
	t.eq(str(a.current.get("moment", "")), "wipe", "then the line is said, in the clear")
	free_view(w)
	a.free()

## 21. While the contract is open the strip shows the crew's lead: the rules' own share and the one most named.
func test_the_strip_shows_the_crews_lead(t: T) -> void:
	var crew := ids(4)
	var nm := names_of(4, false)
	var none := view(Vector2(1280, 720), term_block(&"stays", 400, crew), null, 4, "p0", false)
	t.eq(none.crew_line(), "", "nobody has taken it: no crew line")
	free_view(none)
	var a := {"p0": [Contract.TAKE, 3, "p2"], "p1": [Contract.TAKE, 2, "p2"], "p2": [Contract.TAKE, 2, "p0"]}
	var st := term_state(&"stays", 400, crew, a)
	var b := wire(st)
	var v := view(Vector2(1280, 720), b, null, 4, "p0", false)
	var share := Contract.share_of(st.offer)
	t.eq(share, 2, "the rules lead with the second stake")
	var who := Contract.named_of(st.offer, crew)
	t.eq(v.crew_line(), "CREW: STAKE %d, %s STAYS." % [int(b["offer"]["stakes"][share - 1]), str(nm[who]).to_upper()], "the line is the rules' lead")
	var me := view(Vector2(1280, 720), b, null, 4, "p2", false)
	t.check(me.crew_line().ends_with(", YOU STAY."), "the one most named reads YOU: %s" % me.crew_line())
	v.dry_draw()
	t.check(texts(v).has(v.crew_line()), "it is drawn on the strip")
	free_view(v)
	free_view(me)
	# A tie of names is not guessed at.
	var tie := term_block(&"stays", 400, crew, {"p0": [Contract.TAKE, 1, "p1"], "p1": [Contract.TAKE, 1, "p2"]})
	var w := view(Vector2(1280, 720), tie, null, 4, "p0", false)
	t.check(w.crew_line() != "" and not w.crew_line().contains("STAY"), "a tie names nobody: %s" % w.crew_line())
	free_view(w)

## 22. The settle prints the name for THEY and the company's word after its true number.
func test_the_settle_names_and_glosses(t: T) -> void:
	var crew := ids(4)
	var v := view(Vector2(1280, 720), open_with_settle(&"soft", crew, &"lost", -20), null, 4, "p0", false)
	t.eq(Array(v.screen()["settle"]), ["CONTRACT LOST: ONE STAYS.", "JO LEFT THE LIFT.", "20 TAKEN FROM THE DAY'S PAY.", Contract.LOST_GLOSS], "a loss: the name, the true number, then the company's word")
	free_view(v)
	var m := view(Vector2(1280, 720), open_with_settle(&"soft", crew, &"made", 20), null, 4, "p0", false)
	t.eq(Array(m.screen()["settle"]), ["CONTRACT MADE: ONE STAYS.", "20 ADDED TO THE DAY'S PAY.", Contract.MADE_GLOSS], "a win: the true number, then the company's word")
	free_view(m)
	for g: String in [Contract.MADE_GLOSS, Contract.LOST_GLOSS]:
		t.check(g.split(" ").size() <= 6 and not g.contains("SAD") and not g.contains("SORRY"), "%s is short and dry" % g)

## 23 (K2X). The kiosk is noticed and belongs: as tall as a crewmate, 0.6 m wide, the company's cream and green with
## its wear painted, the plate under the screen at twice K2's letters, the stencil on the hood, and an amber pool while
## the car is held (and none otherwise).
func test_the_kiosk_is_the_companys_and_is_noticed(t: T) -> void:
	var ki := TerminalKiosk.new()
	ki.build()
	var box := AABB()
	var first := true
	var textured := 0
	var colours: Array[Color] = []
	for mi: MeshInstance3D in ki.find_children("*", "MeshInstance3D", true, false):
		if mi.name != "Body" and not str(ki.get_path_to(mi)).begins_with("Body"):
			continue
		var bb: AABB = ki._local_xf(mi) * mi.mesh.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i) as ShaderMaterial
			if m != null and m.get_shader_parameter("tex") != null:
				textured += 1
			if m != null:
				colours.append(m.get_shader_parameter("albedo"))
	t.check(absf(box.size.x - 0.60) < 0.04, "the head is about 0.60 m wide (%.2f)" % box.size.x)
	var top := 0.0
	var head_top := Vector3.ZERO
	for n: String in ["Lamp"]:
		head_top = ki._marker(ki.get_node("Body"), n)
	top = head_top.y - 0.06
	t.check(absf(top - 1.75) < 0.03, "its top is about 1.75 m (%.2f)" % top)
	t.check(textured >= 2, "its wear is painted: %d textured faces" % textured)
	var cream := false
	var green := false
	for c in colours:
		cream = cream or (absf(c.r - 0.83) < 0.03 and absf(c.g - 0.79) < 0.03 and absf(c.b - 0.64) < 0.03)
		green = green or (absf(c.r - 0.33) < 0.03 and absf(c.g - 0.42) < 0.03 and absf(c.b - 0.37) < 0.03)
	t.check(cream and green, "in the prison's cream and green (cream %s, green %s)" % [cream, green])
	var plate := ki.get_node("TerminalPlate") as MeshInstance3D
	var screen := ki.get_node("TerminalScreen") as MeshInstance3D
	var letter := TerminalKiosk.PLATE_M.x / float(TerminalKiosk.PLATE_PX.x) * 7.0
	t.check(letter >= 2.0 * 0.0168, "the plate's letters are %.1f cm tall (twice K2's 1.7 cm)" % (letter * 100.0))
	t.check(plate.position.y < screen.position.y and plate.position.y > screen.position.y - 0.3, "the plate is just under the screen (%.2f under %.2f)" % [plate.position.y, screen.position.y])
	t.eq(" ".join(TerminalKiosk.PLATE_TEXT), "YOUR CONFIDENCE IS AN ASSET.", "the plate's words")
	var sten := ki.get_node_or_null("TerminalStencil") as MeshInstance3D
	t.check(sten != null and sten.position.y > screen.position.y, "the SELF-ASSESSMENT stencil is on the hood above the screen")
	# The pool: amber, bright and wide while held, out otherwise.
	ki.show_screen({"mode": "offer", "halted": true, "t": 0.0, "lamps": []})
	t.check(ki._lamp_light.light_energy >= 1.4 and ki._lamp_light.omni_range >= 2.9, "held: an amber pool (energy %.1f, range %.1f m)" % [ki._lamp_light.light_energy, ki._lamp_light.omni_range])
	t.check(ki._lamp_light.light_color.r > ki._lamp_light.light_color.b * 2.0, "and amber")
	ki.show_screen({"mode": "offer", "halted": false, "t": 0.0, "lamps": []})
	t.check(is_zero_approx(ki._lamp_light.light_energy), "moving: no pool")
	ki.free()

## 24 (K2X follow-up, the lead). At 1280x720 with an offer and no settle the titles stand at the title size: the card's
## title and the contract's name each alone on its row at twice the HUD's size, the same words as the tight layout,
## and no row of either box crosses its border.
func test_the_titles_stand_at_1280(t: T) -> void:
	var sz := Vector2(1280, 720)
	var tight := 0
	for card: StringName in Deal.CARDS:
		for kind: StringName in Contract.KINDS:
			for n: int in [4, 8]:
				var hud := busy_hud(sz, true, true, false)
				# As in the picture that lost them: two have taken (this player's row and the crew's line), no record.
				var tb := term_block(kind, 400, ids(n), {"p0": [Contract.TAKE, 1, ""], "p1": [Contract.TAKE, 1, ""]}, true, card, {})
				var cb := card_block(card)
				var v := view(sz, tb, cb, n)
				v.prompt = PROMPT
				v.avoid = avoid_of(hud, sz)
				var lay := v.layout(sz, v.avoid)
				v.dry_draw()
				var tag := "%s+%s crew %d (%s)" % [card, kind, n, TerminalView.MODES[int(lay["mode"])]]
				var title: String = v.card_printed(cb["offer"])[1]
				var cname: String = v.contract_printed(tb["offer"])[0]
				var big := float(lay["px"]) * 2.0 * 7.0
				var got_title := false
				var got_name := false
				for d: Array in v.drawn:
					var r: Rect2 = d[1]
					if str(d[0]) == title and (lay["card"] as Rect2).encloses(r) and absf(r.size.y - big) < 0.5:
						got_title = true
					if str(d[0]) == cname and (lay["contract"] as Rect2).encloses(r) and absf(r.size.y - big) < 0.5:
						got_name = true
					var inside := false
					for part: String in ["card", "contract", "foot"]:
						if (lay[part] as Rect2).grow(-1.0).encloses(r):
							inside = true
					t.check(inside, "%s: %s at %s inside its box" % [tag, d[0], r])
				t.check(bool(lay["fits"]) and (bool(lay["titles"]) or int(lay["mode"]) != TerminalView.TIGHT), "%s: fits with its titles" % tag)
				t.check(got_title and got_name, "%s: %s and %s each alone on a row at the title size" % [tag, title, cname])
				if int(lay["mode"]) == TerminalView.TIGHT:
					tight += 1
				free_view(v)
				hud.free()
	# TEXT2: with the card drawn short, no case at 1280 needs the tight layout any more (it was among them before).
	t.eq(tight, 0, "at 1280 every case reads in the roomy or compact layout, titles and all (tight in %d)" % tight)

## 23 (POL1). ONE STAYS's line under the stakes reads in order for a first-time reader: the key, what it does (choose
## who stays in the lift), then who is chosen now: YOU for yourself, else the name. It was "P NAME WHO STAYS: YOU".
## At 1280x720 with eight long names it is one line inside the contract box, for every name P can choose.
func test_the_stays_line_reads_key_action_then_who(t: T) -> void:
	var sz := Vector2(1280, 720)
	var crew := ids(8)
	var nm := names_of(8)
	for pick: String in crew:
		var hud := busy_hud(sz, true, true, false)
		var v := view(sz, term_block(&"stays", 123456, crew), card_block(&"express"), 8)
		v.prompt = PROMPT
		v.avoid = avoid_of(hud, sz)
		v._cpick = pick
		var lay := v.layout(sz, v.avoid)
		v.dry_draw()
		var who := "YOU" if pick == "p0" else str(nm[pick])
		var line := ""
		var at := Rect2()
		var n := 0
		for d: Array in v.drawn:
			if str(d[0]).begins_with("P WHO STAYS"):
				line = str(d[0])
				at = d[1]
				n += 1
		t.eq(n, 1, "%s chosen: the line is drawn on one line (%s)" % [who, TerminalView.MODES[int(lay["mode"])]])
		t.check(line == TerminalView.stays_line(who) or line == TerminalView.stays_line(who, true), "%s chosen: key, action, who: '%s'" % [who, line])
		t.check(line == "P WHO STAYS: " + who and not line.contains("NAME WHO"), "it ends with who is chosen now: '%s'" % line)
		t.check((lay["contract"] as Rect2).grow(-1.0).encloses(at), "%s chosen: inside the contract box (%s in %s)" % [who, at, lay["contract"]])
		free_view(v)
		hud.free()

# ---------------------------------------------------------------------------------------------
# TEXT2: the panel as drawn keeps every odds figure and is short.

## The ride with the card and the terminal at 1280: the judge counted 133 words on screen before and about 70 after
## from a picture. Counted here as drawn (every word, the strip's names and clock included) the cut panel is 81 to 89
## words at the quick size and up to 93 at the default size over every card and contract; the bound is that plus two.
const PANEL_WORDS := 95

static func odds_in(text: String) -> Array[String]:
	var out: Array[String] = []
	var rx := RegEx.create_from_string("\\b(\\d+) IN (\\d+)\\b")
	for m in rx.search_all(text.to_upper()):
		out.append(m.get_string(0))
	return out

func test_the_panel_prints_every_odds_figure_and_is_short(t: T) -> void:
	var crew := ids(4)
	var most := 0
	for card: StringName in Deal.CARDS:
		for kind: StringName in Contract.KINDS:
			var tb := term_block(kind, 400, crew, {}, true, card)
			var cb := card_block(card)
			for sz: Vector2 in [Vector2(1280, 720), SMALLEST]:
				var v := view(sz, tb, cb, 4, "p0", false)
				var hud := busy_hud(sz, false, false, false)
				v.avoid = avoid_of(hud, sz)
				var lay := v.layout(sz, v.avoid)
				v.dry_draw()
				var all := ""
				var in_card := ""
				for d: Array in v.drawn:
					all += str(d[0]) + " "
					if (lay["card"] as Rect2).encloses(d[1]):
						in_card += str(d[0]) + " "
				var tag := "%s+%s at %dx%d (%s)" % [card, kind, int(sz.x), int(sz.y), TerminalView.MODES[int(lay["mode"])]]
				for f in odds_in(" ".join(v.card_printed(cb["offer"]))):
					t.check(in_card.contains(f), "%s: the card's odds %s are drawn on it (%s)" % [tag, f, in_card])
				var pays := "PAYS %d FOR 1" % int(tb["offer"]["pay"])
				t.check(all.contains(pays), "%s: the contract's %s is drawn" % [tag, pays])
				var words := all.split(" ", false).size()
				if sz.x == 1280:
					most = maxi(most, words)
					t.check(words <= PANEL_WORDS, "%s: at most %d words on the panel (%d: %s)" % [tag, PANEL_WORDS, words, all])
				free_view(v)
				hud.free()
	t.note("the most words on the panel at 1280x720: %d" % most)
