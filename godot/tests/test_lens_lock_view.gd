# PZ1, the two-view lock on screen (client/dangers/lens_lock_view.gd, lens_paint.gdshader; its part of client/main.gd,
# client/dangers/dangers_view.gd and client/clinic_dress.gd) and over the network.
#   1. The paint: nothing but a carried lamp or a flare brings a picture out, and until then no pixel depends on which
#      picture it is; in a lamp's beam all of it shows; not through a wall.
#   2. The six pictures cannot be taken for one another, on the sheet and in the stand-ins.
#   3. The aim: what F says and does at each drum, the handle and the finds; two words, one at a time.
#   4. The drums, the handle and the door are drawn as the host says, and the same by a screen that comes late.
#   5. Nothing the Clinic hangs on its walls is left on the lock's.
#   6. With a real host and two screens, with no delay and with 200 ms each way.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/test_lens_lock_view.gd")
const Prop = preload("res://tests/prop_lens_lock.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Client = preload("res://net/client.gd")
const RoomClient = preload("res://net/room_client.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const PlayLink = preload("res://client/play_link.gd")
const Dangers = preload("res://sim/dangers.gd")
const Lock = preload("res://sim/dangers/lens_lock.gd")
const View = preload("res://client/dangers/lens_lock_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const LampView = preload("res://client/lamp_view.gd")
const FlareView = preload("res://client/flare_view.gd")
const Level = preload("res://client/level.gd")
const WallDress = preload("res://client/clinic_dress.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Clinic = preload("res://sim/clinic.gd")

const SHADER := "res://client/dangers/lens_paint.gdshader"

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _cab(state := &"shut", n: Array = [0, 1, 2, 0], since := 0.0) -> Dictionary:
	return {"id": 0, "kind": "lens_lock", "x": 10.0, "y": 0.0, "z": 20.0, "level": 0, "yaw": 0.0, "state": String(state), "since": since, "n": n}

static func _paint(n: Array = [3, 4, 1]) -> Dictionary:
	return {"id": 1, "kind": "lens_lock", "x": 30.0, "y": 0.0, "z": 20.0, "level": 0, "yaw": 0.0, "state": "paint", "since": 0.0, "n": n}

static func _base(recs: Array, ctx := {}) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup(ctx)
	v.update({"r": recs}, 0.0, null, 0.0)
	return v

static func _view_of(b: DangersView, id: int) -> View:
	return b._views[id]

## A carried lamp's light, as the game makes it, `dist` metres before the painting's middle picture, turned `off` degrees.
static func _lamp(b: Node, rec: Dictionary, dist: float, off := 0.0) -> SpotLight3D:
	var l := LampView.make_beam()
	b.add_child(l)
	l.position = Vector3(float(rec["x"]), float(rec["y"]) + Lock.PAINT_Y, float(rec["z"]) + dist)
	l.rotation = Vector3(0.0, deg_to_rad(off), 0.0)
	return l

# --- 1. the paint ---------------------------------------------------------------------------------------------

func test_only_a_lamp_or_a_flare_brings_it_out(t: T) -> void:
	var rec := _paint()
	var b := _base([rec])
	var v := _view_of(b, 1)
	t.eq(v.quads.size(), 3, "three pictures")
	var look := func(what: String) -> PackedFloat32Array:
		b.update({"r": [rec]}, 1.0, null, 0.016)
		var m := v.quads[1].material_override as ShaderMaterial
		var strengths := [(m.get_shader_parameter("lamp_a_way") as Vector4).w, (m.get_shader_parameter("lamp_b_way") as Vector4).w, (m.get_shader_parameter("flare") as Vector4).w]
		t.note("%s: shown %.2f %.2f %.2f, handed to the shader %s" % [what, v.glows[0], v.glows[1], v.glows[2], str(strengths)])
		if v.glows[1] == 0.0:
			t.eq(strengths[2], 0.0, "%s: no flare handed over" % what)
		return v.glows
	# The room's own ceiling lamp, the player's near light at half a metre and the lift's: none is a carried lamp.
	for spot: bool in [true, false]:
		var room: Light3D = SpotLight3D.new() if spot else OmniLight3D.new()
		room.light_energy = 8.0
		b.add_child(room)
		room.position = Vector3(30.0, 1.55, 20.5)
	b.near_at = Vector3(30.0, 1.55, 20.5)
	b.near_reach = 4.5
	t.eq(look.call("the room's lamps and the near light at half a metre"), PackedFloat32Array([0.0, 0.0, 0.0]), "no lamp and no flare: nothing of any picture")
	var m1 := v.quads[1].material_override as ShaderMaterial
	t.eq((m1.get_shader_parameter("lamp_a_way") as Vector4).w, 0.0, "and the shader is told of no lamp")
	var lamp := _lamp(b, rec, 3.0)
	b.lamps = {"ann": lamp}
	var lit: PackedFloat32Array = look.call("a lamp at 3 m")
	t.check(lit[0] > 0.9 and lit[1] > 0.95 and lit[2] > 0.9, "a lamp from three metres shows all three at once")
	lamp.position.z = float(rec["z"]) + 0.8
	t.check((look.call("a lamp at 0.8 m") as PackedFloat32Array)[1] > 0.95, "and one from arm's length the one it is on")
	lamp.position.z = float(rec["z"]) + 7.0
	t.check((look.call("a lamp at 7 m") as PackedFloat32Array)[1] > 0.85, "it reads from across a room")
	lamp.position.z = float(rec["z"]) + 13.0
	t.eq((look.call("a lamp at 13 m") as PackedFloat32Array)[1], 0.0, "not from past the lamp's reach")
	lamp.position.z = float(rec["z"]) + 3.0
	lamp.rotation.y = deg_to_rad(50.0)
	t.eq(look.call("a lamp pointed past it"), PackedFloat32Array([0.0, 0.0, 0.0]), "nor from a lamp pointed elsewhere")
	lamp.rotation.y = 0.0
	lamp.visible = false
	t.eq((look.call("a lamp switched off") as PackedFloat32Array)[1], 0.0, "nor from one that is off")
	b.lamps = {}
	var flare := FlareView._make_light()
	b.add_child(flare)
	flare.light_energy = 5.0
	flare.position = Vector3(31.0, 0.6, 23.0)
	b.flares = {7: flare}
	var burst: PackedFloat32Array = look.call("a flare at 3 m")
	t.check(burst[0] > 0.9 and burst[1] > 0.9 and burst[2] > 0.9, "a flare shows them all")
	flare.light_energy = 0.0
	t.eq((look.call("a flare burnt out") as PackedFloat32Array)[1], 0.0, "until it is out")
	b.free()

func test_unlit_it_is_the_same_smudge_whatever_the_picture(t: T) -> void:
	var src := FileAccess.get_file_as_string(SHADER)
	# The one place the picture is read, and what it may touch: with g at 0 neither line has any of it left.
	t.eq(src.count("texture(pic"), 1, "the picture is read once")
	t.check(src.contains("float ink = mix(smudge * dull, drawn, g);"), "its ink is mixed in by the lamps' light alone")
	t.check(src.contains("EMISSION = paint_colour.rgb * drawn * g * 0.22;"), "and so is its own shine")
	var code := ""
	for line: String in src.split("\n"):
		code += line.get_slice("//", 0)
	t.eq([code.count("drawn"), code.count("drawn * g")], [4, 2], "nothing else reads it, but times the lamps' light")
	t.check(not src.contains("void light("), "and no light of the scene is asked")
	var smudge := src.substr(src.find("float smudge"), src.find("float drawn") - src.find("float smudge"))
	t.check(not smudge.contains("pic") and smudge.contains("s"), "the smudge is made from where it is, not from the picture")
	# How strong the smudge is against its patch, in linear light under the same lamps: a stain, not a shape.
	var dull := float(src.get_slice("uniform float dull = ", 1).get_slice(";", 0))
	var patch := Color(0.15, 0.17, 0.15).srgb_to_linear().get_luminance()
	var paint := Color(0.70, 0.74, 0.58).srgb_to_linear().get_luminance()
	var unlit := (paint - patch) * dull
	t.check(unlit < 0.08, "the smudge is %.3f over its patch" % unlit)
	t.check((paint - patch) / unlit > 8.0, "a lamp makes the paint %.0f times that" % ((paint - patch) / unlit))
	t.check(src.contains("vec4(0.15, 0.17, 0.15, 0.62)") and src.contains("vec4(0.70, 0.74, 0.58, 1.0)"), "(the colours these figures are for)")

func test_not_through_a_wall(t: T) -> void:
	var s := Prop._floor_of("pz1-3", ["lens_lock"])
	var rec: Dictionary = Dangers.block(s)["r"][1]
	var b := _base([rec], {"plan": s.plan})
	var v := _view_of(b, int(rec["id"]))
	var n := Vector3(sin(float(rec["yaw"])), 0, cos(float(rec["yaw"])))
	var mid := Vector3(float(rec["x"]), float(rec["y"]) + 1.55, float(rec["z"]))
	var lamp := LampView.make_beam()
	b.add_child(lamp)
	b.lamps = {"ann": lamp}
	lamp.look_at_from_position(mid + n * 1.6, mid)
	b.update({"r": [rec]}, 1.0, null, 0.016)
	t.check(v.glows[1] > 0.95, "a lamp in the room shows it (%.2f)" % v.glows[1])
	# The same lamp from behind the wall, aimed at the same picture.
	lamp.look_at_from_position(mid - n * 1.2, mid)
	b.update({"r": [rec]}, 1.0, null, 0.016)
	t.eq(v.glows, PackedFloat32Array([0.0, 0.0, 0.0]), "one behind the wall does not")
	b.free()

## The shader and the tests' sum are the same sum.
func test_the_sum_is_the_shaders(t: T) -> void:
	var src := FileAccess.get_file_as_string(SHADER)
	t.check(src.contains("return way.w * smoothstep(cone.x, cone.y, dot(d / l, way.xyz)) * (1.0 - smoothstep(at.w * 0.6, at.w, l));"), "a lamp: its cone and its reach")
	t.check(src.contains("g += flare.w * (1.0 - smoothstep(flare_reach * 0.5, flare_reach, length(wpos - flare.xyz)));"), "a flare: its reach")
	t.eq(View.glow_at(Vector3(0, 0, -3), [[Vector3.ZERO, Vector3.FORWARD, 12.0, 1.0]], []), 1.0, "straight down a beam")
	t.eq(View.glow_at(Vector3(0, 0, -3), [[Vector3.ZERO, Vector3.RIGHT, 12.0, 1.0]], []), 0.0, "square to it")
	t.eq(View.glow_at(Vector3(0, 0, -3), [], []), 0.0, "and with neither, nothing")

# --- 2. the pictures -------------------------------------------------------------------------------------------

static func _grid(img: Image) -> PackedFloat32Array:
	var im := img.duplicate() as Image
	im.clear_mipmaps()
	im.resize(32, 32, Image.INTERPOLATE_BILINEAR)
	var out := PackedFloat32Array()
	for y in 32:
		for x in 32:
			out.append(im.get_pixel(x, y).a)
	return out

static func _apart(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var both := 0.0
	var either := 0.0
	for i in a.size():
		both += minf(a[i], b[i])
		either += maxf(a[i], b[i])
	return 1.0 - both / maxf(either, 0.001)

func test_six_different_pictures(t: T) -> void:
	t.eq(Lock.PICTURES, [&"cross", &"eye", &"drop", &"tooth", &"heart", &"bone"] as Array[StringName], "in the sheet's order")
	var sheet: Array = []
	var drawn: Array = []
	for i in 6:
		sheet.append(_grid(View.picture(i).get_image()))
		drawn.append(_grid(View.drawn_picture(i)))
	for i in 6:
		for j in 6:
			if i < j:
				t.check(_apart(sheet[i], sheet[j]) > 0.3, "%s and %s share little (%.2f apart)" % [Lock.PICTURES[i], Lock.PICTURES[j], _apart(sheet[i], sheet[j])])
			if i != j:
				t.check(_apart(sheet[i], drawn[i]) < _apart(sheet[i], drawn[j]), "the stand-in %s is nearer the sheet's %s than the stand-in %s is" % [Lock.PICTURES[i], Lock.PICTURES[i], Lock.PICTURES[j]])
		t.check(_apart(sheet[i], drawn[i]) < 0.4, "the stand-in %s is much the sheet's (%.2f apart)" % [Lock.PICTURES[i], _apart(sheet[i], drawn[i])])

func test_the_painting_shows_the_code_left_to_right(t: T) -> void:
	var b := _base([_paint([3, 4, 1])])
	var v := _view_of(b, 1)
	var last := -INF
	for i in 3:
		t.eq((v.quads[i].material_override as ShaderMaterial).get_shader_parameter("pic"), View.picture([3, 4, 1][i]), "picture %d" % i)
		# A player facing the wall looks along -z (yaw 0): their right is +x.
		t.check(v.quads[i].global_position.x > last, "left to right as it is read")
		last = v.quads[i].global_position.x
		t.check(v.quads[i].global_basis.z.dot(Vector3(0, 0, 1)) > 0.99 and v.quads[i].global_position.z > 20.0, "facing into the room, off the wall")
	b.free()

# --- 3. the aim -----------------------------------------------------------------------------------------------

## Looking from `x` to the side and `z` out, eyes at a standing player's height, at thing `i`.
static func _look_at(rec: Dictionary, x: float, z: float, i: int, up := 0.0) -> Dictionary:
	var eye := Vector3(float(rec["x"]) + x, 1.65, float(rec["z"]) + z)
	var d := Lock.thing_at(rec, i) - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()) + up, "level": 0}

func test_what_f_says_and_does(t: T) -> void:
	var words := {}
	var shut := _cab()
	var b := _base([shut])
	for place: Array in [[0.0, 0.95], [0.3, 0.8], [-0.4, 1.0], [0.0, 1.3]]:
		for i in 4:
			for up: float in [0.0, 0.5]:
				b.look = _look_at(shut, place[0], place[1], i, up)
				b.update({"r": [shut]}, 1.0, null, 0.016)
				t.eq([b.press, b.press_prompt], [i, "F  PULL" if i == 3 else "F  TURN"], "from %s, looking at %s%s" % [str(place), "the handle" if i == 3 else "drum %d" % i, ", a little over it" if up > 0.0 else ""])
				words[b.press_prompt] = true
	var open := _cab(&"open", [3, 4, 1, 0])
	for i: int in [Lock.ENVELOPE, Lock.CARTON]:
		b.look = _look_at(open, 0.0, 0.9, i)
		b.update({"r": [open]}, 9.0, null, 0.016)
		t.eq([b.press, b.press_prompt], [i, "F  TAKE"], "with the door open: the %s" % ["envelope", "carton"][i - 4])
		words[b.press_prompt] = true
	for row: Array in [[_cab(&"stuck"), 3], [_cab(&"opening"), 0], [_cab(&"open", [3, 4, 1, 3]), 4]]:
		b.look = _look_at(row[0], 0.0, 0.95, row[1])
		b.update({"r": [row[0]]}, 9.0, null, 0.016)
		if row[0]["state"] == "stuck":
			t.eq([b.press, b.press_prompt], [-1, ""], "a stuck handle offers nothing, and not the drum beside it")
			b.look = _look_at(row[0], 0.0, 0.95, 2)
			b.update({"r": [row[0]]}, 9.0, null, 0.016)
			t.eq([b.press, b.press_prompt], [2, "F  TURN"], "while that drum still turns when it is looked at")
		else:
			t.eq([b.press, b.press_prompt], [-1, ""], "nothing to work while it is %s" % row[0]["state"])
	for row: Array in [["from two and a half metres", _look_at(shut, 0.0, 2.6, 1)], ["looking away", {"at": Vector3(10, 1.65, 21), "yaw": PI, "pitch": 0.0, "level": 0}],
			["from the storey over it", {"at": Vector3(10, 1.65, 21), "yaw": 0.0, "pitch": -0.4, "level": 1}], ["with their hands full of something else (aboard, down, in a hide, searching)", {}]]:
		b.look = row[1]
		b.update({"r": [shut]}, 1.0, null, 0.016)
		t.eq([b.press, b.press_prompt], [-1, ""], "nothing %s" % row[0])
	for w: String in words:
		t.check(w.split(" ", false).size() == 2, "\"%s\" is two words" % w)
	t.eq(words.size(), 3, "three prompts in all, one at a time: %s" % str(words.keys()))
	b.free()

func test_the_drum_a_press_would_turn_is_brighter(t: T) -> void:
	var rec := _cab()
	var b := _base([rec])
	var v := _view_of(b, 0)
	var lum := func(i: int) -> float: return (View._materials_of(v.drums[i])[0].get_shader_parameter("albedo") as Color).get_luminance()
	b.look = _look_at(rec, 0.0, 0.95, 1)
	b.update({"r": [rec]}, 1.0, null, 0.016)
	t.check(lum.call(1) > lum.call(0) * 1.2 and absf(lum.call(0) - lum.call(2)) < 1e-6, "the middle one, looked at")
	b.look = {}
	b.update({"r": [rec]}, 1.0, null, 0.016)
	t.check(absf(lum.call(1) - lum.call(0)) < 1e-6, "none, looked away from")
	var of := func(n: Node3D) -> float: return (View._materials_of(n)[0].get_shader_parameter("albedo") as Color).get_luminance()
	var plain: Array[float] = [of.call(v.handle), of.call(v.envelope), of.call(v.carton)]
	b.look = _look_at(rec, 0.0, 0.95, Lock.HANDLE)
	b.update({"r": [rec]}, 1.0, null, 0.016)
	t.check(of.call(v.handle) > plain[0] * 1.2, "the handle too")
	var open := _cab(&"open", [3, 4, 1, 0])
	for i: int in [Lock.ENVELOPE, Lock.CARTON]:
		b.look = _look_at(open, 0.0, 0.9, i)
		b.update({"r": [open]}, 9.0, null, 0.016)
		t.eq([of.call(v.envelope) > plain[1] * 1.2, of.call(v.carton) > plain[2] * 1.2], [i == Lock.ENVELOPE, i == Lock.CARTON], "and what would be taken")
	b.free()

func test_what_was_taken_says_so(t: T) -> void:
	var sv := preload("res://client/search_view.gd").new()
	sv.on_events([{"type": "dangerFound", "playerId": "bob", "credits": 46}], "ann", null, 1000)
	t.eq(sv.result_now(1001), "", "nothing for one who did not take it")
	sv.on_events([{"type": "dangerFound", "playerId": "ann", "credits": 46}], "ann", null, 1000)
	t.eq(sv.result_now(1001), "CREDITS +46", "the envelope, as a drawer says it")
	sv.on_events([{"type": "dangerCarton", "playerId": "ann"}], "ann", null, 5000)
	t.eq(sv.result_now(5001), "A CARTON OF JUICE", "and the carton")

## The wordless sign: a lamp over the middle picture, the same on every floor, inside the wall kept bare for it.
func test_the_sign_over_the_pictures(t: T) -> void:
	for n: Array in [[3, 4, 1], [0, 2, 5]]:
		var rec := {"id": 1, "kind": "lens_lock", "state": "paint", "level": 0, "x": 10.0, "y": 0.0, "z": 20.0, "yaw": 0.0, "since": 0.0, "n": n}
		var b := _base([rec])
		var q := _view_of(b, 1).find_child("Sign", true, false) as MeshInstance3D
		t.check(q != null and q.position.y - Lock.SIGN_SIZE * 0.5 > Lock.PAINT_Y + Lock.PAINT_SIZE * 0.5 and absf(q.position.x) < 1e-6, "it is over the middle one")
		var m := q.material_override as ShaderMaterial
		t.eq((m.get_shader_parameter("pic") as Texture2D).resource_path, View.DIR + "sign.png", "and never one of the six")
		var zone: Dictionary = WallDress.lock_zones({"r": [rec]})[0]
		t.check((zone.box as AABB).has_point(q.to_global(Vector3(0, Lock.SIGN_SIZE * 0.5, 0))), "on wall that is kept bare")
		b.free()

func test_the_game_uses_it(t: T) -> void:
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	var order := [main.find("prompt = down_view.prompt"), main.find("prompt = dangers_view.press_prompt"), main.find("prompt = \"F  PICK UP\""), main.find("prompt = search_view.prompt")]
	t.check(order[0] > 0 and order[0] < order[1] and order[1] < order[2] and order[2] < order[3], "a crewmate to help comes first; then what you look at, before what only lies near")
	t.check(main.contains("or (dangers_view != null and dangers_view.press >= 0) \\"), "while a drum is looked at, F is never a search")
	t.check(main.find("if k.physical_keycode == KEY_F and press_lock():") < main.find("if k.physical_keycode == KEY_F and search_view.read_id"), "nor a note to read again")
	t.check(main.contains("dangers_view.lamps = lamp_view.beams") and main.contains("dangers_view.flares = flare_view.lights"), "the paint is given the lamps and flares that are drawn")
	t.check(main.contains("pending_inv_op = \"lock\""), "a press is a counted request, so a quick tap is never lost")

# --- 4. drawn as the host says ------------------------------------------------------------------------------------

func test_drums_handle_and_door(t: T) -> void:
	var rec := _cab(&"shut", [0, 5, 2, 0])
	var b := _base([rec])
	var v := _view_of(b, 0)
	for p: Array in [["Cabinet", Vector3(0, 0.98, 0)], ["Drum0", Vector3(-0.27, 1.177, 0.27)], ["Drum2", Vector3(0.27, 1.177, 0.27)], ["Handle", Vector3(0.40, 1.22, 0.36)], ["Slat0", Vector3(0, 1.4254, 0.314)], ["Slat8", Vector3(0, 1.7598, 0.314)]]:
		var node := v.find_child(p[0], true, false) as Node3D
		t.check(node != null and (node.global_position - Vector3(10, 0, 20)).distance_to(p[1]) < 1e-3, "the %s stands at %s" % [p[0], p[1]])
	# Face k of a drum is made pointing up and over: which face looks at a standing player's eye?
	var eye := Vector3(0, 0.5, 0.866)
	var front := func(d: Node3D) -> int:
		for k in 6:
			if (d.global_basis * (Basis(Vector3.RIGHT, -View.STEP * k) * Vector3(0, 0, 1))).dot(eye) > 0.999:
				return k
		return -1
	t.eq([front.call(v.drums[0]), front.call(v.drums[1]), front.call(v.drums[2])], [0, 5, 2], "each drum's front is its picture")
	var before := v.drums[1].global_basis
	var next := _cab(&"shut", [0, 0, 2, 0])
	b.update({"r": [next]}, 1.0, null, 0.01)
	var down := (v.drums[1].global_basis * before.inverse() * eye).y - eye.y
	t.check(down < 0.0, "a press turns the front face down toward the feet (%.3f)" % down)
	for _k in 30:
		b.update({"r": [next]}, 2.0, null, 0.016)
	t.eq([front.call(v.drums[0]), front.call(v.drums[1]), front.call(v.drums[2])], [0, 0, 2], "and on to the next picture, bone to cross")
	t.eq(View.handle_tip(&"shut", 100.0), 0.0, "the handle rests upright")
	t.check(View.handle_tip(&"stuck", 0.18) > 0.5 and View.handle_tip(&"stuck", 3.0) > 0.2 and View.handle_tip(&"stuck", 3.0) < 0.35, "a wrong pull tips it and it hangs there")
	t.check(View.door_run(&"opening", 0.0) == 0.0 and absf(View.door_run(&"opening", Lock.OPEN) - View.TRAVEL) < 1e-6 and View.door_run(&"shut", 9.0) == 0.0, "the shutter runs up over the host's own two seconds")
	# At every moment of its run the shutter is inside the case, in one piece, and open it hides nothing on the shelf.
	var out := 0
	var torn := 0
	for step in 41:
		for i in View.SLATS:
			var at := View.track(View.SLAT_H * (i + 0.5) + View.TRAVEL * step / 40.0)
			for y: float in [-0.5, 0.5]:
				for z: float in [-0.004, 0.008]:
					var p := at * Vector3(0, y * View.SLAT_H, z)
					out += 1 if p.z > Lock.DEEP or p.z < 0.012 or p.y > Lock.TALL - 0.012 or p.y < 0.42 else 0
			if i > 0:
				var under := View.track(View.SLAT_H * (i - 0.5) + View.TRAVEL * step / 40.0)
				torn += 1 if (at * Vector3(0, -0.5 * View.SLAT_H, 0)).distance_to(under * Vector3(0, 0.5 * View.SLAT_H, 0)) > 0.012 else 0
	t.eq([out, torn], [0, 0], "nothing of it comes out at the player, and no slat leaves the next")
	var lowest := 9.0
	for i in View.SLATS:
		var at := View.track(View.SLAT_H * (i + 0.5) + View.TRAVEL)
		if at.origin.z > 0.15:
			lowest = minf(lowest, at.origin.y - View.SLAT_H * 0.5)
	t.check(lowest > Lock.THINGS[Lock.CARTON].y - Lock.FOOT + 0.1, "open, it clears what is inside (%.2f m)" % lowest)
	b.free()

func test_a_late_screen_draws_it_as_it_stands(t: T) -> void:
	for rec: Dictionary in [_cab(&"shut", [4, 1, 3, 0], 10.0), _cab(&"stuck", [4, 1, 3, 0], 49.0), _cab(&"opening", [4, 1, 3, 0], 49.0), _cab(&"open", [4, 1, 3, 1], 20.0), _cab(&"open", [4, 1, 3, 3], 20.0)]:
		var early := _base([_cab(&"shut", [0, 0, 0, 0])])
		var late := DangersView.new()
		_tree().root.add_child(late)
		late.setup({})
		for _k in 200:
			early.update({"r": [rec]}, 50.0, null, 0.016)
		late.update({"r": [rec]}, 50.0, null, 0.016)
		late.update({"r": [rec]}, 50.0, null, 0.016)
		var a := _view_of(early, 0)
		var c := _view_of(late, 0)
		var same := true
		for pair: Array in [[a.drums[0], c.drums[0]], [a.drums[1], c.drums[1]], [a.drums[2], c.drums[2]], [a.handle, c.handle], [a.slats[0], c.slats[0]], [a.slats[9], c.slats[9]]]:
			same = same and (pair[0] as Node3D).transform.is_equal_approx((pair[1] as Node3D).transform)
		t.check(same and a.envelope.visible == c.envelope.visible and a.carton.visible == c.carton.visible, "%s, %s: one that comes late draws the same" % [rec["state"], str(rec["n"])])
		t.eq([c.envelope.visible, c.carton.visible], [int(rec["n"][3]) & 1 == 0, int(rec["n"][3]) & 2 == 0], "and what was taken is gone")
		var noises := 0
		for k in c.get_children():
			noises += 1 if k is AudioStreamPlayer3D else 0
		t.eq(noises, 0, "and hears nothing that is over")
		early.free()
		late.free()

func test_the_stand_ins(t: T) -> void:
	var v := View.new()
	_tree().root.add_child(v)
	for what: String in ["cabinet", "slat", "lip", "drum", "handle", "envelope", "carton"]:
		var made := v._stand_in(what, _cab())
		v.add_child(made)
		t.check(made.find_children("*", "MeshInstance3D", true, false).size() >= 2, "a plain %s when its file is missing" % what)
		t.check(ResourceLoader.exists(View.DIR + what + ".glb"), "(its file is there)")
	v.free()

# --- 5. the walls ------------------------------------------------------------------------------------------------

func test_nothing_hangs_on_the_locks_walls(t: T) -> void:
	var moved := 0
	for i in (5 if t.quick else 15):
		var seed := "pz1-%d" % i
		var s := Prop._floor_of(seed, ["lens_lock"])
		var block: Variant = Dangers.block(s)
		var lv := Level.new()
		lv.build(PlanDump.dump(s.plan, Run.car_geometry(s.plan)), s.plan.seed, s.plan)
		var zones := WallDress.lock_zones(block)
		t.eq(zones.size(), 2, "%s: two walls" % seed)
		var before := str(lv.get_meta(&"dressing")).md5_text()
		var hung := WallDress.in_the_way(lv, zones)
		moved += 1 if hung else 0
		WallDress.keep_clear(lv, null)
		WallDress.keep_clear(lv, {"r": [{"kind": "trapdoor", "x": 1.0, "z": 1.0, "level": 0}]})
		t.eq(str(lv.get_meta(&"dressing")).md5_text(), before, "%s: a floor without the lock is dressed as ever" % seed)
		WallDress.keep_clear(lv, block)
		t.check(not WallDress.in_the_way(lv, zones), "%s: nothing in the cabinet's or the painting's way%s" % [seed, " any more" if hung else ""])
		t.check(hung or str(lv.get_meta(&"dressing")).md5_text() == before, "%s: and nothing moved that was not" % seed)
		for c in lv.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("0_") and String(c.name).ends_with("_ldress"):
				t.check((c as MeshInstance3D).layers == Level.LOWER_LAYER or not hung, "%s: the lower storey's keep the upper lamps off" % seed)
		lv.free()
	t.check(moved > 0, "some had something hanging there (%d)" % moved)

# --- 6. over the network ----------------------------------------------------------------------------------------------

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
	var on := true
	## When this screen first drew the door moving (the rig's clock).
	var door_at := -1.0
	func client() -> Client:
		return link.client()
	func block() -> Variant:
		return (client().latest as Dictionary).get("dangers") if client().latest is Dictionary else null
	func cab() -> Dictionary:
		for r: Dictionary in ((block() as Dictionary).get("r", []) if block() is Dictionary else []):
			if str(r["state"]) != "paint":
				return r
		return {}

class Rig:
	const DT := 1.0 / 60.0
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var screens := {}
	var now := 0.0

	func _init(seed: String, delay: float) -> void:
		rules = Prop._rules(["lens_lock"], false)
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
		if screens.has(id):
			(screens[id] as Screen).view.free()
		screens[id] = s
		return s

	func frame() -> void:
		now += DT
		net.now = now
		host.update(now)
		for s: Screen in screens.values():
			if not s.on:
				continue
			s.link.step(now, {"dt": DT, "f": 0.0, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0, "invOp": s.op, "invArg": s.arg})
			s.op = ""
			s.arg = null
			s.view.me = s.id
			s.view.update(s.block(), s.client().clock.host_time(now), null, DT)
			if s.door_at < 0.0 and not s.cab().is_empty():
				var v: View = s.view._views.get(int(s.cab()["id"]))
				if v != null and v.run > 0.001:
					s.door_at = now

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

static func _shown(s: Screen) -> Array:
	var v: View = s.view._views[int(s.cab()["id"])]
	return [roundi(v.goal[0]) % 6, roundi(v.goal[1]) % 6, roundi(v.goal[2]) % 6]

static func _nums(rec: Dictionary) -> Array:
	return (rec["n"] as Array).slice(0, 3).map(func(x: Variant) -> int: return int(x))

func test_over_the_network(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	for delay: float in [0.0, 0.2]:
		var tag := "%d ms each way" % roundi(delay * 1000.0)
		var rig := Rig.new("pz1-0", delay)
		rig.settle(1.5)
		var cab := rig.recs()[0]
		var code: Array = rig.recs()[1]["n"]
		for row: Array in [["ann", 0.0], ["bob", 0.4]]:
			var at := Prop._before(cab, 0.95, row[1])
			rig.host.place_player(row[0], at[0])
			rig.screens[row[0]].yaw = at[1]
		rig.settle(1.0 + 2.0 * delay)
		var ann: Screen = rig.screens["ann"]
		var bob: Screen = rig.screens["bob"]
		t.eq(_nums(ann.cab()), _nums(cab), "%s: ann's screen has the host's drums" % tag)
		# Ann taps fast, four times in a third of a second; bob once on the same drum.
		var was := _nums(rig.recs()[0])
		for k in 4:
			rig.press("ann", 0)
			if k == 1:
				rig.press("bob", 0)
			rig.settle(0.07)
		rig.settle(0.6 + 2.0 * delay)
		var got := _nums(rig.recs()[0])
		t.eq(got[0], (int(was[0]) + 5) % 6, "%s: five taps by two hands are five turns" % tag)
		t.eq([_shown(ann), _shown(bob)], [got, got], "%s: and both screens show them" % tag)
		for i in 3:
			var tries := 0
			while _nums(rig.recs()[0])[i] != int(code[i]) and tries < 12:
				tries += 1
				rig.press("ann", i)
				rig.settle(0.08 + delay)
		rig.settle(0.2 + delay)
		rig.press("bob", Lock.HANDLE)
		rig.settle(0.5 + 2.0 * delay)
		t.eq(StringName(rig.recs()[0]["state"]), &"opening", "%s: bob's pull opens it" % tag)
		t.eq([str(ann.cab()["state"]), str(bob.cab()["state"])], ["opening", "opening"], "%s: on both screens" % tag)
		t.check(ann.door_at > 0.0 and absf(ann.door_at - bob.door_at) < 0.06, "%s: their doors start together (%.3f s apart)" % [tag, absf(ann.door_at - bob.door_at)])
		var da: View = ann.view._views[int(cab["id"])]
		var db: View = bob.view._views[int(cab["id"])]
		t.check(absf(da.run - db.run) < 0.03, "%s: and run up together" % tag)
		rig.settle(2.0 + 2.0 * delay)
		rig.press("ann", Lock.ENVELOPE)
		rig.settle(0.3 + 2.0 * delay)
		t.eq(int(rig.recs()[0]["n"][3]), 1, "%s: ann has the envelope" % tag)
		t.check(not da.envelope.visible and not db.envelope.visible and db.carton.visible, "%s: gone on both screens" % tag)
		# One who joins now, and bob gone and come back.
		var cy: Screen = rig.join("cy")
		rig.settle(1.5 + 2.0 * delay)
		t.check(str(cy.cab().get("state", "")) == "open" and int(cy.cab()["n"][3]) == 1 and _shown(cy) == _nums(rig.recs()[0]), "%s: one who joins late finds it open, one thing gone" % tag)
		rig.close()
	Session.deck = original

func test_a_player_who_leaves_and_comes_back(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var rig := Rig.new("pz1-0", 0.05)
	rig.settle(1.5)
	var cab := rig.recs()[0]
	for row: Array in [["ann", 0.0], ["bob", 0.4]]:
		var at := Prop._before(cab, 0.95, row[1])
		rig.host.place_player(row[0], at[0])
		rig.screens[row[0]].yaw = at[1]
	rig.settle(1.2)
	var was := _nums(rig.recs()[0])
	for _k in 2:
		rig.press("bob", 1)
		rig.settle(0.1)
	# Bob's third press goes as they leave: sent, and the line drops the same frame.
	rig.press("bob", 1)
	rig.screens["bob"].on = false
	rig.net.disconnect_peer("bob")
	rig.settle(1.0)
	var mid := _nums(rig.recs()[0])
	t.check(mid[1] in [(int(was[1]) + 2) % 6, (int(was[1]) + 3) % 6], "the drum stands on a whole picture, whichever press was their last")
	rig.press("ann", 1)
	rig.settle(0.5)
	t.eq(_nums(rig.recs()[0])[1], (int(mid[1]) + 1) % 6, "ann goes on from there")
	# A line that dropped comes back as a new peer (net/host.gd _join).
	var back: Screen = rig.join("bob again")
	rig.settle(1.5)
	t.eq(_shown(back), _nums(rig.recs()[0]), "back, their screen shows the host's drums")
	rig.close()
	Session.deck = original
