# WR6: two players press F at the same hide and there is room for one. The feet of whoever did not get in are let go in the
# frame the host's answer to that very press arrives, not a whole second later: the snapshot says after which of this player's
# inputs it was written ("ackIn"), and has them in no hide. On the Hanging Ward's homes and on a Clinic (whose hides, sim/hiding.gd,
# are the Annex's too).
#   - never before the host has taken the press: snapshots that came meanwhile and say nothing new hold on, and so does the
#     answer to an older press while a newer one is on its way;
#   - with no answer at all (messages lost) after client/play_link.gd HIDE_WAIT, as always;
#   - whoever got in is held from the press on, whether the answer is early or late.
# Two real screens (client/play_link.gd) against the real host, both holding W away from the hide from the press on, so the
# first frame their body moves is the frame their feet were let go. What a press's input was is read off the network.
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const HideRace = preload("res://tests/prop_ward_hide_race.gd")
const HideView = preload("res://client/hide_view.gd")
const PlayLink = preload("res://client/play_link.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Transport = preload("res://net/transport.gd")
const Protocol = preload("res://net/protocol.gd")
const Session = preload("res://net/session.gd")
const Hides = preload("res://sim/hides.gd")
const Hiding = preload("res://sim/hiding.gd")
const Seek = preload("res://sim/seek.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")

const FRAME := 1.0 / 60.0
const CLINIC_DEPTH := 1

## What came of one player's press.
class Press:
	var id := ""
	## The frame it was made in, and its input's number (0: not sent yet).
	var frame := 0
	var count := 0
	var seq := 0
	## The first frame whose newest snapshot was written after that input; the first the host had taken it in a tick; the first
	## the body moved; the first the screen had them in the hide (-1: never).
	var answered := -1
	var taken := -1
	var moved := -1
	var inside := -1
	var at := Vector3.ZERO

	func seconds() -> float:
		return (moved - frame) * FRAME if moved >= 0 else INF

## A floor with a crew on it, and the keys their players press.
class Room:
	var ward: WalkNet.Rig = null
	## (Kept: the host calls it by name only.)
	var rules: RefCounted = null
	var net: Transport.MemoryNetwork
	var host: Host
	var screens: Array[WalkNet.Screen] = []
	var now := 0.0
	var frame := 0
	## The hide, the place before it, and the way (yaw) W goes from there.
	var feet := Move.Body.make(0.0, 0.0, 0, 0.0)
	var offer := -1
	## id -> F this frame; ids whose W is down.
	var keys := {}
	var walking := {}
	var snaps := {}
	var presses: Array[Press] = []
	var _read := 0

	func _init(ids: Array[String], on_ward: bool) -> void:
		if on_ward:
			ward = HideRace._rig("wr5-0", ids, 0.0)
			net = ward.net
			host = ward.host
			screens = ward.screens
			now = ward.now
			var c := HideRace._case(ward.ward())
			var spot: Vector3 = c[2]
			offer = c[0] * 64 + c[1]
			feet = Move.Body.make(spot.x, spot.z, 0, spot.y)
			for k in 32:
				var way := Vector2.from_angle(TAU * k / 32.0) * 0.4
				var to := ward.ward().walk(spot, way, true)
				if Vector2(to.x - spot.x, to.z - spot.z).length() > 0.39:
					_face(way)
					break
		else:
			_clinic(ids)
		net.log_sends = true
		run(0.5)

	func _clinic(ids: Array[String]) -> void:
		var lr := LocalRoom.new()
		lr.open_local("wr6-0", "Tester", true)
		lr.late_archive_root = ""
		lr.start_playtest(CLINIC_DEPTH)
		rules = lr.rules
		lr.leave()
		lr.rules.dangers = [] as Array[StringName]
		net = Transport.MemoryNetwork.new("wr6-0", Transport.LinkConfig.make(0.0))
		host = Host.new(net.connect_peer("host"), "wr6-0", ids, now, Callable(rules, "prepare"), Callable(rules, "step"), [])
		for id in ids:
			var c := Client.new(net.connect_peer(id), "host", id, now, Session.INTERP_DELAY, Session.INPUT_INTERVAL)
			c.floor_deck = lr.rules.deck
			var s := WalkNet.Screen.new()
			s.id = id
			s.link = PlayLink.new(WalkNet.Seat.new(c, id), false)
			screens.append(s)
		run(3.0)
		var plan := host.state.plan
		for h in Hides.hides_for(plan, plan.seed):
			var way := Vector2(float(Floor.dir_dx(h.gap)), float(Floor.dir_dy(h.gap)))
			var front := Seek.hide_front_body(plan, h)
			var to := Move.move_with_collision(plan, front, way.x * 1.5, way.y * 1.5, 0.35)
			if h.capacity == 1 and h.kind == &"bed" and h.level == 0 and h.room >= 0 and Vector2(to.x - front.x, to.z - front.z).length() > 1.45:
				offer = h.id
				feet = front
				_face(way)
				break
		again()
		# (The host's block of who hides is there from the first press on the floor.)
		press("ann")
		run(0.5)

	func _face(way: Vector2) -> void:
		for s in screens:
			s.yaw = atan2(-way.x, -way.y)

	func screen(id: String) -> WalkNet.Screen:
		for s in screens:
			if s.id == id:
				return s
		return null

	func latest(id: String) -> Dictionary:
		return screen(id).link.client().latest

	## Everybody out and before the hide, W up, nothing on its way.
	func again() -> void:
		walking.clear()
		keys.clear()
		links(Transport.LinkConfig.make(0.0))
		run(0.35)
		if ward != null:
			ward.ward().hidden.clear()
		else:
			var st := host.state.copy()
			if st.hiding != null:
				st.hiding = (st.hiding as Hiding.HidingState).copy()
				(st.hiding as Hiding.HidingState).players = [] as Array[Hiding.HidePlayer]
				(st.hiding as Hiding.HidingState).reasons = {}
			host.state = st
			# The Orderly sleeps through it.
			var o := st.orderly.copy()
			o.mode = &"dormant"
			o.dormant_left = 1000.0
			host.replace_orderly(o)
		for s in screens:
			host.place_player(s.id, feet)
		presses.clear()
		net.sends.clear()
		_read = 0
		run(0.15)

	func links(config: Transport.LinkConfig) -> void:
		net._links.clear()
		net._defaults = config

	func run(seconds: float) -> void:
		for k in roundi(seconds / FRAME):
			step()

	## F for `id` in the next frame, and W from then on.
	func press(id: String) -> void:
		keys[id] = true

	func step() -> void:
		now += FRAME
		frame += 1
		net.now = now
		host.update(now)
		for s in screens:
			if s.floor != null:
				s.link.ward_model = s.floor.model
			# client/main.gd _game_input: F is a hide's where the last frame offered one, or in one.
			var last: Dictionary = snaps.get(s.id, {})
			var hide: bool = keys.has(s.id) and (int(last.get("nearHide", -1)) >= 0 or in_hide(s.id))
			var before: int = s.link.client()._hides
			snaps[s.id] = s.link.step(now, {"dt": FRAME, "f": 1.0 if walking.has(s.id) else 0.0, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "use": false,
				"hfov": 90.0, "vfov": 70.0, "hide": hide, "hideFast": false})
			if s.link.client()._hides > before:
				var p := Press.new()
				p.id = s.id
				p.frame = frame
				p.count = before + 1
				p.at = Vector3(s.link.body.x, s.link.body.y, s.link.body.z)
				presses.append(p)
				walking[s.id] = true
			if ward != null:
				ward.now = now
				ward._ward_frame(s)
		keys.clear()
		_watch()

	func in_hide(id: String) -> bool:
		var snap: Dictionary = snaps.get(id, {})
		if ward != null:
			return HideView.ward_note(snap) == HideRace.GET_OUT if not snap.is_empty() else false
		var row: Variant = snap.get("mySeek")
		return row is Dictionary and str((row as Dictionary)["phase"]) != "out"

	## Who the host has in the hide.
	func holders() -> Array:
		if ward != null:
			return ward.ward().hidden.keys()
		var hs: Hiding.HidingState = host.state.hiding
		return hs.players.filter(func(p: Hiding.HidePlayer) -> bool: return p.phase != &"out").map(func(p: Hiding.HidePlayer) -> String: return p.id) if hs != null else []

	func _watch() -> void:
		for row: Array in net.sends.slice(_read) if presses.any(func(p: Press) -> bool: return p.seq == 0) else []:
			if row[2] != "host":
				continue
			var m: Variant = Protocol.decode(row[3])
			if not m is Dictionary or str(m["type"]) != "input":
				continue
			for p in presses:
				if p.id == row[1] and p.seq == 0 and int(m.get("hides", 0)) >= p.count:
					p.seq = int(m["seq"])
		_read = net.sends.size()
		for p in presses:
			var b := screen(p.id).link.body
			var hp: Host.HostPlayer = host._players[p.id]
			if p.taken < 0 and hp.hides >= p.count and not hp.hide_pending:
				p.taken = frame
			if p.answered < 0 and p.seq > 0 and int(latest(p.id).get("ackIn", 0)) >= p.seq:
				p.answered = frame
			if p.moved < 0 and Vector2(b.x - p.at.x, b.z - p.at.z).length() > 0.01:
				p.moved = frame
			if p.inside < 0 and in_hide(p.id):
				p.inside = frame

	func close() -> void:
		if ward != null:
			ward.close()

## The two presses of a race: [who the host took, the other one] by what the host has.
static func _sorted(t: T, room: Room, what: String) -> Array[Press]:
	var out: Array[Press] = []
	var has := room.holders()
	if not t.check(room.presses.size() == 2 and has.size() == 1, "%s: both asked, one is in it: %d presses, %s in" % [what, room.presses.size(), has]):
		return out
	for p in room.presses:
		if p.id == has[0]:
			out.push_front(p)
		else:
			out.append(p)
	return out

## Every order of the crew and every delay: the one who did not get in walks in the very frame the host's answer to their press
## is there; whoever got in stays. Then the rest on the last crew's floor.
static func _races(t: T, on_ward: bool) -> void:
	var name := "Ward" if on_ward else "Clinic"
	var longest := {}
	for ids: Array[String] in [["ann", "bob"] as Array[String], ["bob", "ann"] as Array[String]]:
		var room := Room.new(ids, on_ward)
		for ms: int in [0, 40, 120, 250]:
			for apart: int in [0, 4]:
				room.again()
				room.links(Transport.LinkConfig.make(ms / 1000.0))
				room.run(0.3 + 2.0 * ms / 1000.0)
				var what := "%s, crew %s, %d ms, %d frames apart" % [name, ids, ms, apart]
				room.press(ids[0])
				if apart == 0:
					room.press(ids[1])
				room.run(apart * FRAME)
				if apart > 0:
					room.press(ids[1])
				room.run(0.4 + 2.0 * ms / 1000.0)
				if apart > 0 and room.presses.size() == 1:
					continue   # (Their screen no longer offered it: nothing was asked.)
				var two := _sorted(t, room, what)
				if two.is_empty():
					continue
				var got := two[0]
				var lost := two[1]
				t.eq(got.id, ids[0], "%s: the first of the crew got in" % what)
				t.check(got.inside >= 0 and got.moved < 0, "%s: who got in is held from the press on (moved after %.2f s)" % [what, got.seconds()])
				t.check(lost.taken >= 0 and lost.answered >= lost.taken, "%s: answered after the host took the press" % what)
				t.check(lost.moved == lost.answered, "%s: the other walks as the answer comes: answered after %.2f s, walked after %.2f s" % [what, (lost.answered - lost.frame) * FRAME, lost.seconds()])
				t.check(lost.seconds() <= 2.0 * ms / 1000.0 + 0.15, "%s: held %.2f s" % [what, lost.seconds()])
				longest[ms] = snappedf(maxf(float(longest.get(ms, 0.0)), lost.seconds()), 0.01)
		if ids[0] == "bob":
			_no_answer(t, room, name)
			_older_refusal(t, room, name)
			_bad_links(t, room, name)
		room.close()
	t.check(longest.size() == 4, "a race was lost at every delay: %s" % [longest])
	t.note("%s: seconds held at most, by one-way delay in ms: %s" % [name, longest])

func test_the_ward(t: T) -> void:
	WalkNet._with_deck(func() -> void: _races(t, true))

func test_the_clinic(t: T) -> void:
	WalkNet._with_deck(func() -> void: _races(t, false))

## Without an answer the wait is what it was: a second. And news that is no answer to this press does not end it.
static func _no_answer(t: T, room: Room, name: String) -> void:
	var dead := Transport.LinkConfig.make(0.0, 0.0, 1.0)
	for sort: String in ["the press lost", "the answer lost", "the press on its way"]:
		room.again()
		var a := room.screens[0].id
		var b := room.screens[1].id
		if sort == "the press lost":
			room.net.set_link(b, "host", dead)
		elif sort == "the answer lost":
			room.net.set_link("host", b, dead)
		else:
			room.net.set_link(b, "host", Transport.LinkConfig.make(0.6))
		var first: int = room.latest(b)["tick"]
		room.press(a)
		room.press(b)
		room.run(0.55)
		var what := "%s, %s" % [name, sort]
		if not t.check(room.presses.size() == 2, "%s: both asked" % what):
			continue
		var p := room.presses[1]
		t.check(p.id == b and p.moved < 0, "%s: held after half a second (moved after %.2f s)" % [what, p.seconds()])
		if sort != "the answer lost":
			t.check(int(room.latest(b)["tick"]) - first > 8, "%s: the host's snapshots came all the while" % what)
		room.run(0.6)
		if sort == "the press on its way":
			t.check(p.moved == p.answered and p.seconds() > 0.6 and p.seconds() < 0.8, "%s: held until its answer: %.2f s" % [what, p.seconds()])
		else:
			t.check(p.answered < 0 and absf(p.seconds() - PlayLink.HIDE_WAIT) < 0.03, "%s: held for %.2f s" % [what, p.seconds()])

## A second try while the first one's refusal is still on its way: the older answer does not end the newer wait.
static func _older_refusal(t: T, room: Room, name: String) -> void:
	var a := room.screens[0].id
	var b := room.screens[1].id
	for frees: bool in ([false, true] if room.ward != null else [false]):
		room.again()
		room.links(Transport.LinkConfig.make(0.25))
		room.run(0.8)
		var what := "%s, a second try, the hide %s" % [name, "free by then" if frees else "still full"]
		room.press(a)
		room.press(b)
		room.run(0.1)
		if frees:
			room.press(a)   # (Out again at once.)
		room.run(0.1)
		room.press(b)
		room.run(0.9)
		var tries := room.presses.filter(func(p: Press) -> bool: return p.id == b)
		if not t.check(tries.size() == 2 and tries[0].answered > tries[1].frame, "%s: the first answer came after the second try" % what):
			continue
		var second: Press = tries[1]
		t.check(second.answered - tries[0].answered >= 6, "%s: and well before the second answer" % what)
		if frees:
			t.check(room.holders() == [b] and second.inside >= 0 and second.moved < 0, "%s: got in, and no step was made before it: %s, moved after %.2f s" % [what, room.holders(), second.seconds()])
		else:
			t.check(room.holders() == [a] and second.moved == second.answered, "%s: held until the second answer: %.2f s, answered after %.2f s" % [what, second.seconds(), (second.answered - second.frame) * FRAME])

## Late, lost, repeated and overtaken messages both ways: let go in the frame of the answer or after a second, whichever is
## first; whoever got in is not let go before the second is over.
static func _bad_links(t: T, room: Room, name: String) -> void:
	var n := {"answered": 0, "a second": 0, "in": 0}
	var second := roundi(PlayLink.HIDE_WAIT / FRAME)
	for k in (6 if t.quick else 60):
		room.again()
		room.links(Transport.LinkConfig.make([0.04, 0.12, 0.25][k % 3], 0.05, [0.3, 0.6, 0.85][k / 3 % 3], 0.3, 0.3, 0.3))
		room.run(0.6)
		room.press("ann")
		room.press("bob")
		room.run(1.4)
		for p in room.presses:
			var what := "%s, bad links %d, %s" % [name, k, p.id]
			var over := p.moved - p.frame >= second
			if p.inside >= 0 or room.holders().has(p.id):
				t.check(p.moved < 0 or over, "%s got in: moved after %.2f s" % [what, p.seconds()])
				n["in"] += 1
			elif p.answered >= 0 and p.answered - p.frame < second:
				t.check(p.moved == p.answered, "%s did not get in: answered after %.2f s, walked after %.2f s" % [what, (p.answered - p.frame) * FRAME, p.seconds()])
				n["answered"] += 1
			else:
				t.check(over and p.moved - p.frame <= second + 1, "%s has no answer: held for %.2f s" % [what, p.seconds()])
				n["a second"] += 1
	t.check(n["answered"] > 1 and n["in"] > 1, "%s, bad links: every sort was met: %s" % [name, n])
	t.note("%s, bad links: %s" % [name, n])
