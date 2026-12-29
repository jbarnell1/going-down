# WA1, the wrong address, the Hanging Ward's required job (sim/dangers/wrong_address.gd, sim/ward/phone_line.gd, sim/assignment.gd).
#   1. Where: the exchanges in two houses each farther than the last, the button's behind both, never the lift's or the Rigger's; at
#      a wall somebody can stand at, reached on foot with the drawbridge up; nothing else under their F; the Ward only read; the few
#      Wards without a fair pair ask for pay alone.
#   2. The line: whole from the lift's house to the button, over every walkway a walker takes and no drawbridge, never at a corner a
#      line of the Rigger's hangs from, nor by a walkway's ropes, nor before the lift; the same from the wire's records.
#   3. The rules: the parts of a crank add up and never run back; the second only after the first; done for good.
#   4. A real game: the lift waits for it; whoever is taken, leaves or comes late loses nothing of it; a crank is one noise to the
#      Rigger, and with the job there and nobody cranking the game is the game it was, tick for tick.
#   5. How long it takes somebody who has never seen the floor, and what becomes of whoever cranks and then runs.
#   6. The block's bytes with eight players.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/prop_wrong_address.gd")
const Beside = preload("res://tests/prop_counterweight.gd")
const Rules = preload("res://sim/dangers/wrong_address.gd")
const Line = preload("res://sim/ward/phone_line.gd")
const Assignment = preload("res://sim/assignment.gd")
const Run = preload("res://sim/run.gd")
const Rng = preload("res://sim/rng.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Settings = preload("res://sim/settings.gd")
const Stamina = preload("res://sim/stamina.gd")
const Dangers = preload("res://sim/dangers.gd")
const Api = preload("res://sim/dangers/api.gd")
const Ward = preload("res://sim/ward/state.gd")
const House = preload("res://sim/ward/house.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Client = preload("res://net/client.gd")
const Session = preload("res://net/session.gd")
const Transport = preload("res://net/transport.gd")
const Protocol = preload("res://net/protocol.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Roam = preload("res://sim/ward/roam.gd")
const Route = preload("res://client/ward/route.gd")
const RiggerGraph = preload("res://sim/ward/rigger_graph.gd")
const View = preload("res://client/dangers/wrong_address_view.gd")

const DT := 0.05
const EYE := 1.65

# --- one Ward, by hand -----------------------------------------------------------------------------------------------

static var _wards := {}

static func ward_of(seed: String) -> Ward:
	if not _wards.has(seed):
		if _wards.size() > 60:
			_wards.clear()
		_wards[seed] = Beside.ward_of(seed)
	return _wards[seed]

## The exchanges of a Ward as the game places them: after its counterweight.
## The counterweight of that floor, which is there first.
static func weight_of(ward: Ward, seed: String, tuning: Settings.Values = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = Beside.place_on(ward, seed, tuning)
	for r in out:
		r["kind"] = "counterweight"
	return out

static func place_on(ward: Ward, seed: String, tuning: Settings.Values = null) -> Array[Dictionary]:
	var p := Api.Place.new()
	p.ward = ward
	p.place = &"ward"
	p.depth = HostRules.WARD_DEPTH
	p.floor_seed = seed
	p.tuning = tuning
	p.taken = weight_of(ward, seed, tuning)
	p.rng = Rng.make_rng(seed + ":danger:wrong_address")
	var out := Rules.new().place(p)
	for i in out.size():
		out[i].merge({"id": i, "kind": Rules.KIND, "since": 0.0})
	return out

## Where somebody stands to crank it (feet).
static func stand_of(rec: Dictionary, out := Rules.STAND) -> Vector3:
	return Rules.point_of(rec, Vector3(0, 0, out))

## Both exchanges stepped by hand.
class Sim:
	var ward: Ward
	var kind := Rules.new()
	var recs: Array[Dictionary]
	var t := 10.0
	var who := {}
	var asks: Array = []

	func _init(seed := "wa-1", ids: Array = ["a"]) -> void:
		ward = Me.ward_of(seed)
		recs = Me.place_on(ward, seed)
		for id: String in ids:
			var w := Api.Who.new()
			w.id = id
			w.up = true
			w.body = Move.Body.make(0, 0, 0, ward.lift_door().y)
			who[id] = w

	func tick(n := 1) -> void:
		for _i in n:
			for i in recs.size():
				var k := Api.Tick.new()
				k.t = t
				k.dt = Me.DT
				k.phase = &"away"
				k.place = &"ward"
				k.ward = ward
				k.records = recs
				for id: String in who:
					k.players.append(who[id])
				var ask := Api.Asks.new()
				ask.t = t
				ask._do = func(op: StringName, _r: Dictionary, a: Array) -> bool:
					asks.append([t, op, a])
					return true
				var copy: Dictionary = recs[i].duplicate(true)
				kind.step(copy, k, ask)
				recs[i] = copy
			for w: Api.Who in who.values():
				w.press = -1
			t += Me.DT

	func at(id: String, i: int) -> void:
		var w: Api.Who = who[id]
		var p := Me.stand_of(recs[i])
		var hub := Rules.hub_of(recs[i])
		w.body = Move.Body.make(p.x, p.z, 0, p.y)
		w.yaw = atan2(p.x - hub.x, p.z - hub.z)

	func hold(id: String, i: int, s: float) -> void:
		at(id, i)
		(who[id] as Api.Who).press = Rules.FIRST + i
		(who[id] as Api.Who).use = true
		tick(roundi(s / Me.DT))
		(who[id] as Api.Who).use = false
		tick(6)

	func states() -> Array:
		return recs.map(func(r: Dictionary) -> String: return str(r["state"]))

	func far(i: int) -> float:
		return Rules.cranked(recs[i], t)

	func noises() -> Array:
		return asks.filter(func(a: Array) -> bool: return a[1] == &"noise")

# --- 1. where ----------------------------------------------------------------------------------------------------------

func test_where_they_are(t: T) -> void:
	var seeds := 12 if t.quick else (300 if t.full else 100)
	var without: Array[int] = []
	var far := PackedFloat32Array()
	var walked := 0
	for i in seeds:
		var seed := "wa-%d" % i
		var w := ward_of(seed)
		var before := JSON.stringify(w.snapshot(0.0)) + str(w.layout)
		var recs := place_on(w, seed)
		t.eq(JSON.stringify(w.snapshot(0.0)) + str(w.layout), before, "%s: the Ward is only read" % seed)
		if recs.is_empty():
			without.append(i)
			# Only for want of houses: there are not two, besides the Rigger's, that lie nearer than the button's and have a wall for it
			# beside the counterweight.
			var way: PackedFloat64Array = Line.ways(w, 0)["far"]
			var fit := range(1, w.houses.size()).filter(func(h: int) -> bool: return h != w.lair and h != w.station_house and way[h] < way[w.station_house] and not Rules.spots(w, h, weight_of(w, seed)).is_empty())
			t.check(fit.size() < 2, "%s: goes without though houses %s would do" % [seed, str(fit)])
			continue
		t.eq(str(place_on(w, seed)), str(recs), "%s: the same from the same seed" % seed)
		var on_foot: PackedFloat64Array = Line.ways(w, 0)["far"]
		var a := int(recs[0]["n"][Rules.HOUSE])
		var b := int(recs[1]["n"][Rules.HOUSE])
		t.check(0.0 < on_foot[a] and on_foot[a] < on_foot[b] and on_foot[b] < on_foot[w.station_house], "%s: each house farther than the last (%d, %d, %d)" % [seed, a, b, w.station_house])
		t.check(not w.lair in [a, b], "%s: not the house the Rigger lives under" % seed)
		var length := 0.0
		for leg in Rules.legs(w, recs):
			length += leg.length()
		far.append(length)
		for r in recs:
			var h: House = w.houses[int(r["n"][Rules.HOUSE])]
			var at := stand_of(r)
			var inside := h.to_local(at)
			t.check(h.room_at(0, Vector3(inside.x, 1.0, inside.z)) != &"" and absf(inside.y) < 0.02, "%s: on the ground floor, indoors" % seed)
			t.check(w.walk_clear(at, at) and not Rules.Weight.door_near(w, at), "%s: somebody can stand there, and F works nothing else" % seed)
			t.check(int(w.hide_in_reach(at)[0]) < 0, "%s: at no hide" % seed)
			for k in 12:
				var off := at + Vector3(0.4, 0, 0).rotated(Vector3.UP, TAU * k / 12.0)
				t.check(not w.walk_clear(off, off) or not Rules.Weight.door_near(w, off), "%s: nor a step beside that spot" % seed)
			for g: Dictionary in w.hang_points:
				t.check(at.distance_to(g.at) >= Rules.FROM_HANG - 0.01, "%s: not under where somebody hangs" % seed)
			# There is always a room of that house his hand cannot come to from the opening it comes in by.
			for o: Dictionary in h.openings():
				if int(o.get("storey", 0)) == 0:
					t.check(h.reachable_areas(o).size() < (h.rooms_by_level[0] as Array).size() or (h.plan.storeys as Array).size() > 1, "%s: a room out of his reach" % seed)
		if i < (3 if t.quick else 60):
			walked += 1
			t.check(not w.bridge_lowered, "(the drawbridge is up)")
			var from := w.lift_door() + Vector3(0, 0, 1.2)
			for r: Dictionary in recs as Array + [{"stand": w.station}]:
				var to: Vector3 = r["stand"] if r.has("stand") else stand_of(r)
				var way := Route.find(w, from, Vector2(to.x, to.z), 0.4, 60000, 0, null, to.y)
				t.check(not way.is_empty(), "%s: a way on foot from the last stop" % seed)
				from = to
	far.sort()
	t.check(without.size() * 100 <= seeds * 10, "a pair in all but a few Wards (%d of %d without: %s)" % [without.size(), seeds, str(without)])
	t.check(walked > 0, "(walked)")
	if not far.is_empty():
		t.note("%d of %d Wards without; the line %.0f m long in the middle, %.0f to %.0f" % [without.size(), seeds, far[far.size() / 2], far[0], far[-1]])

func test_only_the_ward_and_only_with_jobs(t: T) -> void:
	t.check(not Dangers.data_enabled().has(&"wrong_address") and not Dangers.resolve(["all"]).has(&"wrong_address"), "it is not one of the dangers")
	t.eq(Dangers.info(&"wrong_address")["places"], ["ward"], "the Hanging Ward's only")
	var off := Game.new("wa-off", ["a"], false)
	t.eq([off.recs().size(), Run.job_missing(off.host.state)], [0, false], "without jobs there is none")
	var clock := Settings.make({"ward.lift_clock": 1})
	t.check(place_on(ward_of("wa-1"), "wa-1", clock).is_empty(), "nor where the car comes by the clock and nobody calls it")

# --- 2. the line -------------------------------------------------------------------------------------------------------

func test_the_line(t: T) -> void:
	var seeds := 12 if t.quick else 300
	var ropes := INF
	var corners := INF
	for i in seeds:
		var seed := "wa-%d" % i
		var w := ward_of(seed)
		var recs := place_on(w, seed)
		if recs.is_empty():
			continue
		var legs := Rules.legs(w, recs)
		t.eq(legs.size(), 3, "%s: three legs" % seed)
		# From one stop to the next, and what each ends at.
		var board := (w.houses[0] as House).to_world(Vector3(Line.board_of(w.houses[0]).x, Line.BOARD_UP, 0))
		t.check(legs[0].pts[0].distance_to(board) < 0.4, "%s: it begins beside the front door of the lift's house" % seed)
		for k in 3:
			var end: Vector3 = Rules.point_of(recs[k], Vector3.ZERO) if k < 2 else w.station
			t.check(Vector2(legs[k].pts[-1].x - end.x, legs[k].pts[-1].z - end.z).length() < 0.15, "%s: leg %d ends at its stop" % [seed, k])
			if k > 0:
				t.check(legs[k].pts[0].distance_to(legs[k - 1].pts[-1]) < 0.02, "%s: and the next begins there" % seed)
			var on := legs[k]
			for j in on.kinds.size():
				var a := on.pts[j]
				var b := on.pts[j + 1]
				if on.kinds[j] == Line.SPAN:
					# Over the middle of a walkway that is no drawbridge.
					var best := INF
					for e: Dictionary in w.layout.bridges:
						var p: Array = e.path[0]
						var q: Array = e.path[-1]
						var u := Vector2(p[0], p[1])
						var v := Vector2(q[0], q[1])
						var mid := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
						var off := Geometry2D.get_closest_point_to_segment(mid, u, v).distance_to(mid)
						if off < 0.3:
							t.check(e.kind != "winch", "%s: over no drawbridge" % seed)
							best = minf(best, off)
					t.check(best < 0.2, "%s: a span over a walkway's middle (%.2f)" % [seed, best])
					ropes = minf(ropes, 0.73 - best)
				if on.kinds[j] == Line.OUT or on.kinds[j] == Line.SPAN:
					for id in w.houses.size():
						var foot := (w.houses[id] as House).support_corner(w.layout.houses[id])
						var top := foot + Vector3.UP * 6.0
						var got := Geometry3D.get_closest_points_between_segments(a, b, foot, top)
						corners = minf(corners, got[0].distance_to(got[1]))
				if on.houses[j] == 0 and on.kinds[j] == Line.OUT:
					var q := (w.houses[0] as House).to_local(a.lerp(b, 0.5))
					t.check(not (q.x < -(w.houses[0] as House).floor_bounds.size.x * 0.5 and q.z > 0.5 and q.z < (w.houses[0] as House).floor_bounds.size.y - 0.5), "%s: not along the lift's wall" % seed)
		# What a screen makes of the records that were sent is the same line.
		var sent: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers({"r": recs.map(func(r: Dictionary) -> Dictionary: return _plain(r)), "solids": []}))))
		var there := Rules.legs(w, Rules.parts_of(sent["r"]))
		var off := 0.0
		for k in 3:
			for j in legs[k].pts.size():
				off = maxf(off, legs[k].pts[j].distance_to(there[k].pts[j]))
		t.check(off < 0.001, "%s: the same line on every screen (%.4f m)" % [seed, off])
	t.check(ropes >= 0.5, "half a metre and more from the ropes beside a walkway (%.2f m)" % ropes)
	t.check(corners >= 0.9, "and from every line of the Rigger's (%.2f m)" % corners)
	t.note("nearest a walkway's rope %.2f m, nearest a line he climbs %.2f m" % [ropes, corners])

static func _plain(r: Dictionary) -> Dictionary:
	var out := r.duplicate(true)
	out.erase("k")
	out["state"] = String(out["state"])
	return out

# --- 3. the rules ------------------------------------------------------------------------------------------------------

func test_a_crank_in_parts(t: T) -> void:
	var s := Sim.new()
	t.eq(s.states(), ["lit", "dead"], "it begins with the first lit and the second dead")
	s.hold("a", 1, 4.0)
	t.eq([s.states(), s.noises().size()], [["lit", "dead"], 0], "the second cannot be cranked yet, and is not heard")
	s.hold("a", 0, 1.0)
	var part := s.far(0)
	t.check(part > 0.8 and part < 1.3 and s.states()[0] == "lit", "a second of it (%.2f s)" % part)
	s.tick(400)
	t.eq(s.far(0), part, "it stays there")
	s.hold("a", 0, Rules.CRANK - part + 0.2)
	t.eq(s.states(), ["done", "lit"], "the rest later, and the next is lit")
	t.check(float(s.recs[1]["n"][Rules.LIT_AT]) > 10.0, "since now")
	s.hold("a", 1, Rules.CRANK + 0.2)
	t.eq(s.states(), ["done", "done"], "and both are through")
	s.hold("a", 0, 1.0)
	s.tick(400)
	t.eq([s.states(), Rules.done_of(s.recs)], [["done", "done"], 2], "for good")

## Two keep F down on one crank and the first lets go: the second goes on from there, their screen asking again as it does
## (client/main.gd). Two are no faster than one, nothing is counted twice, and a request that comes after F is up turns nothing.
func test_a_second_hand_goes_on(t: T) -> void:
	var s := Sim.new("wa-1", ["a", "b"])
	for id: String in s.who:
		s.at(id, 0)
		(s.who[id] as Api.Who).use = true
	var t0 := s.t
	var over := -1.0
	var fastest := 0.0
	var was := 0.0
	while s.t - t0 < 8.0 and s.states()[0] != "done":
		if s.t - t0 > 1.0:
			(s.who["a"] as Api.Who).use = false
		for id: String in s.who:
			var w: Api.Who = s.who[id]
			if w.use and s.states()[0] == "lit" and roundi((s.t - t0) / DT) % 5 == 0:
				w.press = Rules.FIRST
		s.tick()
		fastest = maxf(fastest, s.far(0) - was)
		was = s.far(0)
	over = s.t - t0
	t.check(s.states()[0] == "done" and over >= Rules.CRANK - 0.01 and over < Rules.CRANK + 0.7, "the one lets go, the other goes on: through after %.2f s" % over)
	t.check(fastest <= DT + 0.002, "never faster than one hand (%.3f s in a tick)" % fastest)
	t.eq(s.noises().size(), 1, "and as loud as one crank")
	var late := Sim.new()
	late.at("a", 0)
	(late.who["a"] as Api.Who).press = Rules.FIRST
	late.tick(8)
	t.eq([late.states()[0], late.far(0)], ["lit", 0.0], "a request that comes when F is up turns nothing")

## The same by the host and two clients with 200 ms each way, each asking by what its own screen has heard (the view's word).
func test_a_second_hand_with_delay(t: T) -> void:
	var view := View.new()
	for away: bool in [false, true]:
		var g := game(400, ["a", "b"], true, QUIET, 0.2)
		var ids: Array = ["a"] if away else ["a", "b"]
		for id: String in ids:
			g.at(id, 0)
			g.held[id] = true
		var hub := Rules.hub_of(g.recs()[0])
		var t0 := g.now
		var asked := {}
		while g.now - t0 < 10.0 and g.states()[0] != "done":
			if not away and g.now - t0 > 1.4:
				g.held.erase("a")
			# (One alone who looks behind them for half a second.)
			var p: Vector3 = g.bodies["a"]
			g.yaws["a"] = atan2(p.x - hub.x, p.z - hub.z) + (PI if away and absf(g.now - t0 - 1.6) < 0.25 else 0.0)
			for id: String in g.held:
				var there: Variant = (g.clients[id] as Client).latest.get("dangers")
				var mine: Array = Rules.parts_of(there["r"]) if there is Dictionary else []
				if not mine.is_empty() and view.press_again_of(mine[0]) and g.now - float(asked.get(id, -1.0)) >= 0.25:
					asked[id] = g.now
					g.ops[id] = Rules.FIRST
			g.tick()
		var secs := g.now - t0
		t.check(g.states()[0] == "done" and secs > Rules.CRANK and secs < Rules.CRANK + 2.4, "%s: through after %.1f s" % ["looked away and back" if away else "a friend goes on", secs])
	view.free()

func test_who_may_crank(t: T) -> void:
	var s := Sim.new("wa-1", ["a", "b"])
	var a: Api.Who = s.who["a"]
	s.at("a", 0)
	a.yaw += PI
	a.press = Rules.FIRST
	a.use = true
	s.tick(4)
	t.eq(s.states()[0], "lit", "not with the back to it")
	s.at("a", 0)
	a.body.y += 3.0
	a.press = Rules.FIRST
	s.tick(4)
	t.eq(s.states()[0], "lit", "nor from another storey")
	s.at("a", 0)
	a.press = Rules.FIRST
	s.tick(20)
	t.eq(s.states()[0], "turning", "facing it, close: it turns")
	a.up = false
	s.tick(2)
	var left := s.far(0)
	t.check(s.states()[0] == "lit" and left > 0.5, "taken with a hand on it: it stops there (%.2f s)" % left)
	s.hold("b", 0, Rules.CRANK - left + 0.2)
	t.eq(s.states()[0], "done", "and a friend turns it on from there")
	s.hold("b", 1, 0.5)
	s.who.erase("b")
	s.tick(5)
	t.check(s.states()[1] == "lit" and s.far(1) > 0.3, "one who leaves takes nothing of it along")

func test_how_often_it_is_heard(t: T) -> void:
	var s := Sim.new()
	s.hold("a", 0, 0.2)
	t.eq(s.noises().size(), 0, "a touch is not heard")
	s.hold("a", 0, Rules.CRANK)
	t.eq(s.noises().size(), 1, "a whole crank is heard once")
	for n: Array in s.noises():
		t.check(float(n[2][1]) <= 80.0, "no farther than the call of the lift (%.0f m)" % float(n[2][1]))
		var at: Move.Body = n[2][0]
		t.check(Vector2(at.x - (s.who["a"] as Api.Who).body.x, at.z - (s.who["a"] as Api.Who).body.z).length() < 0.01, "where the one who cranks stands")
	t.eq(s.asks.filter(func(q: Array) -> bool: return q[1] == &"cue").map(func(q: Array) -> String: return str(q[2][0])), ["crank", "crank", "through"], "and what the screens are told")
	# As long as the host sets it: one noise for every three seconds of it, the first as soon as ever.
	for row: Array in [[1.0, 1], [2.0, 1], [3.0, 1], [6.0, 2], [9.0, 3], [10.0, 4]]:
		var long := Sim.new()
		long.recs[0]["n"][Rules.TOTAL] = row[0]
		var t0 := long.t
		long.hold("a", 0, float(row[0]) + 0.2)
		t.eq([long.states()[0], long.noises().size()], ["done", row[1]], "a crank of %.0f s" % row[0])
		if not long.noises().is_empty():
			t.check(float(long.noises()[0][0]) - t0 <= Rules.LOUD_FROM + DT + 0.01, "heard from %.2f s on" % (float(long.noises()[0][0]) - t0))

# --- 4. a real game ----------------------------------------------------------------------------------------------------

static func rules_of_the_game(on := true) -> HostRules:
	var saved := Session.deck
	Session.deck = Places.FULL
	var off: Array[String] = []
	if not on:
		off.append("assignments")
	HostRules.test_off = off
	var room := LocalRoom.new()
	room.open_local("wa", "ANA", false)
	room.late_archive_root = ""
	room.start_run()
	HostRules.test_off = [] as Array[String]
	Session.deck = saved
	var rules := room.rules
	room.leave()
	rules._depth = HostRules.WARD_DEPTH
	return rules

## The real host with the game's own rules and a real client for everybody. The test moves the bodies.
class Game:
	const STEP := 0.05
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var clients := {}
	var bodies := {}
	var yaws := {}
	var held := {}
	var gaits := {}
	var calls := {}
	var ops := {}
	var now := 0.0

	func _init(seed: String, ids: Array, on := true, given := {}, delay := 0.0) -> void:
		rules = Me.rules_of_the_game(on)
		net = Transport.MemoryNetwork.new(seed, Transport.LinkConfig.make(delay))
		var roster: Array[String] = []
		roster.assign(ids)
		host = Host.new(net.connect_peer("host"), seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), roster)
		if not given.is_empty():
			host.set_tuning(given, 1)
		host.enable_late_floors("")
		for id in roster:
			join(id)
		secs(0.5)
		for i in roster.size():
			go(roster[i], ward().lift_door() + Vector3(0.4 * float(i % 3 - 1), 0, 1.2 + 0.4 * float(i / 3)))
		secs(1.0)

	func join(id: String) -> void:
		var c := Client.new(net.connect_peer(id), "host", id, now)
		c.floor_deck = rules.deck
		clients[id] = c
		if not bodies.has(id) and player(id) != null:
			var b := player(id).body
			bodies[id] = Vector3(b.x, b.y, b.z)
			yaws[id] = 0.0

	func ward() -> Ward:
		return host._ward_review

	func player(id: String) -> Run.RunPlayer:
		for p in host.state.players:
			if p.id == id:
				return p
		return null

	func recs() -> Array[Dictionary]:
		return Rules.parts_of(host.state.dangers.records if host.state.dangers != null else [])

	func tick(n := 1) -> void:
		for _i in n:
			now += STEP
			net.now = now
			for id: String in clients:
				var c: Client = clients[id]
				c.receive(now)
				if not bodies.has(id):
					continue
				var l := Client.LocalFrame.new()
				var at: Vector3 = bodies[id]
				l.body = Move.Body.make(at.x, at.z, 0, at.y)
				l.yaw = yaws[id]
				l.use = held.has(id)
				l.gait = gaits.get(id, "walk")
				l.call = calls.has(id)
				if ops.has(id):
					l.inv_op = "lock"
					l.inv_arg = ops[id]
				var f := c.frame(now, l)
				if f != null and f.placed != null:
					bodies[id] = Vector3(f.placed.x, f.placed.y, f.placed.z)
			ops = {}
			calls = {}
			host.update(now)

	func secs(s: float) -> void:
		tick(ceili(s / STEP - 1e-6))

	func until(done: Callable, limit: float) -> bool:
		var end := now + limit
		while now < end:
			if done.call():
				return true
			tick()
		return done.call()

	func go(id: String, at: Vector3, face := Vector3.INF) -> void:
		bodies[id] = at
		host.place_player(id, Move.Body.make(at.x, at.z, 0, at.y))
		if face != Vector3.INF:
			yaws[id] = atan2(at.x - face.x, at.z - face.z)

	func at(id: String, i: int) -> void:
		go(id, Me.stand_of(recs()[i]), Rules.hub_of(recs()[i]))
		tick(2)

	## F pressed at exchange `i` and kept down for `s` seconds.
	func crank(id: String, i: int, s := Rules.CRANK + 0.4) -> void:
		ops[id] = Rules.FIRST + i
		held[id] = true
		secs(s)
		held.erase(id)
		tick(7)

	## Walked there by the Ward's own floor (m/s `pace`); false when there is no way, or they were taken on it.
	func walk(id: String, to: Vector3, near := 0.4, pace := Stamina.WALK_SPEED) -> bool:
		var way := Route.find(ward(), bodies[id], Vector2(to.x, to.z), near, 25000, 0, null, to.y)
		var k := 1
		while k < way.size():
			var left := pace * STEP
			while k < way.size() and left > 0.0:
				var d: Vector3 = way[k] - bodies[id]
				if d.length() <= left:
					left -= d.length()
					bodies[id] = way[k]
					k += 1
				else:
					bodies[id] += d.normalized() * left
					left = 0.0
				if d.length() > 0.01:
					yaws[id] = atan2(-d.x, -d.z)
			tick()
			if taken(id):
				return false
		return not way.is_empty()

	func taken(id: String) -> bool:
		return ward().webbed.has(id) or player(id).status != &"ok"

	func states() -> Array:
		return recs().map(func(r: Dictionary) -> String: return str(r["state"]))

	func events(type: String) -> Array:
		return host.event_log.map(func(row: Variant) -> Dictionary: return row.e).filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)

## A ward of the game that has the job, from `first` on.
static func game(first: int, ids: Array, on := true, given := {}, delay := 0.0) -> Game:
	for k in 12:
		var g := Game.new("wa-game-%d" % (first + k), ids, on, given, delay)
		if not on or not g.recs().is_empty():
			return g
	return null

## No noise of a crank reaches him: for what has nothing to do with him.
const QUIET := {"danger.wrong_address.loud": 0}

func test_the_lift_waits_for_it(t: T) -> void:
	var g := game(0, ["a", "b"], true, QUIET)
	var job := Assignment.of_floor(g.host.state.dangers)
	t.eq([job["job"], job["part"], job["of"], Run.job_missing(g.host.state)], [&"wrong_address", 0, 2, true], "the floor's job")
	t.eq([Assignment.line(job), Assignment.open_text(job), Assignment.refusal(job), Assignment.refusal(job, 120)],
		["EXCHANGES 0/2", "CALL LINE DEAD.", "THE CALL LINE IS DEAD.", "120 MORE TO RECORD. THE CALL LINE IS DEAD."], "what the signs say")
	var press := func() -> int:
		var before := g.events("callRefused").size()
		g.go("a", g.ward().station)
		g.tick(2)
		g.calls["a"] = true
		g.secs(0.5)
		return g.events("callRefused").size() - before
	g.host.state.floor_earned = float(g.host.state.floor_needed)
	t.eq(press.call(), 1, "a call before it is refused")
	t.eq(str(g.host.state.phase), "away", "and nothing comes")
	g.at("a", 0)
	g.crank("a", 0)
	t.eq([g.states(), Assignment.line(Assignment.of_floor(g.host.state.dangers))], [["done", "lit"], "EXCHANGES 1/2"], "the first")
	t.eq(press.call(), 1, "still refused")
	g.at("b", 1)
	g.crank("b", 1)
	t.eq([g.states(), Run.job_missing(g.host.state)], [["done", "done"], false], "and with the second it is done, by whom it may")
	t.eq(Assignment.line(Assignment.of_floor(g.host.state.dangers)), "CALL LINE DONE", "and says so")

func test_nothing_is_lost(t: T) -> void:
	var g := game(20, ["a", "b"], true, QUIET)
	g.at("a", 0)
	g.ops["a"] = Rules.FIRST
	g.held["a"] = true
	g.secs(1.5)
	var part := Rules.cranked(g.recs()[0], g.host.state.t)
	t.check(g.states()[0] == "turning" and part > 1.0 and part < 2.0, "half a crank (%.2f s)" % part)
	# The one who cranks is taken with a hand on it.
	g.ward().web_catch("a", g.bodies["a"], g.host.state.t, {}, false)
	g.tick(2)
	part = Rules.cranked(g.recs()[0], g.host.state.t)
	t.check(g.states()[0] == "lit" and part > 1.0, "it stops there (%.2f s)" % part)
	g.secs(3.0)
	t.eq(snappedf(Rules.cranked(g.recs()[0], g.host.state.t), 0.001), snappedf(part, 0.001), "taken: it stays where it was")
	g.at("b", 0)
	g.crank("b", 0, Rules.CRANK - part + 0.4)
	t.eq(g.states(), ["done", "lit"], "a friend does the rest")
	# One leaves, and another comes (who comes back is a new peer to the host: net/host.gd _join).
	var lit := float(g.recs()[1]["n"][Rules.LIT_AT])
	g.clients.erase("b")
	g.net.disconnect_peer("b")
	g.secs(4.0)
	t.eq(g.states(), ["done", "lit"], "whoever leaves takes nothing along")
	g.join("c")
	g.secs(1.0)
	var seen: Array = Rules.parts_of(((g.clients["c"] as Client).latest as Dictionary)["dangers"]["r"])
	t.eq(seen.map(func(r: Dictionary) -> String: return str(r["state"])), ["done", "lit"], "whoever comes sees what is lit")
	t.check(absf(float(seen[1]["n"][Rules.LIT_AT]) - lit) < 0.002, "and since when, so the bell rings with everybody's")

## Everything of the world but the job's own records.
static func _world(g: Game) -> String:
	var w := g.host.world()
	if w.get("dangers") is Dictionary:
		var d: Dictionary = (w["dangers"] as Dictionary).duplicate()
		d["r"] = (d["r"] as Array).filter(func(r: Dictionary) -> bool: return str(r["kind"]) != Rules.KIND)
		w["dangers"] = d
		if (d["r"] as Array).is_empty():
			w.erase("dangers")
	return Protocol.world_json(w)

## The job there and nobody at it: the same Rigger, dangers and crew, tick for tick.
func test_the_rest_is_what_it_was(t: T) -> void:
	for k in 1 if t.quick else 3:
		var first := 40 + 10 * k
		var b := game(first, ["a", "b"])
		var a := Game.new(b.host.state.seed, ["a", "b"], false)
		t.eq([a.recs().size(), b.recs().size()], [0, 2], "only one of them has it")
		var house := b.ward().houses[int(b.recs()[0]["n"][Rules.HOUSE])] as House
		var entry := house.to_world(Vector3(house.door.get_center().x, 0.0, 0.8))
		var same := true
		var why := ""
		for n in 500 if t.quick else 1600:
			for g: Game in [a, b]:
				if n == 20:
					g.go("a", entry)
				if n == 40 or n == 900:
					g.host.test_ward_noise(entry)
				if n > 60:
					g.bodies["b"] = g.ward().lift_door() + Vector3(0.3 * sin(n * 0.1), 0, 1.2)
				g.tick()
			if same and _world(a) != _world(b):
				same = false
				var x := _world(a)
				var y := _world(b)
				var c := 0
				while c < mini(x.length(), y.length()) and x[c] == y[c]:
					c += 1
				why = "tick %d: %s | %s" % [n, x.substr(maxi(0, c - 60), 140), y.substr(maxi(0, c - 60), 140)]
		t.check(same, "the world is the same but for the job (%s)" % why)
		t.check(not a.events("ward_line_loaded").is_empty(), "(and the Rigger came)")
	var src := FileAccess.get_file_as_string("res://sim/dangers/wrong_address.gd")
	t.check(not src.contains("resident()") and not src.contains("encounter") and not Dangers.RESIDENT_READERS.has(&"wrong_address"), "the job asks nothing of him")

## A crank is to him what the lift's call is: the line of that house loads, and no more often than the noise is made.
func test_the_crank_draws_him(t: T) -> void:
	var came := 0
	var of := 0
	for k in 2 if t.quick else 12:
		var g := game(100 + 10 * k, ["a"])
		g.at("a", 0)
		of += 1
		g.crank("a", 0, 1.0)
		var loaded := g.events("ward_line_loaded")
		came += 1 if not loaded.is_empty() and int(loaded[0].get("house", -1)) == int(g.recs()[0]["n"][Rules.HOUSE]) else 0
	t.check(came * 2 >= of, "he comes to the house of the one who cranks (%d of %d)" % [came, of])
	t.note("the first crank drew him in %d of %d Wards" % [came, of])

## Somebody alone at the crank of exchange `i`, walked off afterwards over the way they came: "stays" turns it to the end whatever they
## hear; else they let go when his line loads, wait until he has gone, and come back for the rest. {"came", "taken", "secs", "parts"}.
const WHEN_DONE := 0
const AT_ONCE := 1
const NEVER := 2
## How long somebody who hears him goes on turning before they let go.
const REACTS := 0.6

static func at_the_crank(g: Game, i: int, how: int) -> Dictionary:
	var out := {"came": false, "taken": false, "secs": 0.0, "parts": 0, "done": false}
	var rec: Dictionary = g.recs()[i]
	var stand := stand_of(rec)
	var h: House = g.ward().houses[int(rec["n"][Rules.HOUSE])]
	# The house before it on the way: its gallery is where they came from.
	var before := 0 if i == 0 else int(g.recs()[0]["n"][Rules.HOUSE])
	var last: Array = Line.crossings(g.ward(), before, int(rec["n"][Rules.HOUSE]))[-1]
	var edge: Dictionary = g.ward().layout.bridges[last[0]]
	var far: Array = edge.path[0] if last[1] else edge.path[-1]
	var away := Vector3(far[0], far[2], far[1])
	var t0 := g.now
	for _try in 8:
		g.go("a", stand, Rules.hub_of(rec))
		g.tick(2)
		g.ops["a"] = Rules.FIRST + i
		g.held["a"] = true
		out["parts"] += 1
		g.until(func() -> bool:
			return g.states()[i] == "done" or g.taken("a") or (how == AT_ONCE and g.ward().encounter != &"idle"), Rules.CRANK + 1.0)
		if how == AT_ONCE and g.states()[i] != "done":
			g.secs(REACTS)
		g.held.erase("a")
		if how == NEVER:
			out["done"] = g.states()[i] == "done"
			# (Somebody alone who is taken ends the floor: its records go with it.)
			g.until(func() -> bool: return g.taken("a") or str(g.host.state.phase) != "away", 30.0)
			out["taken"] = g.taken("a") or str(g.host.state.phase) != "away"
			out["came"] = true
			break
		out["came"] = out["came"] or g.ward().encounter != &"idle"
		if g.taken("a") or not g.walk("a", away, 0.8):
			out["taken"] = g.taken("a")
			break
		g.until(func() -> bool: return g.taken("a") or g.ward().encounter == &"idle", 60.0)
		if g.taken("a"):
			out["taken"] = true
			break
		if g.states()[i] == "done":
			out["done"] = true
			break
		if not g.walk("a", stand, 0.4):
			out["taken"] = g.taken("a")
			break
	out["secs"] = g.now - t0
	return out

## A crank brings him, and a player who goes when it is through, or as soon as they hear him, gets away.
func test_whoever_cranks_gets_away(t: T) -> void:
	for how: int in [WHEN_DONE, AT_ONCE, NEVER]:
		if t.quick and how == AT_ONCE:
			continue   # minutes of play for each crank
		var of := 0
		var came := 0
		var taken := 0
		var done := 0
		var secs := 0.0
		for k in 1 if t.quick else (12 if t.full else 4):
			var g := game(300 + 10 * k, ["a"])
			for i in 2:
				if i == 1 and g.states()[0] != "done":
					break
				var got := at_the_crank(g, i, how)
				of += 1
				came += int(got["came"])
				taken += int(got["taken"])
				done += int(got["done"])
				secs += got["secs"]
				if got["taken"]:
					break
		t.note("%s: %d cranks, he came %d times, took them %d times, %d connected, %.0f s each" % [["turns it through, then goes", "goes when they hear him", "never goes"][how], of, came, taken, done, secs / of])
		if how == NEVER:
			t.check(taken * 10 >= of * 7, "whoever does not go is taken as a rule (%d of %d)" % [taken, of])
			continue
		t.check(taken * 10 <= of, "nine in ten get away (%d of %d taken)" % [taken, of])
		t.check(came * 2 >= of, "and he came at least every other time")

## Whoever sets off for the call button as the last crank is through hears its bell under way, between a quarter and three quarters of
## the way, and once more within PORCH seconds of the door: by time alone, however long the way is. (How often he puts a ring off is the
## screen's: test_wrong_address_view.)
const PORCH := 4.0
const RING_SOUNDS := 1.3

func test_the_button_is_heard_on_the_way(t: T) -> void:
	var ways := PackedFloat32Array()
	for i in 3 if t.quick else (60 if t.full else 15):
		var seed := "wa-%d" % i
		var w := ward_of(seed)
		var recs := place_on(w, seed)
		if recs.is_empty():
			continue
		w.phase = &"away"
		var h: House = w.houses[w.station_house]
		var door: Vector3 = h.to_world(Vector3(h.door.get_center().x, 0, -0.8))
		var way := Route.find(w, stand_of(recs[1]), Vector2(door.x, door.z), 0.6, 25000, 0, null, door.y)
		if not t.check(not way.is_empty(), "%s: a way to its door" % seed):
			continue
		var secs := 0.0
		for k in range(1, way.size()):
			secs += (way[k] as Vector3).distance_to(way[k - 1]) / Stamina.WALK_SPEED
		ways.append(secs)
		var under_way := false
		var at_door := false
		var at := Rules.BUTTON_FIRST
		while at < Rules.BUTTON_FIRST + Rules.BUTTON_FOR:
			under_way = under_way or (at <= secs * 0.75 and at + RING_SOUNDS >= secs * 0.25)
			at_door = at_door or (at <= secs + 1.0 and at + RING_SOUNDS >= secs - PORCH)
			at += Rules.BUTTON_RING
		t.check(under_way and at_door, "%s: heard under way %s and at the door %s, %.1f s off" % [seed, under_way, at_door, secs])
	ways.sort()
	t.note("from the last exchange to the button's door %.0f to %.0f s, %.0f in the middle" % [ways[0], ways[-1], ways[ways.size() / 2]])

## F pressed on a crank with a door in reach is the crank's, on the host too, and held to the end; F pressed there with the look
## elsewhere is the door's.
func test_the_look_says_which(t: T) -> void:
	var met := 0
	for k in 2 if t.quick else 6:
		var g := game(400 + 10 * k, ["a"], true, QUIET)
		var w := g.ward()
		var rec: Dictionary = g.recs()[0]
		var hub := Rules.hub_of(rec)
		var spot := Vector3.INF
		for i in 400:
			var at := Vector3(hub.x + 0.15 * float(i % 20 - 10), float(rec["y"]), hub.z + 0.15 * float(i / 20 - 10))
			# (A front door: an inner one does not shut on whoever stands in it.)
			if (at + Vector3.UP * EYE).distance_to(hub) < Rules.REACH and w.walk_clear(at, at) and w._walls_clear(at + Vector3.UP, Vector3(hub.x, at.y + 1.0, hub.z)) \
					and int(w._inner_door_near(at)[0]) < 0 and int(w.hide_in_reach(at)[0]) < 0 and Rules.Weight.door_near(w, at):
				spot = at
				break
		if not spot.is_finite():
			continue
		met += 1
		g.go("a", spot, hub)
		g.tick(4)
		var was := w.requested_doors.duplicate()
		g.crank("a", 0)
		t.eq([g.states()[0], w.requested_doors == was], ["done", true], "Ward %d: cranked through, and the door is as it was" % k)
		g.go("a", spot, spot * 2.0 - hub)
		g.tick(4)
		g.held["a"] = true
		g.tick(4)
		g.held.erase("a")
		g.tick(4)
		t.check(w.requested_doors != was, "Ward %d: the look elsewhere, it is the door's" % k)
	t.check(met > 0, "(somebody can stand with both in reach)")

## Whoever stands at a crank, and whoever goes the way they came when it is through, has had one of his sounds within its reach, and its
## snap over, before any of him can be seen past the houses' walls (in whatever direction they look). How the crank stands back for it is
## the screen's (test_wrong_address_view). Only what sounds near them is counted (CARRIES): his lair's own line, far down, is a help and no more.
const SNAP := 0.3
const CARRIES := 25.0

static func _sees(boxes: Array, a: Vector3, b: Vector3) -> bool:
	for row: Array in boxes:
		var p: Vector3 = row[0].to_local(a)
		var q: Vector3 = row[0].to_local(b)
		for box: AABB in row[1]:
			if box.intersects_segment(p, q) != null:
				return false
	return true

func test_he_is_heard_before_he_is_seen(t: T) -> void:
	var leads := PackedFloat32Array()
	# The Wards where he has the least way to come first, as measured over these twenty-four.
	var nearest := [21, 18, 12, 2, 19, 10, 7, 8]
	for k: int in nearest.slice(0, 2) if t.quick else (range(24) if t.full else nearest):
		for goes: bool in [false, true]:
			var g := game(300 + 10 * k, ["a"])
			var w := g.ward()
			var boxes: Array = w.houses.map(func(h: House) -> Array: return [h, h.solid_boxes()])
			var rec: Dictionary = g.recs()[0]
			var stand := stand_of(rec)
			var last: Array = Line.crossings(w, 0, int(rec["n"][Rules.HOUSE]))[-1]
			var edge: Dictionary = w.layout.bridges[last[0]]
			var far: Array = edge.path[0] if last[1] else edge.path[-1]
			var way := Route.find(w, stand, Vector2(far[0], far[1]), 0.8, 25000, 0, null, far[2])
			g.at("a", 0)
			var t0 := g.now
			g.ops["a"] = Rules.FIRST
			g.held["a"] = true
			var seen := -1.0
			var i := 0
			while g.now - t0 < 15.0 and seen < 0.0 and not g.taken("a") and str(g.host.state.phase) == "away":
				g.tick()
				if g.states().is_empty():
					break   # (alone and taken: the floor is over)
				if g.states()[0] == "done":
					g.held.erase("a")
					if goes and i < way.size():
						g.bodies["a"] = (g.bodies["a"] as Vector3).move_toward(way[i], Stamina.WALK_SPEED * Game.STEP)
						i += int((g.bodies["a"] as Vector3).distance_to(way[i]) < 0.01)
				if w.roam.out():
					var eye: Vector3 = g.bodies["a"] + Vector3.UP * EYE
					var him: Array = RiggerGraph.spheres(w.roam.at, w.roam.turn).map(func(s: Array) -> Vector3: return s[0])
					if him.any(func(p: Vector3) -> bool: return _sees(boxes, eye, p)):
						seen = g.now - t0
			if seen < 0.0:
				continue
			var first := INF
			for type: String in ["ward_line_loaded", "ward_weight"]:
				for e: Dictionary in g.events(type):
					if Vector3(float(e["x"]), float(e["y"]), float(e["z"])).distance_to(stand) <= CARRIES:
						first = minf(first, float(e["at"]) - t0 + SNAP)
			leads.append(seen - first)
			t.check(seen - first >= 0.3, "Ward %d, %s: in view after %.1f s, first heard at %.1f" % [k, "going" if goes else "standing", seen, first])
	leads.sort()
	t.check(leads.size() > 0, "(he came into view)")
	if leads.size() > 0:
		t.note("heard before he can be seen: %.1f s at the least, %.1f in the middle, %d times" % [leads[0], leads[leads.size() / 2], leads.size()])

## A climbing graph is kept under its own Ward's key, also where the host has begun another Ward's before (net/host.gd _begin_roam):
## found here, where the same floor was played three times over and his third visit read another Ward's houses.
func test_a_kept_graph_is_kept_under_its_own_ward(t: T) -> void:
	var g := game(300, ["a"], true, QUIET)
	var options: Dictionary = g.host._ward_options()
	Roam.graph_for(Ward.new(4242, options))
	g.host._begin_roam(1717, options)
	g.host._begin_roam(4242, options)
	g.host._advance_roam_build()
	t.check(Roam.kept(Roam.key_of(4242, options)) != null, "(the one is kept)")
	t.check(Roam.kept(Roam.key_of(1717, options)) == null, "nothing is kept for the Ward whose build was let go")

# --- 5. how long ---------------------------------------------------------------------------------------------------------

## Somebody who has never seen the floor and knows what the screen says on arrival. They go out of the lift's house by its front
## door. Two of them, the Rigger in neither:
##   by the wire   they walk along under it, stopping LOOKS seconds at every wall it goes through (and round by the door), and a second at
##                 every corner and walkway, until the exchange is in view: SEES metres, no wall between;
##   by the bells  they never notice the wire at all. They look into the nearest house they have not looked into, room by room on the
##                 ground floor, until an exchange is in view; once something rings within HEARS metres they wait for it, half its time,
##                 and go to that house.
const SEES := 8.0
const HEARS := 45.0
const LOOKS := 3.0

class Seeker:
	var w: Ward
	var at: Vector3
	var secs := 3.0
	var goal: Vector3

	func _init(ward: Ward) -> void:
		w = ward
		at = w.lift_door() + Vector3(0, 0, 1.0)

	func sees() -> bool:
		return absf(at.y - goal.y) < 1.5 and at.distance_to(goal) < SEES and w._walls_clear(at, Vector3(goal.x, at.y, goal.z))

	## Walks there, or until the goal comes into view (`look`). False when there is no way.
	func go(to: Vector3, near: float, look := true) -> bool:
		var way := Route.find(w, at, Vector2(to.x, to.z), near, 25000, 0, null, to.y)
		if way.is_empty():
			return false
		var since := 0.0
		for i in range(1, way.size()):
			var step := (way[i] as Vector3).distance_to(at)
			at = way[i]
			secs += step / Stamina.WALK_SPEED
			since += step
			if look and since > 1.5:
				since = 0.0
				if sees():
					return true
		return true

	func by_the_wire(leg: Line.Leg) -> bool:
		var before := Line.DROP as int
		for i in leg.kinds.size():
			if sees():
				break
			var kind := leg.kinds[i]
			var p := leg.pts[i + 1]
			if kind == Line.DROP or leg.pts[i].distance_to(p) < 0.4:
				continue
			secs += LOOKS if (kind == Line.IN) != (before == Line.IN) else 1.0
			before = kind
			go(Vector3(p.x, p.y - Line.HIGH, p.z), 1.3)
		return go(goal, 0.4, false)

	func door(i: int) -> Vector3:
		var h: House = w.houses[i]
		return h.to_world(Vector3(h.door.get_center().x, 0, -0.8))

	func by_the_bells(rings: int, been: Dictionary) -> bool:
		var lit := secs
		for _k in w.houses.size() + 1:
			if sees():
				break
			var next := -1
			var button := goal == w.station
			var every: float = Rules.BUTTON_RING if button else Rules.RING
			if rings >= 0 and door(rings).distance_to(at) < HEARS and (not button or secs - lit < Rules.BUTTON_FOR):
				secs += fposmod(lit - secs, every) * 0.5
				next = rings
			else:
				for i in w.houses.size():
					if not been.has(i) and (next < 0 or door(i).distance_to(at) < door(next).distance_to(at)):
						next = i
			if next < 0:
				# Every house looked into, and out of earshot of the one that rings: another round, until it is heard.
				if rings < 0:
					return false
				secs += every
				next = rings
			been[next] = true
			secs += LOOKS
			go(door(next), 0.6)
			var h: House = w.houses[next]
			var rooms: Array = (h.rooms_by_level[0] as Array).map(func(r: Dictionary) -> Vector3:
				var a: Vector3 = h.areas.get(r.name, h.areas[h.front_room()])
				return h.to_world(h.clear_of_stairs(Vector3(a.x, 0, a.z))))
			while not rooms.is_empty() and not sees():
				rooms.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(at) < b.distance_to(at))
				secs += 1.0
				go(rooms.pop_front(), 0.8)
		return sees() and go(goal, 0.4, false)

## Seconds to each of the three stops, as many as were found.
static func seek(seed: String, wire: bool) -> Array:
	var w := ward_of(seed)
	var recs := place_on(w, seed)
	if recs.is_empty():
		return []
	w.phase = &"away"
	var legs := Rules.legs(w, recs)
	var me := Seeker.new(w)
	var out: Array = []
	var been := {0: true}
	me.goal = Vector3.INF
	me.go(me.door(0), 0.4, false)
	for k in 3:
		me.goal = stand_of(recs[k]) if k < 2 else w.station
		var rings := -1 if k == 0 and not View.rings_at(0) else (int(recs[k]["n"][Rules.HOUSE]) if k < 2 else int(w.station_house))
		if not (me.by_the_wire(legs[k]) if wire else me.by_the_bells(rings, been)):
			break
		me.secs += Rules.CRANK + 1.0 if k < 2 else 0.0
		out.append(me.secs)
	return out

func test_found_by_somebody_who_never_saw_it(t: T) -> void:
	for wire: bool in [true, false]:
		var took := PackedFloat32Array()
		for i in 2 if t.quick else ((40 if t.full else 20) if wire else (20 if t.full else 8)):
			var got := seek("wa-%d" % i, wire)
			t.check(got.size() == 3, "wa-%d: found %s (%s)" % [i, "by the wire" if wire else "by the bells", str(got)])
			if got.size() == 3:
				took.append(got[2])
		took.sort()
		# (The quick size has two Wards, whose middle is the worse of them.)
		t.check(t.quick or took[took.size() / 2] <= 180.0, "three minutes in the middle (%.0f s)" % took[took.size() / 2])
		t.check(took[-1] <= 330.0, "five and a half at the worst (%.0f s)" % took[-1])
		t.note("%s: at the call button after %.0f s in the middle, %.0f at the worst of %d" % ["by the wire" if wire else "by the bells alone", took[took.size() / 2], took[-1], took.size()])

# --- 6. bytes ------------------------------------------------------------------------------------------------------------

func test_the_bytes(t: T) -> void:
	var ids := ["a", "b", "c", "d", "e", "f", "g", "h"]
	var most := 0
	var own := 0
	for k in 1 if t.quick else 4:
		var g := game(200 + 10 * k, ids, true, QUIET)
		g.at("a", 0)
		g.crank("a", 0)
		g.at("b", 1)
		g.crank("b", 1, 1.234)
		var block: Dictionary = Dangers.block(g.host.state)
		var text := JSON.stringify(Protocol.enc_dangers(block))
		most = maxi(most, text.length())
		var bare := block.duplicate(true)
		bare["r"] = (block["r"] as Array).filter(func(r: Dictionary) -> bool: return str(r["kind"]) != Rules.KIND)
		own = maxi(own, text.length() - JSON.stringify(Protocol.enc_dangers(bare)).length())
		for r: Dictionary in block["r"]:
			t.check(not r.has("k"), "what only the host knows stays there")
	t.check(most <= 788, "%d bytes" % most)
	t.note("the dangers' block %d bytes at the most, %d of them this job's" % [most, own])
