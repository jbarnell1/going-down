"""The ring test's things: what is strapped to a tagged trunk, the hammer on its chain, the Company's tag, and the old crew's
paint: a band, an arrow board, and the copper leaves round a tagged trunk's feet.

Looks only. Frames (client/dangers/trunk_tags_view.gd stands them): +Z up, the front along -Y (Godot +Z). The station's, the
band's and the leaves' origin is the trunk's axis at the ground (the band's at its own middle). The gauge's pivot is at PIVOT; the
needle, the drag pointer and the numbers have theirs on their own axis and lie in the XZ plane, the needle and the pointer
pointing up. The hammer's origin is the hook its chain is on, the tag's the wire it hangs by. The arrow stands upright, pointing up, its tail
at 0. The dial's picture is drawn by the view, on the case's face at FACE.
Out: godot/assets/props/ring_test/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/ring_test/build_ring_test.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import random
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, run  # noqa: E402
from shapes import R, T, ball  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "ring_test")
PI, TAU = math.pi, math.tau

FRONT = -0.150                    # the plank's face
PLATE = (0.0, 1.655)
PIVOT = (0.0, 1.262)
CASE = 0.168
FACE = FRONT - 0.026

kit.PAINTS.update({
    "copper": ("#b8683a", 0.14, 0.75, "#4f7a63", 0.45),
    "copper_rim": ("#8f4c2a", 0.12, 0.60, "#3f6a56", 0.55),
    "cast": ("#45472f", 0.12, 0.45, "#6b3c24", 0.60),
    "strap": ("#4a4338", 0.14, 0.60, "#6b3c24", 0.65),
    "plank": ("#6a5237", 0.18, 0.35, "#3c3a22", 0.55),
    "iron": ("#3b3d3c", 0.12, 0.60, "#6b4a33", 0.45),
    "grip": ("#8a6238", 0.14, 0.50, "#4a3822", 0.45),
    "black": ("#14130f", 0.04, 0.10, "#2b2118", 0.20),
    "red": ("#b3271a", 0.08, 0.50, "#6a2a1c", 0.30),
    "enamel": ("#e2d9bd", 0.06, 0.70, "#7a5236", 0.35),
    "paint": ("#e4d49a", 0.10, 0.90, "#8c7c50", 0.45),
    "leaf_a": ("#b5642c", 0.18, 0.0, "#7a3d1c", 0.35),
    "leaf_b": ("#8f4a22", 0.18, 0.0, "#5c2f18", 0.35),
    "leaf_c": ("#cf8a3e", 0.16, 0.0, "#8a4a20", 0.30),
    "wire": ("#8d8f8a", 0.08, 0.40, "#6b4a33", 0.30),
})


def done(p):
    return finish(p, None, False)


def fore(x, y, z):
    """A lathe's z becomes the front (-Y)."""
    return T(x, y, z) @ R(90, "X")


def screw(p, x, y, z, r=0.0075):
    p.lathe([(r, 0.0), (r * 0.8, r * 0.5), (0.0, r * 0.6)], "iron", 8, fore(x, y, z))


def prism(p, outline, y0, y1, paint, cut=0.0025):
    """A flat shape in the XZ plane (outline anticlockwise seen from the front), from y0 (behind) to y1 (the front)."""
    n = len(outline)
    cx = sum(q[0] for q in outline) / n
    cz = sum(q[1] for q in outline) / n
    s = 1.0 - cut / max(0.02, max(math.hypot(x - cx, z - cz) for x, z in outline))
    rings = [(1.0, y0), (1.0, y1 + cut), (s, y1)]
    v = [(cx + (x - cx) * k, y, cz + (z - cz) * k) for k, y in rings for x, z in outline]
    f = [(i * n + (k + 1) % n, i * n + k, (i + 1) * n + k, (i + 1) * n + (k + 1) % n) for i in range(2) for k in range(n)]
    f = [tuple(reversed(q)) for q in f]
    f += [tuple(reversed(range(n))), tuple(range(2 * n, 3 * n))]
    p.add(v, f, paint, False)


def station():
    p = Piece("station")
    # A plank down the trunk, its ends split, held by two iron straps right round.
    prism(p, [(-0.098, 1.000), (-0.040, 1.012), (0.020, 0.996), (0.097, 1.008), (0.101, 1.780), (0.030, 1.800), (-0.034, 1.784), (-0.100, 1.796)],
          FRONT + 0.034, FRONT, "plank", 0.004)
    for z in (1.045, 1.505):
        p.lathe([(0.134, z - 0.016), (0.138, z - 0.014), (0.138, z + 0.014), (0.134, z + 0.016)], "strap", 28, None, True, False)
        for sx in (-1, 1):
            p.slab((sx * 0.030, FRONT - 0.005, z - 0.016), (sx * 0.106, FRONT + 0.020, z + 0.016), "strap", 0.002)
            screw(p, sx * 0.082, FRONT - 0.004, z)
    # The plate: a copper disc with a rolled rim, on two nails.
    x, z = PLATE
    p.lathe([(0.118, 0.0), (0.122, 0.005), (0.120, 0.010), (0.112, 0.012), (0.107, 0.008), (0.0, 0.007)], "copper", 40, fore(x, FRONT, z))
    p.ring((x, FRONT - 0.010, z), (0, 1, 0), 0.1155, 0.0045, "copper_rim", 40, 8)
    for sx in (-1, 1):
        screw(p, x + sx * 0.094, FRONT - 0.007, z)
    # The gauge's case: half round, a deep lip, a flat foot.
    n = 22
    arc = [(CASE * math.cos(PI * k / n), PIVOT[1] + CASE * math.sin(PI * k / n)) for k in range(n + 1)]
    prism(p, arc + [(-CASE, PIVOT[1] - 0.040), (CASE, PIVOT[1] - 0.040)], FRONT + 0.004, FACE, "cast", 0.003)
    lip = [(CASE * math.cos(PI * k / n), FACE - 0.006, PIVOT[1] + CASE * math.sin(PI * k / n)) for k in range(n + 1)]
    lip = [(CASE, FACE - 0.006, PIVOT[1] - 0.036)] + lip + [(-CASE, FACE - 0.006, PIVOT[1] - 0.036)]
    p.tube(lip, [0.0085] * len(lip), "copper_rim", 8, 0.0, 1)
    p.tube([(-CASE, FACE - 0.006, PIVOT[1] - 0.038), (CASE, FACE - 0.006, PIVOT[1] - 0.038)], [0.0085] * 2, "copper_rim", 8, 0.0, 1)
    # Two hooks under it: the hammer's on the right, the tag's on the left, bare and bright from use.
    for sx in (-1, 1):
        x = sx * 0.062
        p.lathe([(0.013, 0.0), (0.013, 0.004), (0.0, 0.005)], "iron", 12, fore(x, FRONT, 1.128))
        p.tube([(x, FRONT, 1.128), (x, FRONT - 0.030, 1.126), (x, FRONT - 0.040, 1.136), (x, FRONT - 0.040, 1.150)], [0.0042] * 4, "wire", 8, 0.008, 3)
    return done(p)


STROKES = {
    1: [[(-0.018, 0.034), (0.004, 0.056), (0.004, -0.056)], [(-0.024, -0.056), (0.030, -0.056)]],
    2: [[(-0.034, 0.030), (-0.026, 0.050), (0.0, 0.058), (0.026, 0.050), (0.034, 0.028), (0.026, 0.004), (-0.036, -0.056), (0.038, -0.056)]],
    3: [[(-0.034, 0.042), (-0.014, 0.057), (0.014, 0.056), (0.031, 0.038), (0.024, 0.012), (-0.004, 0.002), (0.028, -0.008), (0.036, -0.032), (0.018, -0.054), (-0.012, -0.058), (-0.036, -0.042)]],
}


def digit(k):
    def make():
        p = Piece("digit_%d" % k)
        for line in STROKES[k]:
            for a, b in zip(line, line[1:]):
                dx, dz = b[0] - a[0], b[1] - a[1]
                n = math.hypot(dx, dz)
                ux, uz = dx / n, dz / n
                w, e = 0.0085, 0.006
                prism(p, [(a[0] - ux * e + uz * w, a[1] - uz * e - ux * w), (b[0] + ux * e + uz * w, b[1] + uz * e - ux * w),
                          (b[0] + ux * e - uz * w, b[1] + uz * e + ux * w), (a[0] - ux * e - uz * w, a[1] - uz * e + ux * w)], 0.0, -0.005, "black", 0.0015)
        return done(p)
    return make


def needle():
    p = Piece("needle")
    prism(p, [(-0.0065, -0.030), (0.0065, -0.030), (0.0050, 0.030), (0.0012, 0.128), (-0.0012, 0.128), (-0.0050, 0.030)], 0.0, -0.003, "black", 0.001)
    p.lathe([(0.015, 0.0), (0.015, 0.006), (0.010, 0.010), (0.0, 0.011)], "copper_rim", 18, fore(0, 0, 0))
    return done(p)


def pointer():
    """The drag pointer: the needle pushes it, and it stays: a red arm with a ring round its end."""
    p = Piece("pointer")
    prism(p, [(-0.0042, 0.0), (0.0042, 0.0), (0.0036, 0.104), (-0.0036, 0.104)], 0.0, -0.0025, "red", 0.001)
    p.ring((0, -0.0015, 0.117), (0, 1, 0), 0.0140, 0.0036, "red", 22, 7)
    return done(p)


def hammer():
    p = Piece("hammer")
    # Five links and the ring through the handle's end, the handle, the head across it.
    for k in range(5):
        a = (0, 1, 0) if k % 2 else (1, 0, 0)
        p.ring((0, 0, -0.008 - 0.0165 * k), a, 0.0082, 0.0023, "wire", 12, 6)
    p.ring((0, 0, -0.092), (0, 1, 0), 0.0100, 0.0026, "wire", 14, 6)
    p.lathe([(0.0, -0.290), (0.0085, -0.290), (0.0085, -0.210), (0.0115, -0.180), (0.0125, -0.130), (0.0095, -0.104), (0.0, -0.100)], "grip", 12)
    m = T(0, 0, -0.278) @ R(90, "Y")
    p.lathe([(0.0, -0.062), (0.0205, -0.062), (0.0235, -0.056), (0.0235, -0.036), (0.0165, -0.028), (0.0165, 0.026), (0.0225, 0.034), (0.0225, 0.058), (0.0195, 0.063), (0.0, 0.063)], "iron", 16, m)
    return done(p)


def tag():
    """The Company's: an enamel plate with cut corners on a wire, a red border and an arrow down."""
    p = Piece("tag")
    p.tube([(-0.020, 0, -0.052), (-0.010, 0, -0.012), (0.0, 0, 0.0), (0.010, 0, -0.012), (0.020, 0, -0.052)], [0.0022] * 5, "wire", 7, 0.010, 3)
    w, top, low, c = 0.062, -0.044, -0.214, 0.016
    prism(p, [(-w, low), (w, low), (w, top - c), (w - c, top), (-w + c, top), (-w, top - c)], 0.003, -0.003, "enamel", 0.0015)
    for a, b in (((-w + 0.007, low + 0.007), (w - 0.007, low + 0.015)), ((-w + 0.007, top - 0.034), (w - 0.007, top - 0.026)),
                 ((-w + 0.007, low + 0.015), (-w + 0.015, top - 0.034)), ((w - 0.015, low + 0.015), (w - 0.007, top - 0.034))):
        p.slab((a[0], -0.0045, a[1]), (b[0], -0.002, b[1]), "red", 0.0006)
    prism(p, [(-0.012, -0.090), (-0.012, -0.140), (-0.034, -0.140), (0.0, -0.186), (0.034, -0.140), (0.012, -0.140), (0.012, -0.090)], -0.002, -0.0055, "red", 0.001)
    return done(p)


def band():
    """A band of old paint on bark: ragged along both edges. Its radius is 0.125: the view fits it to the trunk."""
    p = Piece("band")
    rnd = random.Random("band")
    n = 30
    r = 0.127
    up = [0.036 + rnd.uniform(-0.009, 0.007) for _ in range(n)]
    lo = [-0.036 + rnd.uniform(-0.007, 0.011) for _ in range(n)]
    v, f = [], []
    for k in range(n):
        a = TAU * k / n
        for z in (lo[k], up[k]):
            v.append((r * math.cos(a), r * math.sin(a), z))
    for k in range(n):
        j = (k + 1) % n
        f.append((2 * k, 2 * j, 2 * j + 1, 2 * k + 1))
    p.add(v, f, "paint", False)
    return done(p)


def arrow():
    """A board cut to an arrow, painted: 0.30 tall, its tail at 0. Its number goes on its foot."""
    p = Piece("arrow")
    shape = [(-0.052, 0.0), (0.050, 0.004), (0.048, 0.158), (0.112, 0.156), (0.002, 0.302), (-0.110, 0.160), (-0.050, 0.158)]
    prism(p, shape, 0.012, -0.004, "plank", 0.003)
    inner = [(x * 0.86, 0.012 + z * 0.915) for x, z in shape]
    prism(p, inner, -0.003, -0.0065, "paint", 0.0015)
    screw(p, 0.0, -0.006, 0.205)
    screw(p, 0.0, -0.006, 0.020)
    return done(p)


def leaves():
    """Copper leaves, thick at the trunk's foot and thinner outward."""
    p = Piece("leaves")
    rnd = random.Random("copper")
    for k in range(170):
        far = 0.16 + 1.25 * rnd.random() ** 1.5
        a = rnd.uniform(0, TAU)
        x, y = far * math.cos(a), far * math.sin(a)
        z = 0.012 + rnd.uniform(0.0, 0.055) * max(0.0, 1.0 - far)
        s = rnd.uniform(0.045, 0.085)
        m = T(x, y, z) @ R(math.degrees(rnd.uniform(0, TAU)), "Z") @ R(rnd.uniform(-24, 24), "X") @ R(rnd.uniform(-20, 20), "Y")
        pts = [(0, -s, 0.0), (s * 0.55, -s * 0.2, 0.010), (s * 0.42, s * 0.5, 0.006), (0, s, 0.012), (-s * 0.42, s * 0.5, 0.006), (-s * 0.55, -s * 0.2, 0.010), (0, 0, -0.002)]
        v = [tuple(m @ Vector(q)) for q in pts]
        p.add(v, [(6, i, (i + 1) % 6) for i in range(6)], rnd.choice(["leaf_a", "leaf_a", "leaf_b", "leaf_c"]), False)
    return done(p)


PIECES = {"station": (station, 1024), "digit_1": (digit(1), 128), "digit_2": (digit(2), 128), "digit_3": (digit(3), 128), "needle": (needle, 128), "pointer": (pointer, 128),
          "hammer": (hammer, 256), "tag": (tag, 256), "band": (band, 256), "arrow": (arrow, 256), "leaves": (leaves, 512)}

if __name__ == "__main__":
    run(PIECES, OUT)
