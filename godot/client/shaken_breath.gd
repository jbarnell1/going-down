# When a shaken player's own breath is heard (client/sfx.gd plays it; only this player hears it, and no rule knows of it).
# GASP1: it used to be the winded loop without an end, over everything that could be coming. Now it is a few whole
# breaths of the same recording, quieter, and then a silence nobody can count: which breath it begins with, how many
# follow and how long the silence is are each drawn on their own.
#
# It is the winded loop's own player and recording, so the two can never sound at once. A player who really is out of
# breath while a phrase is on goes on in the same breath, and the phrase's level is let go at its last pause. No phrase
# begins while real exertion is heard.
#
# A phrase ends only inside a pause between two breaths. A frame too long to catch the pause lets one more breath be
# drawn instead of cutting into it. Steady again, the phrase is breathed out and nothing follows. Caught, down or off
# the floor (OUT) it stops at once, as the loop does.
extends RefCounted

## What sfx.update is told of the nerve.
enum { OUT, STEADY, SHAKEN }

## player/breath_winded.ogg (seconds): its length, and the pauses between its three breaths, measured above 100 Hz: 15 dB
## or more under the breaths, and ending early enough for the mixer's last block. The third breath runs over the join.
const LENGTH := 5.5
const PAUSES: Array[Vector2] = [Vector2(1.47, 1.56), Vector2(3.22, 3.29), Vector2(5.0, 5.15)]
## Where a phrase begins after each pause: where the recording crosses zero, for the player starts at full level and would
## click anywhere else (there is a rumble under the breaths).
const STARTS: Array[float] = [1.55014, 3.26583, 5.15787]
## The same for the stand-in made in code when the file is missing (sfx.gd _breathing).
const MADE_LENGTH := 1.6
const MADE_PAUSES: Array[Vector2] = [Vector2(0.45, 0.75), Vector2(1.25, 1.55)]
const MADE_STARTS: Array[float] = [0.79, 1.59]

## dB on what being shaken sounded like as a loop.
const QUIETER_DB := -6.0
## The silence after a phrase (seconds), and how the draw leans: under 1 towards the long ones.
const GAP := Vector2(1.0, 14.0)
const GAP_LEAN := 0.75
## The first breath after the nerve has gone comes within this.
const FIRST_S := 1.5
## How often a phrase is one breath, two, or three.
const BREATHS: Array[float] = [0.45, 0.35, 0.2]

var rng := RandomNumberGenerator.new()
## A phrase is on, and the place in the recording it began at.
var on := false
var from := 0.0
## Seconds of silence still to come.
var wait := 0.0
var _length := LENGTH
var _pauses := PAUSES
var _starts := STARTS
var _was := OUT
var _real := false
var _left := 0        # pauses still to pass, the last one included
var _next := 0        # the pause that comes next
var _begun := false   # the player has been seen under way

func _init() -> void:
	rng.randomize()

func use_made() -> void:
	_length = MADE_LENGTH
	_pauses = MADE_PAUSES
	_starts = MADE_STARTS

## One frame. `real`: the loop sounds for real exertion. `playing` and `at`: the player as it is now.
func step(delta: float, nerve: int, real: bool, playing: bool, at: float) -> void:
	var real_over := _real and not real
	_real = real
	if nerve == OUT:
		on = false
		wait = 0.0
		_was = OUT
		return
	if on:
		_follow(playing, at)
	elif not real:   # (so no phrase begins over it)
		wait = maxf(0.0, wait - delta)
	if real_over and nerve == SHAKEN:
		wait = _gap()
	if nerve == SHAKEN and _was != SHAKEN and wait <= 0.0:
		wait = rng.randf() * FIRST_S
	_was = nerve
	if nerve == SHAKEN and not on and wait <= 0.0:
		_begin()

func _begin() -> void:
	var p := rng.randi_range(0, _pauses.size() - 1)
	from = _starts[p]
	_next = (p + 1) % _pauses.size()
	var r := rng.randf()
	_left = 1 if r < BREATHS[0] else (2 if r < BREATHS[0] + BREATHS[1] else 3)
	on = true
	_begun = false

func _follow(playing: bool, at: float) -> void:
	# Until the mixer has taken it up a new player says 0.
	if playing and not _begun and at == 0.0:
		return
	_begun = true
	var past := fposmod(at - _pauses[_next].x, _length)
	var inside := past <= _pauses[_next].y - _pauses[_next].x
	if playing and not inside and past > _length * 0.5:
		return   # not there yet
	_left -= 1
	_next = (_next + 1) % _pauses.size()
	if not playing or _left <= 0 and inside:
		on = false
		wait = _gap()
	_left = maxi(_left, 1)

func _gap() -> float:
	return GAP.x * pow(GAP.y / GAP.x, pow(rng.randf(), GAP_LEAN))
