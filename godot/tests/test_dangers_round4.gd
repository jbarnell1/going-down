# DG0R4, round four of the dangers' base: what the screens say about a free save, the last player actually playing,
# a kind drawing its own pinned player, the stand-in walking by each place's rules, the Ward in a view's ctx, a danger's
# noise on the Ward with its player, the hold's camera lurch, and the Minder's lure. With no kind asking, nothing moves.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Bot = preload("res://sim/bot.gd")
const HostRules = preload("res://net/host_rules.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Seek = preload("res://sim/seek.gd")
const Ward = preload("res://sim/ward/state.gd")
const Settings = preload("res://sim/settings.gd")
const DownView = preload("res://client/down_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const CrewBot = preload("res://net/local_crew_bot.gd")
const TB = preload("res://tests/test_dangers_base.gd")
const PDV = preload("res://tests/prop_down_view.gd")
const PS = preload("res://tests/prop_seek.gd")
const Probe = preload("res://tests/danger_probe_kind.gd")

const DT := 0.05
const NAMES := {"a": "Ann", "b": "Bob"}

# ---------------------------------------------------------------------------------------------
# 1. A free save on a floor with counted heals.

## The words after down_view and the base's rewrite: [prompt, fill, line].
static func _words(s: Dictionary, my: String, pressure: Variant, pins: Array, holding := false) -> Array:
	var dv := DownView.new()
	dv.update(s, my, NAMES, holding, "", pressure)
	DangersView.down_words(dv, {"pins": pins}, my, s, holding)
	return [dv.prompt, dv.fill, dv.line]

func test_a_free_save_reads_as_free(t: T) -> void:
	var none := {"heals": 0, "free": []}
	var two := {"heals": 2, "free": []}
	var helper := PDV.snap("ok", [PDV.row("b", 100.0)], [PDV.fig("b", "down", 1.0, 0.5)], 102.0)
	t.eq(_words(helper, "a", none, [])[0], DownView.NO_HEALS, "an ordinary down with no heals left: still NO HEALS (unchanged)")
	for style: String in ["hang", "ledge"]:
		var act := "HOLD F TO CUT THEM DOWN" if style == "hang" else "HOLD F TO PULL THEM UP"
		var pins := [["b", style, 1.0, 1.0, 0.5, 3]]
		var w := _words(helper, "a", none, pins)
		t.eq(w[0], act, "%s, no heals left: the helper reads the plain action" % style)
		t.eq(w[1], 0.0, "%s: with its bar" % style)
		t.eq(_words(helper, "a", two, pins)[0], act, "%s, two heals left: no heal count (the save costs none)" % style)
		t.eq(_words(helper, "a", null, pins)[0], act, "%s, heals not counted: the action" % style)
		var held := PDV.snap("ok", [PDV.row("b", 100.0, "a", 101.0)], [PDV.fig("b", "down", 1.0, 0.5)], 102.5)
		t.check(absf(float(_words(held, "a", none, pins, true)[1]) - 0.5) < 1e-6, "%s: held, the bar is the host's hold" % style)
		var other := PDV.snap("ok", [PDV.row("b", 100.0, "c", 101.0)], [PDV.fig("b", "down", 1.0, 0.5)], 102.5)
		t.eq(_words(other, "a", none, pins)[0], "C IS HELPING", "%s: another already holds: unchanged" % style)
		# The pinned player's own lines.
		var me := PDV.snap("down", [PDV.row("a", 100.0)], [PDV.fig("b", "ok", 5.0, 0.0)], 102.0)
		var mine := [["a", style, 0.0, 1.0, 0.0, 3]]
		# POL1: the hung player reads what the crewmate does: stand under them and hold F (was "A CREWMATE CAN CUT YOU DOWN").
		var line := "A CREWMATE UNDER YOU CAN HOLD F TO CUT YOU DOWN" if style == "hang" else "A CREWMATE CAN PULL YOU UP"
		t.eq(_words(me, "a", none, mine)[2], line, "%s, no heals left: the pinned player is told a crewmate can still save them" % style)
		t.eq(_words(me, "a", two, mine)[2], line, "%s, heals left: the same" % style)
		var saving := PDV.snap("down", [PDV.row("a", 100.0, "b", 101.0)], [PDV.fig("b", "ok", 1.0, 0.0)], 102.0)
		t.eq(_words(saving, "a", none, mine)[2], "BOB IS CUTTING YOU DOWN" if style == "hang" else "BOB IS PULLING YOU UP", "%s: being saved" % style)
	var me_plain := PDV.snap("down", [PDV.row("a", 100.0)], [PDV.fig("b", "ok", 5.0, 0.0)], 102.0)
	t.eq(_words(me_plain, "a", none, [])[2], DownView.NO_HEALS, "an ordinary down, no heals left: unchanged")
	t.check(FileAccess.get_file_as_string("res://client/main.gd").contains("DangersView.down_words(down_view, dangers_view.block, link.my_id(), s, holding)"), "the screen uses it")

# ---------------------------------------------------------------------------------------------
# 1b. The last player actually playing.

## Runs one tick of `s` with the probe kind (as grabber) holding a record, only the ids in `sending` sending input.
static func _probe_tick(rules: HostRules, s0: Run.RunState, sending: Array) -> Array:
	var keep: Variant = Dangers._instances.get(&"grabber")
	Dangers._instances[&"grabber"] = Probe.new()
	var s := s0.copy()
	var d := (s.dangers as DangerFx.DangerFloor).copy()
	var recs := d.records.duplicate()
	var at := s.players[0].body
	recs.append({"id": 50, "kind": &"grabber", "x": at.x, "y": at.y, "z": at.z, "level": at.level, "yaw": 0.0, "state": &"idle",
		"since": s.t, "n": [], "k": {}})
	d.records = recs
	s.dangers = d
	var ins: Array[Run.PlayerInput] = []
	for i in TB._still(s):
		if sending.has(i.id):
			ins.append(i)
	var r := rules.step(s, ins, DT)
	if keep == null:
		Dangers._instances.erase(&"grabber")
	else:
		Dangers._instances[&"grabber"] = keep
	return [r.state, r.events]

func test_a_player_who_dropped_off_is_not_up(t: T) -> void:
	var gs := TB._game("dg0r4-up", 1, ["a", "b"] as Array[String])
	var rules: HostRules = gs[0]
	var s: Run.RunState = gs[1]
	var both := _probe_tick(rules, s, ["a", "b"])
	t.eq(TB._player(both[0], "a").status, &"down", "both playing: the active kind may take a")
	var alone := _probe_tick(rules, s, ["a"])
	t.eq(TB._player(alone[0], "a").status, &"ok", "b sends nothing: a is the last one actually playing and is not taken")
	t.check((alone[1] as Array).any(func(e: Dictionary) -> bool: return e["type"] == "dangerStumble" and e["playerId"] == "a"), "it fails safe (a stumble)")
	# A test's own Ctx (no inputs known) counts everyone, as before.
	var c := Dangers.Ctx.new()
	c.s = s
	c.d = s.dangers
	c.players = s.players.duplicate()
	t.eq(Dangers.up_count(c, "a"), 1, "no input list: b counts")
	c.inputs = {"a": true}
	t.eq(Dangers.up_count(c, "a"), 0, "b sent nothing: not up")

# ---------------------------------------------------------------------------------------------
# 2. A kind drawing its own pinned player.

class FakeView:
	extends Node3D
	var mine := false
	var tilt := Vector2.ZERO
	func event(_e: Dictionary, _ht: float) -> void:
		pass
	func draws_pinned(_pin: Array) -> bool:
		return mine
	func lurch(_e: Dictionary) -> Vector2:
		return tilt

func test_a_view_may_draw_its_pinned_player(t: T) -> void:
	var dv := DangersView.new()
	var v := FakeView.new()
	v.mine = true
	dv._views[3] = v
	dv.block = {"pins": [["b", "ledge", 1.0, 0.0, 1.0, 3], ["c", "hang", 2.0, 1.0, 2.0, 4]]}
	t.eq(dv.self_drawn(), {"b": true}, "the view of record 3 draws b; record 4 has no view that asks: c is the game's")
	v.mine = false
	t.eq(dv.self_drawn(), {}, "a view that does not ask: nobody")
	t.check(not KindView.new().draws_pinned(["b", "ledge"]), "by default a kind does not")
	dv.free()
	v.free()
	# The game's figure, hidden while it is listed and drawn again after.
	var root := (Engine.get_main_loop() as SceneTree).root
	var ov := OthersView.new()
	root.add_child(ov)
	var row := {"id": "b", "index": 1, "face": "", "x": 3.0, "y": 0.0, "z": 0.0, "gait": "walk", "crewPose": "", "yaw": 0.0, "raised": false, "status": "down"}
	ov.update(0.05, [row], Vector3(0, 1.6, 10))
	t.check(bool(ov.describe("b")["drawn"]), "a downed crewmate is drawn lying")
	ov.drawn_elsewhere = {"b": true}
	ov.update(0.05, [row], Vector3(0, 1.6, 10))
	t.check(not bool(ov.describe("b")["drawn"]), "while a kind draws them: not drawn here")
	ov.drawn_elsewhere = {}
	ov.update(0.05, [row], Vector3(0, 1.6, 10))
	t.check(bool(ov.describe("b")["drawn"]), "the pin over: drawn again")
	ov.free()
	t.check(FileAccess.get_file_as_string("res://client/main.gd").contains("others.drawn_elsewhere = dangers_view.self_drawn() if dangers_view != null else {}"), "the screen hands it over every frame (none without dangers)")

# ---------------------------------------------------------------------------------------------
# 3. The stand-in walks by each place's own rules.

func test_the_stand_in_walks_round_walls(t: T) -> void:
	var arrived := 0
	var tried := 0
	for depth: int in [1, 3, 5]:
		var s: Run.RunState = TB._game("dg0r4-standin-%d" % depth, depth, ["a", "b"] as Array[String])[1]
		var bot := CrewBot.new("b", 1, null)
		bot._plan = s.plan
		bot._walker = Bot.create_wait_bot(s, "b", 1, &"flee")
		bot._walker.body = Move.body_at_cell(s.plan, s.plan.landing)
		var goal := TB._far_cell(s, 6)
		if goal == null:
			continue
		tried += 1
		bot.stand_at = goal
		bot.stand_walk = true
		var steps := 0
		while steps < roundi(40.0 / DT):
			bot._stand_walk(s, DT)
			s.t += DT
			steps += 1
			if Vector2(bot._walker.body.x - goal.x, bot._walker.body.z - goal.z).length() < 0.05:
				break
		var d := Vector2(bot._walker.body.x - goal.x, bot._walker.body.z - goal.z).length()
		t.note("floor %d (%s): %.2f m short after %.1f s" % [depth, s.plan.place, d, steps * DT])
		if d < 0.05:
			arrived += 1
	t.check(tried >= 2, "floors to try: %d" % tried)
	t.eq(arrived, tried, "a stand-in told to walk to a far spot gets there on every floor, round the walls")

func test_the_stand_in_walks_the_ward_by_its_walk_model(t: T) -> void:
	var w := Ward.new(8143)
	var h := w.houses[0]
	var a: Vector3 = h.areas[&"entry"]
	var from := h.to_world(Vector3(a.x, 0.0, a.z))
	from.y = w.footing.height_at(Vector2(from.x, from.z), false)
	var s: Run.RunState = TB._game("dg0r4-ward", 1, ["a", "b"] as Array[String])[1]
	var bot := CrewBot.new("b", 1, null)
	bot._plan = s.plan
	bot._walker = Bot.create_wait_bot(s, "b", 1, &"flee")
	bot._walker.body = Move.Body.make(from.x, from.z, 0, from.y)
	bot.stand_at = Move.Body.make(from.x + 3.0, from.z, 0, from.y)
	bot.stand_walk = true
	bot.stand_ward = w
	var want := w.walk(from, Vector2(3.0, 0.0).limit_length(3.0 * DT))
	bot._stand_walk(s, DT)
	var got := Vector3(bot._walker.body.x, bot._walker.body.y, bot._walker.body.z)
	t.check(got.distance_to(want) < 1e-6, "on the Ward a step is the Ward's own walk (%s, want %s)" % [str(got), str(want)])
	var local := FileAccess.get_file_as_string("res://net/local_room.gd")
	t.check(local.contains("bot.stand_ward = host._ward_review if bot.stand_at != null and host._ward_review != null and host.ward_native() else null"), "the room hands the stand-in the Ward only while a stand-in is asked for")

# ---------------------------------------------------------------------------------------------
# 4. The Ward's model in a view's ctx.

func test_a_view_on_the_ward_gets_the_ward(t: T) -> void:
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(main.contains("var host: Node3D = (_ward_floor if ward_ok else null) if on_ward else level"), "on the Ward the views go under the Ward's world, once it exists")
	t.check(main.contains("\"ward\": _ward_floor.model if on_ward else null,\n\t\t\t\"ward_node\": _ward_floor if on_ward else null})"), "ctx.ward is the Ward's model and ctx.ward_node its node")

# ---------------------------------------------------------------------------------------------
# 5. A danger's noise on the Ward (verify only: what the Rigger hears is not changed this round).

const OwnNoise = preload("res://client/own_noise.gd")

func test_a_danger_noise_on_the_ward_is_heard_as_any_loud_noise(t: T) -> void:
	# The host's path (net/host.gd): each row of heard_on_ward goes to Ward.hear_loud(at, now, loud), which is the Ward's
	# own hearing of any loud noise at a point (a flare's burst, the call, a cut: hear_at) within its reach of him.
	t.check(FileAccess.get_file_as_string("res://net/host.gd").contains("for cue in _ward_review.hear_loud(h[0], next_time, float(h[1])):"), "the host hands each danger noise to the Ward's own hearing")
	var s: Run.RunState = TB._game("dg0r4-wardnoise", 1, ["a", "b"] as Array[String])[1]
	var cases := 0
	for roam: bool in [false, true]:
		for house in (1 if roam else 3):
			var a := Ward.new(8143)
			var b := Ward.new(8143)
			for w: Ward in [a, b]:
				w.crew_size = 4
				if roam:
					w.enable_roam()
				w.leave(0.0)
			var h := a.houses[house]
			var room: Vector3 = h.areas[h.areas.keys()[0]]
			var at := h.to_world(Vector3(room.x, 0.0, room.z))
			var d := (s.dangers as DangerFx.DangerFloor).copy()
			d.heard = [[at.x, at.y, at.z, 0, 500.0, "a"]]
			var ss := s.copy()
			ss.dangers = d
			var row: Array = Dangers.heard_on_ward(ss)[0]
			var got := a.hear_loud(row[0], 1.0, float(row[1]))
			var want := b.hear_at(at, 1.0)
			t.eq(var_to_str(got), var_to_str(want), "roam %s, house %d: a danger noise there is heard exactly as a flare's burst there" % [str(roam), house])
			t.check(not got.is_empty(), "roam %s, house %d: and it is heard (%d cues)" % [str(roam), house, got.size()])
			t.eq(var_to_str(a.encounter), var_to_str(b.encounter), "roam %s, house %d: he does the same" % [str(roam), house])
			cases += 1
	t.eq(cases, 4, "four spots")
	# Out of its reach of where he is: nothing, as the call and a cut.
	var far := Ward.new(8143)
	far.leave(0.0)
	t.eq(far.hear_loud(Vector3(-900.0, 0.0, -900.0), 1.0, 1.0).size(), 0, "out of its reach: not heard")
	# The edge: he listens only while the lift is away (or boarding). Before it leaves nobody hears a danger noise, nor
	# a flare's burst; and the maker's meter shows what was made, not who listened (client/own_noise.gd: its steps too
	# show while he is not listening), so the meter and the Rigger agree with every other noise.
	var early := Ward.new(8143)
	var e_room: Vector3 = early.houses[0].areas[early.houses[0].areas.keys()[0]]
	var e_at := early.houses[0].to_world(Vector3(e_room.x, 0.0, e_room.z))
	t.eq(String(early.phase), "unloading", "a Ward before its lift leaves")
	t.eq(early.hear_loud(e_at, 1.0, 500.0).size(), 0, "a danger noise then: unheard")
	t.eq(early.hear_at(e_at, 1.0).size(), 0, "as a flare's burst then")
	t.check(OwnNoise.step_level("walk", 0, true, &"ward") > 0, "and the meter shows a walk on the Ward whatever he is doing (no phase in it)")

# ---------------------------------------------------------------------------------------------
# 6. The hold's camera lurch.

func test_a_hold_may_lurch_the_victims_camera(t: T) -> void:
	t.eq(DangersView.lurch_weight(0.0), 0.0, "nothing at the start")
	t.eq(DangersView.lurch_weight(DangersView.LURCH_IN), 1.0, "in quickly")
	t.check(DangersView.lurch_weight(0.6) > 0.0 and DangersView.lurch_weight(0.6) < 1.0, "eased back")
	t.eq(DangersView.lurch_weight(1.0), 0.0, "level again at its end")
	var dv := DangersView.new()
	var v := FakeView.new()
	v.tilt = Vector2(4.0, 20.0)
	dv._views[3] = v
	dv.me = "a"
	dv.ht = 10.0
	dv.block = {"fx": [["a", "hold", 11.0]]}
	dv.on_events([{"type": "dangerHold", "t": 10.0, "id": 3, "playerId": "a", "until": 11.0}])
	dv.ht = 10.2
	var l := dv.lurch_now()
	t.check(absf(l.x - deg_to_rad(4.0)) < 1e-6, "the roll the kind asked, at its peak: %f" % l.x)
	t.check(absf(l.y - deg_to_rad(DangersView.LURCH_MAX)) < 1e-6, "the dip at most LURCH_MAX: %f" % l.y)
	t.check(absf(dv.shake() - l.x) < 1e-6, "the roll goes into the camera's roll")
	dv.soft = true
	t.check(absf(dv.lurch_now().x - deg_to_rad(2.0)) < 1e-6, "CAUGHT SCENES SOFT halves it")
	dv.soft = false
	dv.ht = 11.0
	t.eq(dv.lurch_now(), Vector2.ZERO, "over with the hold")
	dv.ht = 10.0
	dv.on_events([{"type": "dangerHold", "t": 10.0, "id": 3, "playerId": "b", "until": 11.0}])
	dv.ht = 10.2
	t.eq(dv.lurch_now(), Vector2.ZERO, "another player's hold: not this camera")
	v.tilt = Vector2.ZERO
	dv.ht = 10.0
	dv.on_events([{"type": "dangerHold", "t": 10.0, "id": 3, "playerId": "a", "until": 11.0}])
	dv.ht = 10.2
	t.eq(dv.lurch_now(), Vector2.ZERO, "a kind that asks none: none")
	t.eq(KindView.new().lurch({}), Vector2.ZERO, "by default a kind asks none")
	dv.free()
	v.free()

# ---------------------------------------------------------------------------------------------
# 7. The Minder's lure.

## A Playroom seek in its search: a count called, stepped past its time to hide. [state, floor].
static func _searching(i: int) -> Array:
	var f: PS.Fl = PS.floor_of(i)
	var s := Seek.create_seek(f.plan, ["a"] as Array[String], f.data)
	var none: Array[Seek.SeekInput] = []
	s = Seek.step_seek(s, none, DT, PS.flin(true, "a")).state
	while Seek.phase_of(s) != &"seek":
		s = Seek.step_seek(s, none, DT, PS.flin()).state
	for _k in 10:
		s = Seek.step_seek(s, none, DT, PS.flin()).state
	return [s, f]

## A reachable cell on its level about `steps` cells (walking) from the Minder.
static func _far_from(plan: Floor.FloorPlan, b: Move.Body, steps := 7) -> Move.Body:
	var dist := Floor.distances_from(plan, Move.cell_of(plan, b))
	var best := -1
	for k in dist.size():
		if dist[k] > 0 and Floor.pos_from_index(plan, k).level == b.level and (best < 0 or absi(dist[k] - steps) < absi(dist[best] - steps)):
			best = k
	return Move.body_at_cell(plan, Floor.pos_from_index(plan, best))

static func _lured(lure: Move.Body, reach: float, secs: float) -> Seek.FloorInput:
	var fl := PS.flin()
	fl.lures = [[lure.x, lure.z, lure.level, reach, secs]]
	return fl

func test_a_lure_draws_the_minder_in_a_search(t: T) -> void:
	var none: Array[Seek.SeekInput] = []
	var floors := 2 if t.size_key() == "quick" else 6
	for i in floors:
		var st: Array = _searching(i)
		var s0: Seek.SeekState = st[0]
		var plan: Floor.FloorPlan = (st[1] as PS.Fl).plan
		var lure := _far_from(plan, s0.minder.body)
		var s := Seek.step_seek(s0, none, DT, _lured(lure, 200.0, 25.0)).state
		t.check(s.lure != null, "floor %d: heard in the search" % i)
		s = Seek.step_seek(s, none, DT, PS.flin()).state
		t.check(s.minder.goal_kind == &"spot" and s.minder.goal_id == Seek.LURE_GOAL, "floor %d: it walks to the lure as to a player's spot (%s %d)" % [i, s.minder.goal_kind, s.minder.goal_id])
		var start := Vector2(s.minder.body.x - lure.x, s.minder.body.z - lure.z).length()
		var swept := false
		var closest := start
		for _k in roundi(24.0 / DT):
			var r := Seek.step_seek(s, none, DT, PS.flin())
			s = r.state
			closest = minf(closest, Vector2(s.minder.body.x - lure.x, s.minder.body.z - lure.z).length())
			if not PS.has_event(r.events, "sweep").is_empty() and s.minder.goal_id == Seek.LURE_GOAL:
				swept = true
			if s.lure == null:
				break
		t.check(swept and closest < 1.5, "floor %d: it went there (%.1f m -> %.2f m) and swept" % [i, start, closest])
		t.check(s.lure == null, "floor %d: then it gave the lure up" % i)
		# Out of reach: the search is the search without it, tick for tick.
		var a := s0
		var b := s0
		var same := true
		for k in 200:
			a = Seek.step_seek(a, none, DT, PS.flin()).state
			b = Seek.step_seek(b, none, DT, _lured(lure, 0.01, 25.0) if k == 0 else PS.flin()).state
			if a.minder.body.x != b.minder.body.x or a.minder.body.z != b.minder.body.z or a.minder.goal_kind != b.minder.goal_kind:
				same = false
				break
		t.check(same and b.lure == null, "floor %d: a lure out of its reach changes nothing" % i)
		# Its time runs out: back to what it was doing.
		var c := Seek.step_seek(s0, none, DT, _lured(lure, 200.0, 0.5)).state
		for _k in roundi(1.0 / DT):
			c = Seek.step_seek(c, none, DT, PS.flin()).state
		t.check(c.lure == null and not (c.minder.goal_kind == &"spot" and c.minder.goal_id == Seek.LURE_GOAL), "floor %d: given up at its time" % i)

func test_a_lure_is_not_heard_while_it_counts_or_outside_a_count(t: T) -> void:
	var f: PS.Fl = PS.floor_of(0)
	var none: Array[Seek.SeekInput] = []
	var s := Seek.create_seek(f.plan, ["a"] as Array[String], f.data)
	var lure := _far_from(f.plan, s.minder.body)
	s = Seek.step_seek(s, none, DT, _lured(lure, 500.0, 25.0)).state
	t.check(s.lure == null and s.counts == 0, "outside a count: nothing (and no count starts)")
	s = Seek.step_seek(s, none, DT, PS.flin(true, "a")).state
	s = Seek.step_seek(s, none, DT, _lured(lure, 500.0, 25.0)).state
	t.eq(Seek.phase_of(s), &"hide", "the time to hide")
	t.check(s.lure == null, "in the 6 s and the time to hide it does not listen")

func test_the_rules_hand_a_kinds_lure_to_the_minder(t: T) -> void:
	var gs := TB._game("dg0r4-lure", 4, ["a", "b"] as Array[String], 30)
	var rules: HostRules = gs[0]
	var s: Run.RunState = gs[1]
	t.check(s.seek != null, "floor 4 is the Playroom")
	var ss: Seek.SeekState = (s.seek as Seek.SeekState).copy()
	ss.counting = true
	ss.t0 = s.t - ss.hide_len - 0.5
	ss.len = 30.0
	s = s.copy()
	s.seek = ss
	var m := ss.minder.body
	# (Without it first: the test's own executor shares the lures list with `s`, which the run's own step never does.)
	var plain := rules.step(s, TB._still(s), DT).state
	t.check(plain.seek.lure == null, "without it: no lure")
	var asked := TB._ask(s, &"test_tile", &"lure", [Move.Body.make(m.x + 2.0, m.z, m.level, m.y), 30.0, 10.0])
	t.check(bool(asked[0]), "a kind's ask is accepted on the Playroom")
	var next := rules.step(asked[1], TB._still(asked[1]), DT).state
	t.check(next.seek.lure != null, "and reaches the Minder's search on the next tick")
	var clinic: Run.RunState = TB._game("dg0r4-lure-c", 1, ["a"] as Array[String])[1]
	t.check(not bool(TB._ask(clinic, &"test_tile", &"lure", [TB._player(clinic, "a").body, 30.0, 10.0])[0]), "refused where there is no Minder")

## The Playroom, two players standing still through a count's search, the rules with dangers off or with a quiet kind
## on: one line per tick of the Minder and the search.
static func _playroom_lines(kinds: Array, ticks: int) -> PackedStringArray:
	var rules := HostRules.new(true, 4, Places.FULL, false, false, true)
	rules.dangers = Dangers.resolve(kinds)
	var s := rules.prepare(Run.create_run("dg0r4-playroom-off", ["a", "b"] as Array[String], Places.FULL))
	var out_at := TB._far_cell(s, 3)
	var bodies := {"a": out_at, "b": Move.Body.make(out_at.x + 0.4, out_at.z, out_at.level, out_at.y)}
	for _k in 2:
		s = rules.step(s, TB._still(s, bodies), DT).state
	var ss: Seek.SeekState = (s.seek as Seek.SeekState).copy()
	ss.counting = true
	ss.t0 = s.t - ss.hide_len - 0.5
	ss.len = 30.0
	s = s.copy()
	s.seek = ss
	var out := PackedStringArray()
	for _k in ticks:
		s = rules.step(s, TB._still(s, bodies), DT).state
		var q: Seek.SeekState = s.seek
		var m := q.minder
		out.append("%.3f %s %s %d %.4f,%.4f,%d %s %s" % [s.t, m.mode, m.goal_kind, m.goal_id, m.body.x, m.body.z, m.body.level,
			str(q.lure), ",".join(s.players.map(func(p: Run.RunPlayer) -> String: return str(p.status)))])
	return out

func test_with_no_lure_the_playroom_is_as_before(t: T) -> void:
	var ticks := 200 if t.size_key() == "quick" else 600
	var off := _playroom_lines([], ticks)
	var on := _playroom_lines(["test_tile"], ticks)
	t.check(off.size() == ticks and (off[0] as String).contains("search"), "the Minder is searching")
	var first := -1
	for k in off.size():
		if off[k] != on[k]:
			first = k
			break
	t.check(first < 0, "the Playroom with dangers off and with a quiet kind on: the same, tick for tick (first difference at %d)" % first)

func test_a_lure_off_the_grid_is_given_up(t: T) -> void:
	var st: Array = _searching(0)
	var s0: Seek.SeekState = st[0]
	var none: Array[Seek.SeekInput] = []
	var plan: Floor.FloorPlan = (st[1] as PS.Fl).plan
	var lv := s0.minder.body.level
	var dist := Floor.distances_from(plan, Move.cell_of(plan, s0.minder.body))
	# Spots past the grid's edge, among them one past the east edge whose cell index, unchecked, would read a reachable
	# cell at the start of the next row.
	var spots: Array[Move.Body] = [Move.Body.make(-50.0, -50.0, lv, 0.0)]
	for y in plan.height - 1:
		for k in plan.width:
			if dist[Floor.pos_index(plan, Floor.Pos.make(lv, k, y + 1))] >= 0:
				spots.append(Move.Body.make((plan.width + k + 0.5) * plan.cell_size, (y + 0.5) * plan.cell_size, lv, 0.0))
				break
		if spots.size() > 1:
			break
	t.check(spots.size() == 2, "a wrapping spot was found")
	for at in spots:
		# Heard, it looks again at once: with no way there it gives the lure up the same tick and searches on.
		var s := Seek.step_seek(s0, none, DT, _lured(at, 5000.0, 25.0)).state
		t.check(s.lure == null and s.minder.goal_id != Seek.LURE_GOAL, "(%.1f, %.1f) is off the floor: given up, no crash" % [at.x, at.z])
		t.check(s.minder.goal_kind != &"", "and it walks to something else")
