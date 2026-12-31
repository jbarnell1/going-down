# T14: the Clinic's flush dressing (looks only): what lies flat on its floor or sits flush in its ceiling.
#  - A painted guide line down the middle of every corridor and the lift's landing, the way a hospital marks its
#    routes, and a round inlay with a plain cross in the middle of the atrium's floor. Near the lift both are clean and
#    whole; with the walk from the lift (Level.corruption, the measure the walls' grime already uses) the paint yellows,
#    is scuffed short and, far out, is worn away in places.
#  - Far from the lift only: ceiling tiles missing (a dark hole flush in the ceiling) with a few small pale shards of
#    the tile on the floor below it, mostly where a lamp still works so it is seen.
#  - The atrium (the big hall): a teal border band painted round its floor, two pale green waiting bays painted on it,
#    and a teal-grey painted dado on its walls under the bumper rail, flush on the wall's face (T14B).
#  - Far from the lift the pieces carry a faint glow of their own (a material setting, no light), so they still show
#    where the lamps are dead (T14B).
#  - Nothing is drawn on or over a floor danger or its marks (keep_clear(): the dangers' records every screen is sent),
#    and nothing on the floor is a dark patch or a square: a danger's own marks are the only such thing on the floor.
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

const BedBay = preload("res://sim/dangers/bed_bay.gd")
const CLINIC_DRESS := preload("res://client/clinic_dress.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const Shade = preload("res://client/clinic_shade.gd")   # AV12: the floor's light and shade

## Floor sheets lie this far over the floor at most (m): the crew's marks lie at 2.5 cm and draw over them.
const FLOOR_TOP := 0.016
## Ceiling sheets hang this far under the ceiling at most (m).
const CEIL_DROP := 0.016
## Heights of the layers over the floor: the line, the inlay, a fallen tile's shards (each over the last).
const Y_LINE := 0.008
const Y_INLAY := 0.008
const Y_TILE := 0.014
## The hole's depth under the ceiling.
const Y_HOLE := 0.012
## The guide line's width (m).
const LINE_W := 0.12
## The atrium's border band and waiting bays (painted floor) and its walls' dado (painted wall, under the bumper rail).
const BAND := Color(0.2, 0.46, 0.5)
const BAY := Color(0.56, 0.7, 0.6)
const DADO := Color(0.6, 0.7, 0.67)
const Y_BAY := 0.005
const Y_BAND := 0.006
## The band: its width and how far in from the walls (m).
const BAND_W := 0.28
const BAND_IN := 0.45
## A waiting bay's two sides (m), and how many to a hall.
const BAY_SIZE := Vector2(3.0, 2.0)
const BAYS := 2
## The dado: from this high to this high over the floor (under the bumper rail at 1.105 m), this far off the wall's face.
const DADO_LO := 0.1
const DADO_HI := 1.08
const DADO_OFF := 0.006
## The wall's face off the wall line (client/level.gd WALL_T / 2).
const FACE := 0.07
## Pieces this far out (corruption) glow faintly, FAR_EMIT of their own colour, so they still show in the dark.
const FAR_GLOW := 0.55
const FAR_EMIT := 0.12
## The paint: a hospital blue; the cross in the inlay; worn paint takes on GRIME.
const PAINT := Color(0.16, 0.42, 0.72)
const INLAY_FIELD := Color(0.9, 0.92, 0.9)
const GRIME := Color(0.6, 0.54, 0.36)
const TILE := Color(0.78, 0.77, 0.7)
const HOLE := Color(0.05, 0.045, 0.04)
## A ceiling tile's edge (m).
const TILE_W := 0.6
## A fallen tile's shards: how many at most, how far from the spot under the hole (m), the longest side of one (m).
const SHARDS := 5
const SHARD_SPREAD := 0.4
const SHARD_MAX := 0.14
## Where the far side starts for holes and fallen tiles (corruption).
const FAR_HOLES := 0.55
## The inlay's paint yellows at most this far towards GRIME, so it stays blue and white far out.
const INLAY_WEAR := 0.4
## Kept clear round a floor danger (m, half the side of a square round its spot): the trapdoor's cell and its split
## edges (and, on the storey below, its stain and drip), the grabber's rose and the pool its lamp throws, anything else.
const KEEP_TRAPDOOR := 1.6
const KEEP_GRABBER_PAST_POOL := 0.5
const KEEP_GRABBER_MIN := 1.6
const KEEP_OTHER := 2.0
## Merged per GROUP cells square per storey (client/clinic_dress.gd's own size: few enough lamps meet each mesh).
const GROUP := 6
## On the second skeleton, whose wide halls run beside the open atrium, a size smaller (tests/test_light_pairs.gd).
const GROUP_SPINE := 4

## Tests only: leaves the Clinic's floor and ceiling undressed.
static var off := false

var lv: Level
var records: Array[Dictionary] = []
var _seed := ""
var _sts := {}
var _keep: Array = [[], []]
var _lamps: Array = [[], []]
var _cd: RefCounted = null
var _white := Vector2.ZERO
## Whether the piece being drawn is far enough out to glow (its meshes are the "_far" ones).
var _far := false

## Dresses a built Clinic level (furniture, the wall dressing and the lamps are already there). Returns the records,
## also kept as the level's "floor_dressing" meta: [{kind, level, cell, aabb, corr, tint}].
## `zones`: per storey, floor rectangles kept clear for the floor's dangers (danger_zones()).
static func build(level: Level, zones: Array = [[], []]) -> Array[Dictionary]:
	await Shade.light(level)
	if off or str(level.plan.get("place", "clinic")) != "clinic":
		return []
	var k := new()
	k.lv = level
	k._seed = "%s:%s:flush" % [str(level.plan.get("seed", "")), str(level.plan.get("depth", 0))]
	k._white = CLINIC_DRESS.uv("white").get_center()
	k._index()
	for l in 2:
		(k._keep[l] as Array).append_array(zones[l] if l < zones.size() else [])
	k._lines()
	k._inlays()
	k._hall()
	k._far_side()
	k._commit()
	level.set_meta(&"floor_dressing", k.records)
	return k.records

## The floor rectangles kept clear for a "dangers" block's records, per storey: a square round each record's spot on
## its storey (floor and ceiling), and for one on the upper storey the same square on the storey below (its underside).
## Only the records' kind, spot and storey are read (and the grabber's reach), which every screen is sent alike.
static func danger_zones(block: Variant) -> Array:
	var out: Array = [[], []]
	if not block is Dictionary:
		return out
	for r: Variant in (block as Dictionary).get("r", []):
		if not r is Dictionary:
			continue
		var half := KEEP_OTHER
		match str(r.get("kind", "")):
			"lens_lock":
				continue   # PZ1: on a wall (client/clinic_dress.gd keep_clear), nothing on the floor or the ceiling
			"bed_count":
				# BC1: a bay or the register's desk stands on the floor from its wall out; the bay's rail hangs under the ceiling.
				var b := BedBay.box(float(r["x"]), float(r["z"]), float(r["yaw"]))
				var on := clampi(int(r.get("level", 0)), 0, 1)
				var bay := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1]).grow(0.1)
				(out[on] as Array).append(bay)
				continue
			"trapdoor":
				half = KEEP_TRAPDOOR
			"grabber":
				var n: Array = r.get("n", [])
				var reach := float(n[6]) if n.size() > 6 and n[6] != null and float(n[6]) > 0.0 else 1.0
				half = maxf(KEEP_GRABBER_MIN, minf(reach, 2.0) + KEEP_GRABBER_PAST_POOL)
		var x := float(r.get("x", 0.0))
		var z := float(r.get("z", 0.0))
		var box := Rect2(x - half, z - half, half * 2.0, half * 2.0)
		var level := clampi(int(r.get("level", 0)), 0, 1)
		(out[level] as Array).append(box)
		if level == 1:
			(out[0] as Array).append(box)
	return out

## Keeps the floor dressing off the floor's dangers: called with the "dangers" block whenever a record first shows
## (client/dangers/dangers_view.gd). Builds the dressing again without anything in danger_zones(block); nothing when
## the zones are the ones it already keeps clear, or the level has no floor dressing.
static func keep_clear(level: Variant, block: Variant) -> void:
	await Shade.know(level, block)
	if not level is Level or not (level as Level).has_meta(&"floor_dressing"):
		return
	if Pace.due(): await Pace.next()
	var lv := level as Level
	var zones := danger_zones(block)
	var sig := str(zones)
	if str(lv.get_meta(&"floor_dressing_zones", str([[], []]))) == sig:
		return
	for c in lv.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_lflush"):
			lv.remove_child(c)
			c.free()
	await build(lv, zones)
	Level.LAMP_CUT.fit(lv, "_lflush")
	lv.set_meta(&"floor_dressing_zones", sig)

## What nothing may lie on, per storey (floor rectangles): every piece of furniture, each hide's and findable's front
## (client/clinic_dress.gd's keep-out), every doorway's opening a step either side; and the working lamps.
func _index() -> void:
	var d := CLINIC_DRESS.new()
	d.lv = lv
	d._index_furniture()
	_cd = d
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

## Whether corridor cells c and c + lane, side by side, run on together along v or -v (two lanes of one corridor).
func _pair(level: int, c: Vector2i, lane: Vector2i, v: Vector2i) -> bool:
	if not _joined(level, c, lane):
		return false
	for s: Vector2i in [v, -v]:
		if _joined(level, c, s) and _joined(level, c + lane, s) and _joined(level, c + s, lane):
			return true
	return false

## Where cell c's line runs off its middle (m, across the corridor): in a corridor exactly two cells wide both lanes'
## line runs on the seam between them, the corridor's middle; elsewhere through the cell's middle.
func line_shift(level: int, c: Vector2i) -> Vector3:
	for v: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		var lane := Vector2i(v.y, v.x)
		var dl := Vector3(lane.x, 0, lane.y) * (Level.S * 0.5)
		if _pair(level, c, lane, v) and not _pair(level, c - lane, lane, v) and not _pair(level, c + lane, lane, v):
			return dl
		if _pair(level, c - lane, lane, v) and not _pair(level, c - lane * 2, lane, v) and not _pair(level, c, lane, v):
			return -dl
	return Vector3.ZERO

func _line_cell(level: int, cell: Vector2i, sides: Array) -> void:
	var x := cell.x
	var y := cell.y
	var t := lv.corruption(level, x, y)
	var sh := line_shift(level, cell)
	var c := lv.cell_center(level, x, y) + sh
	var col := _worn(PAINT, t)
	_far = t > FAR_GLOW
	var any := false
	for v: Vector2i in DIRS:
		if not sides.has(v):
			continue
		var key := "line:%d:%d:%d:%d:%d" % [level, x, y, v.x, v.y]
		if t > 0.5 and _h(key + ":gone") < (t - 0.5) * 1.3:
			continue
		# Scuffed short from its outer end, more the further out.
		var dv := Vector3(v.x, 0, v.y)
		# From the line's node in this cell to the cell's side (shorter or longer where the node sits off the middle).
		var full := Level.S * 0.5 - dv.dot(sh)
		var reach := full - (_h(key + ":scuff") * 0.7 * smoothstep(0.35, 0.9, t) if t > 0.35 else 0.0)
		var a := LINE_W * 0.5
		if reach - a < 0.01:
			continue
		var mid := a + (reach - a) * 0.5
		var half_len := (reach - a) * 0.5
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
	_far = false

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
		var wear := smoothstep(0.25, 0.9, t) * INLAY_WEAR
		var ring := PAINT.lerp(GRIME, wear)
		var field := INLAY_FIELD.lerp(GRIME, wear)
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

# --- the big hall ------------------------------------------------------------------------------------

## Whether cell c of `level` belongs to room `rid`.
func _in_room(level: int, c: Vector2i, rid: int) -> bool:
	return lv.kind(level, c.x, c.y) == "room" and int(lv.room_at[level][c.y * lv.W + c.x]) == rid

## Each atrium: a border band round its floor, waiting bays painted on it, and a dado on its walls.
func _hall() -> void:
	for ri in (lv.plan.rooms as Array).size():
		var r: Dictionary = lv.plan.rooms[ri]
		if str(r.get("kind", "")) != "atrium":
			continue
		var level := int(r.level)
		var rid := int(r.get("id", ri))
		var cells: Array[Vector2i] = []
		for y in range(int(r.y), int(r.y) + int(r.h)):
			for x in range(int(r.x), int(r.x) + int(r.w)):
				if _in_room(level, Vector2i(x, y), rid):
					cells.append(Vector2i(x, y))
		if cells.is_empty():
			continue
		for c in cells:
			_hall_edges(level, c, rid)
		_bays(r, level, rid, cells)

## The band and the dado along each side of cell c that bounds the hall.
func _hall_edges(level: int, c: Vector2i, rid: int) -> void:
	var t := lv.corruption(level, c.x, c.y)
	var mid := lv.cell_center(level, c.x, c.y)
	var half := Level.S * 0.5
	for v: Vector2i in DIRS:
		if _in_room(level, c + v, rid) and _edge(level, c.x, c.y, v) == "open":
			continue
		var n := Vector3(v.x, 0, v.y)
		var along := Vector3(absf(v.y), 0, absf(v.x))
		var lane := Vector2i(v.y, v.x)
		# Where each end of this side meets another side of the hall, the band turns there (its corner) and the dado
		# stops at the wall's face.
		var ends: Array[float] = []
		for sgn: int in [-1, 1]:
			var side := lane * sgn
			var bounded := not (_in_room(level, c + side, rid) and _edge(level, c.x, c.y, side) == "open")
			ends.append(half - (BAND_IN if bounded else 0.0))
		var lo := -ends[0]
		var hi := ends[1]
		var col := BAND.lerp(GRIME, smoothstep(0.25, 0.9, t) * 0.5)
		var centre := mid + n * (half - BAND_IN + BAND_W * 0.5) + along * ((lo + hi) * 0.5)
		var hu := (hi - lo) * 0.5 if v.y != 0 else BAND_W * 0.5
		var hv := BAND_W * 0.5 if v.y != 0 else (hi - lo) * 0.5
		var rect := Rect2(centre.x - hu, centre.z - hv, hu * 2.0, hv * 2.0)
		if _clear(level, rect):
			_flat_rect(level, Vector3(centre.x, level * Level.LH + Y_BAND, centre.z), hu, hv, col, "band", c, t)
		# The dado: only on a wall that runs whole from corner to corner of the hall (client/clinic_dress.gd closed_run:
		# no line the rules see passes that near such a wall), short of the wall faces at its ends, none behind furniture.
		if not _cd.closed_run(level, c, v):
			continue
		var d0 := -half + (FACE if ends[0] < half else 0.0)
		var d1 := half - (FACE if ends[1] < half else 0.0)
		var face := mid + n * (half - FACE - DADO_OFF)
		var a := face + along * d0
		var b := face + along * d1
		var base := level * Level.LH
		var dcol := DADO.lerp(GRIME, smoothstep(0.25, 0.9, t) * 0.6)
		var lo3 := Vector3(minf(a.x, b.x), base + DADO_LO, minf(a.z, b.z))
		if not _clear(level, Rect2(lo3.x, lo3.z, absf(b.x - a.x), absf(b.z - a.z)).grow(0.01)):
			continue
		_quad(level, Vector3(a.x, base + DADO_LO, a.z), Vector3(b.x, base + DADO_LO, b.z), Vector3(b.x, base + DADO_HI, b.z), Vector3(a.x, base + DADO_HI, a.z), dcol, -n)
		_record("dado", level, c, AABB(lo3, Vector3(absf(b.x - a.x), DADO_HI - DADO_LO, absf(b.z - a.z))), t, dcol)

## Up to BAYS waiting bays painted on the hall's floor: whole within the hall, clear of everything kept clear, of the
## inlay and of each other; placed from the floor's seed.
func _bays(r: Dictionary, level: int, rid: int, cells: Array[Vector2i]) -> void:
	var taken: Array[Rect2] = []
	for rec: Dictionary in records:
		if str(rec.kind) == "inlay" and int(rec.level) == level:
			var b: AABB = rec.aabb
			taken.append(Rect2(b.position.x, b.position.z, b.size.x, b.size.z).grow(0.6))
	var order: Array = []
	for c in cells:
		order.append([_h("bay:%d:%d:%d" % [level, c.x, c.y]), c])
	order.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var made := 0
	for o: Array in order:
		if made >= BAYS:
			break
		var c: Vector2i = o[1]
		var wide := _h("bay:%d:%d:%d:turn" % [level, c.x, c.y]) < 0.5
		var size := BAY_SIZE if wide else Vector2(BAY_SIZE.y, BAY_SIZE.x)
		var at := Vector2(c.x * Level.S, c.y * Level.S)
		var rect := Rect2(at - size * 0.5, size)
		var ok := true
		for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
			if not _in_room(level, Vector2i(floori(corner.x / Level.S), floori(corner.y / Level.S)), rid):
				ok = false
		if not ok or not _clear(level, rect.grow(0.3)):
			continue
		for q in taken:
			if q.intersects(rect.grow(0.5)):
				ok = false
		if not ok:
			continue
		taken.append(rect)
		made += 1
		var t := lv.corruption(level, c.x, c.y)
		var col := BAY.lerp(GRIME, smoothstep(0.25, 0.9, t) * 0.5)
		var mid3 := Vector3(rect.get_center().x, level * Level.LH + Y_BAY, rect.get_center().y)
		_flat_rect(level, mid3, size.x * 0.5, size.y * 0.5, col, "bay", c, t)
		# Its edge: a strip of the band's teal round it, a little higher.
		var ecol := BAND.lerp(GRIME, smoothstep(0.25, 0.9, t) * 0.5)
		var e := 0.08
		var ye := mid3 + Vector3(0, Y_BAND - Y_BAY, 0)
		for sgn: float in [-1.0, 1.0]:
			_flat_rect(level, ye + Vector3(0, 0, sgn * (size.y * 0.5 - e * 0.5)), size.x * 0.5, e * 0.5, ecol, "band", c, t)
			_flat_rect(level, ye + Vector3(sgn * (size.x * 0.5 - e * 0.5), 0, 0), e * 0.5, size.y * 0.5 - e, ecol, "band", c, t)

# --- the far side -----------------------------------------------------------------------------------

func _near_lamp(level: int, p: Vector2) -> bool:
	for q: Vector2 in _lamps[level]:
		if q.distance_to(p) < 4.0:
			return true
	return false

## Far from the lift: a missing ceiling tile (a dark hole flush in the ceiling) with its shards on the floor below it,
## mostly where a lamp still works.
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

func _hole_and_tile(level: int, x: int, y: int, c: Vector3, t: float, key: String) -> void:
	var hx := c.x + (_h(key + ":hx") - 0.5) * 0.6
	var hz := c.z + (_h(key + ":hz") - 0.5) * 0.6
	var ceil_y := level * Level.LH + Level.LH - 0.001 - Y_HOLE
	# Not over furniture or a hide (a bed bay's curtain rail hangs there) or a doorway.
	if not _clear(level, Rect2(hx - TILE_W * 0.5, hz - TILE_W * 0.5, TILE_W, TILE_W)):
		return
	_flat_rect(level, Vector3(hx, ceil_y, hz), TILE_W * 0.5, TILE_W * 0.5, HOLE, "hole", Vector2i(x, y), t, Vector3.DOWN)
	# The tile broke where it fell: a few small pale shards round the spot under the hole, each a small triangle
	# (never a square, never a dark patch); none where it would lie on something.
	_far = true
	var n := 3 + int(_h(key + ":n") * float(SHARDS - 2))
	var y0 := level * Level.LH + Y_TILE
	for i in n:
		var sk := "%s:s%d" % [key, i]
		var a := _h(sk + ":a") * TAU
		var r := SHARD_SPREAD * sqrt(_h(sk + ":r"))
		var p := Vector3(hx + cos(a) * r, y0, hz + sin(a) * r)
		var size := SHARD_MAX * (0.45 + 0.55 * _h(sk + ":z"))
		var turn := _h(sk + ":yaw") * TAU
		var pts: Array[Vector3] = []
		for j in 3:
			var aj := turn + TAU * float(j) / 3.0 + (_h("%s:j%d" % [sk, j]) - 0.5) * 1.2
			pts.append(p + Vector3(cos(aj), 0, sin(aj)) * size * (0.35 + 0.3 * _h("%s:l%d" % [sk, j])))
		var lo := Vector2(minf(pts[0].x, minf(pts[1].x, pts[2].x)), minf(pts[0].z, minf(pts[1].z, pts[2].z)))
		var hi := Vector2(maxf(pts[0].x, maxf(pts[1].x, pts[2].x)), maxf(pts[0].z, maxf(pts[1].z, pts[2].z)))
		if not _clear(level, Rect2(lo, hi - lo)):
			continue
		var col := TILE.lerp(GRIME, 0.35 + _h(sk + ":dirt") * 0.35)
		_tri(level, pts[0], pts[1], pts[2], col, Vector3.UP)
		_record("shard", level, Vector2i(x, y), AABB(Vector3(lo.x, y0, lo.y), Vector3(hi.x - lo.x, 0.0, hi.y - lo.y)), t, col)
	_far = false

# --- geometry ---------------------------------------------------------------------------------------

func _st(level: int, p: Vector3) -> SurfaceTool:
	var group := GROUP if str(lv.plan.get("skeleton", "")) == "" else GROUP_SPINE
	var key := "%d_%d_%d_%slflush" % [level, floori(p.x / (Level.S * group)), floori(p.z / (Level.S * group)), "far_" if _far else ""]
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
	var far_mat := Level.prop_material(Color.WHITE, CLINIC_DRESS.atlas(), true, 0.5, FAR_EMIT)
	for key: String in _sts:
		var st: SurfaceTool = _sts[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = st.commit()
		mi.material_override = far_mat if key.ends_with("_far_lflush") else mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# As Level.split_storeys does once for a new floor; keep_clear lays these again after that.
		if key.begins_with("0_"):
			mi.layers = Level.LOWER_LAYER
		lv.add_child(mi)
	_sts.clear()
