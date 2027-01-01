# BC1, the bed count, the first required job (sim/assignment.gd, sim/dangers/bed_count.gd).
#   1. Off unless asked: a run without the flag is the run it was, tick for tick.
#   2. Where: every Clinic floor has one; the beds in the deep part, the register nearer the lift; nothing shut in; the
#      paper is right; what nobody has read is not sent.
#   3. The curtain hides, and opens. The band, the void, a wrong void, the lift.
#   4. The living: the warning, the start, the arm; once each; never through a curtain; health as in the Playroom.
#   5. Alone it can be done, on foot, on every floor; the Orderly is what it was.
#   6. The network: late, back again, gone; how many bytes.
# Its live settings are tests/test_danger_bed_count.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Seek = preload("res://sim/seek.gd")
const Nerve = preload("res://sim/nerve.gd")
const Settings = preload("res://sim/settings.gd")
const OrderlyFix = preload("res://sim/orderly_fix.gd")
const Furniture = preload("res://sim/furniture.gd")
const Findables = preload("res://sim/findables.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Rules = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Assignment = preload("res://sim/assignment.gd")
const HostRules = preload("res://net/host_rules.gd")
const Host = preload("res://net/host.gd")
const Protocol = preload("res://net/protocol.gd")
const Transport = preload("res://net/transport.gd")
const PlayLink = preload("res://client/play_link.gd")
const Bot = preload("res://sim/bot.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Session = preload("res://net/session.gd")
const Stamina = preload("res://sim/stamina.gd")

const Me = preload("res://tests/prop_bed_count.gd")

const DT := 0.05
const EYE := 1.65

## Rules as the game's rooms have them, as far as this job meets them.
static func _rules(jobs: bool, depth := 1, entity := false, kinds: Array = []) -> HostRules:
	var rules := HostRules.new(entity, depth, Places.with_skeletons(Places.FULL), false, false, true)
	rules.assignments = jobs
	rules.dangers = Dangers.resolve(kinds)
	rules.furniture = true
	rules.furniture_layout = true
	rules.resident_navigation = true
	rules.inventory = true
	rules.findables = true
	rules.nerve_passive = true
	return rules

## A crew that stands where it is put, presses and holds what it is told.
class Rig:
	var rules: HostRules
	var s: Run.RunState
	var at := {}
	var press := {}
	var use := {}
	var gait := {}
	var call := {}
	var events: Array[Dictionary] = []

	func _init(seed: String, ids: Array[String], depth := 1, tuning := {}, entity := false, jobs := true, kinds: Array = []) -> void:
		rules = Me._rules(jobs, depth, entity, kinds)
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
				i.gait = gait.get(p.id, &"walk")
				i.use = use.get(p.id, false)
				i.call = call.get(p.id, false)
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

	func bed(i: int) -> Dictionary:
		return job()["beds"][i]

	func register() -> Dictionary:
		return job()["register"]

	## The first bed (index) whose patient does or does not spring up.
	func find(springs: bool, more := {}) -> int:
		var beds: Array = job()["beds"]
		for i in beds.size():
			if bool(beds[i]["k"]["springs"]) == springs and not more.keys().any(func(key: String) -> bool: return beds[i]["k"][key] != more[key]):
				return i
		return -1

	func stand(id: String, body: Move.Body, look: Vector3) -> void:
		at[id] = [body, atan2(-(look.x - body.x), -(look.z - body.z))]

	func by(id: String, i: int, foot := false) -> void:
		stand(id, Worker.reading_spot(bed(i), foot), Rules.wrist_of(bed(i)))

	func open(id: String, i: int, foot := false) -> void:
		by(id, i, foot)
		press[id] = Rules.thing_of(bed(i))
		tick()

	## Holds F at a thing for `secs`.
	func hold(id: String, thing: int, secs: float) -> void:
		press[id] = thing
		use[id] = true
		tick(roundi(secs / DT) + 1)
		use[id] = false
		tick()

	func count(type: String) -> int:
		return events.filter(func(e: Dictionary) -> bool: return e["type"] == type).size()

	func at_call(id: String) -> void:
		var c := s.car
		at[id] = [Move.body_at_cell(s.plan, s.plan.landing), 0.0]

static func _seeds(t: T, quick: int, full: int) -> int:
	return quick if t.quick else full

# --- 1. off unless asked -------------------------------------------------------------------------------------

func test_off_is_the_game_as_it_was(t: T) -> void:
	t.check(not HostRules.new(true, 1).assignments, "HostRules: off unless asked")
	t.check(HostRules.assignments_by_arg(), "the game's rooms ask for it unless started with assignments=0")
	HostRules.test_off = ["assignments"]
	t.check(not HostRules.assignments_by_arg(), "and then do not")
	HostRules.test_off = []
	t.check(not Dangers.data_enabled().has(&"bed_count") and not Dangers.all_kinds().has(&"bed_count"), "it is not one of the dangers")
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	t.eq(names[-6], "assignments_", "before RB1, the last parameter but AV7C's rigger_near_ and NERVE3's nerve_recovery_ (then DESK6's solo_desk_)")
	for path: String in ["res://server/room.gd", "res://net/local_room.gd"]:
		t.check(FileAccess.get_file_as_string(path).contains("HostRules.assignments_by_arg()"), "%s asks for it" % path)
	# A run without it never reads what it added: the same crew, the same floor, with the new fields poisoned.
	for i in _seeds(t, 2, 6):
		var traces: Array = []
		for poison: bool in [false, true]:
			var rules := _rules(false, 1, true, ["all"])
			var s := rules.prepare(Run.create_run("bc-off-%d" % i, ["a", "b"] as Array[String], rules.deck))
			var line := PackedStringArray()
			var bots: Array = [Bot.create_bot(s.plan, "a", "x", 0.4), Bot.create_bot(s.plan, "b", "y", 0.8)]
			for k in 900 if not t.quick else 500:
				if poison:
					s = s.copy()
					s.assignments = true
				var ins: Array[Run.PlayerInput] = []
				for n in 2:
					if s.players[n].status == &"ok":
						Bot.step_bot(s.plan, bots[n], DT, s.orderly.body)
						var inp := Run.PlayerInput.make(s.players[n].id, bots[n].body, EYE, bots[n].yaw, bots[n].pitch, 90.0, 70.0)
						inp.raised = true
						inp.call = k % 40 == 0
						ins.append(inp)
				var r := rules.step(s, ins, DT)
				s = r.state
				line.append("%s %s %s %s" % [s.phase, var_to_str(s.orderly.body.x), var_to_str(s.crew.members.map(func(m: RefCounted) -> int: return m.tape.readings.size())),
					",".join(r.events.map(func(e: Dictionary) -> String: return str(e["type"])))])
			t.check(Assignment.of_floor(s.dangers).is_empty() and s.health.is_empty(), "no job and no health on the floor")
			t.eq(Host.hiding_block(s) == null, s.hiding == null, "nothing more is sent")
			traces.append("\n".join(line))
		t.check(traces[0] == traces[1], "without the records the lift and the run are the same (%d)" % i)

# --- 2. where -----------------------------------------------------------------------------------------------------

static func _reach_all(plan: Floor.FloorPlan, solids: Move.Solids, from: Vector2, level: int) -> Dictionary:
	# Every point a body of a player's size gets to on this storey from `from`, a quarter of a metre apart, walls and all.
	var out := {}
	var start := Vector2i((from / 0.25).round())
	var queue: Array[Vector2i] = [start]
	out[start] = true
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var to := c + d
			if not out.has(to) and Move.clear_at(plan, solids, level, to.x * 0.25, to.y * 0.25, 0.3):
				out[to] = true
				queue.append(to)
	return out

static func _near(points: Dictionary, b: Move.Body) -> bool:
	var c := Vector2i((Vector2(b.x, b.z) / 0.25).round())
	for x in range(-1, 2):
		for y in range(-1, 2):
			if points.has(c + Vector2i(x, y)):
				return true
	return false

## The first side of a piece somebody can stand at, as tests/whole_runs.gd piece_stand has it, or Vector2.INF.
static func _opened_from(plan: Floor.FloorPlan, solids: Move.Solids, p: Furniture.Piece) -> Vector2:
	var f := Vector2(Floor.dir_dx(p.facing), Floor.dir_dy(p.facing))
	for off: Array in [[f, p.d], [Vector2(-f.y, f.x), p.w], [Vector2(f.y, -f.x), p.w], [-f, p.d]]:
		var at := Vector2(p.x / 100.0, p.y / 100.0) + (off[0] as Vector2) * (float(off[1]) / 200.0 + 0.45)
		var c := Vector2i(floori(at.x / plan.cell_size), floori(at.y / plan.cell_size))
		if c.x >= 0 and c.y >= 0 and c.x < plan.width and c.y < plan.height and Floor.room_id_at(plan, p.level, c.x, c.y) == p.room and Move.clear_at(plan, solids, p.level, at.x, at.y, 0.3):
			return at
	return Vector2.INF

func test_every_clinic_floor_has_one_in_its_deep_part(t: T) -> void:
	var seeds := _seeds(t, 24, 300)
	var none: Array[String] = []
	var dirts: Array[float] = []
	var desks: Array[float] = []
	var bad := {"dirt": 0, "count": 0, "paper": 0, "living": 0, "wall": 0, "same": 0, "shut": 0, "near": 0, "drawer": 0}
	var drawers := 0
	var layouts := {}
	for i in seeds:
		var depth := 1 + i % 2
		var seed := "bc1-%d" % i
		var rules := _rules(true, depth, false, ["all"])
		var s := rules.prepare(Run.create_run(seed, ["a"] as Array[String], rules.deck))
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		var job := Assignment.of_floor(s.dangers)
		if job.is_empty():
			none.append(seed)
			continue
		layouts[s.plan.skeleton] = int(layouts.get(s.plan.skeleton, 0)) + 1
		var beds: Array = job["beds"]
		bad["count"] += 0 if beds.size() == Rules.beds_on(depth) else 1
		var reg: Dictionary = job["register"]
		var desk := OrderlyFix.dirt(s.plan, Move.cell_of(s.plan, Worker.spot(reg, 0.0, 0.9)))
		desks.append(desk)
		var numbers := {}
		var springs := 0
		var stirs := 0
		var least := 2.0
		for b: Dictionary in beds:
			var d := OrderlyFix.dirt(s.plan, Move.cell_of(s.plan, Worker.spot(b, 0.0, Bay.DEEP + 0.4)))
			least = minf(least, d)
			dirts.append(d)
			var k: Dictionary = b["k"]
			var row: Array = numbers.get(k["number"], [])
			row.append(b)
			numbers[k["number"]] = row
			springs += 1 if k["springs"] else 0
			stirs += 1 if k["look"] != Rules.STILL else 0
			if k["springs"] and k["look"] != Rules.STILL:
				bad["living"] += 1
		if least < 0.5 or desk >= least:
			bad["dirt"] += 1
		# The paper: one number twice, the later of its two days is the false bed, no other bed is, no day twice.
		var twice := numbers.values().filter(func(r: Array) -> bool: return r.size() == 2)
		var falses := beds.filter(func(b: Dictionary) -> bool: return b["k"]["false"])
		if numbers.size() != beds.size() - 1 or twice.size() != 1 or falses.size() != 1 or not twice[0].has(falses[0]) \
				or twice[0].any(func(b: Dictionary) -> bool: return int(b["k"]["day"]) > int(falses[0]["k"]["day"])):
			bad["paper"] += 1
		var listed: Array = reg["k"]["listed"].duplicate()
		var on_beds := beds.map(func(b: Dictionary) -> int: return b["k"]["number"])
		listed.sort()
		on_beds.sort()
		if listed != on_beds:
			bad["paper"] += 1
		if springs != Rules.SPRINGERS or stirs != (1 if depth == 1 else 2):
			bad["living"] += 1
		# Nothing in anything: the furniture, the other dangers, each other.
		var pieces := Dangers._floor_pieces(s)
		for b: Dictionary in beds:
			var box := Bay.box(b["x"], b["z"], b["yaw"])
			var rect := Rect2(box[0], box[1], box[2] - box[0], box[3] - box[1])
			for p: Furniture.Piece in pieces:
				if p.level == int(b["level"]) and Rect2(Vector2(p.foot.position) / 100.0, Vector2(p.foot.size) / 100.0).intersects(rect):
					bad["wall"] += 1
			for r: Dictionary in (s.dangers as DangerFx.DangerFloor).records:
				if str(r["kind"]) != "bed_count" and int(r["level"]) == int(b["level"]) and rect.grow(0.9).has_point(Vector2(r["x"], r["z"])):
					bad["near"] += 1
		# Where a drawer is opened from without the beds and the desk, it still is: the first clear side, by a body's own width.
		var full := Run.solids_in(s)
		var bare0 := s.copy()
		bare0.dangers = null
		var plain := Run.solids_in(bare0)
		for p: Furniture.Piece in Findables.spots_for(s.plan, s.plan.seed, depth):
			var at := _opened_from(s.plan, plain, p)
			if at.is_finite():
				drawers += 1
				bad["drawer"] += 0 if Move.clear_at(s.plan, full, p.level, at.x, at.y, 0.3) else 1
		# Nobody is shut in or out: what a body could walk to on the storey without the beds and the desk, it still can.
		if i < _seeds(t, 6, 40):
			var with_ := Run.solids_in(s)
			var bare := s.copy()
			bare.dangers = (s.dangers as DangerFx.DangerFloor).copy()
			(bare.dangers as DangerFx.DangerFloor).solids = {}
			(bare.dangers as DangerFx.DangerFloor).dirty()
			var without := Run.solids_in(bare)
			for level in 2:
				var from := Vector2(s.plan.landing.x + 0.5, s.plan.landing.y + 0.5) * 2.0
				if level != s.plan.landing.level:
					from = Vector2.ZERO
					for r in s.plan.rooms:
						if r.level == level and from == Vector2.ZERO and Move.clear_at(s.plan, with_, level, r.x * 2.0 + 1.0, r.y * 2.0 + 1.0, 0.3):
							from = Vector2(r.x * 2.0 + 1.0, r.y * 2.0 + 1.0)
				var before := _reach_all(s.plan, without, from, level)
				var after := _reach_all(s.plan, with_, from, level)
				for c: Vector2i in before:
					if not after.has(c) and Move.clear_at(s.plan, with_, level, c.x * 0.25, c.y * 0.25, 0.38):
						bad["shut"] += 1
				for b: Dictionary in beds:
					if int(b["level"]) == level and not (_near(after, Worker.reading_spot(b, true)) and _near(after, Worker.reading_spot(b, false))):
						bad["shut"] += 1
				if int(reg["level"]) == level and not _near(after, Worker.spot(reg, 0.0, 0.9)):
					bad["shut"] += 1
		if i < 6:
			var again := rules.prepare(Run.create_run(seed, ["b", "c", "d"] as Array[String], rules.deck))
			again = rules.step(again, [] as Array[Run.PlayerInput], DT).state
			var strip := func(x: Dictionary) -> String: return var_to_str(Assignment.of_floor(x["s"].dangers)["beds"].map(func(b: Dictionary) -> Array: return [b["x"], b["z"], b["yaw"], b["k"]["number"], b["k"]["day"], b["k"]["springs"], b["k"]["fuse"]]))
			bad["same"] += 0 if strip.call({"s": again}) == strip.call({"s": s}) else 1
	dirts.sort()
	desks.sort()
	t.eq(none.size(), 0, "every floor has the job (without: %s)" % str(none.slice(0, 5)))
	for key: String in bad:
		t.eq(bad[key], 0, "of %d floors, wrong in \"%s\"" % [seeds, key])
	t.check(drawers > seeds * 10, "drawers were tried (%d)" % drawers)
	t.check(layouts.size() == 2, "both layouts of the Clinic were drawn %s" % str(layouts))
	t.note("%d floors, %d without a job; how deep the beds stand (0 the lift, 1 the far end): %.2f at the least, %.2f in the middle; the register %.2f to %.2f" % [
		seeds, none.size(), dirts[0], dirts[dirts.size() / 2], desks[0], desks[-1]])

## Not only the place the seed picks: no place the register could be given stands where a drawer is opened from.
func test_no_place_for_the_register_is_on_a_drawers_spot(t: T) -> void:
	var tried := 0
	var on: Array[String] = []
	for i in _seeds(t, 10, 60):
		var rules := _rules(true, 1 + i % 2)
		var s := rules.prepare(Run.create_run("bc1-%d" % i, ["a"] as Array[String], rules.deck))
		var bare := s.copy()
		bare.dangers = null
		var plain := Run.solids_in(bare)
		var spots: Array = []
		for p: Furniture.Piece in Findables.spots_for(s.plan, s.plan.seed, s.depth):
			var at := _opened_from(s.plan, plain, p)
			if at.is_finite():
				spots.append([p.level, at])
		var p := Dangers._asked(Dangers.draw(s, null), &"bed_count", [] as Array[Dictionary])
		var far := 0
		for d in p.lift_steps:
			far = maxi(far, d)
		for tier: Array in Rules._desk_places(p, far, [] as Array[Dictionary]):
			for w: Dictionary in tier:
				tried += 1
				var n: Vector2 = w["n"]
				var box := Rules.desk_box((w["at"] as Vector2) + n * Bay.FACE, n)
				for q: Array in spots:
					if q[0] == int((w["cell"] as Floor.Pos).level) and Rules._from_box(box, q[1]) < 0.3:
						on.append("%d at %s" % [i, str(q[1])])
	t.check(tried > 100, "places were tried (%d)" % tried)
	t.eq(on.size(), 0, "of %d places, on a drawer's spot %s" % [tried, str(on.slice(0, 3))])

func test_only_the_clinic(t: T) -> void:
	var asked := 0
	for depth: int in [3, 4, 5]:
		var rules := _rules(true, depth)
		var s := rules.prepare(Run.create_run("bc-place", ["a"] as Array[String], rules.deck))
		s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
		# AX1: the Annex has a job of its own; RT1: the Arboretum too.
		var job: Variant = Assignment.of_floor(s.dangers).get("job")
		var own: Variant = {&"annex": &"signatures", &"arboretum": &"trunk_tags"}.get(s.plan.place if s.plan != null else &"")
		t.eq([job, Run.job_missing(s)], [own, own != null], "floor %d (%s): no bed count" % [depth, s.plan.place])
		# The kind's own rule says no too, whatever the data allows (a floor without a cell plan has no lift steps to ask).
		if s.plan != null:
			var l := Dangers.Laying.new()
			l.s = s
			l.floor_seed = "bc-place"
			l.steps = Floor.distances_from(s.plan, s.plan.landing)
			var p := Dangers._asked(l, &"bed_count", [] as Array[Dictionary])
			p.pieces = Dangers._floor_pieces(s)
			asked += 1 if not p.lift_steps.is_empty() else 0
			t.eq(Rules.new().place(p).size(), 0, "floor %d (%s): nothing is placed" % [depth, s.plan.place])
	t.check(asked > 0, "the rule was asked (%d)" % asked)

func test_what_is_not_read_is_not_sent(t: T) -> void:
	var rig := Rig.new("bc-wire", ["a"] as Array[String])
	var wire := JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))
	for b: Dictionary in rig.job()["beds"]:
		t.check(not wire.contains(str(b["k"]["number"])), "bed %d's number is not on the wire" % b["n"][0])
	t.check(not wire.contains("springs") and not wire.contains("false"), "nor who lives, nor which is false")
	var still := rig.find(false, {"look": Rules.STILL})
	var springer := rig.find(true)
	rig.open("a", still)
	rig.open("a", springer)
	t.eq([rig.bed(springer)["n"][Rules.LOOK], rig.bed(springer)["state"]], [rig.bed(still)["n"][Rules.LOOK], rig.bed(still)["state"]], "with the curtain open a springer is sent as a dead one is")

# --- 3. the curtain, the band, the void, the lift ----------------------------------------------------------------------

func test_the_curtain_hides_and_opens(t: T) -> void:
	var rig := Rig.new("bc-curtain", ["a"] as Array[String])
	var i := rig.find(false)
	var b := rig.bed(i)
	var l := Worker.spot(b, -1.2, 1.2)
	var r := Worker.spot(b, 1.2, 1.2)
	var blocked := func() -> bool: return DangerFx.line_blocked(rig.s.dangers, l.level, l.x, l.z, r.x, r.z, 2.0)
	t.check(blocked.call(), "drawn: nothing is seen through it")
	var o1 := Worker.spot(b, -1.2, 2.9)
	var o2 := Worker.spot(b, 1.2, 2.9)
	t.check(not DangerFx.line_blocked(rig.s.dangers, l.level, o1.x, o1.z, o2.x, o2.z, 2.0), "past its foot everything is")
	t.eq(Bay.drawn_in(Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))))["r"]).size(), 5, "a screen finds the same five boxes in what it is sent")
	rig.open("a", i)
	t.eq(rig.bed(i)["state"], &"open", "F draws it back")
	t.check(not blocked.call(), "open: one sees across the bed")
	t.check(rig.s.dangers.screens.size() == 4, "the others stay drawn")
	var solids := Run.solids_in(rig.s)
	t.check(Move.box_clearance(solids, l.level, b["x"] + sin(b["yaw"]), b["z"] + cos(b["yaw"])) == 0.0, "the bed is still in the way")
	rig.tick(100)
	t.eq(rig.bed(i)["state"], &"open", "and it stays open")

func test_the_register_the_band_and_the_void(t: T) -> void:
	var rig := Rig.new("bc-job", ["a", "b"] as Array[String], 1, {String(Rules.S_SPRINGERS): 0.0})
	var reg := rig.register()
	rig.stand("a", Worker.spot(reg, 0.0, 0.9), Rules.point_of(reg, Rules.BOOK))
	rig.press["a"] = Rules.REGISTER
	rig.tick()
	var listed: Array = rig.register()["n"].duplicate()
	t.eq([rig.register()["state"], listed.size()], [&"book", 5], "the register is read for all")
	var twice := listed.filter(func(v: int) -> bool: return listed.count(v) == 2)
	t.eq(twice.size(), 2, "one number is in it twice")
	var i := rig.find(false, {"false": false})
	rig.open("a", i)
	rig.hold("a", Rules.thing_of(rig.bed(i)), 1.0)
	t.eq(rig.bed(i)["n"][Rules.MARK], Rules.UNREAD, "a second at the band is not enough")
	rig.stand("a", Worker.spot(rig.bed(i), 0.0, Bay.DEEP + 0.6), Rules.aim_point(rig.bed(i), 0))
	rig.hold("a", Rules.thing_of(rig.bed(i), true), 3.0)
	t.eq(rig.bed(i)["n"][Rules.MARK], Rules.UNREAD, "a bed whose band nobody has read cannot be voided")
	rig.by("a", i)
	rig.hold("a", Rules.thing_of(rig.bed(i)), Rules.READ + 0.1)
	t.eq(rig.bed(i)["n"].slice(1, 4), [Rules.BAND_READ, rig.bed(i)["k"]["number"], rig.bed(i)["k"]["day"]], "a second and a half is: number and day stand there for all")
	rig.stand("a", Worker.spot(rig.bed(i), 0.0, Bay.DEEP + 0.6), Rules.aim_point(rig.bed(i), Rules.thing_of(rig.bed(i), true)))
	rig.hold("a", Rules.thing_of(rig.bed(i), true), Rules.VOID + 0.1)
	t.eq([rig.bed(i)["n"][Rules.MARK], rig.register()["state"]], [Rules.NOT_FALSE, &"jam"], "the wrong one: the stamp jams")
	t.check(rig.events.any(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise" and float(e["loud"]) == Rules.BUZZ_LOUD), "with a buzz")
	t.eq(rig.s.players.map(func(p: Run.RunPlayer) -> StringName: return p.status), [&"ok", &"ok"], "and nobody is hurt")
	var f := rig.find(false, {"false": true})
	rig.open("b", f)
	rig.hold("b", Rules.thing_of(rig.bed(f)), Rules.READ + 0.1)
	rig.stand("b", Worker.spot(rig.bed(f), 0.0, Bay.DEEP + 0.6), Rules.aim_point(rig.bed(f), Rules.thing_of(rig.bed(f), true)))
	rig.hold("b", Rules.thing_of(rig.bed(f), true), Rules.VOID + 0.1)
	t.eq(rig.register()["state"], &"jam", "while it is jammed no bed is voided")
	rig.tick(roundi(Rules.JAM / DT))
	t.eq(rig.register()["state"], &"book", "then it comes loose")
	rig.hold("b", Rules.thing_of(rig.bed(f), true), Rules.VOID + 0.1)
	t.eq([rig.bed(f)["n"][Rules.MARK], rig.register()["state"], rig.job()["done"]], [Rules.VOIDED, &"done", true], "the false one: done")
	t.check(rig.bed(i)["n"][Rules.NUMBER] > 0 and rig.register()["n"][0] > 0, "what was read stays read")

func test_the_lift_asks_for_both(t: T) -> void:
	# [pay there, job done] -> what a call gets.
	for row: Array in [[false, false], [false, true], [true, false], [true, true]]:
		var rules := _rules(true)
		rules.quota = true
		rules._entity_on = true
		var s := rules.prepare(Run.create_run("bc-lift", ["a"] as Array[String], rules.deck))
		t.check(s.quota and s.floor_needed > 0, "the floor asks for pay")
		var needed := s.floor_needed
		var line := ""
		var body := s.players[0].body
		var got: Array[String] = []
		for k in 900:
			var inp := Run.PlayerInput.make("a", body, EYE, 0.0, 0.0, 90.0, 70.0)
			if s.phase == &"unloading" and k > 100 or s.phase == &"away":
				body = Move.body_at_cell(s.plan, s.plan.landing)
				inp.body = body
			if s.phase == &"away":
				s = s.copy()
				s.floor_earned = float(needed) if row[0] else 0.0
				if row[1]:
					for r: Dictionary in (s.dangers as DangerFx.DangerFloor).records:
						if Rules.is_register(r):
							r["state"] = &"done"
				inp.call = true
			var r := rules.step(s, [inp] as Array[Run.PlayerInput], DT)
			s = r.state
			for e in r.events:
				if e["type"] in ["callRefused", "called"]:
					got.append("%s:%s" % [e["type"], e.get("reason", "")])
					line = str(e.get("line", ""))
			if not got.is_empty():
				break
		t.eq(s.floor_needed, needed, "the pay asked for is the same")
		t.eq(got, [["callRefused:"], ["callRefused:"], ["callRefused:job"], ["called:"]][int(row[0]) * 2 + int(row[1])], "pay %s, job %s" % row)
		t.eq(line.contains("BED COUNT"), not row[1], "it names the job when that is missing: \"%s\"" % line)
		t.eq(line.contains("TO RECORD"), not row[0] and not row[1], "and the pay, when that is")

func test_the_words(t: T) -> void:
	var rig := Rig.new("bc-words", ["a"] as Array[String])
	t.eq(Assignment.line(rig.job()), "BANDS READ 0/5", "beside the pay")
	t.eq([Assignment.line({}), Assignment.of([])], ["", {}], "nothing without a job")
	for text: String in [Assignment.refusal(rig.job()), Assignment.refusal(rig.job(), 120), Assignment.line(rig.job())]:
		for w: String in ["ORDERLY", "LOOK", "WATCH", "ALIVE", "STILL"]:
			t.check(not text.contains(w), "\"%s\" says nothing of the resident or the living" % text)

# --- 4. the living ----------------------------------------------------------------------------------------------------

## Opens springer `i` for "a" and reads until it stirs.
static func _stir(rig: Rig, i: int, foot := false) -> void:
	rig.open("a", i, foot)
	rig.press["a"] = Rules.thing_of(rig.bed(i))
	rig.use["a"] = true
	for _k in 40:
		rig.tick()
		if rig.bed(i)["state"] == &"stir":
			return

func test_the_warning_comes_first_and_a_step_back_is_enough(t: T) -> void:
	var seen := 0
	for k in _seeds(t, 5, 40):
		for foot: bool in [false, true]:
			var rig := Rig.new("bc-warn-%d" % k, ["a"] as Array[String], 1 + k % 2)
			var i := rig.find(true)
			_stir(rig, i, foot)
			t.eq(rig.bed(i)["state"], &"stir", "%d: it stirs under the hand" % k)
			t.eq(rig.bed(i)["n"][Rules.MARK], Rules.UNREAD, "and the reading is broken off")
			t.check(rig.events.any(func(e: Dictionary) -> bool: return e["type"] == "dangerCue" and e["cue"] == &"stir" or str(e.get("cue", "")) == "stir"), "it is heard")
			var t0 := rig.s.t
			rig.use["a"] = false
			var full := Run.nerve_of(rig.s, "a")
			while rig.bed(i)["state"] == &"stir" and rig.s.t - t0 < 5.0:
				t.check(rig.s.health.is_empty() and rig.count("dangerStartle") == 0, "nothing is taken during the warning")
				rig.tick()
			t.check(rig.s.t - t0 >= Rules.WARN_LEAST - 1e-6, "the warning is %.2f s" % (rig.s.t - t0))
			t.eq(rig.count("dangerStartle"), 1, "then the start")
			t.check(Run.nerve_of(rig.s, "a") <= full - Rules.NERVE + 2.0, "nerve %.0f from %.0f" % [Run.nerve_of(rig.s, "a"), full])
			# One steps back now, as it sits up; the other has not moved.
			if k % 2 == 0:
				rig.at["a"] = [Worker.spot(rig.bed(i), 0.0, Bay.DEEP + 0.95), rig.at["a"][1]]
			rig.tick(roundi(Rules.RISE / DT) + 2)
			t.eq(rig.bed(i)["state"], &"sunk", "it sinks back")
			t.eq(rig.count("dangerHurt"), 0 if k % 2 == 0 else 1, "the arm %s" % ("finds nobody" if k % 2 == 0 else "lands"))
			if k % 2 == 1:
				t.check(absf(Run.health_of(rig.s, "a") - (100.0 - Rules.HEALTH)) < 6.0, "health %.1f" % Run.health_of(rig.s, "a"))
			# Once, ever; and its band can be read like any other.
			rig.by("a", i, foot)
			rig.hold("a", Rules.thing_of(rig.bed(i)), Rules.READ + 0.1)
			t.eq([rig.bed(i)["n"][Rules.MARK], rig.bed(i)["state"], rig.count("dangerStartle")], [Rules.BAND_READ, &"sunk", 1], "then the band is read in peace")
			seen += 1
	t.note("%d springers" % seen)

## BC2: how long after the warning's first moment it is to be seen that it has begun (the hand 5 cm off the sheet:
## tests/test_bed_count_view.gd the_warning_is_seen measures it), and how long a person takes to move after that.
const SEEN := 0.20
const REACTION := 0.35

## A reader at bed `i`, standing right against it at its side or its foot, who walks (3 m/s, as the keys do: the screen's
## own walk, with walls, furniture and every bed and curtain in the way) backwards from the wrist once `after` seconds of
## the warning are over; brought to a stop by something behind, after another reaction towards the bed's foot. Not
## `straight`: past the foot at once, the way they came in. {out: when
## they were out of the arm's reach (INF: never), blocked, hurt}.
static func _back_out(rig: Rig, i: int, foot: bool, after: float, straight: bool) -> Dictionary:
	var rec := rig.bed(i)
	rec["k"]["springs"] = true
	rig.open("a", i, foot)
	var walk := func(b: Move.Body, dir: Vector2, metres: float) -> Move.Body:
		return Session.move_local(rig.s.plan, &"away", b, dir.x * metres, dir.y * metres, Session.PLAYER_RADIUS, true, true, Dangers.block(rig.s))
	var wrist := Rules.wrist_of(rec)
	# Right against it: the nearest one can stand.
	var body: Move.Body = rig.at["a"][0]
	var n := Vector2(roundf(sin(float(rec["yaw"]))), roundf(cos(float(rec["yaw"]))))
	var side := Vector2(n.y, -n.x) * float(rec["n"][Rules.SIDE])
	for _k in 10:
		body = walk.call(body, -n if foot else -side, 0.05)
	rig.stand("a", body, wrist)
	rig.press["a"] = Rules.thing_of(rec)
	rig.use["a"] = true
	for _k in 40:
		rig.tick()
		if rig.bed(i)["state"] == &"stir":
			break
	if rig.bed(i)["state"] != &"stir":
		return {"out": INF, "blocked": false, "hurt": false, "asked": false}
	rig.use["a"] = false
	var t0 := rig.s.t
	var hurts := rig.count("dangerHurt")
	var hip := Rules.point_of(rec, Vector3(0, 0, Rules.HIP))
	var out := INF
	var turn := INF if straight else 0.0
	while rig.bed(i)["state"] != &"sunk":
		var t := rig.s.t - t0
		if t >= after - 1e-6:
			var from := body
			var back := Vector2(body.x - wrist.x, body.z - wrist.z).normalized()
			body = walk.call(body, (n + side * 0.2).normalized() if t >= turn - 1e-6 else back, Stamina.WALK_SPEED * DT)
			if turn == INF and Vector2(body.x - from.x, body.z - from.z).length() < 0.5 * Stamina.WALK_SPEED * DT:
				turn = t + REACTION
			rig.stand("a", body, wrist)
		rig.tick()
		if out == INF and Vector2(body.x - hip.x, body.z - hip.z).length() > Rules.ARM:
			out = rig.s.t - t0
	return {"out": out, "blocked": straight and turn - REACTION < out, "hurt": rig.count("dangerHurt") > hurts, "asked": true}

func test_a_reader_can_back_out_in_time(t: T) -> void:
	var lands := Rules.WARN + Rules.SWIPE
	for foot: bool in [false, true]:
		for how: Array in [["hears it", REACTION], ["sees it, the sound off", SEEN + REACTION]]:
			for straight: bool in [true, false]:
				if foot and not straight:
					continue
				var worst := 0.0
				var n := 0
				var caught: Array[String] = []
				var free := 0
				for k in _seeds(t, 4, 30):
					var rig := Rig.new("bc-out-%d" % k, ["a"] as Array[String], 1 + k % 2)
					for i in (rig.job()["beds"] as Array).size():
						var r := _back_out(rig, i, foot, float(how[1]), straight)
						t.check(bool(r["asked"]), "%d bed %d: the band is read from there" % [k, i + 1])
						n += 1
						worst = maxf(worst, float(r["out"]))
						if bool(r["hurt"]):
							caught.append("%d bed %d: out after %.2f s" % [k, i + 1, r["out"]])
							free += 0 if bool(r["blocked"]) else 1
				var who := "%s, %s, %s" % ["foot" if foot else "side", how[0], "straight back" if straight else "past the foot"]
				t.note("%s: %d beds, the slowest out of reach after %.2f s (the arm lands at %.2f s); %d caught %s" % [who, n, worst, lands, caught.size(), str(caught)])
				# From the foot, and from the side past the foot, everybody gets away. Straight back from the side somebody may
				# back into a wall or the next bed and lose the time it takes to notice: never but for that, and seldom.
				if foot or not straight:
					t.check(caught.is_empty(), "%s: %d of %d are caught: %s" % [who, caught.size(), n, str(caught.slice(0, 4))])
				else:
					t.check(free == 0 and caught.size() <= ceili(0.05 * n), "%s: %d of %d are caught, %d with nothing behind them: %s" % [who, caught.size(), n, free, str(caught.slice(0, 4))])

func test_two_at_once_and_only_whom_it_can_touch(t: T) -> void:
	var rig := Rig.new("bc-two", ["a", "b", "c"] as Array[String])
	var i := rig.find(true)
	rig.by("b", i, true)
	rig.stand("c", Worker.spot(rig.bed(i), 0.0, Bay.DEEP + 1.4), Rules.wrist_of(rig.bed(i)))
	rig.open("a", i)
	rig.press = {"a": Rules.thing_of(rig.bed(i)), "b": Rules.thing_of(rig.bed(i))}
	rig.use = {"a": true, "b": true}
	rig.tick(120)
	t.eq([rig.count("dangerStartle"), rig.count("dangerHurt")], [1, 1], "one start and one blow for the two of them")
	t.eq(Run.health_of(rig.s, "c"), 100.0, "and none for who stands further off")
	# Through a curtain: a second bed's box stands between.
	var bed := rig.bed(i)
	var k := Dangers.Api.Tick.new()
	var w := Dangers.Api.Who.new()
	w.id = "x"
	w.up = true
	w.body = Worker.spot(bed, Bay.HALF + 0.5, Rules.HIP)
	k.players = [w] as Array[Dangers.Api.Who]
	k.plan = rig.s.plan
	k.records = [bed] as Array[Dictionary]
	t.eq(Rules.in_reach(bed, k), "x", "beside it: in reach")
	var other := bed.duplicate(true)
	var mid := Worker.spot(bed, Bay.HALF + 0.25, 0.0)
	other["x"] = mid.x
	other["z"] = mid.z
	other["state"] = &"drawn"
	k.records = [bed, other] as Array[Dictionary]
	t.eq(Rules.in_reach(bed, k), "", "a drawn curtain between them: not")

func test_health_is_the_playrooms(t: T) -> void:
	var rig := Rig.new("bc-health", ["a", "b"] as Array[String], 1, {String(Rules.S_HEALTH): 60.0})
	var i := rig.find(true)
	_stir(rig, i)
	rig.tick(40)
	rig.use["a"] = false
	var had := Run.health_of(rig.s, "a")
	t.check(had > 40.0 and had < 45.0, "a blow of 60: %.1f" % had)
	rig.tick(20)
	t.check(absf(Run.health_of(rig.s, "a") - had - Seek.REST_GAIN) < 0.2, "standing gives back the Playroom's %s a second" % Seek.REST_GAIN)
	var block: Dictionary = Host.hiding_block(rig.s)
	t.check(absf(float(block["players"][0]["health"]) - Run.health_of(rig.s, "a")) < 1e-6 and block["players"][1]["health"] == 100.0, "and is sent as the Playroom's is")
	# The whole way to a screen, where nobody has hidden: the host's world, the wire, the row the health bar reads.
	t.check(rig.s.hiding == null, "nobody has hidden")
	var host := Host.new(Transport.MemoryNetwork.new("bc-health").connect_peer("host"), "bc-health", ["a", "b"] as Array[String], 0.0)
	host.state = rig.s
	var got: Dictionary = Protocol.dec_world(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_world(host.world(true)))))
	var row: Variant = PlayLink.seek_row_of(got, "a")
	t.check(row is Dictionary and absf(float((row as Dictionary).get("health", 100.0)) - Run.health_of(rig.s, "a")) < 0.02, "a's own screen has it: %s" % str(row))
	# A second one takes what is left: down, as there; healed, half.
	var j := -1
	for q: int in (rig.job()["beds"] as Array).size():
		if bool(rig.bed(q)["k"]["springs"]) and q != i:
			j = q
	rig.s = rig.s.copy()
	rig.s.health = {"a": 30.0}
	_stir(rig, j)
	rig.tick(40)
	rig.use["a"] = false
	t.eq([rig.s.players[0].status, rig.s.down["a"].by if rig.s.down.has("a") else ""], [&"down", &"health"], "at 0 they are down by it, not out")
	var lying := rig.s.players[0].body
	rig.at["a"] = [lying, 0.0]
	rig.stand("b", lying, Vector3(lying.x, 0, lying.z + 1.0))
	rig.use["b"] = true
	rig.tick(roundi(30.0 / DT))
	t.eq(rig.s.players[0].status, &"ok", "somebody helps them up")
	t.check(Run.health_of(rig.s, "a") >= Run.HEAL_HEALTH, "with the Playroom's %s" % Run.HEAL_HEALTH)
	# Whole, nobody goes down at one blow, whatever the host has set.
	var rig2 := Rig.new("bc-health", ["a"] as Array[String])
	var ctx := {"left": 0.0}
	rig2.s = rig2.s.copy()
	rig2.at["a"] = [Worker.reading_spot(rig2.bed(i), true), 0.0]
	rig2.tick()
	var c := Dangers.Ctx.new()
	c.s = rig2.s.copy()
	c.t = rig2.s.t
	c.d = c.s.dangers
	c.players = c.s.players
	c.kind = &"bed_count"
	t.check(Dangers._ask(c, &"hurt", rig2.bed(i), ["a", 500.0]), "a blow of 500")
	t.eq([c.players[0].status, Run.health_of(c.s, "a")], [&"ok", 1.0], "leaves somebody whole on their feet")

# --- 5. alone, on foot; the Orderly ---------------------------------------------------------------------------------------

## One player does it all on foot from the lift. {done, secs, metres, hurt, starts}.
static func _alone(seed: String, depth: int, foot: bool, back := true, guesses := false, limit := 600.0) -> Dictionary:
	var rig := Rig.new(seed, ["a"] as Array[String], depth)
	var w := Worker.new()
	w.from_foot = foot
	w.steps_back = back
	w.guesses = guesses
	var body := Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	var secs := 0.0
	while secs < limit:
		var more := w.step(rig.s, body, DT)
		if not more or rig.s.players[0].status != &"ok":
			break
		body = w.body
		rig.at["a"] = [body, w.yaw]
		rig.use["a"] = w.use
		if w.press >= 0:
			rig.press["a"] = w.press
		rig.tick()
		secs += DT
	return {"done": bool(rig.job().get("done", false)), "secs": secs, "metres": w.metres, "hurt": rig.count("dangerHurt"), "starts": rig.count("dangerStartle"), "reg": rig.register()["state"],
		"ok": rig.s.players[0].status == &"ok"}

func test_alone_on_foot(t: T) -> void:
	var secs: Array[float] = []
	var hurt := 0
	var starts := 0
	for k in _seeds(t, 10, 100):
		var r := _alone("bc-alone-%d" % k, 1 + k % 2, k % 3 == 0)
		t.check(r["done"] and r["ok"], "%d: one player alone does it (%s)" % [k, str(r)])
		secs.append(r["secs"])
		hurt += r["hurt"]
		starts += r["starts"]
	secs.sort()
	t.eq(hurt, 0, "who steps back at the warning is never hit (%d starts)" % starts)
	t.note("%d floors alone at walking pace, with the shortest way known: %.0f s at the least, %.0f in the middle, %.0f at the most; %d starts" % [secs.size(), secs[0], secs[secs.size() / 2], secs[-1], starts])
	var g := _alone("bc-guess", 1, true, false, true, 900.0)
	t.check(g["done"] and g["ok"], "who guesses and never steps back gets there too, later: %s" % str(g))

## The Orderly as it was: the same steps with the job on and off while the crew keeps to the lift's side.
func test_the_orderly_is_what_it_was(t: T) -> void:
	for k in _seeds(t, 3, 12):
		var out: Array = []
		for on: bool in [false, true]:
			var rules := _rules(on, 1, true)
			var s := rules.prepare(Run.create_run("bc-orderly-%d" % k, ["a"] as Array[String], rules.deck))
			var start := s.orderly.body
			if on:
				s = rules.step(s, [] as Array[Run.PlayerInput], DT).state
				var job := Assignment.of_floor(s.dangers)
				for b: Dictionary in job["beds"]:
					t.check(DangerFx._segment_hits_box(start.x, start.z, start.x + 0.001, start.z, Bay.box(b["x"], b["z"], b["yaw"])) == false or int(b["level"]) != start.level, "it does not start in a bed")
			out.append([start.x, start.z, start.level, s.orderly.mode, Run.resident_of(s).trait_name])
		t.eq(out[1], out[0], "%d: where it starts and what it is" % k)
	# No bed ever wakes it or is recorded: nothing here names the crew's instrument or the resident.
	var src := FileAccess.get_file_as_string("res://sim/dangers/bed_count.gd")
	t.check(not src.contains("Instr") and not src.contains("resident()"), "the beds ask nothing of it")
	t.check(not Dangers.RESIDENT_READERS.has(&"bed_count"), "nor may they")

# --- 6. the network ---------------------------------------------------------------------------------------------------------

func test_bytes_and_whoever_comes_late(t: T) -> void:
	var rig := Rig.new("bc-net", ["a"] as Array[String], 2)
	var fresh := JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s))).length()
	t.check(fresh < 1100, "%d bytes as the crew arrives" % fresh)
	var w := Worker.new()
	var body := Move.body_at_cell(rig.s.plan, rig.s.plan.landing)
	for _k in 12000:
		if not w.step(rig.s, body, DT):
			break
		body = w.body
		rig.at["a"] = [body, w.yaw]
		rig.use["a"] = w.use
		if w.press >= 0:
			rig.press["a"] = w.press
		rig.tick()
	# Somebody who joins now has only this.
	var sent: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))))
	var there := Assignment.of(sent["r"])
	t.eq([there["done"], there["part"], there["of"], Assignment.line(there)], [true, rig.job()["part"], 6, "BED COUNT DONE"], "a late screen reads the same job")
	t.eq((there["register"]["n"] as Array).map(func(v: float) -> int: return int(v)), rig.register()["n"], "and the same register")
	var last := JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s))).length()
	t.note("the block is %d bytes as the crew arrives and %d when it is done (6 beds, the register, their %d solid boxes)" % [fresh, last, rig.s.dangers.solids.size()])
	t.check(last < 1200, "%d bytes at the end" % last)

## The screens get the beds' and the desk's boxes through the network, and predict their own walk against them: not a digit
## may differ from the host's.
func test_the_boxes_are_the_same_on_every_screen(t: T) -> void:
	var boxes := 0
	var off: Array[String] = []
	for i in _seeds(t, 12, 80):
		var rig := Rig.new("bc-box-%d" % i, ["a"] as Array[String], 1 + i % 2)
		var own: Array = Dangers.block(rig.s)["solids"]
		var sent: Array = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers(Dangers.block(rig.s)))))["solids"]
		boxes += own.size()
		if own.size() != sent.size():
			off.append("%d: %d boxes, %d sent" % [i, own.size(), sent.size()])
			continue
		for j in own.size():
			for c in 5:
				if float(own[j][c]) != float(sent[j][c]):
					off.append("%d: host %s, screen %s" % [i, own[j], sent[j]])
					break
	t.check(boxes > 60, "beds and desks were laid (%d boxes)" % boxes)
	t.check(off.is_empty(), "%d of %d boxes differ: %s" % [off.size(), boxes, off.slice(0, 2)])

func test_somebody_who_leaves_lets_go(t: T) -> void:
	var rig := Rig.new("bc-leave", ["a", "b"] as Array[String], 1, {String(Rules.S_SPRINGERS): 0.0})
	rig.open("a", 0)
	rig.press["a"] = Rules.thing_of(rig.bed(0))
	rig.use["a"] = true
	rig.tick(10)
	t.check(rig.bed(0)["k"]["hold"] != null, "a hand on the band")
	var ins: Array[Run.PlayerInput] = []
	for _k in 6:
		rig.s = rig.rules.step(rig.s, ins, DT).state
	t.eq(rig.bed(0)["k"]["hold"], null, "gone, it is free")
	rig.use["a"] = false
	rig.by("b", 0)
	rig.at["a"] = [Move.body_at_cell(rig.s.plan, rig.s.plan.landing), 0.0]
	rig.hold("b", Rules.thing_of(rig.bed(0)), Rules.READ + 0.1)
	t.eq(rig.bed(0)["n"][Rules.MARK], Rules.BAND_READ, "and somebody else reads it")
	# Out of the run altogether, with the hand still on it: the same.
	var gone := Rig.new("bc-leave", ["a", "b"] as Array[String], 1, {String(Rules.S_SPRINGERS): 0.0})
	gone.open("a", 0)
	gone.press["a"] = Rules.thing_of(gone.bed(0))
	gone.use["a"] = true
	gone.tick(10)
	t.check(gone.bed(0)["k"]["hold"] != null, "a hand on the band again")
	gone.s = gone.s.copy()
	gone.s.players = gone.s.players.filter(func(p: Run.RunPlayer) -> bool: return p.id != "a")
	gone.s = gone.rules.step(gone.s, ins, DT).state
	t.eq(gone.bed(0)["k"]["hold"], null, "no longer in the run, it is free at once")
