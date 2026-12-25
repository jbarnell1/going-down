# CL9: no mesh of a floor may meet more lamps than the renderer lights it with. The Compatibility renderer lights a mesh
# with at most `rendering/limits/opengl/max_lights_per_object` lamps of a kind (spots, omnis). Of more it keeps the ones
# nearest the mesh's middle (for their reach and strength), and it chooses again whenever a lamp comes near the mesh or
# leaves it: so a lamp at a wide mesh's edge is left out, or comes and goes there as somebody walks by with a lamp.
#
# A floor's walls, floors and dressing are merged into patches a few cells square, few draws and few lamps each. Which
# patch meets too many depends on the floor: a wide hall beside an open atrium is lit more thickly than a ward. So the
# patches stay the size they are, and fit(), run on the finished floor, cuts only the ones that meet too many: in two
# across their longer side, along a line between cells, again until each part meets few enough. The parts hold the very
# same triangles in the same material on the same layer, so nothing looks different but that the light holds still.
# Looks only; nothing here is random, and every screen cuts the same.
extends RefCounted

const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop

## Slots of the renderer's limit kept free on every mesh for the crew's carried lamps (spots) and the flares and glow
## sticks (omnis).
const SLOTS_KEPT := 4
## A patch is not cut below this across (m, a cell): it would meet hardly any fewer.
const LEAST := 2.0

## Tests only: leaves every patch whole.
static var off := false

## The lamps of a kind a mesh may meet.
static func room() -> int:
	return int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - SLOTS_KEPT

## Cuts every merged mesh under `root` that meets more lamps of a kind than room(); with `suffix`, only the meshes whose
## name ends so (a dressing laid again: its keep_clear). Returns how many meshes it added.
static func fit(root: Node3D, suffix := "") -> int:
	if off:
		return 0
	var lamps := [[], []]   # spots, omnis: [box, cull mask], lit or not (the emergency lights come on in the dark)
	var meshes: Array = []  # [mesh instance, its place under root]
	_collect(root, Transform3D.IDENTITY, suffix, lamps, meshes)
	var most := room()
	var added := 0
	for of_kind: Array in lamps:
		if of_kind.size() <= most:
			of_kind.clear()
	if lamps[0].is_empty() and lamps[1].is_empty():
		return 0
	for m: Array in meshes:
		if Pace.due(): await Pace.next()
		var mi: MeshInstance3D = m[0]
		if _met(m[1] * mi.get_aabb(), mi.layers, lamps) > most:
			added += _cut(mi, m[1], lamps, most)
	return added

static func _collect(n: Node, xf: Transform3D, suffix: String, lamps: Array, meshes: Array) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		if c is SpotLight3D or c is OmniLight3D:
			(lamps[0 if c is SpotLight3D else 1] as Array).append([cx * (c as Light3D).get_aabb(), (c as Light3D).light_cull_mask])
		elif c is MeshInstance3D and (suffix == "" or String(c.name).ends_with(suffix)):
			var mesh := (c as MeshInstance3D).mesh as ArrayMesh
			if mesh != null and mesh.get_surface_count() == 1 and c.get_child_count() == 0 and (c as MeshInstance3D).skin == null:
				var size := mesh.get_aabb().size
				if maxf(size.x, size.z) > LEAST and lit(c):
					meshes.append([c, cx])
		if c.get_child_count() > 0:
			_collect(c, cx, suffix, lamps, meshes)

## Whether lamps light this mesh at all: not one drawn in an unshaded material (panels, glowing strips).
static func lit(g: GeometryInstance3D) -> bool:
	var m: Material = g.material_override
	if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
		m = (g as MeshInstance3D).get_active_material(0)
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var s := (m as ShaderMaterial).shader
		if not _unshaded.has(s):
			_unshaded[s] = _render_modes(s.code).contains("unshaded")
		return not _unshaded[s]
	return true

static var _unshaded := {}

static func _render_modes(code: String) -> String:
	for line in code.split("\n"):
		if line.strip_edges().begins_with("render_mode"):
			return line
	return ""

## The most lamps of one kind a box on these layers meets.
static func _met(box: AABB, layers: int, lamps: Array) -> int:
	var most := 0
	for of_kind: Array in lamps:
		var n := 0
		for l: Array in of_kind:
			if box.intersects(l[0]) and (int(l[1]) & layers) != 0:
				n += 1
		most = maxi(most, n)
	return most

static func _cut(mi: MeshInstance3D, xf: Transform3D, lamps: Array, most: int) -> int:
	var mesh := mi.mesh as ArrayMesh
	if mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return 0
	var arrays := mesh.surface_get_arrays(0)
	var local: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var at := xf * local
	var index := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		index = arrays[Mesh.ARRAY_INDEX]
	if index.is_empty():
		index = PackedInt32Array(range(local.size()))
	var parts: Array[PackedInt32Array] = []
	_split(index, at, mi.layers, lamps, most, parts)
	if parts.size() < 2:
		return 0
	var material := mesh.surface_get_material(0)
	var whole := String(mi.name)
	for k in parts.size():
		var part := ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _only(arrays, parts[k], local.size()))
		part.surface_set_material(0, material)
		if k == 0:
			# The mesh itself keeps the first part.
			mi.mesh = part
			continue
		var more := mi.duplicate(Node.DUPLICATE_GROUPS) as MeshInstance3D
		more.mesh = part
		more.name = _name(whole, k)
		mi.get_parent().add_child(more)
	return parts.size() - 1

## Halves the triangles `index` across the longer side of their box, on a line between cells, until each part meets few
## enough lamps or is a cell across.
static func _split(index: PackedInt32Array, at: PackedVector3Array, layers: int, lamps: Array, most: int, parts: Array[PackedInt32Array]) -> void:
	var box := AABB(at[index[0]], Vector3.ZERO)
	for i in index:
		box = box.expand(at[i])
	var axis := Vector3.AXIS_X if box.size.x >= box.size.z else Vector3.AXIS_Z
	if box.size[axis] <= LEAST or _met(box, layers, lamps) <= most:
		parts.append(index)
		return
	var middle := box.position[axis] + box.size[axis] * 0.5
	for line: float in [roundf(middle / LEAST) * LEAST, middle]:
		var low := PackedInt32Array()
		var high := PackedInt32Array()
		for i in range(0, index.size(), 3):
			var centre := (at[index[i]][axis] + at[index[i + 1]][axis] + at[index[i + 2]][axis]) / 3.0
			var side := low if centre < line else high
			side.append(index[i])
			side.append(index[i + 1])
			side.append(index[i + 2])
			if centre < line:
				low = side
			else:
				high = side
		if not low.is_empty() and not high.is_empty():
			_split(low, at, layers, lamps, most, parts)
			_split(high, at, layers, lamps, most, parts)
			return
	parts.append(index)

## The surface arrays of only these triangles, their vertices in the order they had.
static func _only(arrays: Array, index: PackedInt32Array, count: int) -> Array:
	var new_at := PackedInt32Array()
	new_at.resize(count)
	new_at.fill(-1)
	var keep := PackedInt32Array()
	for i in index:
		if new_at[i] < 0:
			new_at[i] = 0
			keep.append(i)
	keep.sort()
	for k in keep.size():
		new_at[keep[k]] = k
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		if arrays[a] == null or a == Mesh.ARRAY_INDEX:
			continue
		var from: Variant = arrays[a]
		var each: int = from.size() / count
		var to: Variant = from.duplicate()
		to.resize(keep.size() * each)
		for k in keep.size():
			for e in each:
				to[k * each + e] = from[keep[k] * each + e]
		out[a] = to
	var triangles := PackedInt32Array()
	triangles.resize(index.size())
	for i in index.size():
		triangles[i] = new_at[index[i]]
	out[Mesh.ARRAY_INDEX] = triangles
	return out

## A part's name: the patch's with a "c1", "c2", ... on its place, so it still starts with the storey and ends with what it is.
static func _name(whole: String, k: int) -> String:
	var s := whole.split("_")
	var i := mini(2, s.size() - 1)
	s[i] = "%sc%d" % [s[i], k]
	return "_".join(s)
