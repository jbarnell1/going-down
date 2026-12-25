# PZ5, the playthings' live settings (sim/settings.gd danger.playthings.*), each shown to do what its row says. The rules
# are tests/prop_playthings.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Seek = preload("res://sim/seek.gd")
const Dangers = preload("res://sim/dangers.gd")
const Api = preload("res://sim/dangers/api.gd")
const Settings = preload("res://sim/settings.gd")
const Toys = preload("res://sim/dangers/playthings.gd")
const Prop = preload("res://tests/prop_playthings.gd")

const DT := Prop.DT

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [["wind", Toys.WIND], ["stage", Toys.STAGE], ["drop", Toys.DROP], ["note", Toys.NOTE], ["wrong", Toys.WRONG], ["tune", Toys.TUNE],
			["hide_reach", Run.PLAY_HIDE_REACH], ["hide_pay", Run.PLAY_HIDE_PAY * 100.0], ["hide_most", Run.PLAY_HIDE_MOST * 100.0]]:
		t.eq(Settings.today(StringName("danger.playthings." + row[0])), row[1], "%s: the row says what the rules use" % row[0])

## One toy's thing worked once by one player beside an empty bar; what it added to it.
static func _added(name: String, value: float, sort: int) -> float:
	var rig := Prop.Rig.new("pz5-7", 1, true, {"danger.playthings." + name: value})
	rig.until("doorsOpened", 5.0)
	rig.to("p0", sort, Toys.KEY if sort == Toys.WINDUP else (Toys.LEVER if sort == Toys.MARBLE else Toys.LISTEN))
	rig.until("carLeft", 8.0)
	var a0 := rig.anger()
	match name:
		"wind":
			rig.wind("p0", 2.0)
		"drop":
			rig.tap("p0", Toys.LEVER)
			rig.tick(Prop._ticks(Toys.run_time(4)))
		"tune":
			rig.tap("p0", Toys.LISTEN)
			rig.tick(Prop._ticks(3.0))
		_:
			var b := int(rig.rec(sort)["k"]["tunes"][0][0])
			b = b if name == "note" else (b + 1) % 4
			rig.to("p0", sort, Toys.BAR + b)
			rig.tap("p0", Toys.BAR + b)
	return rig.anger() - a0

func test_setting_playthings_wind(t: T) -> void:
	for v: float in [10.0, 40.0]:
		t.check(absf(_added("wind", v, Toys.WINDUP) - 2.0 / v) < 0.008, "2 s of winding at %s s a bar" % v)

func test_setting_playthings_drop(t: T) -> void:
	for v: float in [10.0, 60.0]:
		t.check(absf(_added("drop", v, Toys.MARBLE) - v / 100.0) < 0.001, "a ball adds %s in 100" % v)

func test_setting_playthings_note(t: T) -> void:
	for v: float in [1.0, 30.0]:
		t.check(absf(_added("note", v, Toys.CHIMES) - v / 100.0) < 0.001, "a right note adds %s in 100" % v)

func test_setting_playthings_wrong(t: T) -> void:
	for v: float in [5.0, 50.0]:
		t.check(absf(_added("wrong", v, Toys.CHIMES) - v / 100.0) < 0.001, "a wrong note adds %s in 100" % v)

func test_setting_playthings_tune(t: T) -> void:
	for v: float in [0.0, 10.0]:
		t.check(absf(_added("tune", v, Toys.CHIMES) - 3.0 * v / 100.0) < 0.001, "the three notes of the tune add %s in 100 each" % v)

func test_setting_playthings_stage(t: T) -> void:
	for v: float in [2.0, 12.0]:
		var rig := Prop.Rig.new("pz5-7", 1, true, {"danger.playthings.stage": v}, false)
		var took := rig.do_stage("p0", int(rig.rec(Toys.WINDUP)["id"]))
		t.check(absf(took - v) < 0.25, "a stage is wound in %s s (%.2f)" % [v, took])

func test_setting_playthings_hide_reach(t: T) -> void:
	for v: float in [3.0, 9.0]:
		var rig := Prop.Rig.new("pz5-7", 4, true, {"danger.playthings.hide_reach": v})
		t.check(Run.play_hide_pay(rig.s, v) == 0.0 and Run.play_hide_pay(rig.s, v - 0.5) > 0.0, "a hider records it to %s m, fading to nothing there" % v)
		t.eq(Run.play_hide_reach(rig.s), v, "and no further")
		var last := INF
		for k in 20:
			var got := Run.play_hide_pay(rig.s, v * k / 20.0)
			t.check(got <= last, "never more from further off")
			last = got

func test_setting_playthings_hide_pay(t: T) -> void:
	for v: float in [100.0, 400.0]:
		for crew: int in [1, 2, 4, 8]:
			var rig := Prop.Rig.new("pz5-7", crew, true, {"danger.playthings.hide_pay": v})
			t.check(absf(Run.play_hide_pay(rig.s, 1.0) - v / 100.0 * crew / 4.0) < 1e-6, "close by it pays %s in 100 for four, and by the size of the crew (%d)" % [v, crew])

func test_setting_playthings_hide_most(t: T) -> void:
	for v: float in [10.0, 40.0]:
		var rig := Prop.Rig.new("pz5-7", 2, true, {"danger.playthings.hide_most": v})
		var part: float = rig.s.floor_needed * v / 100.0
		var last := INF
		for k in 41:
			rig.s.play_hid = [1, {"p0": part * k / 20.0}]
			var now := Run._play_hid_rest(rig.s, 1, "p0", 1)
			t.check(now <= last + 1e-9 and (last == INF or last - now < 0.09), "%s in 100, %d twentieths paid: less and less, with no step (%.2f)" % [v, k, now])
			last = now
			if k <= 10:
				t.eq(now, 1.0, "whole as long as half of it is not paid")
			t.eq(Run._play_hid_rest(rig.s, 1, "p1", 1), 1.0, "nobody else's pay sinks for it")
		t.check(absf(last - Run.PLAY_HIDE_REST) < 1e-6, "next to nothing at last")
		rig.s.play_hid = [1, {"p0": part * 0.75}]
		t.check(absf(Run._play_hid_rest(rig.s, 1, "p0", 2) - lerpf(1.0, Run.PLAY_HIDE_REST, 0.5 + 0.5)) < 1e-6, "with two hidden each has half of it")
		t.eq(Run._play_hid_rest(rig.s, 2, "p0", 1), 1.0, "and the next count begins anew")
