# QB1: how many minutes a floor takes to pay. Not a test file: the bots and the bench behind tests/prop_floor_pay.gd.
#
# One PLAY: a crew of bots plays one floor of a run made as the home server makes it (server/room.gd _start through
# tests/contract_bench.gd room_run, then the extras of server/run-on-host.sh: the second Clinic layout, the breakers,
# the standpipes, the two-view lock, the playthings, the second Annex layout; without the badge doors, see LEFT_OUT; with fair_pay unless `fair`
# is false), every live setting at today's value unless `tuning` is given. The clock starts as the doors open and stops when the floor's amount is met, when nobody is left, or after LIMIT seconds.
#
# FLOORS: "clinic" and "clinic2" (its two layouts; the seed is searched for one that draws it), "annex", "playroom",
# "arboretum", "ward" (stepped by the real host: net/host.gd _step_ward_review, crewed by sim/ward/bots.gd).
#
# WAYS to play:
#   safe     never does what the pay asks for: looks at the Orderly the whole time; stays in one group on the Annex;
#            hides and makes no noise in the Playroom; only creeps in the Arboretum. (None on the Ward.)
#   careful  what the floor teaches. Clinic: turn your back, look at it within 3 m, back off to 5.5 m. Annex: one goes
#            round a corner alone, the others step in as it is on them (1.2 m). Playroom: one makes a noise and gets
#            back in, everybody sits back. Arboretum: one whistles from cover, everybody stands 5 m from the place.
#            Ward: the "sensible" crew of sim/ward/bots.gd (lure him, record the climb from the gallery, half of them
#            record from an entry corner). Those bots were taught in empty houses, not in the furnished homes played now.
#   search   the Annex: the same, and until it comes everybody goes through the drawers round their own post, so the one
#            round the corner and the others work two rooms at once; whoever it runs at calls the others in time. What the drawers give ("found") never counts for the floor's amount.
#   bold     takes the risk the pay asks for. Clinic: 2 m and 3.5 m. Annex: everyone goes alone, records until it is
#            2.2 m off, then runs. Playroom: everybody leans to the gap. Arboretum: 3 m from the place, so it leans to
#            them. Ward: the "expert" crew (everybody records inside).
#   hide     (the Ward only) from inside the furnished homes' hiding places: see _ward_hide.
#   apart    (the Ward only) the same, everybody in a house of their own.
#   trick    Annex: one waits in the middle of the longest straight, walks off down it with the instrument up and runs
#            at its end, while the rest wait in the lift. Arboretum: 2.1 m from the place. (Nowhere else.)
#
# WHERE THE BOTS KNOW MORE THAN A PLAYER WOULD
#   - they find their way as if they had walked the floor before (every bot crew of these tests does);
#   - they judge a distance exactly, which matters only at 2.1 m from the Groundskeeper;
#   - on the Annex a pair of spots out of sight of each other is found from the plan, not by looking round;
#   - whoever hears the resident (within its own hearing distance) knows which way to walk to it.
# They do not know: what the resident will do next, where it goes when it is out of hearing, or the seed's draws.
# Nobody uses an item or works a danger's puzzle, and only the search way opens drawers: this is what the instrument alone
# pays. With `envelope` the floor's puzzle (the breakers, the standpipes, the lock, the counterweight), where this run has it
# here, has been solved after ENVELOPE_AT seconds by nobody in particular, and pays what it pays.
extends RefCounted

const CB = preload("res://tests/contract_bench.gd")
const QN = preload("res://tests/prop_quota_net.gd")
const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const Clinic = preload("res://sim/clinic.gd")
const Floor = preload("res://sim/floor.gd")
const Follow = preload("res://sim/follow.gd")
const Move = preload("res://sim/move.gd")
const Bot = preload("res://sim/bot.gd")
const Entity = preload("res://sim/entity.gd")
const Instr = preload("res://sim/instrument.gd")
const Lonely = preload("res://sim/lonely.gd")
const Hearing = preload("res://sim/hearing.gd")
const Noises = preload("res://sim/noise.gd")
const Seek = preload("res://sim/seek.gd")
const Playroom = preload("res://sim/playroom.gd")
const Stamina = preload("res://sim/stamina.gd")
const Settings = preload("res://sim/settings.gd")
const Dangers = preload("res://sim/dangers.gd")
const M = preload("res://sim/jsmath.gd")
const HostRules = preload("res://net/host_rules.gd")
const Host = preload("res://net/host.gd")
const Room = preload("res://server/room.gd")
const WsServer = preload("res://net/ws_server.gd")
const Ward = preload("res://sim/ward/state.gd")
const WB = preload("res://sim/ward/bots.gd")

const DT := 0.05
const LIMIT := 900.0
## The "safe" way is watched for this long: it earns nothing by the rules, however long it goes on.
const SAFE_LIMIT := 300.0
const FLOORS: Array[String] = ["clinic", "clinic2", "annex", "playroom", "arboretum", "ward"]
const DEPTH := {"clinic": 1, "clinic2": 1, "annex": 3, "playroom": 4, "arboretum": 5, "ward": 6}
const WAYS := {
	"clinic": ["safe", "careful", "bold"],
	"clinic2": ["safe", "careful", "bold"],
	"annex": ["safe", "careful", "search", "bold", "trick"],
	"playroom": ["safe", "careful", "bold"],
	"arboretum": ["safe", "careful", "bold", "trick"],
	"ward": ["apart", "careful", "bold", "hide"],
}

## The bots' distances (metres).
const READ_FAR := 7.0
const READ_BACK_SPEED := 1.5
const STEP_IN := 1.2
const GARDEN_STAND := {"careful": 5.0, "bold": 3.0, "trick": 2.1}
## How far off it is when they whistle [nearest, farthest]: the careful whistler needs the time to creep out of its lean.
const WHISTLE := {"careful": [15.0, 17.5], "bold": [13.0, 16.5], "trick": [11.0, 16.0]}

# ---------------------------------------------------------------------------------------------
# The run.

## The dangers the home server adds to the shipped ones (server/run-on-host.sh).
const HOST_EXTRAS: Array[StringName] = [&"breakers", &"counterweight", &"lens_lock", &"playthings", &"standpipes"]
## The one danger left out: no bot here knows how to pass a badge door, and on some floors they are most of the time a
## tick takes (measured: 7 of 8 ms).
const LEFT_OUT := &"badge_doors"
## PAY2 (sim/run.gd fair_pay) on or off, and whether the floor's puzzle has been solved after ENVELOPE_AT seconds.
static var fair := true
static var envelope := false
## The Annex's second layout among its floors, as the home server has it.
static var annex2 := true
const ENVELOPE_AT := 240.0
## The first play a table counts (a long table in parts).
static var first_play := 0
## Called every tick with (the crew, the run), to look into one play.
static var watch := Callable()
const PUZZLES: Array[StringName] = [&"breakers", &"counterweight", &"lens_lock", &"standpipes"]

## [rules, first state] of a run as the home server starts one, on floor `depth` with `n` players.
static func home_run(seed: String, depth: int, n: int, tuning: Dictionary = {}) -> Array:
	var made := CB.room_run(seed, depth, n)
	var rules: HostRules = made[0]
	if not rules.with_skeletons:
		rules.with_skeletons = true
		rules.deck = Places.with_skeletons(rules.deck)
	if annex2:
		rules.with_annex2 = true
		rules.deck = Places.with_annex2(rules.deck)
	for k in HOST_EXTRAS:
		if not rules.dangers.has(k):
			rules.dangers.append(k)
	rules.dangers.erase(LEFT_OUT)
	Dangers.sort_names(rules.dangers)
	rules.add_engine_solid()
	rules.fair_pay = fair
	var ids: Array[String] = []
	for i in n:
		ids.append("p%d" % i)
	var s := rules.prepare(Run.create_run(seed, ids))
	if not tuning.is_empty():
		s = Run.with_tuning(s, tuning)
		Run._new_quota_floor(s, s.players)
	return [rules, s]

## The k-th seed of a floor ("clinic" and "clinic2" take only seeds that draw their layout).
static func seed_of(place: String, k: int) -> String:
	if not place.begins_with("clinic"):
		return "qb1:%s:%d" % [place, k]
	var want := place == "clinic2"
	var i := 0
	var found := -1
	while true:
		var sd := "qb1:clinic:%d" % i
		if (Clinic.skeleton_for(sd, 1) != Clinic.RING) == want:
			found += 1
			if found == k:
				return sd
		i += 1
	return ""

# ---------------------------------------------------------------------------------------------
# The crew.

class P extends CB.Mind:
	var mode := "approach"
	var watched := 0.0
	var o_ref: Move.Body = null
	var still_for := 0.0
	var route: Follow.PathWalk = null
	var route_to := -1
	var route_k: Move.Body = null
	var route_wait := 0.0
	var back_till := 0.0
	var spot: Move.Body = null
	var hide: Playroom.Hide = null
	var flip := 1.0
	var kiting := false
	var dir := Vector2i.ZERO
	## Seconds held up on the straight way, and how much longer they go round by the cells instead.
	var jam := 0.0
	var around := 0.0
	## The search way: the drawer they are at (-1: none), and the last one they gave up on until when.
	var piece := -1
	var piece_since := 0.0
	var given_up := {}

class Crew:
	var way := "careful"
	var place := ""
	var n := 1
	var minds := {}
	var rng := RandomNumberGenerator.new()
	## The player whose turn it is (the bait, the one who makes the noise, the whistler).
	var lead := 0
	var stage := ""
	var since := 0.0
	var wait := 0.0
	var held := 0.0
	## The Arboretum: how near it they dare to creep past (nearer once they have found no way out for a while).
	var off := 3.8
	## Who finds the next place to whistle; somebody else once this one is boxed in.
	var guide := 0
	var at: Move.Body = null
	var guard: Move.Body = null
	var called := false
	## Somebody said "look at it" (Clinic) on the last tick.
	var look := false
	var look_next := false
	## Hunts, chases or comings seen; leans.
	var acts := 0
	var leans := 0

static func _mind(c: Crew, s: Run.RunState, p: Run.RunPlayer, k: int) -> P:
	var m: P = c.minds.get(p.id)
	if m == null:
		m = P.new()
		m.id = p.id
		m.number = k
		m.stamina = Stamina.fresh_stamina(Run.sprint_seconds(s, p.id))
		c.minds[p.id] = m
	m.body = p.body
	return m

static func _flat(a: Move.Body, b: Move.Body) -> float:
	return M.hypot2(a.x - b.x, a.z - b.z)

static func _gap(a: Move.Body, b: Move.Body) -> float:
	return _flat(a, b) if a.level == b.level else INF

static func _cell_body(s: Run.RunState, c: Floor.Pos) -> Move.Body:
	return Move.body_at_cell(s.plan, c)

## Everyone on their feet, in order.
static func _up(s: Run.RunState) -> Array[Run.RunPlayer]:
	var out: Array[Run.RunPlayer] = []
	for p in s.players:
		if p.status == &"ok":
			out.append(p)
	return out

static func _leader(c: Crew, s: Run.RunState) -> String:
	var up := _up(s)
	return up[c.lead % up.size()].id if not up.is_empty() else ""

## Walks (creeps, sprints) to `to`; true once there.
static func _go(s: Run.RunState, m: P, to: Move.Body, gait: StringName, dt: float, cap := INF) -> bool:
	if m.body.level == to.level and _flat(m.body, to) <= 0.08:
		return true
	var speed := Stamina.speed_for(gait, cap)
	var here := Move.cell_of(s.plan, m.body)
	var goal := Move.cell_of(s.plan, to)
	m.around = maxf(m.around - dt, 0.0)
	if here.equals(goal) or (m.around <= 0.0 and here.level == goal.level and _flat(m.body, to) < 2.5 and Hearing.clear_line(s.plan, here.level, m.body.x, m.body.z, to.x, to.z)):
		var was := m.body
		CB._step_toward(s, m, to.x, to.z, speed * dt)
		m.jam = m.jam + dt if _flat(was, m.body) < 0.005 else 0.0
		if m.jam > 0.5:
			m.jam = 0.0
			m.around = 6.0
		return _flat(m.body, to) <= 0.08
	if m.walk != null and m.dest == Floor.pos_index(s.plan, goal) and Follow.path_done(s.plan, m.walk, m.body):
		m.walk = null
	CB._walk_to(s, m, goal, dt, speed)
	return false

## The gait it really had: `want` ("sprint" is spent from the tank).
static func _gait(s: Run.RunState, m: P, start: Move.Body, want: StringName, dt: float, cap := INF) -> StringName:
	var moved := M.hypot2(m.body.x - start.x, m.body.z - start.z)
	if want == &"creep":
		m.stamina = Stamina.step_stamina(m.stamina, &"creep", moved / dt, dt)
		return &"creep"
	return CB._gait(s, m, want == &"sprint", moved, dt, cap)

static func _fast(m: P) -> StringName:
	return Stamina.gait_for(m.stamina, true, false, true, INF)

## The inputs of the whole crew this tick.
static func inputs(c: Crew, s: Run.RunState, dt: float) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	CB._solids = Run.solids_in(s)
	CB._open = Run.doors_open(s)
	c.look = c.look_next
	c.look_next = false
	var enough := _enough(s)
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
		var gait := &"walk"
		if not (s.phase in [&"arriving", &"riding"]):
			gait = _decide(c, s, p, m, inp, dt)
		if enough:
			inp.raised = false
		inp.body = m.body
		inp.yaw = m.yaw
		inp.pitch = m.pitch
		inp.gait = gait
		out.append(inp)
	return out

## Whether what the crew has open now, with what it has closed, makes the floor's amount: then they lower their
## instruments, which closes the readings (a reading counts for the floor as it closes).
static func _enough(s: Run.RunState) -> bool:
	var open := 0.0
	for cm in s.crew.members:
		# One shorter than the shortest that counts would be thrown away.
		if cm.instrument.current != null and cm.instrument.current.duration >= Instr.READING_MIN_TIME + DT:
			open += cm.instrument.current.value
	return open > 0.0 and s.floor_earned + open * Run.pay_multiplier(s) >= float(s.floor_needed) + 1.0

## The nearest one on their feet to a downed crewmate goes and holds F (never while the resident is within 6 m of
## them), whatever the way of playing.
static func _hurt_of(s: Run.RunState, p: Run.RunPlayer) -> Run.RunPlayer:
	var h := CB._down_to_heal(s, p)
	if h == null:
		return null
	for q in _up(s):
		if q.id != p.id and _gap(q.body, h.body) < _gap(p.body, h.body) - 1e-6:
			return null
	return h

static func _decide(c: Crew, s: Run.RunState, p: Run.RunPlayer, m: P, inp: Run.PlayerInput, dt: float) -> StringName:
	var start := m.body
	if Run.in_car(s.car, m.body) and c.place == "annex" and c.way == "trick" and p.id != _leader(c, s):
		# The rest wait in the lift, where nothing can take them.
		return _gait(s, m, start, &"walk", dt)
	if Run.in_car(s.car, m.body):
		CB._step_toward_body(s, m, Run.car_body(s.car, -0.9, 0.5 * (float(m.number % 3) - 1.0)), dt * Stamina.WALK_SPEED)
		return _gait(s, m, start, &"walk", dt)
	var hidden := s.seek != null and Seek.player_of(s.seek, p.id) != null and Seek.player_of(s.seek, p.id).phase != &"out"
	var hurt := _hurt_of(s, p) if not hidden else null
	var quiet := c.place == "arboretum"
	if quiet and hurt != null and s.garden != null:
		# Getting somebody up is heard from 6 m: they wait until it has gone, or whistle it away with the next one.
		var keeper: Hearing.Keeper = (s.garden as Run.GardenFloor).keeper
		if keeper.mode != &"listening" or _flat(keeper.body, hurt.body) < 6.5:
			hurt = null
	if hurt != null:
		if _flat(hurt.body, m.body) <= Run.HEAL_REACH - 0.3 and hurt.body.level == m.body.level:
			inp.use = true
			CB._aim(m, hurt.body)
			return _gait(s, m, start, &"walk", dt)
		if quiet and s.garden != null:
			_creep(c, s, m, hurt.body, (s.garden as Run.GardenFloor).keeper.body, dt)
			return _gait(s, m, start, &"creep", dt)
		_go(s, m, hurt.body, &"creep" if quiet else &"walk", dt)
		return _gait(s, m, start, &"creep" if quiet else &"walk", dt)
	match c.place:
		"clinic", "clinic2":
			return _clinic(c, s, m, inp, dt)
		"annex":
			return _annex(c, s, p, m, inp, dt)
		"playroom":
			return _playroom(c, s, p, m, inp, dt)
		"arboretum":
			return _garden(c, s, p, m, inp, dt)
	return &"walk"

## Wanders (sim/bot.gd's own walk).
static func _scout(s: Run.RunState, m: P, dt: float, cap: float) -> void:
	if m.scout == null:
		m.scout = Bot.create_bot(s.plan, m.id, "%s/%d/%s" % [s.seed, s.depth, m.id], -1.0, false, Move.cell_of(s.plan, m.body))
	m.scout.body = m.body
	Bot.step_bot(s.plan, m.scout, dt, null, cap, CB._solids)
	m.body = m.scout.body
	m.yaw = m.scout.yaw
	m.pitch = m.scout.pitch

# ---------------------------------------------------------------------------------------------
# The Clinic: the reading player of tests/prop_quota_net.gd (Reader), with its two distances given, and a crew that
# looks together when one of them says so (three or more must: two watchers hold it).

static func _clinic(c: Crew, s: Run.RunState, m: P, inp: Run.PlayerInput, dt: float) -> StringName:
	var start := m.body
	var near := 3.0 if c.way != "bold" else 2.0
	var back := 5.5 if c.way != "bold" else 3.5
	var res: Entity.OrderlyState = Run.nearest_orderly(s, m.body)
	var o := res.body
	var d := _gap(m.body, o)
	var heard := false
	for q in _up(s):
		heard = heard or _flat(q.body, o) <= Entity.HEAR_RANGE
	if not heard:
		_scout(s, m, dt, Stamina.WALK_SPEED)
		return _gait(s, m, start, &"walk", dt, Stamina.WALK_SPEED)
	if c.way == "safe":
		# Walks up to 6 m, and then never takes its eyes off it.
		if d > 6.0:
			_go(s, m, o, &"walk", dt)
		if d < 20.0:
			CB._aim(m, o)
		inp.raised = d < Instr.RECORD_RANGE
		return _gait(s, m, start, &"walk", dt, Stamina.WALK_SPEED)
	inp.raised = true
	var cap := Instr.RAISED_SPEED_CAP
	if m.o_ref == null or _flat(o, m.o_ref) > 1.0 or o.level != m.o_ref.level:
		m.o_ref = o
		m.still_for = 0.0
	else:
		m.still_for += dt
	if m.mode != "move" and m.still_for >= 12.0:
		m.still_for = 0.0
		m.mode = "move"
		m.route = Follow.start_path_walk(Floor.find_path(s.plan, Move.cell_of(s.plan, m.body), QN.Reader.away_cell(s.plan, m.body, o)))
	if m.mode == "move" and (m.route == null or Follow.path_done(s.plan, m.route, m.body)):
		m.mode = "record"
	if m.mode != "move":
		if d > READ_FAR:
			m.mode = "approach"
		elif m.mode == "approach":
			m.mode = "record"
		if m.mode == "record" and d <= near:
			m.mode = "watch"
			m.watched = 0.0
		elif m.mode == "watch" and m.watched >= 2.0 and d >= back:
			m.mode = "record"
		elif m.mode == "watch" and m.watched >= 4.0:
			m.mode = "move"
			m.route = Follow.start_path_walk(Floor.find_path(s.plan, Move.cell_of(s.plan, m.body), QN.Reader.away_cell(s.plan, m.body, o)))
	var away := Entity.yaw_toward(o.x - m.body.x, o.z - m.body.z) + PI
	match m.mode:
		"approach":
			inp.raised = d <= Instr.RECORD_RANGE
			cap = Instr.RAISED_SPEED_CAP if inp.raised else Stamina.WALK_SPEED
			_go(s, m, o, &"walk", dt, cap)
			m.pitch = 0.0
		"move":
			m.body = Follow.step_path_walk(s.plan, m.route, m.body, cap * dt, Bot.BOT_RADIUS, CB._solids)
			CB._aim(m, o)
			c.look_next = true
		"watch":
			m.watched += dt
			if d < back:
				var st := Vector2(m.body.x - o.x, m.body.z - o.z).normalized() * READ_BACK_SPEED * dt
				m.body = CB._move(s, m.body, st.x, st.y)
			CB._aim(m, o)
			c.look_next = true
		_:
			m.yaw = away
			m.pitch = 0.0
	if c.look and d < 14.0:
		CB._aim(m, o)
	return _gait(s, m, start, &"walk", dt, cap)

# ---------------------------------------------------------------------------------------------
# The Annex.

## Two spots out of company of each other, a short walk apart: [where the others wait, where the bait stands].
static func _apart(c: Crew, s: Run.RunState, from: Move.Body) -> Array:
	var near := Floor.distances_from(s.plan, Move.cell_of(s.plan, from))
	var cells: PackedInt32Array = PackedInt32Array()
	for i in near.size():
		if near[i] >= 2 and near[i] <= 12:
			cells.append(i)
	var best: Array = []
	var best_steps := 99
	for _k in 20:
		if cells.is_empty():
			break
		var g := Floor.pos_from_index(s.plan, cells[c.rng.randi_range(0, cells.size() - 1)])
		var gb := _cell_body(s, g)
		var steps := Floor.distances_from(s.plan, g)
		for i in steps.size():
			if steps[i] < 5 or steps[i] >= best_steps or steps[i] > 9:
				continue
			var b := Floor.pos_from_index(s.plan, i)
			var bb := _cell_body(s, b)
			if b.level != g.level or _flat(gb, bb) < 8.6 or not _alone(s, gb, bb):
				continue
			best = [gb, bb]
			best_steps = steps[i]
		if best_steps <= 5:
			break
	return best

static func _alone(s: Run.RunState, a: Move.Body, b: Move.Body) -> bool:
	return not Lonely.company(s.plan, Lonely.Person.make("a", a, Bot.BOT_EYE, true), Lonely.Person.make("b", b, Bot.BOT_EYE, true))

static func _annex(c: Crew, s: Run.RunState, p: Run.RunPlayer, m: P, inp: Run.PlayerInput, dt: float) -> StringName:
	var start := m.body
	var o := s.orderly.body
	var d := _gap(m.body, o)
	# Whom it runs at is plain to see for the one it runs at, who says so.
	var prey := str(s.orderly.lonely_target) if s.orderly.lonely_phase == &"chase" and s.orderly.lonely_target != null else ""
	var up := _up(s)
	if c.way == "safe":
		# One group: the first walks, the rest keep at their back.
		inp.raised = true
		if p.id == up[0].id:
			var slow := false
			for q in up:
				slow = slow or _gap(q.body, m.body) > 4.0
			if not slow:
				_scout(s, m, dt, Instr.RAISED_SPEED_CAP)
		elif _gap(m.body, up[0].body) > 1.5:
			_go(s, m, up[0].body, &"walk", dt, Instr.RAISED_SPEED_CAP)
		return _gait(s, m, start, &"walk", dt, Instr.RAISED_SPEED_CAP)
	if c.way == "trick":
		return _straight(c, s, p, m, inp, dt, prey)
	if c.way == "bold" or up.size() == 1:
		var drop := 2.2 if c.way == "bold" else 3.0
		var again := 6.0 if c.way == "bold" else 5.0
		if prey != p.id:
			m.kiting = false
			_scout(s, m, dt, Stamina.WALK_SPEED)
			return _gait(s, m, start, &"walk", dt, Stamina.WALK_SPEED)
		if d <= drop:
			m.kiting = true
		elif d >= again:
			m.kiting = false
		if not m.kiting:
			# Stands and records it coming.
			inp.raised = true
			CB._aim(m, o)
			return _gait(s, m, start, &"walk", dt, Instr.RAISED_SPEED_CAP)
		if m.panic_goal == null or Move.cell_of(s.plan, m.body).equals(m.panic_goal) or s.t >= m.panic_until:
			m.panic_goal = Bot.flee_goal(s.plan, m.body, o, true)
			m.panic_until = s.t + 4.0
		var g := _fast(m)
		if m.panic_goal != null:
			_go(s, m, _cell_body(s, m.panic_goal), g, dt)
		return _gait(s, m, start, g, dt)
	# Careful: one round the corner, the rest step in.
	if c.stage == "" or (c.stage != "pair" and prey == ""):
		c.called = false
		var pair: Array = []
		if s.t >= c.wait:
			pair = _apart(c, s, up[0].body)
			c.wait = s.t + 2.0
		if pair.is_empty():
			if p.id == up[0].id:
				_scout(s, m, dt, Stamina.WALK_SPEED)
			elif _gap(m.body, up[0].body) > 2.0:
				_go(s, m, up[0].body, &"walk", dt)
			c.stage = ""
			return _gait(s, m, start, &"walk", dt, Stamina.WALK_SPEED)
		c.stage = "pair"
		c.since = s.t
		c.lead += 1
		c.guard = pair[0]
		c.at = pair[1]
	if prey != "":
		c.stage = "chase"
		if prey == p.id:
			inp.raised = true
			CB._aim(m, o)
			if d <= STEP_IN or (c.way == "search" and d <= _call_at(m, up)):
				c.called = true
			if c.called:
				var friend: Move.Body = null
				for q in up:
					if q.id != p.id and (friend == null or _gap(q.body, m.body) < _gap(friend, m.body)):
						friend = q.body
				if friend != null:
					_go(s, m, friend, &"walk", dt, Instr.RAISED_SPEED_CAP)
			return _gait(s, m, start, &"walk", dt, Instr.RAISED_SPEED_CAP)
		if c.called:
			var g2 := _fast(m)
			for q in up:
				if q.id == prey:
					_go(s, m, q.body, g2, dt)
			return _gait(s, m, start, g2, dt)
		if c.way == "search" and _drawers(c, s, p, m, inp, dt, up):
			return _gait(s, m, start, &"walk", dt)
		_go(s, m, c.guard, &"walk", dt)
		return _gait(s, m, start, &"walk", dt)
	if c.way == "search" and _drawers(c, s, p, m, inp, dt, up):
		return _gait(s, m, start, &"walk", dt)
	# Nothing came for 40 s: another corner.
	if s.t - c.since > 40.0:
		c.stage = ""
	var mine: Move.Body = c.at if p.id == _leader(c, s) else c.guard
	inp.raised = _go(s, m, mine, &"walk", dt)
	return _gait(s, m, start, &"walk", dt, Stamina.WALK_SPEED)

## Where to stand before a drawer, and which way to face (tests/prop_search.gd stand).
static func _before(p: Run.Findables.Furniture.Piece) -> Array:
	var inward := -Run.Findables.Furniture.dir_vec(p.wall) if p.wall != &"" else Run.Findables.Furniture.dir_vec(p.facing)
	var ext := p.foot.size.x / 2 if inward.x != 0 else p.foot.size.y / 2
	var at := p.foot.position + p.foot.size / 2 + inward * (ext + 45)
	var body := Move.Body.make(at.x / 100.0, at.y / 100.0, p.level, Move.LEVEL_HEIGHT if p.level == 1 else 0.0)
	return [body, Entity.yaw_toward(p.x / 100.0 - body.x, p.y / 100.0 - body.z)]

## How far from their post (the corner, or where the others wait) they go for a drawer.
const NEAR_STEPS := 6

## How near it may come before the one it runs at calls: it comes at 3.9 m/s, they meet at a sprint and a walk with the
## instrument up, and 8 m is company.
static func _call_at(m: P, up: Array[Run.RunPlayer]) -> float:
	var far := INF
	for q in up:
		if q.body != m.body:
			var g := _gap(q.body, m.body)
			if g > 0.0:
				far = minf(far, g)
	return STEP_IN + 3.9 * maxf(0.0, far - 8.0) / 7.2 if is_finite(far) else 6.0

## The search way: goes through the drawers round their own post, one after another. False: none left there.
static func _drawers(c: Crew, s: Run.RunState, p: Run.RunPlayer, m: P, inp: Run.PlayerInput, dt: float, up: Array[Run.RunPlayer]) -> bool:
	var ff: Run.Findables.FindFloor = s.find
	if ff == null:
		return false
	if ff.searches.has(p.id):
		inp.search = true
		return true
	if m.piece >= 0 and (ff.opened.has(m.piece) or s.t - m.piece_since > 25.0):
		if not ff.opened.has(m.piece):
			m.given_up[m.piece] = true
		m.piece = -1
		return true
	if m.piece < 0:
		var taken := {}
		for q in up:
			var qm: P = c.minds.get(q.id)
			if qm != null and qm.piece >= 0:
				taken[qm.piece] = true
		var post: Move.Body = c.at if p.id == _leader(c, s) else c.guard
		var mine := Floor.distances_from(s.plan, Move.cell_of(s.plan, m.body))
		var round_it := Floor.distances_from(s.plan, Move.cell_of(s.plan, post))
		var best := 9999
		for pc in ff.pieces:
			if ff.opened.has(pc.id) or taken.has(pc.id) or m.given_up.has(pc.id):
				continue
			var cell := Floor.pos_index(s.plan, Move.cell_of(s.plan, _before(pc)[0]))
			if mine[cell] >= 0 and round_it[cell] <= NEAR_STEPS and mine[cell] < best:
				best = mine[cell]
				m.piece = pc.id
				m.piece_since = s.t
		if m.piece < 0:
			return false
	var spot := _before(ff.by_id[m.piece])
	if _go(s, m, spot[0], &"walk", dt) or (_flat(m.body, spot[0]) < 0.4 and m.jam > 0.3):
		m.yaw = spot[1]
		inp.search = true
	return true

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Walkable cells ahead of `c` in direction `d`.
static func _run_of(plan: Floor.FloorPlan, c: Floor.Pos, d: Vector2i) -> int:
	var n := 0
	while Floor.is_walkable(plan, c.level, c.x + d.x * (n + 1), c.y + d.y * (n + 1)):
		n += 1
	return n

## The middle of the longest straight on the lift's level.
static func _long_middle(plan: Floor.FloorPlan) -> Floor.Pos:
	var best: Floor.Pos = plan.landing
	var most := -1
	for i in Floor.distances_from(plan, plan.landing).size():
		var c := Floor.pos_from_index(plan, i)
		if not Floor.is_walkable(plan, c.level, c.x, c.y):
			continue
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var both := mini(_run_of(plan, c, d), _run_of(plan, c, -d))
			if both > most:
				most = both
				best = c
	return best

## The one with the instrument; the rest wait in the lift, out of company.
static func _straight(c: Crew, s: Run.RunState, p: Run.RunPlayer, m: P, inp: Run.PlayerInput, dt: float, prey: String) -> StringName:
	var start := m.body
	if c.at == null:
		c.at = _cell_body(s, _long_middle(s.plan))
	if p.id != _leader(c, s):
		_go(s, m, _cell_body(s, s.plan.landing), &"walk", dt)
		return _gait(s, m, start, &"walk", dt)
	if prey != p.id:
		m.dir = Vector2i.ZERO
		m.kiting = false
		m.mode = "approach"
		_go(s, m, c.at, &"walk", dt)
		return _gait(s, m, start, &"walk", dt)
	var here := Move.cell_of(s.plan, m.body)
	var o := s.orderly.body
	if m.mode == "run":
		# The straight is used up: the instrument down, and off as fast as they can.
		if m.panic_goal == null or here.equals(m.panic_goal) or s.t >= m.panic_until:
			m.panic_goal = Bot.flee_goal(s.plan, m.body, o, true)
			m.panic_until = s.t + 4.0
		var g := _fast(m)
		if m.panic_goal != null:
			_go(s, m, _cell_body(s, m.panic_goal), g, dt)
		return _gait(s, m, start, g, dt)
	inp.raised = true
	if not m.kiting and _gap(m.body, o) > 2.8:
		# Stands till it is close, so none of the straight is wasted.
		CB._aim(m, o)
		return _gait(s, m, start, &"walk", dt, Instr.RAISED_SPEED_CAP)
	m.kiting = true
	if m.dir != Vector2i.ZERO and not Floor.is_walkable(s.plan, here.level, here.x + m.dir.x, here.y + m.dir.y):
		m.mode = "run"
		m.panic_goal = null
	if m.dir == Vector2i.ZERO:
		var to_it := Vector2(o.x - m.body.x, o.z - m.body.z).normalized()
		var most := 0
		m.dir = Vector2i.ZERO
		for d2 in DIRS:
			if Vector2(d2).dot(to_it) > 0.5:
				continue
			var r := _run_of(s.plan, here, d2)
			if r > most:
				most = r
				m.dir = d2
	if m.dir != Vector2i.ZERO:
		var next := _cell_body(s, Floor.Pos.make(here.level, here.x + m.dir.x, here.y + m.dir.y))
		CB._step_toward_body(s, m, next, Instr.RAISED_SPEED_CAP * dt)
	return _gait(s, m, start, &"walk", dt, Instr.RAISED_SPEED_CAP)

# ---------------------------------------------------------------------------------------------
# The Playroom.

## Each player's hide: one of the nearest to the lift, no two in one.
static func _pick_hides(c: Crew, s: Run.RunState) -> void:
	var steps := Floor.distances_from(s.plan, s.plan.landing)
	var list: Array = []
	for h in Playroom.hides(s.plan, s.plan.seed):
		var f := Seek.hide_front_body(s.plan, h)
		var st := steps[Floor.pos_index(s.plan, Move.cell_of(s.plan, f))]
		if h.level == s.plan.landing.level and st >= 0:
			list.append([st, h])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and (a[1] as Playroom.Hide).id < (b[1] as Playroom.Hide).id))
	list = list.slice(0, maxi(6, 2 * c.n + 2))
	for p in s.players:
		var m: P = c.minds.get(p.id)
		if m != null and m.hide == null and not list.is_empty():
			m.hide = (list.pop_at(c.rng.randi_range(0, list.size() - 1)) as Array)[1]

static func _playroom(c: Crew, s: Run.RunState, p: Run.RunPlayer, m: P, inp: Run.PlayerInput, dt: float) -> StringName:
	var start := m.body
	if s.seek == null:
		return &"walk"
	var ss: Seek.SeekState = s.seek
	var sp := Seek.player_of(ss, p.id)
	if m.hide == null:
		_pick_hides(c, s)
	if sp == null or m.hide == null:
		return &"walk"
	var seeking := ss.counting and Seek.phase_of(ss) == &"seek"
	inp.raised = true
	var mine := p.id == _leader(c, s) and c.way != "safe"
	var d := _gap(m.body, ss.minder.body)
	var seated := not Seek.seated_ids(ss).is_empty()
	if sp.phase == &"entering" or sp.phase == &"leaving":
		return _gait(s, m, start, &"creep", dt)
	if sp.phase == &"inside":
		inp.peek = c.way == "bold" and seeking
		if mine and not ss.counting and s.t >= ss.calm_until and d > 5.0:
			var ready := true
			for q in _up(s):
				var qp := Seek.player_of(ss, q.id)
				ready = ready and (q.id == p.id or (qp != null and qp.phase == &"inside"))
			if ready or s.t - c.since > 45.0:
				inp.hide_use = true
				c.since = s.t
		return _gait(s, m, start, &"creep", dt)
	inp.raised = false
	if mine and not ss.counting and s.t - c.since < 60.0 and c.stage == "out":
		# First whoever sits at the party table, then the noise.
		if seated:
			for sid in Seek.seated_ids(ss):
				var seat: Playroom.Seat = ss.floor.seats[Seek.player_of(ss, sid).seat]
				var sb := Seek.point_body(s.plan, seat.at, seat.level)
				if _gap(m.body, sb) > Seek.FETCH_REACH - 0.3:
					_go(s, m, sb, &"walk", dt)
				else:
					inp.use = true
				break
			return _gait(s, m, start, &"walk", dt)
		if s.t >= ss.calm_until and d > 4.0:
			m.flip = -m.flip if c.rng.randf() < 0.1 else m.flip
			var g := _fast(m)
			var was := m.body
			m.body = CB._move(s, m.body, m.flip * Stamina.speed_for(g) * dt, 0.0)
			if _flat(was, m.body) < 0.02:
				m.flip = -m.flip
			return _gait(s, m, start, g, dt)
	# Back to the hide, and in.
	var front := Seek.hide_front_body(s.plan, m.hide)
	var hurry := ss.counting and _flat(m.body, front) > 12.0
	var g3 := _fast(m) if hurry and not seeking else &"walk"
	if _go(s, m, front, g3, dt):
		inp.hide_use = true
	return _gait(s, m, start, g3, dt)

# ---------------------------------------------------------------------------------------------
# The Arboretum.

## The quiet ways from `from`: every open cell that can be reached without coming within `dare` metres of it (from nearer than
## that, only by leading away from it): [steps to each cell (-1: none), the cell before it].
static func _quiet(s: Run.RunState, from: Move.Body, k: Move.Body, dare: float) -> Array:
	var steps := Floor.distances_from(s.plan, Move.cell_of(s.plan, from))
	var before := steps.duplicate()
	for i in steps.size():
		steps[i] = -1
		before[i] = -1
	var first := Floor.pos_index(s.plan, Move.cell_of(s.plan, from))
	steps[first] = 0
	var line: Array[int] = [first]
	var at := 0
	while at < line.size():
		var i := line[at]
		at += 1
		var c := Floor.pos_from_index(s.plan, i)
		var here := _flat(from if i == first else _cell_body(s, c), k)
		for d in DIRS:
			if not Floor.is_walkable(s.plan, c.level, c.x + d.x, c.y + d.y):
				continue
			var next := Floor.Pos.make(c.level, c.x + d.x, c.y + d.y)
			var j := Floor.pos_index(s.plan, next)
			var off := _flat(_cell_body(s, next), k)
			if steps[j] >= 0 or (off < dare and off < here):
				continue
			steps[j] = steps[i] + 1
			before[j] = i
			line.append(j)
	return [steps, before]

## A place to whistle at, WHISTLE metres from where it stands, with a spot `stand` metres off
## for everybody: quiet ground first, then the nearest. False if there is none near.
static func _whistle_at(c: Crew, s: Run.RunState, from: Move.Body, stand: float) -> bool:
	var g := s.plan.ground as Noises.Ground
	var k := (s.garden as Run.GardenFloor).keeper.body
	var steps: PackedInt32Array = _quiet(s, from, k, c.off)[0]
	var rows: Array = []
	for i in steps.size():
		if steps[i] < 0 or steps[i] > 18:
			continue
		var b := _cell_body(s, Floor.pos_from_index(s.plan, i))
		var d := _flat(b, k)
		if d < float(WHISTLE[c.way][0]) or d > float(WHISTLE[c.way][1]):
			continue
		rows.append([float(steps[i]) + (0.0 if g.surface_at(b.x, b.z) == Noises.MOSS else 4.0), i])
	rows.sort()
	# The six nearest, then six of the others, so that the next look finds others.
	for look in mini(12, rows.size()):
		var row: Array = rows[look if look < 6 else c.rng.randi_range(6, rows.size() - 1)]
		var w := _cell_body(s, Floor.pos_from_index(s.plan, int(row[1])))
		var spots: Array[Move.Body] = []
		var turn := atan2(w.z - k.z, w.x - k.x)
		for a in 24:
			# From behind the place (seen from where it comes) round to the sides, never on its way in.
			var ang := turn + (float((a + 1) / 2) * (1.0 if a % 2 == 0 else -1.0)) * TAU / 24.0
			if absf(float((a + 1) / 2) * TAU / 24.0) > deg_to_rad(110.0):
				continue
			var at := Move.Body.make(w.x + cos(ang) * stand, w.z + sin(ang) * stand, w.level, w.y)
			if Hearing.clear_line(s.plan, w.level, w.x, w.z, at.x, at.z) and (CB._solids == null or Move.box_clearance(CB._solids, at.level, at.x, at.z) >= Bot.BOT_RADIUS):
				var free := true
				for i in range(1, 6):
					var x := lerpf(w.x, at.x, i / 6.0)
					var z := lerpf(w.z, at.z, i / 6.0)
					free = free and (CB._solids == null or Move.box_clearance(CB._solids, at.level, x, z) >= Bot.BOT_RADIUS)
				if free and spots.size() < c.n + 2 and _way_out(s, at, w):
					spots.append(at)
		if spots.size() < mini(3, c.n):
			continue
		c.at = w
		for q in s.players:
			var m: P = c.minds.get(q.id)
			if m != null:
				m.spot = spots[m.number % spots.size()]
		return true
	return false

## Whether somebody at `at` can creep off to the rest of the floor with it standing at `k`: not in a corner behind it.
static func _way_out(s: Run.RunState, at: Move.Body, k: Move.Body) -> bool:
	var n := 0
	for i: int in _quiet(s, at, k, 3.0)[0]:
		n += 1 if i >= 0 else 0
	return n >= 150

## A creep makes no sound here.
static func _moss(s: Run.RunState, b: Move.Body) -> bool:
	return (s.plan.ground as Noises.Ground).surface_at(b.x, b.z) == Noises.MOSS

## The whistler whistles where they stand and everybody has a spot over moss 3 to 5 m from there. False if none.
static func _past_it(c: Crew, s: Run.RunState, from: Move.Body, up: Array[Run.RunPlayer]) -> bool:
	for a in 24:
		for far: float in [4.5, 3.2]:
			var x := cos(TAU * a / 24.0)
			var z := sin(TAU * a / 24.0)
			var quiet := true
			for i in 10:
				quiet = quiet and _moss(s, Move.Body.make(from.x + x * far * i / 9.0, from.z + z * far * i / 9.0, from.level, from.y))
			if quiet and Hearing.clear_line(s.plan, from.level, from.x, from.z, from.x + x * far, from.z + z * far):
				c.at = from
				for q in up:
					(c.minds[q.id] as P).spot = Move.Body.make(from.x + x * far, from.z + z * far, from.level, from.y)
				return true
	return false

## Creeps to `to` by a quiet way round it; `c.held` counts how long somebody finds none.
static func _creep(c: Crew, s: Run.RunState, m: P, to: Move.Body, k: Move.Body, dt: float) -> bool:
	var was := m.body
	var back := s.t < m.back_till and _flat(was, k) < 4.0
	var there := false if back else _creep_on(c, s, m, to, k, dt)
	if back or (_flat(m.body, k) < 2.53 and _flat(m.body, k) < _flat(was, k)):
		# Any nearer and a creep on litter is heard: not a step, and another way round.
		m.body = was
		m.route = null
		c.held += dt
		if not back:
			m.back_till = s.t + 1.5
		# Off a little, away from it or along the wall, and try from there.
		var away := atan2(was.z - k.z, was.x - k.x)
		for turn: float in [0.0, 50.0, -50.0, 85.0, -85.0]:
			var a := away + deg_to_rad(turn)
			var step := Stamina.CREEP_SPEED * dt
			var b := CB._move(s, was, cos(a) * step, sin(a) * step)
			if _flat(b, was) > step * 0.7 and _flat(b, k) >= _flat(was, k):
				m.body = b
				break
		return false
	return there

static func _creep_on(c: Crew, s: Run.RunState, m: P, to: Move.Body, k: Move.Body, dt: float) -> bool:
	var goal := Move.cell_of(s.plan, to)
	if goal.equals(Move.cell_of(s.plan, m.body)) or _flat(m.body, to) < 2.5:
		m.route = null
		return _go(s, m, to, &"creep", dt)
	var g := Floor.pos_index(s.plan, goal)
	if m.route == null or m.route_to != g or _flat(m.route_k, k) > 1.0 or Follow.path_done(s.plan, m.route, m.body):
		m.route = null
		if s.t < m.route_wait:
			c.held += dt
			return false
		m.route_wait = s.t + 0.4
		var map := _quiet(s, m.body, k, c.off)
		if (map[0] as PackedInt32Array)[g] < 0:
			c.held += dt
			return false
		var path: Array[Floor.Pos] = []
		while g >= 0:
			path.push_front(Floor.pos_from_index(s.plan, g))
			g = (map[1] as PackedInt32Array)[g]
		if path.size() > 1:
			# Not back to the middle of the cell they stand in: that may be a step nearer to it.
			var next := _cell_body(s, path[1])
			if Hearing.clear_line(s.plan, m.body.level, m.body.x, m.body.z, next.x, next.z):
				path.pop_front()
		m.route = Follow.start_path_walk(path)
		m.route_to = Floor.pos_index(s.plan, goal)
		m.route_k = k
	m.body = Follow.step_path_walk(s.plan, m.route, m.body, Stamina.CREEP_SPEED * dt, Bot.BOT_RADIUS, CB._solids)
	return false

static func _garden(c: Crew, s: Run.RunState, p: Run.RunPlayer, m: P, inp: Run.PlayerInput, dt: float) -> StringName:
	var start := m.body
	if s.garden == null:
		return &"creep"
	var k: Hearing.Keeper = (s.garden as Run.GardenFloor).keeper
	var up := _up(s)
	var lead := up[c.guide % up.size()]
	var d := _gap(m.body, k.body)
	if c.way == "safe":
		# Creeps up to 8 m of it and stands there with the instrument out.
		inp.raised = d <= Instr.RECORD_RANGE
		if d > 8.0:
			_go(s, m, k.body, &"walk" if d > 18.0 else &"creep", dt)
		return _gait(s, m, start, &"walk" if d > 18.0 else &"creep", dt)
	var still := k.mode != &"listening"
	if c.stage == "":
		c.stage = "travel"
	if c.stage == "travel":
		var found := false
		c.off = 3.8 if s.t - c.since < 25.0 else 2.7
		if c.held > 2.0:
			# Its spot is in the way: somewhere else.
			c.guard = null
			c.held = 0.0
		if p.id == lead.id and not still and s.t >= c.wait:
			c.wait = s.t + 1.0
			found = _whistle_at(c, s, m.body, float(GARDEN_STAND[c.way]))
			c.wait += 0.0 if found else 2.0
			if not found and d < 18.0 and (c.guard == null or _flat(m.body, c.guard) < 0.5):
				# None from here: off to somewhere farther from it, and look again.
				var steps: PackedInt32Array = _quiet(s, m.body, k.body, c.off)[0]
				var able: Array[Move.Body] = []
				for i in steps.size():
					var to := _cell_body(s, Floor.pos_from_index(s.plan, i))
					if steps[i] >= 3 and steps[i] <= 14 and _flat(to, k.body) > 10.0 and _flat(to, k.body) < 24.0:
						able.append(to)
				if not able.is_empty():
					c.guard = able[c.rng.randi_range(0, able.size() - 1)]
			if not found and c.guard == null and d < 6.0 and s.t - c.since > 40.0:
				# Boxed in beside it, every way out too near: on moss, whistle here and creep out past it as it leans.
				c.wait = s.t + 4.0
				found = _moss(s, m.body) and _past_it(c, s, m.body, up)
				c.guide += 0 if found else 1
		if found:
			c.guard = null
			c.stage = "gather"
			c.since = s.t
			c.held = 0.0
			c.lead += 1
		else:
			if still and d < 16.0:
				return _gait(s, m, start, &"creep", dt)
			var g := &"walk" if d > 18.0 else &"creep"
			if p.id == lead.id:
				if c.guard != null:
					_creep(c, s, m, c.guard, k.body, dt)
				elif d > 18.0:
					_go(s, m, k.body, g, dt)
				elif d > 16.0:
					_creep(c, s, m, k.body, k.body, dt)
			elif _gap(m.body, lead.body) > 2.0:
				_creep(c, s, m, lead.body, k.body, dt) if d <= 18.0 else _go(s, m, lead.body, g, dt)
			return _gait(s, m, start, g, dt)
	var caller := p.id == _leader(c, s)
	match c.stage:
		"gather":
			# Anything it heard meanwhile: stand still until it listens again.
			if still:
				inp.raised = true
				if s.t - c.since > 60.0:
					c.stage = "travel"
				return _gait(s, m, start, &"creep", dt)
			# Something in the way of the last step, for a minute: another spot.
			if c.held > 3.0 or s.t - c.since > 60.0:
				c.stage = "travel"
			var kept := c.held
			var there := _creep(c, s, m, c.at if caller else m.spot, k.body, dt)
			if not caller:
				# One who finds no way round it stays where they are; the whistler goes on without them.
				c.held = kept
			if caller and there:
				var all_there := true
				for q in up:
					var qm: P = c.minds[q.id]
					all_there = all_there and (q.id == p.id or _flat(q.body, qm.spot) < 0.3)
				if all_there or s.t - c.since > 40.0:
					inp.emote_sound = true
					c.stage = "come"
					c.since = s.t
		"come":
			inp.raised = true
			CB._aim(m, k.body)
			# Near it nobody moves a foot, but on moss: a creep on litter is heard from 2.5 m.
			if d > 3.0 or _moss(s, m.body):
				_go(s, m, m.spot, &"creep", dt)
			if s.t - c.since > 1.0 and not still:
				c.stage = "travel"
	return _gait(s, m, start, &"creep", dt)

# ---------------------------------------------------------------------------------------------
# One play.

## A crew of `n` playing `place` this `way` on its k-th seed (`first_only`: just until the first credits). Returns
## {met (seconds, -1: never), needed, earned, secs, caught, out, earners, wiped, acts, leans, first (what the first hunt, chase or coming paid), causes}.
static func play(place: String, n: int, way: String, k: int, tuning: Dictionary = {}, limit := LIMIT, first_only := false) -> Dictionary:
	if way == "safe":
		limit = minf(limit, SAFE_LIMIT)
	if place == "ward":
		return play_ward(n, way, k, tuning, limit, first_only)
	var seed := seed_of(place, k)
	var made := home_run(seed, int(DEPTH[place]), n, tuning)
	var rules: HostRules = made[0]
	var s: Run.RunState = made[1]
	var c := Crew.new()
	c.way = way
	c.place = place
	c.n = n
	c.rng.seed = hash("%s/%d/%s" % [seed, n, way])
	var out := _blank(n)
	var opened := -1.0
	while true:
		var ins := inputs(c, s, DT)
		var r := rules.step(s, ins, DT)
		s = r.state
		if watch.is_valid():
			watch.call(c, s)
		if opened < 0.0 and s.phase != &"arriving":
			opened = s.t
		_count(c, s, out, r.events)
		_solved(s, out, s.t - opened if opened >= 0.0 else 0.0)
		if opened >= 0.0 and (_over(s, out, s.t - opened, limit) or (first_only and s.floor_earned > 0.0)):
			break
	return out

## The puzzle's envelope, by the game's own reckoning (sim/dangers.gd "found": 3 drawers' worth, onto the floor's amount).
static func _solved(s: Run.RunState, out: Dictionary, secs: float) -> void:
	if not envelope or secs < ENVELOPE_AT or out.has("envelope") or s.dangers == null:
		return
	out["envelope"] = 0
	for kind in PUZZLES:
		for r in (s.dangers as Dangers.DangerFloor).records:
			if StringName(r["kind"]) == kind:
				var up := _up(s)
				if up.is_empty():
					return
				out["envelope"] = roundi(3.0 * Dangers.drawer_worth(s))
				Dangers._to_floor(s, up[0].id, roundi(float(out["envelope"]) * Run.fair_share(s, s.players)))
				return

static func _blank(n: int) -> Dictionary:
	return {"n": n, "met": -1.0, "needed": 0, "earned": 0.0, "secs": 0.0, "caught": 0, "out": 0, "earners": 0,
		"wiped": false, "acts": 0, "leans": 0, "first": -1.0, "acts_met": 0, "causes": {}, "readings": 0, "found": 0, "opened": 0, "curve": []}

static func _count(c: Crew, s: Run.RunState, out: Dictionary, events: Array[Dictionary]) -> void:
	for e in events:
		match str(e["type"]):
			"count":
				out["acts"] += 1
				c.stage = "out"
			"countEnd":
				c.lead += 1
				c.since = s.t
				if out["acts"] == 1:
					out["first"] = s.floor_earned
			"chaseStarted", "keeperComing", "ward_line_loaded":
				if out["acts"] == 1 and float(out["first"]) < 0.0:
					out["first"] = s.floor_earned
				out["acts"] += 1
			"keeperLean":
				out["leans"] += 1
			"downed", "found", "ward_contact":
				out["caught"] += 1
				var why := str(e.get("cause", e.get("by", e["type"])))
				out["causes"][why] = int(out["causes"].get(why, 0)) + 1
			"readingClosed":
				out["readings"] += 1
			"searchDone":
				out["opened"] += 1
				out["found"] += int(e["credits"])

static func _over(s: Run.RunState, out: Dictionary, secs: float, limit: float) -> bool:
	out["secs"] = secs
	out["needed"] = s.floor_needed
	out["earned"] = s.floor_earned
	if secs >= 60.0 * ((out["curve"] as Array).size() + 1):
		(out["curve"] as Array).append(roundi(s.floor_earned))
	if secs <= 720.0:
		out["at12"] = s.floor_earned
	var alive := 0
	for p in s.players:
		if p.status == &"ok" or p.status == &"down":
			alive += 1
	out["out"] = s.players.size() - alive
	var by := 0
	for id: String in s.floor_by:
		by += 1 if float(s.floor_by[id]) > 0.0 else 0
	out["earners"] = by
	if Run.quota_reached(s):
		out["met"] = secs
		out["acts_met"] = out["acts"]
		if out["acts"] == 1:
			out["first"] = s.floor_earned
		return true
	if alive == 0 or s.phase == &"ended" or s.phase == &"riding" or s.depth == 0:
		out["wiped"] = true
		return true
	return secs >= limit

# ---------------------------------------------------------------------------------------------
# The Hanging Ward: the host's own Ward tick (the lift that is called, the web, the crawling Rigger, the homes), with
# sim/ward/bots.gd deciding and walking. The bots' ten-minute clock is held still; a caught player hangs in the web, and
# the nearest one free cuts them down once he has gone.

static func play_ward(n: int, way: String, k: int, tuning: Dictionary = {}, limit := LIMIT, first_only := false) -> Dictionary:
	var say := func(_l: String) -> void: pass
	var room := Room.new(WsServer.new("qb1-bench", false, say), say)
	room.fixed_seed = seed_of("ward", k)
	room.first_depth = int(DEPTH["ward"])
	for i in n:
		room.people["p%d" % (i + 1)] = "P%d" % (i + 1)
		room.ready["p%d" % (i + 1)] = 0.0
	var asked := HostRules.test_on
	var on: Array[String] = []
	if fair:
		on.append("fair_pay")
	HostRules.test_on = on
	room._start(0.0)
	HostRules.test_on = asked
	var host: Host = room.host
	var s := host.state
	# The home server's counterweight (server/run-on-host.sh): asked for before the first tick.
	s.dangers = (s.dangers as Dangers.DangerFloor).copy()
	(s.dangers as Dangers.DangerFloor).kinds = (s.dangers as Dangers.DangerFloor).kinds.duplicate()
	(s.dangers as Dangers.DangerFloor).kinds.append(&"counterweight")
	Dangers.sort_names((s.dangers as Dangers.DangerFloor).kinds)
	if not tuning.is_empty():
		s = Run.with_tuning(s, tuning)
		Run._new_quota_floor(s, s.players)
		host.state = s
	var w: Ward = host._ward_review
	var g := WB.build_graph(w)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d/%s" % [room.fixed_seed, n, way])
	var bots: Array[WB.Bot] = []
	for p in s.players:
		var b := WB.Bot.new()
		b.id = p.id
		b.skill = &"expert" if way == "bold" else &"sensible"
		b.pos = Vector3(p.body.x, p.body.y, p.body.z)
		bots.append(b)
	var c := Crew.new()
	var out := _blank(n)
	var res := {"earned": 0.0, "needed": s.floor_needed, "seed": k}
	var plan := {"house": -1, "stage": &"", "lurer": "", "hunts": 0, "since": 0.0, "apart": way == "apart"}
	var opened := -1.0
	while true:
		var now := s.t + DT
		var limb := w.posed_limb(now)
		var hand: Variant = limb[limb.size() - 1] if w.encounter == &"searching" and limb.size() > 1 else null
		res.earned = s.floor_earned
		var ins: Array[Run.PlayerInput] = []
		for b in bots:
			var rp := Run._player_in(s.players, b.id)
			b.use = false
			var was := b.caught
			b.caught = rp.status != &"ok"
			var inp := Run.PlayerInput.make(b.id, rp.body, Bot.BOT_EYE, 0.0, 0.0, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG)
			if b.caught:
				b.raised = false
				b.path.clear()
				ins.append(inp)
				continue
			if was:
				b.pos = Vector3(rp.body.x, rp.body.y, rp.body.z)
				b.fled = false
			var from := b.pos
			var cutting := false
			if s.phase == &"unloading" and w.in_lift(b.pos):
				if b.path.is_empty():
					WB._go(b, g, w, g.rooms[0][&"entry"])
				b.gait = &"walk"
			else:
				cutting = _cut(b, bots, w, g, now)
				if not cutting and (way == "hide" or way == "apart"):
					_ward_hide(b, bots, w, g, limb, now, plan, inp)
				elif not cutting:
					WB._think(b, bots, w, g, rng, now, DT, limb, hand, 600.0, false, false, plan, res, n)
			WB._move(b, w, g, DT)
			inp.body = Move.Body.make(b.pos.x, b.pos.z, 0, b.pos.y)
			inp.raised = b.raised and not cutting and not _enough(s)
			inp.use = b.use
			inp.gait = b.gait if from.distance_to(b.pos) > 1e-6 else &"creep"
			ins.append(inp)
		var r := host._step_ward_review(s, ins)
		s = r.state
		host.state = s
		if opened < 0.0 and s.phase != &"arriving":
			opened = s.t
		for e in r.events:
			if e["type"] == "ward_weight" and StringName(str(e.get("surface", ""))) == &"line":
				plan["line"] = [int(e.house), int(e.corner)]
		_count(c, s, out, r.events)
		_solved(s, out, s.t - opened if opened >= 0.0 else 0.0)
		if opened >= 0.0 and (_over(s, out, s.t - opened, limit) or (first_only and s.floor_earned > 0.0)):
			break
	host.close()
	return out

## The Ward's homes as their hiding places invite: everybody gets quietly into a hide of one house's ground floor, one
## makes a noise beside theirs and gets back in, and they record his climb and his search from inside. Who got in quietly
## is not found (sim/ward/state.gd arm_contact), and the ground floor of the searched house is where he can be recorded.
static func _ward_hide(b: WB.Bot, bots: Array[WB.Bot], w: Ward, g: WB.Graph, limb: PackedVector3Array, now: float, plan: Dictionary, inp: Run.PlayerInput) -> void:
	if int(plan["house"]) < 0:
		_ward_house(bots, w, g, plan)
		if plan["apart"]:
			_ward_apart(bots, w, g, plan)
	var spots: Dictionary = plan["spots"]
	b.raised = false
	b.gait = &"creep"
	if not spots.has(b.id):
		# No hide left for them: outside on the gallery, still, recording his climb.
		var out := g.door_out[int(plan["house"])]
		if b.path.is_empty() and b.pos.distance_to(g.pts[out]) > 0.2:
			WB._go(b, g, w, out)
		b.gait = &"walk" if not b.path.is_empty() and WB._calm(w) else &"creep"
		b.raised = b.path.is_empty() and limb.size() > 1
		return
	var row: Array = spots[b.id]
	var free: Array[String] = []
	for o in bots:
		if not o.caught and spots.has(o.id):
			free.append(o.id)
	var calls := free[int(plan["hunts"]) % free.size()] == b.id
	if w.hidden.has(b.id):
		b.raised = limb.size() > 1 and WB._limb_distance(limb, b.pos) <= Instr.RECORD_RANGE
		var ready := true
		for id in free:
			ready = ready and w.hidden.has(id)
		if calls and WB._calm(w) and (ready or now - float(plan["since"]) > 60.0):
			inp.hide_use = true
			plan["noise"] = now + 0.7
			plan["since"] = now
		return
	var node := int(row[0])
	var feet: Vector3 = row[2]
	if now < float(plan.get("noise", -1.0)) and calls:
		# Two running steps on the spot.
		b.gait = &"sprint"
		b.path.clear()
		b.pos += Vector3(0.2 if int(now / DT) % 2 == 0 else -0.2, 0, 0)
		if now + DT >= float(plan["noise"]):
			plan["hunts"] += 1 if free.size() > 1 else 0
			plan["last"] = b.id
		return
	if not b.path.is_empty():
		b.gait = &"walk" if WB._calm(w) else &"creep"
		return
	if b.pos.distance_to(g.pts[node]) > 0.2 and b.pos.distance_to(feet) > g.pts[node].distance_to(feet) + 0.1:
		WB._go(b, g, w, node)
		b.gait = &"walk"
		return
	var here := w.hide_in_reach(b.pos)
	if int(here[0]) == (int(row[3]) if row.size() > 3 else int(plan["house"])) and int(here[1]) == int(row[1]) and Vector2(b.pos.x - feet.x, b.pos.z - feet.z).length() < Ward.HIDE_LEAVE - 0.1:
		inp.hide_use = true
		return
	b.gait = &"walk" if WB._calm(w) else &"creep"
	b.pos = b.pos.move_toward(feet, Stamina.speed_for(b.gait) * DT)

## The nearest house (not the lift's) with a ground-floor hide for the most of them, and whose hide is whose:
## plan.spots {id: [the graph's node beside it, the hide, where to stand]}.
static func _ward_house(bots: Array[WB.Bot], w: Ward, g: WB.Graph, plan: Dictionary, not_in: Array[int] = []) -> void:
	var best := -INF
	for i in range(1, w.houses.size()):
		if not_in.has(i):
			continue
		var h := w.houses[i]
		var rows: Array = []
		for k in h.hides.size():
			if int(h.hides[k].level) != 0:
				continue
			var feet := w.hide_feet_at(i, k)
			var node := -1
			for area: StringName in g.rooms[i]:
				var at: int = g.rooms[i][area]
				if w.walk_clear(g.pts[at], feet) and (node < 0 or g.pts[at].distance_to(feet) < g.pts[node].distance_to(feet)):
					node = at
			if node < 0:
				# A bed or a table: up to its edge.
				for area: StringName in g.rooms[i]:
					var at: int = g.rooms[i][area]
					if StringName(g.room[at][1]) == StringName(h.hides[k].room):
						node = at
			if node >= 0:
				for _c in int(h.hides[k].capacity):
					rows.append([node, k, feet])
		var score := 100.0 * mini(rows.size(), bots.size()) - g.route(g.nearest(bots[0].pos), g.door_out[i], w.bridge_lowered).size()
		if score > best and not rows.is_empty():
			best = score
			plan["house"] = i
			plan["spots"] = {}
			for j in mini(rows.size(), bots.size()):
				plan["spots"][bots[j].id] = rows[j]

## Everybody a house of their own, as far as there are houses with a ground-floor hide.
static func _ward_apart(bots: Array[WB.Bot], w: Ward, g: WB.Graph, plan: Dictionary) -> void:
	var used: Array[int] = []
	var spots := {}
	for b in bots:
		var mine := {"house": -1, "spots": {}}
		_ward_house([b] as Array[WB.Bot], w, g, mine, used)
		if int(mine["house"]) < 0:
			used.clear()
			_ward_house([b] as Array[WB.Bot], w, g, mine)
		used.append(int(mine["house"]))
		spots[b.id] = ((mine["spots"] as Dictionary)[b.id] as Array) + [int(mine["house"])]
	plan["spots"] = spots

## The nearest free bot goes under whoever hangs and holds F, while he is not hunting. True while it is at it.
static func _cut(b: WB.Bot, bots: Array[WB.Bot], w: Ward, g: WB.Graph, now: float) -> bool:
	if w.webbed.is_empty() or not WB._calm(w):
		return false
	for id: String in w.webbed:
		if not w.hung(id, now):
			continue
		var under: Vector3 = w.hang_points[int(w.webbed[id].point)].at
		for o in bots:
			if o != b and not o.caught and o.pos.distance_to(under) < b.pos.distance_to(under):
				return false
		b.raised = false
		if b.pos.distance_to(under) <= Ward.CUT_REACH - 0.2:
			b.path.clear()
			b.use = true
			return true
		if b.path.is_empty():
			var node := g.nearest(under)
			if b.pos.distance_to(g.pts[node]) > 0.1:
				WB._go(b, g, w, node)
			else:
				# From the nearest point of the graph straight to them.
				b.pos = b.pos.move_toward(under, Stamina.WALK_SPEED * DT)
		b.gait = &"walk"
		return true
	return false

# ---------------------------------------------------------------------------------------------
# Many plays.

static func median(xs: Array) -> float:
	if xs.is_empty():
		return -1.0
	var a := xs.duplicate()
	a.sort()
	return float(a[a.size() / 2]) if a.size() % 2 == 1 else (float(a[a.size() / 2 - 1]) + float(a[a.size() / 2])) * 0.5

## `seeds` plays summed up. "met" is a list of seconds, one for each play that got there. The middle time counts a play
## that never got there as slower than any that did (-1 when half or more never did).
static func table(place: String, n: int, way: String, seeds: int, tuning: Dictionary = {}, limit := LIMIT, say_each := false) -> Dictionary:
	var met: Array = []
	var row := {"place": place, "n": n, "way": way, "seeds": seeds, "needed": 0, "earned": 0.0, "secs": 0.0, "caught": 0, "out": 0,
		"earners": 0.0, "wiped": 0, "acts": 0, "leans": 0, "first": [], "acts_met": [], "causes": {}, "shares": []}
	for k in seeds:
		var r := play(place, n, way, first_play + k, tuning, limit)
		if say_each:
			print("  %d: %s" % [first_play + k, r])
		if float(r["met"]) >= 0.0:
			met.append(r["met"])
			(row["acts_met"] as Array).append(r["acts_met"])
		row["needed"] = r["needed"]
		(row["shares"] as Array).append(float(r["earned"]) / maxf(1.0, float(r["needed"])))
		for key: String in ["earned", "secs", "caught", "out", "earners", "acts", "leans"]:
			row[key] += r[key]
		row["wiped"] += 1 if r["wiped"] else 0
		if float(r["first"]) >= 0.0:
			(row["first"] as Array).append(r["first"])
		for why: String in r["causes"]:
			row["causes"][why] = int(row["causes"].get(why, 0)) + int(r["causes"][why])
	met.sort()
	row["met"] = met
	var all := met.duplicate()
	while all.size() < seeds:
		all.append(INF)
	var mid := median(all)
	row["median"] = mid if is_finite(mid) else -1.0
	return row

static func mmss(secs: float) -> String:
	return "never" if secs < 0.0 else "%d:%02d" % [int(secs) / 60, int(secs) % 60]

## One line for a phone.
static func line(r: Dictionary) -> String:
	var met: Array = r["met"]
	var n := float(r["seeds"])
	var times := "never" if met.is_empty() else "middle %s, best %s, worst %s" % [mmss(r["median"]), mmss(met[0]), mmss(met[-1]) if met.size() == int(r["seeds"]) else "never"]
	return "%s, %d, %s: %d of %d got there; %s; %.1f caught, %.1f lost, %.0f credits a minute, %.1f of %d earning; middle share %d in 100 of %d; %.1f comings (%.0f to fill), %.1f leans, first one paid %.0f; %s" % [
		r["place"], r["n"], r["way"], met.size(), int(r["seeds"]), times, float(r["caught"]) / n, float(r["out"]) / n,
		float(r["earned"]) / maxf(1.0, float(r["secs"])) * 60.0, float(r["earners"]) / n, r["n"], roundi(100.0 * median(r["shares"])), int(r["needed"]),
		float(r["acts"]) / n, maxf(0.0, median(r["acts_met"])), float(r["leans"]) / n, maxf(0.0, median(r["first"])), str(r["causes"])]
