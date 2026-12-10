# DR6: the Reactor's turbine hall and control gallery dressed (looks only; client/station_view.gd calls build() once the
# station is drawn). The station was already dressed (AR1 client/station_dress.gd: pipes, growths, frames, kerbs, beams,
# walk lines, signs, the rotor; LA7 client/station_rooms.gd: the side rooms). What stayed bare (.local audit DR6):
#  - the turbine hall read as a long low corridor: nothing said "a hall where turbines were lifted";
#  - the control gallery, a named room of the design, was an empty box behind the wired glass.
# Four pieces in dull paint, in one material of their own:
#  - Crane runways (_runways): a steel runway girder along the top of each long wall of the hall, carried on knee
#    brackets under the ceiling beams' ends, with an end stop at each end.
#  - The crane (_crane): the hall's maintenance crane parked at the rotor's end, hung under the two runways: two end
#    carriages, a twin girder bridge across the hall and its trolley on top. Nothing hangs from it (no hook, no rope).
#  - Instrument boards (_boards): the gallery's back wall carries a run of panel boards: bays split by dark seams, each
#    with dead gauges (needles at rest), a painted line diagram and a row of black switches. No lamps, no words.
#  - The control desk (_desk): a narrow sloping desk on the low wall under the wired glass, with black knobs.
#
# Nothing here is a rule and nothing can be walked into, hidden behind or seen through:
#  - overhead pieces lie wholly above HIGH (over every point of a figure the rules look at, over the doors' heads and
#    the wired glass's head), on the hall's side of its walls and within RUNWAY_OUT of a wall, or in the crane's bay;
#  - wall pieces stand at most PROUD out from a wall's face (inside the station's own wall band: bodies keep 0.3 m off a
#    wall line), clear of every doorway, and the desk stays under the glass's sill, so the view through it is as it was.
# No collision, no light, no shadow, no text. One material, the game's lit prop shader with the station walls' own
# baked-in light (client/station_view.gd SELF_LIT, as station_surface.gdshader's self_light: the same share of its own
# colour, never more) while the mains are on and none in the cut (set_lit, from the view's _apply on the same frame as
# the walls), so the pieces read as the walls read and go dark with them; in the cut only the emergency lamps and the
# player's own near light show them, as they show the walls. Nothing pale on the floor, nothing hanging, nothing like a lamp, a
# fuse, a socket or the cassette; the cabinet stays the only box of its kind on the floor.
# Placed from the plan's geometry and anchors only, no randomness: the same on every screen, mirrored with the plan.
#
# Dangers on this floor: the grabber hangs only over the hall's inner cells, off its centre line, never in its first
# row (sim/dangers/grabber.gd candidate_ok), so it is always more than GRABBER_CLEAR from a runway and from the crane;
# the steam's hall jet crosses the hall at a row at least two rows from its end (sim/dangers/steam.gd hall_bands) at
# the steam main's height, below the runways, and its crawl jet is in the crawl, where nothing here goes. So no
# keep-clear zone is drawn (and no gap can hint at anything); tests/test_station_floor_dress.gd proves it on placed
# records, and that no bracket stands over a steam jet's band.
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const AnnexView = preload("res://client/annex_view.gd")

## Off for the tests that compare the floor with and without this dressing.
static var enabled := true
## Tests only: one deliberate break by name, to prove the checks.
static var test_break := ""

const S := 2.0
const LH := 3.2
const WALL_HALF := 0.07
## Everything overhead lies wholly above this (m): over a figure (2.6 m), the doors' frames and the glass's head (2.85).
const HIGH := 2.6
## A wall piece stands at most this far out from the wall's face.
const PROUD := 0.16
## The runway girder: its middle's distance from the wall line, its width, its underside and top.
const RUNWAY_D := 0.5
const RUNWAY_W := 0.28
const RUNWAY_LOW := 2.86
const RUNWAY_TOP := 3.05
## Overhead pieces keep within this of a long wall's line (the crane's bay apart).
const RUNWAY_OUT := RUNWAY_D + RUNWAY_W * 0.5 + 0.02
## Brackets: under each ceiling beam's end (client/station_dress.gd _beams: every 4 m from 4 m in), not on the glass.
const BEAM_STEP := 4.0
const BRACKET_LOW := 2.62
## The crane: its bridge's underside and its bay's half depth along the hall.
const CRANE_LOW := 2.62
const CRANE_HALF := 0.75
## How far the grabber's lamp always is from any piece (m, flat).
const GRABBER_CLEAR := 1.5
## The instrument boards: from BOARD_LOW to BOARD_TOP, BOARD_D proud, bays about BAY long.
const BOARD_LOW := 0.8
const BOARD_TOP := 2.0
const BOARD_D := 0.09
const BAY := 1.15
## The desk under the glass: its back top edge under the glass's sill (1.0 m), its front lower edge.
const DESK_TOP := 0.96
const DESK_FRONT := 0.78
const DESK_D := 0.15
## Margins: from a room's corner, from a doorway's row.
const CORNER := 0.3
const DOOR_GAP := 0.2
## Colours (the landing props' material takes them as they are): the station's old green paint on the crane and its
## runways (client/station_dress.gd C_FRAME), the boards' darker green, dead gauges, black switches. All dull.
const C_CRANE := Color(0.46, 0.58, 0.49)
const C_RUNWAY := Color(0.4, 0.5, 0.43)
const C_BOARD := Color(0.3, 0.42, 0.35)
const C_SEAM := Color(0.1, 0.11, 0.11)
const C_BEZEL := Color(0.07, 0.07, 0.07)
const C_FACE := Color(0.66, 0.65, 0.58)
const C_LINE := Color(0.58, 0.64, 0.56)
const C_KNOB := Color(0.06, 0.06, 0.06)

var v: Node3D
var lv: Level
var anchors := {}
var records: Array[Dictionary] = []
var _sts := {}
var _mat: Material

## The walls' baked-in light with the mains and in the cut (client/station_view.gd SELF_LIT, SELF_CUT; a test holds
## them equal).
const OWN_LIT := 0.22
const OWN_CUT := 0.0

## The pieces' material: the prop shader in vertex colours, no texture; its own light is set by set_lit.
static func material() -> ShaderMaterial:
	return Level.prop_material(Color.WHITE, null, true)

## With the mains (on) the pieces carry the walls' baked-in light, in the cut none (called by client/station_view.gd
## _apply whenever the power changes).
static func set_lit(level: Level, on: bool) -> void:
	var m: Variant = level.get_meta(&"station_dr6_mat") if level != null and level.has_meta(&"station_dr6_mat") else null
	if m is ShaderMaterial:
		var own: float = OWN_LIT if on or test_break == "cut" else OWN_CUT
		(m as ShaderMaterial).set_shader_parameter("emit", own)

## Dresses the hall and the gallery of `view` (client/station_view.gd). Returns the records of what was drawn.
static func build(view: Node3D) -> Array[Dictionary]:
	if not enabled or view == null:
		return []
	var lvl: Level = view.get(&"lv")
	var dresser: Node = view.get(&"dresser")
	if lvl == null or dresser == null or str(lvl.plan.get("place", "")) != "reactor":
		return []
	var k := new()
	k.v = view
	k.lv = lvl
	k.anchors = view.get(&"anchors")
	k._mat = material()
	lvl.set_meta(&"station_dr6_mat", k._mat)
	set_lit(lvl, bool(view.call(&"lit")))
	var hall: Rect2 = view.call(&"rect", k.anchors.get("hall"))
	var gal: Rect2 = view.call(&"rect", k.anchors.get("gallery"))
	if not hall.has_area():
		return []
	var zc := crane_z(hall, dresser.get(&"rotor_node"))
	k._runways(hall, zc)
	k._crane(hall, zc)
	if gal.has_area():
		k._boards(hall, gal)
		k._desk(hall, gal)
	k._commit()
	lvl.set_meta(&"station_dr6", k.records)
	return k.records

func _record(kind: String, at: Vector3, extra := {}) -> void:
	var r := {"kind": kind, "at": at}
	r.merge(extra, true)
	records.append(r)

## The edge kind of the vertical cell edge at column line xi (between cells xi - 1 and xi) in row cy, "glass" for the
## wired glass.
func _edge(xi: int, cy: int) -> String:
	if cy < 0 or cy >= lv.H or xi < 0 or xi > lv.W:
		return "none"
	if bool(v.call(&"_glass_edge", 0, Vector2i(xi - 1, cy), Vector2i(xi, cy))):
		return "glass"
	return str((lv.edges[0].vertical as Array)[cy * (lv.W + 1) + xi])

## Spans (z0, z1) along the wall line x = X over rows z0..z1 of a room whose rows' edges are of kind `want`, shrunk
## CORNER from a plain end and DOOR_GAP from a row of any other kind that is a doorway.
func _spans(X: float, row0: int, row1: int, want: String) -> Array[Vector2]:
	var xi := roundi(X / S)
	var out: Array[Vector2] = []
	var cy := row0
	while cy <= row1:
		if _edge(xi, cy) != want:
			cy += 1
			continue
		var start := cy
		while cy + 1 <= row1 and _edge(xi, cy + 1) == want:
			cy += 1
		var z0 := float(start) * S + (DOOR_GAP if start > row0 and _edge(xi, start - 1) == "door" else CORNER)
		var z1 := float(cy + 1) * S - (DOOR_GAP if cy < row1 and _edge(xi, cy + 1) == "door" else CORNER)
		if z1 - z0 > 0.6:
			out.append(Vector2(z0, z1))
		cy += 1
	return out

# --- the crane runways ----------------------------------------------------------------------------------------------

## A runway girder along each long wall of the hall, the hall's whole length, on knee brackets.
func _runways(hall: Rect2, crane: float) -> void:
	for side: Array in [[hall.position.x, 1.0], [hall.end.x, -1.0]]:
		var X: float = side[0]
		var nx: float = side[1]
		var z0 := hall.position.y + WALL_HALF + 0.02
		var z1 := hall.end.y - 0.35
		var c := X + nx * RUNWAY_D
		# A box girder, its underside darker (the flange the crane's wheels run on).
		_abox(Vector3(c, (RUNWAY_LOW + RUNWAY_TOP) * 0.5, (z0 + z1) * 0.5), Vector3(RUNWAY_W, RUNWAY_TOP - RUNWAY_LOW, z1 - z0), C_RUNWAY)
		_abox(Vector3(c, RUNWAY_LOW - 0.01, (z0 + z1) * 0.5), Vector3(RUNWAY_W + 0.04, 0.02, z1 - z0), _dk(C_RUNWAY, 0.6))
		# The end stop at the landing's end: a steel block under the flange.
		_abox(Vector3(c, RUNWAY_LOW - 0.1, z1 - 0.08), Vector3(RUNWAY_W - 0.04, 0.16, 0.16), C_SEAM)
		_record("runway", Vector3(c, RUNWAY_LOW, (z0 + z1) * 0.5), {"x": c, "z0": z0, "z1": z1})
		var z := hall.position.y + BEAM_STEP
		while z < hall.end.y - 0.5:
			var glass := _edge(roundi(X / S), floori(z / S)) == "glass" or _edge(roundi(X / S), floori(z / S) - 1) == "glass"
			if (glass and test_break != "glass") or absf(z - crane) < CRANE_HALF + 0.2:
				z += BEAM_STEP
				continue
			_bracket(X, nx, z)
			z += BEAM_STEP

## A knee bracket at z on the wall line X: a plate on the wall, an arm out under the girder, a strut up to the arm.
func _bracket(X: float, nx: float, z: float) -> void:
	var face := X + nx * WALL_HALF
	var arm_end := X + nx * (RUNWAY_D + RUNWAY_W * 0.5)
	var low := BRACKET_LOW if test_break != "low" else 1.4
	_abox(Vector3(face + nx * 0.01, (low + RUNWAY_LOW) * 0.5, z), Vector3(0.02, RUNWAY_LOW - low, 0.22), C_RUNWAY)
	_abox(Vector3((face + arm_end) * 0.5, RUNWAY_LOW - 0.04, z), Vector3(absf(arm_end - face), 0.08, 0.1), C_RUNWAY)
	# The strut: from the plate's foot to the arm's middle, a square bar.
	var a := Vector3(face + nx * 0.03, low + 0.05, z)
	var b := Vector3(X + nx * RUNWAY_D * 0.8, RUNWAY_LOW - 0.08, z)
	_bar(a, b, 0.06, C_RUNWAY)
	_record("bracket", Vector3(X + nx * 0.3, RUNWAY_LOW, z), {"z": z})

# --- the crane ------------------------------------------------------------------------------------------------------

## Where the crane is parked along the hall: over the rotor when the rotor is low enough, else just in front of it.
static func crane_z(hall: Rect2, rotor: Node3D) -> float:
	var zc := hall.position.y + 1.4
	if rotor != null and rotor.has_meta(&"bounds"):
		var b: AABB = rotor.get_meta(&"bounds")
		zc = b.get_center().z
		if b.end.y > CRANE_LOW - 0.08:
			zc = b.end.z + CRANE_HALF + 0.1
	return clampf(zc, hall.position.y + CRANE_HALF + 0.1, hall.end.y - CRANE_HALF)

## The crane parked at z = zc.
func _crane(hall: Rect2, zc: float) -> void:
	var x0 := hall.position.x + RUNWAY_D
	var x1 := hall.end.x - RUNWAY_D
	# The end carriages under each runway's underside, their wheels dark.
	for x: float in [x0, x1]:
		_abox(Vector3(x, RUNWAY_LOW - 0.12, zc), Vector3(0.32, 0.2, CRANE_HALF * 2.0), _dk(C_CRANE, 0.85))
		for dz: float in [-CRANE_HALF + 0.2, CRANE_HALF - 0.2]:
			_abox(Vector3(x, RUNWAY_LOW - 0.03, zc + dz), Vector3(0.36, 0.06, 0.2), C_SEAM)
	# The twin bridge girders across the hall, hung from the carriages: deep enough to read from the landing.
	for dz: float in [-0.36, 0.36]:
		_abox(Vector3((x0 + x1) * 0.5, CRANE_LOW + 0.16, zc + dz), Vector3(x1 - x0 + 0.32, 0.32, 0.22), C_CRANE)
	# The trolley on the girders at the middle: a frame, the hoist's drum across it, its motor.
	var mx := (x0 + x1) * 0.5
	_abox(Vector3(mx, CRANE_LOW + 0.35, zc), Vector3(1.1, 0.06, 0.96), _dk(C_CRANE, 0.85))
	_drum(Vector3(mx - 0.34, CRANE_LOW + 0.47, zc), Vector3(mx + 0.22, CRANE_LOW + 0.47, zc), 0.09, _dk(C_CRANE, 0.6))
	_abox(Vector3(mx + 0.38, CRANE_LOW + 0.46, zc), Vector3(0.22, 0.18, 0.32), C_SEAM)
	_record("crane", Vector3(mx, CRANE_LOW, zc), {"z": zc})

# --- the gallery ----------------------------------------------------------------------------------------------------

## The gallery's glass wall and back wall: their lines and normals into the gallery.
static func gallery_walls(hall: Rect2, gal: Rect2) -> Dictionary:
	var east := gal.position.x >= hall.end.x - 0.01
	return {"glass": gal.position.x if east else gal.end.x, "glass_n": 1.0 if east else -1.0,
		"back": gal.end.x if east else gal.position.x, "back_n": -1.0 if east else 1.0}

## A run of instrument boards on the gallery's back wall, on its plain stretches.
func _boards(hall: Rect2, gal: Rect2) -> void:
	var w := gallery_walls(hall, gal)
	var X: float = w["back"]
	var nx: float = w["back_n"]
	var face := X + nx * WALL_HALF
	for sp in _spans(X, floori(gal.position.y / S), floori(gal.end.y / S) - 1, "wall"):
		var n := maxi(1, roundi((sp.y - sp.x) / BAY))
		var bay := (sp.y - sp.x) / n
		var d := BOARD_D if test_break != "proud" else 0.6
		_abox(Vector3(face + nx * d * 0.5, (BOARD_LOW + BOARD_TOP) * 0.5, (sp.x + sp.y) * 0.5), Vector3(d, BOARD_TOP - BOARD_LOW, sp.y - sp.x), C_BOARD)
		var front := face + nx * d
		for i in n:
			var z0 := sp.x + bay * i
			var zm := z0 + bay * 0.5
			# The seam between bays, and a top rail.
			if i > 0:
				_abox(Vector3(front + nx * 0.006, (BOARD_LOW + BOARD_TOP) * 0.5, z0), Vector3(0.012, BOARD_TOP - BOARD_LOW, 0.025), C_SEAM)
			# Two gauges, needles at rest.
			for gz: float in [-0.24, 0.24]:
				_gauge(Vector3(front, 1.72, zm + gz * bay / BAY), nx, 0.13)
			# The line diagram: a bus across the bay, a drop to a square breaker, a tee on.
			_flat(Vector3(front, 1.38, zm), nx, 0.018, bay - 0.1, C_LINE)
			_flat(Vector3(front, 1.29, zm - 0.18), nx, 0.18, 0.018, C_LINE)
			_flat(Vector3(front, 1.2, zm - 0.18), nx, 0.07, 0.07, C_LINE)
			_flat(Vector3(front, 1.29, zm + 0.2), nx, 0.18, 0.018, C_LINE)
			_flat(Vector3(front, 1.2, zm + 0.2), nx, 0.07, 0.07, C_LINE)
			# A row of black switches.
			for k in 4:
				_abox(Vector3(front + nx * 0.02, 0.98, zm + (k - 1.5) * 0.2 * bay / BAY), Vector3(0.04, 0.07, 0.05), C_KNOB)
			_record("board", Vector3(front, 1.4, zm))

## A gauge on the board: a dark bezel, a dull face and a dark needle lying at its rest.
func _gauge(at: Vector3, nx: float, r: float) -> void:
	_disc(at + Vector3(nx * 0.012, 0, 0), nx, r, C_BEZEL, 12)
	_disc(at + Vector3(nx * 0.02, 0, 0), nx, r * 0.82, C_FACE, 12)
	# The needle: from the hub down-left to its rest, the same on every gauge (the station is stopped).
	var hub := at + Vector3(nx * 0.024, 0, 0)
	var tip := hub + Vector3(0, -r * 0.45, -r * 0.55 * nx)
	_bar(hub, tip, 0.012, C_BEZEL, true)

## The control desk on the low wall under the wired glass: a sloping face from under the sill out to its front edge, a
## front skirt to the floor, black knobs on the slope.
func _desk(hall: Rect2, gal: Rect2) -> void:
	var w := gallery_walls(hall, gal)
	var X: float = w["glass"]
	var nx: float = w["glass_n"]
	var face := X + nx * WALL_HALF
	for sp in _spans(X, floori(gal.position.y / S), floori(gal.end.y / S) - 1, "glass"):
		var st := _st()
		var top := DESK_TOP if test_break != "high" else 1.3
		var a := Vector3(face, top, sp.x)
		var b := Vector3(face, top, sp.y)
		var c := Vector3(face + nx * DESK_D, DESK_FRONT, sp.y)
		var d := Vector3(face + nx * DESK_D, DESK_FRONT, sp.x)
		var slope_n := Vector3(nx * (top - DESK_FRONT), DESK_D, 0).normalized()
		AnnexView.quad(st, a, b, c, d, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, slope_n, C_BOARD)
		_abox(Vector3(face + nx * (DESK_D - 0.01), DESK_FRONT * 0.5 + 0.06, (sp.x + sp.y) * 0.5), Vector3(0.02, DESK_FRONT - 0.12, sp.y - sp.x), _dk(C_BOARD, 0.8))
		# End cheeks.
		for z: float in [sp.x, sp.y]:
			_abox(Vector3(face + nx * DESK_D * 0.5, (DESK_FRONT + 0.06) * 0.5 + 0.03, z), Vector3(DESK_D, DESK_FRONT - 0.06, 0.03), _dk(C_BOARD, 0.8))
		var z := sp.x + 0.25
		while z < sp.y - 0.2:
			var p := Vector3(face + nx * DESK_D * 0.5, (top + DESK_FRONT) * 0.5, z)
			_abox(p + slope_n * 0.015, Vector3(0.04, 0.04, 0.04), C_KNOB)
			z += 0.3
		_record("desk", Vector3(face, DESK_FRONT, (sp.x + sp.y) * 0.5), {"z0": sp.x, "z1": sp.y})

# --- geometry -------------------------------------------------------------------------------------------------------

## The one SurfaceTool (the pieces are few and the hall's lamps few; tests/test_light_pairs.gd holds the pairs).
func _st(what := "hall") -> SurfaceTool:
	if not _sts.has(what):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[what] = st
	return _sts[what]

## An axis-aligned box round `c`.
func _abox(c: Vector3, size: Vector3, col: Color) -> void:
	AnnexView.box(_st(), Transform3D.IDENTITY, size, c, col)

## A square bar from a to b, `w` across.
func _bar(a: Vector3, b: Vector3, w: float, col: Color, flat := false) -> void:
	var axis := b - a
	var len := axis.length()
	if len < 0.001:
		return
	var y := axis / len
	var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	var xf := Transform3D(Basis(x, y, z), (a + b) * 0.5)
	AnnexView.box(_st(), xf, Vector3(w, len, w * 0.4 if flat else w), Vector3.ZERO, col)

## A flat rectangle on the board facing nx (height h, length along the wall l).
func _flat(at: Vector3, nx: float, h: float, l: float, col: Color) -> void:
	var p := at + Vector3(nx * 0.004, 0, 0)
	AnnexView.quad(_st(), p + Vector3(0, -h * 0.5, -l * 0.5), p + Vector3(0, -h * 0.5, l * 0.5), p + Vector3(0, h * 0.5, l * 0.5), p + Vector3(0, h * 0.5, -l * 0.5),
		Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector3(nx, 0, 0), col)

## A flat n-gon facing nx (x) at `at`.
func _disc(at: Vector3, nx: float, r: float, col: Color, n: int) -> void:
	var st := _st()
	var nn := Vector3(nx, 0, 0)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := at + Vector3(0, cos(a0) * r, sin(a0) * r)
		var p1 := at + Vector3(0, cos(a1) * r, sin(a1) * r)
		# Clockwise seen from the front, as the engine's front faces are (client/annex_view.gd quad).
		var tri: Array[Vector3] = [at, p0, p1]
		if (p0 - at).cross(p1 - at).dot(nn) > 0.0:
			tri = [at, p1, p0]
		for q in tri:
			st.set_normal(nn)
			st.set_color(col)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(q)

## A closed drum along x from a to b.
func _drum(a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var st := _st()
	var n := 10
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector3(0, cos(a0), sin(a0))
		var d1 := Vector3(0, cos(a1), sin(a1))
		var nn := (d0 + d1).normalized()
		AnnexView.quad(st, a + d0 * r, b + d0 * r, b + d1 * r, a + d1 * r, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, nn, col)
		for end: Array in [[a, Vector3.LEFT], [b, Vector3.RIGHT]]:
			var o: Vector3 = end[0]
			var en: Vector3 = end[1]
			var tri: Array[Vector3] = [o, o + d0 * r, o + d1 * r]
			if (tri[1] - o).cross(tri[2] - o).dot(en) > 0.0:
				tri = [o, o + d1 * r, o + d0 * r]
			for q in tri:
				st.set_normal(en)
				st.set_color(col)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(q)

static func _dk(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, c.a)

func _commit() -> void:
	for key: String in _sts:
		var st: SurfaceTool = _sts[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.name = "Station_%s_sdr6" % key
		mi.mesh = st.commit()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.add_child(mi)
	_sts.clear()
