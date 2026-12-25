# PZ5, the playthings on screen (client/dangers/playthings_view.gd) and over the network.
#   1. The words: five prompts and no other; which one, at what is aimed at.
#   2. Drawn as the host says: the lamps, the key, the pieces and their rails, the ball, the studs, the bars; the same by a
#      screen that comes late.
#      Nothing of a toy stands between the eyes before it and what must be read or used on it.
#   3. The sounds: files that ship, once each; quieter while the Minder is near; the winding stops with the hand.
#   4. The room for one, begun as a player begins it.
#   5. With a real host and two screens, with no delay and with 200 ms each way.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/test_playthings_view.gd")
const Prop = preload("res://tests/prop_playthings.gd")
const Net = preload("res://tests/test_breakers_view.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const PlayLink = preload("res://client/play_link.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Rules = preload("res://sim/dangers/playthings.gd")
const View = preload("res://client/dangers/playthings_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")

const EYE := 1.65

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

## A toy with its foot at (10, 20), facing +z.
static func _rec(n: Array, state := "idle", since := 0.0) -> Dictionary:
	return {"id": 0, "kind": "playthings", "x": 10.0, "y": 0.0, "z": 20.0, "level": 0, "yaw": 0.0, "state": state, "since": since, "n": n}

static func _base(rec: Dictionary, plan: Variant = null) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup({"plan": plan} if plan != null else {})
	v.update({"r": [rec]}, float(rec["since"]), null, 0.0)
	return v

static func _of(b: DangersView) -> View:
	return b._views[0]

static func _cue(b: DangersView, cue: String, ht: float) -> void:
	_of(b).event({"type": "dangerCue", "id": 0, "kind": "playthings", "cue": cue, "x": 10.0, "y": 0.0, "z": 21.3, "level": 0}, ht)

static func _look(rec: Dictionary, i: int) -> Dictionary:
	var b := Prop._before(rec, i)
	return {"at": Vector3(b[0].x, EYE, b[0].z), "yaw": b[1], "pitch": b[2], "level": 0}

static func _lit(v: View) -> int:
	return v.lamps.filter(func(l: MeshInstance3D) -> bool: return (l.material_override as ShaderMaterial).get_shader_parameter("color") == View.LAMP_ON).size()

# --- 1. the words ----------------------------------------------------------------------------------------------------

func test_what_f_says(t: T) -> void:
	for row: Array in [[[0, 0, 0, 0], {0: "HOLD F  WIND"}], [[1, 0, 0, 0, 4], {1: "F  TURN", 2: "F  TURN", 3: "F  TURN", 4: "F  TURN", 5: "F  DROP"}],
			[[2, 0, 0, 3], {6: "F  LISTEN", 7: "F  PLAY", 8: "F  PLAY", 9: "F  PLAY", 10: "F  PLAY"}]]:
		var rec := _rec(row[0])
		var b := _base(rec)
		for i: int in row[1]:
			t.eq(_of(b).press_of(rec, _look(rec, i)), [row[1][i], i], "aimed at thing %d" % i)
		t.eq(_of(b).press_of(rec, {}), [], "looked away: nothing")
		var done := _rec([row[0][0], 3] + (row[0] as Array).slice(2), "done")
		for i: int in row[1]:
			t.eq(_of(b).press_of(done, _look(done, i)), [], "and nothing at one that is done")
		b.free()
	# Nothing at any of them while this screen's count is on, and all of it again after.
	for row: Array in [[[0, 1, 40, 0], 0], [[1, 0, 0, 0, 4], 5], [[2, 0, 0, 3], 8]]:
		var toy := _rec(row[0])
		var c := _base(toy)
		c.counting = true
		t.eq(_of(c).press_of(toy, _look(toy, row[1])), [], "sort %d: no F while a count is on" % row[0][0])
		c.counting = false
		t.eq(_of(c).press_of(toy, _look(toy, row[1])).size(), 2, "sort %d: and again after" % row[0][0])
		c.free()
	t.check(FileAccess.get_file_as_string("res://client/main.gd").contains("dangers_view.counting = hide_view != null and hide_view.count_phase in [\"hide\", \"seek\"]"), "the game tells the toys of the count, the counting and the search")
	var rec := _rec([0, 1, 40, 0])
	var b := _base(rec)
	_of(b).press_of(rec, _look(rec, 0))
	t.eq(_of(b).press_fill_of(rec, true), 0.4, "the prompt's bar is how far the stage is wound")
	b.free()

func test_f_offers_nothing_through_a_wall(t: T) -> void:
	var offered := 0
	var would := 0
	for k in (6 if t.quick else 40):
		var s := Prop._floor_of("pz5-wall-%d" % k, Prop._ids(8))
		for r in Prop._records(s):
			var b := _base(r, s.plan)
			var v: View = b._views[int(r["id"])]
			for w: Array in Prop.behind_walls(s.plan, r, Prop.Run.solids_in(s)):
				var look := {"at": Vector3(w[0].x, w[0].y + EYE, w[0].z), "yaw": w[1], "pitch": w[2], "level": w[0].level}
				offered += v.press_of(r, look).size()
				would += 1 if look["level"] == r["level"] and View.Rules.aimed(r, look["at"], w[1], w[2], null) >= 0 else 0
			for i in View.Rules.open_things(r):
				var from := Prop._before(r, i, 0.45)
				t.eq(v.press_of(r, {"at": Vector3(from[0].x, from[0].y + EYE, from[0].z), "yaw": from[1], "pitch": from[2], "level": from[0].level}).size(), 2, "thing %d is offered from before it" % i)
			b.free()
	t.eq(offered, 0, "F offers nothing from behind a wall or from the other storey")
	t.check(would > 0, "(and it would, but for the walls: %d)" % would)

## And what the hand is on already the screen goes on offering a hair into a wall's shade, but not to one who comes there.
func test_f_stays_at_an_edge(t: T) -> void:
	var edges := 0
	for k in (10 if t.quick else 40):
		var s := Prop._floor_of("pz5-wall-%d" % k, Prop._ids(8))
		for r in Prop._records(s):
			var b := _base(r, s.plan)
			var v: View = b._views[int(r["id"])]
			for e: Array in Prop.edges_of(s.plan, r):
				var at := View.Rules.thing_at(r, e[0])
				var got: Array[int] = []
				# From where it is offered into the shade, then looking away and back again.
				for eye: Variant in [e[1], e[2], null, e[2]]:
					var look := {}
					if eye != null:
						look = Prop.Reach.looking(eye, at)
						look["at"] = eye
						look["level"] = r["level"]
					got.append(v.press_of(r, look).size())
				edges += 1
				t.eq(got, [2, 2, 0, 0] as Array[int], "%s: thing %d of toy %d at an edge" % [s.seed, e[0], int(r["id"])])
			b.free()
	t.check(edges > 0, "(%d edges)" % edges)

# --- 2. as the host says ------------------------------------------------------------------------------------------------

func test_drawn_as_it_stands(t: T) -> void:
	for sort in 3:
		for done in 4:
			var n: Array = [[0, done, 0, 0], [1, done, 27, 5, 4], [2, done, 0, 4]][sort]
			var b := _base(_rec(n, "done" if done == 3 else "idle"))
			t.eq(_lit(_of(b)), done, "sort %d: a lamp a finished stage" % sort)
			for l: MeshInstance3D in _of(b).lamps.slice(done):
				t.check(l.material_override == _of(b).glass and l.material_override.shader != View._lamp_glow().shader, "sort %d: the others are glass, lit by the room" % sort)
			var size: Vector3 = Rules.SIZE[sort]
			t.check(_of(b).body.mesh.get_aabb().size.x <= size.x + 0.03 and _of(b).body.mesh.get_aabb().end.z <= size.z + 0.1, "sort %d: no larger than what the rules make solid" % sort)
			b.free()
	t.check(View.LAMP_OFF.get_luminance() > 0.5 and View.LAMP_OFF.s < 0.2 and View.LAMP_ON.s > 0.4, "pale glass, and a lit one is coloured")
	# The lamps sit on what holds them: the toy's own model is under each of them.
	for sort in 3:
		var b := _base(_rec([[0, 0, 0, 0], [1, 0, 27, 5, 4], [2, 0, 0, 4]][sort]))
		var solid := _solid(_of(b)).filter(func(row: Array) -> bool: return not _of(b).lamps.has(row[0]))
		for l: MeshInstance3D in _of(b).lamps:
			var hit := _first(solid, l.position, l.position + Vector3(0, -0.5, 0))
			t.check(not hit.is_empty() and float(hit[3]) <= l.mesh.get_aabb().end.y + 0.001, "sort %d: the lamp at %s stands on it (%s)" % [sort, l.position, "nothing under it" if hit.is_empty() else "%.3f" % float(hit[3])])
		b.free()
	# The key goes on round as it is wound, by the same angle on a screen that comes late.
	var rec := _rec([0, 1, 0, 1])
	var b := _base(rec)
	var from := _of(b).key.rotation.z
	rec["n"] = [0, 1, 50, 1]
	for k in 200:
		b.update({"r": [rec]}, 0.02 * k, null, 0.02)
	var late := _base(rec)
	t.check(absf(_of(b).key.rotation.z - View.key_angle(rec)) < 0.01 and _of(b).key.rotation.z < from - 1.0, "the key has turned to where the host says")
	t.check(absf(angle_difference(_of(late).key.rotation.z, _of(b).key.rotation.z)) < 0.01, "and stands so for one who comes late")
	b.free()
	late.free()

## Every shown mesh of a toy as [node, its triangles, toy -> mesh], in the toy's own frame.
static func _solid(v: View) -> Array:
	var out: Array = []
	for n: Node in v.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		out.append([mi, mi.mesh.generate_triangle_mesh(), (v.global_transform.affine_inverse() * mi.global_transform).affine_inverse()])
	return out

## What a look from `eye` toward `to` meets first: [node, where, face, how far], or [] for nothing.
static func _first(solid: Array, eye: Vector3, to: Vector3) -> Array:
	var best: Array = []
	for row: Array in solid:
		var into: Transform3D = row[2]
		var dir := (to - eye).normalized()
		var hit: Dictionary = (row[1] as TriangleMesh).intersect_ray(into * eye, (into.basis * dir).normalized())
		if hit.is_empty():
			continue
		var at: Vector3 = into.affine_inverse() * (hit["position"] as Vector3)
		var far := (at - eye).dot(dir)
		if far > 0.0 and (best.is_empty() or far < float(best[3])):
			best = [row[0], at, int(hit["face_index"]), far]
	return best

## In 100, how much of `points` is seen from `eye`: the first thing met is `of`, or lies no nearer than SEEN_SLACK.
const SEEN_SLACK := 0.012
static func _seen(solid: Array, eye: Vector3, points: Array, of: Node) -> int:
	var n := 0
	for p: Vector3 in points:
		var hit := _first(solid, eye, p)
		if hit.is_empty() or hit[0] == of or of.is_ancestor_of(hit[0]) or float(hit[3]) > eye.distance_to(p) - SEEN_SLACK:
			n += 1
	return roundi(100.0 * n / points.size())

func test_nothing_stands_before_what_is_read(t: T) -> void:
	for sort in 3:
		for turn in (4 if sort == 1 else 1):
			var n: Array = [[0, 1, 30, 0], [1, 1, [0, 85, 170, 255][turn], 5 * turn, turn], [2, 1, 2, 4]][sort]
			var b := _base(_rec(n))
			var v := _of(b)
			var solid := _solid(v)
			# [what, its node, the points of it that must be seen, how much of them (in 100)]
			var want: Array = []
			for i in 3:
				want.append(["lamp %d" % i, v.lamps[i], [v.lamps[i].position + Vector3(0, 0.02, 0.03)], 100])
			match sort:
				0:
					var bow: Array = []
					for k in 12:
						bow.append(v.key.position + Vector3(0.18 * cos(TAU * k / 12.0), 0.07 * sin(TAU * k / 12.0), 0.10).rotated(Vector3.BACK, v.key.rotation.z))
					want.append(["the key", v.key, bow, 90])
				1:
					for j in 4:
						var bend: Array = []
						for k in range(1, 6):
							var a := PI * 0.5 * k / 6.0
							bend.append(v.pieces[j].position + Vector3(View.PIECE_R * (1.0 - cos(a)), View.PIECE_R * (1.0 - sin(a)), 0.012).rotated(Vector3.BACK, v.pieces[j].rotation.z))
						want.append(["piece %d's run" % j, v.pieces[j], bend, 80])
					var line: Array = []
					for pts: PackedVector2Array in View.track(int(n[3])):
						for k in 9:
							var p := View._along(pts, k / 8.0)
							line.append(Vector3(p.x, p.y, View.RAIL_Z + 0.022))
					want.append(["the rails", v.rails, line, 75])
					want.append(["the ball", v.ball, [v.ball.position + Vector3(0, 0.02, 0.02)], 100])
					want.append(["the lever", v.lever.get_child(0), [v.lever.transform * Vector3(0, 0.19, 0.08)], 100])
					want.append(["the bell", v.body, [Vector3(0.05, 0.30, 0.29)], 100])
				2:
					for i in 4:
						var top: Array = []
						for z: float in [-0.12, -0.04, 0.04, 0.12]:
							top.append(v.bars[i].position + Vector3(0.06, 0.03, z * View.BAR_LONG[i]))
						want.append(["bar %d" % i, v.bars[i], top, 100])
					for i in 4:
						want.append(["stud %d" % i, v.studs[i], [v.studs[i].position + Vector3(0, 0.015, 0.012)], 100])
					want.append(["the tune's key", v.listen, [v.listen.position + Vector3(0.04, 0, 0.05), v.listen.position + Vector3(-0.04, 0, 0.05)], 50])
			for across: float in [-0.5, 0.0, 0.5]:
				for off: float in [1.0, 1.6]:
					var eye := Vector3(across, EYE, float(Rules.SIZE[sort].z) + off)
					for w: Array in want:
						var got := _seen(solid, eye, w[2], w[1])
						t.check(got >= int(w[3]), "sort %d, turn %d, from %s: %s is seen (%d in 100)" % [sort, turn, eye, w[0], got])
			b.free()

func test_the_track_is_the_rules(t: T) -> void:
	# A piece drawn at its turn joins the two sides the rules say it does, and the rails meet it there.
	for layout in 16:
		var track := View.track(layout)
		t.eq(track.size(), 5, "layout %d: a rail to each piece and one to the bell" % layout)
		for j in 4:
			var way := Rules.right_way(layout, j)
			var open: Array = []
			for side: Vector2 in [Vector2(0, 1), Vector2(1, 0)]:
				open.append(View._mid(j) + side.rotated(View.piece_angle(way)) * View.PIECE_R)
			var into: Vector2 = (track[j] as PackedVector2Array)[-1]
			var out: Vector2 = (track[j + 1] as PackedVector2Array)[0]
			t.check((into.distance_to(open[0]) < 0.001 and out.distance_to(open[1]) < 0.001) or (into.distance_to(open[1]) < 0.001 and out.distance_to(open[0]) < 0.001),
				"layout %d, piece %d: turned right, its run begins and ends on the rails" % [layout, j])
		for to in 5:
			var secs := Rules.run_time(to)
			var last := View.ball_at(layout, to, 0.0)
			for k in range(1, 201):
				var now := View.ball_at(layout, to, secs * k / 200.0)
				t.check(now.distance_to(last) < 0.09, "layout %d, to %d: the ball never jumps (%.3f)" % [layout, to, now.distance_to(last)])
				t.check(now.y <= last.y + 0.075, "nor climbs")
				last = now
			t.check(last.distance_to(View.BELL) < 0.01 if to == 4 else absf(last.y - View.TRAY_Y) < 0.01, "layout %d, to %d: it ends on the bell or in the tray" % [layout, to])
			if to < 4:
				t.check(absf(last.x - View._mid(to).x) < 0.25, "under the piece it fell out at")
	var rec := _rec([1, 0, 27, 5, 2], "run", 10.0)
	var b := _base(rec)
	for j in 4:
		t.check(absf(angle_difference(_of(b).pieces[j].rotation.z, View.piece_angle(Rules.piece(27, j)))) < 0.01, "piece %d stands as the host says" % j)
	b.update({"r": [rec]}, 10.9, null, 0.02)
	var want := View.ball_at(5, 2, 0.9)
	t.check(Vector2(_of(b).ball.position.x, _of(b).ball.position.y).distance_to(want) < 0.001, "and the ball is where the host's clock has it")
	b.free()

func test_the_chimes_light_as_they_sound(t: T) -> void:
	var rec := _rec([2, 1, 2, 4], "tune")
	var b := _base(rec)
	var v := _of(b)
	t.eq([v.studs.filter(func(s: MeshInstance3D) -> bool: return s.visible).size(), v.studs.filter(func(s: MeshInstance3D) -> bool: return s.visible and (s.material_override as ShaderMaterial).get_shader_parameter("color") == View.LAMP_ON).size()],
		[4, 2], "a stud a note, lit as they are played back")
	for i in 4:
		_cue(b, "note%d" % i, 5.0 + i)
		b.update({"r": [rec]}, 5.1 + i, null, 0.02)
		t.eq(v.bars.map(func(n: Node3D) -> bool: return (n as MeshInstance3D).material_overlay != null), range(4).map(func(k: int) -> bool: return k == i), "bar %d lights, and no other" % i)
		b.update({"r": [rec]}, 5.1 + View.LIT + i, null, 0.02)
		t.check((v.bars[i] as MeshInstance3D).material_overlay == null, "and goes out")
	# Painted, whether the bar is a model of the lead's or the stand-in: the shader paints a model only where it is marked.
	for i in 4:
		var bar := v.bars[i] as MeshInstance3D
		var m := bar.material_override as ShaderMaterial
		if float(m.get_shader_parameter("mode")) > 4.5:
			var marks: Variant = bar.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			t.check(marks != null and not (marks as PackedColorArray).is_empty() and Array(marks as PackedColorArray).all(func(c: Color) -> bool: return c.r < 0.5), "bar %d takes its colour" % i)
			t.eq(m.get_shader_parameter("col_a"), View.BAR_COLOURS[i], "bar %d: its own" % i)
	t.check(v.bars[0].scale.z > v.bars[1].scale.z and v.bars[1].scale.z > v.bars[2].scale.z and v.bars[2].scale.z > v.bars[3].scale.z, "four lengths")
	var tones: Array = []
	for i in 4:
		tones.append(float(View.SOUNDS["note%d" % i][3]))
	t.check(tones[0] < tones[1] and tones[1] < tones[2] and tones[2] < tones[3], "the longer the lower")
	b.free()

## What is looked at is a little brighter; a bar less than anything else, and not while the tune plays: that light is the tune's.
func test_what_is_aimed_at_is_brighter(t: T) -> void:
	var rec := _rec([2, 1, 0, 4])
	var b := _base(rec)
	var v := _of(b)
	var light := func(n: Node3D) -> float: return float(((n as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("self_light"))
	t.check(absf(light.call(v.listen) - View.KNOB) < 1e-6 and View.KNOB > View.PLAIN, "the knob that plays the tune is brighter than the bars by itself")
	v.press_of(rec, _look(rec, Rules.BAR + 1))
	t.check(light.call(v.bars[1]) > View.PLAIN and light.call(v.bars[1]) < View.AIMED - 0.2 and absf(light.call(v.bars[0]) - View.PLAIN) < 1e-6, "a bar, a little")
	rec["state"] = "tune"
	v.press_of(rec, _look(rec, Rules.BAR + 1))
	t.eq(light.call(v.bars[1]), View.PLAIN, "and not while the tune plays")
	rec["state"] = "idle"
	v.press_of(rec, _look(rec, Rules.LISTEN))
	t.check(light.call(v.listen) > View.KNOB and absf(light.call(v.bars[1]) - View.PLAIN) < 1e-6, "the knob more than that")
	v.press_of(rec, {})
	t.check(absf(light.call(v.listen) - View.KNOB) < 1e-6, "and back")
	var knob: Vector3 = v.listen.mesh.get_aabb().size * v.listen.scale
	t.check(minf(knob.x, knob.y) >= 0.19, "as big as a hand (%s)" % knob)
	b.free()

# --- 3. the sounds -------------------------------------------------------------------------------------------------------

func test_the_sounds(t: T) -> void:
	for cue: String in View.SOUNDS:
		t.check(ResourceLoader.exists("res://assets/sfx/" + str(View.SOUNDS[cue][0])), "%s: its file ships" % cue)
	for cue: String in ["lever", "turn", "clatter", "bell", "note0", "note1", "note2", "note3", "wrong", "stage", "done"]:
		var b := _base(_rec([0, 0, 0, 0]))
		_cue(b, cue, 1.0)
		t.eq(_players(_of(b)).size(), 1, "%s: heard, once" % cue)
		b.free()
	# Near the Minder a toy is quieter, what plays already and what begins; and as loud as ever once it is off.
	var at := Vector3(10.0, 1.0, 20.35)
	t.eq([View.quiet_for(at, null), View.quiet_for(at, {"x": 10.0, "y": 0.0, "z": 26.0}), View.quiet_for(at, {"x": 10.0, "y": 0.0, "z": 45.0})], [0.0, View.QUIET_DB, 0.0], "within 8 m, and not beyond")
	t.eq(View.quiet_for(at, {"x": 10.0, "y": Move.LEVEL_HEIGHT, "z": 21.0}), 0.0, "nor for one on the storey above")
	var rec := _rec([0, 0, 10, 1])
	var b := _base(rec)
	var v := _of(b)
	t.check(v.winding != null, "a hand on the key is heard")
	var full := v.winding.volume_db
	b.resident = {"x": 10.0, "y": 0.0, "z": 25.0, "level": 0}
	for k in 30:
		b.update({"r": [rec]}, 0.02 * k, null, 0.02)
	t.check(absf(v.winding.volume_db - (full - View.QUIET_DB)) < 0.01, "with the Minder there, %s dB quieter" % View.QUIET_DB)
	_cue(b, "stage", 1.0)
	b.resident = null
	for k in 30:
		b.update({"r": [rec]}, 1.0 + 0.02 * k, null, 0.02)
	t.check(absf(v.winding.volume_db - full) < 0.01, "and back")
	rec["n"] = [0, 0, 12, 0]
	b.update({"r": [rec]}, 2.0, null, 0.02)
	t.check(v.winding == null, "let go, it is still")
	b.free()

static func _players(v: View) -> Array:
	return v.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D and not n.is_queued_for_deletion())

# --- 4. as a player begins ----------------------------------------------------------------------------------------------

func test_the_room_for_one(t: T) -> void:
	var saved := Session.deck
	for full: bool in [true, false]:
		Session.deck = Places.FULL if full else Places.CLINIC_ONLY
		var room := LocalRoom.new()
		room.open_local("playthings-alone", "ANA", false)
		room.start_run()
		t.eq(room.rules.dangers.has(&"playthings"), full, "a game alone has them, with the %s deck" % ("full" if full else "first"))
		room.leave()
	# The Playroom of the owner's floor picker, the same way.
	Session.deck = Places.FULL
	var there := LocalRoom.new()
	there.open_local("playthings-alone", "ANA", false)
	t.check(there.start_playtest(Prop.DEPTH), "(the Playroom can be picked)")
	for k in 4:
		there.poll(there.room_time() + 0.05 * k)
	t.eq(Prop._records(there.host.state).size(), 3, "and three stand in the Playroom of one alone")
	there.leave()
	Session.deck = saved

# --- 5. over the network ------------------------------------------------------------------------------------------------

class Rig:
	const DT := 1.0 / 60.0
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var screens := {}
	var held := {}
	var cues := {}
	var now := 0.0

	func _init(seed: String, delay: float) -> void:
		rules = Prop._rules(true, false)
		net = Transport.MemoryNetwork.new(seed, Transport.LinkConfig.make(delay))
		var roster: Array[String] = ["ann", "bob"]
		host = Host.new(net.connect_peer("host"), seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), [])
		for p in host.state.players:
			host.place_player(p.id, p.body)
		for id in roster:
			join(id)

	func join(id: String) -> Net.Screen:
		var c := Client.new(net.connect_peer(id), "host", id, now, Session.INTERP_DELAY, Session.INPUT_INTERVAL)
		c.floor_deck = rules.deck
		var s := Net.Screen.new()
		s.id = id
		s.link = PlayLink.new(Net.Seat.new(c, id), false)
		s.view = DangersView.new()
		Me._tree().root.add_child(s.view)
		s.view.setup({})
		screens[id] = s
		cues[id] = []
		return s

	func frame() -> void:
		now += DT
		net.now = now
		host.update(now)
		for s: Net.Screen in screens.values():
			var got: Variant = s.link.step(now, {"dt": DT, "f": 0.0, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0, "use": held.has(s.id), "invOp": s.op, "invArg": s.arg})
			s.op = ""
			s.arg = null
			s.view.me = s.id
			s.view.update(s.block(), s.client().clock.host_time(now), null, DT)
			var evs: Array = (got as Dictionary).get("events", []) if got is Dictionary else []
			s.view.on_events(evs)
			for e: Variant in evs:
				if e is Dictionary and str(e.get("type", "")) == "dangerCue":
					cues[s.id].append(str(e["cue"]))

	func settle(secs: float) -> void:
		for _i in ceili(secs / DT):
			frame()

	func f(id: String, i: int, secs := 0.1) -> void:
		screens[id].op = "lock"
		screens[id].arg = i
		held[id] = true
		settle(secs)
		held.erase(id)

	func rec(sort: int) -> Dictionary:
		return Prop._records(host.state).filter(func(r: Dictionary) -> bool: return int(r["n"][0]) == sort)[0]

	func to(id: String, sort: int, i: int, far: float) -> void:
		var b := Prop._before(rec(sort), i)
		host.place_player(id, b[0])
		screens[id].yaw = b[1]
		settle(0.4 + far)

	## The toy as a screen has it.
	func seen(id: String, sort: int) -> Dictionary:
		for r: Dictionary in ((screens[id] as Net.Screen).block() as Dictionary)["r"]:
			if str(r["kind"]) == "playthings" and int(r["n"][0]) == sort:
				return r
		return {}

	func close() -> void:
		for s: Net.Screen in screens.values():
			s.view.free()

func test_over_the_network(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	for delay: float in [0.0, 0.2]:
		var tag := "%d ms each way" % roundi(delay * 1000.0)
		var far := 0.4 + 2.0 * delay
		var rig := Rig.new("pz5-7", delay)
		rig.settle(1.5)
		# Ann winds and lets go; bob goes on, and leaves with a hand on the key.
		rig.to("ann", 0, 0, far)
		rig.f("ann", 0, 3.0)
		rig.settle(far)
		var half := int(rig.rec(0)["n"][2])
		t.check(absf(half - 300.0 / Rules.STAGE) <= 7.0 and int(rig.rec(0)["n"][3]) == 0, "%s: ann winds 3 s and lets go (%d in 100)" % [tag, half])
		t.eq([int(rig.seen("bob", 0)["n"][2]), int(rig.seen("ann", 0)["n"][2])], [half, half], "%s: both screens have it so" % tag)
		rig.to("bob", 0, 0, far)
		rig.screens["bob"].op = "lock"
		rig.screens["bob"].arg = 0
		rig.held["bob"] = true
		rig.settle(1.0 + delay)
		t.eq(int(rig.rec(0)["n"][3]), 1, "%s: (bob's hand is on it)" % tag)
		rig.net.disconnect_peer("bob")
		rig.screens["bob"].view.free()
		rig.screens.erase("bob")
		rig.settle(6.0 + far)
		var left := int(rig.rec(0)["n"][2])
		t.check(int(rig.rec(0)["n"][3]) == 0 and int(rig.rec(0)["n"][1]) == 0 and left > half, "%s: bob leaves, and it stops where it was (%d)" % [tag, left])
		# The chimes: the first note right, then one who joins finds all of it as it stands.
		var tune: Array = rig.rec(2)["k"]["tunes"][0]
		rig.to("ann", 2, Rules.BAR + int(tune[0]), far)
		rig.f("ann", Rules.BAR + int(tune[0]))
		rig.settle(far)
		t.check((rig.cues["ann"] as Array).has("note%d" % int(tune[0])), "%s: the bar sounds" % tag)
		rig.join("cy")
		rig.settle(1.5 + far)
		t.eq([int(rig.seen("cy", 0)["n"][2]), int(rig.seen("cy", 2)["n"][2])], [left, 1], "%s: one who joins now sees both toys as they stand" % tag)
		# (Who joins a floor under way watches it, by the game's own rule: ann goes on, and it is theirs to see.)
		rig.to("ann", 2, Rules.BAR + int(tune[1]), far)
		rig.f("ann", Rules.BAR + int(tune[1]))
		rig.settle(far)
		rig.to("ann", 2, Rules.BAR + int(tune[2]), far)
		rig.f("ann", Rules.BAR + int(tune[2]))
		rig.settle(far)
		t.eq([int(rig.rec(2)["n"][1]), int(rig.seen("cy", 2)["n"][1])], [1, 1], "%s: the stage is finished, and the one who only watches sees it" % tag)
		# (No resident here, so no floor's amount; tests/prop_playthings.gd has that.)
		t.check(preload("res://sim/instrument.gd").member(rig.host.state.crew, "ann").tape.total > 0.0, "%s: and it is on ann's tape" % tag)
		rig.close()
	Session.deck = original
