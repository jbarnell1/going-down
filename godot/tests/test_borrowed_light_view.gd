# BL1 on screen: the Reactor in three sections (client/station_sections.gd), its levers (client/dangers/borrowed_light_view.gd) and
# the job's words. The rules are tests/prop_borrowed_light.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Rules = preload("res://sim/dangers/borrowed_light.gd")
const Station = preload("res://sim/station.gd")
const StationView = preload("res://client/station_view.gd")
const SR = preload("res://sim/station_floor.gd")
const Sections = preload("res://client/station_sections.gd")
const View = preload("res://client/dangers/borrowed_light_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const JobView = preload("res://client/job_view.gd")
const QuotaView = preload("res://client/quota_view.gd")
const Assignment = preload("res://sim/assignment.gd")
const Hud = preload("res://client/hud.gd")
const Light = preload("res://tests/station_light.gd")
const Look = preload("res://tests/test_station_look.gd")
const Prop = preload("res://tests/prop_borrowed_light.gd")
const Beds = preload("res://tests/test_bed_count_view.gd")
const Dangers = preload("res://sim/dangers.gd")
const Run = preload("res://sim/run.gd")

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

## A later Reactor as a screen has it: {rig, level, view, base}.
static func _floor(seed: String, depth := 14, jobs := true) -> Dictionary:
	var rig := Prop.Rig.new(seed, ["a", "b"] as Array[String], depth, {}, jobs)
	var level: Level = Look._level(rig.s.plan)
	var base := DangersView.new()
	level.add_child(base)
	base.setup({"plan": rig.s.plan, "place": rig.s.plan.place, "depth": depth, "level": level, "floor_seed": seed, "ward": null})
	base.me = "a"
	var out := {"rig": rig, "level": level, "view": level.get_meta(&"station"), "base": base}
	show(out)
	return out

## The rig's newest state on the screen, `later` seconds on.
static func show(f: Dictionary, later := 0.0) -> void:
	var rig: Prop.Rig = f["rig"]
	var view: StationView = f["view"]
	view.set_power(rig.station().power)
	var block: Variant = Dangers.block(rig.s)
	(f["base"] as DangersView).update(block if block is Dictionary else {}, rig.s.t + later, null, 0.0)
	view._apply()
	view._apply()

## What the host said since the last time, as client/main.gd hands it on.
static func hear(f: Dictionary) -> void:
	var all: Array[Dictionary] = f["rig"].events
	(f["base"] as DangersView).ht = f["rig"].s.t
	(f["base"] as DangersView).on_events(all.slice(int(f.get("heard", 0))))
	f["heard"] = all.size()

## Where somebody at that lever has their eye, and the eye on the lever; `turned`: so far round from it (degrees).
static func look_at(rec: Dictionary, south: bool, turned := 0.0) -> Dictionary:
	var spot := Rules.stand(rec, south)
	var eye := Vector3(spot.x, 1.65, spot.y)
	var d := Rules.point_of(rec, Rules.LEVER_AT) - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z) + deg_to_rad(turned), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}

## The first player's screen and hand for `secs`, a tick at a time: F goes down where `f["base"].holding` is not set yet, is sent as
## client/main.gd sends it, and stays down. Gives the greatest bar and whether it ever showed what the host did not count.
static func hold_f(f: Dictionary, line: int, secs: float, turned := 0.0) -> Dictionary:
	var rig: Prop.Rig = f["rig"]
	var base: DangersView = f["base"]
	base.f_told = true
	rig.by("a", line, false)
	rig.at["a"][1] += deg_to_rad(turned)
	base.look = look_at(rig.levers()[line], false, turned)
	show(f)
	var out := {"most": 0.0, "wrong": 0.0, "asks": 0}
	if not base.holding:
		base.holding = true
		rig.use["a"] = true
		base.went_down()
		if base.press >= 0:
			rig.press["a"] = base.press
	var end := rig.s.t + secs
	while rig.s.t < end - 1e-6:
		rig.tick()
		hear(f)
		show(f)
		var h: Variant = rig.levers()[line]["k"]["hold"]
		var real := (rig.s.t - float(h[1])) / Rules.held_for(line, rig.s.tuning) if h != null else 0.0
		out["most"] = maxf(out["most"], base.press_fill)
		out["wrong"] = maxf(out["wrong"], base.press_fill - real)
		if base.press_again and base.here and rig.s.t - float(f.get("asked", -1.0)) >= 0.25 - 1e-6:
			f["asked"] = rig.s.t
			rig.press["a"] = base.press
			base.asked()
			out["asks"] += 1
	return out

## The light sent there by that lever, whoever does it.
static func send(rig: Prop.Rig, line: int, to: int) -> void:
	Dangers.force_state(rig.s, rig.levers()[line]["id"], Rules.STATES[to + 1])
	rig.tick()

static func f_up(f: Dictionary) -> void:
	f["base"].holding = false
	f["rig"].use["a"] = false
	f["rig"].tick(8)
	hear(f)
	show(f)

static func _up(f: Dictionary) -> Array:
	return (f["view"].sections as Sections).told()["up"]

func test_one_section_is_lit_and_the_lamps_come_up_from_the_lever(t: T) -> void:
	for i in 1 if t.quick else 6:
		var f: Dictionary = _floor("bl-look-%d" % i)
		var rig: Prop.Rig = f["rig"]
		var view: StationView = f["view"]
		t.check(view.sections != null, "the station has its sections")
		t.eq(view.lights()["battensOn"], view.lights()["battens"], "all of it lit before the cut")
		rig.cut()
		show(f, 8.0)
		var now := rig.lit()
		t.check(_up(f)[now] > 0 and _up(f)[(now + 1) % 3] == 0 and _up(f)[(now + 2) % 3] == 0, "the cut leaves %s alone (%s)" % [Rules.LETTERS[now], str(_up(f))])
		rig.pull("a", 1, false)
		show(f, 8.0)
		t.check(_up(f)[1] > 0 and _up(f)[0] == 0 and _up(f)[2] == 0, "the far lever brings it to B alone (%s)" % str(_up(f)))
		rig.pull("a", 0, false)
		var was := -1
		var steps := 0
		var far := 0.0
		for k in 90:
			show(f, k * 0.05)
			var up := _up(f)
			t.check(up[1] == 0 and up[2] == 0 or k < 2, "%.2f s: the section left behind is out" % (k * 0.05))
			steps += 1 if up[0] > was and was >= 0 else 0
			was = up[0]
			var sections: Sections = view.sections
			for row: Array in sections._lamps:
				if float(row[2]) > 0.0 and int(row[0]) == 0:
					far = maxf(far, row[1][0])
		t.check(steps >= 3, "the lamps come up one after the other (%d times, %.0f m)" % [steps, far])
		t.eq(_up(f)[0], (view.sections as Sections)._lamps.filter(func(r: Array) -> bool: return r[0] == 0).size() + (view.sections as Sections)._battens.filter(func(r: Array) -> bool: return r[0] == 0).size(), "all of A")
		# The mains are back: as on any Reactor.
		rig.station().power = 2
		show(f, 0.0)
		t.eq([view.lights()["battensOn"], view.lights()["lampsOn"]], [view.lights()["battens"], view.lights()["lamps"]], "all of it with the power back")
		f["level"].free()

## The light along the middle of the hall's floor, all of it.
static func _hall_light(f: Dictionary) -> Array:
	var hall: Rect2 = f["rig"].s.plan.station["hall"]
	var lights := Light.lights_on(f["level"])
	return range(roundi(hall.position.y / 2.0), roundi(hall.end.y / 2.0)).map(func(y: int) -> float: return Light.light_at(f["level"], lights, Vector3(hall.get_center().x, 0.01, y * 2.0 + 1.0), Vector3.UP))

## The dark is no blinder than its strips and a lamp allow, and the light is a light: worked out from what is lit there.
func test_how_bright_each_section_is(t: T) -> void:
	var f: Dictionary = _floor("bl-look-0")
	var rig: Prop.Rig = f["rig"]
	rig.cut()
	Dangers.force_state(rig.s, rig.levers()[0]["id"], &"b")
	rig.tick(3)
	show(f, 9.0)
	var lights := Light.lights_on(f["level"])
	var hall: Rect2 = rig.s.plan.station["hall"]
	var rows := Rules.rows_of(rig.levers())
	var by := [[], [], []]
	for y in range(roundi(hall.position.y / 2.0), roundi(hall.end.y / 2.0)):
		var which := Rules.A if y >= rows.x else (Rules.B if y >= rows.y else Rules.C)
		by[which].append(Light.light_at(f["level"], lights, Vector3(hall.get_center().x, 0.01, y * 2.0 + 1.0), Vector3.UP))
	# The yardstick: the same hall in the first Reactor's kind of cut, and with the mains.
	var bare := _floor("bl-look-0", 14, false)
	var mains := _hall_light(bare)
	bare["rig"].cut()
	show(bare, 9.0)
	var cut := _hall_light(bare)
	bare["level"].free()
	for all: Array in [by[1], cut, mains]:
		all.sort()
	t.note("the same hall in the old cut: %.3f to %.3f, middle %.3f; with the mains %.3f to %.3f" % [cut[0], cut[-1], cut[cut.size() / 2], mains[0], mains[-1]])
	t.check(by[1][0] > cut[cut.size() / 2] and by[1][0] > 0.08, "B's floor is brighter from end to end than the old cut's middle (%.3f, %.3f)" % [by[1][0], cut[cut.size() / 2]])
	t.check(by[2].min() < 0.05, "C's far floor is dark (%.3f)" % by[2].min())
	for which in 3:
		t.check(float((f["view"].sections as Sections)._strips[which].get_shader_parameter("energy")) == (Sections.STRIP_LIT if which == 1 else Sections.STRIP_DARK), "%s's strips" % Rules.LETTERS[which])
	t.check(float(f["level"].get_meta(&"near_light")) == StationView.NEAR_CUT, "and everybody has their own lamp as in any cut")
	t.note("the hall's floor with the light in B: A %.3f to %.3f, B %.3f to %.3f, C %.3f to %.3f" % [by[0].min(), by[0].max(), by[1].min(), by[1].max(), by[2].min(), by[2].max()])
	f["level"].free()

func test_the_first_reactor_has_none_of_it(t: T) -> void:
	var f: Dictionary = _floor("bl-look-0", 7)
	var rig: Prop.Rig = f["rig"]
	t.check(f["view"].sections == null, "no sections")
	rig.cut()
	show(f, 5.0)
	var l: Dictionary = f["view"].lights()
	t.check(l["battensOn"] == 0 and l["lampsOn"] == l["emergencyOn"] and l["emergencyOn"] > 4, "its cut is the old one (%s)" % str(l))
	f["level"].free()

## What the bar reads of the base (client/dangers/dangers_view.gd): the host's clock, F's number, the records, the live settings.
class Live:
	extends Node
	var ht := 0.0
	var press := -1
	var block := {}
	var tuning: Variant = null
	var holding := true
	var look := {}

## A host may change how long either lever takes: the bar of that lever is full when the host lets it go, the other's as before.
func test_the_bar_follows_the_host(t: T) -> void:
	for row: Array in [[Rules.S_HOLD, 0, 3.0], [Rules.S_FAR, 1, 2.0]]:
		for set_by_host: bool in [false, true]:
			var given := {String(row[0]): row[2]}
			var rig := Prop.Rig.new("bl-look-1", ["a"] as Array[String], 14, given if set_by_host else {})
			rig.cut()
			if int(row[1]) == 0:
				rig.pull("a", 1, false)
			var live := Live.new()
			live.tuning = rig.s.tuning if set_by_host else null
			var view := View.new()
			_tree().root.add_child(live)
			live.add_child(view)
			view.base = live
			var line := int(row[1])
			rig.by("a", line, false)
			rig.press["a"] = rig.offered(line)
			live.press = rig.press["a"]
			rig.use["a"] = true
			live.look = look_at(rig.levers()[line], false)
			var t0 := rig.s.t
			var fill := 0.0
			var was := rig.lit()
			while rig.lit() == was and rig.s.t - t0 < 5.0:
				live.ht = rig.s.t
				live.block = Dangers.block(rig.s)
				if rig.s.t > t0 and rig.s.t < t0 + 0.06:
					t.eq(rig.events.back()["cue"], "grip", "the host says so as it takes the hand")
					view.event(rig.events.back(), rig.s.t)
				fill = view.press_fill_of(rig.levers()[line], true)
				rig.tick()
			t.check(fill > 0.85, "lever %d, %s: it goes over after %.2f s, the bar then at %.2f" % [line, "the host's own number" if set_by_host else "the game's", rig.s.t - t0, fill])
			t.check(view.press_fill_of(rig.levers()[line], true) >= 0.0, "a bar")
			t.check(absf(rig.s.t - t0 - (float(row[2]) if set_by_host else Rules.held_for(line))) < 0.11, "and it takes what the host says (%.2f s)" % (rig.s.t - t0))
			# Not full long before it goes either.
			live.ht = rig.s.t
			live.block = Dangers.block(rig.s)
			t0 = rig.s.t
			view.event({"type": "dangerCue", "cue": "grip", "t": t0}, t0)
			var half := 0.0
			for part: float in [0.0, 0.5]:
				live.ht = t0 + part * (float(row[2]) if set_by_host else Rules.held_for(line))
				live.block = Dangers.block(rig.s)
				half = view.press_fill_of(rig.levers()[line], true)
			t.check(absf(half - 0.5) < 0.01, "lever %d: half way the bar is at %.2f" % [line, half])
			live.ht = t0 + 0.5 + (float(row[2]) if set_by_host else Rules.held_for(line))
			t.eq(view.press_fill_of(rig.levers()[line], true), 0.0, "well past its time and nothing done: the host let that hand go")
			view.event({"type": "dangerCue", "cue": "grip", "t": float(Rules.newest(rig.levers())["since"]) - 0.1}, t0)
			live.ht = t0 + 0.4
			t.eq(view.press_fill_of(rig.levers()[line], true), 0.0, "nor does a grip count from before the light was there")
			view.free()
			live.free()

func test_the_lever_says_what_it_does(t: T) -> void:
	var f: Dictionary = _floor("bl-look-1")
	var rig: Prop.Rig = f["rig"]
	var base: DangersView = f["base"]
	var at := func(line: int, south: bool) -> Array:
		var rec := rig.levers()[line]
		var spot := Rules.stand(rec, south)
		var hand := Rules.point_of(rec, Rules.LEVER_AT)
		var eye := Vector3(spot.x, 1.65, spot.y)
		var d := hand - eye
		base.look = {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}
		show(f)
		return [base.press_prompt, base.press]
	t.eq(at.call(0, false), ["", -1], "nothing before the cut")
	rig.cut()
	for now in 3:
		Dangers.force_state(rig.s, rig.levers()[0]["id"], Rules.STATES[now + 1])
		rig.tick(3)
		for line in 2:
			for south: bool in [true, false]:
				var to: int = [[Rules.B, -1], [Rules.A, Rules.C], [-1, Rules.B]][now][line]
				var where := "light in %s, lever %d, %s" % [Rules.LETTERS[now], line, "the lift's side" if south else "the far side"]
				if to < 0:
					# Neither of its sections has it: where it is, no bar, and F does nothing.
					t.eq(at.call(line, south)[0], "LIGHT IS IN " + Rules.LETTERS[now], where)
					base.holding = true
					show(f)
					t.eq(base.press_fill, -1.0, where + ": no bar")
					base.holding = false
					rig.by("a", line, south)
					rig.press["a"] = base.press
					rig.use["a"] = true
					rig.tick(40)
					rig.use["a"] = false
					rig.tick(8)
					t.eq(rig.lit(), now, where + ": and it does nothing")
					continue
				t.eq(at.call(line, south), ["HOLD F  LIGHT TO " + Rules.LETTERS[to], Rules.thing(line, to)], where)
				# What the screen offers the host takes.
				rig.by("a", line, south)
				rig.press["a"] = base.press
				rig.use["a"] = true
				rig.tick(3)
				t.check(rig.levers()[line]["k"]["hold"] != null, "and the host takes it")
				# The bar is full when that lever goes over, not when the other would.
				base.holding = true
				hear(f)
				show(f)
				var t0 := rig.s.t
				rig.tick(8)
				show(f)
				t.check(absf(base.press_fill - (rig.s.t - t0) / Rules.held_for(line)) < 0.02, "%s: the bar is at %.2f after %.2f s" % [where, base.press_fill, rig.s.t - t0])
				base.holding = false
				rig.use["a"] = false
				rig.tick(8)
				show(f)
		# The arm: toward the lift for A, up for B, away for C, on whichever wall it stands.
		show(f, 1.0)
		for id: int in base._views:
			var v: Variant = base._views[id]
			if v is View:
				var knob: Vector3 = (v as View).to_global(v.arm.transform * Vector3(0, 0.36, 0)) - (v as View).to_global(v.arm.position)
				t.eq(signf(snappedf(knob.z, 0.05)), [1.0, 0.0, -1.0][now], "light in %s: the arm leans there" % Rules.LETTERS[now])
	f["level"].free()

## BL1c: F kept down at a lever that has nothing to do begins its pull as the light comes, the bar is the host's count, and one
## press is one pull.
func test_f_kept_down_waits_for_the_light(t: T) -> void:
	for line in 2:
		var f: Dictionary = _floor("bl-look-1")
		var rig: Prop.Rig = f["rig"]
		var base: DangersView = f["base"]
		rig.cut()
		var far: int = [Rules.C, Rules.A][line]
		var lights := func(to: int) -> void: send(rig, 1 - line, to)
		lights.call(far)
		var got := hold_f(f, line, 2.0)
		t.eq([base.press_prompt, base.press_fill, got["asks"], rig.lit()], ["LIGHT IS IN " + Rules.LETTERS[far], -1.0, 0, far], "lever %d: nothing to do, no bar, no ask" % line)
		lights.call(Rules.B)
		got = hold_f(f, line, Rules.held_for(line) + 0.4)
		t.eq(rig.lit(), line * 2, "lever %d: the light is there, F was down already: it goes over" % line)
		t.check(got["most"] > 0.85 and got["most"] < 1.0 and got["wrong"] < 0.05, "and the bar was the host's count (up to %.2f, at most %.2f ahead)" % [got["most"], got["wrong"]])
		got = hold_f(f, line, 4.0)
		t.eq([rig.lit(), got["most"], got["asks"]], [line * 2, 0.0, 0], "lever %d: F still down does not throw it back" % line)
		f_up(f)
		hold_f(f, line, Rules.held_for(line) + 0.4)
		t.eq(rig.lit(), Rules.B, "a new press does")
		f_up(f)
		# A friend at the other lever takes it away in the middle, and brings it back.
		hold_f(f, line, Rules.held_for(line) * 0.5)
		lights.call(far)
		got = hold_f(f, line, 2.0)
		t.eq([rig.lit(), base.press_fill], [far, -1.0], "lever %d: taken away by a friend" % line)
		lights.call(Rules.B)
		got = hold_f(f, line, Rules.held_for(line) + 0.4)
		t.check(rig.lit() == line * 2 and got["wrong"] < 0.05, "and with it back the pull begins anew")
		f_up(f)
		f["level"].free()

func test_a_look_brings_no_f_with_it(t: T) -> void:
	var f: Dictionary = _floor("bl-look-1")
	var rig: Prop.Rig = f["rig"]
	var base: DangersView = f["base"]
	rig.cut()
	send(rig, 0, Rules.B)
	hold_f(f, 0, 0.3, 120.0)
	var got := hold_f(f, 0, 3.0)
	t.eq([base.press_prompt, rig.lit(), got["most"], got["asks"]], ["HOLD F  LIGHT TO A", Rules.B, 0.0, 0], "F from somewhere else: no pull and no bar")
	got = hold_f(f, 1, 3.0)
	t.eq([base.press_prompt, rig.lit(), got["most"]], ["HOLD F  LIGHT TO C", Rules.B, 0.0], "nor at the other lever")
	f_up(f)
	send(rig, 1, Rules.C)
	hold_f(f, 0, 0.5)
	got = hold_f(f, 1, 2.0)
	t.eq([base.press_prompt, rig.lit(), got["most"], got["asks"]], ["HOLD F  LIGHT TO B", Rules.C, 0.0, 0], "F that waits at the near lever, taken along to the far one: nothing")
	f_up(f)
	send(rig, 1, Rules.B)
	# F that went down here and looked behind it: the hand is off, and on again as it looks back.
	hold_f(f, 0, 1.0)
	got = hold_f(f, 0, 0.6, 170.0)
	t.eq([base.press, got["most"]], [-1, 0.0], "nothing with the back to it")
	t.check(base._views.values().all(func(v: Node3D) -> bool: return not v is View or (v as View)._grip < 0.0), "and that grip is over: no bar of it until the host has the hand again")
	got = hold_f(f, 0, 1.0)
	t.check(rig.lit() == Rules.B and got["wrong"] < 0.05, "it counts from the start (%.2f ahead)" % got["wrong"])
	hold_f(f, 0, 1.0)
	t.eq(rig.lit(), Rules.A, "and goes over")
	f["level"].free()

func test_two_hands_on_a_lever(t: T) -> void:
	var f: Dictionary = _floor("bl-look-1")
	var rig: Prop.Rig = f["rig"]
	rig.cut()
	send(rig, 0, Rules.B)
	# A friend's hand was there first and lets go just before the end: the bar is never full, and this one goes on by itself.
	rig.by("b", 0, true)
	rig.press["b"] = rig.offered(0)
	rig.use["b"] = true
	rig.tick(2)
	hold_f(f, 0, 1.25)
	rig.use["b"] = false
	var got := hold_f(f, 0, 0.4)
	t.check(rig.lit() == Rules.B and got["most"] < 1.0, "let go just before the end: the bar at %.2f" % got["most"])
	hold_f(f, 0, 1.6)
	t.eq(rig.lit(), Rules.A, "and the other hand does it")
	hold_f(f, 0, 3.0)
	t.eq(rig.lit(), Rules.A, "once")
	f["level"].free()

## The same with the real host and two clients, 200 ms each way, uneven, 3 messages in 100 lost: each has its own screen and asks as
## client/main.gd does. The one waits at a lever with F down, the other brings the light at the other lever and lets go late: at both
## levers, from both sides.
class Far:
	extends "res://tests/prop_wrong_address.gd".Game
	const Lever = preload("res://sim/dangers/borrowed_light.gd")
	const Screen = preload("res://tests/test_borrowed_light_view.gd")
	const Net2 = preload("res://net/transport.gd")
	const Host2 = preload("res://net/host.gd")
	var screens := {}
	var heard := {}
	var asked := {}

	func _init(seed: String, ids: Array) -> void:
		rules = Prop._rules(true, 14)
		net = Net2.MemoryNetwork.new(seed, Net2.LinkConfig.make(0.2, 0.05, 0.03))
		var roster: Array[String] = []
		roster.assign(ids)
		host = Host2.new(net.connect_peer("host"), seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), roster)
		host.enable_late_floors("")
		for id in roster:
			join(id)
			var d := DangersView.new()
			(Engine.get_main_loop() as SceneTree).root.add_child(d)
			d.setup({"plan": null, "place": "station", "depth": 14, "level": null, "ward": null})
			d.me = id
			d.f_told = true
			screens[id] = d
			heard[id] = 0
			asked[id] = -1.0
		secs(1.5)

	func levers() -> Array[Dictionary]:
		return Lever.levers_of(host.state.dangers.records)

	func cut() -> void:
		var h: Vector2 = (host.state.plan.station["hall"] as Rect2).get_center()
		go(bodies.keys()[0], Vector3(h.x, 0, h.y + 3))
		for _k in 300:
			step_all()
			if (host.state.station as SR.StationFloor).power != SR.Power.NORMAL:
				break
			if (host.state.station as SR.StationFloor).hold_left > 0.0:
				(host.state.station as SR.StationFloor).hold_left = 0.01

	func to(id: String, line: int, south: bool) -> void:
		var spot := Lever.stand(levers()[line], south)
		go(id, Vector3(spot.x, 0, spot.y), Lever.point_of(levers()[line], Lever.LEVER_AT) * Vector3(1, 0, 1))
		(screens[id] as DangersView).look = Screen.look_at(levers()[line], south)

	func f(id: String, down: bool) -> void:
		var d: DangersView = screens[id]
		d.holding = down
		held.erase(id)
		d.let_go()
		if down:
			held[id] = true
			d.went_down()
			if d.press >= 0:
				ops[id] = d.press
				asked[id] = now

	func step_all() -> void:
		for p in host.state.players:
			(host.state.station as SR.StationFloor).grace[p.id] = now + 1000.0
		tick()
		for id: String in screens:
			var c: Client = clients[id]
			var d: DangersView = screens[id]
			var there: Variant = c.latest.get("dangers")
			d.on_events(c.events.slice(int(heard[id])))
			heard[id] = c.events.size()
			d.update(there if there is Dictionary else {}, c.clock.host_time(now), null, STEP)
			if d.press_again and d.here and now - float(asked[id]) >= 0.25 - 1e-6:
				asked[id] = now
				ops[id] = d.press
				d.asked()

func test_the_light_comes_to_a_waiting_hand_far_away(t: T) -> void:
	for i in 4 if t.quick else 16:
		var line := i % 2
		var south := i % 4 > 1
		var from: int = [Rules.C, Rules.A][line]
		var g := Far.new("bl-far-%d" % i, ["a", "b"])
		g.cut()
		Dangers.force_state(g.host.state, g.levers()[0]["id"], Rules.STATES[from + 1])
		g.to("a", line, south)
		g.to("b", 1 - line, not south)
		for _k in 20:
			g.step_all()
		var near: DangersView = g.screens["a"]
		t.eq(near.press_prompt, "LIGHT IS IN " + Rules.LETTERS[from], "%d: lever %d, %s" % [i, line, "the lift's side" if south else "the far side"])
		g.f("a", true)
		for _k in 10:
			g.step_all()
		g.f("b", true)
		var came := -1.0
		var went := -1.0
		var shown := -1.0     # when the near one's bar was last above nothing without the host having counted within the way there and back
		var counted := -10.0
		var most := 0.0
		var goes := 0
		var was := from
		for _k in 160:
			g.step_all()
			var lit := Rules.lit(g.levers())
			if lit != was:
				goes += 1
				was = lit
			if lit == Rules.B and came < 0.0:
				came = g.now
			if lit == line * 2 and went < 0.0:
				went = g.now
			if g.levers()[line]["k"]["hold"] != null:
				counted = g.now
			most = maxf(most, near.press_fill)
			if near.press_fill > 0.0 and g.now - counted > 0.7:
				shown = g.now
		t.eq([was, goes], [line * 2, 2], "%d: to B, on by the waiting hand, and there it stays with both F still down" % i)
		t.check(went - came > Rules.held_for(line) and went - came < Rules.held_for(line) + 1.2, "%d: %.2f s after it came" % [i, went - came])
		t.check(shown < 0.0 and most > 0.5 and most < 1.0, "%d: the bar was the host's count (up to %.2f, alone at %.2f)" % [i, most, shown])
		for id: String in g.screens:
			(g.screens[id] as DangersView).free()

func test_the_panel_says_why(t: T) -> void:
	var f: Dictionary = _floor("bl-look-0")
	var rig: Prop.Rig = f["rig"]
	var view: StationView = f["view"]
	rig.cut()
	var cab := rig.station().cabinet
	var block := {"power": 1, "holder": "a", "fuseAt": null, "cassette": true, "status": {"a": "up"}, "players": {"a": [cab.x + 0.5, 0.0, cab.z]}}
	show(f)
	view.show_block(block, "a")
	t.eq(view.prompt, StationView.UNFED_PROMPT, "no light in A: it says so")
	t.check(float(view.socket_lamp.get_shader_parameter("energy")) < 0.1, "and its lamp is dead")
	rig.bring("b")
	show(f)
	view.show_block(block, "a")
	t.eq(view.prompt, StationView.INSTALL_PROMPT, "with light in A it takes the fuse")
	t.check(float(view.socket_lamp.get_shader_parameter("energy")) > 1.0, "and its lamp is red")
	f["level"].free()

func test_the_words(t: T) -> void:
	for row: String in JobView.LIGHT_ARRIVED.split("\n"):
		t.check(row.length() <= Hud.BRIEF_COLS, "a row of the briefing fits (%d): %s" % [row.length(), row])
	t.eq(JobView.LIGHT_ARRIVED.split("\n").size(), 2, "two rows")
	var rig := Prop.Rig.new("bl-words", ["a"] as Array[String])
	# WR2: while every lamp burns neither the lift's panel nor the counter says a word of the power, as on the first Reactor.
	t.eq([QuotaView.panel_text(null, rig.job()), Assignment.line(rig.job())], ["", ""], "before the cut")
	t.check(Run.job_missing(rig.s), "(the lift waits for the job all the same)")
	rig.cut()
	t.eq([QuotaView.panel_text(null, rig.job()), Assignment.line(rig.job())], ["POWER NOT BACK.", "LIGHT IN C"], "the lift's panel and the counter, once it is cut")
	t.eq(JobView.rows_of(rig.job()).size(), 0, "no list")
	# What the station says of its sections is letters: no word of the four.
	for text: String in [JobView.LIGHT_ARRIVED, StationView.UNFED_PROMPT, View.PROMPT, View.ELSEWHERE]:
		for word: String in ["move", "watch", "still", "light on them", "wake", "body", "crew"]:
			t.check(not text.to_lower().contains(word), "\"%s\" says nothing of who is there" % text)

## Told when the lights go, once, with the counter's first letter: before that every lamp burns and there is nothing to send. Who
## comes after the cut is told then; who comes when it is done, never.
func test_the_briefing_comes_with_the_cut(t: T) -> void:
	var rig := Prop.Rig.new("bl-told", ["a"] as Array[String])
	var hud := Hud.new()
	var say := Beds.Say.new()
	var jv := JobView.new()
	for phase: String in ["arriving", "unloading", "away", "away"]:
		jv.update(Dangers.block(rig.s), "0/14", phase, false, hud, say)
	t.eq([hud.job_line, say.said], ["", []], "while the lamps burn: not a word")
	rig.cut()
	for _k in 3:
		jv.update(Dangers.block(rig.s), "0/14", "away", false, hud, say)
	t.eq([hud.job_line, say.said], ["LIGHT IN C", [JobView.LIGHT_ARRIVED]], "at the cut, once")
	rig.bring("a")
	jv.update(Dangers.block(rig.s), "0/14", "away", false, hud, say)
	t.eq([hud.job_line, say.said.size()], ["LIGHT IN A", 1], "and not again")
	var late := JobView.new()
	late.update(Dangers.block(rig.s), "0/14", "away", false, hud, say)
	t.eq(say.said.size(), 2, "who comes after the cut is told as they come")
	rig.station().power = SR.Power.RESTORED
	Prop.Worker.sign_off(rig.s)
	jv.update(Dangers.block(rig.s), "0/14", "away", true, hud, say)
	JobView.new().update(Dangers.block(rig.s), "0/14", "away", true, hud, say)
	t.eq([hud.job_line, say.said.size()], ["BORROWED LIGHT DONE", 2], "done: nothing more is said, to nobody")
	hud.free()

## Whichever has the light: its part of the hall can be seen to be lit, on every floor. (Of A the hall has one row on many, at the
## edge of its lamps: the landing is the rest of it.)
func test_every_section_is_lit_when_it_is_its_turn(t: T) -> void:
	var least := [INF, INF, INF]
	var middle := [INF, INF, INF]
	for i in 4 if t.quick else 30:
		var f := _floor("bl-lit-%d" % i, 14 + 7 * (i % 2))
		var rig: Prop.Rig = f["rig"]
		rig.cut()
		var hall: Rect2 = rig.s.plan.station["hall"]
		var rows := Rules.rows_of(rig.levers())
		var first := roundi(hall.position.y / 2.0)
		for which in 3:
			Dangers.force_state(rig.s, rig.levers()[0]["id"], Rules.STATES[which + 1])
			rig.tick(3)
			show(f, 9.0)
			var all := _hall_light(f)
			var own: Array = range(all.size()).filter(func(k: int) -> bool: return (Rules.A if first + k >= rows.x else (Rules.B if first + k >= rows.y else Rules.C)) == which).map(func(k: int) -> float: return all[k])
			if own.is_empty():
				continue
			own.sort()
			least[which] = minf(least[which], own[0])
			middle[which] = minf(middle[which], own[own.size() / 2])
			t.check(own[0] >= 0.04 and (own.size() < 3 or own[own.size() / 2] >= 0.09), "%d: %s has its light (%s)" % [i, Rules.LETTERS[which], str(own.map(func(v: float) -> float: return snappedf(v, 0.001)))])
		f["level"].free()
	t.note("the darkest floors, A, B, C: the hall's middle place %s, its darkest %s" % [middle.map(func(v: float) -> float: return snappedf(v, 0.001)), least.map(func(v: float) -> float: return snappedf(v, 0.001))])

## The lamps the four go by are the lamps on the screen: the same places, the same section, and none counts before it burns there.
func test_the_rules_lamps_are_the_pictures(t: T) -> void:
	for i in 3 if t.quick else 40:
		var f := _floor("bl-same-%d" % i, 14 + 7 * (i % 2))
		var rig: Prop.Rig = f["rig"]
		var view: StationView = f["view"]
		var table: PackedFloat64Array = rig.levers()[0]["k"]["lamps"]
		var drawn: Array[Light3D] = []
		for d: Dictionary in view.lamps:
			drawn.append(d["light"])
		drawn.append_array((f["level"] as Level).main_lights)
		# The lamps drawn at each place of the rules' table (a batten may hang over an amber lamp).
		var of := {}
		var found := 0
		for k in range(0, table.size(), Rules.LAMP_ROW):
			var here := Vector2(table[k], table[k + 1])
			if of.has(here):
				continue
			of[here] = drawn.filter(func(l: Light3D) -> bool: return Vector2(l.position.x - table[k], l.position.z - table[k + 1]).length() < 0.02)
			found += (of[here] as Array).size()
		var same := found == drawn.size() and found == table.size() / Rules.LAMP_ROW and of.values().all(func(a: Array) -> bool: return not a.is_empty())
		t.check(same, "%d: the same %d lamps (%d in the rules)" % [i, drawn.size(), table.size() / Rules.LAMP_ROW])
		if not same:
			f["level"].free()
			continue
		rig.cut()
		var early := 0
		var missing := 0
		for pull: Array in [[], [1, false], [0, false], [0, true], [1, true]]:
			if not pull.is_empty():
				rig.pull("b", pull[0], pull[1])
			var t0 := rig.s.t
			for k in 130:
				show(f, k * 0.05)
				var burn := Rules.burning(table, rig.levers(), t0 + k * 0.05)
				for q in burn:
					for l: Light3D in of[q]:
						early += 1 if not l.visible or l.light_energy <= 0.0 else 0
				if k == 129:
					missing += absi(drawn.filter(func(l: Light3D) -> bool: return l.visible and l.light_energy > 0.0).size() - burn.size())
		t.eq([early, missing], [0, 0], "%d: none counts that is not burning, and in the end all that burn count" % i)
		f["level"].free()

## Each lamp that comes up is heard by itself: one strike at each place, from that place, in the rules' order, never two at once;
## short, in the mix's band, and after the relay's slam, which is at the pull.
func test_each_lamp_is_heard_to_strike(t: T) -> void:
	var closest := INF
	for i in 2 if t.quick else 20:
		var f := _floor("bl-strike-%d" % i, 14 + 7 * (i % 2))
		var rig: Prop.Rig = f["rig"]
		var sec: Sections = f["view"].sections
		if not sec.is_inside_tree():
			(Engine.get_main_loop() as SceneTree).root.add_child(f["level"])
		var table: PackedFloat64Array = rig.levers()[0]["k"]["lamps"]
		rig.cut()
		show(f, 9.0)
		rig.pull("b", 1, i % 2 == 0)
		sec.struck.clear()
		var last := Rules.newest(rig.levers())
		var from := Rules.line_from(rig.levers())
		var due := {}
		for k in range(0, table.size(), Rules.LAMP_ROW):
			if int(table[k + 2]) == rig.lit():
				due[Sections._key(Vector3(table[k], 0, table[k + 1]))] = table[k + 3 + from]
		var at := {}
		for k in 150:
			var had := sec.struck.size()
			var t1 := k / 60.0
			show(f, float(last["since"]) + t1 - rig.s.t)
			for n in range(had, sec.struck.size()):
				var key := Sections._key(sec.struck[n][1])
				t.check(due.has(key) and not at.has(key), "%d: a strike at a lamp of the section, once" % i)
				at[key] = t1
				t.check(absf(t1 - float(due.get(key, INF))) <= 1.0 / 60.0 + 1e-3, "%d: with its light (%.2f, %.2f)" % [i, t1, due.get(key, INF)])
		t.eq(at.size(), due.size(), "%d: every lamp of %s" % [i, Rules.LETTERS[rig.lit()]])
		var times := due.values()
		times.sort()
		for k in range(1, times.size()):
			closest = minf(closest, times[k] - times[k - 1])
		f["level"].free()
	t.check(closest >= 0.05, "never two at once: %.3f s apart at the least" % closest)
	t.note("lamps %.3f s apart at the least" % closest)
	var m := View.measure(Sections.SND_STRIKE)
	t.check(View.in_band(m, &"effect") and Sections.SND_STRIKE.get_length() < 0.2, "short and in the band (%s)" % str(m))
	t.check(Rules.FIRST >= 0.2 and Rules.FIRST <= 0.3 and View.RELAY_AT > 0.5, "after the relay's slam")

## The walls and the ceiling of the section with light have most of what the mains give them, soon after the lever; the others none
## (a player's own lamp shows the floor far down the hall, so it is up there that a dark section is told). With the power back
## the side rooms have their own fill again.
func test_the_lit_sections_walls_and_ceiling_come_up(t: T) -> void:
	for i in 2 if t.quick else 12:
		var f := _floor("bl-walls-%d" % i, 14 + 7 * (i % 2))
		var rig: Prop.Rig = f["rig"]
		var view: StationView = f["view"]
		var own: Texture2D = view.mat_wall_c.get_shader_parameter("fill_tex")
		rig.cut()
		var of := Rules.sections(rig.s.plan, Rules.rows_of(rig.levers()))
		for pull: Array in [[], [1, false], [0, false], [0, true], [1, true]]:
			if not pull.is_empty():
				rig.pull("b", pull[0], pull[1])
			for after: float in [0.1, 2.0]:
				show(f, float(Rules.newest(rig.levers())["since"]) + after - rig.s.t)
				var img := (view.sections as Sections)._fill_img
				t.check(view.mat_wall_c.get_shader_parameter("fill_tex") == (view.sections as Sections)._fill_tex and view.mat_ceil.get_shader_parameter("fill_tex") == (view.sections as Sections)._fill_tex, "%d: by the sections" % i)
				var least := INF
				var most := 0.0
				var other := 0.0
				for c: Vector2i in of:
					if c.x < 0 or c.y < 0 or c.x >= img.get_width() or c.y >= img.get_height():
						continue
					var v := img.get_pixel(c.x, c.y) * float(view.mat_wall_c.get_shader_parameter("fill"))
					if int(of[c]) == rig.lit():
						least = minf(least, minf(v.r, v.g))
						most = maxf(most, maxf(v.r, v.g))
					else:
						other = maxf(other, maxf(v.r, v.g))
				if after > 1.0:
					t.check(least > 0.7 * StationView.SELF_LIT and most <= StationView.SELF_LIT + StationView.FILL_REF, "%d %s: all of the lit section's (%.3f to %.3f)" % [i, Rules.LETTERS[rig.lit()], least, most])
				else:
					t.check(most == 0.0, "%d %s: none of it before its first lamp" % [i, Rules.LETTERS[rig.lit()]])
				t.check(other == 0.0, "%d %s: none in the others (%.3f)" % [i, Rules.LETTERS[rig.lit()], other])
		rig.station().power = SR.Power.RESTORED
		rig.tick()
		show(f, 0.0)
		t.check(view.mat_wall_c.get_shader_parameter("fill_tex") == own and view.mat_ceil.get_shader_parameter("fill_tex") == own, "%d: the mains' own fill again" % i)
		f["level"].free()

## Few triangles and few things to draw: what it adds to a floor that has plenty.
func test_how_much_it_adds(t: T) -> void:
	var f: Dictionary = _floor("bl-look-0")
	var tris := 0
	var meshes := 0
	var nodes: Array = f["base"].find_children("*", "MeshInstance3D", true, false) + (f["view"].sections as Node).find_children("*", "MeshInstance3D", true, false)
	for mi: MeshInstance3D in nodes:
		meshes += 1
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			tris += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	t.check(tris <= 1800 and meshes <= 24, "%d triangles in %d pieces" % [tris, meshes])
	t.note("the job adds %d triangles in %d pieces" % [tris, meshes])
	f["level"].free()
