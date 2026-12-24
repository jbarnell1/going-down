# RX4, the stopped engine at the end of the Reactor's turbine hall is solid (sim/station.gd engine_box, sim/run.gd
# solids_in, sim/station_floor.gd engine_solid; the flag engine_solid of net/host_rules.gd). Checked here:
#   1. its footprint is a pure function of the plan, mirrored or not: 2.5 m by 2.75 m against the hall's end wall;
#   2. off unless asked: no box, nothing in the block or on the wire, and crew runs are, tick for tick, the ones
#      recorded before the change;
#   3. on: a player slides along it and never stands in it; a body found inside it is put beside it;
#   4. the player's own screen learns it from the host and walks the same boxes: no refusal and no correction walking
#      into it and along it, with delay; without the flag the screen walks through as the host does;
#   5. the four never enter it, crawling, searching or running, reach a player on its far side by the way round and
#      never stand still on a corner; a place to go that lies in it is one beside it;
#   6. everything the floor places in the hall stands clear of it, and so does a thing thrown at it; whoever a
#      ceiling lamp beside it takes can be walked to and cut down;
#   7. the rooms: engine_solid=1 on the server, on when playing alone unless engine_solid=0.
extends RefCounted

const T = preload("res://tests/t.gd")
const PS = preload("res://tests/prop_station.gd")
const Crews = preload("res://tests/prop_station_crews.gd")
const DN = preload("res://tests/test_dangers_net.gd")
const Station = preload("res://sim/station.gd")
const SR = preload("res://sim/station_floor.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Bot = preload("res://sim/bot.gd")
const Places = preload("res://sim/places.gd")
const Cones = preload("res://sim/garden_cones.gd")
const Settings = preload("res://sim/settings.gd")
const Dangers = preload("res://sim/dangers.gd")
const Grabber = preload("res://sim/dangers/grabber.gd")
const GrabberTests = preload("res://tests/test_danger_grabber.gd")
const Steam = preload("res://sim/dangers/steam.gd")
const Api = preload("res://sim/dangers/api.gd")
const HostRules = preload("res://net/host_rules.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const Review = preload("res://net/reactor_review.gd")
const Wire = preload("res://net/reactor_wire.gd")
const LocalRoom = preload("res://net/local_room.gd")
const PlayLink = preload("res://client/play_link.gd")

const DT := 0.05
const RADIUS := 0.3
const NONE := 1e-5
## The digests of _digest(seed) recorded from the rules before the change.
const BEFORE := {
	"rx4-was-0/careless": "7806bf0a5298176d11ff8e49576eedc1",
	"rx4-was-0/sensible": "900c8e7e7026dbcc910207b674d98f82",
	"rx4-was-1/careless": "ab0a6522bbca8db1fd834de1ff025ed8",
	"rx4-was-1/sensible": "5bac6cdc2eb4b10f7e755165d78804f7",
	"rx4-was-2/careless": "91461a04e84bbe0562cc2e8073d32386",
	"rx4-was-2/sensible": "041e3462708afde3a7cf9d95baa60bff",
}

static func _plans(n: int) -> Array[Floor.FloorPlan]:
	var out: Array[Floor.FloorPlan] = []
	for i in n:
		out.append(Station.generate_station("rx4-%d" % i, 7))
	return out

static func _mirrored(plan: Floor.FloorPlan) -> bool:
	return bool(plan.station["mirrored"])

static func _v(b: Move.Body) -> Vector2:
	return Vector2(b.x, b.z)

## Metres from a point to the engine's box (0 inside).
static func _gap(plan: Floor.FloorPlan, p: Vector2) -> float:
	var b := Station.engine_box(plan)
	return p.distance_to(p.clamp(b.position, b.end))

## A little run on this plan, with the engine solid or not.
static func _view(plan: Floor.FloorPlan, on: bool) -> Run.RunState:
	return Session.walk_view(plan, "unloading", true, true, null, on)

# --- 1. the footprint ---------------------------------------------------------------------------------------

func test_the_footprint(t: T) -> void:
	var flipped := 0
	var n := 40 if t.quick else 200
	for plan in _plans(n):
		var b := Station.engine_box(plan)
		var at: Vector3 = (plan.station["rotor"] as Dictionary)["at"]
		var hall: Rect2 = plan.station["hall"]
		t.check(b.size.is_equal_approx(Vector2(2.5, 2.75)), "%s: 2.5 by 2.75 m (%s)" % [plan.seed, b])
		t.check(absf(b.get_center().x - at.x) < NONE and absf(b.get_center().x - hall.get_center().x) < NONE, "%s: about the anchor, in the hall's middle" % plan.seed)
		t.check(absf(b.position.y - hall.position.y) < NONE and absf(b.position.y - (at.z - 1.4)) < NONE and absf(b.end.y - (at.z + 1.35)) < NONE,
			"%s: from the end wall to 1.35 m before the anchor" % plan.seed)
		var c := Station.engine_cell(plan)
		t.check(b.encloses(Rect2(c.x * 2.0, c.y * 2.0, 2.0, 2.0)), "%s: it fills its cell" % plan.seed)
		t.check(Station.engine_box(Station.generate_station(plan.seed, 7)) == b, "%s: the same again" % plan.seed)
		flipped += 1 if _mirrored(plan) else 0
	t.check(flipped > n / 5 and flipped < n * 4 / 5, "mirrored floors and not (%d of %d)" % [flipped, n])
	var clinic := Places.generate("rx4-clinic", 1)
	t.check(not Station.engine_box(clinic).has_area(), "none off the station")

# --- 2. off unless asked ------------------------------------------------------------------------------------

## A crew run's digest: every body, power, carrier and event, tick for tick, of a bot crew's first 80 s (the light, the
## cut, and the four after them). Only names the rules had before RX4, so it can be recorded from the code before it.
static func _digest(seed: String, skill: StringName) -> String:
	var r := PS.rules(7, true)
	r.reactor_seek = true
	var s := r.prepare(Run.create_run(seed, ["a", "b", "c", "d"] as Array[String], r.deck, true, true, true))
	var mind := Bot.station_mind(skill)
	var out := HashingContext.new()
	out.start(HashingContext.HASH_MD5)
	for k in 1600:
		var step := r.step(s, Bot.station_inputs(s, mind, DT), DT)
		s = step.state
		var row := PackedFloat64Array()
		for p in s.players:
			row.append_array([p.body.x, p.body.z, float(str(p.status).hash())])
		if s.station != null:
			var st: SR.StationFloor = s.station
			for b in st.bodies:
				row.append_array([b.body.x, b.body.z, b.yaw, b.clock, float(b.mode.hash()), b.left])
			row.append_array([st.fuse.x, st.fuse.z, float(st.power)])
		out.update(row.to_byte_array())
		for e in step.events:
			out.update(str(e["type"]).to_utf8_buffer())
	return out.finish().hex_encode()

func test_off_the_runs_are_what_they_were(t: T) -> void:
	for key: String in BEFORE:
		t.eq(_digest(key.get_slice("/", 0), StringName(key.get_slice("/", 1))), str(BEFORE[key]), "%s: the run recorded before the change" % key)
	t.check(BEFORE.size() >= 2, "runs were recorded")

func test_off_unless_asked(t: T) -> void:
	var r := PS.rules(7, true)
	t.check(not r.engine_solid, "HostRules: off by default")
	var s := r.prepare(Run.create_run("rx4-off", ["a"] as Array[String], r.deck, true, true, true))
	t.check(not s.engine_solid and s.plan.place == Places.REACTOR, "a run of the Reactor made as before: off")
	s = r.step(s, [] as Array[Run.PlayerInput], DT).state
	t.check(s.station != null and not (s.station as SR.StationFloor).engine_solid, "and its four know nothing of it")
	var off := _view(s.plan, false)
	t.check(is_same(Run.solids_in(off), Furniture.solids_of(s.plan, true)), "the walk's boxes are the furniture's own")
	var block := _block(s.plan, false)
	t.check(not block.has("engine") and Wire.encode(block)[15].size() == 3, "nothing in the block, nothing on the wire")
	t.check(not (Wire.decode(Wire.encode(block)) as Dictionary).has("engine"), "nothing read back")
	t.check(not Session.engine_solid({"reactor": block}) and not Session.engine_solid({}) and not Session.engine_solid(null), "a screen told nothing has it off")
	var other := HostRules.new(true, 1, Places.FULL)
	other.add_engine_solid()
	t.check(not other.engine_solid, "asked for without the Reactor as a place: off")
	r.add_engine_solid()
	var on := r.prepare(Run.create_run("rx4-off", ["a"] as Array[String], r.deck, true, true, true))
	t.check(on.engine_solid and on.copy().engine_solid, "asked for: on, and copy() keeps it")
	on = r.step(on, [] as Array[Run.PlayerInput], DT).state
	t.check((on.station as SR.StationFloor).engine_solid and (on.station as SR.StationFloor).copy().engine_solid, "and the four's rules have it")
	var told := _block(s.plan, true)
	var back: Variant = Wire.decode(Wire.encode(told))
	t.check(back is Dictionary and Session.engine_solid({"reactor": back}), "the block carries it over the wire")
	var bad := Wire.encode(told)
	bad[15][3] = 7
	t.eq(Wire.decode(bad), null, "a block with something else there is refused")

static func _block(plan: Floor.FloorPlan, on: bool) -> Dictionary:
	var st := SR.make(plan)
	st.engine_solid = on
	var block := Review.native_snapshot(st, {}, null)
	block["archive"] = {"recovered": false, "discovered": false, "playing": {}}
	return block

# --- 3. the crew --------------------------------------------------------------------------------------------

func test_players_slide_along_it(t: T) -> void:
	for plan in _plans(6 if t.quick else 40):
		var b := Station.engine_box(plan)
		var on := _view(plan, true)
		var off := _view(plan, false)
		# Straight up the hall at its face, and across it from each side.
		for walk: Array in [[Vector2(b.get_center().x, b.end.y + 3.0), Vector2(0, -1)], [Vector2(b.position.x - 1.4, b.end.y - 1.2), Vector2(1, 0)],
				[Vector2(b.end.x + 1.4, b.end.y - 1.2), Vector2(-1, 0)], [Vector2(b.position.x - 1.4, b.end.y + 0.2), Vector2(1, -0.4)]]:
			var me := Move.Body.make(walk[0].x, walk[0].y, 0, 0.0)
			var ghost := me
			var least := INF
			var ghost_least := INF
			for k in 40:
				me = Run.move_in_run(on, me, walk[1].x * 0.15, walk[1].y * 0.15, RADIUS)
				ghost = Run.move_in_run(off, ghost, walk[1].x * 0.15, walk[1].y * 0.15, RADIUS)
				least = minf(least, _gap(plan, _v(me)))
				ghost_least = minf(ghost_least, _gap(plan, _v(ghost)))
			t.check(least >= RADIUS - NONE, "%s: walking %s stays out of it (%.3f m)" % [plan.seed, walk[1], least])
			t.check(least <= RADIUS + 0.02, "%s: and comes right up to it (%.3f m)" % [plan.seed, least])
			t.check(ghost_least == 0.0, "%s: without the flag it is walked through" % plan.seed)
		# Pressed into its side at a slant, a player slides on along it.
		var side := Move.Body.make(b.position.x - RADIUS, b.position.y + 0.6, 0, 0.0)
		var slid := side
		for k in 10:
			slid = Run.move_in_run(on, slid, 0.1, 0.1, RADIUS)
		t.check(slid.z - side.z > 0.95, "%s: slides along its side (%.2f m of 1.00)" % [plan.seed, slid.z - side.z])

func test_a_body_found_in_it_is_put_beside_it(t: T) -> void:
	for plan in _plans(4 if t.quick else 20):
		var b := Station.engine_box(plan)
		var on := _view(plan, true)
		var hall: Rect2 = plan.station["hall"]
		for i in 6:
			for j in 6:
				var at := b.position + b.size * Vector2(0.02 + 0.192 * i, 0.12 + 0.17 * j)
				var out := Run.move_in_run(on, Move.Body.make(at.x, at.y, 0, 0.0), 0.0, 0.0, RADIUS)
				t.check(_gap(plan, _v(out)) >= RADIUS - NONE and hall.has_point(_v(out)), "%s: from %s to %s, beside it in the hall" % [plan.seed, at, _v(out)])

# --- 4. the screen ------------------------------------------------------------------------------------------

## Two players' screens in one room on the Reactor, nobody trusted, over links with delay.
class Rig:
	var net: Transport.MemoryNetwork
	var host: Host
	## Kept: the host's callables hold no reference to it.
	var rules: HostRules
	var screens: Array = []
	var now := 0.0

	func _init(run_seed: String, on: bool, delay: float) -> void:
		rules = PS.rules(7, true)
		if on:
			rules.add_engine_solid()
		net = Transport.MemoryNetwork.new(run_seed, Transport.LinkConfig.make(delay))
		var roster: Array[String] = ["ann", "bob"]
		host = Host.new(net.connect_peer("host"), run_seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), [])
		for id in roster:
			var c := Client.new(net.connect_peer(id), "host", id, now, Session.INTERP_DELAY, Session.INPUT_INTERVAL)
			c.floor_deck = rules.deck
			var s := DN.Screen.new()
			s.id = id
			s.link = PlayLink.new(DN.Seat.new(c, id), false)
			screens.append(s)

	func run(seconds: float, each := Callable()) -> void:
		for _i in ceili(seconds * 60.0):
			now += 1.0 / 60.0
			net.now = now
			host.update(now)
			for s: DN.Screen in screens:
				s.link.step(now, {"dt": 1.0 / 60.0, "f": s.f, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "use": false, "hfov": 90.0, "vfov": 70.0})
			if each.is_valid():
				each.call()

func test_the_screen_walks_as_the_host_says(t: T) -> void:
	DN._with_deck(func() -> void:
		for on: bool in [true, false]:
			var rig := Rig.new("rx4-net", on, 0.06)
			rig.run(1.5)
			var plan := rig.host.state.plan
			if not t.check(plan.place == Places.REACTOR, "%s: on the Reactor" % on):
				return
			var ann: DN.Screen = rig.screens[0]
			var world: Dictionary = ann.link.client().latest
			t.check(Session.engine_solid(world) == on, "%s: the screen has it from the host" % on)
			var mine := Run.solids_in(Session.walk_view(ann.link.plan, world["phase"], world.get("solid") != null, false, world.get("dangers"), Session.engine_solid(world)))
			var hosts := Run.solids_in(rig.host.state)
			t.check((mine == null and hosts == null) or (mine != null and hosts != null and mine.boxes == hosts.boxes), "%s: the same boxes on both" % on)
			var b := Station.engine_box(plan)
			for turn: float in [0.0, 0.5, -0.5]:
				rig.host.place_player("ann", Move.Body.make(b.get_center().x, b.end.y + 2.0, 0, 0.0))
				rig.host.place_player("bob", Move.Body.make(b.end.x + 1.5, b.end.y + 3.0, 0, 0.0))
				rig.run(1.0)
				var refused: int = rig.host.stats.clamped_inputs
				var seen := {"least": INF, "jump": 0.0, "last": _v(ann.link.body)}
				ann.yaw = turn
				ann.f = 1.0
				rig.run(2.5, func() -> void:
					var at := _v(ann.link.body)
					seen["least"] = minf(seen["least"], _gap(plan, at))
					seen["jump"] = maxf(seen["jump"], at.distance_to(seen["last"]))
					seen["last"] = at)
				ann.f = 0.0
				rig.run(0.6)
				var held: Move.Body = rig.host._players["ann"].body
				t.check(_v(held).distance_to(_v(ann.link.body)) < 0.03, "%s, turned %.1f: the host's body is the screen's (%.3f m)" % [on, turn, _v(held).distance_to(_v(ann.link.body))])
				t.eq(rig.host.stats.clamped_inputs, refused, "%s, turned %.1f: the host refuses nothing" % [on, turn])
				t.check(float(seen["jump"]) < 0.12, "%s, turned %.1f: the screen's body never jumps (%.3f m a frame)" % [on, turn, seen["jump"]])
				if on:
					t.check(float(seen["least"]) >= RADIUS - 0.001 and float(seen["least"]) < RADIUS + 0.02, "turned %.1f: right up to the engine, never into it (%.3f m)" % [turn, seen["least"]])
				elif turn == 0.0:
					t.check(float(seen["least"]) == 0.0, "without the flag the screen walks through")
			if on:
				# An old position inside it: with the first step the screen stands beside it, as with furniture, and the host
				# has it there.
				rig.host.place_player("ann", Move.Body.make(b.get_center().x + 0.4, b.get_center().y, 0, 0.0))
				rig.run(0.5)
				ann.f = 1.0
				rig.run(0.2)
				ann.f = 0.0
				rig.run(0.5)
				var out: Move.Body = rig.host._players["ann"].body
				t.check(_gap(plan, _v(ann.link.body)) >= RADIUS - 0.001 and _gap(plan, _v(out)) >= RADIUS - 0.011, "a player put inside it stands beside it on both"))

# --- 5. the four --------------------------------------------------------------------------------------------

static func _alone(plan: Floor.FloorPlan, on: bool, at: Vector2) -> SR.StationFloor:
	var st := SR.make(plan)
	st.seek_fix = true
	st.engine_solid = on
	st.power = SR.Power.EMERGENCY
	st.awake = 200.0
	st.bodies.resize(1)
	st.bodies[0].phase = "zombie_run"
	st.bodies[0].body = Move.Body.make(at.x, at.y, 0, 0.0)
	return st

static func _prey(at: Vector2) -> Array[SR.Crew]:
	return [SR.Crew.make("p", Move.Body.make(at.x, at.y, 0, 0.0), &"ok", &"walk", false, true)] as Array[SR.Crew]

## Places a body or a player can stand round the engine: against it and a way off it.
static func _round(plan: Floor.FloorPlan) -> Array[Vector2]:
	var b := Station.engine_box(plan)
	var out: Array[Vector2] = []
	for off: float in [RADIUS, 0.9, 2.2]:
		for z: float in [b.position.y + 0.35, b.get_center().y, b.end.y - 0.3, b.end.y + 0.2]:
			out.append(Vector2(b.position.x - off, z))
			out.append(Vector2(b.end.x + off, z))
		for x: float in [-1.2, -0.4, 0.4, 1.2]:
			out.append(Vector2(b.get_center().x + x, b.end.y + off))
	return out

func test_the_four_walk_round_it(t: T) -> void:
	var through := 0
	for plan in _plans(2 if t.quick else 10):
		var spots := _round(plan)
		var b := Station.engine_box(plan)
		for pace: float in ([2.6, 0.43, 4.5] if not t.quick else [2.6, 4.5]):
			for i in spots.size():
				for j in spots.size():
					# At a crawl's pace a few pairs only: they are slow.
					if pace < 1.0 and (i * 7 + j) % 23 != 0:
						continue
					var way := absf(spots[i].x - spots[j].x) + absf(spots[i].y - b.end.y - 0.65) + absf(spots[j].y - b.end.y - 0.65) + 2.0
					var least := INF
					var still := 0
					var worst_still := 0
					var near := INF
					var st := _alone(plan, true, spots[i])
					for k in ceili(way * 1.5 / (pace * DT)):
						var was := _v(st.bodies[0].body)
						SR._move(st, st.bodies[0], _prey(spots[j]), pace * DT, DT)
						var at := _v(st.bodies[0].body)
						least = minf(least, _gap(plan, at))
						near = at.distance_to(spots[j])
						if near <= 0.36:
							break
						still = still + 1 if at.distance_to(was) < pace * DT * 0.1 else 0
						worst_still = maxi(worst_still, still)
					t.check(least >= RADIUS - NONE, "%s: %s to %s at %.2f m/s never enters it (%.3f m)" % [plan.seed, spots[i], spots[j], pace, least])
					t.check(near <= 0.45, "%s: %s to %s at %.2f m/s arrives (%.2f m short)" % [plan.seed, spots[i], spots[j], pace, near])
					t.check(worst_still <= 2, "%s: %s to %s never sticks (%d ticks)" % [plan.seed, spots[i], spots[j], worst_still])
		var ghost := _alone(plan, false, Vector2(b.position.x - 0.9, b.get_center().y))
		for k in 60:
			SR._move(ghost, ghost.bodies[0], _prey(Vector2(b.end.x + 0.9, b.get_center().y)), 0.13, DT)
			if _gap(plan, _v(ghost.bodies[0].body)) == 0.0:
				through += 1
	t.check(through > 0, "without the flag they walk through it, as before")

func test_a_place_in_it_is_one_beside_it(t: T) -> void:
	for plan in _plans(6 if t.quick else 30):
		var b := Station.engine_box(plan)
		var cell := Station.engine_cell(plan)
		var from := Move.Body.make(b.get_center().x, b.end.y + 6.0, 0, 0.0)
		for i in 5:
			for j in 5:
				var p := b.position + b.size * Vector2(i, j) / 4.0
				var beside := Station.beside_engine(plan, p)
				t.check(_gap(plan, beside) >= RADIUS and beside.distance_to(p) < 2.0, "%s: %s is %s beside it" % [plan.seed, p, beside])
				# A body sent there (a noise) gets there and searches, and never enters it.
				if i % 2 == 0 and j % 2 == 0:
					var st := _alone(plan, true, _v(from))
					var none: Array[SR.Crew] = []
					var tuning := Settings.make({})
					var searched := -1.0
					var least := INF
					for k in 400:
						SR.step(st, none, k * DT, DT, tuning, [] as Array[Dictionary], [[p.x, p.y, 30.0]] if k == 0 else [])
						least = minf(least, _gap(plan, _v(st.bodies[0].body)))
						if searched < 0.0 and st.bodies[0].mode == "search":
							searched = k * DT
							t.check(_v(st.bodies[0].body).distance_to(beside) <= SR.ARRIVE + 0.01, "%s: it searches at the noise (%.2f m off)" % [plan.seed, _v(st.bodies[0].body).distance_to(beside)])
					t.check(searched >= 0.0 and searched < 6.0, "%s: it gets to the noise (%.1f s)" % [plan.seed, searched])
					t.check(least >= RADIUS - NONE, "%s: drawn, searching and drifting off it never enters it (%.3f m)" % [plan.seed, least])
		# Wherever it searches about the engine, the places it looks are clear of it.
		var wander := _alone(plan, true, _v(from))
		for g: Vector2 in [Vector2(b.get_center().x, b.end.y + 0.5), Vector2(b.position.x - 0.6, b.position.y + 0.6), Vector2(b.end.x + 0.6, b.end.y)]:
			wander.bodies[0].goal = g
			for k in 40:
				var w := SR._wander_point(wander, wander.bodies[0])
				t.check(Station.cell_of(w.x, w.y) != cell and _gap(plan, w) >= RADIUS + 0.05, "%s: looks at %s, clear of it" % [plan.seed, w])
		# A body found in it is put beside it.
		var lost := _alone(plan, true, b.get_center())
		SR._move(lost, lost.bodies[0], _prey(_v(from)), 0.05, DT)
		t.check(_gap(plan, _v(lost.bodies[0].body)) >= RADIUS - NONE, "%s: one found inside is put beside it" % plan.seed)
		# So is one with nowhere to go this moment.
		var still := _alone(plan, true, b.get_center())
		SR._move(still, still.bodies[0], [] as Array[SR.Crew], 0.0, DT)
		t.check(_gap(plan, _v(still.bodies[0].body)) >= RADIUS - NONE, "%s: one found inside with nowhere to go is put beside it" % plan.seed)

## Whole runs: a crew of bots with the four after them, and nobody ever stands in the engine.
func test_whole_runs_keep_out_of_it(t: T) -> void:
	for i in (2 if t.quick else 8):
		var r := Crews.crew_rules(true)
		r.add_engine_solid()
		var s := r.prepare(Run.create_run("rx4-run-%d" % i, ["a", "b"] as Array[String], r.deck, true, true, true))
		var least := INF
		var plan := s.plan
		var b := Station.engine_box(plan)
		# Both players go round the engine all the while: from bay to bay before its face.
		var stops: Array[Vector2] = [Vector2(b.position.x - 0.6, b.position.y + 0.8), Vector2(b.position.x - 0.6, b.end.y + 0.6), Vector2(b.end.x + 0.6, b.end.y + 0.6),
			Vector2(b.end.x + 0.6, b.position.y + 0.8), Vector2(b.end.x + 0.6, b.end.y + 0.6), Vector2(b.position.x - 0.6, b.end.y + 0.6)]
		var next := [0, 3]
		var hunted := false
		var bodies := [Move.Body.make(stops[0].x, stops[0].y, 0, 0.0), Move.Body.make(stops[3].x, stops[3].y, 0, 0.0)]
		for k in 2200:
			var ins: Array[Run.PlayerInput] = []
			for n in 2:
				var p := s.players[n]
				if p.status == &"ok":
					var to: Vector2 = stops[next[n]] - _v(bodies[n])
					if to.length() < 0.2:
						next[n] = (next[n] + 1) % stops.size()
					else:
						bodies[n] = Run.move_in_run(s, bodies[n], to.normalized().x * 0.15, to.normalized().y * 0.15, RADIUS)
				else:
					bodies[n] = p.body
				# As loud as a sprint, so the four hear them from anywhere near.
				var inp := Run.PlayerInput.make(p.id, bodies[n], 1.65, 0.0, 0.0, 90.0, 70.0)
				inp.gait = &"sprint"
				ins.append(inp)
			s = r.step(s, ins, DT).state
			if s.station == null or s.plan != plan:
				break
			for q in (s.station as SR.StationFloor).bodies:
				least = minf(least, _gap(plan, _v(q.body)))
				hunted = hunted or (q.mode == "hunt" and _gap(plan, _v(q.body)) < 1.5)
			for p in s.players:
				least = minf(least, _gap(plan, _v(p.body)))
		t.check(hunted, "rx4-run-%d: they came for the players at the engine" % i)
		t.check(least >= RADIUS - 0.021, "rx4-run-%d: nobody entered it (%.3f m)" % [i, least])

# --- 6. what stands in the hall -----------------------------------------------------------------------------

func test_everything_stands_clear_of_it(t: T) -> void:
	var flipped := 0
	var lamps := 0
	var bands := 0
	var nearest := {}
	for plan in _plans(60 if t.quick else 300):
		var a := plan.station
		flipped += 1 if _mirrored(plan) else 0
		var things := {"lift door": [a["lift_door"]], "table": [a["plinth"]], "cabinet": [(a["cabinet"] as Dictionary)["at"]], "fuse spots": a["fuse_spots"]}
		for key: String in ["bodies", "growths", "lockers", "time_cards", "lamps"]:
			things[key] = (a[key] as Array).map(func(d: Dictionary) -> Vector3: return d["at"])
		var s := Run.RunState.new()
		s.plan = plan
		s.car = Run.car_geometry(plan)
		var p := Api.Place.new()
		p.plan = plan
		p.place = plan.place
		p.depth = 7
		p.floor_seed = plan.seed
		p.car = s.car
		p.lift_steps = Floor.distances_from(plan, plan.landing)
		p.keep_clear = Dangers.keep_clear_of(s, null)
		things["ceiling lamps"] = Grabber.candidates(p).map(func(c: Floor.Pos) -> Vector3: return Vector3(Station.wc(c.x), 0, Station.wc(c.y)))
		lamps += (things["ceiling lamps"] as Array).size()
		for key: String in things:
			for v: Vector3 in things[key]:
				var g := _gap(plan, Vector2(v.x, v.z))
				nearest[key] = minf(float(nearest.get(key, INF)), g)
				t.check(g >= RADIUS + 0.2, "%s: %s at %s is clear of it (%.2f m)" % [plan.seed, key, v, g])
		for band in Steam.hall_bands(p):
			bands += 1
			t.check(not band.intersects(Station.engine_box(plan).grow(RADIUS)), "%s: the steam's band %s is clear of it" % [plan.seed, band])
			nearest["steam"] = minf(float(nearest.get("steam", INF)), band.position.y - Station.engine_box(plan).end.y)
		# No doorway out of the hall is blocked: a body fits before each.
		var solids := Station.with_engine(plan, null)
		for d in plan.doors:
			for c: Vector2i in [Vector2i(d.ax, d.ay), Vector2i(d.bx, d.by)]:
				t.check(Move.box_clearance(solids, 0, Station.wc(c.x), Station.wc(c.y)) >= RADIUS + 0.1, "%s: the doorway at %s is open" % [plan.seed, c])
	t.check(flipped > 5 and lamps > 0 and bands > 0, "mirrored floors (%d), ceiling lamps (%d) and steam (%d) among them" % [flipped, lamps, bands])
	t.note("nearest to the engine, metres: %s" % nearest)

## The ceiling lamps as runs really place them (more dangers a floor than the game's, to see more of them): none hangs
## over the engine, there is room to stand round each, and one who is hung there is walked to round the engine and cut down.
func test_whoever_a_lamp_takes_can_be_reached(t: T) -> void:
	var tuning := {&"danger.per_floor": 3.0, &"danger.per_floor_deep": 3.0}
	var seen := 0
	var beside := 0
	var saved := 0
	var closest := INF
	var least_room := 16
	for i: int in ([35, 0, 1, 2, 3, 4] if t.quick else range(60)):
		var seed := "dr6-danger-%d" % i
		var ids: Array[String] = ["a", "b"]
		var r := GrabberTests._rules(["grabber", "steam"], &"reactor")
		r.add_engine_solid()
		var s := Run.with_tuning(r.prepare(Run.create_run(seed, ids, [&"reactor"])), tuning)
		for _k in 2:
			s = r.step(s, GrabberTests._inputs(s, {}), DT).state
		if s.dangers == null or s.plan.place != Places.REACTOR:
			continue
		for rec: Dictionary in GrabberTests._lamps(s):
			seen += 1
			var at := Vector2(float(rec["x"]), float(rec["z"]))
			var gap := _gap(s.plan, at)
			if gap < closest:
				closest = gap
				t.note("%s: a lamp at %s, %.2f m from the engine %s" % [seed, at, gap, Station.engine_box(s.plan)])
			t.check(gap >= RADIUS + 0.2, "%s: the lamp at %s hangs clear of the engine (%.2f m)" % [seed, at, gap])
			var solids := Run.solids_in(s)
			var room := 0
			for k in 16:
				var p := at + Vector2(0.9, 0).rotated(TAU * k / 16.0)
				room += 1 if Move.clear_at(s.plan, solids, 0, p.x, p.y, RADIUS) else 0
			least_room = mini(least_room, room)
			t.check(room >= 8, "%s: room to stand on most sides of the lamp at %s (%d of 16)" % [seed, at, room])
			if gap > 2.5 and seen > 3:
				continue
			beside += 1 if gap <= 2.5 else 0
			# From the hall, and from the bay on the engine's other side: the longest way round it there is.
			for bay: bool in [false, true]:
				var why := _rescue(r, s, at, bay)
				saved += 1 if why == "" else 0
				t.check(why == "", "%s: whoever the lamp at %s takes is cut down by a friend from %s (%s)" % [seed, at, "the far bay" if bay else "the hall", why])
	t.check(beside > 0 and saved > 0, "lamps beside the engine were among them (%d of %d)" % [beside, seen])
	t.note("%d lamps, %d within 2.5 m of the engine, the nearest %.2f m; %d rescues; at least %d of 16 places round each" % [seen, beside, closest, saved, least_room])

## b walks into the lamp's pool at `at` and is hung; a walks there at a walk, from 7 m down the hall or from the bay on
## the engine's other side, and holds F. "" when b stands again, clear of the engine; else what went wrong.
static func _rescue(r: HostRules, s0: Run.RunState, at: Vector2, bay: bool) -> String:
	var s := s0
	var plan := s.plan
	var box := Station.engine_box(plan)
	var side := -1.0 if at.x > box.get_center().x else 1.0
	var out := box.get_center().x + side * (box.size.x * 0.5 + 0.6)
	var points: Array[Vector2] = [at]
	var from := Vector2(box.get_center().x, at.y + 7.0)
	if bay:
		from = Vector2(out, box.position.y + 0.6)
		points = [Vector2(out, box.end.y + 0.6), at]
	var bodies := {"a": Move.Body.make(from.x, from.y, 0, 0.0), "b": Move.Body.make(at.x, at.y + 1.6, 0, 0.0)}
	var hung := false
	for k in 700:
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			if p.id == "b" and p.status == &"ok" and not hung:
				bodies["b"] = Run.move_in_run(s, bodies["b"], 0.0, -minf(0.15, maxf(0.0, _v(bodies["b"]).y - at.y)), RADIUS)
			elif p.id == "b":
				bodies["b"] = p.body
			elif hung and _v(bodies["a"]).distance_to(at) > 0.9:
				var here := _v(bodies["a"])
				if points.size() > 1 and here.distance_to(points[0]) < 0.1:
					points.pop_front()
				var step := (points[0] - here).limit_length(0.15)
				bodies["a"] = Run.move_in_run(s, bodies["a"], step.x, step.y, RADIUS)
			var inp := Run.PlayerInput.make(p.id, bodies[p.id], 1.65, 0.0, 0.0, 90.0, 70.0)
			inp.use = p.id == "a" and _v(bodies["a"]).distance_to(at) <= 0.9
			ins.append(inp)
		s = r.step(s, ins, DT).state
		for p in s.players:
			if p.id != "b":
				continue
			if p.status == &"down":
				hung = true
				if _gap(plan, _v(p.body)) < RADIUS:
					return "hung in the engine"
			elif p.status == &"ok" and hung:
				return "" if _gap(plan, _v(p.body)) >= RADIUS else "stood up in the engine"
			elif p.status != &"ok":
				return "out before anyone came, the friend %.1f m off" % _v(bodies["a"]).distance_to(at)
	return "never taken" if not hung else "not reached, the friend %.1f m off" % _v(bodies["a"]).distance_to(at)

func test_a_thing_thrown_at_it_lands_beside_it(t: T) -> void:
	for plan in _plans(3 if t.quick else 15):
		var b := Station.engine_box(plan)
		var solids := Run.solids_in(_view(plan, true))
		var inside_before := 0
		for from: Vector2 in [Vector2(b.get_center().x, b.end.y + 4.0), Vector2(b.position.x - 1.5, b.get_center().y), Vector2(b.end.x + 1.5, b.end.y + 1.0)]:
			for k in 24:
				var yaw := TAU * k / 24.0
				var at := Cones.landing(plan, solids, Move.Body.make(from.x, from.y, 0, 0.0), yaw, 0.0)
				t.check(at == null or _gap(plan, _v(at)) >= Cones.CLEARANCE - NONE, "%s: thrown from %s at %.2f it lands clear" % [plan.seed, from, yaw])
				var old := Cones.landing(plan, Run.solids_in(_view(plan, false)), Move.Body.make(from.x, from.y, 0, 0.0), yaw, 0.0)
				inside_before += 1 if old != null and _gap(plan, _v(old)) == 0.0 else 0
		t.note("%s: %d of 72 throws landed inside it before" % [plan.seed, inside_before])
		# A flare flies further and bursts where it stops: before the steel, never in it nor in the other bay.
		var through := {true: 0, false: 0}
		for on: bool in [true, false]:
			for from: Vector2 in [Vector2(b.get_center().x, b.end.y + 2.0), Vector2(b.position.x - 1.0, b.get_center().y), Vector2(b.end.x + 1.0, b.get_center().y)]:
				for k in 24:
					var s := _view(plan, on)
					var p := Run.RunPlayer.new()
					p.id = "a"
					p.body = Move.Body.make(from.x, from.y, 0, 0.0)
					Run._burst_flare(s, p, TAU * k / 24.0, [p] as Array[Run.RunPlayer], {}, 0.0, [] as Array[Dictionary])
					var burst: Dictionary = s.flare_bursts[0]
					var end := Vector2(float(burst["x"]), float(burst["z"]))
					var crossed := (from.x < b.position.x and end.x > b.end.x) or (from.x > b.end.x and end.x < b.position.x)
					through[on] = int(through[on]) + (1 if _gap(plan, end) == 0.0 or crossed else 0)
		t.check(int(through[true]) == 0, "%s: no flare bursts in it or beyond it (%d of 72)" % [plan.seed, through[true]])
		t.check(int(through[false]) > 0, "%s: as they did before (%d of 72)" % [plan.seed, through[false]])

# --- 7. the rooms -------------------------------------------------------------------------------------------

func test_the_rooms(t: T) -> void:
	t.check(not HostRules.engine_solid_by_arg(), "the server's room: off without engine_solid=1")
	HostRules.test_on = ["engine_solid"] as Array[String]
	t.check(HostRules.engine_solid_by_arg(), "engine_solid=1: on")
	HostRules.test_on = [] as Array[String]
	var server := FileAccess.get_file_as_string("res://server/room.gd")
	t.check(server.contains("HostRules.engine_solid_by_arg():\n\t\trules.add_engine_solid()"), "server/room.gd asks for it by its argument")
	if FileAccess.file_exists("res://server/run-on-host.sh"):
		t.check((FileAccess.get_file_as_string("res://server/run-on-host.sh") + " ").contains(" engine_solid=1 "), "the home server starts with engine_solid=1")
	var original := Session.deck
	Session.deck = Places.FULL
	for on: bool in [true, false]:
		var off: Array[String] = []
		if not on:
			off.append("engine_solid")
		HostRules.test_off = off
		var room := LocalRoom.new()
		room.open_local("rx4-solo", "Tester", true)
		room.late_archive_root = ""
		room.start_playtest(7)
		for i in 10:
			room.poll(i * 0.05)
		t.eq(room.host.state.engine_solid, on, "playing alone, engine_solid=%d: the run" % int(on))
		t.eq(Session.engine_solid(room.client.latest), on, "playing alone, engine_solid=%d: the screen" % int(on))
		room.leave()
	HostRules.test_off = [] as Array[String]
	Session.deck = original
