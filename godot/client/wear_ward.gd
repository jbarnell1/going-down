# WEAR4: the Hanging Ward's houses when a crew comes back to it (floors 13 and 20): they have hung too long. The first
# time it is as it always was, the second time worn, the third time wrecked. Looks only: no rule, no sound, no light and
# nothing solid. client/wear.gd does the same for other places.
#
# Two parts, both from the floor's seed and depth alone, so every screen draws the same:
#  - the surfaces that are the houses' alone (walls, ceilings, slates, painted boards, chimney pots) are told how worn
#    they are (`wear` in client/ward/ward_house.gdshader and ward_tri.gdshader). On a first visit nothing at all is set.
#  - the broken things (assets_src/blender/wear_ward), in one mesh a house: at most a draw a house.
#
# Never touched: the walkways, ropes, planks, ladders, stairs, rails, winches, decks and every edge one can fall from.
# Their materials are other ones, and nothing is put there. A broken thing is flat against a house's own wall (outside
# inside the rules' box of that house, client/ward_floor_dress.gd house_box), on a roof nobody climbs, under a ceiling
# over everyone's head (HANG_LOW), or hard against the foot of a wall: never in a doorway, a window's hole or a stair,
# before a hide's eyes, on furniture, by a lamp, by the lift, nor by the places the Rigger hangs people or is called from.
# When the floor's dangers are known (keep_clear) whatever is by a danger's things is not drawn, and the walls are whole
# there, so that they are read as on a first visit.
extends RefCounted

const Places = preload("res://sim/places.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const House = preload("res://sim/ward/house.gd")
const Homes = preload("res://sim/ward/homes.gd")
const HomesDress = preload("res://client/ward/homes_dress.gd")
const RoofDress = preload("res://client/ward_floor_dress.gd")
const WardSkin = preload("res://client/ward/skin.gd")
const Counterweight = preload("res://sim/dangers/counterweight.gd")
const WornShader = preload("res://client/ward/ward_worn.gdshader")

## The whole of it, on or off: false gives every Ward the look of its first visit.
const ON := true
## For tests and pictures only: a step put in the place of the floor's own (0 none, 1, 2); -1 as the floor says.
static var forced := -1

## The surfaces told how worn they are, of the view's materials, and which kind each is to ward_tri.gdshader.
const WORN := {"house": 0.0, "slate": 1.0, "plaster": 2.0, "brick": 3.0}
## At most this many triangles of broken things on a floor, by step (0: none).
const MOST: Array[int] = [0, 11000, 17200]
## The spheres the shaders hold.
const ZONES := 8
const GROUP := &"ward_wear"
## A ceiling's underside over its storey's floor (m); the lowest point of a thing under it.
const CEILING := House.HEIGHT - 0.14
const HANG_LOW := 2.35
## How far a broken thing keeps from a lamp, a hanging place, the winch house's station, and the lift's doorway (m).
const LAMP_CLEAR := 0.75
const HANG_CLEAR := 1.1
const STATION_CLEAR := 1.6
const LIFT_CLEAR := 1.5
## A thing on a wall lower than this keeps out of the ways to the doors too (m over the floor).
const HEAD := 1.7
const TRIES := 14
const KINDS: Array[String] = ["gutter_hang", "slate_fall", "roof_hole", "brick_gone", "casement_hang", "shutter_hang", "creeper",
	"plaster_lath", "paper_flap", "board_hang", "curtain_torn", "plaster_heap"]
## The room's own paper (client/ward/ward_house.gdshader), by its variant.
const PAPER := {1: Color(0.56, 0.52, 0.38), 3: Color(0.45, 0.395, 0.37)}

## How worn this depth's Ward is: 0 the first time, 1 the second, 2 from the third on.
static func step(depth: int) -> int:
	if not ON:
		return 0
	return forced if forced >= 0 else clampi(Places.cycle_of(depth) - 1, 0, 2)

## One house's plain walls, and what is in the way of a broken thing.
class Site:
	var id := 0
	var fixture: House
	var root: Node3D
	## Every drawn wall face: {at (corner), along (unit), wide, tall, n, outside, variant, level}.
	var faces: Array[Dictionary] = []
	## The boxes of whatever is drawn on or by the house (local).
	var things: Array[AABB] = []
	var walls: Array[AABB] = []
	var holes: Array[AABB] = []
	var stairs: Array[AABB] = []
	## By storey: doorways' ways, furniture, windows' fronts; and the hides' views.
	var low: Array = []
	var seen: Array = []
	## [middle, how far] (local) nothing may be near of.
	var shy: Array = []
	var slopes: Array[Transform3D] = []
	var slope_size: Array[Vector3] = []
	var tris := 0
	var rooms: Array[Dictionary] = []
	## What plaster fell in which room: by the room's key, the face and the frame.
	var fell := {}
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()

## The one call, when the view has built its houses (client/ward/view.gd _ready). Nothing on a first visit.
static func build(view: Node3D, depth: int) -> void:
	var worn := step(depth)
	if worn == 0:
		return
	var ward: Object = view.get("walk_model")
	var houses: Array = view.get("houses")
	var seed_value := int(view.get("seed_value"))
	if houses.is_empty() or not (houses[0].fixture as House).homes():
		return
	var colors: Dictionary = view.get("colors")
	var at := Vector2(floorf(_h(seed_value, "x") * 200.0), floorf(_h(seed_value, "y") * 200.0))
	for key: String in WORN:
		var m := colors[key] as ShaderMaterial
		m.set_shader_parameter("wear", float(worn))
		m.set_shader_parameter("wear_at", at)
		if key != "house":
			m.set_shader_parameter("wear_kind", WORN[key])
	var made := ShaderMaterial.new()
	made.shader = WornShader
	for pair: Array in [["board_tex", "planks.webp"], ["plaster_tex", "plaster.webp"], ["iron_tex", "iron.webp"]]:
		made.set_shader_parameter(pair[0], WardSkin._texture(pair[1]))
	var records: Array[Dictionary] = []
	for id in houses.size():
		if Pace.due(): await Pace.next()
		var site := _site(id, houses[id], ward, colors)
		var from := records.size()
		# What is met first comes first: a house stops at its share of the triangles.
		if Pace.due(): await Pace.next()
		_outside(site, seed_value, worn, records)
		if Pace.due(): await Pace.next()
		_curtains(site, seed_value, worn, records)
		if Pace.due(): await Pace.next()
		_inside(site, seed_value, worn, records)
		if Pace.due(): await Pace.next()
		_roof(site, seed_value, worn, records)
		if worn == 2:
			_once_more(site, seed_value, worn, records)
		if records.size() > from:
			_commit(site, made)
	view.set_meta(GROUP, {"step": worn, "records": records, "made": made})

static func _h(seed_value: int, key: String) -> float:
	var x := hash("ward_wear:%d:%s" % [seed_value, key])
	x = (x ^ (x >> 15)) * 0x2c1b3c6d & 0xffffffff
	x = (x ^ (x >> 12)) * 0x297a2d39 & 0xffffffff
	return float((x ^ (x >> 15)) & 0xffffff) / float(0x1000000)

# --- what a house is like ---------------------------------------------------------------------------------------------

static func _site(id: int, house: Dictionary, ward: Object, colors: Dictionary) -> Site:
	var s := Site.new()
	s.id = id
	s.fixture = house.fixture
	s.root = house.root
	s.walls = HomesDress._walls(s.fixture)
	for o: Dictionary in s.fixture.openings():
		if (o.hole as AABB).has_volume():
			# And the half metre before it, either side of the wall.
			var hole := (o.hole as AABB).grow(0.06)
			var thin := 0 if hole.size.x < hole.size.z else 2
			hole.position[thin] -= 0.45
			hole.size[thin] += 0.9
			s.holes.append(hole)
	var door := s.fixture.door
	s.holes.append(AABB(Vector3(door.position.x - 0.25, 0.0, -0.6), Vector3(door.size.x + 0.5, 2.75, 1.2)))
	var levels := s.fixture.rooms_by_level.size()
	for level in levels:
		s.low.append(RoofDress._keep_out(s.fixture, level))
		s.seen.append(HomesDress.views(s.fixture, level))
		var base := float(level) * House.HEIGHT
		for st: Dictionary in [(s.fixture.plan.storeys[level] as Dictionary).stair, (s.fixture.plan.storeys[level + 1] as Dictionary).stair if level + 1 < levels else {}]:
			if not st.is_empty():
				var r := Homes.shaft(st).grow(0.1)
				s.stairs.append(AABB(Vector3(r.position.x, base, r.position.y), Vector3(r.size.x, House.HEIGHT, r.size.y)))
	_look(s, s.root, Transform3D.IDENTITY, colors["house"], colors["slate"])
	for piece: Dictionary in s.fixture.furniture:
		s.things.append(piece.box)
	for spot: Dictionary in ward.get("hang_points"):
		if int(spot.house) == id:
			s.shy.append([s.fixture.to_local(spot.at), HANG_CLEAR])
	if int(ward.get("station_house")) == id:
		s.shy.append([s.fixture.to_local(ward.get("station")), STATION_CLEAR])
	if id == 0:
		s.shy.append([Vector3(s.fixture.floor_bounds.position.x, 0.0, s.fixture.floor_bounds.get_center().y), LIFT_CLEAR])
	return s

## Goes through what the view has drawn under the house's root: its plain wall faces, its slopes, and all the rest as
## boxes to keep off.
static func _look(s: Site, node: Node3D, xf: Transform3D, house: Material, slate: Material) -> void:
	for child: Node in node.get_children():
		if not child is Node3D or not (child as Node3D).visible:
			continue
		var at := xf * (child as Node3D).transform
		if child is OmniLight3D:
			s.shy.append([at.origin, LAMP_CLEAR])
		elif child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var mi := child as MeshInstance3D
			if mi.has_meta(&"parts"):
				for part: Array in mi.get_meta(&"parts"):
					var one := at * (part[0] as Transform3D)
					var size := (part[1] as AABB).size
					if mi.material_override == slate and one.basis.y.y < 0.999 and size.x > 1.0:
						s.slopes.append(one)
						s.slope_size.append(size)
					elif mi.material_override != house:
						s.things.append(one * (part[1] as AABB))
			elif mi.material_override == house:
				_faces(s, mi.mesh, at)
			else:
				s.things.append(at * mi.mesh.get_aabb())
		_look(s, child, at, house, slate)

## A wall box's upright faces (client/ward/skin.gd house_box: six corners a face).
static func _faces(s: Site, mesh: Mesh, at: Transform3D) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for k in range(0, v.size(), 6):
		if absf(n[k].y) > 0.5:
			continue
		var box := AABB(v[k], Vector3.ZERO).expand(v[k + 1]).expand(v[k + 2]).expand(v[k + 4]).expand(v[k + 5])
		var along := Vector3(absf(n[k].z), 0.0, absf(n[k].x))
		var wide := box.size.dot(along)
		if wide < 0.5 or box.size.y < 0.3:
			continue
		box = at * box
		s.faces.append({"at": box.position, "along": along, "wide": wide, "tall": box.size.y, "n": n[k], "outside": c[k].r > 0.5,
			"variant": floori(c[k].b * 4.0), "level": maxi(0, floori((box.position.y + 0.02) / House.HEIGHT))})

# --- the models -----------------------------------------------------------------------------------------------------

static var _models := {}

## A model's corners, once: {v, n, c, i (three a triangle), box}.
static func model(kind: String) -> Dictionary:
	if _models.has(kind):
		return _models[kind]
	var root := (load("res://assets/props/wear_ward/%s.glb" % kind) as PackedScene).instantiate()
	var out := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var a := mi.mesh.surface_get_arrays(0)
		out = {"v": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "c": a[Mesh.ARRAY_COLOR], "i": a[Mesh.ARRAY_INDEX], "box": mi.mesh.get_aabb()}
	root.free()
	_models[kind] = out
	return out

## A thing put into its house's mesh. Its UV and UV2 are its middle, by which the shader hides it (keep_clear), and how
## much longer than most it is.
static func _put(s: Site, kind: String, where: String, level: int, xf: Transform3D, worn: int, records: Array[Dictionary], paper := Color.WHITE) -> bool:
	var m := model(kind)
	var ids: PackedInt32Array = m.i
	if s.tris + ids.size() / 3 > MOST[worn] / 8:
		return false
	s.tris += ids.size() / 3
	var box := xf * (m.box as AABB)
	var mid := box.get_center()
	var turn := xf.basis.inverse().transposed()
	# A long thing reaches further than its middle: it goes when a danger is by its end, too.
	var more := maxf(0.0, box.size[box.size.max_axis_index()] * 0.5 - 0.6)
	var mv: PackedVector3Array = m.v
	var mn: PackedVector3Array = m.n
	var mc: PackedColorArray = m.c
	var flip := xf.basis.determinant() < 0.0
	for k in range(0, ids.size(), 3):
		for j: int in [0, 2, 1] if flip else [0, 1, 2]:
			var i := ids[k + j]
			s.v.append(xf * mv[i])
			s.n.append((turn * mn[i]).normalized())
			# Paper is the one paint without a hue or a grain: it takes the room's own.
			var paint := mc[i]
			if kind == "paper_flap" and paint.a < 0.1 and paint.r - paint.b < 0.02:
				paint = Color(paint.r * paper.r, paint.g * paper.g, paint.b * paper.b, paint.a)
			s.c.append(paint)
			s.u.append(Vector2(mid.x, mid.z))
			s.u2.append(Vector2(mid.y, more))
	s.things.append(box)
	records.append({"kind": kind, "house": s.id, "where": where, "level": level, "box": box, "xf": xf})
	return true

static func _commit(s: Site, material: Material) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = s.v
	arrays[Mesh.ARRAY_NORMAL] = s.n
	arrays[Mesh.ARRAY_COLOR] = s.c
	arrays[Mesh.ARRAY_TEX_UV] = s.u
	arrays[Mesh.ARRAY_TEX_UV2] = s.u2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Worn"
	mi.mesh = mesh
	mi.material_override = material
	mi.add_to_group(GROUP)
	s.root.add_child(mi)

# --- where a thing may be -------------------------------------------------------------------------------------------

## The frame on a wall face: out of the wall, `along` metres from the face's first corner, `up` over the house's floor.
static func _on(face: Dictionary, along: float, up: float, mirror := false) -> Transform3D:
	var n: Vector3 = face.n
	var x := Vector3.UP.cross(n) * (-1.0 if mirror else 1.0)
	var at: Vector3 = (face.at as Vector3) + (face.along as Vector3) * along
	return Transform3D(Basis(x, Vector3.UP, n), Vector3(at.x, up, at.z))

## Whether a thing's box is clear of everything: `skip` boxes with their middle in it are let be (a window's own frame).
static func _free(s: Site, box: AABB, level: int, inside: bool, skip := AABB()) -> bool:
	var a := box.grow(0.02)
	for t in s.things:
		if a.intersects(t) and not (skip.has_volume() and skip.has_point(t.get_center())):
			return false
	for h in s.holes:
		if a.intersects(h) and not (skip.has_volume() and skip.has_point(h.get_center())):
			return false
	var lean := box.grow(-0.004)
	for w in s.walls:
		if lean.intersects(w):
			return false
	for q: Array in s.shy:
		var near := (q[0] as Vector3).clamp(box.position, box.end)
		if near.distance_to(q[0]) < float(q[1]):
			return false
	if inside:
		for st in s.stairs:
			if a.intersects(st):
				return false
		var base := float(level) * House.HEIGHT
		if box.position.y < base + HEAD and not skip.has_volume():
			for k: AABB in s.low[level]:
				if a.intersects(k):
					return false
		if HomesDress.in_view(box.grow(0.2), s.seen[level]):
			return false
	return true

## Puts `kind` somewhere on one of the faces, its frame's zero `up` over the storey's floor (its top at a ceiling).
static func _somewhere(s: Site, kind: String, faces: Array[Dictionary], up: Vector2, key: String, seed_value: int, worn: int, records: Array[Dictionary]) -> Dictionary:
	if faces.is_empty():
		return {}
	var shape: AABB = model(kind).box
	for t in TRIES:
		var k := "%d %s %d" % [s.id, key, t]
		var face := faces[mini(int(_h(seed_value, k + "f") * faces.size()), faces.size() - 1)]
		var mirror := _h(seed_value, k + "m") < 0.5
		var half := maxf(-shape.position.x, shape.end.x) + 0.04
		if float(face.wide) < half * 2.0:
			continue
		var level := int(face.level)
		var y := float(level) * House.HEIGHT + lerpf(up.x, up.y, _h(seed_value, k + "u"))
		if y + shape.position.y < float((face.at as Vector3).y) - 0.001 or y + shape.end.y > float((face.at as Vector3).y) + float(face.tall) + 0.03:
			continue
		var xf := _on(face, lerpf(half, float(face.wide) - half, _h(seed_value, k + "a")), y, mirror)
		if not _free(s, xf * shape, level, not face.outside):
			continue
		var paper: Color = PAPER.get(int(face.variant), Color.WHITE)
		if _put(s, kind, "outside" if face.outside else "wall", level, xf, worn, records, paper):
			return {"face": face, "xf": xf}
		return {}
	return {}

# --- the roof and the walls outside -----------------------------------------------------------------------------------

static func _roof(s: Site, seed_value: int, worn: int, records: Array[Dictionary]) -> void:
	for i in s.slopes.size():
		for kind: String in ["roof_hole", "slate_fall"]:
			var key := "%d roof %d %s" % [s.id, i, kind]
			var share := [0.0, 0.3, 0.5][worn] as float if kind == "roof_hole" else [0.0, 0.3, 0.45][worn] as float
			if _h(seed_value, key) > share:
				continue
			var shape: AABB = model(kind).box
			var slope := s.slopes[i]
			var size := s.slope_size[i]
			var run := size.x * 0.5
			var side := size.z * 0.5
			for t in TRIES:
				var k := "%s %d" % [key, t]
				# Down the slope from the ridge: its box of rules narrows there. What slid lies low, by the gutter.
				var lo := -run + 0.45 + shape.end.y
				var hi := run - 0.12 + shape.position.y
				if hi < lo:
					break
				var down := lerpf(lo, hi, 1.0 if kind == "slate_fall" else _h(seed_value, k + "d"))
				var across := lerpf(-side - shape.position.x + 0.2, side - shape.end.x - 0.2, _h(seed_value, k + "a"))
				var b := slope.basis.orthonormalized()
				var xf := Transform3D(Basis((-b.x).cross(b.y), -b.x, b.y), slope * Vector3(down, size.y * 0.5, across))
				var box := xf * shape
				if RoofDress.chimney_box(s.fixture).grow(0.1).intersects(box) or not RoofDress.house_box(s.fixture).encloses(box) or not _free(s, box, 0, false):
					continue
				_put(s, kind, "roof", s.fixture.rooms_by_level.size() - 1, xf, worn, records)
				break

## The outside walls, but the one the lift stands at.
static func _outer(s: Site) -> Array[Dictionary]:
	var faces: Array[Dictionary] = []
	for f in s.faces:
		if f.outside and not (s.id == 0 and (f.n as Vector3).x < -0.5):
			faces.append(f)
	return faces

static func _outside(s: Site, seed_value: int, worn: int, records: Array[Dictionary]) -> void:
	var faces := _outer(s)
	var levels := s.fixture.rooms_by_level.size()
	# The gutter, where the house has one: under an eave (a slope falls towards that wall).
	var eaves: Array[Dictionary] = []
	for f in faces:
		for slope in s.slopes:
			if int(f.level) == levels - 1 and slope.basis.x.dot(f.n) > 0.5:
				eaves.append(f)
	var top := CEILING + 0.05
	if _h(seed_value, "%d gutter" % s.id) < ([0.0, 0.6, 1.0][worn] as float):
		_somewhere(s, "gutter_hang", eaves, Vector2(top - 0.06, top - 0.04), "gutter", seed_value, worn, records)
	# A casement or a shutter beside each window.
	for o: Dictionary in s.fixture.openings():
		if o.kind != &"window" or _h(seed_value, "%d window %d" % [s.id, int(o.index)]) > ([0.0, 0.4, 0.7][worn] as float):
			continue
		var hole: AABB = o.hole
		var kind := "casement_hang" if _h(seed_value, "%d leaf %d" % [s.id, int(o.index)]) < 0.5 else "shutter_hang"
		var shape: AABB = model(kind).box
		for t in 2:
			var side := 1.0 if (_h(seed_value, "%d side %d" % [s.id, int(o.index)]) < 0.5) == (t == 0) else -1.0
			var done := false
			for f in faces:
				var along: Vector3 = f.along
				var mid := hole.get_center()
				if absf((mid - (f.at as Vector3)).dot(f.n)) > 0.12 or int(f.level) != int(o.get("storey", 0)):
					continue
				var at := (mid - (f.at as Vector3)).dot(along) + side * (0.82 + maxf(-shape.position.x, shape.end.x))
				if at + shape.position.x < 0.0 or at + shape.end.x > float(f.wide):
					continue
				var xf := _on(f, at, mid.y - 0.06, side < 0.0)
				if _free(s, xf * shape, int(f.level), false) and _put(s, kind, "outside", int(f.level), xf, worn, records):
					done = true
					break
			if done:
				break
	_more_outside(s, faces, 0, seed_value, worn, records)

## Bricks out, and dead creeper over the course between two storeys or from under the eaves.
static func _more_outside(s: Site, faces: Array[Dictionary], i: int, seed_value: int, worn: int, records: Array[Dictionary]) -> void:
	_somewhere(s, "brick_gone", faces, Vector2(0.5, 2.5), "brick %d" % i, seed_value, worn, records)
	_somewhere(s, "creeper", faces, Vector2(CEILING - 0.07, CEILING - 0.05), "creeper %d" % i, seed_value, worn, records)

# --- the rooms --------------------------------------------------------------------------------------------------------

## One broken thing a room: plaster off its laths, paper hanging, or a board down.
static func _inside(s: Site, seed_value: int, worn: int, records: Array[Dictionary]) -> void:
	for room in _rooms(s):
		var first := _h(seed_value, "%d first %s" % [s.id, room.key])
		if worn == 1 and first > 0.8:
			continue
		if first < 0.22:
			_board(s, room, seed_value, worn, records)
		elif not (room.lathed as Array).is_empty() and (first < 0.55 or (room.papered as Array).is_empty()):
			s.fell[room.key] = _somewhere(s, "plaster_lath", room.lathed, Vector2(CEILING - 0.001, CEILING - 0.001), str(room.key) + " lath", seed_value, worn, records)
		else:
			_somewhere(s, "paper_flap", room.papered, Vector2(CEILING - 0.001, CEILING - 0.001), str(room.key) + " paper", seed_value, worn, records)

## The third visit: as much again, as far as the triangles go.
static func _once_more(s: Site, seed_value: int, worn: int, records: Array[Dictionary]) -> void:
	_more_outside(s, _outer(s), 1, seed_value, worn, records)
	for room in _rooms(s):
		var fell: Dictionary = s.fell.get(room.key, {})
		if not fell.is_empty():
			_heap(s, fell, worn, records)
		var next := _h(seed_value, "%d next %s" % [s.id, room.key])
		if next < 0.35:
			_board(s, room, seed_value, worn, records)
		elif next < 0.7 and not (room.papered as Array).is_empty():
			_somewhere(s, "paper_flap", room.papered, Vector2(CEILING - 0.001, CEILING - 0.001), str(room.key) + " more", seed_value, worn, records)
		else:
			_somewhere(s, "plaster_heap", room.all, Vector2(0.002, 0.002), str(room.key) + " heap", seed_value, worn, records)

## A house's rooms: {key, level, rect, all (its wall faces), papered, lathed}.
static func _rooms(s: Site) -> Array[Dictionary]:
	if not s.rooms.is_empty():
		return s.rooms
	for level in s.fixture.rooms_by_level.size():
		for room: Dictionary in s.fixture.rooms_by_level[level]:
			var r := (room.rect as Rect2).grow(0.05)
			var papered: Array[Dictionary] = []
			var lathed: Array[Dictionary] = []
			var all: Array[Dictionary] = []
			for f in s.faces:
				if f.outside or int(f.level) != level:
					continue
				var mid: Vector3 = (f.at as Vector3) + (f.along as Vector3) * float(f.wide) * 0.5 + (f.n as Vector3) * 0.1
				if not r.has_point(Vector2(mid.x, mid.z)):
					continue
				all.append(f)
				if int(f.variant) % 2 == 1:
					papered.append(f)
				if int(f.variant) == 0 or int(f.variant) == 3:
					lathed.append(f)
			s.rooms.append({"key": "%d %s" % [level, room.name], "level": level, "rect": room.rect, "all": all, "papered": papered, "lathed": lathed})
	return s.rooms

## What came off a wall lies under the place, if there is room.
static func _heap(s: Site, fell: Dictionary, worn: int, records: Array[Dictionary]) -> void:
	var shape: AABB = model("plaster_heap").box
	var level := int(fell.face.level)
	var xf: Transform3D = fell.xf
	xf.origin.y = float(level) * House.HEIGHT + 0.002
	if _free(s, xf * shape, level, true):
		_put(s, "plaster_heap", "foot", level, xf, worn, records)

## A ceiling board, along the boards' own way (they run along the world's z: ward_house.gdshader).
static func _board(s: Site, room: Dictionary, seed_value: int, worn: int, records: Array[Dictionary]) -> void:
	var level := int(room.level)
	var r: Rect2 = room.rect
	var base := float(level) * House.HEIGHT
	var key := str(room.key)
	var shape: AABB = model("board_hang").box
	var turned := absf(sin(s.fixture.yaw())) < 0.5
	for t in TRIES:
		var k := "%d %s board %d" % [s.id, key, t]
		var at := Vector3(lerpf(r.position.x + 0.3, r.end.x - 0.3, _h(seed_value, k + "x")), base + CEILING, lerpf(r.position.y + 0.3, r.end.y - 0.3, _h(seed_value, k + "z")))
		var yaw := (PI * 0.5 if turned else 0.0) + (PI if _h(seed_value, k + "t") < 0.5 else 0.0)
		var xf := Transform3D(Basis(Vector3.UP, yaw), at)
		var box := xf * shape
		if box.position.y < base + HANG_LOW or not Rect2(r.position, r.size).grow(-0.08).encloses(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
			continue
		if _free(s, box, level, true):
			_put(s, "board_hang", "ceiling", level, xf, worn, records)
			return

static func _curtains(s: Site, seed_value: int, worn: int, records: Array[Dictionary]) -> void:
	var shape: AABB = model("curtain_torn").box
	for o: Dictionary in s.fixture.openings():
		if o.kind != &"window" or _h(seed_value, "%d curtain %d" % [s.id, int(o.index)]) > ([0.0, 0.35, 0.65][worn] as float):
			continue
		var hole: AABB = o.hole
		var level := int(o.get("storey", 0))
		var mid := hole.get_center()
		for t in 2:
			var mirror := (_h(seed_value, "%d hand %d" % [s.id, int(o.index)]) < 0.5) == (t == 0)
			var done := false
			for f in s.faces:
				if f.outside or int(f.level) != level or absf((mid - (f.at as Vector3)).dot(f.n)) > 0.12:
					continue
				var at := (mid - (f.at as Vector3)).dot(f.along)
				# The wall over the window, as wide as the rail.
				if at < 0.0 or at > float(f.wide) or float((f.at as Vector3).y) + float(f.tall) < float(level) * House.HEIGHT + 2.6:
					continue
				var xf := _on(f, at, float(level) * House.HEIGHT + 2.42, mirror)
				xf.origin += xf.basis.x * 0.06
				# The rail, over the window; the cloth, beside it, clear of all but the window's own frame.
				var rail := xf * AABB(Vector3(-0.83, -0.16, 0.0), Vector3(1.98, 0.2, 0.06))
				var cloth := xf * AABB(Vector3(0.69, shape.position.y, 0.0), Vector3(0.45, -shape.position.y, 0.06))
				var frame := AABB(mid, Vector3.ZERO).grow(0.86)
				if not _backed(s, rail, f.n) or not _backed(s, cloth, f.n):
					continue
				if not _free(s, rail, level, true, frame) or not _free(s, cloth, level, true, frame) or _under(s, cloth, level):
					continue
				if _put(s, "curtain_torn", "window", level, xf, worn, records):
					done = true
				break
			if done:
				break

## Whether there is wall behind the whole of a flat box (its holes are its own business).
static func _backed(s: Site, box: AABB, n: Vector3) -> bool:
	for e: float in [0.02, 0.98]:
		var p := box.position + box.size * Vector3(e if absf(n.x) < 0.5 else 0.5, 0.95, e if absf(n.z) < 0.5 else 0.5)
		if not HomesDress._in_any(p - n * (0.06 * 0.5 + 0.03), s.walls):
			return false
	return true

## Whether a curtain's cloth would hang into a piece of furniture.
static func _under(s: Site, box: AABB, level: int) -> bool:
	for piece: Dictionary in s.fixture.furniture:
		if int(piece.level) == level and (piece.box as AABB).intersects(box):
			return true
	return false

# --- the floor's dangers ----------------------------------------------------------------------------------------------

## Where a danger's things are: [middle (world), how far].
static func danger_zones(ward: Variant, block: Variant) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if not block is Dictionary or ward == null:
		return out
	for r: Variant in (block as Dictionary).get("r", []):
		if not r is Dictionary:
			continue
		var at := Vector3(float(r.get("x", 0.0)), float(r.get("y", 0.0)), float(r.get("z", 0.0)))
		# The wind stands nowhere: its record is the middle of the whole Ward.
		if str(r.get("kind", "")) == "gusts":
			continue
		if str(r.get("kind", "")) != "counterweight":
			out.append(_zone(at + Vector3.UP, 1.6))
			continue
		out.append(_zone(at + Vector3.UP * 0.9, 1.7))
		out.append(_zone(Counterweight.post_of(r) + Vector3.UP * 2.2, 1.4))
		out.append(_zone(Counterweight.under_of(r) + Vector3.UP * 2.3, 1.7))
		out.append(_zone(Counterweight.under_of(r) + Vector3.UP * 0.5, 1.5))
		for hole: Vector3 in Counterweight.rope_holes(ward, r):
			out.append(_zone(hole, 1.2))
	return out

static func _zone(at: Vector3, far: float) -> Vector4:
	return Vector4(at.x, at.y, at.z, far)

## Called with the "dangers" block when a record first shows (client/dangers/dangers_view.gd). Sets numbers on the
## view's own materials and builds nothing. Nothing on a Ward with no wear.
static func keep_clear(ward_node: Variant, block: Variant) -> void:
	if not ward_node is Node or not is_instance_valid(ward_node):
		return
	var view: Variant = (ward_node as Node).get("view")
	if not view is Node or not (view as Node).has_meta(GROUP):
		return
	var zones := danger_zones((view as Node).get("walk_model"), block)
	if zones.size() > ZONES:
		push_error("wear: %d zones by dangers, the shaders hold %d" % [zones.size(), ZONES])
	var all := PackedVector4Array()
	for i in ZONES:
		all.append(zones[i] if i < zones.size() else Vector4.ZERO)
	((view as Node).get("colors")["house"] as ShaderMaterial).set_shader_parameter("wear_calm", all)
	((view as Node).get_meta(GROUP).made as ShaderMaterial).set_shader_parameter("wear_clear", all)
