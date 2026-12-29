# AX1: the Annex's required job, two signatures (sim/dangers/signatures.gd). Its settings, its place, its rules, the lift, how
# long it takes one and two, that the Temp is what it was, and the wire. The screen's side is tests/test_signatures_view.gd.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Furniture = preload("res://sim/furniture.gd")
const Findables = preload("res://sim/findables.gd")
const Stamina = preload("res://sim/stamina.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Lonely = preload("res://sim/lonely.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Assignment = preload("res://sim/assignment.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Beds = preload("res://tests/prop_bed_count.gd")
const Me = preload("res://tests/prop_signatures.gd")

const DT := 0.05
const EYE := 1.65

static func _rules(jobs: bool, depth := 1, entity := false, kinds: Array = []) -> HostRules:
	var rules := Beds._rules(jobs, depth, entity, kinds)
	rules.deck = [Places.ANNEX, Places.ANNEX2] as Array[StringName]
	return rules

## A crew that stands where it is put, presses and holds what it is told; whoever is in `gone` sends nothing.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var at := {}
	var press := {}
	var use := {}
	var gone := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, ids: Array[String], depth := 1, tuning := {}, entity := false, kinds: Array = [], solo_desk := false) -> void:
		rules = Me._rules(true, depth, entity, kinds)
		rules.solo_desk = solo_desk
		s = rules.prepare(Run.create_run(seed, ids, rules.deck))
		if not tuning.is_empty():
			s = Run.with_tuning(s, tuning)
		tick()

	func tick(n := 1) -> void:
		for _k in n:
			var ins: Array[Run.PlayerInput] = []
			for p in s.players:
				if gone.has(p.id):
					continue
				var b: Array = at.get(p.id, [p.body, 0.0])
				var i := Run.PlayerInput.make(p.id, b[0], EYE, b[1], 0.0, 90.0, 70.0)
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

	func form() -> Dictionary:
		return job()["form"]

	func by(id: String, part: String) -> void:
		var rec: Dictionary = job()[part]
		var body := Move.Body.make(rec["x"], rec["z"], int(rec["level"]), rec["y"]) if part == "form" else Worker.spot(rec, 0.0, (Rules.BLOT_DEEP if part == "blot" else Rules.DESK_DEEP) + 0.55)
		var look := Rules.aim_point(rec)
		at[id] = [body, atan2(-(look.x - body.x), -(look.z - body.z))]

	func away(id: String) -> void:
		at[id] = [Move.body_at_cell(s.plan, s.plan.landing), 0.0]

	func hold(id: String, part: String, secs: float) -> void:
		by(id, part)
		press[id] = Rules.thing_of(job()[part])
		use[id] = true
		tick(roundi(secs / DT) + 1)
		use[id] = false
		tick()

	func signed_by(id: String) -> void:
		hold(id, "one", Rules.STAMP)

	func fall(id: String) -> void:
		var i := Dangers._index_of(s.players, id)
		s = s.copy()
		s.players = s.players.duplicate()
		Run._go_down(s, s.players, i, s.t, &"health", events)

	func cues() -> Array:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerCue" and str(e["kind"]) == Rules.KIND).map(func(e: Dictionary) -> String: return e["cue"])

# --- where -------------------------------------------------------------------------------------------------------------

func test_every_annex_floor_has_one_in_its_deep_part(t: T) -> void:
	var seeds := 24 if t.quick else 300
	var none: Array[String] = []
	var bad := {"deep": 0, "apart": 0, "in": 0, "near": 0, "drawer": 0, "reach": 0, "same": 0, "strip": 0, "blotter": 0, "red door": 0}
	var with_doors := 0
	var ways: Array[float] = []
	var strips: Array[float] = []
	var drawers := 0
	var ms := 0
	for i in seeds:
		var depth := 1 + i % 5
		var seed := "ax1-%d" % i
		var rules := _rules(true, depth, false, ["all", "breakers"] if i % 2 == 0 else ["all"])
		var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], rules.deck))
		var at0 := Time.get_ticks_usec()
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		ms = maxi(ms, (Time.get_ticks_usec() - at0) / 1000)
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		var job := Assignment.of_floor(s.dangers)
		if job.is_empty():
			none.append(seed)
			continue
		var steps := Floor.distances_from(s.plan, s.plan.landing)
		var far := 0
		for d in steps:
			far = maxi(far, d)
		var seats := {}
		for part: String in ["one", "two", "blot"]:
			seats[part] = Worker.spot(job[part], 0.0, (Rules.BLOT_DEEP if part == "blot" else Rules.DESK_DEEP) + Rules.SEAT)
		for part: String in ["one", "two"]:
			if float(steps[Floor.pos_index(s.plan, Move.cell_of(s.plan, seats[part]))]) < (Rules.DEEP_FROM[-1] * far - 1.0):
				bad["deep"] += 1
		# Whoever sits at one is alone as the resident has it, whoever sits at the other.
		var people := [Lonely.Person.make("a", seats["one"], EYE, true), Lonely.Person.make("b", seats["two"], EYE, true)]
		var across := Vector2(seats["one"].x - seats["two"].x, seats["one"].z - seats["two"].z).length() if seats["one"].level == seats["two"].level else INF
		if Lonely.company(s.plan, people[0], people[1]) or across < Rules.ACROSS:
			bad["apart"] += 1
		# The way that is open whatever the badge doors do, and it is as good as the shortest.
		var closed := Rules.closable(s.plan, (s.dangers as DangerFx.DangerFloor).records)
		with_doors += 0 if closed.is_empty() else 1
		var from_two := Rules.steps_from(s.plan, Move.cell_of(s.plan, seats["two"]), closed)
		var way := from_two[Floor.pos_index(s.plan, Move.cell_of(s.plan, seats["one"]))] * 2.0
		if way < 0.0 or way - Floor.distances_from(s.plan, Move.cell_of(s.plan, seats["two"]))[Floor.pos_index(s.plan, Move.cell_of(s.plan, seats["one"]))] * 2.0 > Rules.ROUND:
			bad["red door"] += 1
		ways.append(way)
		var strip := float(job["form"]["n"][Rules.TOTAL])
		strips.append(strip)
		if strip < way / Stamina.WALK_SPEED + 1.0 or strip >= (way - Rules.ROUND) / Stamina.WALK_SPEED + Rules.WARM + Rules.STAMP:
			bad["strip"] += 1
		if from_two[Floor.pos_index(s.plan, Move.cell_of(s.plan, seats["blot"]))] * 2.0 / Stamina.WALK_SPEED + Rules.WARM + Rules.STAMP > strip:
			bad["blotter"] += 1
		var full := Run.solids_in(s)
		var pieces := Dangers._floor_pieces(s)
		for part: String in seats:
			var rec: Dictionary = job[part]
			var small := part == "blot"
			var b := Rules.box_of(Vector2(rec["x"], rec["z"]), Vector2(roundf(sin(rec["yaw"])), roundf(cos(rec["yaw"]))), Rules.BLOT_HALF if small else Rules.DESK_HALF, Rules.BLOT_DEEP if small else Rules.DESK_DEEP)
			var rect := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
			for p: Furniture.Piece in pieces:
				if p.level == int(rec["level"]) and Rect2(Vector2(p.foot.position) / 100.0, Vector2(p.foot.size) / 100.0).intersects(rect):
					bad["in"] += 1
			for r: Dictionary in (s.dangers as DangerFx.DangerFloor).records:
				if str(r["kind"]) != Rules.KIND and int(r["level"]) == int(rec["level"]) and rect.grow(1.2).has_point(Vector2(r["x"], r["z"])):
					bad["near"] += 1
			if s.plan.entity_start.level == int(rec["level"]) and rect.grow(1.0).has_point(Vector2(s.plan.entity_start.x * 2.0 + 1.0, s.plan.entity_start.y * 2.0 + 1.0)):
				bad["near"] += 1
			if not Move.clear_at(s.plan, full, int(rec["level"]), seats[part].x, seats[part].z, 0.3):
				bad["reach"] += 1
		var bare := s.copy()
		bare.dangers = null
		var plain := Run.solids_in(bare)
		for p: Furniture.Piece in Findables.spots_for(s.plan, s.plan.seed, depth):
			var q := Beds._opened_from(s.plan, plain, p)
			if q.is_finite():
				drawers += 1
				bad["drawer"] += 0 if Move.clear_at(s.plan, full, p.level, q.x, q.y, 0.3) else 1
		if i < 6:
			var again := rules.prepare(Run.create_run(seed, ["b", "c", "d"] as Array[String], rules.deck))
			again = rules.step(again, [] as Array[Run.PlayerInput], DT).state
			var bare_of := func(x: Run.RunState) -> String:
				var j := Assignment.of_floor(x.dangers)
				return str(["one", "two", "blot", "form"].map(func(q: String) -> Array: return [j[q]["x"], j[q]["z"], j[q]["yaw"], j[q]["n"]]))
			bad["same"] += 0 if bare_of.call(again) == bare_of.call(s) else 1
	ways.sort()
	strips.sort()
	t.check(none.size() * 100 <= seeds * 3, "nearly every floor has the job (without: %d of %d, %s)" % [none.size(), seeds, str(none.slice(0, 5))])
	for key: String in bad:
		t.eq(bad[key], 0, "of %d floors, wrong in \"%s\"" % [seeds, key])
	t.check(drawers > seeds * 5, "drawers were tried (%d)" % drawers)
	t.check(with_doors * 4 > seeds, "floors with badge doors were among them (%d)" % with_doors)
	t.note("%d floors, %d without, %d with badge doors; the way between the desks %.0f, %.0f, %.0f m (least, middle, most); the strip lasts %.0f, %.0f, %.0f s; %d ms the slowest" % [
		seeds, none.size(), with_doors, ways[0], ways[ways.size() / 2], ways[-1], strips[0], strips[strips.size() / 2], strips[-1], ms])

func test_only_the_annex_and_only_with_jobs(t: T) -> void:
	for place: StringName in [&"clinic", &"playroom", &"arboretum", &"reactor", &"ward"]:
		t.check(not (Dangers.info(&"signatures")["places"] as Array).has(String(place)), "not in %s" % place)
	t.check(not Dangers.data_enabled().has(&"signatures") and not Dangers.all_kinds().has(&"signatures"), "it is not one of the dangers")
	var rules := _rules(false, 1, false, ["all"])
	var s := rules.prepare(Run.create_run("ax-off", ["a"] as Array[String], rules.deck))
	for _k in 3:
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
	t.eq(s.plan.place, &"annex", "an Annex floor")
	t.check(Assignment.of_floor(s.dangers).is_empty() and not Run.job_missing(s), "no job without the flag")
	# The floor's other things are the things they were, number for number.
	for seed: String in ["ax-same-1", "ax-same-2", "ax-same-3"]:
		var got: Array = []
		for on: bool in [false, true]:
			var r2 := _rules(on, 1, false, ["all", "breakers"])
			var s2 := r2.prepare(Run.create_run(seed, ["a"] as Array[String], r2.deck))
			s2 = r2.step(s2, [] as Array[Run.PlayerInput], DT).state
			got.append(str((s2.dangers as DangerFx.DangerFloor).records.filter(func(r: Dictionary) -> bool: return str(r["kind"]) != Rules.KIND)))
		t.eq(got[1], got[0], "%s: every other thing of the floor is where it was" % seed)

# --- the rules ---------------------------------------------------------------------------------------------------------------

func test_a_friend_waiting_and_the_straight_way(t: T) -> void:
	var rig := Rig.new("ax-two", ["a", "b"] as Array[String])
	t.eq([rig.form()["state"], rig.job()["two"]["state"], Assignment.line(rig.job())], [&"tray", &"cold", "SIGNED 0/2"], "as the crew finds it")
	rig.away("b")
	rig.signed_by("a")
	t.eq([rig.form()["state"], Rules.carried_by(rig.form(), "a"), Rules.carried_by(rig.form(), "b"), Assignment.line(rig.job())], [&"carried", true, false, "SIGNED 1/2"], "stamped and in hand")
	var total := float(rig.form()["n"][Rules.TOTAL])
	t.check(absf(Rules.wet_left(rig.form(), rig.s.t) - total) <= 0.11, "the strip is fresh")
	rig.by("b", "two")
	rig.tick(roundi(Rules.WARM / DT) - 2)
	t.eq(rig.job()["two"]["state"], &"warming", "not yet warm")
	rig.tick(4)
	t.eq(rig.job()["two"]["state"], &"warm", "warm after %.0f s" % Rules.WARM)
	# Only the carrier stamps, only with F kept down.
	rig.hold("b", "two", Rules.STAMP)
	t.eq(rig.form()["state"], &"carried", "a friend without the form stamps nothing")
	rig.hold("a", "two", Rules.STAMP * 0.6)
	t.eq(rig.form()["state"], &"carried", "a hand taken away early stamps nothing")
	t.check(Run.job_missing(rig.s), "the lift still waits")
	rig.hold("a", "two", Rules.STAMP)
	t.eq([rig.form()["state"], Assignment.line(rig.job()), Run.job_missing(rig.s)], [&"filed", "TWO SIGNATURES DONE", false], "stamped twice")
	t.eq(rig.cues(), ["stamp", "on", "warm", "filed"], "what is heard")
	t.check(rig.events.any(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise" and str(e["kind"]) == Rules.KIND and is_equal_approx(e["loud"], Rules.LOUD)), "a stamp makes a noise")
	# For good, whatever becomes of anybody.
	rig.fall("a")
	rig.away("b")
	rig.tick(200)
	rig.signed_by("b")
	t.eq([rig.form()["state"], rig.job()["done"]], [&"filed", true], "done for good")

func test_a_cold_desk_stamps_nothing_and_the_blotter_wets_it_again(t: T) -> void:
	var rig := Rig.new("ax-one", ["a"] as Array[String])
	rig.signed_by("a")
	var total := float(rig.form()["n"][Rules.TOTAL])
	rig.hold("a", "two", Rules.STAMP)
	t.eq(rig.form()["state"], &"carried", "a cold desk stamps nothing")
	rig.away("a")
	rig.tick(roundi((Rules.AWAY + 0.2) / DT))
	t.eq(rig.job()["two"]["state"], &"cold", "it is cold again when nobody is there")
	rig.tick(roundi(total / DT))
	t.eq(Rules.wet_left(rig.form(), rig.s.t), 0.0, "dry")
	t.eq(rig.form()["state"], &"carried", "and still theirs")
	rig.by("a", "two")
	rig.tick(roundi(Rules.WARM / DT) + 3)
	rig.hold("a", "two", Rules.STAMP)
	t.eq([rig.job()["two"]["state"], rig.form()["state"]], [&"warm", &"carried"], "a dry form takes no stamp from a warm desk")
	rig.hold("a", "blot", Rules.WET)
	t.check(absf(Rules.wet_left(rig.form(), rig.s.t) - total) <= 0.11, "the blotter wets it again")
	rig.press["a"] = Rules.BLOT
	rig.use["a"] = true
	var was: float = rig.form()["n"][Rules.DRY_AT]
	rig.tick(10)
	rig.use["a"] = false
	t.eq(rig.form()["n"][Rules.DRY_AT], was, "a fresh one needs none")
	rig.away("a")
	rig.tick(roundi(total / DT))
	rig.signed_by("a")
	t.check(Rules.wet_left(rig.form(), rig.s.t) > total - 0.2, "or desk ONE does, when it is dry")
	# The strip runs out under the hand: it was wet when the hand came down, so it holds.
	rig.by("a", "two")
	rig.tick(roundi(Rules.WARM / DT) + 3)
	rig.s = rig.s.copy()
	rig.s.dangers = (rig.s.dangers as DangerFx.DangerFloor).copy()
	rig.form()["n"][Rules.DRY_AT] = rig.s.t + 0.6
	rig.hold("a", "two", Rules.STAMP)
	t.eq(rig.form()["state"], &"filed", "a hand that came down in time is in time")

func test_the_form_is_never_lost(t: T) -> void:
	# The carrier falls: it lies there, still wet, and anybody takes it.
	var rig := Rig.new("ax-lost", ["a", "b"] as Array[String])
	rig.away("b")
	rig.signed_by("a")
	var there := Move.body_at_cell(rig.s.plan, Floor.Pos.make(rig.s.plan.landing.level, rig.s.plan.landing.x, rig.s.plan.landing.y))
	rig.at["a"] = [there, 0.0]
	rig.tick()
	rig.fall("a")
	rig.tick(2)
	t.eq([rig.form()["state"], rig.form()["x"], rig.form()["z"], rig.form()["level"]], [&"lying", there.x, there.z, there.level], "it lies where they fell")
	t.check(Rules.wet_left(rig.form(), rig.s.t) > 5.0, "the strip goes on drying, no faster")
	rig.by("b", "form")
	rig.press["b"] = Rules.FORM
	rig.tick()
	t.check(Rules.carried_by(rig.form(), "b"), "a friend takes it")
	# That friend is taken out of the floor.
	rig.fall("b")
	var down := rig.s.down.duplicate()
	down["b"].until = rig.s.t
	rig.s.down = down
	rig.tick(3)
	t.eq(rig.form()["state"], &"lying", "whoever is taken leaves it there")
	# The carrier leaves the game: at once when the run lets go of them, soon when they only fall silent.
	for how: String in ["removed", "silent"]:
		var r2 := Rig.new("ax-lost", ["a", "b"] as Array[String])
		var tray: Array = [r2.form()["x"], r2.form()["z"], r2.form()["yaw"]]
		r2.away("b")
		r2.signed_by("a")
		r2.away("a")
		r2.tick(5)
		if how == "removed":
			r2.s = r2.s.copy()
			r2.s.players = r2.s.players.filter(func(p: Run.RunPlayer) -> bool: return p.id != "a")
			r2.tick(2)
		else:
			r2.gone["a"] = true
			r2.tick(roundi(Rules.SILENT / DT) - 10)
			t.eq(r2.form()["state"], &"carried", "a moment's silence takes nothing")
			r2.tick(20)
		t.eq([r2.form()["state"], [r2.form()["x"], r2.form()["z"], r2.form()["yaw"]], Rules.signed(r2.form())], [&"tray", tray, false], "%s: back in the tray" % how)
		r2.signed_by("b")
		t.check(Rules.carried_by(r2.form(), "b"), "%s: and somebody else takes it from there" % how)
	# At every moment there is one form, somewhere.
	for part: String in ["one", "two", "blot", "form"]:
		t.check(rig.job().has(part), "one %s" % part)

func test_the_lift_and_the_words(t: T) -> void:
	var rig := Rig.new("ax-words", ["a"] as Array[String])
	t.check(Run.job_missing(rig.s), "the lift waits for it")
	t.eq(Assignment.refusal(rig.job()), "TWO SIGNATURES ARE NOT DONE.", "what the panel says")
	t.eq(Assignment.refusal(rig.job(), 120), "120 MORE TO RECORD. TWO SIGNATURES ARE NOT DONE.", "and with the pay")
	for text: String in [Assignment.open_text(rig.job()), Assignment.line(rig.job())]:
		t.check(text.length() <= 20, "short: \"%s\"" % text)
	Worker.sign_off(rig.s)
	t.check(not Run.job_missing(rig.s) and Assignment.line(rig.job()) == "TWO SIGNATURES DONE", "signed off")

# --- how long it takes ---------------------------------------------------------------------------------------------------------

static func _crew(seed: String, depth: int, two: bool, straight := false, limit := 500.0) -> Dictionary:
	var ids: Array[String] = ["a"]
	if two:
		ids.append("b")
	var rig := Rig.new(seed, ids, depth)
	if rig.job().is_empty():
		return {"none": true}
	var workers := {}
	for id in ids:
		var w := Worker.new()
		w.me = id
		w.waits = id == "b"
		w.straight = straight or two
		w.meets = two
		workers[id] = [w, Move.body_at_cell(rig.s.plan, rig.s.plan.landing)]
	var secs := 0.0
	var wets := 0
	while secs < limit and not bool(rig.job()["done"]):
		for id in ids:
			var w: Worker = workers[id][0]
			w.step(rig.s, workers[id][1], DT)
			workers[id][1] = w.body
			rig.at[id] = [w.body, w.yaw]
			rig.use[id] = w.use
			if w.press >= 0:
				rig.press[id] = w.press
		rig.tick()
		secs += DT
	wets = rig.cues().count("wet")
	var signed_at := -1.0
	var filed_at := -1.0
	for e in rig.events:
		if e["type"] == "dangerCue" and str(e["cue"]) == "stamp" and signed_at < 0.0:
			signed_at = e["t"]
		if e["type"] == "dangerCue" and str(e["cue"]) == "filed":
			filed_at = e["t"]
	return {"done": bool(rig.job()["done"]), "secs": secs, "wets": wets, "carry": filed_at - signed_at, "total": rig.form()["n"][Rules.TOTAL]}

func test_one_does_it_by_the_blotter_and_two_straight(t: T) -> void:
	var n := 8 if t.quick else 100
	for two: bool in [false, true]:
		var secs: Array[float] = []
		var wets := 0
		var spare := INF
		for k in n:
			var r := _crew("ax-crew-%d" % k, 1 + k % 5, two)
			if r.has("none"):
				continue
			t.check(r["done"] and (r["wets"] == 0 if two else r["wets"] >= 1), "%d: %s (%s)" % [k, "two do it straight" if two else "one does it by the blotter", str(r)])
			secs.append(r["secs"])
			wets = maxi(wets, r["wets"])
			spare = minf(spare, float(r["total"]) - float(r["carry"]))
		secs.sort()
		t.note("%s, %d floors from the lift, the shortest way known, at a walk: %.0f s at the least, %.0f in the middle, %.0f at the most; the blotter %d times at the most%s" % [
			"two" if two else "one", secs.size(), secs[0], secs[secs.size() / 2], secs[-1], wets, "; stamped with %.1f s of the strip left at the least" % spare if two else ""])

## Alone and straight to the second desk the form is dry before it is warm: on every floor.
func test_alone_the_straight_way_is_never_enough(t: T) -> void:
	for k in 4 if t.quick else 40:
		var r := _crew("ax-crew-%d" % k, 1 + k % 5, false, true)
		if not r.has("none"):
			t.check(r["done"] and r["wets"] >= 1, "%d: the blotter all the same (%s)" % [k, str(r)])

# --- the resident -----------------------------------------------------------------------------------------------------------------

## The Temp with the job on and off, step for step, while the crew does the same things and stays off the desks.
func test_the_temp_is_what_it_was(t: T) -> void:
	var hunted := 0
	for i in 3 if t.quick else 12:
		var traces: Array = []
		var paths: Array = []
		for on: bool in [false, true]:
			var rules := _rules(on, 1 + i % 2, true)
			var s := rules.prepare(Run.create_run("ax-temp-%d" % i, ["a", "b"] as Array[String], rules.deck))
			var line := PackedStringArray()
			for k in 1600:
				var ins: Array[Run.PlayerInput] = []
				for n in 2:
					# One by the lift, one alone out on the floor, where it comes for them.
					var body := Move.body_at_cell(s.plan, s.plan.landing if n == 0 else s.plan.entity_start)
					if s.players[n].status == &"ok":
						ins.append(Run.PlayerInput.make(s.players[n].id, body, EYE, 0.0, 0.0, 90.0, 70.0))
				var r := rules.step(s, ins, DT)
				s = r.state
				hunted += 1 if s.orderly.mode == &"hunt" or s.orderly.mode == &"chase" else 0
				line.append("%s %s %s" % [s.orderly.mode, var_to_str(s.orderly.body.x), var_to_str(s.orderly.body.z)])
			traces.append("\n".join(line))
			paths.append(s)
		t.check(traces[0] == traces[1], "%d: the same steps" % i)
	var src := FileAccess.get_file_as_string("res://sim/dangers/signatures.gd")
	t.check(not src.contains("resident()") and not src.contains("orderly"), "the job asks nothing of it")
	t.check(not Dangers.RESIDENT_READERS.has(&"signatures"), "nor may it")

# --- the wire -------------------------------------------------------------------------------------------------------------------------

func test_bytes_boxes_and_whoever_comes_late(t: T) -> void:
	var most := 0
	var off := 0
	var boxes := 0
	for i in 12 if t.quick else 80:
		var rig := Rig.new("ax-box-%d" % i, ["a"] as Array[String], 1 + i % 5)
		if rig.job().is_empty():
			continue
		if i < 6:
			rig.signed_by("a")
		var block: Dictionary = Dangers.block(rig.s)
		var text := JSON.stringify(Protocol.enc_dangers(block))
		most = maxi(most, text.length())
		var sent: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(text))
		var own: Array = block["solids"]
		boxes += own.size()
		for j in own.size():
			for c in 5:
				off += 0 if float(own[j][c]) == float(sent["solids"][j][c]) else 1
		var there := Assignment.of(sent["r"])
		t.eq([Assignment.line(there), Rules.carried_by(there["form"], "a")], [Assignment.line(rig.job()), i < 6], "a late screen reads the same job")
		t.check(absf(Rules.wet_left(there["form"], rig.s.t) - Rules.wet_left(rig.form(), rig.s.t)) <= 0.002, "and the same strip")
	t.check(boxes >= 24, "desks and blotters were laid (%d)" % boxes)
	t.eq(off, 0, "every box is the same on every screen, to the last digit")
	t.check(most <= 788, "%d bytes" % most)
	t.note("the block is %d bytes at the most" % most)
