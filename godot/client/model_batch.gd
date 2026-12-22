# Hand-made models drawn in batches: every copy of a model of one hand (as made, or mirrored) is one MultiMesh.
# A batch cannot hold mirrored copies as they are (their faces would be drawn inside out), so a mirrored copy is the
# mirrored mesh stood where the mirror image goes. Used by the prison (client/prison_view.gd); the Annex has its own
# (client/annex_view.gd), which also opens single pieces.
extends RefCounted

const MIRROR := Vector3(-1, 1, 1)
static var _cache := {}

## A model's mesh and its picture: [Mesh, Texture2D].
static func model(path: String) -> Array:
	if not _cache.has(path):
		var n: Node = (load(path) as PackedScene).instantiate()
		var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		_cache[path] = [mi.mesh, (mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture]
		n.free()
	return _cache[path]

## The same mesh as in a mirror (across x), its faces turned right side out again.
static func mirrored(path: String) -> ArrayMesh:
	var key := path + ":mirrored"
	if not _cache.has(key):
		var a: Array = (model(path)[0] as Mesh).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in v.size():
			v[i].x = -v[i].x
			n[i].x = -n[i].x
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			var k := ix[i + 1]
			ix[i + 1] = ix[i + 2]
			ix[i + 2] = k
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_INDEX] = ix
		a[Mesh.ARRAY_TANGENT] = null
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_cache[key] = m
	return _cache[key]

## Draws the model at `path` at every one of `xfs` under `parent`, in `mat`. At most two nodes, named `name` and
## `name`_m; each carries its copies' places in its meta "places" (without a window the engine does not keep them).
static func draw(parent: Node, name: String, path: String, xfs: Array, mat: Material) -> Array:
	var out: Array = []
	for hand in 2:
		var mine: Array = xfs.filter(func(x: Transform3D) -> bool: return (x.basis.determinant() < 0.0) == (hand == 1))
		if mine.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mirrored(path) if hand == 1 else model(path)[0]
		mm.instance_count = mine.size()
		var places: Array = []
		for i in mine.size():
			var x: Transform3D = mine[i]
			if hand == 1:
				x = x * Transform3D(Basis.from_scale(MIRROR), Vector3.ZERO)
			places.append(x)
			mm.set_instance_transform(i, x)
		var node := MultiMeshInstance3D.new()
		node.name = name + ("_m" if hand == 1 else "")
		node.multimesh = mm
		node.material_override = mat
		node.set_meta(&"places", places)
		parent.add_child(node)
		out.append(node)
	return out
