"""The Playroom's hides and party things, modelled by hand from numbers: a soft-play centre nobody closed.

Every piece keeps the measures client/playroom_view.gd gives it: its walls, its opening, what is painted or netted on
it afterwards. Front at -Y here, so at Godot's +Z, which is that floor's frame. What takes a piece's own colours (two of
the floor's four) is baked pale and marked in the vertex colours: red 0 for the first colour, green 0 for the second.
Out: godot/assets/props/playroom/<name>.glb. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/playroom/build_playroom.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.environ.get("KIT_DIR") or os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "props", "playroom")
PI = math.pi

kit.PAINTS.update({
    # The two that take the piece's own colours. Vinyl over foam; it cracks pale at the corners.
    "first": ("#e2e0d8", 0.05, 0.25, "#b9b4a6", 0.45),
    "second": ("#e2e0d8", 0.05, 0.25, "#b9b4a6", 0.45),
    # The floor's own four (playroom_view.gd PAL), for what is always the same colour.
    "red": ("#cc5a50", 0.06, 0.25, "#cdbdb4", 0.40),
    "yellow": ("#e2bd55", 0.06, 0.25, "#cfc6ac", 0.40),
    "blue": ("#5a88c6", 0.06, 0.25, "#bcc3c8", 0.40),
    "green": ("#70b270", 0.06, 0.25, "#c0c8bc", 0.40),
    "white": ("#dedcd0", 0.03, 0.10, "#bdb9ac", 0.35),
    "cream": ("#dccfa8", 0.04, 0.0, "#dccfa8", 0.30),
    "dark": ("#3a383d", 0.08, 0.0, "#3a383d", 0.20),
    "grey": ("#a9aaa8", 0.05, 0.20, "#7c7d7b", 0.30),
    "wood": ("#ad8450", 0.12, 0.30, "#a07c50", 0.40),
    "wood_back": ("#8f6d43", 0.12, 0.15, "#8f7049", 0.50),
    "brass": ("#b59a55", 0.08, 0.20, "#7c6a3c", 0.30),
    "rope": ("#c8b48c", 0.12, 0.0, "#c8b48c", 0.30),
    "coat_a": ("#6b8bb8", 0.10, 0.0, "#6b8bb8", 0.25),
    "coat_a2": ("#54709a", 0.10, 0.0, "#54709a", 0.25),
    "coat_b": ("#bb6660", 0.10, 0.0, "#bb6660", 0.25),
    "coat_b2": ("#97504b", 0.10, 0.0, "#97504b", 0.25),
    "wool": ("#d8bd68", 0.16, 0.0, "#d8bd68", 0.20),
    "rubber": ("#5c8a68", 0.05, 0.10, "#8aa892", 0.35),
    "sole": ("#e6e2d4", 0.05, 0.0, "#e6e2d4", 0.45),
    "sponge": ("#f0e6cf", 0.08, 0.0, "#f0e6cf", 0.05),
    "icing": ("#f0c9d0", 0.04, 0.0, "#f0c9d0", 0.05),
})
kit.GLOWS.update({"first": (0.0, 1.0, 1.0, 1.0), "second": (1.0, 0.0, 1.0, 1.0)})


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def done(p):
    return finish(p, centre=False)


# --- small things ---------------------------------------------------------------------------------------------


def pad(p, a, b, paint, soft=0.022, xf=None):
    """A foam pad in its vinyl: fat rounded edges."""
    p.slab(a, b, paint, soft, 3, xf)


def plate(p, outline, t, paint, xf):
    """A flat shape cut out of felt or board: `outline` counter-clockwise in x, z; its face towards -Y."""
    n = len(outline)
    verts = [(x, 0.0, z) for x, z in outline] + [(x, t, z) for x, z in outline]
    # (Each face is a fan about its middle: a star is not convex, and drawn as one face half of it goes missing.)
    cx, cz = sum(q[0] for q in outline) / n, sum(q[1] for q in outline) / n
    verts += [(cx, 0.0, cz), (cx, t, cz)]
    faces = [(i, (i + 1) % n, 2 * n) for i in range(n)] + [((i + 1) % n + n, i + n, 2 * n + 1) for i in range(n)]
    faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    p.add(verts, faces, paint, False, xf)


def star(r, k=0.46, n=5):
    return [((r if i % 2 == 0 else r * k) * math.sin(-i * PI / n), (r if i % 2 == 0 else r * k) * math.cos(i * PI / n)) for i in range(2 * n)]


def disc(r, n=16):
    return [(-r * math.sin(i * 2 * PI / n), r * math.cos(i * 2 * PI / n)) for i in range(n)]


def coat(p, x, y, top, hem, w, t, paint, dark, seed, sleeve, hood=True):
    """A child's coat on its hook: a hollow of folds hanging from the shoulders, one sleeve forward on side `sleeve`."""
    rows, secs = 9, []
    for i in range(rows):
        u = i / (rows - 1)
        z = top - 0.045 + (hem - top + 0.045) * u
        ww = w * (0.60 + 0.40 * min(1.0, u * 2.2)) * (1.0 + 0.04 * math.sin(3 * u + seed))
        tt = t * (0.62 + 0.38 * u)
        ring = []
        for k in range(20):
            a = 2 * PI * k / 20
            f = 1.0 + 0.11 * u * math.sin(5 * a + seed) + 0.05 * u * math.sin(9 * a + 2 * seed)
            ring.append(Vector((x + ww / 2 * math.copysign(abs(math.cos(a)) ** 0.7, math.cos(a)) * f, y + tt / 2 * math.copysign(abs(math.sin(a)) ** 0.8, math.sin(a)) * f, z)))
        secs.append(ring)
    p.loft(secs, paint)
    # The zip down its front, the hem's band, two buttons' worth of pocket.
    p.box((x, y - t * 0.50, (top + hem) / 2 - 0.02), (0.014, 0.020, (top - hem) * 0.80), dark)
    p.box((x + sleeve * w * 0.24, y - t * 0.47, hem + (top - hem) * 0.30), (w * 0.30, 0.022, 0.085), dark, 0.006)
    s = sleeve
    p.tube([(x + s * w * 0.27, y - 0.01, top - 0.085), (x + s * w * 0.44, y - t * 0.30, top - 0.22), (x + s * w * 0.42, y - t * 0.42, top - 0.42)], [0.050, 0.046, 0.040], paint, 9)
    p.tube([(x + s * w * 0.42, y - t * 0.42, top - 0.41), (x + s * w * 0.42, y - t * 0.42, top - 0.445)], [0.043, 0.041], dark, 9)
    if hood:
        p.tube([(x - w * 0.20, y + 0.01, top - 0.045), (x, y - t * 0.36, top - 0.075), (x + w * 0.20, y + 0.01, top - 0.045), (x, y + t * 0.32, top - 0.035)], 0.036, dark, 7, 0.05, 3, closed=True)
    p.tube([(x, y, top - 0.03), (x, y, top + 0.02)], 0.008, dark, 5)


def shoe(p, x, y, z, paint, turn=0.0, long=0.17, boot=0.0):
    q = T(x, y, z) @ R(turn, "Z")
    secs = []
    for i in range(7):
        u = i / 6
        yy = -long / 2 + long * u
        w = 0.066 * (0.62 + 0.62 * math.sin(PI * (0.18 + 0.62 * u)))
        h = 0.034 + 0.034 * min(1.0, u * 1.5) ** 1.4
        secs.append([Vector((a, yy, 0.014 + h / 2 + b)) for a, b in rounded(w, h, min(w, h) * 0.42, 3)])
    p.loft(secs, paint, xf=q)
    p.box((0, 0.004, 0.008), (0.062, long * 0.98, 0.018), "sole", 0.006, 1, q)
    if boot > 0.0:
        p.lathe([(0.0, 0.05), (0.036, 0.05), (0.034, boot * 0.5), (0.040, boot), (0.046, boot + 0.004), (0.046, boot + 0.022), (0.037, boot + 0.022), (0.030, boot * 0.6), (0.0, boot * 0.6)], paint, 12, q @ T(0, long * 0.22, 0))
    else:
        p.lathe([(0.0, 0.0), (0.024, 0.0), (0.0, 0.002)], "dark", 10, q @ T(0, long * 0.20, 0.084))


def cap(p, x, y, z):
    """A knitted hat with its bobble."""
    q = T(x, y, z)
    p.lathe([(0.0, 0.0), (0.098, 0.0), (0.108, 0.016), (0.104, 0.042), (0.096, 0.046), (0.094, 0.080), (0.066, 0.116), (0.0, 0.130)], "wool", 16, q)
    p.lathe([(0.0, -0.030), (0.022, -0.021), (0.030, 0.0), (0.022, 0.021), (0.0, 0.030)], "white", 9, q @ T(0, 0, 0.145))


# --- the pieces --------------------------------------------------------------------------------------------------


def den():
    """The crawl den: a hutch of foam pads round a dark inside. The game hangs its net in the opening."""
    p = Piece("den")
    w, d, ht = 0.50, 0.40, 1.05
    pad(p, (-w, -d, 0.0), (w, d, 0.075), "second")
    pad(p, (-w, d - 0.075, 0.05), (w, d, ht), "first")
    for s in (-1, 1):
        # Each side is two pads, one over the other, with a felt star sewn on.
        for z0, z1 in ((0.05, 0.555), (0.560, ht)):
            pad(p, (s * w, -d + 0.03, z0), (s * (w - 0.075), d - 0.01, z1), "first", 0.028)
        plate(p, star(0.135), 0.014, "cream", T(s * (w + 0.010), 0.0, 0.72) @ R(90 * s, "Z"))
    p.slab((-w + 0.07, d - 0.095, 0.07), (w - 0.07, d - 0.07, ht - 0.04), "dark")
    for s in (-1, 1):
        p.slab((s * (w - 0.070), -d + 0.05, 0.07), (s * (w - 0.080), d - 0.08, ht - 0.04), "dark")
    p.slab((-w + 0.07, -d + 0.05, ht - 0.045), (w - 0.07, d - 0.07, ht - 0.03), "dark")
    # The way in: a fat foam frame, worn where every knee has gone over it.
    for s in (-1, 1):
        pad(p, (s * w, -d, 0.03), (s * (w - 0.10), -d + 0.085, ht - 0.102), "yellow", 0.030)
    pad(p, (-w, -d, ht - 0.10), (w, -d + 0.085, ht), "yellow", 0.030)
    # The roof, stuffed, with a piped seam round it.
    p.pillow((1.10, 0.90, 0.170), "second", (12, 10), 0.30, T(0, 0, ht + 0.045), 0.05, 3)
    p.tube([(-w - 0.030, -d - 0.022, ht + 0.045), (w + 0.030, -d - 0.022, ht + 0.045), (w + 0.030, d + 0.022, ht + 0.045), (-w - 0.030, d + 0.022, ht + 0.045)], 0.014, "cream", 7, 0.05, 4, closed=True)
    return done(p)


def playhouse():
    """The playhouse, moulded plastic: flat walls (the game paints the door on the front one), a shutter to look out of."""
    p = Piece("playhouse")
    w, d, wh = 0.60, 0.42, 1.30
    Y, B = "yellow", "blue"
    t = 0.06
    # Walls: the front in pieces round the opening (0.84 to 1.16 m, half a metre wide), its face dead flat.
    p.slab((-w, d - t, 0), (w, d, wh), Y)
    for s in (-1, 1):
        p.slab((s * w, -d + t, 0), (s * (w - t), d - t, wh), Y)
        p.slab((s * w, -d, 0.84), (s * 0.25, -d + t, 1.16), Y)
    p.slab((-w, -d, 0), (w, -d + t, 0.84), Y)
    p.slab((-w, -d, 1.16), (w, -d + t, wh), Y)
    # Corner posts, a plinth on the sides, and a round-topped blind window on each.
    for s in (-1, 1):
        for y in (-d + 0.030, d - 0.030):
            p.lathe([(0.046, 0.0), (0.046, 0.06), (0.036, 0.075), (0.036, wh - 0.05), (0.046, wh - 0.035), (0.046, wh + 0.01)], "white", 12, T(s * (w - 0.012), y, 0))
        q = T(s * (w + 0.016), 0.0, 0.80) @ R(90 * s, "Z")
        arch = [(-0.17, -0.20), (0.17, -0.20), (0.17, 0.08)] + [(0.17 * math.cos(a * PI / 8), 0.08 + 0.15 * math.sin(a * PI / 8)) for a in range(1, 8)] + [(-0.17, 0.08)]
        plate(p, arch, 0.030, B, q)
        inner = [(x * 0.74, z * 0.76 - 0.004) for x, z in arch]
        plate(p, inner, 0.012, "dark", q @ T(0, -0.004, 0))
        p.box((0, -0.008, 0.010), (0.022, 0.014, 0.34), B, xf=q)
        p.box((0, -0.008, 0.0), (0.26, 0.014, 0.022), B, xf=q)
        p.slab((-0.21, -0.040, -0.235), (0.21, 0.010, -0.200), "white", 0.008, 2, q)
    # The shutter's frame and its one bar.
    for a, b in (((-0.29, -d - 0.045, 0.795), (0.29, -d + 0.05, 0.840)), ((-0.29, -d - 0.045, 1.160), (0.29, -d + 0.05, 1.205))):
        p.slab(a, b, B, 0.010, 2)
    for s in (-1, 1):
        p.slab((s * 0.290, -d - 0.045, 0.841), (s * 0.250, -d + 0.05, 1.159), B, 0.010, 2)
    p.tube([(-0.25, -d - 0.005, 1.015), (0.25, -d - 0.005, 1.015)], 0.015, B, 8)
    p.slab((-w + 0.05, -d + 0.05, 0.0), (w - 0.05, d - 0.05, 0.02), "dark")
    # Gables, each with a round hole's worth of blue.
    for y, turn in ((-d, 0), (d, 180)):
        q = T(0, y, wh) @ R(turn, "Z")
        plate(p, [(-w + 0.02, 0.0), (w - 0.02, 0.0), (0.0, 0.545)], 0.05, Y, q)
        plate(p, disc(0.085), 0.012, B, q @ T(0, -0.012, 0.185))
        plate(p, disc(0.055), 0.012, "dark", q @ T(0, -0.016, 0.185))
    # The roof: four fat courses of moulded tiles a side, a round ridge, a chimney.
    ang = math.degrees(math.atan2(0.62, w + 0.03))
    for s in (-1, 1):
        run_ = math.hypot(0.62, w + 0.03)
        for r in range(4):
            q = T(0, 0, wh + 0.60) @ R(s * ang, "Y") @ T(s * run_ * (r + 0.5) / 4 * 1.06, 0, 0.010)
            n = 6
            for c in range(n):
                y0 = -0.50 + c * 1.0 / n
                p.box((0, y0 + 0.5 / n, -0.004 * (c % 2)), (run_ / 4 + 0.030, 1.0 / n - 0.004, 0.050), "red", 0.020, 2, q @ R(s * 4.5, "Y"))
    p.tube([(0, -0.515, wh + 0.625), (0, 0.515, wh + 0.625)], 0.045, "red", 10)
    p.slab((0.20, 0.08, wh + 0.30), (0.36, 0.24, wh + 0.66), "white", 0.012, 2)
    p.slab((0.18, 0.06, wh + 0.66), (0.38, 0.26, wh + 0.70), B, 0.012, 2)
    return done(p)


def chest():
    """The toy chest: planks painted by somebody's uncle. Hollow, its carrying slot and its lid's crack to look out of."""
    p = Piece("chest")
    w, d, ht, t = 0.45, 0.28, 0.50, 0.030
    A, B = "first", "second"
    p.slab((-w, -d, 0.0), (w, d, t), A)
    for z0, z1 in ((0.0, 0.165), (0.165, 0.333), (0.333, ht)):  # no gaps: light would show between them from inside
        p.slab((-w, d - t, z0), (w, d, z1), A, 0.006)
        for s in (-1, 1):
            p.slab((s * w, -d + t, z0), (s * (w - t), d - t, z1), A, 0.006)
    # The front: whole under the slot (TOYS is painted there), split round it above.
    p.slab((-w, -d, 0.0), (w, -d + t, 0.320), A)
    for s in (-1, 1):
        p.slab((s * w, -d, 0.320), (s * 0.170, -d + t, 0.430), A)
    p.slab((-w, -d, 0.430), (w, -d + t, ht), A)
    # A band of its other colour all the way round at the foot and the rim (against a wall of its own colour a chest
    # with only its corners painted was lost), and rope handles. Outside the walls only: nothing across the inside.
    for z0, z1 in ((0.0, 0.075), (0.435, ht - 0.002)):
        for sy in (-1, 1):
            p.slab((-w - 0.010, sy * (d + 0.010), z0), (w + 0.010, sy * (d - 0.004), z1), B, 0.005, 2)
        for sx in (-1, 1):
            p.slab((sx * (w + 0.010), -d + 0.002, z0), (sx * (w - 0.004), d - 0.002, z1), B, 0.005, 2)
    for sx in (-1, 1):
        p.tube([(sx * (w - 0.005), -0.10, 0.360), (sx * (w + 0.030), -0.085, 0.330), (sx * (w + 0.034), 0.0, 0.275), (sx * (w + 0.030), 0.085, 0.330), (sx * (w - 0.005), 0.10, 0.360)], 0.013, "rope", 7, 0.05, 4)
        for y in (-0.10, 0.10):
            p.lathe([(0.0, 0.0), (0.026, 0.0), (0.022, 0.014), (0.0, 0.016)], "rope", 9, T(sx * w, y, 0.362) @ R(90 * sx, "Y"))
    # The lid, a shallow barrel of slats, held open a hand by whatever is under it.
    lid = T(0, d, ht) @ R(-math.degrees(0.30), "X")
    p.slab((-w - 0.02, -2 * d - 0.03, 0.0), (w + 0.02, 0.010, 0.022), B, 0.006, 1, lid)
    n = 5
    for i in range(n):
        u0, u1 = i / n, (i + 1) / n
        y0, y1 = 0.004 - (2 * d + 0.030) * u0, 0.004 - (2 * d + 0.030) * u1
        z = 0.030 + 0.050 * math.sin(PI * (u0 + u1) / 2)
        tilt = math.degrees(math.atan2(0.050 * (math.sin(PI * u1) - math.sin(PI * u0)), y0 - y1))
        p.box((0, 0, 0), (2 * w + 0.04, (y0 - y1) - 0.006, 0.026), B, 0.009, 2, lid @ T(0, (y0 + y1) / 2, z) @ R(-tilt, "X"))
    for s in (-1, 1):
        outline = [(-2 * d - 0.026, 0.018), (0.004, 0.018)] + [(0.004 - (2 * d + 0.030) * k / 8, 0.022 + 0.056 * math.sin(PI * k / 8)) for k in range(1, 8)]
        verts = [(s * (w + 0.012), y, z) for y, z in outline] + [(s * (w - 0.010), y, z) for y, z in outline]
        m = len(outline)
        p.add(verts, [tuple(range(m)), tuple(reversed(range(m, 2 * m)))] + [(i, i + m, (i + 1) % m + m, (i + 1) % m) for i in range(m)], B, False, lid)
    for x in (-0.28, 0.28):
        p.lathe([(0.012, -0.045), (0.012, 0.045)], "brass", 8, T(x, d + 0.010, ht - 0.004) @ R(90, "Y"))
    # A few felt shapes glued to its sides.
    for s, shape, c in ((-1, disc(0.055), "cream"), (1, star(0.070), "cream")):
        plate(p, shape, 0.012, c, T(s * (w + 0.009), 0.0, 0.175) @ R(90 * s, "Z"))
    return done(p)


def cubby_frame(p, d, deep):
    """The cloakroom's carcase, `d` half its depth."""
    w, ht = 0.40, 1.90
    for s in (-1, 1):
        p.slab((s * w, -d, 0.0), (s * (w - 0.040), d, ht - 0.03), "wood", 0.008, 2)
    p.slab((-w, -d, ht - 0.055), (w, d, ht - 0.005), "wood", 0.010, 2)
    p.slab((-w + 0.03, d - 0.030, 0.0), (w - 0.03, d, ht - 0.03), "wood_back")
    p.slab((-w + 0.03, -d + 0.012, 0.0), (w - 0.03, d - 0.02, 0.060), "wood", 0.006)
    # The name board: the child's colour, an animal's worth of shape and no name.
    p.slab((-w + 0.045, -d + 0.002, ht - 0.215), (w - 0.045, -d + 0.034, ht - 0.075), "first", 0.014, 2)
    plate(p, star(0.050), 0.012, "white", T(-0.24, -d - 0.006, ht - 0.147))
    for i in range(3):
        plate(p, disc(0.020, 10), 0.010, "white", T(-0.06 + i * 0.11, -d - 0.005, ht - 0.147))


def cubby():
    """The coat cubby you stand in: two coats with a hand's width between them to look out of."""
    p = Piece("cubby")
    cubby_frame(p, 0.40, True)
    p.tube([(-0.365, 0.05, 1.562), (0.365, 0.05, 1.562)], 0.014, "grey", 8)
    p.slab((-0.362, -0.345, 1.595), (0.362, 0.375, 1.625), "wood", 0.006)
    coat(p, -0.215, 0.14, 1.545, 0.70, 0.285, 0.17, "coat_a", "coat_a2", 0.6, -1)
    coat(p, 0.215, -0.02, 1.545, 0.80, 0.265, 0.15, "coat_b", "coat_b2", 2.1, 1)
    cap(p, 0.12, 0.06, 1.625)
    p.slab((-0.30, -0.05, 1.626), (-0.06, 0.24, 1.690), "coat_a2", 0.020, 2)
    shoe(p, -0.25, 0.10, 0.060, "rubber", 6, 0.18, 0.21)
    shoe(p, -0.16, 0.14, 0.060, "rubber", -9, 0.18, 0.21)
    return done(p)


def cubby_shelf():
    """The other cubbies: shallow shelves with what the children left."""
    p = Piece("cubby_shelf")
    cubby_frame(p, 0.17, False)
    for z in (0.60, 1.20):
        p.slab((-0.362, -0.150, z), (0.362, 0.150, z + 0.030), "wood", 0.006)
    shoe(p, -0.24, -0.02, 0.060, "coat_a", 4)
    shoe(p, -0.15, -0.01, 0.060, "coat_a", -7)
    shoe(p, 0.10, -0.03, 0.060, "coat_b", 14)
    shoe(p, 0.22, 0.00, 0.060, "coat_b", 82)
    # A lunch box, a rolled mat, a jumper stuffed in.
    p.slab((0.04, -0.07, 0.630), (0.28, 0.06, 0.790), "yellow", 0.030, 3)
    p.tube([(0.11, -0.005, 0.785), (0.11, -0.005, 0.825), (0.21, -0.005, 0.825), (0.21, -0.005, 0.785)], 0.010, "dark", 6, 0.02, 3)
    p.box((0.16, -0.071, 0.735), (0.22, 0.006, 0.012), "dark")
    p.tube([(-0.29, 0.0, 0.700), (-0.05, 0.0, 0.700)], 0.066, "green", 12)
    p.lathe([(0.0, 0.0), (0.030, 0.0), (0.0, 0.004)], "dark", 10, T(-0.05, 0.0, 0.700) @ R(90, "Y"))
    p.pillow((0.36, 0.24, 0.17), "coat_b2", (9, 8), 0.40, T(-0.13, -0.01, 1.300), 0.45, 5)
    cap(p, 0.20, 0.00, 1.230)
    return done(p)


def party_set():
    """What is laid on the party table (its top at 0): eight places, a cake nobody has cut."""
    p = Piece("party_set")
    col = ("red", "yellow", "blue", "green")
    for i in range(8):
        x, y = -1.0 + (i % 4) * 0.66, (0.32 if i < 4 else -0.32)
        q = T(x, y, 0)
        p.lathe([(0.0, 0.004), (0.072, 0.004), (0.084, 0.006), (0.108, 0.018), (0.112, 0.016), (0.086, 0.0), (0.0, 0.0)], "white", 18, q)
        a = i * 2.4
        fallen = i == 5
        c = q @ (T(0.165, 0.02, 0.036) @ R(70, "Z") @ R(90, "Y") if fallen else T(0.16, 0, 0))
        p.lathe([(0.0, 0.0), (0.028, 0.0), (0.036, 0.088), (0.039, 0.090), (0.036, 0.094), (0.033, 0.090), (0.026, 0.010), (0.0, 0.010)], col[i % 4], 12, c)
        h = q @ (T(-0.02, 0.0, 0.050) @ R(math.degrees(a), "Z") @ R(96, "Y") @ T(0, 0, -0.07) if i == 2 else T(0, 0, 0.008) @ R(4, "Y"))
        hat = col[(i + 1) % 4]
        p.lathe([(0.0, 0.004), (0.056, 0.0), (0.060, 0.004), (0.004, 0.150), (0.0, 0.150)], hat, 14, h)
        p.lathe([(0.0615, 0.0), (0.0625, 0.012), (0.056, 0.014)], "white", 14, h)
        p.lathe([(0.0, -0.016), (0.012, -0.011), (0.016, 0.0), (0.012, 0.011), (0.0, 0.016)], "white", 7, h @ T(0, 0, 0.156))
        # A blower lying by every other plate, rolled up.
        if i % 2 == 1:
            b = q @ T(-0.18, 0.02, 0.014) @ R(30 + 40 * i, "Z")
            p.tube([(0.0, 0.0, 0.0), (0.0, 0.085, 0.0)], [0.008, 0.012], hat, 8, xf=b)
            p.lathe([(0.006, -0.012), (0.022, -0.012), (0.022, 0.012), (0.006, 0.012)], "white", 12, b @ T(0, 0.105, 0.010) @ R(90, "Y"))
    # The cake: two tiers on a board, its candles never lit, one slumped.
    k = T(-0.01, 0.0, 0.0)
    p.lathe([(0.0, 0.0), (0.165, 0.0), (0.165, 0.010), (0.0, 0.010)], "cream", 22, k)
    p.lathe([(0.0, 0.010), (0.138, 0.010), (0.140, 0.075), (0.132, 0.088), (0.0, 0.090)], "icing", 22, k)
    p.lathe([(0.0, 0.088), (0.085, 0.088), (0.087, 0.140), (0.080, 0.150), (0.0, 0.152)], "sponge", 18, k)
    for i in range(12):
        a = i * PI / 6
        p.lathe([(0.0, 0.0), (0.018, 0.0), (0.012, 0.016), (0.0, 0.024)], "white", 7, k @ T(0.122 * math.cos(a), 0.122 * math.sin(a), 0.084))
    for i in range(6):
        a = i * PI / 3 + 0.3
        q = k @ T(0.052 * math.cos(a), 0.052 * math.sin(a), 0.148) @ R(24 if i == 4 else 2, "X")
        p.lathe([(0.0, 0.0), (0.0065, 0.0), (0.0065, 0.062), (0.0, 0.064)], col[i % 4], 7, q)
        p.lathe([(0.0, 0.062), (0.0022, 0.062), (0.0018, 0.074), (0.0, 0.075)], "dark", 5, q)
    # Streamers trodden flat across the cloth.
    for y0, c, ph in ((0.10, "blue", 0.0), (-0.12, "yellow", 1.7)):
        pts = [(-1.18 + 2.36 * i / 28, y0 + 0.035 * math.sin(i * 0.9 + ph), 0.004) for i in range(29) if not 10 < i < 18]
        for part in (pts[:11], pts[11:]):
            verts = [(x, y + s * 0.011, z) for x, y, z in part for s in (-1, 1)]
            p.add(verts, [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(len(part) - 1)], c)
    return done(p)


def kid_chair():
    """The party chairs: one bent shell of plastic on four splayed legs."""
    p = Piece("kid_chair")
    line = [(-0.168, 0.318), (-0.160, 0.342), (-0.06, 0.334), (0.05, 0.330), (0.120, 0.344), (0.150, 0.400), (0.160, 0.50), (0.176, 0.62), (0.182, 0.685)]
    secs = []
    for i, (y, z) in enumerate(line):
        a, b = line[max(0, i - 1)], line[min(len(line) - 1, i + 1)]
        d = Vector((0, b[0] - a[0], b[1] - a[1])).normalized()
        n = Vector((0, -d.z, d.y))
        w = 0.36 * (0.84 if i in (0, 8) else 1.0)
        cup = 0.016 if 1 < i < 8 else 0.0
        up = [Vector(((q / 4 - 1) * w / 2, y, z)) + n * (cup * (q / 4 - 1) ** 2 + 0.008) for q in range(9)]
        dn = [Vector(((q / 4 - 1) * w / 2, y, z)) + n * (cup * (q / 4 - 1) ** 2 - 0.008) for q in reversed(range(9))]
        secs.append(up + dn)
    p.loft(secs, "first")
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.tube([(sx * 0.115, sy * 0.095, 0.332), (sx * 0.160, sy * 0.145, 0.012)], [0.016, 0.013], "grey", 8)
            p.lathe([(0.0, 0.0), (0.018, 0.0), (0.018, 0.024), (0.0, 0.026)], "dark", 8, T(sx * 0.161, sy * 0.146, 0))
        p.tube([(sx * 0.139, -0.120, 0.165), (sx * 0.139, 0.120, 0.165)], 0.008, "grey", 6)
    # The hole to carry it by.
    p.slab((-0.055, 0.158, 0.600), (0.055, 0.196, 0.636), "dark", 0.012, 2, )
    return done(p)


PIECES = {f.__name__: (f, 512) for f in (den, playhouse, chest, cubby, cubby_shelf, party_set, kid_chair)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
