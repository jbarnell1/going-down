# WEAR1: the further down the shaft a floor is, the more ruined it looks. A place comes round again every seven floors
# (sim/places.gd cycle_of); the first time it looks as it always did, the second time worn, the third time wrecked. For
# the Clinic and the Annex. Looks only: no rule, no sound, no light and nothing solid.
#
# Two parts, both from the floor's seed and depth alone, so every screen draws the same:
#  - the surfaces: the floor's own materials are told how worn they are (`wear` in surface.gdshader and
#    annex_shade.gdshader: 0 is the picture as it was). On a first visit nothing at all is set.
#  - the broken things (assets_src/blender/wear): put into the meshes the floor already has, so they cost no draw.
#
# Where a broken thing may be: under a ceiling (its lowest point HANG_LOW over the floor, over everyone's head), on a
# plain wall (at most a hand's breadth proud, and only where no line of sight runs along that wall, or higher than
# anyone), or on the floor hard against a wall (under FLOOR_HIGH high, inside the strip a body cannot stand in). Never by
# the lift, on a stair, in a doorway, over or before a hide or a drawer, across a lamp, a sign, a clock or a notice.
# When the floor's dangers are known (keep_clear), whatever is on a danger's spot is not drawn, and the surfaces round a
# trapdoor are calm, so its own marks are read.
#
# The Clinic decays with the walk from the lift, as all of it does. The Annex must never help anybody find the way: rooms
# of one shape are ruined alike, a hall is ruined by its length alone and looks the same from both its ends, and the
# carpet and ceilings wear alike in every cell.
extends RefCounted

const Places = preload("res://sim/places.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const AV = preload("res://client/annex_view.gd")
const AnnexDress = preload("res://client/annex_dress.gd")
const ClinicDress = preload("res://client/clinic_dress.gd")
const ClinicFloor = preload("res://client/clinic_floor_dress.gd")
const AnnexFloor = preload("res://client/annex_floor_dress.gd")

## The whole of it, on or off: false gives every floor the look of its first visit.
const ON := true
## For tests and pictures only: a step put in the place of the floor's own (0 none, 1, 2); -1 as the floor says.
static var forced := -1

const S := 2.0
const LH := 3.2
const FACE := 0.07
## The lowest point of anything hanging, over its floor (m).
const HANG_LOW := 2.65
## How high a thing on the floor may be, and how far out from the wall's face (a body keeps 0.23 off it).
const FLOOR_HIGH := 0.15
const FLOOR_OUT := 0.22
## Nothing this near the lift (cells of walking).
const LIFT_CLEAR := 2
## No hanging thing this near a sign (m).
const SIGN_CLEAR := 1.6
## At most this many triangles of broken things on a floor, by step (0: none).
const MOST: Array[int] = [0, 17000, 22000]
## The same in the Annex, whose halls want more: what hangs in one hangs in every hall of its length.
const MOST_ANNEX: Array[int] = [0, 20000, 27000]
## At most this many meshes that were not there: each is a draw more.
const MOST_NEW := 6
## The boxes the shaders hold (wear_clear).
const ZONES := 24
## A thing is hidden when its middle is this near a danger's box.
const ZONE_GROW := 0.6
## Added in the Annex to a broken thing's UV, its middle on the floor, to tell it from the door frames in that mesh's
## material, which have UVs of their own (client/annex_shade.gdshader).
const UV_MARK := 1000.0
const CEILING: Array[String] = ["open_tile", "panel_hang", "cable_loop", "light_hang", "pipe_burst", "grille_hang", "wool_hang"]
## Those of them that are one of the ceiling's own squares.
const SQUARE: Array[String] = ["open_tile", "panel_hang", "grille_hang", "wool_hang"]
## What the Annex has of each sort. The kind there is least of comes next, so that no floor is full of one thing; and of
## no kind is there more than SHARE of all there is.
const ANNEX_WALL: Array[String] = ["paper_sheet", "trunk_hang"]
const ANNEX_FOOT: Array[String] = ["fallen_panel", "carpet_curl", "paper_roll", "paper_spill"]
const SHARE := 1.0 / 3.0
## About how many triangles a thing has: by it, how many of them a floor will come to.
const A_THING := 250.0
## The shortest hall something is put into.
const HALL_FROM := 4
## The middle of the loose trunking over the floor: its run is a hand's breadth under the ceiling.
const TRUNK_UP := 2.76
## A model's paint is pale. Where it is dark, far from the Clinic's lift, it is drawn so, TONE_FAR of it; by the lift,
## where walls and ceiling are white, TONE_NEAR of it, or it would be white on white. In between where the hospital turns.
const TONE_NEAR := 0.25
const TONE_FAR := 0.7
## Broken plaster is a ring on a wall, where the doors are: far off no paler than a door's frame.
const TONE_FAR_WALL := 0.42
const TURNS := Vector2(0.52, 0.6)
## The most of the walk's grime on a broken thing: its edges are fresh, and what is told by its paint must keep it.
const GRIME_MOST := 0.45
## In the Annex, which is light all over: dark under its pale ceiling, pale on its brown floor.
const TONE_ANNEX := {"open_tile": 0.7, "panel_hang": 0.4, "cable_loop": 0.35, "light_hang": 0.35, "pipe_burst": 0.35, "grille_hang": 0.38, "wool_hang": 0.6}
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var lv: Level
var v: AV = null
var how := 0
var _seed := ""
var records: Array[Dictionary] = []
var _tris := 0
## How many there are of each kind.
var _count := {}
## The patches in which nothing of the floor's own is there to put a thing into: each is a draw more.
var _fresh := {}
var _extra := {}
var _shapes_of := {}
## Whether a room's shape lies mirrored in it, and whether it is open above.
var _mirrored := {}
var _under_open := {}
## Worked out once and asked for again and again: a wall face's code, how a hall runs through a cell.
var _codes := {}
var _halls := {}
var _from := {}
var _runs := {}
var _frames := {}
## The mesh a patch of the floor has for a sort of thing, and whether it is there.
var _patches := {}
## The keep-out rectangles, and boxes of what already hangs, per storey.
var _floor: RefCounted = null
var _busy: Array[Dictionary] = [{}, {}]
var _keep: Array[Dictionary] = [{}, {}]
var _signs: Array = [[], []]

## How ruined a floor is: 0 as it always was, 1 the second time its place comes, 2 the third.
static func step(plan: Dictionary) -> int:
	if not ON or not str(plan.get("place", "clinic")) in ["clinic", "annex"]:
		return 0
	if forced >= 0:
		return forced
	return clampi(Places.cycle_of(int(plan.get("depth", 0))) - 1, 0, 2)

## The most triangles a floor's broken things may have together.
static func most(plan: Dictionary) -> int:
	return (MOST_ANNEX if str(plan.get("place", "clinic")) == "annex" else MOST)[step(plan)]

## Before the walls are built. Null on a first visit, and then nothing of this file is asked again.
static func begin(level: Level) -> RefCounted:
	var n := step(level.plan)
	if n == 0:
		return null
	var k := new()
	k.lv = level
	k.how = n
	k._seed = "%s:%s:wear" % [str(level.plan.get("seed", "")), str(level.plan.get("depth", 0))]
	return k

## On the finished floor, before its storeys are parted and its meshes cut to the lamps they meet.
func dress() -> void:
	_surfaces()
	if Pace.due(): await Pace.next()
	_index()
	if Pace.due(): await Pace.next()
	if v == null:
		await _clinic()
	else:
		await _annex()
	if Pace.due(): await Pace.next()
	await _commit()
	lv.set_meta(&"wear", records)

## A number in [0, 1) from the floor's seed and `key`, its bits well mixed.
func _h(key: String) -> float:
	var x := hash(_seed + ":" + key) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (x >> 16) ^ x
	return float(x & 0xFFFFFF) / float(0x1000000)

# --- the surfaces ---------------------------------------------------------------------------------------------------

## The materials that wear, of either place.
static func worn_materials(level: Level) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	if level.has_meta(&"annex"):
		var a: AV = level.get_meta(&"annex")
		out.assign([a.mat_wall, a.mat_floor, a.mat_ceiling, a.mat_props])
	else:
		out.assign([level.mat_wall, level.mat_floor, level.mat_ceiling])
	return out

func _surfaces() -> void:
	if lv.has_meta(&"annex"):
		v = lv.get_meta(&"annex")
	var at := Vector2(_h("at:x"), _h("at:y")) * 40.0
	var mats := worn_materials(lv)
	for i in mats.size():
		mats[i].set_shader_parameter("wear", float(how))
		if v != null:
			mats[i].set_shader_parameter("wear_part", i + 1)
		else:
			mats[i].set_shader_parameter("wear_at", at)

## The Annex: which of the torn papers a stretch of wall gets, as the wall's COLOR.b (0 for none). The face of cell
## (x, y) looking along `n`, `wide` metres of it. By the room's shape, or by the length of the wall in its hall and how
## far along it, counted from the left as one faces it: so two alike rooms are torn alike, and a hall alike both ways.
func wall_code(level: int, x: int, y: int, n: Vector3, wide: float, what: String) -> float:
	if what != "awall" or wide < 0.4:
		return 0.0
	var side := Vector2i(-roundi(n.x), -roundi(n.z))
	if _edge(level, x, y, side) != "wall":
		return 0.0   # round a doorway the paper is whole: an opening is told from the wall as well as it ever was
	var face := (((level * lv.H + y) * lv.W + x) * 3 + side.x + 1) * 3 + side.y + 1
	if _codes.has(face):
		return _codes[face]
	var kind := lv.kind(level, x, y)
	var key := ""
	var turned := false
	if kind == "room":
		var r: Dictionary = lv.plan.rooms[int(lv.room_at[level][y * lv.W + x])]
		var sh := _shape(r)
		var m := Vector2((x - int(r.x) + 0.5) * S, (y - int(r.y) + 0.5) * S) + Vector2(side) * (S * 0.5)
		var c := AV.local_to_canon(sh.sym, int(r.w) * S, int(r.h) * S, m)
		key = "%s|%d,%d" % [sh.key, roundi(c.x), roundi(c.y)]
		if not _mirrored.has(int(r.id)):
			_mirrored[int(r.id)] = AV.room_xf(r, sh.sym).basis.determinant() < 0.0
		turned = _mirrored[int(r.id)]
	else:
		var edge := _edge(level, x, y, side)
		var left := Vector2i(side.y, -side.x)
		var before := _alike(level, Vector2i(x, y), left, side, kind, edge)
		var after := _alike(level, Vector2i(x, y), -left, side, kind, edge)
		# The whole of the run at once: asked cell by cell a long hall is walked end to end for every cell of it.
		var cells := before + after + 1
		var run := edge_key(kind, edge, cells, -1)
		if not _runs.has(run):
			var of := PackedFloat32Array()
			for i in cells:
				of.append(_paper(edge_key(kind, edge, cells, i), false))
			_runs[run] = of
		var papers: PackedFloat32Array = _runs[run]
		for i in cells:
			var q := Vector2i(x, y) + left * (before - i)
			_codes[(((level * lv.H + q.y) * lv.W + q.x) * 3 + side.x + 1) * 3 + side.y + 1] = papers[i]
		return _codes[face]
	_codes[face] = _paper(key, turned)
	return _codes[face]

static func edge_key(kind: String, edge: String, cells: int, at: int) -> String:
	return "%s|%s|%d|%d" % [kind, edge, cells, at]

func _paper(key: String, turned: bool) -> float:
	return float(1 + int(_h(key) * 127.0) + (128 if turned else 0)) / 255.0

## The Annex: a ceiling cell's place in its room's own frame (r, g: cells, from a corner the room's shape gives) and how that
## frame lies in the world (b: 1 to 8, or 0 for no marks), for the shader's worn_tiles(). A corridor's frame is its hall's,
## from either end to its middle; a crossing, and the middle cell of a hall, has none.
func ceiling_code(level: int, x: int, y: int) -> Color:
	var kind := lv.kind(level, x, y)
	if kind == "room":
		var r: Dictionary = lv.plan.rooms[int(lv.room_at[level][y * lv.W + x])]
		var sh := _shape(r)
		var wm := int(r.w) * S
		var hm := int(r.h) * S
		var m := Vector2(x - int(r.x) + 0.5, y - int(r.y) + 0.5) * S
		var c := AV.local_to_canon(sh.sym, wm, hm, m)
		var dx := AV.local_to_canon(sh.sym, wm, hm, m + Vector2(1, 0)) - c
		var dz := AV.local_to_canon(sh.sym, wm, hm, m + Vector2(0, 1)) - c
		var swap := absf(dx.y) > 0.5
		return _tile_code(sh.key, floori(c.x / S), floori(c.y / S), (dz.x if swap else dx.x) < 0.0, (dx.y if swap else dz.y) < 0.0, swap)
	if kind != "corridor":
		return Color(0, 0, 0)
	for along: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		if not _straight(level, x, y, along):
			continue
		var cell := ((level * lv.H + y) * lv.W + x) * 2 + along.y
		if not _halls.has(cell):
			var b := _run(level, Vector2i(x, y), -along)
			var n := b + _run(level, Vector2i(x, y), along)
			for i in n + 1:
				var q := Vector2i(x, y) + along * (i - b)
				_halls[((level * lv.H + q.y) * lv.W + q.x) * 2 + along.y] = Vector2i(i, n - i)
		var before: int = (_halls[cell] as Vector2i).x
		var after: int = (_halls[cell] as Vector2i).y
		if before == after:
			return Color(0, 0, 0)
		return _tile_code("hall:%d" % (before + after + 1), mini(before, after), 0, before > after, before > after, along.y != 0)
	return Color(0, 0, 0)

func _tile_code(key: String, cx: int, cz: int, flip_x: bool, flip_z: bool, swap: bool) -> Color:
	if not _from.has(key):
		_from[key] = Vector2i(int(_h(key + ":tx") * 200.0), int(_h(key + ":tz") * 200.0))
	var at: Vector2i = _from[key]
	return Color((cx + at.x) / 255.0, (cz + at.y) / 255.0, (1 + int(flip_x) + 2 * int(flip_z) + 4 * int(swap)) / 255.0)

## Whether a corridor cell is one of a hall running `along`: closed on both its sides, open on one end at least.
func _straight(level: int, x: int, y: int, along: Vector2i) -> bool:
	var side := Vector2i(along.y, along.x)
	return lv.kind(level, x, y) == "corridor" and _edge(level, x, y, side) != "open" and _edge(level, x, y, -side) != "open" \
		and (_edge(level, x, y, along) == "open" or _edge(level, x, y, -along) == "open")

func _run(level: int, c: Vector2i, way: Vector2i) -> int:
	var n := 0
	while n < 64 and _edge(level, c.x, c.y, way) == "open" and _straight(level, c.x + way.x, c.y + way.y, way.abs()):
		c += way
		n += 1
	return n

func _alike(level: int, c: Vector2i, way: Vector2i, side: Vector2i, kind: String, edge: String) -> int:
	var n := 0
	while n < 64 and _edge(level, c.x, c.y, way) == "open" and lv.kind(level, c.x + way.x, c.y + way.y) == kind and _edge(level, c.x + way.x, c.y + way.y, side) == edge:
		c += way
		n += 1
	return n

func _shape(r: Dictionary) -> AV.Shape:
	var id := int(r.id)
	if not _shapes_of.has(id):
		_shapes_of[id] = AV.shape_of(lv, r)
	return _shapes_of[id]

func _edge(level: int, x: int, y: int, side: Vector2i) -> String:
	if x < 0 or y < 0 or x >= lv.W or y >= lv.H:
		return "none"
	if side.x == 0:
		return lv.edges[level].horizontal[(y + maxi(side.y, 0)) * lv.W + x]
	return lv.edges[level].vertical[y * (lv.W + 1) + x + maxi(side.x, 0)]

# --- where nothing may go -------------------------------------------------------------------------------------------

func _index() -> void:
	_floor = ClinicFloor.new()
	_floor.lv = lv
	# The Annex keeps its hides in its view; the index asks the floor for them.
	var own := lv.hides
	if v != null:
		lv.hides = v.hides
	_floor._index()
	lv.hides = own
	for level in 2:
		for k: Rect2 in _floor._keep[level]:
			_file(_keep[level], k, k)
	if v == null:
		for r: Dictionary in lv.get_meta(&"dressing", []):
			_taken(int(r.level), r.aabb)
			if str(r.kind) == "ward_sign":
				(_signs[int(r.level)] as Array).append((r.aabb as AABB).get_center())
		for r: Dictionary in lv.get_meta(&"floor_dressing", []):
			if str(r.kind) == "hole":
				_taken(int(r.level), r.aabb)
		return
	for d: Dictionary in v.dressing:
		if str(d.type) == "skirting":
			continue   # what lies at a wall's foot stands off it (_at_foot)
		for b: Array in d.boxes:
			_taken(int(d.level), AnnexDress.aabb_of(d.xf, b[0], b[1]))
	for r: Dictionary in lv.get_meta(&"annex_dr3", []):
		_taken(int(r.level), r.aabb)
	for p: Array in v.panel_spots:
		var half := Vector3(0.6, 0.03, 0.3) if p[2] else Vector3(0.3, 0.03, 0.6)
		_taken(int(p[0]), AABB((p[1] as Vector3) - half, half * 2.0))
	for r: Dictionary in v.records:
		if str(r.type).contains("picture:"):
			var o := (r.xf as Transform3D).origin
			_taken(1 if o.y > LH else 0, AABB(o - Vector3(0.5, 0.4, 0.5), Vector3(1.0, 0.8, 1.0)))
	for s: Dictionary in v.signs:
		(_signs[int(s.level)] as Array).append(s.pos)

## A box that is taken, filed under the cells it lies in, so that a new thing asks only what is near it.
func _taken(level: int, box: AABB) -> void:
	_file(_busy[level], Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.06), box)

static func _file(where: Dictionary, r: Rect2, what: Variant) -> void:
	for y in range(floori(r.position.y / S), floori(r.end.y / S) + 1):
		for x in range(floori(r.position.x / S), floori(r.end.x / S) + 1):
			var c := Vector2i(x, y)
			if not where.has(c):
				where[c] = []
			(where[c] as Array).append(what)

## Whether a thing with this box may be there. `base` its floor's height.
func _free(kind: String, level: int, box: AABB) -> bool:
	var base := level * LH
	var plan := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	var from := Vector2i(floori(plan.position.x / S), floori(plan.position.y / S))
	var to := Vector2i(floori(plan.end.x / S), floori(plan.end.y / S))
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			for k: Rect2 in _keep[level].get(Vector2i(x, y), []):
				if k.intersects(plan):
					return false
	if kind in CEILING:
		if box.position.y < base + HANG_LOW:
			return false
		for at: Vector3 in _signs[level]:
			var c := box.get_center()
			if Vector2(at.x - c.x, at.z - c.z).length() < SIGN_CLEAR:
				return false
	elif not on_wall(kind) and (box.end.y > base + FLOOR_HIGH + 0.002):
		return false
	var roomy := box.grow(0.05)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			for b: AABB in _busy[level].get(Vector2i(x, y), []):
				if roomy.intersects(b):
					return false
	return true

## An Annex panel is a third larger than the Clinic's; what hangs lowest is not stretched, or it would be in reach.
static func _square(kind: String) -> Vector3:
	return Vector3(4.0 / 3.0, 1.0 if kind in ["grille_hang", "wool_hang"] else 1.1, 4.0 / 3.0)

static func on_wall(kind: String) -> bool:
	return kind == "plaster_lath" or kind in ANNEX_WALL

# --- the models -----------------------------------------------------------------------------------------------------

static var _models := {}

## A model's corners, once: {v, n, c, i (three a triangle), box}. Colours are linear, the air's shade already in them.
static func model(kind: String) -> Dictionary:
	if _models.has(kind):
		return _models[kind]
	var root := (load("res://assets/props/wear/%s.glb" % kind) as PackedScene).instantiate()
	var out := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var a := mi.mesh.surface_get_arrays(0)
		out = {"v": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "c": a[Mesh.ARRAY_COLOR], "i": a[Mesh.ARRAY_INDEX], "box": mi.mesh.get_aabb()}
	root.free()
	# The same faces for a mirrored copy, which would be inside out.
	var back := (out.i as PackedInt32Array).duplicate()
	for k in range(0, back.size(), 3):
		var one := back[k + 1]
		back[k + 1] = back[k + 2]
		back[k + 2] = one
	out["back"] = back
	out["paints"] = {}
	_models[kind] = out
	return out

## The mesh a thing with its middle at `mid` is put into: [its name, whether the floor has it].
func _patch(kind: String, level: int, mid: Vector3) -> Array:
	var up := v == null and kind in CEILING
	var c := Vector4i(level, floori(mid.x / (S * Level.CHUNK)), floori(mid.z / (S * Level.CHUNK)), int(up))
	if not _patches.has(c):
		var key := "%d_%d_%d_%s" % [c.x, c.y, c.z, "aprops" if v != null else ("ceiling" if up else "wall")]
		_patches[c] = [key, lv.has_node(NodePath(key))]
	return _patches[c]

## Puts one down: written into the records, and into the floor's meshes when all are chosen (_commit).
func _put(kind: String, level: int, room: int, xf: Transform3D, corr: float, ask := "") -> void:
	var box := xf * (model(kind).box as AABB)
	var mid := box.get_center()
	var patch := _patch(kind, level, mid)
	if not patch[1]:
		_fresh[patch[0]] = true
	_tris += tris_of(kind)
	_count[kind] = int(_count.get(kind, 0)) + 1
	_taken(level, box)
	records.append({"kind": kind, "level": level, "room": room, "cell": Vector2i(floori(mid.x / S), floori(mid.z / S)), "aabb": box, "xf": xf, "corr": corr, "chunk": patch[0], "ask": ask})

static func tris_of(kind: String) -> int:
	return (model(kind).i as PackedInt32Array).size() / 3

## How much of its paint a thing shows, from the Clinic's corruption where it is, or in the Annex by its kind.
static func tone(kind: String, annex: bool, corr: float) -> float:
	if annex:
		return float(TONE_ANNEX.get(kind, 1.0))
	return lerpf(TONE_NEAR, TONE_FAR_WALL if kind == "plaster_lath" else TONE_FAR, smoothstep(TURNS.x, TURNS.y, corr))

## A record's triangles, into the mesh of the floor's own that is there. Its UV is its middle on the floor plan, by which
## the shader hides it (keep_clear); in the Clinic its COLOR.a says how grimed it is, under a half to be known by.
func _bake(r: Dictionary) -> void:
	var kind := str(r.kind)
	var m := model(kind)
	var xf: Transform3D = r.xf
	var key := str(r.chunk)
	if not _extra.has(key):
		var there := lv.get_node_or_null(NodePath(key)) as MeshInstance3D
		_extra[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "u": PackedVector2Array(), "i": PackedInt32Array(),
			"from": there.mesh.surface_get_array_len(0) if there != null else 0}
	var e: Dictionary = _extra[key]
	var mid := (r.aabb as AABB).get_center()
	var uv := Vector2(mid.x, mid.z)
	if v != null:
		uv += Vector2(UV_MARK, UV_MARK)
	var mv: PackedVector3Array = m.v
	var uvs := PackedVector2Array()
	uvs.resize(mv.size())
	uvs.fill(uv)
	var pts: PackedVector3Array = e.v
	var ns: PackedVector3Array = e.n
	var cols: PackedColorArray = e.c
	var mids: PackedVector2Array = e.u
	var from := int(e.from) + pts.size()
	# Whole arrays at a time: corner by corner this was most of what the ruin cost.
	pts.append_array(xf * mv)
	ns.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (m.n as PackedVector3Array))
	cols.append_array(_painted(kind, tone(kind, v != null, float(r.corr)), 1.0 if v != null else clampf(float(r.corr), 0.0, GRIME_MOST) * 0.45))
	mids.append_array(uvs)
	var mi: PackedInt32Array = m.back if xf.basis.determinant() < 0.0 else m.i
	var ids: PackedInt32Array = e.i
	var at := ids.size()
	ids.resize(at + mi.size())
	for k in mi.size():
		ids[at + k] = from + mi[k]
	e.v = pts
	e.n = ns
	e.c = cols
	e.u = mids
	e.i = ids

## A model's paint, `part` of it, with `a` in every corner's alpha. Kept, in steps too small to see, for the next one.
static func _painted(kind: String, part: float, a: float) -> PackedColorArray:
	var m := model(kind)
	var grime := roundi(a * 100.0) if a < 1.0 else 255
	var key := roundi(part * 20.0) * 256 + grime
	if not (m.paints as Dictionary).has(key):
		var of: PackedColorArray = m.c
		var out := PackedColorArray()
		out.resize(of.size())
		var k := roundi(part * 20.0) / 20.0
		var alpha := grime / 100.0 if grime < 255 else 1.0
		for i in of.size():
			out[i] = Color(of[i].r * k, of[i].g * k, of[i].b * k, alpha)
		(m.paints as Dictionary)[key] = out
	return (m.paints as Dictionary)[key]

func _commit() -> void:
	for r in records:
		if Pace.due(): await Pace.next()
		_bake(r)
	for key: String in _extra:
		if Pace.due(): await Pace.next()
		var e: Dictionary = _extra[key]
		var mi := lv.get_node_or_null(NodePath(key)) as MeshInstance3D
		var arrays := []
		if mi == null:
			mi = MeshInstance3D.new()
			mi.name = key
			mi.material_override = v.mat_props if v != null else (lv.mat_ceiling if key.ends_with("ceiling") else lv.mat_wall)
			lv.add_child(mi)
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = e.v
			arrays[Mesh.ARRAY_NORMAL] = e.n
			arrays[Mesh.ARRAY_COLOR] = e.c
			arrays[Mesh.ARRAY_TEX_UV] = e.u
			arrays[Mesh.ARRAY_INDEX] = e.i
		else:
			arrays = mi.mesh.surface_get_arrays(0)
			arrays[Mesh.ARRAY_VERTEX] = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array) + (e.v as PackedVector3Array)
			arrays[Mesh.ARRAY_NORMAL] = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array) + (e.n as PackedVector3Array)
			arrays[Mesh.ARRAY_COLOR] = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray) + (e.c as PackedColorArray)
			arrays[Mesh.ARRAY_TEX_UV] = (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array) + (e.u as PackedVector2Array)
			if arrays[Mesh.ARRAY_TANGENT] != null:
				# No material here has a normal map; the array only has to be as long as the rest.
				var tan: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				var at := tan.size()
				tan.resize(at + (e.v as PackedVector3Array).size() * 4)
				for i in range(at, tan.size(), 4):
					tan[i] = 1.0
					tan[i + 3] = 1.0
				arrays[Mesh.ARRAY_TANGENT] = tan
			arrays[Mesh.ARRAY_INDEX] = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array) + (e.i as PackedInt32Array)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mi.mesh = mesh

## The frame of a thing hung at `at` under the ceiling of `level`, turned by `yaw`.
static func _hung(level: int, at: Vector2, yaw: float, size := Vector3.ONE, mirror := false) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size * Vector3(-1.0 if mirror else 1.0, 1, 1)), Vector3(at.x, level * LH + LH - 0.001, at.y))

## The frame on the wall of side `side` of the cell with its middle at `c`, `along` metres from the wall's middle, `up`.
static func _walled(level: int, c: Vector2, side: Vector2i, along: float, up: float, size := Vector3.ONE, mirror := false, upside := false) -> Transform3D:
	var n := Vector3(-side.x, 0, -side.y)
	var x := Vector3.UP.cross(n)
	var b := Basis(x, Vector3.UP, n)
	if upside:
		b = b * Basis(Vector3.BACK, PI)
	var o := Vector3(c.x, level * LH + up, c.y) - n * (S * 0.5 - FACE) + x * along
	return Transform3D(b * Basis.from_scale(size * Vector3(-1.0 if mirror else 1.0, 1, 1)), o)

# --- the Clinic -----------------------------------------------------------------------------------------------------

func _clinic() -> void:
	var cd: RefCounted = _floor._cd
	var tries: Array[Dictionary] = []
	for level in 2:
		for y in lv.H:
			if Pace.due(): await Pace.next()
			for x in lv.W:
				var kind := lv.kind(level, x, y)
				var d := lv.dist[lv.pidx(level, x, y)]
				if (kind != "corridor" and kind != "room") or d <= LIFT_CLEAR:
					continue
				var t := lv.corruption(level, x, y)
				var grow := smoothstep(0.05, 0.8, t)
				var a := lerpf(0.05, 0.6, grow) if how == 1 else lerpf(0.25, 1.0, grow)
				if kind == "corridor":
					a *= 2.0 if how == 1 else 1.4   # where people walk
				var key := "%d:%d:%d" % [level, x, y]
				var c := Vector2i(x, y)
				if not lv._want_panel(level, x, y) and _h(key + ":up") < a * 0.30 and not _open_over(level, x, y):
					tries.append({"part": "ceiling", "key": key + ":up", "level": level, "c": c, "t": t})
				for side in DIRS:
					if _edge(level, x, y, side) != "wall":
						continue
					var k := "%s:%d:%d" % [key, side.x, side.y]
					if _h(k + ":wall") < a * 0.11:
						tries.append({"part": "wall", "key": k + ":wall", "level": level, "c": c, "t": t, "side": side})
					if _h(k + ":foot") < a * 0.13:
						tries.append({"part": "floor", "key": k + ":foot", "level": level, "c": c, "t": t, "side": side})
	# The corridors' mostly first, so that when there is no more to be had it is the rooms that go without.
	for q in tries:
		q["turn"] = _h(q.key + ":order") * (0.5 if lv.kind(q.level, q.c.x, q.c.y) == "corridor" else 1.0)
	tries.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.turn < q.turn or (p.turn == q.turn and str(p.key) < str(q.key)))
	for q in tries:
		if _tris >= most(lv.plan) - 560:
			break
		if Pace.due(): await Pace.next()
		match str(q.part):
			"ceiling": _clinic_ceiling(q, cd)
			"wall": _clinic_wall(q, cd)
			_: _clinic_foot(q)

func _open_over(level: int, x: int, y: int) -> bool:
	return level == 0 and lv.kind(1, x, y) in ["atriumOpen", "stair"]

## On the lower storey a thing overhead could stand in a line of sight that comes down through an opening: only where
## none does (client/clinic_dress.gd's rule for its own high pieces).
func _high_ok(level: int, c: Vector2i, cd: RefCounted) -> bool:
	if level == 1 or cd._no_hole_near(c, 8):
		return true
	var id := int(lv.room_at[level][c.y * lv.W + c.x])
	if id < 0 or not cd.closed_room(lv.plan.rooms[id]):
		return false
	# Closed on every side, but not open above, as the atrium's foot is.
	var r: Dictionary = lv.plan.rooms[id]
	for y in range(int(r.y), int(r.y) + int(r.h)):
		for x in range(int(r.x), int(r.x) + int(r.w)):
			if _open_over(level, x, y):
				return false
	return true

## The same of any cell of a room.
func _open_room(r: Dictionary) -> bool:
	var id := int(r.id)
	if not _under_open.has(id):
		_under_open[id] = false
		for y in range(int(r.y), int(r.y) + int(r.h)):
			for x in range(int(r.x), int(r.x) + int(r.w)):
				if _open_over(int(r.level), x, y):
					_under_open[id] = true
	return _under_open[id]

func _clinic_ceiling(q: Dictionary, cd: RefCounted) -> void:
	var c: Vector2i = q.c
	var level := int(q.level)
	if not _high_ok(level, c, cd):
		return
	var pick := _h(q.key + ":kind")
	var kind := "open_tile" if pick < 0.30 else ("panel_hang" if pick < 0.52 else ("cable_loop" if pick < 0.74 else ("light_hang" if pick < 0.88 else "pipe_burst")))
	var mid := (Vector2(c) + Vector2(0.5, 0.5)) * S
	var room := Rect2(Vector2(c) * S, Vector2(S, S)).grow(-FACE - 0.02)
	for i in 6:
		var k := "%s:%d" % [q.key, i]
		var yaw := floorf(_h(k + ":yaw") * 4.0) * PI * 0.5
		# A panel is one of the ceiling's own half-metre squares.
		var at := mid + Vector2(floorf(_h(k + ":x") * 4.0) - 1.5, floorf(_h(k + ":z") * 4.0) - 1.5) * 0.5
		if kind != "open_tile" and kind != "panel_hang":
			at = mid + (Vector2(_h(k + ":x"), _h(k + ":z")) - Vector2(0.5, 0.5)) * 1.3
			yaw += (_h(k + ":skew") - 0.5) * 0.2
		var xf := _hung(level, at, yaw, Vector3.ONE, _h(k + ":m") < 0.5)
		var box := xf * (model(kind).box as AABB)
		if (kind != "open_tile" and kind != "panel_hang" and not room.encloses(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))) or not _free(kind, level, box):
			continue
		_put(kind, level, -1, xf, float(q.t))
		return

func _clinic_wall(q: Dictionary, cd: RefCounted) -> void:
	var c: Vector2i = q.c
	var level := int(q.level)
	var side: Vector2i = q.side
	var s: Dictionary = cd._slot(level, c, side)
	var top := float(cd._furniture_top(s))
	var size := 0.85 + 0.25 * _h(q.key + ":size")
	var up := 0.0
	if cd.closed_run(level, c, side) and top <= 0.0 and not cd._crowds(level, cd._strip(s, 0.8, 0.16), 1.3):
		up = 1.42 + 0.39 * size
	elif top < 2.0 and _high_ok(level, c, cd):
		up = 3.14 - 0.39 * size
	else:
		return
	var xf := _walled(level, (Vector2(c) + Vector2(0.5, 0.5)) * S, side, (_h(q.key + ":along") - 0.5) * 0.5, up, Vector3(size, size, 1.0), _h(q.key + ":m") < 0.5, _h(q.key + ":up") < 0.5)
	# The rule for what is not on a closed run: over HANG_LOW, or not at all; a patch this size is lower, so it lies nearly flat.
	if up > 2.2:
		xf.basis = xf.basis * Basis.from_scale(Vector3(1.0, 0.62, 1.0))
		xf.origin.y = level * LH + 3.16 - 0.39 * size * 0.62
	var box := xf * (model("plaster_lath").box as AABB)
	if (up > 2.2 and box.position.y < level * LH + HANG_LOW) or not _free("plaster_lath", level, box):
		return
	_put("plaster_lath", level, -1, xf, float(q.t))

func _clinic_foot(q: Dictionary) -> void:
	var c: Vector2i = q.c
	var level := int(q.level)
	var kind := "fallen_panel" if _h(q.key + ":kind") < 0.4 else "tile_heap"
	for i in 3:
		var k := "%s:%d" % [q.key, i]
		var size := 0.8 + 0.2 * _h(k + ":size")
		var xf := _walled(level, (Vector2(c) + Vector2(0.5, 0.5)) * S, q.side, (_h(k + ":along") - 0.5) * 0.8, 0.001, Vector3(size, size, 1.0), _h(k + ":m") < 0.5)
		var box := xf * (model(kind).box as AABB)
		if _free(kind, level, box):
			_put(kind, level, -1, xf, float(q.t))
			return

# --- the Annex ------------------------------------------------------------------------------------------------------

func _annex() -> void:
	# The halls first: there are more of them. Each length once, and hung in every hall of that length or in none.
	var halls := {}
	for st in stretches():
		if int(st.cells) >= HALL_FROM:
			if not halls.has(int(st.cells)):
				halls[int(st.cells)] = []
			(halls[int(st.cells)] as Array).append(st)
	var groups := {}
	for r: Dictionary in lv.plan.rooms:
		var key := _shape(r).key
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(r)
	# What each asks for: the halls first, where people walk, then the rooms in turn, so that when there is no more to be
	# had it is the last asked of all of them that go without.
	var asks: Array[Dictionary] = []
	for n: int in halls:
		var pairs := maxi(1, roundi(n / (2.3 if how == 1 else 3.0)))
		if 2 * (halls[n] as Array).size() > most(lv.plan) / A_THING / 5.0:
			pairs = 1   # so many halls of one length: a second thing in each would leave nothing for the rest of the floor
		for i in pairs:
			# What will hang in most places first, while there is room under the limit.
			asks.append({"turn": -1.0 - (halls[n] as Array).size() / 100.0, "key": "hall:%d:%d" % [n, i], "hall": halls[n], "n": n})
	for key: String in groups:
		var sh := _shape(groups[key][0])
		var kind := str(groups[key][0].kind)
		if kind == "lobby":
			continue
		var name := str(hash(key))
		var area := sh.cw * sh.ch
		var round_ := (sh.cw + sh.ch) * 2
		for i in clampi(roundi(area * (0.12 if how == 1 else 0.24)), 1, 4 if how == 1 else 7):
			asks.append({"turn": i, "key": "%s:up:%d" % [name, i], "rooms": groups[key], "part": "ceiling"})
		for i in clampi(roundi(round_ * (0.10 if how == 1 else 0.20)), 1, 2 if how == 1 else 4):
			asks.append({"turn": i, "key": "%s:wall:%d" % [name, i], "rooms": groups[key], "part": "wall"})
		for i in clampi(roundi(round_ * (0.05 if how == 1 else 0.10)), 0 if how == 1 else 1, 2):
			asks.append({"turn": i, "key": "%s:foot:%d" % [name, i], "rooms": groups[key], "part": "floor"})
	for q in asks:
		q["order"] = _h(q.key + ":order")
	asks.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		return p.turn < q.turn or (p.turn == q.turn and p.order < q.order))
	for kind: String in CEILING + ANNEX_WALL + ANNEX_FOOT:
		if Pace.due(): await Pace.next()
		model(kind)   # (each read from its file once a game)
	for q in asks:
		if Pace.due(): await Pace.next()
		if q.has("hall"):
			_hall(q)
		else:
			_room(q)
	if Pace.due(): await Pace.next()
	_even()
	if Pace.due(): await Pace.next()
	for r in records:
		if int(r.room) >= 0:
			v.records.append({"room": int(r.room), "type": "wear:" + str(r.kind), "xf": r.xf})

## The halls of AnnexDress.bare_stretches, the same ones in the same order, in a sixth of the time: the cupboards' cells
## are worked out once, where that asks every cupboard for every cell.
func stretches() -> Array[Dictionary]:
	var shut := {}
	for pc: AnnexDress.Furniture.Piece in lv.pieces:
		if pc.room < 0:
			for y in range(floori(pc.foot.position.y / 200.0), ceili(pc.foot.end.y / 200.0)):
				for x in range(floori(pc.foot.position.x / 200.0), ceili(pc.foot.end.x / 200.0)):
					shut[Vector3i(x, y, pc.level)] = true
	var out: Array[Dictionary] = []
	for level in 2:
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var side := Vector2i(dir.y, dir.x)
			for a in (lv.H if dir.x == 1 else lv.W):
				var n := 0
				for b in (lv.W if dir.x == 1 else lv.H) + 1:
					var c := dir * b + side * a
					if lv.kind(level, c.x, c.y) == "corridor" and _edge(level, c.x, c.y, side) == "wall" and _edge(level, c.x, c.y, -side) == "wall" \
							and (n == 0 or _edge(level, c.x, c.y, -dir) == "open") and not shut.has(Vector3i(c.x, c.y, level)):
						n += 1
						continue
					if n > 0:
						out.append({"level": level, "from": c - dir * n, "dir": dir, "cells": n})
					n = 0
	return out

## Whether all of `spots` ({level, xf}) may be taken by `kind`; and if so takes them. All or none.
func _all_of(kind: String, spots: Array[Dictionary], ask: String) -> bool:
	if _tris + tris_of(kind) * spots.size() > most(lv.plan):
		return false
	var box: AABB = model(kind).box
	var boxes: Array[AABB] = []
	for i in spots.size():
		var b := (spots[i].xf as Transform3D) * box
		if not _free(kind, int(spots[i].level), b):
			return false
		for j in i:
			if int(spots[j].level) == int(spots[i].level) and b.intersects(boxes[j]):
				return false
		boxes.append(b)
	var fresh := {}
	for i in spots.size():
		var patch := _patch(kind, int(spots[i].level), boxes[i].get_center())
		if not patch[1] and not _fresh.has(patch[0]):
			fresh[patch[0]] = true
	if fresh.size() + _fresh.size() > MOST_NEW:
		return false
	for s in spots:
		_put(kind, int(s.level), int(s.get("room", -1)), s.xf, 0.0, ask)
	return true

## `kinds`, the one there is least of first, by the triangles they have come to, so that a floor gets more of the cheap
## ones; those near each other in an order of the ask's own. None of which there
## would be too many with `more`, nor those of which `more` would take most of what the floor may have: a thing that is
## hung in every hall of a length may be forty of one kind at once.
func _least(kinds: Array[String], ask: String, more: int) -> Array[String]:
	var out: Array[String] = []
	var by := {}
	for k in kinds:
		if int(_count.get(k, 0)) + more <= most(lv.plan) / A_THING * SHARE and more * tris_of(k) <= most(lv.plan) * 0.3:
			out.append(k)
			by[k] = (float(_count.get(k, 0)) + 2.0 * _h(ask + ":" + k)) * tris_of(k)
	out.sort_custom(func(a: String, b: String) -> bool: return by[a] < by[b])
	return out

## Of no kind more than SHARE of all: what there is too much of goes, ask by ask, wherever that ask was hung. The highest
## number of a kind is sought with which it comes out, and of each kind the asks are kept that come nearest to it.
func _even() -> void:
	var size_of := {}   # kind -> ask -> how many
	for r in records:
		if not size_of.has(r.kind):
			size_of[r.kind] = {}
		size_of[r.kind][r.ask] = int(size_of[r.kind].get(r.ask, 0)) + 1
	var top := 0
	for k: String in size_of:
		top = maxi(top, int(_count[k]))
	if top <= records.size() * SHARE:
		return
	for cap in range(top, 0, -1):
		var kept := {}
		var all := 0
		var highest := 0
		for k: String in size_of:
			# Every number that some of the asks come to together, with the asks that do.
			var sums := {0: []}
			for ask: String in size_of[k]:
				for n: int in sums.keys():
					var more: int = n + int(size_of[k][ask])
					if more <= cap and not sums.has(more):
						sums[more] = (sums[n] as Array) + [ask]
			var best: int = sums.keys().max()
			for ask: String in sums[best]:
				kept[ask] = true
			all += best
			highest = maxi(highest, best)
		if highest <= all * SHARE:
			var left: Array[Dictionary] = []
			for r in records:
				if kept.has(r.ask):
					left.append(r)
				else:
					_count[r.kind] = int(_count[r.kind]) - 1
					_tris -= tris_of(str(r.kind))
			records = left
			return
	records = []

## A thing in a hall, and the same again where one is after turning the hall end for end; in every hall of this length.
func _hall(q: Dictionary) -> void:
	var n := int(q.n)
	# A kind for which there is no room in every hall of this length gives way to the next.
	var all: Array[String] = CEILING + ANNEX_WALL + ANNEX_FOOT
	var kinds := _least(all, q.key, 2 * (q.hall as Array).size())
	for i in mini(24, kinds.size() * 4):
		var kind := kinds[i / 4]
		var k := "%s:%d" % [q.key, i]
		# Its cell along the hall, never the first (the signs hang there) nor the middle one, which is its own twin.
		var at := 1 + int(_h(k + ":at") * float(n / 2 - 1))
		var one := _in_hall(kind, k, at)
		var box: AABB = model(kind).box
		var twin := Transform3D(Basis(Vector3.UP, PI), Vector3(n * S, 0, 0)) * one
		var spots: Array[Dictionary] = []
		for st: Dictionary in q.hall:
			if not st.has("frame"):
				var d: Vector2i = st.dir
				var x := Vector3(d.x, 0, d.y)
				var from: Vector2i = st.from
				st["frame"] = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3((from.x + 0.5) * S, int(st.level) * LH, (from.y + 0.5) * S) - x * (S * 0.5))
			for w: Transform3D in [one, twin]:
				spots.append({"level": int(st.level), "xf": (st.frame as Transform3D) * w})
			if spots.size() == 2 and not (_free(kind, int(st.level), (spots[0].xf as Transform3D) * box) and _free(kind, int(st.level), (spots[1].xf as Transform3D) * box)):
				break   # not even in the first of them
		if spots.size() == 2 * (q.hall as Array).size() and _all_of(kind, spots, q.key):
			return

## The frame of a thing in cell `at` of a hall: x along it from its end, z across from its middle, y up from its floor.
func _in_hall(kind: String, k: String, at: int) -> Transform3D:
	var c := Vector2((at + 0.5) * S, 0.0)
	var side := Vector2i(0, 1 if _h(k + ":side") < 0.5 else -1)
	var m := _h(k + ":m") < 0.5
	match kind:
		"paper_sheet":
			return _walled(0, c, side, 0.25 + 0.5 * floorf(_h(k + ":x") * 4.0) - 1.0, 2.70, Vector3(0.95, 0.95, 1.0), m)
		"trunk_hang":
			return _walled(0, c, side, (_h(k + ":x") - 0.5) * 0.6, TRUNK_UP, Vector3.ONE, m)
		"fallen_panel", "carpet_curl", "paper_roll", "paper_spill":
			return _at_foot(c, side, (_h(k + ":x") - 0.5) * 0.7, m)
		"open_tile", "panel_hang", "grille_hang", "wool_hang":
			# One of the ceiling's own panels: three to a cell.
			return _hung(0, c + Vector2((floorf(_h(k + ":x") * 3.0) - 1.0) * S / 3.0, side.y * S / 3.0), PI if _h(k + ":yaw") < 0.5 else 0.0, _square(kind), m)
	return _hung(0, c + Vector2((_h(k + ":x") - 0.5) * 1.2, side.y * 0.55), (PI if _h(k + ":yaw") < 0.5 else 0.0) + (_h(k + ":skew") - 0.5) * 0.1, Vector3.ONE, m)

## Against the foot of an Annex wall: clear of its skirting, and no further out than anywhere else.
static func _at_foot(c: Vector2, side: Vector2i, along: float, m: bool) -> Transform3D:
	var xf := _walled(0, c, side, along, 0.001, Vector3(0.95, 0.95, 0.92), m)
	xf.origin -= Vector3(side.x, 0, side.y) * (AnnexDress.SKIRT_T + 0.001)
	return xf

## A thing in a room, in the frame its shape gives it; in every room of that shape.
func _room(q: Dictionary) -> void:
	var rooms: Array = q.rooms
	var sh := _shape(rooms[0])
	var wide := Vector2(sh.cw * S, sh.ch * S)
	for f in sh.feats:
		if f.cell and str(q.part) == "ceiling":
			return
	var of: Array[String] = {"ceiling": CEILING, "wall": ANNEX_WALL, "floor": ANNEX_FOOT}[str(q.part)]
	var kinds := _least(of, q.key, rooms.size())
	for i in mini(12, kinds.size() * 6):
		var kind := kinds[i / 6]
		var k := "%s:%d" % [q.key, i]
		var m := _h(k + ":m") < 0.5
		var xf: Transform3D
		if str(q.part) == "ceiling":
			var c := Vector2i(int(_h(k + ":cx") * sh.cw), int(_h(k + ":cz") * sh.ch))
			var at := (Vector2(c) + Vector2(0.5, 0.5)) * S
			var yaw := floorf(_h(k + ":yaw") * 4.0) * PI * 0.5
			if kind in SQUARE:
				at += Vector2(floorf(_h(k + ":x") * 3.0) - 1.0, floorf(_h(k + ":z") * 3.0) - 1.0) * S / 3.0
				xf = _hung(0, at, yaw, _square(kind), m)
			else:
				at += (Vector2(_h(k + ":x"), _h(k + ":z")) - Vector2(0.5, 0.5)) * 1.4
				xf = _hung(0, at, yaw + (_h(k + ":skew") - 0.5) * 0.2, Vector3.ONE, m)
			var b := xf * (model(kind).box as AABB)
			if kind != "open_tile" and not Rect2(Vector2.ZERO, wide).grow(-FACE - 0.02).encloses(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)):
				continue
		else:
			var side := DIRS[int(_h(k + ":side") * 4.0)]
			var count := sh.cw if side.x == 0 else sh.ch
			var j := int(_h(k + ":cx") * count)
			var c := Vector2i(j, 0 if side.y < 0 else sh.ch - 1) if side.x == 0 else Vector2i(0 if side.x < 0 else sh.cw - 1, j)
			var mid := (Vector2(c) + Vector2(0.5, 0.5)) * S
			var line := mid + Vector2(side) * (S * 0.5)
			var plain := true
			for f in sh.feats:
				if (f.m as Vector2).distance_to(line) < 0.1 or (f.cell and (f.m as Vector2).distance_to(mid) < 0.1):
					plain = false
			if not plain:
				continue
			if kind == "trunk_hang":
				xf = _walled(0, mid, side, (_h(k + ":x") - 0.5) * 0.6, TRUNK_UP, Vector3.ONE, m)
			elif kind == "paper_sheet":
				xf = _walled(0, mid, side, 0.25 + 0.5 * floorf(_h(k + ":x") * 4.0) - 1.0, 2.70, Vector3(0.95, 0.95, 1.0), m)
			else:
				xf = _at_foot(mid, side, (_h(k + ":x") - 0.5) * 0.7, m)
		var spots: Array[Dictionary] = []
		var ok := true
		for r: Dictionary in rooms:
			var level := int(r.level)
			ok = ok and not (str(q.part) == "ceiling" and _open_room(r))
			if not _frames.has(int(r.id)):
				_frames[int(r.id)] = AV.room_xf(r, _shape(r).sym)
			spots.append({"level": level, "room": int(r.id), "xf": (_frames[int(r.id)] as Transform3D) * xf})
			if spots.size() == 1 and not _free(kind, level, (spots[0].xf as Transform3D) * (model(kind).box as AABB)):
				ok = false
			if not ok:
				break
			if on_wall(kind):
				# Nothing tall before it.
				var b := (spots[-1].xf as Transform3D) * (model(kind).box as AABB)
				for f: Dictionary in _floor._cd._furniture[level]:
					if float(f.top) > 2.1 and (f.rect as Rect2).intersects(Rect2(b.position.x, b.position.z, b.size.x, b.size.z).grow(0.05)):
						ok = false
		if ok and _all_of(kind, spots, q.key):
			return

# --- clear of the floor's dangers -----------------------------------------------------------------------------------

## The boxes a "dangers" block's records keep clear: {level, rect, calm}, the calm ones first. From what every screen is
## sent alike: kind, spot, storey and size.
static func danger_boxes(annex: bool, block: Variant) -> Array[Dictionary]:
	var calm: Array[Dictionary] = []
	var out: Array[Dictionary] = []
	if not block is Dictionary:
		return out
	for r: Variant in (block as Dictionary).get("r", []):
		if not r is Dictionary:
			continue
		var kind := str(r.get("kind", ""))
		var level := clampi(int(r.get("level", 0)), 0, 1)
		var at := Vector2(float(r.get("x", 0.0)), float(r.get("z", 0.0)))
		var n: Array = r.get("n", []) if r.get("n", []) is Array else []
		if kind == "failing_lights" and n.size() > 1:
			# The whole stretch of corridor its lamps are in.
			var half := Vector2(float(n[0]), float(n[1])) * 0.5
			if absf(sin(float(r.get("yaw", 0.0)))) > 0.5:
				half = Vector2(half.y, half.x)
			out.append({"level": level, "rect": Rect2(at - half, half * 2.0), "calm": false})
			continue
		var zones := AnnexFloor.danger_zones({"r": [r]}) if annex else ClinicFloor.danger_zones({"r": [r]})
		for l in 2:
			for z0: Rect2 in zones[l]:
				# The breakers' own box is only their middle: a heap beside them would lie under a cabinet's door.
				var z := z0.grow(0.6) if kind == "breakers" else z0
				(calm if kind == "trapdoor" else out).append({"level": l, "rect": z, "calm": kind == "trapdoor"})
				if annex and kind == "trapdoor" and l == 1:
					calm.append({"level": 0, "rect": z, "calm": true})
		if not annex:
			for z: Dictionary in ClinicDress.lock_zones({"r": [r]}):
				var b: AABB = z.box
				out.append({"level": int(z.level), "rect": Rect2(b.position.x, b.position.z, b.size.x, b.size.z), "calm": false})
	calm.append_array(out)
	return calm

## Whether a record is hidden by those boxes: as the shader does it, by its middle.
static func hidden(rec: Dictionary, boxes: Array[Dictionary]) -> bool:
	var c := (rec.aabb as AABB).get_center()
	for b in boxes:
		if int(b.level) == int(rec.level) and (b.rect as Rect2).grow(ZONE_GROW).has_point(Vector2(c.x, c.z)):
			return true
	return false

## Called with the "dangers" block when a record first shows (client/dangers/dangers_view.gd). Sets numbers on the
## floor's own materials and builds nothing. Nothing on a floor with no wear.
static func keep_clear(level: Variant, block: Variant) -> void:
	if not level is Level or not (level as Level).has_meta(&"wear"):
		return
	var lv0 := level as Level
	var boxes := danger_boxes(lv0.has_meta(&"annex"), block)
	if boxes.size() > ZONES:
		push_error("wear: %d danger boxes, the shaders hold %d" % [boxes.size(), ZONES])
	var rects := PackedVector4Array()
	var storeys := PackedFloat32Array()
	for i in ZONES:
		if i < boxes.size():
			var r := (boxes[i].rect as Rect2).grow(ZONE_GROW)
			rects.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
			storeys.append(float(boxes[i].level) + (10.0 if boxes[i].calm else 0.0))
		else:
			rects.append(Vector4.ZERO)
			storeys.append(0.0)
	for m in worn_materials(lv0):
		m.set_shader_parameter("wear_clear", rects)
		m.set_shader_parameter("wear_storey", storeys)
