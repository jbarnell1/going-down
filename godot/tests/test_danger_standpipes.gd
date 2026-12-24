# PZ3, the standpipes' live settings (sim/settings.gd danger.standpipes.*), each shown to do what its row says. The rules
# are tests/prop_standpipes.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Dangers = preload("res://sim/dangers.gd")
const Settings = preload("res://sim/settings.gd")
const Pipes = preload("res://sim/dangers/standpipes.gd")
const Prop = preload("res://tests/prop_standpipes.gd")

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Pipes.S_WHISTLE, Pipes.WHISTLE_LOUD], [Pipes.S_TAP, Pipes.TAP_LOUD], [Pipes.S_PAY, Pipes.PAY], [Pipes.S_FROM, float(Pipes.FROM)], [Pipes.S_WALK, Pipes.WALK], [Pipes.S_JAM, Pipes.JAM]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

static func _loud(rig: Prop.Rig) -> Array:
	return rig.noises().map(func(e: Dictionary) -> float: return e["loud"])

func test_setting_standpipes_whistle_loud(t: T) -> void:
	for loud: float in [40.0, 0.0]:
		var rig := Prop.Rig.new("pz3-7", ["a"], {String(Pipes.S_WHISTLE): loud, String(Pipes.S_TAP): 0.0})
		rig.at_pipe("a", rig.pipe(1))
		rig.hold("a", rig.pipe(1))
		t.eq([rig.state(), _loud(rig)], [&"one", [40.0] if loud > 0.0 else []], "a whistle carries as far as it is set to (%s)" % loud)
		rig.events = []
		rig.at_pipe("a", rig.pipe(3))
		rig.hold("a", rig.pipe(3))
		t.eq([rig.state(), _loud(rig)], [&"shriek", [40.0, 40.0, 40.0] if loud > 0.0 else []], "and a shriek")

func test_setting_standpipes_tap_loud(t: T) -> void:
	for loud: float in [6.0, 0.0]:
		var rig := Prop.Rig.new("pz3-7", ["a"], {String(Pipes.S_TAP): loud})
		rig.at_pipe("a", 0)
		rig.tap("a", 0)
		t.eq([rig.cues().size(), _loud(rig)], [1, [6.0] if loud > 0.0 else []], "a tap tried carries as far as it is set to (%s)" % loud)

func test_setting_standpipes_pay(t: T) -> void:
	for drawers: float in [1.0, 6.0]:
		var rig := Prop.Rig.new("pz3-7", ["a"], {String(Pipes.S_PAY): drawers})
		Prop._open_it(rig)
		rig.at_chest("a")
		rig.tap("a", Pipes.ENVELOPE)
		t.eq(Run.found_on(rig.member("a").tape), float(roundi(drawers * Dangers.drawer_worth(rig.s))), "%s drawers' worth" % drawers)

## The set of the first Arboretum floor of seed `i` with one setting changed: [run state, records].
static func _placed(i: int, tuning: Dictionary) -> Array:
	var rules := Prop._rules(["standpipes"])
	var s := Run.with_tuning(rules.prepare(Run.create_run("pz3-%d" % i, ["a"] as Array[String], Places.FULL)), tuning)
	s = rules.step(s, [] as Array[Run.PlayerInput], Prop.DT).state
	return [s, Prop._records(s)]

func test_setting_standpipes_jam(t: T) -> void:
	for jam: float in [4.0, 30.0]:
		var rig := Prop.Rig.new("pz3-7", ["a"], {String(Pipes.S_JAM): jam})
		rig.at_pipe("a", rig.pipe(2))
		rig.hold("a", rig.pipe(2))
		var began := float(rig.rec()["since"])
		t.eq(rig.state(), &"shriek", "(a wrong valve)")
		while rig.state() == &"shriek" and rig.s.t - began < 40.0:
			rig.tick()
		t.check(absf(rig.s.t - began - jam) < 0.11, "they are jammed as long as it is set to (%s s, %.1f)" % [jam, rig.s.t - began])
		rig.at_pipe("a", rig.pipe(1))
		rig.hold("a", rig.pipe(1))
		t.eq(rig.state(), &"one", "and then turn")

func test_setting_standpipes_from(t: T) -> void:
	var nearest := {}
	for from: int in [0, 16]:
		var least := 1000
		for i in (8 if t.quick else 30):
			var got := _placed(i, {String(Pipes.S_FROM): float(from)})
			var steps := Floor.distances_from(got[0].plan, got[0].plan.landing)
			for r: Dictionary in got[1]:
				for k in 3:
					least = mini(least, steps[int(r["n"][k]) / 4])
				least = mini(least, steps[Pipes.front_cell(got[0].plan, r)])
		t.check(least < 1000 and least >= from, "none within %d cells of the lift (the nearest %d)" % [from, least])
		nearest[from] = least
	t.check(nearest[0] < 16, "(some are nearer than 16 when it lets them: %d)" % nearest[0])

func test_setting_standpipes_walk(t: T) -> void:
	var far := {}
	for walk: float in [70.0, 140.0]:
		var most := 0.0
		for i in (8 if t.quick else 30):
			var got := _placed(i, {String(Pipes.S_WALK): walk})
			if not (got[1] as Array).is_empty():
				most = maxf(most, Pipes.walk_of(got[0].plan, got[1][0]))
		far[walk] = most
		t.check(most > 0.0 and most <= walk, "at most %s s on foot (the longest %.1f)" % [walk, most])
	t.check(far[140.0] > far[70.0], "and it uses what it is given")
