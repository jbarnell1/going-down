"""What has come down, off or loose on the deeper floors: ceiling panels, their grid, a cable, plaster, floor tiles, a
sheet of wallpaper, a light fitting, a pipe.

Looks only. Godot's axes in the comments. Three kinds, each with its own zero:
  from the ceiling   its top at up = 0, hanging down;
  on a wall          its back at out = 0, coming out along Godot +Z, its middle at x = 0 and up = 0;
  on the floor       standing on up = 0 with its back to a wall at out = 0, coming out along Godot +Z.
One material; every corner carries its paint times how open to the air it is (rays, so that a fold or a gap is dark), in
linear light. client/wear.gd bakes the triangles into the floor's own meshes: no draw, no texture. A flat black shape just
under a ceiling is an opening: the ceiling itself is whole.
Out: godot/assets/props/wear/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/wear/build_wear.py \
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
OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "wear")
TAU = math.tau
PAINT = {
    "void": "#0d0c0b", "void_beam": "#231f1a", "tile": "#b9b6a6", "tile_back": "#8d7f66", "crumb": "#a39a83", "tee": "#9c9e98", "tee_rust": "#6f4b33",
    "cable": "#2b2c2c", "cable_grey": "#6d6f6b", "copper": "#a8673a", "plaster": "#b1a88f", "plaster_low": "#8f8570", "lath": "#79603f", "lath_low": "#5b472e",
    "lino": "#a9aa92", "lino_low": "#7e7d69", "screed": "#8b867a", "paper": "#c6b263", "paper_back": "#cfc4a2", "paper_low": "#a8986c",
    "enamel": "#b4b6ae", "enamel_low": "#84867f", "tube": "#8b908c", "tube_end": "#54575a", "iron": "#6a625a", "rust": "#74452a", "rust_low": "#4c2d1d",
}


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
        # Outwards for every closed shell; a shell of one face (an opening) looks down.
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.normal_update()
        for g in bm.faces:
            if names[g[lay]] in ("void", "void_beam") and g.normal.z > 0:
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
                p = l.vert.co.lerp(mid, 0.12) + g.normal * 0.002
                hit = 0.0
                for d in dirs:
                    q = d if d.dot(g.normal) > 0 else -d
                    got = tree.ray_cast(p, q, 0.22)
                    if got[0] is not None:
                        hit += 1.0 - got[3] / 0.22
                paint = names[g[lay]]
                k = 1.0 if paint.startswith("void") else 1.0 - 0.75 * min(1.0, hit / len(dirs) * 1.5)
                cols.append(rgb(paint, k) + (1.0,))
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


# --- from the ceiling (a panel is 0.5 m) ----------------------------------------------------------------------------------

T = 0.25


def opening(p, bent_side):
    """Where a panel was: black, a joist crossing up in it, the grid's rails round it, the one at `bent_side` (+out) gone."""
    p.flat([(-T, -T), (T, -T), (T, T), (-T, T)], -0.003, "void")
    p.add([(-T, -0.06, -0.0045), (T, -0.02, -0.0045), (T, 0.05, -0.0045), (-T, 0.01, -0.0045)], [[0, 1, 2, 3]], "void_beam")
    w = 0.026
    p.bar([(-T, -T - w / 2, -0.008), (-T, T + w / 2, -0.008)], w, 0.016, "tee", (1, 0, 0))
    p.bar([(T, -T - w / 2, -0.008), (T, T + w / 2, -0.008)], w, 0.016, "tee", (1, 0, 0))
    p.bar([(-T, -T, -0.0085), (T, -T, -0.0085)], w, 0.017, "tee", (0, 1, 0))
    if not bent_side:
        p.bar([(-T, T, -0.0085), (T, T, -0.0085)], w, 0.017, "tee", (0, 1, 0))


def open_tile():
    """A panel gone: the rail that carried it is torn off at one end and bent down, two bits of the panel still on the edges."""
    p = Piece(11)
    opening(p, True)
    path = [(-T, T, -0.010), (-0.14, T, -0.016), (-0.05, T - 0.004, -0.050), (0.03, T - 0.014, -0.115), (0.085, T - 0.03, -0.205), (0.115, T - 0.045, -0.310)]
    p.bar(path, 0.028, 0.012, "tee", (0, 1, 0))
    p.bar([(x, y, z + 0.016) for x, y, z in path[:5]], 0.010, 0.026, "tee_rust", (0, 1, 0))
    # What is left of the panel, in two corners.
    p.slab([(-T + 0.013, -T + 0.013), (-0.045, -T + 0.013), (-0.085, -0.195), (-0.135, -0.165), (-0.150, -0.105), (-0.205, -0.075), (-T + 0.013, -0.030)], 0.016, place(0, 0, -0.022), "tile_back", "tile", "crumb")
    p.slab([(T - 0.013, T - 0.02), (0.150, T - 0.03), (0.165, 0.175), (0.205, 0.150), (T - 0.013, 0.095)], 0.016, place(0.0, 0, -0.030, 0.10, 0.12), "tile_back", "tile", "crumb")
    # The wire that held the rail.
    p.tube([(0.02, T - 0.03, -0.004), (0.045, T - 0.06, -0.07), (0.035, T - 0.075, -0.15), (0.075, T - 0.09, -0.20)], 0.005, "tee_rust", 4)
    return p


def panel_hang():
    """A panel hanging by one side, a corner broken off it, its rail bent under it."""
    p = Piece(12)
    opening(p, True)
    out = [(-0.232, 0.0), (0.232, 0.0), (0.232, -0.16), (0.236, -0.31), (0.190, -0.345), (0.172, -0.395), (0.110, -0.402), (0.085, -0.455), (-0.232, -0.462)]
    a = math.radians(66)
    p.slab(out, 0.018, place(0, -T + 0.03, -0.012, math.pi - a, 0, 0.03), "tile", "tile_back", "crumb")
    p.bar([(T, T, -0.010), (0.12, T + 0.002, -0.026), (-0.02, T - 0.012, -0.070), (-0.13, T - 0.035, -0.150), (-0.185, T - 0.055, -0.225)], 0.028, 0.012, "tee", (0, 1, 0))
    p.bar([(T, T, 0.0 - 0.004), (0.12, T + 0.002, -0.010), (-0.02, T - 0.012, -0.054), (-0.13, T - 0.035, -0.134)], 0.010, 0.024, "tee_rust", (0, 1, 0))
    # Wool from above, caught on the edge.
    p.slab(p.ragged([(-0.10, -0.05), (0.09, -0.06), (0.11, 0.05), (-0.07, 0.06)], 0.05, 0.012), 0.035, place(0.05, 0.05, -0.040, 0.15, -0.1), "paper_low", "paper_low", "plaster_low")
    return p


def sag(a, b, drop, n, lean=0.0):
    out = []
    for i in range(n + 1):
        t = i / n
        k = 1 - (2 * t - 1) ** 2
        out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t + lean * k, a[2] + (b[2] - a[2]) * t - drop * (k ** 0.8)))
    return out


def cable_loop():
    """Cables out of the ceiling: a loop, a slacker one behind it, and a cut end with its copper showing."""
    p = Piece(13)
    for x in (-0.24, 0.25):
        q = [(x + math.cos(TAU * i / 9) * 0.075 * p.r.uniform(0.75, 1.2), math.sin(TAU * i / 9) * 0.065 * p.r.uniform(0.75, 1.2)) for i in range(9)]
        p.flat(q, -0.003, "void")
        for k in range(3):
            g = TAU * k / 3 + p.r.random()
            p.slab([(-0.03, -0.012), (0.026, -0.020), (0.020, 0.018), (-0.018, 0.022)], 0.012, place(x + math.cos(g) * 0.085, math.sin(g) * 0.075, -0.018, 0.3, 0.2, g), "tile_back", "tile", "crumb")
    p.tube(sag((-0.25, 0.0, 0.0), (0.26, 0.01, 0.0), 0.43, 14, 0.03), 0.013, "cable", 6)
    p.tube(sag((-0.22, -0.02, 0.0), (0.235, -0.02, 0.0), 0.27, 12, -0.05), 0.011, "cable_grey", 6)
    end = [(-0.26, 0.03, 0.0), (-0.275, 0.05, -0.09), (-0.27, 0.075, -0.19), (-0.235, 0.09, -0.27), (-0.205, 0.092, -0.335)]
    p.tube(end, 0.012, "cable", 6)
    for dx, dy, dz in ((0.030, 0.012, -0.045), (0.002, -0.004, -0.058), (0.016, 0.030, -0.040)):
        e = Vector(end[-1])
        p.tube([e, e + Vector((dx * 0.4, dy * 0.4, dz * 0.6)), e + Vector((dx, dy, dz))], 0.0048, "copper", 4)
    return p


def light_hang():
    """A light fitting, dead: one end still on the ceiling, the other down on its wire. A tube gone from it."""
    p = Piece(14)
    long, drop = 1.10, 0.40
    a = math.asin(drop / long)
    m = place(-long / 2, 0, -0.055, 0, a, 0.0)
    q = lambda x, y, z: m @ Vector((x, y, z))

    def box(x0, x1, y0, y1, z0, z1, paint, taper=0.0):
        rings = [[q(x, y0 + (taper if s else 0), z0), q(x, y1 - (taper if s else 0), z0), q(x, y1, z1), q(x, y0, z1)] for x, s in ((x0, 1), (x1, 1))]
        p.loft(rings, paint)

    box(0, long, -0.065, 0.065, -0.012, 0.030, "enamel", 0.0)
    box(0.0, long, -0.10, -0.065, -0.040, 0.018, "enamel_low", 0.0)
    box(0.0, long, 0.065, 0.10, -0.040, 0.018, "enamel_low", 0.0)
    for x in (0.03, long - 0.03):
        for y in (-0.034, 0.034):
            box(x - 0.012, x + 0.012, y - 0.013, y + 0.013, -0.052, -0.012, "tube_end")
    p.tube([q(0.042, 0.034, -0.036), q(long - 0.042, 0.034, -0.036)], 0.013, "tube", 8)
    # The other tube: a broken stump in its holder.
    p.tube([q(0.042, -0.034, -0.036), q(0.20, -0.034, -0.036)], [0.013, 0.013], "tube", 7, cap_paint="void")
    # The bracket that held, bent; and where the other was, its plate and the wire.
    p.bar([(-long / 2 + 0.05, 0, -0.001), (-long / 2 + 0.05, 0, -0.020), (-long / 2 + 0.075, 0, -0.060)], 0.060, 0.010, "tube_end", (0, 1, 0))
    px = -long / 2 + long * math.cos(a) - 0.05
    p.slab([(-0.045, -0.035), (0.045, -0.035), (0.045, 0.035), (-0.045, 0.035)], 0.010, place(px + 0.05, 0, -0.011), "tube_end", "enamel_low", "tube_end")
    top = Vector((px + 0.05, 0.0, -0.008))
    low = q(long - 0.07, 0.0, 0.028)
    p.tube([top, top + Vector((0.055, 0.012, -0.10)), top + Vector((0.050, 0.022, -0.22)), low.lerp(top, 0.25) + Vector((0.03, 0.01, 0)), low], 0.0085, "cable", 5)
    p.tube([top + Vector((0.01, 0.015, 0)), top + Vector((-0.045, 0.05, -0.08)), top + Vector((-0.040, 0.06, -0.15))], 0.0065, "cable_grey", 5)
    return p


def pipe_burst():
    """A pipe that comes down through the ceiling, turns, and ends where it burst: the iron torn open and peeled back."""
    p = Piece(15)
    r = 0.044
    p.tube([(-0.26, 0, -0.001), (-0.26, 0, -0.016)], [0.085, 0.080], "enamel_low", 12)
    path = [(-0.26, 0, -0.012), (-0.26, 0, -0.13), (-0.252, 0, -0.170), (-0.225, 0, -0.200), (-0.185, 0, -0.210), (0.08, 0, -0.216)]
    p.tube(path, r, "iron", 10, caps=False)
    p.tube([(-0.195, 0, -0.2095), (-0.125, 0, -0.2115)], 0.057, "rust", 10)
    p.tube([(-0.26, 0, -0.085), (-0.26, 0, -0.125)], 0.056, "rust", 10)
    # Dark inside, then the torn lips, each a bent plate with a point.
    x0, zc = 0.075, -0.216
    n = 10
    p.add([(x0 - 0.02, math.cos(TAU * i / n) * r * 0.96, zc + math.sin(TAU * i / n) * r * 0.96) for i in range(n)], [list(range(n))], "void_beam")
    lips = 4
    for k in range(lips):
        g0, g1 = TAU * (k + 0.04) / lips, TAU * (k + 0.96) / lips
        gm = (g0 + g1) / 2
        long = (0.105, 0.055, 0.125, 0.075)[k]
        flare = (0.070, 0.020, 0.045, 0.085)[k]
        rows = []
        for t, wide in ((0.0, 1.0), (0.45, 0.94), (0.78, (0.50, 0.80, 0.62, 0.44)[k]), (1.0, (0.06, 0.55, 0.14, 0.30)[k])):
            rr = r + flare * t * t
            rows.append((x0 + long * t * (1 - 0.18 * t), rr, wide))
        top, low = [], []
        for x, rr, wide in rows:
            for g in (gm - (gm - g0) * wide, gm, gm + (g1 - gm) * wide):
                top.append((x, math.cos(g) * rr, zc + math.sin(g) * rr))
                low.append((x + 0.002, math.cos(g) * (rr - 0.010), zc + math.sin(g) * (rr - 0.010)))
        m = len(top)
        faces, paints = [], []
        for i in range(len(rows) - 1):
            for j in range(2):
                c = i * 3 + j
                faces += [[c, c + 1, c + 4, c + 3], [m + c, m + c + 3, m + c + 4, m + c + 1]]
                paints += ["iron" if i == 0 else "rust", "rust_low"]
        rim = [0, 3, 6, 9, 10, 11, 8, 5, 2, 1]
        for i in range(len(rim)):
            a, b = rim[i], rim[(i + 1) % len(rim)]
            faces.append([a, b, m + b, m + a])
            paints.append("rust")
        p.add(top + low, faces, paints)
    # The strap that still holds it.
    p.bar([(-0.03, -0.056, -0.004), (-0.03, -0.056, -0.215), (-0.03, -0.030, -0.262), (-0.03, 0.030, -0.262), (-0.03, 0.056, -0.215), (-0.03, 0.056, -0.004)], 0.030, 0.010, "tee_rust", (1, 0, 0))
    return p


# --- on a wall ------------------------------------------------------------------------------------------------------------

def plaster_lath():
    """Plaster fallen off its laths: a crumbled rim standing off the wall, the laths behind it, one snapped."""
    p = Piece(16)
    n = 34
    rad = [(1.0 + 0.16 * math.sin(3 * TAU * i / n + 1.0) + 0.10 * math.sin(5 * TAU * i / n) + p.r.uniform(-0.09, 0.09)) for i in range(n)]
    at = lambda i, k, d: (math.cos(TAU * i / n) * 0.36 * rad[i] * k, d, math.sin(TAU * i / n) * 0.29 * rad[i] * k)
    # The plaster has come away from the laths all round: high where it still hangs, flush where it has gone.
    lip = [max(0.0145, 0.022 + 0.011 * math.sin(2 * TAU * i / n + 0.6) + p.r.uniform(-0.006, 0.006)) for i in range(n)]
    wide = [1.10 + 9.0 * (lip[i] - 0.0135) + p.r.uniform(0.0, 0.10) for i in range(n)]
    k_in = [p.r.uniform(0.80, 0.90) for _ in range(n)]
    rings = [[at(i, wide[i], 0.0) for i in range(n)], [at(i, (wide[i] + 1.0) / 2, lip[i] * 0.55) for i in range(n)], [at(i, k_in[i] + 0.05, lip[i]) for i in range(n)], [at(i, k_in[i], 0.003) for i in range(n)]]
    p.loft(rings, ["plaster", "plaster", "crumb"], (False, False))
    p.add([at(i, 0.91, 0.0032) for i in range(n)], [list(range(n))], "void")
    p.f[-1] = p.f[-1][::-1]
    # Laths across the hole, each cut where the rim is.
    z = -0.262
    k = 0
    while z < 0.27:
        xs = []
        for s in range(-60, 61):
            x = s * 0.0085
            g = math.atan2(z / 0.29, x / 0.36)
            i = (g / TAU * n) % n
            r0 = rad[int(i) % n] * (1 - i % 1) + rad[(int(i) + 1) % n] * (i % 1)
            if math.hypot(x / 0.36, z / 0.29) < r0 * 0.89:
                xs.append(x)
        if xs and max(xs) - min(xs) > 0.08:
            a, b = min(xs), max(xs)
            paint = "lath" if k % 3 else "lath_low"
            d = 0.0085 + 0.002 * (k % 2)
            if k == 6:
                # The snapped one: a stump, and the long part sprung out.
                p.bar([(a, d, z), (a + (b - a) * 0.30, d, z - 0.003)], 0.029, 0.010, paint, (0, 0, 1))
                p.bar([(b, d, z), (b - (b - a) * 0.30, d + 0.004, z - 0.010), (b - (b - a) * 0.56, 0.034, z - 0.040)], 0.029, 0.010, "lath", (0, 0, 1))
            else:
                p.bar([(a, d, z), ((a + b) / 2, d, z + p.r.uniform(-0.003, 0.003)), (b, d, z)], 0.029, 0.010, paint, (0, 0, 1))
        z += 0.0445
        k += 1
    # Lumps still caught between them.
    for x, zz in ((-0.17, -0.10), (0.13, 0.12), (0.06, -0.17)):
        p.slab(shard(p, 0.042, 7), 0.013, Matrix.Translation((x, 0.0265, zz)) @ Matrix.Rotation(math.pi / 2, 4, "X"), "crumb", "plaster", "crumb")
    return p


def paper_sheet():
    """A sheet of wallpaper let go from the top: it has folded over on itself and hangs, its pale back showing; bare wall above."""
    p = Piece(17)
    w = 0.25
    # Where it was: old paste on the wall, up to the ceiling.
    q = [(-w, -0.30), (w, -0.30)] + [(w + p.r.uniform(-0.010, 0.0), -0.30 + 0.80 * t) for t in (0.3, 0.6, 1.0)] + [(-w + p.r.uniform(0.0, 0.010), -0.30 + 0.80 * t) for t in (1.0, 0.7, 0.35)]
    p.slab(q, 0.004, Matrix.Translation((0, 0.004, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X"), "plaster_low", "plaster_low", "plaster_low")
    # The sheet's middle line (out, up): up the wall, over, down, and rolled at its end. One side has come further.
    line = [(0.013, -0.42), (0.015, -0.30), (0.020, -0.18), (0.042, -0.08), (0.072, -0.020), (0.103, -0.012), (0.124, -0.050), (0.128, -0.12), (0.120, -0.22), (0.104, -0.31), (0.098, -0.375), (0.108, -0.415), (0.130, -0.420), (0.142, -0.395), (0.132, -0.372)]
    cols = 5
    front, back = [], []
    for j, (d, z) in enumerate(line):
        a, b = line[max(j - 1, 0)], line[min(j + 1, len(line) - 1)]
        t = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        nrm = Vector((t.y, -t.x))
        s = j / (len(line) - 1)
        for i in range(cols):
            u = i / (cols - 1) * 2 - 1
            wide = w * (1.0 - 0.06 * s * (1 + math.sin(i * 2.1 + j)))
            zz = z + 0.085 * u * min(1.0, max(0.0, (j - 2) / 3)) - (0.03 * (1 - u * u) + 0.018 * math.sin(i * 2.7 + 1.0)) * (s if j > 5 else 0.0)
            dd = d + 0.010 * math.sin(u * 2.4 + 0.6 * j) * min(1.0, j / 4)
            c = Vector((u * wide + 0.02 * s, dd, zz))
            c.y = max(c.y, 0.012)
            front.append(c)
            back.append(c + Vector((0, nrm.x, nrm.y)) * -0.009)
    m = len(front)
    faces, paints = [], []
    for j in range(len(line) - 1):
        for i in range(cols - 1):
            c = j * cols + i
            faces += [[c, c + 1, c + cols + 1, c + cols], [m + c, m + c + cols, m + c + cols + 1, m + c + 1]]
            # `back` was against the wall: past the fold it is the side one sees.
            paints += ["paper", "paper_back"]
    rim = list(range(cols)) + [(j + 1) * cols + cols - 1 for j in range(len(line) - 1)] + [(len(line) - 1) * cols + i for i in range(cols - 2, -1, -1)] + [j * cols for j in range(len(line) - 2, 0, -1)]
    for i in range(len(rim)):
        a, b = rim[i], rim[(i + 1) % len(rim)]
        faces.append([a, b, m + b, m + a])
        paints.append("paper_low")
    p.add(front + back, faces, paints)
    return p


# --- on the floor, against a wall -----------------------------------------------------------------------------------------

def shard(p, size, cut=6):
    n = cut
    a0 = p.r.random() * TAU
    return [(math.cos(a0 + TAU * i / n + p.r.uniform(-0.3, 0.3)) * size * p.r.uniform(0.7, 1.15), math.sin(a0 + TAU * i / n + p.r.uniform(-0.3, 0.3)) * size * p.r.uniform(0.6, 1.0)) for i in range(n)]


def crumbs(p, n, wide, deep, paint):
    for _ in range(n):
        s = p.r.uniform(0.010, 0.022)
        x, y = p.r.uniform(-wide, wide), p.r.uniform(0.05, deep - 0.025)
        g = p.r.random() * TAU
        q = [Vector((x + math.cos(g + TAU * i / 4) * s, y + math.sin(g + TAU * i / 4) * s, 0.0)) for i in range(4)]
        top = [v.lerp(Vector((x, y, 0)), 0.45) + Vector((0, 0, s * p.r.uniform(0.7, 1.1))) for v in q]
        p.loft([q, top], paint, (True, True))


def rest(p, start):
    """What was added since `start`, put down on the floor and off the wall."""
    vs = p.v[start:]
    low, back = min(v.z for v in vs), min(v.y for v in vs)
    for v in vs:
        v.z -= low
        v.y -= min(0.0, back - 0.004)


def tile_heap():
    """Floor tiles come up and pushed into a heap at the foot of a wall: broken, the screed still on their backs."""
    p = Piece(18)
    lay = [(-0.30, 0.115, 0.004, 0.10, 0.03, 0.0), (-0.05, 0.110, 0.004, 0.12, 0.05, -0.04), (0.24, 0.112, 0.004, 0.105, 0.02, 0.05), (-0.17, 0.095, 0.022, 0.11, 0.16, 0.10),
           (0.10, 0.100, 0.024, 0.115, 0.20, -0.09), (0.34, 0.080, 0.020, 0.075, 0.26, 0.12), (-0.02, 0.080, 0.046, 0.10, 0.36, 0.06), (-0.24, 0.070, 0.044, 0.085, 0.42, -0.10), (0.17, 0.066, 0.052, 0.085, 0.50, 0.12)]
    for k, (x, y, z, size, rx, ry) in enumerate(lay):
        n0 = len(p.v)
        p.slab(shard(p, size, 5 + k % 3), 0.013, place(x, y, z, -rx, ry, p.r.uniform(-0.5, 0.5)), "lino", "screed", "lino_low")
        vs = p.v[n0:]
        low = min(v.z for v in vs)
        dy = max(0.0, 0.004 - min(v.y for v in vs)) - max(0.0, max(v.y for v in vs) - 0.215)
        for v in vs:
            v.y = max(0.003, min(0.218, v.y + dy))
            v.z += max(0.0, 0.0 - low) if k > 2 else -low
    # Two standing nearly upright at the wall, behind the rest.
    for x, g in ((-0.10, 0.3), (0.13, -0.2)):
        p.slab([(-0.09, 0.0), (0.085, 0.0), (0.105, 0.075), (0.045, 0.128), (-0.040, 0.112), (-0.10, 0.060)], 0.013, place(x, 0.050, 0.004, math.radians(108), 0, 0) @ Matrix.Rotation(g * 0.1, 4, "Z"), "screed", "lino", "lino_low")
    crumbs(p, 9, 0.42, 0.21, "screed")
    return p


def fallen_panel():
    """The ceiling panel that came down: two broken halves one on the other, a corner, and the rail it fell with."""
    p = Piece(19)
    p.slab([(-0.40, 0.012), (-0.03, 0.010), (0.015, 0.060), (-0.030, 0.100), (0.020, 0.150), (-0.010, 0.212), (-0.39, 0.205), (-0.415, 0.150)], 0.018, place(0, 0, 0.0005), "tile", "tile_back", "crumb")
    p.slab([(-0.14, 0.0), (0.13, 0.0), (0.20, 0.035), (0.185, 0.085), (0.21, 0.125), (0.155, 0.185), (-0.02, 0.192), (-0.07, 0.150), (-0.125, 0.160)], 0.018, place(0.12, 0.215, 0.012, math.radians(147), 0, 0) @ Matrix.Rotation(0.06, 4, "Z"), "tile_back", "tile", "crumb")
    p.slab([(-0.07, -0.05), (0.05, -0.06), (0.075, 0.02), (0.01, 0.055), (-0.055, 0.03)], 0.018, place(0.42, 0.115, 0.0005, 0, 0, 0.7), "tile", "tile_back", "crumb")
    p.bar([(-0.50, 0.165, 0.0265), (-0.28, 0.150, 0.0265), (-0.10, 0.135, 0.0285), (0.02, 0.150, 0.045)], 0.028, 0.014, "tee", (0, 1, 0))
    crumbs(p, 8, 0.46, 0.21, "crumb")
    return p


PIECES = {
    "open_tile": (open_tile, "ceiling"), "panel_hang": (panel_hang, "ceiling"), "cable_loop": (cable_loop, "ceiling"), "light_hang": (light_hang, "ceiling"), "pipe_burst": (pipe_burst, "ceiling"),
    "plaster_lath": (plaster_lath, "wall"), "paper_sheet": (paper_sheet, "wall"), "tile_heap": (tile_heap, "floor"), "fallen_panel": (fallen_panel, "floor"),
}
# How far each kind may reach: down from the ceiling, out of a wall, and up and out on the floor.
CEILING_DOWN, WALL_OUT, FLOOR_UP, FLOOR_OUT = 0.55, 0.155, 0.15, 0.22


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
        plane(sc, "wall", [(-3, 0.001, -3), (3, 0.001, -3), (3, 0.001, 3), (-3, 0.001, 3)], (0.36, 0.42, 0.36))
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
    ways = {"ceiling": ((-0.55, -1.0, -0.62), (0.95, 0.62, -0.42)), "wall": ((-0.75, -1.0, -0.25), (1.0, -0.55, 0.35)), "floor": ((-0.55, -1.0, 0.75), (0.95, -0.75, 0.35))}[kind]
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
                v.y = max(v.y, 0.001)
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
            assert hi[1] <= 0.001 and -lo[1] <= WALL_OUT, name
        else:
            assert hi[1] <= 0.001 and -lo[1] <= FLOOR_OUT and lo[2] >= -0.001 and hi[2] <= FLOOR_UP, name
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True, export_texcoords=False, export_animations=False, export_vertex_color="ACTIVE")
        if folder:
            shots(ob, kind, folder)


main()
