# AX1, the two signatures' live settings (sim/settings.gd danger.signatures.*), each shown to do what its row says. The rules
# are tests/prop_signatures.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Settings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Prop = preload("res://tests/prop_signatures.gd")

static func _rig(tuning: Dictionary) -> Prop.Rig:
	return Prop.Rig.new("ax-set", ["a"] as Array[String], 1, tuning)

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Rules.S_SLACK, Rules.SLACK], [Rules.S_WARM, Rules.WARM], [Rules.S_WARM_ALONE, Rules.WARM_ALONE], [Rules.S_STAMP, Rules.STAMP], [Rules.S_WET, Rules.WET], [Rules.S_LOUD, Rules.LOUD]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

func test_setting_signatures_slack(t: T) -> void:
	for much: float in [50.0, 150.0]:
		var rig := _rig({String(Rules.S_SLACK): much})
		t.check(absf(float(rig.form()["n"][Rules.TOTAL]) - float(rig.form()["k"]["way"]) / 3.0 * (1.0 + much / 100.0)) < 0.06, "the strip outlasts the walk by %s in 100" % much)

## Seconds until `done` says so.
static func _until(rig: Prop.Rig, done: Callable) -> float:
	var t0 := rig.s.t
	while not done.call() and rig.s.t - t0 < 40.0:
		rig.tick()
	return rig.s.t - t0

func test_setting_signatures_warm(t: T) -> void:
	for secs: float in [3.0, 9.0]:
		var rig := _rig({String(Rules.S_WARM): secs})
		rig.by("a", "two")
		rig.tick()
		var got := _until(rig, func() -> bool: return rig.job()["two"]["state"] == &"warm")
		t.check(absf(got - secs) < 0.06, "warm after %s s (%.2f)" % [secs, got])

## DESK6: alone, with the run's solo_desk; the rest of it is tests/prop_solo_desk.gd's.
func test_setting_signatures_warm_alone(t: T) -> void:
	for secs: float in [3.0, 9.0]:
		var rig := Prop.Rig.new("ax-set", ["a"] as Array[String], 1, {String(Rules.S_WARM_ALONE): secs}, false, [], true)
		rig.by("a", "two")
		rig.tick()
		var got := _until(rig, func() -> bool: return rig.job()["two"]["state"] == &"warm")
		t.check(absf(got - secs) < 0.06, "warm after %s s alone (%.2f)" % [secs, got])

func test_setting_signatures_stamp(t: T) -> void:
	for secs: float in [0.5, 3.0]:
		var rig := _rig({String(Rules.S_STAMP): secs})
		rig.by("a", "one")
		rig.press["a"] = Rules.ONE
		rig.use["a"] = true
		var got := _until(rig, func() -> bool: return Rules.signed(rig.form()))
		t.check(absf(got - secs) < 0.11, "a stamp takes %s s (%.2f)" % [secs, got])

func test_setting_signatures_wet(t: T) -> void:
	for secs: float in [0.5, 3.0]:
		var rig := _rig({String(Rules.S_WET): secs})
		rig.signed_by("a")
		rig.tick(40)
		var was: float = rig.form()["n"][Rules.DRY_AT]
		rig.by("a", "blot")
		rig.press["a"] = Rules.BLOT
		rig.use["a"] = true
		var got := _until(rig, func() -> bool: return float(rig.form()["n"][Rules.DRY_AT]) != was)
		t.check(absf(got - secs) < 0.11, "wetting it takes %s s (%.2f)" % [secs, got])

func test_setting_signatures_loud(t: T) -> void:
	for loud: float in [5.0, 0.0]:
		var rig := _rig({String(Rules.S_LOUD): loud})
		rig.signed_by("a")
		t.eq(rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise").map(func(e: Dictionary) -> float: return e["loud"]), [loud] if loud > 0.0 else [], "a stamp carries %s m" % loud)
