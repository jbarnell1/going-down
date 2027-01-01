# GASP1: what a shaken player hears of their own breath (client/shaken_breath.gd, client/sfx.gd). Real exertion is as it
# always was; being shaken is a few whole, quieter breaths and then a silence of any length.
extends RefCounted

const T = preload("res://tests/t.gd")
const Sfx = preload("res://client/sfx.gd")
const Breath = preload("res://client/shaken_breath.gd")
const Stamina = preload("res://sim/stamina.gd")
const SEEDS := [11, 22, 33, 44, 55]
const MINUTES := 5.0
const BLOCK := 1024.0 / 44100.0   # the mixer hands its place on in steps

## The game's player, by arithmetic: it goes round its recording and says where it is a block at a time.
class Player extends RefCounted:
	var playing := false
	var at := 0.0
	var fresh := false
	func said() -> float:
		return 0.0 if fresh else floorf(at / BLOCK) * BLOCK
	func run(dt: float) -> void:
		if playing:
			at = fposmod(at + dt, Breath.LENGTH)
			fresh = false
	func play(from: float) -> void:
		playing = true
		at = from
		fresh = true

## Phrases as they were heard: [{start, stop (seconds), from, to (places in the recording)}].
static func _phrases(seed_: int, secs: float, dts: Array, nerve: Callable = Callable(), real: Callable = Callable()) -> Array:
	var b := Breath.new()
	b.rng.seed = seed_
	var p := Player.new()
	var out := []
	var now := 0.0
	var i := 0
	while now < secs:
		var dt: float = dts[i % dts.size()]
		i += 1
		p.run(dt)
		now += dt
		var r: bool = real.is_valid() and real.call(now)
		var was := b.on
		b.step(dt, nerve.call(now) if nerve.is_valid() else Breath.SHAKEN, r, p.playing, p.said())
		if b.on and not was:
			out.append({"start": now, "from": b.from})
		if was and not b.on:
			out[-1].merge({"stop": now, "to": p.at})
		var want := b.on or r
		if want and not p.playing:
			p.play(b.from if b.on else 0.0)
		elif not want:
			p.playing = false
	if not out.is_empty() and not out[-1].has("stop"):
		out.pop_back()
	return out

## Inside a pause, allowing for the block the player's word may be late.
static func _in_pause(at: float) -> bool:
	return Breath.PAUSES.any(func(q: Vector2) -> bool: return at >= q.x - 0.001 and at <= q.y + BLOCK)

static func _gaps(ph: Array) -> Array:
	var g := []
	for i in range(1, ph.size()):
		g.append(ph[i].start - ph[i - 1].stop)
	return g

func test_the_silences_are_long_and_short_and_keep_no_beat(t: T) -> void:
	var seen := {}
	for s: int in SEEDS:
		var ph := _phrases(s, MINUTES * 60.0, [1.0 / 60.0])
		var g := _gaps(ph)
		if not t.check(g.size() >= 20, "seed %d: %d silences in five minutes" % [s, g.size()]):
			continue
		var sorted := g.duplicate()
		sorted.sort()
		t.check(sorted[0] >= Breath.GAP.x - 0.02 and sorted[-1] <= Breath.GAP.y + 0.05, "seed %d: silences of %.2f to %.2f s" % [s, sorted[0], sorted[-1]])
		t.check(sorted[0] < 3.0 and sorted[-1] > 9.0, "seed %d: short and long ones, %.2f to %.2f s" % [s, sorted[0], sorted[-1]])
		# Nowhere do so many silences sit together that one could count on them.
		var most := 0
		for a: float in g:
			most = maxi(most, g.filter(func(x: float) -> bool: return absf(x - a) <= 0.5).size())
		t.check(most <= g.size() * 0.45, "seed %d: %d of %d silences within half a second of each other" % [s, most, g.size()])
		# No beat: the phrases' beginnings do not gather at any period from 2 to 30 s, nor do the silences repeat in turn.
		var n := ph.size()
		var worst := 0.0
		var period := 2.0
		while period <= 30.0:
			var sum := Vector2.ZERO
			for x: Dictionary in ph:
				sum += Vector2.from_angle(TAU * x.start / period)
			worst = maxf(worst, sum.length() / n)
			period *= 1.002
		t.check(worst < 0.75, "seed %d: beginnings gather %.2f at one period" % [s, worst])
		for lag in range(1, 9):
			var same := 0
			for i in range(lag, g.size()):
				same += 1 if absf(g[i] - g[i - lag]) < 0.25 else 0
			t.check(same <= (g.size() - lag) * 0.34, "seed %d: %d of %d silences come again %d later" % [s, same, g.size() - lag, lag])
		seen[str(g.slice(0, 6))] = true
		# The share of the time that is silence.
		var heard := 0.0
		for x: Dictionary in ph:
			heard += x.stop - x.start
		var share: float = heard / ph[-1].stop
		t.check(share > 0.15 and share < 0.55, "seed %d: breath %.0f %% of the time" % [s, share * 100.0])
	t.eq(seen.size(), SEEDS.size(), "every seed its own way")

func test_phrase_and_silence_are_drawn_apart(t: T) -> void:
	var froms := {}
	var lengths := {}
	var ph := _phrases(7, 1800.0, [1.0 / 60.0])
	var after := {1: [], 2: [], 3: []}
	for i in ph.size() - 1:
		var breaths := clampi(roundi((ph[i].stop - ph[i].start) / (Breath.LENGTH / 3.0)), 1, 3)
		froms[ph[i].from] = int(froms.get(ph[i].from, 0)) + 1
		lengths[breaths] = int(lengths.get(breaths, 0)) + 1
		after[breaths].append(ph[i + 1].start - ph[i].stop)
	t.check(froms.size() == 3 and froms.values().min() > ph.size() / 6.0, "begins with each of the breaths: %s" % str(froms))
	t.check(lengths.size() == 3 and lengths.values().min() > ph.size() / 12.0, "one, two or three breaths: %s" % str(lengths))
	for k: int in after:
		var a: Array = after[k]
		a.sort()
		t.check(a[0] < 2.5 and a[-1] > 11.0, "after %d breaths any silence may follow: %.1f to %.1f s" % [k, a[0], a[-1]])

func test_no_breath_is_cut(t: T) -> void:
	# Even frames, uneven ones, and a stall now and then that runs past a pause.
	for rate: Array in [["144", [1.0 / 144.0]], ["60", [1.0 / 60.0]], ["30", [1.0 / 30.0]], ["uneven", [0.007, 0.03, 0.012, 0.045, 0.016]],
			["stalls", [0.016, 0.016, 0.016, 0.016, 0.016, 0.016, 0.3, 0.016, 0.016, 0.016, 0.016]], ["8", [0.125]]]:
		for s: int in SEEDS:
			for x: Dictionary in _phrases(s, 300.0, rate[1]):
				if not t.check(_in_pause(x.to) and _in_pause(x.from), "%s frames a second, seed %d: from %.3f to %.3f in the recording" % [rate[0], s, x.from, x.to]):
					break

func test_the_pauses_are_pauses_in_the_recording(t: T) -> void:
	var st := load("res://assets/sfx/player/breath_winded.ogg") as AudioStreamOggVorbis
	t.check(absf(st.get_length() - Breath.LENGTH) < 0.001, "the recording is as long as written down: %.3f s" % st.get_length())
	var pb := st.instantiate_playback()
	pb.start(0.0)
	var rate := AudioServer.get_mix_rate()
	var got: PackedVector2Array = pb.mix_audio(1.0, int(Breath.LENGTH * rate))
	pb.stop()
	# Without the rumble under 100 Hz, in steps of 10 ms.
	var step := int(rate * 0.01)
	var k := exp(-TAU * 100.0 / rate)
	var low := [0.0, 0.0]
	var db: Array[float] = []
	var sum := 0.0
	for i in got.size():
		var v := got[i].x
		for j in 2:
			low[j] = v + (low[j] - v) * k
			v -= low[j]
		sum += v * v
		if i % step == step - 1:
			db.append(10.0 * log(sum / step + 1e-12) / log(10.0))
			sum = 0.0
	var loudest := db.duplicate()
	loudest.sort()
	var top: float = loudest[int(loudest.size() * 0.9)]
	for q: Vector2 in Breath.PAUSES:
		var mean := 0.0
		var n := 0
		for i in range(int(q.x * 100.0), int(q.y * 100.0)):
			mean += pow(10.0, db[i] / 10.0)
			n += 1
		var level := 10.0 * log(mean / n) / log(10.0)
		t.check(level < top - 15.0, "%.2f to %.2f s lies %.1f dB under the breaths" % [q.x, q.y, top - level])

func test_a_phrase_begins_without_a_click(t: T) -> void:
	var st := load("res://assets/sfx/player/breath_winded.ogg") as AudioStreamOggVorbis
	for from: float in Breath.STARTS:
		var pb := st.instantiate_playback()
		pb.start(from)
		var got: PackedVector2Array = pb.mix_audio(1.0, 64)
		pb.stop()
		var first := 0.0
		for i in 4:
			first = maxf(first, absf(got[i].x))
		t.check(first < 0.002, "at %.5f s the recording begins at %.5f" % [from, first])

func test_any_frame_rate_gives_the_same_breathing(t: T) -> void:
	var base := _phrases(3, 300.0, [1.0 / 60.0])
	for rate: Array in [["30", [1.0 / 30.0]], ["144", [1.0 / 144.0]], ["uneven", [0.007, 0.03, 0.012, 0.04, 0.016]]]:
		var other := _phrases(3, 300.0, rate[1])
		t.check(absi(other.size() - base.size()) <= 1, "%s: %d phrases, %d at 60" % [rate[0], other.size(), base.size()])
		for i in mini(base.size(), other.size()):
			if not t.check(base[i].from == other[i].from and absf((base[i].stop - base[i].start) - (other[i].stop - other[i].start)) < 0.1, "%s: phrase %d is the same one" % [rate[0], i]):
				break
			if i > 0 and not t.check(absf((base[i].start - base[i - 1].stop) - (other[i].start - other[i - 1].stop)) < 0.1, "%s: the silence before phrase %d is as long" % [rate[0], i]):
				break

func test_steady_again_ends_the_phrase_and_nothing_follows(t: T) -> void:
	for s: int in SEEDS:
		# Steady from the middle of a breath on.
		var first: Dictionary = _phrases(s, 60.0, [1.0 / 60.0])[0]
		var calm: float = first.start + 0.8
		var ph := _phrases(s, 120.0, [1.0 / 60.0], func(now: float) -> int: return Breath.SHAKEN if now < calm else Breath.STEADY)
		t.eq(ph.size(), 1, "seed %d: one phrase, then quiet" % s)
		t.check(ph[0].stop > calm + 0.3 and _in_pause(ph[0].to), "seed %d: breathed out to a pause (%.2f s after)" % [s, ph[0].stop - calm])
		# Caught or down: at once, as the loop.
		ph = _phrases(s, 120.0, [1.0 / 60.0], func(now: float) -> int: return Breath.SHAKEN if now < calm else Breath.OUT)
		t.check(ph.size() == 1 and ph[0].stop <= calm + 0.02, "seed %d: out of it, it stops at once" % s)
		t.check(first.start <= Breath.FIRST_S + 0.05, "seed %d: the first breath comes soon (%.2f s)" % [s, first.start])

## The level the loop has always had: exertion and the tank.
static func _before(exertion: float, winded: bool) -> float:
	return -5.0 + linear_to_db(clampf((exertion - 0.15) * 1.1, 0.001, 1.0)) - (0.0 if winded else 6.0)

## The number as a player keeps it (32 bits).
static func _as_kept(db: float) -> float:
	return PackedFloat32Array([db])[0]

func _sfx() -> Array:
	var world := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	var sfx := Sfx.new()
	world.add_child(sfx)
	sfx.setup(world)
	return [world, sfx]

static func _up(sfx: Sfx, exertion: float, winded: bool, nerve: int, dt := 1.0 / 60.0) -> void:
	sfx.update(dt, {}, null, 0.0, 0.0, exertion, winded, 0.0, Vector3.ZERO, 0.0, null, nerve)

func test_real_exertion_is_untouched(t: T) -> void:
	# A whole sprint to the bottom of the tank and the rest after it, by the game's own rules.
	for nerve: int in [Breath.OUT, Breath.STEADY, Breath.SHAKEN]:
		var w := _sfx()
		var sfx: Sfx = w[1]
		sfx.gasp.wait = 1000.0   # no phrase on
		sfx.gasp._was = nerve
		var st := Stamina.fresh_stamina(Stamina.PACED_SPRINT_SECONDS)
		var wrong := ""
		var loud := -100.0
		var ended := 0
		for i in 60 * 15:
			var gait := Stamina.gait_for(st, i < 60 * 8, false, true, INF)
			st = Stamina.step_stamina(st, gait, 4.0 if i < 60 * 8 else 0.0, 1.0 / 60.0)
			var e := Stamina.exertion(st)
			_up(sfx, e, st.winded, nerve)
			if sfx.breath.playing != (e > 0.15) or sfx.gasp.on:
				wrong = "frame %d: playing %s at exertion %.3f" % [i, sfx.breath.playing, e]
			if e > 0.15:
				loud = maxf(loud, sfx.breath.volume_db)
				if sfx.breath.volume_db != _as_kept(_before(e, st.winded)) or sfx.breath.pitch_scale != 1.0:
					wrong = "frame %d: %.4f dB, was %.4f" % [i, sfx.breath.volume_db, _before(e, st.winded)]
			elif loud > -100.0:
				ended += 1
				if ended > 30:
					break   # (before a shaken player's next phrase)
		t.eq(wrong, "", "nerve %d: the breath of a sprint as before" % nerve)
		t.check(loud > -6.0 and ended > 30, "nerve %d: the sprint got to the bottom (%.1f dB) and back" % [nerve, loud])
		w[0].free()

func test_shaken_alone_is_six_decibels_down(t: T) -> void:
	var w := _sfx()
	var sfx: Sfx = w[1]
	sfx.gasp.rng.seed = 5
	for i in 120:
		_up(sfx, 0.0, false, Breath.SHAKEN)
		if sfx.breath.playing:
			break
	t.check(sfx.breath.playing and sfx.gasp.on, "a shaken player standing still breathes")
	t.check(absf(sfx.breath.volume_db - (_before(1.0, false) - 6.0)) < 0.01, "%.2f dB, the loop was %.2f" % [sfx.breath.volume_db, _before(1.0, false)])
	_up(sfx, 0.0, false, Breath.OUT)
	t.check(not sfx.breath.playing, "caught or down it stops in that frame")
	w[0].free()

func test_a_sprint_takes_the_breath_over(t: T) -> void:
	var w := _sfx()
	var sfx: Sfx = w[1]
	sfx.gasp.rng.seed = 5
	var i := 0
	while not sfx.breath.playing and i < 200:
		_up(sfx, 0.0, false, Breath.SHAKEN)
		i += 1
	var players := 0
	for p: Node in sfx.get_children():
		if p is AudioStreamPlayer and (p as AudioStreamPlayer).stream == sfx.breath.stream:
			players += 1
	t.eq(players, 1, "one player has the breath, so it cannot sound twice")
	var playback := sfx.breath.get_stream_playback()
	var last := sfx.breath.volume_db
	var biggest := 0.0
	for k in 60 * 7:
		var e := k / (60.0 * 7.0)
		_up(sfx, e, false, Breath.SHAKEN)
		if sfx.gasp.on:
			biggest = maxf(biggest, absf(sfx.breath.volume_db - last))
		last = sfx.breath.volume_db
	t.check(biggest < 0.5, "no step in level under the phrase: %.2f dB" % biggest)
	t.check(sfx.breath.get_stream_playback() == playback, "the same breath went on")
	t.check(absf(last - _before(419.0 / 420.0, false)) < 0.001, "and is the sprint's own level at the end")
	w[0].free()

func test_no_phrase_while_out_of_breath(t: T) -> void:
	for s: int in SEEDS:
		var first: Dictionary = _phrases(s, 60.0, [1.0 / 60.0])[0]
		var go: float = first.start + 0.8
		var ph := _phrases(s, 120.0, [1.0 / 60.0], Callable(), func(now: float) -> bool: return now >= go and now < go + 30.0)
		t.check(_in_pause(ph[0].to), "seed %d: the phrase under way is breathed to its end" % s)
		t.check(ph[1].start >= go + 30.0 + Breath.GAP.x - 0.02, "seed %d: the next comes a silence after the sprint's breath (%.2f s)" % [s, ph[1].start - go - 30.0])
		# Off again just before the second phrase would have begun.
		var second: float = _phrases(s, 90.0, [1.0 / 60.0])[1].start
		ph = _phrases(s, 120.0, [1.0 / 60.0], Callable(), func(now: float) -> bool: return now >= second - 0.05 and now < second + 20.0)
		t.check(ph[1].start >= second + 20.0 + Breath.GAP.x - 0.05, "seed %d: none in the sprint and none on its heels (%.2f s)" % [s, ph[1].start - second - 20.0])

func test_the_game_says_shaken_and_exertion_apart(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("tick_hz, loud, exertion, bool(me[\"winded\"])"), "the breath is told the real exertion")
	t.check(src.contains("Sfx.ShakenBreath.SHAKEN if shaken else") and src.contains("trolley_at, breath_nerve)"), "and the nerve by itself")
