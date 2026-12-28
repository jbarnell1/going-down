# RT1, the ring test (sim/dangers/trunk_tags.gd; the bands and boards sim/blazes.gd): the Arboretum's required job.
#   1. Where: every floor but one in a hundred has it; deep, apart, off the pipes, roosts, cones and hides' mouths, a hide in reach, two
#      ways out, never in the lift's sight; the bands lead there, each seen from the one before.
#   2. One of three is hollow, on every floor; the pointer says which, and nothing says so before it has swung.
#   3. The rules: a strike, the return, a tag that falls, a tag that holds for good; nothing is lost with anybody.
#   4. The Groundskeeper is the one he was, and a strike is a noise like any other.
#   5. Off, a floor is the floor it was.   6. Alone, never having seen the floor, with him awake, it can be done.   7. The wire.
# The live settings are tests/test_danger_trunk_tags.gd's; the screen tests/test_trunk_tags_view.gd's.
extends RefCounted

@warning_ignore_start("integer_division")

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Rules = preload("res://sim/dangers/trunk_tags.gd")
const Blazes = preload("res://sim/blazes.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Hides = preload("res://sim/hides.gd")
const Noises = preload("res://sim/noise.gd")
const Sight = preload("res://sim/sight.gd")
const Protocol = preload("res://net/protocol.gd")
const Assignment = preload("res://sim/assignment.gd")
const HostRules = preload("res://net/host_rules.gd")
const Beds = preload("res://tests/prop_bed_count.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Stranger = preload("res://tests/trunk_worker.gd")
const Me = preload("res://tests/prop_trunk_tags.gd")

const DT := 0.05
const EYE := 1.65
const DEPTH := 5

static func _rules(jobs: bool, entity := false, kinds: Array = ["all", "standpipes"], depth := DEPTH) -> HostRules:
	var rules := Beds._rules(jobs, depth, entity, kinds)
	rules.garden_search = true
	rules.garden_cones = true
	return rules

## Somebody who never saw the floor does the whole job alone, from the lift's landing: {s, how, lures, came, spent, when}.
static func alone(seed: String, keeper: bool, most := 900.0) -> Dictionary:
	var rules := _rules(true, keeper)
	var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], rules.deck))
	s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
	var w := Stranger.new()
	w.begin(s)
	var at := Move.body_at_cell(s.plan, s.plan.landing)
	w.yaw = PI   # out of the lift
	var t0 := s.t
	var came := 0
	var struck := -1.0
	var calls: Array[int] = []
	var off := 0.0
	var was := w.made_when
	var strikes := 0
	var how := "in time"
	while s.t - t0 < most:
		if s.players[0].status != &"ok":
			how = "taken (%s, %.1f s after %s, he was %.0f m off then)" % [s.players[0].status, s.t - w.made_when, "a strike" if struck == w.made_when else "a step or whistle", off]
			break
		if not w.go_on(s, at, DT):
			how = "done"
			break
		at = w.body
		if w.made_when != was:
			was = w.made_when
			struck = was if w.strikes > strikes else struck
			strikes = w.strikes
			off = Vector2(s.garden.keeper.body.x, s.garden.keeper.body.z).distance_to(w.made_at) if keeper else 0.0
			calls.append(int(off))
		var i := Run.PlayerInput.make("a", at, EYE, w.yaw, 0.0, 90.0, 70.0)
		i.gait = w.gait
		i.use = w.use
		i.emote_sound = w.whistle
		if w.press >= 0:
			i.inv_op = &"lock"
			i.inv_arg = w.press
		var r := rules.step(s, [i] as Array[Run.PlayerInput], DT)
		s = r.state
		for e: Dictionary in r.events:
			came += 1 if e["type"] == "keeperArrived" else 0
	return {"s": s.t - t0, "how": how, "lures": w.lures, "came": came, "calls": calls, "spent": w.spent, "when": w.when}

static func _floor(seed: String, jobs := true, kinds: Array = ["all", "standpipes"], entity := false) -> Run.RunState:
	var rules := _rules(jobs, entity, kinds)
	var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], rules.deck))
	return rules.step(s, [] as Array[Run.PlayerInput], DT).state

static func _trunks(s: Run.RunState) -> Array[Dictionary]:
	return Rules.parts_of(s.dangers.records if s.dangers != null else [])

static func _flat(r: Dictionary) -> Vector2:
	return Vector2(float(r["x"]), float(r["z"]))

## A crew that stands where it is put, presses and holds what it is told.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var at := {}
	var press := {}
	var use := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, ids: Array[String], tuning := {}, entity := false) -> void:
		rules = Me._rules(true, entity)
		s = rules.prepare(Run.create_run(seed, ids, rules.deck))
		if not tuning.is_empty():
			s = Run.with_tuning(s, tuning)
		tick()

	func tick(n := 1) -> void:
		for _k in n:
			var ins: Array[Run.PlayerInput] = []
			for p in s.players:
				var b: Array = at.get(p.id, [p.body, 0.0])
				var i := Run.PlayerInput.make(p.id, b[0], EYE, b[1], 0.0, 90.0, 70.0)
				i.gait = &"creep"
				i.use = use.get(p.id, false)
				if press.has(p.id):
					i.inv_op = &"lock"
					i.inv_arg = press[p.id]
				ins.append(i)
			press = {}
			var r := rules.step(s, ins, DT)
			s = r.state
			events.append_array(r.events)

	func job() -> Dictionary:
		return Assignment.of_floor(s.dangers)

	func trunk(number: int) -> Dictionary:
		return job()["trunks"][number - 1]

	## The number of the hollow one, and of a sound one.
	func hollow() -> int:
		return (job()["trunks"] as Array).map(func(r: Dictionary) -> bool: return r["k"]["hollow"]).find(true) + 1

	func sound() -> int:
		return hollow() % 3 + 1

	func by(id: String, number: int, out := 1.0) -> void:
		var rec := trunk(number)
		var to := Rules.point_of(rec, Vector3(0, 0, out))
		var look := Rules.point_of(rec, Rules.GAUGE)
		at[id] = [Move.Body.make(to.x, to.z, int(rec["level"]), rec["y"]), atan2(-(look.x - to.x), -(look.z - to.z))]

	func hold(id: String, number: int, secs: float) -> void:
		by(id, number)
		press[id] = Rules.thing_of(trunk(number))
		use[id] = true
		tick(roundi(secs / DT) + 1)
		use[id] = false
		tick()

	func strike(id: String, number: int) -> void:
		hold(id, number, Rules.STRIKE)

	func fall(id: String) -> void:
		var i := Dangers._index_of(s.players, id)
		s = s.copy()
		s.players = s.players.duplicate()
		Run._go_down(s, s.players, i, s.t, &"health", events)

	func cues() -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerCue" and str(e["kind"]) == Rules.KIND).map(func(e: Dictionary) -> String: return e["cue"])

	func noises() -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise" and str(e["kind"]) == Rules.KIND).map(func(e: Dictionary) -> float: return e["loud"])

	func states() -> Array:
		return (job()["trunks"] as Array).map(func(r: Dictionary) -> String: return str(r["state"]))

# --- where ---------------------------------------------------------------------------------------------------------

func test_every_garden_has_them_in_fair_places(t: T) -> void:
	var seeds := 16 if t.quick else 300
	var none := 0
	var bad := {"three": 0, "one hollow": 0, "truth": 0, "deep": 0, "apart": 0, "near things": 0, "hide": 0, "ways out": 0, "lift": 0, "cm": 0, "bands": 0, "seen": 0, "boards": 0}
	var which := [0, 0, 0]
	var drawn := 0
	var places := 0
	var ms: Array[int] = []
	for i in seeds:
		var rules := _rules(true, false, ["all", "standpipes"] if i % 2 == 0 else ["all"])
		var s := rules.prepare(Run.create_run("rt1-%d" % i, ["a"] as Array[String], rules.deck))
		var t0 := Time.get_ticks_usec()
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		ms.append((Time.get_ticks_usec() - t0) / 1000)
		var three := _trunks(s)
		if three.is_empty():
			none += 1
			continue
		var plan := s.plan
		var g := Arboretum.garden_of(plan)
		var steps := Floor.distances_from(plan, plan.landing)
		bad["three"] += 0 if three.map(func(r: Dictionary) -> int: return int(r["n"][Rules.NUMBER])) == [1, 2, 3] else 1
		bad["one hollow"] += 0 if three.filter(func(r: Dictionary) -> bool: return r["k"]["hollow"]).size() == 1 else 1
		var hides := Hides.hides_for(plan)
		for r in three:
			var at := _flat(r)
			var cell := Move.cell_of(plan, Move.Body.make(at.x, at.y, 0, 0.0))
			which[int(r["n"][Rules.NUMBER]) - 1] += 1 if r["k"]["hollow"] else 0
			bad["truth"] += 0 if (int(r["k"]["swing"]) >= Rules.MARKED) == bool(r["k"]["hollow"]) and int(r["n"][Rules.SWING]) == Rules.NONE else 1
			bad["deep"] += 1 if steps[Floor.pos_index(plan, cell)] * 2 < 26 else 0
			bad["cm"] += 0 if absf(at.x * 100.0 - roundf(at.x * 100.0)) < 1e-3 and absf(at.y * 100.0 - roundf(at.y * 100.0)) < 1e-3 else 1
			for q in three:
				bad["apart"] += 1 if q != r and _flat(q).distance_to(at) < 15.0 else 0
			for q: Dictionary in s.dangers.records:
				if str(q["kind"]) != Rules.KIND and str(q["kind"]) in ["roost", "snare", "standpipes"] and _flat(q).distance_to(at) < (5.0 if str(q["kind"]) != "standpipes" else 0.0):
					bad["near things"] += 1
			var nearest := INF
			for h: Variant in hides:
				nearest = minf(nearest, Vector2(h.front.x / 100.0, h.front.y / 100.0).distance_to(at))
			bad["hide"] += 1 if nearest < 4.0 or nearest > 24.0 else 0
			# Off the place he comes to there is ground out of his reach both ways, a few steps off.
			var from := Floor.distances_from(plan, cell)
			var out: Array[Vector2] = []
			for c in from.size():
				var d := Vector2((c % plan.width + 0.5) * 2.0, (c / plan.width + 0.5) * 2.0) - at
				if from[c] >= 1 and from[c] <= 4 and d.length() >= 4.0:
					out.append(d.normalized())
			bad["ways out"] += 0 if out.any(func(d: Vector2) -> bool: return d.dot(out[0]) < 0.1) else 1
			var door := Vector2((g.door_out % plan.width + 0.5) * 2.0, (g.door_out / plan.width + 0.5) * 2.0)
			bad["lift"] += 1 if door.distance_to(at) < 20.0 and Sight.has_line_of_sight(plan, Sight.Point3.make(door.x, 1.65, door.y, 0), Sight.Point3.make(at.x, 1.5, at.y, 0)) else 0
			places += 1
			drawn += 1 if Vector2(plan.entity_start.x * 2 + 1, plan.entity_start.y * 2 + 1).distance_to(at) <= Rules.LOUD else 0
		var marks := Rules.marks(plan, s.dangers.records)
		if marks.is_empty():
			bad["bands"] += 1
			continue
		var wood := Blazes.Wood.new(plan, s.dangers.records)
		for k in marks.size():
			var m := marks[k]
			if int(m["ahead"]) == 0:
				continue
			var a := _flat(m)
			var b := _flat(marks[k + 1])
			bad["boards"] += 0 if (b - a).normalized().distance_to(m["to"]) < 0.01 else 1
			# From some cell beside this one the next is in view, a lamp's reach off.
			var ok := false
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var c := wood.cell_of(a) + dy * plan.width + dx
					if c >= 0 and c < wood.cost.size() and wood.cost[c] > 0 and wood.mid(c).distance_to(b) <= 10.0 and wood.seen(wood.mid(c), Blazes._trunk_at(wood, b)):
						ok = true
			bad["seen"] += 0 if ok else 1
	for k: String in bad:
		t.eq(bad[k], 0, "%d floors: %s" % [seeds, k])
	t.check(none * 100 <= seeds, "%d of %d floors go without" % [none, seeds])
	if not t.quick:
		t.check(which[0] * 14 >= seeds and which[0] * 11 <= seeds * 2, "the first is the hollow one on about one floor in %d (%s)" % [Rules.FIRST_HOLLOW, str(which)])
		t.check(mini(which[1], which[2]) * 20 >= seeds * 7, "and the other two on as many as each other")
	ms.sort()
	t.note("%d of %d floors without; hollow %s; from where he stands at first he would hear %d in 100 strikes; laying a floor %d ms in the middle, %d at the most" % [none, seeds, which, drawn * 100 / maxi(1, places), ms[ms.size() / 2], ms[-1]])

## MP1c: the first trunk alone ends the job on one floor in eight, the others on as many as each other.
func test_the_first_is_seldom_the_hollow_one(t: T) -> void:
	var which := [0, 0, 0]
	for drawn in 2 * Rules.FIRST_HOLLOW:
		which[Rules.hollow_of(drawn)] += 1
	t.eq(which, [2, 7, 7], "of sixteen")

# --- off --------------------------------------------------------------------------------------------------------------

func test_off_the_floor_is_the_floor_it_was(t: T) -> void:
	for place: StringName in [&"clinic", &"annex", &"playroom", &"reactor", &"ward"]:
		t.check(not (Dangers.info(&"trunk_tags")["places"] as Array).has(String(place)), "not in %s" % place)
	t.check(not Dangers.data_enabled().has(&"trunk_tags") and not Dangers.all_kinds().has(&"trunk_tags"), "it is not one of the dangers")
	t.check(not Dangers.RESIDENT_READERS.has(&"trunk_tags"), "and asks nothing of him")
	for seed: String in ["rt-same-2", "rt-same-3", "rt-same-4"]:
		var got: Array = []
		for on: bool in [false, true]:
			var s := _floor(seed, on)
			got.append(str((s.dangers as DangerFx.DangerFloor).records.filter(func(r: Dictionary) -> bool: return str(r["kind"]) != Rules.KIND)))
			t.eq([_trunks(s).size(), Run.job_missing(s)], [3 if on else 0, on], "%s: a job %s" % [seed, on])
		t.eq(got[1], got[0], "%s: every other thing of the floor is where it was" % seed)

# --- the rules ---------------------------------------------------------------------------------------------------

func test_a_strike_and_its_return(t: T) -> void:
	for hollow: bool in [false, true]:
		var rig := Rig.new("rt-ring", ["a"] as Array[String])
		var n := rig.hollow() if hollow else rig.sound()
		rig.hold("a", n, 0.5)
		t.eq([rig.cues(), rig.states().count("quiet")], [[], 3], "half a hold is nothing")
		rig.strike("a", n)
		t.eq([rig.cues(), rig.noises(), str(rig.trunk(n)["state"])], [["strike"], [Rules.LOUD], "struck"], "it rings, loud")
		var wire := JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))
		var there: Array = Assignment.of(Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(wire))["r"])["trunks"]
		t.check(there.all(func(r: Dictionary) -> bool: return int(r["n"][Rules.SWING]) == Rules.NONE) and not wire.contains("hollow") and not wire.contains("swing"), "and nobody is told which it is")
		rig.tick(roundi(5.0 / DT))
		t.eq(rig.cues().size(), 1, "five seconds on, nothing yet")
		rig.tick(roundi(1.2 / DT))
		t.eq([rig.cues()[-1], rig.noises().size()], ["low" if hollow else "full", 1], "then the return, for the crew alone")
		var swing := int(rig.trunk(n)["n"][Rules.SWING])
		t.eq(swing >= Rules.MARKED, hollow, "the pointer stands %s" % ("in the marked part" if hollow else "short of it"))
		rig.tick(roundi(60.0 / DT))
		t.eq([int(rig.trunk(n)["n"][Rules.SWING]), str(rig.trunk(n)["state"])], [swing, "read"], "and stays there")

func test_the_tag_holds_on_the_hollow_one_alone(t: T) -> void:
	var rig := Rig.new("rt-tag", ["a"] as Array[String])
	var n := rig.sound()
	rig.strike("a", n)
	rig.hold("a", n, Rules.HANG)
	t.eq(rig.cues(), ["strike"], "before the return there is nothing to hang it on")
	rig.tick(roundi(Rules.DELAY / DT))
	rig.hold("a", n, Rules.HANG)
	t.eq([rig.cues()[-1], rig.noises()[-1], str(rig.trunk(n)["state"]), rig.job()["done"]], ["fall", Rules.DROP, "read", false], "on a sound one it drops, and that is all")
	rig.tick(30)
	n = rig.hollow()
	rig.strike("a", n)
	rig.tick(roundi(Rules.DELAY / DT))
	rig.hold("a", n, 0.8)
	t.check(not rig.job()["done"], "half a hold hangs nothing")
	rig.hold("a", n, Rules.HANG)
	t.eq([rig.cues()[-1], rig.job()["done"], Run.job_missing(rig.s), rig.states().count("quiet")], ["hung", true, false, 1], "on the hollow one it holds, with the third not even struck")
	var was := rig.states()
	var told := rig.cues().size()
	for k: int in [1, 2, 3]:
		rig.hold("a", k, 2.0)
	rig.fall("a")
	rig.tick(40)
	t.eq([rig.states(), rig.cues().size()], [was, told], "for good: nothing of it is worked any more")

func test_nothing_is_lost_with_anybody(t: T) -> void:
	var rig := Rig.new("rt-lost", ["a", "b", "c"] as Array[String])
	var n := rig.hollow()
	# Taken with a hand on the hammer: the next one begins at once.
	rig.by("a", n)
	rig.press["a"] = Rules.thing_of(rig.trunk(n))
	rig.use["a"] = true
	rig.tick(10)
	rig.fall("a")
	rig.tick(3)
	t.eq([rig.states().count("quiet"), rig.trunk(n)["k"]["hold"]], [3, []], "whoever falls lets go")
	rig.strike("b", n)
	t.eq(str(rig.trunk(n)["state"]), "struck", "and a friend strikes it")
	# Whoever struck it falls or leaves before it answers: it answers all the same.
	rig.fall("b")
	rig.s = rig.s.copy()
	rig.s.players = rig.s.players.filter(func(p: Run.RunPlayer) -> bool: return p.id != "b")
	rig.tick(roundi(Rules.DELAY / DT) + 2)
	t.eq([rig.cues()[-1], str(rig.trunk(n)["state"])], ["low", "read"], "its needle swings with nobody there")
	# Whoever comes now sees what they saw.
	var sent: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))))
	var there := Assignment.of(sent["r"])
	t.eq([Assignment.line(there), int(there["trunks"][n - 1]["n"][Rules.SWING])], [Assignment.line(rig.job()), int(rig.trunk(n)["k"]["swing"])], "a late screen reads the same list and the same pointer")
	rig.hold("c", n, Rules.HANG)
	t.check(rig.job()["done"], "and whoever came late can finish it")

func test_the_lift_and_the_words(t: T) -> void:
	var rig := Rig.new("rt-words", ["a"] as Array[String])
	t.check(Run.job_missing(rig.s), "the lift waits for it")
	t.eq(Assignment.refusal(rig.job()), "THE RING TEST IS NOT DONE.", "what the panel says")
	t.eq(Assignment.refusal(rig.job(), 120), "120 MORE TO RECORD. THE RING TEST IS NOT DONE.", "and with the pay")
	t.eq(Assignment.line(rig.job()), "TRUNKS STRUCK 0/3", "the list")
	rig.strike("a", rig.hollow())
	rig.tick(roundi(Rules.DELAY / DT))
	t.eq(Assignment.line(rig.job()), "TRUNKS STRUCK 1/3", "it counts what was struck, and says no more")
	Worker.sign_off(rig.s)
	t.check(not Run.job_missing(rig.s) and Assignment.line(rig.job()) == "RING TEST DONE", "done")

# --- the Groundskeeper ----------------------------------------------------------------------------------------

## Where he is and what he does, tick by tick, with somebody walking a round of the wood.
static func _him(seed: String, jobs: bool) -> String:
	var rules := _rules(jobs, true)
	var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], rules.deck))
	s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
	var line := PackedStringArray()
	var start := Move.body_at_cell(s.plan, s.plan.entity_start)
	for k in 1200:
		var ins: Array[Run.PlayerInput] = []
		if s.players[0].status == &"ok":
			var a := k * 0.01
			var i := Run.PlayerInput.make("a", Move.Body.make(start.x + 12.0 * cos(a), start.z + 12.0 * sin(a), 0, 0.0), EYE, 0.0, 0.0, 90.0, 70.0)
			i.emote_sound = k % 300 == 40
			ins.append(i)
		s = rules.step(s, ins, DT).state
		var h: Variant = s.garden.keeper
		line.append("%s %s %s" % [h.mode, var_to_str(h.body.x), var_to_str(h.body.z)])
	return "\n".join(line)

func test_the_groundskeeper_is_the_one_he_was(t: T) -> void:
	for i in 2 if t.quick else 10:
		var off := _him("rt-him-%d" % i, false)
		t.check(off == _him("rt-him-%d" % i, true), "%d: the same steps, with three trunks tagged" % i)
		t.check(off.contains("coming"), "%d: (he came)" % i)
	for path: String in ["res://sim/dangers/trunk_tags.gd", "res://sim/blazes.gd"]:
		var src := FileAccess.get_file_as_string(path)
		t.check(not src.contains("resident()") and not src.contains("keeper.") and not src.contains("garden.keeper"), "%s asks nothing of him" % path)

## He hears a strike as he hears any noise as loud, from where he stands, and goes where whoever struck stood.
func test_a_strike_is_a_noise_like_any_other(t: T) -> void:
	var heard := 0
	var not_heard := 0
	for i in 4 if t.quick else 24:
		var rig := Rig.new("rt-strike-%d" % i, ["a"] as Array[String], {}, true)
		if rig.job().is_empty():
			continue
		var n := 1 + i % 3
		var h: Variant = rig.s.garden.keeper
		var off := Vector2(h.body.x, h.body.z).distance_to(_flat(rig.trunk(n)))
		rig.hold("a", n, Rules.STRIKE)
		var stood: Move.Body = rig.at["a"][0]
		h = rig.s.garden.keeper
		var hears: bool = h.mode in [&"tilt", &"coming"]
		if absf(off - Rules.LOUD) > 1.5:
			t.eq(hears, off < Rules.LOUD, "%d: %.0f m off" % [i, off])
		heard += 1 if hears else 0
		not_heard += 0 if hears else 1
		if hears:
			# The striker steps off, out of his lean, and is not taken.
			var away := Me._off(rig.s, stood)
			rig.at["a"] = [away, 0.0]
			rig.tick(roundi(12.0 / DT))
			h = rig.s.garden.keeper
			t.check(Vector2(h.body.x - stood.x, h.body.z - stood.z).length() < 1.5, "%d: he came to where it was struck" % i)
			t.eq(rig.s.players[0].status, &"ok", "%d: and whoever had gone was not there" % i)
	t.check(heard > 0, "some were heard (%d of %d)" % [heard, heard + not_heard])

## A place more than his lean from `b`, and near.
static func _off(s: Run.RunState, b: Move.Body) -> Move.Body:
	var from := Floor.distances_from(s.plan, Move.cell_of(s.plan, b))
	var best := -1
	for c in from.size():
		var d := Vector2((c % s.plan.width + 0.5) * 2.0 - b.x, (c / s.plan.width + 0.5) * 2.0 - b.z).length()
		if from[c] > 0 and d > 4.6 and (best < 0 or from[c] < from[best]):
			best = c
	return Move.body_at_cell(s.plan, Floor.Pos.make(0, best % s.plan.width, best / s.plan.width))

# --- how long it takes ---------------------------------------------------------------------------------------------

func test_alone_never_having_seen_the_floor(t: T) -> void:
	var secs: Array[float] = []
	var not_done: Array[String] = []
	var floors := 11 if t.quick else 40   # of five the middle one is chance: 194 s where forty give 153
	for i in floors:
		var got := alone("rt1-%d" % (i + 3), true, 600.0)
		if got["how"] == "done":
			secs.append(got["s"])
		else:
			not_done.append("%d %s" % [i + 3, got["how"]])
	secs.sort()
	t.check(not_done.size() * 10 <= floors, "of %d floors not done: %s" % [floors, str(not_done)])
	t.check(secs[secs.size() / 2] <= 180.0, "%.0f s in the middle" % secs[secs.size() / 2])
	t.check(secs[-1] <= 330.0, "%.0f s at the longest" % secs[-1])
	t.note("alone, by the lamp, with him awake: %d of %d done, %.0f s in the middle, %.0f at the longest" % [secs.size(), floors, secs[secs.size() / 2], secs[-1]])

## Whoever knows the way does it as every bot of these tests does (tests/bed_worker.gd).
func test_whoever_knows_the_way(t: T) -> void:
	for i in 3 if t.quick else 20:
		var rig := Rig.new("rt-knows-%d" % i, ["a"] as Array[String])
		var w := Worker.new()
		var body := Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
		while rig.s.t < 300.0 and not bool(rig.job()["done"]):
			w.step(rig.s, body, DT)
			body = w.body
			rig.at["a"] = [body, w.yaw]
			rig.use["a"] = w.use
			if w.press >= 0:
				rig.press["a"] = w.press
			rig.tick()
		t.check(rig.job()["done"] and not rig.cues().has("fall"), "%d: done after %.0f s" % [i, rig.s.t])

# --- the wire ------------------------------------------------------------------------------------------------------

func test_the_wire(t: T) -> void:
	var most := 0
	for i in 8 if t.quick else 60:
		var ids: Array[String] = ["a", "b", "c", "d", "e", "f", "g", "h"]
		var rig := Rig.new("rt-wire-%d" % i, ids)
		if rig.job().is_empty():
			continue
		for n: int in [1, 2, 3]:
			rig.strike("a", n)
		rig.tick(roundi(Rules.DELAY / DT))
		most = maxi(most, JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s))).length())
	t.check(most > 0 and most <= 788, "%d bytes" % most)
	t.note("the block is %d bytes at the most, with eight players" % most)
