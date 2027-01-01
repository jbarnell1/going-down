# RB1. Measure what a player can evade, including the half-second exception to Stillness.
extends RefCounted

const T = preload("res://tests/t.gd")
const Plans = preload("res://tests/plans.gd")
const O = preload("res://tests/prop_orderly_fix.gd")
const MH = preload("res://tests/prop_minder_hunt.gd")
const PS = preload("res://tests/prop_seek.gd")
const Seek = preload("res://sim/seek.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Entity = preload("res://sim/entity.gd")
const Settings = preload("res://sim/settings.gd")
const Client = preload("res://net/client.gd")
const Protocol = preload("res://net/protocol.gd")
const Harness = preload("res://tests/net_harness.gd")
const HostRules = preload("res://net/host_rules.gd")
const HideView = preload("res://client/hide_view.gd")
const Transport = preload("res://net/transport.gd")
const Host = preload("res://net/host.gd")
const Session = preload("res://net/session.gd")
const Floor = preload("res://sim/floor.gd")
const Bot = preload("res://sim/bot.gd")

static func trial(gap: float, wait: float, distance: float, ticks: int, stun := false, dodge := false, barrier := false) -> Dictionary:
	var plan := Plans.plan("seed-1", 1)
	var path := O.long_route(plan)
	var o := O.hunter(plan, path[0])
	var b := o.body
	var p := Move.body_at_cell(plan, path[1])
	var along := Vector2(p.x - b.x, p.z - b.z).normalized()
	var body := Move.Body.make(b.x + gap * along.x, b.z + gap * along.y, b.level, b.y)
	var v := O.view("a", body, Entity.yaw_toward(-along.x, -along.y), false)
	var viewers: Array[Entity.PlayerView] = [v]
	var solids := Move.Solids.new()
	if barrier:
		var mid := Vector2(b.x, b.z) + along * 0.72
		solids.add(b.level, mid.x - 0.1, mid.y - 0.1, mid.x + 0.1, mid.y + 0.1)
	var caught := false
	var brace := false
	var peak := 0.0
	for i in ticks:
		if dodge and i == 89:
			v.body = Move.Body.make(b.x + 2.25 * along.x, b.z + 2.25 * along.y, b.level, b.y)
		var r := Entity.step_entity(plan, o, viewers, 0.05)
		Entity.struggle(plan, r, viewers, 0.05, solids if barrier else null, Entity.Struggle.make(wait, 0.65, distance, 0.5), stun)
		o = r.state
		brace = brace or o.strain > 0
		peak = maxf(peak, o.speed)
		if not MH.of_type(r.events, "caught").is_empty():
			caught = true
			break
	return {"distance": Vector2(o.body.x - b.x, o.body.z - b.z).length(), "brace": brace, "caught": caught, "peak": peak}

func test_real_stare(t: T) -> void:
	var wall := trial(1.1, 4.5, 1.0, 100, false, false, true)
	t.check(not wall.caught and wall.distance < 0.5, "a barrier stops both shove and grab")
	var before := trial(2.3, 4.5, 1.0, 90)
	t.check(before.brace and before.distance < 0.001 and not before.caught, "load the shoulders before moving %s" % before)
	var after := trial(2.3, 4.5, 1.0, 100)
	t.check(absf(after.distance - 1.0) < 0.001 and after.peak > 2.8 and not after.caught, "1 m with a jerk over 0.5 s %s" % after)
	t.check(trial(1.55, 4.5, 1.0, 100).caught, "contact beats a stare")
	t.check(not trial(1.55, 4.5, 1.0, 100, false, true).caught, "backing off during the brace saves you")
	t.check(trial(1.55, 4.5, 1.0, 100, true).distance < 0.001, "flare interrupts it")
	t.check(trial(2.3, 4.5, 1.0, 160).distance < 1.001, "one struggle, then locked again")

static func controls(t: T) -> void:
	var s := Run.with_resident_bursts(Run.create_run("paced", ["a"] as Array[String]))
	s.paced = true
	var o := O.hunter(s.plan, s.plan.entity_start)
	var v := Settings.make({&"orderly.rush": 6.2, &"orderly.hold": 3.0, &"orderly.struggle": 0.5,
		&"temp.lurch": 10.0, &"minder.surprise": 100.0, &"minder.rush": 4.8})
	s.tuning = v
	var peak := 0.0
	var hi := 0.0
	var low := 10.0
	var sum := 0.0
	for i in 600:
		o.t = i * 0.05
		peak = maxf(peak, Run._lit_hunt(s, o, 0.05, false))
		var speed := Run._chase_pace(s, false, o, 0.05)
		hi = maxf(hi, speed)
		low = minf(low, speed)
		sum += speed
	t.check(peak <= 6.2001 and peak > 5.0, "host rush speed %s" % peak)
	t.check(hi <= 4.2901 and low >= 3.5099 and hi - low > 0.2 and absf(sum / 600 - 3.9) < 0.2, "the Temp's pace stays round its own (%.3f to %.3f, %.4f)" % [low, hi, sum / 600])
	var step := trial(2.3, Settings.f(v, &"orderly.hold", 0), Settings.f(v, &"orderly.struggle", 0), 70)
	t.check(absf(step.distance - 0.5) < 0.001, "host changes stride and delay")
	for crew: Array in [[["a"], 3.0], [["a", "b"], 9.0]]:
		var began := first_struggle(crew[0], Settings.make({&"orderly.hold_alone": 3.0}))
		var want := Entity.struggle_of(began[1], 0, crew[1], 2.0, crew[0].size() == 1).wait
		t.check(absf(began[0] - want) < 0.16, "a crew of %d: the first after %.2f s, drawn %.2f" % [crew[0].size(), began[0], want])
	var k := MH.sk(0, ["a"], true, true)
	k.tuning = v
	k.s = Seek.with_calm(k.s)
	k.s.bursts = true
	k.s.anger = 0.35
	k.s.exposed_time = 60.0
	var pair := MH.far_pair(k, 0)
	var ev := MH.of_type(k.step([PS.inp("a", pair[0])]), "count")
	t.eq(ev.size(), 1, "one surprise")
	if ev.is_empty():
		return
	t.eq(ev[0].why, "surprise", "no false player blame")
	t.check(k.s.surprise_used and Seek.phase_of(k.s) == &"hide" and k.s.hide_len > 0, "still time to hide")
	t.check(HideView.sudden_quiet(ev[0], k.s.t) and not HideView.sudden_quiet(ev[0], k.s.t + 120), "music cuts, then returns")
	k.s.t = k.s.t0 + k.s.hide_len
	t.check(absf(Seek.search_pace(k.s, v) - 4.8) < 0.001, "rapid first search")
	k.s.t += 2.1
	t.eq(Seek.search_pace(k.s, v), Seek.SEARCH_SPEED, "normal speed resumes")

## [seconds held till the first struggle, the floor's key]: "a" looks at him from 6.8 m, whoever else there is is in the lift.
static func first_struggle(crew: Array, v: Settings.Values) -> Array:
	var ids: Array[String] = []
	ids.assign(crew)
	var s := Run.with_resident_bursts(Run.create_run("seed-1", ids))
	s.tuning = v
	var ln := lane(s.plan, 7.0)
	var at: Move.Body = ln[0]
	var d: Vector2 = ln[1]
	s.phase = &"away"
	s.players[0].aboard = false
	s.players[0].body = Move.Body.make(at.x + d.x * 6.8, at.z + d.y * 6.8, 0, 0.0)
	s.orderly = O.hunter(s.plan, s.plan.entity_start)
	s.orderly.body = at
	var held := 0.0
	while held < 100.0 and s.orderly.shove == 0.0:
		held += 0.05
		s = Run.step_run(s, [Run.PlayerInput.make("a", s.players[0].body, 1.65, Entity.yaw_toward(-d.x, -d.y), 0.0, 90.0, 70.0)] as Array[Run.PlayerInput], 0.05).state
	return [held - 0.05, Run.burst_key(s.plan, false)]

func test_tunings(t: T) -> void:
	controls(t)

func test_switch_and_wire(t: T) -> void:
	var base := Run.create_run("original", ["a"] as Array[String])
	t.check(not base.resident_bursts and not HostRules.new(true, 1).resident_bursts, "old callers unchanged")
	var s := Run.with_resident_bursts(base)
	t.check(s.copy().resident_bursts and not base.resident_bursts, "run keeps switch without mutating original")
	var h := Harness.new("brace", 1, Harness.zero())
	h.host.state = Run.with_resident_bursts(h.host.state)
	h.host.state.orderly.shove = 0.36
	var w := h.host.world()
	var c := Protocol._V.new()
	var d := Protocol.dec_world(c, Protocol.enc_world(w))
	t.check(not c.bad and d.get("shove") == 0.36, "host snapshot transmits real progress")
	var bracket := [{"shove": 0.2}, {"shove": 0.4}, 0.5]
	t.check(absf(Client._motion_at(bracket, "shove") - 0.3) < 0.001, "halfway between snapshots")
	t.eq(Client._as_second({"shove": 0.7}).shove, 0.0, "second never inherits first's stumble")

func test_two_views_of_the_same_stumble(t: T) -> void:
	const Pair = preload("res://tests/prop_second_orderly.gd")
	var pair := Pair.new()
	var session := pair._nsession(t, "o2-net-0")
	t.check(session != null, "staged two real clients")
	if session == null:
		return
	var h := session.host
	h.state = Run.with_resident_bursts(h.state)
	var other := h.state.orderly2.copy()
	other.mode = &"dormant"
	other.dormant_left = INF
	h.replace_orderly2(other)
	var lead := h.state.orderly.copy()
	var at := session.bots[0].body
	var path := O.long_route(session.plan)
	var toward := preload("res://sim/floor.gd").find_path(session.plan, Move.cell_of(session.plan, at), path[-1])
	if toward.size() < 2:
		t.check(false, "no neighbouring tile")
		return
	lead.body = Move.body_at_cell(session.plan, toward[1])
	lead.stand_left = 1.5
	lead.shoves = push_like(session.plan, Vector2(0.96, 1.04))
	h.replace_orderly(lead)
	session.replaced[h.tick] = true
	var seen := [false, false]
	var pushed := [false, false]
	var start := [null, null]
	var finish := [null, null]
	for b in session.bots:
		b.look = 0
		b.client.forget_orderly()
	var sample := func() -> bool:
		for i in 2:
			var c := session.bots[i].client
			if c.drawn_strain > 0.0 and c._drawn != null:
				seen[i] = true
				start[i] = Vector2(c._drawn.x, c._drawn.z)
			if c.drawn_shove > 0.0:
				pushed[i] = true
			if pushed[i] and c._drawn != null:
				finish[i] = Vector2(c._drawn.x, c._drawn.z)
		return session.bots.all(func(b: Pair.NBot) -> bool: return pushed[int(b.id.right(1))] and b.client.drawn_shove == 0.0)
	pair._nplay(session, t, sample, session.g + 9.0)
	for i in 2:
		t.check(seen[i] and pushed[i], "viewer %d got both phases %s %s" % [i, seen, pushed])
		if start[i] != null and finish[i] != null:
			var dist: float = start[i].distance_to(finish[i])
			t.check(absf(dist - 1.0) < 0.08, "viewer %d saw one metre through jitter, got %s" % [i, dist])

## A free straight lane of `length` metres on the ground storey, away from the car: [where he stands, which way].
static func lane(plan: Floor.FloorPlan, length: float) -> Array:
	var car := Session.car_for(plan)
	for i in plan.width * plan.height:
		if not Floor.is_walkable(plan, 0, i % plan.width, i / plan.width):
			continue
		var b := Move.Body.make((i % plan.width + 0.5) * plan.cell_size, (i / plan.width + 0.5) * plan.cell_size, 0, 0.0)
		if Run.rect_distance(car.rect, b.x, b.z) < 6.0:
			continue
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			if Move.straight_to(plan, null, b, Move.Body.make(b.x + d.x * length, b.z + d.y * length, 0, 0.0), 0.36):
				return [b, d]
	return []

## The number of a push on this floor of `metres` in `secs` (from, to), braced for over half a second, that comes soon.
static func push_like(plan: Floor.FloorPlan, metres: Vector2, secs := Vector2(0.45, 0.55), alone := false) -> int:
	for n in 60000:
		if alone:
			var a := Entity.struggle_of(Run.burst_key(plan, false), n, 18.0, 2.0, true)
			if a.dist >= metres.x and a.dist <= metres.y and a.secs >= secs.x and a.secs <= secs.y and a.wait < 5.0 and a.lead > 0.0 and a.lead < Entity.ALONE_LEAD.x + 0.1:
				return n
			continue
		var d := Entity.struggle_of(Run.burst_key(plan, false), n, 9.0, 2.0)
		if d.dist >= metres.x and d.dist <= metres.y and d.secs >= secs.x and d.secs <= secs.y and d.wait < 4.5 and d.wait > 1.5 and d.lead > 0.55 and d.lead < 0.75:
			return n
	return -1

## One real client stares at him over a wire of `rtt` seconds from `gap` metres until his first push is over. `stall`: [seconds
## after the push begins, seconds this screen draws nothing]. `glance`: seconds after the shoulders load at which the player
## looks away for 0.15 s. `alone`: a crew of one, else a second one is in the lift. `react`: this long after the shoulders are seen
## to load on this screen the player walks straight back. Everything is measured along the lane from where he stood.
static func stare(rtt: float, gap: float, stall := [], glance := -1.0, metres := Vector2(0.9, 1.1), secs := Vector2(0.45, 0.55), alone := false, react := -1.0) -> Dictionary:
	var net := Transport.MemoryNetwork.new("stare")
	var wire := net.connect_peer("host")
	var rules := HostRules.new(true, 1)
	rules.resident_bursts = true
	var ids: Array[String] = ["p0"]
	if not alone:
		ids.append("p1")
	var host := Host.new(wire, "seed-1", ids, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
	var link := net.connect_peer("p0")
	for pair: Array in [["host", "p0"], ["p0", "host"]]:
		net.set_link(pair[0], pair[1], Transport.LinkConfig.make(rtt / 2.0, 0.0, 0.0, 0.0, 0.0, 0.0))
	var c := Client.new(link, "host", "p0", 0.0)
	var ln := lane(host.state.plan, 7.0)
	var at: Move.Body = ln[0]
	var dir: Vector2 = ln[1]
	var out := {"loaded": -1.0, "pushed": -1.0, "caught": -1.0, "shown_step": 0.0, "shown_back": 0.0, "behind": 0.0, "moved_at_catch": -1.0, "moves_seen": 0, "put_backs": 0, "end": 0.0, "told": 0.0, "away": 0.0}
	var body: Move.Body = null
	var set_up := false
	var shown := 0.0
	var before: Client.Frame = null
	var next := 0.0
	var g := 0.0
	var reacted := -1.0
	while g < 12.0:
		g += 0.0125
		net.now = g
		host.update(g)
		if not set_up and g > 1.0:
			set_up = true
			var s := host.state.copy()
			s.phase = &"away"
			s.players[0] = s.players[0].copy()
			s.players[0].aboard = false
			s.players[0].body = Move.Body.make(at.x + dir.x * gap, at.z + dir.y * gap, 0, 0.0)
			host.state = s
			host._place("p0", s.players[0].body, s.depth, s)
			body = s.players[0].body
			var o := s.orderly.copy()
			o.body = at
			o.yaw = Entity.yaw_toward(dir.x, dir.y)
			o.mode = &"hunting"
			o.stand_left = 0.5
			o.shoves = push_like(host.state.plan, metres, secs, alone)
			host.replace_orderly(o)
			c.forget_orderly()
		var his := host.state.orderly
		if his.strain > 0.0 and out.loaded < 0.0:
			out.loaded = g
		if his.shove > 0.0 and out.pushed < 0.0:
			out.pushed = g
		c.receive(g)
		if g < next:
			continue
		next = g + 1.0 / 60.0
		if not stall.is_empty() and out.pushed >= 0.0 and g >= out.pushed + float(stall[0]):
			next = g + float(stall[1])
			stall = []
			continue
		var lf := Client.LocalFrame.new()
		lf.body = body if body != null else Move.Body.make(0.0, 0.0, 0, 0.0)
		lf.h_fov_deg = Bot.BOT_HFOV_DEG
		lf.v_fov_deg = Bot.BOT_VFOV_DEG
		var away: bool = glance >= 0.0 and out.loaded >= 0.0 and g >= out.loaded + glance and g < out.loaded + glance + 0.15
		lf.yaw = Entity.yaw_toward(-dir.x, -dir.y) + (PI if away else 0.0)
		if react >= 0.0 and c.drawn_strain > 0.3 and reacted < 0.0:
			reacted = g
		if reacted >= 0.0 and g >= reacted + react and body != null:
			lf.body = Move.Body.make(body.x + dir.x * 3.0 / 60.0, body.z + dir.y * 3.0 / 60.0, 0, 0.0)
			body = lf.body
			out.away += 3.0 / 60.0
		var f := c.frame(g, lf)
		if f.placed != null:
			body = f.placed
		if out.loaded < 0.0 or f.orderly == null:
			before = null
			continue
		var x := Vector2(float(f.orderly["x"]) - at.x, float(f.orderly["z"]) - at.z).dot(dir)
		if before != null:
			out.shown_step = maxf(out.shown_step, x - shown)
			out.shown_back = maxf(out.shown_back, shown - x)
			if before.seeing and f.seeing and absf(x - shown) > 0.0001 and not f.shoved:
				out.moves_seen += 1
		shown = x
		before = f
		out.end = x
		if c.drawn_shove > 0.0:
			out.told = maxf(out.told, c.drawn_push.x)
		if out.caught < 0.0 and c.events.any(func(e: Dictionary) -> bool: return e.get("type") == "caught"):
			out.caught = g
			out.moved_at_catch = x
			break
		if out.pushed >= 0.0 and g > out.pushed + 2.2:
			break
	out.behind = Vector2(host.state.orderly.body.x - at.x, host.state.orderly.body.z - at.z).dot(dir) - shown
	out.put_backs = host.stats.put_backs
	return out

func test_every_screen_ends_where_he_is(t: T) -> void:
	var plain := stare(0.08, 3.0)
	t.check(plain.pushed > 0.0 and absf(plain.behind) < 0.01 and plain.shown_step < 0.12, "a push over the wire, frame by frame %s" % plain)
	# A frame that takes long: the push goes by, or ends, without this screen having drawn it.
	for hitch: Array in [[0.0, 0.7], [0.3, 0.4], [0.45, 0.2]]:
		var r := stare(0.08, 3.0, hitch)
		t.check(absf(r.behind) < 0.01 and r.moves_seen == 0, "a stall of %.1f s from %.2f s into the push leaves him %.2f m from where he is drawn" % [hitch[1], hitch[0], r.behind])
	# A glance away just before the push: the new look's own report must not hold him back on this screen.
	for at: float in [0.5, 0.6]:
		var r := stare(0.2, 3.0, [], at)
		t.check(r.shown_step < 0.12 and r.shown_back < 0.001, "a glance %.1f s after the shoulders load: the largest step drawn is %.2f m" % [at, r.shown_step])

func test_a_look_that_arrives_after_the_push_undoes_nothing(t: T) -> void:
	for at: float in [0.4, 0.7, 0.8]:
		var r := stare(0.7, 3.0, [], at)
		t.check(r.pushed > 0.0 and r.put_backs == 0 and r.shown_back < 0.001, "a glance %.1f s after the shoulders load, 700 ms of wire: %s" % [at, r])

func test_the_jerk_is_on_the_caught_players_screen_first(t: T) -> void:
	for rtt: float in [0.0, 0.08, 0.2]:
		for gap: float in [1.0, 1.2, 1.6]:
			# In half a second, and in the slowest and the quickest way he has.
			var r := stare(rtt, gap, [], -1.0, Vector2(0.9, 1.2), Vector2(0.45, 0.55) if gap == 1.6 else (Vector2(1.2, 1.6) if gap == 1.0 else Vector2(0.25, 0.3)))
			t.check(r.caught > 0.0 and r.moved_at_catch > 0.12, "caught from %.1f m at %d ms with %.2f m of the jerk drawn" % [gap, rtt * 1000, r.moved_at_catch])

## The Playroom with the switch on and no setting made is the Playroom without it, tick for tick, however long the crew
## provokes it; a host's own chance still brings the count (controls, above).
func test_the_playroom_is_as_it_was(t: T) -> void:
	# Floors on which a chance of one in three would have brought a count.
	var floors := range(20).filter(func(i: int) -> bool: return int(hash("seed-%d:sudden" % i) / 23.0) % 100 < 35)
	t.check(floors.size() >= 3, "floors to try")
	for i: int in floors.slice(0, 3):
		var kits: Array = [MH.sk(i, ["a"], true, true), MH.sk(i, ["a"], true, true)]
		var pair := MH.far_pair(kits[0], i)
		var lines := ["", ""]
		var most := 0.0
		for k in 2:
			kits[k].s = Seek.with_calm(kits[k].s)
			kits[k].s.bursts = k == 1
			kits[k].s.anger = 0.35
			for n in 1600:
				var evs: Array = kits[k].step([MH.pace("a", pair, n, &"creep")] as Array[Seek.SeekInput])
				lines[k] += MH.canon_state(kits[k].s) + str(evs)
				most = maxf(most, kits[k].s.exposed_time)
		t.check(most > 24.0 and kits[1].s.surprise_used, "provoked long enough for its chance (%.0f s)" % most)
		t.check(lines[0] == lines[1], "floor %d: the same Minder, the same counts" % i)
	t.eq(Settings.today(&"minder.surprise"), 0.0, "off unless a host asks for it")

## How much each value says about the next one, `row` values a floor: their rank correlation, 0 for none, and how alike the
## steps from one to the next are (1: always the same step, a pattern also when it wraps round), whichever is more.
static func told(v: Array[float], row: int) -> float:
	var ranks := places(v)
	var steps := Vector2.ZERO
	var both := 0.0
	var own := 0.0
	var n := 0
	for i in v.size() - 1:
		if (i + 1) % row != 0:
			var a := ranks[i]
			var b := ranks[i + 1]
			both += a * b
			own += a * a
			steps += Vector2.from_angle(TAU * (b - a))
			n += 1
	# Where many share one value (0: a twitch, no bracing) the steps between places are not even ones.
	return absf(both / own) if v.has(0.0) else maxf(steps.length() / n, absf(both / own))

## What of one series says about another of the same struggles (rank correlation).
static func tied(a: Array[float], b: Array[float]) -> float:
	var ra := places(a)
	var rb := places(b)
	var both := 0.0
	var own := 0.0
	var other := 0.0
	for i in a.size():
		both += ra[i] * rb[i]
		own += ra[i] * ra[i]
		other += rb[i] * rb[i]
	return absf(both / sqrt(own * other))

## Each value's place among all of them, from -0.5 to 0.5; equal ones share theirs.
static func places(v: Array[float]) -> Array[float]:
	var ranked := v.duplicate()
	ranked.sort()
	var out: Array[float] = []
	for x in v:
		out.append((ranked.bsearch(x) + ranked.bsearch(x, false)) * 0.5 / v.size() - 0.5)
	return out

## Neither the Orderly's rush nor the Temp's uneven steps come on a beat: clusters and long quiet stretches both happen, a
## burst says nothing about the next, and on average the Temp is as fast as it was, without paying any one step back.
func test_no_beat_to_learn(t: T) -> void:
	for temp: bool in [false, true]:
		var gaps: Array[float] = []
		var lengths: Array[float] = []
		var ways: Array[float] = []
		var total := 0.0
		var strongest := 0.0
		for f in 40:
			var key := "floor-%d/1-1" % f
			var began := -1.0
			var run := 0.0
			var got: Array[float] = []
			var size: Array[float] = []
			var way: Array[float] = []
			var sum := 0.0
			for j in 12000:
				var at := j * 0.05
				var v := Run._uneven(key, at, 0.05) if temp else Run._rush(key, at, 0.05)
				total += v / 12000 / 40
				sum = v if absf(v) > absf(sum) else sum
				strongest = maxf(strongest, absf(v))
				if v != 0.0:
					if run == 0.0:
						if began >= 0.0:
							got.append(at - began)
						began = at
					run += 0.05
				elif run > 0.0:
					size.append(run)
					way.append(sum)
					run = 0.0
					sum = 0.0
			gaps.append_array(got.slice(0, 25))
			lengths.append_array(size.slice(0, 25))
			ways.append_array(way.slice(0, 25))
		var what := "the Temp's steps" if temp else "the rush"
		t.check(gaps.size() == 1000 and told(gaps, 25) < 0.12 and told(lengths, 25) < 0.12 and told(ways, 25) < 0.12, "%s: one says nothing about the next (%.2f %.2f %.2f)" % [what, told(gaps, 25), told(lengths, 25), told(ways, 25)])
		var mean := 0.0
		for g in gaps:
			mean += g / gaps.size()
		var short := gaps.filter(func(g: float) -> bool: return g < mean * 0.4).size()
		var long := gaps.filter(func(g: float) -> bool: return g > mean * 2.0).size()
		t.check(short > 60 and long > 40, "%s: in clusters (%d of 1000) and after long quiet (%d), %.1f s apart on average" % [what, short, long, mean])
		t.check(strongest <= 1.0001, "never more than the host set")
		t.check(absf(total) < 0.01 if temp else total > 0.05 and total < 0.12, "%s: %.4f of its size on average" % [what, total])

## The longest and the quickest push over the wire, and a twitch: the screen shows the metres he makes, in the time he makes
## them, never back, never a jump, with his steps drawn to the same length.
func test_every_kind_of_push_over_the_wire(t: T) -> void:
	for metres: Vector2 in [Vector2(0.0, 0.0), Vector2(0.2, 0.4), Vector2(1.7, 2.0)]:
		var r := stare(0.08, 5.0, [], -1.0, metres, Vector2(0.25, 1.6))
		t.check(r.pushed > 0.0 and absf(r.behind) < 0.01 and r.shown_back < 0.001 and r.moves_seen == 0, "%s m: %s" % [metres, r])
		t.check(r.end >= metres.x - 0.01 and r.end <= metres.y + 0.01 and absf(r.told - r.end) < 0.011, "%.2f m shown, %.2f told" % [r.end, r.told])
		t.check(r.shown_step < 0.18, "no jump (%.2f m in a frame)" % r.shown_step)

func test_he_turns_to_whom_he_pushes_at_and_stops_short(t: T) -> void:
	var plan := Plans.plan("seed-1", 1)
	var ln := lane(plan, 5.0)
	var at: Move.Body = ln[0]
	var d: Vector2 = ln[1]
	var p := O.view("a", Move.Body.make(at.x + d.x, at.z + d.y, 0, 0.0), Entity.yaw_toward(-d.x, -d.y), false)
	var viewers: Array[Entity.PlayerView] = [p]
	for off: float in [PI / 2.0, -PI / 4.0, 2.4]:
		var o := O.hunter(plan, plan.entity_start)
		o.body = at
		o.yaw = Entity.yaw_toward(d.x, d.y) + off
		var early := false
		var close := INF
		for i in 100:
			var r := Entity.step_entity(plan, o, viewers, 0.05)
			Entity.struggle(plan, r, viewers, 0.05, null, Entity.Struggle.make(4.5, 0.65, 1.0, 0.5), false)
			o = r.state
			close = minf(close, Vector2(p.body.x - o.body.x, p.body.z - o.body.z).length())
			if not MH.of_type(r.events, "caught").is_empty():
				early = o.shove * 0.5 < Entity.SHOVE_LANDS - 0.001
				break
		var left := absf(angle_difference(o.yaw, Entity.yaw_toward(d.x, d.y)))
		t.check(not early and close > 0.59, "nose to nose he stops %.2f m short" % close)
		t.check(left < absf(off) - 1.0 or left < 0.05, "from %.1f rad off he ends %.2f off" % [off, left])
	# A friend with their back to him stands between him and the one who looks: he stops short of them and harms neither.
	var o := O.hunter(plan, plan.entity_start)
	o.body = at
	var far := O.view("far", Move.Body.make(at.x + 4.0 * d.x, at.z + 4.0 * d.y, 0, 0.0), Entity.yaw_toward(-d.x, -d.y), false)
	var near := O.view("near", Move.Body.make(at.x + 1.3 * d.x, at.z + 1.3 * d.y, 0, 0.0), Entity.yaw_toward(d.x, d.y), false)
	var both: Array[Entity.PlayerView] = [far, near]
	var closest := INF
	for i in 110:
		var r := Entity.step_entity(plan, o, both, 0.05)
		Entity.struggle(plan, r, both, 0.05, null, Entity.Struggle.make(4.5, 0.65, 2.0, 0.5), false)
		t.check(MH.of_type(r.events, "caught").is_empty(), "nobody is caught")
		o = r.state
		closest = minf(closest, Vector2(near.body.x - o.body.x, near.body.z - o.body.z).length())
	t.check(closest > 0.59 and closest < 0.75, "he stops %.2f m short of a friend in between" % closest)

## Nobody can learn the struggles of a held Orderly: their pause, metres, seconds and bracing are drawn each on its own.
func test_nothing_in_a_struggle_tells_of_the_next(t: T) -> void:
	var wait: Array[float] = []
	var dist: Array[float] = []
	var secs: Array[float] = []
	var lead: Array[float] = []
	var kinds := {"twitch": 0, "fast short": 0, "slow short": 0, "fast long": 0, "slow long": 0, "over a metre": 0, "bare": 0, "bare lunge": 0}
	for k in 60:
		for n in 25:
			var d := Entity.struggle_of("seed-%d/1-1" % k, n, 9.0, 2.0)
			wait.append(d.wait)
			dist.append(d.dist)
			secs.append(d.secs)
			lead.append(d.lead)
			var fast := d.secs < 0.6
			kinds["twitch" if d.dist == 0.0 else ("fast " if fast else "slow ") + ("short" if d.dist < 0.8 else "long")] += 1
			kinds["over a metre"] += 1 if d.dist > 1.0 else 0
			kinds["bare"] += 1 if d.lead == 0.0 else 0
			kinds["bare lunge"] += 1 if d.lead == 0.0 and d.dist > 0.0 else 0
			t.check(d.secs >= d.dist / Entity.STRUGGLE_FASTEST - 0.001 and d.secs >= Entity.SHOVE_LANDS and d.dist <= 2.0, "no faster and no farther than he can")
	for v: Array in [["pause", wait], ["metres", dist], ["seconds", secs], ["bracing", lead]]:
		t.check(told(v[1], 25) < 0.12, "the last %s says nothing about the next (%.2f)" % [v[0], told(v[1], 25)])
	for v: Array in [["pause and metres", wait, dist], ["metres and bracing", dist, lead], ["pause and bracing", wait, lead], ["pause and seconds", wait, secs]]:
		t.check(tied(v[1], v[2]) < 0.1, "%s are drawn apart (%.2f)" % [v[0], tied(v[1], v[2])])
	for k: String in kinds:
		t.check(kinds[k] >= 60, "%s: %d of 1500" % [k, kinds[k]])
	var mean := 0.0
	for w in wait:
		mean += w / wait.size()
	t.check(absf(mean - 9.0) < 0.6, "%.2f s apart on average" % mean)
	# The pause has no memory: of those not over after 5 s as many end in the next 5 as of all.
	var ends := func(from: float) -> float:
		var left := wait.filter(func(w: float) -> bool: return w >= from)
		return float(left.filter(func(w: float) -> bool: return w < from + 5.0).size()) / left.size()
	t.check(absf(ends.call(1.0) - ends.call(6.0)) < 0.07 and absf(ends.call(6.0) - ends.call(14.0)) < 0.1, "however long he is still, the next seconds are as likely (%.2f %.2f %.2f)" % [ends.call(1.0), ends.call(6.0), ends.call(14.0)])
	t.check(wait.min() >= 1.0 and wait.filter(func(w: float) -> bool: return w < 2.5).size() > 150 and wait.filter(func(w: float) -> bool: return w > 25.0).size() > 40, "one after the other, and a long nothing")

## In a run: a long stare is these struggles, one after the other, of the metres and seconds drawn; a look away in between
## does not bring the same one again.
func test_a_long_stare_is_the_drawn_struggles(t: T) -> void:
	var s := Run.with_resident_bursts(Run.create_run("seed-1", ["a", "b"] as Array[String]))
	var ln := lane(s.plan, 7.0)
	var at: Move.Body = ln[0]
	var d: Vector2 = ln[1]
	s.phase = &"away"
	s.players[0].aboard = false
	s.players[0].body = Move.Body.make(at.x + d.x * 6.8, at.z + d.y * 6.8, 0, 0.0)
	s.orderly = O.hunter(s.plan, s.plan.entity_start)
	s.orderly.body = at
	s.orderly.anim = &"walk"
	var key := Run.burst_key(s.plan, false)
	var n := 0
	var began := 0.0
	var from := at.x * d.x + at.z * d.y
	var clock := 0.0
	while clock < 60.0 and n < 6:
		clock += 0.05
		var was := s.orderly
		s = Run.step_run(s, [Run.PlayerInput.make("a", s.players[0].body, 1.65, Entity.yaw_toward(-d.x, -d.y), 0.0, 90.0, 70.0)] as Array[Run.PlayerInput], 0.05).state
		var o := s.orderly
		t.eq(o.anim, &"walk", "he keeps the stride he was held in")
		if o.shove > 0.0 and was.shove == 0.0:
			var want := Entity.struggle_of(key, n, 9.0, 2.0)
			t.check(absf(clock - 0.05 - began - want.wait) < 0.16, "number %d after %.2f s of its %.2f" % [n, clock - 0.05 - began, want.wait])
		if was.shove > 0.0 and o.shoves > was.shoves or o.shove >= 1.0 and was.shove < 1.0:
			var want := Entity.struggle_of(key, n, 9.0, 2.0)
			var to := o.body.x * d.x + o.body.z * d.y
			t.check(absf(to - from - o.shove_len) < 0.01 and o.shove_len <= want.dist + 0.001, "number %d got %.2f m of %.2f" % [n, to - from, want.dist])
			from = to
			began = clock
			n += 1
	t.check(n >= 3, "%d struggles in %.0f s" % [n, clock])
	var before := s.orderly.shoves
	s.orderly.hold_age = 0.5
	s.orderly.shove = 0.0
	for i in 10:
		s = Run.step_run(s, [Run.PlayerInput.make("a", s.players[0].body, 1.65, Entity.yaw_toward(d.x, d.y), 0.0, 90.0, 70.0)] as Array[Run.PlayerInput], 0.05).state
	t.eq(s.orderly.shoves, before + 1, "a look away cuts one off for good")

## A crew of one. Every lunge that can reach them comes after his shoulders were loaded for as long as it takes to see that and
## walk away; one out of nothing only from where nobody could run into it. How far he comes is what it is for a crew.
func test_alone_he_braces_before_what_can_reach(t: T) -> void:
	var plan := Plans.plan("seed-1", 1)
	var ln := lane(plan, 7.0)
	var at: Move.Body = ln[0]
	var d: Vector2 = ln[1]
	var hits := 0
	var bare := 0
	var hushed := 0
	for n in 240:
		var draw := Entity.struggle_of("alone/1-1", n, 18.0, 2.0, true)
		t.check(draw.dist == Entity.struggle_of("alone/1-1", n, 18.0, 2.0).dist, "as far as with a crew")
		var gap: float = [0.7, 1.2, 1.8, 2.4, 6.5][n % 5]
		var viewers: Array[Entity.PlayerView] = [O.view("a", Move.Body.make(at.x + d.x * gap, at.z + d.y * gap, 0, 0.0), Entity.yaw_toward(-d.x, -d.y), false)]
		var o := O.hunter(plan, plan.entity_start)
		o.body = at
		var loaded := 0.0
		for i in ceili((draw.wait + draw.secs) / 0.05) + 1:
			var r := Entity.step_entity(plan, o, viewers, 0.05)
			Entity.struggle(plan, r, viewers, 0.05, null, draw, false)
			o = r.state
			loaded += 0.05 if o.strain >= 0.99 else 0.0
			if not MH.of_type(r.events, "caught").is_empty():
				hits += 1
				t.check(draw.lead > 0.0 and loaded >= 1.55, "number %d from %.1f m: his shoulders were loaded for %.2f s" % [n, gap, loaded])
				break
		if draw.dist > 0.0 and draw.lead == 0.0:
			var went := Vector2(o.body.x - at.x, o.body.z - at.z).length()
			if gap < 3.0:
				hushed += 1
				t.check(went < 0.001, "number %d: nothing out of nothing at %.1f m" % [n, gap])
			elif went > 0.0:
				bare += 1
	t.check(hits > 30 and bare >= 5 and hushed > 20, "%d catches, %d out of nothing from afar, %d kept back" % [hits, bare, hushed])

## Whoever sprints into one that came out of nothing, from farther than it could reach, is not caught by it.
func test_alone_nothing_out_of_nothing_catches(t: T) -> void:
	var plan := Plans.plan("seed-1", 1)
	var ln := lane(plan, 7.0)
	var at: Move.Body = ln[0]
	var d: Vector2 = ln[1]
	var close := 0
	for n in 240:
		var draw := Entity.struggle_of("alone/1-1", n, 18.0, 2.0, true)
		if draw.dist < 0.6 or draw.lead > 0.0:
			continue
		var gap := draw.dist + Entity.CATCH_RANGE + Entity.ALONE_WALKS_IN * draw.secs + 0.1
		var o := O.hunter(plan, plan.entity_start)
		o.body = at
		var least := INF
		for i in ceili((draw.wait + draw.secs) / 0.05):
			if o.shove > 0.0:
				gap = maxf(gap - 5.0 * 0.05, 0.7 + Vector2(o.body.x - at.x, o.body.z - at.z).length())
			var viewers: Array[Entity.PlayerView] = [O.view("a", Move.Body.make(at.x + d.x * gap, at.z + d.y * gap, 0, 0.0), Entity.yaw_toward(-d.x, -d.y), false)]
			var r := Entity.step_entity(plan, o, viewers, 0.05)
			Entity.struggle(plan, r, viewers, 0.05, null, draw, false)
			o = r.state
			least = minf(least, gap - Vector2(o.body.x - at.x, o.body.z - at.z).length())
			t.check(MH.of_type(r.events, "caught").is_empty(), "number %d catches nobody" % n)
		close += 1 if least < Entity.CATCH_RANGE else 0
	t.check(close >= 5, "%d of them were run into" % close)

## Whoever walks back when they see him brace gets away, over a slow line too; whoever stands is caught.
func test_alone_there_is_time_to_walk_away(t: T) -> void:
	for gap: float in [0.5, 0.8, 1.2, 2.0]:
		for how: Array in [[Vector2(1.7, 2.0), Vector2(0.37, 0.6)], [Vector2(0.4, 0.9), Vector2(0.25, 0.5)]]:
			for wire: Array in [[0.08, 0.35], [0.2, 0.35], [0.2, 0.6]]:
				var r := stare(wire[0], gap, [], -1.0, how[0], how[1], true, wire[1])
				t.check(r.pushed > 0.0 and r.away > 1.0 and r.caught < 0.0, "from %.1f m, %d ms, after %.2f s, %s m: %s" % [gap, wire[0] * 1000, wire[1], how[0], r])
	t.check(stare(0.2, 1.2, [], -1.0, Vector2(1.7, 2.0), Vector2(0.37, 0.6), true).caught > 0.0, "standing still he is caught")

## Alone, too, his shoulders promise nothing: some of it comes to nothing, and neither that nor the pause after it can be told.
func test_alone_a_brace_promises_nothing(t: T) -> void:
	var braced: Array[float] = []
	var after: Array[float] = []
	var lead: Array[float] = []
	var wait: Array[float] = []
	var twice := 0
	for k in 80:
		var last := -1.0
		var row: Array[float] = []
		for n in 60:
			var draw := Entity.struggle_of("seed-%d/1-1" % k, n, 18.0, 2.0, true)
			if last >= 0.0:
				after.append(draw.wait)
				braced.append(last)
				last = -1.0
			if draw.lead > 0.0:
				last = 1.0 if draw.dist > 0.0 else 0.0
				twice += 1 if last == 0.0 and not row.is_empty() and row[-1] == 0.0 else 0
				row.append(last)
				lead.append(draw.lead)
				wait.append(draw.wait)
	var nothing := float(braced.count(0.0)) / braced.size()
	t.check(nothing > 0.25 and nothing < 0.45 and twice > 100, "%.2f of the braces come to nothing, %d times two running" % [nothing, twice])
	t.check(tied(braced, after) < 0.08, "the pause after says nothing of what it was (%.2f)" % tied(braced, after))
	t.check(lead.min() >= Entity.ALONE_LEAD.x and lead.max() > Entity.ALONE_LEAD.y - 0.05, "he braces %.2f to %.2f s" % [lead.min(), lead.max()])
	t.check(wait.filter(func(w: float) -> bool: return w < 6.0).size() > 200 and wait.filter(func(w: float) -> bool: return w > 45.0).size() > 100, "soon again, and a long nothing")

## How long he braces says nothing about what comes: in every stretch of lengths as many come to nothing, and as many reach.
func test_the_length_of_a_brace_tells_nothing(t: T) -> void:
	for alone: bool in [true, false]:
		var from := Entity.ALONE_LEAD.x if alone else 0.1
		var wide := (Entity.ALONE_LEAD.y - Entity.ALONE_LEAD.x if alone else 1.1) / 4.0
		var all: Array[int] = [0, 0, 0, 0]
		var lunges: Array[int] = [0, 0, 0, 0]
		var reach: Array[int] = [0, 0, 0, 0]
		for k in 400:
			for n in 30:
				var draw := Entity.struggle_of("seed-%d/1-1" % k, n, 18.0 if alone else 9.0, 2.0, alone)
				if draw.lead <= 0.0 or not alone and draw.wait < 1.3:
					continue
				var b := clampi(int((draw.lead - from) / wide), 0, 3)
				all[b] += 1
				lunges[b] += 1 if draw.dist > 0.0 else 0
				reach[b] += 1 if draw.dist >= 1.1 else 0
		for b in 4:
			var one := float(lunges[b]) / all[b]
			var far := float(reach[b]) / all[b]
			t.check(all[b] > 1000 and absf(one - (1.0 - Entity.STRUGGLE_TWITCH)) < 0.05 and absf(far - 0.21) < 0.05, "alone %s, braces from %.2f s: %.2f are lunges, %.2f reach two metres" % [alone, from + b * wide, one, far])

## Until the instant he moves nothing in him, and so nothing that is sent, drawn or heard, tells a feint from a lunge.
func test_a_feint_braces_as_a_lunge_does(t: T) -> void:
	var plan := Plans.plan("seed-1", 1)
	var ln := lane(plan, 5.0)
	var at: Move.Body = ln[0]
	var d: Vector2 = ln[1]
	for alone: bool in [true, false]:
		var rows := []
		for metres: float in [0.0, 1.8]:
			var draw := Entity.Struggle.make(4.0, 2.4, metres, 0.5)
			draw.alone = alone
			var o := O.hunter(plan, plan.entity_start)
			o.body = at
			o.yaw = Entity.yaw_toward(d.x, d.y) + 0.7
			var viewers: Array[Entity.PlayerView] = [O.view("a", Move.Body.make(at.x + d.x * 2.0, at.z + d.y * 2.0, 0, 0.0), Entity.yaw_toward(-d.x, -d.y), false)]
			var row := []
			var braced := 0
			for i in 80:
				var r := Entity.step_entity(plan, o, viewers, 0.05)
				Entity.struggle(plan, r, viewers, 0.05, null, draw, false)
				o = r.state
				braced += 1 if o.strain > 0.0 else 0
				var seen := [r.events.size()]
				for p: Dictionary in o.get_property_list():
					if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not o.get(p["name"]) is Object:
						seen.append([p["name"], o.get(p["name"])])
				seen.append([o.body.x, o.body.z])
				row.append(str(seen))
			t.check(braced > 40, "he braced for %d ticks" % braced)
			rows.append(row)
		for i in 80:
			if rows[0][i] != rows[1][i]:
				t.check(false, "alone %s, tick %d: %s | %s" % [alone, i, rows[0][i], rows[1][i]])
				break
