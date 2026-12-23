# PZ1, the two-view lock's live settings (sim/settings.gd danger.lens_lock.*), each shown to do what its row says. The
# lock's rules are tests/prop_lens_lock.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Dangers = preload("res://sim/dangers.gd")
const Settings = preload("res://sim/settings.gd")
const Lock = preload("res://sim/dangers/lens_lock.gd")
const Prop = preload("res://tests/prop_lens_lock.gd")

static func _rig(tuning: Dictionary) -> Prop.Rig:
	var rig := Prop.Rig.new("pz1-0", ["a"], tuning)
	rig.stand("a")
	return rig

static func _loud(rig: Prop.Rig) -> Array:
	return rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise").map(func(e: Dictionary) -> float: return e["loud"])

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Lock.S_PAY, Lock.PAY], [Lock.S_STUCK, Lock.STUCK], [Lock.S_BUZZ, Lock.BUZZ_LOUD], [Lock.S_SCRAPE, Lock.SCRAPE_LOUD], [Lock.S_FROM, float(Lock.FROM)]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

func test_setting_lens_lock_pay(t: T) -> void:
	for drawers: float in [1.0, 6.0]:
		var rig := _rig({String(Lock.S_PAY): drawers})
		rig.turn_to_code("a")
		rig.work("a", Lock.HANDLE)
		rig.tick(roundi(Lock.OPEN / Prop.DT) + 2)
		rig.work("a", Lock.ENVELOPE)
		t.eq(Run.found_on(rig.member("a").tape), float(roundi(drawers * Dangers.drawer_worth(rig.s))), "%s drawers' worth" % drawers)

func test_setting_lens_lock_stuck(t: T) -> void:
	for secs: float in [2.0, 9.0]:
		var rig := _rig({String(Lock.S_STUCK): secs})
		rig.work("a", Lock.HANDLE)
		var t0 := rig.s.t
		while rig.cab()["state"] == &"stuck" and rig.s.t - t0 < 20.0:
			rig.tick()
		t.check(absf(rig.s.t - t0 - secs) < 0.11, "stuck for %s s (%.2f)" % [secs, rig.s.t - t0])

func test_setting_lens_lock_buzz_loud(t: T) -> void:
	var rig := _rig({String(Lock.S_BUZZ): 7.0})
	rig.work("a", Lock.HANDLE)
	t.eq(_loud(rig), [7.0], "the buzz carries as far as it is set to")
	var none := _rig({String(Lock.S_BUZZ): 0.0})
	none.work("a", Lock.HANDLE)
	t.eq([none.cab()["state"], _loud(none)], [&"stuck", []], "set to nothing, no resident could hear it")

func test_setting_lens_lock_scrape_loud(t: T) -> void:
	var rig := _rig({String(Lock.S_SCRAPE): 4.0})
	rig.turn_to_code("a")
	rig.work("a", Lock.HANDLE)
	t.eq(_loud(rig), [4.0], "the scrape carries as far as it is set to")

func test_setting_lens_lock_from(t: T) -> void:
	for from: int in [0, 20]:
		var least := 1000
		for i in (14 if t.quick else 30):
			var rules := Prop._rules(["lens_lock"])
			var s := Run.with_tuning(rules.prepare(Run.create_run("pz1-%d" % i, ["a"] as Array[String], preload("res://sim/places.gd").FULL)), {String(Lock.S_FROM): float(from)})
			s = rules.step(s, [] as Array[Run.PlayerInput], Prop.DT).state
			var steps := Floor.distances_from(s.plan, s.plan.landing)
			for r in Prop._records(s):
				least = mini(least, steps[Floor.pos_index(s.plan, Move.cell_of(s.plan, Prop._before(r, 0.93)[0]))])
		t.check(least < 1000 and least >= from, "none within %d cells of the lift (the nearest %d)" % [from, least])
		if from == 0:
			t.check(least < 20, "(some are nearer than 20 when it lets them: %d)" % least)
