"""The Arboretum's small landmarks, its hiding places and its storage, modelled by hand from numbers: garden things nobody
has looked after for decades, damp, mossed over, still where they were put down.

Looks only. Each piece stands in the frame the game stands it in: its front looks along -Y (Godot +Z).
  - the landmarks (statue, fountain, sundial, sheds, bandstand, lodge, aviary, arch) round the middle of their solid;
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

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402
from shapes import R, S, T, ball, fused, grid, skin, smooth, square  # noqa: E402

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
    "score": ("#74664a", 0.16, 0.0, "#74664a", 0.75),
    "packet_red": ("#9c4a38", 0.08, 0.0, "#9c4a38", 0.15),
    "ink": ("#4a463c", 0.05, 0.0, "#4a463c", 0.0),
    "brass": ("#a8843f", 0.10, 0.35, "#5f7f6c", 0.30),
    "glove": ("#8f7a4c", 0.12, 0.0, "#8f7a4c", 0.40),
    "steel": ("#7d8484", 0.12, 0.45, "#7a4a30", 0.30),
    "brick": ("#8a4a35", 0.10, 0.0, "#8a4a35", 0.65, {"brick": ("#6b3a2c", "#9a9080"), "moss": (MOSS, 0.30)}),
    # The lodge's dressed stone and its brick: weathered in blotches, with no streaks, or they read as planed boards.
    "ashlar": ("#a19e92", 0.13, 0.55, "#c4c1b4", 0.70, {"moss": (MOSS, 0.55), "runs": (1.1, 1.1, 1.3)}),
    "brick_old": ("#834732", 0.12, 0.0, "#834732", 0.90, {"brick": ("#643729", "#8d8474"), "moss": (MOSS, 0.55), "runs": (0.8, 0.8, 0.6)}),
    "ironwork": ("#3f5147", 0.08, 0.70, "#7c5236", 0.35),
    "lead": ("#66716f", 0.12, 0.30, "#8b9592", 0.50, {"moss": (MOSS, 0.35)}),
    "ceiling": ("#8d846a", 0.10, 0.40, "#a99878", 0.30, {"grain": ALONG}),
    "cream": ("#aaa58c", 0.07, 0.60, "#6d5b47", 0.55),
    "slate": ("#4a5055", 0.12, 0.35, "#6a7074", 0.35, {"moss": (MOSS, 0.40)}),
    "slate_b": ("#3d4247", 0.12, 0.35, "#6a7074", 0.35, {"moss": (MOSS, 0.55)}),
    "ivy": ("#5a7a45", 0.22, 0.0, "#5a7a45", 0.0),
    "ivy_b": ("#788f52", 0.22, 0.0, "#788f52", 0.0),
    "rose": ("#c23a48", 0.16, 0.0, "#c23a48", 0.0),
    "rose_pale": ("#eee5cf", 0.07, 0.0, "#eee5cf", 0.0),
    "rose_heart": ("#c9a184", 0.10, 0.0, "#c9a184", 0.0),
    "whited": ("#bdb9a6", 0.08, 0.75, "#5d4030", 0.35),
    "rose_dry": ("#8f5540", 0.20, 0.0, "#8f5540", 0.0),
    "feather": ("#b9b4a4", 0.08, 0.0, "#b9b4a4", 0.0),
    "grip": ("#8b4b33", 0.08, 0.40, "#b8966a", 0.20),
})


def done(p):
    return finish(p, centre=False)


# --- parts ----------------------------------------------------------------------------------------------------------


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


# --- the landmarks a player steers by from across the garden -----------------------------------------------------------


def octo(r, z, turn=22.5):
    return [(r * math.cos(math.radians(turn + 45 * k)), r * math.sin(math.radians(turn + 45 * k)), z) for k in range(8)]


def prism(p, poly, z0, z1, paint, xf=None):
    """A flat shape (x, y), counter-clockwise, standing from z0 to z1."""
    n = len(poly)
    p.add([(x, y, z0) for x, y in poly] + [(x, y, z1) for x, y in poly],
          [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], paint, False, xf)


def upright(p, poly, y0, y1, paint, xf=None):
    """A flat shape (x, z) standing up, from y0 (its face, towards -Y) to y1."""
    prism(p, poly, -y1, -y0, paint, (xf or Matrix()) @ R(90, "X"))


def sprigs(p, spots, paints, rnd):
    """Living leaves at [(place, the way they look, size)]: a small closed fold each."""
    for c, way, s in spots:
        q = T(*c) @ Vector((0, 0, 1)).rotation_difference(Vector(way).normalized()).to_matrix().to_4x4() @ R(rnd.uniform(0, 360), "Z")
        w = s * 0.62
        v = [(-s, 0, 0.0), (0, -w, s * 0.25), (s, 0, -s * 0.10), (0, w, s * 0.25), (0, 0, s * 0.05), (0, 0, s * 0.05 - 0.004)]
        p.add(v, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)], rnd.choice(paints), False, q)


def bandstand():
    """The bandstand: a brick base with a stone edge, a planked deck, eight cast-iron columns with their brackets, a
    railing with rings in it, and a swept lead roof with a lyre on top. Somebody's music stand is still up."""
    p = Piece("bandstand")
    rnd = random.Random("bandstand")
    p.slab((-0.985, -0.985, 0.040), (0.985, 0.985, 0.415), "brick")
    p.slab((-1.005, -1.005, 0.0), (1.005, 1.005, 0.058), "stone_old", 0.012)
    for i in range(4):
        for j in range(4):
            if i in (0, 3) or j in (0, 3):
                x, y = -1.03 + 0.515 * i, -1.03 + 0.515 * j
                p.slab((x + 0.002, y + 0.002, 0.408), (x + 0.513, y + 0.513, 0.486 + rnd.uniform(-0.003, 0.003)), "stone", 0.010)
    for k in range(4):
        q = R(90 * k, "Z")
        p.slab((-0.215, -1.000, 0.150), (0.215, -0.970, 0.330), "iron", 0.006, 1, q)
        for i in range(7):
            p.slab((-0.180 + 0.055 * i - 0.014, -1.0015, 0.172), (-0.180 + 0.055 * i + 0.022, -0.990, 0.308), "dark", 0.0, 1, q)
    # The deck.
    p.loft([octo(1.120, 0.480), octo(1.126, 0.486), octo(1.126, 0.520), octo(1.118, 0.526)], "skirt", False)
    n, a = 15, 1.036
    for i in range(n):
        y0, y1 = -a + 2 * a * i / n + 0.0004, -a + 2 * a * (i + 1) / n - 0.0004
        h0, h1 = (min(a, a * math.sqrt(2) - abs(y)) for y in (y0, y1))
        top = 0.548 + rnd.uniform(-0.003, 0.002)
        cut = rnd.uniform(-0.6, 0.6)
        for x0, x1, e0, e1 in ((-1, cut - 0.0004, h0, h1), (cut + 0.0004, 1, h0, h1)):
            l0, l1 = (-e0, -e1) if x0 == -1 else (x0, x0)
            r0, r1 = (e0, e1) if x1 == 1 else (x1, x1)
            prism(p, [(l0, y0), (r0, y0), (r1, y1), (l1, y1)], 0.522, top, "deck")
    # The columns.
    feet = [Vector(v) for v in octo(0.980, 0.0)]
    for f in feet:
        p.lathe([(0.062, 0.540), (0.062, 0.585), (0.046, 0.600), (0.053, 0.630), (0.038, 0.660), (0.033, 0.760), (0.032, 1.440), (0.043, 1.465), (0.032, 1.490),
                 (0.027, 2.290), (0.042, 2.315), (0.032, 2.345), (0.056, 2.420), (0.060, 2.460), (0.030, 2.462), (0.030, 2.680)], "ironwork", 8, T(f.x, f.y, 0))
    for k in range(8):
        a, b = feet[k], feet[(k + 1) % 8]
        d = (b - a).normalized()
        out = Vector((a + b)).normalized()
        L = (b - a).length

        def at(t, z):
            v = a + d * t
            return (v.x, v.y, z)
        p.tube([at(0.0, 1.430), at(L, 1.430)], 0.022, "ironwork", 7)
        p.tube([at(0.0, 1.285), at(L, 1.285)], 0.011, "ironwork", 5)
        p.tube([at(0.0, 0.660), at(L, 0.660)], 0.014, "ironwork", 5)
        for i in range(3):
            p.ring(at(L * (i + 1) / 4, 1.357), out, 0.058, 0.0085, "ironwork", 12, 4)
        for i in range(5):
            t = L * (i + 1) / 6
            if (k, i) == (2, 3):
                continue
            lean = 0.075 if (k, i) == (2, 2) else 0.0
            p.tube([at(t, 0.660), at(t + lean, 0.980), at(t, 1.285)], 0.0095, "ironwork", 5)
        # The brackets under the eaves: a quarter turn and a curl on each side of a column.
        for t0, s in ((0.0, 1), (L, -1)):
            p.tube([at(t0 + s * (0.030 + 0.250 * (1 - math.cos(u * PI / 2))), 2.080 + 0.390 * math.sin(u * PI / 2)) for u in (0, 0.2, 0.4, 0.6, 0.8, 1.0)], 0.0125, "ironwork", 5)
            p.ring(at(t0 + s * 0.100, 2.375), out, 0.052, 0.0085, "ironwork", 11, 4)
        turn = math.degrees(math.atan2(d.y, d.x))
        m = (a + b) / 2
        p.box((0, 0, 0), (L + 0.02, 0.060, 0.090), "door", 0.006, 1, T(m.x, m.y, 2.505) @ R(turn, "Z"))
        # The valance: a board cut in scallops under the edge of the roof.
        w = 1.500 * math.sin(PI / 8) * 2
        edge = [(-w / 2, 2.740), (-w / 2, 2.640)]
        for i in range(6):
            c = -w / 2 + w * (i + 0.5) / 6
            edge += [(c + w / 12 * math.cos(g), 2.632 - 0.068 * math.sin(g)) for g in (PI, PI * 0.78, PI * 0.5, PI * 0.22)]
        edge += [(w / 2, 2.632), (w / 2, 2.740)]
        o = out * 1.500 * math.cos(PI / 8)
        upright(p, edge, -0.012, 0.012, "cream", T(o.x, o.y, 0) @ R(turn, "Z"))
    # The ceiling, boarded, with its ribs, and the hook the lantern hangs from.
    for k in range(8):
        a, b = (Vector(v) for v in (octo(1.490, 0)[k], octo(1.490, 0)[(k + 1) % 8]))
        turn = math.degrees(math.atan2(b.y - a.y, b.x - a.x))
        q = R(turn, "Z")
        r = 1.490 * math.cos(PI / 8)
        half = math.tan(PI / 8)
        for i in range(7):
            y0, y1 = -r * (i + 1) / 7 + 0.002, -r * i / 7 - 0.002
            prism(p, [(y0 * half, y0), (-y0 * half, y0), (-y1 * half, y1), (y1 * half, y1)], 2.690 + 0.004 * (i % 2), 2.712, "ceiling", q)
        p.tube([(0, 0, 2.678), (a.x, a.y, 2.678)], 0.021, "door", 5)
    p.lathe([(0.0, 2.600), (0.040, 2.610), (0.100, 2.660), (0.115, 2.700)], "door", 10)
    p.tube([(0, 0, 2.625), (0, 0, 2.540)], 0.007, "iron", 5)
    # The roof: swept like a bell, a lead roll on each hip.
    sweep = [(1.545, 2.722), (1.580, 2.728), (1.580, 2.765), (1.500, 2.800), (1.300, 2.880), (1.060, 3.000), (0.810, 3.170), (0.580, 3.390), (0.390, 3.640), (0.245, 3.880), (0.160, 4.040), (0.120, 4.075)]
    p.loft([octo(r, z) for r, z in sweep], "lead", False)
    for k in range(8):
        p.tube([octo(r + 0.004, z + 0.004)[k] for r, z in sweep[2:-1]], 0.021, "lead", 5)
    p.lathe([(0.150, 4.050), (0.165, 4.075), (0.150, 4.100), (0.065, 4.130), (0.045, 4.190), (0.082, 4.240), (0.082, 4.270), (0.040, 4.320), (0.020, 4.350), (0.018, 4.420)], "ironwork", 10)
    lyre = R(25, "Z") @ T(0, 0, 4.400)
    for s in (-1, 1):
        p.tube([(0.0, 0, 0.0), (s * 0.090, 0, 0.030), (s * 0.140, 0, 0.110), (s * 0.115, 0, 0.210), (s * 0.090, 0, 0.290), (s * 0.120, 0, 0.360), (s * 0.170, 0, 0.375)],
               [0.020, 0.024, 0.022, 0.018, 0.016, 0.015, 0.011], "ironwork", 6, xf=lyre)
        ball(p, (s * 0.172, 0, 0.372), 0.021, "ironwork", lyre, 7, 5)
    p.tube([(-0.110, 0, 0.285), (0.110, 0, 0.285)], 0.013, "ironwork", 5, xf=lyre)
    for i in range(3):
        p.tube([(-0.042 + 0.042 * i, 0, 0.025), (-0.042 + 0.042 * i, 0, 0.285)], 0.0065, "ironwork", 4, xf=lyre)
    # What the band left: a music stand, still up, and a chair that is not.
    q = T(0.340, 0.260, 0.550) @ R(150, "Z")
    for k in range(3):
        p.tube([(0, 0, 0.200), (math.cos(TAU * k / 3) * 0.210, math.sin(TAU * k / 3) * 0.210, 0.006)], 0.007, "iron", 5, xf=q)
    p.tube([(0, 0, 0.120), (0, 0, 0.960)], 0.008, "iron", 6, xf=q)
    desk = q @ T(0, -0.020, 1.040) @ R(-24, "X")
    p.slab((-0.215, -0.004, -0.150), (0.215, 0.004, 0.150), "iron", 0.002, 1, desk)
    p.slab((-0.215, -0.050, -0.156), (0.215, 0.004, -0.146), "iron", 0.002, 1, desk)
    for x0, x1, z1, turn in ((-0.170, -0.004, 0.100, 2), (0.004, 0.166, 0.096, -5)):
        page = desk @ R(turn, "Y")
        p.slab((x0, -0.010, -0.141), (x1, -0.004, z1), "score", 0.0, 1, page)
        for k in range(5):
            p.slab((x0 + 0.016, -0.0116, z1 - 0.040 - 0.042 * k), (x1 - 0.016, -0.009, z1 - 0.026 - 0.042 * k), "dark", 0.0, 1, page)
    q = T(-0.300, -0.180, 0.765) @ R(200, "Z") @ R(90, "Y")
    for x in (-0.180, 0.180):
        p.tube([(x, 0.180, -0.440), (x, -0.200, 0.420)], 0.011, "iron", 6, xf=q)
        p.tube([(x, -0.180, -0.440), (x, 0.140, 0.010)], 0.011, "iron", 6, xf=q)
    for i in range(4):
        p.slab((-0.185, -0.170 + 0.085 * i, 0.000), (0.185, -0.095 + 0.085 * i, 0.016), "board", 0.004, 1, q)
    p.slab((-0.185, -0.205, 0.300), (0.185, -0.187, 0.400), "board", 0.004, 1, q)
    spots = [(rnd.uniform(-0.7, 0.7), rnd.uniform(-0.7, 0.7), 0.552, rnd.uniform(0.030, 0.050)) for _ in range(22)]
    leaves(p, spots, rnd)
    return done(p)


def sash(p, q, lit_side=1):
    """A sash window on a wall face at y = 0 looking along -Y, its sill at 0.86."""
    p.slab((-0.285, -0.075, 0.850), (0.285, 0.020, 0.900), "ashlar", 0.008, 1, q)
    p.slab((-0.265, -0.020, 1.860), (0.265, 0.020, 1.985), "ashlar", 0.008, 1, q)
    upright(p, [(-0.040, 1.850), (0.040, 1.850), (0.056, 2.010), (-0.056, 2.010)], -0.034, 0.010, "ashlar", q)
    p.slab((-0.252, -0.006, 0.898), (0.252, 0.012, 1.862), "pane", 0.0, 1, q)
    for x in (-0.236, 0.236):
        p.slab((x - 0.018, -0.030, 0.898), (x + 0.018, 0.010, 1.862), "cream", 0.004, 1, q)
    for z, y in ((0.918, -0.020), (1.384, -0.024), (1.842, -0.028)):
        p.slab((-0.236, y - 0.006, z - 0.022), (0.236, 0.010, z + 0.022), "cream", 0.004, 1, q)
    p.slab((-0.010, -0.020, 0.900), (0.010, 0.010, 1.860), "cream", 0.003, 1, q)
    for z in (1.150, 1.613):
        p.slab((-0.236, -0.020, z - 0.009), (0.236, 0.010, z + 0.009), "cream", 0.003, 1, q)


def slates(p, frame, half, down, rows, width, rnd, lost=()):
    """Slates on a slope: `frame` puts x along the ridge, y down the slope from it, z out of it."""
    step = down / rows
    for i in range(rows):
        x = -half - (width / 2 if i % 2 else 0.0)
        k = 0
        while x < half - 0.02:
            a, b = max(-half, x), min(half, x + width)
            x += width
            k += 1
            if b - a < 0.04 or (i, k) in lost:
                continue
            slip = 0.075 if rnd.random() < 0.025 else rnd.uniform(-0.004, 0.006)
            turn = rnd.uniform(4, 9) if slip > 0.05 else rnd.uniform(-0.7, 0.7)
            q = frame @ T((a + b) / 2, step * i + slip, 0.0) @ R(turn, "Z") @ R(-2.2, "X")
            p.slab((-(b - a) / 2 + 0.0022, 0.0, 0.010), ((b - a) / 2 - 0.0022, step * 1.45, 0.021), rnd.choice(("slate", "slate", "slate_b")), 0.0, 1, q)


def lodge():
    """The gate lodge: a brick box of a house with dressed corners, sash windows, a slate roof, cut bargeboards and a
    chimney; its door boarded up under a little hood, and ivy that has started on it from the back."""
    p = Piece("lodge")
    rnd = random.Random("lodge")
    p.loft([[(s[0] * h, s[1] * h, z) for s in ((1, 1), (-1, 1), (-1, -1), (1, -1))] for h, z in ((1.022, 0.0), (1.022, 0.250), (0.992, 0.292), (0.980, 0.292))], "stone_old", False)
    w, rise = 0.985, 0.840
    prism(p, [(-w, 0.270), (w, 0.270), (w, 2.400), (0.0, 2.400 + rise), (-w, 2.400)], -w, w, "brick_old", R(90, "Z") @ R(90, "X"))
    for sx in (-1, 1):
        for sy in (-1, 1):
            for k in range(7):
                z = 0.300 + k * 0.297
                lx, ly = (0.340, 0.190) if k % 2 == 0 else (0.190, 0.340)
                e = 1.004 + rnd.uniform(-0.002, 0.003)
                p.slab((sx * (e - lx), sy * (e - ly), z), (sx * e, sy * e, z + 0.285), "ashlar", 0.012)
    # The roof.
    out, ridge, eave = 1.200, 3.300, 2.320
    down = math.hypot(out, ridge - eave)
    tilt = math.degrees(math.atan2(ridge - eave, out))
    for d in (0, 180):
        frame = R(d, "Z") @ T(0, 0, ridge) @ R(180, "Z") @ R(-tilt, "X")
        p.slab((-1.170, 0.0, -0.045), (1.170, down - 0.010, 0.004), "inside", 0.0, 1, frame)
        slates(p, frame, 1.200, down + 0.020, 9, 0.200, rnd, ((4, 5), (6, 9)) if d == 0 else ((2, 8),))
        # The gutter, and rafter feet over it.
        q = R(d, "Z")
        p.tube([(-1.190, -1.245, 2.285), (1.190, -1.245, 2.275)], 0.042, "iron", 7, xf=q)
        for i in range(7):
            x = -1.050 + 0.350 * i
            p.slab((x - 0.022, -1.195, 2.245), (x + 0.022, -0.960, 2.310), "cream", 0.004, 1, q)
    for i in range(7):
        x = -1.215 + 0.348 * i
        p.tube([(x, 0, ridge - 0.004), (x + 0.352, 0, ridge + 0.004 * (i % 2))], [0.070, 0.064], "terracotta", 8)
    # The bargeboards: a cut edge, a turned finial at each peak.
    for s in (-1, 1):
        for d in (-1, 1):
            def edge(t, drop):
                return (d * out * t, ridge - 0.012 - (ridge - eave) * t - drop)
            low = []
            lobes = 6
            for i in range(lobes):
                low += [(x, max(z, 2.212)) for x, z in (edge(0.02 + 0.98 * (i + u) / lobes, 0.112 + 0.058 * math.sin(PI * u)) for u in (0.0, 0.2, 0.5, 0.8))]
            poly = [edge(0.0, 0.0)] + [edge(0.0, 0.120)] + low + [edge(1.0, 0.094), edge(1.0, 0.0)]
            q = T(s * 1.206, 0, 0) @ R(90, "Z")
            if (poly[1][0] - poly[-1][0]) * d > 0:
                poly = list(reversed(poly))
            upright(p, poly if d < 0 else list(reversed(poly)), -0.014, 0.014, "cream", q)
        p.lathe([(0.0, 2.980), (0.024, 3.010), (0.034, 3.050), (0.020, 3.080), (0.026, 3.120), (0.026, 3.330), (0.042, 3.350), (0.020, 3.385), (0.034, 3.430), (0.012, 3.500), (0.0, 3.580)], "cream", 8, T(s * 1.212, 0, 0))
    # The chimney.
    cx, cy = 0.740, 0.420
    p.slab((cx - 0.215, cy - 0.205, 2.550), (cx + 0.215, cy + 0.205, 3.850), "brick_old")
    for i, e in enumerate((0.025, 0.050, 0.075)):
        p.slab((cx - 0.215 - e, cy - 0.205 - e, 3.700 + 0.075 * i), (cx + 0.215 + e, cy + 0.205 + e, 3.775 + 0.075 * i), "brick_old")
    p.slab((cx - 0.255, cy - 0.245, 3.920), (cx + 0.255, cy + 0.245, 3.985), "stone_old", 0.014)
    p.lathe([(0.105, 3.975), (0.112, 4.010), (0.088, 4.040), (0.078, 4.260), (0.100, 4.290), (0.100, 4.320), (0.066, 4.322), (0.062, 4.200), (0.0, 4.200)], "terracotta", 11, T(cx - 0.100, cy, 0))
    p.lathe([(0.100, 3.975), (0.106, 4.005), (0.086, 4.030), (0.084, 4.095), (0.060, 4.080), (0.0, 4.040)], "terracotta", 9, T(cx + 0.120, cy + 0.030, 0))
    # The windows: two on the front, clear of the lantern between them, one on the chimney's side.
    for x in (-0.390, 0.390):
        sash(p, T(x, -w, 0))
    sash(p, R(90, "Z") @ T(-0.300, -w, 0))
    # The iron cage and bracket of the lantern between them (the game hangs the light itself, 0.14 m square, 1.81 to 1.99 m up).
    p.slab((-0.030, -w - 0.014, 1.990), (0.030, -w + 0.010, 2.150), "iron", 0.004)
    p.tube([(0, -w - 0.010, 2.130), (0, -1.070, 2.115), (0, -1.070, 2.045)], 0.0085, "iron", 6, 0.03, 3)
    p.tube([(0, -w - 0.010, 2.040), (0, -1.035, 2.075), (0, -1.060, 2.112)], 0.0060, "iron", 5, 0.02, 3)
    p.loft([[(sx * r, -1.070 + sy * r, z) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))] for r, z in ((0.077, 1.991), (0.077, 2.002), (0.026, 2.040), (0.010, 2.052))], "iron", False)
    p.loft([[(sx * r, -1.070 + sy * r, z) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))] for r, z in ((0.030, 1.784), (0.076, 1.798), (0.076, 1.809))], "iron", False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.tube([(sx * 0.0735, -1.070 + sy * 0.0735, 1.802), (sx * 0.0735, -1.070 + sy * 0.0735, 1.998)], 0.0045, "iron", 5)
    # The door, on the other side, boarded over.
    q = R(-90, "Z") @ T(0.100, -w, 0)
    p.slab((-0.460, -0.140, 0.0), (0.460, 0.0, 0.110), "ashlar", 0.014, 1, q)
    for x in (-0.405, 0.405):
        p.slab((x - 0.050, -0.045, 0.100), (x + 0.050, 0.020, 1.985), "ashlar", 0.008, 1, q)
    p.slab((-0.480, -0.050, 1.970), (0.480, 0.020, 2.105), "ashlar", 0.008, 1, q)
    for i in range(5):
        x = -0.284 + 0.142 * i
        p.slab((x - 0.0695, -0.018 - 0.003 * (i % 2), 0.118 + 0.007 * ((i * 3) % 4)), (x + 0.0695, 0.012, 1.972), "door", 0.006, 1, q)
    for z in (0.420, 1.720):
        strap(p, -0.350, z, 0.480, -0.022, 1, q)
    p.lathe([(0.030, 0.0), (0.030, 0.006), (0.016, 0.012), (0.024, 0.040), (0.014, 0.052), (0.0, 0.054)], "brass", 9, q @ T(0.285, -0.020, 1.030) @ R(90, "X"))
    for tilt_, z, y in ((13, 0.720, -0.062), (-9, 1.250, -0.062), (17, 1.560, -0.084)):
        b = q @ T(0, y, z) @ R(tilt_, "Y")
        p.box((0, 0, 0), (0.900, 0.024, 0.125), rnd.choice(("board", "board_b")), 0.004, 1, b)
        for e in (-0.400, 0.400):
            for dz in (-0.030, 0.030):
                p.lathe([(0.009, 0.0), (0.007, 0.004), (0.0, 0.005)], "iron", 5, b @ T(e, -0.012, dz) @ R(90, "X"))
    # Its hood, on two brackets.
    for x in (-0.420, 0.420):
        upright(p, [(-0.004, 2.120), (-0.040, 2.130), (-0.125, 2.215), (-0.330, 2.290), (-0.330, 2.335), (-0.004, 2.480)], -0.022, 0.022, "cream", q @ T(x, 0, 0) @ R(90, "Z"))
    hood = math.degrees(math.atan2(0.190, 0.400))
    frame = q @ T(0, 0.010, 2.520) @ R(180, "Z") @ R(-hood, "X")
    p.slab((-0.520, 0.0, -0.030), (0.520, 0.430, 0.004), "cream", 0.004, 1, frame)
    slates(p, frame, 0.535, 0.440, 3, 0.178, rnd)
    # A downpipe on a back corner.
    p.tube([(-0.900, 1.240, 2.285), (-0.900, 1.110, 2.245), (-0.900, 1.050, 2.120), (-0.900, 1.050, 0.140), (-0.900, 1.100, 0.070)], 0.030, "iron", 7, 0.05, 3)
    for z in (0.700, 1.800):
        p.box((-0.900, 1.040, z), (0.110, 0.070, 0.030), "iron", 0.004)
    # The ivy, up the chimney's side from the back corner.
    spots = []
    for k, (y, top, sway) in enumerate(((0.960, 2.250, 0.30), (0.800, 1.900, -0.22), (0.620, 1.350, 0.26), (0.900, 1.150, -0.40), (0.420, 0.800, 0.20))):
        path = [Vector((1.004 + 0.010 * math.sin(3 * i + k), y - 0.55 * (i / 10) ** 1.4 * (0.5 + 0.2 * k) + 0.045 * math.sin(i * 1.7 + k) * sway * 3, 0.0 + top * i / 10)) for i in range(11)]
        p.tube(path, [0.016 - 0.0011 * i for i in range(11)], "bark", 5)
        for i in range(56):
            t = rnd.random() ** 0.8 * 9.99
            c = path[int(t)].lerp(path[int(t) + 1], t % 1.0) + Vector((rnd.uniform(0.012, 0.050), rnd.uniform(-0.130, 0.130), rnd.uniform(-0.060, 0.090)))
            if c.y < 1.0 and c.z > 0.05:
                spots.append((c, (1.0, rnd.uniform(-0.6, 0.6), rnd.uniform(-0.1, 0.7)), rnd.uniform(0.042, 0.074)))
    sprigs(p, spots, ("ivy", "ivy", "ivy_b"), rnd)
    return done(p)


AJAR = 19.0


def aviary():
    """The aviary: a round cage on a stone base, its bars gathered into a dome with an iron bird on top. Its door stands
    a hand ajar on a corner; inside are a dead tree with a nest box, a swing, a dish, and feathers. No birds."""
    p = Piece("aviary")
    rnd = random.Random("aviary")
    p.slab((-0.985, -0.985, 0.0), (0.985, 0.985, 0.215), "stone_old", 0.018)
    for i in range(2):
        for j in range(2):
            x, y = -1.02 + 1.02 * i, -1.02 + 1.02 * j
            p.slab((x + 0.002, y + 0.002, 0.205), (x + 1.018, y + 1.018, 0.292 + rnd.uniform(-0.003, 0.003)), "stone", 0.016)
    p.lathe([(0.955, 0.285), (0.955, 0.322), (0.940, 0.334), (0.860, 0.334), (0.848, 0.324), (0.0, 0.312)], "stone_old", 28)
    N, rr = 20, 0.900

    def bar(m, z, r=rr):
        a = math.radians(225 + 360 / N * m)
        return Vector((math.cos(a) * r, math.sin(a) * r, z))
    dome = [(0.900, 2.500), (0.925, 2.600), (0.905, 2.740), (0.815, 2.900), (0.655, 3.050), (0.450, 3.180), (0.250, 3.290), (0.120, 3.390), (0.070, 3.480)]
    door_top = 1.950
    for m in range(N):
        foot = door_top + 0.130 if m == 0 else 0.320
        path = [bar(m, foot), bar(m, 2.500)]
        if m % 2 == 0:
            path += [bar(m, z, r) for r, z in dome[1:]]
        else:
            path += [bar(m, z, r) for r, z in dome[1:4]]
        p.tube(path, 0.0175 if m in (1, N - 1) else 0.0125, "ironwork", 5)
    for z, r in ((2.360, 0.0125), (2.500, 0.018)):
        p.ring((0, 0, z), (0, 0, 1), rr, r, "ironwork", 40, 5)
    p.ring((0, 0, dome[3][1]), (0, 0, 1), dome[3][0], 0.014, "ironwork", 40, 5)
    p.ring((0, 0, dome[5][1]), (0, 0, 1), dome[5][0], 0.012, "ironwork", 24, 5)
    for z in (0.352, 1.250):
        p.tube([bar(1 + (N - 2) * i / 36, z) for i in range(37)], 0.0135, "ironwork", 5)
    for m in range(N):
        c = bar(m + 0.5, 2.430, rr)
        p.ring(c, (c.x, c.y, 0), 0.056, 0.0080, "ironwork", 11, 4)
    # The doorway: a pointed head, and the leaf ajar: its free edge 17 cm off its post (AJAR degrees), no way in.
    j0, j1 = bar(-1, 0), bar(1, 0)
    p.tube([j0 + Vector((0, 0, door_top - 0.09)), bar(-0.6, door_top + 0.030), bar(0, door_top + 0.130), bar(0.6, door_top + 0.030), j1 + Vector((0, 0, door_top - 0.09))], 0.0150, "ironwork", 5)
    away = Vector((math.cos(math.radians(225)), math.sin(math.radians(225)), 0))
    way = max((Matrix.Rotation(math.radians(s * AJAR), 3, "Z") @ (j1 - j0) for s in (-1, 1)), key=lambda v: v.dot(away)) * 0.930
    up = Vector((0, 0, 1))
    lo, hi = 0.375, door_top - 0.110
    near, far = j0 + way * 0.030, j0 + way

    def leaf(t, z):
        return near.lerp(far, t) + up * z
    p.tube([leaf(0, lo), leaf(0, hi), leaf(0.5, hi + 0.110), leaf(1, hi), leaf(1, lo)], 0.0130, "ironwork", 5, closed=True)
    for t in (0.25, 0.5, 0.75):
        p.tube([leaf(t, lo), leaf(t, hi + 0.110 * (1 - abs(2 * t - 1)))], 0.0095, "ironwork", 5)
    p.tube([leaf(0, 1.050), leaf(1, 1.050)], 0.0115, "ironwork", 5)
    p.box((0, 0, 0), (0.090, 0.030, 0.070), "iron", 0.006, 1, T(*leaf(0.93, 1.110)) @ R(math.degrees(math.atan2(way.y, way.x)), "Z"))
    # The finial, and its bird.
    p.lathe([(0.075, 3.440), (0.095, 3.475), (0.060, 3.510), (0.030, 3.545), (0.060, 3.590), (0.030, 3.635), (0.014, 3.660), (0.012, 3.730)], "ironwork", 10)
    b = T(0, 0, 3.790) @ R(-60, "Z") @ R(-16, "Y")
    ball(p, (0, 0, 0), (0.115, 0.052, 0.060), "ironwork", b, 10, 7)
    ball(p, (0.105, 0, 0.060), 0.040, "ironwork", b, 9, 6)
    p.lathe([(0.014, 0.0), (0.0, 0.052)], "ironwork", 6, b @ T(0.138, 0, 0.060) @ R(96, "Y"))
    p.loft([[(x, y * wd, z0 + z * 0.010) for y, z in ((-1, 0), (1, 0), (1, 1), (-1, 1))] for x, wd, z0 in ((-0.070, 0.026, 0.0), (-0.160, 0.030, 0.010), (-0.250, 0.046, 0.016))], "ironwork", False, True, b)
    # The dead tree and what was put on it.
    trunk = [(0.02, 0.0, 0.300), (0.050, 0.020, 0.750), (-0.010, 0.050, 1.250), (0.045, 0.030, 1.750), (0.000, 0.080, 2.250)]
    p.tube(trunk, [0.050, 0.038, 0.032, 0.024, 0.010], "bark", 8, 0.10, 3)
    for pts, r in ((((0.048, 0.020, 0.800), (0.260, 0.100, 0.960), (0.420, 0.060, 1.200)), 0.021), (((0.000, 0.040, 1.180), (-0.240, 0.140, 1.360), (-0.350, 0.080, 1.660)), 0.019),
                   (((0.030, 0.036, 1.600), (0.180, -0.140, 1.750), (0.300, -0.200, 1.980)), 0.015), (((-0.215, 0.130, 1.340), (-0.400, 0.260, 1.400)), 0.012),
                   (((0.250, 0.096, 0.955), (0.330, 0.270, 1.060)), 0.012)):
        p.tube(list(pts), [r * (1 - 0.62 * i / (len(pts) - 1)) for i in range(len(pts))], "bark", 6, 0.05, 2)
    q = T(0.020, -0.012, 1.330) @ R(-45, "Z")
    p.slab((-0.085, -0.150, 0.0), (0.085, -0.010, 0.200), "board", 0.004, 1, q)
    p.add([(-0.105, -0.175, 0.190), (0.105, -0.175, 0.190), (0.105, 0.000, 0.262), (-0.105, 0.000, 0.262), (-0.105, -0.175, 0.206), (0.105, -0.175, 0.206), (0.105, 0.000, 0.278), (-0.105, 0.000, 0.278)],
          [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "board_b", False, q)
    p.lathe([(0.029, 0.0), (0.029, 0.003)], "dark", 12, q @ T(0, -0.149, 0.125) @ R(90, "X"))
    p.tube([(0, -0.145, 0.070), (0, -0.205, 0.070)], 0.006, "ringwood", 5, xf=q)
    for k in range(3):
        p.ring((0.262, 0.100, 0.985 + 0.018 * k), (0.1 * k, 0.06, 1), 0.058 + 0.008 * k, 0.017, "rope", 13, 5)
    c = Vector((-0.330, -0.330, 1.560))
    for s in (-1, 1):
        o = Vector((0.110, -0.110, 0)) * s
        p.tube([c + o, c + o * 0.9 + up * 1.360], 0.0055, "iron", 4)
    p.tube([c + Vector((0.150, -0.150, 0)), c - Vector((0.150, -0.150, 0))], 0.0140, "ringwood", 7)
    p.lathe([(0.0, 0.0), (0.090, 0.0), (0.120, 0.045), (0.108, 0.045), (0.082, 0.012), (0.0, 0.012)], "terracotta", 14, T(0.420, -0.330, 0.318))
    p.slab((-0.170, -0.090, 0.0), (0.170, 0.090, 0.040), "board", 0.004, 1, T(-0.360, 0.430, 0.318) @ R(20, "Z"))
    sprigs(p, [((math.cos(a) * r, math.sin(a) * r, 0.336), (rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 1), rnd.uniform(0.026, 0.044)) for _ in range(16) for a, r in ((rnd.uniform(0, TAU), rnd.uniform(0.15, 0.80)),)], ("feather",), rnd)
    leaves(p, [(math.cos(a) * r, math.sin(a) * r, 0.332, rnd.uniform(0.026, 0.042)) for _ in range(20) for a, r in ((rnd.uniform(0, TAU), rnd.uniform(0.20, 0.82)),)], rnd)
    return done(p)


def arch():
    """The rose arch: an iron arch, once white, on a stone sill, and a pair of iron gates under it, chained shut. The roses
    nobody has cut back have climbed out of its top: a broad crown of them, pale, hangs over both sides. That crown is what a
    player knows it by from across the garden: nothing else there is wide at the top, narrow below and open in the middle."""
    p = Piece("arch")
    rnd = random.Random("arch")
    for i in range(3):
        x = -0.620 + 0.4134 * i
        p.slab((x + 0.002, -0.220, 0.0), (x + 0.4114, 0.220, 0.092 + rnd.uniform(-0.004, 0.003)), "stone_old", 0.014)
    H, A = 2.080, 0.510

    def way(t, r=A):
        """Along the arch, 0 at one foot, 1 at the top, 2 at the other foot."""
        side = math.pi / 2 * r
        run_ = t * (H + side)
        if t > 1.0:
            x, y, z = way(2.0 - t, r)
            return Vector((-x, 0, z))
        if run_ < H:
            return Vector((-r, 0, run_))
        a = (run_ - H) / r
        return Vector((-r * math.cos(a), 0, H + r * math.sin(a)))
    hoop = [(-A, 0.080)] + [(-A * math.cos(PI * i / 12), H + A * math.sin(PI * i / 12)) for i in range(13)] + [(A, 0.080)]
    for y in (-0.150, 0.150):
        p.tube([(x, y, z) for x, z in hoop], 0.0250, "whited", 6)
        for s in (-1, 1):
            p.lathe([(0.046, 0.080), (0.046, 0.110), (0.028, 0.130)], "whited", 8, T(s * A, y, 0))
    for i in range(19):
        c = way(0.10 + 1.80 * i / 18)
        p.tube([(c.x, -0.150, c.z), (c.x, 0.150, c.z)], 0.0100, "whited", 4)
    for s in (-1, 1):
        for k in range(4):
            z0, z1 = 0.250 + 0.450 * k, 0.700 + 0.450 * k
            p.tube([(s * A, -0.150, z0), (s * A, 0.150, z1)], 0.0075, "ironwork", 4)
            p.tube([(s * A, 0.150, z0), (s * A, -0.150, z1)], 0.0075, "ironwork", 4)
    # The gates.
    for s in (-1, 1):
        inner, outer = s * 0.020, s * 0.455

        def top(x):
            return 1.180 + 0.260 * (1 - (abs(x) / 0.455) ** 2)
        for x, r in ((inner, 0.0145), (outer, 0.0175)):
            p.tube([(x, 0, 0.130), (x, 0, top(x))], r, "ironwork", 6)
        p.tube([(inner + (outer - inner) * i / 6, 0, top(inner + (outer - inner) * i / 6)) for i in range(7)], 0.0145, "ironwork", 6)
        for z in (0.170, 0.560, 0.700):
            p.tube([(inner, 0, z), (outer, 0, z)], 0.0120, "ironwork", 5)
        for i in range(4):
            x = inner + (outer - inner) * (i + 1) / 5
            p.tube([(x, 0, 0.170), (x, 0, top(x) + 0.060)], 0.0090, "ironwork", 5)
            p.lathe([(0.0, 0.0), (0.021, 0.022), (0.0, 0.085)], "ironwork", 6, T(x, 0, top(x) + 0.045))
            p.ring((x, 0, 0.630), (0, 1, 0), 0.040, 0.0075, "ironwork", 9, 4)
        for z in (0.300, 1.050):
            p.tube([(outer, 0, z), (s * A, 0, z)], 0.0110, "iron", 5)
            p.tube([(s * A, -0.150, z), (s * A, 0.150, z)], 0.0120, "iron", 5)
    # The chain round the two inner stiles, and its padlock.
    for k in range(12):
        a = TAU * k / 12
        p.ring((0.058 * math.cos(a), 0.040 * math.sin(a), 0.960 - 0.020 * math.sin(a)), (math.cos(a), math.sin(a) * 1.4, 0.9 if k % 2 else -0.9), 0.0165, 0.0052, "steel", 8, 3)
    for k in range(3):
        p.ring((0.004 * k, -0.052, 0.948 - 0.026 * k), (1, 0, 0) if k % 2 else (0, 1, 0), 0.0165, 0.0052, "steel", 8, 3)
    p.tube([(-0.018, -0.056, 0.838), (-0.018, -0.056, 0.890), (0.026, -0.056, 0.890), (0.026, -0.056, 0.838)], 0.0060, "steel", 6, 0.02, 3)
    p.box((0.004, -0.056, 0.808), (0.074, 0.032, 0.070), "brass", 0.008, 2)
    p.lathe([(0.008, 0.0), (0.008, 0.002)], "dark", 8, T(0.004, -0.072, 0.806) @ R(90, "X"))
    # The roses: old canes from both feet, twisted up the sides, and what they carry: a few red ones low down, pale above.
    spots, heads = [], []

    def cane(start, end, r0, phase, swing, wide, leafy, blooms, n=20):
        path = []
        for i in range(n + 1):
            t = start + (end - start) * i / n
            c = way(t, A + 0.030 + 0.030 * math.sin(4 * t + phase))
            path.append(Vector((c.x + 0.020 * math.sin(9 * t + phase), swing * math.sin(5.2 * t + phase), max(0.060, c.z))))
        p.tube(path, [r0 * (1 - 0.70 * i / n) for i in range(n + 1)], "bark", 6)
        for i in range(leafy):
            t = rnd.uniform(0.08, 0.92) * n * 0.999
            c = path[int(t)].lerp(path[int(t) + 1], t % 1.0)
            c = c + Vector((rnd.uniform(-wide, wide), rnd.uniform(-wide, wide) * 1.1, rnd.uniform(-wide, wide)))
            c.x, c.y = max(-0.730, min(0.730, c.x)), max(-0.325, min(0.325, c.y))
            spots.append((c, Vector((c.x, 0, 0)).normalized() + Vector((rnd.uniform(-0.7, 0.7), rnd.uniform(-0.9, 0.9), rnd.uniform(-0.3, 0.8))), rnd.uniform(0.050, 0.090)))
        for i in range(blooms):
            t = (0.30 + 0.62 * (i + rnd.uniform(0.2, 0.8)) / blooms) * n * 0.999
            c = path[int(t)].lerp(path[int(t) + 1], t % 1.0)
            side = -1 if (i + int(phase)) % 2 else 1
            heads.append((Vector((max(-0.68, min(0.68, c.x * 1.06)), max(-0.285, min(0.285, c.y + side * 0.13)), c.z)), Vector((c.x * 0.5, side, 0.25)), 0.058, "rose" if c.z < 1.35 else "rose_pale"))
    cane(0.02, 1.00, 0.030, 0.0, 0.110, 0.115, 58, 5)
    cane(1.98, 1.00, 0.028, 1.9, 0.120, 0.115, 58, 5)
    cane(0.03, 0.95, 0.021, 3.4, 0.140, 0.110, 44, 3)
    cane(1.97, 1.05, 0.022, 5.0, 0.130, 0.110, 44, 3)

    # The crown: a thick roll of them along the arch's round top, heaviest on its shoulders, all of it over a head's height;
    # the opening under it keeps its round.
    def crown(a, b, out=1.0):
        """A place on the roll: a along the arch (0 one shoulder, PI the other), b round the roll (0 its outer side, PI its
        inner), out from its middle (0) to its skin (1)."""
        thick = 0.235 + 0.075 * abs(math.cos(a)) ** 1.5 + 0.030 * math.sin(3.0 * a + 0.6) + 0.018 * math.sin(7.0 * a)
        mid = A + 0.020 + thick * 0.90
        rr = mid + out * thick * math.cos(b) * (1.0 if math.cos(b) > 0 else 0.90)
        wide = 0.300 + 0.090 * abs(math.cos(a)) + 0.035 * math.sin(4.0 * a + 2.0)
        x, z = -rr * math.cos(a) * 1.02, H + 0.060 + rr * math.sin(a)
        return Vector((x, out * wide * math.sin(b), max(z, 2.372 + 0.080 * math.sin(b * 2.0 + a))))

    def off(a, b):
        return (crown(a, b, 1.05) - crown(a, b, 0.55)).normalized()
    for i in range(262):
        a, b = PI * (0.055 + 0.890 * ((i * 0.754878) % 1.0)), TAU * (i * 0.569840 % 1.0)
        spots.append((crown(a, b, rnd.uniform(0.62, 1.0)), off(a, b) + Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), rnd.uniform(-0.5, 0.5))), rnd.uniform(0.095, 0.150)))
    for i in range(44):
        # In loose clusters of three, more to the open sides than to the top, none looking down.
        a = PI * (0.07 + 0.86 * (((i // 3) * 0.61803 + 0.21) % 1.0)) + (i % 3 - 1) * 0.105
        b = (0.95 if (i // 3) % 2 else -0.95) + 0.62 * math.sin(2.6 * (i // 3)) + (0.0, 0.42, -0.36)[i % 3]
        n = off(a, b)
        heads.append((crown(a, b, 1.0) + n * 0.030, n + Vector((0, 0, 0.12)), (0.106, 0.088, 0.072)[i % 3] * rnd.uniform(0.92, 1.08), "rose_pale"))
    # Long shoots that have got away from it, each with its bloom.
    for a, side, reach, lift in ((0.55, -1, 0.28, 0.10), (0.95, 1, 0.28, 0.24), (1.85, -1, 0.24, 0.30), (2.45, 1, 0.30, 0.16), (2.75, -1, 0.24, 0.02)):
        o = crown(a, 0.5 * side, 0.7)
        d = Vector((-math.cos(a), 0.25 * side, 0)).normalized()
        path = [o, o + d * reach * 0.45 + Vector((0, 0, lift + 0.10)), o + d * reach * 0.85 + Vector((0, 0, lift + 0.06)), o + d * reach + Vector((0, 0, lift - 0.05))]
        p.tube(path, [0.012, 0.010, 0.008, 0.005], "bark", 4, 0.10, 2)
        heads.append((path[-1] + Vector((0, 0, 0.010)), d + Vector((0, 0.5 * side, 0.5)), 0.074, "rose_pale"))
        for t in (0.35, 0.65, 0.85):
            c = path[1].lerp(path[2], t) if t > 0.5 else path[0].lerp(path[1], 0.8)
            spots.append((c, d + Vector((0, side, rnd.uniform(-0.2, 0.8))), 0.080))
    # Runners that found the gates.
    for pts in (((-0.520, -0.030, 0.100), (-0.340, -0.040, 0.420), (-0.200, 0.035, 0.760), (-0.080, -0.045, 1.020), (0.060, 0.030, 1.330)),
                ((0.530, 0.040, 0.100), (0.360, 0.040, 0.300), (0.230, -0.040, 0.520), (0.110, 0.040, 0.640), (-0.060, -0.030, 0.560)),
                ((0.500, -0.020, 0.900), (0.330, -0.045, 1.040), (0.200, 0.035, 1.250))):
        p.tube([Vector(v) for v in pts], [0.013 - 0.0022 * i for i in range(len(pts))], "bark", 5, 0.08, 3)
        for i in range(14):
            t = rnd.random() * (len(pts) - 1) * 0.999
            c = Vector(pts[int(t)]).lerp(Vector(pts[int(t) + 1]), t % 1.0) + Vector([rnd.uniform(-0.05, 0.05) for _ in range(3)])
            spots.append((c, (rnd.uniform(-0.5, 0.5), rnd.choice((-1, 1)), rnd.uniform(-0.2, 0.8)), rnd.uniform(0.032, 0.058)))
        heads.append((Vector(pts[-2]) + Vector((0, -0.045, 0.03)), Vector((0.0, -1, 0.3)), 0.050, "rose"))
    sprigs(p, spots, ("ivy", "ivy_b", "ivy", "ivy_b", "leaf_c"), rnd)
    for c, way_, r, paint in heads:
        # A blown rose: the outer petals laid back, a full cup in them, a closed heart in that.
        q = T(*c) @ Vector((0, 0, 1)).rotation_difference(way_.normalized()).to_matrix().to_4x4() @ R(rnd.uniform(0, 360), "Z")
        k = rnd.uniform(0.95, 1.08) * r
        old = "rose_heart" if paint == "rose_pale" else "rose_dry"
        p.lathe([(0.0, -0.15 * k), (1.00 * k, 0.18 * k), (0.96 * k, 0.26 * k), (0.70 * k, 0.24 * k)], paint, 7, q, False, False)
        if r > 0.065:
            p.lathe([(0.66 * k, 0.12 * k), (0.72 * k, 0.56 * k), (0.52 * k, 0.60 * k)], paint, 6, q @ R(25, "Z"), False, False)
        p.lathe([(0.54 * k, 0.50 * k), (0.34 * k, 0.72 * k), (0.0, 0.62 * k)], old, 5, q, False, False)
    fallen = [((rnd.uniform(-0.55, 0.55), rnd.uniform(-0.19, 0.19), 0.097), (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), 1), rnd.uniform(0.012, 0.020)) for _ in range(16)]
    sprigs(p, fallen, ("rose_pale", "rose_pale", "rose"), rnd)
    leaves(p, [(rnd.uniform(-0.55, 0.55), rnd.uniform(-0.19, 0.19), 0.096, rnd.uniform(0.024, 0.036)) for _ in range(14)], rnd)
    return done(p)


PIECES = {f.__name__: (f, 1024) for f in (statue, fountain, sheds, bench, bandstand, aviary, arch)}
PIECES["lodge"] = (lodge, 2048)
PIECES.update({f.__name__: (f, 512) for f in (sundial, shed, log, under, potting, potting_open, seeds, seeds_open, chest, chest_open)})
PIECES.update({f.__name__: (f, 256) for f in (shed_roof,)})
PIECES["bin"] = (bin_, 512)
PIECES["bin_open"] = (bin_open, 512)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
