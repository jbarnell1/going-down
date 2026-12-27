# AV7C: the grab out of doors as a screen draws it when he must be close (client/ward/rigger_strike.gd with the snapshot's
# `near`), against the host's own chases, at the 3 to 7.4 m he now grabs from:
#   1. Taken: in the last picture before it the palm is on them, before the eyes of the one it takes.
#   2. One who gets out of his reach out of doors: the hand never comes on them nor before their eyes, shuts on air, goes
#      back up the arm while he holds still, and is gone; the figure is worn as before, and the next rear draws afresh.
#   3. The drawn arm is no longer than his reach allows.
extends RefCounted

const T = preload("res://tests/t.gd")
const Grab = preload("res://tests/test_rigger_grab.gd")
const View = preload("res://client/ward/view.gd")
const Ward = preload("res://sim/ward/state.gd")
const G = preload("res://sim/ward/rigger_graph.gd")
const Client = preload("res://net/client.gd")
const Hush = preload("res://client/ward/rear_hush.gd")
const Strike = preload("res://client/ward/rigger_strike.gd")
const Transport = preload("res://net/transport.gd")
const SEEDS := [12, 8143, 101, 2026]
const TICK := 0.05

static func _ward(seed_value: int) -> Ward:
	var w := Grab._ward(seed_value)
	w.roam.near = true
	return w

## One chase to a player on walkway `b`, who walks to and fro until he rears. `runs`: then, 0.35 s on, runs at 5 m/s to the
## end farther from him. `through`: on through a second rear, until just before its arm lands. The ticks from the first rear on, as test_rigger_grab.gd _show reads them.
static func _chase(w: Ward, b: int, from: float, runs: bool, through := false) -> Dictionary:
	var path: Array = w.layout.bridges[b].path
	var length := Grab._length(path)
	var now := from
	var along := length * 0.5
	var ticks: Array = []
	var out := {"contact": -1.0, "far": -1.0, "reach": INF, "rears": 0, "again": -1.0, "cues": [], "before": {}}
	var way := 0.0
	w.caught.clear()
	w.roam.start_chase("prey", now, [] as Array[Dictionary])
	while now < from + 60.0:
		if out.reach == INF:
			out.before = w.snapshot(now)
		now += TICK
		if out.reach == INF:
			along = length * 0.5 + sin((now - from) * 1.6 / (length * 0.3)) * length * 0.3
		elif runs and now > float(out.reach) - 1.15:
			if way == 0.0:
				way = 1.0 if Grab._along(path, minf(length, along + 3.0)).distance_to(w.roam.at) > Grab._along(path, maxf(0.0, along - 3.0)).distance_to(w.roam.at) else -1.0
			along = clampf(along + way * 5.0 * TICK, 0.0, length)
		var feet := Grab._along(path, along)
		for e: Dictionary in w.step(now, TICK, 30.0, {"prey": {"position": feet, "sprint": false}}):
			if e.kind == &"rear":
				out.rears += 1
				(out.cues as Array).append([now, float(e.reach_at)])
				if out.rears == 1:
					out.reach = float(e.reach_at)
				else:
					out.again = now if out.again < 0.0 else out.again
			elif e.kind == &"contact":
				out.contact = float(e.at)
				out.far = (w.roam.at + Basis(w.roam.turn) * G.SHOULDER).distance_to(feet + Vector3.UP * G.TORSO)
		if out.reach < INF:
			ticks.append([now, w.snapshot(now), feet])
		if out.rears > 1 and now > float(out.again) + (1.3 if through else 0.0) or out.rears < 2 and now > float(out.reach) + 1.6 or w.encounter == &"lingering" and out.reach == INF:
			break
	# As a screen draws them: moving evenly between the host's ticks.
	var drawn: Array = []
	for i in ticks.size():
		drawn.append(ticks[i])
		for k: int in ([1, 2] if i + 1 < ticks.size() else []) as Array:
			drawn.append([lerpf(ticks[i][0], ticks[i + 1][0], k / 3.0), ticks[i][1], (ticks[i][2] as Vector3).lerp(ticks[i + 1][2], k / 3.0)])
	out["ticks"] = drawn
	out["end"] = now
	return out

func test_the_hand_is_on_them_from_close_by(t: T) -> void:
	for mine: bool in [true, false]:
		var gaps: Array[float] = []
		var fills := 0
		var looked := 0
		var arm := 0.0
		var from := Vector2(INF, 0.0)
		for seed_value: int in SEEDS.slice(0, 2 if t.quick else SEEDS.size()):
			var view := Grab._view(seed_value)
			var w := _ward(seed_value)
			var now := 0.0
			for b in (w.layout.bridges as Array).size():
				var chase := _chase(w, b, now, false)
				now = float(chase.end) + 1.0
				if float(chase.contact) < 0.0:
					continue
				var far := float(chase.far)
				from = Vector2(minf(from.x, far), maxf(from.y, far))
				var last := {"gap": INF, "fill": false, "arm": 0.0}
				Grab._show(view, chase, mine, [0.0, 0.06, 0.12][b % 3], 0.0, func(_at: float, snap: Dictionary, feet: Vector3) -> void:
					if (snap.caught as Array).has("prey"):
						return
					last.gap = Grab.gap_to(view, feet, 1.56 if mine else 1.45)
					if view.hand.visible:
						last.arm = maxf(float(last.arm), view.strike._length(view.strike.way))
					if mine:
						var p := (view.own_eye as Transform3D).affine_inverse() * view.hand.global_position
						last.fill = -p.z > 0.05 and p.length() < 0.6)
				gaps.append(last.gap)
				looked += 1
				fills += 1 if last.fill else 0
				arm = maxf(arm, last.arm)
			Grab._drop(view)
		gaps.sort()
		if not t.check(gaps.size() >= (5 if t.quick else 15), "%d catches" % gaps.size()):
			continue
		t.check(gaps[-1] <= Grab.GAP, "%s: the palm is %.2f m at most from them in the last picture before the catch" % ["the one it takes" if mine else "a crewmate looking on", gaps[-1]])
		if mine:
			t.check(fills == looked, "right before the camera (%d of %d)" % [fills, looked])
		t.check(arm < 9.0, "an arm of %.1f m at most, round what stands in its way" % arm)
		t.note("%s: %d catches from %.1f to %.1f m, gap max %.2f m, drawn arm at most %.1f m" % ["own eyes" if mine else "crewmate", gaps.size(), from.x, from.y, gaps[-1], arm])

## As the game puts a frame together (client/main.gd): the newest Ward, with the Rigger's own block from the two older
## snapshots every resident is drawn between (net/client.gd rigger_drawn). So for a moment the Ward says he rears and his
## block does not yet say when: the hand stood open at the camera for two frames as the rear began (27 Dec).
func test_no_hand_until_the_arm_goes_out(t: T) -> void:
	var rears := 0
	var second := 0
	var mixed := 0
	var seen := {"far": 0.0, "eye": INF}
	for with_near: bool in [true, false]:
		for seed_value: int in SEEDS.slice(0, 2 if t.quick else SEEDS.size()):
			var view := Grab._view(seed_value)
			var w := _ward(seed_value)
			w.roam.near = with_near
			var link: Client = (Client as GDScript).new(Transport.MemoryNetwork.new("av7c", Transport.LinkConfig.make(0.0, 0.0, 0.0, 0.0, 0.0, 0.0)).connect_peer("me"), "host", "ME", 0.0)
			var now := 0.0
			for b in (w.layout.bridges as Array).size():
				var chase := _chase(w, b, now, with_near and b % 2 == 0, true)
				now = float(chase.end) + 1.0
				if (chase.ticks as Array).is_empty():
					continue
				var mine := b % 4 < 2
				var what := "seed %d walkway %d%s, %s" % [seed_value, b, "" if with_near else " (old rule)", "own eyes" if mine else "a crewmate's"]
				for late: float in [0.05, 0.1, 0.2]:
					# The picture runs `late` behind the newest snapshot for him; both ends of each step are the host's.
					var frames: Array = []
					var ticks: Array = [[float(chase.ticks[0][0]) - TICK, chase.before, chase.ticks[0][2]]]
					ticks.append_array(chase.ticks)
					for i in ticks.size():
						var at := float(ticks[i][0]) - late
						var k := 0
						while k + 1 < ticks.size() and float(ticks[k + 1][0]) <= at:
							k += 1
						var m := mini(k + 1, ticks.size() - 1)
						var step := float(ticks[m][0]) - float(ticks[k][0])
						link._rigger_show = [{"ward": ticks[k][1]}, {"ward": ticks[m][1]}, clampf((at - float(ticks[k][0])) / step, 0.0, 1.0) if step > 0.0 else 0.0]
						var ward: Dictionary = (ticks[i][1] as Dictionary).duplicate()
						if ward.encounter == &"rearing" and float(link.rigger_drawn().rearAt) < 0.0:
							mixed += 1
						ward["rigger"] = link.rigger_drawn()
						frames.append([ticks[i][0], ward, ticks[i][2]])
					var state := {"was": false, "bad": 0}
					Grab._show(view, {"ticks": frames}, mine, 0.0, 0.0, func(at: float, snap: Dictionary, _feet: Vector3) -> void:
						var shown: bool = view.hand.is_visible_in_tree() or view.ribbon.get_surface_count() > 0
						var goes := INF
						for rear: Array in chase.cues:
							if at >= float(rear[0]) - 1e-6:
								goes = float(rear[1]) - Strike.TOUCH - Strike.FLIGHT.y
						# From each cue until the soonest an arm may leave him: no hand, no arm. (An earlier arm is gone by then.)
						if shown and snap.encounter == &"rearing" and at < goes and goes < INF:
							state.bad += 1
						# And when it does leave, it leaves from him.
						var reaching: bool = view.hand.is_visible_in_tree() and view.strike.phase != ""
						if reaching and not state.was:
							seen.far = maxf(seen.far, view.hand.global_position.distance_to(view.strike.wrist))
							if mine:
								seen.eye = minf(seen.eye, view.hand.global_position.distance_to((view.own_eye as Transform3D).origin))
						state.was = reaching)
					t.check(state.bad == 0, "%s, %.2f s behind: a hand or an arm is drawn in %d frames between his rear and the arm going out" % [what, late, state.bad])
				rears += 1
				second += 1 if (chase.cues as Array).size() > 1 else 0
			Grab._drop(view)
	t.check(rears >= 10 and second > 0 and mixed > 0, "%d rears, %d with a second, %d frames in which his block was behind" % [rears, second, mixed])
	t.check(seen.far < 1.5, "the hand always starts from his wrist (%.2f m at most)" % seen.far)
	t.check(seen.eye > 1.5 and seen.eye < INF, "and never at the camera (nearest %.2f m)" % seen.eye)
	t.note("%d rears, %d with a second after a miss; the hand first seen %.2f m from his wrist at most, %.2f m from the eyes at least" % [rears, second, seen.far, seen.eye])

## The room steps back for exactly as long as he rears, and comes back whether he takes them or they get away; his creak is
## as loud as ever, his earlier knocks are let go, and nothing is left on the buses when the Ward goes.
func test_the_room_steps_back_while_he_rears(t: T) -> void:
	var made := AudioServer.get_bus_index(&"Music") < 0
	if made:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Music")
	var buses := [AudioServer.get_bus_index(&"Ambience"), AudioServer.get_bus_index(&"Music")]
	var stages := buses.map(func(b: int) -> int: return AudioServer.get_bus_effect_count(b))
	var levels := buses.map(func(b: int) -> float: return AudioServer.get_bus_volume_db(b))
	var ends := {"taken": 0, "away": 0}
	for seed_value: int in SEEDS.slice(0, 2):
		var view := Grab._view(seed_value)
		var w := _ward(seed_value)
		var now := 0.0
		for b in (w.layout.bridges as Array).size():
			var chase := _chase(w, b, now, b % 2 == 0)
			now = float(chase.end) + 1.0
			if (chase.ticks as Array).is_empty() or chase.rears > 1:
				continue
			var how := "taken" if float(chase.contact) >= 0.0 else "away"
			ends[how] += 1
			var what := "seed %d walkway %d, %s" % [seed_value, b, how]
			var cue := float(chase.cues[0][0])
			# As he climbed on to the walkway a moment before, and as he rears.
			var his: Array = chase.ticks[0][1].rigger.at
			view._shift_at = -INF
			view.play_event({"type": "ward_weight", "t": cue - 0.3, "surface": "walkway", "house": -1, "bridge": b, "x": his[0], "y": his[1], "z": his[2]})
			var before: Array = view.rear_hush._knocks.duplicate()
			view.show_host(chase.before, cue - TICK, "friend", [])
			view.player.position = Vector3(his[0], his[1], his[2]) + Vector3(5, 0, 0)
			view._process(1.0 / 60.0)
			t.check(before.size() == 2 and _down(view) == Vector2.ZERO, "%s: nothing steps back before he rears" % what)
			view.play_event({"type": "ward_rear", "t": cue, "id": "prey", "x": his[0], "y": his[1], "z": his[2]})
			var loud: float = view.load_sound.volume_db
			var seen := {"least": -INF, "ring": -INF, "back": INF}
			var ended := INF
			var tick := 0
			var at := cue
			while at < float(chase.reach) + 1.4:
				at += 1.0 / 60.0
				while tick + 1 < chase.ticks.size() and float(chase.ticks[tick + 1][0]) <= at:
					tick += 1
				var snap: Dictionary = chase.ticks[tick][1]
				view.show_host(snap, at, "friend", [])
				view._process(1.0 / 60.0)
				var db := _down(view)
				if snap.encounter != &"rearing" and ended == INF:
					ended = at
				if at > cue + 0.15 and ended == INF:
					seen.least = maxf(seen.least, maxf(db.x, db.y))
					for sound: Variant in before:
						if is_instance_valid(sound) and not sound.is_queued_for_deletion():
							seen.ring = maxf(seen.ring, sound.volume_db)
				if ended < INF and db == Vector2.ZERO:
					seen.back = minf(seen.back, at - ended)
			t.check(seen.least <= Hush.DB + 0.1, "%s: from 0.15 s on until he no longer rears the room and its drone are down (%.1f dB at the least)" % [what, seen.least])
			t.check(seen.ring <= -20.0, "%s: his earlier knocks are let go (%.0f dB)" % [what, seen.ring])
			t.check(seen.back <= 0.6, "%s: all of it is back %.2f s after" % [what, seen.back])
			t.check(is_equal_approx(view.load_sound.volume_db, loud) and view.load_sound.bus != &"Ambience" and view.load_sound.bus != &"Music", "%s: the creak is not touched" % what)
		# Too far to hear him, or no more word from the host: the room is left alone, or comes back.
		var far: Dictionary = {"encounter": "rearing", "rigger": {"at": [0.0, 0.0, 0.0], "reachAt": 5.0, "rearAt": 3.5}}
		view.player.position = Vector3(60, 0, 0)
		t.check(not view._hears_him_rear(far, 4.0), "not for one too far to hear him")
		view.player.position = Vector3(20, 0, 0)
		t.check(view._hears_him_rear(far, 4.0) and not view._hears_him_rear(far, 5.6), "nor when the host has gone quiet")
		Grab._drop(view)
	t.check(ends.taken > 0 and ends.away > 0, "both ends: %s" % ends)
	t.eq(buses.map(func(b: int) -> int: return AudioServer.get_bus_effect_count(b)), stages, "nothing is left on the buses")
	t.eq(buses.map(func(b: int) -> float: return AudioServer.get_bus_volume_db(b)), levels, "whose own levels were not touched")
	if made:
		AudioServer.remove_bus(AudioServer.get_bus_index(&"Music"))
	t.note("%d taken, %d got away" % [ends.taken, ends.away])

## What the hush takes off the room and off its drone (dB).
static func _down(view: View) -> Vector2:
	var amps: Dictionary = view.rear_hush.amps
	return Vector2(amps[&"Ambience"].volume_db, amps[&"Music"].volume_db) if amps.size() == 2 else Vector2.ZERO

func test_out_of_reach_the_hand_goes_back(t: T) -> void:
	var tried := 0
	var nearest := INF
	var worst := ""
	var shut := 1.0
	var longest := 0.0
	var fresh := 0
	for seed_value: int in SEEDS.slice(0, 3 if t.quick else SEEDS.size()):
		var view := Grab._view(seed_value)
		var w := _ward(seed_value)
		var now := 0.0
		for b in (w.layout.bridges as Array).size():
			var chase := _chase(w, b, now, true)
			now = float(chase.end) + 1.0
			if float(chase.contact) >= 0.0 or float(chase.reach) == INF:
				continue
			tried += 1
			var mine := b % 2 == 0
			var late := 0.06
			var seen := {"near": INF, "curl": 0.0, "late": 0, "frames": 0, "still": 0.0, "at": Vector3.INF, "back": 0}
			Grab._show(view, chase, mine, late, 0.0, func(at: float, snap: Dictionary, feet: Vector3) -> void:
				if view.hand.visible:
					seen.frames += 1
					var gap := Grab.gap_to(view, feet, 1.56)
					if mine:
						gap = minf(gap, view.hand.global_position.distance_to((view.own_eye as Transform3D).origin) - 0.4)
					seen.near = minf(seen.near, gap)
					seen.curl = maxf(seen.curl, view.strike.palm.get_blend_shape_value(0))
					if at > float(chase.reach) + late + 0.9:
						seen.late += 1
				# While the arm is out he holds still.
				var body := Vector3(snap.rigger.at[0], snap.rigger.at[1], snap.rigger.at[2])
				if view.hand.visible and at > float(chase.reach) + late and (seen.at as Vector3).is_finite():
					seen.still = maxf(seen.still, body.distance_to(seen.at))
				seen.at = body
				if view.hand.visible and view.strike.phase == "withdraw":
					seen.back += 1)
			if seen.near < nearest:
				nearest = seen.near
				worst = "seed %d walkway %d, %s" % [seed_value, b, "own eyes" if mine else "a crewmate's"]
			shut = minf(shut, seen.curl)
			longest = maxf(longest, seen.still)
			t.check(seen.frames > 5 and seen.late == 0, "seed %d walkway %d: the hand goes out, and is gone 0.9 s after the moment (%d frames after)" % [seed_value, b, seen.late])
			t.check(seen.back >= 6, "seed %d walkway %d: it is seen to go back up the arm (%d frames)" % [seed_value, b, seen.back])
			t.check(not view.strike.landed, "nobody is held")
			if float(chase.again) < 0.0:
				t.check(view.strike.phase == "" and not view.strike.active and not view.hand.visible and not view.strike.palm.visible and view.watch.palm.visible and view.ribbon.get_surface_count() == 0, "seed %d walkway %d: nothing of the grab is left (%s)" % [seed_value, b, view.strike.phase])
			else:
				fresh += 1
		Grab._drop(view)
	t.check(tried >= (3 if t.quick else 8), "%d got out of his reach" % tried)
	t.check(nearest >= Grab.MISS, "the hand never comes on them (nearest %.2f m, want %.2f; %s)" % [nearest, Grab.MISS, worst])
	t.check(shut > 0.9, "and shuts on nothing (%.2f)" % shut)
	t.check(longest < 0.01, "he holds still while the arm goes back (%.3f m a frame)" % longest)
	t.note("%d got out of reach, the hand no nearer than %.2f m (%s); reared at again %d times" % [tried, nearest, worst, fresh])
