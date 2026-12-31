# AV13: depth inside the Annex's sameness (looks only). The panels stay on and even; what is added is the shade that even
# light still leaves: along the foot of the walls and in their corners, under the ceiling's edge, under desks, behind and
# between cabinets; and carpet trodden down where everybody walks: along the middle of the halls and at the doorways.
#
# It is drawn by client/annex_shade.gdshader in the materials the floor already has: no mesh, no lamp, no draw call.
# This file makes the two small pictures the shader reads:
#  - `cells`, one dot a cell and storey: what the cell is like and nothing else. Its four sides (nothing, a wall, a
#    doorway, a rail), at which of its corners a wall ends, the ways feet go out of it, and whether it has a floor and
#    a ceiling at its storey's height;
#  - `things`, GRAIN dots to a cell: how covered the floor is by furniture standing on it, a stamp for each piece of the
#    rules' list. The upper half has every piece, the lower half the tall ones, whose shade reaches up.
#
# The Annex's rule is that nothing in the building helps anybody find the way. So a cell's dot is made from its sides and
# what lies past them, never from where it is or from the seed, and a piece's stamp from the piece alone. The dots of a
# stamp are worked out about its own middle, not rounded, so a room and its mirror image are shaded as mirror images
# (tests/test_annex_shade.gd). The lift is nowhere in it: the wall its doors are in is a wall like any other.
extends RefCounted

const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const Furniture = preload("res://sim/furniture.gd")

## Off for the tests that compare the Annex with and without it.
static var enabled := true

const S := 2.0
## A side of a cell, two bits each in `cells` red, from the lowest: n, e, s, w.
const OPEN := 0
const WALL := 1
const DOORWAY := 2
const RAIL := 3
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
## `cells` blue.
const HAS_FLOOR := 1
const HAS_CEILING := 2
const IS_HALL := 4
## Times 1, 2, 4, 8 for n, e, s, w: over that side the stairs begin, where the wall goes on without a floor at its foot.
const TO_STAIRS := 8

## Dots of `things` to a cell (10 cm each).
const GRAIN := 20
## How far a piece's shade reaches over the floor round it (m), low pieces and tall ones.
const REACH_LOW := 0.34
const REACH_TALL := 0.62
## How dark it is right at its side, of the full shade that is under it.
const AT_SIDE := 0.74

## What the shader is told each surface is (`shade_part`).
const PART_FLOOR := 1
const PART_CEILING := 2
const PART_UPRIGHT := 3

## How much of the even light is gone, and over how many metres it comes back. The carpet at a wall's foot; the ceiling
## at its edge; a wall in a corner, at its foot, under the ceiling.
const FLOOR_WALL := Vector2(0.50, 0.58)
const CEILING_WALL := Vector2(0.30, 0.75)
const CORNER := Vector2(0.36, 0.75)
const FOOT := Vector2(0.40, 0.75)
const TOP := Vector2(0.26, 0.55)
## Under a piece of furniture; on a wall or another piece right beside one.
const UNDER := 0.66
const BESIDE := 0.55
## The trodden way: how much darker, half its width (m), how softly it ends (m), how much lighter the carpet is beside it.
const WAY := Vector4(0.17, 0.28, 0.22, 0.07)
## What the carpet's shade takes from a hall's cell on the whole is given back all over it: a hall is as light as it was,
## and with it the one wrong tile in it (client/dangers/trapdoor_view.gd) as easy to see.
const EVEN := 1.18

## The trodden carpet's own unevenness: dots a side, the same after every quarter turn and in a mirror.
const TREAD := 32

var cells: Image
var things: Image
var _cells_tex: ImageTexture
var _things_tex: ImageTexture
var _size := Vector2i.ZERO

static var _stamps := {}
static var _tread: ImageTexture = null

## The level's shade, before its materials are made; `things` is empty until the furniture stands (furnish).
static func begin(lv: Level) -> RefCounted:
	if not enabled:
		return null
	var k := new()
	k._size = Vector2i(lv.W, lv.H)
	await k._read_cells(lv)
	return k

# --- the cells ------------------------------------------------------------------------------------------------------

static func side_of(edge: String, level := 0) -> int:
	match edge:
		"wall":
			return WALL
		"stairTop":
			# Drawn as a wall under the stairs and as nothing over them (Level._edge_parts).
			return WALL if level == 0 else OPEN
		"door":
			return DOORWAY
		"rail":
			return RAIL
	return OPEN

static func edge(lv: Level, level: int, x: int, y: int, i: int) -> String:
	var d := DIRS[i]
	if d.x == 0:
		return str(lv.edges[level].horizontal[(y + (1 if d.y > 0 else 0)) * lv.W + x])
	return str(lv.edges[level].vertical[y * (lv.W + 1) + x + (1 if d.x > 0 else 0)])

## Whether feet go from a cell over side `i`: through a doorway, or where a hall goes on. A room's own open floor has no
## way of its own: people go everywhere in it.
static func is_way(lv: Level, level: int, x: int, y: int, i: int) -> bool:
	var e := edge(lv, level, x, y, i)
	if e == "door":
		return true
	if e != "open":
		return false
	var past := lv.kind(level, x + DIRS[i].x, y + DIRS[i].y)
	if hall(lv.kind(level, x, y)):
		return hall(past) or past == "stair" or past == "room"
	return hall(past)

static func hall(kind: String) -> bool:
	return kind == "corridor" or kind == "landing"

## One cell's dot: red the sides, green the corners (nw, ne, se, sw) and, times 16, the ways, blue what it has.
static func code(lv: Level, level: int, x: int, y: int, ends: PackedByteArray) -> Color:
	var here := lv.kind(level, x, y)
	if here == "void":
		return Color8(0, 0, 0)
	var sides := 0
	var ways := 0
	for i in 4:
		sides |= side_of(edge(lv, level, x, y, i), level) << (2 * i)
		if is_way(lv, level, x, y, i):
			ways |= 1 << i
	var row := lv.W + 1
	var corners := ends[y * row + x] | ends[y * row + x + 1] << 1 | ends[(y + 1) * row + x + 1] << 2 | ends[(y + 1) * row + x] << 3
	var has := 0
	if lv.walkable(level, x, y) and here != "stair":
		has |= HAS_FLOOR
	var above := lv.kind(1, x, y)
	if level == 1 or (above != "atriumOpen" and above != "stair"):
		has |= HAS_CEILING
	if hall(here):
		has |= IS_HALL
	for i in 4:
		if here != "stair" and side_of(edge(lv, level, x, y, i), level) == OPEN and lv.kind(level, x + DIRS[i].x, y + DIRS[i].y) == "stair":
			has |= TO_STAIRS << i
	return Color8(sides, corners | ways << 4, has)

## At which corners of the grid something upright ends or passes.
static func ends_of(lv: Level, level: int) -> PackedByteArray:
	var out := PackedByteArray()
	var row := lv.W + 1
	out.resize(row * (lv.H + 1))
	var vert: Array = lv.edges[level].vertical
	var hor: Array = lv.edges[level].horizontal
	for y in lv.H:
		for x in row:
			if side_of(str(vert[y * row + x]), level) != OPEN:
				out[y * row + x] = 1
				out[(y + 1) * row + x] = 1
	for y in lv.H + 1:
		for x in lv.W:
			if side_of(str(hor[y * lv.W + x]), level) != OPEN:
				out[y * row + x] = 1
				out[y * row + x + 1] = 1
	return out

func _read_cells(lv: Level) -> void:
	cells = Image.create(_size.x * 2, _size.y, false, Image.FORMAT_RGBA8)
	for level in 2:
		if Pace.due(): await Pace.next()
		var ends := ends_of(lv, level)
		for y in _size.y:
			if Pace.due(): await Pace.next()
			for x in _size.x:
				cells.set_pixel(level * _size.x + x, y, code(lv, level, x, y, ends))
	_cells_tex = ImageTexture.create_from_image(cells)

# --- the furniture --------------------------------------------------------------------------------------------------

## How covered the floor is `d` metres outside a piece's side (d below 0: under it).
static func cover(d: float, reach: float) -> float:
	if d <= 0.0:
		return lerpf(AT_SIDE, 1.0, clampf(-d / 0.12, 0.0, 1.0))
	var k := clampf(1.0 - d / reach, 0.0, 1.0)
	return AT_SIDE * k * k

## The stamp of a footprint `size` cm whose low corner lies `at` cm into its dot: [the picture (black, as thick as the
## floor is covered), how many dots its corner lies before that dot]. Worked out dot by dot from their middles.
static func stamp(size: Vector2i, at: Vector2i, reach: float) -> Array:
	var key := [size, at, reach]
	if _stamps.has(key):
		return _stamps[key]
	var dot := S * 100.0 / GRAIN
	var before := ceili(reach * 100.0 / dot)
	var w := before + ceili((at.x + size.x + reach * 100.0) / dot)
	var h := before + ceili((at.y + size.y + reach * 100.0) / dot)
	var half := Vector2(size) * 0.5
	var mid := Vector2(at) + half
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var p := (Vector2((x - before + 0.5) * dot, (y - before + 0.5) * dot) - mid).abs() - half
			var d := Vector2(maxf(p.x, 0.0), maxf(p.y, 0.0)).length() + minf(maxf(p.x, p.y), 0.0)
			img.set_pixel(x, y, Color(0, 0, 0, cover(d * 0.01, reach)))
	_stamps[key] = [img, before]
	return _stamps[key]

## Once the furniture stands: every piece's shade on its storey.
func furnish(lv: Level, pieces: Array) -> void:
	var w := _size.x * GRAIN
	var h := _size.y * GRAIN
	var low := Image.create(w * 2, h, false, Image.FORMAT_RGBA8)
	low.fill(Color.WHITE)
	if Pace.due(): await Pace.next()
	var tall := Image.create(w * 2, h, false, Image.FORMAT_RGBA8)
	tall.fill(Color.WHITE)
	for pc: Furniture.Piece in pieces:
		if Pace.due(): await Pace.next()
		_press(lv, low, pc, REACH_LOW)
		if pc.tall:
			_press(lv, tall, pc, REACH_TALL)
	if Pace.due(): await Pace.next()
	low.convert(Image.FORMAT_R8)
	if Pace.due(): await Pace.next()
	tall.convert(Image.FORMAT_R8)
	if Pace.due(): await Pace.next()
	things = Image.create(w * 2, h * 2, false, Image.FORMAT_R8)
	things.blit_rect(low, Rect2i(0, 0, w * 2, h), Vector2i.ZERO)
	things.blit_rect(tall, Rect2i(0, 0, w * 2, h), Vector2i(0, h))
	if Pace.due(): await Pace.next()
	_things_tex = ImageTexture.create_from_image(things)

## The cells of `area` the shade of something standing in `from` can fall on: over open floor and past a rail, never
## through a wall or round a door's frame, so nobody reads from a hall's carpet what stands in the room behind it.
static func reached(lv: Level, level: int, from: Rect2i, area: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(from.position.y, from.end.y):
		for x in range(from.position.x, from.end.x):
			out.append(Vector2i(x, y))
	var i := 0
	while i < out.size():
		var c := out[i]
		i += 1
		for d in 4:
			var to := c + DIRS[d]
			if not area.has_point(to) or to in out:
				continue
			var side := side_of(edge(lv, level, c.x, c.y, d), level)
			if side == OPEN or side == RAIL:
				out.append(to)
	return out

func _press(lv: Level, on: Image, pc: Furniture.Piece, reach: float) -> void:
	var dot := roundi(S * 100.0 / GRAIN)
	var foot: Rect2i = pc.foot
	var at := Vector2i(posmod(foot.position.x, dot), posmod(foot.position.y, dot))
	var got := stamp(foot.size, at, reach)
	var img: Image = got[0]
	var to := (foot.position - at) / dot - Vector2i.ONE * int(got[1])
	var wide := Rect2i(to, img.get_size())
	var plan := Rect2i(Vector2i.ZERO, _size)
	var area := _cells_of(wide, GRAIN).intersection(plan)
	for c in reached(lv, pc.level, _cells_of(foot, GRAIN * dot).intersection(plan), area):
		var part := Rect2i(c * GRAIN, Vector2i.ONE * GRAIN).intersection(wide)
		on.blend_rect(img, Rect2i(part.position - to, part.size), part.position + Vector2i(pc.level * _size.x * GRAIN, 0))

## A thing of a job's own that stands on the floor beside the rules' furniture: its shade too, on the cells it stands in
## and what lies open round them. `foot` in cm.
func stand(lv: Level, level: int, foot: Rect2i, tall := false) -> void:
	if things == null:
		return
	var plan := Rect2i(Vector2i.ZERO, _size)
	var dot := roundi(S * 100.0 / GRAIN)
	for row: Array in ([[0, REACH_LOW], [1, REACH_TALL]] if tall else [[0, REACH_LOW]]):
		var reach: float = row[1]
		var wide := foot.grow(ceili(reach * 100.0))
		for c in reached(lv, level, _cells_of(foot, GRAIN * dot).intersection(plan), _cells_of(wide, GRAIN * dot).intersection(plan)):
			for y in GRAIN:
				for x in GRAIN:
					var p := (Vector2((c.x * GRAIN + x + 0.5) * dot, (c.y * GRAIN + y + 0.5) * dot) - Vector2(foot.position) - Vector2(foot.size) * 0.5).abs() - Vector2(foot.size) * 0.5
					var k := cover((Vector2(maxf(p.x, 0.0), maxf(p.y, 0.0)).length() + minf(maxf(p.x, p.y), 0.0)) * 0.01, reach)
					if k > 0.0:
						var at := Vector2i((level * _size.x + c.x) * GRAIN + x, (int(row[0]) * _size.y + c.y) * GRAIN + y)
						things.set_pixelv(at, Color(things.get_pixelv(at).r * (1.0 - k), 0, 0))
	_things_tex.update(things)

static func _cells_of(r: Rect2i, side: int) -> Rect2i:
	var a := Vector2i(floori(float(r.position.x) / side), floori(float(r.position.y) / side))
	var b := Vector2i(ceili(float(r.end.x) / side), ceili(float(r.end.y) / side))
	return Rect2i(a, b - a)

# --- the tread ------------------------------------------------------------------------------------------------------

## How evenly the carpet is trodden, one cell of it: read from any side and in a mirror it is the same, and it goes on
## from cell to cell without a joint.
static func tread_tex() -> ImageTexture:
	if _tread != null:
		return _tread
	var img := Image.create(TREAD, TREAD, false, Image.FORMAT_R8)
	for y in TREAD:
		for x in TREAD:
			var a := mini(x, TREAD - 1 - x)
			var b := mini(y, TREAD - 1 - y)
			var u := mini(a, b)
			var v := maxi(a, b)
			var n := 0.6 * _grain(u / 3, v / 3) + 0.4 * _grain(u + 40, v + 40)
			img.set_pixel(x, y, Color(n, n, n))
	_tread = ImageTexture.create_from_image(img)
	return _tread

static func _grain(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) & 0x7FFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
	return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0

# --- the materials --------------------------------------------------------------------------------------------------

## Tells a material of client/annex_shade.gdshader what surface it is and gives it the pictures.
func dress(m: ShaderMaterial, part: int) -> void:
	if _things_tex == null:
		return
	m.set_shader_parameter("shade_cells", _cells_tex)
	m.set_shader_parameter("shade_things", _things_tex)
	m.set_shader_parameter("shade_size", Vector2(_size))
	if part == PART_FLOOR:
		m.set_shader_parameter("shade_tread", tread_tex())
	for p: Array in [["floor_wall", FLOOR_WALL], ["ceiling_wall", CEILING_WALL], ["corner", CORNER], ["foot", FOOT], ["top", TOP], ["under", UNDER], ["beside", BESIDE], ["way", WAY], ["even", EVEN]]:
		m.set_shader_parameter("shade_" + str(p[0]), p[1])
	m.set_shader_parameter("shade_part", part)
