# MP1, the missing piece's live settings (sim/settings.gd danger.track_gap.*), each shown to do what its row says. The rules
# are tests/prop_track_gap.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Settings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/track_gap.gd")
const Prop = preload("res://tests/prop_track_gap.gd")

static func _rig(tuning: Dictionary, entity := false) -> Prop.Rig:
	var rig := Prop.Rig.new("mp1-set", 1, tuning, entity)
	rig.out_of_car()
	return rig

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Rules.S_BALL, Rules.BALL_NOISE], [Rules.S_PUSH, Rules.PUSH], [Rules.S_SET, Rules.SET], [Rules.S_SWING, Rules.SWING]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

## Seconds with F kept down at a thing until `done` says so.
static func _until(rig: Prop.Rig, thing: int, done: Callable) -> float:
	rig.stand("p0", thing)
	rig.press["p0"] = thing
	rig.held["p0"] = true
	var t0 := rig.s.t
	while not done.call() and rig.s.t - t0 < 70.0:
		rig.tick()
	rig.held.erase("p0")
	return rig.s.t - t0

func test_setting_track_gap_ball(t: T) -> void:
	for much: float in [20.0, 70.0]:
		var rig := _rig({String(Rules.S_BALL): much}, true)
		var was := rig.anger()
		rig.ball("p0")
		rig.tick(roundi(Rules.FALLEN / 0.05) + 2)
		t.check(absf(rig.anger() - was - much / 100.0) < 0.02, "a ball adds %s in 100 (%.3f)" % [much, rig.anger() - was])

func test_setting_track_gap_push(t: T) -> void:
	for secs: float in [0.5, 2.0]:
		var rig := _rig({String(Rules.S_PUSH): secs})
		var got := _until(rig, Rules.BALL, func() -> bool: return rig.state("gap") == "run")
		t.check(absf(got - secs) < 0.11, "a ball is sent in %s s (%.2f)" % [secs, got])

func test_setting_track_gap_fit(t: T) -> void:
	for secs: float in [1.0, 4.0]:
		var rig := _rig({String(Rules.S_SET): secs})
		rig.take("p0")
		var got := _until(rig, Rules.FIT, func() -> bool: return rig.state("gap") == "fitted")
		t.check(absf(got - secs) < 0.11, "the piece is fitted in %s s (%.2f)" % [secs, got])

func test_setting_track_gap_swing(t: T) -> void:
	for secs: float in [10.0, 20.0]:
		var rig := _rig({String(Rules.S_SWING): secs})
		rig.ball("p0")
		rig.tick(roundi(Rules.ARRIVED / 0.05) + 2)
		t.eq(rig.state("flap"), "swing", "it swings")
		var t0 := float(rig.job()["flap"]["since"])
		while rig.state("flap") == "swing" and rig.s.t - t0 < 70.0:
			rig.tick()
		t.check(absf(rig.s.t - t0 - secs) < 0.11, "for %s s (%.2f)" % [secs, rig.s.t - t0])
