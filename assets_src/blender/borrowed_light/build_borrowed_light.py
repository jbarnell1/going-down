"""Borrowed light (BL1): the lever's post with its relay box and sign, and the arm that leans to where the light is.

Everything is made from numbers here and rebuilt from nothing. Frame: the record's own (godot/sim/dangers/borrowed_light.gd): x
along the wall, y up, z out of the wall's face; G() turns that into Blender's. The post stands in the rules' box, 0.32 along the
wall and 0.53 out of it; the hand goes to LEVER_AT (0, 1.02, 0.6). The letters and what glows are the view's
(godot/client/dangers/borrowed_light_view.gd): the sign's faces are at x = +-0.022, its middle at (1.86, 0.29).

Out: godot/assets/props/borrowed_light/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/borrowed_light/build_borrowed_light.py \
      -- [--only post,arm] [--shots DIR]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, bake, finish, lin, shot, tris  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "borrowed_light")

# The station's own: green switchgear, bare steel, bakelite, all of it worn (assets_src/blender/station).
kit.PAINTS.update({
    "gear": ("#4c5f50", 0.10, 0.70, "#6d4a30", 0.50),
    "gear_dark": ("#333f37", 0.10, 0.55, "#6b4a33", 0.45),
    "iron": ("#3b3f3e", 0.12, 0.60, "#7a5236", 0.45),
    "steel_worn": ("#9aa3a3", 0.10, 0.40, "#6b4a33", 0.35),
    "yellow": ("#b58d22", 0.10, 0.60, "#3a3222", 0.45),
    "bakelite": ("#3a1712", 0.08, 0.40, "#6a3a28", 0.15),
    "enamel": ("#17191a", 0.05, 0.45, "#5a4030", 0.25),
    "copper": ("#a2633a", 0.10, 0.30, "#4f7a66", 0.35),
})


def G(x, y, z):
    return Vector((x, -z, y))


def post():
    p = Piece("post")
    p.box(G(0, 0.012, 0.25), (0.32, 0.50, 0.024), "iron", 0.004)
    p.box(G(0, 0.70, 0.17), (0.26, 0.32, 1.36), "gear", 0.010)
    # The relay box's door: ribs, two hinges, a handle.
    p.box(G(0, 1.17, 0.336), (0.21, 0.012, 0.30), "gear_dark", 0.004)
    for y in (1.08, 1.13, 1.18, 1.23):
        p.box(G(0, y, 0.346), (0.15, 0.010, 0.016), "iron")
    # The quadrant the arm moves over and its boss; three stops.
    p.lathe([(0.150, 0.0), (0.150, 0.016), (0.0, 0.016)], "yellow", 18, Matrix.Translation(G(0, 0.72, 0.33)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    p.lathe([(0.052, 0.0), (0.052, 0.09), (0.036, 0.105), (0.0, 0.105)], "iron", 12, Matrix.Translation(G(0, 0.72, 0.345)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    for a in (-40, 0, 40):
        s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
        p.box(G(0.128 * s, 0.72 + 0.128 * c, 0.356), (0.022, 0.020, 0.022), "steel_worn")
    # The sign's stalk and its dark plate, edge on to the wall so both ways along the hall read it.
    p.box(G(0, 1.50, 0.29), (0.040, 0.050, 0.28), "iron")
    p.box(G(0, 1.86, 0.29), (0.040, 0.46, 0.46), "enamel", 0.004)
    # Copper from the box into the ceiling, clipped to the wall.
    for x in (-0.07, 0.07):
        p.tube([G(x, 1.37, 0.05), G(x, 3.19, 0.05)], 0.014, "copper", 6)
    for y in (2.3, 2.9):
        p.box(G(0, y, 0.035), (0.20, 0.040, 0.030), "iron")
    return finish(p, centre=False)


def arm():
    """The lever itself, upright; its origin is the boss it turns on."""
    p = Piece("arm")
    p.box(G(0, 0.10, 0.0), (0.034, 0.024, 0.34), "steel_worn", 0.004)
    p.box(G(0, 0.30, 0.0), (0.028, 0.020, 0.14), "steel_worn")
    p.tube([G(0, 0.36, -0.02), G(0, 0.36, 0.13)], 0.024, "bakelite", 10)
    return finish(p, centre=False)


def export(path, ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="WEBP", export_image_quality=90, export_yup=True,
                              export_apply=True, export_animations=False, export_tangents=False)
    print("WROTE %s %d KB" % (path, os.path.getsize(path) // 1024))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    every = {"post": (post, 512), "arm": (arm, 256)}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else list(every)
    shots = argv[argv.index("--shots") + 1] if "--shots" in argv else ""
    os.makedirs(OUT, exist_ok=True)
    for name in only:
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        make, px = every[name]
        ob = make()
        print("PIECE %-8s %5d tris" % (name, tris(ob)))
        ob["paints"] = repr([ob.data.materials[f.material_index].name for f in ob.data.polygons])
        for m in ob.data.materials:
            m.diffuse_color = lin(kit.PAINTS[m.name][0])
        bake(ob, px)
        export(os.path.join(OUT, name + ".glb"), ob)
        if shots:
            for i, (t, h) in enumerate(((30, 0.7), (-40, 0.4))):
                shot(ob, os.path.join(shots, "%s-%d.png" % (name, i)), t, h, False)


main()
