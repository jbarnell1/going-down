# The Orderly's trolley as it is heard: when it squeaks, how the roll comes and goes, and how far the breath steps back
# under it. One of these for each trolley (client/sfx.gd the first Orderly's, client/orderly_view.gd the second's,
# client/split_view.gd the one that is not there), so all of them follow the same timing. Sound only: the rules, what the
# host counts as heard and the instrument know nothing of it.
#
# A cue is a short swell of the roll with one squeak in it. The first comes as an approach begins; after it the roll
# sinks to next to nothing for a long, uneven way (so many metres rolled, from the floor's seed), then another cue. Until
# this Orderly could first have been seen, a cue also falls just before that could happen (`ahead`: air_sound.gd
# sight_ahead), if the last one is a while ago: it is heard before it is seen however long the way was.
#
# Standing still, looked at or silent under the rules it is silent at once. The way rolled, the swell and the squeak
# wait meanwhile and go on from there: a stop and start, a glance or a gap in the packets brings nothing back. Only
# after PAUSE_S of silence does the next move count as a new approach.
extends RefCounted

## The files (assets_src/sfx/orderly/make_wheels.sh): the roll with no squeak left in it, and single squeaks.
const ROLL := "orderly/trolley_roll_soft"
const SQUEAKS: Array[String] = ["orderly/trolley_squeak_1", "orderly/trolley_squeak_2", "orderly/trolley_squeak_3"]
## dB on the trolley's own level (Sfx.trolley_db): the roll at the top of a swell, a squeak, and how much lower the roll
## lies between the cues.
const ROLL_DB := -4.0
const SQUEAK_DB := -7.0
## Through a wall the trolley is played louder for the top the filter takes (Sfx.MUFFLED_DB). The roll has little there to
## lose and gives a part of that back, or a wall would make it louder.
const WALL_ROLL_DB := -2.0
const LULL_DB := -22.0
## A cue (seconds): the roll is up after RISE, begins to sink at HOLD, has sunk at CUE_S; the squeak comes at SQUEAK_AT.
const RISE := 0.6
const HOLD := 2.0
const CUE_S := 3.0
const SQUEAK_AT := 0.75
## The way rolled between two cues (metres; 6 to 14 s at the Orderly's 3.7 m/s), and never less than GAP_MIN_S.
const GAP_M := Vector2(22.0, 52.0)
const GAP_MIN_S := 6.0
## The first cue comes when the trolley is this near (the rules' gain: about 29 m by the way in the open, 20 m from the
## other storey), or before that if the sight comes first (across the atrium, down a long corridor).
const FIRST_FROM := 0.02
## A cue before any sight is never fainter than at this gain, where it can still be told from the hum: gain_now().
const FIRST_GAIN := 0.08
## As its first possible sight comes near a cue falls early, unless the lull has only just begun (the last cue will do).
const SIGHT_QUIET_S := 3.0
## Silent this long, the next move is a new approach.
const PAUSE_S := 8.0
## Two trolleys: seconds between a squeak of one and a squeak of the other, at least.
const APART_S := 1.2
## The breath's step back follows the swell no faster than this (of its whole depth, per second).
const DUCK_RATE := 2.5

## How much of the swell sounds now (0 in the lull and when silent, 1 at its top).
var level := 0.0
## How far the breath steps back under it now (0 to 1): `level`, without a jump when the wheels stop.
var duck := 0.0
## The cues begun and the squeaks sounded since reset() (tests, mix_check).
var cues := 0
var squeaks := 0

var _key := ""
var _off := INF            # seconds silent
var _cue := -1.0           # seconds into the cue, or -1 in the lull
var _squeaked := false     # this cue's squeak is spent
var _first := true         # the approach's first cue is still to come
var _sighted := false      # it could have been seen on this approach
var _warns := false        # this cue comes before any sight of it
var _near := false         # the sight was already near last frame
var _metres := 0.0         # rolled in this lull
var _seconds := 0.0        # and for how long
var _gap := GAP_M.x
var _hush := 0.0           # no squeak for so long: the other one just did
var _due := false          # a squeak to play this frame
var _roll_at := 0.0        # where the roll's loop stopped
var _other: WeakRef = null
var _takes: Array[AudioStream] = []

## A new floor (or a new phantom): `seed_text` and `depth` the floor's, `which` the trolley (0 the first Orderly's, 1 the
## second's, 2 the one that is not there).
func reset(seed_text: String, depth: int, which: int) -> void:
	_key = "%s:%d:wheels:%d" % [seed_text, depth, which]
	level = 0.0
	duck = 0.0
	cues = 0
	squeaks = 0
	_off = INF
	_cue = -1.0
	_due = false
	_hush = 0.0
	_begin()

## The two trolleys of one floor keep out of each other's way.
func pair(other: RefCounted) -> void:
	_other = weakref(other)
	other.set("_other", weakref(self))

func _begin() -> void:
	_first = true
	_sighted = false
	_near = false
	_cue = -1.0
	_metres = 0.0
	_seconds = 0.0

## One frame. `on`: the wheels sound at all; `gain`: the rules' (through the air); `speed` m/s; `clear`: nothing stands
## between it and the ear; `ahead`: nothing will, a few steps on.
func step(delta: float, on: bool, gain: float, speed: float, clear: bool, ahead: bool) -> void:
	_due = false
	_hush = maxf(0.0, _hush - delta)
	if on:
		if _off >= PAUSE_S:
			_begin()
		_off = 0.0
		if _cue < 0.0:
			_metres += maxf(0.0, speed) * delta
			_seconds += delta
			if _cue_due(gain, clear, ahead):
				_start()
		else:
			_cue += delta
		_near = ahead
		if clear:
			_sighted = true
		if _cue >= SQUEAK_AT and _cue < HOLD and not _squeaked and _hush <= 0.0:
			_squeaked = true
			_due = true
			squeaks += 1
			var o := _pal()
			if o != null:
				o.set("_hush", APART_S)
		if _cue >= CUE_S:
			_cue = -1.0
			_metres = 0.0
			_seconds = 0.0
		level = smoothstep(0.0, RISE, _cue) * (1.0 - smoothstep(HOLD, CUE_S, _cue)) if _cue >= 0.0 else 0.0
	else:
		_off += delta
		level = 0.0
	duck = move_toward(duck, level, DUCK_RATE * delta)

func _cue_due(gain: float, clear: bool, ahead: bool) -> bool:
	if _first:
		return gain >= FIRST_FROM or clear or ahead
	# Only as it comes near and not later: a cue in the very moment it is seen would warn nobody.
	if ahead and not _near and not _sighted and _seconds >= SIGHT_QUIET_S:
		return true
	var o := _pal()
	return _metres >= _gap and _seconds >= GAP_MIN_S and (o == null or float(o.get("level")) <= 0.0)

func _start() -> void:
	_first = false
	_warns = not _sighted
	_cue = 0.0
	_squeaked = false
	cues += 1
	_gap = lerpf(GAP_M.x, GAP_M.y, _draw("gap"))

## 0 to 1 from the floor's seed, for this cue of this trolley.
func _draw(what: String) -> float:
	return float(("%s:%s:%d" % [_key, what, cues]).hash() % 1000) / 999.0

func _pal() -> RefCounted:
	return _other.get_ref() as RefCounted if _other != null else null

## The gain to play it at: the rules', but a warning is never too faint to be one.
func gain_now(gain: float) -> float:
	return maxf(gain, FIRST_GAIN * level) if _warns and gain > 0.0 else gain

## dB on the trolley's level for the roll now.
func roll_db() -> float:
	return ROLL_DB + LULL_DB * (1.0 - level)

## Plays what step() decided. `db`: the trolley's level here; `wall`: through one; `squeak_db`: on top of it, for a stand-in.
func sound(roll: AudioStreamPlayer3D, squeak: AudioStreamPlayer3D, on: bool, db: float, wall := false, squeak_db := 0.0) -> void:
	if not on:
		if roll.playing:
			_roll_at = roll.get_playback_position()
			roll.stop()
		if squeak.playing:
			squeak.stop()
		return
	roll.volume_db = db + roll_db() + (WALL_ROLL_DB if wall else 0.0)
	if roll.stream != null and not roll.playing:
		roll.play(_roll_at)
	squeak.volume_db = db + SQUEAK_DB + squeak_db
	if _due:
		if not _takes.is_empty():
			squeak.stream = _takes[(_key.hash() + squeaks) % _takes.size()]
		if squeak.stream != null:
			squeak.play()

## The files on the two players (what is missing stays as the caller made it).
func dress(roll: AudioStreamPlayer3D, squeak: AudioStreamPlayer3D, dir: String) -> void:
	_takes.clear()
	for f: String in SQUEAKS:
		var st := _file(dir + f, false)
		if st != null:
			_takes.append(st)
	if not _takes.is_empty():
		squeak.stream = _takes[0]
	var r := _file(dir + ROLL, true)
	if r != null:
		roll.stream = r

static func _file(path: String, loop: bool) -> AudioStream:
	if not ResourceLoader.exists(path + ".ogg"):
		return null
	var st := load(path + ".ogg") as AudioStreamOggVorbis
	if st != null:
		st.loop = loop
	return st
