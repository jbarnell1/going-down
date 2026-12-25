# HN1: the host writes what is the same for everybody once a step (net/world_text.gd) and most numbers a shorter way
# (net/jsjson.gd _quick). Every player must still get exactly the bytes they got before. The real room is run on every kind
# of floor, with one, four and eight players, somebody down, somebody late, somebody who left and somebody with a false
# sight, and each message is compared with the old way of writing it (tests/host_texts.gd).
extends RefCounted

const T = preload("res://tests/t.gd")
const Texts = preload("res://tests/host_texts.gd")
const WorldText = preload("res://net/world_text.gd")
const Protocol = preload("res://net/protocol.gd")
const JsJson = preload("res://net/jsjson.gd")
const HostRules = preload("res://net/host_rules.gd")
const Session = preload("res://net/session.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Split = preload("res://sim/split.gd")
const Findables = preload("res://sim/findables.gd")
const Rng = preload("res://sim/rng.gd")

const SWITCHES := ["skeletons", "hoist", "engine_solid"]

## What the messages of a test had in them, so that no kind of player can quietly be missing.
var _met := {}

func _with_switches(play: Callable) -> void:
	var deck := Session.deck
	var on: Array[String] = HostRules.test_on.duplicate()
	for sw: String in SWITCHES:
		if not HostRules.test_on.has(sw):
			HostRules.test_on.append(sw)
	_met = {}
	play.call()
	HostRules.test_on.assign(on)
	Session.deck = deck

## One step, and every player's message as the old way writes it.
func _step(t: T, g: Texts.Crew, what: String) -> void:
	g.door.snaps = {}
	g.step()
	var h := g.host()
	var want := Texts.old_send(h, h.host_time(g.now))
	t.check(g.door.snaps.size() == want.size() and not want.is_empty(), "%s: %d messages for %d players" % [what, g.door.snaps.size(), want.size()])
	for id: String in want:
		var got := str(g.door.snaps.get(id, ""))
		if got != want[id]:
			var i := 0
			while i < mini(got.length(), str(want[id]).length()) and got[i] == str(want[id])[i]:
				i += 1
			t.check(false, "%s, tick %d, player %s: \"%s\" where it was \"%s\"" % [what, h.tick, id, got.substr(maxi(0, i - 40), 90), str(want[id]).substr(maxi(0, i - 40), 90)])
			return
		_meet("texts")
		var hp: Texts.Host.HostPlayer = h._players[id]
		if not hp.in_run:
			_meet("waiting")
		if h.state.down.has(id):
			_meet("down")
		if h._own_blocks(hp).has("nerve"):
			_meet("nerve")
		if not (h._own_blocks(hp).get("split", {}) as Dictionary).get("sights", []).is_empty():
			_meet("sight")
	_meet(str(h.state.plan.place) if h._ward_review == null else "ward")

func _meet(what: String) -> void:
	_met[what] = int(_met.get(what, 0)) + 1

func _row(h: Texts.Host, id: String) -> Run.RunPlayer:
	for p in h.state.players:
		if p.id == id:
			return p
	return null

func _run(t: T, g: Texts.Crew, steps: int, what: String) -> void:
	for _i in steps:
		_step(t, g, what)
		if not t.failures.is_empty():
			return

func test_every_floor_and_crew_gets_the_same_bytes(t: T) -> void:
	_with_switches(func() -> void:
		# The prison, the Clinic, the Annex, the Playroom, the Arboretum, the Hanging Ward, the Reactor, the second round.
		for depth: int in [0, 1, 3, 4, 5, 6, 7, 8]:
			# The quick set: eight on every floor, and one or four in turns. The full run: all three on all of them.
			for n: int in ([8, 1 if depth % 2 == 0 else 4] if t.quick else [1, 4, 8]):
				var g := Texts.Crew.new("same-%d" % depth, n, depth)
				_run(t, g, (40 if n == 4 else 10) if t.quick else 200, "floor %d with %d" % [depth, n])
				t.eq(g.host().state.depth, depth, "the crew is on the floor asked for")
				g.close()
		for place: String in ["prison", "clinic", "annex", "playroom", "arboretum", "ward", "reactor", "nerve"]:
			t.check(_met.has(place), "nothing was compared of: %s (%s)" % [place, _met]))

func test_down_late_gone_and_seeing_things(t: T) -> void:
	_with_switches(func() -> void:
		for n: int in [4, 7]:
			var g := Texts.Crew.new("odd-%d" % n, n, 3)
			var h := g.host()
			_run(t, g, 10, "a crew of %d" % n)
			# Out of the lift: nobody sees things in it.
			for _i in 600:
				g.step()
				if not _row(h, "c1").aboard and not _row(h, "c3").aboard:
					break
			# Somebody comes while the crew is out: they watch until the next stop.
			var late := g.join()
			g.ready(late)
			_run(t, g, 12, "with somebody late")
			t.check(not g.in_run(late), "the late one is not in the run yet")
			# Somebody down, by the run's own rule.
			var s := h.state.copy()
			s.down = s.down.duplicate()
			s.players = s.players.duplicate()
			for i in s.players.size():
				if s.players[i].id == "c2":
					s.players[i] = s.players[i].copy()
					s.players[i].status = &"down"
			var d := Run.Downed.new()
			d.id = "c2"
			d.at = s.t
			d.until = s.t + 20.0
			s.down["c2"] = d
			h.state = s
			_run(t, g, 12, "with somebody down")
			# False sights, for one player only and two for another.
			for who: String in ["c1", "c3", "c3"]:
				var sp := (h.state.split as Split.SplitState).copy()
				var at := h._players[who].body as Move.Body
				sp.seq += 1
				sp.sights.append({"id": sp.seq, "for": who, "kind": "exit", "x": at.x + 5.123456, "y": at.y, "z": at.z + 0.1 / 3.0, "level": at.level,
					"yaw": 1.0 / 3.0, "who": "", "from": h.state.t, "until": h.state.t + 30.0, "gone": -1.0})
				var s2 := h.state.copy()
				s2.split = sp
				h.state = s2
				_run(t, g, 4, "with a false sight")
			# Somebody goes.
			g.leave(g.players[2])
			_run(t, g, 12, "with somebody gone")
			g.close()
		for who: String in ["waiting", "down", "sight", "nerve"]:
			t.check(_met.has(who), "nobody was compared who is: %s (%s)" % [who, _met]))

## Blocks before, between and after the private ones, none at all, and one the cut text does not know.
func test_the_pieces_go_together_in_the_worlds_order(t: T) -> void:
	_with_switches(func() -> void:
		var g := Texts.Crew.new("pieces", 2, 1)
		_run(t, g, 25, "two")
		var full := g.host().world()
		var bare := {}
		for k: String in ["tick", "ht", "phase", "depth", "timer", "floorsAway", "bellLeft", "holdLeft", "held", "blink", "orderly", "players", "crew", "floor", "summary"]:
			bare[k] = full[k]
		var extras := {"leaps": true, "tenant": {"at": 12.34567, "len": 1.0 / 3.0}, "skills": {"c1": 2}, "lamps": [], "flares": [], "mic": ["c1", "a\"b"]}
		var nerve := Run.Nerve.view(38.123456)
		var split := {"e": 0.123456, "calm": true, "sights": [{"id": 1, "kind": "face", "who": "c\n2", "x": 1.0, "y": 0.0, "z": -2.5, "level": 0, "yaw": 0.1, "from": 1.0, "until": 9.0, "gone": -1.0}]}
		var owns := [{}, {"nerve": nerve}, {"split": split}, {"nerve": nerve, "split": split}, {"cycle": 3, "nerve": nerve}]
		var worlds: Array = [full, bare]
		for k: String in extras:
			var w := bare.duplicate()
			w[k] = extras[k]
			worlds.append(w)
			var all := (worlds[1] as Dictionary).duplicate()
			all.merge(extras)
			worlds.append(all)
		for i in worlds.size():
			var texts := WorldText.new(worlds[i])
			# Asked for twice and in turns: what one player was given is never left in the next one's.
			for j in owns.size() * 2:
				var own: Dictionary = owns[(j * 3) % owns.size()]
				var w: Dictionary = (worlds[i] as Dictionary).duplicate()
				w.merge(own, true)
				t.eq(texts.text(own), Texts.old_text(Protocol.enc_world(w)), "world %d with %s" % [i, own.keys()])
		g.close())

## What can be searched on a floor is worked out behind the shut doors, so the step that opens them is not the long one.
func test_the_floor_is_laid_out_before_the_doors_open(t: T) -> void:
	_with_switches(func() -> void:
		for depth: int in [1, 3]:
			var g := Texts.Crew.new("doors-%d" % depth, 2, depth)
			var h := g.host()
			t.check(h.state.phase == &"arriving", "floor %d: the doors are still shut" % depth)
			for _i in 100:
				if h.state.phase != &"arriving":
					break
				t.check(h.state.find == null, "the run has not asked yet")
				g.step()
			t.check(h.state.find != null and h.state.find.plan == h.state.plan, "the run asked as the doors opened")
			t.check(h._laid_out == h.state.plan, "floor %d was laid out before" % depth)
			t.check(h.state.find.pieces == Findables._spots[h.state.plan][1] and not h.state.find.pieces.is_empty(), "and that is what the run took")
			g.close())

## The shorter way of writing a number against the exact one, on the kinds of numbers the game sends and on the hard ones.
func test_numbers_are_written_as_the_exact_writer_does(t: T) -> void:
	var rng := Rng.make_rng("numbers")
	var many := 1500 if t.quick else 20000
	var short_way := 0
	var tried := 0
	var numbers := PackedFloat64Array()
	var clock := 0.0
	for i in many:
		clock += 0.05
		numbers.append(clock)
		numbers.append((rng.next() - 0.5) * 500.0)
		numbers.append(rng.next())
		numbers.append(pow(10.0, rng.next() * 21.0 - 5.0))
		var places := pow(10.0, floorf(rng.next() * 12.0))
		numbers.append(roundf(rng.next() * 300.0 * places) / places)
		numbers.append(JsJson._next(roundf(rng.next() * 300000.0) / 1000.0 + 1.0, 1 if i % 2 == 0 else -1))
	for e in range(-6, 17):
		for step in range(-6, 7):
			numbers.append(JsJson._next(pow(10.0, e), step))
	for e in range(-20, 56):
		for step in range(-3, 4):
			numbers.append(JsJson._next(pow(2.0, e), step))
	for x in numbers:
		tried += 1
		var q := JsJson._quick(absf(x))
		if not q.is_empty():
			short_way += 1
			var r := JsJson._shortest(absf(x))
			if not t.check(q[0] == r[0] and q[1] == r[1], "%s and %d places, the exact writer %s and %d" % [q[0], q[1], r[0], r[1]]):
				return
		var text := JsJson.num(x)
		if not t.eq(text, Texts.old_num(x), "a number's text"):
			return
		var back := JsJson.parse("[" + text + " , 1]")
		if not t.check(back.ok and back.value == [x, 1.0], "%s is read back as %s" % [text, back.value]):
			return
	t.check(short_way > tried * 8 / 10, "the short way did %d of %d" % [short_way, tried])

func test_what_is_no_number_is_refused(t: T) -> void:
	for bad: String in ["[-]", "[1.]", "[1e]", "[1e+]", "[01]", "[--1]", "[.5]", "[+1]", "[1 2]", "[1,]", "[1", "[1.5", "[1;2]", "-", "1.", "[]x"]:
		t.check(not JsJson.parse(bad).ok, "%s is refused" % bad)
	for good: Array in [["[ -0.5 , 2 ]", [-0.5, 2.0]], ["[1,2]", [1.0, 2.0]], ["[1e3\t]", [1000.0]], ["7", 7.0], ["[]", []], ["[123456789012345678901]", [123456789012345678901.0]]]:
		var p := JsJson.parse(good[0])
		t.check(p.ok and p.value == good[1], "%s is read as %s" % [good[0], p.value])

func test_names_are_written_as_before(t: T) -> void:
	for s: String in ["", "c1", "a\"b", "back\\slash", "line\nend", "tab\t", "bell\u0007", "Zoë", "x".repeat(200)]:
		for _again in 2:
			t.eq(JsJson.quote(s), Texts.old_quote(s), "a name's text")
	# More names than are kept, then the first again.
	for i in 1500:
		for k: int in [i, i / 10]:
			if not t.eq(JsJson.quote("name %d" % k), "\"name %d\"" % k, "a name's text among many"):
				return
	t.check(JsJson._quoted.size() <= 512, "%d texts are kept" % JsJson._quoted.size())
	t.eq(JsJson.quote("a\"b"), "\"a\\\"b\"", "a name's text after many others")
