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
# One creak while it stands (HEAR1; stand()): a standing trolley has no cue, so whoever walks up to one hears a single
# soft squeak as the way to it gets short (air_sound.gd STAND_M, the same storey), or as the line to it opens (HEAR2:
# SIGHT_M, a few steps before it does), before their first sight of it. Each screen has its own, and one is all: it is
# spent by the first sight within SIGHT_M on that storey. One who has had it in the open from further off, too far to make
# it out, hears it as they come within SIGHT_M. Only if this listener never saw it, went a long way off (AWAY_M) and stayed
# away (AWAY_S) is a walk back a new meeting with a new creak. A creak that has begun rings out, seen or not. If it starts
# to roll within PAUSE_S of the creak, that was the squeak of its first cue: the roll swells and nothing squeaks twice.
#
# Standing still, looked at or silent under the rules it is silent at once. The way rolled, the swell and the squeak
# wait meanwhile and go on from there: a stop and start, a glance or a gap in the packets brings nothing back. Only
# after PAUSE_S of silence does the next move count as a new approach.
extends RefCounted

const AirSound = preload("res://client/air_sound.gd")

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
## The creak of a standing trolley: its level (dB on the trolley's), lower and slower than a rolling one's squeak, and always
## the same take: the longest, which keeps most of itself through a wall.
const STAND_DB := -8.0
const STAND_PITCH := 0.8
const STAND_TAKE := 1
## A new meeting for somebody who has not seen it: this far off by the way, or on the other storey, for so long.
const AWAY_M := 20.0
const AWAY_S := 30.0
## The way a listener is moving: from one place to the next this far on (metres), forgotten after so many seconds without.
const HEADING_M := 0.05
const HEADING_S := 0.15
## The line to it is worked out this often (seconds), while a creak is still to come.
const LOOK_S := 0.1
## A look at it from beyond SIGHT_M counts as going on for so long (seconds).
const FAR_S := 0.5
## LISTEN1: a creak may fall while a spoken line of four seconds runs once the listener is this near in a straight line: the
## 24 m of air_sound.gd SIGHT_M, the 3 m ahead, and what they walk meanwhile.
const COMING_M := 40.0
## How long a creak sounds (seconds), and how long after it nothing is said.
const CREAK_S := 0.55
const CLEAR_S := 0.6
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
## The creaks since reset(), and whether one sounds now (and through a wall).
var creaks := 0
var creaking := false
var creak_wall := false
## LISTEN1: whether a creak is still to come and may fall soon, and whether this listener first saw it from close by.
var coming := false
var seen_close := false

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
var _met := false          # this listener has seen it on their storey
var _creaked := false      # the creak of this meeting is spent
var _since := INF          # seconds since the creak
var _quiet := INF          # seconds since a cue
var _away := 0.0           # seconds far from it since the creak
var _far := INF            # seconds since this listener last had it in the open from beyond SIGHT_M
var _looked := INF         # seconds since the line to it was worked out
var _place := Vector2.INF  # where the listener was, for heading()
var _way := Vector2.ZERO
var _still := INF          # seconds since they moved on from there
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
	creaks = 0
	creaking = false
	coming = false
	seen_close = false
	_met = false
	_creaked = false
	_since = INF
	_quiet = INF
	_away = 0.0
	_far = INF
	_looked = INF
	_place = Vector2.INF
	_still = INF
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
	coming = false
	_hush = maxf(0.0, _hush - delta)
	_since += delta
	_still += delta
	_far += delta
	_looked += delta
	_quiet = 0.0 if _cue >= 0.0 and on else _quiet + delta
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
	_quiet = 0.0
	_cue = 0.0
	_squeaked = _since < PAUSE_S
	cues += 1
	_gap = lerpf(GAP_M.x, GAP_M.y, _draw("gap"))

## Whether a standing trolley can still creak for this listener (else its caller need not measure the way).
func can_creak() -> bool:
	return not _met

## Whether to work out the line to it in this frame (air_sound.gd standing()).
func may_look() -> bool:
	if _creaked or _looked < LOOK_S:
		return false
	_looked = 0.0
	return true

## LISTEN1: whether its creak sounds now or has only just rung out.
func rings() -> bool:
	return _since < CREAK_S + CLEAR_S

## The direction the listener is really moving in, given where they are each frame (zero: standing, or put elsewhere).
func heading(x: float, z: float) -> Vector2:
	var on := Vector2(x, z) - _place
	if not on.is_finite() or on.length() > 1.0:
		_place = Vector2(x, z)
		_still = INF
	elif on.length() >= HEADING_M:
		_place = Vector2(x, z)
		_way = on.normalized()
		_still = 0.0
	return _way if _still < HEADING_S else Vector2.ZERO

## The frame of a trolley that may be standing, after step(): true as its creak falls. `sq` (air_sound.gd with_stand()):
## "seen" (this listener's first sight of it), "far" (it is looked at from too far off for one), "stand" (standing()) while
## it stands and may creak, nothing otherwise.
func stand(delta: float, sq: Dictionary, rolling: bool) -> bool:
	if bool(sq.get("far", false)):
		_far = 0.0
	if _met:
		return false
	# In view already, it does not creak; only for one who has walked up to it with the line open all the way it does, as
	# they come near enough to make it out.
	_met = bool(sq.get("seen", false))
	seen_close = _met and bool(sq.get("close", false))
	var at: Dictionary = sq.get("stand", {})
	if at.is_empty() or _met and _far > FAR_S:
		return false
	var walk := float(at["walk"])
	if _creaked:
		_away = _away + delta if walk >= AWAY_M and bool(at.get("apart", true)) else 0.0
		if _away >= AWAY_S:
			_creaked = false
	coming = not _met and not _creaked and not rolling and _quiet >= PAUSE_S and float(at.get("line", INF)) <= COMING_M
	if _creaked or rolling or walk > AirSound.STAND_M and not bool(at.get("sight", false)) or float(at["gain"]) <= 0.0 or _hush > 0.0 or _quiet < PAUSE_S:
		return false
	_creaked = true
	_away = 0.0
	_since = 0.0
	creaks += 1
	creak_wall = bool(at["muffled"])
	var o := _pal()
	if o != null:
		o.set("_hush", APART_S)
	return true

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
	if creaking and (not squeak.playing or _due):
		creaking = false
	if not on:
		if roll.playing:
			_roll_at = roll.get_playback_position()
			roll.stop()
		if squeak.playing and not creaking:
			squeak.stop()
		return
	roll.volume_db = db + roll_db() + (WALL_ROLL_DB if wall else 0.0)
	if roll.stream != null and not roll.playing:
		roll.play(_roll_at)
	if not creaking:
		squeak.volume_db = db + SQUEAK_DB + squeak_db
	if _due:
		if not _takes.is_empty():
			squeak.stream = _takes[(_key.hash() + squeaks) % _takes.size()]
		if squeak.stream != null:
			squeak.play()

## Plays the creak stand() told of. `db`: the trolley's level there (BASE_DB and trolley_db).
func creak(squeak: AudioStreamPlayer3D, db: float) -> void:
	if not _takes.is_empty():
		squeak.stream = _takes[mini(STAND_TAKE, _takes.size() - 1)]
	if squeak.stream == null:
		return
	squeak.pitch_scale = STAND_PITCH
	squeak.volume_db = db + STAND_DB
	squeak.play()
	creaking = true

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
