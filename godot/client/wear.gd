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
const MOST_ANNEX: Array[int] = [0, 18000, 26000]
## At most this many meshes that were not there: each is a draw more.
const MOST_NEW := 6
## The boxes the shaders hold (wear_clear).
const ZONES := 24
## A thing is hidden when its middle is this near a danger's box.
const ZONE_GROW := 0.6
## Added in the Annex to a broken thing's UV, its middle on the floor, to tell it from the door frames in that mesh's
## material, which have UVs of their own (client/annex_shade.gdshader).
const UV_MARK := 1000.0
const CEILING: Array[String] = ["open_tile", "panel_hang", "cable_loop", "light_hang", "pipe_burst"]
## What hangs or lies in the Annex's halls, one drawn for each place.
const HALL: Array[String] = ["open_tile", "fallen_panel", "panel_hang", "paper_sheet", "open_tile", "light_hang", "panel_hang", "fallen_panel", "cable_loop"]
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var lv: Level
var v: AV = null
var how := 0
var _seed := ""
var records: Array[Dictionary] = []
var _tris := 0
## The patches in which nothing of the floor's own is there to put a thing into: each is a draw more.
var _fresh := {}
var _extra := {}
var _shapes_of := {}
## The keep-out rectangles, and boxes of what already hangs, per storey.
var _floor: RefCounted = null
var _busy: Array = [[], []]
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
	_index()
	if v == null:
		_clinic()
	else:
		_annex()
	_commit()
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
	var kind := lv.kind(level, x, y)
	var key := ""
	var turned := false
	if kind == "room":
		var r: Dictionary = lv.plan.rooms[int(lv.room_at[level][y * lv.W + x])]
		var sh := _shape(r)
		var m := Vector2((x - int(r.x) + 0.5) * S, (y - int(r.y) + 0.5) * S) + Vector2(side) * (S * 0.5)
		var c := AV.local_to_canon(sh.sym, int(r.w) * S, int(r.h) * S, m)
		key = "%s|%d,%d" % [sh.key, roundi(c.x), roundi(c.y)]
		turned = AV.room_xf(r, sh.sym).basis.determinant() < 0.0
	else:
		var edge := _edge(level, x, y, side)
		var left := Vector2i(side.y, -side.x)
		var before := _alike(level, Vector2i(x, y), left, side, kind, edge)
		var after := _alike(level, Vector2i(x, y), -left, side, kind, edge)
		key = "%s|%s|%d|%d" % [kind, edge, before + after + 1, before]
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
		var before := _run(level, Vector2i(x, y), -along)
		var after := _run(level, Vector2i(x, y), along)
		if before == after:
			return Color(0, 0, 0)
		return _tile_code("hall:%d" % (before + after + 1), mini(before, after), 0, before > after, before > after, along.y != 0)
	return Color(0, 0, 0)

func _tile_code(key: String, cx: int, cz: int, flip_x: bool, flip_z: bool, swap: bool) -> Color:
	return Color((cx + int(_h(key + ":tx") * 200.0)) / 255.0, (cz + int(_h(key + ":tz") * 200.0)) / 255.0, (1 + int(flip_x) + 2 * int(flip_z) + 4 * int(swap)) / 255.0)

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
	var vert: Array = lv.edges[level].vertical
	var hor: Array = lv.edges[level].horizontal
	if side == Vector2i(0, -1): return hor[y * lv.W + x]
	if side == Vector2i(0, 1): return hor[(y + 1) * lv.W + x]
	if side == Vector2i(-1, 0): return vert[y * (lv.W + 1) + x]
	return vert[y * (lv.W + 1) + x + 1]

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
	if v == null:
		for r: Dictionary in lv.get_meta(&"dressing", []):
			(_busy[int(r.level)] as Array).append(r.aabb)
			if str(r.kind) == "ward_sign":
				(_signs[int(r.level)] as Array).append((r.aabb as AABB).get_center())
		for r: Dictionary in lv.get_meta(&"floor_dressing", []):
			if str(r.kind) == "hole":
				(_busy[int(r.level)] as Array).append(r.aabb)
		return
	for d: Dictionary in AnnexDress.world_boxes(v):
		if str(d.type) == "skirting":
			continue   # what lies at a wall's foot stands off it (_at_foot)
		(_busy[int(d.level)] as Array).append(d.aabb)
	for r: Dictionary in lv.get_meta(&"annex_dr3", []):
		(_busy[int(r.level)] as Array).append(r.aabb)
	for p: Array in v.panel_spots:
		var half := Vector3(0.6, 0.03, 0.3) if p[2] else Vector3(0.3, 0.03, 0.6)
		(_busy[int(p[0])] as Array).append(AABB((p[1] as Vector3) - half, half * 2.0))
	for r: Dictionary in v.records:
		if str(r.type).contains("picture:"):
			var o := (r.xf as Transform3D).origin
			(_busy[1 if o.y > LH else 0] as Array).append(AABB(o - Vector3(0.5, 0.4, 0.5), Vector3(1.0, 0.8, 1.0)))
	for s: Dictionary in v.signs:
		(_signs[int(s.level)] as Array).append(s.pos)

## Whether a thing with this box may be there. `base` its floor's height.
func _free(kind: String, level: int, box: AABB) -> bool:
	var base := level * LH
	var plan := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	if not _floor._clear(level, plan):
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
	for b: AABB in _busy[level]:
		if roomy.intersects(b):
			return false
	return true

static func on_wall(kind: String) -> bool:
	return kind == "plaster_lath" or kind == "paper_sheet"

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
	_models[kind] = out
	return out

## The mesh a thing with its middle at `mid` is put into.
func _patch(kind: String, level: int, mid: Vector3) -> String:
	var what := "aprops"
	if v == null:
		what = "ceiling" if kind in CEILING else "wall"
	return "%d_%d_%d_%s" % [level, floori(mid.x / (S * Level.CHUNK)), floori(mid.z / (S * Level.CHUNK)), what]

## Puts one down: into the mesh of the floor's own that is there. Its UV is its middle on the floor plan, by which the
## shader hides it (keep_clear); in the Clinic its COLOR.a says how grimed it is, under a half to be known by.
func _put(kind: String, level: int, room: int, xf: Transform3D, corr: float) -> void:
	var m := model(kind)
	var box := xf * (m.box as AABB)
	var mid := box.get_center()
	var key := _patch(kind, level, mid)
	if not lv.has_node(NodePath(key)):
		_fresh[key] = true
	if not _extra.has(key):
		_extra[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "u": PackedVector2Array(), "i": PackedInt32Array()}
	var e: Dictionary = _extra[key]
	var pts: PackedVector3Array = e.v
	var ns: PackedVector3Array = e.n
	var cols: PackedColorArray = e.c
	var uvs: PackedVector2Array = e.u
	var ids: PackedInt32Array = e.i
	var from := pts.size()
	var turn := xf.basis.inverse().transposed()
	var uv := Vector2(mid.x, mid.z)
	if v != null:
		uv += Vector2(UV_MARK, UV_MARK)
	var a := 1.0 if v != null else clampf(corr, 0.0, 1.0) * 0.45
	var mv: PackedVector3Array = m.v
	var mn: PackedVector3Array = m.n
	var mc: PackedColorArray = m.c
	for k in mv.size():
		pts.append(xf * mv[k])
		ns.append((turn * mn[k]).normalized())
		cols.append(Color(mc[k].r, mc[k].g, mc[k].b, a))
		uvs.append(uv)
	var mi: PackedInt32Array = m.i
	var flip := xf.basis.determinant() < 0.0
	for k in range(0, mi.size(), 3):
		ids.append(from + mi[k])
		ids.append(from + mi[k + (2 if flip else 1)])
		ids.append(from + mi[k + (1 if flip else 2)])
	e.v = pts
	e.n = ns
	e.c = cols
	e.u = uvs
	e.i = ids
	_tris += mi.size() / 3
	(_busy[level] as Array).append(box)
	records.append({"kind": kind, "level": level, "room": room, "cell": Vector2i(floori(mid.x / S), floori(mid.z / S)), "aabb": box, "xf": xf, "corr": corr, "chunk": key})

func _commit() -> void:
	for key: String in _extra:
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
			var from := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			arrays[Mesh.ARRAY_VERTEX] = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array) + (e.v as PackedVector3Array)
			arrays[Mesh.ARRAY_NORMAL] = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array) + (e.n as PackedVector3Array)
			arrays[Mesh.ARRAY_COLOR] = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray) + (e.c as PackedColorArray)
			arrays[Mesh.ARRAY_TEX_UV] = (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array) + (e.u as PackedVector2Array)
			if arrays[Mesh.ARRAY_TANGENT] != null:
				# No material here has a normal map; the array only has to be as long as the rest.
				var tan: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				for i in (e.v as PackedVector3Array).size():
					tan.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
				arrays[Mesh.ARRAY_TANGENT] = tan
			var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in e.i:
				ids.append(from + i)
			arrays[Mesh.ARRAY_INDEX] = ids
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
	for st: Dictionary in AnnexDress.bare_stretches(v):
		if int(st.cells) >= 4:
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
		var pairs := maxi(1, roundi(n / (3.3 if how == 1 else 3.0)))
		for i in pairs:
			asks.append({"turn": -1, "key": "hall:%d:%d" % [n, i], "hall": halls[n], "n": n})
	for key: String in groups:
		var sh := _shape(groups[key][0])
		var kind := str(groups[key][0].kind)
		if kind == "lobby":
			continue
		var area := sh.cw * sh.ch
		var round_ := (sh.cw + sh.ch) * 2
		for i in clampi(roundi(area * (0.12 if how == 1 else 0.24)), 1, 4 if how == 1 else 7):
			asks.append({"turn": i, "key": "%s:up:%d" % [key, i], "rooms": groups[key], "part": "ceiling"})
		for i in clampi(roundi(round_ * (0.10 if how == 1 else 0.20)), 1, 2 if how == 1 else 4):
			asks.append({"turn": i, "key": "%s:wall:%d" % [key, i], "rooms": groups[key], "part": "wall"})
		for i in clampi(roundi(round_ * (0.05 if how == 1 else 0.10)), 0 if how == 1 else 1, 2):
			asks.append({"turn": i, "key": "%s:foot:%d" % [key, i], "rooms": groups[key], "part": "floor"})
	asks.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		return p.turn < q.turn or (p.turn == q.turn and _h(p.key + ":order") < _h(q.key + ":order")))
	for q in asks:
		if q.has("hall"):
			_hall(q)
		else:
			_room(q)

## Whether all of `spots` ({level, xf}) may be taken by `kind`; and if so takes them. All or none.
func _all_of(kind: String, spots: Array[Dictionary]) -> bool:
	var each := (model(kind).i as PackedInt32Array).size() / 3
	if _tris + each * spots.size() > most(lv.plan):
		return false
	var box: AABB = model(kind).box
	var fresh := _fresh.duplicate()
	for i in spots.size():
		var b := (spots[i].xf as Transform3D) * box
		var patch := _patch(kind, int(spots[i].level), b.get_center())
		if not lv.has_node(NodePath(patch)):
			fresh[patch] = true
		if fresh.size() > MOST_NEW:
			return false
		if not _free(kind, int(spots[i].level), b):
			return false
		for j in i:
			if int(spots[j].level) == int(spots[i].level) and b.intersects((spots[j].xf as Transform3D) * box):
				return false
	for s in spots:
		_put(kind, int(s.level), int(s.get("room", -1)), s.xf, 0.0)
		if int(s.get("room", -1)) >= 0:
			v.records.append({"room": int(s.room), "type": "wear:" + kind, "xf": s.xf})
	return true

## A thing in a hall, and the same again where one is after turning the hall end for end; in every hall of this length.
func _hall(q: Dictionary) -> void:
	var n := int(q.n)
	# A kind for which there is no room in every hall of this length gives way to the next.
	var first := int(_h(q.key + ":kind") * HALL.size())
	for i in 24:
		var kind := HALL[(first + i / 6) % HALL.size()]
		var k := "%s:%d" % [q.key, i]
		# Its cell along the hall, never the first (the signs hang there) nor the middle one, which is its own twin.
		var at := 1 + int(_h(k + ":at") * float(n / 2 - 1))
		var one := _in_hall(kind, k, at)
		var twin := Transform3D(Basis(Vector3.UP, PI), Vector3(n * S, 0, 0)) * one
		var spots: Array[Dictionary] = []
		for st: Dictionary in q.hall:
			var d: Vector2i = st.dir
			var x := Vector3(d.x, 0, d.y)
			var from: Vector2i = st.from
			var o := Vector3((from.x + 0.5) * S, int(st.level) * LH, (from.y + 0.5) * S) - x * (S * 0.5)
			var frame := Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), o)
			for w: Transform3D in [one, twin]:
				spots.append({"level": int(st.level), "xf": frame * w})
		if _all_of(kind, spots):
			return

## The frame of a thing in cell `at` of a hall: x along it from its end, z across from its middle, y up from its floor.
func _in_hall(kind: String, k: String, at: int) -> Transform3D:
	var c := Vector2((at + 0.5) * S, 0.0)
	var side := Vector2i(0, 1 if _h(k + ":side") < 0.5 else -1)
	var m := _h(k + ":m") < 0.5
	match kind:
		"paper_sheet":
			return _walled(0, c, side, 0.25 + 0.5 * floorf(_h(k + ":x") * 4.0) - 1.0, 2.70, Vector3(0.95, 0.95, 1.0), m)
		"fallen_panel":
			return _at_foot(c, side, (_h(k + ":x") - 0.5) * 0.8, m)
		"open_tile", "panel_hang":
			# One of the ceiling's own panels: three to a cell.
			return _hung(0, c + Vector2((floorf(_h(k + ":x") * 3.0) - 1.0) * S / 3.0, side.y * S / 3.0), PI if _h(k + ":yaw") < 0.5 else 0.0, Vector3(4.0 / 3.0, 1.1, 4.0 / 3.0), m)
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
	var pick := _h(q.key + ":kind")
	var kind := "fallen_panel"
	if str(q.part) == "wall":
		kind = "paper_sheet"
	elif str(q.part) == "ceiling":
		kind = "open_tile" if pick < 0.36 else ("panel_hang" if pick < 0.56 else ("cable_loop" if pick < 0.70 else ("light_hang" if pick < 0.88 else "pipe_burst")))
	for i in 10:
		var k := "%s:%d" % [q.key, i]
		var m := _h(k + ":m") < 0.5
		var xf: Transform3D
		if str(q.part) == "ceiling":
			var c := Vector2i(int(_h(k + ":cx") * sh.cw), int(_h(k + ":cz") * sh.ch))
			var at := (Vector2(c) + Vector2(0.5, 0.5)) * S
			var yaw := floorf(_h(k + ":yaw") * 4.0) * PI * 0.5
			if kind == "open_tile" or kind == "panel_hang":
				at += Vector2(floorf(_h(k + ":x") * 3.0) - 1.0, floorf(_h(k + ":z") * 3.0) - 1.0) * S / 3.0
				xf = _hung(0, at, yaw, Vector3(4.0 / 3.0, 1.1, 4.0 / 3.0), m)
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
			if kind == "paper_sheet":
				xf = _walled(0, mid, side, 0.25 + 0.5 * floorf(_h(k + ":x") * 4.0) - 1.0, 2.70, Vector3(0.95, 0.95, 1.0), m)
			else:
				xf = _at_foot(mid, side, (_h(k + ":x") - 0.5) * 0.8, m)
		var spots: Array[Dictionary] = []
		var ok := true
		for r: Dictionary in rooms:
			var level := int(r.level)
			for y in range(int(r.y), int(r.y) + int(r.h)):
				for x in range(int(r.x), int(r.x) + int(r.w)):
					ok = ok and not (str(q.part) == "ceiling" and _open_over(level, x, y))
			spots.append({"level": level, "room": int(r.id), "xf": AV.room_xf(r, _shape(r).sym) * xf})
			if kind == "paper_sheet":
				# Nothing tall before it.
				var b := (spots[-1].xf as Transform3D) * (model(kind).box as AABB)
				for f: Dictionary in _floor._cd._furniture[level]:
					if float(f.top) > 2.1 and (f.rect as Rect2).intersects(Rect2(b.position.x, b.position.z, b.size.x, b.size.z).grow(0.05)):
						ok = false
		if ok and _all_of(kind, spots):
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
