"""What has torn, slipped or let go on the Hanging Ward's houses when a crew comes back to it: a gutter off its brackets,
slates slid down, a hole through to the rafters, a casement on one hinge, a shutter, bricks out of a wall, dead creeper;
inside a sheet of wallpaper, plaster off its laths, a ceiling board, a torn curtain, what fell on the floor.

Looks only. Godot's axes in the comments. Four kinds, each with its own zero:
  from the ceiling   its top at up = 0, hanging down;
  on a wall          its back at out = 0, coming out along Godot +Z, its middle at x = 0;
  on the floor       standing on up = 0 with its back to a wall at out = 0, coming out along Godot +Z;
  on a roof          the same as a wall, the wall being the slope: up is towards the ridge.
Every corner carries its paint times how open to the air it is (rays), in linear light; its alpha names the grain
client/ward/ward_worn.gdshader lays over it (GRAIN). `paper` is painted in the room's own paper by client/wear_ward.gd.
That file bakes the triangles into one mesh a house. Out: godot/assets/props/wear_ward/. From the checkout root:

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/wear_ward/build_wear_ward.py \
      -- [--only a,b] [--shots DIR]
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "wear_ward")
TAU = math.tau
PAINT = {
    "void": "#0d0c0b", "wood": "#8f7a60", "wood_low": "#5f4d3b", "paint": "#b9b4a2", "paint_low": "#8c8878", "green": "#5f7466", "green_low": "#43534a",
    "slate": "#7d838c", "slate_low": "#555a62", "felt": "#3a3633", "iron": "#7d756c", "iron_low": "#54493f", "rust": "#8a5433", "glass": "#a9bcc0", "brick": "#80543f",
    "brick_low": "#5c3b2e", "mortar": "#a89f8d", "plaster": "#c9bea3", "plaster_low": "#9c927b", "lath": "#94764f", "lath_low": "#6b5236", "paper": "#ffffff",
    "paper_back": "#d8cdb0", "cloth": "#8c6a62", "cloth_low": "#66493f", "moss": "#6e7048", "moss_low": "#4c4c33", "board": "#b3ab98", "board_low": "#7f7360",
}
# Which photograph's grain goes over a paint: 1 boards, 0.75 plaster, 0.5 iron, 0 none.
GRAIN = {"wood": 1.0, "green": 1.0, "paint": 1.0, "lath": 1.0, "board": 1.0, "slate": 0.75, "brick": 0.75, "mortar": 0.75, "plaster": 0.75, "moss": 0.75, "cloth": 0.75, "iron": 0.5, "rust": 0.5}


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(name, k=1.0):
    h = PAINT[name]
    return tuple(min(1.0, lin(int(h[i:i + 2], 16) / 255) * k) for i in (1, 3, 5))


class Piece:
    """Faces with a paint each. Points are (x, out, up)."""

    def __init__(self, seed):
        self.v, self.f, self.p = [], [], []
        self.r = random.Random(seed)

    def add(self, pts, faces, paints):
        base = len(self.v)
        self.v += [Vector(p) for p in pts]
        for i, f in enumerate(faces):
            self.f.append([base + k for k in f])
            self.p.append(paints if isinstance(paints, str) else paints[i])

    def loft(self, rings, paint, caps=(True, True), cap_paint=None):
        n = len(rings[0])
        faces, paints = [], []
        for k in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append([k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i])
                paints.append(paint if isinstance(paint, str) else paint[k])
        if caps[0]:
            faces.append(list(range(n))[::-1])
            paints.append(cap_paint or paints[0])
        if caps[1]:
            faces.append([(len(rings) - 1) * n + i for i in range(n)])
            paints.append(cap_paint or paints[-1])
        self.add([p for r in rings for p in r], faces, paints)

    def slab(self, outline, thick, at, paint, back, edge):
        """A broken flat thing: `outline` in its own plane, `thick` through it, put in place by the matrix `at`."""
        n = len(outline)
        pts = [at @ Vector((u, v, 0)) for u, v in outline] + [at @ Vector((u, v, thick)) for u, v in outline]
        faces = [list(range(n))[::-1], [n + i for i in range(n)]] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
        self.add(pts, faces, [back, paint] + [edge] * n)

    def bar(self, path, w, h, paint, side=None, caps=True):
        """A strip w across and h deep along points; `side`: which way is across."""
        pts = [Vector(p) for p in path]
        rings = []
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            s = Vector(side).normalized() if side else t.cross(Vector((0, 0, 1))).normalized()
            s = (s - t * s.dot(t)).normalized()
            u = s.cross(t).normalized()
            rings.append([p + s * a * w / 2 + u * b * h / 2 for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        self.loft(rings, paint, (caps, caps))

    def tube(self, path, r, paint, n=6, caps=True, cap_paint=None):
        pts = [Vector(p) for p in path]
        rs = r if isinstance(r, (list, tuple)) else [r] * len(pts)
        rings, up = [], None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if up is None:
                up = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            s = t.cross(up).normalized()
            up = s.cross(t).normalized()
            rings.append([p + (s * math.cos(TAU * k / n) + up * math.sin(TAU * k / n)) * rs[i] for k in range(n)])
        self.loft(rings, paint, (caps, caps), cap_paint)

    def ragged(self, pts, step, amp):
        """The outline with its sides cut into steps and pushed in and out."""
        out = []
        for i, a in enumerate(pts):
            b = pts[(i + 1) % len(pts)]
            d = Vector((b[0] - a[0], b[1] - a[1]))
            n = max(1, round(d.length / step))
            nx = Vector((-d.y, d.x)).normalized()
            for k in range(n):
                q = Vector(a[:2]) + d * (k / n) + nx * (self.r.uniform(-amp, amp) if k else 0.0)
                out.append((q.x, q.y))
        return out

    def flat(self, outline, up, paint):
        """An opening's black, facing down."""
        self.add([(x, y, up) for x, y in outline], [list(range(len(outline)))], paint)
        self.p[-1] = paint

    def build(self, name):
        bm = bmesh.new()
        vs = [bm.verts.new((x, -d, z)) for x, d, z in self.v]
        paints = {}
        lay = bm.faces.layers.int.new("paint")
        names = sorted(set(self.p))
        for f, p in zip(self.f, self.p):
            g = bm.faces.new([vs[i] for i in f])
            g[lay] = names.index(p)
        # Outwards for every closed shell; an open sheet is drawn from both sides (client/ward/ward_worn.gdshader).
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.normal_update()
        # A black opening and an open sheet look the way they are given: out of the wall, or down from a ceiling.
        for g in bm.faces:
            if names[g[lay]] in ("void", "paper", "paper_back", "cloth", "cloth_low", "moss", "moss_low") and g.normal.y > 0.2:
                g.normal_flip()
            elif names[g[lay]] == "void" and g.normal.z > 0.9:
                g.normal_flip()
        # How open each corner is: rays over the half sphere of its face.
        tree = BVHTree.FromBMesh(bm)
        rnd = random.Random(5)
        dirs = []
        while len(dirs) < 40:
            d = Vector([rnd.uniform(-1, 1) for _ in range(3)])
            if 0.1 < d.length < 1:
                dirs.append(d.normalized())
        me = bpy.data.meshes.new(name)
        cols = []
        for g in bm.faces:
            mid = g.calc_center_median()
            for l in g.loops:
                p = l.vert.co.lerp(mid, 0.12) + g.normal * 0.004
                hit = 0.0
                for d in dirs:
                    q = d if d.dot(g.normal) > 0 else -d
                    got = tree.ray_cast(p, q, 0.22)
                    if got[0] is not None:
                        hit += 1.0 - got[3] / 0.22
                paint = names[g[lay]]
                k = 1.0 if paint.startswith("void") else 1.0 - 0.75 * min(1.0, hit / len(dirs) * 1.5)
                cols.append(rgb(paint, k) + (GRAIN.get(paint.replace("_low", "").replace("_back", ""), 0.0),))
        bm.to_mesh(me)
        bm.free()
        at = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        for i, c in enumerate(cols):
            at.data[i].color = c
        me.color_attributes.active_color = at
        m = bpy.data.materials.new("wear")
        m.use_nodes = True
        node = m.node_tree.nodes.new("ShaderNodeVertexColor")
        node.layer_name = "Color"
        b = m.node_tree.nodes["Principled BSDF"]
        m.node_tree.links.new(node.outputs["Color"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.9
        me.materials.append(m)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def place(x, out, up, rx=0.0, ry=0.0, rz=0.0):
    return Matrix.Translation((x, out, up)) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X")


# --- outside --------------------------------------------------------------------------------------------------------------

def gutter_hang():
    """A length of gutter that has let go at one end and swung down the wall, its lip bent, rust at the break; the brackets it left."""
    p = Piece(3)
    a, b = Vector((-0.62, 0.028, -0.035)), Vector((0.55, 0.028, -0.60))
    d = (b - a).normalized()
    nz = Vector((-d.z, 0, d.x))
    prof = [(-0.026, 0.045), (-0.024, 0.008), (0.0, -0.022), (0.024, 0.008), (0.026, 0.045), (0.020, 0.045), (0.018, 0.012), (0.0, -0.012), (-0.018, 0.012), (-0.020, 0.045)]
    rings = []
    for k, t in enumerate((0.0, 0.45, 0.8, 1.0)):
        c = a.lerp(b, t) + nz * (0.035 * math.sin(t * math.pi))
        crush = (1.0, 1.0, 0.9, 0.55)[k]
        rings.append([c + Vector((0, q[0], 0)) + nz * (q[1] * crush) + d * (0.03 * q[1] / 0.045 if k == 3 else 0.0) for q in prof])
    p.loft(rings, ["iron", "iron", "rust"], (True, True), "iron_low")
    for x, tilt in ((-0.52, 0.0), (0.02, 0.5), (0.52, -0.3)):
        at = place(x, 0.0, -0.01, 0, tilt)
        p.bar([at @ Vector((0, 0.004, 0.03)), at @ Vector((0, 0.006, -0.06)), at @ Vector((0, 0.045, -0.075)), at @ Vector((0, 0.052, -0.035))], 0.028, 0.007, "iron_low", (1, 0, 0))
    return p


def slate(p, at, w, h, paint="slate"):
    q = p.ragged([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], 0.16, 0.012)
    p.slab(q, 0.011, at, paint, "slate_low", "slate_low")


def slate_fall():
    """Slates that slid down the slope and stopped, over one another and askew."""
    p = Piece(5)
    for x, z, yaw, lift, tilt in ((-0.42, 0.02, 0.25, 0.004, 0.02), (-0.20, -0.05, -0.55, 0.014, 0.05), (0.02, 0.03, 0.12, 0.006, 0.02), (0.15, -0.07, 0.85, 0.020, 0.07), (0.40, 0.0, -0.2, 0.005, 0.03), (-0.05, 0.30, 1.1, 0.006, 0.02)):
        slate(p, place(x, lift, z) @ Matrix.Rotation(yaw, 4, "Y") @ Matrix.Rotation(math.pi / 2 - tilt, 4, "X"), 0.21, 0.30, "slate" if x < 0.1 else "slate_low")
    return p


def roof_hole():
    """Through the slates: a ragged rim of broken ones, the dark, and the battens across it, two of them snapped."""
    p = Piece(8)
    n = 22
    rad = [1.0 + 0.13 * math.sin(2 * TAU * i / n + 0.7) + 0.10 * math.sin(5 * TAU * i / n) + p.r.uniform(-0.06, 0.06) for i in range(n)]
    at = lambda i, k, d: (math.cos(TAU * i / n) * 0.62 * rad[i] * k, d, math.sin(TAU * i / n) * 0.44 * rad[i] * k)
    lip = [p.r.uniform(0.010, 0.022) for _ in range(n)]
    p.loft([[at(i, 1.10, 0.0) for i in range(n)], [at(i, 1.0, lip[i]) for i in range(n)], [at(i, 0.90, 0.006) for i in range(n)]], ["slate", "slate_low"], (False, False))
    p.add([at(i, 0.93, 0.006) for i in range(n)], [list(range(n))], "void")
    for k, z in enumerate((-0.27, -0.09, 0.10, 0.28)):
        half = 0.62 * math.sqrt(max(0.05, 1 - (z / 0.44) ** 2)) * 0.95
        if k in (1, 2):
            s = 1 if k == 1 else -1
            p.bar([(-s * half, 0.014, z), (-s * half * 0.15, 0.016, z - 0.01)], 0.040, 0.014, "wood", (0, 0, 1))
            p.bar([(s * half, 0.014, z), (s * half * 0.45, 0.028, z - 0.05)], 0.040, 0.014, "wood_low", (0, 0, 1))
        else:
            p.bar([(-half, 0.014, z), (half, 0.014, z)], 0.040, 0.014, "wood", (0, 0, 1))
    for x, z, yaw in ((-0.10, 0.45, 0.10), (0.60, -0.10, 0.30), (-0.62, 0.10, -0.12), (0.18, -0.44, -0.2)):
        slate(p, place(x, 0.026, z) @ Matrix.Rotation(yaw, 4, "Y") @ Matrix.Rotation(math.pi / 2 - 0.05, 4, "X"), 0.21, 0.24, "slate_low")
    slate(p, place(0.50, 0.040, 0.30) @ Matrix.Rotation(0.5, 4, "Y") @ Matrix.Rotation(math.pi / 2 - 0.08, 4, "X"), 0.21, 0.28)
    slate(p, place(-0.42, 0.040, -0.36) @ Matrix.Rotation(-0.35, 4, "Y") @ Matrix.Rotation(math.pi / 2 - 0.06, 4, "X"), 0.21, 0.28)
    return p


def brick_gone():
    """Bricks out of the wall: the hole steps in and out by their courses, its bed dark, the inner leaf seen at the back."""
    p = Piece(9)
    bw, bh = 0.215, 0.0705
    rows = [(-1.0, 0.5), (-1.5, 1.0), (-2.0, 1.0), (-1.5, 1.5), (-1.0, 1.5), (-1.0, 1.0), (-0.5, 0.5)]
    z0 = -len(rows) / 2 * bh
    right, left = [], []
    for k, (a, b) in enumerate(rows):
        lo, hi = z0 + k * bh, z0 + (k + 1) * bh
        right += [(b * bw + p.r.uniform(-0.012, 0.012), lo), (b * bw + p.r.uniform(-0.012, 0.012), hi)]
        left += [(a * bw + p.r.uniform(-0.012, 0.012), lo), (a * bw + p.r.uniform(-0.012, 0.012), hi)]
    hole = right + left[::-1]
    p.add([(x, 0.004, z) for x, z in hole], [list(range(len(hole)))], "void")
    # The inner leaf, back in the dark: a few of its bricks catch the light.
    for k, (a, b) in enumerate(rows):
        if k % 2 == 1:
            x0, x1 = a * bw + 0.05, b * bw - 0.05
            p.add([(x0, 0.006, z0 + (k + 0.18) * bh), (x0 + (x1 - x0) * 0.52, 0.006, z0 + (k + 0.18) * bh), (x0 + (x1 - x0) * 0.50, 0.006, z0 + (k + 0.84) * bh), (x0, 0.006, z0 + (k + 0.84) * bh)], [[0, 1, 2, 3]], "brick_low")
    # Its edge: bricks standing loose round it, pushed out.
    for x, k, yaw, roll, out in ((1.32 * bw, 1, 0.10, 0.05, 0.030), (-2.06 * bw, 4, -0.14, -0.07, 0.034), (1.95 * bw, 3, 0.06, 0.03, 0.020), (-0.62 * bw, 6, 0.0, 0.16, 0.036), (0.40 * bw, 0, 0.10, -0.12, 0.034)):
        at = place(x, out - 0.03, z0 + (k + 0.5) * bh, 0, roll, yaw)
        w, h = bw * 0.46, bh * 0.44
        p.loft([[at @ Vector((-w, 0, -h)), at @ Vector((w, 0, -h)), at @ Vector((w, 0, h)), at @ Vector((-w, 0, h))], [at @ Vector((-w * 0.96, 0.03, -h * 0.9)), at @ Vector((w * 0.96, 0.03, -h * 0.9)), at @ Vector((w * 0.94, 0.03, h * 0.9)), at @ Vector((-w * 0.96, 0.03, h * 0.9))]], "brick", (False, True))
    return p


def casement_hang():
    """A window's casement, swung out flat to the wall and dropped on its last hinge: four panes, glass left in the corners of two."""
    p = Piece(11)
    at = place(0, 0.006, 0, 0, 0.13)
    W, H, r, t = 0.29, 0.56, 0.05, 0.034
    bar = lambda a, b, w, paint: p.bar([at @ Vector((a[0], t / 2, a[1])), at @ Vector((b[0], t / 2, b[1]))], w, t, paint, at.to_3x3() @ (Vector((0, 0, 1)) if a[1] == b[1] else Vector((1, 0, 0))))
    for x in (-W, W):
        bar((x, -H - r / 2), (x, H + r / 2), r, "paint")
    for z in (-H, H):
        bar((-W + r / 2, z), (W - r / 2, z), r, "paint")
    bar((0, -H + r / 2), (0, H - r / 2), 0.026, "paint_low")
    bar((-W + r / 2, 0.02), (W - r / 2, 0.02), 0.026, "paint_low")
    for pts in ([(-0.265, 0.035), (-0.265, 0.40), (-0.21, 0.20), (-0.15, 0.13), (-0.10, 0.035)], [(-0.265, 0.535), (-0.02, 0.535), (-0.02, 0.41), (-0.10, 0.47)], [(0.265, -0.535), (0.265, -0.22), (0.20, -0.33), (0.13, -0.30), (0.05, -0.535)], [(0.018, 0.535), (0.018, 0.25), (0.07, 0.40), (0.10, 0.535)]):
        p.add([at @ Vector((x, 0.015, z)) for x, z in pts], [list(range(len(pts)))], "glass")
    p.bar([(-0.42, 0.006, 0.46), (-0.27, 0.036, 0.475)], 0.045, 0.008, "rust", (0, 0, 1))
    return p


def shutter_hang():
    """A shutter of three boards on two ledges, one board gone, hanging by its lower hinge."""
    p = Piece(12)
    at = place(0, 0.004, 0, 0, -0.21)
    for k, (x, lo, hi) in enumerate(((-0.17, -0.60, 0.60), (0.0, -0.60, 0.10), (0.17, -0.60, 0.60))):
        q = [(x - 0.080, lo), (x + 0.080, lo + p.r.uniform(-0.015, 0.015)), (x + 0.080, hi), (x + 0.03, hi - (0.10 if k == 1 else 0.0)), (x - 0.02, hi + (0.05 if k == 1 else 0.0)), (x - 0.080, hi - (0.06 if k == 1 else 0.0))]
        p.slab(q, 0.020, at @ Matrix.Rotation(math.pi / 2, 4, "X") @ Matrix.Translation((0, 0, -0.020)), "green", "green", "green_low")
    for z in (-0.42, 0.40):
        p.bar([at @ Vector((-0.25, 0.031, z)), at @ Vector((0.25, 0.031, z))], 0.085, 0.020, "green_low", at.to_3x3() @ Vector((0, 0, 1)))
    p.bar([(0.36, 0.006, -0.42), (0.20, 0.046, -0.455)], 0.04, 0.008, "rust", (0, 0, 1))
    return p


def creeper():
    """Dead creeper come down over an edge: strands of unlike length, each with a few leaves left."""
    p = Piece(14)
    for i in range(11):
        x = -0.52 + i * 0.104 + p.r.uniform(-0.03, 0.03)
        L = (0.30 + 0.42 * abs(math.sin(i * 1.7 + 0.4))) * p.r.uniform(0.8, 1.15)
        pts, sway = [], p.r.uniform(-0.05, 0.05)
        for k in range(4):
            t = k / 3
            pts.append(Vector((x + sway * math.sin(t * 2.6) + p.r.uniform(-0.012, 0.012), 0.012 + 0.028 * math.sin(t * 2.4 + i), 0.02 - L * t)))
        w = 0.016
        p.add([q + Vector((s * w * (1 - 0.7 * k / 3), 0, 0)) for k, q in enumerate(pts) for s in (-1, 1)], [[2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2] for k in range(3)], "moss_low")
        for k in range(3 if L < 0.5 else 5):
            t = p.r.uniform(0.08, 0.95)
            c = pts[0].lerp(pts[3], t) + Vector((p.r.uniform(-0.03, 0.03), 0.006, 0))
            a, s = p.r.uniform(0, TAU), p.r.uniform(0.045, 0.080)
            q = [c + Vector((math.cos(a + j * TAU / 3) * s * (1.0, 0.75, 0.55)[j], 0.014 * (j == 0), math.sin(a + j * TAU / 3) * s)) for j in range(3)]
            p.add(q, [[0, 1, 2]], "moss" if k % 2 else "moss_low")
    return p


# --- inside ---------------------------------------------------------------------------------------------------------------

def plaster_lath():
    """Plaster gone from under the ceiling: a crumbled rim standing off the wall, the laths behind it, two sprung loose."""
    p = Piece(16)
    out = [(-0.52, 0.0), (-0.47, -0.16), (-0.50, -0.27), (-0.36, -0.33), (-0.30, -0.47), (-0.13, -0.44), (-0.05, -0.60), (0.10, -0.63), (0.17, -0.46), (0.33, -0.42), (0.36, -0.24), (0.48, -0.17), (0.45, 0.0)]
    n = len(out)
    lip = [p.r.uniform(0.018, 0.034) for _ in range(n)]
    c = Vector((0, -0.12))
    grow = lambda i, k: Vector((c.x + (out[i][0] - c.x) * k, min(0.0, c.y + (out[i][1] - c.y) * k)))
    ring = lambda k, d: [(grow(i, k).x, d(i), grow(i, k).y) for i in range(n)]
    pts = ring(1.13, lambda i: 0.0) + ring(1.0, lambda i: lip[i]) + ring(0.93, lambda i: 0.004)
    p.add(pts, [[r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i] for r in range(2) for i in range(n - 1)], ["plaster"] * (n - 1) + ["plaster_low"] * (n - 1))
    p.add(ring(0.95, lambda i: 0.0045), [list(range(n))], "void")
    z, k = -0.035, 0
    while z > -0.60:
        xs = []
        for i in range(n - 1):
            (x0, z0), (x1, z1) = out[i], out[i + 1]
            if (z0 - z) * (z1 - z) < 0:
                xs.append(x0 + (x1 - x0) * (z - z0) / (z1 - z0))
        if len(xs) >= 2 and max(xs) - min(xs) > 0.1:
            a, b = min(xs) * 0.97, max(xs) * 0.97
            if k == 4:
                p.bar([(a, 0.010, z), (a + (b - a) * 0.55, 0.036, z - 0.055)], 0.030, 0.009, "lath", (0, 0, 1))
            elif k == 7:
                p.bar([(b, 0.010, z), (b - (b - a) * 0.6, 0.040, z - 0.07)], 0.030, 0.009, "lath", (0, 0, 1))
            else:
                p.bar([(a, 0.0085, z), (b, 0.0085, z + p.r.uniform(-0.006, 0.006))], 0.030, 0.009, "lath" if k % 3 else "lath_low", (0, 0, 1), False)
        z -= 0.052
        k += 1
    return p


def paper_flap():
    """A sheet of wallpaper let go from the ceiling: folded over on itself, its pale back to the room, its end curled and torn."""
    p = Piece(17)
    w = 0.30
    line = [(0.008, -0.86), (0.010, -0.60), (0.022, -0.46), (0.046, -0.40), (0.058, -0.45), (0.056, -0.62), (0.046, -0.82), (0.040, -0.97), (0.052, -1.03), (0.058, -0.99)]
    cols = 5
    pts = []
    for j, (d, z) in enumerate(line):
        s = j / (len(line) - 1)
        for i in range(cols):
            u = i / (cols - 1) * 2 - 1
            wide = w * (1.0 - 0.10 * s * (1 + math.sin(i * 2.1 + j)))
            zz = z + 0.12 * u * min(1.0, max(0.0, (j - 1) / 2)) + (0.07 * math.sin(i * 2.7 + 1.0) if j >= 7 else 0.0)
            pts.append((u * wide + 0.03 * s, max(0.006, d + 0.008 * math.sin(u * 2.4 + 0.6 * j) * min(1.0, j / 3)), zz))
    faces = [[j * cols + i, j * cols + i + 1, (j + 1) * cols + i + 1, (j + 1) * cols + i] for j in range(len(line) - 1) for i in range(cols - 1)]
    p.add(pts, faces, ["paper" if j < 3 else "paper_back" for j in range(len(line) - 1) for i in range(cols - 1)])
    # What it hung on: old paste, up to the ceiling, its side torn.
    q = [(-w, -0.55), (w, -0.45), (w + 0.02, -0.25), (w - 0.03, 0.0), (-w + 0.02, 0.0), (-w - 0.02, -0.22)]
    p.add([(x, 0.004, z) for x, z in q], [list(range(len(q)))], "plaster_low")
    return p


def board_hang():
    """A ceiling board sprung at one end, hanging by the nails of the other; the dark over it, and its neighbour cracked."""
    p = Piece(19)
    p.add([(-0.62, -0.085, -0.002), (0.60, -0.085, -0.002), (0.63, 0.0, -0.002), (0.58, 0.085, -0.002), (-0.62, 0.085, -0.002)], [[0, 1, 2, 3, 4]], "void")
    path = [(-0.62, 0.0, -0.012), (-0.35, 0.004, -0.030), (0.05, 0.012, -0.150), (0.40, 0.022, -0.340), (0.52, 0.024, -0.425)]
    p.bar(path, 0.155, 0.018, ["board", "board", "board", "board_low"], (0, 1, 0))
    # Split along at its end.
    p.bar([(0.44, 0.075, -0.36), (0.60, 0.100, -0.43), (0.66, 0.098, -0.485)], 0.050, 0.014, "board_low", (0, 1, 0))
    p.bar([(0.10, -0.125, -0.010), (0.45, -0.130, -0.040), (0.63, -0.128, -0.085)], 0.070, 0.016, "board", (0, 1, 0))
    for x, y in ((0.60, 0.05), (0.59, -0.04)):
        p.bar([(x, y, -0.001), (x + 0.006, y, -0.050)], 0.007, 0.007, "iron_low", (0, 1, 0), False)
    return p


def curtain_torn():
    """What is left of a curtain: its rail down at one end, the cloth bunched there on its rings, ripped off short and ragged."""
    p = Piece(21)
    a, b = Vector((-0.80, 0.045, 0.02)), Vector((0.86, 0.045, -0.13))
    p.tube([a, b], 0.011, "iron", 5)
    for q in (a, b):
        p.bar([(q.x, 0.0, q.z), (q.x, 0.045, q.z)], 0.03, 0.022, "iron_low", (1, 0, 0), False)
    n = 13
    x0, x1 = 0.72, 1.10
    lens = [0.62, 1.05, 1.12, 0.88, 1.20, 1.02, 0.66, 0.96, 1.16, 0.80, 0.45, 0.60, 0.34]
    rows = 5
    pts = []
    for j in range(rows):
        t = j / (rows - 1)
        for i in range(n):
            u = i / (n - 1)
            x = x0 + (x1 - x0) * (u + 0.12 * math.sin(3.0 * t) * (u - 0.5)) + 0.02 * t
            top = b.z - 0.015 + 0.02 * math.cos(i * math.pi) - 0.05 * max(0.0, x - 0.86)
            pts.append((x, 0.036 + (0.016 + 0.004 * t) * math.cos(i * math.pi) * (0.8 + 0.2 * math.sin(i)), top - t * lens[i]))
    p.add(pts, [[j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i] for j in range(rows - 1) for i in range(n - 1)], ["cloth" if (i + j // 3) % 3 else "cloth_low" for j in range(rows - 1) for i in range(n - 1)])
    # A rag of it still on the high end.
    p.add([(-0.62, 0.045, -0.005), (-0.44, 0.050, -0.022), (-0.47, 0.055, -0.22), (-0.53, 0.040, -0.13), (-0.58, 0.050, -0.33)], [[0, 1, 2, 3, 4]], "cloth")
    return p


def shard(p, size, cut=6):
    a0 = p.r.uniform(0, TAU)
    return [(math.cos(a0 + TAU * i / cut) * size * p.r.uniform(0.65, 1.1), math.sin(a0 + TAU * i / cut) * size * p.r.uniform(0.6, 1.0)) for i in range(cut)]


def plaster_heap():
    """What came off the wall, lying at its foot: lumps, two broken laths, dust."""
    p = Piece(23)
    p.add([(-0.46, 0.002, 0.003), (-0.30, 0.12, 0.003), (-0.05, 0.185, 0.003), (0.22, 0.14, 0.003), (0.44, 0.05, 0.003), (0.46, 0.002, 0.003), (-0.05, 0.02, 0.055), (0.16, 0.015, 0.04)], [[0, 1, 6], [1, 2, 6], [2, 7, 6], [2, 3, 7], [3, 4, 7], [4, 5, 7]], ["plaster_low", "plaster", "plaster_low", "plaster", "plaster_low", "plaster_low"])
    for x, d, z, s, lean in ((-0.20, 0.07, 0.045, 0.085, 1.0), (0.05, 0.10, 0.040, 0.075, 0.35), (0.20, 0.055, 0.050, 0.070, 1.15), (-0.36, 0.06, 0.018, 0.055, 0.2), (0.33, 0.10, 0.016, 0.050, 0.15), (-0.06, 0.045, 0.085, 0.060, 0.6)):
        p.slab(shard(p, s, 6), 0.020, place(x, d, z, lean, 0, p.r.uniform(-0.6, 0.6)), "plaster", "plaster_low", "plaster_low")
    p.bar([(-0.34, 0.15, 0.012), (0.10, 0.06, 0.075)], 0.030, 0.009, "lath", (0, 1, 0))
    p.bar([(0.02, 0.17, 0.010), (0.38, 0.12, 0.030)], 0.030, 0.009, "lath_low", (0, 1, 0))
    return p


PIECES = {
    "gutter_hang": (gutter_hang, "wall"), "slate_fall": (slate_fall, "wall"), "roof_hole": (roof_hole, "wall"), "brick_gone": (brick_gone, "wall"),
    "casement_hang": (casement_hang, "wall"), "shutter_hang": (shutter_hang, "wall"), "creeper": (creeper, "wall"), "plaster_lath": (plaster_lath, "wall"),
    "paper_flap": (paper_flap, "wall"), "board_hang": (board_hang, "ceiling"), "curtain_torn": (curtain_torn, "wall"), "plaster_heap": (plaster_heap, "floor"),
}
# How far each kind may stand out (m): outside the wall's own box is thin (client/ward_floor_dress.gd house_box).
WALL_OUT = 0.07
OUTSIDE = {"gutter_hang": 0.056, "slate_fall": 0.056, "roof_hole": 0.06, "brick_gone": 0.05, "casement_hang": 0.056, "shutter_hang": 0.056, "creeper": 0.056}
CEILING_DOWN = 0.50
FLOOR_OUT = 0.20
FLOOR_UP = 0.14


def plane(sc, name, pts, paint):
    me = bpy.data.meshes.new(name)
    me.from_pydata(pts, [], [[0, 1, 2, 3]])
    ob = bpy.data.objects.new(name, me)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*paint, 1)
    me.materials.append(m)
    sc.collection.objects.link(ob)


def shots(ob, kind, folder):
    """Two pictures: from one side as a player sees it, and from the other side closer."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 28
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 760, 560
    sc.view_settings.view_transform = "Standard"
    if kind == "ceiling":
        plane(sc, "ceiling", [(-3, -3, 0.001), (3, -3, 0.001), (3, 3, 0.001), (-3, 3, 0.001)], (0.50, 0.50, 0.44))
    else:
        plane(sc, "wall", [(-3, 0.001, -3), (3, 0.001, -3), (3, 0.001, 3), (-3, 0.001, 3)], (0.30, 0.20, 0.16) if ob.name in OUTSIDE else (0.50, 0.45, 0.36))
    if kind == "floor":
        plane(sc, "floor", [(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], (0.42, 0.42, 0.34))
    for loc, energy in (((0.9, -1.5, -1.2 if kind == "ceiling" else 1.4), 34), ((-1.3, -0.9, -0.5 if kind == "ceiling" else 0.6), 9)):
        la = bpy.data.lights.new("l", "AREA")
        la.energy, la.size = energy, 0.6
        lo = bpy.data.objects.new("l", la)
        lo.location = loc
        lo.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(lo)
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.17, 0.18, 1)
    a, b = [Vector([f(v.co[i] for v in ob.data.vertices) for i in range(3)]) for f in (min, max)]
    mid, size = (a + b) / 2, max((b - a).x, (b - a).z * 1.25, (b - a).y)
    ways = {"ceiling": ((-0.55, -1.0, -0.62), (0.95, 0.62, -0.42)), "wall": ((-0.75, -1.0, -0.45), (1.0, -0.55, 0.35)), "floor": ((-0.55, -1.0, 0.75), (0.95, -0.75, 0.35))}[kind]
    for i, way in enumerate(ways):
        cam = bpy.data.cameras.new("c")
        cam.lens = 50
        co = bpy.data.objects.new("c", cam)
        co.location = mid + Vector(way).normalized() * size * (2.0 if i == 0 else 1.9)
        co.rotation_euler = (mid - co.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(co)
        sc.camera = co
        sc.render.filepath = os.path.join(folder, f"{ob.name}_{'ab'[i]}.png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else list(PIECES)
    folder = args[args.index("--shots") + 1] if "--shots" in args else ""
    os.makedirs(OUT, exist_ok=True)
    for name in only:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        make, kind = PIECES[name]
        piece = make()
        if kind == "ceiling":
            # Nothing goes up into the ceiling: the next storey's floor is a millimetre over it.
            for v in piece.v:
                v.z = min(v.z, -0.001)
        elif kind == "wall":
            for v in piece.v:
                v.y = min(max(v.y, 0.001), OUTSIDE.get(name, WALL_OUT) - 0.0005)
        else:
            for v in piece.v:
                v.y, v.z = min(max(v.y, 0.002), FLOOR_OUT - 0.001), max(v.z, 0.0)
        ob = piece.build(name)
        lo = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
        print(f"{name}: {len(ob.data.polygons)} triangles, x {lo[0]:.3f}..{hi[0]:.3f}, out {-hi[1]:.3f}..{-lo[1]:.3f}, up {lo[2]:.3f}..{hi[2]:.3f}")
        if kind == "ceiling":
            assert hi[2] <= 0.001 and lo[2] >= -CEILING_DOWN, name
        elif kind == "wall":
            assert hi[1] <= 0.001 and -lo[1] <= OUTSIDE.get(name, WALL_OUT), name
        else:
            assert hi[1] <= 0.001 and -lo[1] <= FLOOR_OUT and lo[2] >= -0.001 and hi[2] <= FLOOR_UP, name
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True, export_texcoords=False, export_animations=False, export_vertex_color="ACTIVE")
        if folder:
            shots(ob, kind, folder)


main()
