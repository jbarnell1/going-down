# FT1: the voice in the first stretch of a night, played through the game's own room (tests/first_night.gd):
#   1. On the practice floor the lines about the car, BANK and DOWN, and the day are neither asked for nor counted.
#   2. The first real floor opens with the job line, for a crew that rode down at once and for one that took its time;
#      the Tenant's line comes after it has ended, and still in good time. Alone and in a crew of two.
#   3. BANK and DOWN are explained at the first boarding where BANK is open, not before.
#   4. As the doors open at home, after the banked line, where to spend: once, before the bed line, and not when the
#      windows are shut; its second version only when the windows that train are open too.
#   5. My own down line asks for a friend only while one is on their feet, and stops when none is.
# With FT1_LINES set to a file, test_dump also writes every line asked for and spoken, with its time.
extends RefCounted

const T = preload("res://tests/t.gd")
const Night = preload("res://tests/first_night.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const AnnouncerScript = preload("res://client/announcer.gd")

const NOT_ON_PRACTICE: Array[String] = ["hint_board", "hint_straggler", "hint_vote", "hint_day", "hint_car_stay", "hint_car_no_record", "hint_bank_locked"]
## The job line starts within this of the doors, and the Tenant's (which says how long is left) within this.
const JOB_BY_MS := 6000
const TENANT_BY_MS := 15000

var _saved: Variant = null

func _night(n_players: int, practice_board: float, out_after: float) -> Night:
	_saved = Session.deck
	Session.deck = Places.FULL
	var n := Night.new()
	if n_players == 1:
		n.alone("first-night")
	else:
		n.crew("first-night", n_players)
	n.practice_board_after = practice_board
	n.board_after = 14.0 if practice_board > 5.0 else 0.5
	n.out_after = out_after
	return n

func _done(n: Night) -> void:
	n.close()
	Session.deck = _saved

static func _home(s: Variant) -> bool:
	return s.depth == 0 and not s.orientation and s.phase == &"night"

## Points 1 and 2, on one screen.
func _first_floor(t: T, sc: Night.Screen, tag: String) -> void:
	for m: String in NOT_ON_PRACTICE:
		t.eq(sc.asked(m, "orientation"), 0, "%s: %s is not asked for on the practice floor" % [tag, m])
	for m: String in ["hint_board", "hint_vote", "hint_day"]:
		t.eq(sc.spoken(m, 1), -1, "%s: nor does %s arrive late, on the first floor" % [tag, m])
	var doors := sc.first_asked("hint_job")
	var job := sc.spoken("hint_job", 1)
	var tenant := sc.spoken("tenant_doors", 1)
	t.check(job >= 0 and job - doors <= JOB_BY_MS, "%s: the job is said on the first floor (doors %d, said %d)" % [tag, doors, job])
	t.check(tenant >= 0 and tenant >= sc.stopped("hint_job") and sc.stopped("hint_job") > job, "%s: the Tenant's line starts after the job line has ended (%d, %d)" % [tag, sc.stopped("hint_job"), tenant])
	t.check(tenant - doors <= TENANT_BY_MS, "%s: and in good time (%d ms after the doors)" % [tag, tenant - doors])

func test_a_prompt_player_alone_to_bed(t: T) -> void:
	var n := _night(1, 0.5, 1.0)
	t.check(n.play(200.0, func(s: Variant) -> bool: return s.depth >= n.bank_from), "rode on down")
	n.board_after = 6.0   # a player who waits to hear what the two sides are
	t.check(n.play(400.0, _home), "got home (at %s, %.1f s)" % [n._phase, n.clock])
	n.wait(75.0)
	var sc := n.screens[0]
	_first_floor(t, sc, "alone, prompt")
	t.eq(sc.asked("hint_day"), 0, "the day line is not asked for in a night that began on the practice floor")
	t.eq(sc.asked("hint_vote", "", 1), 0, "BANK and DOWN are not explained where BANK is locked")
	t.eq(sc.times("hint_vote"), 1, "BANK and DOWN are explained once")
	t.check(sc.spoken("hint_vote", 3) >= 0, "at the first boarding with BANK open: %d" % sc.spoken("hint_vote", 3))
	t.eq(sc.times("hint_home"), 1, "where to spend is said once")
	t.check(sc.spoken("hint_home", 0, "prison") >= 0, "at home")
	t.check(sc.spoken("hint_home") > sc.stopped("banked") and sc.stopped("banked") > 0, "after the banked line (%d, %d)" % [sc.stopped("banked"), sc.spoken("hint_home")])
	t.check(sc.spoken("hint_home") - sc.first_asked("hint_home") <= 15000, "soon after the doors (%d, %d)" % [sc.first_asked("hint_home"), sc.spoken("hint_home")])
	t.check(sc.spoken("hint_bed", 0, "prison") > sc.stopped("hint_home"), "the bed line comes later (%d, %d)" % [sc.stopped("hint_home"), sc.spoken("hint_bed")])
	_done(n)

func test_slow_and_a_crew_of_two(t: T) -> void:
	for kind: Array in [["alone, slow", 1, 40.0, 4.0], ["alone, stays in the lift", 1, 0.5, 9.0], ["a crew of two", 2, 0.5, 1.0]]:
		if t.quick and str(kind[0]) == "alone, stays in the lift":
			continue
		var n := _night(int(kind[1]), float(kind[2]), float(kind[3]))
		t.check(n.play(120.0, func(s: Variant) -> bool: return s.depth == 1), "%s: reached the first floor" % kind[0])
		n.wait(20.0)
		for sc in n.screens:
			_first_floor(t, sc, str(kind[0]) + sc.id)
		_done(n)

func test_a_night_with_no_practice_floor(t: T) -> void:
	_saved = Session.deck
	Session.deck = Places.FULL
	var n := Night.new()
	n.alone("first-night", false)
	n.work = 30.0
	n.wait(26.0)
	var sc := n.screens[0]
	if OS.get_environment("FT1_LINES") != "":
		print(sc.table())
	t.eq(int(sc.s["depth"]), 1, "it begins on the first floor")
	t.check(sc.spoken("hint_job", 1) > sc.stopped("board") and sc.stopped("board") > 0, "the job line is said, after the welcome (%d, %d)" % [sc.stopped("board"), sc.spoken("hint_job", 1)])
	_done(n)

# ---- the voice alone, with the world told to it ------------------------------------------------------------------

func _voice() -> Node:
	var a: Node = Night._announcer()
	a.days_on = true
	a.clock_ms = 1000
	a.my_id = "me"
	a.start_run(true, "x")
	_run(a, 9000)   # the welcome is over
	return a

func _run(a: Node, ms: int) -> void:
	for i in int(ms / 100.0):
		a.clock_ms += 100
		a.update()

static func _said(a: Node, moment: String) -> Array:
	return a.history.filter(func(h: Dictionary) -> bool: return str(h.moment) == moment)

func test_the_practice_floors_words_do_not_reach_the_first_floor(t: T) -> void:
	var a := _voice()
	a.place = "orientation"
	for i in 60:
		a.on_events([{"type": "carArrived"}], 1, 0)
		_run(a, 5000)
	t.check(not a.history.any(func(h: Dictionary) -> bool: return str(h.id) == "arrived_3"), "\"your car is here\" never in the version that says the doors will not stay open: there they do")
	t.check(a.history.any(func(h: Dictionary) -> bool: return str(h.moment) == "arrived"), "but it is said")
	a.hints.last_any = a.clock_ms   # a hint has just been said there
	a.place = "clinic"
	a.on_events([{"type": "doorsOpened", "reason": "arrival", "depth": 1}], 1, 0)
	_run(a, 6000)
	t.eq(_said(a, "hint_job").size(), 1, "the job line is not held back by a hint of the practice floor's")
	a.free()

func test_home_only_while_the_windows_are_open(t: T) -> void:
	for wake: float in [-1.0, 50.0]:
		var a := _voice()
		a.place = "prison"
		a.see({"shop": {"wake": wake}, "day": null, "others": []})
		a.on_events([{"type": "doorsOpened", "reason": "arrival", "depth": 0}], 1, 0)
		_run(a, 8000)
		t.eq(_said(a, "hint_home").size(), 1 if wake < 0.0 else 0, "wake %s: where to spend" % wake)
		a.free()
	var b := _voice()
	b.place = "prison"
	b.see({"day": null, "others": []})
	b.on_events([{"type": "doorsOpened", "reason": "arrival", "depth": 0}], 1, 0)
	_run(b, 8000)
	t.eq(_said(b, "hint_home").size(), 0, "no shop in this run: nothing")
	b.free()

func test_the_line_about_windows_three_and_four(t: T) -> void:
	for skills: Variant in [null, {}]:
		var ids := {}
		for i in 12:
			var a := _voice()
			a._rng.seed = i
			a.place = "prison"
			a.see({"shop": {"wake": -1.0}, "skills": skills, "day": null, "others": []})
			a.on_events([{"type": "doorsOpened", "reason": "arrival", "depth": 0}], 1, 0)
			_run(a, 3000)
			for h: Dictionary in _said(a, "hint_home"):
				ids[h.id] = true
			a.free()
		t.eq(ids.has("hint_home_2"), skills != null, "skills %s: said %s" % [skills, ids.keys()])
		t.check(ids.has("hint_home_1"), "the other version is said either way")

func test_a_friend_is_asked_for_only_when_one_stands(t: T) -> void:
	var friend := func(status: String) -> Dictionary: return {"day": null, "others": [{"id": "f", "status": status}]}
	for c: Array in [[{"day": null, "others": []}, 0, "alone"], [friend.call("downed"), 0, "the friend is down too"], [friend.call("ok"), 1, "a friend stands"]]:
		var a := _voice()
		a.place = "clinic"
		a.see(c[0])
		a.on_events([{"type": "downed", "playerId": "me", "by": "orderly"}], 1, 0)
		_run(a, 2000)
		t.eq(_said(a, "hint_down_you").size(), int(c[1]), str(c[2]))
		t.eq(a.hint_log.any(func(h: Dictionary) -> bool: return str(h.moment) == "hint_down_you" and str(h.what) == "requested"), int(c[1]) == 1, "%s: asked for" % c[2])
		if int(c[1]) == 1:
			t.eq(str(a.current.get("moment", "")), "hint_down_you", "being said")
			a.see(friend.call("downed"))
			a.update()
			t.check(not a._waiting("hint_down_you"), "and it stops when the friend goes down")
		a.free()

func test_the_line_at_the_car_outlasts_the_lights_and_not_the_car(t: T) -> void:
	for bank: bool in [false, true]:
		for left: bool in [false, true]:
			var said := 0
			for i in 12:
				var a := _voice()
				a._rng.seed = i
				a.place = "clinic"
				a.bank_open = bank
				a.blackout_on = true
				a.on_events([{"type": "carArrived"}], 1, 0)
				_run(a, 500)
				if left:
					a.on_events([{"type": "carLeft", "reason": "ride", "side": "bank"}], 1, 0)
				_run(a, 13000)
				said += _said(a, "hint_vote" if bank else "hint_board").size()
				a.free()
			t.eq(said, 0 if left else 12, "BANK open %s, the car gone %s: said in 12 blackouts" % [bank, left])

func test_the_line_about_marking_a_floor_ends_with_the_floor(t: T) -> void:
	for left: bool in [false, true]:
		var a := _voice()
		a.place = "annex"
		a.on_events([{"type": "doorsOpened", "reason": "arrival", "depth": 3}], 1, 0)
		_run(a, 20000)
		if left:
			a.on_events([{"type": "carLeft", "reason": "ride", "side": "bank"}], 1, 0)
		_run(a, 150000)
		t.eq(_said(a, "hint_marks").size(), 0 if left else 1, "the crew has %s" % ("left" if left else "stayed"))
		a.free()

func test_the_tenant_does_not_wait_for_a_job_line_that_will_not_come(t: T) -> void:
	var a := _voice()
	a.place = "clinic"
	a.hints.enabled = false
	a.on_events([{"type": "doorsOpened", "reason": "arrival", "depth": 1}], 1, 0)
	a.tenant_beat("tenant_doors", 10)
	_run(a, 1000)
	t.eq(_said(a, "tenant_doors").size(), 1, "hints off: the Tenant's line at once")
	a.free()
	var b := _voice()
	b.place = "clinic"
	b.on_events([{"type": "doorsOpened", "reason": "arrival", "depth": 1}], 1, 0)
	b.tenant_beat("tenant_doors", 10)
	_run(b, 1000)
	t.eq([_said(b, "hint_job").size(), _said(b, "tenant_doors").size()], [1, 0], "hints on: the job line first")
	b.free()

# ---- the table for a reader ---------------------------------------------------------------------------------------

func test_dump(t: T) -> void:
	var path := OS.get_environment("FT1_LINES")
	if path == "":
		t.check(true, "only when asked for")
		return
	var out := PackedStringArray()
	for kind: Array in [["alone, prompt", 1, 0.5, 1.0], ["alone, prompt, stays in the lift 9 s", 1, 0.5, 9.0], ["alone, slow", 1, 40.0, 4.0], ["crew of two, prompt", 2, 0.5, 1.0]]:
		var n := _night(int(kind[1]), float(kind[2]), float(kind[3]))
		t.check(n.play(400.0, _home), "%s: got home" % kind[0])
		n.wait(75.0)
		for sc in n.screens:
			out.append("### %s%s\n%s\n" % [kind[0], " " + sc.id if sc.id != "" else "", sc.table()])
		_done(n)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(out))
	f.close()
