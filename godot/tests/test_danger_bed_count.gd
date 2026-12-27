# BC1, the bed count's live settings (sim/settings.gd danger.bed_count.*), each shown to do what its row says. The rules
# are tests/prop_bed_count.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Settings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Prop = preload("res://tests/prop_bed_count.gd")
const Worker = preload("res://tests/bed_worker.gd")

static func _rig(tuning: Dictionary) -> Prop.Rig:
	return Prop.Rig.new("bc-set", ["a"] as Array[String], 1, tuning)

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Rules.S_SPRINGERS, float(Rules.SPRINGERS)], [Rules.S_WARN, Rules.WARN], [Rules.S_NERVE, Rules.NERVE], [Rules.S_HEALTH, Rules.HEALTH], [Rules.S_ARM, Rules.ARM],
			[Rules.S_READ, Rules.READ], [Rules.S_JAM, Rules.JAM], [Rules.S_BUZZ, Rules.BUZZ_LOUD]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])
	t.eq(Settings.row(Rules.S_WARN).lo, Rules.WARN_LEAST, "no host sets the warning shorter than it may be")
	t.check(Settings.row(Rules.S_READ).lo > Rules.FUSE.y, "nor a reading over before a springer has stirred")

func test_setting_bed_count_springers(t: T) -> void:
	for many: int in [0, 2, 4]:
		var rig := _rig({String(Rules.S_SPRINGERS): float(many)})
		t.eq(rig.job()["beds"].filter(func(b: Dictionary) -> bool: return b["k"]["springs"]).size(), many, "%d spring up" % many)

## A springer's bed under `tuning`, read up to its stirring: [the rig, the bed's place in the job].
static func _stirred(tuning: Dictionary, foot := false) -> Array:
	var rig := _rig(tuning)
	var i := rig.find(true)
	Prop._stir(rig, i, foot)
	return [rig, i]

static func _amounts(rig: Prop.Rig, type: String) -> Array:
	return rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == type).map(func(e: Dictionary) -> float: return e["amount"])

func test_setting_bed_count_warn(t: T) -> void:
	for secs: float in [0.8, 2.0]:
		var at := _stirred({String(Rules.S_WARN): secs})
		var rig: Prop.Rig = at[0]
		var t0 := rig.s.t
		while rig.bed(at[1])["state"] == &"stir" and rig.s.t - t0 < 5.0:
			rig.tick()
		t.check(absf(rig.s.t - t0 - secs) < 0.06, "the warning lasts %.1f s (%.2f)" % [secs, rig.s.t - t0])

func test_setting_bed_count_nerve(t: T) -> void:
	for much: float in [20.0, 60.0]:
		var rig: Prop.Rig = _stirred({String(Rules.S_NERVE): much})[0]
		rig.tick(60)
		t.eq(_amounts(rig, "dangerStartle"), [much], "the start costs %s" % much)

func test_setting_bed_count_health(t: T) -> void:
	for much: float in [5.0, 40.0]:
		var rig: Prop.Rig = _stirred({String(Rules.S_HEALTH): much})[0]
		rig.tick(60)
		t.eq(_amounts(rig, "dangerHurt"), [much], "the arm costs %s" % much)

func test_setting_bed_count_arm(t: T) -> void:
	for row: Array in [[1.2, 0], [2.2, 1]]:
		var at := _stirred({String(Rules.S_ARM): row[0]}, true)
		var rig: Prop.Rig = at[0]
		rig.at["a"] = [Worker.spot(rig.bed(at[1]), 0.0, Rules.HIP + 1.9), 0.0]
		rig.tick(40)
		t.eq(rig.count("dangerHurt"), row[1], "1.9 m from the hip with an arm of %s m" % row[0])

func test_setting_bed_count_read(t: T) -> void:
	for secs: float in [1.0, 4.0]:
		var rig := _rig({String(Rules.S_READ): secs})
		var i := rig.find(false)
		rig.open("a", i)
		rig.press["a"] = Rules.thing_of(rig.bed(i))
		rig.use["a"] = true
		var t0 := rig.s.t
		while rig.bed(i)["n"][Rules.MARK] == 0 and rig.s.t - t0 < 10.0:
			rig.tick()
		t.check(absf(rig.s.t - t0 - secs) < 0.11, "a band takes %s s (%.2f)" % [secs, rig.s.t - t0])

## A true patient's bed voided in error under `tuning`: the rig, the moment after.
static func _wronged(tuning: Dictionary) -> Prop.Rig:
	tuning[String(Rules.S_SPRINGERS)] = 0.0
	var rig := _rig(tuning)
	var i := rig.find(false, {"false": false})
	rig.open("a", i)
	rig.hold("a", Rules.thing_of(rig.bed(i)), 1.6)
	rig.stand("a", Worker.spot(rig.bed(i), 0.0, Bay.DEEP + 0.6), Rules.aim_point(rig.bed(i), Rules.thing_of(rig.bed(i), true)))
	rig.events.clear()
	rig.hold("a", Rules.thing_of(rig.bed(i), true), 2.1)
	return rig

func test_setting_bed_count_jam(t: T) -> void:
	for secs: float in [5.0, 40.0]:
		var rig := _wronged({String(Rules.S_JAM): secs})
		t.eq(rig.register()["state"], &"jam", "jammed")
		var t0 := float(rig.register()["since"])
		while rig.register()["state"] == &"jam" and rig.s.t - t0 < 60.0:
			rig.tick()
		t.check(absf(rig.s.t - t0 - secs) < 0.11, "for %s s (%.1f)" % [secs, rig.s.t - t0])

func test_setting_bed_count_buzz_loud(t: T) -> void:
	for loud: float in [7.0, 0.0]:
		var rig := _wronged({String(Rules.S_BUZZ): loud})
		t.eq(rig.events.filter(func(e: Dictionary) -> bool: return e["type"] == "dangerNoise").map(func(e: Dictionary) -> float: return e["loud"]), [loud] if loud > 0.0 else [], "the buzz carries %s m" % loud)
