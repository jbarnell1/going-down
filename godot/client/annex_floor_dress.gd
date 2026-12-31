# DR3: the Annex dressed a second time (looks only): a tired office that is the same everywhere.
#  - The wall's paint (paint_wall, into client/annex_view.gd wall_tex): wallpaper above a wooden chair rail, a darker
#    olive paint below it, and a faint yellowing under the ceiling. One picture for every wall of the Annex, at a fixed
#    height over each storey's floor, so every wall in the building wears it alike.
#  - The light fittings (_louvers): the same metal grid under every ceiling panel, drawn into the panels' own meshes
#    (client/annex_view.gd "apanel" chunks), so it glows and dims with them and costs no draw call.
#  - Clocks (_clocks): one on the wall facing the way in at every T-junction, all showing the rooms' one wrong time,
#    each the same size with the same dark rim, big enough to read as a clock from down the corridor.
#  - Sprinkler heads (_sprinklers): a small chrome head in the ceiling at every join between two corridor cells.
#
# The Annex's rule is that nothing in the building helps you find your way: only the crew's marks do. So nothing here is
# placed by position or by the seed: a piece depends only on what the cell it belongs to is like (its sides and what
# lies past them), and every cell of the same make gets the same pieces in the same places of its own frame, whatever
# its turning (tests/test_annex_floor_dress.gd checks it). Nothing tells one corridor, junction or room from another.
#
# Nothing here is a rule and nothing can be walked into, climbed or hidden behind: the paint is the wall's own picture;
# the grids lie flat 2 mm under their panels; the clocks are flat discs 1.2 cm off a wall face, 1.74 to 2.26 m up
# (over the band where the resident's notes go, under the LIFT signs); the sprinklers stand at most SPRINKLER_DROP
# under the ceiling. No collision, no light, no shadow. Nothing is laid on the floor on purpose: it is the crew's, for
# their marks, and the trapdoor's tell in the Annex is the one carpet tile that looks wrong. (The carpet's own shade and
# its trodden ways, client/annex_shade.gd, are the same in every cell of a make and never step at a cell's border.)
#
# Kept clear of the floor's dangers (keep_clear(), called by client/dangers/dangers_view.gd when a record first shows,
# with the zones danger_zones() makes): the clocks and sprinklers are drawn again without any inside a danger's zone.
# Each zone is only as big as what the danger itself shows (the trapdoor's cell inside its walls, the grabber's rose and
# its shade at full swing, a badge door's frame, lamps and notice), and only on the danger's own storey (a trapdoor's
# underside is one ceiling tile in the middle of the cell below, which no sprinkler or clock reaches), so a missing clock
# or sprinkler in the regular pattern never points at a danger from further off. The grids are part of the fittings
# already drawn there and stay (a panel without its grid would point at the danger); they never reach past their panel.
extends RefCounted

const AV = preload("res://client/annex_view.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop

## Off for the tests that compare the Annex with and without this dressing.
static var enabled := true

const S := 2.0
const LH := 3.2
## The drawn wall's face off its line (client/annex_view.gd WALL_T / 2).
const FACE := 0.07

# --- the wall's paint (rows of client/annex_view.gd wall_tex: 128 rows to the storey's 3.2 m, row 0 at the ceiling) --
## The chair rail: its top over the floor, and its rows (a lit top edge, two of the rail, a shadow under it).
const RAIL_TOP := 0.975
const RAIL_ROWS := 4
const RAIL_LIGHT := Color(0.66, 0.58, 0.42)
const RAIL := Color(0.52, 0.44, 0.31)
const RAIL_SHADOW := Color(0.44, 0.39, 0.27)
## The paint under the rail (down to the skirting's own rows, 122 and under, which stay as they were).
const LOWER := Color(0.7, 0.66, 0.45)
const LOWER_TO_ROW := 121
## Under the ceiling: a darker line at the top, then yellowing fading out over YELLOW_ROWS rows.
const CORNICE := Color(0.62, 0.56, 0.38)
const YELLOW_ROWS := 14
const YELLOW := Color(0.86, 0.74, 0.42)

# --- the fittings' grids -----------------------------------------------------------------------------------------
## Each panel (client/annex_view.gd _panel: 1.2 by 0.6 by 0.03 m, its middle 2 cm under the ceiling) gets a rim and a
## grid of LOUVER_ACROSS by LOUVER_ALONG cells, strips LOUVER_W wide, LOUVER_GAP under its bottom face.
const PANEL_SIZE := Vector2(1.2, 0.6)
const PANEL_BOTTOM := 0.035
const LOUVER_GAP := 0.002
const LOUVER_RIM := 0.035
const LOUVER_W := 0.016
const LOUVER_ALONG := 4
const LOUVER_ACROSS := 2
const LOUVER := Color(0.6, 0.62, 0.6)

# --- clocks and sprinklers ---------------------------------------------------------------------------------------
const CLOCK_Y := 2.0
## The clock's whole radius, its dark rim's width (the face, the rooms' clock picture, fills the rest).
const CLOCK_R := 0.26
const CLOCK_RIM := 0.035
const CLOCK_OFF := 0.012
const CLOCK_SEGMENTS := 20
## The rim's colour (vertex colour on the plain spot): a dark painted bezel round the face.
const CLOCK_RIM_COL := Color(0.09, 0.085, 0.08)
## The clocks' brightness (a little under the rooms' lit clock, so the face is not a white dot), the sprinklers' (vertex
## colour: one material for both).
const CLOCK_BRIGHT := 0.62
const SPRINKLER_BRIGHT := 0.8
## A plain white spot of client/annex_view.gd's atlas (inside the whiteboard), for the sprinklers' faces.
const WHITE_UV := Vector2(245.5 / 256.0, 120.5 / 256.0)
## The meshes: one material, each storey cut into QUARTERS by QUARTERS pieces, so no mesh meets more lamps than the
## renderer pairs with one (tests/test_light_pairs.gd).
const QUARTERS := 2
## A sprinkler: a round plate SPRINKLER_R across at the ceiling and a short head under it, SPRINKLER_DROP deep.
const SPRINKLER_R := 0.04
const SPRINKLER_DROP := 0.045
const SPRINKLER_PLATE := Color(0.86, 0.86, 0.84)
const SPRINKLER_HEAD := Color(0.7, 0.66, 0.5)
const SPRINKLER_SEGMENTS := 8

# --- kept clear of the dangers (m, half the side of a box round a record's spot, on its own storey only) -------------
## The trapdoor: its cell inside the walls (the rules take the whole cell; past the wall is another place).
const KEEP_TRAPDOOR := 0.93
## The grabber: its rose, and its shade (0.4 m the rim's half width) at its full swing toward a target (0.55 m), and a
## hand (client/dangers/grabber_view.gd SWING, assets_src/blender/dangers/grabber.py SHADE_RADIUS).
const KEEP_GRABBER := 1.05
## A badge door: along its wall, the opening, the jambs and the notice beside it, and a hand; across, its lamps on their
## arms either face, and a hand (client/dangers/badge_doors_view.gd).
const KEEP_BADGE_ALONG := 1.45
const KEEP_BADGE_ACROSS := 0.6
## PZ2, the breaker panel and its cabinet: their own width on their wall, and a hand (client/dangers/breakers_view.gd).
const KEEP_BREAKERS := 0.6
## AX1, the desks and the blotter of the two signatures: their width on the wall, and a hand (client/dangers/signatures_view.gd).
const KEEP_SIGNATURES := 0.8
## A kind this file does not know: a wide box, as before.
const KEEP_OTHER := 2.0

## The pieces placed: {kind, level, cell, at (Vector3), aabb}; kept as the level's "annex_dr3" meta.
var records: Array[Dictionary] = []
var v: AV
var _keep: Array = [[], []]
var _sts := {}

# --- the wall's paint ----------------------------------------------------------------------------------------------

## The row of the wall picture at height `h` over the floor (rows run down from the ceiling).
static func row_at(h: float, rows := 128) -> int:
	return clampi(int(floor((1.0 - h / LH) * rows)), 0, rows - 1)

## Paints the scheme into the wall picture `img` (client/annex_view.gd wall_tex, before its mipmaps). Every column the
## same (each pixel keeps only its own grain), so the rail and the paint run level along every wall.
static func paint_wall(img: Image) -> void:
	var rows := img.get_height()
	var cols := img.get_width()
	var r0 := row_at(RAIL_TOP, rows)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3104
	for y in rows:
		for x in cols:
			var c := img.get_pixel(x, y)
			var grain := 1.0 + rng.randf_range(-0.015, 0.015)
			if y == 0:
				c = CORNICE * grain
			elif y <= YELLOW_ROWS:
				c = c.lerp(YELLOW * grain, 0.35 * (1.0 - float(y - 1) / YELLOW_ROWS))
			elif y >= r0 and y < r0 + RAIL_ROWS:
				var k := y - r0
				c = (RAIL_LIGHT if k == 0 else (RAIL_SHADOW if k == RAIL_ROWS - 1 else RAIL)) * grain
			elif y >= r0 + RAIL_ROWS and y <= LOWER_TO_ROW:
				# Under the rail: the lower paint, darkening a little toward the floor as the wall's own grime does.
				var down := float(y - r0 - RAIL_ROWS) / float(maxi(1, LOWER_TO_ROW - r0 - RAIL_ROWS))
				c = LOWER * grain * (1.0 - 0.06 * down)
			else:
				continue
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))

# --- building -------------------------------------------------------------------------------------------------------

## Dresses an Annex view (client/annex_view.gd dress, before its chunks are committed). `zones`: per storey, floor
## rectangles kept clear for the floor's dangers. Returns the records, also kept as the level's "annex_dr3" meta.
static func build(view: AV, zones: Array = [[], []], louvers := true) -> Array[Dictionary]:
	if not enabled or view == null or str(view.lv.plan.get("place", "")) != "annex":
		return []
	var k := new()
	k.v = view
	for l in 2:
		(k._keep[l] as Array).append_array(zones[l] if l < zones.size() else [])
	if louvers:
		await k._louvers()
	if Pace.due(): await Pace.next()
	k._clocks()
	if Pace.due(): await Pace.next()
	k._sprinklers()
	if Pace.due(): await Pace.next()
	k._commit()
	view.lv.set_meta(&"annex_dr3", k.records)
	return k.records

## The floor rectangles kept clear for a "dangers" block's records, per storey: a box round each record's spot sized to
## what that danger shows, on the record's own storey only. Only the records' kind, spot, storey and doorway are read,
## which every screen is sent alike.
static func danger_zones(block: Variant) -> Array:
	var out: Array = [[], []]
	if not block is Dictionary:
		return out
	for r: Variant in (block as Dictionary).get("r", []):
		if not r is Dictionary:
			continue
		var half := Vector2(KEEP_OTHER, KEEP_OTHER)
		match str(r.get("kind", "")):
			"trapdoor":
				half = Vector2(KEEP_TRAPDOOR, KEEP_TRAPDOOR)
			"grabber":
				half = Vector2(KEEP_GRABBER, KEEP_GRABBER)
			"breakers":
				half = Vector2(KEEP_BREAKERS, KEEP_BREAKERS)
			"signatures":
				if str(r.get("state", "")) in ["tray", "carried", "lying", "filed"]:
					continue   # the form itself keeps nothing clear
				half = Vector2(KEEP_SIGNATURES, KEEP_SIGNATURES)
			"badge_doors":
				# Its doorway (n: from cell a to cell b): the wall runs across that step.
				var n: Array = r.get("n", [])
				var across_x := n.size() > 3 and absf(float(n[2]) - float(n[0])) > absf(float(n[3]) - float(n[1]))
				half = Vector2(KEEP_BADGE_ACROSS, KEEP_BADGE_ALONG) if across_x else Vector2(KEEP_BADGE_ALONG, KEEP_BADGE_ACROSS)
		var at := Vector2(float(r.get("x", 0.0)), float(r.get("z", 0.0)))
		var storeys: Array[int] = [clampi(int(r.get("level", 0)), 0, 1)]
		for level: int in storeys:
			(out[level] as Array).append(Rect2(at - half, half * 2.0))
	return out

## Keeps the clocks and sprinklers off the floor's dangers: called with the "dangers" block whenever a record first shows
## (client/dangers/dangers_view.gd). Draws them again without any inside danger_zones(); nothing when those zones are
## the ones already kept clear, or the level has no such dressing.
static func keep_clear(level: Variant, block: Variant) -> void:
	if not level is Level or not (level as Level).has_meta(&"annex_dr3"):
		return
	var lv := level as Level
	var zones := danger_zones(block)
	var sig := str(zones)
	if str(lv.get_meta(&"annex_dr3_zones", str([[], []]))) == sig:
		return
	for c in lv.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_adr3"):
			lv.remove_child(c)
			c.free()
	# The grids are in the panels' meshes and stay; keep their records.
	var grids: Array[Dictionary] = []
	for r: Dictionary in lv.get_meta(&"annex_dr3", []):
		if str(r.kind) == "louver":
			grids.append(r)
	var got: Array[Dictionary] = await build.call(lv.get_meta(&"annex", null) as AV, zones, false)
	grids.append_array(got)
	lv.set_meta(&"annex_dr3", grids)
	lv.set_meta(&"annex_dr3_zones", sig)

func _clear(level: int, r: Rect2) -> bool:
	for z: Rect2 in _keep[level]:
		if z.intersects(r):
			return false
	return true

func _record(kind: String, level: int, cell: Vector2i, at: Vector3, box: AABB) -> void:
	records.append({"kind": kind, "level": level, "cell": cell, "at": at, "aabb": box})

# --- the grids ------------------------------------------------------------------------------------------------------

## Under every panel the view drew (its panel_spots): the rim round its edge and the grid across it, flat, facing down.
func _louvers() -> void:
	for spot: Array in v.panel_spots:
		if Pace.due(): await Pace.next()
		var level: int = spot[0]
		var pos: Vector3 = spot[1]
		var along_x: bool = spot[2]
		var st: SurfaceTool = v._glow_st(level, pos, "apanel")
		var y := pos.y + 0.02 - PANEL_BOTTOM - LOUVER_GAP
		var half := PANEL_SIZE * 0.5
		var strips: Array[Rect2] = []
		# The rim (long sides, then the short ends between them), in the panel's frame (x along its length).
		for s: float in [-1.0, 1.0]:
			strips.append(Rect2(-half.x, s * (half.y - LOUVER_RIM * 0.5) - LOUVER_RIM * 0.5, PANEL_SIZE.x, LOUVER_RIM))
			strips.append(Rect2(s * (half.x - LOUVER_RIM * 0.5) - LOUVER_RIM * 0.5, -half.y + LOUVER_RIM, LOUVER_RIM, PANEL_SIZE.y - 2.0 * LOUVER_RIM))
		# The grid: across the length, then along it.
		for i in range(1, LOUVER_ALONG):
			var u := -half.x + PANEL_SIZE.x * float(i) / LOUVER_ALONG
			strips.append(Rect2(u - LOUVER_W * 0.5, -half.y + LOUVER_RIM, LOUVER_W, PANEL_SIZE.y - 2.0 * LOUVER_RIM))
		for j in range(1, LOUVER_ACROSS):
			var w := -half.y + PANEL_SIZE.y * float(j) / LOUVER_ACROSS
			strips.append(Rect2(-half.x + LOUVER_RIM, w - LOUVER_W * 0.5, PANEL_SIZE.x - 2.0 * LOUVER_RIM, LOUVER_W))
		var lo := Vector3(INF, y, INF)
		var hi := Vector3(-INF, y, -INF)
		for r: Rect2 in strips:
			var pts: Array[Vector3] = []
			for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
				var p := Vector3(pos.x + c.x, y, pos.z + c.y) if along_x else Vector3(pos.x + c.y, y, pos.z + c.x)
				pts.append(p)
				lo = Vector3(minf(lo.x, p.x), y, minf(lo.z, p.z))
				hi = Vector3(maxf(hi.x, p.x), y, maxf(hi.z, p.z))
			AV.quad(st, pts[0], pts[1], pts[2], pts[3], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector3.DOWN, LOUVER)
		_record("louver", level, Vector2i(floori(pos.x / S), floori(pos.z / S)), Vector3(pos.x, y, pos.z), AABB(lo, hi - lo))

# --- clocks ---------------------------------------------------------------------------------------------------------

## At every T-junction (a corridor cell with three ways on along the corridor and a plain wall on the fourth side): a
## clock on that wall, at its middle, facing into the junction. None where furniture stands against it.
func _clocks() -> void:
	var lv := v.lv
	var uv: Rect2 = AV.atlas_uv(AV.ATLAS["clock"])
	for level in 2:
		for y in v.H:
			for x in v.W:
				if lv.kind(level, x, y) != "corridor":
					continue
				var ways := v.exits(level, x, y)
				if ways.size() != 3:
					continue
				var back := Vector2i.ZERO
				for d: Vector2i in AV.DIRS:
					if not ways.has(d):
						back = d
				if v.edge_kind(level, x, y, back) != "wall":
					continue
				var cc := lv.cell_center(level, x, y)
				var out := Vector3(back.x, 0, back.y)
				var at := Vector3(cc.x, level * LH + CLOCK_Y, cc.z) + out * (S * 0.5 - FACE - CLOCK_OFF)
				var along := Vector3(absf(out.z), 0, absf(out.x))
				var foot := Rect2(Vector2(at.x, at.z) - Vector2(along.x, along.z) * CLOCK_R - Vector2(0.02, 0.02), Vector2(along.x, along.z) * CLOCK_R * 2.0 + Vector2(0.04, 0.04))
				if not _clear(level, foot) or held(lv, level, Vector2i(x, y)):
					continue
				_disc(level, at, -out, CLOCK_R - CLOCK_RIM, CLOCK_SEGMENTS, Color(CLOCK_BRIGHT, CLOCK_BRIGHT, CLOCK_BRIGHT), uv)
				_ring(level, at, -out, CLOCK_R - CLOCK_RIM, CLOCK_R, CLOCK_SEGMENTS, CLOCK_RIM_COL)
				var r3 := Vector3(along.x, 1, along.z) * CLOCK_R
				_record("clock", level, Vector2i(x, y), at, AABB(at - r3, r3 * 2.0))

## Whether a piece of the rules' furniture stands in corridor cell `c` (a corridor cupboard: the clock stays off its
## wall). Furniture in rooms never counts, so a junction's clock never depends on what is behind its wall.
static func held(lv: Level, level: int, c: Vector2i) -> bool:
	var cell := Rect2i(c.x * 200, c.y * 200, 200, 200)
	for pc in lv.pieces:
		if int(pc.level) == level and int(pc.room) < 0 and (pc.foot as Rect2i).intersects(cell):
			return true
	return false

# --- sprinklers -----------------------------------------------------------------------------------------------------

## At the middle of every open side between two corridor cells under the same flat ceiling: a round plate flush with
## the ceiling and a short head under it.
func _sprinklers() -> void:
	var lv := v.lv
	for level in 2:
		for y in v.H:
			for x in v.W:
				if lv.kind(level, x, y) != "corridor":
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					var n := Vector2i(x, y) + d
					if lv.kind(level, n.x, n.y) != "corridor" or v.edge_kind(level, x, y, d) != "open":
						continue
					var top := v._ceiling_y(level, x, y) + 0.02
					if not is_equal_approx(top, v._ceiling_y(level, n.x, n.y) + 0.02) or top > level * LH + LH + 0.01:
						continue
					var c := (lv.cell_center(level, x, y) + lv.cell_center(level, n.x, n.y)) * 0.5
					var at := Vector3(c.x, top - 0.002, c.z)
					var foot := Rect2(at.x - SPRINKLER_R, at.z - SPRINKLER_R, SPRINKLER_R * 2.0, SPRINKLER_R * 2.0)
					if not _clear(level, foot):
						continue
					_disc(level, at, Vector3.DOWN, SPRINKLER_R, SPRINKLER_SEGMENTS, SPRINKLER_PLATE * SPRINKLER_BRIGHT, Rect2(WHITE_UV, Vector2.ZERO))
					# The head: a short square stem, its four sides and its bottom.
					var h := 0.008
					var b := Vector3(at.x, top - SPRINKLER_DROP, at.z)
					var st := _st(level, at)
					var hc := SPRINKLER_HEAD * SPRINKLER_BRIGHT
					var wu := WHITE_UV
					# The second layout (sim/annex_wings.gd) has more halls, and so more heads: there it runs to a point.
					var wings := str(lv.plan.get("skeleton", "")) != ""
					if wings:
						_spike(st, at, b, h * 1.4, hc)
					for s: Vector3 in ([] if wings else [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]):
						var t := Vector3(s.z, 0, s.x)
						var f := at + s * h
						var g := b + s * h
						AV.quad(st, f - t * h, f + t * h, g + t * h, g - t * h, wu, wu, wu, wu, s, hc)
					if not wings:
						AV.quad(st, b + Vector3(-h, 0, -h), b + Vector3(h, 0, -h), b + Vector3(h, 0, h), b + Vector3(-h, 0, h), wu, wu, wu, wu, Vector3.DOWN, hc)
					var r3 := Vector3(SPRINKLER_R, 0, SPRINKLER_R)
					_record("sprinkler", level, Vector2i(x, y), at, AABB(b - r3, Vector3(SPRINKLER_R * 2.0, at.y - b.y, SPRINKLER_R * 2.0)))

# --- geometry -------------------------------------------------------------------------------------------------------

## A flat disc of `n` segments round `at`, facing `face`; `uv` maps it onto a round picture of the atlas (of no size:
## one plain spot).
func _disc(level: int, at: Vector3, face: Vector3, r: float, n: int, col: Color, uv: Rect2) -> void:
	var st := _st(level, at)
	var a := Vector3.UP if absf(face.y) < 0.5 else Vector3.BACK
	# Seen from the front: the picture's right is (-face) x a, its top face x right (as annex_view.gd picture()).
	var right := (-face).cross(a).normalized()
	var up := face.cross(right).normalized()
	var mid := uv.get_center()
	for i in n:
		var a0 := TAU * float(i) / n
		var a1 := TAU * float(i + 1) / n
		var p0 := at + (right * cos(a0) + up * sin(a0)) * r
		var p1 := at + (right * cos(a1) + up * sin(a1)) * r
		var u0 := mid + Vector2(cos(a0), -sin(a0)) * uv.size * 0.5
		var u1 := mid + Vector2(cos(a1), -sin(a1)) * uv.size * 0.5
		var pts: Array[Vector3] = [at, p0, p1]
		var uvs: Array[Vector2] = [mid, u0, u1]
		if (p0 - at).cross(p1 - at).dot(face) > 0.0:
			pts = [at, p1, p0]
			uvs = [mid, u1, u0]
		for k in 3:
			st.set_normal(face)
			st.set_color(col)
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])

## A sprinkler's head as a point of four sides, from `at` down to `b`, `w` from its middle to a side at the top: four
## triangles for the stem's ten, and like the stem the same at every quarter turn (nothing here may show a direction).
func _spike(st: SurfaceTool, at: Vector3, b: Vector3, w: float, col: Color) -> void:
	for s: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var t := Vector3(s.z, 0, -s.x)
		var pts: Array[Vector3] = [at + (s - t) * w, at + (s + t) * w, b]
		if (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(s) > 0.0:
			pts = [pts[1], pts[0], b]
		for p in pts:
			st.set_normal(s)
			st.set_color(col)
			st.set_uv(WHITE_UV)
			st.add_vertex(p)

## A flat ring between radii `r0` and `r1` round `at`, facing `face`, one plain colour (the atlas's plain spot).
func _ring(level: int, at: Vector3, face: Vector3, r0: float, r1: float, n: int, col: Color) -> void:
	var st := _st(level, at)
	var a := Vector3.UP if absf(face.y) < 0.5 else Vector3.BACK
	var right := (-face).cross(a).normalized()
	var up := face.cross(right).normalized()
	for i in n:
		var a0 := TAU * float(i) / n
		var a1 := TAU * float(i + 1) / n
		var d0 := right * cos(a0) + up * sin(a0)
		var d1 := right * cos(a1) + up * sin(a1)
		var q: Array[Vector3] = [at + d0 * r0, at + d0 * r1, at + d1 * r1, at + d1 * r0]
		if (q[1] - q[0]).cross(q[2] - q[0]).dot(face) > 0.0:
			q = [q[0], q[3], q[2], q[1]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(face)
			st.set_color(col)
			st.set_uv(WHITE_UV)
			st.add_vertex(q[k])

func _st(level: int, at: Vector3) -> SurfaceTool:
	var side := float(maxi(v.W, v.H)) * S / QUARTERS
	var key := "%d_%d_%d_adr3" % [level, clampi(floori(at.x / side), 0, QUARTERS - 1), clampi(floori(at.z / side), 0, QUARTERS - 1)]
	if not _sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[key] = st
	return _sts[key]

## The material, made once per level (registered with the level's panels, so it falls with the lights).
func _material() -> ShaderMaterial:
	var lv := v.lv
	var key := &"annex_dr3_mat"
	if lv.has_meta(key):
		return lv.get_meta(key)
	var m := ShaderMaterial.new()
	m.shader = load("res://client/annex_flat.gdshader")
	m.set_shader_parameter("tex", AV.atlas_tex())
	m.set_shader_parameter("bright", 1.0)
	# Level.update_lights reads "energy" back every frame: set, never left at the shader's default (read back as null).
	m.set_shader_parameter("energy", 1.0)
	m.set_shader_parameter("haze", AV.HAZE)
	m.set_shader_parameter("haze_density", AV.HAZE_DENSITY)
	lv.panels.append({"mat": m, "dead": false, "k": 1.0})
	lv.set_meta(key, m)
	return m

func _commit() -> void:
	for key: String in _sts:
		var st: SurfaceTool = _sts[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = st.commit()
		mi.material_override = _material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key.begins_with("0_"):
			mi.layers = Level.LOWER_LAYER
		v.lv.add_child(mi)
	_sts.clear()
