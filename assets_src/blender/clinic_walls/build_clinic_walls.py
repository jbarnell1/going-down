"""Wordless things for the Clinic's bare walls: a gas outlet rail, an X-ray viewer, a fire hose reel, a telephone off its
hook and a blood-pressure dial.

Looks only. Each piece's back is on the wall at y = 0 and it comes out along -Y (Godot +Z), at most DEEP; its middle is
at x = 0 and z = 0. Colours are plain, one a material and no pictures: client/clinic_dress.gd bakes the triangles into the
dressing's own meshes with the material's colour on every corner, so a piece costs no draw and no texture. Few triangles.
Out: godot/assets/props/clinic_walls/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 \
      --python assets_src/blender/clinic_walls/build_clinic_walls.py -- [--only a,b] [--shots DIR]
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "clinic_walls")
DEEP = 0.145
TAU = math.tau

PAINT = {
    "steel": "#a9b0ae", "steel_dark": "#6c7472", "white": "#d3d5cb", "white_low": "#a9aca2", "black": "#1f2121",
    "rubber": "#343836", "red": "#a3271d", "red_dark": "#6e1a14", "brass": "#a8843f", "canvas": "#c3b288",
    "canvas_low": "#9c8d68", "green": "#4c6f63", "green_low": "#38544b", "glass": "#8fb3ad", "yellow": "#c99a2c",
    "blue": "#33527e", "panel": "#c8d2cd", "film": "#182329", "bone": "#8ea6ab", "bone_low": "#4f666d", "skin": "#8b9a94",
    "ivory": "#cdc6ae", "ivory_low": "#a59d86", "mercury": "#c8cccb", "face": "#e4e2d6",
}
MATS = {}


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def mat(name):
    if name not in MATS:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        h = PAINT[name]
        rgb = [lin(int(h[i:i + 2], 16) / 255) for i in (1, 3, 5)]
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*rgb, 1)
        b.inputs["Roughness"].default_value = 0.6
        m.diffuse_color = (*rgb, 1)
        MATS[name] = m
    return MATS[name]


class Piece:
    """Collects faces by paint. Points are (x, out of the wall, up)."""

    def __init__(self):
        self.v, self.f, self.p = [], [], []

    def add(self, pts, faces, paint):
        base = len(self.v)
        self.v += [(x, -d, z) for x, d, z in pts]
        self.f += [[base + i for i in f] for f in faces]
        self.p += [paint] * len(faces)

    def box(self, x, z, w, h, d0, d1, paint, edge=0.0, turn=0.0):
        """A box seen from the front; `edge` cuts its front corners back (a rim that catches the light)."""
        a, b, e = w / 2, h / 2, edge
        c, s = math.cos(turn), math.sin(turn)
        q = lambda u, v, d: (x + u * c - v * s, d, z + u * s + v * c)
        ring = lambda i, d: [q(-a + i, -b + i, d), q(a - i, -b + i, d), q(a - i, b - i, d), q(-a + i, b - i, d)]
        rings = [ring(0, d0), ring(0, d1 - e)] + ([ring(e, d1)] if e else [])
        self.loft(rings, paint, cap=(False, True))

    def loft(self, rings, paint, cap=(True, True)):
        n = len(rings[0])
        pts = [p for r in rings for p in r]
        faces = []
        for k in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append([k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i])
        if cap[0]:
            faces.append(list(range(n))[::-1])
        if cap[1]:
            faces.append([(len(rings) - 1) * n + i for i in range(n)])
        self.add(pts, faces, paint)

    def turned(self, x, z, prof, paint, n=16, a0=0.0):
        """A round thing on an axis straight out of the wall: prof = [(radius, out), ...] from the wall outwards."""
        rings = [[(x + math.cos(a0 + TAU * i / n) * r, d, z + math.sin(a0 + TAU * i / n) * r) for i in range(n)] for r, d in prof]
        self.loft(rings, paint, cap=(False, True))

    def ring(self, x, z, r0, r1, d0, d1, paint, n=16):
        """A flat ring, its faces to the front, inside and outside."""
        def c(r, d):
            return [(x + math.cos(TAU * i / n) * r, d, z + math.sin(TAU * i / n) * r) for i in range(n)]
        self.loft([c(r1, d0), c(r1, d1), c(r0, d1), c(r0, d0)], paint, cap=(False, False))

    def tube(self, path, r, paint, n=6):
        """A round pipe or cord along points (x, out, up)."""
        pts = [Vector(p) for p in path]
        rings = []
        up = None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if up is None:
                up = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            side = t.cross(up).normalized()
            up = side.cross(t).normalized()
            rings.append([tuple(p + (side * math.cos(TAU * k / n) + up * math.sin(TAU * k / n)) * r) for k in range(n)])
        self.loft(rings, paint)

    def build(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        order = []
        for p in self.p:
            if p not in order:
                order.append(p)
        for p in order:
            me.materials.append(mat(p))
        for poly, p in zip(me.polygons, self.p):
            poly.material_index = order.index(p)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        # Every shell is closed but for its back on the wall: outwards is away from the shell's own middle.
        seen = set()
        for f in list(bm.faces):
            if f in seen:
                continue
            shell, todo = [], [f]
            seen.add(f)
            while todo:
                g = todo.pop()
                shell.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h not in seen:
                            seen.add(h)
                            todo.append(h)
            bmesh.ops.recalc_face_normals(bm, faces=shell)
            front = min(shell, key=lambda g: g.calc_center_median().y)
            if front.normal.y > 0.2:
                bmesh.ops.reverse_faces(bm, faces=shell)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        return ob


def spiral(cx, cz, r0, r1, turns, out, n):
    return [(cx + math.cos(TAU * turns * k / n) * (r0 + (r1 - r0) * k / n), out, cz + math.sin(TAU * turns * k / n) * (r0 + (r1 - r0) * k / n)) for k in range(n + 1)]


def curl(a, b, r, turns, n, sag=0.0):
    """A coiled cord from a to b (x, out, up)."""
    out = []
    for k in range(n + 1):
        t = k / n
        x, d, z = [a[i] + (b[i] - a[i]) * t for i in range(3)]
        g = TAU * turns * t
        out.append((x + math.cos(g) * r, d + math.sin(g) * r, z - sag * 4 * t * (1 - t)))
    return out


# --- the pieces ---------------------------------------------------------------------------------------------------------

def gas_rail():
    """The painted rail over a bed: three gas outlets of three colours, a flow tube on the first, its hose looped on a hook."""
    p = Piece()
    p.box(0, 0, 1.06, 0.17, 0, 0.045, "green", 0.008)
    p.box(0, 0.094, 1.10, 0.022, 0, 0.055, "steel", 0.004)
    p.box(0, -0.094, 1.10, 0.022, 0, 0.055, "steel", 0.004)
    for x, c in ((-0.36, "face"), (-0.12, "black"), (0.12, "yellow")):
        p.turned(x, 0, [(0.050, 0.045), (0.050, 0.052), (0.044, 0.056)], "steel", 14)
        p.ring(x, 0, 0.024, 0.040, 0.056, 0.064, c, 14)
        p.turned(x, 0, [(0.020, 0.056), (0.018, 0.060)], "black", 10)
    # The flow meter plugged into the first: a brass body, a glass tube with a black ball at rest, a knob.
    p.turned(-0.36, 0, [(0.019, 0.060), (0.019, 0.090)], "brass", 10)
    p.box(-0.36, 0.0, 0.050, 0.055, 0.078, 0.118, "brass", 0.006)
    p.tube([(-0.36, 0.098, 0.026), (-0.36, 0.098, 0.150)], 0.016, "glass", 8)
    p.tube([(-0.36, 0.098, 0.150), (-0.36, 0.098, 0.166)], 0.019, "brass", 8)
    p.box(-0.36, 0.040, 0.014, 0.014, 0.106, 0.1165, "black")
    p.tube([(-0.335, 0.098, 0.0), (-0.300, 0.098, 0.0)], 0.015, "black", 8)
    # The hose: down from the body, along in a slack loop and up over the hook, its end hanging open.
    path = [(-0.36, 0.098, -0.026), (-0.360, 0.096, -0.10), (-0.345, 0.088, -0.20), (-0.29, 0.075, -0.275), (-0.20, 0.062, -0.30), (-0.10, 0.055, -0.275),
            (-0.02, 0.055, -0.20), (0.03, 0.060, -0.115), (0.075, 0.066, -0.080), (0.115, 0.066, -0.115), (0.128, 0.058, -0.20), (0.122, 0.050, -0.30), (0.130, 0.045, -0.36)]
    p.tube(path, 0.010, "canvas_low", 6)
    p.tube([(0.130, 0.045, -0.355), (0.134, 0.044, -0.395)], 0.014, "black", 6)
    p.tube([(0.075, 0.040, -0.098), (0.075, 0.082, -0.098), (0.075, 0.088, -0.080)], 0.006, "steel_dark", 5)
    # Two switches and a socket at the far end.
    p.box(0.38, 0, 0.20, 0.10, 0.045, 0.054, "ivory", 0.003)
    for x in (0.34, 0.42):
        p.box(x, 0.008, 0.030, 0.048, 0.054, 0.061, "ivory_low", 0.003)
    return p


def film(p, x, z, w, h, tilt, d):
    """A chest on a sheet of film: a spine, ribs, collar bones, and a thing in it that is no part of a chest."""
    c, s = math.cos(tilt), math.sin(tilt)

    def at(u, v):
        return (x + u * c - v * s, z + u * s + v * c)

    p.box(x, z, w, h, d, d + 0.004, "film", 0, tilt)
    e = d + 0.007
    for k in range(9):
        q = at(0, h * (0.36 - 0.088 * k))
        p.box(q[0], q[1], w * 0.075, h * 0.055, d, e, "bone", 0, tilt)

    def bar(pts, thick, paint, up=0.0):
        for a, b in zip(pts, pts[1:]):
            dx, dz = b[0] - a[0], b[1] - a[1]
            n = math.hypot(dx, dz)
            nx, nz = -dz / n * thick / 2, dx / n * thick / 2
            quad = [(a[0] - nx, a[1] - nz), (b[0] - nx, b[1] - nz), (b[0] + nx, b[1] + nz), (a[0] + nx, a[1] + nz)]
            p.add([(*(lambda r: (r[0], e - 0.0006 + up, r[1]))(at(u, v)),) for u, v in quad], [[0, 1, 2, 3]], paint)

    for side in (-1, 1):
        for k in range(6):
            wide = w * (0.27 + 0.035 * min(k, 3))
            top = h * (0.30 - 0.088 * k)
            arc = [(side * w * 0.05, top)] + [(side * (w * 0.05 + wide * math.sin(a)), top + h * 0.030 - h * 0.135 * (1 - math.cos(a)) ) for a in (0.55, 1.05, 1.5)]
            bar(arc, h * 0.022, "bone" if k % 2 == 0 else "skin")
        bar([(side * w * 0.05, h * 0.375), (side * w * 0.22, h * 0.41), (side * w * 0.40, h * 0.385)], h * 0.026, "bone")
    # A pair of scissors, left in low on the left: two rings, two blades a little open.
    u0, v0 = -w * 0.13, -h * 0.235
    for sgn in (-1, 1):
        g = math.radians(-58 + sgn * 15)
        ax = (math.cos(g), math.sin(g))
        cx, cz = u0 - ax[0] * w * 0.20, v0 - ax[1] * w * 0.20
        n, r, up = 8, w * 0.050, 0.003 + 0.0015 * sgn
        bar([(cx + math.cos(TAU * i / n) * r, cz + math.sin(TAU * i / n) * r) for i in range(n + 1)], h * 0.022, "face", up)
        bar([(cx + ax[0] * r, cz + ax[1] * r), (u0 + ax[0] * w * 0.27, v0 + ax[1] * w * 0.27)], h * 0.026, "face", up)


def xray_viewer():
    """A steel box with two pale panes, unlit; a film on the left one, slipped in its clips. The right is empty."""
    p = Piece()
    p.box(0, 0, 0.86, 0.56, 0, 0.085, "white_low", 0.010)
    for x in (-0.205, 0.205):
        p.box(x, 0.015, 0.385, 0.455, 0.080, 0.0865, "panel", 0)
        p.box(x, 0.252, 0.385, 0.026, 0.085, 0.104, "steel", 0.004)
        for u in (-0.12, 0.12):
            p.tube([(x + u, 0.090, 0.236), (x + u, 0.090, 0.226)], 0.008, "black", 6)
        p.box(x, -0.222, 0.385, 0.016, 0.085, 0.100, "steel", 0.003)
    film(p, -0.200, 0.006, 0.300, 0.385, math.radians(-4.5), 0.0875)
    p.box(0.33, -0.255, 0.026, 0.020, 0.085, 0.094, "black", 0.002)
    p.box(0.375, -0.255, 0.026, 0.020, 0.085, 0.094, "red", 0.002)
    return p


def hose_reel():
    """A red reel with its canvas hose wound on it, the brass nozzle in a clip, the valve and its pipe."""
    p = Piece()
    p.turned(0, 0, [(0.26, 0.0), (0.26, 0.016)], "red_dark", 24)
    p.turned(0, 0, [(0.175, 0.016), (0.175, 0.105)], "canvas_low", 20)
    # The hose's last turns, each its own ridge.
    for r in (0.235,):
        for d in (0.036, 0.062, 0.088):
            path = [(math.cos(a) * r, d, math.sin(a) * r) for a in [TAU * i / 18 for i in range(19)]]
            p.tube(path, 0.0155, "canvas" if d != 0.062 else "canvas_low", 5)
    p.ring(0, 0, 0.225, 0.262, 0.100, 0.114, "red", 24)
    for a in range(5):
        g = TAU * a / 5 + 0.31
        p.box(math.cos(g) * 0.135, math.sin(g) * 0.135, 0.20, 0.040, 0.100, 0.112, "red", 0.003, g)
    p.turned(0, 0, [(0.055, 0.100), (0.055, 0.122), (0.040, 0.132)], "red", 14)
    p.turned(0, 0, [(0.022, 0.130), (0.020, 0.142)], "brass", 10)
    # The loose end over the rim, down to the nozzle in its clip.
    p.tube([(0.236, 0.075, 0.02), (0.262, 0.075, -0.06), (0.300, 0.070, -0.13), (0.322, 0.062, -0.20)], 0.0155, "canvas", 6)
    p.tube([(0.322, 0.062, -0.195), (0.330, 0.060, -0.245)], 0.020, "brass", 8)
    p.tube([(0.330, 0.060, -0.240), (0.346, 0.058, -0.335)], 0.013, "brass", 8)
    p.box(0.333, -0.255, 0.066, 0.022, 0, 0.082, "steel_dark", 0.003)
    # The pipe and the valve's wheel.
    p.tube([(-0.32, 0.045, 0.345), (-0.32, 0.045, 0.020), (-0.30, 0.045, 0.0), (-0.24, 0.045, 0.0)], 0.019, "red", 8)
    p.turned(-0.32, 0.17, [(0.034, 0.020), (0.034, 0.072)], "brass", 10)
    p.ring(-0.32, 0.17, 0.036, 0.052, 0.082, 0.096, "red", 14)
    for g in (0.4, 0.4 + math.pi / 2):
        p.box(-0.32, 0.17, 0.085, 0.012, 0.084, 0.093, "red", 0, g)
    p.turned(-0.32, 0.17, [(0.012, 0.070), (0.012, 0.098)], "brass", 8)
    return p


def telephone():
    """A house telephone with a dial. The receiver hangs on its cord."""
    p = Piece()
    p.box(0, 0, 0.215, 0.285, 0, 0.018, "black", 0.003)
    p.box(0, -0.010, 0.190, 0.235, 0.018, 0.090, "ivory", 0.018)
    p.box(0, 0.128, 0.200, 0.030, 0.018, 0.070, "ivory", 0.006)
    for x in (-0.066, 0.066):
        p.box(x, 0.133, 0.026, 0.040, 0.066, 0.108, "ivory_low", 0.006)
    p.box(0, 0.133, 0.050, 0.016, 0.066, 0.080, "black", 0.003)
    p.turned(0, -0.022, [(0.068, 0.088), (0.068, 0.094)], "ivory_low", 20)
    p.turned(0, -0.022, [(0.062, 0.094), (0.060, 0.103)], "black", 20)
    for k in range(10):
        g = math.radians(60 + 27 * k)
        p.turned(math.cos(g) * 0.043, -0.022 + math.sin(g) * 0.043, [(0.0105, 0.1025), (0.0095, 0.1050)], "face", 7)
    p.turned(0, -0.022, [(0.022, 0.103), (0.021, 0.107)], "face", 12)
    # The cord from its foot, and the receiver at its end, turned a little.
    a, b = (-0.070, 0.055, -0.128), (-0.040, 0.060, -0.272)
    p.tube(curl(a, b, 0.0100, 5, 35), 0.0048, "black", 4)
    x0, z0, g = -0.032, -0.380, math.radians(8)
    q = lambda u, v, d: (x0 + u * math.cos(g) - v * math.sin(g), d, z0 + u * math.sin(g) + v * math.cos(g))
    p.tube([q(0.0, 0.080, 0.070), q(0.0, 0.045, 0.092), q(0.0, -0.045, 0.092), q(0.0, -0.080, 0.070)], 0.0165, "ivory", 8)
    for v in (0.086, -0.086):
        cx, _, cz = q(0, v, 0)
        p.turned(cx, cz, [(0.020, 0.022), (0.031, 0.030), (0.031, 0.056), (0.020, 0.074)], "ivory", 12)
        p.turned(cx, cz, [(0.021, 0.0225), (0.021, 0.020)], "black", 10)
    return p


def pressure_dial():
    """The blood-pressure dial over an examination couch, its cuff and bulb in a wire basket below."""
    p = Piece()
    p.box(0, 0.02, 0.10, 0.30, 0, 0.020, "steel_dark", 0.004)
    p.turned(0, 0.115, [(0.100, 0.012), (0.100, 0.052), (0.092, 0.062)], "black", 22)
    p.turned(0, 0.115, [(0.086, 0.0625), (0.086, 0.0640)], "face", 22)
    for k in range(13):
        g = math.radians(225 - 270 * k / 12)
        long = 0.020 if k % 3 == 0 else 0.011
        r = 0.078 - long / 2
        p.box(math.cos(g) * r, 0.115 + math.sin(g) * r, long, 0.004, 0.063, 0.0652, "black", 0, g)
    # The needle: well past the red, with nobody in the cuff.
    for k in range(4):
        g = math.radians(-45 + 13 * k + 6)
        p.box(math.cos(g) * 0.050, 0.115 + math.sin(g) * 0.050, 0.012, 0.013, 0.063, 0.0650, "red", 0, g)
    g = math.radians(-26)
    p.box(math.cos(g) * 0.024, 0.115 + math.sin(g) * 0.024, 0.074, 0.006, 0.0655, 0.0675, "red_dark", 0, g)
    p.turned(0, 0.115, [(0.010, 0.064), (0.009, 0.071)], "black", 10)
    # The basket, the cuff rolled in it, the bulb over the rim.
    for z in (-0.105, -0.165, -0.225):
        p.tube([(-0.115, 0.004, z), (-0.115, 0.125, z), (0.115, 0.125, z), (0.115, 0.004, z)], 0.0054, "steel", 5)
    for x in (-0.115, -0.069, -0.023, 0.023, 0.069, 0.115):
        p.tube([(x, 0.125, -0.103), (x, 0.125, -0.228), (x, 0.010, -0.228)], 0.0048, "steel", 4)
    p.tube([(-0.095, 0.064, -0.172), (0.070, 0.064, -0.172)], 0.050, "blue", 12)
    p.tube([(0.070, 0.064, -0.172), (0.074, 0.064, -0.172)], 0.034, "rubber", 10)
    p.tube([(-0.02, 0.030, 0.012), (-0.045, 0.060, -0.04), (-0.055, 0.080, -0.09), (-0.050, 0.075, -0.13)], 0.0062, "rubber", 6)
    p.tube([(0.02, 0.030, 0.012), (0.075, 0.070, -0.03), (0.135, 0.100, -0.075), (0.152, 0.105, -0.15), (0.150, 0.100, -0.205)], 0.0062, "rubber", 6)
    p.tube([(0.150, 0.100, -0.200), (0.150, 0.100, -0.222), (0.150, 0.100, -0.250), (0.150, 0.100, -0.285), (0.150, 0.100, -0.300)][:2], 0.010, "brass", 7)
    rings = [[(0.150 + math.cos(TAU * i / 9) * r, 0.100 + math.sin(TAU * i / 9) * r, z) for i in range(9)] for r, z in ((0.010, -0.222), (0.024, -0.240), (0.028, -0.262), (0.022, -0.288), (0.008, -0.300))]
    p.loft(rings, "rubber")
    return p


PIECES = {"gas_rail": gas_rail, "xray_viewer": xray_viewer, "hose_reel": hose_reel, "telephone": telephone, "pressure_dial": pressure_dial}


def shot(ob, path):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 720, 620
    sc.view_settings.view_transform = "Standard"
    wall = bpy.data.meshes.new("wall")
    wall.from_pydata([(-3, 0.001, -3), (3, 0.001, -3), (3, 0.001, 3), (-3, 0.001, 3)], [], [[0, 1, 2, 3]])
    wo = bpy.data.objects.new("wall", wall)
    wm = bpy.data.materials.new("w")
    wm.use_nodes = True
    wm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.36, 0.42, 0.40, 1)
    wall.materials.append(wm)
    sc.collection.objects.link(wo)
    la = bpy.data.lights.new("l", "AREA")
    la.energy, la.size = 26, 0.8
    lo = bpy.data.objects.new("l", la)
    lo.location = (0.5, -1.4, 1.5)
    lo.rotation_euler = (Vector((0, 0, 0)) - lo.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(lo)
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.1, 0.11, 0.12, 1)
    lo_, hi = [Vector([f(v.co[i] for v in ob.data.vertices) for i in range(3)]) for f in (min, max)]
    mid = (lo_ + hi) / 2
    size = max(hi.x - lo_.x, hi.z - lo_.z)
    cam = bpy.data.cameras.new("c")
    cam.lens = 50
    co = bpy.data.objects.new("c", cam)
    co.location = mid + Vector((-0.42, -1.0, 0.18)).normalized() * size * 1.9
    co.rotation_euler = (mid - co.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else list(PIECES)
    shots = args[args.index("--shots") + 1] if "--shots" in args else ""
    os.makedirs(OUT, exist_ok=True)
    for name in only:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS.clear()
        ob = PIECES[name]().build(name)
        lo = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
        assert -lo[1] <= DEEP and hi[1] <= 1e-6, f"{name}: {-lo[1]:.3f} deep, {hi[1]:.3f} into the wall"
        print(f"{name}: {len(ob.data.polygons)} triangles, x {lo[0]:.3f}..{hi[0]:.3f}, up {lo[2]:.3f}..{hi[2]:.3f}, out {-lo[1]:.3f}")
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True, export_texcoords=False, export_animations=False)
        if shots:
            shot(ob, os.path.join(shots, name + ".png"))


main()
