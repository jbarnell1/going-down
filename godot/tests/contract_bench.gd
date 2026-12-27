# K3: the lift contracts' make-rates, measured (sim/contract.gd; the lead's gambling design, "The lift: the terminal").
# Not a test file: the library behind tools/contract_rates.gd (which rebuilds data/contracts.json's rates from nothing)
# and tests/prop_contract_rates.gd (which checks the shipped table is exactly what this makes).
#
# One TRIAL: a crew of bot players plays one floor of a run made exactly as the game's server room makes it
# (server/room.gd _start: every run flag at the room's default, the dangers live on main switched on, the live
# settings at their defaults), from the doors opening until the car leaves with them (or the crew is wiped, or
# LIMIT seconds pass). Every contract is judged on that floor by the game's own judge: the run carries one live
# contract (the "real" one, judged and settled by sim/run.gd itself), and every other kind is judged beside it each
# tick by the same function (Run._step_terminal on a copy of the state with that kind's terminal) and settled with
# Contract.leave as the car leaves. The real one is judged twice (as itself and beside), and the two must agree on
# every trial (mismatches are counted and reported; tests/prop_contract_rates.gd asserts none).
#
# HOW THE BOTS PLAY (the game's own solo companion, net/local_crew_bot.gd, made standalone; no bot knows a
# resident's rule or the seed, only what a player sees: where the resident is, who is down, the quota):
#  - Out of the car as the doors open. Each bot wanders the floor (sim/bot.gd's wandering walk) until the resident is
#    within hearing (Entity.HEAR_RANGE); then it closes to its temperament's distance, raises its instrument and
#    records in 8 s stretches with 2 s rests (staggered by seat), glancing away once in every 5 s. Recording 15 s with
#    nothing closing, or standing 12 s within 1 m, it wanders off for 10 s and comes back.
#  - Once the floor quota is met every bot walks to the landing; any bot within the call button's reach presses it;
#    when the car is there each walks in through the middle of the door and stands on the DOWN half. With the car
#    there, a bot within 4 m of its door boards and never panics.
#  - PANIC: when the resident comes within the temperament's panic range a bot lowers its instrument and sprints
#    (while its tank allows) along the floor's paths to a corridor far from it (sim/bot.gd flee_goal), up to 4 s.
# Two temperaments (TEMPERS), both trying to make the contract:
#  - careful: records from 6 m, glances away 0.6 s, panics within 3 m; heals a downed crewmate (walks to them and
#    holds F) when the resident is not within 6 m of them; holds the car's doors while a crewmate on their feet is
#    still out; walks back to the lift; for ONE STAYS the one named steps out and stands on the landing just by the door
#    (the car waits while anyone is aboard, so it must be empty to leave and come back) and never moves until it can
#    board.
#  - careless: the solo companion's own numbers (records from 3.1 m, glances away 1.15 s), panics within 2 m; never
#    heals; never holds the doors; sprints back to the lift while more than 6 cells away; for ONE STAYS the one named
#    stands on the landing just outside the door and panics like the rest, walking back afterwards.
#  - Neither ever lights a lamp or a flare (bots have none in the game's rooms; NO LIGHTS is then always kept) or
#    speaks (no microphone: SOFT SHOES is lost only by a sprint).
# The printed rate is the careful crews' (MEASURED_TEMPER): the crew that tries hardest is the one the pay must not
# favour, so pay = floor(edge / rate) never pays a crew that plays like the careful bots more than the edge. The
# careless crews' rates are measured beside it and reported as the spread (tools/contract_rates.gd), never printed.
#
# WHICH TRIALS COUNT: a trial's outcome per kind is what the game would settle: made, lost, or void (a wipe voids a
# live contract, sim/contract.gd banked; a trial that runs past LIMIT is counted void too). rate = made / (made + lost)
# over the settled trials, which is what makes "pays floor(0.9 / rate) for 1" return 90 in 100 on a settled
# contract (a voided stake comes back untouched). Runs = made + lost.
#
# THE ENTRIES (data/contracts.json "rates"): per place, kind it prints, crew band (1, 2, 3-4, 5-8; a band's trials
# use each size in it in turn) and, for ON THE CLOCK, cycle (c1, c2, c3 = floors of cycle 1, 2, 3; the place's
# floor in each). Every kind but ON THE CLOCK pools the three cycles' trials (a third each). ONE STAYS is measured on
# trials of its own (the crew plays differently); every other kind on the plain trials. SECOND LOOK and ONE STAYS
# are not measured for a crew of 1 (never offered to one).
#
# SAME SEEDS, SAME TABLE: trial k of an entry uses the seed "k3:<place>:<band>:<cycle>:<k>" (stays: "k3s:..."), the
# rules are pure, and a rate is written rounded to 4 places (made / runs is exact; the rounding only fixes the text),
# so two machines write the same file (fingerprinted by tools/contract_rates.gd).
extends RefCounted

const Run = preload("res://sim/run.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Contract = preload("res://sim/contract.gd")
const Places = preload("res://sim/places.gd")
const Floor = preload("res://sim/floor.gd")
const Follow = preload("res://sim/follow.gd")
const Move = preload("res://sim/move.gd")
const Bot = preload("res://sim/bot.gd")
const Entity = preload("res://sim/entity.gd")
const Instr = preload("res://sim/instrument.gd")
const Stamina = preload("res://sim/stamina.gd")
const M = preload("res://sim/jsmath.gd")
const HostRules = preload("res://net/host_rules.gd")
const Room = preload("res://server/room.gd")
const Deal = preload("res://sim/deal.gd")
const Rng = preload("res://sim/rng.gd")
const Settings = preload("res://sim/settings.gd")
const WsServer = preload("res://net/ws_server.gd")

const DT := 0.05
## Prints the trial every 10 s (tools/contract_rates.gd trace=1); tests leave it off.
static var trace := false
## Microseconds spent in the bots, the rules and the judging beside (trace only).
static var us := [0, 0, 0]
## A trial still on its floor this long after the doors opened (host seconds) is stopped and counted void.
const LIMIT := 900.0
const TEMPERS: Array[StringName] = [&"careful", &"careless"]
## The temperament whose rates are printed (see the header).
const MEASURED_TEMPER := &"careful"
## The fewest settled trials an entry may be printed from: at 385 the 95 % interval of any rate is narrower than
## plus or minus 5 points (1.96 x sqrt(0.25 / 385) = 0.04995; the worst case is a rate of one half).
const MIN_RUNS := 385
## The floor each place is on in cycle 1 (the deal's rides reach floors 2 to 5: the Clinic is 2), and a cycle's length.
const PLACE_DEPTH := {&"clinic": 2, &"annex": 3, &"playroom": 4, &"arboretum": 5}
## The sizes each band's trials take in turn.
const BAND_SIZES := {"1": [1], "2": [2], "3-4": [3, 4], "5-8": [5, 6, 7, 8]}
## The plain trials judge these; ONE STAYS has trials of its own.
const PLAIN_KINDS: Array[StringName] = [&"home", &"clock", &"soft", &"second", &"dark"]

## The bot numbers (see the header).
const PANIC := {&"careful": 3.0, &"careless": 2.0}
## How close a bot holds while it records (careless: the solo companion's own 3.1 m).
const HOLD := {&"careful": 6.0, &"careless": 3.1}
const PANIC_SECONDS := 4.0
## A bot out on the floor that has moved less than STUCK_METRES in STUCK_SECONDS wanders off for ROAM_SECONDS.
const STUCK_SECONDS := 12.0
const STUCK_METRES := 1.0
## Within this many metres of the car's door, with the car there, a bot boards and never panics.
const DOOR_NEAR := 4.0
## A careless bot sprints back to the lift while more than this many cells of path away.
const HURRY_CELLS := 6
const HEAL_CLEAR := 6.0
const RECORD_SECONDS := 8.0
const REST_SECONDS := 2.0
const LOOK_CYCLE := 5.0
## How long a bot recording looks away in every LOOK_CYCLE (careless: the solo companion's own 1.15 s).
const LOOK_AWAY := {&"careful": 0.6, &"careless": 1.15}
## Recording this long with no reading closing, a bot wanders off for ROAM_SECONDS and comes back (a resident stuck in
## a corner gives nothing; a player would move on).
const DRY_SECONDS := 15.0
const ROAM_SECONDS := 10.0

# ---------------------------------------------------------------------------------------------
# The run, as the game's server room makes it.

## [rules, first state] of a run of `n` players starting on floor `depth`, made by server/room.gd's own _start with
## every switch at the room's default (no start arguments), the seed `seed`.
static func room_run(seed: String, depth: int, n: int) -> Array:
	var say := func(_l: String) -> void: pass
	var room := Room.new(WsServer.new("k3-bench", false, say), say)
	room.fixed_seed = seed
	room.first_depth = depth
	for i in n:
		var id := "p%d" % i
		room.people[id] = "P%d" % i
		room.ready[id] = 0.0
	room._start(0.0)
	var out := [room.rules, room.host.state]
	room.host.close()
	return out

## The depth of `place` in cycle `cycle` (1 to 3).
static func depth_of(place: StringName, cycle: int) -> int:
	return int(PLACE_DEPTH[place]) + Places.CYCLE_FLOORS * (cycle - 1)

# ---------------------------------------------------------------------------------------------
# The bots.

class Mind:
	var id := ""
	var number := 0
	var body: Move.Body
	var yaw := 0.0
	var pitch := 0.0
	var stamina: Stamina.Stamina
	var walk: Follow.PathWalk = null
	var dest := -1
	var repath_at := 0.0
	var scout: Bot.Bot = null
	var panic_until := -1.0
	var panic_goal: Floor.Pos = null
	## Where it stood STUCK_SECONDS ago, and when (a bot that has not moved off it wanders off).
	var anchor: Move.Body = null
	var anchor_t := 0.0
	## Recording: since when without a reading closed (-1: not recording); wandering off until.
	var dry_since := -1.0
	var roam_until := -1.0
	## BC1: what it does for the floor's required job.
	var worker: Worker = null

class Crew:
	var temper: StringName = &"careful"
	## ONE STAYS: the one named ("" for none).
	var named := ""
	var minds := {}

## What happened this tick that a bot remembers: a reading it closed.
static func note(c: Crew, events: Array[Dictionary], t: float) -> void:
	for e: Dictionary in events:
		if str(e["type"]) == "readingClosed":
			var m: Mind = c.minds.get(str(e.get("playerId", "")))
			if m != null:
				m.dry_since = t

static func make_crew(temper: StringName, named := "") -> Crew:
	var c := Crew.new()
	c.temper = temper
	c.named = named
	return c

static func _mind(c: Crew, s: Run.RunState, p: Run.RunPlayer, k: int) -> Mind:
	var m: Mind = c.minds.get(p.id)
	if m == null:
		m = Mind.new()
		m.id = p.id
		m.number = k
		m.stamina = Stamina.fresh_stamina(Run.sprint_seconds(s, p.id))
		c.minds[p.id] = m
	# The rules' body is the truth (a push at the doors, a heal, a catch).
	m.body = p.body
	return m

## This tick's solids and doors (Run.solids_in is rebuilt on every call; the bots ask for it many times a tick).
static var _solids: Move.Solids = null
static var _open := false

## Run.move_in_run with this tick's solids and doors (the same steps).
static func _move(s: Run.RunState, body: Move.Body, dx: float, dz: float) -> Move.Body:
	var dist := M.hypot2(dx, dz)
	var n := maxi(1, int(ceil(dist / 0.05)))
	var cur := body
	if _solids != null:
		cur = Move.settle(s.plan, _solids, cur, Bot.BOT_RADIUS)
	for _i in n:
		cur = Run._move_step(s.plan, s.car, _open, cur, dx / n, dz / n, Bot.BOT_RADIUS, _solids)
	return cur

## The inputs of every player on their feet or down this tick.
static func inputs(c: Crew, s: Run.RunState, dt: float) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	_solids = Run.solids_in(s)
	_open = Run.doors_open(s)
	for k in s.players.size():
		var p := s.players[k]
		if p.status == &"down":
			var di := Run.PlayerInput.make(p.id, p.body, Bot.BOT_EYE, 0.0, 0.0, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG)
			di.blind = true
			di.gait = &"creep"
			out.append(di)
			continue
		if p.status != &"ok":
			continue
		var m := _mind(c, s, p, k)
		var inp := Run.PlayerInput.make(p.id, m.body, Bot.BOT_EYE, m.yaw, m.pitch, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG)
		inp.raised = false
		var want := &"walk"
		if not (s.phase in [&"arriving", &"riding"]):
			want = _decide(c, s, p, m, inp, dt)
		inp.body = m.body
		inp.yaw = m.yaw
		inp.pitch = m.pitch
		inp.gait = want
		out.append(inp)
	return out

## Moves the mind `dist` metres straight at (x, z) (round walls by the run's own movement).
static func _step_toward(s: Run.RunState, m: Mind, x: float, z: float, dist: float) -> void:
	var d := Vector2(x - m.body.x, z - m.body.z)
	if d.length() < 1e-4:
		return
	var st := d.limit_length(dist)
	m.body = _move(s, m.body, st.x, st.y)

static func _aim(m: Mind, t: Move.Body) -> void:
	m.yaw = M.atan2_js(-(t.x - m.body.x), -(t.z - m.body.z))
	var d := maxf(0.1, M.hypot2(t.x - m.body.x, t.z - m.body.z))
	m.pitch = M.atan2_js(t.y + 1.7 - (m.body.y + Bot.BOT_EYE), d)

## Walks along the floor's path towards cell `goal` at `speed`; returns whether it moved.
static func _walk_to(s: Run.RunState, m: Mind, goal: Floor.Pos, dt: float, speed: float) -> bool:
	var here := Move.cell_of(s.plan, m.body)
	if goal == null or here == null:
		return false
	var gi := Floor.pos_index(s.plan, goal)
	if s.t >= m.repath_at and (m.walk == null or m.dest != gi):
		var line := Floor.find_path(s.plan, here, goal)
		m.walk = Follow.PathWalk.make(line, 1 if line.size() > 1 else 0) if not line.is_empty() else null
		m.dest = gi
		m.repath_at = s.t + 0.4
	if m.walk == null or Follow.path_done(s.plan, m.walk, m.body):
		return false
	var before := m.body
	var wp := m.walk.path[mini(m.walk.next, m.walk.path.size() - 1)]
	_aim(m, Move.body_at_cell(s.plan, wp))
	m.body = Follow.step_path_walk(s.plan, m.walk, m.body, speed * dt, Bot.BOT_RADIUS, _solids)
	return M.hypot2(m.body.x - before.x, m.body.z - before.z) > 1e-6

## The gait this tick from what the mind wants, by the tank (as net/host.gd's _step_gait), and the tank stepped.
static func _gait(s: Run.RunState, m: Mind, sprint: bool, moved: float, dt: float, cap: float) -> StringName:
	var g := Stamina.gait_for(m.stamina, sprint, false, moved > 0.0, cap)
	m.stamina = Stamina.step_stamina(m.stamina, g, moved / dt if dt > 0.0 else 0.0, dt)
	return g

static func _first_up(s: Run.RunState) -> String:
	for p in s.players:
		if p.status == &"ok":
			return p.id
	return ""

static func _seat(s: Run.RunState, m: Mind) -> Move.Body:
	# The DOWN half (v > 0), spread over the car.
	var u := 0.8 + 0.7 * float(m.number / 2 % 4)
	var v := 0.6 + 0.8 * float(m.number % 2)
	return Run.car_body(s.car, u, v)

## What a bot on its feet does this tick (moves m.body, sets the input's keys); returns the gait.
static func _decide(c: Crew, s: Run.RunState, p: Run.RunPlayer, m: Mind, inp: Run.PlayerInput, dt: float) -> StringName:
	var start := m.body
	var aboard := Run.in_car(s.car, m.body)
	var careful := c.temper == &"careful"
	var named := c.named != "" and p.id == c.named
	var res: Entity.OrderlyState = Run.nearest_orderly(s, m.body)
	var threat: Move.Body = res.body if res != null else null
	var gap := INF
	if threat != null and threat.level == m.body.level:
		gap = M.hypot2(m.body.x - threat.x, m.body.z - threat.z)
	var sprint := false
	var cap := Stamina.WALK_SPEED
	if s.phase == &"unloading" and aboard and not named:
		_step_toward_body(s, m, Run.car_body(s.car, -0.9, 0.6 * (float(m.number % 3) - 1.0)), dt * Stamina.WALK_SPEED)
		return _gait(s, m, false, _moved(start, m.body), dt, cap)
	# ONE STAYS: the one named keeps to the lift.
	if named and s.phase in [&"unloading", &"away"]:
		var spot := Run.car_body(s.car, -0.6, 0.0) if careful else Run.car_body(s.car, -1.2, 0.3)
		if (not careful and gap < float(PANIC[c.temper])) or s.t < m.panic_until:
			return _panic(c, s, m, threat, gap, start, dt)
		_step_toward_body(s, m, spot, dt * Stamina.WALK_SPEED)
		if threat != null:
			_aim(m, threat)
		inp.call = Run.quota_reached(s) and not Run.job_missing(s) and Run._at_call(m.body, s.car, {}) and s.phase == &"away"
		return _gait(s, m, false, _moved(start, m.body), dt, cap)
	if s.phase in [&"coming", &"boarding"]:
		if aboard:
			_step_toward_body(s, m, _seat(s, m), dt * Stamina.WALK_SPEED)
			if threat != null and gap < 20.0:
				_aim(m, threat)
			if careful and s.phase == &"boarding":
				for q in s.players:
					if q.status == &"ok" and not Run.in_car(s.car, q.body):
						inp.hold_doors = true
			return _gait(s, m, false, _moved(start, m.body), dt, cap)
		# By the door a bot goes in (watching the resident), never runs from it.
		var at_door := s.phase == &"boarding" and M.hypot2(m.body.x - s.car.door_x, m.body.z - s.car.door_z) < DOOR_NEAR
		if not at_door and (gap < float(PANIC[c.temper]) or s.t < m.panic_until):
			return _panic(c, s, m, threat, gap, start, dt)
		m.panic_until = -1.0
		if at_door or Move.cell_of(s.plan, m.body).equals(s.plan.landing):
			if s.phase == &"boarding":
				# Through the middle of the door first (it is narrower than the car), then to a seat.
				_step_toward_body(s, m, Run.car_body(s.car, 0.7, 0.0), dt * Stamina.WALK_SPEED)
			if threat != null and gap < 20.0:
				_aim(m, threat)
			return _gait(s, m, false, _moved(start, m.body), dt, cap)
		return _to_landing(c, s, m, start, dt)
	if s.phase != &"away" and s.phase != &"unloading":
		return _gait(s, m, false, 0.0, dt, cap)
	# Out on the floor.
	if m.anchor == null or m.anchor.level != m.body.level or _moved(m.anchor, m.body) > STUCK_METRES:
		m.anchor = m.body
		m.anchor_t = s.t
	elif s.t - m.anchor_t > STUCK_SECONDS:
		m.roam_until = s.t + ROAM_SECONDS
		m.panic_until = -1.0
		m.anchor = m.body
		m.anchor_t = s.t
	if (gap < float(PANIC[c.temper]) and s.t >= m.roam_until) or s.t < m.panic_until:
		return _panic(c, s, m, threat, gap, start, dt)
	if careful:
		var hurt := _down_to_heal(s, p)
		if hurt != null:
			if M.hypot2(hurt.body.x - m.body.x, hurt.body.z - m.body.z) <= Run.HEAL_REACH - 0.3:
				inp.use = true
				_aim(m, hurt.body)
				return _gait(s, m, false, 0.0, dt, cap)
			if not _walk_to(s, m, Move.cell_of(s.plan, hurt.body), dt, Stamina.WALK_SPEED):
				_step_toward_body(s, m, hurt.body, dt * Stamina.WALK_SPEED)
			return _gait(s, m, false, _moved(start, m.body), dt, cap)
	if Run.quota_reached(s) and Run.job_missing(s):
		# BC1: the floor's job, all of them together; the first by number works it, the others stay near them.
		var on := Worker.on_job(s, _first_up(s))
		if on == p.id:
			if m.worker == null:
				# Out of the doorway first: it plans its way from open floor.
				var out := Move.body_at_cell(s.plan, s.plan.landing)
				if m.body.level == out.level and M.hypot2(out.x - m.body.x, out.z - m.body.z) < 4.0 and M.hypot2(out.x - m.body.x, out.z - m.body.z) > 0.2:
					_step_toward_body(s, m, out, dt * Stamina.WALK_SPEED)
					return _gait(s, m, false, _moved(start, m.body), dt, cap)
				m.worker = Worker.new()
				m.worker.me = p.id
			m.worker.step(s, m.body, dt)
			m.body = m.worker.body
			m.yaw = m.worker.yaw
			inp.use = m.worker.use
			if m.worker.press >= 0:
				inp.inv_op = &"lock"
				inp.inv_arg = m.worker.press
		else:
			for q in s.players:
				if q.id == on and (q.body.level != m.body.level or M.hypot2(q.body.x - m.body.x, q.body.z - m.body.z) > 5.0):
					_walk_to(s, m, Move.cell_of(s.plan, q.body), dt, Stamina.WALK_SPEED)
			if threat != null and gap < 20.0:
				_aim(m, threat)
		return _gait(s, m, false, _moved(start, m.body), dt, cap)
	if Run.quota_reached(s):
		if not Move.cell_of(s.plan, m.body).equals(s.plan.landing):
			return _to_landing(c, s, m, start, dt)
		else:
			_step_toward_body(s, m, Run.car_body(s.car, -0.7, 0.4 * (float(m.number % 3) - 1.0)), dt * Stamina.WALK_SPEED)
		if threat != null and gap < 20.0:
			_aim(m, threat)
		inp.call = Run._at_call(m.body, s.car, {}) and s.phase == &"away"
		return _gait(s, m, false, _moved(start, m.body), dt, cap)
	# Record the resident when it is within hearing, else wander (net/local_crew_bot.gd _read_or_scout).
	if m.dry_since >= 0.0 and s.t - m.dry_since > DRY_SECONDS:
		m.roam_until = s.t + ROAM_SECONDS
		m.dry_since = -1.0
	if threat != null and gap <= Entity.HEAR_RANGE and s.t >= m.roam_until:
		if m.dry_since < 0.0:
			m.dry_since = s.t
		var active := fposmod(s.t + 2.0 * m.number, RECORD_SECONDS + REST_SECONDS) < RECORD_SECONDS
		inp.raised = active and gap < Instr.RECORD_RANGE
		cap = Instr.RAISED_SPEED_CAP if inp.raised else Stamina.WALK_SPEED
		var hold := float(HOLD[c.temper])
		if gap > hold:
			_walk_to(s, m, Move.cell_of(s.plan, threat), dt, cap)
		elif gap < hold - 0.35:
			var away := Vector2(m.body.x - threat.x, m.body.z - threat.z).normalized()
			var st := away * dt * Instr.RAISED_SPEED_CAP
			m.body = _move(s, m.body, st.x, st.y)
		_aim(m, threat)
		if fposmod(s.t + 0.06 * m.number, LOOK_CYCLE) < float(LOOK_AWAY[c.temper]):
			m.yaw = wrapf(m.yaw + PI, -PI, PI)
			m.pitch = 0.0
		m.scout = null
		return _gait(s, m, false, _moved(start, m.body), dt, cap)
	if s.t >= m.roam_until:
		m.dry_since = -1.0
	if m.scout == null:
		m.scout = Bot.create_bot(s.plan, m.id, "%s/%d/%s" % [s.seed, s.depth, m.id], -1.0, false, Move.cell_of(s.plan, m.body))
	m.scout.body = m.body
	Bot.step_bot(s.plan, m.scout, dt, null, Stamina.WALK_SPEED, _solids)
	m.body = m.scout.body
	m.yaw = m.scout.yaw
	m.pitch = m.scout.pitch
	return _gait(s, m, false, _moved(start, m.body), dt, cap)

## Back to the landing along the floor's path: careful at a walk; careless sprints while more than HURRY_CELLS away
## and its tank allows.
static func _to_landing(c: Crew, s: Run.RunState, m: Mind, start: Move.Body, dt: float) -> StringName:
	var far := m.walk != null and m.dest == Floor.pos_index(s.plan, s.plan.landing) and m.walk.path.size() - m.walk.next > HURRY_CELLS
	var g := Stamina.gait_for(m.stamina, c.temper == &"careless" and far, false, true, INF)
	_walk_to(s, m, s.plan.landing, dt, Stamina.speed_for(g))
	var moved := _moved(start, m.body)
	if moved <= 1e-6:
		g = &"walk"
	m.stamina = Stamina.step_stamina(m.stamina, g, moved / dt if dt > 0.0 else 0.0, dt)
	return g

static func _moved(a: Move.Body, b: Move.Body) -> float:
	return M.hypot2(b.x - a.x, b.z - a.z)

static func _step_toward_body(s: Run.RunState, m: Mind, goal: Move.Body, dist: float) -> void:
	if M.hypot2(goal.x - m.body.x, goal.z - m.body.z) <= 0.02:
		return
	_aim(m, goal)
	_step_toward(s, m, goal.x, goal.z, dist)

## PANIC: away from the resident at a sprint while the tank allows, for PANIC_SECONDS.
static func _panic(c: Crew, s: Run.RunState, m: Mind, threat: Move.Body, gap: float, start: Move.Body, dt: float) -> StringName:
	if gap < float(PANIC[c.temper]) and s.t >= m.panic_until:
		# Where to run (sim/bot.gd flee_goal: a corridor cell far from it, by the floor's paths, never a room).
		m.panic_until = s.t + PANIC_SECONDS
		m.panic_goal = Bot.flee_goal(s.plan, m.body, threat, true) if threat != null else null
	var g := Stamina.gait_for(m.stamina, true, false, true, INF)
	if m.panic_goal == null or not _walk_to(s, m, m.panic_goal, dt, Stamina.speed_for(g)):
		m.panic_until = -1.0
	var moved := _moved(start, m.body)
	if moved <= 1e-6:
		g = &"walk"
	m.stamina = Stamina.step_stamina(m.stamina, g, moved / dt if dt > 0.0 else 0.0, dt)
	return g

## A downed crewmate a careful bot goes to heal: the nearest one the resident is not within HEAL_CLEAR of.
static func _down_to_heal(s: Run.RunState, me: Run.RunPlayer) -> Run.RunPlayer:
	var best: Run.RunPlayer = null
	var best_d := INF
	for q in s.players:
		if q.id == me.id or q.status != &"down" or q.body.level != me.body.level:
			continue
		var r: Entity.OrderlyState = Run.nearest_orderly(s, q.body)
		if r != null and r.body.level == q.body.level and M.hypot2(r.body.x - q.body.x, r.body.z - q.body.z) < HEAL_CLEAR:
			continue
		var d := M.hypot2(q.body.x - me.body.x, q.body.z - me.body.z)
		if d < best_d:
			best = q
			best_d = d
	return best

# ---------------------------------------------------------------------------------------------
# One trial.

## A live contract of `kind` on the run's floor (as Contract.arrive makes one), its crew everyone on their feet.
static func _live(s: Run.RunState, kind: StringName, named: String) -> Contract.Live:
	var l := Contract.Live.new()
	l.seq = 1
	l.kind = kind
	l.pay = 2
	l.stake = 1
	l.depth = s.depth
	l.day = s.day_index
	l.named = named
	l.clock = Contract.clock_of(s.tuning, s.plan.place) if kind == &"clock" else 0
	for p in s.players:
		if p.status == &"ok":
			l.crew.append(p.id)
	# The record entry it is counted in, as an offer for this floor and crew would carry it (Contract.preview).
	l.rec_key = Contract.record_key(s.plan.place, kind, l.crew.size(), s.depth)
	return l

static func _term(s: Run.RunState, kind: StringName, named: String) -> Contract.TerminalState:
	var ts := Contract.make({})
	ts.live = _live(s, kind, named)
	return ts

## One trial (see the header): crew of `n` of temperament `temper` on floor `depth`, seed `seed`. `stays`: a ONE STAYS
## trial (the first player is named; only "stays" judged). Returns {kind: "made" | "lost" | "void", "mismatch": bool,
## "end": why it ended ("left", "wiped", "time"), "secs": host seconds on the floor}. `quota_given` (tests only): the
## floor's quota and its required job counted as met from the start, so the crew goes straight back and the car leaves with them.
static func trial(seed: String, depth: int, n: int, temper: StringName, stays := false, quota_given := false) -> Dictionary:
	var made := room_run(seed, depth, n)
	var rules: HostRules = made[0]
	var s: Run.RunState = made[1]
	if quota_given:
		s = s.copy()
		s.floor_earned = float(s.floor_needed)
	var named := "p0" if stays else ""
	var real_kind := &"stays" if stays else &"home"
	s = s.copy()
	s.terminal = _term(s, real_kind, named)
	var shadows := {}
	var kinds: Array[StringName] = PLAIN_KINDS.duplicate()
	if stays:
		kinds = [&"stays"] as Array[StringName]
	for k in kinds:
		shadows[k] = _term(s, k, named)
	var crew := make_crew(temper, named)
	if trace:
		print("door %.1f,%.1f in %.0f,%.0f landing cell %d,%d size %.1f | %s" % [s.car.door_x, s.car.door_z, s.car.in_x, s.car.in_z, s.plan.landing.x, s.plan.landing.y, s.plan.cell_size, ", ".join(s.players.map(func(p: Run.RunPlayer) -> String: return "%s %.1f,%.1f" % [p.id, p.body.x, p.body.z]))])
	var out := {"mismatch": false, "end": "time", "secs": 0.0}
	var t0 := s.t
	var opened := -1.0
	while true:
		var u0 := Time.get_ticks_usec()
		var ins := inputs(crew, s, DT)
		var u1 := Time.get_ticks_usec()
		var input_of := {}
		for i in ins:
			input_of[i.id] = i
		var prev := s
		var r := rules.step(s, ins, DT)
		s = r.state
		if quota_given and Run.job_missing(s):
			# BC1: with the pay given, the floor's required job is given too: only the way back and the leaving are left.
			Worker.sign_off(s)
		note(crew, r.events, s.t)
		var u2 := Time.get_ticks_usec()
		us[0] += u1 - u0
		us[1] += u2 - u1
		var ended := s.phase == &"ended" or s.summary != null
		var rts: Contract.TerminalState = s.terminal
		var left := rts != null and rts.live == null and rts.last != null and rts.last.seq == 1 and rts.last.status != &"void"
		for k: StringName in shadows:
			var ts: Contract.TerminalState = shadows[k]
			if ts.live == null:
				continue
			var sc := s.copy()
			sc.terminal = ts
			var evs: Array[Dictionary] = r.events.duplicate()
			if not left and not ended:
				Run._step_terminal(prev, sc, input_of, s.t, evs)
				shadows[k] = sc.terminal
		if opened < 0.0:
			for e: Dictionary in r.events:
				if str(e["type"]) == "doorsOpened":
					opened = s.t
		if left and not ended:
			var ok := {}
			for p in s.players:
				if p.aboard and p.status == &"ok":
					ok[p.id] = true
			var evs2: Array[Dictionary] = []
			for k: StringName in shadows:
				var ts: Contract.TerminalState = shadows[k]
				if ts.live != null:
					shadows[k] = Contract.leave(ts, ok, s.t, evs2)
			out["end"] = "left"
			break
		if ended:
			out["end"] = "wiped"
			break
		if trace and int(roundf((s.t - t0) / DT)) % 200 == 0:
			var line := "%.0f %s earned %.1f/%d |" % [s.t - t0, s.phase, s.floor_earned, s.floor_needed]
			for p in s.players:
				var rr: Entity.OrderlyState = Run.nearest_orderly(s, p.body)
				line += " %s %s %.1f,%.1f gap %.1f" % [p.id, p.status, p.body.x, p.body.z, M.hypot2(p.body.x - rr.body.x, p.body.z - rr.body.z) if rr != null else -1.0]
			for e: Dictionary in r.events:
				pass
			print(line)
		if trace:
			for e: Dictionary in r.events:
				if str(e["type"]) in ["caught", "down", "healed", "out", "called", "callRefused", "quotaMet", "doorsOpened", "doorsClosed", "bell", "readingClosed", "wiped", "carLeft"]:
					print("  ev %.1f %s %s" % [s.t - t0, e["type"], e.get("playerId", "")])
		if s.t - t0 > LIMIT:
			break
	out["secs"] = s.t - t0
	for k: StringName in shadows:
		var ts: Contract.TerminalState = shadows[k]
		out[String(k)] = String(ts.last.status) if out["end"] == "left" and ts.last != null else "void"
	if out["end"] == "left":
		var real: Contract.TerminalState = s.terminal
		out["mismatch"] = String(real.last.status) != str(out[String(real_kind)])
		out["record"] = real.record
	return out

# ---------------------------------------------------------------------------------------------
# The entries, the plan of trials, and the table (tools/contract_rates.gd writes it; tests read it).

## Trials per cycle an ON THE CLOCK entry is made from; a pooled entry takes the first POOL_PER_CYCLE of each cycle's
## (so the three cycles weigh the same). Both leave room for voids above MIN_RUNS settled trials.
const CLOCK_TRIALS := 420
const POOL_PER_CYCLE := 140

## The seed of trial `k` of a cell (plain trials, or ONE STAYS's own).
static func seed_of(place: StringName, band: String, cycle: int, k: int, stays: bool) -> String:
	return "%s:%s:%s:c%d:%d" % ["k3s" if stays else "k3", place, band, cycle, k]

## The crew size of trial `k` of band `band`.
static func size_of(band: String, k: int) -> int:
	var sizes: Array = BAND_SIZES[band]
	return int(sizes[k % sizes.size()])

## The cache key of one trial.
static func key_of(temper: StringName, place: StringName, band: String, cycle: int, k: int, stays: bool) -> String:
	return "%s|%s" % [temper, seed_of(place, band, cycle, k, stays)]

## One trial of a cell (seed, size and floor from the cell and k): the trial() result.
static func cell_trial(temper: StringName, place: StringName, band: String, cycle: int, k: int, stays: bool) -> Dictionary:
	return trial(seed_of(place, band, cycle, k, stays), depth_of(place, cycle), size_of(band, k), temper, stays)

## Every entry of the table, in order: [place, kind, band, cycle key ("" unless clock)].
static func entries() -> Array:
	var out: Array = []
	for place in Contract.PLACES:
		for kind in Contract.KINDS:
			if not Contract.prints_on(kind, place):
				continue
			for band in Contract.BANDS:
				if kind == &"clock":
					for c in Contract.CYCLES:
						out.append([place, kind, band, c])
				else:
					out.append([place, kind, band, ""])
	return out

## Whether an entry is ever measured (SECOND LOOK and ONE STAYS are never offered to a crew of one).
static func measurable(kind: StringName, band: String) -> bool:
	return not ((kind == &"second" or kind == &"stays") and band == "1")

## The trials an entry is made from, in order: [cycle, k, stays] (see CLOCK_TRIALS, POOL_PER_CYCLE).
static func entry_trials(kind: StringName, band: String, cyc: String) -> Array:
	var out: Array = []
	if not measurable(kind, band):
		return out
	if kind == &"clock":
		var c := int(cyc.substr(1))
		for k in CLOCK_TRIALS:
			out.append([c, k, false])
		return out
	for c: int in [1, 2, 3]:
		for k in POOL_PER_CYCLE:
			out.append([c, k, kind == &"stays"])
	return out

## One trial's outcome for `kind` as a letter: M made, L lost, V void, "" not in the cache.
static func letter(cache: Dictionary, temper: StringName, place: StringName, kind: StringName, band: String, cycle: int, k: int, stays: bool) -> String:
	var r: Variant = cache.get(key_of(temper, place, band, cycle, k, stays))
	if not r is Dictionary:
		return ""
	match str((r as Dictionary).get(String(kind), "")):
		"made":
			return "M"
		"lost":
			return "L"
		"void":
			return "V"
	return ""

## The 95 % Wilson interval of `made` in `runs`: [low, high].
static func wilson(made: int, runs: int) -> Array[float]:
	if runs <= 0:
		return [0.0, 1.0] as Array[float]
	var z := 1.959964
	var p := float(made) / runs
	var den := 1.0 + z * z / runs
	var mid := (p + z * z / (2.0 * runs)) / den
	var half := z * sqrt(p * (1.0 - p) / runs + z * z / (4.0 * runs * runs)) / den
	return [maxf(0.0, mid - half), minf(1.0, mid + half)] as Array[float]

## A rate as written: made / runs rounded to 4 places (the same text on every machine).
static func rate_of(made: int, runs: int) -> float:
	return snappedf(float(made) / runs, 0.0001) if runs > 0 else 0.0

## The table entry made from `cache` (the careful trials): {"measured", "rate", "runs", "made", "trials"}. Measured
## only when every trial it is made from is in the cache and at least MIN_RUNS of them settled.
static func entry_from(cache: Dictionary, place: StringName, kind: StringName, band: String, cyc: String, temper := MEASURED_TEMPER) -> Dictionary:
	var letters := ""
	var complete := measurable(kind, band)
	for tr: Array in entry_trials(kind, band, cyc):
		var l := letter(cache, temper, place, kind, band, int(tr[0]), int(tr[1]), bool(tr[2]))
		if l == "":
			complete = false
			break
		letters += l
	var made := letters.count("M")
	var runs := made + letters.count("L")
	var ok := complete and runs >= MIN_RUNS and made > 0
	if not ok:
		return {"measured": false, "rate": 0, "runs": 0}
	return {"measured": true, "rate": rate_of(made, runs), "runs": runs, "made": made, "trials": letters}

## The whole rates table from `cache`, in data/contracts.json's shape.
static func table_from(cache: Dictionary) -> Dictionary:
	var out := {}
	for e: Array in entries():
		var place: StringName = e[0]
		var kind: StringName = e[1]
		var band: String = e[2]
		var cyc: String = e[3]
		var pk: Dictionary = out.get(String(place), {})
		var bk: Dictionary = pk.get(String(kind), {})
		var en := entry_from(cache, place, kind, band, cyc)
		if cyc != "":
			var ck: Dictionary = bk.get(band, {})
			ck[cyc] = en
			bk[band] = ck
		else:
			bk[band] = en
		pk[String(kind)] = bk
		out[String(place)] = pk
	return out

## data/contracts.json's text with `data` (its "rates" one line per place, kind and band), so the file stays readable
## and two machines write the same bytes.
static func data_text(data0: Dictionary) -> String:
	var data: Dictionary = _ints(data0)
	var lines := PackedStringArray()
	lines.append("{")
	lines.append('  "version": %s,' % JSON.stringify(data.get("version", 2)))
	lines.append('  "about": %s,' % JSON.stringify(str(data.get("about", ""))))
	lines.append('  "contracts": {')
	var ck: Dictionary = data.get("contracts", {})
	var kinds := PackedStringArray()
	for k in Contract.KINDS:
		if ck.has(String(k)):
			kinds.append('    "%s": %s' % [k, JSON.stringify(ck[String(k)], "", false)])
	lines.append(",\n".join(kinds))
	lines.append("  },")
	lines.append('  "rates": {')
	var rates: Dictionary = data.get("rates", {})
	var places := PackedStringArray()
	for place in Contract.PLACES:
		if not rates.has(String(place)):
			continue
		var pk: Dictionary = rates[String(place)]
		var rows := PackedStringArray()
		for k in Contract.KINDS:
			if not pk.has(String(k)):
				continue
			var bands := PackedStringArray()
			for b in Contract.BANDS:
				bands.append('        "%s": %s' % [b, JSON.stringify(pk[String(k)].get(b, {}), "", false)])
			rows.append('      "%s": {\n%s\n      }' % [k, ",\n".join(bands)])
		places.append('    "%s": {\n%s\n    }' % [place, ",\n".join(rows)])
	lines.append(",\n".join(places))
	lines.append("  }")
	lines.append("}")
	return "\n".join(lines) + "\n"

## `v` with every whole float made an int (JSON reads numbers as floats; the file keeps 240, not 240.0).
static func _ints(v: Variant) -> Variant:
	if v is float and is_finite(v) and float(v) == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Dictionary:
		var out := {}
		for k: Variant in v:
			out[k] = _ints(v[k])
		return out
	if v is Array:
		var out: Array = []
		for x: Variant in v:
			out.append(_ints(x))
		return out
	return v

## A short fingerprint of a rates table (the sha256 of its text, first 16 hex).
static func fingerprint(rates: Dictionary) -> String:
	return data_text({"rates": rates}).sha256_text().substr(0, 16)

# ---------------------------------------------------------------------------------------------
# Whole days (the judge's worry: a credit farm).

static var _quotas := {}

## What a crew of `n` records on floor `depth` (its floor quota, as the room's run asks it), cached.
static func quota_of(n: int, depth: int) -> int:
	var key := "%d:%d" % [n, depth]
	if not _quotas.has(key):
		var s: Run.RunState = room_run("k3-quota", depth, n)[1]
		_quotas[key] = s.floor_needed
	return int(_quotas[key])

## `days` seeded days of cycle 1 for a crew of `n` (floors 1 to 5, banked at 5; on each floor the crew records its floor
## quota, the tapes it holds). The contracts are drawn and staked by sim/contract.gd as a ride would (the kinds whose
## conditions hold; lights off, as in the rooms), every kind's pay `pay` for 1 (live setting terminal.pay.<kind>, with
## no record yet, so the pay is the starting pay). `take`: every offer is taken at the largest stake and made with
## chance `rate` (a seeded draw); else none is. Returns {"mean", "low", "high" (banked), "none" (the day without), "cap"
## (the most a day may bank: what the tapes bank and terminal.net_cap of it), "offers", "taken" (a day, on average)}.
static func day_sim(n: int, pay: int, rate: float, take: bool, days: int) -> Dictionary:
	var given := {}
	for k in Contract.KINDS:
		given[StringName("terminal.pay." + String(k))] = float(pay)
	var tune := Settings.make(given)
	var total := 0.0
	var low := 1 << 30
	var high := 0
	var offers := 0
	var taken := 0
	var tapes_day := 0
	for d in range(1, 6):
		tapes_day += quota_of(n, d)
	for i in days:
		var seed := "k3day:%d:%d" % [n, i]
		var tapes := 0
		var net := 0
		for d in range(1, 6):
			tapes += quota_of(n, d)
			if d == 5 or not Deal.deals_on(d):
				continue
			var place := Places.place_at(seed, d + 1, Places.FULL)
			var kind := Contract.draw(seed, 1, d, place, {"crew": n, "lights": false, "quota": true})
			var pot := maxi(0, tapes + mini(0, net))
			if kind == &"" or Contract.least_stake(tune, pot) < 1:
				continue
			offers += 1
			if not take:
				continue
			var o := Contract.preview(tune, {}, kind, place, pot, n, d + 1)
			var stake := o.stakes[2]
			taken += 1
			var made := Rng.make_rng("%s:made:%d" % [seed, d]).next() < rate
			net += stake * (o.pay - 1) if made else -stake
		var banked := maxi(0, tapes + Contract.counted_net(tune, net, tapes))
		total += banked
		low = mini(low, banked)
		high = maxi(high, banked)
	return {"mean": total / days, "low": low, "high": high, "none": tapes_day,
		"cap": tapes_day + floori(float(tapes_day) * Contract.net_cap(tune) + 1e-9),
		"offers": float(offers) / days, "taken": float(taken) / days}

## A STAND-IN table for checks only (never shipped): every measurable entry measured from made-up letters, the made
## counts cycling over `made` (of 420 trials each, none void), so the pay rule and the day's cap can be exercised
## while nothing real is measured.
static func synthetic_table(made: Array = [9, 40, 77, 133, 180]) -> Dictionary:
	var cache := {}
	var i := 0
	for e: Array in entries():
		if not measurable(e[1], e[2]):
			continue
		var trials := entry_trials(e[1], e[2], e[3])
		var m := int(made[i % made.size()])
		i += 1
		for j in trials.size():
			var tr: Array = trials[j]
			var key := key_of(MEASURED_TEMPER, e[0], e[2], int(tr[0]), int(tr[1]), bool(tr[2]))
			var r: Dictionary = cache.get(key, {"key": key})
			r[String(e[1])] = "made" if j * m / trials.size() != (j + 1) * m / trials.size() else "lost"
			cache[key] = r
	return table_from(cache)
