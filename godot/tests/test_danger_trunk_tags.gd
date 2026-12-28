# RT1, the ring test's live settings (sim/settings.gd danger.trunk_tags.*), each shown to do what its row says. The rules are
# tests/prop_trunk_tags.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Settings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/trunk_tags.gd")
const Prop = preload("res://tests/prop_trunk_tags.gd")

static func _rig(tuning: Dictionary) -> Prop.Rig:
	return Prop.Rig.new("rt-set", ["a"] as Array[String], tuning)

## Seconds until `done` says so.
static func _until(rig: Prop.Rig, done: Callable) -> float:
	var t0 := rig.s.t
	while not done.call() and rig.s.t - t0 < 40.0:
		rig.tick()
	return rig.s.t - t0

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Rules.S_LOUD, Rules.LOUD], [Rules.S_DELAY, Rules.DELAY], [Rules.S_STRIKE, Rules.STRIKE], [Rules.S_HANG, Rules.HANG], [Rules.S_DROP, Rules.DROP]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

func test_setting_trunk_tags_loud(t: T) -> void:
	for loud: float in [15.0, 60.0]:
		var rig := _rig({String(Rules.S_LOUD): loud})
		rig.strike("a", 1)
		t.eq(rig.noises(), [loud], "a strike carries %s m" % loud)

func test_setting_trunk_tags_delay(t: T) -> void:
	for secs: float in [3.0, 10.0]:
		var rig := _rig({String(Rules.S_DELAY): secs})
		rig.strike("a", 1)
		var at: float = rig.trunk(1)["since"]
		_until(rig, func() -> bool: return rig.trunk(1)["state"] == &"read")
		t.check(absf(rig.s.t - at - secs) < 0.11, "the return comes after %s s (%.2f)" % [secs, rig.s.t - at])

func test_setting_trunk_tags_strike(t: T) -> void:
	for secs: float in [0.5, 3.0]:
		var rig := _rig({String(Rules.S_STRIKE): secs})
		rig.by("a", 1)
		rig.press["a"] = Rules.FIRST
		rig.use["a"] = true
		var got := _until(rig, func() -> bool: return rig.trunk(1)["state"] == &"struck")
		t.check(absf(got - secs) < 0.11, "a strike takes %s s (%.2f)" % [secs, got])

func test_setting_trunk_tags_hang(t: T) -> void:
	for secs: float in [0.5, 4.0]:
		var rig := _rig({String(Rules.S_HANG): secs})
		var n := rig.hollow()
		rig.strike("a", n)
		rig.tick(roundi(Rules.DELAY / Prop.DT) + 1)
		rig.press["a"] = Rules.thing_of(rig.trunk(n))
		rig.use["a"] = true
		var got := _until(rig, func() -> bool: return rig.job()["done"])
		t.check(absf(got - secs) < 0.11, "hanging it takes %s s (%.2f)" % [secs, got])

func test_setting_trunk_tags_drop(t: T) -> void:
	for loud: float in [6.0, 25.0]:
		var rig := _rig({String(Rules.S_DROP): loud})
		var n := rig.sound()
		rig.strike("a", n)
		rig.tick(roundi(Rules.DELAY / Prop.DT) + 1)
		rig.hold("a", n, Rules.HANG)
		t.eq(rig.noises()[-1], loud, "a tag that falls carries %s m" % loud)
