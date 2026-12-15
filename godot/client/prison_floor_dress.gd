# DR8: the Prison's hall, bank room and Recreation Room dressed (looks only; client/prison_view.gd calls build() once
# every room is drawn and the cells are dressed). The cells already have their own dressing (client/prison_dress.gd)
# and are left alone. Three things, each from the fixed plan (sim/prison.gd) alone, so every screen and every day draws
# the same:
#  - The loudspeakers (_speaker): the announcer's voice comes from horn loudspeakers high on the walls. A dark steel horn
#    about 0.3 m across its mouth, pointed out and down, on a short arm from a junction box with a conduit up to the
#    ceiling. Three on the hall's south wall (between the doors, away from the day board, the plates and the hanging
#    sign's sight line from the lift), one on the bank room's west wall, one on the Recreation Room's west wall.
#  - The services (_services): along the top of the hall's north wall, a cable tray over a thick grey pipe and a thin
#    dark one, on hangers at a fixed pitch, from the lobby's end wall to just short of the hanging sign, where both pipes
#    turn up into the ceiling; with the Recreation Room on, a matching run along its north wall.
#  - The bank room's panelling (_panelling): dark wood wainscot with a brass cap at the paint line on the customer side's
#    west, north and east walls, kept off the door, its open leaf, the report board and the notice beside it, and short
#    of the counter; a dark wood cornice where those walls meet the ceiling.
#
# Nothing here is a rule: nothing is solid, nothing stands on the floor, nothing hangs across the hall (every piece is
# on a wall: the panelling at most PANEL_OUT proud, the services within SERVICE_OUT of the wall and above SERVICE_LOW,
# a horn within HORN_OUT and above HORN_LOW). No light, no glow beyond the ceiling's own, no shadow, no text, nothing
# orange, nothing shaped like a figure. Two meshes: what is up by the ceiling (the services, the horns, the cornice)
# glows exactly as much as the ceiling (its self light), so the downward lamps leave it no darker than the ceiling
# behind it; the panelling is plainly lit and goes dark with the room's lamps at lights out with no hook.
extends RefCounted

const Prison = preload("res://sim/prison.gd")

## Tests only: leaves the Prison without this dressing (to compare with and without it).
static var off := false

const S := 2.0
## Half of Level.WALL_T: a wall face stands this far off its wall line.
const T := 0.07
## The prison's colours (client/prison_view.gd), and this file's own.
const STEEL := Color(0.44, 0.48, 0.49)
const STEEL_DARK := Color(0.22, 0.25, 0.26)
const BRASS := Color(0.86, 0.66, 0.3)
const WOOD_DARK := Color(0.24, 0.2, 0.16)
const WOOD_RAIL := Color(0.31, 0.25, 0.19)
const WOOD_FOOT := Color(0.16, 0.13, 0.1)
const PIPE_GREY := Color(0.55, 0.56, 0.53)
const HORN := Color(0.26, 0.29, 0.3)
const HORN_IN := Color(0.07, 0.07, 0.08)

## The horns: their mount's height, the arm's reach, the driver's radius and length, the horn's throat and mouth radii
## and length, the tilt below level (degrees), the sides drawn.
const HORN_Y := 3.02
const HORN_BACK := 0.12
const DRIVER_R := 0.07
const DRIVER_L := 0.12
const THROAT_R := 0.05
const MOUTH_R := 0.15
const HORN_L := 0.26
const HORN_TILT := 45.0
const HORN_SIDES := 12
## No part of a horn lower than this over the floor or further than this off its wall (m).
const HORN_LOW := 2.6
const HORN_OUT := 0.5
## The hall's horns, on its south wall (x, metres): between the doors, clear of the day board (x 8.35 to 9.65), the
## BANK plate (x 11) and the cell numbers (x 17, 21, 25), and out of the line from the lift to the hanging sign.
const HALL_HORNS_X: Array[float] = [14.0, 19.0, 23.0]

## The services: hangers every HANGER_PITCH m from HANGER_X0; the run from the hall's west end to RUN_END_X (both
## pipes turn up into the ceiling there; the tray stops at TRAY_END_X), short of the hanging sign's rods (x 28.05).
const SERVICE_LOW := 2.8
const SERVICE_OUT := 0.35
const HANGER_PITCH := 1.5
const HANGER_X0 := 0.4
const RUN_END_X := 27.75
const TRAY_END_X := 27.6
const ARM_LOW_Y := 2.8
const ARM_HIGH_Y := 2.97
const ARM_T := 0.03
## The tray's floor lies a millimetre over the upper arms (no two faces share a plane).
const TRAY_Y := 3.001
const TRAY_IN := 0.03
const TRAY_OUT := 0.34
const LIP_H := 0.06
## The thick pipe and the thin one: [out from the wall, radius].
const PIPE_THICK := Vector2(0.1, 0.055)
const PIPE_THIN := Vector2(0.25, 0.03)
const PIPE_SIDES := 8

## The bank room's panelling: how far it stands off the wall at most, its cap's top (the paint line), the cornice's
## depth and height, the gap kept to the counter, and the stiles' pitch.
const PANEL_OUT := 0.05
const PANEL_TOP := 1.32
const CORNICE_H := 0.1
const CORNICE_OUT := 0.05
const COUNTER_GAP := 0.1
const STILE_PITCH := 0.9
## Spans of wall shorter than this get no panelling.
const PANEL_MIN := 0.3
## Kept off the open leaf and the door frame on the north wall: the leaf lies from 0.55 to 1.61 m off the door's middle
## on its hinge side (prison_view.gd _doorway), the frame to 0.61 m on the other.
const DOOR_KEEP_HINGE := 1.81
const DOOR_KEEP_FREE := 0.8
## Kept off the report board and the notice beside it, and back from the east wall's corner near the board.
const BOARD_KEEP := 0.1
const CORNER_KEEP := 0.25

var lv: Level
var _view: RefCounted
var _st_high: SurfaceTool
var _st_wall: SurfaceTool
## The ceiling's own light (prison_view.gd _make_materials), matched by the overhead pieces.
var self_light := 0.0
## Every piece drawn, for the tests: {kind, place ("hall", "bank", "rec"), aabb, face (a point on its wall face), n (out
## of that wall), high (in the overhead mesh)}.
var records: Array[Dictionary] = []
var _cur := AABB()
var _cur_any := false

## Dresses the Prison drawn by `view` (a PrisonView). Returns the records (also kept on the level as meta
## "prison_floor_dress").
static func build(view: RefCounted) -> Array[Dictionary]:
	if off or view == null:
		return []
	var lvl: Level = view.get("lv")
	if lvl == null or str(lvl.plan.get("place", "")) != "prison":
		return []
	var k := new()
	k.lv = lvl
	k._view = view
	if lvl.mat_ceiling != null:
		var sl: Variant = lvl.mat_ceiling.get_shader_parameter("self_light")
		k.self_light = float(sl) if sl != null else 0.0
	k._st_high = SurfaceTool.new()
	k._st_high.begin(Mesh.PRIMITIVE_TRIANGLES)
	k._st_wall = SurfaceTool.new()
	k._st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rec := int(lvl.plan.get("width", 0)) == Prison.REC_WIDTH
	k._hall()
	k._bank()
	if rec:
		k._rec()
	k._commit()
	lvl.set_meta(&"prison_floor_dress", k.records)
	return k.records

# --- the places -------------------------------------------------------------------------------------------------------

func _hall() -> void:
	var north := Prison.HALL_ROW * S + T
	var south := (Prison.HALL_ROW + 1) * S - T
	var west := Prison.HALL_X0 * S + T
	for x: float in HALL_HORNS_X:
		_speaker(Vector3(x, 0.0, south), Vector3(0, 0, -1), "hall")
	# The run is the same with and without the Recreation Room: it turns up into the ceiling short of the hanging sign.
	_services(north, west + 0.01, RUN_END_X, TRAY_END_X, true, "hall")

func _bank() -> void:
	var r := Prison.BANK_ROOM
	var x0 := r.position.x * S + T
	var x1 := r.end.x * S - T
	var z0 := r.position.y * S + T
	# The counter's customer edge (its brass top reaches 0.1 m in front of the glass line, prison_view.gd _bank_room).
	var counter := r.end.y * S - 0.1
	_speaker(Vector3(x0, 0.0, (r.position.y + r.size.y * 0.5) * S), Vector3(1, 0, 0), "bank")
	_panelling(x0, x1, z0, counter)

func _rec() -> void:
	var r := Prison.REC_ROOM
	var x0 := r.position.x * S + T
	var x1 := r.end.x * S - T
	var z0 := r.position.y * S + T
	# On the west wall, far from the bays along the south wall.
	_speaker(Vector3(x0, 0.0, (r.position.y + 1.5) * S), Vector3(1, 0, 0), "rec")
	_services(z0, x0 + 0.01, x1 - 0.01, x1 - 0.01, false, "rec")

# --- the loudspeakers ------------------------------------------------------------------------------------------------

## One horn loudspeaker on the wall face at `at` (its foot, y 0), facing `n` (out of the wall).
func _speaker(at: Vector3, n: Vector3, place: String) -> void:
	var st := _st_high
	var a := Vector3(-n.z, 0, n.x).abs()
	var na := n.abs()
	var up := Vector3.UP
	_begin()
	# The junction box on the wall, the conduit from it to the ceiling, the arm out to the driver.
	_box(st, at + n * 0.026 + up * HORN_Y, a * 0.12 + na * 0.05 + up * 0.12, STEEL)
	var c_lo := HORN_Y + 0.06
	var c_hi := Level.LH - 0.003
	_box(st, at + n * 0.02 + up * ((c_lo + c_hi) * 0.5), a * 0.025 + na * 0.025 + up * (c_hi - c_lo), STEEL_DARK)
	_box(st, at + n * (0.051 + (HORN_BACK - 0.051) * 0.5) + up * HORN_Y, a * 0.035 + na * (HORN_BACK - 0.051) + up * 0.035, STEEL_DARK)
	# The driver: a short closed can along the horn's axis, tilted out and down.
	var tilt := deg_to_rad(HORN_TILT)
	var d := (n * cos(tilt) + Vector3.DOWN * sin(tilt)).normalized()
	var o := at + n * HORN_BACK + up * HORN_Y
	_frustum(st, o, o + d * DRIVER_L, DRIVER_R, DRIVER_R, HORN_SIDES, HORN, Color(0, 0, 0, 0))
	_disc(st, o, -d, DRIVER_R, HORN_SIDES, HORN)
	_disc(st, o + d * DRIVER_L, d, DRIVER_R, HORN_SIDES, HORN)
	# The horn: flared from the throat to the mouth, dark inside, the throat closed dark just in front of the can's face.
	var throat := o + d * DRIVER_L
	_frustum(st, throat, throat + d * HORN_L, THROAT_R, MOUTH_R, HORN_SIDES, HORN, HORN_IN)
	_disc(st, throat + d * 0.004, d, THROAT_R, HORN_SIDES, HORN_IN)
	_end("speaker", place, at, n, true)

# --- the services ----------------------------------------------------------------------------------------------------

## The run along a wall whose face is at z `face` (facing +z: the hall's north wall, the Recreation Room's north wall),
## from x `x0` to `x1` (the pipes), the tray to `tray_x1`; `riser`: both pipes turn up into the ceiling at x1.
func _services(face: float, x0: float, x1: float, tray_x1: float, riser: bool, place: String) -> void:
	var st := _st_high
	var n := Vector3(0, 0, 1)
	var at := Vector3(x0, 0.0, face)
	var top := Level.LH - 0.003
	# The hangers: a strap on the wall from the lower arm to the ceiling, the lower arm under the pipes, the upper under
	# the tray.
	var hx := floorf(x0) + HANGER_X0
	while hx < x0 + 0.05:
		hx += HANGER_PITCH
	while hx <= minf(x1, tray_x1) - 0.15:
		_begin()
		_box(st, Vector3(hx, (ARM_LOW_Y + 0.005 + top) * 0.5, face + 0.007), Vector3(0.036, top - ARM_LOW_Y - 0.005, 0.012), STEEL_DARK, Vector3(0, 0, -1))
		for y: float in [ARM_LOW_Y, ARM_HIGH_Y]:
			_box(st, Vector3(hx, y + ARM_T * 0.5, face + 0.001 + (SERVICE_OUT - 0.001) * 0.5), Vector3(0.04, ARM_T, SERVICE_OUT - 0.001), STEEL_DARK, Vector3(0, 0, -1))
		_end("hanger", place, Vector3(hx, 0.0, face), n, true)
		hx += HANGER_PITCH
	# The tray on the upper arms: a floor and two lips.
	_begin()
	var tl := tray_x1 - x0
	var tc := (x0 + tray_x1) * 0.5
	_box(st, Vector3(tc, TRAY_Y + 0.007, face + (TRAY_IN + TRAY_OUT) * 0.5), Vector3(tl, 0.012, TRAY_OUT - TRAY_IN), STEEL)
	for z: float in [TRAY_IN + 0.005, TRAY_OUT - 0.005]:
		_box(st, Vector3(tc, TRAY_Y + 0.013 + LIP_H * 0.5, face + z), Vector3(tl, LIP_H, 0.01), STEEL)
	_end("tray", place, at, n, true)
	# The pipes on the lower arms, each turned up into the ceiling at the run's end when it has one.
	for p: Vector2 in [PIPE_THICK, PIPE_THIN]:
		var col := PIPE_GREY if p == PIPE_THICK else STEEL_DARK
		var y := ARM_LOW_Y + ARM_T + p.y
		var run_end := x1 - p.y if riser else x1
		_begin()
		_frustum(st, Vector3(x0, y, face + p.x), Vector3(run_end, y, face + p.x), p.y, p.y, PIPE_SIDES, col, Color(0, 0, 0, 0))
		if riser:
			var rx := x1 - p.y
			_frustum(st, Vector3(rx, y - p.y, face + p.x), Vector3(rx, top, face + p.x), p.y, p.y, PIPE_SIDES, col, Color(0, 0, 0, 0))
			_disc(st, Vector3(rx, y - p.y, face + p.x), Vector3.DOWN, p.y, PIPE_SIDES, col)
		_end("pipe", place, at, n, true)

# --- the bank room's panelling --------------------------------------------------------------------------------------

## The wainscot and the cornice on the customer side: the west wall (face x0), the north wall (face z0) and the east wall
## (face x1), from the north wall to `counter` less COUNTER_GAP.
func _panelling(x0: float, x1: float, z0: float, counter: float) -> void:
	var zc := counter - COUNTER_GAP
	# The north wall: either side of the door and its open leaf (hinged on the east side, prison_view.gd _bank_room).
	var door_x := (Prison.BANK_DOOR_X + 0.5) * S
	var east_end := x1 - CORNER_KEEP
	_wainscot(Vector3(0, 0, z0), Vector3(0, 0, 1), x0 + 0.001, door_x - DOOR_KEEP_FREE)
	_wainscot(Vector3(0, 0, z0), Vector3(0, 0, 1), door_x + DOOR_KEEP_HINGE, east_end)
	# The west wall, butting the north wall's panels.
	_wainscot(Vector3(x0, 0, 0), Vector3(1, 0, 0), z0 + PANEL_OUT, zc)
	# The east wall: between the report board, the notice and the counter.
	var keep: Array[Vector2] = []
	for key: String in ["report_board", "remission_notice"]:
		var mi: MeshInstance3D = _view.get(key)
		if mi == null or not mi.mesh is QuadMesh:
			continue
		var half := (mi.mesh as QuadMesh).size.x * 0.5 + 0.05 + BOARD_KEEP
		keep.append(Vector2(mi.position.z - half, mi.position.z + half))
	var from := z0 + 0.001
	var spans: Array[Vector2] = []
	keep.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	for kz: Vector2 in keep:
		if kz.x > from:
			spans.append(Vector2(from, minf(kz.x, zc)))
		from = maxf(from, kz.y)
	spans.append(Vector2(from, zc))
	for sp: Vector2 in spans:
		_wainscot(Vector3(x1, 0, 0), Vector3(-1, 0, 0), sp.x, sp.y)
	# The cornice: the north wall whole, the side walls from it to the counter's fascia (which reaches the ceiling).
	var fascia := counter + 0.24
	_cornice(Vector3(0, 0, z0), Vector3(0, 0, 1), x0 + 0.001, x1 - 0.001)
	_cornice(Vector3(x0, 0, 0), Vector3(1, 0, 0), z0 + CORNICE_OUT, fascia)
	_cornice(Vector3(x1, 0, 0), Vector3(-1, 0, 0), z0 + CORNICE_OUT, fascia)

## A point `out` off the wall whose face passes through `face` facing `n`, at `s` along it (x for a wall facing z, z for
## a wall facing x) and height `y`.
static func _on_wall(face: Vector3, n: Vector3, s: float, out: float, y: float) -> Vector3:
	if absf(n.z) > 0.5:
		return Vector3(s, y, face.z + n.z * out)
	return Vector3(face.x + n.x * out, y, s)

## A box on such a wall: from s0 to s1 along it, out0 to out1 off it, y0 to y1 up.
func _wall_box(st: SurfaceTool, face: Vector3, n: Vector3, s0: float, s1: float, out0: float, out1: float, y0: float, y1: float, col: Color) -> void:
	var c := _on_wall(face, n, (s0 + s1) * 0.5, (out0 + out1) * 0.5, (y0 + y1) * 0.5)
	var along := Vector3(0, 0, 1) if absf(n.z) < 0.5 else Vector3(1, 0, 0)
	_box(st, c, along * (s1 - s0) + n.abs() * (out1 - out0) + Vector3(0, y1 - y0, 0), col, -n)

## One stretch of wainscot from s0 to s1: the dark field, a foot, a top rail, the brass cap at the paint line, and stiles
## at both ends and evenly between.
func _wainscot(face: Vector3, n: Vector3, s0: float, s1: float) -> void:
	if s1 - s0 < PANEL_MIN:
		return
	var st := _st_wall
	var at := _on_wall(face, n, s0, 0.0, 0.0)
	_begin()
	# The field stops just short of the ends, so its end faces never share a plane with the foot's or a stile's.
	_wall_box(st, face, n, s0 + 0.002, s1 - 0.002, 0.001, 0.02, 0.0, PANEL_TOP - 0.06, WOOD_DARK)
	_wall_box(st, face, n, s0, s1, 0.001, 0.035, 0.0, 0.14, WOOD_FOOT)
	_wall_box(st, face, n, s0, s1, 0.001, 0.03, PANEL_TOP - 0.17, PANEL_TOP - 0.05, WOOD_RAIL)
	_wall_box(st, face, n, s0, s1, 0.001, PANEL_OUT - 0.005, PANEL_TOP - 0.052, PANEL_TOP, BRASS)
	var panels := maxi(1, roundi((s1 - s0) / STILE_PITCH))
	var w := 0.07
	for i in panels + 1:
		var s := lerpf(s0 + w * 0.5, s1 - w * 0.5, float(i) / float(panels))
		_wall_box(st, face, n, s - w * 0.5, s + w * 0.5, 0.001, 0.03, 0.14, PANEL_TOP - 0.17, WOOD_RAIL)
	_end("wainscot", "bank", at, n, false)

## A plain dark wood cornice from s0 to s1 where the wall meets the ceiling.
func _cornice(face: Vector3, n: Vector3, s0: float, s1: float) -> void:
	if s1 - s0 < PANEL_MIN:
		return
	_begin()
	var top := Level.LH - 0.003
	_wall_box(_st_high, face, n, s0, s1, 0.001, CORNICE_OUT, top - CORNICE_H, top, WOOD_DARK)
	_end("cornice", "bank", _on_wall(face, n, s0, 0.0, 0.0), n, true)

# --- records ---------------------------------------------------------------------------------------------------------

func _begin() -> void:
	_cur = AABB()
	_cur_any = false

func _grow(p: Vector3) -> void:
	if not _cur_any:
		_cur = AABB(p, Vector3.ZERO)
		_cur_any = true
	else:
		_cur = _cur.expand(p)

func _end(kind: String, place: String, face: Vector3, n: Vector3, high: bool) -> void:
	if not _cur_any:
		return
	records.append({"kind": kind, "place": place, "aabb": _cur, "face": face, "n": n, "high": high})

# --- geometry --------------------------------------------------------------------------------------------------------

const FACES := [
	[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
	[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
	[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP],
]

## One triangle facing `n`, wound so that side is its front.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var pts: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).dot(n) > 0.0:
		pts = [a, c, b]
	for p: Vector3 in pts:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(p)
		_grow(p)

func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, col: Color) -> void:
	_tri(st, p0, p1, p2, n, col)
	_tri(st, p0, p2, p3, n, col)

## An axis-aligned box.
## A face whose normal is `skip` (the one lying on a wall), or a top lying on the ceiling, is left out.
func _box(st: SurfaceTool, centre: Vector3, size: Vector3, col: Color, skip: Vector3 = Vector3.ZERO) -> void:
	var h := size * 0.5
	for f: Array in FACES:
		var n: Vector3 = f[0]
		if n == skip or (n == Vector3.UP and centre.y + h.y > Level.LH - 0.005):
			continue
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := centre + n * h
		var du := u * h
		var dv := v * h
		_quad(st, c - du - dv, c + du - dv, c + du + dv, c - du + dv, n, col)

## Two unit vectors square to `axis` and to each other.
static func _across(axis: Vector3) -> Array[Vector3]:
	var e1 := axis.cross(Vector3.UP)
	if e1.length() < 0.1:
		e1 = axis.cross(Vector3.RIGHT)
	e1 = e1.normalized()
	var e2 := axis.cross(e1).normalized()
	var out: Array[Vector3] = [e1, e2]
	return out

## A tube from `a` (radius ra) to `b` (radius rb), `sides` flat sides, open at both ends: its outside in `col`, and its
## inside in `inner` unless that is fully clear.
func _frustum(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col: Color, inner: Color) -> void:
	var axis := (b - a).normalized()
	var e: Array[Vector3] = _across(axis)
	var e1: Vector3 = e[0]
	var e2: Vector3 = e[1]
	for i in sides:
		var t0 := TAU * float(i) / float(sides)
		var t1 := TAU * float(i + 1) / float(sides)
		var r0 := e1 * cos(t0) + e2 * sin(t0)
		var r1 := e1 * cos(t1) + e2 * sin(t1)
		var nm := (r0 + r1).normalized()
		var p0 := a + r0 * ra
		var p1 := a + r1 * ra
		var p2 := b + r1 * rb
		var p3 := b + r0 * rb
		_quad(st, p0, p1, p2, p3, nm, col)
		if inner.a > 0.0:
			_quad(st, p0, p1, p2, p3, -nm, inner)

## A flat disc round `centre` square to `nm`, facing `nm`.
func _disc(st: SurfaceTool, centre: Vector3, nm: Vector3, r: float, sides: int, col: Color) -> void:
	var e: Array[Vector3] = _across(nm.normalized())
	var e1: Vector3 = e[0]
	var e2: Vector3 = e[1]
	for i in sides:
		var t0 := TAU * float(i) / float(sides)
		var t1 := TAU * float(i + 1) / float(sides)
		_tri(st, centre, centre + (e1 * cos(t0) + e2 * sin(t0)) * r, centre + (e1 * cos(t1) + e2 * sin(t1)) * r, nm.normalized(), col)

## The two meshes: the overhead pieces glowing as much as the ceiling, the panelling plainly lit. No shadow, no texture.
func _commit() -> void:
	for pair: Array in [[_st_high, "Prison_fd_overhead", self_light], [_st_wall, "Prison_fd_walls", 0.0]]:
		var st: SurfaceTool = pair[0]
		st.index()
		var mesh := st.commit()
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = str(pair[1])
		mi.mesh = mesh
		mi.material_override = Level.prop_material(Color.WHITE, null, true, 0.0, float(pair[2]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lv.add_child(mi)
	_st_high = null
	_st_wall = null
