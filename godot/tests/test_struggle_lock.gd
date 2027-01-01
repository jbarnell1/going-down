# A struggle of the held Orderly keeps the numbers it was drawn with. A setting changed in its pause, its brace or its push, and
# somebody who comes or goes then, count from the next one; switched off, it is over where he stands and catches nobody.
extends RefCounted

const T = preload("res://tests/t.gd")
const B = preload("res://tests/test_resident_bursts.gd")
const O = preload("res://tests/prop_orderly_fix.gd")
const MH = preload("res://tests/prop_minder_hunt.gd")
const Run = preload("res://sim/run.gd")
const Entity = preload("res://sim/entity.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Host = preload("res://net/host.gd")
const Protocol = preload("res://net/protocol.gd")
const DT := 0.05

## "a" stands `gap` metres before him in a long lane and never looks away; "b", if there is one, is in the lift.
class Stare:
	var s: Run.RunState
	var d: Vector2
	var caught := false
	var braced := false
	## One row a tick: everything in him that the struggle makes.
	var rows: Array[String] = []

	func _init(crew: Array, gap: float, n: int, v: Dictionary) -> void:
		var ids: Array[String] = []
		ids.assign(crew)
		s = Run.with_resident_bursts(Run.create_run("seed-1", ids))
		s.tuning = Settings.make(v)
		var ln := B.lane(s.plan, 7.0)
		var at: Move.Body = ln[0]
		d = ln[1]
		s.phase = &"away"
		s.players[0].aboard = false
		s.players[0].body = Move.Body.make(at.x + d.x * gap, at.z + d.y * gap, 0, 0.0)
		s.orderly = O.hunter(s.plan, s.plan.entity_start)
		s.orderly.body = at
		s.orderly.shoves = n

	func step() -> void:
		var had_brace := s.orderly.strain > 0.0
		var r := Run.step_run(s, [Run.PlayerInput.make("a", s.players[0].body, 1.65, Entity.yaw_toward(-d.x, -d.y), 0.0, 90.0, 70.0)] as Array[Run.PlayerInput], DT)
		s = r.state
		var o := s.orderly
		if o.strain > 0.0 and not had_brace:
			braced = true
		caught = caught or not MH.of_type(r.events, "caught").is_empty()
		rows.append("%d %.4f %.4f %.4f %.4f %.4f %.4f %.4f %s" % [o.shoves, o.hold_age, o.strain, o.shove, o.shove_len, o.shove_secs, o.pull, o.body.x * d.x + o.body.z * d.y, o.shove_target])

	func now(v: Dictionary) -> void:
		s = s.copy()
		s.tuning = Settings.make(v)

	## Somebody has left the game, or is back in it.
	func away(who: int, gone: bool) -> void:
		s = s.copy()
		s.players[who] = s.players[who].copy()
		s.players[who].gone = gone

	func draw(n: int, mean: float, longest: float, alone: bool) -> Entity.Struggle:
		return Entity.struggle_of(Run.burst_key(s.plan, false), n, mean, longest, alone)

## The first struggle at or after `from` with a brace and a push of at least a metre, neither too soon nor too late.
static func good(mean: float, alone: bool) -> int:
	var key := Run.burst_key(B.Plans.plan("seed-1", 1), false)
	for n in 5000:
		var draw := Entity.struggle_of(key, n, mean, 2.0, alone)
		if draw.lead > 0.7 and draw.dist > 1.0 and draw.secs > 0.4 and draw.wait > draw.lead + 2.0 and draw.wait < 12.0:
			return n
	return -1

## When in it the change comes: seconds of the hold.
static func moments(draw: Entity.Struggle) -> Dictionary:
	return {"pause": (draw.wait - draw.lead) * 0.5, "brace": draw.wait - draw.lead * 0.5, "push": draw.wait + draw.secs * 0.5}

func test_a_changed_setting_waits_for_the_next(t: T) -> void:
	for alone: bool in [true, false]:
		var crew: Array = ["a"] if alone else ["a", "b"]
		var hold := &"orderly.hold_alone" if alone else &"orderly.hold"
		var n := good(18.0, alone)
		for to: Dictionary in [{hold: 3.0}, {hold: 30.0}, {&"orderly.struggle": 0.5}, {&"orderly.struggle": 1.2, hold: 5.0}]:
			for phase: String in ["pause", "brace", "push"]:
				var plain := Stare.new(crew, 6.0, n, {hold: 18.0})
				var other := Stare.new(crew, 6.0, n, {hold: 18.0})
				var draw := plain.draw(n, 18.0, 2.0, alone)
				var at: float = moments(draw)[phase]
				var clock := 0.0
				while plain.s.orderly.shoves == n and clock < 20.0:
					if clock < at and clock + DT >= at:
						other.now(to.merged({hold: 18.0}))
					clock += DT
					plain.step()
					other.step()
				t.check(clock < 19.0 and plain.rows == other.rows, "crew of %d, %s in the %s: this one is as it was drawn (%s | %s)" % [crew.size(), to, phase, plain.rows[-1], other.rows[-1]])
				var next := other.draw(n + 1, to.get(hold, 18.0), to.get(&"orderly.struggle", 2.0), alone)
				other.step()
				var on := other.s.orderly.struggle_on
				t.check(on != null and on.n == n + 1 and on.wait == next.wait and on.dist == next.dist and on.lead == next.lead and on.secs == next.secs, "crew of %d, %s in the %s: the next has the new numbers (%s, %d)" % [crew.size(), to, phase, [on.n, on.wait, on.dist, on.lead, on.secs] if on != null else [], n])

## Alone and in his reach, the pause made short when he has been held for almost all of the new one already: he still braces as
## long as was drawn before anybody is caught.
func test_no_catch_without_a_brace_whenever_the_pause_is_made_short(t: T) -> void:
	var key := Run.burst_key(B.Plans.plan("seed-1", 1), false)
	var hits := 0
	var tried := 0
	for n in 200 if t.quick else 400:
		var draw := Entity.struggle_of(key, n, 60.0, 2.0, true)
		if draw.lead <= 0.0 or draw.dist < 0.6 or draw.wait < draw.lead + 4.0 or draw.wait > 20.0:
			continue
		for to: float in [3.0, 9.0]:
			var at := Entity.struggle_of(key, n, to, 2.0, true).wait - 0.1 - fmod(n * 0.37, 0.6)
			if at < 0.0 or at > draw.wait - draw.lead - 0.3:
				continue
			tried += 1
			var x := Stare.new(["a"], 1.2, n, {&"orderly.hold_alone": 60.0})
			# As if he had been held so long already; the first tick draws it.
			x.s.orderly.hold_age = at
			x.step()
			x.now({&"orderly.hold_alone": to})
			var braced_for := 0.0
			for i in 480:
				if x.s.orderly.shoves != n or x.caught:
					break
				x.step()
				braced_for += DT if x.s.orderly.strain > 0.0 else 0.0
			if x.caught:
				hits += 1
				t.check(braced_for > draw.lead - 2.5 * DT, "number %d, 60 to %.0f s: caught after a brace of %.2f s, it was drawn with %.2f" % [n, to, braced_for, draw.lead])
	t.check(tried > 4 and hits * 2 > tried, "%d of them, %d catches" % [tried, hits])

func test_switched_off_it_is_over_at_once(t: T) -> void:
	for alone: bool in [true, false]:
		var crew: Array = ["a"] if alone else ["a", "b"]
		var n := good(18.0 if alone else 9.0, alone)
		for phase: String in ["pause", "brace", "push"]:
			var x := Stare.new(crew, 1.6, n, {})
			var draw := x.draw(n, 18.0 if alone else 9.0, 2.0, alone)
			# In a push before it can reach.
			var at: float = moments(draw)[phase] if phase != "push" else draw.wait + 0.15
			var clock := 0.0
			while clock < at:
				clock += DT
				x.step()
			var had := x.s.orderly
			t.check(not x.caught and (phase != "brace" or had.strain > 0.0) and (phase != "push" or had.shove > 0.0), "in the %s of it" % phase)
			x.now({&"orderly.struggle": 0.0})
			for i in 200:
				x.step()
				var o := x.s.orderly
				if o.strain != 0.0 or o.shove != 0.0 or o.body.x != had.body.x or o.body.z != had.body.z or o.struggle_on != null:
					t.check(false, "off in the %s: tick %d %s" % [phase, i, x.rows[-1]])
					break
			t.check(not x.caught and x.s.orderly.held, "nobody is caught, and he is held")
			x.now({})
			x.step()
			t.eq(x.s.orderly.struggle_on.n, n + 1, "on again it is another")

## A crew that has become one, and one that has become a crew, in the middle of one: it stays what it was, the next is the other
## kind. One that was drawn for a crew catches nobody who is alone by now.
func test_who_comes_and_goes_counts_from_the_next(t: T) -> void:
	for alone: bool in [true, false]:
		var n := good(18.0 if alone else 9.0, alone)
		for phase: String in ["pause", "brace", "push"]:
			var plain := Stare.new(["a", "b"], 6.0, n, {})
			var other := Stare.new(["a", "b"], 6.0, n, {})
			if alone:
				plain.away(1, true)
				other.away(1, true)
			var at: float = moments(plain.draw(n, 18.0 if alone else 9.0, 2.0, alone))[phase]
			var clock := 0.0
			while plain.s.orderly.shoves == n and clock < 20.0:
				if clock < at and clock + DT >= at:
					other.away(1, not alone)
				clock += DT
				plain.step()
				other.step()
			t.check(clock < 19.0 and plain.rows == other.rows, "alone at first: %s, changed in the %s: as it was drawn" % [alone, phase])
			other.step()
			t.eq(other.s.orderly.struggle_on.alone, not alone, "the next is the other kind")
	var crew_hits := 0
	for n in 60:
		var draw := Entity.struggle_of(Run.burst_key(B.Plans.plan("seed-1", 1), false), n, 9.0, 2.0)
		if draw.dist < 0.6 or draw.wait > 15.0:
			continue
		for leaves: bool in [false, true]:
			var x := Stare.new(["a", "b"], 1.2, n, {})
			for i in ceili((draw.wait + draw.secs) / DT) + 1:
				if leaves and i == int((draw.wait - 0.1) / DT):
					x.away(1, true)
				if x.s.orderly.shoves == n and not x.caught:
					x.step()
			crew_hits += 1 if x.caught and not leaves else 0
			t.check(not (leaves and x.caught), "number %d: left alone in the last moment, not caught" % n)
	t.check(crew_hits > 5, "as a crew %d are caught" % crew_hits)

## Which way he strains, and how far, is drawn by itself and says nothing about what comes. It is sent with the brace.
func test_the_side_he_strains_to_tells_nothing(t: T) -> void:
	for alone: bool in [true, false]:
		var pull: Array[float] = []
		var side: Array[float] = []
		var size: Array[float] = []
		var against := {"pause": [] as Array[float], "metres": [] as Array[float], "seconds": [] as Array[float], "bracing": [] as Array[float], "comes to something": [] as Array[float]}
		for k in 120:
			for n in 25:
				var draw := Entity.struggle_of("side-%d/1-1" % k, n, 9.0, 2.0, alone)
				pull.append(draw.pull)
				side.append(signf(draw.pull))
				size.append(absf(draw.pull))
				against["pause"].append(draw.wait)
				against["metres"].append(draw.dist)
				against["seconds"].append(draw.secs)
				against["bracing"].append(draw.lead)
				against["comes to something"].append(1.0 if draw.dist > 0.0 else 0.0)
		for what: String in against:
			t.check(B.tied(side, against[what]) < 0.06 and B.tied(size, against[what]) < 0.06, "the side and the %s (%.3f, %.3f)" % [what, B.tied(side, against[what]), B.tied(size, against[what])])
		t.check(B.told(side, 25) < 0.08 and B.told(size, 25) < 0.08, "one says nothing about the next")
		t.check(size.min() >= 0.7 and size.max() <= 1.0 and absf(float(side.count(1.0)) / side.size() - 0.5) < 0.04, "always enough to be seen, as often to either side")
	var x := Stare.new(["a"], 6.0, good(18.0, true), {})
	while x.s.orderly.strain <= 0.0:
		x.step()
	var c := Protocol._V.new()
	var h := preload("res://tests/net_harness.gd").new("side", 1, preload("res://tests/net_harness.gd").zero())
	h.host.state = x.s
	var sent := Protocol.dec_world(c, Protocol.enc_world(h.host.world()))
	t.check(not c.bad and absf(float(sent.get("pull", 0.0)) - x.s.orderly.struggle_on.pull) < 0.001, "it goes over the wire: %s" % sent.get("pull"))

## His rushes and the Temp's uneven steps have nothing to lock: when they come is the clock and the floor, never a setting. Between
## two changes of the setting the pace is one of the two that the settings give, and switched off there is none.
func test_when_he_rushes_is_no_setting(t: T) -> void:
	for what: StringName in [&"orderly.rush", &"temp.lurch"]:
		var lo: float = 5.0 if what == &"orderly.rush" else 10.0
		var hi: float = 7.0 if what == &"orderly.rush" else 25.0
		var ids: Array[String] = ["a", "b"]
		var s := Run.with_resident_bursts(Run.create_run("seed-1", ids))
		s.orderly = O.hunter(s.plan, s.plan.entity_start)
		s.orderly.held = false
		var on := 0
		for i in 2400:
			s.orderly.t = i * DT
			var pace := {}
			for v: float in [0.0, lo, hi]:
				s.tuning = Settings.make({what: v})
				pace[v] = Run._lit_hunt(s, s.orderly, DT, false) if what == &"orderly.rush" else Run._chase_pace(s, false, s.orderly, DT)
			var still: float = pace[0.0]
			var a := absf(float(pace[lo]) - still) > 0.0001
			var b := absf(float(pace[hi]) - still) > 0.0001
			on += 1 if a else 0
			if a != b:
				t.check(false, "%s, %.2f s: %s" % [what, i * DT, pace])
				break
		t.check(on > 60 and on < 2300, "%s: %d ticks of it" % [what, on])
