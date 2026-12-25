# WEAR5: a resident met deeper down the shaft looks further gone, as its place does (client/wear.gd): as it always was the
# first time its place comes round, worn the second, a ruin the third (sim/places.gd cycle_of). By the floor's depth
# alone, so it says nothing about what this one does. Looks only: the skeleton, the clips, the size, where it is, what it
# hears and sees and every sound are the same.
#
# A worn figure is the figure that was there with its own texture worn (holes where cloth, card or hide is gone) and one
# mesh of added parts hung on the same skeleton, matched to its bones by name (assets_src/blender/<name>/build_<name>_worn.py).
# On a first visit nothing at all is set or loaded.
class_name ResidentWear
extends RefCounted

const Places = preload("res://sim/places.gd")
const DIR := "res://assets/entities/"

## All of it, on or off: false draws every resident as on its first floor.
const ON := true
## For tests and pictures only: a step in the place of the floor's own (0, 1, 2); -1 as the floor says.
static var forced := -1
## The step of the floor built last, for a figure drawn without a plan of its own (client/caught_scene.gd).
static var here := 0

## Per kind: the surface of the shipped figure whose place an added part takes (its card face), "" for none.
const TAKES := {"orderly": "", "temp": "temp_face_sheet", "minder": "Minder_mask"}
const PARTS := &"WornParts"

## How far gone the residents of a floor are: 0 as they always were, 1 the second time its place comes, 2 the third.
static func step_of(depth: int) -> int:
	if not ON:
		return 0
	if forced >= 0:
		return forced
	return clampi(Places.cycle_of(depth) - 1, 0, 2)

## The same for a floor's plan, kept for `here`.
static func enter(plan: Object) -> int:
	here = step_of(int(plan.get(&"depth"))) if plan != null else 0
	return here

static func parts_path(kind: String) -> String:
	return DIR + kind + "_worn.glb"

static func body_path(kind: String, step: int) -> String:
	return DIR + "%s_worn_body%d.webp" % [kind, step + 1]

static func paint_path(kind: String) -> String:
	return DIR + kind + "_worn_parts.webp"

## Whether this kind has its worn figures in this build.
static func has(kind: String) -> bool:
	return TAKES.has(kind) and ResourceLoader.exists(parts_path(kind)) and ResourceLoader.exists(paint_path(kind))

## Hangs `step`'s added parts on `skel` beside `body` (the figure's own mesh) and takes the old ones off. The new
## mesh, its materials the model's own for the caller to set, or null at step 0.
static func hang(kind: String, skel: Skeleton3D, body: MeshInstance3D, step: int) -> MeshInstance3D:
	var old := skel.get_node_or_null(NodePath(PARTS)) as MeshInstance3D
	if old != null:
		# Its own materials let go first: freed with it, the renderer still asks after them.
		for i in old.get_surface_override_material_count():
			old.set_surface_override_material(i, null)
		skel.remove_child(old)
		old.free()
	if body.has_meta(PARTS):
		body.mesh = body.get_meta(PARTS)
		body.remove_meta(PARTS)
	if step <= 0 or not has(kind):
		return null
	var from := (load(parts_path(kind)) as PackedScene).instantiate()
	var src := from.find_child("Worn%d" % (step + 1), true, false) as MeshInstance3D
	var parts: MeshInstance3D = null
	if src != null:
		parts = MeshInstance3D.new()
		parts.name = PARTS
		parts.mesh = src.mesh
		parts.skin = src.skin
		parts.cast_shadow = body.cast_shadow
		parts.layers = body.layers
		skel.add_child(parts)
		parts.skeleton = NodePath("..")
		var takes := str(TAKES[kind])
		if takes != "" and body.mesh is ArrayMesh:
			var cut := body.mesh.duplicate() as ArrayMesh
			for i in range(cut.get_surface_count() - 1, -1, -1):
				var m := cut.surface_get_material(i)
				if m != null and m.resource_name.begins_with(takes):
					cut.surface_remove(i)
			body.set_meta(PARTS, body.mesh)
			body.mesh = cut
	from.free()
	return parts

## The figure's own texture at `step`, or null.
static func body_texture(kind: String, step: int) -> Texture2D:
	return load(body_path(kind, step)) as Texture2D if step > 0 and ResourceLoader.exists(body_path(kind, step)) else null

## A lit material like `base` with `tex` on it, its clear texels cut out and the insides of what is torn drawn.
static func cut_material(base: Material, tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if base is StandardMaterial3D:
		m = (base as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
