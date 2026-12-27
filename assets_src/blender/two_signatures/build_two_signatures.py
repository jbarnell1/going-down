"""Two signatures (AX1): the stamp desk, its falling stamp, the tray, the blotter's stand and the form on its board.

Everything is made from numbers here and rebuilt from nothing. Frame: the record's own (godot/sim/dangers/signatures.gd): x to
the right as one faces the wall, y up, z out of the wall's face; G() turns that into Blender's. The numbers a hand goes to are
the rules': STAMP_AT (0.12, 0.84, 0.36), BLOT_AT (0, 1.02, 0.22), the desk 1.20 by 0.62, the stand 0.60 by 0.40.
Writing, the ink strip and what glows are the view's (client/dangers/signatures_view.gd).

Out: godot/assets/props/two_signatures/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/two_signatures/build_two_signatures.py \
      -- [--only desk,head,tray,blotter,form] [--shots DIR]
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

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "two_signatures")
PI = math.pi

# The Annex's own office: putty steel, worn laminate, bakelite (assets_src/blender/breakers, annex).
kit.PAINTS.update({
    "putty": ("#8d8c70", 0.08, 0.60, "#6b5238", 0.40),
    "putty_dark": ("#6c6c57", 0.08, 0.35, "#5a4632", 0.45),
    "laminate": ("#9a8a5e", 0.10, 0.45, "#5d4c30", 0.35),
    "edge": ("#4a4538", 0.06, 0.40, "#8d8c70", 0.20),
    "bakelite": ("#241a16", 0.08, 0.40, "#5a4030", 0.10),
    "iron": ("#3d4a44", 0.10, 0.55, "#7a7c70", 0.30),
    "brass": ("#a98645", 0.09, 0.35, "#6f5228", 0.30),
    "steel_worn": ("#9aa3a3", 0.10, 0.30, "#6b4a33", 0.30),
    "shade": ("#3f5a48", 0.07, 0.50, "#8d8c70", 0.20),
    "shade_in": ("#d8d2b0", 0.03, 0.0, "#d8d2b0", 0.05),
    "rubber": ("#6d2a24", 0.08, 0.10, "#2c1210", 0.20),
    "felt": ("#2b2f4a", 0.12, 0.0, "#1a1c30", 0.25),
    "paper": ("#d8cf9e", 0.04, 0.0, "#a08a58", 0.18),
    "board": ("#6a4a2c", 0.12, 0.35, "#94724a", 0.25),
    "void": ("#101110", 0.02, 0.0, "#101110", 0.0),
})


def G(x, y, z):
    return Vector((x, -z, y))


def desk():
    p = Piece("desk")
    top = 0.76
    p.box(G(0, top - 0.018, 0.31), (1.20, 0.62, 0.036), "laminate", 0.006)
    p.box(G(0, top - 0.018, 0.612), (1.196, 0.018, 0.030), "edge", 0.004)
    # Two pedestals of drawers and a modesty panel against the wall.
    for s in (-1, 1):
        x = s * 0.40
        p.box(G(x, 0.375, 0.295), (0.36, 0.55, 0.69), "putty", 0.008)
        p.box(G(x, 0.02, 0.29), (0.34, 0.50, 0.04), "void")
        for y, h in ((0.625, 0.15), (0.455, 0.15), (0.215, 0.29)):
            p.box(G(x, y, 0.576), (0.332, 0.016, h), "putty_dark", 0.005)
            p.box(G(x, y + h * 0.18, 0.590), (0.11, 0.016, 0.018), "steel_worn", 0.004)
    p.box(G(0, 0.47, 0.05), (0.46, 0.016, 0.50), "putty_dark")
    # The stamp's frame: a cast foot, a column behind, an arm over the plate; the head that falls is its own piece.
    p.box(G(0.12, top + 0.018, 0.34), (0.20, 0.26, 0.036), "iron", 0.010, 2)
    p.box(G(0.12, top + 0.040, 0.365), (0.12, 0.13, 0.010), "steel_worn", 0.003)
    p.box(G(0.12, top + 0.17, 0.235), (0.070, 0.055, 0.30), "iron", 0.012, 2)
    p.box(G(0.12, top + 0.325, 0.30), (0.075, 0.20, 0.050), "iron", 0.012, 2)
    p.lathe([(0.030, 0.0), (0.030, 0.045), (0.024, 0.052)], "brass", 14, Matrix.Translation(G(0.12, top + 0.275, 0.365)))
    # The lamp: a weighted foot, a bent stalk, a green shade over the plate. Its bulb is the view's.
    p.lathe([(0.085, 0.0), (0.085, 0.012), (0.070, 0.024), (0.014, 0.034), (0.012, 0.05)], "bakelite", 20, Matrix.Translation(G(-0.47, top, 0.13)))
    p.tube([G(-0.47, top + 0.04, 0.13), G(-0.47, top + 0.40, 0.13), G(-0.36, top + 0.50, 0.19), G(-0.30, top + 0.45, 0.24)], 0.008, "brass", 8, 0.06, 5)
    xf = Matrix.Translation(G(-0.30, top + 0.45, 0.24))
    p.lathe([(0.020, 0.030), (0.034, 0.022), (0.110, -0.060), (0.114, -0.066)], "shade", 22, xf, caps=False)
    p.lathe([(0.110, -0.067), (0.104, -0.060), (0.030, 0.016), (0.0, 0.018)], "shade_in", 22, xf, caps=False)
    p.lathe([(0.0, 0.050), (0.012, 0.046), (0.018, 0.030)], "brass", 12, xf, caps=False)
    return finish(p, centre=False)


def head():
    """The stamp's head and its knob; the view lets it fall 0.13. Its origin is the arm it hangs in."""
    p = Piece("head")
    p.tube([G(0, 0.16, 0), G(0, -0.095, 0)], 0.011, "steel_worn", 10)
    p.box(G(0, -0.115, 0), (0.090, 0.075, 0.040), "bakelite", 0.006, 2)
    p.box(G(0, -0.140, 0), (0.078, 0.062, 0.012), "rubber", 0.002)
    p.lathe([(0.012, 0.0), (0.030, 0.012), (0.034, 0.030), (0.026, 0.048), (0.0, 0.054)], "bakelite", 16, Matrix.Translation(G(0, 0.15, 0)))
    return finish(p, centre=False)


def tray():
    p = Piece("tray")
    p.box(G(0, 0.010, 0), (0.27, 0.36, 0.006), "steel_worn", 0.002)
    for x in (-0.133, 0.133):
        p.box(G(x, 0.032, 0), (0.005, 0.36, 0.050), "steel_worn", 0.002)
    p.box(G(0, 0.032, -0.178), (0.27, 0.005, 0.050), "steel_worn", 0.002)
    return finish(p, centre=False)


def blotter():
    p = Piece("blotter")
    # A counter stand: a steel cupboard, an ink trough, a felt roller between two cheeks with a crank.
    p.box(G(0, 0.45, 0.20), (0.56, 0.38, 0.84), "putty", 0.010, 2)
    p.box(G(0, 0.02, 0.20), (0.52, 0.34, 0.04), "void")
    p.box(G(0, 0.44, 0.394), (0.48, 0.012, 0.70), "putty_dark", 0.006)
    p.box(G(0.17, 0.52, 0.402), (0.018, 0.014, 0.12), "steel_worn", 0.004)
    p.box(G(0, 0.885, 0.20), (0.60, 0.40, 0.030), "laminate", 0.006)
    p.box(G(0, 0.925, 0.22), (0.40, 0.20, 0.050), "iron", 0.008, 2)
    p.box(G(0, 0.946, 0.22), (0.36, 0.16, 0.014), "felt")
    for x in (-0.205, 0.205):
        p.box(G(x, 0.985, 0.22), (0.022, 0.11, 0.150), "iron", 0.008, 2)
    p.tube([G(-0.19, 1.02, 0.22), G(0.19, 1.02, 0.22)], 0.050, "felt", 20)
    p.tube([G(0.20, 1.02, 0.22), G(0.245, 1.02, 0.22), G(0.245, 1.02, 0.30)], 0.007, "steel_worn", 8)
    p.tube([G(0.236, 1.02, 0.30), G(0.292, 1.02, 0.30)], 0.013, "bakelite", 10)
    # The ink's bottle.
    p.lathe([(0.030, 0.0), (0.030, 0.060), (0.013, 0.078), (0.013, 0.095), (0.017, 0.096), (0.017, 0.112), (0.0, 0.113)], "felt", 16, Matrix.Translation(G(-0.25, 0.90, 0.09)))
    return finish(p, centre=False)


def form():
    """The form on its board, lying flat, its head to -z (away from whoever holds it)."""
    p = Piece("form")
    p.box(G(0, 0.004, 0), (0.225, 0.315, 0.006), "board", 0.004)
    p.box(G(0, 0.0085, 0.006), (0.205, 0.285, 0.003), "paper", 0.0008)
    p.box(G(0, 0.014, -0.142), (0.10, 0.026, 0.012), "steel_worn", 0.004, 2)
    p.tube([G(-0.035, 0.021, -0.150), G(0.035, 0.021, -0.150)], 0.006, "steel_worn", 10)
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
    every = {"desk": (desk, 1024), "head": (head, 256), "tray": (tray, 256), "blotter": (blotter, 512), "form": (form, 256)}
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
