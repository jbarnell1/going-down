# The puzzles' and the big toys' sounds, measured (SND1): the breakers, the two-view lock, the standpipes, the
# counterweight and the toys. Nothing is played: every sound a view starts is taken as it started it (its file, level, reach,
# pitch), decoded, and worked out as the engine would bring it to an ear so many metres off, in the clear or behind a wall.
#
#   1. Whole: nothing clipped, no click at a beginning, an end or a loop's join, and no loop that is mostly silence.
#   2. Beside it: plainly over the room's own hum, and never over the elevator voice; a trim holds there too.
#   3. How far: about as far as the rules count its noise, and not far beyond; a loud toy also through a wall.
#   4. Who comes is heard: each floor's resident 8 m off, through the sounds of whoever stands at a puzzle.
#   5. The count: a toy steps back under it by the whole of what it should.
#   6. Eight at once stay under the limiter.
#   7. A toy tells what it is doing: nearly wound, let go, how far the marble got, right or wrong.
#   8. The Ward's own two: the Rigger's loaded line, which is a warning, and a shut door's rattle.
#
# The ear here is a rule of thumb and not a person: a sound is told from the room when, in some band a third of an octave
# wide between 160 Hz and 8 kHz, it comes within 3 dB of what the room has there. Under that small speakers play little.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/test_puzzle_sounds.gd")
const Breakers = preload("res://tests/test_breakers_view.gd")
const Lens = preload("res://tests/test_lens_lock_view.gd")
const Pipes = preload("res://tests/test_standpipes_view.gd")
const Weight = preload("res://tests/test_counterweight_view.gd")
const Toys = preload("res://tests/test_playthings_view.gd")
const Homes = preload("res://tests/test_ward_homes_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const Noises = preload("res://sim/noise.gd")
const TempView = preload("res://client/temp_view.gd")
const Trolley = preload("res://client/trolley_sound.gd")
const MinderView = preload("res://client/minder_view.gd")
const WardView = preload("res://client/ward/view.gd")
const WakingToys = preload("res://client/dangers/waking_toys_view.gd")

const RATE := 22050
## The voice as it is heard in the game (LUFS; assets/sfx/MIX.md).
const V := -17.9
const HZ: Array[float] = [160.0, 200.0, 250.0, 315.0, 400.0, 500.0, 630.0, 800.0, 1000.0, 1250.0, 1600.0, 2000.0, 2500.0, 3150.0, 4000.0, 5000.0, 6300.0, 8000.0]
## Under this a band is nothing to a player: the quietest a room with a computer in it lets through, the voice at a talker's level.
const NOTHING := V - 38.0
const TOLD := -3.0
const PLAIN := 6.0
## A block of the measure (seconds): bands are taken over two, loudness over four.
const BLOCK := 0.1

# --- what the views start ------------------------------------------------------------------------------------------

## A sound as a view started it. `from`: seconds into the file; `long`: cut short after so many (0: whole).
class Snd extends RefCounted:
	var name := ""
	var room := ""
	var stream: AudioStream
	var from := 0.0
	var long := 0.0
	var pitch := 1.0
	var vol := 0.0
	var top := 0.0
	var unit := 1.0
	var far := 0.0
	var loops := false
	## The engine's own distance filter, in the clear (over 20 kHz: none).
	var cut := 20500.0

	func gain(d: float, wall := false) -> float:
		if d >= far:
			return -200.0
		return minf(vol + (linear_to_db(KindView.MUFFLED_GAIN) if wall else 0.0) + linear_to_db(unit / d), top) + linear_to_db(1.0 - d / far)

	## What the engine leaves of each band at `d` metres (dB on the file).
	func ways(d: float, wall := false) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		var g := gain(d, wall)
		var at := KindView.MUFFLED_CUTOFF_HZ if wall else cut
		for hz in HZ:
			out.append(g + (Me._shelf_db(hz, at, -24.0 * (1.0 - minf(1.0, db_to_linear(g)))) if at < 20000.0 else 0.0))
		return out

	func key() -> String:
		return "%s|%s|%s|%s" % [stream.resource_path if stream.resource_path != "" else str(stream.get_instance_id()), from, pitch, long]

## The engine's distance filter: a shelf over `cut`, as measured in 4.7.2 (its middle gain is `db`, what is far over it loses twice that).
static func _shelf_db(hz: float, cut: float, db: float) -> float:
	var a := maxf(db_to_linear(db), 0.001)
	var w := TAU * cut / 44100.0
	var c := cos(w)
	var be := sqrt(a) * sin(w)
	return _bend_db(hz, 44100.0, [a * ((a + 1) + (a - 1) * c + be), -2.0 * a * ((a - 1) + (a + 1) * c), a * ((a + 1) + (a - 1) * c - be)],
		[(a + 1) - (a - 1) * c + be, 2.0 * ((a - 1) - (a + 1) * c), (a + 1) - (a - 1) * c - be])

static func _bend_db(hz: float, rate: float, b: Array, a: Array) -> float:
	var z := Vector2(cos(TAU * hz / rate), -sin(TAU * hz / rate))
	var z2 := Vector2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y)
	var top: Vector2 = Vector2(b[0], 0) + z * float(b[1]) + z2 * float(b[2])
	var low: Vector2 = Vector2(a[0], 0) + z * float(a[1]) + z2 * float(a[2])
	return linear_to_db(maxf(1e-9, top.length() / low.length()))

static func _snd(name: String, room: String, p: AudioStreamPlayer3D, from := 0.0, long := 0.0) -> Snd:
	var s := Snd.new()
	s.name = name
	s.room = room
	s.stream = p.stream
	s.from = from
	s.long = long
	s.pitch = p.pitch_scale
	s.vol = p.volume_db
	s.top = p.max_db
	s.unit = p.unit_size
	s.far = p.max_distance
	s.cut = p.attenuation_filter_cutoff_hz
	s.loops = (p.stream is AudioStreamOggVorbis and (p.stream as AudioStreamOggVorbis).loop) or (p.stream is AudioStreamWAV and (p.stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED)
	return s

static func _players(v: Node) -> Array:
	return v.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D and not n.is_queued_for_deletion())

static func _hush(v: Node) -> void:
	for p: Node in _players(v):
		p.free()

static var _all := {}

## Every sound the five of them make, by name.
static func _sounds() -> Dictionary:
	if not _all.is_empty():
		return _all
	var add := func(s: Snd) -> void: _all[s.name] = s
	_breakers(add)
	_lens(add)
	_pipes(add)
	_weight(add)
	for cue: String in Toys.View.SOUNDS:
		if cue != "wind":
			var b := Toys._base(Toys._rec([0, 0, 0, 0]))
			add.call(_snd("toy " + cue, "playroom", Toys._of(b)._play(cue)))
			b.free()
	for pair: Array in [["toy wind", 0], ["toy wind, nearly full", 99]]:
		var b := Toys._base(Toys._rec([0, 0, pair[1], 1]))
		add.call(_snd(pair[0], "playroom", Toys._of(b).winding))
		b.free()
	return _all

static func _breakers(add: Callable) -> void:
	var b := Breakers._base([Breakers._panel(), Breakers._cab()])
	var down: Dictionary = Breakers._panel(&"two", [70.0, 24.0, 40.0], 41.0)
	b.update({"r": [down, Breakers._cab()]}, 41.0, null, 0.02)
	var v: Node = b._views[0]
	for p: AudioStreamPlayer3D in _players(v):
		if p.stream == Breakers.View.SND_CLACK:
			add.call(_snd("breakers switch", "annex", p, Breakers.View.CLACK_AT))
		elif p.stream == Breakers.View.SND_OUT:
			add.call(_snd("breakers dark", "annex", p))
	_hush(v)
	b.update({"r": [down, Breakers._cab()]}, 69.9, null, 0.02)
	for p: AudioStreamPlayer3D in _players(v):
		if p.stream == Breakers.View.SND_TICK:
			add.call(_snd("breakers last ticks", "annex", p))
	_hush(v)
	b.update({"r": [Breakers._panel(&"up", [0.0, 0.0, 0.0], 70.0), Breakers._cab()]}, 70.0, null, 0.02)
	b.update({"r": [Breakers._panel(&"up", [0.0, 0.0, 0.0], 70.0), Breakers._cab()]}, 72.0, null, 0.02)
	for p: AudioStreamPlayer3D in _players(v):
		if p.stream == Breakers.View.SND_BACK:
			add.call(_snd("breakers light back", "annex", p, Breakers.View.PLINK_AT))
	v = b._views[1]
	for cue: String in ["open", "held"]:
		_hush(v)
		v.event({"type": "dangerCue", "id": 1, "cue": cue}, 72.0)
		add.call(_snd("breakers door " + cue, "annex", _players(v)[0]))
	b.free()

static func _lens(add: Callable) -> void:
	var b := Lens._base([Lens._cab(&"shut", [0, 0, 0, 0])])
	var v: Node = b._views[0]
	for cue: String in ["wrong", "open"]:
		_hush(v)
		v.event({"type": "dangerCue", "id": 0, "cue": cue}, 1.0)
		add.call(_snd("lens handle, " + cue, "clinic", _players(v)[0]))
		add.call(_snd("lens " + cue, "clinic", _players(v)[1]))
	_hush(v)
	b.update({"r": [Lens._cab(&"shut", [1, 0, 0, 0])]}, 2.0, null, 0.02)
	add.call(_snd("lens drum", "clinic", _players(v)[0]))
	b.free()

static func _pipes(add: Callable) -> void:
	var rec := Pipes._rec()
	var b := Pipes._base(rec)
	var v: Node = b._views[0]
	for cue: String in ["low", "middle", "high", "whistle_low", "whistle_middle", "whistle_high"]:
		_hush(v)
		Pipes._cue(b, rec, cue, 0, 1.0)
		add.call(_snd("pipes " + cue, "garden", _players(v)[0]))
	for i in 3:
		_hush(v)
		Pipes._cue(b, rec, "shriek", i, 1.0)
		add.call(_snd("pipes shriek_%d" % i, "garden", _players(v)[0]))
	for cue: String in ["held", "drop", "open"]:
		_hush(v)
		Pipes._cue(b, rec, cue, -1, 1.0)
		add.call(_snd("pipes chest " + cue, "garden", _players(v)[0]))
	_hush(v)
	b.free()
	b = Pipes._base(Pipes._rec(&"shut", [1, 0, 0]))
	for p: AudioStreamPlayer3D in Pipes._running(b._views[0]):
		add.call(_snd("pipes run", "garden", p))
	v = b._views[0]
	var ht := 0.0
	while ht < 12.0 and not _all.has("pipes knock"):
		ht += 0.05
		b.update({"r": [Pipes._rec(&"shut", [1, 0, 0])]}, ht, null, 0.05)
		for p: AudioStreamPlayer3D in _players(v):
			if not Pipes._loops(p):
				add.call(_snd("pipes knock", "garden", p))
	b.free()

static func _weight(add: Callable) -> void:
	var rec := Weight._rec()
	var b := Weight._base(rec)
	var v: Node = b._views[0]
	var ht := 10.0
	for row: Array in [["thud", {Weight.View.SND_THUD: "thud"}, 0.0], ["slide", {Weight.View.SND_SLIDE: "slide"}, 0.0], ["taut", {}, 0.0], ["haul", {Weight.View.SND_PAWL: "pawl"}, 0.6], ["rise", {}, 1.8]]:
		ht += 10.0
		Weight._run(b, rec, ht - 5.0, ht)
		_hush(v)
		b.ht = ht
		v.event({"type": "dangerCue", "id": 0, "cue": row[0], "x": rec["x"], "y": rec["y"], "z": rec["z"], "level": 0}, ht)
		var seen: Array = []
		# As each begins: a creak fades within half a second.
		for k in ceili((Weight.View.FLY + 0.05) / 0.02):
			Weight._run(b, rec, ht + k * 0.02, ht + (k + 1) * 0.02, 0.02)
			for p: AudioStreamPlayer3D in _players(v):
				if p in seen:
					continue
				seen.append(p)
				if (row[1] as Dictionary).has(p.stream):
					add.call(_snd("weight " + str(row[1][p.stream]), "ward", p))
				elif p.has_meta(&"until"):
					add.call(_snd("weight creak, " + str(row[0]), "ward", p, row[2], Weight.View.CREAK_FOR))
	b.free()

# --- the measure --------------------------------------------------------------------------------------------------

## The samples of a sound from `from` on, at RATE and at its pitch; `secs`: so many of them (a loop goes round), 0: to its end.
static func _samples(st: AudioStream, from := 0.0, pitch := 1.0, secs := 0.0) -> PackedFloat32Array:
	var n := int((secs if secs > 0.0 else (st.get_length() - from) / pitch) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var pb := st.instantiate_playback()
	pb.start(from)
	var at := 0
	while at < n:
		var got: PackedVector2Array = pb.call(&"mix_audio", pitch * AudioServer.get_mix_rate() / RATE, mini(4096, n - at))
		if got.is_empty():
			break
		for f in got:
			out[at] = f.x
			at += 1
	return out

static func _bent(x: PackedFloat32Array, b0: float, b1: float, b2: float, a1: float, a2: float) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	y.resize(x.size())
	var s1 := 0.0
	var s2 := 0.0
	for i in x.size():
		var v := x[i]
		var o := b0 * v + s1
		s1 = b1 * v - a1 * o + s2
		s2 = b2 * v - a2 * o
		y[i] = o
	return y

## The power of each BLOCK of `x`.
static func _blocks(x: PackedFloat32Array) -> PackedFloat64Array:
	var w := int(BLOCK * RATE)
	var out := PackedFloat64Array()
	for k in ceili(float(x.size()) / w):
		var sum := 0.0
		for i in range(k * w, mini(x.size(), (k + 1) * w)):
			sum += x[i] * x[i]
		out.append(sum / w)
	return out

static func _db(power: float) -> float:
	return 10.0 * log(maxf(power, 1e-20)) / log(10.0)

## {bands: per HZ the level (dBFS) of every two blocks, a block apart; loud: the loudest 0.4 s (LUFS), peak}.
static func _measure(x: PackedFloat32Array) -> Dictionary:
	var bands: Array = []
	for hz in HZ:
		var w := TAU * hz / RATE
		var al := sin(w) / (2.0 * 2.78)
		var a0 := 1.0 + al
		var y := x
		for _twice in 2:
			y = _bent(y, al / a0, 0.0, -al / a0, -2.0 * cos(w) / a0, (1.0 - al) / a0)
		var p := _blocks(y)
		var row := PackedFloat64Array()
		for k in p.size():
			row.append(_db((p[k] + (p[k + 1] if k + 1 < p.size() else 0.0)) * 0.5))
		bands.append(row)
	# BS.1770's two filters at this rate.
	var k1 := tan(PI * 1681.974450955533 / RATE)
	var q1 := 0.7071752369554196
	var vh := pow(10.0, 3.999843853973347 / 20.0)
	var vb := pow(vh, 0.4996667741545416)
	var d1 := 1.0 + k1 / q1 + k1 * k1
	var k2 := tan(PI * 38.13547087602444 / RATE)
	var q2 := 0.5003270373238773
	var d2 := 1.0 + k2 / q2 + k2 * k2
	var l := _bent(x, (vh + vb * k1 / q1 + k1 * k1) / d1, 2.0 * (k1 * k1 - vh) / d1, (vh - vb * k1 / q1 + k1 * k1) / d1, 2.0 * (k1 * k1 - 1.0) / d1, (1.0 - k1 / q1 + k1 * k1) / d1)
	l = _bent(l, 1.0, -2.0, 1.0, 2.0 * (k2 * k2 - 1.0) / d2, (1.0 - k2 / q2 + k2 * k2) / d2)
	var p := _blocks(l)
	var loud := -200.0
	for k in p.size():
		var sum := 0.0
		for j in range(k, mini(k + 4, p.size())):
			sum += p[j]
		loud = maxf(loud, _db(sum * 0.25) - 0.691)
	var peak := 0.0
	for v in x:
		peak = maxf(peak, absf(v))
	return {"bands": bands, "loud": loud, "peak": linear_to_db(maxf(peak, 1e-9)), "blocks": _blocks(x)}

static var _known := {}

static func _of(s: Snd) -> Dictionary:
	if not _known.has(s.key()):
		_known[s.key()] = _measure(_samples(s.stream, s.from, s.pitch, s.long if s.long > 0.0 else (s.stream.get_length() / s.pitch * 2.0 if s.loops else 0.0)))
	return _known[s.key()]

## The room's own hum in each band (dB), as sfx.gd and the garden's view play it. The Ward has none of its own and keeps the
## Clinic's, and both have the vent under it.
const ROOMS := {"annex": "annex/office", "clinic": "clinic/hum", "ward": "clinic/hum", "playroom": "playroom/room", "garden": "arboretum/wind"}
static var _hums := {}

static func _hum(room: String) -> PackedFloat64Array:
	if not _hums.has(room):
		var m := _measure(_samples(load("res://assets/sfx/%s.ogg" % ROOMS[room]), 0.0, 1.0, 4.0))
		var out := PackedFloat64Array()
		var vent := _measure(_samples(load("res://assets/sfx/clinic/vent.ogg"), 0.0, 1.0, 4.0)) if room in ["clinic", "ward"] else {}
		# Both ears have it (3 dB), at the voice's own volume.
		for i in HZ.size():
			var p := db_to_linear(2.0 * (_middle(m["bands"][i]) + Sfx.BASE_DB + 3.0))
			if not vent.is_empty():
				p += db_to_linear(2.0 * (_middle(vent["bands"][i]) + Sfx.BASE_DB - 4.0 + 3.0))
			out.append(maxf(NOTHING, _db(p)))
		_hums[room] = out
	return _hums[room]

static func _middle(row: PackedFloat64Array) -> float:
	var r := row.duplicate()
	r.sort()
	return r[r.size() / 2]

## How far over its room a sound stands at its best, `d` metres off (dB in its best band).
static func _over(s: Snd, d: float, wall := false) -> float:
	var hum := _hum(s.room)
	var ways := s.ways(d, wall)
	var best := -200.0
	for i in HZ.size():
		var row: PackedFloat64Array = (_of(s)["bands"] as Array)[i]
		for v in row:
			best = maxf(best, v + ways[i] - hum[i])
	return best

## The metres to which it can be told from the room.
static func _reach(s: Snd, wall := false) -> int:
	var d := 1
	while d < 100 and _over(s, d, wall) >= TOLD:
		d += 1
	return d - 1

# --- 1. whole ---------------------------------------------------------------------------------------------------------

## Break: standpipes.mjs or playthings.mjs without the last fade; CLACK_AT set to 0.355, into the middle of the clack; the key back on shop/toy_wind.ogg, which stops and starts.
func test_nothing_clips_or_clicks(t: T) -> void:
	var all := _sounds()
	t.check(all.size() >= 44, "every sound of the five is here (%d)" % all.size())
	for name: String in all:
		var s: Snd = all[name]
		var x := _samples(s.stream, s.from, 1.0, s.stream.get_length() - s.from)
		var peak := 0.0
		for v in x:
			peak = maxf(peak, absf(v))
		t.check(peak <= db_to_linear(-1.0), "%s: its peak is %.1f dBFS, 1 dB under full" % [name, linear_to_db(peak)])
		if s.loops:
			# The join: the step from the last sample to the first is one like any other.
			var steps := PackedFloat32Array()
			for i in x.size() - 1:
				steps.append(absf(x[i + 1] - x[i]))
			steps.sort()
			var join := absf(x[0] - x[x.size() - 1]) / steps[int(steps.size() * 0.99)]
			t.check(join <= 1.5, "%s: its join is no click (%.2f of its own steps)" % [name, join])
			# And it goes on: no hole in it that a player would take for having stopped.
			var hole := 0
			var most := 0
			for p: float in _of(s)["blocks"]:
				hole = hole + 1 if _db(p) < float(_of(s)["loud"]) - 25.0 else 0
				most = maxi(most, hole)
			t.check(most * BLOCK <= 0.25, "%s: it never falls silent while it goes on (%.1f s)" % [name, most * BLOCK])
			continue
		# A struck thing begins at once, and still not in the first fifth of a millisecond, as one cut into does. (A block of
		# lights going out is a thump that does; it is the failing lights' file.)
		var head := 0.0
		for i in 5:
			head = maxf(head, absf(x[i]))
		t.check(name == "breakers dark" or head <= peak * db_to_linear(-10.0), "%s: it begins from nothing (%.0f dB)" % [name, linear_to_db(maxf(head / peak, 1e-9))])
		if s.long == 0.0:
			var tail := 0.0
			for i in range(x.size() - 64, x.size()):
				tail = maxf(tail, absf(x[i]))
			t.check(tail <= peak * db_to_linear(-30.0), "%s: it is over before it ends (%.0f dB)" % [name, linear_to_db(maxf(tail / peak, 1e-9))])

# --- 2. beside it -------------------------------------------------------------------------------------------------------

## Break: the wrong note back on the grabber's clang (dangers/grabber/clang.wav, -6 dB); "done" without its trim or max_db.
func test_beside_it_plain_and_under_the_voice(t: T) -> void:
	for s: Snd in _sounds().values():
		var loud := float(_of(s)["loud"]) + s.gain(1.0)
		t.check(_over(s, 1.0) >= PLAIN, "%s: plain at 1 m (%.0f dB over the room)" % [s.name, _over(s, 1.0)])
		# At its loudest four tenths of a second. Only a scare may be over the voice (assets/sfx/MIX.md).
		t.check(loud <= V + 0.5, "%s: never over the voice (%.1f LU)" % [s.name, loud - V])

# --- 3. how far ----------------------------------------------------------------------------------------------------------

## What the rules count each noise as heard at (m), and how far a friend may tell it from the room. A bit short of it is
## honest (the room hums), half as far again and a little is not far beyond.
func _far_enough(t: T, name: String, counts: float, least := 0.7) -> void:
	var s: Snd = _sounds()[name]
	var reach := _reach(s)
	t.check(reach >= counts * least and reach <= counts * 1.5 + 2.0, "%s: the rules count it at %.0f m, a friend hears it at %d" % [name, counts, reach])
	t.note("%s: rules %.0f m, heard %d m, through a wall %d m" % [name, counts, reach, _reach(s, true)])

## Break: standpipes_view.gd NOTE [3.0, 30.0]; playthings_view.gd LOUD [3.0, 14.0].
func test_heard_as_far_as_it_counts(t: T) -> void:
	_far_enough(t, "breakers switch", Breakers.Rules.CLACK_LOUD)
	_far_enough(t, "lens wrong", Lens.Lock.BUZZ_LOUD)
	for name: String in ["lens open", "lens handle, open"]:
		_far_enough(t, name, Lens.Lock.SCRAPE_LOUD)
	for name: String in ["pipes chest held", "pipes chest open"]:
		_far_enough(t, name, Noises.SEARCH_OPEN)
	_far_enough(t, "weight thud", Weight.Rules.THUD_LOUD)
	_far_enough(t, "weight slide", Weight.Rules.THUD_LOUD)
	for step: String in ["taut", "haul", "rise"]:
		_far_enough(t, "weight creak, " + step, Weight.Rules.CREAK_LOUD, 0.6)
	for name: String in ["toy wind", "toy wind, nearly full", "toy clatter", "toy bell", "toy wrong"]:
		_far_enough(t, name, Toys.Rules.SHOWN)
	for i in 4:
		_far_enough(t, "toy note%d" % i, Toys.Rules.SHOWN_NOTE)
	# A whistle and a shriek go across the garden (68 m a side), as they do for the Groundskeeper.
	for name: String in ["pipes whistle_low", "pipes whistle_middle", "pipes whistle_high", "pipes shriek_0", "pipes shriek_1", "pipes shriek_2"]:
		t.check(_reach(_sounds()[name]) >= 60, "%s: heard across the garden (%d m)" % [name, _reach(_sounds()[name])])
	# A tap is a step on moss to the garden (3 m); a crew may gather round one and hear its note, and no more than that.
	for name: String in ["pipes low", "pipes middle", "pipes high"]:
		t.check(_reach(_sounds()[name]) >= 5 and _reach(_sounds()[name]) <= 12, "%s: a few metres (%d)" % [name, _reach(_sounds()[name])])
	# What a loud toy fills the Minder's bar with, the next room hears: a wall takes everything over 1.3 kHz.
	for name: String in ["toy wind", "toy wind, nearly full", "toy clatter", "toy wrong"]:
		t.check(_reach(_sounds()[name], true) >= 6, "%s: in the next room too (%d m through a wall)" % [name, _reach(_sounds()[name], true)])

# --- 4. who comes is heard --------------------------------------------------------------------------------------------------

## A resident's own sound `d` metres off, as its view plays it: [file, dB on the file, its room].
static func _resident(room: String, d: float) -> Array:
	match room:
		"playroom":
			return ["playroom/music_box", minf(3.0, linear_to_db(pow(1.0 - d / MinderView.HEAR_RANGE, 2.0)) + Sfx.BASE_DB + MinderView.BOX_DB) + linear_to_db(1.0 - d / MinderView.HEAR_RANGE)]
		"annex":
			return ["annex/staple_1", minf(3.0, linear_to_db(pow(1.0 - d / TempView.HEAR_RANGE, 2.0)) + Sfx.BASE_DB + TempView.CLICK_REC_DB) + linear_to_db(1.0 - d / TempView.HEAR_RANGE)]
		"clinic":
			# In a cue: between them it is meant not to be told (client/trolley_sound.gd), so its roll stands here for the
			# whole time, as loud as at the top of a swell.
			return [Trolley.ROLL, Sfx.BASE_DB + Sfx.trolley_db(pow(1.0 - d / 34.0, 2.0), false) + Trolley.ROLL_DB + linear_to_db(1.0 - d / 40.0)]
		"garden":
			return ["arboretum/badge_1", minf(0.0, Sfx.BASE_DB + 6.0 + linear_to_db(5.0 / d)) + linear_to_db(1.0 - d / 34.0)]
	return ["playroom/net_flap", minf(0.0, Sfx.BASE_DB + linear_to_db(WardView.WARNING_UNIT / d)) + linear_to_db(1.0 - d / 42.0)]

static var _comes := {}

## The longest stretch (seconds) of `secs` in which a resident `d` metres off is not once told from the room and from `s`
## at 1 m, first by itself, then with `s`; its sound again and again, `s` once (or on and on). `less`: the toy hushed by so
## much. `wall`: the resident behind one (the Minder: minder_view.gd's muffled gain and its 1500 Hz).
static func _hidden(s: Snd, d: float, less := 0.0, wall := false, secs := 6.0) -> Vector2:
	var who := _resident(s.room, d)
	var walled := PackedFloat64Array()
	for hz in HZ:
		var g := float(who[1]) + linear_to_db(MinderView.MUFFLED_GAIN)
		walled.append(linear_to_db(MinderView.MUFFLED_GAIN) + _shelf_db(hz, 1500.0, -24.0 * (1.0 - minf(1.0, db_to_linear(g)))) if wall else 0.0)
	if not _comes.has(s.room):
		var st: AudioStream = (load("res://assets/sfx/%s.ogg" % who[0]) as AudioStream).duplicate()
		(st as AudioStreamOggVorbis).loop = true
		_comes[s.room] = _measure(_samples(st, 0.0, 1.0, secs))
	var hum := _hum(s.room)
	var close := s.ways(1.0)
	var it: Array = _comes[s.room]["bands"]
	var ours: Array = _of(s)["bands"]
	var gap := [0, 0]
	var out := Vector2.ZERO
	for k in (it[0] as PackedFloat64Array).size():
		var told := [false, false]
		for i in HZ.size():
			var r := float(it[i][k]) + float(who[1]) + walled[i]
			var n: int = (ours[i] as PackedFloat64Array).size()
			var m := float(ours[i][k % n if s.loops else mini(k, n - 1)]) + close[i] - less if s.loops or k < n else -200.0
			told[0] = told[0] or r >= hum[i] + TOLD
			told[1] = told[1] or r >= maxf(hum[i], m) + TOLD
		for j in 2:
			gap[j] = 0 if told[j] else int(gap[j]) + 1
			out[j] = maxf(out[j], int(gap[j]) * BLOCK)
	return out

## Break: playthings_view.gd, the key wound to a tune (playroom/music_box.ogg); QUIET_DB 0.5, for the wall.
func test_who_comes_is_heard_through_it(t: T) -> void:
	for s: Snd in _sounds().values():
		var h := _hidden(s, 8.0)
		t.check(h.x <= 2.5, "(the resident of the %s is heard 8 m off by itself: %.1f s)" % [s.room, h.x])
		t.check(h.y <= h.x + 0.8, "%s: who comes, 8 m off, is hidden no longer than for a moment (%.1f s, alone %.1f)" % [s.name, h.y, h.x])
	# The key goes on for nine seconds: through that the Minder is heard before it is near enough for the toy to be hushed.
	for name: String in ["toy wind", "toy wind, nearly full"]:
		var s: Snd = _sounds()[name]
		var h := _hidden(s, 12.0)
		t.check(h.y <= h.x + 0.8, "%s: and 12 m off (%.1f s, alone %.1f)" % [name, h.y, h.x])
		# In the next room 8 m off, the toy hushed for it: the box is little to hear there, and stays as much.
		h = _hidden(s, Toys.View.QUIET_NEAR, Toys.View.QUIET_DB, true)
		t.check(h.y <= h.x + 0.8, "%s, hushed: and 8 m off behind a wall (%.1f s, alone %.1f)" % [name, h.y, h.x])
		t.note("%s, the Minder's box 8 m off behind a wall: longest without it %.1f s, alone %.1f; not hushed %.1f" % [name, h.y, h.x, _hidden(s, 8.0, 0.0, true).y])
	# No one-off goes on so long that it could hide a walk across a room.
	for s: Snd in _sounds().values():
		t.check(s.loops or (s.stream.get_length() - s.from) / s.pitch <= 3.1, "%s: over in three seconds (%.1f)" % [s.name, (s.stream.get_length() - s.from) / s.pitch])

# --- 5. the count, and the Minder near -----------------------------------------------------------------------------------------

## What stands at a toy hears it step back by the whole of it. Before SND1 the most it may play at stayed as it was, and
## beside the toy, where a sound stands at that, 12 dB less was only 7.
## Break: playthings_view.gd _place without `- quiet` on max_db, or _hush without its max_db line.
func test_a_hushed_toy_is_hushed_at_the_ear(t: T) -> void:
	for cue: String in ["note0", "wrong", "clatter", "bell", "done"]:
		var b := Toys._base(Toys._rec([0, 0, 0, 0]))
		var v := Toys._of(b)
		var full := _snd(cue, "playroom", v._play(cue))
		v.quiet = WakingToys.DUCK_DB
		var less := _snd(cue, "playroom", v._play(cue))
		t.check(absf(full.gain(1.0) - less.gain(1.0) - WakingToys.DUCK_DB) < 0.01, "%s: beside it %.1f dB less while the count is spoken" % [cue, full.gain(1.0) - less.gain(1.0)])
		t.check(float(_of(less)["loud"]) + less.gain(1.0) <= V - 9.0, "%s: well under the count (%.1f LU)" % [cue, float(_of(less)["loud"]) + less.gain(1.0) - V])
		b.free()
	var rec := Toys._rec([0, 0, 10, 1])
	var b := Toys._base(rec)
	var v := Toys._of(b)
	var before := _snd("wind", "playroom", v.winding).gain(1.0)
	b.resident = {"x": 10.0, "y": 0.0, "z": 25.0, "level": 0}
	for k in 30:
		b.update({"r": [rec]}, 0.02 * k, null, 0.02)
	t.check(absf(before - _snd("wind", "playroom", v.winding).gain(1.0) - Toys.View.QUIET_DB) < 0.01, "the key already turning, as the Minder comes: %.1f dB" % (before - _snd("wind", "playroom", v.winding).gain(1.0)))
	b.resident = null
	for k in 30:
		b.update({"r": [rec]}, 1.0 + 0.02 * k, null, 0.02)
	t.check(absf(before - _snd("wind", "playroom", v.winding).gain(1.0)) < 0.01, "and as loud as ever when it has gone")
	b.free()

# --- 6. eight at once -----------------------------------------------------------------------------------------------------------

## Three at my own chimes, one at a wrong note there, the other four at toys as near as two may stand (6 m), all within a
## fifth of a second: under the limiter's ceiling, so it takes nothing off whoever comes.
## Break: the wrong note back on the grabber's clang.
func test_eight_at_once(t: T) -> void:
	var long := int(1.5 * RATE)
	var sum := PackedFloat32Array()
	sum.resize(long)
	var at := 0
	for row: Array in [["toy note0", 1.0], ["toy note2", 1.0], ["toy note3", 1.0], ["toy wrong", 1.0], ["toy wind", 6.0], ["toy clatter", 6.0], ["toy bell", 6.0], ["toy done", 6.0]]:
		var s: Snd = _sounds()[row[0]]
		var x := _samples(s.stream, s.from, s.pitch, long / float(RATE) if s.loops else 0.0)
		# Straight ahead each ear has 3 dB less than the file.
		var k := db_to_linear(s.gain(row[1]) - 3.01)
		for i in mini(x.size(), long - at):
			sum[at + i] += x[i] * k
		at += int(0.025 * RATE)
	var peak := 0.0
	for v in sum:
		peak = maxf(peak, absf(v))
	t.check(linear_to_db(peak) <= Sfx.MASTER_CEILING, "eight at work: %.1f dBFS, the limiter's ceiling %.1f" % [linear_to_db(peak), Sfx.MASTER_CEILING])
	t.note("eight at work: %.1f dBFS" % linear_to_db(peak))

# --- 7. what it is doing ------------------------------------------------------------------------------------------------------------

## Break: _wind without its pitch line; without the let_go; _roll's tick at one pitch.
func test_a_toy_tells_what_it_is_doing(t: T) -> void:
	var rec := Toys._rec([0, 0, 0, 1])
	var b := Toys._base(rec)
	var v := Toys._of(b)
	var low := v.winding.pitch_scale
	var last := low
	for k in 100:
		rec["n"] = [0, 0, k, 1]
		b.update({"r": [rec]}, 0.09 * k, null, 0.09)
		t.check(v.winding.pitch_scale >= last, "it only goes up while it is wound")
		last = v.winding.pitch_scale
	t.check(last >= low * 1.3, "nearly full it sounds %.0f %% higher than at the start" % (100.0 * (last / low - 1.0)))
	var late := Toys._base(Toys._rec([0, 0, 60, 1]))
	t.check(absf(Toys._of(late).winding.pitch_scale - Toys.View.wind_pitch(Toys._rec([0, 0, 60, 1]))) < 1e-6, "one who comes late hears how far it is")
	late.free()
	rec["n"] = [0, 0, 60, 0]
	b.update({"r": [rec]}, 10.0, null, 0.02)
	t.eq([v.winding, _files(v)], [null, ["playthings_let_go.ogg"]], "let go before it is full: the pawl falls")
	b.free()
	# Finished, it pays instead.
	b = Toys._base(Toys._rec([0, 2, 99, 1]))
	b.update({"r": [Toys._rec([0, 3, 0, 0], "done", 10.0)]}, 10.0, null, 0.02)
	t.eq(_files(Toys._of(b)), [], "full: nothing falls")
	b.free()
	# The marble, all the way to the bell: a knock at each piece, each higher.
	rec = Toys._rec([1, 0, 0, 0, 4], "run", 0.0)
	b = Toys._base(rec)
	v = Toys._of(b)
	Toys._cue(b, "lever", 0.0)
	_hush(v)
	var pitches: Array[float] = []
	var ht := 0.0
	while ht < 3.0:
		ht += 0.05
		b.update({"r": [rec]}, ht, null, 0.05)
		for p: AudioStreamPlayer3D in _players(v):
			pitches.append(p.pitch_scale)
			p.free()
	t.check(pitches.size() == 4 and pitches[0] < pitches[1] and pitches[1] < pitches[2] and pitches[2] < pitches[3], "four pieces, four knocks, higher and higher %s" % str(pitches))
	b.free()
	# None of a toy's own sounds is one that means something else on this floor: the count's call to hide is a struck note.
	for cue: String in Toys.View.SOUNDS:
		t.check(not str(Toys.View.SOUNDS[cue][0]).begins_with("playroom/"), "%s: not one of the floor's own signals (%s)" % [cue, Toys.View.SOUNDS[cue][0]])

static func _files(v: Node) -> Array:
	return _players(v).map(func(p: AudioStreamPlayer3D) -> String: return p.stream.resource_path.get_file())

# --- 8. the Ward's own ----------------------------------------------------------------------------------------------------------

## The Rigger's weight on a line is what a crew hears of him first, and the Ward has it sound at least 3.35 s before his
## hand is in a room. Measured over 80 of his ways to a house: who can tell it 21 m off gets that on all but one of them,
## who can tell it only 16 m off misses it on nearly half. So it is told at 20 m, and nowhere from 5 m on quieter than it
## was before it was put on the base level (volume 0, unit size 5, max_db 3). No wall muffles it: the view plays it clear.
## Break: view.gd WARNING_UNIT 5.0.
## A rattle says at which door of the house the hand was stopped: told in every room of that house. Break: RATTLE_UNIT 3.0;
## and view.gd _door_rattle without its volume_db line.
func test_the_wards_warning_and_rattle(t: T) -> void:
	var view := Homes._view(8143, Homes.Layout.to_wire(Homes._homes()))
	var line := _snd("the Rigger's line", "ward", view.load_sound)
	t.check(_reach(line) >= 20, "his line is told from the hum at 20 m (%d)" % _reach(line))
	view.play_event({"type": "ward_hung", "id": "p1", "x": 0.0, "y": 0.0, "z": 0.0})
	view.play_event({"type": "ward_door_rattle", "house": 1, "door": 0, "x": 0.0, "y": 0.0, "z": 0.0, "t": 1.0})
	var hung: AudioStreamPlayer3D = null
	for p: AudioStreamPlayer3D in _players(view):
		if p != view.load_sound and p.stream == view.load_sound.stream:
			hung = p
	var rattle := _snd("a door's rattle", "ward", view.get_node("DoorRattle") as AudioStreamPlayer3D)
	for row: Array in [[line, 5.0, 42.0], [_snd("the line at a hanging", "ward", hung), 5.0, 42.0], [rattle, 3.0, 30.0]]:
		var s: Snd = row[0]
		t.eq([s.vol, s.top], [Sfx.BASE_DB, 0.0], "%s: on the base level, never louder than its file" % s.name)
		t.check(float(_of(s)["loud"]) + s.gain(1.0) <= V - 2.5, "%s: under the voice beside it (%.1f LU)" % [s.name, float(_of(s)["loud"]) + s.gain(1.0) - V])
		for d in range(int(row[1]), int(row[2])):
			var was := minf(linear_to_db(float(row[1]) / d), 3.0) + linear_to_db(1.0 - d / float(row[2]))
			t.check(absf(s.gain(d) - was) < 0.1, "%s: %d m off as loud as it was (%.1f, %.1f dB)" % [s.name, d, s.gain(d), was])
	t.note("his line: told to %d m" % _reach(line))
	# From any shut door to any room of its house, over some seeds.
	var most := 0.0
	for seed_value: int in [8143, 11, 502]:
		for house: Homes.House in Homes.Ward.new(seed_value, Homes._homes()).houses:
			for door: Dictionary in house.inner_doors:
				for room: StringName in house.areas:
					most = maxf(most, (house.to_world(door["at"]) + Vector3.UP).distance_to(house.to_world(house.areas[room]) + Vector3.UP * (1.65 - Homes.House.ARM_HEIGHT)))
	t.check(most > 3.0 and _over(rattle, most) >= 0.0, "told in every room of its house, %.1f m off at most (%.0f dB over the hum)" % [most, _over(rattle, most)])
	t.note("a rattle: told to %d m, its house's furthest room %.1f m" % [_reach(rattle), most])
	view.free()
