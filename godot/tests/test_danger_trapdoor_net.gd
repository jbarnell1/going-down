# DG8, the trapdoor over the network (net/host.gd, net/client.gd and client/play_link.gd on in-memory links, nobody
# trusted): the real kind on a Clinic floor, two real screens walking. Ann walks across it (it cracks), then back (it
# gives way under her, bob being up): on her own screen she is held on the lip, whatever she presses, and her eye is
# at the lip; then either bob holds F beside her and she stands on the stand spot on her screen and the host, or
# nobody does and she is out, lying on the floor below at the fall spot on her screen and the host. With no delay
# and with 200 ms each way.
extends RefCounted

const T = preload("res://tests/t.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Run = preload("res://sim/run.gd")
const Client = preload("res://net/client.gd")
const RoomClient = preload("res://net/room_client.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Move = preload("res://sim/move.gd")
const PlayLink = preload("res://client/play_link.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Trapdoor = preload("res://sim/dangers/trapdoor.gd")

const DT := 1.0 / 60.0
## Metres a screen and the host may differ and still be the same place (the wire's rounding).
const SAME := 0.05

class Seat extends RoomClient:
	func _init(c: Client, id: String) -> void:
		client = c
		my_id = id
		status = "running"
		run_on = true
	func poll(now: float) -> void:
		_now = now
		client.receive(now)
	func frame(now: float, local: Client.LocalFrame) -> Client.Frame:
		return client.frame(now, local)

class Screen:
	var id := ""
	var link: PlayLink
	var f := 0.0
	var yaw := 0.0
	var use := false

class Rig:
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var screens: Array[Screen] = []
	var now := 0.0

	func _init(run_seed: String, config: Transport.LinkConfig, tuning: Dictionary) -> void:
		rules = HostRules.new(false, 1, Places.FULL, false, false, true)
		rules.dangers = [&"trapdoor"]
		net = Transport.MemoryNetwork.new(run_seed, config)
		var roster: Array[String] = ["ann", "bob"]
		host = Host.new(net.connect_peer("host"), run_seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), [])
		if not tuning.is_empty():
			host.state = Run.with_tuning(host.state, tuning)
		for p in host.state.players:
			host.place_player(p.id, p.body)
		for id in roster:
			var c := Client.new(net.connect_peer(id), "host", id, now, Session.INTERP_DELAY, Session.INPUT_INTERVAL)
			c.floor_deck = rules.deck
			var s := Screen.new()
			s.id = id
			s.link = PlayLink.new(Seat.new(c, id), false)
			screens.append(s)

	func frame() -> void:
		now += DT
		net.now = now
		host.update(now)
		for s in screens:
			s.link.step(now, {"dt": DT, "f": s.f, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "use": s.use, "hfov": 90.0, "vfov": 70.0})

	func settle(seconds: float) -> void:
		for _i in ceili(seconds / DT):
			frame()

	func screen(id: String) -> Screen:
		for s in screens:
			if s.id == id:
				return s
		return null

	func screen_body(id: String) -> Vector3:
		var b: Move.Body = screen(id).link.body
		return Vector3(b.x, b.y, b.z) if b != null else Vector3.INF

	func host_body(id: String) -> Vector3:
		var b: Move.Body = host._players[id].body
		return Vector3(b.x, b.y, b.z)

	func status(id: String) -> StringName:
		for p in host.state.players:
			if p.id == id:
				return p.status
		return &""

	func rec() -> Dictionary:
		var d: Variant = host.state.dangers
		if d == null:
			return {}
		for r: Dictionary in (d as DangerFx.DangerFloor).records:
			if r["kind"] == &"trapdoor":
				return r
		return {}

	func pin(id: String) -> Dictionary:
		var d: Variant = host.state.dangers
		return (d as DangerFx.DangerFloor).pins.get(id, {}) if d != null else {}

static func _with_deck(body: Callable) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	body.call()
	Session.deck = original

## The yaw whose straight walk goes from `a` toward `b` (the screens' convention: forward is (-sin yaw, -cos yaw)).
static func _yaw_to(a: Vector3, b: Vector3) -> float:
	return atan2(-(b.x - a.x), -(b.z - a.z))

## A rig whose floor has a trapdoor with two sides open onto its room; ann walks across it and back. Returns
## [rig, side ann came back in by] or [].
static func _fallen(t: T, delay: float, tag: String) -> Array:
	for k in 12:
		var rig := Rig.new("dg8-net-%s-%d" % [tag, k], Transport.LinkConfig.make(delay), {})
		rig.settle(1.5)
		var rec := rig.rec()
		if rec.is_empty():
			continue
		var plan := rig.host.state.plan
		var c: Array = rec["k"]["cell"]
		var sides: Array[int] = []
		for i in 4:
			var d: Vector2i = Trapdoor.SIDES[i]
			if (i + 2) % 4 in sides:
				continue
			# A straight line through it: both opposite sides open onto the room.
			var o: Vector2i = Trapdoor.SIDES[(i + 2) % 4]
			var fl := preload("res://sim/floor.gd")
			if fl.can_step_xy(plan, 1, int(c[0]), int(c[1]), 1, int(c[0]) + d.x, int(c[1]) + d.y) and fl.can_step_xy(plan, 1, int(c[0]), int(c[1]), 1, int(c[0]) + o.x, int(c[1]) + o.y):
				sides = [i, (i + 2) % 4]
				break
		if sides.is_empty():
			continue
		var centre := Vector3(float(rec["x"]), Move.LEVEL_HEIGHT, float(rec["z"]))
		var da: Vector2i = Trapdoor.SIDES[sides[0]]
		var db: Vector2i = Trapdoor.SIDES[sides[1]]
		var a := centre + Vector3(da.x, 0, da.y) * 1.9
		var b := centre + Vector3(db.x, 0, db.y) * 1.9
		# Bob up, well away from the panel (out of its line), so ann is not the last one up.
		rig.host.place_player("ann", Move.Body.make(a.x, a.z, 1, Move.LEVEL_HEIGHT))
		rig.host.place_player("bob", Move.Body.make(a.x + da.y * 1.5 + da.x * 1.5, a.z + da.x * 1.5 + da.y * 1.5, 1, Move.LEVEL_HEIGHT))
		rig.settle(1.0)
		var ann := rig.screen("ann")
		ann.yaw = _yaw_to(a, b)
		ann.f = 1.0
		# Across and off (she is held a moment where it cracks: the floor dips under her).
		rig.settle(3.8 / 3.0 + Trapdoor.CRACK_HOLD)
		ann.f = 0.0
		rig.settle(0.3 + 2.0 * delay)
		t.eq(StringName(rig.rec()["state"]), &"cracked", "%s: ann's first walk across cracks it" % tag)
		# Back across: it gives way under her.
		ann.yaw = _yaw_to(b, a)
		ann.f = 1.0
		for _i in ceili(2.0 / DT):
			rig.frame()
			if not rig.pin("ann").is_empty():
				break
		return [rig, sides[1]]
	t.check(false, "%s: a floor with a trapdoor crossed straight" % tag)
	return []

static func _case(t: T, delay: float, pulled: bool) -> void:
	var tag := "%s, %d ms each way" % ["pulled up" if pulled else "dropped", roundi(delay * 1000.0)]
	var got := _fallen(t, delay, tag)
	if got.is_empty():
		return
	var rig: Rig = got[0]
	var ann := rig.screen("ann")
	var pin := rig.pin("ann")
	if not t.check(not pin.is_empty() and rig.status("ann") == &"down", "%s: back across, it gives way: ann is on the lip, down by the run's rule" % tag):
		return
	var at: Move.Body = pin["at"]
	var stand: Move.Body = pin["stand"]
	var fall: Move.Body = pin["fall"]
	var at_v := Vector3(at.x, at.y, at.z)
	# Still pressing forward: on her own screen she stays on the lip.
	var held := 0
	var worst := 0.0
	for _i in ceili((1.0 + 2.0 * delay) / DT):
		rig.frame()
		var c := rig.screen("ann").link.client()
		var block: Variant = (c.latest as Dictionary).get("dangers") if c.latest is Dictionary else null
		if DangerFx.block_holds(block, "ann", c.clock.host_time(rig.now)) and rig.screen_body("ann").distance_to(at_v) < 0.5:
			held += 1
			worst = maxf(worst, rig.screen_body("ann").distance_to(at_v))
	t.check(held > 10 and worst <= SAME, "%s: her own screen holds her on the lip whatever she presses (%d frames, at most %.3f m off)" % [tag, held, worst])
	var eye := rig.screen_body("ann").y + preload("res://client/eye_height.gd").DOWN - Move.LEVEL_HEIGHT
	t.check(eye > 0.05 and eye < 0.3, "%s: her eye is at the lip (%.2f m over the floor)" % [tag, eye])
	ann.f = 0.0
	if pulled:
		rig.host.place_player("bob", Move.Body.make(stand.x, stand.z, 1, Move.LEVEL_HEIGHT))
		rig.settle(0.3 + 2.0 * delay)
		rig.screen("bob").use = true
		rig.settle(Run.HEAL_TIME + 0.8 + 2.0 * delay)
		rig.screen("bob").use = false
		rig.settle(0.3 + 2.0 * delay)
		var sv := Vector3(stand.x, stand.y, stand.z)
		t.eq(rig.status("ann"), &"ok", "%s: bob holding F beside her pulls her up (the run's heal)" % tag)
		t.check(rig.screen_body("ann").distance_to(sv) <= SAME and rig.host_body("ann").distance_to(sv) <= SAME,
			"%s: she stands on the stand spot on her screen and the host (%.3f, %.3f m off)" % [tag, rig.screen_body("ann").distance_to(sv), rig.host_body("ann").distance_to(sv)])
	else:
		rig.settle(Trapdoor.LIP + 0.6 + 2.0 * delay)
		var fv := Vector3(fall.x, fall.y, fall.z)
		t.eq(rig.status("ann"), &"out", "%s: nobody pulls: out by the run's rule" % tag)
		t.check(fall.level == 0 and rig.screen_body("ann").distance_to(fv) <= SAME and rig.host_body("ann").distance_to(fv) <= SAME,
			"%s: she lies on the floor below at the fall spot on her screen and the host (%.3f, %.3f m off)" % [tag, rig.screen_body("ann").distance_to(fv), rig.host_body("ann").distance_to(fv)])
		t.eq(rig.status("bob"), &"ok", "%s: bob is still up (no wipe)" % tag)
	t.eq(rig.host.stats.clamped_inputs, 0, "%s: the host never refuses a step" % tag)

func test_ledge_over_the_network_pulled_up(t: T) -> void:
	_with_deck(func() -> void:
		_case(t, 0.0, true)
		_case(t, 0.2, true))

func test_ledge_over_the_network_dropped(t: T) -> void:
	_with_deck(func() -> void:
		_case(t, 0.0, false)
		_case(t, 0.2, false))
