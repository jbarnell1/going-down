"""The Clinic's furniture, modelled by hand from numbers (MD1, 21 Dec 2026).

Nine pieces in worn hospital enamel, tube steel and vinyl. Each keeps the footprint and height its rules give it
(sim/furniture.gd KINDS, client/annex_view.gd hide_boxes), so what blocks, hides and is searched is unchanged:
    clinic_bed      the ward bed you hide under: clear to the floor between its legs, its back raised
    clinic_cabinet  the louvred cabinet you hide in: the gaps between its slats where they were
    side_table, drawers_low, cabinet_tall   their drawer is where a search draws one pulled out (z 0.37 to 0.53,
                    0.47 to 0.63 in the tall one), their tops flat (things stand on them)
    chair_waiting, chair_desk, gurney, wheelchair
Out: godot/assets/props/<name>.glb, one mesh, one material, one picture. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/clinic/build_clinic.py \
      -- [--only a,b] [--draft] [--shots DIR]

--draft skips the bake (paint colours only, for shape work) and writes no glb. --shots renders each piece.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from kit import Piece, bake, finish, rounded  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "props")
PI = math.pi


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


# --- the bed (hide frame: its head at -X, the side you crawl in at +Y, the wall at -Y) ------------------


def bed_line(x):
    """The height the bed's back lifts the mattress by at x: flat to the hips, then up to the head."""
    t = max(0.0, min(1.0, (-0.22 - x) / 0.70))
    return 0.27 * (t * t * (3 - 2 * t) * 0.45 + t * 0.55)


# The bed stands on the wall's middle line, so the wall's own thickness hides its last centimetres: its frame's far side
# stands this far from its middle, clear of the wall's face.
BW = 0.350


def clinic_bed():
    p = Piece("clinic_bed")
    r = 0.019
    mid, span = (0.405 - BW) / 2, 0.405 + BW
    for x, top in ((-0.985, 1.0), (0.985, 0.85)):
        # An end: one bent tube from castor to castor, a panel in it, a bar under the panel.
        p.tube([(x, -BW, 0.42), (x, -BW, top - r), (x, 0.405, top - r), (x, 0.405, 0.42)], r, "enamel", 9, 0.10, 5)
        # The legs are thick and dark: pale and thin they vanished against the walls, and the bed seemed to float.
        for y in (-BW, 0.405):
            p.lathe([(0.025, 0.105), (0.025, 0.505), (0.021, 0.515)], "leg", 9, T(x, y, 0))
        p.box((x, mid, (0.55 + top - 0.075) / 2), (0.016, span - 0.065, top - 0.075 - 0.55), "enamel_green", 0.004)
        p.tube([(x, -BW, 0.53), (x, 0.40, 0.53)], 0.012, "enamel", 7)
        p.tube([(x, -BW, top - 0.062), (x, 0.40, top - 0.062)], 0.009, "chrome", 6)
        for y in (-BW, 0.405):
            p.castor(x * 0.985, y * 0.99, 0.042, 0.13, "steel", turn=(PI - 0.5 if y > 0 else 0.4), width=0.022)
    # The frame: angle-iron sides, straps under the mattress (what you look up at from the floor).
    for y in (-BW - 0.02, 0.425):
        p.box((0, y, 0.475), (1.95, 0.008, 0.05), "enamel", 0.002)
        p.box((0, y * 0.955, 0.453), (1.95, 0.036, 0.006), "enamel")
    for x in (-0.94, -0.22, 0.45, 0.94):
        p.box((x, 0, 0.462), (0.032, 0.83, 0.022), "steel")
    for i in range(7):
        p.box((0.0, -0.33 + i * 0.11, 0.478), (1.88, 0.024, 0.004), "steel_dark")
    for i in range(12):
        p.box((-0.84 + i * 0.153, 0, 0.483), (0.02, 0.80, 0.004), "steel_dark")
    # The back's lifting frame and its prop, a ratchet at the side.
    for y in (-0.36, 0.36):
        p.tube([(x, y, 0.497 + bed_line(x)) for x in (-0.20, -0.36, -0.55, -0.75, -0.93)], 0.010, "steel", 6)
        p.tube([(-0.60, y, 0.475), (-0.78, y, 0.475 + bed_line(-0.78))], 0.008, "steel", 6)
    # The winding handle at the foot, folded in under the end.
    p.tube([(0.90, 0.10, 0.462), (1.0, 0.10, 0.462), (1.0, 0.10, 0.50), (1.018, 0.10, 0.50)], 0.007, "chrome", 6, 0.01, 2)

    # The mattress, bent up at the back.
    def ring(x, w, t, grow=0.0, rr=0.05, z0=0.49):
        s = (bed_line(x + 0.01) - bed_line(x - 0.01)) / 0.02
        n = Vector((-s, 0, 1)).normalized()
        base = Vector((x, 0, z0 + bed_line(x)))
        return [base + Vector((0, 1, 0)) * a + n * (b + t / 2) for a, b in rounded(w + grow, t + grow, rr)]

    xs = [-0.945 + 1.89 * i / 26 for i in range(27)]
    secs = [ring(xs[0] - 0.004, 0.78, 0.075, rr=0.03, z0=0.515)]
    secs += [ring(x, 0.84, 0.13) for x in xs]
    secs.append(ring(xs[-1] + 0.004, 0.78, 0.075, rr=0.03, z0=0.515))
    p.loft(secs, "ticking")

    # The bedclothes: a sheet over the top half, the blanket over the rest, hung unevenly down both sides.
    def cloth(x0, x1, n, out, hang, paint, folds, seed, tuck_end=False):
        import random
        rnd = random.Random("bed:%s:%d" % (paint, seed))
        ph = [rnd.uniform(0, 6.28) for _ in range(6)]
        rows = []
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            lift = bed_line(x)
            row = []
            m = 16
            for j in range(m + 1):
                v = 2 * j / m - 1
                side = 1 if v > 0 else -1
                a = abs(v)
                slope = (bed_line(x + 0.01) - bed_line(x - 0.01)) / 0.02
                top_z = 0.49 + 0.13 * math.sqrt(1 + slope * slope) + lift + out
                half = 0.42 + out
                if a < 0.66:
                    y = side * half * (a / 0.66) * 0.955
                    z = top_z
                    z += folds * (math.sin(x * 9 + v * 3 + ph[0]) + math.sin(x * 4.3 - v * 7 + ph[1]) + 0.6 * math.sin(x * 17 + v * 11 + ph[2])) * (1 - (a / 0.66) ** 4)
                else:
                    t = (a - 0.66) / 0.34
                    drop = hang + 0.022 * math.sin(x * 5 + side * 1.7 + ph[3]) + 0.012 * math.sin(x * 13 + ph[4] * side)
                    c = min(1.0, t / 0.28)
                    y = side * (half * 0.955 + half * 0.045 * math.sin(c * PI / 2))
                    y += side * 0.007 * math.sin(x * 21 + ph[5] + side) * t
                    y = max(-0.449, min(0.449, y))
                    z = top_z - 0.018 * (1 - math.cos(c * PI / 2)) - max(0.0, t - 0.28) / 0.72 * drop
                row.append((x, y, z))
            rows.append(row)
        k = len(rows[0])
        verts = [v for r_ in rows for v in r_]
        faces = []
        for i in range(len(rows) - 1):
            for j in range(k - 1):
                faces.append((i * k + j, (i + 1) * k + j, (i + 1) * k + j + 1, i * k + j + 1))
        # A second skin just inside, so its hem has an edge and nothing is see-through from below.
        off = len(verts)
        for r_ in rows:
            for (x, y, z) in r_:
                verts.append((x, y * 0.985, z - 0.006 if abs(y) < 0.40 else z))
        for i in range(len(rows) - 1):
            for j in range(k - 1):
                faces.append((off + i * k + j, off + i * k + j + 1, off + (i + 1) * k + j + 1, off + (i + 1) * k + j))
        for i in range(len(rows) - 1):
            faces.append((i * k, off + i * k, off + (i + 1) * k, (i + 1) * k))
            faces.append((i * k + k - 1, (i + 1) * k + k - 1, off + (i + 1) * k + k - 1, off + i * k + k - 1))
        for j in range(k - 1):
            faces.append((j, j + 1, off + j + 1, off + j))
            e = (len(rows) - 1) * k
            faces.append((e + j, off + e + j, off + e + j + 1, e + j + 1))
        p.add(verts, faces, paint, True)

    cloth(-0.948, 0.955, 20, 0.007, 0.110, "sheet", 0.0012, 1)
    cloth(-0.16, 0.950, 20, 0.021, 0.055, "blanket", 0.0045, 2)
    cloth(-0.27, -0.10, 5, 0.032, 0.066, "sheet", 0.0030, 3)
    # The pillow, dented where a head was.
    s = math.degrees(math.atan((bed_line(-0.60) - bed_line(-0.80)) / -0.20))
    p.pillow((0.40, 0.62, 0.15), "pillow", (12, 14), 0.42, T(-0.715, 0.02, 0.688 + bed_line(-0.715)) @ R(s, "Y") @ R(4, "Z"), 0.22, 4)
    # The rail on the open side, let down on its posts.
    for x in (-0.42, 0.13, 0.68):
        p.box((x, 0.437, 0.66), (0.022, 0.008, 0.40), "steel")
    p.tube([(-0.50, 0.437, 0.66), (-0.50, 0.437, 0.86), (0.76, 0.437, 0.86), (0.76, 0.437, 0.66)], 0.011, "chrome", 7, 0.06, 4)
    p.tube([(-0.50, 0.437, 0.70), (0.76, 0.437, 0.70)], 0.009, "chrome", 6)
    # The chart on the foot end.
    c = T(1.0, -0.12, 0.70) @ R(90, "Z")
    p.box((0, -0.006, 0), (0.22, 0.006, 0.29), "strap", 0.002, xf=c)
    p.box((0, -0.0105, -0.012), (0.195, 0.003, 0.25), "paper", xf=c)
    p.box((0, -0.013, 0.132), (0.08, 0.008, 0.022), "chrome", xf=c)
    for i in range(6):
        p.box((-0.01, -0.0125, 0.075 - i * 0.030), (0.14 - 0.02 * (i % 3), 0.001, 0.005), "ink", xf=c)
    return finish(p, centre=False)


# --- the cabinet you hide in (hide frame: its doors at +Y, the wall at -Y) -----------------------------------


def clinic_cabinet():
    p = Piece("clinic_cabinet")
    f = R(180, "Z")  # drawn with its doors at -Y, then turned about
    E, D = "enamel_green", "enamel_dark"
    p.slab((-0.45, 0.268, 0.06), (0.45, 0.30, 1.97), E, 0.004, xf=f)
    for s in (-1, 1):
        p.slab((s * 0.45, -0.275, 0.06), (s * 0.424, 0.285, 1.97), E, 0.005, xf=f)
        # Pressed ribs on the sides and a row of vents.
        for y in (-0.13, 0.13):
            p.box((s * 0.4505, y, 1.0), (0.006, 0.16, 1.55), E, 0.0029, xf=f)
    p.slab((-0.45, -0.288, 1.955), (0.45, 0.30, 2.0), E, 0.012, 2, xf=f)
    p.slab((-0.43, -0.255, 0.0), (0.43, 0.285, 0.075), D, 0.004, xf=f)
    p.slab((-0.425, -0.27, 0.075), (0.425, 0.27, 0.088), "inside", xf=f)
    # Inside: a back panel, a hat shelf over your head, a rail with two hooks.
    p.slab((-0.423, 0.262, 0.09), (0.423, 0.268, 1.955), "inside", xf=f)
    p.slab((-0.423, -0.05, 1.79), (0.423, 0.262, 1.805), "inside", xf=f)
    p.tube([(-0.42, 0.10, 1.735), (0.42, 0.10, 1.735)], 0.010, "chrome", 7, xf=f)
    for x in (-0.25, 0.21):
        p.tube([(x, 0.10, 1.745), (x, 0.10, 1.70), (x, 0.055, 1.67), (x, 0.055, 1.70)], 0.004, "chrome", 5, 0.02, 3, xf=f)
    # Two doors: a frame, a pressed panel to the knees, slats above it. The gaps stay where the eye looks out.
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.006, s * 0.422))
        # The stiles that meet in the middle are thin: they stand right in front of your eyes in there.
        inner, outer = (x0, x1) if s > 0 else (x1, x0)
        p.slab((inner, -0.300, 0.085), (inner + s * 0.011, -0.274, 1.95), E, 0.003, xf=f)
        p.slab((outer, -0.300, 0.085), (outer - s * 0.034, -0.274, 1.95), E, 0.004, xf=f)
        p.slab((x0, -0.299, 0.085), (x1, -0.275, 0.13), E, 0.003, xf=f)
        p.slab((x0, -0.299, 1.915), (x1, -0.275, 1.95), E, 0.003, xf=f)
        p.slab((x0 + 0.008, -0.292, 0.12), (x1 - 0.008, -0.280, 0.58), E, xf=f)
        mx = (x0 + x1) / 2
        p.tube([(mx - 0.14, -0.293, 0.17), (mx + 0.14, -0.293, 0.17), (mx + 0.14, -0.293, 0.53), (mx - 0.14, -0.293, 0.53)], 0.006, E, 5, 0.03, 3, closed=True, xf=f)
        for i in range(13):
            z = 0.645 + i * 0.1
            blade = f @ T(mx - s * 0.008, -0.288, z) @ R(-9, "X")
            p.box((0, 0, 0), (x1 - x0 - 0.034, 0.007, 0.050), E, 0.0028, xf=blade)
            p.box((0, -0.008, -0.0225), (x1 - x0 - 0.034, 0.012, 0.004), E, xf=blade)
        for z in (0.30, 1.05, 1.72):
            p.lathe([(0.008, z - 0.045), (0.008, z + 0.045)], "steel", 7, f @ T(s * 0.437, -0.284, 0))
        # The handle: a plate and a lever.
        p.box((s * 0.024, -0.303, 1.12), (0.040, 0.006, 0.17), "steel_dark", 0.002, xf=f)
        p.tube([(s * 0.024, -0.303, 1.15), (s * 0.024, -0.322, 1.15), (s * 0.024, -0.322, 1.065)], 0.0085, "steel_dark", 6, 0.01, 2, xf=f)
    p.box((-0.215, -0.3035, 1.93), (0.10, 0.004, 0.026), "paper", xf=f)
    p.box((-0.22, -0.306, 1.931), (0.06, 0.001, 0.006), "ink", xf=f)
    for sx in (-1, 1):
        for y in (-0.24, 0.27):
            p.lathe([(0.018, 0.0), (0.018, 0.02)], "rubber", 8, f @ T(sx * 0.40, y, 0))
    return finish(p, centre=False)


# --- the plain pieces (front at -Y) -------------------------------------------------------------------------


def side_table():
    p = Piece("side_table")
    w, d, h = 0.627, 0.512, 0.62
    x, y = 0.262, 0.215
    p.slab((-0.285, -0.250, h - 0.030), (0.285, 0.250, h), "lino", 0.008, 2)
    p.slab((-x, -y, 0.115), (x, 0.235, h - 0.028), "enamel", 0.006)
    # Its drawer, then its door.
    p.tray_front(-0.248, 0.248, 0.372, 0.530, -y, "enamel")
    p.pull((0, -y - 0.018, 0.463), 0.13, out=0.026)
    p.tray_front(-0.248, 0.248, 0.130, 0.360, -y, "enamel")
    p.pull((0.17, -y - 0.018, 0.315), 0.07, out=0.026)
    for z in (0.17, 0.32):
        p.lathe([(0.006, z - 0.022), (0.006, z + 0.022)], "steel", 6, T(-0.254, -y - 0.012, 0))
    # A towel rail down one side.
    p.tube([(x, -0.17, 0.50), (0.306, -0.17, 0.50), (0.306, 0.17, 0.50), (x, 0.17, 0.50)], 0.0075, "chrome", 7, 0.025, 3)
    p.tube([(-x, -0.12, 0.40), (-0.306, -0.12, 0.40), (-0.306, 0.12, 0.40), (-x, 0.12, 0.40)], 0.0075, "chrome", 7, 0.025, 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.castor(sx * 0.232, sy * 0.185, 0.030, 0.12, "steel", turn=0.7 * sx + (PI if sy < 0 else 0), width=0.018)
    return finish(p, (w, d, h))


def drawers_low():
    p = Piece("drawers_low")
    w, d, h = 1.147, 0.459, 0.85
    x, yb, yf = 0.555, 0.215, -0.195
    p.slab((-0.5735, -0.2295, h - 0.034), (0.5735, 0.2295, h), "lino", 0.008, 2)
    p.slab((-x, yf, 0.10), (x, yb, h - 0.032), "enamel_green", 0.006)
    p.slab((-0.52, -0.165, 0.02), (0.52, 0.19, 0.102), "enamel_dark", 0.004)
    # Four drawers across, the second from the floor where a search pulls one out; each with two cup pulls and a card.
    for z0, z1 in ((0.115, 0.358), (0.370, 0.530), (0.542, 0.672), (0.684, 0.806)):
        p.tray_front(-0.535, 0.535, z0, z1, yf, "enamel_green", 0.012)
        mz = (z0 + z1) / 2
        for sx in (-0.31, 0.31):
            xf = T(sx, yf - 0.018, mz + 0.004)
            p.lathe([(0.0, 0.0), (0.030, 0.0), (0.028, 0.012), (0.016, 0.021), (0.0, 0.023)], "chrome", 12, xf @ R(90, "X") @ Matrix.Diagonal((1.35, 0.62, 1, 1)))
            p.box((0, -0.010, -0.017), (0.060, 0.018, 0.006), "steel_dark", xf=xf)
        p.card((0, yf - 0.019, mz + 0.004))
    for sx in (-1, 1):
        p.box((sx * (x + 0.001), 0.01, 0.46), (0.006, 0.30, 0.56), "enamel_green", 0.0028)
        for sy in (-0.13, 0.155):
            p.lathe([(0.020, 0.0), (0.020, 0.022)], "rubber", 8, T(sx * 0.47, sy, 0))
    return finish(p, (w, d, h))


def cabinet_tall():
    p = Piece("cabinet_tall")
    w, d, h = 0.894, 0.559, 1.90
    x, yb, yf = 0.438, 0.27, -0.235
    E = "enamel"
    # The carcass, open behind its upper doors.
    p.slab((-0.447, -0.27, h - 0.035), (0.447, 0.2795, h), E, 0.010, 2)
    p.slab((-x, 0.248, 0.09), (x, yb, h - 0.03), E)
    for s in (-1, 1):
        p.slab((s * x, yf, 0.09), (s * (x - 0.022), yb, h - 0.03), E, 0.004)
    p.slab((-0.415, yf + 0.004, 0.09), (0.415, 0.25, 0.655), E)
    p.slab((-0.42, yf + 0.03, 0.0), (0.42, 0.25, 0.092), "enamel_dark", 0.004)
    p.slab((-0.416, 0.242, 0.655), (0.416, 0.249, h - 0.034), "inside")
    shelves = (0.655, 0.93, 1.205, 1.48)
    for z in shelves[1:]:
        p.slab((-0.416, -0.17, z - 0.012), (0.416, 0.243, z), "inside")
        p.box((0, -0.172, z - 0.008), (0.832, 0.004, 0.020), "chrome")
    # The doors' frames: the glass is long gone.
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.004, s * 0.434))
        z0, z1 = 0.662, h - 0.045
        for a in (x0, x1 - 0.036):
            p.slab((a, yf - 0.022, z0), (a + 0.036, yf, z1), E, 0.005)
        for z in (z0, z1 - 0.036):
            p.slab((x0, yf - 0.021, z), (x1, yf, z + 0.036), E, 0.004)
        p.box(((x0 + x1) / 2, yf - 0.011, 1.25), (x1 - x0 - 0.06, 0.012, 0.012), E)
        for z in (0.78, 1.72):
            p.lathe([(0.007, z - 0.035), (0.007, z + 0.035)], "steel", 7, T(s * 0.440, yf - 0.010, 0))
        # The lower doors.
        p.tray_front(x0, x1, 0.105, 0.455, yf, E, 0.012)
        p.pull((s * 0.075, yf - 0.018, 0.40), 0.075, out=0.024)
    p.box((0.030, yf - 0.026, 1.22), (0.022, 0.005, 0.11), "chrome", 0.002)
    p.tube([(0.030, yf - 0.026, 1.24), (0.030, yf - 0.038, 1.24), (0.030, yf - 0.038, 1.17)], 0.006, "chrome", 6, 0.008, 2)
    # The drawer a search pulls out.
    p.tray_front(-0.432, 0.432, 0.468, 0.645, yf, E, 0.012)
    p.pull((-0.20, yf - 0.018, 0.557), 0.11, out=0.024)
    p.pull((0.20, yf - 0.018, 0.557), 0.11, out=0.024)
    p.card((0, yf - 0.019, 0.557))
    # What is left on the shelves.
    rnd = p.rng
    for si, z in enumerate(shelves):
        at = -0.37
        while at < 0.36:
            if rnd.random() < 0.30:
                at += rnd.uniform(0.05, 0.13)
                continue
            y = rnd.uniform(-0.06, 0.07)
            if rnd.random() < 0.66:
                r = rnd.uniform(0.022, 0.040)
                hh = rnd.uniform(0.09, 0.19)
                paint = rnd.choice(["amber", "amber", "glass_green", "porcelain"])
                p.lathe([(r * 0.92, 0), (r, 0.006), (r, hh * 0.66), (r * 0.42, hh * 0.82), (r * 0.42, hh * 0.92), (r * 0.52, hh * 0.92), (r * 0.52, hh)], paint, 9, T(at + r, y, z))
                p.lathe([(r * 1.025, hh * 0.16), (r * 1.025, hh * 0.52)], "paper", 9, T(at + r, y, z))
                at += 2 * r + rnd.uniform(0.008, 0.03)
            else:
                bw, bh, bd = rnd.uniform(0.07, 0.15), rnd.uniform(0.05, 0.13), rnd.uniform(0.08, 0.14)
                xf = T(at + bw / 2, y, z + bh / 2) @ R(rnd.uniform(-9, 9), "Z")
                p.box((0, 0, 0), (bw, bd, bh), rnd.choice(["paper", "strap", "enamel_dark"]), 0.002, xf=xf)
                p.box((0, -bd / 2 - 0.001, 0), (bw * 0.6, 0.002, bh * 0.4), "porcelain", xf=xf)
                at += bw + rnd.uniform(0.012, 0.04)
    return finish(p, (w, d, h))


def pad(p, w, d, t, paint, xf, r=0.05, dome=0.012, piping=None):
    """An upholstered pad lying flat: rounded corners, a soft edge, its top a little domed. Centred on its base."""
    def ring(gr, z):
        return [Vector((a, b, z)) for a, b in rounded(w + gr, d + gr, r + gr / 2, 4)]
    secs = [ring(-0.022, 0.0), ring(0.0, t * 0.22), ring(0.0, t * 0.62), ring(-0.014, t * 0.90), ring(-0.05, t)]
    secs.append([Vector((a.x * 0.55, a.y * 0.55, t + dome)) for a in ring(-0.05, t)])
    p.loft(secs, paint, True, True, xf)
    if piping:
        p.tube([(a, b, t * 0.62) for a, b in rounded(w + 0.002, d + 0.002, r, 4)], 0.005, piping, 5, closed=True, xf=xf)


def chair_waiting():
    p = Piece("chair_waiting")
    r = 0.0115
    for s in (-1, 1):
        x = s * 0.2195
        # One bent tube a side: front foot, up, back along the seat, down to the back foot; the back's post by itself.
        p.tube([(x, -0.185, 0.012), (x, -0.165, 0.425), (x * 0.985, 0.135, 0.405), (x, 0.200, 0.012)], r, "chrome", 8, 0.05, 4)
        p.tube([(x * 0.985, 0.02, 0.412), (x * 0.985, 0.142, 0.408), (x * 0.90, 0.196, 0.835)], r, "chrome", 8, 0.05, 4)
        for y in (-0.185, 0.200):
            p.lathe([(0.016, 0.0), (0.016, 0.03)], "rubber", 8, T(x * 0.985, y, 0))
    p.tube([(-0.21, -0.162, 0.405), (0.21, -0.162, 0.405)], 0.009, "chrome", 7)
    p.tube([(-0.21, 0.135, 0.400), (0.21, 0.135, 0.400)], 0.009, "chrome", 7)
    p.tube([(-0.215, -0.178, 0.17), (0.215, -0.178, 0.17)], 0.007, "chrome", 6)
    pad(p, 0.425, 0.375, 0.052, "vinyl", T(0, -0.022, 0.416) @ R(-3, "X"), 0.055, 0.012, "vinyl_dark")
    # The backrest, curved round you.
    secs = []
    for i in range(11):
        u = 2 * i / 10 - 1
        hh = 0.215 * (1 - 0.10 * u ** 4)
        base = T(u * 0.205, 0.165 - 0.028 * u * u, 0.725) @ R(-7, "X") @ R(u * 14, "Z")
        secs.append([base @ Vector((0, a, b)) for a, b in rounded(0.036 * (1 - 0.35 * u ** 6), hh, 0.016, 3)])
    p.loft(secs, "vinyl")
    for x in (-0.13, 0.13):
        p.lathe([(0.0, 0.0), (0.008, 0.0), (0.006, 0.004), (0.0, 0.005)], "chrome", 8, T(x, 0.139, 0.745) @ R(83, "X"))
    return finish(p, (0.462, 0.425, 0.85))


def chair_desk():
    p = Piece("chair_desk")
    # A typist's chair: five feet, a screw column, a round-cornered seat and one pad for the small of the back.
    for i in range(5):
        a = -PI / 2 + i * 2 * PI / 5
        c, s = math.cos(a), math.sin(a)
        L = 0.255
        p.tube([(c * 0.02, s * 0.02, 0.135), (c * 0.12, s * 0.12, 0.122), (c * L, s * L, 0.086)], [0.019, 0.017, 0.012], "steel_dark", 8)
        p.castor(c * L, s * L, 0.027, 0.09, "steel_dark", turn=a + 1.1 + i, width=0.020)
    p.lathe([(0.034, 0.10), (0.036, 0.12), (0.036, 0.165), (0.026, 0.18), (0.026, 0.285), (0.017, 0.29), (0.017, 0.41)], "steel_dark", 12)
    for i in range(6):
        p.ring((0, 0, 0.305 + i * 0.016), (0, 0, 1), 0.0175, 0.003, "steel", 12, 4)
    p.lathe([(0.0, 0.0), (0.05, 0.0), (0.055, 0.012), (0.05, 0.024), (0.0, 0.024)], "steel_dark", 14, T(0, 0, 0.375))
    p.box((0, 0.02, 0.412), (0.28, 0.24, 0.022), "steel_dark", 0.005)
    pad(p, 0.415, 0.385, 0.066, "vinyl", T(0, -0.022, 0.424), 0.10, 0.016, "vinyl_dark")
    # The lever under the seat.
    p.tube([(0.04, -0.03, 0.40), (0.205, -0.05, 0.395)], 0.005, "chrome", 6)
    p.lathe([(0.0, -0.012), (0.010, -0.008), (0.010, 0.008), (0.0, 0.012)], "rubber", 8, T(0.212, -0.051, 0.395) @ R(90, "Y"))
    # The back's flat steel stem, bent up behind the seat.
    stem = [(0.07, 0.402), (0.19, 0.402), (0.232, 0.425), (0.243, 0.47), (0.232, 0.62), (0.220, 0.80)]
    secs = [[Vector((sx * 0.024, y + (t if i > 2 else 0.0), z + (0.0 if i > 2 else t))) for sx, t in ((-1, -0.004), (1, -0.004), (1, 0.004), (-1, 0.004))] for i, (y, z) in enumerate(stem)]
    p.loft(secs, "steel_dark", False)
    p.lathe([(0.0, 0.0), (0.024, 0.0), (0.024, 0.014), (0.017, 0.018), (0.017, 0.032), (0.0, 0.034)], "rubber", 10, T(0, 0.226, 0.70) @ R(-90, "X"))
    secs = []
    for i in range(13):
        u = 2 * i / 12 - 1
        hh = 0.285 * (1 - 0.16 * abs(u) ** 3.5)
        base = T(u * 0.198, 0.190 - 0.045 * u * u, 0.852) @ R(-5, "X") @ R(u * 20, "Z")
        secs.append([base @ Vector((0, a, b)) for a, b in rounded(0.056 * (1 - 0.45 * abs(u) ** 7), hh, 0.026, 4)])
    p.loft(secs, "vinyl")
    return finish(p, (0.551, 0.517, 1.0))


def gurney():
    p = Piece("gurney")
    # Its front, and its push handles, at -Y.
    w2, L2 = 0.295, 0.86
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * w2, sy * 0.72
            p.castor(x, y, 0.074, 0.22, "steel", turn=(0.35 * sx) + (PI if sy < 0 else 0), width=0.030)
            p.lathe([(0.024, 0.195), (0.030, 0.20), (0.030, 0.212), (0.022, 0.218)], "rubber", 10, T(x, y, 0))
            p.tube([(x, y, 0.21), (x, y, 0.66)], 0.017, "chrome", 9)
    # The tray underneath, with what was left on it.
    p.slab((-0.285, -0.70, 0.262), (0.285, 0.70, 0.276), "steel", 0.003)
    p.tube([(-w2, -0.72, 0.29), (w2, -0.72, 0.29), (w2, 0.72, 0.29), (-w2, 0.72, 0.29)], 0.010, "chrome", 7, 0.02, 3, closed=True)
    p.lathe([(0.0, 0), (0.045, 0.0), (0.056, 0.012), (0.056, 0.44), (0.045, 0.50), (0.018, 0.53), (0.018, 0.56), (0.0, 0.56)], "enamel_dark", 12, T(-0.17, 0.10, 0.333) @ R(-90, "X"))
    p.lathe([(0.014, 0.0), (0.014, 0.05)], "chrome", 8, T(-0.17, 0.655, 0.333) @ R(-90, "X"))
    p.lathe([(0.022, 0.0), (0.022, 0.018)], "red", 9, T(-0.17, 0.675, 0.345))
    for y in (0.24, 0.48):
        p.box((-0.17, y, 0.305), (0.13, 0.03, 0.055), "strap", 0.004)
    for i, (sx, sy) in enumerate(((0.30, 0.40), (0.285, 0.385), (0.29, 0.375))):
        p.box((0.09, -0.36, 0.300 + i * 0.045), (sx, sy, 0.043), ("blanket", "sheet", "blanket")[i], 0.016, 2, T(0, 0, 0) @ R(1.5 * i, "Z"), True)
    # The bed frame and its deck, raised a little at the head.
    p.tube([(-0.30, -L2, 0.685), (0.30, -L2, 0.685), (0.30, L2 + 0.05, 0.685), (-0.30, L2 + 0.05, 0.685)], 0.017, "chrome", 8, 0.07, 4, closed=True)
    p.slab((-0.285, -0.84, 0.688), (0.285, 0.89, 0.700), "steel", 0.003)
    for y in (-0.72, 0.0, 0.72):
        p.tube([(-w2, y, 0.655), (w2, y, 0.655)], 0.012, "chrome", 7)
    for sx in (-1, 1):
        p.tube([(sx * 0.27, -0.70, 0.29), (sx * 0.27, 0.0, 0.655)], 0.008, "steel", 6)
        p.tube([(sx * 0.27, 0.70, 0.29), (sx * 0.27, 0.0, 0.655)], 0.008, "steel", 6)

    def lift(y):
        t = max(0.0, min(1.0, (y - 0.32) / 0.55))
        return 0.085 * t * t * (3 - 2 * t)

    secs = []
    ys = [-0.835 + 1.72 * i / 22 for i in range(23)]
    for i, y in enumerate([ys[0] - 0.004] + ys + [ys[-1] + 0.004]):
        end = i in (0, 24)
        ww, tt = (0.50, 0.04) if end else (0.565, 0.085)
        secs.append([Vector((-a, y, 0.702 + 0.0425 + lift(y) + b)) for a, b in rounded(ww, tt, 0.018 if end else 0.034, 3)])
    p.loft(secs, "vinyl_dark")
    # A sheet left on it, slid half off one side, and the straps lying across.
    import random
    rnd = random.Random("gurney:sheet")
    ph = [rnd.uniform(0, 6.28) for _ in range(6)]
    rows = []
    n, m = 16, 16
    for i in range(n + 1):
        y = -0.52 + 1.08 * i / n
        row = []
        skew = 0.05 * math.sin(y * 3 + 0.7)
        for j in range(m + 1):
            s = -0.40 + 0.96 * j / m + skew
            top = 0.702 + 0.085 + lift(y) + 0.006
            wr = 0.008 * (math.sin(y * 13 + s * 8 + ph[0]) + math.sin(y * 6 - s * 15 + ph[1]) + 0.7 * math.sin(y * 24 + s * 5 + ph[2]))
            if -0.26 < s < 0.262:
                x, z = s, top + max(0.0, 0.008 + wr)
            else:
                e = 0.262 if s > 0 else -0.26
                o = abs(s) - abs(e)
                c = min(1.0, o / 0.05)
                side = 1 if s > 0 else -1
                x = e + side * (0.034 * math.sin(c * PI / 2) + 0.010 * math.sin(y * 19 + ph[3] * side) * min(1.0, o * 6))
                z = top + 0.006 - 0.034 * (1 - math.cos(c * PI / 2)) - max(0.0, o - 0.05) * (1.0 + 0.10 * math.sin(y * 9 + ph[4]))
            row.append((x, y + 0.012 * math.sin(s * 9 + ph[5]), z))
        rows.append(row)
    k = m + 1
    verts = [v for r_ in rows for v in r_] + [(x - (0.005 if x > 0.27 else -0.005 if x < -0.265 else 0.0), y, z - (0.005 if abs(x) < 0.27 else 0.0)) for r_ in rows for x, y, z in r_]
    off = k * (n + 1)
    faces = []
    for i in range(n):
        for j in range(m):
            a = i * k + j
            faces.append((a, a + 1, a + k + 1, a + k))
            faces.append((off + a, off + a + k, off + a + k + 1, off + a + 1))
        faces.append((i * k, (i + 1) * k, off + (i + 1) * k, off + i * k))
        faces.append((i * k + m, off + i * k + m, off + (i + 1) * k + m, (i + 1) * k + m))
    for j in range(m):
        faces.append((j, off + j, off + j + 1, j + 1))
        e = n * k
        faces.append((e + j, e + j + 1, off + e + j + 1, off + e + j))
    p.add(verts, faces, "sheet", True)
    for y0 in (-0.64, 0.66):
        z = 0.702 + 0.085 + lift(y0)
        pts = [(-0.315, y0, 0.690), (-0.300, y0, z - 0.012), (-0.262, y0, z + 0.004), (0.0, y0 + 0.01, z + 0.006), (0.262, y0, z + 0.004), (0.300, y0, z - 0.012), (0.315, y0, 0.690)]
        secs = [[Vector((x, y - 0.022, zz - 0.002)), Vector((x, y + 0.022, zz - 0.002)), Vector((x, y + 0.022, zz + 0.003)), Vector((x, y - 0.022, zz + 0.003))] for x, y, zz in pts]
        p.loft(secs, "strap", False)
        p.box((0.05, y0 + 0.008, z + 0.012), (0.045, 0.058, 0.007), "chrome", 0.002)
        p.box((0.05, y0 + 0.008, z + 0.014), (0.022, 0.034, 0.007), "strap")
    # The drop sides: one up, one let down.
    for sx, up in ((-1, True), (1, False)):
        x = sx * 0.345
        z0, z1 = (0.70, 0.90) if up else (0.44, 0.64)
        p.tube([(x, -0.45, z0), (x, -0.45, z1), (x, 0.52, z1), (x, 0.52, z0)], 0.0105, "chrome", 7, 0.05, 4)
        p.tube([(x, -0.45, (z0 + z1) / 2), (x, 0.52, (z0 + z1) / 2)], 0.008, "chrome", 6)
        for y in (-0.45, 0.035, 0.52):
            p.tube([(sx * 0.30, y, 0.685), (x, y, 0.685), (x, y, z1 if up else z0)], 0.008, "steel", 6, 0.012, 2)
    # Push handles, and the sockets for a drip stand.
    for sx in (-1, 1):
        p.tube([(sx * 0.255, -0.84, 0.685), (sx * 0.255, -0.90, 0.80), (sx * 0.255, -0.925, 0.935), (sx * 0.255, -0.955, 0.935)], 0.012, "chrome", 8, 0.05, 3)
        p.lathe([(0.0175, 0.0), (0.0175, 0.09), (0.012, 0.095)], "rubber", 9, T(sx * 0.255, -0.876, 0.935) @ R(90, "X"))
        p.lathe([(0.015, 0.66), (0.015, 0.745)], "steel", 8, T(sx * 0.262, 0.935, 0))
    p.tube([(-0.255, -0.918, 0.88), (0.255, -0.918, 0.88)], 0.010, "chrome", 7)
    return finish(p, (0.733, 1.95, 0.953))


def wheelchair():
    p = Piece("wheelchair")
    r = 0.0115
    Rw = 0.285
    ax = (0.10, Rw + 0.012)  # the big wheels' axle: y, z
    for s in (-1, 1):
        x = s * 0.222
        # The side frame: back post with its push handle, arm, front post, the seat rail and the bottom rail.
        p.tube([(x, -0.265, 0.475), (x, -0.265, 0.655), (x, 0.185, 0.655)], r, "chrome", 8, 0.06, 4)
        p.tube([(x, 0.185, 0.155), (x, 0.185, 0.80), (x, 0.245, 0.925), (x, 0.375, 0.935)], r, "chrome", 8, 0.06, 4)
        p.tube([(x, 0.185, 0.470), (x, -0.300, 0.482), (x, -0.375, 0.30), (x, -0.420, 0.135)], r, "chrome", 8, 0.05, 4)
        p.tube([(x, 0.185, 0.165), (x, -0.265, 0.165), (x, -0.265, 0.478)], r, "chrome", 8, 0.05, 4)
        p.lathe([(0.0165, 0.0), (0.0165, 0.105), (0.012, 0.112)], "rubber", 9, T(x, 0.285, 0.9315) @ R(-90, "X") @ R(-2, "X"))
        # The arm pad and the skirt under it.
        p.box((x, -0.055, 0.679), (0.052, 0.31, 0.030), "vinyl_dark", 0.012, 2, None, True)
        p.box((x * 0.955, -0.035, 0.565), (0.005, 0.40, 0.15), "vinyl", 0.002)
        # The big wheel: tyre, rim, spokes, hub, and the rail you push it by.
        wx = s * 0.288
        c = (wx, ax[0], ax[1])
        p.ring(c, (1, 0, 0), Rw - 0.002, 0.0135, "rubber", 32, 7)
        p.ring(c, (1, 0, 0), Rw - 0.021, 0.0095, "chrome", 32, 5, 1.25)
        p.ring((s * 0.343, ax[0], ax[1]), (1, 0, 0), Rw - 0.040, 0.0078, "chrome", 28, 6)
        for i in range(6):
            a = 2 * PI * i / 6 + 0.3
            u = Vector((0, math.cos(a), math.sin(a)))
            p.tube([Vector(c) + u * (Rw - 0.022), Vector((s * 0.343, ax[0], ax[1])) + u * (Rw - 0.040)], 0.0045, "chrome", 5)
        p.lathe([(0.020, -0.030), (0.026, -0.026), (0.016, -0.018), (0.016, 0.018), (0.026, 0.026), (0.020, 0.030)], "chrome", 10, T(*c) @ R(90, "Y"))
        p.tube([(s * 0.222, ax[0], ax[1]), (s * 0.318, ax[0], ax[1])], 0.009, "steel", 7)
        p.box((s * 0.224, ax[0], ax[1]), (0.012, 0.075, 0.05), "steel", 0.003)
        p.tube([(x, ax[0], 0.165), (x, ax[0], 0.47)], 0.009, "chrome", 6)
        for i in range(16):
            a = 2 * PI * i / 16
            cross = 0.42 if i % 2 else -0.42
            side = 0.022 if i % 4 < 2 else -0.022
            h = Vector(c) + Vector((side, math.cos(a + cross) * 0.023, math.sin(a + cross) * 0.023))
            e = Vector(c) + Vector((0, math.cos(a) * (Rw - 0.026), math.sin(a) * (Rw - 0.026)))
            p.tube([h, e], 0.0022, "chrome", 3, caps=False)
        # The brake.
        p.box((s * 0.236, -0.175, 0.505), (0.007, 0.018, 0.09), "steel", 0.002, 1, T(0, 0, 0))
        p.lathe([(0.0, 0.0), (0.012, 0.004), (0.012, 0.03), (0.0, 0.036)], "rubber", 8, T(s * 0.236, -0.175, 0.545))
        # The front castor.
        p.castor(s * 0.222, -0.265, 0.062, 0.185, "steel", turn=0.25 * s, width=0.024)
        # The footplate, one of them swung up.
        if s < 0:
            p.box((s * 0.130, -0.450, 0.108), (0.155, 0.125, 0.012), "steel", 0.004, 1, None)
            for i in range(4):
                p.box((s * 0.130, -0.405 - i * 0.030, 0.1155), (0.13, 0.008, 0.004), "rubber")
        else:
            p.box((s * 0.198, -0.445, 0.180), (0.012, 0.125, 0.155), "steel", 0.004)
        p.tube([(x, -0.420, 0.135), (x * 0.97, -0.450, 0.108), (x * 0.60, -0.450, 0.102)], 0.008, "chrome", 6, 0.015, 2)
        p.box((s * 0.150, -0.335, 0.225), (0.14, 0.004, 0.06), "vinyl_dark", 0.0015)
    # The folding cross under the seat.
    for s in (-1, 1):
        p.tube([(s * 0.215, -0.02 + 0.016 * s, 0.170), (-s * 0.215, -0.02 + 0.016 * s, 0.468)], 0.0105, "chrome", 7)
    p.lathe([(0.012, -0.03), (0.012, 0.03)], "steel", 8, T(0, -0.02, 0.319) @ R(90, "X"))

    # The slung seat and back: vinyl gone slack between its tubes.
    def sling(n, m, f, thick, paint):
        a = [f(i / n, j / m, 0.0) for i in range(n + 1) for j in range(m + 1)]
        b = [f(i / n, j / m, thick) for i in range(n + 1) for j in range(m + 1)]
        k = m + 1
        o = len(a)
        fs = []
        for i in range(n):
            for j in range(m):
                q = i * k + j
                fs.append((q, q + k, q + k + 1, q + 1))
                fs.append((o + q, o + q + 1, o + q + k + 1, o + q + k))
            fs.append((i * k, o + i * k, o + (i + 1) * k, (i + 1) * k))
            fs.append((i * k + m, (i + 1) * k + m, o + (i + 1) * k + m, o + i * k + m))
        for j in range(m):
            fs.append((j, j + 1, o + j + 1, o + j))
            e = n * k
            fs.append((e + j, o + e + j, o + e + j + 1, e + j + 1))
        p.add(a + b, fs, paint, True)

    def seat(u, v, t):
        x = (u * 2 - 1) * 0.226
        y = -0.285 + v * 0.455
        sag = (1 - (2 * u - 1) ** 2) * (0.026 + 0.022 * math.sin(v * PI))
        return (x, y, 0.500 - 0.012 * v - sag - t + 0.003 * math.sin(v * 22 + u * 5) * (1 - (2 * u - 1) ** 4))

    def back(u, v, t):
        x = (u * 2 - 1) * 0.226
        z = 0.515 + v * 0.375
        lean = 0.0 if z < 0.80 else (z - 0.80) * 0.50
        sag = (1 - (2 * u - 1) ** 2) * (0.016 + 0.034 * math.sin(v * PI))
        return (x, 0.170 + lean + sag + t + 0.0025 * math.sin(v * 19 + u * 6) * (1 - (2 * u - 1) ** 4), z)

    sling(10, 9, seat, 0.008, "vinyl")
    sling(10, 9, back, 0.008, "vinyl")
    for s in (-1, 1):
        p.tube([(s * 0.222, -0.29, 0.490), (s * 0.222, 0.165, 0.478)], 0.0165, "vinyl", 8)
        p.tube([(s * 0.222, 0.185, 0.515), (s * 0.222, 0.187, 0.79), (s * 0.222, 0.226, 0.885)], 0.0165, "vinyl", 8)
    return finish(p, (0.717, 0.928, 0.95))


PIECES = {
    "clinic_bed": (clinic_bed, 1024),
    "clinic_cabinet": (clinic_cabinet, 512),
    "side_table": (side_table, 512),
    "drawers_low": (drawers_low, 512),
    "cabinet_tall": (cabinet_tall, 512),
    "chair_waiting": (chair_waiting, 512),
    "chair_desk": (chair_desk, 512),
    "gurney": (gurney, 512),
    "wheelchair": (wheelchair, 512),
}


def tris(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def shot(ob, path, turn=35.0, high=0.35, only_colour=True, wide=1.25):
    """One picture: the piece as its colours alone, the way the game's even wall light shows it."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT" if only_colour else "STUDIO"
    sc.display.shading.color_type = "TEXTURE" if only_colour else "MATERIAL"
    sc.display.shading.show_cavity = not only_colour
    sc.display.shading.show_backface_culling = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x = 900
    sc.render.resolution_y = 700
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.color = (0.05, 0.055, 0.055)
    lo = Vector([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
    hi = Vector([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
    c = (lo + hi) / 2
    size = (hi - lo).length
    cam = bpy.data.cameras.new("c")
    cam.lens = 50
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    a = math.radians(turn)
    d = Vector((math.sin(a), -math.cos(a), high)).normalized()
    co.location = c + d * size * wide * 1.35
    co.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.camera = co
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(co, do_unlink=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else list(PIECES)
    shots = argv[argv.index("--shots") + 1] if "--shots" in argv else ""
    draft = "--draft" in argv
    for name in only:
        make, px = PIECES[name]
        for ob in list(bpy.data.objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        ob = make()
        lo = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
        print("PIECE %-15s %5d tris  x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f" % (name, tris(ob), lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]))
        from kit import PAINTS, lin
        for m in ob.data.materials:
            m.diffuse_color = lin(PAINTS[m.name][0])
        if not draft:
            img = bake(ob, px)
            path = os.path.join(OUT, name + ".glb")
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="WEBP",
                                      export_image_quality=88, export_yup=True, export_apply=True, export_animations=False, export_tangents=False)
            print("WROTE %s %d KB (%d px)" % (path, os.path.getsize(path) // 1024, img.size[0]))
        if shots:
            face = 180.0 if name in ("clinic_bed", "clinic_cabinet") else 0.0
            for i, (t, h) in enumerate(((35, 0.42), (-145, 0.30))):
                shot(ob, os.path.join(shots, "%s-%d.png" % (name, i)), face + t, h, not draft)


main()
