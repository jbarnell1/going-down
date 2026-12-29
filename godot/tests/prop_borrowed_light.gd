# BL1: the Reactor's required job from the second visit on, borrowed light (sim/dangers/borrowed_light.gd). Where it stands, its
# rules, that the first Reactor and the four are what they were, that nobody is ever stuck, the lift, and the wire. The settings
# are tests/test_danger_borrowed_light.gd's, the screen's side tests/test_borrowed_light_view.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Station = preload("res://sim/station.gd")
const Sight = preload("res://sim/sight.gd")
const SR = preload("res://sim/station_floor.gd")
const Dangers = preload("res://sim/dangers.gd")
const Rules = preload("res://sim/dangers/borrowed_light.gd")
const Assignment = preload("res://sim/assignment.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Settings = preload("res://sim/settings.gd")
const PS = preload("res://tests/prop_station.gd")
const Crews = preload("res://tests/prop_station_crews.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Me = preload("res://tests/prop_borrowed_light.gd")

const DT := 0.05
const EYE := 1.65

static func _rules(jobs: bool, depth := 14, kinds: Array = []) -> HostRules:
	var rules := PS.rules(depth, true)
	rules.assignments = jobs
	rules.dangers = Dangers.resolve(kinds)
	rules.reactor_seek = true
	rules.add_engine_solid()
	return rules

## A crew that stands where it is put, presses and holds what it is told; whoever is in `gone` sends nothing. Nobody is
## caught while `safe`.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var at := {}
	var press := {}
	var use := {}
	var call := {}
	var gone := {}
	var safe := true
	var events: Array[Dictionary] = []

	func _init(seed: String, ids: Array[String], depth := 14, tuning := {}, jobs := true, kinds: Array = []) -> void:
		rules = Me._rules(jobs, depth, kinds)
		s = rules.prepare(Run.create_run(seed, ids, rules.deck, true, true, true))
		if not tuning.is_empty():
			s = Run.with_tuning(s, tuning)
		tick(2)

	func tick(n := 1) -> void:
		for _k in n:
			var ins: Array[Run.PlayerInput] = []
			for p in s.players:
				if gone.has(p.id):
					continue
				var b: Array = at.get(p.id, [p.body, 0.0])
				var i := Run.PlayerInput.make(p.id, b[0], EYE, b[1], 0.0, 90.0, 70.0)
				i.use = use.get(p.id, false)
				i.call = call.get(p.id, false)
				if press.has(p.id):
					i.inv_op = &"lock"
					i.inv_arg = press[p.id]
				ins.append(i)
			press = {}
			if safe and s.station != null:
				for p in s.players:
					station().grace[p.id] = s.t + 1000.0
			var r := rules.step(s, ins, DT)
			s = r.state
			events.append_array(r.events)

	func station() -> SR.StationFloor:
		return s.station

	func levers() -> Array[Dictionary]:
		return Rules.levers_of(s.dangers.records)

	func lit() -> int:
		return Rules.lit(levers())

	func job() -> Dictionary:
		return Assignment.of_floor(s.dangers)

	func put(id: String, at2: Vector2, yaw := 0.0) -> void:
		at[id] = [Move.Body.make(at2.x, at2.y, 0, 0.0), yaw]

	## In the middle of a cell of section `which`.
	func into(id: String, which: int, nth := 0) -> void:
		var of := Rules.sections(s.plan, Rules.rows_of(levers()))
		var cells: Array = of.keys().filter(func(c: Vector2i) -> bool: return of[c] == which and Floor.is_walkable(s.plan, 0, c.x, c.y))
		var c: Vector2i = cells[nth % cells.size()]
		put(id, Vector2(c.x + 0.5, c.y + 0.5) * Station.CELL)

	## Into the hall, and the lights out at once.
	func cut() -> void:
		var was: Variant = at.get(s.players[0].id)
		put(s.players[0].id, (s.plan.station["hall"] as Rect2).get_center() + Vector2(0, 3))
		for _k in 200:
			tick()
			if station().power != SR.Power.NORMAL:
				break
			if station().hold_left > 0.0:
				station().hold_left = DT * 0.5
		if was != null:
			at[s.players[0].id] = was

	func by(id: String, line: int, south: bool) -> void:
		var rec := levers()[line]
		var spot := Rules.stand(rec, south)
		var hand := Rules.point_of(rec, Rules.LEVER_AT)
		put(id, spot, atan2(spot.x - hand.x, spot.y - hand.z))

	## Holds the lever for `secs` from where it stands; the number is what that player's screen offers.
	func pull(id: String, line: int, south: bool, secs := -1.0) -> void:
		by(id, line, south)
		press[id] = offered(line)
		use[id] = true
		tick(roundi((secs if secs >= 0.0 else Rules.held_for(line)) / DT) + 1)
		use[id] = false
		tick()

	## F's number at that lever, as the screen gives it (client/dangers/borrowed_light_view.gd).
	func offered(line: int) -> int:
		return Rules.thing(line, Rules.target(line, lit()) if Rules.target(line, lit()) >= 0 else maxi(lit(), 0))

	## Section by section to the panel.
	func bring(id: String) -> int:
		var pulls := 0
		while lit() > Rules.A and pulls < 4:
			pull(id, lit() - 1, false)
			pulls += 1
		return pulls

	func fall(id: String) -> void:
		var i := Dangers._index_of(s.players, id)
		s = s.copy()
		s.players = s.players.duplicate()
		Run._go_down(s, s.players, i, s.t, &"catch", events)

	func cues() -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerCue" and str(e["kind"]) == Rules.KIND).map(func(e: Dictionary) -> String: return str(e["cue"]))

# --- where -----------------------------------------------------------------------------------------------------------

func test_every_later_reactor_has_its_two_levers(t: T) -> void:
	var none: Array[String] = []
	var bad := {"bodies in A": 0, "panel in A": 0, "C too short": 0, "C without lamps": 0, "a section missing": 0, "shut off": 0, "in the four's way": 0, "by the fuse": 0, "by a body": 0, "same": 0, "steam": 0}
	var grown := 0
	var near := 0
	var seven := 0
	var ms := 0
	for i in 40 if t.quick else 300:
		var depth: int = [14, 21, 28][i % 3]
		var kinds: Array = ["steam"] if i % 2 == 0 else []
		var at0 := Time.get_ticks_usec()
		var rig := Rig.new("bl-%d" % i, ["a"] as Array[String], depth, {}, true, kinds)
		ms = maxi(ms, (Time.get_ticks_usec() - at0) / 1000)
		var levers := rig.levers()
		if levers.is_empty():
			none.append("bl-%d/%d" % [i, depth])
			continue
		var plan := rig.s.plan
		var of := Rules.sections(plan, Rules.rows_of(levers))
		for b: Dictionary in plan.station["bodies"]:
			bad["bodies in A"] += 1 if int(of[Station.cell_of(b["at"].x, b["at"].z)]) == Rules.A else 0
			for l in levers:
				bad["by a body"] += 1 if Vector2(b["at"].x - l["x"], b["at"].z - l["z"]).length() < 1.2 else 0
		bad["panel in A"] += 1 if int(of[Station.cell_of(rig.station().cabinet.x, rig.station().cabinet.z)]) != Rules.A or int(of[Vector2i(plan.landing.x, plan.landing.y)]) != Rules.A else 0
		for which in 3:
			bad["a section missing"] += 1 if not of.values().has(which) else 0
		# The far lever keeps off the hall's middle, where the four go back to, and C is still a section: hall, and lamps of its own.
		var middle: Rect2 = plan.station["hall"]
		var off := middle.get_center().y - float(levers[1]["z"])
		near += 1 if off < 6.0 else 0
		seven += 1 if off >= Rules.OFF_MIDDLE else 0
		bad["C too short"] += 1 if float(levers[1]["z"]) - middle.position.y < 6.0 else 0
		var table: PackedFloat64Array = levers[0]["k"]["lamps"]
		var own := 0
		for k in range(0, table.size(), Rules.LAMP_ROW):
			own += 1 if int(table[k + 2]) == Rules.C else 0
		bad["C without lamps"] += 1 if own < 3 else 0
		# Every cell of the hall and every way between cells is walked past the posts, and the four's middle ways too.
		var solids := Run.solids_in(rig.s)
		for l in levers:
			var box := Rules.box_of(l)
			for south: bool in [true, false]:
				var p := Rules.stand(l, south)
				bad["shut off"] += 1 if not Move.clear_at(plan, solids, 0, p.x, p.y, 0.3) else 0
				bad["by the fuse"] += 1 if Vector2(p.x - rig.station().fuse.x, p.y - rig.station().fuse.z).length() < SR.USE_REACH else 0
			for g: Dictionary in plan.station["growths"]:
				grown += 1 if Vector2(g["at"].x - l["x"], g["at"].z - l["z"]).length() < 1.2 else 0
			var hall: Rect2 = plan.station["hall"]
			for x in range(roundi(hall.position.x / 2.0), roundi(hall.end.x / 2.0)):
				var mid := Station.wc(x)
				bad["in the four's way"] += 1 if mid + SR.RADIUS > box[0] and mid - SR.RADIUS < box[2] else 0
			for r: Dictionary in rig.s.dangers.records:
				if str(r["kind"]) == "steam" and int(r["n"][4]) == 0:
					bad["steam"] += 1 if box[3] + 0.8 > float(r["n"][1]) and box[1] - 0.8 < float(r["n"][3]) and box[2] + 0.5 > float(r["n"][0]) and box[0] - 0.5 < float(r["n"][2]) else 0
		var again := Rig.new("bl-%d" % i, ["a", "b"] as Array[String], depth, {}, true, kinds)
		bad["same"] += 1 if again.levers().map(func(l: Dictionary) -> Array: return [l["x"], l["z"], l["yaw"]]) != levers.map(func(l: Dictionary) -> Array: return [l["x"], l["z"], l["yaw"]]) else 0
	t.eq(none, [] as Array[String], "every later Reactor has the job")
	for what: String in bad:
		t.eq(bad[what], 0, what)
	t.check(grown <= (2 if t.quick else 9), "a growth hangs before %d signs" % grown)
	t.check(near <= (5 if t.quick else 25), "the far lever is within 6 m of the hall's middle on %d floors" % near)
	t.note("the far lever 7 m or more from the hall's middle on %d floors, less than 6 on %d; a growth by %d levers; a floor is laid in %d ms at the most" % [seven, near, grown, ms])

# --- the first Reactor, and no job -------------------------------------------------------------------------------------

## The whole of the station's rules at the end of each tick, a crew of bots playing it.
static func _played(seed: String, depth: int, jobs: bool, secs: float) -> Array:
	var rules := _rules(jobs, depth)
	var s := rules.prepare(Run.create_run(seed, ["p0", "p1", "p2"] as Array[String], rules.deck, true, true, true))
	var mind := Crews.Bot.station_mind(&"sensible")
	var lines := PackedStringArray()
	for k in int(secs / DT):
		s = rules.step(s, Crews.Bot.station_inputs(s, mind, DT), DT).state
		if s.station == null:
			break
		var st: SR.StationFloor = s.station
		lines.append(str([st.power, st.holder, st.awake, st.bodies.map(func(b: SR.Body4) -> Array: return [b.phase, b.body.x, b.body.z, b.yaw]),
			s.players.map(func(p: Run.RunPlayer) -> Array: return [p.status, p.body.x, p.body.z]), s.phase]))
	return ["\n".join(lines), s]

func test_the_first_reactor_is_what_it_was(t: T) -> void:
	for i in 2 if t.quick else 8:
		var off := _played("bl-first-%d" % i, 7, false, 130.0)
		var on := _played("bl-first-%d" % i, 7, true, 130.0)
		t.check(off[0].length() > 10000 and off[0] == on[0], "%d: the first Reactor, step for step" % i)
		t.check(Assignment.of_floor(on[1].dangers).is_empty() and not Run.job_missing(on[1]), "%d: and it has no job" % i)
		t.eq(Dangers.block(on[1]).get("r", []) if Dangers.block(on[1]) is Dictionary else [], [], "%d: nothing is sent for it" % i)
	var rig := Rig.new("bl-none", ["a"] as Array[String], 14, {}, false)
	t.check(rig.s.dangers == null or rig.levers().is_empty(), "without required jobs no later one has it either")

# --- the four ------------------------------------------------------------------------------------------------------------

## With the job on and off, step for step, while the crew does the same things at the same places; with it on they work the
## levers besides (off, the same presses ask for nothing). The one thing the job changes for them, which lamps burn, is held
## still here (no lamp has a pool); the two tests after this one are about it.
func test_the_four_are_what_they_were(t: T) -> void:
	for i in 2 if t.quick else 10:
		var no_pools := {"reactor.lamp_glow": 0.0}
		var with_job := Rig.new("bl-four-%d" % i, ["a", "b", "c"] as Array[String], 14 + 7 * (i % 2), no_pools)
		var places := with_job.levers()
		var traces: Array[String] = []
		var moved := 0
		for on: bool in [true, false]:
			var rig := with_job if on else Rig.new("bl-four-%d" % i, ["a", "b", "c"] as Array[String], 14 + 7 * (i % 2), no_pools, false)
			rig.safe = false
			var line := PackedStringArray()
			var lit := -1
			for k in 2400:
				if k == 20:
					rig.put("c", (rig.s.plan.station["hall"] as Rect2).get_center() + Vector2(0, 3))
				# "a" and "b" at the levers, pulling now and then; as numbers, so both runs are asked the same.
				for n in 2:
					var id: String = ["a", "b"][n]
					var south := (k / 200) % 2 == 0
					var spot := Rules.stand(places[n], south)
					var hand := Rules.point_of(places[n], Rules.LEVER_AT)
					rig.put(id, spot, atan2(spot.x - hand.x, spot.y - hand.z))
					rig.use[id] = k % 200 > 40 and k % 200 < 90
					if k % 200 == 41 and on and rig.lit() >= 0:
						rig.press[id] = rig.offered(n)
				rig.tick()
				if on and rig.lit() != lit:
					lit = rig.lit()
					moved += 1
				var st := rig.station()
				line.append(str([st.power, st.awake, st.bodies.map(func(b: SR.Body4) -> Array: return [b.phase, b.body.x, b.body.z, b.yaw]), rig.s.players.map(func(p: Run.RunPlayer) -> StringName: return p.status)]))
			traces.append("\n".join(line))
		t.check(moved >= 3, "%d: the light moved %d times" % [i, moved])
		t.check(traces[0] == traces[1], "%d: the four, step for step" % i)
	# Their rules know nothing of it but whether the panel takes a fuse.
	var src := FileAccess.get_file_as_string("res://sim/station_floor.gd")
	t.eq(src.count("panel_dark"), 4, "the station's rules read it at the panel only")
	var own := FileAccess.get_file_as_string("res://sim/dangers/borrowed_light.gd")
	t.check(not own.contains("ask.noise") and not own.contains("resident()"), "a lever makes no noise and asks nothing of them")

## Places in the hall under each lamp of the job's table, somebody of the four eight metres along the hall from them with a clear
## line: further than the sight in the dark (6 m), nearer than the sight to somebody under a lamp (10 m). [lamp row, there, body].
static func _under_each(rig: Rig) -> Array:
	var out := []
	var table: PackedFloat64Array = rig.levers()[0]["k"]["lamps"]
	var hall: Rect2 = rig.s.plan.station["hall"]
	for i in range(0, table.size(), Rules.LAMP_ROW):
		var x := clampf(table[i], hall.position.x + 0.5, hall.end.x - 0.5)
		var z := table[i + 1]
		if absf(x - table[i]) > 1.0 or z < hall.position.y or z > hall.end.y:
			continue
		for to: float in [z - 8.0, z + 8.0]:
			if to > hall.position.y + 0.5 and to < hall.end.y - 0.5 \
					and _clear(rig, x, to, x, z):
				out.append([i, Move.Body.make(x, z, 0, 0.0), Move.Body.make(x, to, 0, 0.0)])
				break
	return out

static func _clear(rig: Rig, ax: float, az: float, bx: float, bz: float) -> bool:
	return Sight.has_line_of_sight(rig.s.plan, Sight.Point3.make(ax, 1.6, az, 0), Sight.Point3.make(bx, 1.2, bz, 0))

## Whether one of the four at `from` sees somebody standing still and silent at `there`, by the station's own rule.
static func _seen(rig: Rig, there: Move.Body, from: Move.Body) -> bool:
	var b := SR.Body4.new()
	b.body = from
	return SR.senses_player(rig.station(), b, false, SR.Crew.make("a", there, &"ok", &"walk", false, true), false, rig.s.tuning)

## The rule is the one it was, by the light that is there: far under a lamp that burns, whatever kind of lamp; short under a dead
## one, though the plan has it for an emergency lamp.
func test_the_four_see_by_the_lamps_that_burn(t: T) -> void:
	var dead := 0
	var alight := {"plan's emergency lamp": 0, "other amber lamp": 0, "batten": 0}
	for i in 4 if t.quick else 30:
		var rig := Rig.new("bl-see-%d" % i, ["a", "b"] as Array[String], 14 + 7 * (i % 2))
		rig.into("a", Rules.A)
		rig.into("b", Rules.A, 1)
		rig.cut()
		var table: PackedFloat64Array = rig.levers()[0]["k"]["lamps"]
		var plan_lamps: Array = rig.s.plan.station["lamps"]
		var places := _under_each(rig)
		for now in 3:
			Dangers.force_state(rig.s, rig.levers()[0]["id"], Rules.STATES[now + 1])
			rig.tick(100)   # until the last of its lamps is up
			for row: Array in places:
				var k: int = int(row[0]) / Rules.LAMP_ROW
				var own := int(table[int(row[0]) + 2]) == now
				var near_burning := false
				for q in rig.station().burning:
					near_burning = near_burning or Vector2(q.x - row[1].x, q.y - row[1].z).length() <= SR.LAMP_GLOW
				var kind := "batten" if k >= plan_lamps.size() else ("plan's emergency lamp" if bool(plan_lamps[k]["emergency"]) else "other amber lamp")
				if own:
					alight[kind] += 1
					t.check(_seen(rig, row[1], row[2]), "%d: light in %s, under a burning %s: seen from 8 m" % [i, Rules.LETTERS[now], kind])
				elif not near_burning:
					dead += 1
					t.check(not _seen(rig, row[1], row[2]), "%d: light in %s, under a dead %s: not seen from 8 m" % [i, Rules.LETTERS[now], kind])
	t.check(dead >= 20 and alight.values().min() >= 2, "both ways were looked at (%d dead, %s alight)" % [dead, str(alight)])
	t.note("%d places under a dead lamp, alight %s" % [dead, str(alight)])
	# Without the job the plan's emergency lamps count in the cut, as ever.
	var bare := Rig.new("bl-see-0", ["a"] as Array[String], 14, {}, false)
	bare.put("a", Vector2(Station.wc(bare.s.plan.landing.x), Station.wc(bare.s.plan.landing.y)))
	bare.cut()
	t.check(not bare.station().lamps_follow and bare.station().burning.is_empty(), "without the job: the plan's own")
	for l: Dictionary in bare.s.plan.station["lamps"]:
		if bool(l["emergency"]):
			t.check(SR._under_lamp(bare.station(), Move.Body.make(l["at"].x, l["at"].z, 0, 0.0), SR.LAMP_GLOW), "and each of them has its pool")

## A lamp counts from the tick its strike is over, the near ones first, and the section left behind from none after the lever.
func test_a_lamp_counts_when_it_burns_and_no_sooner(t: T) -> void:
	var rig := Rig.new("bl-when", ["a", "b"] as Array[String])
	rig.cut()
	rig.tick(100)
	var before := rig.station().burning.size()
	Dangers.force_state(rig.s, rig.levers()[0]["id"], &"b")
	rig.tick(100)
	rig.pull("b", 0, false)
	var since := float(Rules.newest(rig.levers())["since"])
	var table: PackedFloat64Array = rig.levers()[0]["k"]["lamps"]
	t.check(before > 0 and rig.lit() == Rules.A, "it goes to A")
	var had := {}
	for k in 160:
		rig.tick()
		for q in rig.station().burning:
			if not had.has(q):
				had[q] = rig.s.t - since
	var own := 0
	var first := INF
	var last := 0.0
	for i in range(0, table.size(), Rules.LAMP_ROW):
		if int(table[i + 2]) != Rules.A:
			t.check(not had.has(Vector2(table[i], table[i + 1])), "none of another section after the lever")
			continue
		own += 1
		var due := table[i + 3] + Rules.STRIKE
		first = minf(first, due)
		last = maxf(last, due)
		var at: float = had.get(Vector2(table[i], table[i + 1]), INF)
		t.check(at >= due - 1e-6 and at <= due + 2.0 * DT, "a lamp counts at %.2f s (%.2f)" % [due, at])
	t.check(own >= 3 and had.size() == own, "all %d of A's" % own)
	# The first is seen and heard to start within 0.3 s of the relay (and stands apart from its clunk); it burns once its strike is over.
	t.check(first - Rules.STRIKE <= 0.3 and last <= 2.0, "the pull pays at once: the first starts at %.2f s, the last burns at %.2f s" % [first - Rules.STRIKE, last])
	# The mains back: nothing of the job's is left in the rule.
	rig.station().power = SR.Power.RESTORED
	rig.tick()
	t.check(not rig.station().lamps_follow, "with the power back it is any Reactor's rule")

# --- one section, always ---------------------------------------------------------------------------------------------------

func test_one_section_has_light_never_two_never_none(t: T) -> void:
	for i in 3 if t.quick else 20:
		var ids: Array[String] = ["a", "b", "c", "d", "e", "f", "g", "h"]
		var rig := Rig.new("bl-one-%d" % i, ids, 14)
		t.eq([rig.lit(), Assignment.line(rig.job())], [-1, ""], "%d: all of it before the cut, and nothing to say of it" % i)
		rig.cut()
		t.check(rig.lit() == Rules.C, "%d: the cut leaves one, the farthest" % i)
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var odd := 0
		var seen := {}
		var moves := 0
		for k in 1600:
			for id in ids:
				if rng.randf() < 0.02:
					var line := rng.randi_range(0, 1)
					var south := rng.randf() < 0.5
					rig.by(id, line, south)
					rig.press[id] = rig.offered(line)
					rig.use[id] = true
				elif rng.randf() < 0.01:
					rig.use[id] = false
			var was := rig.levers().map(func(l: Dictionary) -> String: return str(l["state"]))
			var before := rig.lit()
			rig.tick()
			var now := rig.levers().map(func(l: Dictionary) -> String: return str(l["state"]))
			# Two pulled in the same tick: the later record's word goes to both the next.
			odd += 1 if rig.lit() < 0 or not now.all(func(q: String) -> bool: return q in ["a", "b", "c"]) else 0
			odd += 1 if now[0] != now[1] and was[0] != was[1] else 0
			moves += 1 if rig.lit() != before else 0
			seen[rig.lit()] = true
		t.eq(odd, 0, "%d: one, whoever pulls" % i)
		t.check(moves > 5 and seen.size() == 3, "%d: and it went about (%d times)" % [i, moves])

## Both levers pulled in the very same tick: one word holds, and both signs show it.
func test_two_at_once(t: T) -> void:
	for now: StringName in [&"b", &"c", &"a"]:
		var rig := Rig.new("bl-both", ["a", "b"] as Array[String])
		rig.cut()
		Dangers.force_state(rig.s, rig.levers()[0]["id"], now)
		rig.tick(3)
		rig.events.clear()
		for n in 2:
			var id: String = ["a", "b"][n]
			rig.by(id, n, n == 1)
			rig.press[id] = rig.offered(n)
			rig.use[id] = true
		rig.tick(roundi(Rules.HOLD / DT) + 3)
		var both := rig.levers()
		# From B both could go, and the far one is sooner; from A and C only one lever has anything to do.
		t.eq(both[0]["state"], {&"b": &"c", &"c": &"b", &"a": &"b"}[now], "from %s: one step, by one of them" % now)
		t.eq([both[0]["state"], both[0]["since"], both[0]["n"][Rules.FROM]], [both[1]["state"], both[1]["since"], both[1]["n"][Rules.FROM]], "from %s: both say the same" % now)

# --- nobody is stuck ---------------------------------------------------------------------------------------------------------

func test_whoever_is_alone_can_always_bring_it_to_the_panel(t: T) -> void:
	# By the levers' words alone: from every section with light, from every side.
	for now in 3:
		var ways := [0, 1].map(func(line: int) -> int: return Rules.target(line, now))
		t.eq(ways, [[Rules.B, -1], [Rules.A, Rules.C], [-1, Rules.B]][now], "light in %s: what each lever does" % Rules.LETTERS[now])
	t.eq([Rules.target(0, -1), Rules.target(1, -1)], [-1, -1], "nothing with all of them lit")
	# In the rules: alone in each section, the light in each other.
	for i in 1 if t.quick else 6:
		for where in 3:
			for now in 3:
				var rig := Rig.new("bl-alone-%d" % i, ["a"] as Array[String])
				rig.cut()
				Dangers.force_state(rig.s, rig.levers()[0]["id"], Rules.STATES[now + 1])
				rig.into("a", where, 3)
				rig.tick(2)
				t.eq(rig.lit(), now, "the light is in %s" % Rules.LETTERS[now])
				var pulls := rig.bring("a")
				t.check(rig.lit() == Rules.A and pulls == now, "in %s, light in %s: %d pulls" % [Rules.LETTERS[where], Rules.LETTERS[now], pulls])
				# The way there is open whatever the light is: the plan's doors never shut for it.
				t.check(rig.s.dangers.doors.is_empty(), "no door is shut")

func test_a_crew_in_every_section(t: T) -> void:
	var rig := Rig.new("bl-crew", ["a", "b", "c"] as Array[String])
	rig.cut()
	for which in 3:
		rig.into(["a", "b", "c"][which], which, 2)
	rig.tick(4)
	# Whoever is in C has it, B takes it, A is given it.
	t.eq(rig.lit(), Rules.C, "C")
	rig.pull("b", 1, false)
	t.eq(rig.lit(), Rules.B, "B")
	rig.pull("b", 0, false)
	t.eq(rig.lit(), Rules.A, "A")
	rig.pull("a", 0, true)
	t.eq(rig.lit(), Rules.B, "and back")

# --- the lever -----------------------------------------------------------------------------------------------------------------

func test_a_lever_is_held_and_stays(t: T) -> void:
	var rig := Rig.new("bl-hold", ["a", "b"] as Array[String])
	rig.pull("a", 0, false)
	t.eq(rig.lit(), -1, "nothing to send before the cut")
	rig.cut()
	rig.pull("a", 1, false, Rules.HOLD_FAR - 0.2)
	t.eq(rig.lit(), Rules.C, "let go too soon: as it was")
	rig.tick(8)   # (a hand off F for a moment is still on it)
	rig.pull("a", 1, false, 1.0)
	t.eq(rig.lit(), Rules.B, "the far one, held a second: it goes")
	t.eq(rig.cues().slice(-2), ["grip", "relay"], "heard as it is gripped and as it goes")
	rig.pull("a", 0, false, 1.0)
	t.eq(rig.lit(), Rules.B, "the near one takes longer: not in a second")
	rig.tick(8)
	rig.pull("a", 0, false)
	t.eq(rig.lit(), Rules.A, "and on, by the other")
	rig.into("a", Rules.C)
	rig.tick(1200)
	t.eq(rig.lit(), Rules.A, "a minute later it is where it was set")
	# From too far, from behind a wall's worth of room, or for the wrong section: nothing.
	rig.by("a", 0, true)
	rig.at["a"][0].z += 2.5
	rig.press["a"] = Rules.thing(0, Rules.B)
	rig.use["a"] = true
	rig.tick(40)
	t.eq(rig.lit(), Rules.A, "out of reach")
	rig.by("a", 0, true)
	rig.press["a"] = Rules.thing(0, Rules.C)
	rig.tick(40)
	t.eq(rig.lit(), Rules.A, "not where the lever would not send it")
	rig.use["a"] = false

## A lever moves the light between its own two sections, from either side of it, and nowhere else: for whatever number is asked.
func test_a_lever_has_two_sections(t: T) -> void:
	var rig := Rig.new("bl-own", ["a"] as Array[String])
	rig.cut()
	for now in 3:
		for line in 2:
			for south: bool in [true, false]:
				for ask in 3:
					Dangers.force_state(rig.s, rig.levers()[0]["id"], Rules.STATES[now + 1])
					rig.into("a", Rules.A)
					rig.tick(4)
					rig.events.clear()
					rig.by("a", line, south)
					rig.press["a"] = Rules.thing(line, ask)
					rig.use["a"] = true
					rig.tick(roundi(Rules.HOLD / DT) + 2)
					rig.use["a"] = false
					rig.tick(8)
					var own: bool = ask != now and now in [line, line + 1] and ask in [line, line + 1]
					var what := "light in %s, lever %d, %s, asked for %s" % [Rules.LETTERS[now], line, "the lift's side" if south else "the far side", Rules.LETTERS[ask]]
					t.eq(rig.lit(), ask if own else now, what)
					t.eq(rig.cues(), ["grip", "relay"] if own else [], "%s: what is heard" % what)

## Two hands at two levers, the second to finish finds the light gone: it stays where the first sent it.
func test_a_friend_was_sooner(t: T) -> void:
	var rig := Rig.new("bl-sooner", ["a", "b"] as Array[String])
	rig.cut()
	Dangers.force_state(rig.s, rig.levers()[0]["id"], &"b")
	rig.tick(3)
	for n: int in [1, 0]:
		var id: String = ["a", "b"][n]
		rig.by(id, n, false)
		rig.press[id] = rig.offered(n)
		rig.use[id] = true
		rig.tick(10)
	rig.tick(roundi(Rules.HOLD / DT) + 6)
	t.eq([rig.lit(), rig.levers()[0]["k"]["hold"]], [Rules.C, null], "it went to C, and not from there to A")

func test_caught_left_and_come_late(t: T) -> void:
	for how: String in ["caught", "gone", "removed"]:
		var rig := Rig.new("bl-lost", ["a", "b"] as Array[String])
		rig.cut()
		Dangers.force_state(rig.s, rig.levers()[0]["id"], &"b")
		rig.tick(3)
		var start := rig.lit()
		rig.by("a", 0, false)
		rig.press["a"] = Rules.thing(0, Rules.A)
		rig.use["a"] = true
		rig.tick(20)
		match how:
			"caught": rig.fall("a")
			"gone": rig.gone["a"] = true
			"removed":
				rig.s = rig.s.copy()
				rig.s.players = rig.s.players.filter(func(p: Run.RunPlayer) -> bool: return p.id != "a")
		rig.tick(40)
		t.eq([rig.lit(), rig.levers()[0]["k"]["hold"]], [start, null], "%s with a hand on it: it does not go" % how)
		rig.pull("b", 0, false)
		t.eq(rig.lit(), Rules.A, "%s: and a friend sends it" % how)
	# Whoever comes late reads the same light from the records alone.
	var r2 := Rig.new("bl-late", ["a"] as Array[String])
	r2.cut()
	for pull: Array in [[1, false], [0, false], [0, true], [1, true]]:
		r2.pull("a", pull[0], pull[1])
		var there: Array = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers(Dangers.block(r2.s)))))["r"]
		var both := Rules.levers_of(there)
		t.eq([Rules.lit(both), Assignment.line(Assignment.of(there))], [r2.lit(), "LIGHT IN " + Rules.LETTERS[r2.lit()]], "a late screen reads the same light")
		t.check(absf(float(Rules.newest(both)["since"]) - float(Rules.newest(r2.levers())["since"])) <= 0.002 and int(Rules.newest(both)["n"][Rules.FROM]) == pull[0], "and since when and from where")

# --- the panel and the lift ------------------------------------------------------------------------------------------------------

func test_the_panel_and_the_lift(t: T) -> void:
	var rig := Rig.new("bl-panel", ["a", "b"] as Array[String])
	t.check(Run.job_missing(rig.s), "the lift waits for it")
	rig.cut()
	var st := rig.station()
	rig.put("a", Vector2(st.fuse.x, st.fuse.z))
	rig.use["a"] = true
	rig.tick()
	rig.use["a"] = false
	rig.tick()
	t.eq(rig.station().holder, "a", "the fuse is taken as ever, light or none")
	var cab: Dictionary = rig.s.plan.station["cabinet"]
	var by := Vector2(st.cabinet.x - sin(float(cab["yaw"])) * 0.6, st.cabinet.z - cos(float(cab["yaw"])) * 0.6)
	rig.put("a", by)
	rig.use["a"] = true
	rig.tick(10)
	t.eq(rig.station().power, SR.Power.EMERGENCY, "no light in A: the panel takes nothing")
	t.eq(rig.station().holder, "a", "and the fuse stays in the hand")
	# The lift, meanwhile: one refusal, for the power.
	rig.put("b", Vector2(Station.wc(rig.s.plan.landing.x), Station.wc(rig.s.plan.landing.y)))
	rig.events.clear()
	for _k in 60:
		if rig.s.phase == &"away":
			break
		rig.tick(20)
	rig.call["b"] = true
	rig.tick()
	rig.call["b"] = false
	rig.tick()
	var said := rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == "callRefused")
	t.check(said.size() == 1 and str(said[0]["reason"]) == "power", "a call is refused once, for the power (%s)" % str(said))
	# F is still down at the panel: with the light there it goes in.
	rig.pull("b", 1, false)
	t.eq([rig.lit(), rig.station().power], [Rules.B, SR.Power.EMERGENCY], "one lever is not enough")
	rig.pull("b", 0, false)
	rig.tick(3)
	t.eq(rig.station().power, SR.Power.RESTORED, "light in A: the panel takes it")
	t.eq([Run.job_missing(rig.s), Assignment.line(rig.job()), rig.lit()], [false, "BORROWED LIGHT DONE", -1], "the job is done with it")
	t.check(rig.s.phase == &"boarding", "and the car is there at once, as on the first Reactor (%s)" % rig.s.phase)
	rig.tick(40)
	rig.pull("b", 0, false)
	t.eq(Assignment.line(rig.job()), "BORROWED LIGHT DONE", "nothing to send any more")

func test_the_words(t: T) -> void:
	var rig := Rig.new("bl-words", ["a"] as Array[String])
	rig.cut()
	for text: String in [Assignment.open_text(rig.job()), Assignment.line(rig.job()), Assignment.title(rig.job()) + " DONE"]:
		t.check(text != "" and text.length() <= 20, "short: \"%s\"" % text)
	t.eq(Assignment.line(rig.job()), "LIGHT IN " + Rules.LETTERS[rig.lit()], "the letter, nothing else")

# --- how long ----------------------------------------------------------------------------------------------------------------------

## One player alone with the fuse in the hand and the four kept off, who knows the way to the panel and has never seen the
## levers: goes to the panel, reads that there is no light, turns to the nearest lever, reads there where the light is, goes on to the
## next, pulls it, sees the letter change, comes back to the first and pulls that. `known`: who knows them pulls both in passing.
## Seconds from the fuse to the power, with the job or without.
static func _alone(seed: String, depth: int, jobs: bool, known := false) -> float:
	var rig := Rig.new(seed, ["a"] as Array[String], depth, {}, jobs)
	rig.cut()
	var st := rig.station()
	rig.put("a", Vector2(st.fuse.x, st.fuse.z))
	rig.use["a"] = true
	rig.tick()
	rig.use["a"] = false
	rig.tick()
	if rig.station().holder != "a":
		return -1.0
	var w := Worker.new()
	w.pace = 3.0
	w.body = rig.s.players[0].body
	var cab: Dictionary = rig.s.plan.station["cabinet"]
	var panel := Move.Body.make(st.cabinet.x - sin(float(cab["yaw"])) * 0.8, st.cabinet.z - cos(float(cab["yaw"])) * 0.8, 0, 0.0)
	var from := rig.s.t
	var pulls := 0
	var way := [0, 1, 0] if not known else [1, 0]
	for turn in 8:
		if known and jobs and turn == 0:
			for line: int in way:
				var side := w.body.z > float(rig.levers()[line]["z"])
				var by := Rules.stand(rig.levers()[line], side)
				while not w._go(rig.s, Move.Body.make(by.x, by.y, 0, 0.0), "passing%d" % line, DT):
					rig.at["a"] = [w.body, w.yaw]
					rig.tick()
				rig.pull("a", line, side)
		while not w._go(rig.s, panel, "panel%d" % turn, DT):
			rig.at["a"] = [w.body, w.yaw]
			rig.tick()
			if rig.s.t - from > 600.0:
				return 600.0
		rig.use["a"] = true
		rig.tick(3)
		rig.use["a"] = false
		if rig.station().power == SR.Power.RESTORED:
			return rig.s.t - from
		rig.tick(60)   # reads why not
		while rig.lit() != Rules.A and pulls < way.size():
			var line: int = way[pulls]
			var south := w.body.z > float(rig.levers()[line]["z"])
			var at := Rules.stand(rig.levers()[line], south)
			while not w._go(rig.s, Move.Body.make(at.x, at.y, 0, 0.0), "lever%d" % pulls, DT):
				rig.at["a"] = [w.body, w.yaw]
				rig.tick()
			rig.tick(30)   # reads the prompt
			rig.pull("a", line, south)
			rig.tick(60)   # looks where the light went
			pulls += 1
	return 600.0

func test_what_it_adds_for_one_who_does_not_know_it(t: T) -> void:
	for known: bool in [false, true]:
		var more: Array[float] = []
		for i in 5 if t.quick else 40:
			var depth := 14 + 7 * (i % 2)
			var bare := _alone("bl-new-%d" % i, depth, false)
			var got := _alone("bl-new-%d" % i, depth, true, known)
			t.check(bare > 0.0 and got > bare and got < 600.0, "%d: done (%.0f s, %.0f without)" % [i, got, bare])
			more.append(got - bare)
		more.sort()
		t.check(more[more.size() / 2] <= 180.0 and more[-1] <= 330.0, "it adds %.0f s in the middle, %.0f at the most" % [more[more.size() / 2], more[-1]])
		t.note("%s: it adds %.0f s at the least, %.0f in the middle, %.0f at the most, %d floors" % ["who knows the levers" if known else "who has never seen them", more[0], more[more.size() / 2], more[-1], more.size()])

## Crews of bots on the same floors, with the job and without, the four after them.
func test_what_it_adds_to_a_crew(t: T) -> void:
	var more: Array[float] = []
	var made := [0, 0]
	var n := 2 if t.quick else 12
	Crews.depth = 14
	for i in n:
		var took := []
		for on: bool in [false, true]:
			Crews.jobs = on
			var got := Crews.measure("bl-time-%d" % i, 2, &"sensible", {}, true, true)
			took.append(float(got["restore"]) - float(got["cut"]) if bool(got["restored"]) else -1.0)
			made[int(on)] += 1 if got["restored"] else 0
		if took[0] >= 0.0 and took[1] >= 0.0:
			more.append(took[1] - took[0])
	Crews.depth = 7
	Crews.jobs = false
	more.sort()
	t.check(made[1] >= made[0] - maxi(1, n / 4), "with it %d of %d crews bring the power back, without it %d" % [made[1], n, made[0]])
	if not more.is_empty():
		t.check(more[more.size() / 2] <= 180.0 and more[-1] <= 330.0, "it adds %.0f s in the middle, %.0f at the most" % [more[more.size() / 2], more[-1]])
		t.note("power back in %d and %d of %d without and with it; it adds %.0f s in the middle, %.0f at the most" % [made[0], made[1], n, more[more.size() / 2], more[-1]])

# --- the wire -----------------------------------------------------------------------------------------------------------------------

func test_bytes_and_boxes(t: T) -> void:
	var most := 0
	var off := 0
	var boxes := 0
	for i in 12 if t.quick else 80:
		var ids: Array[String] = []
		for k in 8:
			ids.append("p%d" % k)
		var rig := Rig.new("bl-box-%d" % i, ids, [14, 21][i % 2], {}, true, ["all"])
		if i % 3 > 0:
			rig.cut()
		var block: Dictionary = Dangers.block(rig.s)
		var text := JSON.stringify(Protocol.enc_dangers(block))
		most = maxi(most, text.length())
		var sent: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(text))
		var own: Array = block["solids"]
		boxes += own.size()
		for j in own.size():
			for c in 5:
				off += 0 if float(own[j][c]) == float(sent["solids"][j][c]) else 1
		for l in Rules.levers_of(sent["r"]):
			t.check(is_equal_approx(float(l["z"]), roundf(float(l["z"]))), "the line is the lever's own place")
	t.check(boxes >= 24, "the posts were laid (%d)" % boxes)
	t.eq(off, 0, "every box is the same on every screen, to the last digit")
	t.check(most < 788, "%d bytes" % most)
	t.note("the block is %d bytes at the most, eight players and the floor's other dangers with it" % most)
