# The Orderly's trolley as it is heard (client/trolley_sound.gd): a first cue as an approach begins, long quiet gaps, a cue
# again before it could first be seen, nothing brought back by a stop or a gap in the packets, two trolleys out of step,
# and the breath stepping back under it without a jump. Sound only; what the rules hear is prop_entity's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Trolley = preload("res://client/trolley_sound.gd")
const AirSound = preload("res://client/air_sound.gd")
const Plans = preload("res://tests/plans.gd")
const Bot = preload("res://sim/bot.gd")
const PropEntity = preload("res://tests/prop_entity.gd")
const Entity = preload("res://sim/entity.gd")
const Move = preload("res://sim/move.gd")
const M = preload("res://sim/jsmath.gd")
const Ear = preload("res://tests/test_puzzle_sounds.gd")
const Sfx = preload("res://client/sfx.gd")
const View = preload("res://client/orderly_view.gd")

const DT := 1.0 / 60.0
const SIZES := {"quick": 4, "sub": 16, "full": 60}

static func _trolley(seed_text := "oa1", which := 0) -> Trolley:
	var w := Trolley.new()
	w.reset(seed_text, 1, which)
	return w

## `secs` of rolling at full tilt out of sight; the times its cues began and it squeaked, and [start, end] of each lull.
static func _roll(w: Trolley, secs: float, speed := Entity.HUNT_SPEED) -> Dictionary:
	var out := {"cues": [], "squeaks": [], "lulls": []}
	var from := -1.0
	for i in int(secs / DT):
		var c := w.cues
		var s := w.squeaks
		w.step(DT, true, 0.3, speed, false, false)
		var t := i * DT
		if w.cues > c:
			out.cues.append(t)
		if w.squeaks > s:
			out.squeaks.append(t)
		if w.level <= 0.0 and w._cue < 0.0:
			if from < 0.0:
				from = t
		elif from >= 0.0:
			out.lulls.append(Vector2(from, t))
			from = -1.0
	return out

## A crew member at the lift looking away and the Orderly coming all the way: each tick as the screen would have it.
static func _approach(n: int) -> Array:
	var p := Plans.plan("trolley-%d" % n, 1 + (n % 4))
	var me := Move.body_at_cell(p, p.landing)
	var st := Entity.create_orderly(p)
	st.mode = &"hunting"
	var look := AirSound.Ahead.new()
	var out: Array = []
	for i in int(150.0 / DT):
		var yaw := M.atan2_js(-(me.x - st.body.x), -(me.z - st.body.z))
		var views: Array[Entity.PlayerView] = [Entity.PlayerView.make("me", me, Bot.BOT_EYE, yaw, 0.0, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG, true)]
		st = Entity.step_entity(p, st, views, DT).state
		var a := AirSound.audibility(p, st, me, Bot.BOT_EYE)
		out.append({"on": a.gain > 0.0, "g": a.gain, "v": st.speed, "clear": a.gain > 0.0 and not a.muffled,
			"ahead": a.muffled and look.look(p, st, me, Bot.BOT_EYE), "see": PropEntity.oracle_could_see(p, me, Bot.BOT_EYE, st.body)})
		if out[-1].see and out[-1].on:
			# From where it is first heard: the pause before that would make any way a new approach.
			while not out[0].on:
				out.pop_front()
			return out
	return []

static var _files := {}

## dB [the roll, the faintest of the squeaks] of a cue stand over the Clinic's hum in their best band, the trolley at
## `level` (Sfx's) and behind the listener, where the engine's panning takes about 7 dB (assets/sfx/MIX.md); through a wall
## only the bands its filter leaves alone count.
static func _over_hum(level: float, wall: bool) -> Vector2:
	var hum := Ear._hum("clinic")
	var out := Vector2(-200.0, INF)
	for f: Array in [[Trolley.ROLL, Trolley.ROLL_DB], [Trolley.SQUEAKS[0], Trolley.SQUEAK_DB], [Trolley.SQUEAKS[1], Trolley.SQUEAK_DB], [Trolley.SQUEAKS[2], Trolley.SQUEAK_DB]]:
		if not _files.has(f[0]):
			_files[f[0]] = Ear._measure(Ear._samples(load("res://assets/sfx/%s.ogg" % f[0])))["bands"]
		var rolls: bool = f[0] == Trolley.ROLL
		var best := -200.0
		for i in Ear.HZ.size():
			if wall and Ear.HZ[i] > 2600.0:
				continue
			var row: PackedFloat64Array = _files[f[0]][i]
			best = maxf(best, (Ear._middle(row) if rolls else Array(row).max()) + Sfx.BASE_DB + level + float(f[1]) + (Trolley.WALL_ROLL_DB if wall and rolls else 0.0) - 7.0 - hum[i])
		if rolls:
			out.x = best
		else:
			out.y = minf(out.y, best)
	return out

## Break: trolley_sound.gd _cue_due, `ahead` never makes a cue due.
func test_a_cue_comes_before_the_first_possible_sight_however_long_the_way(t: T) -> void:
	var latest := INF
	var oldest := 0.0
	var quietest := INF
	var plain: Array[float] = []
	for n: int in SIZES[t.size_key()]:
		var way := _approach(n)
		if not t.check(not way.is_empty(), "trolley-%d: it comes into sight" % n):
			continue
		# The same way with more and more of it before: the first sight falls anywhere in a gap.
		for k in 45:
			var w := _trolley("trolley-%d" % n)
			var before := k * 0.7
			# The loudest of the last cue as it is played, in the clear and through a wall.
			var loud := [-80.0, -80.0]
			for i in int(before / DT):
				var c := w.cues
				w.step(DT, true, 0.06, Entity.HUNT_SPEED, false, false)
				if w.cues > c:
					loud = [-80.0, -80.0]
				if w.level > 0.99:
					loud[1] = maxf(float(loud[1]), Sfx.trolley_db(w.gain_now(0.06), true))
			var began := -INF
			var first := -INF
			for i in way.size():
				var f: Dictionary = way[i]
				var c := w.cues
				w.step(DT, f.on, f.g, f.v, f.clear, f.ahead)
				if w.cues > c:
					began = i * DT
					if first == -INF:
						first = began
					loud = [-80.0, -80.0]
				if w.level > 0.99:
					var k2 := 0 if f.clear else 1
					loud[k2] = maxf(float(loud[k2]), Sfx.trolley_db(w.gain_now(f.g), not f.clear))
			var lead := (way.size() - 1) * DT - began
			if began == -INF:
				lead = w._cue if w._cue >= 0.0 else (Trolley.CUE_S + w._seconds)
			if k == 0:
				plain.append((way.size() - 1) * DT - first)
			latest = minf(latest, lead)
			oldest = maxf(oldest, lead)
			var a := _over_hum(loud[0], false)
			var b := _over_hum(loud[1], true)
			var told := maxf(maxf(a.x, a.y), maxf(b.x, b.y))
			quietest = minf(quietest, told)
			t.check(told >= Ear.TOLD, "trolley-%d, %.1f s longer: and it is told from the hum (%.1f dB)" % [n, before, told])
			t.check(lead >= 1.0, "trolley-%d, %.1f s longer: the last cue begins %.2f s before it could be seen" % [n, before, lead])
			t.check(lead <= Trolley.SIGHT_QUIET_S + Trolley.CUE_S + 3.0, "trolley-%d, %.1f s longer: and not long before (%.2f s)" % [n, before, lead])
	plain.sort()
	t.check(oldest >= 6.0, "(the ways tried put the sight deep in a gap too: %.2f s)" % oldest)
	t.note("the last cue begins %.2f to %.2f s before the first possible sight; from the start of the way the first comes %.1f s before it (%.1f to %.1f s); it stands at least %.1f dB over the hum in its best band" % [latest, oldest, plain[plain.size() / 2], plain[0], plain[-1], quietest])

## Break: gain_now() gives the rules' gain back.
func test_a_warning_from_far_off_is_not_too_faint_to_be_one(t: T) -> void:
	for wall: bool in [false, true]:
		var w := _trolley()
		for i in 60:
			w.step(DT, true, 0.004, 3.7, not wall, wall)
		var over := _over_hum(Sfx.trolley_db(w.gain_now(0.004), wall), wall)
		t.check(w.cues == 1 and maxf(over.x, over.y) >= Ear.TOLD, "the first cue is told from the hum, %s (%.1f dB)" % ["through a wall" if wall else "in the clear", maxf(over.x, over.y)])
		t.check(w.gain_now(0.4) == 0.4 and w.gain_now(0.0) == 0.0, "near it is as loud as ever, and out of hearing it is silent")

## Break: GAP_M's shortest way 5 m.
func test_long_uneven_quiet_between_the_cues(t: T) -> void:
	var all: Array[float] = []
	for n in 12:
		var r := _roll(_trolley("gaps-%d" % n), 120.0)
		t.check(float(r.cues[0]) < 0.05, "the first cue comes at once")
		t.eq(r.squeaks.size(), r.cues.size(), "one squeak a cue")
		var quiet := 0.0
		for l: Vector2 in r.lulls:
			quiet += l.y - l.x
			all.append(l.y - l.x)
		t.check(quiet >= 0.6 * 120.0 - 14.0, "seed %d: mostly quiet (%.0f of 120 s)" % [n, quiet])
	t.check(all.min() >= 5.9 and all.max() <= 14.2, "every gap 6 to 14 s (%.1f to %.1f)" % [all.min(), all.max()])
	t.check(all.max() - all.min() >= 5.0, "and they are uneven")
	var w := _trolley()
	var top := w.roll_db()
	_roll(w, 1.5)
	t.check(w.roll_db() - top >= 20.0 and w.roll_db() == Trolley.ROLL_DB, "the roll lies 20 dB down in a gap")
	# At a creep the way counts and not a clock.
	t.eq(_roll(_trolley(), 19.0, Entity.CREEP_SPEED).cues.size(), 1, "creeping, the next one is further off")

## Break: PAUSE_S 0.5.
func test_a_stop_a_glance_or_a_lost_packet_brings_nothing_back(t: T) -> void:
	for n in 6:
		var a := _trolley("stops-%d" % n)
		var b := _trolley("stops-%d" % n)
		var rng := RandomNumberGenerator.new()
		rng.seed = n
		var i := 0
		for part in 60:
			for j in rng.randi_range(3, 160):
				a.step(DT, true, 0.4, 3.7, false, false)
				b.step(DT, true, 0.4, 3.7, false, false)
				i += 1
				if not t.check(a.cues == b.cues and a.squeaks == b.squeaks and a.level == b.level, "stops-%d: frame %d as without the stops" % [n, i]):
					return
			# A frame, a few packets, a look of some seconds: silent at once, and no more than that.
			for j: int in [1, 12, 90, 420][rng.randi_range(0, 3)]:
				b.step(DT, false, 0.0, 0.0, false, false)
				if not t.check(b.level == 0.0 and b.squeaks == a.squeaks, "silent while it stands"):
					return
		t.check(a.cues >= 4, "over %d cues" % a.cues)
	var w := _trolley()
	_roll(w, 5.0)
	for j in int((Trolley.PAUSE_S + 0.1) / DT):
		w.step(DT, false, 0.0, 0.0, false, false)
	t.check(w.cues == 1 and _roll(w, 0.5).cues.size() == 1, "after a real pause its next move is a new approach")

## Break: trolley_sound.gd step(), the squeak does not hush the other one.
func test_two_trolleys_never_squeak_in_step(t: T) -> void:
	var nearest := INF
	for n in 8:
		var a := _trolley("two-%d" % n, 0)
		var b := _trolley("two-%d" % n, 1)
		a.pair(b)
		var at := [-INF, -INF]
		for i in int(240.0 / DT):
			var k := 0
			for w: Trolley in [a, b]:
				var s := w.squeaks
				w.step(DT, true, 0.4, 3.7, false, false)
				if w.squeaks > s:
					at[k] = i * DT
					nearest = minf(nearest, absf(float(at[0]) - float(at[1])))
				k += 1
		t.check(a.squeaks >= 8 and b.squeaks >= 8, "both squeak now and then (%d, %d)" % [a.squeaks, b.squeaks])
	t.check(nearest >= Trolley.APART_S - DT, "never closer than %.2f s" % nearest)

## Break: _draw() without the seed (its key left out).
func test_the_same_seed_squeaks_the_same(t: T) -> void:
	t.eq(_roll(_trolley("same"), 180.0), _roll(_trolley("same"), 180.0), "the same floor, the same squeaks")
	t.check(_roll(_trolley("same"), 180.0) != _roll(_trolley("other"), 180.0), "another floor, others")
	t.check(_roll(_trolley("same"), 180.0) != _roll(_trolley("same", 1), 180.0), "the second trolley, others")

## Break: `duck` set to 1 whenever the wheels move (as it was), or to `level` without its rate.
func test_the_breath_steps_back_smoothly_and_comes_up_again(t: T) -> void:
	var world := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0.0, 2.2, 0.0)
	camera.make_current()
	var sfx := Sfx.new()
	world.add_child(sfx)
	sfx.setup(world)
	sfx.wheels.reset("breath", 1, 0)
	var second := View.new()
	world.add_child(second)
	second.wheels.reset("breath", 1, 1)
	var pose := {"x": 0.0, "y": 0.0, "z": -2.0, "yaw": 0.0, "level": 0, "anim": "walk", "animTime": 0.0}
	var was := [NAN, NAN]
	var worst := 0.0
	var low := 0.0
	var open := [0, 0]
	for i in int(40.0 / DT):
		# It stops dead now and then, unseen: the breath goes on.
		var g := 0.0 if i % 700 > 560 else 0.8
		sfx.update(DT, {"gain": g, "muffled": true}, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, 3.7)
		sfx._orderly(DT, {"pose": pose})
		second.voice(DT, {"pose": pose, "held": false, "taken": false, "mode": "hunting", "speed": 3.7, "squeak": {"gain": g, "muffled": true}}, camera.position)
		var now := [sfx.orderly_breath.volume_db, second._v_breath.volume_db]
		for k in 2:
			if not is_nan(was[k]):
				worst = maxf(worst, absf(float(now[k]) - float(was[k])))
			low = minf(low, float(now[k]) - Sfx.BASE_DB)
			if absf(float(now[k]) - Sfx.BASE_DB) < 0.01:
				open[k] += 1
		was = now
		if not t.check(sfx.orderly_breath.playing and second._v_breath.playing, "both breathe on"):
			break
	t.check(worst <= 0.5, "no jump in a breath's level (%.2f dB in a frame at most)" % worst)
	t.check(low <= Sfx.BREATH_UNDER_TROLLEY_DB + 0.1, "it does step back under a cue (%.1f dB)" % low)
	for k in 2:
		t.check(open[k] >= 0.55 * 40.0 / DT, "and is at its own level for most of the time (%.0f of 40 s)" % (open[k] * DT))
	t.note("the breath: %.2f dB in a frame at most, %.1f dB under a cue, open %.0f and %.0f of 40 s" % [worst, low, open[0] * DT, open[1] * DT])
	world.free()

## Break: sfx.gd update() hands the players a true `on` whatever the gain.
func test_silent_at_once_when_it_stands_and_a_squeak_is_not_a_loop(t: T) -> void:
	var world := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	var sfx := Sfx.new()
	world.add_child(sfx)
	sfx.setup(world)
	sfx.wheels.reset("still", 1, 0)
	var pose := {"x": 0.0, "y": 0.0, "z": -6.0, "anim": "walk"}
	for i in 60:
		sfx.update(DT, {"gain": 0.6, "muffled": false}, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, 3.7)
	t.check(sfx.roll.playing and sfx.squeak.playing and sfx.wheels.squeaks == 1, "in the first cue it rolls and has squeaked")
	t.check((sfx.roll.stream as AudioStreamOggVorbis).loop and not (sfx.squeak.stream as AudioStreamOggVorbis).loop and sfx.squeak.stream.get_length() < 0.6, "the roll goes on, a squeak is one squeak")
	t.check(sfx.squeak.volume_db <= Sfx.BASE_DB + Sfx.trolley_db(0.6, false) - 6.0, "and well under the trolley's old level")
	sfx.update(DT, {"gain": 0.0}, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, 0.0)
	t.check(not sfx.roll.playing and not sfx.squeak.playing, "standing, nothing")
	sfx.update(DT, {"gain": 0.6, "muffled": false}, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, 3.7)
	t.check(sfx.roll.playing and not sfx.squeak.playing and sfx.wheels.cues == 1, "moving again, the roll alone")
	world.free()
