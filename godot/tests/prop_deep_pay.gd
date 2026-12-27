# PY4, deeper always pays more (sim/run.gd "PY4"; net/host_rules.gd deep_pay). The owner, 26 Dec, asked whether deeper
# floors should always pay more for a reading: "Yes, deeper always pays more". Proved here:
#   1. Off unless asked, and only on top of PY1; the game's rooms ask for it; off, every number is PY1's.
#   2. Every floor pays more than the one above it, whatever the host may set pay.cycle1 to 3 to; floors 1 to 7, 14 and
#      21 pay what PY1 pays; the factor from floor to floor is one number within a cycle.
#   3. A floor takes the recording it took; so does the day, whatever floor it begins on; the drawers go with the floor.
#   4. The board in the prison prints the next day's number, and every screen works by the host's rule.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Day = preload("res://sim/day.gd")
const Places = preload("res://sim/places.gd")
const Settings = preload("res://sim/settings.gd")
const HostRules = preload("res://net/host_rules.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const EF = preload("res://tests/prop_economy_fix.gd")
const PS = preload("res://tests/prop_station.gd")

const PAY := [&"pay.cycle1", &"pay.cycle2", &"pay.cycle3"]

## A run of the game's rooms on floor `depth`, the day begun on `from` (0: on that floor).
static func _at(depth: int, deep: bool, crew := 1, from := 0) -> Run.RunState:
	var s := EF._at(depth, true, crew)
	if deep:
		s = Run.with_deep_pay(s)
		if from > 0:
			s.day_from = from
	return s

# ---------------------------------------------------------------------------------------------
# 1. The flag.

func test_off_unless_asked_for(t: T) -> void:
	t.check(not HostRules.new(true, 1).deep_pay and not Run.create_run("py4", EF._ids(2)).deep_pay, "a run made as before: off")
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	var at := names.find("deep_pay_")
	t.eq(names[at - 1], "with_annex2_", "HostRules._init: deep_pay_ comes after with_annex2_")
	for economy: bool in [true, false]:
		var args: Array = [true, 1, Places.FULL]
		while args.size() <= at:
			var n := names[args.size()]
			args.append([] if n == "dangers_" else (economy if n == "economy_fix_" else n == "deep_pay_"))
		var r: HostRules = Callable(HostRules, "new").callv(args)
		t.eq(r.deep_pay, economy, "asked for by position, economy_fix %s" % economy)
		var s := r.prepare(Run.create_run("py4", EF._ids(2), Places.FULL))
		t.eq([s.deep_pay, s.copy().deep_pay], [economy, economy], "and the run has it, and copy() keeps it")
	var saved := Session.deck
	for row: Array in [[Places.FULL, "", true], [Places.FULL, "deep_pay", false], [Places.CLINIC_ONLY, "", false]]:
		Session.deck = row[0]
		if row[1] != "":
			HostRules.test_off = [row[1]] as Array[String]
		var room := LocalRoom.new()
		room.open_local("py4-alone", "ANA", false)
		room.start_run()
		HostRules.test_off = [] as Array[String]
		t.eq([room.rules.deep_pay, room.host.state.deep_pay], [row[2], row[2]], "alone, %d places%s" % [(row[0] as Array).size(), "" if row[1] == "" else ", started with deep_pay=0"])
		room.leave()
	Session.deck = saved
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("HostRules.deep_pay_by_arg()"), "server/room.gd asks for it")

func test_off_changes_nothing(t: T) -> void:
	for d in range(1, 30):
		var s := _at(d, false)
		var cm := 1.0 if d < 8 else (2.0 if d < 15 else 4.0)
		t.eq(Run.pay_multiplier(s), Run.depth_multiplier(1 + (d - 1) % 7) * cm, "floor %d: pays what PY1 pays" % d)
		t.eq(Run.floor_quota(d, 3, null, 1.5, true, true, false), Run.floor_quota(d, 3, null, 1.5, true, true), "floor %d: asks what it asked" % d)
		# The day the floor is part of is asked the same, wherever it is said to have begun.
		var was := Run.day_floor_quota(s)
		s.day_from = d
		t.eq(Run.day_floor_quota(s), was, "floor %d: the day too" % d)
		t.eq(was, roundi(400.0 * cm * Run.pressure_quota_mult(s, null)), "floor %d: and that is PY1's %d" % [d, was])

# ---------------------------------------------------------------------------------------------
# 2. The pay.

## Whether every floor to 30 pays at least DEEP_RISE_MIN of the one above it, with these three settings ("" or what broke).
static func _falls(v: Array) -> String:
	var tun := Settings.make({PAY[0]: v[0], PAY[1]: v[1], PAY[2]: v[2]})
	var above := 0.0
	for d in range(1, 31):
		var pays := Run.pay_multiplier_at(d, true, tun, true)
		if d > 1 and pays < above * (Run.DEEP_RISE_MIN - 1e-9):
			return "%s: floor %d pays %.4f, floor %d %.4f" % [v, d - 1, above, d, pays]
		above = pays
	return ""

func test_every_floor_pays_more(t: T) -> void:
	for d: int in [1, 2, 3, 4, 5, 6, 7, 14, 21]:
		t.eq(Run.pay_multiplier(_at(d, true)), Run.pay_multiplier(_at(d, false)), "floor %d pays exactly what it did" % d)
	var second := Run.pay_multiplier_at(8, true, null, true) / Run.pay_multiplier_at(7, true, null, true)
	t.check(absf(second - pow(2.0, 1.0 / 7.0)) < 1e-12, "floor 8 pays %.4f of floor 7: the seventh root of 2" % second)
	for d in range(8, 31):
		var rise := Run.pay_multiplier_at(d, true, null, true) / Run.pay_multiplier_at(d - 1, true, null, true)
		t.check(absf(rise - second) < 1e-9, "floor %d: the same factor, %.4f" % [d, rise])
	t.eq(Run.DEEP_RISE_MIN > 1.0, true, "the least rise is a rise")
	# Every corner of what a host may set, and draws from between.
	var span: Array = []
	for id: StringName in PAY:
		var r := Settings.row(id)
		span.append([r.lo, r.hi, r.step])
	var tried := 0
	var broke := ""
	for a: float in [span[0][0], 1.0, span[0][1]]:
		for b: float in [span[1][0], 2.0, span[1][1]]:
			for c: float in [span[2][0], 4.0, span[2][1]]:
				broke = _falls([a, b, c]) if broke == "" else broke
				tried += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	for _i in (100 if t.quick else 1500):
		var v: Array = []
		for s: Array in span:
			v.append(s[0] + floorf(rng.randf_range(0.0, 0.9999) * ((s[1] - s[0]) / s[2] + 1.0)) * s[2])
		broke = _falls(v) if broke == "" else broke
		tried += 1
		if v[1] > v[0] and v[2] > v[1]:
			var tun := Settings.make({PAY[0]: v[0], PAY[1]: v[1], PAY[2]: v[2]})
			for d: int in [7, 14, 21]:
				t.eq(Run.pay_multiplier_at(d, true, tun, true), Run.pay_multiplier_at(d, true, tun), "%s: floor %d keeps the host's number" % [v, d])
	t.eq(broke, "", "no setting makes a floor pay less than the one above it (%d tried)" % tried)
	# The smallest step up a host can set is still their own number, not the least rise.
	for v: Array in [[3.75, 4.0, 4.25], [4.0, 8.0, 8.25]]:
		var tun := Settings.make({PAY[0]: v[0], PAY[1]: v[1], PAY[2]: v[2]})
		t.eq([Run.pay_multiplier_at(14, true, tun, true), Run.pay_multiplier_at(21, true, tun, true)], [Run.pay_multiplier_at(14, true, tun), Run.pay_multiplier_at(21, true, tun)], "%s: floors 14 and 21 pay what is set" % [v])

func test_a_reading_is_paid_so(t: T) -> void:
	var last := 0.0
	for d: int in [6, 7, 8, 9, 13, 14, 15, 22]:
		var got := _reading(_at(d, true))
		t.check(absf(got - 100.0 * Run.deep_multiplier(d)) < 1e-6 and got > last, "a reading of 100 closed on floor %d is worth %.0f, more than %.0f" % [d, got, last])
		last = got

## What a reading of 100 closed on the run's floor is worth.
static func _reading(s: Run.RunState) -> float:
	var c := s.crew.copy()
	var m := c.members[0].copy()
	var inst := m.instrument.copy()
	var r := Run.Instr.OpenReading.new()
	r.entity_id = "orderly-%d" % s.depth
	r.trait_name = &"stillness"
	r.value = 100.0
	r.duration = 2.0
	r.quiet = 5.0
	r.peak_rate = 50.0
	inst.current = r
	m.instrument = inst
	c.members = [m] as Array[Run.Instr.CrewMember]
	s.crew = c
	var holders: Array[Run.Instr.CrewPlayer] = [Run.Instr.CrewPlayer.make("p0", Run.Move.Body.make(0, 0, 0, 0.0), true)]
	var none: Array[Run.Instr.EntityTick] = []
	for e in Run._crew_tick(s, holders, none, 0.05).events:
		if e["type"] == "readingClosed":
			return float(e["value"])
	return -1.0

# ---------------------------------------------------------------------------------------------
# 3. What a floor and a day ask.

func test_a_floor_takes_the_recording_it_took(t: T) -> void:
	t.note("floor | pay x before, after | asks one player before, after | recording it takes before, after")
	for d in range(1, 23):
		var was := _at(d, false)
		var now := _at(d, true)
		var row: Array = []
		for crew: int in [1, 2, 4]:
			var asks: Array = []
			var takes: Array = []
			for s: Run.RunState in [was, now]:
				var q := Run.floor_quota(d, crew, null, Run.pressure_quota_mult(s, null), true, true, s.deep_pay)
				asks.append(q)
				takes.append(q / Run.pay_multiplier(s))
			t.check(absf(takes[1] - takes[0]) <= 5.0, "floor %d for %d: takes %.1f of recording, took %.1f" % [d, crew, takes[1], takes[0]])
			t.check(asks[1] >= asks[0], "floor %d for %d: asks no less" % [d, crew])
			if crew == 1:
				row = [asks, takes]
		t.note("%d | %.2f, %.2f | %d, %d%s | %.0f, %.0f" % [d, Run.pay_multiplier(was), Run.pay_multiplier(now), row[0][0], row[0][1], " (the Reactor asks none)" if d % 7 == 0 else "", row[1][0], row[1][1]])
	# A run on the floor asks it, set either way round, and its drawers go by it.
	for d: int in [8, 10, 12, 15]:
		var s := Run.with_fair_pay(_at(d, true, 3))
		Run._new_quota_floor(s, s.players)
		t.eq(s.floor_needed, Run.floor_quota(d, 3, null, Run.pressure_quota_mult(s, null), true, true, true), "floor %d: the run asks %d" % [d, s.floor_needed])
		t.eq(Run.find_base(s, s.players), Run.floor_quota(d, 3, null, 1.0, true, false, true), "floor %d: its drawers go by %d" % [d, Run.find_base(s, s.players)])
		var late := _at(d, false, 3)
		Run._new_quota_floor(late, late.players)
		t.eq(Run.with_fair_pay(Run.with_deep_pay(late)).floor_needed, s.floor_needed, "floor %d: the same when it is turned on afterwards" % d)

func test_the_day_goes_by_the_floor_it_begins_on(t: T) -> void:
	for d in range(1, 29):
		var was := Run.day_floor_quota(_at(d, false))
		var now := Run.day_floor_quota(_at(d, true))
		if d <= 7 or d == 14 or d == 21:
			t.eq(now, was, "a day begun on floor %d asks what it did (%d each floor 1's)" % [d, now])
		var a := was / Run.pay_multiplier(_at(d, false))
		var b := now / Run.pay_multiplier(_at(d, true))
		t.check(absf(a - b) < 0.5, "begun on floor %d: the day is worth %.1f of that floor's recording, was %.1f" % [d, b, a])
	# It stays as it was in the morning while the crew goes down.
	var unit := Run.day_floor_quota(_at(10, true))
	for d: int in [11, 12, 13, 14]:
		t.eq(Run.day_floor_quota(_at(d, true, 1, 10)), unit, "begun on floor 10, on floor %d: the same day" % d)
	# Moved by the host out of the cycle the day began in: no part of another cycle's pay.
	t.eq(Run.day_floor_quota(_at(3, true, 1, 12)), 400, "moved up to floor 3: cycle 1's day")
	t.eq(Run.day_floor_quota(_at(16, true, 1, 12)), Run.day_floor_quota(_at(15, true)), "moved down to floor 16: cycle 3's first floor")

func test_the_prison_prints_tomorrows_day(t: T) -> void:
	for deepest: int in [3, 6, 7, 8, 11, 13, 14, 17]:
		var s := Run.with_resume_floors(_at(deepest, true, 2))
		s.deepest_done = deepest
		s.cycles_done = deepest / 7
		var board := Run._tomorrow_floor_quota(s, "made")
		var events: Array[Dictionary] = []
		s.depth = 0
		Run._morning(s, s.players, 0.0, events)
		t.eq([s.depth, s.day_from], [Run.resume_start(s), s.depth], "after floor %d the day begins on floor %d" % [deepest, s.depth])
		t.eq(Run.day_floor_quota(s), board, "and asks what the board printed, %d" % board)
	var over := Run.with_resume_floors(_at(12, true, 2))
	over.deepest_done = 12
	t.eq(Run._tomorrow_floor_quota(over, "game_over"), 400, "after a game over: floor 1's")

# ---------------------------------------------------------------------------------------------
# 4. The screens.

func test_the_screens_go_by_the_hosts_rule(t: T) -> void:
	for depth: int in [7, 8]:
		for deep: bool in [false, true]:
			var r := PS.rules(depth, null)
			r.pressures = true
			r.economy_fix = true
			r.deep_pay = deep
			var rig := EF.Rig.new(r)
			rig.tick_for(2.0)
			var s := rig.host.state
			t.eq([s.depth, s.deep_pay], [depth, deep], "the run is on floor %d" % depth)
			for c in rig.clients:
				var economy := int((c.latest as Dictionary).get("economy", 0))
				t.eq(economy, 2 if deep else (1 if depth > 7 else 0), "floor %d, deep pay %s: the screen is told the rule" % [depth, deep])
				t.check(absf(Run.pay_multiplier_at(depth, economy > 0, c.tuning, economy == 2) - Run.pay_multiplier(s)) < 1e-9, "floor %d: the screen's pay is the host's" % depth)
				if deep:
					# The sheet of the floor the car rides to (client/main.gd _ride_rows).
					var there := s.copy()
					there.depth = 8
					Run._new_quota_floor(there, there.players)
					t.eq(Run.floor_quota(8, 2, c.tuning, 1.0, economy > 0, false, economy == 2), Run.find_base(there, there.players), "from floor %d: floor 8's sheet is the host's" % depth)
	t.check(FileAccess.get_file_as_string("res://client/main.gd").contains("c.tuning, 1.0, economy > 0, false, economy == 2)"), "client/main.gd works its sheet out so")
	t.check(FileAccess.get_file_as_string("res://client/play_link.gd").contains("int(latest.get(\"economy\", 0)) == 2)"), "client/play_link.gd its pay")
