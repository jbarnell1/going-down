# PT4-LIFT, one voice at a time (the owner's playtest: "the challenge played in the elevator has two voices playing over
# it"; earlier: "in game one sound doesn't come over another"). client/announcer.gd speaks on four players (the queue's,
# the count's line, the count's number, a clip); at most one may speak at any moment. Proved here, with the announcer's
# test clock:
#   1. The ride down with a card: the card's reading is the only voice, the ride's line is not said over it (or at
#      all: the reading stands in for it), and the subtitle is the reading alone.
#   2. How it went waits for the reading to end, keeps the carrier's name in its caption, and plays its recording.
#   3. The night's first ride (the day's hint) and a card: one after the other, the card first.
#   4. A count line stops the queue's line, which is said again from its start; a number is not voiced over a line.
#   5. A soak: thousands of random requests, hints, deal lines, count lines, numbers and hushes on several places and
#      seeds; never two voices at once.
extends RefCounted

const T = preload("res://tests/t.gd")
const AnnouncerScript = preload("res://client/announcer.gd")
const Deal = preload("res://sim/deal.gd")

static func _ann(seed_text: String, place := "clinic") -> Node:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json"))
	var a: Node = AnnouncerScript.new()
	a.fake = true
	a.persist = false
	a.clock_ms = 0
	a.my_id = "ann"
	a.place = place
	a._rng.seed = hash(seed_text)
	a.use_manifest(m if m is Dictionary else {})
	a.start_run(true, "night-" + seed_text)
	a.queue.clear()
	a.clock_ms = 20000
	a.update()
	return a

## Steps the clock `ms` in 50 ms frames as client/main.gd does (update, then the subtitle); returns the most voices
## heard at once and appends every subtitle seen to `subs`.
static func _run(a: Node, ms: int, subs: Array = []) -> int:
	var most := 0
	var end: int = a.clock_ms + ms
	while a.clock_ms < end:
		a.clock_ms += 50
		a.update()
		var s: String = a.shown()
		if s != "" and (subs.is_empty() or subs[-1] != s):
			subs.append(s)
		most = maxi(most, int(a.voices()))
	return most

## The frame the car leaves with a card, in client/main.gd's order: the events, update, the deal view's lines.
static func _ride_with_card(a: Node, card: StringName, events: Array = []) -> void:
	var ev: Array = [{"type": "carLeft", "t": 1.0, "reason": "ride"}, {"type": "dealOffered", "t": 1.0, "seq": 1, "card": String(card), "closes": 30.0}]
	ev.append_array(events)
	a.on_events(ev)
	a.update()
	a.deal_say(Deal.read_line(card))
	a.shown()

func test_the_card_reading_is_the_only_voice_on_the_ride(t: T) -> void:
	for card in Deal.CARDS:
		var a := _ann("ov-ride-%s" % card)
		_ride_with_card(a, card)
		var subs: Array = []
		var most := _run(a, 15000, subs)
		t.eq(most, 1, "%s: one voice at a time" % card)
		var said: Array = a.history.map(func(h: Dictionary) -> String: return str(h["id"]))
		t.eq(said, ["deal_offer_%s" % card], "%s: the card's reading is what is said on the ride: %s" % [card, str(said)])
		t.check(not subs.is_empty() and subs.all(func(s: String) -> bool: return s == Deal.read_line(card)), "%s: the subtitle is the reading alone: %s" % [card, str(subs)])
		t.check(a.clips.any(func(c: Dictionary) -> bool: return str(c["id"]) == "deal_offer_%s" % card and bool(c["found"])), "%s: its recording is in the game" % card)
		a.free()
	# A ride with no card still says the ride's line.
	var b := _ann("ov-ride-plain")
	b.on_events([{"type": "carLeft", "t": 1.0, "reason": "ride"}])
	_run(b, 8000)
	t.check(b.history.size() == 1 and str(b.history[0]["moment"]) == "ride", "no card: the ride's line, as before (%s)" % str(b.history))
	b.free()

func test_how_it_went_waits_for_the_reading(t: T) -> void:
	var a := _ann("ov-out")
	_ride_with_card(a, &"squeak")
	_run(a, 1000)
	# The crew takes it while the reading is still being said.
	var outcome := Deal.outcome_line(&"hazard", "Ann")
	a.deal_say(outcome)
	var subs: Array = []
	var most := _run(a, 20000, subs)
	t.eq(most, 1, "one voice at a time")
	t.eq(a.history.map(func(h: Dictionary) -> String: return str(h["id"])), ["deal_offer_squeak", "deal_out_hazard"], "the reading, then how it went")
	if a.history.size() == 2:
		t.check(int(a.history[1]["at"]) >= int(a.history[0]["end"]), "how it went starts after the reading ends (%d, %d)" % [int(a.history[1]["at"]), int(a.history[0]["end"])])
	t.check(subs.has(outcome), "its caption keeps the carrier's name: %s" % str(subs))
	a.free()

func test_the_days_hint_and_a_card_take_turns(t: T) -> void:
	var a := _ann("ov-day")
	a.days_on = true
	a.day_lock_on = true
	_ride_with_card(a, &"dark")
	var most := _run(a, 30000)
	t.eq(most, 1, "one voice at a time")
	var said: Array = a.history.map(func(h: Dictionary) -> String: return str(h["moment"]))
	t.check(not said.is_empty() and said[0] == "deal_offer", "the card is read first: %s" % str(said))
	t.check(not said.has("ride"), "the ride's line is not said with a card: %s" % str(said))
	a.free()

func test_a_count_line_takes_the_floor(t: T) -> void:
	var a := _ann("ov-count", "playroom")
	a.request("called", 9000)
	_run(a, 600)
	var first: String = str(a.current.get("id", ""))
	t.check(first.begins_with("called"), "a line is speaking (%s)" % first)
	a.say_count("found", "FOUND YOU, BOB!", 2000)
	t.eq(int(a.voices()), 1, "the count's line stops it at once")
	t.check(a.current.is_empty(), "the queue's line has stopped")
	var most := _run(a, 12000)
	t.eq(most, 1, "one voice at a time after")
	var again: Array = a.history.filter(func(h: Dictionary) -> bool: return str(h["id"]) == first)
	t.eq(again.size(), 2, "the stopped line is said again from its start")
	# A number is not voiced over a line; its caption still shows.
	a.request("called", 9000)
	_run(a, 600)
	a.say_count("number", "7.", 1000, 7, 10)
	t.eq(int(a.voices()), 1, "a number waits silently while a line speaks")
	t.eq(str(a.caption), "7.", "and its caption shows")
	a.free()

func test_never_two_voices_at_once(t: T) -> void:
	var moments := ["called", "arrived", "doors", "quota", "taken", "ride", "left", "bell", "banked", "blackout", "lights"]
	var hints := ["hint_job", "hint_listen", "hint_board", "hint_vote", "hint_new_floor"]
	var seeds := 6 if t.quick else 24
	var steps := 600 if t.quick else 2000
	for k in seeds:
		var place: String = ["clinic", "playroom", "annex", "reactor"][k % 4]
		var a := _ann("ov-soak-%d" % k, place)
		var rng := RandomNumberGenerator.new()
		rng.seed = 9000 + k
		var worst := 0
		var worst_at := -1
		for i in steps:
			var roll := rng.randi_range(0, 99)
			if roll < 6:
				a.request(moments[rng.randi_range(0, moments.size() - 1)], 9000)
			elif roll < 9:
				a.hint(hints[rng.randi_range(0, hints.size() - 1)])
			elif roll < 12:
				var card: StringName = Deal.CARDS[rng.randi_range(0, Deal.CARDS.size() - 1)]
				_ride_with_card(a, card)
			elif roll < 14:
				a.deal_say(Deal.outcome_line(&"squeak", "Bob"))
			elif roll < 17:
				a.say_count(["hide", "found", "done", "search"][rng.randi_range(0, 3)], "LINE.", 1500)
			elif roll < 25:
				a.say_count("number", "%d." % (i % 10), 1000, i % 10, 10)
			elif roll < 26:
				a.request("called", 9000)
				a.clock_ms += 700
				a.update()
				a.hush()
			elif roll < 27:
				a.no_power_said()
			var n := _run(a, rng.randi_range(1, 8) * 50)
			if n > worst:
				worst = n
				worst_at = i
		t.check(worst <= 1, "%s, seed %d: never two voices at once (most %d, at step %d)" % [place, k, worst, worst_at])
		t.check(a.history.size() > 5, "%s, seed %d: and lines were said (%d)" % [place, k, a.history.size()])
		a.free()

## The case prop_hints' nights found at 200 nights: "Found you" is speaking, the count's number falls due under it,
## and a hint and a line wait in the queue. The number is not voiced over the count line, nor later (the count keeps
## its beat: a number is said on time or not at all); its caption shows. Nothing in the queue starts until the count
## line ends, and then one at a time. The next number, with nothing else speaking, is voiced.
func test_a_number_under_a_count_line_is_not_voiced(t: T) -> void:
	var a := _ann("ov-number-under-found", "playroom")
	a.count_ctx = {"phase": "seek", "left": 31.0, "len": 40, "last": false}
	a.say_count("found", "FOUND YOU, BOB!", 2000)
	var found_until := int(a._fake_until["count"])
	t.check(a._busy("count"), "the count line speaks")
	_run(a, 400)
	a.say_count("number", "30.", 950, 30, 40)
	var said: Dictionary = a.said_count[-1]
	t.eq(int(a.voices()), 1, "a number due under a count line: still one voice")
	t.check(not bool(said.get("voiced", true)), "the number is not voiced over the count line (%s)" % str(said))
	t.eq(str(a.caption), "30.", "its caption shows")
	a.hint("hint_down_you")
	a.request("taken", 9000)
	var most := 0
	while a.clock_ms < found_until + 12000:
		a.clock_ms += 50
		a.update()
		most = maxi(most, int(a.voices()))
		t.check(not a._busy("number"), "the dropped number is never voiced late (at %d)" % a.clock_ms)
		if a.clock_ms < found_until:
			t.check(a.current.is_empty(), "nothing in the queue starts under the count line (at %d: %s)" % [a.clock_ms, str(a.current.get("id", ""))])
	t.eq(most, 1, "one voice at a time")
	t.check(a.history.any(func(h: Dictionary) -> bool: return str(h["moment"]) == "taken" and int(h["at"]) >= found_until), "the waiting line is said after the count line (%s)" % str(a.history))
	# With nothing speaking, the next number is voiced on its beat.
	_run(a, 20000)
	a.count_ctx = {"phase": "seek", "left": 20.5, "len": 40, "last": false}
	a.say_count("number", "20.", 950, 20, 40)
	t.check(bool(a.said_count[-1].get("voiced", false)) and a._busy("number"), "a number with nothing else speaking is voiced")
	t.eq(int(a.voices()), 1, "and it is the only voice")
	a.free()

# K2X: with the lift terminal on, the card's reading closes with its offer (client/main.gd calls drop_deal_offer when
# the panel's card is decided or the panel closes): no caption of the reading beside the card's answer.
func test_the_reading_closes_with_the_terminals_card(t: T) -> void:
	var a := _ann("ov-k2x")
	_ride_with_card(a, &"squeak")
	_run(a, 500)
	t.eq(a.shown(), Deal.read_line(&"squeak"), "the reading is being said")
	a.drop_deal_offer()
	a.deal_say(Deal.passed_line())
	var subs: Array = []
	_run(a, 3000, subs)
	t.check(not subs.has(Deal.read_line(&"squeak")), "after the card is decided the reading's caption is gone: %s" % [subs])
	t.check(subs.has(Deal.passed_line()), "and the answer is said: %s" % [subs])
	a.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("if terminal_view.on:") and src.contains("announcer.drop_deal_offer()"), "main closes the reading only with the terminal on")
