# PZ2, the breakers on screen (client/dangers/breakers_view.gd, breakers_cut.gd, the #ifdef BREAKERS parts of
# client/annex_shade.gdshader and annex_glow.gdshader; its part of client/main.gd and client/dangers/dangers_view.gd) and
# over the network.
#   1. The dark: exact to the block, one block's lamps and panels and signs, the floor's light count never up, everything
#      as it was after; with no panel on the floor the Annex's shaders are the ones it had.
#   2. Early dark, late light, by the moments being drawn. The lamp says what the room says.
#   3. The aim: what F says and does at each switch, the door (held or not, the same word) and the finds. A try flares the lamp.
#   4. Drawn as the host says, and the same by a screen that comes late. Nothing is left hanging behind the two.
#   5. With a real host and two screens, with no delay and with 200 ms each way.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/test_breakers_view.gd")
const Prop = preload("res://tests/prop_breakers.gd")
const LockProp = preload("res://tests/prop_lens_lock.gd")
const Run = preload("res://sim/run.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Client = preload("res://net/client.gd")
const RoomClient = preload("res://net/room_client.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const Protocol = preload("res://net/protocol.gd")
const Places = preload("res://sim/places.gd")
const PlayLink = preload("res://client/play_link.gd")
const Dangers = preload("res://sim/dangers.gd")
const Rules = preload("res://sim/dangers/breakers.gd")
const View = preload("res://client/dangers/breakers_view.gd")
const Cut = preload("res://client/dangers/breakers_cut.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const Level = preload("res://client/level.gd")
const PlanDump = preload("res://client/plan_dump.gd")

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _panel(state := &"up", n: Array = [0.0, 0.0, 0.0], since := 0.0) -> Dictionary:
	return {"id": 0, "kind": "breakers", "x": 10.0, "y": 0.0, "z": 20.0, "level": 0, "yaw": 0.0, "state": String(state), "since": since, "n": n}

static func _cab(state := &"shut", n: Array = [0, 0, 24.0, 40.0], since := 0.0) -> Dictionary:
	return {"id": 1, "kind": "breakers", "x": 30.0, "y": 0.0, "z": 45.0, "level": 0, "yaw": 0.0, "state": String(state), "since": since, "n": n}

static func _base(recs: Array, ctx := {}) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup(ctx)
	v.update({"r": recs}, 0.0, null, 0.0)
	return v

## A real Annex floor with its level and its views: [run state, level, base, panel's view, cabinet's view].
static func _floor(seed: String) -> Array:
	var s := Prop._floor_of(seed, ["breakers"])
	var lv := Level.new()
	lv.build(PlanDump.dump(s.plan, Run.car_geometry(s.plan)), s.plan.seed, s.plan)
	_tree().root.add_child(lv)
	var b := DangersView.new()
	lv.add_child(b)
	b.setup({"plan": s.plan, "level": lv, "place": "annex"})
	b.update(Dangers.block(s), s.t, null, 0.0)
	return [s, lv, b, b._views[0], b._views[1]]

static func _boxes_of(m: ShaderMaterial) -> Array:
	return Array(m.get_shader_parameter("cut_box")).filter(func(v: Vector4) -> bool: return v.z > v.x)

# --- 1. the dark -------------------------------------------------------------------------------------------------

func test_the_shaders_are_as_they_were_without_it(t: T) -> void:
	var s := Prop._floor_of("pz2-0", [])
	var lv := Level.new()
	lv.build(PlanDump.dump(s.plan, Run.car_geometry(s.plan)), s.plan.seed, s.plan)
	for p: Dictionary in lv.panels:
		t.check((p["mat"] as ShaderMaterial).shader.resource_path.begins_with("res://client/annex_"), "a floor without a panel has the Annex's own shaders")
	t.check(lv.main_lights.all(func(l: Light3D) -> bool: return l.light_specular == 0.5), "and its lamps as they were")
	lv.free()
	# All of it is inside #ifdef, and nothing defines it but the variant.
	for path: String in [Cut.SHADE, Cut.GLOW, Cut.FLAT]:
		var plain := ""
		var depth := 0
		for line: String in (load(path) as Shader).code.split("\n"):
			if line.begins_with("#ifdef BREAKERS"):
				depth += 1
			elif line.begins_with("#endif"):
				depth -= 1
			elif depth == 0:
				plain += line
		t.check(not plain.contains("cut") and not plain.contains("light()") and not plain.contains("discard;}") and depth == 0, "%s: outside #ifdef BREAKERS there is none of it" % path)
		t.check(not (load(path) as Shader).code.contains("#define") and Cut.variant(path).code.contains("\n#define BREAKERS\n"), "%s: only the variant defines it" % path)

func test_a_cut_block(t: T) -> void:
	for seed: String in ["pz2-0", "pz2-1"]:
		var f := _floor(seed)
		var lv: Level = f[1]
		var b: DangersView = f[2]
		var v: View = f[3]
		var recs: Array = Dangers.block(f[0])["r"].duplicate(true)
		var level := int(recs[0]["level"])
		var corner: Array = Prop._records(f[0])[0]["k"]["blocks"][1]
		var rect := Rect2(corner[0], corner[1], 12.0, 12.0)
		var energy := lv._base_energy.duplicate()
		var lights := lv.find_children("*", "Light3D", true, false).size()
		var mats := v.cut._mats.size()
		t.check(mats > 8, "%s: the level's surfaces have the dark in their shader before anything is pulled (%d)" % [seed, mats])
		t.check(lv.main_lights.all(func(l: Light3D) -> bool: return l.light_specular * 2.0 == 0.875), "%s: and every ceiling lamp its mark" % seed)
		for other: Node in lv.find_children("*", "Light3D", true, false):
			t.check(other in lv.main_lights or absf((other as Light3D).light_specular * 2.0 - 0.875) > 0.05, "%s: which no other light has" % seed)
		var signs := lv.emergency_nodes.duplicate()
		t.check(not signs.is_empty() and signs.all(func(n: Node3D) -> bool: return not n.visible), "%s: the signs are off" % seed)
		v.drawn_override = 10.0
		recs[0]["state"] = "two"
		recs[0]["since"] = 10.0
		recs[0]["n"] = [40.0, corner[0], corner[1]]
		b.update({"r": recs}, 10.0, null, 0.016)
		lv.update_lights(0.016, Vector3.ZERO)
		var inside := 0
		for i in lv.main_lights.size():
			var l := lv.main_lights[i]
			var here: bool = rect.has_point(Vector2(l.position.x, l.position.z)) and int(l.position.y / 3.2) == level
			inside += 1 if here else 0
			t.check(absf(l.light_energy - (0.0 if here else energy[i])) < 1e-5, "%s: %s" % [seed, "a lamp of the block is out" if here else "any other burns as it did"])
		t.check(inside > 0, "%s: (%d lamps in the block)" % [seed, inside])
		for m: ShaderMaterial in v.cut._mats:
			t.eq(_boxes_of(m), [Vector4(corner[0], corner[1], corner[0] + 12.0, corner[1] + 12.0)], "%s: every surface has the block, wall line to wall line" % seed)
			t.eq(m.get_shader_parameter("cut_y"), Vector2(level * 3.2, level * 3.2 + 3.2), "%s: on its own storey" % seed)
		var exit: ShaderMaterial = v.cut._exit
		t.check(signs.all(func(n: Node3D) -> bool: return n.visible) and exit.get_shader_parameter("only") == 1.0 and exit.get_shader_parameter("energy") == 1.0, "%s: the running men over its doors, and only those" % seed)
		var doors := _signs_over(lv, rect, level)
		t.check(doors[0] > 0 and doors[0] == doors[1], "%s: one over every doorway of the block onto a corridor (%s)" % [seed, str(doors)])
		t.eq(lv.find_children("*", "Light3D", true, false).size(), lights, "%s: no light more" % seed)
		# The lift's blackout on top: the level has its signs back, and the block stays out.
		lv.set_light_level(0.07)
		lv.set_emergency(0.8)
		b.update({"r": recs}, 10.1, null, 0.016)
		lv.update_lights(0.016, Vector3.ZERO)
		t.check(exit.get_shader_parameter("only") == 0.0 and absf(float(exit.get_shader_parameter("energy")) - 0.8) < 1e-6, "%s: in the blackout every sign, as the level has them" % seed)
		t.eq(_boxes_of(v.cut._mats[0]).size(), 1, "%s: and the block is no lighter for it" % seed)
		lv.set_emergency(0.0)
		lv.set_light_level(1.0)
		# Up again: as it was, once the moments drawn are past it.
		recs[0]["state"] = "up"
		recs[0]["since"] = 20.0
		recs[0]["n"] = [0.0, 0.0, 0.0]
		v.drawn_override = 20.0 + View.GUARD + 0.01
		b.update({"r": recs}, 21.0, null, 0.016)
		lv.update_lights(0.016, Vector3.ZERO)
		t.eq(lv._base_energy, energy, "%s: every lamp has its own strength back" % seed)
		t.check(v.cut._mats.all(func(m: ShaderMaterial) -> bool: return _boxes_of(m).is_empty()), "%s: no surface has a dark block" % seed)
		t.check(signs.all(func(n: Node3D) -> bool: return not n.visible), "%s: the signs are off again" % seed)
		lv.free()

## How many of the block's doorways onto a corridor there are, and how many running men the shader's box would leave.
static func _signs_over(lv: Level, rect: Rect2, level: int) -> Array:
	var ways := 0
	for d: Dictionary in lv.plan.doors:
		if int(d.level) != level:
			continue
		var a := Vector2(float(d.ax) * 2.0 + 1.0, float(d.ay) * 2.0 + 1.0)
		var b := Vector2(float(d.bx) * 2.0 + 1.0, float(d.by) * 2.0 + 1.0)
		if rect.has_point(a) != rect.has_point(b):
			ways += 1
	var tris := 0
	for n in lv.emergency_nodes:
		var arr := (n as MeshInstance3D).mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			if range(3).all(func(k: int) -> bool: return rect.grow(0.3).has_point(Vector2(v[ix[i + k]].x, v[ix[i + k]].z)) and floori(v[ix[i + k]].y / 3.2) == level):
				tris += 1
	return [ways, tris / 2]

## The same sums as the shader's, on the CPU: one side of a wall and the other.
func test_the_box_ends_at_the_wall(t: T) -> void:
	var c := Cut.new(null, 1, 12.0)
	c.show([Vector2(24.0, 40.0)] as Array[Vector2])
	t.check(c.has(Vector3(24.07, 3.3, 45.0)) and not c.has(Vector3(23.93, 3.3, 45.0)), "the room's face of the wall is dark, the corridor's is not")
	t.check(not c.has(Vector3(30.0, 3.19, 45.0)) and c.has(Vector3(30.0, 6.3, 45.0)), "the ceiling of the storey below is not")
	var src := FileAccess.get_file_as_string(Cut.SHADE)
	t.check(src.contains("cut = in_cut(wpos + wnorm * 0.01);") and src.contains("EMISSION *= 1.0 - cut;") and src.contains("FOG.rgb *= 1.0 - cut;"), "the baked-in light and the haze go with it")
	t.check(src.contains("float gone = cut * step(abs(SPECULAR_AMOUNT - ceiling_mark), 0.01);") and src.contains("uniform float ceiling_mark = 0.875;"), "and the ceiling lamps' light through the walls, and no other light's")
	t.eq(Cut.MARK * 2.0, 0.875, "(the mark is the shader's)")
	t.check(src.contains("uniform float near_mark = 0.4;") and FileAccess.get_file_as_string("res://client/main.gd").contains("near_light.light_specular = 0.2\n"), "the near light, known by its own mark, is held down at arm's length in there")

# --- 2. early dark, late light ---------------------------------------------------------------------------------------

func test_early_dark_late_light(t: T) -> void:
	var up := _panel()
	var b := _base([up, _cab()])
	var v: View = b._views[0]
	var c: View = b._views[1]
	t.check(c.lamp_lit, "the lamp burns while its block is lit")
	var down := _panel(&"one", [40.0, 24.0, 40.0], 10.0)
	v.drawn_override = 9.7
	b.update({"r": [down, _cab()]}, 10.02, null, 0.016)
	t.eq([v.cut.dark, c.lamp_lit], [[Vector2(24.0, 40.0)], false], "dark, and the lamp dead, the moment this screen hears of it (the rules' dark comes %.2f s after the pull)" % Rules.LEAD)
	t.check(Rules.LEAD > View.GUARD, "before the rules'")
	var back := _panel(&"up", [0.0, 0.0, 0.0], 40.0)
	v.drawn_override = 40.0 + View.GUARD - 0.02
	b.update({"r": [back, _cab()]}, 40.4, null, 0.016)
	t.eq([v.cut.dark.size(), c.lamp_lit], [1, false], "still dark while the moments drawn are not %.2f s past the rules' end" % View.GUARD)
	v.drawn_override = 40.0 + View.GUARD + 0.01
	b.update({"r": [back, _cab()]}, 40.6, null, 0.016)
	b.update({"r": [back, _cab()]}, 40.6, null, 0.016)
	t.eq([v.cut.dark.size(), c.lamp_lit], [0, true], "then lit at once, and the lamp burns")
	t.check(View.GUARD + 0.35 < Rules.GRACE + 0.001, "(a press while it was still dark there counts: the host's grace is longer)")
	# Another pulled: the first is lit late, the second dark at once.
	b.update({"r": [_panel(&"one", [90.0, 24.0, 40.0], 60.0), _cab()]}, 60.1, null, 0.016)
	v.drawn_override = 61.0
	b.update({"r": [_panel(&"two", [91.0, 52.0, 40.0], 61.0), _cab()]}, 61.1, null, 0.016)
	t.eq(v.cut.dark, [Vector2(52.0, 40.0), Vector2(24.0, 40.0)] as Array[Vector2], "both, for a moment")
	v.drawn_override = 61.2
	b.update({"r": [_panel(&"two", [91.0, 52.0, 40.0], 61.0), _cab()]}, 61.4, null, 0.016)
	t.eq(v.cut.dark, [Vector2(52.0, 40.0)] as Array[Vector2], "then the one")
	# The lift's blink puts the lamp out too.
	b.blink_dark = true
	v.drawn_override = 95.0
	b.update({"r": [back, _cab()]}, 96.0, null, 0.016)
	t.check(not c.lamp_lit, "dead in the lift's blink")
	b.free()

## The last three seconds tick, the hum is gone inside, and nothing else counts down.
func test_the_warning_and_the_hum(t: T) -> void:
	var b := _base([_panel(), _cab()])
	var v: View = b._views[0]
	var down := _panel(&"one", [40.0, 24.0, 40.0], 10.0)
	b.near_at = Vector3(30.0, 1.6, 45.0)
	b.update({"r": [down, _cab()]}, 10.1, null, 0.016)
	b.update({"r": [down, _cab()]}, 36.9, null, 0.016)
	t.eq(v.ticked, 0, "no tick before the last three seconds")
	t.check(b.hush, "no hum for one inside the dark block")
	t.eq(b.cut_near, 1.0, "and the little light round one in the dark")
	b.update({"r": [down, _cab()]}, 37.05, null, 0.016)
	t.eq(v.ticked, 1, "then a tick")
	b.near_at = Vector3(22.0, 1.6, 45.0)
	for k in 200:
		b.update({"r": [down, _cab()]}, 37.05 + k * 0.016, null, 0.016)
	t.eq(v.ticked, View.TICKS, "and so on, %d in all" % View.TICKS)
	t.check(not b.hush, "and one in the corridor hears the hum")
	b.near_at = Vector3(23.7, 1.6, 45.0)
	b.update({"r": [down, _cab()]}, 39.9, null, 0.016)
	t.eq(b.cut_near, 0.0, "whose own light does not come up beside its wall")
	t.check(FileAccess.get_file_as_string("res://client/main.gd").contains("\t\tif dangers_view.cut_near >= 0.0:\n\t\t\tnear = maxf(near_before, DANGER_DARK_NEAR * dangers_view.cut_near)\n"), "(the game's near light goes by it)")
	t.check(FileAccess.get_file_as_string("res://client/main.gd").contains("sfx.set_hum(light, dark or (dangers_view != null and is_instance_valid(dangers_view) and dangers_view.hush))"), "(the game's hum goes by it)")
	b.free()

# --- 3. the aim -------------------------------------------------------------------------------------------------

static func _look_at(rec: Dictionary, x: float, z: float, i: int) -> Dictionary:
	var eye := Vector3(float(rec["x"]) + x, 1.65, float(rec["z"]) + z)
	var d := Rules.thing_at(rec, i) - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}

func test_what_f_says_and_does(t: T) -> void:
	var words := {}
	var panel := _panel()
	var cab := _cab()
	var b := _base([panel, cab])
	for place: Array in [[0.0, 1.0], [0.3, 0.8], [-0.4, 1.1]]:
		for i in 4:
			b.look = _look_at(panel, place[0], place[1], Rules.SWITCH + i)
			b.update({"r": [panel, cab]}, 1.0, null, 0.016)
			t.eq([b.press, b.press_prompt], [Rules.SWITCH + i, "F  PULL"], "from %s, looking at switch %d" % [str(place), i])
			words[b.press_prompt] = true
	b.look = _look_at(cab, 0.0, 1.2, Rules.DOOR)
	b.update({"r": [panel, cab]}, 1.0, null, 0.016)
	t.eq([b.press, b.press_prompt], [Rules.TRY, "F  OPEN"], "at the cabinet while the lamp burns: the same word, and F tries it")
	var down := _panel(&"one", [40.0, 24.0, 40.0], 10.0)
	b.update({"r": [down, cab]}, 11.0, null, 0.016)
	b.update({"r": [down, cab]}, 11.0, null, 0.016)
	t.eq([b.press, b.press_prompt], [Rules.DOOR, "F  OPEN"], "with the lamp dead it opens")
	for i in 4:
		b.look = _look_at(down, 0.0, 1.0, Rules.SWITCH + i)
		b.update({"r": [down, cab]}, 11.0, null, 0.016)
		t.eq([b.press, b.press_prompt], [Rules.SWITCH + i, "F  PUSH" if i == 0 else "F  PULL"], "switch one is down: switch %d" % i)
		words[b.press_prompt] = true
	b.look = _look_at(cab, 0.0, 1.2, Rules.DOOR)
	b.update({"r": [down, cab]}, 11.0, null, 0.016)
	words[b.press_prompt] = true
	var open := _cab(&"open", [0, 0, 24.0, 40.0], 12.0)
	for i: int in [Rules.ENVELOPE, Rules.GIFT]:
		b.look = _look_at(open, 0.0, 1.0, i)
		b.update({"r": [down, open]}, 20.0, null, 0.016)
		t.eq([b.press, b.press_prompt], [i, "F  TAKE"], "what is inside")
		words[b.press_prompt] = true
	for row: Array in [[_cab(&"opening", [0, 0, 24.0, 40.0], 12.0), "while the door swings"], [_cab(&"open", [3, 0, 24.0, 40.0], 12.0), "once it is empty"]]:
		b.update({"r": [down, row[0]]}, 20.0, null, 0.016)
		t.eq([b.press, b.press_prompt], [-1, ""], "nothing %s" % row[1])
	b.look = {}
	b.update({"r": [down, cab]}, 20.0, null, 0.016)
	t.eq(b.press, -1, "nothing with their hands full of something else")
	t.eq(words.keys(), ["F  PULL", "F  PUSH", "F  OPEN", "F  TAKE"], "four words in all")
	b.free()
	var sv := preload("res://client/search_view.gd").new()
	sv.on_events([{"type": "dangerFlare", "playerId": "ann"}], "ann", null, 1000)
	t.eq(sv.result_now(1001), "A FLARE", "what was taken says so as a drawer's find does")

## On for playing alone, out with breakers=0, never in the short deck, and on the home server's start line.
func test_it_is_on_where_it_should_be(t: T) -> void:
	var saved := Session.deck
	for row: Array in [[Places.FULL, "", true], [Places.FULL, "breakers", false], [saved, "", saved == Places.FULL]]:
		Session.deck = row[0]
		HostRules.test_off = [row[1]] as Array[String]
		var room := preload("res://net/local_room.gd").new()
		room.open_local("breakers-alone", "ANA", false)
		room.start_run()
		HostRules.test_off = [] as Array[String]
		t.eq(room.rules.dangers.has(&"breakers"), row[2], "alone%s" % ("" if row[1] == "" else ", started with breakers=0"))
		room.rules.add_breakers()
		t.eq([room.rules.dangers.count(&"breakers"), room.rules.dangers], [1, Dangers.resolve(room.rules.dangers)], "never twice, and in the one order")
		room.leave()
	Session.deck = saved
	var line := ""
	for l: String in FileAccess.get_file_as_string("res://server/run-on-host.sh").split("\n"):
		if l.contains(" going-down-server "):
			line = l
	t.check(line.contains(" breakers=1 "), "the home server starts with breakers=1 (%s)" % line.right(80))

func test_the_requests_cross_the_wire(t: T) -> void:
	var main := FileAccess.get_file_as_string("res://net/protocol.gd")
	t.check(main.contains("out[\"invArg\"] = _i(c, a[26], 0, 15)"), "numbers 0 to 15 are taken")
	var seen := {}
	for i in range(Rules.SWITCH, Rules.GIFT + 1):
		t.check(Rules.THINGS.has(i) and i > 7 and i < 16, "thing %d is not one of the first lock's" % i)
		seen[i] = true
	t.eq(seen.size(), 8, "eight of them")

## Tried while it holds, the lamp flares, bigger and brighter, and never goes out: out means free.
func test_the_lamp_flares(t: T) -> void:
	var cab := _cab()
	var b := _base([_panel(), cab])
	var c: View = b._views[1]
	var col := func() -> Color: return (c.lamp.material_override as StandardMaterial3D).albedo_color
	b.update({"r": [_panel(), cab]}, 5.0, null, 0.016)
	t.check(c.lamp_lit and c.glow.visible and col.call() == View.LAMP_ON and c.lamp.scale.x == 1.0, "it burns, with its glow")
	c.event({"type": "dangerCue", "cue": "held", "id": 1}, 5.0)
	for at: float in [5.0, 5.1, 5.0 + View.FLARE_S - 0.02]:
		b.update({"r": [_panel(), cab]}, at, null, 0.016)
		t.check(c.glow.visible and (col.call() as Color).get_luminance() > View.LAMP_ON.get_luminance() and c.lamp.scale.x > 1.2 and c.glow.scale.x > 1.5, "tried: a flare at %.2f s" % (at - 5.0))
	b.update({"r": [_panel(), cab]}, 5.0 + View.FLARE_S + 0.01, null, 0.016)
	t.check(c.glow.visible and col.call() == View.LAMP_ON and c.lamp.scale.x == 1.0 and c.glow.scale.x == 1.0, "then as it was")
	c.event({"type": "dangerCue", "cue": "held", "id": 1}, 6.0)
	var down := _panel(&"one", [40.0, 24.0, 40.0], 6.0)
	b.update({"r": [down, cab]}, 6.05, null, 0.016)
	b.update({"r": [down, cab]}, 6.05, null, 0.016)
	t.check(not c.lamp_lit and not c.glow.visible and col.call() == View.LAMP_OFF and c.lamp.scale.x == 1.0, "its lights cut in the middle of one: dead, no glow")
	t.check(2.0 * View.LAMP_R * 720.0 / (2.0 * 8.0 * tan(deg_to_rad(preload("res://client/main.gd").VFOV * 0.5))) >= 4.0, "four rows of a 720-row screen high, 8 m off")
	b.free()

## The resident's figure outlives a floor: on the next one its shader is the plain one again, until a panel there takes it.
func test_the_temp_leaves_the_dark_behind(t: T) -> void:
	var temp := preload("res://client/temp_view.gd").new()
	(Engine.get_main_loop() as SceneTree).root.add_child(temp)
	var mats: Array = temp._body_mats + [temp._paper_mat]
	t.check(mats.size() > 1, "its materials: %d" % mats.size())
	for m: ShaderMaterial in mats:
		m.shader = Cut.variant(Cut.SHADE)
	var lv := Level.new()
	temp.set_floor(null, lv)
	t.check(mats.all(func(m: ShaderMaterial) -> bool: return m.shader.resource_path == Cut.SHADE) and lv.panels.size() == mats.size(), "a new floor: all plain")
	lv.free()
	temp.free()

# --- 4. drawn as the host says ------------------------------------------------------------------------------------

func test_switches_and_door(t: T) -> void:
	var b := _base([_panel(), _cab()])
	var v: View = b._views[0]
	var c: View = b._views[1]
	t.eq(v.levers.map(func(l: Node3D) -> float: return l.rotation.x), [0.0, 0.0, 0.0, 0.0], "four switches straight up")
	for i in 4:
		t.check((v.levers[i].global_position - Vector3(10.0 + Rules.PIVOTS[i], 0.85 + 0.42, 20.15)).length() < 1e-4, "switch %d on its pivot" % i)
	var down := _panel(&"three", [40.0, 24.0, 40.0], 10.0)
	for _k in 20:
		b.update({"r": [down, _cab()]}, 10.5, null, 0.016)
	t.eq(v.levers.map(func(l: Node3D) -> bool: return absf(l.rotation.x - View.DOWN_TIP) < 1e-4), [false, false, true, false], "one down")
	var tip := v.levers[2].global_basis * Vector3(0, 0.34, 0)
	t.check(tip.z > 0.2 and tip.y < -0.2, "over toward the room and down (%s)" % tip)
	t.check(c.door.rotation.y == 0.0 and not c.envelope.visible, "the door shut, and nothing drawn behind it")
	for k in 40:
		b.update({"r": [down, _cab(&"opening", [0, 0, 24.0, 40.0], 11.0)]}, 11.0 + k * 0.025, null, 0.025)
	var edge := c.door.global_basis * Vector3(Rules.CAB_WIDE, 0, 0)
	t.check(edge.z > 0.7 and edge.x < -0.1, "open, it stands out into the room and past its hinge (%s)" % edge)
	t.check(c.envelope.visible and c.gift.visible, "with both finds on the shelf")
	b.free()

func test_a_late_screen_draws_it_as_it_stands(t: T) -> void:
	for recs: Array in [[_panel(&"two", [70.0, 24.0, 40.0], 41.0), _cab()], [_panel(&"two", [70.0, 24.0, 40.0], 41.0), _cab(&"opening", [0, 0, 24.0, 40.0], 49.5)], [_panel(&"up", [0.0, 0.0, 0.0], 30.0), _cab(&"open", [1, 0, 24.0, 40.0], 20.0)]]:
		var early := _base([_panel(), _cab()])
		for _k in 100:
			early.update({"r": recs}, 50.0, null, 0.016)
		var late := DangersView.new()
		_tree().root.add_child(late)
		late.setup({})
		for _k in 2:
			late.update({"r": recs}, 50.0, null, 0.016)
		var a: View = early._views[0]
		var x: View = late._views[0]
		var ac: View = early._views[1]
		var xc: View = late._views[1]
		var tag := "%s, %s" % [recs[0]["state"], recs[1]["state"]]
		t.eq(x.levers.map(func(l: Node3D) -> float: return snappedf(l.rotation.x, 1e-3)), a.levers.map(func(l: Node3D) -> float: return snappedf(l.rotation.x, 1e-3)), "%s: the switches" % tag)
		t.eq([x.cut.dark, xc.lamp_lit, xc.door.rotation, xc.envelope.visible, xc.gift.visible], [a.cut.dark, ac.lamp_lit, ac.door.rotation, ac.envelope.visible, ac.gift.visible], "%s: the dark, the lamp, the door and what is left" % tag)
		var noises := 0
		for k in x.get_children() + xc.get_children():
			noises += 1 if k is AudioStreamPlayer3D else 0
		t.eq(noises, 0, "%s: and hears nothing that is over" % tag)
		early.free()
		late.free()

func test_the_stand_ins(t: T) -> void:
	var v := View.new()
	_tree().root.add_child(v)
	for what: String in ["panel", "lever", "cabinet", "door", "envelope", "carton", "flare"]:
		var made := v._stand_in(what)
		v.add_child(made)
		t.check(made.find_children("*", "MeshInstance3D", true, false).size() >= 1, "a plain %s when its file is missing" % what)
	v.free()

## Nothing the Annex hung is left where the two stand, and everything else is.
func test_nothing_hangs_behind_them(t: T) -> void:
	var moved := 0
	for i in (5 if t.quick else 15):
		var seed := "pz2-%d" % i
		var s := Prop._floor_of(seed, ["breakers"])
		if Prop._records(s).is_empty():
			continue
		var lv := Level.new()
		lv.build(PlanDump.dump(s.plan, Run.car_geometry(s.plan)), s.plan.seed, s.plan)
		_tree().root.add_child(lv)
		var hung: Array[AABB] = []
		for r: Dictionary in Dangers.block(s)["r"]:
			hung.append_array(View.hung(lv, r))
		var before := _count(lv, hung)
		var b := DangersView.new()
		lv.add_child(b)
		b.setup({"plan": s.plan, "level": lv, "place": "annex"})
		b.update(Dangers.block(s), s.t, null, 0.0)
		var after := _count(lv, hung)
		t.eq(after[0], 0, "%s: none of the %d pieces that hung there is drawn" % [seed, hung.size()])
		t.eq(before[1] - after[1], before[0], "%s: and nothing else is gone" % seed)
		if not hung.is_empty():
			moved += 1
			t.check(before[0] > 0, "%s: (%d triangles were)" % [seed, before[0]])
		lv.free()
	t.check(moved > 0, "some had something hanging there (%d)" % moved)

## Triangles of the pictures and small things inside any of the boxes, and in all.
static func _count(lv: Level, boxes: Array[AABB]) -> Array:
	var inside := 0
	var all := 0
	for c in lv.get_children():
		var name := String(c.name)
		if not (c is MeshInstance3D and (name.ends_with("_adecal") or name.ends_with("_aprops"))):
			continue
		var a := (c as MeshInstance3D).mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		all += ix.size() / 3
		for i in range(0, ix.size(), 3):
			for b in boxes:
				var g := b.grow(0.004)
				if g.has_point(v[ix[i]]) and g.has_point(v[ix[i + 1]]) and g.has_point(v[ix[i + 2]]):
					inside += 1
					break
	return [inside, all]

# --- 5. over the network ----------------------------------------------------------------------------------------------

class Seat extends RoomClient:
	func _init(c: Client, id: String) -> void:
		client = c
		my_id = id
		status = "running"
		run_on = true
	func poll(now: float) -> void:
		_now = now
		client.receive(now)
	func frame(now: float, local: Client.LocalFrame) -> Client.Frame:
		return client.frame(now, local)

class Screen:
	var id := ""
	var link: PlayLink
	var view: DangersView
	var yaw := 0.0
	var op := ""
	var arg: Variant = null
	## When this screen first drew a block dark, and lit again (the rig's clock).
	var dark_at := -1.0
	var lit_at := -1.0
	func client() -> Client:
		return link.client()
	func block() -> Variant:
		return (client().latest as Dictionary).get("dangers") if client().latest is Dictionary else null
	func rec(i: int) -> Dictionary:
		return ((block() as Dictionary).get("r", []) as Array)[i]
	func panel() -> View:
		return view._views[0]
	func cab() -> View:
		return view._views[1]

class Rig:
	const DT := 1.0 / 60.0
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var screens := {}
	var now := 0.0

	func _init(seed: String, delay: float) -> void:
		rules = Prop._rules(["breakers"], false)
		net = Transport.MemoryNetwork.new(seed, Transport.LinkConfig.make(delay))
		var roster: Array[String] = ["ann", "bob"]
		host = Host.new(net.connect_peer("host"), seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), [])
		for p in host.state.players:
			host.place_player(p.id, p.body)
		for id in roster:
			join(id)

	func join(id: String) -> Screen:
		var c := Client.new(net.connect_peer(id), "host", id, now, Session.INTERP_DELAY, Session.INPUT_INTERVAL)
		c.floor_deck = rules.deck
		var s := Screen.new()
		s.id = id
		s.link = PlayLink.new(Seat.new(c, id), false)
		s.view = DangersView.new()
		Me._tree().root.add_child(s.view)
		s.view.setup({})
		screens[id] = s
		return s

	func frame() -> void:
		now += DT
		net.now = now
		host.update(now)
		for s: Screen in screens.values():
			s.link.step(now, {"dt": DT, "f": 0.0, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0, "invOp": s.op, "invArg": s.arg})
			s.op = ""
			s.arg = null
			s.view.me = s.id
			s.view.update(s.block(), s.client().clock.host_time(now), null, DT)
			if s.view._views.has(0):
				s.panel().drawn_override = minf(s.client().clock.host_time(now), float(s.client()._rt)) if s.client()._rt is float else -1.0
				var dark := not s.panel().cut.dark.is_empty()
				if dark and s.dark_at < 0.0:
					s.dark_at = now
				elif not dark and s.dark_at >= 0.0 and s.lit_at < 0.0:
					s.lit_at = now

	func settle(secs: float) -> void:
		for _i in ceili(secs / DT):
			frame()

	func press(id: String, thing: int) -> void:
		screens[id].op = "lock"
		screens[id].arg = thing
		frame()

	func recs() -> Array[Dictionary]:
		return Prop._records(host.state)

	func close() -> void:
		for s: Screen in screens.values():
			s.view.free()

func test_over_the_network(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	for delay: float in [0.0, 0.2]:
		var tag := "%d ms each way" % roundi(delay * 1000.0)
		var rig := Rig.new("pz2-0", delay)
		rig.settle(1.5)
		var ann: Screen = rig.screens["ann"]
		var bob: Screen = rig.screens["bob"]
		for row: Array in [["ann", rig.recs()[0]], ["bob", rig.recs()[1]]]:
			var at := LockProp._before(row[1], 1.1)
			rig.host.place_player(row[0], at[0])
			rig.screens[row[0]].yaw = at[1]
		rig.settle(1.0 + 2.0 * delay)
		t.check(ann.cab().lamp_lit and bob.cab().lamp_lit, "%s: the lamp burns on both screens" % tag)
		var right := (rig.recs()[0]["k"]["blocks"] as Array).find([rig.recs()[1]["n"][2], rig.recs()[1]["n"][3]])
		rig.press("ann", Rules.SWITCH + right)
		var pulled := rig.now
		rig.settle(0.5 + 2.0 * delay)
		t.eq(StringName(rig.recs()[0]["state"]), Rules.DOWN[right], "%s: ann's pull" % tag)
		t.check(ann.dark_at > 0.0 and absf(ann.dark_at - bob.dark_at) < 0.06, "%s: the block goes dark on both screens together (%.2f s after the press)" % [tag, ann.dark_at - pulled])
		t.check(not bob.cab().lamp_lit, "%s: and bob's lamp is dead" % tag)
		rig.press("bob", Rules.DOOR)
		rig.settle(0.3 + 2.0 * delay)
		t.eq(StringName(rig.recs()[1]["state"]), &"opening", "%s: bob opens it" % tag)
		rig.settle(1.2 + 2.0 * delay)
		rig.press("bob", Rules.ENVELOPE)
		rig.settle(0.3 + 2.0 * delay)
		t.eq(int(rig.recs()[1]["n"][0]), 1, "%s: and has the envelope" % tag)
		t.check(not ann.cab().envelope.visible and not bob.cab().envelope.visible and ann.cab().gift.visible, "%s: gone on both screens" % tag)
		var cy := rig.join("cy")
		rig.settle(1.5 + 2.0 * delay)
		t.check(cy.panel().cut.dark == ann.panel().cut.dark and cy.panel().cut.dark.size() == 1 and str(cy.rec(1)["state"]) == "open", "%s: one who joins now finds the block dark, the switch down and the door open" % tag)
		rig.press("ann", Rules.SWITCH + right)
		rig.settle(1.2 + 2.0 * delay)
		t.check(ann.lit_at > 0.0 and absf(ann.lit_at - bob.lit_at) < 0.06, "%s: the lights come back on both together" % tag)
		t.eq(StringName(rig.recs()[0]["state"]), &"up", "%s: pushed up by hand" % tag)
		# The one who pulled it leaves: the dark runs out all the same.
		rig.press("ann", Rules.SWITCH)
		rig.settle(0.5 + 2.0 * delay)
		rig.net.disconnect_peer("ann")
		(rig.screens["ann"] as Screen).view.free()
		rig.screens.erase("ann")
		rig.settle(Rules.DARK + 0.5)
		t.eq([StringName(rig.recs()[0]["state"]), bob.panel().cut.dark.size()], [&"up", 0], "%s: a player who leaves takes nothing with them" % tag)
		rig.close()
	Session.deck = original
