# AV7A: "PLEASE KEEP YOUR ARMS, LEGS AND HOPES INSIDE THE CAR. GOING DOWN SHORTLY." is said while the car is shut.
#   1. It is never the greeting of a run or of a morning (which is said as the doors open), and is still dealt on rides.
#   2. Said, it is over before the doors open; when something else holds the voice too long, another ride line is said.
#   3. Doors that open early (a shorter ride, a late screen) end it at once, and nothing brings it back on the floor.
extends RefCounted

const T = preload("res://tests/t.gd")
const AnnouncerScript = preload("res://client/announcer.gd")
const Stale = preload("res://tests/test_stale_lines.gd")
const LEFT := [{"type": "carLeft", "reason": "ride", "t": 1.0}]
const OPEN := [{"type": "doorsOpened", "reason": "arrival", "depth": 4, "t": 9.0}]

static func _joke(a: Node) -> Array:
	return a.history.filter(func(h: Dictionary) -> bool: return str(h.id) == "board_5")

func test_never_the_greeting_and_still_said_on_the_way_down(t: T) -> void:
	var a := Stale._ann("joke-deck")
	var greetings := {}
	for i in 40:
		greetings[a._deal("board")] = true
	t.eq(greetings.size(), 4, "four greetings are dealt: %s" % str(greetings.keys()))
	t.check(not greetings.has("board_5"), "the joke is not one of them")
	var rides := {}
	for i in 40:
		rides[a._deal("ride")] = true
	t.check(rides.has("board_5") and rides.size() == 5, "it is one of the ride's lines: %s" % str(rides.keys()))
	a.free()

func test_said_it_is_over_before_the_doors_open(t: T) -> void:
	var a := Stale._ann("joke-time")
	a.decks["ride"] = ["board_5", "ride_4"]
	a.on_events(LEFT)
	Stale._run(a, AnnouncerScript.CAR_SHUT_MS)
	var said := _joke(a)
	t.check(said.size() == 1 and int(said[0].end) > 0, "said as the car leaves, and over within the ride (%s)" % str(said))
	a.free()
	# For the recordings themselves: each fits the ride.
	for v: String in ["bella", "brian"]:
		var stream := load("res://assets/voice/%s/board_5.mp3" % v) as AudioStream
		t.check(stream != null and stream.get_length() * 1000.0 < AnnouncerScript.CAR_SHUT_MS - 200, "%s's recording fits the ride" % v)
	# The voice is busy for the first seconds: another of the ride's lines.
	var b := Stale._ann("joke-late")
	b.decks["ride"] = ["board_5", "ride_4"]
	b.on_events(LEFT)
	b.hold_lines(2000)
	Stale._run(b, 3000)
	t.check(_joke(b).is_empty() and Stale._said(b, "ride"), "too late to be over in time: another ride line (%s)" % str(b.current.get("id", "")))
	b.free()

func test_the_doors_end_it(t: T) -> void:
	var a := Stale._ann("joke-cut")
	a.decks["ride"] = ["board_5", "ride_4"]
	a.on_events(LEFT)
	Stale._run(a, 2000)
	t.check(str(a.current.get("id", "")) == "board_5", "it is being said")
	a.on_events(OPEN)
	t.check(a.current.get("id", "") != "board_5" and not a.shown().contains("HOPES") and not a.shown().contains("hopes"), "the doors open early: it stops, caption and all")
	Stale._run(a, 12000)
	t.eq(_joke(a).size(), 1, "and does not come back on the floor")
	a.free()
	# Talked over (the intercom's hush says a line again from its start): not again, there is no time for it.
	var b := Stale._ann("joke-hush")
	b.decks["ride"] = ["board_5", "ride_4"]
	b.on_events(LEFT)
	Stale._run(b, 1000)
	t.check(b.hush(), "the crew talks over it: hushed")
	Stale._run(b, 12000)
	t.eq(_joke(b).size(), 1, "it is not started again when it could not be over in time")
	b.free()
