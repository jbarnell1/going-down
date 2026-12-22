"""The Arboretum's small landmarks, its hiding places and its storage, modelled by hand from numbers: garden things nobody
has looked after for decades, damp, mossed over, still where they were put down.

Looks only. Each piece stands in the frame the game stands it in: its front looks along -Y (Godot +Z).
  - the landmarks (statue, fountain, sundial, sheds) round the middle of their solid;
  - the hides (shed, shed_roof, bench, log, under) round the spot a player crouches on;
  - the storage (potting, seeds, chest, bin and each one opened) round the middle of its footprint.
Out: godot/assets/props/garden/<name>.glb. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/garden/build_garden.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "props", "garden")
PI = math.pi
TAU = math.tau

MOSS = "#56652f"
UPRIGHT = (1.0, 1.0, 0.05)
ALONG = (0.05, 1.0, 1.0)

kit.PAINTS.update({
    "stone": ("#a5a399", 0.10, 0.45, "#c4c1b4", 0.55, {"moss": (MOSS, 0.35)}),
    "stone_old": ("#8d8b80", 0.12, 0.45, "#b3b0a3", 0.70, {"moss": (MOSS, 0.75)}),
    "carved": ("#b1aea2", 0.07, 0.25, "#c9c6ba", 0.35, {"moss": (MOSS, 0.12)}),
    "break": ("#c2beb0", 0.10, 0.0, "#c2beb0", 0.10),
    "wet": ("#4f5046", 0.16, 0.0, "#4f5046", 0.50, {"moss": (MOSS, 0.5)}),
    "bronze": ("#5f7f6c", 0.16, 0.45, "#8a6a3c", 0.25),
    "bronze_dark": ("#33463c", 0.12, 0.0, "#33463c", 0.20),
    "board": ("#806a51", 0.10, 0.35, "#a99878", 0.55, {"grain": ALONG, "moss": (MOSS, 0.30)}),
    "board_b": ("#6d5b47", 0.10, 0.35, "#a08f72", 0.55, {"grain": ALONG, "moss": (MOSS, 0.30)}),
    "door": ("#4f5c4c", 0.08, 0.60, "#8b7759", 0.50, {"grain": UPRIGHT}),
    "door_b": ("#5d4a38", 0.09, 0.40, "#957e60", 0.50, {"grain": UPRIGHT}),
    "post": ("#75614a", 0.10, 0.40, "#a39172", 0.50, {"grain": UPRIGHT, "moss": (MOSS, 0.25)}),
    "top": ("#8a7254", 0.12, 0.40, "#b3a07c", 0.40, {"grain": ALONG, "moss": (MOSS, 0.20)}),
    "skirt": ("#4a3e31", 0.10, 0.25, "#6a5844", 0.70, {"grain": UPRIGHT, "moss": (MOSS, 0.40)}),
    "deck": ("#665542", 0.12, 0.35, "#85735a", 0.50, {"grain": ALONG, "moss": (MOSS, 0.45)}),
    "inside": ("#4a3d30", 0.10, 0.0, "#4a3d30", 0.35, {"grain": ALONG}),
    "felt": ("#3d4140", 0.14, 0.40, "#5a5c57", 0.20, {"moss": (MOSS, 0.55)}),
    "iron": ("#454b46", 0.10, 0.60, "#7a5237", 0.30),
    "zinc": ("#83898a", 0.12, 0.45, "#6e4a33", 0.60),
    "zinc_dark": ("#3a3d3b", 0.10, 0.20, "#5a4032", 0.40),
    "pane": ("#171c1d", 0.25, 0.0, "#171c1d", 0.30),
    "dark": ("#141210", 0.10, 0.0, "#141210", 0.0),
    "terracotta": ("#a4613f", 0.10, 0.45, "#c98f6c", 0.45, {"moss": (MOSS, 0.20)}),
    "soil": ("#3a2d22", 0.25, 0.0, "#3a2d22", 0.0),
    "sack": ("#7d6f52", 0.14, 0.0, "#7d6f52", 0.60, {"grain": (1.0, 1.0, 0.25)}),
    "rope": ("#a18c62", 0.18, 0.0, "#a18c62", 0.40),
    "leaf": ("#7a4a24", 0.25, 0.0, "#7a4a24", 0.10),
    "leaf_b": ("#96652e", 0.25, 0.0, "#96652e", 0.10),
    "leaf_c": ("#54331f", 0.25, 0.0, "#54331f", 0.10),
    "bark": ("#6e553e", 0.16, 0.15, "#7a6248", 0.35, {"grain": ALONG, "moss": (MOSS, 0.75)}),
    "rot": ("#1f1812", 0.20, 0.0, "#1f1812", 0.30, {"grain": ALONG}),
    "ringwood": ("#a28659", 0.14, 0.0, "#a28659", 0.25),
    # (A player in the log has these edges a hand from their eyes, in their own near light: any paler and they burn out.)
    "torn": ("#33261a", 0.16, 0.0, "#33261a", 0.25),
    "fungus": ("#c39a5c", 0.12, 0.60, "#e0cfa2", 0.10),
    "packet": ("#c9bd98", 0.08, 0.0, "#c9bd98", 0.15),
    "packet_red": ("#9c4a38", 0.08, 0.0, "#9c4a38", 0.15),
    "ink": ("#4a463c", 0.05, 0.0, "#4a463c", 0.0),
    "brass": ("#a8843f", 0.10, 0.35, "#5f7f6c", 0.30),
    "glove": ("#8f7a4c", 0.12, 0.0, "#8f7a4c", 0.40),
    "steel": ("#7d8484", 0.12, 0.45, "#7a4a30", 0.30),
    "grip": ("#8b4b33", 0.08, 0.40, "#b8966a", 0.20),
})


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def S(x, y, z):
    return Matrix.Diagonal((x, y, z, 1.0))


def done(p):
    return finish(p, centre=False)


def smooth(a, b, v):
    t = min(1.0, max(0.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


# --- parts ----------------------------------------------------------------------------------------------------------


def ball(p, c, r, paint, xf=None, seg=14, rows=8):
    """An egg: r is a number or (rx, ry, rz)."""
    r = (r, r, r) if isinstance(r, (int, float)) else r
    prof = [(math.sin(PI * i / rows), -math.cos(PI * i / rows)) for i in range(rows + 1)]
    prof[0], prof[-1] = (0.0, -1.0), (0.0, 1.0)
    q = T(*c) @ S(*r)
    p.lathe(prof, paint, seg, (xf @ q) if xf else q)


def square(p, prof, paint, xf=None, r=0.012, n=2):
    """A square turned shape: (half width, height) from the bottom up, its corners a little rounded."""
    sections = []
    for half, z in prof:
        sections.append([(x, y, z) for x, y in rounded(half * 2, half * 2, r, n)])
    p.loft(sections, paint, False, True, xf)


def grid(p, nx, ny, at, paint, smooth_=True, xf=None):
    """A closed thin sheet: at(u, v, side) for u, v in 0..1, side 0 (its face) or 1 (its back)."""
    verts, faces = [], []
    ix = {}
    for side in (0, 1):
        for i in range(nx + 1):
            for j in range(ny + 1):
                ix[side, i, j] = len(verts)
                verts.append(at(i / nx, j / ny, side))
    for i in range(nx):
        for j in range(ny):
            faces.append((ix[0, i, j], ix[0, i + 1, j], ix[0, i + 1, j + 1], ix[0, i, j + 1]))
            faces.append((ix[1, i, j], ix[1, i, j + 1], ix[1, i + 1, j + 1], ix[1, i + 1, j]))
    for i in range(nx):
        faces.append((ix[0, i, 0], ix[1, i, 0], ix[1, i + 1, 0], ix[0, i + 1, 0]))
        faces.append((ix[0, i, ny], ix[0, i + 1, ny], ix[1, i + 1, ny], ix[1, i, ny]))
    for j in range(ny):
        faces.append((ix[0, 0, j], ix[0, 0, j + 1], ix[1, 0, j + 1], ix[1, 0, j]))
        faces.append((ix[0, nx, j], ix[1, nx, j], ix[1, nx, j + 1], ix[0, nx, j + 1]))
    p.add(verts, faces, paint, smooth_, xf)


def skin(p, rows, paints, smooth_=True, xf=None):
    """Closed rings joined in order into one skin, both ends shut; `paints` gives each step's paint (and the two lids').
    The points are shared between paints, so all its faces turn out together."""
    n = len(rows[0])
    first = p.add([v for row in rows for v in row], [], paints[0], smooth_, xf)

    def face(ids, paint, sm):
        f = p.bm.faces.new([first[i] for i in ids])
        f.material_index = p._mat(paint)
        f.smooth = sm
    face(list(reversed(range(n))), paints[0], False)
    for i in range(len(rows) - 1):
        for k in range(n):
            l = (k + 1) % n
            face((i * n + k, i * n + l, (i + 1) * n + l, (i + 1) * n + k), paints[i + 1], smooth_)
    face([(len(rows) - 1) * n + k for k in range(n)], paints[-1], False)


def fused(p, make, paint, voxel, keep=0.4, shape=None, soften=3, xf=None):
    """What make(q) puts together, grown into one skin the way a carver sees it: remeshed, softened, `shape` applied to
    every point (point, normal -> point), and thinned out to `keep` of its faces."""
    q = Piece("tmp")
    make(q)
    bmesh.ops.recalc_face_normals(q.bm, faces=q.bm.faces)
    me = bpy.data.meshes.new("tmp")
    q.bm.to_mesh(me)
    q.bm.free()
    ob = bpy.data.objects.new("tmp", me)
    bpy.context.scene.collection.objects.link(ob)

    def settle(kind, **kw):
        m = ob.modifiers.new("m", kind)
        for k, v in kw.items():
            setattr(m, k, v)
        dg = bpy.context.evaluated_depsgraph_get()
        new = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = new

    settle("REMESH", mode="VOXEL", voxel_size=voxel)
    settle("SMOOTH", factor=0.5, iterations=soften)
    if shape:
        moved = [shape(v.co.copy(), v.normal.copy()) for v in ob.data.vertices]
        for v, co in zip(ob.data.vertices, moved):
            v.co = co
        ob.data.update()
    settle("DECIMATE", ratio=keep)
    p.add([v.co.copy() for v in ob.data.vertices], [list(f.vertices) for f in ob.data.polygons], paint, True, xf)
    bpy.data.objects.remove(ob, do_unlink=True)


def leaves(p, spots, rnd):
    """Dead leaves lying at spots [(x, y, z, size)]: each a small closed fold, curled at its edge."""
    for x, y, z, s in spots:
        q = T(x, y, z) @ R(rnd.uniform(0, 360), "Z") @ R(rnd.uniform(-22, 22), "X") @ R(rnd.uniform(-16, 16), "Y")
        w, up = s * 0.46, s * 0.20
        v = [(-s, 0, 0.004), (0, -w, up), (s, 0, 0.002), (0, w, up * 0.8), (0, 0, 0.0), (0, 0, -0.004)]
        f = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)]
        p.add(v, f, rnd.choice(("leaf", "leaf_b", "leaf_c", "leaf")), False, q)


def pot(p, c, r, h, xf=None, soil=True, dead=False, paint="terracotta"):
    """A flower pot standing on c."""
    q = T(*c) @ (xf or Matrix())
    p.lathe([(0.0, 0.0), (r * 0.66, 0.0), (r * 0.92, h * 0.76), (r * 1.05, h * 0.76), (r * 1.08, h), (r * 0.94, h), (r * 0.86, h * 0.80), (r * 0.60, h * 0.10), (0.0, h * 0.10)], paint, 11, q)
    if soil:
        p.lathe([(0.0, h * 0.70), (r * 0.84, h * 0.70), (r * 0.84, h * 0.84), (r * 0.4, h * 0.88), (0.0, h * 0.86)], "soil", 9, q)
    if dead:
        rnd = random.Random("dead%.3f" % c[0])
        for k in range(3):
            a = rnd.uniform(0, TAU)
            e = (math.cos(a) * r * 0.9, math.sin(a) * r * 0.9)
            p.tube([(0, 0, h * 0.8), (e[0] * 0.3, e[1] * 0.3, h * 1.5), (e[0], e[1], h * (1.75 - 0.2 * k))], [0.005, 0.004, 0.002], "leaf_c", 5, 0.0, xf=q)


def boards(p, x0, x1, z0, z1, y, paints, n, seed, thick=0.018, lap=0.014, xf=None):
    """Weatherboards on a wall whose sheathing is at y, looking along -Y: each laps over the one below it."""
    rnd = random.Random(seed)
    h = (z1 - z0) / n
    for i in range(n):
        a, b = z0 + i * h, z0 + (i + 1) * h + (0.018 if i < n - 1 else 0.0)
        e = rnd.uniform(-0.003, 0.003)
        out = lap + thick
        v = [(x0, y - out + e, a), (x1, y - out - e, a), (x1, y - thick * 0.45, b), (x0, y - thick * 0.45, b),
             (x0, y, a), (x1, y, a), (x1, y, b), (x0, y, b)]
        f = [(0, 1, 2, 3), (5, 4, 7, 6), (4, 5, 1, 0), (3, 2, 6, 7), (4, 0, 3, 7), (1, 5, 6, 2)]
        p.add(v, f, paints[rnd.randrange(len(paints))], False, xf)


def strap(p, x, z, w, y, side, xf=None):
    """A strap hinge on a door face at y, from its hinge at x along `side`."""
    p.slab((x, y - 0.007, z - 0.017), (x + side * w, y, z + 0.017), "iron", 0.003, 1, xf)
    p.lathe([(0.013, -0.030), (0.013, 0.030)], "iron", 8, (xf or Matrix()) @ T(x, y - 0.006, z))
    for k in (0.25, 0.60, 0.92):
        q = (xf or Matrix()) @ T(x + side * w * k, y - 0.007, z) @ R(90, "X")
        p.lathe([(0.009, -0.001), (0.007, 0.004), (0.0, 0.005)], "iron", 6, q)


# --- the landmarks ----------------------------------------------------------------------------------------------------


def statue():
    """The fallen statue. The plinth kept its feet. The rest lies along the base in three pieces, on its back, one arm
    still held up with the hand open; the head has rolled off onto the grass and looks up."""
    p = Piece("statue")
    # The base: two courses, the upper set in.
    p.slab((-0.620, -0.320, 0.0), (0.620, 0.320, 0.105), "stone_old", 0.014, 2)
    p.slab((-0.585, -0.285, 0.100), (0.585, 0.285, 0.180), "stone_old", 0.012, 2)
    # The plinth.
    px = -0.335
    q = T(px, 0.0, 0.18)
    square(p, [(0.245, 0.0), (0.245, 0.055), (0.232, 0.070), (0.215, 0.090), (0.200, 0.105), (0.196, 0.120), (0.188, 0.640), (0.198, 0.655),
               (0.215, 0.672), (0.238, 0.690), (0.246, 0.700), (0.246, 0.745), (0.236, 0.758)], "stone", q)
    for turn in (0, 90, 180, 270):
        # A sunk panel on each face: the moulding round it.
        b = q @ R(turn, "Z")
        for x in (-0.128, 0.128):
            p.slab((x - 0.011, -0.2035, 0.180), (x + 0.011, -0.186, 0.590), "stone", 0.004, 1, b)
        for z in (0.180, 0.590):
            p.slab((-0.139, -0.2035, z - 0.011), (0.139, -0.186, z + 0.011), "stone", 0.004, 1, b)
    # A wreath on the front panel, with its ribbon.
    w = q @ T(0, -0.196, 0.400)
    for k in range(16):
        a = TAU * k / 16
        ball(p, (math.cos(a) * 0.076, -0.002, math.sin(a) * 0.076), (0.017, 0.012, 0.026), "carved", w @ T(0, 0, 0) @ T(math.cos(a) * 0.076, 0, math.sin(a) * 0.076) @ R(-math.degrees(a) + 28, "Y") @ T(-math.cos(a) * 0.076, 0, -math.sin(a) * 0.076), 7, 4)
    for s in (-1, 1):
        p.tube([(0, 0, -0.082), (s * 0.030, -0.006, -0.112), (s * 0.040, 0.0, -0.150)], [0.009, 0.008, 0.005], "carved", 6, 0.02, 3, xf=w)

    # The feet, on the plinth, and the hem that broke off above them.
    fz = 0.938

    def feet(m):
        for s, turn, y0 in ((-1, 8, 0.006), (1, -14, -0.012)):
            f = T(px + s * 0.052, y0, fz) @ R(turn, "Z")
            ball(m, (0, 0.035, 0.030), (0.030, 0.036, 0.034), "carved", f)
            ball(m, (0, -0.020, 0.024), (0.029, 0.050, 0.022), "carved", f)
            ball(m, (0, -0.060, 0.017), (0.034, 0.030, 0.016), "carved", f)
            m.tube([(0, 0.036, 0.030), (0, 0.060, 0.072)], [0.027, 0.024], "carved", 12, xf=f)
            for k in range(5):
                m_x = (k - 2) * 0.0135
                ball(m, (m_x, -0.090 + abs(k - (1 if s > 0 else 3)) * 0.0045, 0.012), (0.0072, 0.017, 0.010), "carved", f, 8, 5)

    fused(p, feet, "carved", 0.0045, 0.08, soften=2)
    hem_n = 36

    def hem_ring(z, r, amp, seed):
        out = []
        for k in range(hem_n):
            a = TAU * k / hem_n
            fold = 1 + amp * math.cos(9 * a + 0.8 * math.sin(2 * a + seed)) + amp * 0.5 * math.cos(5 * a + 1.3)
            out.append((px + math.cos(a) * r * 1.18 * fold, 0.082 + math.sin(a) * r * 0.78 * fold, z))
        return out
    rows = [hem_ring(fz + 0.002, 0.128, 0.13, 0.0), hem_ring(fz + 0.030, 0.122, 0.13, 0.2), hem_ring(fz + 0.075, 0.112, 0.11, 0.5)]
    jag = random.Random("hem")
    last = []
    for k, (x, y, z) in enumerate(hem_ring(0.0, 0.106, 0.10, 0.8)):
        a = TAU * k / hem_n
        last.append((x, y, fz + 0.120 + 0.055 * math.sin(a + 0.4) + 0.020 * math.sin(3 * a) + jag.uniform(-0.007, 0.007)))
    rows.append(last)
    cx, cy, cz = (sum(v[i] for v in last) / hem_n for i in range(3))
    rows.append([(cx + (x - cx) * 0.30, cy + (y - cy) * 0.30, cz + (z - cz) * 0.2 - 0.010) for x, y, z in last])
    skin(p, rows, ["carved", "carved", "carved", "carved", "break", "break"])

    # The figure's own frame: on its back, x from the feet to the head, z up out of the chest.
    top = 0.180
    lower = T(-0.055, -0.015, top + 0.092) @ R(-4, "Z")
    n = 44

    def robe(x, t):
        out = []
        for k in range(n):
            a = TAU * k / n
            amp = 0.10 * (1 - t) + 0.035
            fold = 1 + amp * math.cos(11 * a + 1.6 * math.sin(a) + 1.1 * t) + amp * 0.45 * math.cos(6 * a - 2.0 * t)
            ry, rz = 0.150 - 0.036 * t + 0.022 * math.sin(PI * t), 0.090 - 0.004 * t
            # The knees and the thighs under the cloth.
            knee = 0.020 * math.exp(-((t - 0.28) / 0.18) ** 2) * max(0.0, math.sin(a)) * (0.6 + 0.4 * math.cos(2 * a) ** 2)
            y, z = math.cos(a) * ry * fold, math.sin(a) * (rz * fold + knee)
            out.append((x + 0.012 * math.sin(3 * a + 1.0) * (1.0 if t in (0.0, 1.0) else 0.0), y, max(z, -0.090)))
        return out

    m = 9
    sect = [robe(0.330 * i / m, i / m) for i in range(m + 1)]
    def drawn_in(ring, by):
        mx, my, mz = (sum(v[i] for v in ring) / n for i in range(3))
        return [(mx + by, my + (y - my) * 0.35, mz + (z - mz) * 0.35) for x, y, z in ring]
    skin(p, [drawn_in(sect[0], 0.018)] + sect + [drawn_in(sect[-1], -0.016)], ["break", "break"] + ["carved"] * m + ["break", "break"], True, lower)

    chest = T(0.325, 0.020, top + 0.086) @ R(13, "Z") @ R(-7, "X")

    def torso(m):
        ball(m, (0.010, 0, -0.004), (0.060, 0.098, 0.070), "carved")
        ball(m, (0.090, 0, 0.000), (0.110, 0.108, 0.074), "carved")
        ball(m, (0.175, 0, -0.006), (0.075, 0.132, 0.062), "carved")
        for s in (-1, 1):
            ball(m, (0.128, s * 0.052, 0.048), (0.046, 0.046, 0.036), "carved")
            ball(m, (0.200, s * 0.126, -0.004), (0.043, 0.040, 0.042), "carved")
        m.tube([(0.205, 0, -0.004), (0.262, 0.004, 0.006)], [0.050, 0.036], "carved", 14)
        # Her left arm, across her.
        m.tube([(0.205, 0.128, -0.004), (0.080, 0.166, 0.010), (0.062, 0.120, 0.058), (0.072, 0.000, 0.092)], [0.037, 0.031, 0.027, 0.020], "carved", 12, 0.030, 4)
        ball(m, (0.076, -0.030, 0.092), (0.030, 0.036, 0.013), "carved")
        for k in range(4):
            m.tube([(0.056 + k * 0.014, -0.044, 0.094), (0.054 + k * 0.015, -0.092, 0.080 - 0.003 * k)], [0.0075, 0.0055], "carved", 8)

    def drape(co, no):
        # The gown's folds fall from both shoulders to the girdle.
        x, y, z = co
        if x > 0.215 or z < -0.05 or abs(y) > 0.112:
            return co
        deep = 0.0034 * smooth(0.215, 0.150, x) * (1 - smooth(0.0, 1.0, max(0.0, z - 0.075) / 0.02))
        return co + no * deep * math.sin(230 * (y + (0.18 - x) * 0.55 * (1 if y < 0 else -1)))

    fused(p, torso, "carved", 0.0060, 0.075, drape, 4, chest)
    # The girdle, and the two raw breaks: at the waist and at the neck.
    p.loft([[(x, math.cos(TAU * k / 32) * ry, math.sin(TAU * k / 32) * rz - 0.004) for k in range(32)] for x, ry, rz in
            ((0.008, 0.098, 0.070), (0.012, 0.106, 0.078), (0.030, 0.108, 0.080), (0.034, 0.100, 0.072))], "carved", True, True, chest)
    p.lathe([(0.0, 0.0), (0.030, 0.001), (0.0345, -0.004)], "break", 12, chest @ T(0.262, 0.004, 0.006) @ R(90, "Y") @ S(1, 1, 1))

    # Her right arm, up: bent a little at the elbow, the palm open to the painted sky.
    def arm(m):
        m.tube([(0, 0, -0.030), (-0.020, -0.040, 0.120), (0.022, -0.030, 0.262)], [0.043, 0.034, 0.0205], "carved", 14, 0.040, 5)
        ball(m, (0.026, -0.028, 0.292), (0.028, 0.014, 0.034), "carved")
        tips = [(-0.021, 0.372, 0.004), (-0.006, 0.388, 0.000), (0.011, 0.384, 0.002), (0.027, 0.366, 0.008)]
        for k, (dx, z, back) in enumerate(tips):
            m.tube([(0.024 + dx * 0.72, -0.028, 0.310), (0.026 + dx * 1.05, -0.030 + back, 0.310 + (z - 0.310) * 0.55), (0.027 + dx * 1.15, -0.046 - back, z)], [0.0085, 0.0075, 0.0052], "carved", 8)
        m.tube([(0.008, -0.030, 0.276), (-0.022, -0.046, 0.300), (-0.031, -0.060, 0.326)], [0.0095, 0.0085, 0.0058], "carved", 8)

    fused(p, arm, "carved", 0.0042, 0.10, None, 2, chest @ T(0.200, -0.128, 0.018) @ R(16, "X"))
    # Its sleeve, fallen back to the shoulder.
    sleeve = []
    for r, z in ((0.050, -0.020), (0.057, 0.020), (0.060, 0.050), (0.048, 0.054)):
        sleeve.append([(math.cos(TAU * k / 24) * r * (1 + 0.07 * math.cos(TAU * k / 4)), -0.010 - z * 0.3 + math.sin(TAU * k / 24) * r * (1 + 0.07 * math.sin(TAU * k / 6)), z + 0.012 * math.sin(TAU * k / 24)) for k in range(24)])
    p.loft(sleeve, "carved", True, True, chest @ T(0.200, -0.128, 0.018) @ R(16, "X"))

    # The head, on the grass in front of the base, on the back of its hair, looking up and out.
    def head(m):
        ball(m, (0, 0.006, 0.084), (0.060, 0.070, 0.064), "carved")          # skull
        ball(m, (0, -0.022, 0.052), (0.045, 0.044, 0.052), "carved")         # face
        ball(m, (0, -0.046, 0.016), (0.020, 0.017, 0.015), "carved")         # chin
        m.tube([(0, -0.066, 0.082), (0, -0.0755, 0.054)], [0.0048, 0.0078], "carved", 10)  # nose
        ball(m, (0, -0.0635, 0.0325), (0.0135, 0.0065, 0.0036), "carved")        # lips
        ball(m, (0, -0.0620, 0.0250), (0.0110, 0.0065, 0.0038), "carved")
        for s in (-1, 1):
            m.tube([(s * 0.007, -0.0615, 0.086), (s * 0.026, -0.0560, 0.0905), (s * 0.043, -0.036, 0.083)], [0.0045, 0.0048, 0.0035], "carved", 8)  # brow
            ball(m, (s * 0.021, -0.0545, 0.0715), (0.0115, 0.0065, 0.0066), "carved")  # a lid, shut
            ball(m, (s * 0.025, -0.0395, 0.049), (0.0165, 0.015, 0.0175), "carved")   # cheek
        ball(m, (0, 0.074, 0.098), (0.036, 0.034, 0.034), "carved")          # the knot of hair
        m.tube([(0, 0.010, 0.030), (0, 0.022, -0.026)], [0.035, 0.036], "carved", 14)     # neck

    def hair(co, no):
        x, y, z = co
        # Combed back from the brow in waves; the face is left smooth.
        line = 0.104 - 0.9 * max(0.0, abs(x) - 0.018) - 0.55 * (y + 0.05)
        if z > line and z > 0.012:
            a = math.atan2(x, z - 0.07)
            return co + no * (0.0045 + 0.0022 * math.sin(15 * a + 34 * y))
        # Eyes set in under the brow.
        for s in (-1, 1):
            d = ((x - s * 0.021) / 0.013) ** 2 + ((z - 0.0775) / 0.0055) ** 2
            if y < -0.03 and d < 4:
                co = co + Vector((0, 0.0050 * math.exp(-d), 0))
        if y < -0.03:
            co = co + Vector((0, 0.0035 * math.exp(-((z - 0.0265) / 0.0022) ** 2 - (x / 0.014) ** 2), 0))
        return co

    at = T(0.180, -0.340, 0.088) @ R(24, "Z") @ R(-58, "X") @ R(9, "Y") @ S(1.08, 1.08, 1.08) @ T(0, -0.004, -0.062)
    fused(p, head, "carved", 0.0030, 0.09, hair, 4, at)
    p.lathe([(0.0365, 0.0), (0.030, -0.004), (0.0, 0.004)], "break", 12, at @ T(0, 0.022, -0.027) @ R(180, "X") @ R(12, "X"))

    # What came off with it.
    rnd = random.Random("rubble")
    for k in range(13):
        s = rnd.uniform(0.014, 0.036)
        x, y = rnd.uniform(-0.05, 0.56), rnd.choice((-1, 1)) * rnd.uniform(0.19, 0.26)
        if abs(y) < 0.18 or (y < 0 and 0.05 < x < 0.32):
            y = abs(y)
        p.box((0, 0, 0), (s * 1.5, s, s * 0.9), rnd.choice(("break", "stone", "carved")), s * 0.24, 1, T(x, y, top + s * 0.35) @ R(rnd.uniform(0, 90), "Z") @ R(rnd.uniform(-25, 25), "X"))
    leaves(p, [(rnd.uniform(-0.05, 0.55), rnd.choice((-0.245, 0.235)) + rnd.uniform(-0.02, 0.02), top + 0.006, rnd.uniform(0.026, 0.040)) for _ in range(9)], rnd)
    return done(p)


def fountain():
    """The dry fountain: an eight-sided basin with a rolled rim, a turned stem, a shell-lobed bowl with a piece out of its
    lip, a stone pine cone on top. No water for years: leaves."""
    p = Piece("fountain")
    p.slab((-0.630, -0.630, 0.0), (0.630, 0.630, 0.055), "stone_old", 0.014, 2)
    p.slab((-0.612, -0.612, 0.050), (0.612, 0.612, 0.100), "stone_old", 0.012, 2)
    o = R(22.5, "Z")

    # Out and up, over the rim, down the inside and across its floor.
    prof = [(0.640, 0.095), (0.640, 0.140), (0.622, 0.158), (0.606, 0.172), (0.600, 0.190), (0.600, 0.400), (0.612, 0.420), (0.640, 0.436),
            (0.668, 0.452), (0.680, 0.468), (0.680, 0.500), (0.670, 0.516), (0.650, 0.524), (0.560, 0.524), (0.540, 0.514), (0.532, 0.496)]
    inside = [(0.528, 0.250), (0.515, 0.170), (0.470, 0.145), (0.200, 0.138), (0.050, 0.138)]
    skin(p, [[(math.cos(TAU * k / 8) * r, math.sin(TAU * k / 8) * r, z) for k in range(8)] for r, z in prof + inside],
         ["stone"] * len(prof) + ["wet"] * (len(inside) + 1), False, o)
    for k in range(8):
        # A pilaster at each corner, a sunk panel between.
        a = TAU * k / 8
        p.slab((-0.022, -0.026, 0.185), (0.012, 0.026, 0.408), "stone", 0.005, 1, o @ R(math.degrees(a), "Z") @ T(0.600, 0, 0))
        b = R(45 * k, "Z")
        inner = 0.600 * math.cos(PI / 8)
        for z in (0.222, 0.370):
            p.slab((inner - 0.010, -0.170, z - 0.010), (inner + 0.011, 0.170, z + 0.010), "stone", 0.004, 1, b)
        for y in (-0.170, 0.170):
            p.slab((inner - 0.010, y - 0.010, 0.212), (inner + 0.011, y + 0.010, 0.380), "stone", 0.004, 1, b)
        ball(p, (inner - 0.004, 0, 0.296), (0.018, 0.034, 0.034), "carved", b, 10, 6)
    # The stem.
    p.lathe([(0.190, 0.130), (0.190, 0.180), (0.172, 0.196), (0.150, 0.206), (0.146, 0.228), (0.100, 0.256), (0.074, 0.290), (0.070, 0.320), (0.088, 0.372),
             (0.112, 0.440), (0.118, 0.500), (0.104, 0.560), (0.074, 0.620), (0.058, 0.672), (0.056, 0.700), (0.074, 0.714), (0.080, 0.730), (0.070, 0.746), (0.062, 0.756)], "carved", 20)
    for k in range(10):
        # Leaves carved up the belly of it.
        a = TAU * k / 10
        ball(p, (0.098, 0, 0.440), (0.022, 0.026, 0.100), "carved", R(math.degrees(a), "Z") @ T(0, 0, 0) @ R(4, "Y"), 8, 6)
    # The bowl: twelve lobes; a piece is out of the lip at one side.
    n = 48

    def lobe(r, z, k, deep, bite=1.0):
        a = TAU * k / n
        f = 1 + deep * abs(math.sin(6 * a))
        d = (a - 5.35 + PI) % TAU - PI
        gone = bite * math.exp(-(abs(d) / 0.20) ** 4) * (1 + 0.25 * math.sin(40 * a))
        return (math.cos(a) * r * f * (1 - 0.20 * gone * smooth(0.22, 0.36, r)), math.sin(a) * r * f * (1 - 0.20 * gone * smooth(0.22, 0.36, r)), z - 0.030 * gone * smooth(0.22, 0.36, r))
    prof = [(0.066, 0.752, 0.0), (0.110, 0.770, 0.02), (0.190, 0.806, 0.05), (0.280, 0.864, 0.07), (0.340, 0.924, 0.08), (0.362, 0.964, 0.08), (0.360, 0.976, 0.08), (0.340, 0.974, 0.08)]
    dish = [(0.318, 0.944, 0.07), (0.250, 0.896, 0.05), (0.130, 0.862, 0.02), (0.045, 0.858, 0.0)]
    skin(p, [[lobe(r, z, k, d) for k in range(n)] for r, z, d in prof + dish], ["stone"] * len(prof) + ["wet"] * (len(dish) + 1))
    # The finial: a cone in its cup.
    p.lathe([(0.058, 0.850), (0.044, 0.900), (0.036, 0.950), (0.050, 0.972), (0.060, 0.990), (0.048, 1.004)], "carved", 16)
    rows, seg = 14, 24
    verts, faces = [], []
    for i in range(rows + 1):
        t = i / rows
        r0 = 0.058 * math.sin(PI * (0.16 + 0.84 * t)) ** 0.8 if t < 1 else 0.001
        for k in range(seg):
            a = TAU * k / seg
            r = r0 * (1 + 0.17 * abs(math.cos(4 * a + 9 * t)) * abs(math.cos(4 * a - 9 * t)))
            verts.append((math.cos(a) * r, math.sin(a) * r, 0.996 + 0.185 * t))
    for i in range(rows):
        for k in range(seg):
            l = (k + 1) % seg
            faces.append((i * seg + k, i * seg + l, (i + 1) * seg + l, (i + 1) * seg + k))
    faces.append(tuple(rows * seg + k for k in range(seg)))
    faces.append(tuple(reversed(range(seg))))
    p.add(verts, faces, "carved", True)
    # Leaves: drifted against the lee side, a few in the bowl; the piece of the lip lies among them.
    rnd = random.Random("fountain")
    spots = []
    for k in range(64):
        a = rnd.gauss(2.3, 0.9) if k < 44 else rnd.uniform(0, TAU)
        d = min(0.455, 0.30 + abs(rnd.gauss(0.10, 0.07))) if k < 44 else rnd.uniform(0.24, 0.44)
        spots.append((math.cos(a) * d, math.sin(a) * d, 0.150 + max(0.0, d - 0.36) * 0.34 + 0.010 * rnd.random(), rnd.uniform(0.028, 0.046)))
    leaves(p, spots, rnd)
    leaves(p, [(math.cos(a) * 0.17, math.sin(a) * 0.17, 0.892, 0.030) for a in (0.4, 1.1, 1.5, 3.6)], rnd)
    p.box((0, 0, 0), (0.115, 0.052, 0.030), "break", 0.008, 1, T(0.255, -0.275, 0.168) @ R(38, "Z") @ R(14, "Y"))
    return done(p)


def sundial():
    """The sundial: a turned pillar on two worn steps, a green bronze plate with raised hours, the blade that throws the
    shadow. Under a painted sky it has never told anybody anything."""
    p = Piece("sundial")
    p.slab((-0.420, -0.420, 0.0), (0.420, 0.420, 0.120), "stone_old", 0.018, 2)
    p.slab((-0.300, -0.300, 0.115), (0.300, 0.300, 0.235), "stone_old", 0.018, 2)
    square(p, [(0.190, 0.230), (0.190, 0.275), (0.176, 0.292), (0.156, 0.302)], "stone", None, 0.012, 2)
    # A fluted baluster.
    prof = [(0.150, 0.300), (0.154, 0.318), (0.140, 0.334), (0.112, 0.346), (0.100, 0.372), (0.104, 0.420), (0.124, 0.490), (0.132, 0.550),
            (0.122, 0.620), (0.098, 0.700), (0.080, 0.770), (0.076, 0.810), (0.092, 0.826), (0.096, 0.842), (0.084, 0.856), (0.104, 0.880), (0.150, 0.904), (0.176, 0.918), (0.180, 0.948), (0.170, 0.958)]
    n = 36
    rows = []
    for r, z in prof:
        cut = 0.09 * smooth(0.37, 0.42, z) * (1 - smooth(0.70, 0.78, z))
        rows.append([(math.cos(TAU * k / n) * r * (1 - cut * (0.5 + 0.5 * math.cos(12 * TAU * k / n))), math.sin(TAU * k / n) * r * (1 - cut * (0.5 + 0.5 * math.cos(12 * TAU * k / n))), z) for k in range(n)])
    p.loft(rows, "stone", True, True)
    # The plate.
    p.lathe([(0.0, 0.950), (0.262, 0.950), (0.272, 0.958), (0.272, 0.978), (0.262, 0.986), (0.0, 0.986)], "bronze", 32, None, False)
    p.ring((0, 0, 0.986), (0, 0, 1), 0.250, 0.0065, "bronze", 32, 4, 0.8)
    p.ring((0, 0, 0.986), (0, 0, 1), 0.176, 0.0050, "bronze", 28, 4, 0.8)
    for k in range(24):
        a = TAU * k / 24
        long_ = k % 2 == 0
        q = R(math.degrees(a), "Z")
        w = 0.0075 if long_ else 0.0045
        p.slab((0.186 if long_ else 0.212, -w, 0.980), (0.240, w, 0.9925), "bronze_dark", 0.002, 1, q)
    for k in range(8):
        q = R(45 * k, "Z")
        r1 = 0.115 if k % 2 == 0 else 0.070
        p.add([(0.020, 0, 0.9900), (0.040, -0.016, 0.9860), (r1, 0, 0.9875), (0.040, 0.016, 0.9860), (0.05, 0, 0.9780)],
              [(0, 1, 2), (0, 2, 3), (1, 0, 4), (2, 1, 4), (3, 2, 4), (0, 3, 4)], "bronze_dark", False, q)
    # The gnomon: its slope runs up to the south; an open scroll under it holds it up. (The game's north is +Y here.)
    t = 0.0055
    edge = [(0.205, 0.986), (0.160, 0.986), (-0.030, 1.150), (-0.060, 1.196), (-0.085, 1.196), (-0.074, 1.150), (-0.064, 0.986), (-0.090, 0.986), (-0.098, 1.150), (-0.104, 1.212), (-0.060, 1.222)]
    v = [(x, y, z) for x in (-t, t) for y, z in edge]
    m = len(edge)
    faces = [tuple(range(m)), tuple(reversed(range(m, 2 * m)))] + [(k, k + m, (k + 1) % m + m, (k + 1) % m) for k in range(m)]
    p.add(v, faces, "bronze")
    p.ring((0, -0.018, 1.064), (1, 0, 0), 0.034, 0.0065, "bronze", 22, 6)
    p.ring((0, 0.052, 1.030), (1, 0, 0), 0.022, 0.0055, "bronze", 18, 6)
    rnd = random.Random("dial")
    leaves(p, [(rnd.uniform(-0.38, 0.38), s * rnd.uniform(0.33, 0.38), 0.126, 0.036) for s in (-1, 1, 1, -1, 1)] + [(0.07, 0.10, 0.996, 0.034)], rnd)
    return done(p)


ROW = ((-0.5, 2.08, 0.34, ("board", "board_b")), (0.5, 2.16, 0.30, ("board_b", "board_b", "board")))


def sheds():
    """The shed row: two sheds built against each other by two different people. One door is boarded over, the other
    padlocked; felt roofs going green."""
    p = Piece("sheds")
    for n, (mx, wall, rise, paints) in enumerate(ROW):
        s = -1 if mx < 0 else 1
        x0, x1 = mx - 0.5, mx + 0.5
        # The outer wall stands in by the depth of its boards; the wall between the two is nobody's.
        out0, out1 = (x0 + 0.030, x1) if s < 0 else (x0, x1 - 0.030)
        p.slab((out0, -0.965, 0.0), (out1, 0.965, wall), "inside")
        rows = 13
        for turn in (0, 180):
            boards(p, *(((x0 + 0.012, x1 - 0.004) if s < 0 else (x0 + 0.004, x1 - 0.012)) if turn == 0 else ((-x1 + 0.004, -x0 - 0.012) if s < 0 else (-x1 + 0.012, -x0 - 0.004))), 0.03, wall, -0.965, paints, rows, "f%d%d" % (n, turn), xf=R(turn, "Z"))
            # The gable: boards up to the ridge, each cut to the slope.
            q = R(turn, "Z")
            c = mx if turn == 0 else -mx
            for i in range(4):
                a, b = wall + rise * i / 4, wall + rise * (i + 1) / 4 + (0.014 if i < 3 else 0.0)
                wa, wb = 0.5 * (1 - i / 4), 0.5 * (1 - min(1.0, (i + 1) / 4 + (0.04 if i < 3 else 0.0)))
                yo = -0.965 - 0.028
                yi = -0.965 - 0.008
                p.add([(c - wa, yo, a), (c + wa, yo, a), (c + wb, yi, b), (c - wb, yi, b), (c - wa, -0.94, a), (c + wa, -0.94, a), (c + wb, -0.94, b), (c - wb, -0.94, b)],
                      [(0, 1, 2, 3), (5, 4, 7, 6), (4, 5, 1, 0), (3, 2, 6, 7), (4, 0, 3, 7), (1, 5, 6, 2)], paints[i % len(paints)], False, q)
        # Turned so that -Y looks out of this shed's own outer side.
        side = R(90 * s, "Z")
        boards(p, -0.965, 0.965, 0.03, wall, -0.970, paints, rows, "s%d" % n, xf=side)
        for y in (-0.985, 0.985):
            p.slab((s * 0.955, y - 0.024, 0.0), (s * 1.012, y + 0.024, wall), "post", 0.004)
        # The roof: two felted slopes; the inner ones meet over the wall between the sheds.
        ridge = wall + rise
        for d in (-1, 1):
            reach = 0.004 if d == -s else 0.115
            low = ridge - (0.5 + reach) * rise / 0.5
            a, b = (mx, ridge + 0.030), (mx + d * (0.5 + reach), low + 0.030)
            nz = 0.034
            for y0, y1, lift in ((-1.115, -0.350, 0.006), (-0.390, 0.400, 0.0), (0.360, 1.115, 0.006)):
                v = [(a[0], y0, a[1] + lift), (b[0], y0, b[1] + lift), (b[0], y1, b[1] + lift), (a[0], y1, a[1] + lift)]
                v += [(x, y, z - nz) for x, y, z in v]
                p.add(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "felt")
            for y in (-0.72, 0.0, 0.70):
                # Battens nailed down over the laps.
                e = 0.94
                p.tube([(mx + d * 0.05, y, ridge + 0.044 - 0.05 * rise / 0.5), (mx + d * (0.5 + reach) * e, y, ridge + 0.044 - (0.5 + reach) * e * rise / 0.5)], 0.012, "post", 5)
            for y in (-1.108, 1.108):
                # Bargeboards.
                v = [(a[0], y - 0.012, a[1] - 0.030), (b[0], y - 0.012, b[1] - 0.030), (b[0], y - 0.012, b[1] - 0.115), (a[0], y - 0.012, a[1] - 0.130)]
                v += [(x, yy + 0.024, z) for x, yy, z in v]
                p.add(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "post")
        p.tube([(mx, -1.118, ridge + 0.036), (mx, 1.118, ridge + 0.036)], 0.026, "felt", 8)
        # The door in its frame.
        y = -0.995
        paint = "door" if s < 0 else "door_b"
        for x in (mx - 0.350, mx + 0.350):
            p.slab((x - 0.032, y - 0.030, 0.0), (x + 0.032, y + 0.034, 1.820), "post", 0.005)
        p.slab((mx - 0.400, y - 0.036, 1.800), (mx + 0.400, y + 0.034, 1.872), "post", 0.005)
        for i in range(5):
            x = mx - 0.316 + 0.632 * (i + 0.5) / 5
            p.slab((x - 0.0605, y - 0.010 - 0.003 * (i % 2), 0.050 + 0.008 * ((i * 7) % 3)), (x + 0.0605, y + 0.030, 1.792), paint, 0.006)
        for z in (0.300, 1.500):
            strap(p, mx - s * 0.300, z, 0.420, y - 0.013, s)
        if s < 0:
            for tilt, z in ((28, 0.98), (-22, 1.06)):
                p.box((0, 0, 0), (0.860, 0.022, 0.110), "board", 0.004, 1, T(mx, y - 0.046 - (0.023 if tilt < 0 else 0.0), z) @ R(tilt, "Y"))
                for e in (-0.36, 0.36):
                    p.lathe([(0.010, 0.0), (0.008, 0.005), (0.0, 0.006)], "iron", 6, T(mx, y - 0.057 - (0.023 if tilt < 0 else 0.0), z) @ R(tilt, "Y") @ T(e, 0, 0.012) @ R(90, "X"))
        else:
            hx = mx - 0.300
            p.slab((hx - 0.075, y - 0.040, 1.015), (hx + 0.100, y - 0.028, 1.055), "iron", 0.003)
            p.tube([(hx - 0.022, y - 0.056, 0.990), (hx - 0.022, y - 0.056, 1.045), (hx + 0.022, y - 0.056, 1.045), (hx + 0.022, y - 0.056, 0.990)], 0.0065, "steel", 7, 0.02, 4)
            p.box((hx, y - 0.056, 0.958), (0.074, 0.032, 0.070), "brass", 0.008, 2)
            p.lathe([(0.008, 0.0), (0.008, 0.002)], "dark", 8, T(hx, y - 0.072, 0.956) @ R(90, "X"))
        # A small window high on the outer side, towards the front, clear of a shed standing against that side.
        q = side @ T(-0.700 * s, -1.0, 1.330)
        p.slab((-0.215, -0.012, -0.195), (0.215, 0.010, 0.195), "post", 0.004, 1, q)
        for x in (-0.095, 0.095):
            for z in (-0.082, 0.082):
                p.slab((x - 0.082, -0.0145, z - 0.069), (x + 0.082, -0.006, z + 0.069), "pane", 0.0, 1, q)
        for c, e in (((0, 0.0), (0.024, 0.40)), ((0, 0.0), (0.40, 0.024))):
            p.box((c[0], -0.016, c[1]), (e[0], 0.022, e[1]), "post", 0.004, 1, q)
        p.box((0, -0.028, -0.208), (0.480, 0.060, 0.026), "post", 0.005, 1, q)
    # Between the doors: a spade that was going to be put away, and a coil of hose on its peg.
    foot, head = Vector((0.030, -1.128, 0.010)), Vector((-0.045, -1.036, 1.120))
    up = (head - foot).normalized()
    p.tube([foot + up * 0.25, head], 0.0165, "ringwood", 8)
    p.tube([head + Vector((-0.062, 0, 0)), head + Vector((0.062, 0, 0))], 0.0155, "ringwood", 8)
    b = Matrix.Translation(foot) @ Vector((0, 0, 1)).rotation_difference(up).to_matrix().to_4x4()
    grid(p, 6, 5, lambda u, v, side_: ((u - 0.5) * (0.175 - 0.030 * (1 - v) ** 3), -0.018 * (1 - (2 * u - 1) ** 2) + (0.006 if side_ else 0.0), 0.290 * v), "steel", True, b)
    return done(p)


# --- the hides --------------------------------------------------------------------------------------------------------


def shed():
    """The garden shed you can get into: weatherboards on a frame, a plank door in two leaves standing ajar. Its inside
    is the inside spot's: nothing in it comes nearer the middle than the frame."""
    p = Piece("shed")
    hw, hd, top = 0.450, 0.290, 1.900
    t = 0.030
    # The lining (what is seen from inside), then the boards outside it.
    p.slab((-hw + 0.022, hd - 0.030, 0.0), (hw - 0.022, hd - 0.014, top), "inside")
    for s in (-1, 1):
        p.slab((s * (hw - 0.036), -hd, 0.0), (s * (hw - 0.022), hd - 0.022, top), "inside")
        boards(p, -hd + 0.004, hd - 0.014, 0.03, top, -(hw - 0.022), ("board", "board_b"), 12, "h%d" % s, 0.010, 0.012, Matrix.Rotation(s * PI / 2, 4, "Z"))
        for y in (-hd + 0.012, hd - 0.026):
            p.slab((s * (hw - 0.034), y - 0.022, 0.0), (s * (hw + 0.006), y + 0.022, top), "post", 0.004)
        # The frame's rails, inside.
        for z in (0.62, 1.24):
            p.slab((s * (hw - 0.060), -hd + 0.03, z - 0.022), (s * (hw - 0.034), hd - 0.03, z + 0.022), "inside", 0.003)
    boards(p, -hw + 0.02, hw - 0.02, 0.03, top, -(hd - 0.014), ("board", "board_b"), 12, "hb", 0.006, 0.007, R(180, "Z"))
    for z in (0.62, 1.24):
        p.slab((-hw + 0.06, hd - 0.052, z - 0.022), (hw - 0.06, hd - 0.028, z + 0.022), "inside", 0.003)
    p.slab((-hw + 0.02, -hd, 0.0), (hw - 0.02, hd - 0.02, t), "inside")
    p.slab((-hw + 0.02, -hd - 0.004, top - t), (hw - 0.02, hd - 0.02, top), "inside")
    # Over the door, and its sill.
    p.slab((-hw + 0.012, -hd - 0.022, 1.775), (hw - 0.012, -hd + 0.010, top), "post", 0.004)
    p.slab((-hw + 0.012, -hd - 0.030, 0.0), (hw - 0.012, -hd + 0.010, 0.052), "post", 0.004)
    # Two leaves, hinged at the outer posts, each swung out a little: what is between them is the way out and the view.
    for s in (-1, 1):
        q = T(s * 0.432, -hd - 0.010, 0) @ Matrix.Rotation(s * math.radians(14), 4, "Z")
        w = 0.390
        for i in range(3):
            a = w * i / 3
            p.slab((-s * a, -0.018 - 0.002 * (i % 2), 0.066 + 0.010 * ((i * 5 + (1 if s > 0 else 0)) % 3)), (-s * (a + w / 3 - 0.003), 0.004, 1.768), "door", 0.005, 1, q)
        for z in (0.30, 1.52):
            p.slab((-s * 0.012, 0.004, z - 0.050), (-s * (w - 0.012), 0.024, z + 0.050), "door", 0.004, 1, q)
            strap(p, -s * 0.004, z, w * 0.72, -0.020, -s, q)
        if s > 0:
            p.tube([(-w + 0.040, -0.018, 0.930), (-w + 0.040, -0.052, 0.930), (-w + 0.040, -0.052, 1.050), (-w + 0.040, -0.018, 1.050)], 0.008, "iron", 7, 0.02, 3, xf=q)
        else:
            p.slab((w - 0.075, -0.030, 0.985), (w - 0.012, -0.016, 1.012), "iron", 0.003, 1, q)
    return done(p)


def shed_roof():
    """The hide shed's roof: felt over boards, a ridge, both eaves out over the wall."""
    p = Piece("shed_roof")
    low, ridge, half, eave = 1.968, 2.170, 0.540, 0.390
    for d in (-1, 1):
        for x0, x1, lift in ((-half, 0.030, 0.006), (-0.010, half, 0.0)):
            v = [(x0, 0, ridge + lift), (x1, 0, ridge + lift), (x1, d * eave, low + lift), (x0, d * eave, low + lift)]
            v += [(x, y, z - 0.026) for x, y, z in v]
            p.add(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "felt")
        for x in (-half + 0.010, half - 0.010):
            v = [(x - 0.010, 0, ridge - 0.020), (x + 0.010, 0, ridge - 0.020), (x + 0.010, d * eave, low - 0.020), (x - 0.010, d * eave, low - 0.020)]
            v += [(a, b, z - 0.070) for a, b, z in v]
            p.add(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "post")
        for x in (-0.30, 0.24):
            p.tube([(x, d * 0.05, ridge + 0.010 - 0.05 * (ridge - low) / eave), (x, d * eave * 0.94, ridge + 0.010 - 0.94 * (ridge - low))], 0.010, "post", 5)
    p.tube([(-half - 0.004, 0, ridge + 0.004), (half + 0.004, 0, ridge + 0.004)], 0.020, "felt", 8)
    # The gables under it.
    for s in (-1, 1):
        x = s * 0.446
        v = [(x - 0.010, -0.300, 1.880), (x - 0.010, 0.300, 1.880), (x - 0.010, 0.0, 2.130), (x + 0.010, -0.300, 1.880), (x + 0.010, 0.300, 1.880), (x + 0.010, 0.0, 2.130)]
        p.add(v, [(0, 2, 1), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], "board")
    return done(p)


def bench():
    """The potting bench: planks on trestles against the glasshouse, sacking nailed along its front to keep the light off
    whatever is under there. The sacking stops short of the ground."""
    p = Piece("bench")
    hw, f, b = 0.900, -0.300, 0.295
    for i in range(4):
        y0 = f + (b - f) * i / 4
        p.slab((-hw + 0.006 * (i % 2), y0 + 0.002, 0.780), (hw - 0.008 * ((i + 1) % 2), y0 + (b - f) / 4 - 0.002, 0.822 + 0.003 * (i % 2)), "top", 0.006)
    p.slab((-hw + 0.012, f + 0.012, 0.768), (hw - 0.012, b - 0.012, 0.784), "inside")
    p.slab((-hw + 0.02, b - 0.024, 0.815), (hw - 0.02, b - 0.002, 0.945), "board", 0.005)
    for s in (-1, 1):
        x = s * 0.842
        # Closed ends: two posts, boards between them.
        for y in (f + 0.045, b - 0.040):
            p.slab((x - 0.034, y - 0.034, 0.0), (x + 0.034, y + 0.034, 0.780), "post", 0.006)
        for i in range(4):
            z = 0.040 + i * 0.185
            p.slab((x - 0.012, f + 0.07, z), (x + 0.012, b - 0.07, z + 0.178), "board_b" if i % 2 else "board", 0.004)
        p.slab((s * (hw - 0.004), f + 0.03, 0.815), (s * (hw - 0.026), b - 0.03, 0.880), "board", 0.005)
    p.slab((-0.80, f + 0.030, 0.690), (0.80, f + 0.052, 0.782), "post", 0.004)

    # The sacking: three widths, hung in folds from tacks, its hem frayed.
    def sack(u, v, side):
        x = -0.822 + 1.644 * u
        hang = v
        tack = abs(math.sin(PI * u * 9))
        y = f + 0.010 + hang * (0.016 * math.sin(TAU * u * 11 + 0.8) + 0.009 * math.sin(TAU * u * 23 + 2.0)) + (0.0045 if side else 0.0)
        z = 0.762 - 0.016 * tack * (1 - hang) - hang * (0.348 - 0.010 * math.sin(TAU * u * 4.3) - 0.007 * math.sin(TAU * u * 31))
        return (x, y, z)
    grid(p, 60, 3, sack, "sack")
    for k in range(10):
        p.lathe([(0.010, 0.0), (0.008, 0.004), (0.0, 0.005)], "iron", 6, T(-0.822 + 1.644 * k / 9, f + 0.010, 0.755) @ R(90, "X"))
    # What was being potted.
    pot(p, (-0.660, 0.090, 0.825), 0.072, 0.135, None, True, True)
    pot(p, (-0.500, 0.130, 0.825), 0.060, 0.110)
    pot(p, (-0.545, -0.060, 0.825), 0.050, 0.092, None, True, True)
    lying = T(0, 0, 0.060) @ R(24, "Z") @ R(86, "X")
    for k in range(3):
        pot(p, (-0.170, 0.150, 0.825), 0.060, 0.112, lying @ T(0, 0, -0.030 * k), k == 2 and False)
    p.slab((0.020, -0.130, 0.824), (0.400, 0.110, 0.836), "inside")
    for a, c in (((0.020, -0.130), (0.034, 0.110)), ((0.386, -0.130), (0.400, 0.110)), ((0.020, -0.130), (0.400, -0.116)), ((0.020, 0.096), (0.400, 0.110))):
        p.slab((a[0], a[1], 0.826), (c[0], c[1], 0.880), "board", 0.003)
    p.slab((0.032, -0.118, 0.834), (0.388, 0.098, 0.864), "soil")
    rnd = random.Random("tray")
    for i in range(5):
        for j in range(3):
            if rnd.random() < 0.75:
                x, y = 0.070 + i * 0.070, -0.075 + j * 0.070
                p.tube([(x, y, 0.860), (x + rnd.uniform(-0.01, 0.01), y, 0.885), (x + rnd.uniform(-0.030, 0.030), y + rnd.uniform(-0.02, 0.02), 0.893)], [0.0032, 0.0028, 0.0018], "leaf_b", 4)
    # The watering can.
    c = T(0.640, 0.060, 0.823) @ R(-16, "Z")
    p.lathe([(0.0, 0.0), (0.088, 0.0), (0.090, 0.010), (0.082, 0.150), (0.086, 0.156), (0.080, 0.160), (0.074, 0.120), (0.0, 0.118)], "zinc", 20, c)
    p.tube([(-0.070, 0, 0.035), (-0.150, 0, 0.100), (-0.205, 0, 0.185)], [0.020, 0.015, 0.012], "zinc", 10, 0.05, 4, xf=c)
    p.lathe([(0.013, 0.0), (0.034, 0.030), (0.034, 0.036), (0.0, 0.040)], "zinc", 14, c @ T(-0.202, 0, 0.180) @ R(-48, "Y"))
    p.tube([(0.070, 0, 0.140), (0.080, 0, 0.215), (-0.020, 0, 0.230), (-0.062, 0, 0.150)], 0.0085, "zinc", 8, 0.05, 5, xf=c)
    p.tube([(0.084, 0, 0.120), (0.135, 0, 0.105), (0.120, 0, 0.030), (0.086, 0, 0.026)], 0.0075, "zinc", 7, 0.03, 4, xf=c)
    # A trowel.
    q = T(0.500, -0.160, 0.832) @ R(63, "Z")
    p.tube([(0.0, 0, 0.012), (0.100, 0, 0.014)], [0.012, 0.013], "grip", 8, xf=q)
    p.tube([(0.100, 0, 0.014), (0.140, 0, 0.018), (0.165, 0, 0.008)], 0.005, "steel", 6, xf=q)
    grid(p, 4, 5, lambda u, v, s_: (0.160 + 0.130 * v, (u - 0.5) * 0.062 * (1 - v ** 3 * 0.92), 0.004 + 0.012 * (2 * u - 1) ** 2 + (0.003 if s_ == 0 else 0.0)), "steel", True, q)
    return done(p)


def log():
    """The hollow log: bark, a rotten heart, both ends open and one long split down the side you look out of."""
    p = Piece("log")
    cz, half = 0.262, 0.800
    nx, na = 22, 24

    def wob(x, a):
        ridges = 0.0105 * math.sin(8 * a + 5.0 * math.sin(2.2 * x + 1.0)) + 0.0060 * math.sin(5 * a - 4.0 * x) * math.sin(13 * x + 3 * a)
        knot = 0.030 * math.exp(-(((x + 0.33) / 0.09) ** 2 + ((a - 2.15) / 0.34) ** 2))
        return ridges + knot

    def gap(x, side):
        # How far (radians) the split's edge stands from straight out in front, above and below the eye.
        shut = smooth(0.80, 0.56, abs(x + 0.03))
        return 0.004 + shut * ((0.47 if side > 0 else 0.44) + 0.055 * math.sin(17 * x + side) + 0.030 * math.sin(31 * x + 2 * side))

    def point(i, j, inner):
        x = -half + 2 * half * i / nx
        a0, a1 = gap(x, 1), TAU - gap(x, -1)
        a = a0 + (a1 - a0) * j / na
        end = 0.030 * math.sin(3 * a + 1.0) + 0.018 * math.sin(7 * a) + 0.010 * math.sin(16 * a)
        xx = x + end * smooth(half - 0.16, half, abs(x))
        r = 0.232 + 0.010 * math.sin(3.0 * x) + 0.016 * x * x
        if inner:
            r -= 0.040 + 0.006 * math.sin(9 * x + 4 * a)
        else:
            r += wob(x, a)
            edge = min(j, na - j)
            r -= 0.006 if edge == 0 else 0.0
        # a = 0 looks out of the front (-Y); up is +Z.
        y, z = -math.cos(a) * r * 1.02, math.sin(a) * r
        return (xx, y, max(0.004 if not inner else 0.030, cz + z))

    verts = [point(i, j, inner) for inner in (False, True) for i in range(nx + 1) for j in range(na + 1)]

    def ix(inner, i, j):
        return (nx + 1) * (na + 1) * int(inner) + i * (na + 1) + j
    outer = [(ix(0, i, j), ix(0, i + 1, j), ix(0, i + 1, j + 1), ix(0, i, j + 1)) for i in range(nx) for j in range(na)]
    inner = [(ix(1, i, j), ix(1, i, j + 1), ix(1, i + 1, j + 1), ix(1, i + 1, j)) for i in range(nx) for j in range(na)]
    lips = [(ix(0, i, j), ix(1, i, j), ix(1, i + 1, j), ix(0, i + 1, j)) for i in range(nx) for j in (0, na)]
    ends = [(ix(0, i, j), ix(0, i, j + 1), ix(1, i, j + 1), ix(1, i, j)) for i in (0, nx) for j in range(na)]
    # One skin in four paints: the points are shared, so its faces turn out together.
    vs = p.add(verts, outer, "bark", True)
    for faces, paint in ((inner, "rot"), (lips, "torn"), (ends, "torn")):
        k = p._mat(paint)
        for f in faces:
            face = p.bm.faces.new([vs[i] for i in f])
            face.material_index = k
            face.smooth = paint == "rot"
    # Where a branch broke off, and what has grown since.
    q = T(-0.330, 0.115, cz + 0.205) @ R(-24, "X") @ R(-14, "Y")
    p.tube([(0, 0, -0.03), (0.008, 0, 0.070), (0.026, 0.004, 0.128)], [0.060, 0.044, 0.038], "bark", 8, xf=q)
    p.lathe([(0.0, 0.004), (0.020, 0.0), (0.036, 0.010)], "ringwood", 10, q @ T(0.0262, 0.004, 0.126) @ R(8, "Y"), False)
    for x, a, r in ((0.330, 0.86, 0.062), (0.405, 0.66, 0.048), (0.285, 1.12, 0.044), (-0.560, 0.80, 0.055), (-0.500, 1.02, 0.040)):
        n = Vector((0, -math.cos(a), math.sin(a)))
        c = Vector((x, 0, cz)) + n * 0.222
        p.lathe([(0.0, -0.012), (r * 0.6, -0.010), (r, 0.002), (r * 0.94, 0.010), (r * 0.5, 0.016), (0.0, 0.018)], "fungus", 8, T(*c) @ R(6, "X") @ S(1, 0.80, 1))
    rnd = random.Random("log")
    leaves(p, [(rnd.uniform(-0.7, 0.7), rnd.uniform(-0.05, 0.09), cz + 0.247, rnd.uniform(0.028, 0.042)) for _ in range(9)], rnd)
    return done(p)


def under():
    """Under the bandstand: its front step, a deck of planks on a boarded skirt. A band of the skirt has gone."""
    p = Piece("under")
    f = -0.245
    for i in range(5):
        y0 = -0.318 + 0.578 * i / 5
        p.slab((-0.645 + 0.005 * (i % 2), y0 + 0.0015, 0.488), (0.645 - 0.006 * ((i + 1) % 2), y0 + 0.578 / 5 - 0.0015, 0.532 - 0.003 * (i % 2)), "deck", 0.006)
    p.slab((-0.630, -0.300, 0.474), (0.630, 0.250, 0.492), "inside")
    for s in (-1, 1):
        x = s * 0.598
        for y in (f + 0.018, 0.205):
            p.slab((x - 0.032, y - 0.032, 0.0), (x + 0.032, y + 0.032, 0.476), "skirt", 0.006)
        for i in range(3):
            z = 0.018 + i * 0.152
            p.slab((x - 0.011, f + 0.045, z), (x + 0.011, 0.180, z + 0.148), "skirt", 0.004)
    # The skirt: what is left of it under the eye, and the rail over it.
    boards(p, -0.572, 0.572, 0.012, 0.188, f + 0.030, ("skirt",), 2, "skirt", 0.012, 0.010)
    p.slab((-0.572, f + 0.022, 0.012), (0.572, f + 0.034, 0.180), "inside")
    p.slab((-0.572, f - 0.004, 0.428), (0.572, f + 0.024, 0.478), "skirt", 0.004)
    for x, z, tilt in ((-0.505, 0.300, 4), (0.520, 0.300, -9)):
        # Two boards that did not come away altogether.
        p.box((0, 0, 0), (0.092, 0.014, 0.300), "skirt", 0.004, 1, T(x, f - 0.010, z) @ R(tilt, "Y"))
    # What is left of the rest: broken off under the rail and above the ground, over and under the line of sight.
    rnd = random.Random("skirt")
    for k in range(9):
        x = -0.400 + 0.100 * k
        a, b, c = (rnd.uniform(0.366, 0.412) for _ in range(3))
        v = [(x - 0.044, a), (x - 0.004, b), (x + 0.040, c), (x + 0.044, 0.470), (x - 0.044, 0.470)]
        n = len(v)
        p.add([(vx, y, vz) for y in (f - 0.017, f - 0.005) for vx, vz in v], [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(m, m + n, (m + 1) % n + n, (m + 1) % n) for m in range(n)], "skirt")
    return done(p)


# --- the storage ------------------------------------------------------------------------------------------------------


def potting(opened=False):
    """A small potting table with one drawer."""
    p = Piece("potting_open" if opened else "potting")
    hw, hd, top = 0.310, 0.190, 0.720
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * (hw - 0.030), sy * (hd - 0.030)
            p.loft([[(x + a, y + b, z) for a, b in rounded(w, w, 0.006, 1)] for w, z in ((0.034, 0.0), (0.050, 0.30), (0.052, top))], "post", False)
        p.slab((sx * (hw - 0.012), -hd + 0.050, top - 0.175), (sx * (hw - 0.036), hd - 0.050, top), "board", 0.003)
        p.slab((sx * (hw - 0.018), -hd + 0.050, 0.150), (sx * (hw - 0.040), hd - 0.050, 0.185), "post", 0.003)
    p.slab((-hw + 0.050, hd - 0.036, top - 0.175), (hw - 0.050, hd - 0.012, top), "board", 0.003)
    for i in range(4):
        # A slatted shelf low down.
        y = -hd + 0.060 + i * 0.075
        p.slab((-hw + 0.016, y, 0.185), (hw - 0.016, y + 0.052, 0.203), "board_b", 0.004)
    for i in range(3):
        y0 = -hd - 0.018 + (2 * hd + 0.036) * i / 3
        p.slab((-hw - 0.020, y0 + 0.0015, top), (hw + 0.020, y0 + (2 * hd + 0.036) / 3 - 0.0015, top + 0.034 + 0.002 * (i % 2)), "top", 0.005)
    p.slab((-hw + 0.055, -hd + 0.004, top - 0.022), (hw - 0.055, -hd + 0.026, top), "post", 0.002)
    p.slab((-hw + 0.055, -hd + 0.004, top - 0.180), (hw - 0.055, -hd + 0.026, top - 0.166), "post", 0.002)
    out = 0.230 if opened else 0.0
    q = T(0, -out, 0)
    dw = hw - 0.060
    p.slab((-dw, -hd - 0.012, top - 0.163), (dw, -hd + 0.010, top - 0.025), "door_b", 0.005, 1, q)
    p.tube([(-0.075, -hd - 0.010, top - 0.094), (-0.075, -hd - 0.040, top - 0.094), (0.075, -hd - 0.040, top - 0.094), (0.075, -hd - 0.010, top - 0.094)], 0.0085, "iron", 7, 0.02, 3, xf=q)
    if opened:
        for s in (-1, 1):
            p.slab((s * (dw - 0.004), -hd + 0.008, top - 0.155), (s * (dw - 0.016), -hd + 0.290, top - 0.045), "inside", 0.0, 1, q)
        p.slab((-dw + 0.010, -hd + 0.008, top - 0.158), (dw - 0.010, -hd + 0.290, top - 0.146), "inside", 0.0, 1, q)
        for k, (x, y, turn, paint) in enumerate(((-0.150, -0.075, 12, "packet"), (-0.120, -0.050, -8, "packet_red"), (0.150, -0.080, 30, "packet"))):
            p.slab((-0.034, -0.048, 0.0), (0.034, 0.048, 0.004), paint, 0.0, 1, q @ T(x, y, top - 0.144 + 0.005 * k) @ R(turn, "Z"))
        p.ring((0.120, -0.090, top - 0.120), (0.1, 0.2, 1), 0.034, 0.016, "rope", 18, 7)
    else:
        p.slab((-dw, -hd + 0.028, top - 0.160), (dw, -hd + 0.034, top - 0.028), "dark")
    pot(p, (-0.205, 0.080, top + 0.034), 0.052, 0.096, None, True, True)
    pot(p, (-0.150, 0.070, 0.203), 0.064, 0.118, None, False)
    pot(p, (0.010, 0.085, 0.203), 0.052, 0.096, None, False)
    lying = T(0, 0, 0.056) @ R(-70, "Z") @ R(84, "X")
    pot(p, (0.160, 0.010, 0.203), 0.054, 0.100, lying, False)
    return done(p)


def potting_open():
    return potting(True)


def seeds(opened=False):
    """The greenhouse's seed cabinet: nine small drawers with their cards still in, on legs."""
    p = Piece("seeds_open" if opened else "seeds")
    hw, hd, top, low = 0.310, 0.190, 0.720, 0.230
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * (hw - 0.026), sy * (hd - 0.026)
            p.loft([[(x + a, y + b, z) for a, b in rounded(w, w, 0.006, 1)] for w, z in ((0.026, 0.0), (0.044, low + 0.01))], "post", False)
    p.slab((-hw, -hd + 0.014, low), (hw, hd, low + 0.022), "door", 0.003)
    p.slab((-hw - 0.014, -hd - 0.012, top), (hw + 0.014, hd + 0.006, top + 0.028), "top", 0.006)
    for x in (-hw, hw - 0.018):
        p.slab((x, -hd + 0.004, low), (x + 0.018, hd, top), "door", 0.003)
    p.slab((-hw + 0.004, hd - 0.012, low), (hw - 0.004, hd - 0.002, top), "door")
    p.slab((-hw + 0.012, -hd + 0.036, low + 0.012), (hw - 0.012, hd - 0.014, top - 0.002), "dark")
    cw, ch = (2 * hw - 0.036) / 3, (top - low - 0.022) / 3
    for i in range(3):
        for j in range(3):
            x0, z0 = -hw + 0.018 + i * cw, low + 0.022 + j * ch
            pulled = opened and i == 1 and j == 2
            out = 0.215 if pulled else (0.012 if (i, j) == (0, 1) else 0.0)
            y = -hd - out
            p.slab((x0 + 0.004, y, z0 + 0.004), (x0 + cw - 0.004, y + 0.020 if pulled else -hd + 0.034, z0 + ch - 0.004), "board" if (i + j) % 2 else "board_b", 0.005)
            cx = x0 + cw / 2
            p.slab((cx - 0.048, y - 0.005, z0 + ch * 0.52), (cx + 0.048, y + 0.002, z0 + ch * 0.52 + 0.046), "brass", 0.002)
            p.slab((cx - 0.040, y - 0.0075, z0 + ch * 0.52 + 0.007), (cx + 0.040, y - 0.003, z0 + ch * 0.52 + 0.039), "packet")
            p.lathe([(0.008, 0.0), (0.008, 0.012), (0.014, 0.018), (0.012, 0.026), (0.0, 0.028)], "brass", 10, T(cx, y, z0 + ch * 0.27) @ R(90, "X"))
            if pulled:
                for s in (x0 + 0.010, x0 + cw - 0.018):
                    p.slab((s, y + 0.018, z0 + 0.010), (s + 0.008, y + 0.290, z0 + ch - 0.028), "inside")
                p.slab((x0 + 0.010, y + 0.018, z0 + 0.008), (x0 + cw - 0.010, y + 0.290, z0 + 0.016), "inside")
                for k in range(9):
                    a = -14 + 5 * ((k * 3) % 5)
                    q = T(cx + 0.004 * ((k * 2) % 3 - 1), y + 0.040 + k * 0.024, z0 + 0.018) @ R(a, "X")
                    p.slab((-0.066, 0.0, 0.0), (0.066, 0.004, 0.098), "packet_red" if k in (2, 6) else "packet", 0.0, 1, q)
                    p.slab((-0.040, -0.0015, 0.052), (0.040, 0.001, 0.068), "ink", 0.0, 1, q)
    pot(p, (0.215, 0.070, top + 0.028), 0.050, 0.092, None, True, True)
    p.lathe([(0.0, 0.0), (0.042, 0.0), (0.044, 0.004), (0.044, 0.066), (0.0, 0.066)], "zinc", 16, T(-0.200, 0.060, top + 0.028))
    return done(p)


def seeds_open():
    return seeds(True)


def chest(opened=False):
    """The tool chest: planks, iron corners, rope handles, a lid with a little rise to it."""
    p = Piece("chest_open" if opened else "chest")
    hw, hd, h = 0.310, 0.190, 0.355
    for i in range(3):
        a, b = 0.030 + (h - 0.030) * i / 3, 0.030 + (h - 0.030) * (i + 1) / 3 - 0.003
        paint = "board_b" if i == 1 else "board"
        p.slab((-hw, -hd, a), (hw, -hd + 0.020, b), paint, 0.005)
        p.slab((-hw, hd - 0.020, a), (hw, hd, b), paint, 0.005)
        for x in (-hw + 0.002, hw - 0.022):
            p.slab((x, -hd + 0.018, a), (x + 0.020, hd - 0.018, b), paint, 0.004)
    p.slab((-hw + 0.012, -hd + 0.012, 0.030), (hw - 0.012, hd - 0.012, 0.048), "inside")
    for y in (-hd + 0.030, hd - 0.030):
        p.slab((-hw + 0.03, y - 0.024, 0.0), (hw - 0.03, y + 0.024, 0.032), "post", 0.004)
    for sx in (-1, 1):
        for sy in (-1, 1):
            for z0, z1 in ((0.030, 0.092), (h - 0.066, h - 0.004)):
                p.slab((sx * (hw + 0.0045), sy * (hd - 0.060), z0), (sx * (hw - 0.004), sy * (hd + 0.0045), z1), "iron", 0.002)
                p.slab((sx * (hw - 0.060), sy * (hd + 0.0045), z0), (sx * (hw + 0.002), sy * (hd - 0.004), z1), "iron", 0.002)
        # A rope through a cleat.
        x = sx * (hw + 0.004)
        p.slab((x, -0.090, 0.225), (x + sx * 0.020, 0.090, 0.262), "post", 0.005)
        p.tube([(x + sx * 0.010, -0.066, 0.262), (x + sx * 0.012, -0.066, 0.200), (x + sx * 0.030, -0.040, 0.150), (x + sx * 0.030, 0.040, 0.150), (x + sx * 0.012, 0.066, 0.200), (x + sx * 0.010, 0.066, 0.262)], 0.0095, "rope", 7, 0.03, 4)
    # The lid turns about the back edge.
    q = T(0, hd, h) @ R(-104 if opened else 0, "X") @ T(0, -hd, -h) if opened else Matrix()
    n = 5
    sect = []
    for x in (-hw - 0.012, hw + 0.012):
        ring = []
        for k in range(n + 1):
            v = -1 + 2 * k / n
            ring.append((x, v * (hd + 0.010), h + 0.034 + 0.030 * (1 - v * v)))
        ring += [(x, hd + 0.010, h + 0.002), (x, -hd - 0.010, h + 0.002)]
        sect.append(ring)
    p.loft(sect, "top", False, True, q)
    for x in (-0.190, 0.190):
        s2 = []
        for xx in (x - 0.020, x + 0.020):
            ring = [(xx, (-1 + 2 * k / n) * (hd + 0.0145), h + 0.0385 + 0.030 * (1 - (-1 + 2 * k / n) ** 2)) for k in range(n + 1)]
            ring += [(xx, hd + 0.0145, h + 0.006), (xx, -hd - 0.0145, h + 0.006)]
            s2.append(ring)
        p.loft(s2, "iron", False, True, q)
    p.slab((-0.030, -hd - 0.021, h - 0.052), (0.030, -hd - 0.012, h + 0.034), "iron", 0.003, 1, q)
    p.slab((-0.022, -hd - 0.010, h - 0.095), (0.022, -hd + 0.002, h - 0.030), "iron", 0.003)
    if opened:
        # What is in it: a tray with a pair of shears, gloves and a ball of twine; dark below.
        p.slab((-hw + 0.022, -hd + 0.022, 0.215), (hw - 0.022, hd - 0.022, 0.236), "inside")
        for s in (-1, 1):
            g = T(-0.165 + s * 0.026, -0.030, 0.240) @ R(s * 17 + 8, "Z")
            p.pillow((0.074, 0.105, 0.030), "glove", (8, 8), 0.42, g @ T(0, 0.030, 0.012), 0.2, 3 + s)
            for k in range(4):
                p.tube([((k - 1.5) * 0.018, -0.015, 0.012), ((k - 1.5) * 0.022, -0.068 + 0.006 * abs(k - 1.5), 0.010)], [0.0095, 0.0075], "glove", 7, xf=g)
        for s in (-1, 1):
            b = T(0.150, 0.045, 0.243) @ R(28, "Z") @ R(s * 9, "Z")
            p.tube([(0, 0, 0.004), (0.0, 0.110, 0.004)], [0.010, 0.012], "grip", 8, xf=b @ T(s * 0.022, 0, 0))
            p.add([(-0.010, 0.010, 0.0), (0.012, 0.010, 0.0), (0.002 * s, -0.150, 0.0), (-0.010, 0.010, 0.006), (0.012, 0.010, 0.006), (0.002 * s, -0.150, 0.004)],
                  [(0, 2, 1), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], "steel", False, b)
        ball(p, (0.030, 0.095, 0.270), (0.036, 0.036, 0.034), "rope")
        for k in range(4):
            p.ring((0.030, 0.095, 0.270), (math.cos(k), math.sin(k), 0.5 - 0.25 * k), 0.0365, 0.0045, "rope", 18, 5)
    return done(p)


def chest_open():
    return chest(True)


def bin_(opened=False):
    """The leaf bin: an oval of ribbed zinc with a lid, two handles, and the rust coming."""
    p = Piece("bin_open" if opened else "bin")
    n = 48

    def oval(a, b, z, rib=0.0):
        return [(math.cos(TAU * k / n) * a * (1 + rib * math.cos(16 * TAU * k / n)), math.sin(TAU * k / n) * b * (1 + rib * 1.2 * math.cos(16 * TAU * k / n)), z) for k in range(n)]
    walls = [oval(0.180, 0.142, 0.0), oval(0.186, 0.148, 0.004), oval(0.186, 0.148, 0.040), oval(0.180, 0.142, 0.048), oval(0.184, 0.146, 0.080, 0.022), oval(0.206, 0.164, 0.470, 0.022),
             oval(0.208, 0.166, 0.505), oval(0.216, 0.174, 0.512), oval(0.217, 0.175, 0.528), oval(0.210, 0.168, 0.534)]
    skin(p, walls + [oval(0.204, 0.162, 0.526), oval(0.198, 0.156, 0.480), oval(0.182, 0.142, 0.330)], ["zinc"] * len(walls) + ["zinc_dark"] * 4)
    for s in (-1, 1):
        x = s * 0.202
        p.slab((x - 0.004, -0.050, 0.392), (x + s * 0.016, 0.050, 0.428), "zinc", 0.004)
        p.tube([(x + s * 0.010, -0.038, 0.410), (x + s * 0.036, -0.038, 0.378), (x + s * 0.036, 0.038, 0.378), (x + s * 0.010, 0.038, 0.410)], 0.0065, "iron", 7, 0.02, 4)

    def lid(q):
        p.loft([oval(0.222, 0.180, 0.520), oval(0.225, 0.183, 0.524), oval(0.225, 0.183, 0.544), oval(0.216, 0.174, 0.552), oval(0.170, 0.134, 0.572), oval(0.166, 0.130, 0.580), oval(0.090, 0.070, 0.594), oval(0.010, 0.008, 0.598)], "zinc", True, True, q)
        p.tube([(-0.052, 0, 0.592), (-0.046, 0, 0.634), (0.046, 0, 0.634), (0.052, 0, 0.592)], 0.008, "iron", 8, 0.02, 4, xf=q)
    if opened:
        # The lid leans on its side; the bin is full of last autumn, whichever one that was.
        lid(T(0.268, -0.015, 0.232) @ R(80, "Y") @ T(0, 0, -0.560))
        top = [(math.cos(a) * 0.186 * r, math.sin(a) * 0.146 * r, 0.408 + 0.055 * (1 - r * r) + 0.012 * math.sin(5 * a + 9 * r)) for r in (1.0, 0.66, 0.33) for a in [TAU * k / 24 for k in range(24)]]
        faces = [(i * 24 + k, i * 24 + (k + 1) % 24, (i + 1) * 24 + (k + 1) % 24, (i + 1) * 24 + k) for i in range(2) for k in range(24)]
        faces.append(tuple(48 + k for k in range(24)))
        low = len(top)
        top += [(x, y, 0.340) for x, y, z in top[:24]]
        faces += [(k, low + k, low + (k + 1) % 24, (k + 1) % 24) for k in range(24)] + [tuple(low + k for k in reversed(range(24)))]
        p.add(top, faces, "leaf_c", True)
        rnd = random.Random("bin")
        spots = []
        for k in range(46):
            r, a = math.sqrt(rnd.random()) * 0.92, rnd.uniform(0, TAU)
            spots.append((math.cos(a) * 0.170 * r, math.sin(a) * 0.130 * r, 0.420 + 0.055 * (1 - r * r) + 0.012 * rnd.random(), rnd.uniform(0.026, 0.040)))
        leaves(p, spots, rnd)
    else:
        lid(Matrix())
    return done(p)


def bin_open():
    return bin_(True)


PIECES = {f.__name__: (f, 1024) for f in (statue, fountain, sheds, bench)}
PIECES.update({f.__name__: (f, 512) for f in (sundial, shed, log, under, potting, potting_open, seeds, seeds_open, chest, chest_open)})
PIECES.update({f.__name__: (f, 256) for f in (shed_roof,)})
PIECES["bin"] = (bin_, 512)
PIECES["bin_open"] = (bin_open, 512)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
