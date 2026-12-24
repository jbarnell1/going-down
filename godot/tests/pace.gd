# The rest a test takes between the steps of a room it runs over real sockets, so the machine has the time to carry
# the bytes from one end to the other. A step is to take at least so long on the real clock: what the step's own
# work took counts, and only what is left is slept (a run's step works for longer than the rest, so it sleeps none).
#   var began := Time.get_ticks_usec()    at the head of the step
#   Pace.rest(began, 2)                   at its end: the step has taken 2 ms at least
extends RefCounted

static func rest(began_usec: int, msec: int) -> void:
	var left := msec * 1000 - (Time.get_ticks_usec() - began_usec)
	if left > 0:
		OS.delay_usec(left)
