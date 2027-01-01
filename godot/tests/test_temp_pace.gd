# TL3. The Temp's uneven walk (sim/temp_pace.gd): as fast on average as ever, never faster than his caps, each stretch its
# own draw, and nobody can tap along to his clicks as before. No catch in a stop, none after one before he has clicked.
extends RefCounted

const T = preload("res://tests/t.gd")
const B = preload("res://tests/test_resident_bursts.gd")
const L = preload("res://tests/prop_lonely.gd")
const TempPace = preload("res://sim/temp_pace.gd")
const Lonely = preload("res://sim/lonely.gd")
const Entity = preload("res://sim/entity.gd")
const Floor = preload("res://sim/floor.gd")
const Follow = preload("res://sim/follow.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Settings = preload("res://sim/settings.gd")
const DT := 0.05

## [name, his pace, alone, the fastest he may go]: with the host's setting as it comes, 20 in 100.
const WALKS := [["the chase, alone", 2.6, true, 2.98], ["the chase, a crew", 3.9, false, 4.68], ["the stroll", 2.0, true, 2.4]]

## He walks straight on for `secs`, with nobody near. {mean, top, clicks (host times), stood (s), calm (s, the longest without a
## stop), kinds, paces, lengths (one each stretch)}
static func walk(key: String, base: float, alone: bool, secs: float, gain := 0.2, near := INF) -> Dictionary:
	var o := Entity.OrderlyState.new()
	var steps := TempPace.Steps.make(key, gain)
	var out := {"mean": 0.0, "top": 0.0, "clicks": [] as Array[float], "stood": 0.0, "calm": 0.0, "kinds": [] as Array[int],
		"paces": [] as Array[float], "lengths": [] as Array[float]}
	var way := 0.0
	var since := 0.0
	var calm := 0.0
	for i in roundi(secs / DT):
		var n := o.pace_n
		var v := TempPace.advance(o, steps, base, alone, near, DT)
		if o.pace_n == n + 1:
			out.kinds.append(o.pace_kind)
			out.paces.append(o.pace_at)
			out.lengths.append(o.pace_left)
		o.pace_run += v * DT
		way += v * DT
		out.top = maxf(out.top, v)
		out.stood += DT if v < 1e-6 else 0.0
		calm = 0.0 if o.pace_kind == TempPace.STOP else calm + DT
		out.calm = maxf(out.calm, calm)
		since += v * DT
		if since >= Entity.TEMP_CLICK_STEP - 1e-9:
			since -= Entity.TEMP_CLICK_STEP
			out.clicks.append((i + 1) * DT)
	out.mean = way / secs
	return out

func test_as_fast_on_average_and_never_past_his_cap(t: T) -> void:
	for w: Array in WALKS:
		for near: float in [INF, 2.0]:
			var mean := 0.0
			var top := 0.0
			var stood := 0.0
			var calm := 0.0
			for f in 60:
				var r := walk("floor-%d/3-1" % f, w[1], w[2], 300.0, 0.2, near)
				mean += r.mean / 60.0
				top = maxf(top, r.top)
				stood += r.stood / 60.0 / 300.0
				calm = maxf(calm, r.calm)
			t.check(absf(mean / float(w[1]) - 1.0) < 0.01, "%s: %.3f m/s on average, his pace is %.1f" % [w[0], mean, w[1]])
			t.check(top <= float(w[3]) + 1e-6 and top > float(w[3]) - 0.02, "%s: never faster than %.2f (%.3f)" % [w[0], w[3], top])
			if near == INF:
				t.check(stood > 0.01 and stood < 0.05, "%s: he stands %.1f in 100 of the time" % [w[0], stood * 100.0])
				t.check(calm > 25.0, "%s: long walks without a stop too (%.0f s)" % [w[0], calm])
			else:
				t.check(stood == 0.0, "%s: no stop right beside somebody" % w[0])
	# Whatever the host sets: the same average, and never past the caps, nor slower for them than the host wants him.
	for c: Array in [[2.6, true, 0.05], [2.6, true, 0.25], [2.9, true, 0.2], [3.9, false, 0.1], [4.8, false, 0.25], [2.4, false, 0.25], [4.0, true, 0.2]]:
		var mean := 0.0
		var top := 0.0
		for f in 40:
			var r := walk("floor-%d/3-1" % f, c[0], c[1], 300.0, c[2])
			mean += r.mean / 40.0
			top = maxf(top, r.top)
		t.check(absf(mean / float(c[0]) - 1.0) < 0.012 and top <= maxf(float(c[0]), 2.98 if c[1] else 4.95) + 1e-6, "set to %s: %.3f on average, %.3f at most" % [c, mean, top])

## Every stretch is drawn alone: what it is, how fast and how long say nothing about the next, and nothing about each other.
func test_each_stretch_its_own_draw(t: T) -> void:
	var paces: Array[float] = []
	var lengths: Array[float] = []
	var after := Vector2i.ZERO
	var stops := Vector2i.ZERO
	for f in 60:
		var r := walk("floor-%d/3-1" % f, 2.6, true, 300.0)
		var quick_p: Array[float] = []
		var quick_l: Array[float] = []
		for i: int in r.kinds.size():
			if r.kinds[i] == TempPace.QUICK:
				quick_p.append(r.paces[i])
				quick_l.append(r.lengths[i])
			var slow: int = 0 if r.kinds[i] == TempPace.QUICK else 1
			stops += Vector2i(slow, 1)
			if i > 0 and r.kinds[i - 1] != TempPace.QUICK:
				after += Vector2i(slow, 1)
		paces.append_array(quick_p.slice(0, 25))
		lengths.append_array(quick_l.slice(0, 25))
	t.check(paces.size() == 1500 and B.told(paces, 25) < 0.1 and B.told(lengths, 25) < 0.1, "one says nothing about the next (%.2f %.2f)" % [B.told(paces, 25), B.told(lengths, 25)])
	t.check(B.tied(paces, lengths) < 0.08, "nor the pace about the length (%.2f)" % B.tied(paces, lengths))
	var often := float(stops.x) / stops.y
	t.check(absf(float(after.x) / after.y - often) < 0.03, "after a slow one the next is slow as often as ever: %.2f, %.2f" % [float(after.x) / after.y, often])
	t.check(walk("floor-1/3-1", 2.6, true, 60.0) == walk("floor-1/3-1", 2.6, true, 60.0), "one floor, one walk")
	t.check(walk("floor-1/3-1", 2.6, true, 60.0) != walk("floor-1/4-1", 2.6, true, 60.0), "another floor, another")

## Somebody who waits for the next click as long as the last four took on average, and is right within 0.05 s.
static func tapped(clicks: Array[float]) -> Vector2i:
	var hit := Vector2i.ZERO
	for i in range(5, clicks.size()):
		hit += Vector2i(1 if absf(clicks[i] - clicks[i - 1] - (clicks[i - 1] - clicks[i - 5]) / 4.0) <= DT + 1e-6 else 0, 1)
	return hit

func test_nobody_taps_along_as_before(t: T) -> void:
	var most := [0.60, 0.62, 0.42]
	for k in WALKS.size():
		var w: Array = WALKS[k]
		var uneven := Vector2i.ZERO
		var even := Vector2i.ZERO
		for f in 40:
			uneven += tapped(walk("floor-%d/3-1" % f, w[1], w[2], 200.0).clicks)
			even += tapped(walk("floor-%d/3-1" % f, w[1], w[2], 200.0, 0.0).clicks)
		t.check(float(even.x) / even.y > 0.99, "%s, even steps: every click is guessed (%.2f)" % [w[0], float(even.x) / even.y])
		t.check(float(uneven.x) / uneven.y < float(most[k]), "%s: %.2f of the clicks are guessed, at most %.2f" % [w[0], float(uneven.x) / uneven.y, most[k]])

## Alone with him on a real floor: "b0" stands `gap` metres before him, in a cell he looks straight into.
static func before_him(gap: float, lurch: float) -> Run.RunState:
	var ids: Array[String] = ["b0"]
	var s := Run.with_resident_bursts(L.floor_run("pace", ids, false, false))
	s.tuning = Settings.make({&"temp.lurch": lurch})
	for c in L.walkable_cells(s.plan):
		var n := Floor.Pos.make(c.level, c.x + 1, c.y)
		var n2 := Floor.Pos.make(c.level, c.x + 2, c.y)
		var at := Move.body_at_cell(s.plan, c)
		if Floor.is_walkable(s.plan, c.level, n.x, n.y) and Floor.is_walkable(s.plan, c.level, n2.x, n2.y) \
				and Move.cell_of(s.plan, Move.Body.make(at.x + 3.0, at.z, at.level, at.y)).x > c.x and L.face_line(s.plan, at, Move.body_at_cell(s.plan, n2)) \
				and not Run.in_car(s.car, at) and not Run.in_car(s.car, Move.body_at_cell(s.plan, n2)):
			var me := Move.Body.make(at.x + gap, at.z, at.level, at.y)
			return L.temp_at(L.stand(s, {"b0": me}), at, Entity.yaw_toward(1.0, 0.0))
	return null

func test_no_catch_in_a_stop_nor_out_of_one(t: T) -> void:
	for lurch: float in [20.0, 0.0]:
		var s := before_him(0.8, lurch)
		if not t.check(s != null, "a lane"):
			return
		s.orderly.lonely_phase = &"chase"
		s.orderly.lonely_target = "b0"
		s.orderly.pace_kind = TempPace.STOP
		s.orderly.pace_left = 0.8
		s.orderly.pace_still = true
		var me := {"b0": s.players[0].body}
		var clicked := -1.0
		var reached := -1.0
		var moved := 0.0
		for i in 200:
			var was := s.orderly.body
			var r := Run.step_run(s, L.inputs(s, me, false), DT)
			s = r.state
			if i < 15:
				moved += L.flat(was, s.orderly.body)
			if clicked < 0.0 and not L.of_type(r.events, "click").is_empty():
				clicked = (i + 1) * DT
			if reached < 0.0 and not L.of_type(r.events, "windUp").is_empty():
				reached = (i + 1) * DT
				break
		if lurch == 0.0:
			t.check(reached > 0.0 and reached < 0.11, "with the setting at nothing he reaches at once (%.2f s)" % reached)
		else:
			t.check(moved < 1e-6, "in the stop he stands (%.3f m)" % moved)
			t.check(clicked > 0.8 and reached > clicked, "first the click (%.2f s), then he reaches (%.2f s)" % [clicked, reached])
			t.check(reached > 0.0 and reached < 7.0, "and he does reach")

## Setting off right beside somebody, he keeps to his usual pace until the first click is due.
func test_no_burst_from_rest_beside_somebody(t: T) -> void:
	var fast := 0
	for f in 200:
		var o := Entity.OrderlyState.new()
		var steps := TempPace.Steps.make("floor-%d/3-1" % f, 0.2)
		var top := 0.0
		while o.pace_run < Entity.TEMP_CLICK_STEP:
			var v := TempPace.advance(o, steps, 3.9, false, 2.5, DT)
			top = maxf(top, v)
			o.pace_run += v * DT
		t.check(top <= 3.9 + 1e-6, "floor %d: %.2f m/s from a stand" % [f, top])
		fast += 1 if TempPace.advance(o, steps, 3.9, false, 2.5, DT) > 4.0 else 0
	t.check(fast > 50, "after that he may (%d of 200)" % fast)

## A whole run with bots: with the switch off, and with it on and the setting at nothing, he does to the bit the same; with both on
## he does not, and every playing of it is the same again.
func test_off_he_is_as_he_was(t: T) -> void:
	var rows := {}
	for how: String in ["off", "nothing", "on", "again"]:
		var ids: Array[String] = ["b0", "b1"]
		var s := L.floor_run("pace-off", ids, true, true)
		if how != "off":
			s = Run.with_resident_bursts(s)
		s.tuning = Settings.make({&"temp.lurch": 0.0} if how == "nothing" else {})
		var plan := s.plan
		var bots: Array = []
		for id in ids:
			bots.append(L.Bot.create_bot(plan, id, "pace:" + id, 0.3))
		s = L.temp_at(L.stand(s, {"b0": bots[0].body, "b1": bots[1].body}), s.orderly.body, 0.0)
		var line := ""
		var walked := 0.0
		var top := {&"approach": 0.0, &"chase": 0.0}
		for i in (1600 if t.quick else 4000):
			var at := {}
			for b: L.Bot.Bot in bots:
				L.Bot.step_bot(plan, b, DT, s.orderly.body)
				at[b.id] = b.body
			var r := Run.step_run(s, L.inputs(s, at, true), DT)
			walked += L.flat(s.orderly.body, r.state.orderly.body)
			s = r.state
			var o := s.orderly
			if top.has(o.lonely_phase):
				top[o.lonely_phase] = maxf(top[o.lonely_phase], o.speed)
			line += "%s %s %s %s %s %s|" % [var_to_str(o.body.x), var_to_str(o.body.z), var_to_str(o.yaw), o.mode, o.lonely_phase, r.events.size()]
		rows[how] = line.sha256_text()
		t.check(walked > 20.0, "%s: he walked %.0f m" % [how, walked])
		t.check((s.orderly.pace_n > 0) == (how in ["on", "again"]), "%s: %d stretches drawn" % [how, s.orderly.pace_n])
		var want: Array = [2.0, 3.9] if how in ["off", "nothing"] else [2.4, 4.68]
		t.check(absf(top[&"approach"] - float(want[0])) < 0.05 and absf(top[&"chase"] - float(want[1])) < 0.1, "%s: at most %.2f m/s in the stroll, %.2f in the chase" % [how, top[&"approach"], top[&"chase"]])
	t.eq(rows["off"], rows["nothing"], "the setting at nothing is the switch off")
	t.check(rows["on"] != rows["off"], "with it he walks otherwise")
	t.eq(rows["on"], rows["again"], "and the same each time")

## The host changes the setting in the middle of a stretch: it is neither drawn anew nor made longer; at nothing he is even at once.
func test_a_change_draws_nothing_anew(t: T) -> void:
	var o := Entity.OrderlyState.new()
	for i in 400:
		var was := o.copy()
		var gain: float = [0.1, 0.25, 0.2][i % 3]
		TempPace.advance(o, TempPace.Steps.make("floor-7/3-1", gain), 3.9, false, INF, 0.01)
		if was.pace_left > 0.011:
			t.check(o.pace_n == was.pace_n and o.pace_kind == was.pace_kind and o.pace_at == was.pace_at and absf(was.pace_left - o.pace_left - 0.01) < 1e-9, "tick %d: the same stretch" % i)
	t.check(o.pace_n > 4, "several stretches (%d)" % o.pace_n)
	var n := o.pace_n
	t.eq(TempPace.advance(o, TempPace.Steps.make("floor-7/3-1", 0.0), 3.9, false, INF, DT), 3.9, "at nothing: his pace")
	t.eq(o.pace_n, n, "and nothing drawn")
