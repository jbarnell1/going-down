# MP1, the missing piece, the Playroom's required job (sim/dangers/track_gap.gd).
#   1. Off: the toys are what they were. On: the same toys in the same places, worth the same.
#   2. Where: every Playroom has one (or none, and then nothing of it); the gap in the toy nearest the lift it can be, the flap
#      far enough and not too far, with a hide near.
#   3. The ball: it falls, it is heard, the flap swings; one at a time; what it costs the bar; nothing in a count.
#   3b. As the floor's required job (sim/assignment.gd): the lift asks for it and the pay, its words, off by the flag for jobs.
#   4. The elbow: taken, carried, fitted, the ball gets through, the toy pays its first stage once and goes on.
#   5. It is never lost: found, fallen, gone; it goes not into the lift; a friend takes it from a hand (MP1c).
#   5b. Whoever hides keeps it with them; a friend takes it out of the hide without a sound, not in a count and through no wall;
#       the Minder does the same with it and without; and alone it comes through a count (MP1d).
#   6. Alone on foot; and by somebody who was never there.
#   7. The network: bytes, and whoever comes late.
# Its live settings are tests/test_danger_track_gap.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Prop = preload("res://tests/prop_playthings.gd")
const Worker = preload("res://tests/piece_worker.gd")
const Rules = preload("res://sim/dangers/track_gap.gd")
const Toys = preload("res://sim/dangers/playthings.gd")
const Dangers = preload("res://sim/dangers.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Rng = preload("res://sim/rng.gd")
const Seek = preload("res://sim/seek.gd")
const Sight = preload("res://sim/sight.gd")
const Places = preload("res://sim/places.gd")
const Playroom = preload("res://sim/playroom.gd")
const Protocol = preload("res://net/protocol.gd")

const Assignment = preload("res://sim/assignment.gd")

const DT := 0.05
const JOB: Array = ["track_gap"]
const Me = preload("res://tests/prop_track_gap.gd")

class Rig:
	extends Prop.Rig

	func _init(seed: String, crew := 1, tuning := {}, entity := false, job := true) -> void:
		super(seed, crew, true, tuning, entity, 4, JOB if job else [])

	func job() -> Dictionary:
		return Rules.parts_of(s.dangers.records)

	func job_() -> Dictionary:
		return Assignment.of_floor(s.dangers)

	func state(part: String) -> String:
		return str(job()[part]["state"])

	func toy() -> Dictionary:
		for r in Prop._records(s):
			if float(r["x"]) == float(job()["gap"]["x"]) and float(r["z"]) == float(job()["gap"]["z"]):
				return r
		return {}

	func stand(id: String, thing: int) -> void:
		var rec: Dictionary = job()["elbow"] if thing == Rules.TAKE else job()["gap"]
		var b := Worker._stand(rec, thing)
		var to := Rules.aim_point(rec, thing)
		at[id] = [b, atan2(-(to.x - b.x), -(to.z - b.z)), 0.0]

	func hold(id: String, thing: int, secs: float) -> void:
		stand(id, thing)
		press[id] = thing
		held[id] = true
		tick(Prop._ticks(secs))
		held.erase(id)
		tick()

	func ball(id: String) -> void:
		hold(id, Rules.BALL, Rules.PUSH + 0.1)

	func take(id: String) -> void:
		stand(id, Rules.TAKE)
		press[id] = Rules.TAKE
		tick()

static func _in_place(records: Array[Dictionary]) -> Array:
	return records.map(func(r: Dictionary) -> int: return int(r["n"][0]))

static func _sorts(records: Array[Dictionary]) -> Array:
	var out := records.map(func(r: Dictionary) -> int: return int(r["n"][0]))
	out.sort()
	return out

func test_the_toys_are_the_same_and_worth_the_same(t: T) -> void:
	var swapped := 0
	for i in 8 if t.quick else 60:
		var crew: int = [1, 2, 4, 8][i % 4]
		var off := Rig.new("mp1-same-%d" % i, crew, {}, false, false)
		var on := Rig.new("mp1-same-%d" % i, crew)
		var a := Prop._records(off.s)
		var b := Prop._records(on.s)
		t.check(a.all(func(r: Dictionary) -> bool: return (r["n"] as Array).size() < 6), "without the job no toy has a gap")
		t.eq(b.map(func(r: Dictionary) -> Array: return [r["x"], r["z"], r["level"], r["k"]["need"]]),
			a.map(func(r: Dictionary) -> Array: return [r["x"], r["z"], r["level"], r["k"]["need"]]), "the same places, each worth the same")
		t.eq(_sorts(b), _sorts(a), "the same sorts of toy")
		swapped += 0 if _in_place(a) == _in_place(b) else 1
		t.eq(on.s.floor_needed, off.s.floor_needed, "the lift asks for the same pay")
	t.check(swapped > 0, "but not each in its place: without the job no toy changes places (%d do with it)" % swapped)

func test_every_playroom_has_one_that_can_be_done(t: T) -> void:
	var without := 0
	var floors := 0
	var nearest := 0
	var afar := 0.0
	var worst := [0, 999, 0, 0]
	for i in 24 if t.quick else 300:
		var rig := Rig.new("mp1-place-%d" % i, [1, 2, 4, 8][i % 4])
		var s := rig.s
		var j := rig.job()
		floors += 1
		if j.is_empty():
			without += 1
			t.check(not s.dangers.records.any(func(r: Dictionary) -> bool: return r["kind"] == &"track_gap" or r["kind"] == &"playthings" and (r["n"] as Array).size() > 5), "none of it at all")
			continue
		var toy := rig.toy()
		t.check(not toy.is_empty() and int(toy["n"][0]) == Toys.MARBLE and Toys.gapped(toy), "the gap is in a marble run")
		var lift := Floor.distances_from(s.plan, s.plan.landing)
		var first := Prop._records(s).map(func(r: Dictionary) -> int: return lift[Floor.pos_index(s.plan, Move.cell_of(s.plan, Toys.before(r)))])
		nearest += 1 if lift[Floor.pos_index(s.plan, Move.cell_of(s.plan, Toys.before(toy)))] == first.min() else 0
		var near := Floor.distances_from(s.plan, Move.cell_of(s.plan, Rules._body_at(j["flap"])))
		var way := near[Floor.pos_index(s.plan, Move.cell_of(s.plan, Toys.before(toy)))] * 2
		var hide := 999
		for h in Playroom.hides(s.plan, s.plan.seed):
			var c := near[Floor.pos_index(s.plan, Floor.Pos.make(h.level, h.front.x / 200, h.front.y / 200))]
			if c >= 0:
				hide = mini(hide, c * 2)
		var apart := Vector3(j["flap"]["x"] - j["gap"]["x"], j["flap"]["y"] - j["gap"]["y"], j["flap"]["z"] - j["gap"]["z"]).length()
		afar = maxf(afar, apart)
		t.check(way <= Worker.HEARS, "the flap is heard from the track (%.0f m)" % way)
		t.check(way >= Rules.WAY and way <= Rules.WAY_MOST.back(), "from the track to the flap is %d m" % way)
		t.check(hide <= 14, "a hide %d m from the flap" % hide)
		t.check(lift[Floor.pos_index(s.plan, Move.cell_of(s.plan, Rules._body_at(j["flap"])))] > 0, "the flap can be walked to")
		for thing: int in [Rules.BALL, Rules.TAKE]:
			var b := Worker._stand(j["elbow"] if thing == Rules.TAKE else j["gap"], thing)
			t.check(Move.clear_at(s.plan, Run.solids_in(s), b.level, b.x, b.z, 0.3), "somebody can stand at thing %d on floor %d" % [thing, i])
		for r: Dictionary in s.dangers.records:
			if r["kind"] != &"track_gap" and int(r["level"]) == int(j["flap"]["level"]):
				t.check(Vector2(r["x"] - j["flap"]["x"], r["z"] - j["flap"]["z"]).length() > 1.0, "nothing else (%s) at the flap" % r["kind"])
		worst = [maxi(worst[0], way), mini(worst[1], way), maxi(worst[2], hide), maxi(worst[3], lift[Floor.pos_index(s.plan, Move.cell_of(s.plan, Toys.before(toy)))] * 2)]
	t.check(nearest * 10 >= (floors - without) * 9, "the gap is in the toy nearest the lift on %d of %d floors" % [nearest, floors - without])
	t.check(without * 50 <= floors, "%d of %d floors go without" % [without, floors])
	t.note("the toy nearest the lift: %d; the flap at most %.0f m from the track as the crow flies" % [nearest, afar])
	t.note("%d floors, %d without; track to flap %d to %d m, a hide at most %d m off, lift to track at most %d m" % [floors, without, worst[1], worst[0], worst[2], worst[3]])

func test_a_ball_falls_and_the_flap_answers(t: T) -> void:
	var rig := Rig.new("mp1-ball", 2, {}, true)
	rig.out_of_car()
	rig.stand("p0", Rules.BALL)
	rig.press["p0"] = Rules.BALL
	rig.held["p0"] = true
	rig.tick(Prop._ticks(Rules.PUSH - 0.1))
	rig.held.erase("p0")
	rig.tick(4)
	t.eq(rig.state("gap"), "open", "let go too soon: no ball")
	var was := rig.anger()
	rig.ball("p0")
	t.eq(rig.state("gap"), "run", "the ball is on its way")
	var sent := float(rig.job()["gap"]["since"])
	t.eq(rig.anger(), was, "and costs nothing before it falls")
	rig.press["p1"] = Rules.BALL
	rig.stand("p1", Rules.BALL)
	rig.held["p1"] = true
	rig.tick(Prop._ticks(Rules.FALLEN - (rig.s.t - sent) + 0.1))
	t.check(absf(rig.anger() - was - Rules.BALL_NOISE / 100.0) < 0.02, "falling it is a noise of %s in 100 (%.3f)" % [Rules.BALL_NOISE, rig.anger() - was])
	t.eq([rig.state("flap"), rig.cues().count("fall")], ["still", 1], "the flap is still")
	rig.tick(Prop._ticks(Rules.ARRIVED - (rig.s.t - sent) + 0.1))
	t.eq([rig.state("gap"), rig.state("flap")], ["open", "swing"], "then it jumps, and the track is free again")
	t.check(absf(float(rig.job()["flap"]["since"]) - sent - Rules.ARRIVED) < 0.11, "when the ball has come down")
	t.eq(rig.cues().count("push"), 1, "nobody sent a second one meanwhile")
	rig.held.erase("p1")
	was = rig.anger()
	rig.tick(Prop._ticks(20.0))
	t.eq(rig.state("flap"), "swing", "it claps on while the piece lies in its tray")
	t.check(rig.anger() <= was, "and that is no noise to the Minder")
	rig.take("p0")
	rig.tick(2)
	t.eq(rig.state("flap"), "still", "taken: it hangs still")
	rig.ball("p1")
	var moved := false
	for _k in Prop._ticks(Rules.ARRIVED) + 2:
		rig.tick()
		moved = moved or rig.state("flap") != "still"
	t.eq([rig.state("gap"), moved], ["open", false], "another ball comes through, and the empty box calls nobody")

func test_in_a_count_only_the_elbow(t: T) -> void:
	var rig := Rig.new("mp1-count", 1, {}, true)
	rig.out_of_car()
	rig.s.seek.anger = 0.95
	rig.ball("p0")
	for _k in Prop._ticks(8.0):
		if not rig.counting():
			rig.tick()
	t.check(rig.counting(), "a ball can bring on a count, by the bar")
	var pushed := rig.cues().count("push")
	rig.tick(Prop._ticks(Rules.ARRIVED))
	t.eq(rig.state("flap"), "swing", "the ball on its way still lands")
	rig.ball("p0")
	t.eq([rig.cues().count("push"), rig.state("gap")], [pushed, "open"], "no other ball while it runs")
	rig.take("p0")
	t.eq(rig.state("elbow"), "carried", "but the elbow may be taken")
	rig.hold("p0", Rules.FIT, Rules.SET + 0.2)
	t.eq(rig.state("gap"), "open", "and not fitted")

func test_fitted_it_runs_and_the_toy_pays_as_ever(t: T) -> void:
	var rig := Rig.new("mp1-fit", 2)
	rig.out_of_car()
	var toy := rig.toy()
	t.check(Toys.gapped(toy) and Toys.open_things(toy).is_empty(), "nothing of the toy's own is offered before")
	rig.hold("p0", Rules.FIT, Rules.SET + 0.2)
	t.eq(rig.state("gap"), "open", "nothing is fitted without the elbow")
	rig.take("p0")
	t.eq([rig.state("elbow"), Rules.carried_by(rig.job()["elbow"], "p0"), Rules.carried_by(rig.job()["elbow"], "p1")], ["carried", true, false], "taken without a ball")
	rig.take("p1")
	t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "one press takes it out of nobody's hand")
	rig.hold("p1", Rules.FIT, Rules.SET + 0.2)
	t.eq(rig.state("gap"), "open", "only its carrier fits it")
	rig.hold("p0", Rules.FIT, Rules.SET + 0.2)
	t.eq([rig.state("gap"), rig.state("elbow")], ["fitted", "set"], "fitted")
	t.eq(Rules.offered(rig.job(), Rules.TAKE, "p1"), false, "for good")
	rig.s = Run.with_quota(rig.s)
	var before := rig.s.floor_earned
	rig.ball("p1")
	t.eq(rig.state("gap"), "last", "the ball that gets through")
	rig.tick(Prop._ticks(Rules.THROUGH + 0.2))
	t.eq(rig.state("gap"), "whole", "done")
	toy = rig.toy()
	t.eq([(toy["n"] as Array).size(), int(toy["n"][1]), rig.cues().count("bell")], [5, 1, 1], "its first stage is done, the bell rang once")
	t.eq([toy["n"][2], toy["n"][3]], [toy["k"]["starts"][1], toy["k"]["layouts"][1]], "and the second stands ready")
	t.check(not Toys.open_things(toy).is_empty(), "to be worked")
	rig.tick(20)
	t.eq(int(rig.toy()["n"][1]), 1, "once only")
	t.eq(rig.s.floor_earned - before, float(ceili(float(rig.s.floor_needed) / (int(toy["k"]["need"]) * 3))), "its stage is paid as any other")
	rig.ball("p1")
	t.eq(rig.state("gap"), "whole", "nothing more of the job")

## The pay of a floor with all its toys done, with and without the job.
func test_a_floor_holds_the_same_pay(t: T) -> void:
	for i in 1 if t.quick else 4:
		var got: Array = []
		for job: bool in [true, false]:
			var rig := Rig.new("mp1-pay-%d" % i, 2, {}, false, job)
			rig.out_of_car()
			rig.s = Run.with_quota(rig.s)
			if job:
				rig.take("p0")
				rig.hold("p0", Rules.FIT, Rules.SET + 0.2)
				rig.ball("p0")
				rig.tick(Prop._ticks(Rules.THROUGH + 0.2))
			var full := 0
			for r in Prop._records(rig.s):
				for _stage in range(int(r["n"][1]), Toys.STAGES):
					rig.do_stage("p0", int(r["id"]))
				full += 1 if int(rig.rec_id(int(r["id"]))["n"][1]) == Toys.STAGES else 0
			got.append([rig.s.floor_earned, full])
		t.eq(got[0], got[1], "all the toys done earn the same (%s)" % str(got))
		t.check(float(got[0][0]) > 0.0, "and they earn something")

## A Playroom as the game's rooms have it: the kind is asked for by the flag for required jobs and by nothing else.
static func _game(seed: String, crew := 1, jobs := true, pay := false) -> Rig:
	var rig := Rig.new(seed, crew, {}, false, false)
	rig.rules.assignments = jobs
	if pay:
		rig.rules.quota = true
		rig.rules._entity_on = true
	rig.s = rig.rules.prepare(Run.create_run(seed, rig.ids, Places.FULL))
	for p in rig.s.players:
		rig.at[p.id] = [p.body, 0.0, 0.0]
	rig.events.clear()
	rig.tick()
	return rig

func test_it_is_the_playrooms_required_job(t: T) -> void:
	for i in 4 if t.quick else 30:
		var on := _game("mp1-game-%d" % i, 1 + i % 4)
		t.eq([on.s.assignments, Assignment.of_floor(on.s.dangers).get("job"), Run.job_missing(on.s)], [true, &"track_gap", true], "with jobs the lift waits for it")
		var off := _game("mp1-game-%d" % i, 1 + i % 4, false)
		t.eq([off.s.assignments, Assignment.of_floor(off.s.dangers), Run.job_missing(off.s)], [false, {}, false], "without: no job")
		var was := Rig.new("mp1-game-%d" % i, 1 + i % 4, {}, false, false)
		t.eq(var_to_str(off.s.dangers.records), var_to_str(was.s.dangers.records), "and the floor is as it was")
		t.check(off.s.dangers.records.all(func(r: Dictionary) -> bool: return r["kind"] != &"track_gap"), "none of it")

func test_the_lift_asks_for_the_pay_and_the_track(t: T) -> void:
	# [pay there, job]: job "open", "done", or "none": one floor in some hundreds has no place for it, and its lift asks for the pay alone.
	for row: Array in [[false, "open"], [true, "open"], [false, "done"], [true, "done"], [true, "none"]]:
		var rig := _game("mp1-lift", 1, true, true)
		rig.out_of_car()
		rig.s = rig.s.copy()
		t.check(rig.s.quota and rig.s.floor_needed > 0, "(the floor asks for pay)")
		rig.s.floor_earned = float(rig.s.floor_needed) if row[0] else 0.0
		if row[1] == "done":
			Worker.sign_off(rig.s)
			t.check(not Toys.gapped(rig.toy()) and rig.state("gap") == "whole", "signed off, the toy has no gap")
		elif row[1] == "none":
			(rig.toy()["n"] as Array).resize(5)
			rig.s.dangers.records = rig.s.dangers.records.filter(func(r: Dictionary) -> bool: return r["kind"] != &"track_gap")
		var got: Array[String] = []
		var line := ""
		var body := Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
		for _k in 200:
			var inp := Run.PlayerInput.make("p0", body, 1.65, 0.0, 0.0, 90.0, 70.0)
			inp.call = true
			var r := rig.rules.step(rig.s, [inp] as Array[Run.PlayerInput], DT)
			rig.s = r.state
			for e in r.events:
				if e["type"] in ["callRefused", "called"]:
					got.append("%s:%s" % [e["type"], e.get("reason", "")])
					line = str(e.get("line", ""))
			if not got.is_empty():
				break
		t.eq(got, ["called:" if row[0] and row[1] != "open" else ("callRefused:job" if row[0] else "callRefused:")], "pay %s, job %s" % row)
		t.eq(line.contains("MISSING PIECE"), row[1] == "open", "it names the job when that is missing: \"%s\"" % line)

func test_the_words(t: T) -> void:
	var rig := Rig.new("mp1-words", 1)
	rig.out_of_car()
	var lines: Array[String] = [Assignment.line(rig.job_())]
	rig.ball("p0")
	rig.tick(Prop._ticks(Rules.ARRIVED) + 2)
	lines.append(Assignment.line(rig.job_()))
	rig.take("p0")
	lines.append(Assignment.line(rig.job_()))
	var lying := rig.job_().duplicate(true)
	lying["elbow"]["state"] = &"lying"
	lines.append(Assignment.line(lying))
	rig.hold("p0", Rules.FIT, Rules.SET + 0.2)
	lines.append(Assignment.line(rig.job_()))
	rig.ball("p0")
	lines.append(Assignment.line(rig.job_()))
	rig.tick(Prop._ticks(Rules.THROUGH) + 2)
	lines.append(Assignment.line(rig.job_()))
	t.eq(lines, ["PIECE MISSING", "PIECE MISSING", "PIECE FOUND", "PIECE DROPPED", "PIECE FITTED", "PIECE FITTED", "MISSING PIECE DONE"] as Array[String], "beside the pay, step by step")
	t.eq(Assignment.refusal(rig.job_()), "MISSING PIECE NOT DONE.", "what the panel says")
	t.eq(Assignment.refusal(rig.job_(), 120), "120 MORE TO RECORD. MISSING PIECE NOT DONE.", "and with the pay")
	for w: String in ["MINDER", "COUNT", "HIDE", "NOISE"]:
		t.check(not (Assignment.refusal(rig.job_()) + Assignment.open_text(rig.job_()) + "".join(lines)).contains(w), "nothing of the resident (%s)" % w)

func test_the_elbow_is_never_lost(t: T) -> void:
	# Found by the Minder: it lies where they stood, and a friend takes it up.
	var rig := Rig.new("mp1-lost", 3, {}, true)
	rig.out_of_car()
	rig.take("p0")
	var stood: Move.Body = rig.at["p0"][0]
	rig.sp("p0").status = &"found"
	rig.tick(3)
	var e: Dictionary = rig.job()["elbow"]
	t.eq([rig.state("elbow"), int(e["n"][0]), int(e["level"])], ["lying", 0, stood.level], "whoever is found leaves it")
	t.check(Vector2(e["x"] - stood.x, e["z"] - stood.z).length() < 0.5, "where they stood")
	rig.take("p1")
	t.check(Rules.carried_by(rig.job()["elbow"], "p1"), "and a friend takes it up")
	# Gone from the game, and not heard from.
	for gone: bool in [true, false]:
		rig = Rig.new("mp1-gone", 2)
		rig.out_of_car()
		rig.take("p1")
		stood = rig.at["p1"][0]
		if gone:
			rig.s.players.remove_at(1)
			rig.tick(3)
		else:
			for k in Prop._ticks(Rules.SILENT + 0.5):
				rig.s = rig.rules.step(rig.s, [Run.PlayerInput.make("p0", rig.at["p0"][0], 1.65, 0.0, 0.0, 90.0, 70.0)] as Array[Run.PlayerInput], DT).state
				if k == 20:
					t.eq(rig.state("elbow"), "carried", "a second of silence is only the network")
		e = rig.job()["elbow"]
		t.check(rig.state("elbow") == "lying" and Vector2(e["x"] - stood.x, e["z"] - stood.z).length() < 0.5, "whoever has %s leaves it there" % ["fallen silent", "left"][int(gone)])

static func _front(rig: Rig, i: int) -> Move.Body:
	var hides := Playroom.hides(rig.s.plan, rig.s.plan.seed)
	var h: Playroom.Hide = hides[i % hides.size()]
	return Move.Body.make(h.front.x / 100.0, h.front.y / 100.0, h.level, Move.feet_height(rig.s.plan, h.level, h.front.x / 100.0, h.front.y / 100.0))

## `id` gets into (or out of) the hide it stands before.
static func _climb(rig: Rig, id: String) -> void:
	rig.hide[id] = true
	rig.tick(Prop._ticks(2.0))

## `id` before the hide with this front, looking at its inside from `far` metres in front of the front spot.
static func _at_hide(rig: Rig, id: String, h: Playroom.Hide, far := 0.0) -> void:
	var out := Vector2(h.front - h.inside).normalized()
	var x := h.front.x / 100.0 + out.x * far
	var z := h.front.y / 100.0 + out.y * far
	rig.at[id] = [Move.Body.make(x, z, h.level, Move.feet_height(rig.s.plan, h.level, x, z)), atan2(out.x, out.y), 0.0]

## MP1d: whoever hides takes it in with them, sits with it and comes out with it, and it says nothing meanwhile. If they are found
## or leave the game in there, it lies on the open floor before the hide.
func test_whoever_hides_keeps_it(t: T) -> void:
	for i in 3 if t.quick else 12:
		var rig := Rig.new("mp1-hide-%d" % i, 2, {}, true)
		rig.out_of_car()
		if rig.job().is_empty():
			continue
		rig.take("p0")
		var front := _front(rig, i * 5)
		var cues := rig.cues().size()
		rig.at["p0"][0] = front
		rig.tick(2)
		var line := Assignment.line(rig.job_())
		var had: Array = []
		rig.hide["p0"] = true
		for _k in Prop._ticks(4.0):
			rig.tick()
			had.append(Rules.carried_by(rig.job()["elbow"], "p0"))
		t.eq(rig.sp("p0").phase, &"inside", "(floor %d: in the hide)" % i)
		t.check(not had.has(false), "it goes in with them and stays with them")
		t.eq(Assignment.line(rig.job_()), line, "the counter says what it said")
		if i % 3 > 0:
			if i % 3 == 1:
				rig.sp("p0").status = &"found"
			else:
				rig.s.players.remove_at(0)
			rig.tick(3)
			var e: Dictionary = rig.job()["elbow"]
			t.check(rig.state("elbow") == "lying" and Vector2(e["x"] - front.x, e["z"] - front.z).length() < 0.05 and int(e["level"]) == front.level, "%s in there: it lies before the hide" % ["", "found", "gone"][i % 3])
			rig.at["p1"] = [front, 0.0, 0.0]
			rig.press["p1"] = Rules.TAKE
			rig.tick()
			t.check(Rules.carried_by(rig.job()["elbow"], "p1"), "for a friend to take")
			continue
		_climb(rig, "p0")
		t.eq([rig.sp("p0").phase, Rules.carried_by(rig.job()["elbow"], "p0")], [&"out", true], "and out again with them")
		t.eq(rig.cues().size(), cues, "not a sound of it in all that")

## MP1d: what a friend does with F at the hide somebody sits in with it.
func test_a_friend_takes_it_out_of_a_hide(t: T) -> void:
	var kinds := {}
	for i in 4 if t.quick else 16:
		var rig := Rig.new("mp1-out-%d" % i, 2, {}, true)
		rig.out_of_car()
		if rig.job().is_empty():
			continue
		rig.take("p0")
		var hides := Playroom.hides(rig.s.plan, rig.s.plan.seed)
		var h: Playroom.Hide = hides[i * 7 % hides.size()]
		kinds[h.kind] = true
		_at_hide(rig, "p0", h)
		rig.tick(2)
		_climb(rig, "p0")
		if not t.check(rig.sp("p0").phase == &"inside", "(in the %s)" % h.kind):
			continue
		var cues := rig.cues().size()
		var anger := rig.anger()
		_at_hide(rig, "p1", h, Seek.HIDE_REACH + Rules.REACH_SLACK + 0.2)
		_hold_hand(rig, "p1", Rules.HAND_FOR + 0.2)
		t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "%s: not from too far" % h.kind)
		_at_hide(rig, "p1", h)
		rig.at["p1"][1] += PI
		_hold_hand(rig, "p1", Rules.HAND_FOR + 0.2)
		t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "%s: not looking away" % h.kind)
		_at_hide(rig, "p1", h)
		_hold_hand(rig, "p1", 0.35)
		t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "%s: a tap takes nothing" % h.kind)
		rig.tick(10)
		var events := rig.events.size()
		_hold_hand(rig, "p1", Rules.HAND_FOR + 0.1)
		t.check(Rules.carried_by(rig.job()["elbow"], "p1"), "%s: F held before it takes the piece out" % h.kind)
		t.eq([rig.sp("p0").phase, rig.sp("p0").status, rig.sp("p1").phase], [&"inside", &"ok", &"out"], "%s: the one inside stays inside" % h.kind)
		t.eq(rig.cues().size(), cues, "%s: without a sound" % h.kind)
		t.check(rig.events.slice(events).all(func(e: Dictionary) -> bool: return str(e["type"]) in ["dangerState"]), "%s: and nothing else happens (%s)" % [h.kind, str(rig.events.slice(events).map(func(e: Dictionary) -> String: return str(e["type"])))])
		t.check(rig.anger() <= anger, "%s: nor to the Minder's bar" % h.kind)
	t.note("out of %s" % str(kinds.keys()))
	# In a count F there is only ever the hide's.
	var rig := _give("mp1-hand", 2, true)
	var h: Playroom.Hide = Playroom.hides(rig.s.plan, rig.s.plan.seed)[0]
	_at_hide(rig, "p0", h)
	rig.tick(2)
	_climb(rig, "p0")
	_count(rig, "p1")
	_at_hide(rig, "p1", h)
	_hold_hand(rig, "p1", Rules.HAND_FOR + 0.3)
	t.check(rig.counting() and Rules.carried_by(rig.job()["elbow"], "p0"), "not in a count")

## No wall lets a hand through to a hide on its other side.
func test_out_of_a_hide_through_no_wall(t: T) -> void:
	var w := Dangers.Api.Who.new()
	w.up = true
	w.id = "p1"
	var other := Dangers.Api.Who.new()
	other.up = true
	other.hidden = true
	other.id = "p0"
	var would := 0
	var behind := 0
	var through := 0
	for i in 2 if t.quick else 12:
		var rig := Rig.new("mp1-wall-%d" % i, 1)
		if rig.job().is_empty():
			continue
		var plan := rig.s.plan
		var here := Prop.Reach._tick_of(rig.s)
		here.players.assign([other, w])
		var parts := rig.job().duplicate(true)
		parts["elbow"]["state"] = &"carried"
		parts["elbow"]["n"] = [Rules.tag("p0")]
		parts["elbow"]["k"]["who"] = "p0"
		for h in Playroom.hides(plan, plan.seed):
			other.body = Seek.hide_inside_body(plan, h)
			other.front = Seek.hide_front_body(plan, h)
			var f := other.front
			for k in 32:
				var far := 1.1 if k < 16 else Seek.HIDE_REACH + Rules.REACH_SLACK - 0.05
				var x := f.x + sin(TAU * k / 16.0) * far
				var z := f.z + cos(TAU * k / 16.0) * far
				if not Move.clear_at(plan, Run.solids_in(rig.s), h.level, x, z, 0.3):
					continue
				w.body = Move.Body.make(x, z, h.level, Move.feet_height(plan, h.level, x, z))
				w.yaw = atan2(x - other.body.x, z - other.body.z)
				var got := Rules.may_work(parts, Rules.HAND, w, here)
				if Sight.has_line_of_sight(plan, Sight.Point3.make(x, w.body.y + 1.65, z, h.level), Sight.Point3.make(f.x, f.y + Rules.HANDS.y, f.z, h.level)):
					would += 1 if got else 0
				else:
					behind += 1
					through += 1 if got else 0
	t.check(would > 0 and behind > 0 and through == 0, "through no wall (%d of %d; %d from before it)" % [through, behind, would])

## A count, begun by a ball `id` sends with the bar nearly full.
static func _count(rig: Rig, id: String) -> void:
	rig.s.seek.anger = 0.95
	rig.ball(id)
	for _k in Prop._ticks(8.0):
		if not rig.counting():
			rig.tick()

## All that the Minder is and wants, and what he knows of everybody.
static func _his(rig: Rig) -> Array:
	var s: Seek.SeekState = rig.s.seek
	var m := s.minder
	return [m.body.x, m.body.z, m.body.level, m.yaw, m.mode, m.goal_kind, m.goal_id, m.timer, m.draw_hide, m.look_hide, m.victim, s.anger, s.noise, s.counting, s.reasons.duplicate(),
		s.players.map(func(p: Seek.SeekPlayer) -> Array: return [p.status, p.phase, p.hide, p.sight, p.gap, p.zone, p.health])]

## MP1d: concealment. The same two players do the same on the same floor, the one with the piece and the other without: the Minder's
## bar, his way, his choices and what he finds are the same tick for tick, from the hiding to the end of the search; also when a
## friend takes it out of the hide before the count, and when one stands there trying in it.
func test_the_minder_knows_nothing_of_it(t: T) -> void:
	var looked := 0
	var found := 0
	for i in 2 if t.quick else 8:
		for friend: String in ["hides", "takes", "tries"]:
			var traces: Array = []
			for carries: bool in [true, false]:
				var rig := Rig.new("mp1-knows-%d" % i, 2, {}, true)
				rig.out_of_car()
				if rig.job().is_empty():
					break
				rig.stand("p0", Rules.TAKE)
				if carries:
					rig.press["p0"] = Rules.TAKE
				rig.tick()
				var hides := Playroom.hides(rig.s.plan, rig.s.plan.seed)
				var h: Playroom.Hide = hides[i * 5 % hides.size()]
				var trace: Array = []
				_at_hide(rig, "p0", h)
				rig.tick(2)
				_climb(rig, "p0")
				if friend == "takes":
					_at_hide(rig, "p1", h)
					_hold_hand(rig, "p1", Rules.HAND_FOR + 0.2)
					trace.append(_his(rig))
				t.eq(Rules.carried_by(rig.job()["elbow"], "p1" if friend == "takes" else "p0"), carries, "(%s it)" % ["without", "with"][int(carries)])
				_count(rig, "p1")
				t.check(rig.counting(), "(a count)")
				if friend == "tries":
					_at_hide(rig, "p1", h)
				else:
					_at_hide(rig, "p1", hides[(i * 5 + 3) % hides.size()])
					rig.tick(2)
					rig.hide["p1"] = true
				var k := 0
				var up := func(p: Seek.SeekPlayer) -> bool: return p.status == &"ok"
				while rig.counting() and k < Prop._ticks(120.0) and (rig.s.seek.players as Array).any(up):
					if friend == "tries":
						if k % 20 == 0:
							rig.press["p1"] = Rules.HAND
						rig.held["p1"] = true
					rig.tick()
					trace.append(_his(rig))
					k += 1
				t.check(not rig.counting() or not (rig.s.seek.players as Array).any(up), "(over)")
				if carries:
					looked += rig.events.filter(func(e: Dictionary) -> bool: return e["type"] in ["look", "sweep"]).size()
					found += rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == "found").size()
				traces.append(trace)
			if traces.size() == 2:
				t.check(traces[0] == traces[1], "floor %d, the friend %s: the Minder does the same with it and without (%d ticks)" % [i, friend, traces[0].size()])
	t.check(looked > 0, "(he searches)")
	t.note("he looked in %d places, found %d" % [looked, found])

## MP1d: alone: into a hide with it, through the count, out, and the job done with it.
func test_alone_it_comes_through_a_count(t: T) -> void:
	var done := 0
	var floors := 0
	for i in 3 if t.quick else 12:
		var rig := Rig.new("mp1-through-%d" % i, 1, {}, true)
		rig.out_of_car()
		if rig.job().is_empty():
			continue
		floors += 1
		var hides := Playroom.hides(rig.s.plan, rig.s.plan.seed)
		_count(rig, "p0")
		rig.take("p0")
		_at_hide(rig, "p0", hides[i * 5 % hides.size()])
		rig.tick(2)
		_climb(rig, "p0")
		for _k in Prop._ticks(120.0):
			if rig.counting():
				rig.tick()
		if rig.sp("p0").phase != &"inside" or rig.sp("p0").status != &"ok":
			t.note("floor %d: found in there" % i)
			floors -= 1
			continue
		t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "floor %d: the search is over and it is still theirs" % i)
		_climb(rig, "p0")
		rig.hold("p0", Rules.FIT, Rules.SET + 0.1)
		t.eq(rig.state("gap"), "fitted", "fitted")
		rig.ball("p0")
		rig.tick(Prop._ticks(Rules.THROUGH + 1.0))
		done += 1 if rig.state("gap") == "whole" else 0
	t.check(floors > 0 and done == floors, "the ball runs through on %d of %d" % [done, floors])

## MP1c: not into the lift: it lies before it, laid down quietly.
func test_it_goes_into_no_lift(t: T) -> void:
	var rig := Rig.new("mp1-lift-in", 1)
	rig.until("doorsOpened", 5.0)
	var inside: Move.Body = rig.at["p0"][0]
	t.check(rig.s.players[0].aboard, "(aboard)")
	rig.take("p0")
	t.eq(rig.state("elbow"), "carried", "(taken)")
	var out: Move.Body = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	rig.at["p0"][0] = out
	rig.tick(2)
	rig.at["p0"][0] = inside
	rig.tick(2)
	var e: Dictionary = rig.job()["elbow"]
	t.check(rig.s.players[0].aboard and rig.state("elbow") == "lying" and Vector2(e["x"] - out.x, e["z"] - out.z).length() < 0.05, "it does not go into the lift: it lies before it")

## MP1c: F held at a friend who carries it takes it.
static func _give(seed: String, crew := 3, entity := false) -> Rig:
	var rig := Rig.new(seed, crew, {}, entity)
	rig.out_of_car()
	rig.take("p0")
	return rig

## `id` so far from `other`, looking at them, with nothing between, and floor for `other` to step back `room` metres.
static func _before(rig: Rig, id: String, other: String, far: float, room := 0.0) -> void:
	var b: Move.Body = rig.at[other][0]
	var solids := Run.solids_in(rig.s)
	for k in 24:
		var a := TAU * k / 24.0
		var x := b.x + sin(a) * far
		var z := b.z + cos(a) * far
		if Move.clear_at(rig.s.plan, solids, b.level, x, z, 0.3) and range(-roundi(far / 0.1), roundi(room / 0.1) + 1).all(func(i: int) -> bool:
				return Move.clear_at(rig.s.plan, solids, b.level, b.x - sin(a) * 0.1 * i, b.z - cos(a) * 0.1 * i, 0.3)):
			rig.at[id] = [Move.Body.make(x, z, b.level, Move.feet_height(rig.s.plan, b.level, x, z)), atan2(x - b.x, z - b.z), 0.0]
			return

static func _hold_hand(rig: Rig, id: String, secs: float) -> void:
	rig.press[id] = Rules.HAND
	rig.held[id] = true
	rig.tick(Prop._ticks(secs))
	rig.held.erase(id)
	rig.tick()

func test_a_friend_takes_it_from_a_hand(t: T) -> void:
	var rig := _give("mp1-hand")
	_before(rig, "p1", "p0", 1.2)
	_hold_hand(rig, "p1", 0.35)
	t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "a tap takes nothing")
	rig.tick(10)
	rig.held["p1"] = true
	rig.tick(30)
	rig.held.erase("p1")
	rig.tick(10)
	t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "nor does F that was not pressed at them")
	_hold_hand(rig, "p1", Rules.HAND_FOR + 0.1)
	t.check(Rules.carried_by(rig.job()["elbow"], "p1"), "held for %s s it changes hands" % Rules.HAND_FOR)
	rig.at["p1"][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	rig.tick(5)
	t.eq([rig.state("elbow"), Rules.carried_by(rig.job()["elbow"], "p1")], ["carried", true], "and stays with whoever took it")
	_hold_hand(rig, "p1", Rules.HAND_FOR + 0.1)
	t.check(Rules.carried_by(rig.job()["elbow"], "p1"), "nobody takes it from themselves")
	# From too far, looking away, from the other storey.
	for row: Array in [[2.9, 0.0, 0.0, "too far"], [1.2, PI, 0.0, "looking away"], [1.2, 0.0, Move.LEVEL_HEIGHT, "from the other storey"]]:
		rig = _give("mp1-hand")
		rig.at["p0"][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
		rig.tick()
		_before(rig, "p1", "p0", row[0])
		var m: Move.Body = rig.at["p1"][0]
		t.check(absf(Vector2(m.x - rig.at["p0"][0].x, m.z - rig.at["p0"][0].z).length() - row[0]) < 0.01, "(%.1f m off)" % row[0])
		rig.at["p1"] = [Move.Body.make(m.x, m.z, m.level if row[2] == 0.0 else 1 - m.level, m.y if row[2] == 0.0 else (1 - m.level) * Move.LEVEL_HEIGHT), rig.at["p1"][1] + row[1], 0.0]
		_hold_hand(rig, "p1", Rules.HAND_FOR + 0.3)
		t.check(Rules.carried_by(rig.job()["elbow"], "p0"), "not %s" % row[3])
	# A step further off than the screen shows, which is some moments behind: the host lets it be.
	rig = _give("mp1-hand")
	rig.at["p0"][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	rig.tick()
	_before(rig, "p1", "p0", Rules.TAKE_FROM, 1.0)
	var far: Move.Body = rig.at["p1"][0]
	var near: Move.Body = rig.at["p0"][0]
	var away := Vector2(near.x - far.x, near.z - far.z).normalized()
	rig.press["p1"] = Rules.HAND
	rig.held["p1"] = true
	var k := 0
	while k < 12 and Rules.carried_by(rig.job()["elbow"], "p0"):
		rig.at["p0"][0] = Move.Body.make(near.x + away.x * 0.07 * k, near.z + away.y * 0.07 * k, near.level, near.y)
		rig.tick()
		k += 1
	t.check(Rules.carried_by(rig.job()["elbow"], "p1"), "from a friend who walks slowly off, too")
	# Two at once: one has it, whoever is first in the crew; the other's hand is over.
	rig = _give("mp1-hand")
	_before(rig, "p1", "p0", 1.0)
	rig.at["p2"] = rig.at["p1"].duplicate()
	for id: String in ["p1", "p2"]:
		rig.press[id] = Rules.HAND
		rig.held[id] = true
	rig.tick(40)
	t.eq([Rules.carried_by(rig.job()["elbow"], "p1"), rig.cues().count("take")], [true, 2], "two at once: one gets it, once")

## MP1c: no way for a carrier in the open to keep it from a crew: silent, on the stairs, in a count, and through no wall.
func test_nobody_keeps_it_from_the_crew(t: T) -> void:
	var rig := _give("mp1-hand", 2, true)
	rig.s.seek.anger = 0.95
	rig.ball("p1")
	for _k in Prop._ticks(8.0):
		if not rig.counting():
			rig.tick()
	_before(rig, "p1", "p0", 1.0)
	_hold_hand(rig, "p1", Rules.HAND_FOR + 0.1)
	t.check(rig.counting() and Rules.carried_by(rig.job()["elbow"], "p1"), "in a count too")
	# On the stairs, one some steps above the other.
	var stairs := 0
	var got := 0
	rig = _give("mp1-hand", 2)
	var plan := rig.s.plan
	for y in plan.height:
		for x in plan.width:
			if Floor.cell_at(plan, 0, x, y) != Floor.STAIR:
				continue
			var a := Move.body_at_cell(plan, Floor.Pos.make(0, x, y))
			for d: Vector2 in [Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2)]:
				for level in 2:
					if not Move.clear_at(plan, Run.solids_in(rig.s), level, a.x + d.x, a.z + d.y, 0.3):
						continue
					var by := Move.feet_height(plan, level, a.x + d.x, a.z + d.y)
					if absf(by - a.y) > Rules.HAND_UP:
						continue
					stairs += 1
					rig = _give("mp1-hand", 2)
					rig.at["p0"][0] = a
					rig.at["p1"] = [Move.Body.make(a.x + d.x, a.z + d.y, level, by), atan2(d.x, d.y), 0.0]
					rig.tick(2)
					_hold_hand(rig, "p1", Rules.HAND_FOR + 0.1)
					got += 1 if Rules.carried_by(rig.job()["elbow"], "p1") else 0
	t.check(stairs > 0 and got == stairs, "on the stairs from every step beside them (%d of %d)" % [got, stairs])
	# Silent, but not yet given up.
	rig = _give("mp1-hand", 2)
	_before(rig, "p1", "p0", 1.0)
	var me := func(press: bool) -> Run.PlayerInput:
		var i := Run.PlayerInput.make("p1", rig.at["p1"][0], 1.65, rig.at["p1"][1], 0.0, 90.0, 70.0)
		i.use = true
		if press:
			i.inv_op = &"lock"
			i.inv_arg = Rules.HAND
		return i
	for k in 15:
		rig.s = rig.rules.step(rig.s, [me.call(k == 0)] as Array[Run.PlayerInput], DT).state
	t.check(Rules.carried_by(rig.job()["elbow"], "p1"), "from somebody who is not heard from")
	# Through no wall.
	var w := Dangers.Api.Who.new()
	w.up = true
	w.id = "p1"
	var other := Dangers.Api.Who.new()
	other.up = true
	other.id = "p0"
	var would := 0
	var through := 0
	for i in 2 if t.quick else 12:
		rig = Rig.new("mp1-wall-%d" % i, 1)
		if rig.job().is_empty():
			continue
		var here := Prop.Reach._tick_of(rig.s)
		here.players.assign([other, w])
		var open := Dangers.Api.Tick.new()
		open.players.assign([other, w])
		var parts := rig.job().duplicate(true)
		parts["elbow"]["state"] = &"carried"
		parts["elbow"]["n"] = [Rules.tag("p0")]
		parts["elbow"]["k"]["who"] = "p0"
		var cs := float(rig.s.plan.cell_size)
		for level in 2:
			for y in rig.s.plan.height:
				for x in rig.s.plan.width - 1:
					if not Floor.is_walkable(rig.s.plan, level, x, y) or not Floor.is_walkable(rig.s.plan, level, x + 1, y) or Floor.can_step_xy(rig.s.plan, level, x, y, level, x + 1, y):
						continue
					var h := float(level) * Move.LEVEL_HEIGHT
					w.body = Move.Body.make((x + 1) * cs - 0.5, (y + 0.5) * cs, level, h)
					other.body = Move.Body.make((x + 1) * cs + 0.5, (y + 0.5) * cs, level, h)
					w.yaw = -PI / 2.0
					would += 1 if Rules.may_work(parts, Rules.HAND, w, open) else 0
					through += 1 if Rules.may_work(parts, Rules.HAND, w, here) else 0
	t.check(would > 0 and through == 0, "through no wall (%d of %d)" % [through, would])

func test_only_from_before_it(t: T) -> void:
	var rig := Rig.new("mp1-reach", 1)
	rig.out_of_car()
	for thing: int in [Rules.BALL, Rules.TAKE]:
		var rec: Dictionary = rig.job()["elbow"] if thing == Rules.TAKE else rig.job()["gap"]
		var good := Worker._stand(rec, thing)
		var to := Rules.aim_point(rec, thing)
		var look := atan2(-(to.x - good.x), -(to.z - good.z))
		var tries: Array = [[Move.Body.make(good.x, good.z, 1 - good.level, good.y), look, "from the other storey"], [good, look + PI, "looking away"],
			[Move.Body.make(2.0 * to.x - good.x, 2.0 * to.z - good.z, good.level, good.y), look + PI, "from behind the wall"]]
		var n := Vector3(good.x - to.x, 0, good.z - to.z).normalized() * 3.4
		tries.append([Move.Body.make(to.x + n.x, to.z + n.z, good.level, good.y), look, "from too far"])
		for row: Array in tries:
			rig.at["p0"] = [row[0], row[1], 0.0]
			rig.press["p0"] = thing
			rig.held["p0"] = true
			rig.tick(Prop._ticks(1.2))
			rig.held.erase("p0")
			t.eq([rig.state("gap"), rig.state("elbow")], ["open", "home"], "thing %d is not worked %s" % [thing, row[2]])

## Every spot behind a wall from a thing (or on the other storey) within arm's reach over the ground: [body, yaw, pitch, thing, the
## parts as they are then]. The elbow in its tray and lying on the floor close to a wall.
static func behind_walls(rig: Rig) -> Array:
	var out: Array = []
	var plan := rig.s.plan
	var solids := Run.solids_in(rig.s)
	var cs := float(plan.cell_size)
	var there := rig.job()
	for as_: String in ["home", "lying", "carried"]:
		var parts := there.duplicate(true)
		var e: Dictionary = parts["elbow"]
		e["state"] = StringName(as_)
		if as_ == "lying":
			var by := Rules._body_at(parts["flap"])
			e.merge({"x": by.x, "z": by.z}, true)
		elif as_ == "carried":
			e["n"] = [Rules.tag("p0")]
		for thing: int in ([Rules.TAKE] if as_ != "carried" else [Rules.BALL, Rules.FIT]):
			var rec: Dictionary = e if thing == Rules.TAKE else parts["gap"]
			var at := Rules.aim_point(rec, thing)
			for level in 2:
				for gx in range(-10, 11):
					for gz in range(-10, 11):
						var x := at.x + gx * 0.25
						var z := at.z + gz * 0.25
						if not Move.clear_at(plan, solids, level, x, z, 0.3):
							continue
						if level == int(rec["level"]) and Prop.Reach.between(Prop.Walls.segments_near(plan, level, int(floor(x / cs)), int(floor(z / cs))), Vector2(x, z), Vector2(at.x, at.z)) != Prop.Reach.WALL:
							continue
						var y := float(rec["y"]) + (level - int(rec["level"])) * Move.LEVEL_HEIGHT
						var d := at - Vector3(x, y + 1.65, z)
						out.append([Move.Body.make(x, z, level, y), atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()), thing, parts])
	return out

func test_nobody_works_it_through_a_wall(t: T) -> void:
	var w := Dangers.Api.Who.new()
	w.up = true
	w.id = "p0"
	var would := 0
	var through := 0
	for i in 6 if t.quick else 40:
		var rig := Rig.new("mp1-wall-%d" % i, 1)
		if rig.job().is_empty():
			continue
		var here := Prop.Reach._tick_of(rig.s)
		for b: Array in behind_walls(rig):
			w.body = b[0]
			w.yaw = b[1]
			would += 1 if Rules.may_work(b[4], b[3], w, Dangers.Api.Tick.new()) else 0
			through += 1 if Rules.may_work(b[4], b[3], w, here) else 0
	t.eq(through, 0, "nothing is worked from behind a wall or from the other storey")
	t.check(would > 0, "(and it would, but for the walls: %d)" % would)

## What a player at the thing is offered, by the look alone, as the screen asks.
func test_the_look_finds_the_thing(t: T) -> void:
	var rig := Rig.new("mp1-look", 1)
	rig.out_of_car()
	var j := rig.job()
	for thing: int in [Rules.BALL, Rules.TAKE]:
		var rec: Dictionary = j["elbow"] if thing == Rules.TAKE else j["gap"]
		var b := Worker._stand(rec, thing)
		var to := Rules.aim_point(rec, thing)
		var eye := Vector3(b.x, b.y + 1.65, b.z)
		var yaw := atan2(-(to.x - b.x), -(to.z - b.z))
		var pitch := atan2(to.y - eye.y, Vector2(to.x - b.x, to.z - b.z).length())
		t.eq(Rules.aimed(j, "p0", eye, b.level, yaw, pitch), thing, "looking at thing %d offers it" % thing)
		t.eq(Rules.aimed(j, "p0", eye, b.level, yaw + PI, pitch), -1, "looking away offers nothing")
	rig.take("p0")
	j = rig.job()
	var b := Worker._stand(j["gap"], Rules.FIT)
	var to := Rules.aim_point(j["gap"], Rules.FIT)
	var eye := Vector3(b.x, b.y + 1.65, b.z)
	t.eq(Rules.aimed(j, "p0", eye, b.level, atan2(-(to.x - b.x), -(to.z - b.z)), atan2(to.y - eye.y, 0.95)), Rules.FIT, "with the elbow the gap is offered")

## Seconds one takes from the landing. `searches`: who was never on the floor.
static func _crew(seed: String, crew: int, searches: bool, limit := 600.0) -> Dictionary:
	var rig := Rig.new(seed, crew)
	if rig.job().is_empty():
		return {}
	var w := Worker.new()
	w.me = "p0"
	w.searches = searches
	w.rng = Rng.make_rng(seed + "ear")
	rig.at["p0"][0] = Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	var t0 := rig.s.t
	while rig.s.t - t0 < limit and w.fit(rig.s, rig.at["p0"][0], DT):
		rig.at["p0"] = [w.body, w.yaw, 0.0]
		if w.press >= 0:
			rig.press["p0"] = w.press
		if w.use:
			rig.held["p0"] = true
		else:
			rig.held.erase("p0")
		rig.tick()
	var secs := rig.s.t - t0
	rig.tick(2)
	return {"secs": secs, "done": rig.state("gap") == "whole", "stage": int(rig.toy()["n"][1])}

func test_alone_on_foot(t: T) -> void:
	for searches: bool in [false, true]:
		var secs: Array = []
		for i in (3 if searches else 6) if t.quick else 40:
			var got := _crew("mp1-foot-%d" % i, [1, 2, 4, 8][i % 4], searches)
			if got.is_empty():
				continue
			t.check(bool(got["done"]) and int(got["stage"]) == 1, "floor %d is done%s (%d s)" % [i, " by who was never there" if searches else "", got["secs"]])
			secs.append(roundi(got["secs"]))
		secs.sort()
		t.note("%s: %d to %d s, the middle %d" % ["never there" if searches else "knows the way", secs[0], secs[-1], secs[secs.size() >> 1]])
		t.check(secs[secs.size() >> 1] <= (240 if searches else 90), "in good time (%s)" % str(secs))

func test_bytes_and_whoever_comes_late(t: T) -> void:
	var most := 0
	var whole := 0
	for i in 8 if t.quick else 60:
		var rig := Rig.new("mp1-net-%d" % i, [1, 2, 4, 8][i % 4])
		if rig.job().is_empty():
			continue
		if i % 2 == 0:
			rig.take("p0")
		var block: Dictionary = Dangers.block(rig.s)
		var enc: Variant = Protocol.enc_dangers(block)
		var there: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(enc)))
		whole = maxi(whole, JSON.stringify(enc).length())
		block["r"] = (block["r"] as Array).filter(func(r: Dictionary) -> bool: return str(r["kind"]) == "track_gap")
		most = maxi(most, JSON.stringify(Protocol.enc_dangers(block)[0]).length())
		var far := Rules.parts_of(there["r"])
		var here := rig.job()
		t.check(not far.is_empty(), "a late screen has all three")
		for part: String in here:
			t.eq([str(far[part]["state"]), (far[part]["n"] as Array).map(func(v: Variant) -> int: return int(v)), int(far[part]["level"])],
				[str(here[part]["state"]), here[part]["n"], int(here[part]["level"])], "the same %s" % part)
			t.eq(Rules.aim_point(far[part], Rules.TAKE if part == "elbow" else Rules.BALL).distance_to(Rules.aim_point(here[part], Rules.TAKE if part == "elbow" else Rules.BALL)) < 0.01, true, "in the same place")
		t.check(there["r"].any(func(r: Dictionary) -> bool: return str(r["kind"]) == "playthings" and Toys.gapped(r)), "and the toy with its gap")
	t.check(most <= 300, "the job's three records are %d bytes" % most)
	t.note("the job's records %d bytes, the floor's whole block %d" % [most, whole])
