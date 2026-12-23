"""The dispensary: a locked steel medicine cabinet with three picture drums and a pull handle, and the six pictures.

Looks only. Frames (client/lens_lock_view.gd stands them): the cabinet's back is on the wall at y = 0 and it comes out
along -Y (Godot +Z), its foot at z = 0, its middle at x = 0. Its door is a roller shutter of SLATS steel slats (a door on hinges would swing
through whoever pulls the handle): a slat's origin is its middle, and the view runs them up a track and back under the
lid; the lowest is the lip, with the grip. A drum's origin is its axis, which lies along x, face 0 to the front; the handle's is its pivot.
The envelope and the carton stand about their middles.
The pictures are drawn once, as outlines (PICTURES): raised in enamel on the drums' faces here, and as the sheet
godot/assets/props/dispensary/pictures.png for the paintings on the wall (six cells of 256: white on clear); sign.png is the little lamp painted over them.
Out: godot/assets/props/dispensary/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/dispensary/build_dispensary.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, run  # noqa: E402
from shapes import R, T, ball  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "dispensary")
PI = math.pi
TAU = math.tau

kit.PAINTS.update({
    "white": ("#c9ccbf", 0.05, 0.60, "#5b4a3c", 0.45),
    "white_in": ("#8d948a", 0.06, 0.20, "#5b4a3c", 0.35),
    "cross_red": ("#96342a", 0.10, 0.65, "#c9ccbf", 0.30),
    "brass": ("#b08a45", 0.09, 0.35, "#6f5228", 0.25),
    "brass_dark": ("#6f5630", 0.09, 0.30, "#b08a45", 0.30),
    "face": ("#d8d4c2", 0.05, 0.25, "#8a7a58", 0.20),
    "mark": ("#26302e", 0.06, 0.15, "#8a7a58", 0.0),
    "black": ("#1b1c1b", 0.08, 0.30, "#6d6f6c", 0.10),
    "chrome_w": ("#9aa3a3", 0.10, 0.30, "#6b4a33", 0.35),
    "shelf_glass": ("#6f8a80", 0.05, 0.0, "#6f8a80", 0.20),
    "bottle_a": ("#5a3a1e", 0.08, 0.0, "#5a3a1e", 0.10),
    "bottle_b": ("#3f5f58", 0.08, 0.0, "#3f5f58", 0.10),
    "manila": ("#b8935a", 0.07, 0.35, "#7a5a30", 0.15),
    "manila_flap": ("#a17e49", 0.07, 0.35, "#7a5a30", 0.20),
    "wax": ("#8c1f18", 0.08, 0.10, "#4a0f0b", 0.10),
    "juice": ("#c9882f", 0.05, 0.15, "#7a5a30", 0.10),
    "orange": ("#d9661c", 0.06, 0.0, "#d9661c", 0.05),
    "leaf": ("#4c6b34", 0.05, 0.0, "#4c6b34", 0.05),
    "carton_top": ("#cfc9b4", 0.05, 0.10, "#8a7a58", 0.10),
    "tag": ("#cfc6a6", 0.05, 0.0, "#cfc6a6", 0.15),
})

# --- the pictures: closed outlines in a square from -1 to 1, y up; a list of (outline, holes) ---------------------------


def _circle(cx, cy, r, n=28, ry=None, a0=0.0):
    return [(cx + math.cos(a0 + TAU * k / n) * r, cy + math.sin(a0 + TAU * k / n) * (ry or r)) for k in range(n)]


def _cross():
    a, b = 0.27, 0.82
    return [([(-a, -b), (a, -b), (a, -a), (b, -a), (b, a), (a, a), (a, b), (-a, b), (-a, a), (-b, a), (-b, -a), (-a, -a)], [])]


def _eye():
    n = 18
    top = [(-0.92 + 1.84 * k / n, 0.56 * math.sin(PI * k / n) ** 0.85) for k in range(n + 1)]
    low = [(0.92 - 1.84 * k / n, -0.50 * math.sin(PI * k / n) ** 0.85) for k in range(1, n)]
    lid = top + low
    inner = [(x * 0.80, y * 0.68) for x, y in lid]
    return [(lid, [inner[::-1]]), (_circle(0, 0.01, 0.27), [])]


def _drop():
    pts = [(0.0, 0.90)]
    for k in range(25):
        a = math.radians(38 - 256 * k / 24)
        pts.append((math.cos(a) * 0.54, -0.30 + math.sin(a) * 0.54))
    return [(pts[:1] + pts[1:], [])]


def _tooth():
    half = [(0.0, 0.56), (0.18, 0.66), (0.42, 0.74), (0.64, 0.66), (0.74, 0.42), (0.70, 0.14), (0.56, -0.14), (0.50, -0.46), (0.42, -0.74), (0.31, -0.84), (0.22, -0.74), (0.18, -0.44), (0.12, -0.20), (0.0, -0.12)]
    return [([(x, y) for x, y in half] + [(-x, y) for x, y in half[-2:0:-1]], [])]


def _heart():
    pts = []
    for k in range(44):
        t = TAU * k / 44
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 19.5, y / 19.5 + 0.10))
    return [(pts, [])]


def _bone():
    # Laid corner to corner: a shaft and two knuckles at each end.
    r, off, ln, w = 0.225, 0.185, 0.60, 0.135
    pts = []
    for s in (1, -1):
        cx = s * ln
        for e in (1, -1):
            c = (cx, -e * s * off)
            start, stop = ((-150, 60) if e > 0 else (-60, 150))
            for k in range(13):
                a = math.radians(start + (stop - start) * k / 12) + (0 if s > 0 else PI)
                pts.append((c[0] + math.cos(a) * r, c[1] + math.sin(a) * r))
        pts.append((cx - s * 0.20, s * w))
        pts.append((-cx + s * 0.20, s * w))
    q = math.radians(38)
    return [([(x * math.cos(q) - y * math.sin(q), x * math.sin(q) + y * math.cos(q)) for x, y in pts], [])]


def _torch():
    # A hand lamp pointing down, and its light: the sign over the paintings, not one of the six.
    out = [([(-0.17, 0.90), (0.17, 0.90), (0.17, 0.30), (0.38, 0.02), (-0.38, 0.02), (-0.17, 0.30)], [])]
    for x0, x1 in ((-0.34, -0.72), (0.0, 0.0), (0.34, 0.72)):
        out.append(([(x0 - 0.06, -0.20), (x0 + 0.06, -0.20), (x1 + 0.07, -0.82), (x1 - 0.07, -0.82)], []))
    return out


PICTURES = (("cross", _cross), ("eye", _eye), ("drop", _drop), ("tooth", _tooth), ("heart", _heart), ("bone", _bone))


def _inside(px, py, poly):
    x = np.array([p[0] for p in poly])
    y = np.array([p[1] for p in poly])
    odd = np.zeros(px.shape, dtype=bool)
    j = len(poly) - 1
    for i in range(len(poly)):
        hit = ((y[i] > py) != (y[j] > py)) & (px < (x[j] - x[i]) * (py - y[i]) / (y[j] - y[i] + 1e-12) + x[i])
        odd ^= hit
        j = i
    return odd


def sheet(path, pictures=PICTURES, cell=256, over=4):
    """The pictures in a row, white on clear, brushed: the paint is thin at the ends of the strokes."""
    n = cell * over
    grid = (np.arange(n) + 0.5) / n * 2.3 - 1.15
    px, py = np.meshgrid(grid, grid)
    rng = np.random.default_rng(6)
    out = np.zeros((cell, cell * len(pictures), 4), dtype=np.float32)
    for i, (_, make) in enumerate(pictures):
        # A hand painted them: the edge wanders.
        wx = 0.012 * np.sin(px * 9 + i) + 0.008 * np.sin(py * 23 + 2 * i)
        wy = 0.012 * np.sin(py * 11 + 2 * i) + 0.008 * np.sin(px * 19 + i)
        m = np.zeros(px.shape, dtype=bool)
        for poly, holes in make():
            a = _inside(px + wx, py + wy, poly)
            for h in holes:
                a &= ~_inside(px + wx, py + wy, h)
            m |= a
        a = m.reshape(cell, over, cell, over).mean(axis=(1, 3)).astype(np.float32)
        streak = np.repeat(rng.random((cell, cell // 16)), 16, axis=1)
        for _ in range(3):
            streak = (streak + np.roll(streak, 1, 1) + np.roll(streak, -1, 1)) / 3
        out[:, i * cell:(i + 1) * cell, 3] = a * (0.84 + 0.16 * streak)
    out[:, :, :3] = 1.0
    img = bpy.data.images.new("pictures", cell * len(pictures), cell, alpha=True)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def picture(p, i, size, paint, thick, xf):
    """Picture i standing in the x-z plane, raised out along -Y by `thick`."""
    from mathutils import Vector
    from mathutils.geometry import tessellate_polygon
    for poly, holes in PICTURES[i][1]():
        loops = [[Vector((x * size, 0.0, y * size)) for x, y in loop] for loop in [poly] + holes]
        flat = [v for loop in loops for v in loop]
        tri = tessellate_polygon(loops)
        n = len(flat)
        verts = [(v.x, -thick, v.z) for v in flat] + [(v.x, 0.004, v.z) for v in flat]
        faces = [tuple(t) for t in tri] + [tuple(k + n for k in reversed(t)) for t in tri]
        a = 0
        for loop in loops:
            m = len(loop)
            faces += [(a + k, a + (k + 1) % m, a + (k + 1) % m + n, a + k + n) for k in range(m)]
            a += m
        p.add(verts, faces, paint, False, xf)


# --- the pieces ---------------------------------------------------------------------------------------------------------

W, D, H = 0.96, 0.36, 0.86
AXES = (-0.27, 0.0, 0.27)
DRUM_R, DRUM_W, DRUM_Z, DRUM_Y = 0.100, 0.170, 0.197, 0.27
# The drums rest with the face that counts tipped up 30 degrees, at a standing player's eye, and a window is as tall as that
# one face: nobody has to ask which of two pictures it means. MID is the middle of the windows.
MID = DRUM_Z + 0.043
SILL = 0.420   # above this the cabinet is hollow, behind its door


def done(p):
    return finish(p, centre=False)


def cabinet():
    """The case: enamelled steel, hollow above the drums, two glass shelves with next to nothing left on them."""
    p = Piece("cabinet")
    hw, t = W / 2, 0.018
    for s in (-1, 1):
        p.slab((s * hw, -D + 0.018, 0.0), (s * (hw - t), 0.0, H), "white", 0.004)
    p.slab((-hw + t, -0.012, 0.0), (hw - t, -0.001, H), "white_in")
    for z in (0.0, SILL - t, H - t):
        p.slab((-hw + t - 0.002, -D + 0.020, z), (hw - t + 0.002, -0.010, z + t), "white", 0.003)
    # The front below the door: a plate with three windows for the drums, each with a brass surround.
    f = -D + 0.030
    zs = (DRUM_Z - 0.002, DRUM_Z + 0.094)
    p.slab((-hw + t, f, t), (hw - t, f + 0.012, zs[0]), "white", 0.002)
    p.slab((-hw + t, f, zs[1]), (hw - t, f + 0.012, SILL - t), "white", 0.002)
    edges = [-hw + t] + [x + s * (DRUM_W / 2 + 0.009) for x in AXES for s in (-1, 1)] + [hw - t]
    for a, b in zip(edges[0::2], edges[1::2]):
        p.slab((a, f, zs[0] - 0.002), (b, f + 0.012, zs[1] + 0.002), "white", 0.002)
    p.slab((-hw + t, f + 0.200, t), (hw - t, f + 0.206, SILL - t), "black")
    for x in AXES:
        a, b = x - DRUM_W / 2 - 0.013, x + DRUM_W / 2 + 0.013
        for x0, x1, z0, z1 in ((a - 0.012, a, zs[0] - 0.012, zs[1] + 0.012), (b, b + 0.012, zs[0] - 0.012, zs[1] + 0.012), (a, b, zs[0] - 0.012, zs[0]), (a, b, zs[1], zs[1] + 0.012)):
            p.slab((x0, f - 0.008, z0), (x1, f + 0.004, z1), "brass", 0.003)
        # The chin under the window, over the drum's front edge.
        ring = [(f + 0.004, DRUM_Z - 0.075), (-0.366, DRUM_Z - 0.052), (-0.382, DRUM_Z - 0.034), (-0.382, DRUM_Z - 0.006), (f + 0.004, DRUM_Z - 0.006)]
        p.loft([[(x_, y, z) for y, z in ring] for x_ in (a, b)], "white", False)
        p.slab((a, -0.387, DRUM_Z - 0.010), (b, -0.372, DRUM_Z - 0.001), "brass", 0.003)
        # A pointer each side at the height that counts.
        for s in (-1, 1):
            q = x + s * (DRUM_W / 2 + 0.030)
            v = [(q + s * 0.010, f - 0.007, MID + 0.016), (q + s * 0.010, f - 0.007, MID - 0.016), (q - s * 0.014, f - 0.007, MID)]
            v += [(a_, f + 0.002, c) for a_, _, c in v]
            p.add(v, [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "cross_red")
    # The handle's boss.
    p.lathe([(0.034, 0.0), (0.034, 0.012), (0.026, 0.020), (0.015, 0.022), (0.015, 0.030)], "brass", 20, T(0.400, f, 0.24) @ R(90, "X"))
    # A bead round the door's opening, the hinges' halves, a lamp-black lining.
    for s in (-1, 1):
        p.slab((s * (hw - t), -D + 0.022, SILL + 0.002), (s * (hw - t - 0.010), -D + 0.034, H - t - 0.002), "white", 0.002)
    # The housing the shutter rolls into.
    p.slab((-hw + t, -D + 0.024, 0.796), (hw - t, -D + 0.036, H - t), "white", 0.003)
    # Glass shelves; what the last person left.
    for z in (0.565, 0.705):
        p.slab((-hw + t, -D + 0.070, z), (hw - t, -0.014, z + 0.008), "shelf_glass", 0.002)
        for x in (-0.44, 0.44):
            p.slab((x - 0.010, -D + 0.080, z - 0.010), (x + 0.010, -0.014, z), "chrome_w")

    def bottle(x, y, z, r, h, paint):
        q = T(x, y, z)
        p.lathe([(0.0, 0.0), (r, 0.0), (r, h * 0.62), (r * 0.42, h * 0.76), (r * 0.42, h * 0.86)], paint, 14, q)
        p.lathe([(0.0, h * 0.84), (r * 0.52, h * 0.84), (r * 0.52, h), (0.0, h)], "black", 12, q)
        p.slab((-r * 0.62, -r * 1.02, h * 0.16), (r * 0.62, -r * 0.72, h * 0.50), "tag", 0.0, 1, q)
    bottle(-0.380, -0.110, 0.713, 0.026, 0.092, "bottle_a")
    bottle(-0.315, -0.085, 0.713, 0.026, 0.092, "bottle_a")
    bottle(0.350, -0.100, 0.573, 0.031, 0.110, "bottle_b")
    q = T(0.255, -0.120, 0.573 + 0.026) @ R(24, "Z") @ R(90, "X")
    p.lathe([(0.0, -0.05), (0.026, -0.05), (0.026, 0.014), (0.011, 0.030), (0.011, 0.040), (0.0, 0.040)], "bottle_a", 14, q)
    p.box((-0.350, -0.130, 0.592), (0.110, 0.080, 0.038), "white", 0.006, 2)
    return done(p)


SLATS, SLAT_H = 10, 0.0418   # sim and view: client/dangers/lens_lock_view.gd


def _slat(p):
    w = W / 2 - 0.022
    n = 7
    # Rolled steel: proud in its middle, a groove where it hooks into the next.
    ring = [(-0.0065 * math.sin(PI * k / (n - 1)) - 0.0015, (k / (n - 1) - 0.5) * (SLAT_H - 0.0022)) for k in range(n)]
    ring += [(0.0035, z) for z in (ring[-1][1], 0.0, ring[0][1])]
    p.loft([[(x, y, z) for y, z in ring] for x in (-w, w)], "white", False)


def slat():
    """One slat of the shutter."""
    p = Piece("slat")
    _slat(p)
    return done(p)


def lip():
    """The shutter's lowest slat: a brass grip and the plate the lock's tongue holds."""
    p = Piece("lip")
    _slat(p)
    for s in (-1, 1):
        p.lathe([(0.009, 0.0), (0.009, 0.004), (0.005, 0.006), (0.005, 0.017)], "brass", 12, T(s * 0.075, -0.006, 0.002) @ R(90, "X"))
    p.tube([(-0.088, -0.024, 0.002), (0.088, -0.024, 0.002)], [0.0055, 0.0055], "brass", 10)
    p.slab((W / 2 - 0.105, -0.0125, -0.013), (W / 2 - 0.045, -0.004, 0.013), "brass", 0.003)
    return done(p)


def drum():
    """A six-sided drum on a level axle: brass ends with a milled edge, a picture in black enamel on each face."""
    p = Piece("drum")
    hw = DRUM_W / 2
    flat = DRUM_R * math.cos(PI / 6)
    n = 6
    ring = [(math.cos(PI / 6 + TAU * k / n) * DRUM_R, math.sin(PI / 6 + TAU * k / n) * DRUM_R) for k in range(n)]
    v = [(x, a, b) for x in (-hw + 0.012, hw - 0.012) for a, b in ring]
    p.add(v, [(k, (k + 1) % n, (k + 1) % n + n, k + n) for k in range(n)] + [tuple(reversed(range(n))), tuple(range(n, 2 * n))], "brass_dark")
    for k in range(n):
        # Face k to the front after k presses; a press turns the front face down towards the player's feet.
        q = R(-60 * k, "X")
        p.slab((-hw + 0.016, -flat - 0.0030, -DRUM_R * 0.440), (hw - 0.016, -flat + 0.004, DRUM_R * 0.440), "face", 0.002, 1, q)
        picture(p, k, 0.0385, "mark", 0.0058, q @ T(0, -flat, 0))
    for s in (-1, 1):
        x = s * (hw - 0.006)
        m = 36
        rim = [[(x + s * dx, math.cos(TAU * k / m) * r * (1 + (0.022 if k % 2 else 0.0)), math.sin(TAU * k / m) * r * (1 + (0.022 if k % 2 else 0.0))) for k in range(m)] for dx, r in ((-0.007, 0.098), (0.0, 0.101), (0.006, 0.098))]
        p.loft(rim if s > 0 else rim[::-1], "brass", False)
        p.lathe([(0.020, 0.0), (0.016, 0.010), (0.0, 0.012)], "brass_dark", 12, T(x + s * 0.004, 0, 0) @ R(90 * s, "Y"))
    return done(p)


def handle():
    """The pull: a cranked steel arm with a red ball."""
    p = Piece("handle")
    p.lathe([(0.0, -0.004), (0.020, -0.004), (0.022, 0.004), (0.020, 0.016), (0.0, 0.018)], "chrome_w", 16, R(90, "X"))
    p.tube([(0, -0.010, 0.0), (0, -0.018, 0.045), (0, -0.030, 0.120), (0, -0.030, 0.150)], [0.0095, 0.0090, 0.0080, 0.0075], "chrome_w", 10, 0.03, 4)
    ball(p, (0, -0.030, 0.166), 0.023, "cross_red", None, 16, 9)
    return done(p)


def envelope():
    """What the shutter was hiding: a stuffed pay envelope, its flap sealed with red wax. Its middle at the origin."""
    p = Piece("envelope")
    w, h = 0.105, 0.065
    n = 9
    front, back = [], []
    for j in range(n):
        for i in range(n):
            u, v = i / (n - 1) * 2 - 1, j / (n - 1) * 2 - 1
            fat = (1 - u ** 4) * (1 - v ** 4)
            front.append((u * w, -0.002 - 0.011 * fat, v * h))
            back.append((u * w, 0.002, v * h))
    q = lambda i, j: j * n + i
    faces = [(q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1)) for j in range(n - 1) for i in range(n - 1)]
    m = n * n
    faces += [tuple(k + m for k in reversed(fc)) for fc in faces]
    rim = [q(i, 0) for i in range(n)] + [q(n - 1, j) for j in range(1, n)] + [q(i, n - 1) for i in range(n - 2, -1, -1)] + [q(0, j) for j in range(n - 2, 0, -1)]
    faces += [(rim[(k + 1) % len(rim)], rim[k], rim[k] + m, rim[(k + 1) % len(rim)] + m) for k in range(len(rim))]
    p.add(front + back, faces, "manila", True)
    # The flap: a shallow V folded over it, and the seal on its point.
    rows, cols = 7, 9
    top, low = [], []
    for j in range(rows):
        v = 0.99 - 1.07 * j / (rows - 1)
        half = 0.985 * (1 - j / (rows - 1)) + 0.02
        for i in range(cols):
            u = (i / (cols - 1) * 2 - 1) * half
            y = -0.002 - 0.011 * (1 - u ** 4) * (1 - v ** 4)
            top.append((u * w, y - 0.0028, v * h))
            low.append((u * w, y + 0.001, v * h))
    q = lambda i, j: j * cols + i
    m = rows * cols
    faces = [(q(i, j), q(i, j + 1), q(i + 1, j + 1), q(i + 1, j)) for j in range(rows - 1) for i in range(cols - 1)]
    faces += [tuple(k + m for k in reversed(fc)) for fc in faces]
    rim = [q(0, j) for j in range(rows)] + [q(i, rows - 1) for i in range(1, cols)] + [q(cols - 1, j) for j in range(rows - 2, -1, -1)] + [q(i, 0) for i in range(cols - 2, 0, -1)]
    faces += [(rim[(k + 1) % len(rim)], rim[k], rim[k] + m, rim[(k + 1) % len(rim)] + m) for k in range(len(rim))]
    p.add(top + low, faces, "manila_flap", False)
    p.lathe([(0.017, 0.0), (0.018, 0.003), (0.013, 0.006), (0.011, 0.0045), (0.0, 0.0045)], "wax", 14, T(0, -0.0150, 0.0) @ R(90, "X"))
    return done(p)


def carton():
    """A small juice carton, the kind the shop sells: an orange on it, its folded top, a bent straw."""
    p = Piece("carton")
    w, d, h = 0.035, 0.025, 0.044
    p.slab((-w, -d, -0.060), (w, d, h - 0.012), "juice", 0.002)
    p.slab((-w, -d, h - 0.012), (w, d, h), "carton_top", 0.001)
    v = [(-w, -d, h), (w, -d, h), (w, d, h), (-w, d, h), (-w, -0.003, h + 0.020), (w, -0.003, h + 0.020), (w, 0.003, h + 0.020), (-w, 0.003, h + 0.020)]
    p.add(v, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], "carton_top")
    p.slab((-w, -0.0035, h + 0.018), (w, 0.0035, h + 0.030), "carton_top", 0.001)
    p.lathe([(0.0195, 0.0), (0.0195, 0.0016), (0.0, 0.0016)], "orange", 18, T(0, -d, -0.020) @ R(90, "X"))
    p.slab((-0.004, -d - 0.0022, 0.0005), (0.012, -d, 0.006), "leaf", 0.0, 1)
    p.tube([(0.018, -0.012, h - 0.004), (0.018, -0.012, h + 0.034), (0.034, -0.018, h + 0.046)], [0.0028, 0.0028, 0.0028], "carton_top", 8)
    return done(p)


PIECES = {"envelope": (envelope, 256), "carton": (carton, 256), "cabinet": (cabinet, 1024), "slat": (slat, 256), "lip": (lip, 256), "drum": (drum, 512), "handle": (handle, 256)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    sheet(os.path.join(OUT, "pictures.png"))
    sheet(os.path.join(OUT, "sign.png"), (("torch", _torch),))
    run(PIECES, OUT)
