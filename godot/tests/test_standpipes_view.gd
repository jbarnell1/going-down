# PZ3, the standpipes on screen (client/dangers/standpipes_view.gd; its part of client/dangers/dangers_view.gd) and over
# the network.
#   1. The signs without words: the drawing on the lid, each note's own water, the notes a fifth apart and more, how loud;
#      the whistle heard across the garden, the knock that says where a shut pipe is, the water that says which are open.
#   2. The aim: what F says and does at each pipe, the chest and the finds. Two prompts at once at the most.
#   3. Drawn as the host says, and the same by a screen that comes late.
#   4. With a real host and two screens, with no delay and with 200 ms each way; with it off nothing is sent.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/test_standpipes_view.gd")
const Prop = preload("res://tests/prop_standpipes.gd")
const LockProp = preload("res://tests/prop_lens_lock.gd")
const Net = preload("res://tests/test_breakers_view.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const Protocol = preload("res://net/protocol.gd")
const Places = preload("res://sim/places.gd")
const PlayLink = preload("res://client/play_link.gd")
const Dangers = preload("res://sim/dangers.gd")
const Rules = preload("res://sim/dangers/standpipes.gd")
const View = preload("res://client/dangers/standpipes_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const Roost = preload("res://tests/test_danger_roost.gd")
const Sfx = preload("res://client/sfx.gd")
const LocalRoom = preload("res://net/local_room.gd")

## The three notes (Hz), as assets_src/sfx/dangers/standpipes.mjs makes them.
const HZ: Array[float] = [174.6, 293.7, 493.9]

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

## Pipes in cells of their own, the chest at (30, 45) facing +z; `v`: the valves' digits, first pipe first.
static func _rec(state := &"shut", v: Array = [0, 0, 0], taken := 0, since := 0.0) -> Dictionary:
	return {"id": 0, "kind": "standpipes", "x": 30.0, "y": 0.0, "z": 45.0, "level": 0, "yaw": 0.0, "state": String(state), "since": since,
		"n": [(5 * 34 + 5) * 4, (9 * 34 + 12) * 4 + 1, (20 * 34 + 8) * 4 + 2, v[0] + 5 * v[1] + 25 * v[2], taken, 0]}

static func _base(rec: Dictionary, ctx := {}) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup(ctx)
	v.update({"r": [rec]}, float(rec["since"]), null, 0.0)
	return v

static func _cue(b: DangersView, rec: Dictionary, cue: String, i: int, ht: float) -> void:
	var at := Rules.pipe_at(int(rec["n"][i])) if i >= 0 else Vector3(rec["x"], 0, rec["z"])
	(b._views[0] as View).event({"type": "dangerCue", "id": 0, "kind": "standpipes", "cue": cue, "x": at.x, "y": 0.0, "z": at.z, "level": 0}, ht)

## What is heard once, and what goes on and on.
static func _heard(v: View) -> Array:
	return v.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D and not _loops(n))

static func _running(v: View) -> Array:
	return v.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D and _loops(n) and not n.is_queued_for_deletion())

static func _loops(p: AudioStreamPlayer3D) -> bool:
	return p.stream is AudioStreamOggVorbis and (p.stream as AudioStreamOggVorbis).loop

## How loud a player is `far` metres off (dB on its file), as the engine reckons it: its volume and the distance, at most
## max_db, then the fade to nothing at max_distance.
static func _at_far(p: AudioStreamPlayer3D, far: float) -> float:
	return minf(p.volume_db + linear_to_db(p.unit_size / far), p.max_db) + linear_to_db(maxf(0.0, 1.0 - far / p.max_distance))

# --- 1. the signs ---------------------------------------------------------------------------------------------------

func test_the_lid_says_the_order(t: T) -> void:
	var img := View.sign_image()
	# Rows of the picture: how much is scratched across the pipes' band, left to right, in three pieces of falling width.
	var y := int((View.BAR_TOP + View.BAR_LONG * 0.25) * View.SIGN_PX)
	var wide: Array[int] = []
	var x := 0
	while x < int(0.5 * View.SIGN_PX):
		var run := 0
		while x + run < img.get_width() and img.get_pixel(x + run, y).a > 0.5:
			run += 1
		if run > 0:
			wide.append(run)
		x += run + 1
	t.check(wide.size() == 3 and wide[0] > wide[1] * 1.5 and wide[1] > wide[2] * 1.5, "three pipes side by side, thick, middle, thin (%s)" % str(wide))
	# Under each its water: drops with gaps, one run without, many small dots.
	var under := func(a: float, b: float) -> Array:
		var blobs := 0
		var was := false
		var most := 0
		for row in range(int((View.BAR_TOP + View.BAR_LONG + 0.013) * View.SIGN_PX), img.get_height()):
			var on := 0
			for c in range(int(a * View.SIGN_PX), int(b * View.SIGN_PX)):
				on += 1 if img.get_pixel(c, row).a > 0.5 else 0
			if on > 0 and not was:
				blobs += 1
			was = on > 0
			most = maxi(most, on)
		return [blobs, most]
	t.eq((under.call(0.03, 0.15) as Array)[0], 3, "heavy drops, one after another, under the thick one")
	var thin: Array = under.call(0.22, 0.32)
	t.check(thin[0] == 1 and thin[1] <= 5, "one thin run under the middle one")
	t.check(int((under.call(0.36, 0.52) as Array)[0]) >= 3, "a spray under the thin one")
	# It lies on the lid the right way up for who stands before the chest, its strips on its pipes, dull until a valve opens.
	var b := _base(_rec())
	var v: View = b._views[0]
	t.check(v.bars[0].global_position.x < v.bars[1].global_position.x and v.bars[1].global_position.x < v.bars[2].global_position.x, "thick to thin from their left to their right")
	t.check(absf(v.bars[0].global_position.y - Rules.TALL) < 0.01 and v.bars[0].global_position.z > 45.0 and v.bars[0].global_position.z < 45.5, "on the lid")
	var lit := func() -> Array: return v.bars.map(func(m: MeshInstance3D) -> bool: return float((m.material_override as ShaderMaterial).get_shader_parameter("emit")) > 0.0)
	for row: Array in [[_rec(), [false, false, false]], [_rec(&"one", [0, 1, 0]), [true, false, false]], [_rec(&"two", [2, 1, 0]), [true, true, false]], [_rec(&"free", [2, 1, 3]), [true, true, true]], [_rec(&"shriek"), [false, false, false]]]:
		b.update({"r": [row[0]]}, 1.0, null, 0.016)
		t.eq(lit.call(), row[1], "%s: as many strips lit as valves are open, from the thick one" % row[0]["state"])
	b.free()

func test_each_note_has_its_own_water(t: T) -> void:
	var rec := _rec()
	var b := _base(rec)
	var v: View = b._views[0]
	t.check(v.pipes.all(func(p: Node3D) -> bool: return (p as MeshInstance3D).mesh == (v.pipes[0] as MeshInstance3D).mesh) and v.looks == ([-1, -1, -1] as Array[int]), "three pipes alike, dry")
	var shapes := {}
	for k in 3:
		_cue(b, rec, String(Rules.NOTES[k]), 1, 10.0 * k)
		b.update({"r": [rec]}, 10.0 * k + 0.3, null, 0.016)
		t.eq(v.looks, [-1, k, -1] as Array[int], "%s: seen at the pipe that was tried and at no other" % Rules.NOTES[k])
		t.check(v.waters[1].visible and v.waters[1].mesh != null, "and drawn")
		shapes[v.waters[1].mesh.get_aabb().size.snapped(Vector3.ONE * 0.01)] = true
		b.update({"r": [rec]}, 10.0 * k + View.SHOW + 0.1, null, 0.016)
		t.check(not v.waters[1].visible, "then dry again")
	t.eq(shapes.size(), 3, "three different looks")
	# Drops fall; the run hangs; the spray spreads.
	t.check(View._water(2).get_aabb().size.x > 0.3 and View._water(1).get_aabb().size.x < 0.03 and View._water(0).get_aabb().size.x < 0.08, "a spray is wide, a run and drops are not")
	t.check(View._water(1).get_aabb().size.y > 0.5 and _pieces(View._water(1)) == 1, "a run is one long piece")
	# As on the lid: three drops one over the other, clear of each other, and three at every moment as they fall.
	t.eq(_pieces(View._water(0)), 3, "three drops one over the other")
	var drops := _base(rec)
	var dv: View = drops._views[0]
	_cue(drops, rec, "low", 1, 0.0)
	var tops: Array[float] = []
	for k in 60:
		drops.update({"r": [rec]}, 0.01 + k * 0.03, null, 0.03)
		tops.append(dv.waters[1].position.y)
	t.check(tops.min() > View.MOUTH.y - View.DROP_APART and tops.max() <= View.MOUTH.y and tops.max() - tops.min() > View.DROP_APART * 0.8, "each falls to the next one's place, over and over (%.2f to %.2f)" % [tops.min(), tops.max()])
	t.check(tops.min() + View._water(0).get_aabb().position.y > 0.0, "and none through the floor")
	drops.free()
	# An open valve keeps its water; a wrong one makes all three spit alike.
	b.update({"r": [_rec(&"two", [2, 1, 0], 0, 50.0)]}, 60.0, null, 0.016)
	t.eq(v.looks, [1, 0, -1] as Array[int], "open valves run, each with its own look")
	# Open is told from tested: the same look, twice as thick.
	t.eq(v.full, [true, true, false] as Array[bool], "full")
	for look in 3:
		t.check(_skin(View._water(look, true)) > 1.7 * _skin(View._water(look)), "look %d: an open pipe's water is about twice as thick as a tested one's (%.1f times)" % [look, _skin(View._water(look, true)) / _skin(View._water(look))])
	t.check(v.waters[0].mesh == View._water(1, true) and v.waters[1].mesh == View._water(0, true), "and so it is drawn")
	_cue(b, rec, "high", 2, 60.0)
	b.update({"r": [_rec(&"two", [2, 1, 0], 0, 50.0)]}, 60.3, null, 0.016)
	t.check(v.waters[2].mesh == View._water(2) and not v.full[2], "a test beside them is as thin as ever")
	# Only an open one is heard running, for a few metres, and it stops when it is shut.
	t.eq(_running(v).size(), 2, "two open pipes are heard running")
	for p: AudioStreamPlayer3D in _running(v):
		t.check(p.stream == View._sound("run") and _at_far(p, 1.0) > -6.0 and p.max_distance <= 9.0, "soft, for a few metres")
	b.update({"r": [_rec(&"shriek", [0, 0, 0], 0, 60.0)]}, 60.5, null, 0.016)
	t.eq(v.looks, [3, 3, 3] as Array[int], "a wrong valve: all three spit alike")
	t.eq(_running(v).size(), 0, "and none runs")
	b.update({"r": [_rec(&"shriek", [0, 4, 0], 0, 60.0)]}, 60.0 + Rules.SHRIEK + 1.0, null, 0.016)
	t.eq(v.looks, [-1, -1, -1] as Array[int], "jammed after it they are dry, not spitting")
	_cue(b, rec, "low", 0, 64.0)
	b.update({"r": [_rec(&"shriek", [0, 0, 0], 0, 60.0)]}, 64.3, null, 0.016)
	t.eq(v.looks, [0, -1, -1] as Array[int], "and a test shows its water")
	b.update({"r": [_rec(&"shut", [0, 0, 0], 0, 75.0)]}, 75.1, null, 0.016)
	t.eq(v.looks, [-1, -1, -1] as Array[int], "and are dry")
	b.free()

## How many pieces of a mesh hang one over the other with air between.
static func _pieces(m: Mesh) -> int:
	var faces := m.get_faces()
	var spans: Array[Vector2] = []
	for i in range(0, faces.size(), 3):
		spans.append(Vector2(minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y)), maxf(faces[i].y, maxf(faces[i + 1].y, faces[i + 2].y))))
	spans.sort()
	var n := 0
	var top := -INF
	for s in spans:
		if s.x > top + 0.03:
			n += 1
		top = maxf(top, s.y)
	return n

## The area of a mesh's skin: for rods as long as each other it goes as their thickness.
static func _skin(m: Mesh) -> float:
	var f := m.get_faces()
	var area := 0.0
	for i in range(0, f.size(), 3):
		area += (f[i + 1] - f[i]).cross(f[i + 2] - f[i]).length() * 0.5
	return area

## The whistle and the shriek call the Groundskeeper from anywhere in the garden, so the crew hears them there too: from
## behind the thicket forty metres off, with the distance, the fade and the walls' part all counted.
func test_the_whistle_carries_across_the_garden(t: T) -> void:
	var s := Prop._floor_of("pz3-7", ["standpipes"])
	var rec: Dictionary = Dangers.block(s)["r"][0]
	var b := _base(rec, {"plan": s.plan})
	var v: View = b._views[0]
	var ear := Camera3D.new()
	_tree().root.add_child(ear)
	ear.current = true
	var tried := 0
	for i in 3:
		var at := Rules.pipe_at(int(rec["n"][i]))
		var stood := Vector3.INF
		for c in s.plan.width * s.plan.height:
			var p := Vector3(c % s.plan.width * 2.0 + 1.0, 1.65, c / s.plan.width * 2.0 + 1.0)
			var far := Vector2(p.x - at.x, p.z - at.z).length()
			if far > 38.0 and far < 41.0 and Floor.is_walkable(s.plan, 0, c % s.plan.width, c / s.plan.width) and View.through_wall(s.plan, p, v._mouth(i)):
				stood = p
				break
		if not stood.is_finite():
			continue
		tried += 1
		ear.global_position = stood
		for cue: String in ["whistle_low", "shriek", "low"]:
			var before := _heard(v)
			_cue(b, rec, cue, i, 1.0)
			var p: AudioStreamPlayer3D = _heard(v).filter(func(n: Node) -> bool: return not before.has(n))[0]
			var far := p.global_position.distance_to(stood)
			var loud := float(KindView.measure(Roost.as_wav(p.stream))["loud_db"]) + _at_far(p, far)
			if cue == "low":
				t.check(p.max_distance < far and bool(p.get_meta(&"muffled")), "(a test is not heard there, and the thicket muffles it)")
				continue
			t.check(loud > -40.0, "%s at pipe %d: %.1f dBFS at %.0f m, behind the thicket" % [cue, i, loud, far])
			t.check(p.attenuation_filter_cutoff_hz >= KindView.CLEAR_CUTOFF_HZ and not bool(p.get_meta(&"muffled")), "%s: and not muffled" % cue)
			t.check(_at_far(p, 1.0) <= 0.0 and p.volume_db <= Sfx.BASE_DB and p.max_db <= 0.0, "%s: beside the pipe never over its file" % cue)
			t.check(p.max_distance >= 100.0, "%s: heard from corner to corner" % cue)
	t.check(tried >= 2, "(%d pipes were listened to)" % tried)
	ear.free()
	b.free()

## A shut pipe knocks: one sound for all three, three to five seconds apart, never two at once, and the same whatever its
## note. It says where a pipe is and no more, and an open one has its water instead.
func test_a_shut_pipe_knocks(t: T) -> void:
	var b := _base(_rec())
	var v: View = b._views[0]
	var when: Array = [[], [], []]
	var all: Array[float] = []
	var knocks := func(rec: Dictionary, from: float, to: float) -> void:
		var ht := from
		while ht < to:
			var before := _heard(v)
			b.update({"r": [rec]}, ht, null, 0.05)
			for p: AudioStreamPlayer3D in _heard(v):
				if before.has(p):
					continue
				t.check(p.stream == View._sound("knock"), "a knock and nothing else")
				t.check(_at_far(p, 5.0) > -12.0 and _at_far(p, 9.0) < -22.0, "clear at five metres (%.0f dB), gone by nine (%.0f)" % [_at_far(p, 5.0), _at_far(p, 9.0)])
				var at: int = range(3).filter(func(i: int) -> bool: return v._mouth(i).distance_to(p.global_position) < 0.01)[0]
				(when[at] as Array).append(ht)
				all.append(ht)
				t.check(not v.waters[at].visible, "and no water with it")
			ht += 0.05
	knocks.call(_rec(), 100.0, 190.0)
	for i in 3:
		var gaps: Array = range(1, when[i].size()).map(func(k: int) -> float: return when[i][k] - when[i][k - 1])
		t.check(gaps.size() >= 18 and gaps.min() > 2.94 and gaps.max() < 5.06 and gaps.max() - gaps.min() > 0.3, "pipe %d: 3 to 5 s apart, not always alike (%s)" % [i, str(gaps.map(func(g: float) -> float: return snappedf(g, 0.1)))])
	t.check(range(1, all.size()).all(func(k: int) -> bool: return all[k] - all[k - 1] > 0.2), "out of step with each other")
	# The first pipe open: it knocks no more, the others do. A late screen is not told of knocks that are over.
	for w: Array in when:
		w.clear()
	knocks.call(_rec(&"one", [1, 0, 0], 0, 190.0), 190.0, 220.0)
	t.check(when[0].is_empty() and when[1].size() >= 6 and when[2].size() >= 6, "open, it stops (%s)" % str(when.map(func(w: Array) -> int: return w.size())))
	b.free()

func test_the_sounds(t: T) -> void:
	for k in 2:
		t.check(HZ[k + 1] / HZ[k] >= 1.5, "a fifth or more from one note to the next (%.2f)" % (HZ[k + 1] / HZ[k]))
	for key in View.KEYS:
		var w := Roost.as_wav(View._sound(key))
		t.eq((View._sound(key) as AudioStreamOggVorbis).loop, key == "run", "%s: only running water goes on" % key)
		var m := KindView.measure(w)
		t.check(KindView.in_band(m, &"effect"), "%s: peak %.1f dBFS, loudness %.1f dBFS, %d clipped" % [key, float(m["peak_db"]), float(m["loud_db"]), int(m["clipped"])])
		t.check(float(m["loud_db"]) <= -16.1 - 3.0, "%s: at its strongest it is under the voice (%.1f dB)" % [key, float(m["loud_db"]) + 16.1])
	# The pitch that is heard is the pitch that is meant: at each note its own frequency is the strongest of the three.
	for prefix: String in ["", "whistle_"]:
		for k in 3:
			var w := Roost.as_wav(View._sound(prefix + String(Rules.NOTES[k])))
			var strong: Array = HZ.map(func(hz: float) -> float: return _at_hz(w, hz))
			t.eq(strong.find(strong.max()), k, "%s%s sounds its own note" % [prefix, Rules.NOTES[k]])
	t.check(Rules.HOLD >= View._sound("low").get_length(), "who keeps F down to hear a note out has not opened the valve by it (%.1f s)" % Rules.HOLD)
	t.check(View._sound("whistle_low").get_length() >= 2.0 and View._sound("low").get_length() < 1.5, "a whistle is long, a note is short")
	var rec := _rec()
	var b := _base(rec)
	var v: View = b._views[0]
	_cue(b, rec, "middle", 2, 1.0)
	_cue(b, rec, "whistle_middle", 2, 1.0)
	var on := _heard(v)
	t.eq(on.size(), 2, "one player each")
	t.check(on[0].stream == View._sound("middle") and on[1].stream == View._sound("whistle_middle"), "the note, then the whistle")
	var at := Rules.pipe_at(int(rec["n"][2]))
	t.check(on.all(func(p: AudioStreamPlayer3D) -> bool: return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < 0.2 and p.max_db == 0.0 and p.volume_db <= Sfx.BASE_DB), "from the pipe, never louder than its file")
	t.check(linear_to_db(on[0].unit_size / 4.0) > -4.0, "four metres off a note has lost a few decibels only")
	b.free()

## How strong one frequency is in the middle second of a sound (Goertzel).
static func _at_hz(w: AudioStreamWAV, hz: float) -> float:
	var c := 2.0 * cos(TAU * hz / w.mix_rate)
	var y1 := 0.0
	var y2 := 0.0
	for i in range(int(0.2 * w.mix_rate), int(1.0 * w.mix_rate)):
		var y := w.data.decode_s16(i * 2) / 32768.0 + c * y1 - y2
		y2 = y1
		y1 = y
	return y1 * y1 + y2 * y2 - c * y1 * y2

# --- 2. the aim -----------------------------------------------------------------------------------------------------

## A player standing `out` before thing `i` and looking at it.
static func _look_at(rec: Dictionary, i: int, out := 0.8) -> Dictionary:
	var feet: Move.Body = Prop._before_pipe(rec, i, out)[0] if i < Rules.LID else LockProp._before(rec, out + 0.3)[0]
	var eye := Vector3(feet.x, 1.65, feet.z)
	var d := Rules.thing_at(rec, i) - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}

func test_what_f_says_and_does(t: T) -> void:
	var words := {}
	var b := _base(_rec())
	var ask := func(rec: Dictionary, i: int, out := 0.8) -> Array:
		b.look = _look_at(rec, i, out)
		b.update({"r": [rec]}, 100.0, null, 0.016)
		words[b.press_prompt] = true
		return [b.press, b.press_prompt]
	for i in 3:
		for out: float in [0.5, 0.8, 1.1]:
			t.eq(ask.call(_rec(), i, out), [i, "F  TEST    HOLD F  OPEN"], "at pipe %d, %.1f m off" % [i, out])
		t.eq(ask.call(_rec(&"shut", [4, 4, 4]), i), [i, "F  TEST    HOLD F  OPEN"], "the same with a hand on it")
	t.eq(ask.call(_rec(&"one", [0, 1, 0]), 1), [-1, ""], "nothing at a valve that is open")
	for i in 3:
		t.eq(ask.call(_rec(&"shriek", [4, 4, 4]), i), [i, "F  TEST"], "jammed, only the test is offered at pipe %d" % i)
	t.eq(ask.call(_rec(), Rules.LID), [Rules.TRY, "F  OPEN"], "at the locked chest: F tries it")
	t.eq(ask.call(_rec(&"free", [1, 2, 3]), Rules.LID), [Rules.LID, "F  OPEN"], "the same word when the lock is off, and it opens")
	t.eq(ask.call(_rec(&"opening", [1, 2, 3], 0, 99.5), Rules.LID), [-1, ""], "nothing while the lid swings")
	for i: int in [Rules.ENVELOPE, Rules.GIFT]:
		t.eq(ask.call(_rec(&"open", [1, 2, 3]), i), [i, "F  TAKE"], "what is inside")
	t.eq(ask.call(_rec(&"open", [1, 2, 3], 3), Rules.GIFT), [-1, ""], "nothing once it is empty")
	b.look = {}
	b.update({"r": [_rec()]}, 101.0, null, 0.016)
	t.eq(b.press, -1, "nothing with their hands full of something else")
	words.erase("")
	t.eq(words.keys(), ["F  TEST    HOLD F  OPEN", "F  TEST", "F  OPEN", "F  TAKE"], "and no other word")
	for w: String in words:
		var parts := w.split("    ")
		t.check(parts.size() <= 2 and Array(parts).all(func(p: String) -> bool: return p.replace("HOLD F", "F").split("  ").size() == 2), "two prompts at the most, a key and a word each: %s" % w)
	b.free()

## The prompt's bar at a pipe fills as the key is kept down, as fast as the host counts it, and is full as the valve opens.
func test_the_bar_fills(t: T) -> void:
	var b := _base(_rec())
	var bar := func(rec: Dictionary, i: int, ht: float, down: bool) -> float:
		b.look = _look_at(rec, i)
		b.holding = down
		b.update({"r": [rec]}, ht, null, 0.016)
		return snappedf(b.press_fill, 0.01)
	t.eq(bar.call(_rec(), 1, 10.0, false), 0.0, "an empty bar is there before anything is pressed")
	var held := _rec(&"shut", [0, 4, 0])
	var got: Array[float] = []
	for k in 5:
		got.append(bar.call(held, 1, 11.0 + k * Rules.HOLD / 4.0, true))
	t.eq(got, [0.0, 0.25, 0.5, 0.75, 1.0] as Array[float], "it fills as F is kept down")
	t.eq(bar.call(held, 1, 12.0, false), 0.0, "let go, it is empty")
	t.eq(bar.call(_rec(&"shriek", [0, 4, 0], 0, 20.0), 1, 22.0, true), -1.0, "jammed there is no bar")
	t.eq(bar.call(_rec(), Rules.LID, 30.0, true), -1.0, "nor at the chest, where a press is enough")
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(main.contains("hud.prompt_fill = dangers_view.press_fill") and main.contains("dangers_view.holding = "), "and the game draws it")
	b.free()

func test_the_requests_cross_the_wire(t: T) -> void:
	t.check(FileAccess.get_file_as_string("res://net/protocol.gd").contains("out[\"invArg\"] = _i(c, a[26], 0, 15)"), "numbers 0 to 15 are taken")
	t.check(Rules.PIPE == 0 and Rules.GIFT <= 15, "and these are among them")

# --- 3. drawn as the host says ----------------------------------------------------------------------------------------

func test_valves_lid_and_lock(t: T) -> void:
	var rec := _rec()
	var b := _base(rec)
	var v: View = b._views[0]
	for i in 3:
		var at := Rules.pipe_at(int(rec["n"][i]))
		t.check(v.pipes[i].global_position.distance_to(at) < 1e-4, "pipe %d stands where the rules have it" % i)
		var mid := Vector3(floorf(at.x / 2.0) * 2.0 + 1.0, 0, floorf(at.z / 2.0) * 2.0 + 1.0)
		t.check((v.pipes[i].global_basis * Vector3(0, 0, 1)).dot((mid - at).normalized()) > 0.99, "facing out of its corner")
		t.check(v.valves[i].global_position.distance_to(Rules.thing_at(rec, i)) < 0.05, "its valve where F finds it")
	t.check(v.lid.rotation.x == 0.0 and not v.envelope.visible and v.padlock.position == View.LOCK_AT, "the lid down, locked, nothing drawn in it")
	# Under a hand the valve goes round over the time it takes, and back when it is let go.
	var held := _rec(&"shut", [0, 4, 0])
	var turned: Array[float] = []
	for k in 28:
		b.update({"r": [held]}, 10.0 + k * 0.05, null, 0.05)
		turned.append(v.valves[1].rotation.z)
	t.check(turned[5] > 0.5 and turned[5] < turned[15] and turned[15] < turned[27] and turned[27] > View.VALVE_TURN * 0.85, "it turns as it is held (%.1f, %.1f, %.1f)" % [turned[5], turned[15], turned[27]])
	for k in 10:
		b.update({"r": [rec]}, 12.0 + k * 0.05, null, 0.05)
	t.eq(v.valves[1].rotation.z, 0.0, "let go it goes back")
	# Jammed it jerks under the hand and does not turn.
	var jam: Array[float] = []
	for k in 80:
		b.update({"r": [_rec(&"shriek", [0, 4, 0], 0, 13.0)]}, 13.0 + k * 0.02, null, 0.02)
		jam.append(v.valves[1].rotation.z)
	t.check(jam.max() > 0.08 and jam.max() < 0.2 and jam.slice(20).min() < 0.02, "jammed, it gives a little and springs back (%.2f to %.2f)" % [jam.slice(20).min(), jam.max()])
	t.eq([v.valves[0].rotation.z, v.valves[2].rotation.z], [0.0, 0.0], "and those nobody touches are still")
	var free := _rec(&"free", [2, 1, 3], 0, 20.0)
	for k in 12:
		b.update({"r": [free]}, 20.0 + k * 0.05, null, 0.05)
	t.check(v.valves.all(func(n: Node3D) -> bool: return is_equal_approx(n.rotation.z, View.VALVE_TURN)), "three open")
	t.check(v.padlock.position.y < 0.05 and v.lid.rotation.x == 0.0, "the padlock is on the ground, the lid still down")
	for k in 40:
		b.update({"r": [_rec(&"opening", [2, 1, 3], 0, 21.0)]}, 21.0 + k * 0.025, null, 0.025)
	var edge := v.lid.global_basis * Vector3(0, 0, Rules.DEEP)
	t.check(edge.y > 0.45 and edge.z > 0.0, "the lid stands up (%s)" % edge)
	var back := INF
	for y: float in [0.0, View.LID_TALL + 0.01]:
		for z: float in [0.0, Rules.DEEP + 0.02]:
			back = minf(back, (v.lid.global_transform * Vector3(0, y, z)).z - 45.0)
	t.check(back > -Rules.FACE, "and not into the wall behind (%.3f)" % back)
	t.check(v.envelope.visible and v.gift.visible, "with both finds in the chest")
	b.free()

func test_a_late_screen_draws_it_as_it_stands(t: T) -> void:
	for rec: Dictionary in [_rec(&"one", [0, 1, 0], 0, 40.0), _rec(&"two", [2, 1, 4], 0, 41.0), _rec(&"free", [2, 1, 3], 0, 30.0), _rec(&"opening", [2, 1, 3], 0, 49.6), _rec(&"open", [2, 1, 3], 1, 20.0), _rec(&"shriek", [0, 0, 0], 0, 49.5)]:
		var early := _base(_rec())
		var from := 48.0
		for k in 100:
			early.update({"r": [rec]}, from + k * 0.02, null, 0.02)
		early.update({"r": [rec]}, 50.0, null, 0.02)
		var late := _base(rec)
		for _k in 2:
			late.update({"r": [rec]}, 50.0, null, 0.02)
		var a: View = early._views[0]
		var x: View = late._views[0]
		var pose := func(v: View) -> Array:
			var open: Array = range(3).map(func(i: int) -> Variant: return snappedf(v.valves[i].rotation.z, 1e-3) if Rules.valve(rec, i) != Rules.TURNING else 0.0)
			return [open, v.looks, v.full, _running(v).size(), v.lid.rotation, v.padlock.position, v.envelope.visible, v.gift.visible]
		t.eq(pose.call(x), pose.call(a), "%s: valves, water, lid, lock and what is left" % rec["state"])
		t.eq(_heard(x).size(), 0, "%s: and hears nothing that is over" % rec["state"])
		early.free()
		late.free()

## The models agree with what the rules and the drawing need of them: [least, most] corner in metres, front to +z.
const FITS := {
	"pipe": [Vector3(-0.15, 0.0, -0.15), Vector3(0.15, Rules.PIPE_TALL, 0.21)],
	"valve": [Vector3(-0.105, -0.105, -0.03), Vector3(0.105, 0.105, 0.03)],
	"chest": [Vector3(-Rules.WIDE * 0.5 - 0.015, 0.0, -0.001), Vector3(Rules.WIDE * 0.5 + 0.015, Rules.BODY_TALL, Rules.DEEP + 0.09)],
	"lid": [Vector3(-Rules.WIDE * 0.5 - 0.015, -0.12, -0.015), Vector3(Rules.WIDE * 0.5 + 0.015, View.LID_TALL + 0.005, Rules.DEEP + 0.04)],
	"padlock": [Vector3(-0.045, -0.10, -0.021), Vector3(0.045, 0.04, 0.021)],
}

func test_the_models_fit(t: T) -> void:
	var b := _base(_rec())
	var v := b._views[0] as View
	for name: String in FITS:
		var path := View.DIR + name + ".glb"
		if not t.check(ResourceLoader.exists(path), "%s: its model ships" % name):
			continue
		var mesh: Mesh = preload("res://client/model_batch.gd").model(path)[0]
		var box := mesh.get_aabb()
		var fit: Array = FITS[name]
		t.check(AABB(fit[0], fit[1] - fit[0]).grow(0.001).encloses(box), "%s: %s to %s" % [name, box.position, box.end])
		t.check(box.size.x > (fit[1] - fit[0]).x * 0.8 and box.size.y > (fit[1] - fit[0]).y * 0.8, "%s: as large as it should be (%s)" % [name, box.size])
		var tris := mesh.get_faces().size() / 3
		t.check(tris > 300 and tris < 8000, "%s: %d triangles" % [name, tris])
		var drawn := 0
		for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
			drawn += 1 if mi.mesh == mesh else 0
		t.eq(drawn, 3 if name in ["pipe", "valve"] else 1, "%s: drawn as often as there are" % name)
	# The lid under the drawing is flat: nothing stands over its top there, and its top is where the drawing lies.
	var lid: Mesh = preload("res://client/model_batch.gd").model(View.DIR + "lid.glb")[0]
	var over := 0.0
	for p in lid.get_faces():
		if absf(p.x) < View.SIGN.x * 0.5 and absf(p.z - Rules.DEEP * 0.5) < View.SIGN.y * 0.5:
			over = maxf(over, p.y)
	t.check(over <= View.LID_TALL + 0.0005, "the lid is flat under the drawing (%.4f)" % over)
	b.queue_free()

func test_the_pieces(t: T) -> void:
	var v := View.new()
	_tree().root.add_child(v)
	for what: String in ["pipe", "valve", "chest", "lid", "padlock", "envelope", "carton", "flare"]:
		t.check(ResourceLoader.exists(View.path_of(what)), "%s: its model ships (%s)" % [what, View.path_of(what)])
		var made := v._piece(what)
		v.add_child(made)
		t.check((made as MeshInstance3D).mesh != null and (made as MeshInstance3D).mesh.get_surface_count() == 1, "%s: one mesh is drawn" % what)
	v.free()

# --- 4. over the network -----------------------------------------------------------------------------------------------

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
		rules = Prop._rules(["standpipes"], false)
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
		c.garden_dense = host.state.garden_search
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

	## F at thing `i`, kept down for `secs`.
	func f(id: String, i: int, secs := 0.1) -> void:
		screens[id].op = "lock"
		screens[id].arg = i
		held[id] = true
		settle(secs)
		held.erase(id)

	func rec() -> Dictionary:
		return Prop._records(host.state)[0]

	func pipe(r: int) -> int:
		return (rec()["k"]["pitch"] as Array).find(r)

	func put(id: String, at: Array) -> void:
		host.place_player(id, at[0])
		screens[id].yaw = at[1]

	func close() -> void:
		for s: Net.Screen in screens.values():
			s.view.free()

func test_over_the_network(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	for delay: float in [0.0, 0.2]:
		var tag := "%d ms each way" % roundi(delay * 1000.0)
		var far := 0.4 + 2.0 * delay
		var rig := Rig.new("pz3-7", delay)
		rig.settle(1.5)
		var ann: Net.Screen = rig.screens["ann"]
		var bob: Net.Screen = rig.screens["bob"]
		var seen := func(s: Net.Screen) -> View: return s.view._views[0]
		rig.put("ann", Prop._before_pipe(rig.rec(), rig.pipe(1)))
		rig.put("bob", Prop._before_pipe(rig.rec(), rig.pipe(2)))
		rig.settle(1.0 + far)
		rig.f("ann", rig.pipe(1))
		rig.settle(far)
		t.check((rig.cues["ann"] as Array).has("low") and (rig.cues["bob"] as Array).has("low"), "%s: ann tries the low one; both screens hear of it (%s)" % [tag, str(rig.cues)])
		t.eq([(seen.call(ann) as View).looks[rig.pipe(1)], (seen.call(bob) as View).looks[rig.pipe(1)]], [0, 0], "%s: and see its heavy drops" % tag)
		t.eq(StringName(rig.rec()["state"]), &"shut", "%s: a press is not an opening, however slow the line" % tag)
		rig.f("ann", rig.pipe(1), Rules.HOLD + 0.15)
		rig.settle(far)
		t.eq(StringName(rig.rec()["state"]), &"one", "%s: held, it opens" % tag)
		rig.f("bob", rig.pipe(2), Rules.HOLD + 0.15)
		rig.settle(far)
		t.eq(StringName(rig.rec()["state"]), &"two", "%s: bob's after it" % tag)
		t.check((rig.cues["bob"] as Array).has("whistle_middle") and _running(seen.call(ann)).size() == 2, "%s: both hear it, and the water of the two" % tag)
		# One who joins now finds two valves open, their water running, two strips lit.
		var cy := rig.join("cy")
		rig.settle(1.5 + far)
		var c: View = seen.call(cy)
		t.eq([str(cy.rec(0)["state"]), c.looks[rig.pipe(1)], c.looks[rig.pipe(2)], c.looks[rig.pipe(3)]], ["two", 0, 1, -1], "%s: one who joins now sees it as it stands" % tag)
		# Bob turns the last one and leaves half way: the valve is let go, the other two stay open.
		rig.put("bob", Prop._before_pipe(rig.rec(), rig.pipe(3)))
		rig.settle(0.5 + far)
		rig.screens["bob"].op = "lock"
		rig.screens["bob"].arg = rig.pipe(3)
		rig.held["bob"] = true
		rig.settle(0.3 + delay)
		t.eq(Rules.valve(rig.rec(), rig.pipe(3)), Rules.TURNING, "%s: (bob's hand is on the last one)" % tag)
		rig.net.disconnect_peer("bob")
		bob.view.free()
		rig.screens.erase("bob")
		rig.settle(2.0 + far)
		t.eq([StringName(rig.rec()["state"]), Rules.opened(rig.rec()), Rules.valve(rig.rec(), rig.pipe(3))], [&"two", 2, 0], "%s: a player who leaves takes nothing with them" % tag)
		rig.put("ann", Prop._before_pipe(rig.rec(), rig.pipe(3)))
		rig.settle(0.5 + far)
		rig.f("ann", rig.pipe(3), Rules.HOLD + 0.15)
		rig.settle(far)
		t.eq(StringName(rig.rec()["state"]), &"free", "%s: the lock is off" % tag)
		rig.put("ann", LockProp._before(rig.rec(), 1.0))
		rig.settle(0.5 + far)
		rig.f("ann", Rules.LID)
		rig.settle(1.2 + far)
		rig.f("ann", Rules.ENVELOPE)
		rig.settle(far)
		t.eq([str(cy.rec(0)["state"]), int(cy.rec(0)["n"][4])], ["open", 1], "%s: open, and the envelope gone on the other screen" % tag)
		t.check(not (seen.call(cy) as View).envelope.visible and (seen.call(ann) as View).gift.visible, "%s: drawn so" % tag)
		rig.close()
	Session.deck = original

## On for who plays alone and on the home server, and out again by one word.
func test_it_is_on_where_it_should_be(t: T) -> void:
	var saved := Session.deck
	for row: Array in [[Places.FULL, "", true], [Places.FULL, "standpipes", false], [saved, "", saved == Places.FULL]]:
		Session.deck = row[0]
		HostRules.test_off = [row[1]] as Array[String]
		var room := LocalRoom.new()
		room.open_local("standpipes-alone", "ANA", false)
		room.start_run()
		HostRules.test_off = [] as Array[String]
		t.eq(room.rules.dangers.has(&"standpipes"), row[2], "alone%s" % ("" if row[1] == "" else ", started with standpipes=0"))
		room.rules.add_standpipes()
		t.eq([room.rules.dangers.count(&"standpipes"), room.rules.dangers], [1, Dangers.resolve(room.rules.dangers)], "never twice, and in the one order")
		room.leave()
	Session.deck = saved
	var line := ""
	for l: String in FileAccess.get_file_as_string("res://server/run-on-host.sh").split("\n"):
		if l.contains(" going-down-server "):
			line = l
	t.check(line.contains(" standpipes=1 "), "the home server starts with standpipes=1 (%s)" % line.right(80))
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("HostRules.dangers_by_arg()"), "which the server's rooms read")

## The wire with it off is the wire without it.
func test_off_the_wire_is_what_it_was(t: T) -> void:
	var a := Protocol.enc_dangers(Dangers.block(Prop._floor_of("pz3-7", ["snare"])))
	var on := Prop._floor_of("pz3-7", ["snare", "standpipes"])
	t.check(JSON.stringify(Protocol.enc_dangers(Dangers.block(on))) != JSON.stringify(a), "(on, it is on the wire)")
	(on.dangers as Prop.DangerFx.DangerFloor).records = Prop._records(on, false)
	(on.dangers as Prop.DangerFx.DangerFloor).solids = (Prop._floor_of("pz3-7", ["snare"]).dangers as Prop.DangerFx.DangerFloor).solids
	t.eq(JSON.stringify(Protocol.enc_dangers(Dangers.block(on))), JSON.stringify(a), "and without its record the rest is byte for byte what it was")
	t.eq(Dangers.block(Prop._floor_of("pz3-7", [])), null, "with nothing on, nothing")
