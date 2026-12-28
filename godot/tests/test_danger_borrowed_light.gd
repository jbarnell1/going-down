# BL1, borrowed light's live settings (sim/settings.gd danger.borrowed_light.*), each shown to do what its row says. The rules are
# tests/prop_borrowed_light.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Settings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/borrowed_light.gd")
const Prop = preload("res://tests/prop_borrowed_light.gd")

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Rules.S_HOLD, Rules.HOLD], [Rules.S_FROM, float(Rules.FROM_CYCLE)]]:
		t.eq(float(Settings.today(row[0])), row[1], "%s: the row says what the rules use" % row[0])

func test_setting_borrowed_light_hold(t: T) -> void:
	for secs: float in [0.5, 3.0]:
		var rig := Prop.Rig.new("bl-set", ["a"] as Array[String], 14, {String(Rules.S_HOLD): secs})
		rig.cut()
		rig.by("a", 0, false)
		rig.press["a"] = Rules.thing(0, Rules.A)
		rig.use["a"] = true
		var t0 := rig.s.t
		while rig.lit() != Rules.A and rig.s.t - t0 < 10.0:
			rig.tick()
		t.check(absf(rig.s.t - t0 - secs) < 0.11, "a lever takes %s s (%.2f)" % [secs, rig.s.t - t0])

func test_setting_borrowed_light_from(t: T) -> void:
	for row: Array in [[1.0, 7, true], [2.0, 7, false], [2.0, 14, true], [3.0, 14, false], [3.0, 21, true]]:
		var rules := Prop._rules(true, row[1])
		var s := rules.prepare(Prop.Run.with_tuning(Prop.Run.create_run("bl-from", ["a"] as Array[String], rules.deck, true, true, true), {String(Rules.S_FROM): row[0]}))
		s = rules.step(s, [] as Array[Prop.Run.PlayerInput], 0.05).state
		t.eq(not Rules.levers_of(s.dangers.records if s.dangers != null else []).is_empty(), row[2], "from visit %d on: floor %d" % [row[0], row[1]])
