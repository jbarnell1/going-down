# TEXT2: less to read on screen, nothing a player needs lost. Proved here:
#   1. The lift's card as drawn (client/deal_view.gd short_rows and drawn_card) carries every odds figure the rules'
#      card (sim/deal.gd card_lines, which the host still times the reading by) prints, for every card and odds, and
#      draws fewer words than the rules' card; double or nothing keeps its odds row.
#   2. The deal card alone on screen (the terminal off) stays under the judge's figure: at most CARD_ALONE_WORDS.
#   3. The slot plate (sim/recreation.gd plate_rows) carries every odds figure of every machine: each line's chance,
#      its pay, the total, the return; the Payroll's plate is 11 rows. G3B: a plate that carries its own rows (TWENTY-ONE,
#      where the player's own choices change the odds, so the chance printed is the live bust chance as they choose)
#      prints its return and stakes but not a chance per result; it is six rows. The slot and the wheel carry no rows of
#      their own and are held to every line's chance.
#   4. The voice's caption is not drawn while the card or the down ring already says it (Hud.strip_caption), and the
#      rest of a caption stays.
#   5. The controls card (start screen and Esc) says what the lift deal is and how the crew decides.
#   6. No Playroom hide line names the distance at which ticking makes the resident look.
extends RefCounted

const T = preload("res://tests/t.gd")
const Deal = preload("res://sim/deal.gd")
const Recreation = preload("res://sim/recreation.gd")
const DealView = preload("res://client/deal_view.gd")
const HudView = preload("res://client/hud.gd")
const HideView = preload("res://client/hide_view.gd")
const StartScreen = preload("res://client/start_screen.gd")

## The judge's after figure for the deal card alone (44 words with the caption), with a small margin.
const CARD_ALONE_WORDS := 50

## Every "N IN M" in `text` (upper case).
static func odds_in(text: String) -> Array[String]:
	var out: Array[String] = []
	var rx := RegEx.create_from_string("\\b(\\d+) IN (\\d+)\\b")
	for m in rx.search_all(text.to_upper()):
		out.append(m.get_string(0))
	return out

static func names(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append(["ANN", "BO", "CY", "DEE"][i])
	return out

func test_the_drawn_card_keeps_every_odds_figure(t: T) -> void:
	var seen := 0
	for card: StringName in Deal.CARDS:
		for n in range(1, Deal.TWELFTHS):
			for carrier: String in ["", "ANN"]:
				var rules := " ".join(Deal.card_lines(null, card, n, names(4), carrier))
				var drawn := " ".join(DealView.short_rows(null, card, n, names(4), carrier))
				var want := odds_in(rules)
				t.check(want.size() >= 2, "%s at %d: the rules' card prints its odds (%s)" % [card, n, want])
				for f in want:
					seen += 1
					t.check(drawn.contains(f), "%s at %d in 12: the drawn card prints %s (%s)" % [card, n, f, drawn])
				t.check(drawn.split(" ", false).size() < rules.split(" ", false).size(), "%s: fewer words drawn than timed" % card)
				# What each side does keeps its numbers (X1.5, 10 S ...).
				var rxn := RegEx.create_from_string("X[0-9.]+|\\b[0-9]+-SECOND|\\b[0-9]+ S\\b")
				for m in rxn.search_all(rules.substr(rules.find("IF IT WINS"))):
					var v := m.get_string(0).replace("-SECOND", " S")
					t.check(drawn.contains(v), "%s: the face's number %s is drawn (%s)" % [card, v, drawn])
	t.check(seen > 100, "every card at every odds was checked (%d figures)" % seen)
	# Double or nothing keeps the rules' odds row whole.
	for card: StringName in Deal.CARDS:
		var dl := DealView.short_double(card, 3, true, "ANN")
		t.eq(dl[3], Deal.odds_line(card, 3).to_upper(), "%s: double or nothing prints the rules' odds" % card)

func test_the_deal_card_alone_is_short(t: T) -> void:
	for card: StringName in Deal.CARDS:
		var b := {"live": true, "depth": 1, "day": 1, "secondBy": "", "secondAt": -1.0, "active": [],
			"offer": {"seq": 1, "card": Deal.CARDS.find(card), "n": Deal.odds_of(null, card), "opened": 100.0, "closes": 160.0, "from": 1,
				"state": 0, "carrier": "", "roll": 0, "outcome": 0, "votes": [], "dbl": [-1, 0, 0, 0, 0]}}
		var v := DealView.new()
		var crew: Array[String] = ["p0", "p1", "p2", "p3"]
		v.update(Deal.dec(JSON.parse_string(JSON.stringify(Deal.enc(b)))), "p0", crew, {"p0": "Ann", "p1": "Bo", "p2": "Cy", "p3": "Dee"}, null, 101.0, 1, 1, true)
		var d := v.drawn_card()
		var words := " ".join(d).split(" ", false).size()
		t.note("%s: %d words drawn" % [card, words])
		# A card the crew picks for also lists the crew's numbers and names (two words a crewmate).
		var limit := CARD_ALONE_WORDS + (2 * crew.size() if Deal.CARD[card]["who"] == Deal.WHO_VOTE else 0)
		t.check(words <= limit, "%s: the card alone is at most %d words (%d: %s)" % [card, limit, words, d])
		var want := odds_in(" ".join(Deal.card_lines(null, card, Deal.odds_of(null, card), names(4))))
		for f in want:
			t.check(" ".join(d).contains(f), "%s: the card on screen prints %s" % [card, f])
		t.check(" ".join(d).contains("N PASS"), "%s: the keys are on it" % card)
		t.check(" ".join(d).contains("CAR IN 59 S"), "%s: the seconds to the car are on it: %s" % [card, d])
		v.free()

func test_the_slot_plate_keeps_every_odds_figure(t: T) -> void:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/recreation.json"))
	var machines: Dictionary = cfg["machines"] if cfg.has("machines") else {}
	var checked := 0
	for id: String in machines:
		var plate := Recreation.plate_of(StringName(id))
		if plate.is_empty():
			continue
		var rows := Recreation.plate_rows(plate)
		var text := "\n".join(rows)
		var table := not Recreation.plate_table(plate).is_empty()
		var own := plate.get("rows") is Array
		if own:
			t.eq(rows.size(), 6, "%s: a plate with its own rows is six rows: %s" % [id, rows])
		for l: Dictionary in plate.get("lines", []):
			# G4: a bets plate's rest line (what a bet loses to otherwise) is never printed; every printed line is checked.
			if bool(l.get("rest", false)) or own:
				continue
			checked += 1
			if table:
				var found := false
				for r in rows:
					var parts := r.split(" ", false)
					if r.begins_with(str(l.get("short", l["text"]))) and parts.size() >= 2 and parts[parts.size() - 2] == str(int(l["in"][0])) and parts[parts.size() - 1] == str(int(Recreation.Ask.pays_of(l)[0]) if int(Recreation.Ask.pays_of(l)[0]) > 0 else 0):
						found = true
				t.check(found, "%s: %s's chance %d and pay are on the plate (%s)" % [id, l["text"], int(l["in"][0]), rows])
				t.check(text.contains("IN %d" % int(l["in"][1])), "%s: the total IN %d is on the plate" % [id, int(l["in"][1])])
			else:
				t.check(text.contains(Recreation.chance_text(l["in"])), "%s: %s's chance is on the plate" % [id, l["text"]])
		t.check(text.contains("RETURNS %d IN 100" % int(plate.get("returns", 0))), "%s: the return is on the plate (%s)" % [id, rows])
		t.check(int(plate.get("returns", 0)) > 0, "%s: the plate has a return" % id)
		for v: Variant in plate.get("stakes", []):
			t.check(text.contains(str(int(v))), "%s: the stake %d is on the plate" % [id, int(v)])
		if id == "payroll":
			t.eq(rows.size(), 11, "the Payroll's plate is 11 rows (was 15): %s" % [rows])
	t.check(checked >= 6, "the machines' lines were checked (%d)" % checked)
	# The slot and the wheel carry no rows of their own: every line of theirs above was checked for its chance.
	for id: StringName in [&"payroll", &"wheel"]:
		t.check(not Recreation.plate_of(id).has("rows"), "%s's plate prints its own chances, held to the rule" % id)

func test_a_caption_said_by_the_card_or_ring_is_not_drawn(t: T) -> void:
	var read := Deal.read_line(&"second")
	t.eq(HudView.strip_caption(read, [read]), "", "the card's reading is not drawn while the card is up")
	t.eq(HudView.strip_caption("Hello.\n" + read, [read.to_upper()]), "Hello.", "another line in the caption stays")
	t.eq(HudView.strip_caption(read, []), read, "nothing said by the card: the caption is whole")
	t.eq(HudView.strip_caption("You are down. A friend must hold F beside you.", ["You are down. A friend must hold F beside you."]), "", "the down hint under the ring")
	# The card's lines are collected as they are said, and cleared for the next card.
	var v := DealView.new()
	var b := {"live": true, "depth": 1, "day": 1, "secondBy": "", "secondAt": -1.0, "active": [],
		"offer": {"seq": 1, "card": Deal.CARDS.find(&"second"), "n": 6, "opened": 100.0, "closes": 160.0, "from": 1,
			"state": 0, "carrier": "", "roll": 0, "outcome": 0, "votes": [], "dbl": [-1, 0, 0, 0, 0]}}
	var crew: Array[String] = ["p0"]
	v.update(Deal.dec(JSON.parse_string(JSON.stringify(Deal.enc(b)))), "p0", crew, {"p0": "Ann"}, null, 101.0, 1, 1, true)
	t.check(v.card_up() and v.card_said.has(read), "the card is up and its reading is the line to keep off the caption: %s" % [v.card_said])
	t.check(v.said.has(read), "the voice still says it: %s" % [v.said])
	v.update(Deal.dec(JSON.parse_string(JSON.stringify(Deal.enc(b)))), "p0", crew, {"p0": "Ann"}, null, 101.0, 1, 1, false)
	t.check(not v.card_up(), "on the floor the card is down, so the caption draws again")
	v.free()

## FT1: on the Esc list only: the card before a first run keeps to what the first floor needs.
func test_the_controls_card_explains_the_lift_deal(t: T) -> void:
	for rows: Array in [HudView.MENU_ROWS]:
		var all := ""
		for row: Array in rows:
			all += " %s %s" % [row[0], row[1]]
		t.check(all.contains("LIFT DEAL") and all.contains("MAJORITY DECIDES") and all.contains("NO ANSWER IS A PASS"), "the controls card says what the lift deal is and how the crew decides: %s" % all)
	t.check(not str(StartScreen.CARD_ROWS).contains("DEAL"), "the start screen's card leaves it to the Esc list")

## FT1: one word for money: CREDITS, with no other name for the purse beside it.
## TX2: the skill window and the Recreation Room too; there a result still says where the credits went ("INTO YOUR
## SAVINGS"), and that is the only other name.
func test_money_has_one_name(t: T) -> void:
	for f: String in ["main", "hud", "shop_view", "start_screen", "skills_view", "recreation/rec_view", "recreation/twenty_one_view"]:
		for line in FileAccess.get_file_as_string("res://client/%s.gd" % f).split("\n"):
			if line.strip_edges().begins_with("#") or not line.contains("\""):
				continue
			var said := line.replace("INTO YOUR SAVINGS", "").replace("BACK TO SAVINGS", "").replace("NO_DOUBLE_SAVINGS", "")
			for other: String in ["PRACTICE CREDITS", "SPENDABLE", "WALLET", "SAVINGS"] + ([" SAVED"] if f.begins_with("recreation/") else []):
				t.check(not said.contains(other), "client/%s.gd: %s" % [f, line.strip_edges().left(90)])

func test_no_hide_line_names_the_ticking_distance(t: T) -> void:
	t.eq(HideView.ticking_note(true, true, false, false), "", "far from it: nothing")
	t.eq(HideView.ticking_note(true, true, true, false), "LOWER IT. (E)", "near it: what to do now")
	var src := FileAccess.get_file_as_string("res://client/hide_view.gd")
	t.check(not src.contains("WITHIN 5 M") and not src.contains("MAKES IT LOOK IN"), "the hide view names no distance and no effect")
