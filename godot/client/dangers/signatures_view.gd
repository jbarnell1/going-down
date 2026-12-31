# The two signatures on screen (AX1; the rules are sim/dangers/signatures.gd). A view for each desk, one for the blotter and
# one for the form, wherever it is: in its tray, in somebody's hands, on the floor, filed.
#
# Everything drawn is the host's: a lamp goes by its desk's state and since, the strip by the form's numbers and the host's
# clock, so every screen sees the same moment. A lamp knows its desk and nothing else, so no lamp tells where anybody is.
#
# The pane of wired glass over a desk is a picture on both faces of the wall, lit as the lamp is. It is frosted: nobody sees
# through it here, as nobody does in the rules, which know no window (sim/sight.gd).
#
# The models are assets_src/blender/two_signatures's (assets/props/two_signatures), lit as the Annex lights its furniture.
# Sounds: recordings the game already has.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/signatures.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Floor = preload("res://sim/floor.gd")
const Level = preload("res://client/level.gd")
const Batch = preload("res://client/model_batch.gd")
const Sheet = preload("res://client/dangers/bed_count_view.gd")
const Breakers = preload("res://client/dangers/breakers_view.gd")
const Former = preload("res://client/former_marks_view.gd")

const DIR := "res://assets/props/two_signatures/"
const TAKE_FIRST := "HOLD F  TAKE AND STAMP"
const STAMP := "HOLD F  STAMP"
const STAMP_AGAIN := "HOLD F  STAMP AGAIN"
const WET := "HOLD F  WET THE INK"
## At desk 2 while it is not warm: whether the ink will last (ink_lasts), before anybody waits for nothing.
const WARMING := "WARMING. INK LASTS"
const FIND := "FIND THE BLOTTER"
const TAKE := "F  TAKE THE FORM"
## The ink lasts only if it is wet this long (s) after desk 2 is warm: whoever sees the lamp come up still has to press F.
const TO_PRESS := 0.5
## How far (degrees) whoever has a hand on a stamp may look away from it, as the host allows (Rules may_work).
const HAND_VIEW := 80.0

const SND_STAMP := preload("res://assets/sfx/dangers/bed_count/stamp.ogg")
const SND_PAPER := preload("res://assets/sfx/search/paper.ogg")
const SND_DROP := preload("res://assets/sfx/search/drop_1.ogg")
const SND_TICK := preload("res://assets/sfx/recreation/payroll/stop.wav")
const SND_OUT := preload("res://assets/sfx/dangers/failing_lights/out.wav")
const SND_DING := preload("res://assets/sfx/prison/teller_ding.ogg")

const TOP := 0.76
const HEAD := Vector3(0.12, TOP + 0.30, 0.365)
const HEAD_FALLS := 0.105
const BULB := Vector3(-0.30, TOP + 0.415, 0.24)
## A cold task light: the only light on the floor that is not the ceiling's yellow.
## The colour of a desk's light, one for each state, on either desk: every lit thing of the desk (bulb, glow, pool, gauge, glass
## on both faces, what it throws on wall and desk) takes its own from this one. Cool and dim until the host says it is warm.
const LIT_IDLE := Color(0.58, 0.82, 1.0)
const LIT_WARMING := Color(0.58, 0.82, 1.0)
const LIT_WARM := Color(1.0, 0.66, 0.26)
## How brightly a lamp burns that waits (cold: only bulb and glass show it), and desk ONE's, which has nothing to warm.
const IDLE_COLD := 0.15
const IDLE_ONE := 0.6
## How much paler than that light the bulb with its glow and gauge are, and the glass.
const BULB_PALE := 0.25
const GLASS_PALE := 0.30
const LAMP_OFF := Color(0.20, 0.19, 0.16)
const PANE := Vector2(0.86, 0.54)
const PANE_AT := Vector3(0.0, 1.78, 0.012)
const GLASS := Color(0.40, 0.45, 0.40)
## A warming lamp comes up to this; the rest at once when the desk is warm.
const WARMING_MOST := 0.6
const WARMING_LEAST := 0.2
## How brightly a full lamp shines on its own desk and on the wall behind it (client/annex_shade.gdshader desk_lamp, in the
## materials there: no light of the engine's), and how far (m). It ends on the desk: no hall's carpet shows it.
const THROW := 1.15
const THROW_REACH := 0.95
## How wide the pool on the desk lies, of its full width: from cold to nearly warm, and all of it at once when it is warm.
const POOL_FROM := 0.35
const POOL_TO := 0.62
## The gauge is a thin line while it fills and a thick full bar when the desk is warm.
const GAUGE_THIN := 0.45
const INK := Color(0.10, 0.10, 0.12)
const RED := Color(0.62, 0.10, 0.07)
const PAPER := Color("#d8cf9e")
const STRIP_WET := Color(0.10, 0.16, 0.62)
const STRIP_DRY := Color(0.62, 0.56, 0.40)
const STRIP := Vector2(0.17, 0.034)
## High on the form: in the hand its foot is behind the nerve bar.
const STRIP_Z := -0.0687
## Ink that will not last until desk 2 is warm and F is down (ink_lasts): the same moment as the words at the desk.
const STRIP_SHORT := Color(0.42, 0.40, 0.58)
const GAUGE := Vector2(0.58, 0.036)
const GAUGE_AT := Vector3(0.20, 1.228, 0.014)
## The form in its carrier's own hand, from their camera, and in a friend's hands, from their feet.
## High enough that what is written on it stands clear of the nerve bar and of a caption of two rows.
const IN_HAND := Vector3(-0.215, -0.092, -0.36)
const HAND_SCALE := 0.58
const HELD_OUT := Vector3(0.0, 1.13, -0.36)

var part := ""
var head: MeshInstance3D = null
var bulb: MeshInstance3D = null
var glow: MeshInstance3D = null
var pool: MeshInstance3D = null
var panes: Array[MeshInstance3D] = []
var paper: MeshInstance3D = null
var strip: MeshInstance3D = null
## With desk ONE: the arrows of the crew that was here before, on the whole floor's carpet.
var former: Former = null
## On the strip: how much must be wet yet when the wait at a cold desk 2 begins. And that desk's gauge, how warm it is.
var notch: MeshInstance3D = null
var gauge: MeshInstance3D = null
## Over the strip's place once signed ink has dried: hatching, so that dry is a pattern and not only the lack of a colour.
var dried: MeshInstance3D = null
## Tests: how lit the lamp is, how much of the strip is wet (both 0 to 1), whose hands the form is drawn in.
var lamp_up := 0.0
## The state its lamp was last coloured for.
var lit_state := ""
var wet := 0.0
var held_by := ""
var fell_at := -100.0
var _hand_on := -1.0
## F is down on a stamp at desk 2 that the host has begun, the ink wet as it did (asked_of); until the host would end it (_stamping).
var _stamps := false
var _level: Variant = null
## The materials of this desk's own pieces, which its lamp shines on.
var _own: Array[ShaderMaterial] = []
var _lower := false

func build(rec: Dictionary, ctx: Dictionary) -> void:
	_level = ctx.get("level")
	_lower = int(rec["level"]) == 0
	part = Rules.part_of(rec)
	match part:
		"form":
			_build_form(rec)
		"blot":
			add_child(_piece("blotter"))
			_sign("blot", ["BLOTTER", "WETS DRY INK"], Vector3(0, 1.45, 0.012))
		_:
			_build_desk(ctx)
	if part != "form":
		_clear_wall(rec)
		_shade_floor(rec)
	if part == "one" and ctx.get("plan") is Floor.FloorPlan and base != null:
		former = Former.new()
		former.top_level = true
		add_child(former)
		former.lay(ctx["plan"], (base.get("block") as Dictionary).get("r", []), Former.pieces_of(_level, ctx["plan"]))
	frame(rec, float(base.get("ht")) if base != null else float(rec["since"]), 0.0)

## For a scripted playthrough: [level, cell, cell, dir, signs, ways] of each old arrow.
func told() -> Dictionary:
	return {"arrows": former.rows.map(func(a: Dictionary) -> Array: return [a["level"], a["cell"].x, a["cell"].y, a["dir"], a["signs"], a["ways"]])} if former != null else {}

func _build_desk(ctx: Dictionary) -> void:
	add_child(_piece("desk"))
	head = _piece("head")
	head.position = HEAD
	add_child(head)
	if part == "one":
		var tray := _piece("tray")
		tray.position = Vector3(-0.32, TOP, 0.30)
		add_child(tray)
	bulb = MeshInstance3D.new()
	bulb.name = "Bulb"
	var ball := SphereMesh.new()
	ball.radius = 0.034
	ball.height = 0.068
	ball.radial_segments = 12
	ball.rings = 6
	bulb.mesh = ball
	bulb.position = BULB
	bulb.material_override = _plain(null)
	_ours(bulb)
	add_child(bulb)
	glow = _soft(0.62, true)
	glow.position = BULB + Vector3(0, -0.02, 0.02)
	add_child(glow)
	# What it throws on the desk.
	pool = _soft(0.86, false)
	pool.name = "Pool"
	pool.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-0.13, TOP + 0.004, 0.30))
	add_child(pool)
	var words := ["1ST SIGNATURE", "TAKE THE FORM HERE"] if part == "one" else ["2ND SIGNATURE", "STAND BY TO WARM IT"]
	_sign(part, words, Vector3(0.20, 1.34, 0.012))
	if part == "two":
		_bar(GAUGE + Vector2(0.02, 0.02), GAUGE_AT, INK)
		gauge = _bar(GAUGE, GAUGE_AT + Vector3(0, 0, 0.002), LIT_WARMING.lerp(Color.WHITE, BULB_PALE))
	_pane(PANE_AT, false)
	if _behind(ctx.get("plan")):
		_pane(Vector3(PANE_AT.x, PANE_AT.y, -2.0 * Bay.FACE - PANE_AT.z), true)

## Whether there is floor to stand on behind the wall.
func _behind(plan: Variant) -> bool:
	if not plan is Floor.FloorPlan:
		return false
	var b := Basis(Vector3.UP, rotation.y) * Vector3(0, 0, -1.0)
	var cs := float((plan as Floor.FloorPlan).cell_size)
	return Floor.is_walkable(plan, 0 if _lower else 1, floori((position.x + b.x) / cs), floori((position.z + b.z) / cs))

func _build_form(rec: Dictionary) -> void:
	var body := _piece("form")
	add_child(body)
	paper = _quad(Vector2(0.198, 0.278), Vector3(0, 0.0106, 0.006))
	strip = _quad(STRIP, Vector3(0, 0.0114, STRIP_Z))
	strip.material_override = _plain(null)
	(strip.material_override as StandardMaterial3D).albedo_color = STRIP_WET
	notch = _quad(Vector2(0.005, STRIP.y + 0.014), Vector3(0, 0.0120, STRIP_Z))
	notch.material_override = _plain(null)
	(notch.material_override as StandardMaterial3D).albedo_color = RED
	dried = _quad(STRIP, Vector3(0, 0.0112, STRIP_Z))
	dried.material_override = _plain(hatched())
	(dried.material_override as StandardMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	dried.visible = false
	_written(rec)

## A plain bar on the wall.
func _bar(size: Vector2, at: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.position = at
	mi.material_override = _plain(null)
	(mi.material_override as StandardMaterial3D).albedo_color = col
	_ours(mi)
	add_child(mi)
	return mi

func _quad(size: Vector2, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at)
	_ours(mi)
	add_child(mi)
	return mi

func _written(rec: Dictionary) -> void:
	var filed := str(rec["state"]) == "filed"
	var bars: Array = [[3, 13, 56, 14, INK], [4, 14, 54, 12, STRIP_DRY], [5, 39, 52, 1, INK], [5, 54, 52, 1, INK]]
	var lines: Array = [["FORM 2", INK, 1, 3], ["1", INK, 1, 31, 5], ["2", INK, 1, 46, 5]]
	if Rules.signed(rec) or filed:
		lines.append(["SIGNED", RED, 1, 31, 18])
	if filed:
		lines.append(["SIGNED", RED, 1, 46, 18])
	Sheet._write(paper, 62, 86, lines, PAPER, bars)
	_readable(paper, 0.64)

# --- the pieces ------------------------------------------------------------------------------------------

func _ours(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _lower and part != "form":
		mi.layers = Level.LOWER_LAYER

func _piece(what: String) -> MeshInstance3D:
	var made: Array = Batch.model(DIR + what + ".glb")
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	mi.mesh = made[0]
	var m: ShaderMaterial
	if _level is Level and (_level as Level).has_meta(&"annex"):
		var v: RefCounted = (_level as Level).get_meta(&"annex")
		m = v.call("_shade", made[1], 0.36 * float(v.get_script().get_script_constant_map()["FLAT"]))
	else:
		m = Level.prop_material(Color.WHITE, made[1])
	mi.material_override = m
	if part != "form" and m.shader != null and (_level is Level) and (_level as Level).has_meta(&"annex"):
		_own.append(m)
	_ours(mi)
	return mi

func _plain(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	m.albedo_texture = tex
	return m

## A soft round light, facing the eye or lying: a picture, no light of the engine's.
func _soft(size: float, faces: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Glow"
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	var m := _plain(tex)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if faces:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mi.material_override = m
	_ours(mi)
	return mi

## With the stamp the old arrows to this place carry (client/former_marks_view.gd).
func _sign(which: String, words: Array, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sign"
	var q := QuadMesh.new()
	q.size = Vector2(0.62, 0.16)
	mi.mesh = q
	mi.position = at
	_ours(mi)
	add_child(mi)
	var bars := (Former.SIGNS[which] as Array).map(func(r: Rect2i) -> Array: return [r.position.x + 12, r.position.y + 8, r.size.x, r.size.y, RED])
	Sheet._write(mi, 124, 32, [[words[0], INK, 1, 5], [words[1], RED, 1, 18]], Color("#d8d1b8"), bars)
	_readable(mi, 0.72)

## What is written there, as bright in every corner of the floor and whole from afar.
func _readable(mi: MeshInstance3D, bright: float) -> void:
	var m := _plain((mi.material_override as ShaderMaterial).get_shader_parameter("tex"))
	m.albedo_color = Color(bright, bright, bright)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = m

static var _hatch: ImageTexture = null
static func hatched() -> ImageTexture:
	if _hatch != null:
		return _hatch
	var img := Image.create(54, 11, true, Image.FORMAT_RGBA8)
	for y in 11:
		for x in 54:
			img.set_pixel(x, y, INK if (x + y) % 6 < 2 else STRIP_DRY)
	img.generate_mipmaps()
	_hatch = ImageTexture.create_from_image(img)
	return _hatch

static var _wire: ImageTexture = null
## Frosted glass with a net of wire in it, in a steel frame.
static func wired() -> ImageTexture:
	if _wire != null:
		return _wire
	var w := 172
	var h := 108
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var edge := mini(mini(x, w - 1 - x), mini(y, h - 1 - y))
			# The frost: a coarse grain and a fine one.
			var c := 0.86 + 0.07 * sin(x * 0.9 + sin(y * 0.7) * 1.7) * sin(y * 1.1 + sin(x * 0.4)) + 0.05 * sin(x * 0.21 + 1.3 * sin(y * 0.17)) * sin(y * 0.27)
			# The wire, with the glint of the glass closed round it on its upper side.
			if (x + y) % 18 < 2 or posmod(x - y, 18) < 2:
				c *= 0.36
			elif (x + y) % 18 == 17 or posmod(x - y, 18) == 2:
				c = minf(c * 1.16, 1.0)
			# Years of dirt where no cloth gets, thickest in the corners and along the foot.
			var side := float(mini(x, w - 1 - x) - 7)
			var up := float(mini(y, (h - 1 - y) * 2 / 3) - 7)
			var clean := clampf(side / 13.0, 0.0, 1.0) * clampf(up / 11.0, 0.0, 1.0)
			clean = clampf(clean + 0.13 * sin(x * 0.53) * sin(y * 0.47 + x * 0.11), 0.0, 1.0)
			c *= lerpf(0.55, 1.0, sqrt(clean))
			var col := Color(c, c, c).lerp(Color(c, c * 0.93, c * 0.78), 1.0 - clean)
			# The steel round it: a lit upper edge, a dark seam at the glass.
			if edge < 7:
				c = 0.20 + 0.03 * float(edge)
				if edge == 6:
					c = 0.07
				col = Color(c, c, c)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_wire = ImageTexture.create_from_image(img)
	return _wire

func _pane(at: Vector3, turned: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Pane%d" % panes.size()
	var q := QuadMesh.new()
	q.size = PANE
	mi.mesh = q
	mi.position = at
	mi.rotation.y = PI if turned else 0.0
	mi.material_override = _plain(wired())
	_ours(mi)
	add_child(mi)
	panes.append(mi)

## The even light's shade under it, as the furniture has (client/annex_shade.gd).
func _shade_floor(rec: Dictionary) -> void:
	if not _level is Level or not (_level as Level).has_meta(&"annex"):
		return
	var shade: RefCounted = ((_level as Level).get_meta(&"annex") as RefCounted).get("shade")
	if shade == null:
		return
	var size := Vector2(0.60, 0.40) if part == "blot" else Vector2(1.20, 0.62)
	var xf := Transform3D(Basis(Vector3.UP, float(rec["yaw"])), Vector3(float(rec["x"]), 0.0, float(rec["z"])))
	var box := (xf * AABB(Vector3(-size.x * 0.5, 0.0, 0.0), Vector3(size.x, 0.1, size.y))).abs()
	shade.call("stand", _level, int(rec["level"]), Rect2i(roundi(box.position.x * 100.0), roundi(box.position.z * 100.0), roundi(box.size.x * 100.0), roundi(box.size.z * 100.0)))

## What hangs where this stands, or behind it where the pane is, comes down (client/dangers/breakers_view.gd).
func _clear_wall(rec: Dictionary) -> void:
	if not _level is Level:
		return
	var xf := Transform3D(Basis(Vector3.UP, float(rec["yaw"])), Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])))
	var half := Rules.BLOT_HALF if part == "blot" else Rules.DESK_HALF
	var zones: Array[AABB] = [(xf * AABB(Vector3(-half, 0.0, -0.03), Vector3(half * 2.0, 2.1, 0.7))).abs()]
	if panes.size() > 1:
		zones.append((xf * AABB(Vector3(-0.45, 1.45, -0.34), Vector3(0.9, 0.62, 0.3))).abs())
	for z in zones:
		Breakers.take_down(_level, int(rec["level"]), Breakers.hung_in(_level, int(rec["level"]), z))

# --- as it goes --------------------------------------------------------------------------------------------

func changed(rec: Dictionary, before: Dictionary, _ht: float) -> void:
	if part == "form" and (before.get("state") != rec["state"] or before.get("n") != rec["n"]):
		_written(rec)

func event(e: Dictionary, ht: float) -> void:
	if str(e.get("type", "")) != "dangerCue":
		return
	var at := Vector3(float(e["x"]), float(e["y"]) + 0.9, float(e["z"]))
	match str(e["cue"]):
		"stamp":
			_fall("one", ht)
			play_cue(SND_STAMP, at, &"effect")
		"filed":
			_fall("two", ht)
			play_cue(SND_STAMP, at, &"effect")
			play_cue(SND_DING, at, &"effect")
		"wet":
			play_cue(SND_PAPER, at, &"item").pitch_scale = 0.8
		"take":
			play_cue(SND_PAPER, at, &"item")
		"drop":
			play_cue(SND_DROP, at, &"item")
		"on":
			play_cue(SND_TICK, at, &"effect")
		"warm":
			play_cue(SND_DING, at, &"effect")
		"off":
			play_cue(SND_OUT, at, &"effect")

## The stamp at desk `which` comes down.
func _fall(which: String, ht: float) -> void:
	for v: Node in (base.get("_views") as Dictionary).values():
		if v.get_script() == get_script() and v.get("part") == which:
			v.set("fell_at", ht)

## How far the lamp of a desk is up at host time `ht`: only by the desk's own state.
static func lamp_of(rec: Dictionary, ht: float) -> float:
	match str(rec["state"]):
		"one", "warm":
			return 1.0
		"warming":
			return lerpf(WARMING_LEAST, WARMING_MOST, warmth_of(rec, ht))
	return 0.0

## How warm desk 2 is, 0 to 1.
static func warmth_of(rec: Dictionary, ht: float) -> float:
	return 1.0 - clampf(Rules.warm_left(rec, ht) / maxf(0.1, float((rec["n"] as Array)[0])), 0.0, 1.0)

## The stamp's head: how far down (0 to 1) `t` seconds after it was let go.
static func fall_of(t: float) -> float:
	if t < 0.0 or t > 0.5:
		return 0.0
	return clampf(t / 0.07, 0.0, 1.0) if t < 0.22 else 1.0 - smoothstep(0.22, 0.5, t)

func frame(rec: Dictionary, ht: float, _delta: float) -> void:
	if part == "form":
		_place_form(rec, ht)
	elif head != null:
		head.position.y = HEAD.y - HEAD_FALLS * fall_of(ht - fell_at)
		if gauge != null:
			var full := warmth_of(rec, ht)
			gauge.visible = full > 0.0
			gauge.scale.x = maxf(full, 0.001)
			gauge.position.x = GAUGE_AT.x - GAUGE.x * 0.5 * (1.0 - full)
			gauge.scale.y = 1.0 if str(rec["state"]) == "warm" else GAUGE_THIN
		var up := lamp_of(rec, ht)
		var state := str(rec["state"])
		if up != lamp_up or lit_state != state:
			lit_state = state
			lamp_up = up
			var lit := lit_of(state)
			var burn := burn_of(state, up)
			var pale := lit.lerp(Color.WHITE, BULB_PALE)
			if gauge != null:
				(gauge.material_override as StandardMaterial3D).albedo_color = pale
			(bulb.material_override as StandardMaterial3D).albedo_color = LAMP_OFF.lerp(pale * 1.5, burn)
			for mi: MeshInstance3D in [glow, pool]:
				mi.visible = up > 0.0
				(mi.material_override as StandardMaterial3D).albedo_color = Color(pale, burn * (0.85 if mi == glow else 0.5))
			pool.scale = Vector3.ONE * (1.0 if up >= 1.0 else remap(up, WARMING_LEAST, WARMING_MOST, POOL_FROM, POOL_TO))
			_shine(burn if up > 0.0 else 0.0, lit)
			for p in panes:
				(p.material_override as StandardMaterial3D).albedo_color = GLASS.lerp(lit.lerp(Color.WHITE, GLASS_PALE) * 1.15, burn)

## The colour of a lamp and how brightly it burns: by the host's own word for the desk, never by a clock of this screen.
static func lit_of(state: String) -> Color:
	return LIT_WARM if state == "warm" else (LIT_WARMING if state == "warming" else LIT_IDLE)

static func burn_of(state: String, up: float) -> float:
	return IDLE_COLD if state == "cold" else (IDLE_ONE if state == "one" else up)

## The lamp on what stands under it: this desk's own pieces and the wall it is against, whose far face it does not reach.
func _shine(burn: float, lit: Color) -> void:
	if _own.is_empty():
		return
	var v: RefCounted = (_level as Level).get_meta(&"annex")
	var which := 0 if part == "one" else 1
	var at := transform * BULB
	var mats: Array[ShaderMaterial] = _own.duplicate()
	mats.append(v.get("mat_wall"))
	for m in mats:
		var lamps: Variant = m.get_shader_parameter("desk_lamp")
		var now := PackedVector4Array([Vector4.ZERO, Vector4.ZERO]) if lamps == null else PackedVector4Array(lamps)
		now[which] = Vector4(at.x, at.y, at.z, burn * THROW)
		m.set_shader_parameter("desk_lamp", now)
		var outs: Variant = m.get_shader_parameter("desk_out")
		var out := PackedVector3Array([Vector3.ZERO, Vector3.ZERO]) if outs == null else PackedVector3Array(outs)
		out[which] = Vector3(transform.basis.z.x, transform.basis.z.z, BULB.z + Bay.FACE)
		m.set_shader_parameter("desk_out", out)
		# Each desk has its own: one may be warm while the other is not.
		var tints: Variant = m.get_shader_parameter("desk_tint")
		var tint := PackedVector3Array([Vector3.ZERO, Vector3.ZERO]) if tints == null else PackedVector3Array(tints)
		var c := lit.srgb_to_linear()
		tint[which] = Vector3(c.r, c.g, c.b)
		m.set_shader_parameter("desk_tint", tint)
		m.set_shader_parameter("desk_reach", THROW_REACH)

## The form where the host has it: in its tray, on the floor, filed on desk TWO, or in the hands that carry it.
func _place_form(rec: Dictionary, ht: float) -> void:
	wet = clampf(Rules.wet_left(rec, ht) / maxf(0.1, float((rec["n"] as Array)[Rules.TOTAL])), 0.0, 1.0)
	if str(rec["state"]) == "filed":
		wet = 0.0
	strip.visible = wet > 0.0
	strip.scale.x = maxf(wet, 0.001)
	strip.position.x = -STRIP.x * 0.5 * (1.0 - wet)
	var two: Dictionary = Rules.parts_of((base.get("block") as Dictionary).get("r", [])).get("two", {}) if base != null else {}
	var need := clampf((float((two["n"] as Array)[0]) + TO_PRESS) / maxf(0.1, float((rec["n"] as Array)[Rules.TOTAL])), 0.0, 1.0) if not two.is_empty() else 0.0
	dried.visible = Rules.signed(rec) and wet <= 0.0 and str(rec["state"]) != "filed"
	notch.visible = Rules.signed(rec) and str(rec["state"]) != "filed" and need > 0.0
	notch.position.x = STRIP.x * (need - 0.5)
	(strip.material_override as StandardMaterial3D).albedo_color = STRIP_WET if two.is_empty() or ink_lasts(two, rec, ht) else STRIP_SHORT
	held_by = ""
	visible = true
	scale = Vector3.ONE
	var turn := Basis(Vector3.UP, float(rec["yaw"]))
	var at := Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))
	match str(rec["state"]):
		"tray":
			global_transform = Transform3D(turn, at + Vector3(0, TOP + 0.014, 0))
		"filed":
			global_transform = Transform3D(turn, at + turn * Vector3(-0.14, TOP, 0.42))
		"lying":
			global_transform = Transform3D(Basis(Vector3.UP, 0.7), at + Vector3(0, 0.012, 0))
		"carried":
			_in_hands(rec)

func _in_hands(rec: Dictionary) -> void:
	var me := str(base.get("me")) if base != null else ""
	if Rules.carried_by(rec, me):
		held_by = me
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		visible = cam != null
		if cam != null:
			# Its face to the eye, tipped back a little.
			global_transform = cam.global_transform * Transform3D(Basis(Vector3.UP, 0.22) * Basis(Vector3.RIGHT, deg_to_rad(68.0)).scaled(Vector3.ONE * HAND_SCALE), IN_HAND)
		return
	visible = false
	var figures: Dictionary = base.get("figures") if base != null else {}
	for id: String in figures:
		if Rules.carried_by(rec, id) and figures[id].get("view") is Node3D and (figures[id]["view"] as Node3D).visible:
			held_by = id
			visible = true
			global_transform = (figures[id]["view"] as Node3D).global_transform.orthonormalized() * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(38.0)), HELD_OUT)

# --- the aim -------------------------------------------------------------------------------------------------

func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var got := _press(rec, look)
	if part == "two" and got != [STAMP, Rules.TWO]:
		_stamps = false
	if got.is_empty():
		_hand_on = -1.0
	return got

func _press(rec: Dictionary, look: Dictionary) -> Array:
	if look.is_empty() or int(look["level"]) != int(rec["level"]):
		return []
	var form: Dictionary = Rules.parts_of((base.get("block") as Dictionary).get("r", [])).get("form", {})
	if part == "two" and _stamping(rec, form, look):
		return [STAMP, Rules.TWO]
	if part == "two" and not form.is_empty() and _waits(rec, form) and Rules.looked_at(rec, look["at"], float(look["yaw"]), float(look["pitch"])):
		return [_wait_words(rec, form), Rules.TWO]
	if not _offered(rec, form) or not Rules.looked_at(rec, look["at"], float(look["yaw"]), float(look["pitch"])) \
			or walled_off(Rules.aim_point(rec) + Vector3(0, 0.3, 0), look["at"], false):
		return []
	match part:
		"one":
			return [TAKE_FIRST if str(form["state"]) == "tray" else STAMP_AGAIN, Rules.ONE]
		"two":
			return [STAMP, Rules.TWO]
		"blot":
			return [WET, Rules.BLOT]
	return [TAKE, Rules.FORM]

## The host takes a stamp whose ink is wet as it is asked, or was Rules.LATE before; from then on the ink may dry under the hand
## (Rules may_work). So the ink is asked about here once, for the moment the host has the ask, and not again.
func asked_of(rec: Dictionary) -> String:
	if part != "two":
		return ""
	var form: Dictionary = Rules.parts_of((base.get("block") as Dictionary).get("r", [])).get("form", {})
	_stamps = _in_time(rec, form)
	return STAMP if _stamps else ""

## Whether an ask of now is still good when the host has it.
func _in_time(rec: Dictionary, form: Dictionary) -> bool:
	return Rules.offered(rec, form, str(base.get("me")), float(base.get("ht")) + float(base.get("to_host")), Rules.LATE)

## What the thing offers as this screen has it; at desk 2, over a line slower than the host's allowance, no longer than an ask is in time.
func _offered(rec: Dictionary, form: Dictionary) -> bool:
	return Rules.offered(rec, form, str(base.get("me")), float(base.get("ht"))) and (part != "two" or _in_time(rec, form))

## Whether that stamp goes on: F still down, the form in this player's hands, the desk warm, and they stand and face as the host asks
## of a hand that is on it.
func _stamping(rec: Dictionary, form: Dictionary, look: Dictionary) -> bool:
	_stamps = _stamps and bool(base.call("f_is_on", rec_id, Rules.TWO)) and str(rec["state"]) == "warm" and Rules.carried_by(form, str(base.get("me"))) \
			and _in_hand(rec, look["at"], float(look["yaw"])) and not walled_off(Rules.aim_point(rec) + Vector3(0, 0.3, 0), look["at"], false)
	return _stamps

## Near enough and facing it enough for a hand that is on it: wider than for the prompt, as the host has it (Rules may_work).
static func _in_hand(rec: Dictionary, eye: Vector3, yaw: float) -> bool:
	var d := Rules.aim_point(rec) - eye
	return Rules._placed(rec, eye, Rules.REACH_SLACK) and (Vector2(d.x, d.z).length() <= 0.5 or absf(angle_difference(yaw, atan2(-d.x, -d.z))) <= deg_to_rad(HAND_VIEW))

## Whether this player stands at desk 2 with a form it does not take yet.
func _waits(rec: Dictionary, form: Dictionary) -> bool:
	return Rules.carried_by(form, str(base.get("me"))) and Rules.signed(form) and not _offered(rec, form)

## What stands there then; said at once, so nobody waits to find out.
func _wait_words(rec: Dictionary, form: Dictionary) -> String:
	return WARMING if ink_lasts(rec, form, float(base.get("ht"))) else FIND

## Whether whoever waits at desk 2 can still stamp there: the ink is wet for TO_PRESS after the desk is warm, by the host's own two
## times and without its allowance for a slow line (Rules.LATE). In a warming neither time moves, so the answer stays as it is
## until the desk is warm; before one it counts from now.
static func ink_lasts(two: Dictionary, form: Dictionary, ht: float) -> bool:
	if not Rules.signed(form):
		return false
	if str(two["state"]) == "warm":
		return Rules.wet_left(form, ht) > 0.0
	var from := float(two["since"]) if str(two["state"]) == "warming" else ht
	return float((form["n"] as Array)[Rules.DRY_AT]) - from - float((two["n"] as Array)[0]) >= TO_PRESS

func bar_from_press() -> bool:
	return true

func press_fill_of(rec: Dictionary, holding: bool) -> float:
	if part == "form":
		return -1.0
	if part == "two":
		var form: Dictionary = Rules.parts_of((base.get("block") as Dictionary).get("r", [])).get("form", {})
		if form.is_empty() or not _stamps and _waits(rec, form):
			_hand_on = -1.0
			return warmth_of(rec, float(base.get("ht")))
	var ht := float(base.get("ht"))
	if not holding:
		_hand_on = -1.0
		return 0.0
	if _hand_on < 0.0:
		_hand_on = ht
	return clampf((ht - _hand_on) / (host_number(Rules.S_WET, Rules.WET) if part == "blot" else host_number(Rules.S_STAMP, Rules.STAMP)), 0.0, 1.0)
