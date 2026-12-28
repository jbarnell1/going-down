# PZ4, the counterweight (sim/dangers/counterweight.gd; its place on the dangers' base, sim/dangers.gd "extra").
#   1. Asked for by name: not in the shipped list, not in `all`; the home server asks, and a game begun alone with the full
#      deck has it unless started with counterweight=0. With it off a game begun as the game begins one is the game it was, and with it on the Ward, its Rigger, its other danger and every instrument are what
#      they were until somebody works it.
#   2. Where: at least 8 in 10 Wards get one; on whole safe floor indoors, clear of what stands there, of doors, hides, the
#      winch, the station and the lift's house; the walk between the ends as long as it is set to; the Ward only read.
#   3. The rules: one weight, two, off again; a throw; the bags sliding back; who is a weight; what it pays; once a run.
#   4. What is heard, where, and what the Rigger does about it: his own rule. Nobody can farm him from the plate, and
#      nothing keeps him away from the crew for good.
#   5. A real game, begun as a player begins it: alone, on foot, with the worst luck; and two together.
# The live settings are tests/test_danger_counterweight.gd's; the screen and the network tests/test_counterweight_view.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/prop_counterweight.gd")
const Run = preload("res://sim/run.gd")
const Rng = preload("res://sim/rng.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Noises = preload("res://sim/noise.gd")
const Settings = preload("res://sim/settings.gd")
const Stamina = preload("res://sim/stamina.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Api = preload("res://sim/dangers/api.gd")
const Rules = preload("res://sim/dangers/counterweight.gd")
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
const Route = preload("res://client/ward/route.gd")

const DT := 0.05
const EYE := 1.65
const PLACES := &"counterweight"

# --- one Ward and the kind by hand ------------------------------------------------------------------------

## The Ward of seed `seed` as the game lays it out today.
static func ward_of(seed: String) -> Ward:
	var o := Layout.options(null, true)
	o["homes"] = 1
	o["stairs"] = 1
	return Ward.new(seed.hash(), o)

static func place_on(ward: Ward, seed: String, tuning: Settings.Values = null, flares := true) -> Array[Dictionary]:
	var p := Api.Place.new()
	p.ward = ward
	p.place = &"ward"
	p.depth = HostRules.WARD_DEPTH
	p.floor_seed = seed
	p.tuning = tuning
	p.flares = flares
	p.rng = Rng.make_rng(seed + ":danger:counterweight")
	return Rules.new().place(p)

static var _wards := {}

## One Ward and its record, stepped by hand as the base steps it. The base's answers to the finds are `full`'s: false for
## who has their hands full.
class Sim:
	var ward: Ward
	var kind := Rules.new()
	var rec: Dictionary
	var t := 10.0
	var tuning: Settings.Values = null
	var who := {}
	var full := {}
	var asks: Array = []

	func _init(seed := "pz4-1", ids: Array = ["a"], given := {}, flares := true) -> void:
		if not Me._wards.has(seed):
			Me._wards[seed] = Me.ward_of(seed)
		ward = Me._wards[seed]
		tuning = Settings.make(given) if not given.is_empty() else null
		rec = Me.place_on(ward, seed, tuning, flares)[0]
		rec["id"] = 0
		rec["kind"] = Me.PLACES
		rec["since"] = 0.0
		for id: String in ids:
			var w := Api.Who.new()
			w.id = id
			w.up = true
			w.body = Move.Body.make(0, 0, 0, ward.lift_door().y)
			who[id] = w

	func tick(n := 1) -> void:
		for _i in n:
			var k := Api.Tick.new()
			k.t = t
			k.dt = Me.DT
			k.phase = &"away"
			k.place = &"ward"
			k.ward = ward
			k.tuning = tuning
			for id: String in who:
				k.players.append(who[id])
			var ask := Api.Asks.new()
			ask.t = t
			ask._do = func(op: StringName, _r: Dictionary, a: Array) -> bool:
				if op in [&"found", &"flare", &"carton"] and full.has(a[0]):
					return false
				asks.append([t, op, a])
				return true
			var copy: Dictionary = rec.duplicate(true)
			kind.step(copy, k, ask)
			rec = copy
			for w: Api.Who in who.values():
				w.press = -1
			t += Me.DT

	func secs(s: float) -> void:
		tick(roundi(s / Me.DT))

	func state() -> StringName:
		return rec["state"]

	func fall() -> float:
		return Rules.fall_of(rec, t)

	func put(id: String, at: Vector3, face := Vector3.INF) -> void:
		var w: Api.Who = who[id]
		w.body = Move.Body.make(at.x, at.z, 0, at.y)
		if face != Vector3.INF:
			w.yaw = atan2(at.x - face.x, at.z - face.z)

	func at_stack(id: String) -> void:
		put(id, Me.stack_stand(rec), Rules.stack_of(rec))

	func on_plate(id: String) -> void:
		put(id, Vector3(rec["x"], rec["y"], rec["z"]))

	func at_load(id: String) -> void:
		put(id, Me.load_stand(rec), Rules.under_of(rec))

	func away(id: String) -> void:
		put(id, ward.lift_door())

	func press(id: String, i: int) -> void:
		(who[id] as Api.Who).press = i

	## A bag thrown: F pressed at the stack and kept down.
	func throw(id: String, held := Rules.THROW + 0.1) -> void:
		at_stack(id)
		press(id, Rules.STACK)
		(who[id] as Api.Who).use = true
		secs(held)
		(who[id] as Api.Who).use = false
		tick()

	func said(op: StringName) -> Array:
		return asks.filter(func(a: Array) -> bool: return a[1] == op)

	func cues() -> Array:
		return said(&"cue").map(func(a: Array) -> String: return String(a[2][0]))

## Where somebody stands to throw a bag, and to empty the bundle (feet).
static func stack_stand(rec: Dictionary) -> Vector3:
	return Rules._in_world(rec, Vector3(Rules.STACK_X * Rules.side_of(rec), 0, Rules.STACK_Z + Rules.BAG.z * 0.5 + Rules.STAND - 0.25))

static func load_stand(rec: Dictionary, out := 0.8) -> Vector3:
	return Rules.under_of(rec) + Basis(Vector3.UP, float((rec["n"] as Array)[3])) * Vector3(0, 0, out)

# --- a real game ------------------------------------------------------------------------------------------

## The Ward's required job is laid out after the weight, clear of it, so its records' ids count from the weight's: where a game with the
## weight is held against one without it, neither has the job (tests/prop_wrong_address.gd has the two together).
static var _alone := false

## The start arguments (HostRules.test_off) of a game with it, or without.
static func _asked(on: bool) -> Array[String]:
	var out: Array[String] = []
	if _alone:
		out.append("assignments")
	if not on:
		out.append("counterweight")
	return out

## The rules object of a game begun alone through the game's own room (net/local_room.gd start_run), full deck, set to begin
## on the first Hanging Ward; not `on`: started with counterweight=0. Closed again; the rules carry no run.
static func rules_of_the_game(on := true) -> HostRules:
	var saved := Session.deck
	Session.deck = Places.FULL
	HostRules.test_off = _asked(on)
	var room := LocalRoom.new()
	room.open_local("pz4", "ANA", false)
	room.late_archive_root = ""
	room.start_run()
	HostRules.test_off = [] as Array[String]
	Session.deck = saved
	var rules := room.rules
	room.leave()
	rules._depth = HostRules.WARD_DEPTH
	return rules

## The real host with those rules, a real client for everybody over a link with `delay` seconds each way. The test moves
## the bodies, on foot where it says so.
class Game:
	const STEP := 0.05
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var clients := {}
	var bodies := {}
	var yaws := {}
	var held := {}
	var raised := {}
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
		# Out of the lift, so that it leaves.
		for id in roster:
			go(id, ward().lift_door() + Vector3(0, 0, 1.2))
		secs(1.0)

	func join(id: String) -> void:
		var c := Client.new(net.connect_peer(id), "host", id, now)
		c.floor_deck = rules.deck
		clients[id] = c
		if not bodies.has(id):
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

	func tape(id: String) -> Variant:
		for m in host.state.crew.members:
			if m.id == id:
				return m.tape
		return null

	func tick(n := 1) -> void:
		for _i in n:
			now += STEP
			net.now = now
			for id: String in clients:
				var c: Client = clients[id]
				c.receive(now)
				var l := Client.LocalFrame.new()
				var at: Vector3 = bodies[id]
				l.body = Move.Body.make(at.x, at.z, 0, at.y)
				l.yaw = yaws[id]
				l.use = held.has(id)
				l.raised = raised.has(id)
				if ops.has(id):
					l.inv_op = "lock"
					l.inv_arg = ops[id]
				var f := c.frame(now, l)
				if f != null and f.placed != null:
					bodies[id] = Vector3(f.placed.x, f.placed.y, f.placed.z)
			ops = {}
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

	func rec() -> Dictionary:
		var r := Me.records(host.state)
		return r[0] if not r.is_empty() else {}

	func state() -> StringName:
		return StringName(str(rec().get("state", "")))

	## Put there, not walked.
	func go(id: String, at: Vector3, face := Vector3.INF) -> void:
		bodies[id] = at
		host.place_player(id, Move.Body.make(at.x, at.z, 0, at.y))
		if face != Vector3.INF:
			yaws[id] = atan2(at.x - face.x, at.z - face.z)

	## Walked there by the Ward's own floor at a walk; returns the seconds it took, or -1 when there is no way.
	func walk(id: String, to: Vector3, face := Vector3.INF, near := 0.35) -> float:
		var way := Route.find(ward(), bodies[id], Vector2(to.x, to.z), near, 60000, 0, null, to.y)
		if way.is_empty():
			return -1.0
		var began := now
		var k := 1
		while k < way.size():
			var left := Stamina.WALK_SPEED * STEP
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
		if face != Vector3.INF:
			yaws[id] = atan2(bodies[id].x - face.x, bodies[id].z - face.z)
			tick()
		return now - began

	func press(id: String, i: int) -> void:
		ops[id] = i
		tick()

	func bags() -> int:
		var r := rec()
		return Rules.bags_on(r) if not r.is_empty() else -1

	## A bag thrown: F kept down at the stack until it goes; false when none went (or the run was over first).
	func throw(id: String) -> bool:
		var before := bags()
		ops[id] = Rules.STACK
		held[id] = true
		var went := until(func() -> bool: return bags() > before, Rules.THROW + 1.0)
		held.erase(id)
		tick(2)
		return went

	func events(type: String) -> Array:
		return host.event_log.map(func(row: Variant) -> Dictionary: return row.e).filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) == type)

	func cues() -> Array:
		return events("dangerCue").map(func(e: Dictionary) -> String: return str(e["cue"]))

static func records(s: Run.RunState, ours := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.dangers != null:
		for r in (s.dangers as DangerFx.DangerFloor).records:
			if (r["kind"] == PLACES) == ours:
				out.append(r)
	return out

# --- 1. off, and beside everything else --------------------------------------------------------------------

func test_the_switch(t: T) -> void:
	t.check(not Dangers.data_enabled().has(PLACES), "not in the shipped list")
	t.check(not Dangers.resolve(["all"]).has(PLACES), "nor in `all`")
	t.eq(Dangers.resolve([PLACES]), [PLACES] as Array[StringName], "by its name")
	t.check(not HostRules.dangers_by_arg().has(PLACES) and FileAccess.get_file_as_string("res://net/host_rules.gd").contains("if test_on.has(\"counterweight\") or _arg_on(\"counterweight\"):"), "a room has it when started with counterweight=1")
	HostRules.test_on = ["counterweight"]
	t.check(HostRules.dangers_by_arg().has(&"counterweight"), "and with it a room has it")
	HostRules.test_on = []
	var off := rules_of_the_game(false)
	var on := rules_of_the_game(true)
	t.check(HostRules.counterweight_alone_by_arg() and on.dangers.has(PLACES), "a game begun alone with the full deck has it")
	t.check(not off.dangers.has(PLACES), "started with counterweight=0 it has none")
	t.eq(on.dangers.filter(func(k: StringName) -> bool: return k != PLACES), off.dangers, "and else they have the same")
	t.eq(on.dangers, Dangers.resolve(on.dangers), "in the one order")
	on.add_counterweight()
	t.eq(on.dangers.count(PLACES), 1, "never twice")
	t.eq(Dangers.info(PLACES)["places"], ["ward"], "the Hanging Ward's only")
	t.check((FileAccess.get_file_as_string("res://server/run-on-host.sh") + " ").contains(" counterweight=1 "), "the home server is started with counterweight=1")
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("HostRules.dangers_by_arg()"), "and hears it")

## The world of a game without the dangers' block and without what differs from tick to tick for no rule's sake.
static func _world(g: Game) -> String:
	var w := g.host.world()
	w.erase("dangers")
	return Protocol.world_json(w)

## Two games alike but for the switch, played alike: every tick of the world is the same. The Rigger comes twice, the
## players walk about, one records him, one is caught or not: whatever happens happens in both.
func test_the_rest_of_the_game_is_what_it_was(t: T) -> void:
	_alone = true
	_same_beside_it(t)
	_alone = false

func _same_beside_it(t: T) -> void:
	for seed: String in (["pz4-1"] if t.quick else ["pz4-1", "pz4-9", "pz4-23"]):
		var a := Game.new(seed, ["a", "b"], false)
		var b := Game.new(seed, ["a", "b"], true)
		t.eq([records(a.host.state).size(), records(b.host.state).size()], [0, 1], "%s: only one of them has it" % seed)
		t.eq(records(b.host.state, false).map(func(r: Dictionary) -> Array: return [r["id"], r["kind"], r["x"], r["z"], r["state"]]),
			records(a.host.state, false).map(func(r: Dictionary) -> Array: return [r["id"], r["kind"], r["x"], r["z"], r["state"]]), "%s: the floor's danger is the danger it was, id for id" % seed)
		var house: int = b.rec()["k"]["houses"][0]
		var fixture: House = b.ward().houses[house]
		var entry := fixture.to_world(Vector3(fixture.door.get_center().x, 0.0, -0.8))
		var same := true
		var first := ""
		for k in (400 if t.quick else 1200):
			for g: Game in [a, b]:
				if k == 20:
					g.go("a", entry)
					g.raised["a"] = true
				if k == 40 or k == 700:
					g.host.test_ward_noise(entry)
				if k > 60:
					g.bodies["b"] = g.ward().lift_door() + Vector3(0.3 * sin(k * 0.1), 0, 1.2)
				g.tick()
			if same and _world(a) != _world(b):
				same = false
				var x := _world(a)
				var y := _world(b)
				var c := 0
				while c < mini(x.length(), y.length()) and x[c] == y[c]:
					c += 1
				first = "tick %d: %s | %s" % [k, x.substr(maxi(0, c - 60), 140), y.substr(maxi(0, c - 60), 140)]
		t.check(same, "%s: the world, the Rigger, the crew and the instruments are the same with it there (%s)" % [seed, first])
		t.check(not a.events("ward_line_loaded").is_empty(), "%s: (and the Rigger came)" % seed)
		var kinds := func(g: Game) -> Array:
			return g.host.event_log.map(func(row: Variant) -> String: return str(row.e.get("type", "")))
		t.eq(kinds.call(b), kinds.call(a), "%s: and every event" % seed)

func test_off_the_wire_is_what_it_was(t: T) -> void:
	_alone = true
	_same_on_the_wire(t)
	_alone = false

func _same_on_the_wire(t: T) -> void:
	var g := Game.new("pz4-1", ["a"])
	var block: Dictionary = Dangers.block(g.host.state)
	var row: Dictionary = (block["r"] as Array).filter(func(r: Dictionary) -> bool: return r["kind"] == String(PLACES))[0]
	t.eq((row["n"] as Array).size(), 8, "eight numbers, as many as the wire takes")
	t.check(not row.has("k"), "what only the host knows stays there")
	var bare := block.duplicate(true)
	bare["r"] = (block["r"] as Array).filter(func(r: Dictionary) -> bool: return r["kind"] != String(PLACES))
	var off := Game.new("pz4-1", ["a"], false)
	var there: Variant = Dangers.block(off.host.state)
	if there == null:
		t.check((bare["r"] as Array).is_empty(), "with nothing on, nothing is sent")
	else:
		t.eq(JSON.stringify(Protocol.enc_dangers(bare)), JSON.stringify(Protocol.enc_dangers(there)), "without its record the block is byte for byte what it was")

# --- 2. where -------------------------------------------------------------------------------------------------

static func _box(house: House, rec: Dictionary, a: Vector2, b: Vector2) -> Rect2:
	var out := Rect2()
	for k in 4:
		var p := house.to_local(Rules._in_world(rec, Vector3(a.x if k & 1 == 0 else b.x, 0, a.y if k & 2 == 0 else b.y)))
		out = Rect2(p.x, p.z, 0, 0) if k == 0 else out.expand(Vector2(p.x, p.z))
	return out

## The middle of an inner doorway on the plan: across its line at `at` (sim/ward/homes.gd).
static func _doorway(d: Dictionary) -> Vector2:
	return Vector2(float(d.pos), float(d.at)) if str(d.line) == "x" else Vector2(float(d.at), float(d.pos))

func test_where_it_is(t: T) -> void:
	# The same Wards in a quick run: these are shares of all Wards, and forty are too few to tell one in ten.
	var seeds := 200
	var got := 0
	var over := 0
	var tight := 0
	var houses := {}
	for i in seeds:
		var seed := "pz4-%d" % i
		var w := ward_of(seed)
		var before := JSON.stringify(w.snapshot(0.0)) + str(w.layout)
		var recs := place_on(w, seed)
		t.eq(JSON.stringify(w.snapshot(0.0)) + str(w.layout), before, "%s: the Ward is only read" % seed)
		if recs.is_empty():
			continue
		got += 1
		t.eq(recs.size(), 1, "%s: one" % seed)
		var rec := recs[0]
		t.eq(str(place_on(w, seed)), str(recs), "%s: the same from the same seed" % seed)
		var ph: int = rec["k"]["houses"][0]
		var lh: int = rec["k"]["houses"][1]
		houses[ph] = true
		over += 1 if Rules._joined(w, ph, lh) else 0
		t.check(ph != 0 and lh != 0 and ph != lh, "%s: two homes, neither the lift's" % seed)
		var home: House = w.houses[ph]
		var side := Rules.side_of(rec)
		# The plate, its post and the stack: three boxes in the house's frame.
		var boxes: Array[Rect2] = [_box(home, rec, Vector2(-0.55, -0.55), Vector2(0.55, 0.55)),
			_box(home, rec, Vector2(-0.15, -0.85), Vector2(0.15, -0.55)),
			_box(home, rec, Vector2(side * 0.84 - 0.17, -0.22 - 0.275), Vector2(side * 0.84 + 0.17, -0.22 + 0.275))]
		var under := Rules.under_of(rec)
		var there: House = w.houses[lh]
		var ul := there.to_local(under)
		var beneath := Rect2(ul.x - 0.4, ul.z - 0.4, 0.8, 0.8)
		for e: Array in [[home, boxes, "the plate's end"], [there, [beneath], "under the bundle"]]:
			var h: House = e[0]
			for b: Rect2 in e[1]:
				t.check(h.floor_bounds.encloses(b), "%s: %s is indoors" % [seed, e[2]])
				for piece: Dictionary in h.furniture:
					var f: AABB = piece.box
					if absf(f.position.y) < 1.0 and int(piece.level) == 0:
						t.check(not b.grow(-0.001).intersects(Rect2(f.position.x, f.position.z, f.size.x, f.size.z)), "%s: %s is clear of %s" % [seed, e[2], piece.kind])
				for d: Dictionary in h.plan.storeys[0].doors:
					t.check(b.grow(0.3).has_point(_doorway(d)) == false, "%s: %s is in no doorway" % [seed, e[2]])
				t.check(not b.grow(0.3).has_point(Vector2(h.door.get_center().x, 0.0)), "%s: %s is not in the front door" % [seed, e[2]])
				if (h.plan.storeys as Array).size() > 1:
					t.check(not b.intersects(Rules.Homes.shaft(h.plan.storeys[1].stair)), "%s: %s is off the stair" % [seed, e[2]])
		t.check(absf(under.y - there.to_world(Vector3.ZERO).y) < 0.01 and absf(float(rec["y"]) - home.to_world(Vector3.ZERO).y) < 0.01, "%s: both on the floor" % seed)
		# On whole safe floor: whoever stands there may take a step any way without a fall, and F works nothing else.
		for e: Array in [["on the plate", Vector3(rec["x"], rec["y"], rec["z"])], ["at the stack", stack_stand(rec)], ["at the bundle", load_stand(rec)]]:
			var at: Vector3 = e[1]
			t.check(w.walk_clear(at, at), "%s: somebody can stand %s" % [seed, e[0]])
			w.open_edges = true
			t.check(not Route.near_drop(w, at, 0.9), "%s: and falls nowhere from %s" % [seed, e[0]])
			w.open_edges = false
			if e[0] != "on the plate":
				t.check(not Rules.door_near(w, at), "%s: no door, winch or hide has their F %s" % [seed, e[0]])
				for k: int in 8:
					if Rules.door_near(w, at + Vector3(0.25, 0, 0).rotated(Vector3.UP, TAU * k / 8.0)):
						tight += 1
						break
				t.check(int(w.hide_in_reach(at)[0]) < 0 and int(w._inner_door_near(at)[0]) < 0, "%s: truly none %s" % [seed, e[0]])
			for h: Dictionary in w.hang_points:
				t.check(at.distance_to(h.at) > Ward.CUT_REACH, "%s: not under where somebody hangs (%s)" % [seed, e[0]])
			t.check(at.distance_to(w.station) > 1.0, "%s: not at the lift's button (%s)" % [seed, e[0]])
		t.check(Rules.hand_comes(home, home.area_at(home.to_local(Vector3(rec["x"], float(rec["y"]) + 1.25, rec["z"])))), "%s: the plate is where the Rigger's hand comes" % seed)
		t.eq(Rules.rope_holes(w, rec).size(), 2, "%s: the rope goes out of one house and into the other" % seed)
	t.check(got * 100 >= seeds * 80, "at least 80 in 100 Wards get one (%d of %d, %d of them beside a fixed walkway)" % [got, seeds, over])
	t.check(tight * 10 <= got * 2, "nor a step beside it, at nine places in ten (%d of %d)" % [tight, got * 2])
	t.check(houses.size() >= 4, "in one house or another (%s)" % str(houses.keys()))
	t.note("counterweight: %d of %d Wards get one, %d of them over a fixed walkway; a door's own F a step from %d of %d places" % [got, seeds, over, tight, got * 2])

# --- 3. the rules ------------------------------------------------------------------------------------------------

## Where on this floor somebody could stand within an arm of thing `what` with a wall between: [feet, whether out of doors].
## Told from the rooms and the doorways, not from the walls: another room than the thing's, or none, and no doorway on the way.
static func behind_a_wall(w: Ward, rec: Dictionary, what: int, step := 0.1) -> Array:
	var out: Array = []
	var house: House = w.houses[rec["k"]["houses"][0 if what == Rules.STACK else 1]]
	var goal := Rules.thing_at(rec, what, 100.0)
	var ground := float(rec["y"]) if what == Rules.STACK else Rules.under_of(rec).y
	var b := house.to_local(goal)
	var n := roundi(Rules.REACH / step)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var h := w.footing.walking_height(Vector2(goal.x + ix * step, goal.z + iz * step), ground, false)
			var at := Vector3(goal.x + ix * step, h, goal.z + iz * step)
			if not is_finite(h) or absf(h - ground) > 0.3 or not w.walk_clear(at, at) or Rules.door_near(w, at):
				continue
			var a := house.to_local(at)
			var room := house.room_at(0, a)
			if room == house.room_at(0, b):
				continue
			var ways: Array[AABB] = [house.door]
			for d: Dictionary in house.inner_doors:
				if int(d.level) == 0:
					ways.append(d.leaf)
			var side := Vector2(a.z - b.z, b.x - a.x).normalized() * 0.2
			var open := false
			for box in ways:
				for off: Vector2 in [Vector2.ZERO, side, -side]:
					open = open or not Rules.through(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.05), Vector2(a.x, a.z), Vector2(b.x, b.z) + off).is_empty()
			if not open:
				out.append([at, not house.floor_bounds.has_point(Vector2(a.x, a.z))])
	return out

static func _looking(at: Vector3, to: Vector3) -> Api.Who:
	var w := Api.Who.new()
	w.id = "a"
	w.up = true
	w.body = Move.Body.make(at.x, at.z, 0, at.y)
	w.yaw = atan2(at.x - to.x, at.z - to.z)
	return w

## F at the stack or the bundle through a wall or a shut door: no screen offers it and the host does not take it. Whoever
## stands before them, wherever the placement holds that somebody can, always has it.
func test_no_hand_through_a_wall(t: T) -> void:
	var tried := [0, 0]
	var gallery := 0
	var doors := 0
	var edges := 0
	var all_edges := 0
	var bad := {}
	var wrong := func(what: String, seed: String) -> void:
		bad[what] = bad.get(what, []) + [seed]
	# (39 and 190: the two whose doorways leave an edge where F works.)
	for i: int in (range(30) + [39, 190] if t.quick else range(200)):
		var seed := "pz4-%d" % i
		var w := ward_of(seed)
		var recs := place_on(w, Run.day_seed(seed, 0) + ":%d" % HostRules.WARD_DEPTH)
		if recs.is_empty():
			continue
		var rec := recs[0]
		rec["state"] = &"down"
		rec["since"] = 0.0
		var k := Api.Tick.new()
		k.t = 100.0
		k.ward = w
		for what: int in [Rules.STACK, Rules.TAKE]:
			var house: House = w.houses[rec["k"]["houses"][0 if what == Rules.STACK else 1]]
			var goal := Rules.thing_at(rec, what, k.t)
			var middle := house.to_local(goal)
			var room: Dictionary = (house.rooms_by_level[0] as Array).filter(func(r: Dictionary) -> bool: return r.name == house.room_at(0, middle))[0]
			var things := Rules._things(house)
			var stands: Array[Vector3] = [stack_stand(rec) if what == Rules.STACK else load_stand(rec)]
			for n in 8:
				var q := Vector2(middle.x, middle.z) + Vector2.from_angle(TAU * n / 8.0) * 0.8
				if Rules._stand_ok(house, room, things, q):
					stands.append(house.to_world(Vector3(q.x, 0, q.y)))
			for at in stands:
				var eye := at + Vector3.UP * EYE
				var who := _looking(at, goal)
				var d := goal - eye
				if Rules.aimed(rec, eye, who.yaw, atan2(d.y, Vector2(d.x, d.z).length()), k.t) != what or Rules.walled(w, rec, what, eye, k.t) or not Rules.may_work(rec, what, who, k):
					wrong.call("not offered or not taken right before it", seed)
			for spot: Array in behind_a_wall(w, rec, what):
				var eye: Vector3 = spot[0] + Vector3.UP * EYE
				tried[what] += 1
				gallery += int(spot[1])
				if not Rules.walled(w, rec, what, eye, k.t) or not Rules.walled(w, rec, what, eye, k.t, true):
					wrong.call("offered through a wall", seed)
				if Rules.may_work(rec, what, _looking(spot[0], goal), k):
					wrong.call("the host takes it through a wall", seed)
			# From beyond an inner doorway of its own room: seen while the door is open, not once it is shut.
			for n in house.inner_doors.size():
				var door: Dictionary = house.inner_doors[n]
				if int(door.level) != 0 or not (door.rooms as Array).has(room.name):
					continue
				var over := (door.at as Vector3) - Vector3(middle.x, 0, middle.z)
				var eye := house.to_world(door.at + over.normalized() * 0.5) + Vector3.UP * EYE
				if Rules.walled(w, rec, what, eye, k.t):
					continue
				doors += 1
				house.inner_open[n] = 0
				if not Rules.walled(w, rec, what, eye, k.t) or not Rules.walled(w, rec, what, eye, k.t, true):
					wrong.call("through a shut door", seed)
				house.inner_open[n] = 1
			# One step at a wall's end, or a screen a little behind the host, takes nothing out of a hand: from the very last
			# place a screen offers it, four centimetres any way.
			var ground := house.to_world(Vector3.ZERO).y + EYE
			var hidden := func(at: Vector3) -> bool: return Rules.walled(w, rec, what, at, k.t)
			for ix in range(-8, 9):
				for iz in range(-8, 9):
					var eye := Vector3(goal.x + ix * 0.2, ground, goal.z + iz * 0.2)
					if Vector2(ix, iz).length() * 0.2 > Rules.REACH or not w.walk_clear(eye + Vector3.DOWN * EYE, eye + Vector3.DOWN * EYE) or hidden.call(eye):
						continue
					for way: Vector3 in [Vector3(0.2, 0, 0), Vector3(-0.2, 0, 0), Vector3(0, 0, 0.2), Vector3(0, 0, -0.2)]:
						var seen := eye
						var not_seen := eye + way
						if not hidden.call(not_seen) or not w.walk_clear(not_seen + Vector3.DOWN * EYE, not_seen + Vector3.DOWN * EYE):
							continue
						for _n in 6:
							var mid := (seen + not_seen) * 0.5
							if hidden.call(mid):
								not_seen = mid
							else:
								seen = mid
						all_edges += 1
						if Rules.door_near(w, seen + Vector3.DOWN * EYE):
							continue
						edges += 1
						for by: Vector3 in [Vector3(0.04, 0, 0), Vector3(-0.04, 0, 0), Vector3(0, 0, 0.04), Vector3(0, 0, -0.04)]:
							if Rules.walled(w, rec, what, seen + by, k.t, true):
								wrong.call("lost by four centimetres", seed)
	t.eq(bad, {}, "at the stack and at the bundle: before them always, through a wall never")
	t.check(tried[0] > 100 and tried[1] > 100 and gallery > 50 and doors > 5 and edges > 0, "(places behind a wall: %d at the stack, %d at the bundle, %d of them out of doors; %d shut doors; %d edges)" % [tried[0], tried[1], gallery, doors, edges])
	t.note("counterweight: %d places behind a wall, %d of them out of doors, %d shut doors, %d edges, %d with those at doors" % [tried[0] + tried[1], gallery, doors, edges, all_edges])
	# And in a real game: from the gallery, F kept down as long as anybody likes.
	for seed in seeds_with_one(1 if t.quick else 5, 6):
		var g := Game.new(seed, ["a"])
		var rec := g.rec()
		for spot: Array in behind_a_wall(g.ward(), rec, Rules.STACK, 0.2).slice(0, 2):
			g.go("a", spot[0], Rules.stack_of(rec))
			g.secs(0.3)
			t.check(not g.throw("a"), "%s: no bag goes over through a wall" % seed)

func test_one_weight_shows_two_bring_it_down(t: T) -> void:
	var sim := Sim.new("pz4-1", ["a", "b"])
	sim.secs(1.0)
	t.eq([sim.state(), sim.fall(), sim.cues()], [&"rest", 0.0, []], "nobody on it: up")
	t.check(Rules.HOOK_UP - Rules.LOAD_TALL > 1.95, "its bottom over every head (%.2f m)" % (Rules.HOOK_UP - Rules.LOAD_TALL))
	t.eq(Rules.open_things(sim.rec, sim.t), [Rules.STACK] as Array[int], "and nothing there to take")
	sim.on_plate("a")
	sim.secs(3.0)
	var sank := (Rules.HOOK_UP - Rules.HOOK_DOWN) * sim.fall()
	t.check(sim.state() == &"one" and sank > 0.08 and sank < 0.20, "one weight: it sinks a hand's breadth (%.2f m) and no more" % sank)
	t.eq(sim.cues(), ["taut"], "the rope creaks, once")
	t.check(not Rules.open_things(sim.rec, sim.t, Rules.GIVE).has(Rules.TAKE), "still nothing to take")
	sim.on_plate("b")
	sim.tick()
	var began := sim.t
	t.eq(sim.state(), &"down", "two: it comes")
	while sim.fall() < 1.0 and sim.t - began < 5.0:
		sim.tick()
	t.check(sim.t - began > 1.2 and sim.t - began < 2.5, "in about two seconds (%.2f)" % (sim.t - began))
	var middle := Rules.thing_at(sim.rec, Rules.TAKE, sim.t).y - Rules.under_of(sim.rec).y
	t.check(middle > 1.0 and middle < 1.5, "to a chest's height (%.2f m)" % middle)
	t.check(Rules.open_things(sim.rec, sim.t).has(Rules.TAKE), "and there is something to take")
	t.check(absf(sim.who["a"].body.y - float(sim.rec["y"])) < 1e-6, "whoever stands on the plate stands where they stood")
	sim.away("b")
	sim.secs(0.6)
	t.check(sim.state() == &"one" and sim.fall() < 0.9, "one steps off: it goes up again (%.2f)" % sim.fall())
	# Half way up somebody steps on again: it turns where it is.
	var here := sim.fall()
	sim.on_plate("b")
	sim.tick()
	t.check(absf(sim.fall() - here) < 0.06, "and turns where it is (%.2f, %.2f)" % [here, sim.fall()])
	sim.away("a")
	sim.away("b")
	sim.secs(3.0)
	t.eq([sim.state(), sim.fall()], [&"rest", 0.0], "both off: all the way up")
	t.eq(sim.said(&"push") + sim.said(&"hang") + sim.said(&"hold") + sim.said(&"solid") + sim.said(&"close_edge") + sim.said(&"send_out") + sim.said(&"stumble"), [], "nobody is moved, held, dropped or shut in by it")

func test_a_throw(t: T) -> void:
	var sim := Sim.new()
	sim.throw("a", 0.3)
	t.eq([Rules.bags_on(sim.rec), sim.said(&"noise").size()], [0, 0], "a tap throws nothing")
	sim.throw("a", Rules.THROW - 0.15)
	t.eq(Rules.bags_on(sim.rec), 0, "nor a hand taken away too soon")
	sim.throw("a")
	t.eq([Rules.bags_on(sim.rec), sim.state(), sim.cues()], [1, &"one", ["thud", "taut"]], "held long enough one goes over: a weight")
	# Kept down, one press is one bag.
	sim.throw("a", Rules.THROW * 3.0)
	t.eq([Rules.bags_on(sim.rec), sim.state()], [2, &"down"], "a second, however long F is held: down")
	sim.at_stack("a")
	(sim.who["a"] as Api.Who).use = true
	sim.secs(4.0)
	t.eq(Rules.bags_on(sim.rec), 2, "F down that was not pressed here throws nothing")
	sim.press("a", Rules.STACK)
	sim.secs(1.0)
	(sim.who["a"] as Api.Who).yaw += PI
	sim.secs(2.0)
	t.eq(Rules.bags_on(sim.rec), 2, "nor one who turns away")
	(sim.who["a"] as Api.Who).use = false
	sim.throw("a")
	t.eq(Rules.bags_on(sim.rec), 3, "the third")
	sim.throw("a")
	t.eq(Rules.bags_on(sim.rec), 3, "and there is no fourth")
	t.check(not Rules.open_things(sim.rec, sim.t).has(Rules.STACK), "nor is one offered")

func test_the_bags_slide_back(t: T) -> void:
	var sim := Sim.new()
	sim.throw("a")
	sim.secs(20.0)
	sim.throw("a")
	var thrown := float((sim.rec["n"] as Array)[6])
	t.check(sim.t - thrown < 0.4, "the last throw is the one that counts (%.2f s ago)" % (sim.t - thrown))
	sim.away("a")
	while Rules.bags_on(sim.rec) > 0 and sim.t < thrown + 100.0:
		sim.tick()
	t.check(absf(sim.t - DT - thrown - Rules.HOLD) < DT + 1e-6, "all of them, %.0f s after the last (%.2f)" % [Rules.HOLD, sim.t - DT - thrown])
	t.eq(sim.cues().slice(-2), ["slide", "rise"], "heard, and the bundle goes up")
	sim.secs(3.0)
	t.eq([sim.state(), sim.fall()], [&"rest", 0.0], "up")
	sim.throw("a")
	sim.throw("a")
	t.eq(sim.state(), &"down", "and they can be thrown again")

## A bag and somebody on the plate are two weights; so are two players and no bag.
func test_who_is_a_weight(t: T) -> void:
	var sim := Sim.new("pz4-1", ["a", "b"])
	sim.throw("a")
	sim.on_plate("b")
	sim.tick()
	t.eq(sim.state(), &"down", "a bag and a player")
	var b: Api.Who = sim.who["b"]
	for what: String in ["hidden", "aboard"]:
		b.set(what, true)
		sim.secs(0.5)
		t.eq(sim.state(), &"one", "not one who is %s" % what)
		b.set(what, false)
		sim.secs(0.5)
		t.eq(sim.state(), &"down", "(and again)")
	for what: String in ["down", "out", "pinned"]:
		b.up = false
		b.set(what, true)
		sim.tick()
		t.eq(sim.state(), &"one", "one who is %s is no weight, at once" % what)
		b.up = true
		b.set(what, false)
		sim.tick()
	sim.ward.caught.append("b")
	sim.tick()
	t.eq(sim.state(), &"one", "nor one he has caught")
	sim.ward.caught.erase("b")
	sim.tick()
	for book: Dictionary in [sim.ward.hidden, sim.ward.webbed]:
		book["b"] = [0, 0]
		sim.tick()
		t.eq(sim.state(), &"one", "nor one the Ward has")
		book.erase("b")
		sim.tick()
		t.eq(sim.state(), &"down", "(and again)")
	# A lost packet is not a step off; a line that stays dead is.
	b.up = false
	sim.secs(0.2)
	t.eq(sim.state(), &"down", "a moment without word of them changes nothing")
	sim.secs(0.3)
	t.eq(sim.state(), &"one", "a longer one does")
	b.up = true
	sim.tick()
	# Gone from the game altogether.
	sim.who.erase("b")
	sim.tick()
	t.eq(sim.state(), &"one", "who leaves the game takes their weight along")
	# The edge: on it to get on, a hand's breadth past it to get off.
	var a := Sim.new()
	var edge := func(x: float) -> StringName:
		a.put("a", Rules._in_world(a.rec, Vector3(x, 0, 0)))
		a.tick()
		return a.state()
	t.eq([edge.call(0.60), edge.call(0.50), edge.call(0.60), edge.call(0.65)], [&"rest", &"one", &"one", &"rest"], "no flicker at its edge")
	a.put("a", Rules._in_world(a.rec, Vector3(0, 3.0, 0)))
	a.tick()
	t.eq(a.state(), &"rest", "nor does the storey above count")

func test_what_it_pays(t: T) -> void:
	for flares: bool in [true, false]:
		var sim := Sim.new("pz4-1", ["a", "b"], {}, flares)
		var gift := &"flare" if flares else &"carton"
		t.eq(Rules.is_carton(sim.rec), not flares, "a flare where the run has them, else a carton")
		sim.at_load("b")
		sim.press("b", Rules.TAKE)
		sim.tick()
		t.eq(sim.said(&"found"), [], "out of reach nothing is taken")
		sim.throw("a")
		sim.throw("a")
		sim.secs(2.5)
		sim.press("b", Rules.TAKE)
		sim.tick()
		t.eq(sim.said(&"found").map(func(a: Array) -> Array: return a[2]), [["b", Rules.PAY]], "down, the envelope, to who took it")
		t.eq(sim.said(gift), [], "one thing at a press")
		sim.full["b"] = true
		sim.press("b", Rules.TAKE)
		sim.tick()
		t.eq([Rules.taken(sim.rec), sim.state()], [1, &"down"], "with full hands the other stays")
		sim.full = {}
		sim.press("b", Rules.TAKE)
		sim.tick()
		t.eq([Rules.taken(sim.rec), sim.state(), sim.said(gift).size()], [3, &"done", 1], "then it is empty")
		var asks := sim.asks.size()
		sim.on_plate("a")
		sim.secs(1.0)
		sim.throw("a")
		sim.press("b", Rules.TAKE)
		sim.secs(Rules.HOLD + 5.0)
		t.eq([sim.asks.size(), sim.state(), sim.fall()], [asks, &"done", 1.0], "and over: nothing works, sounds or moves any more")
	# Who asks from elsewhere gets nothing, whatever their screen says.
	var far := Sim.new("pz4-1", ["a", "b"])
	far.throw("a")
	far.throw("a")
	far.secs(2.5)
	far.at_stack("b")
	far.press("b", Rules.TAKE)
	far.tick()
	var stood := 0
	for i: int in 16:
		var off := Rules.under_of(far.rec) + Vector3(2.6, 0, 0).rotated(Vector3.UP, TAU * i / 16.0)
		if Rules.door_near(far.ward, off):
			continue
		stood += 1
		far.put("b", off, Rules.under_of(far.rec))
		far.press("b", Rules.TAKE)
		far.tick()
	t.check(stood >= 4, "(from %d places round it)" % stood)
	far.at_load("b")
	(far.who["b"] as Api.Who).yaw += PI
	far.press("b", Rules.TAKE)
	far.tick()
	t.eq(Rules.taken(far.rec), 0, "not from the plate, not from two and a half metres off, not with their back to it")

## The bundle comes from the numbers alone: at any moment what a late screen reckons is what the host reckons.
func test_forced_states(t: T) -> void:
	for state: StringName in Rules.STATES:
		var sim := Sim.new()
		var k := Api.Tick.new()
		k.t = sim.t
		var ask := Api.Asks.new()
		ask.t = sim.t
		sim.kind.force(sim.rec, state, k, ask)
		sim.secs(3.0)
		t.eq([sim.state(), sim.fall()], [state, Rules.rests_at(state)], "forced into %s it stays there" % state)

# --- 4. what is heard ------------------------------------------------------------------------------------------------

func test_every_noise_is_where_it_is_made(t: T) -> void:
	var sim := Sim.new("pz4-1", ["a", "b"])
	var heard := func() -> Array:
		var out: Array = sim.said(&"noise").map(func(n: Array) -> Array: return [(n[2][0] as Move.Body), n[2][1], n[2][2], n[2][3]])
		sim.asks = []
		return out
	sim.throw("a")
	var n: Array = heard.call()
	t.check(n.size() == 1 and n[0][1] == Rules.THUD_LOUD and n[0][2] == "a", "a bag: one thud, by who threw it, not a creak beside it")
	t.check(Vector2(n[0][0].x - float(sim.rec["x"]), n[0][0].z - float(sim.rec["z"])).length() < 2.0, "at the plate")
	sim.on_plate("b")
	sim.secs(1.2)
	n = heard.call()
	t.check(n.size() == 1 and n[0][1] == Rules.CREAK_LOUD and n[0][2] == "b", "a step onto it: a creak, by who stepped")
	t.check(Vector2(n[0][0].x - float(sim.rec["x"]), n[0][0].z - float(sim.rec["z"])).length() < 0.6, "at their own feet, not at the bundle")
	t.check(Rules.CREAK_LOUD <= Settings.today(&"rigger.steps_reach"), "no louder than a walked step")
	sim.away("b")
	sim.secs(0.2)
	sim.on_plate("b")
	sim.secs(0.2)
	sim.away("b")
	sim.secs(0.2)
	t.check((heard.call() as Array).size() <= 1, "stepping on and off quickly is no louder than doing it once")
	sim.on_plate("b")
	sim.secs(2.5)
	heard.call()
	sim.at_load("a")
	sim.press("a", Rules.TAKE)
	sim.tick()
	n = heard.call()
	t.check(n.size() == 1 and n[0][1] == Noises.search_radius(false, null) and n[0][2] == "a", "taking: as loud as a careful search, by who takes")
	t.check(Vector2(n[0][0].x - Rules.under_of(sim.rec).x, n[0][0].z - Rules.under_of(sim.rec).z).length() < 1.5, "and that alone is at the bundle")
	sim.secs(Rules.HOLD)
	n = heard.call()
	t.check(n.size() == 1 and n[0][2] == "" and n[0][3] == "a" and n[0][1] == Rules.THUD_LOUD, "sliding back: one thud, the place's own, by nobody")
	t.check(absf(n[0][0].x - float(sim.rec["x"])) < 0.01, "at the plate")

## All the noise a crew can get out of it: working it as fast as it can be worked, for ten minutes.
func test_how_loud_it_can_be_made(t: T) -> void:
	var sim := Sim.new()
	var thuds: Array[float] = []
	while sim.t < 610.0:
		sim.throw("a")
		if sim.t > 400.0 and Rules.bags_on(sim.rec) == 0:
			break
	for a: Array in sim.said(&"noise"):
		if float(a[2][1]) == Rules.THUD_LOUD:
			thuds.append(a[0])
	var most := 0
	for from in thuds:
		most = maxi(most, thuds.filter(func(x: float) -> bool: return x >= from and x < from + Rules.HOLD).size())
	t.eq(Rules.BAGS, 3, "three bags")
	t.check(most <= 4, "never more than its bags and the one slide in %.0f s (%d)" % [Rules.HOLD, most])
	t.check(thuds.size() > 20, "(%d in ten minutes)" % thuds.size())

## The first `n` seeds from "pz4-<from>" on whose first Hanging Ward has one, in the real game.
static func seeds_with_one(n: int, from := 0) -> Array[String]:
	var out: Array[String] = []
	var i := from
	while out.size() < n and i < from + n * 3 + 5:
		var seed := "pz4-%d" % i
		var floor_seed := Run.day_seed(seed, 0) + ":%d" % HostRules.WARD_DEPTH
		if not place_on(ward_of(seed), floor_seed).is_empty():
			out.append(seed)
		i += 1
	return out

## The Rigger's own rule, in a real game. A thud near where he is brings him to the plate's house, to an opening his hand
## reaches the room from; who goes on working it there is taken; who goes away is not looked for, and he goes home.
func test_what_the_rigger_does(t: T) -> void:
	var seeds := seeds_with_one(1 if t.quick else 6, 4)
	t.eq(seeds.size(), 1 if t.quick else 6, "(enough of them have one)")
	for seed in seeds:
		var g := Game.new(seed, ["a", "b"], true, {String(Rules.S_THUD): 80.0})
		var rec := g.rec()
		var house: int = rec["k"]["houses"][0]
		# b far off and still. a throws one and goes on standing there, on and off the plate.
		g.go("a", stack_stand(rec), Rules.stack_of(rec))
		g.secs(0.3)
		t.check(g.throw("a"), "%s: a bag goes over" % seed)
		var began := g.now
		g.tick(3)
		t.eq(g.events("ward_line_loaded").map(func(e: Dictionary) -> int: return int(e["house"])), [house], "%s: it is heard, and his line loads at the plate's house" % seed)
		var caught := false
		var k := 0
		while g.now - began < 120.0 and not caught:
			k += 1
			g.bodies["a"] = Vector3(rec["x"], rec["y"], rec["z"]) if k % 60 < 30 else stack_stand(rec)
			g.tick()
			caught = g.ward().caught.has("a")
		t.check(caught, "%s: who stays and works it is taken (%.0f s)" % [seed, g.now - began])
		t.check(g.now - began > 3.0, "%s: but never before his line has been heard for its time" % seed)
		t.check(g.events("ward_chase").is_empty(), "%s: indoors nobody is chased for it" % seed)
		# With nobody working it he is done with it, bags on the plate or not, and b may walk where they like.
		var quiet := g.until(func() -> bool: return g.ward().encounter == &"idle", 120.0)
		t.check(quiet, "%s: and he goes home (%.0f s in all)" % [seed, g.now - began])
		g.secs(Rules.HOLD)
		t.check(g.until(func() -> bool: return g.ward().encounter == &"idle", 120.0), "%s: after the bags have slid back too" % seed)

## A lure for as long as somebody stands there, not longer, and nowhere else: three bags thrown one after another and left.
func test_no_lure_for_good(t: T) -> void:
	var g := Game.new(seeds_with_one(1, 4)[0], ["a", "b"], true, {String(Rules.S_THUD): 80.0})
	var rec := g.rec()
	g.go("a", stack_stand(rec), Rules.stack_of(rec))
	g.secs(0.3)
	for _k in 3:
		g.throw("a")
	var last := g.now
	g.go("a", g.ward().lift_door() + Vector3(0, 0, 1.2))
	var busy := 0.0
	while g.now - last < 180.0:
		g.tick()
		if g.ward().encounter != &"idle":
			busy += Game.STEP
	t.check(not g.ward().caught.has("a"), "who throws and goes is not taken")
	t.check(g.ward().encounter == &"idle", "he is home again")
	t.check(busy < 90.0, "three bags are worth no more than %.0f s of him in three minutes" % busy)
	t.check(g.events("ward_line_loaded").all(func(e: Dictionary) -> bool: return int(e["house"]) == int(rec["k"]["houses"][0])), "and he came to the plate's house and to no other")

## Standing on the plate without a sound is as safe as standing anywhere: nothing here tells him.
func test_a_quiet_player_is_not_given_away(t: T) -> void:
	var g := Game.new(seeds_with_one(1)[0], ["a", "b"], true, {"rigger.steps_reach": 0.0, String(Rules.S_CREAK): 0.0})
	var rec := g.rec()
	g.go("a", Vector3(rec["x"], rec["y"], rec["z"]))
	g.secs(20.0)
	t.eq([g.state(), g.events("ward_line_loaded").size()], [&"one", 0], "a weight, and nobody comes")

# --- 5. real games -------------------------------------------------------------------------------------------------------

## Begun and ridden as a player does it: START, the lift down to the first Hanging Ward. One there, and none on the next.
func test_a_run_has_one(t: T) -> void:
	var saved := Session.deck
	Session.deck = Places.FULL
	for on: bool in [true, false]:
		HostRules.test_off = _asked(on)
		var room := LocalRoom.new()
		room.open_local("pz4-run", "ANA", false)
		room.late_archive_root = ""
		room.start_run()
		HostRules.test_off = [] as Array[String]
		var clock := 0.0
		var ride := func(depth: int) -> void:
			var s := room.host.state.copy()
			s.depth = depth - 1
			s.phase = &"riding"
			s.going_up = false
			s.timer = 0.0
			room.host.state = s
			for _k in 40:
				clock += 0.05
				room.poll(clock)
		for _k in 10:
			clock += 0.05
			room.poll(clock)
		t.eq(records(room.host.state).size(), 0, "none on the first floor")
		ride.call(6)
		t.eq([room.host.state.depth, room.host._ward_review != null], [6, true], "(the first Hanging Ward)")
		var recs := records(room.host.state)
		t.eq(recs.size(), 1 if on else 0, "on it one, unless started with counterweight=0 (%s)" % on)
		if on:
			# The record of the game is the record the seed gives.
			var w := room.host._ward_review
			var again := place_on(w, Run.day_seed(room.host.state.seed, room.host.state.day_index) + ":%d" % room.host.state.depth)
			t.check(again.size() == 1 and absf(float(again[0]["x"]) - float(recs[0]["x"])) < 0.001 and (again[0]["n"] as Array).slice(0, 5) == (recs[0]["n"] as Array).slice(0, 5), "where the floor's seed puts it")
			t.check(room.client.latest.get("dangers") is Dictionary and (room.client.latest["dangers"]["r"] as Array).any(func(r: Dictionary) -> bool: return r["kind"] == "counterweight"), "and this screen has it")
			ride.call(13)
			t.eq([room.host._ward_review != null, records(room.host.state).size()], [true, 0], "the next Ward has none: one a run")
		room.leave()
	Session.deck = saved

## Alone, on foot, with the worst luck there is: to the bundle first, which hangs out of reach; to the plate; a bag, and back
## to see what it did; too late, they have slid off; again to the plate, two bags, and to the bundle. The time is what a
## player needs who looks at everything twice, the walk from the lift not counted and counted.
func test_alone_with_the_worst_luck(t: T) -> void:
	var worst := 0.0
	var seeds := seeds_with_one(1 if t.quick else 8)
	t.eq(seeds.size(), 1 if t.quick else 8, "(enough of them have one)")
	for seed in seeds:
		# The Rigger deaf: this is about the walking. Who is taken here is taken by his rule, which has its own test.
		var g := Game.new(seed, ["a"], true, {"rigger.steps_reach": 0.0, String(Rules.S_THUD): 0.0, String(Rules.S_CREAK): 0.0})
		var rec := g.rec()
		var under := Rules.under_of(rec)
		var stack := Rules.stack_of(rec)
		var before := g.host.state.t
		var walked: Array[float] = [g.walk("a", load_stand(rec), under)]
		var there := g.host.state.t
		g.press("a", Rules.TAKE)
		g.secs(0.3)
		t.eq(g.events("dangerFound").size(), 0, "%s: out of reach" % seed)
		walked.append(g.walk("a", stack_stand(rec), stack))
		t.check(g.throw("a"), "%s: one bag" % seed)
		walked.append(g.walk("a", load_stand(rec), under))
		t.eq(g.state(), &"one", "%s: a hand's breadth lower" % seed)
		g.until(func() -> bool: return Rules.bags_on(g.rec()) == 0, Rules.HOLD + 2.0)
		walked.append(g.walk("a", stack_stand(rec), stack))
		t.check(g.throw("a") and g.throw("a"), "%s: two bags" % seed)
		var last := g.host.state.t
		walked.append(g.walk("a", load_stand(rec), under))
		t.check(walked.all(func(s: float) -> bool: return s >= 0.0), "%s: there is a way, every time (%s)" % [seed, str(walked.map(func(s: float) -> float: return snappedf(s, 0.1)))])
		t.eq(g.state(), &"down", "%s: it still hangs low when they are back" % seed)
		var spare := Rules.HOLD - (g.host.state.t - last)
		t.check(spare > 15.0, "%s: with %.0f s to spare" % [seed, spare])
		for _k in 2:
			g.press("a", Rules.TAKE)
			g.secs(0.3)
		t.eq(g.state(), &"done", "%s: emptied, alone" % seed)
		t.eq(Run.found_on(g.tape("a")), float(roundi(Rules.PAY * Dangers.drawer_worth(g.host.state))), "%s: the pay is on their tape" % seed)
		var took := g.host.state.t - there
		worst = maxf(worst, took)
		t.note("counterweight alone, %s: %.0f s from the bundle first seen to empty, %.0f s with the walk from the lift" % [seed, took, g.host.state.t - before])
		t.check(took < 150.0, "%s: %.0f s, looking at everything twice" % [seed, took])

## Alone, with a thud set so loud that he comes on nearly every Ward: both bags one after the other, and away to the bundle
## at once. He comes to the plate's house, by his rule; who has left it is not there.
func test_alone_while_he_hears(t: T) -> void:
	var seeds := seeds_with_one(2 if t.quick else 8)
	var came := 0
	for seed in seeds:
		var g := Game.new(seed, ["a"], true, {String(Rules.S_THUD): 40.0})
		var rec := g.rec()
		g.go("a", stack_stand(rec), Rules.stack_of(rec))
		g.secs(0.3)
		var began := g.now
		t.check(g.throw("a") and g.throw("a"), "%s: two bags" % seed)
		var way := g.walk("a", load_stand(rec), Rules.under_of(rec))
		t.check(way >= 0.0, "%s: there is a way" % seed)
		for _k in 2:
			g.press("a", Rules.TAKE)
			g.secs(0.3)
		var loaded := g.events("ward_line_loaded")
		came += int(not loaded.is_empty())
		t.check(g.events("caught").is_empty() and not g.ward().caught.has("a"), "%s: not taken" % seed)
		t.eq(g.state(), &"done", "%s: emptied" % seed)
		t.note("counterweight alone with him hearing, %s: %.0f s, he %s" % [seed, g.now - began, "came" if not loaded.is_empty() else "did not come"])
	t.check(t.quick or came > 0, "(he did come on some: %d of %d)" % [came, seeds.size()])

## The natural way alone, him hearing as he does in the game: one bag, six seconds of standing still and looking at the
## plate and the rope, the second bag, three seconds more, and off along the rope to the bundle. `stays`: who does not go
## then, but stands there. {"came": his line loaded at the plate's house, "taken", "state"}, up to the moment it is over.
static func looks_first(seed: String, stays := false) -> Dictionary:
	var g := Game.new(seed, ["a"])
	var rec := g.rec()
	var house: int = rec["k"]["houses"][0]
	var gone := func() -> bool: return g.ward().caught.has("a")
	var out := {"came": false, "taken": false, "state": &""}
	g.go("a", stack_stand(rec), Rules.stack_of(rec))
	g.secs(0.3)
	g.throw("a")
	if not g.until(gone, 6.0):
		g.throw("a")
	if not g.until(gone, 90.0 if stays else 3.0) and not stays:
		g.walk("a", load_stand(rec), Rules.under_of(rec))
		for _k in 2:
			g.press("a", Rules.TAKE)
			g.secs(0.3)
	out.state = g.state()
	out.taken = gone.call()
	out.came = g.events("ward_line_loaded").any(func(e: Dictionary) -> bool: return int(e["house"]) == house)
	return out

## Who stops to see what one weight does, as the puzzle asks of everybody, is not taken for it: on nine Wards in ten, with
## the thud and the Rigger as they are in the game. Who stays on after the second bag where he hears it is.
func test_alone_who_looks_first(t: T) -> void:
	t.eq(Rules.THUD_LOUD, Settings.today(Rules.S_THUD), "(as loud as in the game)")
	var seeds := seeds_with_one(3, 2) if t.quick else seeds_with_one(24)
	var taken: Array[String] = []
	var came := 0
	for seed in seeds:
		var got := looks_first(seed)
		came += int(got.came)
		if got.taken:
			taken.append(seed)
		else:
			t.eq(got.state, &"done", "%s: and has emptied it" % seed)
	t.check(taken.size() * 10 <= seeds.size(), "taken on %d of %d (%s)" % [taken.size(), seeds.size(), str(taken)])
	t.note("counterweight alone, looking first: taken on %d of %d Wards, he came to the plate's house on %d" % [taken.size(), seeds.size(), came])
	var stays := looks_first("pz4-18", true)
	t.eq([stays.came, stays.taken], [true, true], "who stays there where he hears it is taken")

func test_two_together(t: T) -> void:
	var g := Game.new(seeds_with_one(1)[0], ["a", "b", "c"], true, {"rigger.steps_reach": 0.0, String(Rules.S_CREAK): 0.0})
	var rec := g.rec()
	var on := Vector3(rec["x"], rec["y"], rec["z"])
	g.go("a", on)
	g.go("b", on + Vector3(0.2, 0, 0.1))
	g.go("c", load_stand(rec), Rules.under_of(rec))
	g.secs(Rules.TRAVEL + 0.5)
	t.eq(g.state(), &"down", "two on the plate and not a bag thrown")
	g.press("c", Rules.TAKE)
	g.secs(0.2)
	t.check(g.events("dangerFound").size() == 1 and str(g.events("dangerFound")[0]["playerId"]) == "c", "the third takes it")
	t.eq(g.events("ward_line_loaded").size(), 0, "and nobody was called")
	# One of them is taken down on it: their weight goes with them.
	g.ward().caught.append("b")
	g.secs(0.5)
	t.eq(g.state(), &"one", "one is caught on the plate: it goes up again")
	g.ward().caught.erase("b")
