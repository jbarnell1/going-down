# INK1: a stamp at the Annex's second desk over a real link. The host does not say whose hand it has on the stamp, so the screen
# works it out (client/dangers/signatures_view.gd _stamping). Here the real host (net/host.gd) and the real client (net/client.gd)
# talk over a link with delay, jitter and loss (net/transport.gd), the screen is driven as client/main.gd drives it, and each frame
# is compared with what the host really has: a hold the screen only supposes never stands for long, and never without F.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Assignment = preload("res://sim/assignment.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const NetSession = preload("res://net/session.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const View = preload("res://client/dangers/signatures_view.gd")
const Prop = preload("res://tests/prop_signatures.gd")
const Worker = preload("res://tests/bed_worker.gd")

const FRAME := 1.0 / 60.0
const PRESS_AGAIN := 0.25   # (client/main.gd's)

## "a" at the second desk with the signed form, over the link asked for, and "b" by the lift, so that the run goes on when "a" falls.
class Link:
	var rules: Prop.HostRules   # (kept: a Callable of it does not)
	var net: Transport.MemoryNetwork
	var host: Host
	var clients := {}
	var view: DangersView
	var seat: Move.Body
	var facing := 0.0
	var body: Move.Body
	var yaw := 0.0
	var g := 0.0
	var use := false
	var _press := false
	var _op := -1
	var _sent := -INF
	var whole: Run.RunPlayer = null
	var _mend: Array = []   # [when, the link as it was]

	func _init(seed: String, delay: float, jitter := 0.0, loss := 0.0) -> void:
		rules = Prop._rules(true)
		net = Transport.MemoryNetwork.new(seed)
		host = Host.new(net.connect_peer("host"), "dk-net", ["a", "b"] as Array[String], 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
		host._trusted["a"] = true   # (it is put at the desk, not walked there)
		for id: String in ["a", "b"]:
			clients[id] = Client.new(net.connect_peer(id), "host", id, 0.0)
			clients[id].floor_deck = rules.deck
		view = DangersView.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(view)
		view.setup({})
		view.me = "a"
		view.f_told = true
		for _k in 2400:
			frame()
			if not Assignment.of_floor(host.state.dangers).is_empty() and host.state.phase == &"unloading":
				break
		var two: Dictionary = parts()["two"]
		seat = Worker.spot(two, 0.0, Rules.DESK_DEEP + Rules.SEAT)
		var aim := Rules.aim_point(two)
		facing = atan2(-(aim.x - seat.x), -(aim.z - seat.z))
		for pair: Array in [["host", "a"], ["a", "host"]]:
			net.set_link(pair[0], pair[1], Transport.LinkConfig.make(delay, jitter, loss))

	func parts() -> Dictionary:
		return Rules.parts_of(host.state.dangers.records)

	func player() -> Run.RunPlayer:
		return Host._find_run_player(host.state, "a")

	## One frame of client/main.gd: F's own moment, the input, the host, the snapshots, the screen.
	func frame() -> void:
		g += FRAME
		net.now = g
		if not _mend.is_empty() and g >= float(_mend[0]):
			net.set_link("a", "host", _mend[1])
			_mend = []
		if _press:
			_press = false
			view.let_go()
			if view.press >= 0:
				_op = view.press
				_sent = g
				view.went_down()
		elif use and g - _sent >= PRESS_AGAIN and view.press_again and view.here:
			_op = view.press
			_sent = g
			view.asked()
		host.update(g)
		for id: String in clients:
			var c: Client = clients[id]
			c.receive(g)
			var lf := Client.LocalFrame.new()
			var p := Host._find_run_player(host.state, id)
			lf.body = body if id == "a" and body != null else (p.body if p != null else Move.Body.make(0.0, 0.0, 0, 0.0))
			if id == "a":
				lf.yaw = yaw
				lf.use = use
				if _op >= 0:
					lf.inv_op = "lock"
					lf.inv_arg = _op
					_op = -1
			c.frame(g, lf)
		if body != null:
			see()

	func see() -> void:
		var c: Client = clients["a"]
		view.to_host = 2.0 * NetSession.TICK + c.clock.rtt_best() * 0.5
		view.holding = use
		view.look = {}
		for p: Dictionary in c.latest["players"]:
			if p["id"] == "a" and str(p["status"]) == "ok":
				var eye := Vector3(body.x, body.y + 1.65, body.z)
				var d := Rules.aim_point(parts()["two"]) - eye
				view.look = {"at": eye, "yaw": yaw, "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": body.level}
		view.update(c.latest.get("dangers"), c.clock.host_time(g), null, FRAME)

	func run(secs: float) -> void:
		for _k in roundi(secs / FRAME):
			frame()

	## The desk warm, "a" at it with the form signed, the ink dry at host time `dry`.
	func lay(dry: float) -> void:
		var two: Dictionary = parts()["two"]
		var form: Dictionary = parts()["form"]
		two["state"] = "warm"
		two["k"]["seen"] = host.state.t
		form["state"] = "carried"
		form["k"]["who"] = "a"
		form["k"]["seen"] = host.state.t
		form["k"]["at"] = seat
		form["k"]["hold"] = null
		form["n"][Rules.SIGNED] = 1
		form["n"][Rules.WHO] = Rules.tag("a")
		form["n"][Rules.DRY_AT] = dry
		body = seat
		yaw = facing

	func held() -> bool:
		var h: Variant = parts()["form"]["k"]["hold"]
		return h != null and str(h[0]) == "a"

	func filed() -> bool:
		return str(parts()["form"]["state"]) == "filed"

	## What becomes of it on the host, or of the hand here.
	func befalls(what: String) -> void:
		match what:
			"let go":
				use = false
			"turned away":
				yaw = facing + deg_to_rad(100.0)
			"stepped away":
				var aim := Rules.aim_point(parts()["two"])
				var out := Vector2(seat.x - aim.x, seat.z - aim.z).normalized() * 2.3
				body = Move.Body.make(aim.x + out.x, aim.z + out.y, seat.level, seat.y)
			"fell":
				whole = player().copy()
				var i := host.state.players.find(player())
				var s := host.state.copy()
				s.players = s.players.duplicate()
				var ev: Array[Dictionary] = []
				Run._go_down(s, s.players, i, s.t, &"health", ev)
				host.state = s
			"form gone":
				var form: Dictionary = parts()["form"]
				form["k"]["who"] = ""
				form["n"][Rules.WHO] = 0
				Rules._home(form)
				form["state"] = "tray"
				form["k"]["hold"] = null
			"desk cooled":
				parts()["two"]["state"] = "cold"
			"first word lost":
				var none := net.link("a", "host").copy()
				_mend = [g + 0.2, net.link("a", "host")]
				none.loss = 1.0
				net.set_link("a", "host", none)

	func mended() -> void:
		if whole != null:
			var s := host.state.copy()
			s.players = s.players.duplicate()
			whole.body = seat
			s.players[s.players.find(player())] = whole
			for i in s.players.size():
				if s.players[i].id == "a":
					s.players[i] = whole
			host.state = s
			whole = null

	## F down with `wet` s of ink left, `what` from `at` s after it: {promised: the longest (s) "HOLD F  STAMP" stood with F down and no
	## hand on it at the host, after: the same once the host had ended or refused it, took: whether the host ever had it, said: whether
	## the screen went on saying it once the host had F's word, up: frames it stood with F up and the ink dry}.
	func stamp(wet: float, what := "", at := 0.0) -> Dictionary:
		mended()
		use = false
		body = seat
		yaw = facing
		var due := g + 0.5 + 3.0 * net.link("host", "a").delay + 2.0 * net.link("host", "a").jitter
		lay(host.host_time(due) + wet)
		run(due - g)
		var out := {"longest": 0.0, "took": false, "filed": false, "up": 0, "foretold": false, "before": view.press_prompt}
		_press = true
		use = true
		var from := g
		var alone := 0.0
		var done := false
		while g - from < 4.5:
			if what != "" and not done and g - from >= at - 1e-6:
				done = true
				befalls(what)
			if g - from > 3.8:
				use = false
			frame()
			out["took"] = out["took"] or held()
			out["filed"] = out["filed"] or filed()
			var says: bool = view.press_prompt == View.STAMP
			if g - from < 2.5 * FRAME:
				out["foretold"] = view._views[int(parts()["two"]["id"])]._stamps
			if use and says and not held():
				alone += FRAME
				out["longest"] = maxf(out["longest"], alone)
			else:
				alone = 0.0
			if not use and says and Rules.wet_left(parts()["form"], (clients["a"] as Client).clock.host_time(g)) <= 0.0:
				out["up"] += 1
		return out

	func close() -> void:
		view.free()

## [one way (s), jitter, loss, [ink left as F goes down, what befalls it, how long after F; whether the host files it (null: chance)]].
const LINKS := [
	[0.04, 0.0, 0.0, [[0.4, "turned away", 0.75, false], [0.4, "desk cooled", 0.75, false], [-0.05, "", 0.0, true]]],
	[0.25, 0.0, 0.0, [[0.75, "", 0.0, true], [0.4, "let go", 0.75, false], [0.4, "form gone", 0.0, false], [0.03, "", 0.0, false], [0.15, "", 0.0, true]]],
	[0.12, 0.04, 0.2, [[0.75, "", 0.0, null], [0.05, "first word lost", 0.0, false], [0.4, "stepped away", 0.75, false], [0.4, "fell", 0.75, false]]],
]

func test_a_supposed_hold_never_sticks(t: T) -> void:
	for link: Array in LINKS:
		var l := Link.new("ln-0", link[0], link[1], link[2])
		l.lay(0.0)
		l.run(3.0)
		var slow: float = link[0] + link[1] + (0.0 if link[2] == 0.0 else 0.2)
		for row: Array in link[3]:
			var got := l.stamp(row[0], row[1], row[2])
			var name := "%.0f ms, %.0f %% lost, ink for %.2f s%s" % [link[0] * 1000.0, link[2] * 100.0, row[0], ", %s after %.2f s" % [row[1], row[2]] if row[1] != "" else ""]
			if row[3] != null:
				t.eq(got["filed"], row[3], "%s: whether the host files it" % name)
			t.eq(got["up"], 0, "%s: with F up and the ink dry nothing asks for F" % name)
			var most := Rules.STAMP + DangersView.FULL_FOR + 0.1 if row[1] == "first word lost" else slow + 0.15
			t.check(got["longest"] <= most, "%s: \"%s\" stood %.2f s with no hand on it at the host, at most %.2f" % [name, View.STAMP, got["longest"], most])
			if link[2] == 0.0 and row[1] == "":
				t.check(got["took"] or not got["foretold"] and got["before"] != View.STAMP, "%s: what it promised was so (%s)" % [name, got])
		l.close()
