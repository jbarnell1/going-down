# THE PAYROLL on screen (G2; sim/recreation/payroll.gd is its rules). A company wages counter in the prison's cream and
# grey-green: a squat steel cabinet with three drums behind a glass window, a worn brass lever on its right side, three
# stake buttons (the stake in play stays pressed in), a coin tray, a result card over the window that says in words
# what the last pull came to (so a win never rests on colour alone), a lamp on top that glows steadily while a pull is
# in the air, and the company's stencil. Its odds are on the bay's one plate, printed by the base
# (client/prison_view.gd print_plate); the cabinet stands to the left of the bay's middle (as the player faces it) and
# keeps clear of that plate. Every screen draws the same drums from the host's block: the drums turn only for a pull the
# host has already decided (its row carries `line` and the three stops `n`), and each drum's angle is a pure function
# of the host clock, so every screen is at the same moment and a late screen simply joins the turn where it is (or,
# past the reveal, shows the drums at rest). The drums stop left to right, the third on the reveal: each comes to rest
# exactly on its drawn stop, with the strip's true neighbours above and below (Payroll.window).
extends "res://client/recreation/machine_view.gd"

const Payroll = preload("res://sim/recreation/payroll.gd")
const Prison = preload("res://sim/prison.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const SND := "res://assets/sfx/recreation/payroll/"
const TELLER_DING := "res://assets/sfx/prison/teller_ding.ogg"

# --- The cabinet (metres, in the view's frame: the origin on the floor at the bay's back wall, -Z into the room).
## The cabinet's middle (x) and width: from just inside the plate's keep-clear line (x -0.4) towards the bay's left.
const CAB_X := 0.42
const CAB_W := 1.5
## The paint line: grey-green below, cream above.
const PAINT_Y := 0.45
const CAB_H := 2.3
const CAB_BACK_Z := -0.7
const CAB_FRONT_Z := -1.4
## The drums: radius, width, height of their axle, their x, and how far behind the front their axle sits.
const DRUM_R := 0.18
const DRUM_W := 0.28
const DRUM_Y := 1.12
const DRUM_X: Array[float] = [CAB_X - 0.34, CAB_X, CAB_X + 0.34]
const DRUM_Z := CAB_FRONT_Z + 0.24
## The drum window's size.
const WIN_W := 1.06
const WIN_H := 0.34
## The result card over the window: its middle's height, width, and the characters a row holds.
const CARD_Y := 1.66
const CARD_W := 0.98
const CARD_CHARS := 13
## The reading rule (tests/test_rec_payroll.gd): the game draws its 3D view at the tape's 480 x 270 with a vertical
## field of view of 70 degrees (client/main.gd VFOV, tape.gdshader src_size), so a thing h metres tall at d metres
## covers h / d * (270 / (2 tan 35 degrees)) rows of the tape. From the staking spot (PrisonView.rec_stake_spot, at eye
## height) a drum's pictogram (16 font pixels) covers at least ICON_PX rows and a capital of the result card at least
## READ_PX (one tape row per row of the 5 x 7 font).
const TAPE_ROWS := 270.0
const VFOV_DEG := 70.0
const ICON_PX := 12.0
const READ_PX := 7.0
## The drums' turn: their speed (rad/s) and the last stretch over which each slows to its stop (s).
const OMEGA := 15.0
const SLOW := 0.35
## The lever's pull: down over PULL_DOWN s, back by PULL_BACK s, through PULL_ANGLE rad, from its rest tilted
## LEVER_TILT rad towards the player. G2F (the style judge): PULL_DOWN matches lever.wav, whose spring's thunk lands
## about 0.37 s in, so the arm reaches the bottom on the thunk.
const PULL_DOWN := 0.38
const PULL_BACK := 0.85
const PULL_ANGLE := 1.05
const LEVER_TILT := 0.35
## The lever's pivot: on the cabinet's side (the player's left), just behind the front, so the arm and the knob stand
## in front of the face and are seen from the staking spot (tests/test_rec_payroll.gd, the line of sight).
const LEVER_X := CAB_X + CAB_W * 0.5 + 0.08
const LEVER_Y := 1.1
const LEVER_Z := CAB_FRONT_Z + 0.06
const LEVER_LEN := 0.52
## G2F (the mechanics judge): an idle machine rests on stops that pay nothing (lift, tape, keys) until the bay has a
## pull; never on the top line nobody drew.
const IDLE_REST: Array = [1, 1, 1]
## G2F: the card goes back to its idle words this long after a result lands (rec.keep_shown's default).
const CARD_HOLD := 6.0
## G2F: the card's glow from within: idle, and the steadier, warmer glow while a pay is shown.
const CARD_EMIT := 0.35
const CARD_EMIT_PAY := 0.9
## G2F: a pay of at least this many for 1 plays the bigger pay sound (big.wav); the top line has its own.
const BIG_PAY := 6
## G2F: the drums' clatter drops this much (dB) at each drum's stop, so the stops read left to right.
const SPIN_STEP_DB := -3.0
## G2F: a new pull's drums turn from where they rested: the difference is taken out over this long (s) from the
## pull, long before any drum slows to its stop, so nothing snaps in one frame and every stop is still exact.
const BLEND := 0.4

# The prison's colours (client/prison_view.gd): cream above the paint line, grey-green below, steel, worn brass.
const CREAM := Color(0.83, 0.79, 0.64)
const GREEN := Color(0.33, 0.42, 0.37)
const STEEL := Color(0.44, 0.48, 0.49)
const STEEL_DARK := Color(0.22, 0.25, 0.26)
const BRASS := Color(0.72, 0.56, 0.28)
const BRASS_EDGE := Color(0.42, 0.3, 0.13)
const GLASS_INK := Color(0.1, 0.13, 0.11)
const PRINT := Color(0.9, 0.87, 0.74)
const FACE := Color(0.88, 0.85, 0.74)
const INK := Color(0.14, 0.15, 0.13)
const STAMP_INK := Color(0.55, 0.12, 0.08)

## The pictograms, 16 x 16, "#" inked. The company's own: the lift, the tape, the mask, the bell, the keys, the stamp.
const ICONS := {
	"lift": [
		".......##.......", "......####......", ".....######.....", "................",
		".##############.", ".#.....##.....#.", ".#.....##.....#.", ".#.....##.....#.",
		".#.....##.....#.", ".#.....##.....#.", ".#.....##.....#.", ".#.....##.....#.",
		".#.....##.....#.", ".#.....##.....#.", ".##############.", "................"],
	"tape": [
		"................", "................", "................", ".##############.",
		".#............#.", ".#.###....###.#.", ".#.#.#....#.#.#.", ".#.###....###.#.",
		".#............#.", ".#...######...#.", ".#...#....#...#.", ".##############.",
		"................", "................", "................", "................"],
	"mask": [
		"................", "....########....", "...##########...", "..############..",
		"..##..####..##..", "..#....##....#..", "..##..####..##..", "..############..",
		"..############..", "...##########...", "...####..####...", "....###..###....",
		".....######.....", "......####......", "................", "................"],
	"bell": [
		".......##.......", "......####......", ".....######.....", "....########....",
		"....########....", "....########....", "....########....", "...##########...",
		"...##########...", "..############..", ".##############.", ".##############.",
		"................", ".......##.......", "......####......", "................"],
	"keys": [
		"................", "..####..........", ".##..##.........", ".#....#.........",
		".#....#########.", ".#....#########.", ".##..##.....#.#.", "..####......#.#.",
		"................", "..####..........", ".##..##.........", ".#....#########.",
		".#....#########.", ".##..##....#.##.", "..####.....#....", "................"],
	"stamp": [
		"......####......", ".....######.....", ".....######.....", "......####......",
		".......##.......", ".......##.......", "......####......", "..############..",
		"..############..", ".##############.", ".##############.", "................",
		"..############..", "..############..", "................", "................"],
}

var cfg: Dictionary = {}
var stakes: Array = [5, 10, 20]
## RC1 (percentage stakes, the build's ctx "pct"): the stake buttons are painted blank and none is ever pressed in, since
## the stakes are shares of the allowance, not the plate's printed three. Their faces, kept apart from `buttons`.
var blank_buttons: Array[MeshInstance3D] = []
## The drums (rotation.x is the turn) and each one's faces (MeshInstance3D, meta "sym" and "k": its stop).
var drums: Array[Node3D] = []
var faces: Array = []
var lever: Node3D
var buttons: Array[MeshInstance3D] = []
var tray_coins: Array[MeshInstance3D] = []
var reel_light: OmniLight3D
## The result card over the window and the two rows it shows now; card_glyph_m is one capital's height on it.
var card: MeshInstance3D
var card_rows: Array[String] = []
var card_glyph_m := 0.0
## The lamp on top: lit (a steady glow, never a flash) while a pull is in the air.
var duty_lamp: MeshInstance3D
var duty_lit := false
## The stops the drums last came to rest on (the bay's record until a pull lands on this screen; IDLE_REST before any).
var rest: Array = IDLE_REST.duplicate()
## G2F: the stake the player at this bay has picked (RecView: 0 for none): its button stands pressed in.
var picked := 0
## G2F: per pull id, [host time first seen, the three drums' offsets] for the turn's start (BLEND).
var _blend := {}
var card_emit := CARD_EMIT
## This frame: the decided row the drums follow ([] for none), and whether each drum is turning.
var active: Array = []
var turning: Array[bool] = [false, false, false]
var _ht := 0.0
var _heard := {}
var _spin_loop: AudioStreamPlayer3D = null
var _streams := {}
var _rest_from_bay := false
var _lamp_on: Material
var _lamp_off: Material

func build(bay_rec: Array, ctx: Dictionary) -> void:
	cfg = ctx.get("cfg", {})
	stakes = (ctx.get("plate", {}) as Dictionary).get("stakes", [5, 10, 20])
	var blank := bool(ctx.get("pct", false))
	if blank:
		stakes = []
	if bay_rec.size() > 4 and (bay_rec[4] as Array).size() == Payroll.REELS:
		rest = (bay_rec[4] as Array).duplicate()
		_rest_from_bay = true
	_build_cabinet()
	_build_drums()
	_build_lever()
	_build_buttons(3 if blank else 0)
	_build_tray()
	_build_card()
	_build_stencil()
	for s: String in ["lever", "spin", "stop", "pay", "big", "top", "nothing"]:
		var path := SND + s + ".wav"
		if ResourceLoader.exists(path):
			_streams[s] = load(path)
	if ResourceLoader.exists(TELLER_DING):
		_streams["ding"] = load(TELLER_DING)
	_set_drums(rest)
	_set_card(IDLE_CARD)

## The idle card's words.
## TEXT2: one word (the machine's name is stencilled above it).
const IDLE_CARD: Array[String] = ["OPEN"]

# --- Building ------------------------------------------------------------------------------------

func _box(mat: Material, centre: Vector3, size: Vector3, name_ := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if name_ != "":
		mi.name = name_
	add_child(mi)
	return mi

## A flat picture facing the player (-Z), its texture drawn nearest (the game's pixel look).
func _picture(img: Image, centre: Vector3, size: Vector2, emit: float, parent: Node3D = null) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	img.generate_mipmaps()
	mi.material_override = Level.prop_material(Color.WHITE, ImageTexture.create_from_image(img), false, 0.0, emit)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = centre
	mi.rotation = Vector3(0, PI, 0)
	(parent if parent != null else self).add_child(mi)
	return mi

func _build_cabinet() -> void:
	var cream := Level.prop_material(CREAM)
	var green := Level.prop_material(GREEN)
	var steel := Level.prop_material(STEEL)
	var dark := Level.prop_material(STEEL_DARK)
	var mid_z := (CAB_BACK_Z + CAB_FRONT_Z) * 0.5
	var depth := CAB_BACK_Z - CAB_FRONT_Z
	# A plinth, the grey-green lower body to the paint line, the cream upper body, a steel cap.
	_box(dark, Vector3(CAB_X, 0.05, mid_z), Vector3(CAB_W + 0.04, 0.1, depth + 0.04), "Plinth")
	_box(green, Vector3(CAB_X, (0.1 + PAINT_Y) * 0.5, mid_z), Vector3(CAB_W, PAINT_Y - 0.1, depth), "Body")
	# The cream head: solid behind the drums, and in front of them a shell round the window, so the drums are seen.
	var shell_z := DRUM_Z + DRUM_R + 0.02
	_box(cream, Vector3(CAB_X, (PAINT_Y + CAB_H) * 0.5, (CAB_BACK_Z + shell_z) * 0.5), Vector3(CAB_W, CAB_H - PAINT_Y, CAB_BACK_Z - shell_z), "Head")
	var sd := shell_z - CAB_FRONT_Z
	var sz := (shell_z + CAB_FRONT_Z) * 0.5
	var w_lo := DRUM_Y - WIN_H * 0.5
	var w_hi := DRUM_Y + WIN_H * 0.5
	var side_w := (CAB_W - WIN_W) * 0.5
	_box(cream, Vector3(CAB_X, (PAINT_Y + w_lo) * 0.5, sz), Vector3(CAB_W, w_lo - PAINT_Y, sd), "HeadBelow")
	_box(cream, Vector3(CAB_X, (w_hi + CAB_H) * 0.5, sz), Vector3(CAB_W, CAB_H - w_hi, sd), "HeadAbove")
	for sx: float in [-1.0, 1.0]:
		_box(cream, Vector3(CAB_X + sx * (WIN_W + side_w) * 0.5, DRUM_Y, sz), Vector3(side_w, WIN_H, sd), "HeadSide")
	# The window's floor and ceiling inside, dark steel: the drums are what is lit in there.
	for y: float in [w_lo + 0.006, w_hi - 0.006]:
		_box(dark, Vector3(CAB_X, y, sz), Vector3(WIN_W, 0.012, sd), "WindowLining")
	_box(dark, Vector3(CAB_X, PAINT_Y, CAB_FRONT_Z - 0.006), Vector3(CAB_W + 0.01, 0.04, 0.02))
	_box(steel, Vector3(CAB_X, CAB_H + 0.02, mid_z), Vector3(CAB_W + 0.04, 0.04, depth + 0.04), "Cap")
	# The drum window: a dark recess behind a steel frame, a glass pane, and the pay line's two pointers.
	var fz := CAB_FRONT_Z - 0.012
	_box(Level.prop_material(Color(0.06, 0.07, 0.07)), Vector3(CAB_X, DRUM_Y, DRUM_Z + DRUM_R + 0.01), Vector3(WIN_W, WIN_H, 0.02))
	for e: Array in [[0.0, DRUM_Y + WIN_H * 0.5 + 0.03, WIN_W + 0.12, 0.06], [0.0, DRUM_Y - WIN_H * 0.5 - 0.03, WIN_W + 0.12, 0.06],
			[-WIN_W * 0.5 - 0.03, DRUM_Y, 0.06, WIN_H], [WIN_W * 0.5 + 0.03, DRUM_Y, 0.06, WIN_H]]:
		_box(steel, Vector3(CAB_X + float(e[0]), float(e[1]), fz), Vector3(float(e[2]), float(e[3]), 0.024))
	# The window's sides run back to the drums, so the recess reads as a box in the cabinet and not a hole.
	for sx: float in [-1.0, 1.0]:
		_box(dark, Vector3(CAB_X + sx * WIN_W * 0.5, DRUM_Y, (CAB_FRONT_Z + DRUM_Z) * 0.5), Vector3(0.02, WIN_H, DRUM_Z - CAB_FRONT_Z))
	for i in 2:
		var x := (DRUM_X[i] + DRUM_X[i + 1]) * 0.5
		_box(dark, Vector3(x, DRUM_Y, DRUM_Z - DRUM_R + 0.02), Vector3(0.03, WIN_H, DRUM_R * 1.6))
	# G2F (the UX judge): which row counts is plain: the rows above and below the pay line are shaded, a thin red rule
	# runs across the glass on the line, and a red pointer 4 cm tall stands at each end of it.
	var ptr := Level.prop_material(STAMP_INK)
	var face_h := 2.0 * DRUM_R * tan(PI / 8.0)
	var shade := StandardMaterial3D.new()
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.albedo_color = Color(0.02, 0.03, 0.03, 0.62)
	var band := (WIN_H - face_h) * 0.5
	for sy: float in [-1.0, 1.0]:
		var sm := MeshInstance3D.new()
		var sq := QuadMesh.new()
		sq.size = Vector2(WIN_W, band)
		sm.mesh = sq
		sm.material_override = shade
		sm.position = Vector3(CAB_X, DRUM_Y + sy * (face_h * 0.5 + band * 0.5), CAB_FRONT_Z + 0.01)
		sm.rotation = Vector3(0, PI, 0)
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.name = "RowShadeUp" if sy > 0.0 else "RowShadeDown"
		add_child(sm)
	_box(ptr, Vector3(CAB_X, DRUM_Y, CAB_FRONT_Z - 0.006), Vector3(WIN_W, 0.008, 0.002), "PayLineRule")
	for sx: float in [-1.0, 1.0]:
		var tri := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.04, 0.05, 0.012)
		tri.mesh = pm
		tri.material_override = ptr
		tri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The prism's point aims at the window: turned a quarter so it lies across, pointing in.
		tri.rotation = Vector3(0, 0, sx * PI * 0.5)
		tri.position = Vector3(CAB_X + sx * (WIN_W * 0.5 + 0.035), DRUM_Y, fz - 0.016)
		tri.name = "PayLinePointerLeft" if sx < 0.0 else "PayLinePointerRight"
		add_child(tri)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.75, 0.85, 0.82, 0.08)
	glass.roughness = 0.15
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var pane := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(WIN_W, WIN_H)
	pane.mesh = q
	pane.material_override = glass
	pane.position = Vector3(CAB_X, DRUM_Y, CAB_FRONT_Z - 0.004)
	pane.rotation = Vector3(0, PI, 0)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pane)
	# One small warm lamp behind the window so the drums read in the bay (no shadow).
	reel_light = OmniLight3D.new()
	reel_light.light_color = Color(1.0, 0.93, 0.78)
	reel_light.light_energy = 0.55
	reel_light.omni_range = 0.85
	reel_light.shadow_enabled = false
	reel_light.position = Vector3(CAB_X, DRUM_Y + 0.15, DRUM_Z - DRUM_R - 0.05)
	add_child(reel_light)
	# Screw heads on the case: a fitted steel case, not a casino front.
	for sx: float in [-0.66, 0.66]:
		for sy: float in [0.2, 0.62, 2.2]:
			_box(dark, Vector3(CAB_X + sx, sy, CAB_FRONT_Z - 0.004), Vector3(0.025, 0.025, 0.008))
	# The duty lamp on the cap: a caged steel lamp, warm and steady while a pull is in the air.
	_lamp_off = Level.prop_material(Color(0.32, 0.26, 0.16))
	_lamp_on = Level.prop_material(Color(1.0, 0.72, 0.32), null, false, 0.0, 1.4)
	_box(dark, Vector3(CAB_X, CAB_H + 0.06, CAB_FRONT_Z + 0.2), Vector3(0.18, 0.04, 0.14))
	duty_lamp = _box(_lamp_off, Vector3(CAB_X, CAB_H + 0.12, CAB_FRONT_Z + 0.2), Vector3(0.12, 0.08, 0.08), "DutyLamp")
	for k: float in [-0.04, 0.0, 0.04]:
		_box(dark, Vector3(CAB_X + k, CAB_H + 0.12, CAB_FRONT_Z + 0.155), Vector3(0.008, 0.1, 0.008))

func _icon_image(sym: String) -> Image:
	var img := Image.create(32, 18, false, Image.FORMAT_RGBA8)
	img.fill(FACE)
	var rows: Array = ICONS.get(sym, [])
	var ink := STAMP_INK if sym == "stamp" else INK
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				img.set_pixel(8 + x, 1 + y, ink)
	# The drum's seams between faces.
	for x in 32:
		img.set_pixel(x, 0, FACE.darkened(0.25))
	return img

func _build_drums() -> void:
	var st := Payroll.strips(cfg)
	var textures := {}
	for sym: String in ICONS:
		var img := _icon_image(sym)
		img.generate_mipmaps()
		textures[sym] = ImageTexture.create_from_image(img)
	var rim := Level.prop_material(STEEL_DARK)
	for i in Payroll.REELS:
		var strip: Array = st[i] if i < st.size() else []
		var drum := Node3D.new()
		drum.name = "Drum%d" % (i + 1)
		drum.position = Vector3(DRUM_X[i], DRUM_Y, DRUM_Z)
		add_child(drum)
		drums.append(drum)
		var list: Array = []
		var count := maxi(1, strip.size())
		var face_h := 2.0 * DRUM_R * tan(PI / float(count))
		for k in strip.size():
			var pivot := Node3D.new()
			pivot.rotation = Vector3(-float(k) * TAU / float(count), 0, 0)
			drum.add_child(pivot)
			var q := QuadMesh.new()
			q.size = Vector2(DRUM_W, face_h)
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.material_override = Level.prop_material(Color.WHITE, textures.get(str(strip[k])), false, 0.0, 0.15)
			mi.position = Vector3(0, 0, -DRUM_R)
			mi.rotation = Vector3(0, PI, 0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_meta(&"sym", str(strip[k]))
			mi.set_meta(&"k", k)
			pivot.add_child(mi)
			list.append(mi)
		faces.append(list)
		# The drum's two steel cheeks.
		for sx: float in [-1.0, 1.0]:
			var cheek := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = DRUM_R * 1.02
			cm.bottom_radius = DRUM_R * 1.02
			cm.height = 0.01
			cm.radial_segments = count
			cheek.mesh = cm
			cheek.material_override = rim
			cheek.rotation = Vector3(0, 0, PI * 0.5)
			cheek.position = Vector3(sx * DRUM_W * 0.5, 0, 0)
			drum.add_child(cheek)

func _build_lever() -> void:
	var dark := Level.prop_material(STEEL_DARK)
	var brass := Level.prop_material(BRASS)
	# The quadrant plate on the cabinet's side, the pivot boss, the arm, the worn brass knob. G2F (the style judge): the
	# pivot sits just behind the front and the arm rests tilted towards the player, so it is seen from the staking spot.
	_box(dark, Vector3(CAB_X + CAB_W * 0.5 + 0.01, LEVER_Y, LEVER_Z + 0.08), Vector3(0.02, 0.32, 0.26))
	lever = Node3D.new()
	lever.name = "Lever"
	lever.position = Vector3(LEVER_X, LEVER_Y, LEVER_Z)
	lever.rotation = Vector3(-LEVER_TILT, 0, 0)
	add_child(lever)
	var boss := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.045
	bm.bottom_radius = 0.045
	bm.height = 0.06
	boss.mesh = bm
	boss.material_override = dark
	boss.rotation = Vector3(0, 0, PI * 0.5)
	lever.add_child(boss)
	var arm := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 0.014
	am.bottom_radius = 0.018
	am.height = LEVER_LEN - 0.02
	arm.mesh = am
	arm.material_override = Level.prop_material(STEEL)
	arm.position = Vector3(0.0, (LEVER_LEN - 0.02) * 0.5, 0)
	lever.add_child(arm)
	var knob := MeshInstance3D.new()
	var km := SphereMesh.new()
	km.radius = 0.045
	km.height = 0.09
	knob.mesh = km
	knob.material_override = brass
	knob.position = Vector3(0.0, LEVER_LEN, 0)
	knob.name = "Knob"
	lever.add_child(knob)

func _build_buttons(blanks: int = 0) -> void:
	var y := 0.56
	var steel := Level.prop_material(STEEL_DARK)
	# RC1: with percentage stakes, `blanks` buttons with nothing painted on them (stakes is empty then).
	for i in blanks:
		var x := CAB_X + 0.24 - 0.24 * float(i)
		_box(steel, Vector3(x, y, CAB_FRONT_Z - 0.006), Vector3(0.15, 0.1, 0.012))
		var img := Image.create(20, 11, false, Image.FORMAT_RGBA8)
		img.fill(CREAM.lightened(0.1))
		var b := _picture(img, Vector3(x, y, CAB_FRONT_Z - 0.03), Vector2(0.12, 0.066), 0.1)
		b.name = "StakeBlank%d" % (i + 1)
		blank_buttons.append(b)
	for i in stakes.size():
		var x := CAB_X + 0.24 - 0.24 * float(i)
		_box(steel, Vector3(x, y, CAB_FRONT_Z - 0.006), Vector3(0.15, 0.1, 0.012))
		var img := Image.create(20, 11, false, Image.FORMAT_RGBA8)
		img.fill(CREAM.lightened(0.1))
		var t := str(int(stakes[i]))
		PixelFont.blit(img, t, Vector2i((20 - PixelFont.width(t)) / 2, 2), INK)
		var b := _picture(img, Vector3(x, y, CAB_FRONT_Z - 0.03), Vector2(0.12, 0.066), 0.1)
		b.name = "Stake%d" % int(stakes[i])
		buttons.append(b)
	# STAKE, stencilled over them.
	var img2 := Image.create(PixelFont.width("STAKE") + 2, 9, false, Image.FORMAT_RGBA8)
	img2.fill(GREEN)
	PixelFont.blit(img2, "STAKE", Vector2i(1, 1), CREAM)
	_picture(img2, Vector3(CAB_X, y + 0.1, CAB_FRONT_Z - 0.004), Vector2(0.2, 0.2 * 9.0 / float(img2.get_width())), 0.0)

func _build_tray() -> void:
	var dark := Level.prop_material(STEEL_DARK)
	var steel := Level.prop_material(STEEL)
	var tz := CAB_FRONT_Z - 0.09
	_box(steel, Vector3(CAB_X, 0.2, tz), Vector3(0.5, 0.02, 0.2), "Tray")
	_box(steel, Vector3(CAB_X, 0.25, tz - 0.1), Vector3(0.5, 0.1, 0.015))
	for sx: float in [-1.0, 1.0]:
		_box(steel, Vector3(CAB_X + sx * 0.25, 0.25, tz), Vector3(0.015, 0.1, 0.2))
	_box(dark, Vector3(CAB_X, 0.36, CAB_FRONT_Z - 0.006), Vector3(0.3, 0.06, 0.012))
	var coin_mat := Level.prop_material(BRASS.lightened(0.1))
	for c in 24:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.022
		cm.bottom_radius = 0.022
		cm.height = 0.005
		cm.radial_segments = 10
		mi.mesh = cm
		mi.material_override = coin_mat
		var col := c % 8
		var row := (c / 8) % 3
		mi.position = Vector3(CAB_X - 0.19 + 0.054 * col + (0.02 if row == 1 else 0.0), 0.215 + 0.006 * float(c / 8), tz - 0.05 + 0.05 * row)
		mi.rotation = Vector3(0.15 * float(c % 3 - 1), 0, 0.1 * float(c % 2))
		mi.visible = false
		add_child(mi)
		tray_coins.append(mi)

## The result card: a framed cream card over the window, two rows of the game's font, lit softly from within.
func _build_card() -> void:
	var w := CARD_CHARS * 6 - 1 + 8
	var h := 2 * 10 + 6
	var size := Vector2(CARD_W, CARD_W * float(h) / float(w))
	card_glyph_m = 7.0 * CARD_W / float(w)
	_box(Level.prop_material(STEEL_DARK), Vector3(CAB_X, CARD_Y, CAB_FRONT_Z - 0.008), Vector3(size.x + 0.05, size.y + 0.05, 0.016))
	var blank := Image.create(w, h, false, Image.FORMAT_RGBA8)
	blank.fill(FACE)
	card = _picture(blank, Vector3(CAB_X, CARD_Y, CAB_FRONT_Z - 0.018), size, 0.35)
	card.name = "ResultCard"

## The card's two rows, centred, lit from within at `emit`; redrawn only when they change.
func _set_card(rows: Array, emit := CARD_EMIT) -> void:
	var want: Array[String] = []
	for r: Variant in rows:
		want.append(str(r).substr(0, CARD_CHARS))
	if (want == card_rows and is_equal_approx(emit, card_emit)) or card == null:
		return
	card_rows = want
	card_emit = emit
	var w := CARD_CHARS * 6 - 1 + 8
	var img := Image.create(w, 2 * 10 + 6, false, Image.FORMAT_RGBA8)
	img.fill(FACE)
	var edge := FACE.darkened(0.35)
	for x in w:
		img.set_pixel(x, 0, edge)
		img.set_pixel(x, img.get_height() - 1, edge)
	for k in want.size():
		PixelFont.blit(img, want[k], Vector2i((w - PixelFont.width(want[k])) / 2, 4 + k * 10 + (5 if want.size() == 1 else 0)), INK)
	img.generate_mipmaps()
	card.material_override = Level.prop_material(Color.WHITE, ImageTexture.create_from_image(img), false, 0.0, emit)

## The company's stencil: the machine's name, and the house's dry line. Each row: its words, the height of its middle
## and its width (m). G2L (the lead's look): over the card they sat in the HUD's top rows (the bed count and the
## allowance line) from the staking spot, and anywhere under the drums the low prompt row falls on them for some look.
## The one band no HUD line reaches whether the player looks at the card, the name or the drums is the strip between
## the card's frame (1.495 m) and the window's frame (1.35 m): both rows sit there (tests/test_rec_payroll.gd).
## TEXT2: the name alone (the house line was a fourth block of words on the machine's face).
const STENCIL: Array = [["THE PAYROLL", 1.455, 0.5]]

func _build_stencil() -> void:
	for row: Array in STENCIL:
		var text := str(row[0])
		var img := Image.create(PixelFont.width(text) + 4, 11, false, Image.FORMAT_RGBA8)
		img.fill(CREAM)
		PixelFont.blit(img, text, Vector2i(2, 2), GREEN.darkened(0.35))
		var wm := float(row[2])
		# The two quads' blank margins meet; the second sits half a millimetre further out so they never fight.
		var st := _picture(img, Vector3(CAB_X, float(row[1]), CAB_FRONT_Z - 0.004 - 0.0005 * STENCIL.find(row)), Vector2(wm, wm * 11.0 / float(img.get_width())), 0.0)
		st.name = "Stencil%d" % STENCIL.find(row)

# --- Every frame --------------------------------------------------------------------------------

## Sets each drum to rest on `stops`.
func _set_drums(stops: Array) -> void:
	for i in mini(drums.size(), stops.size()):
		drums[i].rotation = Vector3(_rest_angle(i, int(stops[i])), 0, 0)

func _count(i: int) -> int:
	return maxi(1, (faces[i] as Array).size()) if i < faces.size() else 1

func _rest_angle(i: int, stop: int) -> float:
	return float(stop) * TAU / float(_count(i))

## How far (rad) drum `i` still has to turn `tau` seconds before its stop: constant speed, then an even slowing
## over the last SLOW seconds to nothing at the stop (the same on every screen).
static func remaining(tau: float) -> float:
	if tau <= 0.0:
		return 0.0
	if tau < SLOW:
		return OMEGA * tau * tau / (2.0 * SLOW)
	return OMEGA * tau - OMEGA * SLOW * 0.5

func frame(bay_rec: Array, plays: Array, ht: float, _delta: float) -> void:
	if drums.is_empty():
		return
	if not _rest_from_bay and bay_rec.size() > 4 and (bay_rec[4] as Array).size() == Payroll.REELS:
		rest = (bay_rec[4] as Array).duplicate()
		_rest_from_bay = true
	# The newest pull the host has decided at this bay: the drums follow it. Undecided rows never turn them.
	active = []
	for p: Array in plays:
		if str(p[8]) != "" and (p[7] as Array).size() >= Payroll.REELS and (active.is_empty() or int(p[0]) > int(active[0])):
			active = p
	var nums: Array = active[7] if not active.is_empty() else []
	var spin_t := Payroll.spin_of(cfg, nums)
	var any_turning := false
	if active.is_empty():
		_set_drums(rest)
		turning = [false, false, false]
	else:
		var reveal := float(active[10])
		var stops: Array = nums.slice(0, Payroll.REELS)
		var id := int(active[0])
		var start := reveal - spin_t
		if not _blend.has(id):
			# First seen near its start: take the turn from where the drums rest now (no snap). Seen late: no blend.
			var offs: Array[float] = [0.0, 0.0, 0.0]
			if ht - start < 0.2:
				for i in drums.size():
					var target := _rest_angle(i, int(stops[i])) + remaining(Payroll.stop_time(cfg, i, reveal, nums) - ht)
					offs[i] = wrapf(drums[i].rotation.x - target, -PI, PI)
			_blend = {id: [ht, offs]}
		var bl: Array = _blend[id]
		var w := clampf(1.0 - (ht - float(bl[0])) / BLEND, 0.0, 1.0)
		for i in drums.size():
			var tau := Payroll.stop_time(cfg, i, reveal, nums) - ht
			turning[i] = tau > 0.0
			any_turning = any_turning or turning[i]
			drums[i].rotation = Vector3(_rest_angle(i, int(stops[i])) + remaining(tau) + float((bl[1] as Array)[i]) * w, 0, 0)
		if ht >= reveal:
			rest = stops.duplicate()
		_sounds(active, ht, spin_t)
	# The lever: pulled when the host took the pull, sprung back.
	var pull := 0.0
	if not active.is_empty():
		var since := ht - (float(active[10]) - spin_t)
		if since >= 0.0 and since < PULL_BACK:
			pull = since / PULL_DOWN if since < PULL_DOWN else 1.0 - (since - PULL_DOWN) / (PULL_BACK - PULL_DOWN)
	lever.rotation = Vector3(-LEVER_TILT - PULL_ANGLE * clampf(pull, 0.0, 1.0), 0, 0)
	# The stake button of the pull in hand, pressed in; with none in the air, the stake the player has picked (G2F).
	var air := not active.is_empty() and ht < float(active[10])
	for i in buttons.size():
		var pressed := (air and int(active[4]) == int(stakes[i])) or (not air and picked > 0 and picked == int(stakes[i]))
		buttons[i].position.z = CAB_FRONT_Z - (0.012 if pressed else 0.03)
	# The tray: coins once a pay has landed, while it is still up.
	var coins := 0
	if not active.is_empty() and ht >= float(active[10]) and int(active[9]) > 0:
		coins = clampi(int(active[9]) / 5, 2, tray_coins.size())
	for c in tray_coins.size():
		tray_coins[c].visible = c < coins
	# The card says in words what the pull in the air is for, then what it came to (CARD_HOLD s, glowing warmer for a
	# pay), then its idle words again; the duty lamp glows while it is in the air, and stays lit while the top line is
	# shown. All of it holds still (no blinking).
	var shown_result := not active.is_empty() and not air and ht < float(active[10]) + CARD_HOLD
	if air:
		_set_card(["STAKE %d" % int(active[4])])   # TEXT2: the drums turn and the duty lamp is lit
	elif shown_result:
		_set_card(card_for(cfg, str(active[8]), int(active[9]), int(active[4])), CARD_EMIT_PAY if int(active[9]) > 0 else CARD_EMIT)
	else:
		_set_card(IDLE_CARD)
	var lit := air or (shown_result and str(active[8]) == "three_stamps")
	if lit != duty_lit:
		duty_lit = lit
		duty_lamp.material_override = _lamp_on if lit else _lamp_off
	_ht = ht
	if not any_turning and _spin_loop != null:
		_spin_loop.queue_free()
		_spin_loop = null

## What drum `reel` shows, read from its geometry: [above, on the line, below] (the faces nearest +1 step, 0 and -1
## step from facing the player).
func shown(reel: int) -> Array[String]:
	var out: Array[String] = ["", "", ""]
	if reel >= drums.size():
		return out
	var step := TAU / float(_count(reel))
	var best := [INF, INF, INF]
	for mi: MeshInstance3D in faces[reel]:
		var pivot := mi.get_parent() as Node3D
		var phi := wrapf(pivot.rotation.x + drums[reel].rotation.x, -PI, PI)
		for j in 3:
			var want := step * float(1 - j)
			var d := absf(wrapf(phi - want, -PI, PI))
			if d < best[j]:
				best[j] = d
				out[j] = str(mi.get_meta(&"sym"))
	return out

## Whether drum `reel` is at rest exactly on a stop (not turning, and square to the window).
func at_rest(reel: int) -> bool:
	if reel >= drums.size() or turning[reel]:
		return false
	var step := TAU / float(_count(reel))
	var a := drums[reel].rotation.x / step
	return absf(a - roundf(a)) < 1e-4

# --- Sound ---------------------------------------------------------------------------------------

func _cue(name_: String, at: Vector3, trim_db := 0.0) -> AudioStreamPlayer3D:
	if not is_inside_tree() or not _streams.has(name_):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[name_]
	p.bus = &"Effects"
	p.volume_db = Sfx.BASE_DB + clampf(trim_db, -18.0, 0.0)
	p.max_db = 0.0
	p.unit_size = 3.0
	p.max_distance = 30.0
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()
	return p

## Each moment of a pull plays once, and only near its moment (a screen that joins late does not play stale sounds).
func _once(key: String, at_t: float, ht: float) -> bool:
	if _heard.has(key) or ht < at_t or ht > at_t + 0.5:
		return false
	_heard[key] = true
	return true

func _sounds(row: Array, ht: float, spin_t: float) -> void:
	var id := int(row[0])
	var reveal := float(row[10])
	var start := reveal - spin_t
	var here := to_global(Vector3(CAB_X, DRUM_Y, CAB_FRONT_Z)) if is_inside_tree() else Vector3.ZERO
	if _once("%d:lever" % id, start, ht):
		_cue("lever", to_global(lever.position) if is_inside_tree() else here)
	if ht >= start and ht < reveal and _spin_loop == null and not _heard.has("%d:spin" % id) and is_inside_tree() and _streams.has("spin"):
		_heard["%d:spin" % id] = true
		var st: AudioStreamWAV = (_streams["spin"] as AudioStreamWAV).duplicate()
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = st.data.size() / 2
		_streams["spin_loop"] = st
		_spin_loop = _cue("spin_loop", here)
		if _spin_loop != null and _spin_loop.finished.is_connected(_spin_loop.queue_free):
			_spin_loop.finished.disconnect(_spin_loop.queue_free)
	for i in Payroll.REELS:
		if _once("%d:stop%d" % [id, i], Payroll.stop_time(cfg, i, reveal, row[7]), ht):
			_cue("stop", here)
			if _spin_loop != null:
				_spin_loop.volume_db = spin_db(i + 1)
	if _once("%d:result" % id, reveal, ht):
		var cue := result_cue(str(row[8]), int(row[9]), int(row[4]))
		_cue(cue, here)
		if cue == "top":
			# The bank room's counter bell rings with it, down the corridor.
			var bank := Vector3((Prison.TELLER_SIDE.position.x + Prison.TELLER_SIDE.size.x * 0.5) * float(Prison.CELL_SIZE), 1.2, Prison.TELLER_SIDE.position.y * float(Prison.CELL_SIZE) - 0.2)
			_cue("ding", bank, -3.0)
			_cue("ding", here, -6.0)

## The sound a landed pull makes: nothing's buzz, the top line's pour, the bigger pay for BIG_PAY for 1 or more, else
## the small pay (G2F: a big win sounds bigger than a small one).
static func result_cue(line: String, pay: int, stake: int) -> String:
	if line == "nothing" or pay <= 0:
		return "nothing"
	if line == "three_stamps":
		return "top"
	if pay >= BIG_PAY * maxi(1, stake):
		return "big"
	return "pay"

## The drums' clatter's level (dB) once `stopped` drums have stopped: SPIN_STEP_DB lower at each stop.
static func spin_db(stopped: int) -> float:
	return Sfx.BASE_DB + SPIN_STEP_DB * float(clampi(stopped, 0, Payroll.REELS))

# --- The card, the prompt and the keys ----------------------------------------------------------

## The result card's two rows for a landed pull: the plate line's own words and the pay, or, for nothing, the stake
## the company retained (G2F: the company's payroll word; nobody can read it as getting the stake back).
static func card_for(c: Dictionary, line: String, pay: int, stake: int) -> Array[String]:
	var text := line.to_upper()
	for l: Dictionary in c.get("lines", []):
		if str(l["id"]) == line:
			text = str(l["text"])
	if pay > 0:
		return [text, "PAID %d" % pay]
	return [text, "%d RETAINED" % stake]

## While my pull is in the air (the base asks only then): nothing. G2F (the style and UX judges): no prompt over the
## drums while they turn; the card above them says "TURNING" and the duty lamp is lit, and there is nothing to press.
func prompt(_me: String, _plays: Array) -> String:
	return ""

## G2F: the stake the player standing here has picked (client/recreation/rec_view.gd; 0 for none).
func pick(stake: int) -> void:
	picked = stake

func request(_key: StringName, _me: String, _plays: Array) -> Array:
	return []
