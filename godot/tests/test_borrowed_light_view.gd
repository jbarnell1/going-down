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
const Dangers = preload("res://sim/dangers.gd")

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
				var to := Rules.target(line, south, now)
				t.eq(at.call(line, south), ["HOLD F  LIGHT TO " + Rules.LETTERS[to], Rules.thing(line, to)], "light in %s, lever %d, %s" % [Rules.LETTERS[now], line, "the lift's side" if south else "the far side"])
				# What the screen offers the host takes.
				rig.by("a", line, south)
				rig.press["a"] = base.press
				rig.use["a"] = true
				rig.tick(3)
				t.check(rig.levers()[line]["k"]["hold"] != null, "and the host takes it")
				rig.use["a"] = false
				rig.tick(8)
		# The arm: toward the lift for A, up for B, away for C, on whichever wall it stands.
		show(f, 1.0)
		for id: int in base._views:
			var v: Variant = base._views[id]
			if v is View:
				var knob: Vector3 = (v as View).to_global(v.arm.transform * Vector3(0, 0.36, 0)) - (v as View).to_global(v.arm.position)
				t.eq(signf(snappedf(knob.z, 0.05)), [1.0, 0.0, -1.0][now], "light in %s: the arm leans there" % Rules.LETTERS[now])
	f["level"].free()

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
	rig.pull("b", 0, false)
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
	t.eq(QuotaView.panel_text(null, rig.job()), "POWER NOT BACK.", "the lift's panel")
	t.eq(JobView.rows_of(rig.job()).size(), 0, "no list")
	# What the station says of its sections is letters: no word of the four.
	for text: String in [JobView.LIGHT_ARRIVED, StationView.UNFED_PROMPT, View.PROMPT]:
		for word: String in ["move", "watch", "still", "light on them", "wake", "body", "crew"]:
			t.check(not text.to_lower().contains(word), "\"%s\" says nothing of who is there" % text)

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
		for pull: Array in [[], [0, false], [0, true], [1, true], [1, false]]:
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
		rig.pull("b", 1, false) if rig.lit() != Rules.C else rig.pull("b", 1, true)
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
		for pull: Array in [[], [0, false], [0, true], [1, true], [1, false]]:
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
