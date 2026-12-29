# EV1: whole evenings, floor after floor from the first, to see what the required jobs do to them. Not a test file: the bench behind
# tools/evening.gd. A run is made by the game's own room (server/room.gd _start) and stepped by the game's own host (net/host.gd): the
# lift, the days, the Ward, the Reactor, the prison and every switch of the home server are the real ones. No screen and no wire: each
# player's input is handed to the host as if it had just come (class Quick), which is what makes hundreds of floors possible.
#
# THE BOTS. Who earns the floor's pay plays tests/floor_pay.gd's ways, see WAY (sim/ward/bots.gd on the Ward, sim/bot.gd's crews in the
# Reactor); the job is worked by tests/bed_worker.gd and its kin; everything else (the lift, the bunk, running away, picking a friend up)
# is tests/whole_runs.gd's Bot. They earn the pay first and do the job after it, all together: nobody splits up, so the job's time is
# all added. Nobody buys, gambles, opens drawers or works a puzzle.
#   careful  knows the floor and its rule: goes straight to each thing. In the Arboretum one does the ring test and the others wait by
#            the lift; whoever the Groundskeeper stands by stays still or creeps off. On the Ward they earn from the homes' hides
#            (floor_pay.gd `hide`), get out only when the Rigger is not about, and creep from there and to a friend in the web.
#   new      never saw the floor, and is not quiet. The same way of earning, but:
#            - the first 20 to 60 s of every floor they only look about, and every 35 to 55 s each of them has a lapse of 6 to 10 s:
#              walks off somewhere, runs somewhere, or stands and looks round, and in a third of them shouts;
#            - they run from a resident only at 1.6 m, look at the Orderly less, sprint for the lift (whole_runs.gd `careless`), but do
#              pick each other up;
#            - after the pay they go to the lift, call it, and are refused; only then they look for the job;
#            - the missing piece and the ring test are done by the bots who have to find them by eye and ear (tests/piece_worker.gd
#              `searches`, tests/trunk_worker.gd); on the other floors they walk about for 15 to 45 s before every new place the job
#              sends them to (what tests of single jobs measured for finding the next place);
#            - alone on the Annex they do lead the Temp round, as the careful do, but only from 2.5 m on: the job cannot be done otherwise;
#            - on the Ward they try the first 150 s in the open, then from the hides, and get out while he still lingers; the first
#              60 s they walk to a friend in the web. In the Reactor they are the "careless" crew of sim/bot.gd, the careful its
#              "sensible" one, until three minutes in the dark with the fuse known: then they go straight for the cabinet.
# Two things the bots are given: a bot that floor_pay.gd put up against a hide's furniture is set beside it once (_ward), and nobody
# is lost: they know the floor's ways. So real strangers are slower than `new`.
# A run ends after `floors` floors, after `minutes` on floors, at the third miss, or when one floor takes 25 minutes (stuck).
extends RefCounted

const Hearing = preload("res://sim/hearing.gd")
const Whole = preload("res://tests/whole_runs.gd")
const FP = preload("res://tests/floor_pay.gd")
const CB = preload("res://tests/contract_bench.gd")
const WB = preload("res://sim/ward/bots.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Piece = preload("res://tests/piece_worker.gd")
const Trunk = preload("res://tests/trunk_worker.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Room = preload("res://server/room.gd")
const WsServer = preload("res://net/ws_server.gd")
const Transport = preload("res://net/transport.gd")
const Client = preload("res://net/client.gd")
const RoomClient = preload("res://net/room_client.gd")
const PlayLink = preload("res://client/play_link.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Entity = preload("res://sim/entity.gd")
const Hides = preload("res://sim/hides.gd")
const Stamina = preload("res://sim/stamina.gd")
const Instr = preload("res://sim/instrument.gd")
const Assignment = preload("res://sim/assignment.gd")
const CallLine = preload("res://sim/dangers/wrong_address.gd")
const Deal = preload("res://sim/deal.gd")
const Contract = preload("res://sim/contract.gd")
const Ward = preload("res://sim/ward/state.gd")
const Bot0 = preload("res://sim/bot.gd")
const Rng = preload("res://sim/rng.gd")

const DT := 0.05
## tests/floor_pay.gd's way on each floor, where it is not the careful one. In the Playroom sitting back and in the Arboretum 5 m from
## the noise hardly ever earn the floor's pay with the instrument alone (1 play of 8 and 0 of 8 in 15 minutes), so everybody
## who gets on learns to lean and to stand at 3 m.
const WAY := {"playroom": "bold", "arboretum": "bold"}   # (The Ward: "hide", see _pay_ward.)
## A floor that takes longer than this ends the run as stuck.
const STUCK_FLOOR := 1500.0

## The game's host, telling nobody.
class Quick extends Host:
	func _send_snapshots(_ht: float) -> void:
		pass

	func _record() -> void:
		pass

## What a bot of tests/whole_runs.gd reads of its screen.
class Link extends PlayLink:
	func _init() -> void:
		super(RoomClient.new(), true)
		rc.client = Client.new(Transport.Transport.new(), "h", "x", 0.0)

class Player extends Whole.Bot:
	var worker: Worker = null
	var look_until := -1.0
	var look_goal := ""
	var refused := ""
	## Where the last new place of the job was looked for.
	var scout: Bot0.Bot = null

	func _init(game: Whole.Game, l: PlayLink, id_: String, k_: int) -> void:
		super(game, l, id_, k_)
		every = 1
		dt = DT
		careless = (game as Evening).fresh

	func _watch_stuck(_s: Run.RunState, _status: StringName) -> void:
		pass

	func _fiddle(_s: Run.RunState, _gap: float, _inp: Dictionary) -> void:
		pass

	func _plan_errands(_s: Run.RunState) -> void:
		_errands = []

	func _record(_s: Run.RunState, _res: Entity.OrderlyState, _gap: float, _inp: Dictionary) -> void:
		pass

	## The wait for the car where the resident is held by a look (the Clinic): sim/bot.gd's own waiting players. The
	## careful ones run from it in the dark and come back ("flee"), the new ones stand before the door ("stay").
	var waiter: Bot0.WaitBot = null
	var wait_key := ""

	func _floor_play(s: Run.RunState, me: Run.RunPlayer, inp: Dictionary, res: Entity.OrderlyState, gap: float) -> void:
		if s.phase == &"boarding" and s.seek == null:
			var row: Variant = PlayLink.seek_row_of(link.client().latest, id)
			if row != null and str(row["phase"]) != "out":
				# The car is here: out of the hide first.
				if str(row["phase"]) == "inside" and g.now >= _press_at:
					_press_at = g.now + 1.2
					inp["hide"] = true
				return
		var solo_annex: bool = s.plan.place == &"annex" and g.n == 1
		if solo_annex and s.phase == &"boarding" and res != null and (gap > 3.0 or _far_to(s.car, body) + 1.0 < _far_to(s.car, res.body) or Run.in_car(s.car, body)):
			# The doors are open: in at a run, unless the Temp stands between.
			gait = &"sprint"
			_board(s, s.car, inp)
			return
		if (s.phase == &"away" or s.phase == &"coming" and s.plan.place == &"annex" or s.phase == &"boarding" and solo_annex and not near(s.car.door_x, s.car.door_z, 3.0)) and Run.quota_reached(s) and s.seek == null and res != null and _flee(s, res, gap, inp):
			return   # (whole_runs.gd runs from nothing after 200 s on a floor.)
		if not s.phase in [&"coming", &"boarding"] or res == null or s.plan.place != &"clinic":
			super(s, me, inp, res, gap)
			return
		var dark: bool = s.blink != null and s.blink.ends_at != null
		if not dark and _heal(s, inp):
			return
		if wait_key != _floor:
			wait_key = _floor
			waiter = Bot0.create_wait_bot(s, id, k, &"stay" if careless else &"flee")
			# From where they stand to the landing first.
			waiter.mode = &"return"
		waiter.body = body
		Bot0.step_wait_bot(s, waiter, dt)
		want = Vector2(waiter.body.x - body.x, waiter.body.z - body.z)
		gait = waiter.gait
		yaw = waiter.yaw
		pitch = waiter.pitch
		if not careless and s.phase == &"boarding" and Run.in_car(s.car, body) and g.now - g._phase_at < 40.0:
			for q in s.players:
				if q.status == &"ok" and not Run.in_car(s.car, q.body):
					inp["hold"] = true

	## The Orderly stands while somebody looks at it, so nobody who knows that runs from it: past it and on, the eyes on it. Only who
	## has their hands on something of the job backs off, and then not again for 20 s. The new ones run as whole_runs.gd has it, but
	## not twice within 8 s: they would go back and forth before it for ever.
	var backed := -INF
	var _past := false
	var _led := -INF
	var _round_until := -INF
	var hid_at := Vector2.INF
	var _way_still := 0.0
	var _was_at := Vector2.INF

	## Somewhere further from it than here without passing it (bot.gd flee_goal finds nothing with it this close), or null.
	func _beyond(plan: Floor.FloorPlan, from: Move.Body) -> Floor.Pos:
		var mine := Floor.distances_from(plan, Move.cell_of(plan, body))
		var its := Floor.distances_from(plan, Move.cell_of(plan, from))
		var best := -1
		for i in mine.size():
			if mine[i] >= 2 and mine[i] <= 10 and its[i] > mine[i] and (best < 0 or its[i] - 0.25 * mine[i] > its[best] - 0.25 * mine[best]):
				best = i
		return Bot0.flee_goal(plan, body, from, true) if best < 0 else Floor.pos_from_index(plan, best)

	static func _far_to(car: Variant, at: Variant) -> float:
		return Vector2(car.door_x - at.x, car.door_z - at.z).length()

	func _flee(s: Run.RunState, res: Entity.OrderlyState, gap: float, inp: Dictionary) -> bool:
		if s.plan.place == &"clinic":
			if s.t < backed and s.t >= _panic_until:
				return false
			if not careless and s.t >= _panic_until and not (gap < 3.0 and worker != null and worker.use):
				return false
			var was := _panic_until
			var on := super(s, res, gap, inp)
			if _panic_until > was:
				backed = _panic_until + (8.0 if careless else 20.0)
			return on
		if (careless or s.phase in [&"coming", &"boarding"]) and not (s.plan.place == &"annex" and (g.n == 1 or not careless)):
			return super(s, res, gap, inp)
		if s.plan.place == &"annex":
			# The Temp goes only for whoever is alone: to the nearest friend, or, alone on the floor, off at a walk (it is slower).
			var hunted: bool = res.mode == &"windUp" or res.lonely_phase == &"chase" and res.lonely_target != null and str(res.lonely_target) == id
			if not hunted and s.t >= _panic_until:
				return false
			var friend: Run.RunPlayer = null
			for q in s.players:
				if q.id != id and q.status == &"ok" and q.body.level == body.level and (friend == null or _far(q.body) < _far(friend.body)):
					friend = q
			if friend != null:
				reach(s, friend.body.x, friend.body.z, friend.body.level, 1.0)
				return true
			# At a run until there is room to work in again: the second desk of the two signatures wants 13.5 s on the spot, so for that
			# the Temp (2.6 m/s, always coming) is led round until its way to them is long enough; 60 s at most.
			var way := float(Floor.distances_from(s.plan, Move.cell_of(s.plan, res.body))[Floor.pos_index(s.plan, Move.cell_of(s.plan, body))]) * s.plan.cell_size
			var job := Assignment.of_floor(s.dangers) if s.assignments else {}
			var room := 38.0 if job.get("job") == &"signatures" and int(job["part"]) == 1 and s.phase == &"away" else 11.0
			if hunted and not _past and gap < (2.5 if careless else 4.0):
				_past = true
				_led = s.t
			if _past and (way >= room or s.t - _led > 60.0 and gap > 6.0):
				_past = false
				_panic_until = -INF
			if _past and s.t >= _panic_until - 2.0:
				_panic_until = s.t + 4.0
				_panic_goal = Bot0.flee_goal(s.plan, body, res.body, false)
				if _panic_goal == null:
					_panic_goal = Bot0.flee_goal(s.plan, body, res.body, true)
			if s.t < _panic_until and _panic_goal != null:
				gait = &"sprint"
				return go(s, _panic_goal)
			return false
		if s.plan.place == &"arboretum":
			# It goes by its ears: still while it leans close by, off the place it comes to at a creep, never at a run. Whoever does the
			# ring test has their own way with it (tests/trunk_worker.gd).
			var keeper: Variant = s.garden.keeper if s.garden != null else null
			if keeper == null or worker is Trunk and Run.job_missing(s) and _lead(s) == id:
				return false
			if gap < 5.0 and keeper.mode in [&"lean", &"beat", &"tilt"]:
				want = Vector2.ZERO
				return true
			if keeper.mode == &"coming" and keeper.target != null and s.t >= _panic_until:
				var to := Move.Body.make(keeper.target.x, keeper.target.z, body.level, body.y)
				if _far(to) < 5.0:
					_panic_until = s.t + 5.0
					_panic_goal = _beyond(s.plan, to)
			elif gap < 5.0 and s.t >= _panic_until:
				_panic_until = s.t + 5.0   # He stands: off from him before anything else, never past him.
				_panic_goal = _beyond(s.plan, res.body)
			if s.t < _panic_until:
				if _panic_goal == null or not go(s, _panic_goal):
					want = Vector2.ZERO
				gait = &"creep"
				return true
			if gap < 12.0:
				gait = &"creep"
			return false
		return super(s, res, gap, inp)

	func _far(b: Move.Body) -> float:
		return Vector2(b.x - body.x, b.z - body.z).length()

	func _watch(s: Run.RunState, res: Entity.OrderlyState, gap: float) -> void:
		if careless or s.plan.place != &"clinic":
			super(s, res, gap)
		elif gap < 20.0:
			aim(res.body.x, res.body.z, res.body.y + 1.6)

	## (whole_runs.gd looks only within 9 m.)
	func _rooms(s: Run.RunState, me: Run.RunPlayer, inp: Dictionary) -> void:
		super(s, me, inp)
		var res := threat(s)
		if not careless and s.plan.place == &"clinic" and res != null and res.body != null and res.body.level == body.level and not inp.has("invOp") and inp.get("use", false) != true:
			_watch(s, res, Vector2(res.body.x - body.x, res.body.z - body.z).length())

	## Everybody picks a friend up, the new ones too.
	func _heal(s: Run.RunState, inp: Dictionary) -> bool:
		var was := careless
		careless = false
		var on := super(s, inp)
		careless = was
		return on

	func _ride(s: Run.RunState, _inp: Dictionary) -> void:
		var ev := g as Evening
		if g.place() != &"prison" and s.car != null and g.ward() == null and Run.in_car(s.car, body):
			var to := Run.car_body(s.car, 0.8 + 0.6 * float(k / 2 % 4) / 2.0, -0.5 + float(k % 2))
			if not near(to.x, to.z, 0.1):
				straight(to.x, to.z)
		# No card and no contract is taken: the evenings with and without jobs are to differ in the jobs alone.
		var a: Array = [0, 0, "", 0, 0, 0, 0, 0, ""]
		if s.deal != null and (s.deal as Deal.DealState).offer != null:
			a[0] = (s.deal as Deal.DealState).offer.seq
			a[1] = Deal.PASS
		if s.terminal != null and (s.terminal as Contract.TerminalState).offer != null:
			a[5] = (s.terminal as Contract.TerminalState).offer.seq
			a[6] = Contract.PASS
			a[8] = id
		if a[0] != 0 or a[5] != 0:
			_inp["deal"] = a
		if ev.reel_at >= 0.0:
			_inp["skipReelAt"] = ev.reel_at

	func _at_home(s: Run.RunState, inp: Dictionary) -> void:
		var waking: bool = s.shop_state != null and s.shop_state.wake_until >= 0.0
		_home_key = "%d" % s.day_index + ("w" if waking else "")
		if waking:
			_home.clear()
		elif _home.is_empty() or str(_home[0].kind) != "bed":
			_home.assign([{"kind": "bed"}])
		super(s, inp)

	## Whoever is new walks about before each new place of the job. True while at it.
	func _looks(s: Run.RunState, goal: String) -> bool:
		if not careless:
			return false
		if goal != look_goal:
			look_goal = goal
			look_until = s.t + rng.randf_range(15.0, 45.0)
			scout = null
		if s.t >= look_until:
			return false
		var ev := g as Evening
		if ev.ward() != null:
			return true
		if scout == null:
			scout = Bot0.create_bot(s.plan, id, "%s/%s/%s" % [g.seed, goal, id], -1.0, false, Move.cell_of(s.plan, body))
		scout.body = body
		Bot0.step_bot(s.plan, scout, dt, null, Stamina.WALK_SPEED, CB._solids)
		want = Vector2(scout.body.x - body.x, scout.body.z - body.z)
		yaw = scout.yaw
		pitch = scout.pitch
		return true

	func _lead(s: Run.RunState) -> String:
		for p in s.players:
			if p.status == &"ok":
				return Worker.on_job(s, p.id)
		return Worker.on_job(s, "")

	func _job(s: Run.RunState, inp: Dictionary) -> void:
		var ev := g as Evening
		var first := _lead(s)
		var lead := g.row(first)
		if lead != null and first != id:
			if not careless and s.plan.place == &"arboretum":
				# Who does not strike keeps still, by the lift.
				var by := Run.car_body(s.car, -1.6 - 0.8 * float(k / 3), 0.8 * float(k % 3 - 1))
				reach(s, by.x, by.z, s.car.level, 0.5)
				return
			if lead.body.level != body.level or not near(lead.body.x, lead.body.z, 3.0 + float(k)):
				reach(s, lead.body.x, lead.body.z, lead.body.level, 2.0)
			return
		if careless and refused != _floor:
			# To the lift first, and the call is refused.
			var spot := Run.car_body(s.car, -0.7, 0.0)
			if reach(s, spot.x, spot.z, s.car.level, 0.4) and s.phase == &"away" and Run._at_call(body, s.car, {}):
				inp["call"] = true
				refused = _floor
			return
		var job := Assignment.of_floor(s.dangers)
		var kind: StringName = job["job"]
		if worker == null or ev.worker_floor.get(id, "") != _floor:
			ev.worker_floor[id] = _floor
			look_goal = ""
			if careless and kind == &"track_gap":
				var w := Piece.new()
				w.searches = true
				w.rng = Rng.make_rng("%s/%s" % [g.seed, _floor])
				worker = w
			elif kind == &"trunk_tags":
				var w := Trunk.new()
				w.begin(s)
				if not careless:
					w.tags = {1: true, 2: true, 3: true}   # It knows the way.
				worker = w
			else:
				worker = Worker.new()
			worker.me = id
			worker.steps_back = not careless
			worker.from_foot = k % 2 == 0
		if careless and not kind in [&"track_gap", &"trunk_tags"] and look_goal != "" and _looks(s, look_goal):
			return
		if g.n == 1 and not careless and kind == &"signatures" and link.tank != null:
			worker.pace = Stamina.SPRINT_SPEED if not link.tank.winded and link.tank.level > 0.3 else Stamina.WALK_SPEED
			gait = &"sprint" if worker.pace > Stamina.WALK_SPEED else &"walk"
		var on := false
		if worker is Piece:
			on = (worker as Piece).fit(s, body, dt)
		elif worker is Trunk and s.t < _round_until and worker.ways.size() > 0:
			# (It walks by the middles of cells; where something solid stands on one, round it by the way everybody else goes.)
			var to := (worker as Trunk).wood.mid(worker.ways[worker.ways.size() - 1])
			if worker.gait == &"creep":
				gait = &"creep"
			if reach(s, to.x, to.y, body.level, 0.3):
				_round_until = -INF
			return
		elif worker is Trunk:
			if _way_still > 1.0:
				_way_still = 0.0
				_round_until = s.t + 6.0
			on = (worker as Trunk).go_on(s, body, dt)
			var here := Vector2(body.x, body.z)
			_way_still = _way_still + dt if here.distance_to(_was_at) < 0.01 and here.distance_to(Vector2(worker.body.x, worker.body.z)) > 0.02 else 0.0
			_was_at = here
			gait = (worker as Trunk).gait
			ev.whistle[id] = (worker as Trunk).whistle
		else:
			on = worker.step(s, body, dt)
		if not on:
			return
		if careless and not kind in [&"track_gap", &"trunk_tags"] and worker.goal_key != look_goal and _looks(s, worker.goal_key):
			return
		want = Vector2(worker.body.x - body.x, worker.body.z - body.z)
		_goal = Vector3(worker.body.x, body.level, worker.body.z)
		yaw = worker.yaw
		pitch = -0.3
		inp["use"] = worker.use
		if worker.press >= 0:
			inp["invOp"] = "lock"
			inp["invArg"] = worker.press

	## The way is searched to within 0.4 m; the last step to a crank is straight on.
	## Never more than MOST_SPOTS are searched (2 ms each; a way found takes about 400), and after none was found not again for 20 s.
	const MOST_SPOTS := 4000
	## His body is solid and may hang over the only walkway (seed ev-0, crew 4, second 2479). He stays as long as he hears a step
	## there: off at a creep, and still until he is home.
	const OFF_HIM := 8.0
	var _barred := false
	func _wait_for_him(w: Ward) -> void:
		var at := Vector3(body.x, body.y, body.z)
		if not w.roam.out() and w.encounter == &"idle":
			_barred = false
			_route.clear()
			_route_t = g.now
			return
		gait = &"creep"
		var best := at.distance_to(w.roam.at)
		if best >= OFF_HIM:
			return
		for i in 16:
			var to := w.walk(at, Vector2.from_angle(TAU * i / 16.0) * 0.6, true)
			if to.distance_to(w.roam.at) > best + 0.05:
				best = to.distance_to(w.roam.at)
				want = Vector2(to.x - at.x, to.z - at.z).limit_length(Stamina.CREEP_SPEED * dt)
	func _ward_go(to: Vector3, d := 0.5) -> bool:
		if not near(to.x, to.z, d) and (_route_goal.distance_to(to) > 0.3 or (_route.is_empty() and g.now >= _route_t)) and g.route_free():
			_route = Whole.WardRoute.find(ward.model, Vector3(body.x, body.y, body.z), Vector2(to.x, to.z), 0.4, MOST_SPOTS, 0, null, to.y)
			_route_goal = to
			_route_t = g.now + 4.0
			if _route.is_empty():
				_route_t = g.now + 20.0
				(g as Evening).no_way += 1
				_barred = g.ward().roam != null and g.ward().roam.out()
				g.note("%s finds no way on the Ward from (%.2f %.2f %.2f) to (%.2f %.2f %.2f)" % [id, body.x, body.y, body.z, to.x, to.y, to.z])
		if super(to, d):
			return true
		if _route.is_empty() and near(to.x, to.z, 0.6) and absf(to.y - body.y) < 1.0:
			straight(to.x, to.z)
		return false

	func _ward(s: Run.RunState, inp: Dictionary) -> void:
		var w := g.ward()
		if w.hidden.has(id):
			# Out of the hide the pay was earned in, once he is gone.
			if (w.encounter in [&"idle", &"returning"] or careless and w.encounter == &"lingering") and g.now >= _press_at:
				_press_at = g.now + 1.0
				inp["hide"] = true
				hid_at = Vector2(body.x, body.z)
				gait = &"creep"   # (Getting out at a walk is heard as a step: sim/ward/state.gd, the body jumps from the hide's spot to theirs.)
			return
		if hid_at != Vector2.INF and not w.walk_clear(Vector3(body.x, body.y, body.z), Vector3(body.x, body.y, body.z)):
			# floor_pay.gd puts them up against the furniture itself: to the nearest spot where the way goes on.
			for i in 160:
				var by := Vector3(body.x, body.y, body.z) + Vector3(0.1 + 0.1 * float(i / 16), 0.0, 0.0).rotated(Vector3.UP, TAU * float(i % 16) / 16.0)
				if w.walk_clear(by, by) and w._walls_clear(Vector3(body.x, body.y + 1.6, body.z), by + Vector3.UP * 1.6):
					g.host()._place(id, Move.Body.make(by.x, by.z, 0, by.y), s.depth, s)
					_route.clear()
					gait = &"creep"
					return
		if hid_at != Vector2.INF:
			# He is not far: at a creep until well out of there (a walk under his house is heard).
			if hid_at.distance_to(Vector2(body.x, body.z)) > (4.0 if careless else 10.0) or s.phase != &"away":
				hid_at = Vector2.INF
			else:
				gait = &"creep"
		if _barred and ward != null and s.phase == &"away" and not w.webbed.has(id):
			_wait_for_him(w)
			return
		_barred = false
		if not careless and ward != null and s.phase == &"away" and not w.webbed.is_empty() and not w.webbed.has(id) and not w.encounter in [&"idle", &"returning"]:
			# A friend is in the web and he is still about: wait well away from him. (whole_runs.gd sets out for the friend while he is
			# more than 9 m off and for the exchange while he is not: on that line it turned round every tick, seed ev-0, second 2395.)
			var arm := w.posed_limb(s.t)
			var off := INF
			for q in arm:
				off = minf(off, q.distance_to(Vector3(body.x, body.y + 1.25, body.z)))
			if off > 6.0:
				return
		if careless and ward != null and Run.quota_reached(s) and Run.job_missing(s) and w.webbed.is_empty() and k == g.first_up() and s.phase == &"away":
			var line := Assignment.of_floor(s.dangers)
			if line.get("job") == &"wrong_address" and _looks(s, "exchange%d" % int(line["part"])):
				return
		super(s, inp)

# ---------------------------------------------------------------------------------------------

class Evening extends Whole.Game:
	var fresh := false
	var jobs := true
	var quick: Quick = null
	var rules: HostRules = null
	var floors_most := 7
	## For a look at one floor: the lobby's floor picker.
	var from_floor := -1
	var minutes := 90.0
	var worker_floor := {}
	var whistle := {}
	var reel_at := -1.0
	## A row for every floor played (row_()), and for every day ended.
	var rows: Array[Dictionary] = []
	var day_rows: Array[Dictionary] = []
	## Seconds on floors: riding and the prison are not counted.
	var on_floors := 0.0
	var row_now: Dictionary = {}
	var pay_crew: FP.Crew = null
	var ward_bots := {}
	var ward_plan := {}
	var ward_seen: Ward = null
	var hung_at := {}
	var ward_rng := RandomNumberGenerator.new()
	var lapse := {}
	var cuts := RandomNumberGenerator.new()
	var _quiet_from := 0.0
	var _dark_from := INF
	var _mark := ""
	var _earned := 0.0
	var _tick_event := false
	var said := Callable()
	## Prints where everybody is each so many seconds.
	var show_every := 0.0
	## For the watchdog of tools/evening.gd, which reads them from a second thread: what the tick is at (PARTS), whose turn it is,
	## and since when it runs (the bots' part and the host's part each from their own beginning). An evening that takes longer than real_minutes on the clock on the wall ends as stuck.
	const PARTS: Array[String] = ["between", "screens", "pay", "a bot thinks", "a bot sends", "the host's step", "the roam graph before the floor", "the roam graph's part", "the next floor", "the floor's layout", "the watch"]
	## Per place: the host's longest tick in ms, which tick that was, and how many took more than 50 ms.
	var host_worst := {}
	## Searches on the Ward that found no way.
	var no_way := 0
	var at_part := 0
	var at_bot := 0
	var tick_from := 0
	var real_minutes := 10.0
	var _real_from := Time.get_ticks_msec()

	func _init(seed_: String, n_: int, fresh_: bool, jobs_: bool) -> void:
		super(seed_, n_, false)
		fresh = fresh_
		jobs = jobs_
		cuts.seed = hash("%s/%d/lapses" % [seed_, n_])

	func begin() -> void:
		Session.deck = Places.FULL
		var say := func(_l: String) -> void: pass
		var r := Room.new(WsServer.new("ev1", false, say), say)
		r.fixed_seed = seed
		r.configure_campaign_trades({})
		r.start_on = from_floor
		var ids: Array[String] = []
		for i in n:
			var id := "c%d" % (i + 1)
			ids.append(id)
			r.people[id] = "P%d" % (i + 1)
			r.ready[id] = 0.0
		HostRules.test_off.assign([] if jobs else ["assignments"])
		r._start(0.0)
		rules = r.rules
		var tuning := r.desk.in_force()
		var rev := r.desk.rev
		r.host.close()
		quick = Quick.new(Transport.Transport.new(), seed, ids, 0.0, Callable(rules, "prepare"), Callable(rules, "step"), ids)
		quick.enable_late_floors("")
		quick.set_tuning(tuning, rev)
		HostRules.test_off.clear()
		if quick.state.recreation != null:
			quick.state.recreation.secret = "whole"
		for i in n:
			var hp: Host.HostPlayer = quick._players[ids[i]]
			hp.connected = true
			hp.joined = true
			hp.name = "P%d" % (i + 1)
			bots.append(Player.new(self, Link.new(), ids[i], i))

	func host() -> Host:
		return quick

	func station_input(id: String) -> Run.PlayerInput:
		if _mind == null:
			_mind = Bot0.station_mind(&"careless" if fresh else &"sensible")
		# The careful crew's patience: after three minutes in the dark with the fuse known they go straight for it (alone the
		# sensible one circles with the fuse in hand for as long as the four search between them and the cabinet).
		var st: Variant = state().station
		if st == null or st.power != Bot0.SR.Power.EMERGENCY or not _mind.fuse_known:
			_dark_from = now
			if st == null and not fresh:
				_mind.k = Bot0.STATION_SKILLS[&"sensible"]
		elif not fresh and now - _dark_from > 180.0:
			_mind.k = Bot0.STATION_SKILLS[&"careless"]
		return super(id)

	## Home as soon as the day may be banked and two floors are done.
	func wants_bank(s: Run.RunState) -> bool:
		return not Run.day_locked(s) and int(_day_floors.get(s.day_index, {}).size()) >= 2

	# --- one tick -----------------------------------------------------------------------------------------------------

	func step() -> bool:
		now += DT
		ticks += 1
		var s := state()
		var t0 := Time.get_ticks_usec()
		tick_from = t0
		at_part = 1
		_screens(s)
		at_part = 2
		CB._solids = Run.solids_in(s) if ward() == null and not s.phase in [&"riding"] else null
		CB._open = Run.doors_open(s)
		var paying := s.phase in [&"unloading", &"away"] and not Run.at_home(s) and s.station == null and not Run.quota_reached(s)
		if paying and ward() != null:
			_pay_ward(s)
		elif paying:
			_pay(s)
		for b: Player in bots:
			var p := row(b.id)
			if p == null or (paying and p.status == &"ok"):
				continue
			at_bot = b.k
			at_part = 3
			var inp := b.think()
			at_part = 4
			_send_bot(s, b, p, inp)
		var t1 := Time.get_ticks_usec()
		tick_from = t1
		at_part = 5
		quick._step(now)
		at_part = 6
		quick._prebuild_roam()
		at_part = 7
		quick._advance_roam_build()
		at_part = 8
		quick._lay_ahead()
		at_part = 9
		quick._lay_out_floor()
		at_part = 10
		var t2 := Time.get_ticks_usec()
		if tap != null:
			for r in tap.take():
				fault("log", r, r.left(90))
		if show_every > 0.0 and now >= watch_from and fmod(now, show_every) < DT and not Run.at_home(state()):
			_trace(state())
		_watch()
		cost[0] += t1 - t0
		cost[2] += t2 - t1
		cost[3] += Time.get_ticks_usec() - t2
		var worst: Array = host_worst.get(String(place()), [0.0, 0, 0])
		if t2 - t1 > float(worst[0]) * 1000.0:
			worst[0] = snappedf((t2 - t1) / 1000.0, 0.1)
			worst[1] = ticks
		if t2 - t1 > 50000:
			worst[2] += 1
		host_worst[String(place())] = worst
		if keep_times:
			Whole.Game._tally(tick_us, String(place()), t2 - t0)
		at_part = 0
		if ended == "" and Time.get_ticks_msec() - _real_from > real_minutes * 60000.0:
			ended = "stuck"
			note("stuck: more than %d minutes on the clock, %.0f s played" % [int(real_minutes), now])
		return ended == ""

	## Where it is, for a line of the watchdog.
	func where() -> String:
		var s := state()
		var who := ", ".join(s.players.map(func(p: Variant) -> String: return "%s %s (%.2f %.2f %.2f level %d)" % [p.id, p.status, p.body.x, p.body.y, p.body.z, p.body.level]))
		return "floor %d %s, phase %s, tick %d, second %.2f, in: %s%s; %s; the pay %s, the job %s" % [s.depth, place(), s.phase, ticks, now, PARTS[at_part], " (c%d)" % (at_bot + 1) if at_part in [3, 4] else "",
			who, "done" if Run.quota_reached(s) else "open", "open" if Run.job_missing(s) else "done"]

	## What the bots of whole_runs.gd read of their screens: only what they read.
	func _screens(s: Run.RunState) -> void:
		var seek: Variant = Host.seek_block(s)
		var row_list: Array = []
		for p in s.players:
			row_list.append({"id": p.id, "status": String(p.status), "body": p.body})
		reel_at = -1.0
		if s.reel_day > 0 and not s.reel_skipped:
			reel_at = float(Host.Protocol.q3(s.reel_started))
		for b in bots:
			var hp: Host.HostPlayer = host()._players[b.id]
			if b.link.plan != s.plan:
				b.link.plan = s.plan
				b.link.hides = Hides.hides_for(s.plan, s.plan.seed)
			b.link.car = s.car
			b.link.body = hp.body
			b.link.tank = hp.stamina
			b.link.client().latest = {"depth": s.depth, "phase": String(s.phase), "players": row_list, "seek": seek}
			b.link.client().id = b.id
			var w := ward()
			if w == null:
				b.ward = null
			elif b.ward == null or b.ward.model != w:
				# The screen's walk, on the host's own model.
				b.ward = Whole.WardWalk.new(1, [])
				b.ward.model = w

	func _message(b: Whole.Bot, at: Move.Body, gait: StringName) -> Dictionary:
		var hp: Host.HostPlayer = host()._players[b.id]
		var s := state()
		return {"type": "input", "seq": hp.last_seq + 1, "ct": now, "body": at, "eye": 1.0 if gait == &"creep" else 1.65, "yaw": b.yaw, "pitch": b.pitch, "hFovDeg": 90.0, "vFovDeg": 70.0,
			"raised": false, "holdDoors": false, "seeing": false, "gait": String(gait), "calls": hp.calls, "pickUps": 0, "ackEvent": host().event_log.size(),
			"ackHt": s.t + DT, "renderTime": s.t + DT, "placeAck": int(hp.place["seq"]) if hp.place != null else 0, "seen": []}

	func _trace(s: Run.RunState) -> void:
		for p in s.players:
			var o := Run.nearest_orderly(s, p.body)
			var b: Player = bot_of(p.id)
			note("  %s %s %.1f,%.1f/%d yaw %.2f | %s %s at %.1f,%.1f/%d gap %.1f to him %.2f | pay %.0f/%d job %s %s" % [p.id, p.status, p.body.x, p.body.z, p.body.level, b.yaw, s.entity_id, o.mode if o != null else &"-",
				o.body.x if o != null else 0.0, o.body.z if o != null else 0.0, o.body.level if o != null else 0, Vector2(o.body.x - p.body.x, o.body.z - p.body.z).length() if o != null else 0.0,
				atan2(-(o.body.x - p.body.x), -(o.body.z - p.body.z)) if o != null else 0.0, s.floor_earned, s.floor_needed, Assignment.of_floor(s.dangers).get("part", "-"), b.worker.goal_key if b.worker != null else "-"])
			if s.station != null:
				note("  %s station: power %s holder %s fuse %.1f,%.1f known %s bodies %s" % [p.id, s.station.power, s.station.holder, s.station.fuse.x, s.station.fuse.z,
					_mind.fuse_known if _mind != null else "-", s.station.bodies.map(func(x: Variant) -> String: return "%s %.0f,%.0f" % [x.phase, x.body.x, x.body.z])])
			if b.worker is Trunk:
				note("  %s ring: %s tags %s reads %s" % [p.id, (b.worker as Trunk)._doing, (b.worker as Trunk).tags.keys(), b.worker.reads])
			if ward() != null and Run.job_missing(s):
				note("  %s ward: %s%s house %d, exchanges %s" % [p.id, "HID " if ward().hidden.has(p.id) else "", ward().encounter, ward().resident_house, (Assignment.of_floor(s.dangers).get("exchanges", []) as Array).map(func(e: Dictionary) -> String: return "%s in %d at %.1f,%.1f" % [e["state"], int(e["n"][1]), e["x"], e["z"]])])

	func bot_of(id: String) -> Player:
		for b in bots:
			if b.id == id:
				return b
		return null

	## Its step walked by the floor's own walk.
	func _walked(s: Run.RunState, b: Player, p: Run.RunPlayer, hp: Host.HostPlayer) -> Move.Body:
		var at := hp.body
		var want := b.want
		if p.status == &"ok" or p.status == &"down":
			if want.length() > 1e-5 and not b.held() and not _abed(s, b.id):
				var g := Stamina.gait_for(hp.stamina, b.gait == &"sprint", b.gait == &"creep" or p.status == &"down", true, Instr.max_walk_speed(b.raised, INF))
				var most := (PlayLink.CRAWL_PACE if p.status == &"down" else Stamina.speed_for(g)) * DT
				if b.raised:
					most = minf(most, Instr.max_walk_speed(true, Stamina.WALK_SPEED) * DT)
				want = want.limit_length(most)
				if b.ward != null and ward() != null:
					at = b.ward.walk(at, want.x, want.y, b.gait == &"creep")
				else:
					at = CB._move(s, at, want.x, want.y)
		return at

	## The keys a bot of whole_runs.gd pressed.
	func _send_bot(s: Run.RunState, b: Player, p: Run.RunPlayer, inp: Dictionary) -> void:
		var hp: Host.HostPlayer = host()._players[b.id]
		if hp.body == null:
			return
		var m := _message(b, _walked(s, b, p, hp), b.gait)
		m["raised"] = b.raised
		m["holdDoors"] = inp.get("hold") == true
		m["use"] = inp.get("use") == true
		m["peek"] = inp.get("peek") == true
		if inp.has("skipReelAt"):
			m["skipReelAt"] = inp["skipReelAt"]
		if inp.has("deal"):
			m["deal"] = inp["deal"]
		quick._on_input(hp, m, now)
		hp.call_pending = inp.get("call") == true and p.status == &"ok"
		hp.hide_pending = inp.get("hide") == true
		hp.hide_fast = inp.get("hideFast") == true
		if whistle.get(b.id, false):
			hp.emote_pending = true
			whistle[b.id] = false
		if inp.has("invOp"):
			hp.inv_pending = [StringName(str(inp["invOp"])), inp.get("invArg")]

	func _abed(s: Run.RunState, id: String) -> bool:
		return s.bed != null and s.bed.in_bed.has(id)

	# --- earning the pay ----------------------------------------------------------------------------------------------

	func _pay(s: Run.RunState) -> void:
		if pay_crew == null:
			pay_crew = FP.Crew.new()
			pay_crew.way = str(WAY.get(String(s.plan.place), "careful"))
			pay_crew.place = String(s.plan.place)
			pay_crew.n = n
			pay_crew.rng.seed = hash("%s/%d/%d" % [seed, n, s.depth])
		var was := {}
		for p in s.players:
			was[p.id] = p.body
		for i in FP.inputs(pay_crew, s, DT):
			var b: Player = bot_of(i.id)
			var p := row(i.id)
			if p.status != &"ok":
				continue
			var shout := false
			if fresh:
				shout = _lapses(s, b, i, was[i.id])
			if s.plan.place == &"arboretum" and s.garden != null:
				# floor_pay.gd creeps off from him in a straight line; against the lift's wall it stands for ever. Then the way round.
				var at := Vector2(p.body.x, p.body.z)
				var him: Hearing.Keeper = s.garden.keeper
				b._way_still = b._way_still + DT if at.distance_to(b._was_at) < 0.005 and him.mode == &"listening" and Vector2(him.body.x - at.x, him.body.z - at.y).length() < 13.0 else 0.0
				b._was_at = at
				if b._way_still > 4.0:
					b._round_until = s.t + 40.0
				if Vector2(him.body.x - at.x, him.body.z - at.y).length() > 14.0:
					b._round_until = -INF
				if s.t < b._round_until and him.mode == &"listening":
					b.body = p.body
					b.gait = &"creep"
					b.want = Vector2.ZERO
					if s.t >= b._panic_until:
						b._panic_until = s.t + 4.0
						b._panic_goal = b._beyond(s.plan, him.body)
					if b._panic_goal != null and b.go(s, b._panic_goal):
						i.body = _walked(s, b, p, host()._players[p.id])
						i.gait = &"creep"
						i.raised = false
			_hand_in(b, i, shout)

	func _hand_in(b: Player, i: Run.PlayerInput, shout: bool) -> void:
		var hp: Host.HostPlayer = host()._players[b.id]
		b.body = i.body
		b.yaw = i.yaw
		b.pitch = i.pitch
		var m := _message(b, i.body, i.gait)
		m["raised"] = i.raised == true
		m["holdDoors"] = i.hold_doors == true
		m["use"] = i.use == true
		m["peek"] = i.peek == true
		m["search"] = i.search == true
		quick._on_input(hp, m, now)
		hp.call_pending = i.call == true
		hp.hide_pending = i.hide_use == true
		hp.hide_fast = i.hide_fast == true
		hp.emote_pending = i.emote_sound == true
		hp.voice_level = 13 if shout else 0

	## Somebody new: looks about at the start of a floor, and now and then does something else than what earns. True while shouting.
	func _lapses(s: Run.RunState, b: Player, i: Run.PlayerInput, from: Move.Body) -> bool:
		if s.phase != &"away" or b.held() or i.use == true:
			return false
		var l: Dictionary = lapse.get(b.id, {})
		if l.get("floor", "") != _floor_key:
			l = {"floor": _floor_key, "kind": 0, "until": s.t + cuts.randf_range(20.0, 60.0), "next": 0.0}
			l["next"] = float(l["until"]) + cuts.randf_range(35.0, 55.0)
			lapse[b.id] = l
		if s.t >= float(l["next"]):
			l["kind"] = cuts.randi_range(0, 2)
			l["until"] = s.t + cuts.randf_range(6.0, 10.0)
			l["next"] = float(l["until"]) + cuts.randf_range(35.0, 55.0)
			l["shout"] = s.t + 1.0 if cuts.randf() < 1.0 / 3.0 else -1.0
			b.scout = null
			l["to"] = null
		if s.t >= float(l["until"]):
			return false
		var mind: FP.P = pay_crew.minds[b.id]
		mind.body = from
		i.raised = false
		i.hide_use = false
		i.emote_sound = false
		i.gait = &"walk"
		match int(l["kind"]):
			0:
				if b.scout == null:
					b.scout = Bot0.create_bot(s.plan, b.id, "%s/%s/%s/%.0f" % [seed, _floor_key, b.id, s.t], -1.0, false, Move.cell_of(s.plan, from))
				b.scout.body = from
				Bot0.step_bot(s.plan, b.scout, DT, null, Stamina.WALK_SPEED, CB._solids)
				mind.body = b.scout.body
				mind.yaw = b.scout.yaw
			1:
				if l["to"] == null:
					var far := Floor.distances_from(s.plan, Move.cell_of(s.plan, from))
					var able: Array[int] = []
					for c in far.size():
						if far[c] >= 6 and far[c] <= 20:
							able.append(c)
					l["to"] = Floor.pos_from_index(s.plan, able[cuts.randi_range(0, able.size() - 1)]) if not able.is_empty() else Move.cell_of(s.plan, from)
					mind.walk = null
					mind.repath_at = 0.0
				var g := FP._fast(mind)
				CB._walk_to(s, mind, l["to"], DT, Stamina.speed_for(g))
				mind.stamina = Stamina.step_stamina(mind.stamina, g, Stamina.speed_for(g), DT)
				i.gait = g
			2:
				mind.yaw += 1.5 * DT
				i.raised = true
		i.body = mind.body
		i.yaw = mind.yaw
		return s.t < float(l.get("shout", -1.0))

	## The Ward: tests/floor_pay.gd play_ward's crew on this host's Ward.
	func _pay_ward(s: Run.RunState) -> void:
		var w := ward()
		var gr := ward_graph()
		if ward_seen != w:
			ward_seen = w
			ward_bots.clear()
			ward_plan = {"spots": {}, "house": -1, "stage": &"", "lurer": "", "hunts": 0, "since": 0.0, "apart": false}
			ward_rng.seed = hash("%s/%d/%d" % [seed, n, s.depth])
		var list: Array[WB.Bot] = []
		for p in s.players:
			if not ward_bots.has(p.id):
				var nb := WB.Bot.new()
				nb.id = p.id
				nb.skill = &"careless" if fresh else &"sensible"
				nb.pos = Vector3(p.body.x, p.body.y, p.body.z)
				ward_bots[p.id] = nb
			list.append(ward_bots[p.id])
		var t := s.t + DT
		if w.webbed.is_empty():
			hung_at.clear()
		elif not hung_at.has(w):
			hung_at[w] = t
		var limb := w.posed_limb(t)
		var hand: Variant = limb[limb.size() - 1] if w.encounter == &"searching" and limb.size() > 1 else null
		var res := {"earned": s.floor_earned, "needed": s.floor_needed, "seed": 1}
		for b in list:
			var p := row(b.id)
			var mine: Player = bot_of(b.id)
			b.use = false
			var was := b.caught
			b.caught = p.status != &"ok" or w.webbed.has(b.id)
			if b.caught:
				b.raised = false
				b.path.clear()
				if p.status == &"ok":
					var still := Run.PlayerInput.make(b.id, p.body, 1.65, 0.0, 0.0, 90.0, 70.0)
					still.use = fmod(now, 0.5) < 0.25
					_hand_in(mine, still, false)
				continue
			if was or Vector3(p.body.x, p.body.y, p.body.z).distance_to(b.pos) > 0.5:
				b.pos = Vector3(p.body.x, p.body.y, p.body.z)
				b.path.clear()
				b.fled = false
			var from := b.pos
			var cutting := false
			var inp := Run.PlayerInput.make(b.id, p.body, 1.65, 0.0, 0.0, 90.0, 70.0)
			# From the homes' hiding places, as the pay asks (floor_pay.gd "hide"); the new ones play in the open for the first 150 s.
			var hides: bool = not fresh or s.t - float(row_now.get("opened", s.t)) > 150.0
			if s.phase == &"unloading" and w.in_lift(b.pos):
				if b.path.is_empty():
					WB._go(b, gr, w, gr.rooms[0][&"entry"])
				b.gait = &"walk"
			else:
				cutting = FP._cut(b, list, w, gr, t)
				if cutting and not b.use and (not fresh or t - float(hung_at.get(ward_seen, t)) > 60.0):
					# floor_pay.gd walks there, and he hears it and is back, over and over: at a creep (the new ones after a minute of that).
					b.gait = &"creep"
					if b.path.is_empty():
						b.pos = from.move_toward(from + (b.pos - from) * 10.0, Stamina.CREEP_SPEED * DT)
				if not cutting and hides:
					FP._ward_hide(b, list, w, gr, limb, t, ward_plan, inp)
				elif not cutting:
					WB._think(b, list, w, gr, ward_rng, t, DT, limb, hand, 600.0, false, false, ward_plan, res, n)
			if not hides and not w.webbed.is_empty() and w.encounter == &"lingering":
				b.path.clear()   # Not a step towards the friend in the web before he is gone: he hears it and is back at once.
				b.pos = from
			else:
				WB._move(b, w, gr, DT)
			inp.body = Move.Body.make(b.pos.x, b.pos.z, 0, b.pos.y)
			inp.raised = b.raised and not cutting and not FP._enough(s)
			inp.use = b.use
			inp.gait = b.gait if from.distance_to(b.pos) > 1e-6 else &"creep"
			_hand_in(mine, inp, false)

	# --- what happened ------------------------------------------------------------------------------------------------

	func _new_row(s: Run.RunState) -> void:
		row_now = {"day": s.day_index, "depth": s.depth, "place": String(place()), "opened": -1.0, "pay": -1.0, "job": "", "job_done": -1.0, "called": -1.0, "left": -1.0,
			"needed": 0, "earned": 0.0, "caught": 0, "healed": 0, "out": 0, "behind": 0, "job_caught": 0, "refused": 0, "at_lift": 0.0, "nerve": [], "quiet": 0.0, "quiet_at": 0.0, "quiet_in": "", "secs": 0.0, "parts": []}
		rows.append(row_now)
		_quiet_from = s.t
		_mark = ""
		_earned = 0.0
		pay_crew = null

	func _watch() -> void:
		var s := state()
		var key := "%d/%d" % [s.day_index, s.depth]
		if key != _floor_key:
			_floor_key = key
			_floor_at = now
			if not Run.at_home(s):
				_new_row(s)
				if not _day_floors.has(s.day_index):
					_day_floors[s.day_index] = {}
				_day_floors[s.day_index][s.depth] = true
			else:
				row_now = {}
		if s.phase != _phase:
			note("phase %s -> %s" % [_phase, s.phase])
			_phase = s.phase
			_phase_at = now
			_quiet_from = s.t
		_events(s)
		if ended != "":
			return
		if s.phase == &"ended":
			ended = "the run ended"
		if row_now.is_empty() or Run.at_home(s):
			_after(s)
			return
		var r := row_now
		if s.phase == &"arriving":
			return
		if float(r["opened"]) < 0.0:
			r["opened"] = s.t
			r["place"] = String(place())
			_floor_at = now
			_quiet_from = s.t
		if s.phase == &"riding":
			if float(r["left"]) < 0.0:
				r["left"] = s.t
				r["secs"] = s.t - float(r["opened"])
				if s.going_up:
					r["up"] = true
			return
		on_floors += DT
		r["secs"] = s.t - float(r["opened"])
		r["needed"] = s.floor_needed
		r["earned"] = s.floor_earned
		r["nerve"] = s.players.filter(func(p: Run.RunPlayer) -> bool: return p.status == &"ok").map(func(p: Run.RunPlayer) -> int: return roundi(Run.nerve_of(s, p.id)))
		if float(r["pay"]) < 0.0 and Run.quota_reached(s):
			r["pay"] = s.t
		var job := Assignment.of_floor(s.dangers) if s.assignments else {}
		if not job.is_empty():
			r["job"] = String(job["job"])
			if (r["parts"] as Array).is_empty() or int(r["parts"][-1][0]) != int(job["part"]):
				(r["parts"] as Array).append([int(job["part"]), snappedf(s.t - float(r["opened"]), 0.1)])
			if bool(job["done"]) and float(r["job_done"]) < 0.0:
				r["job_done"] = s.t
		if s.phase in [&"coming", &"boarding"] and float(r["called"]) < 0.0:
			r["called"] = s.t
		if float(r["pay"]) >= 0.0 and Run.job_missing(s) and ward() == null:
			for p in s.players:
				if p.status == &"ok" and p.body.level == s.car.level and Vector2(p.body.x - s.car.door_x, p.body.z - s.car.door_z).length() < 4.0:
					r["at_lift"] += DT
					break
		_quiet(s, r)
		if float(r["secs"]) > STUCK_FLOOR:
			ended = "stuck on floor %d" % s.depth
		_after(s)

	## The longest time in which nothing went on: no pay, nothing of the job, nobody of the floor within hearing of anybody on their
	## feet, nobody caught or picked up, the lift not moving.
	func _quiet(s: Run.RunState, r: Dictionary) -> void:
		var mark := "%d" % floori(s.floor_earned)
		if s.dangers != null and s.assignments:
			for rec: Dictionary in s.dangers.records:
				if StringName(rec["kind"]) in Assignment.JOBS:
					mark += "|" + str(rec["state"])
		var on := mark != _mark or _tick_event
		_mark = mark
		_tick_event = false
		if not on and ward() != null:
			on = ward().encounter != &"idle"
		elif not on and s.station == null:
			var hear := 16.0 if s.plan.place == Places.ARBORETUM else 20.0
			for p in s.players:
				if p.status == &"ok" and not on:
					var o := Run.nearest_orderly(s, p.body)
					on = o != null and o.body != null and o.body.level == p.body.level and Vector2(o.body.x - p.body.x, o.body.z - p.body.z).length() < hear
		if on:
			_quiet_from = s.t
		elif s.t - _quiet_from > float(r["quiet"]):
			r["quiet"] = s.t - _quiet_from
			r["quiet_at"] = _quiet_from - float(r["opened"])
			r["quiet_in"] = "pay" if float(r["pay"]) < 0.0 else ("job" if Run.job_missing(s) else "lift")

	func _events(s: Run.RunState) -> void:
		while _ev < host().event_log.size():
			var e: Dictionary = host().event_log[_ev].e
			_ev += 1
			var type := str(e.get("type", ""))
			if said.is_valid():
				said.call(self, e)
			match type:
				"downed", "taken", "ward_hung", "dangerDown":
					note("%s %s %s" % [type, str(e.get("playerId", e.get("id", ""))), str(e.get("cause", e.get("why", "")))])
					_tick_event = true
					if not row_now.is_empty() and type != "dangerDown":
						row_now["caught"] += 1
						if float(row_now["pay"]) >= 0.0 and float(row_now["called"]) < 0.0:
							row_now["job_caught"] += 1
				"healed", "ward_cut", "tableFreed":
					_tick_event = true
					if not row_now.is_empty():
						row_now["healed"] += 1
				"out":
					note("out %s" % str(e.get("playerId", "")))
					if not row_now.is_empty():
						row_now["out"] += 1
				"leftBehind":
					note("left behind %s" % str(e.get("playerId", "")))
					if not row_now.is_empty():
						row_now["behind"] += 1
				"callRefused":
					if not row_now.is_empty():
						row_now["refused"] += 1
				"wiped":
					wipes += 1
					if not row_now.is_empty():
						row_now["wiped"] = true
				"dayEnded":
					var q: Variant = e.get("result")
					if q is Dictionary:
						day_rows.append({"day": q.get("day"), "made": str(q.get("kind")) == "made", "quota": q.get("quota"), "earned": q.get("earned"), "banked": q.get("banked"), "wiped": q.get("wiped"), "outcome": q.get("kind")})
						days_done += 1
						note("day ended %s" % [day_rows[-1]])
						if str(q.get("kind")) == "game_over":
							ended = "third miss"

	func _after(s: Run.RunState) -> void:
		if ended != "":
			return
		var done_floors := rows.filter(func(r: Dictionary) -> bool: return float(r["left"]) >= 0.0).size()
		if done_floors >= floors_most and (s.phase == &"riding" or Run.at_home(s)):
			ended = "%d floors" % floors_most
		elif on_floors > minutes * 60.0:
			ended = "%d minutes" % int(minutes)

	func play_all() -> void:
		while step():
			pass
		quick.close()
		for b in bots:
			b.g = null
		bots.clear()
