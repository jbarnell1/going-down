# WR4: on the Hanging Ward only what a body walked itself is a step. A player caught outside a hide is carried off, hung up and
# cut down (or tears free) somewhere else; whoever stands in the lift's doorway as its doors shut is put outside. Nobody walked
# there, so the Rigger hears no step of theirs and the measure of their speed (sim/ward/state.gd _speeds) has nothing of it.
# The cut itself is as loud as ever, and the first real step after it is heard in the very tick it is made.
# Through the real host and the game's own player path (as tests/prop_ward_walk_net.gd), on Wards of many seeds.
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const FallNet = preload("res://tests/prop_fall_net.gd")
const Hides = preload("res://tests/prop_ward_hides.gd")
const Ward = preload("res://sim/ward/state.gd")
const Host = preload("res://net/host.gd")
const Run = preload("res://sim/run.gd")
const Settings = preload("res://sim/settings.gd")
const Move = preload("res://sim/move.gd")
const Transport = preload("res://net/transport.gd")

const DT := 1.0 / 60.0
const TICK := 0.05
## He hears nobody while a test puts people where it needs them.
const DEAF := {&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0, &"rigger.cut_heard": 0.0}

static func _rig(run_seed: String, ids: Array[String], more := {}) -> WalkNet.Rig:
	var rig := WalkNet.Rig.new(run_seed, Transport.LinkConfig.make(0.03), false, ids)
	_tune(rig, DEAF.merged(more, true))
	WalkNet._settle(rig, 1.0)
	return rig

static func _tune(rig: WalkNet.Rig, values: Dictionary) -> void:
	rig.host.set_tuning(values, rig.host.tune_rev + 1)

static func _put(rig: WalkNet.Rig, id: String, feet: Vector3) -> void:
	rig.host.place_player(id, Move.Body.make(feet.x, feet.z, 0, feet.y))

## Frames until the host has made its next tick: that tick as it was for player `id`: {"t", "step" (counted as a step),
## "heard" (within his reach of where he then was), "speed", "feet", "kinds" (the Ward's events in it)}.
static func _tick(rig: WalkNet.Rig, id: String) -> Dictionary:
	var w := rig.ward()
	var lair := w.lair
	var before := rig.host.tick
	var logged := rig.host.event_log.size()
	w._speeds.erase(id)
	for i in 12:
		WalkNet._settle(rig, DT)
		if rig.host.tick != before:
			break
	var now: float = rig.host.state.t
	var feet := rig.host_body(id)
	var step := absf(float(w._step_at.get(id, -INF)) - now - Ward.STEP_EVERY) < 1e-6
	var kinds: Array[String] = []
	for le: Variant in rig.host.event_log.slice(logged):
		kinds.append(str(le.e["type"]))
	return {"t": now, "step": step, "heard": step and w._flat(feet, lair) <= w._f(&"rigger.steps_reach", Ward.STEPS_REACH),
		"speed": float(w._speeds.get(id, 0.0)), "feet": feet, "kinds": kinds}

## Bob stands on the ground floor of house `house`, the hand takes him, he is hung up. Where he was taken; INF when he was not.
static func _catch_bob(rig: WalkNet.Rig, house: int) -> Vector3:
	var w := rig.ward()
	var h := w.houses[house]
	# (Not where a cocoon hangs, as nobody else is caught just there; the farthest room from one first.)
	var spots: Array[Vector3] = []
	for area: StringName in h.areas:
		var probe: Vector3 = h.areas[area]
		var q := h.to_world(h.clear_of_stairs(Vector3(probe.x, 0.0, probe.z)))
		if w.walk_clear(q, q) and w._hang_gap(q, w.hang_point_for(q)) > 0.5:
			spots.append(q)
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return w._hang_gap(a, w.hang_point_for(a)) > w._hang_gap(b, w.hang_point_for(b)))
	for at in spots:
		_put(rig, "bob", at)
		WalkNet._settle(rig, 0.4)
		rig.host.test_ward_noise(at)
		var spent := 0.0
		while spent < 25.0 and not w.webbed.has("bob"):
			WalkNet._settle(rig, 0.25)
			spent += 0.25
			if fmod(spent, 3.0) < 0.01:
				rig.host.test_ward_noise(at)
		if w.webbed.has("bob"):
			break
	if not w.webbed.has("bob"):
		return Vector3.INF
	var taken := rig.host_body("bob")
	WalkNet._settle(rig, Ward.CARRY_TIME + 0.4)
	return taken if w.hung("bob", rig.host.state.t) else Vector3.INF

## Bob caught in a house, hung, and cut down by Ann, who stands still under him; he stands where he was put, or (`walks`) goes
## off as soon as his screen has him there. {} when he was not caught; else the cut's own tick, the ones after it and more.
static func _cut_down(run_seed: String, house: int, settings: Dictionary, walks := false) -> Dictionary:
	var rig := _rig(run_seed, ["ann", "bob"] as Array[String])
	var w := rig.ward()
	_put(rig, "ann", w.lift_door() + Vector3(0.0, 0.0, 1.2))
	WalkNet._settle(rig, 0.3)
	var taken := Vector3.INF
	for k in 3:
		if not taken.is_finite():
			taken = _catch_bob(rig, 1 + (house + k - 1) % (w.houses.size() - 1))
	if not taken.is_finite():
		rig.close()
		return {}
	var from: Dictionary = rig.ward().hang_points[int(w.webbed["bob"].point)]
	# He has gone quiet: what comes next is the cut's doing, or a step's.
	var spent := 0.0
	while spent < 60.0 and not w.encounter in [&"idle", &"lingering", &"returning"]:
		WalkNet._settle(rig, 0.25)
		spent += 0.25
	_put(rig, "ann", from.at)
	WalkNet._settle(rig, 0.4)
	_tune(rig, settings)
	rig.screens[0].use = true
	var out := {"spot": from.at, "after": [], "taken": taken}
	for i in 140:
		var k := _tick(rig, "bob")
		if k.kinds.has("ward_cut"):
			out["cut"] = k
			break
	rig.screens[0].use = false
	if out.has("cut"):
		out["comes"] = w.encounter == &"warning"
		var bob := rig.screens[1]
		for i in 30:
			if walks and WalkNet.Rig.feet(bob).distance_to(from.at) < 0.05:
				bob.f = 1.0
			var k := _tick(rig, "bob")
			k["encounter"] = String(w.encounter)
			k["rigger"] = w.roam.at
			out.after.append(k)
	rig.close()
	return out

func test_caught_and_cut_down_is_no_step(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var seeds := 2 if t.quick else 24
		var n := {"cuts": 0, "steps": 0, "heard": 0, "comes": 0, "fast": 0.0, "far": 0.0}
		for i in seeds:
			# (He is deaf to the cut here, a setting a host has, so that a step is all that could bring him.)
			var r := _cut_down("wr4-%d" % i, 1 + i % 7, {&"rigger.cut_heard": 0.0})
			if not r.has("cut"):
				t.note("wr4-%d: no catch" % i)
				continue
			n.cuts += 1
			n.far = maxf(n.far, (r.taken as Vector3).distance_to(r.spot))
			var steps := 0
			var heard := 0
			for k: Dictionary in r.after:
				steps += int(k.step)
				heard += int(k.heard)
				n.fast = maxf(n.fast, k.speed)
			var comes := (r.after as Array).any(func(k: Dictionary) -> bool: return k.kinds.has("ward_line_loaded"))
			n.steps += mini(steps, 1)
			n.heard += mini(heard, 1)
			n.comes += int(comes)
			t.check(steps == 0 and not comes, "wr4-%d: put down and standing still: %d steps, %d within his reach, he comes: %s" % [i, steps, heard, comes])
			t.check(r.after.all(func(k: Dictionary) -> bool: return k.speed < 0.3), "wr4-%d: standing still has no speed" % i)
		t.note("cut down on %d of %d floors: a false step on %d, within his reach on %d, he came for it on %d; the fastest %.0f m/s; put down up to %.1f m from the catch" % [n.cuts, seeds, n.steps, n.heard, n.comes, n.fast, n.far])
		t.check(n.cuts >= (1 if t.quick else 20), "floors with a catch: %d" % n.cuts))

## The cut is heard as ever, in its own tick, wherever he hears it from; the freed player's first real step after it is a step in
## the very tick their body moves, and has a walk's speed.
func test_the_cut_and_the_first_real_step_are_heard(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var cuts := 0
		for i in (1 if t.quick else 12):
			var r := _cut_down("wr4-%d" % (i + 1), 1 + (i + 1) % 7, {}, true)
			if not r.has("cut"):
				continue
			cuts += 1
			t.check(r.cut.kinds.has("ward_line_loaded") and r.comes, "wr4-%d: the cut brings him in its own tick (%s)" % [i + 1, r.cut.kinds])
			var was: Vector3 = r.spot
			var first := -1
			for k in (r.after as Array).size():
				var row: Dictionary = r.after[k]
				if row.kinds.has("ward_hung"):
					# (Walked out of the house and off the edge, and hangs again.)
					t.check(first >= 0 and row.kinds.has("ward_fell"), "wr4-%d: tick %d: hung again after a fall (%s)" % [i + 1, k, row.kinds])
					break
				var really := Vector2(row.feet.x - was.x, row.feet.z - was.z).length() / TICK
				was = row.feet
				t.check(absf(row.speed - really) < 0.01, "wr4-%d: tick %d: measured %.1f m/s, walked %.1f" % [i + 1, k, row.speed, really])
				if first < 0 and really >= Ward.MOVING_SPEED:
					first = k
					t.check(row.step, "wr4-%d: the first tick that walks (%d) is a step" % [i + 1, k])
				elif first < 0:
					t.check(not row.step, "wr4-%d: tick %d, before they walk, is none" % [i + 1, k])
			t.check(first >= 0, "wr4-%d: they walk off" % (i + 1))
		t.check(cuts >= (1 if t.quick else 9), "floors with a catch: %d" % cuts))

## The same by the rules alone, at every gait: the tick somebody is back on their feet has the way they walked in it, no more.
func test_back_on_their_feet_at_every_gait(t: T) -> void:
	for seed_value in range(8143, 8143 + (4 if t.quick else 12)):
		for how: String in ["still", "creeping", "a step", "a step after", "sprinting"]:
			var w := Hides._ward(seed_value)
			w.web = true
			var house := 1 + seed_value % (w.houses.size() - 1)
			var h := w.houses[house]
			var probe: Vector3 = h.areas.values()[-1]
			var from := h.to_world(Vector3(probe.x, 0.0, probe.z)) + Vector3(0.6, 0.0, 0.0)
			w.step(TICK, TICK, 30.0, {"bob": {"position": from, "creep": true}})
			w.web_catch("bob", from, TICK, {})
			w.caught.append("bob")
			var point: Dictionary = w.hang_points[int(w.webbed["bob"].point)]
			var now := TICK
			var cut := -1.0
			while now < 9.0 and cut < 0.0:
				now += TICK
				var crew := {"ann": {"position": point.at, "hold": true, "creep": true}, "bob": {"position": point.hang if w.hung("bob", now - TICK) else from, "active": false}}
				for e in w.step(now, TICK, 30.0, crew):
					if e.kind == &"cut":
						cut = now
			t.check(cut > 0.0 and w.encounter == &"warning", "%d, %s: cut down, and he heard it" % [seed_value, how])
			var pace := 5.0 if how == "sprinting" else 3.0
			var at: Vector3 = point.at
			var steps := []
			for k in 4:
				if how in ["a step", "sprinting"] or how == "a step after" and k > 0:
					at += Vector3(pace * TICK, 0.0, 0.0)
				now += TICK
				w.step(now, TICK, 30.0, {"bob": {"position": at, "creep": how == "creeping", "sprint": how == "sprinting"}})
				steps.append(int(absf(float(w._step_at.get("bob", -INF)) - now - Ward.STEP_EVERY) < 1e-6 or absf(float(w._sprint_at.get("bob", -INF)) - now - Ward.STEP_EVERY) < 1e-6))
				var really := 0.0 if how in ["still", "creeping"] or how == "a step after" and k == 0 else pace
				t.check(absf(float(w._speeds["bob"]) - really) < 0.01, "%d, %s, tick %d: measured %.1f m/s, walked %.1f" % [seed_value, how, k, w._speeds["bob"], really])
			t.eq(steps, {"still": [0, 0, 0, 0], "creeping": [0, 0, 0, 0], "a step": [1, 0, 0, 0], "a step after": [0, 1, 0, 0], "sprinting": [1, 0, 0, 0]}[how], "%d, %s: the ticks with a step" % [seed_value, how])

## A friend who really walks or runs beside it draws him as ever: just before somebody is put down, in that very tick and just
## after; and the freed player's own first real step still counts beside theirs. (He is deaf to the cut here.)
func test_a_friend_beside_it_is_heard(t: T) -> void:
	for seed_value in range(8143, 8143 + (3 if t.quick else 12)):
		var cut_tick := -1
		for sprints: bool in [false, true]:
			for when: int in [99, -1, 0, 1, 2]:
				if when == 99 and sprints:
					continue
				var w := Hides._ward(seed_value)
				w.web = true
				w.tuning = Settings.make({&"rigger.cut_heard": 0.0})
				var point: Dictionary = w.hang_points[seed_value % w.hang_points.size()]
				w.lair = int(point.house)   # he is near enough to hear a step
				var from: Vector3 = point.at + Vector3(0.0, 0.0, 6.0)
				w.web_catch("bob", point.at, 0.0, {})
				w.caught.append("bob")
				var cat: Vector3 = point.at + Vector3(0.4, 0.0, 0.4)
				var bob: Vector3 = point.at
				var tag := "%d, a friend %s at %d" % [seed_value, "runs" if sprints else "walks", when]
				w.step(TICK, TICK, 30.0, {"bob": {"position": from}, "cat": {"position": cat}})
				for k in range(2, 200):
					var now := k * TICK
					var freed := not w.caught.has("bob")
					var crew := {"ann": {"position": point.at, "hold": true, "creep": true}, "cat": {"position": cat},
						"bob": {"position": bob if freed else (point.hang if w.hung("bob", now - TICK) else from), "active": freed}}
					if cut_tick >= 0 and k >= cut_tick + when:
						cat += Vector3((5.0 if sprints else 3.0) * TICK, 0.0, 0.0)
						crew.cat = {"position": cat, "sprint": sprints}
					if cut_tick >= 0 and k >= cut_tick + 2:
						bob += Vector3(0.0, 0.0, -3.0 * TICK)
						crew.bob.position = bob
					var quiet := w.encounter == &"idle"
					var ev := w.step(now, TICK, 30.0, crew)
					if ev.any(func(e: Dictionary) -> bool: return e.kind == &"cut"):
						if when == 99:
							cut_tick = k
							break
						t.eq(k, cut_tick, "%s: cut down when he was" % tag)
					if cut_tick < 0:
						continue
					if k < cut_tick + when and k < cut_tick + 2:
						t.check(quiet and w.encounter == &"idle", "%s: nothing to hear at %d" % [tag, k - cut_tick])
					if k == cut_tick + when:
						t.check(quiet and w.encounter == &"warning", "%s: heard in that very tick" % tag)
						t.check(absf(float(w._speeds["cat"]) - (5.0 if sprints else 3.0)) < 0.01, "%s: at their own speed" % tag)
					if k == cut_tick + 2:
						t.check(absf(float(w._step_at.get("bob", -INF)) - now - Ward.STEP_EVERY) < 1e-6, "%s: the freed player's first real step is one" % tag)
						break
				if when == 99 and not t.check(cut_tick > 0, "%d: cut down" % seed_value):
					break

## The same with the host and three screens: a friend walking up and down a walkway keeps their steps, one every 0.65 s, and their
## speed, through the cut and after it.
func test_a_walking_friend_keeps_their_steps(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		for i in (1 if t.quick else 4):
			var rig := _rig("wr4-%d" % i, ["ann", "bob", "cat"] as Array[String])
			var w := rig.ward()
			_put(rig, "ann", w.lift_door() + Vector3(0.0, 0.0, 1.2))
			var span := FallNet.near_span(w)
			_put(rig, "cat", span[0])
			WalkNet._settle(rig, 0.3)
			if not t.check(_catch_bob(rig, 1 + i).is_finite() or _catch_bob(rig, 3 + i).is_finite(), "wr4-%d: a catch" % i):
				rig.close()
				continue
			_put(rig, "ann", w.hang_points[int(w.webbed["bob"].point)].at)
			WalkNet._settle(rig, 0.4)
			rig.screens[0].use = true
			var cat := rig.screens[2]
			var along := Vector2((span[1] as Vector2).y, -(span[1] as Vector2).x)
			var steps := []
			var cut := -1
			var was := rig.host_body("cat")
			for k in 160:
				var way := along if k / 16 % 2 == 0 else -along
				cat.yaw = atan2(-way.x, -way.y)
				cat.f = 1.0
				var row := _tick(rig, "bob")
				var feet := rig.host_body("cat")
				var really := Vector2(feet.x - was.x, feet.z - was.z).length() / TICK
				was = feet
				t.check(absf(float(w._speeds.get("cat", 0.0)) - really) < 0.01, "wr4-%d: tick %d: the friend's own speed" % [i, k])
				if absf(float(w._step_at.get("cat", -INF)) - row.t - Ward.STEP_EVERY) < 1e-6:
					steps.append(k)
				if row.kinds.has("ward_cut"):
					cut = k
					rig.screens[0].use = false
				if cut >= 0 and k > cut + 30:
					break
			t.check(cut > 0 and steps.size() >= 7, "wr4-%d: cut at %d, the friend's steps %s" % [i, cut, steps])
			for k in range(1, steps.size()):
				t.check(int(steps[k]) - int(steps[k - 1]) <= 15, "wr4-%d: no step of theirs is lost (%s, cut at %d)" % [i, steps, cut])
			t.check(steps.any(func(k: int) -> bool: return absi(k - cut) <= 14), "wr4-%d: steps beside the cut" % i)
			t.note("wr4-%d: cut at tick %d, the friend's steps at %s" % [i, cut, steps])
			rig.close())

## Alone, fallen into the web and torn free: put down under the cocoon, and no step of theirs.
func test_torn_free_is_no_step(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var n := {"free": 0, "steps": 0, "heard": 0, "fast": 0.0}
		var seeds := 3 if t.quick else 24
		for i in seeds:
			var rig := _rig("wr4-%d" % i, ["ann"] as Array[String], {&"move.leaps": 1.0, &"rigger.steps_reach": Ward.STEPS_REACH})
			var w := rig.ward()
			var span := FallNet.near_span(w)
			_put(rig, "ann", span[0])
			WalkNet._settle(rig, 0.5)
			var ann := rig.screens[0]
			ann.yaw = atan2(-(span[1] as Vector2).x, -(span[1] as Vector2).y)
			ann.f = 1.0
			for f in 90:
				WalkNet._settle(rig, DT)
				if w.webbed.has("ann"):
					break
			ann.f = 0.0
			var pressed := 0
			while w.webbed.has("ann") and pressed < 500:
				if pressed % 7 == 0:
					ann.link.client().struggle_press()
				# He lies where the cocoon hangs, so a step there is within his reach.
				w.lair = int(w.hang_points[int(w.webbed["ann"].point)].house)
				WalkNet._settle(rig, DT)
				pressed += 1
			if not rig.host.event_log.any(func(le: Variant) -> bool: return str(le.e["type"]) == "ward_cut"):
				t.note("wr4-%d: not torn free" % i)
				rig.close()
				continue
			n.free += 1
			var steps := 0
			for k in 30:
				var row := _tick(rig, "ann")
				steps += int(row.step)
				n.heard += int(row.heard)
				n.fast = maxf(n.fast, row.speed)
				t.check(row.speed < 0.3 and not row.step, "wr4-%d: torn free and standing still, tick %d: a step: %s, %.0f m/s" % [i, k, row.step, row.speed])
			n.steps += mini(steps, 1)
			rig.close()
		t.note("torn free on %d of %d floors: a false step on %d, within his reach on %d; the fastest %.0f m/s" % [n.free, seeds, n.steps, n.heard, n.fast])
		t.check(n.free >= (2 if t.quick else 20), "floors with an escape: %d" % n.free))

## The doors shut on nobody while somebody stands on the sill (only where the doors take no time to shut, a setting): put just
## outside, and no step of theirs. With the doors' time as it is they are taken in and ride.
func test_put_out_of_the_doorway_is_no_step(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var n := {"out": 0, "steps": 0, "heard": 0, "fast": 0.0, "in": 0, "neither": 0}
		for i in (1 if t.quick else 2):
			for close: float in [0.0, -1.0]:
				var tune := DEAF.duplicate()
				if close >= 0.0:
					tune[&"lift.close"] = close
				var rig: WalkNet.Rig = null
				for z: float in ([-0.15, 0.1, 0.24] if t.quick else [-0.15, 0.0, 0.15, 0.22, 0.24]):
					for x: float in ([0.3] if t.quick else [-0.4, 0.0, 0.4]):
						if rig == null:
							rig = _rig("wr4-%d" % i, ["ann", "bob"] as Array[String], tune)
							_put(rig, "ann", rig.ward().lift_door() + Vector3(0.6, 0.0, 2.0))
							_put(rig, "bob", rig.ward().lift_door() + Vector3(0.0, 0.0, 1.2))
							WalkNet._settle(rig, 0.4)
						var w := rig.ward()
						var sill := w.lift_door() + Vector3(x, 0.0, z)
						_tune(rig, tune)
						var s := rig.host.state.copy()
						s.phase = &"boarding"
						s.bell_left = 1.3
						rig.host.state = s
						_put(rig, "bob", sill)
						WalkNet._settle(rig, 1.0)
						_tune(rig, tune.merged({&"rigger.steps_reach": Ward.STEPS_REACH}, true))
						w.lair = 0
						var put := -1
						for k in 90:
							var row := _tick(rig, "bob")
							if put >= 0:
								put += 1
								n.steps += int(row.step)
								n.heard += int(row.heard)
								n.fast = maxf(n.fast, row.speed)
								t.check(row.speed < 0.3 and not row.step, "wr4-%d, %.1f/%.2f: put out of the doorway: a step: %s, %.0f m/s" % [i, x, z, row.step, row.speed])
							if row.kinds.has("doorsClosed"):
								var away := rig.host.state.phase == &"away"
								if away and rig.host_body("bob").distance_to(sill) > 0.05:
									put = 0
								n["out" if put == 0 else ("neither" if away else "in")] += 1
								if not away:
									break
							if put > 16:
								break
						if put < 0:
							rig.close()
							rig = null
				if rig != null:
					rig.close()
		t.note("doorway: put out %d times, taken in %d, neither %d; false steps %d, within his reach %d; the fastest %.0f m/s" % [n.out, n["in"], n.neither, n.steps, n.heard, n.fast])
		t.check(n.out > 0 and n["in"] > 0, "both kinds happen"))

## In and out of the car, and steps the host refuses: a step only where the body walked.
func test_the_lift_and_a_refused_step(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		for i in (2 if t.quick else 20):
			var rig := _rig("wr4-%d" % i, ["ann", "bob"] as Array[String])
			var w := rig.ward()
			var door := w.lift_door()
			var bob := rig.screens[1]
			_put(rig, "ann", door + Vector3(0.6, 0.0, 2.0))
			_put(rig, "bob", door + Vector3(-0.35, 0.0, 0.6))
			WalkNet._settle(rig, 0.5)
			var s := rig.host.state.copy()
			s.phase = &"boarding"
			s.bell_left = 60.0
			rig.host.state = s
			# In at one side, across the car, a stand, out at the other.
			var was := rig.host_body("bob")
			var told := {"walk": 0, "false": 0, "missed": 0, "wrong": 0, "fast": 0.0}
			var since := 99
			for leg: Array in [[Vector3(-0.35, 0, -1.2), 40], [Vector3(0.35, 0, -1.2), 30], [Vector3(0.35, 0, 0.9), 60]]:
				for f in int(leg[1]):
					var to: Vector3 = door + leg[0] - WalkNet.Rig.feet(bob)
					bob.yaw = atan2(-to.x, -to.z)
					bob.f = 1.0 if Vector2(to.x, to.z).length() > 0.1 else 0.0
					var row := _tick(rig, "bob")
					var really := Vector2(row.feet.x - was.x, row.feet.z - was.z).length() / TICK
					was = row.feet
					since += 1
					if row.step:
						told["false" if really < 0.3 else "walk"] += 1
						since = 0
					elif really >= Ward.MOVING_SPEED and since > 13 and not w.in_lift(row.feet):
						told.missed += 1
					if not w.in_lift(row.feet) and absf(row.speed - really) > 0.01:
						told.wrong += 1
						told.fast = maxf(told.fast, row.speed)
			t.check(told["false"] == 0 and told.walk > 0, "wr4-%d: in and out of the car: %s" % [i, told])
			if i < 4:
				t.note("wr4-%d: in and out of the car: %s" % [i, told])
			# Refused steps: the host keeps the body, the screen comes back to it; nobody walked there.
			WalkNet._settle(rig, 1.0)
			var held := rig.host_body("bob")
			var hp: Host.HostPlayer = rig.host._players["bob"]
			bob.f = 1.0
			for k in 24:
				hp.allowance = -1000.0
				if k == 12:
					bob.f = 0.0
				var row := _tick(rig, "bob")
				if row.feet == held:
					t.check(not row.step and row.speed < 0.01, "wr4-%d: a refused step is none" % i)
			rig.close())
