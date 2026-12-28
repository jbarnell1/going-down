"""The wrong address (WA1): the Hanging Ward's dead telephone line: a hand exchange and its crank, a house's bell board, the bells'
clapper and the porcelain knob the wire runs on.

Everything is made from numbers here and rebuilt from nothing. Frame: x to the right as one faces the wall, y up, z out of the
wall's face; G() turns that into Blender's. The exchange stands on the record's own place (godot/sim/dangers/wrong_address.gd): its
origin is on the floor at the wall's face, the crank's hub at HUB (0, 1.30, 0.20). The board's origin is its middle on the wall,
the knob's its foot on the wall, the clapper's the pin it swings on. The wire, the lamps' glass and what is written are the view's
(client/dangers/wrong_address_view.gd).

Out: godot/assets/props/wrong_address/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/wrong_address/build_wrong_address.py \
      -- [--only exchange,crank,board,clapper,knob] [--shots DIR]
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

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "wrong_address")
PI = math.pi

# The Ward's own stuff: smoked timber, black iron, dull brass (assets_src/blender/ward, counterweight); the white is the line's alone.
kit.PAINTS.update({
    "oak": ("#6b4a2c", 0.16, 0.45, "#a57a4c", 0.30),
    "oak_dark": ("#3a2819", 0.14, 0.40, "#7c5836", 0.25),
    "iron": ("#2b2d2c", 0.10, 0.50, "#6d5a48", 0.30),
    "brass": ("#b08d48", 0.10, 0.35, "#6c5128", 0.30),
    "gong": ("#c2a05a", 0.08, 0.30, "#7a5c2e", 0.25),
    "bakelite": ("#1d1613", 0.08, 0.40, "#5a4030", 0.12),
    "porcelain": ("#f1ede0", 0.04, 0.0, "#b9ad92", 0.22),
    "card": ("#d8caa0", 0.05, 0.0, "#9a7f50", 0.22),
    "void": ("#0c0c0b", 0.02, 0.0, "#0c0c0b", 0.0),
})


def G(x, y, z):
    return Vector((x, -z, y))


def out_of_wall(x, y, z):
    """A lathe's axis turned to come out of the wall at a place."""
    return Matrix.Translation(G(x, y, z)) @ Matrix.Rotation(PI / 2, 4, "X")


def gongs(p, y, z, apart, r):
    for s in (-1, 1):
        p.lathe([(0.008, 0.0), (0.008, 0.030)], "iron", 10, out_of_wall(s * apart, y, z))
        p.lathe([(r, 0.014), (r * 0.97, 0.026), (r * 0.72, 0.042), (r * 0.30, 0.050), (0.0, 0.051)], "gong", 24, out_of_wall(s * apart, y, z), caps=False)
        p.lathe([(0.0, 0.058), (0.010, 0.056), (0.011, 0.048)], "iron", 10, out_of_wall(s * apart, y, z), caps=False)


def exchange():
    p = Piece("exchange")
    # The back board, a hand higher and lower than the box, with its two iron straps.
    p.box(G(0, 1.34, 0.014), (0.46, 0.028, 0.86), "oak_dark", 0.006)
    for y in (0.99, 1.69):
        p.box(G(0, y, 0.030), (0.47, 0.008, 0.045), "iron", 0.003)
        for x in (-0.19, 0.19):
            p.lathe([(0.011, 0.0), (0.009, 0.006), (0.0, 0.008)], "iron", 8, out_of_wall(x, y, 0.034), caps=False)
    # The box: the generator behind the crank, the jacks over it.
    p.box(G(0, 1.31, 0.115), (0.38, 0.170, 0.48), "oak", 0.010, 2)
    p.box(G(0, 1.558, 0.118), (0.41, 0.190, 0.022), "oak_dark", 0.005)
    p.box(G(0, 1.062, 0.118), (0.41, 0.190, 0.022), "oak_dark", 0.005)
    p.box(G(0, 1.455, 0.203), (0.32, 0.008, 0.125), "bakelite", 0.004)
    for r in range(2):
        for c in range(6):
            x, y = -0.125 + 0.05 * c, 1.485 - 0.055 * r
            p.lathe([(0.015, 0.0), (0.015, 0.006), (0.009, 0.007)], "brass", 12, out_of_wall(x, y, 0.206), caps=False)
            p.lathe([(0.009, 0.003), (0.0, 0.0029)], "void", 10, out_of_wall(x, y, 0.206), caps=False)
    # One cord is still plugged in; it hangs in a loop and goes back into the box.
    p.tube([G(-0.075, 1.43, 0.205), G(-0.075, 1.43, 0.245), G(-0.09, 1.36, 0.262), G(-0.13, 1.20, 0.240), G(-0.150, 1.15, 0.215), G(-0.150, 1.16, 0.190)], 0.006, "bakelite", 8, 0.03, 4)
    p.tube([G(-0.075, 1.43, 0.206), G(-0.075, 1.43, 0.240)], 0.0095, "brass", 10)
    # The crank's plate and bush.
    p.lathe([(0.062, 0.0), (0.060, 0.006), (0.030, 0.010), (0.026, 0.018), (0.012, 0.020)], "iron", 24, out_of_wall(0, 1.30, 0.200 - 0.018))
    for a in range(4):
        t = PI / 4 + a * PI / 2
        p.lathe([(0.006, 0.0), (0.005, 0.004), (0.0, 0.005)], "brass", 8, out_of_wall(0.045 * math.cos(t), 1.30 + 0.045 * math.sin(t), 0.189), caps=False)
    # The number card in its frame.
    p.box(G(0.0, 1.125, 0.202), (0.16, 0.006, 0.055), "brass", 0.002)
    p.box(G(0.0, 1.125, 0.206), (0.14, 0.003, 0.038), "card", 0.001)
    # The bells and the lamp's cup on the board over the box.
    gongs(p, 1.655, 0.028, 0.085, 0.060)
    p.lathe([(0.034, 0.0), (0.034, 0.020), (0.029, 0.026), (0.026, 0.026), (0.026, 0.012), (0.0, 0.011)], "brass", 20, out_of_wall(0, 1.735, 0.028), caps=False)
    return finish(p, centre=False)


def crank():
    """Lies in the wall's plane, its arm up; turned about z. Its origin is the hub."""
    p = Piece("crank")
    p.lathe([(0.019, -0.004), (0.019, 0.016), (0.012, 0.022), (0.0, 0.023)], "iron", 16, out_of_wall(0, 0, 0.0))
    p.tube([G(0, 0, 0.008), G(0, 0.030, 0.012), G(0, 0.105, 0.030), G(0, 0.135, 0.034)], 0.0085, "iron", 10, 0.03, 4)
    p.lathe([(0.012, 0.0), (0.012, 0.006), (0.019, 0.016), (0.022, 0.040), (0.018, 0.064), (0.009, 0.072), (0.0, 0.073)], "oak", 18, out_of_wall(0, 0.135, 0.034))
    return finish(p, centre=False)


def board():
    p = Piece("board")
    p.box(G(0, 0, 0.011), (0.25, 0.022, 0.34), "oak_dark", 0.006)
    p.box(G(0, -0.030, 0.026), (0.21, 0.010, 0.215), "oak", 0.005)
    gongs(p, -0.010, 0.026, 0.056, 0.046)
    # The coil's cover under the bells, and the lamp's cup over them.
    p.box(G(0, -0.105, 0.045), (0.105, 0.040, 0.050), "bakelite", 0.006, 2)
    p.lathe([(0.041, 0.0), (0.041, 0.022), (0.035, 0.029), (0.031, 0.029), (0.031, 0.012), (0.0, 0.011)], "brass", 20, out_of_wall(0, 0.112, 0.020), caps=False)
    for x in (-0.105, 0.105):
        for y in (-0.150, 0.150):
            p.lathe([(0.008, 0.0), (0.006, 0.005), (0.0, 0.006)], "iron", 8, out_of_wall(x, y, 0.021), caps=False)
    return finish(p, centre=False)


def clapper():
    """Hangs between two bells and swings to either; its pin is at its foot, its ball up."""
    p = Piece("clapper")
    p.tube([G(0, 0, 0), G(0, 0.052, 0)], 0.0032, "iron", 8)
    p.lathe([(0.0, -0.012), (0.009, -0.007), (0.011, 0.0), (0.009, 0.007), (0.0, 0.012)], "brass", 12, Matrix.Translation(G(0, 0.060, 0)), caps=False)
    return finish(p, centre=False)


def knob():
    """The porcelain knob: a screwed foot, two fat lobes with the wire's groove between them at z 0.12."""
    p = Piece("knob")
    p.lathe([(0.026, 0.0), (0.026, 0.008), (0.012, 0.012), (0.012, 0.060)], "iron", 14, out_of_wall(0, 0, 0))
    p.lathe([(0.020, 0.050), (0.046, 0.054), (0.054, 0.066), (0.054, 0.092), (0.046, 0.104), (0.032, 0.112), (0.030, 0.120), (0.032, 0.128),
             (0.046, 0.136), (0.052, 0.148), (0.050, 0.172), (0.038, 0.186), (0.014, 0.190)], "porcelain", 22, out_of_wall(0, 0, 0))
    p.lathe([(0.013, 0.189), (0.011, 0.196), (0.0, 0.198)], "iron", 10, out_of_wall(0, 0, 0), caps=False)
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
    every = {"exchange": (exchange, 1024), "crank": (crank, 256), "board": (board, 512), "clapper": (clapper, 128), "knob": (knob, 256)}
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
