# AV7W: the Rigger's grab out of doors as a screen draws it (client/ward/rigger_strike.gd), against the host's own
# chases (sim/ward/roam.gd), over seeds, walkways, his own approach and a snapshot that comes late.
#   1. The last picture before the catch shows: his palm within GAP of the body, from the chest up,
#      open on the way and shut there; for the one it takes it is before their camera and, looked at, fills the view;
#      for a crewmate it is on the crewmate as drawn.
#   2. One who gets indoors before the host's moment is not touched: the hand shuts on air, short of where they stood.
#   3. The arm neither stretches nor breaks: no joint turns past its limit, the drawn arm starts at his wrist, ends in
#      the hand, and goes through no deck, house or roof where a way round was found.
#   4. The rules are only read; the arm goes back and the next search in a house is drawn as ever.
#   5. The hand and arm of the grab are fewer triangles than the hand of his searches.
#   6. The floor's bed steps back as a line takes his weight and comes back, on a stage of the Ward's own that goes with
#      it; his weight comes on to a walkway once an arrival, where the host has him, and never without the host's word.
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const Strike = preload("res://client/ward/rigger_strike.gd")
const Ward = preload("res://sim/ward/state.gd")
const Footing = preload("res://sim/ward/footing.gd")
const Move = preload("res://sim/move.gd")
const House = preload("res://sim/ward/house.gd")

const SEEDS := [12, 8143, 101, 2026, 77, 5]
const TICK := 0.05
const FRAME := 1.0 / 60.0
const GAP := 0.25
## An escaped player: the palm stays at least this far from where they last stood outside.
const MISS := 0.6

static func _view(seed_value: int) -> View:
	var view := View.new(seed_value, Vector3.ZERO)
	view.own_hud = false
	view.figures_new = true
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

static func _drop(view: View) -> void:
	view.walk_model.roam = null
	view.free()

static func _along(path: Array, metres: float) -> Vector3:
	for i in range(1, path.size()):
		var a := Footing.path_point(path[i - 1])
		var b := Footing.path_point(path[i])
		var d := a.distance_to(b)
		if metres <= d or i == path.size() - 1:
			return a.lerp(b, clampf(metres / d, 0.0, 1.0))
		metres -= d
	return Vector3.ZERO

static func _length(path: Array) -> float:
	var sum := 0.0
	for i in range(1, path.size()):
		sum += Footing.path_point(path[i - 1]).distance_to(Footing.path_point(path[i]))
	return sum

## One chase by the host, to a player on walkway `b`: who stops when he rears, or who goes on walking to and fro
## (`walks`), or who runs indoors `escapes` seconds before he reaches (0: stays out). Every tick from his rearing on:
## [host time, snapshot, feet]; and the moment of the contact (-1: none).
static func _chase(w: Ward, b: int, from: float, walks: bool, escapes := 0.0) -> Dictionary:
	var path: Array = w.layout.bridges[b].path
	var length := _length(path)
	var home: House = w.houses[int(w.layout.bridges[b].a)]
	var now := from
	var feet := _along(path, length * 0.5)
	var ticks: Array = []
	var contact := -1.0
	var outside := feet
	w.caught.clear()
	w.roam.start_chase("prey", now, [] as Array[Dictionary])
	var reach := INF
	while now < from + 30.0:
		now += TICK
		if w.encounter != &"rearing" or walks:
			# At a walk: 1.6 m/s at most.
			feet = _along(path, length * 0.5 + sin((now - from) * 1.6 / (length * 0.3)) * length * 0.3)
		if escapes > 0.0 and reach < INF:
			# At a run from the gallery, over the sill at the moment asked for.
			feet = home.to_world(Vector3(0, 0, clampf(5.0 * (now - (reach - escapes)), -1.2, 2.0)))
		if w.roam.house_holding(feet) < 0:
			outside = feet
		var evs := w.step(now, TICK, 30.0, {"prey": {"position": feet, "sprint": false}})
		for e: Dictionary in evs:
			if e.kind == &"rear":
				reach = float(e.reach_at)
			elif e.kind == &"contact":
				contact = float(e.at)
		if reach < INF:
			ticks.append([now, w.snapshot(now), feet])
		if now > reach + 1.6:
			break
	return {"ticks": ticks, "contact": contact, "reach": reach, "outside": outside, "end": now, "out": w.roam.out()}

## The chase on one screen at 60 frames a second: `mine` the prey's own (its feet are ahead of the host's news, its camera
## turned `yaw` from him), else a crewmate's. The newest snapshot is `late` seconds old. `each` is called after a frame.
static func _show(view: View, chase: Dictionary, mine: bool, late: float, yaw := 0.0, each := Callable()) -> void:
	var ticks: Array = chase.ticks
	if ticks.is_empty():
		return
	var me := "prey" if mine else "friend"
	var now := float(ticks[0][0]) + late
	view.strike.clear()
	var sk: Skeleton3D = view.strike.get_skeleton()
	var clip: Array[Transform3D] = []
	while now < float(ticks[-1][0]):
		now += FRAME
		# As the engine does: what the modifiers did to the clip's pose is undone before the next frame.
		for i in clip.size():
			sk.set_bone_pose(i, clip[i])
		var k := 0
		while k + 1 < ticks.size() and float(ticks[k + 1][0]) <= now - late:
			k += 1
		var live := 0
		while live + 1 < ticks.size() and float(ticks[live + 1][0]) <= now:
			live += 1
		var snap: Dictionary = ticks[k][1]
		var feet: Vector3 = ticks[live if mine else k][2]
		var at := Vector3(snap.rigger.at[0], snap.rigger.at[1], snap.rigger.at[2])
		view.player.position = feet if mine else feet + Vector3(3, 0, 0)
		var eye := feet + Vector3.UP * 1.56
		view.own_eye = Transform3D(Basis.looking_at((at - eye).normalized(), Vector3.UP).rotated(Vector3.UP, yaw), eye) if mine else null
		view.drawn_crew = {} if mine else {"prey": feet}
		var held: Vector3 = ticks[k][2]
		view.animation.advance(FRAME)
		view.show_host(snap, now, me, [{"id": "prey", "connected": true, "active": true, "aboard": false, "body": Move.Body.make(held.x, held.z, 0, held.y)}])
		clip.clear()
		for i in sk.get_bone_count():
			clip.append(sk.get_bone_pose(i))
		if view.strike.active:
			view.strike._process_modification()
		if each.is_valid():
			each.call(now, snap, feet)

## From the palm's middle to the body, a post BODY round from the chest up to the shoulders (`top`; for one's own body, to
## the eyes).
const BODY := 0.21
static func gap_to(view: View, feet: Vector3, top := 1.45) -> float:
	if not view.hand.visible:
		return INF
	var p := view.hand.global_position
	return maxf(0.0, p.distance_to(Geometry3D.get_closest_point_to_segment(p, feet + Vector3.UP * 1.25, feet + Vector3.UP * top)) - BODY)

static func _ward(seed_value: int) -> Ward:
	var w := Ward.new(seed_value)
	w.crew_size = 4
	w.enable_roam()
	w.leave(0.0)
	return w

static func _seeds(t: T) -> Array:
	return SEEDS.slice(0, 2 if t.quick else SEEDS.size())

static func _tris(mesh: Mesh) -> int:
	return mesh.get_faces().size() / 3

func test_the_hand_is_on_them_when_the_host_takes_them(t: T) -> void:
	for mine: bool in [true, false]:
		var gaps: Array[float] = []
		var early: Array[float] = []
		var worst := ""
		var open := 1.0
		var shut := 1.0
		var fills := 0
		var looks := 0
		var from_lair := 0
		for seed_value: int in _seeds(t):
			var view := _view(seed_value)
			var w := _ward(seed_value)
			var now := 0.0
			for b in (w.layout.bridges as Array).size():
				var chase := _chase(w, b, now, b % 2 == 1)
				now = float(chase.end) + 1.0
				if float(chase.contact) < 0.0:
					continue
				if not chase.out:
					from_lair += 1
				var last := {"gap": INF, "early": INF, "curl": 0.0, "open": 1.0, "fill": false}
				var each := func(at: float, snap: Dictionary, feet: Vector3) -> void:
					if (snap.caught as Array).has("prey"):
						return
					last.gap = gap_to(view, feet, 1.56 if mine else 1.45)
					last.curl = view.strike.palm.get_blend_shape_value(0)
					if view.hand.visible:
						last.open = minf(last.open, last.curl)
					if at < float(chase.reach) - 0.25:
						last.early = gap_to(view, feet) if view.hand.visible else INF
					if mine:
						var eye: Transform3D = view.own_eye
						var p := eye.affine_inverse() * view.hand.global_position
						# Before the camera, near enough that the hand, 1.5 m long, spans the picture (75 degrees high).
						last.fill = -p.z > 0.05 and p.length() < 0.6
				var turned := PI if mine and b % 3 == 2 else 0.0
				_show(view, chase, mine, [0.0, 0.06, 0.12][b % 3], turned, each)
				if turned == 0.0:
					looks += 1
					fills += 1 if last.fill else 0
				gaps.append(last.gap)
				early.append(last.early)
				open = minf(open, 1.0 - float(last.open))
				shut = minf(shut, float(last.curl))
				if last.gap >= gaps.max():
					worst = "seed %d walkway %d" % [seed_value, b]
			_drop(view)
		gaps.sort()
		early.sort()
		var who := "the one it takes" if mine else "a crewmate looking on"
		if not t.check(gaps.size() >= (6 if t.quick else 20), "%s: %d catches" % [who, gaps.size()]):
			continue
		t.check(gaps[-1] <= GAP, "%s: in the last picture before the catch the palm is %.2f m at most from the body between chest and %s (median %.2f, want %.2f; %s)" % [who, gaps[-1], "eyes" if mine else "shoulder", gaps[gaps.size() / 2], GAP, worst])
		t.check(early[0] > 0.75, "%s: a quarter of a second before, it is still on its way (nearest %.2f m)" % [who, early[0]])
		t.check(open > 0.9 and shut > 0.9, "%s: the fingers open on the way and shut on them (least %.2f, %.2f)" % [who, open, shut])
		if mine:
			t.check(looks > 0 and fills == looks, "looked at, it is right before the camera (%d of %d)" % [fills, looks])
		t.note("%s: %d catches, gap min %.2f median %.2f max %.2f m; 0.25 s before min %.2f; he reached from his lair, undrawn, %d times" % [who, gaps.size(), gaps[0], gaps[gaps.size() / 2], gaps[-1], early[0], from_lair])

func test_one_who_gets_indoors_is_not_touched(t: T) -> void:
	var tried := 0
	var nearest := INF
	var shuts := 1.0
	var shown := 0
	var which := ""
	for seed_value: int in _seeds(t):
		var view := _view(seed_value)
		var w := _ward(seed_value)
		var now := 0.0
		for b in mini(3 if t.quick else 6, (w.layout.bridges as Array).size()):
			var chase := _chase(w, b, now, false, [1.0, 0.4, 0.15][b % 3])
			now = float(chase.end) + 8.0
			if not t.check(float(chase.contact) < 0.0, "seed %d walkway %d: indoors in time, not taken by the host" % [seed_value, b]):
				continue
			tried += 1
			var seen := {"near": INF, "curl": 0.0, "frames": 0}
			var outside: Vector3 = chase.outside
			_show(view, chase, b % 2 == 0, 0.06, 0.0, func(at: float, _snap: Dictionary, feet: Vector3) -> void:
				if view.strike.phase in ["strike", "hold"] and view.hand.visible:
					seen.frames += 1
					seen.near = minf(seen.near, minf(gap_to(view, outside), gap_to(view, feet)))
					if at > float(chase.reach) + 0.05:
						seen.curl = maxf(seen.curl, view.strike.palm.get_blend_shape_value(0)))
			if seen.near < nearest:
				which = "seed %d walkway %d, %s, in %.2f s before" % [seed_value, b, "own eyes" if b % 2 == 0 else "a crewmate's", [1.0, 0.4, 0.15][b % 3]]
			nearest = minf(nearest, seen.near)
			shuts = minf(shuts, seen.curl)
			shown += 1 if seen.frames > 0 else 0
			t.check(not view.strike.landed, "seed %d walkway %d: nobody is held" % [seed_value, b])
		_drop(view)
	t.check(tried > 0 and shown == tried and nearest >= MISS, "the hand stops short of where they stood (nearest %.2f m over %d, want %.2f; %s)" % [nearest, tried, MISS, which])
	t.note("of %d who got indoors the nearest the hand came was %.2f m (%s)" % [tried, nearest, which])
	t.check(shuts > 0.9, "and shuts on nothing (%.2f)" % shuts)

func test_the_arm_holds_together_and_goes_round(t: T) -> void:
	var joint := 0.0
	var parted := 0.0
	var ended := 0.0
	var struck := 0
	var through := 0
	var round_way := 0
	var most := 0
	for seed_value: int in _seeds(t):
		var view := _view(seed_value)
		var sk: Skeleton3D = view.strike.get_skeleton()
		var w := _ward(seed_value)
		var now := 0.0
		for b in mini(4, (w.layout.bridges as Array).size()):
			var chase := _chase(w, b, now, false)
			now = float(chase.end) + 1.0
			if float(chase.contact) < 0.0 or not chase.out:
				continue
			struck += 1
			var worst := {"joint": 0.0, "part": 0.0, "end": 0.0, "cut": false, "via": false, "tris": 0}
			_show(view, chase, false, 0.06, 0.0, func(_at: float, _snap: Dictionary, feet: Vector3) -> void:
				if not view.strike.active or view.strike.out < 0.3 or view.strike.phase != "strike":
					return
				for bone in view.strike.bones:
					worst.joint = maxf(worst.joint, sk.get_bone_pose_rotation(bone).angle_to(sk.get_bone_rest(bone).basis.get_rotation_quaternion()))
				var skin: PackedVector3Array = view.ribbon.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var wrist := sk.global_transform * sk.get_bone_global_pose(view.strike.hand_bone).origin
				var start := INF
				var tip := INF
				var cuff := view.hand.global_transform * Vector3(0, 0, -Strike.PALM_TO_WRIST)
				for v in skin:
					start = minf(start, v.distance_to(wrist))
					tip = minf(tip, v.distance_to(cuff))
				worst.part = maxf(worst.part, start)
				worst.end = maxf(worst.end, tip)
				worst.tris = maxi(worst.tris, skin.size() / 3)
				if view.strike.via.is_finite():
					worst.via = true
				worst.cut = false
				var ends := view.strike.way.duplicate()
				ends[-1] = feet + Vector3.UP * Strike.CHEST
				for i in range(1, ends.size()):
					worst.cut = worst.cut or view.strike.blocked(ends[i - 1], ends[i]))
			joint = maxf(joint, worst.joint)
			parted = maxf(parted, worst.part)
			ended = maxf(ended, worst.end)
			most = maxi(most, worst.tris)
			through += 1 if worst.cut else 0
			if worst.cut:
				t.note("through something: seed %d walkway %d, he is %s from them, on %s" % [seed_value, b, ((chase.ticks[0][1].rigger.at[1] as float) - (chase.outside as Vector3).y), chase.ticks[0][1].rigger.on])
			round_way += 1 if worst.via else 0
		_drop(view)
	t.check(struck > 0 and joint <= Strike.SHOULDER_TURN + 0.13, "%d grabs: no joint turns more than %.2f rad" % [struck, joint])
	t.check(parted < 0.16 and ended < 0.12, "the arm leaves his wrist and ends in the hand (%.3f, %.3f m)" % [parted, ended])
	t.check(through * 10 <= struck, "it goes through a deck, a house or himself in %d of %d (round something in %d)" % [through, struck, round_way])
	# His search at a window, the most the arm was drawn with before: sections every 10 cm.
	t.check(most > 0 and most < 700, "the paid-out arm is %d triangles at most" % most)

func test_the_rules_are_read_only_and_the_window_comes_back(t: T) -> void:
	var view := _view(8143)
	var w := _ward(8143)
	var chase := _chase(w, 0, 0.0, false)
	var before := JSON.stringify((chase.ticks as Array).map(func(row: Array) -> Dictionary: return row[1]))
	_show(view, chase, false, 0.06)
	t.check(before == JSON.stringify((chase.ticks as Array).map(func(row: Array) -> Dictionary: return row[1])), "the snapshots are as the host sent them")
	# The rearing itself: no hand and no arm until the strike (it used to be drawn at his head).
	var seen := {"hands": 0, "frames": 0}
	_show(view, chase, false, 0.0, 0.0, func(at: float, _snap: Dictionary, _feet: Vector3) -> void:
		if at < float(chase.reach) - 0.8:
			seen.frames += 1
			seen.hands += 1 if view.hand.visible or view.ribbon.get_surface_count() > 0 else 0)
	t.check(seen.frames > 10 and seen.hands == 0, "while he rears nothing is paid out yet (%d of %d frames)" % [seen.hands, seen.frames])
	var last: Array = (chase.ticks as Array)[-1]
	var snap: Dictionary = (last[1] as Dictionary).duplicate(true)
	snap.encounter = "lingering"
	snap.armPoints = []
	view.show_host(snap, float(last[0]) + 3.0, "friend", [])
	t.check(view.strike.phase == "" and not view.strike.active and not view.hand.visible and view.ribbon.get_surface_count() == 0, "the arm is back and gone (%s, hand %s, arm %d, he is %s)" % [view.strike.phase, view.hand.visible, view.ribbon.get_surface_count(), snap.encounter])
	t.check(view.watch.palm.visible and not view.strike.palm.visible, "the hand of his searches is back in the place of the one he grabs with")
	var fixture: House = view.houses[0].fixture
	var arm: Array = []
	for z: float in [0.0, 1.0, 2.0]:
		var p := fixture.to_world(fixture.shoulder + Vector3(0, -0.2 * z, z))
		arm.append([p.x, p.y, p.z])
	snap.encounter = "searching"
	snap.house = 0
	snap.armPoints = arm
	view.show_host(snap, float(last[0]) + 3.1, "friend", [])
	t.check(view.watch.active and not view.strike.active and view.hand.global_position.distance_to(Vector3(arm[2][0], arm[2][1], arm[2][2])) < 0.01, "at a window the hand is at the host's arm's end")
	# Broken off at once by a search: nothing of the grab is left over.
	_show(view, {"ticks": (chase.ticks as Array).filter(func(row: Array) -> bool: return float(row[0]) < float(chase.reach))}, false, 0.0)
	t.check(view.strike.phase == "strike", "caught in mid grab (%s)" % view.strike.phase)
	view.show_host(snap, float(chase.reach) + 0.1, "friend", [])
	t.check(view.strike.phase == "" and view.watch.palm.visible and not view.strike.palm.visible and view.hand.global_position.distance_to(Vector3(arm[2][0], arm[2][1], arm[2][2])) < 0.01, "a search takes over from a grab at once")
	var searches := _tris(view.watch.palm.mesh)
	var grabs := _tris(view.strike.palm.mesh)
	t.check(grabs > 500 and grabs + 700 < searches, "the hand he grabs with is %d triangles, with 700 of arm still fewer than the %d of the one he searches with" % [grabs, searches])
	_drop(view)

func test_the_bed_makes_room_and_his_weight_comes_on_once(t: T) -> void:
	var bus := AudioServer.get_bus_index(&"Ambience")
	var stages := AudioServer.get_bus_effect_count(bus)
	var level := AudioServer.get_bus_volume_db(bus)
	var view := _view(8143)
	view._process(0.02)
	t.eq(AudioServer.get_bus_effect_count(bus), stages + 1, "one stage of the Ward's own on the beds' bus")
	t.check(is_zero_approx(view._room.amp.volume_db), "nothing steps back unasked")
	var path: Array = view.walk_model.layout.bridges[1].path
	var by := _along(path, _length(path) * 0.5)
	view.play_event({"type": "ward_line_loaded", "t": 10.0, "house": -1, "x": by.x, "y": by.y - 20.0, "z": by.z})
	var deepest := 0.0
	var end := 0.0
	for k in 180:
		view._process(1.0 / 60.0)
		deepest = minf(deepest, view._room.amp.volume_db)
		end = view._room.amp.volume_db
		if k == 11:
			t.check(view._room.amp.volume_db <= -5.9, "back within a fifth of a second (%.1f dB)" % view._room.amp.volume_db)
	t.check(deepest >= -6.01 and is_zero_approx(end), "a few dB (%.1f) and all of it back within three seconds (%.1f)" % [deepest, end])
	t.eq(AudioServer.get_bus_volume_db(bus), level, "the bus's own level is left to client/sfx.gd")
	t.eq(view.shifts.size(), 0, "a line far below is no weight on a walkway")
	view.play_event({"type": "ward_weight", "t": 12.0, "surface": "house", "house": 0, "bridge": -1, "x": by.x, "y": by.y, "z": by.z})
	t.eq(view.shifts.size(), 0, "nor is a house")
	view.play_event({"type": "ward_weight", "t": 13.0, "surface": "walkway", "house": -1, "bridge": 1, "x": by.x, "y": by.y - 2.8, "z": by.z})
	t.check(view.shifts.size() == 1 and (view.shifts[0].at as Vector3).distance_to(by) < 0.2, "a walkway: at its boards by him")
	view.play_event({"type": "ward_rear", "t": 15.0, "id": "prey", "x": by.x, "y": by.y - 2.8, "z": by.z})
	t.eq(view.shifts.size(), 1, "one arrival, one shift")
	view.play_event({"type": "ward_rear", "t": 25.0, "id": "prey", "x": by.x, "y": by.y - 2.8, "z": by.z})
	t.eq(view.shifts.size(), 2, "he rears beside a walkway, later: his weight is on it")
	view.play_event({"type": "ward_rear", "t": 45.0, "id": "prey", "x": by.x, "y": by.y - 15.0, "z": by.z})
	t.eq(view.shifts.size(), 2, "out of reach of any: nothing")
	var near := 0
	for sound: Node in view.get_children():
		if sound is AudioStreamPlayer3D and (sound as AudioStreamPlayer3D).unit_size == View.SHIFT_UNIT:
			near += 1
			t.check((sound as AudioStreamPlayer3D).stream != null and (sound as AudioStreamPlayer3D).max_db <= 0.0, "a recording, never over its file's level")
	t.check(near == 4, "twice the knock and the creak (%d players)" % near)
	_drop(view)
	t.eq(AudioServer.get_bus_effect_count(bus), stages, "and the stage goes with the Ward")
