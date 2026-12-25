# WEAR3: the Arboretum on its second visit (floor 12) going, on its third (floor 19) gone to ruin. Looks only: no rule, no
# sound, no light and nothing solid. On a first visit nothing at all is set or drawn.
#
# All from the floor's seed and depth alone, so every screen draws the same:
#  - the painted sky loses its paint, and its ceiling some boards (client/shaders/garden_sky.gdshader). Bare board is as
#    light as the paint was, but for the dark holes, so that whoever stands before it is seen as well as ever.
#  - stretches of hedge are dead: brown, exactly as light as they were green, their leaf cards gone. Some trees too.
#  - ferns lie collapsed and brown. The lift's pavilion has lost bricks. Moss is over the feet of the landmarks, never
#    their upper parts, by which they are known.
#  - the broken things (assets_src/blender/wear_garden): before a hedge, on the ground against one, on a trunk, or
#    hanging from the sky. In a few meshes of their own; a dead hedge's lost cards pay for most of their triangles.
#
#  - the ground, the bark and the greenhouse's panes are worn by their own shaders (garden_ground, garden_bark,
#    garden_glass): the path sunk and mossy, the lawn long, dry and trodden bare, the litter swept off, leaves in drifts.
#    The landmarks lose boards, tiles, bricks and paint (garden_worn).
#
# The ground tells how loud a step will be. So most of a path is still stones, a lawn still green, the litter still leaves;
# round a twig fall the ground is as it was and nothing lies near one; and what does lie on the ground lies hard against a
# hedge, or flat along the outer edge of the path. Nothing by the lift, in or before
# a hide, on something that can be searched, or by a pinecone; nothing on a danger's spot once those are known
# (client/wear_playroom.gd keep_clear). Nothing is upright and as tall as a person: the hedges are where the Groundskeeper stands.
extends RefCounted

const Arboretum = preload("res://sim/arboretum.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const Findables = preload("res://sim/findables.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Noises = preload("res://sim/noise.gd")
const Places = preload("res://sim/places.gd")
const Models = preload("res://client/wear_playroom.gd")
const BROKEN = preload("res://client/shaders/garden_broken.gdshader")
const WORN = preload("res://client/shaders/garden_worn.gdshader")
const SKY = preload("res://client/shaders/garden_sky.gdshader")
const GROUND_SHADER = preload("res://client/shaders/garden_ground.gdshader")
const BARK = preload("res://client/shaders/garden_bark.gdshader")
const GLASS = preload("res://client/shaders/garden_glass.gdshader")
const BARE_HEDGE = preload("res://client/shaders/garden_hedge.gdshader")

## The whole of it, on or off: false gives every floor the look of its first visit.
const ON := true
## For tests and pictures only: a step put in the place of the floor's own (0 none, 1, 2); -1 as the floor says.
static var forced := -1

const S := 2.0
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const SKY_H := 11.985
## Nothing from the sky comes lower: over every tree and the birds (client/arboretum_floor_dress.gd OVERHEAD_MIN).
const OVERHEAD := 10.9
## How near the lift, a hide's prompt or place, a thing to be searched, a pinecone and a twig fall (m).
const LIFT_CLEAR := 5.0
const HIDE_CLEAR := 1.3
const SEARCH_CLEAR := 0.75
const CONE_CLEAR := 0.25
const TWIG_CLEAR := 1.5
## The radius of a trunk the models were made round.
const TRUNK := 0.108
## Within so many metres of a lamp, where what is broken is seen, there is so much more of it.
const LAMP_NEAR := 6.0
const LIT := 1.8
## At most this many triangles of broken things on a floor, by step (0: none), and MOST_FOR more in the
## place of leaves that have dropped.
const MOST: Array[int] = [0, 3400, 4400]
const MOST_FOR: Array[int] = [0, 1500, 5000]
## The hall is cut into this many patches, a mesh each.
const PATCHES := Vector2i(2, 2)
## How the garden's dusk takes the models' daylight paint.
const TINT := Color(0.95, 0.90, 0.82)
## How many in a hundred of a dead tree's leaves have dropped, by step.
const BARE: Array[int] = [0, 25, 65]
## Dead leaves: the share of red, green and blue; how light they are is taken from the green they replace.
const DEAD := Color(0.29, 0.19, 0.095)
## The landmarks that take moss, and how high up it may come (m).
const MOSS := {"statue": 0.55, "fountain": 0.62, "sundial": 0.6, "sheds": 1.3, "bandstand": 0.8, "lodge": 1.5, "aviary": 1.9, "arch": 1.7}

## The landmarks by how they wear (client/shaders/garden_worn.gdshader).
const KINDS := {"statue": 0, "fountain": 0, "sundial": 0, "sheds": 1, "lodge": 2, "aviary": 3, "arch": 4, "bandstand": 5}
## The ground's materials by their part in client/shaders/garden_ground.gdshader.
const GROUNDS := {"gravel": 1, "moss": 2, "litter": 3}

const FOLDER := "wear_garden"
## Flat enough to lie along the edge of the path, where people step over it.
const EDGE: Array[String] = ["edging_out", "sky_bits", "roots"]
const HEDGE: Array[String] = ["twigs_bare", "sky_board", "sprinkler_down", "trellis_broken"]
const GROUND: Array[String] = ["branch_down", "roots", "pot_broken", "can_down", "sky_bits", "edging_out"]
const TREE: Array[String] = ["brackets", "bark_peel", "creeper_dead"]
const ROOF: Array[String] = ["sky_flap", "sky_strips"]

var v: Node3D
var lv: Level
var fp: Floor.FloorPlan
var g: Arboretum.Garden
var how := 0
var records: Array[Dictionary] = []
var _seed := ""
var _tris := 0
var _saved := 0
var _sts := {}
var _busy: Array[Rect2] = []
var _near := {}
var _last := {}
var _dead := {}
var _pieces: Array = []
var _mat: ShaderMaterial

## How ruined a floor is: 0 as it always was, 1 the second time its place comes, 2 the third.
static func step(plan: Dictionary) -> int:
	if not ON or str(plan.get("place", "")) != "arboretum":
		return 0
	if forced >= 0:
		return forced
	return clampi(Places.cycle_of(int(plan.get("depth", 0))) - 1, 0, 2)

## On the dressed garden, before its meshes are made (client/arboretum_view.gd). Nothing on a first visit.
static func dress(view: Node3D) -> void:
	var level: Level = view.get("lv")
	var n := step(level.plan)
	if n == 0:
		return
	var k := new()
	k.v = view
	k.lv = level
	k.fp = view.get("fp")
	k.g = view.get("g")
	k.how = n
	k._seed = "%s:%s:wear" % [str(level.plan.get("seed", "")), str(level.plan.get("depth", 0))]
	k._sky()
	if Pace.due(): await Pace.next()
	await k._leaves()
	if Pace.due(): await Pace.next()
	k._ground()
	if Pace.due(): await Pace.next()
	k._ferns()
	if Pace.due(): await Pace.next()
	k._bricks()
	if Pace.due(): await Pace.next()
	k._moss()
	if Pace.due(): await Pace.next()
	await k._things()
	if Pace.due(): await Pace.next()
	await k._commit()
	level.set_meta(&"wear_garden", k.records)
	level.set_meta(Models.HIDES, k._mat)

## A number in [0, 1) from the floor's seed and `key`, its bits well mixed.
func _h(key: String) -> float:
	var x := hash(_seed + ":" + key) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (x >> 16) ^ x
	return float(x & 0xFFFFFF) / float(0x1000000)

func _at() -> Vector2:
	return Vector2(floorf(_h("at:x") * 60.0), floorf(_h("at:y") * 60.0))

# --- the surfaces ---------------------------------------------------------------------------------------------------

## The view's own sheets keep their materials, and so their part in the lights going out; only the shader is another.
func _sky() -> void:
	for c in v.get_children():
		if not c is MeshInstance3D:
			continue
		var mesh := (c as MeshInstance3D).mesh
		var size := Vector2.ZERO
		if mesh is PlaneMesh and not mesh is QuadMesh:
			size = (mesh as PlaneMesh).size
		elif mesh is QuadMesh:
			size = (mesh as QuadMesh).size
		if size.x < 40.0:
			continue
		var m := (c as MeshInstance3D).material_override as ShaderMaterial
		m.shader = SKY
		m.set_shader_parameter("wear", float(how))
		m.set_shader_parameter("sheet", size)
		m.set_shader_parameter("wall", 1.0 if mesh is QuadMesh else 0.0)
		m.set_shader_parameter("wear_at", _at())

## Whether the hedge or the tree of a cell has died: hedges in stretches, a few cells long.
func dead(x: int, y: int) -> bool:
	var c := Vector2i(x, y)
	if not _dead.has(c):
		var hedge := g.thicket[y * Arboretum.W + x] == 1 or _ring(x, y)
		var stretch := _h("stretch:%d:%d" % [floori((x + 0.5 * (y % 2)) / 3.0), floori(y / 2.0)])
		var one := _h("one:%d:%d" % [x, y])
		_dead[c] = (stretch * 0.75 + one * 0.25 if hedge else one) < ([0.0, 0.32, 0.62][how] if hedge else [0.0, 0.20, 0.55][how])
	return _dead[c]

## The hedge round the garden, inside the hall's wall.
func _ring(x: int, y: int) -> bool:
	return x < Arboretum.X0 or x > Arboretum.X1 or y < Arboretum.Y0 or y > Arboretum.Y1

## The cell a leaf or a face of hedge belongs to: a card on a hedge's face stands a hand before it, over open ground.
func _owner(at: Vector3) -> int:
	var c := Vector2i(floori(at.x / S), floori(at.z / S))
	var p := Vector2(at.x, at.z) - (Vector2(c) + Vector2(0.5, 0.5)) * S
	var side := Vector2i(int(signf(p.x)), 0) if absf(p.x) > absf(p.y) else Vector2i(0, int(signf(p.y)))
	if _hedge(c + side):
		c += side
	return clampi(c.y, 0, Arboretum.H - 1) * Arboretum.W + clampi(c.x, 0, Arboretum.W - 1)

static func browned(c: Color) -> Color:
	var k := c.get_luminance() / DEAD.get_luminance()
	return Color(DEAD.r * k, DEAD.g * k, DEAD.b * k, c.a)

## Dead hedges and trees, in the batches the view has filled: brown where they were green, and no cards of leaf on a hedge.
func _leaves() -> void:
	var tools: Dictionary = v.get("_tools")
	var gone := PackedByteArray()
	var hedge := PackedByteArray()
	for y in Arboretum.H:
		for x in Arboretum.W:
			gone.append(int(dead(x, y)))
			hedge.append(int(_hedge(Vector2i(x, y))))
	var bare: int = BARE[how]
	var mats: Dictionary = v.get("_mats")
	if how == 2 and mats.has("thicket"):
		var m := ShaderMaterial.new()
		m.shader = BARE_HEDGE
		m.set_shader_parameter("tex", (mats["thicket"] as StandardMaterial3D).albedo_texture)
		m.set_shader_parameter("wear_at", _at())
		mats["thicket"] = m
	var last := Color(-1, 0, 0)
	var brown := last
	for key: Array in tools.keys():
		if Pace.due(): await Pace.next()
		var card := str(key[0]) == "leaf"
		if not card and str(key[0]) != "thicket":
			continue
		var a := (tools[key] as SurfaceTool).commit_to_arrays()
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var cs: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var us: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var run := 6 if card else 3
		var keep := PackedInt32Array()
		var other := false
		for i in range(0, vs.size(), run):
			if i % 3000 == 0 and Pace.due(): await Pace.next()
			var mid := (vs[i] + vs[i + 1] + vs[i + 2]) / 3.0 if not card else (vs[i] + vs[i + 2]) * 0.5
			var at := clampi(int(mid.z * 0.5), 0, Arboretum.H - 1) * Arboretum.W + clampi(int(mid.x * 0.5), 0, Arboretum.W - 1)
			if card and mid.y < 2.2 and hedge[at] == 0:
				at = _owner(mid)
			if gone[at] == 1:
				other = true
				# A dead hedge's cards have dropped; a dead tree has lost some of its leaves, or most, and the rest are brown.
				if card and (hedge[at] == 1 or absi(int(mid.x * 97.0) * 31 + int(mid.y * 89.0) * 17 + int(mid.z * 83.0)) % 100 < bare):
					continue
				var c := cs[i]
				if c != last:
					last = c
					brown = browned(c)
				for k in run:
					cs[i + k] = brown
			keep.append(i)
		if not other:
			continue
		var st := SurfaceTool.new()
		_saved += (vs.size() - keep.size() * run) / 3
		if Pace.due(): await Pace.next()
		if keep.size() * run < vs.size():
			var v2 := PackedVector3Array()
			var n2 := PackedVector3Array()
			var c2 := PackedColorArray()
			var u2 := PackedVector2Array()
			for i in keep:
				v2.append_array(vs.slice(i, i + run))
				n2.append_array(ns.slice(i, i + run))
				c2.append_array(cs.slice(i, i + run))
				u2.append_array(us.slice(i, i + run))
			vs = v2
			ns = n2
			cs = c2
			us = u2
		if vs.is_empty():
			tools.erase(key)
			continue
		a[Mesh.ARRAY_VERTEX] = vs
		a[Mesh.ARRAY_NORMAL] = ns
		a[Mesh.ARRAY_COLOR] = cs
		a[Mesh.ARRAY_TEX_UV] = us
		st.create_from_arrays(a)
		tools[key] = st

## The path, the lawn, the litter, the trees' bark and the greenhouse's panes, each under a worn shader with its own picture.
func _ground() -> void:
	var mats: Dictionary = v.get("_mats")
	var img := Image.create(Arboretum.W, Arboretum.H, false, Image.FORMAT_R8)
	for y in Arboretum.H:
		for x in Arboretum.W:
			img.set_pixel(x, y, Color8(int(g.surface(x, y)) * 24, 0, 0))
	var cells := ImageTexture.create_from_image(img)
	for name: String in GROUNDS:
		var old := mats.get(name) as StandardMaterial3D
		if old == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = GROUND_SHADER
		m.set_shader_parameter("part", GROUNDS[name])
		m.set_shader_parameter("soft_tex" if name == "litter" else "tex", old.albedo_texture)
		m.set_shader_parameter("cells", cells)
		_told(m)
		mats[name] = m
	var bark := mats.get("bark") as StandardMaterial3D
	if bark != null:
		var m := ShaderMaterial.new()
		m.shader = BARK
		m.set_shader_parameter("tex", bark.albedo_texture)
		_told(m)
		mats["bark"] = m
	var glass := mats.get("glass") as ShaderMaterial
	if glass != null:
		var m := ShaderMaterial.new()
		m.shader = GLASS
		m.set_shader_parameter("grime_mask", glass.get_shader_parameter("grime_mask"))
		_told(m)
		mats["glass"] = m

func _told(m: ShaderMaterial) -> void:
	m.set_shader_parameter("wear", float(how))
	m.set_shader_parameter("wear_at", _at())

## Ferns that have collapsed: flat, wider and brown. The rest are as they were.
func _ferns() -> void:
	var node := v.get_node_or_null(^"FernClumps") as MultiMeshInstance3D
	if node == null:
		return
	var old := node.multimesh
	var places: Array[Transform3D] = []
	places.assign(node.get_meta(&"places"))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = old.mesh.duplicate()
	var m := (old.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	mm.mesh.surface_set_material(0, m)
	mm.instance_count = places.size()
	for i in places.size():
		var down: bool = _h("fern:%d" % i) < float([0.0, 0.5, 0.85][how])
		if down:
			var s := 0.30 + 0.25 * _h("fern:%d:flat" % i)
			places[i] = Transform3D(Basis.from_scale(Vector3(1.12, s, 1.12)) * places[i].basis, places[i].origin)
		mm.set_instance_transform(i, places[i])
		mm.set_instance_color(i, Color(1.25, 0.62, 0.42) if down else Color.WHITE)
	node.multimesh = mm
	node.set_meta(&"places", places)

static var _brick := {}

## The pavilion's brick, four of the old picture's tiles each way: faces off, bricks out, damp and moss in the joints.
static func brick_tex(n_step: int) -> Texture2D:
	if _brick.has(n_step):
		return _brick[n_step]
	var n := 192
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var state := PackedFloat32Array()
	for i in 64:
		state.append(rng.randf())
	var fine := PackedFloat32Array()
	for i in 4096:
		fine.append(rng.randf())
	for y in n:
		var row := y / 24
		for x in n:
			var u := (x + (row % 2) * 12) % n
			var mx := u % 24
			var my := y % 24
			var grit := fine[(y / 2 % 64) * 64 + x / 2 % 64]
			var s := state[row * 8 + u / 24]
			var col := Color(0.48, 0.29, 0.22) * (0.78 + 0.28 * grit + 0.20 * state[(row * 8 + u / 24 + 29) % 64])
			if mx < 1 or my < 2:
				col = Color(0.28, 0.25, 0.20) * (0.80 + 0.28 * grit)
				if state[(row * 5 + u / 48) % 64] < 0.22 * n_step:
					col = Color(0.24, 0.29, 0.13) * (0.8 + 0.4 * grit)
			elif s < 0.035 * n_step:
				# Out: a dark hole with the bed of old mortar at its foot.
				col = Color(0.07, 0.055, 0.045) if my < 19 else Color(0.36, 0.33, 0.27) * (0.7 + 0.4 * grit)
			elif s < 0.13 * n_step:
				# Its face has come off: paler, rough, a ragged rim of the old face left.
				var rim := mini(mini(mx, 24 - mx), mini(my - 1, 24 - my))
				if rim > 2 + int(grit * 3.0):
					col = Color(0.60, 0.38, 0.27) * (0.72 + 0.42 * grit)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_brick[n_step] = tex
	return tex

func _bricks() -> void:
	var m := (v.get("_mats") as Dictionary).get("pavilion") as StandardMaterial3D
	if m != null:
		m.albedo_texture = brick_tex(how)
		m.uv1_scale = Vector3.ONE * 0.25

## Moss over the feet of the landmarks: each model's own picture under a worn shader, on this floor's copies only.
func _moss() -> void:
	for c in v.get_children():
		if not c is MeshInstance3D or not String(c.name).begins_with("Model_"):
			continue
		var kind := String(c.name).substr(6).split("_")[0]
		if not MOSS.has(kind):
			continue
		var old := (c as MeshInstance3D).material_override as ShaderMaterial
		var m := ShaderMaterial.new()
		m.shader = WORN
		m.set_shader_parameter("albedo", old.get_shader_parameter("albedo"))
		m.set_shader_parameter("tex", old.get_shader_parameter("tex"))
		m.set_shader_parameter("wear", float(how))
		m.set_shader_parameter("moss_top", MOSS[kind])
		m.set_shader_parameter("wear_at", _at())
		m.set_shader_parameter("kind", KINDS[kind])
		var stands := (c as MeshInstance3D).transform
		m.set_shader_parameter("origin", stands.origin)
		m.set_shader_parameter("turn", Vector2(stands.basis.x.x, stands.basis.z.x))
		(c as MeshInstance3D).material_override = m

# --- where nothing may go -------------------------------------------------------------------------------------------

func _index() -> void:
	_pieces = Furniture.pieces_for(fp)
	for h in Arboretum.hides(fp):
		for p: Vector2i in [h.inside, h.front]:
			_take(_round(p, HIDE_CLEAR))
	# (Where things to search would stand if the host has them on: a screen need not know whether it has.)
	for pc in Findables.spots_for(fp, fp.seed, fp.depth, true):
		_take(Rect2(pc.foot.position.x / 100.0, pc.foot.position.y / 100.0, pc.foot.size.x / 100.0, pc.foot.size.y / 100.0).grow(SEARCH_CLEAR))
	for p: Variant in _pieces:
		if p.kind != &"trunk":
			_take(_round(Vector2i(p.x, p.y), 0.8))
		elif Arboretum.is_conifer(p.x, p.y):
			# A pinecone lies in the middle of a conifer's cell, if anywhere (sim/garden_cones.gd).
			_take(Rect2((floorf(p.x / 200.0) + 0.5) * S, (floorf(p.y / 200.0) + 0.5) * S, 0, 0).grow(CONE_CLEAR))
	for l in g.landmarks:
		if l.building >= 0:
			_take(Rect2(l.building % Arboretum.W * S, l.building / Arboretum.W * S, S, S).grow(0.2))
	for i in g.cells.size():
		if g.cells[i] == Noises.TWIG:
			_take(Rect2(i % Arboretum.W * S, i / Arboretum.W * S, S, S).grow(TWIG_CLEAR))
	var land := Vector2(fp.landing.x + 0.5, Arboretum.Y0 + 1.0) * S
	_take(Rect2(land, Vector2.ZERO).grow(LIFT_CLEAR))

static func _round(p: Vector2i, r: float) -> Rect2:
	return Rect2(p.x / 100.0, p.y / 100.0, 0, 0).grow(r)

func _take(r: Rect2) -> void:
	var i := _busy.size()
	_busy.append(r)
	for y in range(floori(r.position.y / S), floori(r.end.y / S) + 1):
		for x in range(floori(r.position.x / S), floori(r.end.x / S) + 1):
			var c := Vector2i(x, y)
			if not _near.has(c):
				_near[c] = []
			(_near[c] as Array).append(i)

func _taken(r: Rect2) -> bool:
	for y in range(floori(r.position.y / S), floori(r.end.y / S) + 1):
		for x in range(floori(r.position.x / S), floori(r.end.x / S) + 1):
			for i: int in _near.get(Vector2i(x, y), []):
				if _busy[i].intersects(r):
					return true
	return false

## Ground somebody can stand on, and a hedge.
func _open(c: Vector2i) -> bool:
	return Floor.cell_at(fp, 0, c.x, c.y) == Floor.CORRIDOR

func _hedge(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= Arboretum.W or c.y >= Arboretum.H:
		return false
	return Floor.cell_at(fp, 0, c.x, c.y) == Floor.VOID and (g.thicket[c.y * Arboretum.W + c.x] == 1 or _ring(c.x, c.y))

# --- the things -----------------------------------------------------------------------------------------------------

static func triangles(kind: String) -> int:
	return (Models.model(kind, FOLDER).which as PackedInt32Array).size() / 3

func _things() -> void:
	_index()
	if Pace.due(): await Pace.next()
	_saved = mini(_saved, MOST_FOR[how])
	_mat = ShaderMaterial.new()
	_mat.shader = BROKEN
	var third := how == 2
	var walked := {}
	for i in g.walk:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				walked[Vector2i(i % Arboretum.W + dx, i / Arboretum.W + dy)] = true
	var lit := {}
	for l in lv.main_lights:
		if l is OmniLight3D:
			for y in Arboretum.H:
				for x in Arboretum.W:
					if Vector2(l.position.x, l.position.z).distance_to((Vector2(x, y) + Vector2(0.5, 0.5)) * S) < LAMP_NEAR:
						lit[Vector2i(x, y)] = true
	var asks: Array[Dictionary] = []
	for y in Arboretum.H:
		if Pace.due(): await Pace.next()
		for x in Arboretum.W:
			var c := Vector2i(x, y)
			if not _open(c):
				continue
			var often := (1.6 if walked.has(c) else 0.8) * (LIT if lit.has(c) else 1.0)
			for side in 4:
				if g.surface(x, y) != Noises.GRAVEL and g.surface(x + DIRS[side].x, y + DIRS[side].y) == Noises.GRAVEL \
						and _h("%d:%d:%d:edge" % [x, y, side]) < often * (0.05 if not third else 0.11):
					asks.append({"part": "edge", "key": "%d:%d:%d:edge" % [x, y, side], "c": c, "side": side, "often": often * 1.5})
				if not _hedge(c + DIRS[side]):
					continue
				var key := "%d:%d:%d" % [x, y, side]
				if _h(key + ":hedge") < often * (0.10 if not third else 0.21):
					asks.append({"part": "hedge", "key": key + ":hedge", "c": c, "side": side, "often": often})
				elif _h(key + ":ground") < often * (0.13 if not third else 0.26):
					asks.append({"part": "ground", "key": key + ":ground", "c": c, "side": side, "often": often})
	for p: Variant in _pieces:
		if p.kind != &"trunk":
			continue
		var c := Vector2i(floori(p.x / 200.0), floori(p.y / 200.0))
		var often := (1.6 if walked.has(c) else 0.7) * (LIT if lit.has(c) else 1.0)
		var key := "%d:%d" % [p.x, p.y]
		if _h(key + ":tree") < often * (0.09 if not third else 0.18):
			asks.append({"part": "tree", "key": key + ":tree", "p": Vector2i(p.x, p.y), "often": often})
	for i in (12 if not third else 26):
		asks.append({"part": "roof", "key": "roof:%d" % i, "often": 1.6})
	# Those near the walk mostly first, so that when there is no more to be had it is the far corners that go without.
	for q in asks:
		q["turn"] = _h(q.key + ":order") / float(q.often)
	asks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.turn < b.turn or (a.turn == b.turn and str(a.key) < str(b.key)))
	for q in asks:
		if _tris >= MOST[how] + _saved - 230:
			break
		if Pace.due(): await Pace.next()
		match str(q.part):
			"hedge":
				_before(q, HEDGE)
			"ground":
				_before(q, GROUND)
			"edge":
				_before(q, EDGE)
			"tree":
				_on_tree(q)
			_:
				_from_sky(q)

func _pick(q: Dictionary, kinds: Array[String]) -> Array[String]:
	var from := int(_h(q.key + ":kind") * kinds.size())
	if kinds.size() > 1 and kinds[from] == str(_last.get(q.part, "")):
		from = (from + 1) % kinds.size()
	var out: Array[String] = []
	for i in kinds.size():
		out.append(kinds[(from + i) % kinds.size()])
	return out

func _set_down(q: Dictionary, kind: String, xf: Transform3D, cell: Vector2i) -> bool:
	var box := xf * (Models.model(kind, FOLDER).box as AABB)
	var foot := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	if _tris + triangles(kind) > MOST[how] + _saved or _taken(foot):
		return false
	_put(kind, xf, cell)
	_take(foot.grow(0.15))
	_last[q.part] = kind
	return true

## Before a hedge or at its foot: its back to the hedge's line, no further along than that hedge goes on.
func _before(q: Dictionary, among: Array[String]) -> void:
	var c: Vector2i = q.c
	var d := DIRS[int(q.side)]
	var along := Vector2i(-d.y, d.x)
	var lo := 0.03
	var hi := S - 0.03
	if str(q.part) != "edge":
		if _open(c - along) and _hedge(c - along + d):
			lo -= 0.6
		if _open(c + along) and _hedge(c + along + d):
			hi += 0.6
	var kinds := among
	if among == HEDGE:
		# Bare wood where the hedge has died, the rest where it may be either.
		kinds = HEDGE.slice(1)
		if dead(c.x + d.x, c.y + d.y):
			kinds = ["twigs_bare", HEDGE[1 + int(_h(q.key + ":other") * 3.0)]]
	var a := Vector2(c) * S + Vector2.ONE * (S * 0.5) + Vector2(d) * (S * 0.5) - Vector2(along) * (S * 0.5)
	for kind in _pick(q, kinds):
		var box: AABB = Models.model(kind, FOLDER).box
		for i in 2:
			var k := "%s:%s:%d" % [q.key, kind, i]
			var m := -1.0 if _h(k + ":m") < 0.5 else 1.0
			# The model's front looks away from the hedge; its x runs along or against `along`.
			var basis := Basis(Vector3.UP, atan2(-d.x, -d.y)) * Basis.from_scale(Vector3(m, 1, 1))
			var way := signf(basis.x.dot(Vector3(along.x, 0, along.y)))
			var from := lo - minf(box.position.x * way, box.end.x * way)
			var to := hi - maxf(box.position.x * way, box.end.x * way)
			if to < from:
				break
			var at := a + Vector2(along) * lerpf(from, to, _h(k + ":at"))
			if _set_down(q, kind, Transform3D(basis, Vector3(at.x, 0.004, at.y)), c):
				return

## Round a trunk, its front to the walk's side when the walk is near.
func _on_tree(q: Dictionary) -> void:
	var p: Vector2i = q.p
	var at := Vector2(p.x, p.y) / 100.0
	var c := Vector2i(floori(at.x / S), floori(at.y / S))
	var way := _h(q.key + ":way") * TAU
	var best := 5.0
	for i in g.walk:
		var w := Vector2(i % Arboretum.W + 0.5, i / Arboretum.W + 0.5) * S
		if w.distance_to(at) < best:
			best = w.distance_to(at)
			way = atan2(w.x - at.x, w.y - at.y) + (_h(q.key + ":skew") - 0.5) * 1.2
	var thick := 0.15 * (0.70 + 0.16 * float(v.call("_hash01", p.x, p.y, 6)))
	var s := thick / TRUNK
	for kind in _pick(q, TREE):
		var m := -1.0 if _h(q.key + kind + ":m") < 0.5 else 1.0
		var xf := Transform3D(Basis(Vector3.UP, way) * Basis.from_scale(Vector3(s * m, 1, s)), Vector3(at.x, 0, at.y))
		if _set_down(q, kind, xf, c):
			return

## Under the ceiling, clear of its beams and of the pipe along the middle of each row (client/arboretum_floor_dress.gd).
func _from_sky(q: Dictionary) -> void:
	var wide := Vector2(Arboretum.W, Arboretum.H) * S
	var panel := wide / 8.0
	for kind in _pick(q, ROOF):
		for i in 3:
			var k := "%s:%s:%d" % [q.key, kind, i]
			var id := Vector2(1.0 + floorf(_h(k + ":x") * 6.0), 1.0 + floorf(_h(k + ":z") * 6.0))
			var half := -1.0 if _h(k + ":half") < 0.5 else 1.0
			var at := (id + Vector2(0.5, 0.5)) * panel + Vector2((_h(k + ":dx") - 0.5) * 4.5, half * lerpf(1.35, 2.5, _h(k + ":dz")))
			var yaw := floorf(_h(k + ":yaw") * 4.0) * PI * 0.5
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, SKY_H, at.y))
			var box := xf * (Models.model(kind, FOLDER).box as AABB)
			var free := box.position.y >= OVERHEAD
			for r in records:
				free = free and not (bool(r.high) and (r.aabb as AABB).grow(0.4).intersects(box))
			if free and _tris + triangles(kind) <= MOST[how] + _saved:
				_put(kind, xf, Vector2i(floori(at.x / S), floori(at.y / S)))
				_last[q.part] = kind
				return

func _put(kind: String, xf: Transform3D, cell: Vector2i) -> void:
	var m := Models.model(kind, FOLDER)
	var box := xf * (m.box as AABB)
	var mid := box.get_center()
	var patch := Vector2i(clampi(floori(mid.x / (Arboretum.W * S / PATCHES.x)), 0, PATCHES.x - 1), clampi(floori(mid.z / (Arboretum.H * S / PATCHES.y)), 0, PATCHES.y - 1))
	if not _sts.has(patch):
		_sts[patch] = SurfaceTool.new()
		(_sts[patch] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	var st: SurfaceTool = _sts[patch]
	var vs: PackedVector3Array = m.v
	var ns: PackedVector3Array = m.n
	var which: PackedInt32Array = m.which
	var cols := PackedColorArray()
	var tone := lerpf(0.85, 1.12, _h("tone:%d:%d" % [roundi(mid.x * 50.0), roundi(mid.z * 50.0)]))
	for c: Color in m.paints:
		cols.append(Color(c.r * TINT.r * tone, c.g * TINT.g * tone, c.b * TINT.b * tone))
	var uv := Vector2(mid.x + Models.UV_MARK, mid.z + Models.UV_MARK)
	var turn := xf.basis.inverse().transposed()
	var flip := xf.basis.determinant() < 0.0
	for k in which.size():
		var i := k if not flip else k - 2 * (k % 3) + 2
		st.set_uv(uv)
		st.set_normal((turn * ns[i]).normalized())
		st.set_color(cols[which[i]])
		st.add_vertex(xf * vs[i])
	_tris += which.size() / 3
	records.append({"kind": kind, "level": 0, "cell": cell, "aabb": box, "xf": xf, "high": kind in ROOF,
		"n": Vector3.ZERO if kind in ROOF or kind in TREE else xf.basis.z.normalized()})

func _commit() -> void:
	for patch: Vector2i in _sts:
		if Pace.due(): await Pace.next()
		var mi := MeshInstance3D.new()
		mi.name = "Wear_%d_%d" % [patch.x, patch.y]
		mi.mesh = (_sts[patch] as SurfaceTool).commit()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.add_child(mi)
