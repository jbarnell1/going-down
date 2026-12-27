# The breakers on screen (PZ2; the rules are sim/dangers/breakers.gd, the dark is client/dangers/breakers_cut.gd). Two
# views, one a record: the panel with its four knife switches, and the records cabinet with its door, the magnet's pilot
# lamp and what is inside.
#
# Everything drawn is the host's: a switch stands as the record says, its block is dark while the record says so, and the
# door goes by the record's state and since in host time, so one who joins late sees it as it stands. The aim (press_of)
# is only what this screen offers.
#
# EARLY DARK, LATE LIGHT, as the Clinic's failing lights: a block goes dark on screen as soon as this screen hears of the
# pull (the rules' own dark begins LEAD later) and is lit again only once the moments being drawn are GUARD past its end.
# So whatever a resident does in the rules' dark is never drawn lit. The lamp on the cabinet follows the light as this
# screen draws it, so it never says anything the room does not; the host allows for the difference (GRACE there).
#
# The models are assets_src/blender/breakers' (assets/props/breakers); a plain piece made here stands in for a missing
# file. Whatever this screen hung on those two walls (pictures, clocks, switches) is taken down where they stand.
#
# Words: F  PULL (F  PUSH at the switch that is down), F  OPEN, F  TAKE, one at a time, and nothing else. The cabinet's door
# says F  OPEN whether it is held or not; held, F there is a dull thunk and the lamp flares: that is what keeps it shut.
# Sounds (all files the game already has): a switch recreation/payroll/lever.wav from its clack on; the block going out
# dangers/failing_lights/out.wav; the last WARN seconds' ticks recreation/payroll/stop.wav, softly, at the nearest of the
# block's fittings; the lights back dangers/failing_lights/strike.wav from its plink on; the held door search/locker.ogg;
# the opened one prison/cell_door.ogg; the envelope search/paper.ogg and, for who took it, prison/teller_ding.ogg; the
# flare search/pickup.ogg, the carton search/carton.ogg. In a dark block the tubes' hum is gone (hush, client/main.gd).
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/breakers.gd")
const Cut = preload("res://client/dangers/breakers_cut.gd")
const Level = preload("res://client/level.gd")
const AnnexDress = preload("res://client/annex_dress.gd")

const DIR := "res://assets/props/breakers/"
const LOCK_DIR := "res://assets/props/dispensary/"

const PULL := "F  PULL"
const PUSH := "F  PUSH"
const OPEN := "F  OPEN"
const TAKE := "F  TAKE"

## A switch thrown: over and down toward the room.
const DOWN_TIP := deg_to_rad(130.0)
const THROW := 0.12
const DOOR_TURN := deg_to_rad(105.0)
const HINGE := Vector3(-Rules.CAB_WIDE * 0.5, 0.0, Rules.CAB_DEEP)
const LAMP_R := 0.035
## The soft red glow round it (metres across), and how much bigger both are drawn while a try makes it flare.
const GLOW := 0.26
const FLARE := Vector2(1.3, 2.0)
const LAMP_ON := Color(1.0, 0.10, 0.06)
const LAMP_HOT := Color(1.0, 0.42, 0.30)
const LAMP_OFF := Color(0.10, 0.02, 0.02)
const FLARE_S := 0.3
const AIMED := 1.35
## The cabinet's share of the baked-in light: lit, its flat front would else be the darkest thing in the room, and the near
## light would make it brighter when the lights go out.
const STEEL_LIT := 0.60
## How much later than the rules a block is lit again (seconds, by the moments being drawn), and how far behind the host
## clock those are taken to be when there is no client to ask.
const GUARD := 0.15
const FALLBACK_BEHIND := 0.35
const WARN := 3.0
const TICKS := 6
## Where in their files the clack and the plink begin.
const CLACK_AT := 0.32
const PLINK_AT := 0.68

const SND_CLACK := preload("res://assets/sfx/recreation/payroll/lever.wav")
const SND_TICK := preload("res://assets/sfx/recreation/payroll/stop.wav")
const SND_OUT := preload("res://assets/sfx/dangers/failing_lights/out.wav")
const SND_BACK := preload("res://assets/sfx/dangers/failing_lights/strike.wav")
const SND_HELD := preload("res://assets/sfx/search/locker.ogg")
const SND_OPEN := preload("res://assets/sfx/prison/cell_door.ogg")
const SND_PAPER := preload("res://assets/sfx/search/paper.ogg")
const SND_DING := preload("res://assets/sfx/prison/teller_ding.ogg")
const SND_FLARE := preload("res://assets/sfx/search/pickup.ogg")
const SND_CARTON := preload("res://assets/sfx/search/carton.ogg")

## The panel's.
var levers: Array[Node3D] = []
var cut: Cut = null
## Blocks lit again by the rules but not yet here: [low corner, the host time it ended].
var late: Array = []
## The last state's ticks already played.
var ticked := 0
## The cabinet's.
var door: Node3D = null
var lamp: MeshInstance3D = null
var glow: MeshInstance3D = null
var envelope: Node3D = null
var gift: Node3D = null
var lamp_lit := false
var flare_until := -1.0

## Tests: when 0 or more, the host time of the moments being drawn.
var drawn_override := -1.0
var aimed_at := -1
var _level: Variant = null
var _lower := false

func build(rec: Dictionary, ctx: Dictionary) -> void:
	_level = ctx.get("level")
	_lower = int(rec["level"]) == 0
	if Rules.is_cabinet(rec):
		_build_cabinet(rec)
	else:
		_build_panel(rec)
	_clear_wall(rec)

# --- the pieces -----------------------------------------------------------------------------------------

func _build_panel(rec: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Panel"
	root.position.y = Rules.PANEL_FOOT
	add_child(root)
	root.add_child(_piece("panel"))
	for i in 4:
		var l := _piece("lever")
		l.name = "Lever%d" % i
		l.position = Vector3(Rules.PIVOTS[i], Rules.PIVOT_Y, Rules.PIVOT_Z)
		l.rotation.x = DOWN_TIP if Rules.down_of(rec) == i else 0.0
		root.add_child(l)
		levers.append(l)
	cut = Cut.new(_level, int(rec["level"]), Rules.BLOCK * Level.S)
	if base != null:
		base.set_meta(&"breakers", self)

func _build_cabinet(rec: Dictionary) -> void:
	add_child(_piece("cabinet"))
	door = _piece("door")
	door.position = HINGE
	add_child(door)
	envelope = _piece("envelope")
	envelope.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 + 0.12), Vector3(-0.16, Rules.SHELF + 0.03, 0.28))
	add_child(envelope)
	gift = _piece("flare" if int((rec["n"] as Array)[1]) == 0 else "carton")
	gift.position = Vector3(0.16, Rules.SHELF + (0.02 if gift.name == "Flare" else 0.062), 0.28)
	gift.rotation.y = 0.4
	add_child(gift)
	lamp = MeshInstance3D.new()
	lamp.name = "Lamp"
	var ball := SphereMesh.new()
	ball.radius = LAMP_R
	ball.height = LAMP_R * 2.0
	ball.radial_segments = 12
	ball.rings = 6
	lamp.mesh = ball
	lamp.position = Rules.LAMP
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	m.albedo_color = LAMP_OFF
	lamp.material_override = m
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		lamp.layers = Level.LOWER_LAYER
	add_child(lamp)
	glow = _glow_card()
	glow.position = Rules.LAMP
	add_child(glow)
	_pose_door(rec, float(rec["since"]) + 100.0)

## The glow: one card that faces the eye, laid over what is behind it (added to it, it went pink on the pale walls). No
## light.
func _glow_card() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Glow"
	var q := QuadMesh.new()
	q.size = Vector2(GLOW, GLOW)
	mi.mesh = q
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.disable_fog = true
	m.albedo_texture = tex
	m.albedo_color = LAMP_ON
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		mi.layers = Level.LOWER_LAYER
	return mi

## One of the lead's pieces, or a plain one in its place.
func _piece(what: String) -> Node3D:
	var path := (LOCK_DIR if what in ["envelope", "carton"] else DIR) + what + ".glb"
	if not ResourceLoader.exists(path):
		return _stand_in(what)
	var made: Array = preload("res://client/model_batch.gd").model(path)
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	mi.mesh = made[0]
	_dress(mi, Color.WHITE, made[1], STEEL_LIT if what in ["cabinet", "door"] else 0.36)
	return mi

func _stand_in(what: String) -> Node3D:
	var steel := Color(0.46, 0.49, 0.47)
	var inside := Color(0.20, 0.21, 0.20)
	var n := Node3D.new()
	n.name = what.capitalize()
	var parts: Array = []
	match what:
		"panel":
			parts = [[Vector3(0.92, 1.0, 0.012), Vector3(0, 0.5, 0.006), inside], [Vector3(0.02, 1.0, 0.2), Vector3(-0.45, 0.5, 0.1), steel],
				[Vector3(0.02, 1.0, 0.2), Vector3(0.45, 0.5, 0.1), steel], [Vector3(0.92, 0.02, 0.2), Vector3(0, 0.01, 0.1), steel], [Vector3(0.92, 0.02, 0.2), Vector3(0, 0.99, 0.1), steel]]
			for x in Rules.PIVOTS:
				parts.append([Vector3(0.14, 0.62, 0.05), Vector3(x, 0.52, 0.04), Color(0.55, 0.52, 0.44)])
				parts.append([Vector3(0.05, 0.06, 0.10), Vector3(x, Rules.PIVOT_Y, 0.09), Color(0.62, 0.45, 0.22)])
				parts.append([Vector3(0.05, 0.05, 0.06), Vector3(x, Rules.PIVOT_Y + 0.22, 0.09), Color(0.62, 0.45, 0.22)])
		"lever":
			parts = [[Vector3(0.03, 0.27, 0.012), Vector3(0, 0.13, 0), Color(0.68, 0.48, 0.24)], [Vector3(0.05, 0.12, 0.045), Vector3(0, 0.28, 0.01), Color(0.13, 0.12, 0.12)]]
		"cabinet":
			parts = [[Vector3(0.84, 1.62, 0.012), Vector3(0, 0.81, 0.006), inside], [Vector3(0.016, 1.62, 0.49), Vector3(-0.412, 0.81, 0.245), steel],
				[Vector3(0.016, 1.62, 0.49), Vector3(0.412, 0.81, 0.245), steel], [Vector3(0.84, 0.016, 0.49), Vector3(0, 1.612, 0.245), steel],
				[Vector3(0.84, 0.05, 0.49), Vector3(0, 0.025, 0.245), steel], [Vector3(0.81, 0.016, 0.44), Vector3(0, Rules.SHELF - 0.008, 0.23), steel],
				[Vector3(0.81, 0.016, 0.44), Vector3(0, 0.48, 0.23), steel],
				[Vector3(0.84, Rules.CAB_TALL - Rules.DOOR_TALL, 0.04), Vector3(0, (Rules.CAB_TALL + Rules.DOOR_TALL) * 0.5, 0.48), steel],
				[Vector3(0.10, 0.08, 0.04), Vector3(0.33, 1.54, 0.52), Color(0.22, 0.23, 0.23)]]
		"door":
			parts = [[Vector3(0.83, Rules.DOOR_TALL, 0.022), Vector3(0.42, Rules.DOOR_TALL * 0.5, 0.011), steel], [Vector3(0.02, 0.14, 0.035), Vector3(0.76, 0.86, 0.035), Color(0.7, 0.7, 0.66)],
				[Vector3(0.20, 0.10, 0.006), Vector3(0.42, 1.25, 0.024), Color(0.80, 0.77, 0.66)]]
		"envelope":
			parts = [[Vector3(0.21, 0.13, 0.012), Vector3.ZERO, Color(0.72, 0.58, 0.36)]]
		"carton":
			parts = [[Vector3(0.07, 0.104, 0.05), Vector3(0, -0.008, 0), Color(0.86, 0.62, 0.2)]]
		"flare":
			parts = [[Vector3(0.20, 0.032, 0.032), Vector3(0, 0, 0), Color(0.74, 0.60, 0.42)], [Vector3(0.05, 0.036, 0.036), Vector3(0.10, 0, 0), Color(0.16, 0.15, 0.15)]]
	for p: Array in parts:
		n.add_child(_box(p[0], p[2], p[1]))
	return n

func _box(size: Vector3, col: Color, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = at
	_dress(mi, col, null)
	return mi

## Lit as the Annex lights its furniture (client/annex_view.gd), so a cut block's dark is on it too.
func _dress(mi: MeshInstance3D, col: Color, tex: Texture2D, own := 0.36) -> void:
	var m: ShaderMaterial
	var name := "tint"
	if _level is Level and (_level as Level).has_meta(&"annex"):
		var v: RefCounted = (_level as Level).get_meta(&"annex")
		m = v.call("_shade", tex, own * float(v.get_script().get_script_constant_map()["FLAT"]))
		m.set_shader_parameter("tint", col)
	else:
		name = "albedo"
		m = Level.prop_material(col, tex)
	m.set_meta(&"col", col)
	m.set_meta(&"as", name)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower:
		mi.layers = Level.LOWER_LAYER

# --- the wall -------------------------------------------------------------------------------------------

## The boxes this record keeps for itself, in the world.
static func zone(rec: Dictionary) -> AABB:
	var cab := Rules.is_cabinet(rec)
	var half := (Rules.CAB_WIDE if cab else Rules.PANEL_WIDE) * 0.5 + 0.03
	var low := 0.15 if cab else Rules.PANEL_FOOT - 0.03
	var high := Rules.CAB_TALL + 0.15 if cab else Rules.PANEL_FOOT + Rules.PANEL_TALL + 0.03
	var xf := Transform3D(Basis(Vector3.UP, float(rec["yaw"])), Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])))
	return (xf * AABB(Vector3(-half, low, -0.02), Vector3(half * 2.0, high - low, (Rules.CAB_DEEP if cab else Rules.PANEL_DEEP) + 0.1))).abs()

## What this screen hung there: each picture and piece of dressing whose box meets the zone, as its own box.
static func hung(level: Level, rec: Dictionary) -> Array[AABB]:
	return hung_in(level, int(rec["level"]), zone(rec))

## The same for any box `z` of storey `storey`.
static func hung_in(level: Level, storey: int, z: AABB) -> Array[AABB]:
	var out: Array[AABB] = []
	if not level.has_meta(&"annex"):
		return out
	var v: RefCounted = level.get_meta(&"annex")
	var sizes: Dictionary = v.get_script().get_script_constant_map()["DECALS"]
	for r: Dictionary in v.get("records"):
		var type := str(r["type"])
		if type.contains("picture:"):
			var d: Array = sizes[type.get_slice("picture:", 1)]
			var box := AnnexDress.aabb_of(r["xf"], Vector3(d[0], d[1], 0.0), Vector3.ZERO)
			if box.grow(0.002).intersects(z):
				out.append(box)
	for d: Dictionary in v.get("dressing"):
		if int(d["level"]) != storey or str(d["type"]) == "skirting":
			continue
		var whole: Array[AABB] = []
		var meets := false
		for b: Array in d["boxes"]:
			var box := AnnexDress.aabb_of(d["xf"], b[0], b[1])
			whole.append(box)
			meets = meets or box.grow(0.002).intersects(z)
		if meets:
			out.append_array(whole)
	return out

## Takes them down: their triangles leave the level's meshes (once, as the floor is made ready).
func _clear_wall(rec: Dictionary) -> void:
	if not _level is Level:
		return
	take_down(_level, int(rec["level"]), hung(_level, rec))

static func take_down(level: Level, storey: int, gone: Array[AABB]) -> void:
	if gone.is_empty():
		return
	for c in level.get_children():
		var name := String(c.name)
		if c is MeshInstance3D and name.begins_with("%d_" % storey) and (name.ends_with("_adecal") or name.ends_with("_aprops")):
			var made := without((c as MeshInstance3D).mesh, gone)
			if made != null:
				(c as MeshInstance3D).mesh = made

## A mesh without the triangles that lie wholly inside one of `boxes` (its own space is the world's), or null when it
## has none there.
static func without(mesh: Mesh, boxes: Array[AABB]) -> ArrayMesh:
	var near := false
	for b in boxes:
		near = near or mesh.get_aabb().grow(0.01).intersects(b.grow(0.01))
	if not near or mesh.get_surface_count() != 1:
		return null
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, ix.size(), 3):
		var inside := false
		for b in boxes:
			var g := b.grow(0.004)
			if g.has_point(v[ix[i]]) and g.has_point(v[ix[i + 1]]) and g.has_point(v[ix[i + 2]]):
				inside = true
				break
		if not inside:
			kept.append_array([ix[i], ix[i + 1], ix[i + 2]])
	if kept.size() == ix.size() or kept.is_empty():
		return null
	a[Mesh.ARRAY_INDEX] = kept
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out

# --- the host's news --------------------------------------------------------------------------------------

func _middle(corner: Vector2) -> Vector3:
	var half := cut.size * 0.5
	return Vector3(corner.x + half, cut.storey * Level.LH + Level.LH - 0.2, corner.y + half)

static func _corner(rec: Dictionary) -> Vector2:
	return Vector2(float((rec["n"] as Array)[1]), float((rec["n"] as Array)[2]))

func changed(rec: Dictionary, before: Dictionary, _ht: float) -> void:
	if cut == null or str(rec["state"]) == str(before.get("state")) and float(rec["since"]) == float(before.get("since", -1.0)):
		return
	var was := Rules.down_of(before)
	var now := Rules.down_of(rec)
	play_cue(SND_CLACK, levers[now if now >= 0 else was].global_position, &"effect", 0.0, CLACK_AT)
	if was >= 0 and (now < 0 or _corner(before) != _corner(rec)):
		late.append([_corner(before), float(rec["since"])])
	if now >= 0:
		ticked = 0
		late = late.filter(func(l: Array) -> bool: return l[0] != _corner(rec))
		play_cue(SND_OUT, _middle(_corner(rec)), &"effect")

func event(e: Dictionary, ht: float) -> void:
	if door == null:
		return
	match str(e.get("type", "")):
		"dangerCue":
			if str(e["cue"]) == "open":
				play_cue(SND_OPEN, to_global(Vector3(0, 1.0, 0.5)), &"effect")
			else:
				play_cue(SND_HELD, to_global(Rules.LAMP), &"effect", -6.0)
				flare_until = ht + FLARE_S
		"dangerFound":
			play_cue(SND_PAPER, envelope.global_position, &"effect")
			if str(e.get("playerId", "")) == my_id():
				play_cue(SND_DING, envelope.global_position, &"ui", -4.0)
		"dangerFlare":
			play_cue(SND_FLARE, gift.global_position, &"effect")
		"dangerCarton":
			play_cue(SND_CARTON, gift.global_position, &"effect")

## The host time of the moments this screen is drawing (never ahead of `ht`), as client/dangers/failing_lights_view.gd.
func drawn_time(ht: float) -> float:
	if drawn_override >= 0.0:
		return minf(ht, drawn_override)
	var n: Node = get_parent()
	while n != null:
		var link: Variant = n.get("link")
		if link is Object and (link as Object).has_method("client"):
			var c: Variant = (link as Object).call("client")
			if c is Object and (c as Object).get("_rt") is float:
				return minf(ht, float((c as Object).get("_rt")))
			break
		n = n.get_parent()
	return ht - FALLBACK_BEHIND

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	if cut != null:
		_frame_panel(rec, ht, delta)
	elif door != null:
		_frame_cabinet(rec, ht)

func _frame_panel(rec: Dictionary, ht: float, delta: float) -> void:
	var down := Rules.down_of(rec)
	for i in 4:
		levers[i].rotation.x = move_toward(levers[i].rotation.x, DOWN_TIP if i == down else 0.0, DOWN_TIP / THROW * delta)
	var drawn := drawn_time(ht)
	var blocks: Array[Vector2] = []
	if down >= 0:
		blocks.append(_corner(rec))
	var still: Array = []
	for l: Array in late:
		if drawn < float(l[1]) + GUARD:
			still.append(l)
			if blocks.size() < Cut.MOST:
				blocks.append(l[0])
		else:
			play_cue(SND_BACK, _middle(l[0]), &"effect", 0.0, PLINK_AT)
	late = still
	cut.show(blocks)
	if base != null:
		base.set("hush", cut.has(base.get("near_at")))
		base.set("cut_near", cut.near(base.get("near_at")))
	if down >= 0:
		# Due by now: tick k comes WARN - k * WARN / TICKS seconds before the end.
		var due := clampi(floori((ht - (float((rec["n"] as Array)[0]) - WARN)) / (WARN / TICKS)) + 1, 0, TICKS)
		if due > ticked:
			ticked = due
			play_cue(SND_TICK, _fitting(_corner(rec)), &"effect", -8.0)

## The block's light fitting nearest the ear, or its middle.
func _fitting(corner: Vector2) -> Vector3:
	var best := _middle(corner)
	var ear := _wall_ear()
	if not _level is Level or not (_level as Level).has_meta(&"annex") or not ear.is_finite():
		return best
	var near := INF
	for p: Array in ((_level as Level).get_meta(&"annex") as RefCounted).get("panel_spots"):
		var at: Vector3 = p[1]
		if cut.has(at) and at.distance_to(ear) < near:
			near = at.distance_to(ear)
			best = at
	return best

## Whether the cabinet's lamp burns on this screen: the door held, its block lit as this screen draws it, and no blink.
func _burns(rec: Dictionary) -> bool:
	if str(rec["state"]) != "shut" or base == null or bool(base.get("blink_dark")):
		return false
	var panel: Variant = base.get_meta(&"breakers", null)
	var half: float = Rules.BLOCK * Level.S * 0.5
	var at := Vector3(float((rec["n"] as Array)[2]) + half, float(rec["y"]) + 1.0, float((rec["n"] as Array)[3]) + half)
	return not (is_instance_valid(panel) and (panel as Object).get("cut") != null and ((panel as Object).get("cut") as Cut).has(at))

## How far the door has swung (0 to 1) in `state` that began `t` seconds ago.
static func swing(state: StringName, t: float) -> float:
	match state:
		&"opening":
			return smoothstep(0.0, Rules.OPEN, t)
		&"open":
			return 1.0
	return 0.0

func _pose_door(rec: Dictionary, ht: float) -> void:
	# The door's own frame is shut along +x from its hinge; it opens outwards, toward the room.
	door.rotation.y = -DOOR_TURN * swing(StringName(str(rec["state"])), maxf(0.0, ht - float(rec["since"])))
	var taken := int((rec["n"] as Array)[0])
	var shut := str(rec["state"]) == "shut"
	envelope.visible = taken & 1 == 0 and not shut
	gift.visible = taken & 2 == 0 and not shut

func _frame_cabinet(rec: Dictionary, ht: float) -> void:
	_pose_door(rec, ht)
	lamp_lit = _burns(rec)
	var hot := lamp_lit and ht < flare_until
	(lamp.material_override as StandardMaterial3D).albedo_color = LAMP_OFF if not lamp_lit else (LAMP_HOT if hot else LAMP_ON)
	lamp.scale = Vector3.ONE * (FLARE.x if hot else 1.0)
	glow.visible = lamp_lit
	glow.scale = Vector3.ONE * (FLARE.y if hot else 1.0)

# --- the aim -------------------------------------------------------------------------------------------

## What F would do for a player looking so: [the prompt, the thing's number], or [].
func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var i := -1
	if not look.is_empty() and int(look["level"]) == int(rec["level"]):
		i = Rules.aimed(rec, look["at"], float(look["yaw"]), float(look["pitch"]), not lamp_lit)
		if i >= 0 and walled_off(Rules.thing_at(rec, i), look["at"], i == aimed_at):
			i = -1
	if i != aimed_at:
		_brighten(aimed_at, 1.0)
		_brighten(i, AIMED)
		aimed_at = i
	if i < 0:
		return []
	if i < Rules.DOOR:
		return [PUSH if Rules.down_of(rec) == i - Rules.SWITCH else PULL, i]
	return [OPEN if i in [Rules.DOOR, Rules.TRY] else TAKE, i]

func _brighten(i: int, by: float) -> void:
	var n: Node3D = null
	if i >= Rules.SWITCH and i < Rules.DOOR and not levers.is_empty():
		n = levers[i - Rules.SWITCH]
	elif i == Rules.TRY:
		n = door   # Lit only: in the dark the near light on it is enough.
	elif i == Rules.ENVELOPE:
		n = envelope
	elif i == Rules.GIFT:
		n = gift
	for m in _materials_of(n):
		m.set_shader_parameter(str(m.get_meta(&"as")), (m.get_meta(&"col") as Color) * by)

static func _materials_of(n: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	if n == null:
		return out
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	for mi: MeshInstance3D in list:
		if mi.material_override is ShaderMaterial and mi.material_override.has_meta(&"col"):
			out.append(mi.material_override)
	return out
