# THE WHEEL on screen (G4; sim/recreation/wheel.gd is its rules). A big wall wheel in the prison's cream and green on a
# steel bracket at the back of the bay: 24 equal segments (the warden's two dark red with his stamp, the rest numbered
# clockwise from the top, odd cream and even green), a steel peg between every two segments, a leather clacker at the
# top that the pegs flick, and a red pointer over it. At the front of the bay a steel rail carries a sloped board
# painted like the wheel (a cream square, a green square, the numbers 1 to 22): every stake riding sits on the board as
# a little stack of brass coins (one coin per 5 credits) on what it backs, so the room sees who is on what. The odds
# are on the bay's one plate, printed by the base (client/prison_view.gd print_plate); the wheel and the rail keep to
# the left half of the bay (as the player faces it), clear of that plate.
#
# Every screen draws the same wheel from the host's block. It turns only for a pull the host has already decided (the
# bay's numbers: the segment drawn, the segment it rested on, the spin time; the riders' rows carry their line and the
# reveal), and its angle is a pure function of the host clock: from where it rested, round three turns and more,
# slowing evenly to nothing on the drawn segment at the reveal. A screen that hears late joins the turn where it is,
# easing in over BLEND seconds; past the reveal it shows the result at once. Once landed, the segment under the pointer
# glows for HOLD seconds.
extends "res://client/recreation/machine_view.gd"

const Wheel = preload("res://sim/recreation/wheel.gd")
const Prison = preload("res://sim/prison.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const PayrollView = preload("res://client/recreation/payroll_view.gd")
## Existing sounds only: the payroll's lever, brake clunk (a peg's clack, pitched up), pays and buzz; the bank room's bell.
const SND := "res://assets/sfx/recreation/payroll/"
const TELLER_DING := "res://assets/sfx/prison/teller_ding.ogg"

# --- The wheel (metres, in the view's frame: the origin on the floor at the bay's back wall, -Z into the room; +X is
# the player's left as they face the bay).
## G4B: as big as the bay takes (its top, with the clacker over it, stays under the bay's 2.6 m; its side inside the
## bay's width).
const WHEEL_X := 0.5
const WHEEL_Y := 1.52
const WHEEL_Z := -0.26
const R_OUT := 0.95
const R_IN := 0.19
const R_NUM := 0.76
const R_PEG := R_OUT - 0.025
## Number labels, painted along the radius (reading out from the hub): 9 rows of pixels across the segment, 15 cm.
const NUM_H := 0.15
## ROUGH1: the wheel, its backboard and clacker turn on a hinge at the backboard's -X edge (against the wall) by FACE_YAW
## so the face looks towards -X, where the room's door and middle are: someone coming in sees a round wheel, not a
## dartboard side-on. Two steel struts hold the backboard's free (+X) edge off the wall. Only the view turns: the bay,
## the rail and the rules stay.
const FACE_YAW := 28.0
const HINGE_X := WHEEL_X - R_OUT - 0.1
## The hinge stands this far +X of the unturned backboard's edge, so the turned wheel keeps clear of the plate.
const HINGE_SHIFT := 0.25
## The rail and its board (G4B: wider and deeper, its middle right of the wheel's so it keeps clear of the plate).
const RAIL_Z := -1.36
const RAIL_Y := 0.98
const BOARD_X := 0.6
const BOARD_W := 1.9
const BOARD_D := 0.44
const BOARD_TILT := 0.75
const BOARD_PX := 200.0
## The turn: at least this many whole turns, slowing evenly to rest; a late screen eases in over BLEND s; the landed
## segment glows HOLD s.
const TURNS := 3
const BLEND := 0.4
const HOLD := 6.0
## A peg's clack: the payroll's brake clunk, higher and quieter; never closer together than CLACK_GAP s.
const CLACK_PITCH := 1.9
const CLACK_DB := -8.0
const CLACK_GAP := 0.07
## G4B: the call (the host's bay state "call"): the lamps over the wheel blink and the clacker ticks every TICK s.
const TICK := 0.5
## G4B: while a result shows, every other segment is this much darker, so the landed one is the brightest thing on it.
const DIM := 0.8
const LIT_EMIT := 0.5
## G4B: E held steps on at most this often (ms), so a number is reached without 23 presses and still stopped on.
const REPEAT_MS := 110
const LAMP_OFF := Color(0.3, 0.12, 0.05)
const LAMP_ON := Color(1.0, 0.55, 0.2)

const CREAM := Color(0.83, 0.79, 0.64)
const GREEN := Color(0.33, 0.42, 0.37)
const WARDEN_RED := Color(0.45, 0.1, 0.07)
const STEEL := Color(0.44, 0.48, 0.49)
const STEEL_DARK := Color(0.22, 0.25, 0.26)
const BRASS := Color(0.72, 0.56, 0.28)
const LEATHER := Color(0.25, 0.16, 0.1)
const INK := Color(0.14, 0.15, 0.13)
const POINTER := Color(0.55, 0.12, 0.08)

var cfg: Dictionary = {}
var segs := Wheel.SEGMENTS
var step := TAU / float(Wheel.SEGMENTS)
## The turning part (rotation.z is the turn: +z turns it clockwise as the player sees it) and one pivot per segment
## (meta "seg"), whose +Y points at that segment's middle.
var wheel: Node3D
var pivots: Array[Node3D] = []
var wedges: Array[MeshInstance3D] = []
var _wedge_mat: Array[Material] = []
var _wedge_lit: Array[Material] = []
var _wedge_dim: Array[Material] = []
## G4B: each segment's label (number or stamp) and its plain and darkened materials.
var _labels: Array[MeshInstance3D] = []
var _label_mat: Array[Material] = []
var _label_dim: Array[Material] = []
var clacker: Node3D
## ROUGH1: the turned part (backboard, wheel, clacker, lamps, pointer); its basis is the face's turn in the bay's frame.
var face: Node3D
var lamps: Array[MeshInstance3D] = []
var _lamp_off: Material
var _lamp_on: Material
## G4B: the bay as the last frame had it: its state ("idle", "call", "spin"), since when, its numbers; and whether the
## call is running on this screen and its lamp is lit now.
var bay_state := "idle"
var bay_since := 0.0
var _bn: Array = []
var calling := false
var lamp_lit := false
var _ticks := -1
var board: MeshInstance3D
var _tokens: Node3D
## What this screen shows now: the turn in hand ([] for none), whether the wheel is turning, the segment it rests on,
## and the segment lit (-1: none).
var active: Array = []
var turning := false
var rest := 0
var lit := -1
var _blend := {}
var _heard := {}
var _streams := {}
var _last_clack := -INF
var _clacks := -1
## E pressed faster than the host answers: the back asked for last and when (msec), so the prompt and the next E follow
## what was asked.
var _asked_back := -1
var _asked_ms := 0

func build(bay_rec: Array, ctx: Dictionary) -> void:
	cfg = ctx.get("cfg", {})
	segs = Wheel.segments(cfg)
	step = TAU / float(segs)
	var bn: Array = bay_rec[4] if bay_rec.size() > 4 else []
	rest = int(bn[Wheel.B_SEG]) if bn.size() > Wheel.B_SEG else 0
	face = Node3D.new()
	face.name = "Face"
	var hinge := Vector3(HINGE_X, 0, 0)
	face.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(FACE_YAW)), hinge + Vector3(HINGE_SHIFT, 0, 0)) * Transform3D(Basis.IDENTITY, -hinge)
	add_child(face)
	_build_mount()
	_build_wheel()
	_build_clacker()
	_build_rail()
	for s: String in ["lever", "stop", "pay", "big", "nothing"]:
		var path := SND + s + ".wav"
		if ResourceLoader.exists(path):
			_streams[s] = load(path)
	if ResourceLoader.exists(TELLER_DING):
		_streams["ding"] = load(TELLER_DING)
	wheel.rotation = Vector3(0, 0, angle_of(rest))

# --- Building ------------------------------------------------------------------------------------

func _box(mat: Material, centre: Vector3, size: Vector3, parent: Node3D = null, name_ := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if name_ != "":
		mi.name = name_
	(parent if parent != null else self).add_child(mi)
	return mi

## A cylinder whose axis runs along Z (towards the player).
func _disc(mat: Material, centre: Vector3, r: float, h: float, parent: Node3D = null, sides := 32) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.rotation = Vector3(PI * 0.5, 0, 0)
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(mi)
	return mi

func _build_mount() -> void:
	var dark := Level.prop_material(STEEL_DARK)
	var steel := Level.prop_material(STEEL)
	# A green-painted backboard on the wall, a steel cross bracket and the axle out to the wheel.
	var side := 2.0 * R_OUT + 0.2
	_box(Level.prop_material(GREEN.darkened(0.25)), Vector3(WHEEL_X, WHEEL_Y, -0.03), Vector3(side, side, 0.04), face, "Backboard")
	_box(dark, Vector3(WHEEL_X, WHEEL_Y, -0.07), Vector3(2.0 * R_OUT, 0.08, 0.05), face)
	_box(dark, Vector3(WHEEL_X, WHEEL_Y, -0.07), Vector3(0.08, 2.0 * R_OUT, 0.05), face)
	_disc(steel, Vector3(WHEEL_X, WHEEL_Y, (WHEEL_Z - 0.1) * 0.5), 0.05, absf(WHEEL_Z) - 0.08, face)
	var bolt := side * 0.5 - 0.06
	for sx: float in [-bolt, bolt]:
		for sy: float in [-bolt, bolt]:
			_box(dark, Vector3(WHEEL_X + sx, WHEEL_Y + sy, -0.055), Vector3(0.03, 0.03, 0.01), face)
	# ROUGH1: two struts from the wall to the backboard's free (+X) edge, near its top and bottom.
	var free_edge := face.transform * Vector3(WHEEL_X + side * 0.5 - 0.03, 0, -0.01)
	for sy: float in [-bolt, bolt]:
		_box(dark, Vector3(free_edge.x, WHEEL_Y + sy, free_edge.z * 0.5 - 0.005), Vector3(0.05, 0.05, absf(free_edge.z) - 0.01), null, "Strut")

## One flat ring sector (inner r0, outer r1) centred on the top (+Y), seen from -Z (both faces, so no cull hides it).
func _sector(r0: float, r1: float, half: float, n := 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in n:
		var a0 := -half + 2.0 * half * float(k) / float(n)
		var a1 := -half + 2.0 * half * float(k + 1) / float(n)
		var p := [Vector3(-sin(a0) * r0, cos(a0) * r0, 0), Vector3(-sin(a0) * r1, cos(a0) * r1, 0),
			Vector3(-sin(a1) * r1, cos(a1) * r1, 0), Vector3(-sin(a1) * r0, cos(a1) * r0, 0)]
		for tri: Array in [[0, 1, 2], [0, 2, 3]]:
			st.set_normal(Vector3(0, 0, -1))
			for i: int in tri:
				st.add_vertex(p[i])
			st.set_normal(Vector3(0, 0, 1))
			for i: int in [tri[2], tri[1], tri[0]]:
				st.add_vertex(p[i])
	return st.commit()

func _label_image(text: String, ink: Color) -> Image:
	var img := Image.create(PixelFont.width(text) + 2, 9, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	PixelFont.blit(img, text, Vector2i(1, 1), ink)
	return img

func _quad(img: Image, centre: Vector3, size: Vector2, parent: Node3D, emit := 0.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	img.generate_mipmaps()
	mi.material_override = Level.prop_material(Color.WHITE, ImageTexture.create_from_image(img), false, 0.5, emit)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = centre
	mi.rotation = Vector3(0, PI, 0)
	parent.add_child(mi)
	return mi

func _build_wheel() -> void:
	wheel = Node3D.new()
	wheel.name = "Wheel"
	wheel.position = Vector3(WHEEL_X, WHEEL_Y, WHEEL_Z)
	face.add_child(wheel)
	var lay := Wheel.layout(cfg)
	# The wheel's body: a dark steel disc behind the paint, a brass rim band, a brass hub.
	_disc(Level.prop_material(STEEL_DARK), Vector3(0, 0, 0.035), R_OUT + 0.035, 0.06, wheel, 48)
	var rim := MeshInstance3D.new()
	rim.mesh = _sector(R_OUT, R_OUT + 0.03, PI, 96)
	rim.material_override = Level.prop_material(BRASS.darkened(0.2))
	rim.position = Vector3(0, 0, -0.004)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wheel.add_child(rim)
	var stamp := _stamp_image()
	for i in segs:
		var s: Array = lay[i]
		var pivot := Node3D.new()
		pivot.name = "Seg%d" % i
		pivot.rotation = Vector3(0, 0, float(i) * step)
		pivot.set_meta(&"seg", i)
		wheel.add_child(pivot)
		pivots.append(pivot)
		var colour: Color = WARDEN_RED if str(s[2]) == "warden" else (CREAM if str(s[2]) == "cream" else GREEN)
		var w := MeshInstance3D.new()
		w.mesh = _sector(R_IN, R_OUT, step * 0.5 - 0.004)
		var mat := Level.prop_material(colour)
		# Lit, it keeps its own colour (a green that lands must never read as cream), only brighter; G4B: while it is
		# lit every other segment is darkened, the warden's red too, so nothing on the wheel outshines it.
		var lit_mat := Level.prop_material(colour, null, false, 0.0, LIT_EMIT)
		w.material_override = mat
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(w)
		wedges.append(w)
		_wedge_mat.append(mat)
		_wedge_lit.append(lit_mat)
		_wedge_dim.append(Level.prop_material(colour.darkened(DIM)))
		var lab: MeshInstance3D
		if str(s[0]) == "warden":
			lab = _quad(stamp, Vector3(0, R_NUM, -0.006), Vector2(0.13, 0.13), pivot)
		else:
			var text := str(int(s[1]))
			var img := _label_image(text, INK if str(s[2]) == "cream" else CREAM)
			var h := NUM_H
			lab = _quad(img, Vector3(0, R_NUM, -0.006), Vector2(h * float(img.get_width()) / float(img.get_height()), h), pivot)
			lab.rotation = Vector3(0, PI, -PI * 0.5)
		var lab_mat: ShaderMaterial = lab.material_override
		var lab_dim: ShaderMaterial = lab_mat.duplicate()
		lab_dim.set_shader_parameter("albedo", Color.WHITE.darkened(DIM))
		_labels.append(lab)
		_label_mat.append(lab_mat)
		_label_dim.append(lab_dim)
		# The peg on this segment's clockwise edge.
		_disc(Level.prop_material(STEEL), Vector3(-sin(step * 0.5) * R_PEG, cos(step * 0.5) * R_PEG, -0.035), 0.012, 0.07, pivot, 8)
	# The hub: a brass boss over the middle, a dark ring round it.
	_disc(Level.prop_material(STEEL_DARK), Vector3(0, 0, -0.008), R_IN + 0.01, 0.012, wheel, 24)
	_disc(Level.prop_material(BRASS), Vector3(0, 0, -0.03), R_IN * 0.62, 0.05, wheel, 24)

## The warden's stamp (the payroll's own pictogram) in cream on his segment.
func _stamp_image() -> Image:
	var rows: Array = PayrollView.ICONS["stamp"]
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				img.set_pixel(1 + x, 1 + y, CREAM)
	return img

func _build_clacker() -> void:
	var dark := Level.prop_material(STEEL_DARK)
	var top := WHEEL_Y + R_OUT
	# The clacker's block on a stalk from the backboard, the leather flap hanging into the pegs, the red pointer.
	# G4B: 4 cm lower than G4's, so the bigger wheel and all of this stay under the bay's top.
	_box(dark, Vector3(WHEEL_X, top + 0.09, (WHEEL_Z - 0.06) * 0.5 - 0.02), Vector3(0.05, 0.05, absf(WHEEL_Z) + 0.02), face)
	_box(dark, Vector3(WHEEL_X, top + 0.08, WHEEL_Z - 0.06), Vector3(0.12, 0.08, 0.06), face, "ClackerBlock")
	# G4B: the call lamps, two amber bulbs in the backboard's top corners, blinking with the clacker's tick while the
	# call runs.
	_lamp_off = Level.prop_material(LAMP_OFF)
	_lamp_on = Level.prop_material(LAMP_ON, null, false, 0.0, 1.0)
	for sx: float in [-1.0, 1.0]:
		var l := _disc(_lamp_off, Vector3(WHEEL_X + sx * (R_OUT - 0.1), WHEEL_Y + R_OUT - 0.1, -0.09), 0.055, 0.06, face, 16)
		l.name = "CallLamp"
		lamps.append(l)
	clacker = Node3D.new()
	clacker.name = "Clacker"
	clacker.position = Vector3(WHEEL_X, top + 0.04, WHEEL_Z - 0.06)
	face.add_child(clacker)
	_box(Level.prop_material(LEATHER), Vector3(0, -0.06, 0), Vector3(0.035, 0.13, 0.008), clacker)
	var tri := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.09, 0.08, 0.02)
	tri.mesh = pm
	tri.material_override = Level.prop_material(POINTER, null, false, 0.0, 0.25)
	tri.rotation = Vector3(0, 0, PI)
	tri.position = Vector3(WHEEL_X, top + 0.02, WHEEL_Z - 0.1)
	tri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tri.name = "Pointer"
	face.add_child(tri)

func _build_rail() -> void:
	var dark := Level.prop_material(STEEL_DARK)
	var steel := Level.prop_material(STEEL)
	var x0 := BOARD_X - BOARD_W * 0.5
	var x1 := BOARD_X + BOARD_W * 0.5
	# Two posts and a steel tube rail at the front of the bay.
	for x: float in [x0 + 0.04, x1 - 0.04]:
		_box(dark, Vector3(x, RAIL_Y * 0.5, RAIL_Z), Vector3(0.05, RAIL_Y, 0.05))
	var tube := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.025
	cm.height = BOARD_W
	tube.mesh = cm
	tube.material_override = steel
	tube.rotation = Vector3(0, 0, PI * 0.5)
	# Along the board's near edge, so it never hides the near row of numbers.
	tube.position = Vector3(BOARD_X, RAIL_Y - BOARD_D * 0.5 * sin(BOARD_TILT) - 0.01, RAIL_Z - BOARD_D * 0.5 * cos(BOARD_TILT) - 0.03)
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tube)
	# The sloped board, its far edge higher, painted like the wheel.
	var holder := Node3D.new()
	holder.name = "Board"
	holder.position = Vector3(BOARD_X, RAIL_Y, RAIL_Z)
	holder.rotation = Vector3(-BOARD_TILT, 0, 0)
	add_child(holder)
	_box(dark, Vector3(0, -0.015, 0), Vector3(BOARD_W + 0.04, 0.025, BOARD_D + 0.04), holder)
	board = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(BOARD_W, BOARD_D)
	board.mesh = plane
	var img := board_image(cfg)
	img.generate_mipmaps()
	board.material_override = Level.prop_material(Color.WHITE, ImageTexture.create_from_image(img), false, 0.0, 0.1)
	board.rotation = Vector3(0, PI, 0)
	board.position = Vector3(0, 0.001, 0)
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(board)
	_tokens = Node3D.new()
	_tokens.name = "Tokens"
	board.add_child(_tokens)

## The board's picture: a cream square and a green square on the left, then the numbers in two rows (1 to 11 over 12
## to 22), each on its own colour; `box_of` gives every back's square on it.
static func board_image(c: Dictionary) -> Image:
	var w := roundi(BOARD_W * BOARD_PX)
	var h := roundi(BOARD_D * BOARD_PX)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(STEEL_DARK)
	for b in Wheel.numbers(c) + 2:
		var r := box_of(c, b)
		var colour: Color = CREAM if (b == Wheel.BACK_CREAM or (b >= 2 and (b - 1) % 2 == 1)) else GREEN
		img.fill_rect(r, colour)
		if b >= 2:
			var text := str(b - 1)
			# G4B: half as tall again as G4's, in a bigger square, to be read at the rail.
			var sc := Vector2i(2, 3)
			var tw := PixelFont.width(text) * sc.x
			PixelFont.blit(img, text, Vector2i(r.position.x + (r.size.x - tw) / 2, r.position.y + (r.size.y - 7 * sc.y) / 2), INK if colour == CREAM else CREAM, sc)
	return img

## Back `b`'s square on the board picture (pixels).
static func box_of(c: Dictionary, b: int) -> Rect2i:
	var w := roundi(BOARD_W * BOARD_PX)
	var h := roundi(BOARD_D * BOARD_PX)
	var m := 4
	var cw := 48
	if b == Wheel.BACK_CREAM or b == Wheel.BACK_GREEN:
		return Rect2i(m + b * (cw + m), m, cw, h - 2 * m)
	var cols := ceili(float(Wheel.numbers(c)) / 2.0)
	var gx := m + 2 * (cw + m) + 4
	var cw2 := (w - gx - m) / cols
	var k := b - 2
	var row := k / cols
	var col := k % cols
	var rh := (h - 3 * m) / 2
	return Rect2i(gx + col * cw2 + 1, m + row * (rh + m), cw2 - 2, rh)

## Where on the board (its own frame, metres) the middle of back `b`'s square is.
static func board_spot(c: Dictionary, b: int) -> Vector3:
	var r := box_of(c, b)
	var u := (float(r.position.x) + float(r.size.x) * 0.5) / (BOARD_W * BOARD_PX)
	var v := (float(r.position.y) + float(r.size.y) * 0.5) / (BOARD_D * BOARD_PX)
	return Vector3((u - 0.5) * BOARD_W, 0.0, (v - 0.5) * BOARD_D)

# --- Every frame --------------------------------------------------------------------------------

## The wheel's turn that puts segment `seg` under the pointer.
func angle_of(seg: int) -> float:
	return -float(seg) * step

## How far (rad) the wheel still has to turn `tau` seconds before it rests, on a turn of `total` rad over `spin` s:
## its speed falls evenly to nothing at the rest (the same on every screen).
static func remaining(tau: float, total: float, spin: float) -> float:
	if tau <= 0.0 or spin <= 0.0:
		return 0.0
	var f := minf(1.0, tau / spin)
	return total * f * f

## The whole turn from segment `prev` to segment `seg`: TURNS turns and the way on, clockwise.
func turn_of(prev: int, seg: int) -> float:
	return fposmod(float(prev - seg) * step, TAU) + float(TURNS) * TAU

## The segment under the pointer, read from the wheel's geometry (the pivot whose middle points most nearly up).
func under_pointer() -> int:
	var best := -1
	var best_y := -INF
	for p: Node3D in pivots:
		var up := (wheel.transform.basis * p.transform.basis) * Vector3.UP
		if up.y > best_y:
			best_y = up.y
			best = int(p.get_meta(&"seg"))
	return best

## Whether the wheel stands exactly on a segment (not turning, square under the pointer).
func at_rest() -> bool:
	if turning:
		return false
	var a := wheel.rotation.z / step
	return absf(a - roundf(a)) < 1e-4

func frame(bay_rec: Array, plays: Array, ht: float, _delta: float) -> void:
	if wheel == null:
		return
	var bn: Array = bay_rec[4] if bay_rec.size() > 4 else []
	_bn = bn
	bay_state = str(bay_rec[2]) if bay_rec.size() > 2 else "idle"
	bay_since = float(bay_rec[3]) if bay_rec.size() > 3 else 0.0
	# The newest turn the host has decided here: a rider's row with its line, and the bay's numbers for it.
	active = []
	for p: Array in plays:
		if str(p[8]) != "" and (active.is_empty() or int(p[0]) > int(active[0])):
			active = p
	turning = false
	lit = -1
	if active.is_empty() or bn.size() <= Wheel.B_SPIN:
		if bn.size() > Wheel.B_SEG:
			rest = int(bn[Wheel.B_SEG])
		wheel.rotation = Vector3(0, 0, angle_of(rest))
	else:
		var seg := int(bn[Wheel.B_SEG])
		var prev := int(bn[Wheel.B_PREV])
		var spin := Wheel.spin_of(cfg, bn)
		var reveal := float(active[10])
		var start := reveal - spin
		var total := turn_of(prev, seg)
		var target := angle_of(seg) - remaining(reveal - ht, total, spin)
		var key := "%d" % int(active[0])
		if not _blend.has(key):
			# First seen near its start: take the turn from where the wheel stands now (no snap). Seen late: no blend.
			var off := 0.0
			if ht - start < 0.25 and ht < reveal:
				off = wrapf(wheel.rotation.z - target, -PI, PI)
			_blend = {key: [ht, off]}
		var bl: Array = _blend[key]
		var w := clampf(1.0 - (ht - float(bl[0])) / BLEND, 0.0, 1.0)
		turning = ht < reveal
		wheel.rotation = Vector3(0, 0, target + float(bl[1]) * w if turning else angle_of(seg))
		if not turning:
			rest = seg
			if ht < reveal + HOLD:
				lit = seg
		_sounds(active, plays, ht, start, reveal)
	for i in wedges.size():
		var m: Material = _wedge_mat[i] if lit < 0 else (_wedge_lit[i] if i == lit else _wedge_dim[i])
		if wedges[i].material_override != m:
			wedges[i].material_override = m
		var lm: Material = _label_dim[i] if lit >= 0 and i != lit else _label_mat[i]
		if i < _labels.size() and _labels[i].material_override != lm:
			_labels[i].material_override = lm
	# G4B: the call (the host's, from the first pull to the draw): nothing turns, the lamp blinks and the clacker ticks.
	calling = bay_state == "call" and not turning and active.is_empty()
	var tick_n := floori((ht - bay_since) / TICK) if calling and ht >= bay_since else -1
	lamp_lit = calling and tick_n % 2 == 0
	var lm2: Material = _lamp_on if lamp_lit else _lamp_off
	for l: MeshInstance3D in lamps:
		if l.material_override != lm2:
			l.material_override = lm2
	if calling and tick_n != _ticks:
		var here := to_global(face.transform * Vector3(WHEEL_X, WHEEL_Y + R_OUT, WHEEL_Z)) if is_inside_tree() else Vector3.ZERO
		if tick_n == 0:
			_cue("ding", here, -6.0)
		else:
			_cue("stop", here, CLACK_DB, CLACK_PITCH)
	_ticks = tick_n
	# The clacker: flicked by each peg that passes, falling back as the next comes; in the call, flicked on each tick.
	var pegs := wheel.rotation.z / step + 0.5
	var frac := pegs - floorf(pegs)
	var tfrac := fposmod(ht - bay_since, TICK) / TICK
	clacker.rotation = Vector3(0, 0, -0.45 * (1.0 - frac) if turning else (-0.45 * (1.0 - tfrac) if calling else 0.0))
	_place_tokens(plays, ht)

## Whether a play's coins stand on the board at `ht`: riding or turning; once landed (G4B) only a winner's, through the
## hold, so the room sees who won; a loser's go at once.
static func coins_stay(p: Array, ht: float) -> bool:
	if (p[7] as Array).size() <= Wheel.N_BACK:
		return false
	var reveal := float(p[10])
	if reveal < 0.0 or ht < reveal:
		return true
	return int(p[9]) > 0 and ht < reveal + HOLD

## The coins on the board: one stack per stake still riding, turning, or landed a winner, on what it backs.
func _place_tokens(plays: Array, ht: float) -> void:
	var want: Array = []
	for p: Array in plays:
		if coins_stay(p, ht):
			want.append([int(p[7][Wheel.N_BACK]), clampi(int(p[4]) / 5, 1, 4)])
	var key := str(want)
	if _tokens.get_meta(&"key", "") == key:
		return
	_tokens.set_meta(&"key", key)
	for ch: Node in _tokens.get_children():
		ch.free()
	var per_box := {}
	var brass := Level.prop_material(BRASS)
	var offs: Array[Vector2] = [Vector2(-0.015, -0.03), Vector2(0.015, 0.03), Vector2(0.015, -0.03), Vector2(-0.015, 0.03),
		Vector2(0, 0), Vector2(-0.02, 0), Vector2(0.02, 0), Vector2(0, 0.04)]
	for wv: Array in want:
		var b := int(wv[0])
		var k := int(per_box.get(b, 0))
		per_box[b] = k + 1
		var spot := board_spot(cfg, b) + Vector3(offs[k % offs.size()].x, 0, offs[k % offs.size()].y)
		for c in int(wv[1]):
			var coin := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.028
			cm.bottom_radius = 0.028
			cm.height = 0.01
			cm.radial_segments = 12
			cm.rings = 1
			coin.mesh = cm
			coin.material_override = brass
			coin.position = spot + Vector3(0, 0.006 + 0.011 * float(c), 0)
			coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_tokens.add_child(coin)

## How many coins stand on the board (the tests).
func coins() -> int:
	return _tokens.get_child_count() if _tokens != null else 0

# --- Sound ---------------------------------------------------------------------------------------

func _cue(name_: String, at: Vector3, trim_db := 0.0, pitch := 1.0) -> AudioStreamPlayer3D:
	if not is_inside_tree() or not _streams.has(name_):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[name_]
	p.bus = &"Effects"
	p.volume_db = Sfx.BASE_DB + clampf(trim_db, -18.0, 0.0)
	p.max_db = 0.0
	p.unit_size = 3.0
	p.max_distance = 30.0
	p.pitch_scale = pitch
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()
	return p

func _once(key: String, at_t: float, ht: float) -> bool:
	if _heard.has(key) or ht < at_t or ht > at_t + 0.5:
		return false
	_heard[key] = true
	return true

func _sounds(row: Array, plays: Array, ht: float, start: float, reveal: float) -> void:
	var id := int(row[0])
	var here := to_global(Vector3(WHEEL_X, WHEEL_Y + R_OUT, WHEEL_Z)) if is_inside_tree() else Vector3.ZERO
	if _once("%d:pull" % id, start, ht):
		_cue("lever", here)
	if turning:
		var n := floori(wheel.rotation.z / step + 0.5)
		if n != _clacks and ht - _last_clack >= CLACK_GAP:
			if _clacks != -1:
				_cue("stop", here, CLACK_DB, CLACK_PITCH)
			_last_clack = ht
		_clacks = n
	else:
		_clacks = -1
	if _once("%d:result" % id, reveal, ht):
		var cue := result_cue(plays)
		_cue(cue, here)
		if cue == "big":
			# The bank room's counter bell rings with a number, down the corridor.
			var bank := Vector3((Prison.TELLER_SIDE.position.x + Prison.TELLER_SIDE.size.x * 0.5) * float(Prison.CELL_SIZE), 1.2, Prison.TELLER_SIDE.position.y * float(Prison.CELL_SIZE) - 0.2)
			_cue("ding", bank, -3.0)
			_cue("ding", here, -6.0)

## The sound a landed turn makes for the room: a number paid rings big, a colour paid the small pay, else the buzz.
static func result_cue(plays: Array) -> String:
	var best := "nothing"
	for p: Array in plays:
		if str(p[8]) == "number" and int(p[9]) > 0:
			return "big"
		if str(p[8]) == "colour" and int(p[9]) > 0:
			best = "pay"
	return best

# --- The prompt and the keys ----------------------------------------------------------------------

## My stake still riding (undecided) at this bay, or [].
static func _mine(me: String, plays: Array) -> Array:
	for p: Array in plays:
		if str(p[1]) == me and str(p[8]) == "" and float(p[10]) < 0.0:
			return p
	return []

## What my stake backs on this screen: the host's, or what E asked for in the last second.
func _back_of(row: Array) -> int:
	var host := int(row[7][Wheel.N_BACK]) if (row[7] as Array).size() > Wheel.N_BACK else Wheel.BACK_CREAM
	if _asked_back >= 0 and host != _asked_back and Time.get_ticks_msec() - _asked_ms < 1000:
		return _asked_back
	return host

## While my stake rides: what it backs, then the keys (G4B: in the call, E only). Nothing once the host has drawn.
func prompt(me: String, plays: Array) -> String:
	var row := _mine(me, plays)
	if row.is_empty():
		return ""
	return prompt_for(cfg, _back_of(row), bay_state == "call")

static func prompt_for(c: Dictionary, back: int, in_call := false) -> String:
	if in_call:
		return "ON %s    E  CHANGE (HOLD)" % Wheel.back_text(c, back)
	return "ON %s    F  PULL    E  CHANGE (HOLD)" % Wheel.back_text(c, back)

## G4B: the bay takes no new stake now (the call or the turn); the base's prompt says to wait.
func stakes_closed() -> bool:
	return bay_state == "call" or bay_state == "spin"

## G4B: the coins on the board show who is in, so the plate prints no IN PLAY lines under the wheel's.
func shows_riders() -> bool:
	return true

## G4B: the segment the wheel came to rest on, in words ("14 GREEN"); "" for the warden's (the line names it) or none.
func landed_text() -> String:
	if _bn.size() <= Wheel.B_SEG:
		return ""
	return landed_words(cfg, int(_bn[Wheel.B_SEG]))

static func landed_words(c: Dictionary, seg: int) -> String:
	var s: Array = Wheel.layout(c)[posmod(seg, Wheel.segments(c))]
	if str(s[0]) == "warden":
		return ""
	return "%d %s" % [int(s[1]), str(s[2]).to_upper()]

## F pulls (not again in the call), E steps what my stake backs; E held (&"alt_repeat", the key's repeat) steps on no
## faster than REPEAT_MS.
func request(key: StringName, me: String, plays: Array) -> Array:
	var row := _mine(me, plays)
	if row.is_empty():
		return []
	if key == &"use":
		return [] if bay_state == "call" else ["act", Wheel.ACT_PULL]
	if key == &"alt_repeat" and Time.get_ticks_msec() - _asked_ms < REPEAT_MS:
		return []
	if key == &"alt" or key == &"alt_repeat":
		_asked_back = Wheel.next_back(cfg, _back_of(row))
		_asked_ms = Time.get_ticks_msec()
		return ["act", _asked_back]
	return []
