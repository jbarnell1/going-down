# PZ2, the breakers' live settings (sim/settings.gd danger.breakers.*), each shown to do what its row says. The rules
# are tests/prop_breakers.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Dangers = preload("res://sim/dangers.gd")
const Settings = preload("res://sim/settings.gd")
const Breakers = preload("res://sim/dangers/breakers.gd")
const Prop = preload("res://tests/prop_breakers.gd")
const LockProp = preload("res://tests/prop_lens_lock.gd")

static func _rig(tuning: Dictionary) -> Prop.Rig:
	var rig := Prop.Rig.new("pz2-0", ["a"], tuning)
	rig.stand("a", rig.panel())
	return rig

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Breakers.S_DARK, Breakers.DARK], [Breakers.S_PAY, Breakers.PAY], [Breakers.S_CLACK, Breakers.CLACK_LOUD], [Breakers.S_FROM, float(Breakers.FROM)], [Breakers.S_WALK, Breakers.WALK]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

## Also past the ten seconds the dangers' own dark is held to (danger.dark_max): that one is not for this.
func test_setting_breakers_dark(t: T) -> void:
	for secs: float in [6.0, 45.0]:
		var rig := _rig({String(Breakers.S_DARK): secs})
		rig.work("a", Breakers.SWITCH)
		var t0 := rig.s.t
		rig.tick(roundi((secs - 0.5) / Prop.DT))
		t.eq(rig.darks(), [0], "%s s: dark until just before" % secs)
		while rig.panel()["state"] != &"up" and rig.s.t - t0 < 100.0:
			rig.tick()
		t.check(absf(rig.s.t - t0 - secs) < 0.11 and rig.darks().is_empty(), "and back after %s s (%.2f)" % [secs, rig.s.t - t0])

func test_setting_breakers_pay(t: T) -> void:
	for drawers: float in [1.0, 6.0]:
		var rig := _rig({String(Breakers.S_PAY): drawers})
		rig.stand("a", rig.cab())
		Prop._open_it(rig)
		rig.work("a", Breakers.ENVELOPE)
		t.eq(Run.found_on(rig.member("a").tape), float(roundi(drawers * Dangers.drawer_worth(rig.s))), "%s drawers' worth" % drawers)

func test_setting_breakers_clack_loud(t: T) -> void:
	for loud: float in [7.0, 0.0]:
		var rig := _rig({String(Breakers.S_CLACK): loud})
		rig.work("a", Breakers.SWITCH)
		var heard: Array = rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise").map(func(e: Dictionary) -> float: return e["loud"])
		t.eq([rig.panel()["state"], heard], [&"one", [7.0] if loud > 0.0 else []], "the clack carries as far as it is set to (%s)" % loud)

## The records of the first Annex floor of seed `i` with one setting changed.
static func _placed(i: int, tuning: Dictionary) -> Array:
	var rules := Prop._rules(["breakers"])
	var s := Run.with_tuning(rules.prepare(Run.create_run("pz2-%d" % i, ["a"] as Array[String], Places.FULL)), tuning)
	s = rules.step(s, [] as Array[Run.PlayerInput], Prop.DT).state
	return [s, Prop._records(s)]

static func _cell(s: Run.RunState, rec: Dictionary) -> int:
	return Floor.pos_index(s.plan, Move.cell_of(s.plan, LockProp._before(rec, 0.93)[0]))

func test_setting_breakers_from(t: T) -> void:
	for from: int in [0, 14]:
		var least := 1000
		for i in (8 if t.quick else 30):
			var got := _placed(i, {String(Breakers.S_FROM): float(from)})
			var steps := Floor.distances_from(got[0].plan, got[0].plan.landing)
			for r: Dictionary in got[1]:
				least = mini(least, steps[_cell(got[0], r)])
		t.check(least < 1000 and least >= from, "none within %d cells of the lift (the nearest %d)" % [from, least])
		if from == 0:
			t.check(least < 14, "(some are nearer than 14 when it lets them: %d)" % least)

func test_setting_breakers_walk(t: T) -> void:
	var far := {}
	for walk: float in [8.0, 30.0]:
		var most := 0
		for i in (8 if t.quick else 30):
			var got := _placed(i, {String(Breakers.S_WALK): walk})
			if not (got[1] as Array).is_empty():
				var panel_cell: Floor.Pos = Move.cell_of(got[0].plan, LockProp._before(got[1][0], 0.93)[0])
				most = maxi(most, Floor.distances_from(got[0].plan, panel_cell)[_cell(got[0], got[1][1])])
		far[walk] = most
		t.check(most > 0 and most * 2.0 / Breakers.PACE <= walk, "at most %s s on foot (the longest %.1f)" % [walk, most * 2.0 / Breakers.PACE])
	t.check(far[30.0] > far[8.0], "and it uses what it is given")
