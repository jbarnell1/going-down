# POL-C: words in the voice that outlive what they describe (client/announcer.gd, the one queue). A danger line waits up
# to 30 s behind a long line, so "YOU ARE DOWN. A FRIEND MUST HOLD F BESIDE YOU." could be said after a friend had
# already got the player up. Proved here, with the announcer's test clock:
#   1. My down hint is dropped from the queue on my "healed" and on my "out", and cut when it is being said.
#   2. The crew's down hint stays while a crewmate is still down, and goes when nobody else is.
#   3. The other lines that can outlive their state: the car's lines once it has left, the call once it has come, the
#      Tenant's countdown once it has arrived, the Ward's lift lines once a later one says otherwise, "please cut them
#      down" once nobody is on hold, everything about a floor once the crew rides away.
#   4. A player taken out after a danger's down (a fall, a hang) is never announced with the line that says the staff
#      found them; after a resident's down that line is still dealt.
# Each was proved able to fail by a one-line break in client/announcer.gd (see the POL-C report).
extends RefCounted

const T = preload("res://tests/t.gd")
const AnnouncerScript = preload("res://client/announcer.gd")

static func _ann(seed_text: String, place := "clinic") -> Node:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json"))
	var a: Node = AnnouncerScript.new()
	a.fake = true
	a.persist = false
	a.clock_ms = 0
	a.my_id = "me"
	a.place = place
	a._rng.seed = hash(seed_text)
	a.use_manifest(m if m is Dictionary else {})
	a.start_run(true, "night-" + seed_text)
	a.queue.clear()
	a.clock_ms = 20000
	a.update()
	# Every hint as though new tonight (the gate's own days and spacing are prop_hints' business).
	a.hints.enabled = true
	return a

static func _queued(a: Node, moment: String) -> bool:
	return a.queue.any(func(q: Dictionary) -> bool: return str(q.moment) == moment)

static func _said(a: Node, moment: String) -> bool:
	return a.history.any(func(h: Dictionary) -> bool: return str(h["moment"]) == moment)

static func _run(a: Node, ms: int) -> void:
	var end: int = a.clock_ms + ms
	while a.clock_ms < end:
		a.clock_ms += 50
		a.update()
		a.shown()

## A long line is being said: "banked" (priority 4) holds the queue so the down hint waits behind it.
static func _busy_with_long_line(a: Node) -> void:
	a.request("wipe", 9000)
	a.update()

func test_my_down_hint_goes_when_i_am_up(t: T) -> void:
	for how: String in ["healed", "out"]:
		var a := _ann("down-me-" + how)
		_busy_with_long_line(a)
		t.check(str(a.current.get("moment", "")) == "wipe", "%s: a long line is being said first" % how)
		a.on_events([{"type": "downed", "t": 1.0, "playerId": "me", "by": "catch"}])
		var queued := _queued(a, "hint_down_you")
		t.check(queued, "%s: my down hint waits in the queue behind it" % how)
		if not queued:
			a.free()
			continue
		a.on_events([{"type": how, "t": 2.0, "playerId": "me", "by": "pal"}])
		t.check(not _queued(a, "hint_down_you"), "%s: my down hint is dropped once I am %s" % [how, how])
		_run(a, 40000)
		t.check(not _said(a, "hint_down_you"), "%s: and never said afterwards" % how)
		a.free()

func test_my_down_hint_is_cut_when_i_get_up_mid_line(t: T) -> void:
	var a := _ann("down-cut")
	a.on_events([{"type": "downed", "t": 1.0, "playerId": "me", "by": "danger"}])
	_run(a, 600)
	t.check(str(a.current.get("moment", "")) == "hint_down_you", "my down hint is being said (%s)" % str(a.current.get("moment", "")))
	t.check(a.shown() != "", "and captioned")
	a.on_events([{"type": "healed", "t": 2.0, "playerId": "me", "by": "pal"}])
	t.check(a.current.is_empty(), "my getting up cuts it")
	t.eq(a.shown(), "", "and its caption goes with it")
	a.free()

func test_crew_down_hint_stays_while_someone_is_down(t: T) -> void:
	var a := _ann("down-crew")
	_busy_with_long_line(a)
	a.on_events([{"type": "downed", "t": 1.0, "playerId": "p2", "by": "catch"}, {"type": "downed", "t": 1.0, "playerId": "p3", "by": "danger"}])
	t.check(_queued(a, "hint_down_crew"), "the crew's down hint waits")
	a.on_events([{"type": "healed", "t": 2.0, "playerId": "p2", "by": "me"}])
	t.check(_queued(a, "hint_down_crew"), "one crewmate up, another still down: the hint stays")
	a.on_events([{"type": "out", "t": 3.0, "playerId": "p3"}])
	t.check(not _queued(a, "hint_down_crew"), "nobody else down: the hint goes")
	# My own down does not keep the crew's hint (it is about someone else).
	var b := _ann("down-crew-b")
	_busy_with_long_line(b)
	b.on_events([{"type": "downed", "t": 1.0, "playerId": "p2", "by": "catch"}, {"type": "downed", "t": 1.0, "playerId": "me", "by": "catch"}])
	b.on_events([{"type": "healed", "t": 2.0, "playerId": "p2", "by": "p4"}])
	t.check(not _queued(b, "hint_down_crew"), "only I am still down: the crew's hint goes")
	t.check(_queued(b, "hint_down_you"), "and mine stays")
	a.free()
	b.free()

func test_car_and_call_lines_go_with_the_car(t: T) -> void:
	var a := _ann("car")
	_busy_with_long_line(a)
	a.request("arrived", 9000)
	a.request("called", 9000)
	t.check(_queued(a, "arrived") and _queued(a, "called"), "the car's lines wait")
	a.on_events([{"type": "carLeft", "t": 1.0, "reason": "unloaded"}])
	t.check(not _queued(a, "arrived"), "the car gone: 'your car is here' is dropped")
	t.check(not _queued(a, "called"), "the car gone: 'your car is on its way' is dropped")
	a.request("called", 9000)
	a.on_events([{"type": "carArrived", "t": 2.0}])
	t.check(not _queued(a, "called"), "the car here: 'on its way' is dropped")
	a.free()

func test_tenant_countdown_goes_when_it_arrives(t: T) -> void:
	var a := _ann("tenant")
	a.tenant_beat("tenant_one", 10)
	t.check(a.shown() != "", "the one-minute beat shows (a caption: no recording)")
	a.on_events([{"type": "tenantArrived", "t": 1.0, "quotaMet": false}])
	t.check(not a.shown().contains("one minute"), "the Tenant here: 'one minute' is gone (%s)" % a.shown())
	a.free()

func test_ward_lines_go_when_a_later_one_says_otherwise(t: T) -> void:
	var a := _ann("ward")
	_busy_with_long_line(a)
	a.ward_line("ward_lift_last_minute")
	a.ward_line("ward_lift_returned")
	t.check(not _queued(a, "ward_lift_last_minute"), "the lift back: 'one minute until collection' is dropped")
	a.ward_line("ward_lift_closed")
	t.check(not _queued(a, "ward_lift_returned"), "the doors shut: 'step aboard' is dropped")
	a.ward_line("ward_hung")
	a.ward_line("ward_hung")
	a.ward_line("ward_cut")
	t.check(_queued(a, "ward_hung"), "one of two still on hold: 'please cut them down' stays")
	a.ward_line("ward_cut")
	t.check(not _queued(a, "ward_hung"), "nobody on hold: 'please cut them down' is dropped")
	a.free()

func test_a_floor_left_behind_says_nothing(t: T) -> void:
	var a := _ann("floor")
	_busy_with_long_line(a)
	a.on_events([{"type": "downed", "t": 1.0, "playerId": "p2", "by": "catch"}])
	a.request("quota", 9000)
	a.on_events([{"type": "rodeDown", "t": 2.0, "depth": 3}])
	t.check(not _queued(a, "hint_down_crew"), "the floor left: its down hint is dropped")
	t.check(not _queued(a, "quota"), "the floor left: its quota line is dropped")
	a.free()

func test_a_danger_out_never_blames_the_staff(t: T) -> void:
	var staff_after_danger := 0
	var staff_after_catch := 0
	for i in 60:
		var a := _ann("taken-%d" % i)
		a.on_events([{"type": "downed", "t": 1.0, "playerId": "p2", "by": "danger"}])
		a.queue.clear()
		a.on_events([{"type": "out", "t": 2.0, "playerId": "p2"}])
		for q: Dictionary in a.queue:
			if str(q.moment) == "taken" and AnnouncerScript.STAFF_TAKEN.has(str(q.id)):
				staff_after_danger += 1
		a.queue.clear()
		a.on_events([{"type": "downed", "t": 3.0, "playerId": "p3", "by": "catch"}])
		a.queue.clear()
		a.on_events([{"type": "out", "t": 4.0, "playerId": "p3"}])
		for q: Dictionary in a.queue:
			if str(q.moment) == "taken" and AnnouncerScript.STAFF_TAKEN.has(str(q.id)):
				staff_after_catch += 1
		a.free()
	t.eq(staff_after_danger, 0, "after a danger's down, never 'the staff have found one of you'")
	t.check(staff_after_catch > 0, "after a resident's catch it is still dealt (%d of 60)" % staff_after_catch)
