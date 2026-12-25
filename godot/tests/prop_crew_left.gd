# Who the residents count as the crew after somebody has left the game (sim/run.gd crew_there, with_gone_mark): only
# those still there, so one player left of four is hunted as one who plays alone.
#   - the Temp's chase (sim/lonely.gd): the lone speed, from the tick the last crewmate leaves;
#   - the Reactor (sim/station_floor.gd): how fast the four go, and how many of them wake at the cut; a body already up
#     never lies down again because somebody left;
#   - the last stand (sim/last_stand.gd): none for a player who is alone because the others went home, one as ever
#     when crewmates are down; one that is on stays on;
#   - the reading time of the lift's card counts the names it prints;
#   - over real sockets: a player whose network dies and who comes back does not turn the chase back and forth.
# With the flag off everything counts as it did. Run alone: npm run godot:test -- prop_crew_left
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Entity = preload("res://sim/entity.gd")
const Lonely = preload("res://sim/lonely.gd")
const Deal = preload("res://sim/deal.gd")
const Settings = preload("res://sim/settings.gd")
const SR = preload("res://sim/station_floor.gd")
const Station = preload("res://sim/station.gd")
const PropLonely = preload("res://tests/prop_lonely.gd")
const PropStand = preload("res://tests/prop_last_stand.gd")
const PropGone = preload("res://tests/prop_gone.gd")
const PropDeal = preload("res://tests/prop_deal.gd")
const PropTerminal = preload("res://tests/prop_terminal.gd")
const Contract = preload("res://sim/contract.gd")
const DropNet = preload("res://tests/drop_net.gd")
const RoomClient = preload("res://net/room_client.gd")

const DT := 0.05

# ---------------------------------------------------------------------------------------------
# The Temp.

## Four on the Annex, b0 alone in the Temp's sight, the others in a far corner. The speed it chases b0 at on each of 20
## ticks; the ids in `leave` leave the game before tick `at`.
static func _chase(row: Array, leave: Array, at: int, marked := true, tuned := {}) -> Array[float]:
	var ids: Array[String] = ["b0", "b1", "b2", "b3"]
	var s := PropLonely.floor_run(str(row[0]), ids, false, true)
	if marked:
		s = Run.with_gone_mark(s)
	if not tuned.is_empty():
		s = Run.with_tuning(s, tuned)
	var plan := s.plan
	var far := PropLonely.cell_body(plan, row[3])
	var me := PropLonely.cell_body(plan, row[2])
	var bodies := {"b0": me, "b1": far, "b2": far, "b3": far}
	var tb := PropLonely.cell_body(plan, row[1])
	s = PropLonely.temp_at(PropLonely.stand(s, bodies), tb, Entity.yaw_toward(me.x - tb.x, me.z - tb.z))
	var out: Array[float] = []
	for k in 20:
		if k == at:
			for id: String in leave:
				s = PropGone.left(s, id)
		var r := Run.step_run(s, PropLonely.inputs(s, bodies, false), DT)
		s = r.state
		out.append(s.orderly.speed if s.orderly.lonely_phase == &"chase" else -1.0)
	return out

func test_the_temp(t: T) -> void:
	var setups: Array = PropLonely.new()._line_setups(3 if t.quick else 10, 10.0, 14.0)
	t.check(not setups.is_empty(), "there are places to begin")
	for row: Array in setups:
		var tag := str(row[0])
		var all := _chase(row, [], 0)
		var one := _chase(row, ["b1", "b2", "b3"], 0)
		var two := _chase(row, ["b2", "b3"], 0)
		var mid := _chase(row, ["b1", "b2", "b3"], 8)
		var off := _chase(row, ["b1", "b2", "b3"], 0, false)
		t.check(absf(all[5] - Lonely.CHASE_SPEED) < 1e-6, "%s: four are there: %.2f m/s" % [tag, all[5]])
		t.check(absf(two[5] - Lonely.CHASE_SPEED) < 1e-6, "%s: two are there: %.2f m/s" % [tag, two[5]])
		t.check(absf(one[5] - Lonely.SOLO_CHASE_SPEED) < 1e-6, "%s: three have left: %.2f m/s, as playing alone" % [tag, one[5]])
		t.check(absf(mid[7] - Lonely.CHASE_SPEED) < 1e-6 and range(8, 20).all(func(k: int) -> bool: return absf(mid[k] - Lonely.SOLO_CHASE_SPEED) < 1e-6),
			"%s: three leave in the middle of the chase: slower from that tick, and it stays so (%s)" % [tag, mid])
		t.check(absf(off[5] - Lonely.CHASE_SPEED) < 1e-6, "%s: with the flag off it counts everybody as before" % tag)
		var set_ := _chase(row, ["b1", "b2", "b3"], 0, true, {&"temp.speed": 4.4, &"temp.alone_speed": 2.0})
		t.check(absf(set_[5] - 2.0) < 1e-6, "%s: the host's own setting for one player: %.2f" % [tag, set_[5]])

# ---------------------------------------------------------------------------------------------
# The Reactor.

static func _crew(n: int, gone: int, at: Move.Body) -> Array[SR.Crew]:
	var out: Array[SR.Crew] = []
	for i in n:
		var c := SR.Crew.make("p%d" % i, at, &"ok" if i < n - gone else &"leftBehind", &"walk", false, i < n - gone)
		c.gone = i >= n - gone
		out.append(c)
	return out

## The four after a cut, the crew far from them by the lift. `gone_at`: seconds after the cut at which three leave (-1:
## gone before the floor). [seconds after the cut each body began to crawl, whether one lay down again, the fastest run].
static func _wakes(seed: String, n: int, gone: int, gone_at: float, given: Dictionary) -> Dictionary:
	var plan := Station.generate_station(seed, 7)
	var st := SR.make(plan)
	var door: Vector3 = plan.station["lift_door"]
	var me := Move.Body.make(door.x, door.z, 0, 0.0)
	var tuning := Settings.make(given)
	var ev: Array[Dictionary] = []
	SR.step(st, _crew(n, gone if gone_at < 0.0 else 0, me), 0.0, DT, tuning, ev)
	st.power = SR.Power.EMERGENCY
	st.hold_left = 0.0
	var woke := [-1.0, -1.0, -1.0, -1.0]
	var slept := false
	var fastest := 0.0
	var t := 0.0
	while t < 40.0:
		t += DT
		var before: Array[Move.Body] = []
		for b in st.bodies:
			before.append(b.body)
			b.wind = 0.0
		var up: Array[bool] = []
		for i in 4:
			up.append(st.awake - SR.wake_time(st, i, tuning) >= 0.0)
		SR.step(st, _crew(n, gone if st.awake >= gone_at else 0, me), t, DT, tuning, ev)
		for i in 4:
			var now := st.awake - SR.wake_time(st, i, tuning) >= 0.0
			if now and float(woke[i]) < 0.0:
				woke[i] = st.awake
			slept = slept or (up[i] and not now)
			if st.bodies[i].phase == "zombie_run":
				fastest = maxf(fastest, Vector2(st.bodies[i].body.x - before[i].x, st.bodies[i].body.z - before[i].z).length() / DT)
	return {"woke": woke, "slept": slept, "fastest": fastest}

func test_the_reactor(t: T) -> void:
	# Without the senses the four come for whoever is there; no lunge, so the run's speed is all there is.
	var given := {&"reactor.senses": 0.0, &"reactor.alone_scale": 60.0, &"reactor.pair_scale": 80.0, &"reactor.crawl_time": 1.0}
	var count := func(r: Dictionary) -> int:
		return (r["woke"] as Array).filter(func(w: float) -> bool: return w >= 0.0).size()
	for i in (2 if t.quick else 6):
		var seed := "left-%d" % i
		var one := _wakes(seed, 1, 0, -1.0, given)
		var left := _wakes(seed, 4, 3, -1.0, given)
		var four := _wakes(seed, 4, 0, -1.0, given)
		var pair := _wakes(seed, 4, 2, -1.0, given)
		t.eq(count.call(four), 4, "%s: all of the four wake for a crew of four" % seed)
		t.eq(count.call(one), SR.WAKE_ALONE, "%s: for one player %d do" % [seed, SR.WAKE_ALONE])
		t.eq(left["woke"], one["woke"], "%s: three have gone home: the same as for one" % seed)
		t.eq(count.call(pair), SR.WAKE_PAIR, "%s: two have gone home: as for two" % seed)
		t.check(float(left["fastest"]) <= SR.RUN_SPEED * 0.6 + 1e-3 and float(left["fastest"]) > SR.RUN_SPEED * 0.5, "%s: and they run as for one (%.2f m/s)" % [seed, float(left["fastest"])])
		t.check(float(four["fastest"]) > SR.RUN_SPEED * 0.9, "%s: for four at the full speed (%.2f m/s)" % [seed, float(four["fastest"])])
		# Three leave once all are up: nobody lies down again.
		var late := _wakes(seed, 4, 3, 12.0, given)
		t.check(count.call(late) == 4 and not bool(late["slept"]), "%s: three leave later: whoever is up stays up (%s)" % [seed, late])

## The run tells the four's rules who has left.
func test_the_run_tells_the_reactor(t: T) -> void:
	const PropStation = preload("res://tests/prop_station.gd")
	for marked: bool in [true, false]:
		var r := PropStation.rules(7, true)
		var s := r.prepare(Run.create_run("left-run", ["p0", "p1", "p2", "p3"], r.deck, true, true, true))
		if marked:
			s = Run.with_gone_mark(s)
		var held := func() -> Array[Run.PlayerInput]:
			var out: Array[Run.PlayerInput] = []
			for p in s.players:
				if not p.id in ["p1", "p2", "p3"]:
					out.append(Run.PlayerInput.make(p.id, p.body, 1.65, 0.0, 0.0, 90.0, 70.0))
			return out
		for _k in 5:
			s = r.step(s, held.call(), DT).state
		for id: String in ["p1", "p2", "p3"]:
			s = PropGone.left(s, id)
		for _k in 5:
			s = r.step(s, held.call(), DT).state
		t.check(s.station != null, "on the Reactor")
		if s.station != null:
			t.eq((s.station as SR.StationFloor).crew_n, 1 if marked else 4, "three have left, marked %s: the four wake for" % marked)

# ---------------------------------------------------------------------------------------------
# The last stand.

func test_the_last_stand(t: T) -> void:
	var begins := func(s: Run.RunState, ticks: int) -> int:
		var n := 0
		for _k in ticks:
			var r := PropStand.tick(s)
			s = r[0]
			n += PropStand.events_of(r[1], "lastStand").size()
		return n
	var four := Run.with_gone_mark(PropStand.parked_floor("left-stand", 4, true))
	# Three have gone home: the one there plays alone.
	var alone := four
	for id: String in ["p1", "p2", "p3"]:
		alone = PropGone.left(alone, id)
	t.eq(begins.call(alone, 20), 0, "the only one who has not gone home is no last one standing")
	var off := PropStand.parked_floor("left-stand", 4, true)
	for id: String in ["p1", "p2", "p3"]:
		off = PropGone.left(off, id)
	t.eq(begins.call(off, 20), 1, "with the flag off it was one")
	# One has gone home and two are out: the fourth is.
	var last := PropGone.left(four, "p3")
	last = PropStand.set_status(PropStand.set_status(last, "p1", &"out"), "p2", &"out")
	t.eq(begins.call(last, 20), 1, "one has gone home and two are out: the last one standing")
	# It is on, and those who are out leave the game: it stays on with the bonus that was shown.
	var r := PropStand.tick(last)
	var on: Run.RunState = r[0]
	var mult := on.stand.mult
	on = Run.with_gone(Run.with_gone(on, "p1"), "p2")
	for k in 20:
		r = PropStand.tick(on)
		on = r[0]
		t.check(on.stand.id == "p0" and on.stand.mult == mult and PropStand.events_of(r[1], "lastStandEnd").is_empty(), "tick %d: it stays on when those who are out leave" % k)
	on = PropStand.set_status(on, "p0", &"down")
	on = PropStand.tick(on)[0]
	t.eq(on.stand.id, "", "and ends when they fall")

# ---------------------------------------------------------------------------------------------
# The card on the ride.

func test_the_card_is_read_by_those_there(t: T) -> void:
	for gone: int in [0, 3]:
		var s := Run.with_gone_mark(Run.create_run("left-card", ["p0", "p1", "p2", "p3"], [], true, true, true))
		s = Run.with_deal(s)
		s.deal_read = true
		for k: int in gone:
			s = PropGone.left(s, "p%d" % (3 - k))
		var found := false
		for depth in range(1, 12):
			var at := s.copy()
			at.depth = depth
			at.phase = &"riding"
			at.timer = 1.0
			var card := Deal.draw(at.tuning, at.seed, at.day_index, depth, at.deck, at.clinic_once)
			var ev: Array[Dictionary] = []
			Run._deal_ride(at, at.t, ev)
			if card == &"" or ev.is_empty():
				continue
			found = true
			var want := maxf(maxf(1.0, Deal.ride_time(at.tuning)), Deal.read_time(at.tuning, card, 4 - gone) + Deal.answer_time(at.tuning))
			t.check(absf(at.timer - want) < 1e-9, "%d gone, floor %d, %s: %.2f s, want %.2f" % [gone, depth, card, at.timer, want])
		t.check(found, "%d gone: a card was dealt" % gone)

## The same with a contract beside the card: the halt's reading time.
func test_the_halt_is_read_by_those_there(t: T) -> void:
	var tried := 0
	for i in range(1, 400):
		var depth := 1 + i % 4
		var s0 := Run.with_gone_mark(PropTerminal.at_floor("left-halt-%d" % i, depth, 4))
		var card := Deal.draw(s0.tuning, s0.seed, s0.day_index, depth, s0.deck, s0.clinic_once)
		if card == &"" or absf(Deal.read_time(s0.tuning, card, 1) - Deal.read_time(s0.tuning, card, 4)) < 1e-6:
			continue
		for id: String in ["p1", "p2", "p3"]:
			s0 = PropGone.left(s0, id)
		var s: Run.RunState = PropDeal.ride(s0)[0]
		var o := PropTerminal.offer_of(s)
		var d: Deal.DealState = s.deal
		if o == null or d == null or d.offer == null:
			continue
		var read := func(n: int) -> float:
			return Contract.halt_times(s.tuning, Deal.read_time(s.tuning, d.offer.card, n), Contract.read_time(s.tuning, o))[0]
		if absf(float(read.call(1)) - float(read.call(4))) < 1e-6:
			continue
		tried += 1
		t.check(absf(o.read_until - o.opened - float(read.call(1))) < 1e-6, "left-halt-%d, %s: read for %.2f s, want %.2f" % [i, d.offer.card, o.read_until - o.opened, float(read.call(1))])
		if tried >= 3:
			break
	t.check(tried > 0, "a card that prints names came with a contract")

# ---------------------------------------------------------------------------------------------
# A dead network, and back.

## Two on the Annex, the second's network dies: how many the rules count, every moment until they are in the run again.
func test_a_drop_and_a_return_do_not_flicker(t: T) -> void:
	var net := DropNet.Net.new("left-drop")
	var c := PropGone.crew(t, net, 2, "left", 3)
	net.run(1.0)
	var counts: Array[int] = []
	var watch := func() -> bool:
		if net.room.host != null:
			var n := Run.crew_there(net.room.host.state.players)
			if counts.is_empty() or counts[-1] != n:
				counts.append(n)
		return false
	net.run(0.2, watch)
	var bob: RoomClient = c.clients[1]
	net.silent[bob] = true
	net.run(1.5, watch)
	t.eq(counts, [2] as Array[int], "silent for a second and a half: still counted")
	net.silent.erase(bob)
	net.run(1.0, watch)
	t.eq(counts, [2] as Array[int], "a moment's silence and back: nothing changed")
	net.silent[bob] = true
	net.run(1.0, watch)
	var back := net.join(bob._name, c.dirs[1])
	net.run(9.0, func() -> bool:
		watch.call()
		return back.status in ["lobby", "running"] and not net.room.people.has(bob.my_id) and net.room.claims.is_empty())
	net.run(1.0, watch)
	t.eq(counts, [2, 1] as Array[int], "the old seat is given up once")
	back.set_ready(true)
	net.run(0.5, watch)
	var s := net.room.host.state.copy()
	s.phase = &"arriving"
	s.timer = 1.0
	net.room.host.state = s
	net.run(3.0, func() -> bool:
		watch.call()
		return net.room.in_run(back.my_id))
	net.run(0.5, watch)
	t.eq(counts, [2, 1, 2] as Array[int], "and they count again from the lift's next stop: once down, once up")
	net.stop()
