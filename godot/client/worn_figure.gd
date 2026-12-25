# The residents look more ruined each time their place comes round (sim/places.gd cycle_of): as they always did the first
# time, worn the second, wrecked the third. For looks only: the same skeleton, clips, size, sounds and rules, and the state
# follows from the floor's number alone, so it says nothing about what anyone is like. How it is done: the figure's own
# painted skin is changed for a worn one with the parts that are gone cut out of it, and one mesh of new parts
# (assets_src/blender/wear_residents_b) is hung on the same bones. The first time nothing at all is set.
extends RefCounted

const Places = preload("res://sim/places.gd")
## Off: every resident looks as on a first visit, on every floor.
const ON := true
const NODE := "Worn"
const KEPT := &"worn_kept"
const STATE := &"worn_state"

## The Rigger's new parts are a file of their own, held to his bones by their names alone: no clip and no pose is known here.
const RIGGER_KIT := "res://assets/entities/worn/rigger_worn.glb"
const RIGGER_SKIN := "res://assets/entities/worn/rigger"

## Pictures and tests only: 0 to 2 draws every floor's resident in that state; -1 follows the floor.
static var forced := -1

## How worn a floor's resident is: 0 as ever, 1 the second time its place comes, 2 the third.
static func step(depth: int) -> int:
	if not ON:
		return 0
	if forced >= 0:
		return forced
	return clampi(Places.cycle_of(depth) - 1, 0, 2) if depth > 0 else 0

static func step_of(level: Node) -> int:
	var plan: Variant = level.get(&"plan") if level != null else null
	return step(int((plan as Dictionary).get("depth", 0))) if plan is Dictionary else 0

## The same for a view that is told its floor's number (`depth`), where it has one; without, as on a first visit.
static func step_at(view: Object) -> int:
	var depth: Variant = view.get(&"depth")
	return step(int(depth) if depth != null else 0)

static func dress_rigger(rigger: Node, view: Object) -> bool:
	return dress(rigger, RIGGER_KIT, RIGGER_SKIN, step_at(view))

## Dresses a figure (its scene's root or any node over it) for `how`: `kit` the model with the meshes worn_2 and worn_3,
## `skin` the worn skins' path without its "_2.webp". Any earlier state is taken off first. True when it is worn now.
## Where a bone that the parts hang on is not there, nothing is hung and nothing is cut: the figure looks as ever.
static func dress(figure: Node, kit: String, skin: String, how: int) -> bool:
	if figure == null:
		return false
	if int(figure.get_meta(STATE, 0)) == how:
		return how > 0
	figure.set_meta(STATE, 0)
	for old: Node in figure.find_children(NODE, "MeshInstance3D", true, false):
		old.get_parent().remove_child(old)
		old.queue_free()
	var body := _body(figure)
	if body == null:
		return false
	if body.has_meta(KEPT):
		body.set_surface_override_material(0, body.get_meta(KEPT)[0])
		body.remove_meta(KEPT)
	if how <= 0 or not ResourceLoader.exists(kit):
		return false
	if not hang(body, kit, "worn_%d" % (how + 1), _paint()):
		return false
	var path := "%s_%d.webp" % [skin, how + 1]
	var own := body.get_active_material(0) as BaseMaterial3D
	if own != null and ResourceLoader.exists(path):
		body.set_meta(KEPT, [body.get_surface_override_material(0)])
		body.set_surface_override_material(0, _skin(own, path))
	figure.set_meta(STATE, how)
	return true

## Hangs the kit's mesh `part` on the body's own bones. False, and nothing hung, when there is none or a bone is missing.
static func hang(body: MeshInstance3D, kit: String, part: String, paint: Material) -> bool:
	var skeleton := body.get_node_or_null(body.skeleton) as Skeleton3D
	var found := _part(kit, part)
	if skeleton == null or found.is_empty():
		return false
	var skin := _skin_for(skeleton, found)
	if skin == null:
		return false
	var worn := MeshInstance3D.new()
	worn.name = NODE
	worn.mesh = found["mesh"]
	worn.skin = skin
	worn.layers = body.layers
	worn.material_override = paint
	worn.cast_shadow = body.cast_shadow
	skeleton.add_child(worn)
	worn.skeleton = NodePath("..")
	return true

## The mesh without the triangles of its first surface that lie wholly where `skin` is cut away: they were never seen, and
## the Reactor's floor has none to spare. The other surfaces, the corners and the bones are as they were.
static func trimmed(mesh: Mesh, skin: Texture2D) -> Mesh:
	var key := "%s|%s" % [mesh.get_instance_id(), skin.resource_path]
	if _trims.has(key):
		return _trims[key]
	var img := skin.get_image()
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		if s == 0:
			var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array()
			for i in range(0, index.size(), 3):
				if not _cut_away(img, uvs[index[i]], uvs[index[i + 1]], uvs[index[i + 2]]):
					kept.append_array(index.slice(i, i + 3))
			a[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, mesh.surface_get_material(s))
	_trims[key] = out
	return out

## Whether a whole triangle of a skin is cut away, looked at along eleven dots of each side: closer than the dots of a skin
## of 256 on triangles this small.
static func _cut_away(img: Image, p: Vector2, q: Vector2, r: Vector2) -> bool:
	var size := img.get_size()
	for u in 11:
		for v in 11 - u:
			var at := (p + (q - p) * (u / 10.0) + (r - p) * (v / 10.0)) * Vector2(size)
			if img.get_pixelv(Vector2i(at.floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)).a >= 0.5:
				return false
	return true

## The figure's own skinned mesh: the first with a skin that is none of ours.
static func _body(figure: Node) -> MeshInstance3D:
	for mesh: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin != null and mesh.name != NODE and mesh.mesh != null:
			return mesh
	return null

## The new parts are painted corner by corner.
static func _paint() -> StandardMaterial3D:
	if _colours == null:
		_colours = StandardMaterial3D.new()
		_colours.vertex_color_use_as_albedo = true
		_colours.roughness = 0.9
	return _colours

static var _colours: StandardMaterial3D = null
static var _parts := {}
static var _skins := {}
static var _trims := {}

static func _part(kit: String, name: String) -> Dictionary:
	var key := kit + "|" + name
	if not _parts.has(key):
		var root := (load(kit) as PackedScene).instantiate()
		var found := {}
		for mesh: MeshInstance3D in root.find_children(name + "*", "MeshInstance3D", true, false):
			found = {"mesh": mesh.mesh, "skin": mesh.skin, "used": _used(mesh.mesh)}
		root.free()
		_parts[key] = found
	return _parts[key]

## The binds that any corner of the mesh hangs on.
static func _used(mesh: Mesh) -> Dictionary:
	var out := {}
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		for i in bones.size():
			if weights[i] > 0.0:
				out[bones[i]] = true
	return out

## The parts' skin for this skeleton, bone by bone by name: null when a bone they hang on is missing. One that nothing
## hangs on may be missing; it is bound to the first bone, for the engine asks that every name be known.
static func _skin_for(skeleton: Skeleton3D, part: Dictionary) -> Skin:
	var skin: Skin = part["skin"]
	var own := skin
	for i in skin.get_bind_count():
		if skeleton.find_bone(skin.get_bind_name(i)) >= 0:
			continue
		if (part["used"] as Dictionary).has(i) or skeleton.get_bone_count() == 0:
			return null
		if own == skin:
			own = skin.duplicate()
		own.set_bind_name(i, skeleton.get_bone_name(0))
	return own

## The figure's own material with the worn skin: what is gone is not drawn, and one sees into what is left.
static func _skin(own: BaseMaterial3D, path: String) -> BaseMaterial3D:
	if not _skins.has(path):
		var m := own.duplicate() as BaseMaterial3D
		m.albedo_texture = load(path)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_skins[path] = m
	return _skins[path]
