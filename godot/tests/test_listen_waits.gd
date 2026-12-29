# LISTEN1: on the Clinic "Listen. Something on this floor has started to move." waits for the one creak of a trolley that
# stands (client/announcer.gd LISTEN, client/trolley_sound.gd coming and rings()): the first warning of it is heard alone.
# 1. walks up to a real Orderly with the real rules, wheels and announcer: the two never sound together;
# 2. how long the hint waits, when it is left out, and that it is then not counted as heard;
# 3. a line being said is not cut, the others keep their times, and there is one voice at a time;
# 4. every other floor, and every other line, is as it was.
extends RefCounted

const T = preload("res://tests/t.gd")
const Creak = preload("res://tests/test_trolley_creak.gd")
const OneVoice = preload("res://tests/test_one_voice.gd")
const Entity = preload("res://sim/entity.gd")
const Floor = preload("res://sim/floor.gd")
const Trolley = preload("res://client/trolley_sound.gd")
const Hints = preload("res://client/hints.gd")
const Move = preload("res://sim/move.gd")
const AirSound = preload("res://client/air_sound.gd")
const Second = preload("res://tests/prop_second_orderly.gd")
const Main = preload("res://client/main.gd")
const PlayLink = preload("res://client/play_link.gd")
const RoomClient = preload("res://net/room_client.gd")
const Client = preload("res://net/client.gd")

const LINE := "hint_listen"
## A creak's length, written again on purpose.
const CREAK_MS := 500

## Wheels that say what they are told to.
class Wheels extends RefCounted:
	var coming := false
	var ringing := false
	var level := 0.0
	var seen_close := false
	func rings() -> bool:
		return ringing

## The frame of client/main.gd: the trolleys, then the voice, then its caption.
static func _frame(a: Node, wheels: Array, ms := 50) -> void:
	a.clock_ms += ms
	if a.has_method("trolleys"):
		a.trolleys(wheels, false)
	a.update()
	a.shown()

static func _for(a: Node, w: Wheels, ms: int) -> void:
	var end: int = a.clock_ms + ms
	while a.clock_ms < end:
		_frame(a, [w])

static func _hunts(a: Node) -> void:
	a.on_events([{"type": "startedHunting", "t": 1.0}])

static func _said(a: Node) -> Array:
	return a.history.filter(func(h: Dictionary) -> bool: return str(h["moment"]) == LINE)

## Breaks: announcer.gd update() without _listen_waits(); trolley_sound.gd COMING_M 0.0; CLEAR_S 0.0.
func test_the_creak_is_heard_alone(t: T) -> void:
	var creaks := 0
	var at_once := 0
	var late: Array = []
	var left := 0
	for n: int in ([27] + range(0, 12) if t.quick else range(60)):
		var p := Creak._floor(n)
		var o := [Entity.create_orderly(p)] as Array[Entity.OrderlyState]
		var w := Creak._walker(p, "me", 1, Floor.find_path(p, p.landing, p.entity_start))
		var a := OneVoice._ann("listen-%d" % n)
		var start: int = a.clock_ms
		var hunt := -1
		var creak := -1
		var time := 0.0
		while time < 90.0:
			time += Creak.DT
			w.go(o[0], time, Creak.DT)
			var r := Entity.step_entity(p, o[0], [w.view()] as Array[Entity.PlayerView], Creak.DT)
			o[0] = r.state
			for e: Dictionary in r.events:
				if str(e["type"]) == "startedHunting":
					hunt = a.clock_ms
					a.on_events([e])
			w.hear(o, time, Creak.DT)
			_frame(a, w.wheels)
			if creak < 0 and not w.creaks().is_empty():
				creak = a.clock_ms
			if o[0].mode in [&"windUp", &"dormant"] or hunt >= 0 and a.clock_ms > hunt + 14000:
				break
		if hunt < 0:
			a.free()
			continue
		var said := _said(a)
		if creak >= 0:
			creaks += 1
			for h: Dictionary in said:
				var end: int = h["end"] if int(h["end"]) >= 0 else a.clock_ms
				t.check(int(h["at"]) >= creak + CREAK_MS + 400 or end <= creak, "creak-%d: not over the creak: it falls at %.1f s, the line runs from %.1f to %.1f" % [n, (creak - start) / 1000.0, (int(h["at"]) - start) / 1000.0, (end - start) / 1000.0])
		if said.is_empty():
			left += 1
		elif int(said[0]["at"]) <= hunt + 100:
			at_once += 1
		else:
			late.append((int(said[0]["at"]) - hunt) / 1000.0)
			t.check(int(said[0]["at"]) - hunt <= Hints.LIFE_MS + 2500, "creak-%d: not long after (%.1f s)" % [n, late[-1]])
		if n == 27:
			t.check(creak > hunt and said.size() == 1, "creak-27, up the long hall: it hunts, then the creak, then the line (%d, %d, %s)" % [hunt, creak, said])
		a.free()
	late.sort()
	t.check(creaks >= (6 if t.quick else 30), "(%d walks with a creak)" % creaks)
	t.check(at_once + late.size() >= creaks / 2, "and the line is still said: %d at once, %d late, %d left out" % [at_once, late.size(), left])
	t.note("%d walks with a creak; the line at once %d, late %d (%s s), left out %d" % [creaks, at_once, late.size(), late, left])

## Breaks: _listen_step() without its longer life for a creak that rings; Hints.LIFE_MS for LISTEN 60000.
func test_it_waits_for_the_creak_and_no_longer_than_a_hint_lives(t: T) -> void:
	var a := OneVoice._ann("listen-wait")
	var w := Wheels.new()
	w.coming = true
	_frame(a, [w])
	_hunts(a)
	_for(a, w, 5900)
	t.check(_said(a).is_empty() and a.shown() == "", "a creak is to come: no voice and no caption")
	w.coming = false
	w.ringing = true
	_for(a, w, 1150)
	t.check(_said(a).is_empty() and a.shown() == "", "it rings: nothing yet")
	w.ringing = false
	_frame(a, [w])
	t.check(_said(a).size() == 1 and a.shown() == str(a.lines[a.current["id"]].plain) and a.voices() == 1, "it has rung out: the voice and its caption in the same frame")
	t.eq(int(a.hints.heard_night.get(LINE, 0)), 1, "and it is heard")
	a.free()
	# No creak comes: left out, and as new at the next trigger.
	var b := OneVoice._ann("listen-out")
	w.coming = true
	_frame(b, [w])
	_hunts(b)
	_for(b, w, 12000)
	w.coming = false
	_for(b, w, 4000)
	t.check(_said(b).is_empty() and not b._waiting(LINE), "no creak for as long as a hint lives: left out")
	t.check(b.hints.heard_night.is_empty() and b.hints.may_request(LINE, b.clock_ms, "clinic") == "", "not counted as heard, and free to come")
	_hunts(b)
	_frame(b, [w])
	t.eq(_said(b).size(), 1, "at the next trigger it is said at once")
	b.free()

## Breaks: _listen_step() without creak_past; LISTEN_NEWS_MS 0; "caught" without _listen_drop().
func test_left_out_when_it_is_no_news(t: T) -> void:
	for how: String in ["rolls", "seen close", "caught", "downed", "the floor ends"]:
		var a := OneVoice._ann("listen-stale-" + how)
		var w := Wheels.new()
		w.coming = true
		_frame(a, [w])
		_hunts(a)
		_for(a, w, 1500)
		match how:
			"rolls": w.level = 0.5
			"seen close": w.seen_close = true
			"caught", "downed": a.on_events([{"type": how, "t": 2.0, "playerId": "bo", "by": "catch"}])
			_: a.on_events([{"type": "rodeDown", "depth": 2}])
		_frame(a, [w])
		t.check(not a.queue.any(func(q: Dictionary) -> bool: return str(q.moment) == LINE), "%s: it waits no more" % how)
		w.coming = false
		_for(a, w, 15000)
		t.check(_said(a).is_empty(), "%s: not said" % how)
		t.check(not a.hints.heard_night.has(LINE), "%s: not counted" % how)
		a.free()
	var b := OneVoice._ann("listen-news")
	var v := Wheels.new()
	v.coming = true
	_frame(b, [v])
	_hunts(b)
	_for(b, v, 300)
	v.coming = false
	v.level = 0.5
	_frame(b, [v])
	t.eq(_said(b).size(), 1, "it rolls off as the line falls due: said as ever")
	b.free()

## Breaks: _put_back() on a creak; the wait as `return` in place of `continue`.
func test_nothing_is_cut_and_the_others_keep_their_times(t: T) -> void:
	var a := OneVoice._ann("listen-cut")
	var w := Wheels.new()
	_hunts(a)
	_frame(a, [w])
	var id := str(a.current.get("id", ""))
	t.check(id.begins_with(LINE), "no creak to come: said at once (%s)" % id)
	w.coming = true
	_for(a, w, 1000)
	w.ringing = true
	_for(a, w, 1000)
	t.eq(str(a.current.get("id", "")), id, "a creak under a line being said does not cut it")
	a.free()
	# One more urgent than the hint, and one less.
	for other: String in ["called", "slip"]:
		_beside(t, other)

static func _beside(t: T, other: String) -> void:
	var at: Array = []
	for waits: bool in [false, true]:
		var b := OneVoice._ann("listen-others")
		var v := Wheels.new()
		v.coming = true
		_frame(b, [v])
		if waits:
			_hunts(b)
		_for(b, v, 500)
		b.request(other, 9000)
		var most := 0
		for i in 200:
			v.coming = i < 10
			v.ringing = i >= 10 and i < 33
			_frame(b, [v])
			most = maxi(most, int(b.voices()))
		t.eq(most, 1, "one voice at a time")
		at.append(b.history.filter(func(h: Dictionary) -> bool: return str(h["moment"]) == other).map(func(h: Dictionary) -> int: return int(h["at"])))
		var ended: Array = b.history.filter(func(h: Dictionary) -> bool: return str(h["moment"]) == other)
		if waits:
			t.check(_said(b).size() <= 1 and (_said(b).is_empty() or int(_said(b)[0]["at"]) >= int(ended[0]["end"])), "the hint takes its turn after it (%s)" % [b.history])
		b.free()
	t.check(not at[0].is_empty() and at[0] == at[1], "%s falls due while the hint waits and is said when it always was (%s)" % [other, at])

## Break: _listen_waits() and _listen_step() without the place.
func test_other_floors_and_other_lines_are_as_they_were(t: T) -> void:
	var moments := ["called", "arrived", "doors", "quota", "taken", "blackout", "lights"]
	var hints := ["hint_job", "hint_listen", "hint_board", "hint_vote", "hint_new_floor"]
	var said := 0
	for place: String in ["annex", "playroom", "reactor", "prison", "arboretum", "orientation", "clinic"]:
		for k in (2 if t.quick else 8):
			var seqs: Array = []
			for creaking: bool in [false, true]:
				var a := OneVoice._ann("listen-same-%d" % k, place)
				var rng := RandomNumberGenerator.new()
				rng.seed = 500 + k
				var w := Wheels.new()
				for i in 1500:
					var r := rng.randi_range(0, 999)
					var which := rng.randi_range(0, 99)
					if r < 8:
						a.request(moments[which % moments.size()], 9000)
					elif r < 14:
						var h: String = hints[which % hints.size()]
						if place != "clinic" or h != LINE:
							a.hint(h)
					elif r < 18 and place != "clinic":
						_hunts(a)
					elif r < 19:
						a.on_events([{"type": "downed", "t": 1.0, "playerId": "bo", "by": "catch"}])
					w.coming = creaking and which < 50
					w.ringing = creaking and which > 80
					w.level = 1.0 if creaking and which > 60 else 0.0
					_frame(a, [w], 100)
				seqs.append(a.history.duplicate(true))
				said += a.history.size()
				a.free()
			t.check(seqs[0] == seqs[1], "%s, %d: the same lines at the same times" % [place, k])
	t.check(said > 100, "(%d lines)" % said)
	# The wheels tell of a creak to come: only of one that stands near enough, unseen, on the same storey.
	var tr := Trolley.new()
	tr.reset("listen", 1, 0)
	for c: Array in [[30.0, true], [60.0, false], [INF, false]]:
		tr.step(0.05, false, 0.0, 0.0, false, false)
		tr.stand(0.05, {"stand": {"walk": 50.0, "sight": false, "apart": true, "gain": 0.0, "muffled": false, "line": c[0]}}, false)
		t.eq(tr.coming, c[1], "%.0f m off: a creak may come soon" % c[0])
	tr.step(0.05, false, 0.0, 0.0, false, false)
	tr.stand(0.05, {"stand": {"walk": 50.0, "sight": false, "apart": true, "gain": 0.0, "muffled": false, "line": 30.0}}, true)
	t.check(not tr.coming, "rolling in its lull, none")

## Break: main.gd without _tell_of_trolleys(), or with it after announcer.update().
func test_the_game_tells_the_voice_in_the_same_frame(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	var second := src.find("\t_show_second(s, dt, seen)")
	var ears := src.find("\tsfx.update(dt, wheels_say")
	var told := src.find("\t_tell_of_trolleys(o)")
	var speaks := src.find("\t\tannouncer.update()")
	t.check(second > 0 and second < ears and ears < told and told < speaks, "both trolleys' sound, then the voice is told of it, then it speaks (%s)" % [[second, ears, told, speaks]])

class Wire extends Client.Transport.Transport:
	func send(_to: String, _data: String) -> void:
		pass

class Link extends PlayLink:
	var c: Client
	var at: Move.Body
	func client() -> Client:
		return c
	func view_body() -> Move.Body:
		return at

## The game's own screen (client/main.gd) on a Clinic with two Orderlies: each frame both trolleys sound as in its
## _game_frame() and _show_second(), the voice is told by its _tell_of_trolleys(), and speaks. The two are put where a case
## wants them: "near" (a creak falls at once), "far" (one is still to come), "off" (beyond 40 m), "above" (another storey).
class Two extends RefCounted:
	var g: Main
	var a: Node
	var world := Node3D.new()
	var plan: Floor.FloorPlan
	var cells := {}
	var at := ["off", "off"]
	var mode := ["waiting", "waiting"]
	var speed := [0.0, 0.0]
	var seeing := [false, false]
	var most := 0
	## The frames where the voice and the caption did not go together.
	var apart := 0
	## When each creak fell, and whether anything was said while one rang.
	var creaks: Array = [[], []]
	var over := 0

	func _init(called: String) -> void:
		plan = Second.start("creak-3", ["me"] as Array[String], 2, true)[1].plan
		(Engine.get_main_loop() as SceneTree).root.add_child(world)
		g = Main.new()
		g.hud = Hud.new()
		g.sub = SubViewport.new()
		world.add_child(g.sub)
		g.cam = Camera3D.new()
		g.sub.add_child(g.cam)
		g.level = Level.new()
		g.sfx = Sfx.new()
		world.add_child(g.sfx)
		g.sfx.setup(world)
		g.sfx.wheels.reset(plan.seed, plan.depth, 0)
		var link := Link.new(RoomClient.new(), false)
		link.plan = plan
		link.c = Client.new(Wire.new(), "host", "me", 0.0)
		link.c.last_frame = Client.Frame.new()
		g.link = link
		a = OneVoice._ann(called)
		g.announcer = a
		_places(link)

	## A place to stand from which there is a cell of each kind out of view.
	func _places(link: Link) -> void:
		var walks := func(from: Floor.Pos) -> Dictionary:
			var me := Move.body_at_cell(plan, from)
			var got := {}
			for l: int in [0, 1]:
				for y in range(0, plan.height, 2):
					for x in range(0, plan.width, 2):
						if not Floor.is_walkable(plan, l, x, y):
							continue
						var b := Move.body_at_cell(plan, Floor.Pos.make(l, x, y))
						var d := Vector2(b.x - me.x, b.z - me.z).length()
						var kind := "above" if l != me.level and d < 20.0 else "off" if l == me.level and d > 42.0 else "far" if l == me.level and d > 26.0 and d < 38.0 else "near" if l == me.level and d > 5.0 and d < 11.0 else ""
						if kind == "" or got.has(kind):
							continue
						if kind == "near":
							var s := AirSound.standing(plan, b, me, 1.6)
							if s.walk > 13.0 or s.gain <= 0.0 or AirSound.in_the_open(plan, b, me, 1.6):
								continue
						got[kind] = b
			return got
		for c: Floor.Pos in Floor.find_path(plan, plan.landing, plan.entity_start):
			var got: Dictionary = walks.call(c)
			if got.size() == 4:
				cells = got
				link.at = Move.body_at_cell(plan, c)
				return

	func pose(k: int) -> Dictionary:
		var b: Move.Body = cells[at[k]]
		return {"x": b.x, "y": b.y, "z": b.z, "level": b.level, "yaw": 0.0, "anim": "idle", "animTime": 0.0}

	func frame() -> void:
		var c := g.link.client()
		var was := [g.sfx.wheels.creaks, g.orderly2.wheels.creaks if g.orderly2 != null else 0]
		a.clock_ms += 50
		# The first, as _game_frame() has it.
		var o := {"pose": pose(0), "mode": mode[0], "moving": speed[0] > 0.0, "seeing": seeing[0], "speed": speed[0]}
		var sq := {"gain": 0.4 if speed[0] > 0.0 else 0.0, "muffled": true}
		# The second, as its snapshots and its frame have it ("gone": this floor has none any more).
		c.last_frame.orderly2 = pose(1) if at[1] != "gone" else null
		c.last_frame.seeing2 = seeing[1]
		c.latest = {"orderly2": {"mode": mode[1], "speed": speed[1]}}
		g._show_second({"me": {"eye": 1.6}}, 0.05, true)
		sq = AirSound.with_stand(sq, g.sfx.wheels, g.link.plan, o.pose, o, g.link.view_body(), 1.6)
		g.sfx.update(0.05, sq, o.pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, float(speed[0]))
		g._tell_of_trolleys(o)
		a.update()
		var line: String = a.shown()
		most = maxi(most, int(a.voices()))
		var talks := str(a.current.get("moment", "")) == LINE
		if line != (str(a.lines[a.current["id"]].plain) if talks else ""):
			apart += 1
		var both := [g.sfx.wheels, g.orderly2.wheels if g.orderly2 != null else null]
		for k in 2:
			if both[k] != null and both[k].creaks > was[k]:
				creaks[k].append(a.clock_ms)
			if talks and not creaks[k].is_empty() and a.clock_ms < int(creaks[k][-1]) + CREAK_MS:
				over += 1

	func wait(ms: int) -> void:
		for i in ms / 50:
			frame()

	func said() -> Array:
		return a.history.filter(func(h: Dictionary) -> bool: return str(h["moment"]) == LINE)

	## The hint comes now; what is said of it afterwards.
	func hunts() -> int:
		a.on_events([{"type": "startedHunting", "t": 1.0, "n": 2}])
		return a.clock_ms

	func well(t: T, called: String) -> void:
		t.check(most <= 1 and apart == 0 and over == 0, "%s: one voice at a time (%d), its caption with it (%d frames apart), nothing over a creak (%d)" % [called, most, apart, over])
		t.check(not a._waiting(LINE), "%s: no hint is stuck" % called)
		var n := said().size()
		t.eq(int(a.hints.heard_night.get(LINE, 0)), n, "%s: heard as often as said" % called)
		if n == 0:
			t.eq(a.hints.may_request(LINE, a.clock_ms, "clinic"), "", "%s: free to come again" % called)

	func done() -> void:
		g.hud.free()
		g.level.free()
		a.free()
		g.free()
		world.free()

## Two Orderlies, each trolley with its own creak. Named break: main.gd _trolleys_near() gives only sfx.wheels. Others: only
## the second's; _tell_of_trolleys() without the second's mode; `known` for one met before the hint; the wait without "until".
func test_two_orderlies_with_one_creak_to_come(t: T) -> void:
	var w: Two = null
	# (a) one is done with, by its creak or because it was met; the other's is still to come.
	for k in 2:
		for how: String in ["has creaked", "was met"]:
			var called := "the %s %s" % [["first", "second"][k], how]
			w = Two.new("two-a-%d-%s" % [k, how])
			if not t.check(w.cells.size() == 4, "(a floor with a place for each case)"):
				w.done()
				return
			var other := 1 - k
			w.at[k] = "near"
			w.at[other] = "far"
			w.wait(2500)
			if how == "was met":
				w.seeing[k] = true
				# Looked at from where the line is open: it is met whatever its wall.
				([w.g.sfx.wheels, w.g.orderly2.wheels][k] as Trolley).stand(0.0, {"seen": true, "close": true}, false)
				w.wait(500)
			t.eq(w.creaks[k].size(), 1, "%s: (its creak)" % called)
			var from := w.hunts()
			w.wait(3000)
			t.check(w.said().is_empty() and w.a.shown() == "", "%s: the line waits for the other's" % called)
			w.at[other] = "near"
			w.wait(6000)
			var said := w.said()
			if t.check(w.creaks[other].size() == 1 and said.size() == 1, "%s: the other creaks, and then the line is said (%s, %s)" % [called, w.creaks, said]):
				var after: int = int(said[0]["at"]) - int(w.creaks[other][0])
				t.check(after >= 1100 and after <= 1250, "%s: when it has rung out (%d ms)" % [called, after])
				t.check(int(said[0]["at"]) - from <= Hints.LIFE_MS, "%s: within a hint's life" % called)
			w.well(t, called)
			w.done()
	# (b) one rings, the other is still to come.
	for k in 2:
		var other := 1 - k
		for comes: bool in [true, false]:
			var called := "the %s rings, the other %s" % [["first", "second"][k], "creaks after it" if comes else "never does"]
			w = Two.new("two-b-%d-%s" % [k, comes])
			w.at[other] = "far"
			w.wait(500)
			w.at[k] = "near"
			w.frame()
			t.eq(w.creaks[k].size(), 1, "%s: (it creaks)" % called)
			var from := w.hunts()
			w.wait(2500)
			t.check(w.said().is_empty(), "%s: the first creak has rung out and the line still waits" % called)
			if comes:
				w.at[other] = "near"
			w.wait(9000)
			t.eq(w.said().size(), 1 if comes else 0, "%s: said after the second, or left out" % called)
			w.well(t, called)
			w.done()
	# The longest wait: a creak as the hint's life ends may ring out, the other's is not awaited after it.
	for k in 2:
		w = Two.new("two-b-late-%d" % k)
		w.at = ["far", "far"]
		w.wait(500)
		var from := w.hunts()
		w.wait(5800)
		w.at[k] = "near"
		w.wait(1300)
		t.check(w.creaks[k].size() == 1 and w.said().is_empty() and not w.a._waiting(LINE), "a creak at the very end, and the other's still to come: left out %.2f s after it came" % ((w.a.clock_ms - from) / 1000.0))
		w.at[1 - k] = "near"
		w.wait(4000)
		t.eq(w.said().size(), 0, "and it does not come back")
		w.well(t, "late")
		w.done()
	# (c) one is on its way to the player, or at somebody, while the other's creak is to come.
	for k in 2:
		for how: String in ["hunting", "rolls a moment", "windUp", "bending"]:
			var called := "the %s: %s" % [["first", "second"][k], how]
			w = Two.new("two-c-%d-%s" % [k, how])
			w.at[1 - k] = "far"
			w.at[k] = "near" if how in ["hunting", "rolls a moment"] else "off"
			w.speed[k] = 0.0
			w.wait(2000)
			w.hunts()
			w.wait(200)
			w.mode[k] = how if how != "rolls a moment" else "hunting"
			if w.at[k] == "near":
				w.speed[k] = 2.0
			w.wait(400)
			if how == "rolls a moment":
				w.speed[k] = 0.0
			w.wait(200)
			t.check(w.said().is_empty() and w.a._waiting(LINE), "%s: for a second it still waits" % called)
			w.wait(400)
			t.check(not w.a._waiting(LINE), "%s: then it is left out" % called)
			w.speed[k] = 0.0
			w.mode[k] = "waiting"
			w.at[1 - k] = "near"
			w.wait(8000)
			t.eq(w.said().size(), 0, "%s: and not said" % called)
			w.well(t, called)
			w.done()
	# (d) the other is too far off, or on another storey: nothing to wait for.
	for k in 2:
		for where: String in ["off", "above"]:
			var called := "the %s is %s" % [["first", "second"][1 - k], where]
			w = Two.new("two-d-%d-%s" % [k, where])
			w.at[k] = "near"
			w.at[1 - k] = where
			w.wait(2500)
			var from := w.hunts()
			w.wait(6000)
			t.check(w.said().size() == 1 and int(w.said()[0]["at"]) - from <= 100, "%s: said at once (%s)" % [called, w.said()])
			w.well(t, called)
			w.done()
	# (e) the second is no longer drawn here: another floor, or none on this one.
	for how: String in ["another floor", "gone"]:
		w = Two.new("two-e-" + how)
		w.at = ["off", "far"]
		w.wait(500)
		w.hunts()
		w.wait(1500)
		t.check(w.said().is_empty() and w.a._waiting(LINE), "%s: (it waits for the second's)" % how)
		if how == "gone":
			w.at[1] = "gone"
		else:
			w.at[1] = "gone"
			w.g._orderly2_plan = null
			w.g.orderly2.wheels.coming = true
			w.g._tell_of_trolleys({})
			t.check(not w.a.creak_coming, "the wheels as the floor before left them are not passed")
		w.frame()
		w.frame()
		t.eq(w.said().size(), 1, "%s: nothing to wait for: said" % how)
		w.wait(6000)
		w.well(t, how)
		w.done()
