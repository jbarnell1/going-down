# WA1, the wrong address's live settings (sim/settings.gd danger.wrong_address.*), each shown to do what its row says. The rules are
# tests/prop_wrong_address.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Settings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/wrong_address.gd")
const Prop = preload("res://tests/prop_wrong_address.gd")

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Rules.S_CRANK, Rules.CRANK], [Rules.S_LOUD, Rules.LOUD]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

func test_setting_wrong_address_crank(t: T) -> void:
	for secs: float in [1.0, 6.0]:
		var g := Prop.game(0, ["a"], true, Prop.QUIET.merged({String(Rules.S_CRANK): secs}))
		g.at("a", 0)
		g.ops["a"] = Rules.FIRST
		g.held["a"] = true
		var t0 := g.now
		g.until(func() -> bool: return g.states()[0] == "done", 10.0)
		t.check(absf(g.now - t0 - secs) < 0.25, "a crank takes %s s (%.2f)" % [secs, g.now - t0])

func test_setting_wrong_address_loud(t: T) -> void:
	for loud: float in [40.0, 0.0]:
		var g := Prop.game(0, ["a"], true, {String(Rules.S_LOUD): loud})
		g.at("a", 0)
		g.crank("a", 0, 1.0)
		var heard: Array = g.events("dangerNoise").filter(func(e: Dictionary) -> bool: return str(e.get("kind", "")) == Rules.KIND)
		t.eq(heard.map(func(e: Dictionary) -> float: return e["loud"]), [loud] if loud > 0.0 else [], "a crank carries %s m" % loud)
		if loud == 0.0:
			t.check(g.events("ward_line_loaded").is_empty(), "and at none the Rigger hears nothing")
