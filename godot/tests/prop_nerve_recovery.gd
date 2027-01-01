extends RefCounted
# NERVE3 (the run flag nerve_recovery; sim/run.gd nerve_danger, sim/nerve.gd): Nerve comes back out of danger.
#   1. Alone, in the light: five seconds clear, then 1.5 a second standing still and 0.5 moving slowly, up to 60. Danger just before
#      the five seconds are over begins them again. Sprinting gives nothing.
#   2. Standing by a teammate 3 a second and aboard the returned lift 5, at once and up to 100; only the best one counts. Nothing
#      ever lowers a reading to a limit.
#   3. In danger everything costs what it did, and standing still in the middle of a chase does not help.
#   4. What danger is on each floor: the Clinic's Orderly with a clear line (and by its nearness behind cover too), the Temp's chase, the
#      Playroom's counts and Minder, the Groundskeeper over somebody, the Reactor's four when they are up; and a danger's hold.
#   5. The Reactor's parked body, which nobody sees, takes nothing any more.
#   6. The arrow: up, down, blank when steady or at a limit; a single blow and a drink show for half a second while nothing else moves it.
#   7. Off: nothing is read, written or sent. The rooms ask for it unless started with nerve_recovery=0.
#   8. Through the network, 200 ms and 3 % loss: two screens, two readings, two arrows. Alone in the game's own room.
# Breaks proved red: see the report of NERVE3.

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Nerve = preload("res://sim/nerve.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Entity = preload("res://sim/entity.gd")
const Lonely = preload("res://sim/lonely.gd")
const Day = preload("res://sim/day.gd")
const Seek = preload("res://sim/seek.gd")
const Hearing = preload("res://sim/hearing.gd")
const Hiding = preload("res://sim/hiding.gd")
const Noises = preload("res://sim/noise.gd")
const Places = preload("res://sim/places.gd")
const Settings = preload("res://sim/settings.gd")
const Stamina = preload("res://sim/stamina.gd")
const StationRules = preload("res://sim/station_floor.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Transport = preload("res://net/transport.gd")
const Hud = preload("res://client/hud.gd")
const PropShaken = preload("res://tests/prop_shaken.gd")
const PropNerve = preload("res://tests/prop_nerve.gd")
const PropCarton = preload("res://tests/prop_nerve_carton.gd")
const PropCabinet = preload("res://tests/prop_cabinet.gd")
const PropStation = preload("res://tests/prop_station.gd")
const PropLonely = preload("res://tests/prop_lonely.gd")
const BedCount = preload("res://tests/prop_bed_count.gd")

const DT := 0.05
const EPS := 1e-6

## A Clinic floor out of the lift with the resident off, everybody `apart` metres from the one before.
static func fixture(ids: Array[String], value: float, apart := 30.0, on := true, place := Places.CLINIC) -> Run.RunState:
	var s := Run.create_run("nerve-back", ids, [place])
	s.nerve_passive = true
	if on:
		s = Run.with_nerve_recovery(s)
	s.phase = &"away"
	s.seek_off = true
	for i in ids.size():
		s.players[i].body = Move.Body.make(20 + apart * i, 20, 0, 0)
		s.players[i].aboard = false
		s.nerve_readings[ids[i]] = value
	return s

## One tick of the reading alone, on a floor that otherwise stands still. `to`: {id: body}; `gait`: {id: gait}.
static func tick(s: Run.RunState, to := {}, gait := {}, events: Array[Dictionary] = [], dt := DT) -> Run.RunState:
	var next := s.copy()
	next.t += dt
	var players: Array[Run.RunPlayer] = []
	var inputs := {}
	for p in s.players:
		var q := p.copy()
		q.body = to.get(p.id, p.body)
		players.append(q)
		var i := PropNerve.eyes(p.id, q.body)
		i.gait = gait.get(p.id, &"walk")
		inputs[p.id] = i
	next.players = players
	for e in events:
		e["t"] = next.t
	Run._step_nerve(s, next, inputs, dt, events)
	return next

static func rest(s: Run.RunState, secs: float, gait := {}) -> Run.RunState:
	for _k in roundi(secs / DT):
		s = tick(s, {}, gait)
	return s

## `id` walks to and fro, always moving, for `secs`.
static func walk(s: Run.RunState, id: String, secs: float, gait := &"walk") -> Run.RunState:
	var from: Move.Body = s.players[s.players.map(func(p: Run.RunPlayer) -> String: return p.id).find(id)].body
	for k in roundi(secs / DT):
		var off := 0.1 * (1 + k % 10)
		s = tick(s, {id: Move.Body.make(from.x + off, from.z, from.level, from.y)}, {id: gait})
	return s

## The same through the run's own step, everybody where they are.
static func real(s: Run.RunState, secs: float) -> Run.RunState:
	for _k in roundi(secs / DT):
		var inputs: Array[Run.PlayerInput] = []
		for p in s.players:
			inputs.append(PropNerve.eyes(p.id, p.body))
		s = Run.step_run(s, inputs, DT).state
	return s

static func dark(s0: Run.RunState, on: bool) -> Run.RunState:
	var s := s0.copy()
	s.blink = null
	if on:
		s.blink = Run.BlinkState.new()
		s.blink.announced = true
		s.blink.at = s.t
		s.blink.len = 100.0
		s.blink.ends_at = s.t + 100.0
	return s

func _is(t: T, s: Run.RunState, id: String, want: float, what: String) -> void:
	t.check(absf(Run.nerve_of(s, id) - want) < 1e-4, "%s: %.4f, want %.4f" % [what, Run.nerve_of(s, id), want])

static func arrow_of(s: Run.RunState, id: String) -> int:
	return int(Run.nerve_view(s, id)[7])

# ---- 1. Alone.

func test_alone_ten_to_sixty_after_the_danger(t: T) -> void:
	# The dark takes it to 10; then the light is back.
	var s := rest(dark(fixture(["A"], 13.0), true), 1.0)
	_is(t, s, "A", 10.0, "the danger takes it to 10")
	s = dark(s, false)
	var five := rest(s, 5.0)
	_is(t, five, "A", 10.0, "five seconds clear: nothing yet")
	t.eq(arrow_of(five, "A"), 0, "and no arrow before that")
	var fifteen := rest(five, 10.0)
	_is(t, fifteen, "A", 25.0, "at 15 s")
	t.check(not Run.shaken(fifteen, "A"), "no longer shaken")
	fifteen.paced = true
	t.eq(Run.sprint_seconds(fifteen, "A"), Stamina.PACED_SPRINT_SECONDS, "the normal sprint is back")
	var before := rest(five, 9.9)
	before.paced = true
	t.check(Run.shaken(before, "A") and Run.sprint_seconds(before, "A") < Stamina.PACED_SPRINT_SECONDS, "a tenth of a second before it was not")
	fifteen.paced = false
	var late := rest(fifteen, 30.0)
	_is(t, late, "A", 60.0, "at 45 s")
	_is(t, rest(late, 20.0), "A", 60.0, "and no further alone")
	var w := walk(s, "A", 15.0)
	_is(t, w, "A", 15.0, "walking slowly the same 15 s")
	_is(t, walk(s, "A", 15.0, &"creep"), "A", 15.0, "creeping along counts as walking slowly")
	_is(t, walk(s, "A", 15.0, &"sprint"), "A", 10.0, "a sprint gives nothing")
	_is(t, rest(s, 15.0, {"A": &"creep"}), "A", 10.0 + 0.0, "crouched on one spot is no rest")
	# The run's own step says the same.
	_is(t, real(fixture(["A"], 10.0), 15.0), "A", 25.0, "through the run's own step")

func test_danger_just_before_the_five_seconds_begins_them_again(t: T) -> void:
	var s := rest(fixture(["A"], 10.0), 4.9)
	s = dark(tick(dark(s, true)), false)
	_is(t, s, "A", 10.0 - 3.0 * DT, "one tick of danger at 4.9 s")
	s = rest(s, 5.0)
	_is(t, s, "A", 9.85, "five more seconds without a gain")
	_is(t, rest(s, 1.0), "A", 11.35, "then it comes")
	_is(t, rest(fixture(["A"], 10.0), 6.0), "A", 11.5, "without the danger it had come a second earlier")

func test_a_late_packet_is_not_a_rest(t: T) -> void:
	# Walking, but every third tick has no new step from the wire.
	var s := rest(fixture(["A"], 10.0), 5.0)
	var x := 20.0
	for k in 200:
		if k % 3 != 0:
			x += 0.1
		s = tick(s, {"A": Move.Body.make(x, 20, 0, 0)})
		if k > 10:
			t.eq(arrow_of(s, "A"), 1, "the arrow does not flicker (%d)" % k)
	# (The five seconds were stood through, so the first ticks may be a rest's.)
	t.check(Run.nerve_of(s, "A") < 15.0 + 0.15, "the slow rate, not the rest's: %.3f" % Run.nerve_of(s, "A"))
	t.check(Run.nerve_of(s, "A") > 15.0 - 0.1, "and all of it: %.3f" % Run.nerve_of(s, "A"))

func test_dark_places_give_no_walk(t: T) -> void:
	var s := fixture(["A"], 10.0)
	var d := DangerFx.DangerFloor.new()
	d.dark = [[0, 0.0, 0.0, 60.0, 60.0, 1.0e9, 0, 0.0]]
	s.dangers = d
	_is(t, walk(s, "A", 15.0), "A", 10.0, "walking where a danger put the lights out")

# ---- 2. By a teammate, and in the lift.

func test_by_a_teammate_at_once_and_all_the_way(t: T) -> void:
	var s := fixture(["A", "B"], 10.0, 7.9)
	var five := rest(s, 5.0)
	_is(t, five, "A", 25.0, "five seconds by a teammate")
	_is(t, five, "B", 25.0, "and the same for them")
	_is(t, real(s, 5.0), "A", 25.0, "through the run's own step")
	_is(t, rest(s, 40.0), "A", 100.0, "all the way")
	_is(t, rest(rest(s, 10.0), 5.0), "A", 55.0, "past the five seconds still only the best rate counts")
	_is(t, rest(fixture(["A", "B"], 10.0, 8.1), 5.0), "A", 10.0, "8.1 m off is alone")
	var three := fixture(["A", "B", "C"], 10.0, 3.0)
	_is(t, rest(three, 5.0), "B", 25.0, "two teammates give no more than one")

func test_the_returned_lift_as_it_boards(t: T) -> void:
	for ids: Array[String] in [["A"] as Array[String], ["A", "B"] as Array[String]]:
		var s := fixture(ids, 10.0, 1.0)
		for p in s.players:
			p.aboard = true
		s.phase = &"boarding"
		_is(t, rest(s, 5.0), "A", 35.0, "%d aboard for five seconds" % ids.size())
		_is(t, rest(s, 25.0), "A", 100.0, "all the way")
		_is(t, rest(dark(s, true), 2.0), "A", 10.0 - (6.0 if ids.size() == 1 else 4.0), "in the dark nothing comes, and it costs what it did")
		s.phase = &"unloading"
		_is(t, rest(s, 5.0), "A", 10.0 if ids.size() == 1 else 25.0, "the lift that brought them is not it")
		s.phase = &"boarding"
		s.players[0].aboard = false
		_is(t, rest(s, 5.0), "A", 10.0 if ids.size() == 1 else 25.0, "nor is standing before it")

func test_a_resident_at_the_door_stops_the_lifts_gain(t: T) -> void:
	var s := fixture(["A"], 50.0)
	s.phase = &"boarding"
	s.players[0].aboard = true
	s.seek_off = false
	s.orderly = s.orderly.copy()
	s.orderly.body = Move.Body.make(24, 20, 0, 0)
	_is(t, rest(s, 5.0), "A", 40.0, "it stands 4 m off: only what it takes")

func test_nothing_lowers_a_reading_to_a_limit(t: T) -> void:
	_is(t, rest(fixture(["A"], 80.0), 30.0), "A", 80.0, "at rest from 80")
	_is(t, walk(fixture(["A"], 80.0), "A", 30.0), "A", 80.0, "walking from 80")
	_is(t, rest(fixture(["A"], 59.99), 6.0), "A", 60.0, "and the limit is met exactly")
	t.eq(Nerve.recover(80.0, 1.0, [[1.5, 60.0], [0.5, 60.0]]), 80.0, "the sum itself")
	t.eq(Nerve.recover(10.0, 1.0, [[1.5, 60.0], [3.0, 100.0], [5.0, 100.0]]), 15.0, "the best one, not all of them")
	t.eq(Nerve.recover(99.0, 1.0, [[5.0, 200.0]]), 100.0, "never past full")

# ---- 3. In danger.

func test_a_chase_in_the_dark_costs_what_it_did(t: T) -> void:
	var s := dark(rest(fixture(["A"], 100.0), 60.0), true)
	s.seek_off = false
	s.orderly = s.orderly.copy()
	s.orderly.body = Move.Body.make(24, 20, 0, 0)
	_is(t, rest(s, 10.0), "A", 50.0, "ten seconds of it, stopped in the middle")
	_is(t, walk(s, "A", 10.0), "A", 50.0, "and on the move")
	var off := s.copy()
	off.nerve_recovery = false
	_is(t, rest(off, 10.0), "A", 50.0, "as before")
	# The old point a second by a teammate goes on in danger, and no more than that.
	var two := dark(fixture(["A", "B"], 100.0, 2.0), true)
	_is(t, rest(two, 10.0), "A", 80.0, "in the dark with a teammate")

func test_a_witnessed_catch_costs_the_same_and_begins_the_time_again(t: T) -> void:
	var s := fixture(["A", "B"], 100.0)
	var pair := PropShaken._pair(s, false)
	if not t.check(pair.size() == 2, "two who see each other"):
		return
	s.players[0].body = pair[0]
	s.players[1].body = pair[1]
	s = rest(s, 20.0)
	s.nerve_readings = {"A": 40.0, "B": 100.0}
	s.players[1].status = &"caught"
	var next := s.copy()
	next.t += DT
	var yaw := Entity.yaw_toward(pair[1].x - pair[0].x, pair[1].z - pair[0].z)
	Run._step_nerve(s, next, {"A": Run.PlayerInput.make("A", pair[0], 1.65, yaw, 0.0, 90.0, 70.0)}, DT, [{"type": "caught", "t": next.t, "playerId": "B"}])
	var was := Run.nerve_of(next, "A")
	t.check(was >= 25.0 - EPS and was <= 25.0 + 1.5 * DT + EPS, "15 less (%.3f)" % was)
	t.eq(arrow_of(next, "A"), -1, "the arrow falls")
	_is(t, rest(next, 5.0), "A", was, "then five seconds without a gain")
	t.check(Run.nerve_of(rest(next, 6.0), "A") > was + 1.0, "and then it comes")

func test_the_springing_bed_costs_the_same_and_begins_the_time_again(t: T) -> void:
	var cost := {}
	for on: bool in [false, true]:
		var rig := BedCount.Rig.new("bc-warn-1", ["a"] as Array[String], 1)
		if on:
			rig.s = Run.with_nerve_recovery(rig.s)
		var i := rig.find(true)
		BedCount._stir(rig, i, false)
		rig.use["a"] = false
		var full := Run.nerve_of(rig.s, "a")
		for _k in 200:
			if rig.count("dangerStartle") > 0:
				break
			rig.tick()
		if not t.check(rig.count("dangerStartle") == 1, "it sits up"):
			return
		cost[on] = full - Run.nerve_of(rig.s, "a")
		if on:
			t.check(not rig.s.nerve_calm.has("a") and arrow_of(rig.s, "a") == -1, "the time begins again and the arrow falls (%s)" % str(rig.s.nerve_arrow))
	t.check(absf(cost[true] - cost[false]) < EPS and cost[true] > 1.0, "the same fright (%s)" % str(cost))

func test_exactly_twenty_five_both_ways(t: T) -> void:
	var s := rest(fixture(["A"], 24.0), 5.0)
	s.nerve_readings = {"A": 25.0 - 1.5 * DT}
	t.check(Run.shaken(s, "A"), "just under 25 is shaken")
	s = tick(s)
	t.check(absf(Run.nerve_of(s, "A") - 25.0) < 1e-9 and not Run.shaken(s, "A"), "25 is not (%.12f)" % Run.nerve_of(s, "A"))
	s = dark(s, true)
	s.nerve_readings = {"A": 25.0}
	t.check(not Run.shaken(s, "A"), "on the way down 25 itself is not")
	t.check(Run.shaken(tick(s), "A"), "a tick of the dark later it is")

func test_a_drink_gives_fifty_and_no_more(t: T) -> void:
	for start: float in [10.0, 80.0]:
		var s := PropCarton.carton_run("carton-back", true, start)
		s.seek_off = true
		s = Run.with_nerve_recovery(s)
		var r := PropCabinet.tick(s, {}, {"p0": ["use", 0]})
		var at := r.state
		var drank := false
		var top := 0.0
		var had := 0.0
		for _k in 40:
			var q := PropCabinet.tick(at, {})
			drank = drank or PropCabinet.of_type(q.events, "drank").size() > 0
			if PropCabinet.of_type(q.events, "drank").size() > 0:
				had = Run.nerve_of(at, "p0")
				top = Run.nerve_of(q.state, "p0") - had
				t.eq(arrow_of(q.state, "p0"), 1, "the arrow rises with the drink")
			at = q.state
		t.check(drank, "it was drunk")
		var due := minf(50.0, 100.0 - had)
		t.check(top >= due - EPS and top <= due + 3.0 * DT + EPS, "from %.2f the drink itself gave %.3f, due %.3f" % [had, top, due])

# ---- 4. What danger is.

## A Clinic with its Orderly after A: `seen` with a clear line, else behind a wall; always further off than its nearness counts.
static func hunted(seen: bool, second := false) -> Run.RunState:
	var s := fixture(["A"], 10.0)
	s.seek_off = false
	var o := s.orderly.copy()
	o.mode = &"hunting"
	o.target_id = "A"
	for y in s.plan.height:
		for x in s.plan.width:
			if not Floor.is_walkable(s.plan, o.body.level, x, y):
				continue
			var b := Move.body_at_cell(s.plan, Floor.Pos.make(o.body.level, x, y))
			if Run.in_car(s.car, b) or Vector2(b.x - o.body.x, b.z - o.body.z).length() < 10.0:
				continue
			if Lonely.line_to(s.plan, o, Lonely.Person.make("A", b, 1.65, true)) == seen:
				s.players[0].body = b
				if second:
					s.orderly2 = o
					o = o.copy()
					o.mode = &"dormant"
					o.target_id = null
				s.orderly = o
				return s
	return null

func test_the_clinic_behind_cover_and_in_the_open(t: T) -> void:
	for second: bool in [false, true]:
		var cover := hunted(false, second)
		var open := hunted(true, second)
		if not t.check(cover != null and open != null, "both places are on the floor"):
			return
		_is(t, rest(cover, 15.0), "A", 25.0, "still after them, more than 8 m off and behind cover: 15 s")
		_is(t, rest(open, 15.0), "A", 10.0, "with a clear line nothing comes, and nothing more is taken")
		# Out of cover for one tick at 4.9 s.
		var s := rest(cover, 4.9)
		s = tick(s, {"A": open.players[0].body})
		s = tick(s, {"A": cover.players[0].body})
		s = rest(s, 4.9)
		_is(t, s, "A", 10.0, "seen for a moment at 4.9 s: the time begins again")
		t.check(Run.nerve_of(rest(s, 1.0), "A") > 11.0, "and then it comes")
		# Within its nearness even behind a wall it takes what it did.
		var near := cover.copy()
		var o := near.orderly2.copy() if second else near.orderly.copy()
		o.body = Move.Body.make(near.players[0].body.x + 7.0, near.players[0].body.z, near.players[0].body.level, near.players[0].body.y)
		if second:
			near.orderly2 = o
		else:
			near.orderly = o
		_is(t, rest(near, 2.0), "A", 6.0, "7 m off it takes two a second as before")
		# One that goes for somebody else, or for the lift's call, is no danger to A from there.
		var other := open.copy()
		var p := (other.orderly2 if second else other.orderly).copy()
		p.target_id = "#call"
		if second:
			other.orderly2 = p
		else:
			other.orderly = p
		_is(t, rest(other, 15.0), "A", 25.0, "drawn by the call: clear")

func test_the_annex_alone_and_with_a_teammate(t: T) -> void:
	var s := PropLonely.floor_run("nerve-annex", ["A", "B"], false, false)
	s.nerve_passive = true
	s = Run.with_nerve_recovery(s)
	var at := Move.Body.make(s.car.door_x - s.car.in_x * 4, s.car.door_z - s.car.in_z * 4, 0, 0)
	s = PropLonely.stand(s, {"A": at, "B": Move.Body.make(at.x + 0.6, at.z, 0, 0)})
	s.orderly = s.orderly.copy()
	s.orderly.body = Move.Body.make(at.x + 30, at.z, 0, 0)
	s.nerve_readings = {"A": 10.0, "B": 10.0}
	_is(t, rest(s, 5.0), "A", 25.0, "by a teammate")
	var chased := s.copy()
	chased.orderly = s.orderly.copy()
	chased.orderly.lonely_phase = &"chase"
	chased.orderly.lonely_target = "A"
	_is(t, rest(chased, 5.0), "A", 15.0, "chased, only the old point a second")
	_is(t, rest(chased, 5.0), "B", 25.0, "the one it does not chase recovers")
	# Alone: being apart takes one a second, so nothing comes on the floor; in the returned lift it does.
	var one := s.copy()
	one.players = [s.players[0].copy()] as Array[Run.RunPlayer]
	one.nerve_readings = {"A": 50.0}
	_is(t, rest(one, 10.0), "A", 40.0, "alone it goes on falling")
	var car := one.copy()
	car.phase = &"boarding"
	car.players = [one.players[0].copy()] as Array[Run.RunPlayer]
	car.players[0].body = Run.car_body(car.car, 0.8, 0.0)
	car.players[0].aboard = true
	_is(t, rest(car, 5.0), "A", 75.0, "aboard the returned lift")
	# And a carton does what it always did there.
	var next := one.copy()
	next.t += DT
	Run._step_nerve(one, next, {"A": PropNerve.eyes("A", one.players[0].body)}, DT, [{"type": "drank", "t": next.t, "playerId": "A"}])
	_is(t, next, "A", 100.0 - DT, "a carton")

func test_the_playroom_its_counts_and_all_its_hides(t: T) -> void:
	var s := fixture(["A", "B"], 10.0, 30.0, true, Places.PLAYROOM)
	s.seek_off = false
	Run._sync_seek(s)
	if not t.check(s.seek != null and s.seek.players.size() == 2, "the Minder's floor"):
		return
	s.seek.minder.body = Move.Body.make(-60, -60, 0, 0)
	_is(t, rest(s, 15.0), "A", 25.0, "quiet: as everywhere")
	s.seek.counting = true
	_is(t, rest(s, 15.0), "A", 10.0, "nothing during anybody's count")
	s.seek.counting = false
	for kind: StringName in [&"player", &"stalk"]:
		s.seek.minder.goal_kind = kind
		s.seek.minder.goal_id = 0
		var r := rest(s, 15.0)
		_is(t, r, "A", 10.0, "%s: it goes for A" % kind)
		_is(t, r, "B", 25.0, "%s: not for B" % kind)
	s.seek.minder.goal_kind = &""
	s.seek.minder.victim = "B"
	var v := rest(s, 15.0)
	t.check(absf(Run.nerve_of(v, "A") - 25.0) < 1e-4 and absf(Run.nerve_of(v, "B") - 10.0) < 1e-4, "or runs B down")
	s.seek.minder.victim = ""
	for phase: StringName in [&"entering", &"inside", &"leaving"]:
		var h := s.copy()
		h.seek = s.seek.copy()
		var list: Array[Seek.SeekPlayer] = []
		for q: Seek.SeekPlayer in s.seek.players:
			var c := q.copy()
			if c.id == "A":
				c.phase = phase
			list.append(c)
		h.seek.players = list
		var r := rest(h, 15.0)
		_is(t, r, "A", 10.0, "%s a hide: nothing comes" % phase)
		# But the time clear was counted: out again it comes at once.
		r.seek = s.seek
		_is(t, rest(r, 1.0), "A", 11.5, "%s: out of it the five seconds are done" % phase)
		h.players = [s.players[0].copy(), s.players[1].copy()] as Array[Run.RunPlayer]
		h.players[1].body = Move.Body.make(21, 20, 0, 0)
		_is(t, rest(h, 5.0), "A", 10.0, "%s: nor by a teammate" % phase)
		# In danger the teammate outside has the old point a second, whoever is hidden has not; off, both had it.
		h.seek.counting = true
		var c := rest(h, 5.0)
		_is(t, c, "A", 10.0, "%s, a count, by a teammate: nothing" % phase)
		_is(t, c, "B", 15.0, "%s, a count: the teammate outside has the old point" % phase)
		h.nerve_recovery = false
		_is(t, rest(h, 5.0), "A", 15.0, "%s: off, as it was" % phase)

func test_the_other_floors_hides(t: T) -> void:
	var s := fixture(["A", "B"], 10.0, 2.0)
	s.hiding = Hiding.HidingState.new()
	var hp := Hiding.HidePlayer.new()
	hp.id = "A"
	hp.phase = &"inside"
	(s.hiding as Hiding.HidingState).players = [hp] as Array[Hiding.HidePlayer]
	var r := rest(s, 15.0)
	_is(t, r, "A", 10.0, "hidden: nothing comes")
	_is(t, r, "B", 55.0, "the teammate outside rests by them")

func test_the_arboretum_over_somebody(t: T) -> void:
	var s := fixture(["A", "B"], 10.0, 30.0, true, Places.ARBORETUM)
	s.seek_off = false
	Run._sync_garden(s)
	if not t.check(s.garden != null, "the Groundskeeper's floor"):
		return
	s.garden.keeper.body = Move.Body.make(-60, -60, 0, 0)
	_is(t, rest(s, 15.0), "A", 25.0, "he listens far off")
	s.garden.keeper.mode = &"coming"
	s.garden.keeper.target = Noises.Sound.make("A", 20.0, 20.0, 0, 10.0, &"walk")
	var r := rest(s, 15.0)
	_is(t, r, "A", 10.0, "on his way to A's noise")
	_is(t, r, "B", 25.0, "not to B's")
	s.garden.keeper.mode = &"lean"
	s.garden.keeper.target = null
	s.garden.keeper.lean_id = "B"
	r = rest(s, 15.0)
	_is(t, r, "A", 25.0, "over B: A is clear")
	_is(t, r, "B", 10.0, "and B is not")

func test_held_and_blinded(t: T) -> void:
	for fx: Dictionary in [{"A|move": {"kind": &"hold", "until": 1.0e9, "body": Move.Body.make(20, 20, 0, 0)}}, {"A|move": {"kind": &"stumble", "until": 1.0e9, "body": Move.Body.make(20, 20, 0, 0)}}, {"A|blind": {"kind": &"blind", "until": 1.0e9}}]:
		var s := fixture(["A", "B"], 10.0, 2.0)
		var d := DangerFx.DangerFloor.new()
		d.fx = fx
		s.dangers = d
		var r := rest(s, 5.0)
		var kind: StringName = fx.values()[0]["kind"]
		_is(t, r, "A", 15.0 if kind == &"blind" else 10.0, "%s: %s" % [kind, "only the old point a second" if kind == &"blind" else "not even the old point"])
		_is(t, r, "B", 25.0, "their teammate recovers")

# ---- 5. The Reactor.

static func reactor(on: bool) -> Run.RunState:
	var rules := PropStation.rules(7, true)
	var s := rules.prepare(Run.create_run("nerve-reactor", ["A"] as Array[String], rules.deck))
	s = s.copy()
	s.nerve_passive = true
	if on:
		s = Run.with_nerve_recovery(s)
	Run._sync_station(s)
	s.phase = &"away"
	s.players[0].aboard = false
	s.nerve_readings = {"A": 50.0}
	return s

func test_the_reactors_parked_body_takes_nothing(t: T) -> void:
	for on: bool in [false, true]:
		var s := reactor(on)
		if not t.check(s.station != null and s.orderly != null and s.plan.place == Places.REACTOR, "the Reactor, with the body nobody sees"):
			return
		# Beside the parked body, far from the four.
		var o := s.orderly.body
		s.players[0].body = Move.Body.make(o.x + 1.0, o.z, o.level, o.y)
		for b in (s.station as StationRules.StationFloor).bodies:
			b.body = Move.Body.make(o.x + 60.0, o.z, o.level, o.y)
		_is(t, rest(s, 10.0), "A", 57.5 if on else 30.0, "on %s: ten seconds beside it" % on)

func test_the_reactors_four_when_they_are_up(t: T) -> void:
	var s := reactor(true)
	if not t.check(s.station != null, "the Reactor"):
		return
	var st := s.station as StationRules.StationFloor
	s.players[0].body = Move.Body.make(20, 20, 0, 0)
	for b in st.bodies:
		b.body = Move.Body.make(25, 20, 0, 0)
	if not t.check(st.bodies.size() > 0, "its bodies"):
		return
	t.eq(st.bodies[0].phase, "still", "they lie there")
	_is(t, rest(s, 10.0), "A", 57.5, "lying 5 m off they are no danger")
	st.power = StationRules.Power.EMERGENCY
	_is(t, rest(s, 10.0), "A", 57.5, "a rest needs no light")
	_is(t, walk(s, "A", 10.0), "A", 50.0, "a walk does")
	st.bodies[0].phase = "zombie_crawl"
	_is(t, rest(s, 10.0), "A", 50.0, "one is up 5 m off: nothing comes, and nothing new is taken")
	for b in st.bodies:
		b.body = Move.Body.make(40, 20, 0, 0)
	_is(t, rest(s, 10.0), "A", 57.5, "up, 20 m off, after nobody")
	st.bodies[0].phase = "zombie_run"
	st.bodies[0].mode = "hunt"
	st.bodies[0].target = "A"
	_is(t, rest(s, 10.0), "A", 50.0, "up, 20 m off, after them")
	st.bodies[0].mode = "search"
	st.power = StationRules.Power.RESTORED
	_is(t, walk(s, "A", 10.0), "A", 52.5, "the power back: a walk counts again")

# ---- The time begins again.

func test_a_ride_a_new_floor_and_leaving_begin_the_time_again(t: T) -> void:
	var s := rest(fixture(["A", "B"], 100.0), 4.0)
	t.check(s.nerve_calm.size() == 2 and s.nerve_arrow.size() == 2, "both are counted")
	var ride := s.copy()
	ride.phase = &"riding"
	ride = tick(ride)
	t.check(ride.nerve_calm.is_empty() and ride.nerve_arrow.is_empty() and Run.nerve_of(ride, "A") == 100.0, "the ride refills and forgets")
	var other := s.copy()
	other.plan = Run.create_run("nerve-other", ["A"] as Array[String], [Places.CLINIC]).plan
	Run._step_nerve(s, other, {"A": PropNerve.eyes("A", s.players[0].body)}, DT)
	t.check(other.nerve_calm.is_empty(), "a new floor forgets")
	var gone := s.copy()
	gone.players = [s.players[1].copy()] as Array[Run.RunPlayer]
	gone = tick(gone)
	t.check(not gone.nerve_calm.has("A") and gone.nerve_calm.has("B"), "somebody who left is forgotten, and only they")
	var down := s.copy()
	down.players[0].status = &"down"
	down = tick(down)
	t.check(not down.nerve_calm.has("A"), "and somebody who is down")
	_is(t, rest(down, 10.0), "A", Run.nerve_of(down, "A"), "who gets nothing")

# ---- 6. The arrow.

func test_the_arrow_follows_the_bar(t: T) -> void:
	var s := fixture(["A"], 30.0)
	t.eq(arrow_of(tick(s), "A"), 0, "steady: none")
	var low := rest(dark(s, true), 1.0)
	t.eq(arrow_of(low, "A"), -1, "in the dark it falls")
	low = tick(dark(low, false))
	t.eq(arrow_of(low, "A"), 0, "and stops with it at once")
	low = rest(low, 6.0)
	t.eq(arrow_of(low, "A"), 1, "it comes back: up")
	var full := rest(low, 40.0)
	_is(t, full, "A", 60.0, "at the limit")
	t.eq(arrow_of(full, "A"), 0, "none")
	# The tick that meets the limit, and the one after.
	var near := low.copy()
	near.nerve_readings = {"A": 59.95}
	near = tick(near)
	t.eq([Run.nerve_of(near, "A"), arrow_of(near, "A")], [60.0, 1], "the last step up")
	t.eq(arrow_of(tick(near), "A"), 0, "no arrow left over after it")
	var empty := dark(s, true)
	empty.nerve_readings = {"A": 0.0}
	t.eq(arrow_of(tick(empty), "A"), 0, "nothing left to take: none")
	# A drink from a steady bar, below and up to full.
	for case: Array in [[30.0, 80.0, 1], [70.0, 100.0, 0]]:
		var d := s.copy()
		d.nerve_readings = {"A": case[0]}
		d = tick(d, {}, {}, [{"type": "drank", "t": 0.0, "playerId": "A"}] as Array[Dictionary])
		t.eq([Run.nerve_of(d, "A"), arrow_of(d, "A")], [case[1], 1], "a drink: up")
		d = tick(d)
		t.eq(arrow_of(d, "A"), case[2], "the tick after: %s" % ("still seen" if case[2] == 1 else "full, none"))
		t.eq(arrow_of(rest(d, 0.6), "A"), 0, "and soon gone")

func test_a_running_change_wins_over_a_blow(t: T) -> void:
	# A fright and a drink, each while the bar runs the other way: the blow on its own tick, then only what the bar does.
	var two := rest(fixture(["A", "B"], 50.0, 2.0), 1.0)
	var hit := tick(two)
	var had := hit.nerve_readings.duplicate()
	had["A"] = float(had["A"]) - 20.0
	Run.nerve_struck(hit, "A", -20.0)
	hit.nerve_readings = had
	t.eq(arrow_of(hit, "A"), -1, "the fright: down")
	for k in 12:
		var next := tick(hit)
		t.check(Run.nerve_of(next, "A") > Run.nerve_of(hit, "A") and arrow_of(next, "A") == 1, "tick %d after it: the bar rises by the teammate, and so does the arrow (%d)" % [k + 1, arrow_of(next, "A")])
		hit = next
	var gone := dark(rest(fixture(["A"], 40.0), 1.0), true)
	gone = tick(gone, {}, {}, [{"type": "drank", "t": 0.0, "playerId": "A"}] as Array[Dictionary])
	t.eq(arrow_of(gone, "A"), 1, "the drink in the dark: up")
	for k in 12:
		gone = tick(gone)
		t.eq(arrow_of(gone, "A"), -1, "tick %d after it: the dark takes, down" % (k + 1))
	# Where nothing else moves the bar the fright goes on showing for its half second.
	var lone := tick(fixture(["A"], 50.0))
	Run.nerve_struck(lone, "A", -20.0)
	t.eq([arrow_of(rest(lone, 0.4), "A"), arrow_of(rest(lone, 0.6), "A")], [-1, 0], "alone and steady: half a second")

# ---- 7. Off, and the rooms.

func test_off_nothing_is_read_written_or_sent(t: T) -> void:
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m.name == "_init":
			for a: Dictionary in m.args:
				names.append(str(a.name))
	t.eq(names[-4], "nerve_recovery_", "before RB1, the last parameter but DESK6's solo_desk_")
	t.eq(names[-5], "rigger_near_", "after AV7C's")
	t.check(not HostRules.new(true, 1).nerve_recovery, "HostRules: off unless asked")
	var args: Array = [true, 1]
	for n: String in names.slice(2):
		args.append([] if n in ["deck_", "dangers_"] else n in ["nerve_passive_", "nerve_recovery_"])
	var rules: HostRules = HostRules.new.callv(args)
	t.check(rules.nerve_recovery and rules.prepare(Run.create_run("nerve-on", ["A"] as Array[String])).nerve_recovery, "on with the bar")
	args[names.find("nerve_passive_")] = false
	rules = HostRules.new.callv(args)
	t.check(not rules.nerve_recovery and not rules.prepare(Run.create_run("nerve-on", ["A"] as Array[String])).nerve_recovery, "never without it")
	t.check(HostRules.nerve_recovery_by_arg(), "the game's rooms ask for it unless started with nerve_recovery=0")
	HostRules.test_off = ["nerve_recovery"] as Array[String]
	t.check(not HostRules.nerve_recovery_by_arg(), "and then do not")
	HostRules.test_off = [] as Array[String]
	for path: String in ["res://net/local_room.gd", "res://server/room.gd"]:
		t.check(FileAccess.get_file_as_string(path).contains("HostRules.nerve_recovery_by_arg()"), "%s asks for it" % path)
	# Off: the fields it added are never read, so nonsense in them changes nothing; and the bar is as it was.
	var a := fixture(["A", "B"], 40.0, 2.0, false)
	var b := a.copy()
	b.nerve_calm = {"A": [1.0e6, 1.0e6]}
	b.nerve_arrow = {"A": [1, 1.0e6]}
	var plain := real(a, 20.0)
	var odd := real(b, 20.0)
	t.eq(odd.nerve_readings, plain.nerve_readings, "the same readings")
	_is(t, plain, "A", 60.0, "one a second by a teammate, as before")
	_is(t, real(fixture(["A"], 40.0, 2.0, false), 20.0), "A", 40.0, "and nothing alone")
	t.eq(odd.nerve_calm, b.nerve_calm, "and nobody writes them")
	t.eq(Run.nerve_view(plain, "A"), Nerve.view(Run.nerve_of(plain, "A")), "the screen is told what it always was")

func test_the_rooms_have_it(t: T) -> void:
	for off: bool in [false, true]:
		var without: Array[String] = []
		if off:
			without.append("nerve_recovery")
		HostRules.test_off = without
		var made := PropCarton._room_with("nerve-room", {})
		HostRules.test_off = [] as Array[String]
		var s: Run.RunState = made[1]
		t.check(s.nerve_passive and s.nerve_recovery == not off, "a room started %s" % ("with nerve_recovery=0" if off else "as usual"))

# ---- The live settings (tests/prop_settings.gd test_nerve_numbers).

static func numbers_proof(t: T) -> void:
	for row_id: StringName in [&"nerve.clear", &"nerve.rest", &"nerve.walk", &"nerve.cap", &"nerve.crew", &"nerve.board"]:
		var row := Settings.row(row_id)
		for v: float in [row.lo, row.today, row.hi]:
			var pair := row_id == &"nerve.crew"
			var ids: Array[String] = ["A"]
			if pair:
				ids.append("B")
			var s := fixture(ids, 10.0, 2.0)
			var tuning := {row_id: v}
			if row_id == &"nerve.cap":
				tuning[&"nerve.rest"] = 10.0
			s = Run.with_tuning(s, tuning)
			var got := 0.0
			var want := 0.0
			match row_id:
				&"nerve.clear":
					got = Run.nerve_of(rest(s, v + 2.0), "A")
					want = 10.0 + 1.5 * (2.0 if v > 0.0 else 1.75) + (0.5 * 0.0)
					if v == 0.0:
						# The first quarter second is not a rest yet.
						want += 0.5 * 0.25
				&"nerve.rest":
					got = Run.nerve_of(rest(s, 9.0), "A")
					want = 10.0 + 4.0 * v
				&"nerve.walk":
					got = Run.nerve_of(walk(s, "A", 9.0), "A")
					want = 10.0 + 4.0 * v
				&"nerve.cap":
					got = Run.nerve_of(rest(s, 30.0), "A")
					want = maxf(10.0, v)
				&"nerve.crew":
					got = Run.nerve_of(rest(s, 3.0), "A")
					want = 10.0 + 3.0 * v
				&"nerve.board":
					s.phase = &"boarding"
					s.players[0].aboard = true
					got = Run.nerve_of(rest(s, 3.0), "A")
					want = 10.0 + 3.0 * v
			t.check(absf(got - want) < 1e-4, "%s = %s: %.4f, want %.4f" % [row_id, str(v), got, want])
			var told := Run.nerve_view(s, "A")
			t.check(told.slice(8).has(v), "%s = %s is what the screen is told (%s)" % [row_id, str(v), str(told)])

# ---- 8. The wire.

func test_two_screens_two_readings_two_arrows_over_a_bad_line(t: T) -> void:
	const Harness = preload("res://tests/net_harness.gd")
	var cfg := Harness.zero()
	cfg.delay_min = 0.2
	cfg.delay_max = 0.2
	cfg.loss = 0.03
	var h := Harness.new("nerve-lossy", 1, cfg)
	# Nobody walks and nobody calls the lift.
	h.on_frame = func(m: Harness.Machine, _r: Dictionary) -> void:
		m.bot = null
		m.frames = 0
	h.run(3.0)
	var st := h.host.state.copy()
	st.nerve_passive = true
	st = Run.with_nerve_recovery(st)
	st.seek_off = true
	st.nerve_readings = {"p0": 80.0, "p1": 10.0}
	h.host.state = st
	var near: bool = Run._nerve_near(st.players[0].body, st.players[1].body)
	if not t.check(near, "they stand by each other"):
		return
	var seen := {"p0": [], "p1": []}
	var wrong := [0]
	h.on_tick = func(_h: Variant) -> void:
		for m in h.machines:
			var n: Variant = m.client.latest.get("nerve") if m.client.latest is Dictionary else null
			if n is Array and (n as Array).size() == 14:
				var list: Array = seen[m.id]
				if list.is_empty() or list[-1][0] != n[0] or list[-1][1] != n[7]:
					list.append([n[0], n[7]])
	h.run(7.0)
	var a: Array = h.machines[0].client.latest["nerve"]
	var b: Array = h.machines[1].client.latest["nerve"]
	t.check(a.size() == 14 and b.size() == 14, "both are told the arrow and the rates")
	t.check(float(a[0]) > 90.0 and float(b[0]) > 19.0 and float(b[0]) < 24.0, "two readings: %.2f and %.2f" % [a[0], b[0]])
	t.check(a[7] == 1.0 and b[7] == 1.0 and a[6] == 0.0 and b[6] == 1.0, "both rise, one is shaken (%s, %s)" % [str(a), str(b)])
	h.run(12.0)
	a = h.machines[0].client.latest["nerve"]
	b = h.machines[1].client.latest["nerve"]
	t.check(a[0] == 100.0 and a[7] == 0.0, "full: no arrow on that screen")
	t.check(b[7] == 1.0 and b[6] == 0.0 and float(b[0]) > 25.0, "the other goes on (%s)" % str(b))
	# Whatever was lost on the way, a screen never shows an arrow against its own bar.
	for id: String in seen:
		var list: Array = seen[id]
		t.check(list.size() > 10, "%s was told often (%d)" % [id, list.size()])
		for k in range(1, list.size()):
			if float(list[k][0]) < float(list[k - 1][0]) or (float(list[k][0]) > float(list[k - 1][0]) and list[k][1] != 1.0):
				wrong[0] += 1
	t.eq(wrong[0], 0, "no arrow against the bar")
	# The lights go: both fall, on both screens.
	h.host.state = dark(h.host.state, true)
	h.run(14.0)
	a = h.machines[0].client.latest["nerve"]
	b = h.machines[1].client.latest["nerve"]
	t.check(a[7] == -1.0 and b[7] == -1.0 and float(a[0]) < 100.0, "in the dark both arrows fall (%s, %s)" % [str(a), str(b)])

func test_alone_in_the_games_own_room(t: T) -> void:
	const LocalRoom = preload("res://net/local_room.gd")
	const PlayLink = preload("res://client/play_link.gd")
	var room := LocalRoom.new()
	room.open_local("nerve-alone", "ANA", false)
	room.start_run()
	var link := PlayLink.new(room, true)
	var now := [0.0]
	var frame := func() -> void:
		now[0] += DT
		link.step(now[0], {"dt": DT, "f": 0.0, "r": 0.0, "sprint": false, "creep": false, "yaw": 0.0, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0})
	for _k in 600:
		frame.call()
		if room.host.state.phase == &"unloading":
			break
	if not t.check(room.host.state.phase == &"unloading" and room.host.state.nerve_recovery, "the doors are open, with it on"):
		room.leave()
		return
	var st := room.host.state.copy()
	st.seek_off = true
	room.host.state = st
	t.check(room.test_nerve(10.0), "set to 10")
	var t0 := room.host.state.t
	var calm_at := -1.0
	var first_up := -1.0
	var arrows := {}
	for _k in 500:
		frame.call()
		var n: Variant = link.client().latest.get("nerve")
		if not (n is Array and (n as Array).size() == 14):
			continue
		if room.host.state.t - t0 < 0.6:
			continue   # (the set value's own arrow.)
		arrows[int(n[7])] = true
		if first_up < 0.0 and int(n[7]) == 1:
			first_up = room.host.state.t - t0
		if calm_at < 0.0 and n[6] == 0.0:
			calm_at = room.host.state.t - t0
	t.check(first_up > 4.9 and first_up < 5.4, "the arrow rises after five seconds (%.2f)" % first_up)
	t.check(calm_at > 14.8 and calm_at < 15.4, "no longer shaken after fifteen (%.2f)" % calm_at)
	t.check(not arrows.has(-1), "and it never falls")
	t.note("alone in the game's own room: up at %.2f s, calm at %.2f s" % [first_up, calm_at])
	room.leave()

# --- SN1, a run of one player on the Annex (the run flag solo_calm; sim/run.gd alone_is_free) -----------------------------------------

## An Annex floor out of the lift, the Temp far off; `went` went down this morning.
static func annex(ids: Array[String], went: int, calm := true) -> Run.RunState:
	var s := PropLonely.floor_run("nerve-annex", ["A", "B"], false, false)
	s.nerve_passive = true
	s = Run.with_nerve_recovery(s)
	if calm:
		s = Run.with_solo_calm(s)
	s.day_state = Day.DayState.new()
	s.day_state.crew_size = went
	var at := Move.Body.make(s.car.door_x - s.car.in_x * 4, s.car.door_z - s.car.in_z * 4, 0, 0)
	s = PropLonely.stand(s, {"A": at, "B": Move.Body.make(at.x + 0.6, at.z, 0, 0)})
	s.orderly = s.orderly.copy()
	s.orderly.body = Move.Body.make(at.x + 30, at.z, 0, 0)
	if ids.size() == 1:
		s.players = [s.players[0].copy()] as Array[Run.RunPlayer]
	s.nerve_readings = {"A": 50.0, "B": 50.0}
	return s

## Alone on the Annex being alone takes nothing, and five clear seconds bring some back as on every floor; the dark, the Temp
## close by and its chase cost what they did. Break: `not alone_is_free(s)` out of sim/run.gd _step_nerve.
func test_a_single_player_loses_nothing_by_being_alone(t: T) -> void:
	var one := annex(["A"], 1)
	_is(t, rest(one, 5.0), "A", 50.0, "five seconds: nothing lost")
	_is(t, rest(one, 9.0), "A", 56.0, "then a rest gives 1.5 a second")
	_is(t, rest(one, 20.0), "A", 60.0, "up to 60")
	_is(t, rest(dark(one, true), 2.0), "A", 44.0, "the dark takes three, without the one")
	var close := one.copy()
	close.orderly = one.orderly.copy()
	var me := one.players[0].body
	close.orderly.body = Move.Body.make(me.x + 4.0, me.z, 0, 0)
	_is(t, rest(close, 2.0), "A", 46.0, "the Temp close by takes two, without the one")
	var chased := one.copy()
	chased.orderly = one.orderly.copy()
	chased.orderly.lonely_phase = &"chase"
	chased.orderly.lonely_target = "A"
	_is(t, rest(chased, 9.0), "A", 50.0, "no rest in a chase")
	t.eq(float(Run.nerve_view(one, "A")[3]), 0.0, "and the screen is told so")

## Whoever is left of a crew pays as before, and so does everybody without the flag. Break: `s.day_state.crew_size <= 1` or
## `quota_crew(s.players) == 1` out of crew_of_one.
func test_whoever_is_left_of_a_crew_pays_as_before(t: T) -> void:
	_is(t, rest(annex(["A"], 2), 10.0), "A", 40.0, "the others have left the game since the morning")
	for how: StringName in [&"down", &"caught", &"leftBehind"]:
		var two := annex(["A", "B"], 2)
		two.players = two.players.duplicate()
		two.players[1] = two.players[1].copy()
		two.players[1].status = how
		two.players[1].body = Move.Body.make(two.players[0].body.x + 26.0, two.players[0].body.z, 0, 0)
		_is(t, rest(two, 10.0), "A", 40.0, "the other is %s" % how)
		t.eq(float(Run.nerve_view(two, "A")[3]), Nerve.APART, "and the screen says so")
	_is(t, rest(annex(["A"], 1, false), 10.0), "A", 40.0, "off: as it was")

## Tab says nothing about being apart where it costs nothing, and how a rest helps; a crew's sheet is as it was.
func test_the_sheet_of_a_single_player(t: T) -> void:
	var hud := Hud.new()
	hud.nerve = Run.nerve_view(annex(["A"], 1), "A")
	t.check(not hud.nerve_apart_costs(), "nothing to pay")
	t.check(not "\n".join(hud.nerve_lines()).contains("APART"), "not a word of it")
	hud.nerve = Run.nerve_view(annex(["A", "B"], 2), "A")
	t.check(hud.nerve_apart_costs() and "\n".join(hud.nerve_lines()).contains("APART -1/S"), "a crew's says it")
	hud.free()

## Only the two Annexes: on every other floor somebody alone is stepped and told exactly what they are without the flag, also under
## a resident who would go for the lonely there. Break: `s.plan.place in [...]` out of alone_is_free.
func test_no_other_floor_changes_for_a_single_player(t: T) -> void:
	for place: StringName in [Places.ANNEX, Places.ANNEX2]:
		var here := annex(["A"], 1)
		var was := here.plan.place
		here.plan.place = place
		t.check(Run.alone_is_free(here), "%s: free" % place)
		here.plan.place = was
	for place: StringName in [Places.CLINIC, Places.PLAYROOM, Places.ARBORETUM, Places.CYCLES, Places.REACTOR]:
		var got: Array = []
		for calm: bool in [false, true]:
			var s := annex(["A"], 1, calm)
			var was := s.plan.place
			s.plan.place = place
			t.check(not Run.alone_is_free(s), "%s: not free" % place)
			got.append([Run.nerve_view(s, "A"), Run.nerve_view(rest(s, 6.0), "A")])
			s.plan.place = was
		t.eq(got[0], got[1], "%s: the same reading and the same sheet with the flag and without" % place)
		t.eq(float(got[1][0][3]), Nerve.APART, "%s: the sheet names the cost" % place)

func test_the_solo_calm_flag(t: T) -> void:
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m.name == "_init":
			for a: Dictionary in m.args:
				names.append(str(a.name))
	t.eq([names[-2], names[-3]], ["solo_calm_", "solo_desk_"], "before RB1, the last parameter, after DESK6's")
	t.check(not HostRules.new(true, 1).solo_calm and not Run.create_run("sc-off", ["a"] as Array[String]).solo_calm, "off unless asked")
	var args: Array = [true, 1]
	for n: String in names.slice(2):
		args.append([] if n in ["deck_", "dangers_"] else n in ["nerve_passive_", "solo_calm_"])
	var rules: HostRules = HostRules.new.callv(args)
	var on := rules.prepare(Run.create_run("sc-on", ["a"] as Array[String]))
	t.check(rules.solo_calm and on.solo_calm and on.copy().solo_calm, "on with the bar, and a copied run keeps it")
	args[names.find("nerve_passive_")] = false
	rules = HostRules.new.callv(args)
	t.check(not rules.solo_calm and not rules.prepare(Run.create_run("sc-on", ["a"] as Array[String])).solo_calm, "never without it")

## The rooms themselves, started: the server's, and the one for playing alone with the full deck and with a single floor.
func test_the_rooms_have_solo_calm(t: T) -> void:
	const LocalRoom = preload("res://net/local_room.gd")
	const Session = preload("res://net/session.gd")
	var saved: Array[StringName] = Session.deck
	for off: bool in [false, true]:
		var without: Array[String] = []
		if off:
			without.append("solo_calm")
		HostRules.test_off = without
		var how := "with solo_calm=0" if off else "as usual"
		var made := PropCarton._room_with("calm-room", {})
		t.eq([(made[0] as HostRules).solo_calm, (made[1] as Run.RunState).solo_calm], [not off, not off], "a server room started %s" % how)
		for full: bool in [true, false]:
			Session.deck = Places.FULL if full else ([Places.CLINIC] as Array[StringName])
			var room := LocalRoom.new()
			room.open_local("calm-alone", "ANA", false)
			room.start_run()
			t.eq(room.host.state.solo_calm, full and not off, "alone, %s, %s" % ["the full deck" if full else "one floor's deck", how])
			room.leave()
		HostRules.test_off = [] as Array[String]
	Session.deck = saved
