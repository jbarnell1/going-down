# SPD3: a floor put together a little at a time. Drawing a new floor took this screen up to two seconds in one frame, in
# which the car's picture stood still. All of it follows from the seed, so client/main.gd starts it on the ride, while the
# doors are shut, and does a few milliseconds of it a frame; the floor is put up when the car is there and all of it stands.
#
# How: the very functions that build a floor (client/level.gd build and the places' own dress) stop now and then on the line
#     if Pace.due(): await Pace.next()
# and go on from there in a later frame. Nothing else about them changes: the same calls in the same order, so the same
# nodes, the same meshes and the same random numbers. Called by anyone else (a test, a demo, a floor nobody made ahead) no
# such line ever stops, and they build in one go as they always did. No threads: a browser has none.
#
# The level is built outside the tree: nothing of it is drawn, heard or stepped before it is taken.
extends RefCounted

## The next part of the work may go on.
signal go

## The work being done this very moment, or null: only then does due() ever say yes.
static var _now: Object = null
static var _until := 0
## Tests and measurements: with a list here, every stretch between two stops is noted as [microseconds, where it ended].
static var trace: Variant = null
static var _trace_from := 0

## Whether the frame's share of the work is used up.
static func due() -> bool:
	if _now == null:
		return false
	var t := Time.get_ticks_usec()
	if trace is Array:
		var at: Array = get_stack()
		(trace as Array).append([t - _trace_from, "%s:%s" % [str(at[1]["source"]).get_file(), str(at[1]["line"])] if at.size() > 1 else "?"])
		_trace_from = t
	return t >= _until

## What to wait for once due() has said yes.
static func next() -> Signal:
	return _now.get(&"go")

var _steps: Array[Callable] = []
var _begun := false
## All of it is done; a script error in the middle leaves this false for good (see finish).
var done := false
## How many frames it took, and the microseconds of the longest (tests).
var turns := 0
var longest := 0

## `steps`: what to do, in order; a step may stop and go on by the lines above.
func _init(steps: Array[Callable]) -> void:
	_steps = steps

## Works for `us` microseconds, a little over at the most by the longest stretch without a stop. True once all is done.
func work(us: int) -> bool:
	if done:
		return true
	var from := Time.get_ticks_usec()
	_now = self
	_until = from + us
	_trace_from = from
	if _begun:
		go.emit()
	else:
		_begun = true
		_run()
	_now = null
	turns += 1
	longest = maxi(longest, Time.get_ticks_usec() - from)
	return done

## All that is left, now. False if it cannot be finished (then the floor is built from nothing, as it always was).
func finish() -> bool:
	return work(1 << 40)

func _run() -> void:
	for step: Callable in _steps:
		await step.call()
		if due():
			await next()
	done = true
