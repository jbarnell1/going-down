# T14: the Clinic's flush dressing (looks only): what lies flat on its floor or sits flush in its ceiling.
#  - A painted guide line down the middle of every corridor and the lift's landing, the way a hospital marks its
#    routes, and a round inlay with a plain cross in the middle of the atrium's floor. Near the lift both are clean and
#    whole; with the walk from the lift (Level.corruption, the measure the walls' grime already uses) the paint yellows,
#    is scuffed short and, far out, is worn away in places.
#  - Far from the lift only: ceiling tiles missing (a dark hole flush in the ceiling) with the tile lying on the floor
#    below it, mostly where a lamp still works so it is seen, and dark drag marks along the far corridors.
#
# Nothing here is a rule and nothing here can be walked into or seen past: every piece is a flat sheet at most
# FLOOR_TOP over its floor (under the crew's marks, which lie 2.5 cm up) or at most CEIL_DROP under its ceiling, with
# no collision (the client draws no solids), no light and no shadow. No line between two points the rules look at
# (a figure's feet are 5 cm up, sim/sight.gd) passes through so thin a sheet on a floor or a ceiling. Nothing lies on a
# hide, a findable or the floor in front of either (client/clinic_dress.gd's own keep-out), under any furniture, in a
# doorway's opening or on a stair. tests/test_clinic_floor_dress.gd checks it.
#
# Everything is placed from the plan, the furniture, the lamps the level built, and hashes of the floor's seed and the
# spot, so every screen draws the same; the level's own random stream is never drawn from (the lamps' and the signs'
# draws stay as they were). One material (client/clinic_dress.gd's atlas, its plain white block, coloured per
# vertex), merged into one mesh per GROUP cells square per storey, named like the walls' chunks so the lower storey's
# go on its own layer.
extends RefCounted

const CLINIC_DRESS := preload("res://client/clinic_dress.gd")

## Floor sheets lie this far over the floor at most (m): the crew's marks lie at 2.5 cm and draw over them.
const FLOOR_TOP := 0.016
## Ceiling sheets hang this far under the ceiling at most (m).
const CEIL_DROP := 0.016
## Heights of the layers over the floor: the line, the inlay, the drag marks, a fallen tile (each over the last).
const Y_LINE := 0.008
const Y_INLAY := 0.008
const Y_SMEAR := 0.011
const Y_TILE := 0.014
## The hole's depth under the ceiling.
const Y_HOLE := 0.012
## The guide line's width (m).
const LINE_W := 0.12
## The paint: a hospital blue; the cross in the inlay; worn paint takes on GRIME.
const PAINT := Color(0.16, 0.42, 0.72)
const INLAY_FIELD := Color(0.9, 0.92, 0.9)
const GRIME := Color(0.6, 0.54, 0.36)
const TILE := Color(0.78, 0.77, 0.7)
const HOLE := Color(0.05, 0.045, 0.04)
const SMEAR := Color(0.24, 0.16, 0.11)
## A ceiling tile's edge (m).
const TILE_W := 0.6
## Where the far side starts for holes and fallen tiles, and for drag marks (corruption).
const FAR_HOLES := 0.55
const FAR_SMEARS := 0.7
## Merged per GROUP cells square per storey (client/clinic_dress.gd's own size: few enough lamps meet each mesh).
const GROUP := 6

## Tests only: leaves the Clinic's floor and ceiling undressed.
static var off := false

var lv: Level
var records: Array[Dictionary] = []
var _seed := ""
var _sts := {}
var _keep: Array = [[], []]
var _lamps: Array = [[], []]
var _white := Vector2.ZERO

## Dresses a built Clinic level (furniture, the wall dressing and the lamps are already there). Returns the records,
## also kept as the level's "floor_dressing" meta: [{kind, level, cell, aabb, corr, tint}].
static func build(level: Level) -> Array[Dictionary]:
	if off or str(level.plan.get("place", "clinic")) != "clinic":
		return []
	var k := new()
	k.lv = level
	k._seed = "%s:%s:flush" % [str(level.plan.get("seed", "")), str(level.plan.get("depth", 0))]
	k._white = CLINIC_DRESS.uv("white").get_center()
	k._index()
	k._lines()
	k._inlays()
	k._far_side()
	k._commit()
	level.set_meta(&"floor_dressing", k.records)
	return k.records

## What nothing may lie on, per storey (floor rectangles): every piece of furniture, each hide's and findable's front
## (client/clinic_dress.gd's keep-out), every doorway's opening a step either side; and the working lamps.
func _index() -> void:
	var d := CLINIC_DRESS.new()
	d.lv = lv
	d._index_furniture()
	for l in 2:
		for f: Dictionary in d._furniture[l]:
			(_keep[l] as Array).append((f.rect as Rect2).grow(0.05))
		for f: Dictionary in d._keep[l]:
			(_keep[l] as Array).append((f.rect as Rect2).grow(0.05))
	for dr: Dictionary in lv.plan.doors:
		var a := lv.cell_center(int(dr.level), int(dr.ax), int(dr.ay))
		var b := lv.cell_center(int(dr.level), int(dr.bx), int(dr.by))
		var m := (a + b) * 0.5
		var across := Vector3(absf(b.z - a.z), 0, absf(b.x - a.x)).normalized()
		var thru := (b - a).normalized().abs()
		var lo := m - across * (Level.DOOR_W * 0.5 + 0.1) - thru * 0.6
		var size := across * (Level.DOOR_W + 0.2) + thru * 1.2
		(_keep[int(dr.level)] as Array).append(Rect2(lo.x, lo.z, size.x, size.z))
	for l3: Light3D in lv.main_lights:
		var l := 1 if l3.position.y > Level.LH + 0.1 else 0
		(_lamps[l] as Array).append(Vector2(l3.position.x, l3.position.z))

## A number in [0, 1) from the floor's seed and `key`: the same on every screen.
## The string hash alone leaves keys that differ by one digit close together, so its bits are mixed first.
func _h(key: String) -> float:
	var x := hash(_seed + ":" + key) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (x >> 16) ^ x
	return float(x & 0xFFFFFF) / float(0x1000000)

func _clear(level: int, r: Rect2) -> bool:
	for k: Rect2 in _keep[level]:
		if k.intersects(r):
			return false
	return true

func _edge(level: int, x: int, y: int, v: Vector2i) -> String:
	if x < 0 or y < 0 or x >= lv.W or y >= lv.H:
		return "none"
	var vert: Array = lv.edges[level].vertical
	var hor: Array = lv.edges[level].horizontal
	if v == Vector2i(0, -1): return hor[y * lv.W + x]
	if v == Vector2i(0, 1): return hor[(y + 1) * lv.W + x]
	if v == Vector2i(-1, 0): return vert[y * (lv.W + 1) + x]
	return vert[y * (lv.W + 1) + x + 1]

func _worn(base: Color, t: float) -> Color:
	return base.lerp(GRIME, smoothstep(0.25, 0.9, t) * 0.75)

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

# --- the guide line ---------------------------------------------------------------------------------

func _route(level: int, x: int, y: int) -> bool:
	var k := lv.kind(level, x, y)
	return k == "corridor" or k == "landing"

## Down the middle of every corridor and landing cell: half a line from the cell's middle to each open side that leads
## on to another corridor or landing cell, and a square in the middle where any half is drawn. Where the lift opens into
## a room, the line also crosses that room from the landing to each of its doorways, stopping a step short of each.
func _lines() -> void:
	var links := route_links()
	_lobby_paths(links)
	for at: Vector3i in links:
		_line_cell(at.x, Vector2i(at.y, at.z), links[at])

## Whether corridor or landing cells c and c + v are joined by an open side.
func _joined(level: int, c: Vector2i, v: Vector2i) -> bool:
	return _route(level, c.x, c.y) and _route(level, c.x + v.x, c.y + v.y) and _edge(level, c.x, c.y, v) == "open"

## The guide line's joins: cell (level, x, y) -> the sides its line runs to. In a corridor two or more cells wide only
## the lane on its lower side carries a join (one joined the same way beside it on that side is left out), so the line
## runs along it once instead of drawing a ladder.
func route_links() -> Dictionary:
	var links := {}
	for level in 2:
		for y in lv.H:
			for x in lv.W:
				var c := Vector2i(x, y)
				for v: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					if not _joined(level, c, v):
						continue
					var n := c + v
					var lane := Vector2i(v.y, v.x)
					# A second lane: the cells beside these, on the lower side, are joined the same way (a 2 by 2 block).
					if _joined(level, c, -lane) and _joined(level, n, -lane) and _joined(level, c - lane, v):
						continue
					links[Vector3i(level, c.x, c.y)] = (links.get(Vector3i(level, c.x, c.y), []) as Array) + [v]
					links[Vector3i(level, n.x, n.y)] = (links.get(Vector3i(level, n.x, n.y), []) as Array) + [-v]
	return links

## Tests: the guide line's joins on a built Clinic level (route_links), before the lift room's paths are added.
static func links_of(level: Level) -> Dictionary:
	var k := new()
	k.lv = level
	return k.route_links()

## The room the lift opens into: a shortest walk through its cells from the landing to the room's side of each of its
## doorways, added to `links` (cell -> the sides its line runs to).
func _lobby_paths(links: Dictionary) -> void:
	var lvl := lv.landing.x
	var start := Vector2i(lv.landing.y, lv.landing.z)
	var room := -1
	for v in DIRS:
		var n := start + v
		if lv.kind(lvl, n.x, n.y) == "room" and _edge(lvl, start.x, start.y, v) == "open":
			room = int(lv.room_at[lvl][n.y * lv.W + n.x])
			break
	if room < 0:
		return
	# Walking distances from the landing through the room.
	var prev := {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for v in DIRS:
			var n := c + v
			if prev.has(n) or lv.kind(lvl, n.x, n.y) != "room" or int(lv.room_at[lvl][n.y * lv.W + n.x]) != room:
				continue
			if _edge(lvl, c.x, c.y, v) != "open":
				continue
			prev[n] = c
			queue.append(n)
	for d: Dictionary in lv.plan.doors:
		if int(d.level) != lvl:
			continue
		var a := Vector2i(int(d.ax), int(d.ay))
		var b := Vector2i(int(d.bx), int(d.by))
		var inside := a if prev.has(a) and a != start else (b if prev.has(b) and b != start else Vector2i(-1, -1))
		if inside.x < 0:
			continue
		var c2 := inside
		while c2 != start:
			var p: Vector2i = prev[c2]
			var k1 := Vector3i(lvl, c2.x, c2.y)
			var k0 := Vector3i(lvl, p.x, p.y)
			if not (links.get(k1, []) as Array).has(p - c2):
				links[k1] = (links.get(k1, []) as Array) + [p - c2]
			if not (links.get(k0, []) as Array).has(c2 - p):
				links[k0] = (links.get(k0, []) as Array) + [c2 - p]
			c2 = p

func _line_cell(level: int, cell: Vector2i, sides: Array) -> void:
	var x := cell.x
	var y := cell.y
	var t := lv.corruption(level, x, y)
	var c := lv.cell_center(level, x, y)
	var col := _worn(PAINT, t)
	var any := false
	for v: Vector2i in DIRS:
		if not sides.has(v):
			continue
		var key := "line:%d:%d:%d:%d:%d" % [level, x, y, v.x, v.y]
		if t > 0.5 and _h(key + ":gone") < (t - 0.5) * 1.3:
			continue
		# Scuffed short from its outer end, more the further out.
		var reach := Level.S * 0.5 - (_h(key + ":scuff") * 0.7 * smoothstep(0.35, 0.9, t) if t > 0.35 else 0.0)
		var a := LINE_W * 0.5
		var mid := a + (reach - a) * 0.5
		var half_len := (reach - a) * 0.5
		var dv := Vector3(v.x, 0, v.y)
		var centre := c + dv * mid
		var hu := half_len if v.x != 0 else LINE_W * 0.5
		var hv := LINE_W * 0.5 if v.x != 0 else half_len
		var r := Rect2(centre.x - hu, centre.z - hv, hu * 2.0, hv * 2.0)
		if not _clear(level, r):
			continue
		_flat_rect(level, Vector3(centre.x, level * Level.LH + Y_LINE, centre.z), hu, hv, col, "line", Vector2i(x, y), t)
		any = true
	if any:
		var a2 := LINE_W * 0.5
		var r2 := Rect2(c.x - a2, c.z - a2, a2 * 2.0, a2 * 2.0)
		if _clear(level, r2):
			_flat_rect(level, Vector3(c.x, level * Level.LH + Y_LINE, c.z), a2, a2, col, "line", Vector2i(x, y), t)

# --- the atrium's inlay -----------------------------------------------------------------------------

## A ring of the line's paint round a pale field with a plain cross, in the middle of each atrium's floor, as large as
## the floor clear of furniture allows (none where even a small one would not fit). Far out its ring is broken.
func _inlays() -> void:
	for ri in (lv.plan.rooms as Array).size():
		var r: Dictionary = lv.plan.rooms[ri]
		if str(r.get("kind", "")) != "atrium":
			continue
		var level := int(r.level)
		var cx := (float(r.x) + float(r.w) * 0.5) * Level.S
		var cz := (float(r.y) + float(r.h) * 0.5) * Level.S
		var t := lv.corruption(level, clampi(floori(cx / Level.S), 0, lv.W - 1), clampi(floori(cz / Level.S), 0, lv.H - 1))
		var rad := minf(minf(float(r.w), float(r.h)) * Level.S * 0.3, 3.2)
		while rad >= 1.2 and not _clear(level, Rect2(cx - rad, cz - rad, rad * 2.0, rad * 2.0)):
			rad *= 0.85
		if rad < 1.2:
			continue
		var cell := Vector2i(floori(cx / Level.S), floori(cz / Level.S))
		var y := level * Level.LH + Y_INLAY
		var ring := _worn(PAINT, t)
		var field := _worn(INLAY_FIELD, t)
		var inner := rad * 0.86
		var n := 48
		for i in n:
			var a0 := TAU * float(i) / n
			var a1 := TAU * float(i + 1) / n
			var p0 := Vector3(cx + cos(a0) * inner, y, cz + sin(a0) * inner)
			var p1 := Vector3(cx + cos(a1) * inner, y, cz + sin(a1) * inner)
			# The field: a fan from the middle (the cross lies on it a little higher).
			_tri(level, Vector3(cx, y, cz), p0, p1, field, Vector3.UP)
			if t > 0.5 and _h("inlay:%d:%d" % [ri, i]) < (t - 0.5) * 1.2:
				continue
			var q0 := Vector3(cx + cos(a0) * rad, y, cz + sin(a0) * rad)
			var q1 := Vector3(cx + cos(a1) * rad, y, cz + sin(a1) * rad)
			_tri(level, p0, q0, q1, ring, Vector3.UP)
			_tri(level, p0, q1, p1, ring, Vector3.UP)
		var box := AABB(Vector3(cx - rad, y, cz - rad), Vector3(rad * 2.0, 0.0, rad * 2.0))
		_record("inlay", level, cell, box, t, ring)
		# The cross: one upright bar and two arms, not overlapping.
		var arm := inner * 0.55
		var bar := inner * 0.17
		var yc := level * Level.LH + Y_INLAY + 0.002
		_flat_rect(level, Vector3(cx, yc, cz), bar, arm, ring, "cross", cell, t)
		_flat_rect(level, Vector3(cx - (arm + bar) * 0.5, yc, cz), (arm - bar) * 0.5, bar, ring, "cross", cell, t)
		_flat_rect(level, Vector3(cx + (arm + bar) * 0.5, yc, cz), (arm - bar) * 0.5, bar, ring, "cross", cell, t)

# --- the far side -----------------------------------------------------------------------------------

func _near_lamp(level: int, p: Vector2) -> bool:
	for q: Vector2 in _lamps[level]:
		if q.distance_to(p) < 4.0:
			return true
	return false

## Far from the lift: a missing ceiling tile (a dark hole flush in the ceiling) with the tile on the floor below it,
## mostly where a lamp still works; and along the far corridors a dark drag mark beside the line.
func _far_side() -> void:
	for level in 2:
		for y in lv.H:
			for x in lv.W:
				var k := lv.kind(level, x, y)
				if k != "corridor" and k != "room":
					continue
				var t := lv.corruption(level, x, y)
				if t > FAR_HOLES and not lv._want_panel(level, x, y):
					var open_above := level == 0 and (lv.kind(1, x, y) == "atriumOpen" or lv.kind(1, x, y) == "stair")
					var c := lv.cell_center(level, x, y)
					var key := "hole:%d:%d:%d" % [level, x, y]
					var chance := (t - FAR_HOLES) * 0.8 * (1.0 if _near_lamp(level, Vector2(c.x, c.z)) else 0.35)
					if not open_above and _h(key) < chance:
						_hole_and_tile(level, x, y, c, t, key)
				if k == "corridor" and t > FAR_SMEARS:
					_smear(level, x, y, t)

func _hole_and_tile(level: int, x: int, y: int, c: Vector3, t: float, key: String) -> void:
	var hx := c.x + (_h(key + ":hx") - 0.5) * 0.6
	var hz := c.z + (_h(key + ":hz") - 0.5) * 0.6
	var ceil_y := level * Level.LH + Level.LH - 0.001 - Y_HOLE
	# Not over furniture or a hide (a bed bay's curtain rail hangs there) or a doorway.
	if not _clear(level, Rect2(hx - TILE_W * 0.5, hz - TILE_W * 0.5, TILE_W, TILE_W)):
		return
	_flat_rect(level, Vector3(hx, ceil_y, hz), TILE_W * 0.5, TILE_W * 0.5, HOLE, "hole", Vector2i(x, y), t, Vector3.DOWN)
	# The tile, fallen a little way off and turned, within the cell's middle; none where it would lie on something.
	var ang := _h(key + ":yaw") * PI
	var dx := (_h(key + ":dx") - 0.5) * 0.5
	var dz := (_h(key + ":dz") - 0.5) * 0.5
	var p := Vector3(c.x + dx, level * Level.LH + Y_TILE, c.z + dz)
	var reach := TILE_W * 0.5 * (absf(cos(ang)) + absf(sin(ang)))
	if not _clear(level, Rect2(p.x - reach, p.z - reach, reach * 2.0, reach * 2.0)):
		return
	var u := Vector3(cos(ang), 0, sin(ang)) * TILE_W * 0.5
	var v := Vector3(-sin(ang), 0, cos(ang)) * TILE_W * 0.5
	var col := TILE.lerp(GRIME, 0.5 + _h(key + ":dirt") * 0.4)
	if _h(key + ":broken") < 0.5:
		_quad(level, p - u - v, p + u - v, p + u + v, p - u + v, col, Vector3.UP)
	else:
		# Broken across: two pieces a hand apart.
		var gap := Vector3(-sin(ang), 0, cos(ang)) * 0.06
		_quad(level, p - u - v, p + u - v, p + u * 0.2, p - u * 0.6, col, Vector3.UP)
		_quad(level, p - u * 0.6 + gap, p + u * 0.2 + gap, p + u + v + gap * 0.5, p - u + v + gap * 0.5, col.darkened(0.08), Vector3.UP)
	_record("tile", level, Vector2i(x, y), AABB(Vector3(p.x - reach, p.y, p.z - reach), Vector3(reach * 2.0, 0.0, reach * 2.0)), t, col)

## A drag mark along a straight run of corridor, off to one side of the line: a strip of uneven width.
func _smear(level: int, x: int, y: int, t: float) -> void:
	var key := "smear:%d:%d:%d" % [level, x, y]
	if _h(key) >= (t - FAR_SMEARS) * 1.2:
		return
	var axis := Vector2i.ZERO
	if _route(level, x + 1, y) and _route(level, x - 1, y) and _edge(level, x, y, Vector2i(1, 0)) == "open" and _edge(level, x, y, Vector2i(-1, 0)) == "open":
		axis = Vector2i(1, 0)
	elif _route(level, x, y + 1) and _route(level, x, y - 1) and _edge(level, x, y, Vector2i(0, 1)) == "open" and _edge(level, x, y, Vector2i(0, -1)) == "open":
		axis = Vector2i(0, 1)
	if axis == Vector2i.ZERO:
		return
	var c := lv.cell_center(level, x, y)
	var along := Vector3(axis.x, 0, axis.y)
	var side := Vector3(-axis.y, 0, axis.x) * (1.0 if _h(key + ":side") < 0.5 else -1.0)
	var off := 0.28 + _h(key + ":off") * 0.2
	var n := 6
	var pts: Array[Vector3] = []
	var ws: Array[float] = []
	for i in n + 1:
		var s := -0.85 + 1.7 * float(i) / n
		var wob := (_h("%s:w%d" % [key, i]) - 0.5) * 0.12
		pts.append(c + along * s + side * (off + wob) + Vector3(0, Y_SMEAR, 0))
		ws.append(0.06 + _h("%s:k%d" % [key, i]) * 0.14 * (1.0 - absf(float(i) / n - 0.5)))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in pts.size():
		var p := pts[i]
		var w := ws[i] + 0.01
		lo = Vector2(minf(lo.x, p.x - w), minf(lo.y, p.z - w))
		hi = Vector2(maxf(hi.x, p.x + w), maxf(hi.y, p.z + w))
	if not _clear(level, Rect2(lo, hi - lo)):
		return
	for i in n:
		var a := pts[i]
		var b := pts[i + 1]
		_quad(level, a - side * ws[i], b - side * ws[i + 1], b + side * ws[i + 1], a + side * ws[i], SMEAR, Vector3.UP)
	_record("smear", level, Vector2i(x, y), AABB(Vector3(lo.x, level * Level.LH + Y_SMEAR, lo.y), Vector3(hi.x - lo.x, 0.0, hi.y - lo.y)), t, SMEAR)

# --- geometry ---------------------------------------------------------------------------------------

func _st(level: int, p: Vector3) -> SurfaceTool:
	var key := "%d_%d_%d_lflush" % [level, floori(p.x / (Level.S * GROUP)), floori(p.z / (Level.S * GROUP))]
	if not _sts.has(key):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[key] = st0
	return _sts[key]

## One triangle facing `n` (the engine's front faces wind clockwise seen from the front).
func _tri(level: int, a: Vector3, b: Vector3, c: Vector3, col: Color, n: Vector3) -> void:
	var st := _st(level, (a + b + c) / 3.0)
	var pts: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).dot(n) > 0.0:
		pts = [a, c, b]
	for q in pts:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(_white)
		st.add_vertex(q)

func _quad(level: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, n: Vector3) -> void:
	_tri(level, a, b, c, col, n)
	_tri(level, a, c, d, col, n)

## An axis-aligned flat rectangle `hu` by `hv` half edges round `p`, facing `n` (up on a floor, down on a ceiling).
func _flat_rect(level: int, p: Vector3, hu: float, hv: float, col: Color, kind: String, cell: Vector2i, t: float, n := Vector3.UP) -> void:
	_quad(level, p + Vector3(-hu, 0, -hv), p + Vector3(hu, 0, -hv), p + Vector3(hu, 0, hv), p + Vector3(-hu, 0, hv), col, n)
	_record(kind, level, cell, AABB(Vector3(p.x - hu, p.y, p.z - hv), Vector3(hu * 2.0, 0.0, hv * 2.0)), t, col)

func _record(kind: String, level: int, cell: Vector2i, box: AABB, t: float, col: Color) -> void:
	records.append({"kind": kind, "level": level, "cell": cell, "aabb": box, "corr": t, "tint": col})

func _commit() -> void:
	if _sts.is_empty():
		return
	var mat := Level.prop_material(Color.WHITE, CLINIC_DRESS.atlas(), true, 0.5)
	for key: String in _sts:
		var st: SurfaceTool = _sts[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lv.add_child(mi)
	_sts.clear()
