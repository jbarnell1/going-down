# DR5: the Arboretum's hall dressed (looks only; client/arboretum_view.gd calls build() once the garden is drawn).
# The garden itself carries the floor's rules and tells (the surfaces, the twig falls under their dead trees, the
# landmarks and their lamps, the hides, the snare and the roost), so the ground and the clearings are left alone.
# What was bare is the building round the garden: the painted sky was a flat glowing sheet and the hall's walls were
# more sky. Four pieces, all dark, in one plain lit material:
#  - The roof frame (_frame): a steel beam under every seam of the painted sky, the same depth and flange both ways, up
#    against the sky, so the roof gives no direction. Seen from below they are black lines against the dusk.
#  - Sprinkler mains (_sprinklers): a thin pipe across the middle of every row of sky panels, hung on rods from the
#    beams, with small pendant heads at even spacing (the garden is kept alive by sprinklers).
#  - Wall columns (_columns): a steel column against the painted wall under every beam end, standing inside the hedge
#    ring, and a ring beam round the top of all four walls where they meet the sky.
#  - The pavilion's rainwater goods (_pavilion): a half-round gutter under the roof's front edge and a downpipe with
#    clips and a shoe at each front corner, flush to the brick (within REACH of the wall).
#
# Nothing here is a rule and nothing can be walked into, stood under at body height, hidden behind or seen through:
# every vertex is either overhead (at least OVERHEAD_MIN up: over every tree, and over the roost's circling birds,
# which keep under its FLY_CEILING), or inside the hedge ring round the garden (thicket, wall for the rules), or within
# REACH of the pavilion's walls inside the landing's clearing. No collision, no light, no glow, no shadow: one lit
# StandardMaterial3D with dark vertex colours, so the pieces are silhouettes against the sky, lit only by the dusk
# and the lamps already there, and black in the blackout. Nothing on the ground, nothing pale, no text.
# Uniform over the hall (the frame and pipes follow the sky's own seams), so no piece marks a place: the landmarks stay
# the only things to steer by. No randomness at all: placed from the plan's geometry only, the same on every screen.
#
# Dangers: snares and roosts are placed on open garden cells outside every landmark's clearing; the snare's tree is
# under 4 m and the roost's birds under FLY_CEILING. So by construction no piece can meet one, and no keep-clear zone
# (and no gap that could become a hint) is needed (tests/test_arboretum_floor_dress.gd proves it on placed dangers).
extends RefCounted

const Arboretum = preload("res://sim/arboretum.gd")
const Floor = preload("res://sim/floor.gd")
const RoostView = preload("res://client/dangers/roost_view.gd")

## Off for the tests that compare the floor with and without this dressing.
static var enabled := true

const S := 2.0
## The painted sky's height and its panels: the sky texture's seams cut the hall into PANELS by PANELS squares.
const SKY_H := 12.0
const PANELS := 8
## Nothing overhead comes lower than this (m): over the tallest tree and the roost's circling birds.
const OVERHEAD_MIN := 10.9
## Main beams (north-south): depth from the sky, bottom flange width and thickness, web width.
const MAIN_DEPTH := 0.55
const MAIN_FLANGE := 0.36
const FLANGE_T := 0.05
const WEB := 0.09
## Cross beams (east-west), between the main beams: the same size as the main beams, so the two directions cannot be
## told apart from below (an unequal grid would point along the hall).
const CROSS_DEPTH := 0.55
const CROSS_FLANGE := 0.36
## Sprinkler mains: the pipe's middle height and radius, hanger rod radius, heads per panel, drop length, head radius.
const PIPE_Y := 11.2
const PIPE_R := 0.06
const ROD_R := 0.015
const HEADS := 4
const DROP := 0.17
const HEAD_R := 0.07
## Wall columns: across the wall, out from it; the ring beam's depth and how far out it stands.
const COL_W := 0.4
const COL_D := 0.32
const RING_DEPTH := 0.4
const RING_OUT := 0.34
## North wall: no column within this of the lift's middle (the car and the pavilion's back stand there).
const LIFT_CLEAR := 5.0
## The pavilion's fittings: no farther than this out from its brick (the furniture rule's reach, arboretum_dress.gd).
const REACH := 0.15
const GUTTER_R := 0.065
const DOWN_R := 0.045
## Colours: the steel, the pipes, the pavilion's painted iron. All dark.
const C_STEEL := Color(0.075, 0.08, 0.09)
const C_PIPE := Color(0.11, 0.1, 0.095)
const C_GUTTER := Color(0.06, 0.08, 0.07)
## Meshes overhead: one per GROUP cells square.
const GROUP := 12

var v: Node3D
var lv: Level
var fp: Floor.FloorPlan
var records: Array[Dictionary] = []
var _sts := {}
var _mat: StandardMaterial3D

## Dresses the hall round the garden of `view` (client/arboretum_view.gd). Returns the records of what was drawn.
static func build(view: Node3D) -> Array[Dictionary]:
	if not enabled or view == null:
		return []
	var k := new()
	k.v = view
	k.lv = view.get(&"lv")
	k.fp = view.get(&"fp")
	if k.lv == null or k.fp == null:
		return []
	k._frame()
	k._sprinklers()
	k._columns()
	k._pavilion()
	k._commit()
	k.lv.set_meta(&"arboretum_dr5", k.records)
	return k.records

## The hall's size (m) and where its painted walls stand (client/arboretum_view.gd _sky).
static func hall() -> Dictionary:
	var w := Arboretum.W * S
	var h := Arboretum.H * S
	return {"w": w, "h": h, "x0": (Arboretum.X0 - 1) * S, "x1": (Arboretum.X1 + 2) * S,
		"z0": minf((Arboretum.Y0 - 1) * S, -0.05), "z1": (Arboretum.Y1 + 2) * S}

## The seams' positions along one side of the sky (m), the hall's own edges left out.
static func seams(span: float) -> Array[float]:
	var out: Array[float] = []
	for k in range(1, PANELS):
		out.append(span * k / PANELS)
	return out

func _record(kind: String, at: Vector3, extra := {}) -> void:
	var r := {"kind": kind, "at": at}
	r.merge(extra, true)
	records.append(r)

# --- the roof frame -------------------------------------------------------------------------------------------------

## A main beam under every north-south seam, the full depth of the hall; a cross beam under every east-west seam
## between each pair of main beams (and out to the walls).
func _frame() -> void:
	var hd := hall()
	var w: float = hd["w"]
	var h: float = hd["h"]
	var xs := seams(w)
	var zs := seams(h)
	var top := SKY_H - 0.003
	for x in xs:
		_ibeam(Vector3(x, top, 0.0), Vector3(x, top, h), MAIN_DEPTH, MAIN_FLANGE)
		_record("beam", Vector3(x, top - MAIN_DEPTH, h * 0.5), {"x": x})
	var stops: Array[float] = [0.0]
	stops.append_array(xs)
	stops.append(w)
	for z in zs:
		for i in stops.size() - 1:
			var a := stops[i] + (WEB * 0.5 if i > 0 else 0.0)
			var b := stops[i + 1] - (WEB * 0.5 if i + 1 < stops.size() - 1 else 0.0)
			_ibeam(Vector3(a, top, z), Vector3(b, top, z), CROSS_DEPTH, CROSS_FLANGE)
		_record("cross", Vector3(w * 0.5, top - CROSS_DEPTH, z), {"z": z})

## A steel beam hung from `a` to `b` (both on the sky's underside): a web down to a bottom flange.
func _ibeam(a: Vector3, b: Vector3, depth: float, flange: float) -> void:
	var along := (b - a).normalized()
	var across := Vector3(-along.z, 0, along.x)
	var mid := (a + b) * 0.5
	var len := a.distance_to(b)
	var st := _st(mid)
	var col := C_STEEL
	_box(st, mid + Vector3.DOWN * (depth - FLANGE_T) * 0.5, along * len * 0.5, across * WEB * 0.5, Vector3.UP * (depth - FLANGE_T) * 0.5, col * 1.15)
	_box(st, mid + Vector3.DOWN * (depth - FLANGE_T * 0.5), along * len * 0.5, across * flange * 0.5, Vector3.UP * FLANGE_T * 0.5, col)

# --- the sprinkler mains --------------------------------------------------------------------------------------------

## A pipe across the middle of every row of panels (east-west), hung on a rod from each main beam it passes, with
## HEADS pendant heads in each panel at even spacing.
func _sprinklers() -> void:
	var hd := hall()
	var w: float = hd["w"]
	var h: float = hd["h"]
	var panel := h / PANELS
	var xs := seams(w)
	var beam_bottom := SKY_H - MAIN_DEPTH
	for row in PANELS:
		var z := panel * (row + 0.5)
		var y := PIPE_Y
		var a := Vector3(RING_OUT + 0.05, y, z)
		var b := Vector3(w - RING_OUT - 0.05, y, z)
		_pipe(a, b, PIPE_R, C_PIPE, 6)
		for x in xs:
			_pipe(Vector3(x, y + PIPE_R, z), Vector3(x, beam_bottom, z), ROD_R, C_PIPE * 0.8, 4)
		var pw := w / PANELS
		for col in PANELS:
			for k in HEADS:
				var x := pw * col + pw * (k + 0.5) / HEADS
				var head := Vector3(x, y - PIPE_R - DROP, z)
				_pipe(Vector3(x, y - PIPE_R * 0.5, z), head, 0.02, C_PIPE, 4)
				_disc(head, HEAD_R, C_PIPE * 1.3)
				_record("head", head)
		_record("main", Vector3(w * 0.5, y, z), {"z": z})

# --- the wall columns and the ring beam -----------------------------------------------------------------------------

## A column against each painted wall at every seam (none on the north wall by the lift), and a ring beam round the
## top of the four walls.
func _columns() -> void:
	var hd := hall()
	var x0: float = hd["x0"]
	var x1: float = hd["x1"]
	var z0: float = hd["z0"]
	var z1: float = hd["z1"]
	var lift_x := (fp.landing.x + 0.5) * S
	var top := SKY_H - RING_DEPTH
	for x in seams(float(hd["w"])):
		if absf(x - lift_x) > LIFT_CLEAR:
			_column(Vector3(x, 0, z0 + COL_D * 0.5 + 0.01), Vector3(1, 0, 0), top)
		_column(Vector3(x, 0, z1 - COL_D * 0.5 - 0.01), Vector3(1, 0, 0), top)
	for z in seams(float(hd["h"])):
		_column(Vector3(x0 + COL_D * 0.5 + 0.01, 0, z), Vector3(0, 0, 1), top)
		_column(Vector3(x1 - COL_D * 0.5 - 0.01, 0, z), Vector3(0, 0, 1), top)
	# The ring beam: along each wall, RING_OUT deep from it, from the sky down RING_DEPTH.
	var y := SKY_H - 0.003 - RING_DEPTH * 0.5
	var sides := [[Vector3(x0, y, z0 + RING_OUT * 0.5), Vector3(x1, y, z0 + RING_OUT * 0.5)],
		[Vector3(x0, y, z1 - RING_OUT * 0.5), Vector3(x1, y, z1 - RING_OUT * 0.5)],
		[Vector3(x0 + RING_OUT * 0.5, y, z0), Vector3(x0 + RING_OUT * 0.5, y, z1)],
		[Vector3(x1 - RING_OUT * 0.5, y, z0), Vector3(x1 - RING_OUT * 0.5, y, z1)]]
	for s: Array in sides:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var along := (b - a).normalized()
		var across := Vector3(-along.z, 0, along.x)
		var mid := (a + b) * 0.5
		var len := a.distance_to(b)
		# Cut into pieces a GROUP long, so each mesh keeps to its own part of the hall.
		var n := maxi(1, ceili(len / (GROUP * S)))
		for i in n:
			var c := a + along * len * (i + 0.5) / n
			_box(_st(c, "w"), c, along * len * 0.5 / n, across * RING_OUT * 0.5, Vector3.UP * RING_DEPTH * 0.5, C_STEEL)
		_record("ring", mid)

func _column(foot: Vector3, along_wall: Vector3, top: float) -> void:
	var out := Vector3(-along_wall.z, 0, along_wall.x)
	var c := foot + Vector3.UP * top * 0.5
	_box(_st(c, "w"), c, along_wall * COL_W * 0.5, out * COL_D * 0.5, Vector3.UP * top * 0.5, C_STEEL * 1.1)
	_record("column", c, {"foot": foot})

# --- the pavilion's rainwater goods ---------------------------------------------------------------------------------

## A half-round gutter under the front edge of the pavilion's roof and a downpipe at each front corner, with three
## clips and a shoe that turns out at its foot. All within REACH of the brick.
func _pavilion() -> void:
	var lx := fp.landing.x
	var x0 := (lx - 1) * S
	var x1 := (lx + 2) * S
	var z1 := (Arboretum.Y0 + 2) * S
	var t := 0.16
	var face := z1 + t * 0.5
	var off := 0.065
	var gy := 2.9
	var gz := face + off
	_pipe(Vector3(x0 - t * 0.5, gy, gz), Vector3(x1 + t * 0.5, gy, gz), GUTTER_R, C_GUTTER, 6)
	_record("gutter", Vector3((x0 + x1) * 0.5, gy, gz))
	for x: float in [x0 + 0.06, x1 - 0.06]:
		var foot := Vector3(x, 0.2, gz)
		_pipe(foot, Vector3(x, gy, gz), DOWN_R, C_GUTTER, 6)
		for y: float in [0.8, 1.6, 2.4]:
			_box(_st(foot, "p"), Vector3(x, y, face + 0.035), Vector3(DOWN_R + 0.015, 0, 0), Vector3(0, 0, 0.035), Vector3(0, 0.025, 0), C_GUTTER * 0.8)
		# The shoe: turns out from the wall to throw the water clear.
		_pipe(foot, Vector3(x, 0.08, face + REACH - DOWN_R - 0.01), DOWN_R, C_GUTTER, 6)
		_record("downpipe", foot, {"x": x})

# --- geometry -------------------------------------------------------------------------------------------------------

## The SurfaceTool for a point: overhead by GROUP square, the walls' ("w") the same, the pavilion's ("p") one.
func _st(at: Vector3, what := "o") -> SurfaceTool:
	var key := "%s_%d_%d_adr5" % [what, floori(at.x / (S * GROUP)), floori(at.z / (S * GROUP))] if what != "p" else "p_adr5"
	if not _sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[key] = st
	return _sts[key]

## A box round `c` with half-extents along the three given axes (all six faces).
func _box(st: SurfaceTool, c: Vector3, u: Vector3, w: Vector3, h: Vector3, col: Color) -> void:
	var axes := [[u, w, h], [-u, h, w], [w, h, u], [-w, u, h], [h, u, w], [-h, w, u]]
	for f: Array in axes:
		var n: Vector3 = f[0]
		var a: Vector3 = f[1]
		var b: Vector3 = f[2]
		var o := c + n
		var nn := n.normalized()
		# Wind each face so it faces out.
		var p := [o - a - b, o + a - b, o + a + b, o - a + b]
		if (p[1] - p[0]).cross(p[2] - p[0]).dot(nn) > 0.0:
			p = [p[0], p[3], p[2], p[1]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nn)
			st.set_color(col)
			st.add_vertex(p[i])

## A round pipe from `a` to `b` of `sides` facets.
func _pipe(a: Vector3, b: Vector3, r: float, col: Color, sides: int) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.FORWARD if absf(axis.dot(Vector3.UP)) > 0.98 else Vector3.UP
	var u := ref.cross(axis).normalized()
	var w := u.cross(axis).normalized()
	var st := _st((a + b) * 0.5, "p" if a.y < 4.0 else "o")
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := u * cos(a0) + w * sin(a0)
		var d1 := u * cos(a1) + w * sin(a1)
		var n := (d0 + d1).normalized()
		var p := [a + d0 * r, a + d1 * r, b + d1 * r, b + d0 * r]
		if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0:
			p = [p[0], p[3], p[2], p[1]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(p[k])

## A flat hexagon facing down at `at` (a sprinkler head's deflector).
func _disc(at: Vector3, r: float, col: Color) -> void:
	var st := _st(at)
	for i in 6:
		var p0 := at + Vector3(cos(TAU * i / 6.0), 0, sin(TAU * i / 6.0)) * r
		var p1 := at + Vector3(cos(TAU * (i + 1) / 6.0), 0, sin(TAU * (i + 1) / 6.0)) * r
		for q: Vector3 in [at, p0, p1]:
			st.set_normal(Vector3.DOWN)
			st.set_color(col)
			st.add_vertex(q)

## The one material every piece is drawn in: lit, dark vertex colours, no texture, no emission.
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	m.metallic_specular = 0.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _commit() -> void:
	_mat = material()
	for key: String in _sts:
		var st: SurfaceTool = _sts[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = st.commit()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.add_child(mi)
	_sts.clear()
