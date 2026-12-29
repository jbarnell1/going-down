# Borrowed light on screen (BL1; the rules are sim/dangers/borrowed_light.gd): a view for each of the two levers. The first of
# them also lays the station out in sections (client/station_sections.gd) and keeps it on the host's clock.
#
# The arm leans to the section that has the light: to the lift for A, upright for B, away for C. The sign over it says the same
# with a letter, to both ends of the hall. Before the cut and with the power back it shows all three.
#
# The models are assets_src/blender/borrowed_light's. Sounds: recordings the game already has.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/borrowed_light.gd")
const Level = preload("res://client/level.gd")
const Batch = preload("res://client/model_batch.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const Sections = preload("res://client/station_sections.gd")
const Breakers = preload("res://client/dangers/breakers_view.gd")

const DIR := "res://assets/props/borrowed_light/"
const PROMPT := "HOLD F  LIGHT TO %s"
## At a lever whose two sections are both dark: it does nothing now.
const ELSEWHERE := "LIGHT IS IN %s"

const SND_SWING := preload("res://assets/sfx/recreation/payroll/lever.wav")
const SND_RELAY := preload("res://assets/sfx/prison/cell_door.ogg")
const SND_GRIP := preload("res://assets/sfx/recreation/payroll/stop.wav")
const SND_OUT := preload("res://assets/sfx/dangers/failing_lights/out.wav")
const CLACK_AT := 0.0
## The cell door's recording comes to its slam this far in: the relay is that slam, at the pull, before the first lamp strikes.
const RELAY_AT := 0.52

const BOSS := Vector3(0.0, 0.72, 0.435)
const LEAN := 40.0
const SWING := 0.22
const SIGN := Vector2(0.40, 0.50)
const SIGN_AT := Vector3(0.026, 1.86, 0.29)
const SIGN_UP := 1.25
const SIGN_MAINS := 0.55
const KEY := 0.085
## The bar is never quite full: the lever going over is what says so. A grip this long over its time was let go.
const NEARLY := 0.97
const LATE := 0.3

var arm: MeshInstance3D = null
var sections: Sections = null
var _faces: Array[MeshInstance3D] = []
var _keys: Array[ShaderMaterial] = []
var _shows := -2
var _from := 0.0
var _grip := -1.0        # when the host took a hand on it, by its clock; and when that was heard here: the word that it went over is as long on its way
var _grip_heard := -1.0
var _hand_at := -1.0
static var _signs: Array[ImageTexture] = []

func build(rec: Dictionary, ctx: Dictionary) -> void:
	add_child(_piece("post"))
	arm = _piece("arm")
	arm.position = BOSS
	add_child(arm)
	for side: float in [1.0, -1.0]:
		var mi := _quad(SIGN, Vector3(SIGN_AT.x * side, SIGN_AT.y, SIGN_AT.z), Basis(Vector3.UP, PI * 0.5 * side))
		mi.material_override = Level.text_material(sign_of(3), SIGN_MAINS)
		_faces.append(mi)
	# Under the boss, in the order the arm leans.
	for i in 3:
		var mi := _quad(Vector2(KEY * 0.8, KEY), Vector3(0.085 * _way() * float(1 - i), 0.50, 0.334), Basis.IDENTITY)
		mi.material_override = Level.text_material(Sections.letter(i), SIGN_MAINS)
		(mi.material_override as ShaderMaterial).set_shader_parameter("color", Sections.COLORS[i])
		_keys.append(mi.material_override)
	var level: Variant = ctx.get("level")
	if level is Level:
		var xf := Transform3D(Basis(Vector3.UP, float(rec["yaw"])), Vector3(float(rec["x"]), 0.0, float(rec["z"])))
		Breakers.take_down(level, 0, Breakers.hung_in(level, 0, (xf * AABB(Vector3(-0.24, 0.0, -0.03), Vector3(0.48, 2.2, 0.6))).abs()))
	if int((rec["n"] as Array)[Rules.LINE]) == 0 and level is Level and (level as Level).has_meta(&"station") and ctx.get("plan") != null and base != null:
		var both := Rules.levers_of((base.get("block") as Dictionary).get("r", []))
		var station: Node3D = (level as Level).get_meta(&"station")
		if not both.is_empty():
			sections = Sections.new()
			sections.name = "Sections"
			station.add_child(sections)
			sections.lay(station, ctx["plan"], both)
			station.call(&"take_sections", sections)
	frame(rec, float(base.get("ht")) if base != null else float(rec["since"]), 0.0)

func _exit_tree() -> void:
	if sections != null and is_instance_valid(sections) and is_instance_valid(sections.view) and not sections.view.is_queued_for_deletion():
		sections.view.call(&"take_sections", null)
		sections.queue_free()

## Which way along the wall, in the record's own frame, the lift is.
func _way() -> float:
	return -signf(sin(rotation.y))

func _piece(what: String) -> MeshInstance3D:
	var made: Array = Batch.model(DIR + what + ".glb")
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	mi.mesh = made[0]
	mi.material_override = Level.prop_material(Color.WHITE, made[1])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = Level.LOWER_LAYER
	return mi

func _quad(size: Vector2, at: Vector3, turn: Basis) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.transform = Transform3D(turn, at)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = Level.LOWER_LAYER
	add_child(mi)
	return mi

## The sign's picture: one letter, or all three (3).
static func sign_of(which: int) -> ImageTexture:
	if _signs.is_empty():
		for i in 3:
			_signs.append(Sections.letter(i))
		var img := Image.create(64, 80, false, Image.FORMAT_RGB8)
		img.fill(Color(0.03, 0.03, 0.03))
		for i in 3:
			PixelFont.blit(img, Rules.LETTERS[i], Vector2i(4 + i * 20, 28), Color.WHITE, Vector2i(3, 3))
		_signs.append(ImageTexture.create_from_image(PixelFont.sharp(img)))
	return _signs[which]

func _both() -> Array[Dictionary]:
	return Rules.levers_of((base.get("block") as Dictionary).get("r", [])) if base != null else [] as Array[Dictionary]

func frame(rec: Dictionary, ht: float, _delta: float) -> void:
	if _grip >= 0.0 and base != null:
		if base.get("holding") == true and _in_hand(rec, base.get("look")):
			_hand_at = ht
		elif ht - _hand_at > Rules.OFF:
			_grip = -1.0
	var both := _both()
	if both.is_empty():
		return
	if sections != null:
		sections.levers = both
		sections.ht = ht
	var now := Rules.lit(both)
	if now != _shows:
		_from = arm.rotation.z
		_shows = now
		for mi in _faces:
			var m: ShaderMaterial = mi.material_override
			m.set_shader_parameter("tex", sign_of(now if now >= 0 else 3))
			m.set_shader_parameter("color", Sections.COLORS[now] if now >= 0 else Color(0.9, 0.86, 0.72))
			m.set_shader_parameter("energy", SIGN_UP if now >= 0 else SIGN_MAINS)
		for i in 3:
			_keys[i].set_shader_parameter("energy", 1.3 if i == now else (0.16 if now >= 0 else SIGN_MAINS))
	var to := deg_to_rad(-LEAN * _way() * float(1 - maxi(now, 0) if now >= 0 else 0))
	arm.rotation.z = lerp_angle(_from, to, smoothstep(0.0, SWING, ht - float(Rules.newest(both)["since"])))

func event(e: Dictionary, ht: float) -> void:
	if str(e.get("type", "")) != "dangerCue":
		return
	var at := to_global(Vector3(0, 1.0, 0.4))
	match str(e["cue"]):
		"grip":
			_grip = float(e.get("t", ht))
			_grip_heard = ht
			_hand_at = ht
			play_cue(SND_GRIP, at, &"effect")
		"relay", "cut":
			if str(e["cue"]) == "relay":
				play_cue(SND_SWING, at, &"effect", 0.0, CLACK_AT)
			# The relay goes through the whole station.
			var p := play_cue(SND_RELAY, at, &"effect", 0.0, RELAY_AT)
			p.pitch_scale = 0.72
			p.unit_size = 14.0
			p.max_distance = 120.0

# --- the aim ---------------------------------------------------------------------------------------------------

func press_of(rec: Dictionary, look: Dictionary) -> Array:
	if look.is_empty() or int(look["level"]) != 0:
		return []
	var now := Rules.lit(_both())
	if now < 0 or not Rules.looked_at(rec, look["at"], float(look["yaw"]), float(look["pitch"])) or walled_off(Rules.point_of(rec, Rules.LEVER_AT), look["at"], false):
		return []
	var line := int((rec["n"] as Array)[Rules.LINE])
	var to := Rules.target(line, now)
	# With nothing to do, F asks for what the lever will do once the light is at it: from B to its own end.
	return [PROMPT % Rules.LETTERS[to], Rules.thing(line, to)] if to >= 0 else [ELSEWHERE % Rules.LETTERS[now], Rules.thing(line, line * 2)]

func bar_from_press() -> bool:
	return true

## F that went down here waits for the light and is asked for until the lever goes over (the host takes a second ask for the same).
func press_again_of(rec: Dictionary) -> bool:
	return Rules.target(int((rec["n"] as Array)[Rules.LINE]), Rules.lit(_both())) >= 0

## Since when the host counts a hand on this lever: it says so as it is gripped, and no more. -1: it counts none, as far as
## anybody here can know: the light has moved since, the time is over, or this hand has been off it.
func _counted(rec: Dictionary) -> float:
	var on := float(base.get("ht")) - _grip_heard
	if _grip < 0.0 or _grip < float(Rules.newest(_both())["since"]) or on > Rules.held_for(int((rec["n"] as Array)[Rules.LINE]), base.get("tuning")) + LATE:
		return -1.0
	return maxf(0.0, on)

## Whether the host would let a hand kept there from `look` count on (Rules.may_work, but for the walls).
static func _in_hand(rec: Dictionary, look: Dictionary) -> bool:
	if look.is_empty() or int(look["level"]) != 0 or not Rules._near(rec, look["at"], Rules.REACH_SLACK):
		return false
	var d: Vector3 = Rules.point_of(rec, Rules.LEVER_AT) - look["at"]
	return Vector2(d.x, d.z).length() <= 0.5 or absf(angle_difference(float(look["yaw"]), atan2(-d.x, -d.z))) <= deg_to_rad(85.0)

func press_fill_of(rec: Dictionary, holding: bool) -> float:
	if Rules.target(int((rec["n"] as Array)[Rules.LINE]), Rules.lit(_both())) < 0:
		return -1.0   # a line, no work: F does nothing here now
	var on := _counted(rec)
	return minf(on / Rules.held_for(int((rec["n"] as Array)[Rules.LINE]), base.get("tuning")), NEARLY) if holding and on >= 0.0 else 0.0
