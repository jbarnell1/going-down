# WEAR3: the Playroom on its second visit (floor 11) worn, on its third (floor 18) wrecked. Looks only: no rule, no
# sound, no light and nothing solid. On a first visit nothing at all is set or drawn.
#
# Two parts, both from the floor's seed and depth alone, so every screen draws the same:
#  - the surfaces: the floor's own materials are told how worn they are (`wear` in playroom_shade.gdshader): paint off the
#    walls and murals, ripped pads and mats with the foam showing, worn planks, stained and missing ceiling tiles, holes
#    in the nets, scratched and cracked slides.
#  - the broken things (assets_src/blender/wear_playroom), put into the furniture's own meshes, so they cost no draw.
#
# Where a broken thing may be: under a ceiling (its lowest point HANG_LOW over the floor, over everyone's head), on a
# plain wall (no further out than the wall dressing's own rule of sight allows there), or on the floor hard against a wall
# (under FLOOR_HIGH high, inside the strip a body cannot stand in). Never by the lift, on a stair, in a doorway, over or
# before a hide, across a light, a star, a sign or a mural. When the floor's dangers are known (keep_clear), what is on a
# danger's spot is not drawn.
extends RefCounted

const Places = preload("res://sim/places.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const Dress = preload("res://client/playroom_dress.gd")
const FloorDress = preload("res://client/playroom_floor_dress.gd")
const Findables = preload("res://sim/findables.gd")
const Floor = preload("res://sim/floor.gd")

## The whole of it, on or off: false gives every floor the look of its first visit.
const ON := true
## For tests and pictures only: a step put in the place of the floor's own (0 none, 1, 2); -1 as the floor says.
static var forced := -1

const S := 2.0
const LH := 3.2
const FACE := 0.07
const TILE := 0.6
const HANG_LOW := 2.65
const FLOOR_HIGH := 0.15
const FLOOR_OUT := 0.22
## How far a thing on a wall stands off its face at the most.
const WALL_OUT := 0.146
## How much further from the end of a wall a thing on it keeps than flat dressing of its depth would: somebody in a gap may
## look along the wall from a step inside it.
const GRAZE := 1.75
const LIFT_CLEAR := 2
## No opening between the storeys this near a hanging thing on the lower one (cells), unless its room is closed.
const HOLE_CLEAR := 8
## No thing this near the front of a zone's or an EXIT sign (m).
const SIGN_CLEAR := 1.2
## At most this many triangles of broken things on a floor, by step (0: none), and meshes that were not there before.
const MOST: Array[int] = [0, 15000, 24000]
const MOST_NEW := 5
## How much oftener than in a room something is broken in a walkway, where people are.
const HALL := 2.0
## And beside the way from the lift to the farthest room, which every crew walks some of.
const WAY := 1.8
## The boxes the shader holds, how far round a danger's middle one reaches, and the mark on a broken thing's UV.
const ZONES := 24
const ZONE_HALF := 1.5
const UV_MARK := 1000.0
## The level's meta with the material that can leave broken things undrawn (this one's, or client/wear_garden.gd's).
const HIDES := &"wear_hides"
## The shader's `wear_part` of each material of the view.
const PARTS := {"mat_wall": 1, "mat_mat": 2, "mat_walk": 3, "mat_props": 4, "mat_ceil": 5, "mat_mural": 6, "mat_net": 7, "mat_dress": 8}
const PART_SLIDE := 9
## North, east, south, west.
const SIDES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

const CEILING: Array[String] = ["tile_swing", "wool_sag", "streamer", "balloons", "speaker_hang"]
const WALL: Array[String] = ["pad_torn", "pad_bare", "pad_low", "flags_down", "board_hole", "star_loose"]
const FLOOR: Array[String] = ["balls", "foam_heap", "mat_curl", "slide_shard", "party_litter"]

var v: Node3D
var lv: Level
var d: RefCounted
var how := 0
var records: Array[Dictionary] = []
var _seed := ""
var _seed_n := 0
## The slides: {level, cell}.
var _slides: Array[Dictionary] = []
var _tris := 0
var _fresh := {}
var _over: RefCounted
## What is already there, per storey and cell: AABBs.
var _busy := {}
var _open_sum := PackedInt32Array()
var _last := {}

## How ruined a floor is: 0 as it always was, 1 the second time its place comes, 2 the third.
static func step(plan: Dictionary) -> int:
	if not ON or str(plan.get("place", "")) != "playroom":
		return 0
	if forced >= 0:
		return forced
	return clampi(Places.cycle_of(int(plan.get("depth", 0))) - 1, 0, 2)

## On the dressed floor, before its meshes are made (client/playroom_view.gd). Nothing on a first visit.
static func dress(view: Node3D) -> void:
	var level: Level = view.get("lv")
	var n := step(level.plan)
	if n == 0:
		return
	var k := new()
	k.v = view
	k.lv = level
	k.how = n
	k._seed = "%s:%s:wear" % [str(level.plan.get("seed", "")), str(level.plan.get("depth", 0))]
	k._seed_n = hash(k._seed) & 0xFFFFFFFF
	k._surfaces()
	if Pace.due(): await Pace.next()
	k.d = view.get("dressing")
	if k.d != null:
		k._index()
		if Pace.due(): await Pace.next()
		await k._things()
	level.set_meta(&"wear_playroom", k.records)
	level.set_meta(HIDES, view.get("mat_props"))

## A number in [0, 1) from the floor's seed and `key`, its bits well mixed.
func _h(key: String) -> float:
	var x := hash(_seed + ":" + key) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (x >> 16) ^ x
	return float(x & 0xFFFFFF) / float(0x1000000)

## The same for a place on the floor and what can be broken there (0 to 4): asked thousands of times a floor, so
## without a text for each.
func _at(level: int, x: int, y: int, side: int, part: int) -> float:
	var n := (((level * 512 + x) * 512 + y) * 8 + side) * 8 + part
	n = ((n * 0x9E3779B1) ^ _seed_n) & 0xFFFFFFFF
	n = (((n >> 16) ^ n) * 0x45d9f3b) & 0xFFFFFFFF
	n = (((n >> 16) ^ n) * 0x45d9f3b) & 0xFFFFFFFF
	n = (n >> 16) ^ n
	return float(n & 0xFFFFFF) / float(0x1000000)

# --- the surfaces ---------------------------------------------------------------------------------------------------

func _surfaces() -> void:
	var at := Vector2(floorf(_h("at:x") * 60.0), floorf(_h("at:y") * 60.0))
	for name: String in PARTS:
		_worn(v.get(name) as ShaderMaterial, int(PARTS[name]), at)
	for c in lv.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("Piece_slide"):
			_worn((c as MeshInstance3D).material_override as ShaderMaterial, PART_SLIDE, at)

	(v.get("mat_walk") as ShaderMaterial).set_shader_parameter("wear_walls", ImageTexture.create_from_image(walls(v)))
	(v.get("mat_walk") as ShaderMaterial).set_shader_parameter("wear_deep", lv.H)

## On which sides of a walkway's cell there is a wall, for the shader: north 1, east 2, south 4, west 8, times sixteen;
## one storey under the other.
static func walls(view: Node3D) -> Image:
	var level: Level = view.get("lv")
	var storeys: int = (level.plan.cells as Array).size()
	var img := Image.create(level.W, level.H * storeys, false, Image.FORMAT_R8)
	for l in storeys:
		for y in level.H:
			for x in level.W:
				if level.kind(l, x, y) != "corridor":
					continue
				var bits := 0
				for k in SIDES.size():
					if str(view.call("_edge_kind", l, x, y, SIDES[k])) == "wall":
						bits |= 1 << k
				img.set_pixel(x, y + l * level.H, Color8(bits * 16, 0, 0))
	return img

func _worn(m: ShaderMaterial, part: int, at: Vector2) -> void:
	if m == null:
		return
	m.set_shader_parameter("wear", float(how))
	m.set_shader_parameter("wear_part", part)
	m.set_shader_parameter("wear_at", at)

# --- where nothing may go -------------------------------------------------------------------------------------------

func _index() -> void:
	_over = FloorDress.new()
	_over.v = v
	_over.lv = lv
	_over._index()
	for r: Dictionary in lv.get_meta(&"playroom_dr4", []):
		var b: AABB = r.aabb
		_over._block(int(r.level), Rect2(b.position.x, b.position.z, b.size.x, b.size.z).grow(0.06))
	for r: Dictionary in d.records:
		if not str(r.kind) in ["band", "flatband", "ghost"]:
			_take(int(r.level), r.aabb)
	for s: Dictionary in v.get("signs"):
		_take(int(s.level), AABB(s.pos, Vector3.ZERO).grow(0.6))
	for idx: int in v.get("squeak"):
		var c: Vector3i = v.call("_cell_of", idx)
		_take(c.x, AABB(Vector3(c.y * S, c.x * LH, c.z * S), Vector3(S, 0.2, S)))
	var fp: RefCounted = v.get("fp")
	for pc in Findables.spots_for(fp, fp.seed, fp.depth):
		var foot := Rect2(pc.foot.position.x / 100.0, pc.foot.position.y / 100.0, pc.foot.size.x / 100.0, pc.foot.size.y / 100.0).grow(0.75)
		_take(pc.level, AABB(Vector3(foot.position.x, pc.level * LH, foot.position.y), Vector3(foot.size.x, 2.3, foot.size.y)))

func _take(level: int, box: AABB) -> void:
	for gz in range(floori(box.position.z / S), floori(box.end.z / S) + 1):
		for gx in range(floori(box.position.x / S), floori(box.end.x / S) + 1):
			var g := Vector3i(level, gx, gz)
			if not _busy.has(g):
				_busy[g] = []
			(_busy[g] as Array).append(box)

func _taken(level: int, box: AABB) -> bool:
	for gz in range(floori(box.position.z / S), floori(box.end.z / S) + 1):
		for gx in range(floori(box.position.x / S), floori(box.end.x / S) + 1):
			for b: AABB in _busy.get(Vector3i(level, gx, gz), []):
				if b.intersects(box):
					return true
	return false

## Before a sign or a mural: what hangs from the ceiling must not stand between it and somebody who reads it.
func _before_sign(level: int, at: Vector3) -> bool:
	for s: Dictionary in v.get("signs"):
		var p: Vector3 = s.pos
		if int(s.level) == level and Vector2(p.x - at.x, p.z - at.z).length() < SIGN_CLEAR:
			return true
	return false

## Whether the storey above is open within HOLE_CLEAR of a cell. Counted once for the whole floor: `_open_sum` holds how
## many open cells lie before a corner of the grid.
func _open_near(c: Vector2i) -> bool:
	var w := lv.W + 1
	if _open_sum.is_empty():
		_open_sum.resize(w * (lv.H + 1))
		for y in lv.H:
			var row := 0
			for x in lv.W:
				row += int(d._hole(x, y))
				_open_sum[(y + 1) * w + x + 1] = _open_sum[y * w + x + 1] + row
	var x0 := maxi(c.x - HOLE_CLEAR, 0)
	var y0 := maxi(c.y - HOLE_CLEAR, 0)
	var x1 := mini(c.x + HOLE_CLEAR + 1, lv.W)
	var y1 := mini(c.y + HOLE_CLEAR + 1, lv.H)
	return _open_sum[y1 * w + x1] - _open_sum[y0 * w + x1] - _open_sum[y1 * w + x0] + _open_sum[y0 * w + x0] > 0

# --- the models -----------------------------------------------------------------------------------------------------

static var _models := {}

## A model, once: {v, n (three a triangle), shade (each corner's paint), paints (each paint once), box}. A paint's alpha
## tells a place for a colour (0: the first, 0.5: the second) from a colour of its own (1).
static func model(kind: String, folder := "wear_playroom") -> Dictionary:
	if _models.has(kind):
		return _models[kind]
	var root := (load("res://assets/props/%s/%s.glb" % [folder, kind]) as PackedScene).instantiate()
	var out := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var a := mi.mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var which := PackedInt32Array()
		var paints := PackedColorArray()
		var seen := {}
		for t in range(0, ids.size(), 3):
			var n := (pts[ids[t + 2]] - pts[ids[t]]).cross(pts[ids[t + 1]] - pts[ids[t]]).normalized()
			for k in 3:
				vs.append(pts[ids[t + k]])
				ns.append(n)
				var c := cols[ids[t + k]]
				if c.r > 0.002 and c.g < 0.002 and c.b < 0.002:
					c = Color(c.r, c.r, c.r, 0.0)
				elif c.g > 0.002 and c.r < 0.002 and c.b < 0.002:
					c = Color(c.g, c.g, c.g, 0.5)
				else:
					c.a = 1.0
				var key := c.to_rgba64()
				if not seen.has(key):
					seen[key] = paints.size()
					paints.append(c)
				which.append(seen[key])
		out = {"v": vs, "n": ns, "which": which, "paints": paints, "box": mi.mesh.get_aabb()}
	root.free()
	_models[kind] = out
	return out

static func triangles(kind: String) -> int:
	return (model(kind).which as PackedInt32Array).size() / 3

## Puts one down, into the furniture's mesh of its patch of floor. `a` and `b` go into the model's two places for a colour.
func _put(kind: String, level: int, xf: Transform3D, a: Color, b: Color) -> bool:
	var m := model(kind)
	var box := xf * (m.box as AABB)
	var mid := box.get_center()
	var key := "%d_%d_%d_pprops" % [level, floori(mid.x / (S * Level.CHUNK)), floori(mid.z / (S * Level.CHUNK))]
	if not lv._chunks.has(key):
		if _fresh.size() >= MOST_NEW:
			return false
		_fresh[key] = true
	var vs: PackedVector3Array = m.v
	var ns: PackedVector3Array = m.n
	var which: PackedInt32Array = m.which
	var cols := PackedColorArray()
	for c: Color in m.paints:
		if c.a < 1.0:
			var p := a if c.a < 0.25 else b
			var t: Color = v.call("_tone", p, mid)
			cols.append(Color(t.r * c.r, t.g * c.r, t.b * c.r))
		else:
			# Half as bleached as what is whole: what is broken open has not been in the light so long.
			var s := c.linear_to_srgb()
			var t: Color = v.call("_tone", s, mid)
			cols.append(c.lerp(t, 0.5))
	var uv := Vector2(mid.x + UV_MARK, mid.z + UV_MARK)
	var turn := xf.basis.inverse().transposed()
	var flip := xf.basis.determinant() < 0.0
	var st: SurfaceTool = lv._st(level, mid.x, mid.z, "pprops")
	st.set_uv(uv)
	for t in range(0, which.size(), 3):
		st.set_normal((turn * ns[t]).normalized())
		for k in 3:
			var i := t + (k if not flip else 2 - k)
			st.set_color(cols[which[i]])
			st.add_vertex(xf * vs[i])
	_tris += which.size() / 3
	_take(level, box)
	records.append({"kind": kind, "level": level, "cell": Vector2i(floori(mid.x / S), floori(mid.z / S)), "aabb": box, "xf": xf, "high": kind in CEILING, "see": false,
		"n": Vector3.ZERO if kind in CEILING else xf.basis.z.normalized(), "corr": lv.corruption_at(mid), "chunk": key})
	return true

# --- the things -----------------------------------------------------------------------------------------------------

func _things() -> void:
	var faces: Array[Dictionary] = d.drawn_faces
	var bands := {}
	for r: Dictionary in d.records:
		if str(r.kind) == "band":
			var c: Vector2i = r.cell
			var n: Vector3 = r.n
			var key := "%d:%d:%d:%d:%d" % [int(r.level), c.x, c.y, -roundi(n.x), -roundi(n.z)]
			if not bands.has(key):
				bands[key] = []
			(bands[key] as Array).append(r)
	var on_way := _way()
	var asks: Array[Dictionary] = []
	var third := how == 2
	for p: Dictionary in v.get("pieces"):
		if str(p.kind) == "slide":
			_slides.append(p)
	for f in faces:
		if Pace.due(): await Pace.next()
		var c: Vector2i = f.cell
		var level := int(f.level)
		if bool(f.canyon) or lv.dist[lv.pidx(level, c.x, c.y)] <= LIFT_CLEAR:
			continue
		var dice: Array[float] = [_at(level, c.x, c.y, int(f.side), 0), _at(level, c.x, c.y, int(f.side), 1), _at(level, c.x, c.y, int(f.side), 2), _at(level, c.x, c.y, int(f.side), 3)]
		if minf(dice[0], dice[3]) >= HALL * WAY * (0.10 if not third else 0.17) and dice[1] >= HALL * WAY * (0.05 if not third else 0.11) and dice[2] >= HALL * WAY * (0.07 if not third else 0.12):
			continue
		var hall := lv.kind(level, c.x, c.y) == "corridor"
		var key := "%d:%d:%d:%d" % [level, c.x, c.y, int(f.side)]
		var a := lerpf(0.55, 1.0, smoothstep(0.05, 0.8, lv.corruption(level, c.x, c.y))) * (HALL if hall else 1.0) * (WAY if on_way.has(Vector3i(level, c.x, c.y)) else 1.0)
		var got: Array = bands.get("%d:%d:%d:%d:%d" % [level, c.x, c.y, (f.d as Vector2i).x, (f.d as Vector2i).y], [])
		if not got.is_empty() and dice[0] < a * (0.10 if not third else 0.17):
			asks.append({"part": "band", "key": key + ":band", "f": f, "bands": got, "hall": hall, "way": on_way.has(Vector3i(level, c.x, c.y))})
		elif dice[1] < a * (0.05 if not third else 0.11):
			asks.append({"part": "low", "key": key + ":low", "f": f, "hall": hall, "way": on_way.has(Vector3i(level, c.x, c.y))})
		if dice[2] < a * (0.07 if not third else 0.12):
			asks.append({"part": "high", "key": key + ":high", "f": f, "hall": hall, "way": on_way.has(Vector3i(level, c.x, c.y))})
		if dice[3] < a * (0.10 if not third else 0.15):
			asks.append({"part": "foot", "key": key + ":foot", "f": f, "hall": hall, "way": on_way.has(Vector3i(level, c.x, c.y))})
	for level in 2:
		for y in lv.H:
			if Pace.due(): await Pace.next()
			for x in lv.W:
				# (The dice first: most places are out by them, wherever they are.)
				var dice := _at(level, x, y, 0, 4)
				if dice >= HALL * WAY * (0.12 if not third else 0.21):
					continue
				var kind := lv.kind(level, x, y)
				if (kind != "corridor" and kind != "room") or lv.dist[lv.pidx(level, x, y)] <= LIFT_CLEAR:
					continue
				var a := lerpf(0.55, 1.0, smoothstep(0.05, 0.8, lv.corruption(level, x, y))) * (HALL if kind == "corridor" else 1.0) * (WAY if on_way.has(Vector3i(level, x, y)) else 1.0)
				if dice < a * (0.12 if not third else 0.21):
					asks.append({"part": "up", "key": "%d:%d:%d:up" % [level, x, y], "level": level, "c": Vector2i(x, y), "hall": kind == "corridor", "way": on_way.has(Vector3i(level, x, y))})
	# The walkways' mostly first, so that when there is no more to be had it is the rooms that go without.
	var turns: Array = []
	for i in asks.size():
		var q := asks[i]
		turns.append([_h(q.key + ":order") * (0.6 if q.hall else 1.0) * (0.5 if q.way else 1.0), q.key, i])
	turns.sort()
	for one: Array in turns:
		var q := asks[int(one[2])]
		if _tris >= MOST[how] - 500:
			break
		if Pace.due(): await Pace.next()
		match str(q.part):
			"band": _band(q)
			"low": _low(q)
			"high": _high(q)
			"foot": _foot(q)
			_: _up(q)

## The cells within a step of the shortest way from the lift to the farthest room.
func _way() -> Dictionary:
	var fp: Variant = v.get("fp")
	var at: Floor.Pos = null
	var most := -1
	for room: Floor.Room in (fp as Floor.FloorPlan).rooms:
		for y in range(room.y, room.y + room.h):
			for x in range(room.x, room.x + room.w):
				var far: int = lv.dist[lv.pidx(room.level, x, y)]
				if far > most:
					most = far
					at = Floor.Pos.make(room.level, x, y)
	var out := {}
	while at != null:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				out[Vector3i(at.level, at.x + dx, at.y + dy)] = true
		var next: Floor.Pos = null
		for q in Floor.neighbours(fp, at):
			if lv.dist[lv.pidx(q.level, q.x, q.y)] == most - 1:
				next = q
				break
		most -= 1
		at = next
	return out

## Which of `kinds` is asked first here: not the one put down last in the same part of the floor's making.
func _pick(q: Dictionary, kinds: Array[String]) -> Array[String]:
	var from := int(_h(q.key + ":kind") * kinds.size())
	if kinds.size() > 1 and kinds[from] == str(_last.get(q.part, "")):
		from = (from + 1) % kinds.size()
	var out: Array[String] = []
	for i in kinds.size():
		out.append(kinds[(from + i) % kinds.size()])
	return out

func _set_down(q: Dictionary, kind: String, level: int, xf: Transform3D, a: Color, b := Color.WHITE) -> bool:
	if _tris + triangles(kind) > MOST[how]:
		return false
	var box := xf * (model(kind).box as AABB)
	# Off the wall's own skin and off the floor, so that lying against them is not meeting them.
	if _taken(level, box) or (not str(q.part) == "up" and d._kept_out(box)):
		return false
	if not _put(kind, level, xf, a, b):
		return false
	_last[q.part] = kind
	return true

func _pal(key: String) -> Color:
	return Dress.PAL[int(_h(key) * 4.0) % 4]

## In the place of a stitched panel of the band at shoulder height.
func _band(q: Dictionary) -> void:
	var f: Dictionary = q.f
	var r: Dictionary = q.bands[int(_h(q.key + ":which") * (q.bands as Array).size())]
	var box: AABB = r.aabb
	var along: Vector3 = f.along
	var am := (box.get_center() - (f.a as Vector3)).dot(along)
	var wide := box.size.dot(along.abs())
	var sp: Vector2 = d.span_of(f, WALL_OUT * GRAZE)
	if am - wide * 0.5 < sp.x or am + wide * 0.5 > sp.y:
		return
	var kinds: Array[String] = ["pad_torn"]
	if how == 2:
		kinds = ["pad_bare", "pad_torn"]
	var m := -1.0 if _h(q.key + ":m") < 0.5 else 1.0
	var xf: Transform3D = d._frame(f, am, (Dress.BAND_LO + Dress.BAND_HI) * 0.5, Dress.BAND_D + 0.001)
	var kind := _pick(q, kinds)[0]
	# The torn one's flap comes down to where people look along a wall: it hangs flatter than it was made.
	xf.basis = xf.basis * Basis.from_scale(Vector3((wide + 0.012) / 0.978 * m, 1.01, 0.6 if kind == "pad_torn" else 1.0))
	_set_down(q, kind, int(f.level), xf, (r.col as Color) * Color(Dress.PANEL_SHADE, Dress.PANEL_SHADE, Dress.PANEL_SHADE))

## Over a pad of the low band, whose colour the shader gives by the wall's stretch.
func _low(q: Dictionary) -> void:
	var f: Dictionary = q.f
	var am := 0.5 if _h(q.key + ":half") < 0.5 else 1.5
	var sp: Vector2 = d.span_of(f, WALL_OUT * GRAZE)
	if am - 0.5 < sp.x or am + 0.5 > sp.y:
		return
	var mid: Vector3 = (f.a as Vector3) + (f.along as Vector3) * (S * 0.5)
	var col: Color = Dress.PAL[posmod(floori((mid.x + mid.z) * 0.5 + 0.013), 4)]
	var xf: Transform3D = d._frame(f, am, 0.001, 0.0)
	xf.basis = xf.basis * Basis.from_scale(Vector3(-1.0 if _h(q.key + ":m") < 0.5 else 1.0, 1, 1))
	_set_down(q, "pad_low", int(f.level), xf, col * Color(0.9, 0.9, 0.9))

## On the paint over the band.
func _high(q: Dictionary) -> void:
	var f: Dictionary = q.f
	for kind in _pick(q, ["board_hole", "flags_down", "star_loose"] as Array[String]):
		var box: AABB = model(kind).box
		var sp: Vector2 = d.span_of(f, (box.end.z + 0.01) * GRAZE)
		var up: float = {"board_hole": 2.62, "flags_down": 3.10, "star_loose": 2.55}[kind]
		for i in 3:
			var k := "%s:%s:%d" % [q.key, kind, i]
			var m := -1.0 if _h(k + ":m") < 0.5 else 1.0
			# How far it reaches either way along the wall's own line, which a frame's x may run against.
			var xf: Transform3D = d._frame(f, 0.0, up, 0.0)
			var way := m * signf(xf.basis.x.dot(f.along))
			var lo := sp.x - minf(box.position.x * way, box.end.x * way)
			var hi := sp.y - maxf(box.position.x * way, box.end.x * way)
			if hi < lo:
				break
			xf.origin += (f.along as Vector3) * lerpf(lo, hi, _h(k + ":at"))
			xf.basis = xf.basis * Basis.from_scale(Vector3(m, 1, 1))
			if _set_down(q, kind, int(f.level), xf, _pal(k + ":a"), _pal(k + ":b")):
				return

## On the floor, hard against the wall.
func _foot(q: Dictionary) -> void:
	var f: Dictionary = q.f
	var c: Vector2i = f.cell
	var level := int(f.level)
	var kinds: Array[String] = ["balls", "foam_heap", "party_litter"]
	if str(v.call("_floor_what", level, c.x, c.y)) == "pmat":
		kinds.append("mat_curl")
	for p in _slides:
		if int(p.level) == level and ((p.cell as Vector2i) - c).length() < 5.0:
			kinds = ["slide_shard", "balls", "mat_curl"]
	var mid := lv.cell_center(level, c.x, c.y)
	for kind in _pick(q, kinds):
		for i in 2:
			var k := "%s:%s:%d" % [q.key, kind, i]
			var xf: Transform3D = d._frame(f, 1.0 + (_h(k + ":at") - 0.5) * 0.7, 0.001, 0.0)
			xf.basis = xf.basis * Basis.from_scale(Vector3(-1.0 if _h(k + ":m") < 0.5 else 1.0, 1, 1))
			var a := _pal(k + ":a")
			if kind == "mat_curl":
				var g := Vector2(floorf(mid.x + 0.1), floorf(mid.z + 0.1))
				a = Dress.PAL[posmod(int(g.x + 2.0 * g.y + floorf(g.y * 0.5)), 4)]
			if _set_down(q, kind, level, xf, a, _pal(k + ":b")):
				return

func _up(q: Dictionary) -> void:
	var c: Vector2i = q.c
	var level := int(q.level)
	if level == 0 and not d._hang_ok(level, c.x, c.y) and (int(lv.room_at[0][c.y * lv.W + c.x]) >= 0 or _open_near(c)):
		return
	var top: float = _over.ceiling(level, c.x, c.y)
	if top < 0.0:
		return
	var rk := str(v.call("_room_kind", level, c.x, c.y))
	var kinds: Array[String] = ["tile_swing", "wool_sag", "streamer", "balloons", "speaker_hang"]
	if how == 1:
		kinds = ["tile_swing", "streamer", "balloons"]
	if rk == "party" or rk == "lobby":
		kinds = ["streamer", "balloons", "tile_swing"]
	var mid := lv.cell_center(level, c.x, c.y)
	for kind in _pick(q, kinds):
		for i in 4:
			var k := "%s:%s:%d" % [q.key, kind, i]
			var at := Vector2(mid.x + (_h(k + ":x") - 0.5) * 1.5, mid.z + (_h(k + ":z") - 0.5) * 1.5)
			var yaw := floorf(_h(k + ":yaw") * 4.0) * PI * 0.5
			if kind == "tile_swing" or kind == "wool_sag":
				at = Vector2((floorf(at.x / TILE) + 0.5) * TILE, (floorf(at.y / TILE) + 0.5) * TILE)
			elif kind != "streamer":
				yaw += (_h(k + ":skew") - 0.5) * 1.2
			var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(-1.0 if _h(k + ":m") < 0.5 else 1.0, 1, 1)), Vector3(at.x, top - 0.001, at.y))
			var box := xf * (model(kind).box as AABB)
			var foot := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			if not _over.clear(level, foot, top) or _in_wall(level, foot) or _before_sign(level, box.get_center()):
				continue
			if _set_down(q, kind, level, xf, _pal(k + ":a"), _pal(k + ":b")):
				_over._block(level, foot.grow(0.3))
				return

## Whether a footprint reaches into a wall: over a cell's side that has one.
func _in_wall(level: int, foot: Rect2) -> bool:
	for y in range(floori(foot.position.y / S), floori(foot.end.y / S) + 1):
		for x in range(floori(foot.position.x / S), floori(foot.end.x / S) + 1):
			for side: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var o := Vector2(x + 0.5, y + 0.5) * S + Vector2(side) * (S * 0.5)
				var half := Vector2(FACE + 0.02, S * 0.5) if side.x != 0 else Vector2(S * 0.5, FACE + 0.02)
				if foot.intersects(Rect2(o - half, half * 2.0)) and str(d.edge(level, x, y, side)) != "open":
					return true
	return false

# --- the dangers ----------------------------------------------------------------------------------------------------

## The boxes round the floor's dangers in which no broken thing is drawn: {level, rect}.
static func danger_boxes(block: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not block is Dictionary:
		return out
	for r: Variant in (block as Dictionary).get("r", []):
		if r is Dictionary and r.has("x") and r.has("z"):
			var at := Vector2(float(r.x), float(r.z))
			out.append({"level": clampi(int(r.get("level", 0)), 0, 1), "rect": Rect2(at - Vector2.ONE * ZONE_HALF, Vector2.ONE * ZONE_HALF * 2.0)})
	return out

## Called with the "dangers" block whenever a record first shows, on the Playroom and the Arboretum. Nothing on a floor
## that is not worn.
static func keep_clear(level: Variant, block: Variant) -> void:
	if not level is Level or not (level as Level).has_meta(HIDES):
		return
	var boxes := danger_boxes(block)
	if boxes.size() > ZONES:
		push_error("wear: %d danger boxes, the shader holds %d" % [boxes.size(), ZONES])
	var rects := PackedVector4Array()
	var storeys := PackedFloat32Array()
	for i in ZONES:
		var on := i < boxes.size()
		var r: Rect2 = boxes[i].rect if on else Rect2()
		rects.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
		storeys.append(float(boxes[i].level) if on else 0.0)
	var m := (level as Level).get_meta(HIDES) as ShaderMaterial
	m.set_shader_parameter("wear_clear", rects)
	m.set_shader_parameter("wear_storey", storeys)
